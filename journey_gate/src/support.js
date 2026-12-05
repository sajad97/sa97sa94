// Live support chat between customers (app or website) and the staff in the
// admin panel. A conversation belongs to the device that started it: the app
// keeps its id and a secret key, the server keeps only the key's hash.

import { getSettings } from './db.js';
import { telegram } from './notify.js';
import { json, fail, str, now, sha256, sameSecret, allow } from './util.js';

const MAX_TEXT = 2000;

async function chatOf(db, id, key) {
  if (!/^C[a-f0-9]{16}$/.test(id) || key.length < 16) return null;
  const c = await db.prepare('SELECT * FROM chats WHERE id = ?').bind(id).first();
  return c && (await sameSecret(await sha256(key), c.key_hash)) ? c : null;
}

const messagesOf = async (db, chatId, after = 0) =>
  (await db.prepare('SELECT id, sender, staff_name, text, at FROM chat_messages WHERE chat_id = ? AND id > ? ORDER BY id LIMIT 300')
    .bind(chatId, after).all()).results;

export const chatOut = (c) => ({
  id: c.id, name: c.name, phone: c.phone, customer_phone: c.customer_phone, last_at: c.last_at,
  last_text: c.last_text, unread: c.unread_staff, closed: !!c.closed, created_at: c.created_at,
});

/** Customer routes under /api/support. [me] is the signed-in customer or null. */
export async function customerSupport(request, env, ctx, path, url, body, me) {
  const db = env.DB;
  const method = request.method;
  const ip = request.headers.get('CF-Connecting-IP') || 'local';

  // Read the conversation; staff replies count as read once fetched.
  if (path === '/support' && method === 'GET') {
    const p = url.searchParams;
    const c = await chatOf(db, str(p.get('chat'), 17), str(p.get('key'), 64));
    if (!c) return json({ messages: [], unread: 0 });
    const messages = await messagesOf(db, c.id, +p.get('after') || 0);
    if (p.get('peek') !== '1' && c.unread_customer) {
      await db.prepare('UPDATE chats SET unread_customer = 0 WHERE id = ?').bind(c.id).run();
    }
    return json({ messages, unread: p.get('peek') === '1' ? c.unread_customer : 0 });
  }

  if (path === '/support' && method === 'POST') {
    const id = str(body.chat, 17), key = str(body.key, 64);
    const text = str(body.text, MAX_TEXT);
    if (!/^C[a-f0-9]{16}$/.test(id) || key.length < 16 || !text) return fail(400, 'invalid message');
    if (!(await allow(db, `chat:${id}`, 30, 600)) || !(await allow(db, `chatip:${ip}`, 60, 3600))) {
      return fail(429, 'too many messages');
    }
    const t = now();
    const name = str(body.name, 80) || me?.name || 'زائر';
    const phone = str(body.phone, 30);
    let c = await db.prepare('SELECT * FROM chats WHERE id = ?').bind(id).first();
    if (c && !(await sameSecret(await sha256(key), c.key_hash))) return fail(403, 'not your chat');
    const quiet = !c || c.closed || Date.parse(c.last_at) < Date.now() - 15 * 60000;
    if (!c) {
      await db.prepare(`INSERT INTO chats (id, key_hash, name, phone, customer_phone, last_at, last_text, unread_staff, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, 0, ?)`).bind(id, await sha256(key), name, phone, me?.phone || '', t, '', t).run();
    }
    await db.batch([
      db.prepare("INSERT INTO chat_messages (chat_id, sender, text, at) VALUES (?, 'customer', ?, ?)").bind(id, text, t),
      db.prepare(`UPDATE chats SET name = ?, phone = CASE WHEN ? = '' THEN phone ELSE ? END,
        customer_phone = CASE WHEN ? = '' THEN customer_phone ELSE ? END,
        last_at = ?, last_text = ?, unread_staff = unread_staff + 1, closed = 0 WHERE id = ?`)
        .bind(name, phone, phone, me?.phone || '', me?.phone || '', t, text.slice(0, 200), id),
    ]);
    // Staff hear about a new conversation, or one that was quiet for a while.
    if (quiet) {
      ctx.waitUntil(getSettings(db).then((s) =>
        telegram(env, s, `💬 رسالة دعم من ${name}${phone ? ` · ${phone}` : ''}\n${text.slice(0, 300)}\n${url.origin}/admin/#support`)));
    }
    return json({ ok: true, messages: await messagesOf(db, id, +body.after || 0) });
  }

  return null;
}

/** Staff routes under /api/admin/support. */
export async function adminSupport(request, env, path, url, body, me, log) {
  const db = env.DB;
  const method = request.method;

  if (path === '/support' && method === 'GET') {
    const { results } = await db.prepare('SELECT * FROM chats ORDER BY last_at DESC LIMIT 300').all();
    return json({ chats: results.map(chatOut) });
  }

  const m = path.match(/^\/support\/(C[a-f0-9]{16})(\/close)?$/);
  if (!m) return null;
  const c = await db.prepare('SELECT * FROM chats WHERE id = ?').bind(m[1]).first();
  if (!c) return fail(404, 'not found');

  if (!m[2] && method === 'GET') {
    if (c.unread_staff) await db.prepare('UPDATE chats SET unread_staff = 0 WHERE id = ?').bind(c.id).run();
    return json({ chat: chatOut({ ...c, unread_staff: 0 }), messages: await messagesOf(db, c.id, +url.searchParams.get('after') || 0) });
  }

  if (!m[2] && method === 'POST') {
    const text = str(body.text, MAX_TEXT);
    if (!text) return fail(400, 'empty message');
    const t = now();
    await db.batch([
      db.prepare("INSERT INTO chat_messages (chat_id, sender, staff_name, text, at) VALUES (?, 'staff', ?, ?, ?)").bind(c.id, me.name, text, t),
      db.prepare('UPDATE chats SET last_at = ?, last_text = ?, unread_customer = unread_customer + 1, unread_staff = 0, closed = 0 WHERE id = ?')
        .bind(t, text.slice(0, 200), c.id),
    ]);
    await log(db, me, 'support_reply', c.name, text.slice(0, 200));
    return json({ messages: await messagesOf(db, c.id, +body.after || 0) });
  }

  if (m[2] && method === 'POST') {
    const closed = body.closed === false ? 0 : 1;
    await db.prepare('UPDATE chats SET closed = ?, unread_staff = 0 WHERE id = ?').bind(closed, c.id).run();
    await log(db, me, closed ? 'support_close' : 'support_open', c.name);
    return json({ ok: true });
  }

  return fail(404, 'not found');
}
