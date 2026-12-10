// The site is behind a password, so the page itself is checked with the server first: a 401 means sign in.
// With no signal, or after 4 seconds, the saved copy opens instead. Other files load from the saved copy.
const C='dsf22',OPEN=['manifest.webmanifest','icon-180.png','icon-512.png'];
self.addEventListener('install',e=>e.waitUntil(caches.open(C).then(c=>Promise.all([c.addAll(OPEN),c.add('./').catch(()=>{})])).then(()=>self.skipWaiting())));
self.addEventListener('activate',e=>e.waitUntil(caches.keys().then(k=>Promise.all(k.filter(n=>/^dsf\d+$/.test(n)&&n!==C).map(n=>caches.delete(n)))).then(()=>self.clients.claim())));
const page=async req=>{const c=await caches.open(C),hit=await c.match('./');try{const r=await Promise.race([fetch(req),new Promise((_,no)=>setTimeout(no,hit?4000:30000))]);if(r.status===401){await c.delete('./');return r}if(r.ok&&!r.redirected)await c.put('./',r.clone());return r}catch(err){if(hit)return hit;throw err}};
self.addEventListener('fetch',e=>{const u=new URL(e.request.url);if(e.request.method!=='GET')return;
if(e.request.mode==='navigate'&&u.origin===location.origin){if(!/\/(login|logout)$/.test(u.pathname))e.respondWith(page(e.request));return}
if(u.pathname.includes('/ct/')||u.pathname.includes('/data/')||!(u.origin===location.origin||/fonts\.(googleapis|gstatic)\.com$/.test(u.hostname)))return;
e.respondWith(caches.open(C).then(async c=>{const hit=await c.match(e.request);const net=fetch(e.request).then(r=>{if(r.ok||r.type==='opaque')c.put(e.request,r.clone());return r});if(hit){e.waitUntil(net.catch(()=>{}));return hit}return net}))});