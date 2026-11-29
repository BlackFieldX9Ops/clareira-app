-- Testes de segurança da migração 3: bloqueio, silenciar, denúncias, moderação, admin de grupo e Clarões
\set QUIET on
\pset tuples_only on
\o /dev/null
create or replace function pg_temp.como(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, false); end $$;
create or replace function pg_temp.ok(cond boolean, nome text) returns void language plpgsql as $$
begin if cond then raise notice '✓ %', nome; else raise exception '✗ FALHOU: %', nome; end if; end $$;
-- roda um comando que PRECISA ser barrado
create or replace function pg_temp.barra(cmd text, nome text) returns void language plpgsql as $$
begin
  begin execute cmd; exception when others then raise notice '✓ %', nome; return; end;
  raise exception '✗ FALHOU (deixou passar): %', nome;
end $$;

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('44444444-4444-4444-4444-444444444444', 'dani@teste.br', '{"nome":"Dani Moderadora","usuario":"dani"}'),
  ('55555555-5555-5555-5555-555555555555', 'edu@teste.br', '{"nome":"Edu Teste","usuario":"edu"}'),
  ('66666666-6666-6666-6666-666666666666', 'fabi@teste.br', '{"nome":"Fabi Teste","usuario":"fabi"}');
\set D '''44444444-4444-4444-4444-444444444444'''
\set E '''55555555-5555-5555-5555-555555555555'''
\set F '''66666666-6666-6666-6666-666666666666'''
set role authenticated;

-- ===== base: Edu e Fabi se seguem, Fabi posta =====
select pg_temp.como(:F);
insert into public.seguidores (seguidor, seguido) values (:F, :E);
insert into public.posts (legenda) values ('Post da Fabi');
insert into public.grupos (nome, privado) values ('Grupo da Fabi', false), ('Fechado da Fabi', true);
insert into public.posts (legenda, grupo_id) select 'Segredo da Fabi', id from public.grupos where nome = 'Fechado da Fabi';
select pg_temp.como(:E);
insert into public.seguidores (seguidor, seguido) values (:E, :F);
insert into public.posts (legenda) values ('Post do Edu');
insert into public.grupos (nome) values ('Grupo do Edu');
select pg_temp.ok((select count(*) from public.posts where legenda = 'Post da Fabi') = 1, 'Edu vê o post da Fabi');
select public.abrir_conversa_direta(:F);
insert into public.mensagens (conversa_id, texto) values (public.abrir_conversa_direta(:F), 'Oi Fabi');

-- ===== silenciar =====
insert into public.silenciados (silenciado) values (:F);
select pg_temp.ok(not exists (select 1 from public.feed() where autor = :F), 'silenciar tira a Fabi do Início do Edu');
select pg_temp.ok((select count(*) from public.posts where legenda = 'Post da Fabi') = 1, 'silenciada continua visível no perfil');
select pg_temp.como(:F);
select pg_temp.ok((select count(*) from public.silenciados) = 0, 'Fabi não sabe que foi silenciada');
select pg_temp.como(:E);
delete from public.silenciados where silenciado = :F;
select pg_temp.ok(exists (select 1 from public.feed() where autor = :F), 'tirar o silêncio devolve ao Início');

