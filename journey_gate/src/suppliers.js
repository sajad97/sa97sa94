// The companies the agency buys from (airlines, consolidators, hotels…): how
// each one is reached, and its account. An account is a list of movements;
// the balance is their sum, in the company's own currency. Amounts are kept in
// hundredths. Each movement also keeps its value in IQD at that day's rate, so
// a later change of rate never rewrites the profit of old bookings.
//
// Owners manage everything. Agents can pick a company and record what a
// booking cost, but do not see balances or profit.

import { getSettings, saveKey } from './db.js';
import { checkDuffel, duffelKey } from './flights.js';
import { telegram } from './notify.js';
import { json, fail, str, now, randomHex } from './util.js';

const KINDS = ['airline', 'agency', 'hotel', 'other'];
const LINKS = ['portal', 'duffel', 'gds', 'contact'];
// Movement → its effect on the balance held with the company.
const SIGN = { __proto__: null, deposit: 1, refund: 1, commission: 1, ticket: -1, fee: -1 };
const MOVE_AR = { deposit: 'إيداع', refund: 'استرجاع', commission: 'عمولة', ticket: 'شراء', fee: 'رسوم' };
const signed = `CASE WHEN kind IN ('deposit', 'refund', 'commission') THEN 1 ELSE -1 END`;
const isDay = (s) => /^\d{4}-\d{2}-\d{2}$/.test(s || '') && !isNaN(Date.parse(s));
const today = () => new Date(Date.now() + 3 * 3600000).toISOString().slice(0, 10);
const cents = (v, max = 1e10) => { const n = Number(v); return n >= 0 && n <= max ? Math.round(n * 100) : null; };

