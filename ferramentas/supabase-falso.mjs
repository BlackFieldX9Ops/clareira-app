// "Supabase de mentira" SÓ PARA TESTE LOCAL: Auth (e-mail/senha) + REST (PostgREST de verdade) + Storage em disco.
// Não tem Realtime — o app cai no modo "verificar a cada poucos segundos" automaticamente.
// Uso: node ferramentas/supabase-falso.mjs   (precisa de Postgres em PGURL e do binário do PostgREST em POSTGREST)
import http from "node:http";
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { execFile, spawn } from "node:child_process";
import { fileURLToPath } from "node:url";

const AQUI = path.dirname(fileURLToPath(import.meta.url));
const PGURL = process.env.PGURL || "postgresql://postgres@127.0.0.1:54329";
const BANCO = process.env.BANCO || "clareira_e2e";
const POSTGREST = process.env.POSTGREST || path.join(AQUI, "../../ferramentas-app/bin/postgrest");
const PORTA = +(process.env.PORTA || 54321), PORTA_REST = PORTA + 1;
const SEGREDO = "segredo-de-teste-local-com-mais-de-32-caracteres!!";
const DISCO = process.env.DISCO || "/tmp/clareira-storage-falso";

const b64u = (b) => Buffer.from(b).toString("base64url");
const jwt = (p) => { const h = b64u(JSON.stringify({ alg: "HS256", typ: "JWT" })), c = b64u(JSON.stringify(p)); return `${h}.${c}.${crypto.createHmac("sha256", SEGREDO).update(`${h}.${c}`).digest("base64url")}`; };
const lerJwt = (t) => { try { const [h, c, s] = t.split("."); if (crypto.createHmac("sha256", SEGREDO).update(`${h}.${c}`).digest("base64url") !== s) return null; const p = JSON.parse(Buffer.from(c, "base64url")); return p.exp && p.exp < Date.now() / 1000 ? null : p; } catch { return null; } };
export const ANON = jwt({ role: "anon", iss: "supabase-falso", iat: 1700000000, exp: 2000000000 });

const lit = (v) => (v === null || v === undefined ? "null" : `'${String(v).replace(/'/g, "''")}'`);
function sql(q, claims) {
  const pre = claims ? `set local role authenticated; select set_config('request.jwt.claims', ${lit(JSON.stringify(claims))}, true);` : "";
  return new Promise((ok, falha) => execFile("psql", [`${PGURL}/${BANCO}`, "-qAt", "-v", "ON_ERROR_STOP=1", "-c", `begin; ${pre} ${q}; commit;`], (e, out, err) => (e ? falha(new Error(err.split("\n").find((l) => l.includes("ERROR")) || err)) : ok(out.trim()))));
}
const hash = (s) => crypto.createHash("sha256").update("sal:" + s).digest("hex");

const refresh = new Map(); // token -> user id
async function usuario(id) { const r = await sql(`select row_to_json(u) from (select id, email, raw_user_meta_data from auth.users where id = ${lit(id)}) u`); return r ? JSON.parse(r) : null; }
function sessao(u) {
  const agora = Math.floor(Date.now() / 1000), exp = agora + 3600; const rt = crypto.randomBytes(16).toString("hex"); refresh.set(rt, u.id);
  const user = { id: u.id, aud: "authenticated", role: "authenticated", email: u.email, email_confirmed_at: new Date().toISOString(), user_metadata: u.raw_user_meta_data || {}, app_metadata: { provider: "email" }, created_at: new Date().toISOString() };
  return { access_token: jwt({ sub: u.id, role: "authenticated", aud: "authenticated", email: u.email, iat: agora, exp }), token_type: "bearer", expires_in: 3600, expires_at: exp, refresh_token: rt, user };
}
const erroAuth = (res, st, code, msg) => json(res, st, { code: st, error_code: code, msg });

