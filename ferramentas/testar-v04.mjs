// Testa as novidades da v0.4 (perfil novo, editar perfil, conta privada, carrossel, salvos, repost, encontros, ajustes, nota)
// Uso: node ferramentas/testar-v04.mjs <url-do-app> [pasta-prints]   — só com build de demonstração ou Supabase local.
import { abrirChrome, sleep } from "./cdp.mjs";
import fs from "node:fs"; import path from "node:path";
const aqui = path.dirname(new URL(import.meta.url).pathname); const F = (n) => path.join(aqui, n);
const URL0 = process.argv[2] || "http://127.0.0.1:4173/"; const PR = process.argv[3] || "/tmp/clareira-v04-prints"; fs.mkdirSync(PR, { recursive: true });
let falhas = 0; const ok = (n, c) => { console.log(c ? "  ✓" : "  ✗", n); if (!c) falhas++; };
const suf = Date.now().toString(36).slice(-5);
const A_ = { nome: "Ana Quatro", usuario: "ana4_" + suf, email: `ana4.${suf}@teste.br`, senha: "senha123" };
const B_ = { nome: "Beto Quatro", usuario: "beto4_" + suf, email: `beto4.${suf}@teste.br`, senha: "senha123" };
const chrome = await abrirChrome(); let A, B;
try {
  A = await chrome.novaAba("A"); await A.tema("light"); await A.ir(URL0);
  const real = await A.ev("(async()=>{for(const s of document.querySelectorAll('script[src]')){const t=await (await fetch(s.src)).text();if(/https:\\/\\/[a-z0-9]+\\.supabase\\.co/.test(t))return true}return false})()");
  if (real) { console.error("PARADO: build aponta para um Supabase de verdade."); chrome.fechar(); process.exit(3); }
  async function cadastrar(T, p) {
    await T.esperar("location.hash==='#/boas-vindas'"); await T.tocarEm('a[href="#/cadastrar"]'); await T.esperar("!!document.querySelector('form[data-a=cadastrar]')");
    await T.digitar("[name=nome]", p.nome); await T.digitar("[name=usuario]", p.usuario); await T.digitar("[name=email]", p.email); await T.digitar("[name=senha]", p.senha);
    await T.ev("(()=>{const n=document.querySelector('[name=nascimento]');if(n)n.value='1995-05-10'})()"); await T.tocarEm("[name=aceito]"); await T.tocarEm("form[data-a=cadastrar] button[type=submit]");
    return T.esperar("location.hash==='#/inicio'", 12000);
  }
  const opcao = async (T, texto) => { const a = await T.ev(`(()=>{const o=[...document.querySelectorAll('.folha-opcoes .opc')].find(x=>x.innerText.includes(${JSON.stringify(texto)}));if(!o)return false;o.setAttribute('data-teste','opc');return true})()`); if (!a) return false; await T.tocarEm("[data-teste=opc]"); return true; };
  const arquivos = async (T, sel, lista) => { const d = await T.s("DOM.getDocument", { depth: -1 }); const q = await T.s("DOM.querySelector", { nodeId: d.result.root.nodeId, selector: sel }); await T.s("DOM.setFileInputFiles", { nodeId: q.result.nodeId, files: lista }); await sleep(1500); };
  ok("A se cadastra", await cadastrar(A, A_));
  ok("Início sem o “No que você está pensando?”", !(await A.ev("document.body.innerText.includes('No que você está pensando')")));

  await A.ir(URL0 + "#/postar?tipo=foto"); await arquivos(A, "#arq", [F("foto-teste.jpg"), F("foto-teste.jpg"), F("foto-teste.jpg")]);
  ok("3 fotos na faixa de miniaturas", await A.esperar("document.querySelectorAll('.mini-fotos img').length===3", 6000));
  await A.digitar("[name=legenda]", "Três fotos do fim de semana"); await A.tocarEm("#btnPub");
  ok("post com carrossel 1/3", await A.esperar("location.hash.startsWith('#/post/') && document.querySelector('.car-cont')?.textContent==='1/3' && document.querySelectorAll('.car-trilho img').length===3", 15000));
  await A.ev("(()=>{const t=document.querySelector('.car-trilho');t.scrollLeft=t.clientWidth;t.dispatchEvent(new Event('scroll'))})()");
  ok("deslizar atualiza para 2/3", await A.esperar("document.querySelector('.car-cont').textContent==='2/3'", 3000));
  await A.print(`${PR}/v04-carrossel.png`);
  await A.tocarEm(".post [data-a=salvar]"); ok("salvar marca o post", await A.esperar("document.querySelector('.post [data-a=salvar]').classList.contains('on')", 4000));

  await A.ir(URL0 + "#/perfil", 1200);
  ok("perfil: topo com @usuario e ☰", await A.ev(`document.querySelector('.topo')?.innerText.includes(${JSON.stringify(A_.usuario)}) && !!document.querySelector('[data-a=menuPerfilProprio]')`));
  ok("perfil: nota, contadores, Editar · Compartilhar", await A.ev("!!document.querySelector('.pf-nota') && /seguidor/.test(document.body.innerText) && !!document.querySelector('a[href=\"#/editar-perfil\"]') && !!document.querySelector('[data-a=compartilharPerfil]')"));
  ok("perfil: 6 abas (grade, Lampejos, repostados, marcados, Sobre, salvos)", await A.ev("document.querySelectorAll('.abas-pf a').length===6"));
  await A.ir(URL0 + "#/perfil?aba=salvos", 1000); ok("aba Salvos mostra o post salvo", await A.esperar("document.querySelectorAll('.grade a').length===1", 4000));
  await A.ir(URL0 + "#/perfil", 1000); await A.tocarEm(".pf-nota"); await A.esperar("!!document.querySelector('[data-nota] [name=t]')");
  await A.digitar("[data-nota] [name=t]", "Alguém pro forró sábado?"); await A.tocarEm("[data-nota] button[type=submit]");
  ok("nota de 24h aparece no balão", await A.esperar("document.querySelector('.pf-nota')?.innerText.includes('forró')", 5000));

  await A.tocarEm('a[href="#/editar-perfil"]'); await A.esperar("!!document.querySelector('#formEd')");
  await A.digitar("[name=bio]", "Fotografia e trilhas"); ok("contador da bio", await A.ev("document.querySelector('#bioN').textContent.includes('20')"));
  await A.digitar("[name=localizacao]", "Recife, PE"); await A.digitar("[name=site]", "clareira.app"); await A.digitar("[name=whatsapp]", "81999990000");
  await A.ev("(()=>{const e=document.querySelector('[name=nascimento]');e.value='1995-05-15';e.dispatchEvent(new Event('input',{bubbles:true}));e.dispatchEvent(new Event('change',{bubbles:true}))})()");
  ok("data aparece como “15 de maio de 1995”", await A.esperar("document.querySelector('#nascTxt')?.textContent.includes('15 de maio de 1995')", 2000));
  await A.ev("(()=>{const s=document.querySelector('[name=genero]');s.value=s.options[2].value;s.dispatchEvent(new Event('change',{bubbles:true}))})()");
  await A.ev("(()=>{const c=document.querySelector('[name=privado]');if(!c.checked)c.click()})()");
  await A.print(`${PR}/v04-editar-perfil.png`);
  await A.ev("document.querySelector('#formEd button[type=submit]').scrollIntoView()"); await A.tocarEm("#formEd button[type=submit]");
  ok("perfil salvo mostra localização, site e WhatsApp", await A.esperar("location.hash==='#/perfil' && document.body.innerText.includes('Recife, PE') && !!document.querySelector('a[href*=\"wa.me/5581999990000\"]')", 8000));
  await A.print(`${PR}/v04-perfil-privado.png`);

  B = await chrome.novaAba("B", { separar: process.argv.includes("--separar") }); await B.tema("light"); await B.ir(URL0, 1500);
  if (await B.ev("location.hash!=='#/boas-vindas'")) { await B.ev("sessionStorage.setItem('clareira-demo-sessao','x')"); await B.ir(URL0 + "?outra=1#/boas-vindas", 2000); }
  ok("B se cadastra", await cadastrar(B, B_));
  await B.ir(URL0 + "#/perfil/" + A_.usuario, 1500);
  ok("B vê aviso de conta privada (sem posts)", await B.esperar("/privada/i.test(document.body.innerText) && document.querySelectorAll('.grade a').length===0", 5000));
  await B.tocarEm(".pf-acoes [data-a=seguir]"); ok("Seguir vira “Solicitado”", await B.esperar("document.querySelector('.pf-acoes')?.innerText.includes('Solicitado')", 5000));
  await A.ir(URL0 + "#/pedidos", 1200); ok("A vê o pedido de B", await A.esperar(`document.body.innerText.includes(${JSON.stringify(B_.nome)})`, 5000));
  await A.tocarEm("[data-a=aceitar]"); await sleep(800);
  await B.ir(URL0 + "#/notificacoes", 1200); ok("B recebe “aceitou seu pedido”", await B.esperar("/aceitou/i.test(document.body.innerText)", 5000));

  await B.ir(URL0 + "#/inicio", 1500); await B.esperar("!!document.querySelector('.post [data-a=repostar]')", 5000);
  await B.tocarEm(".post [data-a=repostar]"); await sleep(300); await opcao(B, "Repostar");
  ok("B reposta o post de A", await B.esperar("document.querySelector('.post [data-a=repostar]').classList.contains('on')", 5000));
  await B.ir(URL0 + "#/perfil?aba=repostados", 1200); ok("aba Repostados de B mostra o post", await B.esperar("document.querySelectorAll('.grade a').length===1", 5000));

  await A.ir(URL0 + "#/novo-encontro", 1200);
  await A.digitar("[name=titulo]", "Trilha no Catimbau"); const am = new Date(Date.now() + 3 * 864e5).toISOString().slice(0, 10);
  await A.ev(`(()=>{const d=document.querySelector('[name=dia]');d.value='${am}';d.dispatchEvent(new Event('input',{bubbles:true}));const i=document.querySelector('[name=ini]');i.value='08:00';i.dispatchEvent(new Event('input',{bubbles:true}))})()`);
  await A.digitar("[name=local]", "Parque Nacional do Catimbau");
  // v0.5: a cidade vem da lista do IBGE
  await A.tocarEm("[data-campo-cidade] [data-a=campoCidade]"); await A.esperar("!!document.querySelector('#buscaCidade')", 4000); await A.digitar("#buscaCidade", "buique");
  await A.esperar("!!document.querySelector('#listaCidades [data-cid]')", 6000); await A.tocarEm("#listaCidades [data-cid]");
  ok("cidade do encontro escolhida na lista (Buíque – PE)", await A.esperar("document.querySelector('[data-campo-cidade] [data-cidade-nome]')?.textContent==='Buíque – PE'", 3000));
  await A.ev("document.querySelector('form[data-a=criar] button[type=submit]').scrollIntoView()"); await A.tocarEm("form[data-a=criar] button[type=submit]");
  ok("encontro criado abre a página dele", await A.esperar("location.hash.startsWith('#/encontro/') && document.body.innerText.includes('Trilha no Catimbau')", 8000));
  const enc = await A.ev("location.hash"); await A.print(`${PR}/v04-encontro.png`);
  ok("quem cria já está como “Vou”", await A.ev("document.querySelector('.rsvp button.on')?.dataset.k==='vou'"));
  await B.ir(URL0 + enc, 1500); await B.tocarEm(".rsvp [data-k=talvez]"); ok("B responde Talvez", await B.esperar("document.querySelector('.rsvp button.on')?.dataset.k==='talvez'", 4000));
  await B.digitar("form[data-a=comentar] [name=texto]", "Levo água pra todo mundo!"); await B.tocarEm("form[data-a=comentar] button[type=submit]");
  ok("B comenta no encontro", await B.esperar("document.querySelector('#coms')?.innerText.includes('Levo água')", 5000));
  await A.ir(URL0 + "#/notificacoes", 1200); ok("A recebe notificação do encontro", await A.esperar("/encontro|Trilha no Catimbau/i.test(document.body.innerText)", 5000));
  await A.ir(URL0 + "#/encontros", 1200); ok("agenda lista o encontro", await A.esperar("document.body.innerText.includes('Trilha no Catimbau')", 5000));
  await A.ir(URL0 + "#/grupos", 1200); ok("Grupos: Explorar acima de Meus grupos", await A.ev("(()=>{const t=document.body.innerText;const e=t.search(/Explorar/),m=t.search(/Meus grupos/);return e>=0&&(m<0||e<m)})()"));

  await A.ir(URL0 + "#/ajustes-notificacoes", 1200); await A.ev("document.querySelector('[data-k=\"curtidas,comentarios\"]').click()"); await sleep(800);
  await A.ir(URL0 + "#/ajustes-notificacoes", 1200); ok("desligar notificação de curtidas fica salvo", await A.ev("document.querySelector('[data-k=\"curtidas,comentarios\"]').checked===false"));
  await A.ir(URL0 + "#/privacidade", 1200); await A.tocarEm("[data-a=opcao][data-k=quem_mensagem][data-v=ninguem]"); await sleep(800);
  await A.ir(URL0 + "#/privacidade", 1200); ok("“Ninguém pode me mandar mensagem” fica salvo", await A.ev("document.querySelector('[data-k=quem_mensagem][data-v=ninguem]')?.classList.contains('on')"));
  for (const r of ["sobre", "termos", "politica-privacidade", "excluir-conta"]) { await A.ir(URL0 + "#/" + r, 900); ok(`página ${r} abre com seta de voltar`, await A.ev("!!document.querySelector('.topo [data-voltar]') && document.body.innerText.length>80")); }
  console.log("erros JS:", JSON.stringify([...A.erros, ...(B?.erros || [])]));
} catch (e) { console.log("ERRO NO TESTE:", e.message); falhas++; for (const T of [A, B]) if (T) console.log(T === A ? "A" : "B", await T.ev("location.hash+' '+document.body.innerText.slice(0,500)").catch(() => "")); }
finally { chrome.fechar(); }
console.log(falhas ? `falhas: ${falhas}` : "falhas: 0"); process.exit(falhas ? 1 : 0);
