// src/db.js
var TABLES = [
  `CREATE TABLE IF NOT EXISTS bookings (
    id TEXT PRIMARY KEY, key TEXT NOT NULL, type TEXT NOT NULL,
    title TEXT NOT NULL, subtitle TEXT NOT NULL, date TEXT NOT NULL,
    amount INTEGER NOT NULL, method TEXT NOT NULL, lines TEXT NOT NULL,
    name TEXT NOT NULL, phone TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'active',
    note TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL, updated_at TEXT NOT NULL)`,
  "CREATE TABLE IF NOT EXISTS settings (k TEXT PRIMARY KEY, v TEXT NOT NULL)",
  "CREATE TABLE IF NOT EXISTS ticket_chunks (booking_id TEXT NOT NULL, idx INTEGER NOT NULL, data BLOB NOT NULL, PRIMARY KEY (booking_id, idx))",
  `CREATE TABLE IF NOT EXISTS staff (
    id INTEGER PRIMARY KEY AUTOINCREMENT, username TEXT NOT NULL UNIQUE, name TEXT NOT NULL,
    role TEXT NOT NULL, pass TEXT NOT NULL, active INTEGER NOT NULL DEFAULT 1, created_at TEXT NOT NULL)`,
  "CREATE TABLE IF NOT EXISTS staff_sessions (token_hash TEXT PRIMARY KEY, staff_id INTEGER NOT NULL, expires INTEGER NOT NULL)",
  `CREATE TABLE IF NOT EXISTS audit (
    id INTEGER PRIMARY KEY AUTOINCREMENT, at TEXT NOT NULL, staff_id INTEGER NOT NULL,
    staff_name TEXT NOT NULL, action TEXT NOT NULL, target TEXT NOT NULL, detail TEXT NOT NULL)`,
  "CREATE TABLE IF NOT EXISTS customers (phone TEXT PRIMARY KEY, name TEXT NOT NULL, created_at TEXT NOT NULL, last_login TEXT NOT NULL)",
  "CREATE TABLE IF NOT EXISTS customer_sessions (token_hash TEXT PRIMARY KEY, phone TEXT NOT NULL, expires INTEGER NOT NULL)",
  "CREATE TABLE IF NOT EXISTS otp (phone TEXT PRIMARY KEY, code_hash TEXT NOT NULL, expires INTEGER NOT NULL, attempts INTEGER NOT NULL)",
  "CREATE TABLE IF NOT EXISTS notifications (id INTEGER PRIMARY KEY AUTOINCREMENT, booking_id TEXT NOT NULL, kind TEXT NOT NULL, at TEXT NOT NULL)",
  "CREATE TABLE IF NOT EXISTS limits (k TEXT PRIMARY KEY, count INTEGER NOT NULL, window_start INTEGER NOT NULL)",
  "CREATE INDEX IF NOT EXISTS notifications_booking ON notifications (booking_id)",
  // Saved travelers of a signed-in customer, kept as one JSON list.
  "CREATE TABLE IF NOT EXISTS saved_travelers (phone TEXT PRIMARY KEY, data TEXT NOT NULL, updated_at TEXT NOT NULL)",
  // Live support: one conversation per device (or account), proven by its key.
  `CREATE TABLE IF NOT EXISTS chats (
    id TEXT PRIMARY KEY, key_hash TEXT NOT NULL, name TEXT NOT NULL, phone TEXT NOT NULL,
    customer_phone TEXT NOT NULL DEFAULT '', last_at TEXT NOT NULL, last_text TEXT NOT NULL,
    unread_staff INTEGER NOT NULL DEFAULT 0, unread_customer INTEGER NOT NULL DEFAULT 0,
    closed INTEGER NOT NULL DEFAULT 0, created_at TEXT NOT NULL)`,
  `CREATE TABLE IF NOT EXISTS chat_messages (
    id INTEGER PRIMARY KEY AUTOINCREMENT, chat_id TEXT NOT NULL, sender TEXT NOT NULL,
    staff_name TEXT NOT NULL DEFAULT '', text TEXT NOT NULL, at TEXT NOT NULL)`,
  "CREATE INDEX IF NOT EXISTS chat_messages_chat ON chat_messages (chat_id, id)",
  // Tours and group departures: one JSON document each, see tours.js.
  `CREATE TABLE IF NOT EXISTS tours (
    id TEXT PRIMARY KEY, data TEXT NOT NULL, active INTEGER NOT NULL DEFAULT 1,
    sort INTEGER NOT NULL DEFAULT 0, created_at TEXT NOT NULL, updated_at TEXT NOT NULL)`,
  "CREATE TABLE IF NOT EXISTS tour_photos (id TEXT PRIMARY KEY, mime TEXT NOT NULL, data BLOB NOT NULL, created_at TEXT NOT NULL)",
  // Companies the agency buys from, and their account movements: suppliers.js.
  `CREATE TABLE IF NOT EXISTS suppliers (
    id TEXT PRIMARY KEY, data TEXT NOT NULL, active INTEGER NOT NULL DEFAULT 1,
    created_at TEXT NOT NULL, updated_at TEXT NOT NULL)`,
  `CREATE TABLE IF NOT EXISTS supplier_moves (
    id INTEGER PRIMARY KEY AUTOINCREMENT, supplier_id TEXT NOT NULL, booking_id TEXT NOT NULL DEFAULT '',
    kind TEXT NOT NULL, amount INTEGER NOT NULL, currency TEXT NOT NULL, iqd INTEGER NOT NULL,
    ref TEXT NOT NULL, note TEXT NOT NULL, day TEXT NOT NULL, staff_name TEXT NOT NULL, at TEXT NOT NULL)`,
  "CREATE INDEX IF NOT EXISTS supplier_moves_supplier ON supplier_moves (supplier_id)",
  "CREATE INDEX IF NOT EXISTS supplier_moves_booking ON supplier_moves (booking_id)"
];
var COLUMNS = [
  "ALTER TABLE bookings ADD COLUMN customer_phone TEXT NOT NULL DEFAULT ''",
  "ALTER TABLE bookings ADD COLUMN extra TEXT NOT NULL DEFAULT '{}'",
  "ALTER TABLE bookings ADD COLUMN ticket_name TEXT NOT NULL DEFAULT ''",
  "ALTER TABLE bookings ADD COLUMN ticket_size INTEGER NOT NULL DEFAULT 0",
  "ALTER TABLE bookings ADD COLUMN ticket_at TEXT NOT NULL DEFAULT ''",
  // Flight status set by the agency: {state, time, gate, terminal, note, at}.
  "ALTER TABLE bookings ADD COLUMN tracking TEXT NOT NULL DEFAULT '{}'",
  // When the "your trip is tomorrow" reminder went out.
  "ALTER TABLE bookings ADD COLUMN reminded_at TEXT NOT NULL DEFAULT ''"
];
var ready = false;
async function prepare(db) {
  if (ready) return;
  await db.batch(TABLES.map((s) => db.prepare(s)));
  const { results } = await db.prepare("PRAGMA table_info(bookings)").all();
  const have = new Set(results.map((c) => c.name));
  for (const sql of COLUMNS) {
    if (!have.has(sql.split(" ")[5])) await db.prepare(sql).run();
  }
  await db.prepare("CREATE INDEX IF NOT EXISTS bookings_customer ON bookings (customer_phone)").run();
  ready = true;
}
var DEFAULT_SETTINGS = {
  whatsapp: "9647700000000",
  phone: "+9647700000000",
  email: "info@journeygate.app",
  codes: { GATE10: 10 },
  // Flight prices: 'mock' uses the app's sample fares, 'live' asks Duffel.
  price_source: "mock",
  fx: { USD: 1310, EUR: 1420, GBP: 1660 },
  // IQD for one unit of each currency
  markup: 5,
  // percent added to live fares
  telegram_chat_id: "",
  // Shown on invoices.
  company_name: "\u0628\u0648\u0627\u0628\u0629 \u0627\u0644\u0631\u062D\u0644\u0629 \u0644\u0644\u0633\u0641\u0631 \u0648\u0627\u0644\u0633\u064A\u0627\u062D\u0629",
  company_address: "\u0627\u0644\u0639\u0631\u0627\u0642",
  tax_id: "",
  wa_otp_template: "otp",
  wa_update_template: "",
  wa_lang: "ar",
  // language code of the WhatsApp templates
  msg91_number: ""
  // WhatsApp number connected in MSG91 (country code first)
};
async function getSettings(db) {
  const row = await db.prepare("SELECT v FROM settings WHERE k = 'main'").first();
  const s = { ...DEFAULT_SETTINGS, ...row ? JSON.parse(row.v) : {} };
  const keys = await db.prepare("SELECT v FROM settings WHERE k = 'keys'").first();
  Object.defineProperty(s, "keys", { value: keys ? JSON.parse(keys.v) : {}, enumerable: false });
  return s;
}
async function saveKey(db, name, value) {
  const row = await db.prepare("SELECT v FROM settings WHERE k = 'keys'").first();
  const keys = row ? JSON.parse(row.v) : {};
  if (value) keys[name] = value;
  else delete keys[name];
  await db.prepare("INSERT INTO settings (k, v) VALUES ('keys', ?) ON CONFLICT(k) DO UPDATE SET v = excluded.v").bind(JSON.stringify(keys)).run();
}
var bookingOut = (r, withKey = false) => ({
  id: r.id,
  type: r.type,
  title: r.title,
  subtitle: r.subtitle,
  date: r.date,
  amount: r.amount,
  method: r.method,
  lines: JSON.parse(r.lines),
  name: r.name,
  phone: r.phone,
  status: r.status,
  note: r.note,
  created_at: r.created_at,
  updated_at: r.updated_at,
  customer_phone: r.customer_phone,
  extra: JSON.parse(r.extra || "{}"),
  tracking: JSON.parse(r.tracking || "{}"),
  ticket: r.ticket_size ? { name: r.ticket_name, size: r.ticket_size, at: r.ticket_at } : null,
  ...withKey ? { key: r.key } : {}
});

// src/flights.js
var DUFFEL_API = (env) => env.DUFFEL_API || "https://api.duffel.com";
var duffelKey = (env, settings) => env.DUFFEL_TOKEN || settings.keys?.duffel || "";
async function checkDuffel(env, key) {
  try {
    const r = await fetch(`${DUFFEL_API(env)}/air/airlines?limit=1`, {
      headers: { Authorization: `Bearer ${key}`, "Duffel-Version": "v2", Accept: "application/json" },
      signal: AbortSignal.timeout(15e3)
    });
    if (r.ok) return "";
    return r.status === 401 || r.status === 403 ? "duffel refused the key" : "duffel is not reachable";
  } catch {
    return "duffel is not reachable";
  }
}
var CABINS = ["economy", "business", "first"];
function isoMinutes(s) {
  const m = /^P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?)?$/.exec(String(s || ""));
  return m ? +(m[1] || 0) * 1440 + +(m[2] || 0) * 60 + +(m[3] || 0) : 0;
}
var minutesBetween = (a, b) => Math.round((Date.parse(b + "Z") - Date.parse(a + "Z")) / 6e4);
function mapOffer(o, settings, rules = {}) {
  const slice = o.slices?.[0];
  const segs = slice?.segments || [];
  if (!segs.length) return null;
  const rate = settings.fx?.[o.total_currency];
  if (!rate) return null;
  const first = segs[0], last = segs[segs.length - 1];
  const carrier = first.marketing_carrier || o.owner || {};
  const rule = rules[carrier.iata_code] || {};
  if (rule.hidden) return null;
  const markup = rule.markup ?? (Number(settings.markup) || 0);
  const layover = segs.slice(1).reduce((s, g, i) => s + minutesBetween(segs[i].arriving_at, g.departing_at), 0);
  const bags = (first.passengers?.[0]?.baggages || []).filter((b) => b.type === "checked").reduce((s, b) => s + (b.quantity || 0), 0);
  const iqd = Number(o.total_amount) * rate * (1 + markup / 100);
  return {
    offer: o.id,
    expires: o.expires_at || null,
    currency: o.total_currency,
    amount: o.total_amount,
    total: Math.ceil(iqd / 1e3) * 1e3,
    airline: { code: carrier.iata_code || "", name: carrier.name || "", logo: carrier.logo_symbol_url || "" },
    number: `${carrier.iata_code || ""}${first.marketing_carrier_flight_number || ""}`,
    from: first.origin?.iata_code,
    to: last.destination?.iata_code,
    dep: first.departing_at,
    arr: last.arriving_at,
    minutes: isoMinutes(slice.duration) || segs.reduce((s, g) => s + isoMinutes(g.duration), 0) + layover,
    via: segs.length > 1 ? segs[0].destination?.iata_code : null,
    stops: segs.length - 1,
    layover,
    bags,
    refundable: !!o.conditions?.refund_before_departure?.allowed
  };
}
async function searchFlights(env, settings, q, rules) {
  const passengers = [
    ...Array(q.adults).fill({ type: "adult" }),
    ...Array(q.children).fill({ age: 8 }),
    ...Array(q.infants).fill({ type: "infant_without_seat" })
  ];
  const r = await fetch(`${DUFFEL_API(env)}/air/offer_requests?return_offers=true&supplier_timeout=15000`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${duffelKey(env, settings)}`,
      "Duffel-Version": "v2",
      "Content-Type": "application/json",
      Accept: "application/json"
    },
    body: JSON.stringify({
      data: {
        slices: [{ origin: q.from, destination: q.to, departure_date: q.date }],
        passengers,
        cabin_class: CABINS[q.cabin] || "economy",
        max_connections: 1
      }
    })
  });
  if (!r.ok) throw new Error(`duffel ${r.status}: ${(await r.text()).slice(0, 300)}`);
  const offers = (await r.json()).data?.offers || [];
  return offers.map((o) => mapOffer(o, settings, rules)).filter(Boolean).sort((a, b) => a.total - b.total).slice(0, 40);
}

// src/util.js
var CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET,POST,PATCH,PUT,DELETE,OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type,Authorization,X-File-Name"
};
var json = (data, status = 200) => new Response(JSON.stringify(data), {
  status,
  headers: { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store", ...CORS }
});
var fail = (status, error) => json({ error }, status);
var str = (v, max) => typeof v === "string" ? v.trim().slice(0, max) : "";
var now = () => (/* @__PURE__ */ new Date()).toISOString();
var hex = (buf) => [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
var randomHex = (bytes = 32) => hex(crypto.getRandomValues(new Uint8Array(bytes)));
var sha256 = async (s) => hex(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s)));
var otpCode = () => String(crypto.getRandomValues(new Uint32Array(1))[0] % 1e6).padStart(6, "0");
async function sameSecret(a, b) {
  const [x, y] = await Promise.all([sha256(String(a)), sha256(String(b))]);
  let diff = 0;
  for (let i = 0; i < x.length; i++) diff |= x.charCodeAt(i) ^ y.charCodeAt(i);
  return diff === 0;
}
var ITER = 1e5;
async function pbkdf2(password, salt) {
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(password), "PBKDF2", false, ["deriveBits"]);
  return hex(await crypto.subtle.deriveBits(
    { name: "PBKDF2", hash: "SHA-256", salt: new TextEncoder().encode(salt), iterations: ITER },
    key,
    256
  ));
}
async function hashPassword(password) {
  const salt = randomHex(16);
  return `${salt}:${await pbkdf2(password, salt)}`;
}
async function checkPassword(password, stored) {
  const [salt, want] = String(stored).split(":");
  if (!salt || !want) return false;
  return sameSecret(await pbkdf2(password, salt), want);
}
function normPhone(raw) {
  let d = String(raw || "").replace(/\D/g, "");
  if (d.startsWith("00")) d = d.slice(2);
  if (d.length === 11 && d.startsWith("07")) d = "964" + d.slice(1);
  else if (d.length === 10 && d.startsWith("7")) d = "964" + d;
  return /^[1-9]\d{9,14}$/.test(d) ? d : "";
}
async function allow(db, key, limit, windowSec) {
  const t = Date.now();
  const row = await db.prepare("SELECT count, window_start FROM limits WHERE k = ?").bind(key).first();
  if (!row || t - row.window_start > windowSec * 1e3) {
    await db.prepare("INSERT INTO limits (k, count, window_start) VALUES (?, 1, ?) ON CONFLICT(k) DO UPDATE SET count = 1, window_start = excluded.window_start").bind(key, t).run();
    return true;
  }
  if (row.count >= limit) return false;
  await db.prepare("UPDATE limits SET count = count + 1 WHERE k = ?").bind(key).run();
  return true;
}
var bearer = (request) => (request.headers.get("Authorization") || "").replace(/^Bearer\s+/i, "").trim();

// src/notify.js
var WA_API = (env) => env.WHATSAPP_API || "https://graph.facebook.com/v21.0";
var MSG91_API = (env) => env.MSG91_API || "https://api.msg91.com";
var TG_API = (env) => env.TELEGRAM_API || "https://api.telegram.org";
var STATUS_AR = { active: "\u0642\u064A\u062F \u0627\u0644\u0645\u0631\u0627\u062C\u0639\u0629", confirmed: "\u0645\u0624\u0643\u062F", issued: "\u062A\u0645 \u0627\u0644\u0625\u0635\u062F\u0627\u0631", canceled: "\u0645\u0644\u063A\u0649" };
var msg91Number = (env, s) => String(s?.msg91_number || env.MSG91_WA_NUMBER || "").replace(/\D/g, "");
var msg91Key = (env, s) => env.MSG91_AUTH_KEY || s?.keys?.msg91 || "";
var msg91Ready = (env, s) => !!(msg91Key(env, s) && msg91Number(env, s));
var whatsappReady = (env, s) => msg91Ready(env, s) || !!(env.WHATSAPP_TOKEN && env.WHATSAPP_PHONE_ID);
async function msg91Template(env, s, to, name, params, button) {
  const components = {};
  params.forEach((value, i) => components[`body_${i + 1}`] = { type: "text", value });
  if (button) components.button_1 = { subtype: "url", type: "text", value: button };
  const r = await fetch(`${MSG91_API(env)}/api/v5/whatsapp/whatsapp-outbound-message/bulk/`, {
    method: "POST",
    headers: { authkey: msg91Key(env, s), "Content-Type": "application/json", Accept: "application/json" },
    body: JSON.stringify({
      integrated_number: msg91Number(env, s),
      content_type: "template",
      payload: {
        messaging_product: "whatsapp",
        type: "template",
        template: {
          name,
          language: { code: s?.wa_lang || "ar", policy: "deterministic" },
          namespace: null,
          to_and_components: [{ to: [to], components }]
        }
      }
    })
  });
  const text = await r.text();
  let d = {};
  try {
    d = JSON.parse(text);
  } catch {
  }
  if (!r.ok || d.hasError || d.status === "fail" || d.type === "error") {
    throw new Error(`msg91 ${r.status}: ${text.slice(0, 300)}`);
  }
}
async function whatsappTemplate(env, s, to, name, params, button) {
  if (msg91Ready(env, s)) return msg91Template(env, s, to, name, params, button);
  const components = [{ type: "body", parameters: params.map((text) => ({ type: "text", text })) }];
  if (button) components.push({ type: "button", sub_type: "url", index: "0", parameters: [{ type: "text", text: button }] });
  const r = await fetch(`${WA_API(env)}/${env.WHATSAPP_PHONE_ID}/messages`, {
    method: "POST",
    headers: { Authorization: `Bearer ${env.WHATSAPP_TOKEN}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      messaging_product: "whatsapp",
      to,
      type: "template",
      template: { name, language: { code: s?.wa_lang || "ar" }, components }
    })
  });
  if (!r.ok) throw new Error(`whatsapp ${r.status}: ${(await r.text()).slice(0, 300)}`);
}
var sendOtp = (env, settings, phone, code) => whatsappTemplate(env, settings, phone, settings.wa_otp_template || "otp", [code], code);
async function telegram(env, settings, text) {
  if (!env.TELEGRAM_BOT_TOKEN || !settings.telegram_chat_id) return;
  try {
    const r = await fetch(`${TG_API(env)}/bot${env.TELEGRAM_BOT_TOKEN}/sendMessage`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ chat_id: settings.telegram_chat_id, text, disable_web_page_preview: true })
    });
    if (!r.ok) console.error("telegram", r.status, (await r.text()).slice(0, 300));
  } catch (e) {
    console.error("telegram", e);
  }
}
var newBookingText = (b, origin) => [
  `\u{1F9F3} \u062D\u062C\u0632 \u062C\u062F\u064A\u062F ${b.id}`,
  b.title,
  b.subtitle,
  `${b.name} \xB7 ${b.phone}`,
  `${Number(b.amount).toLocaleString("en-US")} \u062F.\u0639 \xB7 ${b.method}`,
  `${origin}/admin/`
].join("\n");
var FLIGHT_STATE_AR = {
  on_time: "\u0641\u064A \u0645\u0648\u0639\u062F\u0647\u0627",
  delayed: "\u0645\u062A\u0623\u062E\u0631\u0629",
  boarding: "\u0628\u062F\u0623 \u0627\u0644\u0635\u0639\u0648\u062F",
  departed: "\u0623\u0642\u0644\u0639\u062A",
  landed: "\u0647\u0628\u0637\u062A",
  canceled: "\u0623\u064F\u0644\u063A\u064A\u062A \u0627\u0644\u0631\u062D\u0644\u0629",
  changed: "\u062A\u063A\u064A\u0651\u0631 \u0627\u0644\u0645\u0648\u0639\u062F"
};
function trackingText(tr) {
  if (!tr) return "";
  return [
    FLIGHT_STATE_AR[tr.state] || "",
    tr.time ? `\u0627\u0644\u0645\u0648\u0639\u062F ${tr.time.replace("T", " ")}` : "",
    tr.terminal ? `\u0635\u0627\u0644\u0629 ${tr.terminal}` : "",
    tr.gate ? `\u0628\u0648\u0627\u0628\u0629 ${tr.gate}` : "",
    tr.note || ""
  ].filter(Boolean).join(" \xB7 ");
}
async function notifyCustomer(env, db, settings, booking, kind) {
  await db.prepare("INSERT INTO notifications (booking_id, kind, at) VALUES (?, ?, ?)").bind(booking.id, kind, now()).run();
  const to = booking.customer_phone || booking.phone_norm;
  if (!whatsappReady(env, settings) || !settings.wa_update_template || !to) return;
  const what = {
    ticket: "\u062A\u0630\u0643\u0631\u062A\u0643 \u062C\u0627\u0647\u0632\u0629 \u0644\u0644\u062A\u062D\u0645\u064A\u0644 \u0645\u0646 \u0627\u0644\u062A\u0637\u0628\u064A\u0642",
    flight: `\u062A\u062D\u062F\u064A\u062B \u0639\u0644\u0649 \u0631\u062D\u0644\u062A\u0643: ${trackingText(booking.tracking_new)}`,
    reminder: "\u0631\u062D\u0644\u062A\u0643 \u063A\u062F\u0627\u064B\u060C \u062A\u0623\u0643\u062F \u0645\u0646 \u062C\u0648\u0627\u0632\u0643 \u0648\u0648\u0635\u0648\u0644\u0643 \u0644\u0644\u0645\u0637\u0627\u0631 \u0642\u0628\u0644 3 \u0633\u0627\u0639\u0627\u062A"
  }[kind] || `\u062D\u0627\u0644\u0629 \u0627\u0644\u062D\u062C\u0632: ${STATUS_AR[kind] || kind}`;
  try {
    await whatsappTemplate(env, settings, to, settings.wa_update_template, [booking.id, what]);
  } catch (e) {
    console.error("whatsapp update", e);
  }
}