function clean(b, settings) {
  const s = {
    kind: KINDS.includes(b.kind) ? b.kind : 'airline',
    name: str(b.name, 80), name_en: str(b.name_en, 80),
    code: str(b.code, 2).toUpperCase(),
    link: LINKS.includes(b.link) ? b.link : 'portal',
    portal: str(b.portal, 300), account: str(b.account, 80), agency_no: str(b.agency_no, 40),
    contact: str(b.contact, 80), phone: str(b.phone, 30), email: str(b.email, 100), note: str(b.note, 1000),
    currency: str(b.currency, 3).toUpperCase() || 'USD',
    credit: cents(b.credit || 0), alert: cents(b.alert || 0),
    // Live search only: hide this airline, or give it its own profit margin.
    hidden: b.hidden === true,
    markup: b.markup === null || b.markup === undefined || b.markup === '' ? null : Number(b.markup),
  };
  if (!s.name) return { error: 'company name is required' };
  if (s.kind === 'airline' && !/^[A-Z0-9]{2}$/.test(s.code)) return { error: 'invalid airline code' };
  if (s.kind !== 'airline') { s.code = ''; s.hidden = false; s.markup = null; }
  if (s.portal && !/^https?:\/\/[^\s"'<>]+$/i.test(s.portal)) return { error: 'invalid portal link' };
  if (s.currency !== 'IQD' && !settings.fx[s.currency]) return { error: 'currency has no rate' };
  if (s.credit === null || s.alert === null) return { error: 'invalid amount' };
  if (s.markup !== null && !(s.markup >= 0 && s.markup <= 50)) return { error: 'invalid markup' };
  return { s };
}

/** Per-airline rules for live search: { TK: { hidden, markup } }. */
export async function airlineRules(db) {
  const { results } = await db.prepare('SELECT data FROM suppliers WHERE active = 1').all();
  const rules = {};
  for (const r of results) {
    const s = JSON.parse(r.data);
    if (s.kind === 'airline' && (s.hidden || s.markup !== null)) rules[s.code] = { hidden: s.hidden, markup: s.markup };
  }
  return rules;
}

const balanceOf = async (db, id) =>
  (await db.prepare(`SELECT COALESCE(SUM(amount * ${signed}), 0) AS n FROM supplier_moves WHERE supplier_id = ?`).bind(id).first()).n;

const isLow = (s, balance) => balance + s.credit < s.alert || balance + s.credit < 0;

const moveOut = (m) => ({
  id: m.id, supplier_id: m.supplier_id, booking_id: m.booking_id, kind: m.kind, sign: SIGN[m.kind],
  amount: m.amount / 100, currency: m.currency, iqd: m.iqd, ref: m.ref, note: m.note, day: m.day, by: m.staff_name,
});

async function addMove(env, db, me, log, row, b, bookingId = '') {
  const s = JSON.parse(row.data);
  const amount = cents(b.amount);
  if (!amount) return fail(400, 'invalid amount');
  if (!SIGN[b.kind]) return fail(400, 'invalid movement');
  const settings = await getSettings(db);
  const rate = s.currency === 'IQD' ? 1 : settings.fx[s.currency];
  if (!rate) return fail(400, 'currency has no rate');
  const before = await balanceOf(db, row.id);
  const after = before + amount * SIGN[b.kind];
  await db.prepare(`INSERT INTO supplier_moves (supplier_id, booking_id, kind, amount, currency, iqd, ref, note, day, staff_name, at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`)
    .bind(row.id, bookingId, b.kind, amount, s.currency, Math.round((amount / 100) * rate), str(b.ref, 60), str(b.note, 300),
      isDay(b.day) ? b.day : today(), me.name, now()).run();
  await log(db, me, 'supplier_move', bookingId || s.name, `${MOVE_AR[b.kind]} ${amount / 100} ${s.currency}${bookingId ? ` · ${s.name}` : ''}`);
  if (isLow(s, after) && !isLow(s, before)) {
    await telegram(env, settings, `⚠️ رصيد ${s.name} منخفض: ${after / 100} ${s.currency}`).catch(() => {});
  }
  return null;
}

/** What a booking cost. Profit is for owners only. */
async function bookingCosts(db, booking, owner) {
  const { results } = await db.prepare(`SELECT m.*, json_extract(s.data, '$.name') AS supplier FROM supplier_moves m
      LEFT JOIN suppliers s ON s.id = m.supplier_id WHERE m.booking_id = ? ORDER BY m.id`).bind(booking.id).all();
  const cost = -results.reduce((n, m) => n + m.iqd * SIGN[m.kind], 0);
  const sold = booking.status === 'canceled' ? 0 : booking.amount;
  return {
    moves: results.map((m) => ({ ...moveOut(m), supplier: m.supplier || '' })),
    ...(owner ? { cost, profit: results.length ? sold - cost : null } : {}),
  };
}

export async function adminSuppliers(request, env, path, body, me, log) {
  const db = env.DB, method = request.method, owner = me.role === 'owner';

  // --------------------------------------------- the cost of one booking
  const bm = path.match(/^\/bookings\/(JG[A-Z0-9]{6})\/costs$/);
  if (bm) {
    const booking = await db.prepare('SELECT id, amount, status FROM bookings WHERE id = ?').bind(bm[1]).first();
    if (!booking) return fail(404, 'not found');
    if (method === 'POST') {
      if (!['ticket', 'fee', 'refund'].includes(body.kind)) return fail(400, 'invalid movement');
      const row = await db.prepare('SELECT * FROM suppliers WHERE id = ? AND active = 1').bind(str(body.supplier, 40)).first();
      if (!row) return fail(400, 'choose the company');
      const bad = await addMove(env, db, me, log, row, body, booking.id);
      if (bad) return bad;
    } else if (method !== 'GET') return null;
    return json(await bookingCosts(db, booking, owner));
  }

  if (path === '/suppliers' && method === 'GET') {
    const { results } = await db.prepare('SELECT * FROM suppliers ORDER BY active DESC, created_at').all();
    if (!owner) {
      return json({ suppliers: results.filter((r) => r.active).map((r) => {
        const s = JSON.parse(r.data);
        return { id: r.id, name: s.name, code: s.code, currency: s.currency, portal: s.portal };
      }) });
    }
    const settings = await getSettings(db);
    const month = today().slice(0, 7);
    const [sums, profit] = await Promise.all([
      db.prepare(`SELECT supplier_id, SUM(amount * ${signed}) AS balance, COUNT(*) AS moves,
          SUM(CASE WHEN kind = 'ticket' AND substr(day, 1, 7) = ? THEN amount ELSE 0 END) AS month
        FROM supplier_moves GROUP BY supplier_id`).bind(month).all(),
      // Bookings made this month whose cost is recorded.
      db.prepare(`SELECT COUNT(*) AS n, COALESCE(SUM((CASE WHEN b.status = 'canceled' THEN 0 ELSE b.amount END) + c.net), 0) AS profit
        FROM (SELECT booking_id, SUM(iqd * ${signed}) AS net FROM supplier_moves WHERE booking_id != '' GROUP BY booking_id) c
        JOIN bookings b ON b.id = c.booking_id
        WHERE substr(datetime(b.created_at, '+3 hours'), 1, 7) = ?`).bind(month).first(),
    ]);
    const by = Object.fromEntries(sums.results.map((r) => [r.supplier_id, r]));
    const key = duffelKey(env, settings);
    return json({
      suppliers: results.map((r) => {
        const s = JSON.parse(r.data), t = by[r.id] || { balance: 0, moves: 0, month: 0 };
        return {
          ...s, id: r.id, active: !!r.active, credit: s.credit / 100, alert: s.alert / 100,
          balance: t.balance / 100, month: t.month / 100, moves: t.moves,
          low: !!r.active && t.moves > 0 && isLow(s, t.balance),
        };
      }),
      fx: settings.fx, profit: profit.profit, profit_count: profit.n,
      duffel: { set: !!key, saved: !!settings.keys.duffel && !env.DUFFEL_TOKEN, test: key.startsWith('duffel_test_'), live: settings.price_source === 'live' },
    });
  }
  if (path !== '/duffel' && !path.startsWith('/duffel/') && path !== '/suppliers' && !path.startsWith('/suppliers/')) return null;
  if (!owner) return fail(403, 'owners only');

  // ------------------------------------------------------------- Duffel key
  // Write-only, like the MSG91 key: checked with Duffel before it is saved.
  if (path === '/duffel' && method === 'PUT') {
    const key = str(body.key, 300);
    if (!/^duffel_(test|live)_[A-Za-z0-9_-]{10,}$/.test(key)) return fail(400, 'invalid duffel key');
    const error = await checkDuffel(env, key);
    if (error) return fail(400, error);
    await saveKey(db, 'duffel', key);
    await log(db, me, 'settings', 'settings', 'مفتاح Duffel');
    return json({ ok: true, test: key.startsWith('duffel_test_') });
  }
  if (path === '/duffel' && method === 'DELETE') {
    await saveKey(db, 'duffel', '');
    await log(db, me, 'settings', 'settings', 'حذف مفتاح Duffel');
    return json({ ok: true });
  }
  if (path === '/duffel/test' && method === 'POST') {
    const key = duffelKey(env, await getSettings(db));
    const error = key ? await checkDuffel(env, key) : 'duffel key is not set';
    return error ? fail(400, error) : json({ ok: true });
  }

  // -------------------------------------------------------------- movements
  const mm = path.match(/^\/suppliers\/([a-z0-9]{3,40})\/moves(?:\/(\d+))?$/);
  if (mm) {
    const row = await db.prepare('SELECT * FROM suppliers WHERE id = ?').bind(mm[1]).first();
    if (!row) return fail(404, 'not found');
    if (mm[2] && method === 'DELETE') {
      const m = await db.prepare('SELECT * FROM supplier_moves WHERE id = ? AND supplier_id = ?').bind(+mm[2], row.id).first();
      if (!m) return fail(404, 'not found');
      await db.prepare('DELETE FROM supplier_moves WHERE id = ?').bind(m.id).run();
      await log(db, me, 'supplier_move_delete', m.booking_id || JSON.parse(row.data).name, `${MOVE_AR[m.kind]} ${m.amount / 100} ${m.currency} · ${m.day}`);
    } else if (!mm[2] && method === 'POST') {
      const bad = await addMove(env, db, me, log, row, body);
      if (bad) return bad;
    } else if (method !== 'GET') return null;
    const { results } = await db.prepare('SELECT * FROM supplier_moves WHERE supplier_id = ? ORDER BY day DESC, id DESC LIMIT 1000').bind(row.id).all();
    return json({ moves: results.map(moveOut), balance: (await balanceOf(db, row.id)) / 100 });
  }

  // -------------------------------------------------------------- companies
  const m = path.match(/^\/suppliers(?:\/([a-z0-9]{3,40}))?$/);
  if (!m) return null;
  const old = m[1] ? await db.prepare('SELECT * FROM suppliers WHERE id = ?').bind(m[1]).first() : null;
  if (m[1] && !old) return fail(404, 'not found');
  const used = old ? (await db.prepare('SELECT COUNT(*) AS n FROM supplier_moves WHERE supplier_id = ?').bind(old.id).first()).n : 0;

  if (old && method === 'PATCH') {
    const active = body.active === true ? 1 : 0;
    await db.prepare('UPDATE suppliers SET active = ?, updated_at = ? WHERE id = ?').bind(active, now(), old.id).run();
    await log(db, me, 'supplier', JSON.parse(old.data).name, active ? 'تفعيل' : 'إيقاف');
    return json({ ok: true });
  }
  if (old && method === 'DELETE') {
    if (used) return fail(409, 'company has movements');
    await db.prepare('DELETE FROM suppliers WHERE id = ?').bind(old.id).run();
    await log(db, me, 'supplier_delete', JSON.parse(old.data).name);
    return json({ ok: true });
  }
  if ((old && method === 'PUT') || (!old && method === 'POST')) {
    const { s, error } = clean(body, await getSettings(db));
    if (error) return fail(400, error);
    if (used && s.currency !== JSON.parse(old.data).currency) return fail(409, 'currency is in use');
    if (s.kind === 'airline') {
      const twin = await db.prepare(`SELECT id FROM suppliers WHERE id != ? AND json_extract(data, '$.kind') = 'airline' AND json_extract(data, '$.code') = ?`)
        .bind(old?.id || '', s.code).first();
      if (twin) return fail(409, 'airline already added');
    }
    const t = now(), id = old?.id || `s${randomHex(6)}`;
    if (old) await db.prepare('UPDATE suppliers SET data = ?, updated_at = ? WHERE id = ?').bind(JSON.stringify(s), t, id).run();
    else await db.prepare('INSERT INTO suppliers (id, data, active, created_at, updated_at) VALUES (?, ?, 1, ?, ?)').bind(id, JSON.stringify(s), t, t).run();
    await log(db, me, old ? 'supplier' : 'supplier_add', s.name);
    return json({ ok: true, id });
  }
  return null;
}
