// Boas-vindas, cadastro, entrar e recuperar senha.
import { api } from "../api/index.js";
import { campoCidadeHTML } from "../v05.js";
import { $, icon, folha, marca, esc, toast } from "../ui.js";
import { aoEntrar, aoSair, trocar, voltar } from "../main.js";

const BASE = import.meta.env.BASE_URL;
const avisoDemo = () => (api.modo === "demo" ? `<div class="aviso" style="margin:0"><b>Modo demonstração.</b> O servidor ainda não foi conectado: sua conta e seus posts ficam só neste aparelho. Para testar, entre como <b>nina@demo.clareira</b> com a senha <b>demo123</b>, ou crie uma conta.</div>` : "");

export function boasVindas() {
  return { semBarra: true, html: `<section class="boas"><div class="arte"><img src="${BASE}demo/cena7.webp" alt=""></div>
    <div class="topo-marca">${folha()}<b>Clareira</b><small>Conecte • Compartilhe • Explore</small></div>
    <div class="conteudo">
      <h1>Sua gente, <em>no claro.</em></h1>
      <p>Fotos, vídeos, áudios, grupos e mensagens com quem importa. Feito no Brasil, em português.</p>
      <a class="btn bloco" href="#/cadastrar" style="min-height:54px;font-size:16.5px">Criar minha conta</a>
      <a class="btn contorno bloco" href="#/entrar">Já tenho conta</a>
      <button type="button" class="btn google bloco" data-a="google" data-google hidden>${icon("google")}Continuar com Google</button>
      ${api.modo === "demo" ? `<p class="dica">Modo demonstração: os dados ficam só neste aparelho.</p>` : ""}
    </div></section>`, depois: mostrarGoogle, acoes: { google: entrarGoogle } };
}

// "Continuar com Google" só aparece se o provedor Google estiver ligado no Supabase
function mostrarGoogle(t) { api.googleDisponivel?.().then((ok) => { if (ok) t.querySelectorAll("[data-google]").forEach((e) => (e.hidden = false)); }).catch(() => {}); }
async function entrarGoogle(el) { el.classList.add("carregando"); try { await api.entrarComGoogle(); } finally { setTimeout(() => el.classList.remove("carregando"), 4000); } }
const traduz = (e) => e.message || "Algo deu errado. Tente de novo.";
async function enviar(form, fn) {
  const btn = form.querySelector("button[type=submit]"), err = form.querySelector(".erro");
  err.textContent = ""; btn.classList.add("carregando");
  try { await fn(); } catch (e) { err.textContent = traduz(e); } finally { btn.classList.remove("carregando"); }
}

export function entrar() {
  return { semBarra: true, html: `<header class="topo"><a class="ibtn liso" href="#/boas-vindas" data-voltar aria-label="Voltar">${icon("back")}</a></header>
    <form class="auth" data-a="entrar" novalidate>${marca()}
      <h2 style="font-size:24px;font-weight:800">Entrar</h2>${avisoDemo()}
      <label class="campo"><span>E-mail ou usuário</span><input class="entrada" name="email" type="text" autocomplete="username" autocapitalize="none" spellcheck="false" required placeholder="voce@email.com ou seu.usuario"></label>
      <label class="campo"><span>Senha</span><input class="entrada" name="senha" type="password" autocomplete="current-password" required minlength="6" placeholder="Sua senha"></label>
      <p class="erro" role="alert"></p>
      <button class="btn bloco" type="submit">Entrar</button>
      <div class="ou" data-google hidden><span>ou</span></div><button type="button" class="btn google bloco" data-a="google" data-google hidden>${icon("google")}Continuar com Google</button>
      <a class="dica" style="text-align:center" href="#/recuperar">Esqueci minha senha</a>
      <p class="dica" style="text-align:center">Não tem conta? <a href="#/cadastrar" style="color:var(--azul);font-weight:700">Criar conta</a></p>
    </form>`,
    depois: mostrarGoogle,
    acoes: { google: entrarGoogle, entrar: (f) => enviar(f, async () => {
      const d = new FormData(f); const id = String(d.get("email")).trim().replace(/^@/, "");
      if (!id) throw new Error("Digite seu e-mail ou nome de usuário."); if (!String(d.get("senha"))) throw new Error("Digite sua senha.");
      await api.entrar({ email: id.includes("@") ? id : id.toLowerCase(), senha: String(d.get("senha")) });
      await aoEntrar(); trocar("#/inicio");
    }) } };
}

