// Encontros: agenda de eventos (criar, confirmar presença, comentar, lembrete).
import { api } from "../api/index.js";
import { selo, campoCidadeHTML, preencherCampos, trocarMinhaCidade } from "../v05.js";
import { cidadePorId } from "../cidades.js";
import { $, icon, av, esc, tempo, toast, topo, vazio, linkify, folhaOpcoes } from "../ui.js";
import { render, voltar, trocar } from "../main.js";
import { prepararFoto } from "../midia.js";

let filtro = "proximos", cidade = localStorage.getItem("clareira-enc-cidade") || "", escopo = localStorage.getItem("clareira-enc-escopo") || "brasil";
const MESES = ["JAN", "FEV", "MAR", "ABR", "MAI", "JUN", "JUL", "AGO", "SET", "OUT", "NOV", "DEZ"];
const hhmm = (iso) => new Date(iso).toLocaleTimeString("pt-BR", { hour: "2-digit", minute: "2-digit" });
export const quando = (e) => {
  const d = new Date(e.inicio), h = new Date(), am = new Date(); am.setDate(h.getDate() + 1);
  const dia = d.toDateString() === h.toDateString() ? "Hoje" : d.toDateString() === am.toDateString() ? "Amanhã" : d.toLocaleDateString("pt-BR", { weekday: "long", day: "numeric", month: "long" });
  return `${dia.charAt(0).toUpperCase() + dia.slice(1)} · ${hhmm(e.inicio)}${e.fim ? ` – ${hhmm(e.fim)}` : ""}`;
};
const caixaData = (iso) => { const d = new Date(iso); return `<span class="enc-data"><small>${MESES[d.getMonth()]}</small><b>${d.getDate()}</b></span>`; };
export const cartaoEncontro = (e) => `<a class="enc" href="#/encontro/${e.id}">
  ${e.capa_url ? `<img class="enc-capa" src="${esc(e.capa_url)}" alt="" loading="lazy">` : ""}
  <div class="enc-corpo">${caixaData(e.inicio)}<div class="enc-txt"><b>${esc(e.titulo)}</b><small>${esc(quando(e))}</small>
    <small>${icon(e.link && !e.local ? "globe" : "pin")}${esc(e.local || "On-line")}${e.cidade_id ? ` · <span data-cid-tag="${e.cidade_id}" data-sem-icone></span>` : e.cidade ? ` · ${esc(e.cidade)}` : ""}${e.grupo ? ` · ${esc(e.grupo.nome)}` : ""}</small>
    <small class="enc-quem">${e.cancelado ? `<span class="tag alerta">Cancelado</span>` : `${e.vou} ${e.vou === 1 ? "vai" : "vão"}${e.talvez ? ` · ${e.talvez} talvez` : ""}`}${e.minha ? ` · <b class="azul">${e.minha === "vou" ? "Você vai" : "Você: talvez"}</b>` : ""}</small></div></div></a>`;

export async function telaEncontros(_, q) {
  if (q.f) filtro = q.f;
  const semCidade = !api.eu()?.cidade_id; if (semCidade && escopo !== "brasil") escopo = "brasil";
  const lista = await api.encontros({ filtro, cidade: filtro === "proximos" && escopo === "brasil" ? cidade : null, escopo: filtro === "proximos" ? escopo : null });
  return { nav: "grupos", html: `${topo("Encontros", { voltar: "#/grupos", acoes: `<a class="btn sm" href="#/novo-encontro">${icon("plus")}Criar</a>` })}
    <div class="chips">${[["proximos", "Próximos", "calendario"], ["vou", "Vou", "check"], ["meus", "Criados por mim", "star"]].map(([k, l, ic]) => `<button class="chip ${filtro === k ? "on" : ""}" data-a="filtro" data-k="${k}">${icon(ic)}${l}</button>`).join("")}</div>
    ${filtro === "proximos" ? `<div class="pad" style="padding-bottom:8px"><div class="seg seg-escopo" role="radiogroup" aria-label="Alcance">${[["cidade", "Minha cidade"], ["regiao", "Região"], ["brasil", "Brasil"]].map(([k, l]) => `<button role="radio" class="${escopo === k ? "on" : ""}" aria-checked="${escopo === k}" data-a="escopoEnc" data-k="${k}">${l}</button>`).join("")}</div></div>
      ${escopo === "brasil" ? `<form class="pad" data-a="cidade" style="padding-bottom:8px"><input class="entrada" name="c" value="${esc(cidade)}" placeholder="Filtrar por cidade (ex.: Recife)" type="search" enterkeyhint="search"></form>` : ""}` : ""}
    <div class="enc-lista">${lista.map(cartaoEncontro).join("") || vazio("calendario", filtro === "vou" ? "Nenhum encontro marcado" : filtro === "meus" ? "Você ainda não criou encontros" : "Nenhum encontro por perto", filtro === "proximos" ? "Crie um piquenique, uma trilha, um sarau… e chame quem você segue ou o seu grupo." : "Toque em Vou ou Talvez num encontro para ele aparecer aqui.", `<a class="btn sm" href="#/novo-encontro">${icon("plus")}Criar encontro</a>`)}</div>`,
    acoes: {
      filtro: (el) => { filtro = el.dataset.k; render(); },
      cidade: (f) => { cidade = f.c.value.trim(); localStorage.setItem("clareira-enc-cidade", cidade); render(); },
      escopoEnc: async (el) => { if (el.dataset.k !== "brasil" && !api.eu()?.cidade_id) { if (!(await trocarMinhaCidade())) return; } escopo = el.dataset.k; localStorage.setItem("clareira-enc-escopo", escopo); render(); },
    } };
}

