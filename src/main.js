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
import * as claroes from "./telas/claroes.js";

// ---------- tema: segue o sistema; Ajustes pode fixar ----------
export function aplicarTema() {
  const t = localStorage.getItem("clareira-tema") || "sistema";
  if (t === "sistema") document.documentElement.removeAttribute("data-tema"); else document.documentElement.setAttribute("data-tema", t);
  const escuro = t === "escuro" || (t === "sistema" && matchMedia("(prefers-color-scheme: dark)").matches);
  $('meta[name="theme-color"]')?.setAttribute("content", escuro ? "#0F1626" : "#F4F7FD");
}
aplicarTema();
matchMedia("(prefers-color-scheme: dark)").addEventListener?.("change", aplicarTema);

// ---------- rotas ----------
const ROTAS = [
  ["boas-vindas", conta.boasVindas, { publica: true }], ["entrar", conta.entrar, { publica: true }], ["cadastrar", conta.cadastrar, { publica: true }],
  ["recuperar", conta.recuperar, { publica: true }], ["nova-senha", conta.novaSenha],
  ["inicio", inicio.telaInicio], ["post/:id", inicio.telaPost], ["postar", postar.telaPostar],
  ["buscar", extras.telaBuscar], ["notificacoes", extras.telaNotificacoes], ["ajustes", extras.telaAjustes],
  ["perfil", perfil.telaPerfil], ["perfil/:u", perfil.telaPerfil], ["perfil/:u/:lista", perfil.telaConexoes], ["editar-perfil", perfil.telaEditar],
  ["grupos", grupos.telaGrupos], ["criar-grupo", grupos.telaCriarGrupo], ["grupo/:id", grupos.telaGrupo], ["grupo/:id/membros", grupos.telaMembros], ["grupo/:id/editar", grupos.telaEditarGrupo],
  ["mensagens", mensagens.telaMensagens], ["nova-conversa", mensagens.telaNovaConversa], ["chat/:id", mensagens.telaChat],
  ["denunciar/:tipo/:id", seguranca.telaDenunciar], ["bloqueados", seguranca.telaBloqueados], ["moderacao", seguranca.telaModeracao], ["clarao/:autor", claroes.telaClarao],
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
export const estado = { contadores: { notificacoes: 0, mensagens: 0 } };

export async function render() {
  const v = ++versao;
  if (limparTela) { try { limparTela(); } catch { /* nada */ } limparTela = null; }
  fecharFolha();
  const m = achar(location.hash || "#/inicio");
  if (!m) { location.replace(logado ? "#/inicio" : "#/boas-vindas"); return; }
  if (!m.opt.publica && !logado) { location.replace("#/boas-vindas"); return; }
  if (m.opt.publica && logado && !location.hash.startsWith("#/nova-senha")) { location.replace("#/inicio"); return; }
  const tela = $("#tela"); const t = setTimeout(() => { if (v === versao) tela.innerHTML = carregando(); }, 180);
  let res;
  try { res = await m.fn(m.params, m.q); } catch (e) {
    if (!m.opt.publica && !(await api.sessao().catch(() => null))) { clearTimeout(t); aoSair(); location.replace("#/boas-vindas"); return; } // sessão expirou
    console.error(e); res = { html: `<div class="vazio">${icon("shield")}<b>Não deu para abrir esta tela</b><p>${esc(e.message)}</p><a class="btn sm" href="#/inicio">Voltar ao início</a></div>` }; }
  clearTimeout(t);
  if (v !== versao) return;            // outra navegação começou
  if (res.redirecionar) { location.replace(res.redirecionar); return; }
  acoesTela = res.acoes || {};
  const semBarra = !!res.semBarra || !logado;
  tela.className = semBarra ? "sem-barra" : "";
  $("#barra").classList.toggle("oculta", semBarra);
  $$("#barra [data-nav]").forEach((a) => a.classList.toggle("on", a.dataset.nav === res.nav));
  tela.innerHTML = res.html;
  if (!res.manterRolagem) window.scrollTo(0, 0);
  if (res.depois) limparTela = res.depois(tela) || null;
  atualizarBadges();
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
    { ic: "image", t: "Foto", d: "Da galeria ou da câmera", f: () => (location.hash = "#/postar?tipo=foto") },
    { ic: "video", t: "Vídeo", d: "Até 50 MB", f: () => (location.hash = "#/postar?tipo=video") },
    { ic: "mic", t: "Áudio", d: "Grave agora ou envie um arquivo", f: () => (location.hash = "#/postar?tipo=audio") },
    { ic: "edit", t: "Só texto", d: "Um recado para quem te segue", f: () => (location.hash = "#/postar?tipo=texto") },
    { ic: "users", t: "Grupo", d: "Crie um grupo para a sua turma", f: () => (location.hash = "#/criar-grupo") },
  ]),
  ...inicio.acoes,
};
document.addEventListener("click", (e) => {
  const voltar = e.target.closest("[data-voltar]");
  if (voltar) { e.preventDefault(); if (history.length > 1 && navegou) history.back(); else location.hash = voltar.getAttribute("href"); return; }
  const el = e.target.closest("[data-a]"); if (!el || el.tagName === "FORM") return;
  const dentro = e.target.closest("a[href], video"); if (dentro && dentro !== el && el.contains(dentro)) return; // link ou vídeo dentro de algo tocável
  const fn = acoesTela[el.dataset.a] || A[el.dataset.a]; if (!fn) return;
  e.preventDefault(); Promise.resolve(fn(el, e)).catch((err) => { console.error(err); toast(err.message || "Algo deu errado"); });
});
document.addEventListener("submit", (e) => {
  const f = e.target.closest("form[data-a]"); if (!f) return; e.preventDefault();
  const fn = acoesTela[f.dataset.a] || A[f.dataset.a]; if (fn) Promise.resolve(fn(f, e)).catch((err) => { console.error(err); toast(err.message || "Algo deu errado"); });
});
let navegou = false;
addEventListener("hashchange", () => { navegou = true; render(); });

// ---------- início ----------
let pararGeral = null;
export async function aoEntrar() {
  logado = true;
  pararGeral?.(); pararGeral = api.assinarGeral(() => atualizarBadges());
}
export function aoSair() { logado = false; pararGeral?.(); pararGeral = null; }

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
  if (recuperando && logado) location.replace("#/nova-senha");
  else if (!location.hash || /access_token|error_description/.test(location.hash)) location.replace(logado ? "#/inicio" : "#/boas-vindas");
  render();
}
iniciar();

// PWA: instala o service worker (funciona offline para abrir o app e guarda a casca)
if ("serviceWorker" in navigator && import.meta.env.PROD && !globalThis.Capacitor?.isNativePlatform?.()) addEventListener("load", () => navigator.serviceWorker.register("./sw.js").catch(() => {}));
