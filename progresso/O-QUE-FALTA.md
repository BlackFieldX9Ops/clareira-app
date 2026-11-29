# Clareira: o que já foi feito e o que falta

*Atualizado em 29/11/2026, 05:25 (horário de Brasília). Este arquivo é atualizado a cada etapa.*

App no ar: https://blackfieldx9ops.github.io/clareira-app/ · Repositório: https://github.com/BlackFieldX9Ops/clareira-app

---

## ✅ Já feito

### v0.1–v0.2: base
- Conta com e-mail e senha, perfil, seguir, Início em ordem cronológica, curtir, comentar.
- Posts com foto, vídeo e áudio. Grupos com chat. Mensagens em tempo real. Notificações.
- Tema claro/escuro. Funciona como app no celular (PWA). Primeiro APK.

### Etapa de segurança + Clarões
- Clarões (somem em 24 h), denunciar, bloquear, silenciar.
- Moderação (ocultar, suspender) e admin de grupo.

### v0.3
- Lampejos (vídeos curtos) e câmera com efeitos.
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

---

## 🔧 Em andamento (v0.5)

**Estrutura** (banco, dados e telas novas):
- **Comunidades por cidade**:
  - cidade escolhida no cadastro e em Editar perfil, a partir da lista do IBGE com os 5.571 municípios;
  - aba **Minha cidade** com **Minha cidade · Região · Brasil**, lembrada por pessoa;
  - posts e Encontros marcados com cidade, ou com a opção "não marcar cidade".
- **Enquetes** em posts e grupos:
  - 2 a 4 opções, com duração;
  - 1 voto por pessoa;
  - barras de resultado.
- **Áudio que vira texto** ("Ver texto").
- **Selo de verificado**: só a moderação dá.
- **Banco (migração 6)**: pronto, com 218 testes de segurança passando. **Já está no GitHub** (`supabase/setup-completo.sql`, 29/11). O app de hoje (v0.4) foi testado contra esse banco novo e continua funcionando, então é seguro rodar antes do app novo.
- **Telas**: em construção, já compilando na demonstração. Feito até agora:
  - escolher cidade no cadastro, no Editar perfil, nos posts e nos Encontros;
  - aba Minha cidade no Início;
  - enquete no post;
  - selo de verificado (nos posts, no perfil, nas listas, no chat e nos Encontros), e "Dar selo" na moderação;
  - "Ver texto" nos áudios.
  - Falta: testes do app e prints.
- **Sobre o áudio que vira texto**:
  - O navegador escreve o texto **enquanto você grava**. Funciona no Chrome e no Edge do computador.
  - No Chrome do Android pode falhar, porque o microfone fica ocupado com a gravação.
  - **No APK não funciona**: o WebView do Android não tem reconhecimento de voz.
  - Áudio já gravado ou enviado como arquivo não vira texto no navegador.
  - Para isso vai existir a opção de servidor (em construção): a Edge Function `transcrever`, desligada por padrão, que precisa de um serviço compatível com Whisper.

**Visual**:
- Música e figurinhas nos Clarões.
- Acabamento dos Ajustes.

---

## ⏳ Esperando o Carlos (passo a passo em `docs/GUIA-CONFIGURAR-PELO-CELULAR.md`)
1. **Agora**: rodar o **`supabase/setup-completo.sql`** novo (v0.5, migração 6) no SQL Editor. Ele tem 325 KB porque inclui as 5.571 cidades. Se o editor reclamar do tamanho, dá para colar só a migração 6 (`supabase/migrations/20261129000006_cidades_enquetes.sql`, 228 KB).
2. **Entrar com Google**: Google Cloud + Supabase.
3. **Push**:
   - chaves VAPID;
   - Firebase (`google-services.json`, para o APK);
   - Edge Function `enviar-push` e webhooks.
4. **Alerta por e-mail** para a moderação: conta Resend e Edge Function `alerta-moderacao`.
5. **Domínio e e-mail próprios** (opcional, custa cerca de R$ 40/ano): registro.br, Resend, SMTP no Supabase, domínio no GitHub Pages.

## 📋 Fila (depois da v0.5)
- **Encontros**:
  - fotos depois do evento;
  - convidar grupo inteiro;
  - encontros que se repetem;
  - limite de vagas.
- Chamadas de áudio e vídeo.
- Lives.
- "Online agora".
- Transcrição de áudio pelo servidor (opcional, se ligar um serviço compatível com Whisper).
- **Fora por enquanto**: Vitrine e modo economia de dados.

---

## ▶️ Como retomar (para quem continuar o trabalho)
- **Código**: `/workspace/clareira/app` (branch `main`), remoto `BlackFieldX9Ops/clareira-app`.
  - O segundo executor (visual) trabalha em `/workspace/clareira/app-visual`, branch `visual`.
- **Anotações**: `/workspace/clareira/notas/v04-progresso.md`.
- **Prints e APKs**: `/workspace/clareira/prints-v04/` e `/workspace/clareira/apk/`.
- **Testes**:
  - `npm run teste:rls`: banco local com as regras de segurança.
  - `npm run build:demo` e depois `npx vite preview --outDir dist-demo --port 4173 --host 127.0.0.1`. Em seguida:
    - `node ferramentas/testar-app.mjs http://127.0.0.1:4173/`
    - `node ferramentas/testar-v04.mjs http://127.0.0.1:4173/`
    - `node ferramentas/testar-audio.mjs`
  - Supabase local: `npm run teste:e2e`. Build com `VITE_SUPABASE_URL=http://127.0.0.1:54321` e depois os testes com `--separar`.
  - Edge Functions: `deno test -A --config supabase/functions/deno.json supabase/functions/testes/`.
  - **Nunca** rodar testes contra o Supabase de verdade: eles criam contas. Os testes se recusam a rodar contra `*.supabase.co`.
- **Regra do banco**:
  - toda mudança vira uma migração nova e idempotente em `supabase/migrations/`;
  - depois, `npm run banco:setup` regenera o `setup-completo.sql`;
  - o SQL é **publicado sozinho e antes** do app;
  - o Carlos roda no SQL Editor;
  - o app só vai ao ar depois que o banco ao vivo tem as tabelas novas. Isso é conferido só lendo, sem criar dados.
- **Publicar**:
  - cada envio na `main` publica sozinho no GitHub Pages;
  - em envios em várias partes (conector do GitHub, até 4 arquivos por vez), a 1ª parte pausa a publicação automática (`.github/workflows/pages.yml` só com `workflow_dispatch`) e a última volta com o `push`. Assim sai **um só deploy**;
  - binários vão em `binarios/` (texto base64).
- **APK**: `sh ferramentas/gerar-apk.sh`. O APK é copiado para `/workspace/clareira/apk/clareira-<versão>-debug.apk`. Com `google-services.json` na raiz, sai com push.
- **Nunca** colocar no GitHub chave privada, secret, service_role ou senha.
