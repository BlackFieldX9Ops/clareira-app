// Lampejos: vídeos curtos em tela cheia (rolar para cima/baixo) + câmera para gravar.
import { api } from "../api/index.js";
import { selo } from "../v05.js";
import { $, $$, icon, av, esc, toast, folhaOpcoes } from "../ui.js";
import { trocar, voltar } from "../main.js";
import { denunciar } from "./seguranca.js";
import { pref as prefV6, autoplayLigado } from "../prefs.js";
import { modoSensivel, vibrar } from "../v06.js";

const MAX_SEG = 60, LARG = 720, ALT = 1280, BITS = 1_500_000; // limite pensado para o plano grátis (1 GB)
const conta = (n) => (n >= 1e6 ? (n / 1e6).toFixed(1).replace(".0", "") + " mi" : n >= 1e4 ? Math.round(n / 1e3) + " mil" : n >= 1e3 ? (n / 1e3).toFixed(1).replace(".0", "") + " mil" : String(n || 0));
let somLigado = null, abaLp = "todos"; // som: começa conforme “Reprodução e dados” (sem som por padrão)
addEventListener("clareira-pref", () => { somLigado = null; });

// ======================= FEED =======================
export async function telaLampejos(_p, q = {}) {
  const eu = api.eu(); let lista = await api.lampejos();
  if (somLigado === null) somLigado = !prefV6("semSom");
  const auto = autoplayLigado();
  if (abaLp === "seguindo") lista = lista.filter((l) => l.sigo || l.autor.id === eu.id);
  const item = (l) => { const sens = l.sensivel && l.autor.id !== eu.id && modoSensivel() !== "mostrar", compart = l.autor.id === eu.id || l.pode_compartilhar !== false;
    return `<section class="lp-item ${sens ? "lp-sens" : ""}" data-lp="${l.id}" data-autor="${l.autor.id}">
      <video src="${esc(l.midia_url)}" playsinline loop preload="${prefV6("economia") ? "none" : "metadata"}" ${somLigado ? "" : "muted"}></video>
      <div class="lp-pausa">${icon("play")}</div>
      ${sens ? `<div class="sensivel-veu" data-a="lpVerSens">${icon("eye")}<b>Conteúdo sensível</b><small>Pode ser forte para algumas pessoas.</small><span class="btn sm">Toque para ver</span></div>` : ""}
      <div class="lp-col">
        <button data-a="lpCurtir" data-id="${l.id}" class="${l.curti ? "on" : ""}" aria-label="Curtir">${icon("heart")}<span>${l.curtidas == null ? "Curtir" : conta(l.curtidas)}</span></button>
        <a href="#/post/${l.id}" aria-label="Comentários">${icon("comment")}<span>${conta(l.comentarios)}</span></a>
        ${compart ? `<button data-a="lpCompartilhar" data-id="${l.id}" aria-label="Compartilhar">${icon("enviar2")}<span>Enviar</span></button>` : ""}
        <button data-a="lpSalvar" data-id="${l.id}" class="${l.salvei ? "on" : ""}" aria-label="Salvar">${icon("salvar")}<span>${l.salvei ? "Salvo" : "Salvar"}</span></button>
        <button data-a="lpMais" data-id="${l.id}" data-meu="${l.autor.id === eu.id ? 1 : ""}" aria-label="Mais opções">${icon("more")}</button>
      </div>
      <div class="lp-info">
        <div class="lp-quem"><a href="#/perfil/${esc(l.autor.usuario || l.autor.id)}">${av(l.autor, 32)}<b>${esc(l.autor.usuario || l.autor.nome)}${selo(l.autor)}</b></a>
          ${l.autor.id !== eu.id && !l.sigo ? `<button class="lp-seguir" data-a="lpSeguir" data-id="${l.autor.id}">Seguir</button>` : ""}</div>
        ${l.legenda ? `<p class="lp-leg" data-a="lpLeg">${esc(l.legenda)}</p>` : ""}
        <small>${icon("eye")}${conta(l.vistas)} ${l.vistas === 1 ? "visualização" : "visualizações"}${l.oculto ? " · oculto pela moderação" : ""}</small>
      </div>
      <div class="lp-barra"><i></i></div>
    </section>`; };
  const html = `<div class="lp" id="lp">
    <header class="lp-topo"><a class="ibtn liso" href="#/inicio" data-voltar aria-label="Voltar">${icon("back")}</a>
      <h1>Lampejos</h1>
      <div class="lp-abas">${[["todos", "Para você"], ["seguindo", "Seguindo"]].map(([k, t]) => `<button data-a="lpAba" data-k="${k}" class="${abaLp === k ? "on" : ""}">${t}</button>`).join("")}</div>
      <span class="cresce"></span>
      <button class="ibtn liso" data-a="lpSom" aria-label="${somLigado ? "Tirar o som" : "Ligar o som"}">${icon(somLigado ? "som" : "mudo")}</button>
      <a class="ibtn liso" href="#/gravar" aria-label="Gravar um Lampejo">${icon("camera")}</a></header>
    ${lista.length ? lista.map(item).join("") : `<section class="lp-item lp-vazio">${icon("lampejo")}<b>${abaLp === "seguindo" ? "Quem você segue ainda não postou Lampejos" : "Nenhum Lampejo ainda"}</b><p>Grave um vídeo curto de até 60 segundos e mostre o seu dia.</p><a class="btn" href="#/gravar">${icon("camera")}Gravar o primeiro</a></section>`}
  </div>`;
  let obs = null, vistoT = null; const vistos = new Set(); let carregando = false, fim = lista.length < 10;
  const ligar = (sec) => {
    obs.observe(sec); const v = $("video", sec), barra = $(".lp-barra i", sec);
    v.addEventListener("timeupdate", () => { if (v.duration) barra.style.width = (100 * v.currentTime / v.duration) + "%"; });
    // toque: pausa/continua · segurar: liga/desliga o som · toque duplo: curtir (em v06.js)
    let segurar = null, segurou = false, tq = null;
    v.addEventListener("pointerdown", () => { segurou = false; clearTimeout(segurar); segurar = setTimeout(() => { segurou = true; alternarSom(); vibrar(); }, 480); });
    for (const ev of ["pointerup", "pointercancel", "pointerleave"]) v.addEventListener(ev, () => clearTimeout(segurar));
    v.addEventListener("click", () => { if (segurou) { segurou = false; return; } clearTimeout(tq);
      tq = setTimeout(() => { if (Date.now() - (sec._duplo || 0) < 450) return; if (v.paused) { v.play().catch(() => {}); sec.classList.remove("pausado"); } else { v.pause(); sec.classList.add("pausado"); } }, 300); });
  };
  const alternarSom = () => { somLigado = !somLigado; $$("#lp video").forEach((v) => (v.muted = !somLigado)); const b = $('[data-a="lpSom"]'); if (b) { b.innerHTML = icon(somLigado ? "som" : "mudo"); b.setAttribute("aria-label", somLigado ? "Tirar o som" : "Ligar o som"); } toast(somLigado ? "Som ligado" : "Sem som"); };
  return { semBarra: true, html,
    depois: (t) => {
      document.body.classList.add("modo-story");
      obs = new IntersectionObserver((es) => es.forEach((e) => {
        const sec = e.target, v = $("video", sec), id = sec.dataset.lp; if (!v) return;
        if (e.isIntersecting && e.intersectionRatio > 0.6) {
          v.muted = !somLigado;
          if (auto && !sec.matches(".lp-sens:not(.aberto)")) { v.play().catch(() => { v.muted = true; v.play().catch(() => {}); }); sec.classList.remove("pausado"); } else sec.classList.add("pausado"); // sem autoplay / economia de dados: toque para tocar
          history.replaceState(history.state, "", `#/lampejos?id=${id}`); // voltar de um comentário cai no mesmo vídeo
          clearTimeout(vistoT); vistoT = setTimeout(() => { if (!vistos.has(id)) { vistos.add(id); api.verLampejo(id).catch(() => {}); } }, 1500);
          const prox = sec.nextElementSibling; if (prox) $("video", prox)?.setAttribute("preload", "auto");
          if (!prox?.nextElementSibling && !fim && !carregando) maisLampejos();
        } else { v.pause(); }
      }), { threshold: [0, 0.6, 1] });
      $$(".lp-item[data-lp]", t).forEach(ligar);
      async function maisLampejos() {
        carregando = true; const ult = lista[lista.length - 1]; const mais = await api.lampejos({ antes: ult.criado_em }).catch(() => []);
        fim = mais.length < 10; lista = lista.concat(mais); carregando = false;
        const box = $("#lp"); if (!box) return; box.insertAdjacentHTML("beforeend", mais.map(item).join(""));
        mais.forEach((l) => ligar($(`[data-lp="${l.id}"]`)));
      }
      if (q.id) $(`[data-lp="${CSS.escape(q.id)}"]`)?.scrollIntoView({ block: "start" });
      return () => { obs.disconnect(); clearTimeout(vistoT); $$("#lp video").forEach((v) => v.pause()); document.body.classList.remove("modo-story"); };
    },
    acoes: {
      lpAba: (el) => { abaLp = el.dataset.k; trocar("#/lampejos"); },
      lpSom: () => alternarSom(),
      lpVerSens: (el) => { const sec = el.closest(".lp-item"); sec.classList.add("aberto"); el.remove(); const v = $("video", sec); v.play().catch(() => {}); sec.classList.remove("pausado"); },
      lpLeg: (el) => el.classList.toggle("aberta"),
      lpCurtir: async (el) => {
        const on = !el.classList.contains("on"); el.classList.toggle("on", on); const s = $("span", el); const l = lista.find((x) => x.id === el.dataset.id);
        if (l) { l.curti = on; if (l.curtidas != null) { l.curtidas += on ? 1 : -1; s.textContent = conta(l.curtidas); } }
        try { await api.curtir(el.dataset.id, on); } catch (e) { el.classList.toggle("on", !on); throw e; }
      },
      lpSalvar: async (el) => { const on = !el.classList.contains("on"); el.classList.toggle("on", on); $("span", el).textContent = on ? "Salvo" : "Salvar"; await api.salvarPost(el.dataset.id, on); toast(on ? "Salvo" : "Tirado dos salvos"); },
      lpSeguir: async (el) => { el.classList.add("carregando"); await api.seguir(el.dataset.id); $$(`.lp-item[data-autor="${el.dataset.id}"] .lp-seguir`).forEach((b) => b.remove()); toast("Seguindo"); },
      lpCompartilhar: async (el) => {
        const url = `${location.origin}${location.pathname}#/post/${el.dataset.id}`;
        if (navigator.share) { try { await navigator.share({ title: "Lampejo na Clareira", url }); } catch { /* cancelou */ } return; }
        try { await navigator.clipboard.writeText(url); toast("Link copiado"); } catch { toast(url); }
      },
      lpMais: (el) => {
        const id = el.dataset.id, itens = [];
        const l = lista.find((x) => x.id === id);
        if (el.dataset.meu) itens.push({ ic: "comment", t: l?.comentarios_off ? "Ativar comentários" : "Desativar comentários", f: async () => { const off = !l?.comentarios_off; await api.alternarComentarios(id, off); if (l) l.comentarios_off = off; toast(off ? "Comentários desativados" : "Comentários ativados"); } },
          { ic: "edit", t: "Editar legenda", f: () => (location.hash = `#/editar-legenda/${id}`) });
        if (el.dataset.meu || api.eu()?.moderador) itens.push({ ic: "trash", t: "Apagar Lampejo", d: "Não dá para desfazer", f: async () => { if (!confirm("Apagar este Lampejo?")) return; await api.apagarPost(id); toast("Lampejo apagado"); $(`[data-lp="${id}"]`)?.remove(); } });
        if (!el.dataset.meu) itens.push({ ic: "flag", t: "Denunciar", d: "A moderação vai analisar", f: () => denunciar("post", id) });
        itens.push({ ic: "comment", t: "Ver comentários", f: () => (location.hash = `#/post/${id}`) });
        folhaOpcoes("Lampejo", itens);
      },
    } };
}

