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

### Novo na etapa de segurança + Clarões
- **Clarões**: foto, vídeo ou áudio que fica **24 horas** no topo do Início de quem te segue e some sozinho. Tela cheia com barrinhas de tempo, toque para avançar/voltar, anel azul (novo) ou cinza (já visto) e **lista de quem viu** para o dono.
- **Denunciar** post, comentário, mensagem, perfil ou Clarão, com 7 motivos e detalhes (a pessoa não sabe quem denunciou).
- **Bloquear / desbloquear**: quem você bloqueia não vê seu perfil nem seus posts, não te manda mensagem, não comenta nem curte, e some do seu Início. Bloquear desfaz o seguir nos dois sentidos.
- **Silenciar**: tira a pessoa do seu Início sem ela saber (o perfil continua aberto).
- **Moderação** (Ajustes → Moderação, só para quem é da equipe): fila de denúncias abertas/resolvidas, **ocultar** ou **restaurar** conteúdo, **descartar** a denúncia ou **suspender** a conta. Conteúdo oculto continua visível só para o autor (com aviso) e para a moderação.
- **Admin de grupo**: editar nome/descrição/capa/aberto-fechado, **adicionar** pessoas pela busca, **tornar admin / tirar admin**, **remover** membros (o dono não pode ser removido) e **apagar posts e comentários** do grupo.
- Ajustes → **Bloqueados e silenciados** para desfazer.

**Ficou para depois:** Encontros, notificações push, chamadas de áudio e vídeo, "online agora", posts salvos, várias fotos por post, recurso contra suspensão e configurações avançadas.

### Como colocar alguém na moderação
No Supabase, abra **SQL Editor** e rode (trocando o @usuário):

```sql
update public.perfis set moderador = true where usuario = 'seu_usuario';
```

Para tirar: o mesmo comando com `false`. (No modo demonstração, a primeira conta criada no aparelho já é da moderação.)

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
3. **Já rodou uma versão antiga?** Pode rodar o arquivo novo por cima: ele é seguro para repetir (não apaga dados) e só acrescenta o que falta (bloqueios, denúncias, moderação, Clarões).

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

- `npm run teste:rls` — cria um banco Postgres local, aplica as migrações e roda as migrações duas vezes + o `setup-completo.sql` por cima (para provar que dá para repetir) e confere 92 regras de segurança (RLS), incluindo bloqueio, silenciar, denúncias, moderação, admin de grupo e Clarões.
- `npm run teste:app -- http://localhost:4173/` — abre o Chrome como celular (390×844, toque) e testa o fluxo completo com duas pessoas: cadastro, posts de foto/vídeo/áudio, perfil, grupo, seguir, curtir, comentar, mensagens com foto e áudio, notificações, temas, Clarões (publicar, ver, visualizações), denúncias, moderação, silenciar, bloquear/desbloquear e admin de grupo.
- `npm run teste:e2e` — sobe um "Supabase de mentira" local (login + PostgREST + arquivos) para testar o app no modo real sem conta. Gere o app com `VITE_SUPABASE_URL=http://127.0.0.1:54321` e a chave que ele mostra.

## App Android (APK)

O app instalável é o mesmo app do site, empacotado com [Capacitor](https://capacitorjs.com). Ele usa o Supabase de produção (`.env.production`).

```bash
npm install
sh ferramentas/gerar-apk.sh     # precisa de JDK 21 e Android SDK (platforms;android-36, build-tools;36.0.0) em ANDROID_HOME
# APK: android/app/build/outputs/apk/debug/app-debug.apk
```

O APK gerado assim é de **teste (debug)**: instala por arquivo no celular (permitir "instalar apps desconhecidos"). Para a **Play Store** é preciso um APK/AAB assinado com uma chave sua (keystore) e uma conta de desenvolvedor Google Play.

No celular também dá para instalar direto pelo site: abra https://blackfieldx9ops.github.io/clareira-app/ no Chrome → menu ⋮ → **Instalar app** (ou "Adicionar à tela inicial").

## Pastas

- `src/` — telas (`telas/`), visual (`estilo.css`), mídia (`midia.js`) e conexão com o servidor (`api/supabase.js` e `api/demo.js`)
- `supabase/migrations/` — banco em etapas; `supabase/setup-completo.sql` — tudo junto para colar (gerado por `npm run banco:setup`)
- `public/` — ícones, manifesto do app e imagens de demonstração (fictícias)
- `binarios/` — imagens, ícones, fonte e mídias de teste guardadas em texto; `npm run dev`/`build` recriam os arquivos sozinhos (para trocar uma imagem: coloque o arquivo e rode `node ferramentas/binarios.mjs empacotar`)
- `ferramentas/` — scripts de teste
