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

### Novo na versão 0.4
- **Perfil novo (estilo Instagram)**: @usuário no topo com ☰, foto com **nota de 24 h** em balão ("Pergunte algo aos amigos...") e **+** para Clarão, posts · seguidores · seguindo, bio, **links** (WhatsApp, site), **Seu painel** (visitas ao perfil em 30 dias), **Editar perfil · Compartilhar perfil · 👤+** (sugestões), **Encontrar pessoas** (com o motivo, Seguir e ×), **Destaques** (Clarões guardados) e abas **grade · Lampejos · repostados · marcados · salvos**.
- **Editar perfil completo**: trocar foto, nome, @usuário, bio com contador, localização, site, WhatsApp, data de nascimento ("15 de maio de 1995"), gênero e **conta privada**.
- **Conta privada de verdade**: quem não segue vê só o perfil básico; "Seguir" vira **pedido** (Solicitado), você **aceita ou recusa** em Pedidos para seguir. Garantido pelo banco (RLS), não só pela tela.
- **Encontros** (agenda): criar (capa, dia, hora, local ou link, cidade, grupo), **Vou / Talvez**, quem vai, conversa do encontro, lembrete 1 dia antes, adicionar à agenda (.ics), compartilhar. Entradas: **Grupos**, página do grupo e **+ → Encontro**.
- **Até 10 fotos por post** (carrossel com contador e pontinhos), **marcar pessoas**, **repostar** e **salvar** (aba Salvos no seu perfil).
- **Áudio nas conversas estilo WhatsApp**: segure o 🎤 para gravar, deslize ← para cancelar, deslize ↑ para travar, ouça antes de mandar, ondas do áudio e velocidade **1× / 1,5× / 2×**.
- **Ajustes novos**: notificações por tipo, **push**, quem pode mandar mensagem / comentar, idioma, sobre, termos, política de privacidade e **excluir conta**.
- **Conta suspensa**: aviso + **pedido de revisão**; a moderação vê em **Pedidos de revisão**. Alerta por **e-mail** para a moderação (Edge Function `alerta-moderacao`, Resend).
- **Push** (Web Push no site/PWA + FCM no app Android) com a Edge Function `enviar-push`.
- **Entrar com Google** (aparece sozinho quando o Google está ligado no Supabase; no APK volta pelo link `br.clareira.app://entrar`).
- **Tela de abertura** azul com a folha animada (site e APK). Grupos com **Explorar** acima de **Meus grupos**; Início sem a caixa "No que você está pensando?".

**Atenção:** esta versão tem a migração `20261129000005_perfil_encontros.sql`. Rode de novo o **`supabase/setup-completo.sql`** no SQL Editor (seguro repetir; só acrescenta).

📱 **Google, push, alerta por e-mail, moderação e domínio próprio:** veja o passo a passo pelo celular em [`docs/GUIA-CONFIGURAR-PELO-CELULAR.md`](docs/GUIA-CONFIGURAR-PELO-CELULAR.md).

### Novo na versão 0.3: Lampejos, câmera, voltar e telas compactas
- **Lampejos**: vídeos curtos (até 60 s) em tela cheia, um por vez — arraste para cima/baixo, tocam sozinhos (toque para pausar, botão de som no topo). Na direita: **curtir, comentar, enviar e salvar** com os números; embaixo: autor, **Seguir**, legenda e visualizações. Abas *Para você · Seguindo*. Entrada pelo ícone ▶ no topo do Início (a barra de 5 itens continua igual) e pelo **+ → Lampejo**.
- **Câmera** (inspirada no Instagram): fechar, **flash** (quando o celular deixa), **virar câmera**, **duração 15/30/60 s**, **velocidade 0,5x/1x/2x**, **temporizador 3/10 s**, **efeitos** (Natural, Vívido, P&B, Sépia, Frio, Quente, Noite), **adicionar áudio do celular** (toca e entra no vídeo), microfone liga/desliga, **escolher da galeria** e o disparo grande com anel de progresso. Modo **LAMPEJO** ou **CLARÃO**. Depois: revisar, legenda e publicar.
- Para caber no plano grátis (1 GB de arquivos): o vídeo é gravado em **até 720p, ~1,5 Mbps, no máximo 60 s** (~11 MB por minuto). Vídeo da galeria maior que isso é refeito no próprio celular antes de subir.
- **Voltar de verdade**: cada tela vira uma entrada no histórico. O gesto/botão voltar do Android volta para a tela anterior (conversa → Mensagens, Trocar senha → Ajustes…) e só sai do app no Início. No APK isso usa o plugin `@capacitor/app`. Toda tela que não é da barra tem a **seta ← no topo à esquerda**.
- **Telas mais compactas**: topo fino (logo menor, sem o slogan no Início), Clarões menores, posts de ponta a ponta, avatar 38–40 px, texto 14,5 px, barra de baixo com 56 px e + menor, botões e linhas de Ajustes mais baixos, perfil no estilo Instagram.

**Atenção:** esta versão tem a migração `20261129000004_lampejos.sql`. Rode de novo o **`supabase/setup-completo.sql`** no SQL Editor (pode rodar quantas vezes quiser; não apaga nada).

