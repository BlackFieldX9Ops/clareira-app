// Buscar pessoas, notificações e ajustes (tema, conta, sair).
import { api } from "../api/index.js";
import { $, icon, av, esc, tempo, toast, topo, vazio } from "../ui.js";
import { render, aplicarTema, atualizarBadges, trocar } from "../main.js";
import { linhaPessoa, seguirLinha } from "./perfil.js";
import { sair } from "./conta.js";
import { linhaLink } from "./ajustes.js";

export async function telaBuscar(_, q) {
  const termo = q.q || ""; const eu = api.eu();
  const [lista, sigo] = await Promise.all([termo ? api.buscarPessoas(termo) : api.sugestoes(), api.conexoes(eu.id, "seguindo")]);
  const s = new Set(sigo.map((p) => p.id));
  return { nav: "inicio", html: `${topo("Buscar pessoas", { voltar: "#/inicio" })}
    <form class="pad" data-a="buscar" style="padding-bottom:10px"><input class="entrada" name="q" value="${esc(termo)}" placeholder="Nome ou @usuário" type="search" enterkeyhint="search" autofocus></form>
    <div class="sec"><h2>${termo ? "Resultados" : "Pessoas na Clareira"}</h2></div>
    <div class="cartao">${lista.map((p) => linhaPessoa(p, s.has(p.id), false)).join("") || `<p class="dica" style="padding:16px">${termo ? "Ninguém encontrado com esse nome." : "Você já segue todo mundo por aqui 🙂"}</p>`}</div>`,
    acoes: { buscar: (f) => { trocar(`#/buscar?q=${encodeURIComponent(f.q.value.trim())}`); }, seguirLinha } };
}

const TEXTO = { curtida: "curtiu seu post", comentario: "comentou no seu post", seguiu: "começou a seguir você", grupo: "entrou no seu grupo", pedido: "pediu para seguir você",
  aceitou: "aceitou seu pedido para seguir", repost: "repostou seu post", marcou: "marcou você num post", encontro: "confirmou presença no seu encontro", encontro_comentario: "comentou no seu encontro", lembrete: "· lembrete: seu encontro é em menos de 24 h" };
export async function telaNotificacoes() {
  const ns = await api.notificacoes();
  return { nav: "inicio", html: `${topo("Notificações", { voltar: "#/inicio" })}
    ${ns.length ? `<div class="cartao">${ns.map((n) => {
      const link = n.tipo === "pedido" ? "#/pedidos" : n.encontro_id ? `#/encontro/${n.encontro_id}` : n.post_id ? `#/post/${n.post_id}` : n.grupo_id ? `#/grupo/${n.grupo_id}` : `#/perfil/${esc(n.ator.usuario || n.ator.id)}`;
      const mini = n.post?.midia_tipo === "foto" ? `<img src="${esc(n.post.midia_url)}" alt="" style="width:46px;height:46px;border-radius:10px;object-fit:cover">` : "";
      return `<a class="linha ${n.lida ? "" : "nova"}" href="${link}">${av(n.ator, 44)}<span class="meio" style="white-space:normal"><span style="display:block"><b style="display:inline">${esc(n.ator.nome)}</b> ${TEXTO[n.tipo] || ""}${n.grupo ? ` <b style="display:inline">${esc(n.grupo.nome)}</b>` : ""}${n.encontro ? ` <b style="display:inline">${esc(n.encontro.titulo)}</b>` : ""}</span><small>${tempo(n.criado_em)}</small></span>${mini}</a>`;
    }).join("")}</div>` : vazio("bell", "Nada novo por aqui", "Curtidas, comentários, novos seguidores e entradas nos seus grupos aparecem aqui.")}`,
    depois: () => { api.marcarNotificacoesLidas().then(atualizarBadges); } };
}

const ajSec = (ic, t, inner) => `<div class="aj-bloco"><div class="sec aj-sec"><h2>${icon(ic)}${t}</h2></div>${inner}</div>`;
const filtrarAjustes = (raiz, q0) => {
  const q = (q0 || "").trim().toLowerCase().normalize("NFD").replace(/\p{M}/gu, "");
  raiz.querySelectorAll(".aj-bloco").forEach((bloco) => {
    const titulo = (bloco.querySelector("h2")?.innerText || "").toLowerCase().normalize("NFD").replace(/\p{M}/gu, "");
    const bateTitulo = !q || titulo.includes(q);
    let n = 0;
    bloco.querySelectorAll(".aj-item").forEach((item) => {
      const txt = (item.innerText || "").toLowerCase().normalize("NFD").replace(/\p{M}/gu, "");
      const ok = !q || bateTitulo || txt.includes(q);
      item.hidden = !ok;
      if (ok) n++;
    });
    bloco.hidden = !!q && n === 0;
  });
};

