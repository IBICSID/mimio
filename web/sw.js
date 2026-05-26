const CACHE = 'mimio-v1';
const ASSETS = ['/', '/index.html', '/styles.css', '/state.js', '/auth.js', '/intro.js', '/sheet.js', '/practice.js', '/ui.js', '/onboarding.js', '/manifest.json', '/icon-192.png', '/icon-512.png'];

self.addEventListener('install', e => {
  e.waitUntil(caches.open(CACHE).then(c => c.addAll(ASSETS)));
});

self.addEventListener('fetch', e => {
  e.respondWith(
    caches.match(e.request).then(r => r || fetch(e.request))
  );
});
