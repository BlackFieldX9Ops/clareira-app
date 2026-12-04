// Peças de interface compartilhadas: ícones, avatar, mídia, tempo, toast, folha de opções.
export const $ = (s, r = document) => r.querySelector(s);
export const $$ = (s, r = document) => [...r.querySelectorAll(s)];
export const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

const IC = {
  qr: '<rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><path d="M14 14h3v3h-3zM20.5 14v.01M14 20.5h.01M17.5 20.5h3v-3"/>',
  home: '<path d="M3 11l9-8 9 8v9a1 1 0 0 1-1 1h-5v-6H9v6H4a1 1 0 0 1-1-1z"/>',
  compass: '<circle cx="12" cy="12" r="9"/><path d="M15.8 8.2l-2.3 5.3-5.3 2.3 2.3-5.3z"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  chat: '<path d="M4 5h16v11H9l-5 4z"/>',
  user: '<circle cx="12" cy="8" r="4"/><path d="M4 21c0-4.4 3.6-7 8-7s8 2.6 8 7"/>',
  search: '<circle cx="11" cy="11" r="7"/><path d="M20 20l-4-4"/>',
  bell: '<path d="M6 16v-5a6 6 0 0 1 12 0v5l2 2H4z"/><path d="M10 21h4"/>',
  heart: '<path d="M12 20s-7.5-4.6-7.5-10.3A4.2 4.2 0 0 1 12 7.4a4.2 4.2 0 0 1 7.5 2.3C19.5 15.4 12 20 12 20z"/>',
  comment: '<path d="M4 5h16v11H9l-5 4z"/>',
  send: '<path d="M4 12l16-8-6 16-3-7z"/>',
  back: '<path d="M15 5l-7 7 7 7"/>',
  close: '<path d="M6 6l12 12M18 6L6 18"/>',
  more: '<circle cx="5" cy="12" r="1.2"/><circle cx="12" cy="12" r="1.2"/><circle cx="19" cy="12" r="1.2"/>',
  image: '<rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="9" cy="10" r="2"/><path d="M3 18l5-5 4 4 3-3 6 5"/>',
  video: '<rect x="3" y="5" width="13" height="14" rx="3"/><path d="M16 10l5-3v10l-5-3z"/>',
  mic: '<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5 11a7 7 0 0 0 14 0M12 18v3"/>',
  play: '<path d="M7 5v14l12-7z"/>',
  raio: '<path d="M13 2L4 14h7l-1 8 9-12h-7z"/>',
  lampejo: '<rect x="5" y="2.5" width="14" height="19" rx="3.5"/><path d="M10.5 9v6l4.5-3z"/>',
  salvar: '<path d="M6 3h12v18l-6-4.5L6 21z"/>',
  enviar2: '<path d="M21 3L3 10.5l7 2.5 2.5 7z"/><path d="M10 13l4-4"/>',
  virar: '<path d="M4 9a8 8 0 0 1 14-3l2 2M20 15a8 8 0 0 1-14 3l-2-2"/><path d="M20 3v5h-5M4 21v-5h5"/>',
  flash: '<path d="M13 2L5 13h6l-1 9 8-12h-6z"/>',
  flashoff: '<path d="M13 2l-3 4M5 13h6l-1 9 4-6M16 10h2l-2 3"/><path d="M3 3l18 18"/>',
  timer: '<circle cx="12" cy="13" r="8"/><path d="M12 9v4l2.5 2M9 2h6"/>',
  velocidade: '<path d="M4 18a8 8 0 1 1 16 0"/><path d="M12 18l4-6"/>',
  efeito: '<path d="M12 3l1.8 4.6L18.5 9l-4.7 1.4L12 15l-1.8-4.6L5.5 9l4.7-1.4z"/><path d="M19 15l.8 2 2 .8-2 .8-.8 2-.8-2-2-.8 2-.8z"/>',
  musica: '<path d="M9 18V5l11-2v13"/><circle cx="6" cy="18" r="3"/><circle cx="17" cy="16" r="3"/>',
  galeria: '<rect x="3" y="3" width="18" height="18" rx="3"/><circle cx="9" cy="9" r="2"/><path d="M21 16l-5-5-9 9"/>',
  duracao: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5h4"/>',
  som: '<path d="M4 9v6h4l5 4V5L8 9z"/><path d="M16 9a4 4 0 0 1 0 6M19 6a8 8 0 0 1 0 12"/>',
  mudo: '<path d="M4 9v6h4l5 4V5L8 9z"/><path d="M17 9l5 6M22 9l-5 6"/>',
  pause: '<path d="M8 5v14M16 5v14"/>',
  stop: '<rect x="6" y="6" width="12" height="12" rx="2"/>',
  users: '<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20c0-3.5 3-6 6.5-6s6.5 2.5 6.5 6"/><circle cx="17" cy="9" r="2.5"/><path d="M17 14c2.5 0 4.5 1.8 4.5 5"/>',
  star: '<path d="M12 3.5l2.6 5.3 5.9.9-4.3 4.1 1 5.8L12 16.9l-5.2 2.7 1-5.8-4.3-4.1 5.9-.9z"/>',
  link: '<path d="M10 14a4 4 0 0 0 5.6 0l3-3a4 4 0 0 0-5.6-5.6l-1 1M14 10a4 4 0 0 0-5.6 0l-3 3a4 4 0 0 0 5.6 5.6l1-1"/>',
  lock: '<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>',
  globe: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18"/>',
  settings: '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/>',
  edit: '<path d="M4 20l4-1 11-11-3-3L5 16z"/>',
  logout: '<path d="M10 4H5v16h5M15 8l4 4-4 4M19 12H9"/>',
  trash: '<path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13"/>',
  check: '<path d="M5 12.5l4.5 4.5L19 7"/>',
  camera: '<path d="M4 8h3l2-3h6l2 3h3v11H4z"/><circle cx="12" cy="13" r="3.5"/>',
  moon: '<path d="M20 14.5A8 8 0 0 1 9.5 4 8 8 0 1 0 20 14.5z"/>',
  userplus: '<circle cx="9" cy="8" r="4"/><path d="M2 21c0-4 3-7 7-7s7 3 7 7M19 8v6M16 11h6"/>',
  shield: '<path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z"/>',
  flag: '<path d="M5 21V4M5 4h11l-2 4 2 4H5"/>',
  ban: '<circle cx="12" cy="12" r="9"/><path d="M5.6 5.6l12.8 12.8"/>',
  mute: '<path d="M4 9h4l5-4v14l-5-4H4zM17 9l4 6M21 9l-4 6"/>',
  eye: '<path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>',
  crown: '<path d="M4 18h16l1-11-5 4-4-6-4 6-5-4z"/>',
  menu: '<path d="M4 7h16M4 12h16M4 17h16"/>',
  chevdown: '<path d="m6 9 6 6 6-6"/>',
  chevright: '<path d="m9 6 6 6-6 6"/>',
  grade: '<rect x="4" y="4" width="16" height="16" rx="2"/><path d="M4 9.5h16M4 14.5h16M9.5 4v16M14.5 4v16"/>',
  repost: '<path d="M17 2l3 3-3 3"/><path d="M4 11V9a4 4 0 0 1 4-4h12"/><path d="M7 22l-3-3 3-3"/><path d="M20 13v2a4 4 0 0 1-4 4H4"/>',
  marcado: '<rect x="3.5" y="3.5" width="17" height="17" rx="3"/><circle cx="12" cy="10" r="3"/><path d="M6.5 20a6 6 0 0 1 11 0"/>',
  whats: '<path d="M4 20l1.3-4A8 8 0 1 1 8 18.7z"/><path d="M9 9.5c0 3 2.5 5.5 5.5 5.5l1-1.5-2-1-1 .8a3.5 3.5 0 0 1-1.8-1.8l.8-1-1-2z"/>',
  grafico: '<path d="M4 20V10M10 20V4M16 20v-7M22 20H2"/>',
  calendario: '<rect x="3.5" y="5" width="17" height="15.5" rx="2.5"/><path d="M3.5 10h17M8 3v4M16 3v4"/>',
  pin: '<path d="M12 21s-6.5-6-6.5-11A6.5 6.5 0 0 1 18.5 10C18.5 15 12 21 12 21z"/><circle cx="12" cy="10" r="2.4"/>',
  info: '<circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8h.01"/>',
  doc: '<path d="M7 3h7l5 5v13H7z"/><path d="M14 3v5h5M10 13h6M10 17h6"/>',
  google: '<path d="M21 12.2c0-.7-.1-1.3-.2-1.9H12v3.6h5a4.3 4.3 0 0 1-1.9 2.8v2.3h3A9 9 0 0 0 21 12.2z" fill="#4285F4" stroke="none"/><path d="M12 21c2.5 0 4.6-.8 6.1-2.2l-3-2.3c-.8.6-1.9.9-3.1.9a5.4 5.4 0 0 1-5-3.7H3.9v2.4A9 9 0 0 0 12 21z" fill="#34A853" stroke="none"/><path d="M7 13.7a5.4 5.4 0 0 1 0-3.4V7.9H3.9a9 9 0 0 0 0 8.2z" fill="#FBBC05" stroke="none"/><path d="M12 6.6c1.4 0 2.6.5 3.5 1.4l2.7-2.7A9 9 0 0 0 3.9 7.9L7 10.3a5.4 5.4 0 0 1 5-3.7z" fill="#EA4335" stroke="none"/>',
  bubble: '<path d="M5 5h14a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2h-7l-4 3v-3H5a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2z"/>',
  smile: '<circle cx="12" cy="12" r="9"/><path d="M8 14c1.2 1.6 2.6 2.4 4 2.4s2.8-.8 4-2.4M9 9.5h.01M15 9.5h.01"/>',
  caixa: '<path d="M3 8l9-4 9 4-9 4z"/><path d="M3 8v8l9 4 9-4V8M12 12v8"/>',
  paleta: '<path d="M12 3a9 9 0 1 0 0 18h.5a2.5 2.5 0 0 0 2.2-3.7 2 2 0 0 1 .3-2.5 2.5 2.5 0 0 0-1-4.3H12"/><circle cx="7.5" cy="10" r=".9" fill="currentColor"/><circle cx="10" cy="7" r=".9" fill="currentColor"/><circle cx="14" cy="7" r=".9" fill="currentColor"/><circle cx="16.5" cy="10" r=".9" fill="currentColor"/>',
};
export const icon = (n, cls = "") => `<svg class="${cls}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${IC[n] || ""}</svg>`;