function json(res, st, corpo, extra = {}) { res.writeHead(st, { "content-type": "application/json", ...extra }); res.end(JSON.stringify(corpo)); }
const corpo = (req) => new Promise((ok) => { const b = []; req.on("data", (c) => b.push(c)); req.on("end", () => ok(Buffer.concat(b))); });
const claimsDe = (req) => lerJwt((req.headers.authorization || "").replace(/^Bearer /i, ""));

async function auth(req, res, rota, url) {
  const b = req.method === "GET" ? {} : JSON.parse((await corpo(req)).toString() || "{}");
  if (rota === "/signup") {
    if (!b.email || !b.password || b.password.length < 6) return erroAuth(res, 422, "weak_password", "Password should be at least 6 characters.");
    if (await sql(`select 1 from auth.users where email = ${lit(b.email.toLowerCase())}`)) return erroAuth(res, 422, "user_already_exists", "User already registered");
    const id = crypto.randomUUID();
    await sql(`insert into auth.users (id, email, encrypted_password, raw_user_meta_data) values (${lit(id)}, ${lit(b.email.toLowerCase())}, ${lit(hash(b.password))}, ${lit(JSON.stringify(b.data || {}))}::jsonb)`);
    return json(res, 200, sessao(await usuario(id)));
  }
  if (rota === "/token") {
    const g = url.searchParams.get("grant_type");
    if (g === "password") {
      const id = await sql(`select id from auth.users where email = ${lit((b.email || "").toLowerCase())} and encrypted_password = ${lit(hash(b.password || ""))}`);
      if (!id) return erroAuth(res, 400, "invalid_credentials", "Invalid login credentials");
      return json(res, 200, sessao(await usuario(id)));
    }
    if (g === "refresh_token") { const id = refresh.get(b.refresh_token); if (!id) return erroAuth(res, 400, "refresh_token_not_found", "Invalid Refresh Token"); refresh.delete(b.refresh_token); return json(res, 200, sessao(await usuario(id))); }
  }
  const c = claimsDe(req);
  if (rota === "/user") {
    if (!c?.sub) return erroAuth(res, 401, "bad_jwt", "invalid JWT");
    if (req.method === "PUT" && b.password) await sql(`update auth.users set encrypted_password = ${lit(hash(b.password))} where id = ${lit(c.sub)}`);
    return json(res, 200, sessao(await usuario(c.sub)).user);
  }
  if (rota === "/logout") { res.writeHead(204); return res.end(); }
  if (rota === "/recover") return json(res, 200, {});
  return erroAuth(res, 404, "not_found", "rota de auth não existe no falso: " + rota);
}

