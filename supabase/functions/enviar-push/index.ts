// Edge Function "enviar-push": chamada por Database Webhooks em INSERT de public.notificacoes e public.mensagens.
// Manda a notificação para todos os aparelhos da pessoa (Web Push no navegador/PWA e FCM no app Android),
// respeitando Ajustes › Notificações (perfis_privados.config.notif.*) e bloqueios.
// Segredos: WEBHOOK_SECRET, VAPID_PUBLIC, VAPID_PRIVATE, VAPID_SUBJECT (mailto:...), FCM_SERVICE_ACCOUNT (opcional).
import webpush from "npm:web-push@3.6.7";
import { admin, json, webhookValido, type Webhook } from "../_shared/comum.ts";
import { GRUPO, textoMensagem, textoNotificacao, type Aviso } from "./textos.ts";
import { enviarFcm } from "./fcm.ts";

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
