-- Testes de segurança (RLS). Rode depois das migrações, num banco de teste: psql -v ON_ERROR_STOP=1 -f 10_testar_rls.sql
\set QUIET on
\pset tuples_only on
\o /dev/null
create or replace function pg_temp.como(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, false); end $$;
create or replace function pg_temp.ok(cond boolean, nome text) returns void language plpgsql as $$
begin if cond then raise notice '✓ %', nome; else raise exception '✗ FALHOU: %', nome; end if; end $$;

-- 3 pessoas
insert into auth.users (id, email, raw_user_meta_data) values
  ('11111111-1111-1111-1111-111111111111', 'ana@teste.br', '{"nome":"Ana Teste","usuario":"ana"}'),
  ('22222222-2222-2222-2222-222222222222', 'bruno@teste.br', '{"nome":"Bruno Teste","usuario":"bruno"}'),
  ('33333333-3333-3333-3333-333333333333', 'caio@teste.br', '{"nome":"Caio Teste"}');
select pg_temp.ok((select count(*) from public.perfis) = 3, 'cadastro cria perfil automaticamente');
select pg_temp.ok((select usuario from public.perfis where id = '33333333-3333-3333-3333-333333333333') = 'caio', 'usuário gerado a partir do e-mail');

set role authenticated;
-- ANA
select pg_temp.como('11111111-1111-1111-1111-111111111111');
update public.perfis set bio = 'Oi!' where id = '11111111-1111-1111-1111-111111111111';
update public.perfis set bio = 'hackeado' where id = '22222222-2222-2222-2222-222222222222';
select pg_temp.ok((select bio from public.perfis where id = '22222222-2222-2222-2222-222222222222') = '', 'não edita perfil dos outros');
insert into public.posts (legenda) values ('Primeiro post da Ana');
insert into public.seguidores (seguidor, seguido) values ('11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222222');
do $$ begin
  insert into public.seguidores (seguidor, seguido) values ('22222222-2222-2222-2222-222222222222', '33333333-3333-3333-3333-333333333333');
  raise exception 'deveria ter bloqueado';
exception when insufficient_privilege then raise notice '✓ não faz outra pessoa seguir alguém'; end $$;
insert into public.grupos (nome, privado) values ('Grupo Aberto', false), ('Grupo Fechado', true);
select pg_temp.ok((select count(*) from public.grupo_membros where usuario_id = auth.uid() and papel = 'admin') = 2, 'quem cria grupo vira admin');
select pg_temp.ok((select count(*) from public.conversas where tipo = 'grupo') = 2, 'grupo nasce com chat');
insert into public.posts (legenda, grupo_id) select 'Segredo do grupo fechado', id from public.grupos where nome = 'Grupo Fechado';
insert into public.mensagens (conversa_id, texto) select c.id, 'msg no fechado' from public.conversas c join public.grupos g on g.id = c.grupo_id where g.nome = 'Grupo Fechado';
select public.abrir_conversa_direta('22222222-2222-2222-2222-222222222222') is not null as conv \gset
insert into public.mensagens (conversa_id, texto) select public.abrir_conversa_direta('22222222-2222-2222-2222-222222222222'), 'Oi Bruno';
select pg_temp.ok((select public.abrir_conversa_direta('22222222-2222-2222-2222-222222222222')) = (select public.abrir_conversa_direta('22222222-2222-2222-2222-222222222222')), 'conversa 1:1 não duplica');
select pg_temp.ok((select count(*) from public.feed()) = 2, 'feed da Ana: post dela + grupo dela');

-- BRUNO
select pg_temp.como('22222222-2222-2222-2222-222222222222');
select pg_temp.ok((select count(*) from public.grupos) = 1, 'grupo fechado invisível para quem não é membro');
select pg_temp.ok((select count(*) from public.posts where legenda like 'Segredo%') = 0, 'post de grupo fechado invisível');
do $$ begin
  insert into public.grupo_membros (grupo_id, usuario_id, papel) select g.id, auth.uid(), 'membro' from public.grupos g where g.nome = 'Grupo Aberto';
end $$;
select pg_temp.ok(public.eh_membro_grupo((select id from public.grupos where nome = 'Grupo Aberto')), 'entra sozinho em grupo aberto');
do $$ declare fechado uuid; begin
  set local role postgres; select id into fechado from public.grupos where nome = 'Grupo Fechado'; set local role authenticated;
  begin
    insert into public.grupo_membros (grupo_id, usuario_id) values (fechado, auth.uid());
    raise exception 'deveria ter bloqueado';
  exception when insufficient_privilege then raise notice '✓ não entra sozinho em grupo fechado'; end;