const arq = (bucket, nome) => path.join(DISCO, bucket, nome);
const assinar = (bucket, nome, exp) => crypto.createHmac("sha256", SEGREDO).update(`${bucket}/${nome}/${exp}`).digest("hex");
async function storage(req, res, rota, url) {
  const c = claimsDe(req);
  let m;
  if (req.method === "GET" && (m = rota.match(/^\/object\/(public|sign|authenticated)\/([^/]+)\/(.+)$/))) {
    const [, tipo, bucket, nome] = m.map(decodeURIComponent);
    if (tipo === "public" && (await sql(`select public from storage.buckets where id = ${lit(bucket)}`)) !== "t") return json(res, 400, { statusCode: "404", error: "not_found", message: "Bucket não é público" });
    if (tipo === "sign") { const [exp, tok] = (url.searchParams.get("token") || "").split("."); if (!tok || +exp < Date.now() / 1000 || tok !== assinar(bucket, nome, exp)) return json(res, 400, { statusCode: "403", error: "InvalidSignature", message: "assinatura inválida" }); }
    const f = arq(bucket, nome); if (!fs.existsSync(f)) return json(res, 404, { statusCode: "404", error: "not_found", message: "Object not found" });
    const tipoMime = fs.existsSync(f + ".tipo") ? fs.readFileSync(f + ".tipo", "utf8") : "application/octet-stream";
    const dados = fs.readFileSync(f); const r = req.headers.range?.match(/bytes=(\d+)-(\d*)/);
    if (r) { const ini = +r[1], fim = r[2] ? +r[2] : dados.length - 1; res.writeHead(206, { "content-type": tipoMime, "content-range": `bytes ${ini}-${fim}/${dados.length}`, "accept-ranges": "bytes", "content-length": fim - ini + 1 }); return res.end(dados.subarray(ini, fim + 1)); }
    res.writeHead(200, { "content-type": tipoMime, "accept-ranges": "bytes", "content-length": dados.length }); return res.end(dados);
  }
  if (!c?.sub) return json(res, 400, { statusCode: "403", error: "Unauthorized", message: "precisa estar logado" });
  if (req.method === "POST" && (m = rota.match(/^\/object\/sign\/([^/]+)$/))) {
    const bucket = decodeURIComponent(m[1]); const b = JSON.parse((await corpo(req)).toString()); const exp = Math.floor(Date.now() / 1000) + (b.expiresIn || 60);
    const vis = new Set((await sql(`select name from storage.objects where bucket_id = ${lit(bucket)} and name in (${b.paths.map(lit).join(",") || "''"})`, c)).split("\n").filter(Boolean));
    return json(res, 200, b.paths.map((p) => (vis.has(p) ? { error: null, path: p, signedURL: `/object/sign/${bucket}/${p}?token=${exp}.${assinar(bucket, p, exp)}` } : { error: "Either the object does not exist or you do not have access to it", path: p, signedURL: null })));
  }
  if (req.method === "POST" && (m = rota.match(/^\/object\/([^/]+)\/(.+)$/))) {
    const [, bucket, nome] = m.map(decodeURIComponent);
    const bruto = await corpo(req); let dados = bruto, tipoMime = req.headers["content-type"] || "application/octet-stream";
    if (tipoMime.startsWith("multipart/form-data")) { const fd = await new Request("http://x", { method: "POST", headers: { "content-type": tipoMime }, body: bruto }).formData(); const f = [...fd.values()].find((v) => typeof v !== "string"); dados = Buffer.from(await f.arrayBuffer()); tipoMime = f.type || "application/octet-stream"; }
    const bk = await sql(`select coalesce(file_size_limit, 0) || '|' || coalesce(array_to_string(allowed_mime_types, ','), '') from storage.buckets where id = ${lit(bucket)}`);
    if (!bk) return json(res, 400, { statusCode: "404", error: "Bucket not found", message: "Bucket not found" });
    const [lim, mimes] = bk.split("|");
    if (+lim && dados.length > +lim) return json(res, 400, { statusCode: "413", error: "Payload too large", message: "The object exceeded the maximum allowed size" });
    if (mimes && !mimes.split(",").some((x) => x === tipoMime.split(";")[0] || (x.endsWith("/*") && tipoMime.startsWith(x.slice(0, -1))))) return json(res, 400, { statusCode: "415", error: "invalid_mime_type", message: `mime type ${tipoMime} is not supported` });
    try { await sql(`insert into storage.objects (bucket_id, name, owner) values (${lit(bucket)}, ${lit(nome)}, ${lit(c.sub)})`, c); }
    catch (e) { return json(res, 400, { statusCode: e.message.includes("duplicate") ? "409" : "403", error: "Unauthorized", message: e.message.includes("duplicate") ? "The resource already exists" : "new row violates row-level security policy" }); }
    fs.mkdirSync(path.dirname(arq(bucket, nome)), { recursive: true }); fs.writeFileSync(arq(bucket, nome), dados); fs.writeFileSync(arq(bucket, nome) + ".tipo", tipoMime);
    return json(res, 200, { Id: crypto.randomUUID(), Key: `${bucket}/${nome}` });
  }
  if (req.method === "DELETE" && (m = rota.match(/^\/object\/([^/]+)$/))) {
    const bucket = decodeURIComponent(m[1]); const b = JSON.parse((await corpo(req)).toString());
    const apagados = (await sql(`delete from storage.objects where bucket_id = ${lit(bucket)} and name in (${b.prefixes.map(lit).join(",")}) returning name`, c)).split("\n").filter(Boolean);
    apagados.forEach((n) => { fs.rmSync(arq(bucket, n), { force: true }); fs.rmSync(arq(bucket, n) + ".tipo", { force: true }); });
    return json(res, 200, apagados.map((name) => ({ name, bucket_id: bucket })));
  }
  return json(res, 404, { statusCode: "404", error: "not_found", message: "rota de storage não existe no falso: " + rota });
}

