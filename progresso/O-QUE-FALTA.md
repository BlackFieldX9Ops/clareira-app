# Clareira: o que já foi feito e o que falta

*Atualizado em 05/12/2026 (horário de Brasília). Este arquivo é atualizado a cada etapa.*

App no ar: https://blackfieldx9ops.github.io/clareira-app/ · Repositório: https://github.com/BlackFieldX9Ops/clareira-app

---

## ✅ Já feito

### v0.1–v0.2: base
- Conta com e-mail e senha, perfil, seguir, Início em ordem cronológica, curtir, comentar.
- Posts com foto, vídeo e áudio. Grupos com chat. Mensagens em tempo real. Notificações.
- Tema claro/escuro. Funciona como app no celular (PWA). Primeiro APK.

### Etapa de segurança + Momentos
- Momentos (somem em 24 h), denunciar, bloquear, silenciar.
- Moderação (ocultar, suspender) e admin de grupo.

### v0.3
- Reels (vídeos curtos) e câmera com efeitos.
- Voltar de verdade (gesto do Android).
- Telas mais compactas.

### v0.4 (no ar desde 29/11, 05:10)
- **Perfil novo**, estilo Instagram:
  - nota de 24 h;
  - Seu painel;
  - Encontrar pessoas;
  - destaques;
  - abas.
- **Editar perfil** completo e **conta privada** (pedidos para seguir).
- **Encontros**:
  - criar e marcar Vou/Talvez;
  - conversa do encontro;
  - lembrete 1 dia antes;
  - adicionar à agenda.
- **Posts**:
  - até 10 fotos por post;
  - marcar pessoas, repostar e salvar.
- **Áudio nas conversas**, estilo WhatsApp: segurar, deslizar para cancelar, travar, prévia, velocidade.
- **Ajustes**:
  - notificações por tipo;
  - quem pode mandar mensagem e comentar;
  - termos e privacidade;
  - excluir conta.
- **Conta suspensa** pode pedir revisão.
- **Tela de abertura** azul com a folha.
- **Prontos no código, esperando configuração do Carlos**:
  - entrar com Google;
  - notificações push;
  - e-mail de alerta para a moderação.
- **APK 0.4.**

### v0.5 (no ar desde 29/11, 11:34; APK 0.5)
- **Comunidades por cidade**:
  - cidade escolhida no cadastro e em Editar perfil, a partir da lista do IBGE com os 5.571 municípios;
  - aba **Minha cidade** no Início com **Minha cidade · Região · Brasil**, lembrada por pessoa (a Região é a "região imediata" do IBGE);
  - posts e Encontros marcados com cidade (vem a sua; dá para escolher "não marcar cidade");
  - respeita conta privada, bloqueio, silenciados, posts ocultos e contas suspensas.
- **Enquetes** em posts e grupos: 2 a 4 opções, de 1 hora a 7 dias, 1 voto por pessoa, voto secreto, barras de resultado depois do voto.
- **Áudio que vira texto** ("Ver texto") nos posts de áudio e nas mensagens de voz.
- **Selo de verificado**: só a moderação dá ou tira (menu ⋯ do perfil). Aparece nos posts, comentários, perfil, listas de pessoas, conversa, Encontros e Reels.
- **Banco**:
  - migração 6 (cidades, enquetes, texto do áudio, selo): **rodada** (5.571 cidades);
  - migração 7 (nome da música dos Momentos em coluna própria): **rodada** (conferido só lendo).
- **Testes** (29/11, todos passando):
  - segurança do banco (todas as migrações, incluindo a 6 e a 7);
  - demonstração: app geral 124, v0.4 35, visual 25, v0.5 39, áudio 10;
  - Supabase local (no computador, nunca no banco de verdade): app geral 124, v0.4 35, v0.5 38;
  - Edge Functions: 6.
- **Sobre o áudio que vira texto (o que funciona de verdade)**:
  - O navegador escreve o texto **enquanto você grava**. Funciona no Chrome e no Edge do computador.
  - No Chrome do Android pode falhar, porque o microfone fica ocupado com a gravação.
  - **No APK não funciona**: o WebView do Android não tem reconhecimento de voz.
  - Áudio enviado como arquivo não vira texto no navegador.
  - Opção de servidor: a Edge Function `transcrever` (pronta, **desligada**). Para ligar, precisa de um serviço compatível com Whisper (por exemplo, um servidor seu com faster-whisper, que é grátis) e publicar o app com `VITE_TRANSCRICAO=1`.
- Música do celular (trecho de 15 s) e figurinhas arrastáveis nos Momentos.
- Ajustes agrupados, com busca e sem animação ao tocar.
- Abertura de 2 segundos.
- **APK 0.5.0** (versionCode 5).

