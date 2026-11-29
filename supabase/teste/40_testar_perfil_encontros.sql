-- Testes de segurança da migração 5: conta privada, dados privados, destaques, Encontros, várias fotos,
-- repostar/marcar, painel de visitas, privacidade de mensagem/comentário, revisão de suspensão, push, excluir conta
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
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'jo@teste.br', '{"nome":"Jo Teste","usuario":"jo"}'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'ka@teste.br', '{"nome":"Ka Teste","usuario":"ka"}'),
  ('cccccccc-cccc-4ccc-8ccc-cccccccccccc', 'lu@teste.br', '{"nome":"Lu Teste","usuario":"lu"}'),
  ('dddddddd-dddd-4ddd-8ddd-dddddddddddd', 'mo@teste.br', '{"nome":"Mo Teste","usuario":"mo"}');
\set J '''aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'''
\set K '''bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'''
\set L '''cccccccc-cccc-4ccc-8ccc-cccccccccccc'''
\set M '''dddddddd-dddd-4ddd-8ddd-dddddddddddd'''
set role authenticated;

-- ===== perfil completo e nota de 24 h =====
select pg_temp.como(:J);
update public.perfis set localizacao = 'Recife, PE', site = 'https://jo.com.br', whatsapp = '5581999990000', nota = 'Bora pro forró?' where id = :J;
select pg_temp.ok((select nota_em is not null from public.perfis where id = :J), 'nota ganha horário do servidor');
select pg_temp.barra(format('update public.perfis set nota_em = now() + interval %L where id = %L', '10 days', :J), 'ninguém estica a nota além de 24 h');
select pg_temp.barra(format('update public.perfis set whatsapp = %L where id = %L', 'abc', :J), 'WhatsApp só com números');
select pg_temp.barra(format('update public.perfis set moderador = true where id = %L', :J), 'ninguém se faz moderador');
insert into public.perfis_privados (nascimento, genero, config) values ('1995-05-15', 'feminino', '{"quem_mensagem":"seguidos","quem_comenta":"seguidos","notif":{"curtidas":false}}');
select pg_temp.barra(format('insert into public.perfis_privados (id, nascimento) values (%L, %L)', :K, '1990-01-01'), 'não cria dados privados de outra pessoa');
select pg_temp.como(:K);
select pg_temp.ok((select count(*) from public.perfis_privados) = 0, 'nascimento e gênero dos outros ficam escondidos');
select pg_temp.barra(format('insert into public.perfis_privados (nascimento) values (%L)', (current_date - 365 * 5)::text), 'menor de 13 anos é recusado');
select pg_temp.barra(format('select public.pref(%L, %L, %L)', :J, 'quem_mensagem', 'todos'), 'ninguém lê as preferências dos outros direto');

-- ===== conta privada =====
select pg_temp.como(:J);
update public.perfis set privado = true where id = :J;
insert into public.posts (autor, legenda) values (:J, 'post privado da Jo');
select pg_temp.como(:K);
select pg_temp.ok((select count(*) from public.posts where autor = :J) = 0, 'conta privada: quem não segue não vê os posts');
select pg_temp.ok((select count(*) from public.feed(null, 20, :J)) = 0, 'conta privada: perfil sem posts para quem não segue');
select pg_temp.ok((select count(*) from public.perfis where id = :J) = 1, 'conta privada: perfil (nome, foto, bio) continua aparecendo');
select pg_temp.barra(format('insert into public.seguidores (seguidor, seguido) values (%L, %L)', :K, :J), 'conta privada: seguir direto é recusado');
insert into public.pedidos_seguir (alvo) values (:J);
select pg_temp.barra(format('insert into public.pedidos_seguir (solicitante, alvo) values (%L, %L)', :L, :J), 'não pede para seguir em nome de outra pessoa');
select pg_temp.barra(format('insert into public.pedidos_seguir (alvo) values (%L)', :L), 'conta pública não recebe pedido');
select pg_temp.barra(format('select public.responder_pedido(%L, true)', :K), 'só a dona da conta aceita o pedido');
select pg_temp.como(:J);
select pg_temp.ok((select count(*) from public.notificacoes where tipo = 'pedido') = 1, 'Jo é avisada do pedido');
select public.responder_pedido(:K, true);
select pg_temp.como(:K);
select pg_temp.ok((select count(*) from public.feed(null, 20, :J)) = 1, 'pedido aceito: Ka passa a ver os posts');
select pg_temp.ok((select count(*) from public.notificacoes where tipo = 'aceitou') = 1, 'Ka é avisada que foi aceita');
select pg_temp.como(:L);
insert into public.pedidos_seguir (alvo) values (:J);
select pg_temp.como(:J);
update public.perfis set privado = false where id = :J;
select pg_temp.ok(exists (select 1 from public.seguidores where seguidor = :L and seguido = :J), 'conta volta a ser pública: pedidos viram seguidores');
update public.perfis set privado = true where id = :J;

