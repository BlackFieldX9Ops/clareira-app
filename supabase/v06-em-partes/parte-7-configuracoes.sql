-- Clareira v0.6 · parte 7: configurações (migração 8)
-- Cópia de supabase/migrations/20261204000008_configuracoes_v06.sql. Pode rodar de novo sem problema.

-- ============ Clareira v0.6 — migração 8: guia de Configurações ============
-- Idempotente (pode rodar de novo sem erro). Só acrescenta: o app publicado (v0.5) continua funcionando.
-- Conexões (amizade dos dois lados), melhores amigos, público dos posts e Clarões, conteúdo sensível, desativar comentários,
-- fixar posts, editar legenda, reações aos Clarões, respostas e curtidas em comentários, menções, perfil profissional e capa,
-- privacidade nova (compartilhar, aparecer na busca, ocultar curtidas), termos aceitos, 18+, login por usuário e exclusão em 30 dias.

-- ============ PERFIL: capa, profissional e privacidade ============
alter table public.perfis add column if not exists capa_url text;
alter table public.perfis add column if not exists cargo text;
alter table public.perfis add column if not exists empresa text;
alter table public.perfis add column if not exists competencias text[] not null default '{}';
alter table public.perfis add column if not exists experiencia jsonb not null default '[]'::jsonb;
alter table public.perfis add column if not exists formacao jsonb not null default '[]'::jsonb;
alter table public.perfis add column if not exists ocultar_curtidas boolean not null default false;
alter table public.perfis add column if not exists permitir_compartilhar boolean not null default true;
alter table public.perfis add column if not exists aparecer_busca boolean not null default true;
alter table public.perfis add column if not exists exclusao_em timestamptz;   -- conta marcada para excluir: vira permanente nesta data

do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'perfis_prof_ck') then
    alter table public.perfis add constraint perfis_prof_ck check (
      char_length(coalesce(cargo, '')) <= 80 and char_length(coalesce(empresa, '')) <= 80
      and (capa_url is null or (char_length(capa_url) <= 500 and capa_url ~* '^https?://'))
      and cardinality(competencias) <= 20 and char_length(array_to_string(competencias, '')) <= 800
      and jsonb_typeof(experiencia) = 'array' and jsonb_array_length(experiencia) <= 20 and pg_column_size(experiencia) <= 20000
      and jsonb_typeof(formacao) = 'array' and jsonb_array_length(formacao) <= 10 and pg_column_size(formacao) <= 10000);
  end if;
end $$;
grant update (capa_url, cargo, empresa, competencias, experiencia, formacao, ocultar_curtidas, permitir_compartilhar, aparecer_busca) on public.perfis to authenticated;

-- ============ DADOS PRIVADOS: termos aceitos e idade mínima de 18 anos ============
alter table public.perfis_privados add column if not exists termos_em timestamptz;
create or replace function public.ao_mudar_privados() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  -- só o servidor grava a data de aceite dos Termos (no cadastro ou pela função aceitar_termos)
  if coalesce(current_setting('clareira.termos', true), '') <> '1' then
    new.termos_em := case when tg_op = 'UPDATE' then old.termos_em else null end;
  end if;
  if new.nascimento is not null and (tg_op = 'INSERT' or new.nascimento is distinct from old.nascimento)
     and new.nascimento > current_date - interval '18 years' then
    raise exception 'Você precisa ter 18 anos ou mais para usar a Clareira.' using errcode = '23514';
  end if;
  return new;
end $$;
drop trigger if exists privados_mudou on public.perfis_privados;
create trigger privados_mudou before insert or update on public.perfis_privados for each row execute function public.ao_mudar_privados();

create or replace function public.aceitar_termos() returns timestamptz
language plpgsql security definer set search_path = public as $$
declare t timestamptz := now();
begin
  if auth.uid() is null then raise exception 'não autenticado'; end if;
  perform set_config('clareira.termos', '1', true);
  insert into perfis_privados (id, termos_em) values (auth.uid(), t) on conflict (id) do update set termos_em = t;
  perform set_config('clareira.termos', '', true);
  return t;
end $$;
revoke all on function public.aceitar_termos() from public, anon;
grant execute on function public.aceitar_termos() to authenticated;

-- cadastro: guarda nascimento (18+) e a hora do aceite dos Termos que vieram junto
create or replace function public.criar_perfil_novo_usuario() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  base text := lower(regexp_replace(coalesce(m->>'usuario', split_part(new.email, '@', 1)), '[^a-zA-Z0-9_.]', '', 'g'));
  final text;
  n int := 0;
  foto text := nullif(coalesce(m->>'avatar_url', m->>'picture'), '');
  cid int;
  nasc date;
