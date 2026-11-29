-- Clareira · migração 1: tabelas, funções, gatilhos e políticas RLS
-- Rode no Supabase (SQL Editor ou `supabase db push`). Pode rodar de novo sem estragar nada (idempotente). Requer os esquemas padrão do Supabase (auth, storage).

create extension if not exists pgcrypto;

-- ============ PERFIS ============
create table if not exists public.perfis (
  id uuid primary key references auth.users(id) on delete cascade,
  usuario text not null unique check (usuario ~ '^[a-z0-9_.]{3,30}$'),
  nome text not null check (char_length(nome) between 1 and 60),
  bio text not null default '' check (char_length(bio) <= 160),
  avatar_url text,
  criado_em timestamptz not null default now()
);

-- cria o perfil quando a pessoa se cadastra (usa nome/usuario enviados no cadastro)
create or replace function public.criar_perfil_novo_usuario() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  base text := lower(regexp_replace(coalesce(new.raw_user_meta_data->>'usuario', split_part(new.email, '@', 1)), '[^a-zA-Z0-9_.]', '', 'g'));
  final text;
  n int := 0;
begin
  if char_length(base) < 3 then base := base || 'usr'; end if;
  base := left(base, 24);
  final := base;
  while exists (select 1 from public.perfis where usuario = final) loop
    n := n + 1; final := base || n::text;
  end loop;
  insert into public.perfis (id, usuario, nome)
  values (new.id, final, left(coalesce(nullif(trim(new.raw_user_meta_data->>'nome'), ''), final), 60));
  return new;
end $$;
drop trigger if exists ao_criar_usuario on auth.users;
create trigger ao_criar_usuario after insert on auth.users
  for each row execute function public.criar_perfil_novo_usuario();

-- ============ SEGUIR ============
create table if not exists public.seguidores (
  seguidor uuid not null references public.perfis(id) on delete cascade,
  seguido uuid not null references public.perfis(id) on delete cascade,
  criado_em timestamptz not null default now(),
  primary key (seguidor, seguido),
  check (seguidor <> seguido)
);
create index if not exists seguidores_seguido_idx on public.seguidores (seguido);

-- ============ GRUPOS ============
create table if not exists public.grupos (
  id uuid primary key default gen_random_uuid(),
  nome text not null check (char_length(nome) between 2 and 60),
  descricao text not null default '' check (char_length(descricao) <= 300),
  capa_url text,
  privado boolean not null default false,
  dono uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  criado_em timestamptz not null default now()
);
create table if not exists public.grupo_membros (
  grupo_id uuid not null references public.grupos(id) on delete cascade,
  usuario_id uuid not null references public.perfis(id) on delete cascade,
  papel text not null default 'membro' check (papel in ('admin', 'membro')),
  entrou_em timestamptz not null default now(),
  primary key (grupo_id, usuario_id)
);
create index if not exists grupo_membros_usuario_id_idx on public.grupo_membros (usuario_id);

-- ============ POSTS ============
create table if not exists public.posts (
  id uuid primary key default gen_random_uuid(),
  autor uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  grupo_id uuid references public.grupos(id) on delete cascade,
  legenda text not null default '' check (char_length(legenda) <= 2200),
  midia_tipo text check (midia_tipo in ('foto', 'video', 'audio')),
  midia_path text,
  criado_em timestamptz not null default now(),
  check ((midia_tipo is null) = (midia_path is null)),
  check (midia_path is not null or char_length(trim(legenda)) > 0)
);
create index if not exists posts_criado_em_idx on public.posts (criado_em desc);
create index if not exists posts_autor_criado_em_idx on public.posts (autor, criado_em desc);
create index if not exists posts_grupo_id_criado_em_idx on public.posts (grupo_id, criado_em desc);

create table if not exists public.curtidas (
  post_id uuid not null references public.posts(id) on delete cascade,
  usuario_id uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  criado_em timestamptz not null default now(),
  primary key (post_id, usuario_id)
);
create table if not exists public.comentarios (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts(id) on delete cascade,
  autor uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  texto text not null check (char_length(trim(texto)) between 1 and 1000),
  criado_em timestamptz not null default now()
);
create index if not exists comentarios_post_id_criado_em_idx on public.comentarios (post_id, criado_em);

