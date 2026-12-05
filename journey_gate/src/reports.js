// Sales reports for the admin panel. Days are counted in Baghdad time
// (UTC+3) and a booking belongs to the day it was made. Revenue is the value
// of confirmed and issued bookings.

import { json, fail } from './util.js';

const DAY = `substr(datetime(created_at, '+3 hours'), 1, 10)`;
const PAID = `status IN ('confirmed', 'issued')`;
const isDay = (s) => /^\d{4}-\d{2}-\d{2}$/.test(s || '');

function shift(day, days) {
  const d = new Date(day + 'T00:00:00Z');
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

async function summary(db, from, to) {
  return db.prepare(`SELECT COUNT(*) AS count,
      COALESCE(SUM(CASE WHEN ${PAID} THEN amount END), 0) AS revenue,
      COALESCE(SUM(CASE WHEN ${PAID} THEN 1 END), 0) AS paid,
      COALESCE(SUM(CASE WHEN status = 'active' THEN 1 END), 0) AS pending,
      COALESCE(SUM(CASE WHEN status = 'active' THEN amount END), 0) AS pending_value,
      COALESCE(SUM(CASE WHEN status = 'canceled' THEN 1 END), 0) AS canceled
    FROM bookings WHERE ${DAY} BETWEEN ? AND ?`).bind(from, to).first();
}

async function grouped(db, field, from, to, limit = 50) {
  const { results } = await db.prepare(`SELECT ${field} AS k, COUNT(*) AS count,
      COALESCE(SUM(CASE WHEN ${PAID} THEN amount END), 0) AS revenue
    FROM bookings WHERE ${DAY} BETWEEN ? AND ? GROUP BY k ORDER BY revenue DESC, count DESC LIMIT ${limit}`)
    .bind(from, to).all();
  return results;
}

export async function reports(db, url) {
  const p = url.searchParams;
  const today = new Date(Date.now() + 3 * 3600000).toISOString().slice(0, 10);
  const to = isDay(p.get('to')) ? p.get('to') : today;
  const from = isDay(p.get('from')) ? p.get('from') : shift(to, -29);
  if (from > to) return fail(400, 'invalid period');
  const days = Math.round((Date.parse(to) - Date.parse(from)) / 86400000) + 1;
  if (days > 731) return fail(400, 'period too long');
  const prevTo = shift(from, -1), prevFrom = shift(prevTo, -(days - 1));

  const [now, before, byType, byMethod, byDay, routes, staff, chats, customers] = await Promise.all([
    summary(db, from, to),
    summary(db, prevFrom, prevTo),
    grouped(db, 'type', from, to),
    grouped(db, 'method', from, to),
    db.prepare(`SELECT ${DAY} AS day, COUNT(*) AS count,
        COALESCE(SUM(CASE WHEN ${PAID} THEN amount END), 0) AS revenue
      FROM bookings WHERE ${DAY} BETWEEN ? AND ? GROUP BY day ORDER BY day`).bind(from, to).all(),
    db.prepare(`SELECT title AS k, COUNT(*) AS count,
        COALESCE(SUM(CASE WHEN ${PAID} THEN amount END), 0) AS revenue
      FROM bookings WHERE ${DAY} BETWEEN ? AND ? AND type = 'flight' GROUP BY title ORDER BY count DESC, revenue DESC LIMIT 10`)
      .bind(from, to).all(),
    db.prepare(`SELECT staff_name AS k, COUNT(*) AS count,
        SUM(CASE WHEN action = 'status' THEN 1 ELSE 0 END) AS statuses,
        SUM(CASE WHEN action = 'ticket' THEN 1 ELSE 0 END) AS tickets,
        SUM(CASE WHEN action = 'support_reply' THEN 1 ELSE 0 END) AS replies
      FROM audit WHERE substr(datetime(at, '+3 hours'), 1, 10) BETWEEN ? AND ? AND action != 'login'
      GROUP BY staff_name ORDER BY count DESC`).bind(from, to).all(),
    db.prepare(`SELECT COUNT(*) AS n FROM chats WHERE substr(datetime(created_at, '+3 hours'), 1, 10) BETWEEN ? AND ?`).bind(from, to).first(),
    db.prepare(`SELECT COUNT(*) AS n FROM customers WHERE substr(datetime(created_at, '+3 hours'), 1, 10) BETWEEN ? AND ?`).bind(from, to).first(),
  ]);

  return json({
    from, to, days, previous: { from: prevFrom, to: prevTo, ...before },
    ...now,
    average: now.paid ? Math.round(now.revenue / now.paid) : 0,
    by_type: byType, by_method: byMethod, by_day: byDay.results, routes: routes.results,
    staff: staff.results, new_chats: chats.n, new_customers: customers.n,
  });
}
