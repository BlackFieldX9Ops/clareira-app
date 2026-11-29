// Utilidades das Edge Functions da Clareira (rodam no Deno do Supabase).
import { createClient } from "npm:@supabase/supabase-js@2";

export const admin = () =>
  createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });

export const json = (corpo: unknown, status = 200) =>
  new Response(JSON.stringify(corpo), { status, headers: { "content-type": "application/json" } });

// Os Database Webhooks do Supabase mandam este cabeçalho (configurado no painel). Sem ele, recusa.
export function webhookValido(req: Request): boolean {
  const segredo = Deno.env.get("WEBHOOK_SECRET");
  if (!segredo) return false;
  return req.headers.get("x-webhook-secret") === segredo;
}

export type Webhook = { type: "INSERT" | "UPDATE" | "DELETE"; table: string; schema: string; record: Record<string, any> | null; old_record: Record<string, any> | null };

export const corta = (s: string, n: number) => (s.length > n ? s.slice(0, n - 1) + "…" : s);
