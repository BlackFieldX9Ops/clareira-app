import { abrirChrome, sleep } from "./cdp.mjs";
const U = "http://127.0.0.1:4173/"; const PR = process.env.PRINTS || "/tmp";
const c = await abrirChrome(); let falhas = 0; const ok = (n, v) => { console.log(v ? "  ✓" : "  ✗", n); if (!v) falhas++; };
try {
  const A = await c.novaAba("A"); await A.tema("light"); await A.ir(U, 1500);
  await A.tocarEm('a[href="#/cadastrar"]'); await A.esperar("!!document.querySelector('form[data-a=cadastrar]')");
  await A.digitar("[name=nome]", "Carlos Teste"); await A.digitar("[name=usuario]", "carlos.t"); await A.digitar("[name=email]", "c@t.br"); await A.digitar("[name=senha]", "senha123"); await A.ev("(()=>{const n=document.querySelector('[name=nascimento]');if(n)n.value='1995-05-10'})()"); await A.tocarEm("[name=aceito]");
  await A.tocarEm("form[data-a=cadastrar] button[type=submit]"); await A.esperar("location.hash==='#/inicio'", 10000); await sleep(800);
  await A.ev("location.hash='#/mensagens'"); await sleep(1000); await A.tocarEm(".linha[href^='#/chat/']"); await A.esperar("!!document.querySelector('#btnMic')");
  const pos = async (sel) => A.ev(`(()=>{const r=document.querySelector(${JSON.stringify(sel)}).getBoundingClientRect();return [r.left+r.width/2,r.top+r.height/2]})()`);
  const T = (type, pts) => A.s("Input.dispatchTouchEvent", { type, touchPoints: pts });
  const nAud = () => A.ev("document.querySelectorAll('#chat .bol.eu .audio').length");
  // 1) segurar e soltar = envia
  let [x, y] = await pos("#btnMic"); await T("touchStart", [{ x, y }]); await sleep(600);
  ok("segurando: mostra 'deslize para cancelar' e a trava", await A.esperar("document.querySelector('#compor').dataset.modo==='segurando' && !!document.querySelector('#gTrava')", 3000));
  await sleep(1800); await A.print(`${PR}/chat-audio-segurando.png`); await T("touchEnd", []);
  ok("soltar envia o áudio", await A.esperar("document.querySelectorAll('#chat .bol.eu .audio').length===1", 6000));
  // 2) deslizar para a esquerda = cancela
  [x, y] = await pos("#btnMic"); await T("touchStart", [{ x, y }]); await sleep(1200);
  for (let k = 1; k <= 8; k++) { await T("touchMove", [{ x: x - k * 20, y }]); await sleep(40); }
  await T("touchEnd", []); await sleep(600);
  ok("deslizar ← cancela (nada enviado)", (await nAud()) === 1 && (await A.ev("document.querySelector('#compor').dataset.modo")) === "texto");
  // 3) deslizar para cima = trava; parar = prévia; enviar
  [x, y] = await pos("#btnMic"); await T("touchStart", [{ x, y }]); await sleep(900);
  for (let k = 1; k <= 6; k++) { await T("touchMove", [{ x, y: y - k * 18 }]); await sleep(40); }
  await T("touchEnd", []);
  ok("deslizar ↑ trava a gravação", await A.esperar("document.querySelector('#compor').dataset.modo==='travado'", 3000));
  await sleep(2000); await A.print(`${PR}/chat-audio-travado.png`);
  ok("onda ao vivo aparece", (await A.ev("document.querySelectorAll('#gOnda i').length")) > 5);
  await A.tocarEm("[data-a=pararAudio]");
  ok("parar mostra a prévia com player e velocidade", await A.esperar("document.querySelector('#compor').dataset.modo==='previa' && !!document.querySelector('.grav-previa .audio .vel')", 4000));
  await A.tocarEm(".grav-previa .vel"); ok("velocidade 1× → 1.5×", (await A.ev("document.querySelector('.grav-previa .vel').textContent")) === "1.5×");
  await A.print(`${PR}/chat-audio-previa.png`);
  await A.tocarEm("[data-a=enviarAudio]"); ok("enviar da prévia manda o áudio", await A.esperar("document.querySelectorAll('#chat .bol.eu .audio').length===2", 6000));
  await sleep(1500); await A.tocarEm("#chat .bol.eu .audio .tocar"); await sleep(1200);
  ok("áudio enviado toca na velocidade escolhida", await A.ev("(()=>{const b=document.querySelector('#chat .bol.eu .audio');return !!b._a && b._a.currentTime>0 && b._a.playbackRate===1.5})()"));
  await A.print(`${PR}/chat-audio-enviado.png`);
  // 4) toque rápido = dica
  [x, y] = await pos("#btnMic"); await T("touchStart", [{ x, y }]); await sleep(150); await T("touchEnd", []); await sleep(900);
  ok("toque rápido não envia e mostra dica", (await nAud()) === 2 && (await A.ev("document.querySelector('.toast')?.textContent||''")).includes("Segure"));
  console.log("erros JS:", A.erros); console.log(falhas ? `${falhas} FALHA(S)` : "TUDO OK");
} finally { c.fechar(); }
