-- Testes da migração 9 (v0.6.2): "Para você" mostra posts públicos de qualquer pessoa; "Seguindo" só quem eu sigo.
\set QUIET on
\pset tuples_only on
\o /dev/null
create or replace function pg_temp.como(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, false); end $$;
create or replace function pg_temp.ok(cond boolean, nome text) returns void language plpgsql as $$
begin if coalesce(cond, false) then raise notice '✓ %', nome; else raise exception '✗ FALHOU: %', nome; end if; end $$;
reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('a9000000-0000-4000-8000-00000000000a', 'carlos9@teste.br', '{"nome":"Carlos Nove","usuario":"carlos9"}'),
  ('b9000000-0000-4000-8000-00000000000b', 'irmao9@teste.br', '{"nome":"Irmão Nove","usuario":"irmao9"}'),
  ('c9000000-0000-4000-8000-00000000000c', 'priv9@teste.br', '{"nome":"Privada Nove","usuario":"priv9"}'),
  ('d9000000-0000-4000-8000-00000000000d', 'chato9@teste.br', '{"nome":"Chato Nove","usuario":"chato9"}')
  on conflict do nothing;
\set K '''a9000000-0000-4000-8000-00000000000a'''
\set I '''b9000000-0000-4000-8000-00000000000b'''
\set P '''c9000000-0000-4000-8000-00000000000c'''
\set X '''d9000000-0000-4000-8000-00000000000d'''
update public.perfis set privado = true where id = :P;
insert into public.posts (autor, legenda, midia_tipo, midia_path) values (:K, 'vídeo do Carlos f9', 'video', 'a9000000-0000-4000-8000-00000000000a/v.mp4');
insert into public.posts (autor, legenda, publico) values (:K, 'só conexões f9', 'conexoes');
insert into public.posts (autor, legenda) values (:P, 'post da conta privada f9');
insert into public.posts (autor, legenda) values (:X, 'post do chato f9');
insert into public.posts (autor, legenda, oculto) values (:K, 'oculto pela moderação f9', true);
set role authenticated;
select pg_temp.como(:I);
create temp view pv as select legenda, midia_tipo from public.feed(null, 50, null, null, false, null, null, 'paravoce') where legenda like '%f9';
create temp view sg as select legenda from public.feed(null, 50, null, null, false, null, null, 'seguindo') where legenda like '%f9';
create temp view ant as select legenda from public.feed(null, 50) where legenda like '%f9';
select pg_temp.ok(not exists (select 1 from ant where legenda = 'vídeo do Carlos f9'), 'reproduz o bug: o Início antigo não mostra post público de quem eu não sigo');
select pg_temp.ok(exists (select 1 from pv where legenda = 'vídeo do Carlos f9' and midia_tipo = 'video'), 'Para você mostra o vídeo público de quem eu não sigo');
select pg_temp.ok(not exists (select 1 from sg where legenda = 'vídeo do Carlos f9'), 'Seguindo não mostra quem eu não sigo');
select pg_temp.ok(not exists (select 1 from pv where legenda = 'só conexões f9'), 'Para você respeita "Só conexões"');
select pg_temp.ok(not exists (select 1 from pv where legenda = 'post da conta privada f9'), 'Para você não mostra conta privada que eu não sigo');
select pg_temp.ok(not exists (select 1 from pv where legenda = 'oculto pela moderação f9'), 'Para você não mostra post oculto pela moderação');
select pg_temp.ok(exists (select 1 from pv where legenda = 'post do chato f9'), 'Para você mostra outro autor público');
insert into public.silenciados (silenciado) values (:X);
select pg_temp.ok(not exists (select 1 from pv where legenda = 'post do chato f9'), 'quem eu silenciei some do Para você');
insert into public.seguidores (seguidor, seguido) values (:I, :K);
select pg_temp.ok(exists (select 1 from sg where legenda = 'vídeo do Carlos f9'), 'depois de seguir, aparece em Seguindo');
select pg_temp.ok((select count(*) from pv where legenda = 'vídeo do Carlos f9') = 1, 'sem post repetido no Para você');
reset role;
insert into public.seguidores (seguidor, seguido) values (:I, :P) on conflict do nothing;
set role authenticated;
select pg_temp.como(:I);
select pg_temp.ok(exists (select 1 from pv where legenda = 'post da conta privada f9'), 'conta privada aparece para quem segue (aprovado)');
select pg_temp.como(:K);
insert into public.bloqueios (bloqueado) values (:I);
select pg_temp.como(:I);
select pg_temp.ok(not exists (select 1 from pv where legenda = 'vídeo do Carlos f9'), 'quem me bloqueou some do Para você');
reset role;
select pg_temp.ok(public.versao_banco() >= 9 and has_function_privilege('anon', 'public.versao_banco()', 'execute'), 'versão do banco dá para conferir com a chave pública');
select pg_temp.ok(not has_function_privilege('anon', 'public.feed(timestamptz, int, uuid, uuid, boolean, uuid, uuid, text)', 'execute'), 'o feed continua fechado para quem não entrou');
\o
select 'TODOS OS TESTES DO FEED (v0.6.2) PASSARAM';