-- ============ MENSAGENS ============
create table if not exists public.conversas (
  id uuid primary key default gen_random_uuid(),
  tipo text not null check (tipo in ('direta', 'grupo')),
  grupo_id uuid unique references public.grupos(id) on delete cascade,
  chave_direta text unique,             -- "uuidA:uuidB" em ordem, evita conversa duplicada
  criado_em timestamptz not null default now(),
  ultima_em timestamptz not null default now(),
  check ((tipo = 'grupo') = (grupo_id is not null))
);
create table if not exists public.conversa_membros (
  conversa_id uuid not null references public.conversas(id) on delete cascade,
  usuario_id uuid not null references public.perfis(id) on delete cascade,
  lida_em timestamptz not null default now(),
  primary key (conversa_id, usuario_id)
);
create index if not exists conversa_membros_usuario_id_idx on public.conversa_membros (usuario_id);
create table if not exists public.mensagens (
  id uuid primary key default gen_random_uuid(),
  conversa_id uuid not null references public.conversas(id) on delete cascade,
  autor uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  texto text not null default '' check (char_length(texto) <= 4000),
  midia_tipo text check (midia_tipo in ('foto', 'video', 'audio')),
  midia_path text,
  criado_em timestamptz not null default now(),
  check ((midia_tipo is null) = (midia_path is null)),
  check (midia_path is not null or char_length(trim(texto)) > 0)
);
create index if not exists mensagens_conversa_id_criado_em_idx on public.mensagens (conversa_id, criado_em);

-- ============ NOTIFICAÇÕES ============
create table if not exists public.notificacoes (
  id uuid primary key default gen_random_uuid(),
  usuario_id uuid not null references public.perfis(id) on delete cascade,   -- quem recebe
  ator uuid not null references public.perfis(id) on delete cascade,         -- quem fez
  tipo text not null check (tipo in ('curtida', 'comentario', 'seguiu', 'grupo')),
  post_id uuid references public.posts(id) on delete cascade,
  grupo_id uuid references public.grupos(id) on delete cascade,
  lida boolean not null default false,
  criado_em timestamptz not null default now()
);
create index if not exists notificacoes_usuario_id_criado_em_idx on public.notificacoes (usuario_id, criado_em desc);

-- ============ FUNÇÕES AUXILIARES (security definer, evitam recursão de RLS) ============
create or replace function public.eh_membro_grupo(g uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from grupo_membros where grupo_id = g and usuario_id = auth.uid());
$$;
create or replace function public.eh_admin_grupo(g uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from grupo_membros where grupo_id = g and usuario_id = auth.uid() and papel = 'admin');
$$;
create or replace function public.grupo_visivel(g uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from grupos where id = g and (not privado or public.eh_membro_grupo(g)));
$$;
create or replace function public.pode_ver_post(p uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from posts where id = p and (grupo_id is null or public.grupo_visivel(grupo_id)));
$$;
create or replace function public.eh_membro_conversa(c uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from conversa_membros where conversa_id = c and usuario_id = auth.uid());
$$;

-- ============ GATILHOS ============
-- grupo novo: dono vira admin e nasce o chat do grupo
create or replace function public.ao_criar_grupo() returns trigger
language plpgsql security definer set search_path = public as $$
declare c uuid;
begin
  insert into grupo_membros (grupo_id, usuario_id, papel) values (new.id, new.dono, 'admin');
  insert into conversas (tipo, grupo_id) values ('grupo', new.id) returning id into c;
  insert into conversa_membros (conversa_id, usuario_id) values (c, new.dono);
  return new;
end $$;
drop trigger if exists grupo_criado on public.grupos;
create trigger grupo_criado after insert on public.grupos for each row execute function public.ao_criar_grupo();

-- entrar/sair do grupo sincroniza o chat do grupo
create or replace function public.sync_membro_chat() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    insert into conversa_membros (conversa_id, usuario_id)
      select id, new.usuario_id from conversas where grupo_id = new.grupo_id
      on conflict do nothing;
    return new;
  else
    delete from conversa_membros where usuario_id = old.usuario_id
      and conversa_id in (select id from conversas where grupo_id = old.grupo_id);
    return old;
  end if;
end $$;
drop trigger if exists membro_chat on public.grupo_membros;
create trigger membro_chat after insert or delete on public.grupo_membros for each row execute function public.sync_membro_chat();

-- mensagem nova atualiza a conversa (ordem da lista) e marca como lida para o autor
create or replace function public.ao_enviar_mensagem() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update conversas set ultima_em = new.criado_em where id = new.conversa_id;
  update conversa_membros set lida_em = new.criado_em where conversa_id = new.conversa_id and usuario_id = new.autor;
  return new;
