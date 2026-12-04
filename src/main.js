// Clareira — app. Roteador por hash, casca (barra inferior) e ações globais.
import "./estilo.css";
import { api } from "./api/index.js";
import { $, $$, icon, toast, folhaOpcoes, carregando, esc, fecharFolha } from "./ui.js";
import * as conta from "./telas/conta.js";
import * as inicio from "./telas/inicio.js";
import * as postar from "./telas/postar.js";
import * as perfil from "./telas/perfil.js";
import * as grupos from "./telas/grupos.js";
import * as mensagens from "./telas/mensagens.js";
import * as extras from "./telas/extras.js";
import * as seguranca from "./telas/seguranca.js";
import { App } from "@capacitor/app";
import * as claroes from "./telas/claroes.js";
import * as lampejos from "./telas/lampejos.js";
import * as encontros from "./telas/encontros.js";
import * as ajustes from "./telas/ajustes.js";
import * as v05 from "./v05.js";
import * as v06 from "./v06.js";
import * as cfg from "./telas/configuracoes.js";
import "./i18n.js";

// ---------- tema: segue o sistema; Ajustes pode fixar ----------
export function aplicarTema() {
  const t = localStorage.getItem("clareira-tema") || "sistema";
  if (t === "sistema") document.documentElement.removeAttribute("data-tema"); else document.documentElement.setAttribute("data-tema", t);
  const escuro = t === "escuro" || (t === "sistema" && matchMedia("(prefers-color-scheme: dark)").matches);
  $('meta[name="theme-color"]')?.setAttribute("content", escuro ? "#0F1626" : "#F4F7FD");
}
aplicarTema();
matchMedia("(prefers-color-scheme: dark)").addEventListener?.("change", aplicarTema);