export function cadastrar() {
  return { semBarra: true, html: `<header class="topo"><a class="ibtn liso" href="#/boas-vindas" data-voltar aria-label="Voltar">${icon("back")}</a></header>
    <form class="auth" data-a="cadastrar" novalidate>${marca()}
      <h2 style="font-size:24px;font-weight:800">Criar conta</h2>${avisoDemo()}
      <label class="campo"><span>Seu nome</span><input class="entrada" name="nome" autocomplete="name" required maxlength="60" placeholder="Como as pessoas te conhecem"></label>
      <label class="campo"><span>Nome de usuário</span><input class="entrada" name="usuario" autocomplete="username" autocapitalize="none" required maxlength="30" pattern="[a-z0-9_.]{3,30}" placeholder="ex.: maria.silva"></label>
      ${campoCidadeHTML({ rotulo: "Sua cidade (opcional)", vazio: "Escolher cidade", nenhuma: "Prefiro não dizer" })}
      <label class="campo"><span>E-mail</span><input class="entrada" name="email" type="email" autocomplete="email" inputmode="email" required placeholder="voce@email.com"></label>
      <label class="campo"><span>Senha</span><input class="entrada" name="senha" type="password" autocomplete="new-password" required minlength="8" placeholder="Pelo menos 8 caracteres"></label>
      <label class="campo"><span>Data de nascimento</span><input class="entrada" name="nascimento" type="date" required min="1900-01-01" max="${maxNasc()}"><small class="dica">A Clareira é só para maiores de 18 anos. Não aparece no seu perfil.</small></label>
      <label style="display:flex;gap:10px;align-items:flex-start;font-size:13.5px;color:var(--tinta-2)"><input type="checkbox" name="aceito" required style="margin-top:3px;width:18px;height:18px;accent-color:var(--azul)">
        <span>Tenho 18 anos ou mais e li e aceito os <a href="#/termos" style="color:var(--azul);font-weight:700">Termos de Uso</a> e a <a href="#/politica-privacidade" style="color:var(--azul);font-weight:700">Política de Privacidade</a>.</span></label>
      <p class="erro" role="alert"></p>
      <button class="btn bloco" type="submit">Criar conta</button>
      <div class="ou" data-google hidden><span>ou</span></div><button type="button" class="btn google bloco" data-a="google" data-google hidden>${icon("google")}Continuar com Google</button>
      <p class="dica" style="text-align:center">Já tem conta? <a href="#/entrar" style="color:var(--azul);font-weight:700">Entrar</a></p>
    </form>`,
    depois: (t) => { mostrarGoogle(t); // guarda o que já foi digitado (para ler os Termos e voltar sem perder)
      const f = t.querySelector("form"); let g = {}; try { g = JSON.parse(sessionStorage.getItem("clareira-cad") || "{}"); } catch { /* nada */ }
      for (const k of ["nome", "usuario", "email", "nascimento"]) if (g[k] && f[k]) f[k].value = g[k];
      f.addEventListener("input", () => sessionStorage.setItem("clareira-cad", JSON.stringify({ nome: f.nome.value, usuario: f.usuario.value, email: f.email.value, nascimento: f.nascimento.value }))); },
    acoes: { google: entrarGoogle, cadastrar: (f) => enviar(f, async () => {
      const d = new FormData(f); const nome = String(d.get("nome")).trim(), usuario = String(d.get("usuario")).trim().toLowerCase(), email = String(d.get("email")).trim(), senha = String(d.get("senha"));
      if (!nome) throw new Error("Digite seu nome.");
      if (!/^[a-z0-9_.]{3,30}$/.test(usuario)) throw new Error("Usuário: use 3 a 30 letras minúsculas, números, ponto ou _.");
      if (!/^\S+@\S+\.\S+$/.test(email)) throw new Error("Digite um e-mail válido.");
      if (senha.length < 8) throw new Error("A senha precisa ter pelo menos 8 caracteres.");
      const nascimento = String(d.get("nascimento") || "");
      if (!/^\d{4}-\d{2}-\d{2}$/.test(nascimento)) throw new Error("Informe sua data de nascimento.");
      if (nascimento > maxNasc()) throw new Error("A Clareira é só para maiores de 18 anos.");
      if (!d.get("aceito")) throw new Error("Para criar a conta, aceite os Termos de Uso e a Política de Privacidade.");
      const r = await api.cadastrar({ email, senha, nome, usuario, cidadeId: +d.get("cidade_id") || null, nascimento, aceitouTermos: true });
      sessionStorage.removeItem("clareira-cad");
      if (r.precisaConfirmar) { $("#tela").innerHTML = confirmeEmail(email); return; }
      await api.sessao(); await aoEntrar(); toast("Conta criada! Bem-vinda(o) 💙"); trocar("#/inicio");
    }) } };
}
const confirmeEmail = (email) => `<div class="vazio" style="padding-top:90px">${icon("check")}<b>Confirme seu e-mail</b><p>Enviamos um link para <b>${esc(email)}</b>. Abra o e-mail, toque no link e depois entre na Clareira.</p><a class="btn" href="#/entrar">Ir para Entrar</a></div>`;

