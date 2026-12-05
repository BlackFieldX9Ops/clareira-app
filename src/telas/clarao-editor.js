// Editor de Momento: figurinhas arrastáveis (emoji, texto, lugar, menção, hora, enquete visual) e música do celular (recorte de 15 s).
import { api } from "../api/index.js";
import { $, $$, icon, esc, toast, fmtDur } from "../ui.js";
import { ondaDe } from "../midia.js";

const MARCA = "\u2060♫"; // cabe no limite de 200 caracteres da legenda; o visualizador esconde isso
export function lerMeta(legenda = "") {
  const s = String(legenda || "");
  const i = s.lastIndexOf(MARCA);
  if (i < 0) return { legenda: s, musica: "" };
  return { legenda: s.slice(0, i).replace(/\s+$/, ""), musica: s.slice(i + MARCA.length) };
}
export function gravarMeta(legenda = "", musica = "") {
  const nome = String(musica || "").replace(MARCA, "").slice(0, 40);
  if (!nome) return String(legenda || "").slice(0, 200);
  const suf = MARCA + nome;
  return String(legenda || "").slice(0, Math.max(0, 200 - suf.length)) + suf;
}

const EMOJIS = ["😀", "😂", "😍", "🥰", "😎", "🤩", "😭", "🔥", "✨", "❤️", "💙", "💜", "🎉", "🌟", "⭐", "👀", "🙌", "👏", "👍", "🙈", "🌸", "🌈", "☀️", "🌙", "🎶", "📷", "🇧🇷", "📍", "💬", "💡", "✅", "☕"];
const CORES = ["#FFFFFF", "#0F1626", "#1E6BFF", "#FF3B4E", "#F59E0B", "#22C55E", "#EC4899", "#A855F7"];
const ESTILOS = [["classico", "Clássico"], ["faixa", "Faixa"], ["contorno", "Contorno"], ["neon", "Neon"]];
const nid = () => "f" + Math.random().toString(36).slice(2, 8);
const novaFig = (parcial) => ({ id: nid(), x: 0.5, y: 0.4 + Math.random() * 0.18, esc: 1, rot: 0, ...parcial });

export function htmlEditor({ url, tipo, musica = null }) {
  const midia = tipo === "video"
    ? `<video src="${esc(url)}" playsinline muted loop autoplay></video>`
    : `<img src="${esc(url)}" alt="Prévia">`;
  return `<div class="previa cl-editar">
    <div class="cl-palco" id="clPalco">${midia}<div class="cl-figs" id="clFigs"></div>
      ${musica ? `<div class="cl-musica-chip" id="clMusicaChip">${icon("musica")}<span>${esc(musica.nome)}</span></div>` : ""}</div>
    <button type="button" class="tirar" data-a="tirar" aria-label="Remover">${icon("close")}</button>
    <div class="cl-ferramentas">
      <button type="button" class="cl-fer" data-a="clPainel" data-k="fig">${icon("smile")}<span>Figurinhas</span></button>
      <button type="button" class="cl-fer" data-a="clPainel" data-k="texto">${icon("edit")}<span>Texto</span></button>
      <button type="button" class="cl-fer" data-a="clPainel" data-k="musica">${icon("musica")}<span>Música</span></button>
    </div>
    <input type="file" id="clMusicaArq" accept="audio/*" hidden>
    <div class="cl-painel" id="clPainel" hidden></div>
  </div>`;
}

