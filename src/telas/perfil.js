// Perfil (o seu e o dos outros), seguidores/seguindo e editar perfil.
import { api } from "../api/index.js";
import { lerMeta } from "./clarao-editor.js";
import { selo, campoCidadeHTML, preencherCampos } from "../v05.js";
import { $, $$, icon, av, esc, toast, topo, vazio, linkify, tempo, folhaOpcoes, fecharFolha } from "../ui.js";
import { render, voltar } from "../main.js";
import { confirmarSair } from "./configuracoes.js";
import { prepararFoto } from "../midia.js";
import { menuPerfil } from "./seguranca.js";
import { modoSensivel } from "../v06.js";

const celula = (p) => `<a href="${p.lampejo ? `#/lampejos?id=${p.id}` : `#/post/${p.id}`}" aria-label="Abrir post"${p.sensivel && (p.autor?.id || p.autor) !== api.eu()?.id && modoSensivel() !== "mostrar" ? ' class="sens"' : ""}>${p._fixo ? `<span class="fixo" title="Fixado">${icon("pin")}</span>` : ""}${p.extras?.length ? `<span class="tipo multi">${icon("grade")}</span>` : ""}${p.midia_tipo === "foto" ? `<img src="${esc(p.midia_url)}" alt="" loading="lazy">`
  : p.midia_tipo === "video" ? `<video src="${esc(p.midia_url)}#t=0.5" muted playsinline preload="metadata"></video><span class="tipo">${icon("play")}</span>`
  : p.midia_tipo === "audio" ? `<span style="display:grid;justify-items:center;gap:4px;color:var(--azul)">${icon("mic")}<small class="dica">${esc((p.legenda || "Áudio").slice(0, 30))}</small></span>`
  : `<span class="txt">${esc(p.legenda.slice(0, 90))}</span>`}</a>`;

const ABAS = [["posts", "grade", "Posts"], ["lampejos", "lampejo", "Lampejos"], ["repostados", "repost", "Repostados"], ["marcados", "marcado", "Marcados"], ["sobre", "info", "Sobre"]];
let verSugestoes = true; const dispensadas = new Set(JSON.parse(localStorage.getItem("clareira-sug-fora") || "[]"));
const hostDe = (u) => { try { return new URL(/^https?:/i.test(u) ? u : "https://" + u).host.replace(/^www\./, ""); } catch { return u; } };
const linkSite = (u) => (/^https?:/i.test(u) ? u : "https://" + u);

async function itensDaAba(p, aba) {
  if (aba === "lampejos") return api.lampejos({ autor: p.id });
  if (aba === "repostados") return api.feed({ repostou: p.id });
  if (aba === "marcados") return api.feed({ marcado: p.id });
  if (aba === "salvos") return api.feed({ salvos: true });
  if (aba === "sobre") return [];
  // fixados (até 3) primeiro, com o alfinete
  const [fix, todos] = await Promise.all([api.fixados ? api.fixados(p.id).catch(() => []) : [], api.feed({ autor: p.id })]);
  const ids = new Set(fix.map((x) => x.id)); return [...fix.map((x) => ({ ...x, _fixo: true })), ...todos.filter((x) => !ids.has(x.id))];
}
const cartaoSug = (x) => `<div class="sug" data-sug="${x.id}"><button class="sug-x" data-a="dispensar" data-id="${x.id}" aria-label="Dispensar">${icon("close")}</button>
  <a href="#/perfil/${esc(x.usuario || x.id)}">${av(x, 64)}</a><b>${esc(x.nome)}</b><small>${esc(x.motivo || "Sugestões para você")}</small>
  <button class="btn sm bloco" data-a="seguirLinha" data-id="${x.id}">Seguir</button></div>`;

export async function telaPerfil({ u } = {}, q = {}) {
  const eu = api.eu(); const chave = u || eu.id;
  const p = await api.perfil(chave);
  if (!p) return { html: `${topo("Perfil", { voltar: "#/inicio" })}${vazio("user", "Perfil indisponível", "Ele não existe, foi suspenso ou não está disponível para você.")}` };
  const meu = p.id === eu.id; const un = esc(p.usuario || p.id);
  const aba = (meu ? [...ABAS, ["salvos"]] : ABAS).some(([k]) => k === q.aba) ? q.aba : "posts";
  const pode = p.podeVer && !p.bloqueei;
  const [itens, destaques, sugs, painel, claroes, conexao, melhores] = await Promise.all([
    pode ? itensDaAba(p, aba) : [], pode ? api.destaques(p.id).catch(() => []) : [],
    verSugestoes ? api.sugestoes().catch(() => []) : [], meu ? api.painel().catch(() => null) : null, meu ? api.claroes().catch(() => []) : [],
    meu || p.bloqueei ? null : api.conexaoCom?.(p.id).catch(() => null), meu ? [] : api.melhoresAmigos?.().catch(() => []) || []]);
  p.conexao = conexao; p.melhorAmigo = (melhores || []).some((x) => x.id === p.id);
  if (!meu) api.registrarVisita(p.id).catch(() => {});
  const temClarao = claroes.some((g) => g.autor.id === p.id);
  const links = [p.whatsapp && `<a class="chip-link" href="https://wa.me/${esc(p.whatsapp)}" target="_blank" rel="noopener">${icon("whats")}WhatsApp</a>`, p.site && `<a class="chip-link" href="${esc(linkSite(p.site))}" target="_blank" rel="noopener noreferrer">${icon("link")}${esc(hostDe(p.site))}</a>`].filter(Boolean);
  const sugVis = sugs.filter((x) => !dispensadas.has(x.id) && x.id !== p.id).slice(0, 10);
  const nota = meu ? p.nota || "" : p.nota;
  const botaoSeguir = p.sigo ? `<button class="btn suave" data-a="seguir" data-on="1">Seguindo${icon("chevdown")}</button>`
    : p.pedidoEnviado ? `<button class="btn suave" data-a="cancelarPedido">Solicitado</button>`
    : `<button class="btn" data-a="seguir">${p.meSegue ? "Seguir de volta" : "Seguir"}</button>`;
  const conteudoAba = (aba, itens) => `${p.bloqueei ? vazio("ban", "Você bloqueou esta pessoa", "Ela não vê seu perfil nem seus posts e não consegue te mandar mensagem. Ela não é avisada.")
      : !p.podeVer ? `<div class="vazio privada">${icon("lock")}<b>Esta conta é privada</b><p>Siga para ver as fotos, vídeos e Lampejos de ${esc(p.nome.split(" ")[0])}.</p></div>`
      : aba === "sobre" ? sobreHTML(p, meu)
      : itens.length ? `<div class="grade ${aba === "lampejos" ? "alta" : ""}">${itens.map(celula).join("")}</div>`
      : vazio(ABAS.find(([k]) => k === aba)?.[1] || "salvar", ...{
        posts: [meu ? "Seu primeiro post" : "Nenhum post ainda", meu ? "Toque no + para postar uma foto, vídeo ou áudio." : "Quando postar, aparece aqui."],
        lampejos: ["Nenhum Lampejo", meu ? "Grave um vídeo curto de até 60 segundos." : "Os vídeos curtos aparecem aqui."],
        repostados: ["Nada repostado", meu ? "Toque em repostar num post para guardar aqui e mostrar a quem te segue." : "Os posts que repostar aparecem aqui."],
        marcados: ["Nenhuma marcação", meu ? "Quando marcarem você numa foto, ela aparece aqui." : "Fotos em que marcaram esta pessoa aparecem aqui."],
        salvos: ["Nada salvo ainda", "Toque no marcador de um post para guardar aqui. Só você vê."] }[aba])}`;
  const cab = `<header class="topo topo-perfil">
      ${meu ? `<button class="ibtn liso" data-a="criar" aria-label="Criar">${icon("plus")}</button>` : `<a class="ibtn liso" href="#/inicio" data-voltar aria-label="Voltar">${icon("back")}</a>`}
      <button class="perfil-nome" data-a="${meu ? "menuConta" : "nada"}">${p.privado ? icon("lock") : ""}<b>${esc(p.usuario)}</b>${meu ? icon("chevdown") : ""}</button>
      <span class="cresce"></span>
      ${meu ? `<a class="ibtn liso" href="#/notificacoes" aria-label="Notificações">${icon("bell")}<span class="badge" data-badge-notif hidden></span></a><button class="ibtn liso" data-a="menuPerfilProprio" aria-label="Menu">${icon("menu")}</button>` : `<button class="ibtn liso" data-a="menuPerfil" aria-label="Mais opções do perfil">${icon("more")}</button>`}</header>
    ${p.capa_url ? `<div class="pf-capa"><img src="${esc(p.capa_url)}" alt=""></div>` : ""}
    <section class="pf">
      <div class="pf-lin">
        <div class="pf-av">
          ${nota || meu ? `<button class="pf-nota ${nota ? "" : "vazia"}" data-a="${meu ? "editarNota" : "verNota"}"><span>${esc(nota || "Pergunte algo aos amigos...")}</span></button>` : ""}
          ${temClarao ? `<a class="anel" href="#/clarao/${p.id}">${av(p, 84)}</a>` : `<span class="anel sem">${av(p, 84)}</span>`}
          ${meu ? `<a class="pf-mais" href="#/postar?destino=clarao&tipo=foto" aria-label="Novo Clarão">${icon("plus")}</a>` : ""}
        </div>
        <div class="pf-dir"><h2>${esc(p.nome)}${selo(p)}</h2>
          <div class="pf-nums"><span><b>${p.posts}</b> ${p.posts === 1 ? "post" : "posts"}</span><a href="#/perfil/${un}/seguidores"><b>${p.seguidores}</b> ${p.seguidores === 1 ? "seguidor" : "seguidores"}</a><a href="#/perfil/${un}/seguindo"><b>${p.seguindo}</b> seguindo</a></div></div>
      </div>
      ${p.meSegue && !meu ? `<span class="tag">Segue você</span>` : ""}
      ${p.bio ? `<p class="bio">${linkify(p.bio)}</p>` : meu ? `<a class="dica" href="#/editar-perfil">+ Adicionar bio</a>` : ""}
      ${p.cidade_id || p.localizacao ? `<p class="pf-local">${icon("pin")}${p.cidade_id ? `<span data-cid-tag="${p.cidade_id}" data-sem-icone></span>${p.localizacao ? " · " : ""}` : ""}${esc(p.localizacao || "")}</p>` : ""}
      ${links.length ? `<div class="pf-links">${links.slice(0, 2).join("")}${links.length > 2 ? `<button class="chip-link" data-a="maisLinks">Mais ${links.length - 2}</button>` : ""}</div>` : ""}
      ${p.silenciei ? `<span class="tag">${icon("mute")}Silenciado: não aparece no seu Início</span>` : ""}
      ${meu && painel ? `<a class="pf-painel" href="#/painel">${icon("grafico")}<span><b>Seu painel</b><small>${painel.visitas} visualizações do perfil nos últimos 30 dias</small></span>${icon("chevright")}</a>` : ""}
      ${meu && p.pedidos ? `<a class="pf-painel" href="#/pedidos">${icon("userplus")}<span><b>Pedidos para seguir</b><small>${p.pedidos} ${p.pedidos === 1 ? "pessoa quer" : "pessoas querem"} seguir você</small></span><span class="nbadge">${p.pedidos}</span></a>` : ""}
      <div class="pf-acoes">${meu ? `<a class="btn suave" href="#/editar-perfil">Editar perfil</a><button class="btn suave" data-a="compartilharPerfil">Compartilhar perfil</button>`
        : p.bloqueei ? `<button class="btn suave" data-a="desbloquear">${icon("ban")}Desbloquear</button>`
        : `${botaoSeguir}<button class="btn suave" data-a="mensagem">Mensagem</button>`}
        ${meu ? `<button class="btn suave quad ${verSugestoes ? "on" : ""}" data-a="alternarSug" aria-label="Sugestões de pessoas" aria-pressed="${verSugestoes}">${icon("userplus")}</button>`
          : p.bloqueei ? "" : `<button class="btn suave quad ${p.conexao === "conectados" ? "con-on" : ""}" data-a="conexao" aria-label="${{ conectados: "Conectados", enviado: "Pedido de conexão enviado", recebido: "Responder pedido de conexão" }[p.conexao] || "Pedir conexão"}">${icon(p.conexao === "conectados" ? "users" : p.conexao === "enviado" ? "duracao" : p.conexao === "recebido" ? "check" : "users")}</button>`}</div>
      ${!meu && p.conexao === "conectados" ? `<span class="tag">${icon("users")}Conectados</span>` : !meu && p.conexao === "recebido" ? `<button class="tag" data-a="conexao">${icon("userplus")}Quer se conectar com você</button>` : ""}
    </section>
    ${verSugestoes && sugVis.length ? `<div class="sec sec-linha"><h2>Encontrar pessoas</h2><a href="#/buscar">Ver tudo</a></div><div class="sugs">${sugVis.map(cartaoSug).join("")}</div>` : ""}
    ${pode && (destaques.length || meu) ? `<div class="destaques">${meu ? `<button class="dq" data-a="novoDestaque"><span class="dq-c novo">${icon("plus")}</span><small>Novo</small></button>` : ""}
      ${destaques.map((d) => `<a class="dq" href="#/destaque/${d.id}?u=${p.id}"><span class="dq-c">${d.itens[0].midia_tipo === "foto" ? `<img src="${esc(d.itens[0].midia_url)}" alt="">` : d.itens[0].midia_tipo === "video" ? `<video src="${esc(d.itens[0].midia_url)}#t=0.3" muted playsinline preload="metadata"></video>` : icon("mic")}</span><small>${esc(d.titulo)}</small></a>`).join("")}</div>` : ""}`;
  const abasHTML = pode ? `<div class="abas-pf" role="tablist">${(meu ? [...ABAS, ["salvos", "salvar", "Salvos"]] : ABAS).map(([k, ic, l]) => `<a role="tab" class="${aba === k ? "on" : ""}" href="#/perfil/${un}?aba=${k}" data-a="abaPerfil" data-k="${k}" aria-label="${l}" aria-selected="${aba === k}">${icon(ic)}</a>`).join("")}</div>` : "";
  const html = cab + abasHTML + `<div id="pfConteudo">${conteudoAba(aba, itens)}</div>`;
  // abas: só a área abaixo da fileira muda (o topo continua o mesmo, com a mesma rolagem)
  let conteudoAtual = conteudoAba(aba, itens), abaAtual = aba, fichaAba = 0;
  const trocarAba = async (el) => {
    const k = el.dataset.k; if (!k || k === abaAtual) return; const ficha = ++fichaAba; abaAtual = k;
    $$(".abas-pf a").forEach((a) => { const on = a.dataset.k === k; a.classList.toggle("on", on); a.setAttribute("aria-selected", on); });
    history.replaceState(history.state, "", `${location.hash.split("?")[0]}?aba=${k}`);   // lembra a aba sem refazer a tela
    let novos = []; try { novos = await itensDaAba(p, k); } catch (e) { toast(e.message || "Não deu para carregar"); }
    if (ficha !== fichaAba) return;                                      // tocou em outra aba no meio do caminho
    const box = $("#pfConteudo"); if (!box) return; conteudoAtual = conteudoAba(k, novos); box.innerHTML = conteudoAtual;
  };
  return { nav: meu ? "perfil" : "", html, manterRolagem: !!q.aba,
    // volta de outra tela: se o topo não mudou, só atualiza a área das abas
    reidratar: (nova, tela) => { if (nova.assinatura !== cab) return false; if (nova.conteudo !== conteudoAtual) { const box = $("#pfConteudo", tela); if (box) { box.innerHTML = nova.conteudo; conteudoAtual = nova.conteudo; } } return true; },
    assinatura: cab, conteudo: conteudoAba(aba, itens),
    acoes: {
      abaPerfil: trocarAba,
      seguir: async (el) => {
        if (el.dataset.on) { folhaOpcoes(p.nome, [{ ic: "close", t: "Deixar de seguir", f: async () => { await api.deixarDeSeguir(p.id); render(); } }, { ic: "mute", t: p.silenciei ? "Voltar a mostrar no Início" : "Silenciar", d: "Ela não fica sabendo", f: async () => { if (p.silenciei) await api.dessilenciar(p.id); else await api.silenciar(p.id); render(); } }]); return; }
        el.classList.add("carregando"); const r = await api.seguir(p.id); if (r === "pedido") toast("Pedido enviado. Quando aceitar, você passa a ver os posts."); render();
      },
      cancelarPedido: async () => { await api.cancelarPedido(p.id); toast("Pedido cancelado"); render(); },
      menuPerfil: () => menuPerfil(p),
      conexao: () => menuConexao(p),
      nada: () => {},
      desbloquear: async (el) => { el.classList.add("carregando"); await api.desbloquear(p.id); toast("Desbloqueado(a)"); render(); },
      mensagem: async (el) => { el.classList.add("carregando"); try { const c = await api.abrirDireta(p.id); location.hash = `#/chat/${c}`; } finally { el.classList.remove("carregando"); } },
      compartilharPerfil: () => { location.hash = `#/qr/${p.usuario}`; },
      alternarSug: () => { verSugestoes = !verSugestoes; render(); },
      dispensar: (el) => { dispensadas.add(el.dataset.id); localStorage.setItem("clareira-sug-fora", JSON.stringify([...dispensadas])); el.closest(".sug").remove(); },
      seguirLinha,
      editarNota: () => folhaNota(p),
      verNota: () => toast(p.nota),
      maisLinks: () => folhaOpcoes("Links", links.map((l) => ({ ic: "link", t: l.replace(/<[^>]+>/g, ""), f: () => {} }))),
      menuConta: () => folhaOpcoes(`@${p.usuario}`, [
        { ic: "edit", t: "Editar perfil", f: () => (location.hash = "#/editar-perfil") },
        { ic: "settings", t: "Configurações", f: () => (location.hash = "#/ajustes") },
        { ic: "lock", t: p.privado ? "Conta privada · ligada" : "Conta pública", d: p.privado ? "Só quem você aprova vê seus posts" : "Qualquer pessoa vê seus posts", f: () => (location.hash = "#/editar-perfil") },
        ...(p.pedidos ? [{ ic: "userplus", t: `Pedidos para seguir (${p.pedidos})`, f: () => (location.hash = "#/pedidos") }] : []),
        { ic: "logout", t: "Sair da conta", f: () => confirmarSair() }]),
      menuPerfilProprio: () => folhaOpcoes("", [
        { ic: "settings", t: "Configurações", d: "Conta, privacidade, aparência e mais", f: () => (location.hash = "#/ajustes") },
        { ic: "users", t: "Conexões e pedidos", f: () => (location.hash = "#/conexoes") },
        { ic: "grafico", t: "Seu painel", d: "Visitas e alcance dos últimos 30 dias", f: () => (location.hash = "#/painel") },
        { ic: "salvar", t: "Salvos", f: () => (location.hash = `#/perfil/${un}?aba=salvos`) },
        { ic: "calendario", t: "Encontros", d: "Sua agenda de eventos", f: () => (location.hash = "#/encontros") },
        { ic: "userplus", t: "Pedidos para seguir", f: () => (location.hash = "#/pedidos") },
        ...(eu.moderador ? [{ ic: "shield", t: "Moderação", f: () => (location.hash = "#/moderacao") }] : [])]),
      novoDestaque: async () => {
        const meus = claroes.find((g) => g.autor.id === eu.id)?.itens || [];
        if (!meus.length) { folhaOpcoes("Novo destaque", [{ ic: "plus", t: "Postar um Clarão primeiro", d: "Os destaques guardam seus Clarões no perfil", f: () => (location.hash = "#/postar?destino=clarao&tipo=foto") }]); return; }
        folhaOpcoes("Qual Clarão guardar?", meus.map((c, i) => ({ ic: c.midia_tipo === "foto" ? "image" : c.midia_tipo === "video" ? "video" : "mic", t: c.legenda || `Clarão ${i + 1}`, d: tempo(c.criado_em), f: () => escolherDestaque(c.id, destaques) })));
      },
    } };
}

