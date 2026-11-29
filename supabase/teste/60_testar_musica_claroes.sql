-- Testes da migração 7: nome da música do Clarão em coluna própria e levado para o destaque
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
  ('f1111111-1111-4111-8111-111111111111', 'mu@teste.br', '{"nome":"Mu Sica","usuario":"musica1"}'),
  ('f2222222-2222-4222-8222-222222222222', 'ou@teste.br', '{"nome":"Ou Vinte","usuario":"ouvinte1"}')
  on conflict do nothing;
insert into public.seguidores (seguidor, seguido) values ('f2222222-2222-4222-8222-222222222222', 'f1111111-1111-4111-8111-111111111111') on conflict do nothing;
\set MU '''f1111111-1111-4111-8111-111111111111'''
\set OU '''f2222222-2222-4222-8222-222222222222'''
set role authenticated;
select pg_temp.como(:MU);
insert into public.claroes (midia_tipo, midia_path, legenda, musica, musica_inicio) values ('video', 'f1111111-1111-4111-8111-111111111111/cl.mp4', 'Pôr do sol', 'Asa Branca', 12.5);
select pg_temp.ok((select musica from public.claroes where autor = :MU) = 'Asa Branca', 'Clarão guarda o nome da música');
select pg_temp.barra(format('insert into public.claroes (midia_tipo, midia_path, musica) values (%L, %L, %L)', 'foto', 'x/y.jpg', repeat('m', 61)), 'nome de música com mais de 60 letras é recusado');
select pg_temp.barra(format('insert into public.claroes (midia_tipo, midia_path, musica_inicio) values (%L, %L, -1)', 'foto', 'x/y.jpg'), 'início negativo é recusado');
select pg_temp.barra(format('update public.claroes set musica = %L where autor = %L', 'Outra', 'f1111111-1111-4111-8111-111111111111'), 'música não pode ser trocada depois (sem UPDATE)');
select pg_temp.como(:OU);
select pg_temp.ok((select musica from public.claroes where autor = :MU) = 'Asa Branca', 'quem segue vê o nome da música');
select pg_temp.como(:MU);
select pg_temp.ok(public.destacar_clarao((select id from public.claroes where autor = :MU)) is not null, 'destacar o Clarão');
select pg_temp.ok((select musica || '@' || musica_inicio from public.destaque_itens where autor = :MU) = 'Asa Branca@12.50', 'o destaque leva a música e o início');
reset role;
\o
select 'TODOS OS TESTES DA MÚSICA DOS CLARÕES PASSARAM';
