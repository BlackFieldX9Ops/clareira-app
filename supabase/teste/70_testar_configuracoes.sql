-- Testes da migração 8 (v0.6): conexões, público, comentários, menções, curtidas ocultas, compartilhar, melhores amigos,
-- bloqueio, reações, fixar, sensível, mensagens, termos/18+, login por usuário e exclusão em 30 dias.
\set QUIET on
\pset tuples_only on
\o /dev/null
create or replace function pg_temp.como(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, false); end $$;
create or replace function pg_temp.ok(cond boolean, nome text) returns void language plpgsql as $$
begin if coalesce(cond, false) then raise notice '✓ %', nome; else raise exception '✗ FALHOU: %', nome; end if; end $$;
create or replace function pg_temp.barra(cmd text, nome text) returns void language plpgsql as $$
begin
  begin execute cmd; exception when others then raise notice '✓ %', nome; return; end;
  raise exception '✗ FALHOU (deixou passar): %', nome;
end $$;
create or replace function pg_temp.linhas(cmd text) returns int language plpgsql as $$
declare n int; begin execute cmd; get diagnostics n = row_count; return n; end $$;
reset role;
insert into auth.users (id, email, encrypted_password, raw_user_meta_data) values
  ('a6000000-0000-4000-8000-00000000000a', 'ana6@teste.br', crypt('senha-da-ana', gen_salt('bf')), '{"nome":"Ana Seis","usuario":"ana6","nascimento":"1990-05-01","aceitou_termos":"true"}'),
  ('b6000000-0000-4000-8000-00000000000b', 'bia6@teste.br', crypt('senha-da-bia', gen_salt('bf')), '{"nome":"Bia Seis","usuario":"bia6"}'),
  ('c6000000-0000-4000-8000-00000000000c', 'caio6@teste.br', crypt('senha-do-caio', gen_salt('bf')), '{"nome":"Caio Seis","usuario":"caio6"}'),
  ('d6000000-0000-4000-8000-00000000000d', 'davi6@teste.br', crypt('senha-do-davi', gen_salt('bf')), '{"nome":"Davi Seis","usuario":"davi6"}')
  on conflict do nothing;
\set A '''a6000000-0000-4000-8000-00000000000a'''
\set B '''b6000000-0000-4000-8000-00000000000b'''
\set C '''c6000000-0000-4000-8000-00000000000c'''
\set D '''d6000000-0000-4000-8000-00000000000d'''
-- cadastro: termos e nascimento vieram junto
select pg_temp.ok((select termos_em is not null and nascimento = '1990-05-01' from public.perfis_privados where id = :A), 'cadastro grava nascimento e a hora do aceite dos Termos');
select pg_temp.barra($q$insert into auth.users (id, email, raw_user_meta_data) values ('e6000000-0000-4000-8000-00000000000e', 'menor@teste.br', json_build_object('nome','Menor','usuario','menor6','nascimento', (current_date - interval '17 years')::date::text)::jsonb)$q$, 'cadastro com menos de 18 anos é recusado');
-- C e B seguem A (público); D não segue ninguém
insert into public.seguidores (seguidor, seguido) values (:B, :A), (:C, :A) on conflict do nothing;
set role authenticated;

-- ---------- termos e idade ----------
select pg_temp.como(:B);
insert into public.perfis_privados (id, config) values (:B, '{}') on conflict (id) do update set config = '{}';
update public.perfis_privados set termos_em = now() - interval '1 year' where id = :B;
select pg_temp.ok((select termos_em is null from public.perfis_privados where id = :B), 'ninguém grava a data dos Termos direto');
select public.aceitar_termos();
select pg_temp.ok((select termos_em is not null from public.perfis_privados where id = :B), 'aceitar_termos grava a hora do servidor');
select pg_temp.barra(format('update public.perfis_privados set nascimento = %L where id = %L', (current_date - interval '16 years')::date, 'b6000000-0000-4000-8000-00000000000b'), 'nascimento com menos de 18 anos é recusado');
update public.perfis_privados set nascimento = '2000-01-01' where id = :B;
select pg_temp.ok((select nascimento = '2000-01-01' from public.perfis_privados where id = :B), 'nascimento de adulto é aceito');

