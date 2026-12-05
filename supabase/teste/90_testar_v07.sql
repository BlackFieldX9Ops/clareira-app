-- Testes da migração 10 (v0.7): segurança e privacidade.
\set QUIET on
\pset tuples_only on
\o /dev/null
create or replace function pg_temp.como(u uuid, aal text default 'aal1', sess uuid default null) returns void language plpgsql as $$
begin perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated', 'aal', aal, 'session_id', sess)::text, false); end $$;
create or replace function pg_temp.ok(cond boolean, nome text) returns void language plpgsql as $$
begin if coalesce(cond, false) then raise notice '✓ %', nome; else raise exception '✗ FALHOU: %', nome; end if; end $$;
-- roda um comando e confere que o banco recusou
create or replace function pg_temp.recusa(cmd text, nome text) returns void language plpgsql as $$
begin
  begin execute cmd; exception when others then raise notice '✓ %', nome; return; end;
  raise exception '✗ FALHOU (deveria recusar): %', nome;
end $$;
-- recusa por causa das duas etapas (e não por outro erro qualquer)
create or replace function pg_temp.recusa2(cmd text, nome text) returns void language plpgsql as $$
begin
  begin execute cmd; exception when others then
    if sqlerrm ~ '(duas etapas|row-level security)' then raise notice '✓ %', nome; return; end if;
    raise exception '✗ FALHOU (erro diferente: %): %', sqlerrm, nome; end;
  raise exception '✗ FALHOU (deveria recusar): %', nome;
end $$;
reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('a1000000-0000-4000-8000-0000000000a1', 'ana10@teste.br', '{"nome":"Ana Dez","usuario":"ana10"}'),
  ('b1000000-0000-4000-8000-0000000000b1', 'beto10@teste.br', '{"nome":"Beto Dez","usuario":"beto10"}'),
  ('c1000000-0000-4000-8000-0000000000c1', 'cris10@teste.br', '{"nome":"Cris Dez","usuario":"cris10"}'),
  ('d1000000-0000-4000-8000-0000000000d1', 'dani10@teste.br', '{"nome":"Dani Dez","usuario":"dani10"}')
  on conflict do nothing;
\set A '''a1000000-0000-4000-8000-0000000000a1'''
\set B '''b1000000-0000-4000-8000-0000000000b1'''
\set C '''c1000000-0000-4000-8000-0000000000c1'''
\set D '''d1000000-0000-4000-8000-0000000000d1'''
update public.perfis set privado = true where id = :C;
insert into public.posts (autor, legenda) values (:C, 'post privado da Cris v7'), (:A, 'post da Ana v7'), (:D, 'post da Dani v7');
insert into public.seguidores (seguidor, seguido) values (:C, :D), (:B, :A), (:D, :A);
select pg_temp.ok(public.versao_banco() = 10, 'versão do banco é 10');

-- ============ 1. CONTA PRIVADA ============
set role authenticated;
select pg_temp.como(:B);
select pg_temp.ok(not exists (select 1 from public.posts where legenda = 'post privado da Cris v7'), 'conta privada: quem não segue não vê os posts');
select pg_temp.ok(not exists (select 1 from public.seguidores where seguidor = :C), 'conta privada: quem não segue não vê a lista de quem ela segue');
select pg_temp.ok((select seguindo from public.contagem_seguidores(:C)) = 1, 'conta privada: os números continuam aparecendo');
select pg_temp.recusa(format('insert into public.seguidores (seguidor, seguido) values (%L, %L)', :B, :C), 'conta privada: seguir direto é recusado');
insert into public.pedidos_seguir (alvo) values (:C);
select pg_temp.como(:C);
select pg_temp.ok(exists (select 1 from public.pedidos_seguir where solicitante = :B and alvo = :C), 'a Cris vê o pedido para seguir');
select public.responder_pedido(:B, true);
select pg_temp.como(:B);
select pg_temp.ok(exists (select 1 from public.posts where legenda = 'post privado da Cris v7'), 'pedido aceito: agora vê os posts');
select pg_temp.ok(exists (select 1 from public.seguidores where seguidor = :C and seguido = :D), 'pedido aceito: agora vê as listas');
select pg_temp.ok(exists (select 1 from public.seguidores where seguidor = :B and seguido = :A), 'a lista de quem eu sigo continua minha');