export function recuperar() {
  return { semBarra: true, html: `<header class="topo"><a class="ibtn liso" href="#/entrar" data-voltar aria-label="Voltar">${icon("back")}</a><h1>Recuperar senha</h1></header>
    <form class="auth" data-a="recuperar" novalidate><p class="dica" style="font-size:14.5px">Digite o e-mail da sua conta. Vamos enviar um link para você criar uma senha nova.</p>
      <label class="campo"><span>E-mail</span><input class="entrada" name="email" type="email" required autocomplete="email"></label>
      <p class="erro" role="alert"></p><button class="btn bloco" type="submit">Enviar link</button></form>`,
    acoes: { recuperar: (f) => enviar(f, async () => { await api.recuperarSenha(String(new FormData(f).get("email")).trim()); toast("Se o e-mail tiver conta, o link chega em instantes."); location.hash = "#/entrar"; }) } };
}
export function novaSenha() {
  return { semBarra: true, html: `<header class="topo"><a class="ibtn liso" href="${api.eu() ? "#/ajustes" : "#/boas-vindas"}" data-voltar aria-label="Voltar">${icon("back")}</a><h1>${api.eu() ? "Trocar senha" : "Nova senha"}</h1></header>
    <form class="auth" data-a="novaSenha" novalidate><label class="campo"><span>Senha nova</span><input class="entrada" name="senha" type="password" minlength="6" required autocomplete="new-password"></label>
    <p class="erro" role="alert"></p><button class="btn bloco" type="submit">Salvar senha</button></form>`,
    acoes: { novaSenha: (f) => enviar(f, async () => { const s = String(new FormData(f).get("senha")); if (s.length < 6) throw new Error("A senha precisa ter pelo menos 6 caracteres."); await api.trocarSenha(s); toast("Senha alterada"); voltar("#/ajustes"); }) } };
}
export const maxNasc = () => { const d = new Date(); d.setFullYear(d.getFullYear() - 18); return d.toISOString().slice(0, 10); };
export async function sair() { await api.sair(); aoSair(); trocar("#/boas-vindas"); }
