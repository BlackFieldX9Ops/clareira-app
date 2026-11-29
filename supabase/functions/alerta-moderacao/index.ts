// Edge Function "alerta-moderacao": chamada por Database Webhooks em INSERT de public.denuncias e public.revisoes.
// Manda um e-mail (Resend) para a equipe de moderação com o resumo e o link para a fila.
// Segredos: WEBHOOK_SECRET, RESEND_API_KEY, ALERTA_DE (ex.: "Clareira <moderacao@seudominio.com.br>"),
//           MODERACAO_EMAILS (opcional, separados por vírgula; se faltar, usa o e-mail de quem tem perfis.moderador = true),
//           APP_URL (ex.: https://blackfieldx9ops.github.io/clareira-app/).
import { admin, json, webhookValido, type Webhook } from "../_shared/comum.ts";
import { destinatarios, montarEmail } from "./email.ts";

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