-- ============ 3. SOLICITAÇÕES DE MENSAGEM ============
select pg_temp.como(:D);
create temp table ids (k text primary key, v uuid);
grant all on ids to authenticated;
insert into ids values ('conv_da', public.abrir_conversa_direta(:A));
insert into public.mensagens (conversa_id, texto) values ((select v from ids where k = 'conv_da'), 'oi Ana, sou a Dani');
select pg_temp.como(:A);
select pg_temp.ok((select pedido from public.conversas_v07() where id = (select v from ids where k = 'conv_da')), 'mensagem de quem a Ana não segue chega em Solicitações');
select pg_temp.ok((select nao_lidas from public.minhas_conversas() where id = (select v from ids where k = 'conv_da')) = 1, 'o app antigo continua vendo a conversa (mesmo formato)');
select pg_temp.ok(not public.pode_enviar((select v from ids where k = 'conv_da')), 'antes de aceitar, a Ana não responde');
select pg_temp.recusa(format('insert into public.mensagens (conversa_id, texto) values (%L, %L)', (select v from ids where k = 'conv_da'), 'resposta'), 'mensagem antes de aceitar é recusada');
select pg_temp.ok(public.visto_conversa((select v from ids where k = 'conv_da')) is null, 'solicitação não mostra Visto');
select public.aceitar_solicitacao((select v from ids where k = 'conv_da'));
select pg_temp.ok(not (select pedido from public.conversas_v07() where id = (select v from ids where k = 'conv_da')), 'aceitou: vira conversa normal');
insert into public.mensagens (conversa_id, texto) values ((select v from ids where k = 'conv_da'), 'oi Dani!');
select pg_temp.ok(true, 'depois de aceitar, a Ana responde');
select pg_temp.como(:C);
insert into ids values ('conv_ca', public.abrir_conversa_direta(:A));
insert into public.mensagens (conversa_id, texto) values ((select v from ids where k = 'conv_ca'), 'oi da Cris');
select pg_temp.como(:A);
select pg_temp.recusa(format('select public.apagar_solicitacao(%L)', (select v from ids where k = 'conv_da')), 'não dá para "apagar solicitação" de conversa já aceita');
select public.apagar_solicitacao((select v from ids where k = 'conv_ca'));
reset role;
select pg_temp.ok(not exists (select 1 from public.conversas where id = (select v from ids where k = 'conv_ca')), 'apagar a solicitação apaga a conversa');
set role authenticated;
select pg_temp.como(:B);
insert into ids values ('conv_ba', public.abrir_conversa_direta(:A));
reset role;
select pg_temp.ok(not (select pedido from public.conversa_membros where conversa_id = (select v from ids where k = 'conv_ba') and usuario_id = :B), 'quem abre a conversa nunca fica como solicitação');
set role authenticated;

