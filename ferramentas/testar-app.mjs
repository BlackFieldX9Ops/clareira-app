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
  await A.ir(URL0); await A.esperar("location.hash==='#/boas-vindas'");
  ok("abre na tela de boas-vindas", await A.ev("document.body.innerText.includes('Criar minha conta')"));
  await A.print(`${PR}/01-boas-vindas.png`);
  const hash = () => A.ev("location.hash");

  async function cadastrar(T, p) {
    await T.tocarEm('a[href="#/cadastrar"]'); await T.esperar("!!document.querySelector('form[data-a=cadastrar]')");
    await T.digitar("[name=nome]", p.nome); await T.digitar("[name=usuario]", p.usuario); await T.digitar("[name=email]", p.email); await T.digitar("[name=senha]", p.senha);
    await T.tocarEm("[name=aceito]");
    if (T === A) await T.print(`${PR}/02-cadastro.png`);
    await T.tocarEm("form[data-a=cadastrar] button[type=submit]");
    return T.esperar("location.hash==='#/inicio' && !!document.querySelector('.barra:not(.oculta)')", 12000);
  }
  ok("cadastro com e-mail e senha leva ao Início", await cadastrar(A, A_));
  await sleep(800); await A.print(`${PR}/03-inicio-claro.png`);
  ok("barra: Início · Grupos · + · Mensagens · Perfil", (await A.ev("[...document.querySelectorAll('#barra .aba')].map(a=>a.textContent.replace(/\\d+/g,'').trim()).join('|')")) === "Início|Grupos||Mensagens|Perfil");

  // ---------- postar ----------
  await A.tocarEm(".aba-mais"); ok("+ abre opções (foto, vídeo, áudio, texto, grupo)", await A.esperar("document.querySelectorAll('.folha-opcoes .opc').length===5"));
  await A.tocarEm(".folha-opcoes .opc:nth-of-type(1)"); await A.esperar("location.hash.startsWith('#/postar')");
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
  ok("editar perfil salva bio e foto", await A.esperar("location.hash==='#/perfil' && document.body.innerText.includes('Fotógrafa de fim de semana') && !!document.querySelector('.perfil-topo .av img')", 10000));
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
  if (await B.ev("location.hash!=='#/boas-vindas'")) { await B.ev("sessionStorage.setItem('clareira-demo-sessao','x')"); await B.ev("location.hash='#/boas-vindas'"); await B.ev("setTimeout(()=>location.reload(),50),1"); await new Promise((r) => setTimeout(r, 1800)); }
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
  await A.tocarEm("#btnMic"); await sleep(1600); ok("gravando áudio no chat", await A.ev("!!document.querySelector('#gInfo')"));
  await A.tocarEm("[data-a=audio]"); ok("A envia áudio no chat", await A.esperar("!!document.querySelector('#chat .bol.eu .audio')", 10000));
  ok("B recebe o áudio", await B.esperar("!!document.querySelector('#chat .bol:not(.eu) .audio')", 12000));
  await A.print(`${PR}/09-chat.png`);
  await B.digitar("#msg", "Recebi tudo! 🎉"); await B.tocarEm("#btnEnv");
  ok("A recebe em tempo real também", await A.esperar("document.querySelector('#chat')?.innerText.includes('Recebi tudo!')", 12000));

  // ---------- notificações ----------
  await A.ir(URL0 + "#/notificacoes", 1500);
  const txt = await A.ev("document.body.innerText");
  ok("notificações: curtiu, comentou, começou a seguir, entrou no grupo", ["curtiu seu post", "comentou no seu post", "começou a seguir você", "entrou no seu grupo"].every((t) => txt.includes(t)));
  await A.print(`${PR}/10-notificacoes.png`);

  // ---------- tema ----------
  await A.ir(URL0 + "#/ajustes", 1200); await A.tocarEm("[data-a=tema][data-k=escuro]");
  ok("Ajustes → Escuro", await A.esperar("getComputedStyle(document.body).backgroundColor==='rgb(15, 22, 38)'"));
  await A.print(`${PR}/11-ajustes-escuro.png`);
  await A.ir(URL0 + "#/inicio", 1500); await A.print(`${PR}/12-inicio-escuro.png`);
  await A.ir(URL0 + "#/chat/" + chat1, 1500); await A.print(`${PR}/13-chat-escuro.png`);
  await A.ir(URL0 + "#/ajustes", 1000); await A.tocarEm("[data-a=tema][data-k=sistema]"); await A.tema("dark"); await sleep(300);
  ok("Sistema escuro é seguido", await A.ev("getComputedStyle(document.body).backgroundColor==='rgb(15, 22, 38)'"));
  await A.tema("light"); await sleep(300); ok("Sistema claro é seguido", await A.ev("getComputedStyle(document.body).backgroundColor==='rgb(244, 247, 253)'"));

  // ---------- rotas: sem tela vazia e sem rolagem lateral ----------
  for (const r of ["inicio", "buscar", "notificacoes", "ajustes", "perfil", "perfil/" + B_.usuario, "perfil/" + A_.usuario + "/seguidores", "editar-perfil", "grupos", "criar-grupo", "grupo/" + grupoId, "grupo/" + grupoId + "/membros", "mensagens", "nova-conversa", "chat/" + chat1, "chat/" + chatGrupo, "post/" + postFoto, "postar?tipo=foto", "postar?tipo=audio"]) {
    for (const t of ["light", "dark"]) {
      await A.tema(t); await A.ir(URL0 + "#/" + r, 1100);
      const len = await A.ev("document.querySelector('#tela').innerText.length"); if (len < 20) { console.log("  ✗ tela vazia:", r, t); falhas++; }
      if (await A.ev("document.documentElement.scrollWidth>391")) { console.log("  ✗ rolagem lateral em", r, t); falhas++; }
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