// ======================= CÂMERA =======================
const EFEITOS = [["Natural", "none"], ["Vívido", "saturate(1.6) contrast(1.12)"], ["P&B", "grayscale(1) contrast(1.15)"], ["Sépia", "sepia(.7) contrast(1.05)"],
  ["Frio", "hue-rotate(-14deg) saturate(1.25) brightness(1.04)"], ["Quente", "sepia(.25) saturate(1.45) hue-rotate(-8deg)"], ["Noite", "brightness(.85) contrast(1.35) saturate(1.2)"]];
const DURACOES = [15, 30, 60], VELOCIDADES = [1, 2, 0.5], TIMERS = [0, 3, 10];
export let rascunho = null; // { blob, url, duracao, modo }
let pref = { frente: false, efeito: 0, dur: 0, vel: 0, timer: 0, mic: true, modo: "lampejo" };

const tipoGravacao = () => ["video/mp4;codecs=avc1.42E01F,mp4a.40.2", "video/mp4", "video/webm;codecs=vp9,opus", "video/webm;codecs=vp8,opus", "video/webm"].find((t) => window.MediaRecorder?.isTypeSupported?.(t)) || "";
const desenharCobrindo = (ctx, src, sw, sh, W, H) => { const s = Math.max(W / sw, H / sh), w = sw * s, h = sh * s; ctx.drawImage(src, (W - w) / 2, (H - h) / 2, w, h); };