-- ============ 2. "VISTO" E ONLINE ============
select pg_temp.como(:D);
select public.marcar_lida((select v from ids where k = 'conv_da'));
select pg_temp.ok(not exists (select 1 from public.leituras where usuario_id <> :D), 'cada um só vê a própria leitura');
select pg_temp.como(:A);
select pg_temp.ok(public.visto_conversa((select v from ids where k = 'conv_da')) is not null, 'a Ana vê "Visto" da Dani');
select pg_temp.ok((select lida_em from public.conversa_membros where conversa_id = (select v from ids where k = 'conv_da') and usuario_id = :D) < '2001-01-01', 'a coluna antiga não mostra mais a hora da leitura');
update public.conversa_membros set lida_em = now() where conversa_id = (select v from ids where k = 'conv_da') and usuario_id = :A;
select pg_temp.ok((select lida_em from public.leituras where conversa_id = (select v from ids where k = 'conv_da') and usuario_id = :A) > now() - interval '1 minute', 'o app antigo, ao marcar como lida, grava na tabela nova');
insert into public.perfis_privados (id, config) values (:A, '{"visto": false}') on conflict (id) do update set config = perfis_privados.config || '{"visto": false}';
select pg_temp.ok(public.visto_conversa((select v from ids where k = 'conv_da')) is null, 'Visto desligado: a Ana também deixa de ver o da Dani');
select pg_temp.como(:D);
select pg_temp.ok(public.visto_conversa((select v from ids where k = 'conv_da')) is null, 'Visto desligado: a Dani não vê o da Ana');
select public.marcar_presenca();
select pg_temp.como(:A);
select public.marcar_presenca();
select pg_temp.ok(public.status_online(:D) is not null, 'quem conversa vê se a outra pessoa está online');
select pg_temp.como(:C);
select pg_temp.ok(public.status_online(:A) is null, 'quem não conversa nem se segue não vê o online');
select pg_temp.como(:D);
insert into public.perfis_privados (id, config) values (:D, '{"mostrar_online": false}') on conflict (id) do update set config = perfis_privados.config || '{"mostrar_online": false}';
select public.marcar_presenca();
select pg_temp.como(:A);
select pg_temp.ok(public.status_online(:D) is null, 'online desligado: ninguém vê');
select pg_temp.como(:D);
select pg_temp.ok(public.status_online(:A) is null, 'online desligado: a pessoa também não vê o dos outros');
select pg_temp.recusa('select * from public.presenca', 'ninguém lê a tabela de presença direto');

-- ============ 4. PALAVRAS OCULTAS ============
select pg_temp.como(:A);
update public.perfis_privados set config = config || '{"palavras_ocultas": ["Feio", "vai embora"], "ocultar_ofensivas": true}' where id = :A;
select pg_temp.como(:B);
insert into public.comentarios (post_id, texto) select id, 'que FÉIO isso' from public.posts where legenda = 'post da Ana v7';
insert into public.comentarios (post_id, texto) select id, 'que feiosa a cor (brincadeira)' from public.posts where legenda = 'post da Ana v7';
insert into public.comentarios (post_id, texto) select id, 'Vai   embora!' from public.posts where legenda = 'post da Ana v7';
insert into public.comentarios (post_id, texto) select id, 'seu IDIOTA' from public.posts where legenda = 'post da Ana v7';
insert into public.comentarios (post_id, texto) select id, 'lindo demais' from public.posts where legenda = 'post da Ana v7';
select pg_temp.ok((select count(*) from public.comentarios c join public.posts p on p.id = c.post_id where p.legenda = 'post da Ana v7') = 5, 'quem escreveu continua vendo os próprios comentários');
select pg_temp.como(:D);
create temp view coms as select c.texto, c.palavra_oculta from public.comentarios c join public.posts p on p.id = c.post_id where p.legenda = 'post da Ana v7';
grant select on coms to authenticated;
select pg_temp.ok(not exists (select 1 from coms where texto = 'que FÉIO isso'), 'palavra oculta: sem ligar para acento e maiúscula');
select pg_temp.ok(not exists (select 1 from coms where texto = 'Vai   embora!'), 'palavra oculta: expressão com espaços e pontuação');
select pg_temp.ok(not exists (select 1 from coms where texto = 'seu IDIOTA'), 'lista padrão de ofensas (opcional) ligada');
select pg_temp.ok(exists (select 1 from coms where texto = 'que feiosa a cor (brincadeira)'), 'palavra inteira: "feiosa" não é "feio"');
select pg_temp.ok(exists (select 1 from coms where texto = 'lindo demais'), 'comentário normal aparece para todos');
select pg_temp.como(:A);
select pg_temp.ok((select count(*) from coms where palavra_oculta) = 3, 'a dona do post recebe os ocultos marcados (o app esconde, com "Ver ocultos")');

