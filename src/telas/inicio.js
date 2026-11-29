// Início (feed cronológico), cartão de post, detalhe do post com comentários, player de áudio.
import { api } from "../api/index.js";
import { $, $$, icon, av, esc, tempo, linkify, midiaHTML, marca, vazio, toast, folhaOpcoes, folha, fmtDur, topo } from "../ui.js";
import { render, voltar } from "../main.js";
import { faixaClaroes } from "./claroes.js";
import { denunciar } from "./seguranca.js";
import { selo, enqueteHTML, botaoTextoHTML, cabecalhoCidade, carregarEscopo, escopoSalvo, salvarEscopo, trocarMinhaCidade } from "../v05.js";

let filtro = "tudo";
const carrossel = (p) => { const fotos = [p.midia_url, ...p.extras];
  return `<div class="post-m carrossel" data-n="${fotos.length}"><div class="car-trilho" data-car>${fotos.map((u, i) => `<img src="${esc(u)}" alt="${esc(p.legenda || "")} — foto ${i + 1}" loading="lazy">`).join("")}</div>
    <span class="car-cont">1/${fotos.length}</span><div class="car-pontos">${fotos.map((_, i) => `<i class="${i ? "" : "on"}"></i>`).join("")}</div></div>`; };
// carrossel: atualiza o contador e os pontinhos ao deslizar (vale para qualquer tela)
document.addEventListener("scroll", (e) => {
  const t = e.target; if (!t?.matches?.("[data-car]")) return;
  const i = Math.round(t.scrollLeft / t.clientWidth), box = t.parentElement, n = +box.dataset.n;
  box.querySelector(".car-cont").textContent = `${i + 1}/${n}`; box.querySelectorAll(".car-pontos i").forEach((d, k) => d.classList.toggle("on", k === i));
}, true);
export function postHTML(p, { detalhe = false, adm = false } = {}) {
  const eu = api.eu();
  return `<article class="post" data-post="${p.id}">
    <div class="post-h"><a href="#/perfil/${esc(p.autor.usuario || p.autor.id)}">${av(p.autor, 38)}</a>
      <div class="quem"><a href="#/perfil/${esc(p.autor.usuario || p.autor.id)}"><b>${esc(p.autor.nome)}</b>${selo(p.autor)}</a>
        <span>${p.grupo ? `<a class="grp" href="#/grupo/${p.grupo.id}">${esc(p.grupo.nome)}</a> · ` : ""}${tempo(p.criado_em)}${p.cidade_id && !p.grupo ? ` · <span class="cidade-tag" data-cid-tag="${p.cidade_id}"></span>` : ""}</span></div>
      <button class="ibtn liso" data-a="menuPost" data-id="${p.id}" data-meu="${p.autor.id === eu?.id ? 1 : ""}" data-adm="${adm || eu?.moderador ? 1 : ""}" aria-label="Mais opções">${icon("more")}</button></div>
    ${p.oculto ? `<p class="pad"><span class="tag alerta">${icon("eye")}Oculto pela moderação · só o autor e a moderação veem</span></p>` : ""}
    ${p.legenda ? `<p class="post-t">${linkify(p.legenda)}</p>` : ""}
    ${p.enquete ? enqueteHTML(p.id, p.enquete) : ""}
    ${p.extras?.length ? carrossel(p) : p.midia_url ? `<div class="post-m ${p.midia_tipo === "audio" ? "audio" : ""}">${midiaHTML(p.midia_tipo, p.midia_url, p.legenda)}</div>` : ""}
    ${botaoTextoHTML("post", p, p.autor.id === eu?.id)}
    ${p.marcados?.length ? `<p class="post-marc">${icon("marcado")}com ${p.marcados.map((m) => `<a href="#/perfil/${esc(m.usuario || m.id)}">${esc(m.nome.split(" ")[0])}</a>`).join(", ")}</p>` : ""}
    <div class="post-a">
      <button class="act ${p.curti ? "on" : ""}" data-a="curtir" data-id="${p.id}" aria-pressed="${p.curti}" aria-label="Curtir">${icon("heart")}<span>${p.curtidas}</span></button>
      ${detalhe ? `<span class="act">${icon("comment")}<span>${p.comentarios}</span></span>` : `<a class="act" href="#/post/${p.id}" aria-label="Comentários">${icon("comment")}<span>${p.comentarios}</span></a>`}
      <button class="act ${p.repostei ? "on rep" : ""}" data-a="repostar" data-id="${p.id}" aria-pressed="${!!p.repostei}" aria-label="Repostar">${icon("repost")}${p.reposts ? `<span>${p.reposts}</span>` : "<span></span>"}</button>
      <button class="act" data-a="compartilhar" data-id="${p.id}" aria-label="Compartilhar">${icon("send")}</button>
      <span class="cresce"></span>
      <button class="act ${p.salvei ? "on sal" : ""}" data-a="salvar" data-id="${p.id}" aria-pressed="${!!p.salvei}" aria-label="${p.salvei ? "Tirar dos salvos" : "Salvar"}">${icon("salvar")}</button>
    </div>
    ${!detalhe && p.comentarios ? `<a class="prevcom" href="#/post/${p.id}">Ver ${p.comentarios === 1 ? "1 comentário" : `os ${p.comentarios} comentários`}</a>` : ""}
  </article>`;
}

