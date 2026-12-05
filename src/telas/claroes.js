// Momentos: fotos, vídeos e áudios que ficam 24 horas no topo do Início.
import { api } from "../api/index.js";
import { trocar } from "../main.js";
import { $, $$, icon, av, esc, tempo, toast, folhaOpcoes, audioHTML } from "../ui.js";
import { denunciar } from "./seguranca.js";
import { lerMeta } from "./clarao-editor.js";

const REACOES = ["❤️", "😂", "😮", "😢", "👏", "🔥"];
const temMelhores = (g) => g.itens?.some((x) => x.publico === "melhores" && (!x.visto || g.autor.id === api.eu()?.id));
const primeiro = (n) => String(n || "").split(" ")[0];
const restam = (iso) => { const h = Math.max(0, Math.round((new Date(iso) - Date.now()) / 36e5)); return h <= 1 ? "some em menos de 1 h" : `some em ${h} h`; };

export function faixaClaroes(grupos) {
  const eu = api.eu(); const meu = grupos.find((g) => g.autor.id === eu.id); const outros = grupos.filter((g) => g.autor.id !== eu.id);
  return `<div class="faixa" aria-label="Momentos">
    <a class="it" href="${meu ? `#/clarao/${eu.id}` : "#/postar?destino=clarao&tipo=foto"}" data-clarao="eu">
      <span class="anel ${meu ? (temMelhores(meu) ? "melhores" : "") : "sem"}">${av(eu, 62)}</span>${meu ? "" : `<span class="mini-mais">${icon("plus")}</span>`}<span class="n">Seu Momento</span></a>
    ${outros.map((g) => `<a class="it" href="#/clarao/${g.autor.id}" data-clarao="${g.autor.id}"><span class="anel ${temMelhores(g) ? "melhores" : ""} ${g.novos ? "" : "visto"}">${av(g.autor, 62)}</span><span class="n">${esc(primeiro(g.autor.nome))}</span></a>`).join("")}
    <a class="it" href="#/grupos"><span class="anel sem"><span class="av" style="--s:62px;background:var(--card);color:var(--azul)">${icon("compass")}</span></span><span class="n">Grupos</span></a>
  </div>`;
}

export async function telaClarao({ autor }, q) {
  const grupos = await api.claroes(); const gi = grupos.findIndex((g) => g.autor.id === autor || g.autor.usuario === autor);
  if (gi < 0) { toast("Esse Momento já sumiu"); return { redirecionar: "#/inicio" }; }
  const g = grupos[gi], eu = api.eu(), meu = g.autor.id === eu.id;
  let i = q.i != null ? Math.min(+q.i, g.itens.length - 1) : Math.max(0, g.itens.findIndex((x) => !x.visto)); let timer = null, media = null, vez = 0;
  const html = `<div class="story" id="story">
    <div class="story-barras">${g.itens.map(() => `<i><b></b></i>`).join("")}</div>
    <div class="story-topo">${av(g.autor, 36)}<span class="meio"><b>${esc(g.autor.nome)}</b><small id="clTempo"></small></span><span class="selo-melhores" id="clMelhores" hidden>${icon("star")}Melhores amigos</span>
      <button class="ibtn liso" data-a="clMenu" aria-label="Mais opções">${icon("more")}</button><a class="ibtn liso" href="#/inicio" aria-label="Fechar" data-a="clFechar">${icon("close")}</a></div>
    <div class="story-midia" id="clMidia"></div>
    <button class="story-zona esq" data-a="clAnt" aria-label="Anterior"></button><button class="story-zona dir" data-a="clProx" aria-label="Próximo"></button>
    <div class="story-rodape"><div class="story-musica" id="clMusica" hidden></div><p id="clLegenda"></p>${meu ? `<button class="btn sm suave" data-a="clVistas" id="clVistas">${icon("eye")}<span>Ver quem visualizou e reagiu</span></button>`
      : `<div class="reacoes" id="clReacoes">${REACOES.map((e) => `<button data-a="clReagir" data-e="${e}" aria-label="Reagir com ${e}">${e}</button>`).join("")}</div>`}</div>
  </div>`;
  const sair = () => { const prox = grupos.slice(gi + 1).find((x) => x.novos && x.autor.id !== eu.id); trocar(prox ? `#/clarao/${prox.autor.id}` : "#/inicio"); };
  const mostrar = async () => {
    clearTimeout(timer); timer = null; media?.pause?.(); const it = g.itens[i]; const v = ++vez;
    $$(".story-barras i").forEach((b, k) => { const x = b.firstChild; x.style.transition = "none"; x.style.width = k < i ? "100%" : "0%"; });
    const meta = lerMeta(it.legenda); if (it.musica) meta.musica = it.musica; // coluna nova; Momentos antigos têm a música no fim da legenda
    $("#clTempo").textContent = `${tempo(it.criado_em)} · ${restam(it.expira_em)}`; $("#clMelhores").hidden = it.publico !== "melhores";
    $$("#clReacoes button").forEach((b) => b.classList.toggle("on", b.dataset.e === it._reagi)); $("#clLegenda").textContent = meta.legenda || "";
    const chip = $("#clMusica"); if (chip) { if (meta.musica) { chip.hidden = false; chip.innerHTML = `${icon("musica")}<span>${esc(meta.musica)}</span>`; } else { chip.hidden = true; chip.innerHTML = ""; } }
    const box = $("#clMidia");
    box.innerHTML = it.midia_tipo === "foto" ? `<img src="${esc(it.midia_url)}" alt="${esc(meta.legenda || "Momento")}">`
      : it.midia_tipo === "video" ? `<video src="${esc(it.midia_url)}" playsinline autoplay></video>`
      : `<div class="story-audio">${icon("mic")}${audioHTML(it.midia_url)}</div>`;
    media = $("video", box) || null;
    const barra = $$(".story-barras i")[i].firstChild;
    const correr = (ms) => { if (v !== vez || timer) return; requestAnimationFrame(() => { barra.style.transition = `width ${ms}ms linear`; barra.style.width = "100%"; }); timer = setTimeout(proximo, ms); };
    if (media) { media.addEventListener("loadedmetadata", () => correr(Math.min(60000, (isFinite(media.duration) ? media.duration : 8) * 1000)), { once: true }); media.play?.().catch(() => {}); setTimeout(() => correr(8000), 2500); }
    else correr(it.midia_tipo === "audio" ? 12000 : 5000);
    if (!it.visto && !meu) { it.visto = true; api.verClarao(it.id).catch(() => {}); }
    if (meu) { const [vs, rs] = await Promise.all([api.vistasClarao(it.id).catch(() => []), api.reacoesClarao?.(it.id).catch(() => []) || []]); const b = $("#clVistas span");
      if (b && v === vez) b.textContent = `${vs.length === 1 ? "1 visualização" : `${vs.length} visualizações`}${rs.length ? ` · ${rs.length === 1 ? "1 reação" : `${rs.length} reações`}` : ""}`; }
  };
  const proximo = () => { if (i < g.itens.length - 1) { i++; mostrar(); } else sair(); };
  let acoesClarao;
  return { semBarra: true, html,
    depois: () => { document.body.classList.add("modo-story"); mostrar(); return () => { clearTimeout(timer); media?.pause?.(); $$(".audio").forEach((a) => a._a?.pause()); document.body.classList.remove("modo-story"); }; },
    acoes: acoesClarao = {
      clProx: () => proximo(),
      clAnt: () => { if (i > 0) { i--; mostrar(); } else mostrar(); },
      clFechar: () => trocar("#/inicio"),
      clVistas: async () => {
        clearTimeout(timer); media?.pause?.(); const id = g.itens[i].id;
        const [vs, rs] = await Promise.all([api.vistasClarao(id), api.reacoesClarao ? api.reacoesClarao(id).catch(() => []) : []]);
        const reacao = new Map(rs.map((r) => [r.id, r.emoji]));
        const lista = [...vs.map((p) => ({ ...p, emoji: reacao.get(p.id) })), ...rs.filter((r) => !vs.some((p) => p.id === r.id))].sort((a, b) => (!!b.emoji) - (!!a.emoji));
        folhaOpcoes(lista.length ? `Visto por ${vs.length}${rs.length ? ` · ${rs.length} ${rs.length === 1 ? "reação" : "reações"}` : ""}` : "Ninguém viu ainda",
          lista.length ? lista.map((p) => ({ ic: p.emoji ? "heart" : "eye", t: `${p.nome}${p.emoji ? `  ${p.emoji}` : ""}`, d: `@${p.usuario}${p.visto_em ? ` · ${tempo(p.visto_em)}` : ""}`, f: () => (location.hash = `#/perfil/${p.usuario || p.id}`) })) : [{ ic: "eye", t: "Quando alguém ver, aparece aqui", f: () => mostrar() }]);
      },
      clReagir: async (el) => { const it = g.itens[i]; try { await api.reagirClarao(it.id, el.dataset.e); it._reagi = el.dataset.e; $$("#clReacoes button").forEach((b) => b.classList.toggle("on", b === el)); toast(`Reação enviada ${el.dataset.e}`); } catch (e) { toast(e.message); } },
      clMenu: () => {
        clearTimeout(timer); media?.pause?.(); const it = g.itens[i];
        folhaOpcoes("Momento", meu ? [
          { ic: "plus", t: "Novo Momento", d: "Foto, vídeo ou áudio", f: () => (location.hash = "#/postar?destino=clarao&tipo=foto") },
          { ic: "star", t: "Guardar nos destaques", d: "Fica no seu perfil depois das 24 h", f: async () => { const { escolherDestaque } = await import("./perfil.js"); await escolherDestaque(it.id, await api.destaques(eu.id)); } },
          { ic: "eye", t: "Ver quem visualizou e reagiu", f: () => acoesClarao.clVistas() },
          { ic: "trash", t: "Apagar este Momento", d: "Some na hora para todo mundo", f: async () => { if (!confirm("Apagar este Momento?")) return mostrar(); await api.apagarClarao(it.id); toast("Momento apagado"); g.itens.splice(i, 1); if (!g.itens.length) return trocar("#/inicio"); i = Math.min(i, g.itens.length - 1); $(".story-barras").innerHTML = g.itens.map(() => "<i><b></b></i>").join(""); mostrar(); } },
          { ic: "play", t: "Continuar", f: () => mostrar() },
        ] : [
          { ic: "flag", t: "Denunciar Momento", d: "A moderação vai analisar", f: () => denunciar("clarao", it.id) },
          { ic: "user", t: `Ver perfil de ${primeiro(g.autor.nome)}`, f: () => (location.hash = `#/perfil/${g.autor.usuario || g.autor.id}`) },
          { ic: "play", t: "Continuar", f: () => mostrar() },
        ]);
      },
    } };
}
