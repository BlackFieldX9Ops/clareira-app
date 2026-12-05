// ARQUIVO GERADO por ferramentas/juntar-funcoes.mjs — cole inteiro no editor da função "enviar-push" no painel do Supabase.
// Fonte: supabase/functions/enviar-push/ (não edite aqui).
import webpush from "npm:web-push@3.6.7";
import { createClient } from "npm:@supabase/supabase-js@2";

// ---- _shared/comum.ts ----
// Utilidades das Edge Functions da Clareira (rodam no Deno do Supabase).

const admin = () =>
  createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });

const json = (corpo: unknown, status = 200) =>
  new Response(JSON.stringify(corpo), { status, headers: { "content-type": "application/json" } });

// Os Database Webhooks do Supabase mandam este cabeçalho (configurado no painel). Sem ele, recusa.
function webhookValido(req: Request): boolean {
  const segredo = Deno.env.get("WEBHOOK_SECRET");
  if (!segredo) return false;
  return req.headers.get("x-webhook-secret") === segredo;
}

type Webhook = { type: "INSERT" | "UPDATE" | "DELETE"; table: string; schema: string; record: Record<string, any> | null; old_record: Record<string, any> | null };

const corta = (s: string, n: number) => (s.length > n ? s.slice(0, n - 1) + "…" : s);

// ---- enviar-push/textos.ts ----
// Texto de cada notificação (igual ao que aparece na tela Notificações do app).

type Aviso = { titulo: string; corpo: string; link: string; tag: string };

// grupo de preferência (Ajustes › Notificações) de cada tipo; null = sempre manda
const GRUPO: Record<string, string | null> = {
  curtida: "curtidas", comentario: "comentarios", repost: "compartilhamentos", seguiu: "seguidores", pedido: "seguidores", aceitou: "seguidores",
  conexao_pedido: "conexoes", conexao_aceita: "conexoes", grupo: "grupos", mencao: "mencoes", resposta: "respostas",
  curtida_comentario: "curtidas_comentarios", reacao_clarao: "reacoes_claroes",
  marcou: "marcacoes", encontro: "encontros", encontro_comentario: "encontros", lembrete: "encontros",
};

function textoNotificacao(n: Record<string, any>, ator: string, extra: { encontro?: string; grupo?: string; emoji?: string } = {}): Aviso {
  const e = extra.encontro ? `“${corta(extra.encontro, 60)}”` : "seu encontro";
  const frases: Record<string, string> = {
    curtida: `${ator} curtiu seu post`, comentario: `${ator} comentou no seu post`, seguiu: `${ator} começou a seguir você`,
    grupo: `${ator} entrou no grupo ${extra.grupo ?? ""}`.trim(), pedido: `${ator} quer seguir você`, aceitou: `${ator} aceitou seu pedido para seguir`,
    encontro: `${ator} confirmou presença em ${e}`, encontro_comentario: `${ator} escreveu na conversa de ${e}`,
    lembrete: `Amanhã tem ${e}. Não esquece!`, marcou: `${ator} marcou você num post`, repost: `${ator} repostou seu post`,
    conexao_pedido: `${ator} quer se conectar com você`, conexao_aceita: `${ator} aceitou sua conexão`, mencao: `${ator} mencionou você`,
    resposta: `${ator} respondeu ao seu comentário`, curtida_comentario: `${ator} curtiu seu comentário`, reacao_clarao: `${ator} reagiu ao seu Momento${extra.emoji ? ` ${extra.emoji}` : ""}`,
  };
  const link = n.encontro_id ? `#/encontro/${n.encontro_id}` : n.post_id ? `#/post/${n.post_id}`
    : n.tipo === "pedido" ? "#/pedidos" : n.tipo === "conexao_pedido" ? "#/conexoes" : n.tipo === "reacao_clarao" ? "#/notificacoes" : n.grupo_id ? `#/grupo/${n.grupo_id}` : "#/notificacoes";
  return { titulo: "Clareira", corpo: frases[n.tipo] ?? "Você tem uma novidade na Clareira", link, tag: `n-${n.tipo}-${n.post_id ?? n.encontro_id ?? n.ator}` };
}

