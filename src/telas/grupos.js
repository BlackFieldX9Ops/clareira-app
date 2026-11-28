// Grupos: meus, explorar, criar, página do grupo e membros.
import { api } from "../api/index.js";
import { $, icon, av, esc, toast, topo, vazio, linkify } from "../ui.js";
import { render } from "../main.js";
import { postHTML } from "./inicio.js";
import { prepararFoto } from "../midia.js";

const cartaoGrupo = (g, botao = "") => `<div class="linha"><a href="#/grupo/${g.id}">${av({ nome: g.nome, avatar_url: g.capa_url }, 52, "quad")}</a>
  <a class="meio" href="#/grupo/${g.id}"><b>${esc(g.nome)}</b><small>${g.privado ? "Fechado" : "Aberto"}${g.papel === "admin" ? " · você é admin" : ""}${g.descricao ? " · " + esc(g.descricao) : ""}</small></a>${botao}</div>`;

let busca = "";
export async function telaGrupos() {
  const [meus, outros] = await Promise.all([api.meusGrupos(), api.explorarGrupos(busca)]);
  return { nav: "grupos", html: `<header class="topo"><h1>Grupos</h1><a class="btn sm" href="#/criar-grupo">${icon("plus")}Criar</a></header>
    <div class="sec"><h2>Meus grupos</h2></div>
    ${meus.length ? `<div class="cartao">${meus.map((g) => cartaoGrupo(g)).join("")}</div>` : `<p class="dica pad">Você ainda não está em nenhum grupo. Crie um para a sua turma ou entre num aberto abaixo.</p>`}
    <div class="sec"><h2>Explorar grupos abertos</h2></div>
    <form class="pad" data-a="buscarGrupo" style="padding-bottom:10px"><input class="entrada" name="q" value="${esc(busca)}" placeholder="Buscar grupos pelo nome" type="search" enterkeyhint="search"></form>
    ${outros.length ? `<div class="cartao">${outros.map((g) => cartaoGrupo(g, `<button class="btn sm" data-a="entrarGrupo" data-id="${g.id}">Entrar</button>`)).join("")}</div>` : `<p class="dica pad">${busca ? "Nenhum grupo com esse nome." : "Nenhum outro grupo aberto por enquanto."}</p>`}`,
    acoes: {
      buscarGrupo: (f) => { busca = f.q.value.trim(); render(); },
      entrarGrupo: async (el) => { el.classList.add("carregando"); await api.entrarGrupo(el.dataset.id); toast("Você entrou no grupo"); location.hash = `#/grupo/${el.dataset.id}`; },
    } };
}

export function telaCriarGrupo() {
  let capa = null;
  return { nav: "grupos", semBarra: true, html: `${topo("Criar grupo", { voltar: "#/grupos" })}
    <form class="form" data-a="criarGrupo">
      <label class="capa" for="capaArq" style="border-radius:22px;cursor:pointer;display:grid;place-items:center;color:#fff;font-weight:700" id="capaPrev">${icon("camera")}<span style="position:absolute;bottom:12px">Escolher capa (opcional)</span></label>
      <input id="capaArq" type="file" accept="image/*" hidden>
      <label class="campo"><span>Nome do grupo</span><input class="entrada" name="nome" maxlength="60" required placeholder="ex.: Turma do vôlei de sábado"></label>
      <label class="campo"><span>Descrição</span><textarea class="entrada" name="descricao" maxlength="300" placeholder="Sobre o que é o grupo?"></textarea></label>
      <div class="campo"><span>Quem pode entrar</span><div class="seg"><button type="button" class="on" data-a="priv" data-v="">${icon("globe")} Aberto</button><button type="button" data-a="priv" data-v="1">${icon("lock")} Fechado</button></div>
        <small class="dica" id="privDica">Qualquer pessoa encontra e entra.</small></div>
      <p class="erro" role="alert"></p>
      <button class="btn bloco" type="submit">Criar grupo</button>
    </form>`,
    depois: (t) => { $("#capaArq", t).addEventListener("change", async (e) => { const f = e.target.files[0]; if (!f) return; capa = await prepararFoto(f, 1400); $("#capaPrev", t).innerHTML = `<img src="${URL.createObjectURL(capa)}" alt="Capa">`; }); },
    acoes: {
      priv: (el) => { document.querySelectorAll("[data-a=priv]").forEach((b) => b.classList.toggle("on", b === el)); $("#privDica").textContent = el.dataset.v ? "Só entra quem um admin adicionar. Posts e chat ficam escondidos para quem é de fora." : "Qualquer pessoa encontra e entra."; },
      criarGrupo: async (f) => {
        const err = f.querySelector(".erro"), b = f.querySelector("button[type=submit]"); err.textContent = "";
        if (f.nome.value.trim().length < 2) { err.textContent = "Dê um nome ao grupo (pelo menos 2 letras)."; return; }
        b.classList.add("carregando");
        try { const id = await api.criarGrupo({ nome: f.nome.value.trim(), descricao: f.descricao.value.trim(), privado: !!document.querySelector("[data-a=priv].on").dataset.v, capa }); toast("Grupo criado!"); location.replace(`#/grupo/${id}`); }
        catch (e) { err.textContent = e.message; b.classList.remove("carregando"); }
      },
    } };
}

