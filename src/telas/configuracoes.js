// v0.6: Configurações (guia completo do Carlos). Telas de ajustes: sem animação de toque (body.modo-ajustes).
import { api } from "../api/index.js";
import { $, $$, icon, av, esc, tempo, toast, topo, vazio, folhaOpcoes } from "../ui.js";
import { render, trocar, voltar, aplicarTema, aoSair, recalcularGate } from "../main.js";
import { selo } from "../v05.js";
import { prefs, pref, definirPref } from "../prefs.js";
import { CORES, aplicarCor, vibrar, tempoPorDia, avisoPausa, qrSVG, linkPerfil, usuarioDoQR } from "../v06.js";
import { estadoPush, ativarPush, desativarPush } from "../push.js";
import { TERMOS, POLITICA, VERSAO_TERMOS, CONTATO } from "../legal.js";
import { IDIOMAS, idioma, definirIdioma } from "../i18n.js";

export const VERSAO = "0.6.1";
const seta = () => icon("chevright").replace("<svg", '<svg style="width:18px;height:18px;color:var(--tinta-3)"');
const link = (href, ic, t, d = "", extra = "") => `<a class="linha aj-item" href="${href}">${icon(ic)}<span class="meio"><b>${t}</b>${d ? `<small>${d}</small>` : ""}</span>${extra}${seta()}</a>`;
const chave = (id, on, titulo, desc, ic, attrs = "") => `<label class="linha alternar">${icon(ic)}<span class="meio"><b>${titulo}</b>${desc ? `<small>${desc}</small>` : ""}</span><input type="checkbox" class="chave" id="${id}" ${on ? "checked" : ""} ${attrs}></label>`;
const seg = (k, atual, lista, acao = "opcao") => `<div class="seg" role="radiogroup">${lista.map(([v, l]) => `<button role="radio" class="${atual === v ? "on" : ""}" aria-checked="${atual === v}" data-a="${acao}" data-k="${k}" data-v="${v}">${l}</button>`).join("")}</div>`;
const sec = (t) => `<div class="sec"><h2>${t}</h2></div>`;
const tela = (titulo, html, extra = {}) => ({ nav: "perfil", semBarra: true, html: `${topo(titulo, { voltar: "#/ajustes" })}${html}`, ...extra });
const dataLonga = (iso) => (iso ? new Date(String(iso).length === 10 ? iso + "T12:00:00" : iso).toLocaleDateString("pt-BR", { day: "numeric", month: "long", year: "numeric" }) : "—");
const dataHora = (iso) => (iso ? new Date(iso).toLocaleString("pt-BR", { day: "numeric", month: "long", year: "numeric", hour: "2-digit", minute: "2-digit" }) : "—");
const filtrar = (raiz, q0) => {
  const norm = (s) => (s || "").toLowerCase().normalize("NFD").replace(/\p{M}/gu, ""); const q = norm(q0).trim();
  raiz.querySelectorAll(".aj-bloco").forEach((b) => { const tt = norm(b.querySelector("h2")?.innerText); let n = 0;
    b.querySelectorAll(".aj-item").forEach((it) => { const ok = !q || tt.includes(q) || norm(it.innerText).includes(q); it.hidden = !ok; if (ok) n++; }); b.hidden = !!q && !n; });
};
const bloco = (t, inner) => `<div class="aj-bloco"><div class="sec aj-sec"><h2>${t}</h2></div><div class="cartao">${inner}</div></div>`;

// ======================= CONFIGURAÇÕES (tela principal) =======================
export async function telaConfiguracoes() {
  const eu = api.eu(); const pedidos = await api.pedidosConexao().catch(() => []);
  const t = localStorage.getItem("clareira-tema") || "sistema"; const cor = CORES.find((c) => c[0] === pref("cor"))?.[1] || "Azul Padrão";
  const nIdioma = IDIOMAS.find(([k]) => k === idioma())?.[1] || "Português";
  return { nav: "perfil", html: `${topo("Configurações", { voltar: "#/perfil" })}
    <a class="cfg-eu" href="#/editar-perfil" aria-label="Editar perfil">${av(eu, 56)}<span class="meio"><b translate="no">${esc(eu.nome)}${selo(eu)}</b><small translate="no">@${esc(eu.usuario)}</small><small>Toque para editar o perfil</small></span>${seta()}</a>
    <form class="aj-busca" role="search" onsubmit="return false"><label class="aj-busca-campo">${icon("search")}<input class="entrada" id="ajBusca" type="search" placeholder="Buscar nas configurações" enterkeyhint="search" autocomplete="off"></label></form>
    ${bloco("Sua conta", `${link("#/editar-perfil", "edit", "Editar perfil", "Foto, capa, nome, bio e perfil profissional")}
      ${link("#/conta-info", "user", "Informações da conta", "Usuário, e-mail e datas")}
      ${link("#/senha-seguranca", "lock", "Senha e segurança", "Trocar a senha")}
      ${link("#/conexoes", "users", "Conexões e pedidos", pedidos.length ? `${pedidos.length} ${pedidos.length === 1 ? "pedido aguardando" : "pedidos aguardando"}` : "Quem está conectado com você", pedidos.length ? `<span class="nbadge-s">${pedidos.length}</span>` : "")}
      ${link(`#/perfil/${esc(eu.usuario)}?aba=salvos`, "salvar", "Salvos", "Só você vê")}`)}
    ${bloco("Quem pode ver", `${link("#/privacidade", "shield", "Privacidade", "Mensagens, comentários, compartilhamento e busca")}
      ${link("#/melhores-amigos", "star", "Melhores amigos", "Quem vê seus Clarões especiais")}
      ${link("#/bloqueados", "ban", "Contas bloqueadas")}`)}
    ${bloco("O que você vê", `${link("#/conteudo-sensivel", "eye", "Conteúdo sensível", { mostrar: "Mostrar", desfocar: "Desfocar", ocultar: "Ocultar" }[pref("sensivel")] || "Desfocar")}
      ${link("#/silenciados", "mute", "Contas silenciadas")}
      ${link("#/seu-tempo", "duracao", "Seu tempo na Clareira", "Uso por dia e lembrete de pausa")}`)}
    ${bloco("Como você usa", `${link("#/aparencia", "paleta", "Aparência", `${{ sistema: "Automático", claro: "Claro", escuro: "Escuro" }[t]} · ${cor}`)}
      ${link("#/ajustes-notificacoes", "bell", "Notificações", "O que avisar no sininho e no celular")}
      ${link("#/toques", "smile", "Toques e vibração", "Vibrar e toque duplo para curtir")}
      ${link("#/ajustes-camera", "camera", "Câmera", "Grade, espelho e qualidade")}
      ${link("#/reproducao", "play", "Reprodução e dados", pref("economia") ? "Economia de dados ligada" : "Vídeos e economia de dados")}
      ${link("#/idioma", "globe", "Idioma", nIdioma)}
      ${link("#/ajustes-dados", "caixa", "Armazenamento", "Cache deste aparelho")}`)}
    ${bloco("Mais info", `${link("#/ajuda", "bubble", "Central de ajuda", "Perguntas frequentes")}
      ${link("#/termos-privacidade", "doc", "Termos e privacidade")}
      ${link("#/sobre", "info", "Sobre a Clareira", `Versão ${VERSAO}`)}
      ${eu.moderador ? link("#/moderacao", "shield", "Moderação", "Denúncias e pedidos de revisão") : ""}`)}
    <div class="aj-bloco"><div class="sec aj-sec"><h2>Entrar</h2></div><div class="pad aj-sair" style="display:grid;gap:10px;padding:4px 14px 18px">
      <button class="btn suave bloco aj-item" data-a="sair">${icon("logout")}Sair</button>
      <a class="btn perigo bloco suave-perigo aj-item" href="#/excluir-conta">${icon("trash")}Excluir conta</a>
      ${api.modo === "demo" ? `<button class="btn perigo bloco aj-item" data-a="zerarDemo">${icon("trash")}Apagar dados da demonstração</button>` : ""}</div></div>
    ${rodape()}`,
    depois: (el) => { $("#ajBusca", el)?.addEventListener("input", (e) => filtrar(el, e.target.value)); },
    acoes: { sair: () => confirmarSair(), zerarDemo: async () => { if (!confirm("Apagar todos os dados da demonstração deste aparelho?")) return; await api.apagarTudoDemo(); location.hash = "#/boas-vindas"; location.reload(); } } };
}
export const rodape = () => `<div class="cfg-rodape">${api.modo === "demo" ? `<span class="st off"><i></i>Modo demonstração (offline): dados só neste aparelho</span>` : `<span class="st"><i></i>Conectado ao servidor</span>`}<span>Clareira · versão ${VERSAO}</span></div>`;
export async function confirmarSair() {
  if (!confirm("Sair da sua conta neste aparelho?")) return;
  await api.sair(); aoSair(); trocar("#/boas-vindas");
}

