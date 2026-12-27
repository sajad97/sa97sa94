// Routes the app uses: bookings, discount codes, flight search, and sign-in
// with a phone number and a one-time code.

import { prepare, getSettings, bookingOut } from './db.js';
import { searchFlights, duffelKey } from './flights.js';
import { airlineRules } from './suppliers.js';
import { sendOtp, whatsappReady, telegram, newBookingText } from './notify.js';
import { json, fail, str, now, randomHex, sha256, otpCode, sameSecret, normPhone, allow, bearer } from './util.js';
import { customerSupport } from './support.js';
import { publicTours, cleanBookedTour } from './tours.js';

const TYPES = ['flight', 'hotel', 'visa', 'esim', 'tour'];
const DAY = 86400000;

/** The customer a session token belongs to, or null. */
async function customerOf(request, db) {
  const token = bearer(request);
  if (!token) return null;
  const row = await db.prepare('SELECT phone, expires FROM customer_sessions WHERE token_hash = ?')
    .bind(await sha256(token)).first();
  if (!row || row.expires < Date.now()) return null;
  return db.prepare('SELECT phone, name FROM customers WHERE phone = ?').bind(row.phone).first();
}

// What the customer may see of a booking: everything but the staff note and
// the supplier's fare details.
const forCustomer = (r) => {
  const b = bookingOut(r, true);
  delete b.extra.fares;
  return { ...b, note: undefined };
};

/** What an invoice shows: the booking, the agency's details and a number. */
export async function invoiceData(db, row) {
  const s = await getSettings(db);
  const b = forCustomer(row);
  delete b.key;
  return {
    number: `INV-${row.id.slice(2)}`,
    issued_at: row.created_at,
    paid: row.status === 'confirmed' || row.status === 'issued',
    booking: b,
    company: {
      name: s.company_name, address: s.company_address, tax_id: s.tax_id,
      phone: s.phone, whatsapp: s.whatsapp, email: s.email,
    },
  };
}

// Saved traveler records: only the fields the app uses, within sane sizes.
function cleanTravelers(list) {
  if (!Array.isArray(list)) return [];
  return list.slice(0, 30).map((x) => ({
    id: str(x?.id, 30), first: str(x?.first, 60), last: str(x?.last, 60),
    passport: str(x?.passport, 20), type: ['adult', 'child', 'infant'].includes(x?.type) ? x.type : 'adult',
    gender: ['M', 'F'].includes(x?.gender) ? x.gender : '', birth: str(x?.birth, 10),
    nationality: str(x?.nationality, 40), expiry: str(x?.expiry, 10), updated: Number(x?.updated) || 0,
  })).filter((x) => x.id && x.first);
}

async function readTicket(db, id) {
  const { results } = await db.prepare('SELECT data FROM ticket_chunks WHERE booking_id = ? ORDER BY idx').bind(id).all();
  return new Blob(results.map((r) => new Uint8Array(r.data)), { type: 'application/pdf' });
}

export const ticketResponse = async (db, row, inline = false) =>
  new Response(await readTicket(db, row.id), {
    headers: {
      'Content-Type': 'application/pdf',
      'Content-Disposition': `${inline ? 'inline' : 'attachment'}; filename="ticket-${row.id}.pdf"`,
      'Cache-Control': 'private, no-store',
      'Access-Control-Allow-Origin': '*',
    },
  });

