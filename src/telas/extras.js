// Buscar pessoas, notificações e ajustes (tema, conta, sair).
import { api } from "../api/index.js";
import { icon, av, esc, tempo, topo, vazio } from "../ui.js";
import { render, atualizarBadges, trocar } from "../main.js";
import { linhaPessoa, seguirLinha } from "./perfil.js";

export async function telaBuscar(_, q) {
  const termo = q.q || ""; const eu = api.eu();
  const [lista, sigo] = await Promise.all([termo ? api.buscarPessoas(termo) : api.sugestoes(), api.conexoes(eu.id, "seguindo")]);
  const s = new Set(sigo.map((p) => p.id));
  return { nav: "inicio", html: `${topo("Buscar pessoas", { voltar: "#/inicio" })}
    <form class="pad" data-a="buscar" style="padding-bottom:10px;display:flex;gap:8px"><input class="entrada" name="q" value="${esc(termo)}" placeholder="Nome ou @usuário" type="search" enterkeyhint="search" autofocus style="flex:1">
      <a class="btn suave quad" href="#/ler-qr" aria-label="Ler QR code de perfil" title="Ler QR code">${icon("qr")}</a></form>
    <div class="sec"><h2>${termo ? "Resultados" : "Pessoas na Clareira"}</h2></div>
    <div class="cartao">${lista.map((p) => linhaPessoa(p, s.has(p.id), false)).join("") || `<p class="dica" style="padding:16px">${termo ? "Ninguém encontrado com esse nome." : "Você já segue todo mundo por aqui 🙂"}</p>`}</div>`,
    acoes: { buscar: (f) => { trocar(`#/buscar?q=${encodeURIComponent(f.q.value.trim())}`); }, seguirLinha } };
}

const TEXTO = { curtida: "curtiu seu post", comentario: "comentou no seu post", seguiu: "começou a seguir você", grupo: "entrou no seu grupo", pedido: "pediu para seguir você",
  aceitou: "aceitou seu pedido para seguir", repost: "repostou seu post", marcou: "marcou você num post", encontro: "confirmou presença no seu encontro", encontro_comentario: "comentou no seu encontro", lembrete: "· lembrete: seu encontro é em menos de 24 h",
  conexao_pedido: "quer se conectar com você", conexao_aceita: "aceitou sua conexão", mencao: "mencionou você", resposta: "respondeu ao seu comentário",
  curtida_comentario: "curtiu seu comentário", reacao_clarao: "reagiu ao seu Momento" };
const FILTROS_N = [["tudo", "Tudo", null], ["curtidas", "Curtidas", ["curtida", "curtida_comentario", "reacao_clarao"]], ["comentarios", "Comentários", ["comentario", "resposta", "mencao", "encontro_comentario"]],
  ["seguidores", "Seguidores", ["seguiu", "pedido", "aceitou"]], ["conexoes", "Conexões", ["conexao_pedido", "conexao_aceita"]], ["grupos", "Grupos", ["grupo", "encontro", "lembrete"]]];
let filtroN = "tudo";
export async function telaNotificacoes() {
  const todas = await api.notificacoes(); const f = FILTROS_N.find((x) => x[0] === filtroN)?.[2];
  const ns = f ? todas.filter((n) => f.includes(n.tipo)) : todas; const eu = api.eu();
  return { nav: "inicio", html: `${topo("Notificações", { voltar: "#/inicio", acoes: `<a class="ibtn liso" href="#/ajustes-notificacoes" aria-label="Ajustes de notificações">${icon("settings")}</a>` })}
    <div class="chips">${FILTROS_N.map(([k, l]) => `<button class="chip ${filtroN === k ? "on" : ""}" data-a="filtroN" data-k="${k}">${l}</button>`).join("")}</div>
    ${ns.length ? `<div class="cartao">${ns.map((n) => {
      const link = n.tipo === "pedido" ? "#/pedidos" : n.tipo === "conexao_pedido" ? "#/conexoes" : n.tipo === "reacao_clarao" ? `#/clarao/${eu?.id}` : n.encontro_id ? `#/encontro/${n.encontro_id}` : n.post_id ? `#/post/${n.post_id}` : n.grupo_id ? `#/grupo/${n.grupo_id}` : `#/perfil/${esc(n.ator.usuario || n.ator.id)}`;
      const mini = n.post?.midia_tipo === "foto" ? `<img src="${esc(n.post.midia_url)}" alt="" style="width:46px;height:46px;border-radius:10px;object-fit:cover">` : "";
      return `<a class="linha ${n.lida ? "" : "nova"}" href="${link}">${av(n.ator, 44)}<span class="meio" style="white-space:normal"><span style="display:block"><b style="display:inline">${esc(n.ator.nome)}</b> ${TEXTO[n.tipo] || ""}${n.grupo ? ` <b style="display:inline">${esc(n.grupo.nome)}</b>` : ""}${n.encontro ? ` <b style="display:inline">${esc(n.encontro.titulo)}</b>` : ""}</span><small>${tempo(n.criado_em)}</small></span>${mini}</a>`;
    }).join("")}</div>` : filtroN !== "tudo" ? vazio("bell", "Nada neste filtro", "Troque o filtro acima para ver as outras notificações.") : vazio("bell", "Nada novo por aqui", "Curtidas, comentários, novos seguidores e entradas nos seus grupos aparecem aqui.")}
    <p class="dica pad" style="padding:12px 16px 20px">Mensagens diretas aparecem no ícone de conversas. Escolha o que chega aqui em Configurações › Notificações.</p>`,
    acoes: { filtroN: (el) => { filtroN = el.dataset.k; render(); } },
    depois: () => { api.marcarNotificacoesLidas().then(atualizarBadges); } };
}