// ======================= SUA CONTA =======================
export async function telaInfoConta() {
  const i = await api.infoConta();
  const lin = (ic, t, v) => `<div class="linha">${icon(ic)}<span class="meio"><b>${t}</b><small translate="no">${esc(v)}</small></span></div>`;
  return tela("Informações da conta", `<div class="cartao" style="margin-top:6px">${lin("user", "Nome de usuário", "@" + (i.usuario || ""))}${lin("chat", "E-mail", i.email || "—")}
    ${lin("calendario", "Data de nascimento", dataLonga(i.nascimento))}${lin("star", "Conta criada em", dataLonga(i.criado_em))}${lin("doc", "Termos aceitos em", i.termos_em ? dataHora(i.termos_em) : "Ainda não registrado")}</div>
    <p class="dica pad">Para mudar o nome de usuário, vá em Editar perfil. Data de nascimento e e-mail não aparecem para ninguém.</p>`);
}

export function telaSenha() {
  const campo = (n, rot, ac) => `<label class="campo"><span>${rot}</span><span class="senha-campo"><input class="entrada" name="${n}" type="password" autocomplete="${ac}" required><button type="button" class="ver" data-a="verSenha" aria-label="Mostrar senha">${icon("eye")}</button></span></label>`;
  return tela("Senha e segurança", `<form class="form" data-a="salvarSenha" id="fSenha" novalidate>
      ${campo("atual", "Senha atual", "current-password")}${campo("nova", "Nova senha", "new-password")}${campo("conf", "Confirmar nova senha", "new-password")}
      <div class="regras-senha" id="regras"><span data-r="tam">• Pelo menos 8 caracteres</span><span data-r="igual">• As duas senhas novas iguais</span><span data-r="dif">• Diferente da senha atual</span></div>
      <p class="erro" role="alert"></p><button class="btn bloco" type="submit" id="btSenha" disabled>Salvar nova senha</button></form>
    ${sec("Dicas de segurança")}<div class="cfg-dicas">
      <p>${icon("lock")}Use uma senha longa, que você não usa em outros sites. Uma frase com 3 ou 4 palavras é ótima.</p>
      <p>${icon("shield")}A Clareira nunca pede sua senha por mensagem, e-mail ou telefone.</p>
      <p>${icon("eye")}Desconfie de links que pedem para “confirmar a conta”. Na dúvida, abra o app direto.</p>
      <p>${icon("logout")}Em celular emprestado, saia da conta quando terminar.</p></div>`,
    { depois: (t) => { const f = $("#fSenha", t); const checar = () => { const a = f.atual.value, n = f.nova.value, c = f.conf.value;
        const r = { tam: n.length >= 8, igual: !!n && n === c, dif: !!n && n !== a }; for (const [k, v] of Object.entries(r)) $(`[data-r="${k}"]`, t).classList.toggle("ok", v);
        $("#btSenha", t).disabled = !(a && r.tam && r.igual && r.dif); }; f.addEventListener("input", checar); },
      acoes: {
        verSenha: (el) => { const i = el.previousElementSibling; i.type = i.type === "password" ? "text" : "password"; },
        salvarSenha: async (f) => { const b = $("#btSenha"), err = f.querySelector(".erro"); if (b.disabled) return; err.textContent = ""; b.classList.add("carregando");
          try { await api.trocarSenhaSegura(f.atual.value, f.nova.value); toast("Senha alterada"); voltar("#/ajustes"); } catch (e) { err.textContent = e.message; b.classList.remove("carregando"); } },
      } });
}

