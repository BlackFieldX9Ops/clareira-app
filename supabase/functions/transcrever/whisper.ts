// Chamada a um serviço de transcrição compatível com a API do Whisper (POST multipart /v1/audio/transcriptions).
// Serve para: faster-whisper-server / speaches (gratuito, roda no seu servidor), whisper.cpp server, ou a OpenAI (paga).
export type ConfigTranscricao = { url: string; chave?: string; modelo: string; idioma: string };

export function configDoAmbiente(env: (k: string) => string | undefined): ConfigTranscricao | null {
  const url = env("TRANSCRICAO_URL"); if (!url) return null; // desligado: é o padrão
  return { url, chave: env("TRANSCRICAO_CHAVE") || undefined, modelo: env("TRANSCRICAO_MODELO") || "whisper-1", idioma: env("TRANSCRICAO_IDIOMA") || "pt" };
}

export const LIMITE_BYTES = 25 * 1024 * 1024;

export async function transcrever(cfg: ConfigTranscricao, audio: Blob, nome = "audio.webm", f: typeof fetch = fetch): Promise<string> {
  if (audio.size > LIMITE_BYTES) throw new Error("áudio grande demais (máx. 25 MB)");
  const form = new FormData();
  form.append("file", audio, nome); form.append("model", cfg.modelo); form.append("language", cfg.idioma); form.append("response_format", "json");
  const res = await f(cfg.url, { method: "POST", headers: cfg.chave ? { authorization: `Bearer ${cfg.chave}` } : {}, body: form });
  if (!res.ok) throw new Error(`serviço de transcrição respondeu ${res.status}`);
  const corpo = await res.json().catch(() => ({}));
  return limparTexto(String(corpo?.text ?? ""));
}

export const limparTexto = (t: string) => t.replace(/\s+/g, " ").trim().slice(0, 5000);