begin
  if char_length(base) < 3 then base := base || 'usr'; end if;
  base := left(base, 24);
  final := base;
  while exists (select 1 from public.perfis where usuario = final) loop
    n := n + 1; final := base || n::text;
  end loop;
  if foto is not null and foto !~* '^https://' then foto := null; end if;
  if coalesce(m->>'cidade_id', '') ~ '^[0-9]{7}$' then select id into cid from public.cidades where id = (m->>'cidade_id')::int; end if;
  insert into public.perfis (id, usuario, nome, avatar_url, cidade_id)
  values (new.id, final, left(coalesce(nullif(trim(m->>'nome'), ''), nullif(trim(m->>'full_name'), ''), nullif(trim(m->>'name'), ''), final), 60), foto, cid);
  if coalesce(m->>'nascimento', '') ~ '^\d{4}-\d{2}-\d{2}$' then nasc := (m->>'nascimento')::date; end if;
  if nasc is not null or coalesce(m->>'aceitou_termos', '') = 'true' then
    perform set_config('clareira.termos', '1', true);
    insert into public.perfis_privados (id, nascimento, termos_em)
    values (new.id, nasc, case when m->>'aceitou_termos' = 'true' then now() end) on conflict (id) do nothing;
    perform set_config('clareira.termos', '', true);
  end if;
  return new;
end $$;

-- ============ AJUDANTES ============
create or replace function public.conta_ativa(u uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select not suspenso and exclusao_em is null from perfis where id = u), false);
$$;
create table if not exists public.conexoes (
  de uuid not null references public.perfis(id) on delete cascade,
  para uuid not null references public.perfis(id) on delete cascade,
  aceita boolean not null default false,
  criado_em timestamptz not null default now(),
  aceita_em timestamptz,
  primary key (de, para),
  check (de <> para));
create unique index if not exists conexoes_par on public.conexoes (least(de, para), greatest(de, para));
create index if not exists conexoes_para on public.conexoes (para);
alter table public.conexoes enable row level security;
create or replace function public.conectados(outro uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from conexoes where aceita and ((de = auth.uid() and para = outro) or (de = outro and para = auth.uid())));
$$;
create table if not exists public.melhores_amigos (
  dono uuid not null references public.perfis(id) on delete cascade,
  amigo uuid not null references public.perfis(id) on delete cascade,
  criado_em timestamptz not null default now(),
  primary key (dono, amigo),
  check (dono <> amigo));
alter table public.melhores_amigos enable row level security;
create or replace function public.sou_melhor_amigo(dono uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from melhores_amigos m where m.dono = $1 and m.amigo = auth.uid());
$$;
revoke all on function public.conta_ativa(uuid), public.conectados(uuid), public.sou_melhor_amigo(uuid) from public, anon;
grant execute on function public.conta_ativa(uuid), public.conectados(uuid), public.sou_melhor_amigo(uuid) to authenticated;

-- ============ CONEXÕES (amizade dos dois lados: só vale quando a outra pessoa aceita) ============
grant select, delete on public.conexoes to authenticated;
revoke insert, update on public.conexoes from authenticated, anon;
drop policy if exists con_ver on public.conexoes;
create policy con_ver on public.conexoes for select to authenticated using (de = auth.uid() or para = auth.uid());
drop policy if exists con_desfazer on public.conexoes;
create policy con_desfazer on public.conexoes for delete to authenticated using (de = auth.uid() or para = auth.uid());

-- ============ NOTIFICAÇÕES: tipos novos, preferência por tipo ============
alter table public.notificacoes add column if not exists clarao_id uuid references public.claroes(id) on delete cascade;
alter table public.notificacoes add column if not exists comentario_id uuid;
alter table public.notificacoes drop constraint if exists notificacoes_tipo_check;
alter table public.notificacoes add constraint notificacoes_tipo_check check (tipo in
  ('curtida', 'comentario', 'seguiu', 'grupo', 'pedido', 'aceitou', 'encontro', 'encontro_comentario', 'lembrete', 'marcou', 'repost',
   'conexao_pedido', 'conexao_aceita', 'mencao', 'resposta', 'curtida_comentario', 'reacao_clarao'));

-- grupo de preferência (Configurações › Notificações) de cada tipo
create or replace function public.grupo_notif(t text) returns text language sql immutable as $$
  select case t when 'curtida' then 'curtidas' when 'comentario' then 'comentarios' when 'repost' then 'compartilhamentos'
    when 'seguiu' then 'seguidores' when 'pedido' then 'seguidores' when 'aceitou' then 'seguidores'
    when 'conexao_pedido' then 'conexoes' when 'conexao_aceita' then 'conexoes' when 'grupo' then 'grupos'
    when 'mencao' then 'mencoes' when 'resposta' then 'respostas' when 'curtida_comentario' then 'curtidas_comentarios'
    when 'reacao_clarao' then 'reacoes_claroes' when 'marcou' then 'marcacoes'
    when 'encontro' then 'encontros' when 'encontro_comentario' then 'encontros' when 'lembrete' then 'encontros' else null end $$;

-- cria a notificação respeitando bloqueio e a preferência de quem recebe
create or replace function public.avisar(p_dono uuid, p_ator uuid, p_tipo text, p_post uuid default null, p_grupo uuid default null,
  p_encontro uuid default null, p_clarao uuid default null, p_comentario uuid default null) returns void
language plpgsql security definer set search_path = public as $$
declare g text := public.grupo_notif(p_tipo);
begin
  if p_dono is null or p_ator is null or p_dono = p_ator then return; end if;
  if exists (select 1 from bloqueios where (bloqueador = p_dono and bloqueado = p_ator) or (bloqueador = p_ator and bloqueado = p_dono)) then return; end if;
  if g is not null and public.pref(p_dono, 'notif.' || g, 'true') = 'false' then return; end if;
  insert into notificacoes (usuario_id, ator, tipo, post_id, grupo_id, encontro_id, clarao_id, comentario_id)
  values (p_dono, p_ator, p_tipo, p_post, p_grupo, p_encontro, p_clarao, p_comentario);