export async function telaAjustes() {
  const eu = api.eu(), s = await api.sessao(); const t = localStorage.getItem("clareira-tema") || "sistema";
  return { nav: "perfil", html: `${topo("Ajustes e privacidade", { voltar: "#/perfil" })}
    <form class="aj-busca" role="search" onsubmit="return false"><label class="aj-busca-campo">${icon("search")}<input class="entrada" id="ajBusca" type="search" placeholder="Buscar ajustes" enterkeyhint="search" autocomplete="off"></label></form>
    ${ajSec("user", "Conta", `<div class="cartao">
      ${linhaLink("#/editar-perfil", "user", esc(eu.nome), `@${esc(eu.usuario)} · editar perfil`, "aj-item")}
      ${linhaLink("#/nova-senha", "lock", "E-mail e senha", esc(s?.user?.email || ""), "aj-item")}
    </div>`)}
    ${ajSec("shield", "Privacidade e segurança", `<div class="cartao">
      ${linhaLink("#/privacidade", "lock", "Privacidade", "Conta privada, mensagens e comentários", "aj-item")}
      ${linhaLink("#/bloqueados", "ban", "Bloqueados e silenciados", "", "aj-item")}
      ${eu.moderador ? linhaLink("#/moderacao", "shield", "Moderação", "Denúncias e pedidos de revisão", "aj-item") : ""}
    </div>`)}
    ${ajSec("bell", "Notificações", `<div class="cartao">${linhaLink("#/ajustes-notificacoes", "bell", "Notificações", "Push no celular e o que avisar", "aj-item")}</div>`)}
    ${ajSec("paleta", "Aparência", `<div class="aj-item pad aj-tema"><div class="seg" role="radiogroup" aria-label="Tema">${[["sistema", "Sistema"], ["claro", "Claro"], ["escuro", "Escuro"]].map(([k, l]) => `<button role="radio" aria-checked="${t === k}" class="${t === k ? "on" : ""}" data-a="tema" data-k="${k}">${l}</button>`).join("")}</div></div>
      <div class="cartao"><div class="linha aj-item">${icon("globe")}<span class="meio"><b>Idioma</b><small>Português (Brasil) · outros idiomas em breve</small></span></div></div>`)}
    ${ajSec("chat", "Conversas", `<div class="cartao">${linhaLink("#/ajustes-conversas", "chat", "Conversas", "Quem pode te mandar mensagem", "aj-item")}</div>`)}
    ${ajSec("caixa", "Armazenamento e dados", `<div class="cartao">${linhaLink("#/ajustes-dados", "caixa", "Armazenamento e dados", "Cache deste aparelho", "aj-item")}
      ${linhaLink(`#/perfil/${esc(eu.usuario)}?aba=salvos`, "salvar", "Salvos", "Posts que você guardou", "aj-item")}
      ${linhaLink("#/encontros", "calendario", "Encontros", "Sua agenda de eventos", "aj-item")}
    </div>`)}
    ${ajSec("info", "Ajuda e sobre", `<div class="cartao">
      ${linhaLink("#/sobre", "info", "Sobre a Clareira", `Versão 0.4${api.modo === "demo" ? " · modo demonstração" : ""}`, "aj-item")}
      ${linhaLink("#/termos", "doc", "Termos de uso", "", "aj-item")}
      ${linhaLink("#/politica-privacidade", "shield", "Política de privacidade", "", "aj-item")}
    </div>`)}
    <div class="aj-bloco aj-sair pad" style="display:grid;gap:10px;padding:14px 14px 30px">
      <button class="btn suave bloco aj-item" data-a="sair">${icon("logout")}Sair da conta</button>
      <a class="btn perigo bloco suave-perigo aj-item" href="#/excluir-conta">${icon("trash")}Excluir conta</a>
      ${api.modo === "demo" ? `<button class="btn perigo bloco aj-item" data-a="zerarDemo">${icon("trash")}Apagar dados da demonstração</button>` : ""}
    </div>`,
    depois: (el) => { $("#ajBusca", el)?.addEventListener("input", (e) => filtrarAjustes(el, e.target.value)); },
    acoes: {
      tema: (el) => { localStorage.setItem("clareira-tema", el.dataset.k); aplicarTema(); render(); toast(el.dataset.k === "sistema" ? "Tema: segue o celular" : el.dataset.k === "claro" ? "Tema claro" : "Tema escuro"); },
      sair: () => sair(),
      zerarDemo: async () => { if (!confirm("Apagar todos os dados da demonstração deste aparelho?")) return; await api.apagarTudoDemo(); location.hash = "#/boas-vindas"; location.reload(); },
    } };
}
