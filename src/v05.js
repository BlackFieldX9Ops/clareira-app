// v0.5: selo de verificado, escolher cidade (IBGE), escopo Minha cidade · Região · Brasil, enquetes e texto do áudio.
import "./v05.css";
import { api } from "./api/index.js";
import { $, $$, icon, esc, toast } from "./ui.js";
import { buscarCidades, cidadePorId, rotuloCidade, nomeRegiao } from "./cidades.js";
import { DURACOES_ENQUETE } from "./api/regras.js";

// ---------- selo de verificado (só a moderação dá) ----------
export const selo = (p) => (p?.verificado ? `<span class="selo" role="img" aria-label="Perfil verificado" title="Perfil verificado"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 1.8l2.6 1.9 3.2-.2 1 3.1 2.6 1.9-1 3.1 1 3.1-2.6 1.9-1 3.1-3.2-.2L12 22.2l-2.6-1.9-3.2.2-1-3.1-2.6-1.9 1-3.1-1-3.1 2.6-1.9 1-3.1 3.2.2z" fill="currentColor"/><path d="M8 12.3l2.7 2.7L16.2 9.5" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg></span>` : "");
export const nomeComSelo = (p) => `${esc(p?.nome)}${selo(p)}`;

// ---------- escolher cidade ----------
// devolve a cidade ({id, nome, uf...}), null se escolheu "não marcar cidade", ou undefined se cancelou
export function escolherCidade({ titulo = "Sua cidade", nenhuma = null } = {}) {
  return new Promise((resolver) => {
    document.getElementById("veuCidade")?.remove();
    const v = document.createElement("div"); v.className = "veu veu-cidade"; v.id = "veuCidade";
    v.innerHTML = `<div class="folha-opcoes folha-cidade" role="dialog" aria-label="${esc(titulo)}"><div class="pega"></div><h3>${esc(titulo)}</h3>
      <div class="busca-cidade">${icon("search")}<input class="entrada" id="buscaCidade" type="search" placeholder="Digite a cidade (ex.: Recife ou Olinda PE)" autocomplete="off" aria-label="Buscar cidade"></div>
      ${nenhuma ? `<button class="opc" data-nenhuma><span class="ic">${icon("close")}</span><span><b>${esc(nenhuma)}</b></span></button>` : ""}
      <div id="listaCidades" class="lista-cidades" role="listbox"><p class="dica pad">Comece a digitar. São os 5.571 municípios do IBGE.</p></div></div>`;
    const fim = (r) => { v.remove(); resolver(r); };
    let achadas = [], seq = 0;
    v.addEventListener("click", (e) => {
      if (e.target === v) return fim(undefined);
      if (e.target.closest("[data-nenhuma]")) return fim(null);
      const b = e.target.closest("[data-cid]"); if (b) fim(achadas.find((c) => c.id === +b.dataset.cid));
    });
    document.body.appendChild(v);
    const inp = $("#buscaCidade", v); setTimeout(() => inp.focus(), 50);
    inp.addEventListener("input", async () => {
      const n = ++seq; const t = inp.value;
      try { const l = await buscarCidades(t); if (n !== seq) return; achadas = l;
        $("#listaCidades", v).innerHTML = t.trim() ? (l.map((c) => `<button class="opc" role="option" data-cid="${c.id}"><span class="ic">${icon("pin")}</span><span><b>${esc(c.nome)}</b><small>${esc(c.uf)}</small></span></button>`).join("") || `<p class="dica pad">Nenhuma cidade com esse nome.</p>`) : `<p class="dica pad">Comece a digitar. São os 5.571 municípios do IBGE.</p>`;
      } catch (e) { $("#listaCidades", v).innerHTML = `<p class="dica pad">${esc(e.message)}</p>`; }
    });
  });
}

// campo de formulário: <div data-campo-cidade> com um <input type=hidden name=cidade_id>
export const campoCidadeHTML = ({ id = null, rotulo = "Cidade", vazio = "Escolher cidade", nenhuma = null, nome = "cidade_id" } = {}) =>
  `<div class="campo-cidade" data-campo-cidade data-nenhuma="${esc(nenhuma || "")}" data-vazio="${esc(vazio)}"><span class="rot">${esc(rotulo)}</span>
    <button type="button" class="entrada cidade-btn" data-a="campoCidade">${icon("pin")}<span data-cidade-nome>${esc(vazio)}</span>${icon("chevright")}</button>
    <input type="hidden" name="${esc(nome)}" value="${id || ""}"></div>`;
// preenche os nomes depois que a lista carrega
export async function preencherCampos(raiz = document) {
  for (const c of $$("[data-campo-cidade]", raiz)) { const id = c.querySelector("input").value; const cid = id ? await cidadePorId(id).catch(() => null) : null; c.querySelector("[data-cidade-nome]").textContent = cid ? rotuloCidade(cid) : c.dataset.vazio; }
}

