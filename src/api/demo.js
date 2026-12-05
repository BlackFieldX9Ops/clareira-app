// Adaptador de DEMONSTRAÇÃO: funciona sem servidor, guardando tudo só neste aparelho (localStorage + IndexedDB).
// Mesmas funções do adaptador Supabase, para testar o app inteiro antes de conectar o banco de verdade.
import { extensao } from "../midia.js";
import { validarEnquete } from "./regras.js";
import { carregarCidades } from "../cidades.js";
import { metodosV06Demo, semearV06 } from "./demo-v06.js";

const CHAVE = "clareira-demo-v1";
const BASE = (import.meta.env?.BASE_URL || "/") + "demo/";
const uuid = () => crypto.randomUUID();
let _t = 0; const agora = () => { const t = Math.max(Date.now(), _t + 1); _t = t; return new Date(t).toISOString(); };
const atras = (min) => new Date(Date.now() - min * 60000).toISOString();

// ---------- arquivos no IndexedDB ----------
let _db;
const db = () => (_db ||= new Promise((ok, erro) => { const r = indexedDB.open("clareira-demo", 1); r.onupgradeneeded = () => r.result.createObjectStore("midia"); r.onsuccess = () => ok(r.result); r.onerror = () => erro(r.error); }));
const guardarBlob = async (k, b) => { const d = await db(); await new Promise((ok, e) => { const t = d.transaction("midia", "readwrite"); t.objectStore("midia").put(b, k); t.oncomplete = ok; t.onerror = () => e(t.error); }); };
const lerBlob = async (k) => { const d = await db(); return new Promise((ok) => { const r = d.transaction("midia").objectStore("midia").get(k); r.onsuccess = () => ok(r.result || null); r.onerror = () => ok(null); }); };
const urls = new Map();
async function urlDe(path) {
  if (!path) return null;
  if (path.startsWith("demo:")) return BASE + path.slice(5);
  if (urls.has(path)) return urls.get(path);
  const b = await lerBlob(path); const u = b ? URL.createObjectURL(b) : null; if (u) urls.set(path, u); return u;
}

// ---------- dados iniciais fictícios ----------
function semente() {
  const P = (id, usuario, nome, bio, av) => ({ id, usuario, nome, bio, avatar_url: av ? BASE + av : null, criado_em: atras(60 * 24 * 30) });
  const nina = "d0000000-0000-4000-8000-000000000003", teo = "d0000000-0000-4000-8000-000000000002", lu = "d0000000-0000-4000-8000-000000000005", davi = "d0000000-0000-4000-8000-000000000004";
  const g1 = "d1000000-0000-4000-8000-000000000001", g2 = "d1000000-0000-4000-8000-000000000002";
  const c1 = "d2000000-0000-4000-8000-000000000001", c2 = "d2000000-0000-4000-8000-000000000002";
  const s = {
    usuarios: [[nina, "nina@demo.clareira"], [teo, "teo@demo.clareira"], [lu, "lu@demo.clareira"], [davi, "davi@demo.clareira"]].map(([id, email]) => ({ id, email, senha: "demo123" })),
    perfis: [P(nina, "nina", "Nina Imaginária", "Cerâmica, gatos e café coado ☕", "av-p3.webp"), P(teo, "teo", "Teo Fictício", "Padeiro de fim de semana 🍞", "av-p2.webp"),
      P(lu, "lu.amostra", "Lu Amostra", "Gravura e tinta no dedo", "av-p5.webp"), P(davi, "davi", "Davi de Mentirinha", "Trilhas e fotos de montanha ⛰️", "av-p4.webp")],
    seguidores: [{ seguidor: nina, seguido: teo, criado_em: atras(900) }, { seguidor: teo, seguido: nina, criado_em: atras(900) }, { seguidor: lu, seguido: nina, criado_em: atras(800) }],
    grupos: [{ id: g1, nome: "Turma do Ateliê", descricao: "Gente que desenha, grava, cola e conversa. Encontros quinzenais.", capa_url: BASE + "cena3.webp", privado: false, dono: nina, criado_em: atras(5000) },
      { id: g2, nome: "Trilheiros do Domingo", descricao: "Trilhas leves perto da cidade, sempre aos domingos.", capa_url: BASE + "cena2.webp", privado: false, dono: davi, criado_em: atras(4000) }],
    grupo_membros: [{ grupo_id: g1, usuario_id: nina, papel: "admin", entrou_em: atras(5000) }, { grupo_id: g1, usuario_id: lu, papel: "membro", entrou_em: atras(4000) }, { grupo_id: g1, usuario_id: teo, papel: "membro", entrou_em: atras(3000) },
      { grupo_id: g2, usuario_id: davi, papel: "admin", entrou_em: atras(4000) }, { grupo_id: g2, usuario_id: teo, papel: "membro", entrou_em: atras(3500) }],
    posts: [
      { id: uuid(), autor: nina, grupo_id: null, legenda: "Dia de ateliê aberto: cerâmica, gravura e até mural na parede dos fundos ✨🎨", midia_tipo: "foto", midia_path: "demo:cena3.webp", criado_em: atras(12) },
      { id: uuid(), autor: davi, grupo_id: g2, legenda: "Nuvem baixa na subida de domingo. Quem foi sabe 🏔️", midia_tipo: "foto", midia_path: "demo:cena2.webp", criado_em: atras(47) },
      { id: uuid(), autor: teo, grupo_id: null, legenda: "Luz das cinco da tarde no telhado. Sem filtro, só paciência.", midia_tipo: "foto", midia_path: "demo:cena1.webp", criado_em: atras(130) },
      { id: uuid(), autor: lu, grupo_id: g1, legenda: "Prova de impressão: linóleo, duas cores 🐦", midia_tipo: "foto", midia_path: "demo:cena6.webp", criado_em: atras(300) },
      { id: uuid(), autor: nina, grupo_id: null, legenda: "Amanhecer no lago depois da trilha 🌅", midia_tipo: "foto", midia_path: "demo:cena9.webp", criado_em: atras(1500) }],
    curtidas: [], comentarios: [],
    conversas: [{ id: c1, tipo: "grupo", grupo_id: g1, criado_em: atras(5000), ultima_em: atras(40) }, { id: c2, tipo: "grupo", grupo_id: g2, criado_em: atras(4000), ultima_em: atras(90) }],
    conversa_membros: [[c1, nina], [c1, lu], [c1, teo], [c2, davi], [c2, teo]].map(([conversa_id, usuario_id]) => ({ conversa_id, usuario_id, lida_em: atras(1) })),
    mensagens: [{ id: uuid(), conversa_id: c1, autor: nina, texto: "Gente, quem leva a toalha pro piquenique?", midia_tipo: null, midia_path: null, criado_em: atras(60) },
      { id: uuid(), conversa_id: c1, autor: lu, texto: "Eu levo o bolo 🍰", midia_tipo: null, midia_path: null, criado_em: atras(40) },
      { id: uuid(), conversa_id: c2, autor: davi, texto: "Domingo às 7h na entrada do parque!", midia_tipo: null, midia_path: null, criado_em: atras(90) }],
    notificacoes: [],
  };
  s.curtidas.push({ post_id: s.posts[0].id, usuario_id: teo, criado_em: atras(10) }, { post_id: s.posts[0].id, usuario_id: lu, criado_em: atras(9) });
  s.comentarios.push({ id: uuid(), post_id: s.posts[0].id, autor: lu, texto: "Que cor linda! Qual é o esmalte?", criado_em: atras(8) });
  return s;
}
function semearClaroes(s) {
  const C = (autor, img, legenda, min) => ({ id: uuid(), autor, midia_tipo: "foto", midia_path: "demo:" + img, legenda, criado_em: atras(min), expira_em: new Date(Date.now() - min * 60000 + 864e5).toISOString(), oculto: false });
  s.claroes.push(C("d0000000-0000-4000-8000-000000000003", "cena5.webp", "Forno aceso desde cedo 🔥", 95), C("d0000000-0000-4000-8000-000000000003", "cena4.webp", "Resultado da fornada", 40),
    C("d0000000-0000-4000-8000-000000000002", "cena8.webp", "Pão de fermentação natural saindo agora", 25));
}
function semearLampejos(s) {
  const L = (autor, vid, legenda, min) => ({ id: uuid(), autor, grupo_id: null, legenda, midia_tipo: "video", midia_path: "demo:" + vid, lampejo: true, duracao: 6, vistas: 20 + Math.floor(min / 3), criado_em: atras(min), oculto: false });
  s.posts.push(L("d0000000-0000-4000-8000-000000000003", "lampejo5.mp4", "Abrindo o forno do ateliê 🔥 #ceramica", 70),
    L("d0000000-0000-4000-8000-000000000004", "lampejo9.mp4", "Amanhecer no lago, sem filtro 🌅", 260),
    L("d0000000-0000-4000-8000-000000000002", "lampejo7.mp4", "Fim de tarde no telhado", 520));
}
function semearEncontros(s) {
  const dia = (d, h) => { const x = new Date(); x.setDate(x.getDate() + d); x.setHours(h, 0, 0, 0); return x.toISOString(); };
  const E = (autor, grupo_id, titulo, descricao, d, h, local, cidade, capa) => ({ id: crypto.randomUUID(), autor, grupo_id, titulo, descricao, inicio: dia(d, h), fim: null, local, cidade, link: "", capa_path: capa ? "demo:" + capa : null, cancelado: false, criado_em: atras(600) });
  const a = E("d0000000-0000-4000-8000-000000000003", "d1000000-0000-4000-8000-000000000001", "Tarde de gravura no ateliê", "Traga papel e vontade de sujar as mãos. Tem café!", 2, 15, "Ateliê da Nina, Rua das Flores 120", "Recife", "cena3.webp");
  const b = E("d0000000-0000-4000-8000-000000000004", "d1000000-0000-4000-8000-000000000002", "Trilha leve do Pico", "Saída às 7h do portão do parque. Leve água e protetor.", 5, 7, "Portão principal do Parque Estadual", "Recife", "cena2.webp");
  s.encontros = [a, b];
  s.encontro_presencas = [{ encontro_id: a.id, usuario_id: "d0000000-0000-4000-8000-000000000005", resposta: "vou", criado_em: atras(300) }, { encontro_id: b.id, usuario_id: "d0000000-0000-4000-8000-000000000002", resposta: "talvez", criado_em: atras(200) }];
  s.encontro_comentarios = [{ id: crypto.randomUUID(), encontro_id: a.id, autor: "d0000000-0000-4000-8000-000000000005", texto: "Levo minhas goivas novas!", criado_em: atras(250) }];
}
// v0.5: cidades das pessoas fictícias, posts marcados com cidade, uma enquete e o selo de verificado
function semearV05(s) {
  const C = { "d0000000-0000-4000-8000-000000000003": 2611606, "d0000000-0000-4000-8000-000000000002": 2609600, "d0000000-0000-4000-8000-000000000005": 2611606, "d0000000-0000-4000-8000-000000000004": 2604106 };
  for (const p of s.perfis) if (C[p.id]) p.cidade_id = C[p.id];
  const nina = s.perfis.find((p) => p.id === "d0000000-0000-4000-8000-000000000003"); if (nina) nina.verificado = true;
  for (const p of s.posts) if (!p.grupo_id && !p.lampejo && C[p.autor]) p.cidade_id = C[p.autor];
  const e = { id: crypto.randomUUID(), autor: "d0000000-0000-4000-8000-000000000005", grupo_id: null, legenda: "Qual o melhor dia pra feira de troca de livros no Recife? 📚", midia_tipo: null, midia_path: null, criado_em: atras(45), oculto: false, extras: [], cidade_id: 2611606 };
  s.posts.push(e); s.enquetes.push({ post_id: e.id, opcoes: ["Sábado de manhã", "Domingo à tarde", "Sexta à noite"], fecha_em: new Date(Date.now() + 3 * 864e5).toISOString(), criado_em: e.criado_em });
  s.enquete_votos.push({ post_id: e.id, usuario_id: "d0000000-0000-4000-8000-000000000003", opcao: 0 }, { post_id: e.id, usuario_id: "d0000000-0000-4000-8000-000000000002", opcao: 0 }, { post_id: e.id, usuario_id: "d0000000-0000-4000-8000-000000000004", opcao: 1 });
  for (const x of s.encontros || []) if (x.cidade === "Recife") x.cidade_id = 2611606;
}
const SEMENTES = ["d0000000-0000-4000-8000-000000000003", "d0000000-0000-4000-8000-000000000002", "d0000000-0000-4000-8000-000000000005", "d0000000-0000-4000-8000-000000000004"];
const RESPOSTAS = ["Que legal! 😄", "Combinado!", "Hahaha, adorei", "Vamos sim!", "Me conta mais 👀", "Boa ideia!"];

