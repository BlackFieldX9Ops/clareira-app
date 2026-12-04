// Ajustes extras: notificações, privacidade, sobre/termos/política, excluir conta, conta suspensa (pedido de revisão) e revisões da moderação.
import { api } from "../api/index.js";
import { VERSAO } from "./configuracoes.js";
import { $, icon, av, esc, tempo, toast, topo, vazio, marca } from "../ui.js";
import { render, voltar, trocar } from "../main.js";
import { estadoPush, ativarPush, desativarPush } from "../push.js";

const chave = (nome, on, titulo, desc, ic) => `<label class="linha alternar">${icon(ic)}<span class="meio"><b>${titulo}</b>${desc ? `<small>${desc}</small>` : ""}</span><input type="checkbox" class="chave" data-k="${nome}" ${on ? "checked" : ""}></label>`;
const seta = () => icon("chevright").replace("<svg", '<svg style="width:18px;height:18px;color:var(--tinta-3)"');
export const linhaLink = (href, ic, t, d = "", cls = "") => `<a class="linha${cls ? " " + cls : ""}" href="${href}">${icon(ic)}<span class="meio"><b>${t}</b>${d ? `<small>${d}</small>` : ""}</span>${seta()}</a>`;

export async function telaNotificacoesAjustes() {
  const [d, push] = await Promise.all([api.meusDados(), estadoPush().catch(() => ({ ok: false, motivo: "Indisponível" }))]); const n = d.config?.notif || {};
  const on = (k) => n[k] !== false;
  return { nav: "perfil", semBarra: true, html: `${topo("Notificações", { voltar: "#/ajustes" })}
    <div class="sec"><h2>No celular</h2></div>
    <div class="cartao">${push.ok ? `<label class="linha alternar">${icon("bell")}<span class="meio"><b>Notificações push</b><small>${push.bloqueado ? "Bloqueadas nas configurações do aparelho" : "Receba mensagens e avisos com o app fechado"}</small></span><input type="checkbox" class="chave" id="chPush" ${push.ativo ? "checked" : ""} ${push.bloqueado ? "disabled" : ""}></label>`
      : `<div class="linha">${icon("bell")}<span class="meio"><b>Notificações push</b><small>${esc(push.motivo)}</small></span></div>`}</div>
    <div class="sec"><h2>O que avisar</h2></div>
    <div class="cartao" id="notifs">
      ${chave("curtidas", on("curtidas"), "Curtidas e repostagens", "", "heart")}
      ${chave("comentarios", on("comentarios"), "Comentários", "", "comment")}
      ${chave("seguidores", on("seguidores"), "Novos seguidores e pedidos", "", "userplus")}
      ${chave("marcacoes", on("marcacoes"), "Quando me marcarem", "", "marcado")}
      ${chave("encontros", on("encontros"), "Encontros", "Presenças, conversa e lembrete 1 dia antes", "calendario")}
      ${chave("mensagens", on("mensagens"), "Mensagens", "Só no push; as conversas continuam em Mensagens", "chat")}
    </div>`,
    depois: (t) => {
      t.querySelectorAll("#notifs .chave").forEach((c) => c.addEventListener("change", async () => { await api.salvarConfig({ notif: { [c.dataset.k]: c.checked } }); toast("Salvo"); }));
      $("#chPush", t)?.addEventListener("change", async (e) => {
        const c = e.target; c.disabled = true;
        try { if (c.checked) { await ativarPush(); toast("Pronto! Você vai receber notificações neste aparelho."); } else { await desativarPush(); toast("Notificações desligadas neste aparelho"); } }
        catch (err) { c.checked = !c.checked; toast(err.message); } finally { c.disabled = false; }
      });
    } };
}