// src/suppliers.js
var KINDS = ["airline", "agency", "hotel", "other"];
var LINKS = ["portal", "duffel", "gds", "contact"];
var SIGN = { __proto__: null, deposit: 1, refund: 1, commission: 1, ticket: -1, fee: -1 };
var MOVE_AR = { deposit: "\u0625\u064A\u062F\u0627\u0639", refund: "\u0627\u0633\u062A\u0631\u062C\u0627\u0639", commission: "\u0639\u0645\u0648\u0644\u0629", ticket: "\u0634\u0631\u0627\u0621", fee: "\u0631\u0633\u0648\u0645" };
var signed = `CASE WHEN kind IN ('deposit', 'refund', 'commission') THEN 1 ELSE -1 END`;
var isDay = (s) => /^\d{4}-\d{2}-\d{2}$/.test(s || "") && !isNaN(Date.parse(s));
var today = () => new Date(Date.now() + 3 * 36e5).toISOString().slice(0, 10);
var cents = (v, max = 1e10) => {
  const n = Number(v);
  return n >= 0 && n <= max ? Math.round(n * 100) : null;
};
function clean(b, settings) {
  const s = {
    kind: KINDS.includes(b.kind) ? b.kind : "airline",
    name: str(b.name, 80),
    name_en: str(b.name_en, 80),
    code: str(b.code, 2).toUpperCase(),
    link: LINKS.includes(b.link) ? b.link : "portal",
    portal: str(b.portal, 300),
    account: str(b.account, 80),
    agency_no: str(b.agency_no, 40),
    contact: str(b.contact, 80),
    phone: str(b.phone, 30),
    email: str(b.email, 100),
    note: str(b.note, 1e3),
    currency: str(b.currency, 3).toUpperCase() || "USD",
    credit: cents(b.credit || 0),
    alert: cents(b.alert || 0),
    // Live search only: hide this airline, or give it its own profit margin.
    hidden: b.hidden === true,
    markup: b.markup === null || b.markup === void 0 || b.markup === "" ? null : Number(b.markup)
  };
  if (!s.name) return { error: "company name is required" };
  if (s.kind === "airline" && !/^[A-Z0-9]{2}$/.test(s.code)) return { error: "invalid airline code" };
  if (s.kind !== "airline") {
    s.code = "";
    s.hidden = false;
    s.markup = null;
  }
  if (s.portal && !/^https?:\/\/[^\s"'<>]+$/i.test(s.portal)) return { error: "invalid portal link" };
  if (s.currency !== "IQD" && !settings.fx[s.currency]) return { error: "currency has no rate" };
  if (s.credit === null || s.alert === null) return { error: "invalid amount" };
  if (s.markup !== null && !(s.markup >= 0 && s.markup <= 50)) return { error: "invalid markup" };
  return { s };
}
async function airlineRules(db) {
  const { results } = await db.prepare("SELECT data FROM suppliers WHERE active = 1").all();
  const rules = {};
  for (const r of results) {
    const s = JSON.parse(r.data);
    if (s.kind === "airline" && (s.hidden || s.markup !== null)) rules[s.code] = { hidden: s.hidden, markup: s.markup };
  }
  return rules;
}
var balanceOf = async (db, id) => (await db.prepare(`SELECT COALESCE(SUM(amount * ${signed}), 0) AS n FROM supplier_moves WHERE supplier_id = ?`).bind(id).first()).n;
var isLow = (s, balance) => balance + s.credit < s.alert || balance + s.credit < 0;
var moveOut = (m) => ({
  id: m.id,
  supplier_id: m.supplier_id,
  booking_id: m.booking_id,
  kind: m.kind,
  sign: SIGN[m.kind],
  amount: m.amount / 100,
  currency: m.currency,
  iqd: m.iqd,
  ref: m.ref,
  note: m.note,
  day: m.day,
  by: m.staff_name
});
async function addMove(env, db, me, log2, row, b, bookingId = "") {
  const s = JSON.parse(row.data);
  const amount = cents(b.amount);
  if (!amount) return fail(400, "invalid amount");
  if (!SIGN[b.kind]) return fail(400, "invalid movement");
  const settings = await getSettings(db);
  const rate = s.currency === "IQD" ? 1 : settings.fx[s.currency];
  if (!rate) return fail(400, "currency has no rate");
  const before = await balanceOf(db, row.id);
  const after = before + amount * SIGN[b.kind];
  await db.prepare(`INSERT INTO supplier_moves (supplier_id, booking_id, kind, amount, currency, iqd, ref, note, day, staff_name, at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`).bind(
    row.id,
    bookingId,
    b.kind,
    amount,
    s.currency,
    Math.round(amount / 100 * rate),
    str(b.ref, 60),
    str(b.note, 300),
    isDay(b.day) ? b.day : today(),
    me.name,
    now()
  ).run();
  await log2(db, me, "supplier_move", bookingId || s.name, `${MOVE_AR[b.kind]} ${amount / 100} ${s.currency}${bookingId ? ` \xB7 ${s.name}` : ""}`);
  if (isLow(s, after) && !isLow(s, before)) {
    await telegram(env, settings, `\u26A0\uFE0F \u0631\u0635\u064A\u062F ${s.name} \u0645\u0646\u062E\u0641\u0636: ${after / 100} ${s.currency}`).catch(() => {
    });
  }
  return null;
}
async function bookingCosts(db, booking, owner) {
  const { results } = await db.prepare(`SELECT m.*, json_extract(s.data, '$.name') AS supplier FROM supplier_moves m
      LEFT JOIN suppliers s ON s.id = m.supplier_id WHERE m.booking_id = ? ORDER BY m.id`).bind(booking.id).all();
  const cost = -results.reduce((n, m) => n + m.iqd * SIGN[m.kind], 0);
  const sold = booking.status === "canceled" ? 0 : booking.amount;
  return {
    moves: results.map((m) => ({ ...moveOut(m), supplier: m.supplier || "" })),
    ...owner ? { cost, profit: results.length ? sold - cost : null } : {}
  };
}
async function adminSuppliers(request, env, path, body, me, log2) {
  const db = env.DB, method = request.method, owner = me.role === "owner";
  const bm = path.match(/^\/bookings\/(JG[A-Z0-9]{6})\/costs$/);
  if (bm) {
    const booking = await db.prepare("SELECT id, amount, status FROM bookings WHERE id = ?").bind(bm[1]).first();
    if (!booking) return fail(404, "not found");
    if (method === "POST") {
      if (!["ticket", "fee", "refund"].includes(body.kind)) return fail(400, "invalid movement");
      const row = await db.prepare("SELECT * FROM suppliers WHERE id = ? AND active = 1").bind(str(body.supplier, 40)).first();
      if (!row) return fail(400, "choose the company");
      const bad = await addMove(env, db, me, log2, row, body, booking.id);
      if (bad) return bad;
    } else if (method !== "GET") return null;
    return json(await bookingCosts(db, booking, owner));
  }
  if (path === "/suppliers" && method === "GET") {
    const { results } = await db.prepare("SELECT * FROM suppliers ORDER BY active DESC, created_at").all();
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
        WHERE substr(datetime(b.created_at, '+3 hours'), 1, 7) = ?`).bind(month).first()
    ]);
    const by = Object.fromEntries(sums.results.map((r) => [r.supplier_id, r]));
    const key = duffelKey(env, settings);
    return json({
      suppliers: results.map((r) => {
        const s = JSON.parse(r.data), t = by[r.id] || { balance: 0, moves: 0, month: 0 };
        return {
          ...s,
          id: r.id,
          active: !!r.active,
          credit: s.credit / 100,
          alert: s.alert / 100,
          balance: t.balance / 100,
          month: t.month / 100,
          moves: t.moves,
          low: !!r.active && t.moves > 0 && isLow(s, t.balance)
        };
      }),
      fx: settings.fx,
      profit: profit.profit,
      profit_count: profit.n,
      duffel: { set: !!key, saved: !!settings.keys.duffel && !env.DUFFEL_TOKEN, test: key.startsWith("duffel_test_"), live: settings.price_source === "live" }
    });
  }
  if (path !== "/duffel" && !path.startsWith("/duffel/") && path !== "/suppliers" && !path.startsWith("/suppliers/")) return null;
  if (!owner) return fail(403, "owners only");
  if (path === "/duffel" && method === "PUT") {
    const key = str(body.key, 300);
    if (!/^duffel_(test|live)_[A-Za-z0-9_-]{10,}$/.test(key)) return fail(400, "invalid duffel key");
    const error = await checkDuffel(env, key);
    if (error) return fail(400, error);
    await saveKey(db, "duffel", key);
    await log2(db, me, "settings", "settings", "\u0645\u0641\u062A\u0627\u062D Duffel");
    return json({ ok: true, test: key.startsWith("duffel_test_") });
  }
  if (path === "/duffel" && method === "DELETE") {
    await saveKey(db, "duffel", "");
    await log2(db, me, "settings", "settings", "\u062D\u0630\u0641 \u0645\u0641\u062A\u0627\u062D Duffel");
    return json({ ok: true });
  }
  if (path === "/duffel/test" && method === "POST") {
    const key = duffelKey(env, await getSettings(db));
    const error = key ? await checkDuffel(env, key) : "duffel key is not set";
    return error ? fail(400, error) : json({ ok: true });
  }
  const mm = path.match(/^\/suppliers\/([a-z0-9]{3,40})\/moves(?:\/(\d+))?$/);
  if (mm) {
    const row = await db.prepare("SELECT * FROM suppliers WHERE id = ?").bind(mm[1]).first();
    if (!row) return fail(404, "not found");
    if (mm[2] && method === "DELETE") {
      const m2 = await db.prepare("SELECT * FROM supplier_moves WHERE id = ? AND supplier_id = ?").bind(+mm[2], row.id).first();
      if (!m2) return fail(404, "not found");
      await db.prepare("DELETE FROM supplier_moves WHERE id = ?").bind(m2.id).run();
      await log2(db, me, "supplier_move_delete", m2.booking_id || JSON.parse(row.data).name, `${MOVE_AR[m2.kind]} ${m2.amount / 100} ${m2.currency} \xB7 ${m2.day}`);
    } else if (!mm[2] && method === "POST") {
      const bad = await addMove(env, db, me, log2, row, body);
      if (bad) return bad;
    } else if (method !== "GET") return null;
    const { results } = await db.prepare("SELECT * FROM supplier_moves WHERE supplier_id = ? ORDER BY day DESC, id DESC LIMIT 1000").bind(row.id).all();
    return json({ moves: results.map(moveOut), balance: await balanceOf(db, row.id) / 100 });
  }
  const m = path.match(/^\/suppliers(?:\/([a-z0-9]{3,40}))?$/);
  if (!m) return null;
  const old = m[1] ? await db.prepare("SELECT * FROM suppliers WHERE id = ?").bind(m[1]).first() : null;
  if (m[1] && !old) return fail(404, "not found");
  const used = old ? (await db.prepare("SELECT COUNT(*) AS n FROM supplier_moves WHERE supplier_id = ?").bind(old.id).first()).n : 0;
  if (old && method === "PATCH") {
    const active = body.active === true ? 1 : 0;
    await db.prepare("UPDATE suppliers SET active = ?, updated_at = ? WHERE id = ?").bind(active, now(), old.id).run();
    await log2(db, me, "supplier", JSON.parse(old.data).name, active ? "\u062A\u0641\u0639\u064A\u0644" : "\u0625\u064A\u0642\u0627\u0641");
    return json({ ok: true });
  }
  if (old && method === "DELETE") {
    if (used) return fail(409, "company has movements");
    await db.prepare("DELETE FROM suppliers WHERE id = ?").bind(old.id).run();
    await log2(db, me, "supplier_delete", JSON.parse(old.data).name);
    return json({ ok: true });
  }
  if (old && method === "PUT" || !old && method === "POST") {
    const { s, error } = clean(body, await getSettings(db));
    if (error) return fail(400, error);
    if (used && s.currency !== JSON.parse(old.data).currency) return fail(409, "currency is in use");
    if (s.kind === "airline") {
      const twin = await db.prepare(`SELECT id FROM suppliers WHERE id != ? AND json_extract(data, '$.kind') = 'airline' AND json_extract(data, '$.code') = ?`).bind(old?.id || "", s.code).first();
      if (twin) return fail(409, "airline already added");
    }
    const t = now(), id = old?.id || `s${randomHex(6)}`;
    if (old) await db.prepare("UPDATE suppliers SET data = ?, updated_at = ? WHERE id = ?").bind(JSON.stringify(s), t, id).run();
    else await db.prepare("INSERT INTO suppliers (id, data, active, created_at, updated_at) VALUES (?, ?, 1, ?, ?)").bind(id, JSON.stringify(s), t, t).run();
    await log2(db, me, old ? "supplier" : "supplier_add", s.name);
    return json({ ok: true, id });
  }
  return null;
}

// src/support.js
var MAX_TEXT = 2e3;
async function chatOf(db, id, key) {
  if (!/^C[a-f0-9]{16}$/.test(id) || key.length < 16) return null;
  const c = await db.prepare("SELECT * FROM chats WHERE id = ?").bind(id).first();
  return c && await sameSecret(await sha256(key), c.key_hash) ? c : null;
}
var messagesOf = async (db, chatId, after = 0) => (await db.prepare("SELECT id, sender, staff_name, text, at FROM chat_messages WHERE chat_id = ? AND id > ? ORDER BY id LIMIT 300").bind(chatId, after).all()).results;
var chatOut = (c) => ({
  id: c.id,
  name: c.name,
  phone: c.phone,
  customer_phone: c.customer_phone,
  last_at: c.last_at,
  last_text: c.last_text,
  unread: c.unread_staff,
  closed: !!c.closed,
  created_at: c.created_at
});
async function customerSupport(request, env, ctx, path, url, body, me) {
  const db = env.DB;
  const method = request.method;
  const ip = request.headers.get("CF-Connecting-IP") || "local";
  if (path === "/support" && method === "GET") {
    const p2 = url.searchParams;
    const c = await chatOf(db, str(p2.get("chat"), 17), str(p2.get("key"), 64));
    if (!c) return json({ messages: [], unread: 0 });
    const messages = await messagesOf(db, c.id, +p2.get("after") || 0);
    if (p2.get("peek") !== "1" && c.unread_customer) {
      await db.prepare("UPDATE chats SET unread_customer = 0 WHERE id = ?").bind(c.id).run();
    }
    return json({ messages, unread: p2.get("peek") === "1" ? c.unread_customer : 0 });
  }
  if (path === "/support" && method === "POST") {
    const id = str(body.chat, 17), key = str(body.key, 64);
    const text = str(body.text, MAX_TEXT);
    if (!/^C[a-f0-9]{16}$/.test(id) || key.length < 16 || !text) return fail(400, "invalid message");
    if (!await allow(db, `chat:${id}`, 30, 600) || !await allow(db, `chatip:${ip}`, 60, 3600)) {
      return fail(429, "too many messages");
    }
    const t = now();
    const name = str(body.name, 80) || me?.name || "\u0632\u0627\u0626\u0631";
    const phone = str(body.phone, 30);
    let c = await db.prepare("SELECT * FROM chats WHERE id = ?").bind(id).first();
    if (c && !await sameSecret(await sha256(key), c.key_hash)) return fail(403, "not your chat");
    const quiet = !c || c.closed || Date.parse(c.last_at) < Date.now() - 15 * 6e4;
    if (!c) {
      await db.prepare(`INSERT INTO chats (id, key_hash, name, phone, customer_phone, last_at, last_text, unread_staff, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, 0, ?)`).bind(id, await sha256(key), name, phone, me?.phone || "", t, "", t).run();
    }
    await db.batch([
      db.prepare("INSERT INTO chat_messages (chat_id, sender, text, at) VALUES (?, 'customer', ?, ?)").bind(id, text, t),
      db.prepare(`UPDATE chats SET name = ?, phone = CASE WHEN ? = '' THEN phone ELSE ? END,
        customer_phone = CASE WHEN ? = '' THEN customer_phone ELSE ? END,
        last_at = ?, last_text = ?, unread_staff = unread_staff + 1, closed = 0 WHERE id = ?`).bind(name, phone, phone, me?.phone || "", me?.phone || "", t, text.slice(0, 200), id)
    ]);
    if (quiet) {
      ctx.waitUntil(getSettings(db).then((s) => telegram(env, s, `\u{1F4AC} \u0631\u0633\u0627\u0644\u0629 \u062F\u0639\u0645 \u0645\u0646 ${name}${phone ? ` \xB7 ${phone}` : ""}
${text.slice(0, 300)}
${url.origin}/admin/#support`)));
    }
    return json({ ok: true, messages: await messagesOf(db, id, +body.after || 0) });
  }
  return null;
}
async function adminSupport(request, env, path, url, body, me, log2) {
  const db = env.DB;
  const method = request.method;
  if (path === "/support" && method === "GET") {
    const { results } = await db.prepare("SELECT * FROM chats ORDER BY last_at DESC LIMIT 300").all();
    return json({ chats: results.map(chatOut) });
  }
  const m = path.match(/^\/support\/(C[a-f0-9]{16})(\/close)?$/);
  if (!m) return null;
  const c = await db.prepare("SELECT * FROM chats WHERE id = ?").bind(m[1]).first();
  if (!c) return fail(404, "not found");
  if (!m[2] && method === "GET") {
    if (c.unread_staff) await db.prepare("UPDATE chats SET unread_staff = 0 WHERE id = ?").bind(c.id).run();
    return json({ chat: chatOut({ ...c, unread_staff: 0 }), messages: await messagesOf(db, c.id, +url.searchParams.get("after") || 0) });
  }
  if (!m[2] && method === "POST") {
    const text = str(body.text, MAX_TEXT);
    if (!text) return fail(400, "empty message");
    const t = now();
    await db.batch([
      db.prepare("INSERT INTO chat_messages (chat_id, sender, staff_name, text, at) VALUES (?, 'staff', ?, ?, ?)").bind(c.id, me.name, text, t),
      db.prepare("UPDATE chats SET last_at = ?, last_text = ?, unread_customer = unread_customer + 1, unread_staff = 0, closed = 0 WHERE id = ?").bind(t, text.slice(0, 200), c.id)
    ]);
    await log2(db, me, "support_reply", c.name, text.slice(0, 200));
    return json({ messages: await messagesOf(db, c.id, +body.after || 0) });
  }
  if (m[2] && method === "POST") {
    const closed = body.closed === false ? 0 : 1;
    await db.prepare("UPDATE chats SET closed = ?, unread_staff = 0 WHERE id = ?").bind(closed, c.id).run();
    await log2(db, me, closed ? "support_close" : "support_open", c.name);
    return json({ ok: true });
  }
  return fail(404, "not found");
}

// src/tours-photos.js
var PHOTOS = {
  "istanbul-bursa": [
    {
      "src": "/tours/istanbul-bursa-1.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    },
    {
      "src": "/tours/istanbul-bursa-2.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    },
    {
      "src": "/tours/istanbul-bursa-3.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    },
    {
      "src": "/tours/istanbul-bursa-4.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    }
  ],
  "cappadocia": [
    {
      "src": "/tours/cappadocia-1.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    },
    {
      "src": "/tours/cappadocia-2.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    },
    {
      "src": "/tours/cappadocia-3.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    },
    {
      "src": "/tours/cappadocia-4.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    }
  ],
  "georgia": [
    {
      "src": "/tours/georgia-1.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    },
    {
      "src": "/tours/georgia-2.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    }
  ],
  "baku": [
    {
      "src": "/tours/baku-1.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    }
  ],
  "dubai": [
    {
      "src": "/tours/dubai-1.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    },
    {
      "src": "/tours/dubai-2.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    },
    {
      "src": "/tours/dubai-3.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    },
    {
      "src": "/tours/dubai-4.jpg",
      "credit": "PA \xB7 CC BY-SA 4.0 \xB7 Wikimedia Commons",
      "link": "https://commons.wikimedia.org/wiki/File:DUBA2131-5.jpg"
    }
  ],
  "malaysia": [
    {
      "src": "/tours/malaysia-1.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    },
    {
      "src": "/tours/malaysia-2.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    },
    {
      "src": "/tours/malaysia-3.jpg",
      "credit": "Takeshi Aida from Hong Kong, Hong Kong \xB7 CC BY-SA 2.0 \xB7 Wikimedia Commons",
      "link": "https://commons.wikimedia.org/wiki/File:KLCC_Park_Petronas_Twin_Towers_(53331134437).jpg"
    }
  ],
  "egypt": [
    {
      "src": "/tours/egypt-1.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    },
    {
      "src": "/tours/egypt-2.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    },
    {
      "src": "/tours/egypt-3.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    }
  ],
  "paris": [
    {
      "src": "/tours/paris-1.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    },
    {
      "src": "/tours/paris-2.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    },
    {
      "src": "/tours/paris-3.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    },
    {
      "src": "/tours/paris-4.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    },
    {
      "src": "/tours/paris-5.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    },
    {
      "src": "/tours/paris-6.jpg",
      "credit": "Unsplash",
      "link": "https://unsplash.com/license"
    }
  ]
};

// src/tours-sample.js
var p = (id) => PHOTOS[id] || [];
var INCLUDED = ["\u062A\u0630\u0627\u0643\u0631 \u0627\u0644\u0637\u064A\u0631\u0627\u0646 \u0630\u0647\u0627\u0628 \u0648\u0639\u0648\u062F\u0629", "\u0627\u0644\u0641\u0646\u062F\u0642 \u0645\u0639 \u0627\u0644\u0625\u0641\u0637\u0627\u0631", "\u0627\u0644\u062A\u0646\u0642\u0644\u0627\u062A \u0628\u0628\u0627\u0635 \u0633\u064A\u0627\u062D\u064A \u0645\u0643\u064A\u0651\u0641", "\u0645\u0631\u0634\u062F \u0633\u064A\u0627\u062D\u064A \u064A\u062A\u062D\u062F\u062B \u0627\u0644\u0639\u0631\u0628\u064A\u0629", "\u0627\u0644\u0627\u0633\u062A\u0642\u0628\u0627\u0644 \u0648\u0627\u0644\u062A\u0648\u062F\u064A\u0639 \u0641\u064A \u0627\u0644\u0645\u0637\u0627\u0631"];
var INCLUDED_EN = ["Return flights", "Hotel with breakfast", "Air-conditioned tour bus", "Arabic-speaking guide", "Airport pick-up and drop-off"];
var EXCLUDED = ["\u0648\u062C\u0628\u0627\u062A \u0627\u0644\u063A\u062F\u0627\u0621 \u0648\u0627\u0644\u0639\u0634\u0627\u0621", "\u062A\u0630\u0627\u0643\u0631 \u062F\u062E\u0648\u0644 \u0627\u0644\u0623\u0645\u0627\u0643\u0646 \u0627\u0644\u0627\u062E\u062A\u064A\u0627\u0631\u064A\u0629", "\u0627\u0644\u0645\u0635\u0627\u0631\u064A\u0641 \u0627\u0644\u0634\u062E\u0635\u064A\u0629"];
var EXCLUDED_EN = ["Lunches and dinners", "Tickets to optional sights", "Personal expenses"];
var common = { includes: INCLUDED, includes_en: INCLUDED_EN, excludes: EXCLUDED, excludes_en: EXCLUDED_EN, min: 1 };
var SAMPLE_TOURS = [
  {
    id: "istanbul-bursa",
    kind: "group",
    weeks: [0, 2, 4],
    seats: 40,
    ...common,
    title: "\u0643\u0631\u0648\u0628 \u0625\u0633\u0637\u0646\u0628\u0648\u0644 \u0648\u0628\u0648\u0631\u0635\u0629",
    title_en: "Istanbul & Bursa group",
    place: "\u062A\u0631\u0643\u064A\u0627",
    place_en: "Turkey",
    flag: "\u{1F1F9}\u{1F1F7}",
    from: "\u0628\u063A\u062F\u0627\u062F",
    from_en: "Baghdad",
    days: 7,
    nights: 6,
    price: 985e3,
    child: 79e4,
    single: 24e4,
    hotel: "\u0641\u0646\u062F\u0642 4 \u0646\u062C\u0648\u0645 \u0641\u064A \u0645\u0646\u0637\u0642\u0629 \u062A\u0642\u0633\u064A\u0645",
    hotel_en: "4-star hotel in Taksim",
    summary: "\u0623\u0633\u0628\u0648\u0639 \u0628\u064A\u0646 \u062C\u0648\u0627\u0645\u0639 \u0627\u0644\u0633\u0644\u0637\u0627\u0646 \u0623\u062D\u0645\u062F \u0648\u0645\u0636\u064A\u0642 \u0627\u0644\u0628\u0648\u0633\u0641\u0648\u0631 \u0648\u062C\u0628\u0644 \u0623\u0648\u0644\u0648\u062F\u0627\u063A\u060C \u0645\u0639 \u0648\u0642\u062A \u062D\u0631 \u0644\u0644\u062A\u0633\u0648\u0642.",
    summary_en: "A week of Sultanahmet, the Bosphorus and Mount Uludag, with free time to shop.",
    itinerary: ["\u0627\u0644\u0648\u0635\u0648\u0644 \u0625\u0644\u0649 \u0625\u0633\u0637\u0646\u0628\u0648\u0644 | \u0627\u0644\u0627\u0633\u062A\u0642\u0628\u0627\u0644 \u0641\u064A \u0627\u0644\u0645\u0637\u0627\u0631 \u0648\u0627\u0644\u062A\u0648\u062C\u0647 \u0625\u0644\u0649 \u0627\u0644\u0641\u0646\u062F\u0642", "\u0627\u0644\u0633\u0644\u0637\u0627\u0646 \u0623\u062D\u0645\u062F | \u0622\u064A\u0627 \u0635\u0648\u0641\u064A\u0627 \u0648\u0627\u0644\u062C\u0627\u0645\u0639 \u0627\u0644\u0623\u0632\u0631\u0642 \u0648\u0627\u0644\u0633\u0648\u0642 \u0627\u0644\u0645\u0633\u0642\u0648\u0641", "\u062C\u0648\u0644\u0629 \u0627\u0644\u0628\u0648\u0633\u0641\u0648\u0631 | \u0631\u062D\u0644\u0629 \u0628\u0627\u0644\u0628\u0627\u062E\u0631\u0629 \u0628\u064A\u0646 \u0622\u0633\u064A\u0627 \u0648\u0623\u0648\u0631\u0648\u0628\u0627 \u0648\u0628\u0631\u062C \u063A\u0644\u0627\u0637\u0629", "\u0628\u0648\u0631\u0635\u0629 | \u064A\u0648\u0645 \u0643\u0627\u0645\u0644 \u0641\u064A \u0627\u0644\u062C\u0627\u0645\u0639 \u0627\u0644\u0643\u0628\u064A\u0631 \u0648\u062A\u0644\u0641\u0631\u064A\u0643 \u062C\u0628\u0644 \u0623\u0648\u0644\u0648\u062F\u0627\u063A", "\u062C\u0632\u064A\u0631\u0629 \u0627\u0644\u0623\u0645\u064A\u0631\u0627\u062A | \u0631\u062D\u0644\u0629 \u0628\u062D\u0631\u064A\u0629 \u0648\u062C\u0648\u0644\u0629 \u0641\u064A \u0628\u064A\u0648\u0643\u0627\u062F\u0627", "\u064A\u0648\u0645 \u062D\u0631 | \u0644\u0644\u062A\u0633\u0648\u0642 \u0641\u064A \u0634\u0627\u0631\u0639 \u0627\u0644\u0627\u0633\u062A\u0642\u0644\u0627\u0644 \u0648\u0627\u0644\u0645\u0648\u0644\u0627\u062A", "\u0627\u0644\u0639\u0648\u062F\u0629 | \u0627\u0644\u062A\u0648\u062F\u064A\u0639 \u0641\u064A \u0627\u0644\u0645\u0637\u0627\u0631 \u0648\u0627\u0644\u0639\u0648\u062F\u0629 \u0625\u0644\u0649 \u0628\u063A\u062F\u0627\u062F"],
    itinerary_en: ["Arrival in Istanbul | Airport pick-up and hotel check-in", "Sultanahmet | Hagia Sophia, the Blue Mosque and the Grand Bazaar", "Bosphorus | A cruise between Asia and Europe, and Galata Tower", "Bursa | A full day: the Grand Mosque and the Uludag cable car", "Princes' Islands | Boat trip and a walk around Buyukada", "Free day | Shopping on Istiklal Street and in the malls", "Return | Airport drop-off and the flight home"],
    photos: p("istanbul-bursa")
  },
  {
    id: "cappadocia",
    kind: "group",
    weeks: [1, 5],
    seats: 30,
    ...common,
    title: "\u0643\u0631\u0648\u0628 \u0643\u0628\u0627\u062F\u0648\u0643\u064A\u0627 \u0648\u0625\u0633\u0637\u0646\u0628\u0648\u0644",
    title_en: "Cappadocia & Istanbul group",
    place: "\u062A\u0631\u0643\u064A\u0627",
    place_en: "Turkey",
    flag: "\u{1F1F9}\u{1F1F7}",
    from: "\u0628\u063A\u062F\u0627\u062F",
    from_en: "Baghdad",
    days: 8,
    nights: 7,
    price: 115e4,
    child: 92e4,
    single: 28e4,
    hotel: "\u0641\u0646\u062F\u0642 \u0643\u0647\u0641\u064A \u0641\u064A \u0643\u0628\u0627\u062F\u0648\u0643\u064A\u0627 \u0648\u0641\u0646\u062F\u0642 4 \u0646\u062C\u0648\u0645 \u0641\u064A \u0625\u0633\u0637\u0646\u0628\u0648\u0644",
    hotel_en: "Cave hotel in Cappadocia and a 4-star hotel in Istanbul",
    summary: "\u0634\u0631\u0648\u0642 \u0627\u0644\u0634\u0645\u0633 \u0628\u064A\u0646 \u0627\u0644\u0645\u0646\u0627\u0637\u064A\u062F \u0648\u0627\u0644\u0648\u062F\u064A\u0627\u0646 \u0627\u0644\u0635\u062E\u0631\u064A\u0629\u060C \u062B\u0645 \u0623\u064A\u0627\u0645 \u0641\u064A \u0625\u0633\u0637\u0646\u0628\u0648\u0644.",
    summary_en: "Sunrise among the balloons and rock valleys, then days in Istanbul.",
    excludes: ["\u0631\u0643\u0648\u0628 \u0627\u0644\u0645\u0646\u0637\u0627\u062F (\u0627\u062E\u062A\u064A\u0627\u0631\u064A \u0648\u062D\u0633\u0628 \u0627\u0644\u0637\u0642\u0633)", ...EXCLUDED],
    excludes_en: ["Balloon ride (optional, weather permitting)", ...EXCLUDED_EN],
    itinerary: ["\u0627\u0644\u0648\u0635\u0648\u0644 \u0625\u0644\u0649 \u0625\u0633\u0637\u0646\u0628\u0648\u0644 | \u0627\u0644\u0627\u0633\u062A\u0642\u0628\u0627\u0644 \u0641\u064A \u0627\u0644\u0645\u0637\u0627\u0631 \u0648\u0627\u0644\u062A\u0648\u062C\u0647 \u0625\u0644\u0649 \u0627\u0644\u0641\u0646\u062F\u0642", "\u0627\u0644\u0633\u0644\u0637\u0627\u0646 \u0623\u062D\u0645\u062F | \u0622\u064A\u0627 \u0635\u0648\u0641\u064A\u0627 \u0648\u0627\u0644\u062C\u0627\u0645\u0639 \u0627\u0644\u0623\u0632\u0631\u0642 \u0648\u0627\u0644\u0633\u0648\u0642 \u0627\u0644\u0645\u0633\u0642\u0648\u0641", "\u0625\u0644\u0649 \u0643\u0628\u0627\u062F\u0648\u0643\u064A\u0627 | \u0631\u062D\u0644\u0629 \u062F\u0627\u062E\u0644\u064A\u0629 \u0648\u0627\u0644\u0648\u0635\u0648\u0644 \u0625\u0644\u0649 \u0627\u0644\u0641\u0646\u062F\u0642 \u0627\u0644\u0643\u0647\u0641\u064A", "\u0648\u062F\u064A\u0627\u0646 \u0643\u0628\u0627\u062F\u0648\u0643\u064A\u0627 | \u0645\u0634\u0627\u0647\u062F\u0629 \u0627\u0644\u0645\u0646\u0627\u0637\u064A\u062F \u0639\u0646\u062F \u0627\u0644\u0634\u0631\u0648\u0642 \u0648\u0645\u062A\u062D\u0641 \u063A\u0648\u0631\u064A\u0645\u0647 \u0627\u0644\u0645\u0641\u062A\u0648\u062D", "\u0627\u0644\u0645\u062F\u0646 \u062A\u062D\u062A \u0627\u0644\u0623\u0631\u0636 | \u062F\u064A\u0631\u0646\u0643\u0648\u064A\u0648 \u0648\u0648\u0627\u062F\u064A \u0625\u0647\u0644\u0627\u0631\u0627", "\u0627\u0644\u0639\u0648\u062F\u0629 \u0625\u0644\u0649 \u0625\u0633\u0637\u0646\u0628\u0648\u0644 | \u0631\u062D\u0644\u0629 \u062F\u0627\u062E\u0644\u064A\u0629 \u0648\u062C\u0648\u0644\u0629 \u0641\u064A \u0627\u0644\u0628\u0648\u0633\u0641\u0648\u0631", "\u064A\u0648\u0645 \u062D\u0631 | \u0644\u0644\u062A\u0633\u0648\u0642 \u0648\u0627\u0644\u0627\u0633\u062A\u0631\u0627\u062D\u0629", "\u0627\u0644\u0639\u0648\u062F\u0629 | \u0627\u0644\u062A\u0648\u062F\u064A\u0639 \u0641\u064A \u0627\u0644\u0645\u0637\u0627\u0631"],
    itinerary_en: ["Arrival in Istanbul | Airport pick-up and hotel check-in", "Sultanahmet | Hagia Sophia, the Blue Mosque and the Grand Bazaar", "To Cappadocia | Domestic flight and cave hotel check-in", "Cappadocia valleys | Balloons at sunrise and the Goreme open-air museum", "Underground cities | Derinkuyu and the Ihlara valley", "Back to Istanbul | Domestic flight and a Bosphorus cruise", "Free day | Shopping and rest", "Return | Airport drop-off"],
    photos: p("cappadocia")
  },
  {
    id: "georgia",
    kind: "group",
    weeks: [0, 3],
    seats: 25,
    ...common,
    title: "\u0643\u0631\u0648\u0628 \u062C\u0648\u0631\u062C\u064A\u0627: \u062A\u0628\u0644\u064A\u0633\u064A \u0648\u0643\u0627\u0632\u0628\u064A\u062C\u064A",
    title_en: "Georgia group: Tbilisi & Kazbegi",
    place: "\u062C\u0648\u0631\u062C\u064A\u0627",
    place_en: "Georgia",
    flag: "\u{1F1EC}\u{1F1EA}",
    from: "\u0623\u0631\u0628\u064A\u0644",
    from_en: "Erbil",
    days: 6,
    nights: 5,
    price: 109e4,
    child: 87e4,
    single: 23e4,
    hotel: "\u0641\u0646\u062F\u0642 4 \u0646\u062C\u0648\u0645 \u0648\u0633\u0637 \u062A\u0628\u0644\u064A\u0633\u064A",
    hotel_en: "4-star hotel in central Tbilisi",
    summary: "\u0627\u0644\u0645\u062F\u064A\u0646\u0629 \u0627\u0644\u0642\u062F\u064A\u0645\u0629 \u0648\u062D\u0645\u0651\u0627\u0645\u0627\u062A\u0647\u0627\u060C \u0648\u0637\u0631\u064A\u0642 \u0627\u0644\u0642\u0648\u0642\u0627\u0632 \u0625\u0644\u0649 \u062C\u0628\u0644 \u0643\u0627\u0632\u0628\u064A\u0643.",
    summary_en: "The old town and its baths, and the Caucasus road up to Mount Kazbek.",
    itinerary: ["\u0627\u0644\u0648\u0635\u0648\u0644 \u0625\u0644\u0649 \u062A\u0628\u0644\u064A\u0633\u064A | \u0627\u0644\u0627\u0633\u062A\u0642\u0628\u0627\u0644 \u0648\u0627\u0644\u062A\u0648\u062C\u0647 \u0625\u0644\u0649 \u0627\u0644\u0641\u0646\u062F\u0642", "\u062A\u0628\u0644\u064A\u0633\u064A \u0627\u0644\u0642\u062F\u064A\u0645\u0629 | \u0642\u0644\u0639\u0629 \u0646\u0627\u0631\u064A\u0643\u0627\u0644\u0627 \u0648\u062C\u0633\u0631 \u0627\u0644\u0633\u0644\u0627\u0645 \u0648\u0627\u0644\u062A\u0644\u0641\u0631\u064A\u0643", "\u0643\u0627\u0632\u0628\u064A\u062C\u064A | \u0642\u0644\u0639\u0629 \u0623\u0646\u0627\u0646\u0648\u0631\u064A \u0648\u0643\u0646\u064A\u0633\u0629 \u062C\u064A\u0631\u062C\u064A\u062A\u064A \u062A\u062D\u062A \u062C\u0628\u0644 \u0643\u0627\u0632\u0628\u064A\u0643", "\u0645\u062A\u0633\u062E\u064A\u062A\u0627 | \u0627\u0644\u0639\u0627\u0635\u0645\u0629 \u0627\u0644\u0642\u062F\u064A\u0645\u0629 \u0648\u062F\u064A\u0631 \u062C\u0641\u0627\u0631\u064A", "\u064A\u0648\u0645 \u062D\u0631 | \u0644\u0644\u062A\u0633\u0648\u0642 \u0623\u0648 \u062C\u0648\u0644\u0629 \u0627\u062E\u062A\u064A\u0627\u0631\u064A\u0629", "\u0627\u0644\u0639\u0648\u062F\u0629 | \u0627\u0644\u062A\u0648\u062F\u064A\u0639 \u0641\u064A \u0627\u0644\u0645\u0637\u0627\u0631"],
    itinerary_en: ["Arrival in Tbilisi | Pick-up and hotel check-in", "Old Tbilisi | Narikala fortress, the Bridge of Peace and the cable car", "Kazbegi | Ananuri fortress and Gergeti church below Mount Kazbek", "Mtskheta | The old capital and Jvari monastery", "Free day | Shopping or an optional tour", "Return | Airport drop-off"],
    photos: p("georgia")
  },
  {
    id: "baku",
    kind: "group",
    weeks: [2, 6],
    seats: 30,
    ...common,
    title: "\u0643\u0631\u0648\u0628 \u0623\u0630\u0631\u0628\u064A\u062C\u0627\u0646: \u0628\u0627\u0643\u0648 \u0648\u0642\u0628\u0627\u0644\u0627",
    title_en: "Azerbaijan group: Baku & Gabala",
    place: "\u0623\u0630\u0631\u0628\u064A\u062C\u0627\u0646",
    place_en: "Azerbaijan",
    flag: "\u{1F1E6}\u{1F1FF}",
    from: "\u0628\u063A\u062F\u0627\u062F",
    from_en: "Baghdad",
    days: 6,
    nights: 5,
    price: 105e4,
    child: 84e4,
    single: 22e4,
    hotel: "\u0641\u0646\u062F\u0642 4 \u0646\u062C\u0648\u0645 \u0642\u0631\u0628 \u0627\u0644\u0628\u0648\u0644\u064A\u0641\u0627\u0631\u062F",
    hotel_en: "4-star hotel near the Boulevard",
    summary: "\u0623\u0628\u0631\u0627\u062C \u0627\u0644\u0644\u0647\u0628 \u0648\u0627\u0644\u0645\u062F\u064A\u0646\u0629 \u0627\u0644\u0642\u062F\u064A\u0645\u0629 \u0639\u0644\u0649 \u0628\u062D\u0631 \u0642\u0632\u0648\u064A\u0646\u060C \u0648\u064A\u0648\u0645 \u0628\u064A\u0646 \u062C\u0628\u0627\u0644 \u0642\u0628\u0627\u0644\u0627.",
    summary_en: "The Flame Towers and old city on the Caspian, and a day in the Gabala mountains.",
    itinerary: ["\u0627\u0644\u0648\u0635\u0648\u0644 \u0625\u0644\u0649 \u0628\u0627\u0643\u0648 | \u0627\u0644\u0627\u0633\u062A\u0642\u0628\u0627\u0644 \u0648\u0627\u0644\u062A\u0648\u062C\u0647 \u0625\u0644\u0649 \u0627\u0644\u0641\u0646\u062F\u0642", "\u0628\u0627\u0643\u0648 | \u0627\u0644\u0645\u062F\u064A\u0646\u0629 \u0627\u0644\u0642\u062F\u064A\u0645\u0629 \u0648\u0628\u0631\u062C \u0627\u0644\u0639\u0630\u0631\u0627\u0621 \u0648\u0623\u0628\u0631\u0627\u062C \u0627\u0644\u0644\u0647\u0628", "\u0642\u0628\u0627\u0644\u0627 | \u0628\u062D\u064A\u0631\u0629 \u0646\u0648\u0647\u0648\u0631 \u0648\u0627\u0644\u062A\u0644\u0641\u0631\u064A\u0643", "\u0642\u0648\u0628\u0633\u062A\u0627\u0646 | \u0627\u0644\u0646\u0642\u0648\u0634 \u0627\u0644\u0635\u062E\u0631\u064A\u0629 \u0648\u0627\u0644\u062C\u0628\u0644 \u0627\u0644\u0645\u0634\u062A\u0639\u0644", "\u064A\u0648\u0645 \u062D\u0631 | \u0627\u0644\u0628\u0648\u0644\u064A\u0641\u0627\u0631\u062F \u0648\u0645\u0631\u0643\u0632 \u062D\u064A\u062F\u0631 \u0639\u0644\u064A\u064A\u0641", "\u0627\u0644\u0639\u0648\u062F\u0629 | \u0627\u0644\u062A\u0648\u062F\u064A\u0639 \u0641\u064A \u0627\u0644\u0645\u0637\u0627\u0631"],
    itinerary_en: ["Arrival in Baku | Pick-up and hotel check-in", "Baku | The old city, Maiden Tower and the Flame Towers", "Gabala | Lake Nohur and the cable car", "Gobustan | Rock carvings and the burning mountain", "Free day | The Boulevard and the Heydar Aliyev Center", "Return | Airport drop-off"],
    photos: p("baku")
  },
  {
    id: "dubai",
    kind: "trip",
    ...common,
    min: 2,
    title: "\u0631\u062D\u0644\u0629 \u062F\u0628\u064A \u0627\u0644\u0633\u064A\u0627\u062D\u064A\u0629",
    title_en: "Dubai getaway",
    place: "\u0627\u0644\u0625\u0645\u0627\u0631\u0627\u062A",
    place_en: "UAE",
    flag: "\u{1F1E6}\u{1F1EA}",
    from: "\u0628\u063A\u062F\u0627\u062F",
    from_en: "Baghdad",
    days: 5,
    nights: 4,
    price: 125e4,
    child: 98e4,
    single: 35e4,
    hotel: "\u0641\u0646\u062F\u0642 4 \u0646\u062C\u0648\u0645 \u0641\u064A \u062F\u0628\u064A",
    hotel_en: "4-star hotel in Dubai",
    summary: "\u0628\u0631\u062C \u062E\u0644\u064A\u0641\u0629 \u0648\u0633\u0641\u0627\u0631\u064A \u0627\u0644\u0635\u062D\u0631\u0627\u0621 \u0648\u0645\u0627\u0631\u064A\u0646\u0627 \u062F\u0628\u064A\u060C \u0628\u0627\u0644\u062A\u0627\u0631\u064A\u062E \u0627\u0644\u0630\u064A \u064A\u0646\u0627\u0633\u0628\u0643.",
    summary_en: "Burj Khalifa, a desert safari and Dubai Marina, on the dates you choose.",
    includes: ["\u062A\u0630\u0627\u0643\u0631 \u0627\u0644\u0637\u064A\u0631\u0627\u0646 \u0630\u0647\u0627\u0628 \u0648\u0639\u0648\u062F\u0629", "\u0627\u0644\u0641\u0646\u062F\u0642 \u0645\u0639 \u0627\u0644\u0625\u0641\u0637\u0627\u0631", "\u0633\u0641\u0627\u0631\u064A \u0627\u0644\u0635\u062D\u0631\u0627\u0621 \u0645\u0639 \u0627\u0644\u0639\u0634\u0627\u0621", "\u0633\u064A\u0627\u0631\u0629 \u062E\u0627\u0635\u0629 \u0644\u0644\u062C\u0648\u0644\u0627\u062A", "\u0627\u0644\u0627\u0633\u062A\u0642\u0628\u0627\u0644 \u0648\u0627\u0644\u062A\u0648\u062F\u064A\u0639 \u0641\u064A \u0627\u0644\u0645\u0637\u0627\u0631"],
    includes_en: ["Return flights", "Hotel with breakfast", "Desert safari with dinner", "Private car for the tours", "Airport pick-up and drop-off"],
    itinerary: ["\u0627\u0644\u0648\u0635\u0648\u0644 \u0625\u0644\u0649 \u062F\u0628\u064A | \u0627\u0644\u0627\u0633\u062A\u0642\u0628\u0627\u0644 \u0648\u0627\u0644\u062A\u0648\u062C\u0647 \u0625\u0644\u0649 \u0627\u0644\u0641\u0646\u062F\u0642", "\u0648\u0633\u0637 \u062F\u0628\u064A | \u0628\u0631\u062C \u062E\u0644\u064A\u0641\u0629 \u0648\u062F\u0628\u064A \u0645\u0648\u0644 \u0648\u0627\u0644\u0646\u0627\u0641\u0648\u0631\u0629", "\u0633\u0641\u0627\u0631\u064A \u0627\u0644\u0635\u062D\u0631\u0627\u0621 | \u0627\u0644\u0643\u062B\u0628\u0627\u0646 \u0648\u0627\u0644\u0645\u062E\u064A\u0645 \u0648\u0627\u0644\u0639\u0634\u0627\u0621", "\u0627\u0644\u0645\u0627\u0631\u064A\u0646\u0627 \u0648\u0627\u0644\u0646\u062E\u0644\u0629 | \u062C\u0648\u0644\u0629 \u0628\u062D\u0631\u064A\u0629 \u0648\u0634\u0627\u0637\u0626 \u062C\u064A \u0628\u064A \u0622\u0631", "\u0627\u0644\u0639\u0648\u062F\u0629 | \u0627\u0644\u062A\u0648\u062F\u064A\u0639 \u0641\u064A \u0627\u0644\u0645\u0637\u0627\u0631"],
    itinerary_en: ["Arrival in Dubai | Pick-up and hotel check-in", "Downtown | Burj Khalifa, Dubai Mall and the fountain", "Desert safari | Dunes, camp and dinner", "Marina & the Palm | A boat tour and JBR beach", "Return | Airport drop-off"],
    photos: p("dubai")
  },
  {
    id: "malaysia",
    kind: "trip",
    ...common,
    min: 2,
    title: "\u0631\u062D\u0644\u0629 \u0645\u0627\u0644\u064A\u0632\u064A\u0627: \u0643\u0648\u0627\u0644\u0627\u0644\u0645\u0628\u0648\u0631 \u0648\u0644\u0646\u0643\u0627\u0648\u064A",
    title_en: "Malaysia: Kuala Lumpur & Langkawi",
    place: "\u0645\u0627\u0644\u064A\u0632\u064A\u0627",
    place_en: "Malaysia",
    flag: "\u{1F1F2}\u{1F1FE}",
    from: "\u0628\u063A\u062F\u0627\u062F",
    from_en: "Baghdad",
    days: 9,
    nights: 8,
    price: 215e4,
    child: 169e4,
    single: 48e4,
    hotel: "\u0641\u0646\u0627\u062F\u0642 4 \u0646\u062C\u0648\u0645 \u0641\u064A \u0643\u0648\u0627\u0644\u0627\u0644\u0645\u0628\u0648\u0631 \u0648\u0644\u0646\u0643\u0627\u0648\u064A",
    hotel_en: "4-star hotels in Kuala Lumpur and Langkawi",
    summary: "\u0645\u0646\u0627\u0633\u0628\u0629 \u0644\u0644\u0639\u0648\u0627\u0626\u0644 \u0648\u0627\u0644\u0639\u0631\u0633\u0627\u0646: \u0623\u0628\u0631\u0627\u062C \u0628\u062A\u0631\u0648\u0646\u0627\u0633 \u0648\u0627\u0644\u0645\u0631\u062A\u0641\u0639\u0627\u062A \u0648\u0634\u0648\u0627\u0637\u0626 \u0644\u0646\u0643\u0627\u0648\u064A.",
    summary_en: "For families and newlyweds: the Petronas Towers, the highlands and Langkawi beaches.",
    includes: ["\u062A\u0630\u0627\u0643\u0631 \u0627\u0644\u0637\u064A\u0631\u0627\u0646 \u0627\u0644\u062F\u0648\u0644\u064A\u0629 \u0648\u0627\u0644\u062F\u0627\u062E\u0644\u064A\u0629", "\u0627\u0644\u0641\u0646\u0627\u062F\u0642 \u0645\u0639 \u0627\u0644\u0625\u0641\u0637\u0627\u0631", "\u0633\u064A\u0627\u0631\u0629 \u062E\u0627\u0635\u0629 \u0645\u0639 \u0633\u0627\u0626\u0642", "\u0627\u0644\u0627\u0633\u062A\u0642\u0628\u0627\u0644 \u0648\u0627\u0644\u062A\u0648\u062F\u064A\u0639 \u0641\u064A \u0627\u0644\u0645\u0637\u0627\u0631"],
    includes_en: ["International and domestic flights", "Hotels with breakfast", "Private car with driver", "Airport pick-up and drop-off"],
    itinerary: ["\u0627\u0644\u0648\u0635\u0648\u0644 \u0625\u0644\u0649 \u0643\u0648\u0627\u0644\u0627\u0644\u0645\u0628\u0648\u0631 | \u0627\u0644\u0627\u0633\u062A\u0642\u0628\u0627\u0644 \u0648\u0627\u0644\u062A\u0648\u062C\u0647 \u0625\u0644\u0649 \u0627\u0644\u0641\u0646\u062F\u0642", "\u0643\u0648\u0627\u0644\u0627\u0644\u0645\u0628\u0648\u0631 | \u0623\u0628\u0631\u0627\u062C \u0628\u062A\u0631\u0648\u0646\u0627\u0633 \u0648\u0628\u0631\u062C \u0627\u0644\u0645\u0646\u0627\u0631\u0629", "\u0645\u0631\u062A\u0641\u0639\u0627\u062A \u062C\u0646\u062A\u0646\u063A | \u0627\u0644\u062A\u0644\u0641\u0631\u064A\u0643 \u0648\u0643\u0647\u0648\u0641 \u0628\u0627\u062A\u0648 \u0641\u064A \u0627\u0644\u0637\u0631\u064A\u0642", "\u0628\u0648\u062A\u0631\u0627\u062C\u0627\u064A\u0627 | \u0627\u0644\u0645\u0633\u062C\u062F \u0627\u0644\u0648\u0631\u062F\u064A \u0648\u0627\u0644\u0628\u062D\u064A\u0631\u0629", "\u0625\u0644\u0649 \u0644\u0646\u0643\u0627\u0648\u064A | \u0631\u062D\u0644\u0629 \u062F\u0627\u062E\u0644\u064A\u0629 \u0648\u0627\u0644\u0648\u0635\u0648\u0644 \u0625\u0644\u0649 \u0627\u0644\u0641\u0646\u062F\u0642", "\u0644\u0646\u0643\u0627\u0648\u064A | \u0627\u0644\u062A\u0644\u0641\u0631\u064A\u0643 \u0648\u0627\u0644\u062C\u0633\u0631 \u0627\u0644\u0645\u0639\u0644\u0651\u0642", "\u062C\u0648\u0644\u0629 \u0627\u0644\u062C\u0632\u0631 | \u0642\u0627\u0631\u0628 \u0628\u064A\u0646 \u0627\u0644\u062C\u0632\u0631 \u0648\u0627\u0644\u0634\u0648\u0627\u0637\u0626", "\u064A\u0648\u0645 \u062D\u0631 | \u0644\u0644\u0628\u062D\u0631 \u0648\u0627\u0644\u062A\u0633\u0648\u0642", "\u0627\u0644\u0639\u0648\u062F\u0629 | \u0627\u0644\u062A\u0648\u062F\u064A\u0639 \u0641\u064A \u0627\u0644\u0645\u0637\u0627\u0631"],
    itinerary_en: ["Arrival in Kuala Lumpur | Pick-up and hotel check-in", "Kuala Lumpur | The Petronas Towers and KL Tower", "Genting Highlands | The cable car, with Batu Caves on the way", "Putrajaya | The pink mosque and the lake", "To Langkawi | Domestic flight and hotel check-in", "Langkawi | The cable car and the Sky Bridge", "Island hopping | By boat between islands and beaches", "Free day | Beach and shopping", "Return | Airport drop-off"],
    photos: p("malaysia")
  },
  {
    id: "egypt",
    kind: "trip",
    ...common,
    min: 2,
    title: "\u0631\u062D\u0644\u0629 \u0645\u0635\u0631: \u0627\u0644\u0642\u0627\u0647\u0631\u0629 \u0648\u0634\u0631\u0645 \u0627\u0644\u0634\u064A\u062E",
    title_en: "Egypt: Cairo & Sharm El Sheikh",
    place: "\u0645\u0635\u0631",
    place_en: "Egypt",
    flag: "\u{1F1EA}\u{1F1EC}",
    from: "\u0628\u063A\u062F\u0627\u062F",
    from_en: "Baghdad",
    days: 8,
    nights: 7,
    price: 129e4,
    child: 101e4,
    single: 31e4,
    hotel: "\u0641\u0646\u062F\u0642 4 \u0646\u062C\u0648\u0645 \u0641\u064A \u0627\u0644\u0642\u0627\u0647\u0631\u0629 \u0648\u0645\u0646\u062A\u062C\u0639 \u0639\u0644\u0649 \u0627\u0644\u0628\u062D\u0631 \u0641\u064A \u0634\u0631\u0645",
    hotel_en: "4-star hotel in Cairo and a beach resort in Sharm",
    summary: "\u0627\u0644\u0623\u0647\u0631\u0627\u0645\u0627\u062A \u0648\u062E\u0627\u0646 \u0627\u0644\u062E\u0644\u064A\u0644\u064A \u0648\u0627\u0644\u0646\u064A\u0644\u060C \u062B\u0645 \u0623\u064A\u0627\u0645 \u0639\u0644\u0649 \u0627\u0644\u0628\u062D\u0631 \u0627\u0644\u0623\u062D\u0645\u0631.",
    summary_en: "The pyramids, Khan el-Khalili and the Nile, then days on the Red Sea.",
    itinerary: ["\u0627\u0644\u0648\u0635\u0648\u0644 \u0625\u0644\u0649 \u0627\u0644\u0642\u0627\u0647\u0631\u0629 | \u0627\u0644\u0627\u0633\u062A\u0642\u0628\u0627\u0644 \u0648\u0627\u0644\u062A\u0648\u062C\u0647 \u0625\u0644\u0649 \u0627\u0644\u0641\u0646\u062F\u0642", "\u0627\u0644\u062C\u064A\u0632\u0629 | \u0627\u0644\u0623\u0647\u0631\u0627\u0645\u0627\u062A \u0648\u0623\u0628\u0648 \u0627\u0644\u0647\u0648\u0644 \u0648\u0627\u0644\u0645\u062A\u062D\u0641", "\u0627\u0644\u0642\u0627\u0647\u0631\u0629 \u0627\u0644\u0642\u062F\u064A\u0645\u0629 | \u0627\u0644\u062D\u0633\u064A\u0646 \u0648\u062E\u0627\u0646 \u0627\u0644\u062E\u0644\u064A\u0644\u064A \u0648\u0627\u0644\u0642\u0644\u0639\u0629", "\u0625\u0644\u0649 \u0634\u0631\u0645 \u0627\u0644\u0634\u064A\u062E | \u0627\u0644\u0648\u0635\u0648\u0644 \u0625\u0644\u0649 \u0627\u0644\u0645\u0646\u062A\u062C\u0639", "\u0631\u0623\u0633 \u0645\u062D\u0645\u062F | \u0631\u062D\u0644\u0629 \u0628\u062D\u0631\u064A\u0629 \u0648\u063A\u0648\u0635 \u0633\u0637\u062D\u064A", "\u064A\u0648\u0645 \u062D\u0631 | \u0634\u0627\u0637\u0626 \u0627\u0644\u0645\u0646\u062A\u062C\u0639 \u0648\u062E\u0644\u064A\u062C \u0646\u0639\u0645\u0629", "\u0627\u0644\u0639\u0648\u062F\u0629 \u0625\u0644\u0649 \u0627\u0644\u0642\u0627\u0647\u0631\u0629 | \u0639\u0634\u0627\u0621 \u0639\u0644\u0649 \u0628\u0627\u062E\u0631\u0629 \u0641\u064A \u0627\u0644\u0646\u064A\u0644", "\u0627\u0644\u0639\u0648\u062F\u0629 | \u0627\u0644\u062A\u0648\u062F\u064A\u0639 \u0641\u064A \u0627\u0644\u0645\u0637\u0627\u0631"],
    itinerary_en: ["Arrival in Cairo | Pick-up and hotel check-in", "Giza | The pyramids, the Sphinx and the museum", "Old Cairo | Al-Hussein, Khan el-Khalili and the Citadel", "To Sharm El Sheikh | Resort check-in", "Ras Mohammed | A boat trip and snorkelling", "Free day | The resort beach and Naama Bay", "Back to Cairo | Dinner on a Nile boat", "Return | Airport drop-off"],
    photos: p("egypt")
  },
  {
    id: "paris",
    kind: "trip",
    ...common,
    min: 2,
    title: "\u0631\u062D\u0644\u0629 \u0628\u0627\u0631\u064A\u0633",
    title_en: "Paris getaway",
    place: "\u0641\u0631\u0646\u0633\u0627",
    place_en: "France",
    flag: "\u{1F1EB}\u{1F1F7}",
    from: "\u0628\u063A\u062F\u0627\u062F",
    from_en: "Baghdad",
    days: 6,
    nights: 5,
    price: 249e4,
    child: 195e4,
    single: 65e4,
    hotel: "\u0641\u0646\u062F\u0642 3 \u0646\u062C\u0648\u0645 \u0642\u0631\u064A\u0628 \u0645\u0646 \u0627\u0644\u0645\u062A\u0631\u0648",
    hotel_en: "3-star hotel near the metro",
    summary: "\u0628\u0631\u062C \u0625\u064A\u0641\u0644 \u0648\u0627\u0644\u0644\u0648\u0641\u0631 \u0648\u0646\u0647\u0631 \u0627\u0644\u0633\u064A\u0646\u060C \u0628\u0627\u0644\u062A\u0627\u0631\u064A\u062E \u0627\u0644\u0630\u064A \u064A\u0646\u0627\u0633\u0628\u0643.",
    summary_en: "The Eiffel Tower, the Louvre and the Seine, on the dates you choose.",
    excludes: ["\u0631\u0633\u0648\u0645 \u0641\u064A\u0632\u0627 \u0634\u0646\u063A\u0646", ...EXCLUDED],
    excludes_en: ["Schengen visa fees", ...EXCLUDED_EN],
    itinerary: ["\u0627\u0644\u0648\u0635\u0648\u0644 \u0625\u0644\u0649 \u0628\u0627\u0631\u064A\u0633 | \u0627\u0644\u0627\u0633\u062A\u0642\u0628\u0627\u0644 \u0648\u0627\u0644\u062A\u0648\u062C\u0647 \u0625\u0644\u0649 \u0627\u0644\u0641\u0646\u062F\u0642", "\u0628\u0631\u062C \u0625\u064A\u0641\u0644 | \u0627\u0644\u0628\u0631\u062C \u0648\u0633\u0627\u062D\u0629 \u062A\u0631\u0648\u0643\u0627\u062F\u064A\u0631\u0648 \u0648\u062C\u0648\u0644\u0629 \u0641\u064A \u0646\u0647\u0631 \u0627\u0644\u0633\u064A\u0646", "\u0627\u0644\u0644\u0648\u0641\u0631 | \u0627\u0644\u0645\u062A\u062D\u0641 \u0648\u062D\u062F\u0627\u0626\u0642 \u0627\u0644\u062A\u0648\u064A\u0644\u0631\u064A \u0648\u0627\u0644\u0634\u0627\u0646\u0632\u0644\u064A\u0632\u064A\u0647", "\u0642\u0635\u0631 \u0641\u0631\u0633\u0627\u064A | \u0627\u0644\u0642\u0635\u0631 \u0648\u0627\u0644\u062D\u062F\u0627\u0626\u0642", "\u064A\u0648\u0645 \u062D\u0631 | \u0644\u0644\u062A\u0633\u0648\u0642 \u0623\u0648 \u062F\u064A\u0632\u0646\u064A \u0644\u0627\u0646\u062F", "\u0627\u0644\u0639\u0648\u062F\u0629 | \u0627\u0644\u062A\u0648\u062F\u064A\u0639 \u0641\u064A \u0627\u0644\u0645\u0637\u0627\u0631"],
    itinerary_en: ["Arrival in Paris | Pick-up and hotel check-in", "Eiffel Tower | The tower, Trocadero and a Seine cruise", "The Louvre | The museum, the Tuileries and the Champs-Elysees", "Versailles | The palace and gardens", "Free day | Shopping or Disneyland", "Return | Airport drop-off"],
    photos: p("paris")
  }
];

// src/tours.js
var MAX_PHOTO = 900 * 1024;
var DAY = 864e5;
var KINDS2 = ["group", "trip"];
var localDay = (plus = 0) => new Date(Date.now() + 3 * 36e5 + plus * DAY).toISOString().slice(0, 10);
var seeded = false;
async function seed(db) {
  if (seeded) return;
  const done = await db.prepare("SELECT v FROM settings WHERE k = 'tours_seeded'").first();
  if (!done) {
    let first = 20;
    while ((/* @__PURE__ */ new Date(`${localDay(first)}T00:00:00Z`)).getUTCDay() !== 4) first++;
    const t = now();
    await db.batch([
      ...SAMPLE_TOURS.map(({ id, weeks = [], seats = 0, ...x }, i) => db.prepare(
        "INSERT OR IGNORE INTO tours (id, data, active, sort, created_at, updated_at) VALUES (?, ?, 1, ?, ?, ?)"
      ).bind(id, JSON.stringify({
        ...x,
        sample: true,
        departures: weeks.map((w) => ({ date: localDay(first + w * 7), seats }))
      }), i, t, t)),
      db.prepare("INSERT OR IGNORE INTO settings (k, v) VALUES ('tours_seeded', ?)").bind(JSON.stringify(t))
    ]);
  }
  seeded = true;
}
async function bookedSeats(db) {
  const { results } = await db.prepare(
    `SELECT json_extract(extra, '$.tour.id') AS id, json_extract(extra, '$.tour.date') AS date,
       SUM(MAX(0, CAST(json_extract(extra, '$.tour.adults') AS INTEGER)) + MAX(0, CAST(json_extract(extra, '$.tour.children') AS INTEGER))) AS n
     FROM bookings WHERE type = 'tour' AND status != 'canceled' GROUP BY 1, 2`
  ).all();
  return new Map(results.map((r) => [`${r.id}|${r.date}`, r.n || 0]));
}
var tourOut = (row, booked) => {
  const d = JSON.parse(row.data);
  return {
    ...d,
    id: row.id,
    active: !!row.active,
    sort: row.sort,
    departures: d.departures.map((x) => {
      const n = booked.get(`${row.id}|${x.date}`) || 0;
      return { ...x, booked: n, left: Math.max(0, x.seats - n) };
    })
  };
};
var photoResponse = (row) => new Response(new Uint8Array(row.data), {
  headers: {
    "Content-Type": row.mime,
    "X-Content-Type-Options": "nosniff",
    "Cache-Control": "public, max-age=31536000, immutable",
    "Access-Control-Allow-Origin": "*"
  }
});
function cleanBookedTour(x) {
  const id = str(x?.id, 40), date = str(x?.date, 10);
  const adults = int(x?.adults, 1, 20), children = int(x?.children, 0, 20), singles = int(x?.singles, 0, 20);
  if (!/^[a-z0-9-]{3,40}$/.test(id) || !/^\d{4}-\d{2}-\d{2}$/.test(date)) return null;
  return adults === null || children === null || singles === null ? null : { id, date, adults, children, singles };
}
async function publicTours(db, path) {
  const pm = path.match(/^\/tours\/photo\/([a-f0-9]{24})$/);
  if (pm) {
    const row = await db.prepare("SELECT mime, data FROM tour_photos WHERE id = ?").bind(pm[1]).first();
    return row ? photoResponse(row) : fail(404, "not found");
  }
  if (path !== "/tours") return null;
  await seed(db);
  const [{ results }, booked] = await Promise.all([
    db.prepare("SELECT * FROM tours WHERE active = 1 ORDER BY sort, created_at").all(),
    bookedSeats(db)
  ]);
  const from = localDay(1);
  return json({
    tours: results.map((r) => {
      const { active, sort, sample, ...x } = tourOut(r, booked);
      return {
        ...x,
        departures: x.departures.filter((d) => d.date >= from).map(({ date, seats, left }) => ({ date, seats, left }))
      };
    })
  });
}
var list = (v, n, max) => Array.isArray(v) ? v.map((x) => str(x, max)).filter(Boolean).slice(0, n) : [];
var int = (v, min, max) => Number.isInteger(v) && v >= min && v <= max ? v : null;
var PHOTO = /^\/(api\/tours\/photo\/[a-f0-9]{24}|tours\/[a-z0-9-]+\.jpg)$/;
function clean2(b) {
  const days = int(b.days, 1, 60), price = int(b.price, 1e3, 1e8);
  const t = {
    kind: KINDS2.includes(b.kind) ? b.kind : "group",
    title: str(b.title, 120),
    title_en: str(b.title_en, 120),
    place: str(b.place, 80),
    place_en: str(b.place_en, 80),
    flag: str(b.flag, 8),
    from: str(b.from, 60),
    from_en: str(b.from_en, 60),
    summary: str(b.summary, 600),
    summary_en: str(b.summary_en, 600),
    hotel: str(b.hotel, 120),
    hotel_en: str(b.hotel_en, 120),
    days,
    nights: int(b.nights, 0, 60) ?? Math.max(0, (days || 1) - 1),
    price,
    child: int(b.child, 0, 1e8) ?? price,
    single: int(b.single, 0, 1e8) ?? 0,
    min: int(b.min, 1, 20) ?? 1,
    includes: list(b.includes, 20, 160),
    includes_en: list(b.includes_en, 20, 160),
    excludes: list(b.excludes, 20, 160),
    excludes_en: list(b.excludes_en, 20, 160),
    itinerary: list(b.itinerary, 60, 400),
    itinerary_en: list(b.itinerary_en, 60, 400),
    photos: (Array.isArray(b.photos) ? b.photos : []).slice(0, 12).map((p2) => ({ src: str(p2?.src, 80), credit: str(p2?.credit, 160), link: /^https:\/\//.test(p2?.link || "") ? str(p2.link, 300) : "" })).filter((p2) => PHOTO.test(p2.src)),
    departures: []
  };
  if (!t.title) return { error: "tour title is required" };
  if (!days) return { error: "tour days are required" };
  if (!price) return { error: "tour price is required" };
  if (t.kind === "group") {
    const seen = /* @__PURE__ */ new Set();
    for (const d of (Array.isArray(b.departures) ? b.departures : []).slice(0, 60)) {
      const seats = int(d?.seats, 1, 500);
      if (!/^\d{4}-\d{2}-\d{2}$/.test(d?.date || "") || Number.isNaN(Date.parse(d.date)) || !seats) {
        return { error: "invalid departure" };
      }
      if (!seen.has(d.date)) t.departures.push({ date: d.date, seats });
      seen.add(d.date);
    }
    t.departures.sort((a, c) => a.date.localeCompare(c.date));
  }
  return { tour: t };
}
var uploaded = (tour) => tour.photos.map((p2) => p2.src.match(/^\/api\/tours\/photo\/([a-f0-9]{24})$/)?.[1]).filter(Boolean);
function imageType(b) {
  if (b[0] === 255 && b[1] === 216 && b[2] === 255) return "image/jpeg";
  if (b[0] === 137 && b[1] === 80 && b[2] === 78 && b[3] === 71) return "image/png";
  return "";
}
async function adminTours(request, db, path, body, me, log2) {
  const method = request.method;
  await seed(db);
  if (path === "/tours" && method === "GET") {
    const [{ results }, booked] = await Promise.all([
      db.prepare("SELECT * FROM tours ORDER BY sort, created_at").all(),
      bookedSeats(db)
    ]);
    return json({ tours: results.map((r) => tourOut(r, booked)) });
  }
  if (me.role !== "owner") return fail(403, "owners only");
  if (path === "/tours/photo" && method === "PUT") {
    const buf = new Uint8Array(await request.arrayBuffer());
    if (!buf.length || buf.length > MAX_PHOTO) return fail(413, "photo is too large");
    const mime = imageType(buf);
    if (!mime) return fail(400, "not a photo");
    const id = randomHex(12);
    await db.prepare("INSERT INTO tour_photos (id, mime, data, created_at) VALUES (?, ?, ?, ?)").bind(id, mime, buf, now()).run();
    return json({ src: `/api/tours/photo/${id}` });
  }
  const m = path.match(/^\/tours(?:\/([a-z0-9-]{3,40}))?$/);
  if (!m) return null;
  const old = m[1] ? await db.prepare("SELECT * FROM tours WHERE id = ?").bind(m[1]).first() : null;
  if (m[1] && !old) return fail(404, "not found");
  const dropPhotos = async (ids) => {
    if (ids.length) await db.batch(ids.map((id) => db.prepare("DELETE FROM tour_photos WHERE id = ?").bind(id)));
  };
  if (old && method === "PATCH") {
    const active = body.active === true ? 1 : 0;
    await db.prepare("UPDATE tours SET active = ?, updated_at = ? WHERE id = ?").bind(active, now(), old.id).run();
    await log2(db, me, "tour", old.id, `${active ? "\u0625\u0638\u0647\u0627\u0631" : "\u0625\u062E\u0641\u0627\u0621"}: ${JSON.parse(old.data).title}`);
    return json({ ok: true });
  }
  if (old && method === "DELETE") {
    const tour = JSON.parse(old.data);
    await db.prepare("DELETE FROM tours WHERE id = ?").bind(old.id).run();
    await dropPhotos(uploaded(tour));
    await log2(db, me, "tour_delete", old.id, tour.title);
    return json({ ok: true });
  }
  if (old && method === "PUT" || !m[1] && method === "POST") {
    const { tour, error } = clean2(body);
    if (error) return fail(400, error);
    const t = now(), id = old?.id || `t${randomHex(6)}`;
    if (old) {
      await db.prepare("UPDATE tours SET data = ?, updated_at = ? WHERE id = ?").bind(JSON.stringify(tour), t, id).run();
      const keep = new Set(uploaded(tour));
      await dropPhotos(uploaded(JSON.parse(old.data)).filter((x) => !keep.has(x)));
    } else {
      const first = await db.prepare("SELECT MIN(sort) AS n FROM tours").first();
      await db.prepare("INSERT INTO tours (id, data, active, sort, created_at, updated_at) VALUES (?, ?, 1, ?, ?, ?)").bind(id, JSON.stringify(tour), (first?.n ?? 0) - 1, t, t).run();
    }
    await log2(db, me, old ? "tour" : "tour_add", id, tour.title);
    return json({ ok: true, id });
  }
  return null;
}

// src/customer.js
var TYPES = ["flight", "hotel", "visa", "esim", "tour"];
var DAY2 = 864e5;
async function customerOf(request, db) {
  const token = bearer(request);
  if (!token) return null;
  const row = await db.prepare("SELECT phone, expires FROM customer_sessions WHERE token_hash = ?").bind(await sha256(token)).first();
  if (!row || row.expires < Date.now()) return null;
  return db.prepare("SELECT phone, name FROM customers WHERE phone = ?").bind(row.phone).first();
}
var forCustomer = (r) => {
  const b = bookingOut(r, true);
  delete b.extra.fares;
  return { ...b, note: void 0 };
};
async function invoiceData(db, row) {
  const s = await getSettings(db);
  const b = forCustomer(row);
  delete b.key;
  return {
    number: `INV-${row.id.slice(2)}`,
    issued_at: row.created_at,
    paid: row.status === "confirmed" || row.status === "issued",
    booking: b,
    company: {
      name: s.company_name,
      address: s.company_address,
      tax_id: s.tax_id,
      phone: s.phone,
      whatsapp: s.whatsapp,
      email: s.email
    }
  };
}
function cleanTravelers(list2) {
  if (!Array.isArray(list2)) return [];
  return list2.slice(0, 30).map((x) => ({
    id: str(x?.id, 30),
    first: str(x?.first, 60),
    last: str(x?.last, 60),
    passport: str(x?.passport, 20),
    type: ["adult", "child", "infant"].includes(x?.type) ? x.type : "adult",
    gender: ["M", "F"].includes(x?.gender) ? x.gender : "",
    birth: str(x?.birth, 10),
    nationality: str(x?.nationality, 40),
    expiry: str(x?.expiry, 10),
    updated: Number(x?.updated) || 0
  })).filter((x) => x.id && x.first);
}
async function readTicket(db, id) {
  const { results } = await db.prepare("SELECT data FROM ticket_chunks WHERE booking_id = ? ORDER BY idx").bind(id).all();
  return new Blob(results.map((r) => new Uint8Array(r.data)), { type: "application/pdf" });
}
var ticketResponse = async (db, row, inline = false) => new Response(await readTicket(db, row.id), {
  headers: {
    "Content-Type": "application/pdf",
    "Content-Disposition": `${inline ? "inline" : "attachment"}; filename="ticket-${row.id}.pdf"`,
    "Cache-Control": "private, no-store",
    "Access-Control-Allow-Origin": "*"
  }
});
async function customerApi(request, env, ctx, path, url) {
  const db = env.DB;
  const method = request.method;
  const body = method === "GET" ? {} : await request.json().catch(() => ({}));
  const ip = request.headers.get("CF-Connecting-IP") || "local";
  if (path === "/config" && method === "GET") {
    const s = await getSettings(db);
    return json({
      whatsapp: s.whatsapp,
      phone: s.phone,
      email: s.email,
      live_prices: s.price_source === "live" && !!duffelKey(env, s),
      login: whatsappReady(env, s) || env.OTP_DEMO === "1"
    });
  }
  if (path.startsWith("/tours") && method === "GET") return publicTours(db, path);
  if (path === "/discount" && method === "POST") {
    if (!await allow(db, `code:${ip}`, 30, 3600)) return fail(429, "too many attempts");
    const s = await getSettings(db);
    return json({ percent: s.codes[str(body.code, 30).toUpperCase()] || 0 });
  }
  if (path === "/flights" && method === "GET") {
    const s = await getSettings(db);
    if (s.price_source !== "live" || !duffelKey(env, s)) return json({ source: "mock" });
    const p2 = url.searchParams;
    const q = {
      from: str(p2.get("from"), 3).toUpperCase(),
      to: str(p2.get("to"), 3).toUpperCase(),
      date: str(p2.get("date"), 10),
      cabin: +p2.get("cabin") || 0,
      adults: Math.min(9, Math.max(1, +p2.get("adults") || 1)),
      children: Math.min(8, Math.max(0, +p2.get("children") || 0)),
      infants: Math.min(4, Math.max(0, +p2.get("infants") || 0))
    };
    if (!/^[A-Z]{3}$/.test(q.from) || !/^[A-Z]{3}$/.test(q.to) || !/^\d{4}-\d{2}-\d{2}$/.test(q.date)) {
      return fail(400, "invalid search");
    }
    if (!await allow(db, `search:${ip}`, 60, 600)) return fail(429, "too many searches");
    const cacheKey = new Request(`https://cache.journeygate/flights?${new URLSearchParams(Object.entries(q))}`);
    const cache = caches.default;
    const hit = await cache.match(cacheKey);
    if (hit) return hit;
    try {
      const res = json({ source: "live", flights: await searchFlights(env, s, q, await airlineRules(db)) });
      res.headers.set("Cache-Control", "max-age=300");
      ctx.waitUntil(cache.put(cacheKey, res.clone()));
      res.headers.set("Cache-Control", "no-store");
      return res;
    } catch (e) {
      console.error(e);
      return fail(502, "flight search failed");
    }
  }
  if (path === "/auth/otp" && method === "POST") {
    const phone = normPhone(body.phone);
    if (!phone) return fail(400, "invalid phone");
    const demo = env.OTP_DEMO === "1";
    if (!whatsappReady(env, await getSettings(db)) && !demo) return fail(503, "login unavailable");
    if (!await allow(db, `otp:${phone}`, 5, 3600) || !await allow(db, `otpip:${ip}`, 20, 3600)) {
      return fail(429, "too many codes");
    }
    const code = otpCode();
    await db.prepare(`INSERT INTO otp (phone, code_hash, expires, attempts) VALUES (?, ?, ?, 0)
      ON CONFLICT(phone) DO UPDATE SET code_hash = excluded.code_hash, expires = excluded.expires, attempts = 0`).bind(phone, await sha256(`${phone}:${code}`), Date.now() + 10 * 6e4).run();
    if (demo) {
      console.log(`OTP for ${phone}: ${code}`);
    } else {
      try {
        await sendOtp(env, await getSettings(db), phone, code);
      } catch (e) {
        console.error(e);
        await db.prepare(`INSERT INTO settings (k, v) VALUES ('wa_error', ?) ON CONFLICT(k) DO UPDATE SET v = excluded.v`).bind(JSON.stringify({ at: now(), error: String(e.message || e).slice(0, 400) })).run();
        return fail(502, "could not send code");
      }
    }
    await db.prepare("DELETE FROM settings WHERE k = 'wa_error'").run();
    return json({ ok: true, phone });
  }
  if (path === "/auth/verify" && method === "POST") {
    const phone = normPhone(body.phone);
    const row = phone && await db.prepare("SELECT * FROM otp WHERE phone = ?").bind(phone).first();
    if (!row || row.expires < Date.now()) return fail(400, "code expired");
    if (row.attempts >= 5) return fail(429, "too many attempts");
    await db.prepare("UPDATE otp SET attempts = attempts + 1 WHERE phone = ?").bind(phone).run();
    if (!await sameSecret(await sha256(`${phone}:${str(body.code, 6)}`), row.code_hash)) {
      return fail(400, "wrong code");
    }
    await db.prepare("DELETE FROM otp WHERE phone = ?").bind(phone).run();
    const t = now();
    await db.prepare(`INSERT INTO customers (phone, name, created_at, last_login) VALUES (?, ?, ?, ?)
      ON CONFLICT(phone) DO UPDATE SET last_login = excluded.last_login`).bind(phone, str(body.name, 80), t, t).run();
    const token = randomHex();
    await db.prepare("INSERT INTO customer_sessions (token_hash, phone, expires) VALUES (?, ?, ?)").bind(await sha256(token), phone, Date.now() + 180 * DAY2).run();
    const c = await db.prepare("SELECT phone, name FROM customers WHERE phone = ?").bind(phone).first();
    return json({ token, phone: c.phone, name: c.name });
  }
  if (path === "/auth/logout" && method === "POST") {
    await db.prepare("DELETE FROM customer_sessions WHERE token_hash = ?").bind(await sha256(bearer(request))).run();
    return json({ ok: true });
  }
  if (path === "/me" && (method === "GET" || method === "PUT")) {
    const me = await customerOf(request, db);
    if (!me) return fail(401, "signed out");
    if (method === "PUT") {
      me.name = str(body.name, 80);
      await db.prepare("UPDATE customers SET name = ? WHERE phone = ?").bind(me.name, me.phone).run();
    }
    return json(me);
  }
  if (path === "/me/bookings" && method === "GET") {
    const me = await customerOf(request, db);
    if (!me) return fail(401, "signed out");
    const { results } = await db.prepare(
      "SELECT * FROM bookings WHERE customer_phone = ? ORDER BY created_at DESC LIMIT 500"
    ).bind(me.phone).all();
    return json({ bookings: results.map(forCustomer) });
  }
  if (path === "/me/travelers" && (method === "GET" || method === "PUT")) {
    const me = await customerOf(request, db);
    if (!me) return fail(401, "signed out");
    const row = await db.prepare("SELECT data FROM saved_travelers WHERE phone = ?").bind(me.phone).first();
    let list2 = row ? JSON.parse(row.data) : [];
    if (method === "PUT") {
      const byId = new Map(list2.map((x) => [x.id, x]));
      for (const x of cleanTravelers(body.travelers)) {
        if (!byId.has(x.id) || (byId.get(x.id).updated || 0) <= x.updated) byId.set(x.id, x);
      }
      const removed = new Set(Array.isArray(body.removed) ? body.removed.map((x) => str(x, 30)) : []);
      list2 = [...byId.values()].filter((x) => !removed.has(x.id)).slice(0, 30);
      await db.prepare(`INSERT INTO saved_travelers (phone, data, updated_at) VALUES (?, ?, ?)
        ON CONFLICT(phone) DO UPDATE SET data = excluded.data, updated_at = excluded.updated_at`).bind(me.phone, JSON.stringify(list2), now()).run();
    }
    return json({ travelers: list2 });
  }
  if (path === "/me/claim" && method === "POST") {
    const me = await customerOf(request, db);
    if (!me) return fail(401, "signed out");
    const items = Array.isArray(body.items) ? body.items.slice(0, 100) : [];
    for (const it of items) {
      await db.prepare("UPDATE bookings SET customer_phone = ? WHERE id = ? AND key = ? AND customer_phone = ''").bind(me.phone, str(it.id, 12), str(it.key, 64)).run();
    }
    return json({ ok: true });
  }
  if (path === "/bookings" && method === "POST") {
    const b = {
      id: str(body.id, 12),
      key: str(body.key, 64),
      type: str(body.type, 10),
      title: str(body.title, 200),
      subtitle: str(body.subtitle, 200),
      date: str(body.date, 40),
      method: str(body.method, 80),
      name: str(body.name, 80),
      phone: str(body.phone, 30)
    };
    const lines = Array.isArray(body.lines) ? body.lines.slice(0, 40).map((l) => str(l, 300)) : [];
    const amount = Number.isInteger(body.amount) && body.amount >= 0 ? body.amount : -1;
    const details = body.extra && typeof body.extra === "object" ? body.extra : {};
    if (b.type === "tour") details.tour = cleanBookedTour(details.tour);
    const extra = JSON.stringify(details);
    if (!/^JG[A-Z0-9]{6}$/.test(b.id) || b.key.length < 16 || !TYPES.includes(b.type) || !b.title || !b.name || !b.phone || amount < 0 || b.type === "tour" && !details.tour || extra.length > 12e3 || Number.isNaN(Date.parse(b.date))) {
      return fail(400, "invalid booking");
    }
    if (!await allow(db, `book:${ip}`, 30, 3600)) return fail(429, "too many bookings");
    const me = await customerOf(request, db);
    const t = now();
    const r = await db.prepare(
      `INSERT OR IGNORE INTO bookings (id,key,type,title,subtitle,date,amount,method,lines,name,phone,created_at,updated_at,customer_phone,extra)
       VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)`
    ).bind(
      b.id,
      b.key,
      b.type,
      b.title,
      b.subtitle,
      b.date,
      amount,
      b.method,
      JSON.stringify(lines),
      b.name,
      b.phone,
      t,
      t,
      me?.phone || "",
      extra
    ).run();
    const saved = await db.prepare("SELECT key FROM bookings WHERE id = ?").bind(b.id).first();
    if (saved.key !== b.key) return fail(409, "reference already used");
    if (r.meta.changes) {
      ctx.waitUntil(getSettings(db).then((s) => telegram(env, s, newBookingText({ ...b, amount }, url.origin))));
    }
    return json({ ok: true });
  }
  if (path === "/bookings/status" && method === "POST") {
    const items = Array.isArray(body.items) ? body.items.slice(0, 100) : [];
    const statuses = {}, tickets = {}, tracking = {}, ids = [];
    for (const it of items) {
      const row = await db.prepare("SELECT id, status, ticket_size, tracking FROM bookings WHERE id = ? AND key = ?").bind(str(it.id, 12), str(it.key, 64)).first();
      if (!row) continue;
      statuses[row.id] = row.status;
      tickets[row.id] = row.ticket_size > 0;
      tracking[row.id] = JSON.parse(row.tracking || "{}");
      ids.push(row.id);
    }
    let notifications = [];
    if (ids.length) {
      const { results } = await db.prepare(
        `SELECT id, booking_id, kind, at FROM notifications WHERE booking_id IN (${ids.map(() => "?").join(",")})
         ORDER BY id DESC LIMIT 100`
      ).bind(...ids).all();
      notifications = results;
    }
    return json({ statuses, tickets, tracking, notifications });
  }
  if (path === "/bookings/cancel" && method === "POST") {
    const row = await db.prepare("SELECT * FROM bookings WHERE id = ? AND key = ?").bind(str(body.id, 12), str(body.key, 64)).first();
    if (!row) return fail(404, "not found");
    if (row.status === "issued") return fail(409, "ticket already issued");
    if (row.status !== "canceled") {
      await db.prepare("UPDATE bookings SET status = 'canceled', updated_at = ? WHERE id = ?").bind(now(), row.id).run();
      ctx.waitUntil(getSettings(db).then((s) => telegram(env, s, `\u274C \u0623\u0644\u063A\u0649 \u0627\u0644\u0632\u0628\u0648\u0646 \u0627\u0644\u062D\u062C\u0632 ${row.id}
${row.title}
${row.name} \xB7 ${row.phone}`)));
    }
    return json({ ok: true });
  }
  const tm = path.match(/^\/bookings\/(JG[A-Z0-9]{6})\/(ticket|invoice)$/);
  if (tm && method === "GET") {
    const row = await db.prepare("SELECT * FROM bookings WHERE id = ?").bind(tm[1]).first();
    const key = url.searchParams.get("key") || "";
    const me = row && !key ? await customerOf(request, db) : null;
    const mine = row && (key && await sameSecret(key, row.key) || me && me.phone === row.customer_phone);
    if (!mine) return fail(404, "not found");
    if (tm[2] === "invoice") return json(await invoiceData(db, row));
    if (!row.ticket_size) return fail(404, "not found");
    return ticketResponse(db, row, url.searchParams.has("view"));
  }
  if (path.startsWith("/support")) {
    return customerSupport(request, env, ctx, path, url, body, await customerOf(request, db));
  }
  return null;
}

// src/reports.js
var DAY3 = `substr(datetime(created_at, '+3 hours'), 1, 10)`;
var PAID = `status IN ('confirmed', 'issued')`;
var isDay2 = (s) => /^\d{4}-\d{2}-\d{2}$/.test(s || "");
function shift(day, days) {
  const d = /* @__PURE__ */ new Date(day + "T00:00:00Z");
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
    FROM bookings WHERE ${DAY3} BETWEEN ? AND ?`).bind(from, to).first();
}
async function grouped(db, field, from, to, limit = 50) {
  const { results } = await db.prepare(`SELECT ${field} AS k, COUNT(*) AS count,
      COALESCE(SUM(CASE WHEN ${PAID} THEN amount END), 0) AS revenue
    FROM bookings WHERE ${DAY3} BETWEEN ? AND ? GROUP BY k ORDER BY revenue DESC, count DESC LIMIT ${limit}`).bind(from, to).all();
  return results;
}
async function reports(db, url) {
  const p2 = url.searchParams;
  const today2 = new Date(Date.now() + 3 * 36e5).toISOString().slice(0, 10);
  const to = isDay2(p2.get("to")) ? p2.get("to") : today2;
  const from = isDay2(p2.get("from")) ? p2.get("from") : shift(to, -29);
  if (from > to) return fail(400, "invalid period");
  const days = Math.round((Date.parse(to) - Date.parse(from)) / 864e5) + 1;
  if (days > 731) return fail(400, "period too long");
  const prevTo = shift(from, -1), prevFrom = shift(prevTo, -(days - 1));
  const [now2, before, byType, byMethod, byDay, routes, staff, chats, customers] = await Promise.all([
    summary(db, from, to),
    summary(db, prevFrom, prevTo),
    grouped(db, "type", from, to),
    grouped(db, "method", from, to),
    db.prepare(`SELECT ${DAY3} AS day, COUNT(*) AS count,
        COALESCE(SUM(CASE WHEN ${PAID} THEN amount END), 0) AS revenue
      FROM bookings WHERE ${DAY3} BETWEEN ? AND ? GROUP BY day ORDER BY day`).bind(from, to).all(),
    db.prepare(`SELECT title AS k, COUNT(*) AS count,
        COALESCE(SUM(CASE WHEN ${PAID} THEN amount END), 0) AS revenue
      FROM bookings WHERE ${DAY3} BETWEEN ? AND ? AND type = 'flight' GROUP BY title ORDER BY count DESC, revenue DESC LIMIT 10`).bind(from, to).all(),
    db.prepare(`SELECT staff_name AS k, COUNT(*) AS count,
        SUM(CASE WHEN action = 'status' THEN 1 ELSE 0 END) AS statuses,
        SUM(CASE WHEN action = 'ticket' THEN 1 ELSE 0 END) AS tickets,
        SUM(CASE WHEN action = 'support_reply' THEN 1 ELSE 0 END) AS replies
      FROM audit WHERE substr(datetime(at, '+3 hours'), 1, 10) BETWEEN ? AND ? AND action != 'login'
      GROUP BY staff_name ORDER BY count DESC`).bind(from, to).all(),
    db.prepare(`SELECT COUNT(*) AS n FROM chats WHERE substr(datetime(created_at, '+3 hours'), 1, 10) BETWEEN ? AND ?`).bind(from, to).first(),
    db.prepare(`SELECT COUNT(*) AS n FROM customers WHERE substr(datetime(created_at, '+3 hours'), 1, 10) BETWEEN ? AND ?`).bind(from, to).first()
  ]);
  return json({
    from,
    to,
    days,
    previous: { from: prevFrom, to: prevTo, ...before },
    ...now2,
    average: now2.paid ? Math.round(now2.revenue / now2.paid) : 0,
    by_type: byType,
    by_method: byMethod,
    by_day: byDay.results,
    routes: routes.results,
    staff: staff.results,
    new_chats: chats.n,
    new_customers: customers.n
  });
}

// src/admin.js
var FLIGHT_STATES = ["on_time", "delayed", "boarding", "departed", "landed", "canceled", "changed"];
var STATUSES = ["active", "confirmed", "issued", "canceled"];
var STATUS_AR2 = { active: "\u0642\u064A\u062F \u0627\u0644\u0645\u0631\u0627\u062C\u0639\u0629", confirmed: "\u0645\u0624\u0643\u062F", issued: "\u062A\u0645 \u0627\u0644\u0625\u0635\u062F\u0627\u0631", canceled: "\u0645\u0644\u063A\u0649" };
var ROLES = ["owner", "agent"];
var DAY4 = 864e5;
var MAX_TICKET = 10 * 1024 * 1024;
var CHUNK = 900 * 1024;
var ROOT = { id: 0, username: "admin", name: "\u0627\u0644\u0645\u062F\u064A\u0631", role: "owner", active: 1 };
async function staffOf(request, db) {
  const token = bearer(request);
  if (!token) return null;
  const s = await db.prepare("SELECT staff_id, expires FROM staff_sessions WHERE token_hash = ?").bind(await sha256(token)).first();
  if (!s || s.expires < Date.now()) return null;
  if (s.staff_id === 0) return ROOT;
  const u = await db.prepare("SELECT id, username, name, role, active FROM staff WHERE id = ?").bind(s.staff_id).first();
  return u && u.active ? u : null;
}
var log = (db, who, action, target, detail = "") => db.prepare("INSERT INTO audit (at, staff_id, staff_name, action, target, detail) VALUES (?, ?, ?, ?, ?, ?)").bind(now(), who.id, who.name, action, target, String(detail).slice(0, 500)).run();
var staffOut = (u) => ({ id: u.id, username: u.username, name: u.name, role: u.role, active: !!u.active, created_at: u.created_at });
async function adminApi(request, env, ctx, path, url) {
  const db = env.DB;
  const method = request.method;
  const isUpload = (path.endsWith("/ticket") || path === "/tours/photo") && method === "PUT";
  const body = method === "GET" || isUpload ? {} : await request.json().catch(() => ({}));
  if (path === "/login" && method === "POST") {
    const username = str(body.username, 40).toLowerCase();
    const password = typeof body.password === "string" ? body.password : "";
    if (!await allow(db, `login:${username}`, 10, 900)) return fail(429, "too many attempts");
    let who = null;
    if (username === "admin") {
      if (!env.ADMIN_PASSWORD) return fail(503, "admin password is not set");
      if (await sameSecret(password, env.ADMIN_PASSWORD)) who = ROOT;
    } else {
      const u = await db.prepare("SELECT * FROM staff WHERE username = ?").bind(username).first();
      if (u && u.active && await checkPassword(password, u.pass)) who = u;
    }
    if (!who) return fail(401, "wrong username or password");
    const token = randomHex();
    await db.prepare("INSERT INTO staff_sessions (token_hash, staff_id, expires) VALUES (?, ?, ?)").bind(await sha256(token), who.id, Date.now() + 14 * DAY4).run();
    await db.prepare("DELETE FROM staff_sessions WHERE expires < ?").bind(Date.now()).run();
    await log(db, who, "login", who.username);
    return json({ token, name: who.name, role: who.role, username: who.username });
  }
  const me = await staffOf(request, db);
  if (!me) return fail(401, "unauthorized");
  const owner = me.role === "owner";
  if (path === "/me" && method === "GET") return json({ name: me.name, role: me.role, username: me.username });
  if (path === "/logout" && method === "POST") {
    await db.prepare("DELETE FROM staff_sessions WHERE token_hash = ?").bind(await sha256(bearer(request))).run();
    return json({ ok: true });
  }
  if (path === "/bookings" && method === "GET") {
    const { results } = await db.prepare("SELECT * FROM bookings ORDER BY created_at DESC LIMIT 3000").all();
    return json({ bookings: results.map((r) => bookingOut(r)) });
  }
  const bm = path.match(/^\/bookings\/(JG[A-Z0-9]{6})(?:\/(ticket|tracking|invoice))?$/);
  if (bm && bm[2] === "invoice" && method === "GET") {
    const row = await db.prepare("SELECT * FROM bookings WHERE id = ?").bind(bm[1]).first();
    return row ? json(await invoiceData(db, row)) : fail(404, "not found");
  }
  if (bm && bm[2] === "tracking" && method === "PUT") {
    const row = await db.prepare("SELECT * FROM bookings WHERE id = ?").bind(bm[1]).first();
    if (!row) return fail(404, "not found");
    const tr = {
      state: FLIGHT_STATES.includes(body.state) ? body.state : "",
      time: /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(body.time || "") ? body.time : "",
      terminal: str(body.terminal, 10),
      gate: str(body.gate, 10),
      note: str(body.note, 200),
      at: now(),
      by: me.name
    };
    const clear = !tr.state && !tr.time && !tr.terminal && !tr.gate && !tr.note;
    const t = now();
    await db.prepare("UPDATE bookings SET tracking = ?, updated_at = ? WHERE id = ?").bind(clear ? "{}" : JSON.stringify(tr), t, row.id).run();
    await log(db, me, "tracking", row.id, clear ? "\u0645\u0633\u062D" : trackingText(tr));
    if (!clear && body.notify !== false) {
      await notifyCustomer(env, db, await getSettings(db), { ...row, phone_norm: normPhone(row.phone), tracking_new: tr }, "flight");
    }
    const fresh = await db.prepare("SELECT * FROM bookings WHERE id = ?").bind(row.id).first();
    return json({ booking: bookingOut(fresh) });
  }
  if (path.startsWith("/support")) {
    const r = await adminSupport(request, env, path, url, body, me, log);
    if (r) return r;
  }
  {
    const r = await adminSuppliers(request, env, path, body, me, log);
    if (r) return r;
  }
  if (path === "/tours" || path.startsWith("/tours/")) {
    const r = await adminTours(request, db, path, body, me, log);
    if (r) return r;
  }
  if (bm && (!bm[2] || bm[2] === "ticket")) {
    const row = await db.prepare("SELECT * FROM bookings WHERE id = ?").bind(bm[1]).first();
    if (!row) return fail(404, "not found");
    const settings = await getSettings(db);
    const forNotify = { ...row, phone_norm: normPhone(row.phone) };
    if (!bm[2] && method === "PATCH") {
      const status = STATUSES.includes(body.status) ? body.status : row.status;
      const note = typeof body.note === "string" ? str(body.note, 1e3) : row.note;
      const t = now();
      await db.prepare("UPDATE bookings SET status = ?, note = ?, updated_at = ? WHERE id = ?").bind(status, note, t, row.id).run();
      if (status !== row.status) {
        await log(db, me, "status", row.id, `${STATUS_AR2[row.status]} \u2192 ${STATUS_AR2[status]}`);
        if (status !== "active") await notifyCustomer(env, db, settings, forNotify, status);
      }
      if (note !== row.note) await log(db, me, "note", row.id, note);
      return json({ booking: bookingOut({ ...row, status, note, updated_at: t }) });
    }
    if (bm[2] && method === "GET") {
      if (!row.ticket_size) return fail(404, "no ticket");
      return ticketResponse(db, row, true);
    }
    if (bm[2] && method === "PUT") {
      const buf = new Uint8Array(await request.arrayBuffer());
      if (!buf.length || buf.length > MAX_TICKET) return fail(413, "file must be under 10 MB");
      if (String.fromCharCode(...buf.slice(0, 5)) !== "%PDF-") return fail(400, "not a pdf");
      let name = "ticket.pdf";
      try {
        name = str(decodeURIComponent(request.headers.get("X-File-Name") || ""), 120) || name;
      } catch {
      }
      const stmts = [db.prepare("DELETE FROM ticket_chunks WHERE booking_id = ?").bind(row.id)];
      for (let i = 0, n = 0; i < buf.length; i += CHUNK, n++) {
        stmts.push(db.prepare("INSERT INTO ticket_chunks (booking_id, idx, data) VALUES (?, ?, ?)").bind(row.id, n, buf.slice(i, i + CHUNK)));
      }
      const t = now();
      stmts.push(db.prepare("UPDATE bookings SET ticket_name = ?, ticket_size = ?, ticket_at = ?, updated_at = ? WHERE id = ?").bind(name, buf.length, t, t, row.id));
      await db.batch(stmts);
      await log(db, me, "ticket", row.id, `${name} (${Math.ceil(buf.length / 1024)} KB)`);
      await notifyCustomer(env, db, settings, forNotify, "ticket");
      const fresh = await db.prepare("SELECT * FROM bookings WHERE id = ?").bind(row.id).first();
      return json({ booking: bookingOut(fresh) });
    }
    if (bm[2] && method === "DELETE") {
      const t = now();
      await db.batch([
        db.prepare("DELETE FROM ticket_chunks WHERE booking_id = ?").bind(row.id),
        db.prepare("UPDATE bookings SET ticket_name = '', ticket_size = 0, ticket_at = '', updated_at = ? WHERE id = ?").bind(t, row.id)
      ]);
      await log(db, me, "ticket_delete", row.id, row.ticket_name);
      const fresh = await db.prepare("SELECT * FROM bookings WHERE id = ?").bind(row.id).first();
      return json({ booking: bookingOut(fresh) });
    }
  }
  if (!owner) return fail(403, "owners only");
  if (path === "/staff" && method === "GET") {
    const { results } = await db.prepare("SELECT * FROM staff ORDER BY id").all();
    return json({ staff: [staffOut({ ...ROOT, created_at: "" }), ...results.map(staffOut)] });
  }
  if (path === "/staff" && method === "POST") {
    const username = str(body.username, 40).toLowerCase();
    const name = str(body.name, 80);
    const role = ROLES.includes(body.role) ? body.role : "agent";
    const password = typeof body.password === "string" ? body.password : "";
    if (!/^[a-z0-9._-]{3,40}$/.test(username) || username === "admin") return fail(400, "invalid username");
    if (!name) return fail(400, "name is required");
    if (password.length < 8) return fail(400, "password must be at least 8 characters");
    const exists = await db.prepare("SELECT id FROM staff WHERE username = ?").bind(username).first();
    if (exists) return fail(409, "username taken");
    await db.prepare("INSERT INTO staff (username, name, role, pass, active, created_at) VALUES (?, ?, ?, ?, 1, ?)").bind(username, name, role, await hashPassword(password), now()).run();
    await log(db, me, "staff_add", username, `${name} \xB7 ${role}`);
    const u = await db.prepare("SELECT * FROM staff WHERE username = ?").bind(username).first();
    return json({ staff: staffOut(u) });
  }
  const sm = path.match(/^\/staff\/(\d+)$/);
  if (sm && method === "PATCH") {
    const u = await db.prepare("SELECT * FROM staff WHERE id = ?").bind(+sm[1]).first();
    if (!u) return fail(404, "not found");
    const name = typeof body.name === "string" && str(body.name, 80) ? str(body.name, 80) : u.name;
    const role = ROLES.includes(body.role) ? body.role : u.role;
    const active = typeof body.active === "boolean" ? body.active ? 1 : 0 : u.active;
    let pass = u.pass;
    const changes = [];
    if (typeof body.password === "string" && body.password) {
      if (body.password.length < 8) return fail(400, "password must be at least 8 characters");
      pass = await hashPassword(body.password);
      changes.push("\u0643\u0644\u0645\u0629 \u0627\u0644\u0645\u0631\u0648\u0631");
    }
    if (name !== u.name) changes.push(`\u0627\u0644\u0627\u0633\u0645: ${name}`);
    if (role !== u.role) changes.push(`\u0627\u0644\u0635\u0644\u0627\u062D\u064A\u0629: ${role}`);
    if (active !== u.active) changes.push(active ? "\u062A\u0641\u0639\u064A\u0644" : "\u0625\u064A\u0642\u0627\u0641");
    await db.prepare("UPDATE staff SET name = ?, role = ?, active = ?, pass = ? WHERE id = ?").bind(name, role, active, pass, u.id).run();
    if (!active || pass !== u.pass) await db.prepare("DELETE FROM staff_sessions WHERE staff_id = ?").bind(u.id).run();
    if (changes.length) await log(db, me, "staff_edit", u.username, changes.join("\u060C "));
    return json({ staff: staffOut({ ...u, name, role, active }) });
  }
  if (path === "/reports" && method === "GET") return reports(db, url);
  if (path === "/audit" && method === "GET") {
    const before = +url.searchParams.get("before") || 0;
    const { results } = await db.prepare(
      `SELECT * FROM audit ${before ? "WHERE id < ?" : ""} ORDER BY id DESC LIMIT 200`
    ).bind(...before ? [before] : []).all();
    return json({ entries: results });
  }
  if (path === "/settings" && method === "GET") {
    const s = await getSettings(db);
    return json({
      ...s,
      // Which secrets are set on the server; their values are never sent.
      secrets: {
        duffel: !!duffelKey(env, s),
        telegram: !!env.TELEGRAM_BOT_TOKEN,
        whatsapp: !!(env.WHATSAPP_TOKEN && env.WHATSAPP_PHONE_ID),
        msg91: !!(env.MSG91_AUTH_KEY || s.keys.msg91),
        msg91_saved: !!s.keys.msg91
      },
      wa_error: JSON.parse((await db.prepare("SELECT v FROM settings WHERE k = 'wa_error'").first())?.v || "null")
    });
  }
  if (path === "/settings" && method === "PUT") {
    const codes = {};
    for (const [k, v] of Object.entries(body.codes || {}).slice(0, 50)) {
      const code = str(k, 30).toUpperCase(), pct = Number(v);
      if (/^[A-Z0-9]{3,30}$/.test(code) && Number.isInteger(pct) && pct >= 1 && pct <= 90) codes[code] = pct;
    }
    const fx = {};
    for (const [k, v] of Object.entries(body.fx || {}).slice(0, 10)) {
      const cur = str(k, 3).toUpperCase(), rate = Number(v);
      if (/^[A-Z]{3}$/.test(cur) && rate > 0 && rate < 1e5) fx[cur] = rate;
    }
    const markup = Number(body.markup);
    const s = {
      whatsapp: str(body.whatsapp, 20).replace(/\D/g, ""),
      phone: str(body.phone, 20),
      email: str(body.email, 80),
      codes,
      price_source: body.price_source === "live" ? "live" : "mock",
      fx: Object.keys(fx).length ? fx : DEFAULT_SETTINGS.fx,
      markup: markup >= 0 && markup <= 50 ? markup : DEFAULT_SETTINGS.markup,
      telegram_chat_id: str(body.telegram_chat_id, 40),
      wa_otp_template: str(body.wa_otp_template, 60) || DEFAULT_SETTINGS.wa_otp_template,
      wa_update_template: str(body.wa_update_template, 60),
      wa_lang: /^[a-z]{2}(_[A-Z]{2})?$/.test(body.wa_lang || "") ? body.wa_lang : "ar",
      msg91_number: str(body.msg91_number, 20).replace(/\D/g, ""),
      company_name: str(body.company_name, 120) || DEFAULT_SETTINGS.company_name,
      company_address: str(body.company_address, 200),
      tax_id: str(body.tax_id, 40)
    };
    if (!s.whatsapp || !s.phone) return fail(400, "whatsapp and phone are required");
    const before = await getSettings(db);
    if (typeof body.msg91_key === "string" && body.msg91_key.trim()) {
      const key = body.msg91_key.trim();
      if (!/^[A-Za-z0-9]{10,100}$/.test(key)) return fail(400, "invalid msg91 key");
      await saveKey(db, "msg91", key);
      await log(db, me, "settings", "settings", "\u0645\u0641\u062A\u0627\u062D MSG91");
    } else if (body.msg91_key_clear === true) {
      await saveKey(db, "msg91", "");
      await log(db, me, "settings", "settings", "\u062D\u0630\u0641 \u0645\u0641\u062A\u0627\u062D MSG91");
    }
    await db.prepare("INSERT INTO settings (k, v) VALUES ('main', ?) ON CONFLICT(k) DO UPDATE SET v = excluded.v").bind(JSON.stringify(s)).run();
    const changed = Object.keys(s).filter((k) => JSON.stringify(s[k]) !== JSON.stringify(before[k]));
    if (changed.length) await log(db, me, "settings", "settings", changed.join("\u060C "));
    return json(s);
  }
  if (path === "/telegram/test" && method === "POST") {
    if (!env.TELEGRAM_BOT_TOKEN) return fail(400, "TELEGRAM_BOT_TOKEN is not set");
    const s = await getSettings(db);
    if (!s.telegram_chat_id) return fail(400, "chat id is not set");
    await telegram(env, s, `\u2705 \u062A\u062C\u0631\u0628\u0629 \u0625\u0634\u0639\u0627\u0631\u0627\u062A \u0628\u0648\u0627\u0628\u0629 \u0627\u0644\u0631\u062D\u0644\u0629 \u0645\u0646 ${me.name}`);
    return json({ ok: true });
  }
  return fail(404, "not found");
}

// src/worker.js
function startDay(row) {
  try {
    const seg = JSON.parse(row.extra || "{}").segments?.[0];
    if (seg?.dep) return String(seg.dep).slice(0, 10);
  } catch {
  }
  return String(row.date).slice(0, 10);
}
async function sendReminders(env, at = Date.now()) {
  const db = env.DB;
  await prepare(db);
  const local = new Date(at + 3 * 36e5);
  if (local.getUTCHours() < 10) return 0;
  const tomorrow = new Date(local.getTime() + 864e5).toISOString().slice(0, 10);
  const { results } = await db.prepare(
    `SELECT * FROM bookings WHERE status IN ('confirmed', 'issued') AND reminded_at = ''
     AND substr(date, 1, 10) BETWEEN ? AND ?`
  ).bind(local.toISOString().slice(0, 10), new Date(local.getTime() + 2 * 864e5).toISOString().slice(0, 10)).all();
  const due = results.filter((r) => startDay(r) === tomorrow);
  if (!due.length) return 0;
  const settings = await getSettings(db);
  for (const row of due) {
    await db.prepare("UPDATE bookings SET reminded_at = ? WHERE id = ?").bind(now(), row.id).run();
    await notifyCustomer(env, db, settings, { ...row, phone_norm: normPhone(row.phone) }, "reminder");
  }
  await telegram(env, settings, `\u23F0 \u0631\u062D\u0644\u0627\u062A \u0627\u0644\u063A\u062F (${due.length}):
${due.map((r) => `${r.id} \xB7 ${r.title} \xB7 ${r.name} ${r.phone}`).join("\n")}`);
  return due.length;
}
var worker_default = {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    if (!url.pathname.startsWith("/api/")) return env.ASSETS.fetch(request);
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });
    try {
      await prepare(env.DB);
      const path = url.pathname.slice(4);
      if (path.startsWith("/admin/")) return await adminApi(request, env, ctx, path.slice(6), url);
      return await customerApi(request, env, ctx, path, url) || fail(404, "not found");
    } catch (e) {
      console.error(e);
      return fail(500, "server error");
    }
  },
  async scheduled(event, env, ctx) {
    ctx.waitUntil(sendReminders(env, event.scheduledTime).catch((e) => console.error("reminders", e)));
  }
};
export {
  worker_default as default,
  sendReminders
};
