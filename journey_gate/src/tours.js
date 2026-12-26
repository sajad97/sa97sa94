// Tours: group departures (fixed dates, limited seats) and private trips (any
// date). Staff read them, owners edit them; the app and the site list the
// active ones. A tour is one JSON document, its uploaded photos separate rows.

import { json, fail, str, now, randomHex } from './util.js';
import { SAMPLE_TOURS } from './tours-sample.js';

const MAX_PHOTO = 900 * 1024; // below D1's 1 MB limit per value
const DAY = 86400000;
const KINDS = ['group', 'trip'];

/** Today in Baghdad, as YYYY-MM-DD, [plus] days later. */
const localDay = (plus = 0) => new Date(Date.now() + 3 * 3600000 + plus * DAY).toISOString().slice(0, 10);

let seeded = false;

// The example tours go in once. The marker stays, so deleting them is final.
async function seed(db) {
  if (seeded) return;
  const done = await db.prepare("SELECT v FROM settings WHERE k = 'tours_seeded'").first();
  if (!done) {
    // Example departures leave on Thursdays, from about three weeks ahead.
    let first = 20;
    while (new Date(`${localDay(first)}T00:00:00Z`).getUTCDay() !== 4) first++;
    const t = now();
    await db.batch([
      ...SAMPLE_TOURS.map(({ id, weeks = [], seats = 0, ...x }, i) => db.prepare(
        'INSERT OR IGNORE INTO tours (id, data, active, sort, created_at, updated_at) VALUES (?, ?, 1, ?, ?, ?)')
        .bind(id, JSON.stringify({
          ...x, sample: true,
          departures: weeks.map((w) => ({ date: localDay(first + w * 7), seats })),
        }), i, t, t)),
      db.prepare("INSERT OR IGNORE INTO settings (k, v) VALUES ('tours_seeded', ?)").bind(JSON.stringify(t)),
    ]);
  }
  seeded = true;
}

/** People booked on each departure, keyed "tour|date". */
async function bookedSeats(db) {
  const { results } = await db.prepare(
    `SELECT json_extract(extra, '$.tour.id') AS id, json_extract(extra, '$.tour.date') AS date,
       SUM(MAX(0, CAST(json_extract(extra, '$.tour.adults') AS INTEGER)) + MAX(0, CAST(json_extract(extra, '$.tour.children') AS INTEGER))) AS n
     FROM bookings WHERE type = 'tour' AND status != 'canceled' GROUP BY 1, 2`).all();
  return new Map(results.map((r) => [`${r.id}|${r.date}`, r.n || 0]));
}

const tourOut = (row, booked) => {
  const d = JSON.parse(row.data);
  return {
    ...d, id: row.id, active: !!row.active, sort: row.sort,
    departures: d.departures.map((x) => {
      const n = booked.get(`${row.id}|${x.date}`) || 0;
      return { ...x, booked: n, left: Math.max(0, x.seats - n) };
    }),
  };
};

const photoResponse = (row) => new Response(new Uint8Array(row.data), {
  headers: {
    'Content-Type': row.mime, 'X-Content-Type-Options': 'nosniff',
    'Cache-Control': 'public, max-age=31536000, immutable', 'Access-Control-Allow-Origin': '*',
  },
});

/** A booking's {id, date, adults, children, singles}, or null when malformed. */
export function cleanBookedTour(x) {
  const id = str(x?.id, 40), date = str(x?.date, 10);
  const adults = int(x?.adults, 1, 20), children = int(x?.children, 0, 20), singles = int(x?.singles, 0, 20);
  if (!/^[a-z0-9-]{3,40}$/.test(id) || !/^\d{4}-\d{2}-\d{2}$/.test(date)) return null;
  return adults === null || children === null || singles === null ? null : { id, date, adults, children, singles };
}

/** GET /tours and GET /tours/photo/<id>, open to everyone. */
export async function publicTours(db, path) {
  const pm = path.match(/^\/tours\/photo\/([a-f0-9]{24})$/);
  if (pm) {
    const row = await db.prepare('SELECT mime, data FROM tour_photos WHERE id = ?').bind(pm[1]).first();
    return row ? photoResponse(row) : fail(404, 'not found');
  }
  if (path !== '/tours') return null;
  await seed(db);
  const [{ results }, booked] = await Promise.all([
    db.prepare('SELECT * FROM tours WHERE active = 1 ORDER BY sort, created_at').all(), bookedSeats(db),
  ]);
  const from = localDay(1);
  return json({
    tours: results.map((r) => {
      const { active, sort, sample, ...x } = tourOut(r, booked);
      return {
        ...x,
        departures: x.departures.filter((d) => d.date >= from).map(({ date, seats, left }) => ({ date, seats, left })),
      };
    }),
  });
}

const list = (v, n, max) => (Array.isArray(v) ? v.map((x) => str(x, max)).filter(Boolean).slice(0, n) : []);
const int = (v, min, max) => (Number.isInteger(v) && v >= min && v <= max ? v : null);
const PHOTO = /^\/(api\/tours\/photo\/[a-f0-9]{24}|tours\/[a-z0-9-]+\.jpg)$/;