-- ===== bloqueio =====
select pg_temp.como(:F);
insert into public.bloqueios (bloqueado) values (:E);
select pg_temp.ok((select count(*) from public.seguidores where (seguidor = :E and seguido = :F) or (seguidor = :F and seguido = :E)) = 0, 'bloquear desfaz o seguir nos dois sentidos');
select pg_temp.ok((select count(*) from public.posts where autor = :E) = 0, 'Fabi não vê posts do Edu');
select pg_temp.ok((select count(*) from public.perfis where id = :E) = 1, 'Fabi ainda vê o perfil do Edu (para desbloquear)');
select pg_temp.como(:E);
select pg_temp.ok((select count(*) from public.perfis where id = :F) = 0, 'Edu não vê o perfil da Fabi');
select pg_temp.ok((select count(*) from public.posts where autor = :F) = 0, 'Edu não vê posts da Fabi');
select pg_temp.ok(not exists (select 1 from public.feed() where autor = :F), 'Fabi some do Início do Edu');
select pg_temp.ok((select count(*) from public.bloqueios) = 0, 'Edu não vê a lista de bloqueios da Fabi');
select pg_temp.barra(format('insert into public.seguidores (seguidor, seguido) values (%L, %L)', :E, :F), 'Edu não consegue seguir a Fabi');
select pg_temp.barra(format('select public.abrir_conversa_direta(%L)', :F), 'Edu não abre conversa com a Fabi');
select pg_temp.barra(format('insert into public.mensagens (conversa_id, texto) select id, %L from public.conversas where chave_direta like %L', 'insiste', '%' || :F || '%'), 'Edu não manda mensagem na conversa antiga');
select pg_temp.ok(not exists (select 1 from public.minhas_conversas() where tipo = 'direta'), 'conversa com a Fabi some da lista do Edu');
select pg_temp.barra(format('insert into public.denuncias (alvo_tipo, alvo_id, motivo) values (%L, %L, %L)', 'perfil', :F, 'spam'), 'Edu não denuncia perfil que não vê');
delete from public.bloqueios where bloqueador = :F;
select pg_temp.como(:F);
select pg_temp.ok((select count(*) from public.bloqueios) = 1, 'Edu não desfaz o bloqueio da Fabi');
select pg_temp.barra(format('insert into public.mensagens (conversa_id, texto) select id, %L from public.conversas where tipo = %L', 'oi', 'direta'), 'Fabi também não manda mensagem para quem bloqueou');
insert into public.grupo_membros (grupo_id, usuario_id) select id, :F from public.grupos where nome = 'Grupo do Edu';
delete from public.bloqueios where bloqueado = :E;
select pg_temp.como(:E);
select pg_temp.ok((select count(*) from public.notificacoes where ator = :F and tipo = 'grupo') = 0, 'bloqueio não gera notificação');
select pg_temp.ok((select count(*) from public.posts where autor = :F and grupo_id is null) = 1, 'desbloquear devolve o perfil e os posts');
insert into public.seguidores (seguidor, seguido) values (:E, :F);

-- ===== denúncias =====
insert into public.denuncias (alvo_tipo, alvo_id, motivo, detalhe) select 'post', id, 'spam', 'propaganda' from public.posts where legenda = 'Post da Fabi';
select pg_temp.ok((select trecho from public.denuncias where alvo_tipo = 'post') = 'Post da Fabi', 'denúncia guarda cópia do texto');
select pg_temp.ok((select alvo_autor from public.denuncias where alvo_tipo = 'post') = :F, 'denúncia registra o autor do conteúdo');
select pg_temp.barra(format('insert into public.denuncias (alvo_tipo, alvo_id, motivo) select %L, id, %L from public.posts where legenda = %L', 'post', 'odio', 'Post da Fabi'), 'não denuncia o mesmo post duas vezes');
select pg_temp.barra(format('insert into public.denuncias (alvo_tipo, alvo_id, motivo) select %L, id, %L from public.posts where legenda = %L', 'post', 'spam', 'Post do Edu'), 'não denuncia o próprio post');
do $$ declare s uuid; begin
  set local role postgres; select id into s from public.posts where legenda = 'Segredo da Fabi'; set local role authenticated;
  perform pg_temp.barra(format('insert into public.denuncias (alvo_tipo, alvo_id, motivo) values (%L, %L, %L)', 'post', s, 'spam'), 'não denuncia conteúdo que não consegue ver');
