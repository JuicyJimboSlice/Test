// Serves the app, and fetches orbit data from CelesTrak on its behalf (two fixed queries only).
const BASE = 'https://celestrak.org/NORAD/elements/gp.php?';
export default {
  async fetch(request, env, ctx) {
    const path = new URL(request.url).pathname;
    if (!path.startsWith('/ct/')) return env.ASSETS.fetch(request);
    if (request.method !== 'GET') return new Response('Method not allowed', { status: 405 });
    const sat = path.match(/^\/ct\/sat\/(\d{1,9})$/);
    const query = path === '/ct/geo' ? 'GROUP=geo&FORMAT=json' : sat ? `CATNR=${sat[1]}&FORMAT=tle` : null;
    if (!query) return new Response('Not found', { status: 404 });
    const key = new Request(new URL(path, request.url).href);
    const hit = await caches.default.match(key);
    if (hit) return hit;
    let up;
    try { up = await fetch(BASE + query, { headers: { 'User-Agent': 'DishSkyFinder/1.0' } }); }
    catch { return new Response('CelesTrak unreachable', { status: 502 }); }
    if (!up.ok) return new Response('CelesTrak returned ' + up.status, { status: 502 });
    const body = await up.text();
    const good = sat ? /^1 /m.test(body) : body.trimStart().startsWith('[');
    if (!good) return new Response('No orbit data', { status: 404 });
    // CelesTrak updates every 2 hours and asks clients not to download more often.
    const res = new Response(body, { headers: { 'Content-Type': sat ? 'text/plain' : 'application/json', 'Cache-Control': 'public, max-age=7200' } });
    ctx.waitUntil(caches.default.put(key, res.clone()));
    return res;
  }
};
