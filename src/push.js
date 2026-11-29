// Notificações no celular (push): Web Push no navegador/PWA (VAPID) e FCM no app Android (Capacitor).
// Precisa de configuração (ver README › Push). Sem ela, o botão explica o que falta e nada quebra.
import { api } from "./api/index.js";

const nativo = () => !!globalThis.Capacitor?.isNativePlatform?.();
const VAPID = import.meta.env.VITE_VAPID_PUBLIC || "";
// no Android só liga o FCM quando o google-services.json foi colocado no projeto (senão o app fecharia ao registrar)
const FCM_OK = import.meta.env.VITE_FCM === "1";
const b64 = (s) => { const p = "=".repeat((4 - (s.length % 4)) % 4); const r = atob((s + p).replace(/-/g, "+").replace(/_/g, "/")); return Uint8Array.from(r, (c) => c.charCodeAt(0)); };

export async function estadoPush() {
  if (api.modo === "demo") return { ok: false, motivo: "No modo demonstração não há servidor para mandar notificações." };
  if (nativo()) {
    if (!FCM_OK) return { ok: false, motivo: "Falta configurar o Firebase (FCM) no app Android." };
    const { PushNotifications } = await import("@capacitor/push-notifications");
    const p = await PushNotifications.checkPermissions(); return { ok: true, ativo: p.receive === "granted" && localStorage.getItem("clareira-push") === "1", bloqueado: p.receive === "denied" };
  }
  if (!("serviceWorker" in navigator) || !("PushManager" in window)) return { ok: false, motivo: "Este navegador não recebe notificações. No iPhone, instale a Clareira na tela de início primeiro." };
  if (!VAPID) return { ok: false, motivo: "Falta configurar a chave VAPID do servidor." };
  const reg = await navigator.serviceWorker.getRegistration(); const sub = await reg?.pushManager.getSubscription();
  return { ok: true, ativo: !!sub, bloqueado: Notification.permission === "denied" };
}

export async function ativarPush() {
  if (nativo()) {
    const { PushNotifications } = await import("@capacitor/push-notifications");
    let p = await PushNotifications.checkPermissions(); if (p.receive !== "granted") p = await PushNotifications.requestPermissions();
    if (p.receive !== "granted") throw new Error("Permissão negada. Libere as notificações da Clareira nos ajustes do Android.");
    await PushNotifications.removeAllListeners();
    const token = await new Promise((ok, erro) => {
      PushNotifications.addListener("registration", (t) => ok(t.value)); PushNotifications.addListener("registrationError", (e) => erro(new Error(e.error || "Falha ao registrar")));
      PushNotifications.register();
    });
    PushNotifications.addListener("pushNotificationActionPerformed", (a) => { const link = a.notification?.data?.link; if (link) location.hash = link; });
    await api.inscreverPush({ tipo: "fcm", endpoint: token }); localStorage.setItem("clareira-push", "1"); localStorage.setItem("clareira-push-ep", token); return;
  }
  const perm = await Notification.requestPermission(); if (perm !== "granted") throw new Error("Permissão negada. Libere as notificações nas configurações do navegador.");
  const reg = await navigator.serviceWorker.ready;
  const sub = (await reg.pushManager.getSubscription()) || (await reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: b64(VAPID) }));
  const j = sub.toJSON(); await api.inscreverPush({ tipo: "web", endpoint: j.endpoint, p256dh: j.keys.p256dh, auth: j.keys.auth });
  localStorage.setItem("clareira-push", "1"); localStorage.setItem("clareira-push-ep", j.endpoint);
}

export async function desativarPush() {
  const ep = localStorage.getItem("clareira-push-ep"); if (ep) await api.desinscreverPush(ep).catch(() => {});
  if (nativo()) { const { PushNotifications } = await import("@capacitor/push-notifications"); await PushNotifications.unregister().catch(() => {}); }
  else { const reg = await navigator.serviceWorker.getRegistration(); await (await reg?.pushManager.getSubscription())?.unsubscribe(); }
  localStorage.removeItem("clareira-push"); localStorage.removeItem("clareira-push-ep");
}
