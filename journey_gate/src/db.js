// Database schema. Tables are created on first use and new columns are added
// to databases made by earlier versions, so a deploy never needs a manual step.

const TABLES = [
  `CREATE TABLE IF NOT EXISTS bookings (
    id TEXT PRIMARY KEY, key TEXT NOT NULL, type TEXT NOT NULL,
    title TEXT NOT NULL, subtitle TEXT NOT NULL, date TEXT NOT NULL,
    amount INTEGER NOT NULL, method TEXT NOT NULL, lines TEXT NOT NULL,
    name TEXT NOT NULL, phone TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'active',
    note TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL, updated_at TEXT NOT NULL)`,
  'CREATE TABLE IF NOT EXISTS settings (k TEXT PRIMARY KEY, v TEXT NOT NULL)',
  'CREATE TABLE IF NOT EXISTS ticket_chunks (booking_id TEXT NOT NULL, idx INTEGER NOT NULL, data BLOB NOT NULL, PRIMARY KEY (booking_id, idx))',
  `CREATE TABLE IF NOT EXISTS staff (
    id INTEGER PRIMARY KEY AUTOINCREMENT, username TEXT NOT NULL UNIQUE, name TEXT NOT NULL,
    role TEXT NOT NULL, pass TEXT NOT NULL, active INTEGER NOT NULL DEFAULT 1, created_at TEXT NOT NULL)`,
  'CREATE TABLE IF NOT EXISTS staff_sessions (token_hash TEXT PRIMARY KEY, staff_id INTEGER NOT NULL, expires INTEGER NOT NULL)',
  `CREATE TABLE IF NOT EXISTS audit (
    id INTEGER PRIMARY KEY AUTOINCREMENT, at TEXT NOT NULL, staff_id INTEGER NOT NULL,
    staff_name TEXT NOT NULL, action TEXT NOT NULL, target TEXT NOT NULL, detail TEXT NOT NULL)`,
  'CREATE TABLE IF NOT EXISTS customers (phone TEXT PRIMARY KEY, name TEXT NOT NULL, created_at TEXT NOT NULL, last_login TEXT NOT NULL)',
  'CREATE TABLE IF NOT EXISTS customer_sessions (token_hash TEXT PRIMARY KEY, phone TEXT NOT NULL, expires INTEGER NOT NULL)',
  'CREATE TABLE IF NOT EXISTS otp (phone TEXT PRIMARY KEY, code_hash TEXT NOT NULL, expires INTEGER NOT NULL, attempts INTEGER NOT NULL)',
  'CREATE TABLE IF NOT EXISTS notifications (id INTEGER PRIMARY KEY AUTOINCREMENT, booking_id TEXT NOT NULL, kind TEXT NOT NULL, at TEXT NOT NULL)',
  'CREATE TABLE IF NOT EXISTS limits (k TEXT PRIMARY KEY, count INTEGER NOT NULL, window_start INTEGER NOT NULL)',
  'CREATE INDEX IF NOT EXISTS notifications_booking ON notifications (booking_id)',
  // Saved travelers of a signed-in customer, kept as one JSON list.
  'CREATE TABLE IF NOT EXISTS saved_travelers (phone TEXT PRIMARY KEY, data TEXT NOT NULL, updated_at TEXT NOT NULL)',
  // Live support: one conversation per device (or account), proven by its key.
  `CREATE TABLE IF NOT EXISTS chats (
    id TEXT PRIMARY KEY, key_hash TEXT NOT NULL, name TEXT NOT NULL, phone TEXT NOT NULL,
    customer_phone TEXT NOT NULL DEFAULT '', last_at TEXT NOT NULL, last_text TEXT NOT NULL,
    unread_staff INTEGER NOT NULL DEFAULT 0, unread_customer INTEGER NOT NULL DEFAULT 0,
    closed INTEGER NOT NULL DEFAULT 0, created_at TEXT NOT NULL)`,
  `CREATE TABLE IF NOT EXISTS chat_messages (
    id INTEGER PRIMARY KEY AUTOINCREMENT, chat_id TEXT NOT NULL, sender TEXT NOT NULL,
    staff_name TEXT NOT NULL DEFAULT '', text TEXT NOT NULL, at TEXT NOT NULL)`,
  'CREATE INDEX IF NOT EXISTS chat_messages_chat ON chat_messages (chat_id, id)',
  // Tours and group departures: one JSON document each, see tours.js.
  `CREATE TABLE IF NOT EXISTS tours (
    id TEXT PRIMARY KEY, data TEXT NOT NULL, active INTEGER NOT NULL DEFAULT 1,
    sort INTEGER NOT NULL DEFAULT 0, created_at TEXT NOT NULL, updated_at TEXT NOT NULL)`,
  'CREATE TABLE IF NOT EXISTS tour_photos (id TEXT PRIMARY KEY, mime TEXT NOT NULL, data BLOB NOT NULL, created_at TEXT NOT NULL)',
  // Companies the agency buys from, and their account movements: suppliers.js.
  `CREATE TABLE IF NOT EXISTS suppliers (
    id TEXT PRIMARY KEY, data TEXT NOT NULL, active INTEGER NOT NULL DEFAULT 1,
    created_at TEXT NOT NULL, updated_at TEXT NOT NULL)`,
  `CREATE TABLE IF NOT EXISTS supplier_moves (
    id INTEGER PRIMARY KEY AUTOINCREMENT, supplier_id TEXT NOT NULL, booking_id TEXT NOT NULL DEFAULT '',
    kind TEXT NOT NULL, amount INTEGER NOT NULL, currency TEXT NOT NULL, iqd INTEGER NOT NULL,
    ref TEXT NOT NULL, note TEXT NOT NULL, day TEXT NOT NULL, staff_name TEXT NOT NULL, at TEXT NOT NULL)`,
  'CREATE INDEX IF NOT EXISTS supplier_moves_supplier ON supplier_moves (supplier_id)',
  'CREATE INDEX IF NOT EXISTS supplier_moves_booking ON supplier_moves (booking_id)',
];

