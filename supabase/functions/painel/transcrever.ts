// ARQUIVO GERADO por ferramentas/juntar-funcoes.mjs — cole inteiro no editor da função "transcrever" no painel do Supabase.
// Fonte: supabase/functions/transcrever/ (não edite aqui).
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

// ---- transcrever/whisper.ts ----
// Chamada a um serviço de transcrição compatível com a API do Whisper (POST multipart /v1/audio/transcriptions).
// Serve para: faster-whisper-server / speaches (gratuito, roda no seu servidor), whisper.cpp server, ou a OpenAI (paga).
type ConfigTranscricao = { url: string; chave?: string; modelo: string; idioma: string };

function configDoAmbiente(env: (k: string) => string | undefined): ConfigTranscricao | null {
  const url = env("TRANSCRICAO_URL"); if (!url) return null; // desligado: é o padrão
  return { url, chave: env("TRANSCRICAO_CHAVE") || undefined, modelo: env("TRANSCRICAO_MODELO") || "whisper-1", idioma: env("TRANSCRICAO_IDIOMA") || "pt" };
}

const LIMITE_BYTES = 25 * 1024 * 1024;

async function transcrever(cfg: ConfigTranscricao, audio: Blob, nome = "audio.webm", f: typeof fetch = fetch): Promise<string> {
  if (audio.size > LIMITE_BYTES) throw new Error("áudio grande demais (máx. 25 MB)");
  const form = new FormData();
  form.append("file", audio, nome); form.append("model", cfg.modelo); form.append("language", cfg.idioma); form.append("response_format", "json");
  const res = await f(cfg.url, { method: "POST", headers: cfg.chave ? { authorization: `Bearer ${cfg.chave}` } : {}, body: form });
  if (!res.ok) throw new Error(`serviço de transcrição respondeu ${res.status}`);
  const corpo = await res.json().catch(() => ({}));
  return limparTexto(String(corpo?.text ?? ""));
}

const limparTexto = (t: string) => t.replace(/\s+/g, " ").trim().slice(0, 5000);

// ---- transcrever/index.ts ----
// Edge Function "transcrever" (OPCIONAL, desligada por padrão): transforma em texto um áudio de post ou de mensagem.
// O app só mostra o botão "Transcrever" se for publicado com VITE_TRANSCRICAO=1.
// Chamada pelo app com o login da pessoa (deixe "Verify JWT" LIGADO nesta função). Só quem gravou pode pedir.
// Segredos: TRANSCRICAO_URL (ex.: https://seu-servidor/v1/audio/transcriptions), TRANSCRICAO_CHAVE (opcional),
//           TRANSCRICAO_MODELO (padrão "whisper-1"; no faster-whisper use ex. "Systran/faster-whisper-small"), TRANSCRICAO_IDIOMA (padrão "pt").
// Sem TRANSCRICAO_URL a função responde 501 e nada é enviado para fora.



const CORS = { "access-control-allow-origin": "*", "access-control-allow-headers": "authorization, x-client-info, apikey, content-type", "access-control-allow-methods": "POST, OPTIONS" };
const resp = (corpo: unknown, status = 200) => new Response(JSON.stringify(corpo), { status, headers: { ...CORS, "content-type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return resp({ erro: "use POST" }, 405);
  const cfg = configDoAmbiente((k) => Deno.env.get(k));
  if (!cfg) return resp({ erro: "transcrição pelo servidor está desligada (falta TRANSCRICAO_URL)" }, 501);
  const auth = req.headers.get("authorization") ?? "";
  const eu = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, { global: { headers: { authorization: auth } }, auth: { persistSession: false } });
  const { data: u } = await eu.auth.getUser(); if (!u?.user) return resp({ erro: "entre na sua conta" }, 401);
  const { tipo, id } = await req.json().catch(() => ({}));
  if (!["post", "mensagem"].includes(tipo) || typeof id !== "string") return resp({ erro: "pedido inválido" }, 400);
  const tabela = tipo === "post" ? "posts" : "mensagens", bucket = tipo === "post" ? "posts" : "mensagens";
  // lê com o login da pessoa: as regras de segurança (RLS) valem aqui também
  const { data: item } = await eu.from(tabela).select("id, autor, midia_tipo, midia_path, transcricao").eq("id", id).maybeSingle();
  if (!item || item.autor !== u.user.id) return resp({ erro: "só quem gravou pode transcrever" }, 403);
  if (!(item.midia_tipo === "audio" || (tipo === "post" && item.midia_tipo === "video")) || !item.midia_path) return resp({ erro: "não é um áudio" }, 400);
  if (item.transcricao) return resp({ texto: item.transcricao });
  const sb = admin();
  const { data: arq, error } = await sb.storage.from(bucket).download(item.midia_path);
  if (error || !arq) return resp({ erro: "não achei o arquivo do áudio" }, 404);
  try {
    const texto = await transcrever(cfg, arq, item.midia_path.split("/").pop());
    if (texto) await sb.from(tabela).update({ transcricao: texto }).eq("id", id);
    return resp({ texto });
  } catch (e) { console.error("transcrever", e); return resp({ erro: (e as Error).message }, 502); }
});