### v0.6.2: Início "Para você", mídia como no Instagram e nomes simples (no ar desde 05/12; APK 0.6.2)
- **Bug do Início (post do Carlos não aparecia no celular do irmão)**: o Início só mostrava posts de quem você segue, das suas conexões e dos seus grupos. Quem não seguia o Carlos nunca via o post, mesmo público. O vídeo e o Storage estavam certos (bucket `posts` é público). Não havia moderação pendente nem cache.
  - Agora o Início tem **Para você** (abre nele): posts públicos recentes de qualquer pessoa, mais tudo de quem você segue, conexões e grupos. E **Seguindo**: só você e quem você segue. Os chips ficaram: Para você · Seguindo · Minha cidade · Meus grupos.
  - Continua valendo, pela RLS: conta privada só para seguidores aprovados, "Só conexões", bloqueio, silenciados, ocultos pela moderação e contas desativadas ou em exclusão.
  - Ordem: do mais novo para o mais antigo. O ranking por interesses vem na v0.8.
- **Mídia do post**: ponta a ponta, na proporção natural com limites. Foto entre 1,91:1 (deitada) e 4:5 (em pé). Vídeo até 9:16 (em pé, mais alto que a foto). Sempre preenche a caixa (cover), sem faixas pretas. Vídeo sem os controles do navegador: toque dá play/pausa, botão de som embaixo à direita, começa sem som. O carrossel segue a 1ª foto.
- **Nomes simples**: "Clarões" agora são **Momentos** e "Lampejos" agora são **Reels** em todas as telas, nos 3 idiomas (pt/en/es), nos avisos do push, no guia e nos textos das artes da Play Store. As tabelas do banco continuam com os nomes antigos (`claroes`, `lampejo`).
- **Banco**: migração 9 (`supabase/migrations/20261205000009_feed_para_voce.sql`, também em `supabase/v062-em-partes/parte-8-feed-para-voce.sql`, ~7 KB). O app antigo continua funcionando com ela e o app novo funciona com o banco antigo (sem o Para você). **Rodada pelo Carlos em 05/12** (conferido só lendo: versão do banco 9).
- **Testes**: banco 15 novos (`supabase/teste/80_testar_feed.sql`, todas as suítes do banco passando); demonstração `ferramentas/testar-v062.mjs` e as suítes antigas.

### v0.6.1: navegação do perfil e animações (APK 0.6.1; só comportamento, o visual é o mesmo)
- **Abas do perfil** (Posts, Reels, Repostados, Marcados, Sobre, Salvos): trocam só a área de baixo. O topo não é refeito e a rolagem fica onde estava. A aba fica guardada no endereço.
- **Voltar para o perfil** (de Editar perfil, sino, menu ☰, Seu painel, Compartilhar perfil, Ver tudo, Configurações, criar, conversa…): o perfil volta do jeito que estava (aba, rolagem, conteúdo) e se atualiza em segundo plano; só muda o que mudou. Enquanto a nova tela carrega, o perfil fica na frente (sem piscar).
- **Rotação removida**: a folha de opções (Criar, menu ☰, nome da conta) girava 180° ao abrir. Havia dois `@keyframes subir` no CSS e o segundo (da setinha do gravador de áudio) vencia. Agora a folha só sobe (0,2 s) e quem pede menos movimento não vê animação.
- **Abertura (splash) sem espera fixa**: some assim que a sessão foi checada e a primeira tela está pronta (antes: mínimo de 2 s + fade de 0,5 s + o APK com 2 s fixos). Se demorar, continua na tela; por segurança sai em 8 s. No APK: `launchShowDuration` 0 e `SplashScreen.hide()` quando a primeira tela fica pronta.