export async function customerApi(request, env, ctx, path, url) {
  const db = env.DB;
  const method = request.method;
  const body = method === 'GET' ? {} : await request.json().catch(() => ({}));
  const ip = request.headers.get('CF-Connecting-IP') || 'local';

  if (path === '/config' && method === 'GET') {
    const s = await getSettings(db);
    return json({
      whatsapp: s.whatsapp, phone: s.phone, email: s.email,
      live_prices: s.price_source === 'live' && !!duffelKey(env, s),
      login: whatsappReady(env, s) || env.OTP_DEMO === '1',
    });
  }

  if (path.startsWith('/tours') && method === 'GET') return publicTours(db, path);

  if (path === '/discount' && method === 'POST') {
    if (!(await allow(db, `code:${ip}`, 30, 3600))) return fail(429, 'too many attempts');
    const s = await getSettings(db);
    return json({ percent: s.codes[str(body.code, 30).toUpperCase()] || 0 });
  }

  if (path === '/flights' && method === 'GET') {
    const s = await getSettings(db);
    if (s.price_source !== 'live' || !duffelKey(env, s)) return json({ source: 'mock' });
    const p = url.searchParams;
    const q = {
      from: str(p.get('from'), 3).toUpperCase(), to: str(p.get('to'), 3).toUpperCase(),
      date: str(p.get('date'), 10), cabin: +p.get('cabin') || 0,
      adults: Math.min(9, Math.max(1, +p.get('adults') || 1)),
      children: Math.min(8, Math.max(0, +p.get('children') || 0)),
      infants: Math.min(4, Math.max(0, +p.get('infants') || 0)),
    };
    if (!/^[A-Z]{3}$/.test(q.from) || !/^[A-Z]{3}$/.test(q.to) || !/^\d{4}-\d{2}-\d{2}$/.test(q.date)) {
      return fail(400, 'invalid search');
    }
    if (!(await allow(db, `search:${ip}`, 60, 600))) return fail(429, 'too many searches');
    // The same search within five minutes is answered from the cache.
    const cacheKey = new Request(`https://cache.journeygate/flights?${new URLSearchParams(Object.entries(q))}`);
    const cache = caches.default;
    const hit = await cache.match(cacheKey);
    if (hit) return hit;
    try {
      const res = json({ source: 'live', flights: await searchFlights(env, s, q, await airlineRules(db)) });
      res.headers.set('Cache-Control', 'max-age=300');
      ctx.waitUntil(cache.put(cacheKey, res.clone()));
      res.headers.set('Cache-Control', 'no-store');
      return res;
    } catch (e) {
      console.error(e);
      return fail(502, 'flight search failed');
    }
  }

  // ------------------------------------------------------------------ sign in
  if (path === '/auth/otp' && method === 'POST') {
    const phone = normPhone(body.phone);
    if (!phone) return fail(400, 'invalid phone');
    const demo = env.OTP_DEMO === '1';
    if (!whatsappReady(env, await getSettings(db)) && !demo) return fail(503, 'login unavailable');
    if (!(await allow(db, `otp:${phone}`, 5, 3600)) || !(await allow(db, `otpip:${ip}`, 20, 3600))) {
      return fail(429, 'too many codes');
    }
    const code = otpCode();
    await db.prepare(`INSERT INTO otp (phone, code_hash, expires, attempts) VALUES (?, ?, ?, 0)
      ON CONFLICT(phone) DO UPDATE SET code_hash = excluded.code_hash, expires = excluded.expires, attempts = 0`)
      .bind(phone, await sha256(`${phone}:${code}`), Date.now() + 10 * 60000).run();
    if (demo) {
      // Local testing only: the code goes to the worker log instead of WhatsApp.
      console.log(`OTP for ${phone}: ${code}`);
    } else {
      try {
        await sendOtp(env, await getSettings(db), phone, code);
      } catch (e) {
        console.error(e);
        // Kept for the admin panel so staff can see why WhatsApp refused.
        await db.prepare(`INSERT INTO settings (k, v) VALUES ('wa_error', ?) ON CONFLICT(k) DO UPDATE SET v = excluded.v`)
          .bind(JSON.stringify({ at: now(), error: String(e.message || e).slice(0, 400) })).run();
        return fail(502, 'could not send code');
      }
    }
    await db.prepare("DELETE FROM settings WHERE k = 'wa_error'").run();
    return json({ ok: true, phone });
  }

  if (path === '/auth/verify' && method === 'POST') {
    const phone = normPhone(body.phone);
    const row = phone && await db.prepare('SELECT * FROM otp WHERE phone = ?').bind(phone).first();
    if (!row || row.expires < Date.now()) return fail(400, 'code expired');
    if (row.attempts >= 5) return fail(429, 'too many attempts');
    await db.prepare('UPDATE otp SET attempts = attempts + 1 WHERE phone = ?').bind(phone).run();
    if (!(await sameSecret(await sha256(`${phone}:${str(body.code, 6)}`), row.code_hash))) {
      return fail(400, 'wrong code');
    }
    await db.prepare('DELETE FROM otp WHERE phone = ?').bind(phone).run();
    const t = now();
    await db.prepare(`INSERT INTO customers (phone, name, created_at, last_login) VALUES (?, ?, ?, ?)
      ON CONFLICT(phone) DO UPDATE SET last_login = excluded.last_login`)
      .bind(phone, str(body.name, 80), t, t).run();
    const token = randomHex();
    await db.prepare('INSERT INTO customer_sessions (token_hash, phone, expires) VALUES (?, ?, ?)')
      .bind(await sha256(token), phone, Date.now() + 180 * DAY).run();
    const c = await db.prepare('SELECT phone, name FROM customers WHERE phone = ?').bind(phone).first();
    return json({ token, phone: c.phone, name: c.name });
  }

  if (path === '/auth/logout' && method === 'POST') {
    await db.prepare('DELETE FROM customer_sessions WHERE token_hash = ?').bind(await sha256(bearer(request))).run();
    return json({ ok: true });
  }

  if (path === '/me' && (method === 'GET' || method === 'PUT')) {
    const me = await customerOf(request, db);
    if (!me) return fail(401, 'signed out');
    if (method === 'PUT') {
      me.name = str(body.name, 80);
      await db.prepare('UPDATE customers SET name = ? WHERE phone = ?').bind(me.name, me.phone).run();
    }
    return json(me);
  }

  // Every booking of the signed-in customer, from any device.
  if (path === '/me/bookings' && method === 'GET') {
    const me = await customerOf(request, db);
    if (!me) return fail(401, 'signed out');
    const { results } = await db.prepare(
      'SELECT * FROM bookings WHERE customer_phone = ? ORDER BY created_at DESC LIMIT 500').bind(me.phone).all();
    return json({ bookings: results.map(forCustomer) });
  }

  // Saved travelers follow the account to every device. The app sends its
  // whole list; the newest copy of each traveler wins.
  if (path === '/me/travelers' && (method === 'GET' || method === 'PUT')) {
    const me = await customerOf(request, db);
    if (!me) return fail(401, 'signed out');
    const row = await db.prepare('SELECT data FROM saved_travelers WHERE phone = ?').bind(me.phone).first();
    let list = row ? JSON.parse(row.data) : [];
    if (method === 'PUT') {
      const byId = new Map(list.map((x) => [x.id, x]));
      for (const x of cleanTravelers(body.travelers)) {
        if (!byId.has(x.id) || (byId.get(x.id).updated || 0) <= x.updated) byId.set(x.id, x);
      }
      const removed = new Set(Array.isArray(body.removed) ? body.removed.map((x) => str(x, 30)) : []);
      list = [...byId.values()].filter((x) => !removed.has(x.id)).slice(0, 30);
      await db.prepare(`INSERT INTO saved_travelers (phone, data, updated_at) VALUES (?, ?, ?)
        ON CONFLICT(phone) DO UPDATE SET data = excluded.data, updated_at = excluded.updated_at`)
        .bind(me.phone, JSON.stringify(list), now()).run();
    }
    return json({ travelers: list });
  }

  // Bookings made as a guest join the account once the customer signs in.
  if (path === '/me/claim' && method === 'POST') {
    const me = await customerOf(request, db);
    if (!me) return fail(401, 'signed out');
    const items = Array.isArray(body.items) ? body.items.slice(0, 100) : [];
    for (const it of items) {
      await db.prepare("UPDATE bookings SET customer_phone = ? WHERE id = ? AND key = ? AND customer_phone = ''")
        .bind(me.phone, str(it.id, 12), str(it.key, 64)).run();
    }
    return json({ ok: true });
  }

  // ----------------------------------------------------------------- bookings
  if (path === '/bookings' && method === 'POST') {
    const b = {
      id: str(body.id, 12), key: str(body.key, 64), type: str(body.type, 10),
      title: str(body.title, 200), subtitle: str(body.subtitle, 200),
      date: str(body.date, 40), method: str(body.method, 80),
      name: str(body.name, 80), phone: str(body.phone, 30),
    };
    const lines = Array.isArray(body.lines) ? body.lines.slice(0, 40).map((l) => str(l, 300)) : [];
    const amount = Number.isInteger(body.amount) && body.amount >= 0 ? body.amount : -1;
    const details = body.extra && typeof body.extra === 'object' ? body.extra : {};
    if (b.type === 'tour') details.tour = cleanBookedTour(details.tour);
    const extra = JSON.stringify(details);
    if (!/^JG[A-Z0-9]{6}$/.test(b.id) || b.key.length < 16 || !TYPES.includes(b.type) ||
        !b.title || !b.name || !b.phone || amount < 0 || (b.type === 'tour' && !details.tour) || extra.length > 12000 ||
        Number.isNaN(Date.parse(b.date))) {
      return fail(400, 'invalid booking');
    }
    if (!(await allow(db, `book:${ip}`, 30, 3600))) return fail(429, 'too many bookings');
    const me = await customerOf(request, db);
    const t = now();
    // A repeat of the same booking (the app retries until it gets through) is ignored.
    const r = await db.prepare(
      `INSERT OR IGNORE INTO bookings (id,key,type,title,subtitle,date,amount,method,lines,name,phone,created_at,updated_at,customer_phone,extra)
       VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)`)
      .bind(b.id, b.key, b.type, b.title, b.subtitle, b.date, amount, b.method,
        JSON.stringify(lines), b.name, b.phone, t, t, me?.phone || '', extra).run();
    const saved = await db.prepare('SELECT key FROM bookings WHERE id = ?').bind(b.id).first();
    if (saved.key !== b.key) return fail(409, 'reference already used');
    if (r.meta.changes) {
      ctx.waitUntil(getSettings(db).then((s) => telegram(env, s, newBookingText({ ...b, amount }, url.origin))));
    }
    return json({ ok: true });
  }

  // The app asks for the status, ticket and news of its bookings; each needs its key.
  if (path === '/bookings/status' && method === 'POST') {
    const items = Array.isArray(body.items) ? body.items.slice(0, 100) : [];
    const statuses = {}, tickets = {}, tracking = {}, ids = [];
    for (const it of items) {
      const row = await db.prepare('SELECT id, status, ticket_size, tracking FROM bookings WHERE id = ? AND key = ?')
        .bind(str(it.id, 12), str(it.key, 64)).first();
      if (!row) continue;
      statuses[row.id] = row.status;
      tickets[row.id] = row.ticket_size > 0;
      tracking[row.id] = JSON.parse(row.tracking || '{}');
      ids.push(row.id);
    }
    let notifications = [];
    if (ids.length) {
      const { results } = await db.prepare(
        `SELECT id, booking_id, kind, at FROM notifications WHERE booking_id IN (${ids.map(() => '?').join(',')})
         ORDER BY id DESC LIMIT 100`).bind(...ids).all();
      notifications = results;
    }
    return json({ statuses, tickets, tracking, notifications });
  }

  if (path === '/bookings/cancel' && method === 'POST') {
    const row = await db.prepare('SELECT * FROM bookings WHERE id = ? AND key = ?')
      .bind(str(body.id, 12), str(body.key, 64)).first();
    if (!row) return fail(404, 'not found');
    if (row.status === 'issued') return fail(409, 'ticket already issued');
    if (row.status !== 'canceled') {
      await db.prepare("UPDATE bookings SET status = 'canceled', updated_at = ? WHERE id = ?").bind(now(), row.id).run();
      ctx.waitUntil(getSettings(db).then((s) => telegram(env, s, `❌ ألغى الزبون الحجز ${row.id}\n${row.title}\n${row.name} · ${row.phone}`)));
    }
    return json({ ok: true });
  }

  const tm = path.match(/^\/bookings\/(JG[A-Z0-9]{6})\/(ticket|invoice)$/);
  if (tm && method === 'GET') {
    const row = await db.prepare('SELECT * FROM bookings WHERE id = ?').bind(tm[1]).first();
    const key = url.searchParams.get('key') || '';
    const me = row && !key ? await customerOf(request, db) : null;
    const mine = row && ((key && await sameSecret(key, row.key)) || (me && me.phone === row.customer_phone));
    if (!mine) return fail(404, 'not found');
    if (tm[2] === 'invoice') return json(await invoiceData(db, row));
    if (!row.ticket_size) return fail(404, 'not found');
    return ticketResponse(db, row, url.searchParams.has('view'));
  }

  if (path.startsWith('/support')) {
    return customerSupport(request, env, ctx, path, url, body, await customerOf(request, db));
  }

  return null;
}

export { prepare };
