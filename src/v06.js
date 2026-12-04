// v0.6: cor do tema, vibração, toque duplo para curtir, conteúdo sensível, vídeos (autoplay/sem som/economia),
// tempo de uso com lembrete de pausa e QR code do perfil.
import "./v06.css";
import { $, $$, icon, esc, toast } from "./ui.js";
import { pref, autoplayLigado } from "./prefs.js";

// ---------- cor do tema (botões, links e destaques no app todo) ----------
export const CORES = [
  ["azul", "Azul Padrão", "#1E6BFF", "#4D95FF", "#0F4FE0", "#7DB0FF", "#E7EFFF", "#1A2A4D"],
  ["violeta", "Violeta", "#7C3AED", "#A78BFA", "#6D28D9", "#C4B5FD", "#F1EAFE", "#2A1F4D"],
  ["esmeralda", "Esmeralda", "#059669", "#34D399", "#047857", "#6EE7B7", "#E3F7EF", "#163A33"],
  ["rosa", "Rosa", "#E11D74", "#F472B6", "#BE185D", "#F9A8D4", "#FDE8F1", "#45182F"],
  ["laranja", "Laranja", "#EA580C", "#FB923C", "#C2410C", "#FDBA74", "#FEEEE2", "#45261A"],
  ["grafite", "Grafite", "#475569", "#94A3B8", "#334155", "#CBD5E1", "#EAEEF3", "#262E3B"],
];
export function aplicarCor(k = pref("cor")) {
  const c = CORES.find((x) => x[0] === k) || CORES[0]; let st = document.getElementById("cor-tema");
  if (!st) { st = document.createElement("style"); st.id = "cor-tema"; document.head.appendChild(st); }
  const rgb = [1, 3, 5].map((i) => parseInt(c[2].slice(i, i + 2), 16)).join(",");
  const claro = `--azul:${c[2]};--azul-2:${c[3]};--azul-3:${c[4]};--azul-claro:${c[5]};--azul-fundo:${c[6]};--glow:0 8px 22px rgba(${rgb},.42);`;
  st.textContent = c[0] === "azul" ? "" : `:root{${claro}}html[data-tema="escuro"]{--azul-fundo:${c[7]}}@media (prefers-color-scheme: dark){html:not([data-tema="claro"]){--azul-fundo:${c[7]}}}`;
}
aplicarCor();

// ---------- vibração (Capacitor Haptics no app instalado; navigator.vibrate no navegador) ----------
let haptics = null;
export async function vibrar(forte = false, mesmoDesligado = false) {
  if (!pref("vibrar") && !mesmoDesligado) return false;
  try {
    if (globalThis.Capacitor?.isNativePlatform?.()) { haptics ||= await import("@capacitor/haptics"); await haptics.Haptics.impact({ style: forte ? haptics.ImpactStyle.Medium : haptics.ImpactStyle.Light }); return true; }
  } catch { /* sem plugin */ }
  return !!navigator.vibrate?.(forte ? 40 : 15);
}
// curtir, reagir, foto (disparo da câmera) e troca de aba
document.addEventListener("click", (e) => {
  const t = e.target.closest?.('[data-a="curtir"], [data-a="lpCurtir"], [data-a="curtirCom"], [data-reacao], [data-a="camGravar"], #barra .aba, .abas-pf a');
  if (t) vibrar(t.matches('[data-a="camGravar"]'));
}, true);

// ---------- toque duplo para curtir (foto, vídeo ou Lampejo) com coração animado ----------
let ultimo = { el: null, t: 0 };
export function coracao(box) { const h = document.createElement("span"); h.className = "coracao-voa"; h.innerHTML = icon("heart"); box.appendChild(h); setTimeout(() => h.remove(), 850); }
document.addEventListener("pointerup", (e) => {
  if (!pref("toqueDuplo")) return;
  const box = e.target.closest?.(".post-m, .lp-item[data-lp]"); if (!box || e.target.closest("button, a, .sensivel-veu, .car-pontos")) return;
  const agora = Date.now();
  if (ultimo.el === box && agora - ultimo.t < 320) {
    ultimo = { el: null, t: 0 }; e.preventDefault();
    const bt = box.matches(".lp-item") ? $('[data-a="lpCurtir"]', box) : box.closest(".post")?.querySelector('[data-a="curtir"]');
    coracao(box.matches(".lp-item") ? box : box); if (bt && !bt.classList.contains("on")) bt.click(); else vibrar();
    box._duplo = agora; // o vídeo não pausa com o segundo toque
  } else ultimo = { el: box, t: agora };
});

// ---------- conteúdo sensível ----------
// Mostrar: normal · Desfocar (padrão): desfocado com aviso, toque para ver · Ocultar: o servidor nem manda
export const modoSensivel = () => pref("sensivel") || "desfocar";
export function sensivelHTML(inner, { meu = false, sensivel = false } = {}) {
  if (!sensivel || meu || modoSensivel() === "mostrar") return inner;
  return `<div class="sensivel-box">${inner}<div class="sensivel-veu" data-a="verSensivel">${icon("eye")}<b>Conteúdo sensível</b><small>Pode ser forte para algumas pessoas.</small><span class="btn sm">Toque para ver</span></div></div>`;
}

