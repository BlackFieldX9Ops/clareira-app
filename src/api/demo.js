// Adaptador de DEMONSTRAÇÃO: funciona sem servidor, guardando tudo só neste aparelho (localStorage + IndexedDB).
// Mesmas funções do adaptador Supabase, para testar o app inteiro antes de conectar o banco de verdade.
import { extensao } from "../midia.js";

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
const SEMENTES = ["d0000000-0000-4000-8000-000000000003", "d0000000-0000-4000-8000-000000000002", "d0000000-0000-4000-8000-000000000005", "d0000000-0000-4000-8000-000000000004"];
const RESPOSTAS = ["Que legal! 😄", "Combinado!", "Hahaha, adorei", "Vamos sim!", "Me conta mais 👀", "Boa ideia!"];

export function criarApiDemo() {
  let S = null;
  const carregar = () => { try { S = JSON.parse(localStorage.getItem(CHAVE)); } catch { S = null; } if (!S) { S = semente(); salvar(false); } return S; };
  const ouvintes = new Set();
  const avisar = () => ouvintes.forEach((f) => { try { f(); } catch (e) { console.error(e); } });
  function salvar(av = true) { localStorage.setItem(CHAVE, JSON.stringify(S)); if (av) avisar(); }
  addEventListener("storage", (e) => { if (e.key === CHAVE) { carregar(); avisar(); } });
  carregar();

  const sessaoId = () => sessionStorage.getItem("clareira-demo-sessao") || localStorage.getItem("clareira-demo-sessao");
  const uid = () => { const id = sessaoId(); return id && S.perfis.some((p) => p.id === id) ? id : null; };
  // arquivos enviados ficam como "idb:<caminho>" e viram link do aparelho na hora de mostrar
  const res = (v) => (typeof v === "string" && v.startsWith("idb:") ? urls.get(v.slice(4)) || null : v);
  const perfil = (id) => { const p = S.perfis.find((x) => x.id === id); return p ? { ...p, avatar_url: res(p.avatar_url) } : { id, nome: "Alguém", usuario: "" }; };
  const grupoDe = (g) => (g ? { ...g, capa_url: res(g.capa_url) } : g);
  const exigir = () => { const u = uid(); if (!u) throw new Error("Entre na sua conta para continuar."); return u; };
  const membroGrupo = (g, u = uid()) => S.grupo_membros.some((m) => m.grupo_id === g && m.usuario_id === u);
  const grupoVisivel = (g) => { const x = S.grupos.find((y) => y.id === g); return x && (!x.privado || membroGrupo(g)); };
  const membroConv = (c, u = uid()) => S.conversa_membros.some((m) => m.conversa_id === c && m.usuario_id === u);
  const notificar = (usuario_id, ator, tipo, extra = {}) => { if (usuario_id !== ator) S.notificacoes.push({ id: uuid(), usuario_id, ator, tipo, post_id: null, grupo_id: null, lida: false, criado_em: agora(), ...extra }); };
  const espera = (ms = 120) => new Promise((r) => setTimeout(r, ms));
  async function guardar(pasta, blob) { const path = `${pasta}/${uuid()}.${extensao(blob)}`; await guardarBlob(path, blob); return path; }
  async function postDe(p) {
    const eu = uid(), g = p.grupo_id ? S.grupos.find((x) => x.id === p.grupo_id) : null;
    return { id: p.id, autor: perfil(p.autor), grupo: g ? { id: g.id, nome: g.nome } : null, legenda: p.legenda, midia_tipo: p.midia_tipo, midia_url: await urlDe(p.midia_path), criado_em: p.criado_em,
      curtidas: S.curtidas.filter((c) => c.post_id === p.id).length, comentarios: S.comentarios.filter((c) => c.post_id === p.id).length, curti: S.curtidas.some((c) => c.post_id === p.id && c.usuario_id === eu) };
  }
  async function msgDe(m) { return { ...m, autor: perfil(m.autor), midia_url: await urlDe(m.midia_path) }; }
  function abrirDiretaSync(a, b) {
    const k = [a, b].sort().join(":"); let c = S.conversas.find((x) => x.chave_direta === k);
    if (!c) { c = { id: uuid(), tipo: "direta", grupo_id: null, chave_direta: k, criado_em: agora(), ultima_em: agora() }; S.conversas.push(c); S.conversa_membros.push({ conversa_id: c.id, usuario_id: a, lida_em: agora() }, { conversa_id: c.id, usuario_id: b, lida_em: agora() }); }
    return c.id;
  }
  function inserirMensagem(conversa_id, autor, dados) {
    const m = { id: uuid(), conversa_id, autor, texto: dados.texto || "", midia_tipo: dados.midia_tipo || null, midia_path: dados.midia_path || null, criado_em: agora() };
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
    async cadastrar({ email, senha, nome, usuario }) {
      await espera(); email = email.trim().toLowerCase();
      if (!/^\S+@\S+\.\S+$/.test(email)) throw new Error("Digite um e-mail válido.");
      if ((senha || "").length < 6) throw new Error("A senha precisa ter pelo menos 6 caracteres.");
      if (S.usuarios.some((u) => u.email === email)) throw new Error("Esse e-mail já tem conta. Tente entrar.");
      let base = (usuario || email.split("@")[0]).toLowerCase().replace(/[^a-z0-9_.]/g, "").slice(0, 24); if (base.length < 3) base += "usr";
      let u = base, n = 0; while (S.perfis.some((p) => p.usuario === u)) u = base + ++n;
      const id = uuid();
      S.usuarios.push({ id, email, senha }); S.perfis.push({ id, usuario: u, nome: (nome || u).slice(0, 60), bio: "", avatar_url: null, criado_em: agora() });
      // para a demonstração não começar vazia: segue duas pessoas fictícias e recebe um oi
      for (const s of SEMENTES.slice(0, 2)) S.seguidores.push({ seguidor: id, seguido: s, criado_em: agora() });
      const c = abrirDiretaSync(id, SEMENTES[0]); inserirMensagem(c, SEMENTES[0], { texto: `Oi, ${(nome || u).split(" ")[0]}! Bem-vinda(o) à Clareira 💙` });
      notificar(id, SEMENTES[0], "seguiu"); S.seguidores.push({ seguidor: SEMENTES[0], seguido: id, criado_em: agora() });
      sessionStorage.setItem("clareira-demo-sessao", id); localStorage.setItem("clareira-demo-sessao", id); salvar();
      return { precisaConfirmar: false };
    },
    async entrar({ email, senha }) {
      await espera(); const u = S.usuarios.find((x) => x.email === email.trim().toLowerCase() && x.senha === senha);
      if (!u) throw new Error("E-mail ou senha incorretos.");
      sessionStorage.setItem("clareira-demo-sessao", u.id); localStorage.setItem("clareira-demo-sessao", u.id); return api.sessao();
    },
    async recuperarSenha() { await espera(); },
    async trocarSenha(senha) { const u = S.usuarios.find((x) => x.id === exigir()); u.senha = senha; salvar(); },
    async sair() { sessionStorage.removeItem("clareira-demo-sessao"); localStorage.removeItem("clareira-demo-sessao"); },
    eu: () => (uid() ? perfil(uid()) : null),
    async apagarTudoDemo() { localStorage.removeItem(CHAVE); localStorage.removeItem("clareira-demo-sessao"); sessionStorage.clear(); indexedDB.deleteDatabase("clareira-demo"); },

    async perfil(chave) {
      const eu = exigir(); const p0 = S.perfis.find((x) => x.id === chave || x.usuario === chave); if (!p0) return null; const p = perfil(p0.id);
      return { ...p, seguidores: S.seguidores.filter((s) => s.seguido === p.id).length, seguindo: S.seguidores.filter((s) => s.seguidor === p.id).length,
        posts: S.posts.filter((x) => x.autor === p.id && !x.grupo_id).length, sigo: S.seguidores.some((s) => s.seguidor === eu && s.seguido === p.id), meSegue: S.seguidores.some((s) => s.seguidor === p.id && s.seguido === eu) };
    },
    async atualizarPerfil({ nome, usuario, bio, avatar }) {
      const eu = exigir(); await espera();
      if (!/^[a-z0-9_.]{3,30}$/.test(usuario)) throw new Error("Usuário: use 3 a 30 letras minúsculas, números, ponto ou _.");
      if (S.perfis.some((p) => p.usuario === usuario && p.id !== eu)) throw new Error("Esse nome de usuário já está em uso.");
      const p = S.perfis.find((x) => x.id === eu); Object.assign(p, { nome: nome.slice(0, 60), usuario, bio: (bio || "").slice(0, 160) });
      if (avatar) { const path = await guardar(eu, avatar); await urlDe(path); p.avatar_url = "idb:" + path; }
      salvar(); return perfil(eu);
    },
    async buscarPessoas(q) { const eu = exigir(); q = q.trim().toLowerCase(); if (!q) return []; return S.perfis.filter((p) => p.id !== eu && (p.nome.toLowerCase().includes(q) || p.usuario.includes(q))).slice(0, 30).map((p) => perfil(p.id)); },
    async sugestoes() { const eu = exigir(); return S.perfis.filter((p) => p.id !== eu && !S.seguidores.some((s) => s.seguidor === eu && s.seguido === p.id)).slice(0, 12).map((p) => perfil(p.id)); },
    async seguir(id) { const eu = exigir(); if (!S.seguidores.some((s) => s.seguidor === eu && s.seguido === id)) { S.seguidores.push({ seguidor: eu, seguido: id, criado_em: agora() }); notificar(id, eu, "seguiu"); salvar(); } },
    async deixarDeSeguir(id) { const eu = exigir(); S.seguidores = S.seguidores.filter((s) => !(s.seguidor === eu && s.seguido === id)); salvar(); },
    async conexoes(id, tipo) { exigir(); const l = tipo === "seguidores" ? S.seguidores.filter((s) => s.seguido === id).map((s) => s.seguidor) : S.seguidores.filter((s) => s.seguidor === id).map((s) => s.seguido); return l.map(perfil); },

    async feed({ antes = null, autor = null, grupo = null } = {}) {
      const eu = exigir(); await espera(60);
      const sigo = new Set(S.seguidores.filter((s) => s.seguidor === eu).map((s) => s.seguido)); const meus = new Set(S.grupo_membros.filter((m) => m.usuario_id === eu).map((m) => m.grupo_id));
      const l = S.posts.filter((p) => (!antes || p.criado_em < antes) && (!p.grupo_id || grupoVisivel(p.grupo_id)) && (grupo ? p.grupo_id === grupo : autor ? p.autor === autor && !p.grupo_id : (!p.grupo_id && (p.autor === eu || sigo.has(p.autor))) || meus.has(p.grupo_id)))
        .sort((a, b) => (a.criado_em < b.criado_em ? 1 : -1)).slice(0, 15);
      return Promise.all(l.map(postDe));
    },
    async post(id) { exigir(); const p = S.posts.find((x) => x.id === id); return p && (!p.grupo_id || grupoVisivel(p.grupo_id)) ? postDe(p) : null; },
    async criarPost({ legenda, blob, tipo, grupoId }) {
      const eu = exigir(); if (grupoId && !membroGrupo(grupoId)) throw new Error("Entre no grupo para postar nele.");
      if (!blob && !legenda?.trim()) throw new Error("Escreva algo ou escolha uma foto, vídeo ou áudio.");
      const midia_path = blob ? await guardar(eu, blob) : null; await espera(200);
      const p = { id: uuid(), autor: eu, grupo_id: grupoId || null, legenda: legenda || "", midia_tipo: blob ? tipo : null, midia_path, criado_em: agora() }; S.posts.push(p); salvar(); return p.id;
    },
    async apagarPost(id) { const eu = exigir(); S.posts = S.posts.filter((p) => !(p.id === id && p.autor === eu)); salvar(); },
    async curtir(id, on) {
      const eu = exigir(); const tem = S.curtidas.some((c) => c.post_id === id && c.usuario_id === eu);
      if (on && !tem) { S.curtidas.push({ post_id: id, usuario_id: eu, criado_em: agora() }); const p = S.posts.find((x) => x.id === id); if (p) notificar(p.autor, eu, "curtida", { post_id: id }); }
      if (!on) S.curtidas = S.curtidas.filter((c) => !(c.post_id === id && c.usuario_id === eu)); salvar();
    },
    async comentarios(postId) { exigir(); return S.comentarios.filter((c) => c.post_id === postId).sort((a, b) => (a.criado_em > b.criado_em ? 1 : -1)).map((c) => ({ ...c, autor: perfil(c.autor) })); },
    async comentar(postId, texto) { const eu = exigir(); S.comentarios.push({ id: uuid(), post_id: postId, autor: eu, texto, criado_em: agora() }); const p = S.posts.find((x) => x.id === postId); if (p) notificar(p.autor, eu, "comentario", { post_id: postId }); salvar(); },
    async apagarComentario(id) { const eu = exigir(); S.comentarios = S.comentarios.filter((c) => !(c.id === id && c.autor === eu)); salvar(); },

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
    async membrosGrupo(id) { exigir(); return S.grupo_membros.filter((m) => m.grupo_id === id).map((m) => ({ ...perfil(m.usuario_id), papel: m.papel })); },

    async conversas() {
      const eu = exigir();
      return S.conversa_membros.filter((m) => m.usuario_id === eu).map((cm) => {
        const c = S.conversas.find((x) => x.id === cm.conversa_id); if (!c) return null;
        const ms = S.mensagens.filter((m) => m.conversa_id === c.id); const u = ms[ms.length - 1];
        if (c.tipo === "direta" && !u) return null;
        const g = c.grupo_id ? S.grupos.find((x) => x.id === c.grupo_id) : null; const outro = c.tipo === "direta" ? perfil(S.conversa_membros.find((m) => m.conversa_id === c.id && m.usuario_id !== eu)?.usuario_id) : null;
        return { id: c.id, tipo: c.tipo, titulo: g ? g.nome : outro.nome, foto: g ? { nome: g.nome, avatar_url: res(g.capa_url) } : outro, grupo_id: c.grupo_id, outro_id: outro?.id,
          ultima: u ? { texto: u.texto, midia_tipo: u.midia_tipo, minha: u.autor === eu } : null, ultima_em: u?.criado_em || c.ultima_em, nao_lidas: ms.filter((m) => m.autor !== eu && m.criado_em > cm.lida_em).length };
      }).filter(Boolean).sort((a, b) => (a.ultima_em < b.ultima_em ? 1 : -1));
    },
    async abrirDireta(outroId) { const eu = exigir(); if (outroId === eu) throw new Error("pessoa inválida"); const id = abrirDiretaSync(eu, outroId); salvar(false); return id; },
    async conversaDoGrupo(grupoId) { exigir(); return S.conversas.find((c) => c.grupo_id === grupoId)?.id || null; },
    async conversa(id) {
      const eu = exigir(); const c = S.conversas.find((x) => x.id === id); if (!c || !membroConv(id)) return null;
      const membros = S.conversa_membros.filter((m) => m.conversa_id === id).map((m) => perfil(m.usuario_id));
      if (c.tipo === "grupo") { const g = S.grupos.find((x) => x.id === c.grupo_id); return { id, tipo: "grupo", titulo: g?.nome, foto: { nome: g?.nome, avatar_url: res(g?.capa_url) }, grupo_id: c.grupo_id, membros }; }
      const outro = membros.find((p) => p.id !== eu); return { id, tipo: "direta", titulo: outro?.nome, foto: outro, outro, membros };
    },
    async mensagens(convId) { exigir(); if (!membroConv(convId)) return []; return Promise.all(S.mensagens.filter((m) => m.conversa_id === convId).slice(-60).map(msgDe)); },
    async enviarMensagem(convId, { texto = "", blob = null, tipo = null }) {
      const eu = exigir(); if (!membroConv(convId)) throw new Error("Você não participa dessa conversa.");
      const midia_path = blob ? await guardar(convId, blob) : null; carregar();
      const m = inserirMensagem(convId, eu, { texto, midia_tipo: blob ? tipo : null, midia_path }); salvar(); respostaSimulada(convId); return msgDe(m);
    },
    async marcarLida(convId) { const eu = uid(); const cm = S.conversa_membros.find((x) => x.conversa_id === convId && x.usuario_id === eu); if (cm) { cm.lida_em = agora(); salvar(); } },
    assinarMensagens(convId, cb) {
      let visto = new Set(S.mensagens.filter((m) => m.conversa_id === convId).map((m) => m.id));
      const f = async () => { for (const m of S.mensagens.filter((x) => x.conversa_id === convId && !visto.has(x.id))) { visto.add(m.id); cb(await msgDe(m)); } };
      ouvintes.add(f); return () => ouvintes.delete(f);
    },
    assinarGeral(cb) { const f = () => cb("mudou"); ouvintes.add(f); return () => ouvintes.delete(f); },

    async notificacoes() {
      const eu = exigir();
      return Promise.all(S.notificacoes.filter((n) => n.usuario_id === eu).sort((a, b) => (a.criado_em < b.criado_em ? 1 : -1)).slice(0, 60).map(async (n) => {
        const p = n.post_id ? S.posts.find((x) => x.id === n.post_id) : null; const g = n.grupo_id ? S.grupos.find((x) => x.id === n.grupo_id) : null;
        return { ...n, ator: perfil(n.ator), post: p ? { legenda: p.legenda, midia_tipo: p.midia_tipo, midia_url: await urlDe(p.midia_path) } : null, grupo: g ? { nome: g.nome } : null };
      }));
    },
    async marcarNotificacoesLidas() { const eu = uid(); let m = false; S.notificacoes.forEach((n) => { if (n.usuario_id === eu && !n.lida) { n.lida = true; m = true; } }); if (m) salvar(false); },
    async contadores() {
      const eu = uid(); if (!eu) return { notificacoes: 0, mensagens: 0 };
      return { notificacoes: S.notificacoes.filter((n) => n.usuario_id === eu && !n.lida).length, mensagens: (await api.conversas()).reduce((s, c) => s + c.nao_lidas, 0) };
    },
  };
  // fotos de perfil e capas enviadas ficam no IndexedDB: recria os links antes de mostrar o app
  const preparar = () => Promise.all([...S.perfis.map((p) => p.avatar_url), ...S.grupos.map((g) => g.capa_url)].filter((v) => typeof v === "string" && v.startsWith("idb:")).map((v) => urlDe(v.slice(4))));
  api.pronto = preparar().catch(() => {});
  addEventListener("storage", (e) => { if (e.key === CHAVE) preparar().then(avisar); });
  return api;
}
