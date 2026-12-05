// Testes da frente visual (Ajustes agrupados e editor de Momento). Uso: node ferramentas/testar-visual.mjs <url> [pasta-prints]
import { abrirChrome, sleep } from "./cdp.mjs";
import fs from "node:fs"; import path from "node:path";
const aqui = path.dirname(new URL(import.meta.url).pathname);
const F = (n) => path.join(aqui, n);
const URL0 = process.argv[2] || "http://127.0.0.1:4180/";
const PR = process.argv[3] || "/workspace/clareira/prints-v05-visual";
fs.mkdirSync(PR, { recursive: true });
let falhas = 0; const ok = (n, c) => { console.log(c ? "  ✓" : "  ✗", n); if (!c) falhas++; };

const chrome = await abrirChrome();
try {
  const A = await chrome.novaAba("A"); await A.tema("light");
  const tSplash = Date.now(); await A.ir(URL0, 400);
  ok("abertura sem espera fixa (v0.6.1): some em menos de 2 s", (await A.esperar("!document.getElementById('splash')", 2000)) && Date.now() - tSplash < 2000);
  ok("abertura já saiu depois do fade", await A.ev("!document.getElementById('splash')"));
  const real = await A.ev("(async()=>{for(const s of document.querySelectorAll('script[src]')){const t=await (await fetch(s.src)).text();if(/https:\\/\\/[a-z0-9]+\\.supabase\\.co/.test(t))return true}return false})()");
  if (real) { console.error("PARADO: este build aponta para um Supabase de verdade."); chrome.fechar(); process.exit(3); }
  await A.esperar("location.hash==='#/boas-vindas'");
  await A.tocarEm('a[href="#/entrar"]'); await A.esperar("!!document.querySelector('form[data-a=entrar]')");
  await A.digitar("[name=email]", "nina@demo.clareira"); await A.digitar("[name=senha]", "demo123");
  await A.tocarEm("form[data-a=entrar] button[type=submit]");
  ok("entra como Nina no modo demonstração", await A.esperar("location.hash==='#/inicio' && !!document.querySelector('.barra:not(.oculta)')", 12000));

  await A.ir(URL0 + "#/ajustes", 1200);
  ok("busca de ajustes aparece no topo", await A.ev("!!document.querySelector('#ajBusca')"));
  ok("seções agrupadas (Sua conta, Quem pode ver, O que você vê, Como você usa, Mais info, Entrar)", await A.ev("['Sua conta','Quem pode ver','O que você vê','Como você usa','Mais info','Entrar'].every(s=>[...document.querySelectorAll('.aj-sec h2')].some(h=>h.textContent.trim()===s))"));
  ok("atalhos da tela principal (senha, aparência, bloqueados, sair)", await A.ev("!!document.querySelector('a[href=\"#/senha-seguranca\"]') && !!document.querySelector('a[href=\"#/aparencia\"]') && !!document.querySelector('a[href=\"#/bloqueados\"]') && !!document.querySelector('[data-a=sair]')"));
  await A.print(`${PR}/01-ajustes-claro.png`);

  await A.digitar("#ajBusca", "senha"); await sleep(300);
  ok("busca por “senha” esconde outras seções e mantém Senha e segurança", await A.ev("document.querySelector('a[href=\"#/senha-seguranca\"]') && !document.querySelector('a[href=\"#/senha-seguranca\"]').hidden && document.querySelector('.aj-bloco:not([hidden])') && [...document.querySelectorAll('.aj-bloco')].filter(b=>!b.hidden).length < [...document.querySelectorAll('.aj-bloco')].length"));
  await A.print(`${PR}/02-ajustes-busca.png`);
  await A.ev("document.querySelector('#ajBusca').value=''; document.querySelector('#ajBusca').dispatchEvent(new Event('input',{bubbles:true}))");

  await A.ir(URL0 + "#/aparencia", 900); await A.tocarEm("[data-a=tema][data-v=escuro]");
  ok("tema escuro aplica o fundo #0F1626", await A.esperar("getComputedStyle(document.body).backgroundColor==='rgb(15, 22, 38)'"));
  await A.print(`${PR}/03-ajustes-escuro.png`);
  await A.tocarEm("[data-a=tema][data-v=claro]");
  ok("tema claro volta", await A.esperar("getComputedStyle(document.body).backgroundColor==='rgb(244, 247, 253)'"));

  await A.ir(URL0 + "#/ajustes", 900); await A.tocarEm('a[href="#/privacidade"]');
  ok("Privacidade abre com seta de voltar e opções de mensagem (antes em Conversas)", await A.esperar("location.hash==='#/privacidade' && !!document.querySelector('.topo [data-voltar]') && !!document.querySelector('[data-a=opcao][data-k=quem_mensagem]')"));
  await A.print(`${PR}/04-ajustes-privacidade.png`);
  await A.tocarEm(".topo [data-voltar]");
  ok("seta de Privacidade volta para Configurações", await A.esperar("location.hash==='#/ajustes'"));

  await A.tocarEm('a[href="#/ajustes-dados"]');
  ok("Armazenamento abre com seta e botão de limpar cache", await A.esperar("location.hash==='#/ajustes-dados' && !!document.querySelector('.topo [data-voltar]') && !!document.querySelector('[data-a=limparCache]')"));
  await A.print(`${PR}/05-ajustes-dados.png`);
  await A.tocarEm(".topo [data-voltar]");
  ok("seta de Armazenamento volta para Ajustes", await A.esperar("location.hash==='#/ajustes'"));

  // ---------- editor de Momento ----------
  await A.ir(URL0 + "#/postar?destino=clarao&tipo=foto", 1000);
  await A.arquivo("#arq", F("foto-teste.jpg"));
  ok("prévia do Momento mostra a foto e as ferramentas de figurinha/música", await A.esperar("!!document.querySelector('#previa img') && !!document.querySelector('#clPalco') && !!document.querySelector('[data-a=clPainel][data-k=fig]') && !!document.querySelector('[data-a=clPainel][data-k=musica]')"));
  await A.print(`${PR}/06-clarao-editor.png`);

  await A.tocarEm("[data-a=clPainel][data-k=fig]");
  ok("painel de figurinhas abre a grade de emojis", await A.esperar("!!document.querySelector('.cl-emojis button')"));
  await A.print(`${PR}/07-clarao-emojis.png`);
  await A.tocarEm(".cl-emojis button");
  ok("emoji vira figurinha no palco", await A.esperar("document.querySelectorAll('#clFigs .cl-fig').length===1"));

  await A.tocarEm("[data-a=clAba][data-k=hora]");
  ok("aba Hora mostra relógio e data", await A.esperar("document.querySelectorAll('[data-a=clAdd][data-tipo=hora]').length===2"));
  await A.tocarEm("[data-a=clAdd][data-tipo=hora]");
  ok("figurinha de hora entra no palco", await A.esperar("document.querySelectorAll('#clFigs .cl-fig').length===2"));

  await A.tocarEm("[data-a=clPainel][data-k=texto]");
  ok("painel de texto abre estilos e cores", await A.esperar("!!document.querySelector('#clTxt') && document.querySelectorAll('.cl-cor').length>=6"));
  await A.digitar("#clTxt", "Bom dia, Itaberaí");
  await A.tocarEm("[data-a=clEstilo][data-k=faixa]");
  await A.tocarEm("[data-a=clAddTexto]");
  ok("texto vira figurinha", await A.esperar("document.querySelectorAll('#clFigs .cl-fig').length===3 && document.querySelector('#clFigs').innerText.includes('Bom dia, Itaberaí')"));
  await A.print(`${PR}/08-clarao-figurinhas.png`);

  await A.tocarEm("[data-a=clPainel][data-k=musica]");
  ok("painel de música pede um áudio do celular", await A.esperar("!!document.querySelector('[data-a=clEscolherMusica]') && !!document.querySelector('#clMusicaArq')"));
  await A.arquivo("#clMusicaArq", F("audio-teste.wav"));
  ok("áudio escolhido mostra a onda e o recorte de 15 s", await A.esperar("!!document.querySelector('#clOnda') && !!document.querySelector('#clJanela') && document.body.innerText.includes('áudio-teste') || document.querySelector('.cl-mus-nome')", 8000));
  await sleep(400);
  await A.print(`${PR}/09-clarao-musica.png`);

  await A.digitar("[name=legenda]", "Momento com figurinhas e som");
  await A.tocarEm("#btnPub");
  ok("Momento com figurinhas e música publica e volta ao Início", await A.esperar("location.hash==='#/inicio' && !!document.querySelector('[data-clarao=eu] .anel:not(.sem)')", 25000));
  await A.tocarEm("[data-clarao=eu]");
  ok("abre o próprio Momento", await A.esperar("location.hash.startsWith('#/clarao/') && !!document.querySelector('.story')", 8000));
  await A.ev("(async()=>{const n=document.querySelectorAll('.story-barras i').length; if(n>1){location.hash=location.hash.split('?')[0]+'?i='+(n-1);}})()");
  ok("visualizador mostra a faixa de música", await A.esperar("!!document.querySelector('#clMusica:not([hidden])') && document.querySelector('#clMusica')?.innerText.toLowerCase().includes('audio-teste') && document.querySelector('#clLegenda')?.textContent.includes('Momento com figurinhas')", 10000));
  await sleep(500);
  await A.print(`${PR}/10-clarao-viewer-musica.png`);

  if (A.erros.length) { console.log("  erros de JS:", A.erros.slice(0, 8)); }
} catch (e) {
  console.error(e);
  falhas++;
} finally {
  chrome.fechar();
}
console.log(falhas ? `\n${falhas} teste(s) falharam.` : "\nTodos os testes visuais passaram.");
process.exit(falhas ? 1 : 0);
