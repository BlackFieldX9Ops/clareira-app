// Teste local da Edge Function enviar-push (precisa do Supabase falso rodando: npm run teste:e2e; deps: npm i http_ece jsonwebtoken em /tmp/pushtest).
// FUNCAO=supabase/functions/painel/enviar-push.ts testa a versão de colar no painel.
// banco de teste local + servidor de push falso (https) + decifra o payload.
import https from "node:https"; import crypto from "node:crypto"; import fs from "node:fs"; import { execSync, spawn } from "node:child_process";
import ece from "http_ece"; import jwt from "jsonwebtoken";
const DB = "postgresql://postgres@127.0.0.1:54329/clareira_e2e"; const psql = (q) => execSync(`psql "${DB}" -qAt -v ON_ERROR_STOP=1 -c "${q.replace(/"/g, '\\"')}"`).toString().trim();
let falhas = 0; const ok = (n, c) => { console.log(c ? "  ✓" : "  ✗", n); if (!c) falhas++; };
// chaves do "navegador" que assina o push
const ecdh = crypto.createECDH("prime256v1"); ecdh.generateKeys(); const authSec = crypto.randomBytes(16);
const b64u = (b) => Buffer.from(b).toString("base64url");
const recebidos = [];
const srv = https.createServer({ key: fs.readFileSync("/tmp/pushtest/k.pem"), cert: fs.readFileSync("/tmp/pushtest/c.pem") }, (req, res) => {
  const ps = []; req.on("data", (d) => ps.push(d)); req.on("end", () => { recebidos.push({ url: req.url, h: req.headers, corpo: Buffer.concat(ps) }); res.writeHead(req.url.includes("velho") ? 410 : 201); res.end(); });
}).listen(54400, "127.0.0.1");
// dados de teste
psql("grant all on all tables in schema public to service_role"); psql("delete from push_inscricoes where endpoint like 'https://127.0.0.1:54400/%'");
const A = crypto.randomUUID(), B = crypto.randomUUID(), C = crypto.randomUUID();
for (const [id, n] of [[A, "Ana Push"], [B, "Bia Push"], [C, "Caio Push"]]) psql(`insert into auth.users (id, email) values ('${id}', '${n.split(" ")[0].toLowerCase()}.${id.slice(0, 6)}@t.br')`);
for (const [id, n] of [[A, "Ana Push"], [B, "Bia Push"], [C, "Caio Push"]]) psql(`update public.perfis set nome='${n}' where id='${id}'`);
psql(`insert into public.push_inscricoes (usuario_id, tipo, endpoint, p256dh, auth) values ('${B}', 'web', 'https://127.0.0.1:54400/push/bia', '${b64u(ecdh.getPublicKey())}', '${b64u(authSec)}'), ('${B}', 'web', 'https://127.0.0.1:54400/push/velho', '${b64u(ecdh.getPublicKey())}', '${b64u(authSec)}'), ('${C}', 'web', 'https://127.0.0.1:54400/push/caio', '${b64u(ecdh.getPublicKey())}', '${b64u(authSec)}')`);
// VAPID
const v = crypto.generateKeyPairSync("ec", { namedCurve: "prime256v1" }); const jwk = v.privateKey.export({ format: "jwk" });
const pub = Buffer.concat([Buffer.from([4]), Buffer.from(jwk.x, "base64url"), Buffer.from(jwk.y, "base64url")]);
const SEG = "segredo-de-teste-local-com-mais-de-32-caracteres!!";
const env = { ...process.env, SUPABASE_URL: "http://127.0.0.1:54321", SUPABASE_SERVICE_ROLE_KEY: jwt.sign({ role: "service_role" }, SEG, { expiresIn: "1h" }), WEBHOOK_SECRET: "s3gredo",
  VAPID_PUBLIC: b64u(pub), VAPID_PRIVATE: jwk.d, VAPID_SUBJECT: "mailto:teste@clareira.app", NODE_TLS_REJECT_UNAUTHORIZED: "0", DENO_CERT: "/tmp/pushtest/c.pem", PATH: `${process.env.HOME}/.deno/bin:${process.env.PATH}` };
