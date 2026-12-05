// Testa a v0.6 (Configurações): cadastro 18+, login com usuário, conta, senha, conexões, melhores amigos, privacidade,
// sensível, silenciar/bloquear, aparência, idioma, notificações, posts (público, sensível, fixar, editar), Momento e exclusão em 30 dias.
// Uso: node ferramentas/testar-v06.mjs <url-do-app> [pasta-prints]  — só com build de demonstração ou Supabase local.
import { abrirChrome, sleep } from "./cdp.mjs";
import fs from "node:fs";
const VERSAO_PKG = JSON.parse(fs.readFileSync(new URL("../package.json", import.meta.url), "utf8")).version; // a versão do rodapé segue o package.json
const URL0 = process.argv[2] || "http://127.0.0.1:4173/"; const PR = process.argv[3] || "/tmp/clareira-v06-prints"; fs.mkdirSync(PR, { recursive: true });
let falhas = 0; const ok = (n, c) => { console.log(c ? "  ✓" : "  ✗", n); if (!c) falhas++; };
const suf = Date.now().toString(36).slice(-5);
const U = { nome: "Ana Seis", usuario: "ana6_" + suf, email: `ana6.${suf}@teste.br`, senha: "senha123", nova: "outra-senha-9", busca: "recif", cidade: "Recife – PE" };
const chrome = await abrirChrome(); let A, n = 0; const erros = [];
const P = async (nome) => { await sleep(350); await A.print(`${PR}/v06-${String(++n).padStart(2, "0")}-${nome}.png`); };
const tem = (txt, ms = 5000) => A.esperar(`document.querySelector('main, #app, body').innerText.includes(${JSON.stringify(txt)})`, ms);
const opcao = async (texto) => { const a = await A.ev(`(()=>{const o=[...document.querySelectorAll('.folha-opcoes .opc')].find(x=>x.innerText.includes(${JSON.stringify(texto)}));if(!o)return false;o.setAttribute('data-teste','opc');return true})()`); if (!a) { console.log("    (opção não achada:", texto + ")"); return false; } await A.tocarEm("[data-teste=opc]"); await A.ev("document.querySelector('[data-teste=opc]')?.removeAttribute('data-teste')"); await sleep(400); return true; };
const fecharFolha = () => A.ev("document.querySelector('.folha-veu, .veu')?.click(), 1");
// Supabase local: cria outras contas direto na API (sem tela) para fazer o papel da Nina, do Teo, da Lu e do Davi
const SB = "http://127.0.0.1:54321"; let ANON = "";
const api = async (rota, { token, metodo = "POST", corpo } = {}) => { const r = await fetch(SB + rota, { method: metodo, headers: { apikey: ANON, Authorization: `Bearer ${token || ANON}`, "Content-Type": "application/json" }, body: corpo ? JSON.stringify(corpo) : undefined }); const t = await r.text(); try { return JSON.parse(t); } catch { return t; } };
const conta = async (usuario, nome) => { const s = await api("/auth/v1/signup", { corpo: { email: `${usuario}@teste.br`, password: "senha123", data: { nome, usuario, nascimento: "1990-01-01", aceitou_termos: "true" } } }); return { token: s.access_token, id: s.user?.id, usuario, nome }; };
const ir = async (h, ms = 900) => { await A.ev(`location.hash=${JSON.stringify(h)}`); await sleep(ms); };
try {
  A = await chrome.novaAba("A"); await A.tema("light");
  await A.s("Page.addScriptToEvaluateOnNewDocument", { source: "window.confirm=()=>true;window.addEventListener('error',e=>{(window.__erros=window.__erros||[]).push(String(e.message))})" });
  await A.ir(URL0);
  const real = await A.ev("(async()=>{for(const s of document.querySelectorAll('script[src]')){const t=await (await fetch(s.src)).text();if(/https:\\/\\/[a-z0-9]+\\.supabase\\.co/.test(t))return true}return false})()");
  if (real) { console.error("PARADO: build aponta para um Supabase de verdade."); chrome.fechar(); process.exit(3); }
  const demo = await A.ev("(async()=>{for(const s of document.querySelectorAll('script[src]')){const t=await (await fetch(s.src)).text();if(t.includes('clareira-demo-v1'))return true}return false})()");
  console.log(demo ? "modo: demonstração" : "modo: Supabase local");
  let O = { nina: "nina", ninaN: "Nina", teo: "teo", teoN: "Teo", lu: "lu.amostra", luN: "Lu", davi: "Davi" }, B, C;
  if (!demo) {
    ANON = process.env.ANON_KEY || (fs.existsSync("/tmp/falso.log") ? (fs.readFileSync("/tmp/falso.log", "utf8").match(/VITE_SUPABASE_ANON_KEY=(\S+)/) || [])[1] : "");
    B = await conta("bia6_" + suf, "Bia Seis"); C = await conta("caio6_" + suf, "Caio Seis");
    await api("/rest/v1/perfis?id=eq." + B.id, { token: B.token, metodo: "PATCH", corpo: { cargo: "Ceramista", empresa: "Ateliê Teste" } });
    O = { nina: B.usuario, ninaN: "Bia", teo: B.usuario, teoN: "Bia", lu: C.usuario, luN: "Caio", davi: "Caio" };
  }

  // ---------- cadastro 18+ ----------
  await A.esperar("location.hash==='#/boas-vindas'"); await A.tocarEm('a[href="#/cadastrar"]'); await A.esperar("!!document.querySelector('form[data-a=cadastrar]')");
  await A.digitar("[name=nome]", U.nome); await A.digitar("[name=usuario]", U.usuario);
  await A.tocarEm("[data-a=campoCidade]"); await A.esperar("!!document.querySelector('#buscaCidade')", 4000); await A.digitar("#buscaCidade", U.busca);
  await A.esperar("[...document.querySelectorAll('#listaCidades [data-cid]')].some(b=>b.innerText.startsWith('Recife'))", 6000);
  await A.ev("[...document.querySelectorAll('#listaCidades [data-cid]')].find(b=>b.innerText.startsWith('Recife')).setAttribute('data-teste','cid')"); await A.tocarEm("[data-teste=cid]");
  await A.digitar("[name=email]", U.email); await A.digitar("[name=senha]", U.senha);
  const menor = new Date(); menor.setFullYear(menor.getFullYear() - 16);
  await A.ev(`document.querySelector('[name=nascimento]').value='${menor.toISOString().slice(0, 10)}'`); await A.tocarEm("[name=aceito]");
  await P("cadastro-18");
  await A.tocarEm("form[data-a=cadastrar] button[type=submit]");
  ok("cadastro recusa menor de 18", await A.esperar("/18 anos/.test(document.querySelector('form[data-a=cadastrar] .erro')?.textContent||'')", 5000) && await A.ev("location.hash==='#/cadastrar'"));
  await A.ev("document.querySelector('[name=nascimento]').value='1995-05-10'"); await A.tocarEm("form[data-a=cadastrar] button[type=submit]");
  ok("cadastro 18+ entra no app", await A.esperar("location.hash==='#/inicio'", 12000));
  if (!demo) { const eu = await api(`/rest/v1/perfis?usuario=eq.${U.usuario}&select=id`, { token: C.token, metodo: "GET" }); U.id = eu[0]?.id; await api("/rest/v1/rpc/pedir_conexao", { token: C.token, corpo: { p_outro: U.id } }); }

  // ---------- configurações ----------
  await ir("#/ajustes", 1200);
  ok("Configurações: nome no topo leva a Editar perfil", await A.ev(`document.querySelector('.cfg-eu')?.getAttribute('href')==='#/editar-perfil' && document.querySelector('.cfg-eu').innerText.includes(${JSON.stringify(U.nome)})`));
  ok("Configurações: 5 blocos (Sua conta … Mais info) + Entrar", await A.ev("['Sua conta','Quem pode ver','O que você vê','Como você usa','Mais info','Entrar'].every(t=>document.body.textContent.includes(t))"));
  ok(`rodapé mostra modo e versão ${VERSAO_PKG}`, await A.ev(`(()=>{const r=document.querySelector('.cfg-rodape')?.innerText||'';return r.includes('${VERSAO_PKG}') && r.includes(${JSON.stringify(demo ? "demonstração" : "Conectado")})})()`));
  ok("sem animação de toque nas configurações", await A.ev("document.body.classList.contains('modo-ajustes')"));
  await P("configuracoes"); await A.ev("scrollTo(0,99999),1"); await P("configuracoes-fim"); await A.ev("scrollTo(0,0),1");
  await ir("#/editar-perfil", 1200);
  ok("Editar perfil: capa, foto e campos profissionais", await A.ev("!!document.querySelector('.ed-capa') && ['cargo','empresa','competencias'].every(n=>document.querySelector(`[name=${n}]`)) && !!document.querySelector('[data-a=maisExp]') && !!document.querySelector('[data-a=maisForm]')"));
  await A.digitar("[name=cargo]", "Designer de produto"); await A.digitar("[name=empresa]", "Clareira"); await A.digitar("[name=competencias]", "Figma, UX");
  await P("editar-perfil");
  await A.tocarEm("form button[type=submit]"); await sleep(1500);
  await ir(`#/perfil/${U.usuario}?aba=sobre`, 1500);
  ok("aba Sobre mostra o perfil profissional", await tem("Designer de produto"));
  await ir("#/conta-info", 1000);
  ok("Informações da conta: @usuário, e-mail, nascimento e Termos", await A.ev(`(()=>{const t=document.body.innerText;return t.includes('@${U.usuario}') && t.includes('${U.email}') && t.includes('1995') && /Termos/.test(t)})()`));
  await P("informacoes-conta");

  // ---------- senha ----------
  await ir("#/senha-seguranca", 900);
  ok("Senha: botão começa travado", await A.ev("document.querySelector('#btSenha').disabled"));
  await A.digitar("[name=atual]", U.senha); await A.digitar("[name=nova]", "curta"); await A.digitar("[name=conf]", "curta");
  ok("Senha: menos de 8 caracteres continua travado", await A.ev("document.querySelector('#btSenha').disabled"));
  await A.ev("['nova','conf'].forEach(n=>{const i=document.querySelector(`[name=${n}]`);i.value='';})"); await A.digitar("[name=nova]", U.nova); await A.digitar("[name=conf]", U.nova);
  ok("Senha: tudo certo libera o botão", await A.ev("!document.querySelector('#btSenha').disabled"));
  await P("senha-seguranca");
  await A.tocarEm("#btSenha"); ok("Senha: troca e volta", await A.esperar("location.hash!=='#/senha-seguranca'", 6000));

  // ---------- conexões ----------
  {
    await ir("#/conexoes", 1200);
    ok("Conexões: pedido do Davi chegou", await tem(O.davi));
    await P("conexoes-pedidos");
    await A.tocarEm("[data-a=aceitarCon]"); await sleep(800);
    await A.tocarEm("[data-a=abaCon][data-k=conexoes]"); ok("Conexões: Davi aceito vira conexão", await tem(O.davi));
  }
  await ir(`#/perfil/${O.nina}`, 1500);
  if (!demo) { await A.tocarEm(".pf-acoes [data-a=seguir]"); await sleep(900); }
  ok("perfil: ícone de conexão ao lado de Mensagem", await A.ev("!!document.querySelector('.pf-acoes [data-a=conexao]')"));
  await A.tocarEm(".pf-acoes [data-a=conexao]"); await sleep(300); ok("pedir conexão", await opcao("Pedir conexão"));
  if (!demo) await api("/rest/v1/rpc/responder_conexao", { token: B.token, corpo: { p_outro: U.id, p_aceitar: true } });
  { await sleep(demo ? 4800 : 300); await ir("#/inicio", 400); await ir(`#/perfil/${O.nina}`, 1500); ok("Nina aceita (demo) e mostra Conectados", await A.esperar("document.querySelector('.pf-acoes [data-a=conexao]')?.classList.contains('con-on')", 4000)); }
  await ir(`#/perfil/${O.nina}?aba=sobre`, 1300); ok("Sobre da Nina com cargo e empresa", await A.ev("!!document.querySelector('.sobre-pf')")); await P("perfil-sobre");
  await ir(`#/perfil/${O.nina}`, 1300); ok("post fixado no topo do perfil da Nina", await A.ev("!!document.querySelector('.fixo')") || !demo);
  await A.tocarEm("[data-a=menuPerfil]"); await sleep(400);
  ok("⋯ do perfil: Compartilhar, Melhores amigos, Silenciar, Bloquear, Denunciar", await A.ev("['Compartilhar perfil','melhores amigos','Silenciar','Bloquear','Denunciar'].every(t=>document.querySelector('.folha-opcoes')?.innerText.includes(t))"));
  await P("perfil-menu");
  await opcao("Adicionar aos melhores amigos");
  await ir("#/melhores-amigos", 1200); ok("Melhores amigos: Nina com ⭐", await A.ev(`[...document.querySelectorAll('.aj-pessoa')].some(l=>l.innerText.includes('${O.ninaN}') && l.querySelector('.estrela.on'))`));
  await A.digitar("#maBusca", "te"); ok("Melhores amigos: busca filtra", await A.ev("[...document.querySelectorAll('.aj-pessoa')].filter(l=>!l.hidden).every(l=>l.dataset.nome.includes('te'))"));
  await A.ev("(()=>{const i=document.querySelector('#maBusca');i.value='';i.dispatchEvent(new Event('input'))})()"); await P("melhores-amigos");
  await ir(`#/qr/${O.nina}`, 1200); ok("QR code do perfil", await A.ev("!!document.querySelector('.qr svg, .qr img')")); await P("qr-perfil");
  await ir("#/buscar", 1000); ok("Buscar tem o leitor de QR", await A.ev("!!document.querySelector('a[href=\"#/ler-qr\"], [href*=ler-qr]')"));

  // ---------- privacidade ----------
  await ir("#/privacidade", 1200);
  await A.tocarEm("[data-k=quem_mensagem][data-v=conexoes]"); await sleep(700);
  ok("Mensagens: Só conexões salvo", await A.ev("document.querySelector('[data-k=quem_mensagem][data-v=conexoes]').classList.contains('on')"));
  await A.tocarEm("[data-k=quem_comenta][data-v=conexoes]"); await sleep(700);
  ok("Comentar: Só conexões salvo", await A.ev("document.querySelector('[data-k=quem_comenta][data-v=conexoes]').classList.contains('on')"));
  ok("chaves: compartilhamento, pesquisa, curtidas", await A.ev("['#chComp','#chBusca','#chCurt'].every(s=>document.querySelector(s))"));
  await P("privacidade"); await A.ev("scrollTo(0,99999),1"); await P("privacidade-fim");

  // ---------- conteúdo sensível ----------
  await ir("#/conteudo-sensivel", 900); ok("Sensível: 3 opções", await A.ev("document.querySelectorAll('[data-a=sens]').length===3")); await P("conteudo-sensivel");
  if (demo) {
    await ir("#/perfil/davi", 1500); ok("miniatura sensível desfocada no perfil do Davi", await A.ev("!!document.querySelector('.grade a.sens')")); await P("perfil-sensivel");
    await A.tocarEm(".grade a.sens"); await sleep(1200); ok("post sensível aparece desfocado", await A.ev("!!document.querySelector('.sensivel-veu')")); await P("post-sensivel");
    await A.tocarEm("[data-a=verSensivel]"); ok("toque para ver revela", await A.esperar("!document.querySelector('.sensivel-veu') || document.querySelector('.sensivel-box.visto, .sensivel-box.aberto')", 2000));
    await ir("#/conteudo-sensivel", 800); await A.tocarEm("[data-a=sens][data-k=ocultar]"); await sleep(500);
    await ir("#/perfil/davi", 1500); ok("Ocultar: post sensível some", await A.ev("!document.querySelector('.grade a.sens') && document.querySelectorAll('.grade a').length>=1"));
    await ir("#/conteudo-sensivel", 800); await A.tocarEm("[data-a=sens][data-k=desfocar]"); await sleep(400);
  }

  // ---------- silenciar / bloquear ----------
  await ir(`#/perfil/${O.teo}`, 1300); await A.tocarEm("[data-a=menuPerfil]"); await sleep(300); await opcao("Silenciar"); await sleep(500);
  await ir("#/silenciados", 1000); ok("Silenciadas: Teo na lista", await tem(O.teoN)); await P("silenciadas");
  await A.tocarEm("[data-a=reativar]"); await sleep(800); ok("Reativar tira da lista", await A.ev("!document.querySelector('[data-a=reativar]')"));
  await ir(`#/perfil/${O.lu}`, 1300); await A.tocarEm("[data-a=menuPerfil]"); await sleep(300); await opcao("Bloquear"); await sleep(800);
  await ir("#/bloqueados", 1000); ok("Bloqueadas: Lu na lista", await tem(O.luN)); await P("bloqueadas");
  await A.tocarEm("[data-a=desbloq]"); await sleep(800); ok("Desbloquear tira da lista", await A.ev("!document.querySelector('[data-a=desbloq]')"));

  // ---------- tempo, aparência, notificações, toques, câmera, reprodução ----------
  await ir("#/seu-tempo", 900); ok("Seu tempo: gráfico de 7 dias e lembrete", await A.ev("document.querySelectorAll('.cfg-graf .barra, .cfg-graf [data-dia], .cfg-graf > div').length>=7 && document.querySelectorAll('[data-a=pausa]').length===6")); await P("seu-tempo");
  await ir("#/aparencia", 900);
  const antes = await A.ev("getComputedStyle(document.documentElement).getPropertyValue('--azul').trim()");
  await A.tocarEm("[data-a=cor][data-k=violeta]"); await sleep(400);
  const depois = await A.ev("getComputedStyle(document.documentElement).getPropertyValue('--azul').trim()");
  ok(`cor do tema muda na hora (${antes} → ${depois})`, antes && depois && antes !== depois);
  ok("6 cores e 3 modos", await A.ev("document.querySelectorAll('[data-a=cor]').length===6 && document.querySelectorAll('[data-a=tema]').length===3"));
  await P("aparencia-violeta");
  await A.tocarEm("[data-a=tema][data-v=escuro]"); await sleep(400); ok("modo escuro sem reiniciar", await A.ev("document.documentElement.dataset.tema==='escuro' || document.documentElement.classList.contains('escuro') || getComputedStyle(document.body).backgroundColor!=='rgb(255, 255, 255)'")); await P("aparencia-escuro");
  await A.tocarEm("[data-a=tema][data-v=claro]"); await A.tocarEm("[data-a=cor][data-k=azul]"); await sleep(300);
  await ir("#/ajustes-notificacoes", 1000); ok("Notificações: chaves por tipo (9+)", await A.ev("document.querySelectorAll('input[type=checkbox]').length>=9")); await P("notificacoes-ajustes");
  await ir("#/notificacoes", 1000); ok("Notificações: filtros no topo", await A.ev("document.querySelectorAll('[data-a=filtroN]').length>=5")); await P("notificacoes");
  await ir("#/toques", 800); ok("Toques: vibração, toque duplo e Testar", await A.ev("!!document.querySelector('[data-a=testarVib]') && document.querySelectorAll('input[type=checkbox]').length>=2")); await P("toques");
  await ir("#/ajustes-camera", 800); ok("Câmera: grade, espelho, 1080p, Abrir câmera", await A.ev("document.querySelectorAll('input[type=checkbox]').length>=3 && /Abrir câmera/.test(document.body.innerText)")); await P("camera");
  await ir("#/reproducao", 800); ok("Reprodução: autoplay, sem som, economia", await A.ev("document.querySelectorAll('input[type=checkbox]').length>=3 && /Economia de dados/.test(document.body.innerText)")); await P("reproducao");
  await ir("#/ajuda", 800); ok("Ajuda: perguntas frequentes (18+)", await A.ev("document.querySelectorAll('details.faq').length>=4 && /18/.test(document.body.textContent)")); await P("ajuda");
  await ir("#/termos", 800); ok("Termos completos", await A.ev("document.body.innerText.length>3000")); await ir("#/politica-privacidade", 800); ok("Política (LGPD)", await A.ev("/LGPD|13\\.709/.test(document.body.innerText)"));

  // ---------- idioma ----------
  await ir("#/idioma", 900); await A.tocarEm("[data-a=idioma][data-k=en], [data-a=idioma][data-v=en]"); await sleep(700);
  await ir("#/ajustes", 1100); ok("English: Configurações vira Settings", await A.ev("/Settings/.test(document.body.innerText) && !/Configurações/.test(document.querySelector('.topo, header')?.innerText||'')")); await P("ajustes-english");
  await ir("#/idioma", 900); await A.tocarEm("[data-a=idioma][data-k=es], [data-a=idioma][data-v=es]"); await sleep(700);
  await ir("#/ajustes", 1100); ok("Español: Configuración", await A.ev("/Configuraci[oó]n/.test(document.body.innerText)")); await P("ajustes-espanol");
  await ir("#/idioma", 900); await A.tocarEm("[data-a=idioma][data-k=pt], [data-a=idioma][data-v=pt]"); await sleep(700);
  await ir("#/ajustes", 1000); ok("volta para Português", await A.ev("/Configurações/.test(document.body.innerText)"));

  // ---------- publicação ----------
  await ir("#/postar?tipo=texto", 1300);
  ok("Criar publicação: Público, Desativar comentários, Sensível", await A.ev("document.querySelectorAll('[data-a=publico]').length===2 && !!document.querySelector('[name=coff]') && !!document.querySelector('[name=sensivel]')"));
  await A.tocarEm("[data-a=publico][data-k=conexoes]"); await A.tocarEm("[name=sensivel]"); await A.digitar("[name=legenda]", "Post só para conexões " + suf);
  await P("criar-publicacao");
  await A.tocarEm("#btnPub"); ok("publicado", await A.esperar("location.hash.startsWith('#/post/')", 10000));
  const postId = await A.ev("location.hash.split('/')[2]");
  ok("post mostra selo Só conexões", await A.ev("/conexões/i.test(document.querySelector('.post')?.innerText||'')"));
  await A.tocarEm(".post [data-a=menuPost]"); await sleep(300);
  ok("⋯ do meu post: Salvar, Fixar, Editar legenda, Desativar comentários, Excluir", await A.ev("['Salvar','Fixar no perfil','Editar legenda','Desativar comentários','Excluir'].every(t=>document.querySelector('.folha-opcoes')?.innerText.includes(t))"));
  await P("meu-post-menu");
  await opcao("Fixar no perfil"); await sleep(600);
  await A.tocarEm(".post [data-a=menuPost]"); await sleep(300); await opcao("Editar legenda");
  ok("Editar legenda abre", await A.esperar("location.hash.startsWith('#/editar-legenda/')", 3000));
  await A.ev("document.querySelector('[name=legenda]').value=''"); await A.digitar("[name=legenda]", "Legenda nova " + suf); await A.tocarEm("button[form=formLeg]");
  ok("legenda editada e marcada como editada", await A.esperar(`location.hash==='#/post/${postId}' && document.body.innerText.includes('Legenda nova ${suf}') && /editad/i.test(document.querySelector('.post').innerText)`, 6000));
  await A.tocarEm(".post [data-a=menuPost]"); await sleep(300); await opcao("Desativar comentários"); await sleep(600);
  ok("comentários desativados", await A.esperar("/desativ/i.test(document.body.innerText)", 3000)); await P("post-comentarios-off");
  await ir(`#/perfil/${U.usuario}`, 1500); ok("meu post fixado aparece com selo", await A.ev("!!document.querySelector('.fixo')")); await P("perfil-fixado");
  await ir(`#/perfil/${U.usuario}?aba=salvos`, 1200); ok("aba Salvos no meu perfil", await A.ev("!!document.querySelector('.abas-pf a.on[href*=salvos]')"));

  // ---------- Momento ----------
  await ir("#/postar?destino=clarao&tipo=foto", 1300);
  ok("Criar Momento: Todos / Melhores amigos + Editar lista", await A.ev("document.querySelectorAll('[data-a=publicoClarao]').length===2 && !!document.querySelector('a[href*=\"melhores-amigos\"]')"));
  await A.tocarEm("[data-a=publicoClarao][data-k=melhores]"); await sleep(300); await P("criar-clarao");

  // ---------- sair e login por usuário ----------
  await ir("#/ajustes", 1000); await A.tocarEm("[data-a=sair]"); await sleep(400);
  ok("Sair pede confirmação e sai", await A.esperar("location.hash==='#/boas-vindas' || location.hash==='#/entrar'", 6000));
  await ir("#/entrar", 900); await P("login");
  await A.digitar("[name=email]", U.usuario); await A.digitar("[name=senha]", U.nova); await A.tocarEm("form[data-a=entrar] button[type=submit]");
  ok("entra com @usuário e a senha nova", await A.esperar("location.hash==='#/inicio'", 10000));

  // ---------- excluir conta (30 dias) ----------
  await ir("#/excluir-conta", 900); await A.digitar("#excSenha", "errada123"); await A.tocarEm("[data-a=excluir]");
  ok("excluir: senha errada não passa", await A.esperar("/incorreta|errad/i.test(document.querySelector('.erro')?.textContent||'')", 5000));
  await A.ev("document.querySelector('#excSenha').value=''"); await A.digitar("#excSenha", U.nova); await P("excluir-conta"); await A.tocarEm("[data-a=excluir]");
  ok("conta desativada sai do app", await A.esperar("location.hash==='#/boas-vindas'", 8000));
  await ir("#/entrar", 900); await A.digitar("[name=email]", U.email); await A.digitar("[name=senha]", U.nova); await A.tocarEm("form[data-a=entrar] button[type=submit]");
  ok("entrar nos 30 dias mostra os 3 botões", await A.esperar("location.hash==='#/exclusao' && ['cancelarExc','esperarExc','agoraExc'].every(a=>document.querySelector(`[data-a=${a}]`))", 10000));
  await P("exclusao-agendada");
  await A.tocarEm("[data-a=cancelarExc]"); ok("Cancelar exclusão volta ao início", await A.esperar("location.hash==='#/inicio'", 8000));
  const e = await A.ev("window.__erros||[]"); ok("sem erros de JS", !e.length); if (e.length) console.log(e);
} catch (e) { console.error("ERRO:", e); falhas++; }
finally { chrome.fechar(); }
console.log(`falhas: ${falhas} | prints em ${PR}`); process.exit(falhas ? 1 : 0);