### v0.6: guia de Configurações do Carlos (no ar desde 04/12; APK 0.6)
- **Configurações novas**: seu nome no topo abre Editar perfil; blocos Sua conta · Quem pode ver · O que você vê · Como você usa · Mais info · Entrar; rodapé com modo (demonstração/conectado) e versão. Sem animação ao tocar.
- **Sua conta**: perfil profissional (cargo, empresa, competências, experiência, formação) na aba **Sobre** e capa; Informações da conta (só leitura); Senha e segurança (senha atual, mínimo 8, botão só libera certo, dicas); **Conexões** (amizade dos dois lados, Aceitar/Recusar, ícone de pessoas ao lado de Mensagem); Salvos.
- **Quem pode ver**: mensagens (Todos/Só conexões/Ninguém), comentar (Todos/Só conexões), permitir compartilhamento, aparecer na pesquisa, ocultar curtidas, público do post (Qualquer pessoa/Só conexões); **Melhores amigos** (⭐, busca, anel verde nos Momentos); contas bloqueadas. Tudo garantido pelo banco (RLS).
- **O que você vê**: conteúdo sensível (Mostrar/Desfocar/Ocultar); contas silenciadas (Reativar); Seu tempo na Clareira (gráfico da semana, média, lembrete de pausa, dicas).
- **Como você usa**: Aparência (Claro/Escuro/Automático + 6 cores, prévia na hora); Notificações por tipo (sininho e push) e filtros na tela de Notificações; Toques e vibração (toque duplo curte com coração); Câmera (grade, espelho, 1080p, pinça = zoom, toque duplo troca); Reprodução e dados (automático, sem som, segurar = som, **Economia de dados**); **Idioma** Português/English/Español, na hora, o app todo.
- **Mais info**: Central de ajuda (perguntas frequentes), Termos e Política (LGPD) completos; cadastro só 18+ com data de nascimento e aceite gravado com data e hora.
- **Entrar**: Sair com confirmação; entrar com **@usuário ou e-mail**; **Excluir conta em 30 dias** (Cancelar exclusão / Esperar os 30 dias / Excluir agora).
- **Outros lugares**: ⋯ do perfil (Compartilhar com link e QR, leitor de QR em Buscar, Melhores amigos, Silenciar, Bloquear, Denunciar anônimo); ao postar (Público, Desativar comentários, Conteúdo sensível); Momento para Melhores amigos; ⋯ do seu post (Fixar até 3, Editar legenda, Excluir); ⋯ do seu Momento (quem viu e reagiu, Apagar); respostas e curtidas em comentários; menções.
- **Banco**: migração 8 (`supabase/migrations/20261204000008_configuracoes_v06.sql`, também em `supabase/v06-em-partes/parte-7-configuracoes.sql`): **rodada** em 04/12 (conferido só lendo).
- **Testes** (04/12, todos passando): banco 317; demonstração: app 124, v0.4 35, v0.5, áudio, **v0.6 69**; Supabase local: v0.6 65 e as suítes antigas; Edge Functions 6.
- Prints 390×844: `/workspace/clareira/prints-v06/`.

---

## 🔧 Em andamento (pedido grande de 05/12, em fases; cada fase vira uma versão)
- **Fase 1 · v0.6.2**: Início Para você/Seguindo, mídia como no Instagram, Momentos e Reels. ✅
- **Fase 2 · v0.7** (segurança e privacidade): conta privada reforçada na RLS (posts, Reels e Momentos), online e "Visto", Solicitações de mensagem, palavras ocultas, quem pode me mencionar, quem responde Momentos, esconder Momentos de pessoas, baixar seus dados (LGPD), 2FA com app autenticador (TOTP), onde você está conectado, trocar @usuário e e-mail com senha, medidor de força da senha, desativar temporariamente.
- **Fase 3 · v0.8** (o que você vê): interesses no Para você, "Não tenho interesse", feed padrão, palavras e #hashtags silenciadas, quem me adiciona em grupos, quem vê minhas listas, arquivo de Momentos e Destaques, notificações de mensagens e Momentos, Não perturbe, limite diário e hora de dormir, busca em bloqueados/silenciados. Push no celular depende do `google-services.json`.
- **Fase 4 · v0.9** (conforto e acessibilidade): tamanho do texto, menos animações, alto contraste, salvar na galeria, qualidade do envio, mensagens temporárias (pg_cron), busca nas Configurações, central de ajuda com o guia e "Relatar um problema", fr/it/de/ja (tradução automática), restaurar dados de exemplo, modo offline, temas novos (paletas e preto AMOLED).
- **Fase 5 · v1.0** (câmera e criação, modelo Instagram): folha Criar, câmera com carrossel de modos, ferramentas de Momento, Novo reel, Novo post, Live (só a tela; transmissão de verdade fica para depois), visualizador de Reels, comentários sobre o vídeo, Editar perfil novo.

---

## ⏳ Esperando o Carlos (passo a passo em `docs/GUIA-CONFIGURAR-PELO-CELULAR.md`)
1. **Banco**: migração 8 rodada. Conferir se o **pg_cron** está ligado (Database › Extensions) e se existe a tarefa `clareira-excluir-contas` (Integrations › Cron). Se não existir, ligar o pg_cron e rodar a `parte-7` de novo. Essa tarefa faz a exclusão definitiva depois de 30 dias.
   - Opcional: publicar a Edge Function `excluir-contas` (apaga também as fotos e vídeos do Storage) e agendá-la todo dia às 02:30 UTC em Integrations › Cron, com o cabeçalho `x-webhook-secret`.
   - Se um dia precisar montar o banco do zero pelo celular e o `setup-completo.sql` (327 KB) não couber, use as partes de `supabase/v05-em-partes/` (veja o `LEIA-ME.md` de lá).