end $$;
drop trigger if exists mensagem_enviada on public.mensagens;
create trigger mensagem_enviada after insert on public.mensagens for each row execute function public.ao_enviar_mensagem();

-- notificações automáticas
create or replace function public.notificar() returns trigger
language plpgsql security definer set search_path = public as $$
declare dono uuid;
begin
  if tg_table_name = 'curtidas' then
    select autor into dono from posts where id = new.post_id;
    if dono <> new.usuario_id then
      insert into notificacoes (usuario_id, ator, tipo, post_id) values (dono, new.usuario_id, 'curtida', new.post_id);
    end if;
  elsif tg_table_name = 'comentarios' then
    select autor into dono from posts where id = new.post_id;
    if dono <> new.autor then
      insert into notificacoes (usuario_id, ator, tipo, post_id) values (dono, new.autor, 'comentario', new.post_id);
    end if;
  elsif tg_table_name = 'seguidores' then
    insert into notificacoes (usuario_id, ator, tipo) values (new.seguido, new.seguidor, 'seguiu');
  elsif tg_table_name = 'grupo_membros' then
    select g.dono into dono from grupos g where g.id = new.grupo_id;
    if dono <> new.usuario_id then
      insert into notificacoes (usuario_id, ator, tipo, grupo_id) values (dono, new.usuario_id, 'grupo', new.grupo_id);
    end if;
  end if;
  return new;
end $$;
drop trigger if exists notif_curtida on public.curtidas;
create trigger notif_curtida after insert on public.curtidas for each row execute function public.notificar();
drop trigger if exists notif_comentario on public.comentarios;
create trigger notif_comentario after insert on public.comentarios for each row execute function public.notificar();
drop trigger if exists notif_seguiu on public.seguidores;
create trigger notif_seguiu after insert on public.seguidores for each row execute function public.notificar();
drop trigger if exists notif_grupo on public.grupo_membros;
create trigger notif_grupo after insert on public.grupo_membros for each row execute function public.notificar();

-- ============ RLS ============
alter table public.perfis enable row level security;
alter table public.seguidores enable row level security;
alter table public.grupos enable row level security;
alter table public.grupo_membros enable row level security;
alter table public.posts enable row level security;
alter table public.curtidas enable row level security;
alter table public.comentarios enable row level security;
alter table public.conversas enable row level security;
alter table public.conversa_membros enable row level security;
alter table public.mensagens enable row level security;
alter table public.notificacoes enable row level security;

-- perfis: quem está logado vê; cada um edita o seu
drop policy if exists perfis_ver on public.perfis;
create policy perfis_ver on public.perfis for select to authenticated using (true);
drop policy if exists perfis_editar on public.perfis;
create policy perfis_editar on public.perfis for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

-- seguir
drop policy if exists seg_ver on public.seguidores;
create policy seg_ver on public.seguidores for select to authenticated using (true);
drop policy if exists seg_seguir on public.seguidores;
create policy seg_seguir on public.seguidores for insert to authenticated with check (seguidor = auth.uid());
drop policy if exists seg_deixar on public.seguidores;
create policy seg_deixar on public.seguidores for delete to authenticated using (seguidor = auth.uid());

-- grupos
drop policy if exists grupos_ver on public.grupos;
create policy grupos_ver on public.grupos for select to authenticated using (not privado or public.eh_membro_grupo(id));
drop policy if exists grupos_criar on public.grupos;
create policy grupos_criar on public.grupos for insert to authenticated with check (dono = auth.uid());
drop policy if exists grupos_editar on public.grupos;
create policy grupos_editar on public.grupos for update to authenticated using (public.eh_admin_grupo(id)) with check (public.eh_admin_grupo(id));
drop policy if exists grupos_apagar on public.grupos;
create policy grupos_apagar on public.grupos for delete to authenticated using (dono = auth.uid());

-- membros: vê quem pode ver o grupo; entra sozinho em grupo aberto (como membro); admin adiciona; sai sozinho ou admin remove
drop policy if exists gm_ver on public.grupo_membros;
create policy gm_ver on public.grupo_membros for select to authenticated using (public.grupo_visivel(grupo_id));
drop policy if exists gm_entrar on public.grupo_membros;
create policy gm_entrar on public.grupo_membros for insert to authenticated with check (
  (usuario_id = auth.uid() and papel = 'membro' and exists (select 1 from public.grupos g where g.id = grupo_id and not g.privado))
  or public.eh_admin_grupo(grupo_id));