export async function escolherDestaque(claraoId, destaques) {
  const guardar = async (id, titulo) => { await api.destacarClarao(claraoId, id, titulo); toast("Guardado nos destaques"); render(); };
  const novo = () => { const t = prompt("Nome do destaque (até 30 letras)", "Destaques"); if (t != null) return guardar(null, t.trim().slice(0, 30) || "Destaques"); };
  if (!destaques?.length) return novo();
  folhaOpcoes("Guardar em", [{ ic: "plus", t: "Novo destaque", f: novo }, ...destaques.map((d) => ({ ic: "star", t: d.titulo, d: `${d.itens.length} ${d.itens.length === 1 ? "item" : "itens"}`, f: () => guardar(d.id) }))]);
}

function folhaNota(p) {
  fecharFolha();
  const v = document.createElement("div"); v.className = "veu"; v.id = "veu";
  v.innerHTML = `<form class="folha-opcoes nota-form" data-nota><div class="pega"></div><h3>Nota · some em 24 h</h3>
    <p class="dica">Um recado curtinho acima da sua foto: uma pergunta, o que está fazendo, um convite…</p>
    <input class="entrada" name="t" maxlength="60" value="${esc(p.nota || "")}" placeholder="Pergunte algo aos amigos..." autofocus>
    <div class="pf-acoes">${p.nota ? `<button type="button" class="btn suave" data-tirar>Apagar nota</button>` : ""}<button class="btn" type="submit">Compartilhar</button></div></form>`;
  v.addEventListener("click", (e) => { if (e.target === v) fecharFolha(); if (e.target.closest("[data-tirar]")) api.definirNota("").then(() => { fecharFolha(); toast("Nota apagada"); render(); }); });
  v.querySelector("form").addEventListener("submit", async (e) => { e.preventDefault(); await api.definirNota(e.target.t.value); fecharFolha(); toast("Nota publicada por 24 h"); render(); });
  document.body.appendChild(v); v.querySelector("input").focus();
}

