// Postar foto, vídeo, áudio ou texto, no perfil ou num grupo.
import { api } from "../api/index.js";
import { trocar } from "../main.js";
import { $, icon, esc, toast, topo, audioHTML, fmtDur } from "../ui.js";
import { prepararArquivo, criarGravador } from "../midia.js";

export async function telaPostar(_, q) {
  const meus = await api.meusGrupos();
  const st = { tipo: q.tipo || "foto", blob: null, url: null, destino: q.destino === "clarao" ? "clarao" : q.grupo || "", grav: null, timer: null };
  const accept = { foto: "image/*", video: "video/*", audio: "audio/*" };
  const desenharPrevia = () => {
    const el = $("#previa"); if (!el) return;
    if (st.tipo === "texto") { el.innerHTML = ""; return; }
    if (!st.blob) {
      el.innerHTML = st.tipo === "audio"
        ? `<div class="gravador"><button type="button" class="rec ${st.grav ? "ativo" : ""}" data-a="gravar" aria-label="${st.grav ? "Parar gravação" : "Gravar áudio"}">${icon(st.grav ? "stop" : "mic")}</button>
            <div style="flex:1"><b id="recInfo">${st.grav ? "Gravando… 0:00" : "Toque para gravar"}</b><div class="dica">ou <label for="arq" style="color:var(--azul);font-weight:700;cursor:pointer">escolha um arquivo de áudio</label></div></div></div>`
        : `<label for="arq" class="previa" style="display:grid;place-items:center;min-height:220px;cursor:pointer;color:var(--tinta-3);text-align:center;gap:8px;padding:20px;border:2px dashed var(--linha);background:var(--card)">
            ${icon(st.tipo === "video" ? "video" : "image")}<b style="color:var(--tinta)">${st.tipo === "video" ? "Escolher vídeo" : "Escolher foto"}</b><span class="dica">Da galeria ou da câmera do celular</span></label>`;
      return;
    }
    el.innerHTML = st.tipo === "audio" ? `<div style="margin:6px 16px;position:relative">${audioHTML(st.url)}<button type="button" class="ibtn" data-a="tirar" style="position:absolute;top:-10px;right:-6px;width:32px;height:32px" aria-label="Remover">${icon("close")}</button></div>`
      : `<div class="previa">${st.tipo === "video" ? `<video src="${st.url}" controls playsinline></video>` : `<img src="${st.url}" alt="Prévia">`}<button type="button" class="tirar" data-a="tirar" aria-label="Remover">${icon("close")}</button></div>`;
  };
  const html = `${topo("Novo post", { voltar: "#/inicio" })}
    <div class="chips" role="tablist">${[["foto", "Foto", "image"], ["video", "Vídeo", "video"], ["audio", "Áudio", "mic"], ["texto", "Texto", "edit"]].map(([k, l, ic]) => `<button class="chip ${st.tipo === k ? "on" : ""}" data-a="tipo" data-k="${k}" role="tab">${icon(ic)}${l}</button>`).join("")}</div>
    <input type="file" id="arq" hidden>
    <div id="previa"></div>
    <form class="form" data-a="publicar" id="fpost">
      <label class="campo"><span>Legenda</span><textarea class="entrada" name="legenda" maxlength="2200" placeholder="Conte o que está acontecendo…"></textarea></label>
      <div class="campo"><span>Onde publicar</span><div class="chips" style="padding:0;flex-wrap:wrap" id="dest">
        <button type="button" class="chip ${!st.destino ? "on" : ""}" data-a="destino" data-g="">${icon("user")}Meu perfil</button>
        <button type="button" class="chip ${st.destino === "clarao" ? "on" : ""}" data-a="destino" data-g="clarao">${icon("star")}Clarão · 24 h</button>
        ${meus.map((g) => `<button type="button" class="chip ${st.destino === g.id ? "on" : ""}" data-a="destino" data-g="${g.id}">${icon("users")}${esc(g.nome)}</button>`).join("")}</div>
        <span class="dica">${meus.length ? "No perfil, quem te segue vê. No grupo, os membros veem." : "Quem te segue vê no Início. Entre em grupos para postar neles também."} O Clarão aparece no topo do Início de quem te segue e some em 24 horas.</span></div>
      <p class="erro" role="alert"></p>
    </form>
    <div class="progresso oculto" id="prog"><i></i></div>
    <div class="rodape-fixo"><button class="btn bloco" form="fpost" type="submit" id="btnPub">Publicar</button></div>`;
  const definirArquivo = async (file) => {
    try { const { tipo, blob } = await prepararArquivo(file); st.tipo = tipo; st.blob = blob; if (st.url) URL.revokeObjectURL(st.url); st.url = URL.createObjectURL(blob);
      document.querySelectorAll("[data-a=tipo]").forEach((c) => c.classList.toggle("on", c.dataset.k === tipo)); $("#arq").accept = accept[tipo]; desenharPrevia(); }
    catch (e) { toast(e.message); }
  };
  return { semBarra: true, nav: "inicio", html,
    depois: () => {
      $("#arq").accept = accept[st.tipo] || ""; desenharPrevia();
      $("#arq").addEventListener("change", (e) => { const f = e.target.files[0]; if (f) definirArquivo(f); e.target.value = ""; });
      return () => { st.grav?.cancelar(); clearInterval(st.timer); };
    },
    acoes: {
      tipo: (el) => { st.tipo = el.dataset.k; st.blob = null; document.querySelectorAll("[data-a=tipo]").forEach((c) => c.classList.toggle("on", c === el)); $("#arq").accept = accept[st.tipo] || ""; desenharPrevia(); },
      destino: (el) => { st.destino = el.dataset.g; document.querySelectorAll("[data-a=destino]").forEach((c) => c.classList.toggle("on", c === el)); },
      tirar: () => { st.blob = null; desenharPrevia(); },
      gravar: async () => {
        if (!st.grav) {
          try { st.grav = await criarGravador(); } catch (e) { toast(e.name === "NotAllowedError" ? "Permita o uso do microfone para gravar." : e.message); return; }
          desenharPrevia(); st.timer = setInterval(() => { const i = $("#recInfo"); if (i) i.textContent = `Gravando… ${fmtDur(st.grav.segundos())}`; if (st.grav.segundos() > 300) $("[data-a=gravar]")?.click(); }, 250);
        } else {
          clearInterval(st.timer); const blob = await st.grav.parar(); st.grav = null;
          if (blob.size < 500) { toast("Gravação muito curta"); desenharPrevia(); return; }
          st.blob = blob; st.url = URL.createObjectURL(blob); desenharPrevia();
        }
      },
      publicar: async (f) => {
        const legenda = f.legenda.value.trim(), err = f.querySelector(".erro"), btn = $("#btnPub"); err.textContent = "";
        if (st.tipo !== "texto" && !st.blob) { err.textContent = st.tipo === "audio" ? "Grave ou escolha um áudio." : `Escolha ${st.tipo === "video" ? "um vídeo" : "uma foto"}.`; return; }
        if (st.tipo === "texto" && !legenda) { err.textContent = "Escreva algo para publicar."; return; }
        if (st.destino === "clarao") {
          if (st.tipo === "texto") { err.textContent = "O Clarão precisa de uma foto, vídeo ou áudio."; return; }
          btn.classList.add("carregando"); btn.textContent = "Enviando…";
          try { await api.criarClarao({ blob: st.blob, tipo: st.tipo, legenda: legenda.slice(0, 200) }); toast("Clarão publicado! Some em 24 horas."); trocar("#/inicio"); }
          catch (e) { err.textContent = e.message; btn.classList.remove("carregando"); btn.textContent = "Publicar"; }
          return;
        }
        btn.classList.add("carregando"); btn.textContent = st.blob ? "Enviando…" : "Publicando…"; $("#prog").classList.remove("oculto"); $("#prog i").style.width = "60%";
        try {
          const id = await api.criarPost({ legenda, blob: st.tipo === "texto" ? null : st.blob, tipo: st.tipo, grupoId: st.destino || null });
          $("#prog i").style.width = "100%"; toast("Publicado!"); trocar(`#/post/${id}`);
        } catch (e) { err.textContent = e.message; btn.classList.remove("carregando"); btn.textContent = "Publicar"; $("#prog").classList.add("oculto"); }
      },
    } };
}