2. **Entrar com Google**: Google Cloud + Supabase.
3. **Push**:
   - chaves VAPID;
   - Firebase (`google-services.json`, para o APK);
   - Edge Function `enviar-push` e webhooks.
4. **Alerta por e-mail** para a moderação: conta Resend e Edge Function `alerta-moderacao`.
5. **Domínio e e-mail próprios** (opcional, custa cerca de R$ 40/ano): registro.br, Resend, SMTP no Supabase, domínio no GitHub Pages.

## 📋 Fila (depois da v0.6)
- **Encontros**:
  - fotos depois do evento;
  - convidar grupo inteiro;
  - encontros que se repetem;
  - limite de vagas.
- Chamadas de áudio e vídeo.
- Lives.
- "Online agora".
- Ligar a transcrição de áudio pelo servidor (opcional): a Edge Function `transcrever` está pronta; falta um serviço compatível com Whisper e publicar com `VITE_TRANSCRICAO=1`.
- **Fora por enquanto**: Vitrine.

---

## ▶️ Como retomar (para quem continuar o trabalho)
- **Código**: `/workspace/clareira/app` (branch `main`), remoto `BlackFieldX9Ops/clareira-app`.
  - A build `--mode demo` é sempre demonstração, mesmo se o ambiente tiver as variáveis do Supabase.
  - O segundo executor (visual) trabalha em `/workspace/clareira/app-visual`, branch `visual`.
- **Anotações**: `/workspace/clareira/notas/` (v04, v05, v06).
- **Prints e APKs**: `/workspace/clareira/prints-v04/` e `/workspace/clareira/apk/`.
- **Testes**:
  - `npm run teste:rls`: banco local com as regras de segurança.
  - `npm run build:demo` e depois `npx vite preview --outDir dist-demo --port 4173 --host 127.0.0.1`. Em seguida:
    - `node ferramentas/testar-app.mjs http://127.0.0.1:4173/`
    - `node ferramentas/testar-v04.mjs http://127.0.0.1:4173/`
    - `node ferramentas/testar-audio.mjs`
    - `node ferramentas/testar-visual.mjs http://127.0.0.1:4173/` e `node ferramentas/testar-v05.mjs http://127.0.0.1:4173/`
    - `node ferramentas/testar-v06.mjs http://127.0.0.1:4173/` (também roda no Supabase local)
  - Supabase local: `npm run teste:e2e`. Build com `VITE_SUPABASE_URL=http://127.0.0.1:54321` e depois os testes com `--separar`.
  - Edge Functions: `deno test -A --config supabase/functions/deno.json supabase/functions/testes/`.
  - **Nunca** rodar testes contra o Supabase de verdade: eles criam contas. Os testes se recusam a rodar contra `*.supabase.co`.
- **Regra do banco**:
  - toda mudança vira uma migração nova e idempotente em `supabase/migrations/`;
  - depois, `npm run banco:setup` regenera o `setup-completo.sql`;
  - e `node ferramentas/gerar-sql-partes.mjs` regenera as partes de `supabase/v05-em-partes/` (plano B para o celular); a `v06-em-partes/parte-7` é a migração 8 com um cabeçalho;
  - textos de outros idiomas: `node ferramentas/extrair-textos.mjs` e `node ferramentas/gerar-idiomas.mjs` (geram `src/i18n/en.js` e `es.js`; as traduções ficam em `/workspace/clareira/notas/i18n/`);
  - o SQL é **publicado sozinho e antes** do app;
  - o Carlos roda no SQL Editor;
  - o app só vai ao ar depois que o banco ao vivo tem as tabelas novas. Isso é conferido só lendo, sem criar dados.
- **Publicar**:
  - cada envio na `main` publica sozinho no GitHub Pages;
  - em envios em várias partes (conector do GitHub, até 4 arquivos por vez), a 1ª parte pausa a publicação automática (`.github/workflows/pages.yml` só com `workflow_dispatch`) e a última volta com o `push`. Assim sai **um só deploy**;
  - binários vão em `binarios/` (texto base64).
- **APK**: `sh ferramentas/gerar-apk.sh`. O APK é copiado para `/workspace/clareira/apk/clareira-<versão>-debug.apk`. Com `google-services.json` na raiz, sai com push.
- **Nunca** colocar no GitHub chave privada, secret, service_role ou senha.
