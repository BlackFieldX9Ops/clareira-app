// Testa os fluxos principais do app no Chrome headless, com toque emulado 390x844, usando DUAS pessoas (abas A e B).
// Uso: node ferramentas/testar-app.mjs <url-do-app> [pasta-prints] [--separar]
//   --separar: cada pessoa num perfil de navegador separado (use com Supabase; no modo demonstração NÃO use).
import { abrirChrome, sleep } from "./cdp.mjs";
import fs from "node:fs"; import path from "node:path";
const aqui = path.dirname(new URL(import.meta.url).pathname);
const URL0 = process.argv[2] || "http://127.0.0.1:4173/"; const PR = process.argv[3] || "/tmp/clareira-app-prints"; const SEPARAR = process.argv.includes("--separar");
fs.mkdirSync(PR, { recursive: true });
const F = (n) => path.join(aqui, n);
let falhas = 0; const ok = (nome, c) => { console.log(c ? "  ✓" : "  ✗", nome); if (!c) falhas++; };
const sufixo = Date.now().toString(36).slice(-5);
const A_ = { nome: "Ana Teste", usuario: "ana_" + sufixo, email: `ana.${sufixo}@teste.br`, senha: "senha123" };
const B_ = { nome: "Bruno Teste", usuario: "bruno_" + sufixo, email: `bruno.${sufixo}@teste.br`, senha: "senha123" };

