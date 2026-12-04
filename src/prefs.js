// Preferências deste aparelho (Aparência, Toques, Câmera, Reprodução, Seu tempo). Ficam só no celular.
const CHAVE = "clareira-prefs";
const PADRAO = { cor: "azul", vibrar: true, toqueDuplo: true, grade: false, espelhar: true, hd: false, autoplay: true, semSom: true, economia: false, pausa: 0, sensivel: "desfocar" };
let cache = null;
export function prefs() { if (!cache) { try { cache = { ...PADRAO, ...JSON.parse(localStorage.getItem(CHAVE) || "{}") }; } catch { cache = { ...PADRAO }; } } return cache; }
export function pref(k) { return prefs()[k]; }
export function definirPref(k, v) { prefs()[k] = v; localStorage.setItem(CHAVE, JSON.stringify(cache)); dispatchEvent(new CustomEvent("clareira-pref", { detail: { k, v } })); }
// vídeos tocam sozinhos? (Economia de dados desliga)
export const autoplayLigado = () => pref("autoplay") && !pref("economia");