export async function telaPrivacidade() {
  const [d, eu] = await Promise.all([api.meusDados(), api.perfil(api.eu().id)]); const c = d.config || {};
  const opcoes = (k, atual, lista) => `<div class="seg" role="radiogroup">${lista.map(([v, l]) => `<button role="radio" class="${(atual || "todos") === v ? "on" : ""}" aria-checked="${(atual || "todos") === v}" data-a="opcao" data-k="${k}" data-v="${v}">${l}</button>`).join("")}</div>`;
  return { nav: "perfil", semBarra: true, html: `${topo("Privacidade", { voltar: "#/ajustes" })}
    <div class="sec"><h2>Conta</h2></div>
    <div class="cartao"><label class="linha alternar">${icon("lock")}<span class="meio"><b>Conta privada</b><small>Só quem você aprovar vê seus posts, Lampejos e destaques</small></span><input type="checkbox" class="chave" id="chPriv" ${eu.privado ? "checked" : ""}></label>
      ${linhaLink("#/pedidos", "userplus", "Pedidos para seguir", eu.pedidos ? `${eu.pedidos} aguardando` : "Nenhum agora")}</div>
    <div class="sec"><h2>Quem pode me mandar mensagem</h2></div>
    <div class="pad">${opcoes("quem_mensagem", c.quem_mensagem, [["todos", "Todos"], ["seguidos", "Quem eu sigo"], ["ninguem", "Ninguém"]])}<p class="dica" style="margin-top:6px">Conversas que já existem continuam abertas.</p></div>
    <div class="sec"><h2>Quem pode comentar nos meus posts</h2></div>
    <div class="pad">${opcoes("quem_comenta", c.quem_comenta, [["todos", "Todos"], ["seguidos", "Quem eu sigo"]])}</div>
    <div class="sec"><h2>Segurança</h2></div>
    <div class="cartao">${linhaLink("#/bloqueados", "ban", "Bloqueados e silenciados", "Quem você bloqueou ou tirou do seu Início")}</div>`,
    depois: (t) => { $("#chPriv", t).addEventListener("change", async (e) => {
      const priv = e.target.checked; if (!priv && !confirm("Deixar a conta pública? Quem pediu para seguir passa a seguir você.")) { e.target.checked = true; return; }
      await api.atualizarPerfil({ nome: eu.nome, usuario: eu.usuario, bio: eu.bio, privado: priv }); toast(priv ? "Conta privada ligada" : "Conta pública"); }); },
    acoes: { opcao: async (el) => { await api.salvarConfig({ [el.dataset.k]: el.dataset.v }); toast("Salvo"); render(); } } };
}

export function telaSobre() {
  return { nav: "perfil", semBarra: true, html: `${topo("Sobre a Clareira", { voltar: "#/ajustes" })}
    <div class="sobre">${marca()}<p>Uma rede social brasileira para fotos, vídeos, áudios, grupos e encontros — em ordem cronológica, sem algoritmo escolhendo por você.</p><small>Versão ${VERSAO} · ${api.modo === "demo" ? "modo demonstração" : "conectado ao servidor"}</small></div>
    <div class="cartao">${linhaLink("#/termos", "doc", "Termos de uso")}${linhaLink("#/politica-privacidade", "shield", "Política de privacidade")}
      <a class="linha" href="mailto:crms37840@gmail.com?subject=Clareira">${icon("chat")}<span class="meio"><b>Fale com a gente</b><small>Dúvidas, sugestões ou problemas</small></span>${seta()}</a></div>` };
}
const pagina = (titulo, secoes) => ({ nav: "perfil", semBarra: true, html: `${topo(titulo, { voltar: "#/sobre" })}<article class="texto-legal">${secoes.map(([h, p]) => `<h3>${h}</h3><p>${p}</p>`).join("")}<p class="dica">Última atualização: novembro de 2026. Este texto é um modelo inicial e deve ser revisado por um advogado antes do lançamento.</p></article>` });
export const telaTermos = () => pagina("Termos de uso", [
  ["1. Quem pode usar", "A Clareira é para pessoas com 13 anos ou mais. Ao criar uma conta você concorda com estes termos e com a Política de privacidade."],
  ["2. Sua conta", "Você é responsável pelo que acontece na sua conta. Use uma senha forte e não a compartilhe."],
  ["3. O que você posta", "O conteúdo continua sendo seu. Você nos autoriza a guardar e mostrar esse conteúdo para quem você escolheu (seguidores, grupos ou todos), só para fazer a Clareira funcionar."],
  ["4. O que não é permitido", "Assédio, discurso de ódio, nudez ou conteúdo sexual envolvendo menores, golpes, spam, violência, perfis falsos e qualquer coisa ilegal no Brasil."],
  ["5. Moderação", "Podemos ocultar conteúdo e suspender contas que quebrem estas regras. Quem for suspenso pode pedir revisão dentro do app."],
  ["6. Encerrar", "Você pode excluir sua conta quando quiser em Ajustes › Excluir conta. Isso apaga seus dados de forma permanente."],
]);
export const telaPolitica = () => pagina("Política de privacidade", [
  ["O que guardamos", "Nome, nome de usuário, e-mail, foto, bio e o que você posta (fotos, vídeos, áudios, textos, mensagens). Data de nascimento e gênero são opcionais e só você vê."],
  ["Para que usamos", "Só para a Clareira funcionar: mostrar seus posts, entregar mensagens, enviar notificações e manter a comunidade segura. Não vendemos seus dados e não mostramos anúncios baseados neles."],
  ["Quem vê", "Com a conta pública, qualquer pessoa logada vê seus posts. Com a conta privada, só quem você aprovar. Mensagens são vistas só por quem está na conversa (e pela moderação, se forem denunciadas)."],
  ["Onde fica", "Os dados ficam nos servidores do Supabase (banco de dados e arquivos), protegidos por regras de acesso por pessoa."],
  ["Seus direitos (LGPD)", "Você pode ver, corrigir e apagar seus dados a qualquer momento. Excluir a conta apaga tudo. Para outros pedidos, escreva para o contato em Sobre."],
]);