function figHTML(f, sel) {
  const st = `left:${(f.x * 100).toFixed(2)}%;top:${(f.y * 100).toFixed(2)}%;transform:translate(-50%,-50%) rotate(${f.rot}deg) scale(${f.esc})`;
  let inner = "";
  if (f.tipo === "emoji") inner = `<span class="cl-emoji">${esc(f.texto)}</span>`;
  else if (f.tipo === "texto") {
    const estilo = f.estilo || "classico", cor = f.cor || "#FFFFFF";
    const clara = /^#fff/i.test(cor);
    const fg = estilo === "faixa" ? (clara ? "#0F1626" : "#fff") : cor;
    const bg = estilo === "faixa" ? `background:${cor};` : "";
    inner = `<span class="cl-txt cl-txt-${esc(estilo)}" style="${bg}color:${esc(fg)}">${esc(f.texto)}</span>`;
  }
  else if (f.tipo === "lugar") inner = `<span class="cl-chip-fig">${icon("pin")}${esc(f.texto)}</span>`;
  else if (f.tipo === "mencao") inner = `<span class="cl-chip-fig cl-mencao">@${esc(f.texto)}</span>`;
  else if (f.tipo === "hora") inner = `<span class="cl-hora">${esc(f.texto)}</span>`;
  else if (f.tipo === "enquete") inner = `<span class="cl-enquete"><b>${esc(f.texto || "Enquete")}</b><i>${esc(f.a || "Opção 1")}</i><i>${esc(f.b || "Opção 2")}</i></span>`;
  return `<div class="cl-fig${sel === f.id ? " on" : ""}" data-id="${f.id}" style="${st}">${inner}${sel === f.id ? `<button type="button" class="cl-x" data-a="clTirarFig" aria-label="Tirar figurinha">${icon("close")}</button><i class="cl-pega" data-pega></i>` : ""}</div>`;
}

export function desenharFigs(st) {
  const box = $("#clFigs"); if (!box) return;
  box.innerHTML = (st.figuras || []).map((f) => figHTML(f, st.sel)).join("");
}

export function ligarEditor(st) {
  const palco = $("#clPalco"); if (!palco || palco.dataset.ligado) return;
  palco.dataset.ligado = "1";
  palco.addEventListener("pointerdown", (e) => {
    if (e.target.closest("[data-a=clTirarFig]")) return;
    const el = e.target.closest(".cl-fig");
    if (!el) { if (st.sel) { st.sel = null; desenharFigs(st); } return; }
    const f = (st.figuras || []).find((x) => x.id === el.dataset.id); if (!f) return;
    e.preventDefault();
    const pega = !!e.target.closest("[data-pega]");
    if (st.sel !== f.id) { st.sel = f.id; desenharFigs(st); }
    const r = palco.getBoundingClientRect();
    const ini = { x: e.clientX, y: e.clientY, fx: f.x, fy: f.y, esc: f.esc, rot: f.rot };
    const mover = (ev) => {
      const dx = ev.clientX - ini.x, dy = ev.clientY - ini.y;
      if (pega) { f.esc = Math.max(0.4, Math.min(3, ini.esc + dy / 130)); f.rot = ini.rot + dx * 0.65; }
      else { f.x = Math.max(0.05, Math.min(0.95, ini.fx + dx / r.width)); f.y = Math.max(0.05, Math.min(0.95, ini.fy + dy / r.height)); }
      const n = palco.querySelector(`.cl-fig[data-id="${f.id}"]`);
      if (n) n.style.cssText = `left:${(f.x * 100).toFixed(2)}%;top:${(f.y * 100).toFixed(2)}%;transform:translate(-50%,-50%) rotate(${f.rot}deg) scale(${f.esc})`;
    };
    const fim = () => { window.removeEventListener("pointermove", mover); window.removeEventListener("pointerup", fim); };
    window.addEventListener("pointermove", mover); window.addEventListener("pointerup", fim);
  });
}

