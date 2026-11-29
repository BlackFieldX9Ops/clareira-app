# Guia: ligar os extras da Clareira pelo celular

Tudo aqui dá para fazer no navegador do celular (Chrome). Dica: no Chrome, toque em ⋮ → **Site para computador** quando um painel ficar apertado.
Cada parte é independente: faça só a que quiser. Nada aqui custa dinheiro, **menos o domínio próprio** (parte 5, opcional).

> 🔒 **Regra de ouro:** chave **pública** pode ir para o app e para o GitHub. Chave **privada / secret / service_role / senha** só vai nos **Secrets** do Supabase. Nunca no GitHub, nunca no app.

Endereços que você vai usar:
- **Painel do Supabase:** https://supabase.com/dashboard → projeto da Clareira
- **Seu ID do projeto** (project ref): é o pedaço `xxxx` de `https://xxxx.supabase.co` (Supabase → Project Settings → General)
- **Endereço do app:** `https://blackfieldx9ops.github.io/clareira-app/`

---

## 0. Antes de tudo: banco atualizado
Supabase → **SQL Editor** → **New query** → cole todo o conteúdo de
https://raw.githubusercontent.com/BlackFieldX9Ops/clareira-app/main/supabase/setup-completo.sql → **Run** → "Success".
(Pode rodar de novo quando quiser; não apaga nada.)

---

## 1. Entrar com Google  ⏱ ~15 min

