// Testa a v0.5: cidade (IBGE) no cadastro, Minha cidade · Região · Brasil, enquete, selo de verificado, Encontros por cidade e "Ver texto".
// Uso: node ferramentas/testar-v05.mjs <url-do-app> [pasta-prints] [--separar]   — só com build de demonstração ou Supabase local.
// O reconhecimento de voz é simulado (o Chrome sem tela não tem); o teste confere que o texto ditado vai junto com o áudio.
import { abrirChrome, sleep } from "./cdp.mjs";
import { execSync } from "node:child_process";
import fs from "node:fs";
const URL0 = process.argv[2] || "http://127.0.0.1:4173/"; const PR = process.argv[3] && !process.argv[3].startsWith("--") ? process.argv[3] : "/tmp/clareira-v05-prints"; fs.mkdirSync(PR, { recursive: true });
const SEPARAR = process.argv.includes("--separar");
let falhas = 0; const ok = (n, c) => { console.log(c ? "  ✓" : "  ✗", n); if (!c) falhas++; };
const suf = Date.now().toString(36).slice(-5);
const A_ = { nome: "Ana Cinco", usuario: "ana5_" + suf, email: `ana5.${suf}@teste.br`, senha: "senha123", busca: "recif", cidade: "Recife – PE" };
const B_ = { nome: "Beto Cinco", usuario: "beto5_" + suf, email: `beto5.${suf}@teste.br`, senha: "senha123", busca: "olinda pe", cidade: "Olinda – PE" };
const VOZ = `(()=>{class R{constructor(){this.lang="";}start(){this._t=setTimeout(()=>{const r=[{0:{transcript:"teste do áudio que vira texto"},isFinal:true,length:1}];this.onresult?.({resultIndex:0,results:r});},300);}stop(){clearTimeout(this._t);}abort(){clearTimeout(this._t);}}window.webkitSpeechRecognition=R;window.SpeechRecognition=R;})()`;
const chrome = await abrirChrome(); let A, B, demo = true;
try {
  A = await chrome.novaAba("A", { separar: SEPARAR }); await A.tema("light");
  await A.s("Page.addScriptToEvaluateOnNewDocument", { source: VOZ });
  await A.ir(URL0);
  const real = await A.ev("(async()=>{for(const s of document.querySelectorAll('script[src]')){const t=await (await fetch(s.src)).text();if(/https:\\/\\/[a-z0-9]+\\.supabase\\.co/.test(t))return true}return false})()");
  if (real) { console.error("PARADO: build aponta para um Supabase de verdade."); chrome.fechar(); process.exit(3); }
  demo = await A.ev("(async()=>{for(const s of document.querySelectorAll('script[src]')){const t=await (await fetch(s.src)).text();if(t.includes('clareira-demo-v1'))return true}return false})()");
  console.log(demo ? "modo: demonstração" : "modo: Supabase local");
  const opcao = async (T, texto) => { const a = await T.ev(`(()=>{const o=[...document.querySelectorAll('.folha-opcoes .opc')].find(x=>x.innerText.includes(${JSON.stringify(texto)}));if(!o)return false;o.setAttribute('data-teste','opc');return true})()`); if (!a) return false; await T.tocarEm("[data-teste=opc]"); await T.ev("document.querySelector('[data-teste=opc]')?.removeAttribute('data-teste')"); return true; };
  const escolher = async (T, busca, rotulo) => {
    await T.esperar("!!document.querySelector('#buscaCidade')", 4000); await T.digitar("#buscaCidade", busca);
    const nome = rotulo.split(" – ")[0];
    if (!(await T.esperar(`[...document.querySelectorAll('#listaCidades [data-cid]')].some(b=>b.innerText.startsWith(${JSON.stringify(nome)}))`, 6000))) return false;
    await T.ev(`[...document.querySelectorAll('#listaCidades [data-cid]')].find(b=>b.innerText.startsWith(${JSON.stringify(nome)})).setAttribute('data-teste','cid')`);
    await T.tocarEm("[data-teste=cid]"); return true;
  };
  async function cadastrar(T, p, print) {
    await T.esperar("location.hash==='#/boas-vindas'"); await T.tocarEm('a[href="#/cadastrar"]'); await T.esperar("!!document.querySelector('form[data-a=cadastrar]')");
    await T.digitar("[name=nome]", p.nome); await T.digitar("[name=usuario]", p.usuario);
    await T.tocarEm("[data-a=campoCidade]"); if (print) { await sleep(300); await T.digitar("#buscaCidade", p.busca); await sleep(600); await T.print(`${PR}/v05-01-escolher-cidade.png`); }
    ok(`${p.nome}: acha a cidade “${p.busca}” na lista do IBGE`, await escolher(T, p.busca, p.cidade));
    ok(`${p.nome}: campo mostra ${p.cidade}`, await T.esperar(`document.querySelector('[data-cidade-nome]').textContent===${JSON.stringify(p.cidade)}`, 2000));
    await T.digitar("[name=email]", p.email); await T.digitar("[name=senha]", p.senha);
    await T.ev("(()=>{const n=document.querySelector('[name=nascimento]');if(n)n.value='1995-05-10'})()"); await T.tocarEm("[name=aceito]"); await T.tocarEm("form[data-a=cadastrar] button[type=submit]");
    return T.esperar("location.hash==='#/inicio'", 12000);
  }
  ok("A se cadastra com a cidade", await cadastrar(A, A_, true));
  await A.ir(URL0 + "#/perfil", 1200); ok("cidade aparece no perfil de A", await A.esperar("document.querySelector('.pf-local')?.innerText.includes('Recife – PE')", 6000));

  // A é da moderação (na demonstração a 1ª conta já é; no Supabase local liga pelo banco)
  if (!demo) { execSync(`psql "${process.env.E2E_DB || "postgresql://postgres@127.0.0.1:54329/clareira_e2e"}" -qc "update public.perfis set moderador = true where usuario = '${A_.usuario}'"`); await A.ev("setTimeout(()=>location.reload(),50),1"); await sleep(2500); await A.esperar("document.readyState==='complete' && !document.getElementById('splash')", 8000); }

  // post com cidade (padrão = a minha) e post sem cidade
  await A.ir(URL0 + "#/postar?tipo=texto", 1200);
  ok("postar: cidade do post já vem como a minha", await A.esperar("document.querySelector('#cidadeBox [data-cidade-nome]')?.textContent==='Recife – PE'", 6000));
  await A.digitar("[name=legenda]", "Feira de livros no Recife Antigo hoje!"); await A.tocarEm("#btnPub");
  ok("post publicado mostra a cidade", await A.esperar("location.hash.startsWith('#/post/') && document.querySelector('.cidade-tag')?.innerText.includes('Recife')", 10000));
  await A.ir(URL0 + "#/postar?tipo=texto", 1200); await A.digitar("[name=legenda]", "Post sem cidade " + suf);
  await A.tocarEm("#cidadeBox [data-a=campoCidade]"); ok("opção “Não marcar cidade”", await A.esperar("!!document.querySelector('#veuCidade [data-nenhuma]')", 3000)); await A.tocarEm("#veuCidade [data-nenhuma]");
  await A.tocarEm("#btnPub"); ok("post sem cidade não mostra cidade", await A.esperar("location.hash.startsWith('#/post/') && !document.querySelector('.cidade-tag')", 10000));

  // enquete
  await A.ir(URL0 + "#/postar?tipo=texto&enquete=1", 1200);
  ok("enquete: começa com 2 opções", await A.esperar("document.querySelectorAll('[name=enq_op]').length===2", 4000));
  await A.digitar("[name=legenda]", "Qual dia para o sarau?"); await A.digitar("[name=enq_op]:nth-of-type(1)", "Sexta"); await A.digitar("[name=enq_op]:nth-of-type(2)", "Sábado");
  await A.tocarEm("[data-a=enqMais]"); await A.digitar("[name=enq_op]:nth-of-type(3)", "Domingo");
  await A.print(`${PR}/v05-02-criar-enquete.png`);
  await A.tocarEm("#btnPub");
  ok("enquete publicada com 3 opções para votar", await A.esperar("location.hash.startsWith('#/post/') && document.querySelectorAll('.enquete button.enq-op').length===3", 10000));
  const postEnq = await A.ev("location.hash.split('/')[2]");
  await A.tocarEm(".enquete button.enq-op:nth-of-type(2)");
  ok("depois do voto: barras, 100% em Sábado e “1 voto”", await A.esperar("document.querySelectorAll('.enquete .enq-op.res').length===3 && document.querySelector('.enq-op.minha')?.innerText.includes('Sábado') && document.querySelector('.enq-op.minha b').textContent==='100%' && document.querySelector('.enq-rod').innerText.startsWith('1 voto')", 6000));

  // áudio com texto (ditado simulado)
  await A.ir(URL0 + "#/postar?tipo=audio", 1200); await A.tocarEm("[data-a=gravar]"); await sleep(1800); await A.tocarEm("[data-a=gravar]");
  ok("áudio gravado (prévia)", await A.esperar("!!document.querySelector('#previa .audio')", 6000));
  await A.digitar("[name=legenda]", "Recado em áudio"); await A.tocarEm("#btnPub");
  ok("post de áudio tem “Ver texto”", await A.esperar("location.hash.startsWith('#/post/') && !!document.querySelector('[data-a=verTexto]')", 12000));
  await A.tocarEm("[data-a=verTexto]"); ok("“Ver texto” mostra o que foi falado", await A.esperar("document.querySelector('.texto-audio p:not([hidden])')?.innerText.includes('Teste do áudio que vira texto')", 3000));
  await A.print(`${PR}/v05-03-ver-texto.png`);

  // Encontro com cidade
  await A.ir(URL0 + "#/novo-encontro", 1200);
  ok("novo encontro: cidade vem como a minha", await A.esperar("document.querySelector('[data-campo-cidade] [data-cidade-nome]')?.textContent==='Recife – PE'", 6000));
  await A.digitar("[name=titulo]", "Sarau na praça " + suf); await A.digitar("[name=local]", "Praça do Arsenal");
  await A.ev("document.querySelector('form[data-a=criar] button[type=submit]').scrollIntoView()"); await A.tocarEm("form[data-a=criar] button[type=submit]");
  ok("encontro criado", await A.esperar("location.hash.startsWith('#/encontro/')", 10000));

  // B em Olinda
  B = await chrome.novaAba("B", { separar: SEPARAR }); await B.tema("light"); await B.ir(URL0, 1500);
  if (await B.ev("location.hash!=='#/boas-vindas'")) { await B.ev("sessionStorage.setItem('clareira-demo-sessao','x')"); await B.ir(URL0 + "?outra=1#/boas-vindas", 2000); }
  ok("B se cadastra em Olinda", await cadastrar(B, B_, false));
  await B.ir(URL0 + "#/inicio", 1200); await B.tocarEm("[data-a=filtro][data-k=cidade]");
  ok("Início tem Minha cidade · Região · Brasil", await B.esperar("document.querySelectorAll('.seg-escopo button').length===3", 6000));
  const temPostA = (T) => T.ev("[...document.querySelectorAll('.post')].some(p=>p.innerText.includes('Feira de livros no Recife Antigo'))");
  await B.tocarEm(".seg-escopo [data-k=cidade]"); await sleep(1200);
  ok("Minha cidade (Olinda): o post de Recife não aparece", await B.esperar("document.querySelector('.seg-escopo .on')?.dataset.k==='cidade'", 4000) && !(await temPostA(B)));
  await B.tocarEm(".seg-escopo [data-k=regiao]");
  ok("Região (Recife, IBGE): o post de Recife aparece", await B.esperar("document.querySelector('.seg-escopo .on')?.dataset.k==='regiao' && [...document.querySelectorAll('.post')].some(p=>p.innerText.includes('Feira de livros no Recife Antigo'))", 8000));
  ok("Região mostra o nome da região", await B.ev("document.querySelector('.escopo-sub')?.innerText.includes('Região de Recife')"));
  ok("post sem cidade não entra na Região", !(await B.ev(`document.body.innerText.includes(${JSON.stringify("Post sem cidade " + suf)})`)));
  await B.print(`${PR}/v05-04-regiao.png`);
  await B.tocarEm(".seg-escopo [data-k=brasil]"); ok("Brasil: o post de Recife aparece", await B.esperar("document.querySelector('.seg-escopo .on')?.dataset.k==='brasil' && [...document.querySelectorAll('.post')].some(p=>p.innerText.includes('Feira de livros no Recife Antigo'))", 8000));
  await B.tocarEm(".seg-escopo [data-k=regiao]"); await sleep(800); await B.ir(URL0 + "#/perfil", 800); await B.ir(URL0 + "#/inicio", 1200);
  ok("a escolha (Região) fica lembrada", await B.esperar("document.querySelector('.seg-escopo .on')?.dataset.k==='regiao'", 6000));

  // B vota na enquete de A
  await B.ir(URL0 + "#/post/" + postEnq, 1500);
  ok("B vê a enquete sem resultados antes de votar", await B.esperar("document.querySelectorAll('.enquete button.enq-op').length===3 && !document.querySelector('.enq-op.res')", 6000));
  await B.tocarEm(".enquete button.enq-op:nth-of-type(1)");
  ok("B votou: 2 votos, 50% / 50%", await B.esperar("document.querySelector('.enq-rod')?.innerText.startsWith('2 votos') && [...document.querySelectorAll('.enq-op.res b')].map(b=>b.textContent).join()==='50%,50%,0%'", 6000));
  await B.print(`${PR}/v05-05-enquete-resultado.png`);
  await B.ev("location.reload()"); await sleep(2000);
  ok("não dá para votar de novo (resultado continua)", await B.esperar("document.querySelectorAll('.enquete .enq-op.res').length===3 && !document.querySelector('.enquete button.enq-op')", 6000));

  // Encontros por cidade
  await B.ir(URL0 + "#/encontros", 1500);
  const temEnc = `[...document.querySelectorAll('.enc')].some(e=>e.innerText.includes(${JSON.stringify("Sarau na praça " + suf)}))`;
  await B.tocarEm(".seg-escopo [data-k=cidade]"); await sleep(1200); ok("Encontros · Minha cidade (Olinda): o de Recife não aparece", await B.esperar("document.querySelector('.seg-escopo .on')?.dataset.k==='cidade'", 4000) && !(await B.ev(temEnc)));
  await B.tocarEm(".seg-escopo [data-k=regiao]"); ok("Encontros · Região: o de Recife aparece", await B.esperar(`document.querySelector('.seg-escopo .on')?.dataset.k==='regiao' && ${temEnc}`, 8000));
  await B.print(`${PR}/v05-06-encontros-regiao.png`);

  // selo de verificado: só a moderação dá
  await B.ir(URL0 + "#/perfil/" + A_.usuario, 1500); await B.tocarEm("[data-a=menuPerfil], [aria-label='Mais opções']");
  ok("quem não é da moderação não vê “Dar selo”", await B.esperar("!!document.querySelector('.folha-opcoes')", 3000) && !(await B.ev("document.querySelector('.folha-opcoes').innerText.includes('selo')")));
  await B.ev("document.getElementById('veu')?.remove()");
  await A.ev("window.confirm=()=>true"); await A.ir(URL0 + "#/perfil/" + B_.usuario, 1500); await A.ev("window.confirm=()=>true");
  await A.tocarEm("[data-a=menuPerfil], [aria-label='Mais opções']");
  ok("moderação dá o selo pelo menu do perfil", await opcao(A, "Dar selo de verificado"));
  ok("selo aparece ao lado do nome no perfil", await A.esperar("!!document.querySelector('.pf-dir h2 .selo')", 6000));
  await A.print(`${PR}/v05-07-perfil-verificado.png`);
  await B.ir(URL0 + "#/postar?tipo=texto", 1200); await B.digitar("[name=legenda]", "Oi de Olinda " + suf); await B.tocarEm("#btnPub");
  ok("post de B mostra o selo", await B.esperar("location.hash.startsWith('#/post/') && !!document.querySelector('.post-h .selo')", 10000));
  await A.ir(URL0 + "#/perfil/" + B_.usuario, 1200); await A.ev("window.confirm=()=>true"); await A.tocarEm("[data-a=menuPerfil], [aria-label='Mais opções']");
  ok("moderação também tira o selo", await opcao(A, "Tirar selo de verificado") && await A.esperar("!document.querySelector('.pf-dir h2 .selo')", 6000));

  if (demo) {
    await A.ir(URL0 + "#/lampejos", 2500);
    ok("Lampejos: selo na autora verificada (demonstração: Nina)", await A.esperar("[...document.querySelectorAll('.lp-quem')].some(q=>q.querySelector('.selo'))", 8000));
  }
  for (const T of [A, B]) { const e = (T.erros || []).filter((x) => !/favicon|ERR_|net::|Failed to load resource/.test(x)); ok(`${T === A ? "A" : "B"}: sem erros de JS`, !e.length); if (e.length) console.log(e.slice(0, 5)); }
} catch (e) { console.log("ERRO NO TESTE:", e.message); falhas++; for (const T of [A, B]) if (T) console.log(T === A ? "A" : "B", await T.ev("location.hash+' '+document.body.innerText.slice(0,500)").catch(() => "")); }
finally { chrome.fechar(); }
console.log(falhas ? `falhas: ${falhas}` : "falhas: 0"); process.exit(falhas ? 1 : 0);