const htmlAba = (k) => {
  if (k === "emoji") return `<div class="cl-emojis">${EMOJIS.map((e) => `<button type="button" data-a="clAdd" data-tipo="emoji" data-t="${e}">${e}</button>`).join("")}</div>`;
  if (k === "lugar") return `<div class="cl-form-mini"><input class="entrada" id="clLugar" placeholder="Onde você está?" maxlength="32"><button type="button" class="btn sm" data-a="clAddLugar">Colocar</button></div>`;
  if (k === "mencao") return `<div class="cl-mencoes" id="clMencoes"><p class="dica">Carregando quem você segue…</p></div>`;
  if (k === "hora") {
    const agora = new Date();
    const h = agora.toLocaleTimeString("pt-BR", { hour: "2-digit", minute: "2-digit" });
    const d = agora.toLocaleDateString("pt-BR", { weekday: "short", day: "numeric", month: "short" });
    return `<div class="cl-hora-ops"><button type="button" class="cl-hora-prev" data-a="clAdd" data-tipo="hora" data-t="${esc(h)}">${esc(h)}</button><button type="button" class="cl-hora-prev cl-hora-data" data-a="clAdd" data-tipo="hora" data-t="${esc(d)}">${esc(d)}</button></div>`;
  }
  if (k === "enquete") return `<div class="cl-form-mini"><input class="entrada" id="clEnqT" placeholder="Pergunta da enquete" maxlength="32">
    <input class="entrada" id="clEnqA" placeholder="Opção 1" maxlength="24"><input class="entrada" id="clEnqB" placeholder="Opção 2" maxlength="24">
    <p class="dica">Só visual por enquanto: as pessoas veem, mas ainda não votam.</p>
    <button type="button" class="btn sm" data-a="clAddEnquete">Colocar enquete</button></div>`;
  return "";
};

function htmlOnda(m) {
  const dur = Math.max(0.1, m.dur || 15), jan = Math.min(15, dur), left = ((m.inicio || 0) / dur) * 100, w = (jan / dur) * 100;
  return `<div class="cl-onda" id="clOnda"><div class="cl-onda-barras">${(m.picos || Array(48).fill(0.4)).map((v) => `<i style="height:${Math.round(v * 100)}%"></i>`).join("")}</div>
    <div class="cl-janela" id="clJanela" style="left:${left}%;width:${w}%"></div></div>
    <div class="cl-onda-t"><span id="clMusIni">${fmtDur(m.inicio || 0)}</span><span>${jan < 15 ? fmtDur(jan) : "15 s"}</span><span id="clMusFim">${fmtDur((m.inicio || 0) + jan)}</span></div>`;
}

function htmlMusica(st) {
  if (!st.musica) return `<div class="cl-form-mini"><p class="dica">Sem catálogo de músicas: escolha um áudio que está no seu celular e recorte até 15 segundos.</p>
    <button type="button" class="btn sm" data-a="clEscolherMusica">${icon("musica")}Escolher áudio do celular</button></div>`;
  return `<div class="cl-form-mini"><b class="cl-mus-nome">${icon("musica")}${esc(st.musica.nome)}</b>${htmlOnda(st.musica)}
    <div class="cl-mus-acoes"><button type="button" class="btn sm suave" data-a="clOuvirMusica">${icon("play")}Ouvir trecho</button>
    <button type="button" class="btn sm suave" data-a="clEscolherMusica">Trocar</button>
    <button type="button" class="btn sm suave" data-a="clTirarMusica">Tirar</button></div></div>`;
}

function htmlPainel(k, st) {
  if (k === "fig") return `<div class="cl-abas">${[["emoji", "Emoji"], ["lugar", "Lugar"], ["mencao", "Menção"], ["hora", "Hora"], ["enquete", "Enquete"]].map(([id, l], i) => `<button type="button" class="chip${i ? "" : " on"}" data-a="clAba" data-k="${id}">${l}</button>`).join("")}</div><div id="clPainelBody">${htmlAba("emoji")}</div>`;
  if (k === "texto") return `<div class="cl-form-mini"><input class="entrada" id="clTxt" maxlength="40" placeholder="Escreva uma frase">
    <div class="cl-estilos">${ESTILOS.map(([id, l], i) => `<button type="button" class="chip${i ? "" : " on"}" data-a="clEstilo" data-k="${id}">${l}</button>`).join("")}</div>
    <div class="cl-cores">${CORES.map((c, i) => `<button type="button" class="cl-cor${i ? "" : " on"}" data-a="clCor" data-c="${c}" style="background:${c}" aria-label="Cor"></button>`).join("")}</div>
    <button type="button" class="btn sm" data-a="clAddTexto">Colocar no Momento</button></div>`;
  if (k === "musica") return htmlMusica(st);
  return "";
}