-- ---------- conexões ----------
select pg_temp.como(:A);
select pg_temp.ok(public.pedir_conexao(:B) = 'pedido', 'A pede conexão a B');
select pg_temp.barra(format('insert into public.conexoes (de, para, aceita) values (%L, %L, true)', 'a6000000-0000-4000-8000-00000000000a', 'c6000000-0000-4000-8000-00000000000c'), 'ninguém cria conexão aceita direto na tabela');
select pg_temp.como(:C);
select pg_temp.ok((select count(*) from public.conexoes where para = :B) = 0, 'quem não é da conexão não vê o pedido');
select pg_temp.barra(format('select public.responder_conexao(%L, true)', 'a6000000-0000-4000-8000-00000000000a'), 'C não aceita pedido que não é para ele');
select pg_temp.como(:B);
select pg_temp.ok((select count(*) from public.notificacoes where usuario_id = :B and tipo = 'conexao_pedido') = 1, 'B recebe aviso do pedido de conexão');
select pg_temp.barra(format('update public.conexoes set aceita = true where de = %L', 'a6000000-0000-4000-8000-00000000000a'), 'ninguém aceita pedido mudando a tabela direto');
select pg_temp.ok((select not aceita from public.conexoes where de = :A and para = :B), 'pedido continua pendente sem responder_conexao');
select public.responder_conexao(:A, true);
select pg_temp.ok(public.conectados(:A), 'B aceita e fica conectado com A');
select pg_temp.como(:A);
select pg_temp.ok(public.conectados(:B) and (select count(*) from public.notificacoes where usuario_id = :A and tipo = 'conexao_aceita') = 1, 'A vê a conexão e recebe o aviso de aceite');
select pg_temp.ok(public.pedir_conexao(:B) = 'conectados', 'pedir de novo diz que já estão conectados');
select pg_temp.como(:D);
select pg_temp.ok(public.pedir_conexao(:A) = 'pedido', 'D pede conexão a A');
select pg_temp.como(:A);
select pg_temp.ok(public.pedir_conexao(:D) = 'conectados', 'A pedir de volta aceita o pedido de D');
delete from public.conexoes where de = :D and para = :A;
select pg_temp.ok(not public.conectados(:D), 'qualquer um dos dois desfaz a conexão');
select public.pedir_conexao(:D);
select pg_temp.como(:D);
select public.responder_conexao(:A, false);
select pg_temp.ok((select count(*) from public.conexoes where de = :A and para = :D) = 0, 'recusar apaga o pedido');

-- ---------- público da publicação ----------
select pg_temp.como(:A);
insert into public.posts (autor, legenda, publico) values (:A, 'Só para conexões', 'conexoes'), (:A, 'Para todo mundo', 'todos');
select pg_temp.como(:B);
select pg_temp.ok((select count(*) from public.posts where autor = :A) = 2, 'conexão vê o post "Só conexões"');
select pg_temp.ok((select count(*) from public.feed() where autor = :A) = 2, 'conexão vê no Início');
select pg_temp.como(:C);
select pg_temp.ok((select count(*) from public.posts where autor = :A) = 1, 'quem só segue não vê o post "Só conexões"');
select pg_temp.ok((select count(*) from public.feed(p_autor => :A)) = 1, 'nem no perfil');
select pg_temp.barra(format('insert into public.posts (autor, legenda, publico) values (%L, %L, %L)', 'c6000000-0000-4000-8000-00000000000c', 'x', 'amigos'), 'público inválido é recusado');

-- ---------- quem pode comentar e comentários desligados ----------
select pg_temp.como(:A);
insert into public.perfis_privados (id, config) values (:A, '{"quem_comenta":"conexoes"}') on conflict (id) do update set config = '{"quem_comenta":"conexoes"}';
select pg_temp.como(:C);
select pg_temp.ok(public.posso_comentar((select id from public.posts where legenda = 'Para todo mundo')) = 'conexoes', 'C fica sabendo: "Só conexões podem comentar"');
select pg_temp.barra(format('insert into public.comentarios (post_id, autor, texto) values (%L, %L, %L)', (select id from public.posts where legenda = 'Para todo mundo'), 'c6000000-0000-4000-8000-00000000000c', 'oi'), 'quem não é conexão não comenta');
select pg_temp.como(:B);
select pg_temp.ok(public.posso_comentar((select id from public.posts where legenda = 'Para todo mundo')) = 'ok', 'conexão pode comentar');
insert into public.comentarios (post_id, autor, texto) values ((select id from public.posts where legenda = 'Para todo mundo'), :B, 'Que legal!');
select pg_temp.como(:A);
update public.perfis_privados set config = '{}' where id = :A;
update public.posts set comentarios_off = true where legenda = 'Para todo mundo';
select pg_temp.como(:B);
select pg_temp.ok(public.posso_comentar((select id from public.posts where legenda = 'Para todo mundo')) = 'desligados', 'comentários desligados aparecem como desligados');
select pg_temp.barra(format('insert into public.comentarios (post_id, autor, texto) values (%L, %L, %L)', (select id from public.posts where legenda = 'Para todo mundo'), 'b6000000-0000-4000-8000-00000000000b', 'de novo'), 'ninguém comenta com os comentários desligados');
select pg_temp.ok(pg_temp.linhas(format('update public.posts set comentarios_off = false where legenda = %L', 'Para todo mundo')) = 0, 'só o autor liga e desliga os comentários');
select pg_temp.como(:A);
update public.posts set comentarios_off = false where legenda = 'Para todo mundo';
select pg_temp.como(:C);
select pg_temp.ok(public.posso_comentar((select id from public.posts where legenda = 'Para todo mundo')) = 'ok', 'religados: quem segue volta a comentar');