// Checks what the panel sends. Returns the document to store, or an error.
function clean(b) {
  const days = int(b.days, 1, 60), price = int(b.price, 1000, 100000000);
  const t = {
    kind: KINDS.includes(b.kind) ? b.kind : 'group',
    title: str(b.title, 120), title_en: str(b.title_en, 120),
    place: str(b.place, 80), place_en: str(b.place_en, 80), flag: str(b.flag, 8),
    from: str(b.from, 60), from_en: str(b.from_en, 60),
    summary: str(b.summary, 600), summary_en: str(b.summary_en, 600),
    hotel: str(b.hotel, 120), hotel_en: str(b.hotel_en, 120),
    days, nights: int(b.nights, 0, 60) ?? Math.max(0, (days || 1) - 1),
    price, child: int(b.child, 0, 100000000) ?? price, single: int(b.single, 0, 100000000) ?? 0,
    min: int(b.min, 1, 20) ?? 1,
    includes: list(b.includes, 20, 160), includes_en: list(b.includes_en, 20, 160),
    excludes: list(b.excludes, 20, 160), excludes_en: list(b.excludes_en, 20, 160),
    itinerary: list(b.itinerary, 60, 400), itinerary_en: list(b.itinerary_en, 60, 400),
    photos: (Array.isArray(b.photos) ? b.photos : []).slice(0, 12)
      .map((p) => ({ src: str(p?.src, 80), credit: str(p?.credit, 160), link: /^https:\/\//.test(p?.link || '') ? str(p.link, 300) : '' }))
      .filter((p) => PHOTO.test(p.src)),
    departures: [],
  };
  if (!t.title) return { error: 'tour title is required' };
  if (!days) return { error: 'tour days are required' };
  if (!price) return { error: 'tour price is required' };
  if (t.kind === 'group') {
    const seen = new Set();
    for (const d of (Array.isArray(b.departures) ? b.departures : []).slice(0, 60)) {
      const seats = int(d?.seats, 1, 500);
      if (!/^\d{4}-\d{2}-\d{2}$/.test(d?.date || '') || Number.isNaN(Date.parse(d.date)) || !seats) {
        return { error: 'invalid departure' };
      }
      if (!seen.has(d.date)) t.departures.push({ date: d.date, seats });
      seen.add(d.date);
    }
    t.departures.sort((a, c) => a.date.localeCompare(c.date));
  }
  return { tour: t };
}

const uploaded = (tour) => tour.photos.map((p) => p.src.match(/^\/api\/tours\/photo\/([a-f0-9]{24})$/)?.[1]).filter(Boolean);

function imageType(b) {
  if (b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return 'image/jpeg';
  if (b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47) return 'image/png';
  return '';
}

/** /admin/tours…: any staff member reads, only owners change. */
export async function adminTours(request, db, path, body, me, log) {
  const method = request.method;
  await seed(db);
  if (path === '/tours' && method === 'GET') {
    const [{ results }, booked] = await Promise.all([
      db.prepare('SELECT * FROM tours ORDER BY sort, created_at').all(), bookedSeats(db),
    ]);
    return json({ tours: results.map((r) => tourOut(r, booked)) });
  }
  if (me.role !== 'owner') return fail(403, 'owners only');

  if (path === '/tours/photo' && method === 'PUT') {
    const buf = new Uint8Array(await request.arrayBuffer());
    if (!buf.length || buf.length > MAX_PHOTO) return fail(413, 'photo is too large');
    const mime = imageType(buf);
    if (!mime) return fail(400, 'not a photo');
    const id = randomHex(12);
    await db.prepare('INSERT INTO tour_photos (id, mime, data, created_at) VALUES (?, ?, ?, ?)').bind(id, mime, buf, now()).run();
    return json({ src: `/api/tours/photo/${id}` });
  }

  const m = path.match(/^\/tours(?:\/([a-z0-9-]{3,40}))?$/);
  if (!m) return null;
  const old = m[1] ? await db.prepare('SELECT * FROM tours WHERE id = ?').bind(m[1]).first() : null;
  if (m[1] && !old) return fail(404, 'not found');
  const dropPhotos = async (ids) => {
    if (ids.length) await db.batch(ids.map((id) => db.prepare('DELETE FROM tour_photos WHERE id = ?').bind(id)));
  };

  // Show or hide a tour without touching anything else.
  if (old && method === 'PATCH') {
    const active = body.active === true ? 1 : 0;
    await db.prepare('UPDATE tours SET active = ?, updated_at = ? WHERE id = ?').bind(active, now(), old.id).run();
    await log(db, me, 'tour', old.id, `${active ? 'إظهار' : 'إخفاء'}: ${JSON.parse(old.data).title}`);
    return json({ ok: true });
  }
  if (old && method === 'DELETE') {
    const tour = JSON.parse(old.data);
    await db.prepare('DELETE FROM tours WHERE id = ?').bind(old.id).run();
    await dropPhotos(uploaded(tour));
    await log(db, me, 'tour_delete', old.id, tour.title);
    return json({ ok: true });
  }
  if ((old && method === 'PUT') || (!m[1] && method === 'POST')) {
    const { tour, error } = clean(body);
    if (error) return fail(400, error);
    const t = now(), id = old?.id || `t${randomHex(6)}`;
    if (old) {
      await db.prepare('UPDATE tours SET data = ?, updated_at = ? WHERE id = ?').bind(JSON.stringify(tour), t, id).run();
      const keep = new Set(uploaded(tour));
      await dropPhotos(uploaded(JSON.parse(old.data)).filter((x) => !keep.has(x)));
    } else {
      const first = await db.prepare('SELECT MIN(sort) AS n FROM tours').first();
      await db.prepare('INSERT INTO tours (id, data, active, sort, created_at, updated_at) VALUES (?, ?, 1, ?, ?, ?)')
        .bind(id, JSON.stringify(tour), (first?.n ?? 0) - 1, t, t).run();
    }
    await log(db, me, old ? 'tour' : 'tour_add', id, tour.title);
    return json({ ok: true, id });
  }
  return null;
}