export function ligarOnda(st) {
  const onda = $("#clOnda"), jan = $("#clJanela"), m = st.musica; if (!onda || !jan || !m) return;
  const dur = Math.max(0.1, m.dur || 15), larg = Math.min(15, dur);
  jan.addEventListener("pointerdown", (e) => {
    e.preventDefault(); const r = onda.getBoundingClientRect(), iniX = e.clientX, ini = m.inicio || 0;
    const mover = (ev) => {
      m.inicio = Math.max(0, Math.min(dur - larg, ini + ((ev.clientX - iniX) / r.width) * dur));
      jan.style.left = `${(m.inicio / dur) * 100}%`;
      const a = $("#clMusIni"), b = $("#clMusFim"); if (a) a.textContent = fmtDur(m.inicio); if (b) b.textContent = fmtDur(m.inicio + larg);
    };
    const fim = () => { window.removeEventListener("pointermove", mover); window.removeEventListener("pointerup", fim); };
    window.addEventListener("pointermove", mover); window.addEventListener("pointerup", fim);
  });
}

async function preencherMencoes() {
  const box = $("#clMencoes"); if (!box) return;
  try {
    const eu = api.eu(); const ps = (await api.conexoes(eu.id, "seguindo")).slice(0, 40);
    box.innerHTML = ps.length
      ? ps.map((p) => `<button type="button" class="linha" data-a="clAdd" data-tipo="mencao" data-t="${esc(p.usuario)}"><span class="meio"><b>${esc(p.nome)}</b><small>@${esc(p.usuario)}</small></span></button>`).join("")
      : `<p class="dica">Você só pode marcar quem você segue.</p>`;
  } catch { box.innerHTML = `<p class="dica">Não deu para carregar as pessoas.</p>`; }
}

function abrirPainel(st, k) {
  const p = $("#clPainel"); if (!p) return;
  if (p.dataset.k === k && !p.hidden) { p.hidden = true; p.dataset.k = ""; return; }
  st.painel = k; p.dataset.k = k; p.hidden = false; p.innerHTML = htmlPainel(k, st);
  if (k === "musica") ligarOnda(st);
}

export function acoesEditor(st, { redesenhar }) {
  const add = (parcial) => { st.figuras.push(novaFig(parcial)); st.sel = st.figuras.at(-1).id; desenharFigs(st); toast("Arraste para posicionar, use a alça para girar e redimensionar"); };
  return {
    clPainel: (el) => abrirPainel(st, el.dataset.k),
    clAba: (el) => {
      $$("#clPainel .cl-abas .chip").forEach((c) => c.classList.toggle("on", c === el));
      const body = $("#clPainelBody"); if (body) body.innerHTML = htmlAba(el.dataset.k);
      if (el.dataset.k === "mencao") preencherMencoes();
    },
    clAdd: (el) => add({ tipo: el.dataset.tipo, texto: el.dataset.t }),
    clAddLugar: () => { const t = $("#clLugar")?.value.trim(); if (!t) return toast("Escreva o nome do lugar"); add({ tipo: "lugar", texto: t }); },
    clAddEnquete: () => {
      const texto = $("#clEnqT")?.value.trim() || "Enquete", a = $("#clEnqA")?.value.trim() || "Opção 1", b = $("#clEnqB")?.value.trim() || "Opção 2";
      add({ tipo: "enquete", texto, a, b });
    },
    clEstilo: (el) => { $$("#clPainel .cl-estilos .chip").forEach((c) => c.classList.toggle("on", c === el)); st._estilo = el.dataset.k; },
    clCor: (el) => { $$("#clPainel .cl-cor").forEach((c) => c.classList.toggle("on", c === el)); st._cor = el.dataset.c; },
    clAddTexto: () => { const t = $("#clTxt")?.value.trim(); if (!t) return toast("Escreva uma frase"); add({ tipo: "texto", texto: t, estilo: st._estilo || "classico", cor: st._cor || "#FFFFFF" }); },
    clTirarFig: (el) => { const id = el.closest(".cl-fig")?.dataset.id; st.figuras = (st.figuras || []).filter((f) => f.id !== id); st.sel = null; desenharFigs(st); },
    clEscolherMusica: () => $("#clMusicaArq")?.click(),
    clTirarMusica: () => { if (st.musica?.url) URL.revokeObjectURL(st.musica.url); st.musica = null; redesenhar(); },
    clOuvirMusica: () => {
      const m = st.musica; if (!m) return;
      if (st._aud) { st._aud.pause(); st._aud = null; return; }
      const a = new Audio(m.url); a.currentTime = m.inicio || 0; st._aud = a;
      const jan = Math.min(15, (m.dur || 15) - (m.inicio || 0));
      a.addEventListener("timeupdate", () => { if (a.currentTime >= (m.inicio || 0) + jan) { a.pause(); st._aud = null; } });
      a.play().catch((e) => toast(e.message));
    },
  };
}