// regrava um vídeo (galeria ou câmera) já no tamanho/qualidade do Lampejo: até 60 s, até 720p, ~1,5 Mbps, com efeito e velocidade
export async function reprocessar(blob, { vel = 1, filtro = "none", maxSeg = MAX_SEG, aoProgresso } = {}) {
  const v = document.createElement("video"); v.src = URL.createObjectURL(blob); v.playsInline = true; v.preload = "auto"; v.crossOrigin = "anonymous";
  await new Promise((ok, falha) => { v.onloadedmetadata = ok; v.onerror = () => falha(new Error("Não consegui abrir esse vídeo. Tente outro (MP4 ou WebM).")); });
  const sw = v.videoWidth || LARG, sh = v.videoHeight || ALT, k = Math.min(1, ALT / Math.max(sw, sh), LARG / Math.min(sw, sh));
  const W = Math.round(sw * k / 2) * 2, H = Math.round(sh * k / 2) * 2;
  const cv = document.createElement("canvas"); cv.width = W; cv.height = H; const ctx = cv.getContext("2d");
  const ac = new AudioContext(); const dst = ac.createMediaStreamDestination(); try { ac.createMediaElementSource(v).connect(dst); } catch { /* sem áudio */ }
  const stream = new MediaStream([...cv.captureStream(30).getVideoTracks(), ...dst.stream.getAudioTracks()]);
  const tipo = tipoGravacao(); const rec = new MediaRecorder(stream, { mimeType: tipo || undefined, videoBitsPerSecond: BITS, audioBitsPerSecond: 96000 }); const partes = [];
  rec.ondataavailable = (e) => e.data.size && partes.push(e.data);
  const limite = maxSeg * vel; let rodando = true;
  const quadro = () => { if (!rodando) return; ctx.filter = filtro; ctx.drawImage(v, 0, 0, W, H);
    const dur = isFinite(v.duration) ? Math.min(v.duration, limite) : limite; aoProgresso?.(Math.min(1, v.currentTime / dur));
    if (v.currentTime >= limite) v.pause(), v.dispatchEvent(new Event("ended")); else requestAnimationFrame(quadro); };
  await ac.resume().catch(() => {}); v.playbackRate = vel; v.muted = false;
  const fimP = new Promise((ok) => v.addEventListener("ended", ok, { once: true }));
  rec.start(500); await v.play(); quadro(); await fimP; rodando = false;
  const gasto = Math.min(v.currentTime, limite); await new Promise((ok) => { rec.onstop = ok; rec.stop(); });
  ac.close().catch(() => {}); URL.revokeObjectURL(v.src);
  return { blob: new Blob(partes, { type: (tipo || "video/webm").split(";")[0] }), duracao: Math.round(gasto / vel * 10) / 10 };
}