drop policy if exists gm_sair on public.grupo_membros;
create policy gm_sair on public.grupo_membros for delete to authenticated using (usuario_id = auth.uid() or public.eh_admin_grupo(grupo_id));

-- posts: perfil público para quem está logado; posts de grupo só para quem vê o grupo; postar em grupo só sendo membro
drop policy if exists posts_ver on public.posts;
create policy posts_ver on public.posts for select to authenticated using (grupo_id is null or public.grupo_visivel(grupo_id));
drop policy if exists posts_criar on public.posts;
create policy posts_criar on public.posts for insert to authenticated with check (
  autor = auth.uid() and (grupo_id is null or public.eh_membro_grupo(grupo_id)));
drop policy if exists posts_editar on public.posts;
create policy posts_editar on public.posts for update to authenticated using (autor = auth.uid()) with check (autor = auth.uid());
drop policy if exists posts_apagar on public.posts;
create policy posts_apagar on public.posts for delete to authenticated using (autor = auth.uid() or (grupo_id is not null and public.eh_admin_grupo(grupo_id)));

-- curtidas e comentários
drop policy if exists cur_ver on public.curtidas;
create policy cur_ver on public.curtidas for select to authenticated using (public.pode_ver_post(post_id));
drop policy if exists cur_dar on public.curtidas;
create policy cur_dar on public.curtidas for insert to authenticated with check (usuario_id = auth.uid() and public.pode_ver_post(post_id));
drop policy if exists cur_tirar on public.curtidas;
create policy cur_tirar on public.curtidas for delete to authenticated using (usuario_id = auth.uid());
drop policy if exists com_ver on public.comentarios;
create policy com_ver on public.comentarios for select to authenticated using (public.pode_ver_post(post_id));
drop policy if exists com_criar on public.comentarios;
create policy com_criar on public.comentarios for insert to authenticated with check (autor = auth.uid() and public.pode_ver_post(post_id));
drop policy if exists com_apagar on public.comentarios;
create policy com_apagar on public.comentarios for delete to authenticated using (autor = auth.uid());

-- conversas: só participantes; criação só pelas funções abaixo
drop policy if exists conv_ver on public.conversas;
create policy conv_ver on public.conversas for select to authenticated using (public.eh_membro_conversa(id));
drop policy if exists cm_ver on public.conversa_membros;
create policy cm_ver on public.conversa_membros for select to authenticated using (public.eh_membro_conversa(conversa_id));
drop policy if exists cm_ler on public.conversa_membros;
create policy cm_ler on public.conversa_membros for update to authenticated using (usuario_id = auth.uid()) with check (usuario_id = auth.uid());
drop policy if exists msg_ver on public.mensagens;
create policy msg_ver on public.mensagens for select to authenticated using (public.eh_membro_conversa(conversa_id));
drop policy if exists msg_enviar on public.mensagens;
create policy msg_enviar on public.mensagens for insert to authenticated with check (autor = auth.uid() and public.eh_membro_conversa(conversa_id));
drop policy if exists msg_apagar on public.mensagens;
create policy msg_apagar on public.mensagens for delete to authenticated using (autor = auth.uid());

-- notificações: só as suas
drop policy if exists notif_ver on public.notificacoes;
create policy notif_ver on public.notificacoes for select to authenticated using (usuario_id = auth.uid());
drop policy if exists notif_ler on public.notificacoes;
create policy notif_ler on public.notificacoes for update to authenticated using (usuario_id = auth.uid()) with check (usuario_id = auth.uid());
drop policy if exists notif_apagar on public.notificacoes;
create policy notif_apagar on public.notificacoes for delete to authenticated using (usuario_id = auth.uid());

-- colunas que o cliente não pode mudar
revoke update on public.perfis from authenticated;
grant update (usuario, nome, bio, avatar_url) on public.perfis to authenticated;
revoke update on public.conversa_membros from authenticated;
grant update (lida_em) on public.conversa_membros to authenticated;
revoke update on public.notificacoes from authenticated;
grant update (lida) on public.notificacoes to authenticated;
revoke update on public.posts from authenticated;
grant update (legenda) on public.posts to authenticated;
revoke update on public.grupos from authenticated;
grant update (nome, descricao, capa_url, privado) on public.grupos to authenticated;
revoke all on public.perfis, public.seguidores, public.grupos, public.grupo_membros, public.posts, public.curtidas,
  public.comentarios, public.conversas, public.conversa_membros, public.mensagens, public.notificacoes from anon;

