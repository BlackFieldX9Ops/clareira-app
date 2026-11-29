// deno test -A --config supabase/functions/deno.json supabase/functions/testes/
import { assert, assertEquals, assertMatch } from "jsr:@std/assert@1";
import { enviarFcm, jwtAssinado } from "../enviar-push/fcm.ts";
import { textoMensagem, textoNotificacao } from "../enviar-push/textos.ts";
import { montarEmail } from "../alerta-moderacao/email.ts";

const b64 = (s: string) => Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((s.length + 3) % 4)), (c) => c.charCodeAt(0));
async function contaFalsa() {
  const k = await crypto.subtle.generateKey({ name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" }, true, ["sign", "verify"]);
  const der = new Uint8Array(await crypto.subtle.exportKey("pkcs8", k.privateKey));
  const pem = `-----BEGIN PRIVATE KEY-----\n${btoa(String.fromCharCode(...der)).match(/.{1,64}/g)!.join("\n")}\n-----END PRIVATE KEY-----\n`;
  return { k, conta: { client_email: "push@clareira-teste.iam.gserviceaccount.com", private_key: pem, project_id: "clareira-teste" } };
}

Deno.test("FCM: JWT RS256 assinado com a conta de serviço e verificável", async () => {
  const { k, conta } = await contaFalsa();
  const t = await jwtAssinado(conta, 1_700_000_000); const [c, p, s] = t.split(".");
  assert(await crypto.subtle.verify("RSASSA-PKCS1-v1_5", k.publicKey, b64(s), new TextEncoder().encode(`${c}.${p}`)));
  const corpo = JSON.parse(new TextDecoder().decode(b64(p)));
  assertEquals(corpo.iss, conta.client_email); assertEquals(corpo.scope, "https://www.googleapis.com/auth/firebase.messaging"); assertEquals(corpo.exp - corpo.iat, 3600);
});

Deno.test("FCM: troca o JWT por token e manda para /v1/projects/<id>/messages:send; token velho = invalido", async () => {
  const { conta } = await contaFalsa(); const chamadas: { url: string; corpo: any; auth?: string | null }[] = []; const orig = globalThis.fetch;
  globalThis.fetch = (async (u: string, o: RequestInit) => {
    const corpo = typeof o.body === "string" ? JSON.parse(o.body) : Object.fromEntries(o.body as URLSearchParams);
    chamadas.push({ url: String(u), corpo, auth: new Headers(o.headers).get("authorization") });
    if (String(u).includes("oauth2")) return new Response(JSON.stringify({ access_token: "tok123", expires_in: 3600 }));
    return corpo.message.token === "velho" ? new Response(JSON.stringify({ error: { status: "NOT_FOUND", details: [{ errorCode: "UNREGISTERED" }] } }), { status: 404 }) : new Response("{}");
  }) as typeof fetch;
  try {
    const a = { titulo: "Clareira", corpo: "Ana curtiu seu post", link: "#/post/1", tag: "t" };
    assertEquals(await enviarFcm(conta, "tokenBom", a), "ok");
    assertEquals(await enviarFcm(conta, "velho", a), "invalido");
    const env = chamadas.find((c) => c.url.includes("messages:send"))!;
    assertEquals(env.url, "https://fcm.googleapis.com/v1/projects/clareira-teste/messages:send"); assertEquals(env.auth, "Bearer tok123");
    assertEquals(env.corpo.message.notification.body, "Ana curtiu seu post"); assertEquals(env.corpo.message.data.link, "#/post/1");
    assertEquals(chamadas.filter((c) => c.url.includes("oauth2")).length, 1, "token de acesso reaproveitado");
  } finally { globalThis.fetch = orig; }
});

Deno.test("textos das notificações e mensagens", () => {
  assertEquals(textoNotificacao({ tipo: "pedido", ator: "x" }, "Beto").corpo, "Beto quer seguir você");
  assertEquals(textoNotificacao({ tipo: "pedido", ator: "x" }, "Beto").link, "#/pedidos");
  assertEquals(textoNotificacao({ tipo: "lembrete", encontro_id: "e1" }, "Beto", { encontro: "Trilha" }).corpo, "Amanhã tem “Trilha”. Não esquece!");
  assertEquals(textoNotificacao({ tipo: "lembrete", encontro_id: "e1" }, "Beto").link, "#/encontro/e1");
  assertEquals(textoMensagem({ conversa_id: "c", texto: "oi" }, "Ana", "Trilheiros").titulo, "Ana · Trilheiros");
  assertEquals(textoMensagem({ conversa_id: "c", midia_tipo: "foto" }, "Ana", null).corpo, "📷 Foto");
});

Deno.test("e-mail de denúncia e de revisão (com escape de HTML)", () => {
  const d = montarEmail("denuncias", { motivo: "assedio", alvo_tipo: "post", detalhe: "<script>", trecho: "texto ruim" }, "Ana (@ana)", "https://x/");
  assertEquals(d.assunto, "Nova denúncia: Assédio ou bullying (post)"); assert(!d.html.includes("<script>")); assertMatch(d.html, /https:\/\/x\/#\/moderacao/);
  const r = montarEmail("revisoes", { texto: "Fui suspenso por engano, era ironia" }, "Beto (@beto)", "https://x/");
  assertMatch(r.assunto, /revisão.*Beto/); assertMatch(r.html, /#\/revisoes/);
});

Deno.test("alerta-moderacao ponta a ponta: webhook → Resend com os e-mails da moderação", async () => {
  const pedidos: any[] = [];
  const srv = Deno.serve({ port: 54410, onListen() {} }, async (req) => {
    const u = new URL(req.url);
    if (u.pathname === "/emails") { pedidos.push({ auth: req.headers.get("authorization"), corpo: await req.json() }); return Response.json({ id: "1" }); }
    if (u.pathname.startsWith("/rest/v1/perfis")) return Response.json({ nome: "Ana", usuario: "ana" }); // .maybeSingle()
    return new Response("{}", { status: 404 });
  });
  const env = { SUPABASE_URL: "http://127.0.0.1:54410", SUPABASE_SERVICE_ROLE_KEY: "x", WEBHOOK_SECRET: "s", RESEND_API_KEY: "re_teste", RESEND_URL: "http://127.0.0.1:54410/emails",
    MODERACAO_EMAILS: "mod1@t.br, mod2@t.br", ALERTA_DE: "Clareira <moderacao@clareira.app>", APP_URL: "https://app/" };
  const p = new Deno.Command(Deno.execPath(), { args: ["run", "-A", "--config", new URL("../deno.json", import.meta.url).pathname, new URL("../alerta-moderacao/index.ts", import.meta.url).pathname], env: { ...env, PORT: "8011" }, stdout: "piped", stderr: "piped" }).spawn();
  try {
    let r: Response | null = null;
    for (let i = 0; i < 60 && !r; i++) { await new Promise((ok) => setTimeout(ok, 250)); r = await fetch("http://127.0.0.1:8000/", { method: "POST", headers: { "x-webhook-secret": "s" }, body: JSON.stringify({ type: "INSERT", table: "denuncias", record: { denunciante: "u1", motivo: "spam", alvo_tipo: "comentario", trecho: "compre já" } }) }).catch(() => null); }
    assertEquals(r!.status, 200); assertEquals((await r!.json()).enviado, 2);
    assertEquals(pedidos[0].auth, "Bearer re_teste"); assertEquals(pedidos[0].corpo.to, ["mod1@t.br", "mod2@t.br"]); assertEquals(pedidos[0].corpo.subject, "Nova denúncia: Spam (comentario)");
    const sem = await fetch("http://127.0.0.1:8000/", { method: "POST", body: "{}" }); assertEquals(sem.status, 401); await sem.body?.cancel();
  } finally { p.kill(); await p.output().catch(() => {}); await srv.shutdown(); }
});

import { configDoAmbiente, transcrever as transcreverAudio } from "../transcrever/whisper.ts";
Deno.test("transcrever: desligada sem TRANSCRICAO_URL; manda multipart compatível com Whisper e limpa o texto", async () => {
  assertEquals(configDoAmbiente(() => undefined), null);
  const env: Record<string, string> = { TRANSCRICAO_URL: "http://whisper.local/v1/audio/transcriptions", TRANSCRICAO_CHAVE: "k123" };
  const cfg = configDoAmbiente((k) => env[k])!; assertEquals(cfg.modelo, "whisper-1"); assertEquals(cfg.idioma, "pt");
  let visto: { url: string; auth: string | null; campos: Record<string, string>; arq?: File } | null = null;
  const falso = (async (url: string, init: RequestInit) => {
    const f = init.body as FormData; const campos: Record<string, string> = {};
    for (const [k, v] of f.entries()) if (typeof v === "string") campos[k] = v;
    visto = { url, auth: new Headers(init.headers).get("authorization"), campos, arq: f.get("file") as File };
    return new Response(JSON.stringify({ text: "  oi   gente,\n tudo bem?  " }), { status: 200 });
  }) as unknown as typeof fetch;
  const t = await transcreverAudio(cfg, new Blob([new Uint8Array(900)], { type: "audio/webm" }), "a.webm", falso);
  assertEquals(t, "oi gente, tudo bem?");
  assertEquals(visto!.url, env.TRANSCRICAO_URL); assertEquals(visto!.auth, "Bearer k123");
  assertEquals(visto!.campos, { model: "whisper-1", language: "pt", response_format: "json" }); assertEquals(visto!.arq!.name, "a.webm");
  const erro = (async () => new Response("x", { status: 503 })) as unknown as typeof fetch;
  let msg = ""; try { await transcreverAudio(cfg, new Blob(["x"]), "a.webm", erro); } catch (e) { msg = (e as Error).message; } assertMatch(msg, /503/);
});
