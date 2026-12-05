// Journey Gate worker: serves the site (landing, web app, admin panel) and the
// API under /api. Static files come from the assets binding. An hourly job
// reminds customers the day before their trip.

import { prepare, customerApi } from './customer.js';
import { adminApi } from './admin.js';
import { getSettings } from './db.js';
import { notifyCustomer, telegram } from './notify.js';
import { CORS, fail, normPhone, now } from './util.js';

/** The local day a booking starts: the first flight's departure, else its date. */
function startDay(row) {
  try {
    const seg = JSON.parse(row.extra || '{}').segments?.[0];
    if (seg?.dep) return String(seg.dep).slice(0, 10);
  } catch { /* fall back to the date */ }
  return String(row.date).slice(0, 10);
}

// From 10:00 Baghdad time, confirmed and issued trips that start tomorrow get
// one reminder each, in the app and on WhatsApp when it is set up.
export async function sendReminders(env, at = Date.now()) {
  const db = env.DB;
  await prepare(db);
  const local = new Date(at + 3 * 3600000);
  if (local.getUTCHours() < 10) return 0;
  const tomorrow = new Date(local.getTime() + 86400000).toISOString().slice(0, 10);
  const { results } = await db.prepare(
    `SELECT * FROM bookings WHERE status IN ('confirmed', 'issued') AND reminded_at = ''
     AND substr(date, 1, 10) BETWEEN ? AND ?`)
    .bind(local.toISOString().slice(0, 10), new Date(local.getTime() + 2 * 86400000).toISOString().slice(0, 10)).all();
  const due = results.filter((r) => startDay(r) === tomorrow);
  if (!due.length) return 0;
  const settings = await getSettings(db);
  for (const row of due) {
    await db.prepare('UPDATE bookings SET reminded_at = ? WHERE id = ?').bind(now(), row.id).run();
    await notifyCustomer(env, db, settings, { ...row, phone_norm: normPhone(row.phone) }, 'reminder');
  }
  await telegram(env, settings, `⏰ رحلات الغد (${due.length}):\n${due.map((r) => `${r.id} · ${r.title} · ${r.name} ${r.phone}`).join('\n')}`);
  return due.length;
}

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    if (!url.pathname.startsWith('/api/')) return env.ASSETS.fetch(request);
    if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });
    try {
      await prepare(env.DB);
      const path = url.pathname.slice(4);
      if (path.startsWith('/admin/')) return await adminApi(request, env, ctx, path.slice(6), url);
      return (await customerApi(request, env, ctx, path, url)) || fail(404, 'not found');
    } catch (e) {
      console.error(e);
      return fail(500, 'server error');
    }
  },

  async scheduled(event, env, ctx) {
    ctx.waitUntil(sendReminders(env, event.scheduledTime).catch((e) => console.error('reminders', e)));
  },
};
