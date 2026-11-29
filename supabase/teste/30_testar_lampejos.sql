-- Testes de segurança da migração 4: Lampejos, visualizações e salvos
\set QUIET on
\pset tuples_only on
\o /dev/null
create or replace function pg_temp.como(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, false); end $$;
create or replace function pg_temp.ok(cond boolean, nome text) returns void language plpgsql as $$
begin if cond then raise notice '✓ %', nome; else raise exception '✗ FALHOU: %', nome; end if; end $$;
create or replace function pg_temp.barra(cmd text, nome text) returns void language plpgsql as $$
begin
  begin execute cmd; exception when others then raise notice '✓ %', nome; return; end;
  raise exception '✗ FALHOU (deixou passar): %', nome;
end $$;

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('77777777-7777-7777-7777-777777777777', 'gil@teste.br', '{"nome":"Gil Teste","usuario":"gil"}'),
  ('88888888-8888-8888-8888-888888888888', 'hana@teste.br', '{"nome":"Hana Teste","usuario":"hana"}'),
  ('99999999-9999-9999-9999-999999999999', 'ivo@teste.br', '{"nome":"Ivo Teste","usuario":"ivo"}');
\set G '''77777777-7777-7777-7777-777777777777'''
\set H '''88888888-8888-8888-8888-888888888888'''
\set I '''99999999-9999-9999-9999-999999999999'''
set role authenticated;

-- ===== Gil publica um Lampejo =====
select pg_temp.como(:G);
with n as (insert into public.posts (autor, legenda, midia_tipo, midia_path, lampejo, duracao)
  values (:G, 'Lampejo do Gil', 'video', :G || '/l.webm', true, 14.5) returning id)
  select pg_temp.ok((select count(*) from n) = 1, 'autor publica Lampejo e recebe o id');
select pg_temp.barra(format('insert into public.posts (autor, midia_tipo, midia_path, lampejo) values (%L, %L, %L, true)', :G, 'foto', 'x.webp'), 'Lampejo só pode ser vídeo');
select pg_temp.barra(format('insert into public.posts (autor, midia_tipo, midia_path, lampejo, duracao) values (%L, %L, %L, true, 300)', :G, 'video', 'x.webm'), 'Lampejo tem no máximo 60 s');
select pg_temp.barra(format('insert into public.posts (autor, legenda, vistas) values (%L, %L, 999999)', :G, 'fraude'), 'ninguém inventa visualizações ao postar');
select pg_temp.barra(format('insert into public.posts (autor, legenda, oculto) values (%L, %L, false)', :G, 'x'), 'ninguém mexe em "oculto" ao postar');
select pg_temp.barra(format('update public.posts set vistas = 5 where autor = %L', :G), 'ninguém edita visualizações');
select pg_temp.ok((select count(*) from public.lampejos()) = 1, 'autor vê o próprio Lampejo no feed');
select id as lg from public.posts where legenda = 'Lampejo do Gil' \gset

-- ===== Hana assiste, curte e salva =====
select pg_temp.como(:H);
select pg_temp.ok((select count(*) from public.lampejos()) = 1, 'quem não segue também vê Lampejos (descobrir)');
insert into public.post_vistas (post_id) select id from public.posts where legenda = 'Lampejo do Gil';
insert into public.post_vistas (post_id) select id from public.posts where legenda = 'Lampejo do Gil' on conflict do nothing;
select pg_temp.ok((select vistas from public.lampejos() limit 1) = 1, 'visualização conta uma vez por pessoa');
select pg_temp.barra(format('insert into public.post_vistas (post_id, usuario_id) select id, %L from public.posts where legenda = %L', :I, 'Lampejo do Gil'), 'não marca visualização em nome de outra pessoa');
insert into public.salvos (post_id) select id from public.posts where legenda = 'Lampejo do Gil';
select pg_temp.ok((select salvei from public.lampejos() limit 1), 'Hana salvou o Lampejo');
select pg_temp.ok((select count(*) from public.post_vistas) = 1 and (select count(*) from public.salvos) = 1, 'Hana vê só as próprias vistas e salvos');
select pg_temp.como(:G);
select pg_temp.ok((select count(*) from public.salvos) = 0 and (select count(*) from public.post_vistas) = 0, 'Gil não vê quem salvou nem a lista de vistas de outros');
insert into public.post_vistas (post_id) select id from public.posts where legenda = 'Lampejo do Gil';
select pg_temp.ok((select vistas from public.lampejos() limit 1) = 1, 'o próprio autor não infla as visualizações');

-- ===== silenciar e bloquear =====
select pg_temp.como(:I);
insert into public.silenciados (silenciado) values (:G);
select pg_temp.ok((select count(*) from public.lampejos()) = 0, 'silenciado some do feed de Lampejos');
select pg_temp.ok((select count(*) from public.lampejos(null, 10, :G)) = 1, 'no perfil do silenciado os Lampejos continuam');
delete from public.silenciados where silenciado = :G;
select pg_temp.como(:G);
insert into public.bloqueios (bloqueado) values (:I);
select pg_temp.como(:I);
select pg_temp.ok((select count(*) from public.lampejos()) = 0, 'bloqueado não vê os Lampejos de quem bloqueou');
select pg_temp.barra(format('insert into public.post_vistas (post_id) values (%L)', :'lg'), 'bloqueado não marca visualização');
select pg_temp.barra(format('insert into public.salvos (post_id) values (%L)', :'lg'), 'bloqueado não salva');
select pg_temp.como(:G);
delete from public.bloqueios where bloqueado = :I;

-- ===== moderação oculta =====
reset role;
update public.posts set oculto = true where legenda = 'Lampejo do Gil';
set role authenticated;
select pg_temp.como(:H);
select pg_temp.ok((select count(*) from public.lampejos()) = 0, 'Lampejo oculto some para os outros');
select pg_temp.como(:G);
select pg_temp.ok((select oculto from public.lampejos() limit 1), 'autor ainda vê o Lampejo oculto, marcado');
reset role;
update public.posts set oculto = false where legenda = 'Lampejo do Gil';
update public.perfis set suspenso = true where id = :G;
set role authenticated;
select pg_temp.como(:H);
select pg_temp.ok((select count(*) from public.lampejos()) = 0, 'Lampejo de conta suspensa some');

\o
select 'TODOS OS TESTES DE LAMPEJOS PASSARAM';
