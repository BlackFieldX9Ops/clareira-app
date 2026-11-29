// Mensagens: lista de conversas, nova conversa e chat em tempo real (texto, foto, vídeo e áudio).
import { api } from "../api/index.js";
import { $, $$, icon, av, esc, tempo, hora, diaRotulo, linkify, midiaHTML, toast, topo, vazio, fmtDur, folhaOpcoes } from "../ui.js";
import { denunciar, menuPerfil } from "./seguranca.js";
import { render, atualizarBadges } from "../main.js";
import { prepararArquivo, criarGravador } from "../midia.js";

let filtro = "todas";
const resumo = (u) => !u ? "Sem mensagens ainda" : (u.minha ? "Você: " : "") + (u.midia_tipo === "foto" ? "📷 Foto" : u.midia_tipo === "video" ? "🎬 Vídeo" : u.midia_tipo === "audio" ? "🎤 Áudio" : "") + (u.texto ? (u.midia_tipo ? " · " : "") + u.texto : "");

export async function telaMensagens() {
  const cs = await api.conversas();
  const vis = cs.filter((c) => filtro === "todas" || (filtro === "naolidas" ? c.nao_lidas : filtro === "pessoas" ? c.tipo === "direta" : c.tipo === "grupo"));
  const nl = cs.filter((c) => c.nao_lidas).length;
  return { nav: "mensagens", html: `<header class="topo"><h1>Mensagens</h1><a class="btn sm" href="#/nova-conversa">${icon("edit")}Nova</a></header>
    <div class="chips">${[["todas", "Todas"], ["naolidas", `Não lidas${nl ? ` (${nl})` : ""}`], ["pessoas", "Pessoas"], ["grupos", "Grupos"]].map(([k, l]) => `<button class="chip ${filtro === k ? "on" : ""}" data-a="filtroMsg" data-k="${k}">${l}</button>`).join("")}</div>
    <div id="convs">${vis.length ? `<div class="cartao">${vis.map((c) => `<a class="linha ${c.nao_lidas ? "nova" : ""}" href="#/chat/${c.id}" data-conv="${c.id}">${av(c.foto, 52, c.tipo === "grupo" ? "quad" : "")}
      <span class="meio"><b>${esc(c.titulo)} ${c.tipo === "grupo" ? `<span class="tag">grupo</span>` : ""}</b><small style="${c.nao_lidas ? "color:var(--tinta);font-weight:700" : ""}">${esc(resumo(c.ultima))}</small></span>
      <span class="lado">${tempo(c.ultima_em)}${c.nao_lidas ? `<span class="nb">${c.nao_lidas}</span>` : ""}</span></a>`).join("")}</div>`
      : vazio("chat", filtro === "todas" ? "Nenhuma conversa ainda" : "Nada por aqui", "Toque em Nova para conversar com alguém, ou abra o chat de um grupo.", `<a class="btn sm" href="#/nova-conversa">Nova conversa</a>`)}</div>`,
    depois: () => api.assinarGeral(() => { if (location.hash === "#/mensagens") render(); }),
    acoes: { filtroMsg: (el) => { filtro = el.dataset.k; render(); } } };
}

export async function telaNovaConversa(_, q) {
  const eu = api.eu(); const termo = q.q || "";
  const pessoas = termo ? await api.buscarPessoas(termo) : await api.conexoes(eu.id, "seguindo");
  const meus = termo ? [] : await api.meusGrupos();
  return { nav: "mensagens", html: `${topo("Nova conversa", { voltar: "#/mensagens" })}
    <form class="pad" data-a="buscarPessoa" style="padding-bottom:10px"><input class="entrada" name="q" value="${esc(termo)}" placeholder="Buscar por nome ou @usuário" type="search" enterkeyhint="search" autofocus></form>
    <div class="sec"><h2>${termo ? "Resultados" : "Quem você segue"}</h2></div>
    <div class="cartao">${pessoas.map((p) => `<button class="linha" style="width:100%;text-align:left" data-a="abrir" data-id="${p.id}">${av(p, 46)}<span class="meio"><b>${esc(p.nome)}</b><small>@${esc(p.usuario)}</small></span>${icon("send")}</button>`).join("") || `<p class="dica" style="padding:16px">${termo ? "Ninguém encontrado." : "Você ainda não segue ninguém. Busque pelo nome."}</p>`}</div>
    ${meus.length ? `<div class="sec"><h2>Chats de grupo</h2></div><div class="cartao">${meus.map((g) => `<button class="linha" style="width:100%;text-align:left" data-a="abrirGrupo" data-id="${g.id}">${av({ nome: g.nome, avatar_url: g.capa_url }, 46, "quad")}<span class="meio"><b>${esc(g.nome)}</b><small>Chat do grupo</small></span>${icon("chat")}</button>`).join("")}</div>` : ""}`,
    acoes: {
      buscarPessoa: (f) => { location.hash = `#/nova-conversa?q=${encodeURIComponent(f.q.value.trim())}`; },
      abrir: async (el) => { el.disabled = true; location.hash = `#/chat/${await api.abrirDireta(el.dataset.id)}`; },
      abrirGrupo: async (el) => { const c = await api.conversaDoGrupo(el.dataset.id); if (c) location.hash = `#/chat/${c}`; },
    } };
}

