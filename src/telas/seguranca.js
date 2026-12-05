// Segurança: denunciar, bloquear, silenciar, pessoas bloqueadas e a fila da moderação.
import { api } from "../api/index.js";
import { $, $$, icon, av, esc, tempo, toast, topo, vazio, folhaOpcoes, midiaHTML } from "../ui.js";
import { render, voltar } from "../main.js";

export const MOTIVOS = [
  ["spam", "Spam ou golpe", "Propaganda, links suspeitos, pedido de dinheiro"],
  ["assedio", "Assédio ou bullying", "Perseguição, humilhação, ameaça a alguém"],
  ["odio", "Discurso de ódio", "Ataque por raça, religião, gênero, orientação, origem"],
  ["nudez", "Nudez ou conteúdo sexual", "Inclui qualquer coisa envolvendo menores"],
  ["violencia", "Violência ou perigo", "Ameaça, incentivo à violência ou a se machucar"],
  ["falso", "Perfil falso ou golpe", "Se passando por outra pessoa ou marca"],
  ["outro", "Outro motivo", "Conte nos detalhes"],
];
const NOME_MOTIVO = Object.fromEntries(MOTIVOS.map(([k, t]) => [k, t]));
const NOME_TIPO = { post: "post", comentario: "comentário", mensagem: "mensagem", perfil: "perfil", clarao: "Momento" };

export const denunciar = (tipo, id) => { location.hash = `#/denunciar/${tipo}/${id}`; };

export async function telaDenunciar({ tipo, id }) {
  if (!NOME_TIPO[tipo]) return { redirecionar: "#/inicio" };
  let motivo = "";
  return { semBarra: true, html: `${topo(`Denunciar ${NOME_TIPO[tipo]}`, { voltar: "#/inicio" })}
    <p class="dica pad" style="padding-bottom:10px">Sua denúncia é anônima: a pessoa não fica sabendo quem denunciou. A moderação analisa e pode ocultar o conteúdo ou suspender a conta.</p>
    <div class="cartao" role="radiogroup" aria-label="Motivo">${MOTIVOS.map(([k, t, d]) => `<button class="linha motivo" data-a="motivo" data-k="${k}" role="radio" aria-checked="false"><span class="meio"><b>${esc(t)}</b><small>${esc(d)}</small></span><span class="radio"></span></button>`).join("")}</div>
    <div class="form"><label class="campo"><span>Detalhes (opcional)</span><textarea class="entrada" id="denDet" maxlength="500" placeholder="O que aconteceu?"></textarea></label><p class="erro" role="alert"></p></div>
    <div class="rodape-fixo"><button class="btn bloco perigo" id="btnDen" data-a="enviarDen">${icon("flag")}Enviar denúncia</button></div>`,
    acoes: {
      motivo: (el) => { motivo = el.dataset.k; $$(".motivo").forEach((b) => b.setAttribute("aria-checked", b === el)); $(".erro").textContent = ""; },
      enviarDen: async (el) => {
        if (!motivo) { $(".erro").textContent = "Escolha um motivo."; return; }
        el.classList.add("carregando");
        try { await api.denunciar({ tipo, id, motivo, detalhe: $("#denDet").value.trim() }); toast("Denúncia enviada. Obrigado por cuidar da Clareira 💙"); voltar(); }
        catch (e) { $(".erro").textContent = e.message; el.classList.remove("carregando"); }
      },
    } };
}

