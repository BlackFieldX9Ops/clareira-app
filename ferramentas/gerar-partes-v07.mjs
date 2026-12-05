// Gera supabase/v07-em-partes/: a migração 10 (v0.7) em 3 arquivos pequenos para colar no SQL Editor, em ordem.
// Uso: node ferramentas/gerar-partes-v07.mjs
import { readFileSync, writeFileSync, mkdirSync, readdirSync, rmSync } from "node:fs";
const MIG = "supabase/migrations/20261205000010_seguranca_privacidade_v07.sql", DIR = "supabase/v07-em-partes";
const txt = readFileSync(MIG, "utf8"); const linhas = txt.split("\n");
const ach = (t) => { const i = linhas.findIndex((l) => l.startsWith(t)); if (i < 0) throw new Error("não achei: " + t); return i; };
const cortes = [0, ach("-- ============ MOMENTOS:"), ach("-- ============ ONDE VOCÊ ESTÁ CONECTADO"), linhas.length];
const nomes = [["parte-9-1-ajustes-palavras-mencoes.sql", "ajudantes, desativar a conta, palavras ocultas e menções (rode esta primeiro)"],
  ["parte-9-2-momentos-mensagens.sql", "Momentos (responder e esconder), solicitações de mensagem, Visto e online"],
  ["parte-9-3-aparelhos-duas-etapas.sql", "onde você está conectado, verificação em duas etapas, baixar seus dados e versão 10 (rode por último)"]];
mkdirSync(DIR, { recursive: true }); for (const f of readdirSync(DIR)) if (f.endsWith(".sql")) rmSync(`${DIR}/${f}`);
nomes.forEach(([arq, o], i) => {
  const corpo = linhas.slice(cortes[i], cortes[i + 1]).join("\n").trim();
  writeFileSync(`${DIR}/${arq}`, `-- Clareira v0.7 · parte ${i + 1} de 3: ${o}\n-- Gerado de ${MIG} (não edite à mão). Pode rodar de novo sem problema.\n${i ? "-- Rode depois da parte " + i + ".\n" : "-- Precisa do banco da v0.6.2 (parte-8-feed-para-voce.sql) já instalado.\n"}\n${corpo}\n`);
});
for (const f of readdirSync(DIR)) console.log(f, Math.round(readFileSync(`${DIR}/${f}`).length / 1024) + " KB");
