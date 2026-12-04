// Adaptador real: Supabase (Auth + Postgres com RLS + Storage + Realtime).
import { createClient } from "@supabase/supabase-js";
import { validarEnquete } from "./regras.js";
import { extensao } from "../midia.js";
import { metodosV06Supabase } from "./supabase-v06.js";

const ehUuid = (s) => /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(s);
const traduzErro = (e) => {
  const m = String(e?.message || e || "");
  if (/Invalid login credentials/i.test(m)) return "E-mail ou senha incorretos.";
  if (/already registered|already been registered/i.test(m)) return "Esse e-mail já tem conta. Tente entrar.";
  if (/Email address .* is invalid|Unable to validate email|invalid format/i.test(m)) return "Esse e-mail não é válido. Confira e tente de novo.";
  if (/not authorized|Error sending (confirmation|recovery)/i.test(m)) return "Não conseguimos enviar o e-mail de confirmação agora. Tente de novo mais tarde.";
  if (/Email not confirmed/i.test(m)) return "Confirme seu e-mail pelo link que enviamos antes de entrar.";
  if (/Password should be at least/i.test(m)) return "A senha precisa ter pelo menos 6 caracteres.";
  if (/rate limit/i.test(m)) return "Muitas tentativas. Espere um pouco e tente de novo.";
  if (/perfis_usuario_key|duplicate key.*usuario/i.test(m)) return "Esse nome de usuário já está em uso.";
  if (/usuario_check/i.test(m)) return "Usuário: use 3 a 30 letras minúsculas, números, ponto ou _.";
  if (/denuncias_denunciante_alvo/i.test(m)) return "Você já denunciou isso. Obrigado!";
  if (/só recebe mensagens de quem ela segue/i.test(m)) return "Essa pessoa só recebe mensagens de quem ela segue.";
  if (/só recebe mensagens das conexões/i.test(m)) return "Essa pessoa só recebe mensagens das conexões dela.";
  if (/não está recebendo mensagens/i.test(m)) return "Essa pessoa não está recebendo mensagens novas.";
  if (/18 anos/i.test(m)) return "Você precisa ter 18 anos ou mais para usar a Clareira.";
  if (/Muitas tentativas/i.test(m)) return "Muitas tentativas. Espere 15 minutos e tente de novo.";
  if (/Até 3 publicações fixadas|fixad/i.test(m)) return "Você pode fixar até 3 publicações.";
  if (/perfis_privados_nascimento_check|nascimento/i.test(m)) return "Você precisa ter 18 anos ou mais para usar a Clareira.";
  if (/perfis_prof_ck/i.test(m)) return "Confira o perfil profissional: cargo e empresa até 80 letras, até 20 competências.";
  if (/perfis_extra_check/i.test(m)) return "Confira: localização até 60 letras, site até 200 e WhatsApp só com números (DDD + número).";
  if (/posts_extras_check/i.test(m)) return "No máximo 10 fotos por post.";
  if (/encontros_check|encontros_titulo_check/i.test(m)) return "Confira o encontro: título de 3 a 80 letras, um lugar ou link, e o fim depois do começo.";
  if (/revisoes_uma_aberta/i.test(m)) return "Você já tem um pedido de revisão aberto. Aguarde a resposta.";
  if (/revisoes_texto_check/i.test(m)) return "Explique em 10 a 1000 letras.";
  if (/row-level security|permission denied/i.test(m)) return "Você não tem permissão para fazer isso.";
  if (/Failed to fetch|NetworkError/i.test(m)) return "Sem conexão com o servidor. Verifique sua internet.";
  return m || "Algo deu errado. Tente de novo.";
};
const ok = ({ data, error }) => { if (error) throw new Error(traduzErro(error)); return data; };