export function criarApiDemo() {
  let S = null, ultimo = null; // ultimo: texto salvo mais recente (outra aba pode ter mudado)
  const carregar = () => {
    try { ultimo = localStorage.getItem(CHAVE); S = JSON.parse(ultimo); } catch { S = null; }
    if (!S) { S = semente(); salvar(false); }
    for (const k of ["bloqueios", "silenciados", "denuncias", "claroes", "clarao_vistas", "post_vistas", "salvos", "pedidos_seguir", "reposts", "marcacoes", "perfil_visitas", "destaques", "destaque_itens", "encontros", "encontro_presencas", "encontro_comentarios", "revisoes", "push_inscricoes", "enquetes", "enquete_votos", "conexoes", "melhores_amigos", "comentario_curtidas", "clarao_reacoes"]) S[k] ||= [];
    S.privados ||= {};
    if (!S.encontrosSemeados) { semearEncontros(S); S.encontrosSemeados = true; localStorage.setItem(CHAVE, (ultimo = JSON.stringify(S))); }
    if (!S.v05Semeado) { semearV05(S); S.v05Semeado = true; localStorage.setItem(CHAVE, (ultimo = JSON.stringify(S))); }
    if (!S.v06Semeado) { semearV06(S); S.v06Semeado = true; localStorage.setItem(CHAVE, (ultimo = JSON.stringify(S))); }
    if (!S.lampejosSemeados) { semearLampejos(S); S.lampejosSemeados = true; localStorage.setItem(CHAVE, (ultimo = JSON.stringify(S))); }
    // Momentos fictícios: se os da demonstração venceram, nascem outros (para sempre ter algo no topo do Início)
    const vivos = S.claroes.some((c) => SEMENTES.includes(c.autor) && c.expira_em > new Date().toISOString());
    if (!vivos) { semearClaroes(S); localStorage.setItem(CHAVE, (ultimo = JSON.stringify(S))); }
    return S;
  };
  const ouvintes = new Set();
  const avisar = () => ouvintes.forEach((f) => { try { f(); } catch (e) { console.error(e); } });
  function salvar(av = true) { localStorage.setItem(CHAVE, (ultimo = JSON.stringify(S))); if (av) avisar(); }
  addEventListener("storage", (e) => { if (e.key === CHAVE) { carregar(); avisar(); } });
  carregar();

  const sessaoId = () => sessionStorage.getItem("clareira-demo-sessao") || localStorage.getItem("clareira-demo-sessao");
  const uid = () => { const id = sessaoId(); return id && S.perfis.some((p) => p.id === id) ? id : null; };
  // arquivos enviados ficam como "idb:<caminho>" e viram link do aparelho na hora de mostrar
  const res = (v) => (typeof v === "string" && v.startsWith("idb:") ? urls.get(v.slice(4)) || null : v);
  const perfil = (id) => { const p = S.perfis.find((x) => x.id === id); return p ? { ...p, avatar_url: res(p.avatar_url), capa_url: res(p.capa_url) || null } : { id, nome: "Alguém", usuario: "" }; };
  const grupoDe = (g) => (g ? { ...g, capa_url: res(g.capa_url) } : g);
  const exigir = () => { if (localStorage.getItem(CHAVE) !== ultimo) carregar(); const u = uid(); if (!u) throw new Error("Entre na sua conta para continuar."); return u; };
  const membroGrupo = (g, u = uid()) => S.grupo_membros.some((m) => m.grupo_id === g && m.usuario_id === u);
  const grupoVisivel = (g) => { const x = S.grupos.find((y) => y.id === g); return x && (!x.privado || membroGrupo(g)); };
  const membroConv = (c, u = uid()) => S.conversa_membros.some((m) => m.conversa_id === c && m.usuario_id === u);
  const PREF = { curtida: "curtidas", repost: "compartilhamentos", comentario: "comentarios", seguiu: "seguidores", pedido: "seguidores", aceitou: "seguidores", encontro: "encontros", encontro_comentario: "encontros", lembrete: "encontros", marcou: "marcacoes",
    grupo: "grupos", conexao_pedido: "conexoes", conexao_aceita: "conexoes", mencao: "mencoes", resposta: "respostas", curtida_comentario: "curtidas_comentarios", reacao_clarao: "reacoes_claroes" };
  const cfg = (u) => S.privados?.[u]?.config || {};
  const notificar = (usuario_id, ator, tipo, extra = {}) => { if (PREF[tipo] && cfg(usuario_id).notif?.[PREF[tipo]] === false) return; if (usuario_id && usuario_id !== ator && !bloqueio(usuario_id, ator)) S.notificacoes.push({ id: uuid(), usuario_id, ator, tipo, post_id: null, grupo_id: null, lida: false, criado_em: agora(), ...extra }); };
  const bloqueio = (a, b) => S.bloqueios.some((x) => (x.bloqueador === a && x.bloqueado === b) || (x.bloqueador === b && x.bloqueado === a));
  const meBloqueou = (outro, eu = uid()) => S.bloqueios.some((x) => x.bloqueador === outro && x.bloqueado === eu);
  const euBloqueei = (outro, eu = uid()) => S.bloqueios.some((x) => x.bloqueador === eu && x.bloqueado === outro);
  const silenciei = (outro, eu = uid()) => S.silenciados.some((x) => x.quem === eu && x.silenciado === outro);
  const ehMod = () => !!S.perfis.find((p) => p.id === uid())?.moderador;
  const suspenso = (id) => !!S.perfis.find((p) => p.id === id)?.suspenso;
  const verPerfil = (id) => id === uid() || ehMod() || (!suspenso(id) && !meBloqueou(id) && !excluindo(id));
  const excluindo = (id) => !!S.perfis.find((p) => p.id === id)?.exclusao_em;
  const conectados = (a, b = uid()) => S.conexoes.some((x) => x.aceita && ((x.de === a && x.para === b) || (x.de === b && x.para === a)));
  const souMelhorAmigo = (dono, eu = uid()) => S.melhores_amigos.some((x) => x.dono === dono && x.amigo === eu);
  const perfilRaw = (id) => S.perfis.find((p) => p.id === id) || {};
  const sigoA = (a, eu = uid()) => S.seguidores.some((x) => x.seguidor === eu && x.seguido === a);
  const privado = (id) => !!S.perfis.find((p) => p.id === id)?.privado;
  const verAutor = (a) => a === uid() || ehMod() || !privado(a) || sigoA(a);
  const verPost = (p) => p && (!p.grupo_id || grupoVisivel(p.grupo_id)) && (p.autor === uid() || ehMod() || (!p.oculto && !bloqueio(uid(), p.autor) && !suspenso(p.autor) && !excluindo(p.autor) && (p.grupo_id || verAutor(p.autor)) && (p.publico !== "conexoes" || conectados(p.autor))));
  const aceitaDe = (dono, chave) => { const v = cfg(dono)[chave] || "todos"; return dono === uid() || v === "todos" || (v === "seguidos" && sigoA(uid(), dono)) || (v === "conexoes" && conectados(dono)); };
  const notaViva = (p) => (p?.nota && p.nota_em && Date.now() - new Date(p.nota_em) < 864e5 ? p.nota : "");
  const adminGrupo = (g, u = uid()) => S.grupo_membros.some((m) => m.grupo_id === g && m.usuario_id === u && m.papel === "admin");
  const podeModerarPost = (p) => p && (ehMod() || p.autor === uid() || (p.grupo_id && adminGrupo(p.grupo_id)));
  const naoSuspenso = () => { if (suspenso(uid())) throw new Error("Sua conta está suspensa pela moderação."); };
  const verClarao = (c) => c && (c.autor === uid() || ehMod() || (c.expira_em > new Date().toISOString() && !c.oculto && !bloqueio(uid(), c.autor) && (c.publico === "melhores" ? souMelhorAmigo(c.autor) : S.seguidores.some((s) => s.seguidor === uid() && s.seguido === c.autor))));
  const mencionar = (txt, ator, post, comentario_id = null) => {
    const us = [...new Set([...(txt || "").toLowerCase().matchAll(/@([a-z0-9_.]{3,30})/g)].map((m) => m[1]))].slice(0, 10);
    for (const u of us) { const alvo = S.perfis.find((x) => x.usuario === u); if (alvo && alvo.id !== ator && (!post.grupo_id || membroGrupo(post.grupo_id, alvo.id))) notificar(alvo.id, ator, "mencao", { post_id: post.id, comentario_id }); }
  };
  const semSensivelOculto = (p) => p.autor === uid() || !p.sensivel || cfg(uid()).sensivel !== "ocultar";
  const espera = (ms = 120) => new Promise((r) => setTimeout(r, ms));
  async function guardar(pasta, blob) { const path = `${pasta}/${uuid()}.${extensao(blob)}`; await guardarBlob(path, blob); return path; }
  async function postDe(p) {
    const eu = uid(), g = p.grupo_id ? S.grupos.find((x) => x.id === p.grupo_id) : null;
    return { id: p.id, autor: perfil(p.autor), grupo: g ? { id: g.id, nome: g.nome } : null, legenda: p.legenda, midia_tipo: p.midia_tipo, midia_url: await urlDe(p.midia_path), criado_em: p.criado_em,
      curtidas: S.curtidas.filter((c) => c.post_id === p.id).length, comentarios: S.comentarios.filter((c) => c.post_id === p.id).length, curti: S.curtidas.some((c) => c.post_id === p.id && c.usuario_id === eu), oculto: !!p.oculto,
      lampejo: !!p.lampejo, duracao: p.duracao || null, vistas: p.vistas || 0, salvei: S.salvos.some((x) => x.post_id === p.id && x.usuario_id === eu), sigo: S.seguidores.some((x) => x.seguidor === eu && x.seguido === p.autor),
      extras: await Promise.all((p.extras || []).map(urlDe)), reposts: S.reposts.filter((x) => x.post_id === p.id).length, repostei: S.reposts.some((x) => x.post_id === p.id && x.usuario_id === eu),
      marcados: S.marcacoes.filter((x) => x.post_id === p.id).map((x) => perfil(x.usuario_id)), cidade_id: p.cidade_id || null, transcricao: p.transcricao || null, enquete: enqueteDe(p.id),
      publico: p.publico || "todos", sensivel: !!p.sensivel, comentarios_off: !!p.comentarios_off, fixado: !!p.fixado_em, editado: !!p.editado_em,
      pode_compartilhar: p.autor === eu || (perfilRaw(p.autor).permitir_compartilhar !== false && (p.publico || "todos") === "todos" && !p.grupo_id),
      curtidas_ocultas: !!perfilRaw(p.autor).ocultar_curtidas && p.autor !== eu, ...(perfilRaw(p.autor).ocultar_curtidas && p.autor !== eu ? { curtidas: null } : {}) };
  }
  function enqueteDe(id) {
    const e = S.enquetes.find((x) => x.post_id === id); if (!e) return null;
    const vs = S.enquete_votos.filter((x) => x.post_id === id); const votos = e.opcoes.map((_, i) => vs.filter((v) => v.opcao === i).length);
    return { opcoes: e.opcoes, fecha_em: e.fecha_em, votos, total: vs.length, meu: vs.find((v) => v.usuario_id === uid())?.opcao ?? null };
  }
  // escopo do feed: "cidade" (a minha), "regiao" (região imediata do IBGE) ou "brasil" (todos os posts com cidade)
  async function filtroEscopo(escopo) {
    const eu = S.perfis.find((x) => x.id === uid()); if (escopo !== "brasil" && !eu?.cidade_id) return () => false;
    if (escopo === "cidade") return (p) => p.cidade_id === eu.cidade_id;
    if (escopo === "regiao") { const { porId } = await carregarCidades(); const r = porId.get(eu.cidade_id)?.regiao; return (p) => !!p.cidade_id && porId.get(p.cidade_id)?.regiao === r; }
    return (p) => !!p.cidade_id;
  }
  const verEncontro = (e) => e && (e.autor === uid() || ehMod() || (!suspenso(e.autor) && !bloqueio(uid(), e.autor) && (e.grupo_id ? grupoVisivel(e.grupo_id) : verAutor(e.autor))));
  async function encontroDe(e) {
    const ps = S.encontro_presencas.filter((x) => x.encontro_id === e.id); const g = e.grupo_id ? S.grupos.find((x) => x.id === e.grupo_id) : null;
    return { id: e.id, titulo: e.titulo, descricao: e.descricao, capa_url: await urlDe(e.capa_path), inicio: e.inicio, fim: e.fim, local: e.local, cidade: e.cidade, link: e.link, cancelado: !!e.cancelado,
      grupo: g ? { id: g.id, nome: g.nome } : null, vou: ps.filter((x) => x.resposta === "vou").length, talvez: ps.filter((x) => x.resposta === "talvez").length, minha: ps.find((x) => x.usuario_id === uid())?.resposta || null, autor: perfil(e.autor), cidade_id: e.cidade_id || null };
  }
  async function msgDe(m) { return { ...m, autor: perfil(m.autor), midia_url: await urlDe(m.midia_path) }; }
  function abrirDiretaSync(a, b) {
    const k = [a, b].sort().join(":"); let c = S.conversas.find((x) => x.chave_direta === k);
    if (!c) { c = { id: uuid(), tipo: "direta", grupo_id: null, chave_direta: k, criado_em: agora(), ultima_em: agora() }; S.conversas.push(c); S.conversa_membros.push({ conversa_id: c.id, usuario_id: a, lida_em: agora() }, { conversa_id: c.id, usuario_id: b, lida_em: agora() }); }
    return c.id;
  }
  function inserirMensagem(conversa_id, autor, dados) {
    const m = { id: uuid(), conversa_id, autor, texto: dados.texto || "", midia_tipo: dados.midia_tipo || null, midia_path: dados.midia_path || null, transcricao: dados.transcricao || null, criado_em: agora() };
    S.mensagens.push(m); const c = S.conversas.find((x) => x.id === conversa_id); if (c) c.ultima_em = m.criado_em;
    const cm = S.conversa_membros.find((x) => x.conversa_id === conversa_id && x.usuario_id === autor); if (cm) cm.lida_em = m.criado_em;
    return m;
  }
  // pessoas fictícias respondem sozinhas na conversa 1:1 (só na demonstração)
  function respostaSimulada(convId) {
    const c = S.conversas.find((x) => x.id === convId); if (!c || c.tipo !== "direta") return;
    const outro = S.conversa_membros.find((m) => m.conversa_id === convId && m.usuario_id !== uid())?.usuario_id;
    if (!SEMENTES.includes(outro)) return;
    setTimeout(() => { carregar(); inserirMensagem(convId, outro, { texto: RESPOSTAS[Math.floor(Math.random() * RESPOSTAS.length)] }); salvar(); }, 1600);
  }

  const api = {
    modo: "demo",
    async sessao() { const u = uid(); if (!u) return null; return { user: { id: u, email: S.usuarios.find((x) => x.id === u)?.email } }; },
    aoMudarSessao() { return () => {}; },
    async cadastrar({ email, senha, nome, usuario, cidadeId = null, nascimento = null, aceitouTermos = false }) {
      await espera(); email = email.trim().toLowerCase();
      if (!/^\S+@\S+\.\S+$/.test(email)) throw new Error("Digite um e-mail válido.");
      if ((senha || "").length < 8) throw new Error("A senha precisa ter pelo menos 8 caracteres.");
      if (nascimento && new Date(nascimento + "T12:00:00") > new Date(new Date().setFullYear(new Date().getFullYear() - 18))) throw new Error("Você precisa ter 18 anos ou mais para usar a Clareira.");
      if (S.usuarios.some((u) => u.email === email)) throw new Error("Esse e-mail já tem conta. Tente entrar.");
      let base = (usuario || email.split("@")[0]).toLowerCase().replace(/[^a-z0-9_.]/g, "").slice(0, 24); if (base.length < 3) base += "usr";
      let u = base, n = 0; while (S.perfis.some((p) => p.usuario === u)) u = base + ++n;
      const id = uuid();
      S.usuarios.push({ id, email, senha }); if (nascimento || aceitouTermos) S.privados[id] = { nascimento: nascimento || null, genero: null, config: {}, termos_em: aceitouTermos ? agora() : null }; const primeira = !S.perfis.some((p) => !SEMENTES.includes(p.id));
      S.perfis.push({ id, usuario: u, nome: (nome || u).slice(0, 60), bio: "", avatar_url: null, criado_em: agora(), moderador: primeira, suspenso: false, verificado: false, cidade_id: cidadeId ? Number(cidadeId) : null });
      // para a demonstração não começar vazia: segue duas pessoas fictícias e recebe um oi
      for (const s of SEMENTES.slice(0, 2)) S.seguidores.push({ seguidor: id, seguido: s, criado_em: agora() });
      const c = abrirDiretaSync(id, SEMENTES[0]); inserirMensagem(c, SEMENTES[0], { texto: `Oi, ${(nome || u).split(" ")[0]}! Bem-vinda(o) à Clareira 💙` });
      notificar(id, SEMENTES[0], "seguiu"); S.seguidores.push({ seguidor: SEMENTES[0], seguido: id, criado_em: agora() });
      sessionStorage.setItem("clareira-demo-sessao", id); localStorage.setItem("clareira-demo-sessao", id); salvar();
      return { precisaConfirmar: false };
    },
    async entrar({ email, senha }) {
      await espera(); const e = email.trim().toLowerCase().replace(/^@/, ""); const porUsuario = !e.includes("@") ? S.perfis.find((p) => p.usuario === e)?.id : null;
      const u = S.usuarios.find((x) => (porUsuario ? x.id === porUsuario : x.email === e) && x.senha === senha);
      if (!u) throw new Error(porUsuario || !e.includes("@") ? "Usuário ou senha incorretos." : "E-mail ou senha incorretos.");
      sessionStorage.setItem("clareira-demo-sessao", u.id); localStorage.setItem("clareira-demo-sessao", u.id); return api.sessao();
    },
    async recuperarSenha() { await espera(); },
    async trocarSenha(senha) { const u = S.usuarios.find((x) => x.id === exigir()); u.senha = senha; salvar(); },
    async sair() { sessionStorage.removeItem("clareira-demo-sessao"); localStorage.removeItem("clareira-demo-sessao"); },
    eu: () => (uid() ? perfil(uid()) : null),
    async apagarTudoDemo() { localStorage.removeItem(CHAVE); localStorage.removeItem("clareira-demo-sessao"); sessionStorage.clear(); indexedDB.deleteDatabase("clareira-demo"); },

    async perfil(chave) {
      const eu = exigir(); const p0 = S.perfis.find((x) => x.id === chave || x.usuario === chave); if (!p0 || !verPerfil(p0.id)) return null; const p = perfil(p0.id);
      return { ...p, seguidores: S.seguidores.filter((s) => s.seguido === p.id).length, seguindo: S.seguidores.filter((s) => s.seguidor === p.id).length,
        posts: S.posts.filter((x) => x.autor === p.id && !x.grupo_id).length, sigo: S.seguidores.some((s) => s.seguidor === eu && s.seguido === p.id), meSegue: S.seguidores.some((s) => s.seguidor === p.id && s.seguido === eu), bloqueei: euBloqueei(p.id), silenciei: silenciei(p.id),
        nota: notaViva(p0), podeVer: verAutor(p.id), pedidoEnviado: S.pedidos_seguir.some((x) => x.solicitante === eu && x.alvo === p.id), pedidos: p.id === eu ? S.pedidos_seguir.filter((x) => x.alvo === eu).length : 0 };
    },
    async atualizarPerfil({ nome, usuario, bio, avatar, localizacao, site, whatsapp, privado: priv, nascimento, genero, cidadeId }) {
      const eu = exigir(); await espera();
      if (!/^[a-z0-9_.]{3,30}$/.test(usuario)) throw new Error("Usuário: use 3 a 30 letras minúsculas, números, ponto ou _.");
      if (S.perfis.some((p) => p.usuario === usuario && p.id !== eu)) throw new Error("Esse nome de usuário já está em uso.");
      if (whatsapp && !/^[0-9]{10,15}$/.test(whatsapp)) throw new Error("Confira: localização até 60 letras, site até 200 e WhatsApp só com números (DDD + número).");
      if (nascimento && (new Date(nascimento) > new Date(Date.now() - 13 * 365.25 * 864e5))) throw new Error("Você precisa ter pelo menos 13 anos.");
      const p = S.perfis.find((x) => x.id === eu); Object.assign(p, { nome: nome.slice(0, 60), usuario, bio: (bio || "").slice(0, 160) });
      for (const [k, v] of Object.entries({ localizacao, site, whatsapp })) if (v !== undefined) p[k] = String(v).slice(0, k === "site" ? 200 : 60);
      if (cidadeId !== undefined) p.cidade_id = cidadeId ? Number(cidadeId) : null;
      if (priv !== undefined) { if (p.privado && !priv) { S.pedidos_seguir.filter((x) => x.alvo === eu).forEach((x) => { if (!sigoA(eu, x.solicitante)) S.seguidores.push({ seguidor: x.solicitante, seguido: eu, criado_em: agora() }); }); S.pedidos_seguir = S.pedidos_seguir.filter((x) => x.alvo !== eu); } p.privado = !!priv; }
      if (nascimento !== undefined || genero !== undefined) S.privados[eu] = { ...(S.privados[eu] || { config: {} }), nascimento: nascimento || null, genero: genero || null };
      if (avatar) { const path = await guardar(eu, avatar); await urlDe(path); p.avatar_url = "idb:" + path; }
      salvar(); return perfil(eu);
    },
    async buscarPessoas(q) { const eu = exigir(); q = q.trim().toLowerCase(); if (!q) return []; return S.perfis.filter((p) => p.id !== eu && verPerfil(p.id) && p.aparecer_busca !== false && (p.nome.toLowerCase().includes(q) || p.usuario.includes(q))).slice(0, 30).map((p) => perfil(p.id)); },
    async sugestoes() {
      const eu = exigir(); const sigo = S.seguidores.filter((s) => s.seguidor === eu).map((s) => s.seguido);
      return S.perfis.filter((p) => p.id !== eu && verPerfil(p.id) && p.aparecer_busca !== false && !bloqueio(eu, p.id) && !sigoA(p.id)).map((p) => {
        const c = sigo.filter((x) => sigoA(p.id, x)); const n1 = c.length ? perfil(c[0]).nome.split(" ")[0] : "";
        return { ...perfil(p.id), motivo: c.length ? (c.length === 1 ? `${n1} segue` : `${n1} e mais ${c.length - 1} em comum`) : "Sugestões para você", _n: c.length };
      }).sort((a, b) => b._n - a._n).slice(0, 12);
    },
    async seguir(id) {
      const eu = exigir(); if (bloqueio(eu, id)) throw new Error("Você não tem permissão para fazer isso.");
      if (privado(id) && !sigoA(id)) { if (!S.pedidos_seguir.some((x) => x.solicitante === eu && x.alvo === id)) { S.pedidos_seguir.push({ solicitante: eu, alvo: id, criado_em: agora() }); notificar(id, eu, "pedido"); salvar(); } return "pedido"; }
      if (!sigoA(id)) { S.seguidores.push({ seguidor: eu, seguido: id, criado_em: agora() }); notificar(id, eu, "seguiu"); salvar(); } return "seguindo";
    },
    async cancelarPedido(id) { const eu = exigir(); S.pedidos_seguir = S.pedidos_seguir.filter((x) => !(x.solicitante === eu && x.alvo === id)); salvar(); },
    async pedidosSeguir() { const eu = exigir(); return S.pedidos_seguir.filter((x) => x.alvo === eu && verPerfil(x.solicitante)).map((x) => ({ ...perfil(x.solicitante), pedido_em: x.criado_em })); },
    async responderPedido(id, aceitar) {
      const eu = exigir(); if (!S.pedidos_seguir.some((x) => x.solicitante === id && x.alvo === eu)) throw new Error("Pedido não encontrado.");
      S.pedidos_seguir = S.pedidos_seguir.filter((x) => !(x.solicitante === id && x.alvo === eu));
      if (aceitar && !bloqueio(eu, id)) { if (!sigoA(eu, id)) S.seguidores.push({ seguidor: id, seguido: eu, criado_em: agora() }); notificar(id, eu, "aceitou"); } salvar();
    },
    notaViva,
    async definirNota(nota) { const eu = exigir(); const p = S.perfis.find((x) => x.id === eu); p.nota = (nota || "").trim().slice(0, 60); p.nota_em = p.nota ? agora() : null; salvar(); return perfil(eu); },
    async meusDados() { const eu = exigir(); return { nascimento: null, genero: null, config: {}, ...(S.privados[eu] || {}) }; },
    async salvarConfig(mudar) { const eu = exigir(); const d = S.privados[eu] || { config: {} }; const a = d.config || {}; d.config = { ...a, ...mudar, notif: { ...(a.notif || {}), ...(mudar.notif || {}) } }; S.privados[eu] = d; salvar(false); return d.config; },
    async registrarVisita(id) { const eu = uid(); if (!eu || !id || id === eu) return; const dia = new Date().toISOString().slice(0, 10); if (!S.perfil_visitas.some((x) => x.perfil_id === id && x.visitante === eu && x.dia === dia)) { S.perfil_visitas.push({ perfil_id: id, visitante: eu, dia }); salvar(false); } },
    async painel() {
      const eu = exigir(); const lim = new Date(Date.now() - 30 * 864e5).toISOString(); const v = S.perfil_visitas.filter((x) => x.perfil_id === eu && x.dia > lim.slice(0, 10));
      const meus = S.posts.filter((p) => p.autor === eu); const ids = new Set(meus.map((p) => p.id));
      return { visitas: v.length, visitantes: new Set(v.map((x) => x.visitante)).size, alcance: meus.filter((p) => p.criado_em > lim).reduce((s, p) => s + (p.vistas || 0), 0), curtidas: S.curtidas.filter((c) => ids.has(c.post_id) && c.criado_em > lim).length };
    },
    async deixarDeSeguir(id) { const eu = exigir(); S.seguidores = S.seguidores.filter((s) => !(s.seguidor === eu && s.seguido === id)); salvar(); },
    async conexoes(id, tipo) { exigir(); const l = tipo === "seguidores" ? S.seguidores.filter((s) => s.seguido === id).map((s) => s.seguidor) : S.seguidores.filter((s) => s.seguidor === id).map((s) => s.seguido); return l.filter(verPerfil).map(perfil); },

    async feed({ antes = null, autor = null, grupo = null, salvos = false, repostou = null, marcado = null, escopo = null } = {}) {
      const eu = exigir(); await espera(60);
      if (escopo === "paravoce" || escopo === "seguindo") { // v0.6.2 (migração 9)
        const sigo = new Set(S.seguidores.filter((s) => s.seguidor === eu).map((s) => s.seguido)), con = new Set(S.conexoes.filter((x) => x.aceita && (x.de === eu || x.para === eu)).map((x) => (x.de === eu ? x.para : x.de))), meus = new Set(S.grupo_membros.filter((m) => m.usuario_id === eu).map((m) => m.grupo_id));
        const entra = escopo === "seguindo" ? (p) => !p.grupo_id && (p.autor === eu || sigo.has(p.autor))
          : (p) => (!p.grupo_id && ((p.publico || "todos") === "todos" || p.autor === eu || sigo.has(p.autor) || con.has(p.autor))) || meus.has(p.grupo_id);
        return Promise.all(S.posts.filter((p) => (!antes || p.criado_em < antes) && verPost(p) && (p.autor === eu || !p.oculto) && !silenciei(p.autor) && entra(p))
          .filter(semSensivelOculto).sort((a, b) => (a.criado_em < b.criado_em ? 1 : -1)).slice(0, 15).map(postDe));
      }
      if (escopo) {
        const f = await filtroEscopo(escopo);
        return Promise.all(S.posts.filter((p) => !p.grupo_id && !p.lampejo && f(p) && (!antes || p.criado_em < antes) && verPost(p) && (p.autor === eu || !p.oculto) && !silenciei(p.autor)).sort((a, b) => (a.criado_em < b.criado_em ? 1 : -1)).slice(0, 15).map(postDe));
      }
      if (salvos || repostou || marcado) {
        const ids = salvos ? S.salvos.filter((x) => x.usuario_id === eu).map((x) => x.post_id) : repostou ? S.reposts.filter((x) => x.usuario_id === repostou).map((x) => x.post_id) : S.marcacoes.filter((x) => x.usuario_id === marcado).map((x) => x.post_id);
        const set = new Set(ids); return Promise.all(S.posts.filter((p) => set.has(p.id) && verPost(p) && (!antes || p.criado_em < antes)).sort((a, b) => (a.criado_em < b.criado_em ? 1 : -1)).slice(0, 15).map(postDe));
      }
      const sigo = new Set([...S.seguidores.filter((s) => s.seguidor === eu).map((s) => s.seguido), ...S.conexoes.filter((x) => x.aceita && (x.de === eu || x.para === eu)).map((x) => (x.de === eu ? x.para : x.de))]); const meus = new Set(S.grupo_membros.filter((m) => m.usuario_id === eu).map((m) => m.grupo_id));
      const l = S.posts.filter((p) => (!antes || p.criado_em < antes) && verPost(p) && (p.autor === eu || !p.oculto) && (grupo || autor || !silenciei(p.autor)) && (grupo ? p.grupo_id === grupo : autor ? p.autor === autor && !p.grupo_id : (!p.grupo_id && (p.autor === eu || sigo.has(p.autor))) || meus.has(p.grupo_id)))
        .filter(semSensivelOculto).sort((a, b) => (a.criado_em < b.criado_em ? 1 : -1)).slice(0, 15);
      return Promise.all(l.map(postDe));
    },
    async post(id) { exigir(); const p = S.posts.find((x) => x.id === id); return verPost(p) ? postDe(p) : null; },
    async criarPost({ legenda, blob, tipo, grupoId, lampejo = false, duracao = null, extras = [], marcados = [], cidadeId = null, transcricao = null, enquete = null, publico = "todos", sensivel = false, comentariosOff = false }) {
      const opcoes = enquete ? validarEnquete(enquete) : null; if (enquete && !legenda?.trim()) throw new Error("Escreva a pergunta da enquete.");
      if (extras.length > 9) throw new Error("No máximo 10 fotos por post.");
      const eu = exigir(); if (lampejo && (tipo !== "video" || !blob)) throw new Error("O Reel precisa de um vídeo."); if (lampejo && duracao > 61) throw new Error("O Reel pode ter até 60 segundos."); naoSuspenso(); if (grupoId && !membroGrupo(grupoId)) throw new Error("Entre no grupo para postar nele.");
      if (!blob && !legenda?.trim()) throw new Error("Escreva algo ou escolha uma foto, vídeo ou áudio.");
      const midia_path = blob ? await guardar(eu, blob) : null; await espera(200);
      const p = { id: uuid(), autor: eu, grupo_id: grupoId || null, legenda: legenda || "", midia_tipo: blob ? tipo : null, midia_path, lampejo: !!lampejo, duracao: lampejo ? duracao : null, vistas: 0, criado_em: agora(), extras: tipo === "foto" ? await Promise.all(extras.map((b) => guardar(eu, b))) : [], cidade_id: !grupoId && cidadeId ? Number(cidadeId) : null, transcricao: transcricao && blob && (tipo === "audio" || tipo === "video") ? transcricao.slice(0, 5000) : null }; S.posts.push(p);
      if (opcoes) S.enquetes.push({ post_id: p.id, opcoes, fecha_em: new Date(Date.now() + enquete.horas * 36e5).toISOString(), criado_em: p.criado_em });
      Object.assign(p, { publico: publico === "conexoes" && !grupoId ? "conexoes" : "todos", sensivel: !!sensivel, comentarios_off: !!comentariosOff });
      for (const u of marcados) if (u !== eu && !bloqueio(eu, u)) { S.marcacoes.push({ post_id: p.id, usuario_id: u, criado_em: agora() }); notificar(u, eu, "marcou", { post_id: p.id }); }
      mencionar(p.legenda, eu, p);
      salvar(); return p.id;
    },
    async apagarPost(id) { exigir(); const p = S.posts.find((x) => x.id === id); if (!p || !(p.autor === uid() || ehMod() || (p.grupo_id && adminGrupo(p.grupo_id)))) throw new Error("Você não pode apagar este post."); S.posts = S.posts.filter((x) => x.id !== id); salvar(); },
    async curtir(id, on) {
      const eu = exigir(); if (on && !verPost(S.posts.find((x) => x.id === id))) throw new Error("Você não tem permissão para fazer isso."); const tem = S.curtidas.some((c) => c.post_id === id && c.usuario_id === eu);
      if (on && !tem) { S.curtidas.push({ post_id: id, usuario_id: eu, criado_em: agora() }); const p = S.posts.find((x) => x.id === id); if (p) notificar(p.autor, eu, "curtida", { post_id: id }); }
      if (!on) S.curtidas = S.curtidas.filter((c) => !(c.post_id === id && c.usuario_id === eu)); salvar();
    },
    async comentarios(postId) { const eu = exigir(); if (!verPost(S.posts.find((x) => x.id === postId))) return []; return S.comentarios.filter((c) => c.post_id === postId && (c.autor === eu || (!c.oculto && !bloqueio(eu, c.autor) && !suspenso(c.autor)))).sort((a, b) => (a.criado_em > b.criado_em ? 1 : -1)).map((c) => ({ ...c, autor: perfil(c.autor) })); },
    async comentar(postId, texto, respostaA = null) {
      const eu = exigir(); naoSuspenso(); const pp = S.posts.find((x) => x.id === postId);
      if (!verPost(pp) || bloqueio(eu, pp.autor)) throw new Error("Você não tem permissão para fazer isso.");
      if (pp.comentarios_off && pp.autor !== eu) throw new Error("Os comentários deste post estão desativados.");
      if (!aceitaDe(pp.autor, "quem_comenta")) throw new Error(cfg(pp.autor).quem_comenta === "conexoes" ? "Só conexões podem comentar." : "Só quem essa pessoa segue pode comentar.");
      const pai = respostaA ? S.comentarios.find((c) => c.id === respostaA && c.post_id === postId) : null;
      const c = { id: uuid(), post_id: postId, autor: eu, texto, resposta_a: pai?.id || null, criado_em: agora() }; S.comentarios.push(c);
      notificar(pp.autor, eu, "comentario", { post_id: postId, comentario_id: c.id });
      if (pai && pai.autor !== pp.autor) notificar(pai.autor, eu, "resposta", { post_id: postId, comentario_id: c.id });
      mencionar(texto, eu, pp, c.id); salvar();
    },
    async apagarComentario(id) { const eu = exigir(); const c = S.comentarios.find((x) => x.id === id); if (!c || !(c.autor === eu || podeModerarPost(S.posts.find((p) => p.id === c.post_id)))) throw new Error("Você não pode apagar este comentário."); S.comentarios = S.comentarios.filter((x) => x.id !== id); salvar(); },

    async meusGrupos() { const eu = exigir(); return S.grupo_membros.filter((m) => m.usuario_id === eu).map((m) => ({ ...grupoDe(S.grupos.find((g) => g.id === m.grupo_id)), papel: m.papel, sou_membro: true })).filter((g) => g.id); },
    async explorarGrupos(q = "") { const eu = exigir(); q = q.trim().toLowerCase(); return S.grupos.filter((g) => !g.privado && !membroGrupo(g.id, eu) && (!q || g.nome.toLowerCase().includes(q))).map(grupoDe); },
    async grupo(id) { const eu = exigir(); const g = S.grupos.find((x) => x.id === id); if (!g || !grupoVisivel(id)) return null; const m = S.grupo_membros.find((x) => x.grupo_id === id && x.usuario_id === eu);
      return { ...grupoDe(g), membros: S.grupo_membros.filter((x) => x.grupo_id === id).length, sou_membro: !!m, papel: m?.papel || null }; },
    async criarGrupo({ nome, descricao, privado, capa }) {
      const eu = exigir(); if ((nome || "").trim().length < 2) throw new Error("Dê um nome ao grupo (pelo menos 2 letras).");
      const id = uuid(); let capa_url = null; if (capa) { const path = await guardar(eu, capa); await urlDe(path); capa_url = "idb:" + path; }
      S.grupos.push({ id, nome: nome.trim(), descricao: descricao || "", capa_url, privado: !!privado, dono: eu, criado_em: agora() });
      S.grupo_membros.push({ grupo_id: id, usuario_id: eu, papel: "admin", entrou_em: agora() });
      const c = uuid(); S.conversas.push({ id: c, tipo: "grupo", grupo_id: id, criado_em: agora(), ultima_em: agora() }); S.conversa_membros.push({ conversa_id: c, usuario_id: eu, lida_em: agora() });
      salvar(); return id;
    },
    async entrarGrupo(id) {
      const eu = exigir(); const g = S.grupos.find((x) => x.id === id); if (!g || g.privado) throw new Error("Esse grupo é fechado: peça convite a um admin.");
      if (!membroGrupo(id)) { S.grupo_membros.push({ grupo_id: id, usuario_id: eu, papel: "membro", entrou_em: agora() }); const c = S.conversas.find((x) => x.grupo_id === id); if (c) S.conversa_membros.push({ conversa_id: c.id, usuario_id: eu, lida_em: atras(1e5) }); notificar(g.dono, eu, "grupo", { grupo_id: id }); salvar(); }
    },
    async sairGrupo(id) { const eu = exigir(); S.grupo_membros = S.grupo_membros.filter((m) => !(m.grupo_id === id && m.usuario_id === eu)); const c = S.conversas.find((x) => x.grupo_id === id); if (c) S.conversa_membros = S.conversa_membros.filter((m) => !(m.conversa_id === c.id && m.usuario_id === eu)); salvar(); },
    async membrosGrupo(id) { exigir(); return S.grupo_membros.filter((m) => m.grupo_id === id && verPerfil(m.usuario_id)).map((m) => ({ ...perfil(m.usuario_id), papel: m.papel, dono: S.grupos.find((g) => g.id === id)?.dono === m.usuario_id })); },

    async conversas() {
      const eu = exigir();
      return S.conversa_membros.filter((m) => m.usuario_id === eu).map((cm) => {
        const c = S.conversas.find((x) => x.id === cm.conversa_id); if (!c) return null;
        const ms = S.mensagens.filter((m) => m.conversa_id === c.id && (m.autor === eu || (!m.oculto && !euBloqueei(m.autor)))); const u = ms[ms.length - 1];
        if (c.tipo === "direta" && !u) return null;
        if (c.tipo === "direta") { const o = S.conversa_membros.find((m) => m.conversa_id === c.id && m.usuario_id !== eu)?.usuario_id; if (bloqueio(eu, o) || !verPerfil(o)) return null; }
        const g = c.grupo_id ? S.grupos.find((x) => x.id === c.grupo_id) : null; const outro = c.tipo === "direta" ? perfil(S.conversa_membros.find((m) => m.conversa_id === c.id && m.usuario_id !== eu)?.usuario_id) : null;
        return { id: c.id, tipo: c.tipo, titulo: g ? g.nome : outro.nome, foto: g ? { nome: g.nome, avatar_url: res(g.capa_url) } : outro, grupo_id: c.grupo_id, outro_id: outro?.id,
          ultima: u ? { texto: u.texto, midia_tipo: u.midia_tipo, minha: u.autor === eu } : null, ultima_em: u?.criado_em || c.ultima_em, nao_lidas: ms.filter((m) => m.autor !== eu && m.criado_em > cm.lida_em).length };
      }).filter(Boolean).sort((a, b) => (a.ultima_em < b.ultima_em ? 1 : -1));
    },
    async abrirDireta(outroId) { const eu = exigir(); if (outroId === eu) throw new Error("pessoa inválida"); if (bloqueio(eu, outroId)) throw new Error("Não é possível conversar com essa pessoa."); if (!S.conversas.some((c) => c.chave_direta === [eu, outroId].sort().join(":")) && !aceitaDe(outroId, "quem_mensagem")) throw new Error(cfg(outroId).quem_mensagem === "ninguem" ? "Essa pessoa não está recebendo mensagens novas." : cfg(outroId).quem_mensagem === "conexoes" ? "Essa pessoa só recebe mensagens das conexões dela." : "Essa pessoa só recebe mensagens de quem ela segue."); const id = abrirDiretaSync(eu, outroId); salvar(false); return id; },
    async conversaDoGrupo(grupoId) { exigir(); return S.conversas.find((c) => c.grupo_id === grupoId)?.id || null; },
    async conversa(id) {
      const eu = exigir(); const c = S.conversas.find((x) => x.id === id); if (!c || !membroConv(id)) return null;
      const membros = S.conversa_membros.filter((m) => m.conversa_id === id).map((m) => perfil(m.usuario_id));
      if (c.tipo === "grupo") { const g = S.grupos.find((x) => x.id === c.grupo_id); return { id, tipo: "grupo", titulo: g?.nome, foto: { nome: g?.nome, avatar_url: res(g?.capa_url) }, grupo_id: c.grupo_id, membros }; }
      const outro = membros.find((p) => p.id !== eu); return { id, tipo: "direta", titulo: outro?.nome, foto: outro, outro, membros };
    },
    async mensagens(convId) { const eu = exigir(); if (!membroConv(convId)) return []; return Promise.all(S.mensagens.filter((m) => m.conversa_id === convId && (m.autor === eu || (!m.oculto && !euBloqueei(m.autor)))).slice(-60).map(msgDe)); },
    async enviarMensagem(convId, { texto = "", blob = null, tipo = null, transcricao = null }) {
      const eu = exigir(); if (!membroConv(convId)) throw new Error("Você não participa dessa conversa."); naoSuspenso();
      const cv = S.conversas.find((x) => x.id === convId); if (cv?.tipo === "direta" && S.conversa_membros.some((m) => m.conversa_id === convId && m.usuario_id !== eu && bloqueio(eu, m.usuario_id))) throw new Error("Não é possível conversar com essa pessoa.");
      const midia_path = blob ? await guardar(convId, blob) : null; carregar();
      const m = inserirMensagem(convId, eu, { texto, midia_tipo: blob ? tipo : null, midia_path, transcricao: blob && tipo === "audio" && transcricao ? transcricao.slice(0, 5000) : null }); salvar(); respostaSimulada(convId); return msgDe(m);
    },
    async marcarLida(convId) { const eu = uid(); const cm = S.conversa_membros.find((x) => x.conversa_id === convId && x.usuario_id === eu); if (cm) { cm.lida_em = agora(); salvar(); } },
    assinarMensagens(convId, cb) {
      let visto = new Set(S.mensagens.filter((m) => m.conversa_id === convId).map((m) => m.id));
      const f = async () => { for (const m of S.mensagens.filter((x) => x.conversa_id === convId && !visto.has(x.id) && !x.oculto && !euBloqueei(x.autor))) { visto.add(m.id); cb(await msgDe(m)); } };
      ouvintes.add(f); return () => ouvintes.delete(f);
    },
    assinarGeral(cb) { const f = () => cb("mudou"); ouvintes.add(f); return () => ouvintes.delete(f); },

    // ---------- Reels (vídeos curtos) ----------
    async lampejos({ antes = null, autor = null } = {}) {
      const eu = exigir();
      const l = S.posts.filter((p) => p.lampejo && (!antes || p.criado_em < antes) && verPost(p) && !suspenso(p.autor) && (p.autor === eu || !p.oculto) && (!autor || p.autor === autor) && (autor || p.autor === eu || !silenciei(p.autor)))
        .filter(semSensivelOculto).sort((a, b) => (a.criado_em < b.criado_em ? 1 : -1)).slice(0, 10);
      return Promise.all(l.map(postDe));
    },
    async verLampejo(id) { const eu = exigir(); const p = S.posts.find((x) => x.id === id); if (!verPost(p) || S.post_vistas.some((v) => v.post_id === id && v.usuario_id === eu)) return; S.post_vistas.push({ post_id: id, usuario_id: eu, visto_em: agora() }); if (p.autor !== eu) p.vistas = (p.vistas || 0) + 1; salvar(false); },
    async salvarPost(id, on) { const eu = exigir(); if (on && !verPost(S.posts.find((x) => x.id === id))) throw new Error("Você não tem permissão para fazer isso."); S.salvos = S.salvos.filter((x) => !(x.post_id === id && x.usuario_id === eu)); if (on) S.salvos.push({ post_id: id, usuario_id: eu, criado_em: agora() }); salvar(false); },

    // ---------- segurança ----------
    async denunciar({ tipo, id, motivo, detalhe = "" }) {
      const eu = exigir(); await espera(150); let alvo = null;
      if (tipo === "post") { const p = S.posts.find((x) => x.id === id); if (verPost(p)) alvo = { autor: p.autor, t: p.legenda, mt: p.midia_tipo, mp: p.midia_path }; }
      else if (tipo === "comentario") { const c = S.comentarios.find((x) => x.id === id); if (c && verPost(S.posts.find((p) => p.id === c.post_id))) alvo = { autor: c.autor, t: c.texto, post_id: c.post_id }; }
      else if (tipo === "mensagem") { const m = S.mensagens.find((x) => x.id === id); if (m && membroConv(m.conversa_id)) alvo = { autor: m.autor, t: m.texto, mt: m.midia_tipo, mp: m.midia_path }; }
      else if (tipo === "perfil") { const p = S.perfis.find((x) => x.id === id); if (p && verPerfil(id)) alvo = { autor: p.id, t: `${p.nome} (@${p.usuario}) ${p.bio || ""}`, mt: p.avatar_url ? "foto" : null, mp: p.avatar_url }; }
      else if (tipo === "clarao") { const c = S.claroes.find((x) => x.id === id); if (verClarao(c)) alvo = { autor: c.autor, t: c.legenda, mt: c.midia_tipo, mp: c.midia_path }; }
      if (!alvo) throw new Error("Conteúdo não encontrado.");
      if (alvo.autor === eu) throw new Error("Você não pode denunciar o seu próprio conteúdo.");
      if (S.denuncias.some((d) => d.denunciante === eu && d.alvo_tipo === tipo && d.alvo_id === id)) throw new Error("Você já denunciou isso. Obrigado!");
      S.denuncias.push({ id: uuid(), denunciante: eu, alvo_tipo: tipo, alvo_id: id, alvo_autor: alvo.autor, motivo, detalhe: (detalhe || "").slice(0, 500), trecho: (alvo.t || "").slice(0, 1000), midia_tipo: alvo.mt || null, midia_path: alvo.mp || null, post_id: alvo.post_id || null, status: "aberta", acao: null, criado_em: agora() });
      salvar();
    },
    async bloquear(id) {
      const eu = exigir(); if (id === eu || euBloqueei(id)) return;
      S.bloqueios.push({ bloqueador: eu, bloqueado: id, criado_em: agora() });
      S.seguidores = S.seguidores.filter((s) => !((s.seguidor === eu && s.seguido === id) || (s.seguidor === id && s.seguido === eu)));
      const par = (a, b) => (a === eu && b === id) || (a === id && b === eu);
      S.conexoes = S.conexoes.filter((x) => !par(x.de, x.para)); S.melhores_amigos = S.melhores_amigos.filter((x) => !par(x.dono, x.amigo)); S.pedidos_seguir = S.pedidos_seguir.filter((x) => !par(x.solicitante, x.alvo)); salvar();
    },
    async desbloquear(id) { const eu = exigir(); S.bloqueios = S.bloqueios.filter((x) => !(x.bloqueador === eu && x.bloqueado === id)); salvar(); },
    async bloqueados() { const eu = exigir(); return S.bloqueios.filter((x) => x.bloqueador === eu).map((x) => perfil(x.bloqueado)); },
    async silenciar(id) { const eu = exigir(); if (!silenciei(id)) { S.silenciados.push({ quem: eu, silenciado: id, criado_em: agora() }); salvar(); } },
    async dessilenciar(id) { const eu = exigir(); S.silenciados = S.silenciados.filter((x) => !(x.quem === eu && x.silenciado === id)); salvar(); },
    async silenciados() { const eu = exigir(); return S.silenciados.filter((x) => x.quem === eu).map((x) => perfil(x.silenciado)); },

    // ---------- moderação ----------
    async filaModeracao(aba = "abertas") {
      exigir(); if (!ehMod()) return [];
      const l = S.denuncias.filter((d) => (aba === "abertas") === (d.status === "aberta")).sort((a, b) => (a.criado_em < b.criado_em ? 1 : -1)).slice(0, 100);
      return Promise.all(l.map(async (d) => ({ ...d, denunciante: perfil(d.denunciante), alvo_autor: d.alvo_autor ? perfil(d.alvo_autor) : null, midia_url: !d.midia_path ? null : d.alvo_tipo === "perfil" ? perfil(d.alvo_id).avatar_url : await urlDe(d.midia_path) })));
    },
    async moderar(id, acao) {
      exigir(); if (!ehMod()) throw new Error("Só a moderação pode fazer isso.");
      const d = S.denuncias.find((x) => x.id === id); if (!d) throw new Error("Denúncia não encontrada.");
      if (acao === "ocultar" || acao === "restaurar") {
        const v = acao === "ocultar"; const col = { post: S.posts, comentario: S.comentarios, mensagem: S.mensagens, clarao: S.claroes }[d.alvo_tipo];
        if (col) { const x = col.find((y) => y.id === d.alvo_id); if (x) x.oculto = v; } else { const p = S.perfis.find((y) => y.id === d.alvo_id); if (p) p.suspenso = v; }
      } else if (acao === "suspender") { const p = S.perfis.find((y) => y.id === d.alvo_autor); if (p) p.suspenso = true; }
      else if (acao !== "descartar") throw new Error("Ação inválida.");
      for (const x of S.denuncias) if (x.alvo_tipo === d.alvo_tipo && x.alvo_id === d.alvo_id && (x.status === "aberta" || x.id === d.id)) Object.assign(x, { status: acao === "descartar" ? "descartada" : "resolvida", acao, resolvida_por: uid(), resolvida_em: agora() });
      salvar();
    },

    // ---------- admin de grupo ----------
    async editarGrupo(id, { nome, descricao, privado, capa }) {
      exigir(); if (!adminGrupo(id)) throw new Error("Só admins editam o grupo."); if ((nome || "").trim().length < 2) throw new Error("Dê um nome ao grupo (pelo menos 2 letras).");
      const g = S.grupos.find((x) => x.id === id); Object.assign(g, { nome: nome.trim(), descricao: descricao || "", privado: !!privado });
      if (capa) { const path = await guardar(uid(), capa); await urlDe(path); g.capa_url = "idb:" + path; } salvar();
    },
    async removerMembro(g, u) {
      exigir(); const gr = S.grupos.find((x) => x.id === g); if (!adminGrupo(g) || gr?.dono === u) throw new Error("Não foi possível remover essa pessoa.");
      S.grupo_membros = S.grupo_membros.filter((m) => !(m.grupo_id === g && m.usuario_id === u)); const c = S.conversas.find((x) => x.grupo_id === g);
      if (c) S.conversa_membros = S.conversa_membros.filter((m) => !(m.conversa_id === c.id && m.usuario_id === u)); salvar();
    },
    async definirPapel(g, u, papel) {
      exigir(); const gr = S.grupos.find((x) => x.id === g); const m = S.grupo_membros.find((x) => x.grupo_id === g && x.usuario_id === u);
      if (!adminGrupo(g) || !m || gr?.dono === u) throw new Error("Não foi possível mudar o papel."); m.papel = papel; salvar();
    },
    async adicionarMembro(g, u) {
      exigir(); if (!adminGrupo(g)) throw new Error("Só admins adicionam pessoas."); if (membroGrupo(g, u)) return;
      S.grupo_membros.push({ grupo_id: g, usuario_id: u, papel: "membro", entrou_em: agora() }); const c = S.conversas.find((x) => x.grupo_id === g);
      if (c) S.conversa_membros.push({ conversa_id: c.id, usuario_id: u, lida_em: atras(1e5) }); salvar();
    },

    // ---------- Momentos (24 h) ----------
    async claroes() {
      const eu = exigir(); const agoraIso = new Date().toISOString(); const por = new Map();
      for (const c of S.claroes.filter((x) => x.expira_em > agoraIso && verClarao(x) && (x.autor === eu || !x.oculto) && (x.autor === eu || !silenciei(x.autor))).sort((a, b) => (a.criado_em > b.criado_em ? 1 : -1))) {
        if (!por.has(c.autor)) por.set(c.autor, { autor: perfil(c.autor), itens: [] });
        por.get(c.autor).itens.push({ id: c.id, midia_tipo: c.midia_tipo, midia_url: await urlDe(c.midia_path), legenda: c.legenda, musica: c.musica || null, criado_em: c.criado_em, expira_em: c.expira_em, visto: c.autor === eu || S.clarao_vistas.some((v) => v.clarao_id === c.id && v.usuario_id === eu), publico: c.publico || "todos" });
      }
      return [...por.values()].map((g) => ({ ...g, novos: g.itens.some((i) => !i.visto) })).sort((a, b) => (a.autor.id === eu ? -1 : b.autor.id === eu ? 1 : b.novos - a.novos || (a.itens.at(-1).criado_em < b.itens.at(-1).criado_em ? 1 : -1)));
    },
    async criarClarao({ blob, tipo, legenda = "", musica = null, musicaInicio = null, publico = "todos" }) {
      const eu = exigir(); naoSuspenso(); if (!blob) throw new Error("Escolha uma foto, vídeo ou áudio para o Momento.");
      const midia_path = await guardar(eu, blob); const id = uuid(); const t = agora();
      S.claroes.push({ id, autor: eu, midia_tipo: tipo, midia_path, legenda: (legenda || "").slice(0, 200), musica: musica ? String(musica).trim().slice(0, 60) : null, musica_inicio: musica && musicaInicio != null ? Math.max(0, musicaInicio) : null, criado_em: t, expira_em: new Date(new Date(t).getTime() + 864e5).toISOString(), oculto: false, publico: publico === "melhores" ? "melhores" : "todos" });
      salvar(); return id;
    },
    async verClarao(id) { const eu = exigir(); const c = S.claroes.find((x) => x.id === id); if (!verClarao(c) || c.autor === eu || S.clarao_vistas.some((v) => v.clarao_id === id && v.usuario_id === eu)) return; S.clarao_vistas.push({ clarao_id: id, usuario_id: eu, visto_em: agora() }); salvar(false); },
    async vistasClarao(id) { const eu = exigir(); const c = S.claroes.find((x) => x.id === id); if (!c || c.autor !== eu) return []; return S.clarao_vistas.filter((v) => v.clarao_id === id).sort((a, b) => (a.visto_em < b.visto_em ? 1 : -1)).map((v) => ({ ...perfil(v.usuario_id), visto_em: v.visto_em })); },
    async apagarClarao(id) { const eu = exigir(); const c = S.claroes.find((x) => x.id === id); if (!c || !(c.autor === eu || ehMod())) throw new Error("Você não pode apagar este Momento."); S.claroes = S.claroes.filter((x) => x.id !== id); S.clarao_vistas = S.clarao_vistas.filter((v) => v.clarao_id !== id); salvar(); },


    async notificacoes() {
      const eu = exigir();
      return Promise.all(S.notificacoes.filter((n) => n.usuario_id === eu && verPerfil(n.ator)).sort((a, b) => (a.criado_em < b.criado_em ? 1 : -1)).slice(0, 60).map(async (n) => {
        const p = n.post_id ? S.posts.find((x) => x.id === n.post_id) : null; const g = n.grupo_id ? S.grupos.find((x) => x.id === n.grupo_id) : null;
        return { ...n, ator: perfil(n.ator), post: p ? { legenda: p.legenda, midia_tipo: p.midia_tipo, midia_url: await urlDe(p.midia_path) } : null, grupo: g ? { nome: g.nome } : null, encontro: n.encontro_id ? { titulo: S.encontros.find((e) => e.id === n.encontro_id)?.titulo || "Encontro" } : null };
      }));
    },
    async marcarNotificacoesLidas() { const eu = uid(); let m = false; S.notificacoes.forEach((n) => { if (n.usuario_id === eu && !n.lida) { n.lida = true; m = true; } }); if (m) salvar(false); },
    async contadores() {
      const eu = uid(); if (!eu) return { notificacoes: 0, mensagens: 0 };
      return { notificacoes: S.notificacoes.filter((n) => n.usuario_id === eu && !n.lida).length, mensagens: (await api.conversas()).reduce((s, c) => s + c.nao_lidas, 0) };
    },

    async votar(postId, opcao) {
      const eu = exigir(); naoSuspenso(); const p = S.posts.find((x) => x.id === postId); const e = S.enquetes.find((x) => x.post_id === postId);
      if (!e || !verPost(p)) throw new Error("Você não tem permissão para fazer isso.");
      if (e.fecha_em <= new Date().toISOString()) throw new Error("Esta enquete já encerrou.");
      if (!(opcao >= 0 && opcao < e.opcoes.length)) throw new Error("Opção inválida.");
      if (S.enquete_votos.some((v) => v.post_id === postId && v.usuario_id === eu)) throw new Error("Você já votou nesta enquete.");
      S.enquete_votos.push({ post_id: postId, usuario_id: eu, opcao }); salvar(); return enqueteDe(postId);
    },
    async definirTranscricao(tipo, id, texto) {
      const eu = exigir(); const t = (texto || "").trim().slice(0, 5000) || null;
      const x = tipo === "mensagem" ? S.mensagens.find((m) => m.id === id && m.autor === eu && m.midia_tipo === "audio") : S.posts.find((m) => m.id === id && m.autor === eu && (m.midia_tipo === "audio" || m.midia_tipo === "video"));
      if (!x) throw new Error("Só quem gravou pode guardar o texto do áudio."); x.transcricao = t; salvar();
    },
    transcricaoServidor: false,
    async transcreverNoServidor() { throw new Error("Na demonstração não há servidor de transcrição."); },
    async definirVerificado(id, valor) { exigir(); if (!ehMod()) throw new Error("Só a moderação dá o selo de verificado."); const p = S.perfis.find((x) => x.id === id); if (!p) throw new Error("Perfil não encontrado."); p.verificado = !!valor; salvar(); },
    async repostar(id, on) {
      const eu = exigir(); const p = S.posts.find((x) => x.id === id); if (on && !verPost(p)) throw new Error("Você não tem permissão para fazer isso.");
      if (on && p.autor !== eu && (perfilRaw(p.autor).permitir_compartilhar === false || p.publico === "conexoes" || p.grupo_id)) throw new Error("Essa pessoa não permite compartilhar este post.");
      const tem = S.reposts.some((x) => x.post_id === id && x.usuario_id === eu);
      if (on && !tem) { S.reposts.push({ post_id: id, usuario_id: eu, criado_em: agora() }); notificar(p.autor, eu, "repost", { post_id: id }); }
      if (!on) S.reposts = S.reposts.filter((x) => !(x.post_id === id && x.usuario_id === eu)); salvar();
    },
    // ---------- destaques ----------
    async destaques(autor) {
      exigir(); if (!verAutor(autor) || bloqueio(uid(), autor)) return [];
      return Promise.all(S.destaques.filter((d) => d.autor === autor).map(async (d) => ({ ...d, itens: await Promise.all(S.destaque_itens.filter((i) => i.destaque_id === d.id).map(async (i) => ({ ...i, midia_url: await urlDe(i.midia_path) }))) }))).then((l) => l.filter((d) => d.itens.length));
    },
    async destacarClarao(clarao, destaque = null, titulo = null) {
      const eu = exigir(); const c = S.claroes.find((x) => x.id === clarao && x.autor === eu); if (!c) throw new Error("Só dá para destacar os seus Momentos.");
      let d = destaque && S.destaques.find((x) => x.id === destaque && x.autor === eu);
      if (!d) { d = { id: uuid(), autor: eu, titulo: (titulo || "").trim().slice(0, 30) || "Destaques", criado_em: agora() }; S.destaques.push(d); }
      S.destaque_itens.push({ id: uuid(), destaque_id: d.id, autor: eu, midia_tipo: c.midia_tipo, midia_path: c.midia_path, legenda: c.legenda, musica: c.musica || null, musica_inicio: c.musica_inicio ?? null, criado_em: agora() }); salvar(); return d.id;
    },
    async apagarDestaque(id) { const eu = exigir(); S.destaques = S.destaques.filter((d) => !(d.id === id && d.autor === eu)); S.destaque_itens = S.destaque_itens.filter((i) => S.destaques.some((d) => d.id === i.destaque_id)); salvar(); },
    async renomearDestaque(id, titulo) { const eu = exigir(); const d = S.destaques.find((x) => x.id === id && x.autor === eu); if (d) { d.titulo = titulo.slice(0, 30); salvar(); } },

    // ---------- Encontros ----------
    async encontros({ filtro = "proximos", grupo = null, cidade = null, escopo = null } = {}) {
      const fe = escopo && escopo !== "brasil" ? await filtroEscopo(escopo) : null;
      const eu = exigir(); const lim = new Date(Date.now() - 6 * 36e5).toISOString(); const cid = (cidade || "").toLowerCase();
      const l = S.encontros.filter((e) => verEncontro(e) && (e.fim || e.inicio) > lim && (!fe || fe(e))
        && (filtro === "vou" ? S.encontro_presencas.some((x) => x.encontro_id === e.id && x.usuario_id === eu) : filtro === "meus" ? e.autor === eu : filtro === "grupo" ? e.grupo_id === grupo : true)
        && (!cid || e.cidade.toLowerCase() === cid || e.local.toLowerCase().includes(cid))).sort((a, b) => (a.inicio < b.inicio ? -1 : 1));
      return Promise.all(l.map(encontroDe));
    },
    async encontro(id) {
      exigir(); const e = S.encontros.find((x) => x.id === id); if (!verEncontro(e)) return null;
      return { ...(await encontroDe(e)), pessoas: S.encontro_presencas.filter((x) => x.encontro_id === id && verPerfil(x.usuario_id)).map((x) => ({ ...perfil(x.usuario_id), resposta: x.resposta })), podeEditar: e.autor === uid() || ehMod() || (e.grupo_id && adminGrupo(e.grupo_id)) };
    },
    async criarEncontro({ titulo, descricao = "", inicio, fim = null, local = "", cidade = "", link = "", grupoId = null, capa = null, cidadeId = null }) {
      const eu = exigir(); naoSuspenso(); await espera();
      if ((titulo || "").trim().length < 3) throw new Error("Dê um título com pelo menos 3 letras.");
      if (!inicio || isNaN(new Date(inicio))) throw new Error("Escolha o dia e a hora.");
      if (!local.trim() && !link.trim()) throw new Error("Diga onde vai ser (ou cole um link, se for on-line).");
      if (link && !/^https?:\/\//i.test(link)) throw new Error("O link precisa começar com https://");
      if (fim && fim < inicio) throw new Error("O fim precisa ser depois do começo.");
      if (grupoId && !membroGrupo(grupoId)) throw new Error("Entre no grupo para criar encontros nele.");
      const e = { id: uuid(), autor: eu, grupo_id: grupoId || null, titulo: titulo.trim().slice(0, 80), descricao: descricao.slice(0, 1000), inicio: new Date(inicio).toISOString(), fim: fim ? new Date(fim).toISOString() : null, local: local.trim(), cidade: cidade.trim(), link: link.trim(), capa_path: capa ? await guardar(eu, capa) : null, cancelado: false, criado_em: agora() };
      e.cidade_id = cidadeId ? Number(cidadeId) : null; S.encontros.push(e); S.encontro_presencas.push({ encontro_id: e.id, usuario_id: eu, resposta: "vou", criado_em: agora() }); salvar(); return e.id;
    },
    async editarEncontro(id, mud) { const e = S.encontros.find((x) => x.id === id); exigir(); if (!e || !(e.autor === uid() || ehMod() || (e.grupo_id && adminGrupo(e.grupo_id)))) throw new Error("Só quem criou edita o encontro."); Object.assign(e, mud); salvar(); },
    async apagarEncontro(id) { const e = S.encontros.find((x) => x.id === id); exigir(); if (!e || !(e.autor === uid() || ehMod() || (e.grupo_id && adminGrupo(e.grupo_id)))) throw new Error("Só quem criou apaga o encontro."); S.encontros = S.encontros.filter((x) => x.id !== id); salvar(); },
    async responderEncontro(id, resposta) {
      const eu = exigir(); const e = S.encontros.find((x) => x.id === id); if (!verEncontro(e)) throw new Error("Você não tem permissão para fazer isso."); naoSuspenso();
      const x = S.encontro_presencas.find((y) => y.encontro_id === id && y.usuario_id === eu);
      if (!resposta) S.encontro_presencas = S.encontro_presencas.filter((y) => y !== x);
      else if (x) x.resposta = resposta; else { S.encontro_presencas.push({ encontro_id: id, usuario_id: eu, resposta, criado_em: agora() }); notificar(e.autor, eu, "encontro", { encontro_id: id }); }
      salvar();
    },
    async comentariosEncontro(id) { const eu = exigir(); if (!verEncontro(S.encontros.find((x) => x.id === id))) return []; return S.encontro_comentarios.filter((c) => c.encontro_id === id && (c.autor === eu || !bloqueio(eu, c.autor))).sort((a, b) => (a.criado_em < b.criado_em ? -1 : 1)).map((c) => ({ ...c, autor: perfil(c.autor) })); },
    async comentarEncontro(id, texto) { const eu = exigir(); naoSuspenso(); const e = S.encontros.find((x) => x.id === id); if (!verEncontro(e)) throw new Error("Você não tem permissão para fazer isso."); if (!texto.trim()) return; S.encontro_comentarios.push({ id: uuid(), encontro_id: id, autor: eu, texto: texto.trim().slice(0, 1000), criado_em: agora() }); notificar(e.autor, eu, "encontro_comentario", { encontro_id: id }); salvar(); },
    async apagarComentarioEncontro(id) { const eu = exigir(); S.encontro_comentarios = S.encontro_comentarios.filter((c) => !(c.id === id && (c.autor === eu || S.encontros.find((e) => e.id === c.encontro_id)?.autor === eu))); salvar(); },
    async lembrarEncontros() {
      const eu = uid(); if (!eu) return 0; let n = 0; const ag = Date.now();
      for (const x of S.encontro_presencas.filter((y) => y.usuario_id === eu && !y.lembrado_em)) { const e = S.encontros.find((z) => z.id === x.encontro_id); const t = e && new Date(e.inicio).getTime(); if (e && !e.cancelado && t > ag && t - ag < 864e5) { x.lembrado_em = agora(); S.notificacoes.push({ id: uuid(), usuario_id: eu, ator: e.autor, tipo: "lembrete", encontro_id: e.id, post_id: null, grupo_id: null, lida: false, criado_em: agora() }); n++; } }
      if (n) salvar(); return n;
    },

    // ---------- conta suspensa: pedido de revisão ----------
    async minhaRevisao() { const eu = exigir(); return S.revisoes.filter((r) => r.usuario_id === eu).sort((a, b) => (a.criado_em < b.criado_em ? 1 : -1))[0] || null; },
    async pedirRevisao(texto) {
      const eu = exigir(); if (!suspenso(eu)) throw new Error("Sua conta não está suspensa."); texto = (texto || "").trim();
      if (texto.length < 10) throw new Error("Explique em 10 a 1000 letras."); if (S.revisoes.some((r) => r.usuario_id === eu && r.status === "aberta")) throw new Error("Você já tem um pedido de revisão aberto. Aguarde a resposta.");
      S.revisoes.push({ id: uuid(), usuario_id: eu, texto: texto.slice(0, 1000), status: "aberta", resposta: "", criado_em: agora() }); salvar();
    },
    async revisoes(aba = "abertas") { exigir(); if (!ehMod()) return []; return S.revisoes.filter((r) => (aba === "abertas" ? r.status === "aberta" : r.status !== "aberta")).sort((a, b) => (a.criado_em < b.criado_em ? 1 : -1)).map((r) => ({ ...r, usuario: perfil(r.usuario_id) })); },
    async decidirRevisao(id, aceitar, resposta = "") {
      exigir(); if (!ehMod()) throw new Error("Só a moderação pode fazer isso."); const r = S.revisoes.find((x) => x.id === id && x.status === "aberta"); if (!r) throw new Error("Pedido não encontrado.");
      Object.assign(r, { status: aceitar ? "aceita" : "negada", resposta: resposta.slice(0, 500), resolvida_por: uid(), resolvida_em: agora() }); if (aceitar) S.perfis.find((p) => p.id === r.usuario_id).suspenso = false; salvar();
    },
    // ---------- push (na demonstração só guarda a inscrição) ----------
    async inscreverPush({ tipo, endpoint }) { const eu = exigir(); S.push_inscricoes = S.push_inscricoes.filter((x) => x.endpoint !== endpoint); S.push_inscricoes.push({ id: uuid(), usuario_id: eu, tipo, endpoint, criado_em: agora() }); salvar(false); },
    async desinscreverPush(endpoint) { S.push_inscricoes = S.push_inscricoes.filter((x) => x.endpoint !== endpoint); salvar(false); },
    async googleDisponivel() { return false; },
    async entrarComGoogle() { throw new Error("O login com Google funciona só no app conectado ao servidor."); },
    async excluirConta() {
      const eu = exigir(); await espera();
      const fora = (k, f) => { S[k] = S[k].filter((x) => !f(x)); };
      const meusPosts = new Set(S.posts.filter((p) => p.autor === eu).map((p) => p.id));
      fora("posts", (p) => p.autor === eu); fora("curtidas", (x) => x.usuario_id === eu || meusPosts.has(x.post_id)); fora("comentarios", (x) => x.autor === eu || meusPosts.has(x.post_id));
      fora("seguidores", (x) => x.seguidor === eu || x.seguido === eu); fora("grupo_membros", (x) => x.usuario_id === eu); fora("conversa_membros", (x) => x.usuario_id === eu); fora("mensagens", (x) => x.autor === eu);
      fora("notificacoes", (x) => x.usuario_id === eu || x.ator === eu); fora("claroes", (x) => x.autor === eu); fora("encontros", (x) => x.autor === eu); fora("salvos", (x) => x.usuario_id === eu); fora("reposts", (x) => x.usuario_id === eu);
      fora("grupos", (g) => g.dono === eu); fora("conexoes", (x) => x.de === eu || x.para === eu); fora("melhores_amigos", (x) => x.dono === eu || x.amigo === eu); fora("comentario_curtidas", (x) => x.usuario_id === eu); fora("clarao_reacoes", (x) => x.usuario_id === eu); fora("perfis", (p) => p.id === eu); fora("usuarios", (u) => u.id === eu); delete S.privados[eu];
      salvar(); await api.sair();
    },
  };
  // fotos de perfil e capas enviadas ficam no IndexedDB: recria os links antes de mostrar o app
  const preparar = () => Promise.all([...S.perfis.map((p) => p.avatar_url), ...S.perfis.map((p) => p.capa_url), ...S.grupos.map((g) => g.capa_url)].filter((v) => typeof v === "string" && v.startsWith("idb:")).map((v) => urlDe(v.slice(4))));
  Object.assign(api, metodosV06Demo({ get S() { return S; }, salvar, exigir, uid, perfil, perfilRaw, verPost, verClarao, verPerfil, bloqueio, conectados, notificar, cfg, agora, uuid, espera, guardar, urlDe, api, silenciei, sigoA }));
  api.pronto = preparar().catch(() => {});
  addEventListener("storage", (e) => { if (e.key === CHAVE) preparar().then(avisar); });
  return api;
}