let abaCon = "pedidos";
export async function telaConexoesPedidos() {
  const [pedidos, enviados, conexoes] = await Promise.all([api.pedidosConexao(), api.pedidosConexaoEnviados(), api.minhasConexoes()]);
  const pessoa = (x, botoes) => `<div class="linha" data-p="${x.id}"><a href="#/perfil/${esc(x.usuario || x.id)}">${av(x, 46)}</a><a class="meio" href="#/perfil/${esc(x.usuario || x.id)}"><b translate="no">${esc(x.nome)}${selo(x)}</b><small translate="no">@${esc(x.usuario)}${x.pedido_em ? ` · ${tempo(x.pedido_em)}` : ""}</small></a>${botoes}</div>`;
  const lista = abaCon === "pedidos" ? (pedidos.length ? pedidos.map((x) => pessoa(x, `<button class="btn sm" data-a="aceitarCon" data-id="${x.id}">Aceitar</button><button class="btn sm suave" data-a="recusarCon" data-id="${x.id}">Recusar</button>`)).join("") : "")
    : abaCon === "enviados" ? enviados.map((x) => pessoa(x, `<button class="btn sm suave" data-a="cancelarCon" data-id="${x.id}">Cancelar</button>`)).join("")
    : conexoes.map((x) => pessoa(x, `<button class="btn sm suave" data-a="desfazerCon" data-id="${x.id}">Desfazer</button>`)).join("");
  return tela("Conexões e pedidos", `<p class="dica pad" style="padding-bottom:8px">Conexão é dos dois lados: só vale quando a outra pessoa aceita. Peça pelo ícone de pessoas ao lado de “Mensagem” no perfil.</p>
    <div class="chips">${[["pedidos", `Recebidos · ${pedidos.length}`], ["conexoes", `Conexões · ${conexoes.length}`], ["enviados", `Enviados · ${enviados.length}`]].map(([k, l]) => `<button class="chip ${abaCon === k ? "on" : ""}" data-a="abaCon" data-k="${k}">${l}</button>`).join("")}</div>
    ${lista ? `<div class="cartao">${lista}</div>` : vazio("users", abaCon === "pedidos" ? "Nenhum pedido agora" : abaCon === "enviados" ? "Nenhum pedido enviado" : "Nenhuma conexão ainda", abaCon === "conexoes" ? "Abra o perfil de alguém e toque no ícone de pessoas ao lado de “Mensagem”." : "Quando alguém pedir conexão, aparece aqui.")}`,
    { acoes: {
      abaCon: (el) => { abaCon = el.dataset.k; render(); },
      aceitarCon: async (el) => { await api.responderConexao(el.dataset.id, true); toast("Conexão aceita"); render(); },
      recusarCon: async (el) => { await api.responderConexao(el.dataset.id, false); toast("Pedido recusado"); render(); },
      cancelarCon: async (el) => { await api.desfazerConexao(el.dataset.id); toast("Pedido cancelado"); render(); },
      desfazerCon: async (el) => { if (!confirm("Desfazer esta conexão? A pessoa não é avisada.")) return; await api.desfazerConexao(el.dataset.id); toast("Conexão desfeita"); render(); },
    } });
}

// ======================= QUEM PODE VER =======================
export async function telaPrivacidade() {
  const [d, eu] = await Promise.all([api.meusDados(), api.perfil(api.eu().id)]); const c = d.config || {};
  const qm = c.quem_mensagem || "todos", qc = c.quem_comenta || "todos";
  return tela("Privacidade", `${sec("Conta")}
    <div class="cartao">${chave("chPriv", eu.privado, "Conta privada", "Só quem você aprovar vê seus posts, Lampejos e destaques", "lock")}
      ${link("#/pedidos", "userplus", "Pedidos para seguir", eu.pedidos ? `${eu.pedidos} aguardando` : "Nenhum agora")}</div>
    ${sec("Quem pode me enviar mensagens")}
    <div class="pad">${seg("quem_mensagem", qm, [["todos", "Todos"], ["conexoes", "Só conexões"], ["ninguem", "Ninguém"]])}<p class="dica" style="margin-top:6px">${qm === "seguidos" ? "Hoje: só quem você segue. Escolha uma das opções acima. " : ""}Quem não puder recebe um aviso. Conversas que já existem continuam abertas.</p></div>
    ${sec("Quem pode comentar")}
    <div class="pad">${seg("quem_comenta", qc, [["todos", "Todos"], ["conexoes", "Só conexões"]])}<p class="dica" style="margin-top:6px">${qc === "seguidos" ? "Hoje: só quem você segue. Escolha uma das opções acima. " : ""}Os outros veem “Só conexões podem comentar”.</p></div>
    ${sec("Seus posts e seu perfil")}
    <div class="cartao">${chave("chComp", eu.permitir_compartilhar !== false, "Permitir compartilhamento", "Desligado, ninguém reposta nem compartilha seus posts. Você continua repostando no seu perfil.", "repost")}
      ${chave("chBusca", eu.aparecer_busca !== false, "Aparecer na pesquisa e sugestões", "Desligado, você some de Buscar e de “Encontrar pessoas”", "search")}
      ${chave("chCurt", !!eu.ocultar_curtidas, "Ocultar número de curtidas", "Os outros não veem quantas curtidas seus posts têm. Você continua vendo.", "heart")}</div>
    ${sec("Público da publicação")}
    <div class="pad">${seg("publico_padrao", c.publico_padrao || "todos", [["todos", "Qualquer pessoa"], ["conexoes", "Só conexões"]])}<p class="dica" style="margin-top:6px">Este é o padrão. Você pode trocar em cada post, na hora de publicar.</p></div>
    ${sec("Segurança")}<div class="cartao">${link("#/bloqueados", "ban", "Contas bloqueadas")}${link("#/silenciados", "mute", "Contas silenciadas")}</div>`,
    { depois: (t) => {
        $("#chPriv", t).addEventListener("change", async (e) => { const priv = e.target.checked; if (!priv && !confirm("Deixar a conta pública? Quem pediu para seguir passa a seguir você.")) { e.target.checked = true; return; }
          await api.atualizarPerfil({ nome: eu.nome, usuario: eu.usuario, bio: eu.bio, privado: priv }); toast(priv ? "Conta privada ligada" : "Conta pública"); });
        const campo = (id, col, inv = false) => $(id, t).addEventListener("change", async (e) => { const v = inv ? !e.target.checked : e.target.checked;
          try { await api.atualizarCampos({ [col]: v }); toast("Salvo"); } catch (er) { e.target.checked = !e.target.checked; toast(er.message); } });
        campo("#chComp", "permitir_compartilhar"); campo("#chBusca", "aparecer_busca"); campo("#chCurt", "ocultar_curtidas");
      },
      acoes: { opcao: async (el) => { await api.salvarConfig({ [el.dataset.k]: el.dataset.v }); toast("Salvo"); render(); } } });
}

