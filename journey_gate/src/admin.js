// Admin panel API: staff sign-in, bookings, tickets, staff accounts, the
// change log and settings. Owners can do everything; agents handle bookings.

import { getSettings, bookingOut, DEFAULT_SETTINGS, saveKey } from './db.js';
import { ticketResponse, invoiceData } from './customer.js';
import { notifyCustomer, telegram, trackingText } from './notify.js';
import { adminSupport } from './support.js';
import { reports } from './reports.js';
import { adminTours } from './tours.js';
import { adminSuppliers } from './suppliers.js';
import { duffelKey } from './flights.js';
import { json, fail, str, now, randomHex, sha256, sameSecret, hashPassword, checkPassword, normPhone, allow, bearer } from './util.js';

const FLIGHT_STATES = ['on_time', 'delayed', 'boarding', 'departed', 'landed', 'canceled', 'changed'];
const STATUSES = ['active', 'confirmed', 'issued', 'canceled'];
const STATUS_AR = { active: 'قيد المراجعة', confirmed: 'مؤكد', issued: 'تم الإصدار', canceled: 'ملغى' };
const ROLES = ['owner', 'agent'];
const DAY = 86400000;
const MAX_TICKET = 10 * 1024 * 1024;
const CHUNK = 900 * 1024; // below D1's 1 MB limit per value

// The account that ADMIN_PASSWORD signs in to. It cannot be edited or removed,
// so the agency can always get back in.
const ROOT = { id: 0, username: 'admin', name: 'المدير', role: 'owner', active: 1 };

async function staffOf(request, db) {
  const token = bearer(request);
  if (!token) return null;
  const s = await db.prepare('SELECT staff_id, expires FROM staff_sessions WHERE token_hash = ?').bind(await sha256(token)).first();
  if (!s || s.expires < Date.now()) return null;
  if (s.staff_id === 0) return ROOT;
  const u = await db.prepare('SELECT id, username, name, role, active FROM staff WHERE id = ?').bind(s.staff_id).first();
  return u && u.active ? u : null;
}

const log = (db, who, action, target, detail = '') =>
  db.prepare('INSERT INTO audit (at, staff_id, staff_name, action, target, detail) VALUES (?, ?, ?, ?, ?, ?)')
    .bind(now(), who.id, who.name, action, target, String(detail).slice(0, 500)).run();

const staffOut = (u) => ({ id: u.id, username: u.username, name: u.name, role: u.role, active: !!u.active, created_at: u.created_at });