end $$;
revoke all on function public.avisar(uuid, uuid, text, uuid, uuid, uuid, uuid, uuid) from public, anon, authenticated;

create or replace function public.pedir_conexao(p_outro uuid) returns text
language plpgsql security definer set search_path = public as $$
declare eu uuid := auth.uid(); r conexoes;
begin
  if eu is null then raise exception 'não autenticado'; end if;
  if p_outro = eu or not exists (select 1 from perfis where id = p_outro) then raise exception 'Pessoa inválida.'; end if;
  if public.estou_suspenso() then raise exception 'Sua conta está suspensa.' using errcode = '42501'; end if;
  if public.bloqueio_entre(p_outro) or not public.conta_ativa(p_outro) then raise exception 'Não é possível se conectar com essa pessoa.' using errcode = '42501'; end if;
  select * into r from conexoes where (de = eu and para = p_outro) or (de = p_outro and para = eu);
  if r.de is null then
    insert into conexoes (de, para) values (eu, p_outro);
    perform public.avisar(p_outro, eu, 'conexao_pedido');
    return 'pedido';
  end if;
  if r.aceita then return 'conectados'; end if;
  if r.de = p_outro then  -- a outra pessoa já tinha pedido: pedir de volta = aceitar
    update conexoes set aceita = true, aceita_em = now() where de = p_outro and para = eu;
    perform public.avisar(p_outro, eu, 'conexao_aceita');
    return 'conectados';
  end if;
  return 'pedido';
end $$;
create or replace function public.responder_conexao(p_outro uuid, p_aceitar boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from conexoes where de = p_outro and para = auth.uid() and not aceita) then
    raise exception 'Pedido não encontrado.' using errcode = '42501'; end if;
  if p_aceitar and not public.bloqueio_entre(p_outro) then
    update conexoes set aceita = true, aceita_em = now() where de = p_outro and para = auth.uid();
    perform public.avisar(p_outro, auth.uid(), 'conexao_aceita');
  else
    delete from conexoes where de = p_outro and para = auth.uid();
  end if;
end $$;
revoke all on function public.pedir_conexao(uuid), public.responder_conexao(uuid, boolean) from public, anon;
grant execute on function public.pedir_conexao(uuid), public.responder_conexao(uuid, boolean) to authenticated;

-- ============ MELHORES AMIGOS (lista só sua; ninguém é avisado) ============
grant select, insert, delete on public.melhores_amigos to authenticated;
drop policy if exists ma_ver on public.melhores_amigos;
create policy ma_ver on public.melhores_amigos for select to authenticated using (dono = auth.uid());
drop policy if exists ma_por on public.melhores_amigos;
create policy ma_por on public.melhores_amigos for insert to authenticated with check (dono = auth.uid() and not public.bloqueio_entre(amigo));
drop policy if exists ma_tirar on public.melhores_amigos;
create policy ma_tirar on public.melhores_amigos for delete to authenticated using (dono = auth.uid());

-- bloquear: deixam de se seguir, saem das conexões e dos melhores amigos um do outro
create or replace function public.ao_bloquear() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  delete from seguidores where (seguidor = new.bloqueador and seguido = new.bloqueado) or (seguidor = new.bloqueado and seguido = new.bloqueador);
  delete from pedidos_seguir where (solicitante = new.bloqueador and alvo = new.bloqueado) or (solicitante = new.bloqueado and alvo = new.bloqueador);
  delete from conexoes where (de = new.bloqueador and para = new.bloqueado) or (de = new.bloqueado and para = new.bloqueador);
  delete from melhores_amigos where (dono = new.bloqueador and amigo = new.bloqueado) or (dono = new.bloqueado and amigo = new.bloqueador);
  return new;
end $$;

-- ============ POSTS: público, sensível, comentários desligados, fixar, editado ============
alter table public.posts add column if not exists publico text not null default 'todos';
alter table public.posts add column if not exists sensivel boolean not null default false;
alter table public.posts add column if not exists comentarios_off boolean not null default false;
alter table public.posts add column if not exists fixado_em timestamptz;
alter table public.posts add column if not exists editado_em timestamptz;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'posts_publico_ck') then
    alter table public.posts add constraint posts_publico_ck check (publico in ('todos', 'conexoes'));
  end if;
end $$;
create index if not exists posts_fixados on public.posts (autor, fixado_em) where fixado_em is not null;
grant insert (publico, sensivel, comentarios_off) on public.posts to authenticated;
grant update (comentarios_off, fixado_em) on public.posts to authenticated;

create or replace function public.ao_editar_post() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.legenda is distinct from old.legenda then new.editado_em := now(); end if;
  if new.fixado_em is not null and old.fixado_em is null then
    if new.grupo_id is not null then raise exception 'Só dá para fixar publicações do seu perfil.' using errcode = '23514'; end if;
    if (select count(*) from posts where autor = new.autor and fixado_em is not null and id <> new.id) >= 3 then
      raise exception 'Você já fixou 3 publicações. Desafixe uma antes.' using errcode = '23514'; end if;
    new.fixado_em := now();
  end if;
  return new;