end $$;
select pg_temp.barra(format('insert into public.denuncias (alvo_tipo, alvo_id, motivo) values (%L, %L, %L)', 'perfil', :F, 'xingamento'), 'motivo precisa ser da lista');
select pg_temp.barra('update public.denuncias set status = ''resolvida''', 'quem denunciou não consegue mudar a denúncia');
select pg_temp.ok((select status from public.denuncias where alvo_tipo = 'post') = 'aberta', 'quem denunciou não muda o status');
select pg_temp.barra(format('select public.moderar((select id from public.denuncias limit 1), %L)', 'ocultar'), 'quem não é moderador não modera');
select pg_temp.barra(format('update public.perfis set moderador = true where id = %L', :E), 'ninguém se faz moderador sozinho (coluna protegida)');
select pg_temp.ok(not (select moderador from public.perfis where id = :E), 'ninguém se faz moderador sozinho');
select pg_temp.como(:F);
select pg_temp.ok((select count(*) from public.denuncias) = 0, 'denunciado não vê a denúncia');
select pg_temp.como(:D);
select pg_temp.ok((select count(*) from public.denuncias) = 0, 'pessoa comum não vê denúncias dos outros');

-- ===== moderação =====
reset role; update public.perfis set moderador = true where id = :D; set role authenticated;
select pg_temp.como(:D);
select pg_temp.ok((select count(*) from public.denuncias where status = 'aberta') = 1, 'moderadora vê a fila de denúncias');
select pg_temp.ok((select count(*) from public.posts where legenda = 'Segredo da Fabi') = 1, 'moderadora vê até post de grupo fechado');
select public.moderar((select id from public.denuncias where alvo_tipo = 'post'), 'ocultar');
select pg_temp.ok((select status from public.denuncias where alvo_tipo = 'post') = 'resolvida', 'denúncia fica resolvida');
select pg_temp.como(:E);
select pg_temp.ok((select count(*) from public.posts where legenda = 'Post da Fabi') = 0, 'post ocultado some para os outros');
select pg_temp.como(:F);
select pg_temp.ok((select oculto from public.posts where legenda = 'Post da Fabi'), 'autora ainda vê o post marcado como oculto');
select pg_temp.barra(format('update public.posts set oculto = false where legenda = %L returning 1', 'Post da Fabi') || '; select 1/(select count(*) from public.posts where legenda = ''Post da Fabi'' and not oculto)', 'autora não tira o oculto sozinha');

-- ===== admin de grupo =====
select pg_temp.como(:E); insert into public.grupo_membros (grupo_id, usuario_id) select id, :E from public.grupos where nome = 'Grupo da Fabi';
select pg_temp.como(:D); insert into public.grupo_membros (grupo_id, usuario_id) select id, :D from public.grupos where nome = 'Grupo da Fabi';
insert into public.posts (legenda, grupo_id) select 'Post da Dani no grupo', id from public.grupos where nome = 'Grupo da Fabi';
update public.grupo_membros set papel = 'admin' where usuario_id = :D;
select pg_temp.ok((select papel from public.grupo_membros gm join public.grupos g on g.id = gm.grupo_id where g.nome = 'Grupo da Fabi' and usuario_id = :D) = 'membro', 'membro não se promove a admin');
select pg_temp.como(:F);
update public.grupo_membros set papel = 'admin' where usuario_id = :E and grupo_id = (select id from public.grupos where nome = 'Grupo da Fabi');
select pg_temp.ok((select papel from public.grupo_membros where usuario_id = :E and grupo_id = (select id from public.grupos where nome = 'Grupo da Fabi')) = 'admin', 'admin promove membro a admin');
select pg_temp.como(:E);
delete from public.grupo_membros where usuario_id = :F;
update public.grupo_membros set papel = 'membro' where usuario_id = :F;
select pg_temp.ok((select papel from public.grupo_membros where usuario_id = :F and grupo_id = (select id from public.grupos where nome = 'Grupo da Fabi')) = 'admin', 'ninguém remove nem rebaixa a dona do grupo');
insert into public.comentarios (post_id, texto) select id, 'comentário do Edu' from public.posts where legenda = 'Post da Dani no grupo';
select pg_temp.como(:F);
delete from public.comentarios where texto = 'comentário do Edu';
select pg_temp.ok((select count(*) from public.comentarios where texto = 'comentário do Edu') = 0, 'admin apaga comentário em post do grupo');
delete from public.posts where legenda = 'Post da Dani no grupo';
select pg_temp.ok((select count(*) from public.posts where legenda = 'Post da Dani no grupo') = 0, 'admin apaga post de outra pessoa no grupo');
delete from public.grupo_membros where usuario_id = :D;
select pg_temp.ok(not exists (select 1 from public.grupo_membros where usuario_id = :D), 'admin remove membro do grupo');
select pg_temp.como(:D);
select pg_temp.ok((select count(*) from public.conversa_membros cm join public.conversas c on c.id = cm.conversa_id where c.grupo_id = (select id from public.grupos where nome = 'Grupo da Fabi') and cm.usuario_id = :D) = 0, 'removido sai do chat do grupo');