// ---------- escopo do Início ----------
const CH_ESC = "clareira-escopo";
export const ESCOPOS = [["cidade", "Minha cidade"], ["regiao", "Região"], ["brasil", "Brasil"]];
export const escopoSalvo = () => localStorage.getItem(CH_ESC) || "cidade";
export async function carregarEscopo() { try { const c = (await api.meusDados()).config || {}; if (c.cidade_escopo) localStorage.setItem(CH_ESC, c.cidade_escopo); } catch { /* sem rede: usa o do aparelho */ } return escopoSalvo(); }
export async function salvarEscopo(e) { localStorage.setItem(CH_ESC, e); try { await api.salvarConfig({ cidade_escopo: e }); } catch { /* fica no aparelho */ } }
export async function cabecalhoCidade(escopo) {
  const eu = api.eu(); const c = eu?.cidade_id ? await cidadePorId(eu.cidade_id).catch(() => null) : null;
  const seg = `<div class="seg seg-escopo" role="radiogroup" aria-label="Alcance">${ESCOPOS.map(([k, l]) => `<button role="radio" class="${escopo === k ? "on" : ""}" aria-checked="${escopo === k}" data-a="escopo" data-k="${k}">${l}</button>`).join("")}</div>`;
  if (!c && escopo !== "brasil") return `<div class="pad">${seg}</div><div class="cartao cidade-convite"><div class="linha">${icon("pin")}<span class="meio"><b>Escolha sua cidade</b><small>Para ver os posts e Encontros de quem está perto de você</small></span><button class="btn sm" data-a="minhaCidade">Escolher</button></div></div>`;
  const sub = escopo === "cidade" ? rotuloCidade(c) : escopo === "regiao" ? `Região de ${await nomeRegiao(c.id)} (IBGE)` : "Posts marcados com cidade, do Brasil todo";
  return `<div class="pad">${seg}<p class="dica escopo-sub">${icon("pin")}${esc(sub)}${c ? ` · <a href="#" data-a="minhaCidade">trocar cidade</a>` : ""}</p></div>`;
}
export async function trocarMinhaCidade() {
  const c = await escolherCidade({ titulo: "Sua cidade", nenhuma: api.eu()?.cidade_id ? "Tirar a cidade do perfil" : null }); if (c === undefined) return false;
  const eu = api.eu(); await api.atualizarPerfil({ nome: eu.nome, usuario: eu.usuario, bio: eu.bio, cidadeId: c ? c.id : null });
  toast(c ? `Cidade: ${rotuloCidade(c)}` : "Cidade tirada do perfil"); return true;
}

// ---------- enquetes ----------
const restante = (iso) => { const m = Math.round((new Date(iso) - Date.now()) / 60000); if (m <= 0) return "encerrada"; if (m < 60) return `encerra em ${m} min`; if (m < 1440) return `encerra em ${Math.round(m / 60)} h`; const d = Math.round(m / 1440); return `encerra em ${d} ${d === 1 ? "dia" : "dias"}`; };
export function enqueteHTML(postId, e) {
  if (!e) return "";
  const aberta = new Date(e.fecha_em) > new Date(), votei = e.meu !== null && e.meu !== undefined, mostra = votei || !aberta;
  const total = e.total || 0;
  return `<div class="enquete" data-enquete="${postId}">${e.opcoes.map((o, i) => {
    const pct = total ? Math.round((e.votos[i] || 0) * 100 / total) : 0;
    return mostra ? `<div class="enq-op res ${e.meu === i ? "minha" : ""}"><i style="width:${pct}%"></i><span>${esc(o)}${e.meu === i ? icon("check") : ""}</span><b>${pct}%</b></div>`
      : `<button class="enq-op" data-a="votar" data-id="${postId}" data-i="${i}">${esc(o)}</button>`; }).join("")}
    <small class="enq-rod">${total === 1 ? "1 voto" : `${total} votos`} · ${restante(e.fecha_em)}${!mostra ? " · os resultados aparecem depois do seu voto" : ""}</small></div>`;
}
export const campoEnqueteHTML = () => `<div class="campo-enquete" id="campoEnquete">
  <div id="enqOps">${[1, 2].map((n) => `<input class="entrada" name="enq_op" maxlength="80" placeholder="Opção ${n}" aria-label="Opção ${n}">`).join("")}</div>
  <button type="button" class="btn sm suave" data-a="enqMais">${icon("plus")}Adicionar opção</button>
  <label class="rot" for="enqHoras">Fica aberta por</label>
  <select class="entrada" id="enqHoras" name="enq_horas">${DURACOES_ENQUETE.map(([h, l]) => `<option value="${h}" ${h === 24 ? "selected" : ""}>${l}</option>`).join("")}</select>
  <p class="dica">Cada pessoa vota uma vez. O voto é secreto: ninguém vê quem votou em quê.</p></div>`;
export const lerEnquete = (f) => ({ opcoes: [...f.querySelectorAll("[name=enq_op]")].map((i) => i.value.trim()).filter(Boolean), horas: +f.querySelector("[name=enq_horas]").value });