-- ===== privacidade de comentários e mensagens =====
select pg_temp.como(:K);
select pg_temp.barra(format('insert into public.comentarios (post_id, texto) select id, %L from public.posts where legenda = %L', 'oi', 'post privado da Jo'), 'só quem a Jo segue comenta');
select pg_temp.barra(format('select public.abrir_conversa_direta(%L)', :J), 'só quem a Jo segue manda mensagem');
select pg_temp.como(:J);
insert into public.seguidores (seguidor, seguido) values (:J, :K);
select pg_temp.como(:K);
insert into public.comentarios (post_id, texto) select id, 'agora pode' from public.posts where legenda = 'post privado da Jo';
select pg_temp.ok(public.abrir_conversa_direta(:J) is not null, 'Jo segue a Ka: mensagem liberada');
insert into public.curtidas (post_id) select id from public.posts where legenda = 'post privado da Jo';
select pg_temp.como(:J);
select pg_temp.ok((select count(*) from public.notificacoes where tipo = 'curtida') = 0, 'curtidas desligadas em Ajustes não notificam');
select pg_temp.ok((select count(*) from public.notificacoes where tipo = 'comentario') = 1, 'comentário ligado notifica');

-- ===== várias fotos, repostar e marcar =====
select pg_temp.como(:K);
insert into public.posts (autor, legenda, midia_tipo, midia_path, extras) values (:K, 'carrossel', 'foto', :K || '/1.webp', array[:K || '/2.webp', :K || '/3.webp']);
select pg_temp.ok((select cardinality(extras) from public.feed(null, 20, :K) where legenda = 'carrossel') = 2, 'post com 3 fotos');
select pg_temp.barra(format('insert into public.posts (autor, midia_tipo, midia_path, extras) values (%L, %L, %L, %L)', :K, 'foto', 'a', (select array_agg('x' || g) from generate_series(1, 10) g)::text), 'no máximo 10 fotos');
select pg_temp.barra(format('insert into public.posts (autor, midia_tipo, midia_path, extras) values (%L, %L, %L, %L)', :K, 'video', 'a', '{b}'), 'carrossel só de fotos');
insert into public.marcacoes (post_id, usuario_id) select id, :L from public.posts where legenda = 'carrossel';
select pg_temp.como(:L);
select pg_temp.barra(format('insert into public.marcacoes (post_id, usuario_id) select id, %L from public.posts where legenda = %L', :M, 'carrossel'), 'só o autor marca pessoas');
select pg_temp.ok((select count(*) from public.feed(null, 20, null, null, false, null, :L)) = 1, 'aba Marcados mostra o post');
select pg_temp.ok((select count(*) from public.notificacoes where tipo = 'marcou') = 1, 'quem foi marcado é avisado');
insert into public.reposts (post_id) select id from public.posts where legenda = 'carrossel';
select pg_temp.ok((select count(*) from public.feed(null, 20, null, null, false, :L)) = 1, 'aba Repostados mostra o post');
insert into public.salvos (post_id) select id from public.posts where legenda = 'carrossel';
select pg_temp.ok((select count(*) from public.feed(null, 20, null, null, true)) = 1, 'aba Salvos mostra o post');
select pg_temp.como(:M);
select pg_temp.ok((select count(*) from public.feed(null, 20, null, null, true)) = 0, 'salvos são só meus');
reset role;
select id as pj from public.posts where legenda = 'post privado da Jo' \gset
set role authenticated;
select pg_temp.como(:M);
select pg_temp.barra(format('insert into public.reposts (post_id) values (%L)', :'pj'), 'não reposta post de conta privada que não segue');

-- ===== painel: visitas ao perfil =====
insert into public.perfil_visitas (perfil_id) values (:K);
insert into public.perfil_visitas (perfil_id) values (:K) on conflict do nothing;
select pg_temp.barra(format('insert into public.perfil_visitas (perfil_id, visitante) values (%L, %L)', :K, :L), 'não registra visita em nome de outra pessoa');
select pg_temp.barra('select * from public.perfil_visitas', 'ninguém lê a lista de visitantes');
select pg_temp.como(:K);
select pg_temp.ok((select visitas_30d from public.painel()) = 1, 'painel conta 1 visita por pessoa por dia');

-- ===== destaques =====
select pg_temp.como(:J);
insert into public.claroes (midia_tipo, midia_path, legenda) values ('foto', :J || '/c.webp', 'praia');
select public.destacar_clarao((select id from public.claroes where legenda = 'praia'), null, 'Viagens') as dj \gset
select pg_temp.ok((select count(*) from public.destaque_itens) = 1, 'Clarão guardado no destaque');
select pg_temp.como(:L);
select pg_temp.ok((select count(*) from public.destaques where autor = :J) = 1, 'seguidor vê os destaques');
select pg_temp.barra(format('select public.destacar_clarao((select id from public.claroes where legenda = %L), null, %L)', 'praia', 'roubado'), 'não destaca Clarão dos outros');
select pg_temp.barra(format('insert into public.destaque_itens (destaque_id, midia_tipo, midia_path) values (%L, %L, %L)', :'dj', 'foto', 'x'), 'não põe item no destaque dos outros');
select pg_temp.como(:M);
select pg_temp.ok((select count(*) from public.destaques where autor = :J) = 0, 'conta privada: destaques só para seguidores');