end $$;
select pg_temp.ok((select count(*) from public.minhas_conversas()) = 2, 'Bruno vê a conversa 1:1 e o chat do grupo aberto');
select pg_temp.ok((select nao_lidas from public.minhas_conversas() where tipo = 'direta') = 1, 'contador de não lidas');
select pg_temp.ok((select count(*) from public.mensagens where texto = 'msg no fechado') = 0, 'não lê chat de grupo fechado');
do $$ declare cf uuid; begin
  set local role postgres; select c.id into cf from public.conversas c join public.grupos g on g.id = c.grupo_id where g.nome = 'Grupo Fechado'; set local role authenticated;
  insert into public.mensagens (conversa_id, texto) values (cf, 'intruso');
  raise exception 'deveria ter bloqueado';
exception when insufficient_privilege then raise notice '✓ não envia mensagem em conversa alheia'; end $$;
insert into public.curtidas (post_id) select id from public.posts where legenda = 'Primeiro post da Ana';
insert into public.comentarios (post_id, texto) select id, 'Boa!' from public.posts where legenda = 'Primeiro post da Ana';
select pg_temp.ok((select count(*) from public.notificacoes) = 1 and (select bool_and(usuario_id = auth.uid()) from public.notificacoes), 'Bruno só vê as notificações dele (Ana começou a seguir)');
do $$ begin
  update public.posts set legenda = 'editado' where legenda = 'Primeiro post da Ana';
  if found then raise exception 'editou post alheio'; end if; raise notice '✓ não edita post alheio'; end $$;
do $$ begin
  delete from public.posts where legenda = 'Primeiro post da Ana';
  if found then raise exception 'apagou post alheio'; end if; raise notice '✓ não apaga post alheio'; end $$;

-- ANA de novo: notificações
select pg_temp.como('11111111-1111-1111-1111-111111111111');
select pg_temp.ok((select count(*) from public.notificacoes) = 3, 'Ana recebe 3 notificações (curtida, comentário, entrou no grupo)');
select pg_temp.ok((select curtidas from public.feed() where legenda = 'Primeiro post da Ana') = 1, 'feed conta curtidas');

-- CAIO (de fora)
select pg_temp.como('33333333-3333-3333-3333-333333333333');
select pg_temp.ok((select count(*) from public.mensagens) = 0, 'Caio não lê mensagens de ninguém');
do $$ begin
  insert into public.grupo_membros (grupo_id, usuario_id, papel) select id, auth.uid(), 'admin' from public.grupos where nome = 'Grupo Aberto';
  raise exception 'deveria ter bloqueado';
exception when insufficient_privilege then raise notice '✓ não entra em grupo já como admin'; end $$;
do $$ begin
  update public.conversa_membros set lida_em = now();
  update public.notificacoes set lida = true;
  if found then raise exception 'mexeu em dado alheio'; end if; raise notice '✓ não marca como lidas coisas dos outros'; end $$;
select pg_temp.ok((select count(*) from public.conversa_membros) = 0, 'Caio não vê participantes de conversas alheias');
select pg_temp.ok((select count(*) from public.feed()) = 0, 'feed do Caio vazio (não segue ninguém)');
select pg_temp.ok((select count(*) from public.feed(null, 20, '11111111-1111-1111-1111-111111111111')) = 1, 'Caio vê o perfil público da Ana');

-- ANÔNIMO
select set_config('request.jwt.claims', '', false);
set role anon;
do $$ begin perform count(*) from public.perfis; raise exception 'anon leu perfis';
exception when insufficient_privilege then raise notice '✓ visitante sem login não lê nada'; end $$;

-- STORAGE
reset role;
insert into storage.buckets (id, name, public) values ('avatares','avatares',true),('posts','posts',true),('mensagens','mensagens',false) on conflict do nothing;
set role authenticated;
select pg_temp.como('11111111-1111-1111-1111-111111111111');
insert into storage.objects (bucket_id, name) values ('posts', '11111111-1111-1111-1111-111111111111/foto.jpg');
do $$ begin insert into storage.objects (bucket_id, name) values ('posts', '22222222-2222-2222-2222-222222222222/falsa.jpg'); raise exception 'gravou na pasta alheia';
exception when insufficient_privilege then raise notice '✓ não grava arquivo na pasta de outra pessoa'; end $$;
insert into storage.objects (bucket_id, name) select 'mensagens', public.abrir_conversa_direta('22222222-2222-2222-2222-222222222222') || '/audio.webm';
select pg_temp.como('33333333-3333-3333-3333-333333333333');
select pg_temp.ok((select count(*) from storage.objects where bucket_id = 'mensagens') = 0, 'Caio não lê áudio/foto de conversa alheia');
select pg_temp.como('22222222-2222-2222-2222-222222222222');
select pg_temp.ok((select count(*) from storage.objects where bucket_id = 'mensagens') = 1, 'Bruno lê o áudio da conversa dele');
reset role;
\o
\echo 'TODOS OS TESTES DE RLS PASSARAM'