function proxyRest(req, res, rota, url) {
  const h = { ...req.headers, host: `127.0.0.1:${PORTA_REST}` }; delete h.origin;
  const p = http.request({ host: "127.0.0.1", port: PORTA_REST, method: req.method, path: rota + url.search, headers: h }, (r) => { res.writeHead(r.statusCode, r.headers); r.pipe(res); });
  p.on("error", (e) => json(res, 502, { message: e.message })); req.pipe(p);
}

const servidor = http.createServer(async (req, res) => {
  const cors = { "access-control-allow-origin": req.headers.origin || "*", "access-control-allow-headers": req.headers["access-control-request-headers"] || "*", "access-control-allow-methods": "GET,POST,PUT,PATCH,DELETE,OPTIONS,HEAD", "access-control-expose-headers": "content-range, content-length, x-supabase-api-version", "access-control-max-age": "600" };
  for (const [k, v] of Object.entries(cors)) res.setHeader(k, v);
  if (req.method === "OPTIONS") { res.writeHead(204); return res.end(); }
  const url = new URL(req.url, "http://x"); const [, svc, ...resto] = url.pathname.split("/"); const rota = "/" + resto.slice(1).join("/");
  if (process.env.LOG) console.log(req.method, url.pathname);
  try {
    if (svc === "auth") return await auth(req, res, rota, url);
    if (svc === "rest") return proxyRest(req, res, rota, url);
    if (svc === "storage") return await storage(req, res, rota, url);
    json(res, 404, { message: "não existe: " + url.pathname });
  } catch (e) { console.error(e); json(res, 500, { message: e.message }); }
});

// Prepara banco limpo (stub do Supabase + migrações) e sobe o PostgREST
const rodar = (args) => new Promise((ok, falha) => execFile("psql", args, (e, o, er) => (e ? falha(new Error(er)) : ok(o))));
await rodar([`${PGURL}/postgres`, "-qc", `drop database if exists ${BANCO} with (force)`, "-c", `create database ${BANCO}`]);
await rodar([`${PGURL}/${BANCO}`, "-q", "-v", "ON_ERROR_STOP=1", "-f", path.join(AQUI, "../supabase/teste/00_imitar_supabase.sql")]);
for (const f of fs.readdirSync(path.join(AQUI, "../supabase/migrations")).sort()) await rodar([`${PGURL}/${BANCO}`, "-q", "-v", "ON_ERROR_STOP=1", "-f", path.join(AQUI, "../supabase/migrations", f)]);
fs.rmSync(DISCO, { recursive: true, force: true }); fs.mkdirSync(DISCO, { recursive: true });
const pr = spawn(POSTGREST, [], { env: { ...process.env, PGRST_DB_URI: `${PGURL.replace("postgres@", "authenticator@")}/${BANCO}`, PGRST_DB_SCHEMAS: "public", PGRST_DB_ANON_ROLE: "anon", PGRST_JWT_SECRET: SEGREDO, PGRST_SERVER_PORT: String(PORTA_REST), PGRST_SERVER_HOST: "127.0.0.1", PGRST_LOG_LEVEL: "warn" }, stdio: ["ignore", "inherit", "inherit"] });
process.on("exit", () => pr.kill()); process.on("SIGINT", () => process.exit()); process.on("SIGTERM", () => process.exit());
servidor.listen(PORTA, "127.0.0.1", () => console.log(`Supabase falso em http://127.0.0.1:${PORTA}\nVITE_SUPABASE_ANON_KEY=${ANON}`));
