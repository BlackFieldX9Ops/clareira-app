# Banco v0.5 em partes (plano B)

Use **só se** o `supabase/setup-completo.sql` (325 KB) não couber ou travar no SQL Editor do celular.

Pré-requisito: o banco já tem a v0.4 (você rodou o setup-completo da v0.4 com a migração 5).

1. No Supabase, abra **SQL Editor → New query**.
2. Cole e rode **`parte-1-estrutura.sql`** (tabelas, permissões e funções).
3. Em seguida, uma de cada vez, cole e rode `parte-2-cidades.sql` a `parte-5-cidades.sql` (os 5571 municípios do IBGE).
4. Por último, rode `parte-6-musica-claroes.sql` (pequena).
5. Para conferir, rode `select count(*) from cidades;`. Tem que dar **5571**.

**Já rodou o setup-completo da v0.5 antes (a tabela `cidades` já existe)?** Então só falta a `parte-6-musica-claroes.sql`.

Pode repetir qualquer parte sem problema: nada é duplicado e nenhum dado é apagado.
