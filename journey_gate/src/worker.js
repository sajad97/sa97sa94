// Journey Gate backend: stores booking requests sent by the app and serves the
// admin panel's API. Static files (landing, web app, admin page) come from the
// assets binding; only /api/* reaches this code.

const STATUSES = ['active', 'confirmed', 'issued', 'canceled'];
const TYPES = ['flight', 'hotel', 'visa', 'esim'];

const DEFAULT_SETTINGS = {
  whatsapp: '9647700000000',
  phone: '+9647700000000',
  email: 'info@journeygate.app',
  codes: { GATE10: 10 },
};

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET,POST,PATCH,PUT,OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type,Authorization',
};

const json = (data, status = 200) =>
  new Response(JSON.stringify(data), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store', ...CORS },
  });

const fail = (status, error) => json({ error }, status);

const str = (v, max) => (typeof v === 'string' ? v.trim().slice(0, max) : '');

let ready = false;
async function prepare(db) {
  if (ready) return;
  await db.batch([
    db.prepare(`CREATE TABLE IF NOT EXISTS bookings (
      id TEXT PRIMARY KEY, key TEXT NOT NULL, type TEXT NOT NULL,
      title TEXT NOT NULL, subtitle TEXT NOT NULL, date TEXT NOT NULL,
      amount INTEGER NOT NULL, method TEXT NOT NULL, lines TEXT NOT NULL,
      name TEXT NOT NULL, phone TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'active',
      note TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL, updated_at TEXT NOT NULL)`),
    db.prepare('CREATE TABLE IF NOT EXISTS settings (k TEXT PRIMARY KEY, v TEXT NOT NULL)'),
  ]);
  ready = true;
}

async function getSettings(db) {
  const row = await db.prepare("SELECT v FROM settings WHERE k = 'main'").first();
  return { ...DEFAULT_SETTINGS, ...(row ? JSON.parse(row.v) : {}) };
}

// Constant-time comparison so the password cannot be guessed by timing.
async function sameSecret(a, b) {
  const enc = new TextEncoder();
  const [x, y] = await Promise.all([
    crypto.subtle.digest('SHA-256', enc.encode(a)),
    crypto.subtle.digest('SHA-256', enc.encode(b)),
  ]);
  const u = new Uint8Array(x), v = new Uint8Array(y);
  let diff = 0;
  for (let i = 0; i < u.length; i++) diff |= u[i] ^ v[i];
  return diff === 0;
}

async function isAdmin(request, env) {
  const given = (request.headers.get('Authorization') || '').replace(/^Bearer /, '');
  return !!env.ADMIN_PASSWORD && !!given && sameSecret(given, env.ADMIN_PASSWORD);
}

const publicBooking = (r) => ({ ...r, key: undefined, lines: JSON.parse(r.lines) });