export async function telaEncontro({ id }) {
  const [e, coms] = await Promise.all([api.encontro(id), api.comentariosEncontro(id)]);
  if (!e) return { html: `${topo("Encontro", { voltar: "#/encontros" })}${vazio("calendario", "Encontro indisponível", "Ele foi apagado ou você não tem acesso.")}` };
  const eu = api.eu(); const vao = e.pessoas.filter((x) => x.resposta === "vou"), talvez = e.pessoas.filter((x) => x.resposta === "talvez");
  const mapa = e.local ? `https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(e.local + (e.cidade ? ", " + e.cidade : ""))}` : null;
  return { nav: "grupos", semBarra: true, html: `${topo("Encontro", { voltar: "#/encontros", acoes: `<button class="ibtn liso" data-a="encMenu" aria-label="Opções">${icon("more")}</button>` })}
    ${e.capa_url ? `<img class="enc-capa grande" src="${esc(e.capa_url)}" alt="">` : ""}
    <section class="enc-det">
      ${e.cancelado ? `<span class="tag alerta">Este encontro foi cancelado</span>` : ""}
      <h2>${esc(e.titulo)}</h2>
      <div class="enc-info">${icon("calendario")}<span><b>${esc(quando(e))}</b><small>${tempoAte(e.inicio)}</small></span></div>
      ${e.local ? `<a class="enc-info" href="${mapa}" target="_blank" rel="noopener">${icon("pin")}<span><b>${esc(e.local)}</b><small>${esc(e.cidade || "")}${e.cidade ? " · " : ""}abrir no mapa</small></span></a>` : ""}
      ${e.link ? `<a class="enc-info" href="${esc(e.link)}" target="_blank" rel="noopener noreferrer">${icon("globe")}<span><b>Link do encontro</b><small>${esc(e.link.replace(/^https?:\/\//, "").slice(0, 40))}</small></span></a>` : ""}
      ${e.grupo ? `<a class="enc-info" href="#/grupo/${e.grupo.id}">${icon("users")}<span><b>${esc(e.grupo.nome)}</b><small>Encontro do grupo</small></span></a>` : ""}
      <a class="enc-info" href="#/perfil/${esc(e.autor.usuario || e.autor.id)}">${av(e.autor, 28)}<span><b>${esc(e.autor.nome)}${selo(e.autor)}</b><small>Quem organiza</small></span></a>
      ${e.descricao ? `<p class="enc-desc">${linkify(e.descricao)}</p>` : ""}
      ${e.cancelado ? "" : `<div class="seg rsvp" role="radiogroup" aria-label="Você vai?">${[["vou", "Vou", "check"], ["talvez", "Talvez", "star"], ["", "Não vou", "close"]].map(([k, l, ic]) => `<button role="radio" class="${(e.minha || "") === k ? "on" : ""}" aria-checked="${(e.minha || "") === k}" data-a="rsvp" data-k="${k}">${icon(ic)}${l}</button>`).join("")}</div>
      <div class="pf-acoes"><button class="btn suave" data-a="agenda">${icon("calendario")}Pôr na agenda</button><button class="btn suave" data-a="compartilhar">${icon("send")}Convidar</button></div>`}
    </section>
    <div class="sec"><h2>Quem vai · ${vao.length}${talvez.length ? ` <small class="dica">(+${talvez.length} talvez)</small>` : ""}</h2></div>
    ${e.pessoas.length ? `<div class="enc-pessoas">${[...vao, ...talvez].slice(0, 30).map((x) => `<a href="#/perfil/${esc(x.usuario || x.id)}" title="${esc(x.nome)}">${av(x, 44)}<small>${esc(x.nome.split(" ")[0])}${x.resposta === "talvez" ? "?" : ""}</small></a>`).join("")}</div>` : `<p class="dica pad">Ninguém confirmou ainda.</p>`}
    <div class="sec"><h2>Conversa do encontro (${coms.length})</h2></div>
    <div id="coms">${coms.map((c) => `<div class="linha" style="align-items:flex-start;min-height:0">${av(c.autor, 34)}<div class="meio"><div class="balao-com"><b>${esc(c.autor.nome)}</b><div>${linkify(c.texto)}</div></div>
      <small style="margin-top:4px">${tempo(c.criado_em)}${c.autor.id === eu.id || e.podeEditar ? ` · <a href="#" data-a="apagarCom" data-id="${c.id}">apagar</a>` : ""}</small></div></div>`).join("") || `<p class="dica pad" style="padding-bottom:12px">Combine carona, o que levar, ponto de encontro…</p>`}</div>
    <form class="compor" data-a="comentar">${av(eu, 38)}<textarea name="texto" rows="1" maxlength="1000" placeholder="Escreva na conversa…" aria-label="Mensagem"></textarea>
      <button class="ibtn enviar" type="submit" aria-label="Enviar">${icon("send")}</button></form>`,
    acoes: {
      rsvp: async (el) => { await api.responderEncontro(id, el.dataset.k || null); toast(el.dataset.k === "vou" ? "Presença confirmada! Lembramos você um dia antes." : el.dataset.k ? "Marcado como talvez" : "Tudo bem, fica pra próxima"); render(); },
      comentar: async (f) => { const t = f.texto.value.trim(); if (!t) return; f.querySelector("button").disabled = true; await api.comentarEncontro(id, t); render(); },
      apagarCom: async (el) => { await api.apagarComentarioEncontro(el.dataset.id); render(); },
      compartilhar: async () => {
        const url = `${location.origin}${location.pathname}#/encontro/${id}`, texto = `${e.titulo} — ${quando(e)}${e.local ? ` · ${e.local}` : ""}`;
        if (navigator.share) { try { await navigator.share({ title: e.titulo, text: texto, url }); } catch { /* cancelou */ } return; }
        try { await navigator.clipboard.writeText(`${texto}\n${url}`); toast("Convite copiado"); } catch { toast(url); }
      },
      agenda: () => baixarIcs(e),
      encMenu: () => folhaOpcoes(e.titulo, e.podeEditar ? [
        { ic: e.cancelado ? "check" : "close", t: e.cancelado ? "Reabrir encontro" : "Cancelar encontro", d: "Quem confirmou vê o aviso", f: async () => { await api.editarEncontro(id, { cancelado: !e.cancelado }); render(); } },
        { ic: "trash", t: "Apagar encontro", d: "Some para todo mundo", f: async () => { if (!confirm("Apagar este encontro?")) return; await api.apagarEncontro(id); toast("Encontro apagado"); voltar("#/encontros"); } },
      ] : [{ ic: "send", t: "Convidar", f: () => $("[data-a=compartilhar]")?.click() }]),
    } };
}
const tempoAte = (iso) => { const m = Math.round((new Date(iso) - Date.now()) / 60000); if (m < 0) return "Já começou"; if (m < 60) return `Começa em ${m} min`; if (m < 1440) return `Começa em ${Math.round(m / 60)} h`; return `Faltam ${Math.round(m / 1440)} dias`; };
function baixarIcs(e) {
  const f = (iso) => new Date(iso).toISOString().replace(/[-:]/g, "").replace(/\.\d+/, "");
  const fim = e.fim || new Date(new Date(e.inicio).getTime() + 2 * 36e5).toISOString();
  const ics = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Clareira//PT-BR", "BEGIN:VEVENT", `UID:${e.id}@clareira`, `DTSTAMP:${f(new Date().toISOString())}`, `DTSTART:${f(e.inicio)}`, `DTEND:${f(fim)}`,
    `SUMMARY:${e.titulo.replace(/[,;]/g, " ")}`, `LOCATION:${(e.local || e.link || "").replace(/[,;]/g, " ")}`, `DESCRIPTION:${(e.descricao || "").replace(/\n/g, "\\n").replace(/[,;]/g, " ")}`, "BEGIN:VALARM", "TRIGGER:-PT2H", "ACTION:DISPLAY", "DESCRIPTION:Encontro", "END:VALARM", "END:VEVENT", "END:VCALENDAR"].join("\r\n");
  const a = document.createElement("a"); a.href = URL.createObjectURL(new Blob([ics], { type: "text/calendar" })); a.download = "encontro.ics"; a.click(); toast("Abra o arquivo para pôr na agenda do celular");
}