-- ===== Encontros =====
select pg_temp.como(:K);
insert into public.encontros (titulo, descricao, inicio, local, cidade) values ('Piquenique no parque', 'Leve uma fruta', now() + interval '3 hours', 'Parque da Jaqueira', 'Recife');
select pg_temp.barra(format('insert into public.encontros (titulo, inicio) values (%L, now())', 'Sem lugar'), 'encontro precisa de lugar ou link');
select pg_temp.barra(format('insert into public.encontros (autor, titulo, inicio, local) values (%L, %L, now(), %L)', :L, 'falso', 'x'), 'não cria encontro em nome de outra pessoa');
select pg_temp.como(:M);
insert into public.encontro_presencas (encontro_id, resposta) select id, 'vou' from public.encontros where titulo = 'Piquenique no parque';
insert into public.encontro_comentarios (encontro_id, texto) select id, 'Levo suco!' from public.encontros where titulo = 'Piquenique no parque';
select pg_temp.ok((select vou from public.encontros_lista() where titulo = 'Piquenique no parque') = 1, 'confirmou presença: Vou conta 1');
select pg_temp.ok((select minha from public.encontros_lista('vou')) = 'vou', 'aba Vou mostra o encontro');
select pg_temp.ok((select count(*) from public.encontros_lista('proximos', null, 'recife')) = 1, 'filtro por cidade');
select pg_temp.ok(public.lembrar_meus_encontros() = 1 and public.lembrar_meus_encontros() = 0, 'lembrete sai uma vez só');
update public.encontros set titulo = 'hackeado';
select pg_temp.ok((select titulo from public.encontros where autor = :K) = 'Piquenique no parque', 'só quem criou edita o encontro');
select pg_temp.barra(format('insert into public.encontro_presencas (encontro_id, usuario_id, resposta) select id, %L, %L from public.encontros', :L, 'vou'), 'não confirma presença por outra pessoa');
select pg_temp.como(:K);
select pg_temp.ok((select count(*) from public.notificacoes where tipo in ('encontro', 'encontro_comentario')) = 2, 'criador é avisado de presença e comentário');
insert into public.bloqueios (bloqueado) values (:L);
select pg_temp.como(:L);
select pg_temp.ok((select count(*) from public.encontros where autor = :K) = 0, 'bloqueado não vê o encontro');
select pg_temp.barra(format('insert into public.encontro_presencas (encontro_id, resposta) values (%L, %L)', (select id from public.encontros limit 1), 'vou'), 'bloqueado não confirma presença');

-- ===== conta suspensa: pedido de revisão =====
reset role;
update public.perfis set suspenso = true where id = :M;
set role authenticated;
select pg_temp.como(:L);
select pg_temp.barra(format('insert into public.revisoes (texto) values (%L)', 'Não fiz nada de errado, por favor revejam'), 'quem não está suspenso não pede revisão');
select pg_temp.como(:M);
insert into public.revisoes (texto) values ('Foi um engano, por favor revejam minha conta');
select pg_temp.barra(format('insert into public.revisoes (texto) values (%L)', 'Segundo pedido igualzinho ao primeiro'), 'um pedido aberto por vez');
select pg_temp.barra(format('select public.decidir_revisao((select id from public.revisoes limit 1), true)'), 'suspenso não aprova a própria revisão');
select pg_temp.como(:L);
select pg_temp.ok((select count(*) from public.revisoes) = 0, 'pedido de revisão é só da pessoa e da moderação');
reset role;
update public.perfis set moderador = true where id = :L;
set role authenticated;
select pg_temp.ok((select count(*) from public.revisoes) = 1, 'moderação vê o pedido');
select public.decidir_revisao((select id from public.revisoes limit 1), true, 'Ok, liberada');
select pg_temp.ok(not (select suspenso from public.perfis where id = :M), 'revisão aceita tira a suspensão');

-- ===== push =====
select pg_temp.como(:K);
insert into public.push_inscricoes (tipo, endpoint) values ('fcm', 'token-da-ka');
select pg_temp.barra(format('insert into public.push_inscricoes (usuario_id, tipo, endpoint) values (%L, %L, %L)', :J, 'fcm', 'token-falso'), 'não inscreve aparelho em nome de outra pessoa');
select pg_temp.como(:J);
select pg_temp.ok((select count(*) from public.push_inscricoes) = 0, 'ninguém vê os aparelhos dos outros');

-- ===== excluir conta =====
select pg_temp.como(:M);
select public.excluir_minha_conta();
reset role;
select pg_temp.ok(not exists (select 1 from auth.users where id = :M) and not exists (select 1 from public.perfis where id = :M), 'excluir conta apaga login e perfil');

\o
select 'TODOS OS TESTES DE PERFIL E ENCONTROS PASSARAM';
