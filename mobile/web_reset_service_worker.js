// Replaces Flutter's offline service worker on the website (the web deploy copies
// this over build/web/flutter_service_worker.js).
//
// Browsers that visited before December 2026 kept a saved copy of the app and kept
// showing it after new deploys. This worker takes over at once, deletes that copy,
// unregisters itself and reloads the page, so those browsers get the latest version
// without anyone clearing data by hand. It only reloads when an old copy existed, so
// new visitors never see a reload.
self.addEventListener('install', () => self.skipWaiting());

self.addEventListener('activate', (event) => {
  event.waitUntil(
    (async () => {
      const keys = await caches.keys();
      await Promise.all(keys.map((key) => caches.delete(key)));
      await self.registration.unregister();
      if (keys.length > 0) {
        const windows = await self.clients.matchAll({ type: 'window' });
        windows.forEach((client) => client.navigate(client.url));
      }
    })(),
  );
});
