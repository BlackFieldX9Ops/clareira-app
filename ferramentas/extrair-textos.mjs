// Lista os textos em português do app (base dos dicionários de idioma em src/i18n/).
// Uso: node ferramentas/extrair-textos.mjs > lista.txt   ({0}, {1}… = partes que mudam, como nomes e números)
import fs from "node:fs"; import path from "node:path"; import { parseAst } from "rollup/parseAst";
const arqs = [];
const andar = (d) => { for (const f of fs.readdirSync(d)) { const p = path.join(d, f); if (fs.statSync(p).isDirectory()) { if (!/i18n$/.test(p)) andar(p); } else if (/\.js$/.test(f) && !/cidades\.js$|legal\.js$|i18n\.js$/.test(f)) arqs.push(p); } };
andar("src");
const out = new Map(); // texto -> arquivo
const humano = (t) => {
  const so = t.replace(/\{\d+\}/g, "");
  if (!/\p{L}{2,}/u.test(so)) return false;
  if (/["=<>{}\[\]\\|`$]/.test(so) || /^[#.:,)*%+?(&/]/.test(t)) return false;
  if (/^[a-z0-9_.:\-#/?=&]+$/.test(so)) return false;
  if (/^(https?:|data:|var\(|rgba?\(|M\d|[a-z-]+:\s?[^ ]*;?$)/.test(t)) return false;
  if (/^[a-z][a-zA-Z0-9-]*( [a-z][a-zA-Z0-9-]*)*$/.test(so) && !/[áéíóúãõâêôçà]/.test(so) && (/-|[a-z][A-Z]/.test(so) || so.split(" ").length > 1 && so.split(" ").every((w) => /^(on|sm|btn|chip|linha|meio|cartao|pad|sec|dica|tag|bloco|suave|liso|ibtn|quad|perigo|contorno|oculta?|nova|alerta|grp|tipo|multi|vazio|privada|aberto|rep|sal|con|visto|sem|melhores|lp|st|off|seg|rsvp|it|n|av|cresce|link|azul|campo|entrada|progresso|erro|ok|ver|fixo|anel)$/.test(w)))) return false;
  if (/^(pt-BR|en|es|auto|none|true|false|metadata|anonymous|user|environment|noopener noreferrer|image\/\*|video\/\*|audio\/\*)$/.test(t)) return false;
  if (/@demo\.clareira|^[\w.]+@[\w.]+$/.test(t)) return false;
  return true;
};
const add = (t, f) => { t = t.replace(/\s+/g, " ").trim();
  const ponta = t.replace(/^(\{\d+\})+|(\{\d+\})+$/g, "").trim(); // ícone/HTML colado na ponta não é texto…
  if (humano(ponta) && !out.has(ponta)) out.set(ponta, f);
  // …mas "{0} seguidores" / "Ver perfil de {0}" (com espaço) costuma ser nome ou número
  if (t !== ponta && /\s\{\d+\}$|^\{\d+\}\s/.test(t)) { let k = 0; const m = new Map(); const r = t.replace(/\{(\d+)\}/g, (_, d) => { if (!m.has(d)) m.set(d, k++); return `{${m.get(d)}}`; });
    if (humano(r) && !out.has(r)) out.set(r, f); } };
function visitar(n, f, demo) {
  if (!n || typeof n.type !== "string") return;
  if (n.type === "Literal" && typeof n.value === "string") { if (!demo || demo.has(n)) { const v = n.value; if (v.includes("<")) v.split(/<[^>]*>/).forEach((x) => add(x, f)); else add(v, f); } }
  if (n.type === "TemplateLiteral" && (!demo || demo.has(n))) {
    let s = ""; n.quasis.forEach((q, i) => { s += q.value.cooked ?? q.value.raw; if (i < n.expressions.length) s += `{${i}}`; });
    // renumera por pedaço
    for (const parte of s.split(/<[^>]*>/)) { let k = 0; const m = new Map(); add(parte.replace(/\{(\d+)\}/g, (_, d) => { if (!m.has(d)) m.set(d, k++); return `{${m.get(d)}}`; }), f); }
    for (const a of s.matchAll(/(?:placeholder|aria-label|title)="([^"]*)"/g)) add(a[1], f);
  }
  if (demo && n.type === "CallExpression" && n.callee && /Error|toast|notificar/.test(n.callee.name || n.callee.property?.name || "")) for (const a of n.arguments) marcar(a, demo);
  for (const k in n) { if (k === "parent") continue; const v = n[k]; if (Array.isArray(v)) v.forEach((x) => visitar(x, f, demo)); else if (v && typeof v === "object" && v.type) visitar(v, f, demo); }
}
function marcar(n, set) { if (!n || typeof n.type !== "string") return; if (n.type === "Literal" || n.type === "TemplateLiteral") set.add(n); for (const k in n) { const v = n[k]; if (Array.isArray(v)) v.forEach((x) => marcar(x, set)); else if (v && typeof v === "object" && v.type) marcar(v, set); } }
for (const f of arqs) {
  const ast = parseAst(fs.readFileSync(f, "utf8"));
  const soErros = /api[\/\\](demo|demo-v06)\.js$/.test(f); // dados fictícios: só mensagens de erro/aviso
  visitar(ast, f, soErros ? new Set() : null);
  if (soErros) { const set = new Set(); (function a(n) { if (!n || typeof n.type !== "string") return; if (n.type === "CallExpression" && /^(Error|toast)$/.test(n.callee?.name || n.callee?.property?.name || "")) n.arguments.forEach((x) => marcar(x, set)); if (n.type === "NewExpression" && n.callee?.name === "Error") n.arguments.forEach((x) => marcar(x, set)); for (const k in n) { const v = n[k]; if (Array.isArray(v)) v.forEach(a); else if (v && typeof v === "object" && v.type) a(v); } })(ast); visitar(ast, f, set); }
}
const lista = [...out.keys()].sort((a, b) => a.localeCompare(b, "pt-BR"));
console.log(lista.join("\n"));