// Columns added after the first release.
const COLUMNS = [
  "ALTER TABLE bookings ADD COLUMN customer_phone TEXT NOT NULL DEFAULT ''",
  "ALTER TABLE bookings ADD COLUMN extra TEXT NOT NULL DEFAULT '{}'",
  "ALTER TABLE bookings ADD COLUMN ticket_name TEXT NOT NULL DEFAULT ''",
  'ALTER TABLE bookings ADD COLUMN ticket_size INTEGER NOT NULL DEFAULT 0',
  "ALTER TABLE bookings ADD COLUMN ticket_at TEXT NOT NULL DEFAULT ''",
  // Flight status set by the agency: {state, time, gate, terminal, note, at}.
  "ALTER TABLE bookings ADD COLUMN tracking TEXT NOT NULL DEFAULT '{}'",
  // When the "your trip is tomorrow" reminder went out.
  "ALTER TABLE bookings ADD COLUMN reminded_at TEXT NOT NULL DEFAULT ''",
];

let ready = false;

export async function prepare(db) {
  if (ready) return;
  await db.batch(TABLES.map((s) => db.prepare(s)));
  const { results } = await db.prepare('PRAGMA table_info(bookings)').all();
  const have = new Set(results.map((c) => c.name));
  for (const sql of COLUMNS) {
    if (!have.has(sql.split(' ')[5])) await db.prepare(sql).run();
  }
  await db.prepare('CREATE INDEX IF NOT EXISTS bookings_customer ON bookings (customer_phone)').run();
  ready = true;
}

export const DEFAULT_SETTINGS = {
  whatsapp: '9647700000000',
  phone: '+9647700000000',
  email: 'info@journeygate.app',
  codes: { GATE10: 10 },
  // Flight prices: 'mock' uses the app's sample fares, 'live' asks Duffel.
  price_source: 'mock',
  fx: { USD: 1310, EUR: 1420, GBP: 1660 }, // IQD for one unit of each currency
  markup: 5, // percent added to live fares
  telegram_chat_id: '',
  // Shown on invoices.
  company_name: 'بوابة الرحلة للسفر والسياحة',
  company_address: 'العراق',
  tax_id: '',
  wa_otp_template: 'otp',
  wa_update_template: '',
  wa_lang: 'ar', // language code of the WhatsApp templates
  msg91_number: '', // WhatsApp number connected in MSG91 (country code first)
};

export async function getSettings(db) {
  const row = await db.prepare("SELECT v FROM settings WHERE k = 'main'").first();
  const s = { ...DEFAULT_SETTINGS, ...(row ? JSON.parse(row.v) : {}) };
  // Keys typed into the admin panel (when a Cloudflare secret is not set).
  // Not enumerable, so they never leave the server with the settings.
  const keys = await db.prepare("SELECT v FROM settings WHERE k = 'keys'").first();
  Object.defineProperty(s, 'keys', { value: keys ? JSON.parse(keys.v) : {}, enumerable: false });
  return s;
}

export async function saveKey(db, name, value) {
  const row = await db.prepare("SELECT v FROM settings WHERE k = 'keys'").first();
  const keys = row ? JSON.parse(row.v) : {};
  if (value) keys[name] = value; else delete keys[name];
  await db.prepare("INSERT INTO settings (k, v) VALUES ('keys', ?) ON CONFLICT(k) DO UPDATE SET v = excluded.v")
    .bind(JSON.stringify(keys)).run();
}

/** A booking as the admin panel and the app see it: no key, parsed fields. */
export const bookingOut = (r, withKey = false) => ({
  id: r.id, type: r.type, title: r.title, subtitle: r.subtitle, date: r.date,
  amount: r.amount, method: r.method, lines: JSON.parse(r.lines), name: r.name,
  phone: r.phone, status: r.status, note: r.note, created_at: r.created_at,
  updated_at: r.updated_at, customer_phone: r.customer_phone,
  extra: JSON.parse(r.extra || '{}'),
  tracking: JSON.parse(r.tracking || '{}'),
  ticket: r.ticket_size ? { name: r.ticket_name, size: r.ticket_size, at: r.ticket_at } : null,
  ...(withKey ? { key: r.key } : {}),
});