export async function escolherMusica(st, file, redesenhar) {
  if (!file) return;
  try {
    if (!file.type.startsWith("audio/")) throw new Error("Escolha um arquivo de áudio.");
    const url = URL.createObjectURL(file);
    const onda = await ondaDe(url, 48);
    const dur = onda?.dur || 0;
    if (dur && dur < 1) throw new Error("Esse áudio é curto demais.");
    if (st.musica?.url) URL.revokeObjectURL(st.musica.url);
    st.musica = { blob: file, url, nome: file.name.replace(/\.[^.]+$/, "").slice(0, 40) || "Áudio", inicio: 0, dur: dur || 15, picos: onda?.picos || Array(48).fill(0.4) };
    redesenhar();
    requestAnimationFrame(() => { abrirPainel(st, "musica"); });
    toast(st.musica.dur > 15 ? "Arraste a janela para escolher 15 segundos" : "Áudio adicionado");
  } catch (e) { toast(e.message); }
}

// ---------- renderizar figurinhas + música no arquivo final (720p, 1,5 Mbps) ----------
const LARG = 720, ALT = 1280, BITS = 1_500_000;
const tipoRec = () => ["video/webm;codecs=vp9,opus", "video/webm;codecs=vp8,opus", "video/webm", "video/mp4"].find((t) => globalThis.MediaRecorder?.isTypeSupported?.(t)) || "";

function cobrir(ctx, src, W, H) {
  const sw = src.videoWidth || src.naturalWidth || src.width || W, sh = src.videoHeight || src.naturalHeight || src.height || H;
  const s = Math.max(W / sw, H / sh), w = sw * s, h = sh * s;
  ctx.drawImage(src, (W - w) / 2, (H - h) / 2, w, h);
}
function round(ctx, x, y, w, h, r) {
  r = Math.min(r, w / 2, h / 2); ctx.beginPath(); ctx.moveTo(x + r, y);
  ctx.arcTo(x + w, y, x + w, y + h, r); ctx.arcTo(x + w, y + h, x, y + h, r); ctx.arcTo(x, y + h, x, y, r); ctx.arcTo(x, y, x + w, y, r); ctx.closePath();
}

