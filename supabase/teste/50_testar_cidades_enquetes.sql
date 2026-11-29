-- Testes de segurança da migração 6: comunidades por cidade, enquetes, áudio→texto e selo de verificado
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
create or replace function pg_temp.n(escopo text) returns int language sql as $$ select count(*)::int from public.feed(p_escopo => escopo, p_limite => 50) $$;

reset role;
select pg_temp.ok((select count(*) from public.cidades) = 5571, 'lista do IBGE com 5.571 municípios');
-- Re (Recife), Ol (Olinda, mesma região), Ca (Caruaru, outra região de PE), Sp (São Paulo), Pv (Recife, conta privada), Bl (Recife, vai bloquear Re)
insert into auth.users (id, email, raw_user_meta_data) values
  ('e1111111-1111-4111-8111-111111111111', 're@teste.br', '{"nome":"Re Cife","usuario":"re","cidade_id":"2611606"}'),
  ('e2222222-2222-4222-8222-222222222222', 'ol@teste.br', '{"nome":"Ol Inda","usuario":"ol","cidade_id":"2609600"}'),
  ('e3333333-3333-4333-8333-333333333333', 'ca@teste.br', '{"nome":"Ca Ruaru","usuario":"ca","cidade_id":"2604106"}'),
  ('e4444444-4444-4444-8444-444444444444', 'sp@teste.br', '{"nome":"Sa Paulo","usuario":"sp","cidade_id":"9999999"}'),
  ('e5555555-5555-4555-8555-555555555555', 'pv@teste.br', '{"nome":"Pri Vada","usuario":"pv","cidade_id":"2611606"}'),
  ('e6666666-6666-4666-8666-666666666666', 'bl@teste.br', '{"nome":"Blo Queia","usuario":"bl","cidade_id":"2611606"}');
\set RE '''e1111111-1111-4111-8111-111111111111'''
\set OL '''e2222222-2222-4222-8222-222222222222'''
\set CA '''e3333333-3333-4333-8333-333333333333'''
\set SP '''e4444444-4444-4444-8444-444444444444'''
\set PV '''e5555555-5555-4555-8555-555555555555'''
\set BL '''e6666666-6666-4666-8666-666666666666'''
select pg_temp.ok((select cidade_id from public.perfis where id = :RE) = 2611606, 'cidade escolhida no cadastro vai para o perfil');
select pg_temp.ok((select cidade_id from public.perfis where id = :SP) is null, 'código de cidade inexistente no cadastro é ignorado');
set role authenticated;

-- ===== cidade no perfil =====
select pg_temp.como(:SP);
update public.perfis set cidade_id = 3550308 where id = :SP;
select pg_temp.ok((select cidade_id from public.perfis where id = :SP) = 3550308, 'trocar a cidade em Editar perfil');
select pg_temp.barra(format('update public.perfis set cidade_id = 1234567 where id = %L', :SP), 'cidade que não existe é recusada');
select pg_temp.barra('insert into public.cidades values (1, ''Cidade Falsa'', ''XX'', 1)', 'ninguém cria cidade');
select pg_temp.barra('update public.cidades set nome = ''Hackeada'' where id = 2611606', 'ninguém muda a lista de cidades');
select pg_temp.ok((select nome from public.cidades where id = 2611606) = 'Recife', 'lista de cidades segue intacta');

-- ===== posts marcados com cidade =====
select pg_temp.como(:RE); insert into public.posts (legenda, cidade_id) values ('Chuva em Boa Viagem', 2611606);
insert into public.posts (legenda) values ('Post sem cidade marcada');
select pg_temp.como(:OL); insert into public.posts (legenda, cidade_id) values ('Carnaval de Olinda chegando', 2609600);
select pg_temp.como(:CA); insert into public.posts (legenda, cidade_id) values ('São João de Caruaru', 2604106);
select pg_temp.como(:SP); insert into public.posts (legenda, cidade_id) values ('Garoa na Paulista', 3550308);
select pg_temp.como(:PV); update public.perfis set privado = true where id = :PV; insert into public.posts (legenda, cidade_id) values ('Post de conta privada', 2611606);
select pg_temp.como(:BL); insert into public.posts (legenda, cidade_id) values ('Post de quem bloqueou', 2611606);
insert into public.bloqueios (bloqueado) values (:RE);