-- ============ 5. QUEM PODE ME MENCIONAR ============
update public.perfis_privados set config = config || '{"quem_menciona": "ninguem"}' where id = :A;
select pg_temp.como(:B);
select pg_temp.ok(not public.pode_mencionar(:A), 'Ninguém: o app avisa que não dá para mencionar');
insert into public.posts (legenda) values ('oi @ana10 (ninguém) v7');
select pg_temp.como(:A);
select pg_temp.ok(not exists (select 1 from public.notificacoes where tipo = 'mencao' and ator = :B), 'Ninguém: menção não vira aviso');
update public.perfis_privados set config = config || '{"quem_menciona": "seguidos"}' where id = :A;
insert into public.seguidores (seguidor, seguido) values (:A, :D);
select pg_temp.como(:D);
select pg_temp.ok(public.pode_mencionar(:A), 'Só quem eu sigo: quem a Ana segue pode');
insert into public.posts (legenda) values ('olha @ana10 v7');
select pg_temp.como(:B);
select pg_temp.ok(not public.pode_mencionar(:A), 'Só quem eu sigo: quem a Ana não segue não pode');
insert into public.comentarios (post_id, texto) select id, 'ei @ana10' from public.posts where legenda = 'post da Dani v7';
select pg_temp.como(:A);
select pg_temp.ok(exists (select 1 from public.notificacoes where tipo = 'mencao' and ator = :D), 'Só quem eu sigo: a menção da Dani chega');
select pg_temp.ok(not exists (select 1 from public.notificacoes where tipo = 'mencao' and ator = :B), 'Só quem eu sigo: a do Beto não chega');

-- ============ 6 e 7. MOMENTOS: responder e esconder ============
insert into public.claroes (midia_tipo, midia_path) values ('foto', 'a1000000-0000-4000-8000-0000000000a1/m.jpg');
insert into ids values ('mom_a', (select id from public.claroes where autor = :A limit 1));
update public.perfis_privados set config = config || '{"quem_responde_momentos": "seguidos"}' where id = :A;
select pg_temp.como(:B);
select pg_temp.ok(public.pode_ver_clarao((select v from ids where k = 'mom_a')), 'o Beto (que segue a Ana) vê o Momento');
select pg_temp.ok(not public.pode_responder_momento((select v from ids where k = 'mom_a')), 'Só quem eu sigo: o Beto não responde');
select pg_temp.recusa(format('insert into public.clarao_reacoes (clarao_id, usuario_id, emoji) values (%L, %L, %L)', (select v from ids where k = 'mom_a'), :B, '❤️'), 'Só quem eu sigo: reação também é recusada');
select pg_temp.recusa(format('select public.responder_momento(%L, %L)', (select v from ids where k = 'mom_a'), 'lindo'), 'Só quem eu sigo: resposta recusada');
select pg_temp.como(:A);
insert into public.seguidores (seguidor, seguido) values (:A, :B);
select pg_temp.como(:B);
select pg_temp.ok(public.responder_momento((select v from ids where k = 'mom_a'), 'que lindo!') = (select v from ids where k = 'conv_ba'), 'resposta vai para a conversa com a Ana');
select pg_temp.ok(exists (select 1 from public.mensagens where texto = 'que lindo!' and clarao_id = (select v from ids where k = 'mom_a')), 'a mensagem leva o Momento junto');
insert into public.clarao_reacoes (clarao_id, usuario_id, emoji) values ((select v from ids where k = 'mom_a'), :B, '❤️');
select pg_temp.ok(true, 'agora a reação passa');
select pg_temp.como(:A);
update public.perfis_privados set config = config || '{"quem_responde_momentos": "desligado"}' where id = :A;
select pg_temp.como(:B);
select pg_temp.ok(not public.pode_responder_momento((select v from ids where k = 'mom_a')), 'Desligado: ninguém responde');
select pg_temp.como(:A);
select pg_temp.ok(not public.pode_responder_momento((select v from ids where k = 'mom_a')), 'a dona não responde o próprio Momento');
insert into public.momentos_ocultos (oculto_de) values (:B);
select pg_temp.como(:B);
select pg_temp.ok(not exists (select 1 from public.claroes where id = (select v from ids where k = 'mom_a')), 'Momento escondido do Beto: ele não vê');
select pg_temp.ok(not exists (select 1 from public.momentos_ocultos), 'o Beto não vê de quem a Ana esconde');
select pg_temp.recusa(format('insert into public.momentos_ocultos (dono, oculto_de) values (%L, %L)', :A, :D), 'ninguém esconde Momentos em nome de outra pessoa');
select pg_temp.como(:D);
select pg_temp.ok(exists (select 1 from public.claroes where id = (select v from ids where k = 'mom_a')), 'a Dani continua vendo');
select pg_temp.como(:A);
delete from public.momentos_ocultos where oculto_de = :B;
select pg_temp.como(:B);
select pg_temp.ok(exists (select 1 from public.claroes where id = (select v from ids where k = 'mom_a')), 'mostrar de novo: o Beto volta a ver');

