// Damit die iPhone-Version auch ohne Internet startet. Gilt nur für diesen Ordner.
const CACHE = "aufraeumer-iphone-1";
const DATEIEN = ["./", "./index.html", "./manifest.json", "./i-192.png", "../a-512.png", "../a-touch.png", "../a-fav.png"];
self.addEventListener("install", e => e.waitUntil(caches.open(CACHE).then(c => c.addAll(DATEIEN)).then(() => self.skipWaiting())));
self.addEventListener("activate", e => e.waitUntil(caches.keys().then(k => Promise.all(k.filter(x => x !== CACHE).map(x => caches.delete(x)))).then(() => self.clients.claim())));
self.addEventListener("fetch", e => {
  if (e.request.method !== "GET") return;
  // Erst aus dem Netz (immer aktuell), ohne Netz aus dem Speicher
  e.respondWith(fetch(e.request).then(r => { const k = r.clone(); caches.open(CACHE).then(c => c.put(e.request, k)); return r; })
    .catch(() => caches.match(e.request)));
});