-- ---------- respostas, curtidas em comentários e menções ----------
insert into public.comentarios (post_id, autor, texto, resposta_a) values ((select id from public.posts where legenda = 'Para todo mundo'), :C, 'Concordo, @bia6', (select id from public.comentarios where texto = 'Que legal!'));
select pg_temp.como(:B);
select pg_temp.ok((select count(*) from public.notificacoes where usuario_id = :B and tipo = 'resposta') = 1, 'B recebe aviso de resposta ao comentário');
select pg_temp.ok((select count(*) from public.notificacoes where usuario_id = :B and tipo = 'mencao') = 1, 'B recebe aviso de menção no comentário');
select pg_temp.como(:A);
insert into public.comentario_curtidas (comentario_id, usuario_id) values ((select id from public.comentarios where texto = 'Que legal!'), :A);
select pg_temp.ok((select count(*) from public.comentario_curtidas) = 1, 'A curte o comentário');
select pg_temp.como(:B);
select pg_temp.ok((select count(*) from public.notificacoes where usuario_id = :B and tipo = 'curtida_comentario') = 1, 'B recebe aviso de curtida no comentário');
insert into public.perfis_privados (id, config) values (:B, '{"notif":{"mencoes":false}}') on conflict (id) do update set config = '{"notif":{"mencoes":false}}';
select pg_temp.como(:A);
insert into public.posts (autor, legenda) values (:A, 'Bom dia, @bia6 e @caio6!');
select pg_temp.como(:B);
select pg_temp.ok((select count(*) from public.notificacoes where usuario_id = :B and tipo = 'mencao') = 1, 'menções desligadas: B não recebe a nova');
select pg_temp.como(:C);
select pg_temp.ok((select count(*) from public.notificacoes where usuario_id = :C and tipo = 'mencao') = 1, 'C recebe a menção no post');
select pg_temp.barra(format('insert into public.comentario_curtidas (comentario_id, usuario_id) values (%L, %L)', (select id from public.comentarios where texto = 'Que legal!'), 'a6000000-0000-4000-8000-00000000000a'), 'ninguém curte comentário no nome de outra pessoa');

-- ---------- ocultar número de curtidas ----------
select pg_temp.como(:A);
update public.perfis set ocultar_curtidas = true where id = :A;
select pg_temp.como(:B);
insert into public.curtidas (post_id, usuario_id) values ((select id from public.posts where legenda = 'Para todo mundo'), :B);
select pg_temp.como(:C);
select pg_temp.ok((select curtidas is null and curtidas_ocultas from public.feed(p_autor => :A) where legenda = 'Para todo mundo'), 'os outros não veem quantas curtidas');
select pg_temp.ok((select count(*) from public.curtidas where post_id = (select id from public.posts where legenda = 'Para todo mundo')) = 0, 'nem quem curtiu');
select pg_temp.como(:A);
select pg_temp.ok((select curtidas = 1 from public.feed(p_autor => :A) where legenda = 'Para todo mundo'), 'o autor continua vendo o número');
update public.perfis set ocultar_curtidas = false where id = :A;