function bolha(m, eu, grupo) {
  const minha = m.autor.id === eu.id;
  return `<div class="bol ${minha ? "eu" : ""}" data-msg="${m.id}">${!minha && grupo ? `<a href="#/perfil/${esc(m.autor.usuario || m.autor.id)}">${av(m.autor, 28)}</a>` : ""}
    <div class="b"${minha ? "" : ` data-a="menuMsg" data-id="${m.id}"`}>${m.oculto ? `<span class="dica">Ocultada pela moderação</span>` : ""}${!minha && grupo ? `<span class="nm">${esc(m.autor.nome.split(" ")[0])}</span>` : ""}${m.midia_url ? midiaHTML(m.midia_tipo, m.midia_url) : m.midia_tipo ? `<span class="dica">${m.midia_tipo === "audio" ? "🎤 Áudio" : "📎 Arquivo"}</span>` : ""}${m.texto ? `<div>${linkify(m.texto)}</div>` : ""}<span class="h">${hora(m.criado_em)}</span></div></div>`;
}
function listaHTML(ms, eu, grupo) {
  let dia = ""; return ms.map((m) => { const d = diaRotulo(m.criado_em); const sep = d !== dia ? `<div class="dia">${d}</div>` : ""; dia = d; return sep + bolha(m, eu, grupo); }).join("");
}

