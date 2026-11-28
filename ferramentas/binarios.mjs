// As imagens, ícones, fonte e mídias de teste ficam guardadas em texto (base64) na pasta binarios/.
// `node ferramentas/binarios.mjs restaurar` recria os arquivos (roda sozinho antes de dev/build).
// `node ferramentas/binarios.mjs empacotar` atualiza binarios/ depois de trocar alguma imagem.
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
const raiz = path.join(path.dirname(fileURLToPath(import.meta.url)), "..");
const pasta = path.join(raiz, "binarios");
const LISTA = ["public/demo", "public/icones", "src/assets", "ferramentas"];
const ehBin = (f) => /\.(webp|png|jpg|jpeg|woff2|mp4|wav)$/i.test(f);
const modo = process.argv[2] || "restaurar";
if (modo === "empacotar") {
  const tudo = {};
  for (const d of LISTA) for (const f of fs.readdirSync(path.join(raiz, d)).sort()) if (ehBin(f)) tudo[`${d}/${f}`] = fs.readFileSync(path.join(raiz, d, f)).toString("base64");
  const txt = JSON.stringify(tudo); const TAM = 330000; fs.rmSync(pasta, { recursive: true, force: true }); fs.mkdirSync(pasta);
  for (let i = 0, n = 1; i < txt.length; i += TAM, n++) fs.writeFileSync(path.join(pasta, `parte-${String(n).padStart(2, "0")}.txt`), txt.slice(i, i + TAM));
  console.log(`${Object.keys(tudo).length} arquivos guardados em binarios/`);
} else {
  const partes = fs.readdirSync(pasta).filter((f) => f.startsWith("parte-")).sort();
  const tudo = JSON.parse(partes.map((f) => fs.readFileSync(path.join(pasta, f), "utf8")).join(""));
  let n = 0;
  for (const [p, b] of Object.entries(tudo)) { const alvo = path.join(raiz, p); if (fs.existsSync(alvo)) continue; fs.mkdirSync(path.dirname(alvo), { recursive: true }); fs.writeFileSync(alvo, Buffer.from(b, "base64")); n++; }
  if (n) console.log(`${n} arquivos restaurados de binarios/`);
}
