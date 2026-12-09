import { DurableObject } from 'cloudflare:workers';
// Password gate for Dish Sky Finder, plus a helper that fetches orbit data from CelesTrak (two fixed queries only).
// The password is a Cloudflare secret named SAT_PASSWORD; it is never in this repository.
// A correct password sets a signed cookie for a year. Changing the password signs every phone out.
// Open without it: the app icon and manifest, the offline helper sw.js (so phones can update to the signed-in version),
// and the published copies of CelesTrak's public satellite lists.
const OPEN = new Set(['/manifest.webmanifest', '/icon-180.png', '/icon-512.png', '/sw.js', '/data/geo.json', '/data/leo.json', '/data/starlink.json']);
const YEAR = 365 * 864e5, enc = new TextEncoder(), BASE = 'https://celestrak.org/NORAD/elements/gp.php?';
const hex = b => [...new Uint8Array(b)].map(x => x.toString(16).padStart(2, '0')).join('');
async function sign(pass, msg) {
  const k = await crypto.subtle.importKey('raw', enc.encode('sat-finder-session|' + pass), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  return hex(await crypto.subtle.sign('HMAC', k, enc.encode(msg)));
}
const same = (a, b) => { if (a.length !== b.length) return false; let d = 0; for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i); return d === 0 };
async function signedIn(req, pass) {
  const m = /(?:^|;\s*)dsf=(\d+)\.([0-9a-f]{64})/.exec(req.headers.get('cookie') || '');
  return !!m && +m[1] > Date.now() && same(m[2], await sign(pass, m[1]));
}
const page = (msg, status) => new Response(`<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"><meta name="robots" content="noindex"><meta name="theme-color" content="#05568c"><link rel="manifest" href="/manifest.webmanifest"><link rel="apple-touch-icon" href="/icon-180.png"><meta name="apple-mobile-web-app-capable" content="yes"><title>Dish Sky Finder</title>
<style>body{margin:0;min-height:100vh;display:grid;place-items:center;font:17px/1.4 -apple-system,system-ui,sans-serif;background:#0b1419;color:#eef3f5}form{width:min(340px,88vw);background:#13232c;border-radius:16px;padding:28px 22px}h1{font-size:26px;margin:0 0 6px}p{margin:0 0 18px;color:#a9bcc6}label{display:block;font-weight:600;margin-bottom:6px}input{width:100%;box-sizing:border-box;font:inherit;padding:12px;border:1px solid #4a6573;border-radius:10px;background:#0b1419;color:#fff}button{margin-top:16px;width:100%;font:inherit;font-weight:700;padding:14px;border:0;border-radius:10px;background:#ff5a36;color:#111}.bad{color:#ff8a70;font-weight:600;margin:12px 0 0}</style></head>
<body><form method="post" action="/login"><h1>Dish Sky Finder</h1><p>Enter the password to open the app. This phone stays signed in for a year.</p><input type="text" name="u" value="dish" autocomplete="username" hidden><label for="p">Password</label><input id="p" name="p" type="password" autocomplete="current-password" required autofocus><button>Open</button>${msg ? `<p class="bad" role="alert">${msg}</p>` : ''}</form></body></html>`,
  { status, headers: { 'content-type': 'text/html;charset=utf-8', 'cache-control': 'no-store', 'x-robots-tag': 'noindex', 'x-frame-options': 'DENY' } });
async function celestrak(request, path, ctx) {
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
  const res = new Response(body, { headers: { 'Content-Type': sat ? 'text/plain' : 'application/json', 'Cache-Control': 'private, max-age=7200' } });
  ctx.waitUntil(caches.default.put(key, res.clone()));
  return res;
}
// Sign-in and sign-out only count when sent from this site's own page, so another site can't trigger them.
const ours = (req, url) => { const o = req.headers.get('origin'); return o ? o === url.origin : req.headers.get('sec-fetch-site') === 'same-origin' };
// Wrong-password counters kept by Cloudflare (a Durable Object). Per connection: 8 wrong in 15 minutes locks it for the
// rest of that window. Everyone together: 60 wrong in an hour pauses new sign-ins. Phones already signed in are unaffected.
export class Guard extends DurableObject {
  async wait(max, win) { const now = Date.now(), a = ((await this.ctx.storage.get('f')) || []).filter(t => now - t < win); return a.length >= max ? Math.ceil((a[0] + win - now) / 6e4) : 0 }
  async fail(win) { const now = Date.now(), a = ((await this.ctx.storage.get('f')) || []).filter(t => now - t < win); a.push(now); await this.ctx.storage.put('f', a.slice(-200)) }
  async clear() { await this.ctx.storage.delete('f') }
}
const LIM = { ip: [8, 15 * 6e4], all: [60, 60 * 6e4] };
const guards = (req, env) => env.GUARD ? { ip: env.GUARD.get(env.GUARD.idFromName('ip:' + (req.headers.get('cf-connecting-ip') || 'unknown'))), all: env.GUARD.get(env.GUARD.idFromName('all')) } : null;
export default {
  async fetch(req, env, ctx) {
    const url = new URL(req.url), pass = env.SAT_PASSWORD || '';
    if (OPEN.has(url.pathname)) return env.ASSETS.fetch(req);
    if (!pass) return new Response('The password has not been set up yet. Add a secret named SAT_PASSWORD to this Worker in Cloudflare.', { status: 503, headers: { 'content-type': 'text/plain;charset=utf-8', 'cache-control': 'no-store' } });
    if (url.pathname === '/login' && req.method === 'POST') {
      if (!ours(req, url)) return new Response('Sign in from the app\'s own page.', { status: 403, headers: { 'cache-control': 'no-store' } });
      const G = guards(req, env), wait = G ? Math.max(await G.ip.wait(...LIM.ip), await G.all.wait(...LIM.all)) : 0;
      if (wait) return page(`Too many wrong passwords. Try again in ${wait} minute${wait > 1 ? 's' : ''}.`, 429);
      const p = String((await req.formData().catch(() => null))?.get('p') || '');
      if (!same(await sign(pass, 'check|' + p), await sign(pass, 'check|' + pass))) { if (G) await Promise.all([G.ip.fail(LIM.ip[1]), G.all.fail(LIM.all[1])]); await new Promise(r => setTimeout(r, 1500)); return page('That password is not right.', 401) }
      if (G) await G.ip.clear();
      const exp = String(Date.now() + YEAR);
      return new Response(null, { status: 303, headers: { location: '/', 'cache-control': 'no-store', 'set-cookie': `dsf=${exp}.${await sign(pass, exp)}; Max-Age=${YEAR / 1000}; Path=/; Secure; HttpOnly; SameSite=Lax` } });
    }
    if (url.pathname === '/logout' && req.method === 'POST' && ours(req, url)) return new Response(null, { status: 303, headers: { location: '/', 'cache-control': 'no-store', 'set-cookie': 'dsf=; Max-Age=0; Path=/; Secure; HttpOnly; SameSite=Lax' } });
    if (!(await signedIn(req, pass))) return /html/.test(req.headers.get('accept') || '') || url.pathname === '/' ? page('', 401) : new Response('Sign in first.', { status: 401, headers: { 'cache-control': 'no-store' } });
    if (url.pathname.startsWith('/ct/')) return celestrak(req, url.pathname, ctx);
    const r = await env.ASSETS.fetch(req), h = new Headers(r.headers);
    h.set('cache-control', 'private, no-cache'); h.set('x-robots-tag', 'noindex');
    return new Response(r.body, { status: r.status, statusText: r.statusText, headers: h });
  }
};
