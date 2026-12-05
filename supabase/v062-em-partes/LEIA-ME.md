# Banco v0.6.2: só a parte nova (Início "Para você")

Seu banco já tem a v0.6 (você rodou a `parte-7-configuracoes.sql`)? Então rode só este arquivo:

1. No Supabase, abra **SQL Editor → New query**.
2. Cole **todo** o `parte-8-feed-para-voce.sql` (uns 6 KB) e clique em **Run**.
3. Tem que aparecer **Success. No rows returned**.

O que muda: o Início ganha **Para você** (posts públicos recentes de qualquer pessoa, além de quem você segue e dos seus grupos) e **Seguindo** (só quem você segue). Antes, o Início só mostrava quem você segue. Por isso o post do Carlos não aparecia para o irmão.

Continua valendo: conta privada só aparece para quem segue (aprovado), post "Só conexões" só para conexões, bloqueios, silenciados e posts ocultos pela moderação ficam de fora.

Pode repetir sem problema. Nada é duplicado e nenhum dado é apagado. As tabelas continuam com os nomes antigos (claroes, lampejo): só a tela mudou para Momentos e Reels.

**Banco novo do zero?** Use o `supabase/setup-completo.sql` (já tem tudo).