export async function adminApi(request, env, ctx, path, url) {
  const db = env.DB;
  const method = request.method;
  const isUpload = (path.endsWith('/ticket') || path === '/tours/photo') && method === 'PUT';
  const body = method === 'GET' || isUpload ? {} : await request.json().catch(() => ({}));

  if (path === '/login' && method === 'POST') {
    const username = str(body.username, 40).toLowerCase();
    const password = typeof body.password === 'string' ? body.password : '';
    if (!(await allow(db, `login:${username}`, 10, 900))) return fail(429, 'too many attempts');
    let who = null;
    if (username === 'admin') {
      if (!env.ADMIN_PASSWORD) return fail(503, 'admin password is not set');
      if (await sameSecret(password, env.ADMIN_PASSWORD)) who = ROOT;
    } else {
      const u = await db.prepare('SELECT * FROM staff WHERE username = ?').bind(username).first();
      if (u && u.active && await checkPassword(password, u.pass)) who = u;
    }
    if (!who) return fail(401, 'wrong username or password');
    const token = randomHex();
    await db.prepare('INSERT INTO staff_sessions (token_hash, staff_id, expires) VALUES (?, ?, ?)')
      .bind(await sha256(token), who.id, Date.now() + 14 * DAY).run();
    await db.prepare('DELETE FROM staff_sessions WHERE expires < ?').bind(Date.now()).run();
    await log(db, who, 'login', who.username);
    return json({ token, name: who.name, role: who.role, username: who.username });
  }

  const me = await staffOf(request, db);
  if (!me) return fail(401, 'unauthorized');
  const owner = me.role === 'owner';

  if (path === '/me' && method === 'GET') return json({ name: me.name, role: me.role, username: me.username });

  if (path === '/logout' && method === 'POST') {
    await db.prepare('DELETE FROM staff_sessions WHERE token_hash = ?').bind(await sha256(bearer(request))).run();
    return json({ ok: true });
  }

  // ----------------------------------------------------------------- bookings
  if (path === '/bookings' && method === 'GET') {
    const { results } = await db.prepare('SELECT * FROM bookings ORDER BY created_at DESC LIMIT 3000').all();
    return json({ bookings: results.map((r) => bookingOut(r)) });
  }

  const bm = path.match(/^\/bookings\/(JG[A-Z0-9]{6})(?:\/(ticket|tracking|invoice))?$/);
  if (bm && bm[2] === 'invoice' && method === 'GET') {
    const row = await db.prepare('SELECT * FROM bookings WHERE id = ?').bind(bm[1]).first();
    return row ? json(await invoiceData(db, row)) : fail(404, 'not found');
  }
  // The flight's status as the agency sets it; the customer is told each time.
  if (bm && bm[2] === 'tracking' && method === 'PUT') {
    const row = await db.prepare('SELECT * FROM bookings WHERE id = ?').bind(bm[1]).first();
    if (!row) return fail(404, 'not found');
    const tr = {
      state: FLIGHT_STATES.includes(body.state) ? body.state : '',
      time: /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(body.time || '') ? body.time : '',
      terminal: str(body.terminal, 10), gate: str(body.gate, 10), note: str(body.note, 200),
      at: now(), by: me.name,
    };
    const clear = !tr.state && !tr.time && !tr.terminal && !tr.gate && !tr.note;
    const t = now();
    await db.prepare('UPDATE bookings SET tracking = ?, updated_at = ? WHERE id = ?')
      .bind(clear ? '{}' : JSON.stringify(tr), t, row.id).run();
    await log(db, me, 'tracking', row.id, clear ? 'مسح' : trackingText(tr));
    if (!clear && body.notify !== false) {
      await notifyCustomer(env, db, await getSettings(db), { ...row, phone_norm: normPhone(row.phone), tracking_new: tr }, 'flight');
    }
    const fresh = await db.prepare('SELECT * FROM bookings WHERE id = ?').bind(row.id).first();
    return json({ booking: bookingOut(fresh) });
  }
  if (path.startsWith('/support')) {
    const r = await adminSupport(request, env, path, url, body, me, log);
    if (r) return r;
  }
  {
    const r = await adminSuppliers(request, env, path, body, me, log);
    if (r) return r;
  }
  if (path === '/tours' || path.startsWith('/tours/')) {
    const r = await adminTours(request, db, path, body, me, log);
    if (r) return r;
  }
  if (bm && (!bm[2] || bm[2] === 'ticket')) {
    const row = await db.prepare('SELECT * FROM bookings WHERE id = ?').bind(bm[1]).first();
    if (!row) return fail(404, 'not found');
    const settings = await getSettings(db);
    const forNotify = { ...row, phone_norm: normPhone(row.phone) };

    if (!bm[2] && method === 'PATCH') {
      const status = STATUSES.includes(body.status) ? body.status : row.status;
      const note = typeof body.note === 'string' ? str(body.note, 1000) : row.note;
      const t = now();
      await db.prepare('UPDATE bookings SET status = ?, note = ?, updated_at = ? WHERE id = ?')
        .bind(status, note, t, row.id).run();
      if (status !== row.status) {
        await log(db, me, 'status', row.id, `${STATUS_AR[row.status]} → ${STATUS_AR[status]}`);
        if (status !== 'active') await notifyCustomer(env, db, settings, forNotify, status);
      }
      if (note !== row.note) await log(db, me, 'note', row.id, note);
      return json({ booking: bookingOut({ ...row, status, note, updated_at: t }) });
    }

    if (bm[2] && method === 'GET') {
      if (!row.ticket_size) return fail(404, 'no ticket');
      return ticketResponse(db, row, true);
    }

    if (bm[2] && method === 'PUT') {
      const buf = new Uint8Array(await request.arrayBuffer());
      if (!buf.length || buf.length > MAX_TICKET) return fail(413, 'file must be under 10 MB');
      if (String.fromCharCode(...buf.slice(0, 5)) !== '%PDF-') return fail(400, 'not a pdf');
      let name = 'ticket.pdf';
      try { name = str(decodeURIComponent(request.headers.get('X-File-Name') || ''), 120) || name; } catch { /* keep default */ }
      const stmts = [db.prepare('DELETE FROM ticket_chunks WHERE booking_id = ?').bind(row.id)];
      for (let i = 0, n = 0; i < buf.length; i += CHUNK, n++) {
        stmts.push(db.prepare('INSERT INTO ticket_chunks (booking_id, idx, data) VALUES (?, ?, ?)')
          .bind(row.id, n, buf.slice(i, i + CHUNK)));
      }
      const t = now();
      stmts.push(db.prepare('UPDATE bookings SET ticket_name = ?, ticket_size = ?, ticket_at = ?, updated_at = ? WHERE id = ?')
        .bind(name, buf.length, t, t, row.id));
      await db.batch(stmts);
      await log(db, me, 'ticket', row.id, `${name} (${Math.ceil(buf.length / 1024)} KB)`);
      await notifyCustomer(env, db, settings, forNotify, 'ticket');
      const fresh = await db.prepare('SELECT * FROM bookings WHERE id = ?').bind(row.id).first();
      return json({ booking: bookingOut(fresh) });
    }

    if (bm[2] && method === 'DELETE') {
      const t = now();
      await db.batch([
        db.prepare('DELETE FROM ticket_chunks WHERE booking_id = ?').bind(row.id),
        db.prepare("UPDATE bookings SET ticket_name = '', ticket_size = 0, ticket_at = '', updated_at = ? WHERE id = ?").bind(t, row.id),
      ]);
      await log(db, me, 'ticket_delete', row.id, row.ticket_name);
      const fresh = await db.prepare('SELECT * FROM bookings WHERE id = ?').bind(row.id).first();
      return json({ booking: bookingOut(fresh) });
    }
  }

  // Everything below is for owners only.
  if (!owner) return fail(403, 'owners only');

  // -------------------------------------------------------------------- staff
  if (path === '/staff' && method === 'GET') {
    const { results } = await db.prepare('SELECT * FROM staff ORDER BY id').all();
    return json({ staff: [staffOut({ ...ROOT, created_at: '' }), ...results.map(staffOut)] });
  }

  if (path === '/staff' && method === 'POST') {
    const username = str(body.username, 40).toLowerCase();
    const name = str(body.name, 80);
    const role = ROLES.includes(body.role) ? body.role : 'agent';
    const password = typeof body.password === 'string' ? body.password : '';
    if (!/^[a-z0-9._-]{3,40}$/.test(username) || username === 'admin') return fail(400, 'invalid username');
    if (!name) return fail(400, 'name is required');
    if (password.length < 8) return fail(400, 'password must be at least 8 characters');
    const exists = await db.prepare('SELECT id FROM staff WHERE username = ?').bind(username).first();
    if (exists) return fail(409, 'username taken');
    await db.prepare('INSERT INTO staff (username, name, role, pass, active, created_at) VALUES (?, ?, ?, ?, 1, ?)')
      .bind(username, name, role, await hashPassword(password), now()).run();
    await log(db, me, 'staff_add', username, `${name} · ${role}`);
    const u = await db.prepare('SELECT * FROM staff WHERE username = ?').bind(username).first();
    return json({ staff: staffOut(u) });
  }

  const sm = path.match(/^\/staff\/(\d+)$/);
  if (sm && method === 'PATCH') {
    const u = await db.prepare('SELECT * FROM staff WHERE id = ?').bind(+sm[1]).first();
    if (!u) return fail(404, 'not found');
    const name = typeof body.name === 'string' && str(body.name, 80) ? str(body.name, 80) : u.name;
    const role = ROLES.includes(body.role) ? body.role : u.role;
    const active = typeof body.active === 'boolean' ? (body.active ? 1 : 0) : u.active;
    let pass = u.pass;
    const changes = [];
    if (typeof body.password === 'string' && body.password) {
      if (body.password.length < 8) return fail(400, 'password must be at least 8 characters');
      pass = await hashPassword(body.password);
      changes.push('كلمة المرور');
    }
    if (name !== u.name) changes.push(`الاسم: ${name}`);
    if (role !== u.role) changes.push(`الصلاحية: ${role}`);
    if (active !== u.active) changes.push(active ? 'تفعيل' : 'إيقاف');
    await db.prepare('UPDATE staff SET name = ?, role = ?, active = ?, pass = ? WHERE id = ?')
      .bind(name, role, active, pass, u.id).run();
    // A stopped account or a new password signs that person out everywhere.
    if (!active || pass !== u.pass) await db.prepare('DELETE FROM staff_sessions WHERE staff_id = ?').bind(u.id).run();
    if (changes.length) await log(db, me, 'staff_edit', u.username, changes.join('، '));
    return json({ staff: staffOut({ ...u, name, role, active }) });
  }

  if (path === '/reports' && method === 'GET') return reports(db, url);

  // -------------------------------------------------------------------- audit
  if (path === '/audit' && method === 'GET') {
    const before = +url.searchParams.get('before') || 0;
    const { results } = await db.prepare(
      `SELECT * FROM audit ${before ? 'WHERE id < ?' : ''} ORDER BY id DESC LIMIT 200`)
      .bind(...(before ? [before] : [])).all();
    return json({ entries: results });
  }

  // ----------------------------------------------------------------- settings
  if (path === '/settings' && method === 'GET') {
    const s = await getSettings(db);
    return json({
      ...s,
      // Which secrets are set on the server; their values are never sent.
      secrets: {
        duffel: !!duffelKey(env, s), telegram: !!env.TELEGRAM_BOT_TOKEN,
        whatsapp: !!(env.WHATSAPP_TOKEN && env.WHATSAPP_PHONE_ID),
        msg91: !!(env.MSG91_AUTH_KEY || s.keys.msg91),
        msg91_saved: !!s.keys.msg91,
      },
      wa_error: JSON.parse((await db.prepare("SELECT v FROM settings WHERE k = 'wa_error'").first())?.v || 'null'),
    });
  }

  if (path === '/settings' && method === 'PUT') {
    const codes = {};
    for (const [k, v] of Object.entries(body.codes || {}).slice(0, 50)) {
      const code = str(k, 30).toUpperCase(), pct = Number(v);
      if (/^[A-Z0-9]{3,30}$/.test(code) && Number.isInteger(pct) && pct >= 1 && pct <= 90) codes[code] = pct;
    }
    const fx = {};
    for (const [k, v] of Object.entries(body.fx || {}).slice(0, 10)) {
      const cur = str(k, 3).toUpperCase(), rate = Number(v);
      if (/^[A-Z]{3}$/.test(cur) && rate > 0 && rate < 100000) fx[cur] = rate;
    }
    const markup = Number(body.markup);
    const s = {
      whatsapp: str(body.whatsapp, 20).replace(/\D/g, ''),
      phone: str(body.phone, 20),
      email: str(body.email, 80),
      codes,
      price_source: body.price_source === 'live' ? 'live' : 'mock',
      fx: Object.keys(fx).length ? fx : DEFAULT_SETTINGS.fx,
      markup: markup >= 0 && markup <= 50 ? markup : DEFAULT_SETTINGS.markup,
      telegram_chat_id: str(body.telegram_chat_id, 40),
      wa_otp_template: str(body.wa_otp_template, 60) || DEFAULT_SETTINGS.wa_otp_template,
      wa_update_template: str(body.wa_update_template, 60),
      wa_lang: /^[a-z]{2}(_[A-Z]{2})?$/.test(body.wa_lang || '') ? body.wa_lang : 'ar',
      msg91_number: str(body.msg91_number, 20).replace(/\D/g, ''),
      company_name: str(body.company_name, 120) || DEFAULT_SETTINGS.company_name,
      company_address: str(body.company_address, 200),
      tax_id: str(body.tax_id, 40),
    };
    if (!s.whatsapp || !s.phone) return fail(400, 'whatsapp and phone are required');
    const before = await getSettings(db);
    // The MSG91 key is write-only: a new value replaces it, "clear" removes it.
    if (typeof body.msg91_key === 'string' && body.msg91_key.trim()) {
      const key = body.msg91_key.trim();
      if (!/^[A-Za-z0-9]{10,100}$/.test(key)) return fail(400, 'invalid msg91 key');
      await saveKey(db, 'msg91', key);
      await log(db, me, 'settings', 'settings', 'مفتاح MSG91');
    } else if (body.msg91_key_clear === true) {
      await saveKey(db, 'msg91', '');
      await log(db, me, 'settings', 'settings', 'حذف مفتاح MSG91');
    }
    await db.prepare("INSERT INTO settings (k, v) VALUES ('main', ?) ON CONFLICT(k) DO UPDATE SET v = excluded.v")
      .bind(JSON.stringify(s)).run();
    const changed = Object.keys(s).filter((k) => JSON.stringify(s[k]) !== JSON.stringify(before[k]));
    if (changed.length) await log(db, me, 'settings', 'settings', changed.join('، '));
    return json(s);
  }

  if (path === '/telegram/test' && method === 'POST') {
    if (!env.TELEGRAM_BOT_TOKEN) return fail(400, 'TELEGRAM_BOT_TOKEN is not set');
    const s = await getSettings(db);
    if (!s.telegram_chat_id) return fail(400, 'chat id is not set');
    await telegram(env, s, `✅ تجربة إشعارات بوابة الرحلة من ${me.name}`);
    return json({ ok: true });
  }

  return fail(404, 'not found');
}