end $$;
drop trigger if exists post_editado on public.posts;
create trigger post_editado before update on public.posts for each row execute function public.ao_editar_post();

-- quem pode ver um post (mesma regra no RLS e nas funções)
create or replace function public.post_visivel(p_autor uuid, p_grupo uuid, p_oculto boolean, p_publico text) returns boolean
language sql stable security definer set search_path = public as $$
  select public.eh_moderador() or ((p_grupo is null or public.grupo_visivel(p_grupo)) and (p_autor = auth.uid() or (
    not p_oculto and not public.bloqueio_entre(p_autor) and public.conta_ativa(p_autor)
    and (p_grupo is not null or (public.pode_ver_autor(p_autor) and (coalesce(p_publico, 'todos') = 'todos' or public.conectados(p_autor)))))));
$$;
revoke all on function public.post_visivel(uuid, uuid, boolean, text) from public, anon;
grant execute on function public.post_visivel(uuid, uuid, boolean, text) to authenticated;
create or replace function public.pode_ver_post(p uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from posts where id = p and public.post_visivel(autor, grupo_id, oculto, publico));
$$;
drop policy if exists posts_ver on public.posts;
create policy posts_ver on public.posts for select to authenticated using (public.post_visivel(autor, grupo_id, oculto, publico));

-- comentários: dono pode desligar; "Só conexões" vale para todas as publicações da pessoa
create or replace function public.aceita_de(dono uuid, chave text) returns boolean
language sql stable security definer set search_path = public as $$
  select dono = auth.uid() or public.eh_moderador() or case public.pref(dono, chave, 'todos')
    when 'ninguem' then false
    when 'seguidos' then exists (select 1 from seguidores s where s.seguidor = dono and s.seguido = auth.uid())
    when 'conexoes' then public.conectados(dono)
    else true end;
$$;
create or replace function public.comentarios_abertos(p uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select not comentarios_off or autor = auth.uid() from posts where id = p), false);
$$;
-- por que não posso comentar? 'ok' | 'desligados' | 'conexoes' | 'seguidos' | 'bloqueio'
create or replace function public.posso_comentar(p uuid) returns text
language sql stable security definer set search_path = public as $$
  select case when not public.pode_ver_post(p) then 'bloqueio'
    when not public.comentarios_abertos(p) then 'desligados'
    when public.bloqueio_entre(public.autor_post(p)) then 'bloqueio'
    when not public.aceita_de(public.autor_post(p), 'quem_comenta') then
      case public.pref(public.autor_post(p), 'quem_comenta', 'todos') when 'seguidos' then 'seguidos' else 'conexoes' end
    else 'ok' end;
$$;
revoke all on function public.comentarios_abertos(uuid), public.posso_comentar(uuid) from public, anon;
grant execute on function public.comentarios_abertos(uuid), public.posso_comentar(uuid) to authenticated;
alter table public.comentarios add column if not exists resposta_a uuid references public.comentarios(id) on delete cascade;
create or replace function public.post_do_comentario(c uuid) returns uuid language sql stable security definer set search_path = public as $$ select post_id from comentarios where id = c $$;
drop policy if exists com_criar on public.comentarios;
create policy com_criar on public.comentarios for insert to authenticated with check (
  autor = auth.uid() and not public.estou_suspenso() and oculto = false and public.pode_ver_post(post_id)
  and public.comentarios_abertos(post_id) and not public.bloqueio_entre(public.autor_post(post_id))
  and public.aceita_de(public.autor_post(post_id), 'quem_comenta')
  and (resposta_a is null or public.post_do_comentario(resposta_a) = post_id));

-- curtidas em comentários
create table if not exists public.comentario_curtidas (
  comentario_id uuid not null references public.comentarios(id) on delete cascade,
  usuario_id uuid not null references public.perfis(id) on delete cascade,
  criado_em timestamptz not null default now(),
  primary key (comentario_id, usuario_id));
alter table public.comentario_curtidas enable row level security;
grant select, insert, delete on public.comentario_curtidas to authenticated;
revoke all on function public.post_do_comentario(uuid) from public, anon;
grant execute on function public.post_do_comentario(uuid) to authenticated;
drop policy if exists ccur_ver on public.comentario_curtidas;
create policy ccur_ver on public.comentario_curtidas for select to authenticated using (public.pode_ver_post(public.post_do_comentario(comentario_id)));
drop policy if exists ccur_dar on public.comentario_curtidas;
create policy ccur_dar on public.comentario_curtidas for insert to authenticated with check (usuario_id = auth.uid() and public.pode_ver_post(public.post_do_comentario(comentario_id)) and not public.estou_suspenso());
drop policy if exists ccur_tirar on public.comentario_curtidas;
create policy ccur_tirar on public.comentario_curtidas for delete to authenticated using (usuario_id = auth.uid());

