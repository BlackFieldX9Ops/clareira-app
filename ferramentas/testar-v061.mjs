// Testa a v0.6.1: abas do perfil só trocam a área de baixo; telas do perfil guardadas ao voltar; "+" abre direto; sem rotação; abertura sem espera fixa.
// Uso: node ferramentas/testar-v061.mjs <url-do-app> [pasta-prints]  — só com build de demonstração.
import { abrirChrome, sleep } from "./cdp.mjs";
import fs from "node:fs";
const URL0 = process.argv[2] || "http://127.0.0.1:4173/"; const PR = process.argv[3] || "/tmp/clareira-v061-prints"; fs.mkdirSync(PR, { recursive: true });
let falhas = 0; const ok = (n, c) => { console.log(c ? "  ✓" : "  ✗", n); if (!c) falhas++; };
const chrome = await abrirChrome(); let A;
try {
  A = await chrome.novaAba("A"); await A.tema("light");
  await A.s("Page.addScriptToEvaluateOnNewDocument", { source: "window.addEventListener('error',e=>{(window.__erros=window.__erros||[]).push(String(e.message))})" });
  await A.ir(URL0);
  const real = await A.ev("(async()=>{for(const s of document.querySelectorAll('script[src]')){const t=await (await fetch(s.src)).text();if(/https:\\/\\/[a-z0-9]+\\.supabase\\.co/.test(t))return true}return false})()");
  if (real) { console.error("PARADO: build aponta para um Supabase de verdade."); chrome.fechar(); process.exit(3); }
  // ---- abertura: sem espera fixa
  await A.esperar("location.hash==='#/boas-vindas'", 10000);
  const ms1 = await A.ev("window.__msSplash");
  ok(`abertura sai quando o app está pronto (${ms1} ms desde o início da página, sem espera fixa)`, typeof ms1 === "number" && ms1 < 1500);
  ok("abertura não deixa a tela em branco (some do DOM)", await A.esperar("!document.getElementById('splash')", 3000));
  // ---- entra como Nina
  await A.ev("location.hash='#/entrar'"); await sleep(600); await A.digitar("[name=email]", "nina@demo.clareira"); await A.digitar("[name=senha]", "demo123"); await A.tocarEm("form[data-a=entrar] button[type=submit]");
  await A.esperar("location.hash==='#/inicio'", 10000);
  const ms2 = await A.ev("(()=>{const t=performance.now();return 0})()");
  // recarregar já logada: mede a abertura
  await A.ir(URL0 + "#/inicio", 100); await A.esperar("typeof window.__msSplash==='number'", 8000);
  const ms3 = await A.ev("window.__msSplash"); ok(`reabrir logada: abertura em ${ms3} ms`, ms3 < 2000);

  // ---- perfil e abas
  await A.ev("location.hash='#/perfil'"); await A.esperar("!!document.querySelector('.abas-pf')", 8000); await sleep(600);
  await A.ev("window.__h=document.querySelector('.topo-perfil'); window.__sec=document.querySelector('section.pf'); window.__tabs=document.querySelector('.abas-pf'); window.__rem=0; new MutationObserver(ms=>ms.forEach(m=>m.removedNodes.forEach(n=>{if(n===window.__h||n===window.__sec||n===window.__tabs)window.__rem++}))).observe(document.querySelector('#tela'),{childList:true,subtree:true}); document.body.style.minHeight='2400px'; scrollTo(0,160)");
  await sleep(300); const y0 = await A.ev("scrollY");
  ok("perfil tem 6 abas", await A.ev("document.querySelectorAll('.abas-pf a').length===6"));
  const antes = await A.ev("document.querySelector('#pfConteudo').innerHTML.length");
  await A.ev("document.querySelector('.abas-pf a:nth-child(2)').click()"); await sleep(700);
  ok("aba Lampejos fica ativa", await A.ev("document.querySelector('.abas-pf a:nth-child(2)').classList.contains('on') && !document.querySelector('.abas-pf a:nth-child(1)').classList.contains('on')"));
  ok("topo, cabeçalho e fileira de abas são os MESMOS elementos (nada foi refeito)", await A.ev("document.querySelector('.topo-perfil')===window.__h && document.querySelector('section.pf')===window.__sec && document.querySelector('.abas-pf')===window.__tabs && window.__rem===0"));
  ok("só a área de baixo mudou", await A.ev(`document.querySelector('#pfConteudo').innerHTML.length!==${antes}`));
  ok("rolagem mantida ao trocar de aba", Math.abs((await A.ev("scrollY")) - y0) <= 2);
  ok("endereço guarda a aba sem refazer a tela", await A.ev("location.hash==='#/perfil?aba=lampejos' || location.hash.endsWith('?aba=lampejos')"));
  for (const n of [3, 4, 5, 6, 1]) { await A.tocarEm(`.abas-pf a:nth-child(${n})`); await sleep(350); }
  ok("trocar por todas as abas e voltar: topo continua o mesmo", await A.ev("document.querySelector('.topo-perfil')===window.__h && window.__rem===0 && document.querySelector('.abas-pf a:nth-child(1)').classList.contains('on')"));
  ok("aba Sobre mostra o perfil profissional (só a área de baixo)", await (async () => { await A.tocarEm(".abas-pf a:nth-child(5)"); await sleep(500); return A.ev("!!document.querySelector('#pfConteudo .sobre-pf, #pfConteudo .vazio, #pfConteudo section')") && A.ev("document.querySelector('.topo-perfil')===window.__h"); })());
  await A.tocarEm(".abas-pf a:nth-child(2)"); await sleep(500);
  await A.print(`${PR}/01-perfil-aba-lampejos.png`);

  // ---- atalhos do topo: abrem e voltam sem refazer o perfil
  const contaPerfil = "window.__np=(window.__np||0)";
  const voltaEConfere = async (nome, abrir, hashEsperado) => {
    await A.ev("scrollTo(0,160)"); await sleep(150); const yy = await A.ev("scrollY");
    await abrir(); const abriu = await A.esperar(`location.hash.startsWith(${JSON.stringify(hashEsperado)})`, 6000); ok(`${nome}: abre ${hashEsperado}`, abriu); await sleep(500);
    await A.ev("history.back()"); await A.esperar("location.hash.startsWith('#/perfil')", 6000); await sleep(900);
    ok(`${nome}: volta com o mesmo topo, a mesma aba (Lampejos) e a rolagem`, await A.ev("document.querySelector('.topo-perfil')===window.__h && document.querySelector('.abas-pf a:nth-child(2)').classList.contains('on')") && Math.abs((await A.ev("scrollY")) - yy) <= 3);
  };
  await voltaEConfere("Editar perfil", () => A.ev("document.querySelector(\".pf-acoes a[href='#/editar-perfil']\").click()"), "#/editar-perfil");
  await voltaEConfere("sino", () => A.ev("document.querySelector(\".topo-perfil a[href='#/notificacoes']\").click()"), "#/notificacoes");
  await voltaEConfere("Seu painel", () => A.ev("document.querySelector(\".pf-painel[href='#/painel']\").click()"), "#/painel");
  await voltaEConfere("Ver tudo", () => A.ev("document.querySelector(\".sec-linha a[href='#/buscar']\").click()"), "#/buscar");
  await voltaEConfere("Compartilhar perfil", () => A.ev("document.querySelector('[data-a=compartilharPerfil]').click()"), "#/qr/");
  await A.ev("scrollTo(0,160)"); await sleep(150);
  // menu ☰ → Configurações
  await A.ev("document.querySelector('[data-a=menuPerfilProprio]').click()"); await sleep(400);
  ok("menu ☰ abre a folha sem mexer no perfil", await A.ev("!!document.querySelector('.folha-opcoes') && document.querySelector('.topo-perfil')===window.__h"));
  await A.print(`${PR}/02-menu.png`);
  await A.ev("[...document.querySelectorAll('.folha-opcoes .opc')].find(x=>x.innerText.includes('Configurações')).click()"); await A.esperar("location.hash==='#/ajustes'", 5000); await sleep(500);
  await A.ev("history.back()"); await A.esperar("location.hash.startsWith('#/perfil')", 5000); await sleep(800);
  ok("Configurações → voltar: perfil igual", await A.ev("document.querySelector('.topo-perfil')===window.__h && document.querySelector('.abas-pf a:nth-child(2)').classList.contains('on')"));
  // nome da conta ▾
  await A.ev("document.querySelector('[data-a=menuConta]').click()"); await sleep(300); ok("nome da conta ▾ abre a folha", await A.ev("!!document.querySelector('.folha-opcoes') && document.querySelector('.topo-perfil')===window.__h")); await A.ev("document.querySelector('#veu').click()");
  // + do topo e botão de adicionar pessoa
  await A.ev("document.querySelector('.topo-perfil [data-a=criar]').click()"); await sleep(300); ok("+ do topo abre Criar sem refazer o perfil", await A.ev("!!document.querySelector('.folha-opcoes') && document.querySelector('.topo-perfil')===window.__h")); await A.ev("document.querySelector('#veu').click()");
  
  // ---- + central
  await A.ev("window.__h=document.querySelector('.topo-perfil'); window.__rem=0");
  await A.ev("document.querySelector('.aba-mais').click()"); await sleep(120);
  ok("+ central abre a folha Criar direto, sem recarregar o perfil", await A.ev("!!document.querySelector('.folha-opcoes') && document.querySelector('.topo-perfil')===window.__h && window.__rem===0"));
  // sem rotação: amostra a animação da folha no meio
  const rot = await A.ev(`(()=>{const f=document.querySelector('.folha-opcoes');const an=f.getAnimations();const nomes=an.map(a=>a.animationName);let rotacionou=false;an.forEach(a=>{a.pause();for(const t of [0,50,100,150,199]){a.currentTime=t;const m=getComputedStyle(f).transform;if(m&&m!=='none'){const v=m.match(/matrix\\(([^)]+)\\)/);if(v){const [a1,b]=v[1].split(',').map(Number);if(Math.abs(b)>0.001||a1<0.99)rotacionou=true}}}});return {nomes,rotacionou}})()`);
  console.log("   animações da folha:", JSON.stringify(rot));
  ok("a folha de criar NÃO gira (só sobe)", !rot.rotacionou && rot.nomes.every((n) => n === "subir" || n === ""));
  await A.print(`${PR}/03-criar.png`);
  await A.ev("[...document.querySelectorAll('.folha-opcoes .opc')].find(x=>x.innerText.includes('Só texto')).click()");
  ok("Só texto abre o compositor", await A.esperar("location.hash.startsWith('#/postar') && !!document.querySelector('[name=legenda]')", 5000));
  ok("tela cheia não ficou girada (sem transform rotate em #tela/body)", await A.ev("['#tela','body','html','#barra'].every(s=>{const t=getComputedStyle(document.querySelector(s)).transform;return !t||t==='none'})"));
  await A.print(`${PR}/04-compositor.png`);
  await A.ev("history.back()"); await A.esperar("location.hash.startsWith('#/perfil')", 5000); await sleep(800);
  ok("voltar do compositor: perfil igual", await A.ev("document.querySelector('.topo-perfil')===window.__h"));
  // perfil de outra pessoa também guarda
  await A.ev("location.hash='#/perfil/teo'"); await A.esperar("!!document.querySelector('.abas-pf')", 6000); await sleep(400);
  await A.ev("window.__h2=document.querySelector('.topo-perfil')"); await A.tocarEm(".abas-pf a:nth-child(3)"); await sleep(500);
  await A.tocarEm(".pf-acoes [data-a=mensagem]"); await A.esperar("location.hash.startsWith('#/chat/')", 6000); await A.ev("history.back()"); await A.esperar("location.hash.startsWith('#/perfil/teo')", 5000); await sleep(700);
  ok("perfil do Teo: voltar da conversa mantém topo e aba", await A.ev("document.querySelector('.topo-perfil')===window.__h2 && document.querySelector('.abas-pf a:nth-child(3)').classList.contains('on')"));
  const e = await A.ev("window.__erros||[]"); ok("sem erros de JS", !e.length); if (e.length) console.log(e);
} catch (e) { console.error("ERRO:", e); falhas++; }
finally { chrome.fechar(); }
console.log(`falhas: ${falhas} | prints em ${PR}`); process.exit(falhas ? 1 : 0);