let _lg = 0;
export const folha = (cls = "folha") => { const g = "lg" + (++_lg); return `<svg class="${cls}" viewBox="0 0 48 48" aria-hidden="true"><defs><linearGradient id="${g}" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#6FB6FF"/><stop offset=".55" stop-color="#1E6BFF"/><stop offset="1" stop-color="#0A3BCB"/></linearGradient></defs><path d="M41 5C22 5 7 15 7 30c0 5 2 9.5 5.5 12.5C15 32 22 24 32 18.5 23 25 17.5 32 15 44c2.5.8 5 1 7.5 1C36 45 43 33 41 5z" fill="url(#${g})"/><path d="M15 44c2.5-12 8-19 17-25.5" fill="none" stroke="#fff" stroke-opacity=".55" stroke-width="1.6" stroke-linecap="round"/></svg>`; };
export const marca = () => `<a class="marca" href="#/inicio">${folha()}<span><b>Clareira</b><small>Conecte • Compartilhe • Explore</small></span></a>`;

export const iniciais = (n) => String(n || "?").trim().split(/\s+/).slice(0, 2).map((x) => x[0]).join("").toUpperCase();
export const av = (p, s = 40, cls = "") => p?.avatar_url
  ? `<span class="av ${cls}" style="--s:${s}px"><img src="${esc(p.avatar_url)}" alt="" loading="lazy"></span>`
  : `<span class="av ${cls}" style="--s:${s}px">${esc(iniciais(p?.nome))}</span>`;