select pg_temp.como(:RE);
select pg_temp.ok(pg_temp.n('cidade') = 1, 'Minha cidade: só Recife (sem a conta privada e sem quem me bloqueou)');
select pg_temp.ok(pg_temp.n('regiao') = 2, 'Região: Recife + Olinda (mesma região imediata do IBGE)');
select pg_temp.ok(pg_temp.n('brasil') = 4, 'Brasil: todos os posts com cidade que eu posso ver');
select pg_temp.ok(not exists (select 1 from public.feed(p_escopo => 'brasil') where legenda = 'Post sem cidade marcada'), '"não marcar cidade" fica fora das comunidades');
select pg_temp.ok((select count(*) from public.feed(p_escopo => 'brasil') where legenda like 'Post de%') = 0, 'conta privada e bloqueio respeitados no Brasil');
-- seguir a conta privada (pedido aceito) libera o post dela
select pg_temp.como(:PV); insert into public.seguidores (seguidor, seguido) select :RE, :PV where false; -- (seguir direto é proibido; simula o aceite)
reset role; insert into public.seguidores (seguidor, seguido) values (:RE, :PV); set role authenticated;
select pg_temp.como(:RE);
select pg_temp.ok(pg_temp.n('cidade') = 2, 'quem segue a conta privada vê o post dela na cidade');
-- silenciar
insert into public.silenciados (silenciado) values (:OL);
select pg_temp.ok(pg_temp.n('regiao') = 2, 'silenciado some da Região (fica Recife + privada)');
delete from public.silenciados where silenciado = :OL;
-- oculto pela moderação e conta suspensa
reset role;
update public.posts set oculto = true where legenda = 'Garoa na Paulista';
update public.perfis set suspenso = true where id = :CA;
set role authenticated;
select pg_temp.como(:RE);
select pg_temp.ok(not exists (select 1 from public.feed(p_escopo => 'brasil') where legenda in ('Garoa na Paulista', 'São João de Caruaru')), 'post oculto e conta suspensa somem das comunidades');
select pg_temp.como(:SP);
select pg_temp.ok(exists (select 1 from public.feed(p_escopo => 'brasil') where legenda = 'Garoa na Paulista'), 'o autor ainda vê o próprio post oculto');
reset role; update public.perfis set suspenso = false where id = :CA; update public.posts set oculto = false where legenda = 'Garoa na Paulista'; set role authenticated;
-- sem cidade no perfil: Minha cidade e Região vazias, Brasil funciona
reset role; insert into auth.users (id, email, raw_user_meta_data) values ('e7777777-7777-4777-8777-777777777777', 'nc@teste.br', '{"nome":"Sem Cidade","usuario":"nc"}'); set role authenticated;
select pg_temp.como('e7777777-7777-4777-8777-777777777777');
select pg_temp.ok(pg_temp.n('cidade') = 0 and pg_temp.n('regiao') = 0 and pg_temp.n('brasil') >= 4, 'sem cidade: Minha cidade/Região vazias, Brasil mostra tudo');
select pg_temp.ok((select count(*) from public.feed()) = 0, 'o Início normal continua igual (só quem eu sigo)');

-- ===== encontros com cidade =====
select pg_temp.como(:OL);
insert into public.encontros (titulo, inicio, local, cidade, cidade_id) values ('Roda de coco', now() + interval '2 days', 'Alto da Sé', 'Olinda', 2609600);
select pg_temp.como(:RE);
select pg_temp.ok((select count(*) from public.encontros_lista(p_escopo => 'regiao')) >= 1 and (select count(*) from public.encontros_lista(p_escopo => 'cidade') where titulo = 'Roda de coco') = 0, 'Encontros: Região inclui Olinda, Minha cidade não');
select pg_temp.como(:SP);
select pg_temp.ok((select count(*) from public.encontros_lista(p_escopo => 'regiao') where titulo = 'Roda de coco') = 0, 'Encontros de outra região não aparecem em Região');

