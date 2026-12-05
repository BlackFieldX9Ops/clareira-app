# Banco v0.7: segurança e privacidade (3 partes)

Seu banco já tem a v0.6.2 (você rodou a `parte-8-feed-para-voce.sql`)? Então rode estes 3 arquivos, **nesta ordem**:

1. No Supabase, abra **SQL Editor → New query**.
2. Cole **todo** o `parte-9-1-ajustes-palavras-mencoes.sql` (uns 10 KB) e clique em **Run**. Tem que aparecer **Success. No rows returned**.
3. Abra outra **New query**, cole **todo** o `parte-9-2-momentos-mensagens.sql` (uns 18 KB) e clique em **Run**.
4. Abra outra **New query**, cole **todo** o `parte-9-3-aparelhos-duas-etapas.sql` (uns 12 KB) e clique em **Run**.

Deu erro em alguma? Pare ali e mande o print do erro. Não pule para a próxima.

**Conferir:** o app ainda não muda (a v0.7 do app só sobe depois). Para ver que o banco está pronto, rode numa New query:

```sql
select public.versao_banco();
```

Tem que dar **10**.

## O que muda no banco

- **Parte 1:** palavras ocultas (sem ligar para acento ou maiúscula, mais uma lista pronta de ofensas que você pode ligar), quem pode mencionar você (Todos / Só quem eu sigo / Ninguém), desativar a conta temporariamente.
- **Parte 2:** responder a Momentos (Todos / Só quem eu sigo / Desligado), esconder Momentos de pessoas, Solicitações de mensagem (de quem você não segue), status online e "Visto" (cada um liga ou desliga), conta privada reforçada também na lista de seguidores.
- **Parte 3:** lista de aparelhos conectados (sair de um ou de todos os outros), verificação em duas etapas com app autenticador (com ela ligada, o servidor não mostra nada da conta antes do código), baixar seus dados (LGPD).

## Continua funcionando

O app publicado hoje (v0.6.2) continua funcionando com o banco novo: as conversas, as leituras e os contadores ficam iguais para ele. A única diferença no app antigo: em perfil privado, o número de seguidores só conta quem você pode ver. No app v0.7 o número volta a ser o total.

Pode repetir sem problema. Nada é duplicado e nenhum dado é apagado. As tabelas continuam com os nomes antigos (claroes, lampejo): só a tela mudou para Momentos e Reels.

## No painel do Supabase (só conferir, não precisa mudar nada)

- **Authentication → Multi-Factor:** "TOTP (App Authenticator)" precisa estar ligado. Ele já vem ligado nos projetos novos.
- **Authentication → Providers → Email → Secure email change:** se estiver ligado, trocar o e-mail pede confirmação nos dois endereços. Ligado é o mais seguro.

Duas etapas por código no e-mail ainda **não** existe. Por enquanto, só app autenticador.

**Banco novo do zero?** Use o `supabase/setup-completo.sql` (já tem tudo, até a v0.7).