-- ============ RPC: abrir conversa 1:1 ============
create or replace function public.abrir_conversa_direta(outro uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare eu uuid := auth.uid(); k text; c uuid;
begin
  if eu is null then raise exception 'não autenticado'; end if;
  if outro = eu or not exists (select 1 from perfis where id = outro) then raise exception 'pessoa inválida'; end if;
  k := least(eu::text, outro::text) || ':' || greatest(eu::text, outro::text);
  select id into c from conversas where chave_direta = k;
  if c is null then
    insert into conversas (tipo, chave_direta) values ('direta', k) returning id into c;
    insert into conversa_membros (conversa_id, usuario_id) values (c, eu), (c, outro);
  end if;
  return c;
end $$;

-- ============ RPC: feed cronológico (quem eu sigo + eu + meus grupos) ============
drop function if exists public.feed(timestamptz, int, uuid, uuid);  -- a migração 3 muda as colunas devolvidas
create or replace function public.feed(p_antes timestamptz default null, p_limite int default 20, p_autor uuid default null, p_grupo uuid default null)
returns table (id uuid, autor uuid, grupo_id uuid, grupo_nome text, legenda text, midia_tipo text, midia_path text, criado_em timestamptz,
  curtidas bigint, comentarios bigint, curti boolean, autor_nome text, autor_usuario text, autor_avatar text)
language sql stable security invoker set search_path = public as $$
  select p.id, p.autor, p.grupo_id, g.nome, p.legenda, p.midia_tipo, p.midia_path, p.criado_em,
    (select count(*) from curtidas c where c.post_id = p.id),
    (select count(*) from comentarios c where c.post_id = p.id),
    exists (select 1 from curtidas c where c.post_id = p.id and c.usuario_id = auth.uid()),
    pf.nome, pf.usuario, pf.avatar_url
  from posts p
  join perfis pf on pf.id = p.autor
  left join grupos g on g.id = p.grupo_id
  where (p_antes is null or p.criado_em < p_antes)
    and case
      when p_grupo is not null then p.grupo_id = p_grupo
      when p_autor is not null then p.autor = p_autor and p.grupo_id is null
      else (p.grupo_id is null and (p.autor = auth.uid() or p.autor in (select seguido from seguidores where seguidor = auth.uid())))
        or p.grupo_id in (select grupo_id from grupo_membros where usuario_id = auth.uid())
    end
  order by p.criado_em desc
  limit least(greatest(p_limite, 1), 50);
$$;

-- ============ RPC: lista de conversas com última mensagem e não lidas ============
create or replace function public.minhas_conversas()
returns table (id uuid, tipo text, grupo_id uuid, grupo_nome text, grupo_capa text, outro_id uuid, outro_nome text, outro_usuario text, outro_avatar text,
  ultima_texto text, ultima_midia text, ultima_autor uuid, ultima_em timestamptz, nao_lidas bigint)
language sql stable security invoker set search_path = public as $$
  select c.id, c.tipo, c.grupo_id, g.nome, g.capa_url, o.id, o.nome, o.usuario, o.avatar_url,
    m.texto, m.midia_tipo, m.autor, coalesce(m.criado_em, c.ultima_em),
    (select count(*) from mensagens x where x.conversa_id = c.id and x.autor <> auth.uid() and x.criado_em > eu.lida_em)
  from conversa_membros eu
  join conversas c on c.id = eu.conversa_id
  left join grupos g on g.id = c.grupo_id
  left join lateral (select p.* from conversa_membros cm join perfis p on p.id = cm.usuario_id
                     where c.tipo = 'direta' and cm.conversa_id = c.id and cm.usuario_id <> auth.uid() limit 1) o on true
  left join lateral (select * from mensagens mm where mm.conversa_id = c.id order by mm.criado_em desc limit 1) m on true
  where eu.usuario_id = auth.uid()
    and (c.tipo = 'grupo' or m.id is not null)
  order by coalesce(m.criado_em, c.ultima_em) desc;
$$;

grant execute on function public.abrir_conversa_direta(uuid), public.feed(timestamptz, int, uuid, uuid), public.minhas_conversas() to authenticated;
revoke execute on function public.abrir_conversa_direta(uuid), public.feed(timestamptz, int, uuid, uuid), public.minhas_conversas() from anon, public;

-- ============ Realtime: mensagens e notificações chegam na hora ============
do $$ declare t text; begin
  foreach t in array array['mensagens', 'notificacoes', 'conversa_membros'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;
