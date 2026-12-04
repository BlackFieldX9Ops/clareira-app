// Idiomas: Português (original), English e Español. Troca na hora, sem reiniciar.
// Como funciona: o app é escrito em português; esta camada traduz o texto da tela (nós de texto e
// placeholder/aria-label/title) usando dicionários. Conteúdo das pessoas (posts, nomes, mensagens) fica como está.
import { EN, EN_REGRAS } from "./i18n/en.js";
import { ES, ES_REGRAS } from "./i18n/es.js";

export const IDIOMAS = [["pt", "Português", "Português (Brasil)"], ["en", "English", "Inglês"], ["es", "Español", "Espanhol"]];
const MESES = ["janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro"];
const MESES_EN = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
const MESES_ES = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"];
const reMes = MESES.join("|");
// datas por extenso (toLocaleDateString pt-BR)
const DATAS = {
  en: [[new RegExp(`^(\\d{1,2}) de (${reMes}) de (\\d{4})$`), (_, d, m, a) => `${MESES_EN[MESES.indexOf(m)]} ${d}, ${a}`], [new RegExp(`^(${reMes}) de (\\d{4})$`), (_, m, a) => `${MESES_EN[MESES.indexOf(m)]} ${a}`]],
  es: [[new RegExp(`^(\\d{1,2}) de (${reMes}) de (\\d{4})$`), (_, d, m, a) => `${d} de ${MESES_ES[MESES.indexOf(m)]} de ${a}`], [new RegExp(`^(${reMes}) de (\\d{4})$`), (_, m, a) => `${MESES_ES[MESES.indexOf(m)]} de ${a}`]],
};
const DIC = { en: [EN, [...EN_REGRAS, ...DATAS.en]], es: [ES, [...ES_REGRAS, ...DATAS.es]] };
const CHAVE = "clareira-idioma";
let atual = null;
export function idioma() {
  if (atual) return atual;
  let v = localStorage.getItem(CHAVE);
  if (!v) { const n = (navigator.languages?.[0] || navigator.language || "pt").toLowerCase(); v = n.startsWith("es") ? "es" : n.startsWith("en") ? "en" : "pt"; localStorage.setItem(CHAVE, v); } // 1ª vez: idioma do aparelho
  return (atual = ["pt", "en", "es"].includes(v) ? v : "pt");
}
// conteúdo das pessoas e textos que não se traduzem
const PULAR = "script,style,textarea,code,[translate=no],.post-t,.bio,.lp-leg,.bol .b,.texto-legal,.pf-nota,.prevcom-t,.com-t,.cl-fig,#clLegenda,#dqLeg,.quem b,.pf-dir h2,.cfg-eu b";
const ATRIBUTOS = ["placeholder", "aria-label", "title"];
const orig = new WeakMap(); // nó de texto → texto original em português

export function traduzir(txt, l = idioma()) {
  if (l === "pt" || !txt) return txt;
  const m = txt.match(/^(\s*)([\s\S]*?)(\s*)$/); const meio = m[2]; if (!meio || !/\p{L}/u.test(meio)) return txt;
  const [dic, regras] = DIC[l]; let r = dic[meio];
  if (r == null) { for (const [re, s] of regras) { if (re.test(meio)) { r = meio.replace(re, typeof s === "function" ? s : s); break; } } }
  if (r == null && /[.!?:]$/.test(meio) && dic[meio.slice(0, -1)] != null) r = dic[meio.slice(0, -1)] + meio.slice(-1);
  return r == null ? txt : m[1] + r + m[3];
}
export const t = (s) => traduzir(s);
function pular(el) { return !!el?.closest?.(PULAR); }
function noTexto(n, l) {
  if (!orig.has(n)) orig.set(n, n.nodeValue);
  const o = orig.get(n); const novo = traduzir(o, l); if (n.nodeValue !== novo) { n._i18n = true; n.nodeValue = novo; }
}
function elemento(el, l) {
  for (const a of ATRIBUTOS) {
    if (!el.hasAttribute(a)) continue; const k = "data-pt-" + a;
    if (!el.hasAttribute(k)) el.setAttribute(k, el.getAttribute(a));
    const novo = traduzir(el.getAttribute(k), l); if (el.getAttribute(a) !== novo) el.setAttribute(a, novo);
  }
}
export function traduzirArvore(raiz = document.body, l = idioma()) {
  if (!raiz) return;
  if (raiz.nodeType === 3) { if (!pular(raiz.parentElement)) noTexto(raiz, l); return; }
  if (raiz.nodeType !== 1 || pular(raiz)) return;
  elemento(raiz, l);
  const w = document.createTreeWalker(raiz, NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT, { acceptNode: (n) => (n.nodeType === 1 && pular(n) ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_ACCEPT) });
  let n; while ((n = w.nextNode())) { if (n.nodeType === 3) noTexto(n, l); else elemento(n, l); }
}
let obs = null;
function ligar() {
  if (obs || typeof MutationObserver === "undefined") return;
  obs = new MutationObserver((ms) => {
    if (idioma() === "pt") return;
    for (const m of ms) {
      if (m.type === "characterData") { const n = m.target; if (n._i18n) { n._i18n = false; continue; } if (!pular(n.parentElement)) { orig.set(n, n.nodeValue); noTexto(n, idioma()); } }
      else if (m.type === "attributes") { const el = m.target, a = m.attributeName; if (pular(el)) continue; const nv = el.getAttribute(a); const tr = traduzir(el.getAttribute("data-pt-" + a) || "", idioma());
        if (nv !== tr && nv != null) { el.setAttribute("data-pt-" + a, nv); const x = traduzir(nv); if (x !== nv) el.setAttribute(a, x); } }
      else m.addedNodes.forEach((n) => traduzirArvore(n));
    }
  });
  obs.observe(document.documentElement, { childList: true, subtree: true, characterData: true, attributes: true, attributeFilter: ATRIBUTOS });
}
export function definirIdioma(l) {
  atual = l; localStorage.setItem(CHAVE, l); document.documentElement.lang = l === "pt" ? "pt-BR" : l;
  traduzirArvore(document.body, l); document.title = traduzir("Clareira", l);
}
// confirm/prompt/alert também traduzidos
for (const f of ["confirm", "prompt", "alert"]) { const o = window[f]?.bind(window); if (o) window[f] = (msg, ...r) => o(traduzir(String(msg ?? "")), ...r.map((x) => (typeof x === "string" ? traduzir(x) : x))); }
document.documentElement.lang = idioma() === "pt" ? "pt-BR" : idioma();
ligar();
if (document.body) traduzirArvore(document.body); else addEventListener("DOMContentLoaded", () => traduzirArvore(document.body));