export async function telaMelhoresAmigos(_, q = {}) {
  const [lista, cands] = await Promise.all([api.melhoresAmigos(), api.candidatosMelhores()]); const ids = new Set(lista.map((p) => p.id));
  const todos = [...lista, ...cands.filter((p) => !ids.has(p.id))];
  const lin = (p) => `<div class="linha aj-pessoa" data-nome="${esc((p.nome + " " + p.usuario).toLowerCase())}">${av(p, 44)}<span class="meio"><b translate="no">${esc(p.nome)}${selo(p)}</b><small translate="no">@${esc(p.usuario)}</small></span>
    <button class="estrela ${ids.has(p.id) ? "on" : ""}" data-a="estrela" data-id="${p.id}" aria-pressed="${ids.has(p.id)}" aria-label="Melhor amigo">${icon("star")}</button></div>`;
  return { nav: "perfil", semBarra: true, html: `${topo("Melhores amigos", { voltar: q.de === "clarao" ? "#/postar?destino=clarao&tipo=foto" : "#/ajustes" })}
    <p class="dica pad" style="padding-bottom:8px">Quando você posta um Clarão para “Melhores amigos”, só estas pessoas veem, com um anel verde e uma ⭐. Ninguém é avisado de entrar ou sair da lista.</p>
    <form class="aj-busca" role="search" onsubmit="return false"><label class="aj-busca-campo">${icon("search")}<input class="entrada" id="maBusca" type="search" placeholder="Buscar pessoas" autocomplete="off"></label></form>
    <div class="sec"><h2>Na lista · <span id="maN">${lista.length}</span></h2></div>
    ${todos.length ? `<div class="cartao" id="maLista">${todos.map(lin).join("")}</div>` : vazio("star", "Ninguém por aqui ainda", "Siga pessoas ou aceite seguidores para montar sua lista.")}`,
    depois: (t) => { $("#maBusca", t)?.addEventListener("input", (e) => { const v = e.target.value.trim().toLowerCase(); $$(".aj-pessoa", t).forEach((l) => (l.hidden = !!v && !l.dataset.nome.includes(v))); }); },
    acoes: { estrela: async (el) => { const on = !el.classList.contains("on"); el.classList.toggle("on", on); el.setAttribute("aria-pressed", on);
      const n = $("#maN"); n.textContent = +n.textContent + (on ? 1 : -1);
      try { await api.definirMelhorAmigo(el.dataset.id, on); } catch (e) { el.classList.toggle("on", !on); n.textContent = +n.textContent + (on ? -1 : 1); throw e; } } } };
}

export async function telaBloqueadas() {
  const bl = await api.bloqueados();
  return tela("Contas bloqueadas", `<p class="dica pad" style="padding-bottom:8px">Bloquear deixa vocês invisíveis um para o outro (perfil, posts e Clarões), impede mensagens e tira a pessoa dos seus melhores amigos e conexões. Ela não é avisada.</p>
    ${bl.length ? `<div class="cartao">${bl.map((p) => `<div class="linha">${av(p, 44)}<span class="meio"><b translate="no">${esc(p.nome)}</b><small translate="no">@${esc(p.usuario)}</small></span><button class="btn sm suave" data-a="desbloq" data-id="${p.id}">Desbloquear</button></div>`).join("")}</div>`
      : vazio("ban", "Ninguém bloqueado", "Para bloquear, abra o perfil da pessoa e toque em ⋯ › Bloquear.")}`,
    { acoes: { desbloq: async (el) => { await api.desbloquear(el.dataset.id); toast("Desbloqueado(a)"); render(); } } });
}
export async function telaSilenciadas() {
  const si = await api.silenciados();
  return tela("Contas silenciadas", `<p class="dica pad" style="padding-bottom:8px">Contas silenciadas somem do seu Início, dos Lampejos e da barra de Clarões, mas você continua seguindo. Elas não são avisadas.</p>
    ${si.length ? `<div class="cartao">${si.map((p) => `<div class="linha">${av(p, 44)}<span class="meio"><b translate="no">${esc(p.nome)}</b><small translate="no">@${esc(p.usuario)}</small></span><button class="btn sm suave" data-a="reativar" data-id="${p.id}">Reativar</button></div>`).join("")}</div>`
      : vazio("mute", "Ninguém silenciado", "Para silenciar, abra o perfil da pessoa e toque em ⋯ › Silenciar.")}`,
    { acoes: { reativar: async (el) => { await api.dessilenciar(el.dataset.id); toast("Reativado(a)"); render(); } } });
}

// ======================= O QUE VOCÊ VÊ =======================
export async function telaSensivel() {
  const atual = pref("sensivel") || "desfocar";
  const op = (k, t, d) => `<button class="linha motivo" data-a="sens" data-k="${k}" role="radio" aria-checked="${atual === k}"><span class="meio"><b>${t}</b><small>${d}</small></span><span class="radio"></span></button>`;
  return tela("Conteúdo sensível", `<p class="dica pad" style="padding-bottom:8px">Quem posta marca “Conteúdo sensível” quando a foto ou vídeo pode ser forte (um ferimento, uma notícia dura…). Escolha como isso aparece para você.</p>
    <div class="cartao" role="radiogroup">${op("mostrar", "Mostrar", "Aparece normalmente")}${op("desfocar", "Desfocar (recomendado)", "Aparece desfocado com um aviso. Toque para ver.")}${op("ocultar", "Ocultar", "Não aparece no Início, nos perfis nem nos Lampejos")}</div>`,
    { acoes: { sens: async (el) => { definirPref("sensivel", el.dataset.k); await api.salvarConfig({ sensivel: el.dataset.k }).catch(() => {}); toast("Salvo"); render(); } } });
}