export function telaGravar() {
  const HD = !!prefV6("hd"), CW = HD ? 1080 : LARG, CH = HD ? 1920 : ALT, CBITS = HD ? 4_000_000 : BITS; // 1080p nos Ajustes da câmera
  let zoom = 1, zoomHw = null;
  let vStream = null, aStream = null, ac = null, rec = null, raf = 0, gravando = false, t0 = 0, tick = 0, musica = null, musicaNome = "", torch = false;
  const video = document.createElement("video"); video.playsInline = true; video.muted = true;
  const html = `<div class="cam" id="cam">
    <canvas id="camTela" width="${CW}" height="${CH}"></canvas>
    ${prefV6("grade") ? `<div class="cam-grade" aria-hidden="true"></div>` : ""}
    <div class="cam-zoom" id="camZoom" hidden></div>
    <div class="cam-aviso" id="camAviso" hidden></div>
    <div class="cam-contagem" id="camConta" hidden></div>
    <header class="cam-topo">
      <a class="ibtn liso" href="#/lampejos" data-voltar aria-label="Fechar câmera">${icon("close")}</a>
      <button class="ibtn liso" data-a="camFlash" id="camFlash" aria-label="Flash">${icon("flashoff")}</button>
      <button class="cam-pilula" data-a="camMusica" id="camMusica">${icon("musica")}<span>Adicionar áudio</span></button>
      <span class="cresce"></span><span class="cam-tempo" id="camTempo"></span>
    </header>
    <input type="file" id="camMusicaArq" accept="audio/*" hidden><input type="file" id="camGaleria" accept="video/*" hidden>
    <nav class="cam-lado" aria-label="Opções da câmera">
      <button data-a="camMic" id="camMic">${icon("mic")}<span>Áudio</span></button>
      <button data-a="camEfeito" id="camEfeito">${icon("efeito")}<span>Efeitos</span></button>
      <button data-a="camDur" id="camDur">${icon("duracao")}<span>Duração</span></button>
      <button data-a="camVel" id="camVel">${icon("velocidade")}<span>Velocidade</span></button>
      <button data-a="camTimer" id="camTimer">${icon("timer")}<span>Temporizador</span></button>
    </nav>
    <div class="cam-efeito-nome" id="camEfNome" hidden></div>
    <footer class="cam-baixo">
      <div class="cam-linha">
        <label class="cam-galeria" for="camGaleria" aria-label="Escolher vídeo da galeria">${icon("galeria")}</label>
        <button class="cam-disparo" data-a="camGravar" id="camDisparo" aria-label="Gravar"><i></i></button>
        <button class="cam-virar" data-a="camVirar" aria-label="Virar câmera">${icon("virar")}</button>
      </div>
      <div class="cam-modos">${[["lampejo", "LAMPEJO"], ["clarao", "CLARÃO"]].map(([k, t]) => `<button data-a="camModo" data-k="${k}" class="${pref.modo === k ? "on" : ""}">${t}</button>`).join("")}</div>
    </footer>
  </div>`;
  const rotulos = () => {
    $("#camDur span").textContent = `${DURACOES[pref.dur]} s`; $("#camVel span").textContent = `${String(VELOCIDADES[pref.vel]).replace(".", ",")}x`;
    $("#camTimer span").textContent = TIMERS[pref.timer] ? `${TIMERS[pref.timer]} s` : "Temporizador"; $("#camEfeito span").textContent = EFEITOS[pref.efeito][0];
    $("#camMic").classList.toggle("off", !pref.mic); $("#camMic span").textContent = pref.mic ? "Áudio" : "Sem áudio";
    $("#camTela").classList.toggle("espelho", pref.frente && prefV6("espelhar") !== false);
  };
  const aviso = (t) => { const a = $("#camAviso"); if (!a) return; a.hidden = !t; a.innerHTML = t || ""; };
  async function abrirCamera() {
    vStream?.getTracks().forEach((t) => t.stop()); torch = false;
    try {
      vStream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: pref.frente ? "user" : "environment", width: { ideal: HD ? 1920 : 1280 }, height: { ideal: HD ? 1080 : 720 }, frameRate: { ideal: 30 } }, audio: false });
      video.srcObject = vStream; await video.play(); aviso("");
      const caps = vStream.getVideoTracks()[0].getCapabilities?.() || {}; $("#camFlash").disabled = !caps.torch; zoomHw = caps.zoom || null; zoom = 1; $("#camFlash").innerHTML = icon("flashoff");
    } catch (e) { aviso(`${icon("camera")}<b>Câmera indisponível</b><span>${e.name === "NotAllowedError" ? "Permita o uso da câmera nas configurações do navegador ou do celular." : "Não encontramos uma câmera."} Você ainda pode escolher um vídeo da galeria.</span>`); }
  }
  const desenhar = () => { const c = $("#camTela"); if (!c) return; const ctx = c.getContext("2d"); ctx.fillStyle = "#000"; ctx.fillRect(0, 0, CW, CH);
    if (video.readyState >= 2) { ctx.filter = EFEITOS[pref.efeito][1]; const z = zoomHw ? 1 : zoom; // zoom digital quando a câmera não tem zoom próprio
      ctx.save(); ctx.translate(CW / 2, CH / 2); ctx.scale(z, z); ctx.translate(-CW / 2, -CH / 2); desenharCobrindo(ctx, video, video.videoWidth, video.videoHeight, CW, CH); ctx.restore(); ctx.filter = "none"; }
    raf = requestAnimationFrame(desenhar); };
  async function comecar() {
    if (!vStream) return toast("Abra a câmera ou escolha um vídeo da galeria.");
    const espera = TIMERS[pref.timer];
    if (espera) { const c = $("#camConta"); c.hidden = false; for (let n = espera; n > 0; n--) { c.textContent = n; await new Promise((r) => setTimeout(r, 1000)); if (!$("#camConta")) return; } c.hidden = true; }
    ac = new AudioContext(); await ac.resume().catch(() => {}); const dst = ac.createMediaStreamDestination();
    if (pref.mic) { try { aStream = aStream || await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true } }); ac.createMediaStreamSource(aStream).connect(dst); } catch { toast("Sem microfone: gravando sem som."); } }
    if (musica) { const el = new Audio(musica); el.loop = true; const src = ac.createMediaElementSource(el); src.connect(dst); src.connect(ac.destination); el.play().catch(() => {}); musica._el = el; }
    const stream = new MediaStream([...$("#camTela").captureStream(30).getVideoTracks(), ...dst.stream.getAudioTracks()]);
    const tipo = tipoGravacao(); const partes = [];
    rec = new MediaRecorder(stream, { mimeType: tipo || undefined, videoBitsPerSecond: CBITS, audioBitsPerSecond: 96000 });
    rec.ondataavailable = (e) => e.data.size && partes.push(e.data);
    rec.onstop = async () => {
      const seg = (Date.now() - t0) / 1000; musica?._el?.pause(); ac?.close().catch(() => {}); ac = null;
      let blob = new Blob(partes, { type: (tipo || "video/webm").split(";")[0] }), duracao = Math.min(MAX_SEG, Math.round(seg * 10) / 10);
      const vel = VELOCIDADES[pref.vel];
      if (seg < 1) return toast("Segure gravando por pelo menos 1 segundo.");
      if (vel !== 1) { aviso(`<b>Ajustando a velocidade…</b><span id="camProg">0%</span>`); try { ({ blob, duracao } = await reprocessar(blob, { vel, aoProgresso: (p) => { const e = $("#camProg"); if (e) e.textContent = Math.round(p * 100) + "%"; } })); } catch (e) { aviso(""); return toast(e.message); } }
      rascunho = { blob, url: URL.createObjectURL(blob), duracao, modo: pref.modo }; location.hash = "#/lampejo-novo";
    };
    rec.start(500); gravando = true; t0 = Date.now(); $("#cam").classList.add("gravando");
    const limite = DURACOES[pref.dur] * VELOCIDADES[pref.vel] * (pref.modo === "clarao" ? 1 : 1);
    tick = setInterval(() => { const s = (Date.now() - t0) / 1000; $("#camTempo").textContent = `${Math.floor(s)} s / ${DURACOES[pref.dur]} s`; $("#camDisparo").style.setProperty("--p", Math.min(1, s / limite)); if (s >= Math.min(limite, MAX_SEG)) parar(); }, 100);
  }
  function parar() { if (!gravando) return; gravando = false; clearInterval(tick); $("#cam")?.classList.remove("gravando"); rec?.state !== "inactive" && rec.stop(); }
  return { semBarra: true, html,
    depois: () => {
      document.body.classList.add("modo-story"); rotulos(); abrirCamera(); desenhar();
      // pinça = zoom · toque duplo = virar a câmera
      const tela = $("#camTela"), dedos = new Map(); let dist0 = 0, zoom0 = 1, ultToque = 0;
      const mostrarZoom = () => { const z = $("#camZoom"); if (!z) return; z.textContent = `${zoom.toFixed(1).replace(".", ",")}x`; z.hidden = false; clearTimeout(z._t); z._t = setTimeout(() => (z.hidden = true), 900); };
      const aplicarZoom = (z) => { const max = zoomHw ? zoomHw.max : 5, min = zoomHw ? Math.max(1, zoomHw.min) : 1; zoom = Math.min(max, Math.max(min, z)); mostrarZoom();
        if (zoomHw) vStream?.getVideoTracks()[0]?.applyConstraints({ advanced: [{ zoom }] }).catch(() => { zoomHw = null; }); };
      tela.style.touchAction = "none";
      tela.addEventListener("pointerdown", (e) => { dedos.set(e.pointerId, e); if (dedos.size === 2) { const [a, b] = [...dedos.values()]; dist0 = Math.hypot(a.clientX - b.clientX, a.clientY - b.clientY); zoom0 = zoom; } });
      tela.addEventListener("pointermove", (e) => { if (!dedos.has(e.pointerId)) return; dedos.set(e.pointerId, e); if (dedos.size === 2 && dist0) { const [a, b] = [...dedos.values()]; aplicarZoom(zoom0 * Math.hypot(a.clientX - b.clientX, a.clientY - b.clientY) / dist0); } });
      const solta = (e) => { const eraPinca = dedos.size > 1; dedos.delete(e.pointerId); if (dedos.size < 2) dist0 = 0;
        if (e.type === "pointerup" && !eraPinca && !dedos.size) { const ag = Date.now(); if (ag - ultToque < 320) { ultToque = 0; if (!gravando) { pref.frente = !pref.frente; rotulos(); abrirCamera(); } } else ultToque = ag; } };
      for (const ev of ["pointerup", "pointercancel"]) tela.addEventListener(ev, solta);
      $("#camMusicaArq").addEventListener("change", (e) => { const f = e.target.files[0]; if (!f) return; musica = URL.createObjectURL(f); musicaNome = f.name.replace(/\.[^.]+$/, ""); $("#camMusica span").textContent = "♪ " + musicaNome.slice(0, 22); toast("Áudio adicionado: toca enquanto você grava"); });
      $("#camGaleria").addEventListener("change", async (e) => {
        const f = e.target.files[0]; e.target.value = ""; if (!f) return;
        const prova = document.createElement("video"); prova.preload = "metadata"; prova.src = URL.createObjectURL(f);
        const dur = await new Promise((ok) => { prova.onloadedmetadata = () => ok(prova.duration); prova.onerror = () => ok(NaN); });
        const alto = Math.max(prova.videoWidth, prova.videoHeight) > ALT + 8; URL.revokeObjectURL(prova.src);
        const vel = VELOCIDADES[pref.vel], filtro = EFEITOS[pref.efeito][1];
        if (isFinite(dur) && dur <= MAX_SEG + 0.5 && f.size <= 15 * 1024 * 1024 && !alto && vel === 1 && filtro === "none" && /mp4|webm|quicktime/.test(f.type)) {
          rascunho = { blob: f, url: URL.createObjectURL(f), duracao: Math.round(dur * 10) / 10, modo: pref.modo }; location.hash = "#/lampejo-novo"; return;
        }
        aviso(`<b>Preparando o vídeo…</b><span>${isFinite(dur) && dur > MAX_SEG ? "Vamos usar os primeiros 60 segundos. " : ""}<b id="camProg">0%</b></span>`);
        try { const r = await reprocessar(f, { vel, filtro, aoProgresso: (p) => { const el = $("#camProg"); if (el) el.textContent = Math.round(p * 100) + "%"; } }); rascunho = { ...r, url: URL.createObjectURL(r.blob), modo: pref.modo }; location.hash = "#/lampejo-novo"; }
        catch (er) { aviso(""); toast(er.message); }
      });
      return () => { parar(); cancelAnimationFrame(raf); clearInterval(tick); vStream?.getTracks().forEach((t) => t.stop()); aStream?.getTracks().forEach((t) => t.stop()); musica?._el?.pause(); ac?.close().catch(() => {}); document.body.classList.remove("modo-story"); };
    },
    acoes: {
      camGravar: () => (gravando ? parar() : comecar()),
      camVirar: () => { if (gravando) return; pref.frente = !pref.frente; rotulos(); abrirCamera(); },
      camFlash: async (el) => { const t = vStream?.getVideoTracks()[0]; if (!t?.getCapabilities?.().torch) return toast("Esta câmera não tem flash."); torch = !torch; await t.applyConstraints({ advanced: [{ torch }] }); el.innerHTML = icon(torch ? "flash" : "flashoff"); },
      camMusica: () => (musica ? folhaOpcoes(musicaNome, [{ ic: "musica", t: "Trocar áudio", f: () => $("#camMusicaArq").click() }, { ic: "trash", t: "Tirar áudio", f: () => { musica = null; $("#camMusica span").textContent = "Adicionar áudio"; } }]) : $("#camMusicaArq").click()),
      camMic: () => { pref.mic = !pref.mic; rotulos(); toast(pref.mic ? "Microfone ligado" : "Gravando sem o som do microfone"); },
      camEfeito: () => { pref.efeito = (pref.efeito + 1) % EFEITOS.length; rotulos(); const n = $("#camEfNome"); n.textContent = EFEITOS[pref.efeito][0]; n.hidden = false; clearTimeout(n._t); n._t = setTimeout(() => (n.hidden = true), 1200); },
      camDur: () => { if (gravando) return; pref.dur = (pref.dur + 1) % DURACOES.length; rotulos(); },
      camVel: () => { if (gravando) return; pref.vel = (pref.vel + 1) % VELOCIDADES.length; rotulos(); },
      camTimer: () => { if (gravando) return; pref.timer = (pref.timer + 1) % TIMERS.length; rotulos(); },
      camModo: (el) => { if (gravando) return; pref.modo = el.dataset.k; $$(".cam-modos button").forEach((b) => b.classList.toggle("on", b === el)); },
    } };
}