const chrome = await abrirChrome();
try {
  const A = await chrome.novaAba("A"); globalThis.__A = A;
  await A.tema("light");
  await A.ir(URL0);
  // trava de segurança: nunca rodar este teste contra o Supabase de verdade (cria contas e posts)
  const real = await A.ev("(async()=>{for(const s of document.querySelectorAll('script[src]')){const t=await (await fetch(s.src)).text();if(/https:\\/\\/[a-z0-9]+\\.supabase\\.co/.test(t))return true}return false})()");
  if (real) { console.error("PARADO: este build aponta para um Supabase de verdade. Use o build de demonstração (vite build --mode demo) ou o Supabase local."); chrome.fechar(); process.exit(3); }
  await A.esperar("location.hash==='#/boas-vindas'");
  ok("abre na tela de boas-vindas", await A.ev("document.body.innerText.includes('Criar minha conta')"));
  await A.print(`${PR}/01-boas-vindas.png`);
  const hash = () => A.ev("location.hash");

  async function cadastrar(T, p) {
    await T.tocarEm('a[href="#/cadastrar"]'); await T.esperar("!!document.querySelector('form[data-a=cadastrar]')");
    await T.digitar("[name=nome]", p.nome); await T.digitar("[name=usuario]", p.usuario); await T.digitar("[name=email]", p.email); await T.digitar("[name=senha]", p.senha);
    await T.ev("(()=>{const n=document.querySelector('[name=nascimento]');if(n)n.value='1995-05-10'})()"); await T.tocarEm("[name=aceito]");
    if (T === A) await T.print(`${PR}/02-cadastro.png`);
    await T.tocarEm("form[data-a=cadastrar] button[type=submit]");
    return T.esperar("location.hash==='#/inicio' && !!document.querySelector('.barra:not(.oculta)')", 12000);
  }
  ok("cadastro com e-mail e senha leva ao Início", await cadastrar(A, A_));
  await sleep(800); await A.print(`${PR}/03-inicio-claro.png`);
  ok("barra: Início · Grupos · + · Mensagens · Perfil", (await A.ev("[...document.querySelectorAll('#barra .aba')].map(a=>a.textContent.replace(/\\d+/g,'').trim()).join('|')")) === "Início|Grupos||Mensagens|Perfil");

  // ---------- postar ----------
  await A.tocarEm(".aba-mais"); ok("+ abre opções (Clarão, Lampejo, foto, vídeo, áudio, texto, enquete, encontro, grupo)", await A.esperar("document.querySelectorAll('.folha-opcoes .opc').length===9"));
  await A.tocarEm(".folha-opcoes .opc:nth-of-type(3)"); await A.esperar("location.hash.startsWith('#/postar')");
  await A.arquivo("#arq", F("foto-teste.jpg")); ok("prévia da foto escolhida", await A.esperar("!!document.querySelector('#previa img')"));
  await A.digitar("[name=legenda]", "Pôr do sol no parque 🌅 #teste"); await A.print(`${PR}/04-postar-foto.png`);
  await A.tocarEm("#btnPub"); ok("foto publicada abre o post", await A.esperar("location.hash.startsWith('#/post/') && !!document.querySelector('.post-m img')", 15000));
  const postFoto = (await hash()).split("/").pop(); await A.print(`${PR}/05-post.png`);

  await A.ir(URL0 + "#/postar?tipo=video"); await A.arquivo("#arq", F("video-teste.mp4"));
  ok("prévia do vídeo", await A.esperar("!!document.querySelector('#previa video')")); await A.digitar("[name=legenda]", "Vídeo da trilha");
  await A.tocarEm("#btnPub"); ok("vídeo publicado com player", await A.esperar("location.hash.startsWith('#/post/') && !!document.querySelector('.post-m video')", 15000));
  await sleep(600); ok("vídeo carrega no player", await A.esperar("(document.querySelector('.post-m video')?.readyState||0)>=1", 6000));

  await A.ir(URL0 + "#/postar?tipo=audio"); await A.arquivo("#arq", F("audio-teste.wav"));
  ok("prévia do áudio (arquivo)", await A.esperar("!!document.querySelector('#previa .audio')")); await A.digitar("[name=legenda]", "Ouçam esse som");
  await A.tocarEm("#btnPub"); ok("áudio publicado com player", await A.esperar("location.hash.startsWith('#/post/') && !!document.querySelector('.post-m .audio')", 15000));
  await A.tocarEm(".post-m .audio .tocar"); await sleep(900);
  ok("áudio toca", await A.ev("(()=>{const b=document.querySelector('.post-m .audio');return !!b._a && b._a.currentTime>0})()"));

  await A.ir(URL0 + "#/postar?tipo=audio"); await A.tocarEm("[data-a=gravar]"); await sleep(1800);
  ok("gravando áudio pelo microfone", await A.ev("document.querySelector('#recInfo')?.textContent.startsWith('Gravando')"));
  await A.tocarEm("[data-a=gravar]"); ok("gravação vira prévia", await A.esperar("!!document.querySelector('#previa .audio')"));
  await A.tocarEm("#btnPub"); ok("áudio gravado publicado", await A.esperar("location.hash.startsWith('#/post/') && !!document.querySelector('.post-m .audio')", 15000));

  await A.ir(URL0 + "#/inicio", 1500);
  ok("Início mostra os 4 posts, do mais novo ao mais antigo", await A.esperar(`document.querySelectorAll('.post .quem b').length>=4 && [...document.querySelectorAll('.post')].slice(0,4).every(p=>p.innerText.includes(${JSON.stringify(A_.nome)}))`, 6000));

  // ---------- perfil ----------
  await A.tocarEm('#barra [data-nav="perfil"]'); await A.esperar("location.hash==='#/perfil'");
  ok("perfil com 4 posts na grade", await A.esperar("document.querySelectorAll('.grade a').length===4"));
  await A.tocarEm('a[href="#/editar-perfil"]'); await A.esperar("!!document.querySelector('form[data-a=salvar]')");
  await A.arquivo("#fotoArq", F("foto-teste.jpg")); await A.digitar("[name=bio]", "Fotógrafa de fim de semana 📷");
  await A.tocarEm("form[data-a=salvar] button[type=submit]");
  ok("editar perfil salva bio e foto", await A.esperar("location.hash==='#/perfil' && document.body.innerText.includes('Fotógrafa de fim de semana') && !!document.querySelector('.pf .av img')", 10000));
  await A.print(`${PR}/06-perfil.png`);

  // ---------- grupo ----------
  await A.tocarEm('#barra [data-nav="grupos"]'); await A.esperar("location.hash==='#/grupos'");
  await A.tocarEm('a[href="#/criar-grupo"]'); await A.digitar("[name=nome]", "Turma " + sufixo); await A.digitar("[name=descricao]", "Grupo de teste automatizado");
  await A.tocarEm("form[data-a=criarGrupo] button[type=submit]");
  ok("cria grupo e abre a página dele", await A.esperar("location.hash.startsWith('#/grupo/') && document.body.innerText.includes('Turma " + sufixo + "')", 10000));
  const grupoId = (await hash()).split("/").pop();
  await A.tocarEm('a[href^="#/postar?tipo=foto&grupo="]'); await A.esperar("!!document.querySelector('[data-a=tipo][data-k=texto]')"); await A.tocarEm("[data-a=tipo][data-k=texto]");
  await A.digitar("[name=legenda]", "Primeiro recado do grupo!"); await A.tocarEm("#btnPub");
  await A.esperar("location.hash.startsWith('#/post/')", 10000);
  await A.ir(URL0 + "#/grupo/" + grupoId, 1500); ok("post aparece no grupo", await A.esperar("document.body.innerText.includes('Primeiro recado do grupo!')"));
  await A.print(`${PR}/07-grupo.png`);
  await A.tocarEm("[data-a=chatGrupo]"); await A.esperar("location.hash.startsWith('#/chat/')");
  await A.digitar("#msg", "Bem-vindos ao grupo!"); await A.tocarEm("#btnEnv");
  ok("mensagem no chat do grupo", await A.esperar("document.querySelector('#chat').innerText.includes('Bem-vindos ao grupo!')"));
  const chatGrupo = (await hash()).split("/").pop();
  await A.ir(URL0 + "#/inicio", 800);

  // ---------- pessoa B ----------
  const B = await chrome.novaAba("B", { separar: SEPARAR }); await B.tema("light"); globalThis.__B = B;
  await B.ir(URL0, 1500);
  if (await B.ev("location.hash!=='#/boas-vindas'")) { await B.ev("sessionStorage.setItem('clareira-demo-sessao','x')"); await B.ir(URL0 + "?outra=1#/boas-vindas", 2000); }
  ok("pessoa B se cadastra em outra aba", await cadastrar(B, B_));
  await B.ir(URL0 + "#/buscar?q=" + A_.usuario, 1500); ok("busca encontra a pessoa A", await B.esperar(`document.body.innerText.includes(${JSON.stringify(A_.nome)})`));
  await B.tocarEm(".cartao .linha a.meio"); await B.esperar("location.hash.startsWith('#/perfil/')");
  await B.tocarEm("[data-a=seguir]"); ok("B segue A", await B.esperar("document.querySelector('[data-a=seguir]')?.textContent.includes('Seguindo')", 8000));
  await B.ir(URL0 + "#/post/" + postFoto, 1500); await B.tocarEm("[data-a=curtir]"); ok("B curte o post de A", await B.esperar("document.querySelector('[data-a=curtir]').classList.contains('on')"));
  await B.digitar("#cmt", "Que foto linda!"); await B.tocarEm("form[data-a=comentar] button"); ok("B comenta", await B.esperar("document.querySelector('#coms').innerText.includes('Que foto linda!')", 8000));
  await B.ir(URL0 + "#/inicio", 1500); ok("feed de B mostra posts de A (segue)", await B.esperar(`document.body.innerText.includes('Pôr do sol no parque')`, 6000));
  await B.ir(URL0 + "#/grupos", 1500); await B.tocarEm(`[data-a=entrarGrupo][data-id="${grupoId}"]`);
  ok("B entra no grupo aberto", await B.esperar(`location.hash==='#/grupo/${grupoId}' && !!document.querySelector('[data-a=chatGrupo]')`, 8000));
  await B.ir(URL0 + "#/chat/" + chatGrupo, 1800); ok("B vê a mensagem antiga do chat do grupo", await B.esperar("document.querySelector('#chat')?.innerText.includes('Bem-vindos ao grupo!')"));
  await B.ir(URL0 + "#/perfil/" + A_.usuario, 1500); await B.tocarEm("[data-a=mensagem]"); await B.esperar("location.hash.startsWith('#/chat/')", 8000);
  const chat1 = (await B.ev("location.hash")).split("/").pop();
  await B.digitar("#msg", "Oi Ana, tudo bem?"); await B.tocarEm("#btnEnv"); ok("B manda mensagem 1:1", await B.esperar("document.querySelector('#chat').innerText.includes('Oi Ana, tudo bem?')"));

  // ---------- A recebe ----------
  ok("A vê contador de mensagens não lidas na barra", await A.esperar("+(document.querySelector('#barra .aba-msg .nb')?.textContent||0)>=1 && !document.querySelector('#barra .aba-msg .nb').hidden", 25000));
  await A.ir(URL0 + "#/inicio", 1500);
  ok("A vê contador de notificações no sino", await A.esperar("+(document.querySelector('[data-badge-notif]')?.textContent||0)>=3", 8000));
  await A.tocarEm('#barra [data-nav="mensagens"]'); ok("lista de conversas mostra a de B com não lida", await A.esperar(`!!document.querySelector('.linha.nova[data-conv="${chat1}"]')`, 8000));
  await A.print(`${PR}/08-mensagens.png`);
  await A.tocarEm(`[data-conv="${chat1}"]`); ok("A abre o chat e lê a mensagem", await A.esperar("document.querySelector('#chat')?.innerText.includes('Oi Ana, tudo bem?')"));
  await A.digitar("#msg", "Tudo ótimo, Bruno!"); await A.tocarEm("#btnEnv");
  ok("B recebe a resposta em tempo real (sem recarregar)", await B.esperar("document.querySelector('#chat')?.innerText.includes('Tudo ótimo, Bruno!')", 12000));
  await A.arquivo("#anexo", F("foto-teste.jpg")); ok("A envia foto no chat", await A.esperar("!!document.querySelector('#chat .bol.eu img')", 10000));
  ok("B recebe a foto", await B.esperar("!!document.querySelector('#chat .bol:not(.eu) img')", 12000));
  { const [mx, my] = await A.ev("(()=>{const r=document.querySelector('#btnMic').getBoundingClientRect();return [r.left+r.width/2,r.top+r.height/2]})()");
    await A.s("Input.dispatchTouchEvent", { type: "touchStart", touchPoints: [{ x: mx, y: my }] }); await sleep(800);
    for (let k = 1; k <= 6; k++) { await A.s("Input.dispatchTouchEvent", { type: "touchMove", touchPoints: [{ x: mx, y: my - k * 18 }] }); await sleep(40); }
    await A.s("Input.dispatchTouchEvent", { type: "touchEnd", touchPoints: [] }); }
  await sleep(1200); ok("gravando áudio no chat (segurar e deslizar ↑ trava)", await A.ev("document.querySelector('#compor').dataset.modo==='travado'"));
  await A.tocarEm("[data-a=enviarAudio]"); ok("A envia áudio no chat", await A.esperar("!!document.querySelector('#chat .bol.eu .audio')", 10000));
  ok("B recebe o áudio", await B.esperar("!!document.querySelector('#chat .bol:not(.eu) .audio')", 12000));
  await A.print(`${PR}/09-chat.png`);
  await B.digitar("#msg", "Recebi tudo! 🎉"); await B.tocarEm("#btnEnv");
  ok("A recebe em tempo real também", await A.esperar("document.querySelector('#chat')?.innerText.includes('Recebi tudo!')", 12000));

  // ---------- voltar: seta e gesto/botão voltar do celular ----------
  ok("conversa tem seta de voltar no topo à esquerda", await A.ev("(()=>{const v=document.querySelector('.topo [data-voltar]');if(!v)return false;const r=v.getBoundingClientRect();return r.left<60&&r.top<70})()"));
  await sleep(300); await A.print(`${PR}/09b-conversa-seta-voltar.png`);
  await A.tocarEm(".topo [data-voltar]"); ok("seta da conversa volta para Mensagens", await A.esperar("location.hash==='#/mensagens' && !!document.querySelector('[data-conv]')"));
  await A.tocarEm(`[data-conv="${chat1}"]`); await A.esperar("location.hash.startsWith('#/chat/')");
  await A.ev("history.back()"); ok("gesto/botão voltar na conversa volta para Mensagens (não sai do app)", await A.esperar("location.hash==='#/mensagens' && !!document.querySelector('[data-conv]')"));
  await A.ev("history.back()"); ok("voltar de novo vai para a tela anterior (Início)", await A.esperar("location.hash==='#/inicio'"));
  await A.ir(URL0 + "#/ajustes", 1200); await A.tocarEm('a[href="#/senha-seguranca"]'); await A.esperar("location.hash==='#/senha-seguranca'");
  ok("Trocar senha tem seta de voltar", await A.ev("!!document.querySelector('.topo [data-voltar]')"));
  await A.tocarEm(".topo [data-voltar]"); ok("seta do Trocar senha volta para Ajustes", await A.esperar("location.hash==='#/ajustes'"));
  await A.tocarEm('a[href="#/senha-seguranca"]'); await A.esperar("location.hash==='#/senha-seguranca'");
  await A.ev("history.back()"); ok("gesto voltar no Trocar senha volta para Ajustes", await A.esperar("location.hash==='#/ajustes'"));
  // abriu o app direto numa conversa (link/notificação): voltar → Mensagens → Início
  await A.ir("about:blank", 300); await A.ir(URL0 + "#/chat/" + chat1, 2200);
  ok("link direto: conversa abre", await A.esperar("location.hash.startsWith('#/chat/') && !!document.querySelector('#chat')"));
  await A.ev("history.back()"); ok("link direto: voltar vai para Mensagens", await A.esperar("location.hash==='#/mensagens'"));
  await A.ev("history.back()"); ok("link direto: voltar de novo vai para o Início (raiz)", await A.esperar("location.hash==='#/inicio'"));

  // ---------- notificações ----------
  await A.ir(URL0 + "#/notificacoes", 1500);
  const txt = await A.ev("document.body.innerText");
  ok("notificações: curtiu, comentou, começou a seguir, entrou no grupo", ["curtiu seu post", "comentou no seu post", "começou a seguir você", "entrou no seu grupo"].every((t) => txt.includes(t)));
  await A.print(`${PR}/10-notificacoes.png`);

  // ---------- tema ----------
  await A.ir(URL0 + "#/aparencia", 1200); await A.tocarEm("[data-a=tema][data-v=escuro]");
  ok("Aparência → Escuro", await A.esperar("getComputedStyle(document.body).backgroundColor==='rgb(15, 22, 38)'"));
  await A.print(`${PR}/11-ajustes-escuro.png`);
  await A.ir(URL0 + "#/inicio", 1500); await A.print(`${PR}/12-inicio-escuro.png`);
  await A.ir(URL0 + "#/chat/" + chat1, 1500); await A.print(`${PR}/13-chat-escuro.png`);
  await A.ir(URL0 + "#/aparencia", 1000); await A.tocarEm("[data-a=tema][data-v=sistema]"); await A.tema("dark"); await sleep(300);
  ok("Sistema escuro é seguido", await A.ev("getComputedStyle(document.body).backgroundColor==='rgb(15, 22, 38)'"));
  await A.tema("light"); await sleep(300); ok("Sistema claro é seguido", await A.ev("getComputedStyle(document.body).backgroundColor==='rgb(244, 247, 253)'"));


  // ---------- Clarões (24 h) ----------
  const sim = (T) => T.ev("window.confirm=()=>true");
  const opcao = async (T, texto) => { const achou = await T.ev(`(()=>{const o=[...document.querySelectorAll('.folha-opcoes .opc')].find(x=>x.innerText.includes(${JSON.stringify(texto)}));if(!o)return false;o.setAttribute('data-teste','opc');return true})()`); if (!achou) { console.log("    (opção não encontrada:", texto + ")"); return false; } await T.tocarEm("[data-teste=opc]"); return true; };
  const marcar = (T, sel, texto, nome) => T.ev(`(()=>{const o=[...document.querySelectorAll(${JSON.stringify(sel)})].find(x=>x.innerText.includes(${JSON.stringify(texto)}));if(!o)return false;o.setAttribute('data-teste',${JSON.stringify(nome)});return true})()`);
  await A.ir(URL0 + "#/inicio", 1500);
  ok("Início mostra a faixa de Clarões com “Seu Clarão”", await A.esperar("!!document.querySelector('.faixa [data-clarao=eu] .anel.sem')"));
  await A.tocarEm("[data-clarao=eu]"); ok("“Seu Clarão” abre o postar já no destino Clarão", await A.esperar("location.hash.startsWith('#/postar') && !!document.querySelector('[data-g=clarao].on')"));
  await A.arquivo("#arq", F("foto-teste.jpg")); await A.esperar("!!document.querySelector('#previa img')"); await A.digitar("[name=legenda]", "Meu primeiro Clarão ☀️");
  await A.tocarEm("#btnPub"); ok("Clarão publicado volta ao Início com anel azul", await A.esperar("location.hash==='#/inicio' && !!document.querySelector('[data-clarao=eu] .anel:not(.sem)')", 15000));
  await sleep(500); await A.print(`${PR}/15-claroes-faixa.png`);
  await B.ir(URL0 + "#/inicio", 1800);
  ok("B (que segue A) vê o Clarão de A na faixa", await B.esperar(`!!${JSON.stringify(A_.nome.split(" ")[0])} && [...document.querySelectorAll('.faixa a[data-clarao]')].some(a=>a.innerText.includes(${JSON.stringify(A_.nome.split(" ")[0])}) && a.dataset.clarao!=='eu' && a.querySelector('.anel:not(.visto)'))`, 8000));
  await marcar(B, ".faixa a[data-clarao]", A_.nome.split(" ")[0], "clA"); await B.tocarEm("[data-teste=clA]");
  ok("B abre o Clarão em tela cheia", await B.esperar("location.hash.startsWith('#/clarao/') && !!document.querySelector('.story #clMidia img') && document.querySelector('#clLegenda').textContent.includes('Meu primeiro Clarão')", 8000));
  await sleep(700); await B.print(`${PR}/16-clarao-tela-cheia.png`);
  const hClA = await B.ev("location.hash");
  ok("Clarão passa sozinho depois de 5 s", await B.esperar(`location.hash!==${JSON.stringify(hClA)}`, 9000));
  await B.ir(URL0 + "#/inicio", 1500);
  ok("anel do Clarão de A fica cinza (visto) para B", await B.esperar(`[...document.querySelectorAll('.faixa a[data-clarao]')].some(a=>a.innerText.includes(${JSON.stringify(A_.nome.split(" ")[0])}) && a.querySelector('.anel.visto'))`, 8000));
  await A.ir(URL0 + "#/inicio", 1500); await A.tocarEm("[data-clarao=eu]");
  ok("A vê “1 visualização” no próprio Clarão", await A.esperar("location.hash.startsWith('#/clarao/') && document.querySelector('#clVistas')?.innerText.includes('1 visualização')", 8000));
  await A.tocarEm("#clVistas"); ok("lista de quem viu mostra B", await A.esperar(`document.querySelector('.folha-opcoes')?.innerText.includes(${JSON.stringify(B_.nome)})`, 6000));
  await sleep(400); await A.print(`${PR}/17-clarao-visualizacoes.png`);

  // ---------- Lampejos (vídeos curtos) + câmera ----------
  await A.ir(URL0 + "#/inicio", 1500); await sleep(500); await A.print(`${PR}/03b-inicio-compacto.png`);
  ok("topo do Início compacto (≤ 56 px) sem o slogan", await A.ev("document.querySelector('.topo').getBoundingClientRect().height<=56 && getComputedStyle(document.querySelector('.topo .marca small')||document.body).display!=='block'"));
  ok("barra de baixo com ~56 px", await A.ev("(()=>{const h=document.querySelector('#barra').getBoundingClientRect().height;return h>=50&&h<=60})()"));
  await A.tocarEm("[data-lampejos]"); ok("ícone do topo abre os Lampejos", await A.esperar("location.hash.startsWith('#/lampejos') && !!document.querySelector('.lp')"));
  ok("Lampejos tem seta de voltar", await A.ev("!!document.querySelector('.lp-topo [data-voltar]')"));
  await A.tocarEm('.lp-topo a[href="#/gravar"]'); ok("câmera abre", await A.esperar("location.hash==='#/gravar' && !!document.querySelector('#camTela')"));
  await sleep(1800);
  ok("câmera mostra a imagem (canvas desenhado)", await A.ev("(()=>{const c=document.querySelector('#camTela');const d=c.getContext('2d').getImageData(360,640,1,1).data;return d[0]+d[1]+d[2]>0})()"));
  ok("câmera: fechar, flash, virar, galeria, disparo", await A.ev("['.cam-topo [data-voltar]','#camFlash','[data-a=camVirar]','.cam-galeria','#camDisparo'].every(s=>document.querySelector(s))"));
  await A.tocarEm("#camDur"); ok("duração 15 → 30 s", await A.ev("document.querySelector('#camDur span').textContent==='30 s'"));
  await A.tocarEm("#camDur"); await A.tocarEm("#camDur"); await A.tocarEm("#camVel"); ok("velocidade 1x → 2x", await A.ev("document.querySelector('#camVel span').textContent==='2x'"));
  await A.tocarEm("#camVel"); await A.tocarEm("#camVel"); await A.tocarEm("#camTimer"); ok("temporizador 3 s", await A.ev("document.querySelector('#camTimer span').textContent==='3 s'"));
  await A.tocarEm("#camTimer"); await A.tocarEm("#camTimer"); await A.tocarEm("#camEfeito"); ok("efeito Vívido", await A.ev("document.querySelector('#camEfeito span').textContent==='Vívido'"));
  await sleep(400); await A.print(`${PR}/24-camera.png`);
  await A.tocarEm("#camDisparo"); await sleep(600); ok("gravando (disparo vermelho)", await A.ev("document.querySelector('#cam').classList.contains('gravando')"));
  await sleep(2600); await A.tocarEm("#camDisparo");
  ok("gravação vai para a revisão com o vídeo", await A.esperar("location.hash==='#/lampejo-novo' && (document.querySelector('#revVideo')?.readyState||0)>=1", 10000));
  await A.digitar("#revLeg", "Meu primeiro Lampejo ⚡ #teste"); await A.tocarEm("#revPublicar");
  ok("Lampejo publicado aparece no feed", await A.esperar("location.hash.startsWith('#/lampejos') && [...document.querySelectorAll('.lp-item')].some(i=>i.innerText.includes('Meu primeiro Lampejo'))", 20000));
  await marcar(A, ".lp-item", "Meu primeiro Lampejo", "lpA");
  ok("vídeo toca sozinho no feed", await A.esperar("(()=>{const v=document.querySelector('[data-teste=lpA] video');return v.readyState>=2 && !v.paused && v.currentTime>0})()", 8000));
  await sleep(300); await A.print(`${PR}/25-lampejos-feed.png`);
  await A.tocarEm("[data-teste=lpA] [data-a=lpSalvar]"); ok("salvar Lampejo", await A.esperar("document.querySelector('[data-teste=lpA] [data-a=lpSalvar]').classList.contains('on')"));
  // vídeo da galeria com efeito → regravado em 720p/1,5 Mbps
  await A.ir(URL0 + "#/gravar", 1500); await A.tocarEm("#camEfeito"); await A.arquivo("#camGaleria", F("video-teste.mp4"));
  ok("vídeo da galeria com efeito é preparado e vai para a revisão", await A.esperar("location.hash==='#/lampejo-novo' && (document.querySelector('#revVideo')?.readyState||0)>=1", 20000));
  ok("revisão mostra a duração (~4 s)", await A.ev("/^[3-5](,\\d)? s/.test(document.querySelector('.cam-tempo').textContent)"));
  await A.tocarEm(".cam-topo [data-voltar]"); ok("voltar da revisão volta para a câmera", await A.esperar("location.hash==='#/gravar'"));
  await A.tocarEm(".cam-topo [data-voltar]"); ok("fechar a câmera volta para os Lampejos", await A.esperar("location.hash.startsWith('#/lampejos')"));
  // pessoa B assiste, curte e conta como visualização
  await B.ir(URL0 + "#/lampejos", 1800); await B.esperar("[...document.querySelectorAll('.lp-item')].some(i=>i.innerText.includes('Meu primeiro Lampejo'))", 8000);
  await marcar(B, ".lp-item", "Meu primeiro Lampejo", "lpB"); await B.print(`${PR}/25b-lampejos-B.png`); await B.ev("document.querySelector('[data-teste=lpB]').scrollIntoView()"); await sleep(2800);
  await B.tocarEm("[data-teste=lpB] [data-a=lpCurtir]"); ok("B curte o Lampejo (contador 1)", await B.esperar("(()=>{const b=document.querySelector('[data-teste=lpB] [data-a=lpCurtir]');return b.classList.contains('on')&&b.innerText.trim()==='1'})()"));
  const idLp = await B.ev("document.querySelector('[data-teste=lpB]').dataset.lp");
  await B.tocarEm("[data-teste=lpB] a[href^='#/post/']"); ok("comentários do Lampejo abrem", await B.esperar("location.hash.startsWith('#/post/')"));
  await B.ev("history.back()"); ok("voltar dos comentários cai no mesmo Lampejo", await B.esperar(`location.hash==='#/lampejos?id=${idLp}' && !!document.querySelector('[data-lp="${idLp}"]')`, 6000));
  await A.ir(URL0 + "#/inicio", 600); await A.ir(URL0 + "#/lampejos?id=" + idLp, 1800);
  ok("A vê 1 visualização (de B) no Lampejo", await A.esperar(`document.querySelector('[data-lp="${idLp}"] .lp-info small')?.innerText.includes('1 visualização')`, 8000));

  // ---------- denúncias ----------
  await B.ir(URL0 + "#/chat/" + chat1, 1800);
  await marcar(B, "#chat .bol:not(.eu) .b[data-a=menuMsg]", "Tudo ótimo", "msgA"); await B.tocarEm("[data-teste=msgA]");
  ok("tocar na mensagem de outra pessoa abre “Denunciar mensagem”", await opcao(B, "Denunciar mensagem"));
  ok("tela de denúncia com 7 motivos", await B.esperar("location.hash.startsWith('#/denunciar/mensagem/') && document.querySelectorAll('.motivo').length===7"));
  await B.tocarEm("#btnDen"); ok("sem motivo mostra erro", await B.esperar("document.querySelector('.erro')?.textContent.includes('Escolha um motivo')"));
  await B.tocarEm("[data-a=motivo][data-k=assedio]"); await B.digitar("#denDet", "Teste automatizado de denúncia");
  await B.print(`${PR}/18-denunciar.png`);
  await B.tocarEm("#btnDen"); ok("denúncia enviada volta para o chat", await B.esperar("location.hash.startsWith('#/chat/') && document.querySelector('.toast')?.textContent.includes('Denúncia enviada')", 8000));

  await B.ir(URL0 + "#/postar?tipo=texto", 1500); await B.digitar("[name=legenda]", "Post do Bruno para moderar"); await B.tocarEm("#btnPub");
  await B.esperar("location.hash.startsWith('#/post/')", 10000); const postB = (await B.ev("location.hash")).split("/").pop();
  await A.ir(URL0 + "#/post/" + postB, 1500); await A.tocarEm("[data-a=menuPost]");
  ok("A denuncia o post de B pelo menu ⋯", await opcao(A, "Denunciar post"));
  await A.esperar("location.hash.startsWith('#/denunciar/post/')"); await A.tocarEm("[data-a=motivo][data-k=spam]"); await A.tocarEm("#btnDen");
  ok("denúncia do post enviada", await A.esperar("location.hash.startsWith('#/post/')", 8000));
  await A.ir(URL0 + "#/post/" + postB, 1200); await A.tocarEm("[data-a=menuPost]"); await opcao(A, "Denunciar post");
  await A.esperar("location.hash.startsWith('#/denunciar/post/')"); await A.tocarEm("[data-a=motivo][data-k=spam]"); await A.tocarEm("#btnDen");
  ok("denunciar de novo avisa que já foi denunciado", await A.esperar("document.querySelector('.erro')?.textContent.includes('já denunciou')", 8000));

  // ---------- moderação ----------
  if (SEPARAR) {
    const { execSync } = await import("node:child_process");
    execSync(`psql "${process.env.E2E_DB || "postgresql://postgres@127.0.0.1:54329/clareira_e2e"}" -qc "update public.perfis set moderador = true where usuario = '${A_.usuario}'"`);
    await A.ev("setTimeout(()=>location.reload(),50),1"); await sleep(2500);
  }
  await A.ir(URL0 + "#/ajustes", 1500); ok("Ajustes mostra “Moderação” para quem é da moderação", await A.esperar("!!document.querySelector('a[href=\"#/moderacao\"]')"));
  await A.tocarEm('a[href="#/moderacao"]'); ok("fila de moderação mostra as 2 denúncias", await A.esperar("document.querySelectorAll('.den').length===2", 8000));
  ok("denúncia mostra o trecho denunciado", await A.ev("[...document.querySelectorAll('.den .trecho')].some(t=>t.textContent.includes('Post do Bruno para moderar'))"));
  await A.print(`${PR}/19-moderacao.png`);
  await marcar(A, ".den", "Post do Bruno", "denPost"); await A.tocarEm("[data-teste=denPost] [data-acao=ocultar]");
  ok("moderação oculta o post", await A.esperar("document.querySelectorAll('.den').length===1", 8000));
  await A.tocarEm(".den [data-acao=descartar]"); ok("moderação descarta a outra denúncia", await A.esperar("document.querySelectorAll('.den').length===0 && document.body.innerText.includes('Nenhuma denúncia aberta')", 8000));
  await A.tocarEm("[data-a=abaMod][data-k=resolvidas]"); ok("aba Resolvidas guarda o histórico", await A.esperar("document.querySelectorAll('.den').length>=2", 8000));
  await B.ir(URL0 + "#/inicio", 800); await B.ir(URL0 + "#/post/" + postB, 1500); ok("autor vê o aviso “Oculto pela moderação”", await B.esperar("document.body.innerText.includes('Oculto pela moderação')", 8000));
  await B.print(`${PR}/20-post-oculto.png`);

  // ---------- silenciar ----------
  await B.ir(URL0 + "#/perfil/" + A_.usuario, 1500); await B.tocarEm("[data-a=menuPerfil]"); ok("B silencia A pelo ⋯ do perfil", await opcao(B, "Silenciar"));
  await B.esperar("document.body.innerText.includes('Silenciado')", 6000);
  await B.ir(URL0 + "#/inicio", 1800); ok("posts de A somem do Início de B", await B.esperar("!!document.querySelector('#tela') && !document.body.innerText.includes('Pôr do sol no parque')", 6000) && !(await B.ev("document.body.innerText.includes('Pôr do sol no parque')")));
  await B.ir(URL0 + "#/perfil/" + A_.usuario, 1500); await B.tocarEm("[data-a=menuPerfil]"); await opcao(B, "Tirar do silêncio");
  await B.ir(URL0 + "#/inicio", 1800); ok("tirar do silêncio traz os posts de volta", await B.esperar("document.body.innerText.includes('Pôr do sol no parque')", 6000));

  // ---------- bloquear ----------
  await A.ir(URL0 + "#/perfil/" + B_.usuario, 1500); await sim(A); await A.tocarEm("[data-a=menuPerfil]"); ok("A bloqueia B pelo ⋯ do perfil", await opcao(A, "Bloquear"));
  ok("perfil mostra “Você bloqueou esta pessoa”", await A.esperar("document.body.innerText.includes('Você bloqueou esta pessoa') && !!document.querySelector('[data-a=desbloquear]')", 8000));
  await A.print(`${PR}/21-bloqueado.png`);
  await B.ir(URL0 + "#/perfil/" + A_.usuario, 1500); ok("B não vê mais o perfil de A", await B.esperar("document.body.innerText.includes('Perfil indisponível')", 8000));
  await B.ir(URL0 + "#/inicio", 1500); ok("posts de A somem do Início de B", !(await B.ev("document.body.innerText.includes('Pôr do sol no parque')")));
  await B.ir(URL0 + "#/chat/" + chat1, 1800);
  if (await B.ev("!!document.querySelector('#msg')")) { await B.digitar("#msg", "Mensagem depois do bloqueio"); await B.tocarEm("#btnEnv"); }
  ok("B não consegue mandar mensagem para A", await B.esperar("!document.querySelector('#chat .bol.eu:not(.enviando)')?.innerText.includes('Mensagem depois do bloqueio') && ([...document.querySelectorAll('#chat .bol.eu')].every(b=>!b.innerText.includes('Mensagem depois do bloqueio')))", 8000));
  await A.ir(URL0 + "#/ajustes", 1200); await A.tocarEm('a[href="#/bloqueados"]');
  ok("Ajustes → Bloqueados lista B", await A.esperar(`location.hash==='#/bloqueados' && document.body.innerText.includes(${JSON.stringify(B_.nome)})`, 6000));
  await A.tocarEm("[data-a=desbloq]"); ok("A desbloqueia B", await A.esperar(`!document.body.innerText.includes(${JSON.stringify(B_.nome)})`, 6000));
  await B.ir(URL0 + "#/perfil/" + A_.usuario, 1500); ok("depois de desbloquear, B volta a ver o perfil de A", await B.esperar(`document.body.innerText.includes(${JSON.stringify(A_.nome)}) && !document.body.innerText.includes('Perfil indisponível')`, 8000));

  // ---------- ferramentas de admin do grupo ----------
  await B.ir(URL0 + "#/postar?tipo=texto&grupo=" + grupoId, 1500); await B.digitar("[name=legenda]", "Recado do Bruno no grupo"); await B.tocarEm("#btnPub");
  await B.esperar("location.hash.startsWith('#/post/')", 10000);
  await A.ir(URL0 + "#/grupo/" + grupoId, 1500); await A.esperar("document.body.innerText.includes('Recado do Bruno no grupo')", 6000);
  await sim(A); await marcar(A, ".post", "Recado do Bruno", "pB"); await A.tocarEm("[data-teste=pB] [data-a=menuPost]");
  ok("admin do grupo vê “Excluir post (admin)” no post de outra pessoa", await opcao(A, "Excluir post (admin)"));
  ok("admin apaga o post do grupo", await A.esperar("!document.body.innerText.includes('Recado do Bruno no grupo')", 8000));
  await A.ir(URL0 + "#/grupo/" + grupoId, 1500); ok("post apagado não volta", !(await A.ev("document.body.innerText.includes('Recado do Bruno no grupo')")));
  await A.tocarEm("[data-a=sairGrupo]"); await opcao(A, "Editar grupo"); await A.esperar("location.hash.endsWith('/editar')");
  await A.digitar("[name=descricao]", "Descrição editada pelo admin"); await A.tocarEm("form[data-a=salvarGrupo] button[type=submit]");
  ok("admin edita o grupo", await A.esperar(`location.hash==='#/grupo/${grupoId}' && document.body.innerText.includes('Descrição editada pelo admin')`, 8000));
  await A.tocarEm("[data-a=sairGrupo]"); await opcao(A, "Membros e admins"); await A.esperar("location.hash.endsWith('/membros')");
  await A.tocarEm("[data-a=menuMembro]"); await opcao(A, "Tornar admin");
  ok("admin promove B a admin", await A.esperar(`[...document.querySelectorAll('[data-membro]')].some(l=>l.innerText.includes(${JSON.stringify(B_.nome)}) && l.innerText.includes('admin'))`, 8000));
  await A.print(`${PR}/22-grupo-membros.png`);
  await sim(A); await A.tocarEm("[data-a=menuMembro]"); await opcao(A, "Remover do grupo");
  ok("admin remove B do grupo", await A.esperar(`![...document.querySelectorAll('[data-membro]')].some(l=>l.innerText.includes(${JSON.stringify(B_.nome)}))`, 8000));
  await A.digitar("[name=q]", B_.usuario); await A.ev("document.querySelector('form[data-a=buscarAdd]').requestSubmit()");
  await A.esperar("!!document.querySelector('[data-a=addMembro]')", 6000); await A.tocarEm("[data-a=addMembro]");
  ok("admin adiciona B de volta pela busca", await A.esperar(`[...document.querySelectorAll('[data-membro]')].some(l=>l.innerText.includes(${JSON.stringify(B_.nome)}))`, 8000));

  // ---------- rotas: sem tela vazia e sem rolagem lateral ----------
  for (const r of ["inicio", "buscar", "notificacoes", "ajustes", "perfil", "perfil/" + B_.usuario, "perfil/" + A_.usuario + "/seguidores", "editar-perfil", "grupos", "criar-grupo", "grupo/" + grupoId, "grupo/" + grupoId + "/membros", "mensagens", "nova-conversa", "chat/" + chat1, "chat/" + chatGrupo, "post/" + postFoto, "postar?tipo=foto", "postar?tipo=audio", "postar?destino=clarao&tipo=foto", "bloqueados", "moderacao", "grupo/" + grupoId + "/editar", "denunciar/post/" + postFoto, "nova-senha", "lampejos", "gravar"]) {
    for (const t of ["light", "dark"]) {
      await A.tema(t); await A.ir(URL0 + "#/" + r, 1100);
      const len = await A.ev("document.querySelector('#tela').innerText.length"); if (len < 20) { console.log("  ✗ tela vazia:", r, t); falhas++; }
      if (await A.ev("document.documentElement.scrollWidth>391")) { console.log("  ✗ rolagem lateral em", r, t); falhas++; }
      if (t === "light" && !["inicio", "grupos", "mensagens", "perfil"].includes(r) && !(await A.ev("!!document.querySelector('#tela [data-voltar]')"))) { console.log("  ✗ sem seta de voltar:", r); falhas++; }
    }
  }
  await A.tema("light");
  // ---------- sair e entrar ----------
  await A.ir(URL0 + "#/ajustes", 1000); await A.tocarEm("[data-a=sair]"); ok("sair volta às boas-vindas", await A.esperar("location.hash==='#/boas-vindas'"));
  await A.ir(URL0 + "#/inicio", 1000); ok("sem login, rotas internas voltam para boas-vindas", await A.esperar("location.hash==='#/boas-vindas'"));
  await A.tocarEm('a[href="#/entrar"]'); await A.digitar("[name=email]", A_.email); await A.digitar("[name=senha]", "errada1");
  await A.tocarEm("form[data-a=entrar] button[type=submit]"); ok("senha errada mostra erro em português", await A.esperar("document.querySelector('.erro')?.textContent.includes('incorretos')", 8000));
  await A.digitar("[name=senha]", A_.senha); await A.tocarEm("form[data-a=entrar] button[type=submit]");
  ok("entrar com e-mail e senha", await A.esperar("location.hash==='#/inicio' && !!document.querySelector('.post')", 10000));
  await B.ir(URL0 + "#/mensagens", 1200); await B.print(`${PR}/14-mensagens-B.png`);

  const erros = [...A.erros, ...B.erros].filter((e) => !/favicon|net::ERR_ABORTED|WebSocket|realtime/i.test(e));
  console.log(erros.length ? "ERROS JS:\n  " + erros.join("\n  ") : "sem erros de JS");
  console.log(`falhas: ${falhas} | prints em ${PR}`);
  chrome.fechar(); process.exit(falhas || erros.length ? 1 : 0);
} catch (e) { console.error("ERRO NO TESTE:", e.message); try { for (const t of [globalThis.__A, globalThis.__B].filter(Boolean)) { console.error(t.nome, await t.ev("location.hash"), (await t.ev("document.querySelector('#tela')?.innerText") || "").slice(0, 500), t.erros); await t.print(`${PR}/falha-${t.nome}.png`); } } catch (x) { console.error(x.message); } chrome.fechar(); process.exit(2); }
