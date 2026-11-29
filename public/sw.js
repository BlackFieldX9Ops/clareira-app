// Service worker da Clareira: guarda a "casca" do app para abrir rápido e funcionar sem internet.
// Dados (posts, mensagens) sempre vêm da rede; nunca guardamos respostas do Supabase.
const CACHE = "clareira-v4";
self.addEventListener("install", (e) => { e.waitUntil(caches.open(CACHE).then((c) => c.addAll(["./", "./index.html", "./manifest.webmanifest"])).then(() => self.skipWaiting())); });
self.addEventListener("activate", (e) => { e.waitUntil(caches.keys().then((ks) => Promise.all(ks.filter((k) => k !== CACHE).map((k) => caches.delete(k)))).then(() => self.clients.claim())); });
self.addEventListener("fetch", (e) => {
  const u = new URL(e.request.url);
  if (e.request.method !== "GET" || u.origin !== location.origin) return;           // Supabase e outros: direto na rede
  if (e.request.mode === "navigate") { e.respondWith(fetch(e.request).then((r) => { caches.open(CACHE).then((c) => c.put("./index.html", r.clone())); return r; }).catch(() => caches.match("./index.html"))); return; }
  e.respondWith(caches.match(e.request).then((hit) => hit || fetch(e.request).then((r) => { if (r.ok && (u.pathname.includes("/assets/") || u.pathname.includes("/icones/") || u.pathname.includes("/demo/"))) { const cp = r.clone(); caches.open(CACHE).then((c) => c.put(e.request, cp)); } return r; })));
});

// ---------- notificações push (Web Push) ----------
self.addEventListener("push", (e) => {
  let d = {}; try { d = e.data ? e.data.json() : {}; } catch { d = { corpo: e.data?.text() }; }
  e.waitUntil(self.registration.showNotification(d.titulo || "Clareira", { body: d.corpo || "", icon: "./icones/icone-192.png", badge: "./icones/icone-192.png", tag: d.tag, data: { link: d.link || "#/notificacoes" } }));
});
self.addEventListener("notificationclick", (e) => {
  e.notification.close(); const alvo = new URL("./" + (e.notification.data?.link || ""), self.registration.scope).href;
  e.waitUntil(self.clients.matchAll({ type: "window", includeUncontrolled: true }).then((cs) => { const c = cs.find((x) => x.url.startsWith(self.registration.scope)); if (c) { c.navigate(alvo); return c.focus(); } return self.clients.openWindow(alvo); }));
});