// opções do perfil de outra pessoa
export function menuPerfil(p) {
  const un = p.usuario ? `@${p.usuario}` : p.nome;
  folhaOpcoes(p.nome, [
    { ic: "link", t: "Compartilhar perfil", d: "Link e QR code", f: () => (location.hash = `#/qr/${p.usuario}`) },
    ...(api.definirMelhorAmigo && !p.bloqueei ? [p.melhorAmigo ? { ic: "star", t: "Tirar dos melhores amigos", d: "Ninguém é avisado", f: async () => { await api.definirMelhorAmigo(p.id, false); toast("Tirado(a) dos melhores amigos"); render(); } }
      : { ic: "star", t: "Adicionar aos melhores amigos", d: "Vê seus Momentos só para melhores amigos · ninguém é avisado", f: async () => { await api.definirMelhorAmigo(p.id, true); toast("Adicionado(a) aos melhores amigos ⭐"); render(); } }] : []),
    p.silenciei ? { ic: "mute", t: "Tirar do silêncio", d: `Os posts de ${un} voltam ao seu Início`, f: async () => { await api.dessilenciar(p.id); toast("Silêncio desfeito"); render(); } }
      : { ic: "mute", t: "Silenciar", d: "Some do Início, Reels e Momentos · a pessoa não é avisada", f: async () => { await api.silenciar(p.id); toast(`${un} silenciado(a)`); render(); } },
    p.bloqueei ? { ic: "ban", t: "Desbloquear", d: "A pessoa volta a ver seu perfil", f: async () => { await api.desbloquear(p.id); toast("Desbloqueado(a)"); render(); } }
      : { ic: "ban", t: "Bloquear", d: "Vocês deixam de se ver e não trocam mensagens", f: async () => { if (!confirm(`Bloquear ${un}? Vocês deixam de se ver, de se seguir e de trocar mensagens.`)) return; await api.bloquear(p.id); toast(`${un} bloqueado(a)`); render(); } },
    { ic: "flag", t: "Denunciar", d: "Anônimo · a pessoa não sabe quem denunciou", f: () => denunciar("perfil", p.id) },
    ...(api.eu()?.moderador ? [p.verificado ? { ic: "shield", t: "Tirar selo de verificado", d: "Moderação", f: async () => { if (!confirm(`Tirar o selo de ${un}?`)) return; await api.definirVerificado(p.id, false); toast("Selo tirado"); render(); } }
      : { ic: "check", t: "Dar selo de verificado", d: "Moderação · confirme antes que é a pessoa de verdade", f: async () => { if (!confirm(`Dar o selo de verificado para ${un}?`)) return; await api.definirVerificado(p.id, true); toast("Selo de verificado dado"); render(); } }] : []),
  ]);
}

export async function telaBloqueados() {
  const [bl, si] = await Promise.all([api.bloqueados(), api.silenciados()]);
  const lin = (p, a, rot) => `<div class="linha">${av(p, 44)}<span class="meio"><b>${esc(p.nome)}</b><small>@${esc(p.usuario)}</small></span><button class="btn sm suave" data-a="${a}" data-id="${p.id}">${rot}</button></div>`;
  return { nav: "perfil", semBarra: true, html: `${topo("Bloqueados e silenciados", { voltar: "#/ajustes" })}
    <div class="sec"><h2>Bloqueados</h2></div>
    ${bl.length ? `<div class="cartao" id="listaBloq">${bl.map((p) => lin(p, "desbloq", "Desbloquear")).join("")}</div>` : `<p class="dica pad">Ninguém bloqueado. Para bloquear, abra o perfil da pessoa e toque em ⋯.</p>`}
    <div class="sec"><h2>Silenciados</h2></div>
    ${si.length ? `<div class="cartao">${si.map((p) => lin(p, "dessil", "Tirar silêncio")).join("")}</div>` : `<p class="dica pad">Ninguém silenciado. Silenciar tira a pessoa do seu Início sem ela saber.</p>`}`,
    acoes: {
      desbloq: async (el) => { el.classList.add("carregando"); await api.desbloquear(el.dataset.id); toast("Desbloqueado(a)"); render(); },
      dessil: async (el) => { el.classList.add("carregando"); await api.dessilenciar(el.dataset.id); toast("Silêncio desfeito"); render(); },
    } };
}