-- ===== enquetes =====
select pg_temp.como(:RE);
insert into public.posts (legenda, cidade_id) values ('Melhor praia do Recife?', 2611606);
insert into public.enquetes (post_id, opcoes, fecha_em) values ((select id from public.posts where legenda = 'Melhor praia do Recife?'), array['Boa Viagem', 'Pina', 'Candeias'], now() + interval '1 day');
\set PQ '(select id from public.posts where legenda = ''Melhor praia do Recife?'')'
select pg_temp.barra(format('insert into public.enquetes (post_id, opcoes, fecha_em) values ((select id from public.posts where legenda = %L), array[%L], now() + interval %L)', 'Post sem cidade marcada', 'só uma', '1 day'), 'enquete precisa de 2 a 4 opções');
select pg_temp.barra(format('insert into public.enquetes (post_id, opcoes, fecha_em) values ((select id from public.posts where legenda = %L), array[%L, %L], now() + interval %L)', 'Post sem cidade marcada', 'a', 'b', '30 days'), 'duração máxima de 7 dias');
select pg_temp.como(:OL);
select pg_temp.barra(format('insert into public.enquetes (post_id, opcoes, fecha_em) values ((select id from public.posts where legenda = %L), array[%L, %L], now() + interval %L)', 'Chuva em Boa Viagem', 'a', 'b', '1 day'), 'só o autor do post cria a enquete');
insert into public.enquete_votos (post_id, opcao) values (:PQ, 1);
select pg_temp.barra(format('insert into public.enquete_votos (post_id, opcao) values (%s, 0)', '(select id from public.posts where legenda = ''Melhor praia do Recife?'')'), 'um voto por pessoa');
select pg_temp.barra(format('update public.enquete_votos set opcao = 2 where post_id = %s', '(select id from public.posts where legenda = ''Melhor praia do Recife?'')'), 'voto não muda depois');
select pg_temp.como(:SP);
select pg_temp.barra(format('insert into public.enquete_votos (post_id, opcao) values (%s, 3)', '(select id from public.posts where legenda = ''Melhor praia do Recife?'')'), 'opção que não existe é recusada');
insert into public.enquete_votos (post_id, opcao) values (:PQ, 1);
select pg_temp.ok((select votos = array[0, 2, 0] and total = 2 and meu = 1 from public.enquetes_de(array[:PQ])), 'resultado: contagem por opção e o meu voto');
select pg_temp.ok((select count(*) from public.enquete_votos) = 1, 'ninguém vê quem votou em quê (só o próprio voto)');
select pg_temp.como(:BL);
select pg_temp.ok((select count(*) from public.enquetes_de(array[:PQ])) = 0, 'quem eu bloqueei não vê a enquete');
select pg_temp.barra(format('insert into public.enquete_votos (post_id, opcao) values (%s, 0)', '(select id from public.posts where legenda = ''Melhor praia do Recife?'')'), 'bloqueio impede votar');
reset role; update public.enquetes set fecha_em = now() - interval '1 minute' where post_id = :PQ; set role authenticated;
select pg_temp.como(:PV);
select pg_temp.barra(format('insert into public.enquete_votos (post_id, opcao) values (%s, 0)', '(select id from public.posts where legenda = ''Melhor praia do Recife?'')'), 'enquete encerrada não aceita voto');
-- enquete em grupo fechado: só membros
select pg_temp.como(:RE);
insert into public.grupos (nome, privado) values ('Fechado do Re', true);
insert into public.posts (legenda, grupo_id) values ('Pizza ou açaí?', (select id from public.grupos where nome = 'Fechado do Re'));
insert into public.enquetes (post_id, opcoes, fecha_em) values ((select id from public.posts where legenda = 'Pizza ou açaí?'), array['Pizza', 'Açaí'], now() + interval '1 hour');
select pg_temp.como(:OL);
select pg_temp.ok((select count(*) from public.enquetes_de(array[(select id from public.posts where legenda = 'Pizza ou açaí?')])) = 0 and (select count(*) from public.enquetes) = 1, 'enquete de grupo fechado só para membros');

-- ===== áudio que vira texto =====
select pg_temp.como(:RE);
insert into public.posts (legenda, midia_tipo, midia_path, transcricao) values ('Recado', 'audio', 're/a.webm', 'Oi gente, bom dia');
select pg_temp.barra(format('insert into public.posts (legenda, transcricao) values (%L, %L)', 'texto', 'transcrição sem áudio'), 'transcrição só em post de áudio ou vídeo');
update public.posts set transcricao = 'Oi gente, bom dia!' where legenda = 'Recado';
select pg_temp.como(:OL);
update public.posts set transcricao = 'pichado' where legenda = 'Recado';
select pg_temp.ok((select transcricao from public.posts where legenda = 'Recado') = 'Oi gente, bom dia!', 'só o autor corrige o texto do áudio');
select pg_temp.ok((select transcricao from public.feed(p_autor => :RE) where legenda = 'Recado') = 'Oi gente, bom dia!', 'feed traz o texto do áudio');

-- ===== selo de verificado =====
select pg_temp.como(:RE);
select pg_temp.barra(format('update public.perfis set verificado = true where id = %L', :RE), 'ninguém se dá o selo');
select pg_temp.barra(format('select public.definir_verificado(%L, true)', :RE), 'só a moderação usa definir_verificado');
reset role; update public.perfis set moderador = true where id = :SP; set role authenticated;
select pg_temp.como(:SP);
select public.definir_verificado(:RE, true);
select pg_temp.ok((select verificado from public.perfis where id = :RE), 'moderação dá o selo');
select pg_temp.como(:OL);
select pg_temp.ok((select autor_verificado from public.feed(p_escopo => 'regiao') where autor = :RE limit 1), 'selo aparece no feed');
select pg_temp.ok((select autor_verificado from public.encontros_lista() where autor = :OL limit 1) = false, 'selo falso para quem não tem');
select pg_temp.como(:SP);
select public.definir_verificado(:RE, false);
select pg_temp.ok(not (select verificado from public.perfis where id = :RE), 'moderação tira o selo');

\o
select 'TODOS OS TESTES DE CIDADES, ENQUETES, TEXTO DO ÁUDIO E SELO PASSARAM';