-- ocultar número de curtidas: os outros não veem quem curtiu nem quantos
create or replace function public.curtidas_visiveis(p uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select pf.id = auth.uid() or not pf.ocultar_curtidas or public.eh_moderador() from posts x join perfis pf on pf.id = x.autor where x.id = p), true);
$$;
revoke all on function public.curtidas_visiveis(uuid) from public, anon;
grant execute on function public.curtidas_visiveis(uuid) to authenticated;
drop policy if exists cur_ver on public.curtidas;
create policy cur_ver on public.curtidas for select to authenticated using (public.pode_ver_post(post_id) and (usuario_id = auth.uid() or public.curtidas_visiveis(post_id)));

-- permitir compartilhamento: desligado, ninguém reposta as suas publicações
create or replace function public.pode_compartilhar(p uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select x.autor = auth.uid() or (pf.permitir_compartilhar and x.publico = 'todos') from posts x join perfis pf on pf.id = x.autor where x.id = p), false);
$$;
revoke all on function public.pode_compartilhar(uuid) from public, anon;
grant execute on function public.pode_compartilhar(uuid) to authenticated;
drop policy if exists rep_criar on public.reposts;
create policy rep_criar on public.reposts for insert to authenticated with check (usuario_id = auth.uid() and public.pode_ver_post(post_id) and not public.estou_suspenso() and public.pode_compartilhar(post_id));

-- ============ CLARÕES: público (Todos ou Melhores amigos) e reações ============
alter table public.claroes add column if not exists publico text not null default 'todos';
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'claroes_publico_ck') then
    alter table public.claroes add constraint claroes_publico_ck check (publico in ('todos', 'melhores'));
  end if;
end $$;
grant insert (midia_tipo, midia_path, legenda, musica, musica_inicio, publico) on public.claroes to authenticated;
create or replace function public.pode_ver_clarao(c uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from claroes k where k.id = c and (k.autor = auth.uid() or public.eh_moderador() or (
    k.expira_em > now() and not k.oculto and not public.bloqueio_entre(k.autor) and public.conta_ativa(k.autor)
    and case when k.publico = 'melhores' then public.sou_melhor_amigo(k.autor)
      else exists (select 1 from seguidores s where s.seguidor = auth.uid() and s.seguido = k.autor) end)));
$$;
drop policy if exists cla_ver on public.claroes;
create policy cla_ver on public.claroes for select to authenticated using (
  autor = auth.uid() or public.eh_moderador() or (expira_em > now() and not oculto and not public.bloqueio_entre(autor) and public.conta_ativa(autor)
    and case when publico = 'melhores' then public.sou_melhor_amigo(autor)
      else exists (select 1 from seguidores s where s.seguidor = auth.uid() and s.seguido = claroes.autor) end));

create table if not exists public.clarao_reacoes (
  clarao_id uuid not null references public.claroes(id) on delete cascade,
  usuario_id uuid not null references public.perfis(id) on delete cascade,
  emoji text not null check (char_length(emoji) between 1 and 16),
  criado_em timestamptz not null default now(),
  primary key (clarao_id, usuario_id));
alter table public.clarao_reacoes enable row level security;
grant select, insert, delete on public.clarao_reacoes to authenticated;
grant update (emoji) on public.clarao_reacoes to authenticated;
drop policy if exists rea_ver on public.clarao_reacoes;
create policy rea_ver on public.clarao_reacoes for select to authenticated using (usuario_id = auth.uid() or public.dono_clarao(clarao_id) = auth.uid());
drop policy if exists rea_dar on public.clarao_reacoes;
create policy rea_dar on public.clarao_reacoes for insert to authenticated with check (usuario_id = auth.uid() and public.pode_ver_clarao(clarao_id) and public.dono_clarao(clarao_id) <> auth.uid() and not public.estou_suspenso());
drop policy if exists rea_mudar on public.clarao_reacoes;
create policy rea_mudar on public.clarao_reacoes for update to authenticated using (usuario_id = auth.uid()) with check (usuario_id = auth.uid() and public.pode_ver_clarao(clarao_id));
drop policy if exists rea_tirar on public.clarao_reacoes;
create policy rea_tirar on public.clarao_reacoes for delete to authenticated using (usuario_id = auth.uid());

-- ============ PERFIS: escondidos enquanto a exclusão está marcada ============
drop policy if exists perfis_ver on public.perfis;
create policy perfis_ver on public.perfis for select to authenticated using (id = auth.uid() or public.eh_moderador() or (not suspenso and exclusao_em is null and not public.me_bloqueou(id)));

