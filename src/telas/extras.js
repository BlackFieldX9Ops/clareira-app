// Buscar pessoas, notificações e ajustes (tema, conta, sair).
import { api } from "../api/index.js";
import { icon, av, esc, tempo, toast, topo, vazio } from "../ui.js";
import { render, aplicarTema, atualizarBadges } from "../main.js";
import { linhaPessoa, seguirLinha } from "./perfil.js";
import { sair } from "./conta.js";

export async function telaBuscar(_, q) {
  const termo = q.q || ""; const eu = api.eu();
  const [lista, sigo] = await Promise.all([termo ? api.buscarPessoas(termo) : api.sugestoes(), api.conexoes(eu.id, "seguindo")]);
  const s = new Set(sigo.map((p) => p.id));
  return { nav: "inicio", html: `${topo("Buscar pessoas", { voltar: "#/inicio" })}
    <form class="pad" data-a="buscar" style="padding-bottom:10px"><input class="entrada" name="q" value="${esc(termo)}" placeholder="Nome ou @usuário" type="search" enterkeyhint="search" autofocus></form>
    <div class="sec"><h2>${termo ? "Resultados" : "Pessoas na Clareira"}</h2></div>
    <div class="cartao">${lista.map((p) => linhaPessoa(p, s.has(p.id), false)).join("") || `<p class="dica" style="padding:16px">${termo ? "Ninguém encontrado com esse nome." : "Você já segue todo mundo por aqui 🙂"}</p>`}</div>`,
    acoes: { buscar: (f) => { location.hash = `#/buscar?q=${encodeURIComponent(f.q.value.trim())}`; }, seguirLinha } };
}

const TEXTO = { curtida: "curtiu seu post", comentario: "comentou no seu post", seguiu: "começou a seguir você", grupo: "entrou no seu grupo" };
export async function telaNotificacoes() {
  const ns = await api.notificacoes();
  return { nav: "inicio", html: `${topo("Notificações", { voltar: "#/inicio" })}
    ${ns.length ? `<div class="cartao">${ns.map((n) => {
      const link = n.post_id ? `#/post/${n.post_id}` : n.grupo_id ? `#/grupo/${n.grupo_id}` : `#/perfil/${esc(n.ator.usuario || n.ator.id)}`;
      const mini = n.post?.midia_tipo === "foto" ? `<img src="${esc(n.post.midia_url)}" alt="" style="width:46px;height:46px;border-radius:10px;object-fit:cover">` : "";
      return `<a class="linha ${n.lida ? "" : "nova"}" href="${link}">${av(n.ator, 44)}<span class="meio" style="white-space:normal"><span style="display:block"><b style="display:inline">${esc(n.ator.nome)}</b> ${TEXTO[n.tipo] || ""}${n.grupo ? ` <b style="display:inline">${esc(n.grupo.nome)}</b>` : ""}</span><small>${tempo(n.criado_em)}</small></span>${mini}</a>`;
    }).join("")}</div>` : vazio("bell", "Nada novo por aqui", "Curtidas, comentários, novos seguidores e entradas nos seus grupos aparecem aqui.")}`,
    depois: () => { api.marcarNotificacoesLidas().then(atualizarBadges); } };
}

export async function telaAjustes() {
  const eu = api.eu(), s = await api.sessao(); const t = localStorage.getItem("clareira-tema") || "sistema";
  return { nav: "perfil", html: `${topo("Ajustes", { voltar: "#/perfil" })}
    <div class="sec"><h2>Aparência</h2></div>
    <div class="pad"><div class="seg" role="radiogroup" aria-label="Tema">${[["sistema", "Sistema"], ["claro", "Claro"], ["escuro", "Escuro"]].map(([k, l]) => `<button role="radio" aria-checked="${t === k}" class="${t === k ? "on" : ""}" data-a="tema" data-k="${k}">${l}</button>`).join("")}</div>
      <p class="dica" style="margin-top:8px">${icon("moon").replace("<svg", '<svg style="width:15px;height:15px;vertical-align:-3px"')} “Sistema” segue o modo claro/escuro do seu celular.</p></div>
    <div class="sec"><h2>Conta</h2></div>
    <div class="cartao"><div class="linha">${icon("user")}<span class="meio"><b>${esc(eu.nome)}</b><small>@${esc(eu.usuario)}</small></span><a class="btn sm suave" href="#/editar-perfil">Editar</a></div>
      <div class="linha">${icon("lock")}<span class="meio"><b>E-mail e senha</b><small>${esc(s?.user?.email || "")}</small></span><a class="btn sm suave" href="#/nova-senha">Trocar senha</a></div></div>
    <div class="sec"><h2>Segurança</h2></div>
    <div class="cartao"><a class="linha" href="#/bloqueados">${icon("ban")}<span class="meio"><b>Bloqueados e silenciados</b><small>Quem você bloqueou ou tirou do seu Início</small></span>${icon("back").replace("<svg", '<svg style="transform:rotate(180deg);width:18px;height:18px;color:var(--tinta-3)"')}</a>
      ${eu.moderador ? `<a class="linha" href="#/moderacao">${icon("shield")}<span class="meio"><b>Moderação</b><small>Analisar denúncias e ocultar conteúdo</small></span>${icon("back").replace("<svg", '<svg style="transform:rotate(180deg);width:18px;height:18px;color:var(--tinta-3)"')}</a>` : ""}</div>
    <div class="sec"><h2>Sobre</h2></div>
    <div class="aviso">Clareira ${api.modo === "demo" ? "· <b>modo demonstração</b>: sem servidor conectado, tudo fica só neste aparelho." : "· conectado ao servidor."} Versão 0.2.</div>
    <div class="pad" style="display:grid;gap:12px;padding-bottom:30px">
      <button class="btn suave bloco" data-a="sair">${icon("logout")}Sair da conta</button>
      ${api.modo === "demo" ? `<button class="btn perigo bloco" data-a="zerarDemo">${icon("trash")}Apagar dados da demonstração</button>` : ""}
    </div>`,
    acoes: {
      tema: (el) => { localStorage.setItem("clareira-tema", el.dataset.k); aplicarTema(); render(); toast(el.dataset.k === "sistema" ? "Tema: segue o celular" : el.dataset.k === "claro" ? "Tema claro" : "Tema escuro"); },
      sair: () => sair(),
      zerarDemo: async () => { if (!confirm("Apagar todos os dados da demonstração deste aparelho?")) return; await api.apagarTudoDemo(); location.hash = "#/boas-vindas"; location.reload(); },
    } };
}