// ---------- texto do áudio ----------
// Navegadores com reconhecimento de voz (Chrome/Edge) escrevem o texto ENQUANTO você grava.
// Um arquivo de áudio pronto não dá para transcrever no navegador; para isso existe a opção de servidor (Edge Function "transcrever").
const RV = typeof window !== "undefined" ? (window.SpeechRecognition || window.webkitSpeechRecognition) : null;
export const ditadoDisponivel = () => !!RV && localStorage.getItem("clareira-ditado") !== "0";
export function criarDitado() {
  if (!ditadoDisponivel()) return null;
  let r, final = "", parcial = "", ligado = false;
  return {
    iniciar() {
      try { r = new RV(); r.lang = "pt-BR"; r.continuous = true; r.interimResults = true; ligado = true;
        r.onresult = (e) => { parcial = ""; for (let i = e.resultIndex; i < e.results.length; i++) { const t = e.results[i][0].transcript; if (e.results[i].isFinal) final += (final ? " " : "") + t.trim(); else parcial += t; } };
        r.onend = () => { if (ligado) try { r.start(); } catch { /* acabou */ } }; // o Chrome para sozinho depois de um silêncio
        r.onerror = (e) => { if (e.error === "not-allowed" || e.error === "service-not-allowed" || e.error === "audio-capture") ligado = false; };
        r.start(); } catch { ligado = false; }
    },
    parar() { ligado = false; try { r?.stop(); } catch { /* já parou */ } const t = (final + (parcial ? " " + parcial : "")).trim(); return t ? t[0].toUpperCase() + t.slice(1) : ""; },
    cancelar() { ligado = false; try { r?.abort(); } catch { /* já parou */ } },
  };
}
export function botaoTextoHTML(tipo, item, souAutor = false) {
  if (!(item?.midia_tipo === "audio" || (tipo === "post" && item?.midia_tipo === "video"))) return "";
  if (item.transcricao) return `<div class="texto-audio"><button class="ver-texto" data-a="verTexto" aria-expanded="false">${icon("edit")}Ver texto</button><p hidden>${esc(item.transcricao)}</p></div>`;
  if (api.transcricaoServidor && souAutor) return `<div class="texto-audio"><button class="ver-texto" data-a="transcrever" data-tipo="${tipo}" data-id="${item.id}">${icon("edit")}Transcrever</button></div>`;
  return "";
}

// ---------- ações globais ----------
export const acoes = {
  campoCidade: async (el) => {
    const box = el.closest("[data-campo-cidade]"); const c = await escolherCidade({ titulo: box.querySelector(".rot").textContent, nenhuma: box.dataset.nenhuma || null }); if (c === undefined) return;
    box.querySelector("input").value = c ? c.id : ""; box.querySelector("[data-cidade-nome]").textContent = c ? rotuloCidade(c) : (box.dataset.nenhuma || box.dataset.vazio);
    box.dispatchEvent(new Event("change", { bubbles: true }));
  },
  votar: async (el) => {
    const box = el.closest("[data-enquete]"); $$("button", box).forEach((b) => (b.disabled = true));
    try { const e = await api.votar(el.dataset.id, +el.dataset.i); box.outerHTML = enqueteHTML(el.dataset.id, e); }
    catch (err) { $$("button", box).forEach((b) => (b.disabled = false)); throw err; }
  },
  verTexto: (el) => { const p = el.nextElementSibling; p.hidden = !p.hidden; el.setAttribute("aria-expanded", !p.hidden); el.lastChild.textContent = p.hidden ? "Ver texto" : "Esconder texto"; },
  transcrever: async (el) => {
    el.disabled = true; el.lastChild.textContent = "Transcrevendo…";
    try { const t = await api.transcreverNoServidor(el.dataset.tipo, el.dataset.id); if (!t) throw new Error("Não deu para entender o áudio.");
      el.parentElement.outerHTML = `<div class="texto-audio"><button class="ver-texto" data-a="verTexto" aria-expanded="true">${icon("edit")}Esconder texto</button><p>${esc(t)}</p></div>`; }
    catch (e) { el.disabled = false; el.lastChild.textContent = "Transcrever"; throw e; }
  },
  enqMais: () => { const box = $("#enqOps"); const n = box.children.length; if (n >= 4) return; box.insertAdjacentHTML("beforeend", `<input class="entrada" name="enq_op" maxlength="80" placeholder="Opção ${n + 1}" aria-label="Opção ${n + 1}">`); box.lastElementChild.focus(); if (n + 1 >= 4) $("[data-a=enqMais]").hidden = true; },
};

// nomes das cidades nos cartões (<span data-cid-tag="código">): preenchidos quando a lista de cidades carrega
let _fila = null;
function preencherTags() {
  _fila = null; const els = $$("[data-cid-tag]:not([data-ok])"); if (!els.length) return;
  import("./cidades.js").then(({ carregarCidades }) => carregarCidades()).then(({ porId }) => {
    for (const el of els) { const c = porId.get(+el.dataset.cidTag); el.dataset.ok = 1; if (c) { el.innerHTML = "semIcone" in el.dataset ? esc(rotuloCidade(c)) : `${icon("pin")}${esc(c.nome)}`; el.title = rotuloCidade(c); } }
  }).catch(() => {});
}
if (typeof MutationObserver !== "undefined") new MutationObserver(() => { _fila ||= setTimeout(preencherTags, 30); }).observe(document.documentElement, { childList: true, subtree: true });