export async function telaExcluir() {
  const eu = api.eu();
  return { nav: "perfil", semBarra: true, html: `${topo("Excluir conta", { voltar: "#/ajustes" })}
    <div class="form"><div class="aviso perigo">${icon("trash")}<div><b>Isto não tem volta.</b><br>Serão apagados para sempre: seu perfil, posts, Lampejos, Clarões, comentários, curtidas, mensagens, grupos que você criou e encontros.</div></div>
      <label class="campo"><span>Para confirmar, digite seu usuário: <b>${esc(eu.usuario)}</b></span><input class="entrada" id="confUser" autocapitalize="none" autocomplete="off"></label>
      <p class="erro" role="alert"></p>
      <button class="btn perigo bloco" data-a="excluir">${icon("trash")}Excluir minha conta para sempre</button></div>`,
    acoes: { excluir: async (el) => {
      if ($("#confUser").value.trim().toLowerCase() !== eu.usuario) { $(".erro").textContent = "O usuário digitado não confere."; return; }
      if (!confirm("Última chance: excluir a conta e tudo o que é seu?")) return;
      el.classList.add("carregando");
      try { await api.excluirConta(); toast("Conta excluída. Até logo 💙"); location.hash = "#/boas-vindas"; location.reload(); }
      catch (e) { $(".erro").textContent = e.message; el.classList.remove("carregando"); }
    } } };
}

// conta suspensa: explica e deixa pedir revisão
export async function telaSuspensa() {
  const eu = api.eu(); if (!eu?.suspenso) return { redirecionar: "#/inicio" };
  const r = await api.minhaRevisao().catch(() => null);
  const status = r?.status === "aberta" ? `<div class="aviso">${icon("timer")}<div><b>Pedido enviado ${tempo(r.criado_em)}</b><br>A moderação vai analisar e responder aqui.</div></div>`
    : r?.status === "negada" ? `<div class="aviso perigo"><div><b>Seu último pedido foi negado.</b>${r.resposta ? `<br>Resposta: ${esc(r.resposta)}` : ""}<br>Você pode enviar um novo pedido com mais detalhes.</div></div>` : "";
  return { nav: "inicio", semBarra: true, html: `${topo("Conta suspensa", { voltar: "#/inicio" })}
    <div class="form"><div class="aviso perigo">${icon("shield")}<div><b>Sua conta foi suspensa pela moderação.</b><br>Enquanto isso, você não pode postar, comentar nem mandar mensagens, e seu perfil fica escondido.</div></div>
      ${status}
      ${r?.status === "aberta" ? "" : `<label class="campo"><span>Pedir revisão: explique o que aconteceu</span><textarea class="entrada" id="revTxt" rows="5" maxlength="1000" placeholder="Ex.: acho que foi um engano porque…"></textarea><small class="dica" id="revN">0/1000</small></label>
      <p class="erro" role="alert"></p><button class="btn bloco" data-a="pedir">${icon("send")}Enviar pedido de revisão</button>`}
      <a class="dica" href="#/termos">Ler as regras da Clareira</a></div>`,
    depois: (t) => { $("#revTxt", t)?.addEventListener("input", (e) => ($("#revN", t).textContent = `${e.target.value.length}/1000`)); },
    acoes: { pedir: async (el) => {
      const t = $("#revTxt").value.trim(); if (t.length < 10) { $(".erro").textContent = "Explique em pelo menos 10 letras."; return; }
      el.classList.add("carregando"); try { await api.pedirRevisao(t); toast("Pedido enviado à moderação"); render(); } catch (e) { $(".erro").textContent = e.message; el.classList.remove("carregando"); }
    } } };
}

