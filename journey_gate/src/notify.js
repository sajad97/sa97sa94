// Notifications: a record the app shows in its inbox, an optional WhatsApp
// message to the customer, and an optional Telegram message to the staff.
// Sending is best effort: a failure is logged and never fails the request.

import { now } from './util.js';

const WA_API = (env) => env.WHATSAPP_API || 'https://graph.facebook.com/v21.0';
const TG_API = (env) => env.TELEGRAM_API || 'https://api.telegram.org';

const STATUS_AR = { active: 'قيد المراجعة', confirmed: 'مؤكد', issued: 'تم الإصدار', canceled: 'ملغى' };

export const whatsappReady = (env) => !!(env.WHATSAPP_TOKEN && env.WHATSAPP_PHONE_ID);

async function whatsappTemplate(env, to, name, params, button) {
  const components = [{ type: 'body', parameters: params.map((text) => ({ type: 'text', text })) }];
  if (button) components.push({ type: 'button', sub_type: 'url', index: '0', parameters: [{ type: 'text', text: button }] });
  const r = await fetch(`${WA_API(env)}/${env.WHATSAPP_PHONE_ID}/messages`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${env.WHATSAPP_TOKEN}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      messaging_product: 'whatsapp', to, type: 'template',
      template: { name, language: { code: 'ar' }, components },
    }),
  });
  if (!r.ok) throw new Error(`whatsapp ${r.status}: ${(await r.text()).slice(0, 300)}`);
}

/**
 * Sends a login code with a WhatsApp "authentication" template, whose body
 * and copy-code button both take the code.
 */
export const sendOtp = (env, settings, phone, code) =>
  whatsappTemplate(env, phone, settings.wa_otp_template || 'otp', [code], code);

export async function telegram(env, settings, text) {
  if (!env.TELEGRAM_BOT_TOKEN || !settings.telegram_chat_id) return;
  try {
    const r = await fetch(`${TG_API(env)}/bot${env.TELEGRAM_BOT_TOKEN}/sendMessage`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ chat_id: settings.telegram_chat_id, text, disable_web_page_preview: true }),
    });
    if (!r.ok) console.error('telegram', r.status, (await r.text()).slice(0, 300));
  } catch (e) {
    console.error('telegram', e);
  }
}

export const newBookingText = (b, origin) =>
  [`🧳 حجز جديد ${b.id}`, b.title, b.subtitle, `${b.name} · ${b.phone}`,
    `${Number(b.amount).toLocaleString('en-US')} د.ع · ${b.method}`, `${origin}/admin/`].join('\n');

export const FLIGHT_STATE_AR = {
  on_time: 'في موعدها', delayed: 'متأخرة', boarding: 'بدأ الصعود', departed: 'أقلعت',
  landed: 'هبطت', canceled: 'أُلغيت الرحلة', changed: 'تغيّر الموعد',
};

export function trackingText(tr) {
  if (!tr) return '';
  return [FLIGHT_STATE_AR[tr.state] || '', tr.time ? `الموعد ${tr.time.replace('T', ' ')}` : '',
    tr.terminal ? `صالة ${tr.terminal}` : '', tr.gate ? `بوابة ${tr.gate}` : '', tr.note || '']
    .filter(Boolean).join(' · ');
}

/**
 * Tells the customer about a change to their booking: kind is a status
 * (confirmed, issued, canceled), "ticket" when a ticket file was added,
 * "flight" when the flight status changed, or "reminder" the day before.
 */
export async function notifyCustomer(env, db, settings, booking, kind) {
  await db.prepare('INSERT INTO notifications (booking_id, kind, at) VALUES (?, ?, ?)')
    .bind(booking.id, kind, now()).run();
  const to = booking.customer_phone || booking.phone_norm;
  if (!whatsappReady(env) || !settings.wa_update_template || !to) return;
  const what = {
    ticket: 'تذكرتك جاهزة للتحميل من التطبيق',
    flight: `تحديث على رحلتك: ${trackingText(booking.tracking_new)}`,
    reminder: 'رحلتك غداً، تأكد من جوازك ووصولك للمطار قبل 3 ساعات',
  }[kind] || `حالة الحجز: ${STATUS_AR[kind] || kind}`;
  try {
    await whatsappTemplate(env, to, settings.wa_update_template, [booking.id, what]);
  } catch (e) {
    console.error('whatsapp update', e);
  }
}