**No Google Cloud** (https://console.cloud.google.com, mesma conta Google):
1. Topo → seletor de projeto → **Novo projeto** → nome `Clareira` → **Criar**.
2. Menu ☰ → **APIs e serviços** → **Tela de consentimento OAuth** (ou "Google Auth Platform") → **Começar**:
   nome do app `Clareira`, e-mail de suporte = o seu, público **Externo**, aceite e **Criar**.
3. Em **Público-alvo**, toque **Publicar app** (senão só contas de teste conseguem entrar).
4. **Clientes** (ou "Credenciais") → **Criar cliente** → tipo **Aplicativo da Web** → nome `Clareira Web`.
5. Em **URIs de redirecionamento autorizados** → **Adicionar URI**:
   `https://SEU-ID.supabase.co/auth/v1/callback`
6. **Criar** → copie o **ID do cliente** e a **Chave secreta do cliente**.

**No Supabase:**
7. **Authentication → Sign In / Providers → Google** → ligue → cole o **Client ID** e o **Client Secret** → **Save**.
8. **Authentication → URL Configuration → Redirect URLs** → **Add URL**, uma de cada vez:
   - `https://blackfieldx9ops.github.io/clareira-app/**`
   - `br.clareira.app://entrar`  ← volta para o app Android depois do login

✅ Pronto: o botão **Continuar com Google** aparece sozinho na tela de entrar (o app pergunta ao Supabase se o Google está ligado). Funciona no site e no APK.

---

## 2. Notificações push  ⏱ ~30 min

São duas partes: **navegador/site instalado (Web Push)** e **app Android (Firebase)**. Pode fazer só a primeira.

### 2a. Chaves do Web Push (VAPID)
Você precisa de um **par de chaves VAPID** (uma pública e uma privada).
- Jeito fácil: peça ao seu assistente (Grok Bot) "gera as chaves VAPID da Clareira". Ele gera no computador dele e te entrega as duas por mensagem; **a privada vai só no Supabase** (passo 2c) e depois pode apagar a mensagem.
- Ou num computador: `npx web-push generate-vapid-keys`.

**No GitHub** (chave pública, para o app):
1. Repositório `clareira-app` → **Settings** → **Secrets and variables** → **Actions** → aba **Variables** → **New repository variable**
2. Nome `VITE_VAPID_PUBLIC`, valor = a chave **pública** → **Add variable**.

### 2b. Firebase (só para o app Android)
1. https://console.firebase.google.com → **Adicionar projeto** → `Clareira` (pode desligar o Analytics) → **Criar**.
2. Na página do projeto toque no ícone **Android** → nome do pacote: `br.clareira.app` → **Registrar app**.
3. **Baixar google-services.json** → mande o arquivo para o seu assistente: ele coloca no projeto e gera o APK com push. *(Esse arquivo não vai para o GitHub.)*
4. ⚙️ **Configurações do projeto** → **Contas de serviço** → **Gerar nova chave privada** → baixa um `.json`.
   Esse é **secreto**: abra, copie o texto inteiro, use no passo 2c e depois apague o arquivo do celular.

### 2c. Publicar a função que manda os avisos
1. Supabase → **Edge Functions** → **Deploy a new function** → **Via Editor**.
2. Nome: `enviar-push`. Apague o exemplo e cole todo o conteúdo de
   https://raw.githubusercontent.com/BlackFieldX9Ops/clareira-app/main/supabase/functions/painel/enviar-push.ts → **Deploy function**.
3. Na função → **Details/Settings** → **desligue "Verify JWT" / "Enforce JWT verification"** → Save.
   (Quem protege é o segredo do webhook, abaixo.)
4. **Edge Functions → Secrets** (ou Project Settings → Edge Functions) → **Add new secret**, um por um:
   | Nome | Valor |
   |---|---|
   | `WEBHOOK_SECRET` | invente uma senha longa (ex.: 30 letras e números). Guarde para o passo 5 |
   | `VAPID_PUBLIC` | chave pública VAPID |
   | `VAPID_PRIVATE` | chave **privada** VAPID |
   | `VAPID_SUBJECT` | `mailto:seu-email@gmail.com` |
   | `FCM_SERVICE_ACCOUNT` | o texto inteiro do `.json` da conta de serviço (só se fez o 2b) |
5. **Database → Webhooks** (ou Integrations → Database Webhooks) → **Create a new hook**, duas vezes:
   - Nome `push-notificacoes` · Tabela **notificacoes** · Evento **Insert** · Tipo **Supabase Edge Functions** → `enviar-push` · Método POST
     → **HTTP Headers → Add header**: `x-webhook-secret` = o mesmo `WEBHOOK_SECRET` → **Create webhook**
   - Nome `push-mensagens` · Tabela **mensagens** · igual ao de cima.
6. Peça ao assistente para publicar o app de novo (para ele pegar a `VITE_VAPID_PUBLIC`).

✅ Testar: no app → **Ajustes → Notificações → Notificações push** → ligar → aceitar. Peça para alguém curtir um post seu com o app fechado.
A função respeita o que cada pessoa desligou em Ajustes → Notificações e não avisa mensagens de quem está bloqueado.
No iPhone, o push só funciona com a Clareira **instalada na tela de início** (Safari → Compartilhar → Adicionar à Tela de Início).

---

## 3. Alerta de denúncia por e-mail para a moderação  ⏱ ~10 min
1. Crie conta grátis em https://resend.com (pode entrar com Google) → **API Keys → Create API Key** → copie (`re_...`). É secreta.
2. Supabase → **Edge Functions → Deploy a new function → Via Editor** → nome `alerta-moderacao` → cole
   https://raw.githubusercontent.com/BlackFieldX9Ops/clareira-app/main/supabase/functions/painel/alerta-moderacao.ts → **Deploy** → desligue **Verify JWT**.
3. **Secrets** → adicione:
   | Nome | Valor |
   |---|---|
   | `RESEND_API_KEY` | a chave `re_...` |
   | `MODERACAO_EMAILS` | e-mails que recebem os alertas, separados por vírgula (ex.: `crms37840@gmail.com`) |
   | `APP_URL` | `https://blackfieldx9ops.github.io/clareira-app/` |
   | `ALERTA_DE` | (opcional, só depois do domínio próprio) ex.: `Clareira <moderacao@clareira.com.br>` |
   (O `WEBHOOK_SECRET` já existe se você fez a parte 2; se não, crie.)
4. **Database → Webhooks → Create**: `alerta-denuncias` · tabela **denuncias** · **Insert** · Edge Function `alerta-moderacao` · header `x-webhook-secret`. Repita para a tabela **revisoes** (`alerta-revisoes`).

⚠️ Sem domínio próprio, o Resend só deixa mandar **para o e-mail da sua própria conta Resend**. Então use em `MODERACAO_EMAILS` o mesmo e-mail com que criou a conta Resend. Com domínio verificado (parte 5), manda para qualquer um.

✅ Testar: denuncie um post de teste → chega "Nova denúncia: …" com o botão **Abrir a fila de moderação**.

---

## 4. Colocar alguém na moderação  ⏱ 1 min
Supabase → **SQL Editor** → **New query** → troque o e-mail e **Run**:
```sql
update public.perfis set moderador = true
where id = (select id from auth.users where email = 'email.da.pessoa@exemplo.com');
```
Para tirar: troque `true` por `false`. A pessoa vê **Ajustes → Moderação** (denúncias) e **Pedidos de revisão** (contas suspensas pedindo para voltar).

---

## 5. E-mail próprio + domínio (opcional, custa ~R$ 40/ano)  ⏱ ~1 h (mais espera do DNS)
Hoje o e-mail de confirmação sai do Supabase (limitado a poucos por hora, com cara genérica). Com domínio próprio fica `nao-responda@clareira.com.br` e o app pode ficar em `app.clareira.com.br`.

**5a. Comprar o domínio** *(só você; o assistente não compra nada)*: https://registro.br → pesquise `clareira.com.br` (ou outro nome livre) → compre com seu CPF.

**5b. Domínio no Resend:** Resend → **Domains → Add Domain** → `clareira.com.br` → região São Paulo (sa-east-1) se tiver.
O Resend mostra 3–4 registros (MX, TXT/SPF, TXT/DKIM). No **registro.br → seu domínio → DNS → Editar zona** → **Nova entrada** para cada um (tipo, nome e valor iguais ao Resend) → Salvar. Volte no Resend → **Verify** (pode levar de minutos a algumas horas).

**5c. Supabase manda pelo seu e-mail:** Supabase → **Authentication → Emails → SMTP Settings** → ligue **Enable Custom SMTP**:
- Sender email: `nao-responda@clareira.com.br` · Sender name: `Clareira`
- Host: `smtp.resend.com` · Port: `465` · Username: `resend` · Password: sua chave `re_...`
- Salvar. Em **Authentication → Rate Limits**, aumente "emails per hour" (ex.: 100).
- Em **Emails → Templates**, traduza os textos para português (o assistente pode escrever para você colar).

**5d. App no seu endereço (GitHub Pages):**
1. registro.br → DNS → nova entrada **CNAME**: nome `app` → valor `blackfieldx9ops.github.io`
2. GitHub → `clareira-app` → **Settings → Pages → Custom domain** → `app.clareira.com.br` → **Save** → espere o check verde → marque **Enforce HTTPS**.
3. Supabase → **Authentication → URL Configuration**: Site URL `https://app.clareira.com.br/` e adicione `https://app.clareira.com.br/**` nas Redirect URLs.
4. Google Cloud (se fez a parte 1) → **Tela de consentimento → Domínios autorizados** → `clareira.com.br`.
(O app já funciona em qualquer endereço; não precisa mudar código.)

---

### Se algo der errado
- **Botão do Google não aparece:** confira o passo 7 (Google ligado e salvo). Recarregue o app.
- **Google volta com erro "redirect_uri_mismatch":** o URI do passo 5 tem que ser exatamente `https://SEU-ID.supabase.co/auth/v1/callback`.
- **Push não chega:** Edge Functions → `enviar-push` → **Logs**. "não autorizado" = header `x-webhook-secret` diferente do secret. Nada no log = webhook não criado.
- **E-mail de alerta não chega:** Logs da `alerta-moderacao`. "Resend 403" = sem domínio só pode mandar para o e-mail da sua conta Resend.