-- ---------- permitir compartilhamento ----------
update public.perfis set permitir_compartilhar = false where id = :A;
select pg_temp.como(:C);
select pg_temp.ok((select not pode_compartilhar from public.feed(p_autor => :A) where legenda = 'Para todo mundo'), 'botão Compartilhar some para os outros');
select pg_temp.barra(format('insert into public.reposts (post_id, usuario_id) values (%L, %L)', (select id from public.posts where legenda = 'Para todo mundo'), 'c6000000-0000-4000-8000-00000000000c'), 'compartilhamento desligado: ninguém reposta');
select pg_temp.como(:A);
insert into public.posts (autor, legenda, midia_tipo, midia_path, lampejo, duracao) values (:A, 'Lampejo sem compartilhar', 'video', 'a/l.webm', true, 10);
select pg_temp.ok((select pode_compartilhar from public.lampejos(p_autor => :A) where legenda = 'Lampejo sem compartilhar'), 'Lampejos: o autor pode compartilhar o próprio');
select pg_temp.como(:C);
select pg_temp.ok((select not pode_compartilhar from public.lampejos(p_autor => :A) where legenda = 'Lampejo sem compartilhar'), 'Lampejos: botão Enviar some para os outros');
select pg_temp.como(:A);
delete from public.posts where legenda = 'Lampejo sem compartilhar';
insert into public.reposts (post_id, usuario_id) values ((select id from public.posts where legenda = 'Para todo mundo'), :A);
select pg_temp.ok((select count(*) from public.reposts where usuario_id = :A) = 1, 'o autor reposta no próprio perfil');
update public.perfis set permitir_compartilhar = true where id = :A;
select pg_temp.como(:C);
insert into public.reposts (post_id, usuario_id) values ((select id from public.posts where legenda = 'Para todo mundo'), :C);
select pg_temp.ok((select count(*) from public.reposts where usuario_id = :C) = 1, 'ligado: quem segue reposta');
select pg_temp.como(:B);
select pg_temp.barra(format('insert into public.reposts (post_id, usuario_id) values (%L, %L)', (select id from public.posts where legenda = 'Só para conexões'), 'b6000000-0000-4000-8000-00000000000b'), 'post "Só conexões" não é repostado');

-- ---------- busca e perfil profissional ----------
select pg_temp.como(:A);
update public.perfis set aparecer_busca = false, cargo = 'Ceramista', empresa = 'Ateliê Seis', competencias = '{Cerâmica,Esmaltes}',
  experiencia = '[{"cargo":"Professora","empresa":"Escola","inicio":"2020","fim":""}]', formacao = '[{"curso":"Artes","instituicao":"UFPE","fim":"2015"}]' where id = :A;
select pg_temp.ok((select cargo = 'Ceramista' and not aparecer_busca from public.perfis where id = :A), 'perfil profissional e "aparecer na busca" salvam');
select pg_temp.barra(format('update public.perfis set competencias = %L where id = %L', (select array_agg('c' || g) from generate_series(1, 21) g), 'a6000000-0000-4000-8000-00000000000a'), 'mais de 20 competências é recusado');
select pg_temp.barra(format('update public.perfis set exclusao_em = now() where id = %L', 'a6000000-0000-4000-8000-00000000000a'), 'ninguém marca a exclusão direto na tabela');
select pg_temp.como(:C);
select pg_temp.ok(pg_temp.linhas(format('update public.perfis set cargo = %L where id = %L', 'hack', 'a6000000-0000-4000-8000-00000000000a')) = 0, 'ninguém muda o perfil de outra pessoa');

-- ---------- melhores amigos e Clarão só para eles ----------
select pg_temp.como(:A);
insert into public.melhores_amigos (dono, amigo) values (:A, :B);
insert into public.claroes (midia_tipo, midia_path, legenda, publico) values ('foto', 'a6000000-0000-4000-8000-00000000000a/mf.jpg', 'Só melhores', 'melhores'), ('foto', 'a6000000-0000-4000-8000-00000000000a/td.jpg', 'Para todos', 'todos');
select pg_temp.ok((select count(*) from public.notificacoes where usuario_id = :B and ator = :A and tipo not in ('conexao_aceita','conexao_pedido','curtida_comentario','resposta','mencao')) = 0, 'ninguém é avisado de entrar na lista');
select pg_temp.como(:B);
select pg_temp.ok((select count(*) from public.claroes where autor = :A) = 2, 'melhor amigo vê o Clarão só para eles');
select pg_temp.ok((select count(*) from public.melhores_amigos) = 0, 'a lista é só de quem fez (B não vê a de A)');
select pg_temp.como(:C);
select pg_temp.ok((select count(*) from public.claroes where autor = :A) = 1, 'quem segue mas não está na lista não vê');
select pg_temp.ok(not public.pode_ver_clarao((select id from public.claroes where legenda = 'Só melhores')), 'pode_ver_clarao concorda');
select pg_temp.barra(format('insert into public.melhores_amigos (dono, amigo) values (%L, %L)', 'a6000000-0000-4000-8000-00000000000a', 'c6000000-0000-4000-8000-00000000000c'), 'ninguém mexe na lista de outra pessoa');