export async function telaChat({ id }) {
  const [c, ms] = await Promise.all([api.conversa(id), api.mensagens(id)]);
  if (!c) return { html: `${topo("Conversa", { voltar: "#/mensagens" })}${vazio("lock", "Conversa indisponível", "Você não participa desta conversa.")}` };
  const eu = api.eu(), grupo = c.tipo === "grupo"; let grav = null, timer = null;
  const linkTopo = grupo ? `#/grupo/${c.grupo_id}` : `#/perfil/${esc(c.outro?.usuario || c.outro?.id)}`;
  const rolarFim = () => requestAnimationFrame(() => window.scrollTo(0, document.body.scrollHeight));
  const adicionar = (m) => {
    if ($(`[data-msg="${m.id}"]`)) return; const ch = $("#chat"); if (!ch) return;
    const ult = $$(".dia", ch).pop()?.textContent; const d = diaRotulo(m.criado_em);
    ch.insertAdjacentHTML("beforeend", (ult !== d ? `<div class="dia">${d}</div>` : "") + bolha(m, eu, grupo)); rolarFim();
  };
  const enviar = async (dados, rotulo) => {
    const tmp = "tmp" + Date.now(); $("#chat").insertAdjacentHTML("beforeend", `<div class="bol eu enviando" data-tmp="${tmp}"><div class="b">${esc(rotulo)}<span class="h">enviando…</span></div></div>`); rolarFim();
    try { const m = await api.enviarMensagem(id, dados); $(`[data-tmp="${tmp}"]`)?.remove(); adicionar(m); }
    catch (e) { $(`[data-tmp="${tmp}"]`)?.remove(); toast(e.message || "Não foi possível enviar"); }
  };
  const compor = (gravando) => gravando
    ? `<button class="ibtn" type="button" data-a="cancelarAudio" aria-label="Cancelar gravação">${icon("trash")}</button><div class="gravando-info" id="gInfo">● Gravando 0:00</div><button class="ibtn gravando" type="button" data-a="audio" aria-label="Enviar áudio">${icon("send")}</button>`
    : `<label class="ibtn" for="anexo" aria-label="Enviar foto ou vídeo">${icon("camera")}</label><input id="anexo" type="file" accept="image/*,video/*" hidden>
       <textarea id="msg" name="texto" rows="1" maxlength="4000" placeholder="Mensagem" aria-label="Mensagem"></textarea>
       <button class="ibtn" type="button" data-a="audio" id="btnMic" aria-label="Gravar áudio">${icon("mic")}</button><button class="ibtn enviar oculto" type="submit" id="btnEnv" aria-label="Enviar">${icon("send")}</button>`;
  const ligarCompor = () => {
    const ta = $("#msg"); if (!ta) return;
    ta.addEventListener("input", () => { ta.style.height = "auto"; ta.style.height = Math.min(120, ta.scrollHeight) + "px"; const tem = !!ta.value.trim(); $("#btnEnv").classList.toggle("oculto", !tem); $("#btnMic").classList.toggle("oculto", tem); });
    ta.addEventListener("keydown", (e) => { if (e.key === "Enter" && !e.shiftKey && matchMedia("(pointer:fine)").matches) { e.preventDefault(); $("#compor").requestSubmit(); } });
    $("#anexo").addEventListener("change", async (e) => { const f = e.target.files[0]; e.target.value = ""; if (!f) return;
      try { const { tipo, blob } = await prepararArquivo(f); if (tipo === "audio") return enviar({ blob, tipo }, "🎤 Áudio"); enviar({ blob, tipo }, tipo === "video" ? "🎬 Vídeo" : "📷 Foto"); } catch (er) { toast(er.message); } });
  };
  return { nav: "mensagens", semBarra: true, html: `<header class="topo"><a class="ibtn liso" href="#/mensagens" data-voltar aria-label="Voltar">${icon("back")}</a>
      <a href="${linkTopo}" style="display:flex;align-items:center;gap:10px;flex:1;min-width:0">${av(c.foto, 40, grupo ? "quad" : "")}<span style="min-width:0;line-height:1.2"><b style="display:block;overflow:hidden;text-overflow:ellipsis;white-space:nowrap">${esc(c.titulo)}</b><small class="dica">${grupo ? `${c.membros.length} membros` : "@" + esc(c.outro?.usuario || "")}</small></span></a>${grupo ? "" : `<button class="ibtn liso" data-a="menuConv" aria-label="Mais opções">${icon("more")}</button>`}</header>
    <div class="chat" id="chat">${ms.length ? listaHTML(ms, eu, grupo) : `<p class="dica" style="text-align:center;margin:30px 0" id="semMsg">Diga oi! 👋</p>`}</div>
    <form class="compor" id="compor" data-a="enviarTexto">${compor(false)}</form>`,
    depois: () => {
      rolarFim(); ligarCompor(); api.marcarLida(id).then(atualizarBadges);
      const parar = api.assinarMensagens(id, (m) => { $("#semMsg")?.remove(); adicionar(m); if (m.autor.id !== eu.id) api.marcarLida(id).then(atualizarBadges); });
      return () => { parar(); grav?.cancelar(); clearInterval(timer); };
    },
    acoes: {
      menuMsg: (el, e) => {
        if (e?.target?.closest("video, a, .audio")) return;
        folhaOpcoes("Mensagem", [{ ic: "flag", t: "Denunciar mensagem", d: "A moderação vê só esta mensagem", f: () => denunciar("mensagem", el.dataset.id) }]);
      },
      menuConv: async () => { const p = await api.perfil(c.outro?.id); if (!p) return toast("Perfil indisponível"); menuPerfil(p); },
      enviarTexto: () => { const ta = $("#msg"), t = ta.value.trim(); if (!t) return; ta.value = ""; ta.dispatchEvent(new Event("input")); $("#semMsg")?.remove(); enviar({ texto: t }, t); ta.focus(); },
      audio: async () => {
        if (!grav) {
          try { grav = await criarGravador(); } catch (e) { toast(e.name === "NotAllowedError" ? "Permita o uso do microfone para gravar áudio." : e.message); return; }
          $("#compor").innerHTML = compor(true);
          timer = setInterval(() => { const g = $("#gInfo"); if (g) g.textContent = `● Gravando ${fmtDur(grav.segundos())}`; if (grav.segundos() > 300) $("[data-a=audio]")?.click(); }, 250);
        } else {
          clearInterval(timer); const blob = await grav.parar(); grav = null; $("#compor").innerHTML = compor(false); ligarCompor();
          if (blob.size < 500) return toast("Áudio muito curto"); $("#semMsg")?.remove(); enviar({ blob, tipo: "audio" }, "🎤 Áudio");
        }
      },
      cancelarAudio: () => { clearInterval(timer); grav?.cancelar(); grav = null; $("#compor").innerHTML = compor(false); ligarCompor(); },
    } };
}