// visualizador de um destaque (Clarões guardados no perfil)
export async function telaDestaque({ id }, q) {
  const lista = await api.destaques(q.u || api.eu().id); const d = lista.find((x) => x.id === id);
  if (!d) return { redirecionar: "#/perfil" };
  const dono = await api.perfil(d.autor); const meu = d.autor === api.eu().id; let i = 0, timer = null;
  const mostrar = () => {
    clearTimeout(timer); const it = d.itens[i]; const box = $("#dqMidia");
    $$(".story-barras i").forEach((b, k) => { const x = b.firstChild; x.style.transition = "none"; x.style.width = k < i ? "100%" : "0%"; });
    box.innerHTML = it.midia_tipo === "foto" ? `<img src="${esc(it.midia_url)}" alt="">` : it.midia_tipo === "video" ? `<video src="${esc(it.midia_url)}" playsinline autoplay></video>` : `<div class="story-audio">${icon("mic")}<audio src="${esc(it.midia_url)}" autoplay controls></audio></div>`;
    { const m = lerMeta(it.legenda); const mus = it.musica || m.musica; $("#dqLeg").textContent = (m.legenda || "") + (mus ? `${m.legenda ? " · " : ""}♫ ${mus}` : ""); }
    const ms = it.midia_tipo === "foto" ? 5000 : 15000; const b = $$(".story-barras i")[i].firstChild;
    requestAnimationFrame(() => { b.style.transition = `width ${ms}ms linear`; b.style.width = "100%"; }); timer = setTimeout(prox, ms);
  };
  const prox = () => { if (i < d.itens.length - 1) { i++; mostrar(); } else voltar(`#/perfil/${dono?.usuario || ""}`); };
  return { semBarra: true, html: `<div class="story"><div class="story-barras">${d.itens.map(() => "<i><b></b></i>").join("")}</div>
      <div class="story-topo">${av(dono, 36)}<span class="meio"><b>${esc(d.titulo)}</b><small>${esc(dono?.nome || "")}</small></span>
        ${meu ? `<button class="ibtn liso" data-a="dqMenu" aria-label="Opções">${icon("more")}</button>` : ""}<a class="ibtn liso" href="#/perfil/${esc(dono?.usuario || "")}" data-voltar aria-label="Fechar">${icon("close")}</a></div>
      <div class="story-midia" id="dqMidia"></div>
      <button class="story-zona esq" data-a="dqAnt" aria-label="Anterior"></button><button class="story-zona dir" data-a="dqProx" aria-label="Próximo"></button>
      <div class="story-rodape"><p id="dqLeg"></p></div></div>`,
    depois: () => { document.body.classList.add("modo-story"); mostrar(); return () => { clearTimeout(timer); document.body.classList.remove("modo-story"); }; },
    acoes: {
      dqProx: () => prox(), dqAnt: () => { if (i > 0) i--; mostrar(); },
      dqMenu: () => { clearTimeout(timer); folhaOpcoes(d.titulo, [
        { ic: "edit", t: "Renomear", f: async () => { const t = prompt("Novo nome", d.titulo); if (t?.trim()) { await api.renomearDestaque(d.id, t.trim().slice(0, 30)); toast("Destaque renomeado"); voltar("#/perfil"); } else mostrar(); } },
        { ic: "trash", t: "Apagar destaque", f: async () => { if (!confirm("Apagar este destaque?")) return mostrar(); await api.apagarDestaque(d.id); toast("Destaque apagado"); voltar("#/perfil"); } },
        { ic: "play", t: "Continuar", f: () => mostrar() }]); },
    } };
}