// No app instalado (Capacitor) o endereço é https://localhost; os links de e-mail precisam voltar para o site público.
const SITE = "https://blackfieldx9ops.github.io/clareira-app/";
const voltarPara = () => (globalThis.Capacitor?.isNativePlatform?.() ? SITE : location.origin + location.pathname);
export function criarApiSupabase(url, chave) {
  const sb = createClient(url, chave, { auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true } });
  let euCache = null;
  const perfisCache = new Map();
  const uid = () => euCache?.id || null;
  const pub = (bucket, path) => (path ? sb.storage.from(bucket).getPublicUrl(path).data.publicUrl : null);
  async function assinadas(paths) {
    const lista = [...new Set(paths.filter(Boolean))]; if (!lista.length) return {};
    const { data } = await sb.storage.from("mensagens").createSignedUrls(lista, 3600);
    const m = {}; (data || []).forEach((d) => { if (d.signedUrl) m[d.path] = d.signedUrl; }); return m;
  }
  async function subir(bucket, pasta, blob) {
    const path = `${pasta}/${crypto.randomUUID()}.${extensao(blob)}`;
    ok(await sb.storage.from(bucket).upload(path, blob, { contentType: blob.type || "application/octet-stream", cacheControl: "31536000", upsert: false }));
    return path;
  }
  const guardaPerfil = (p) => { if (p?.id) perfisCache.set(p.id, p); return p; };
  async function perfisPorId(ids) {
    const faltam = [...new Set(ids)].filter((i) => i && !perfisCache.has(i));
    if (faltam.length) ok(await sb.from("perfis").select("*").in("id", faltam)).forEach(guardaPerfil);
    return (id) => perfisCache.get(id) || { id, nome: "Alguém", usuario: "" };
  }
  const postDe = (r) => ({ id: r.id, autor: { id: r.autor, nome: r.autor_nome, usuario: r.autor_usuario, avatar_url: r.autor_avatar, verificado: !!r.autor_verificado }, grupo: r.grupo_id ? { id: r.grupo_id, nome: r.grupo_nome } : null,
    legenda: r.legenda, midia_tipo: r.midia_tipo, midia_url: pub("posts", r.midia_path), criado_em: r.criado_em, curtidas: r.curtidas == null ? null : Number(r.curtidas), comentarios: Number(r.comentarios), curti: r.curti, oculto: !!r.oculto,
    extras: (r.extras || []).map((x) => pub("posts", x)), salvei: !!r.salvei, lampejo: !!r.lampejo, reposts: Number(r.reposts || 0), repostei: !!r.repostei, marcados: r.marcados || [],
    cidade_id: r.cidade_id || null, transcricao: r.transcricao || null, enquete: null,
    publico: r.publico || "todos", sensivel: !!r.sensivel, comentarios_off: !!r.comentarios_off, fixado: !!r.fixado_em, editado: !!r.editado_em,
    pode_compartilhar: r.pode_compartilhar !== false, curtidas_ocultas: !!r.curtidas_ocultas && r.autor !== uid() });
  // junta as enquetes (resultados e o meu voto) nos posts que têm
  async function comEnquetes(posts) {
    const ids = posts.map((p) => p.id); if (!ids.length) return posts;
    const { data, error } = await sb.rpc("enquetes_de", { p_posts: ids }); if (error) return posts; // banco sem a migração 6: segue sem enquetes
    const por = new Map((data || []).map((e) => [e.post_id, { opcoes: e.opcoes, fecha_em: e.fecha_em, votos: e.votos, total: e.total, meu: e.meu }]));
    for (const p of posts) p.enquete = por.get(p.id) || null; return posts;
  }
  const notaViva = (p) => (p?.nota && p.nota_em && Date.now() - new Date(p.nota_em) < 864e5 ? p.nota : "");

  const api = {
    modo: "supabase",
    pronto: Promise.resolve(),
    // ---------- conta ----------
    async sessao() {
      const { data } = await sb.auth.getSession(); const u = data.session?.user; if (!u) { euCache = null; return null; }
      if (!euCache || euCache.id !== u.id) euCache = guardaPerfil(ok(await sb.from("perfis").select("*").eq("id", u.id).maybeSingle()) || { id: u.id, nome: u.user_metadata?.nome || "", usuario: "" });
      return { user: { id: u.id, email: u.email } };
    },
    aoMudarSessao(cb) { return sb.auth.onAuthStateChange((ev) => { if (ev === "SIGNED_OUT") euCache = null; cb(ev); }).data.subscription.unsubscribe; },
    async cadastrar({ email, senha, nome, usuario, cidadeId = null, nascimento = null, aceitouTermos = false }) {
      const meta = { nome, usuario }; if (cidadeId) meta.cidade_id = String(cidadeId);
      if (nascimento) meta.nascimento = nascimento; if (aceitouTermos) meta.aceitou_termos = "true";
      const data = ok(await sb.auth.signUp({ email, password: senha, options: { data: meta, emailRedirectTo: voltarPara() } }));
      if (data.user && Array.isArray(data.user.identities) && data.user.identities.length === 0) throw new Error("Esse e-mail já tem conta. Tente entrar.");
      return { precisaConfirmar: !data.session };
    },
    // entra com e-mail OU nome de usuário (o banco confere a senha e devolve o e-mail; até 5 erros em 15 min)
    async entrar({ email, senha }) {
      let e = (email || "").trim();
      if (!e.includes("@")) { e = ok(await sb.rpc("email_para_login", { p_usuario: e, p_senha: senha })); if (!e) throw new Error("Usuário ou senha incorretos."); }
      ok(await sb.auth.signInWithPassword({ email: e, password: senha })); euCache = null; return api.sessao();
    },
    async recuperarSenha(email) { ok(await sb.auth.resetPasswordForEmail(email, { redirectTo: voltarPara() })); },
    async trocarSenha(senha) { ok(await sb.auth.updateUser({ password: senha })); },
    async sair() { await sb.auth.signOut(); euCache = null; perfisCache.clear(); },
    eu: () => euCache,

    // ---------- perfis ----------
    async perfil(chave) {
      const q = sb.from("perfis").select("*"); const p = ok(await (ehUuid(chave) ? q.eq("id", chave) : q.eq("usuario", chave)).maybeSingle());
      if (!p) return null; guardaPerfil(p);
      const conta = async (t, col) => (await sb.from(t).select("*", { count: "exact", head: true }).eq(col, p.id)).count || 0;
      const [seguidores, seguindo, posts, sigo, meSegue] = await Promise.all([
        conta("seguidores", "seguido"), conta("seguidores", "seguidor"),
        sb.from("posts").select("*", { count: "exact", head: true }).eq("autor", p.id).is("grupo_id", null).then((r) => r.count || 0),
        sb.from("seguidores").select("seguido").eq("seguidor", uid()).eq("seguido", p.id).maybeSingle().then((r) => !!r.data),
        sb.from("seguidores").select("seguido").eq("seguidor", p.id).eq("seguido", uid()).maybeSingle().then((r) => !!r.data)]);
      const [bloqueei, silenciei] = p.id === uid() ? [false, false] : await Promise.all([
        sb.from("bloqueios").select("bloqueado").eq("bloqueador", uid()).eq("bloqueado", p.id).maybeSingle().then((r) => !!r.data),
        sb.from("silenciados").select("silenciado").eq("quem", uid()).eq("silenciado", p.id).maybeSingle().then((r) => !!r.data)]);
      const eu = p.id === uid();
      const [pedidoEnviado, pedidos] = await Promise.all([
        eu || !p.privado || sigo ? false : sb.from("pedidos_seguir").select("alvo").eq("solicitante", uid()).eq("alvo", p.id).maybeSingle().then((r) => !!r.data),
        eu ? sb.from("pedidos_seguir").select("*", { count: "exact", head: true }).eq("alvo", p.id).then((r) => r.count || 0) : 0]);
      return { ...p, nota: notaViva(p), seguidores, seguindo, posts, sigo, meSegue, bloqueei, silenciei, pedidoEnviado, pedidos, podeVer: eu || !p.privado || sigo };
    },
    async atualizarPerfil({ nome, usuario, bio, avatar, localizacao, site, whatsapp, privado, nascimento, genero, cidadeId }) {
      const mud = { nome, usuario, bio };
      for (const [k, v] of Object.entries({ localizacao, site, whatsapp, privado })) if (v !== undefined) mud[k] = v;
      if (cidadeId !== undefined) mud.cidade_id = cidadeId || null;
      if (nascimento !== undefined || genero !== undefined) ok(await sb.from("perfis_privados").upsert({ id: uid(), nascimento: nascimento || null, genero: genero || null, atualizado_em: new Date().toISOString() }));
      if (avatar) mud.avatar_url = pub("avatares", await subir("avatares", uid(), avatar));
      euCache = guardaPerfil(ok(await sb.from("perfis").update(mud).eq("id", uid()).select().single()));
      return euCache;
    },
    async meusDados() { return ok(await sb.from("perfis_privados").select("*").eq("id", uid()).maybeSingle()) || { nascimento: null, genero: null, config: {} }; },
    async salvarConfig(mudar) {
      const atual = (await api.meusDados()).config || {}; const config = { ...atual, ...mudar, notif: { ...(atual.notif || {}), ...(mudar.notif || {}) } };
      ok(await sb.from("perfis_privados").upsert({ id: uid(), config })); return config;
    },
    async definirNota(nota) { euCache = guardaPerfil(ok(await sb.from("perfis").update({ nota: (nota || "").trim().slice(0, 60) }).eq("id", uid()).select().single())); return euCache; },
    notaViva,
    async pedidosSeguir() { const rs = ok(await sb.from("pedidos_seguir").select("solicitante, criado_em").eq("alvo", uid()).order("criado_em", { ascending: false })); const get = await perfisPorId(rs.map((r) => r.solicitante)); return rs.map((r) => ({ ...get(r.solicitante), pedido_em: r.criado_em })); },
    async responderPedido(id, aceitar) { ok(await sb.rpc("responder_pedido", { p_solicitante: id, p_aceitar: aceitar })); },
    async cancelarPedido(id) { ok(await sb.from("pedidos_seguir").delete().eq("solicitante", uid()).eq("alvo", id)); },
    async registrarVisita(id) { if (id && id !== uid()) await sb.from("perfil_visitas").upsert({ perfil_id: id, visitante: uid() }, { onConflict: "perfil_id,visitante,dia", ignoreDuplicates: true }); },
    async painel() { const r = ok(await sb.rpc("painel"))?.[0] || {}; return { visitas: Number(r.visitas_30d || 0), visitantes: Number(r.visitantes_30d || 0), alcance: Number(r.alcance_30d || 0), curtidas: Number(r.curtidas_30d || 0) }; },
    async buscarPessoas(q) {
      q = q.trim().replace(/[%,()]/g, ""); if (!q) return [];
      return ok(await sb.from("perfis").select("*").or(`nome.ilike.%${q}%,usuario.ilike.%${q}%`).neq("id", uid()).eq("aparecer_busca", true).limit(30)).map(guardaPerfil);
    },
    async sugestoes() {
      const sigo = ok(await sb.from("seguidores").select("seguido").eq("seguidor", uid())).map((r) => r.seguido);
      let q = sb.from("perfis").select("*").neq("id", uid()).eq("aparecer_busca", true).order("criado_em", { ascending: false }).limit(12);
      if (sigo.length) q = q.not("id", "in", `(${sigo.join(",")})`);
      const lista = ok(await q).map(guardaPerfil);
      const comum = new Map();
      if (sigo.length && lista.length) ok(await sb.from("seguidores").select("seguidor, seguido").in("seguidor", sigo).in("seguido", lista.map((p) => p.id)).limit(500))
        .forEach((r) => { if (!comum.has(r.seguido)) comum.set(r.seguido, []); comum.get(r.seguido).push(r.seguidor); });
      const get = await perfisPorId([...comum.values()].flat());
      return lista.map((p) => { const c = comum.get(p.id) || []; return { ...p, motivo: c.length ? (c.length === 1 ? `${get(c[0]).nome.split(" ")[0]} segue` : `${get(c[0]).nome.split(" ")[0]} e mais ${c.length - 1} em comum`) : "Sugestões para você" }; })
        .sort((a, b) => (comum.get(b.id)?.length || 0) - (comum.get(a.id)?.length || 0));
    },
    // conta privada: vira pedido; devolve "pedido" ou "seguindo"
    async seguir(id) {
      const alvo = perfisCache.get(id) || ok(await sb.from("perfis").select("*").eq("id", id).maybeSingle());
      if (alvo?.privado) { const { error } = await sb.from("pedidos_seguir").insert({ solicitante: uid(), alvo: id }); if (error && error.code !== "23505") throw new Error(traduzErro(error)); return "pedido"; }
      ok(await sb.from("seguidores").insert({ seguidor: uid(), seguido: id })); return "seguindo";
    },
    async deixarDeSeguir(id) { ok(await sb.from("seguidores").delete().eq("seguidor", uid()).eq("seguido", id)); },
    async conexoes(id, tipo) {
      const [col, outra] = tipo === "seguidores" ? ["seguido", "seguidor"] : ["seguidor", "seguido"];
      const ids = ok(await sb.from("seguidores").select(outra).eq(col, id).order("criado_em", { ascending: false }).limit(200)).map((r) => r[outra]);
      const get = await perfisPorId(ids); return ids.map(get);
    },

    // ---------- posts ----------
    async feed({ antes = null, autor = null, grupo = null, salvos = false, repostou = null, marcado = null, escopo = null } = {}) {
      const args = { p_antes: antes, p_limite: 15, p_autor: autor, p_grupo: grupo, p_salvos: salvos, p_repostou: repostou, p_marcado: marcado };
      if (escopo) args.p_escopo = escopo; // Minha cidade · Região · Brasil
      return comEnquetes(ok(await sb.rpc("feed", args)).map(postDe));
    },
    async post(id) {
      const r = ok(await sb.from("posts").select("*, perfis!posts_autor_fkey(nome, usuario, avatar_url, verificado, ocultar_curtidas, permitir_compartilhar), grupos(nome)").eq("id", id).maybeSingle());
      if (!r) return null;
      const [c1, c2, eu, sv] = await Promise.all([
        sb.from("curtidas").select("*", { count: "exact", head: true }).eq("post_id", id), sb.from("comentarios").select("*", { count: "exact", head: true }).eq("post_id", id),
        sb.from("curtidas").select("post_id").eq("post_id", id).eq("usuario_id", uid()).maybeSingle(), sb.from("salvos").select("post_id").eq("post_id", id).eq("usuario_id", uid()).maybeSingle()]);
      return (await comEnquetes([postDe({ ...r, salvei: !!sv.data, autor_nome: r.perfis?.nome, autor_usuario: r.perfis?.usuario, autor_avatar: r.perfis?.avatar_url, autor_verificado: r.perfis?.verificado, grupo_nome: r.grupos?.nome, curtidas: r.perfis?.ocultar_curtidas && r.autor !== uid() ? null : c1.count || 0, comentarios: c2.count || 0, curti: !!eu.data,
        curtidas_ocultas: !!r.perfis?.ocultar_curtidas, pode_compartilhar: r.autor === uid() || (r.perfis?.permitir_compartilhar !== false && (r.publico || "todos") === "todos" && !r.grupo_id) })]))[0];
    },
    async criarPost({ legenda, blob, tipo, grupoId, lampejo = false, duracao = null, extras = [], marcados = [], cidadeId = null, transcricao = null, enquete = null, publico = "todos", sensivel = false, comentariosOff = false }) {
      if (enquete) validarEnquete(enquete);
      if (lampejo && (tipo !== "video" || !blob)) throw new Error("O Lampejo precisa de um vídeo.");
      if (extras.length > 9) throw new Error("No máximo 10 fotos por post.");
      const midia_path = blob ? await subir("posts", uid(), blob) : null;
      const linha = { autor: uid(), legenda: legenda || "", grupo_id: grupoId || null, midia_tipo: blob ? tipo : null, midia_path };
      if (publico === "conexoes" && !grupoId) linha.publico = "conexoes"; if (sensivel) linha.sensivel = true; if (comentariosOff) linha.comentarios_off = true; // colunas da migração 8
      if (extras.length && tipo === "foto") linha.extras = await Promise.all(extras.map((b) => subir("posts", uid(), b)));
      if (lampejo) Object.assign(linha, { lampejo: true, duracao: duracao ? Math.min(60, Math.round(duracao * 10) / 10) : null });
      if (cidadeId && !grupoId) linha.cidade_id = cidadeId;
      if (transcricao && blob && (tipo === "audio" || tipo === "video")) linha.transcricao = transcricao.slice(0, 5000);
      const novo = ok(await sb.from("posts").insert(linha).select("id").single()).id;
      if (enquete) {
        const { error } = await sb.from("enquetes").insert({ post_id: novo, opcoes: enquete.opcoes.map((o) => o.trim()), fecha_em: new Date(Date.now() + enquete.horas * 36e5).toISOString() });
        if (error) { await sb.from("posts").delete().eq("id", novo); throw new Error(traduzErro(error)); }
      }
      if (marcados.length) await sb.from("marcacoes").insert(marcados.map((u) => ({ post_id: novo, usuario_id: u })));
      return novo;
    },
    async votar(postId, opcao) {
      const { error } = await sb.from("enquete_votos").insert({ post_id: postId, usuario_id: uid(), opcao });
      if (error) throw new Error(error.code === "23505" ? "Você já votou nesta enquete." : /row-level|permission/i.test(error.message) ? "Esta enquete já encerrou." : traduzErro(error));
      return (await comEnquetes([{ id: postId }]))[0].enquete;
    },
    async definirTranscricao(tipo, id, texto) {
      const t = (texto || "").trim().slice(0, 5000) || null;
      ok(await sb.from(tipo === "mensagem" ? "mensagens" : "posts").update({ transcricao: t }).eq("id", id).select("id"));
    },
    // transcrição pelo servidor (opcional): Edge Function "transcrever" ligada a um serviço compatível com Whisper
    transcricaoServidor: import.meta.env.VITE_TRANSCRICAO === "1",
    async transcreverNoServidor(tipo, id) {
      const { data, error } = await sb.functions.invoke("transcrever", { body: { tipo, id } });
      if (error) throw new Error("O servidor não conseguiu transcrever agora."); return data?.texto || "";
    },
    async definirVerificado(id, valor) { ok(await sb.rpc("definir_verificado", { p_usuario: id, p_valor: !!valor })); perfisCache.delete(id); },
    async repostar(id, on) {
      if (on) { const { error } = await sb.from("reposts").insert({ post_id: id, usuario_id: uid() }); if (error && error.code !== "23505") throw new Error(traduzErro(error)); }
      else ok(await sb.from("reposts").delete().eq("post_id", id).eq("usuario_id", uid()));
    },
    async apagarPost(id) {
      const r = ok(await sb.from("posts").select("midia_path, autor, extras").eq("id", id).maybeSingle());
      if (!ok(await sb.from("posts").delete().eq("id", id).select("id")).length) throw new Error("Você não pode apagar este post.");
      if (r?.midia_path && r.autor === uid()) await sb.storage.from("posts").remove([r.midia_path, ...(r.extras || [])]);
    },
    // ---------- Lampejos (vídeos curtos) ----------
    async lampejos({ antes = null, autor = null } = {}) {
      const rs = ok(await sb.rpc("lampejos", { p_antes: antes, p_limite: 10, p_autor: autor }));
      const get = await perfisPorId(rs.map((r) => r.autor)).catch(() => () => ({})); // selo de verificado (a função lampejos não devolve)
      return rs.map((r) => ({ id: r.id, autor: { id: r.autor, nome: r.autor_nome, usuario: r.autor_usuario, avatar_url: r.autor_avatar, verificado: !!(r.autor_verificado ?? get(r.autor).verificado) },
        legenda: r.legenda, midia_tipo: "video", midia_url: pub("posts", r.midia_path), duracao: r.duracao ? Number(r.duracao) : null, criado_em: r.criado_em,
        curtidas: r.curtidas == null ? null : Number(r.curtidas), comentarios: Number(r.comentarios), vistas: r.vistas || 0, curti: r.curti, salvei: r.salvei, sigo: r.sigo, oculto: !!r.oculto, lampejo: true,
        sensivel: !!r.sensivel, comentarios_off: !!r.comentarios_off, curtidas_ocultas: !!r.curtidas_ocultas && r.autor !== uid(), pode_compartilhar: r.pode_compartilhar !== false }));
    },
    async verLampejo(id) { await sb.from("post_vistas").upsert({ post_id: id, usuario_id: uid() }, { onConflict: "post_id,usuario_id", ignoreDuplicates: true }); },
    async salvarPost(id, on) {
      if (on) { const { error } = await sb.from("salvos").insert({ post_id: id, usuario_id: uid() }); if (error && error.code !== "23505") throw new Error(traduzErro(error)); }
      else ok(await sb.from("salvos").delete().eq("post_id", id).eq("usuario_id", uid()));
    },
    async curtir(id, on) {
      if (on) { const { error } = await sb.from("curtidas").insert({ post_id: id, usuario_id: uid() }); if (error && error.code !== "23505") throw new Error(traduzErro(error)); }
      else ok(await sb.from("curtidas").delete().eq("post_id", id).eq("usuario_id", uid()));
    },
    async comentarios(postId) {
      const rs = ok(await sb.from("comentarios").select("*").eq("post_id", postId).order("criado_em").limit(300)).filter((r) => !r.oculto || r.autor === uid());
      const cs = rs.length ? ((await sb.from("comentario_curtidas").select("comentario_id, usuario_id").in("comentario_id", rs.map((r) => r.id))).data || []) : [];
      const get = await perfisPorId(rs.map((r) => r.autor));
      return rs.map((r) => ({ ...r, autor: get(r.autor), curtidas: cs.filter((c) => c.comentario_id === r.id).length, curti: cs.some((c) => c.comentario_id === r.id && c.usuario_id === uid()) }));
    },
    async comentar(postId, texto, respostaA = null) { const linha = { post_id: postId, autor: uid(), texto }; if (respostaA) linha.resposta_a = respostaA; ok(await sb.from("comentarios").insert(linha)); },
    async apagarComentario(id) { if (!ok(await sb.from("comentarios").delete().eq("id", id).select("id")).length) throw new Error("Você não pode apagar este comentário."); },

    // ---------- grupos ----------
    async meusGrupos() {
      const rs = ok(await sb.from("grupo_membros").select("papel, grupos(*)").eq("usuario_id", uid()).order("entrou_em", { ascending: false }));
      return rs.filter((r) => r.grupos).map((r) => ({ ...r.grupos, papel: r.papel, sou_membro: true }));
    },
    async explorarGrupos(q = "") {
      const meus = new Set(ok(await sb.from("grupo_membros").select("grupo_id").eq("usuario_id", uid())).map((r) => r.grupo_id));
      let qq = sb.from("grupos").select("*").eq("privado", false).order("criado_em", { ascending: false }).limit(30);
      q = q.trim().replace(/[%,()]/g, ""); if (q) qq = qq.ilike("nome", `%${q}%`);
      return ok(await qq).filter((g) => !meus.has(g.id));
    },
    async grupo(id) {
      const g = ok(await sb.from("grupos").select("*").eq("id", id).maybeSingle()); if (!g) return null;
      const [n, eu] = await Promise.all([sb.from("grupo_membros").select("*", { count: "exact", head: true }).eq("grupo_id", id),
        sb.from("grupo_membros").select("papel").eq("grupo_id", id).eq("usuario_id", uid()).maybeSingle()]);
      return { ...g, membros: n.count || 0, sou_membro: !!eu.data, papel: eu.data?.papel || null };
    },
    async criarGrupo({ nome, descricao, privado, capa }) {
      const capa_url = capa ? pub("posts", await subir("posts", uid(), capa)) : null;
      return ok(await sb.from("grupos").insert({ nome, descricao, privado, capa_url, dono: uid() }).select("id").single()).id;
    },
    async entrarGrupo(id) { ok(await sb.from("grupo_membros").insert({ grupo_id: id, usuario_id: uid(), papel: "membro" })); },
    async sairGrupo(id) { ok(await sb.from("grupo_membros").delete().eq("grupo_id", id).eq("usuario_id", uid())); },
    async membrosGrupo(id) {
      const rs = ok(await sb.from("grupo_membros").select("usuario_id, papel").eq("grupo_id", id).order("entrou_em").limit(300));
      const get = await perfisPorId(rs.map((r) => r.usuario_id)); return rs.map((r) => ({ ...get(r.usuario_id), papel: r.papel }));
    },

    // ---------- mensagens ----------
    async conversas() {
      return ok(await sb.rpc("minhas_conversas")).map((c) => ({ id: c.id, tipo: c.tipo,
        titulo: c.tipo === "grupo" ? c.grupo_nome : c.outro_nome, foto: c.tipo === "grupo" ? { nome: c.grupo_nome, avatar_url: c.grupo_capa } : { id: c.outro_id, nome: c.outro_nome, avatar_url: c.outro_avatar },
        grupo_id: c.grupo_id, outro_id: c.outro_id, ultima: c.ultima_texto != null || c.ultima_midia ? { texto: c.ultima_texto, midia_tipo: c.ultima_midia, minha: c.ultima_autor === uid() } : null,
        ultima_em: c.ultima_em, nao_lidas: Number(c.nao_lidas) }));
    },
    async abrirDireta(outroId) { return ok(await sb.rpc("abrir_conversa_direta", { outro: outroId })); },
    async conversaDoGrupo(grupoId) { return ok(await sb.from("conversas").select("id").eq("grupo_id", grupoId).maybeSingle())?.id || null; },
    async conversa(id) {
      const c = ok(await sb.from("conversas").select("*, grupos(nome, capa_url)").eq("id", id).maybeSingle()); if (!c) return null;
      const ids = ok(await sb.from("conversa_membros").select("usuario_id").eq("conversa_id", id)).map((r) => r.usuario_id);
      const get = await perfisPorId(ids); const membros = ids.map(get); const outro = membros.find((p) => p.id !== uid());
      return c.tipo === "grupo" ? { id, tipo: "grupo", titulo: c.grupos?.nome, foto: { nome: c.grupos?.nome, avatar_url: c.grupos?.capa_url }, grupo_id: c.grupo_id, membros }
        : { id, tipo: "direta", titulo: outro?.nome || "Conversa", foto: outro, outro, membros };
    },
    async _enriquecer(rs) {
      const get = await perfisPorId(rs.map((r) => r.autor)); const urls = await assinadas(rs.map((r) => r.midia_path));
      return rs.map((r) => ({ ...r, autor: get(r.autor), midia_url: r.midia_path ? urls[r.midia_path] || null : null }));
    },
    async mensagens(convId, { antes } = {}) {
      let q = sb.from("mensagens").select("*").eq("conversa_id", convId).order("criado_em", { ascending: false }).limit(60);
      if (antes) q = q.lt("criado_em", antes);
      return api._enriquecer(ok(await q).reverse());
    },
    async enviarMensagem(convId, { texto = "", blob = null, tipo = null, transcricao = null }) {
      const midia_path = blob ? await subir("mensagens", convId, blob) : null;
      const linha = { conversa_id: convId, autor: uid(), texto, midia_tipo: blob ? tipo : null, midia_path };
      if (transcricao && blob && tipo === "audio") linha.transcricao = transcricao.slice(0, 5000);
      const r = ok(await sb.from("mensagens").insert(linha).select().single());
      return (await api._enriquecer([r]))[0];
    },
    async marcarLida(convId) { await sb.from("conversa_membros").update({ lida_em: new Date().toISOString() }).eq("conversa_id", convId).eq("usuario_id", uid()); },
    // tempo real com plano B: se o Realtime não conectar, consulta a cada 3 s
    assinarMensagens(convId, cb) {
      let ultima = new Date().toISOString(), poll = null, vivo = true;
      const entregar = async (rs) => { for (const m of await api._enriquecer(rs)) { if (m.criado_em > ultima) ultima = m.criado_em; cb(m); } };
      const iniciarPoll = () => { if (poll || !vivo) return; poll = setInterval(async () => {
        const rs = (await sb.from("mensagens").select("*").eq("conversa_id", convId).gt("criado_em", ultima).order("criado_em")).data || []; if (rs.length) entregar(rs); }, 3000); };
      const ch = sb.channel("conv-" + convId + "-" + Math.random().toString(36).slice(2, 8)).on("postgres_changes", { event: "INSERT", schema: "public", table: "mensagens", filter: `conversa_id=eq.${convId}` }, (p) => entregar([p.new]))
        .subscribe((st) => { if (st === "CHANNEL_ERROR" || st === "TIMED_OUT" || st === "CLOSED") iniciarPoll(); });
      const t = setTimeout(() => { if (ch.state !== "joined") iniciarPoll(); }, 5000);
      return () => { vivo = false; clearTimeout(t); clearInterval(poll); sb.removeChannel(ch); };
    },
    assinarGeral(cb) {
      let poll = null;
      const ch = sb.channel("geral-" + uid() + "-" + Math.random().toString(36).slice(2, 8))
        .on("postgres_changes", { event: "INSERT", schema: "public", table: "notificacoes", filter: `usuario_id=eq.${uid()}` }, () => cb("notificacao"))
        .on("postgres_changes", { event: "INSERT", schema: "public", table: "mensagens" }, (p) => { if (p.new.autor !== uid()) cb("mensagem", p.new); })
        .subscribe((st) => { if (st !== "SUBSCRIBED" && !poll) poll = setInterval(() => cb("poll"), 15000); });
      const t = setTimeout(() => { if (ch.state !== "joined" && !poll) poll = setInterval(() => cb("poll"), 15000); }, 5000);
      return () => { clearTimeout(t); clearInterval(poll); sb.removeChannel(ch); };
    },

    // ---------- notificações ----------
    async notificacoes() {
      const rs = ok(await sb.from("notificacoes").select("*, posts(legenda, midia_tipo, midia_path), grupos(nome), encontros(titulo)").order("criado_em", { ascending: false }).limit(60));
      const get = await perfisPorId(rs.map((r) => r.ator));
      return rs.map((r) => ({ ...r, ator: get(r.ator), post: r.posts ? { legenda: r.posts.legenda, midia_tipo: r.posts.midia_tipo, midia_url: pub("posts", r.posts.midia_path) } : null, grupo: r.grupos, encontro: r.encontros }));
    },
    // ---------- segurança: denunciar, bloquear, silenciar ----------
    async denunciar({ tipo, id, motivo, detalhe = "" }) {
      const { error } = await sb.from("denuncias").insert({ alvo_tipo: tipo, alvo_id: id, motivo, detalhe });
      if (error) throw new Error(error.code === "23505" ? "Você já denunciou isso. Obrigado!" : traduzErro(error));
    },
    async bloquear(id) { const { error } = await sb.from("bloqueios").insert({ bloqueador: uid(), bloqueado: id }); if (error && error.code !== "23505") throw new Error(traduzErro(error)); },
    async desbloquear(id) { ok(await sb.from("bloqueios").delete().eq("bloqueador", uid()).eq("bloqueado", id)); },
    async bloqueados() { const ids = ok(await sb.from("bloqueios").select("bloqueado").eq("bloqueador", uid()).order("criado_em", { ascending: false })).map((r) => r.bloqueado); const get = await perfisPorId(ids); return ids.map(get); },
    async silenciar(id) { const { error } = await sb.from("silenciados").insert({ quem: uid(), silenciado: id }); if (error && error.code !== "23505") throw new Error(traduzErro(error)); },
    async dessilenciar(id) { ok(await sb.from("silenciados").delete().eq("quem", uid()).eq("silenciado", id)); },
    async silenciados() { const ids = ok(await sb.from("silenciados").select("silenciado").eq("quem", uid()).order("criado_em", { ascending: false })).map((r) => r.silenciado); const get = await perfisPorId(ids); return ids.map(get); },

    // ---------- moderação (só quem tem perfis.moderador = true) ----------
    async filaModeracao(aba = "abertas") {
      let q = sb.from("denuncias").select("*").order("criado_em", { ascending: false }).limit(100);
      q = aba === "abertas" ? q.eq("status", "aberta") : q.neq("status", "aberta");
      const rs = ok(await q); const get = await perfisPorId(rs.flatMap((r) => [r.denunciante, r.alvo_autor]));
      const msgs = await assinadas(rs.filter((r) => r.alvo_tipo === "mensagem").map((r) => r.midia_path));
      return rs.map((r) => ({ ...r, denunciante: get(r.denunciante), alvo_autor: r.alvo_autor ? get(r.alvo_autor) : null,
        midia_url: !r.midia_path ? null : r.alvo_tipo === "mensagem" ? msgs[r.midia_path] || null : r.alvo_tipo === "perfil" ? r.midia_path : pub("posts", r.midia_path) }));
    },
    async moderar(id, acao) { ok(await sb.rpc("moderar", { p_denuncia: id, p_acao: acao })); },

    // ---------- admin de grupo ----------
    async editarGrupo(id, { nome, descricao, privado, capa }) {
      const mud = { nome, descricao, privado }; if (capa) mud.capa_url = pub("posts", await subir("posts", uid(), capa));
      if (!ok(await sb.from("grupos").update(mud).eq("id", id).select("id")).length) throw new Error("Só admins editam o grupo.");
    },
    async removerMembro(g, u) { if (!ok(await sb.from("grupo_membros").delete().eq("grupo_id", g).eq("usuario_id", u).select("usuario_id")).length) throw new Error("Não foi possível remover essa pessoa."); },
    async definirPapel(g, u, papel) { if (!ok(await sb.from("grupo_membros").update({ papel }).eq("grupo_id", g).eq("usuario_id", u).select("usuario_id")).length) throw new Error("Não foi possível mudar o papel."); },
    async adicionarMembro(g, u) { const { error } = await sb.from("grupo_membros").insert({ grupo_id: g, usuario_id: u, papel: "membro" }); if (error && error.code !== "23505") throw new Error(traduzErro(error)); },

    // ---------- Clarões (24 h) ----------
    async claroes() {
      const sil = new Set(ok(await sb.from("silenciados").select("silenciado").eq("quem", uid())).map((r) => r.silenciado)); // silenciados somem da barra de Clarões
      const rs = ok(await sb.from("claroes").select("*").gt("expira_em", new Date().toISOString()).order("criado_em").limit(300)).filter((r) => !sil.has(r.autor));
      const vistos = new Set(rs.length ? ok(await sb.from("clarao_vistas").select("clarao_id").eq("usuario_id", uid()).in("clarao_id", rs.map((r) => r.id))).map((r) => r.clarao_id) : []);
      const get = await perfisPorId(rs.map((r) => r.autor)); const por = new Map();
      for (const r of rs) { if (!por.has(r.autor)) por.set(r.autor, { autor: get(r.autor), itens: [] }); por.get(r.autor).itens.push({ id: r.id, midia_tipo: r.midia_tipo, midia_url: pub("posts", r.midia_path), legenda: r.legenda, musica: r.musica || null, criado_em: r.criado_em, expira_em: r.expira_em, visto: r.autor === uid() || vistos.has(r.id), publico: r.publico || "todos" }); }
      return [...por.values()].map((g) => ({ ...g, novos: g.itens.some((i) => !i.visto) })).sort((a, b) => (a.autor.id === uid() ? -1 : b.autor.id === uid() ? 1 : b.novos - a.novos || (a.itens.at(-1).criado_em < b.itens.at(-1).criado_em ? 1 : -1)));
    },
    async criarClarao({ blob, tipo, legenda = "", musica = null, musicaInicio = null, publico = "todos" }) {
      if (!blob) throw new Error("Escolha uma foto, vídeo ou áudio para o Clarão.");
      const midia_path = await subir("posts", uid(), blob);
      const linha = { midia_tipo: tipo, midia_path, legenda }; if (publico === "melhores") linha.publico = "melhores";
      if (musica) Object.assign(linha, { musica: String(musica).trim().slice(0, 60), musica_inicio: musicaInicio == null ? null : Math.max(0, Math.round(musicaInicio * 100) / 100) }); // coluna da migração 7
      return ok(await sb.from("claroes").insert(linha).select("id").single()).id;
    },
    async verClarao(id) { await sb.from("clarao_vistas").upsert({ clarao_id: id, usuario_id: uid() }, { onConflict: "clarao_id,usuario_id", ignoreDuplicates: true }); },
    async vistasClarao(id) { const rs = ok(await sb.from("clarao_vistas").select("usuario_id, visto_em").eq("clarao_id", id).order("visto_em", { ascending: false })); const get = await perfisPorId(rs.map((r) => r.usuario_id)); return rs.map((r) => ({ ...get(r.usuario_id), visto_em: r.visto_em })); },
    async apagarClarao(id) { const r = ok(await sb.from("claroes").select("midia_path, autor").eq("id", id).maybeSingle()); ok(await sb.from("claroes").delete().eq("id", id)); if (r?.autor === uid()) await sb.storage.from("posts").remove([r.midia_path]); },

    async marcarNotificacoesLidas() { await sb.from("notificacoes").update({ lida: true }).eq("usuario_id", uid()).eq("lida", false); },
    async contadores() {
      const [n, cs] = await Promise.all([sb.from("notificacoes").select("*", { count: "exact", head: true }).eq("usuario_id", uid()).eq("lida", false), sb.rpc("minhas_conversas")]);
      return { notificacoes: n.count || 0, mensagens: (cs.data || []).reduce((s, c) => s + Number(c.nao_lidas || 0), 0) };
    },

    // ---------- destaques ----------
    async destaques(autor) {
      const ds = ok(await sb.from("destaques").select("*, destaque_itens(id, midia_tipo, midia_path, legenda, musica, criado_em)").eq("autor", autor).order("criado_em"));
      return ds.map((d) => ({ id: d.id, titulo: d.titulo, autor, itens: (d.destaque_itens || []).sort((a, b) => (a.criado_em < b.criado_em ? -1 : 1)).map((i) => ({ ...i, midia_url: pub("posts", i.midia_path) })) })).filter((d) => d.itens.length);
    },
    async destacarClarao(clarao, destaque = null, titulo = null) { return ok(await sb.rpc("destacar_clarao", { p_clarao: clarao, p_destaque: destaque, p_titulo: titulo })); },
    async apagarDestaque(id) { ok(await sb.from("destaques").delete().eq("id", id)); },
    async renomearDestaque(id, titulo) { ok(await sb.from("destaques").update({ titulo }).eq("id", id)); },

    // ---------- Encontros ----------
    async encontros({ filtro = "proximos", grupo = null, cidade = null, escopo = null } = {}) {
      const args = { p_filtro: filtro, p_grupo: grupo, p_cidade: cidade, p_limite: 40 }; if (escopo && escopo !== "brasil") args.p_escopo = escopo;
      return ok(await sb.rpc("encontros_lista", args)).map(encontroDe);
    },
    async encontro(id) {
      const e = ok(await sb.from("encontros").select("*, grupos(nome)").eq("id", id).maybeSingle()); if (!e) return null;
      const ps = ok(await sb.from("encontro_presencas").select("usuario_id, resposta").eq("encontro_id", id));
      const get = await perfisPorId([e.autor, ...ps.map((x) => x.usuario_id)]);
      return { ...encontroDe({ ...e, grupo_nome: e.grupos?.nome, vou: ps.filter((x) => x.resposta === "vou").length, talvez: ps.filter((x) => x.resposta === "talvez").length, minha: ps.find((x) => x.usuario_id === uid())?.resposta || null }),
        autor: get(e.autor), pessoas: ps.map((x) => ({ ...get(x.usuario_id), resposta: x.resposta })), podeEditar: e.autor === uid() };
    },
    async criarEncontro({ titulo, descricao = "", inicio, fim = null, local = "", cidade = "", link = "", grupoId = null, capa = null, cidadeId = null }) {
      const linha = { autor: uid(), titulo, descricao, inicio, fim: fim || null, local, cidade, link, grupo_id: grupoId || null };
      if (cidadeId) linha.cidade_id = cidadeId;
      if (capa) linha.capa_path = await subir("posts", uid(), capa);
      const id = ok(await sb.from("encontros").insert(linha).select("id").single()).id;
      await sb.from("encontro_presencas").insert({ encontro_id: id, usuario_id: uid(), resposta: "vou" });
      return id;
    },
    async editarEncontro(id, mud) { if (!ok(await sb.from("encontros").update(mud).eq("id", id).select("id")).length) throw new Error("Só quem criou edita o encontro."); },
    async apagarEncontro(id) { if (!ok(await sb.from("encontros").delete().eq("id", id).select("id")).length) throw new Error("Só quem criou apaga o encontro."); },
    async responderEncontro(id, resposta) {
      if (!resposta) ok(await sb.from("encontro_presencas").delete().eq("encontro_id", id).eq("usuario_id", uid()));
      else { // só "resposta" pode ser alterada (grant por coluna), então: tenta mudar; se não existe, cria
        const mud = ok(await sb.from("encontro_presencas").update({ resposta }).eq("encontro_id", id).eq("usuario_id", uid()).select("encontro_id"));
        if (!mud.length) ok(await sb.from("encontro_presencas").insert({ encontro_id: id, usuario_id: uid(), resposta }));
      }
    },
    async comentariosEncontro(id) { const rs = ok(await sb.from("encontro_comentarios").select("*").eq("encontro_id", id).order("criado_em").limit(300)); const get = await perfisPorId(rs.map((r) => r.autor)); return rs.map((r) => ({ ...r, autor: get(r.autor) })); },
    async comentarEncontro(id, texto) { ok(await sb.from("encontro_comentarios").insert({ encontro_id: id, autor: uid(), texto })); },
    async apagarComentarioEncontro(id) { ok(await sb.from("encontro_comentarios").delete().eq("id", id)); },
    async lembrarEncontros() { try { return ok(await sb.rpc("lembrar_meus_encontros")); } catch { return 0; } },

    // ---------- conta suspensa: pedido de revisão ----------
    async minhaRevisao() { return ok(await sb.from("revisoes").select("*").eq("usuario_id", uid()).order("criado_em", { ascending: false }).limit(1).maybeSingle()); },
    async pedirRevisao(texto) { ok(await sb.from("revisoes").insert({ texto })); },
    async revisoes(aba = "abertas") {
      let q = sb.from("revisoes").select("*").order("criado_em", { ascending: false }).limit(100); q = aba === "abertas" ? q.eq("status", "aberta") : q.neq("status", "aberta");
      const rs = ok(await q); const get = await perfisPorId(rs.map((r) => r.usuario_id)); return rs.map((r) => ({ ...r, usuario: get(r.usuario_id) }));
    },
    async decidirRevisao(id, aceitar, resposta = "") { ok(await sb.rpc("decidir_revisao", { p_revisao: id, p_aceitar: aceitar, p_resposta: resposta })); },

    // ---------- push ----------
    async inscreverPush({ tipo, endpoint, p256dh = null, auth = null }) {
      await sb.from("push_inscricoes").delete().eq("endpoint", endpoint);
      ok(await sb.from("push_inscricoes").insert({ usuario_id: uid(), tipo, endpoint, p256dh, auth }));
    },
    async desinscreverPush(endpoint) { await sb.from("push_inscricoes").delete().eq("endpoint", endpoint); },

    // ---------- entrar com Google ----------
    async googleDisponivel() {
      try { const r = await fetch(`${url}/auth/v1/settings`, { headers: { apikey: chave } }); return !!(await r.json())?.external?.google; } catch { return false; }
    },
    async entrarComGoogle() {
      const nativo = globalThis.Capacitor?.isNativePlatform?.();
      const { data, error } = await sb.auth.signInWithOAuth({ provider: "google", options: { redirectTo: nativo ? "br.clareira.app://entrar" : voltarPara(), skipBrowserRedirect: !!nativo } });
      if (error) throw new Error(traduzErro(error));
      if (nativo && data?.url) { const { Browser } = await import("@capacitor/browser").catch(() => ({})); if (Browser) await Browser.open({ url: data.url }); else location.href = data.url; }
    },
    async concluirLoginNativo(link) {
      // br.clareira.app://entrar#access_token=...&refresh_token=...  (ou ?code=... no fluxo PKCE)
      const u = new URL(link.replace("#", "?")); const code = u.searchParams.get("code");
      if (code) ok(await sb.auth.exchangeCodeForSession(code));
      else if (u.searchParams.get("access_token")) ok(await sb.auth.setSession({ access_token: u.searchParams.get("access_token"), refresh_token: u.searchParams.get("refresh_token") }));
      euCache = null; return api.sessao();
    },

    // ---------- excluir conta ----------
    async excluirConta() {
      // apaga os arquivos do Storage que são da pessoa e depois a conta (o banco apaga tudo em cascata)
      for (const b of ["posts", "avatares"]) {
        const { data } = await sb.storage.from(b).list(uid(), { limit: 1000 });
        if (data?.length) await sb.storage.from(b).remove(data.map((f) => `${uid()}/${f.name}`));
      }
      ok(await sb.rpc("excluir_minha_conta")); await sb.auth.signOut(); euCache = null; perfisCache.clear();
    },
  };
  function encontroDe(r) {
    return { id: r.id, titulo: r.titulo, descricao: r.descricao, capa_url: pub("posts", r.capa_path), inicio: r.inicio, fim: r.fim, local: r.local, cidade: r.cidade, link: r.link, cancelado: !!r.cancelado,
      grupo: r.grupo_id ? { id: r.grupo_id, nome: r.grupo_nome } : null, vou: Number(r.vou || 0), talvez: Number(r.talvez || 0), minha: r.minha || null,
      autor: { id: r.autor, nome: r.autor_nome, usuario: r.autor_usuario, avatar_url: r.autor_avatar, verificado: !!r.autor_verificado }, cidade_id: r.cidade_id || null };
  }
  Object.assign(api, metodosV06Supabase({ sb, ok, uid, pub, subir, perfisPorId, guardaPerfil, traduzErro, perfisCache, api, definirEu: (p) => (euCache = guardaPerfil(p)) }));
  return api;
}