export async function telaInicio() {
  const escopo = filtro === "cidade" ? await carregarEscopo() : null;
  const [posts, cls] = await Promise.all([escopo ? api.feed({ escopo }).catch(() => []) : api.feed(), api.claroes().catch(() => [])]);
  const vis = posts.filter((p) => filtro === "tudo" || filtro === "cidade" || (filtro === "grupos" ? p.grupo : !p.grupo));
  const semCidade = escopo && escopo !== "brasil" && !api.eu()?.cidade_id;
  return { nav: "inicio", html: `<header class="topo topo-inicio">${marca()}<span class="cresce"></span>
      <a class="ibtn liso" href="#/lampejos" aria-label="Lampejos: vídeos curtos" data-lampejos>${icon("lampejo")}</a>
      <a class="ibtn liso" href="#/buscar" aria-label="Buscar pessoas">${icon("search")}</a>
      <a class="ibtn liso" href="#/notificacoes" aria-label="Notificações">${icon("bell")}<span class="badge" data-badge-notif hidden></span></a></header>
    ${api.eu()?.suspenso ? `<a class="pf-painel alerta" href="#/suspensa">${icon("shield")}<span><b>Sua conta está suspensa</b><small>Toque para entender e pedir revisão</small></span>${icon("chevright")}</a>` : ""}
    ${faixaClaroes(cls)}
    <div class="chips">${[["tudo", "Tudo", "star"], ["cidade", "Minha cidade", "pin"], ["grupos", "Meus grupos", "users"], ["amigos", "Quem eu sigo", "link"]].map(([k, l, ic]) => `<button class="chip ${filtro === k ? "on" : ""}" data-a="filtro" data-k="${k}">${icon(ic)}${l}</button>`).join("")}</div>
    ${escopo ? await cabecalhoCidade(escopo) : ""}
    <div id="lista">${vis.map((p) => postHTML(p)).join("") || (semCidade ? "" : escopo ? vazio("pin", escopo === "cidade" ? "Nada na sua cidade ainda" : escopo === "regiao" ? "Nada na sua região ainda" : "Nenhum post com cidade ainda", "Posts públicos marcados com cidade aparecem aqui, do mais novo para o mais antigo. Que tal postar o primeiro?", `<a class="btn sm" href="#/postar?tipo=texto">Postar</a>`) : vazio("users", "Seu Início está vazio", "Siga pessoas ou entre em grupos para ver os posts delas aqui, do mais novo para o mais antigo.", `<a class="btn sm" href="#/buscar">Encontrar pessoas</a> <a class="btn sm suave" href="#/grupos">Ver grupos</a>`))}</div>
    ${posts.length >= 15 ? `<div class="pad" style="padding-bottom:20px"><button class="btn suave bloco" data-a="maisFeed" data-antes="${posts[posts.length - 1].criado_em}">Carregar mais</button></div>` : vis.length ? `<div class="fim">${folha()}<b>Você está em dia.</b><br>Mais recentes primeiro, sem algoritmo escolhendo por você.</div>` : ""}`,
    acoes: {
      filtro: (el) => { filtro = el.dataset.k; render(); },
      escopo: async (el) => { await salvarEscopo(el.dataset.k); render(); },
      minhaCidade: async (el, e) => { e?.preventDefault?.(); if (await trocarMinhaCidade()) render(); },
      maisFeed: async (el) => {
        el.classList.add("carregando"); const mais = await api.feed({ antes: el.dataset.antes, escopo: filtro === "cidade" ? escopoSalvo() : null });
        $("#lista").insertAdjacentHTML("beforeend", mais.filter((p) => filtro === "tudo" || filtro === "cidade" || (filtro === "grupos" ? p.grupo : !p.grupo)).map((p) => postHTML(p)).join(""));
        if (mais.length < 15) el.parentElement.outerHTML = `<div class="fim">${folha()}<b>Isso é tudo.</b></div>`; else { el.dataset.antes = mais[mais.length - 1].criado_em; el.classList.remove("carregando"); }
      },
    } };
}