-- ===== Clarões =====
select pg_temp.como(:F);
with n as (insert into public.claroes (midia_tipo, midia_path, legenda) values ('foto', :F || '/clarao.webp', 'Bom dia!') returning id)
  select pg_temp.ok((select count(*) from n) = 1, 'autor publica Clarão e recebe o id de volta (como o app faz)');
select pg_temp.barra(format('insert into public.claroes (midia_tipo, midia_path, expira_em) values (%L, %L, now() + interval %L)', 'foto', 'x/y.webp', '30 days'), 'não dá para esticar o prazo de 24 h');
select pg_temp.barra(format('insert into public.claroes (autor, midia_tipo, midia_path) values (%L, %L, %L)', :E, 'foto', 'x/y.webp'), 'não posta Clarão em nome de outra pessoa');
select pg_temp.como(:E);
select pg_temp.ok((select count(*) from public.claroes) = 1, 'quem segue vê o Clarão');
insert into public.clarao_vistas (clarao_id) select id from public.claroes;
select pg_temp.como(:D);
select pg_temp.ok((select count(*) from public.claroes where autor = :F) = 0 or public.eh_moderador(), 'quem não segue não vê o Clarão (moderação vê)');
reset role; update public.perfis set moderador = false where id = :D; set role authenticated; select pg_temp.como(:D);
select pg_temp.ok((select count(*) from public.claroes where autor = :F) = 0, 'quem não segue não vê o Clarão');
do $$ declare k uuid; begin
  set local role postgres; select id into k from public.claroes limit 1; set local role authenticated;
  perform pg_temp.barra(format('insert into public.clarao_vistas (clarao_id) values (%L)', k), 'quem não vê não marca visualização');
end $$;
select pg_temp.ok((select count(*) from public.clarao_vistas) = 0, 'não vê quem visualizou Clarão dos outros');
select pg_temp.como(:F);
select pg_temp.ok((select count(*) from public.clarao_vistas v join public.perfis p on p.id = v.usuario_id where p.id = :E) = 1, 'dona vê a lista de quem visualizou');
reset role; update public.claroes set expira_em = now() - interval '1 minute'; set role authenticated;
select pg_temp.como(:E);
select pg_temp.ok((select count(*) from public.claroes) = 0, 'Clarão some depois de 24 h');

-- ===== suspensão =====
reset role; update public.perfis set moderador = true where id = :D; set role authenticated; select pg_temp.como(:D);
insert into public.denuncias (alvo_tipo, alvo_id, motivo) values ('perfil', :E, 'falso');
select public.moderar((select id from public.denuncias where alvo_tipo = 'perfil'), 'ocultar');
select pg_temp.como(:E);
select pg_temp.barra(format('insert into public.posts (legenda) values (%L)', 'tentando postar'), 'conta suspensa não posta');
select pg_temp.como(:F);
select pg_temp.ok((select count(*) from public.perfis where id = :E) = 0, 'conta suspensa some para os outros');

\o
select 'TODOS OS TESTES DE MODERAÇÃO PASSARAM';
