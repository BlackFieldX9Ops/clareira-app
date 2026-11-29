// Gera supabase/v05-em-partes/: a migração 6 dividida em arquivos pequenos (para colar pelo celular
// se o setup-completo.sql de 325 KB não couber no SQL Editor). Uso: node ferramentas/gerar-sql-partes.mjs
import { readFileSync, writeFileSync, mkdirSync, readdirSync, rmSync } from "node:fs";
const MIG = "supabase/migrations/20261129000006_cidades_enquetes.sql", DIR = "supabase/v05-em-partes", PARTES_CIDADES = 4;
const linhas = readFileSync(MIG, "utf8").split("\n");
const ini = linhas.findIndex((l) => l.startsWith("insert into public.cidades"));
const fim = linhas.findIndex((l, i) => i > ini && l.startsWith("on conflict (id) do update"));
if (ini < 0 || fim < 0) throw new Error("não achei o insert das cidades na migração 6");
const estrutura = linhas.slice(0, ini - 1).join("\n").trimEnd();
const valores = linhas.slice(ini + 1, fim).map((l) => l.replace(/,\s*$/, ""));
mkdirSync(DIR, { recursive: true }); for (const f of readdirSync(DIR)) rmSync(`${DIR}/${f}`);
const topo = (n, total, o) => `-- Clareira v0.5 · parte ${n} de ${total}: ${o}\n-- Gerado de ${MIG} (não edite à mão). Pode rodar de novo sem problema.\n`;
const MIG7 = "supabase/migrations/20261129000007_musica_claroes.sql";
const total = 2 + PARTES_CIDADES;
writeFileSync(`${DIR}/parte-1-estrutura.sql`, `${topo(1, total, "tabelas, permissões e funções novas (rode esta primeiro)")}-- Precisa do banco da v0.4 (migrações 1 a 5) já instalado.\n\n${estrutura}\n`);
const tam = Math.ceil(valores.length / PARTES_CIDADES);
for (let p = 0; p < PARTES_CIDADES; p++) {
  const v = valores.slice(p * tam, (p + 1) * tam);
  writeFileSync(`${DIR}/parte-${p + 2}-cidades.sql`, `${topo(p + 2, total, `municípios do IBGE ${p * tam + 1} a ${p * tam + v.length} de ${valores.length}`)}\ninsert into public.cidades (id, nome, uf, regiao) values\n${v.join(",\n")}\n${linhas[fim]}\n`);
}
writeFileSync(`${DIR}/parte-${total}-musica-claroes.sql`, `${topo(total, total, "nome da música dos Clarões (migração 7)")}\n${readFileSync(MIG7, "utf8").trim()}\n`);
writeFileSync(`${DIR}/LEIA-ME.md`, `# Banco v0.5 em partes (plano B)

Use **só se** o \`supabase/setup-completo.sql\` (325 KB) não couber ou travar no SQL Editor do celular.

Pré-requisito: o banco já tem a v0.4 (você rodou o setup-completo da v0.4 com a migração 5).

1. No Supabase, abra **SQL Editor → New query**.
2. Cole e rode **\`parte-1-estrutura.sql\`** (tabelas, permissões e funções).
3. Em seguida, uma de cada vez, cole e rode \`parte-2-cidades.sql\` a \`parte-${total - 1}-cidades.sql\` (os ${valores.length} municípios do IBGE).
4. Por último, rode \`parte-${total}-musica-claroes.sql\` (pequena).
5. Para conferir, rode \`select count(*) from cidades;\`. Tem que dar **${valores.length}**.

**Já rodou o setup-completo da v0.5 antes (a tabela \`cidades\` já existe)?** Então só falta a \`parte-${total}-musica-claroes.sql\`.

Pode repetir qualquer parte sem problema: nada é duplicado e nenhum dado é apagado.
`);
for (const f of readdirSync(DIR)) console.log(f, Math.round(readFileSync(`${DIR}/${f}`).length / 1024) + " KB");