export async function telaPost({ id }) {
  const [p, coms] = await Promise.all([api.post(id), api.comentarios(id)]);
  if (!p) return { html: `${topo("Post", { voltar: "#/inicio" })}${vazio("shield", "Post indisponível", "Ele foi apagado ou você não tem acesso.")}` };
  const eu = api.eu(); const adm = p.grupo ? (await api.grupo(p.grupo.id).catch(() => null))?.papel === "admin" : false;
  return { nav: "inicio", semBarra: true, html: `${topo("Post", { voltar: "#/inicio" })}${postHTML(p, { detalhe: true, adm })}
    <div class="sec"><h2>Comentários (${coms.length})</h2></div>
    <div id="coms">${coms.map((c) => `<div class="linha" style="align-items:flex-start;min-height:0">${av(c.autor, 34)}<div class="meio"><div style="background:var(--card);border-radius:16px;padding:8px 12px;box-shadow:var(--sombra)"><b style="font-size:13.5px">${esc(c.autor.nome)}${selo(c.autor)}</b><div style="white-space:pre-wrap;word-break:break-word">${linkify(c.texto)}</div></div>
      <small style="margin-top:4px">${tempo(c.criado_em)}${c.oculto ? " · oculto pela moderação" : ""} · <a data-a="menuCom" data-id="${c.id}" data-meu="${c.autor.id === eu?.id ? 1 : ""}" href="#" aria-label="Opções do comentário">mais</a></small></div></div>`).join("") || `<p class="dica pad" style="padding-bottom:12px">Seja a primeira pessoa a comentar.</p>`}</div>
    <form class="compor" data-a="comentar">${av(eu, 38)}<textarea id="cmt" name="texto" rows="1" maxlength="1000" placeholder="Escreva um comentário…" aria-label="Comentário"></textarea>
      <button class="ibtn enviar" type="submit" aria-label="Enviar comentário">${icon("send")}</button></form>`,
    acoes: {
      comentar: async (f) => { const t = f.texto.value.trim(); if (!t) return; f.querySelector("button").disabled = true; await api.comentar(id, t); render(); },
      menuCom: (el) => {
        const cid = el.dataset.id, pode = el.dataset.meu || p.autor.id === eu?.id || eu?.moderador || adm, itens = [];
        if (pode) itens.push({ ic: "trash", t: "Apagar comentário", f: async () => { await api.apagarComentario(cid); toast("Comentário apagado"); render(); } });
        if (!el.dataset.meu) itens.push({ ic: "flag", t: "Denunciar comentário", d: "A moderação vai analisar", f: () => denunciar("comentario", cid) });
        folhaOpcoes("Comentário", itens);
      },
    } };
}

