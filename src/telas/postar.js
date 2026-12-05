// Postar foto, vídeo, áudio ou texto, no perfil ou num grupo.
import { api } from "../api/index.js";
import { trocar } from "../main.js";
import { $, icon, esc, toast, topo, audioHTML, fmtDur, folhaOpcoes, av } from "../ui.js";
import { prepararArquivo, criarGravador } from "../midia.js";
import { campoCidadeHTML, preencherCampos, campoEnqueteHTML, lerEnquete, criarDitado, ditadoDisponivel } from "../v05.js";
import { htmlEditor, desenharFigs, ligarEditor, acoesEditor, escolherMusica, renderizarClarao } from "./clarao-editor.js";

export async function telaPostar(_, q) {
  const [meus, dados] = await Promise.all([api.meusGrupos(), api.meusDados().catch(() => ({}))]);
  const publicoPadrao = dados?.config?.publico_padrao === "conexoes" ? "conexoes" : "todos";
  const st = { publico: publicoPadrao, publicoClarao: q.publico === "melhores" ? "melhores" : "todos", tipo: q.tipo || "foto", blob: null, url: null, destino: q.destino === "clarao" ? "clarao" : q.grupo || "", grav: null, timer: null, extras: [], marcados: [], figuras: [], musica: null, sel: null };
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
    if (st.tipo === "foto" && st.destino !== "clarao") {
      const fotos = [{ url: st.url }, ...st.extras];
      el.innerHTML = `<div class="previa">${`<img src="${fotos[0].url}" alt="Prévia">`}<button type="button" class="tirar" data-a="tirar" aria-label="Remover">${icon("close")}</button>${fotos.length > 1 ? `<span class="car-cont">${fotos.length} fotos</span>` : ""}</div>
        <div class="mini-fotos">${fotos.map((f, i) => `<span class="mf"><img src="${f.url}" alt=""><button type="button" data-a="tirarFoto" data-i="${i}" aria-label="Tirar foto ${i + 1}">${icon("close")}</button></span>`).join("")}
          ${fotos.length < 10 ? `<label class="mf mais" for="arqMais">${icon("plus")}<small>${fotos.length}/10</small></label>` : ""}</div>`;
      return;
    }
    if (st.destino === "clarao" && (st.tipo === "foto" || st.tipo === "video")) {
      el.innerHTML = htmlEditor({ url: st.url, tipo: st.tipo, musica: st.musica });
      desenharFigs(st); ligarEditor(st);
      $("#clMusicaArq")?.addEventListener("change", (e) => { escolherMusica(st, e.target.files[0], desenharPrevia); e.target.value = ""; });
      return;
    }
    el.innerHTML = st.tipo === "audio" ? `<div style="margin:6px 16px;position:relative">${audioHTML(st.url)}<button type="button" class="ibtn" data-a="tirar" style="position:absolute;top:-10px;right:-6px;width:32px;height:32px" aria-label="Remover">${icon("close")}</button></div>`
      : `<div class="previa">${st.tipo === "video" ? `<video src="${st.url}" controls playsinline></video>` : `<img src="${st.url}" alt="Prévia">`}<button type="button" class="tirar" data-a="tirar" aria-label="Remover">${icon("close")}</button></div>`;
  };
  const html = `${topo("Novo post", { voltar: "#/inicio" })}
    <div class="chips" role="tablist">${[["foto", "Foto", "image"], ["video", "Vídeo", "video"], ["audio", "Áudio", "mic"], ["texto", "Texto", "edit"]].map(([k, l, ic]) => `<button class="chip ${st.tipo === k ? "on" : ""}" data-a="tipo" data-k="${k}" role="tab">${icon(ic)}${l}</button>`).join("")}</div>
    <input type="file" id="arq" hidden><input type="file" id="arqMais" accept="image/*" multiple hidden>
    <div id="previa"></div>
    <form class="form" data-a="publicar" id="fpost">
      <label class="campo"><span>Legenda</span><textarea class="entrada" name="legenda" maxlength="2200" placeholder="Conte o que está acontecendo…"></textarea></label>
      <div class="campo" id="enqBox" ${q.enquete ? "" : "hidden"}><span>Enquete</span>${campoEnqueteHTML()}</div>
      <div class="campo" id="cidadeBox" ${st.destino ? "hidden" : ""}>${campoCidadeHTML({ id: api.eu()?.cidade_id, rotulo: "Cidade do post", vazio: "Sem cidade", nenhuma: "Não marcar cidade" })}<span class="dica">Posts com cidade aparecem em “Minha cidade” para quem pode ver você. Em conta privada, só quem te segue.</span></div>
      <div class="campo" id="marcarBox"><span>Marcar pessoas</span><div class="chips" style="padding:0;flex-wrap:wrap" id="marcados"></div><button type="button" class="chip" data-a="alternarEnquete" id="btnEnq" style="margin-top:8px" ${q.enquete ? "hidden" : ""}>${icon("check")}Adicionar enquete</button></div>
      <div class="campo"><span>Onde publicar</span><div class="chips" style="padding:0;flex-wrap:wrap" id="dest">
        <button type="button" class="chip ${!st.destino ? "on" : ""}" data-a="destino" data-g="">${icon("user")}Meu perfil</button>
        <button type="button" class="chip ${st.destino === "clarao" ? "on" : ""}" data-a="destino" data-g="clarao">${icon("star")}Momento · 24 h</button>
        ${meus.map((g) => `<button type="button" class="chip ${st.destino === g.id ? "on" : ""}" data-a="destino" data-g="${g.id}">${icon("users")}${esc(g.nome)}</button>`).join("")}</div>
        <span class="dica" id="dicaDest">${meus.length ? "No perfil, quem te segue vê. No grupo, os membros veem." : "Quem te segue vê no Início. Entre em grupos para postar neles também."} O Momento aparece no topo do Início de quem te segue e some em 24 horas.</span></div>
      <div class="campo" id="opcPost" ${st.destino === "clarao" ? "hidden" : ""}>
        <div id="pubBox" ${st.destino ? "hidden" : ""}><span>Público</span><div class="chips" style="padding:0;flex-wrap:wrap">
          <button type="button" class="chip ${st.publico === "todos" ? "on" : ""}" data-a="publico" data-k="todos">${icon("globe")}Qualquer pessoa</button>
          <button type="button" class="chip ${st.publico === "conexoes" ? "on" : ""}" data-a="publico" data-k="conexoes">${icon("users")}Só conexões</button></div></div>
        <div class="cartao" style="margin-top:8px">
          <label class="linha alternar">${icon("comment")}<span class="meio"><b>Desativar comentários</b><small>Dá para mudar depois no ⋯ do post</small></span><input type="checkbox" name="coff" class="chave"></label>
          <label class="linha alternar">${icon("eye")}<span class="meio"><b>Conteúdo sensível</b><small>Aparece desfocado, com aviso, para quem escolheu assim</small></span><input type="checkbox" name="sensivel" class="chave"></label></div>
      </div>
      <div class="campo" id="opcClarao" ${st.destino === "clarao" ? "" : "hidden"}><span>Quem vê o Momento</span><div class="chips" style="padding:0;flex-wrap:wrap">
          <button type="button" class="chip ${st.publicoClarao === "todos" ? "on" : ""}" data-a="publicoClarao" data-k="todos">${icon("users")}Todos</button>
          <button type="button" class="chip ${st.publicoClarao === "melhores" ? "on" : ""}" data-a="publicoClarao" data-k="melhores">${icon("star")}Melhores amigos</button></div>
        <span class="dica">Melhores amigos veem com anel verde e uma ⭐. Ninguém é avisado de estar na lista. <a href="#/melhores-amigos?de=clarao" style="color:var(--azul);font-weight:700">Editar lista</a></span></div>
      <p class="erro" role="alert"></p>
    </form>
    <div class="progresso oculto" id="prog"><i></i></div>
    <div class="rodape-fixo"><button class="btn bloco" form="fpost" type="submit" id="btnPub">Publicar</button></div>`;
  const acoesTirar = () => { if (st.extras.length) { const n = st.extras.shift(); st.blob = n.blob; st.url = n.url; } else st.blob = null; desenharPrevia(); };
  const desenharMarcados = () => { const el = $("#marcados"); if (!el) return;
    el.innerHTML = st.marcados.map((m) => `<button type="button" class="chip on" data-a="desmarcar" data-id="${m.id}">${av(m, 20)}${esc(m.nome.split(" ")[0])} ${icon("close")}</button>`).join("") + `<button type="button" class="chip" data-a="marcar">${icon("marcado")}${st.marcados.length ? "Mais" : "Marcar quem está no post"}</button>`; };
  const maisFotos = async (files) => {
    for (const f of files) {
      if (1 + st.extras.length >= 10 && st.blob) { toast("No máximo 10 fotos por post"); break; }
      try { const { tipo, blob } = await prepararArquivo(f); if (tipo !== "foto") { toast("No carrossel, só fotos"); continue; }
        if (!st.blob) { st.blob = blob; st.url = URL.createObjectURL(blob); } else st.extras.push({ blob, url: URL.createObjectURL(blob) }); }
      catch (e) { toast(e.message); }
    }
    desenharPrevia();
  };
  const definirArquivo = async (file) => {
    try { const { tipo, blob } = await prepararArquivo(file); st.tipo = tipo; st.blob = blob; if (st.url) URL.revokeObjectURL(st.url); st.url = URL.createObjectURL(blob); st.figuras = []; st.sel = null; if (st.musica?.url) URL.revokeObjectURL(st.musica.url); st.musica = null;
      document.querySelectorAll("[data-a=tipo]").forEach((c) => c.classList.toggle("on", c.dataset.k === tipo)); $("#arq").accept = accept[tipo]; desenharPrevia(); }
    catch (e) { toast(e.message); }
  };
  return { semBarra: true, nav: "inicio", html,
    depois: () => {
      $("#arq").accept = accept[st.tipo] || ""; desenharPrevia(); $("#marcarBox").hidden = st.destino === "clarao";
      $("#arq").addEventListener("change", (e) => { const fs = [...e.target.files]; if (fs.length > 1 && st.tipo === "foto") maisFotos(fs); else if (fs[0]) definirArquivo(fs[0]); e.target.value = ""; });
      $("#arqMais").addEventListener("change", (e) => { maisFotos([...e.target.files]); e.target.value = ""; });
      $("#arq").multiple = st.tipo === "foto"; desenharMarcados(); preencherCampos();
      return () => { st.grav?.cancelar(); st.ditado?.cancelar(); clearInterval(st.timer); st._aud?.pause(); };
    },
    acoes: {
      ...acoesEditor(st, { redesenhar: desenharPrevia }),
      tipo: (el) => { st.tipo = el.dataset.k; st.blob = null; st.extras = []; st.figuras = []; st.sel = null; if (st.musica?.url) URL.revokeObjectURL(st.musica.url); st.musica = null; st._aud?.pause(); $("#arq").multiple = st.tipo === "foto"; document.querySelectorAll("[data-a=tipo]").forEach((c) => c.classList.toggle("on", c === el)); $("#arq").accept = accept[st.tipo] || ""; desenharPrevia(); },
      destino: (el) => { st.destino = el.dataset.g; if (st.destino === "clarao") st.extras = []; desenharPrevia(); $("#marcarBox").hidden = st.destino === "clarao"; $("#cidadeBox").hidden = !!st.destino; if (st.destino === "clarao") { $("#enqBox").hidden = true; $("#btnEnq").hidden = false; }
        $("#opcPost").hidden = st.destino === "clarao"; $("#opcClarao").hidden = st.destino !== "clarao"; $("#pubBox").hidden = !!st.destino; document.querySelectorAll("[data-a=destino]").forEach((c) => c.classList.toggle("on", c === el)); },
      publico: (el) => { st.publico = el.dataset.k; document.querySelectorAll("[data-a=publico]").forEach((c) => c.classList.toggle("on", c === el)); },
      publicoClarao: (el) => { st.publicoClarao = el.dataset.k; document.querySelectorAll("[data-a=publicoClarao]").forEach((c) => c.classList.toggle("on", c === el)); },
      tirar: () => { if (st.extras.length) { const n = st.extras.shift(); st.blob = n.blob; st.url = n.url; } else { st.blob = null; st.figuras = []; st.sel = null; if (st.musica?.url) URL.revokeObjectURL(st.musica.url); st.musica = null; } desenharPrevia(); },
      tirarFoto: (el) => { const i = +el.dataset.i; if (i === 0) { acoesTirar(); return; } st.extras.splice(i - 1, 1); desenharPrevia(); },
      marcar: async () => {
        const eu = api.eu(); const ps = (await api.conexoes(eu.id, "seguindo")).filter((x) => !st.marcados.some((m) => m.id === x.id)).slice(0, 40);
        if (!ps.length) { toast("Você só pode marcar quem você segue"); return; }
        folhaOpcoes("Marcar quem?", ps.map((x) => ({ ic: "user", t: x.nome, d: `@${x.usuario}`, f: () => { if (st.marcados.length >= 20) return toast("No máximo 20 pessoas"); st.marcados.push(x); desenharMarcados(); } })));
      },
      alternarEnquete: () => { if (st.destino === "clarao") return toast("Enquete só em posts, não no Momento"); $("#enqBox").hidden = false; $("#btnEnq").hidden = true; $("[name=enq_op]").focus(); },
      desmarcar: (el) => { st.marcados = st.marcados.filter((m) => m.id !== el.dataset.id); desenharMarcados(); },
      gravar: async () => {
        if (!st.grav) {
          try { st.grav = await criarGravador(); } catch (e) { toast(e.name === "NotAllowedError" ? "Permita o uso do microfone para gravar." : e.message); return; }
          st.transcricao = null; st.ditado = criarDitado(); st.ditado?.iniciar(); // texto do áudio, escrito enquanto grava (se o navegador souber)
          desenharPrevia(); st.timer = setInterval(() => { const i = $("#recInfo"); if (i) i.textContent = `Gravando… ${fmtDur(st.grav.segundos())}`; if (st.grav.segundos() > 300) $("[data-a=gravar]")?.click(); }, 250);
        } else {
          clearInterval(st.timer); const blob = await st.grav.parar(); st.grav = null; st.transcricao = st.ditado?.parar() || null; st.ditado = null; st.blobDitado = blob;
          if (st.transcricao) toast("Texto do áudio pronto: aparece em “Ver texto”"); else if (ditadoDisponivel()) toast("Não deu para escrever o texto deste áudio");
          if (blob.size < 500) { toast("Gravação muito curta"); desenharPrevia(); return; }
          st.blob = blob; st.url = URL.createObjectURL(blob); desenharPrevia();
        }
      },
      publicar: async (f) => {
        const legenda = f.legenda.value.trim(), err = f.querySelector(".erro"), btn = $("#btnPub"); err.textContent = "";
        if (st.tipo !== "texto" && !st.blob) { err.textContent = st.tipo === "audio" ? "Grave ou escolha um áudio." : `Escolha ${st.tipo === "video" ? "um vídeo" : "uma foto"}.`; return; }
        if (st.tipo === "texto" && !legenda) { err.textContent = $("#enqBox").hidden ? "Escreva algo para publicar." : "Escreva a pergunta da enquete na legenda."; return; }
        if (st.destino === "clarao") {
          if (st.tipo === "texto") { err.textContent = "O Momento precisa de uma foto, vídeo ou áudio."; return; }
          btn.classList.add("carregando"); btn.textContent = "Enviando…";
          try {
            let blob = st.blob, tipo = st.tipo;
            if ((st.figuras?.length || st.musica) && tipo !== "audio") {
              btn.textContent = "Preparando…";
              const r = await renderizarClarao({ blob, tipo, url: st.url, figuras: st.figuras || [], musica: st.musica, aoProgresso: (p) => { btn.textContent = `Preparando… ${Math.round(p * 100)}%`; } });
              blob = r.blob; tipo = r.tipo;
            }
            await api.criarClarao({ blob, tipo, legenda: legenda.slice(0, 200), musica: st.musica?.nome || null, musicaInicio: st.musica?.inicio ?? null, publico: st.publicoClarao }); toast(st.publicoClarao === "melhores" ? "Momento publicado para os melhores amigos ⭐" : "Momento publicado! Some em 24 horas."); trocar("#/inicio");
          } catch (e) { err.textContent = e.message; btn.classList.remove("carregando"); btn.textContent = "Publicar"; }
          return;
        }
        btn.classList.add("carregando"); btn.textContent = st.blob ? "Enviando…" : "Publicando…"; $("#prog").classList.remove("oculto"); $("#prog i").style.width = "60%";
        try {
          const enquete = $("#enqBox").hidden ? null : lerEnquete(f);
          const id = await api.criarPost({ legenda, blob: st.tipo === "texto" ? null : st.blob, tipo: st.tipo, grupoId: st.destino || null, extras: st.tipo === "foto" ? st.extras.map((x) => x.blob) : [], marcados: st.marcados.map((m) => m.id),
            cidadeId: st.destino ? null : +f.cidade_id.value || null, transcricao: st.tipo === "audio" && st.blob === st.blobDitado ? st.transcricao : null, enquete,
            publico: st.destino ? "todos" : st.publico, sensivel: !!f.sensivel.checked, comentariosOff: !!f.coff.checked });
          $("#prog i").style.width = "100%"; toast("Publicado!"); trocar(`#/post/${id}`);
        } catch (e) { err.textContent = e.message; btn.classList.remove("carregando"); btn.textContent = "Publicar"; $("#prog").classList.add("oculto"); }
      },
    } };
}