// ======================= REVISAR E PUBLICAR =======================
export function telaLampejoNovo() {
  if (!rascunho) return { redirecionar: "#/gravar" };
  const r = rascunho, clarao = r.modo === "clarao";
  return { semBarra: true, html: `<div class="cam cam-revisar">
      <video src="${r.url}" id="revVideo" playsinline autoplay loop></video>
      <header class="cam-topo"><a class="ibtn liso" href="#/gravar" data-voltar aria-label="Voltar para a câmera">${icon("back")}</a><span class="cresce"></span><span class="cam-tempo">${String(r.duracao).replace(".", ",")} s · ${(r.blob.size / 1048576).toFixed(1).replace(".", ",")} MB</span></header>
      <footer class="rev-baixo">
        <textarea id="revLeg" maxlength="${clarao ? 200 : 2200}" rows="2" placeholder="${clarao ? "Escreva algo no seu Clarão…" : "Escreva uma legenda… #hashtags"}"></textarea>
        ${clarao ? `<div class="rev-opc">${[["todos", "Todos", "users"], ["melhores", "Melhores amigos", "star"]].map(([k, t, ic]) => `<button type="button" class="chip ${k === "todos" ? "on" : ""}" data-a="revPublico" data-k="${k}">${icon(ic)}${t}</button>`).join("")}<a class="link-azul sm" href="#/melhores-amigos?de=clarao">Editar lista</a></div>`
          : `<div class="rev-opc"><button type="button" class="chip" data-a="revOpc" data-k="sensivel" aria-pressed="false">${icon("eye")}Conteúdo sensível</button><button type="button" class="chip" data-a="revOpc" data-k="coff" aria-pressed="false">${icon("comment")}Desativar comentários</button></div>`}
        <div class="rev-botoes"><a class="btn suave" href="#/gravar" data-voltar>Regravar</a>
          <button class="btn" data-a="revPublicar" id="revPublicar">${icon("send")}${clarao ? "Publicar Clarão" : "Publicar Lampejo"}</button></div>
        <div class="prog" id="revProg" hidden><i></i></div>
      </footer></div>`,
    depois: () => { document.body.classList.add("modo-story"); return () => { $("#revVideo")?.pause(); document.body.classList.remove("modo-story"); }; },
    acoes: {
      revPublico: (el) => { r.publico = el.dataset.k; $$("[data-a=revPublico]").forEach((b) => b.classList.toggle("on", b === el)); },
      revOpc: (el) => { const on = !el.classList.contains("on"); el.classList.toggle("on", on); el.setAttribute("aria-pressed", on); r[el.dataset.k] = on; },
      revPublicar: async (el) => {
        el.classList.add("carregando"); el.disabled = true; $("#revProg").hidden = false; const legenda = $("#revLeg").value.trim();
        try {
          if (clarao) { await api.criarClarao({ blob: r.blob, tipo: "video", legenda: legenda.slice(0, 200), publico: r.publico === "melhores" ? "melhores" : "todos" }); toast(r.publico === "melhores" ? "Clarão publicado para os melhores amigos ⭐" : "Clarão publicado! Some em 24 horas."); rascunho = null; trocar("#/inicio"); }
          else { const id = await api.criarPost({ tipo: "video", blob: r.blob, legenda, lampejo: true, duracao: r.duracao, sensivel: !!r.sensivel, comentariosOff: !!r.coff }); toast("Lampejo publicado!"); rascunho = null; trocar(`#/lampejos?id=${id}`); }
        } catch (e) { el.classList.remove("carregando"); el.disabled = false; $("#revProg").hidden = true; toast(e.message || "Não foi possível publicar"); }
      },
    } };
}