// ---------- ações dos posts (valem em qualquer tela que mostra posts) ----------
export const acoes = {
  curtir: async (el) => {
    const on = !el.classList.contains("on"), n = el.querySelector("span");
    el.classList.toggle("on", on); el.setAttribute("aria-pressed", on); n.textContent = +n.textContent + (on ? 1 : -1);
    try { await api.curtir(el.dataset.id, on); } catch (e) { el.classList.toggle("on", !on); n.textContent = +n.textContent + (on ? -1 : 1); throw e; }
  },
  salvar: async (el) => {
    const on = !el.classList.contains("on"); el.classList.toggle("on", on); el.classList.toggle("sal", on); el.setAttribute("aria-pressed", on);
    try { await api.salvarPost(el.dataset.id, on); toast(on ? "Salvo · veja em Perfil › Salvos" : "Tirado dos salvos"); } catch (e) { el.classList.toggle("on", !on); el.classList.toggle("sal", !on); throw e; }
  },
  repostar: async (el) => {
    const on = !el.classList.contains("on"), n = el.querySelector("span"); el.classList.toggle("on", on); el.classList.toggle("rep", on);
    const v = Math.max(0, (+n.textContent || 0) + (on ? 1 : -1)); n.textContent = v || "";
    try { await api.repostar(el.dataset.id, on); toast(on ? "Repostado no seu perfil" : "Repostagem desfeita"); } catch (e) { el.classList.toggle("on", !on); el.classList.toggle("rep", !on); n.textContent = (+n.textContent || 0) + (on ? -1 : 1) || ""; throw e; }
  },
  compartilhar: async (el) => {
    const url = `${location.origin}${location.pathname}#/post/${el.dataset.id}`;
    if (navigator.share) { try { await navigator.share({ title: "Clareira", url }); return; } catch { return; } }
    try { await navigator.clipboard.writeText(url); toast("Link copiado"); } catch { toast(url); }
  },
  menuPost: (el) => {
    const id = el.dataset.id, itens = [{ ic: "link", t: "Copiar link", f: () => acoes.compartilhar(el) }];
    if (el.dataset.meu || el.dataset.adm) itens.push({ ic: "trash", t: el.dataset.meu ? "Apagar post" : "Apagar post (admin)", d: "Não dá para desfazer", f: async () => { if (!confirm("Apagar este post?")) return; await api.apagarPost(id); toast("Post apagado"); $(`[data-post="${id}"]`)?.remove(); if (location.hash.startsWith("#/post/")) voltar(); } });
    if (!el.dataset.meu) itens.push({ ic: "flag", t: "Denunciar post", d: "A moderação vai analisar", f: () => denunciar("post", id) });
    folhaOpcoes("Post", itens);
  },
  tocarAudio: (el) => {
    const box = el.closest(".audio"); let a = box._a;
    if (!a) {
      a = box._a = new Audio(box.dataset.audio); a.preload = "metadata";
      if (box.classList.contains("com-vel")) { const v = +(box.dataset.v || localStorage.getItem("clareira-vel-audio") || 1); box.dataset.v = v; a.playbackRate = v; const b = box.querySelector(".vel"); if (b) b.textContent = `${v}×`; }
      const barras = $$(".onda i", box), t = $(".t", box);
      a.addEventListener("loadedmetadata", () => { if (isFinite(a.duration)) t.textContent = fmtDur(a.duration); });
      a.addEventListener("play", () => { if (box.dataset.v) a.playbackRate = +box.dataset.v; });
      a.addEventListener("timeupdate", () => { const f = a.duration && isFinite(a.duration) ? a.currentTime / a.duration : 0; barras.forEach((b, i) => b.classList.toggle("ok", i / barras.length < f)); t.textContent = fmtDur(a.currentTime); });
      a.addEventListener("ended", () => { el.innerHTML = icon("play"); barras.forEach((b) => b.classList.remove("ok")); });
      a.addEventListener("pause", () => (el.innerHTML = icon("play"))); a.addEventListener("play", () => (el.innerHTML = icon("pause")));
    }
    $$(".audio").forEach((o) => { if (o !== box && o._a && !o._a.paused) o._a.pause(); });
    if (a.paused) a.play().catch(() => toast("Não foi possível tocar este áudio")); else a.pause();
  },
  velAudio: (el) => {
    const box = el.closest(".audio"); const v = { "1": 1.5, "1.5": 2, "2": 1 }[box.dataset.v || "1"]; box.dataset.v = v; el.textContent = `${v}×`;
    localStorage.setItem("clareira-vel-audio", v); if (box._a) box._a.playbackRate = v;
  },
  pularAudio: (el, e) => { const box = el.closest(".audio"), a = box._a; if (!a || !a.duration || !isFinite(a.duration)) return; const r = el.getBoundingClientRect(); a.currentTime = ((e.clientX - r.left) / r.width) * a.duration; },
};