-- ============ MENSAGENS: aviso claro para quem está fora da opção escolhida ============
create or replace function public.abrir_conversa_direta(outro uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare eu uuid := auth.uid(); k text; c uuid; regra text;
begin
  if eu is null then raise exception 'não autenticado'; end if;
  if outro = eu or not exists (select 1 from perfis where id = outro) then raise exception 'pessoa inválida'; end if;
  if public.bloqueio_entre(outro) or not public.conta_ativa(outro) then raise exception 'Não é possível conversar com essa pessoa.' using errcode = '42501'; end if;
  k := least(eu::text, outro::text) || ':' || greatest(eu::text, outro::text);
  select id into c from conversas where chave_direta = k;
  if c is null then
    if not public.aceita_de(outro, 'quem_mensagem') then
      regra := public.pref(outro, 'quem_mensagem', 'todos');
      raise exception '%', case regra when 'ninguem' then 'Essa pessoa não está recebendo mensagens novas.'
        when 'conexoes' then 'Essa pessoa só recebe mensagens das conexões dela.' else 'Essa pessoa só recebe mensagens de quem ela segue.' end using errcode = '42501';
    end if;
    insert into conversas (tipo, chave_direta) values ('direta', k) returning id into c;
    insert into conversa_membros (conversa_id, usuario_id) values (c, eu), (c, outro);
  end if;
  return c;
end $$;

-- ============ NOTIFICAÇÕES: gatilhos ============
create or replace function public.notificar() returns trigger
language plpgsql security definer set search_path = public as $$
declare pai uuid;
begin
  if tg_table_name = 'curtidas' then perform public.avisar(public.autor_post(new.post_id), new.usuario_id, 'curtida', new.post_id);
  elsif tg_table_name = 'comentarios' then
    if new.resposta_a is not null then select autor into pai from comentarios where id = new.resposta_a;
      perform public.avisar(pai, new.autor, 'resposta', new.post_id, null, null, null, new.id); end if;
    if pai is distinct from public.autor_post(new.post_id) then perform public.avisar(public.autor_post(new.post_id), new.autor, 'comentario', new.post_id, null, null, null, new.id); end if;
  elsif tg_table_name = 'seguidores' then perform public.avisar(new.seguido, new.seguidor, 'seguiu');
  elsif tg_table_name = 'grupo_membros' then perform public.avisar((select gg.dono from grupos gg where gg.id = new.grupo_id), new.usuario_id, 'grupo', null, new.grupo_id);
  elsif tg_table_name = 'pedidos_seguir' then perform public.avisar(new.alvo, new.solicitante, 'pedido');
  elsif tg_table_name = 'encontro_presencas' then perform public.avisar(public.autor_encontro(new.encontro_id), new.usuario_id, 'encontro', null, null, new.encontro_id);
  elsif tg_table_name = 'encontro_comentarios' then perform public.avisar(public.autor_encontro(new.encontro_id), new.autor, 'encontro_comentario', null, null, new.encontro_id);
  elsif tg_table_name = 'marcacoes' then perform public.avisar(new.usuario_id, public.autor_post(new.post_id), 'marcou', new.post_id);
  elsif tg_table_name = 'reposts' then perform public.avisar(public.autor_post(new.post_id), new.usuario_id, 'repost', new.post_id);
  elsif tg_table_name = 'comentario_curtidas' then perform public.avisar((select autor from comentarios where id = new.comentario_id), new.usuario_id, 'curtida_comentario', public.post_do_comentario(new.comentario_id), null, null, null, new.comentario_id);
  elsif tg_table_name = 'clarao_reacoes' then perform public.avisar(public.dono_clarao(new.clarao_id), new.usuario_id, 'reacao_clarao', null, null, null, new.clarao_id);
  end if;
  return new;
end $$;
drop trigger if exists notificar_comentario_curtidas on public.comentario_curtidas;
create trigger notificar_comentario_curtidas after insert on public.comentario_curtidas for each row execute function public.notificar();
drop trigger if exists notificar_clarao_reacoes on public.clarao_reacoes;
create trigger notificar_clarao_reacoes after insert on public.clarao_reacoes for each row execute function public.notificar();

-- menções (@usuario) em posts e comentários: avisa quem foi mencionado e pode ver o post
create or replace function public.notificar_mencoes() returns trigger
language plpgsql security definer set search_path = public as $$
declare txt text; ator uuid; pid uuid; cid uuid; u record; n int := 0;
begin
  if tg_table_name = 'posts' then txt := new.legenda; ator := new.autor; pid := new.id;
  else txt := new.texto; ator := new.autor; pid := new.post_id; cid := new.id; end if;
  if coalesce(txt, '') !~ '@[a-z0-9_.]{3,30}' then return new; end if;
  for u in select distinct p.id from regexp_matches(lower(txt), '@([a-z0-9_.]{3,30})', 'g') m join perfis p on p.usuario = m[1] loop
    n := n + 1; exit when n > 10;
    if u.id <> ator and exists (select 1 from posts x where x.id = pid and (x.grupo_id is null or exists (select 1 from grupo_membros gm where gm.grupo_id = x.grupo_id and gm.usuario_id = u.id))) then
      perform public.avisar(u.id, ator, 'mencao', pid, null, null, null, cid);
    end if;
  end loop;
  return new;
end $$;
drop trigger if exists mencoes_post on public.posts;
create trigger mencoes_post after insert on public.posts for each row execute function public.notificar_mencoes();
drop trigger if exists mencoes_comentario on public.comentarios;
create trigger mencoes_comentario after insert on public.comentarios for each row execute function public.notificar_mencoes();

-- ============ FEED e LAMPEJOS com as colunas novas (mesmos parâmetros de antes) ============
-- lê só a própria configuração (pref() de outras pessoas fica fechada para o app)
create or replace function public.minha_pref(chave text, padrao text) returns text
language sql stable security definer set search_path = public as $$
  select public.pref(auth.uid(), chave, padrao);
$$;
revoke all on function public.minha_pref(text, text) from public, anon;
grant execute on function public.minha_pref(text, text) to authenticated;
drop function if exists public.feed(timestamptz, int, uuid, uuid, boolean, uuid, uuid, text);
create function public.feed(p_antes timestamptz default null, p_limite int default 20, p_autor uuid default null, p_grupo uuid default null,
  p_salvos boolean default false, p_repostou uuid default null, p_marcado uuid default null, p_escopo text default null)
returns table (id uuid, autor uuid, grupo_id uuid, grupo_nome text, legenda text, midia_tipo text, midia_path text, criado_em timestamptz,
  curtidas bigint, comentarios bigint, curti boolean, autor_nome text, autor_usuario text, autor_avatar text, oculto boolean, extras text[],
  salvei boolean, lampejo boolean, reposts bigint, repostei boolean, autor_verificado boolean, cidade_id integer, transcricao text,
  publico text, sensivel boolean, comentarios_off boolean, fixado_em timestamptz, editado_em timestamptz, pode_compartilhar boolean, curtidas_ocultas boolean)
language sql stable set search_path = public as $$
  select p.id, p.autor, p.grupo_id, g.nome, p.legenda, p.midia_tipo, p.midia_path, p.criado_em,
    case when p.autor = auth.uid() or not pf.ocultar_curtidas then (select count(*) from curtidas c where c.post_id = p.id) end,
    (select count(*) from comentarios c where c.post_id = p.id),
    exists (select 1 from curtidas c where c.post_id = p.id and c.usuario_id = auth.uid()),
    pf.nome, pf.usuario, pf.avatar_url, p.oculto, p.extras,
    exists (select 1 from salvos s where s.post_id = p.id and s.usuario_id = auth.uid()),
    p.lampejo,
    (select count(*) from reposts r where r.post_id = p.id),
    exists (select 1 from reposts r where r.post_id = p.id and r.usuario_id = auth.uid()),
    pf.verificado, p.cidade_id, p.transcricao,
    p.publico, p.sensivel, p.comentarios_off, p.fixado_em, p.editado_em,
    p.autor = auth.uid() or (pf.permitir_compartilhar and p.publico = 'todos'),
    p.autor <> auth.uid() and pf.ocultar_curtidas
  from posts p
  join perfis pf on pf.id = p.autor          -- RLS de perfis tira contas suspensas, em exclusão e quem me bloqueou
  left join grupos g on g.id = p.grupo_id
  where (p_antes is null or p.criado_em < p_antes)
    and (p.autor = auth.uid() or not p.oculto)
    and (p.autor = auth.uid() or not p.sensivel or public.minha_pref('sensivel', 'desfocar') <> 'ocultar')
    and case
      when p_salvos then p.id in (select post_id from salvos where usuario_id = auth.uid())
      when p_repostou is not null then p.id in (select post_id from reposts where usuario_id = p_repostou)
      when p_marcado is not null then p.id in (select post_id from marcacoes where usuario_id = p_marcado)
      when p_grupo is not null then p.grupo_id = p_grupo
      when p_autor is not null then p.autor = p_autor and p.grupo_id is null
      when p_escopo in ('cidade', 'regiao', 'brasil') then p.grupo_id is null and p.cidade_id is not null and not public.silenciei(p.autor)
        and case p_escopo
          when 'cidade' then p.cidade_id = (select cidade_id from perfis where id = auth.uid())
          when 'regiao' then p.cidade_id in (select c.id from cidades c where c.regiao = (select c2.regiao from perfis me join cidades c2 on c2.id = me.cidade_id where me.id = auth.uid()))
          else true end
      else ((p.grupo_id is null and (p.autor = auth.uid() or p.autor in (select seguido from seguidores where seguidor = auth.uid())
          or (p.publico = 'conexoes' and public.conectados(p.autor))))
        or p.grupo_id in (select grupo_id from grupo_membros where usuario_id = auth.uid()))
        and not public.silenciei(p.autor)
    end
  order by p.criado_em desc
  limit least(greatest(p_limite, 1), 50);
$$;
grant execute on function public.feed(timestamptz, int, uuid, uuid, boolean, uuid, uuid, text) to authenticated;

-- publicações fixadas no topo do perfil (até 3)
drop function if exists public.fixados(uuid);
create function public.fixados(p_autor uuid) returns setof uuid
language sql stable set search_path = public as $$
  select id from posts where autor = p_autor and fixado_em is not null and grupo_id is null order by fixado_em desc limit 3;
$$;
grant execute on function public.fixados(uuid) to authenticated;

drop function if exists public.lampejos(timestamptz, int, uuid);
create function public.lampejos(p_antes timestamptz default null, p_limite int default 10, p_autor uuid default null)
returns table (id uuid, autor uuid, legenda text, midia_path text, duracao numeric, criado_em timestamptz, curtidas bigint, comentarios bigint,
  vistas integer, curti boolean, salvei boolean, sigo boolean, autor_nome text, autor_usuario text, autor_avatar text, oculto boolean,
  sensivel boolean, comentarios_off boolean, curtidas_ocultas boolean, autor_verificado boolean, pode_compartilhar boolean)
language sql stable set search_path = public as $$
  select p.id, p.autor, p.legenda, p.midia_path, p.duracao, p.criado_em,
    case when p.autor = auth.uid() or not pf.ocultar_curtidas then (select count(*) from curtidas c where c.post_id = p.id) end,
    (select count(*) from comentarios c where c.post_id = p.id),
    p.vistas,
    exists (select 1 from curtidas c where c.post_id = p.id and c.usuario_id = auth.uid()),
    exists (select 1 from salvos s where s.post_id = p.id and s.usuario_id = auth.uid()),
    exists (select 1 from seguidores s where s.seguido = p.autor and s.seguidor = auth.uid()),
    pf.nome, pf.usuario, pf.avatar_url, p.oculto,
    p.sensivel, p.comentarios_off, p.autor <> auth.uid() and pf.ocultar_curtidas, pf.verificado,
    p.autor = auth.uid() or pf.permitir_compartilhar
  from posts p join perfis pf on pf.id = p.autor
  where p.lampejo and (p_antes is null or p.criado_em < p_antes)
    and (p.autor = auth.uid() or not p.oculto)
    and (p.autor = auth.uid() or not p.sensivel or public.minha_pref('sensivel', 'desfocar') <> 'ocultar')
    and (p_autor is null or p.autor = p_autor)
    and (p_autor is not null or p.autor = auth.uid() or not public.silenciei(p.autor))
  order by p.criado_em desc
  limit least(greatest(p_limite, 1), 30);
$$;
grant execute on function public.lampejos(timestamptz, int, uuid) to authenticated;

-- ============ ENTRAR COM USUÁRIO (OU E-MAIL) ============
-- Devolve o e-mail da conta só se a senha estiver certa (não dá para descobrir e-mails pelo usuário).
-- Limite: 5 erros em 15 minutos por usuário.
create table if not exists public.login_tentativas (usuario text not null, em timestamptz not null default now());
create index if not exists login_tentativas_u on public.login_tentativas (usuario, em);
alter table public.login_tentativas enable row level security;
revoke all on public.login_tentativas from anon, authenticated;
create or replace function public.email_para_login(p_usuario text, p_senha text) returns text
language plpgsql security definer set search_path = public, extensions, auth as $$
declare u text := lower(trim(both from regexp_replace(coalesce(p_usuario, ''), '^@', ''))); e text; h text;
begin
  if u !~ '^[a-z0-9_.]{3,30}$' or coalesce(p_senha, '') = '' then return null; end if;
  delete from login_tentativas where em < now() - interval '1 day';
  if (select count(*) from login_tentativas where usuario = u and em > now() - interval '15 minutes') >= 5 then
    raise exception 'Muitas tentativas. Espere 15 minutos e tente de novo.' using errcode = '42501'; end if;
  select au.email, au.encrypted_password into e, h from auth.users au join perfis p on p.id = au.id where p.usuario = u;
  if e is null or h is null or h <> crypt(p_senha, h) then
    insert into login_tentativas (usuario) values (u); return null; end if;
  return e;
end $$;
revoke all on function public.email_para_login(text, text) from public;
grant execute on function public.email_para_login(text, text) to anon, authenticated;

-- ============ EXCLUIR CONTA: 30 dias para voltar atrás ============
create or replace function public.agendar_exclusao() returns timestamptz
language plpgsql security definer set search_path = public as $$
declare t timestamptz := now() + interval '30 days';
begin
  if auth.uid() is null then raise exception 'não autenticado'; end if;
  update perfis set exclusao_em = t where id = auth.uid();
  delete from push_inscricoes where usuario_id = auth.uid();
  return t;
end $$;
create or replace function public.cancelar_exclusao() returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'não autenticado'; end if;
  update perfis set exclusao_em = null where id = auth.uid();
end $$;
revoke all on function public.agendar_exclusao(), public.cancelar_exclusao() from public, anon;
grant execute on function public.agendar_exclusao(), public.cancelar_exclusao() to authenticated;

-- apaga de vez as contas cujo prazo venceu (o banco apaga posts, comentários, mensagens e conexões em cascata)
create or replace function public.excluir_contas_vencidas() returns int
language plpgsql security definer set search_path = public, auth as $$
declare r record; n int := 0;
begin
  for r in select id from perfis where exclusao_em is not null and exclusao_em <= now() loop
    begin delete from storage.objects where owner = r.id or (storage.foldername(name))[1] = r.id::text; exception when others then null; end;
    delete from auth.users where id = r.id; n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.excluir_contas_vencidas() from public, anon, authenticated;
grant execute on function public.excluir_contas_vencidas() to service_role; -- a Edge Function excluir-contas chama esta função
-- roda todo dia às 3h (UTC) se o pg_cron estiver disponível (no Supabase: Database › Extensions › pg_cron)
do $$ begin
  begin create extension if not exists pg_cron; exception when others then null; end;
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    execute $c$select cron.schedule('clareira-excluir-contas', '0 3 * * *', 'select public.excluir_contas_vencidas()')$c$;
  else raise notice 'pg_cron não está ligado: ligue em Database › Extensions e rode esta migração de novo (ou chame excluir_contas_vencidas() todo dia).';
  end if;
exception when others then raise notice 'Não deu para agendar a exclusão automática: %', sqlerrm;
end $$;

-- ============ REALTIME: novas tabelas que mudam contadores ============
do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') and not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'conexoes') then
    alter publication supabase_realtime add table public.conexoes;
  end if;
end $$;
