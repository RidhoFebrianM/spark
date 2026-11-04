// SPARK service worker: shows Web Push notifications and opens the right page when one is tapped.
// No fetch handler: the app always loads from the network.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()));

self.addEventListener('push', (e) => {
  let d = {};
  try {
    d = e.data ? e.data.json() : {};
  } catch (_) {
    d = { body: e.data ? e.data.text() : '' };
  }
  e.waitUntil(
    self.registration.showNotification(d.title || 'SPARK', {
      body: d.body || '',
      icon: 'icons/Icon-192.png',
      tag: d.tag,
      renotify: Boolean(d.tag),
      data: { url: d.url || '/#/notifikasi' },
    }),
  );
});

self.addEventListener('notificationclick', (e) => {
  e.notification.close();
  const url = new URL((e.notification.data && e.notification.data.url) || '/', self.location.origin).href;
  e.waitUntil(
    (async () => {
      const windows = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
      for (const w of windows) {
        if (new URL(w.url).origin !== self.location.origin) continue;
        await w.focus();
        return 'navigate' in w ? w.navigate(url) : undefined;
      }
      return self.clients.openWindow(url);
    })(),
  );
});