const DIAS = ["dom", "seg", "ter", "qua", "qui", "sex", "sáb"];
const fmtMin = (s) => { const m = Math.round(s / 60); return m < 60 ? `${m} min` : `${Math.floor(m / 60)} h ${String(m % 60).padStart(2, "0")}`; };
export function telaTempo() {
  const t = tempoPorDia(); const dias = Array.from({ length: 7 }, (_, i) => { const d = new Date(); d.setDate(d.getDate() - 6 + i); const k = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`; return { k, d, s: t[k] || 0 }; });
  const max = Math.max(600, ...dias.map((x) => x.s)); const usados = dias.filter((x) => x.s > 0); const media = usados.length ? dias.reduce((a, x) => a + x.s, 0) / 7 : 0;
  return tela("Seu tempo na Clareira", `<div class="cfg-num"><div><b>${fmtMin(media)}</b><small>média por dia (7 dias)</small></div><div><b>${fmtMin(dias[6].s)}</b><small>hoje</small></div></div>
    <div class="cartao"><div class="cfg-graf" role="img" aria-label="Uso por dia nos últimos 7 dias">${dias.map((x, i) => `<div class="${i === 6 ? "hoje" : ""}"><b>${x.s >= 60 ? fmtMin(x.s) : ""}</b><i style="height:${Math.max(3, Math.round((x.s / max) * 100))}%"></i><small>${i === 6 ? "hoje" : DIAS[x.d.getDay()]}</small></div>`).join("")}</div>
      <p class="dica pad" style="padding:10px 14px 12px">Contado só neste aparelho, enquanto o app está aberto na tela. Não vai para o servidor.</p></div>
    ${sec("Lembrete de pausa")}
    <div class="pad"><div class="seg" role="radiogroup" style="flex-wrap:wrap">${[[0, "Desligado"], [15, "15 min"], [30, "30 min"], [45, "45 min"], [60, "60 min"], [90, "90 min"]].map(([v, l]) => `<button role="radio" class="${+pref("pausa") === v ? "on" : ""}" aria-checked="${+pref("pausa") === v}" data-a="pausa" data-v="${v}">${l}</button>`).join("")}</div>
      <p class="dica" style="margin-top:6px">Depois desse tempo de uso seguido, um aviso gentil sugere uma pausa.${+pref("pausa") ? ` <a href="#" data-a="testarPausa" style="color:var(--azul);font-weight:700">Ver como fica</a>` : ""}</p></div>
    ${sec("Dicas para um uso saudável")}<div class="cfg-dicas">
      <p>${icon("moon")}Deixe o celular longe da cama uma hora antes de dormir.</p>
      <p>${icon("bell")}Desligue notificações que não fazem falta em Configurações › Notificações.</p>
      <p>${icon("mute")}Silencie contas que te fazem mal. Elas não ficam sabendo.</p>
      <p>${icon("users")}Prefira conversar e marcar Encontros a só rolar o Início.</p>
      <p>${icon("smile")}Se a rede estiver pesando, tudo bem dar um tempo. A Clareira continua aqui.</p></div>`,
    { acoes: { pausa: (el) => { definirPref("pausa", +el.dataset.v); toast(+el.dataset.v ? `Lembrete a cada ${el.dataset.v} min de uso` : "Lembrete desligado"); render(); }, testarPausa: (_, e) => { e?.preventDefault?.(); avisoPausa(+pref("pausa")); } } });
}

// ======================= COMO VOCÊ USA =======================
export function telaAparencia() {
  const t = localStorage.getItem("clareira-tema") || "sistema", cor = pref("cor"); const eu = api.eu();
  return tela("Aparência", `<div class="cfg-previa" aria-label="Prévia"><div class="pv-l">${av(eu, 40)}<span class="meio"><b translate="no">${esc(eu.nome)}</b><small>agora · prévia</small></span></div>
      <p>Assim ficam os botões, os <a href="#/aparencia" data-a="nada">links</a> e os destaques do app.</p><div class="pv-a"><span class="btn sm">Seguir</span><span class="btn sm suave">Mensagem</span><span class="chip on">Tudo</span><span class="tag">Novo</span></div></div>
    ${sec("Modo")}<div class="pad">${seg("tema", t, [["claro", "Claro"], ["escuro", "Escuro"], ["sistema", "Automático"]], "tema")}<p class="dica" style="margin-top:6px">Automático segue o modo do celular.</p></div>
    ${sec("Cor do tema")}<div class="cfg-cores" role="radiogroup">${CORES.map(([k, n, hex]) => `<button class="cfg-cor ${cor === k ? "on" : ""}" role="radio" aria-checked="${cor === k}" data-a="cor" data-k="${k}"><i style="background:${hex}"></i>${n}</button>`).join("")}</div>`,
    { acoes: {
      nada: () => {},
      tema: (el) => { localStorage.setItem("clareira-tema", el.dataset.v); aplicarTema(); render(); },
      cor: (el) => { definirPref("cor", el.dataset.k); aplicarCor(el.dataset.k); render(); },
    } });
}

export async function telaNotificacoesAjustes() {
  const [d, push] = await Promise.all([api.meusDados(), estadoPush().catch(() => ({ ok: false, motivo: "Indisponível" }))]); const n = d.config?.notif || {};
  const on = (...ks) => ks.every((k) => n[k] !== false);
  const ch = (ks, t, desc, ic) => `<label class="linha alternar">${icon(ic)}<span class="meio"><b>${t}</b>${desc ? `<small>${desc}</small>` : ""}</span><input type="checkbox" class="chave" data-k="${ks}" ${on(...ks.split(",")) ? "checked" : ""}></label>`;
  return tela("Notificações", `${sec("No celular")}
    <div class="cartao">${push.ok ? `<label class="linha alternar">${icon("bell")}<span class="meio"><b>Notificações push</b><small>${push.bloqueado ? "Bloqueadas nas configurações do aparelho" : "Avisos com o app fechado. Seguem as escolhas abaixo."}</small></span><input type="checkbox" class="chave" id="chPush" ${push.ativo ? "checked" : ""} ${push.bloqueado ? "disabled" : ""}></label>`
      : `<div class="linha">${icon("bell")}<span class="meio"><b>Notificações push</b><small>${esc(push.motivo)}</small></span></div>`}
      ${ch("mensagens", "Mensagens no push", "Mensagens sempre aparecem no ícone de conversa", "chat")}</div>
    ${sec("O que avisar no sininho")}
    <div class="cartao" id="notifs">
      ${ch("curtidas,comentarios", "Curtidas e comentários", "", "heart")}
      ${ch("compartilhamentos", "Compartilhamentos", "Quando repostam seus posts", "repost")}
      ${ch("seguidores", "Novos seguidores", "E pedidos para seguir", "userplus")}
      ${ch("conexoes", "Conexões", "Pedidos de conexão e conexões aceitas", "users")}
      ${ch("grupos", "Entradas nos seus grupos", "", "compass")}
      ${ch("mencoes", "Menções", "Quando escrevem seu @usuário", "chat")}
      ${ch("respostas", "Respostas aos seus comentários", "", "comment")}
      ${ch("curtidas_comentarios", "Curtidas nos seus comentários", "", "heart")}
      ${ch("reacoes_claroes", "Reações aos seus Clarões", "", "smile")}
      ${ch("marcacoes", "Marcações em posts", "", "marcado")}
      ${ch("encontros", "Encontros", "Presenças, conversa e lembrete 1 dia antes", "calendario")}
    </div><p class="dica pad">Desligado, o aviso não aparece no sininho nem no celular.</p>`,
    { depois: (t) => {
      $$(".chave[data-k]", t).forEach((c) => c.addEventListener("change", async () => { const mud = {}; for (const k of c.dataset.k.split(",")) mud[k] = c.checked; await api.salvarConfig({ notif: mud }); toast("Salvo"); }));
      $("#chPush", t)?.addEventListener("change", async (e) => { const c = e.target; c.disabled = true;
        try { if (c.checked) { await ativarPush(); toast("Pronto! Você vai receber notificações neste aparelho."); } else { await desativarPush(); toast("Notificações desligadas neste aparelho"); } }
        catch (err) { c.checked = !c.checked; toast(err.message); } finally { c.disabled = false; } });
    } });
}

export function telaToques() {
  const p = prefs();
  return tela("Toques e vibração", `<div class="cartao" style="margin-top:6px">${chave("chVib", p.vibrar, "Vibrar ao interagir", "Ao curtir, reagir, tirar foto e trocar de aba", "smile")}
      ${chave("chDuplo", p.toqueDuplo, "Toque duplo para curtir", "Toque duas vezes numa foto, vídeo ou Lampejo", "heart")}</div>
    <div class="pad" style="padding:14px"><button class="btn suave bloco" data-a="testarVib">${icon("smile")}Testar vibração</button><p class="dica" id="vibInfo" style="margin-top:8px"></p></div>`,
    { depois: (t) => { $("#chVib", t).addEventListener("change", (e) => { definirPref("vibrar", e.target.checked); if (e.target.checked) vibrar(); toast("Salvo"); }); $("#chDuplo", t).addEventListener("change", (e) => { definirPref("toqueDuplo", e.target.checked); toast("Salvo"); }); },
      acoes: { testarVib: async () => { const ok = await vibrar(true, true); $("#vibInfo").textContent = ok ? "Sentiu? Se não, confira se o celular não está no modo silencioso sem vibração." : "Este aparelho ou navegador não deixa vibrar. No app instalado no Android funciona."; } } });
}

export function telaCameraAjustes() {
  const p = prefs();
  return tela("Câmera", `<div class="cartao" style="margin-top:6px">${chave("chGrade", p.grade, "Mostrar grade", "Linhas da regra dos terços para enquadrar", "grade")}
      ${chave("chEsp", p.espelhar, "Espelhar câmera frontal", "Na selfie, a tela mostra como num espelho", "virar")}
      ${chave("chHd", p.hd, "Alta qualidade (1080p)", "Imagem mais nítida, arquivo maior", "video")}</div>
    <p class="dica pad">Na câmera: pinça para dar zoom, toque duplo para virar a câmera, flash, temporizador de 3 ou 10 segundos e filtros.</p>
    <div class="pad" style="padding:14px"><a class="btn suave bloco" href="#/gravar">${icon("camera")}Abrir câmera</a></div>`,
    { depois: (t) => { for (const [id, k] of [["#chGrade", "grade"], ["#chEsp", "espelhar"], ["#chHd", "hd"]]) $(id, t).addEventListener("change", (e) => { definirPref(k, e.target.checked); toast("Salvo"); }); } });
}

export function telaReproducao() {
  const p = prefs();
  return tela("Reprodução e dados", `<div class="cartao" style="margin-top:6px">${chave("chAuto", p.autoplay, "Reproduzir vídeos automaticamente", "Vídeos e Lampejos começam sozinhos quando aparecem", "play", p.economia ? "disabled" : "")}
      ${chave("chMudo", p.semSom, "Começar vídeos sem som", "Toque pausa. Segure para ligar ou desligar o som.", "mudo")}
      ${chave("chEco", p.economia, "Economia de dados", "Nada toca sozinho e os vídeos só carregam quando você toca", "caixa")}</div>
    <p class="dica pad">Útil no 4G ou com pacote de dados pequeno.</p>`,
    { depois: (t) => { $("#chAuto", t).addEventListener("change", (e) => { definirPref("autoplay", e.target.checked); toast("Salvo"); }); $("#chMudo", t).addEventListener("change", (e) => { definirPref("semSom", e.target.checked); toast("Salvo"); });
      $("#chEco", t).addEventListener("change", (e) => { definirPref("economia", e.target.checked); toast(e.target.checked ? "Economia de dados ligada" : "Economia de dados desligada"); render(); }); } });
}

export function telaIdioma() {
  const atual = idioma();
  return tela("Idioma", `<div class="cartao" role="radiogroup" style="margin-top:6px">${IDIOMAS.map(([k, n, d]) => `<button class="linha motivo" data-a="idioma" data-k="${k}" role="radio" aria-checked="${atual === k}" translate="no"><span class="meio"><b>${n}</b><small>${d}</small></span><span class="radio"></span></button>`).join("")}</div>
    <p class="dica pad">Muda o app inteiro na hora. Posts, comentários e mensagens continuam no idioma em que foram escritos.</p>`,
    { acoes: { idioma: (el) => { definirIdioma(el.dataset.k); render(); } } });
}

// ======================= MAIS INFO =======================
const FAQ = [
  ["Como denunciar um post, comentário ou perfil?", "Toque em ⋯ no post, em “mais” no comentário ou em ⋯ no perfil e escolha Denunciar. Escolha o motivo e envie. A denúncia é anônima: a pessoa não fica sabendo quem denunciou. A moderação analisa e pode ocultar o conteúdo ou suspender a conta."],
  ["Como bloquear alguém?", "Abra o perfil da pessoa, toque em ⋯ e em Bloquear. Vocês deixam de se ver (perfil, posts e Clarões), ela não consegue te mandar mensagem e sai dos seus melhores amigos e conexões. Ela não é avisada. Para desfazer, vá em Configurações › Contas bloqueadas."],
  ["Quem pode usar a Clareira?", "Só maiores de 18 anos. Pedimos a data de nascimento no cadastro e não aceitamos contas de menores. Se você souber de uma conta de menor de idade, denuncie o perfil."],
  ["Como controlo quem vê o que eu posto?", "Na hora de postar, escolha “Qualquer pessoa” ou “Só conexões”. Para Clarões, escolha “Todos” ou “Melhores amigos”. Em Configurações › Privacidade você define quem manda mensagem, quem comenta, se podem compartilhar seus posts, se você aparece na busca e se o número de curtidas fica escondido. Com a conta privada, só quem você aprovar vê seus posts."],
  ["Qual a diferença entre seguir e conexão?", "Seguir é de um lado só: você vê os posts da pessoa. Conexão é dos dois lados e só vale quando a outra pessoa aceita. Algumas escolhas de privacidade usam as conexões (por exemplo, “Só conexões podem comentar”)."],
  ["Silenciar é a mesma coisa que bloquear?", "Não. Silenciar só tira a pessoa do seu Início, dos Lampejos e dos Clarões, sem deixar de seguir e sem ela saber. Bloquear corta tudo dos dois lados."],
  ["Como excluo minha conta?", "Configurações › Excluir conta. Confirme com a senha. A conta fica escondida por 30 dias e você pode voltar atrás entrando de novo. Depois disso, tudo é apagado de vez."],
];
export function telaAjuda() {
  return tela("Central de ajuda", `<div style="padding-top:6px">${FAQ.map(([p, r]) => `<details class="faq"><summary>${icon("info")}<span>${p}</span>${icon("chevdown")}</summary><p>${r}</p></details>`).join("")}</div>
    <div class="cartao" style="margin-top:6px"><a class="linha" href="mailto:${CONTATO}?subject=Ajuda%20Clareira">${icon("chat")}<span class="meio"><b>Fale com a gente</b><small>Respondemos por e-mail</small></span>${seta()}</a></div>`);
}
export function telaTermosPrivacidade() {
  return tela("Termos e privacidade", `<div class="cartao" style="margin-top:6px">${link("#/termos", "doc", "Termos de Uso", `Versão de ${VERSAO_TERMOS}`)}${link("#/politica-privacidade", "shield", "Política de Privacidade", "Como cuidamos dos seus dados (LGPD)")}${link("#/conta-info", "check", "Quando você aceitou", "Veja em Informações da conta")}</div>
    <p class="dica pad">São os mesmos textos que você aceitou ao criar a conta.</p>`);
}
const legal = (titulo, secoes) => ({ nav: "perfil", semBarra: true, html: `${topo(titulo, { voltar: api.eu() ? "#/termos-privacidade" : "#/cadastrar" })}<article class="texto-legal">${secoes.map(([h, p]) => `<h3>${h}</h3><p>${esc(p)}</p>`).join("")}<p class="dica">Versão em vigor: ${VERSAO_TERMOS}.</p></article>` });
export const telaTermos = () => legal("Termos de Uso", TERMOS);
export const telaPolitica = () => legal("Política de Privacidade", POLITICA);

// ======================= EXCLUIR CONTA (30 dias para voltar atrás) =======================
export function telaExcluir() {
  return tela("Excluir conta", `<div class="form"><div class="aviso perigo">${icon("trash")}<div><b>Você tem 30 dias para mudar de ideia.</b><br>A conta fica desativada e escondida na hora. Se você entrar nesses 30 dias, pode cancelar. Depois disso, perfil, posts, comentários, mensagens, conexões e arquivos são apagados de vez.</div></div>
      <label class="campo"><span>Para confirmar, digite sua senha</span><span class="senha-campo"><input class="entrada" id="excSenha" type="password" autocomplete="current-password"><button type="button" class="ver" data-a="verSenha" aria-label="Mostrar senha">${icon("eye")}</button></span></label>
      <p class="erro" role="alert"></p>
      <button class="btn perigo bloco" data-a="excluir">${icon("trash")}Excluir minha conta</button>
      <a class="btn suave bloco" href="#/ajustes" data-voltar>Cancelar</a></div>`,
    { acoes: {
      verSenha: (el) => { const i = el.previousElementSibling; i.type = i.type === "password" ? "text" : "password"; },
      excluir: async (el) => { const s = $("#excSenha").value; if (!s) { $(".erro").textContent = "Digite sua senha."; return; }
        if (!confirm("Desativar a conta agora? Ela será apagada de vez em 30 dias.")) return; el.classList.add("carregando");
        try { const t = await api.agendarExclusao(s); await api.sair(); aoSair(); toast(`Conta desativada. Ela será apagada em ${dataLonga(t)}.`); trocar("#/boas-vindas"); }
        catch (e) { $(".erro").textContent = e.message; el.classList.remove("carregando"); } },
    } });
}
// aparece quando a pessoa entra durante os 30 dias
export function telaExclusaoAgendada() {
  const eu = api.eu(); if (!eu?.exclusao_em) return { redirecionar: "#/inicio" };
  return { semBarra: true, html: `<div class="gate">${icon("trash").replace("<svg", '<svg style="width:44px;height:44px;color:var(--vermelho)"')}<h2>Sua conta está marcada para exclusão</h2>
    <p>Ela será apagada de vez em <b>${dataLonga(eu.exclusao_em)}</b>. Até lá, ela fica escondida: ninguém vê seu perfil nem seus posts.</p>
    <button class="btn bloco" data-a="cancelarExc">${icon("check")}Cancelar exclusão</button>
    <button class="btn suave bloco" data-a="esperarExc">${icon("duracao")}Esperar os 30 dias</button>
    <button class="btn perigo bloco suave-perigo" data-a="agoraExc">${icon("trash")}Excluir agora</button>
    <p class="dica">“Esperar os 30 dias” só sai da conta; a exclusão continua marcada. “Excluir agora” apaga tudo na hora, sem volta.</p></div>`,
    acoes: {
      cancelarExc: async (el) => { el.classList.add("carregando"); await api.cancelarExclusao(); await recalcularGate(); toast("Exclusão cancelada. Que bom ter você de volta 💙"); trocar("#/inicio"); },
      esperarExc: async () => { await api.sair(); aoSair(); trocar("#/boas-vindas"); },
      agoraExc: async (el) => { if (!confirm("Apagar a conta e tudo o que é seu agora? Não tem volta.")) return; el.classList.add("carregando");
        try { await api.excluirConta(); aoSair(); toast("Conta excluída. Até logo 💙"); location.hash = "#/boas-vindas"; location.reload(); } catch (e) { el.classList.remove("carregando"); toast(e.message); } },
    } };
}
// aparece quando falta a data de nascimento ou o aceite dos Termos (contas antigas e login com Google)
export async function telaConfirmarDados() {
  const d = await api.meusDados().catch(() => ({}));
  const max = new Date(new Date().setFullYear(new Date().getFullYear() - 18)).toISOString().slice(0, 10);
  return { semBarra: true, html: `<form class="gate" data-a="confirmar" novalidate>${icon("shield").replace("<svg", '<svg style="width:44px;height:44px;color:var(--azul)"')}<h2>Confirme seus dados</h2>
    <p>A Clareira agora é só para maiores de 18 anos e atualizou os Termos de Uso e a Política de Privacidade.</p>
    <label class="campo"><span>Data de nascimento</span><input class="entrada" name="nascimento" type="date" max="${max}" min="1900-01-01" value="${esc(d.nascimento || "")}" required></label>
    <label style="display:flex;gap:10px;align-items:flex-start;font-size:13.5px;color:var(--tinta-2)"><input type="checkbox" name="aceito" style="margin-top:3px;width:18px;height:18px;accent-color:var(--azul)">
      <span>Tenho 18 anos ou mais e li e aceito os <a href="#/termos" style="color:var(--azul);font-weight:700">Termos de Uso</a> e a <a href="#/politica-privacidade" style="color:var(--azul);font-weight:700">Política de Privacidade</a>.</span></label>
    <p class="erro" role="alert"></p><button class="btn bloco" type="submit">Continuar</button><button type="button" class="btn suave bloco" data-a="sairGate">Sair</button></form>`,
    acoes: {
      sairGate: async () => { await api.sair(); aoSair(); trocar("#/boas-vindas"); },
      confirmar: async (f) => { const err = f.querySelector(".erro"); err.textContent = ""; const n = f.nascimento.value;
        if (!n) { err.textContent = "Informe sua data de nascimento."; return; }
        if (n > max) { err.textContent = "Você precisa ter 18 anos ou mais para usar a Clareira."; return; }
        if (!f.aceito.checked) { err.textContent = "Para continuar, aceite os Termos e a Política de Privacidade."; return; }
        try { await api.confirmarDados({ nascimento: n }); await recalcularGate(); toast("Obrigado! Tudo certo."); trocar("#/inicio"); } catch (e) { err.textContent = e.message; } },
    } };
}

// ======================= QR CODE =======================
export async function telaQR({ u }) {
  const p = await api.perfil(u); if (!p) return { redirecionar: "#/perfil" }; const url = linkPerfil(p.usuario);
  return { nav: "perfil", semBarra: true, html: `${topo("Compartilhar perfil", { voltar: `#/perfil/${esc(p.usuario)}` })}
    <div class="qr-box"><div class="qr" aria-label="QR code do perfil">${await qrSVG(url)}</div><b translate="no">@${esc(p.usuario)}</b><small translate="no">${esc(url)}</small></div>
    <p class="dica pad" style="text-align:center">Mostre este código: quem ler com a câmera em Buscar › Ler QR abre o perfil.</p>
    <div class="pad" style="display:grid;gap:10px;padding:14px"><button class="btn bloco" data-a="enviarLink">${icon("send")}Enviar link</button><button class="btn suave bloco" data-a="copiarLink">${icon("link")}Copiar link</button></div>`,
    acoes: {
      enviarLink: async () => { if (navigator.share) { try { await navigator.share({ title: `${p.nome} na Clareira`, url }); } catch { /* cancelou */ } } else { try { await navigator.clipboard.writeText(url); toast("Link copiado"); } catch { toast(url); } } },
      copiarLink: async () => { try { await navigator.clipboard.writeText(url); toast("Link copiado"); } catch { toast(url); } },
    } };
}
export function telaLerQR() {
  let stream = null, raf = 0, parado = false;
  return { nav: "inicio", semBarra: true, html: `${topo("Ler QR code", { voltar: "#/buscar" })}
    <div class="qr-ler"><video id="qrV" playsinline muted></video><div class="mira"></div></div>
    <p class="dica pad" id="qrInfo" style="text-align:center">Aponte a câmera para o QR code de um perfil da Clareira.</p>
    <div class="pad" style="padding:6px 14px"><label class="btn suave bloco" for="qrArq">${icon("galeria")}Ler de uma foto</label><input type="file" id="qrArq" accept="image/*" hidden></div>`,
    depois: (t) => {
      const info = $("#qrInfo", t); const cv = document.createElement("canvas"); const ctx = cv.getContext("2d", { willReadFrequently: true });
      const achou = (txt) => { const u = usuarioDoQR(txt); if (!u) { info.textContent = "Esse QR code não é de um perfil da Clareira."; return false; } parado = true; vibrar(); trocar(`#/perfil/${u}`); return true; };
      const ler = async (src, w, h) => { cv.width = w; cv.height = h; ctx.drawImage(src, 0, 0, w, h);
        if ("BarcodeDetector" in window) { try { const r = await new window.BarcodeDetector({ formats: ["qr_code"] }).detect(cv); if (r[0]) return r[0].rawValue; } catch { /* usa o jsQR */ } }
        const { default: jsQR } = await import("jsqr"); return jsQR(ctx.getImageData(0, 0, w, h).data, w, h)?.data || null; };
      const v = $("#qrV", t);
      (async () => { try { stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: "environment" } }); v.srcObject = stream; await v.play();
        const passo = async () => { if (parado) return; if (v.readyState >= 2) { const w = 480, h = Math.round(480 * v.videoHeight / v.videoWidth) || 480; const txt = await ler(v, w, h).catch(() => null); if (txt && achou(txt)) return; } raf = setTimeout(passo, 250); }; passo();
      } catch { info.textContent = "Câmera indisponível. Você pode ler o QR de uma foto."; } })();
      $("#qrArq", t).addEventListener("change", async (e) => { const f = e.target.files[0]; if (!f) return; const img = new Image(); img.src = URL.createObjectURL(f); await img.decode().catch(() => {});
        const k = Math.min(1, 1000 / Math.max(img.width, img.height)); const txt = await ler(img, Math.round(img.width * k), Math.round(img.height * k)).catch(() => null); if (!txt || !achou(txt)) info.textContent = txt ? info.textContent : "Não achei um QR code nessa foto."; });
      return () => { parado = true; clearTimeout(raf); stream?.getTracks().forEach((x) => x.stop()); };
    } };
}