export async function telaGrupo({ id }) {
  const g = await api.grupo(id);
  if (!g) return { html: `${topo("Grupo", { voltar: "#/grupos" })}${vazio("lock", "Grupo indisponível", "Ele não existe ou é fechado.")}` };
  const posts = g.sou_membro || !g.privado ? await api.feed({ grupo: id }) : [];
  return { nav: "grupos", html: `<div class="capa">${g.capa_url ? `<img src="${esc(g.capa_url)}" alt="">` : ""}
      <a class="ibtn" href="#/grupos" data-voltar aria-label="Voltar" style="position:absolute;top:max(12px,env(safe-area-inset-top));left:12px">${icon("back")}</a></div>
    <section class="grupo-info"><span class="tag">${icon(g.privado ? "lock" : "globe")} ${g.privado ? "Grupo fechado" : "Grupo aberto"}</span><h2>${esc(g.nome)}</h2>
      ${g.descricao ? `<p style="color:var(--tinta-2);white-space:pre-wrap">${linkify(g.descricao)}</p>` : ""}
      <a href="#/grupo/${id}/membros" class="dica" style="font-weight:700;font-size:13.5px">${icon("users", "").replace("<svg", '<svg style="width:16px;height:16px;vertical-align:-3px"')} ${g.membros} ${g.membros === 1 ? "membro" : "membros"}</a>
      <div class="acoes">${g.sou_membro ? `<a class="btn" href="#/postar?tipo=foto&grupo=${id}">${icon("plus")}Postar</a><button class="btn suave" data-a="chatGrupo">${icon("chat")}Chat do grupo</button>
          <button class="btn suave sm" data-a="sairGrupo" style="min-height:46px">${g.papel === "admin" ? "Admin" : "Sair"}</button>`
        : `<button class="btn" data-a="entrar">${icon("userplus")}Entrar no grupo</button>`}</div></section>
    <div class="sec"><h2>Posts do grupo</h2></div>
    ${posts.map((p) => postHTML(p)).join("") || vazio("image", "Nenhum post ainda", g.sou_membro ? "Comece a conversa: poste uma foto, vídeo ou áudio." : "Entre no grupo para participar.")}`,
    acoes: {
      entrar: async (el) => { el.classList.add("carregando"); await api.entrarGrupo(id); toast("Você entrou no grupo"); render(); },
      chatGrupo: async () => { const c = await api.conversaDoGrupo(id); if (c) location.hash = `#/chat/${c}`; },
      sairGrupo: async () => {
        if (g.papel === "admin") { toast("Ferramentas de admin (convidar, remover, editar) chegam na próxima versão."); return; }
        if (!confirm(`Sair de ${g.nome}?`)) return; await api.sairGrupo(id); toast("Você saiu do grupo"); location.hash = "#/grupos";
      },
    } };
}

export async function telaMembros({ id }) {
  const [g, ms] = await Promise.all([api.grupo(id), api.membrosGrupo(id)]);
  if (!g) return { redirecionar: "#/grupos" };
  return { nav: "grupos", html: `${topo(`Membros · ${g.nome}`, { voltar: `#/grupo/${id}` })}
    <div class="cartao">${ms.map((m) => `<a class="linha" href="#/perfil/${esc(m.usuario || m.id)}">${av(m, 44)}<span class="meio"><b>${esc(m.nome)}</b><small>@${esc(m.usuario)}</small></span>${m.papel === "admin" ? `<span class="tag">admin</span>` : ""}</a>`).join("")}</div>` };
}
