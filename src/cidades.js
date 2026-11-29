// Municípios do IBGE (5.571) para escolher a cidade: perfil, cadastro, posts e Encontros.
// O arquivo public/dados/cidades.json é baixado uma vez (≈65 KB comprimido) e fica no cache do app.
// Formato: { c: [[códigoIBGE, nome, UF, regiãoImediata], ...], r: { regiãoImediata: "nome da região" } }
const BASE = import.meta.env?.BASE_URL || "./";
let _dados = null;
export const semAcento = (s) => (s || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().trim();

export function carregarCidades() {
  return (_dados ||= fetch(BASE + "dados/cidades.json").then((r) => { if (!r.ok) throw new Error("Não consegui carregar a lista de cidades."); return r.json(); }).then((d) => {
    const porId = new Map(); const lista = d.c.map(([id, nome, uf, regiao]) => { const c = { id, nome, uf, regiao, chave: semAcento(nome) }; porId.set(id, c); return c; });
    return { lista, porId, regioes: d.r };
  }).catch((e) => { _dados = null; throw e; }));
}

// "Recife – PE"
export const rotuloCidade = (c) => (c ? `${c.nome} – ${c.uf}` : "");
export async function cidadePorId(id) { if (!id) return null; const { porId } = await carregarCidades(); return porId.get(Number(id)) || null; }
export async function nomeRegiao(cidadeId) { const c = await cidadePorId(cidadeId); if (!c) return ""; const { regioes } = await carregarCidades(); return regioes[c.regiao] || c.nome; }

// busca sem acento: começa com > contém; aceita "recife pe", "recife/pe", "recife - pe" ou "pe" sozinho
export async function buscarCidades(texto, limite = 30) {
  const { lista } = await carregarCidades();
  let t = semAcento(texto).replace(/[,/–-]+/g, " ").replace(/\s+/g, " ");
  if (!t) return [];
  let uf = null; const m = t.match(/^(.*?)\s+([a-z]{2})$/);
  if (m && lista.some((c) => c.uf.toLowerCase() === m[2])) { uf = m[2].toUpperCase(); t = m[1]; }
  if (!t && uf) return lista.filter((c) => c.uf === uf).slice(0, limite);
  if (t.length === 2 && !uf && lista.some((c) => c.uf.toLowerCase() === t)) return lista.filter((c) => c.uf.toLowerCase() === t).slice(0, limite);
  const comeca = [], contem = [];
  for (const c of lista) { if (uf && c.uf !== uf) continue; if (c.chave.startsWith(t)) comeca.push(c); else if (c.chave.includes(t)) contem.push(c); }
  // capitais e cidades com nome exato primeiro
  comeca.sort((a, b) => (a.chave === t ? -1 : b.chave === t ? 1 : a.chave.length - b.chave.length || a.chave.localeCompare(b.chave)));
  return [...comeca, ...contem].slice(0, limite);
}

// cidades da mesma região imediata do IBGE (a cidade-polo e as vizinhas)
export async function cidadesDaRegiao(cidadeId) { const c = await cidadePorId(cidadeId); if (!c) return []; const { lista } = await carregarCidades(); return lista.filter((x) => x.regiao === c.regiao); }
