// Password gate for the hunt finder. The password is a Cloudflare secret named HUNT_PASSWORD; it is never in this repository.
// A correct password sets a signed cookie for a year. Changing the password signs every phone out.
const OPEN = new Set(['/manifest.webmanifest', '/icon-180.png', '/icon-512.png']);
const YEAR = 365 * 864e5, enc = new TextEncoder();
const hex = b => [...new Uint8Array(b)].map(x => x.toString(16).padStart(2, '0')).join('');
async function sign(pass, msg) {
  const k = await crypto.subtle.importKey('raw', enc.encode('hunt-finder-session|' + pass), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  return hex(await crypto.subtle.sign('HMAC', k, enc.encode(msg)));
}
const same = (a, b) => { if (a.length !== b.length) return false; let d = 0; for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i); return d === 0 };
async function signedIn(req, pass) {
  const m = /(?:^|;\s*)hf=(\d+)\.([0-9a-f]{64})/.exec(req.headers.get('cookie') || '');
  return !!m && +m[1] > Date.now() && same(m[2], await sign(pass, m[1]));
}
const page = (msg, status) => new Response(`<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"><meta name="robots" content="noindex"><meta name="theme-color" content="#1f4d2b"><link rel="manifest" href="/manifest.webmanifest"><link rel="apple-touch-icon" href="/icon-180.png"><title>Ontario Hunt Finder</title>
<style>body{margin:0;min-height:100vh;display:grid;place-items:center;font:17px/1.4 -apple-system,system-ui,sans-serif;background:#f4f1ea;color:#1d2b20}form{width:min(340px,88vw);background:#fff;border-radius:16px;padding:28px 22px;box-shadow:0 4px 24px #0002}h1{font-size:24px;margin:0 0 4px}p{margin:0 0 18px;color:#5b6b5e}label{display:block;font-weight:600;margin-bottom:6px}input{box-sizing:border-box;width:100%;font:inherit;padding:12px;border:1px solid #c9c4b8;border-radius:10px}button{margin-top:16px;width:100%;font:inherit;font-weight:700;padding:13px;border:0;border-radius:10px;background:#1f4d2b;color:#fff}.e{color:#b3261e;font-weight:600;margin:12px 0 0}</style></head>
<body><form method="post" action="/login"><h1>Ontario Hunt Finder</h1><p>Enter the password to open the app. This phone stays signed in for a year.</p><input type="text" name="u" value="hunt" autocomplete="username" hidden><label for="p">Password</label><input type="hidden" name="h" id="h"><input id="p" name="p" type="password" autocomplete="current-password" required autofocus>${msg ? `<p class="e" role="alert">${msg}</p>` : ''}<button>Open</button></form><script>document.getElementById('h').value=location.hash</script></body></html>`,
  { status, headers: { 'content-type': 'text/html;charset=utf-8', 'cache-control': 'no-store', 'x-robots-tag': 'noindex', 'x-frame-options': 'DENY' } });
export default {
  async fetch(req, env) {
    const url = new URL(req.url), pass = env.HUNT_PASSWORD || '';
    if (OPEN.has(url.pathname)) return env.ASSETS.fetch(req);
    if (!pass) return new Response('The password has not been set up yet. Add a secret named HUNT_PASSWORD to this Worker in Cloudflare.', { status: 503, headers: { 'content-type': 'text/plain;charset=utf-8', 'cache-control': 'no-store' } });
    if (url.pathname === '/login' && req.method === 'POST') {
      const fd = await req.formData().catch(() => null), p = String(fd?.get('p') || ''), h = String(fd?.get('h') || '');
      if (!same(await sign(pass, 'check|' + p), await sign(pass, 'check|' + pass))) { await new Promise(r => setTimeout(r, 1500)); return page('That password is not right.', 401) }
      const exp = String(Date.now() + YEAR);
      return new Response(null, { status: 303, headers: { location: '/' + (/^#s=[A-Za-z0-9_-]{4,8000}$/.test(h) ? h : ''), 'cache-control': 'no-store', 'set-cookie': `hf=${exp}.${await sign(pass, exp)}; Max-Age=${YEAR / 1000}; Path=/; Secure; HttpOnly; SameSite=Lax` } });
    }
    if (url.pathname === '/logout') return new Response(null, { status: 303, headers: { location: '/', 'cache-control': 'no-store', 'set-cookie': 'hf=; Max-Age=0; Path=/; Secure; HttpOnly; SameSite=Lax' } });
    if (!(await signedIn(req, pass))) return /html/.test(req.headers.get('accept') || '') || url.pathname === '/' ? page('', 401) : new Response('Sign in first.', { status: 401, headers: { 'cache-control': 'no-store' } });
    const r = await env.ASSETS.fetch(req), h = new Headers(r.headers);
    h.set('cache-control', 'private, no-cache'); h.set('x-robots-tag', 'noindex');
    return new Response(r.body, { status: r.status, statusText: r.statusText, headers: h });
  }
};