export function tempo(iso) {
  const m = Math.max(0, Math.floor((Date.now() - new Date(iso).getTime()) / 60000));
  if (m < 1) return "agora";
  if (m < 60) return `há ${m} min`;
  if (m < 1440) return `há ${Math.floor(m / 60)} h`;
  if (m < 10080) return `há ${Math.floor(m / 1440)} d`;
  return new Date(iso).toLocaleDateString("pt-BR", { day: "numeric", month: "short" });
}
export const hora = (iso) => new Date(iso).toLocaleTimeString("pt-BR", { hour: "2-digit", minute: "2-digit" });
export function diaRotulo(iso) {
  const d = new Date(iso), h = new Date(); const ontem = new Date(); ontem.setDate(h.getDate() - 1);
  if (d.toDateString() === h.toDateString()) return "Hoje";
  if (d.toDateString() === ontem.toDateString()) return "Ontem";
  return d.toLocaleDateString("pt-BR", { day: "numeric", month: "long" });
}
export const linkify = (t) => esc(t).replace(/(https?:\/\/[^\s<]+)/g, '<a href="$1" target="_blank" rel="noopener noreferrer" style="color:inherit;text-decoration:underline">$1</a>');

// player de áudio próprio (bonito nos dois temas)
export const audioHTML = (url, dur, { vel = false, picos = null } = {}) => {
  const barras = picos ? picos.map((v) => Math.round(v * 100)) : Array.from({ length: 28 }, (_, i) => 30 + Math.round(60 * Math.abs(Math.sin(i * 1.7 + (url?.length || 3)))));
  return `<div class="audio ${vel ? "com-vel" : ""}" data-audio="${esc(url)}" ${picos ? "" : 'data-onda="1"'}><button class="tocar" data-a="tocarAudio" aria-label="Tocar áudio">${icon("play")}</button>
    <div class="onda" data-a="pularAudio">${barras.map((h) => `<i style="height:${h}%"></i>`).join("")}</div><span class="t">${dur ? fmtDur(dur) : "0:00"}</span>${vel ? `<button class="vel" data-a="velAudio" aria-label="Velocidade">1×</button>` : ""}</div>`;
};
export const fmtDur = (s) => { s = Math.max(0, Math.round(s || 0)); return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`; };
export const midiaHTML = (tipo, url, alt = "") => {
  if (!url) return "";
  if (tipo === "foto") return `<img src="${esc(url)}" alt="${esc(alt)}" loading="lazy">`;
  if (tipo === "video") return `<video src="${esc(url)}" controls playsinline preload="metadata"></video>`;
  if (tipo === "audio") return audioHTML(url);
  return "";
};

export function toast(msg) {
  $$(".toast").forEach((t) => t.remove());
  const t = document.createElement("div"); t.className = "toast"; t.setAttribute("role", "status"); t.textContent = msg;
  document.body.appendChild(t); setTimeout(() => t.remove(), 2600);
}
export function folhaOpcoes(titulo, itens) {
  fecharFolha();
  const v = document.createElement("div"); v.className = "veu"; v.id = "veu";
  v.innerHTML = `<div class="folha-opcoes" role="dialog" aria-label="${esc(titulo)}"><div class="pega"></div>${titulo ? `<h3>${esc(titulo)}</h3>` : ""}
    ${itens.map((o, i) => `<button class="opc" data-i="${i}"><span class="ic">${icon(o.ic)}</span><span><b>${esc(o.t)}</b>${o.d ? `<small>${esc(o.d)}</small>` : ""}</span></button>`).join("")}</div>`;
  v.addEventListener("click", (e) => { if (e.target === v) fecharFolha(); const b = e.target.closest(".opc"); if (b) { fecharFolha(); Promise.resolve().then(() => itens[+b.dataset.i].f()).catch((err) => { console.error(err); toast(err.message || "Algo deu errado"); }); } });
  document.body.appendChild(v);
}
export const fecharFolha = () => $("#veu")?.remove();
export const vazio = (ic, t, d, extra = "") => `<div class="vazio">${icon(ic)}<b>${esc(t)}</b><p>${esc(d)}</p>${extra}</div>`;
export const carregando = () => `<div class="carregando-tela"><div class="giro" aria-label="Carregando"></div></div>`;
export const topo = (titulo, { voltar, acoes = "" } = {}) => `<header class="topo">${voltar ? `<a class="ibtn liso" href="${voltar}" data-voltar aria-label="Voltar">${icon("back")}</a>` : ""}<h1>${esc(titulo)}</h1>${acoes}</header>`;