export async function telaNovoEncontro(_, q) {
  const meus = await api.meusGrupos(); let capa = null;
  const am = new Date(); am.setDate(am.getDate() + 1);
  return { nav: "grupos", semBarra: true, html: `${topo("Novo encontro", { voltar: q.grupo ? `#/grupo/${q.grupo}` : "#/encontros" })}
    <form class="form" data-a="criar">
      <label class="capa-esc" for="encCapa" id="encCapaBox">${icon("image")}<span>Foto de capa (opcional)</span></label><input id="encCapa" type="file" accept="image/*" hidden>
      <label class="campo"><span>Nome do encontro</span><input class="entrada" name="titulo" maxlength="80" required placeholder="Ex.: Piquenique no parque"></label>
      <div class="lado"><label class="campo"><span>Dia</span><input class="entrada" type="date" name="dia" value="${am.toISOString().slice(0, 10)}" min="${new Date().toISOString().slice(0, 10)}" required></label>
        <label class="campo"><span>Começa</span><input class="entrada" type="time" name="ini" value="15:00" required></label><label class="campo"><span>Termina</span><input class="entrada" type="time" name="fim"></label></div>
      <label class="campo"><span>Lugar</span><input class="entrada" name="local" maxlength="120" placeholder="Endereço ou ponto de encontro"></label>
      ${campoCidadeHTML({ id: api.eu()?.cidade_id, rotulo: "Cidade", vazio: "Sem cidade", nenhuma: "Não marcar cidade (ex.: on-line)" })}
      <label class="campo"><span>Link (se for on-line)</span><input class="entrada" name="link" inputmode="url" maxlength="300" placeholder="https://"></label>
      <label class="campo"><span>Detalhes</span><textarea class="entrada" name="descricao" maxlength="1000" rows="3" placeholder="O que levar, como chegar, para quem é…"></textarea></label>
      <label class="campo"><span>Quem pode ver</span><select class="entrada" name="grupo"><option value="">Quem me segue (ou todos, se minha conta é pública)</option>${meus.map((g) => `<option value="${g.id}" ${q.grupo === g.id ? "selected" : ""}>Grupo: ${esc(g.nome)}</option>`).join("")}</select></label>
      <p class="erro" role="alert"></p>
      <button class="btn bloco" type="submit">${icon("calendario")}Criar encontro</button>
    </form>`,
    depois: (t) => { preencherCampos(t); $("#encCapa", t).addEventListener("change", async (ev) => { const f = ev.target.files[0]; if (!f) return; capa = await prepararFoto(f, 1280); $("#encCapaBox", t).innerHTML = `<img src="${URL.createObjectURL(capa)}" alt="">`; }); },
    acoes: { criar: async (f) => {
      const err = f.querySelector(".erro"), b = f.querySelector("button[type=submit]"); err.textContent = "";
      const inicio = new Date(`${f.dia.value}T${f.ini.value}`); let fim = f.fim.value ? new Date(`${f.dia.value}T${f.fim.value}`) : null; if (fim && fim < inicio) fim = new Date(fim.getTime() + 864e5);
      if (f.titulo.value.trim().length < 3) { err.textContent = "Dê um nome com pelo menos 3 letras."; return; }
      if (isNaN(inicio)) { err.textContent = "Escolha o dia e a hora."; return; }
      if (inicio < new Date(Date.now() - 6e4)) { err.textContent = "Esse horário já passou."; return; }
      if (!f.local.value.trim() && !f.link.value.trim()) { err.textContent = "Diga onde vai ser (ou cole o link, se for on-line)."; return; }
      if (f.link.value.trim() && !/^https?:\/\//i.test(f.link.value.trim())) { err.textContent = "O link precisa começar com https://"; return; }
      b.classList.add("carregando");
      try {
        const id = await api.criarEncontro({ titulo: f.titulo.value.trim(), descricao: f.descricao.value.trim(), inicio: inicio.toISOString(), fim: fim?.toISOString() || null, local: f.local.value.trim(), cidade: (await cidadePorId(+f.cidade_id.value).catch(() => null))?.nome || "", cidadeId: +f.cidade_id.value || null, link: f.link.value.trim(), grupoId: f.grupo.value || null, capa });
        toast("Encontro criado! Você já está na lista."); trocar(`#/encontro/${id}`);
      } catch (e) { err.textContent = e.message; b.classList.remove("carregando"); }
    } } };
}
