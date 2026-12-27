// Cache only public, static fallback assets. Never store user content or API traffic.
const scope = new URL(self.registration.scope);
const cachePrefix = 'wg-plan-static:' + scope.pathname + ':';
const cacheName = cachePrefix + 'v1';
const publicPaths = ['offline.html','manifest.webmanifest','icons/icon-192.png','icons/icon-512.png','icons/maskable-512.png','icons/apple-touch-icon.png'];
const publicUrls = publicPaths.map(path => new URL(path, scope).href);
const offlineUrl = publicUrls[0];
self.addEventListener('install', event => {
  event.waitUntil(caches.open(cacheName).then(cache =>
    cache.addAll(publicUrls.map(url => new Request(url, {cache:'reload'})))));
});
self.addEventListener('activate', event => {
  event.waitUntil((async () => {
    for (const name of await caches.keys()) {
      if (name.startsWith(cachePrefix) && name !== cacheName) await caches.delete(name);
    }
    await self.clients.claim();
  })());
});
self.addEventListener('fetch', event => {
  const request = event.request;
  if (request.method !== 'GET') return;
  const url = new URL(request.url);
  if (url.origin !== scope.origin) return;
  if (request.mode === 'navigate' &&
      (url.pathname === scope.pathname || url.pathname === new URL('index.html', scope).pathname) &&
      !url.search && !url.hash) {
    event.respondWith(fetch(request, {cache:'no-store'}).catch(async () =>
      (await (await caches.open(cacheName)).match(offlineUrl)) || Response.error()));
  } else if (publicUrls.includes(url.href)) {
    event.respondWith((async () =>
      (await (await caches.open(cacheName)).match(request)) || fetch(request))());
  }
});