async function api(request, env, path) {
  const db = env.DB;
  const method = request.method;
  const body = method === 'GET' ? {} : await request.json().catch(() => ({}));

  // ------------------------------------------------------------ public (app)
  if (path === '/config' && method === 'GET') {
    const s = await getSettings(db);
    return json({ whatsapp: s.whatsapp, phone: s.phone, email: s.email });
  }

  if (path === '/discount' && method === 'POST') {
    const s = await getSettings(db);
    return json({ percent: s.codes[str(body.code, 30).toUpperCase()] || 0 });
  }

  if (path === '/bookings' && method === 'POST') {
    const b = {
      id: str(body.id, 12), key: str(body.key, 64), type: str(body.type, 10),
      title: str(body.title, 200), subtitle: str(body.subtitle, 200),
      date: str(body.date, 40), method: str(body.method, 80),
      name: str(body.name, 80), phone: str(body.phone, 30),
    };
    const lines = Array.isArray(body.lines) ? body.lines.slice(0, 40).map((l) => str(l, 300)) : [];
    const amount = Number.isInteger(body.amount) && body.amount >= 0 ? body.amount : -1;
    if (!/^JG[A-Z0-9]{6}$/.test(b.id) || b.key.length < 16 || !TYPES.includes(b.type) ||
        !b.title || !b.name || !b.phone || amount < 0 || Number.isNaN(Date.parse(b.date))) {
      return fail(400, 'invalid booking');
    }
    const now = new Date().toISOString();
    // A repeat of the same booking (the app retries until it gets through) is ignored.
    await db.prepare(
      `INSERT OR IGNORE INTO bookings (id,key,type,title,subtitle,date,amount,method,lines,name,phone,created_at,updated_at)
       VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)`)
      .bind(b.id, b.key, b.type, b.title, b.subtitle, b.date, amount, b.method,
        JSON.stringify(lines), b.name, b.phone, now, now).run();
    const saved = await db.prepare('SELECT key FROM bookings WHERE id = ?').bind(b.id).first();
    if (saved.key !== b.key) return fail(409, 'reference already used');
    return json({ ok: true });
  }

  // The app asks for the current status of its own bookings; each needs its key.
  if (path === '/bookings/status' && method === 'POST') {
    const items = Array.isArray(body.items) ? body.items.slice(0, 50) : [];
    const out = {};
    for (const it of items) {
      const row = await db.prepare('SELECT status FROM bookings WHERE id = ? AND key = ?')
        .bind(str(it.id, 12), str(it.key, 64)).first();
      if (row) out[it.id] = row.status;
    }
    return json({ statuses: out });
  }

  if (path === '/bookings/cancel' && method === 'POST') {
    const r = await db.prepare(
      "UPDATE bookings SET status = 'canceled', updated_at = ? WHERE id = ? AND key = ?")
      .bind(new Date().toISOString(), str(body.id, 12), str(body.key, 64)).run();
    return r.meta.changes ? json({ ok: true }) : fail(404, 'not found');
  }

  // ------------------------------------------------------------------- admin
  if (!path.startsWith('/admin/')) return fail(404, 'not found');
  if (!env.ADMIN_PASSWORD) return fail(503, 'admin password is not set');
  if (!(await isAdmin(request, env))) return fail(401, 'unauthorized');

  if (path === '/admin/bookings' && method === 'GET') {
    const { results } = await db.prepare(
      'SELECT * FROM bookings ORDER BY created_at DESC LIMIT 2000').all();
    return json({ bookings: results.map(publicBooking) });
  }

  const m = path.match(/^\/admin\/bookings\/(JG[A-Z0-9]{6})$/);
  if (m && method === 'PATCH') {
    const row = await db.prepare('SELECT * FROM bookings WHERE id = ?').bind(m[1]).first();
    if (!row) return fail(404, 'not found');
    const status = STATUSES.includes(body.status) ? body.status : row.status;
    const note = typeof body.note === 'string' ? str(body.note, 1000) : row.note;
    const now = new Date().toISOString();
    await db.prepare('UPDATE bookings SET status = ?, note = ?, updated_at = ? WHERE id = ?')
      .bind(status, note, now, m[1]).run();
    return json({ booking: publicBooking({ ...row, status, note, updated_at: now }) });
  }

  if (path === '/admin/settings' && method === 'GET') return json(await getSettings(db));

  if (path === '/admin/settings' && method === 'PUT') {
    const codes = {};
    for (const [k, v] of Object.entries(body.codes || {}).slice(0, 50)) {
      const code = str(k, 30).toUpperCase(), pct = Number(v);
      if (/^[A-Z0-9]{3,30}$/.test(code) && Number.isInteger(pct) && pct >= 1 && pct <= 90) codes[code] = pct;
    }
    const s = {
      whatsapp: str(body.whatsapp, 20).replace(/\D/g, ''),
      phone: str(body.phone, 20),
      email: str(body.email, 80),
      codes,
    };
    if (!s.whatsapp || !s.phone) return fail(400, 'whatsapp and phone are required');
    await db.prepare("INSERT INTO settings (k, v) VALUES ('main', ?) ON CONFLICT(k) DO UPDATE SET v = excluded.v")
      .bind(JSON.stringify(s)).run();
    return json(s);
  }

  return fail(404, 'not found');
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (!url.pathname.startsWith('/api/')) return env.ASSETS.fetch(request);
    if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });
    try {
      await prepare(env.DB);
      return await api(request, env, url.pathname.slice(4));
    } catch (e) {
      console.error(e);
      return fail(500, 'server error');
    }
  },
};