// ---------- histórico: cada tela é uma entrada; "voltar" volta para a tela anterior e só sai do app no Início ----------
let posI = 0; // posição desta entrada no histórico do app (0 = primeira)
const RAIZES = new Set(["#/inicio", "#/boas-vindas"]);
export const ehRaiz = () => RAIZES.has((location.hash || "#/inicio").split("?")[0]);
// tela "mãe" de cada rota, para quando não há tela anterior (ex.: abriu o app direto num link)
export function telaMae(hash = location.hash) {
  const [c] = hash.replace(/^#\/?/, "").split("?"); const s = c.split("/");
  const mapa = { chat: "#/mensagens", "nova-conversa": "#/mensagens", ajustes: "#/perfil", "nova-senha": "#/ajustes", bloqueados: "#/ajustes", moderacao: "#/ajustes",
    "editar-perfil": "#/perfil", "criar-grupo": "#/grupos", entrar: "#/boas-vindas", cadastrar: "#/boas-vindas", recuperar: "#/entrar", gravar: "#/lampejos", "lampejo-novo": "#/gravar",
    painel: "#/perfil", pedidos: "#/perfil", destaque: "#/perfil", encontros: "#/grupos", encontro: "#/encontros", "novo-encontro": "#/encontros",
    privacidade: "#/ajustes", "ajustes-notificacoes": "#/ajustes", "ajustes-conversas": "#/ajustes", "ajustes-dados": "#/ajustes", sobre: "#/ajustes", termos: "#/termos-privacidade", "politica-privacidade": "#/termos-privacidade", "excluir-conta": "#/ajustes", revisoes: "#/moderacao", suspensa: "#/inicio",
    "conta-info": "#/ajustes", "senha-seguranca": "#/ajustes", conexoes: "#/ajustes", "melhores-amigos": "#/ajustes", silenciados: "#/ajustes", "conteudo-sensivel": "#/ajustes", "seu-tempo": "#/ajustes", aparencia: "#/ajustes",
    toques: "#/ajustes", "ajustes-camera": "#/ajustes", reproducao: "#/ajustes", idioma: "#/ajustes", ajuda: "#/ajustes", "termos-privacidade": "#/ajustes", qr: "#/perfil", "ler-qr": "#/buscar", exclusao: "#/inicio", "confirmar-dados": "#/inicio", "editar-legenda": "#/inicio" };
  if (s[0] === "grupo") return s.length > 2 ? `#/grupo/${s[1]}` : "#/grupos";
  if (s[0] === "perfil" && s.length > 2) return `#/perfil/${s[1]}`;
  if (s[0] === "nova-senha" && !logado) return "#/boas-vindas";
  if ((s[0] === "termos" || s[0] === "politica-privacidade") && !logado) return "#/cadastrar";
  return mapa[s[0]] || (logado ? "#/inicio" : "#/boas-vindas");
}
// troca a tela atual sem criar entrada nova (substitui location.replace)
export function trocar(hash) { history.replaceState({ i: posI }, "", hash); render(); }
export function voltar(destino) {
  if (posI > 0) history.back();
  else trocar(destino || telaMae());
}

// ---------- rotas ----------
const ROTAS = [
  ["boas-vindas", conta.boasVindas, { publica: true }], ["entrar", conta.entrar, { publica: true }], ["cadastrar", conta.cadastrar, { publica: true }],
  ["recuperar", conta.recuperar, { publica: true }], ["nova-senha", conta.novaSenha],
  ["inicio", inicio.telaInicio], ["post/:id", inicio.telaPost], ["postar", postar.telaPostar],
  ["buscar", extras.telaBuscar], ["notificacoes", extras.telaNotificacoes], ["ajustes", cfg.telaConfiguracoes],
  ["perfil", perfil.telaPerfil], ["perfil/:u", perfil.telaPerfil], ["perfil/:u/:lista", perfil.telaConexoes], ["editar-perfil", perfil.telaEditar],
  ["grupos", grupos.telaGrupos], ["criar-grupo", grupos.telaCriarGrupo], ["grupo/:id", grupos.telaGrupo], ["grupo/:id/membros", grupos.telaMembros], ["grupo/:id/editar", grupos.telaEditarGrupo],
  ["mensagens", mensagens.telaMensagens], ["nova-conversa", mensagens.telaNovaConversa], ["chat/:id", mensagens.telaChat],
  ["denunciar/:tipo/:id", seguranca.telaDenunciar], ["bloqueados", cfg.telaBloqueadas], ["moderacao", seguranca.telaModeracao], ["clarao/:autor", claroes.telaClarao],
  ["painel", perfil.telaPainel], ["pedidos", perfil.telaPedidos], ["destaque/:id", perfil.telaDestaque],
  ["encontros", encontros.telaEncontros], ["encontro/:id", encontros.telaEncontro], ["novo-encontro", encontros.telaNovoEncontro],
  ["privacidade", cfg.telaPrivacidade], ["ajustes-notificacoes", cfg.telaNotificacoesAjustes], ["ajustes-conversas", cfg.telaPrivacidade], ["ajustes-dados", ajustes.telaDados], ["sobre", ajustes.telaSobre], ["termos", cfg.telaTermos, { livre: true, aberta: true }], ["politica-privacidade", cfg.telaPolitica, { livre: true, aberta: true }],
  ["excluir-conta", cfg.telaExcluir], ["revisoes", ajustes.telaRevisoes], ["suspensa", ajustes.telaSuspensa],
  ["conta-info", cfg.telaInfoConta], ["senha-seguranca", cfg.telaSenha], ["conexoes", cfg.telaConexoesPedidos], ["melhores-amigos", cfg.telaMelhoresAmigos], ["silenciados", cfg.telaSilenciadas],
  ["conteudo-sensivel", cfg.telaSensivel], ["seu-tempo", cfg.telaTempo], ["aparencia", cfg.telaAparencia], ["toques", cfg.telaToques], ["ajustes-camera", cfg.telaCameraAjustes], ["reproducao", cfg.telaReproducao],
  ["idioma", cfg.telaIdioma], ["ajuda", cfg.telaAjuda], ["termos-privacidade", cfg.telaTermosPrivacidade], ["qr/:u", cfg.telaQR], ["ler-qr", cfg.telaLerQR],
  ["editar-legenda/:id", inicio.telaEditarLegenda], ["exclusao", cfg.telaExclusaoAgendada, { livre: true }], ["confirmar-dados", cfg.telaConfirmarDados, { livre: true }],
  ["lampejos", lampejos.telaLampejos], ["gravar", lampejos.telaGravar], ["lampejo-novo", lampejos.telaLampejoNovo],
];
function achar(hash) {
  const [cam, qs] = hash.replace(/^#\/?/, "").split("?"); const segs = cam.split("/").filter(Boolean);
  const q = Object.fromEntries(new URLSearchParams(qs || ""));
  for (const [pad, fn, opt] of ROTAS) {
    const ps = pad.split("/"); if (ps.length !== segs.length) continue;
    const params = {}; if (ps.every((p, i) => (p.startsWith(":") ? ((params[p.slice(1)] = decodeURIComponent(segs[i])), true) : p === segs[i]))) return { fn, params, q, opt: opt || {} };
  }
  return null;
}

let acoesTela = {}, limparTela = null, versao = 0, logado = false;
export const estado = { contadores: { notificacoes: 0, mensagens: 0 }, gate: null };
export async function recalcularGate() {
  const eu = api.eu(); const d = await api.meusDados().catch(() => null);
  estado.gate = { excluindo: !!eu?.exclusao_em, dados: !!d && (!d.nascimento || !d.termos_em) };
  return estado.gate;
}

// ---------- telas guardadas: o perfil volta do jeito que estava (aba, rolagem, conteúdo) ----------
// Quando você sai do perfil para outra tela, a tela fica guardada (os mesmos elementos, sem refazer). Ao VOLTAR, ela reaparece na hora
// e é atualizada em segundo plano; só muda o que de fato mudou. Nunca é usada quando se abre a tela "do zero".
const ehCacheavel = (h) => /^#\/perfil(\/[^/?]+)?$/.test(h.split("?")[0]);
const vistas = new Map(); let vistaAtual = null; let ehVolta = false; const VISTA_MAX = 4, VISTA_TTL = 10 * 60e3;
export function limparVistas() { vistas.clear(); vistaAtual = null; }
function guardarVista(tela) {
  if (!vistaAtual) return; const v = vistaAtual; vistaAtual = null;
  const fr = document.createDocumentFragment(); const rolagem = window.scrollY; fr.append(...tela.childNodes);
  vistas.delete(v.chave); vistas.set(v.chave, { ...v, nos: fr, rolagem, t: Date.now() });
  while (vistas.size > VISTA_MAX) vistas.delete(vistas.keys().next().value);
}

export async function render() {
  const v = ++versao;
  if (limparTela) { try { limparTela(); } catch { /* nada */ } limparTela = null; }
  fecharFolha();
  const cam0 = (location.hash || "#/inicio").replace(/^#\/?/, "").split("?")[0].split("/")[0];
  const modoAj = /^(ajustes|ajustes-notificacoes|ajustes-conversas|ajustes-dados|privacidade|sobre|termos|politica-privacidade|excluir-conta|nova-senha|bloqueados|moderacao|revisoes|conta-info|senha-seguranca|conexoes|melhores-amigos|silenciados|conteudo-sensivel|seu-tempo|aparencia|toques|ajustes-camera|reproducao|idioma|ajuda|termos-privacidade|exclusao|confirmar-dados)$/.test(cam0);
  document.body.classList.toggle("modo-ajustes", modoAj);
  const m = achar(location.hash || "#/inicio");
  if (!m) { trocar(logado ? "#/inicio" : "#/boas-vindas"); return; }
  if (!m.opt.publica && !m.opt.aberta && !logado) { trocar("#/boas-vindas"); return; } // aberta: Termos e Política, com ou sem conta
  if (m.opt.publica && logado && !location.hash.startsWith("#/nova-senha")) { trocar("#/inicio"); return; }
  // conta marcada para exclusão (30 dias) ou sem data de nascimento / aceite dos Termos: primeiro resolve isso
  if (logado && !m.opt.publica && !m.opt.livre && estado.gate) {
    if (estado.gate.excluindo) { trocar("#/exclusao"); return; }
    if (estado.gate.dados) { trocar("#/confirmar-dados"); return; }
  }
  const tela = $("#tela");
  const hash0 = location.hash || "#/inicio"; const chave = ehCacheavel(hash0) ? hash0.split("?")[0] : null;
  const volta = ehVolta; ehVolta = false; if (cam0 === "idioma") vistas.clear();
  const guardada = volta && chave ? vistas.get(chave) : null;
  if (guardada && Date.now() - guardada.t < VISTA_TTL) { await restaurarVista(v, m, tela, chave, guardada); return; }
  if (guardada) vistas.delete(chave);
  // com uma tela guardável na frente (o perfil), ela fica até a nova estar pronta: sem piscar e sem roda girando por cima
  const t = setTimeout(() => { if (v === versao && !vistaAtual) tela.innerHTML = carregando(); }, modoAj ? 1e9 : 180);
  let res;
  try { res = await m.fn(m.params, m.q); } catch (e) {
    if (!m.opt.publica && !(await api.sessao().catch(() => null))) { clearTimeout(t); aoSair(); trocar("#/boas-vindas"); return; } // sessão expirou
    console.error(e); res = { erro: true, html: `<div class="vazio">${icon("shield")}<b>Não deu para abrir esta tela</b><p>${esc(e.message)}</p><a class="btn sm" href="#/inicio">Voltar ao início</a></div>` }; }
  clearTimeout(t);
  if (v !== versao) return;            // outra navegação começou
  if (res.redirecionar) { trocar(res.redirecionar); return; }
  acoesTela = res.acoes || {};
  const semBarra = !!res.semBarra || !logado;
  tela.className = semBarra ? "sem-barra" : "";
  $("#barra").classList.toggle("oculta", semBarra);
  $$("#barra [data-nav]").forEach((a) => a.classList.toggle("on", a.dataset.nav === res.nav));
  const mesma = !!vistaAtual && vistaAtual.chave === chave;   // a mesma tela se atualizando (ex.: depois de seguir): mantém a rolagem
  if (mesma) vistaAtual = null; else guardarVista(tela);
  const y = window.scrollY;
  tela.innerHTML = res.html;
  if (mesma) window.scrollTo(0, y); else if (!res.manterRolagem) window.scrollTo(0, 0);
  vistaAtual = chave && !res.erro ? { chave, res, cls: tela.className, nav: res.nav, semBarra } : null;
  if (res.depois) limparTela = res.depois(tela) || null;
  atualizarBadges();
}

async function restaurarVista(v, m, tela, chave, c) {
  vistas.delete(chave); guardarVista(tela);
  tela.className = c.cls; $("#barra").classList.toggle("oculta", c.semBarra);
  $$("#barra [data-nav]").forEach((a) => a.classList.toggle("on", a.dataset.nav === c.nav));
  tela.replaceChildren(c.nos); acoesTela = c.res.acoes || {}; vistaAtual = { chave, res: c.res, cls: c.cls, nav: c.nav, semBarra: c.semBarra };
  window.scrollTo(0, c.rolagem); atualizarBadges();
  // atualiza em segundo plano; só troca o que mudou
  try {
    const res2 = await m.fn(m.params, m.q); if (v !== versao) return;
    if (res2.redirecionar) { trocar(res2.redirecionar); return; }
    if (c.res.reidratar?.(res2, tela)) return;
    if (res2.html === c.res.html) return;
    const y = window.scrollY; tela.innerHTML = res2.html; acoesTela = res2.acoes || {}; vistaAtual.res = res2; window.scrollTo(0, y);
  } catch (e) { console.error(e); }
}

// ---------- contadores (badge de mensagens e notificações) ----------
let _badgeT = null;
export function atualizarBadges() {
  clearTimeout(_badgeT);
  _badgeT = setTimeout(async () => {
    if (!logado) return;
    try { estado.contadores = await api.contadores(); } catch { return; }
    const nm = estado.contadores.mensagens, nn = estado.contadores.notificacoes;
    const b = $("#barra .aba-msg .nb"); b.textContent = nm > 99 ? "99+" : nm; b.hidden = !nm;
    $$("[data-badge-notif]").forEach((el) => { el.textContent = nn > 99 ? "99+" : nn; el.hidden = !nn; });
  }, 120);
}

// ---------- ações globais (data-a) ----------
const A = {
  criar: () => folhaOpcoes("Criar", [
    { ic: "star", t: "Clarão · 24 h", d: "Foto, vídeo ou áudio que some em um dia", f: () => (location.hash = "#/postar?destino=clarao&tipo=foto") },
    { ic: "lampejo", t: "Lampejo · vídeo curto", d: "Grave com a câmera, até 60 segundos", f: () => (location.hash = "#/gravar") },
    { ic: "image", t: "Foto", d: "Da galeria ou da câmera", f: () => (location.hash = "#/postar?tipo=foto") },
    { ic: "video", t: "Vídeo", d: "Até 50 MB", f: () => (location.hash = "#/postar?tipo=video") },
    { ic: "mic", t: "Áudio", d: "Grave agora ou envie um arquivo", f: () => (location.hash = "#/postar?tipo=audio") },
    { ic: "edit", t: "Só texto", d: "Um recado para quem te segue", f: () => (location.hash = "#/postar?tipo=texto") },
    { ic: "check", t: "Enquete", d: "Uma pergunta com 2 a 4 opções", f: () => (location.hash = "#/postar?tipo=texto&enquete=1") },
    { ic: "calendario", t: "Encontro", d: "Marque um evento: data, lugar e quem vai", f: () => (location.hash = "#/novo-encontro") },
    { ic: "users", t: "Grupo", d: "Crie um grupo para a sua turma", f: () => (location.hash = "#/criar-grupo") },
  ]),
  ...inicio.acoes,
  ...v05.acoes,
  ...v06.acoes,
};
document.addEventListener("click", (e) => {
  const bt = e.target.closest("a[data-trocar]");
  if (bt) { e.preventDefault(); trocar(bt.getAttribute("href")); return; }
  const bv = e.target.closest("[data-voltar]");
  if (bv) { e.preventDefault(); voltar(bv.getAttribute("href")); return; }
  const el = e.target.closest("[data-a]"); if (!el || el.tagName === "FORM") return;
  const dentro = e.target.closest("a[href], video"); if (dentro && dentro !== el && el.contains(dentro)) return; // link ou vídeo dentro de algo tocável
  const fn = acoesTela[el.dataset.a] || A[el.dataset.a]; if (!fn) return;
  e.preventDefault(); Promise.resolve(fn(el, e)).catch((err) => { console.error(err); toast(err.message || "Algo deu errado"); });
});
document.addEventListener("submit", (e) => {
  const f = e.target.closest("form[data-a]"); if (!f) return; e.preventDefault();
  const fn = acoesTela[f.dataset.a] || A[f.dataset.a]; if (fn) Promise.resolve(fn(f, e)).catch((err) => { console.error(err); toast(err.message || "Algo deu errado"); });
});
addEventListener("hashchange", () => {
  ehVolta = history.state?.i != null && history.state.i < posI;
  if (history.state?.i == null) { posI += 1; history.replaceState({ i: posI }, ""); } else posI = history.state.i; // entrada nova ou volta/avança
  render();
});

// ---------- início ----------
let pararGeral = null;
export async function aoEntrar() {
  logado = true; limparVistas(); document.body.classList.add("logado");
  await recalcularGate().catch(() => {});
  pararGeral?.(); pararGeral = api.assinarGeral(() => atualizarBadges());
  api.lembrarEncontros?.().then((n) => n && atualizarBadges()).catch(() => {});
}
export function aoSair() { limparVistas(); logado = false; estado.gate = null; document.body.classList.remove("logado"); pararGeral?.(); pararGeral = null; }

async function iniciar() {
  $("#barra").innerHTML = `
    <a class="aba" data-nav="inicio" href="#/inicio">${icon("home")}Início</a>
    <a class="aba" data-nav="grupos" href="#/grupos">${icon("compass")}Grupos</a>
    <button class="aba aba-mais" data-a="criar" aria-label="Criar post ou grupo"><span>${icon("plus")}</span></button>
    <a class="aba aba-msg" data-nav="mensagens" href="#/mensagens">${icon("chat")}Mensagens<b class="nb" hidden></b></a>
    <a class="aba" data-nav="perfil" href="#/perfil">${icon("user")}Perfil</a>`;
  const recuperando = /type=recovery/.test(location.hash + location.search); // link de "esqueci a senha" do e-mail
  await api.pronto;
  try { if (await api.sessao()) await aoEntrar(); } catch (e) { console.error(e); }
  api.aoMudarSessao(async (ev) => {
    if (ev === "SIGNED_OUT" && logado) { aoSair(); location.hash = "#/boas-vindas"; }
    if (ev === "PASSWORD_RECOVERY") location.hash = "#/nova-senha";
  });
  if (history.state?.i == null) history.replaceState({ i: 0 }, ""); posI = history.state.i;
  if (recuperando && logado) history.replaceState({ i: posI }, "", "#/nova-senha");
  else if (!location.hash || /access_token|error_description/.test(location.hash)) history.replaceState({ i: posI }, "", logado ? "#/inicio" : "#/boas-vindas");
  else if (posI === 0 && logado && !ehRaiz() && achar(location.hash) && !achar(location.hash).opt.publica) {
    // abriu direto numa tela interna: coloca o Início "embaixo" para o voltar não fechar o app
    // (e a tela "mãe" no meio: conversa → Mensagens → Início)
    const alvo = location.hash, mae = telaMae(alvo); history.replaceState({ i: 0 }, "", "#/inicio"); posI = 0;
    if (!RAIZES.has(mae) && mae !== alvo.split("?")[0]) history.pushState({ i: ++posI }, "", mae);
    history.pushState({ i: ++posI }, "", alvo);
  }
  ligarVoltarAndroid();
  try { await render(); } finally { tirarSplash(); }
}
// tela de abertura (folha animada): sem espera fixa. Sai assim que a sessão foi checada e a primeira tela está pronta.
// Se o carregamento demorar, ela continua (nunca fica em branco); por segurança sai sozinha em 8 s.
let splashFora = false;
export const msSplash = { valor: null };
function tirarSplash() {
  if (splashFora) return; splashFora = true; msSplash.valor = Math.round(performance.now()); window.__msSplash = msSplash.valor;
  const sp = document.getElementById("splash");
  if (sp) { sp.classList.add("sai"); setTimeout(() => sp.remove(), 250); }
  if (globalThis.Capacitor?.isNativePlatform?.()) import("@capacitor/splash-screen").then(({ SplashScreen }) => SplashScreen.hide({ fadeOutDuration: 150 })).catch(() => {});
}
setTimeout(tirarSplash, 8000);
iniciar().catch((e) => { console.error(e); tirarSplash(); });

// botão/gesto "voltar" do Android no app instalado (Capacitor): volta uma tela; só sai do app no Início
function ligarVoltarAndroid() {
  if (!globalThis.Capacitor?.isNativePlatform?.()) return;
  // volta do login com Google: br.clareira.app://entrar#access_token=...
  App.addListener("appUrlOpen", async ({ url }) => {
    if (!url?.startsWith("br.clareira.app://entrar")) return;
    try { const { Browser } = await import("@capacitor/browser"); Browser.close().catch(() => {}); } catch { /* sem plugin */ }
    try { if (await api.concluirLoginNativo(url)) { await aoEntrar(); trocar("#/inicio"); } } catch (e) { toast(e.message); }
  });
  App.addListener("backButton", () => {
    if (document.querySelector("#veu")) { fecharFolha(); return; }
    if (ehRaiz()) { App.exitApp(); return; }
    voltar();
  });
}

// PWA: instala o service worker (funciona offline para abrir o app e guarda a casca)
if ("serviceWorker" in navigator && import.meta.env.PROD && !globalThis.Capacitor?.isNativePlatform?.()) addEventListener("load", () => navigator.serviceWorker.register("./sw.js").catch(() => {}));