-- ============ 8. BAIXAR SEUS DADOS ============
select pg_temp.como(:A);
select pg_temp.ok((public.exportar_meus_dados()->'perfil'->>'usuario') = 'ana10', 'baixar dados: traz o perfil');
select pg_temp.ok(jsonb_array_length(public.exportar_meus_dados()->'posts') >= 1 and (public.exportar_meus_dados()->'dados_privados'->'config'->>'visto') = 'false', 'baixar dados: traz posts e configurações');
select pg_temp.ok(public.exportar_meus_dados()::text not like '%beto10@teste%', 'baixar dados: só os seus dados');
reset role;
select pg_temp.ok(not has_function_privilege('anon', 'public.exportar_meus_dados()', 'execute'), 'baixar dados: fechado para quem não entrou');
set role authenticated;

-- ============ 10. ONDE VOCÊ ESTÁ CONECTADO ============
reset role;
insert into auth.sessions (id, user_id) values ('51000000-0000-4000-8000-000000000001', :A), ('51000000-0000-4000-8000-000000000002', :A), ('51000000-0000-4000-8000-000000000003', :A);
set role authenticated;
select pg_temp.como(:A, 'aal1', '51000000-0000-4000-8000-000000000002');
select public.registrar_sessao('Celular', 'Chrome', 'São Paulo');
select pg_temp.como(:A, 'aal1', '51000000-0000-4000-8000-000000000003');
select public.registrar_sessao('Computador', 'Firefox', 'Recife');
select pg_temp.como(:A, 'aal1', '51000000-0000-4000-8000-000000000001');
select public.registrar_sessao('Celular', 'App Clareira', 'São Paulo');
select pg_temp.ok((select count(*) from public.minhas_sessoes()) = 3 and (select atual from public.minhas_sessoes() limit 1), 'lista os aparelhos, este primeiro');
select pg_temp.recusa(format('select public.encerrar_sessao(%L)', '51000000-0000-4000-8000-000000000001'), 'este aparelho sai pelo botão Sair');
select public.encerrar_sessao('51000000-0000-4000-8000-000000000002');
select pg_temp.ok((select count(*) from public.minhas_sessoes()) = 2, 'sair de um aparelho');
select pg_temp.ok(public.encerrar_outras_sessoes() = 1, 'sair de todos os outros');
reset role;
select pg_temp.ok((select count(*) from auth.sessions where user_id = :A) = 1, 'as sessões encerradas deixam de valer no login');
set role authenticated;
select pg_temp.como(:B);
select pg_temp.ok(not exists (select 1 from public.sessoes), 'ninguém vê os aparelhos dos outros');
select public.registrar_sessao('x', 'y', 'z');
select pg_temp.ok(not exists (select 1 from public.sessoes), 'sem sessão no login, não registra nada');