function desenharFiguras(ctx, figuras, W, H) {
  ctx.save(); ctx.textAlign = "center"; ctx.textBaseline = "middle";
  const fonte = (peso, px) => `${peso} ${px}px "Plus Jakarta Sans", system-ui, sans-serif`;
  for (const f of figuras || []) {
    const x = f.x * W, y = f.y * H;
    ctx.save(); ctx.translate(x, y); ctx.rotate((f.rot || 0) * Math.PI / 180); ctx.scale(f.esc || 1, f.esc || 1);
    if (f.tipo === "emoji") { ctx.font = fonte(800, Math.round(H * 0.09)); ctx.fillText(f.texto, 0, 0); }
    else if (f.tipo === "texto") {
      const size = Math.round(H * 0.055), cor = f.cor || "#fff"; ctx.font = fonte(800, size);
      const tw = ctx.measureText(f.texto).width, estilo = f.estilo || "classico";
      if (estilo === "faixa") {
        ctx.fillStyle = cor; round(ctx, -tw / 2 - 14, -size * 0.72, tw + 28, size * 1.4, 8); ctx.fill();
        ctx.fillStyle = /^#fff(fff)?$/i.test(cor) || cor === "#FFFFFF" ? "#0F1626" : "#fff"; ctx.fillText(f.texto, 0, 0);
      } else if (estilo === "contorno") { ctx.lineWidth = size * 0.16; ctx.strokeStyle = "#0F1626"; ctx.strokeText(f.texto, 0, 0); ctx.fillStyle = cor; ctx.fillText(f.texto, 0, 0); }
      else if (estilo === "neon") { ctx.shadowColor = cor; ctx.shadowBlur = 20; ctx.fillStyle = cor; ctx.fillText(f.texto, 0, 0); }
      else { ctx.lineWidth = size * 0.14; ctx.strokeStyle = "rgba(0,0,0,.45)"; ctx.strokeText(f.texto, 0, 0); ctx.fillStyle = cor; ctx.fillText(f.texto, 0, 0); }
    } else if (f.tipo === "lugar" || f.tipo === "mencao") {
      const txt = f.tipo === "mencao" ? "@" + f.texto : (f.tipo === "lugar" ? "📍 " + f.texto : f.texto);
      const size = Math.round(H * 0.036); ctx.font = fonte(700, size);
      const tw = ctx.measureText(txt).width, w = tw + 36, h = size * 1.85;
      ctx.fillStyle = "rgba(15,22,38,.78)"; round(ctx, -w / 2, -h / 2, w, h, h / 2); ctx.fill(); ctx.fillStyle = "#fff"; ctx.fillText(txt, 0, 0);
    } else if (f.tipo === "hora") {
      const size = Math.round(H * 0.07); ctx.font = fonte(800, size);
      ctx.lineWidth = size * 0.08; ctx.strokeStyle = "rgba(0,0,0,.4)"; ctx.strokeText(f.texto, 0, 0); ctx.fillStyle = "#fff"; ctx.fillText(f.texto, 0, 0);
    } else if (f.tipo === "enquete") {
      const w = H * 0.52, h = H * 0.2;
      ctx.fillStyle = "rgba(15,22,38,.82)"; round(ctx, -w / 2, -h / 2, w, h, 20); ctx.fill();
      ctx.fillStyle = "#fff"; ctx.font = fonte(800, Math.round(H * 0.026)); ctx.fillText(f.texto || "Enquete", 0, -h * 0.28);
      const pill = (label, yy) => { ctx.fillStyle = "rgba(255,255,255,.16)"; round(ctx, -w * 0.4, yy - 16, w * 0.8, 32, 16); ctx.fill(); ctx.fillStyle = "#fff"; ctx.font = fonte(700, Math.round(H * 0.022)); ctx.fillText(label, 0, yy); };
      pill(f.a || "Opção 1", h * 0.02); pill(f.b || "Opção 2", h * 0.3);
    }
    ctx.restore();
  }
  ctx.restore();
}

const carregarImg = (url) => { const img = new Image(); img.crossOrigin = "anonymous"; img.src = url; return img.decode().then(() => img); };
const carregarVid = (url) => new Promise((ok, falha) => {
  const v = document.createElement("video"); v.src = url; v.playsInline = true; v.muted = true; v.preload = "auto"; v.crossOrigin = "anonymous";
  v.onloadedmetadata = () => ok(v); v.onerror = () => falha(new Error("Não consegui abrir o vídeo."));
});

