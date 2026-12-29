/* DV Nation Community · Module 11 browser push service worker.
   Push tabhi aayega jab member opt-in kare, provider on ho aur
   approved template se worker khabar bheje. */
self.addEventListener("install", function () {
  self.skipWaiting();
});

self.addEventListener("activate", function (event) {
  event.waitUntil(self.clients.claim());
});

self.addEventListener("push", function (event) {
  var data = {};
  try {
    data = event.data ? event.data.json() : {};
  } catch (e) {
    data = { body: event.data ? event.data.text() : "" };
  }
  var title = data.title || "DV Nation update";
  var options = {
    body: data.body || "Nayi khabar DV Nation par dekho.",
    icon: "icon.webp",
    badge: "icon.webp",
    tag: data.tag || data.event_key || "dv-nation-notification",
    data: { url: data.link || data.url || "../#notifications" }
  };
  event.waitUntil(self.registration.showNotification(title, options));
});

self.addEventListener("notificationclick", function (event) {
  event.notification.close();
  var target = (event.notification.data && event.notification.data.url) ||
    "../#notifications";
  event.waitUntil(
    self.clients.matchAll({ type: "window", includeUncontrolled: true })
      .then(function (clients) {
        for (var i = 0; i < clients.length; i++) {
          if ("focus" in clients[i]) {
            clients[i].navigate(target);
            return clients[i].focus();
          }
        }
        return self.clients.openWindow(target);
      })
  );
});