// ---------- vídeos no Início: tocam sozinhos (sem som) quando aparecem, se Reprodução deixar ----------
let obsVid = null;
function ligarVideos() {
  if (!("IntersectionObserver" in window)) return;
  obsVid ||= new IntersectionObserver((es) => es.forEach((e) => {
    const v = e.target; if (!autoplayLigado()) return;
    if (e.isIntersecting && e.intersectionRatio > 0.6 && !v.closest(".sensivel-box:not(.aberto)")) { if (v.dataset.auto !== "1") { v.muted = pref("semSom"); v.dataset.auto = "1"; } v.play().catch(() => {}); }
    else if (v.dataset.auto === "1") v.pause();
  }), { threshold: [0, 0.6] });
  for (const v of $$(".post-m video:not([data-obs])")) { v.dataset.obs = "1"; if (pref("economia")) v.preload = "none"; obsVid.observe(v); }
}
let _filaV = null;
if (typeof MutationObserver !== "undefined") new MutationObserver(() => { _filaV ||= setTimeout(() => { _filaV = null; ligarVideos(); }, 60); }).observe(document.documentElement, { childList: true, subtree: true });

// ---------- seu tempo na Clareira (só neste aparelho) e lembrete de pausa ----------
const CH_TEMPO = "clareira-tempo";
const diaDe = (d = new Date()) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
export function tempoPorDia() { try { return JSON.parse(localStorage.getItem(CH_TEMPO) || "{}"); } catch { return {}; } }
let seguidos = 0, ultimoTick = Date.now(), escondidoEm = 0, avisado = false;
function tick() {
  const agora = Date.now(), dt = Math.min(60, (agora - ultimoTick) / 1000); ultimoTick = agora;
  if (document.visibilityState !== "visible" || !document.body.classList.contains("logado")) return;
  const t = tempoPorDia(); const k = diaDe(); t[k] = Math.round((t[k] || 0) + dt);
  const lim = diaDe(new Date(Date.now() - 20 * 864e5)); for (const d of Object.keys(t)) if (d < lim) delete t[d];
  localStorage.setItem(CH_TEMPO, JSON.stringify(t));
  seguidos += dt; const p = +pref("pausa") || 0;
  if (p && !avisado && seguidos >= p * 60) { avisado = true; avisoPausa(p); }
}
setInterval(tick, 15000);
document.addEventListener("visibilitychange", () => {
  if (document.visibilityState === "hidden") { tick(); escondidoEm = Date.now(); }
  else { ultimoTick = Date.now(); if (escondidoEm && Date.now() - escondidoEm > 5 * 60000) { seguidos = 0; avisado = false; } }
});
export function avisoPausa(min) {
  $(".pausa-aviso")?.remove();
  const d = document.createElement("div"); d.className = "pausa-aviso"; d.setAttribute("role", "status");
  d.innerHTML = `<b>Que tal uma pausa? 🌿</b><p>Você está na Clareira há ${min} minutos seguidos. Levante, beba uma água e olhe para longe um pouquinho.</p><div class="acoes"><button class="btn sm suave" data-x="mais">Mais tarde</button><button class="btn sm" data-x="ok">Fazer uma pausa</button></div>`;
  d.addEventListener("click", (e) => { const b = e.target.closest("[data-x]"); if (!b) return; d.remove(); if (b.dataset.x === "mais") { seguidos = Math.max(0, seguidos - 10 * 60); avisado = false; } else { seguidos = 0; avisado = false; } });
  document.body.appendChild(d); vibrar(true);
}
export const zerarSessaoUso = () => { seguidos = 0; avisado = false; };

// ---------- QR code do perfil ----------
export async function qrSVG(texto) {
  const { default: qrcode } = await import("qrcode-generator");
  const q = qrcode(0, "M"); q.addData(texto); q.make();
  return q.createSvgTag({ cellSize: 6, margin: 0, scalable: true });
}
export const linkPerfil = (usuario) => `https://blackfieldx9ops.github.io/clareira-app/#/perfil/${encodeURIComponent(usuario)}`;
// lê o @usuário de um link de perfil da Clareira (ou de um texto "@usuario")
export function usuarioDoQR(txt) {
  const m = String(txt || "").match(/#\/perfil\/([a-z0-9_.]{3,30})/i) || String(txt || "").match(/^@?([a-z0-9_.]{3,30})$/i);
  return m ? m[1].toLowerCase() : null;
}

export const acoes = {
  verSensivel: (el) => { const b = el.closest(".sensivel-box"); b?.classList.add("aberto"); b?.querySelector("video")?.setAttribute("controls", ""); },
};
export { esc, toast };