export async function renderizarClarao({ blob, tipo, url, figuras = [], musica = null, aoProgresso } = {}) {
  const temFig = (figuras || []).length > 0, temMus = !!musica;
  if (!temFig && !temMus) return { blob, tipo };
  if (!temMus && tipo === "foto") {
    const img = await carregarImg(url); const cv = document.createElement("canvas"); cv.width = LARG; cv.height = ALT;
    const ctx = cv.getContext("2d"); ctx.fillStyle = "#000"; ctx.fillRect(0, 0, LARG, ALT); cobrir(ctx, img, LARG, ALT); desenharFiguras(ctx, figuras, LARG, ALT);
    const out = await new Promise((r) => cv.toBlob((b) => r(b), "image/webp", 0.9));
    return { blob: out || blob, tipo: "foto" };
  }
  const isVid = tipo === "video";
  const src = isVid ? await carregarVid(url) : await carregarImg(url);
  const cv = document.createElement("canvas"); cv.width = LARG; cv.height = ALT;
  const ctx = cv.getContext("2d", { alpha: false });
  const ac = new (globalThis.AudioContext || globalThis.webkitAudioContext)();
  const dest = ac.createMediaStreamDestination();
  if (isVid) {
    try { const g = ac.createGain(); g.gain.value = temMus ? 0.3 : 1; src.muted = false; ac.createMediaElementSource(src).connect(g).connect(dest); } catch { /* sem áudio do vídeo */ }
  }
  let musicSrc = null, durMus = 0;
  if (temMus) {
    try {
      const ab = await (musica.blob ? musica.blob.arrayBuffer() : (await fetch(musica.url)).arrayBuffer());
      const buf = await ac.decodeAudioData(ab);
      durMus = Math.min(15, Math.max(0.5, (musica.dur || buf.duration) - (musica.inicio || 0)));
      musicSrc = ac.createBufferSource(); musicSrc.buffer = buf; musicSrc.connect(dest);
    } catch { throw new Error("Não deu para ler esse áudio. Tente outro arquivo."); }
  }
  const durVid = isVid ? Math.min(60, isFinite(src.duration) && src.duration > 0 ? src.duration : 8) : 0;
  const dur = isVid ? durVid : (durMus || 5);
  const tracks = [...cv.captureStream(30).getVideoTracks()];
  if (temMus || isVid) tracks.push(...dest.stream.getAudioTracks());
  const mime = tipoRec();
  const rec = new MediaRecorder(new MediaStream(tracks), { mimeType: mime || undefined, videoBitsPerSecond: BITS, audioBitsPerSecond: 96000 });
  const partes = []; rec.ondataavailable = (e) => e.data.size && partes.push(e.data);
  await ac.resume().catch(() => {});
  if (musicSrc) musicSrc.start(0, musica.inicio || 0, durMus);
  rec.start(200);
  const t0 = performance.now();
  if (isVid) { src.currentTime = 0; await src.play().catch(() => {}); }
  await new Promise((ok) => {
    const tick = () => {
      ctx.fillStyle = "#000"; ctx.fillRect(0, 0, LARG, ALT); cobrir(ctx, src, LARG, ALT); desenharFiguras(ctx, figuras, LARG, ALT);
      const t = isVid ? src.currentTime : (performance.now() - t0) / 1000;
      aoProgresso?.(Math.min(1, t / dur));
      if (t >= dur - 0.05 || (isVid && src.ended)) ok(); else requestAnimationFrame(tick);
    };
    tick();
  });
  if (isVid) src.pause();
  try { musicSrc?.stop(); } catch { /* */ }
  await new Promise((r) => { rec.onstop = r; rec.stop(); });
  ac.close().catch(() => {});
  const out = new Blob(partes, { type: (mime || "video/webm").split(";")[0] });
  if (!out.size) throw new Error("Não deu para montar o Momento. Tente de novo.");
  return { blob: out, tipo: "video" };
}