let abaMod = "abertas";
export async function telaModeracao() {
  if (!api.eu()?.moderador) return { html: `${topo("Moderação", { voltar: "#/ajustes" })}${vazio("shield", "Só para a moderação", "Esta área aparece para quem faz parte da equipe de moderação.")}` };
  const [l, revs] = await Promise.all([api.filaModeracao(abaMod), api.revisoes("abertas").catch(() => [])]);
  const card = (d) => `<article class="cartao den" data-den="${d.id}">
    <div class="linha" style="min-height:0">${av(d.alvo_autor || {}, 40)}<span class="meio"><b>${esc(d.alvo_autor?.nome || "Alguém")}</b><small>${esc(NOME_TIPO[d.alvo_tipo])} · ${tempo(d.criado_em)}</small></span>
      <span class="tag ${d.status === "aberta" ? "alerta" : ""}">${d.status === "aberta" ? "aberta" : d.acao === "descartar" ? "descartada" : d.acao === "restaurar" ? "restaurado" : "ocultado"}</span></div>
    <div class="pad" style="padding-top:0;display:grid;gap:8px">
      <div><b>${esc(NOME_MOTIVO[d.motivo] || d.motivo)}</b>${d.detalhe ? `<p class="dica" style="margin-top:2px">“${esc(d.detalhe)}”</p>` : ""}</div>
      ${d.trecho ? `<blockquote class="trecho">${esc(d.trecho)}</blockquote>` : ""}
      ${d.midia_url ? `<div class="post-m ${d.midia_tipo === "audio" ? "audio" : ""}" style="margin:0">${midiaHTML(d.midia_tipo, d.midia_url)}</div>` : ""}
      <small class="dica">Denunciado por ${esc(d.denunciante?.nome || "alguém")}${d.alvo_tipo === "post" ? ` · <a href="#/post/${d.alvo_id}">abrir post</a>` : d.alvo_tipo === "perfil" ? ` · <a href="#/perfil/${d.alvo_id}">abrir perfil</a>` : ""}</small>
      <div class="acoes" style="display:flex;gap:8px;flex-wrap:wrap">${d.status === "aberta"
        ? `<button class="btn sm perigo" data-a="moderar" data-id="${d.id}" data-acao="ocultar">${icon("eye")}${d.alvo_tipo === "perfil" ? "Suspender perfil" : "Ocultar"}</button>
           <button class="btn sm suave" data-a="moderar" data-id="${d.id}" data-acao="descartar">Descartar</button>
           ${d.alvo_tipo !== "perfil" ? `<button class="btn sm contorno" data-a="moderar" data-id="${d.id}" data-acao="suspender">${icon("ban")}Suspender conta</button>` : ""}`
        : d.acao === "ocultar" ? `<button class="btn sm suave" data-a="moderar" data-id="${d.id}" data-acao="restaurar">Restaurar</button>` : ""}</div>
    </div></article>`;
  return { nav: "perfil", semBarra: true, html: `${topo("Moderação", { voltar: "#/ajustes" })}
    <a class="pf-painel" href="#/revisoes">${icon("shield")}<span><b>Pedidos de revisão</b><small>${revs.length ? `${revs.length} ${revs.length === 1 ? "conta suspensa pediu" : "contas suspensas pediram"} revisão` : "Contas suspensas que pediram revisão"}</small></span>${revs.length ? `<span class="nbadge">${revs.length}</span>` : ""}</a>
    <div class="chips">${[["abertas", "Abertas"], ["resolvidas", "Resolvidas"]].map(([k, t]) => `<button class="chip ${abaMod === k ? "on" : ""}" data-a="abaMod" data-k="${k}">${t}</button>`).join("")}</div>
    <div id="fila">${l.map(card).join("") || vazio("shield", abaMod === "abertas" ? "Nenhuma denúncia aberta" : "Nada resolvido ainda", abaMod === "abertas" ? "Quando alguém denunciar um post, comentário, mensagem, perfil ou Momento, aparece aqui." : "As denúncias analisadas ficam guardadas aqui.")}</div>
    ${api.modo === "demo" ? `<p class="dica pad" style="padding-bottom:24px">Modo demonstração: a primeira conta criada neste aparelho faz parte da moderação. No app de verdade, a moderação é ligada pelo dono do projeto no Supabase.</p>` : ""}`,
    acoes: {
      abaMod: (el) => { abaMod = el.dataset.k; render(); },
      moderar: async (el) => {
        const acao = el.dataset.acao; if (acao === "suspender" && !confirm("Suspender a conta? Ela some para todos e não consegue mais postar.")) return;
        el.classList.add("carregando"); await api.moderar(el.dataset.id, acao);
        toast({ ocultar: "Conteúdo ocultado", descartar: "Denúncia descartada", suspender: "Conta suspensa", restaurar: "Conteúdo restaurado" }[acao]); render();
      },
    } };
}