// painel: visitas e alcance dos últimos 30 dias
export async function telaPainel() {
  const d = await api.painel();
  const c = (ic, n, t, dd) => `<div class="painel-c">${icon(ic)}<b>${n}</b><span>${t}</span><small>${dd}</small></div>`;
  return { nav: "perfil", semBarra: true, html: `${topo("Seu painel", { voltar: "#/perfil" })}
    <p class="dica pad">Últimos 30 dias. Só você vê estes números.</p>
    <div class="painel-g">${c("eye", d.visitas, "Visualizações do perfil", "Cada pessoa conta uma vez por dia")}${c("users", d.visitantes, "Pessoas diferentes", "Quem abriu seu perfil")}
      ${c("lampejo", d.alcance, "Visualizações de Lampejos", "Nos vídeos postados no período")}${c("heart", d.curtidas, "Curtidas recebidas", "Em todos os seus posts")}</div>
    <div class="aviso" style="margin:14px">A Clareira não mostra quem visitou seu perfil, e ninguém vê quem visitou o dele.</div>` };
}

// pedidos para seguir (conta privada)
export async function telaPedidos() {
  const ps = await api.pedidosSeguir();
  return { nav: "perfil", semBarra: true, html: `${topo("Pedidos para seguir", { voltar: "#/perfil" })}
    ${ps.length ? `<div class="cartao">${ps.map((x) => `<div class="linha" data-ped="${x.id}"><a href="#/perfil/${esc(x.usuario || x.id)}">${av(x, 46)}</a><a class="meio" href="#/perfil/${esc(x.usuario || x.id)}"><b>${esc(x.nome)}${selo(x)}</b><small>@${esc(x.usuario)} · ${tempo(x.pedido_em)}</small></a>
      <button class="btn sm" data-a="aceitar" data-id="${x.id}">Aceitar</button><button class="btn sm suave" data-a="recusar" data-id="${x.id}">Recusar</button></div>`).join("")}</div>`
      : vazio("userplus", "Nenhum pedido", "Com a conta privada, quem quiser seguir você pede primeiro e aparece aqui.")}`,
    acoes: {
      aceitar: async (el) => { await api.responderPedido(el.dataset.id, true); toast("Pedido aceito"); el.closest(".linha").remove(); },
      recusar: async (el) => { await api.responderPedido(el.dataset.id, false); toast("Pedido recusado"); el.closest(".linha").remove(); },
    } };
}

