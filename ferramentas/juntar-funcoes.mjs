// Gera uma versão "arquivo único" de cada Edge Function (supabase/functions/painel/<nome>.ts),
// para colar no editor do painel do Supabase pelo celular (sem CLI). Uso: node ferramentas/juntar-funcoes.mjs
import fs from "node:fs"; import path from "node:path";
const raiz = path.join(path.dirname(new URL(import.meta.url).pathname), "../supabase/functions");
const saida = path.join(raiz, "painel"); fs.mkdirSync(saida, { recursive: true });
for (const nome of ["enviar-push", "alerta-moderacao", "transcrever", "excluir-contas"]) {
  const vistos = new Set(), externos = new Map(), partes = [];
  const incluir = (arq) => {
    arq = path.resolve(arq); if (vistos.has(arq)) return; vistos.add(arq);
    let src = fs.readFileSync(arq, "utf8");
    src = src.replace(/^import\s+([\s\S]*?)\s+from\s+"([^"]+)";\s*$/gm, (m, quais, de) => {
      if (de.startsWith(".")) { incluir(path.join(path.dirname(arq), de)); return ""; }
      const prev = externos.get(de); if (!prev || prev === quais) externos.set(de, quais);
      else { // junta { a } + { b }
        const nomes = new Set([...prev.replace(/[{}]/g, "").split(","), ...quais.replace(/[{}]/g, "").split(",")].map((x) => x.trim()).filter(Boolean));
        externos.set(de, `{ ${[...nomes].join(", ")} }`);
      }
      return "";
    });
    src = src.replace(/^export\s+(?=(async\s+)?(function|const|let|type)\b)/gm, "");
    partes.push(`// ---- ${path.relative(raiz, arq)} ----\n` + src.trim() + "\n");
  };
  incluir(path.join(raiz, nome, "index.ts"));
  const cab = `// ARQUIVO GERADO por ferramentas/juntar-funcoes.mjs — cole inteiro no editor da função "${nome}" no painel do Supabase.\n// Fonte: supabase/functions/${nome}/ (não edite aqui).\n`;
  fs.writeFileSync(path.join(saida, nome + ".ts"), cab + [...externos].map(([de, q]) => `import ${q} from "${de}";`).join("\n") + "\n\n" + partes.join("\n"));
  console.log("ok", path.join("supabase/functions/painel", nome + ".ts"));
}
