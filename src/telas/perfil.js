// Perfil (o seu e o dos outros), seguidores/seguindo e editar perfil.
import { api } from "../api/index.js";
import { $, icon, av, esc, toast, topo, vazio, linkify } from "../ui.js";
import { render } from "../main.js";
import { prepararFoto } from "../midia.js";
import { menuPerfil } from "./seguranca.js";

const celula = (p) => `<a href="#/post/${p.id}" aria-label="Abrir post">${p.midia_tipo === "foto" ? `<img src="${esc(p.midia_url)}" alt="" loading="lazy">`
  : p.midia_tipo === "video" ? `<video src="${esc(p.midia_url)}#t=0.5" muted playsinline preload="metadata"></video><span class="tipo">${icon("play")}</span>`
  : p.midia_tipo === "audio" ? `<span style="display:grid;justify-items:center;gap:4px;color:var(--azul)">${icon("mic")}<small class="dica">${esc((p.legenda || "Áudio").slice(0, 30))}</small></span>`
  : `<span class="txt">${esc(p.legenda.slice(0, 90))}</span>`}</a>`;

export async function telaPerfil({ u } = {}) {
  const eu = api.eu(); const chave = u || eu.id;
  const p = await api.perfil(chave);
  if (!p) return { html: `${topo("Perfil", { voltar: "#/inicio" })}${vazio("user", "Perfil indisponível", "Ele não existe, foi suspenso ou não está disponível para você.")}` };
  const meu = p.id === eu.id; const posts = p.bloqueei ? [] : await api.feed({ autor: p.id });
  const un = esc(p.usuario || p.id);
  return { nav: meu ? "perfil" : "", html: `<header class="topo">${meu ? "" : `<a class="ibtn liso" href="#/inicio" data-voltar aria-label="Voltar">${icon("back")}</a>`}<h1>@${esc(p.usuario)}</h1>
      ${meu ? `<a class="ibtn" href="#/notificacoes" aria-label="Notificações">${icon("bell")}<span class="badge" data-badge-notif hidden></span></a><a class="ibtn" href="#/ajustes" aria-label="Ajustes">${icon("settings")}</a>` : `<button class="ibtn" data-a="menuPerfil" aria-label="Mais opções do perfil">${icon("more")}</button>`}</header>
    <section class="perfil-topo">
      <div class="lin">${av(p, 86)}<div class="nums"><div><b>${p.posts}</b><small>posts</small></div><a href="#/perfil/${un}/seguidores"><b>${p.seguidores}</b><small>seguidores</small></a><a href="#/perfil/${un}/seguindo"><b>${p.seguindo}</b><small>seguindo</small></a></div></div>
      <div><h2>${esc(p.nome)}</h2>${p.meSegue && !meu ? `<span class="tag">Segue você</span>` : ""}</div>
      ${p.bio ? `<p class="bio">${linkify(p.bio)}</p>` : meu ? `<p class="dica">Conte um pouco sobre você em Editar perfil.</p>` : ""}
      ${p.silenciei ? `<span class="tag">${icon("mute")}Silenciado: não aparece no seu Início</span>` : ""}
      <div class="acoes">${meu ? `<a class="btn suave" href="#/editar-perfil">${icon("edit")}Editar perfil</a>`
        : p.bloqueei ? `<button class="btn suave" data-a="desbloquear">${icon("ban")}Desbloquear</button>`
        : `<button class="btn ${p.sigo ? "suave" : ""}" data-a="seguir" data-id="${p.id}" data-on="${p.sigo ? 1 : ""}">${p.sigo ? `${icon("check")}Seguindo` : `${icon("userplus")}${p.meSegue ? "Seguir de volta" : "Seguir"}`}</button>
           <button class="btn suave" data-a="mensagem" data-id="${p.id}">${icon("chat")}Mensagem</button>`}</div>
    </section>
    <div class="abas-perfil"><button class="on">Posts</button></div>
    ${p.bloqueei ? vazio("ban", "Você bloqueou esta pessoa", "Ela não vê seu perfil nem seus posts e não consegue te mandar mensagem. Ela não é avisada.") : posts.length ? `<div class="grade">${posts.map(celula).join("")}</div>` : vazio("image", meu ? "Seu primeiro post" : "Nenhum post ainda", meu ? "Toque no + para postar uma foto, vídeo ou áudio." : "Quando postar, aparece aqui.")}`,
    acoes: {
      seguir: async (el) => { el.classList.add("carregando"); if (el.dataset.on) await api.deixarDeSeguir(el.dataset.id); else await api.seguir(el.dataset.id); render(); },
      menuPerfil: () => menuPerfil(p),
      desbloquear: async (el) => { el.classList.add("carregando"); await api.desbloquear(p.id); toast("Desbloqueado(a)"); render(); },
      mensagem: async (el) => { el.classList.add("carregando"); const c = await api.abrirDireta(el.dataset.id); location.hash = `#/chat/${c}`; },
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
export const linhaPessoa = (x, sigo, souEu) => `<div class="linha"><a href="#/perfil/${esc(x.usuario || x.id)}">${av(x, 46)}</a><a class="meio" href="#/perfil/${esc(x.usuario || x.id)}"><b>${esc(x.nome)}</b><small>@${esc(x.usuario)}</small></a>
  ${souEu ? "" : `<button class="btn sm ${sigo ? "suave" : ""}" data-a="seguirLinha" data-id="${x.id}" data-on="${sigo ? 1 : ""}">${sigo ? "Seguindo" : "Seguir"}</button>`}</div>`;
export async function seguirLinha(el) {
  const on = !el.dataset.on; el.classList.add("carregando");
  try { if (on) await api.seguir(el.dataset.id); else await api.deixarDeSeguir(el.dataset.id); el.dataset.on = on ? 1 : ""; el.textContent = on ? "Seguindo" : "Seguir"; el.classList.toggle("suave", on); }
  finally { el.classList.remove("carregando"); }
}

export async function telaEditar() {
  const eu = await api.perfil(api.eu().id); let novaFoto = null;
  return { nav: "perfil", semBarra: true, html: `${topo("Editar perfil", { voltar: "#/perfil" })}
    <form class="form" data-a="salvar">
      <div class="troca-foto"><span id="fotoAv">${av(eu, 84)}</span><label class="btn suave sm" for="fotoArq">${icon("camera")}Trocar foto</label><input id="fotoArq" type="file" accept="image/*" hidden></div>
      <label class="campo"><span>Nome</span><input class="entrada" name="nome" value="${esc(eu.nome)}" maxlength="60" required></label>
      <label class="campo"><span>Nome de usuário</span><input class="entrada" name="usuario" value="${esc(eu.usuario)}" maxlength="30" autocapitalize="none" required></label>
      <label class="campo"><span>Bio</span><textarea class="entrada" name="bio" maxlength="160" placeholder="Fale um pouco de você">${esc(eu.bio || "")}</textarea><small class="dica" id="bioN">${(eu.bio || "").length}/160</small></label>
      <p class="erro" role="alert"></p>
      <button class="btn bloco" type="submit">Salvar</button>
    </form>`,
    depois: (t) => {
      $("#fotoArq", t).addEventListener("change", async (e) => { const f = e.target.files[0]; if (!f) return; if (!f.type.startsWith("image/")) return toast("Escolha uma imagem");
        novaFoto = await prepararFoto(f, 512); $("#fotoAv", t).innerHTML = av({ avatar_url: URL.createObjectURL(novaFoto) }, 84); });
      t.querySelector("[name=bio]").addEventListener("input", (e) => ($("#bioN", t).textContent = `${e.target.value.length}/160`));
    },
    acoes: { salvar: async (f) => {
      const err = f.querySelector(".erro"), b = f.querySelector("button[type=submit]"); err.textContent = "";
      const usuario = f.usuario.value.trim().toLowerCase();
      if (!f.nome.value.trim()) { err.textContent = "Digite seu nome."; return; }
      if (!/^[a-z0-9_.]{3,30}$/.test(usuario)) { err.textContent = "Usuário: use 3 a 30 letras minúsculas, números, ponto ou _."; return; }
      b.classList.add("carregando");
      try { await api.atualizarPerfil({ nome: f.nome.value.trim(), usuario, bio: f.bio.value.trim(), avatar: novaFoto }); toast("Perfil atualizado"); location.hash = "#/perfil"; }
      catch (e) { err.textContent = e.message; b.classList.remove("carregando"); }
    } } };
}