// moderação: pedidos de revisão de contas suspensas
let abaRev = "abertas";
export async function telaRevisoes() {
  if (!api.eu()?.moderador) return { redirecionar: "#/ajustes" };
  const rs = await api.revisoes(abaRev);
  return { nav: "perfil", semBarra: true, html: `${topo("Pedidos de revisão", { voltar: "#/moderacao" })}
    <div class="chips"><button class="chip ${abaRev === "abertas" ? "on" : ""}" data-a="aba" data-k="abertas">Abertos</button><button class="chip ${abaRev !== "abertas" ? "on" : ""}" data-a="aba" data-k="resolvidas">Resolvidos</button></div>
    ${rs.length ? rs.map((r) => `<div class="cartao den"><div class="linha">${av(r.usuario, 40)}<span class="meio"><b>${esc(r.usuario.nome)}</b><small>@${esc(r.usuario.usuario)} · ${tempo(r.criado_em)}</small></span>${r.status !== "aberta" ? `<span class="tag ${r.status === "aceita" ? "" : "alerta"}">${r.status === "aceita" ? "Aceito" : "Negado"}</span>` : ""}</div>
      <p class="pad" style="white-space:pre-wrap;padding-bottom:10px">${esc(r.texto)}</p>${r.resposta ? `<p class="dica pad">Resposta: ${esc(r.resposta)}</p>` : ""}
      ${r.status === "aberta" ? `<div class="pad pf-acoes" style="padding-bottom:12px"><button class="btn sm" data-a="decidir" data-id="${r.id}" data-ok="1">${icon("check")}Tirar suspensão</button><button class="btn sm suave" data-a="decidir" data-id="${r.id}">Manter suspensão</button><a class="btn sm suave" href="#/perfil/${r.usuario.id}">Ver perfil</a></div>` : ""}</div>`).join("")
      : vazio("shield", abaRev === "abertas" ? "Nenhum pedido aberto" : "Nada resolvido ainda", "Quem for suspenso pode pedir revisão pelo app e aparece aqui.")}`,
    acoes: {
      aba: (el) => { abaRev = el.dataset.k; render(); },
      decidir: async (el) => { const resp = prompt(el.dataset.ok ? "Mensagem para a pessoa (opcional)" : "Motivo (a pessoa vai ver)", "") ?? null; if (resp === null) return; await api.decidirRevisao(el.dataset.id, !!el.dataset.ok, resp); toast(el.dataset.ok ? "Suspensão retirada" : "Suspensão mantida"); render(); },
    } };
}

export async function telaConversas() {
  const d = await api.meusDados(); const atual = d.config?.quem_mensagem || "todos";
  const opcoes = (k, agora, lista) => `<div class="seg" role="radiogroup">${lista.map(([v, l]) => `<button role="radio" class="${agora === v ? "on" : ""}" aria-checked="${agora === v}" data-a="opcao" data-k="${k}" data-v="${v}">${l}</button>`).join("")}</div>`;
  return { nav: "perfil", semBarra: true, html: `${topo("Conversas", { voltar: "#/ajustes" })}
    <div class="sec"><h2>Quem pode me mandar mensagem</h2></div>
    <div class="pad">${opcoes("quem_mensagem", atual, [["todos", "Todos"], ["seguidos", "Quem eu sigo"], ["ninguem", "Ninguém"]])}<p class="dica" style="margin-top:8px">Conversas que já existem continuam abertas. Você também encontra isso em Privacidade.</p></div>`,
    acoes: { opcao: async (el) => { await api.salvarConfig({ [el.dataset.k]: el.dataset.v }); toast("Salvo"); render(); } } };
}

const fmtBytes = (n) => { n = Math.max(0, Number(n) || 0); if (n < 1024) return `${n} B`; if (n < 1048576) return `${(n / 1024).toFixed(1).replace(".", ",")} KB`; return `${(n / 1048576).toFixed(1).replace(".", ",")} MB`; };

export async function telaDados() {
  let uso = 0, cota = 0;
  try { const e = await navigator.storage?.estimate?.(); if (e) { uso = e.usage || 0; cota = e.quota || 0; } } catch { /* */ }
  let local = 0; try { local = new Blob([Object.entries(localStorage).map(([k, v]) => k + v).join("")]).size; } catch { /* */ }
  return { nav: "perfil", semBarra: true, html: `${topo("Armazenamento e dados", { voltar: "#/ajustes" })}
    <div class="sec"><h2>Neste aparelho</h2></div>
    <div class="cartao">
      <div class="linha">${icon("caixa")}<span class="meio"><b>Uso estimado</b><small>${fmtBytes(uso)}${cota ? ` de ${fmtBytes(cota)} disponíveis` : ""}</small></span></div>
      <div class="linha">${icon("doc")}<span class="meio"><b>Dados locais do app</b><small>${fmtBytes(local)} no aparelho (login e preferências)</small></span></div>
    </div>
    <p class="dica pad">Isso é o que o app guarda neste celular. Fotos, vídeos e sua conta ficam no servidor e não entram nesta conta.</p>
    <div class="pad" style="display:grid;gap:10px;padding:16px 16px 30px">
      <button class="btn suave bloco" data-a="limparCache">${icon("caixa")}Limpar cache</button>
    </div>`,
    acoes: { limparCache: async (el) => {
      el.classList.add("carregando");
      try {
        if (globalThis.caches?.keys) { const ks = await caches.keys(); await Promise.all(ks.map((k) => caches.delete(k))); }
        toast("Cache limpo. Seus posts e sua conta continuam no lugar.");
      } catch (e) { toast(e.message || "Não deu para limpar o cache."); }
      finally { el.classList.remove("carregando"); }
    } } };
}