-- ---------- reações aos Clarões ----------
insert into public.clarao_reacoes (clarao_id, usuario_id, emoji) values ((select id from public.claroes where legenda = 'Para todos'), :C, '🔥');
update public.clarao_reacoes set emoji = '😍' where usuario_id = :C;
select pg_temp.como(:B);
select pg_temp.ok((select count(*) from public.clarao_reacoes) = 0, 'B não vê a reação de C');
select pg_temp.como(:D);
select pg_temp.barra(format('insert into public.clarao_reacoes (clarao_id, usuario_id, emoji) values (%L, %L, %L)', (select id from public.claroes where legenda = 'Para todos' limit 1), 'd6000000-0000-4000-8000-00000000000d', '🔥'), 'quem não vê o Clarão não reage');
select pg_temp.como(:A);
select pg_temp.ok((select emoji from public.clarao_reacoes where usuario_id = :C) = '😍', 'dono vê quem reagiu e com o quê');
select pg_temp.ok((select count(*) from public.notificacoes where usuario_id = :A and tipo = 'reacao_clarao') = 1, 'dono recebe aviso da reação');
select pg_temp.barra(format('insert into public.clarao_reacoes (clarao_id, usuario_id, emoji) values (%L, %L, %L)', (select id from public.claroes where legenda = 'Para todos'), 'a6000000-0000-4000-8000-00000000000a', '🔥'), 'ninguém reage ao próprio Clarão');

-- ---------- fixar e editar legenda ----------
insert into public.posts (autor, legenda) values (:A, 'p3'), (:A, 'p4');
update public.posts set fixado_em = now() where autor = :A and legenda in ('Para todo mundo', 'Só para conexões', 'p3');
select pg_temp.ok((select count(*) from public.fixados(:A)) = 3, 'fixa até 3 publicações');
select pg_temp.barra(format('update public.posts set fixado_em = now() where autor = %L and legenda = %L', 'a6000000-0000-4000-8000-00000000000a', 'p4'), 'a quarta publicação fixada é recusada');
update public.posts set legenda = 'p3 editado' where legenda = 'p3';
select pg_temp.ok((select editado_em is not null from public.posts where legenda = 'p3 editado'), 'editar a legenda marca como editado');
select pg_temp.como(:C);
select pg_temp.ok(pg_temp.linhas(format('update public.posts set fixado_em = null where autor = %L', 'a6000000-0000-4000-8000-00000000000a')) = 0, 'ninguém desafixa post de outra pessoa');
select pg_temp.ok((select count(*) from public.fixados(:A)) = 2, 'quem não é conexão não vê o fixado "Só conexões"');

-- ---------- conteúdo sensível ----------
select pg_temp.como(:A);
insert into public.posts (autor, legenda, sensivel) values (:A, 'Cena forte', true);
select pg_temp.como(:C);
select pg_temp.ok((select sensivel from public.feed(p_autor => :A) where legenda = 'Cena forte'), 'padrão (desfocar): aparece marcado como sensível');
insert into public.perfis_privados (id, config) values (:C, '{"sensivel":"ocultar"}') on conflict (id) do update set config = '{"sensivel":"ocultar"}';
select pg_temp.ok((select count(*) from public.feed(p_autor => :A) where legenda = 'Cena forte') = 0, 'Ocultar: sensível nem aparece');
select pg_temp.como(:A);
select pg_temp.ok((select count(*) from public.feed(p_autor => :A) where legenda = 'Cena forte') = 1, 'o autor sempre vê o próprio');

