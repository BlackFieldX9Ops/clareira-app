// Gera src/i18n/en.js e src/i18n/es.js a partir das traduções em ../notas/i18n/t*.tsv
// (cada linha: número da linha em lista-base.txt <TAB> inglês <TAB> espanhol). Uso: node ferramentas/gerar-idiomas.mjs
import fs from "node:fs";
const D = "../notas/i18n";
const base = fs.readFileSync(`${D}/lista-base.txt`, "utf8").split("\n");
const extra = fs.existsSync(`${D}/extra.tsv`) ? fs.readFileSync(`${D}/extra.tsv`, "utf8").split("\n").filter(Boolean).map((l) => l.split("\t")) : []; // pt <TAB> en <TAB> es
const pares = [];
for (const f of fs.readdirSync(D).filter((x) => /^t\d+\.tsv$/.test(x)).sort()) {
  for (const l of fs.readFileSync(`${D}/${f}`, "utf8").split("\n")) { if (!l.trim()) continue; const [n, en, es] = l.split("\t"); const pt = base[+n - 1];
    if (!pt || !en || !es) { console.error("linha ruim", f, l); continue; } pares.push([pt, en, es]); }
}
for (const [pt, en, es] of extra) if (pt && en && es) pares.push([pt, en, es]);
const esc = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
for (const [i, nome, K] of [[1, "en", "EN"], [2, "es", "ES"]]) {
  const dic = {}, regras = [];
  for (const p of pares) {
    const pt = p[0], tr = p[i];
    if (/\{\d+\}/.test(pt)) {
      const re = "^" + esc(pt).replace(/\\\{(\d+)\\\}/g, "(.+?)") + "$";
      const ordem = [...pt.matchAll(/\{(\d+)\}/g)].map((m) => +m[1]);
      const rep = tr.replace(/\{(\d+)\}/g, (_, d) => "$" + (ordem.indexOf(+d) + 1));
      regras.push([re, rep]);
    } else dic[pt] = tr;
  }
  // regras mais específicas (mais texto fixo) primeiro
  regras.sort((a, b) => b[0].replace(/\(\.\+\?\)/g, "").length - a[0].replace(/\(\.\+\?\)/g, "").length);
  const src = `// Gerado por ferramentas/gerar-idiomas.mjs (não edite à mão: edite notas/i18n/*.tsv).\nexport const ${K} = ${JSON.stringify(dic, null, 0).replace(/","/g, '",\n"')};\nexport const ${K}_REGRAS = [\n${regras.map(([r, s]) => `  [new RegExp(${JSON.stringify(r)}, "u"), ${JSON.stringify(s)}]`).join(",\n")}\n];\n`;
  fs.writeFileSync(`src/i18n/${nome}.js`, src);
  console.log(nome, Object.keys(dic).length, "textos +", regras.length, "regras");
}
