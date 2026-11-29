// ARQUIVO GERADO por ferramentas/juntar-funcoes.mjs — cole inteiro no editor da função "alerta-moderacao" no painel do Supabase.
// Fonte: supabase/functions/alerta-moderacao/ (não edite aqui).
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

// ---- alerta-moderacao/email.ts ----
// Montagem do e-mail e lista de destinatários do alerta de moderação.

const MOTIVOS: Record<string, string> = { spam: "Spam", assedio: "Assédio ou bullying", odio: "Discurso de ódio", nudez: "Nudez ou conteúdo sexual", violencia: "Violência", falso: "Informação falsa / golpe", outro: "Outro motivo" };
const esc = (s: string) => s.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]!));

async function destinatarios(sb: ReturnType<typeof admin>) {
  const fixos = (Deno.env.get("MODERACAO_EMAILS") ?? "").split(",").map((s) => s.trim()).filter(Boolean);
  if (fixos.length) return fixos;
  const { data: mods } = await sb.from("perfis").select("id").eq("moderador", true).limit(20);
  const emails = await Promise.all((mods ?? []).map(async (m) => (await sb.auth.admin.getUserById(m.id)).data.user?.email));
  return emails.filter(Boolean) as string[];
}

function montarEmail(tabela: string, r: Record<string, any>, quem: string, app: string) {
  if (tabela === "denuncias") {
    const assunto = `Nova denúncia: ${MOTIVOS[r.motivo] ?? r.motivo} (${r.alvo_tipo})`;
    const html = `<p><b>${esc(quem)}</b> denunciou um(a) <b>${esc(r.alvo_tipo)}</b>.</p>
      <p>Motivo: <b>${esc(MOTIVOS[r.motivo] ?? r.motivo)}</b>${r.detalhe ? `<br>Detalhe: ${esc(corta(r.detalhe, 300))}` : ""}</p>
      ${r.trecho ? `<blockquote style="border-left:3px solid #1E6BFF;margin:0;padding:4px 10px;color:#444">${esc(corta(r.trecho, 400))}</blockquote>` : ""}
      <p><a href="${app}#/moderacao" style="background:#1E6BFF;color:#fff;padding:10px 16px;border-radius:10px;text-decoration:none">Abrir a fila de moderação</a></p>`;
    return { assunto, html };
  }
  const assunto = `Pedido de revisão de suspensão: ${quem}`;
  const html = `<p><b>${esc(quem)}</b> pediu para revisar a suspensão da conta:</p>
    <blockquote style="border-left:3px solid #1E6BFF;margin:0;padding:4px 10px;color:#444">${esc(corta(r.texto ?? "", 1000))}</blockquote>
    <p><a href="${app}#/revisoes" style="background:#1E6BFF;color:#fff;padding:10px 16px;border-radius:10px;text-decoration:none">Abrir pedidos de revisão</a></p>`;
  return { assunto, html };
}

// ---- alerta-moderacao/index.ts ----
// Edge Function "alerta-moderacao": chamada por Database Webhooks em INSERT de public.denuncias e public.revisoes.
// Manda um e-mail (Resend) para a equipe de moderação com o resumo e o link para a fila.
// Segredos: WEBHOOK_SECRET, RESEND_API_KEY, ALERTA_DE (ex.: "Clareira <moderacao@seudominio.com.br>"),
//           MODERACAO_EMAILS (opcional, separados por vírgula; se faltar, usa o e-mail de quem tem perfis.moderador = true),
//           APP_URL (ex.: https://blackfieldx9ops.github.io/clareira-app/).


Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ erro: "use POST" }, 405);
  if (!webhookValido(req)) return json({ erro: "não autorizado" }, 401);
  const w = (await req.json()) as Webhook;
  if (w.type !== "INSERT" || !w.record || !["denuncias", "revisoes"].includes(w.table)) return json({ ignorado: true });
  const chave = Deno.env.get("RESEND_API_KEY"); if (!chave) return json({ erro: "falta RESEND_API_KEY" }, 500);
  const sb = admin(); const r = w.record;
  const { data: p } = await sb.from("perfis").select("nome, usuario").eq("id", w.table === "denuncias" ? r.denunciante : r.usuario_id).maybeSingle();
  const para = await destinatarios(sb); if (!para.length) return json({ erro: "nenhum e-mail de moderação" }, 500);
  const { assunto, html } = montarEmail(w.table, r, p ? `${p.nome} (@${p.usuario})` : "Alguém", Deno.env.get("APP_URL") ?? "https://blackfieldx9ops.github.io/clareira-app/");
  const res = await fetch(Deno.env.get("RESEND_URL") ?? "https://api.resend.com/emails", {
    method: "POST", headers: { authorization: `Bearer ${chave}`, "content-type": "application/json" },
    body: JSON.stringify({ from: Deno.env.get("ALERTA_DE") ?? "Clareira <onboarding@resend.dev>", to: para, subject: assunto, html }),
  });
  if (!res.ok) { const t = await res.text(); console.error("Resend", res.status, t); return json({ erro: "Resend " + res.status }, 502); }
  return json({ enviado: para.length });
});
