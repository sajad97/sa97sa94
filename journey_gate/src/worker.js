// Journey Gate worker: serves the site (landing, web app, admin panel) and the
// API under /api. Static files come from the assets binding.

import { prepare, customerApi } from './customer.js';
import { adminApi } from './admin.js';
import { CORS, fail } from './util.js';

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    if (!url.pathname.startsWith('/api/')) return env.ASSETS.fetch(request);
    if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });
    try {
      await prepare(env.DB);
      const path = url.pathname.slice(4);
      if (path.startsWith('/admin/')) return await adminApi(request, env, ctx, path.slice(6), url);
      return (await customerApi(request, env, ctx, path, url)) || fail(404, 'not found');
    } catch (e) {
      console.error(e);
      return fail(500, 'server error');
    }
  },
};