function textoMensagem(m: Record<string, any>, ator: string, grupo: string | null): Aviso {
  const conteudo = m.midia_tipo === "audio" ? "🎤 Mensagem de voz" : m.midia_tipo === "foto" ? "📷 Foto" : m.midia_tipo === "video" ? "🎬 Vídeo" : corta(m.texto ?? "", 140);
  return { titulo: grupo ? `${ator} · ${grupo}` : ator, corpo: conteudo, link: `#/chat/${m.conversa_id}`, tag: `c-${m.conversa_id}` };
}

// ---- enviar-push/fcm.ts ----
// Envio pelo Firebase Cloud Messaging (API HTTP v1) com a conta de serviço do Firebase.
// Segredo FCM_SERVICE_ACCOUNT = conteúdo inteiro do JSON baixado em Firebase › Configurações › Contas de serviço.
let cache: { token: string; ate: number } | null = null;

const b64url = (b: ArrayBuffer | Uint8Array | string) => {
  const bytes = typeof b === "string" ? new TextEncoder().encode(b) : new Uint8Array(b as ArrayBuffer);
  let s = ""; for (const x of bytes) s += String.fromCharCode(x);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};

async function jwtAssinado(conta: { client_email: string; private_key: string }, agora = Math.floor(Date.now() / 1000)) {
  const cab = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const corpo = b64url(JSON.stringify({ iss: conta.client_email, scope: "https://www.googleapis.com/auth/firebase.messaging", aud: "https://oauth2.googleapis.com/token", iat: agora, exp: agora + 3600 }));
  const pem = conta.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const chave = await crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const ass = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", chave, new TextEncoder().encode(`${cab}.${corpo}`));
  return `${cab}.${corpo}.${b64url(ass)}`;
}

async function tokenAcesso(conta: any) {
  if (cache && cache.ate > Date.now() + 60_000) return cache.token;
  const r = await fetch("https://oauth2.googleapis.com/token", { method: "POST", headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: await jwtAssinado(conta) }) });
  const j = await r.json(); if (!r.ok) throw new Error("FCM: falha ao autenticar: " + JSON.stringify(j));
  cache = { token: j.access_token, ate: Date.now() + j.expires_in * 1000 }; return cache.token;
}

// devolve "ok" | "invalido" (token velho: apagar) | "erro"
async function enviarFcm(conta: any, token: string, a: { titulo: string; corpo: string; link: string; tag: string }) {
  const r = await fetch(`https://fcm.googleapis.com/v1/projects/${conta.project_id}/messages:send`, {
    method: "POST", headers: { authorization: `Bearer ${await tokenAcesso(conta)}`, "content-type": "application/json" },
    body: JSON.stringify({ message: { token, notification: { title: a.titulo, body: a.corpo }, data: { link: a.link },
      android: { priority: "high", notification: { tag: a.tag, color: "#1E6BFF" } } } }),
  });
  if (r.ok) return "ok";
  const t = await r.text();
  return r.status === 404 || /UNREGISTERED|INVALID_ARGUMENT/.test(t) ? "invalido" : (console.error("FCM", r.status, t), "erro");
}

// ---- enviar-push/index.ts ----
// Edge Function "enviar-push": chamada por Database Webhooks em INSERT de public.notificacoes e public.mensagens.
// Manda a notificação para todos os aparelhos da pessoa (Web Push no navegador/PWA e FCM no app Android),
// respeitando Ajustes › Notificações (perfis_privados.config.notif.*) e bloqueios.
// Segredos: WEBHOOK_SECRET, VAPID_PUBLIC, VAPID_PRIVATE, VAPID_SUBJECT (mailto:...), FCM_SERVICE_ACCOUNT (opcional).




const VAPID_PUB = Deno.env.get("VAPID_PUBLIC"), VAPID_PRIV = Deno.env.get("VAPID_PRIVATE");
if (VAPID_PUB && VAPID_PRIV) webpush.setVapidDetails(Deno.env.get("VAPID_SUBJECT") || "mailto:contato@clareira.app", VAPID_PUB, VAPID_PRIV);
const FCM = (() => { try { const s = Deno.env.get("FCM_SERVICE_ACCOUNT"); return s ? JSON.parse(s) : null; } catch { return null; } })();

