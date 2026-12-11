// Service worker do Chronos. Existe para o PWA ser instalável.
// Network-first: o CRM precisa de dados atualizados, então nada é servido do cache
// enquanto houver rede. Só intercepta GET do próprio site; chamadas ao Supabase e
// a CDNs passam direto pelo navegador.
const CACHE = 'chronos-v1';
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', e => e.waitUntil(clients.claim()));
self.addEventListener('fetch', e => {
  const req = e.request;
  if (req.method !== 'GET' || new URL(req.url).origin !== self.location.origin) return;
  e.respondWith(
    fetch(req)
      .then(res => {
        if (res.ok) { const copy = res.clone(); caches.open(CACHE).then(c => c.put(req, copy)); }
        return res;
      })
      .catch(() => caches.match(req).then(hit => hit || Response.error()))
  );
});
