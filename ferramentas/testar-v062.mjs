// Testa a v0.6.2: Início com "Para você" (posts públicos de qualquer pessoa) e "Seguindo"; mídia do post ponta a ponta
// com proporção natural (foto 1,91:1 a 4:5 · vídeo até 9:16, cover, botão de som); nomes simples (Momentos e Reels).
// Uso: node ferramentas/testar-v062.mjs <url-do-app> [pasta-prints]  — só com build de demonstração.
import { abrirChrome, sleep } from "./cdp.mjs";
import fs from "node:fs";
import { execFileSync } from "node:child_process";
const URL0 = process.argv[2] || "http://127.0.0.1:4173/"; const PR = process.argv[3] || "/tmp/clareira-v062-prints"; fs.mkdirSync(PR, { recursive: true });
let falhas = 0; const ok = (n, c) => { console.log(c ? "  ✓" : "  ✗", n); if (!c) falhas++; };
// mídias de teste com proporções extremas
const M = "/tmp/clareira-v062-midia"; fs.mkdirSync(M, { recursive: true });
const ff = (...a) => execFileSync("ffmpeg", ["-v", "error", "-y", ...a]);
if (!fs.existsSync(`${M}/larga.jpg`)) ff("-f", "lavfi", "-i", "color=c=0x1E6BFF:s=1920x600", "-frames:v", "1", `${M}/larga.jpg`);
if (!fs.existsSync(`${M}/alta.jpg`)) ff("-f", "lavfi", "-i", "color=c=0xF59E0B:s=600x1600", "-frames:v", "1", `${M}/alta.jpg`);
if (!fs.existsSync(`${M}/vertical.mp4`)) ff("-f", "lavfi", "-i", "testsrc=s=360x900:d=2:r=15", "-pix_fmt", "yuv420p", "-c:v", "libx264", `${M}/vertical.mp4`);
const PROIBIDO = "/\\b(Clar(ão|ões|on|ones)|Lampejos?|CLAR(ÃO|ÕES)|LAMPEJOS?)\\b/";
const textoTela = "(()=>{const t=[document.body.innerText];for(const e of document.querySelectorAll('[aria-label],[placeholder],[title]'))t.push(e.getAttribute('aria-label')||'',e.getAttribute('placeholder')||'',e.getAttribute('title')||'');t.push(document.title);return t.join(' \\n ')})()";
const chrome = await abrirChrome(); let A;
const entrar = async (email) => {
  await A.ev("location.hash='#/entrar'"); await A.esperar("!!document.querySelector('form[data-a=entrar]')", 8000);
  await A.digitar("[name=email]", email); await A.digitar("[name=senha]", "demo123"); await A.tocarEm("form[data-a=entrar] button[type=submit]");
  return A.esperar("location.hash==='#/inicio' && !!document.querySelector('.chips')", 10000);
};
const sair = async () => { await A.ev("location.hash='#/ajustes'"); await A.tocarEm("[data-a=sair]"); await sleep(500); const c = await A.ev("!!document.querySelector('.folha-opcoes, dialog[open]')"); if (c) await A.ev("[...document.querySelectorAll('.folha-opcoes .opc, dialog[open] button')].find(b=>/^Sair/.test(b.textContent.trim()))?.click()"); return A.esperar("location.hash==='#/boas-vindas' || location.hash==='#/entrar'", 6000); };
const publicar = async (tipo, arquivo, legenda) => {
  await A.ir(URL0 + `#/postar?tipo=${tipo}`, 900); if (arquivo) { await A.arquivo("#arq", arquivo); await A.esperar("!!document.querySelector('#previa img, #previa video')", 8000); }
  await A.digitar("[name=legenda]", legenda); await A.tocarEm("#btnPub");
  return A.esperar("location.hash.startsWith('#/post/')", 15000);
};
// proporção (altura/largura) da caixa da mídia e se ocupa a largura toda do post
const medir = (sel = ".post-m.mid") => A.ev(`(()=>{const b=document.querySelector(${JSON.stringify(sel)});if(!b)return null;const r=b.getBoundingClientRect(),p=b.closest('.post').getBoundingClientRect(),m=b.querySelector('img,video');return {r:r.height/r.width,cheia:Math.abs(r.width-p.width)<1.5,ar:b.dataset.ar==='1',fit:getComputedStyle(m).objectFit,mh:Math.abs(m.getBoundingClientRect().height-r.height)<1.5}})()`);
try {
  A = await chrome.novaAba("A"); await A.tema("light");
  await A.s("Page.addScriptToEvaluateOnNewDocument", { source: "window.confirm=()=>true;window.addEventListener('error',e=>{(window.__erros=window.__erros||[]).push(String(e.message))})" });
  await A.ir(URL0);
  const real = await A.ev("(async()=>{for(const s of document.querySelectorAll('script[src]')){const t=await (await fetch(s.src)).text();if(/https:\\/\\/[a-z0-9]+\\.supabase\\.co/.test(t))return true}return false})()");
  if (real) { console.error("PARADO: build aponta para um Supabase de verdade."); chrome.fechar(); process.exit(3); }
  await A.esperar("location.hash==='#/boas-vindas'", 10000);
  ok("boas-vindas sem nomes inventados", !(await A.ev(`${PROIBIDO}.test(${textoTela})`)));

  // ---------- Téo publica (a Lu e o Davi não seguem o Téo) ----------
  ok("entra como Téo", await entrar("teo@demo.clareira"));
  ok("Início abre em “Para você”", await A.ev("document.querySelector('.chips .chip.on')?.dataset.k==='paravoce'"));
  ok("chips: Para você · Seguindo · Minha cidade · Meus grupos", await A.ev("[...document.querySelectorAll('.chips .chip')].map(c=>c.textContent.trim()).join('|')==='Para você|Seguindo|Minha cidade|Meus grupos'"));
  ok("Téo publica foto larga (1920×600)", await publicar("foto", `${M}/larga.jpg`, "Panorama do Téo v062"));
  await A.esperar("document.querySelector('.post-m.mid')?.dataset.ar==='1'", 6000); let m = await medir();
  ok(`foto larga fica em 1,91:1 (alt/larg ${m?.r.toFixed(3)})`, m && Math.abs(m.r - 1 / 1.91) < 0.01);
  ok("foto ponta a ponta, preenchendo a caixa (cover, sem faixas)", m && m.cheia && m.fit === "cover" && m.mh);
  ok("Téo publica foto alta (600×1600)", await publicar("foto", `${M}/alta.jpg`, "Retrato do Téo v062"));
  await A.esperar("document.querySelector('.post-m.mid')?.dataset.ar==='1'", 6000); m = await medir();
  ok(`foto alta fica em 4:5 (alt/larg ${m?.r.toFixed(3)})`, m && Math.abs(m.r - 1.25) < 0.01 && m.cheia && m.fit === "cover");
  ok("Téo publica foto 4:5 normal (800×1000)", await publicar("foto", new URL("./foto-teste.jpg", import.meta.url).pathname, "Foto normal do Téo v062"));
  await A.esperar("document.querySelector('.post-m.mid')?.dataset.ar==='1'", 6000); m = await medir();
  ok(`foto 4:5 mantém a proporção natural (alt/larg ${m?.r.toFixed(3)})`, m && Math.abs(m.r - 1.25) < 0.01);
  ok("Téo publica vídeo bem alto (360×900)", await publicar("video", `${M}/vertical.mp4`, "Vídeo do Téo para todo mundo v062"));
  await A.esperar("document.querySelector('.post-m.vid')?.dataset.ar==='1'", 8000); m = await medir(".post-m.vid");
  ok(`vídeo vai até 9:16 (alt/larg ${m?.r.toFixed(3)})`, m && Math.abs(m.r - 16 / 9) < 0.01 && m.cheia && m.fit === "cover" && m.mh);
  const larg = await A.ev("document.querySelector('.post-m.vid').getBoundingClientRect().width");
  ok(`vídeo mais alto que a foto 4:5 (≈${Math.round(larg)}×${Math.round(larg * m.r)} px)`, m.r > 1.25);
  ok("vídeo sem controles do navegador, com botão de som embaixo à direita", await A.ev("(()=>{const b=document.querySelector('.post-m.vid'),v=b.querySelector('video'),s=b.querySelector('.pm-som');if(!s||v.controls)return false;const rb=b.getBoundingClientRect(),rs=s.getBoundingClientRect();return rs.right>rb.right-30&&rs.bottom>rb.bottom-30})()"));
  ok("vídeo começa sem som", await A.ev("document.querySelector('.post-m.vid video').muted===true && document.querySelector('.pm-som').getAttribute('aria-label')==='Ativar som'"));
  await A.ev("document.querySelector('.pm-som').click()"); await sleep(300);
  ok("botão de som liga o som (e troca o ícone)", await A.ev("document.querySelector('.post-m.vid video').muted===false && document.querySelector('.pm-som').getAttribute('aria-label')==='Tirar o som'"));
  await A.ev("document.querySelector('.pm-som').click()"); await sleep(200);
  ok("e desliga de novo", await A.ev("document.querySelector('.post-m.vid video').muted===true"));
  const pausado0 = await A.ev("document.querySelector('.post-m.vid video').paused");
  await A.ev("document.querySelector('.post-m.vid video').click()"); await sleep(500);
  ok("tocar no vídeo dá play/pausa", (await A.ev("document.querySelector('.post-m.vid video').paused")) !== pausado0);
  await A.print(`${PR}/01-video-post.png`);
  ok("Téo publica um texto público", await publicar("texto", null, "Texto público do Téo v062"));
  ok("sai da conta do Téo", await sair());

  // ---------- Davi (não segue ninguém) ----------
  ok("entra como Davi", await entrar("davi@demo.clareira"));
  await A.esperar("/v062/.test(document.querySelector('#lista')?.innerText||'')", 6000);
  const lista = () => A.ev("document.querySelector('#lista').innerText");
  let t = await lista();
  ok("Para você mostra o vídeo público de quem o Davi NÃO segue (o bug)", t.includes("Vídeo do Téo para todo mundo v062"));
  ok("Para você mostra as fotos e o texto públicos do Téo", t.includes("Panorama do Téo v062") && t.includes("Texto público do Téo v062"));
  ok("vídeo no Início também é ponta a ponta e alto", await A.esperar("[...document.querySelectorAll('#lista .post-m.vid')].some(b=>b.dataset.ar==='1' && Math.abs(b.getBoundingClientRect().height/b.getBoundingClientRect().width-16/9)<0.01)", 8000));
  ok("foto larga no Início em 1,91:1", await A.esperar("[...document.querySelectorAll('#lista .post-m.mid:not(.vid)')].some(b=>b.dataset.ar==='1' && Math.abs(b.getBoundingClientRect().height/b.getBoundingClientRect().width-1/1.91)<0.01)", 8000));
  await A.print(`${PR}/02-para-voce.png`);
  await A.tocarEm("[data-a=filtro][data-k=seguindo]"); await A.esperar("document.querySelector('.chips .chip.on')?.dataset.k==='seguindo'", 5000); await sleep(400);
  t = await lista();
  ok("Seguindo não mostra quem o Davi não segue", !t.includes("v062"));
  await A.ev("location.hash='#/perfil/teo'"); await A.esperar("!!document.querySelector('[data-a=seguir]')", 8000);
  await A.tocarEm("[data-a=seguir]"); await sleep(800);
  await A.ev("location.hash='#/inicio'"); await A.esperar("document.querySelector('.chips .chip.on')?.dataset.k==='seguindo'", 6000); await A.esperar("/v062/.test(document.querySelector('#lista')?.innerText||'')", 6000);
  ok("depois de seguir o Téo, aparece em Seguindo", (await lista()).includes("Texto público do Téo v062"));
  await A.tocarEm("[data-a=filtro][data-k=grupos]"); await sleep(600);
  ok("Meus grupos continua só com posts de grupo", await A.ev("[...document.querySelectorAll('#lista .post')].every(p=>!!p.querySelector('.grp'))"));
  await A.tocarEm("[data-a=filtro][data-k=paravoce]"); await sleep(600);

  // ---------- nomes simples em todas as telas, nos 3 idiomas ----------
  const telas = ["#/inicio", "#/lampejos", "#/perfil", "#/perfil?aba=lampejos", "#/configuracoes", "#/postar?tipo=foto", "#/postar?destino=clarao", "#/notificacoes", "#/ajustes", "#/reproducao", "#/privacidade", "#/ajuda"];
  for (const lingua of ["pt", "en", "es"]) {
    await A.ev(`localStorage.setItem('clareira-idioma','${lingua}')`); await A.ir(URL0 + "#/inicio", 900);
    const ruins = [];
    for (const h of telas) {
      await A.ev(`location.hash='${h}'`); await sleep(1100);
      if (await A.ev(`${PROIBIDO}.test(${textoTela})`)) ruins.push(h + ": " + (await A.ev(`(${textoTela}).match(${PROIBIDO})[0]`)));
    }
    await A.ev("location.hash='#/inicio'"); await sleep(800); await A.tocarEm(".aba-mais"); await sleep(500);
    if (await A.ev(`${PROIBIDO}.test(${textoTela})`)) ruins.push("+ (criar)");
    const esperado = lingua === "en" ? /Moment/ : /Momento/;
    const temNovo = esperado.test(await A.ev(textoTela)) && /Reel/.test(await A.ev(textoTela));
    ok(`${lingua}: nenhuma tela mostra “Clarão/Clarões/Lampejo”${ruins.length ? " → " + ruins.join(", ") : ""}`, !ruins.length);
    ok(`${lingua}: o “+” oferece ${lingua === "en" ? "Moment" : "Momento"} e Reel`, temNovo);
    if (lingua === "pt") await A.print(`${PR}/03-criar-nomes.png`);
    await A.ev("document.querySelector('#veu')?.click()"); await sleep(300);
  }
  await A.ev("localStorage.setItem('clareira-idioma','pt')");
  const erros = await A.ev("window.__erros||[]"); ok(`sem erros de JavaScript${erros.length ? ": " + erros.join(" | ") : ""}`, !erros.length);
} catch (e) { console.error(e); falhas++; }
chrome.fechar();
console.log(`\nfalhas: ${falhas} | prints em ${PR}`); process.exit(falhas ? 1 : 0);