-- ---------- mensagens: quem pode me enviar ----------
insert into public.perfis_privados (id, config) values (:A, '{"quem_mensagem":"conexoes"}') on conflict (id) do update set config = '{"quem_mensagem":"conexoes"}';
select pg_temp.como(:C);
select pg_temp.barra(format('select public.abrir_conversa_direta(%L)', 'a6000000-0000-4000-8000-00000000000a'), 'Só conexões: C não começa conversa');
select pg_temp.como(:B);
select pg_temp.ok(public.abrir_conversa_direta(:A) is not null, 'Só conexões: conexão começa conversa');
select pg_temp.como(:A);
update public.perfis_privados set config = '{"quem_mensagem":"ninguem"}' where id = :A;
select pg_temp.como(:D);
do $$ begin perform public.abrir_conversa_direta('a6000000-0000-4000-8000-00000000000a'); raise exception 'deixou'; exception when others then
  if sqlerrm like '%não está recebendo mensagens%' then raise notice '✓ Ninguém: quem tenta recebe o aviso'; else raise exception '✗ FALHOU: aviso errado: %', sqlerrm; end if; end $$;

-- ---------- bloquear ----------
select pg_temp.como(:A);
insert into public.bloqueios (bloqueador, bloqueado) values (:A, :B);
select pg_temp.ok((select count(*) from public.melhores_amigos where amigo = :B) = 0 and not public.conectados(:B), 'bloquear tira dos melhores amigos e da conexão');
select pg_temp.como(:B);
select pg_temp.ok((select count(*) from public.posts where autor = :A) = 0 and (select count(*) from public.claroes where autor = :A) = 0, 'bloqueado não vê posts nem Clarões');
select pg_temp.barra(format('select public.pedir_conexao(%L)', 'a6000000-0000-4000-8000-00000000000a'), 'bloqueado não pede conexão');
select pg_temp.como(:A);
delete from public.bloqueios where bloqueado = :B;

-- ---------- entrar com usuário ----------
set role anon;
select pg_temp.ok(public.email_para_login('ana6', 'senha-da-ana') = 'ana6@teste.br', 'usuário + senha certa devolve o e-mail');
select pg_temp.ok(public.email_para_login('@Ana6', 'senha-da-ana') = 'ana6@teste.br', 'aceita @ e maiúsculas');
select pg_temp.ok(public.email_para_login('ana6', 'errada') is null, 'senha errada não devolve nada');
select pg_temp.ok(public.email_para_login('ninguem6', 'x') is null, 'usuário que não existe não devolve nada');
select public.email_para_login('ana6', 'errada'); select public.email_para_login('ana6', 'errada'); select public.email_para_login('ana6', 'errada'); select public.email_para_login('ana6', 'errada');
select pg_temp.barra($q$select public.email_para_login('ana6', 'senha-da-ana')$q$, 'depois de 5 erros em 15 min, bloqueia por um tempo');
select pg_temp.barra('select count(*) from public.login_tentativas', 'ninguém lê as tentativas');
reset role;
delete from public.login_tentativas;
set role authenticated;

-- ---------- excluir conta em 30 dias ----------
select pg_temp.como(:D);
insert into public.posts (autor, legenda) values (:D, 'Post do Davi');
select pg_temp.ok(public.agendar_exclusao() > now() + interval '29 days', 'marca a exclusão para daqui a 30 dias');
select pg_temp.ok((select exclusao_em is not null from public.perfis where id = :D), 'a própria pessoa vê a data');
select pg_temp.como(:C);
select pg_temp.ok((select count(*) from public.perfis where id = :D) = 0 and (select count(*) from public.posts where autor = :D) = 0, 'durante o prazo, perfil e posts somem para os outros');
select pg_temp.barra('select public.excluir_contas_vencidas()', 'ninguém logado roda a exclusão definitiva');
select pg_temp.como(:D);
select public.cancelar_exclusao();
select pg_temp.como(:C);
select pg_temp.ok((select count(*) from public.posts where autor = :D) = 1, 'cancelar a exclusão traz tudo de volta');
select pg_temp.como(:D);
select public.agendar_exclusao();
reset role;
update public.perfis set exclusao_em = now() - interval '1 minute' where id = :D;
select pg_temp.ok(public.excluir_contas_vencidas() = 1, 'depois de 30 dias a conta é apagada');
select pg_temp.ok(not exists (select 1 from auth.users where id = :D) and not exists (select 1 from public.posts where autor = :D), 'apaga a conta e os posts de vez');
select pg_temp.ok(has_function_privilege('service_role', 'public.excluir_contas_vencidas()', 'execute') and not has_function_privilege('authenticated', 'public.excluir_contas_vencidas()', 'execute') and not has_function_privilege('anon', 'public.excluir_contas_vencidas()', 'execute'), 'só o servidor (Edge Function) roda a limpeza das contas vencidas');
\o
select 'TODOS OS TESTES DE CONFIGURAÇÕES (v0.6) PASSARAM';