-- ============ 9. VERIFICAÇÃO EM DUAS ETAPAS ============
reset role;
insert into auth.mfa_factors (user_id, status) values (:A, 'unverified');
set role authenticated;
select pg_temp.como(:A);
select pg_temp.ok(exists (select 1 from public.perfis where id = :A), 'autenticador ainda não confirmado: nada muda');
reset role;
update auth.mfa_factors set status = 'verified' where user_id = :A;
set role authenticated;
select pg_temp.como(:A, 'aal1');
select pg_temp.ok(not exists (select 1 from public.perfis), 'duas etapas: só com a senha (aal1) não lê nada');
select pg_temp.ok(not exists (select 1 from public.mensagens), 'duas etapas: mensagens fechadas sem o código');
select pg_temp.ok(public.exportar_meus_dados() is null, 'duas etapas: não baixa os dados sem o código');
select pg_temp.recusa2('select public.encerrar_outras_sessoes()', 'duas etapas: não derruba os outros aparelhos sem o código');
select pg_temp.recusa2('select public.agendar_exclusao()', 'duas etapas: não exclui a conta sem o código');
select pg_temp.recusa2(format('select public.abrir_conversa_direta(%L)', :D), 'duas etapas: não abre conversa sem o código');
select pg_temp.recusa2('insert into public.posts (legenda) values (''sem código'')', 'duas etapas: não posta sem o código');
select pg_temp.recusa('select public.gerar_codigos_recuperacao()', 'códigos de recuperação só depois do código do app');
select pg_temp.como(:A, 'aal2');
select pg_temp.ok(exists (select 1 from public.perfis where id = :A), 'com o código (aal2) tudo volta');
insert into ids select 'cod' || i, null from generate_series(1, 1) i;
create temp table cods as select unnest(public.gerar_codigos_recuperacao()) c;
grant select on cods to authenticated;
select pg_temp.ok((select count(*) from cods) = 8 and public.codigos_restantes() = 8, '8 códigos de recuperação');
reset role;
select pg_temp.ok(not exists (select 1 from public.codigos_recuperacao where hash in (select c from cods)), 'os códigos ficam guardados só como hash');
set role authenticated;
select pg_temp.como(:B, 'aal1');
select pg_temp.ok(exists (select 1 from public.perfis where id = :B), 'quem não ligou as duas etapas não é afetado');
select pg_temp.ok(not public.usar_codigo_recuperacao((select c from cods limit 1)), 'o código da Ana não vale para o Beto');
select pg_temp.como(:A, 'aal1');
select pg_temp.ok(not public.usar_codigo_recuperacao('AAAAA-BBBBB'), 'código errado não vale');
select pg_temp.ok(public.usar_codigo_recuperacao(lower((select c from cods limit 1))), 'perdeu o celular: um código de recuperação desliga as duas etapas');
select pg_temp.ok(exists (select 1 from public.perfis where id = :A), 'depois do código de recuperação, entra só com a senha');
select pg_temp.ok(not public.usar_codigo_recuperacao((select c from cods limit 1)), 'cada código vale uma vez');

-- ============ DESATIVAR TEMPORARIAMENTE ============
select pg_temp.como(:D);
select public.desativar_conta();
select pg_temp.como(:B);
select pg_temp.ok(not exists (select 1 from public.perfis where id = :D), 'conta desativada some para os outros');
select pg_temp.ok(not exists (select 1 from public.posts where legenda = 'post da Dani v7'), 'os posts da conta desativada somem');
select pg_temp.recusa(format('select public.abrir_conversa_direta(%L)', :D), 'não dá para abrir conversa nova com conta desativada');
select pg_temp.como(:D);
select pg_temp.ok((select desativada_em from public.perfis where id = :D) is not null, 'a própria pessoa continua vendo o perfil');
select public.reativar_conta();
select pg_temp.como(:B);
select pg_temp.ok(exists (select 1 from public.posts where legenda = 'post da Dani v7'), 'entrou de novo: tudo volta');
reset role;
select pg_temp.recusa('set role authenticated; update public.perfis set desativada_em = null', 'a coluna de desativação não é editável direto');
reset role;
\o
select 'TODOS OS TESTES DE SEGURANÇA E PRIVACIDADE (v0.7) PASSARAM';