const sb = admin();

async function querAviso(usuario: string, grupo: string | null) {
  if (!grupo) return true;
  const { data } = await sb.from("perfis_privados").select("config").eq("id", usuario).maybeSingle();
  return data?.config?.notif?.[grupo] !== false;
}

async function bloqueados(a: string, b: string) {
  const { count } = await sb.from("bloqueios").select("*", { count: "exact", head: true })
    .or(`and(bloqueador.eq.${a},bloqueado.eq.${b}),and(bloqueador.eq.${b},bloqueado.eq.${a})`);
  return (count ?? 0) > 0;
}

async function mandar(usuarios: string[], aviso: Aviso) {
  if (!usuarios.length) return { enviados: 0 };
  const { data: subs } = await sb.from("push_inscricoes").select("id, tipo, endpoint, p256dh, auth").in("usuario_id", usuarios);
  let enviados = 0; const velhos: string[] = [];
  await Promise.all((subs ?? []).map(async (s) => {
    try {
      if (s.tipo === "web") {
        if (!VAPID_PRIV) return;
        await webpush.sendNotification({ endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } }, JSON.stringify(aviso), { TTL: 86400, urgency: "high" });
        enviados++;
      } else if (FCM) {
        const r = await enviarFcm(FCM, s.endpoint, aviso);
        if (r === "ok") enviados++; else if (r === "invalido") velhos.push(s.id);
      }
    } catch (e: any) {
      if (e?.statusCode === 404 || e?.statusCode === 410) velhos.push(s.id); else console.error("push", s.tipo, e?.statusCode ?? e);
    }
  }));
  if (velhos.length) await sb.from("push_inscricoes").delete().in("id", velhos);
  return { enviados, removidos: velhos.length };
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ erro: "use POST" }, 405);
  if (!webhookValido(req)) return json({ erro: "não autorizado" }, 401);
  const w = (await req.json()) as Webhook;
  if (w.type !== "INSERT" || !w.record) return json({ ignorado: true });
  const r = w.record;

  if (w.table === "notificacoes") {
    if (!(await querAviso(r.usuario_id, GRUPO[r.tipo] ?? null))) return json({ ignorado: "preferência" });
    const [{ data: ator }, enc, gr, rea] = await Promise.all([
      sb.from("perfis").select("nome").eq("id", r.ator).maybeSingle(),
      r.encontro_id ? sb.from("encontros").select("titulo").eq("id", r.encontro_id).maybeSingle() : Promise.resolve({ data: null }),
      r.grupo_id ? sb.from("grupos").select("nome").eq("id", r.grupo_id).maybeSingle() : Promise.resolve({ data: null }),
      r.tipo === "reacao_clarao" && r.clarao_id ? sb.from("clarao_reacoes").select("emoji").eq("clarao_id", r.clarao_id).eq("usuario_id", r.ator).maybeSingle() : Promise.resolve({ data: null }),
    ]);
    return json(await mandar([r.usuario_id], textoNotificacao(r, ator?.nome ?? "Alguém", { encontro: (enc as any).data?.titulo, grupo: (gr as any).data?.nome, emoji: (rea as any).data?.emoji })));
  }

  if (w.table === "mensagens") {
    const [{ data: ator }, { data: conv }, { data: membros }] = await Promise.all([
      sb.from("perfis").select("nome").eq("id", r.autor).maybeSingle(),
      sb.from("conversas").select("tipo, grupo_id, grupos(nome)").eq("id", r.conversa_id).maybeSingle(),
      sb.from("conversa_membros").select("usuario_id").eq("conversa_id", r.conversa_id).neq("usuario_id", r.autor),
    ]);
    const alvo: string[] = [];
    for (const m of membros ?? []) {
      if (!(await querAviso(m.usuario_id, "mensagens"))) continue;
      if (await bloqueados(m.usuario_id, r.autor)) continue;
      alvo.push(m.usuario_id);
    }
    const grupo = conv?.tipo === "grupo" ? ((conv as any).grupos?.nome ?? "Grupo") : null;
    return json(await mandar(alvo, textoMensagem(r, ator?.nome ?? "Alguém", grupo)));
  }
  return json({ ignorado: w.table });
});
