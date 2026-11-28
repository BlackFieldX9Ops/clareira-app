// Junta todas as migrações em um único arquivo para colar no SQL Editor do Supabase.
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
const raiz = path.join(path.dirname(fileURLToPath(import.meta.url)), "../supabase");
const migs = fs.readdirSync(path.join(raiz, "migrations")).filter((f) => f.endsWith(".sql")).sort();
const partes = migs.map((f) => `-- ===================== ${f} =====================\n${fs.readFileSync(path.join(raiz, "migrations", f), "utf8").trim()}\n`);
const topo = `-- Clareira — configuração completa do banco (gerado por: npm run banco:setup)\n-- Como usar: Supabase → SQL Editor → New query → cole TUDO isto → Run. Rode só uma vez, em um projeto novo.\n\n`;
fs.writeFileSync(path.join(raiz, "setup-completo.sql"), topo + partes.join("\n"));
console.log(`supabase/setup-completo.sql gerado com ${migs.length} migrações`);