### Novo na etapa de segurança + Clarões
- **Clarões**: foto, vídeo ou áudio que fica **24 horas** no topo do Início de quem te segue e some sozinho. Tela cheia com barrinhas de tempo, toque para avançar/voltar, anel azul (novo) ou cinza (já visto) e **lista de quem viu** para o dono.
- **Denunciar** post, comentário, mensagem, perfil ou Clarão, com 7 motivos e detalhes (a pessoa não sabe quem denunciou).
- **Bloquear / desbloquear**: quem você bloqueia não vê seu perfil nem seus posts, não te manda mensagem, não comenta nem curte, e some do seu Início. Bloquear desfaz o seguir nos dois sentidos.
- **Silenciar**: tira a pessoa do seu Início sem ela saber (o perfil continua aberto).
- **Moderação** (Ajustes → Moderação, só para quem é da equipe): fila de denúncias abertas/resolvidas, **ocultar** ou **restaurar** conteúdo, **descartar** a denúncia ou **suspender** a conta. Conteúdo oculto continua visível só para o autor (com aviso) e para a moderação.
- **Admin de grupo**: editar nome/descrição/capa/aberto-fechado, **adicionar** pessoas pela busca, **tornar admin / tirar admin**, **remover** membros (o dono não pode ser removido) e **apagar posts e comentários** do grupo.
- Ajustes → **Bloqueados e silenciados** para desfazer.

**Ficou para depois:** chamadas de áudio e vídeo, "online agora", comunidades por cidade, enquetes, transcrição de áudio, música/figurinhas nos Clarões, selo de verificado e lives.

### Como colocar alguém na moderação
No Supabase, abra **SQL Editor** e rode (trocando o e-mail da conta):

```sql
update public.perfis set moderador = true
where id = (select id from auth.users where email = 'email.da.pessoa@exemplo.com');
```

Ou pelo @usuário (sempre minúsculo, pode ter ponto e _): `update public.perfis set moderador = true where usuario = 'seu.usuario';`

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
npm run build            # gera a pasta dist/ para publicar (usa .env.production = Supabase de verdade)
npm run build:demo       # gera dist-demo/ em modo demonstração (sem servidor), para testar
```

## Testes

- `npm run teste:rls` — cria um banco Postgres local, aplica as migrações e roda as migrações duas vezes + o `setup-completo.sql` por cima (para provar que dá para repetir) e confere 176 regras de segurança (RLS), incluindo bloqueio, silenciar, denúncias, moderação, admin de grupo, Clarões, Lampejos, conta privada, Encontros, reposts/marcações, painel, revisão de suspensão e excluir conta.
- `npm run build:demo && npm run preview:demo`, depois `npm run teste:app -- http://localhost:4173/` — abre o Chrome como celular (390×844, toque) e testa o fluxo completo com duas pessoas: cadastro, posts de foto/vídeo/áudio, perfil, grupo, seguir, curtir, comentar, mensagens com foto e áudio, notificações, temas, Clarões (publicar, ver, visualizações), **voltar** (seta e gesto, link direto), **Lampejos e câmera** (gravar, efeito, galeria, publicar, curtir, salvar, visualização), denúncias, moderação, silenciar, bloquear/desbloquear e admin de grupo.
- **Nunca** rode o `teste:app` contra o build de produção: ele cria contas e posts. O teste agora se recusa a rodar se o app apontar para um `*.supabase.co`.
- `npm run teste:e2e` — sobe um "Supabase de mentira" local (login + PostgREST + arquivos) para testar o app no modo real sem conta. Gere o app com `VITE_SUPABASE_URL=http://127.0.0.1:54321` e a chave que ele mostra.

- `node ferramentas/testar-v04.mjs <url> [prints] [--separar]` — novidades da 0.4 (perfil, editar perfil, conta privada com duas pessoas, carrossel, salvos, repost, Encontros, ajustes); `node ferramentas/testar-audio.mjs` — áudio das conversas (segurar, cancelar, travar, prévia, velocidade).
- Edge Functions: `deno test -A --config supabase/functions/deno.json supabase/functions/testes/` (FCM, textos, e-mail de moderação ponta a ponta) e `supabase/functions/testes/enviar-push-local.mjs` (Web Push de verdade contra o banco local: cifra, preferências, bloqueio, inscrição vencida). `node ferramentas/juntar-funcoes.mjs` gera as versões de colar no painel (`supabase/functions/painel/`).

## App Android (APK)

O app instalável é o mesmo app do site, empacotado com [Capacitor](https://capacitorjs.com). Ele usa o Supabase de produção (`.env.production`).

```bash
npm install
sh ferramentas/gerar-apk.sh     # precisa de JDK 21 e Android SDK (platforms;android-36, build-tools;36.0.0) em ANDROID_HOME
# APK: android/app/build/outputs/apk/debug/app-debug.apk
```

Push no APK: coloque o `google-services.json` do Firebase na raiz do projeto antes de gerar (o script liga o FCM sozinho; o arquivo não vai para o Git).

O APK gerado assim é de **teste (debug)**: instala por arquivo no celular (permitir "instalar apps desconhecidos"). Para a **Play Store** é preciso um APK/AAB assinado com uma chave sua (keystore) e uma conta de desenvolvedor Google Play.

No celular também dá para instalar direto pelo site: abra https://blackfieldx9ops.github.io/clareira-app/ no Chrome → menu ⋮ → **Instalar app** (ou "Adicionar à tela inicial").

## Pastas

- `src/` — telas (`telas/`), visual (`estilo.css`), mídia (`midia.js`) e conexão com o servidor (`api/supabase.js` e `api/demo.js`)
- `supabase/migrations/` — banco em etapas; `supabase/setup-completo.sql` — tudo junto para colar (gerado por `npm run banco:setup`)
- `public/` — ícones, manifesto do app e imagens de demonstração (fictícias)
- `binarios/` — imagens, ícones, fonte e mídias de teste guardadas em texto; `npm run dev`/`build` recriam os arquivos sozinhos (para trocar uma imagem: coloque o arquivo e rode `node ferramentas/binarios.mjs empacotar`)
- `supabase/functions/` — Edge Functions (`enviar-push`, `alerta-moderacao`); `painel/` = versões de arquivo único para colar no painel
- `docs/` — guias (configurar pelo celular)
- `ferramentas/` — scripts de teste