export async function telaConexoes({ u, lista }) {
  const p = await api.perfil(u); if (!p) return { redirecionar: "#/perfil" };
  const tipo = lista === "seguindo" ? "seguindo" : "seguidores";
  const [pessoas, eu] = [await api.conexoes(p.id, tipo), api.eu()];
  const meusSeg = new Set((await api.conexoes(eu.id, "seguindo")).map((x) => x.id));
  return { nav: p.id === eu.id ? "perfil" : "", html: `${topo(tipo === "seguindo" ? "Seguindo" : "Seguidores", { voltar: `#/perfil/${esc(p.usuario)}` })}
    <div class="chips"><a class="chip ${tipo === "seguidores" ? "on" : ""}" href="#/perfil/${esc(p.usuario)}/seguidores">Seguidores · ${p.seguidores}</a><a class="chip ${tipo === "seguindo" ? "on" : ""}" href="#/perfil/${esc(p.usuario)}/seguindo">Seguindo · ${p.seguindo}</a></div>
    <div class="cartao">${pessoas.map((x) => linhaPessoa(x, meusSeg.has(x.id), x.id === eu.id)).join("") || `<p class="dica" style="padding:16px">Ninguém por aqui ainda.</p>`}</div>`,
    acoes: { seguirLinha } };
}
export const linhaPessoa = (x, sigo, souEu) => `<div class="linha"><a href="#/perfil/${esc(x.usuario || x.id)}">${av(x, 46)}</a><a class="meio" href="#/perfil/${esc(x.usuario || x.id)}"><b>${esc(x.nome)}${selo(x)}</b><small>@${esc(x.usuario)}</small></a>
  ${souEu ? "" : `<button class="btn sm ${sigo ? "suave" : ""}" data-a="seguirLinha" data-id="${x.id}" data-on="${sigo ? 1 : ""}">${sigo ? "Seguindo" : "Seguir"}</button>`}</div>`;
export async function seguirLinha(el) {
  const on = !el.dataset.on; el.classList.add("carregando");
  try {
    const r = on ? await api.seguir(el.dataset.id) : await api.deixarDeSeguir(el.dataset.id);
    el.dataset.on = on ? 1 : ""; el.textContent = on ? (r === "pedido" ? "Solicitado" : "Seguindo") : "Seguir"; el.classList.toggle("suave", on);
  }
  finally { el.classList.remove("carregando"); }
}

const GENEROS = [["", "Selecionar"], ["feminino", "Feminino"], ["masculino", "Masculino"], ["nao_binario", "Não binário"], ["outro", "Outro"], ["prefiro_nao_dizer", "Prefiro não dizer"]];
export const dataLonga = (iso) => (iso ? new Date(iso + "T12:00:00").toLocaleDateString("pt-BR", { day: "numeric", month: "long", year: "numeric" }) : "");
export async function telaEditar() {
  const [eu, dados] = await Promise.all([api.perfil(api.eu().id), api.meusDados().catch(() => ({}))]); let novaFoto = null, novaCapa, exp = [...(eu.experiencia || [])], form = [...(eu.formacao || [])];
  const d18 = new Date(); d18.setFullYear(d18.getFullYear() - 18); const hoje18 = d18.toISOString().slice(0, 10);
  const campo = (rot, ic, inner, extra = "") => `<label class="campo-ed">${ic ? icon(ic) : ""}<span class="rot">${rot}</span>${inner}${extra}</label>`;
  return { nav: "perfil", semBarra: true, html: `${topo("Editar perfil", { voltar: "#/perfil", acoes: `<button class="btn sm" form="formEd" type="submit">Salvar</button>` })}
    <form class="form form-ed" data-a="salvar" id="formEd">
      <label class="ed-capa" for="capaArq" aria-label="Trocar capa"><i id="capaImg">${eu.capa_url ? `<img src="${esc(eu.capa_url)}" alt="">` : ""}</i><span>${icon("camera")}${eu.capa_url ? "Trocar capa" : "Adicionar capa"}</span></label><input id="capaArq" type="file" accept="image/*" hidden>
      ${eu.capa_url ? `<button type="button" class="link-azul sm" data-a="tirarCapa" style="display:block;margin:4px auto 0">Remover capa</button>` : ""}
      <div class="troca-foto"><label for="fotoArq" class="av-toque" aria-label="Trocar foto"><span id="fotoAv">${av(eu, 88)}</span><span class="cam-ic">${icon("camera")}</span></label><label class="link-azul" for="fotoArq">Trocar foto</label><input id="fotoArq" type="file" accept="image/*" hidden></div>
      <div class="cartao grupo-ed">
        ${campo("Nome", "", `<input name="nome" value="${esc(eu.nome)}" maxlength="60" required>`)}
        ${campo("Nome de usuário", "", `<input name="usuario" value="${esc(eu.usuario)}" maxlength="30" autocapitalize="none" autocomplete="username" required>`)}
        ${campo("Bio", "", `<textarea name="bio" maxlength="160" rows="3" placeholder="Fale um pouco de você">${esc(eu.bio || "")}</textarea>`, `<small class="cont" id="bioN">${(eu.bio || "").length}/160</small>`)}
      </div>
      <div class="cartao grupo-ed">
        <div class="campo-ed cidade-ed">${campoCidadeHTML({ id: eu.cidade_id, rotulo: "Minha cidade", vazio: "Escolher cidade", nenhuma: "Sem cidade" })}<small class="dica">Usada em “Minha cidade” no Início. Aparece no seu perfil.</small></div>
        ${campo("Localização", "pin", `<input name="localizacao" value="${esc(eu.localizacao || "")}" maxlength="60" placeholder="Bairro ou outro lugar (opcional)">`)}
        ${campo("Site / link", "link", `<input name="site" value="${esc(eu.site || "")}" maxlength="200" inputmode="url" autocapitalize="none" placeholder="seusite.com.br">`)}
        ${campo("WhatsApp", "whats", `<input name="whatsapp" value="${esc(eu.whatsapp || "")}" maxlength="20" inputmode="tel" placeholder="DDD + número (ex.: 81 99999-0000)">`)}
      </div>
      <div class="cartao grupo-ed">
        ${campo("Data de nascimento", "calendario", `<input name="nascimento" type="date" value="${esc(dados.nascimento || "")}" max="${hoje18}" min="1900-01-01">`, `<small class="cont" id="nascTxt">${dataLonga(dados.nascimento)}</small>`)}
        ${campo("Gênero", "user", `<select name="genero">${GENEROS.map(([k, l]) => `<option value="${k}" ${(dados.genero || "") === k ? "selected" : ""}>${l}</option>`).join("")}</select>`)}
        <p class="dica" style="padding:0 14px 10px">Data de nascimento e gênero não aparecem no seu perfil. Só você vê.</p>
      </div>
      <div class="sec" id="profissional"><h2>Perfil profissional</h2><small>Aparece na aba “Sobre” do seu perfil. Tudo opcional.</small></div>
      <div class="cartao grupo-ed">
        ${campo("Cargo", "", `<input name="cargo" value="${esc(eu.cargo || "")}" maxlength="80" placeholder="Ex.: Designer de produto">`)}
        ${campo("Empresa", "", `<input name="empresa" value="${esc(eu.empresa || "")}" maxlength="80" placeholder="Onde você trabalha">`)}
        ${campo("Competências", "", `<input name="competencias" value="${esc((eu.competencias || []).join(", "))}" maxlength="800" placeholder="Separe por vírgula: Figma, UX, Pesquisa">`)}
      </div>
      <div class="cartao grupo-ed"><div class="lista-ed" id="expLista"></div><button type="button" class="linha" data-a="maisExp">${icon("plus")}<span class="meio"><b>Adicionar experiência</b></span></button></div>
      <div class="cartao grupo-ed"><div class="lista-ed" id="formLista"></div><button type="button" class="linha" data-a="maisForm">${icon("plus")}<span class="meio"><b>Adicionar formação</b></span></button></div>
      <div class="cartao grupo-ed">
        <label class="linha alternar">${icon("lock")}<span class="meio"><b>Conta privada</b><small>Só quem você aprovar vê seus posts, Lampejos e destaques. Nome, foto e bio continuam visíveis.</small></span><input type="checkbox" name="privado" class="chave" ${eu.privado ? "checked" : ""}></label>
      </div>
      <p class="erro" role="alert"></p>
      <button class="btn bloco" type="submit">Salvar</button>
    </form>`,
    depois: (t) => {
      preencherCampos(t);
      const linhaExp = (e, i) => `<div class="it-ed" data-i="${i}"><input class="entrada" data-k="cargo" value="${esc(e.cargo || "")}" maxlength="80" placeholder="Cargo"><input class="entrada" data-k="empresa" value="${esc(e.empresa || "")}" maxlength="80" placeholder="Empresa">
        <input class="entrada" data-k="inicio" value="${esc(e.inicio || "")}" maxlength="20" placeholder="Início (ex.: 2021)"><input class="entrada" data-k="fim" value="${esc(e.fim || "")}" maxlength="20" placeholder="Fim (vazio = atual)"><button type="button" class="tirar" data-tira="exp" data-i="${i}" aria-label="Remover">${icon("close")}</button></div>`;
      const linhaForm = (e, i) => `<div class="it-ed" data-i="${i}"><input class="entrada" data-k="curso" value="${esc(e.curso || "")}" maxlength="100" placeholder="Curso"><input class="entrada" data-k="instituicao" value="${esc(e.instituicao || "")}" maxlength="100" placeholder="Instituição">
        <input class="entrada" data-k="fim" value="${esc(e.fim || "")}" maxlength="20" placeholder="Conclusão (ex.: 2019)" style="grid-column:1/-1"><button type="button" class="tirar" data-tira="form" data-i="${i}" aria-label="Remover">${icon("close")}</button></div>`;
      const desenhar = () => { $("#expLista", t).innerHTML = exp.map(linhaExp).join(""); $("#formLista", t).innerHTML = form.map(linhaForm).join(""); };
      const ler = () => { const pega = (id) => [...$(id, t).querySelectorAll(".it-ed")].map((d) => Object.fromEntries([...d.querySelectorAll("input")].map((x) => [x.dataset.k, x.value.trim()])));
        exp = pega("#expLista"); form = pega("#formLista"); };
      t._lerProf = () => { ler(); return { exp, form }; };
      t._maisExp = () => { ler(); if (exp.length >= 20) return toast("Até 20 experiências"); exp.push({}); desenhar(); };
      t._maisForm = () => { ler(); if (form.length >= 10) return toast("Até 10 formações"); form.push({}); desenhar(); };
      t.addEventListener("click", (e) => { const b = e.target.closest("[data-tira]"); if (!b) return; ler(); (b.dataset.tira === "exp" ? exp : form).splice(+b.dataset.i, 1); desenhar(); });
      desenhar();
      $("#capaArq", t).addEventListener("change", async (e) => { const f = e.target.files[0]; if (!f) return; if (!f.type.startsWith("image/")) return toast("Escolha uma imagem");
        novaCapa = await prepararFoto(f, 1280); $("#capaImg", t).innerHTML = `<img src="${URL.createObjectURL(novaCapa)}" alt="">`; });
      $("#fotoArq", t).addEventListener("change", async (e) => { const f = e.target.files[0]; if (!f) return; if (!f.type.startsWith("image/")) return toast("Escolha uma imagem");
        novaFoto = await prepararFoto(f, 512); $("#fotoAv", t).innerHTML = av({ avatar_url: URL.createObjectURL(novaFoto) }, 88); });
      t.querySelector("[name=bio]").addEventListener("input", (e) => ($("#bioN", t).textContent = `${e.target.value.length}/160`));
      t.querySelector("[name=nascimento]").addEventListener("input", (e) => ($("#nascTxt", t).textContent = dataLonga(e.target.value)));
    },
    acoes: { maisExp: () => $("#tela")._maisExp(), maisForm: () => $("#tela")._maisForm(),
      tirarCapa: (el) => { novaCapa = null; el.remove(); $("#capaImg").innerHTML = ""; },
      salvar: async (f) => {
      const err = f.querySelector(".erro"), b = f.querySelector("button[type=submit]"); err.textContent = "";
      const usuario = f.usuario.value.trim().toLowerCase(); const whatsapp = f.whatsapp.value.replace(/\D/g, "");
      if (!f.nome.value.trim()) { err.textContent = "Digite seu nome."; return; }
      if (!/^[a-z0-9_.]{3,30}$/.test(usuario)) { err.textContent = "Usuário: use 3 a 30 letras minúsculas, números, ponto ou _."; return; }
      const zap = whatsapp && whatsapp.length <= 11 ? "55" + whatsapp : whatsapp;
      if (zap && !/^[0-9]{12,15}$/.test(zap)) { err.textContent = "WhatsApp: digite o DDD e o número."; return; }
      if (f.nascimento.value && f.nascimento.value > hoje18) { err.textContent = "A Clareira é só para maiores de 18 anos."; return; }
      const { exp: ex, form: fo } = $("#tela")._lerProf?.() || { exp, form };
      const limpa = (l) => l.filter((x) => Object.values(x).some(Boolean));
      const comp = f.competencias.value.split(",").map((x) => x.trim()).filter(Boolean).slice(0, 20);
      if (f.privado.checked !== !!eu.privado && !f.privado.checked && !confirm("Deixar a conta pública? Quem pediu para seguir passa a seguir você.")) return;
      b.classList.add("carregando");
      try {
        await api.atualizarPerfil({ nome: f.nome.value.trim(), usuario, bio: f.bio.value.trim(), avatar: novaFoto, localizacao: f.localizacao.value.trim(), site: f.site.value.trim(), whatsapp: zap,
          privado: f.privado.checked, nascimento: f.nascimento.value || null, genero: f.genero.value || null, cidadeId: +f.cidade_id.value || null });
        if (api.atualizarCampos) await api.atualizarCampos({ cargo: f.cargo.value.trim() || null, empresa: f.empresa.value.trim() || null, competencias: comp, experiencia: limpa(ex), formacao: limpa(fo) });
        if (novaCapa !== undefined && api.trocarCapa) await api.trocarCapa(novaCapa);
        toast("Perfil atualizado"); voltar("#/perfil");
      } catch (e) { err.textContent = e.message; b.classList.remove("carregando"); }
    } } };
}

// aba "Sobre": perfil profissional (estilo LinkedIn)
function sobreHTML(p, meu) {
  const exp = Array.isArray(p.experiencia) ? p.experiencia : [], form = Array.isArray(p.formacao) ? p.formacao : [], comp = Array.isArray(p.competencias) ? p.competencias : [];
  const periodo = (a, b) => [a, b || "atual"].filter(Boolean).join(" – ");
  const vazioSobre = !p.cargo && !p.empresa && !exp.length && !form.length && !comp.length;
  if (vazioSobre) return vazio("info", meu ? "Conte sua trajetória" : "Nada por aqui ainda", meu ? "Cargo, empresa, competências, experiência e formação aparecem aqui." : "Quando preencher o perfil profissional, aparece aqui.", meu ? `<a class="btn sm" href="#/editar-perfil#profissional">Preencher</a>` : "");
  return `<div class="sobre-pf">
    ${p.cargo || p.empresa ? `<div class="cartao"><div class="item" translate="no"><b>${esc(p.cargo || "")}</b><small>${esc(p.empresa || "")}</small></div></div>` : ""}
    ${comp.length ? `<div class="sec"><h2 >Competências</h2></div><div class="cartao"><div class="comp-chips" translate="no">${comp.map((c) => `<span>${esc(c)}</span>`).join("")}</div></div>` : ""}
    ${exp.length ? `<div class="sec"><h2 >Experiência</h2></div><div class="cartao">${exp.map((e) => `<div class="item" translate="no"><b>${esc(e.cargo || "")}</b><span>${esc(e.empresa || "")}</span><small>${esc(periodo(e.inicio, e.fim))}</small></div>`).join("")}</div>` : ""}
    ${form.length ? `<div class="sec"><h2 >Formação</h2></div><div class="cartao">${form.map((f) => `<div class="item" translate="no"><b>${esc(f.curso || "")}</b><span>${esc(f.instituicao || "")}</span>${f.fim ? `<small>${esc(f.fim)}</small>` : ""}</div>`).join("")}</div>` : ""}
  </div>`;
}
// botão de pessoas ao lado de "Mensagem": pedir, cancelar, aceitar ou desfazer a conexão
export function menuConexao(p) {
  const n = p.nome.split(" ")[0];
  const fz = (f, msg) => async () => { await f(); if (msg) toast(msg); render(); };
  const itens = p.conexao === "conectados" ? [{ ic: "users", t: "Vocês estão conectados", d: "Conexão é dos dois lados", f: () => {} }, { ic: "close", t: "Desfazer conexão", d: `${n} não é avisado(a)`, f: fz(() => api.desfazerConexao(p.id), "Conexão desfeita") }]
    : p.conexao === "enviado" ? [{ ic: "duracao", t: "Pedido enviado", d: `Aguardando ${n} aceitar`, f: () => {} }, { ic: "close", t: "Cancelar pedido", f: fz(() => api.desfazerConexao(p.id), "Pedido cancelado") }]
    : p.conexao === "recebido" ? [{ ic: "check", t: "Aceitar conexão", d: `${n} quer se conectar com você`, f: fz(() => api.responderConexao(p.id, true), "Conexão aceita") }, { ic: "close", t: "Recusar", f: fz(() => api.responderConexao(p.id, false), "Pedido recusado") }]
    : [{ ic: "userplus", t: "Pedir conexão", d: `Só vale quando ${n} aceitar`, f: async () => { const r = await api.pedirConexao(p.id); toast(r === "conectados" ? "Vocês agora estão conectados" : "Pedido de conexão enviado"); render(); } }];
  folhaOpcoes(p.conexao === "conectados" ? "Conexão" : "Conexões", itens);
}
