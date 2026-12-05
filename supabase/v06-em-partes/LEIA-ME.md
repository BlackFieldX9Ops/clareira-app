# Banco v0.6: só a parte nova

Seu banco já tem a v0.5? Então rode só este arquivo:

1. No Supabase, abra **SQL Editor → New query**.
2. Cole **todo** o `parte-7-configuracoes.sql` e clique em **Run**. Ele tem uns 43 KB e cabe no editor do celular.
3. Tem que aparecer **Success**. Pode aparecer um aviso sobre o `pg_cron`. Tudo bem: veja abaixo.

O que entra no banco: conexões, melhores amigos, público dos posts e Momentos, quem pode comentar e mandar mensagem, curtidas ocultas, compartilhamento, busca, conteúdo sensível, posts fixados, reações aos Momentos, curtidas e respostas em comentários, menções, entrar com usuário, Termos e 18+, e exclusão da conta em 30 dias.

Pode repetir sem problema. Nada é duplicado e nenhum dado é apagado.

**Exclusão definitiva depois de 30 dias:** o arquivo tenta ligar o `pg_cron` e agendar a limpeza para todo dia às 3h (horário do servidor, UTC). Se aparecer o aviso de que o pg_cron não está disponível, ligue-o em **Database → Extensions → pg_cron** e rode o arquivo de novo.

**Fotos e vídeos de contas apagadas:** o SQL não consegue apagar arquivos do Storage no Supabase. Quando o app v0.6 subir, vem junto a Edge Function `excluir-contas`, que apaga os arquivos e depois a conta. Ela é opcional e o passo a passo vai estar no guia.

**Banco novo do zero?** Use o `supabase/setup-completo.sql` (já tem tudo).
