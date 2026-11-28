# Clareira — app (MVP)

Rede social brasileira para **se encontrar, conversar e postar fotos, vídeos e áudios**. Tudo em português.

Este é o **app de verdade** (fase 3). O protótipo visual continua em https://blackfieldx9ops.github.io/ — ele não foi trocado.

## O que já tem

- Criar conta e entrar com **e-mail e senha** (e "esqueci a senha")
- **Perfil**: foto, nome, @usuário, bio, editar; seguidores e seguindo
- **Postar** foto, vídeo ou áudio (de arquivo ou gravado na hora) com legenda
- **Início** em ordem cronológica (mais novo primeiro), com filtros *Tudo · Meus grupos · Quem eu sigo*
- **Curtir** e **comentar**
- **Seguir** pessoas e buscar por nome ou @
- **Grupos**: criar (aberto ou fechado), entrar, sair, posts do grupo e **chat do grupo**
- **Mensagens** 1:1 e em grupo, **em tempo real**, com envio de **foto, vídeo e áudio gravado**
- **Notificações** no app: curtidas, comentários, novos seguidores e entradas no grupo
- Tema **claro / escuro / sistema**, barra *Início · Grupos · + · Mensagens · Perfil*
- Funciona como **app no celular** (PWA: "Adicionar à tela inicial")

**Ficou para depois:** Clarões, Encontros, ferramentas de admin de grupo (convidar, remover, editar), denúncias e moderação, notificações push, chamadas de áudio e vídeo, "online agora", posts salvos, várias fotos por post e configurações avançadas.

## Como funciona (tecnologia)

- **Front:** Vite + JavaScript puro (sem framework), visual do protótipo v5
- **Back:** [Supabase](https://supabase.com) — login (Auth), banco Postgres com **RLS** (cada pessoa só vê/edita o que pode), arquivos (Storage) e tempo real (Realtime)
- **Modo demonstração:** sem Supabase configurado, o app roda sozinho no navegador (dados de mentira, ficam só no aparelho). Contas de teste: `nina@demo.clareira` / `demo123`

## Passo a passo para ligar o app de verdade

### 1. Criar o projeto no Supabase (só você pode fazer)
1. Entre em https://supabase.com e crie uma conta (pode ser com o GitHub).
2. **New project** → nome `clareira` → crie uma senha forte do banco (guarde) → região **South America (São Paulo)** → **Create**.

### 2. Criar o banco
1. No projeto, abra **SQL Editor** → **New query**.
2. Abra o arquivo [`supabase/setup-completo.sql`](supabase/setup-completo.sql), copie **tudo**, cole e clique **Run**. Deve aparecer "Success".

### 3. Ajustar o login
Em **Authentication → URL Configuration**:
- **Site URL:** `https://blackfieldx9ops.github.io/clareira-app/`
- **Redirect URLs:** adicione `https://blackfieldx9ops.github.io/clareira-app/**` e `http://localhost:5173/**`

Em **Authentication → Sign In / Providers → Email**: deixe **Email** ligado. "Confirm email" ligado = a pessoa precisa clicar no e-mail antes de entrar (mais seguro). O envio de e-mails grátis do Supabase é limitado; para lançar ao público, configure um SMTP próprio em **Authentication → Emails → SMTP**.

### 4. Pegar as duas chaves
Em **Project Settings → API** (ou **Connect**):
- **Project URL** — algo como `https://abcdefgh.supabase.co`
- **anon public** key (ou **Publishable key**, `sb_publishable_...`)

Essas duas podem ficar no app (são públicas; a segurança vem do RLS). **Nunca** use a `service_role` / `secret` no app.

### 5. Publicar no GitHub Pages
No repositório `clareira-app` no GitHub:
1. **Settings → Pages → Build and deployment → Source: GitHub Actions**
2. **Settings → Secrets and variables → Actions → Variables → New repository variable**:
   - `VITE_SUPABASE_URL` = a Project URL
   - `VITE_SUPABASE_ANON_KEY` = a anon/publishable key
3. **Actions → Publicar no GitHub Pages → Run workflow**. Em 1–2 minutos o app fica em `https://blackfieldx9ops.github.io/clareira-app/`.

Depois disso, cada mudança enviada para a `main` publica sozinha.

## Rodar no computador

```bash
npm install
cp .env.example .env     # cole a URL e a chave; sem .env roda em modo demonstração
npm run dev              # abre em http://localhost:5173
npm run build            # gera a pasta dist/ para publicar
```

## Testes

- `npm run teste:rls` — cria um banco Postgres local, aplica as migrações e confere 31 regras de segurança (RLS).
- `npm run teste:app -- http://localhost:4173/` — abre o Chrome como celular (390×844, toque) e testa o fluxo completo com duas pessoas: cadastro, posts de foto/vídeo/áudio, perfil, grupo, seguir, curtir, comentar, mensagens com foto e áudio, notificações e temas.
- `npm run teste:e2e` — sobe um "Supabase de mentira" local (login + PostgREST + arquivos) para testar o app no modo real sem conta. Gere o app com `VITE_SUPABASE_URL=http://127.0.0.1:54321` e a chave que ele mostra.

## Pastas

- `src/` — telas (`telas/`), visual (`estilo.css`), mídia (`midia.js`) e conexão com o servidor (`api/supabase.js` e `api/demo.js`)
- `supabase/migrations/` — banco em etapas; `supabase/setup-completo.sql` — tudo junto para colar (gerado por `npm run banco:setup`)
- `public/` — ícones, manifesto do app e imagens de demonstração (fictícias)
- `binarios/` — imagens, ícones, fonte e mídias de teste guardadas em texto; `npm run dev`/`build` recriam os arquivos sozinhos (para trocar uma imagem: coloque o arquivo e rode `node ferramentas/binarios.mjs empacotar`)
- `ferramentas/` — scripts de teste