const fn = spawn("deno", ["run", "-A", "--unsafely-ignore-certificate-errors", "--config", "/workspace/clareira/app/supabase/functions/deno.json", process.env.FUNCAO || "/workspace/clareira/app/supabase/functions/enviar-push/index.ts"], { env, stdio: ["ignore", "pipe", "pipe"] });
let log = ""; fn.stdout.on("data", (d) => (log += d)); fn.stderr.on("data", (d) => (log += d));
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
for (let i = 0; i < 60 && !log.includes("Listening"); i++) await sleep(250);
const chamar = (corpo, seg = "s3gredo") => fetch("http://127.0.0.1:8000/", { method: "POST", headers: { "content-type": "application/json", "x-webhook-secret": seg }, body: JSON.stringify(corpo) }).then(async (r) => ({ st: r.status, j: await r.json() }));
const decifra = (b) => JSON.parse(ece.decrypt(b, { version: "aes128gcm", privateKey: ecdh, authSecret: authSec.toString("base64url") }).toString());
try {
  ok("sem o segredo do webhook → 401", (await chamar({ type: "INSERT", table: "notificacoes", record: {} }, "errado")).st === 401);
  // notificação de curtida A → B
  let r = await chamar({ type: "INSERT", table: "notificacoes", schema: "public", record: { usuario_id: B, ator: A, tipo: "curtida", post_id: crypto.randomUUID() } });
  ok("curtida: 1 aparelho recebeu", r.j.enviados === 1); ok("inscrição velha (410) foi apagada", r.j.removidos === 1 && psql(`select count(*) from push_inscricoes where endpoint like '%velho'`) === "0");
  const p = recebidos.find((x) => x.url === "/push/bia"); const d = p && decifra(p.corpo);
  ok("payload cifrado (aes128gcm) decifra com a chave do aparelho", !!d); ok("texto: “Ana Push curtiu seu post” com link do post", d?.corpo === "Ana Push curtiu seu post" && d.link.startsWith("#/post/"));
  ok("cabeçalhos VAPID e TTL", /^vapid t=/.test(p.h.authorization || "") && p.h.ttl === "86400");
  // preferência desligada
  psql(`insert into perfis_privados (id, config) values ('${B}', '{"notif":{"curtidas":false}}') on conflict (id) do update set config = excluded.config`);
  r = await chamar({ type: "INSERT", table: "notificacoes", record: { usuario_id: B, ator: A, tipo: "curtida" } });
  ok("curtidas desligadas em Ajustes → não manda", r.j.ignorado === "preferência");
  r = await chamar({ type: "INSERT", table: "notificacoes", record: { usuario_id: B, ator: A, tipo: "seguiu" } }); ok("outros tipos continuam chegando", r.j.enviados === 1);
  // mensagem direta A → B e C (grupo de 3), C bloqueou A
  const conv = psql(`insert into conversas (tipo) values ('direta') returning id`).split("\n")[0];
  psql(`insert into conversa_membros (conversa_id, usuario_id) values ('${conv}','${A}'),('${conv}','${B}'),('${conv}','${C}')`);
  psql(`insert into bloqueios (bloqueador, bloqueado) values ('${C}', '${A}')`);
  const antes = recebidos.length;
  r = await chamar({ type: "INSERT", table: "mensagens", record: { conversa_id: conv, autor: A, texto: "", midia_tipo: "audio", midia_path: "x" } });
  ok("mensagem: só B recebe (C bloqueou A; autor não recebe)", r.j.enviados === 1 && recebidos.slice(antes).every((x) => x.url === "/push/bia"));
  const m = decifra(recebidos.at(-1).corpo); ok("mensagem de voz: “🎤 Mensagem de voz”, título com o nome, link do chat", m.corpo === "🎤 Mensagem de voz" && m.titulo === "Ana Push" && m.link === `#/chat/${conv}`);
  ok("UPDATE é ignorado", (await chamar({ type: "UPDATE", table: "mensagens", record: {} })).j.ignorado === true);
} catch (e) { console.log("ERRO", e); falhas++; } finally { fn.kill(); srv.close(); }
if (falhas) console.log(log.slice(-1500));
console.log(falhas ? `falhas: ${falhas}` : "falhas: 0"); process.exit(falhas ? 1 : 0);
