-- Clareira — configuração completa do banco (gerado por: npm run banco:setup)
-- Como usar: Supabase → SQL Editor → New query → cole TUDO isto → Run. Rode só uma vez, em um projeto novo.

-- ===================== 20261128000001_esquema_inicial.sql =====================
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

-- ===================== 20261128000002_storage.sql =====================
-- Clareira · migração 2: arquivos (fotos, vídeos e áudios) no Supabase Storage
-- avatares e posts: leitura pública (link difícil de adivinhar); cada pessoa só grava na própria pasta (<id>/...)
-- mensagens: privado; só participantes da conversa leem e enviam (pasta <conversa_id>/...)

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('avatares', 'avatares', true, 5242880, array['image/jpeg', 'image/png', 'image/webp']),
  ('posts', 'posts', true, 52428800, array['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'video/mp4', 'video/webm', 'video/quicktime', 'audio/webm', 'audio/ogg', 'audio/mpeg', 'audio/mp4', 'audio/aac', 'audio/wav']),
  ('mensagens', 'mensagens', false, 26214400, array['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'video/mp4', 'video/webm', 'video/quicktime', 'audio/webm', 'audio/ogg', 'audio/mpeg', 'audio/mp4', 'audio/aac', 'audio/wav'])
on conflict (id) do nothing;

drop policy if exists "avatar: dono grava" on storage.objects;
create policy "avatar: dono grava" on storage.objects for insert to authenticated
  with check (bucket_id = 'avatares' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "avatar: dono troca" on storage.objects;
create policy "avatar: dono troca" on storage.objects for update to authenticated
  using (bucket_id = 'avatares' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "avatar: dono apaga" on storage.objects;
create policy "avatar: dono apaga" on storage.objects for delete to authenticated
  using (bucket_id = 'avatares' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "post: dono grava" on storage.objects;
create policy "post: dono grava" on storage.objects for insert to authenticated
  with check (bucket_id = 'posts' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "post: dono apaga" on storage.objects;
create policy "post: dono apaga" on storage.objects for delete to authenticated
  using (bucket_id = 'posts' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "mensagem: participante lê" on storage.objects;
create policy "mensagem: participante lê" on storage.objects for select to authenticated
  using (bucket_id = 'mensagens' and public.eh_membro_conversa(((storage.foldername(name))[1])::uuid));
drop policy if exists "mensagem: participante envia" on storage.objects;
create policy "mensagem: participante envia" on storage.objects for insert to authenticated
  with check (bucket_id = 'mensagens' and public.eh_membro_conversa(((storage.foldername(name))[1])::uuid));

-- ===================== 20261128000003_seguranca_e_claroes.sql =====================
-- Clareira · migração 3: denúncias, bloqueio, silenciar, moderação, ferramentas de admin de grupo e Clarões (24 h)
-- Idempotente: pode rodar de novo sem estragar nada.

-- ============ COLUNAS NOVAS ============
alter table public.perfis add column if not exists moderador boolean not null default false;   -- só o dono do projeto liga (SQL Editor)
alter table public.perfis add column if not exists suspenso boolean not null default false;    -- conta suspensa pela moderação
alter table public.posts add column if not exists oculto boolean not null default false;
alter table public.comentarios add column if not exists oculto boolean not null default false;
alter table public.mensagens add column if not exists oculto boolean not null default false;

-- ============ BLOQUEIO E SILENCIAR ============
create table if not exists public.bloqueios (
  bloqueador uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  bloqueado uuid not null references public.perfis(id) on delete cascade,
  criado_em timestamptz not null default now(),
  primary key (bloqueador, bloqueado),
  check (bloqueador <> bloqueado)
);
create index if not exists bloqueios_bloqueado_idx on public.bloqueios (bloqueado);
create table if not exists public.silenciados (
  quem uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  silenciado uuid not null references public.perfis(id) on delete cascade,
  criado_em timestamptz not null default now(),
  primary key (quem, silenciado),
  check (quem <> silenciado)
);

-- ============ DENÚNCIAS ============
create table if not exists public.denuncias (
  id uuid primary key default gen_random_uuid(),
  denunciante uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  alvo_tipo text not null check (alvo_tipo in ('post', 'comentario', 'mensagem', 'perfil', 'clarao')),
  alvo_id uuid not null,
  alvo_autor uuid references public.perfis(id) on delete cascade,
  motivo text not null check (motivo in ('spam', 'assedio', 'odio', 'nudez', 'violencia', 'falso', 'outro')),
  detalhe text not null default '' check (char_length(detalhe) <= 500),
  trecho text not null default '',          -- cópia do texto denunciado (a moderação vê mesmo se apagarem)
  midia_tipo text,
  midia_path text,
  status text not null default 'aberta' check (status in ('aberta', 'resolvida', 'descartada')),
  acao text,
  resolvida_por uuid references public.perfis(id) on delete set null,
  resolvida_em timestamptz,
  criado_em timestamptz not null default now(),
  unique (denunciante, alvo_tipo, alvo_id)
);
create index if not exists denuncias_status_criado_em_idx on public.denuncias (status, criado_em desc);

-- ============ CLARÕES (somem em 24 h) ============
create table if not exists public.claroes (
  id uuid primary key default gen_random_uuid(),
  autor uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  midia_tipo text not null check (midia_tipo in ('foto', 'video', 'audio')),
  midia_path text not null,
  legenda text not null default '' check (char_length(legenda) <= 200),
  criado_em timestamptz not null default now(),
  expira_em timestamptz not null default now() + interval '24 hours',
  oculto boolean not null default false,
  check (expira_em <= criado_em + interval '24 hours')
);
create index if not exists claroes_autor_expira_em_idx on public.claroes (autor, expira_em);
create table if not exists public.clarao_vistas (
  clarao_id uuid not null references public.claroes(id) on delete cascade,
  usuario_id uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  visto_em timestamptz not null default now(),
  primary key (clarao_id, usuario_id)
);

-- ============ FUNÇÕES AUXILIARES ============
create or replace function public.eh_moderador() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select moderador and not suspenso from perfis where id = auth.uid()), false);
$$;
create or replace function public.estou_suspenso() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select suspenso from perfis where id = auth.uid()), false);
$$;
-- há bloqueio entre mim e a outra pessoa (em qualquer direção)
create or replace function public.bloqueio_entre(outro uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from bloqueios where (bloqueador = auth.uid() and bloqueado = outro) or (bloqueador = outro and bloqueado = auth.uid()));
$$;
create or replace function public.me_bloqueou(outro uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from bloqueios where bloqueador = outro and bloqueado = auth.uid());
$$;
create or replace function public.eu_bloqueei(outro uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from bloqueios where bloqueador = auth.uid() and bloqueado = outro);
$$;
create or replace function public.silenciei(outro uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from silenciados where quem = auth.uid() and silenciado = outro);
$$;
create or replace function public.autor_post(p uuid) returns uuid
language sql stable security definer set search_path = public as $$ select autor from posts where id = p; $$;
create or replace function public.dono_grupo(g uuid) returns uuid
language sql stable security definer set search_path = public as $$ select dono from grupos where id = g; $$;
-- pode ver o post: grupo visível, não oculto e sem bloqueio (autor e moderação sempre veem)
create or replace function public.pode_ver_post(p uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from posts where id = p and (grupo_id is null or public.grupo_visivel(grupo_id))
    and (autor = auth.uid() or public.eh_moderador() or (not oculto and not public.bloqueio_entre(autor))));
$$;
-- dono do post, admin do grupo do post ou moderação
create or replace function public.pode_moderar_post(p uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.eh_moderador() or exists (select 1 from posts where id = p and (autor = auth.uid() or (grupo_id is not null and public.eh_admin_grupo(grupo_id))));
$$;
-- conversa 1:1 com alguém bloqueado não aceita mensagem nova
create or replace function public.pode_enviar(c uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.eh_membro_conversa(c) and not public.estou_suspenso() and not exists (
    select 1 from conversas cv join conversa_membros cm on cm.conversa_id = cv.id
    where cv.id = c and cv.tipo = 'direta' and cm.usuario_id <> auth.uid() and public.bloqueio_entre(cm.usuario_id));
$$;
create or replace function public.pode_ver_clarao(c uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from claroes k where k.id = c and (k.autor = auth.uid() or public.eh_moderador() or (
    k.expira_em > now() and not k.oculto and not public.bloqueio_entre(k.autor)
    and exists (select 1 from seguidores s where s.seguidor = auth.uid() and s.seguido = k.autor))));
$$;
create or replace function public.dono_clarao(c uuid) returns uuid
language sql stable security definer set search_path = public as $$ select autor from claroes where id = c; $$;

-- ============ GATILHOS ============
-- bloquear desfaz o seguir nos dois sentidos
create or replace function public.ao_bloquear() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  delete from seguidores where (seguidor = new.bloqueador and seguido = new.bloqueado) or (seguidor = new.bloqueado and seguido = new.bloqueador);
  return new;
end $$;
drop trigger if exists bloqueio_criado on public.bloqueios;
create trigger bloqueio_criado after insert on public.bloqueios for each row execute function public.ao_bloquear();

-- denúncia: confere se quem denuncia vê o conteúdo e guarda uma cópia para a moderação
create or replace function public.ao_denunciar() returns trigger
language plpgsql security definer set search_path = public as $$
declare r record;
begin
  new.denunciante := auth.uid(); new.status := 'aberta'; new.acao := null; new.resolvida_por := null; new.resolvida_em := null;
  if new.alvo_tipo = 'post' then
    select autor, legenda as t, midia_tipo, midia_path into r from posts where id = new.alvo_id and public.pode_ver_post(id);
  elsif new.alvo_tipo = 'comentario' then
    select autor, texto as t, null::text as midia_tipo, null::text as midia_path into r from comentarios where id = new.alvo_id and public.pode_ver_post(post_id);
  elsif new.alvo_tipo = 'mensagem' then
    select autor, texto as t, midia_tipo, midia_path into r from mensagens where id = new.alvo_id and public.eh_membro_conversa(conversa_id);
  elsif new.alvo_tipo = 'perfil' then
    select id as autor, nome || ' (@' || usuario || ') ' || bio as t, case when avatar_url is null then null else 'foto' end as midia_tipo, avatar_url as midia_path into r
      from perfis where id = new.alvo_id and not public.me_bloqueou(id);
  elsif new.alvo_tipo = 'clarao' then
    select autor, legenda as t, midia_tipo, midia_path into r from claroes where id = new.alvo_id and public.pode_ver_clarao(id);
  end if;
  if r.autor is null then raise exception 'Conteúdo não encontrado.' using errcode = '42501'; end if;
  if r.autor = auth.uid() then raise exception 'Você não pode denunciar o seu próprio conteúdo.' using errcode = '42501'; end if;
  new.alvo_autor := r.autor; new.trecho := left(coalesce(r.t, ''), 1000); new.midia_tipo := r.midia_tipo; new.midia_path := r.midia_path;
  return new;
end $$;
drop trigger if exists denuncia_criada on public.denuncias;
create trigger denuncia_criada before insert on public.denuncias for each row execute function public.ao_denunciar();

-- notificações: ninguém é avisado por quem bloqueou ou foi bloqueado
create or replace function public.notificar() returns trigger
language plpgsql security definer set search_path = public as $$
declare dono uuid; ator uuid; t text; p uuid; g uuid;
begin
  if tg_table_name = 'curtidas' then select autor into dono from posts where id = new.post_id; ator := new.usuario_id; t := 'curtida'; p := new.post_id;
  elsif tg_table_name = 'comentarios' then select autor into dono from posts where id = new.post_id; ator := new.autor; t := 'comentario'; p := new.post_id;
  elsif tg_table_name = 'seguidores' then dono := new.seguido; ator := new.seguidor; t := 'seguiu';
  elsif tg_table_name = 'grupo_membros' then select gg.dono into dono from grupos gg where gg.id = new.grupo_id; ator := new.usuario_id; t := 'grupo'; g := new.grupo_id;
  end if;
  if dono is null or dono = ator or exists (select 1 from bloqueios where (bloqueador = dono and bloqueado = ator) or (bloqueador = ator and bloqueado = dono)) then return new; end if;
  insert into notificacoes (usuario_id, ator, tipo, post_id, grupo_id) values (dono, ator, t, p, g);
  return new;
end $$;

-- ============ RLS ============
alter table public.bloqueios enable row level security;
alter table public.silenciados enable row level security;
alter table public.denuncias enable row level security;
alter table public.claroes enable row level security;
alter table public.clarao_vistas enable row level security;

-- perfis: quem me bloqueou some para mim; conta suspensa some para todos (menos ela mesma e a moderação)
drop policy if exists perfis_ver on public.perfis;
create policy perfis_ver on public.perfis for select to authenticated using (
  id = auth.uid() or public.eh_moderador() or (not suspenso and not public.me_bloqueou(id)));

-- seguir: não dá para seguir com bloqueio
drop policy if exists seg_seguir on public.seguidores;
create policy seg_seguir on public.seguidores for insert to authenticated with check (seguidor = auth.uid() and not public.bloqueio_entre(seguido));
drop policy if exists seg_deixar on public.seguidores;
create policy seg_deixar on public.seguidores for delete to authenticated using (seguidor = auth.uid() or seguido = auth.uid());   -- dá para remover um seguidor

-- membros: admin remove e promove (menos o dono do grupo)
drop policy if exists gm_sair on public.grupo_membros;
create policy gm_sair on public.grupo_membros for delete to authenticated using (
  usuario_id = auth.uid() or (public.eh_admin_grupo(grupo_id) and usuario_id <> public.dono_grupo(grupo_id)));
drop policy if exists gm_papel on public.grupo_membros;
create policy gm_papel on public.grupo_membros for update to authenticated
  using (public.eh_admin_grupo(grupo_id) and usuario_id <> public.dono_grupo(grupo_id))
  with check (public.eh_admin_grupo(grupo_id) and usuario_id <> public.dono_grupo(grupo_id));
revoke update on public.grupo_membros from authenticated;
grant update (papel) on public.grupo_membros to authenticated;

-- posts
drop policy if exists posts_ver on public.posts;
create policy posts_ver on public.posts for select to authenticated using (
  public.eh_moderador() or ((grupo_id is null or public.grupo_visivel(grupo_id)) and (autor = auth.uid() or (not oculto and not public.bloqueio_entre(autor)))));
drop policy if exists posts_criar on public.posts;
create policy posts_criar on public.posts for insert to authenticated with check (
  autor = auth.uid() and not public.estou_suspenso() and (grupo_id is null or public.eh_membro_grupo(grupo_id)) and oculto = false);
drop policy if exists posts_apagar on public.posts;
create policy posts_apagar on public.posts for delete to authenticated using (
  autor = auth.uid() or public.eh_moderador() or (grupo_id is not null and public.eh_admin_grupo(grupo_id)));

-- curtidas e comentários
drop policy if exists cur_dar on public.curtidas;
create policy cur_dar on public.curtidas for insert to authenticated with check (
  usuario_id = auth.uid() and public.pode_ver_post(post_id) and not public.bloqueio_entre(public.autor_post(post_id)));
drop policy if exists com_ver on public.comentarios;
create policy com_ver on public.comentarios for select to authenticated using (
  public.pode_ver_post(post_id) and (autor = auth.uid() or public.eh_moderador() or (not oculto and not public.bloqueio_entre(autor))));
drop policy if exists com_criar on public.comentarios;
create policy com_criar on public.comentarios for insert to authenticated with check (
  autor = auth.uid() and not public.estou_suspenso() and oculto = false and public.pode_ver_post(post_id) and not public.bloqueio_entre(public.autor_post(post_id)));
drop policy if exists com_apagar on public.comentarios;
create policy com_apagar on public.comentarios for delete to authenticated using (autor = auth.uid() or public.pode_moderar_post(post_id));

-- mensagens: some o que a moderação ocultou e o que vem de quem eu bloqueei
drop policy if exists msg_ver on public.mensagens;
create policy msg_ver on public.mensagens for select to authenticated using (
  public.eh_membro_conversa(conversa_id) and (autor = auth.uid() or (not oculto and not public.eu_bloqueei(autor))));
drop policy if exists msg_enviar on public.mensagens;
create policy msg_enviar on public.mensagens for insert to authenticated with check (autor = auth.uid() and oculto = false and public.pode_enviar(conversa_id));

-- bloqueio e silenciar: cada um cuida dos seus
drop policy if exists bloq_ver on public.bloqueios;
create policy bloq_ver on public.bloqueios for select to authenticated using (bloqueador = auth.uid());
drop policy if exists bloq_criar on public.bloqueios;
create policy bloq_criar on public.bloqueios for insert to authenticated with check (bloqueador = auth.uid());
drop policy if exists bloq_tirar on public.bloqueios;
create policy bloq_tirar on public.bloqueios for delete to authenticated using (bloqueador = auth.uid());
drop policy if exists sil_ver on public.silenciados;
create policy sil_ver on public.silenciados for select to authenticated using (quem = auth.uid());
drop policy if exists sil_criar on public.silenciados;
create policy sil_criar on public.silenciados for insert to authenticated with check (quem = auth.uid());
drop policy if exists sil_tirar on public.silenciados;
create policy sil_tirar on public.silenciados for delete to authenticated using (quem = auth.uid());

-- denúncias: quem denuncia vê as suas; a moderação vê todas; ninguém altera direto (só pela função moderar)
drop policy if exists den_ver on public.denuncias;
create policy den_ver on public.denuncias for select to authenticated using (denunciante = auth.uid() or public.eh_moderador());
drop policy if exists den_criar on public.denuncias;
create policy den_criar on public.denuncias for insert to authenticated with check (denunciante = auth.uid());
revoke update, delete on public.denuncias from authenticated;

-- clarões: quem me segue vê por 24 h; vistas só para mim e para o dono do clarão
drop policy if exists cla_ver on public.claroes;
-- (regras escritas direto na linha: assim o INSERT ... RETURNING do próprio autor funciona)
create policy cla_ver on public.claroes for select to authenticated using (
  autor = auth.uid() or public.eh_moderador() or (
    expira_em > now() and not oculto and not public.bloqueio_entre(autor)
    and exists (select 1 from public.seguidores s where s.seguidor = auth.uid() and s.seguido = claroes.autor)));
drop policy if exists cla_criar on public.claroes;
create policy cla_criar on public.claroes for insert to authenticated with check (autor = auth.uid() and not public.estou_suspenso());
drop policy if exists cla_apagar on public.claroes;
create policy cla_apagar on public.claroes for delete to authenticated using (autor = auth.uid() or public.eh_moderador());
revoke insert, update on public.claroes from authenticated;
grant insert (midia_tipo, midia_path, legenda) on public.claroes to authenticated;
drop policy if exists vis_ver on public.clarao_vistas;
create policy vis_ver on public.clarao_vistas for select to authenticated using (usuario_id = auth.uid() or public.dono_clarao(clarao_id) = auth.uid());
drop policy if exists vis_marcar on public.clarao_vistas;
create policy vis_marcar on public.clarao_vistas for insert to authenticated with check (usuario_id = auth.uid() and public.pode_ver_clarao(clarao_id));
revoke update on public.clarao_vistas from authenticated;

revoke all on public.bloqueios, public.silenciados, public.denuncias, public.claroes, public.clarao_vistas from anon;

-- ============ RPCs ATUALIZADAS (mesma assinatura) ============
create or replace function public.abrir_conversa_direta(outro uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare eu uuid := auth.uid(); k text; c uuid;
begin
  if eu is null then raise exception 'não autenticado'; end if;
  if outro = eu or not exists (select 1 from perfis where id = outro) then raise exception 'pessoa inválida'; end if;
  if public.bloqueio_entre(outro) then raise exception 'Não é possível conversar com essa pessoa.' using errcode = '42501'; end if;
  k := least(eu::text, outro::text) || ':' || greatest(eu::text, outro::text);
  select id into c from conversas where chave_direta = k;
  if c is null then
    insert into conversas (tipo, chave_direta) values ('direta', k) returning id into c;
    insert into conversa_membros (conversa_id, usuario_id) values (c, eu), (c, outro);
  end if;
  return c;
end $$;

-- feed: o RLS já esconde bloqueados e ocultos; aqui some também quem eu silenciei
drop function if exists public.feed(timestamptz, int, uuid, uuid);
create or replace function public.feed(p_antes timestamptz default null, p_limite int default 20, p_autor uuid default null, p_grupo uuid default null)
returns table (id uuid, autor uuid, grupo_id uuid, grupo_nome text, legenda text, midia_tipo text, midia_path text, criado_em timestamptz,
  curtidas bigint, comentarios bigint, curti boolean, autor_nome text, autor_usuario text, autor_avatar text, oculto boolean)
language sql stable security invoker set search_path = public as $$
  select p.id, p.autor, p.grupo_id, g.nome, p.legenda, p.midia_tipo, p.midia_path, p.criado_em,
    (select count(*) from curtidas c where c.post_id = p.id),
    (select count(*) from comentarios c where c.post_id = p.id),
    exists (select 1 from curtidas c where c.post_id = p.id and c.usuario_id = auth.uid()),
    pf.nome, pf.usuario, pf.avatar_url, p.oculto
  from posts p
  join perfis pf on pf.id = p.autor
  left join grupos g on g.id = p.grupo_id
  where (p_antes is null or p.criado_em < p_antes)
    and (p.autor = auth.uid() or not p.oculto)
    and case
      when p_grupo is not null then p.grupo_id = p_grupo
      when p_autor is not null then p.autor = p_autor and p.grupo_id is null
      else ((p.grupo_id is null and (p.autor = auth.uid() or p.autor in (select seguido from seguidores where seguidor = auth.uid())))
        or p.grupo_id in (select grupo_id from grupo_membros where usuario_id = auth.uid()))
        and not public.silenciei(p.autor)
    end
  order by p.criado_em desc
  limit least(greatest(p_limite, 1), 50);
$$;

-- conversas: some a conversa 1:1 com quem tem bloqueio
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
    and (c.tipo = 'grupo' or (m.id is not null and o.id is not null and not public.bloqueio_entre(o.id)))
  order by coalesce(m.criado_em, c.ultima_em) desc;
$$;

-- ============ RPC: moderação ============
-- acao: 'ocultar' (some para todos), 'restaurar', 'descartar' (denúncia sem fundamento), 'suspender' (conta)
create or replace function public.moderar(p_denuncia uuid, p_acao text) returns void
language plpgsql security definer set search_path = public as $$
declare d denuncias;
begin
  if not public.eh_moderador() then raise exception 'Só a moderação pode fazer isso.' using errcode = '42501'; end if;
  select * into d from denuncias where id = p_denuncia; if d.id is null then raise exception 'Denúncia não encontrada.'; end if;
  if p_acao in ('ocultar', 'restaurar') then
    if d.alvo_tipo = 'post' then update posts set oculto = (p_acao = 'ocultar') where id = d.alvo_id;
    elsif d.alvo_tipo = 'comentario' then update comentarios set oculto = (p_acao = 'ocultar') where id = d.alvo_id;
    elsif d.alvo_tipo = 'mensagem' then update mensagens set oculto = (p_acao = 'ocultar') where id = d.alvo_id;
    elsif d.alvo_tipo = 'clarao' then update claroes set oculto = (p_acao = 'ocultar') where id = d.alvo_id;
    elsif d.alvo_tipo = 'perfil' then update perfis set suspenso = (p_acao = 'ocultar') where id = d.alvo_id;
    end if;
  elsif p_acao = 'suspender' then update perfis set suspenso = true where id = d.alvo_autor;
  elsif p_acao <> 'descartar' then raise exception 'Ação inválida.';
  end if;
  update denuncias set status = case when p_acao = 'descartar' then 'descartada' else 'resolvida' end, acao = p_acao, resolvida_por = auth.uid(), resolvida_em = now()
    where alvo_tipo = d.alvo_tipo and alvo_id = d.alvo_id and (status = 'aberta' or id = d.id);
end $$;

-- limpeza: apaga clarões vencidos há mais de 1 dia (rode quando quiser ou agende com pg_cron); devolve os arquivos para apagar do Storage
create or replace function public.limpar_claroes_expirados() returns setof text
language sql security definer set search_path = public as $$
  delete from claroes where expira_em < now() - interval '1 day' returning midia_path;
$$;

grant execute on function public.moderar(uuid, text), public.feed(timestamptz, int, uuid, uuid) to authenticated;
revoke execute on function public.feed(timestamptz, int, uuid, uuid) from anon, public;
revoke execute on function public.moderar(uuid, text), public.limpar_claroes_expirados() from anon, public;
revoke execute on function public.limpar_claroes_expirados() from authenticated;

-- moderação lê as fotos/áudios de mensagens denunciadas
drop policy if exists "mensagem: moderação lê denunciada" on storage.objects;
create policy "mensagem: moderação lê denunciada" on storage.objects for select to authenticated
  using (bucket_id = 'mensagens' and public.eh_moderador() and exists (select 1 from public.denuncias d where d.alvo_tipo = 'mensagem' and d.midia_path = name));

-- ===================== 20261129000004_lampejos.sql =====================
-- Clareira · migração 4: Lampejos (vídeos curtos em tela cheia), visualizações e posts salvos.
-- Pode rodar de novo sem problema (idempotente).

-- ============ COLUNAS ============
alter table public.posts add column if not exists lampejo boolean not null default false;
alter table public.posts add column if not exists duracao numeric(5,1);
alter table public.posts add column if not exists vistas integer not null default 0;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'posts_lampejo_check') then
    alter table public.posts add constraint posts_lampejo_check
      check (not lampejo or (midia_tipo = 'video' and (duracao is null or duracao <= 61)));
  end if;
end $$;
create index if not exists posts_lampejo_idx on public.posts (criado_em desc) where lampejo;

-- quem pode inserir o quê em posts (vistas, oculto e criado_em ficam com o servidor)
revoke insert on public.posts from authenticated;
grant insert (autor, legenda, grupo_id, midia_tipo, midia_path, lampejo, duracao) on public.posts to authenticated;

-- ============ TABELAS ============
create table if not exists public.post_vistas (
  post_id uuid not null references public.posts(id) on delete cascade,
  usuario_id uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  visto_em timestamptz not null default now(),
  primary key (post_id, usuario_id)
);
create table if not exists public.salvos (
  usuario_id uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  post_id uuid not null references public.posts(id) on delete cascade,
  criado_em timestamptz not null default now(),
  primary key (usuario_id, post_id)
);
alter table public.post_vistas enable row level security;
alter table public.salvos enable row level security;

-- ============ GATILHO: contar visualização ============
create or replace function public.ao_ver_post() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update posts set vistas = vistas + 1 where id = new.post_id and autor <> new.usuario_id;
  return new;
end $$;
drop trigger if exists ao_ver_post on public.post_vistas;
create trigger ao_ver_post after insert on public.post_vistas for each row execute function public.ao_ver_post();

-- ============ RLS ============
drop policy if exists pv_ver on public.post_vistas;
create policy pv_ver on public.post_vistas for select to authenticated using (usuario_id = auth.uid());
drop policy if exists pv_marcar on public.post_vistas;
create policy pv_marcar on public.post_vistas for insert to authenticated
  with check (usuario_id = auth.uid() and public.pode_ver_post(post_id) and not public.estou_suspenso());
revoke update, delete on public.post_vistas from authenticated;

drop policy if exists sal_ver on public.salvos;
create policy sal_ver on public.salvos for select to authenticated using (usuario_id = auth.uid());
drop policy if exists sal_salvar on public.salvos;
create policy sal_salvar on public.salvos for insert to authenticated with check (usuario_id = auth.uid() and public.pode_ver_post(post_id));
drop policy if exists sal_tirar on public.salvos;
create policy sal_tirar on public.salvos for delete to authenticated using (usuario_id = auth.uid());
revoke update on public.salvos from authenticated;
revoke all on public.post_vistas, public.salvos from anon;

-- ============ RPC: feed de Lampejos ============
-- Respeita as regras de posts (bloqueio, oculto, suspensão, grupos fechados) porque roda como quem chama.
drop function if exists public.lampejos(timestamptz, int, uuid);
create or replace function public.lampejos(p_antes timestamptz default null, p_limite int default 10, p_autor uuid default null)
returns table (id uuid, autor uuid, legenda text, midia_path text, duracao numeric, criado_em timestamptz,
  curtidas bigint, comentarios bigint, vistas integer, curti boolean, salvei boolean, sigo boolean,
  autor_nome text, autor_usuario text, autor_avatar text, oculto boolean)
language sql stable security invoker set search_path = public as $$
  select p.id, p.autor, p.legenda, p.midia_path, p.duracao, p.criado_em,
    (select count(*) from curtidas c where c.post_id = p.id),
    (select count(*) from comentarios c where c.post_id = p.id),
    p.vistas,
    exists (select 1 from curtidas c where c.post_id = p.id and c.usuario_id = auth.uid()),
    exists (select 1 from salvos s where s.post_id = p.id and s.usuario_id = auth.uid()),
    exists (select 1 from seguidores s where s.seguido = p.autor and s.seguidor = auth.uid()),
    pf.nome, pf.usuario, pf.avatar_url, p.oculto
  from posts p join perfis pf on pf.id = p.autor
  where p.lampejo and (p_antes is null or p.criado_em < p_antes)
    and (p.autor = auth.uid() or not p.oculto)
    and (p_autor is null or p.autor = p_autor)
    and (p_autor is not null or p.autor = auth.uid() or not public.silenciei(p.autor))
  order by p.criado_em desc
  limit least(greatest(p_limite, 1), 30);
$$;
revoke all on function public.lampejos(timestamptz, int, uuid) from public, anon;
grant execute on function public.lampejos(timestamptz, int, uuid) to authenticated;

-- ===================== 20261129000005_perfil_encontros.sql =====================
-- Clareira · migração 5: perfil completo (local, site, WhatsApp, nota 24 h, conta privada com pedidos para seguir),
-- dados privados (nascimento, gênero, preferências), destaques, Encontros (agenda), várias fotos por post, repostar,
-- marcar pessoas, visitas ao perfil (painel), pedido de revisão de conta suspensa, inscrições de push e excluir conta.
-- Idempotente: pode rodar de novo sem estragar nada.

-- ============ PERFIL: colunas públicas ============
alter table public.perfis add column if not exists localizacao text not null default '';
alter table public.perfis add column if not exists site text not null default '';
alter table public.perfis add column if not exists whatsapp text not null default '';
alter table public.perfis add column if not exists privado boolean not null default false;
alter table public.perfis add column if not exists nota text not null default '';
alter table public.perfis add column if not exists nota_em timestamptz;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'perfis_extra_check') then
    alter table public.perfis add constraint perfis_extra_check check (char_length(localizacao) <= 60 and char_length(site) <= 200
      and whatsapp ~ '^([0-9]{10,15})?$' and char_length(nota) <= 60);
  end if;
end $$;
revoke update on public.perfis from authenticated;
grant update (usuario, nome, bio, avatar_url, localizacao, site, whatsapp, privado, nota) on public.perfis to authenticated;

-- a nota (balãozinho acima da foto) vale por 24 h: o horário é do servidor
create or replace function public.ao_mudar_perfil() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.nota is distinct from old.nota then new.nota_em := case when new.nota = '' then null else now() end; end if;
  -- deixou a conta pública: os pedidos pendentes viram seguidores
  if old.privado and not new.privado then
    insert into seguidores (seguidor, seguido) select solicitante, alvo from pedidos_seguir where alvo = new.id on conflict do nothing;
    delete from pedidos_seguir where alvo = new.id;
  end if;
  return new;
end $$;

-- ============ PERFIL: dados privados (só a própria pessoa vê) ============
create table if not exists public.perfis_privados (
  id uuid primary key default auth.uid() references public.perfis(id) on delete cascade,
  nascimento date check (nascimento is null or (nascimento <= current_date - interval '13 years' and nascimento >= date '1900-01-01')),
  genero text check (genero is null or genero in ('feminino', 'masculino', 'nao_binario', 'outro', 'prefiro_nao_dizer')),
  config jsonb not null default '{}'::jsonb,
  atualizado_em timestamptz not null default now()
);
alter table public.perfis_privados enable row level security;
drop policy if exists pp_ver on public.perfis_privados;
create policy pp_ver on public.perfis_privados for select to authenticated using (id = auth.uid());
drop policy if exists pp_criar on public.perfis_privados;
create policy pp_criar on public.perfis_privados for insert to authenticated with check (id = auth.uid());
drop policy if exists pp_editar on public.perfis_privados;
create policy pp_editar on public.perfis_privados for update to authenticated using (id = auth.uid()) with check (id = auth.uid());
revoke all on public.perfis_privados from anon;

-- preferência (config) de alguém, lida só por funções do servidor
create or replace function public.pref(u uuid, chave text, padrao text) returns text
language sql stable security definer set search_path = public as $$
  select coalesce((select config #>> string_to_array(chave, '.') from perfis_privados where id = u), padrao);
$$;

-- ============ CONTA PRIVADA ============
create table if not exists public.pedidos_seguir (
  solicitante uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  alvo uuid not null references public.perfis(id) on delete cascade,
  criado_em timestamptz not null default now(),
  primary key (solicitante, alvo),
  check (solicitante <> alvo)
);
create index if not exists pedidos_seguir_alvo_idx on public.pedidos_seguir (alvo);
alter table public.pedidos_seguir enable row level security;

create or replace function public.perfil_privado(u uuid) returns boolean
language sql stable security definer set search_path = public as $$ select coalesce((select privado from perfis where id = u), false); $$;
-- posso ver o conteúdo (posts, Lampejos, destaques) de alguém: conta pública, eu mesmo, quem segue, ou moderação
create or replace function public.pode_ver_autor(u uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select u = auth.uid() or public.eh_moderador() or not public.perfil_privado(u)
    or exists (select 1 from seguidores s where s.seguidor = auth.uid() and s.seguido = u);
$$;

drop trigger if exists perfil_mudou on public.perfis;
create trigger perfil_mudou before update on public.perfis for each row execute function public.ao_mudar_perfil();

drop policy if exists ped_ver on public.pedidos_seguir;
create policy ped_ver on public.pedidos_seguir for select to authenticated using (solicitante = auth.uid() or alvo = auth.uid());
drop policy if exists ped_criar on public.pedidos_seguir;
create policy ped_criar on public.pedidos_seguir for insert to authenticated with check (
  solicitante = auth.uid() and public.perfil_privado(alvo) and not public.bloqueio_entre(alvo) and not public.estou_suspenso());
drop policy if exists ped_tirar on public.pedidos_seguir;
create policy ped_tirar on public.pedidos_seguir for delete to authenticated using (solicitante = auth.uid() or alvo = auth.uid());
revoke update on public.pedidos_seguir from authenticated;
revoke all on public.pedidos_seguir from anon;

-- seguir direto só conta pública; conta privada passa pelo pedido
drop policy if exists seg_seguir on public.seguidores;
create policy seg_seguir on public.seguidores for insert to authenticated with check (
  seguidor = auth.uid() and not public.bloqueio_entre(seguido) and not public.perfil_privado(seguido));

create or replace function public.responder_pedido(p_solicitante uuid, p_aceitar boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from pedidos_seguir where solicitante = p_solicitante and alvo = auth.uid()) then
    raise exception 'Pedido não encontrado.' using errcode = '42501'; end if;
  delete from pedidos_seguir where solicitante = p_solicitante and alvo = auth.uid();
  if p_aceitar and not public.bloqueio_entre(p_solicitante) then
    insert into seguidores (seguidor, seguido) values (p_solicitante, auth.uid()) on conflict do nothing;
    insert into notificacoes (usuario_id, ator, tipo) values (p_solicitante, auth.uid(), 'aceitou');
  end if;
end $$;

-- posts: conta privada só para quem segue (posts de grupo seguem as regras do grupo)
create or replace function public.pode_ver_post(p uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from posts where id = p and (grupo_id is null or public.grupo_visivel(grupo_id))
    and (autor = auth.uid() or public.eh_moderador() or (not oculto and not public.bloqueio_entre(autor) and (grupo_id is not null or public.pode_ver_autor(autor)))));
$$;
drop policy if exists posts_ver on public.posts;
create policy posts_ver on public.posts for select to authenticated using (
  public.eh_moderador() or ((grupo_id is null or public.grupo_visivel(grupo_id)) and (autor = auth.uid()
    or (not oculto and not public.bloqueio_entre(autor) and (grupo_id is not null or public.pode_ver_autor(autor))))));

-- ============ VÁRIAS FOTOS POR POST (até 10) ============
alter table public.posts add column if not exists extras text[] not null default '{}';
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'posts_extras_check') then
    alter table public.posts add constraint posts_extras_check check (cardinality(extras) <= 9 and (cardinality(extras) = 0 or midia_tipo = 'foto'));
  end if;
end $$;
revoke insert on public.posts from authenticated;
grant insert (autor, legenda, grupo_id, midia_tipo, midia_path, lampejo, duracao, extras) on public.posts to authenticated;

-- ============ REPOSTAR E MARCAR PESSOAS ============
create table if not exists public.reposts (
  usuario_id uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  post_id uuid not null references public.posts(id) on delete cascade,
  criado_em timestamptz not null default now(),
  primary key (usuario_id, post_id)
);
create table if not exists public.marcacoes (
  post_id uuid not null references public.posts(id) on delete cascade,
  usuario_id uuid not null references public.perfis(id) on delete cascade,
  criado_em timestamptz not null default now(),
  primary key (post_id, usuario_id)
);
create index if not exists marcacoes_usuario_idx on public.marcacoes (usuario_id);
alter table public.reposts enable row level security;
alter table public.marcacoes enable row level security;
drop policy if exists rep_ver on public.reposts;
create policy rep_ver on public.reposts for select to authenticated using (public.pode_ver_post(post_id) and public.pode_ver_autor(usuario_id) and not public.bloqueio_entre(usuario_id));
drop policy if exists rep_criar on public.reposts;
create policy rep_criar on public.reposts for insert to authenticated with check (usuario_id = auth.uid() and public.pode_ver_post(post_id) and not public.estou_suspenso());
drop policy if exists rep_tirar on public.reposts;
create policy rep_tirar on public.reposts for delete to authenticated using (usuario_id = auth.uid());
drop policy if exists mar_ver on public.marcacoes;
create policy mar_ver on public.marcacoes for select to authenticated using (public.pode_ver_post(post_id));
drop policy if exists mar_criar on public.marcacoes;
create policy mar_criar on public.marcacoes for insert to authenticated with check (
  public.autor_post(post_id) = auth.uid() and usuario_id <> auth.uid() and not public.bloqueio_entre(usuario_id));
drop policy if exists mar_tirar on public.marcacoes;
create policy mar_tirar on public.marcacoes for delete to authenticated using (usuario_id = auth.uid() or public.autor_post(post_id) = auth.uid());
revoke update on public.reposts, public.marcacoes from authenticated;
revoke all on public.reposts, public.marcacoes from anon;

-- ============ VISITAS AO PERFIL (painel dos últimos 30 dias) ============
create table if not exists public.perfil_visitas (
  perfil_id uuid not null references public.perfis(id) on delete cascade,
  visitante uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  dia date not null default current_date,
  primary key (perfil_id, visitante, dia)
);
alter table public.perfil_visitas enable row level security;
drop policy if exists vis_registrar on public.perfil_visitas;
create policy vis_registrar on public.perfil_visitas for insert to authenticated with check (visitante = auth.uid() and perfil_id <> auth.uid() and dia = current_date);
revoke select, update, delete on public.perfil_visitas from authenticated;
revoke all on public.perfil_visitas from anon;
create or replace function public.painel() returns table (visitas_30d bigint, visitantes_30d bigint, alcance_30d bigint, curtidas_30d bigint)
language sql stable security definer set search_path = public as $$
  select (select count(*) from perfil_visitas where perfil_id = auth.uid() and dia > current_date - 30),
    (select count(distinct visitante) from perfil_visitas where perfil_id = auth.uid() and dia > current_date - 30),
    (select coalesce(sum(vistas), 0) from posts where autor = auth.uid() and criado_em > now() - interval '30 days'),
    (select count(*) from curtidas c join posts p on p.id = c.post_id where p.autor = auth.uid() and c.criado_em > now() - interval '30 days');
$$;

-- ============ DESTAQUES (Clarões guardados no perfil) ============
create table if not exists public.destaques (
  id uuid primary key default gen_random_uuid(),
  autor uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  titulo text not null check (char_length(trim(titulo)) between 1 and 30),
  criado_em timestamptz not null default now()
);
create table if not exists public.destaque_itens (
  id uuid primary key default gen_random_uuid(),
  destaque_id uuid not null references public.destaques(id) on delete cascade,
  autor uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  midia_tipo text not null check (midia_tipo in ('foto', 'video', 'audio')),
  midia_path text not null,
  legenda text not null default '' check (char_length(legenda) <= 200),
  criado_em timestamptz not null default now()
);
create index if not exists destaque_itens_destaque_idx on public.destaque_itens (destaque_id, criado_em);
alter table public.destaques enable row level security;
alter table public.destaque_itens enable row level security;
drop policy if exists des_ver on public.destaques;
create policy des_ver on public.destaques for select to authenticated using (autor = auth.uid() or (public.pode_ver_autor(autor) and not public.bloqueio_entre(autor)));
drop policy if exists des_criar on public.destaques;
create policy des_criar on public.destaques for insert to authenticated with check (autor = auth.uid() and not public.estou_suspenso());
drop policy if exists des_editar on public.destaques;
create policy des_editar on public.destaques for update to authenticated using (autor = auth.uid()) with check (autor = auth.uid());
drop policy if exists des_apagar on public.destaques;
create policy des_apagar on public.destaques for delete to authenticated using (autor = auth.uid() or public.eh_moderador());
revoke update on public.destaques from authenticated;
grant update (titulo) on public.destaques to authenticated;
drop policy if exists dei_ver on public.destaque_itens;
create policy dei_ver on public.destaque_itens for select to authenticated using (autor = auth.uid() or (public.pode_ver_autor(autor) and not public.bloqueio_entre(autor)));
drop policy if exists dei_criar on public.destaque_itens;
create policy dei_criar on public.destaque_itens for insert to authenticated with check (
  autor = auth.uid() and exists (select 1 from public.destaques d where d.id = destaque_id and d.autor = auth.uid()));
drop policy if exists dei_apagar on public.destaque_itens;
create policy dei_apagar on public.destaque_itens for delete to authenticated using (autor = auth.uid() or public.eh_moderador());
revoke update on public.destaque_itens from authenticated;
revoke all on public.destaques, public.destaque_itens from anon;

-- guarda um Clarão meu num destaque (novo ou existente); copia a mídia para não sumir em 24 h
create or replace function public.destacar_clarao(p_clarao uuid, p_destaque uuid default null, p_titulo text default null) returns uuid
language plpgsql security invoker set search_path = public as $$
declare c claroes; d uuid := p_destaque;
begin
  select * into c from claroes where id = p_clarao and autor = auth.uid();
  if c.id is null then raise exception 'Só dá para destacar os seus Clarões.' using errcode = '42501'; end if;
  if d is null then insert into destaques (autor, titulo) values (auth.uid(), coalesce(nullif(trim(p_titulo), ''), 'Destaques')) returning id into d; end if;
  insert into destaque_itens (destaque_id, autor, midia_tipo, midia_path, legenda) values (d, auth.uid(), c.midia_tipo, c.midia_path, c.legenda);
  return d;
end $$;

-- a limpeza de Clarões vencidos não devolve arquivos que estão em destaques
create or replace function public.limpar_claroes_expirados() returns setof text
language sql security definer set search_path = public as $$
  with apagados as (delete from claroes where expira_em < now() - interval '1 day' returning midia_path)
  select midia_path from apagados where midia_path not in (select midia_path from destaque_itens);
$$;

-- ============ ENCONTROS (agenda de eventos) ============
create table if not exists public.encontros (
  id uuid primary key default gen_random_uuid(),
  autor uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  grupo_id uuid references public.grupos(id) on delete cascade,
  titulo text not null check (char_length(trim(titulo)) between 3 and 80),
  descricao text not null default '' check (char_length(descricao) <= 1000),
  capa_path text,
  inicio timestamptz not null,
  fim timestamptz,
  local text not null default '' check (char_length(local) <= 120),
  cidade text not null default '' check (char_length(cidade) <= 60),
  link text not null default '' check (char_length(link) <= 300 and (link = '' or link ~* '^https?://')),
  cancelado boolean not null default false,
  criado_em timestamptz not null default now(),
  check (fim is null or fim >= inicio),
  check (local <> '' or link <> '')
);
create index if not exists encontros_inicio_idx on public.encontros (inicio);
create index if not exists encontros_grupo_idx on public.encontros (grupo_id, inicio);
create table if not exists public.encontro_presencas (
  encontro_id uuid not null references public.encontros(id) on delete cascade,
  usuario_id uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  resposta text not null check (resposta in ('vou', 'talvez')),
  lembrado_em timestamptz,
  criado_em timestamptz not null default now(),
  primary key (encontro_id, usuario_id)
);
create table if not exists public.encontro_comentarios (
  id uuid primary key default gen_random_uuid(),
  encontro_id uuid not null references public.encontros(id) on delete cascade,
  autor uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  texto text not null check (char_length(trim(texto)) between 1 and 1000),
  criado_em timestamptz not null default now()
);
create index if not exists encontro_comentarios_idx on public.encontro_comentarios (encontro_id, criado_em);
alter table public.encontros enable row level security;
alter table public.encontro_presencas enable row level security;
alter table public.encontro_comentarios enable row level security;

create or replace function public.pode_ver_encontro(e uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from encontros x join perfis p on p.id = x.autor where x.id = e
    and (x.autor = auth.uid() or public.eh_moderador() or (not p.suspenso and not public.bloqueio_entre(x.autor)
      and (case when x.grupo_id is not null then public.grupo_visivel(x.grupo_id) else public.pode_ver_autor(x.autor) end))));
$$;
create or replace function public.pode_editar_encontro(e uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.eh_moderador() or exists (select 1 from encontros x where x.id = e and (x.autor = auth.uid() or (x.grupo_id is not null and public.eh_admin_grupo(x.grupo_id))));
$$;
create or replace function public.autor_encontro(e uuid) returns uuid
language sql stable security definer set search_path = public as $$ select autor from encontros where id = e; $$;

drop policy if exists enc_ver on public.encontros;
-- (regra escrita na linha para o INSERT ... RETURNING do autor funcionar)
create policy enc_ver on public.encontros for select to authenticated using (autor = auth.uid() or public.pode_ver_encontro(id));
drop policy if exists enc_criar on public.encontros;
create policy enc_criar on public.encontros for insert to authenticated with check (
  autor = auth.uid() and not public.estou_suspenso() and (grupo_id is null or public.eh_membro_grupo(grupo_id)));
drop policy if exists enc_editar on public.encontros;
create policy enc_editar on public.encontros for update to authenticated using (public.pode_editar_encontro(id)) with check (public.pode_editar_encontro(id));
drop policy if exists enc_apagar on public.encontros;
create policy enc_apagar on public.encontros for delete to authenticated using (public.pode_editar_encontro(id));
revoke update on public.encontros from authenticated;
grant update (titulo, descricao, capa_path, inicio, fim, local, cidade, link, cancelado) on public.encontros to authenticated;

drop policy if exists pres_ver on public.encontro_presencas;
create policy pres_ver on public.encontro_presencas for select to authenticated using (public.pode_ver_encontro(encontro_id) and (usuario_id = auth.uid() or not public.bloqueio_entre(usuario_id)));
drop policy if exists pres_marcar on public.encontro_presencas;
create policy pres_marcar on public.encontro_presencas for insert to authenticated with check (usuario_id = auth.uid() and public.pode_ver_encontro(encontro_id) and not public.estou_suspenso());
drop policy if exists pres_mudar on public.encontro_presencas;
create policy pres_mudar on public.encontro_presencas for update to authenticated using (usuario_id = auth.uid()) with check (usuario_id = auth.uid() and public.pode_ver_encontro(encontro_id));
drop policy if exists pres_tirar on public.encontro_presencas;
create policy pres_tirar on public.encontro_presencas for delete to authenticated using (usuario_id = auth.uid());
revoke update on public.encontro_presencas from authenticated;
grant update (resposta) on public.encontro_presencas to authenticated;

drop policy if exists ecom_ver on public.encontro_comentarios;
create policy ecom_ver on public.encontro_comentarios for select to authenticated using (public.pode_ver_encontro(encontro_id) and (autor = auth.uid() or not public.bloqueio_entre(autor)));
drop policy if exists ecom_criar on public.encontro_comentarios;
create policy ecom_criar on public.encontro_comentarios for insert to authenticated with check (autor = auth.uid() and public.pode_ver_encontro(encontro_id) and not public.estou_suspenso());
drop policy if exists ecom_apagar on public.encontro_comentarios;
create policy ecom_apagar on public.encontro_comentarios for delete to authenticated using (autor = auth.uid() or public.pode_editar_encontro(encontro_id));
revoke update on public.encontro_comentarios from authenticated;
revoke all on public.encontros, public.encontro_presencas, public.encontro_comentarios from anon;

-- lista de encontros: 'proximos' (todos que vejo), 'vou' (onde respondi), 'meus' (que criei), 'grupo'; cidade opcional
drop function if exists public.encontros_lista(text, uuid, text, int);
create or replace function public.encontros_lista(p_filtro text default 'proximos', p_grupo uuid default null, p_cidade text default null, p_limite int default 30)
returns table (id uuid, autor uuid, grupo_id uuid, grupo_nome text, titulo text, descricao text, capa_path text, inicio timestamptz, fim timestamptz,
  local text, cidade text, link text, cancelado boolean, vou bigint, talvez bigint, minha text, autor_nome text, autor_usuario text, autor_avatar text)
language sql stable security invoker set search_path = public as $$
  select e.id, e.autor, e.grupo_id, g.nome, e.titulo, e.descricao, e.capa_path, e.inicio, e.fim, e.local, e.cidade, e.link, e.cancelado,
    (select count(*) from encontro_presencas x where x.encontro_id = e.id and x.resposta = 'vou'),
    (select count(*) from encontro_presencas x where x.encontro_id = e.id and x.resposta = 'talvez'),
    (select resposta from encontro_presencas x where x.encontro_id = e.id and x.usuario_id = auth.uid()),
    p.nome, p.usuario, p.avatar_url
  from encontros e join perfis p on p.id = e.autor left join grupos g on g.id = e.grupo_id
  where coalesce(e.fim, e.inicio) > now() - interval '6 hours'
    and case p_filtro
      when 'vou' then exists (select 1 from encontro_presencas x where x.encontro_id = e.id and x.usuario_id = auth.uid())
      when 'meus' then e.autor = auth.uid()
      when 'grupo' then e.grupo_id = p_grupo
      else true end
    and (p_cidade is null or p_cidade = '' or e.cidade ilike p_cidade or e.local ilike '%' || p_cidade || '%')
  order by e.inicio
  limit least(greatest(p_limite, 1), 60);
$$;

-- lembretes: quem respondeu Vou/Talvez recebe um aviso nas 24 h antes (chamado pelo app ao abrir; pode ir pro pg_cron também)
create or replace function public.lembrar_meus_encontros() returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  with alvo as (
    update encontro_presencas x set lembrado_em = now() from encontros e
    where x.encontro_id = e.id and x.usuario_id = auth.uid() and x.lembrado_em is null and not e.cancelado
      and e.inicio between now() and now() + interval '24 hours'
    returning x.usuario_id, e.autor, e.id)
  insert into notificacoes (usuario_id, ator, tipo, encontro_id) select usuario_id, autor, 'lembrete', id from alvo;
  get diagnostics n = row_count; return n;
end $$;

-- ============ PEDIDO DE REVISÃO (conta suspensa) ============
create table if not exists public.revisoes (
  id uuid primary key default gen_random_uuid(),
  usuario_id uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  texto text not null check (char_length(trim(texto)) between 10 and 1000),
  status text not null default 'aberta' check (status in ('aberta', 'aceita', 'negada')),
  resposta text not null default '' check (char_length(resposta) <= 500),
  resolvida_por uuid references public.perfis(id) on delete set null,
  resolvida_em timestamptz,
  criado_em timestamptz not null default now()
);
create unique index if not exists revisoes_uma_aberta on public.revisoes (usuario_id) where status = 'aberta';
alter table public.revisoes enable row level security;
drop policy if exists rev_ver on public.revisoes;
create policy rev_ver on public.revisoes for select to authenticated using (usuario_id = auth.uid() or public.eh_moderador());
drop policy if exists rev_pedir on public.revisoes;
create policy rev_pedir on public.revisoes for insert to authenticated with check (usuario_id = auth.uid() and public.estou_suspenso() and status = 'aberta');
revoke update, delete on public.revisoes from authenticated;
revoke all on public.revisoes from anon;
revoke insert on public.revisoes from authenticated;
grant insert (texto) on public.revisoes to authenticated;
create or replace function public.decidir_revisao(p_revisao uuid, p_aceitar boolean, p_resposta text default '') returns void
language plpgsql security definer set search_path = public as $$
declare r revisoes;
begin
  if not public.eh_moderador() then raise exception 'Só a moderação pode fazer isso.' using errcode = '42501'; end if;
  select * into r from revisoes where id = p_revisao and status = 'aberta'; if r.id is null then raise exception 'Pedido não encontrado.'; end if;
  update revisoes set status = case when p_aceitar then 'aceita' else 'negada' end, resposta = left(coalesce(p_resposta, ''), 500), resolvida_por = auth.uid(), resolvida_em = now() where id = r.id;
  if p_aceitar then update perfis set suspenso = false where id = r.usuario_id; end if;
end $$;

-- ============ PUSH: aparelhos inscritos (web push do PWA e FCM do app Android) ============
create table if not exists public.push_inscricoes (
  id uuid primary key default gen_random_uuid(),
  usuario_id uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  tipo text not null check (tipo in ('web', 'fcm')),
  endpoint text not null unique check (char_length(endpoint) <= 1000),
  p256dh text, auth text,
  criado_em timestamptz not null default now()
);
alter table public.push_inscricoes enable row level security;
drop policy if exists push_ver on public.push_inscricoes;
create policy push_ver on public.push_inscricoes for select to authenticated using (usuario_id = auth.uid());
drop policy if exists push_criar on public.push_inscricoes;
create policy push_criar on public.push_inscricoes for insert to authenticated with check (usuario_id = auth.uid());
drop policy if exists push_tirar on public.push_inscricoes;
create policy push_tirar on public.push_inscricoes for delete to authenticated using (usuario_id = auth.uid());
revoke update on public.push_inscricoes from authenticated;
revoke all on public.push_inscricoes from anon;

-- ============ NOTIFICAÇÕES: tipos novos ============
alter table public.notificacoes add column if not exists encontro_id uuid references public.encontros(id) on delete cascade;
alter table public.notificacoes drop constraint if exists notificacoes_tipo_check;
alter table public.notificacoes add constraint notificacoes_tipo_check check (tipo in
  ('curtida', 'comentario', 'seguiu', 'grupo', 'pedido', 'aceitou', 'encontro', 'encontro_comentario', 'lembrete', 'marcou', 'repost'));

-- respeita as preferências de notificação de quem recebe (Ajustes → Notificações) e bloqueios
create or replace function public.notificar() returns trigger
language plpgsql security definer set search_path = public as $$
declare dono uuid; ator uuid; t text; p uuid; g uuid; e uuid; grupo_pref text;
begin
  if tg_table_name = 'curtidas' then select autor into dono from posts where id = new.post_id; ator := new.usuario_id; t := 'curtida'; p := new.post_id;
  elsif tg_table_name = 'comentarios' then select autor into dono from posts where id = new.post_id; ator := new.autor; t := 'comentario'; p := new.post_id;
  elsif tg_table_name = 'seguidores' then dono := new.seguido; ator := new.seguidor; t := 'seguiu';
  elsif tg_table_name = 'grupo_membros' then select gg.dono into dono from grupos gg where gg.id = new.grupo_id; ator := new.usuario_id; t := 'grupo'; g := new.grupo_id;
  elsif tg_table_name = 'pedidos_seguir' then dono := new.alvo; ator := new.solicitante; t := 'pedido';
  elsif tg_table_name = 'encontro_presencas' then dono := public.autor_encontro(new.encontro_id); ator := new.usuario_id; t := 'encontro'; e := new.encontro_id;
  elsif tg_table_name = 'encontro_comentarios' then dono := public.autor_encontro(new.encontro_id); ator := new.autor; t := 'encontro_comentario'; e := new.encontro_id;
  elsif tg_table_name = 'marcacoes' then dono := new.usuario_id; ator := public.autor_post(new.post_id); t := 'marcou'; p := new.post_id;
  elsif tg_table_name = 'reposts' then dono := public.autor_post(new.post_id); ator := new.usuario_id; t := 'repost'; p := new.post_id;
  end if;
  if dono is null or ator is null or dono = ator or exists (select 1 from bloqueios where (bloqueador = dono and bloqueado = ator) or (bloqueador = ator and bloqueado = dono)) then return new; end if;
  grupo_pref := case t when 'curtida' then 'curtidas' when 'repost' then 'curtidas' when 'comentario' then 'comentarios' when 'seguiu' then 'seguidores' when 'pedido' then 'seguidores'
    when 'encontro' then 'encontros' when 'encontro_comentario' then 'encontros' when 'marcou' then 'marcacoes' else null end;
  if grupo_pref is not null and public.pref(dono, 'notif.' || grupo_pref, 'true') = 'false' then return new; end if;
  insert into notificacoes (usuario_id, ator, tipo, post_id, grupo_id, encontro_id) values (dono, ator, t, p, g, e);
  return new;
end $$;
do $$ declare t text; begin
  foreach t in array array['pedidos_seguir', 'encontro_presencas', 'encontro_comentarios', 'marcacoes', 'reposts'] loop
    execute format('drop trigger if exists notificar_%1$s on public.%1$I', t);
    execute format('create trigger notificar_%1$s after insert on public.%1$I for each row execute function public.notificar()', t);
  end loop;
end $$;

-- ============ PRIVACIDADE: quem pode mandar mensagem e comentar ============
-- quem_mensagem: 'todos' | 'seguidos' (só quem eu sigo) | 'ninguem';  quem_comenta: 'todos' | 'seguidos'
create or replace function public.aceita_de(dono uuid, chave text) returns boolean
language sql stable security definer set search_path = public as $$
  select dono = auth.uid() or public.eh_moderador() or case public.pref(dono, chave, 'todos')
    when 'ninguem' then false
    when 'seguidos' then exists (select 1 from seguidores s where s.seguidor = dono and s.seguido = auth.uid())
    else true end;
$$;
drop policy if exists com_criar on public.comentarios;
create policy com_criar on public.comentarios for insert to authenticated with check (
  autor = auth.uid() and not public.estou_suspenso() and oculto = false and public.pode_ver_post(post_id)
  and not public.bloqueio_entre(public.autor_post(post_id)) and public.aceita_de(public.autor_post(post_id), 'quem_comenta'));

create or replace function public.abrir_conversa_direta(outro uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare eu uuid := auth.uid(); k text; c uuid;
begin
  if eu is null then raise exception 'não autenticado'; end if;
  if outro = eu or not exists (select 1 from perfis where id = outro) then raise exception 'pessoa inválida'; end if;
  if public.bloqueio_entre(outro) then raise exception 'Não é possível conversar com essa pessoa.' using errcode = '42501'; end if;
  k := least(eu::text, outro::text) || ':' || greatest(eu::text, outro::text);
  select id into c from conversas where chave_direta = k;
  if c is null then
    if not public.aceita_de(outro, 'quem_mensagem') then raise exception 'Essa pessoa só recebe mensagens de quem ela segue.' using errcode = '42501'; end if;
    insert into conversas (tipo, chave_direta) values ('direta', k) returning id into c;
    insert into conversa_membros (conversa_id, usuario_id) values (c, eu), (c, outro);
  end if;
  return c;
end $$;

-- ============ FEED: várias fotos, salvos, repostados e marcados ============
drop function if exists public.feed(timestamptz, int, uuid, uuid);
drop function if exists public.feed(timestamptz, int, uuid, uuid, boolean, uuid, uuid);
create or replace function public.feed(p_antes timestamptz default null, p_limite int default 20, p_autor uuid default null, p_grupo uuid default null,
  p_salvos boolean default false, p_repostou uuid default null, p_marcado uuid default null)
returns table (id uuid, autor uuid, grupo_id uuid, grupo_nome text, legenda text, midia_tipo text, midia_path text, criado_em timestamptz,
  curtidas bigint, comentarios bigint, curti boolean, autor_nome text, autor_usuario text, autor_avatar text, oculto boolean,
  extras text[], salvei boolean, lampejo boolean, reposts bigint, repostei boolean)
language sql stable security invoker set search_path = public as $$
  select p.id, p.autor, p.grupo_id, g.nome, p.legenda, p.midia_tipo, p.midia_path, p.criado_em,
    (select count(*) from curtidas c where c.post_id = p.id),
    (select count(*) from comentarios c where c.post_id = p.id),
    exists (select 1 from curtidas c where c.post_id = p.id and c.usuario_id = auth.uid()),
    pf.nome, pf.usuario, pf.avatar_url, p.oculto, p.extras,
    exists (select 1 from salvos s where s.post_id = p.id and s.usuario_id = auth.uid()),
    p.lampejo,
    (select count(*) from reposts r where r.post_id = p.id),
    exists (select 1 from reposts r where r.post_id = p.id and r.usuario_id = auth.uid())
  from posts p
  join perfis pf on pf.id = p.autor
  left join grupos g on g.id = p.grupo_id
  where (p_antes is null or p.criado_em < p_antes)
    and (p.autor = auth.uid() or not p.oculto)
    and case
      when p_salvos then p.id in (select post_id from salvos where usuario_id = auth.uid())
      when p_repostou is not null then p.id in (select post_id from reposts where usuario_id = p_repostou)
      when p_marcado is not null then p.id in (select post_id from marcacoes where usuario_id = p_marcado)
      when p_grupo is not null then p.grupo_id = p_grupo
      when p_autor is not null then p.autor = p_autor and p.grupo_id is null
      else ((p.grupo_id is null and (p.autor = auth.uid() or p.autor in (select seguido from seguidores where seguidor = auth.uid())))
        or p.grupo_id in (select grupo_id from grupo_membros where usuario_id = auth.uid()))
        and not public.silenciei(p.autor)
    end
  order by p.criado_em desc
  limit least(greatest(p_limite, 1), 50);
$$;

-- ============ EXCLUIR A PRÓPRIA CONTA ============
-- apaga a conta e tudo que é dela (perfil, posts, mensagens, grupos que criou...). Os arquivos o app apaga antes.
create or replace function public.excluir_minha_conta() returns void
language plpgsql security definer set search_path = public, auth as $$
begin
  if auth.uid() is null then raise exception 'não autenticado'; end if;
  delete from auth.users where id = auth.uid();
end $$;

-- ============ PERMISSÕES DAS FUNÇÕES ============
do $$ declare f text; begin
  foreach f in array array['public.responder_pedido(uuid, boolean)', 'public.painel()', 'public.destacar_clarao(uuid, uuid, text)',
    'public.encontros_lista(text, uuid, text, int)', 'public.lembrar_meus_encontros()', 'public.decidir_revisao(uuid, boolean, text)',
    'public.feed(timestamptz, int, uuid, uuid, boolean, uuid, uuid)', 'public.excluir_minha_conta()', 'public.abrir_conversa_direta(uuid)'] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
  foreach f in array array['public.pref(uuid, text, text)'] loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;

-- ============ LOGIN COM GOOGLE: perfil nasce com o nome e a foto da conta Google ============
create or replace function public.criar_perfil_novo_usuario() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  base text := lower(regexp_replace(coalesce(m->>'usuario', split_part(new.email, '@', 1)), '[^a-zA-Z0-9_.]', '', 'g'));
  final text;
  n int := 0;
  foto text := nullif(coalesce(m->>'avatar_url', m->>'picture'), '');
begin
  if char_length(base) < 3 then base := base || 'usr'; end if;
  base := left(base, 24);
  final := base;
  while exists (select 1 from public.perfis where usuario = final) loop
    n := n + 1; final := base || n::text;
  end loop;
  if foto is not null and foto !~* '^https://' then foto := null; end if;
  insert into public.perfis (id, usuario, nome, avatar_url)
  values (new.id, final, left(coalesce(nullif(trim(m->>'nome'), ''), nullif(trim(m->>'full_name'), ''), nullif(trim(m->>'name'), ''), final), 60), foto);
  return new;
end $$;

-- ===================== 20261129000006_cidades_enquetes.sql =====================
-- ============ Clareira v0.5 — migração 6: comunidades por cidade, enquetes, áudio→texto, selo de verificado ============
-- Idempotente (pode rodar quantas vezes quiser). Só acrescenta: o app 0.4 publicado continua funcionando.

-- ============ CIDADES (IBGE) ============
-- regiao = "região imediata" do IBGE (a cidade-polo e as cidades vizinhas que dependem dela)
create table if not exists public.cidades (
  id int primary key,                 -- código IBGE do município (7 dígitos)
  nome text not null,
  uf char(2) not null,
  regiao int not null
);
create index if not exists cidades_regiao_idx on public.cidades (regiao);
alter table public.cidades enable row level security;
drop policy if exists cidades_ver on public.cidades;
create policy cidades_ver on public.cidades for select to anon, authenticated using (true);
revoke insert, update, delete on public.cidades from anon, authenticated;
grant select on public.cidades to anon, authenticated;
-- (a lista de municípios é inserida no fim deste arquivo)

alter table public.perfis add column if not exists cidade_id int references public.cidades(id) on delete set null;
alter table public.posts add column if not exists cidade_id int references public.cidades(id) on delete set null;
alter table public.encontros add column if not exists cidade_id int references public.cidades(id) on delete set null;
create index if not exists posts_cidade_criado_idx on public.posts (cidade_id, criado_em desc) where cidade_id is not null;
create index if not exists perfis_cidade_idx on public.perfis (cidade_id);

-- ============ SELO DE VERIFICADO (só a moderação liga) ============
alter table public.perfis add column if not exists verificado boolean not null default false;

-- quem pode mudar o quê no próprio perfil (verificado, moderador e suspenso ficam de fora)
revoke update on public.perfis from authenticated;
grant update (usuario, nome, bio, avatar_url, localizacao, site, whatsapp, privado, nota, cidade_id) on public.perfis to authenticated;

create or replace function public.definir_verificado(p_usuario uuid, p_valor boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.eh_moderador() then raise exception 'Só a moderação pode dar ou tirar o selo.' using errcode = '42501'; end if;
  update perfis set verificado = coalesce(p_valor, false) where id = p_usuario;
  if not found then raise exception 'Perfil não encontrado.'; end if;
end $$;

-- ============ ÁUDIO QUE VIRA TEXTO ============
alter table public.posts add column if not exists transcricao text;
alter table public.mensagens add column if not exists transcricao text;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'posts_transcricao_check') then
    alter table public.posts add constraint posts_transcricao_check check (transcricao is null or (char_length(transcricao) <= 5000 and coalesce(midia_tipo, '') in ('audio', 'video')));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'mensagens_transcricao_check') then
    alter table public.mensagens add constraint mensagens_transcricao_check check (transcricao is null or (char_length(transcricao) <= 5000 and coalesce(midia_tipo, '') = 'audio'));
  end if;
end $$;
revoke insert on public.posts from authenticated;
grant insert (autor, legenda, grupo_id, midia_tipo, midia_path, lampejo, duracao, extras, cidade_id, transcricao) on public.posts to authenticated;
revoke update on public.posts from authenticated;
grant update (legenda, transcricao) on public.posts to authenticated;
-- mensagens: o autor pode pôr o texto depois (ex.: transcrição feita no aparelho ou pelo servidor)
revoke update on public.mensagens from authenticated;
grant update (transcricao) on public.mensagens to authenticated;
drop policy if exists msg_transcrever on public.mensagens;
create policy msg_transcrever on public.mensagens for update to authenticated using (autor = auth.uid()) with check (autor = auth.uid());

-- encontros: cidade marcada (código IBGE); o texto "cidade" continua para mostrar
revoke update on public.encontros from authenticated;
grant update (titulo, descricao, capa_path, inicio, fim, local, cidade, link, cancelado, cidade_id) on public.encontros to authenticated;

-- ============ ENQUETES (em posts do perfil e de grupos) ============
create table if not exists public.enquetes (
  post_id uuid primary key references public.posts(id) on delete cascade,
  opcoes text[] not null,
  fecha_em timestamptz not null,
  criado_em timestamptz not null default now(),
  check (cardinality(opcoes) between 2 and 4)
);
create or replace function public.opcoes_validas(o text[]) returns boolean
language sql immutable as $$
  select cardinality(o) between 2 and 4 and not exists (select 1 from unnest(o) x where x is null or char_length(trim(x)) not between 1 and 80);
$$;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'enquetes_opcoes_check') then
    alter table public.enquetes add constraint enquetes_opcoes_check check (public.opcoes_validas(opcoes));
  end if;
end $$;
create table if not exists public.enquete_votos (
  post_id uuid not null references public.enquetes(post_id) on delete cascade,
  usuario_id uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  opcao smallint not null check (opcao between 0 and 3),
  criado_em timestamptz not null default now(),
  primary key (post_id, usuario_id)
);
alter table public.enquetes enable row level security;
alter table public.enquete_votos enable row level security;
drop policy if exists enq_ver on public.enquetes;
create policy enq_ver on public.enquetes for select to authenticated using (public.pode_ver_post(post_id));
drop policy if exists enq_criar on public.enquetes;
create policy enq_criar on public.enquetes for insert to authenticated with check (
  not public.estou_suspenso()
  and exists (select 1 from posts p where p.id = post_id and p.autor = auth.uid() and p.criado_em > now() - interval '10 minutes')
  and fecha_em between now() + interval '4 minutes' and now() + interval '8 days');
drop policy if exists votos_ver on public.enquete_votos;
create policy votos_ver on public.enquete_votos for select to authenticated using (usuario_id = auth.uid());
drop policy if exists votos_votar on public.enquete_votos;
create policy votos_votar on public.enquete_votos for insert to authenticated with check (
  usuario_id = auth.uid() and not public.estou_suspenso() and public.pode_ver_post(post_id)
  and exists (select 1 from enquetes e where e.post_id = enquete_votos.post_id and e.fecha_em > now() and enquete_votos.opcao < cardinality(e.opcoes)));
revoke update, delete on public.enquetes, public.enquete_votos from authenticated;
revoke all on public.enquetes, public.enquete_votos from anon;

-- resultados (só de posts que a pessoa pode ver); o voto de cada um continua secreto
create or replace function public.enquetes_de(p_posts uuid[])
returns table (post_id uuid, opcoes text[], fecha_em timestamptz, votos int[], total int, meu smallint)
language sql stable security definer set search_path = public as $$
  select e.post_id, e.opcoes, e.fecha_em,
    array(select (select count(*) from enquete_votos v where v.post_id = e.post_id and v.opcao = i)::int from generate_series(0, cardinality(e.opcoes) - 1) i),
    (select count(*) from enquete_votos v where v.post_id = e.post_id)::int,
    (select v.opcao from enquete_votos v where v.post_id = e.post_id and v.usuario_id = auth.uid())
  from enquetes e
  where e.post_id = any(p_posts[1:100]) and public.pode_ver_post(e.post_id);
$$;

-- ============ CADASTRO: cidade escolhida na hora de criar a conta ============
create or replace function public.criar_perfil_novo_usuario() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  base text := lower(regexp_replace(coalesce(m->>'usuario', split_part(new.email, '@', 1)), '[^a-zA-Z0-9_.]', '', 'g'));
  final text;
  n int := 0;
  foto text := nullif(coalesce(m->>'avatar_url', m->>'picture'), '');
  cid int;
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
  return new;
end $$;

-- ============ FEED com escopo de cidade (Minha cidade · Região · Brasil) ============
drop function if exists public.feed(timestamptz, int, uuid, uuid, boolean, uuid, uuid);
drop function if exists public.feed(timestamptz, int, uuid, uuid, boolean, uuid, uuid, text);
create or replace function public.feed(p_antes timestamptz default null, p_limite int default 20, p_autor uuid default null, p_grupo uuid default null,
  p_salvos boolean default false, p_repostou uuid default null, p_marcado uuid default null, p_escopo text default null)
returns table (id uuid, autor uuid, grupo_id uuid, grupo_nome text, legenda text, midia_tipo text, midia_path text, criado_em timestamptz,
  curtidas bigint, comentarios bigint, curti boolean, autor_nome text, autor_usuario text, autor_avatar text, oculto boolean,
  extras text[], salvei boolean, lampejo boolean, reposts bigint, repostei boolean,
  autor_verificado boolean, cidade_id int, transcricao text)
language sql stable security invoker set search_path = public as $$
  select p.id, p.autor, p.grupo_id, g.nome, p.legenda, p.midia_tipo, p.midia_path, p.criado_em,
    (select count(*) from curtidas c where c.post_id = p.id),
    (select count(*) from comentarios c where c.post_id = p.id),
    exists (select 1 from curtidas c where c.post_id = p.id and c.usuario_id = auth.uid()),
    pf.nome, pf.usuario, pf.avatar_url, p.oculto, p.extras,
    exists (select 1 from salvos s where s.post_id = p.id and s.usuario_id = auth.uid()),
    p.lampejo,
    (select count(*) from reposts r where r.post_id = p.id),
    exists (select 1 from reposts r where r.post_id = p.id and r.usuario_id = auth.uid()),
    pf.verificado, p.cidade_id, p.transcricao
  from posts p
  join perfis pf on pf.id = p.autor          -- RLS de perfis tira contas suspensas e quem me bloqueou
  left join grupos g on g.id = p.grupo_id
  where (p_antes is null or p.criado_em < p_antes)
    and (p.autor = auth.uid() or not p.oculto)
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
      else ((p.grupo_id is null and (p.autor = auth.uid() or p.autor in (select seguido from seguidores where seguidor = auth.uid())))
        or p.grupo_id in (select grupo_id from grupo_membros where usuario_id = auth.uid()))
        and not public.silenciei(p.autor)
    end
  order by p.criado_em desc
  limit least(greatest(p_limite, 1), 50);
$$;

-- ============ ENCONTROS: escopo de cidade + selo ============
drop function if exists public.encontros_lista(text, uuid, text, int);
drop function if exists public.encontros_lista(text, uuid, text, int, text);
create or replace function public.encontros_lista(p_filtro text default 'proximos', p_grupo uuid default null, p_cidade text default null, p_limite int default 30, p_escopo text default null)
returns table (id uuid, autor uuid, grupo_id uuid, grupo_nome text, titulo text, descricao text, capa_path text, inicio timestamptz, fim timestamptz,
  local text, cidade text, link text, cancelado boolean, vou bigint, talvez bigint, minha text, autor_nome text, autor_usuario text, autor_avatar text,
  autor_verificado boolean, cidade_id int)
language sql stable security invoker set search_path = public as $$
  select e.id, e.autor, e.grupo_id, g.nome, e.titulo, e.descricao, e.capa_path, e.inicio, e.fim, e.local, e.cidade, e.link, e.cancelado,
    (select count(*) from encontro_presencas x where x.encontro_id = e.id and x.resposta = 'vou'),
    (select count(*) from encontro_presencas x where x.encontro_id = e.id and x.resposta = 'talvez'),
    (select resposta from encontro_presencas x where x.encontro_id = e.id and x.usuario_id = auth.uid()),
    p.nome, p.usuario, p.avatar_url, p.verificado, e.cidade_id
  from encontros e join perfis p on p.id = e.autor left join grupos g on g.id = e.grupo_id
  where coalesce(e.fim, e.inicio) > now() - interval '6 hours'
    and case p_filtro
      when 'vou' then exists (select 1 from encontro_presencas x where x.encontro_id = e.id and x.usuario_id = auth.uid())
      when 'meus' then e.autor = auth.uid()
      when 'grupo' then e.grupo_id = p_grupo
      else true end
    and (p_cidade is null or p_cidade = '' or e.cidade ilike p_cidade or e.local ilike '%' || p_cidade || '%')
    and case p_escopo
      when 'cidade' then e.cidade_id = (select cidade_id from perfis where id = auth.uid())
      when 'regiao' then e.cidade_id in (select c.id from cidades c where c.regiao = (select c2.regiao from perfis me join cidades c2 on c2.id = me.cidade_id where me.id = auth.uid()))
      else true end
  order by e.inicio
  limit least(greatest(p_limite, 1), 60);
$$;

-- ============ PERMISSÕES DAS FUNÇÕES ============
revoke all on function public.definir_verificado(uuid, boolean) from public, anon;
grant execute on function public.definir_verificado(uuid, boolean) to authenticated;
revoke all on function public.enquetes_de(uuid[]) from public, anon;
grant execute on function public.enquetes_de(uuid[]) to authenticated;
revoke all on function public.feed(timestamptz, int, uuid, uuid, boolean, uuid, uuid, text) from public, anon;
grant execute on function public.feed(timestamptz, int, uuid, uuid, boolean, uuid, uuid, text) to authenticated;
revoke all on function public.encontros_lista(text, uuid, text, int, text) from public, anon;
grant execute on function public.encontros_lista(text, uuid, text, int, text) to authenticated;

-- ============ MUNICÍPIOS DO IBGE (5.571; fonte: servicodados.ibge.gov.br/api/v1/localidades/municipios) ============
insert into public.cidades (id, nome, uf, regiao) values
(1200013,'Acrelândia','AC',120001),
(1200054,'Assis Brasil','AC',120002),
(1200104,'Brasiléia','AC',120002),
(1200138,'Bujari','AC',120001),
(1200179,'Capixaba','AC',120001),
(1200203,'Cruzeiro do Sul','AC',120004),
(1200252,'Epitaciolândia','AC',120002),
(1200302,'Feijó','AC',120005),
(1200328,'Jordão','AC',120005),
(1200344,'Manoel Urbano','AC',120003),
(1200351,'Marechal Thaumaturgo','AC',120004),
(1200336,'Mâncio Lima','AC',120004),
(1200385,'Plácido de Castro','AC',120001),
(1200807,'Porto Acre','AC',120001),
(1200393,'Porto Walter','AC',120004),
(1200401,'Rio Branco','AC',120001),
(1200427,'Rodrigues Alves','AC',120004),
(1200435,'Santa Rosa do Purus','AC',120003),
(1200500,'Sena Madureira','AC',120003),
(1200450,'Senador Guiomard','AC',120001),
(1200609,'Tarauacá','AC',120005),
(1200708,'Xapuri','AC',120002),
(2700201,'Anadia','AL',270004),
(2700300,'Arapiraca','AL',270007),
(2700409,'Atalaia','AL',270006),
(2700508,'Barra de Santo Antônio','AL',270001),
(2700607,'Barra de São Miguel','AL',270001),
(2700706,'Batalha','AL',270011),
(2700904,'Belo Monte','AL',270011),
(2700805,'Belém','AL',270008),
(2701001,'Boca da Mata','AL',270004),
(2701100,'Branquinha','AL',270005),
(2701209,'Cacimbinhas','AL',270008),
(2701308,'Cajueiro','AL',270006),
(2701357,'Campestre','AL',270002),
(2701407,'Campo Alegre','AL',270004),
(2701506,'Campo Grande','AL',270007),
(2701605,'Canapi','AL',270010),
(2701704,'Capela','AL',270006),
(2701803,'Carneiros','AL',270010),
(2701902,'Chã Preta','AL',270006),
(2702009,'Coité do Nóia','AL',270007),
(2702108,'Colônia Leopoldina','AL',270002),
(2702207,'Coqueiro Seco','AL',270001),
(2702306,'Coruripe','AL',270003),
(2702355,'Craíbas','AL',270007),
(2702405,'Delmiro Gouveia','AL',270009),
(2702504,'Dois Riachos','AL',270010),
(2702553,'Estrela de Alagoas','AL',270008),
(2702603,'Feira Grande','AL',270007),
(2702702,'Feliz Deserto','AL',270003),
(2702801,'Flexeiras','AL',270001),
(2702900,'Girau do Ponciano','AL',270007),
(2703007,'Ibateguara','AL',270005),
(2703106,'Igaci','AL',270008),
(2703205,'Igreja Nova','AL',270003),
(2703304,'Inhapi','AL',270009),
(2703403,'Jacaré dos Homens','AL',270011),
(2703502,'Jacuípe','AL',270002),
(2703601,'Japaratinga','AL',270002),
(2703700,'Jaramataia','AL',270007),
(2703759,'Jequiá da Praia','AL',270004),
(2703809,'Joaquim Gomes','AL',270001),
(2703908,'Jundiá','AL',270002),
(2704005,'Junqueiro','AL',270007),
(2704104,'Lagoa da Canoa','AL',270007),
(2704203,'Limoeiro de Anadia','AL',270007),
(2704302,'Maceió','AL',270001),
(2704401,'Major Isidoro','AL',270008),
(2704906,'Mar Vermelho','AL',270006),
(2704500,'Maragogi','AL',270002),
(2704609,'Maravilha','AL',270010),
(2704708,'Marechal Deodoro','AL',270001),
(2704807,'Maribondo','AL',270007),
(2705002,'Mata Grande','AL',270009),
(2705101,'Matriz de Camaragibe','AL',270002),
(2705200,'Messias','AL',270001),
(2705309,'Minador do Negrão','AL',270008),
(2705408,'Monteirópolis','AL',270011),
(2705507,'Murici','AL',270005),
(2705606,'Novo Lino','AL',270002),
(2705903,'Olho d''Água Grande','AL',270007),
(2705705,'Olho d''Água das Flores','AL',270011),
(2705804,'Olho d''Água do Casado','AL',270009),
(2706000,'Olivença','AL',270010),
(2706109,'Ouro Branco','AL',270010),
(2706208,'Palestina','AL',270011),
(2706307,'Palmeira dos Índios','AL',270008),
(2706422,'Pariconha','AL',270009),
(2706448,'Paripueira','AL',270001),
(2706505,'Passo de Camaragibe','AL',270002),
(2706604,'Paulo Jacinto','AL',270008),
(2706703,'Penedo','AL',270003),
(2706802,'Piaçabuçu','AL',270003),
(2706901,'Pilar','AL',270001),
(2707008,'Pindoba','AL',270006),
(2707107,'Piranhas','AL',270009),
(2707305,'Porto Calvo','AL',270002),
(2707503,'Porto Real do Colégio','AL',270003),
(2707404,'Porto de Pedras','AL',270002),
(2707206,'Poço das Trincheiras','AL',270010),
(2706406,'Pão de Açúcar','AL',270011),
(2707602,'Quebrangulo','AL',270008),
(2707701,'Rio Largo','AL',270001),
(2707800,'Roteiro','AL',270004),
(2707909,'Santa Luzia do Norte','AL',270001),
(2708006,'Santana do Ipanema','AL',270010),
(2708105,'Santana do Mundaú','AL',270005),
(2708907,'Satuba','AL',270001),
(2708956,'Senador Rui Palmeira','AL',270010),
(2708204,'São Brás','AL',270003),
(2708303,'São José da Laje','AL',270005),
(2708402,'São José da Tapera','AL',270011),
(2708501,'São Luís do Quitunde','AL',270002),
(2708600,'São Miguel dos Campos','AL',270004),
(2708709,'São Miguel dos Milagres','AL',270002),
(2708808,'São Sebastião','AL',270007),
(2709004,'Tanque d''Arca','AL',270007),
(2709103,'Taquarana','AL',270007),
(2709152,'Teotônio Vilela','AL',270007),
(2709202,'Traipu','AL',270007),
(2709301,'União dos Palmares','AL',270005),
(2709400,'Viçosa','AL',270006),
(2700102,'Água Branca','AL',270009),
(1300029,'Alvarães','AM',130005),
(1300060,'Amaturá','AM',130006),
(1300086,'Anamã','AM',130004),
(1300102,'Anori','AM',130003),
(1300144,'Apuí','AM',130009),
(1300201,'Atalaia do Norte','AM',130006),
(1300300,'Autazes','AM',130001),
(1300409,'Barcelos','AM',130002),
(1300508,'Barreirinha','AM',130010),
(1300607,'Benjamin Constant','AM',130006),
(1300631,'Beruri','AM',130003),
(1300680,'Boa Vista do Ramos','AM',130010),
(1300706,'Boca do Acre','AM',130008),
(1300805,'Borba','AM',130001),
(1300839,'Caapiranga','AM',130004),
(1300904,'Canutama','AM',130008),
(1301001,'Carauari','AM',130005),
(1301100,'Careiro','AM',130001),
(1301159,'Careiro da Várzea','AM',130001),
(1301209,'Coari','AM',130003),
(1301308,'Codajás','AM',130003),
(1301407,'Eirunepé','AM',130007),
(1301506,'Envira','AM',130007),
(1301605,'Fonte Boa','AM',130005),
(1301654,'Guajará','AM',130007),
(1301704,'Humaitá','AM',130009),
(1301803,'Ipixuna','AM',130007),
(1301852,'Iranduba','AM',130001),
(1301902,'Itacoatiara','AM',130011),
(1301951,'Itamarati','AM',130007),
(1302009,'Itapiranga','AM',130011),
(1302108,'Japurá','AM',130005),
(1302207,'Juruá','AM',130005),
(1302306,'Jutaí','AM',130005),
(1302405,'Lábrea','AM',130008),
(1302504,'Manacapuru','AM',130004),
(1302553,'Manaquiri','AM',130001),
(1302603,'Manaus','AM',130001),
(1302702,'Manicoré','AM',130009),
(1302801,'Maraã','AM',130005),
(1302900,'Maués','AM',130010),
(1303007,'Nhamundá','AM',130010),
(1303106,'Nova Olinda do Norte','AM',130001),
(1303205,'Novo Airão','AM',130004),
(1303304,'Novo Aripuanã','AM',130009),
(1303403,'Parintins','AM',130010),
(1303502,'Pauini','AM',130008),
(1303536,'Presidente Figueiredo','AM',130001),
(1303569,'Rio Preto da Eva','AM',130001),
(1303601,'Santa Isabel do Rio Negro','AM',130002),
(1303700,'Santo Antônio do Içá','AM',130006),
(1304005,'Silves','AM',130011),
(1303809,'São Gabriel da Cachoeira','AM',130002),
(1303908,'São Paulo de Olivença','AM',130006),
(1303957,'São Sebastião do Uatumã','AM',130011),
(1304062,'Tabatinga','AM',130006),
(1304104,'Tapauá','AM',130008),
(1304203,'Tefé','AM',130005),
(1304237,'Tonantins','AM',130006),
(1304260,'Uarini','AM',130005),
(1304302,'Urucará','AM',130011),
(1304401,'Urucurituba','AM',130011),
(1600105,'Amapá','AP',160003),
(1600204,'Calçoene','AP',160003),
(1600212,'Cutias','AP',160003),
(1600238,'Ferreira Gomes','AP',160004),
(1600253,'Itaubal','AP',160001),
(1600279,'Laranjal do Jari','AP',160002),
(1600303,'Macapá','AP',160001),
(1600402,'Mazagão','AP',160001),
(1600501,'Oiapoque','AP',160003),
(1600154,'Pedra Branca do Amapari','AP',160004),
(1600535,'Porto Grande','AP',160004),
(1600550,'Pracuúba','AP',160003),
(1600600,'Santana','AP',160001),
(1600055,'Serra do Navio','AP',160004),
(1600709,'Tartarugalzinho','AP',160003),
(1600808,'Vitória do Jari','AP',160002),
(2900207,'Abaré','BA',290024),
(2900108,'Abaíra','BA',290013),
(2900306,'Acajutiba','BA',290002),
(2900355,'Adustina','BA',290027),
(2900603,'Aiquara','BA',290012),
(2900702,'Alagoinhas','BA',290002),
(2900801,'Alcobaça','BA',290008),
(2900900,'Almadina','BA',290007),
(2901007,'Amargosa','BA',290003),
(2901106,'Amélia Rodrigues','BA',290029),
(2901155,'América Dourada','BA',290020),
(2901205,'Anagé','BA',290011),
(2901304,'Andaraí','BA',290031),
(2901353,'Andorinha','BA',290023),
(2901403,'Angical','BA',290018),
(2901502,'Anguera','BA',290029),
(2901601,'Antas','BA',290027),
(2901700,'Antônio Cardoso','BA',290029),
(2901809,'Antônio Gonçalves','BA',290023),
(2901908,'Aporá','BA',290002),
(2901957,'Apuarema','BA',290012),
(2902005,'Aracatu','BA',290013),
(2902104,'Araci','BA',290033),
(2902203,'Aramari','BA',290002),
(2902252,'Arataca','BA',290010),
(2902302,'Aratuípe','BA',290006),
(2902054,'Araçás','BA',290002),
(2902401,'Aurelino Leal','BA',290007),
(2902500,'Baianópolis','BA',290018),
(2902609,'Baixa Grande','BA',290029),
(2902658,'Banzaê','BA',290025),
(2902708,'Barra','BA',290021),
(2902807,'Barra da Estiva','BA',290011),
(2902906,'Barra do Choça','BA',290011),
(2903003,'Barra do Mendes','BA',290020),
(2903102,'Barra do Rocha','BA',290014),
(2903201,'Barreiras','BA',290018),
(2903235,'Barro Alto','BA',290020),
(2903300,'Barro Preto','BA',290007),
(2903276,'Barrocas','BA',290033),
(2903409,'Belmonte','BA',290009),
(2903508,'Belo Campo','BA',290011),
(2903607,'Biritinga','BA',290033),
(2903706,'Boa Nova','BA',290011),
(2903805,'Boa Vista do Tupim','BA',290031),
(2903904,'Bom Jesus da Lapa','BA',290017),
(2903953,'Bom Jesus da Serra','BA',290011),
(2904001,'Boninal','BA',290034),
(2904050,'Bonito','BA',290020),
(2904100,'Boquira','BA',290017),
(2904209,'Botuporã','BA',290016),
(2904407,'Brejolândia','BA',290018),
(2904308,'Brejões','BA',290003),
(2904506,'Brotas de Macaúbas','BA',290021),
(2904605,'Brumado','BA',290013),
(2904704,'Buerarema','BA',290007),
(2904753,'Buritirama','BA',290021),
(2904803,'Caatiba','BA',290011),
(2904852,'Cabaceiras do Paraguaçu','BA',290004),
(2904902,'Cachoeira','BA',290004),
(2905008,'Caculé','BA',290016),
(2905156,'Caetanos','BA',290011),
(2905206,'Caetité','BA',290016),
(2905305,'Cafarnaum','BA',290020),
(2905404,'Cairu','BA',290005),
(2905503,'Caldeirão Grande','BA',290030),
(2905602,'Camacan','BA',290010),
(2905800,'Camamu','BA',290005),
(2905701,'Camaçari','BA',290001),
(2905909,'Campo Alegre de Lourdes','BA',290022),
(2906006,'Campo Formoso','BA',290023),
(2906204,'Canarana','BA',290020),
(2906303,'Canavieiras','BA',290010),
(2906402,'Candeal','BA',290029),
(2906501,'Candeias','BA',290001),
(2906600,'Candiba','BA',290016),
(2906808,'Cansanção','BA',290026),
(2906824,'Canudos','BA',290026),
(2906105,'Canápolis','BA',290019),
(2906857,'Capela do Alto Alegre','BA',290029),
(2906873,'Capim Grosso','BA',290030),
(2906907,'Caravelas','BA',290008),
(2906899,'Caraíbas','BA',290011),
(2907004,'Cardeal da Silva','BA',290002),
(2907103,'Carinhanha','BA',290016),
(2907202,'Casa Nova','BA',290022),
(2907301,'Castro Alves','BA',290004),
(2907400,'Catolândia','BA',290018),
(2907509,'Catu','BA',290001),
(2907558,'Caturama','BA',290013),
(2905107,'Caém','BA',290030),
(2907608,'Central','BA',290020),
(2907707,'Chorrochó','BA',290024),
(2907905,'Cipó','BA',290025),
(2908002,'Coaraci','BA',290007),
(2908101,'Cocos','BA',290019),
(2908200,'Conceição da Feira','BA',290029),
(2908309,'Conceição do Almeida','BA',290004),
(2908408,'Conceição do Coité','BA',290032),
(2908507,'Conceição do Jacuípe','BA',290029),
(2908606,'Conde','BA',290002),
(2908705,'Condeúba','BA',290011),
(2908804,'Contendas do Sincorá','BA',290011),
(2908903,'Coração de Maria','BA',290029),
(2909000,'Cordeiros','BA',290011),
(2909109,'Coribe','BA',290019),
(2909208,'Coronel João Sá','BA',290028),
(2909307,'Correntina','BA',290019),
(2909406,'Cotegipe','BA',290018),
(2909505,'Cravolândia','BA',290012),
(2909703,'Cristópolis','BA',290018),
(2909604,'Crisópolis','BA',290002),
(2909802,'Cruz das Almas','BA',290004),
(2909901,'Curaçá','BA',290022),
(2906709,'Cândido Sales','BA',290011),
(2907806,'Cícero Dantas','BA',290027),
(2910057,'Dias d''Ávila','BA',290001),
(2910107,'Dom Basílio','BA',290013),
(2910206,'Dom Macedo Costa','BA',290003),
(2910008,'Dário Meira','BA',290014),
(2910305,'Elísio Medrado','BA',290003),
(2910404,'Encruzilhada','BA',290011),
(2910503,'Entre Rios','BA',290002),
(2910602,'Esplanada','BA',290002),
(2910701,'Euclides da Cunha','BA',290026),
(2910727,'Eunápolis','BA',290009),
(2910776,'Feira da Mata','BA',290016),
(2910800,'Feira de Santana','BA',290029),
(2910859,'Filadélfia','BA',290023),
(2910909,'Firmino Alves','BA',290007),
(2911006,'Floresta Azul','BA',290007),
(2911105,'Formosa do Rio Preto','BA',290018),
(2910750,'Fátima','BA',290027),
(2911204,'Gandu','BA',290014),
(2911253,'Gavião','BA',290029),
(2911303,'Gentio do Ouro','BA',290021),
(2911402,'Glória','BA',290024),
(2911501,'Gongogi','BA',290014),
(2911600,'Governador Mangabeira','BA',290004),
(2911659,'Guajeru','BA',290016),
(2911709,'Guanambi','BA',290016),
(2911808,'Guaratinga','BA',290009),
(2911857,'Heliópolis','BA',290027),
(2911907,'Iaçu','BA',290031),
(2912004,'Ibiassucê','BA',290016),
(2912103,'Ibicaraí','BA',290007),
(2912202,'Ibicoara','BA',290011),
(2912301,'Ibicuí','BA',290007),
(2912400,'Ibipeba','BA',290020),
(2912509,'Ibipitanga','BA',290017),
(2912608,'Ibiquera','BA',290031),
(2912707,'Ibirapitanga','BA',290007),
(2912806,'Ibirapuã','BA',290008),
(2912905,'Ibirataia','BA',290014),
(2913002,'Ibitiara','BA',290034),
(2913101,'Ibititá','BA',290020),
(2913200,'Ibotirama','BA',290021),
(2913309,'Ichu','BA',290029),
(2913408,'Igaporã','BA',290016),
(2913457,'Igrapiúna','BA',290005),
(2913507,'Iguaí','BA',290011),
(2913606,'Ilhéus','BA',290007),
(2913705,'Inhambupe','BA',290002),
(2913804,'Ipecaetá','BA',290029),
(2913903,'Ipiaú','BA',290014),
(2914000,'Ipirá','BA',290029),
(2914109,'Ipupiara','BA',290021),
(2914208,'Irajuba','BA',290012),
(2914307,'Iramaia','BA',290011),
(2914406,'Iraquara','BA',290034),
(2914505,'Irará','BA',290029),
(2914604,'Irecê','BA',290020),
(2914653,'Itabela','BA',290009),
(2914703,'Itaberaba','BA',290031),
(2914802,'Itabuna','BA',290007),
(2914901,'Itacaré','BA',290007),
(2915007,'Itaeté','BA',290031),
(2915106,'Itagi','BA',290012),
(2915205,'Itagibá','BA',290014),
(2915304,'Itagimirim','BA',290009),
(2915353,'Itaguaçu da Bahia','BA',290020),
(2915403,'Itaju do Colônia','BA',290007),
(2915502,'Itajuípe','BA',290007),
(2915601,'Itamaraju','BA',290008),
(2915700,'Itamari','BA',290014),
(2915809,'Itambé','BA',290011),
(2915908,'Itanagra','BA',290001),
(2916005,'Itanhém','BA',290008),
(2916104,'Itaparica','BA',290006),
(2916302,'Itapebi','BA',290009),
(2916401,'Itapetinga','BA',290015),
(2916500,'Itapicuru','BA',290002),
(2916609,'Itapitanga','BA',290007),
(2916203,'Itapé','BA',290007),
(2916708,'Itaquara','BA',290012),
(2916807,'Itarantim','BA',290015),
(2916856,'Itatim','BA',290004),
(2916906,'Itiruçu','BA',290012),
(2917003,'Itiúba','BA',290023),
(2917102,'Itororó','BA',290015),
(2917201,'Ituaçu','BA',290011),
(2917300,'Ituberá','BA',290005),
(2917334,'Iuiu','BA',290016),
(2917359,'Jaborandi','BA',290019),
(2917409,'Jacaraci','BA',290016),
(2917508,'Jacobina','BA',290030),
(2917607,'Jaguaquara','BA',290012),
(2917706,'Jaguarari','BA',290023),
(2917805,'Jaguaripe','BA',290006),
(2917904,'Jandaíra','BA',290002),
(2918001,'Jequié','BA',290012),
(2918100,'Jeremoabo','BA',290028),
(2918209,'Jiquiriçá','BA',290003),
(2918308,'Jitaúna','BA',290012),
(2918357,'João Dourado','BA',290020),
(2918407,'Juazeiro','BA',290022),
(2918456,'Jucuruçu','BA',290008),
(2918506,'Jussara','BA',290020),
(2918555,'Jussari','BA',290010),
(2918605,'Jussiape','BA',290013),
(2918704,'Lafaiete Coutinho','BA',290012),
(2918753,'Lagoa Real','BA',290016),
(2918803,'Laje','BA',290003),
(2919009,'Lajedinho','BA',290031),
(2919058,'Lajedo do Tabocal','BA',290012),
(2918902,'Lajedão','BA',290008),
(2919108,'Lamarão','BA',290029),
(2919157,'Lapão','BA',290020),
(2919207,'Lauro de Freitas','BA',290001),
(2919306,'Lençóis','BA',290034),
(2919405,'Licínio de Almeida','BA',290016),
(2919504,'Livramento de Nossa Senhora','BA',290013),
(2919553,'Luís Eduardo Magalhães','BA',290018),
(2919603,'Macajuba','BA',290029),
(2919702,'Macarani','BA',290015),
(2919801,'Macaúbas','BA',290017),
(2919900,'Macururé','BA',290024),
(2919926,'Madre de Deus','BA',290001),
(2919959,'Maetinga','BA',290011),
(2920007,'Maiquinique','BA',290015),
(2920106,'Mairi','BA',290029),
(2920205,'Malhada','BA',290016),
(2920304,'Malhada de Pedras','BA',290013),
(2920403,'Manoel Vitorino','BA',290012),
(2920452,'Mansidão','BA',290018),
(2920502,'Maracás','BA',290012),
(2920601,'Maragogipe','BA',290006),
(2920700,'Maraú','BA',290007),
(2920809,'Marcionílio Souza','BA',290031),
(2920908,'Mascote','BA',290010),
(2921005,'Mata de São João','BA',290001),
(2921054,'Matina','BA',290016),
(2921104,'Medeiros Neto','BA',290008),
(2921203,'Miguel Calmon','BA',290030),
(2921302,'Milagres','BA',290003),
(2921401,'Mirangaba','BA',290030),
(2921450,'Mirante','BA',290011),
(2921500,'Monte Santo','BA',290026),
(2921609,'Morpará','BA',290021),
(2921708,'Morro do Chapéu','BA',290020),
(2921807,'Mortugaba','BA',290016),
(2921906,'Mucugê','BA',290034),
(2922003,'Mucuri','BA',290008),
(2922052,'Mulungu do Morro','BA',290020),
(2922102,'Mundo Novo','BA',290029),
(2922201,'Muniz Ferreira','BA',290003),
(2922250,'Muquém do São Francisco','BA',290021),
(2922300,'Muritiba','BA',290004),
(2922409,'Mutuípe','BA',290003),
(2922508,'Nazaré','BA',290006),
(2922607,'Nilo Peçanha','BA',290005),
(2922656,'Nordestina','BA',290032),
(2922706,'Nova Canaã','BA',290011),
(2922730,'Nova Fátima','BA',290029),
(2922755,'Nova Ibiá','BA',290014),
(2922805,'Nova Itarana','BA',290003),
(2922854,'Nova Redenção','BA',290031),
(2922904,'Nova Soure','BA',290025),
(2923001,'Nova Viçosa','BA',290008),
(2923035,'Novo Horizonte','BA',290034),
(2923050,'Novo Triunfo','BA',290028),
(2923100,'Olindina','BA',290025),
(2923209,'Oliveira dos Brejinhos','BA',290021),
(2923308,'Ouriçangas','BA',290029),
(2923357,'Ourolândia','BA',290030),
(2923407,'Palmas de Monte Alto','BA',290016),
(2923506,'Palmeiras','BA',290034),
(2923605,'Paramirim','BA',290013),
(2923704,'Paratinga','BA',290017),
(2923803,'Paripiranga','BA',290027),
(2923902,'Pau Brasil','BA',290010),
(2924009,'Paulo Afonso','BA',290024),
(2924207,'Pedro Alexandre','BA',290028),
(2924108,'Pedrão','BA',290002),
(2924306,'Piatã','BA',290034),
(2924405,'Pilão Arcado','BA',290022),
(2924504,'Pindaí','BA',290016),
(2924603,'Pindobaçu','BA',290023),
(2924652,'Pintadas','BA',290029),
(2924678,'Piraí do Norte','BA',290014),
(2924702,'Piripá','BA',290011),
(2924801,'Piritiba','BA',290030),
(2924900,'Planaltino','BA',290012),
(2925006,'Planalto','BA',290011),
(2925204,'Pojuca','BA',290001),
(2925253,'Ponto Novo','BA',290023),
(2925303,'Porto Seguro','BA',290009),
(2925402,'Potiraguá','BA',290015),
(2925105,'Poções','BA',290011),
(2925501,'Prado','BA',290008),
(2925600,'Presidente Dutra','BA',290020),
(2925709,'Presidente Jânio Quadros','BA',290011),
(2925758,'Presidente Tancredo Neves','BA',290005),
(2924058,'Pé de Serra','BA',290029),
(2925808,'Queimadas','BA',290032),
(2925907,'Quijingue','BA',290026),
(2925931,'Quixabeira','BA',290030),
(2925956,'Rafael Jambeiro','BA',290029),
(2926004,'Remanso','BA',290022),
(2926103,'Retirolândia','BA',290032),
(2926400,'Riacho de Santana','BA',290016),
(2926202,'Riachão das Neves','BA',290018),
(2926301,'Riachão do Jacuípe','BA',290029),
(2926509,'Ribeira do Amparo','BA',290025),
(2926608,'Ribeira do Pombal','BA',290025),
(2926657,'Ribeirão do Largo','BA',290011),
(2927002,'Rio Real','BA',290002),
(2926707,'Rio de Contas','BA',290013),
(2926806,'Rio do Antônio','BA',290016),
(2926905,'Rio do Pires','BA',290013),
(2927101,'Rodelas','BA',290024),
(2927200,'Ruy Barbosa','BA',290031),
(2927309,'Salinas da Margarida','BA',290006),
(2927408,'Salvador','BA',290001),
(2927606,'Santa Brígida','BA',290024),
(2927507,'Santa Bárbara','BA',290029),
(2927705,'Santa Cruz Cabrália','BA',290009),
(2927804,'Santa Cruz da Vitória','BA',290007),
(2927903,'Santa Inês','BA',290012),
(2928059,'Santa Luzia','BA',290010),
(2928109,'Santa Maria da Vitória','BA',290019),
(2928406,'Santa Rita de Cássia','BA',290018),
(2928505,'Santa Terezinha','BA',290004),
(2928000,'Santaluz','BA',290032),
(2928208,'Santana','BA',290018),
(2928307,'Santanópolis','BA',290029),
(2928604,'Santo Amaro','BA',290001),
(2928703,'Santo Antônio de Jesus','BA',290003),
(2928802,'Santo Estêvão','BA',290029),
(2929602,'Sapeaçu','BA',290004),
(2929750,'Saubara','BA',290001),
(2929800,'Saúde','BA',290030),
(2929909,'Seabra','BA',290034),
(2930006,'Sebastião Laranjeiras','BA',290016),
(2930105,'Senhor do Bonfim','BA',290023),
(2930204,'Sento Sé','BA',290022),
(2930303,'Serra Dourada','BA',290018),
(2930402,'Serra Preta','BA',290029),
(2930154,'Serra do Ramalho','BA',290017),
(2930501,'Serrinha','BA',290033),
(2930600,'Serrolândia','BA',290030),
(2930709,'Simões Filho','BA',290001),
(2930774,'Sobradinho','BA',290022),
(2930808,'Souto Soares','BA',290034),
(2929701,'Sátiro Dias','BA',290002),
(2928901,'São Desidério','BA',290018),
(2928950,'São Domingos','BA',290032),
(2929107,'São Felipe','BA',290004),
(2929206,'São Francisco do Conde','BA',290001),
(2929008,'São Félix','BA',290004),
(2929057,'São Félix do Coribe','BA',290019),
(2929255,'São Gabriel','BA',290020),
(2929305,'São Gonçalo dos Campos','BA',290029),
(2929354,'São José da Vitória','BA',290007),
(2929370,'São José do Jacuípe','BA',290030),
(2929404,'São Miguel das Matas','BA',290003),
(2929503,'São Sebastião do Passé','BA',290001),
(2930758,'Sítio do Mato','BA',290017),
(2930766,'Sítio do Quinto','BA',290028),
(2930907,'Tabocas do Brejo Velho','BA',290018),
(2931004,'Tanhaçu','BA',290011),
(2931053,'Tanque Novo','BA',290016),
(2931103,'Tanquinho','BA',290029),
(2931202,'Taperoá','BA',290005),
(2931301,'Tapiramutá','BA',290030),
(2931350,'Teixeira de Freitas','BA',290008),
(2931400,'Teodoro Sampaio','BA',290002),
(2931509,'Teofilândia','BA',290033),
(2931608,'Teolândia','BA',290014),
(2931707,'Terra Nova','BA',290001),
(2931806,'Tremedal','BA',290011),
(2931905,'Tucano','BA',290025),
(2932002,'Uauá','BA',290022),
(2932200,'Ubaitaba','BA',290007),
(2932309,'Ubatã','BA',290014),
(2932101,'Ubaíra','BA',290003),
(2932408,'Uibaí','BA',290020),
(2932457,'Umburanas','BA',290030),
(2932507,'Una','BA',290010),
(2932606,'Urandi','BA',290016),
(2932705,'Uruçuca','BA',290007),
(2932804,'Utinga','BA',290031),
(2933000,'Valente','BA',290032),
(2932903,'Valença','BA',290005),
(2933174,'Varzedo','BA',290003),
(2933208,'Vera Cruz','BA',290006),
(2933257,'Vereda','BA',290008),
(2933307,'Vitória da Conquista','BA',290011),
(2933158,'Várzea Nova','BA',290030),
(2933059,'Várzea da Roça','BA',290029),
(2933109,'Várzea do Poço','BA',290030),
(2933406,'Wagner','BA',290031),
(2933455,'Wanderley','BA',290018),
(2933505,'Wenceslau Guimarães','BA',290014),
(2933604,'Xique-Xique','BA',290021),
(2900405,'Água Fria','BA',290029),
(2900504,'Érico Cardoso','BA',290013),
(2300101,'Abaiara','CE',230012),
(2300150,'Acarape','CE',230003),
(2300200,'Acaraú','CE',230017),
(2300309,'Acopiara','CE',230009),
(2300408,'Aiuaba','CE',230011),
(2300507,'Alcântaras','CE',230015),
(2300606,'Altaneira','CE',230011),
(2300705,'Alto Santo','CE',230007),
(2300754,'Amontada','CE',230002),
(2300804,'Antonina do Norte','CE',230011),
(2300903,'Apuiarés','CE',230005),
(2301000,'Aquiraz','CE',230001),
(2301109,'Aracati','CE',230008),
(2301208,'Aracoiaba','CE',230003),
(2301257,'Ararendá','CE',230013),
(2301307,'Araripe','CE',230011),
(2301406,'Aratuba','CE',230003),
(2301505,'Arneiroz','CE',230014),
(2301604,'Assaré','CE',230011),
(2301703,'Aurora','CE',230011),
(2301802,'Baixio','CE',230010),
(2301851,'Banabuiú','CE',230006),
(2301901,'Barbalha','CE',230011),
(2301950,'Barreira','CE',230003),
(2302008,'Barro','CE',230012),
(2302057,'Barroquinha','CE',230018),
(2302107,'Baturité','CE',230003),
(2302206,'Beberibe','CE',230001),
(2302305,'Bela Cruz','CE',230017),
(2302404,'Boa Viagem','CE',230004),
(2302503,'Brejo Santo','CE',230012),
(2302602,'Camocim','CE',230018),
(2302701,'Campos Sales','CE',230011),
(2302800,'Canindé','CE',230004),
(2302909,'Capistrano','CE',230003),
(2303006,'Caridade','CE',230004),
(2303204,'Caririaçu','CE',230011),
(2303105,'Cariré','CE',230015),
(2303303,'Cariús','CE',230009),
(2303402,'Carnaubal','CE',230016),
(2303501,'Cascavel','CE',230001),
(2303600,'Catarina','CE',230009),
(2303659,'Catunda','CE',230015),
(2303709,'Caucaia','CE',230001),
(2303808,'Cedro','CE',230009),
(2303907,'Chaval','CE',230018),
(2303956,'Chorozinho','CE',230001),
(2303931,'Choró','CE',230006),
(2304004,'Coreaú','CE',230015),
(2304103,'Crateús','CE',230013),
(2304202,'Crato','CE',230011),
(2304236,'Croatá','CE',230016),
(2304251,'Cruz','CE',230017),
(2304269,'Deputado Irapuan Pinheiro','CE',230006),
(2304277,'Ereré','CE',230007),
(2304285,'Eusébio','CE',230001),
(2304301,'Farias Brito','CE',230011),
(2304350,'Forquilha','CE',230015),
(2304400,'Fortaleza','CE',230001),
(2304459,'Fortim','CE',230008),
(2304509,'Frecheirinha','CE',230015),
(2304608,'General Sampaio','CE',230005),
(2304707,'Granja','CE',230018),
(2304806,'Granjeiro','CE',230011),
(2304657,'Graça','CE',230015),
(2304905,'Groaíras','CE',230015),
(2304954,'Guaiúba','CE',230001),
(2305001,'Guaraciaba do Norte','CE',230016),
(2305100,'Guaramiranga','CE',230003),
(2305209,'Hidrolândia','CE',230015),
(2305233,'Horizonte','CE',230001),
(2305266,'Ibaretama','CE',230006),
(2305308,'Ibiapina','CE',230016),
(2305332,'Ibicuitinga','CE',230006),
(2305357,'Icapuí','CE',230008),
(2305407,'Icó','CE',230010),
(2305506,'Iguatu','CE',230009),
(2305605,'Independência','CE',230013),
(2305654,'Ipaporanga','CE',230013),
(2305704,'Ipaumirim','CE',230010),
(2305803,'Ipu','CE',230016),
(2305902,'Ipueiras','CE',230016),
(2306009,'Iracema','CE',230007),
(2306108,'Irauçuba','CE',230005),
(2306256,'Itaitinga','CE',230001),
(2306207,'Itaiçaba','CE',230008),
(2306306,'Itapajé','CE',230005),
(2306405,'Itapipoca','CE',230002),
(2306504,'Itapiúna','CE',230003),
(2306553,'Itarema','CE',230017),
(2306603,'Itatira','CE',230004),
(2306702,'Jaguaretama','CE',230007),
(2306801,'Jaguaribara','CE',230007),
(2306900,'Jaguaribe','CE',230007),
(2307007,'Jaguaruana','CE',230008),
(2307106,'Jardim','CE',230011),
(2307205,'Jati','CE',230012),
(2307254,'Jijoca de Jericoacoara','CE',230017),
(2307304,'Juazeiro do Norte','CE',230011),
(2307403,'Jucás','CE',230009),
(2307502,'Lavras da Mangabeira','CE',230011),
(2307601,'Limoeiro do Norte','CE',230007),
(2307635,'Madalena','CE',230004),
(2307650,'Maracanaú','CE',230001),
(2307700,'Maranguape','CE',230001),
(2307809,'Marco','CE',230017),
(2307908,'Martinópole','CE',230015),
(2308005,'Massapê','CE',230015),
(2308104,'Mauriti','CE',230012),
(2308203,'Meruoca','CE',230015),
(2308302,'Milagres','CE',230012),
(2308351,'Milhã','CE',230006),
(2308377,'Miraíma','CE',230002),
(2308401,'Missão Velha','CE',230011),
(2308500,'Mombaça','CE',230009),
(2308609,'Monsenhor Tabosa','CE',230013),
(2308708,'Morada Nova','CE',230007),
(2308807,'Moraújo','CE',230015),
(2308906,'Morrinhos','CE',230015),
(2309003,'Mucambo','CE',230015),
(2309102,'Mulungu','CE',230003),
(2309201,'Nova Olinda','CE',230011),
(2309300,'Nova Russas','CE',230013),
(2309409,'Novo Oriente','CE',230013),
(2309458,'Ocara','CE',230003),
(2309508,'Orós','CE',230010),
(2309607,'Pacajus','CE',230001),
(2309706,'Pacatuba','CE',230001),
(2309805,'Pacoti','CE',230003),
(2309904,'Pacujá','CE',230015),
(2310001,'Palhano','CE',230007),
(2310100,'Palmácia','CE',230001),
(2310209,'Paracuru','CE',230001),
(2310258,'Paraipaba','CE',230001),
(2310308,'Parambu','CE',230014),
(2310407,'Paramoti','CE',230004),
(2310506,'Pedra Branca','CE',230006),
(2310605,'Penaforte','CE',230012),
(2310704,'Pentecoste','CE',230005),
(2310803,'Pereiro','CE',230007),
(2310852,'Pindoretama','CE',230001),
(2310902,'Piquet Carneiro','CE',230009),
(2310951,'Pires Ferreira','CE',230016),
(2311009,'Poranga','CE',230013),
(2311108,'Porteiras','CE',230012),
(2311207,'Potengi','CE',230011),
(2311231,'Potiretama','CE',230007),
(2311264,'Quiterianópolis','CE',230013),
(2311306,'Quixadá','CE',230006),
(2311355,'Quixelô','CE',230009),
(2311405,'Quixeramobim','CE',230006),
(2311504,'Quixeré','CE',230007),
(2311603,'Redenção','CE',230003),
(2311702,'Reriutaba','CE',230015),
(2311801,'Russas','CE',230007),
(2311900,'Saboeiro','CE',230009),
(2311959,'Salitre','CE',230011),
(2312205,'Santa Quitéria','CE',230015),
(2312007,'Santana do Acaraú','CE',230015),
(2312106,'Santana do Cariri','CE',230011),
(2312700,'Senador Pompeu','CE',230006),
(2312809,'Senador Sá','CE',230015),
(2312908,'Sobral','CE',230015),
(2313005,'Solonópole','CE',230006),
(2312304,'São Benedito','CE',230016),
(2312403,'São Gonçalo do Amarante','CE',230001),
(2312502,'São João do Jaguaribe','CE',230007),
(2312601,'São Luís do Curu','CE',230001),
(2313104,'Tabuleiro do Norte','CE',230007),
(2313203,'Tamboril','CE',230013),
(2313252,'Tarrafas','CE',230011),
(2313302,'Tauá','CE',230014),
(2313351,'Tejuçuoca','CE',230005),
(2313401,'Tianguá','CE',230016),
(2313500,'Trairi','CE',230002),
(2313559,'Tururu','CE',230002),
(2313609,'Ubajara','CE',230016),
(2313708,'Umari','CE',230010),
(2313757,'Umirim','CE',230002),
(2313807,'Uruburetama','CE',230002),
(2313906,'Uruoca','CE',230015),
(2313955,'Varjota','CE',230015),
(2314102,'Viçosa do Ceará','CE',230016),
(2314003,'Várzea Alegre','CE',230011),
(5300108,'Brasília','DF',530001),
(3200102,'Afonso Cláudio','ES',320002),
(3200201,'Alegre','ES',320008),
(3200300,'Alfredo Chaves','ES',320001),
(3200359,'Alto Rio Novo','ES',320005),
(3200409,'Anchieta','ES',320001),
(3200508,'Apiacá','ES',320008),
(3200607,'Aracruz','ES',320004),
(3200706,'Atílio Vivácqua','ES',320007),
(3200805,'Baixo Guandu','ES',320005),
(3200904,'Barra de São Francisco','ES',320006),
(3201001,'Boa Esperança','ES',320003),
(3201100,'Bom Jesus do Norte','ES',320008),
(3201159,'Brejetuba','ES',320002),
(3201209,'Cachoeiro de Itapemirim','ES',320007),
(3201308,'Cariacica','ES',320001),
(3201407,'Castelo','ES',320007),
(3201506,'Colatina','ES',320005),
(3201605,'Conceição da Barra','ES',320003),
(3201704,'Conceição do Castelo','ES',320002),
(3201803,'Divino de São Lourenço','ES',320008),
(3201902,'Domingos Martins','ES',320002),
(3202009,'Dores do Rio Preto','ES',320008),
(3202108,'Ecoporanga','ES',320006),
(3202207,'Fundão','ES',320001),
(3202256,'Governador Lindenberg','ES',320005),
(3202405,'Guarapari','ES',320001),
(3202306,'Guaçuí','ES',320008),
(3202454,'Ibatiba','ES',320008),
(3202504,'Ibiraçu','ES',320004),
(3202553,'Ibitirama','ES',320008),
(3202603,'Iconha','ES',320007),
(3202652,'Irupi','ES',320008),
(3202702,'Itaguaçu','ES',320005),
(3202801,'Itapemirim','ES',320007),
(3202900,'Itarana','ES',320002),
(3203007,'Iúna','ES',320008),
(3203056,'Jaguaré','ES',320003),
(3203106,'Jerônimo Monteiro','ES',320007),
(3203130,'João Neiva','ES',320004),
(3203163,'Laranja da Terra','ES',320002),
(3203205,'Linhares','ES',320004),
(3203304,'Mantenópolis','ES',320005),
(3203320,'Marataízes','ES',320007),
(3203346,'Marechal Floriano','ES',320002),
(3203353,'Marilândia','ES',320005),
(3203403,'Mimoso do Sul','ES',320007),
(3203502,'Montanha','ES',320003),
(3203601,'Mucurici','ES',320003),
(3203700,'Muniz Freire','ES',320008),
(3203809,'Muqui','ES',320007),
(3203908,'Nova Venécia','ES',320006),
(3204005,'Pancas','ES',320005),
(3204054,'Pedro Canário','ES',320003),
(3204104,'Pinheiros','ES',320003),
(3204203,'Piúma','ES',320001),
(3204252,'Ponto Belo','ES',320003),
(3204302,'Presidente Kennedy','ES',320007),
(3204351,'Rio Bananal','ES',320004),
(3204401,'Rio Novo do Sul','ES',320007),
(3204500,'Santa Leopoldina','ES',320002),
(3204559,'Santa Maria de Jetibá','ES',320002),
(3204609,'Santa Teresa','ES',320002),
(3205002,'Serra','ES',320001),
(3205010,'Sooretama','ES',320004),
(3204658,'São Domingos do Norte','ES',320005),
(3204708,'São Gabriel da Palha','ES',320005),
(3204807,'São José do Calçado','ES',320008),
(3204906,'São Mateus','ES',320003),
(3204955,'São Roque do Canaã','ES',320005),
(3205036,'Vargem Alta','ES',320007),
(3205069,'Venda Nova do Imigrante','ES',320002),
(3205101,'Viana','ES',320001),
(3205150,'Vila Pavão','ES',320006),
(3205176,'Vila Valério','ES',320005),
(3205200,'Vila Velha','ES',320001),
(3205309,'Vitória','ES',320001),
(3200169,'Água Doce do Norte','ES',320006),
(3200136,'Águia Branca','ES',320005),
(5200050,'Abadia de Goiás','GO',520001),
(5200100,'Abadiânia','GO',520002),
(5200134,'Acreúna','GO',520015),
(5200159,'Adelândia','GO',520003),
(5200308,'Alexânia','GO',520002),
(5200506,'Aloândia','GO',520007),
(5200555,'Alto Horizonte','GO',520017),
(5200605,'Alto Paraíso de Goiás','GO',520022),
(5200803,'Alvorada do Norte','GO',520021),
(5200829,'Amaralina','GO',520017),
(5200852,'Americano do Brasil','GO',520003),
(5200902,'Amorinópolis','GO',520014),
(5201207,'Anhanguera','GO',520004),
(5201306,'Anicuns','GO',520003),
(5201108,'Anápolis','GO',520002),
(5201405,'Aparecida de Goiânia','GO',520001),
(5201454,'Aparecida do Rio Doce','GO',520010),
(5201504,'Aporé','GO',520011),
(5201702,'Aragarças','GO',520014),
(5201801,'Aragoiânia','GO',520001),
(5202155,'Araguapaz','GO',520005),
(5201603,'Araçu','GO',520003),
(5202353,'Arenópolis','GO',520014),
(5202502,'Aruanã','GO',520005),
(5202601,'Aurilândia','GO',520013),
(5202809,'Avelinópolis','GO',520003),
(5203104,'Baliza','GO',520014),
(5203203,'Barro Alto','GO',520018),
(5203302,'Bela Vista de Goiás','GO',520001),
(5203401,'Bom Jardim de Goiás','GO',520014),
(5203500,'Bom Jesus de Goiás','GO',520007),
(5203559,'Bonfinópolis','GO',520001),
(5203575,'Bonópolis','GO',520016),
(5203609,'Brazabrantes','GO',520001),
(5203807,'Britânia','GO',520005),
(5203906,'Buriti Alegre','GO',520007),
(5203939,'Buriti de Goiás','GO',520013),
(5203962,'Buritinópolis','GO',520021),
(5204003,'Cabeceiras','GO',520020),
(5204102,'Cachoeira Alta','GO',520010),
(5204250,'Cachoeira Dourada','GO',520007),
(5204201,'Cachoeira de Goiás','GO',520013),
(5204409,'Caiapônia','GO',520011),
(5204508,'Caldas Novas','GO',520008),
(5204557,'Caldazinha','GO',520001),
(5204607,'Campestre de Goiás','GO',520015),
(5204656,'Campinaçu','GO',520016),
(5204706,'Campinorte','GO',520017),
(5204805,'Campo Alegre de Goiás','GO',520004),
(5204854,'Campo Limpo de Goiás','GO',520002),
(5204904,'Campos Belos','GO',520021),
(5204953,'Campos Verdes','GO',520018),
(5205000,'Carmo do Rio Verde','GO',520018),
(5205059,'Castelândia','GO',520010),
(5205109,'Catalão','GO',520004),
(5205208,'Caturaí','GO',520001),
(5205307,'Cavalcante','GO',520022),
(5204300,'Caçu','GO',520010),
(5205406,'Ceres','GO',520018),
(5205455,'Cezarina','GO',520015),
(5205471,'Chapadão do Céu','GO',520011),
(5205497,'Cidade Ocidental','GO',520019),
(5205513,'Cocalzinho de Goiás','GO',520020),
(5205521,'Colinas do Sul','GO',520017),
(5205901,'Corumbaíba','GO',520008),
(5205802,'Corumbá de Goiás','GO',520002),
(5206206,'Cristalina','GO',520019),
(5206305,'Cristianópolis','GO',520009),
(5206404,'Crixás','GO',520018),
(5206503,'Cromínia','GO',520009),
(5206602,'Cumari','GO',520004),
(5205703,'Córrego do Ouro','GO',520013),
(5206701,'Damianópolis','GO',520021),
(5206800,'Damolândia','GO',520003),
(5206909,'Davinópolis','GO',520004),
(5207105,'Diorama','GO',520014),
(5208301,'Divinópolis de Goiás','GO',520021),
(5207253,'Doverlândia','GO',520011),
(5207352,'Edealina','GO',520009),
(5207402,'Edéia','GO',520015),
(5207501,'Estrela do Norte','GO',520016),
(5207535,'Faina','GO',520005),
(5207600,'Fazenda Nova','GO',520013),
(5207808,'Firminópolis','GO',520015),
(5207907,'Flores de Goiás','GO',520022),
(5208004,'Formosa','GO',520020),
(5208103,'Formoso','GO',520016),
(5208152,'Gameleira de Goiás','GO',520002),
(5208509,'Goiandira','GO',520004),
(5208806,'Goianira','GO',520001),
(5208400,'Goianápolis','GO',520002),
(5208608,'Goianésia','GO',520018),
(5209101,'Goiatuba','GO',520007),
(5208905,'Goiás','GO',520005),
(5208707,'Goiânia','GO',520001),
(5209150,'Gouvelândia','GO',520012),
(5209200,'Guapó','GO',520001),
(5209408,'Guarani de Goiás','GO',520021),
(5209291,'Guaraíta','GO',520005),
(5209457,'Guarinos','GO',520018),
(5209606,'Heitoraí','GO',520003),
(5209804,'Hidrolina','GO',520017),
(5209705,'Hidrolândia','GO',520001),
(5209903,'Iaciara','GO',520021),
(5209937,'Inaciolândia','GO',520012),
(5209952,'Indiara','GO',520015),
(5210000,'Inhumas','GO',520003),
(5210109,'Ipameri','GO',520004),
(5210158,'Ipiranga de Goiás','GO',520018),
(5210208,'Iporá','GO',520014),
(5210307,'Israelândia','GO',520014),
(5210406,'Itaberaí','GO',520003),
(5210562,'Itaguari','GO',520003),
(5210604,'Itaguaru','GO',520003),
(5210802,'Itajá','GO',520010),
(5210901,'Itapaci','GO',520018),
(5211008,'Itapirapuã','GO',520005),
(5211206,'Itapuranga','GO',520005),
(5211305,'Itarumã','GO',520010),
(5211404,'Itauçu','GO',520003),
(5211503,'Itumbiara','GO',520007),
(5211602,'Ivolândia','GO',520013),
(5211701,'Jandaia','GO',520015),
(5211800,'Jaraguá','GO',520002),
(5211909,'Jataí','GO',520011),
(5212006,'Jaupaci','GO',520014),
(5212055,'Jesúpolis','GO',520002),
(5212105,'Joviânia','GO',520007),
(5212204,'Jussara','GO',520005),
(5212253,'Lagoa Santa','GO',520010),
(5212303,'Leopoldo de Bulhões','GO',520002),
(5212501,'Luziânia','GO',520019),
(5212600,'Mairipotaba','GO',520009),
(5212709,'Mambaí','GO',520021),
(5212808,'Mara Rosa','GO',520017),
(5212907,'Marzagão','GO',520008),
(5212956,'Matrinchã','GO',520005),
(5213004,'Maurilândia','GO',520010),
(5213053,'Mimoso de Goiás','GO',520020),
(5213087,'Minaçu','GO',520016),
(5213103,'Mineiros','GO',520011),
(5213400,'Moiporá','GO',520013),
(5213509,'Monte Alegre de Goiás','GO',520021),
(5213707,'Montes Claros de Goiás','GO',520014),
(5213756,'Montividiu','GO',520010),
(5213772,'Montividiu do Norte','GO',520016),
(5213806,'Morrinhos','GO',520008),
(5213855,'Morro Agudo de Goiás','GO',520018),
(5213905,'Mossâmedes','GO',520005),
(5214002,'Mozarlândia','GO',520005),
(5214051,'Mundo Novo','GO',520016),
(5214101,'Mutunópolis','GO',520016),
(5214408,'Nazário','GO',520015),
(5214507,'Nerópolis','GO',520001),
(5214606,'Niquelândia','GO',520017),
(5214705,'Nova América','GO',520018),
(5214804,'Nova Aurora','GO',520004),
(5214838,'Nova Crixás','GO',520005),
(5214861,'Nova Glória','GO',520018),
(5214879,'Nova Iguaçu de Goiás','GO',520017),
(5214903,'Nova Roma','GO',520021),
(5215009,'Nova Veneza','GO',520001),
(5215207,'Novo Brasil','GO',520005),
(5215231,'Novo Gama','GO',520019),
(5215256,'Novo Planalto','GO',520016),
(5215306,'Orizona','GO',520006),
(5215405,'Ouro Verde de Goiás','GO',520002),
(5215504,'Ouvidor','GO',520004),
(5215603,'Padre Bernardo','GO',520020),
(5215652,'Palestina de Goiás','GO',520014),
(5215702,'Palmeiras de Goiás','GO',520015),
(5215801,'Palmelo','GO',520006),
(5215900,'Palminópolis','GO',520015),
(5216007,'Panamá','GO',520007),
(5216304,'Paranaiguara','GO',520012),
(5216403,'Paraúna','GO',520015),
(5216452,'Perolândia','GO',520011),
(5216809,'Petrolina de Goiás','GO',520002),
(5216908,'Pilar de Goiás','GO',520018),
(5217104,'Piracanjuba','GO',520009),
(5217203,'Piranhas','GO',520014),
(5217302,'Pirenópolis','GO',520002),
(5217401,'Pires do Rio','GO',520006),
(5217609,'Planaltina','GO',520020),
(5217708,'Pontalina','GO',520009),
(5218003,'Porangatu','GO',520016),
(5218052,'Porteirão','GO',520010),
(5218102,'Portelândia','GO',520011),
(5218300,'Posse','GO',520021),
(5218391,'Professor Jamil','GO',520009),
(5218508,'Quirinópolis','GO',520012),
(5218607,'Rialma','GO',520018),
(5218706,'Rianápolis','GO',520018),
(5218789,'Rio Quente','GO',520008),
(5218805,'Rio Verde','GO',520010),
(5218904,'Rubiataba','GO',520018),
(5219001,'Sanclerlândia','GO',520013),
(5219100,'Santa Bárbara de Goiás','GO',520015),
(5219209,'Santa Cruz de Goiás','GO',520006),
(5219258,'Santa Fé de Goiás','GO',520005),
(5219308,'Santa Helena de Goiás','GO',520010),
(5219357,'Santa Isabel','GO',520018),
(5219407,'Santa Rita do Araguaia','GO',520011),
(5219456,'Santa Rita do Novo Destino','GO',520018),
(5219506,'Santa Rosa de Goiás','GO',520002),
(5219605,'Santa Tereza de Goiás','GO',520016),
(5219704,'Santa Terezinha de Goiás','GO',520018),
(5219712,'Santo Antônio da Barra','GO',520010),
(5219738,'Santo Antônio de Goiás','GO',520001),
(5219753,'Santo Antônio do Descoberto','GO',520019),
(5220454,'Senador Canedo','GO',520001),
(5220504,'Serranópolis','GO',520011),
(5220603,'Silvânia','GO',520002),
(5220686,'Simolândia','GO',520021),
(5219803,'São Domingos','GO',520021),
(5219902,'São Francisco de Goiás','GO',520002),
(5220009,'São João d''Aliança','GO',520022),
(5220058,'São João da Paraúna','GO',520015),
(5220157,'São Luiz do Norte','GO',520017),
(5220108,'São Luís de Montes Belos','GO',520013),
(5220207,'São Miguel do Araguaia','GO',520016),
(5220264,'São Miguel do Passa Quatro','GO',520002),
(5220280,'São Patrício','GO',520018),
(5220405,'São Simão','GO',520012),
(5220702,'Sítio d''Abadia','GO',520021),
(5221007,'Taquaral de Goiás','GO',520003),
(5221080,'Teresina de Goiás','GO',520022),
(5221197,'Terezópolis de Goiás','GO',520001),
(5221403,'Trindade','GO',520001),
(5221452,'Trombas','GO',520016),
(5221304,'Três Ranchos','GO',520004),
(5221551,'Turvelândia','GO',520010),
(5221502,'Turvânia','GO',520015),
(5221577,'Uirapuru','GO',520018),
(5221700,'Uruana','GO',520018),
(5221601,'Uruaçu','GO',520017),
(5221809,'Urutaí','GO',520006),
(5221858,'Valparaíso de Goiás','GO',520019),
(5221908,'Varjão','GO',520001),
(5222005,'Vianópolis','GO',520002),
(5222054,'Vicentinópolis','GO',520009),
(5222203,'Vila Boa','GO',520022),
(5222302,'Vila Propício','GO',520018),
(5200175,'Água Fria de Goiás','GO',520022),
(5200209,'Água Limpa','GO',520008),
(5200258,'Águas Lindas de Goiás','GO',520020),
(2100105,'Afonso Cunha','MA',210013),
(2100204,'Alcântara','MA',210001),
(2100303,'Aldeias Altas','MA',210013),
(2100402,'Altamira do Maranhão','MA',210010),
(2100436,'Alto Alegre do Maranhão','MA',210010),
(2100477,'Alto Alegre do Pindaré','MA',210009),
(2100501,'Alto Parnaíba','MA',210022),
(2100550,'Amapá do Maranhão','MA',210011),
(2100600,'Amarante do Maranhão','MA',210019),
(2100709,'Anajatuba','MA',210004),
(2100808,'Anapurus','MA',210003),
(2100832,'Apicum-Açu','MA',210008),
(2100873,'Araguanã','MA',210009),
(2100907,'Araioses','MA',210007),
(2100956,'Arame','MA',210020),
(2101004,'Arari','MA',210005),
(2101103,'Axixá','MA',210001),
(2100055,'Açailândia','MA',210021),
(2101202,'Bacabal','MA',210010),
(2101251,'Bacabeira','MA',210001),
(2101301,'Bacuri','MA',210008),
(2101350,'Bacurituba','MA',210002),
(2101400,'Balsas','MA',210022),
(2101608,'Barra do Corda','MA',210020),
(2101707,'Barreirinhas','MA',210006),
(2101509,'Barão de Grajaú','MA',210017),
(2101772,'Bela Vista do Maranhão','MA',210009),
(2101731,'Belágua','MA',210003),
(2101806,'Benedito Leite','MA',210017),
(2101905,'Bequimão','MA',210002),
(2101939,'Bernardo do Mearim','MA',210012),
(2101970,'Boa Vista do Gurupi','MA',210011),
(2102002,'Bom Jardim','MA',210009),
(2102036,'Bom Jesus das Selvas','MA',210021),
(2102077,'Bom Lugar','MA',210010),
(2102101,'Brejo','MA',210003),
(2102150,'Brejo de Areia','MA',210010),
(2102200,'Buriti','MA',210003),
(2102309,'Buriti Bravo','MA',210014),
(2102325,'Buriticupu','MA',210021),
(2102358,'Buritirana','MA',210019),
(2102374,'Cachoeira Grande','MA',210001),
(2102408,'Cajapió','MA',210005),
(2102507,'Cajari','MA',210005),
(2102556,'Campestre do Maranhão','MA',210019),
(2102705,'Cantanhede','MA',210004),
(2102754,'Capinzal do Norte','MA',210012),
(2102804,'Carolina','MA',210022),
(2102903,'Carutapera','MA',210011),
(2103000,'Caxias','MA',210013),
(2103109,'Cedral','MA',210008),
(2103125,'Central do Maranhão','MA',210008),
(2103174,'Centro Novo do Maranhão','MA',210011),
(2103158,'Centro do Guilherme','MA',210011),
(2103208,'Chapadinha','MA',210003),
(2103257,'Cidelândia','MA',210019),
(2103307,'Codó','MA',210015),
(2103406,'Coelho Neto','MA',210013),
(2103505,'Colinas','MA',210018),
(2103554,'Conceição do Lago-Açu','MA',210010),
(2103604,'Coroatá','MA',210015),
(2103703,'Cururupu','MA',210008),
(2102606,'Cândido Mendes','MA',210011),
(2103752,'Davinópolis','MA',210019),
(2103802,'Dom Pedro','MA',210016),
(2103901,'Duque Bacelar','MA',210013),
(2104008,'Esperantinópolis','MA',210012),
(2104057,'Estreito','MA',210019),
(2104073,'Feira Nova do Maranhão','MA',210022),
(2104081,'Fernando Falcão','MA',210020),
(2104099,'Formosa da Serra Negra','MA',210020),
(2104107,'Fortaleza dos Nogueiras','MA',210022),
(2104206,'Fortuna','MA',210016),
(2104305,'Godofredo Viana','MA',210011),
(2104404,'Gonçalves Dias','MA',210016),
(2104503,'Governador Archer','MA',210016),
(2104602,'Governador Eugênio Barros','MA',210016),
(2104628,'Governador Luiz Rocha','MA',210016),
(2104651,'Governador Newton Bello','MA',210009),
(2104677,'Governador Nunes Freire','MA',210011),
(2104800,'Grajaú','MA',210020),
(2104701,'Graça Aranha','MA',210016),
(2104909,'Guimarães','MA',210008),
(2105005,'Humberto de Campos','MA',210006),
(2105104,'Icatu','MA',210001),
(2105203,'Igarapé Grande','MA',210012),
(2105153,'Igarapé do Meio','MA',210009),
(2105302,'Imperatriz','MA',210019),
(2105351,'Itaipava do Grajaú','MA',210020),
(2105401,'Itapecuru Mirim','MA',210004),
(2105427,'Itinga do Maranhão','MA',210021),
(2105450,'Jatobá','MA',210018),
(2105476,'Jenipapo dos Vieiras','MA',210020),
(2105609,'Joselândia','MA',210012),
(2105500,'João Lisboa','MA',210019),
(2105658,'Junco do Maranhão','MA',210011),
(2105906,'Lago Verde','MA',210010),
(2105708,'Lago da Pedra','MA',210010),
(2105807,'Lago do Junco','MA',210012),
(2105948,'Lago dos Rodrigues','MA',210012),
(2105963,'Lagoa Grande do Maranhão','MA',210010),
(2105922,'Lagoa do Mato','MA',210017),
(2105989,'Lajeado Novo','MA',210019),
(2106003,'Lima Campos','MA',210012),
(2106102,'Loreto','MA',210022),
(2106201,'Luís Domingues','MA',210011),
(2106300,'Magalhães de Almeida','MA',210007),
(2106326,'Maracaçumé','MA',210011),
(2106359,'Marajá do Sena','MA',210010),
(2106375,'Maranhãozinho','MA',210011),
(2106409,'Mata Roma','MA',210003),
(2106508,'Matinha','MA',210005),
(2106607,'Matões','MA',210014),
(2106631,'Matões do Norte','MA',210004),
(2106672,'Milagres do Maranhão','MA',210003),
(2106706,'Mirador','MA',210018),
(2106755,'Miranda do Norte','MA',210004),
(2106805,'Mirinzal','MA',210008),
(2107001,'Montes Altos','MA',210019),
(2106904,'Monção','MA',210009),
(2107100,'Morros','MA',210001),
(2107209,'Nina Rodrigues','MA',210004),
(2107258,'Nova Colinas','MA',210022),
(2107308,'Nova Iorque','MA',210017),
(2107357,'Nova Olinda do Maranhão','MA',210009),
(2107407,'Olho d''Água das Cunhãs','MA',210010),
(2107456,'Olinda Nova do Maranhão','MA',210005),
(2107605,'Palmeirândia','MA',210002),
(2107704,'Paraibano','MA',210017),
(2107803,'Parnarama','MA',210014),
(2107902,'Passagem Franca','MA',210017),
(2108009,'Pastos Bons','MA',210017),
(2108058,'Paulino Neves','MA',210007),
(2108108,'Paulo Ramos','MA',210010),
(2107506,'Paço do Lumiar','MA',210001),
(2108207,'Pedreiras','MA',210012),
(2108256,'Pedro do Rosário','MA',210002),
(2108306,'Penalva','MA',210005),
(2108405,'Peri Mirim','MA',210002),
(2108454,'Peritoró','MA',210015),
(2108504,'Pindaré-Mirim','MA',210009),
(2108603,'Pinheiro','MA',210002),
(2108702,'Pio XII','MA',210009),
(2108801,'Pirapemas','MA',210004),
(2109007,'Porto Franco','MA',210019),
(2109056,'Porto Rico do Maranhão','MA',210008),
(2108900,'Poção de Pedras','MA',210012),
(2109106,'Presidente Dutra','MA',210016),
(2109205,'Presidente Juscelino','MA',210001),
(2109239,'Presidente Médici','MA',210011),
(2109270,'Presidente Sarney','MA',210002),
(2109304,'Presidente Vargas','MA',210004),
(2109403,'Primeira Cruz','MA',210006),
(2109452,'Raposa','MA',210001),
(2109502,'Riachão','MA',210022),
(2109551,'Ribamar Fiquene','MA',210019),
(2104552,'Ribeirãozinho do Maranhão','MA',210019),
(2109601,'Rosário','MA',210001),
(2109700,'Sambaíba','MA',210022),
(2109759,'Santa Filomena do Maranhão','MA',210016),
(2109809,'Santa Helena','MA',210002),
(2109908,'Santa Inês','MA',210009),
(2110005,'Santa Luzia','MA',210009),
(2110039,'Santa Luzia do Paruá','MA',210011),
(2110104,'Santa Quitéria do Maranhão','MA',210003),
(2110203,'Santa Rita','MA',210001),
(2110237,'Santana do Maranhão','MA',210007),
(2110278,'Santo Amaro do Maranhão','MA',210006),
(2110302,'Santo Antônio dos Lopes','MA',210012),
(2111722,'Satubinha','MA',210010),
(2111748,'Senador Alexandre Costa','MA',210016),
(2111763,'Senador La Rocque','MA',210019),
(2111789,'Serrano do Maranhão','MA',210008),
(2111904,'Sucupira do Norte','MA',210018),
(2111953,'Sucupira do Riachão','MA',210017),
(2110401,'São Benedito do Rio Preto','MA',210003),
(2110500,'São Bento','MA',210002),
(2110609,'São Bernardo','MA',210007),
(2110658,'São Domingos do Azeitão','MA',210017),
(2110708,'São Domingos do Maranhão','MA',210016),
(2110856,'São Francisco do Brejão','MA',210021),
(2110906,'São Francisco do Maranhão','MA',210017),
(2110807,'São Félix de Balsas','MA',210022),
(2111201,'São José de Ribamar','MA',210001),
(2111250,'São José dos Basílios','MA',210016),
(2111003,'São João Batista','MA',210005),
(2111029,'São João do Carú','MA',210009),
(2111052,'São João do Paraíso','MA',210019),
(2111078,'São João do Soter','MA',210013),
(2111102,'São João dos Patos','MA',210017),
(2111300,'São Luís','MA',210001),
(2111409,'São Luís Gonzaga do Maranhão','MA',210010),
(2111508,'São Mateus do Maranhão','MA',210010),
(2111532,'São Pedro da Água Branca','MA',210019),
(2111573,'São Pedro dos Crentes','MA',210020),
(2111607,'São Raimundo das Mangabeiras','MA',210022),
(2111631,'São Raimundo do Doca Bezerra','MA',210012),
(2111672,'São Roberto','MA',210012),
(2111706,'São Vicente Ferrer','MA',210005),
(2111805,'Sítio Novo','MA',210020),
(2112001,'Tasso Fragoso','MA',210022),
(2112100,'Timbiras','MA',210015),
(2112209,'Timon','MA',210014),
(2112233,'Trizidela do Vale','MA',210012),
(2112274,'Tufilândia','MA',210009),
(2112308,'Tuntum','MA',210016),
(2112407,'Turiaçu','MA',210002),
(2112456,'Turilândia','MA',210002),
(2112506,'Tutóia','MA',210007),
(2112605,'Urbano Santos','MA',210003),
(2112704,'Vargem Grande','MA',210004),
(2112803,'Viana','MA',210005),
(2112852,'Vila Nova dos Martírios','MA',210019),
(2113009,'Vitorino Freire','MA',210010),
(2112902,'Vitória do Mearim','MA',210005),
(2114007,'Zé Doca','MA',210009),
(2100154,'Água Doce do Maranhão','MA',210007),
(3100104,'Abadia dos Dourados','MG',310061),
(3100203,'Abaeté','MG',310070),
(3100302,'Abre Campo','MG',310028),
(3100401,'Acaiaca','MG',310030),
(3100807,'Aguanil','MG',310048),
(3101102,'Aimorés','MG',310023),
(3101201,'Aiuruoca','MG',310054),
(3101300,'Alagoa','MG',310053),
(3101409,'Albertina','MG',310050),
(3101607,'Alfenas','MG',310042),
(3101631,'Alfredo Vasconcelos','MG',310037),
(3101706,'Almenara','MG',310015),
(3101805,'Alpercata','MG',310020),
(3101904,'Alpinópolis','MG',310041),
(3102001,'Alterosa','MG',310042),
(3102050,'Alto Caparaó','MG',310028),
(3153509,'Alto Jequitibá','MG',310028),
(3102100,'Alto Rio Doce','MG',310037),
(3102209,'Alvarenga','MG',310025),
(3102308,'Alvinópolis','MG',310030),
(3102407,'Alvorada de Minas','MG',310016),
(3101508,'Além Paraíba','MG',310036),
(3102506,'Amparo do Serra','MG',310030),
(3102605,'Andradas','MG',310051),
(3102803,'Andrelândia','MG',310027),
(3102852,'Angelândia','MG',310014),
(3102902,'Antônio Carlos','MG',310037),
(3103009,'Antônio Dias','MG',310024),
(3103108,'Antônio Prado de Minas','MG',310031),
(3103306,'Aracitaba','MG',310027),
(3103504,'Araguari','MG',310059),
(3103603,'Arantina','MG',310027),
(3103702,'Araponga','MG',310033),
(3103751,'Araporã','MG',310059),
(3103801,'Arapuá','MG',310062),
(3104007,'Araxá','MG',310056),
(3103207,'Araçaí','MG',310002),
(3103405,'Araçuaí','MG',310017),
(3103900,'Araújos','MG',310065),
(3104106,'Arceburgo','MG',310044),
(3104205,'Arcos','MG',310066),
(3104304,'Areado','MG',310042),
(3104403,'Argirita','MG',310032),
(3104452,'Aricanduva','MG',310014),
(3104502,'Arinos','MG',310063),
(3104601,'Astolfo Dutra','MG',310032),
(3104700,'Ataléia','MG',310013),
(3104809,'Augusto de Lima','MG',310004),
(3100500,'Açucena','MG',310024),
(3104908,'Baependi','MG',310054),
(3105004,'Baldim','MG',310002),
(3105103,'Bambuí','MG',310066),
(3105202,'Bandeira','MG',310015),
(3105301,'Bandeira do Sul','MG',310051),
(3105608,'Barbacena','MG',310037),
(3105707,'Barra Longa','MG',310030),
(3105905,'Barroso','MG',310037),
(3105400,'Barão de Cocais','MG',310003),
(3105509,'Barão do Monte Alto','MG',310031),
(3106002,'Bela Vista de Minas','MG',310026),
(3106101,'Belmiro Braga','MG',310027),
(3106200,'Belo Horizonte','MG',310001),
(3106309,'Belo Oriente','MG',310024),
(3106408,'Belo Vale','MG',310038),
(3106507,'Berilo','MG',310017),
(3106655,'Berizal','MG',310008),
(3106606,'Bertópolis','MG',310019),
(3106705,'Betim','MG',310001),
(3106804,'Bias Fortes','MG',310027),
(3106903,'Bicas','MG',310035),
(3107000,'Biquinhas','MG',310070),
(3107109,'Boa Esperança','MG',310046),
(3107208,'Bocaina de Minas','MG',310027),
(3107307,'Bocaiúva','MG',310006),
(3107406,'Bom Despacho','MG',310067),
(3107505,'Bom Jardim de Minas','MG',310027),
(3107604,'Bom Jesus da Penha','MG',310041),
(3107703,'Bom Jesus do Amparo','MG',310005),
(3107802,'Bom Jesus do Galho','MG',310025),
(3107901,'Bom Repouso','MG',310050),
(3108008,'Bom Sucesso','MG',310043),
(3108107,'Bonfim','MG',310069),
(3108206,'Bonfinópolis de Minas','MG',310063),
(3108255,'Bonito de Minas','MG',310009),
(3108305,'Borda da Mata','MG',310050),
(3108404,'Botelhos','MG',310051),
(3108503,'Botumirim','MG',310006),
(3108552,'Brasilândia de Minas','MG',310062),
(3108602,'Brasília de Minas','MG',310006),
(3108909,'Brazópolis','MG',310052),
(3108800,'Braúnas','MG',310024),
(3109006,'Brumadinho','MG',310001),
(3108701,'Brás Pires','MG',310029),
(3109105,'Bueno Brandão','MG',310050),
(3109204,'Buenópolis','MG',310004),
(3109253,'Bugre','MG',310024),
(3109303,'Buritis','MG',310063),
(3109402,'Buritizeiro','MG',310010),
(3109451,'Cabeceira Grande','MG',310063),
(3109501,'Cabo Verde','MG',310044),
(3109808,'Cachoeira Dourada','MG',310060),
(3109600,'Cachoeira da Prata','MG',310002),
(3109709,'Cachoeira de Minas','MG',310050),
(3102704,'Cachoeira de Pajeú','MG',310018),
(3109907,'Caetanópolis','MG',310002),
(3110004,'Caeté','MG',310001),
(3110103,'Caiana','MG',310034),
(3110202,'Cajuri','MG',310033),
(3110301,'Caldas','MG',310051),
(3110400,'Camacho','MG',310065),
(3110509,'Camanducaia','MG',310050),
(3110707,'Cambuquira','MG',310045),
(3110608,'Cambuí','MG',310050),
(3110905,'Campanha','MG',310045),
(3110806,'Campanário','MG',310013),
(3111002,'Campestre','MG',310051),
(3111101,'Campina Verde','MG',310059),
(3111150,'Campo Azul','MG',310006),
(3111200,'Campo Belo','MG',310048),
(3111408,'Campo Florido','MG',310055),
(3111309,'Campo do Meio','MG',310042),
(3111507,'Campos Altos','MG',310056),
(3111606,'Campos Gerais','MG',310042),
(3111903,'Cana Verde','MG',310043),
(3111705,'Canaã','MG',310033),
(3112000,'Candeias','MG',310048),
(3112059,'Cantagalo','MG',310021),
(3111804,'Canápolis','MG',310059),
(3112109,'Caparaó','MG',310028),
(3112208,'Capela Nova','MG',310038),
(3112307,'Capelinha','MG',310014),
(3112406,'Capetinga','MG',310041),
(3112505,'Capim Branco','MG',310002),
(3112604,'Capinópolis','MG',310060),
(3112653,'Capitão Andrade','MG',310020),
(3112703,'Capitão Enéas','MG',310006),
(3112802,'Capitólio','MG',310049),
(3112901,'Caputira','MG',310028),
(3113107,'Caranaíba','MG',310038),
(3113206,'Carandaí','MG',310038),
(3113305,'Carangola','MG',310034),
(3113404,'Caratinga','MG',310025),
(3113008,'Caraí','MG',310013),
(3113503,'Carbonita','MG',310016),
(3113602,'Careaçu','MG',310050),
(3113701,'Carlos Chagas','MG',310013),
(3113909,'Carmo da Cachoeira','MG',310045),
(3114006,'Carmo da Mata','MG',310065),
(3114105,'Carmo de Minas','MG',310053),
(3114204,'Carmo do Cajuru','MG',310065),
(3114303,'Carmo do Paranaíba','MG',310062),
(3114402,'Carmo do Rio Claro','MG',310041),
(3113800,'Carmésia','MG',310005),
(3114501,'Carmópolis de Minas','MG',310069),
(3114550,'Carneirinho','MG',310058),
(3114600,'Carrancas','MG',310043),
(3114808,'Carvalhos','MG',310054),
(3114709,'Carvalhópolis','MG',310042),
(3114907,'Casa Grande','MG',310038),
(3115003,'Cascalho Rico','MG',310059),
(3115300,'Cataguases','MG',310032),
(3115359,'Catas Altas','MG',310003),
(3115409,'Catas Altas da Noruega','MG',310038),
(3115458,'Catuji','MG',310013),
(3115474,'Catuti','MG',310012),
(3115508,'Caxambu','MG',310054),
(3115607,'Cedro do Abaeté','MG',310070),
(3115706,'Central de Minas','MG',310022),
(3115805,'Centralina','MG',310059),
(3116001,'Chalé','MG',310028),
(3116159,'Chapada Gaúcha','MG',310011),
(3116100,'Chapada do Norte','MG',310014),
(3116209,'Chiador','MG',310027),
(3115904,'Chácara','MG',310027),
(3116308,'Cipotânea','MG',310037),
(3116407,'Claraval','MG',310041),
(3116506,'Claro dos Poções','MG',310006),
(3116605,'Cláudio','MG',310065),
(3116704,'Coimbra','MG',310033),
(3116803,'Coluna','MG',310021),
(3116902,'Comendador Gomes','MG',310057),
(3117009,'Comercinho','MG',310018),
(3117108,'Conceição da Aparecida','MG',310042),
(3115201,'Conceição da Barra de Minas','MG',310039),
(3117306,'Conceição das Alagoas','MG',310055),
(3117207,'Conceição das Pedras','MG',310052),
(3117405,'Conceição de Ipanema','MG',310028),
(3117504,'Conceição do Mato Dentro','MG',310002),
(3117603,'Conceição do Pará','MG',310065),
(3117702,'Conceição do Rio Verde','MG',310053),
(3117801,'Conceição dos Ouros','MG',310050),
(3117876,'Confins','MG',310001),
(3117900,'Congonhal','MG',310050),
(3118007,'Congonhas','MG',310038),
(3118106,'Congonhas do Norte','MG',310002),
(3118205,'Conquista','MG',310055),
(3118304,'Conselheiro Lafaiete','MG',310038),
(3118403,'Conselheiro Pena','MG',310020),
(3118502,'Consolação','MG',310050),
(3118601,'Contagem','MG',310001),
(3118700,'Coqueiral','MG',310046),
(3118809,'Coração de Jesus','MG',310006),
(3118908,'Cordisburgo','MG',310002),
(3119005,'Cordislândia','MG',310040),
(3119104,'Corinto','MG',310004),
(3119203,'Coroaci','MG',310020),
(3119302,'Coromandel','MG',310064),
(3119401,'Coronel Fabriciano','MG',310024),
(3119500,'Coronel Murta','MG',310017),
(3119609,'Coronel Pacheco','MG',310027),
(3119708,'Coronel Xavier Chaves','MG',310039),
(3120102,'Couto de Magalhães de Minas','MG',310016),
(3120201,'Cristais','MG',310048),
(3120409,'Cristiano Otoni','MG',310038),
(3120508,'Cristina','MG',310053),
(3120300,'Cristália','MG',310006),
(3120151,'Crisólita','MG',310019),
(3120607,'Crucilândia','MG',310069),
(3120706,'Cruzeiro da Fortaleza','MG',310064),
(3120805,'Cruzília','MG',310054),
(3120839,'Cuparaque','MG',310023),
(3120870,'Curral de Dentro','MG',310008),
(3120904,'Curvelo','MG',310004),
(3115102,'Cássia','MG',310041),
(3119807,'Córrego Danta','MG',310066),
(3119955,'Córrego Fundo','MG',310066),
(3120003,'Córrego Novo','MG',310025),
(3119906,'Córrego do Bom Jesus','MG',310050),
(3117836,'Cônego Marinho','MG',310009),
(3121001,'Datas','MG',310016),
(3121100,'Delfim Moreira','MG',310052),
(3121209,'Delfinópolis','MG',310041),
(3121258,'Delta','MG',310055),
(3121308,'Descoberto','MG',310035),
(3121407,'Desterro de Entre Rios','MG',310038),
(3121506,'Desterro do Melo','MG',310037),
(3121605,'Diamantina','MG',310016),
(3121704,'Diogo de Vasconcelos','MG',310030),
(3121803,'Dionísio','MG',310024),
(3122009,'Divino','MG',310034),
(3122108,'Divino das Laranjeiras','MG',310020),
(3122207,'Divinolândia de Minas','MG',310021),
(3121902,'Divinésia','MG',310029),
(3122306,'Divinópolis','MG',310065),
(3122355,'Divisa Alegre','MG',310018),
(3122405,'Divisa Nova','MG',310042),
(3122454,'Divisópolis','MG',310018),
(3122470,'Dom Bosco','MG',310063),
(3122504,'Dom Cavati','MG',310024),
(3122603,'Dom Joaquim','MG',310021),
(3122702,'Dom Silvério','MG',310030),
(3122801,'Dom Viçoso','MG',310053),
(3122900,'Dona Euzébia','MG',310032),
(3123007,'Dores de Campos','MG',310037),
(3123106,'Dores de Guanhães','MG',310021),
(3123205,'Dores do Indaiá','MG',310067),
(3123304,'Dores do Turvo','MG',310029),
(3123403,'Doresópolis','MG',310049),
(3123502,'Douradoquara','MG',310061),
(3123528,'Durandé','MG',310028),
(3123601,'Elói Mendes','MG',310040),
(3123700,'Engenheiro Caldas','MG',310020),
(3123809,'Engenheiro Navarro','MG',310006),
(3123858,'Entre Folhas','MG',310025),
(3123908,'Entre Rios de Minas','MG',310038),
(3124005,'Ervália','MG',310033),
(3124104,'Esmeraldas','MG',310001),
(3124203,'Espera Feliz','MG',310034),
(3124302,'Espinosa','MG',310012),
(3124401,'Espírito Santo do Dourado','MG',310050),
(3124500,'Estiva','MG',310050),
(3124609,'Estrela Dalva','MG',310036),
(3124708,'Estrela do Indaiá','MG',310067),
(3124807,'Estrela do Sul','MG',310061),
(3124906,'Eugenópolis','MG',310031),
(3125002,'Ewbank da Câmara','MG',310027),
(3125101,'Extrema','MG',310050),
(3125200,'Fama','MG',310042),
(3125309,'Faria Lemos','MG',310034),
(3125606,'Felisburgo','MG',310015),
(3125705,'Felixlândia','MG',310004),
(3125408,'Felício dos Santos','MG',310016),
(3125804,'Fernandes Tourinho','MG',310020),
(3125903,'Ferros','MG',310005),
(3125952,'Fervedouro','MG',310031),
(3126000,'Florestal','MG',310001),
(3126109,'Formiga','MG',310066),
(3126208,'Formoso','MG',310063),
(3126307,'Fortaleza de Minas','MG',310041),
(3126406,'Fortuna de Minas','MG',310002),
(3126505,'Francisco Badaró','MG',310017),
(3126604,'Francisco Dumont','MG',310006),
(3126703,'Francisco Sá','MG',310006),
(3126752,'Franciscópolis','MG',310013),
(3126802,'Frei Gaspar','MG',310013),
(3126901,'Frei Inocêncio','MG',310020),
(3126950,'Frei Lagonegro','MG',310021),
(3127008,'Fronteira','MG',310057),
(3127057,'Fronteira dos Vales','MG',310019),
(3127073,'Fruta de Leite','MG',310008),
(3127107,'Frutal','MG',310057),
(3127206,'Funilândia','MG',310002),
(3127305,'Galiléia','MG',310020),
(3127339,'Gameleiras','MG',310012),
(3127354,'Glaucilândia','MG',310006),
(3127370,'Goiabeira','MG',310020),
(3127388,'Goianá','MG',310027),
(3127503,'Gonzaga','MG',310020),
(3127404,'Gonçalves','MG',310052),
(3127602,'Gouveia','MG',310016),
(3127701,'Governador Valadares','MG',310020),
(3127909,'Grupiara','MG',310061),
(3127800,'Grão Mogol','MG',310006),
(3128006,'Guanhães','MG',310021),
(3128105,'Guapé','MG',310041),
(3128204,'Guaraciaba','MG',310030),
(3128253,'Guaraciama','MG',310006),
(3128402,'Guarani','MG',310029),
(3128303,'Guaranésia','MG',310044),
(3128501,'Guarará','MG',310035),
(3128600,'Guarda-Mor','MG',310062),
(3128709,'Guaxupé','MG',310044),
(3128808,'Guidoval','MG',310029),
(3128907,'Guimarânia','MG',310064),
(3129004,'Guiricema','MG',310029),
(3129103,'Gurinhatã','MG',310060),
(3129202,'Heliodora','MG',310050),
(3129301,'Iapu','MG',310024),
(3129400,'Ibertioga','MG',310037),
(3129608,'Ibiaí','MG',310010),
(3129657,'Ibiracatu','MG',310006),
(3129707,'Ibiraci','MG',310041),
(3129806,'Ibirité','MG',310001),
(3129905,'Ibitiúra de Minas','MG',310051),
(3130002,'Ibituruna','MG',310043),
(3129509,'Ibiá','MG',310056),
(3130051,'Icaraí de Minas','MG',310011),
(3130101,'Igarapé','MG',310001),
(3130200,'Igaratinga','MG',310068),
(3130309,'Iguatama','MG',310066),
(3130408,'Ijaci','MG',310043),
(3130507,'Ilicínea','MG',310046),
(3130556,'Imbé de Minas','MG',310025),
(3130606,'Inconfidentes','MG',310050),
(3130655,'Indaiabira','MG',310008),
(3130705,'Indianópolis','MG',310059),
(3130804,'Ingaí','MG',310043),
(3130903,'Inhapim','MG',310025),
(3131000,'Inhaúma','MG',310002),
(3131109,'Inimutaba','MG',310004),
(3131158,'Ipaba','MG',310024),
(3131208,'Ipanema','MG',310028),
(3131307,'Ipatinga','MG',310024),
(3131406,'Ipiaçu','MG',310060),
(3131505,'Ipuiúna','MG',310050),
(3131604,'Iraí de Minas','MG',310061),
(3131703,'Itabira','MG',310005),
(3131802,'Itabirinha','MG',310022),
(3131901,'Itabirito','MG',310003),
(3132008,'Itacambira','MG',310006),
(3132107,'Itacarambi','MG',310009),
(3132206,'Itaguara','MG',310069),
(3132305,'Itaipé','MG',310013),
(3132404,'Itajubá','MG',310052),
(3132503,'Itamarandiba','MG',310014),
(3132602,'Itamarati de Minas','MG',310032),
(3132701,'Itambacuri','MG',310013),
(3132800,'Itambé do Mato Dentro','MG',310005),
(3132909,'Itamogi','MG',310047),
(3133006,'Itamonte','MG',310053),
(3133105,'Itanhandu','MG',310053),
(3133204,'Itanhomi','MG',310020),
(3133303,'Itaobim','MG',310013),
(3133402,'Itapagipe','MG',310057),
(3133501,'Itapecerica','MG',310065),
(3133600,'Itapeva','MG',310050),
(3133709,'Itatiaiuçu','MG',310065),
(3133907,'Itaverava','MG',310038),
(3133758,'Itaú de Minas','MG',310041),
(3133808,'Itaúna','MG',310065),
(3134004,'Itinga','MG',310017),
(3134103,'Itueta','MG',310023),
(3134202,'Ituiutaba','MG',310060),
(3134301,'Itumirim','MG',310043),
(3134400,'Iturama','MG',310058),
(3134509,'Itutinga','MG',310043),
(3134608,'Jaboticatubas','MG',310001),
(3134707,'Jacinto','MG',310015),
(3134905,'Jacutinga','MG',310050),
(3134806,'Jacuí','MG',310047),
(3135001,'Jaguaraçu','MG',310024),
(3135076,'Jampruca','MG',310020),
(3135100,'Janaúba','MG',310007),
(3135209,'Januária','MG',310009),
(3135308,'Japaraíba','MG',310065),
(3135357,'Japonvar','MG',310006),
(3135050,'Jaíba','MG',310007),
(3135407,'Jeceaba','MG',310038),
(3135456,'Jenipapo de Minas','MG',310017),
(3135506,'Jequeri','MG',310030),
(3135605,'Jequitaí','MG',310006),
(3135704,'Jequitibá','MG',310002),
(3135803,'Jequitinhonha','MG',310015),
(3135902,'Jesuânia','MG',310053),
(3136108,'Joanésia','MG',310024),
(3136405,'Joaquim Felício','MG',310006),
(3136009,'Joaíma','MG',310015),
(3136504,'Jordânia','MG',310015),
(3136579,'Josenópolis','MG',310006),
(3136520,'José Gonçalves de Minas','MG',310017),
(3136553,'José Raydan','MG',310021),
(3136207,'João Monlevade','MG',310026),
(3136306,'João Pinheiro','MG',310062),
(3136652,'Juatuba','MG',310001),
(3136702,'Juiz de Fora','MG',310027),
(3136801,'Juramento','MG',310006),
(3136900,'Juruaia','MG',310044),
(3136959,'Juvenília','MG',310009),
(3137007,'Ladainha','MG',310013),
(3137106,'Lagamar','MG',310062),
(3137403,'Lagoa Dourada','MG',310039),
(3137502,'Lagoa Formosa','MG',310062),
(3137536,'Lagoa Grande','MG',310062),
(3137601,'Lagoa Santa','MG',310001),
(3137205,'Lagoa da Prata','MG',310065),
(3137304,'Lagoa dos Patos','MG',310006),
(3137700,'Lajinha','MG',310028),
(3137809,'Lambari','MG',310053),
(3137908,'Lamim','MG',310038),
(3138005,'Laranjal','MG',310032),
(3138104,'Lassance','MG',310010),
(3138203,'Lavras','MG',310043),
(3138302,'Leandro Ferreira','MG',310065),
(3138351,'Leme do Prado','MG',310014),
(3138401,'Leopoldina','MG',310032),
(3138500,'Liberdade','MG',310027),
(3138609,'Lima Duarte','MG',310027),
(3138625,'Limeira do Oeste','MG',310058),
(3138658,'Lontra','MG',310006),
(3138674,'Luisburgo','MG',310028),
(3138682,'Luislândia','MG',310006),
(3138708,'Luminárias','MG',310043),
(3138807,'Luz','MG',310067),
(3138906,'Machacalis','MG',310019),
(3139003,'Machado','MG',310042),
(3139102,'Madre de Deus de Minas','MG',310039),
(3139201,'Malacacheta','MG',310013),
(3139250,'Mamonas','MG',310012),
(3139300,'Manga','MG',310007),
(3139409,'Manhuaçu','MG',310028),
(3139508,'Manhumirim','MG',310028),
(3139607,'Mantena','MG',310022),
(3139805,'Mar de Espanha','MG',310035),
(3139706,'Maravilhas','MG',310068),
(3139904,'Maria da Fé','MG',310052),
(3140001,'Mariana','MG',310003),
(3140100,'Marilac','MG',310020),
(3140209,'Maripá de Minas','MG',310035),
(3140308,'Marliéria','MG',310024),
(3140407,'Marmelópolis','MG',310052),
(3140506,'Martinho Campos','MG',310067),
(3140530,'Martins Soares','MG',310028),
(3140555,'Mata Verde','MG',310015),
(3140605,'Materlândia','MG',310021),
(3140704,'Mateus Leme','MG',310001),
(3171501,'Mathias Lobato','MG',310020),
(3140803,'Matias Barbosa','MG',310027),
(3140852,'Matias Cardoso','MG',310007),
(3140902,'Matipó','MG',310028),
(3141009,'Mato Verde','MG',310012),
(3141108,'Matozinhos','MG',310002),
(3141207,'Matutina','MG',310062),
(3141306,'Medeiros','MG',310066),
(3141405,'Medina','MG',310018),
(3141504,'Mendes Pimentel','MG',310022),
(3141603,'Mercês','MG',310029),
(3141702,'Mesquita','MG',310024),
(3141801,'Minas Novas','MG',310014),
(3141900,'Minduri','MG',310054),
(3142007,'Mirabela','MG',310006),
(3142106,'Miradouro','MG',310031),
(3142254,'Miravânia','MG',310007),
(3142205,'Miraí','MG',310031),
(3142304,'Moeda','MG',310001),
(3142403,'Moema','MG',310067),
(3142502,'Monjolos','MG',310004),
(3142601,'Monsenhor Paulo','MG',310040),
(3142700,'Montalvânia','MG',310009),
(3142809,'Monte Alegre de Minas','MG',310059),
(3142908,'Monte Azul','MG',310012),
(3143005,'Monte Belo','MG',310044),
(3143104,'Monte Carmelo','MG',310061),
(3143153,'Monte Formoso','MG',310013),
(3143203,'Monte Santo de Minas','MG',310047),
(3143401,'Monte Sião','MG',310050),
(3143302,'Montes Claros','MG',310006),
(3143450,'Montezuma','MG',310012),
(3143500,'Morada Nova de Minas','MG',310070),
(3143609,'Morro da Garça','MG',310004),
(3143708,'Morro do Pilar','MG',310002),
(3143807,'Munhoz','MG',310050),
(3143906,'Muriaé','MG',310031),
(3144003,'Mutum','MG',310028),
(3144102,'Muzambinho','MG',310044),
(3140159,'Mário Campos','MG',310001),
(3144201,'Nacip Raydan','MG',310020),
(3144300,'Nanuque','MG',310013),
(3144359,'Naque','MG',310024),
(3144375,'Natalândia','MG',310063),
(3144409,'Natércia','MG',310050),
(3144508,'Nazareno','MG',310039),
(3144607,'Nepomuceno','MG',310043),
(3144656,'Ninheira','MG',310008),
(3144672,'Nova Belém','MG',310022),
(3144706,'Nova Era','MG',310026),
(3144805,'Nova Lima','MG',310001),
(3144904,'Nova Módica','MG',310013),
(3145000,'Nova Ponte','MG',310055),
(3145059,'Nova Porteirinha','MG',310007),
(3145109,'Nova Resende','MG',310044),
(3145208,'Nova Serrana','MG',310065),
(3136603,'Nova União','MG',310001),
(3145307,'Novo Cruzeiro','MG',310013),
(3145356,'Novo Oriente de Minas','MG',310013),
(3145372,'Novorizonte','MG',310008),
(3145406,'Olaria','MG',310027),
(3145455,'Olhos-d''Água','MG',310006),
(3145604,'Oliveira','MG',310069),
(3145703,'Oliveira Fortes','MG',310027),
(3145505,'Olímpio Noronha','MG',310053),
(3145802,'Onça de Pitangui','MG',310068),
(3145851,'Oratórios','MG',310030),
(3145877,'Orizânia','MG',310034),
(3145901,'Ouro Branco','MG',310038),
(3146008,'Ouro Fino','MG',310050),
(3146107,'Ouro Preto','MG',310003),
(3146206,'Ouro Verde de Minas','MG',310013),
(3146255,'Padre Carvalho','MG',310008),
(3146305,'Padre Paraíso','MG',310013),
(3146552,'Pai Pedro','MG',310007),
(3146404,'Paineiras','MG',310070),
(3146503,'Pains','MG',310066),
(3146602,'Paiva','MG',310027),
(3146701,'Palma','MG',310032),
(3146750,'Palmópolis','MG',310015),
(3146909,'Papagaios','MG',310068),
(3147006,'Paracatu','MG',310062),
(3147204,'Paraguaçu','MG',310042),
(3147303,'Paraisópolis','MG',310052),
(3147402,'Paraopeba','MG',310002),
(3147105,'Pará de Minas','MG',310068),
(3147600,'Passa Quatro','MG',310053),
(3147709,'Passa Tempo','MG',310069),
(3147808,'Passa Vinte','MG',310027),
(3147501,'Passabém','MG',310005),
(3147907,'Passos','MG',310041),
(3147956,'Patis','MG',310006),
(3148004,'Patos de Minas','MG',310062),
(3148103,'Patrocínio','MG',310064),
(3148202,'Patrocínio do Muriaé','MG',310031),
(3148301,'Paula Cândido','MG',310033),
(3148400,'Paulistas','MG',310021),
(3148509,'Pavão','MG',310013),
(3148707,'Pedra Azul','MG',310018),
(3148756,'Pedra Bonita','MG',310034),
(3149002,'Pedra Dourada','MG',310034),
(3148806,'Pedra do Anta','MG',310033),
(3148905,'Pedra do Indaiá','MG',310065),
(3149101,'Pedralva','MG',310052),
(3149150,'Pedras de Maria da Cruz','MG',310009),
(3149200,'Pedrinópolis','MG',310056),
(3149309,'Pedro Leopoldo','MG',310001),
(3149408,'Pedro Teixeira','MG',310027),
(3149507,'Pequeri','MG',310035),
(3149606,'Pequi','MG',310068),
(3149705,'Perdigão','MG',310065),
(3149804,'Perdizes','MG',310056),
(3149903,'Perdões','MG',310043),
(3149952,'Periquito','MG',310024),
(3150000,'Pescador','MG',310013),
(3148608,'Peçanha','MG',310021),
(3150109,'Piau','MG',310027),
(3150158,'Piedade de Caratinga','MG',310025),
(3150208,'Piedade de Ponte Nova','MG',310030),
(3150307,'Piedade do Rio Grande','MG',310039),
(3150406,'Piedade dos Gerais','MG',310069),
(3150505,'Pimenta','MG',310066),
(3150539,'Pingo-d''Água','MG',310024),
(3150570,'Pintópolis','MG',310011),
(3150604,'Piracema','MG',310069),
(3150703,'Pirajuba','MG',310057),
(3150802,'Piranga','MG',310038),
(3151008,'Piranguinho','MG',310052),
(3150901,'Piranguçu','MG',310052),
(3151107,'Pirapetinga','MG',310036),
(3151206,'Pirapora','MG',310010),
(3151305,'Piraúba','MG',310029),
(3151404,'Pitangui','MG',310065),
(3151503,'Piumhi','MG',310049),
(3151602,'Planura','MG',310057),
(3151909,'Pocrane','MG',310028),
(3152006,'Pompéu','MG',310067),
(3152105,'Ponte Nova','MG',310030),
(3152131,'Ponto Chique','MG',310010),
(3152170,'Ponto dos Volantes','MG',310013),
(3152204,'Porteirinha','MG',310007),
(3152303,'Porto Firme','MG',310033),
(3152402,'Poté','MG',310013),
(3152501,'Pouso Alegre','MG',310050),
(3152600,'Pouso Alto','MG',310053),
(3151701,'Poço Fundo','MG',310042),
(3151800,'Poços de Caldas','MG',310051),
(3152709,'Prados','MG',310039),
(3152808,'Prata','MG',310059),
(3153004,'Pratinha','MG',310056),
(3152907,'Pratápolis','MG',310041),
(3153103,'Presidente Bernardes','MG',310033),
(3153202,'Presidente Juscelino','MG',310004),
(3153301,'Presidente Kubitschek','MG',310016),
(3153400,'Presidente Olegário','MG',310062),
(3153608,'Prudente de Morais','MG',310002),
(3153707,'Quartel Geral','MG',310067),
(3153806,'Queluzito','MG',310038),
(3153905,'Raposos','MG',310001),
(3154002,'Raul Soares','MG',310025),
(3154101,'Recreio','MG',310032),
(3154150,'Reduto','MG',310028),
(3154200,'Resende Costa','MG',310039),
(3154309,'Resplendor','MG',310023),
(3154408,'Ressaquinha','MG',310037),
(3154457,'Riachinho','MG',310063),
(3154507,'Riacho dos Machados','MG',310007),
(3154705,'Ribeirão Vermelho','MG',310043),
(3154606,'Ribeirão das Neves','MG',310001),
(3154804,'Rio Acima','MG',310001),
(3154903,'Rio Casca','MG',310030),
(3155009,'Rio Doce','MG',310030),
(3155207,'Rio Espera','MG',310038),
(3155306,'Rio Manso','MG',310069),
(3155405,'Rio Novo','MG',310027),
(3155504,'Rio Paranaíba','MG',310062),
(3155603,'Rio Pardo de Minas','MG',310008),
(3155702,'Rio Piracicaba','MG',310026),
(3155801,'Rio Pomba','MG',310029),
(3155900,'Rio Preto','MG',310027),
(3156007,'Rio Vermelho','MG',310021),
(3155108,'Rio do Prado','MG',310015),
(3156106,'Ritápolis','MG',310039),
(3156205,'Rochedo de Minas','MG',310035),
(3156304,'Rodeiro','MG',310029),
(3156403,'Romaria','MG',310061),
(3156452,'Rosário da Limeira','MG',310031),
(3156502,'Rubelita','MG',310008),
(3156601,'Rubim','MG',310015),
(3156700,'Sabará','MG',310001),
(3156809,'Sabinópolis','MG',310021),
(3156908,'Sacramento','MG',310055),
(3157005,'Salinas','MG',310008),
(3157104,'Salto da Divisa','MG',310015),
(3157203,'Santa Bárbara','MG',310003),
(3157252,'Santa Bárbara do Leste','MG',310025),
(3157278,'Santa Bárbara do Monte Verde','MG',310027),
(3157302,'Santa Bárbara do Tugúrio','MG',310037),
(3157336,'Santa Cruz de Minas','MG',310039),
(3157377,'Santa Cruz de Salinas','MG',310008),
(3157401,'Santa Cruz do Escalvado','MG',310030),
(3157500,'Santa Efigênia de Minas','MG',310020),
(3157609,'Santa Fé de Minas','MG',310010),
(3157658,'Santa Helena de Minas','MG',310019),
(3157708,'Santa Juliana','MG',310055),
(3157807,'Santa Luzia','MG',310001),
(3157906,'Santa Margarida','MG',310028),
(3158003,'Santa Maria de Itabira','MG',310005),
(3158102,'Santa Maria do Salto','MG',310015),
(3158201,'Santa Maria do Suaçuí','MG',310021),
(3159209,'Santa Rita de Caldas','MG',310051),
(3159407,'Santa Rita de Ibitipoca','MG',310037),
(3159308,'Santa Rita de Jacutinga','MG',310027),
(3159357,'Santa Rita de Minas','MG',310025),
(3159506,'Santa Rita do Itueto','MG',310023),
(3159605,'Santa Rita do Sapucaí','MG',310050),
(3159704,'Santa Rosa da Serra','MG',310056),
(3159803,'Santa Vitória','MG',310060),
(3158300,'Santana da Vargem','MG',310046),
(3158409,'Santana de Cataguases','MG',310032),
(3158508,'Santana de Pirapama','MG',310002),
(3158607,'Santana do Deserto','MG',310027),
(3158706,'Santana do Garambéu','MG',310037),
(3158805,'Santana do Jacaré','MG',310048),
(3158904,'Santana do Manhuaçu','MG',310028),
(3158953,'Santana do Paraíso','MG',310024),
(3159001,'Santana do Riacho','MG',310002),
(3159100,'Santana dos Montes','MG',310038),
(3159902,'Santo Antônio do Amparo','MG',310043),
(3160009,'Santo Antônio do Aventureiro','MG',310036),
(3160108,'Santo Antônio do Grama','MG',310030),
(3160207,'Santo Antônio do Itambé','MG',310016),
(3160306,'Santo Antônio do Jacinto','MG',310015),
(3160405,'Santo Antônio do Monte','MG',310065),
(3160454,'Santo Antônio do Retiro','MG',310012),
(3160504,'Santo Antônio do Rio Abaixo','MG',310005),
(3160603,'Santo Hipólito','MG',310004),
(3160702,'Santos Dumont','MG',310027),
(3165404,'Sapucaí-Mirim','MG',310052),
(3165503,'Sardoá','MG',310020),
(3165537,'Sarzedo','MG',310001),
(3165560,'Sem-Peixe','MG',310030),
(3165578,'Senador Amaral','MG',310050),
(3165602,'Senador Cortes','MG',310035),
(3165701,'Senador Firmino','MG',310029),
(3165800,'Senador José Bento','MG',310050),
(3165909,'Senador Modestino Gonçalves','MG',310016),
(3166006,'Senhora de Oliveira','MG',310038),
(3166105,'Senhora do Porto','MG',310021),
(3166204,'Senhora dos Remédios','MG',310037),
(3166303,'Sericita','MG',310030),
(3166402,'Seritinga','MG',310054),
(3166501,'Serra Azul de Minas','MG',310016),
(3166600,'Serra da Saudade','MG',310067),
(3166808,'Serra do Salitre','MG',310064),
(3166709,'Serra dos Aimorés','MG',310013),
(3166907,'Serrania','MG',310042),
(3167004,'Serranos','MG',310054),
(3166956,'Serranópolis de Minas','MG',310007),
(3167103,'Serro','MG',310016),
(3167202,'Sete Lagoas','MG',310002),
(3165552,'Setubinha','MG',310013),
(3167301,'Silveirânia','MG',310029),
(3167400,'Silvianópolis','MG',310050),
(3167608,'Simonésia','MG',310028),
(3167509,'Simão Pereira','MG',310027),
(3167707,'Sobrália','MG',310020),
(3167806,'Soledade de Minas','MG',310053),
(3160801,'São Bento Abade','MG',310045),
(3160900,'São Brás do Suaçuí','MG',310038),
(3160959,'São Domingos das Dores','MG',310025),
(3161007,'São Domingos do Prata','MG',310026),
(3161106,'São Francisco','MG',310011),
(3161205,'São Francisco de Paula','MG',310069),
(3161304,'São Francisco de Sales','MG',310058),
(3161403,'São Francisco do Glória','MG',310031),
(3161056,'São Félix de Minas','MG',310022),
(3161502,'São Geraldo','MG',310029),
(3161601,'São Geraldo da Piedade','MG',310020),
(3161650,'São Geraldo do Baixio','MG',310020),
(3161700,'São Gonçalo do Abaeté','MG',310062),
(3161809,'São Gonçalo do Pará','MG',310065),
(3161908,'São Gonçalo do Rio Abaixo','MG',310026),
(3125507,'São Gonçalo do Rio Preto','MG',310016),
(3162005,'São Gonçalo do Sapucaí','MG',310040),
(3162104,'São Gotardo','MG',310062),
(3162922,'São Joaquim de Bicas','MG',310001),
(3162948,'São José da Barra','MG',310041),
(3162955,'São José da Lapa','MG',310001),
(3163003,'São José da Safira','MG',310020),
(3163102,'São José da Varginha','MG',310068),
(3163201,'São José do Alegre','MG',310052),
(3163300,'São José do Divino','MG',310013),
(3163409,'São José do Goiabal','MG',310024),
(3163508,'São José do Jacuri','MG',310021),
(3163607,'São José do Mantimento','MG',310028),
(3162203,'São João Batista do Glória','MG',310041),
(3162807,'São João Evangelista','MG',310021),
(3162906,'São João Nepomuceno','MG',310035),
(3162252,'São João da Lagoa','MG',310006),
(3162302,'São João da Mata','MG',310050),
(3162401,'São João da Ponte','MG',310006),
(3162450,'São João das Missões','MG',310009),
(3162500,'São João del Rei','MG',310039),
(3162559,'São João do Manhuaçu','MG',310028),
(3162575,'São João do Manteninha','MG',310022),
(3162609,'São João do Oriente','MG',310024),
(3162658,'São João do Pacuí','MG',310006),
(3162708,'São João do Paraíso','MG',310008),
(3163706,'São Lourenço','MG',310053),
(3163805,'São Miguel do Anta','MG',310033),
(3163904,'São Pedro da União','MG',310044),
(3164100,'São Pedro do Suaçuí','MG',310021),
(3164001,'São Pedro dos Ferros','MG',310030),
(3164209,'São Romão','MG',310011),
(3164308,'São Roque de Minas','MG',310049),
(3164407,'São Sebastião da Bela Vista','MG',310050),
(3164431,'São Sebastião da Vargem Alegre','MG',310031),
(3164472,'São Sebastião do Anta','MG',310025),
(3164506,'São Sebastião do Maranhão','MG',310021),
(3164605,'São Sebastião do Oeste','MG',310065),
(3164704,'São Sebastião do Paraíso','MG',310047),
(3164803,'São Sebastião do Rio Preto','MG',310005),
(3164902,'São Sebastião do Rio Verde','MG',310053),
(3165008,'São Tiago','MG',310039),
(3165107,'São Tomás de Aquino','MG',310047),
(3165206,'São Tomé das Letras','MG',310045),
(3165305,'São Vicente de Minas','MG',310039),
(3167905,'Tabuleiro','MG',310029),
(3168002,'Taiobeiras','MG',310008),
(3168051,'Taparuba','MG',310028),
(3168101,'Tapira','MG',310056),
(3168200,'Tapiraí','MG',310066),
(3168309,'Taquaraçu de Minas','MG',310001),
(3168408,'Tarumirim','MG',310020),
(3168507,'Teixeiras','MG',310033),
(3168606,'Teófilo Otoni','MG',310013),
(3168705,'Timóteo','MG',310024),
(3168804,'Tiradentes','MG',310039),
(3168903,'Tiros','MG',310062),
(3169000,'Tocantins','MG',310029),
(3169059,'Tocos do Moji','MG',310050),
(3169109,'Toledo','MG',310050),
(3169208,'Tombos','MG',310034),
(3169307,'Três Corações','MG',310045),
(3169356,'Três Marias','MG',310004),
(3169406,'Três Pontas','MG',310046),
(3169505,'Tumiritinga','MG',310020),
(3169604,'Tupaciguara','MG',310059),
(3169703,'Turmalina','MG',310014),
(3169802,'Turvolândia','MG',310050),
(3170057,'Ubaporanga','MG',310025),
(3170008,'Ubaí','MG',310011),
(3170107,'Uberaba','MG',310055),
(3170206,'Uberlândia','MG',310059),
(3169901,'Ubá','MG',310029),
(3170305,'Umburatiba','MG',310019),
(3170404,'Unaí','MG',310063),
(3170438,'União de Minas','MG',310058),
(3170479,'Uruana de Minas','MG',310063),
(3170529,'Urucuia','MG',310063),
(3170503,'Urucânia','MG',310030),
(3170578,'Vargem Alegre','MG',310025),
(3170602,'Vargem Bonita','MG',310049),
(3170651,'Vargem Grande do Rio Pardo','MG',310008),
(3170701,'Varginha','MG',310040),
(3170750,'Varjão de Minas','MG',310062),
(3170909,'Varzelândia','MG',310006),
(3171006,'Vazante','MG',310062),
(3171030,'Verdelândia','MG',310007),
(3171071,'Veredinha','MG',310014),
(3171154,'Vermelho Novo','MG',310025),
(3171105,'Veríssimo','MG',310055),
(3171204,'Vespasiano','MG',310001),
(3171402,'Vieiras','MG',310031),
(3171600,'Virgem da Lapa','MG',310017),
(3171808,'Virginópolis','MG',310021),
(3171907,'Virgolândia','MG',310020),
(3171709,'Virgínia','MG',310053),
(3172004,'Visconde do Rio Branco','MG',310029),
(3171303,'Viçosa','MG',310033),
(3172103,'Volta Grande','MG',310036),
(3170800,'Várzea da Palma','MG',310010),
(3172202,'Wenceslau Braz','MG',310052),
(3100609,'Água Boa','MG',310014),
(3100708,'Água Comprida','MG',310055),
(3100906,'Águas Formosas','MG',310019),
(3101003,'Águas Vermelhas','MG',310018),
(5000252,'Alcinópolis','MS',500004),
(5000609,'Amambai','MS',500009),
(5000708,'Anastácio','MS',500012),
(5000807,'Anaurilândia','MS',500007),
(5000856,'Angélica','MS',500007),
(5000906,'Antônio João','MS',500008),
(5001003,'Aparecida do Taboado','MS',500003),
(5001102,'Aquidauana','MS',500012),
(5001243,'Aral Moreira','MS',500008),
(5001508,'Bandeirantes','MS',500001),
(5001904,'Bataguassu','MS',500002),
(5002001,'Batayporã','MS',500007),
(5002100,'Bela Vista','MS',500011),
(5002159,'Bodoquena','MS',500012),
(5002209,'Bonito','MS',500011),
(5002308,'Brasilândia','MS',500002),
(5002407,'Caarapó','MS',500005),
(5002605,'Camapuã','MS',500001),
(5002704,'Campo Grande','MS',500001),
(5002803,'Caracol','MS',500011),
(5002902,'Cassilândia','MS',500003),
(5002951,'Chapadão do Sul','MS',500003),
(5003108,'Corguinho','MS',500001),
(5003157,'Coronel Sapucaia','MS',500009),
(5003207,'Corumbá','MS',500010),
(5003256,'Costa Rica','MS',500004),
(5003306,'Coxim','MS',500004),
(5003454,'Deodápolis','MS',500005),
(5003488,'Dois Irmãos do Buriti','MS',500001),
(5003504,'Douradina','MS',500005),
(5003702,'Dourados','MS',500005),
(5003751,'Eldorado','MS',500006),
(5003900,'Figueirão','MS',500004),
(5003801,'Fátima do Sul','MS',500005),
(5004007,'Glória de Dourados','MS',500005),
(5004106,'Guia Lopes da Laguna','MS',500011),
(5004304,'Iguatemi','MS',500006),
(5004403,'Inocência','MS',500003),
(5004502,'Itaporã','MS',500005),
(5004601,'Itaquiraí','MS',500006),
(5004700,'Ivinhema','MS',500007),
(5004809,'Japorã','MS',500006),
(5004908,'Jaraguari','MS',500001),
(5005004,'Jardim','MS',500011),
(5005103,'Jateí','MS',500005),
(5005152,'Juti','MS',500005),
(5005202,'Ladário','MS',500010),
(5005251,'Laguna Carapã','MS',500005),
(5005400,'Maracaju','MS',500005),
(5005608,'Miranda','MS',500012),
(5005681,'Mundo Novo','MS',500006),
(5005707,'Naviraí','MS',500006),
(5005806,'Nioaque','MS',500011),
(5006002,'Nova Alvorada do Sul','MS',500001),
(5006200,'Nova Andradina','MS',500007),
(5006259,'Novo Horizonte do Sul','MS',500007),
(5006309,'Paranaíba','MS',500003),
(5006358,'Paranhos','MS',500009),
(5006275,'Paraíso das Águas','MS',500003),
(5006408,'Pedro Gomes','MS',500004),
(5006606,'Ponta Porã','MS',500008),
(5006903,'Porto Murtinho','MS',500011),
(5007109,'Ribas do Rio Pardo','MS',500001),
(5007208,'Rio Brilhante','MS',500005),
(5007307,'Rio Negro','MS',500001),
(5007406,'Rio Verde de Mato Grosso','MS',500004),
(5007505,'Rochedo','MS',500001),
(5007554,'Santa Rita do Pardo','MS',500002),
(5007802,'Selvíria','MS',500002),
(5007703,'Sete Quedas','MS',500009),
(5007901,'Sidrolândia','MS',500001),
(5007935,'Sonora','MS',500004),
(5007695,'São Gabriel do Oeste','MS',500001),
(5007950,'Tacuru','MS',500009),
(5007976,'Taquarussu','MS',500007),
(5008008,'Terenos','MS',500001),
(5008305,'Três Lagoas','MS',500002),
(5008404,'Vicentina','MS',500005),
(5000203,'Água Clara','MS',500002),
(5100102,'Acorizal','MT',510001),
(5100250,'Alta Floresta','MT',510010),
(5100300,'Alto Araguaia','MT',510016),
(5100359,'Alto Boa Vista','MT',510014),
(5100409,'Alto Garças','MT',510016),
(5100508,'Alto Paraguai','MT',510003),
(5100607,'Alto Taquari','MT',510016),
(5100805,'Apiacás','MT',510010),
(5101001,'Araguaiana','MT',510013),
(5101209,'Araguainha','MT',510016),
(5101258,'Araputanga','MT',510006),
(5101308,'Arenápolis','MT',510003),
(5101407,'Aripuanã','MT',510009),
(5101704,'Barra do Bugres','MT',510002),
(5101803,'Barra do Garças','MT',510013),
(5101605,'Barão de Melgaço','MT',510001),
(5101837,'Boa Esperança do Norte','MT',510008),
(5101852,'Bom Jesus do Araguaia','MT',510014),
(5101902,'Brasnorte','MT',510002),
(5102603,'Campinápolis','MT',510015),
(5102637,'Campo Novo do Parecis','MT',510002),
(5102678,'Campo Verde','MT',510001),
(5102686,'Campos de Júlio','MT',510005),
(5102694,'Canabrava do Norte','MT',510014),
(5102702,'Canarana','MT',510015),
(5102793,'Carlinda','MT',510010),
(5102850,'Castanheira','MT',510009),
(5103007,'Chapada dos Guimarães','MT',510001),
(5103056,'Cláudia','MT',510007),
(5103106,'Cocalinho','MT',510015),
(5103254,'Colniza','MT',510009),
(5103205,'Colíder','MT',510007),
(5103304,'Comodoro','MT',510005),
(5103353,'Confresa','MT',510014),
(5103361,'Conquista D''Oeste','MT',510005),
(5103379,'Cotriguaçu','MT',510009),
(5103403,'Cuiabá','MT',510001),
(5103437,'Curvelândia','MT',510004),
(5102504,'Cáceres','MT',510004),
(5103452,'Denise','MT',510002),
(5103502,'Diamantino','MT',510003),
(5103601,'Dom Aquino','MT',510018),
(5103700,'Feliz Natal','MT',510007),
(5103809,'Figueirópolis D''Oeste','MT',510006),
(5103858,'Gaúcha do Norte','MT',510015),
(5103908,'General Carneiro','MT',510013),
(5103957,'Glória D''Oeste','MT',510006),
(5104104,'Guarantã do Norte','MT',510011),
(5104203,'Guiratinga','MT',510016),
(5104500,'Indiavaí','MT',510006),
(5104526,'Ipiranga do Norte','MT',510008),
(5104542,'Itanhangá','MT',510008),
(5104559,'Itaúba','MT',510007),
(5104609,'Itiquira','MT',510016),
(5104807,'Jaciara','MT',510018),
(5104906,'Jangada','MT',510001),
(5105002,'Jauru','MT',510006),
(5105101,'Juara','MT',510012),
(5105176,'Juruena','MT',510009),
(5105200,'Juscimeira','MT',510018),
(5105150,'Juína','MT',510009),
(5105234,'Lambari D''Oeste','MT',510004),
(5105259,'Lucas do Rio Verde','MT',510008),
(5105309,'Luciara','MT',510014),
(5105580,'Marcelândia','MT',510007),
(5105606,'Matupá','MT',510011),
(5105622,'Mirassol d''Oeste','MT',510006),
(5105903,'Nobres','MT',510001),
(5106000,'Nortelândia','MT',510003),
(5106109,'Nossa Senhora do Livramento','MT',510001),
(5106158,'Nova Bandeirantes','MT',510010),
(5106208,'Nova Brasilândia','MT',510001),
(5106216,'Nova Canaã do Norte','MT',510007),
(5108808,'Nova Guarita','MT',510007),
(5106182,'Nova Lacerda','MT',510005),
(5108857,'Nova Marilândia','MT',510003),
(5108907,'Nova Maringá','MT',510003),
(5108956,'Nova Monte Verde','MT',510010),
(5106224,'Nova Mutum','MT',510008),
(5106174,'Nova Nazaré','MT',510015),
(5106232,'Nova Olímpia','MT',510002),
(5106190,'Nova Santa Helena','MT',510007),
(5106240,'Nova Ubiratã','MT',510008),
(5106257,'Nova Xavantina','MT',510013),
(5106273,'Novo Horizonte do Norte','MT',510012),
(5106265,'Novo Mundo','MT',510011),
(5106315,'Novo Santo Antônio','MT',510014),
(5106281,'Novo São Joaquim','MT',510013),
(5106307,'Paranatinga','MT',510017),
(5106299,'Paranaíta','MT',510010),
(5106372,'Pedra Preta','MT',510016),
(5106422,'Peixoto de Azevedo','MT',510011),
(5106455,'Planalto da Serra','MT',510001),
(5106505,'Poconé','MT',510001),
(5106653,'Pontal do Araguaia','MT',510013),
(5106703,'Ponte Branca','MT',510013),
(5106752,'Pontes e Lacerda','MT',510005),
(5106778,'Porto Alegre do Norte','MT',510014),
(5106828,'Porto Esperidião','MT',510006),
(5106851,'Porto Estrela','MT',510002),
(5106802,'Porto dos Gaúchos','MT',510012),
(5107008,'Poxoréu','MT',510017),
(5107040,'Primavera do Leste','MT',510017),
(5107065,'Querência','MT',510015),
(5107156,'Reserva do Cabaçal','MT',510006),
(5107180,'Ribeirão Cascalheira','MT',510015),
(5107198,'Ribeirãozinho','MT',510013),
(5107206,'Rio Branco','MT',510004),
(5107578,'Rondolândia','MT',510009),
(5107602,'Rondonópolis','MT',510016),
(5107701,'Rosário Oeste','MT',510001),
(5107750,'Salto do Céu','MT',510004),
(5107248,'Santa Carmem','MT',510007),
(5107743,'Santa Cruz do Xingu','MT',510014),
(5107768,'Santa Rita do Trivelato','MT',510008),
(5107776,'Santa Terezinha','MT',510014),
(5107263,'Santo Afonso','MT',510003),
(5107800,'Santo Antônio de Leverger','MT',510001),
(5107792,'Santo Antônio do Leste','MT',510017),
(5107875,'Sapezal','MT',510002),
(5107883,'Serra Nova Dourada','MT',510014),
(5107909,'Sinop','MT',510007),
(5107925,'Sorriso','MT',510008),
(5107859,'São Félix do Araguaia','MT',510014),
(5107297,'São José do Povo','MT',510016),
(5107305,'São José do Rio Claro','MT',510003),
(5107354,'São José do Xingu','MT',510014),
(5107107,'São José dos Quatro Marcos','MT',510006),
(5107404,'São Pedro da Cipa','MT',510018),
(5107941,'Tabaporã','MT',510012),
(5107958,'Tangará da Serra','MT',510002),
(5108006,'Tapurah','MT',510008),
(5108055,'Terra Nova do Norte','MT',510007),
(5108105,'Tesouro','MT',510016),
(5108204,'Torixoréu','MT',510013),
(5108303,'União do Sul','MT',510007),
(5108352,'Vale de São Domingos','MT',510005),
(5108501,'Vera','MT',510008),
(5105507,'Vila Bela da Santíssima Trindade','MT',510005),
(5108600,'Vila Rica','MT',510014),
(5108402,'Várzea Grande','MT',510001),
(5100201,'Água Boa','MT',510015),
(1500107,'Abaetetuba','PA',150003),
(1500131,'Abel Figueiredo','PA',150009),
(1500206,'Acará','PA',150001),
(1500305,'Afuá','PA',150020),
(1500404,'Alenquer','PA',150015),
(1500503,'Almeirim','PA',150019),
(1500602,'Altamira','PA',150018),
(1500701,'Anajás','PA',150020),
(1500800,'Ananindeua','PA',150001),
(1500859,'Anapu','PA',150018),
(1500909,'Augusto Corrêa','PA',150005),
(1500958,'Aurora do Pará','PA',150007),
(1501006,'Aveiro','PA',150016),
(1501105,'Bagre','PA',150020),
(1501204,'Baião','PA',150011),
(1501253,'Bannach','PA',150012),
(1501303,'Barcarena','PA',150001),
(1501451,'Belterra','PA',150015),
(1501402,'Belém','PA',150001),
(1501501,'Benevides','PA',150001),
(1501576,'Bom Jesus do Tocantins','PA',150009),
(1501600,'Bonito','PA',150006),
(1501709,'Bragança','PA',150005),
(1501725,'Brasil Novo','PA',150018),
(1501758,'Brejo Grande do Araguaia','PA',150009),
(1501782,'Breu Branco','PA',150011),
(1501808,'Breves','PA',150020),
(1501907,'Bujaru','PA',150001),
(1502004,'Cachoeira do Arari','PA',150021),
(1501956,'Cachoeira do Piriá','PA',150005),
(1502103,'Cametá','PA',150002),
(1502152,'Canaã dos Carajás','PA',150010),
(1502202,'Capanema','PA',150006),
(1502301,'Capitão Poço','PA',150008),
(1502400,'Castanhal','PA',150004),
(1502509,'Chaves','PA',150020),
(1502608,'Colares','PA',150001),
(1502707,'Conceição do Araguaia','PA',150012),
(1502756,'Concórdia do Pará','PA',150001),
(1502764,'Cumaru do Norte','PA',150012),
(1502772,'Curionópolis','PA',150010),
(1502806,'Curralinho','PA',150020),
(1502855,'Curuá','PA',150017),
(1502905,'Curuçá','PA',150004),
(1502939,'Dom Eliseu','PA',150007),
(1502954,'Eldorado do Carajás','PA',150010),
(1503002,'Faro','PA',150017),
(1503044,'Floresta do Araguaia','PA',150012),
(1503077,'Garrafão do Norte','PA',150008),
(1503093,'Goianésia do Pará','PA',150011),
(1503101,'Gurupá','PA',150020),
(1503200,'Igarapé-Açu','PA',150004),
(1503309,'Igarapé-Miri','PA',150003),
(1503408,'Inhangapi','PA',150004),
(1503457,'Ipixuna do Pará','PA',150007),
(1503507,'Irituia','PA',150004),
(1503606,'Itaituba','PA',150016),
(1503705,'Itupiranga','PA',150009),
(1503754,'Jacareacanga','PA',150016),
(1503804,'Jacundá','PA',150009),
(1503903,'Juruti','PA',150017),
(1504000,'Limoeiro do Ajuru','PA',150002),
(1504109,'Magalhães Barata','PA',150004),
(1504208,'Marabá','PA',150009),
(1504307,'Maracanã','PA',150004),
(1504406,'Marapanim','PA',150004),
(1504422,'Marituba','PA',150001),
(1504455,'Medicilândia','PA',150018),
(1504505,'Melgaço','PA',150020),
(1504604,'Mocajuba','PA',150002),
(1504703,'Moju','PA',150003),
(1504752,'Mojuí dos Campos','PA',150015),
(1504802,'Monte Alegre','PA',150015),
(1504901,'Muaná','PA',150021),
(1504059,'Mãe do Rio','PA',150007),
(1504950,'Nova Esperança do Piriá','PA',150008),
(1504976,'Nova Ipixuna','PA',150009),
(1505007,'Nova Timboteua','PA',150006),
(1505031,'Novo Progresso','PA',150016),
(1505064,'Novo Repartimento','PA',150011),
(1505205,'Oeiras do Pará','PA',150002),
(1505304,'Oriximiná','PA',150017),
(1505437,'Ourilândia do Norte','PA',150013),
(1505403,'Ourém','PA',150008),
(1505486,'Pacajá','PA',150011),
(1505494,'Palestina do Pará','PA',150009),
(1505502,'Paragominas','PA',150007),
(1505536,'Parauapebas','PA',150010),
(1505551,'Pau D''Arco','PA',150012),
(1505601,'Peixe-Boi','PA',150006),
(1505635,'Piçarra','PA',150009),
(1505650,'Placas','PA',150016),
(1505700,'Ponta de Pedras','PA',150021),
(1505809,'Portel','PA',150020),
(1505908,'Porto de Moz','PA',150019),
(1506005,'Prainha','PA',150015),
(1506104,'Primavera','PA',150006),
(1506112,'Quatipuru','PA',150006),
(1506138,'Redenção','PA',150012),
(1506161,'Rio Maria','PA',150014),
(1506187,'Rondon do Pará','PA',150009),
(1506195,'Rurópolis','PA',150016),
(1506203,'Salinópolis','PA',150006),
(1506302,'Salvaterra','PA',150021),
(1506351,'Santa Bárbara do Pará','PA',150001),
(1506401,'Santa Cruz do Arari','PA',150021),
(1506500,'Santa Izabel do Pará','PA',150001),
(1506559,'Santa Luzia do Pará','PA',150005),
(1506583,'Santa Maria das Barreiras','PA',150012),
(1506609,'Santa Maria do Pará','PA',150004),
(1506708,'Santana do Araguaia','PA',150012),
(1506807,'Santarém','PA',150015),
(1506906,'Santarém Novo','PA',150006),
(1507003,'Santo Antônio do Tauá','PA',150001),
(1507755,'Sapucaia','PA',150014),
(1507805,'Senador José Porfírio','PA',150018),
(1507904,'Soure','PA',150021),
(1507102,'São Caetano de Odivelas','PA',150001),
(1507151,'São Domingos do Araguaia','PA',150009),
(1507201,'São Domingos do Capim','PA',150004),
(1507409,'São Francisco do Pará','PA',150004),
(1507300,'São Félix do Xingu','PA',150013),
(1507458,'São Geraldo do Araguaia','PA',150009),
(1507466,'São João da Ponta','PA',150004),
(1507474,'São João de Pirabas','PA',150006),
(1507508,'São João do Araguaia','PA',150009),
(1507607,'São Miguel do Guamá','PA',150004),
(1507706,'São Sebastião da Boa Vista','PA',150020),
(1507953,'Tailândia','PA',150003),
(1507961,'Terra Alta','PA',150004),
(1507979,'Terra Santa','PA',150017),
(1508001,'Tomé-Açu','PA',150001),
(1508035,'Tracuateua','PA',150005),
(1508050,'Trairão','PA',150016),
(1508084,'Tucumã','PA',150013),
(1508100,'Tucuruí','PA',150011),
(1508126,'Ulianópolis','PA',150007),
(1508159,'Uruará','PA',150018),
(1508209,'Vigia','PA',150001),
(1508308,'Viseu','PA',150005),
(1508357,'Vitória do Xingu','PA',150018),
(1508407,'Xinguara','PA',150014),
(1500347,'Água Azul do Norte','PA',150014),
(1505106,'Óbidos','PA',150017),
(2500205,'Aguiar','PB',250010),
(2500304,'Alagoa Grande','PB',250005),
(2500403,'Alagoa Nova','PB',250005),
(2500502,'Alagoinha','PB',250002),
(2500536,'Alcantil','PB',250005),
(2500577,'Algodão de Jandaíra','PB',250005),
(2500601,'Alhandra','PB',250001),
(2500734,'Amparo','PB',250008),
(2500775,'Aparecida','PB',250014),
(2500908,'Arara','PB',250002),
(2501005,'Araruna','PB',250002),
(2500809,'Araçagi','PB',250002),
(2501104,'Areia','PB',250005),
(2501153,'Areia de Baraúnas','PB',250009),
(2501203,'Areial','PB',250005),
(2501302,'Aroeiras','PB',250005),
(2501351,'Assunção','PB',250005),
(2501500,'Bananeiras','PB',250002),
(2501534,'Baraúna','PB',250006),
(2501609,'Barra de Santa Rosa','PB',250006),
(2501575,'Barra de Santana','PB',250005),
(2501708,'Barra de São Miguel','PB',250005),
(2501807,'Bayeux','PB',250001),
(2501401,'Baía da Traição','PB',250003),
(2501906,'Belém','PB',250002),
(2502003,'Belém do Brejo do Cruz','PB',250011),
(2502052,'Bernardino Batista','PB',250014),
(2502102,'Boa Ventura','PB',250010),
(2502151,'Boa Vista','PB',250005),
(2502201,'Bom Jesus','PB',250015),
(2502300,'Bom Sucesso','PB',250011),
(2502409,'Bonito de Santa Fé','PB',250015),
(2502508,'Boqueirão','PB',250005),
(2502706,'Borborema','PB',250002),
(2502805,'Brejo do Cruz','PB',250011),
(2502904,'Brejo dos Santos','PB',250011),
(2503001,'Caaporã','PB',250001),
(2503100,'Cabaceiras','PB',250005),
(2503209,'Cabedelo','PB',250001),
(2503308,'Cachoeira dos Índios','PB',250015),
(2503407,'Cacimba de Areia','PB',250009),
(2503506,'Cacimba de Dentro','PB',250002),
(2503555,'Cacimbas','PB',250009),
(2503605,'Caiçara','PB',250002),
(2503704,'Cajazeiras','PB',250015),
(2503753,'Cajazeirinhas','PB',250012),
(2503803,'Caldas Brandão','PB',250001),
(2503902,'Camalaú','PB',250007),
(2504009,'Campina Grande','PB',250005),
(2504033,'Capim','PB',250003),
(2504074,'Caraúbas','PB',250005),
(2504108,'Carrapateira','PB',250015),
(2504157,'Casserengue','PB',250002),
(2504207,'Catingueira','PB',250009),
(2504306,'Catolé do Rocha','PB',250011),
(2504355,'Caturité','PB',250005),
(2504405,'Conceição','PB',250010),
(2504504,'Condado','PB',250012),
(2504603,'Conde','PB',250001),
(2504702,'Congo','PB',250008),
(2504801,'Coremas','PB',250009),
(2504850,'Coxixola','PB',250008),
(2504900,'Cruz do Espírito Santo','PB',250001),
(2505006,'Cubati','PB',250005),
(2505204,'Cuitegi','PB',250002),
(2505105,'Cuité','PB',250006),
(2505238,'Cuité de Mamanguape','PB',250001),
(2505303,'Curral Velho','PB',250010),
(2505279,'Curral de Cima','PB',250003),
(2505352,'Damião','PB',250006),
(2505402,'Desterro','PB',250009),
(2505600,'Diamante','PB',250010),
(2505709,'Dona Inês','PB',250002),
(2505808,'Duas Estradas','PB',250002),
(2505907,'Emas','PB',250009),
(2506004,'Esperança','PB',250005),
(2506103,'Fagundes','PB',250005),
(2506202,'Frei Martinho','PB',250006),
(2506251,'Gado Bravo','PB',250005),
(2506301,'Guarabira','PB',250002),
(2506400,'Gurinhém','PB',250001),
(2506509,'Gurjão','PB',250005),
(2506608,'Ibiara','PB',250010),
(2502607,'Igaracy','PB',250010),
(2506707,'Imaculada','PB',250009),
(2506806,'Ingá','PB',250005),
(2506905,'Itabaiana','PB',250004),
(2507002,'Itaporanga','PB',250010),
(2507101,'Itapororoca','PB',250003),
(2507200,'Itatuba','PB',250005),
(2507309,'Jacaraú','PB',250003),
(2507408,'Jericó','PB',250011),
(2513653,'Joca Claudino','PB',250014),
(2507507,'João Pessoa','PB',250001),
(2507606,'Juarez Távora','PB',250001),
(2507705,'Juazeirinho','PB',250005),
(2507804,'Junco do Seridó','PB',250005),
(2507903,'Juripiranga','PB',250001),
(2508000,'Juru','PB',250013),
(2508109,'Lagoa','PB',250012),
(2508307,'Lagoa Seca','PB',250005),
(2508208,'Lagoa de Dentro','PB',250002),
(2508406,'Lastro','PB',250014),
(2508505,'Livramento','PB',250008),
(2508554,'Logradouro','PB',250002),
(2508604,'Lucena','PB',250001),
(2508802,'Malta','PB',250009),
(2508901,'Mamanguape','PB',250003),
(2509008,'Manaíra','PB',250013),
(2509057,'Marcação','PB',250003),
(2509107,'Mari','PB',250001),
(2509156,'Marizópolis','PB',250014),
(2509206,'Massaranduba','PB',250005),
(2509305,'Mataraca','PB',250003),
(2509339,'Matinhas','PB',250005),
(2509370,'Mato Grosso','PB',250011),
(2509396,'Maturéia','PB',250009),
(2509404,'Mogeiro','PB',250004),
(2509503,'Montadas','PB',250005),
(2509602,'Monte Horebe','PB',250015),
(2509701,'Monteiro','PB',250007),
(2509800,'Mulungu','PB',250002),
(2508703,'Mãe d''Água','PB',250009),
(2509909,'Natuba','PB',250004),
(2510006,'Nazarezinho','PB',250014),
(2510105,'Nova Floresta','PB',250006),
(2510204,'Nova Olinda','PB',250010),
(2510303,'Nova Palmeira','PB',250006),
(2510402,'Olho d''Água','PB',250009),
(2510501,'Olivedos','PB',250005),
(2510600,'Ouro Velho','PB',250007),
(2510659,'Parari','PB',250008),
(2510709,'Passagem','PB',250009),
(2510808,'Patos','PB',250009),
(2510907,'Paulista','PB',250012),
(2511004,'Pedra Branca','PB',250010),
(2511103,'Pedra Lavrada','PB',250006),
(2511202,'Pedras de Fogo','PB',250001),
(2512721,'Pedro Régis','PB',250003),
(2511301,'Piancó','PB',250010),
(2511400,'Picuí','PB',250006),
(2511509,'Pilar','PB',250001),
(2511608,'Pilões','PB',250002),
(2511707,'Pilõezinhos','PB',250002),
(2511806,'Pirpirituba','PB',250002),
(2511905,'Pitimbu','PB',250001),
(2512002,'Pocinhos','PB',250005),
(2512101,'Pombal','PB',250012),
(2512036,'Poço Dantas','PB',250014),
(2512077,'Poço de José de Moura','PB',250015),
(2512200,'Prata','PB',250007),
(2512309,'Princesa Isabel','PB',250013),
(2512408,'Puxinanã','PB',250005),
(2512507,'Queimadas','PB',250005),
(2512606,'Quixaba','PB',250009),
(2512705,'Remígio','PB',250005),
(2512788,'Riacho de Santo Antônio','PB',250005),
(2512804,'Riacho dos Cavalos','PB',250011),
(2512747,'Riachão','PB',250002),
(2512754,'Riachão do Bacamarte','PB',250005),
(2512762,'Riachão do Poço','PB',250001),
(2512903,'Rio Tinto','PB',250003),
(2513000,'Salgadinho','PB',250009),
(2513109,'Salgado de São Félix','PB',250004),
(2513158,'Santa Cecília','PB',250005),
(2513208,'Santa Cruz','PB',250014),
(2513307,'Santa Helena','PB',250015),
(2513356,'Santa Inês','PB',250010),
(2513406,'Santa Luzia','PB',250009),
(2513703,'Santa Rita','PB',250001),
(2513802,'Santa Teresinha','PB',250009),
(2513505,'Santana de Mangueira','PB',250010),
(2513604,'Santana dos Garrotes','PB',250010),
(2513851,'Santo André','PB',250005),
(2515302,'Sapé','PB',250001),
(2515500,'Serra Branca','PB',250008),
(2515708,'Serra Grande','PB',250015),
(2515807,'Serra Redonda','PB',250005),
(2515609,'Serra da Raiz','PB',250002),
(2515906,'Serraria','PB',250002),
(2515930,'Sertãozinho','PB',250002),
(2515971,'Sobrado','PB',250001),
(2516102,'Soledade','PB',250005),
(2516003,'Solânea','PB',250002),
(2516151,'Sossêgo','PB',250006),
(2516201,'Sousa','PB',250014),
(2516300,'Sumé','PB',250008),
(2513927,'São Bentinho','PB',250012),
(2513901,'São Bento','PB',250011),
(2513968,'São Domingos','PB',250012),
(2513943,'São Domingos do Cariri','PB',250005),
(2513984,'São Francisco','PB',250014),
(2514206,'São José da Lagoa Tapada','PB',250014),
(2514305,'São José de Caiana','PB',250010),
(2514404,'São José de Espinharas','PB',250009),
(2514503,'São José de Piranhas','PB',250015),
(2514552,'São José de Princesa','PB',250013),
(2514602,'São José do Bonfim','PB',250009),
(2514651,'São José do Brejo do Cruz','PB',250011),
(2514701,'São José do Sabugi','PB',250009),
(2514800,'São José dos Cordeiros','PB',250008),
(2514453,'São José dos Ramos','PB',250004),
(2514008,'São João do Cariri','PB',250005),
(2500700,'São João do Rio do Peixe','PB',250015),
(2514107,'São João do Tigre','PB',250007),
(2514909,'São Mamede','PB',250009),
(2515005,'São Miguel de Taipu','PB',250001),
(2515104,'São Sebastião de Lagoa de Roça','PB',250005),
(2515203,'São Sebastião do Umbuzeiro','PB',250007),
(2515401,'São Vicente do Seridó','PB',250005),
(2516409,'Tacima','PB',250002),
(2516508,'Taperoá','PB',250005),
(2516607,'Tavares','PB',250013),
(2516706,'Teixeira','PB',250009),
(2516755,'Tenório','PB',250005),
(2516805,'Triunfo','PB',250015),
(2516904,'Uiraúna','PB',250014),
(2517001,'Umbuzeiro','PB',250005),
(2517209,'Vieirópolis','PB',250014),
(2505501,'Vista Serrana','PB',250009),
(2517100,'Várzea','PB',250009),
(2517407,'Zabelê','PB',250007),
(2500106,'Água Branca','PB',250009),
(2600054,'Abreu e Lima','PE',260001),
(2600104,'Afogados da Ingazeira','PE',260014),
(2600203,'Afrânio','PE',260015),
(2600302,'Agrestina','PE',260009),
(2600609,'Alagoinha','PE',260012),
(2600708,'Aliança','PE',260002),
(2600807,'Altinho','PE',260009),
(2600906,'Amaraji','PE',260018),
(2601003,'Angelim','PE',260010),
(2601102,'Araripina','PE',260016),
(2601052,'Araçoiaba','PE',260001),
(2601201,'Arcoverde','PE',260011),
(2601300,'Barra de Guabiraba','PE',260009),
(2601409,'Barreiros','PE',260007),
(2601706,'Belo Jardim','PE',260012),
(2601508,'Belém de Maria','PE',260003),
(2601607,'Belém do São Francisco','PE',260017),
(2601805,'Betânia','PE',260013),
(2601904,'Bezerros','PE',260009),
(2602001,'Bodocó','PE',260016),
(2602100,'Bom Conselho','PE',260010),
(2602209,'Bom Jardim','PE',260004),
(2602308,'Bonito','PE',260009),
(2602506,'Brejinho','PE',260014),
(2602605,'Brejo da Madre de Deus','PE',260009),
(2602407,'Brejão','PE',260010),
(2602704,'Buenos Aires','PE',260006),
(2602803,'Buíque','PE',260011),
(2602902,'Cabo de Santo Agostinho','PE',260001),
(2603009,'Cabrobó','PE',260017),
(2603108,'Cachoeirinha','PE',260009),
(2603207,'Caetés','PE',260010),
(2603405,'Calumbi','PE',260013),
(2603306,'Calçado','PE',260010),
(2603454,'Camaragibe','PE',260001),
(2603504,'Camocim de São Félix','PE',260009),
(2603603,'Camutanga','PE',260002),
(2603702,'Canhotinho','PE',260010),
(2603801,'Capoeiras','PE',260010),
(2603926,'Carnaubeira da Penha','PE',260013),
(2603900,'Carnaíba','PE',260014),
(2604007,'Carpina','PE',260006),
(2604106,'Caruaru','PE',260009),
(2604155,'Casinhas','PE',260008),
(2604205,'Catende','PE',260003),
(2604304,'Cedro','PE',260017),
(2604502,'Chã Grande','PE',260009),
(2604403,'Chã de Alegria','PE',260005),
(2604601,'Condado','PE',260002),
(2604700,'Correntes','PE',260010),
(2604809,'Cortês','PE',260018),
(2604908,'Cumaru','PE',260009),
(2605004,'Cupira','PE',260009),
(2605103,'Custódia','PE',260011),
(2605152,'Dormentes','PE',260015),
(2605202,'Escada','PE',260018),
(2605301,'Exu','PE',260016),
(2605400,'Feira Nova','PE',260004),
(2605459,'Fernando de Noronha','PE',260001),
(2605509,'Ferreiros','PE',260002),
(2605608,'Flores','PE',260013),
(2605707,'Floresta','PE',260013),
(2605806,'Frei Miguelinho','PE',260008),
(2605905,'Gameleira','PE',260003),
(2606002,'Garanhuns','PE',260010),
(2606101,'Glória do Goitá','PE',260005),
(2606200,'Goiana','PE',260002),
(2606309,'Granito','PE',260016),
(2606408,'Gravatá','PE',260009),
(2606507,'Iati','PE',260010),
(2606606,'Ibimirim','PE',260011),
(2606705,'Ibirajuba','PE',260009),
(2606804,'Igarassu','PE',260001),
(2606903,'Iguaracy','PE',260014),
(2607604,'Ilha de Itamaracá','PE',260001),
(2607000,'Inajá','PE',260011),
(2607109,'Ingazeira','PE',260014),
(2607208,'Ipojuca','PE',260001),
(2607307,'Ipubi','PE',260016),
(2607406,'Itacuruba','PE',260017),
(2607653,'Itambé','PE',260002),
(2607703,'Itapetim','PE',260014),
(2607752,'Itapissuma','PE',260001),
(2607802,'Itaquitinga','PE',260002),
(2607505,'Itaíba','PE',260011),
(2607901,'Jaboatão dos Guararapes','PE',260001),
(2607950,'Jaqueira','PE',260003),
(2608008,'Jataúba','PE',260009),
(2608057,'Jatobá','PE',260013),
(2608206,'Joaquim Nabuco','PE',260003),
(2608107,'João Alfredo','PE',260004),
(2608255,'Jucati','PE',260010),
(2608305,'Jupi','PE',260010),
(2608404,'Jurema','PE',260010),
(2608750,'Lagoa Grande','PE',260015),
(2608503,'Lagoa de Itaenga','PE',260006),
(2608453,'Lagoa do Carro','PE',260006),
(2608602,'Lagoa do Ouro','PE',260010),
(2608701,'Lagoa dos Gatos','PE',260009),
(2608800,'Lajedo','PE',260010),
(2608909,'Limoeiro','PE',260004),
(2609006,'Macaparana','PE',260002),
(2609105,'Machados','PE',260004),
(2609154,'Manari','PE',260011),
(2609204,'Maraial','PE',260003),
(2609303,'Mirandiba','PE',260013),
(2614303,'Moreilândia','PE',260016),
(2609402,'Moreno','PE',260001),
(2609501,'Nazaré da Mata','PE',260006),
(2609600,'Olinda','PE',260001),
(2609709,'Orobó','PE',260004),
(2609808,'Orocó','PE',260015),
(2609907,'Ouricuri','PE',260016),
(2610004,'Palmares','PE',260003),
(2610103,'Palmeirina','PE',260010),
(2610202,'Panelas','PE',260009),
(2610301,'Paranatama','PE',260010),
(2610400,'Parnamirim','PE',260017),
(2610509,'Passira','PE',260004),
(2610608,'Paudalho','PE',260001),
(2610707,'Paulista','PE',260001),
(2610806,'Pedra','PE',260011),
(2610905,'Pesqueira','PE',260012),
(2611101,'Petrolina','PE',260015),
(2611002,'Petrolândia','PE',260013),
(2611309,'Pombos','PE',260005),
(2611200,'Poção','PE',260012),
(2611408,'Primavera','PE',260018),
(2611507,'Quipapá','PE',260010),
(2611533,'Quixaba','PE',260014),
(2611606,'Recife','PE',260001),
(2611705,'Riacho das Almas','PE',260009),
(2611804,'Ribeirão','PE',260018),
(2611903,'Rio Formoso','PE',260007),
(2612000,'Sairé','PE',260009),
(2612109,'Salgadinho','PE',260004),
(2612208,'Salgueiro','PE',260017),
(2612307,'Saloá','PE',260010),
(2612406,'Sanharó','PE',260012),
(2612455,'Santa Cruz','PE',260016),
(2612471,'Santa Cruz da Baixa Verde','PE',260013),
(2612505,'Santa Cruz do Capibaribe','PE',260009),
(2612554,'Santa Filomena','PE',260016),
(2612604,'Santa Maria da Boa Vista','PE',260015),
(2612703,'Santa Maria do Cambucá','PE',260008),
(2612802,'Santa Terezinha','PE',260014),
(2613909,'Serra Talhada','PE',260013),
(2614006,'Serrita','PE',260017),
(2614105,'Sertânia','PE',260011),
(2614204,'Sirinhaém','PE',260007),
(2614402,'Solidão','PE',260014),
(2614501,'Surubim','PE',260008),
(2612901,'São Benedito do Sul','PE',260003),
(2613008,'São Bento do Una','PE',260012),
(2613107,'São Caitano','PE',260009),
(2613305,'São Joaquim do Monte','PE',260009),
(2613404,'São José da Coroa Grande','PE',260007),
(2613503,'São José do Belmonte','PE',260013),
(2613602,'São José do Egito','PE',260014),
(2613206,'São João','PE',260010),
(2613701,'São Lourenço da Mata','PE',260001),
(2613800,'São Vicente Férrer','PE',260002),
(2614600,'Tabira','PE',260014),
(2614709,'Tacaimbó','PE',260012),
(2614808,'Tacaratu','PE',260013),
(2614857,'Tamandaré','PE',260007),
(2615003,'Taquaritinga do Norte','PE',260009),
(2615102,'Terezinha','PE',260010),
(2615201,'Terra Nova','PE',260017),
(2615300,'Timbaúba','PE',260002),
(2615409,'Toritama','PE',260009),
(2615508,'Tracunhaém','PE',260006),
(2615607,'Trindade','PE',260016),
(2615706,'Triunfo','PE',260013),
(2615805,'Tupanatinga','PE',260011),
(2615904,'Tuparetama','PE',260014),
(2616001,'Venturosa','PE',260011),
(2616100,'Verdejante','PE',260017),
(2616183,'Vertente do Lério','PE',260008),
(2616209,'Vertentes','PE',260008),
(2616308,'Vicência','PE',260002),
(2616407,'Vitória de Santo Antão','PE',260005),
(2616506,'Xexéu','PE',260003),
(2600401,'Água Preta','PE',260003),
(2600500,'Águas Belas','PE',260010),
(2200053,'Acauã','PI',220010),
(2200103,'Agricolândia','PI',220002),
(2200251,'Alagoinha do Piauí','PI',220009),
(2200277,'Alegrete do Piauí','PI',220009),
(2200301,'Alto Longá','PI',220001),
(2200400,'Altos','PI',220001),
(2200459,'Alvorada do Gurguéia','PI',220016),
(2200509,'Amarante','PI',220002),
(2200608,'Angical do Piauí','PI',220002),
(2200806,'Antônio Almeida','PI',220018),
(2200707,'Anísio de Abreu','PI',220013),
(2200905,'Aroazes','PI',220004),
(2200954,'Aroeiras do Itaim','PI',220009),
(2201002,'Arraial','PI',220017),
(2201051,'Assunção do Piauí','PI',220003),
(2201101,'Avelino Lopes','PI',220015),
(2201150,'Baixa Grande do Ribeiro','PI',220018),
(2201176,'Barra D''Alcântara','PI',220004),
(2201200,'Barras','PI',220005),
(2201309,'Barreiras do Piauí','PI',220015),
(2201408,'Barro Duro','PI',220002),
(2201507,'Batalha','PI',220008),
(2201556,'Bela Vista do Piauí','PI',220012),
(2201572,'Belém do Piauí','PI',220009),
(2201606,'Beneditinos','PI',220001),
(2201705,'Bertolínia','PI',220018),
(2201739,'Betânia do Piauí','PI',220010),
(2201770,'Boa Hora','PI',220005),
(2201804,'Bocaina','PI',220009),
(2201903,'Bom Jesus','PI',220016),
(2201919,'Bom Princípio do Piauí','PI',220006),
(2201929,'Bonfim do Piauí','PI',220013),
(2201945,'Boqueirão do Piauí','PI',220003),
(2201960,'Brasileira','PI',220007),
(2201988,'Brejo do Piauí','PI',220019),
(2202000,'Buriti dos Lopes','PI',220006),
(2202026,'Buriti dos Montes','PI',220003),
(2202059,'Cabeceiras do Piauí','PI',220005),
(2202075,'Cajazeiras do Piauí','PI',220011),
(2202083,'Cajueiro da Praia','PI',220006),
(2202091,'Caldeirão Grande do Piauí','PI',220009),
(2202109,'Campinas do Piauí','PI',220012),
(2202117,'Campo Alegre do Fidalgo','PI',220014),
(2202133,'Campo Grande do Piauí','PI',220009),
(2202174,'Campo Largo do Piauí','PI',220005),
(2202208,'Campo Maior','PI',220003),
(2202251,'Canavieira','PI',220017),
(2202307,'Canto do Buriti','PI',220019),
(2202455,'Capitão Gervásio Oliveira','PI',220014),
(2202406,'Capitão de Campos','PI',220007),
(2202505,'Caracol','PI',220013),
(2202539,'Caraúbas do Piauí','PI',220006),
(2202554,'Caridade do Piauí','PI',220010),
(2202604,'Castelo do Piauí','PI',220003),
(2202653,'Caxingó','PI',220006),
(2202703,'Cocal','PI',220006),
(2202711,'Cocal de Telha','PI',220003),
(2202729,'Cocal dos Alves','PI',220006),
(2202737,'Coivaras','PI',220001),
(2202752,'Colônia do Gurguéia','PI',220016),
(2202778,'Colônia do Piauí','PI',220011),
(2202802,'Conceição do Canindé','PI',220012),
(2202851,'Coronel José Dias','PI',220013),
(2202901,'Corrente','PI',220015),
(2203008,'Cristalândia do Piauí','PI',220015),
(2203107,'Cristino Castro','PI',220016),
(2203206,'Curimatá','PI',220015),
(2203230,'Currais','PI',220016),
(2203271,'Curral Novo do Piauí','PI',220010),
(2203255,'Curralinhos','PI',220001),
(2203305,'Demerval Lobão','PI',220001),
(2203354,'Dirceu Arcoverde','PI',220013),
(2203404,'Dom Expedito Lopes','PI',220009),
(2203453,'Dom Inocêncio','PI',220013),
(2203420,'Domingos Mourão','PI',220007),
(2203503,'Elesbão Veloso','PI',220002),
(2203602,'Eliseu Martins','PI',220019),
(2203701,'Esperantina','PI',220008),
(2203750,'Fartura do Piauí','PI',220013),
(2203800,'Flores do Piauí','PI',220019),
(2203859,'Floresta do Piauí','PI',220011),
(2203909,'Floriano','PI',220017),
(2204006,'Francinópolis','PI',220002),
(2204105,'Francisco Ayres','PI',220017),
(2204154,'Francisco Macedo','PI',220009),
(2204204,'Francisco Santos','PI',220009),
(2204303,'Fronteiras','PI',220009),
(2204352,'Geminiano','PI',220009),
(2204402,'Gilbués','PI',220015),
(2204501,'Guadalupe','PI',220017),
(2204550,'Guaribas','PI',220013),
(2204600,'Hugo Napoleão','PI',220002),
(2204659,'Ilha Grande','PI',220006),
(2204709,'Inhuma','PI',220004),
(2204808,'Ipiranga do Piauí','PI',220004),
(2204907,'Isaías Coelho','PI',220009),
(2205003,'Itainópolis','PI',220009),
(2205102,'Itaueira','PI',220017),
(2205151,'Jacobina do Piauí','PI',220010),
(2205201,'Jaicós','PI',220009),
(2205250,'Jardim do Mulato','PI',220002),
(2205276,'Jatobá do Piauí','PI',220003),
(2205300,'Jerumenha','PI',220017),
(2205409,'Joaquim Pires','PI',220008),
(2205458,'Joca Marques','PI',220008),
(2205508,'José de Freitas','PI',220001),
(2205359,'João Costa','PI',220014),
(2205516,'Juazeiro do Piauí','PI',220003),
(2205532,'Jurema','PI',220013),
(2205524,'Júlio Borges','PI',220015),
(2205557,'Lagoa Alegre','PI',220001),
(2205573,'Lagoa de São Francisco','PI',220007),
(2205565,'Lagoa do Barro do Piauí','PI',220014),
(2205581,'Lagoa do Piauí','PI',220001),
(2205599,'Lagoa do Sítio','PI',220004),
(2205540,'Lagoinha do Piauí','PI',220002),
(2205607,'Landri Sales','PI',220017),
(2205805,'Luzilândia','PI',220008),
(2205706,'Luís Correia','PI',220006),
(2205854,'Madeiro','PI',220008),
(2205904,'Manoel Emídio','PI',220018),
(2205953,'Marcolândia','PI',220009),
(2206001,'Marcos Parente','PI',220017),
(2206050,'Massapê do Piauí','PI',220009),
(2206100,'Matias Olímpio','PI',220008),
(2206209,'Miguel Alves','PI',220001),
(2206308,'Miguel Leão','PI',220002),
(2206357,'Milton Brandão','PI',220007),
(2206407,'Monsenhor Gil','PI',220001),
(2206506,'Monsenhor Hipólito','PI',220009),
(2206605,'Monte Alegre do Piauí','PI',220015),
(2206654,'Morro Cabeça no Tempo','PI',220015),
(2206670,'Morro do Chapéu do Piauí','PI',220008),
(2206696,'Murici dos Portelas','PI',220006),
(2206704,'Nazaré do Piauí','PI',220017),
(2206720,'Nazária','PI',220001),
(2206753,'Nossa Senhora de Nazaré','PI',220003),
(2206803,'Nossa Senhora dos Remédios','PI',220005),
(2207959,'Nova Santa Rita','PI',220014),
(2206902,'Novo Oriente do Piauí','PI',220004),
(2206951,'Novo Santo Antônio','PI',220001),
(2207009,'Oeiras','PI',220011),
(2207108,'Olho D''Água do Piauí','PI',220002),
(2207207,'Padre Marcos','PI',220009),
(2207306,'Paes Landim','PI',220012),
(2207355,'Pajeú do Piauí','PI',220019),
(2207405,'Palmeira do Piauí','PI',220016),
(2207504,'Palmeirais','PI',220002),
(2207553,'Paquetá','PI',220009),
(2207603,'Parnaguá','PI',220015),
(2207702,'Parnaíba','PI',220006),
(2207751,'Passagem Franca do Piauí','PI',220002),
(2207777,'Patos do Piauí','PI',220010),
(2207793,'Pau D''Arco do Piauí','PI',220001),
(2207801,'Paulistana','PI',220010),
(2207850,'Pavussu','PI',220019),
(2207900,'Pedro II','PI',220007),
(2207934,'Pedro Laurentino','PI',220014),
(2208007,'Picos','PI',220009),
(2208106,'Pimenteiras','PI',220004),
(2208205,'Pio IX','PI',220009),
(2208304,'Piracuruca','PI',220007),
(2208403,'Piripiri','PI',220007),
(2208502,'Porto','PI',220005),
(2208551,'Porto Alegre do Piauí','PI',220017),
(2208601,'Prata do Piauí','PI',220002),
(2208650,'Queimada Nova','PI',220010),
(2208700,'Redenção do Gurguéia','PI',220016),
(2208809,'Regeneração','PI',220002),
(2208858,'Riacho Frio','PI',220015),
(2208874,'Ribeira do Piauí','PI',220014),
(2208908,'Ribeiro Gonçalves','PI',220018),
(2209005,'Rio Grande do Piauí','PI',220019),
(2209104,'Santa Cruz do Piauí','PI',220009),
(2209153,'Santa Cruz dos Milagres','PI',220004),
(2209203,'Santa Filomena','PI',220015),
(2209302,'Santa Luz','PI',220016),
(2209377,'Santa Rosa do Piauí','PI',220011),
(2209351,'Santana do Piauí','PI',220009),
(2209401,'Santo Antônio de Lisboa','PI',220009),
(2209450,'Santo Antônio dos Milagres','PI',220002),
(2209500,'Santo Inácio do Piauí','PI',220011),
(2210623,'Sebastião Barros','PI',220015),
(2210631,'Sebastião Leal','PI',220018),
(2210656,'Sigefredo Pacheco','PI',220003),
(2210805,'Simplício Mendes','PI',220012),
(2210706,'Simões','PI',220010),
(2210904,'Socorro do Piauí','PI',220012),
(2210938,'Sussuapara','PI',220009),
(2209559,'São Braz do Piauí','PI',220013),
(2209658,'São Francisco de Assis do Piauí','PI',220012),
(2209708,'São Francisco do Piauí','PI',220017),
(2209609,'São Félix do Piauí','PI',220002),
(2209757,'São Gonçalo do Gurguéia','PI',220015),
(2209807,'São Gonçalo do Piauí','PI',220002),
(2210052,'São José do Divino','PI',220007),
(2210102,'São José do Peixe','PI',220017),
(2210201,'São José do Piauí','PI',220009),
(2209856,'São João da Canabrava','PI',220009),
(2209872,'São João da Fronteira','PI',220007),
(2209906,'São João da Serra','PI',220003),
(2209955,'São João da Varjota','PI',220011),
(2209971,'São João do Arraial','PI',220008),
(2210003,'São João do Piauí','PI',220014),
(2210300,'São Julião','PI',220009),
(2210359,'São Lourenço do Piauí','PI',220013),
(2210375,'São Luis do Piauí','PI',220009),
(2210383,'São Miguel da Baixa Grande','PI',220002),
(2210391,'São Miguel do Fidalgo','PI',220011),
(2210409,'São Miguel do Tapuio','PI',220003),
(2210508,'São Pedro do Piauí','PI',220002),
(2210607,'São Raimundo Nonato','PI',220013),
(2210953,'Tamboril do Piauí','PI',220019),
(2210979,'Tanque do Piauí','PI',220011),
(2211001,'Teresina','PI',220001),
(2211100,'União','PI',220001),
(2211209,'Uruçuí','PI',220018),
(2211308,'Valença do Piauí','PI',220004),
(2211506,'Vera Mendes','PI',220009),
(2211605,'Vila Nova do Piauí','PI',220009),
(2211357,'Várzea Branca','PI',220013),
(2211407,'Várzea Grande','PI',220002),
(2211704,'Wall Ferraz','PI',220009),
(2200202,'Água Branca','PI',220002),
(4100103,'Abatiá','PR',410022),
(4100202,'Adrianópolis','PR',410001),
(4100301,'Agudos do Sul','PR',410001),
(4100400,'Almirante Tamandaré','PR',410001),
(4100459,'Altamira do Paraná','PR',410015),
(4100608,'Alto Paraná','PR',410017),
(4128625,'Alto Paraíso','PR',410016),
(4100707,'Alto Piquiri','PR',410016),
(4100509,'Altônia','PR',410016),
(4100806,'Alvorada do Sul','PR',410021),
(4100905,'Amaporã','PR',410017),
(4101002,'Ampére','PR',410009),
(4101051,'Anahy','PR',410006),
(4101101,'Andirá','PR',410022),
(4101200,'Antonina','PR',410002),
(4101309,'Antônio Olinto','PR',410003),
(4101408,'Apucarana','PR',410023),
(4101507,'Arapongas','PR',410021),
(4101606,'Arapoti','PR',410027),
(4101655,'Arapuã','PR',410025),
(4101705,'Araruna','PR',410015),
(4101804,'Araucária','PR',410001),
(4101853,'Ariranha do Ivaí','PR',410025),
(4101903,'Assaí','PR',410021),
(4102000,'Assis Chateaubriand','PR',410008),
(4102109,'Astorga','PR',410014),
(4102208,'Atalaia','PR',410014),
(4102307,'Balsa Nova','PR',410001),
(4102406,'Bandeirantes','PR',410024),
(4102505,'Barbosa Ferraz','PR',410015),
(4102703,'Barra do Jacaré','PR',410022),
(4102604,'Barracão','PR',410009),
(4102752,'Bela Vista da Caroba','PR',410009),
(4102802,'Bela Vista do Paraíso','PR',410021),
(4102901,'Bituruna','PR',410003),
(4103008,'Boa Esperança','PR',410015),
(4103024,'Boa Esperança do Iguaçu','PR',410012),
(4103040,'Boa Ventura de São Roque','PR',410005),
(4103057,'Boa Vista da Aparecida','PR',410006),
(4103107,'Bocaiúva do Sul','PR',410001),
(4103156,'Bom Jesus do Sul','PR',410009),
(4103206,'Bom Sucesso','PR',410023),
(4103222,'Bom Sucesso do Sul','PR',410010),
(4103305,'Borrazópolis','PR',410023),
(4103354,'Braganey','PR',410006),
(4103370,'Brasilândia do Sul','PR',410016),
(4103404,'Cafeara','PR',410021),
(4103453,'Cafelândia','PR',410006),
(4103479,'Cafezal do Sul','PR',410016),
(4103503,'Califórnia','PR',410023),
(4103602,'Cambará','PR',410022),
(4103800,'Cambira','PR',410023),
(4103701,'Cambé','PR',410021),
(4104006,'Campina Grande do Sul','PR',410001),
(4103909,'Campina da Lagoa','PR',410015),
(4103958,'Campina do Simão','PR',410004),
(4104055,'Campo Bonito','PR',410006),
(4104204,'Campo Largo','PR',410001),
(4104253,'Campo Magro','PR',410001),
(4104303,'Campo Mourão','PR',410015),
(4104105,'Campo do Tenente','PR',410001),
(4104428,'Candói','PR',410004),
(4104451,'Cantagalo','PR',410004),
(4104501,'Capanema','PR',410009),
(4104600,'Capitão Leônidas Marques','PR',410006),
(4104659,'Carambeí','PR',410027),
(4104709,'Carlópolis','PR',410022),
(4104808,'Cascavel','PR',410006),
(4104907,'Castro','PR',410027),
(4105003,'Catanduvas','PR',410006),
(4105102,'Centenário do Sul','PR',410021),
(4105201,'Cerro Azul','PR',410001),
(4105409,'Chopinzinho','PR',410010),
(4105508,'Cianorte','PR',410018),
(4105607,'Cidade Gaúcha','PR',410016),
(4105706,'Clevelândia','PR',410010),
(4105805,'Colombo','PR',410001),
(4105904,'Colorado','PR',410019),
(4106001,'Congonhinhas','PR',410024),
(4106100,'Conselheiro Mairinck','PR',410026),
(4106209,'Contenda','PR',410001),
(4106308,'Corbélia','PR',410006),
(4106407,'Cornélio Procópio','PR',410024),
(4106456,'Coronel Domingos Soares','PR',410010),
(4106506,'Coronel Vivida','PR',410010),
(4106555,'Corumbataí do Sul','PR',410015),
(4106803,'Cruz Machado','PR',410003),
(4106571,'Cruzeiro do Iguaçu','PR',410012),
(4106605,'Cruzeiro do Oeste','PR',410016),
(4106704,'Cruzeiro do Sul','PR',410019),
(4106852,'Cruzmaltina','PR',410025),
(4106902,'Curitiba','PR',410001),
(4107009,'Curiúva','PR',410028),
(4104402,'Cândido de Abreu','PR',410025),
(4105300,'Céu Azul','PR',410006),
(4107157,'Diamante D''Oeste','PR',410006),
(4107108,'Diamante do Norte','PR',410017),
(4107124,'Diamante do Sul','PR',410006),
(4107207,'Dois Vizinhos','PR',410012),
(4107256,'Douradina','PR',410016),
(4107306,'Doutor Camargo','PR',410014),
(4128633,'Doutor Ulysses','PR',410001),
(4107504,'Engenheiro Beltrão','PR',410015),
(4107538,'Entre Rios do Oeste','PR',410013),
(4107405,'Enéas Marques','PR',410009),
(4107520,'Esperança Nova','PR',410016),
(4107546,'Espigão Alto do Iguaçu','PR',410011),
(4107553,'Farol','PR',410015),
(4107603,'Faxinal','PR',410025),
(4107652,'Fazenda Rio Grande','PR',410001),
(4107736,'Fernandes Pinheiro','PR',410029),
(4107751,'Figueira','PR',410026),
(4107850,'Flor da Serra do Sul','PR',410009),
(4107801,'Floraí','PR',410014),
(4107900,'Floresta','PR',410014),
(4108007,'Florestópolis','PR',410021),
(4108106,'Flórida','PR',410014),
(4108205,'Formosa do Oeste','PR',410008),
(4108304,'Foz do Iguaçu','PR',410007),
(4108452,'Foz do Jordão','PR',410004),
(4108320,'Francisco Alves','PR',410016),
(4108403,'Francisco Beltrão','PR',410009),
(4107702,'Fênix','PR',410015),
(4108502,'General Carneiro','PR',410003),
(4108551,'Godoy Moreira','PR',410025),
(4108601,'Goioerê','PR',410015),
(4108650,'Goioxim','PR',410004),
(4108700,'Grandes Rios','PR',410025),
(4108908,'Guairaçá','PR',410017),
(4108957,'Guamiranga','PR',410004),
(4109005,'Guapirama','PR',410022),
(4109104,'Guaporema','PR',410018),
(4109203,'Guaraci','PR',410021),
(4109302,'Guaraniaçu','PR',410006),
(4109401,'Guarapuava','PR',410004),
(4109500,'Guaraqueçaba','PR',410002),
(4109609,'Guaratuba','PR',410002),
(4108809,'Guaíra','PR',410008),
(4109658,'Honório Serpa','PR',410010),
(4109708,'Ibaiti','PR',410026),
(4109757,'Ibema','PR',410006),
(4109807,'Ibiporã','PR',410021),
(4109906,'Icaraíma','PR',410016),
(4110003,'Iguaraçu','PR',410014),
(4110052,'Iguatu','PR',410006),
(4110078,'Imbaú','PR',410028),
(4110102,'Imbituva','PR',410029),
(4110300,'Inajá','PR',410019),
(4110409,'Indianópolis','PR',410018),
(4110201,'Inácio Martins','PR',410004),
(4110508,'Ipiranga','PR',410027),
(4110607,'Iporã','PR',410016),
(4110656,'Iracema do Oeste','PR',410008),
(4110706,'Irati','PR',410029),
(4110805,'Iretama','PR',410015),
(4110904,'Itaguajé','PR',410019),
(4110953,'Itaipulândia','PR',410007),
(4111001,'Itambaracá','PR',410024),
(4111100,'Itambé','PR',410014),
(4111209,'Itapejara d''Oeste','PR',410010),
(4111258,'Itaperuçu','PR',410001),
(4111308,'Itaúna do Sul','PR',410017),
(4111506,'Ivaiporã','PR',410025),
(4111605,'Ivatuba','PR',410014),
(4111555,'Ivaté','PR',410016),
(4111407,'Ivaí','PR',410027),
(4111704,'Jaboti','PR',410026),
(4111803,'Jacarezinho','PR',410022),
(4111902,'Jaguapitã','PR',410021),
(4112009,'Jaguariaíva','PR',410027),
(4112108,'Jandaia do Sul','PR',410023),
(4112207,'Janiópolis','PR',410015),
(4112306,'Japira','PR',410026),
(4112405,'Japurá','PR',410018),
(4112504,'Jardim Alegre','PR',410025),
(4112603,'Jardim Olinda','PR',410019),
(4112702,'Jataizinho','PR',410021),
(4112751,'Jesuítas','PR',410008),
(4112801,'Joaquim Távora','PR',410022),
(4112900,'Jundiaí do Sul','PR',410022),
(4112959,'Juranda','PR',410015),
(4113007,'Jussara','PR',410018),
(4113106,'Kaloré','PR',410023),
(4113205,'Lapa','PR',410001),
(4113254,'Laranjal','PR',410005),
(4113304,'Laranjeiras do Sul','PR',410011),
(4113403,'Leópolis','PR',410024),
(4113429,'Lidianópolis','PR',410025),
(4113452,'Lindoeste','PR',410006),
(4113502,'Loanda','PR',410020),
(4113601,'Lobato','PR',410019),
(4113700,'Londrina','PR',410021),
(4113734,'Luiziana','PR',410015),
(4113759,'Lunardelli','PR',410025),
(4113809,'Lupionópolis','PR',410021),
(4113908,'Mallet','PR',410029),
(4114005,'Mamborê','PR',410015),
(4114203,'Mandaguari','PR',410014),
(4114104,'Mandaguaçu','PR',410014),
(4114302,'Mandirituba','PR',410001),
(4114351,'Manfrinópolis','PR',410009),
(4114401,'Mangueirinha','PR',410010),
(4114500,'Manoel Ribas','PR',410025),
(4114609,'Marechal Cândido Rondon','PR',410013),
(4114708,'Maria Helena','PR',410016),
(4114807,'Marialva','PR',410014),
(4115002,'Marilena','PR',410017),
(4115101,'Mariluz','PR',410016),
(4114906,'Marilândia do Sul','PR',410023),
(4115200,'Maringá','PR',410014),
(4115358,'Maripá','PR',410008),
(4115309,'Mariópolis','PR',410010),
(4115408,'Marmeleiro','PR',410009),
(4115457,'Marquinho','PR',410011),
(4115507,'Marumbi','PR',410023),
(4115606,'Matelândia','PR',410006),
(4115705,'Matinhos','PR',410002),
(4115739,'Mato Rico','PR',410005),
(4115754,'Mauá da Serra','PR',410023),
(4115804,'Medianeira','PR',410007),
(4115853,'Mercedes','PR',410013),
(4115903,'Mirador','PR',410017),
(4116000,'Miraselva','PR',410021),
(4116059,'Missal','PR',410007),
(4116109,'Moreira Sales','PR',410015),
(4116208,'Morretes','PR',410002),
(4116307,'Munhoz de Melo','PR',410014),
(4116406,'Nossa Senhora das Graças','PR',410019),
(4116505,'Nova Aliança do Ivaí','PR',410017),
(4116604,'Nova América da Colina','PR',410024),
(4116703,'Nova Aurora','PR',410006),
(4116802,'Nova Cantu','PR',410015),
(4116901,'Nova Esperança','PR',410014),
(4116950,'Nova Esperança do Sudoeste','PR',410009),
(4117008,'Nova Fátima','PR',410024),
(4117057,'Nova Laranjeiras','PR',410011),
(4117107,'Nova Londrina','PR',410017),
(4117206,'Nova Olímpia','PR',410016),
(4117255,'Nova Prata do Iguaçu','PR',410012),
(4117214,'Nova Santa Bárbara','PR',410024),
(4117222,'Nova Santa Rosa','PR',410013),
(4117271,'Nova Tebas','PR',410005),
(4117297,'Novo Itacolomi','PR',410023),
(4117305,'Ortigueira','PR',410028),
(4117404,'Ourizona','PR',410014),
(4117453,'Ouro Verde do Oeste','PR',410008),
(4117503,'Paiçandu','PR',410014),
(4117602,'Palmas','PR',410010),
(4117701,'Palmeira','PR',410027),
(4117800,'Palmital','PR',410005),
(4117909,'Palotina','PR',410008),
(4118105,'Paranacity','PR',410019),
(4118204,'Paranaguá','PR',410002),
(4118303,'Paranapoema','PR',410019),
(4118402,'Paranavaí','PR',410017),
(4118006,'Paraíso do Norte','PR',410017),
(4118451,'Pato Bragado','PR',410013),
(4118501,'Pato Branco','PR',410010),
(4118600,'Paula Freitas','PR',410003),
(4118709,'Paulo Frontin','PR',410003),
(4118808,'Peabiru','PR',410015),
(4118857,'Perobal','PR',410016),
(4119152,'Pinhais','PR',410001),
(4119251,'Pinhal de São Bento','PR',410009),
(4119202,'Pinhalão','PR',410026),
(4119301,'Pinhão','PR',410004),
(4119509,'Piraquara','PR',410001),
(4119400,'Piraí do Sul','PR',410027),
(4119608,'Pitanga','PR',410005),
(4119657,'Pitangueiras','PR',410021),
(4119103,'Piên','PR',410001),
(4119707,'Planaltina do Paraná','PR',410017),
(4119806,'Planalto','PR',410009),
(4119905,'Ponta Grossa','PR',410027),
(4119954,'Pontal do Paraná','PR',410002),
(4120002,'Porecatu','PR',410021),
(4120101,'Porto Amazonas','PR',410027),
(4120150,'Porto Barreiro','PR',410011),
(4120200,'Porto Rico','PR',410020),
(4120309,'Porto Vitória','PR',410003),
(4120333,'Prado Ferreira','PR',410021),
(4120358,'Pranchita','PR',410009),
(4120408,'Presidente Castelo Branco','PR',410014),
(4120507,'Primeiro de Maio','PR',410021),
(4120606,'Prudentópolis','PR',410004),
(4118907,'Pérola','PR',410016),
(4119004,'Pérola d''Oeste','PR',410009),
(4120655,'Quarto Centenário','PR',410015),
(4120705,'Quatiguá','PR',410022),
(4120804,'Quatro Barras','PR',410001),
(4120853,'Quatro Pontes','PR',410013),
(4120903,'Quedas do Iguaçu','PR',410011),
(4121000,'Querência do Norte','PR',410020),
(4121109,'Quinta do Sol','PR',410015),
(4121208,'Quitandinha','PR',410001),
(4121257,'Ramilândia','PR',410006),
(4121307,'Rancho Alegre','PR',410024),
(4121356,'Rancho Alegre D''Oeste','PR',410015),
(4121406,'Realeza','PR',410009),
(4121505,'Rebouças','PR',410029),
(4121604,'Renascença','PR',410009),
(4121703,'Reserva','PR',410028),
(4121752,'Reserva do Iguaçu','PR',410004),
(4121802,'Ribeirão Claro','PR',410022),
(4121901,'Ribeirão do Pinhal','PR',410022),
(4122008,'Rio Azul','PR',410029),
(4122107,'Rio Bom','PR',410023),
(4122156,'Rio Bonito do Iguaçu','PR',410011),
(4122172,'Rio Branco do Ivaí','PR',410025),
(4122206,'Rio Branco do Sul','PR',410001),
(4122305,'Rio Negro','PR',410001),
(4122404,'Rolândia','PR',410021),
(4122503,'Roncador','PR',410015),
(4122602,'Rondon','PR',410018),
(4122651,'Rosário do Ivaí','PR',410025),
(4122701,'Sabáudia','PR',410021),
(4122800,'Salgado Filho','PR',410009),
(4122909,'Salto do Itararé','PR',410022),
(4123006,'Salto do Lontra','PR',410012),
(4123105,'Santa Amélia','PR',410024),
(4123204,'Santa Cecília do Pavão','PR',410024),
(4123303,'Santa Cruz de Monte Castelo','PR',410020),
(4123402,'Santa Fé','PR',410014),
(4123501,'Santa Helena','PR',410008),
(4123600,'Santa Inês','PR',410019),
(4123709,'Santa Isabel do Ivaí','PR',410020),
(4123808,'Santa Izabel do Oeste','PR',410009),
(4123824,'Santa Lúcia','PR',410006),
(4123857,'Santa Maria do Oeste','PR',410005),
(4123907,'Santa Mariana','PR',410024),
(4123956,'Santa Mônica','PR',410020),
(4124020,'Santa Tereza do Oeste','PR',410006),
(4124053,'Santa Terezinha de Itaipu','PR',410007),
(4124004,'Santana do Itararé','PR',410022),
(4124103,'Santo Antônio da Platina','PR',410022),
(4124202,'Santo Antônio do Caiuá','PR',410017),
(4124301,'Santo Antônio do Paraíso','PR',410024),
(4124400,'Santo Antônio do Sudoeste','PR',410009),
(4124509,'Santo Inácio','PR',410019),
(4126207,'Sapopema','PR',410024),
(4126256,'Sarandi','PR',410014),
(4126272,'Saudade do Iguaçu','PR',410010),
(4126306,'Sengés','PR',410027),
(4126355,'Serranópolis do Iguaçu','PR',410007),
(4126405,'Sertaneja','PR',410024),
(4126504,'Sertanópolis','PR',410021),
(4126603,'Siqueira Campos','PR',410022),
(4126652,'Sulina','PR',410010),
(4124608,'São Carlos do Ivaí','PR',410017),
(4124707,'São Jerônimo da Serra','PR',410024),
(4125209,'São Jorge d''Oeste','PR',410012),
(4125308,'São Jorge do Ivaí','PR',410014),
(4125357,'São Jorge do Patrocínio','PR',410016),
(4125407,'São José da Boa Vista','PR',410022),
(4125456,'São José das Palmeiras','PR',410008),
(4125506,'São José dos Pinhais','PR',410001),
(4124806,'São João','PR',410010),
(4124905,'São João do Caiuá','PR',410017),
(4125001,'São João do Ivaí','PR',410025),
(4125100,'São João do Triunfo','PR',410027),
(4125555,'São Manoel do Paraná','PR',410018),
(4125605,'São Mateus do Sul','PR',410003),
(4125704,'São Miguel do Iguaçu','PR',410007),
(4125753,'São Pedro do Iguaçu','PR',410008),
(4125803,'São Pedro do Ivaí','PR',410023),
(4125902,'São Pedro do Paraná','PR',410020),
(4126009,'São Sebastião da Amoreira','PR',410024),
(4126108,'São Tomé','PR',410018),
(4126678,'Tamarana','PR',410021),
(4126702,'Tamboara','PR',410017),
(4126801,'Tapejara','PR',410018),
(4126900,'Tapira','PR',410016),
(4127007,'Teixeira Soares','PR',410029),
(4127106,'Telêmaco Borba','PR',410028),
(4127205,'Terra Boa','PR',410018),
(4127304,'Terra Rica','PR',410017),
(4127403,'Terra Roxa','PR',410008),
(4127502,'Tibagi','PR',410028),
(4127601,'Tijucas do Sul','PR',410001),
(4127700,'Toledo','PR',410008),
(4127809,'Tomazina','PR',410022),
(4127858,'Três Barras do Paraná','PR',410006),
(4127882,'Tunas do Paraná','PR',410001),
(4127908,'Tuneiras do Oeste','PR',410018),
(4127957,'Tupãssi','PR',410008),
(4127965,'Turvo','PR',410004),
(4128005,'Ubiratã','PR',410015),
(4128104,'Umuarama','PR',410016),
(4128302,'Uniflor','PR',410014),
(4128203,'União da Vitória','PR',410003),
(4128401,'Uraí','PR',410024),
(4128534,'Ventania','PR',410028),
(4128559,'Vera Cruz do Oeste','PR',410006),
(4128609,'Verê','PR',410009),
(4128658,'Virmond','PR',410011),
(4128708,'Vitorino','PR',410010),
(4128500,'Wenceslau Braz','PR',410022),
(4128807,'Xambrê','PR',410016),
(4101150,'Ângulo','PR',410014),
(3300100,'Angra dos Reis','RJ',330002),
(3300159,'Aperibé','RJ',330012),
(3300209,'Araruama','RJ',330013),
(3300225,'Areal','RJ',330007),
(3300233,'Armação dos Búzios','RJ',330013),
(3300258,'Arraial do Cabo','RJ',330013),
(3300407,'Barra Mansa','RJ',330004),
(3300308,'Barra do Piraí','RJ',330004),
(3300456,'Belford Roxo','RJ',330001),
(3300506,'Bom Jardim','RJ',330008),
(3300605,'Bom Jesus do Itabapoana','RJ',330011),
(3300704,'Cabo Frio','RJ',330013),
(3300803,'Cachoeiras de Macacu','RJ',330003),
(3300902,'Cambuci','RJ',330012),
(3301009,'Campos dos Goytacazes','RJ',330010),
(3301108,'Cantagalo','RJ',330008),
(3300936,'Carapebus','RJ',330014),
(3301157,'Cardoso Moreira','RJ',330010),
(3301207,'Carmo','RJ',330008),
(3301306,'Casimiro de Abreu','RJ',330014),
(3300951,'Comendador Levy Gasparian','RJ',330009),
(3301405,'Conceição de Macabu','RJ',330014),
(3301504,'Cordeiro','RJ',330008),
(3301603,'Duas Barras','RJ',330008),
(3301702,'Duque de Caxias','RJ',330001),
(3301801,'Engenheiro Paulo de Frontin','RJ',330004),
(3301850,'Guapimirim','RJ',330001),
(3301876,'Iguaba Grande','RJ',330013),
(3301900,'Itaboraí','RJ',330001),
(3302007,'Itaguaí','RJ',330001),
(3302056,'Italva','RJ',330010),
(3302106,'Itaocara','RJ',330012),
(3302205,'Itaperuna','RJ',330011),
(3302254,'Itatiaia','RJ',330005),
(3302270,'Japeri','RJ',330001),
(3302304,'Laje do Muriaé','RJ',330011),
(3302403,'Macaé','RJ',330014),
(3302452,'Macuco','RJ',330008),
(3302502,'Magé','RJ',330001),
(3302601,'Mangaratiba','RJ',330001),
(3302700,'Maricá','RJ',330001),
(3302809,'Mendes','RJ',330004),
(3302858,'Mesquita','RJ',330001),
(3302908,'Miguel Pereira','RJ',330006),
(3303005,'Miracema','RJ',330012),
(3303104,'Natividade','RJ',330011),
(3303203,'Nilópolis','RJ',330001),
(3303302,'Niterói','RJ',330001),
(3303401,'Nova Friburgo','RJ',330008),
(3303500,'Nova Iguaçu','RJ',330001),
(3303609,'Paracambi','RJ',330001),
(3303807,'Paraty','RJ',330002),
(3303708,'Paraíba do Sul','RJ',330009),
(3303856,'Paty do Alferes','RJ',330006),
(3303906,'Petrópolis','RJ',330007),
(3303955,'Pinheiral','RJ',330004),
(3304003,'Piraí','RJ',330004),
(3304102,'Porciúncula','RJ',330011),
(3304110,'Porto Real','RJ',330005),
(3304128,'Quatis','RJ',330005),
(3304144,'Queimados','RJ',330001),
(3304151,'Quissamã','RJ',330014),
(3304201,'Resende','RJ',330005),
(3304300,'Rio Bonito','RJ',330003),
(3304409,'Rio Claro','RJ',330004),
(3304508,'Rio das Flores','RJ',330006),
(3304524,'Rio das Ostras','RJ',330014),
(3304557,'Rio de Janeiro','RJ',330001),
(3304607,'Santa Maria Madalena','RJ',330008),
(3304706,'Santo Antônio de Pádua','RJ',330012),
(3305406,'Sapucaia','RJ',330009),
(3305505,'Saquarema','RJ',330001),
(3305554,'Seropédica','RJ',330001),
(3305604,'Silva Jardim','RJ',330003),
(3305703,'Sumidouro','RJ',330008),
(3304805,'São Fidélis','RJ',330010),
(3304755,'São Francisco de Itabapoana','RJ',330010),
(3304904,'São Gonçalo','RJ',330001),
(3305133,'São José de Ubá','RJ',330011),
(3305158,'São José do Vale do Rio Preto','RJ',330007),
(3305000,'São João da Barra','RJ',330010),
(3305109,'São João de Meriti','RJ',330001),
(3305208,'São Pedro da Aldeia','RJ',330013),
(3305307,'São Sebastião do Alto','RJ',330008),
(3305752,'Tanguá','RJ',330001),
(3305802,'Teresópolis','RJ',330007),
(3305901,'Trajano de Moraes','RJ',330008),
(3306008,'Três Rios','RJ',330009),
(3306107,'Valença','RJ',330006),
(3306156,'Varre-Sai','RJ',330011),
(3306206,'Vassouras','RJ',330006),
(3306305,'Volta Redonda','RJ',330004),
(2400109,'Acari','RN',240008),
(2400307,'Afonso Bezerra','RN',240011),
(2400505,'Alexandria','RN',240010),
(2400604,'Almino Afonso','RN',240010),
(2400703,'Alto do Rodrigues','RN',240011),
(2400802,'Angicos','RN',240011),
(2400901,'Antônio Martins','RN',240010),
(2401008,'Apodi','RN',240009),
(2401107,'Areia Branca','RN',240009),
(2401206,'Arez','RN',240003),
(2400208,'Assú','RN',240011),
(2401453,'Baraúna','RN',240009),
(2401503,'Barcelona','RN',240006),
(2401404,'Baía Formosa','RN',240003),
(2401602,'Bento Fernandes','RN',240001),
(2401651,'Bodó','RN',240008),
(2401701,'Bom Jesus','RN',240001),
(2401800,'Brejinho','RN',240001),
(2402006,'Caicó','RN',240007),
(2401859,'Caiçara do Norte','RN',240005),
(2401909,'Caiçara do Rio do Vento','RN',240006),
(2401305,'Campo Grande','RN',240009),
(2402105,'Campo Redondo','RN',240004),
(2402204,'Canguaretama','RN',240003),
(2402303,'Caraúbas','RN',240009),
(2402501,'Carnaubais','RN',240011),
(2402402,'Carnaúba dos Dantas','RN',240008),
(2402600,'Ceará-Mirim','RN',240001),
(2402709,'Cerro Corá','RN',240008),
(2402808,'Coronel Ezequiel','RN',240004),
(2402907,'Coronel João Pessoa','RN',240010),
(2403004,'Cruzeta','RN',240007),
(2403103,'Currais Novos','RN',240008),
(2403202,'Doutor Severiano','RN',240010),
(2403301,'Encanto','RN',240010),
(2403400,'Equador','RN',240007),
(2403509,'Espírito Santo','RN',240003),
(2403608,'Extremoz','RN',240001),
(2403707,'Felipe Guerra','RN',240009),
(2403756,'Fernando Pedroza','RN',240011),
(2403806,'Florânia','RN',240008),
(2403905,'Francisco Dantas','RN',240010),
(2404002,'Frutuoso Gomes','RN',240010),
(2404101,'Galinhos','RN',240005),
(2404200,'Goianinha','RN',240003),
(2404309,'Governador Dix-Sept Rosado','RN',240009),
(2404408,'Grossos','RN',240009),
(2404507,'Guamaré','RN',240011),
(2404606,'Ielmo Marinho','RN',240001),
(2404705,'Ipanguaçu','RN',240011),
(2404804,'Ipueira','RN',240007),
(2404853,'Itajá','RN',240011),
(2404903,'Itaú','RN',240009),
(2405108,'Jandaíra','RN',240005),
(2405207,'Janduís','RN',240009),
(2405306,'Januário Cicco','RN',240002),
(2405405,'Japi','RN',240004),
(2405504,'Jardim de Angicos','RN',240005),
(2405603,'Jardim de Piranhas','RN',240007),
(2405702,'Jardim do Seridó','RN',240007),
(2405009,'Jaçanã','RN',240004),
(2406007,'José da Penha','RN',240010),
(2405801,'João Câmara','RN',240005),
(2405900,'João Dias','RN',240010),
(2406106,'Jucurutu','RN',240007),
(2406155,'Jundiá','RN',240001),
(2406502,'Lagoa Nova','RN',240008),
(2406601,'Lagoa Salgada','RN',240001),
(2406205,'Lagoa d''Anta','RN',240002),
(2406304,'Lagoa de Pedras','RN',240002),
(2406403,'Lagoa de Velhos','RN',240006),
(2406700,'Lajes','RN',240011),
(2406809,'Lajes Pintadas','RN',240004),
(2406908,'Lucrécia','RN',240010),
(2407005,'Luís Gomes','RN',240010),
(2407203,'Macau','RN',240011),
(2407104,'Macaíba','RN',240001),
(2407252,'Major Sales','RN',240010),
(2407302,'Marcelino Vieira','RN',240010),
(2407401,'Martins','RN',240010),
(2407500,'Maxaranguape','RN',240001),
(2407609,'Messias Targino','RN',240009),
(2407708,'Montanhas','RN',240003),
(2407807,'Monte Alegre','RN',240001),
(2407906,'Monte das Gameleiras','RN',240002),
(2408003,'Mossoró','RN',240009),
(2408102,'Natal','RN',240001),
(2408300,'Nova Cruz','RN',240002),
(2408201,'Nísia Floresta','RN',240001),
(2408409,'Olho d''Água do Borges','RN',240010),
(2408508,'Ouro Branco','RN',240007),
(2408607,'Paraná','RN',240010),
(2408805,'Parazinho','RN',240005),
(2408706,'Paraú','RN',240011),
(2408904,'Parelhas','RN',240007),
(2403251,'Parnamirim','RN',240001),
(2409100,'Passa e Fica','RN',240002),
(2409209,'Passagem','RN',240002),
(2409308,'Patu','RN',240010),
(2409407,'Pau dos Ferros','RN',240010),
(2409506,'Pedra Grande','RN',240005),
(2409605,'Pedra Preta','RN',240005),
(2409704,'Pedro Avelino','RN',240005),
(2409803,'Pedro Velho','RN',240003),
(2409902,'Pendências','RN',240011),
(2410009,'Pilões','RN',240010),
(2410207,'Portalegre','RN',240010),
(2410256,'Porto do Mangue','RN',240011),
(2410108,'Poço Branco','RN',240001),
(2410405,'Pureza','RN',240001),
(2410504,'Rafael Fernandes','RN',240010),
(2410603,'Rafael Godeiro','RN',240010),
(2410702,'Riacho da Cruz','RN',240010),
(2410801,'Riacho de Santana','RN',240010),
(2410900,'Riachuelo','RN',240006),
(2408953,'Rio do Fogo','RN',240001),
(2411007,'Rodolfo Fernandes','RN',240009),
(2411106,'Ruy Barbosa','RN',240006),
(2411205,'Santa Cruz','RN',240004),
(2409332,'Santa Maria','RN',240006),
(2411403,'Santana do Matos','RN',240011),
(2411429,'Santana do Seridó','RN',240007),
(2411502,'Santo Antônio','RN',240002),
(2413102,'Senador Elói de Souza','RN',240006),
(2413201,'Senador Georgino Avelino','RN',240001),
(2410306,'Serra Caiada','RN',240002),
(2413409,'Serra Negra do Norte','RN',240007),
(2413300,'Serra de São Bento','RN',240002),
(2413359,'Serra do Mel','RN',240009),
(2413508,'Serrinha','RN',240002),
(2413557,'Serrinha dos Pintos','RN',240010),
(2413607,'Severiano Melo','RN',240009),
(2411601,'São Bento do Norte','RN',240005),
(2411700,'São Bento do Trairí','RN',240004),
(2411809,'São Fernando','RN',240007),
(2411908,'São Francisco do Oeste','RN',240010),
(2412005,'São Gonçalo do Amarante','RN',240001),
(2412203,'São José de Mipibu','RN',240001),
(2412302,'São José do Campestre','RN',240002),
(2412401,'São José do Seridó','RN',240007),
(2412104,'São João do Sabugi','RN',240007),
(2412500,'São Miguel','RN',240010),
(2412559,'São Miguel do Gostoso','RN',240001),
(2412609,'São Paulo do Potengi','RN',240006),
(2412708,'São Pedro','RN',240006),
(2412807,'São Rafael','RN',240011),
(2412906,'São Tomé','RN',240006),
(2413003,'São Vicente','RN',240008),
(2413706,'Sítio Novo','RN',240004),
(2413805,'Taboleiro Grande','RN',240010),
(2413904,'Taipu','RN',240001),
(2414001,'Tangará','RN',240004),
(2414100,'Tenente Ananias','RN',240010),
(2414159,'Tenente Laurentino Cruz','RN',240008),
(2411056,'Tibau','RN',240009),
(2414209,'Tibau do Sul','RN',240003),
(2414308,'Timbaúba dos Batistas','RN',240007),
(2414407,'Touros','RN',240001),
(2414456,'Triunfo Potiguar','RN',240011),
(2414506,'Umarizal','RN',240010),
(2414605,'Upanema','RN',240009),
(2414753,'Venha-Ver','RN',240010),
(2414803,'Vera Cruz','RN',240001),
(2415008,'Vila Flor','RN',240003),
(2414902,'Viçosa','RN',240010),
(2414704,'Várzea','RN',240002),
(2400406,'Água Nova','RN',240010),
(1100015,'Alta Floresta D''Oeste','RO',110005),
(1100379,'Alto Alegre dos Parecis','RO',110005),
(1100403,'Alto Paraíso','RO',110002),
(1100346,'Alvorada D''Oeste','RO',110004),
(1100023,'Ariquemes','RO',110002),
(1100452,'Buritis','RO',110002),
(1100031,'Cabixi','RO',110006),
(1100601,'Cacaulândia','RO',110002),
(1100049,'Cacoal','RO',110005),
(1100700,'Campo Novo de Rondônia','RO',110002),
(1100809,'Candeias do Jamari','RO',110001),
(1100908,'Castanheiras','RO',110005),
(1100056,'Cerejeiras','RO',110006),
(1100924,'Chupinguaia','RO',110006),
(1100064,'Colorado do Oeste','RO',110006),
(1100072,'Corumbiara','RO',110006),
(1100080,'Costa Marques','RO',110004),
(1100940,'Cujubim','RO',110002),
(1100098,'Espigão D''Oeste','RO',110005),
(1101005,'Governador Jorge Teixeira','RO',110003),
(1100106,'Guajará-Mirim','RO',110001),
(1101104,'Itapuã do Oeste','RO',110001),
(1100114,'Jaru','RO',110003),
(1100122,'Ji-Paraná','RO',110004),
(1100130,'Machadinho D''Oeste','RO',110003),
(1101203,'Ministro Andreazza','RO',110005),
(1101302,'Mirante da Serra','RO',110004),
(1101401,'Monte Negro','RO',110002),
(1100148,'Nova Brasilândia D''Oeste','RO',110005),
(1100338,'Nova Mamoré','RO',110001),
(1101435,'Nova União','RO',110004),
(1100502,'Novo Horizonte do Oeste','RO',110005),
(1100155,'Ouro Preto do Oeste','RO',110004),
(1101450,'Parecis','RO',110005),
(1100189,'Pimenta Bueno','RO',110005),
(1101468,'Pimenteiras do Oeste','RO',110006),
(1100205,'Porto Velho','RO',110001),
(1100254,'Presidente Médici','RO',110004),
(1101476,'Primavera de Rondônia','RO',110005),
(1100262,'Rio Crespo','RO',110002),
(1100288,'Rolim de Moura','RO',110005),
(1100296,'Santa Luzia D''Oeste','RO',110005),
(1101500,'Seringueiras','RO',110004),
(1101484,'São Felipe D''Oeste','RO',110005),
(1101492,'São Francisco do Guaporé','RO',110004),
(1100320,'São Miguel do Guaporé','RO',110004),
(1101559,'Teixeirópolis','RO',110004),
(1101609,'Theobroma','RO',110003),
(1101708,'Urupá','RO',110004),
(1101757,'Vale do Anari','RO',110003),
(1101807,'Vale do Paraíso','RO',110004),
(1100304,'Vilhena','RO',110006),
(1400050,'Alto Alegre','RR',140001),
(1400027,'Amajari','RR',140002),
(1400100,'Boa Vista','RR',140001),
(1400159,'Bonfim','RR',140001),
(1400175,'Cantá','RR',140001),
(1400209,'Caracaraí','RR',140004),
(1400233,'Caroebe','RR',140003),
(1400282,'Iracema','RR',140004),
(1400308,'Mucajaí','RR',140001),
(1400407,'Normandia','RR',140002),
(1400456,'Pacaraima','RR',140002),
(1400472,'Rorainópolis','RR',140003),
(1400506,'São João da Baliza','RR',140003),
(1400605,'São Luiz do Anauá','RR',140003),
(1400704,'Uiramutã','RR',140002),
(4300034,'Aceguá','RS',430010),
(4300109,'Agudo','RS',430011),
(4300208,'Ajuricaba','RS',430018),
(4300307,'Alecrim','RS',430019),
(4300406,'Alegrete','RS',430015),
(4300455,'Alegria','RS',430023),
(4300471,'Almirante Tamandaré do Sul','RS',430028),
(4300505,'Alpestre','RS',430035),
(4300554,'Alto Alegre','RS',430025),
(4300570,'Alto Feliz','RS',430036),
(4300604,'Alvorada','RS',430001),
(4300638,'Amaral Ferrador','RS',430005),
(4300646,'Ametista do Sul','RS',430029),
(4300661,'André da Rocha','RS',430038),
(4300703,'Anta Gorda','RS',430043),
(4300802,'Antônio Prado','RS',430036),
(4300851,'Arambaré','RS',430005),
(4300877,'Araricá','RS',430002),
(4300901,'Aratiba','RS',430026),
(4301305,'Arroio Grande','RS',430009),
(4301008,'Arroio do Meio','RS',430041),
(4301073,'Arroio do Padre','RS',430009),
(4301057,'Arroio do Sal','RS',430008),
(4301206,'Arroio do Tigre','RS',430042),
(4301107,'Arroio dos Ratos','RS',430001),
(4301404,'Arvorezinha','RS',430031),
(4301503,'Augusto Pestana','RS',430018),
(4301602,'Bagé','RS',430010),
(4301636,'Balneário Pinhal','RS',430003),
(4301958,'Barra Funda','RS',430028),
(4301859,'Barra do Guarita','RS',430021),
(4301875,'Barra do Quaraí','RS',430015),
(4301909,'Barra do Ribeiro','RS',430001),
(4301925,'Barra do Rio Azul','RS',430026),
(4301800,'Barracão','RS',430033),
(4302006,'Barros Cassal','RS',430031),
(4301651,'Barão','RS',430037),
(4301701,'Barão de Cotegipe','RS',430026),
(4301750,'Barão do Triunfo','RS',430001),
(4302055,'Benjamin Constant do Sul','RS',430026),
(4302105,'Bento Gonçalves','RS',430037),
(4302154,'Boa Vista das Missões','RS',430029),
(4302204,'Boa Vista do Buricá','RS',430023),
(4302220,'Boa Vista do Cadeado','RS',430027),
(4302238,'Boa Vista do Incra','RS',430027),
(4302253,'Boa Vista do Sul','RS',430037),
(4302303,'Bom Jesus','RS',430039),
(4302352,'Bom Princípio','RS',430002),
(4302378,'Bom Progresso','RS',430021),
(4302402,'Bom Retiro do Sul','RS',430041),
(4302451,'Boqueirão do Leão','RS',430041),
(4302501,'Bossoroca','RS',430022),
(4302584,'Bozano','RS',430018),
(4302600,'Braga','RS',430021),
(4302659,'Brochier','RS',430007),
(4302709,'Butiá','RS',430006),
(4302907,'Cacequi','RS',430011),
(4303004,'Cachoeira do Sul','RS',430013),
(4303103,'Cachoeirinha','RS',430001),
(4303202,'Cacique Doble','RS',430033),
(4303301,'Caibaté','RS',430022),
(4303400,'Caiçara','RS',430029),
(4303509,'Camaquã','RS',430005),
(4303558,'Camargo','RS',430030),
(4303608,'Cambará do Sul','RS',430036),
(4303673,'Campestre da Serra','RS',430036),
(4303707,'Campina das Missões','RS',430019),
(4303806,'Campinas do Sul','RS',430026),
(4303905,'Campo Bom','RS',430002),
(4304002,'Campo Novo','RS',430021),
(4304101,'Campos Borges','RS',430025),
(4304200,'Candelária','RS',430040),
(4304358,'Candiota','RS',430010),
(4304408,'Canela','RS',430036),
(4304507,'Canguçu','RS',430009),
(4304606,'Canoas','RS',430001),
(4304614,'Canudos do Vale','RS',430041),
(4304689,'Capela de Santana','RS',430002),
(4304697,'Capitão','RS',430041),
(4304671,'Capivari do Sul','RS',430001),
(4304622,'Capão Bonito do Sul','RS',430033),
(4304630,'Capão da Canoa','RS',430003),
(4304655,'Capão do Cipó','RS',430014),
(4304663,'Capão do Leão','RS',430009),
(4304705,'Carazinho','RS',430028),
(4304713,'Caraá','RS',430001),
(4304804,'Carlos Barbosa','RS',430037),
(4304853,'Carlos Gomes','RS',430026),
(4304903,'Casca','RS',430030),
(4304952,'Caseiros','RS',430033),
(4305009,'Catuípe','RS',430018),
(4305108,'Caxias do Sul','RS',430036),
(4302808,'Caçapava do Sul','RS',430012),
(4305116,'Centenário','RS',430026),
(4305124,'Cerrito','RS',430009),
(4305132,'Cerro Branco','RS',430013),
(4305157,'Cerro Grande','RS',430034),
(4305173,'Cerro Grande do Sul','RS',430005),
(4305207,'Cerro Largo','RS',430024),
(4305306,'Chapada','RS',430028),
(4305355,'Charqueadas','RS',430006),
(4305371,'Charrua','RS',430032),
(4305405,'Chiapetta','RS',430018),
(4305447,'Chuvisca','RS',430005),
(4305439,'Chuí','RS',430009),
(4305454,'Cidreira','RS',430003),
(4305504,'Ciríaco','RS',430030),
(4305587,'Colinas','RS',430041),
(4305603,'Colorado','RS',430028),
(4305702,'Condor','RS',430018),
(4305801,'Constantina','RS',430028),
(4305835,'Coqueiro Baixo','RS',430041),
(4305850,'Coqueiros do Sul','RS',430028),
(4305871,'Coronel Barros','RS',430018),
(4305900,'Coronel Bicaco','RS',430018),
(4305934,'Coronel Pilar','RS',430037),
(4305959,'Cotiporã','RS',430037),
(4305975,'Coxilha','RS',430025),
(4306007,'Crissiumal','RS',430021),
(4306056,'Cristal','RS',430005),
(4306072,'Cristal do Sul','RS',430029),
(4306106,'Cruz Alta','RS',430027),
(4306130,'Cruzaltense','RS',430026),
(4306205,'Cruzeiro do Sul','RS',430041),
(4304309,'Cândido Godói','RS',430019),
(4306304,'David Canabarro','RS',430030),
(4306320,'Derrubadas','RS',430021),
(4306353,'Dezesseis de Novembro','RS',430022),
(4306379,'Dilermando de Aguiar','RS',430011),
(4306403,'Dois Irmãos','RS',430002),
(4306429,'Dois Irmãos das Missões','RS',430034),
(4306452,'Dois Lajeados','RS',430038),
(4306502,'Dom Feliciano','RS',430005),
(4306601,'Dom Pedrito','RS',430010),
(4306551,'Dom Pedro de Alcântara','RS',430008),
(4306700,'Dona Francisca','RS',430011),
(4306734,'Doutor Maurício Cardoso','RS',430023),
(4306759,'Doutor Ricardo','RS',430043),
(4306767,'Eldorado do Sul','RS',430001),
(4306809,'Encantado','RS',430043),
(4306908,'Encruzilhada do Sul','RS',430040),
(4306924,'Engenho Velho','RS',430028),
(4306957,'Entre Rios do Sul','RS',430026),
(4306932,'Entre-Ijuís','RS',430020),
(4306973,'Erebango','RS',430026),
(4307005,'Erechim','RS',430026),
(4307054,'Ernestina','RS',430025),
(4307203,'Erval Grande','RS',430026),
(4307302,'Erval Seco','RS',430029),
(4307401,'Esmeralda','RS',430039),
(4307450,'Esperança do Sul','RS',430021),
(4307500,'Espumoso','RS',430025),
(4307559,'Estação','RS',430026),
(4307708,'Esteio','RS',430001),
(4307807,'Estrela','RS',430041),
(4307815,'Estrela Velha','RS',430042),
(4307609,'Estância Velha','RS',430002),
(4307831,'Eugênio de Castro','RS',430020),
(4307864,'Fagundes Varela','RS',430037),
(4307906,'Farroupilha','RS',430036),
(4308003,'Faxinal do Soturno','RS',430011),
(4308052,'Faxinalzinho','RS',430026),
(4308078,'Fazenda Vilanova','RS',430041),
(4308102,'Feliz','RS',430036),
(4308201,'Flores da Cunha','RS',430036),
(4308250,'Floriano Peixoto','RS',430026),
(4308300,'Fontoura Xavier','RS',430031),
(4308409,'Formigueiro','RS',430011),
(4308433,'Forquetinha','RS',430041),
(4308458,'Fortaleza dos Valos','RS',430027),
(4308508,'Frederico Westphalen','RS',430029),
(4308607,'Garibaldi','RS',430037),
(4308656,'Garruchos','RS',430022),
(4308706,'Gaurama','RS',430026),
(4308805,'General Câmara','RS',430006),
(4308854,'Gentil','RS',430030),
(4308904,'Getúlio Vargas','RS',430026),
(4309001,'Giruá','RS',430020),
(4309050,'Glorinha','RS',430001),
(4309100,'Gramado','RS',430036),
(4309159,'Gramado Xavier','RS',430040),
(4309126,'Gramado dos Loureiros','RS',430035),
(4309209,'Gravataí','RS',430001),
(4309258,'Guabiju','RS',430038),
(4309407,'Guaporé','RS',430038),
(4309506,'Guarani das Missões','RS',430020),
(4309308,'Guaíba','RS',430001),
(4309555,'Harmonia','RS',430002),
(4307104,'Herval','RS',430009),
(4309571,'Herveiras','RS',430040),
(4309605,'Horizontina','RS',430023),
(4309654,'Hulha Negra','RS',430010),
(4309704,'Humaitá','RS',430021),
(4309753,'Ibarama','RS',430042),
(4309803,'Ibiaçá','RS',430032),
(4309902,'Ibiraiaras','RS',430033),
(4309951,'Ibirapuitã','RS',430031),
(4310009,'Ibirubá','RS',430027),
(4310108,'Igrejinha','RS',430004),
(4310207,'Ijuí','RS',430018),
(4310306,'Ilópolis','RS',430043),
(4310330,'Imbé','RS',430003),
(4310363,'Imigrante','RS',430041),
(4310405,'Independência','RS',430023),
(4310413,'Inhacorá','RS',430018),
(4310462,'Ipiranga do Sul','RS',430026),
(4310439,'Ipê','RS',430036),
(4310504,'Iraí','RS',430029),
(4310538,'Itaara','RS',430011),
(4310553,'Itacurubi','RS',430014),
(4310579,'Itapuca','RS',430031),
(4310603,'Itaqui','RS',430017),
(4310652,'Itati','RS',430003),
(4310702,'Itatiba do Sul','RS',430026),
(4310751,'Ivorá','RS',430011),
(4310801,'Ivoti','RS',430002),
(4310850,'Jaboticaba','RS',430029),
(4310876,'Jacuizinho','RS',430027),
(4310900,'Jacutinga','RS',430026),
(4311106,'Jaguari','RS',430011),
(4311007,'Jaguarão','RS',430009),
(4311122,'Jaquirana','RS',430039),
(4311130,'Jari','RS',430011),
(4311155,'Jóia','RS',430018),
(4311205,'Júlio de Castilhos','RS',430011),
(4311239,'Lagoa Bonita do Sul','RS',430042),
(4311304,'Lagoa Vermelha','RS',430033),
(4311270,'Lagoa dos Três Cantos','RS',430025),
(4311254,'Lagoão','RS',430042),
(4311403,'Lajeado','RS',430041),
(4311429,'Lajeado do Bugre','RS',430034),
(4311502,'Lavras do Sul','RS',430012),
(4311601,'Liberato Salzano','RS',430029),
(4311627,'Lindolfo Collor','RS',430002),
(4311643,'Linha Nova','RS',430002),
(4311700,'Machadinho','RS',430033),
(4311734,'Mampituba','RS',430008),
(4311759,'Manoel Viana','RS',430015),
(4311775,'Maquiné','RS',430003),
(4311791,'Maratá','RS',430007),
(4311809,'Marau','RS',430030),
(4311908,'Marcelino Ramos','RS',430026),
(4311981,'Mariana Pimentel','RS',430001),
(4312005,'Mariano Moro','RS',430026),
(4312054,'Marques de Souza','RS',430041),
(4312104,'Mata','RS',430011),
(4312138,'Mato Castelhano','RS',430025),
(4312153,'Mato Leitão','RS',430040),
(4312179,'Mato Queimado','RS',430024),
(4312203,'Maximiliano de Almeida','RS',430032),
(4311718,'Maçambará','RS',430017),
(4312252,'Minas do Leão','RS',430006),
(4312302,'Miraguaí','RS',430021),
(4312351,'Montauri','RS',430038),
(4312377,'Monte Alegre dos Campos','RS',430039),
(4312385,'Monte Belo do Sul','RS',430037),
(4312401,'Montenegro','RS',430007),
(4312427,'Mormaço','RS',430031),
(4312443,'Morrinhos do Sul','RS',430008),
(4312450,'Morro Redondo','RS',430009),
(4312476,'Morro Reuter','RS',430002),
(4312500,'Mostardas','RS',430001),
(4312617,'Muitos Capões','RS',430039),
(4312625,'Muliterno','RS',430030),
(4312609,'Muçum','RS',430043),
(4312674,'Nicolau Vergueiro','RS',430025),
(4312708,'Nonoai','RS',430035),
(4312757,'Nova Alvorada','RS',430030),
(4312807,'Nova Araçá','RS',430038),
(4312906,'Nova Bassano','RS',430038),
(4312955,'Nova Boa Vista','RS',430028),
(4313003,'Nova Bréscia','RS',430043),
(4313011,'Nova Candelária','RS',430023),
(4313037,'Nova Esperança do Sul','RS',430014),
(4313060,'Nova Hartz','RS',430002),
(4313102,'Nova Palma','RS',430011),
(4313201,'Nova Petrópolis','RS',430036),
(4313300,'Nova Prata','RS',430038),
(4313086,'Nova Pádua','RS',430036),
(4313334,'Nova Ramada','RS',430018),
(4313359,'Nova Roma do Sul','RS',430036),
(4313375,'Nova Santa Rita','RS',430001),
(4313490,'Novo Barreiro','RS',430034),
(4313391,'Novo Cabrais','RS',430013),
(4313409,'Novo Hamburgo','RS',430002),
(4313425,'Novo Machado','RS',430019),
(4313441,'Novo Tiradentes','RS',430029),
(4313466,'Novo Xingu','RS',430028),
(4312658,'Não-Me-Toque','RS',430028),
(4313508,'Osório','RS',430003),
(4313607,'Paim Filho','RS',430032),
(4313656,'Palmares do Sul','RS',430001),
(4313706,'Palmeira das Missões','RS',430034),
(4313805,'Palmitinho','RS',430029),
(4313904,'Panambi','RS',430018),
(4313953,'Pantano Grande','RS',430040),
(4314001,'Paraí','RS',430038),
(4314027,'Paraíso do Sul','RS',430013),
(4314035,'Pareci Novo','RS',430007),
(4314050,'Parobé','RS',430004),
(4314068,'Passa Sete','RS',430042),
(4314100,'Passo Fundo','RS',430025),
(4314076,'Passo do Sobrado','RS',430040),
(4314134,'Paulo Bento','RS',430026),
(4314159,'Paverama','RS',430041),
(4314175,'Pedras Altas','RS',430010),
(4314209,'Pedro Osório','RS',430009),
(4314308,'Pejuçara','RS',430018),
(4314407,'Pelotas','RS',430009),
(4314423,'Picada Café','RS',430036),
(4314456,'Pinhal','RS',430029),
(4314472,'Pinhal Grande','RS',430011),
(4314464,'Pinhal da Serra','RS',430039),
(4314498,'Pinheirinho do Vale','RS',430029),
(4314506,'Pinheiro Machado','RS',430010),
(4314548,'Pinto Bandeira','RS',430037),
(4314555,'Pirapó','RS',430022),
(4314605,'Piratini','RS',430009),
(4314704,'Planalto','RS',430035),
(4314787,'Ponte Preta','RS',430026),
(4314779,'Pontão','RS',430025),
(4314902,'Porto Alegre','RS',430001),
(4315008,'Porto Lucena','RS',430019),
(4315057,'Porto Mauá','RS',430019),
(4315073,'Porto Vera Cruz','RS',430019),
(4315107,'Porto Xavier','RS',430024),
(4314803,'Portão','RS',430002),
(4315131,'Pouso Novo','RS',430041),
(4314753,'Poço das Antas','RS',430041),
(4315149,'Presidente Lucena','RS',430002),
(4315156,'Progresso','RS',430041),
(4315172,'Protásio Alves','RS',430038),
(4315206,'Putinga','RS',430043),
(4315305,'Quaraí','RS',430016),
(4315313,'Quatro Irmãos','RS',430026),
(4315321,'Quevedos','RS',430011),
(4315354,'Quinze de Novembro','RS',430027),
(4315404,'Redentora','RS',430021),
(4315453,'Relvado','RS',430043),
(4315503,'Restinga Sêca','RS',430011),
(4315602,'Rio Grande','RS',430009),
(4315701,'Rio Pardo','RS',430040),
(4315552,'Rio dos Índios','RS',430035),
(4315750,'Riozinho','RS',430004),
(4315800,'Roca Sales','RS',430043),
(4315909,'Rodeio Bonito','RS',430029),
(4315958,'Rolador','RS',430022),
(4316006,'Rolante','RS',430004),
(4316105,'Ronda Alta','RS',430025),
(4316204,'Rondinha','RS',430028),
(4316303,'Roque Gonzales','RS',430024),
(4316402,'Rosário do Sul','RS',430016),
(4316428,'Sagrada Família','RS',430034),
(4316436,'Saldanha Marinho','RS',430028),
(4316451,'Salto do Jacuí','RS',430027),
(4316477,'Salvador das Missões','RS',430024),
(4316501,'Salvador do Sul','RS',430007),
(4316600,'Sananduva','RS',430032),
(4317103,'Sant''Ana do Livramento','RS',430016),
(4316709,'Santa Bárbara do Sul','RS',430027),
(4316733,'Santa Cecília do Sul','RS',430032),
(4316758,'Santa Clara do Sul','RS',430041),
(4316808,'Santa Cruz do Sul','RS',430040),
(4316972,'Santa Margarida do Sul','RS',430012),
(4316907,'Santa Maria','RS',430011),
(4316956,'Santa Maria do Herval','RS',430002),
(4317202,'Santa Rosa','RS',430019),
(4317251,'Santa Tereza','RS',430037),
(4317301,'Santa Vitória do Palmar','RS',430009),
(4317004,'Santana da Boa Vista','RS',430012),
(4317400,'Santiago','RS',430014),
(4317608,'Santo Antônio da Patrulha','RS',430001),
(4317707,'Santo Antônio das Missões','RS',430022),
(4317558,'Santo Antônio do Palma','RS',430030),
(4317756,'Santo Antônio do Planalto','RS',430028),
(4317806,'Santo Augusto','RS',430018),
(4317905,'Santo Cristo','RS',430019),
(4317954,'Santo Expedito do Sul','RS',430032),
(4317509,'Santo Ângelo','RS',430020),
(4319901,'Sapiranga','RS',430002),
(4320008,'Sapucaia do Sul','RS',430001),
(4320107,'Sarandi','RS',430028),
(4320206,'Seberi','RS',430029),
(4320230,'Sede Nova','RS',430021),
(4320263,'Segredo','RS',430042),
(4320305,'Selbach','RS',430027),
(4320321,'Senador Salgado Filho','RS',430019),
(4320354,'Sentinela do Sul','RS',430005),
(4320404,'Serafina Corrêa','RS',430038),
(4320503,'Sertão','RS',430025),
(4320552,'Sertão Santana','RS',430001),
(4320578,'Sete de Setembro','RS',430020),
(4320602,'Severiano de Almeida','RS',430026),
(4320651,'Silveira Martins','RS',430011),
(4320677,'Sinimbu','RS',430040),
(4320701,'Sobradinho','RS',430042),
(4320800,'Soledade','RS',430031),
(4318002,'São Borja','RS',430017),
(4318051,'São Domingos do Sul','RS',430030),
(4318101,'São Francisco de Assis','RS',430011),
(4318200,'São Francisco de Paula','RS',430036),
(4318309,'São Gabriel','RS',430012),
(4318408,'São Jerônimo','RS',430006),
(4318440,'São Jorge','RS',430038),
(4318457,'São José das Missões','RS',430034),
(4318465,'São José do Herval','RS',430031),
(4318481,'São José do Hortêncio','RS',430002),
(4318499,'São José do Inhacorá','RS',430023),
(4318507,'São José do Norte','RS',430009),
(4318606,'São José do Ouro','RS',430033),
(4318614,'São José do Sul','RS',430007),
(4318622,'São José dos Ausentes','RS',430039),
(4318424,'São João da Urtiga','RS',430032),
(4318432,'São João do Polêsine','RS',430011),
(4318705,'São Leopoldo','RS',430002),
(4318804,'São Lourenço do Sul','RS',430009),
(4318903,'São Luiz Gonzaga','RS',430022),
(4319000,'São Marcos','RS',430036),
(4319109,'São Martinho','RS',430021),
(4319125,'São Martinho da Serra','RS',430011),
(4319158,'São Miguel das Missões','RS',430020),
(4319208,'São Nicolau','RS',430022),
(4319307,'São Paulo das Missões','RS',430024),
(4319356,'São Pedro da Serra','RS',430007),
(4319364,'São Pedro das Missões','RS',430034),
(4319372,'São Pedro do Butiá','RS',430024),
(4319406,'São Pedro do Sul','RS',430011),
(4319505,'São Sebastião do Caí','RS',430002),
(4319604,'São Sepé','RS',430011),
(4319703,'São Valentim','RS',430026),
(4319711,'São Valentim do Sul','RS',430037),
(4319737,'São Valério do Sul','RS',430018),
(4319752,'São Vendelino','RS',430002),
(4319802,'São Vicente do Sul','RS',430011),
(4320453,'Sério','RS',430041),
(4320859,'Tabaí','RS',430041),
(4320909,'Tapejara','RS',430032),
(4321006,'Tapera','RS',430025),
(4321105,'Tapes','RS',430005),
(4321204,'Taquara','RS',430004),
(4321303,'Taquari','RS',430041),
(4321329,'Taquaruçu do Sul','RS',430029),
(4321352,'Tavares','RS',430001),
(4321402,'Tenente Portela','RS',430021),
(4321436,'Terra de Areia','RS',430003),
(4321451,'Teutônia','RS',430041),
(4321469,'Tio Hugo','RS',430025),
(4321477,'Tiradentes do Sul','RS',430021),
(4321493,'Toropi','RS',430011),
(4321501,'Torres','RS',430008),
(4321600,'Tramandaí','RS',430003),
(4321626,'Travesseiro','RS',430041),
(4321956,'Trindade do Sul','RS',430035),
(4322004,'Triunfo','RS',430006),
(4321634,'Três Arroios','RS',430026),
(4321667,'Três Cachoeiras','RS',430008),
(4321709,'Três Coroas','RS',430004),
(4321832,'Três Forquilhas','RS',430008),
(4321857,'Três Palmeiras','RS',430025),
(4321907,'Três Passos','RS',430021),
(4321808,'Três de Maio','RS',430023),
(4322103,'Tucunduva','RS',430019),
(4322152,'Tunas','RS',430042),
(4322186,'Tupanci do Sul','RS',430033),
(4322202,'Tupanciretã','RS',430027),
(4322251,'Tupandi','RS',430002),
(4322301,'Tuparendi','RS',430019),
(4322327,'Turuçu','RS',430009),
(4322343,'Ubiretama','RS',430024),
(4322376,'Unistalda','RS',430014),
(4322350,'União da Serra','RS',430038),
(4322400,'Uruguaiana','RS',430015),
(4322509,'Vacaria','RS',430039),
(4322541,'Vale Real','RS',430036),
(4322525,'Vale Verde','RS',430040),
(4322533,'Vale do Sol','RS',430040),
(4322558,'Vanini','RS',430030),
(4322608,'Venâncio Aires','RS',430040),
(4322707,'Vera Cruz','RS',430040),
(4322806,'Veranópolis','RS',430037),
(4322855,'Vespasiano Corrêa','RS',430043),
(4322905,'Viadutos','RS',430026),
(4323002,'Viamão','RS',430001),
(4323101,'Vicente Dutra','RS',430029),
(4323200,'Victor Graeff','RS',430025),
(4323309,'Vila Flores','RS',430037),
(4323358,'Vila Lângaro','RS',430032),
(4323408,'Vila Maria','RS',430030),
(4323457,'Vila Nova do Sul','RS',430012),
(4323507,'Vista Alegre','RS',430029),
(4323606,'Vista Alegre do Prata','RS',430038),
(4323705,'Vista Gaúcha','RS',430021),
(4323754,'Vitória das Missões','RS',430020),
(4323770,'Westfália','RS',430041),
(4323804,'Xangri-lá','RS',430003),
(4300059,'Água Santa','RS',430032),
(4301552,'Áurea','RS',430026),
(4200051,'Abdon Batista','SC',420008),
(4200101,'Abelardo Luz','SC',420011),
(4200200,'Agrolândia','SC',420022),
(4200309,'Agronômica','SC',420022),
(4200705,'Alfredo Wagner','SC',420001),
(4200754,'Alto Bela Vista','SC',420010),
(4200804,'Anchieta','SC',420009),
(4200903,'Angelina','SC',420001),
(4201000,'Anita Garibaldi','SC',420005),
(4201109,'Anitápolis','SC',420001),
(4201208,'Antônio Carlos','SC',420001),
(4201257,'Apiúna','SC',420019),
(4201273,'Arabutã','SC',420010),
(4201307,'Araquari','SC',420016),
(4201406,'Araranguá','SC',420004),
(4201505,'Armazém','SC',420003),
(4201604,'Arroio Trinta','SC',420015),
(4201653,'Arvoredo','SC',420007),
(4201703,'Ascurra','SC',420019),
(4201802,'Atalanta','SC',420022),
(4201901,'Aurora','SC',420022),
(4201950,'Balneário Arroio do Silva','SC',420004),
(4202057,'Balneário Barra do Sul','SC',420016),
(4202008,'Balneário Camboriú','SC',420020),
(4202073,'Balneário Gaivota','SC',420004),
(4212809,'Balneário Piçarras','SC',420020),
(4220000,'Balneário Rincão','SC',420002),
(4202081,'Bandeirante','SC',420009),
(4202099,'Barra Bonita','SC',420009),
(4202107,'Barra Velha','SC',420020),
(4202131,'Bela Vista do Toldo','SC',420017),
(4202156,'Belmonte','SC',420009),
(4202206,'Benedito Novo','SC',420019),
(4202305,'Biguaçu','SC',420001),
(4202404,'Blumenau','SC',420019),
(4202438,'Bocaina do Sul','SC',420005),
(4202503,'Bom Jardim da Serra','SC',420005),
(4202537,'Bom Jesus','SC',420011),
(4202578,'Bom Jesus do Oeste','SC',420012),
(4202602,'Bom Retiro','SC',420005),
(4202453,'Bombinhas','SC',420020),
(4202701,'Botuverá','SC',420021),
(4202800,'Braço do Norte','SC',420003),
(4202859,'Braço do Trombudo','SC',420022),
(4202875,'Brunópolis','SC',420006),
(4202909,'Brusque','SC',420021),
(4203105,'Caibi','SC',420007),
(4203154,'Calmon','SC',420014),
(4203204,'Camboriú','SC',420020),
(4203303,'Campo Alegre','SC',420018),
(4203402,'Campo Belo do Sul','SC',420005),
(4203501,'Campo Erê','SC',420013),
(4203600,'Campos Novos','SC',420008),
(4203709,'Canelinha','SC',420021),
(4203808,'Canoinhas','SC',420017),
(4203907,'Capinzal','SC',420008),
(4203956,'Capivari de Baixo','SC',420003),
(4203253,'Capão Alto','SC',420005),
(4204004,'Catanduvas','SC',420008),
(4204103,'Caxambu do Sul','SC',420007),
(4203006,'Caçador','SC',420014),
(4204152,'Celso Ramos','SC',420008),
(4204178,'Cerro Negro','SC',420005),
(4204194,'Chapadão do Lageado','SC',420024),
(4204202,'Chapecó','SC',420007),
(4204251,'Cocal do Sul','SC',420002),
(4204301,'Concórdia','SC',420010),
(4204350,'Cordilheira Alta','SC',420007),
(4204400,'Coronel Freitas','SC',420007),
(4204459,'Coronel Martins','SC',420011),
(4204558,'Correia Pinto','SC',420005),
(4204509,'Corupá','SC',420016),
(4204608,'Criciúma','SC',420002),
(4204707,'Cunha Porã','SC',420012),
(4204756,'Cunhataí','SC',420007),
(4204806,'Curitibanos','SC',420006),
(4204905,'Descanso','SC',420009),
(4205001,'Dionísio Cerqueira','SC',420009),
(4205100,'Dona Emma','SC',420023),
(4205159,'Doutor Pedrinho','SC',420019),
(4205175,'Entre Rios','SC',420011),
(4205191,'Ermo','SC',420004),
(4205209,'Erval Velho','SC',420008),
(4205308,'Faxinal dos Guedes','SC',420011),
(4205357,'Flor do Sertão','SC',420009),
(4205407,'Florianópolis','SC',420001),
(4205431,'Formosa do Sul','SC',420007),
(4205456,'Forquilhinha','SC',420002),
(4205506,'Fraiburgo','SC',420015),
(4205555,'Frei Rogério','SC',420006),
(4205605,'Galvão','SC',420013),
(4205704,'Garopaba','SC',420001),
(4205803,'Garuva','SC',420016),
(4205902,'Gaspar','SC',420019),
(4206009,'Governador Celso Ramos','SC',420001),
(4206207,'Gravatal','SC',420003),
(4206108,'Grão-Pará','SC',420003),
(4206306,'Guabiruba','SC',420021),
(4206405,'Guaraciaba','SC',420009),
(4206504,'Guaramirim','SC',420016),
(4206603,'Guarujá do Sul','SC',420009),
(4206652,'Guatambú','SC',420007),
(4206702,'Herval d''Oeste','SC',420008),
(4206751,'Ibiam','SC',420015),
(4206801,'Ibicaré','SC',420008),
(4206900,'Ibirama','SC',420023),
(4207106,'Ilhota','SC',420019),
(4207205,'Imaruí','SC',420003),
(4207304,'Imbituba','SC',420001),
(4207403,'Imbuia','SC',420024),
(4207502,'Indaial','SC',420019),
(4207577,'Iomerê','SC',420015),
(4207601,'Ipira','SC',420010),
(4207650,'Iporã do Oeste','SC',420009),
(4207684,'Ipuaçu','SC',420011),
(4207700,'Ipumirim','SC',420010),
(4207759,'Iraceminha','SC',420012),
(4207809,'Irani','SC',420010),
(4207858,'Irati','SC',420007),
(4207908,'Irineópolis','SC',420017),
(4208104,'Itaiópolis','SC',420017),
(4208203,'Itajaí','SC',420020),
(4208302,'Itapema','SC',420020),
(4208401,'Itapiranga','SC',420009),
(4208450,'Itapoá','SC',420016),
(4208500,'Ituporanga','SC',420024),
(4208005,'Itá','SC',420010),
(4207007,'Içara','SC',420002),
(4208609,'Jaborá','SC',420008),
(4208708,'Jacinto Machado','SC',420004),
(4208807,'Jaguaruna','SC',420003),
(4208906,'Jaraguá do Sul','SC',420016),
(4208955,'Jardinópolis','SC',420007),
(4209003,'Joaçaba','SC',420008),
(4209102,'Joinville','SC',420016),
(4209151,'José Boiteux','SC',420023),
(4209177,'Jupiá','SC',420013),
(4209201,'Lacerdópolis','SC',420008),
(4209300,'Lages','SC',420005),
(4209409,'Laguna','SC',420003),
(4209458,'Lajeado Grande','SC',420007),
(4209508,'Laurentino','SC',420022),
(4209607,'Lauro Müller','SC',420002),
(4209706,'Lebon Régis','SC',420014),
(4209805,'Leoberto Leal','SC',420024),
(4209854,'Lindóia do Sul','SC',420010),
(4209904,'Lontras','SC',420022),
(4210001,'Luiz Alves','SC',420020),
(4210035,'Luzerna','SC',420008),
(4210050,'Macieira','SC',420014),
(4210100,'Mafra','SC',420017),
(4210209,'Major Gercino','SC',420021),
(4210308,'Major Vieira','SC',420017),
(4210407,'Maracajá','SC',420004),
(4210506,'Maravilha','SC',420012),
(4210555,'Marema','SC',420007),
(4210605,'Massaranduba','SC',420016),
(4210704,'Matos Costa','SC',420014),
(4210803,'Meleiro','SC',420004),
(4210852,'Mirim Doce','SC',420022),
(4210902,'Modelo','SC',420007),
(4211009,'Mondaí','SC',420007),
(4211058,'Monte Carlo','SC',420015),
(4211108,'Monte Castelo','SC',420017),
(4211256,'Morro Grande','SC',420002),
(4211207,'Morro da Fumaça','SC',420002),
(4211306,'Navegantes','SC',420020),
(4211405,'Nova Erechim','SC',420007),
(4211454,'Nova Itaberaba','SC',420007),
(4211504,'Nova Trento','SC',420021),
(4211603,'Nova Veneza','SC',420002),
(4211652,'Novo Horizonte','SC',420013),
(4211702,'Orleans','SC',420002),
(4211751,'Otacílio Costa','SC',420005),
(4211801,'Ouro','SC',420008),
(4211850,'Ouro Verde','SC',420011),
(4211876,'Paial','SC',420007),
(4211892,'Painel','SC',420005),
(4211900,'Palhoça','SC',420001),
(4212007,'Palma Sola','SC',420009),
(4212056,'Palmeira','SC',420005),
(4212106,'Palmitos','SC',420007),
(4212205,'Papanduva','SC',420017),
(4212239,'Paraíso','SC',420009),
(4212254,'Passo de Torres','SC',420004),
(4212270,'Passos Maia','SC',420011),
(4212304,'Paulo Lopes','SC',420001),
(4212403,'Pedras Grandes','SC',420003),
(4212502,'Penha','SC',420020),
(4212601,'Peritiba','SC',420010),
(4212650,'Pescaria Brava','SC',420003),
(4212700,'Petrolândia','SC',420024),
(4212908,'Pinhalzinho','SC',420007),
(4213005,'Pinheiro Preto','SC',420015),
(4213104,'Piratuba','SC',420010),
(4213153,'Planalto Alegre','SC',420007),
(4213203,'Pomerode','SC',420019),
(4213302,'Ponte Alta','SC',420005),
(4213351,'Ponte Alta do Norte','SC',420006),
(4213401,'Ponte Serrada','SC',420011),
(4213500,'Porto Belo','SC',420020),
(4213609,'Porto União','SC',420017),
(4213708,'Pouso Redondo','SC',420022),
(4213807,'Praia Grande','SC',420004),
(4213906,'Presidente Castello Branco','SC',420010),
(4214003,'Presidente Getúlio','SC',420023),
(4214102,'Presidente Nereu','SC',420022),
(4214151,'Princesa','SC',420009),
(4214201,'Quilombo','SC',420007),
(4214300,'Rancho Queimado','SC',420001),
(4214904,'Rio Fortuna','SC',420003),
(4215000,'Rio Negrinho','SC',420018),
(4215059,'Rio Rufino','SC',420005),
(4214409,'Rio das Antas','SC',420015),
(4214508,'Rio do Campo','SC',420022),
(4214607,'Rio do Oeste','SC',420022),
(4214805,'Rio do Sul','SC',420022),
(4214706,'Rio dos Cedros','SC',420019),
(4215075,'Riqueza','SC',420007),
(4215109,'Rodeio','SC',420019),
(4215208,'Romelândia','SC',420009),
(4215307,'Salete','SC',420022),
(4215356,'Saltinho','SC',420012),
(4215406,'Salto Veloso','SC',420015),
(4215455,'Sangão','SC',420003),
(4215505,'Santa Cecília','SC',420006),
(4215554,'Santa Helena','SC',420009),
(4215604,'Santa Rosa de Lima','SC',420003),
(4215653,'Santa Rosa do Sul','SC',420004),
(4215679,'Santa Terezinha','SC',420022),
(4215687,'Santa Terezinha do Progresso','SC',420012),
(4215695,'Santiago do Sul','SC',420007),
(4215703,'Santo Amaro da Imperatriz','SC',420001),
(4217303,'Saudades','SC',420007),
(4217402,'Schroeder','SC',420016),
(4217501,'Seara','SC',420010),
(4217550,'Serra Alta','SC',420007),
(4217600,'Siderópolis','SC',420002),
(4217709,'Sombrio','SC',420004),
(4217758,'Sul Brasil','SC',420007),
(4215802,'São Bento do Sul','SC',420018),
(4215752,'São Bernardino','SC',420013),
(4215901,'São Bonifácio','SC',420001),
(4216008,'São Carlos','SC',420007),
(4216057,'São Cristóvão do Sul','SC',420006),
(4216107,'São Domingos','SC',420011),
(4216206,'São Francisco do Sul','SC',420016),
(4216503,'São Joaquim','SC',420005),
(4216602,'São José','SC',420001),
(4216701,'São José do Cedro','SC',420009),
(4216800,'São José do Cerrito','SC',420005),
(4216305,'São João Batista','SC',420021),
(4216354,'São João do Itaperiú','SC',420016),
(4216255,'São João do Oeste','SC',420009),
(4216404,'São João do Sul','SC',420004),
(4216909,'São Lourenço do Oeste','SC',420013),
(4217006,'São Ludgero','SC',420003),
(4217105,'São Martinho','SC',420003),
(4217154,'São Miguel da Boa Vista','SC',420012),
(4217204,'São Miguel do Oeste','SC',420009),
(4217253,'São Pedro de Alcântara','SC',420001),
(4217808,'Taió','SC',420022),
(4217907,'Tangará','SC',420015),
(4217956,'Tigrinhos','SC',420012),
(4218004,'Tijucas','SC',420020),
(4218103,'Timbé do Sul','SC',420004),
(4218202,'Timbó','SC',420019),
(4218251,'Timbó Grande','SC',420014),
(4218350,'Treviso','SC',420002),
(4218509,'Treze Tílias','SC',420008),
(4218400,'Treze de Maio','SC',420003),
(4218608,'Trombudo Central','SC',420022),
(4218301,'Três Barras','SC',420017),
(4218707,'Tubarão','SC',420003),
(4218756,'Tunápolis','SC',420009),
(4218806,'Turvo','SC',420004),
(4218855,'União do Oeste','SC',420007),
(4218905,'Urubici','SC',420005),
(4218954,'Urupema','SC',420005),
(4219002,'Urussanga','SC',420002),
(4219150,'Vargem','SC',420008),
(4219176,'Vargem Bonita','SC',420008),
(4219101,'Vargeão','SC',420011),
(4219200,'Vidal Ramos','SC',420024),
(4219309,'Videira','SC',420015),
(4219358,'Vitor Meireles','SC',420023),
(4219408,'Witmarsum','SC',420023),
(4219507,'Xanxerê','SC',420011),
(4219606,'Xavantina','SC',420011),
(4219705,'Xaxim','SC',420007),
(4219853,'Zortéa','SC',420008),
(4200408,'Água Doce','SC',420008),
(4200556,'Águas Frias','SC',420007),
(4200606,'Águas Mornas','SC',420001),
(4200507,'Águas de Chapecó','SC',420007),
(2800100,'Amparo do São Francisco','SE',280003),
(2800209,'Aquidabã','SE',280003),
(2800308,'Aracaju','SE',280001),
(2800407,'Arauá','SE',280002),
(2800506,'Areia Branca','SE',280004),
(2800605,'Barra dos Coqueiros','SE',280001),
(2800670,'Boquim','SE',280002),
(2800704,'Brejo Grande','SE',280003),
(2801009,'Campo do Brito','SE',280004),
(2801108,'Canhoba','SE',280003),
(2801207,'Canindé de São Francisco','SE',280006),
(2801306,'Capela','SE',280001),
(2801405,'Carira','SE',280004),
(2801504,'Carmópolis','SE',280001),
(2801603,'Cedro de São João','SE',280003),
(2801702,'Cristinápolis','SE',280002),
(2801900,'Cumbe','SE',280001),
(2802007,'Divina Pastora','SE',280001),
(2802106,'Estância','SE',280002),
(2802205,'Feira Nova','SE',280006),
(2802304,'Frei Paulo','SE',280004),
(2802403,'Gararu','SE',280006),
(2802502,'General Maynard','SE',280001),
(2802601,'Graccho Cardoso','SE',280006),
(2802700,'Ilha das Flores','SE',280003),
(2802809,'Indiaroba','SE',280002),
(2802908,'Itabaiana','SE',280004),
(2803005,'Itabaianinha','SE',280002),
(2803104,'Itabi','SE',280006),
(2803203,'Itaporanga d''Ajuda','SE',280001),
(2803302,'Japaratuba','SE',280001),
(2803401,'Japoatã','SE',280003),
(2803500,'Lagarto','SE',280005),
(2803609,'Laranjeiras','SE',280001),
(2803708,'Macambira','SE',280004),
(2803807,'Malhada dos Bois','SE',280003),
(2803906,'Malhador','SE',280004),
(2804003,'Maruim','SE',280001),
(2804102,'Moita Bonita','SE',280004),
(2804201,'Monte Alegre de Sergipe','SE',280006),
(2804300,'Muribeca','SE',280003),
(2804409,'Neópolis','SE',280003),
(2804458,'Nossa Senhora Aparecida','SE',280004),
(2804508,'Nossa Senhora da Glória','SE',280006),
(2804607,'Nossa Senhora das Dores','SE',280001),
(2804706,'Nossa Senhora de Lourdes','SE',280003),
(2804805,'Nossa Senhora do Socorro','SE',280001),
(2804904,'Pacatuba','SE',280003),
(2805000,'Pedra Mole','SE',280004),
(2805109,'Pedrinhas','SE',280002),
(2805208,'Pinhão','SE',280004),
(2805307,'Pirambu','SE',280001),
(2805604,'Porto da Folha','SE',280006),
(2805406,'Poço Redondo','SE',280006),
(2805505,'Poço Verde','SE',280005),
(2805703,'Propriá','SE',280003),
(2805901,'Riachuelo','SE',280001),
(2805802,'Riachão do Dantas','SE',280005),
(2806008,'Ribeirópolis','SE',280004),
(2806107,'Rosário do Catete','SE',280001),
(2806206,'Salgado','SE',280005),
(2806305,'Santa Luzia do Itanhy','SE',280002),
(2806503,'Santa Rosa de Lima','SE',280001),
(2806404,'Santana do São Francisco','SE',280003),
(2806602,'Santo Amaro das Brotas','SE',280001),
(2807105,'Simão Dias','SE',280005),
(2807204,'Siriri','SE',280001),
(2806701,'São Cristóvão','SE',280001),
(2806800,'São Domingos','SE',280004),
(2806909,'São Francisco','SE',280003),
(2807006,'São Miguel do Aleixo','SE',280004),
(2807303,'Telha','SE',280003),
(2807402,'Tobias Barreto','SE',280005),
(2807501,'Tomar do Geru','SE',280002),
(2807600,'Umbaúba','SE',280002),
(3500105,'Adamantina','SP',350019),
(3500204,'Adolfo','SP',350025),
(3500303,'Aguaí','SP',350044),
(3500709,'Agudos','SP',350009),
(3500758,'Alambari','SP',350006),
(3500808,'Alfredo Marcondes','SP',350018),
(3500907,'Altair','SP',350025),
(3501004,'Altinópolis','SP',350031),
(3501103,'Alto Alegre','SP',350023),
(3501152,'Alumínio','SP',350003),
(3501509,'Alvinlândia','SP',350013),
(3501608,'Americana','SP',350038),
(3501905,'Amparo','SP',350048),
(3501707,'Américo Brasiliense','SP',350036),
(3501806,'Américo de Campos','SP',350027),
(3502002,'Analândia','SP',350046),
(3502101,'Andradina','SP',350024),
(3502200,'Angatuba','SP',350006),
(3502309,'Anhembi','SP',350011),
(3502408,'Anhumas','SP',350018),
(3502507,'Aparecida','SP',350052),
(3502606,'Aparecida d''Oeste','SP',350028),
(3502705,'Apiaí','SP',350004),
(3503000,'Aramina','SP',350035),
(3503109,'Arandu','SP',350007),
(3503158,'Arapeí','SP',350053),
(3503208,'Araraquara','SP',350036),
(3503307,'Araras','SP',350045),
(3502754,'Araçariguama','SP',350003),
(3502804,'Araçatuba','SP',350022),
(3502903,'Araçoiaba da Serra','SP',350003),
(3503356,'Arco-Íris','SP',350016),
(3503406,'Arealva','SP',350009),
(3503505,'Areias','SP',350053),
(3503604,'Areiópolis','SP',350011),
(3503703,'Ariranha','SP',350026),
(3503802,'Artur Nogueira','SP',350038),
(3503901,'Arujá','SP',350001),
(3503950,'Aspásia','SP',350028),
(3504008,'Assis','SP',350014),
(3504107,'Atibaia','SP',350041),
(3504206,'Auriflama','SP',350022),
(3504404,'Avanhandava','SP',350023),
(3504503,'Avaré','SP',350007),
(3504305,'Avaí','SP',350009),
(3504602,'Bady Bassitt','SP',350025),
(3504701,'Balbinos','SP',350009),
(3504909,'Bananal','SP',350053),
(3505104,'Barbosa','SP',350023),
(3505203,'Bariri','SP',350010),
(3505302,'Barra Bonita','SP',350010),
(3505351,'Barra do Chapéu','SP',350004),
(3505401,'Barra do Turvo','SP',350005),
(3505500,'Barretos','SP',350032),
(3505609,'Barrinha','SP',350031),
(3505708,'Barueri','SP',350001),
(3505005,'Barão de Antonina','SP',350004),
(3505807,'Bastos','SP',350016),
(3505906,'Batatais','SP',350031),
(3506003,'Bauru','SP',350009),
(3506102,'Bebedouro','SP',350032),
(3506201,'Bento de Abreu','SP',350022),
(3506300,'Bernardino de Campos','SP',350015),
(3506359,'Bertioga','SP',350002),
(3506409,'Bilac','SP',350023),
(3506508,'Birigui','SP',350023),
(3506607,'Biritiba Mirim','SP',350001),
(3506706,'Boa Esperança do Sul','SP',350036),
(3506805,'Bocaina','SP',350010),
(3506904,'Bofete','SP',350011),
(3507001,'Boituva','SP',350003),
(3507100,'Bom Jesus dos Perdões','SP',350041),
(3507159,'Bom Sucesso de Itararé','SP',350004),
(3507308,'Boracéia','SP',350010),
(3507407,'Borborema','SP',350036),
(3507456,'Borebi','SP',350009),
(3507209,'Borá','SP',350014),
(3507506,'Botucatu','SP',350011),
(3507605,'Bragança Paulista','SP',350041),
(3507704,'Braúna','SP',350023),
(3507753,'Brejo Alegre','SP',350023),
(3507803,'Brodowski','SP',350031),
(3507902,'Brotas','SP',350010),
(3508009,'Buri','SP',350004),
(3508108,'Buritama','SP',350023),
(3508207,'Buritizal','SP',350035),
(3504800,'Bálsamo','SP',350025),
(3508405,'Cabreúva','SP',350039),
(3508306,'Cabrália Paulista','SP',350009),
(3508603,'Cachoeira Paulista','SP',350053),
(3508702,'Caconde','SP',350047),
(3508801,'Cafelândia','SP',350012),
(3508900,'Caiabu','SP',350018),
(3509007,'Caieiras','SP',350001),
(3509106,'Caiuá','SP',350021),
(3509205,'Cajamar','SP',350001),
(3509254,'Cajati','SP',350005),
(3509304,'Cajobi','SP',350032),
(3509403,'Cajuru','SP',350031),
(3509452,'Campina do Monte Alegre','SP',350006),
(3509502,'Campinas','SP',350038),
(3509601,'Campo Limpo Paulista','SP',350039),
(3509809,'Campos Novos Paulista','SP',350013),
(3509700,'Campos do Jordão','SP',350050),
(3509908,'Cananéia','SP',350005),
(3509957,'Canas','SP',350052),
(3510153,'Canitar','SP',350015),
(3510302,'Capela do Alto','SP',350003),
(3510401,'Capivari','SP',350040),
(3510203,'Capão Bonito','SP',350004),
(3510500,'Caraguatatuba','SP',350051),
(3510609,'Carapicuíba','SP',350001),
(3510708,'Cardoso','SP',350027),
(3510807,'Casa Branca','SP',350044),
(3511003,'Castilho','SP',350024),
(3511102,'Catanduva','SP',350026),
(3511201,'Catiguá','SP',350026),
(3508504,'Caçapava','SP',350049),
(3511300,'Cedral','SP',350025),
(3511409,'Cerqueira César','SP',350007),
(3511508,'Cerquilho','SP',350003),
(3511607,'Cesário Lange','SP',350008),
(3511706,'Charqueada','SP',350040),
(3557204,'Chavantes','SP',350015),
(3511904,'Clementina','SP',350023),
(3512001,'Colina','SP',350032),
(3512100,'Colômbia','SP',350032),
(3512209,'Conchal','SP',350045),
(3512308,'Conchas','SP',350011),
(3512407,'Cordeirópolis','SP',350042),
(3512506,'Coroados','SP',350023),
(3512605,'Coronel Macedo','SP',350007),
(3512704,'Corumbataí','SP',350046),
(3512902,'Cosmorama','SP',350027),
(3512803,'Cosmópolis','SP',350038),
(3513009,'Cotia','SP',350001),
(3513108,'Cravinhos','SP',350031),
(3513207,'Cristais Paulista','SP',350033),
(3513405,'Cruzeiro','SP',350053),
(3513306,'Cruzália','SP',350014),
(3513504,'Cubatão','SP',350002),
(3513603,'Cunha','SP',350052),
(3510906,'Cássia dos Coqueiros','SP',350031),
(3510005,'Cândido Mota','SP',350014),
(3510104,'Cândido Rodrigues','SP',350036),
(3513702,'Descalvado','SP',350037),
(3513801,'Diadema','SP',350001),
(3513850,'Dirce Reis','SP',350028),
(3513900,'Divinolândia','SP',350047),
(3514007,'Dobrada','SP',350036),
(3514106,'Dois Córregos','SP',350010),
(3514205,'Dolcinópolis','SP',350028),
(3514304,'Dourado','SP',350037),
(3514403,'Dracena','SP',350020),
(3514502,'Duartina','SP',350009),
(3514601,'Dumont','SP',350031),
(3514700,'Echaporã','SP',350013),
(3514809,'Eldorado','SP',350005),
(3514908,'Elias Fausto','SP',350038),
(3514924,'Elisiário','SP',350026),
(3514957,'Embaúba','SP',350026),
(3515004,'Embu das Artes','SP',350001),
(3515103,'Embu-Guaçu','SP',350001),
(3515129,'Emilianópolis','SP',350018),
(3515152,'Engenheiro Coelho','SP',350042),
(3515186,'Espírito Santo do Pinhal','SP',350044),
(3515194,'Espírito Santo do Turvo','SP',350015),
(3557303,'Estiva Gerbi','SP',350043),
(3515202,'Estrela d''Oeste','SP',350029),
(3515301,'Estrela do Norte','SP',350018),
(3515350,'Euclides da Cunha Paulista','SP',350018),
(3515400,'Fartura','SP',350017),
(3515608,'Fernando Prestes','SP',350026),
(3515509,'Fernandópolis','SP',350029),
(3515657,'Fernão','SP',350013),
(3515707,'Ferraz de Vasconcelos','SP',350001),
(3515806,'Flora Rica','SP',350020),
(3515905,'Floreal','SP',350027),
(3516101,'Florínea','SP',350014),
(3516002,'Flórida Paulista','SP',350019),
(3516200,'Franca','SP',350033),
(3516309,'Francisco Morato','SP',350001),
(3516408,'Franco da Rocha','SP',350001),
(3516507,'Gabriel Monteiro','SP',350023),
(3516705,'Garça','SP',350013),
(3516804,'Gastão Vidigal','SP',350022),
(3516853,'Gavião Peixoto','SP',350036),
(3516903,'General Salgado','SP',350022),
(3517000,'Getulina','SP',350013),
(3517109,'Glicério','SP',350023),
(3517307,'Guaimbê','SP',350013),
(3517208,'Guaiçara','SP',350012),
(3517604,'Guapiara','SP',350004),
(3517505,'Guapiaçu','SP',350025),
(3517901,'Guaraci','SP',350032),
(3518008,'Guarani d''Oeste','SP',350029),
(3518107,'Guarantã','SP',350012),
(3518206,'Guararapes','SP',350022),
(3518305,'Guararema','SP',350001),
(3518404,'Guaratinguetá','SP',350052),
(3517802,'Guaraçaí','SP',350024),
(3518503,'Guareí','SP',350006),
(3518602,'Guariba','SP',350031),
(3518701,'Guarujá','SP',350002),
(3518800,'Guarulhos','SP',350001),
(3517703,'Guará','SP',350035),
(3518859,'Guatapará','SP',350031),
(3517406,'Guaíra','SP',350032),
(3518909,'Guzolândia','SP',350022),
(3516606,'Gália','SP',350013),
(3519006,'Herculândia','SP',350016),
(3519055,'Holambra','SP',350038),
(3519071,'Hortolândia','SP',350038),
(3519105,'Iacanga','SP',350009),
(3519204,'Iacri','SP',350016),
(3519253,'Iaras','SP',350007),
(3519303,'Ibaté','SP',350037),
(3519501,'Ibirarema','SP',350015),
(3519402,'Ibirá','SP',350025),
(3519600,'Ibitinga','SP',350036),
(3519709,'Ibiúna','SP',350003),
(3519808,'Icém','SP',350025),
(3519907,'Iepê','SP',350018),
(3520103,'Igarapava','SP',350035),
(3520202,'Igaratá','SP',350049),
(3520004,'Igaraçu do Tietê','SP',350010),
(3520301,'Iguape','SP',350005),
(3520426,'Ilha Comprida','SP',350005),
(3520442,'Ilha Solteira','SP',350024),
(3520400,'Ilhabela','SP',350051),
(3520509,'Indaiatuba','SP',350038),
(3520608,'Indiana','SP',350018),
(3520707,'Indiaporã','SP',350029),
(3520806,'Inúbia Paulista','SP',350019),
(3520905,'Ipaussu','SP',350015),
(3521002,'Iperó','SP',350003),
(3521101,'Ipeúna','SP',350046),
(3521150,'Ipiguá','SP',350025),
(3521200,'Iporanga','SP',350005),
(3521309,'Ipuã','SP',350034),
(3521408,'Iracemápolis','SP',350042),
(3521606,'Irapuru','SP',350020),
(3521507,'Irapuã','SP',350025),
(3521705,'Itaberá','SP',350004),
(3521903,'Itajobi','SP',350026),
(3522000,'Itaju','SP',350010),
(3522109,'Itanhaém','SP',350002),
(3522158,'Itaoca','SP',350004),
(3522208,'Itapecerica da Serra','SP',350001),
(3522307,'Itapetininga','SP',350006),
(3522406,'Itapeva','SP',350004),
(3522505,'Itapevi','SP',350001),
(3522604,'Itapira','SP',350043),
(3522653,'Itapirapuã Paulista','SP',350004),
(3522802,'Itaporanga','SP',350004),
(3523008,'Itapura','SP',350024),
(3522901,'Itapuí','SP',350010),
(3523107,'Itaquaquecetuba','SP',350001),
(3523206,'Itararé','SP',350004),
(3523305,'Itariri','SP',350002),
(3523404,'Itatiba','SP',350039),
(3523503,'Itatinga','SP',350011),
(3521804,'Itaí','SP',350007),
(3523602,'Itirapina','SP',350037),
(3523701,'Itirapuã','SP',350033),
(3523800,'Itobi','SP',350047),
(3523909,'Itu','SP',350003),
(3524006,'Itupeva','SP',350039),
(3524105,'Ituverava','SP',350035),
(3522703,'Itápolis','SP',350036),
(3524204,'Jaborandi','SP',350032),
(3524303,'Jaboticabal','SP',350031),
(3524402,'Jacareí','SP',350049),
(3524501,'Jaci','SP',350025),
(3524600,'Jacupiranga','SP',350005),
(3524709,'Jaguariúna','SP',350038),
(3524808,'Jales','SP',350028),
(3524907,'Jambeiro','SP',350049),
(3525003,'Jandira','SP',350001),
(3525102,'Jardinópolis','SP',350031),
(3525201,'Jarinu','SP',350039),
(3525300,'Jaú','SP',350010),
(3525409,'Jeriquara','SP',350033),
(3525508,'Joanópolis','SP',350041),
(3525706,'José Bonifácio','SP',350025),
(3525607,'João Ramalho','SP',350018),
(3525854,'Jumirim','SP',350003),
(3525904,'Jundiaí','SP',350039),
(3526001,'Junqueirópolis','SP',350020),
(3526209,'Juquitiba','SP',350001),
(3526100,'Juquiá','SP',350005),
(3525805,'Júlio Mesquita','SP',350013),
(3526308,'Lagoinha','SP',350050),
(3526407,'Laranjal Paulista','SP',350040),
(3526605,'Lavrinhas','SP',350053),
(3526506,'Lavínia','SP',350024),
(3526704,'Leme','SP',350045),
(3526803,'Lençóis Paulista','SP',350009),
(3526902,'Limeira','SP',350042),
(3527009,'Lindóia','SP',350048),
(3527108,'Lins','SP',350012),
(3527207,'Lorena','SP',350052),
(3527256,'Lourdes','SP',350023),
(3527306,'Louveira','SP',350039),
(3527504,'Lucianópolis','SP',350009),
(3527405,'Lucélia','SP',350019),
(3527702,'Luiziânia','SP',350023),
(3527801,'Lupércio','SP',350013),
(3527900,'Lutécia','SP',350014),
(3527603,'Luís Antônio','SP',350031),
(3528007,'Macatuba','SP',350009),
(3528106,'Macaubal','SP',350025),
(3528205,'Macedônia','SP',350029),
(3528304,'Magda','SP',350022),
(3528403,'Mairinque','SP',350003),
(3528502,'Mairiporã','SP',350001),
(3528601,'Manduri','SP',350007),
(3528700,'Marabá Paulista','SP',350021),
(3528809,'Maracaí','SP',350014),
(3528858,'Marapoama','SP',350026),
(3529104,'Marinópolis','SP',350028),
(3528908,'Mariápolis','SP',350019),
(3529203,'Martinópolis','SP',350018),
(3529005,'Marília','SP',350013),
(3529302,'Matão','SP',350036),
(3529401,'Mauá','SP',350001),
(3529500,'Mendonça','SP',350025),
(3529609,'Meridiano','SP',350029),
(3529658,'Mesópolis','SP',350028),
(3529708,'Miguelópolis','SP',350035),
(3529807,'Mineiros do Tietê','SP',350010),
(3530003,'Mira Estrela','SP',350029),
(3529906,'Miracatu','SP',350005),
(3530102,'Mirandópolis','SP',350024),
(3530201,'Mirante do Paranapanema','SP',350018),
(3530300,'Mirassol','SP',350025),
(3530409,'Mirassolândia','SP',350025),
(3530508,'Mococa','SP',350047),
(3530706,'Mogi Guaçu','SP',350043),
(3530805,'Mogi Mirim','SP',350043),
(3530607,'Mogi das Cruzes','SP',350001),
(3530904,'Mombuca','SP',350040),
(3531100,'Mongaguá','SP',350002),
(3531209,'Monte Alegre do Sul','SP',350048),
(3531308,'Monte Alto','SP',350031),
(3531407,'Monte Aprazível','SP',350025),
(3531506,'Monte Azul Paulista','SP',350032),
(3531605,'Monte Castelo','SP',350020),
(3531803,'Monte Mor','SP',350038),
(3531704,'Monteiro Lobato','SP',350049),
(3531001,'Monções','SP',350022),
(3531902,'Morro Agudo','SP',350034),
(3532009,'Morungaba','SP',350039),
(3532058,'Motuca','SP',350036),
(3532108,'Murutinga do Sul','SP',350024),
(3532157,'Nantes','SP',350018),
(3532207,'Narandiba','SP',350018),
(3532306,'Natividade da Serra','SP',350050),
(3532405,'Nazaré Paulista','SP',350041),
(3532504,'Neves Paulista','SP',350025),
(3532603,'Nhandeara','SP',350027),
(3532702,'Nipoã','SP',350025),
(3532801,'Nova Aliança','SP',350025),
(3532827,'Nova Campina','SP',350004),
(3532843,'Nova Canaã Paulista','SP',350030),
(3532868,'Nova Castilho','SP',350022),
(3532900,'Nova Europa','SP',350036),
(3533007,'Nova Granada','SP',350025),
(3533106,'Nova Guataporanga','SP',350020),
(3533205,'Nova Independência','SP',350024),
(3533304,'Nova Luzitânia','SP',350022),
(3533403,'Nova Odessa','SP',350038),
(3533254,'Novais','SP',350026),
(3533502,'Novo Horizonte','SP',350025),
(3533601,'Nuporanga','SP',350034),
(3533700,'Ocauçu','SP',350013),
(3533908,'Olímpia','SP',350032),
(3534005,'Onda Verde','SP',350025),
(3534104,'Oriente','SP',350013),
(3534203,'Orindiúva','SP',350025),
(3534302,'Orlândia','SP',350034),
(3534401,'Osasco','SP',350001),
(3534500,'Oscar Bressane','SP',350013),
(3534609,'Osvaldo Cruz','SP',350019),
(3534708,'Ourinhos','SP',350015),
(3534807,'Ouro Verde','SP',350020),
(3534757,'Ouroeste','SP',350029),
(3534906,'Pacaembu','SP',350019),
(3535002,'Palestina','SP',350025),
(3535101,'Palmares Paulista','SP',350026),
(3535200,'Palmeira d''Oeste','SP',350028),
(3535309,'Palmital','SP',350014),
(3535408,'Panorama','SP',350020),
(3535507,'Paraguaçu Paulista','SP',350014),
(3535606,'Paraibuna','SP',350049),
(3535804,'Paranapanema','SP',350007),
(3535903,'Paranapuã','SP',350028),
(3536000,'Parapuã','SP',350016),
(3535705,'Paraíso','SP',350026),
(3536109,'Pardinho','SP',350011),
(3536208,'Pariquera-Açu','SP',350005),
(3536257,'Parisi','SP',350027),
(3536307,'Patrocínio Paulista','SP',350033),
(3536406,'Paulicéia','SP',350020),
(3536570,'Paulistânia','SP',350009),
(3536604,'Paulo de Faria','SP',350025),
(3536505,'Paulínia','SP',350038),
(3536703,'Pederneiras','SP',350009),
(3536802,'Pedra Bela','SP',350041),
(3536901,'Pedranópolis','SP',350029),
(3537008,'Pedregulho','SP',350033),
(3537107,'Pedreira','SP',350038),
(3537156,'Pedrinhas Paulista','SP',350014),
(3537206,'Pedro de Toledo','SP',350002),
(3537305,'Penápolis','SP',350023),
(3537404,'Pereira Barreto','SP',350024),
(3537503,'Pereiras','SP',350008),
(3537602,'Peruíbe','SP',350002),
(3537701,'Piacatu','SP',350023),
(3537800,'Piedade','SP',350003),
(3537909,'Pilar do Sul','SP',350003),
(3538006,'Pindamonhangaba','SP',350050),
(3538105,'Pindorama','SP',350026),
(3538204,'Pinhalzinho','SP',350041),
(3538303,'Piquerobi','SP',350021),
(3538501,'Piquete','SP',350052),
(3538600,'Piracaia','SP',350041),
(3538709,'Piracicaba','SP',350040),
(3538808,'Piraju','SP',350017),
(3538907,'Pirajuí','SP',350009),
(3539004,'Pirangi','SP',350026),
(3539103,'Pirapora do Bom Jesus','SP',350001),
(3539202,'Pirapozinho','SP',350018),
(3539301,'Pirassununga','SP',350037),
(3539400,'Piratininga','SP',350009),
(3539509,'Pitangueiras','SP',350031),
(3539608,'Planalto','SP',350025),
(3539707,'Platina','SP',350014),
(3539905,'Poloni','SP',350025),
(3540002,'Pompéia','SP',350013),
(3540101,'Pongaí','SP',350012),
(3540200,'Pontal','SP',350031),
(3540259,'Pontalinda','SP',350028),
(3540309,'Pontes Gestal','SP',350027),
(3540408,'Populina','SP',350028),
(3540507,'Porangaba','SP',350008),
(3540606,'Porto Feliz','SP',350003),
(3540705,'Porto Ferreira','SP',350037),
(3540754,'Potim','SP',350052),
(3540804,'Potirendaba','SP',350025),
(3539806,'Poá','SP',350001),
(3540853,'Pracinha','SP',350019),
(3540903,'Pradópolis','SP',350031),
(3541000,'Praia Grande','SP',350002),
(3541059,'Pratânia','SP',350011),
(3541109,'Presidente Alves','SP',350009),
(3541208,'Presidente Bernardes','SP',350018),
(3541307,'Presidente Epitácio','SP',350021),
(3541406,'Presidente Prudente','SP',350018),
(3541505,'Presidente Venceslau','SP',350021),
(3541604,'Promissão','SP',350012),
(3541653,'Quadra','SP',350008),
(3541703,'Quatá','SP',350018),
(3541802,'Queiroz','SP',350016),
(3541901,'Queluz','SP',350053),
(3542008,'Quintana','SP',350013),
(3542107,'Rafard','SP',350040),
(3542206,'Rancharia','SP',350018),
(3542305,'Redenção da Serra','SP',350050),
(3542404,'Regente Feijó','SP',350018),
(3542503,'Reginópolis','SP',350009),
(3542602,'Registro','SP',350005),
(3542701,'Restinga','SP',350033),
(3542800,'Ribeira','SP',350004),
(3542909,'Ribeirão Bonito','SP',350037),
(3543006,'Ribeirão Branco','SP',350004),
(3543105,'Ribeirão Corrente','SP',350033),
(3543253,'Ribeirão Grande','SP',350004),
(3543303,'Ribeirão Pires','SP',350001),
(3543402,'Ribeirão Preto','SP',350031),
(3543204,'Ribeirão do Sul','SP',350015),
(3543238,'Ribeirão dos Índios','SP',350018),
(3543600,'Rifaina','SP',350033),
(3543709,'Rincão','SP',350036),
(3543808,'Rinópolis','SP',350016),
(3543907,'Rio Claro','SP',350046),
(3544103,'Rio Grande da Serra','SP',350001),
(3544004,'Rio das Pedras','SP',350040),
(3544202,'Riolândia','SP',350027),
(3543501,'Riversul','SP',350004),
(3544251,'Rosana','SP',350018),
(3544301,'Roseira','SP',350052),
(3544509,'Rubinéia','SP',350030),
(3544400,'Rubiácea','SP',350022),
(3544608,'Sabino','SP',350012),
(3544707,'Sagres','SP',350019),
(3544806,'Sales','SP',350025),
(3544905,'Sales Oliveira','SP',350034),
(3545001,'Salesópolis','SP',350001),
(3545100,'Salmourão','SP',350019),
(3545159,'Saltinho','SP',350040),
(3545209,'Salto','SP',350003),
(3545407,'Salto Grande','SP',350015),
(3545308,'Salto de Pirapora','SP',350003),
(3545506,'Sandovalina','SP',350018),
(3545605,'Santa Adélia','SP',350026),
(3545704,'Santa Albertina','SP',350028),
(3546009,'Santa Branca','SP',350049),
(3545803,'Santa Bárbara d''Oeste','SP',350038),
(3546108,'Santa Clara d''Oeste','SP',350030),
(3546207,'Santa Cruz da Conceição','SP',350045),
(3546256,'Santa Cruz da Esperança','SP',350031),
(3546306,'Santa Cruz das Palmeiras','SP',350044),
(3546405,'Santa Cruz do Rio Pardo','SP',350015),
(3546504,'Santa Ernestina','SP',350031),
(3546603,'Santa Fé do Sul','SP',350030),
(3546702,'Santa Gertrudes','SP',350046),
(3546801,'Santa Isabel','SP',350001),
(3546900,'Santa Lúcia','SP',350036),
(3547007,'Santa Maria da Serra','SP',350040),
(3547106,'Santa Mercedes','SP',350020),
(3547403,'Santa Rita d''Oeste','SP',350030),
(3547502,'Santa Rita do Passa Quatro','SP',350037),
(3547601,'Santa Rosa de Viterbo','SP',350031),
(3547650,'Santa Salete','SP',350028),
(3547205,'Santana da Ponte Pensa','SP',350030),
(3547304,'Santana de Parnaíba','SP',350001),
(3547700,'Santo Anastácio','SP',350018),
(3547809,'Santo André','SP',350001),
(3547908,'Santo Antônio da Alegria','SP',350031),
(3548005,'Santo Antônio de Posse','SP',350038),
(3548054,'Santo Antônio do Aracanguá','SP',350022),
(3548104,'Santo Antônio do Jardim','SP',350044),
(3548203,'Santo Antônio do Pinhal','SP',350050),
(3548302,'Santo Expedito','SP',350018),
(3548500,'Santos','SP',350002),
(3548401,'Santópolis do Aguapeí','SP',350023),
(3551108,'Sarapuí','SP',350003),
(3551207,'Sarutaiá','SP',350017),
(3551306,'Sebastianópolis do Sul','SP',350027),
(3551405,'Serra Azul','SP',350031),
(3551603,'Serra Negra','SP',350048),
(3551504,'Serrana','SP',350031),
(3551702,'Sertãozinho','SP',350031),
(3551801,'Sete Barras','SP',350005),
(3551900,'Severínia','SP',350032),
(3552007,'Silveiras','SP',350053),
(3552106,'Socorro','SP',350041),
(3552205,'Sorocaba','SP',350003),
(3552304,'Sud Mennucci','SP',350024),
(3552403,'Sumaré','SP',350038),
(3552502,'Suzano','SP',350001),
(3552551,'Suzanápolis','SP',350028),
(3548609,'São Bento do Sapucaí','SP',350050),
(3548708,'São Bernardo do Campo','SP',350001),
(3548807,'São Caetano do Sul','SP',350001),
(3548906,'São Carlos','SP',350037),
(3549003,'São Francisco','SP',350028),
(3549409,'São Joaquim da Barra','SP',350034),
(3549508,'São José da Bela Vista','SP',350033),
(3549607,'São José do Barreiro','SP',350053),
(3549706,'São José do Rio Pardo','SP',350047),
(3549805,'São José do Rio Preto','SP',350025),
(3549904,'São José dos Campos','SP',350049),
(3549102,'São João da Boa Vista','SP',350044),
(3549201,'São João das Duas Pontes','SP',350029),
(3549250,'São João de Iracema','SP',350029),
(3549300,'São João do Pau d''Alho','SP',350020),
(3549953,'São Lourenço da Serra','SP',350001),
(3550001,'São Luiz do Paraitinga','SP',350050),
(3550100,'São Manuel','SP',350011),
(3550209,'São Miguel Arcanjo','SP',350006),
(3550308,'São Paulo','SP',350001),
(3550407,'São Pedro','SP',350040),
(3550506,'São Pedro do Turvo','SP',350015),
(3550605,'São Roque','SP',350003),
(3550704,'São Sebastião','SP',350051),
(3550803,'São Sebastião da Grama','SP',350047),
(3550902,'São Simão','SP',350031),
(3551009,'São Vicente','SP',350002),
(3552601,'Tabapuã','SP',350026),
(3552700,'Tabatinga','SP',350036),
(3552809,'Taboão da Serra','SP',350001),
(3552908,'Taciba','SP',350018),
(3553005,'Taguaí','SP',350007),
(3553104,'Taiaçu','SP',350032),
(3553203,'Taiúva','SP',350032),
(3553302,'Tambaú','SP',350044),
(3553401,'Tanabi','SP',350025),
(3553609,'Tapiratiba','SP',350047),
(3553500,'Tapiraí','SP',350003),
(3553658,'Taquaral','SP',350032),
(3553708,'Taquaritinga','SP',350036),
(3553807,'Taquarituba','SP',350007),
(3553856,'Taquarivaí','SP',350004),
(3553906,'Tarabai','SP',350018),
(3553955,'Tarumã','SP',350014),
(3554003,'Tatuí','SP',350008),
(3554102,'Taubaté','SP',350050),
(3554201,'Tejupá','SP',350017),
(3554300,'Teodoro Sampaio','SP',350018),
(3554409,'Terra Roxa','SP',350032),
(3554508,'Tietê','SP',350003),
(3554607,'Timburi','SP',350017),
(3554656,'Torre de Pedra','SP',350008),
(3554706,'Torrinha','SP',350010),
(3554755,'Trabiju','SP',350036),
(3554805,'Tremembé','SP',350050),
(3554904,'Três Fronteiras','SP',350030),
(3554953,'Tuiuti','SP',350041),
(3555109,'Tupi Paulista','SP',350020),
(3555000,'Tupã','SP',350016),
(3555208,'Turiúba','SP',350023),
(3555307,'Turmalina','SP',350028),
(3555356,'Ubarana','SP',350025),
(3555406,'Ubatuba','SP',350051),
(3555505,'Ubirajara','SP',350009),
(3555604,'Uchoa','SP',350025),
(3555703,'União Paulista','SP',350025),
(3555901,'Uru','SP',350012),
(3556008,'Urupês','SP',350025),
(3555802,'Urânia','SP',350028),
(3556107,'Valentim Gentil','SP',350027),
(3556206,'Valinhos','SP',350038),
(3556305,'Valparaíso','SP',350022),
(3556354,'Vargem','SP',350041),
(3556453,'Vargem Grande Paulista','SP',350001),
(3556404,'Vargem Grande do Sul','SP',350044),
(3556602,'Vera Cruz','SP',350013),
(3556701,'Vinhedo','SP',350038),
(3556800,'Viradouro','SP',350032),
(3556909,'Vista Alegre do Alto','SP',350026),
(3556958,'Vitória Brasil','SP',350028),
(3557006,'Votorantim','SP',350003),
(3557105,'Votuporanga','SP',350027),
(3556503,'Várzea Paulista','SP',350039),
(3557154,'Zacarias','SP',350023),
(3500402,'Águas da Prata','SP',350044),
(3500501,'Águas de Lindóia','SP',350048),
(3500550,'Águas de Santa Bárbara','SP',350007),
(3500600,'Águas de São Pedro','SP',350040),
(3501202,'Álvares Florence','SP',350027),
(3501301,'Álvares Machado','SP',350018),
(3501400,'Álvaro de Carvalho','SP',350013),
(3533809,'Óleo','SP',350007),
(1700251,'Abreulândia','TO',170003),
(1700301,'Aguiarnópolis','TO',170008),
(1700350,'Aliança do Tocantins','TO',170010),
(1700400,'Almas','TO',170011),
(1700707,'Alvorada','TO',170010),
(1701002,'Ananás','TO',170005),
(1701051,'Angico','TO',170005),
(1701101,'Aparecida do Rio Negro','TO',170001),
(1701309,'Aragominas','TO',170005),
(1701903,'Araguacema','TO',170003),
(1702158,'Araguanã','TO',170005),
(1702208,'Araguatins','TO',170009),
(1702000,'Araguaçu','TO',170010),
(1702109,'Araguaína','TO',170005),
(1702307,'Arapoema','TO',170005),
(1702406,'Arraias','TO',170011),
(1702554,'Augustinópolis','TO',170009),
(1702703,'Aurora do Tocantins','TO',170011),
(1702901,'Axixá do Tocantins','TO',170009),
(1703008,'Babaçulândia','TO',170005),
(1703057,'Bandeirantes do Tocantins','TO',170007),
(1703073,'Barra do Ouro','TO',170005),
(1703107,'Barrolândia','TO',170003),
(1703206,'Bernardo Sayão','TO',170007),
(1703305,'Bom Jesus do Tocantins','TO',170006),
(1703602,'Brasilândia do Tocantins','TO',170007),
(1703701,'Brejinho de Nazaré','TO',170002),
(1703800,'Buriti do Tocantins','TO',170009),
(1703826,'Cachoeirinha','TO',170008),
(1703842,'Campos Lindos','TO',170005),
(1703867,'Cariri do Tocantins','TO',170010),
(1703883,'Carmolândia','TO',170005),
(1703891,'Carrasco Bonito','TO',170009),
(1703909,'Caseara','TO',170003),
(1704105,'Centenário','TO',170006),
(1705102,'Chapada da Natividade','TO',170002),
(1704600,'Chapada de Areia','TO',170003),
(1705508,'Colinas do Tocantins','TO',170007),
(1716703,'Colméia','TO',170006),
(1705557,'Combinado','TO',170011),
(1705607,'Conceição do Tocantins','TO',170011),
(1706001,'Couto Magalhães','TO',170006),
(1706100,'Cristalândia','TO',170003),
(1706258,'Crixás do Tocantins','TO',170010),
(1706506,'Darcinópolis','TO',170005),
(1707009,'Dianópolis','TO',170011),
(1707108,'Divinópolis do Tocantins','TO',170003),
(1707207,'Dois Irmãos do Tocantins','TO',170004),
(1707306,'Dueré','TO',170010),
(1707405,'Esperantina','TO',170009),
(1707652,'Figueirópolis','TO',170010),
(1707702,'Filadélfia','TO',170005),
(1708205,'Formoso do Araguaia','TO',170010),
(1707553,'Fátima','TO',170002),
(1708304,'Goianorte','TO',170006),
(1709005,'Goiatins','TO',170005),
(1709302,'Guaraí','TO',170006),
(1709500,'Gurupi','TO',170010),
(1709807,'Ipueiras','TO',170002),
(1710508,'Itacajá','TO',170007),
(1710706,'Itaguatins','TO',170009),
(1710904,'Itapiratins','TO',170007),
(1711100,'Itaporã do Tocantins','TO',170006),
(1711506,'Jaú do Tocantins','TO',170010),
(1711803,'Juarina','TO',170007),
(1711902,'Lagoa da Confusão','TO',170003),
(1711951,'Lagoa do Tocantins','TO',170001),
(1712009,'Lajeado','TO',170001),
(1712157,'Lavandeira','TO',170011),
(1712405,'Lizarda','TO',170001),
(1712454,'Luzinópolis','TO',170008),
(1712504,'Marianópolis do Tocantins','TO',170003),
(1712702,'Mateiros','TO',170001),
(1712801,'Maurilândia do Tocantins','TO',170008),
(1713205,'Miracema do Tocantins','TO',170004),
(1713304,'Miranorte','TO',170004),
(1713700,'Monte Santo do Tocantins','TO',170003),
(1713601,'Monte do Carmo','TO',170002),
(1713957,'Muricilândia','TO',170005),
(1714203,'Natividade','TO',170002),
(1714302,'Nazaré','TO',170008),
(1714880,'Nova Olinda','TO',170005),
(1715002,'Nova Rosalândia','TO',170003),
(1715101,'Novo Acordo','TO',170001),
(1715150,'Novo Alegre','TO',170011),
(1715259,'Novo Jardim','TO',170011),
(1715507,'Oliveira de Fátima','TO',170002),
(1721000,'Palmas','TO',170001),
(1715705,'Palmeirante','TO',170007),
(1713809,'Palmeiras do Tocantins','TO',170008),
(1715754,'Palmeirópolis','TO',170010),
(1716208,'Paranã','TO',170010),
(1716109,'Paraíso do Tocantins','TO',170003),
(1716307,'Pau D''Arco','TO',170005),
(1716505,'Pedro Afonso','TO',170006),
(1716604,'Peixe','TO',170010),
(1716653,'Pequizeiro','TO',170006),
(1717008,'Pindorama do Tocantins','TO',170002),
(1717206,'Piraquê','TO',170005),
(1717503,'Pium','TO',170003),
(1717800,'Ponte Alta do Bom Jesus','TO',170011),
(1717909,'Ponte Alta do Tocantins','TO',170002),
(1718006,'Porto Alegre do Tocantins','TO',170011),
(1718204,'Porto Nacional','TO',170002),
(1718303,'Praia Norte','TO',170009),
(1718402,'Presidente Kennedy','TO',170006),
(1718451,'Pugmil','TO',170003),
(1718501,'Recursolândia','TO',170006),
(1718550,'Riachinho','TO',170005),
(1718758,'Rio Sono','TO',170001),
(1718659,'Rio da Conceição','TO',170011),
(1718709,'Rio dos Bois','TO',170004),
(1718808,'Sampaio','TO',170009),
(1718840,'Sandolândia','TO',170010),
(1718865,'Santa Fé do Araguaia','TO',170005),
(1718881,'Santa Maria do Tocantins','TO',170006),
(1718899,'Santa Rita do Tocantins','TO',170002),
(1718907,'Santa Rosa do Tocantins','TO',170002),
(1719004,'Santa Tereza do Tocantins','TO',170001),
(1720002,'Santa Terezinha do Tocantins','TO',170008),
(1720655,'Silvanópolis','TO',170002),
(1720853,'Sucupira','TO',170010),
(1720101,'São Bento do Tocantins','TO',170009),
(1720150,'São Félix do Tocantins','TO',170001),
(1720200,'São Miguel do Tocantins','TO',170009),
(1720259,'São Salvador do Tocantins','TO',170010),
(1720309,'São Sebastião do Tocantins','TO',170009),
(1720499,'São Valério','TO',170010),
(1720804,'Sítio Novo do Tocantins','TO',170009),
(1708254,'Tabocão','TO',170006),
(1720903,'Taguatinga','TO',170011),
(1720937,'Taipas do Tocantins','TO',170011),
(1720978,'Talismã','TO',170010),
(1721208,'Tocantinópolis','TO',170008),
(1721109,'Tocantínia','TO',170004),
(1721257,'Tupirama','TO',170006),
(1721307,'Tupiratins','TO',170007),
(1722081,'Wanderlândia','TO',170005),
(1722107,'Xambioá','TO',170005)
on conflict (id) do update set nome = excluded.nome, uf = excluded.uf, regiao = excluded.regiao;

-- ===================== 20261129000007_musica_claroes.sql =====================
-- ============ Clareira v0.5 — migração 7: nome da música dos Clarões (e dos destaques) em coluna própria ============
-- Idempotente. Só acrescenta: o app publicado continua funcionando (ele guardava o nome da música no fim da legenda).
-- O som já vai misturado no vídeo do Clarão; aqui fica só o nome que aparece no selo "♫" e o ponto de início do trecho.
alter table public.claroes add column if not exists musica text;
alter table public.claroes add column if not exists musica_inicio numeric(7,2);
alter table public.destaque_itens add column if not exists musica text;
alter table public.destaque_itens add column if not exists musica_inicio numeric(7,2);

do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'claroes_musica_ck') then
    alter table public.claroes add constraint claroes_musica_ck check ((musica is null or char_length(musica) between 1 and 60) and (musica_inicio is null or musica_inicio between 0 and 36000));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'destaque_itens_musica_ck') then
    alter table public.destaque_itens add constraint destaque_itens_musica_ck check ((musica is null or char_length(musica) between 1 and 60) and (musica_inicio is null or musica_inicio between 0 and 36000));
  end if;
end $$;

-- quem posta pode mandar o nome da música junto (só as colunas liberadas)
grant insert (midia_tipo, midia_path, legenda, musica, musica_inicio) on public.claroes to authenticated;

-- destacar um Clarão leva a música junto
create or replace function public.destacar_clarao(p_clarao uuid, p_destaque uuid default null, p_titulo text default null) returns uuid
language plpgsql security invoker set search_path = public as $$
declare c claroes; d uuid := p_destaque;
begin
  select * into c from claroes where id = p_clarao and autor = auth.uid();
  if c.id is null then raise exception 'Só dá para destacar os seus Clarões.' using errcode = '42501'; end if;
  if d is null then insert into destaques (autor, titulo) values (auth.uid(), coalesce(nullif(trim(p_titulo), ''), 'Destaques')) returning id into d; end if;
  insert into destaque_itens (destaque_id, autor, midia_tipo, midia_path, legenda, musica, musica_inicio) values (d, auth.uid(), c.midia_tipo, c.midia_path, c.legenda, c.musica, c.musica_inicio);
  return d;
end $$;
revoke all on function public.destacar_clarao(uuid, uuid, text) from public, anon;
grant execute on function public.destacar_clarao(uuid, uuid, text) to authenticated;

-- ===================== 20261204000008_configuracoes_v06.sql =====================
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

-- ===================== 20261205000009_feed_para_voce.sql =====================
-- Clareira · migração 9 (v0.6.2): o Início ganha "Para você" e "Seguindo".
-- Problema: o feed padrão só mostrava posts de quem você segue (e dos seus grupos). Um post público de quem você
-- não segue nunca aparecia no Início de outra conta. Agora:
--   p_escopo = 'paravoce' → posts públicos recentes de qualquer pessoa + tudo que já aparecia (seguidos, conexões, grupos)
--   p_escopo = 'seguindo' → só você e quem você segue
--   sem p_escopo           → igual à v0.6 (o app antigo continua funcionando)
-- A visibilidade continua na RLS (post_visivel): conta privada só para quem segue, "Só conexões", bloqueios, ocultos.
-- Pode rodar de novo sem problema: nada é duplicado e nenhum dado é apagado.

create or replace function public.feed(p_antes timestamptz default null, p_limite int default 20, p_autor uuid default null, p_grupo uuid default null,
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
      -- v0.6.2 · Para você: tudo do Início antigo + posts PÚBLICOS recentes de qualquer pessoa (a RLS ainda tira conta privada que eu não sigo, bloqueios e contas desativadas)
      when p_escopo = 'paravoce' then ((p.grupo_id is null and (p.publico = 'todos' or p.autor = auth.uid() or p.autor in (select seguido from seguidores where seguidor = auth.uid())
          or (p.publico = 'conexoes' and public.conectados(p.autor))))
        or p.grupo_id in (select grupo_id from grupo_membros where usuario_id = auth.uid()))
        and not public.silenciei(p.autor)
      -- v0.6.2 · Seguindo: só eu e quem eu sigo (fora de grupos)
      when p_escopo = 'seguindo' then p.grupo_id is null and (p.autor = auth.uid() or p.autor in (select seguido from seguidores where seguidor = auth.uid()))
        and not public.silenciei(p.autor)
      else ((p.grupo_id is null and (p.autor = auth.uid() or p.autor in (select seguido from seguidores where seguidor = auth.uid())
          or (p.publico = 'conexoes' and public.conectados(p.autor))))
        or p.grupo_id in (select grupo_id from grupo_membros where usuario_id = auth.uid()))
        and not public.silenciei(p.autor)
    end
  order by p.criado_em desc
  limit least(greatest(p_limite, 1), 50);
$$;
revoke all on function public.feed(timestamptz, int, uuid, uuid, boolean, uuid, uuid, text) from public, anon;
grant execute on function public.feed(timestamptz, int, uuid, uuid, boolean, uuid, uuid, text) to authenticated;

-- índice para o "Para você" (posts públicos fora de grupos, do mais novo para o mais antigo)
create index if not exists posts_publicos_recentes on public.posts (criado_em desc) where grupo_id is null and publico = 'todos';

-- nomes simples (v0.6.2): "Clarões" agora se chamam "Momentos" na tela (as tabelas continuam com o nome antigo)
create or replace function public.destacar_clarao(p_clarao uuid, p_destaque uuid default null, p_titulo text default null) returns uuid
language plpgsql security invoker set search_path = public as $$
declare c claroes; d uuid := p_destaque;
begin
  select * into c from claroes where id = p_clarao and autor = auth.uid();
  if c.id is null then raise exception 'Só dá para destacar os seus Momentos.' using errcode = '42501'; end if;
  if d is null then insert into destaques (autor, titulo) values (auth.uid(), coalesce(nullif(trim(p_titulo), ''), 'Destaques')) returning id into d; end if;
  insert into destaque_itens (destaque_id, autor, midia_tipo, midia_path, legenda, musica, musica_inicio) values (d, auth.uid(), c.midia_tipo, c.midia_path, c.legenda, c.musica, c.musica_inicio);
  return d;
end $$;
revoke all on function public.destacar_clarao(uuid, uuid, text) from public, anon;
grant execute on function public.destacar_clarao(uuid, uuid, text) to authenticated;

-- versão do banco: deixa conferir de fora (só leitura, com a chave pública) se a migração já rodou
create or replace function public.versao_banco() returns int language sql immutable as $$ select 9 $$;
revoke all on function public.versao_banco() from public;
grant execute on function public.versao_banco() to anon, authenticated;

-- ===================== 20261205000010_seguranca_privacidade_v07.sql =====================
-- ============ Clareira v0.7 — migração 10: segurança e privacidade ============
-- Idempotente (pode rodar de novo sem erro). Só acrescenta: o app publicado (v0.6.2) continua funcionando.
-- Conta privada (já existia; aqui só reforços), online e "Visto", solicitações de mensagem, palavras ocultas,
-- quem pode me mencionar, quem responde meus Momentos, esconder Momentos de pessoas, baixar seus dados (LGPD),
-- verificação em duas etapas (app autenticador + códigos de recuperação), onde você está conectado e desativar a conta.
-- Os nomes das tabelas antigas ficam como estão (claroes = Momentos).

-- ============ AJUDANTES ============
-- verificação em duas etapas: nível do login (aal1 = só senha; aal2 = senha + código do app autenticador)
create or replace function public.nivel_login() returns text
language sql stable set search_path = public as $$
  select coalesce(nullif(current_setting('request.jwt.claims', true), '')::json->>'aal', 'aal1');
$$;
create or replace function public.tenho_2fa() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from auth.mfa_factors f where f.user_id = auth.uid() and f.status::text = 'verified');
$$;
-- quem ligou as duas etapas só lê e grava depois de digitar o código (nível aal2)
create or replace function public.mfa_ok() returns boolean
language sql stable security definer set search_path = public as $$
  select auth.uid() is null or public.nivel_login() = 'aal2' or not public.tenho_2fa();
$$;
revoke all on function public.tenho_2fa() from public, anon;
grant execute on function public.tenho_2fa(), public.mfa_ok() to authenticated;
-- configuração booleana de alguém (perfis_privados.config), com padrão
create or replace function public.pref_sim(u uuid, chave text, padrao boolean) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(nullif(public.pref(u, chave, null), '')::boolean, padrao);
$$;
revoke all on function public.pref_sim(uuid, text, boolean) from public, anon;
-- tira acentos e deixa minúsculo (para comparar palavras sem ligar para acento ou maiúscula)
create or replace function public.normalizar(t text) returns text
language sql immutable set search_path = public as $$
  select lower(translate(coalesce(t, ''), 'ÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑáàâãäéèêëíìîïóòôõöúùûüçñ', 'AAAAAEEEEIIIIOOOOOUUUUCNaaaaaeeeeiiiiooooouuuucn'));
$$;
-- eu sigo essa pessoa?
create or replace function public.sigo(outro uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from seguidores where seguidor = auth.uid() and seguido = outro);
$$;
create or replace function public.segue(quem uuid, alvo uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from seguidores where seguidor = quem and seguido = alvo);
$$;
revoke all on function public.segue(uuid, uuid) from public, anon;

-- ============ DESATIVAR TEMPORARIAMENTE ============
-- perfil, posts, Reels e Momentos somem para os outros até a pessoa entrar de novo
alter table public.perfis add column if not exists desativada_em timestamptz;
create or replace function public.conta_ativa(u uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select not suspenso and exclusao_em is null and desativada_em is null from perfis where id = u), false);
$$;
drop policy if exists perfis_ver on public.perfis;
create policy perfis_ver on public.perfis for select to authenticated using (
  id = auth.uid() or public.eh_moderador() or (not suspenso and exclusao_em is null and desativada_em is null and not public.me_bloqueou(id)));
create or replace function public.desativar_conta() returns void
language sql security definer set search_path = public as $$
  update perfis set desativada_em = now() where id = auth.uid() and public.mfa_ok();
$$;
create or replace function public.reativar_conta() returns void
language sql security definer set search_path = public as $$
  update perfis set desativada_em = null where id = auth.uid() and desativada_em is not null and public.mfa_ok();
$$;
revoke all on function public.desativar_conta(), public.reativar_conta() from public, anon;
grant execute on function public.desativar_conta(), public.reativar_conta() to authenticated;

-- ============ PALAVRAS OCULTAS ============
-- lista padrão de palavras ofensivas (opcional, cada pessoa liga em Palavras ocultas)
create table if not exists public.palavras_ofensivas (palavra text primary key);
alter table public.palavras_ofensivas enable row level security;
revoke all on public.palavras_ofensivas from anon, authenticated;
grant select on public.palavras_ofensivas to authenticated;
drop policy if exists po_ver on public.palavras_ofensivas;
create policy po_ver on public.palavras_ofensivas for select to authenticated using (true);
insert into public.palavras_ofensivas (palavra) values
  ('idiota'), ('imbecil'), ('otario'), ('babaca'), ('burro'), ('retardado'), ('lixo'), ('nojento'), ('vagabundo'), ('vagabunda'),
  ('puta'), ('piranha'), ('vadia'), ('arrombado'), ('arrombada'), ('cuzao'), ('caralho'), ('porra'), ('merda'), ('bosta'),
  ('fdp'), ('filho da puta'), ('desgracado'), ('desgracada'), ('viado'), ('bicha'), ('sapatao'), ('macaco'), ('feio'), ('gordo'),
  ('se mata'), ('morre'), ('vai se foder'), ('vsf'), ('tnc'), ('pqp'), ('corno'), ('escroto'), ('escrota'), ('mongol')
on conflict (palavra) do nothing;
-- o texto tem alguma palavra oculta do dono? (palavra inteira; sem ligar para acento ou maiúscula)
create or replace function public.tem_palavra_oculta(dono uuid, txt text) returns boolean
language plpgsql stable security definer set search_path = public as $$
declare cfg jsonb; t text := ' ' || regexp_replace(public.normalizar(txt), '[^a-z0-9]+', ' ', 'g') || ' '; w text;
begin
  if dono is null or coalesce(txt, '') = '' then return false; end if;
  select config into cfg from perfis_privados where id = dono;
  for w in select public.normalizar(x) from jsonb_array_elements_text(coalesce(cfg->'palavras_ocultas', '[]'::jsonb)) x
           union all select palavra from palavras_ofensivas where coalesce((cfg->>'ocultar_ofensivas')::boolean, false) loop
    w := trim(regexp_replace(w, '[^a-z0-9]+', ' ', 'g'));
    if w <> '' and position(' ' || w || ' ' in t) > 0 then return true; end if;
  end loop;
  return false;
end $$;
revoke all on function public.tem_palavra_oculta(uuid, text) from public, anon;
-- comentários nos MEUS posts com palavras ocultas: só quem escreveu (e eu, se eu quiser ver) enxerga
alter table public.comentarios add column if not exists palavra_oculta boolean not null default false;
create or replace function public.marcar_palavra_oculta() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.palavra_oculta := new.autor <> public.autor_post(new.post_id) and public.tem_palavra_oculta(public.autor_post(new.post_id), new.texto);
  return new;
end $$;
drop trigger if exists comentario_palavras on public.comentarios;
create trigger comentario_palavras before insert on public.comentarios for each row execute function public.marcar_palavra_oculta();
drop policy if exists com_ver on public.comentarios;
create policy com_ver on public.comentarios for select to authenticated using (
  public.pode_ver_post(post_id) and (autor = auth.uid() or public.eh_moderador() or (not oculto and not public.bloqueio_entre(autor)
    and (not palavra_oculta or public.autor_post(post_id) = auth.uid()))));

-- ============ QUEM PODE ME MENCIONAR (@) ============
-- 'todos' | 'seguidos' (só quem eu sigo) | 'ninguem'
create or replace function public.aceita_mencao(dono uuid, ator uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select case public.pref(dono, 'quem_menciona', 'todos') when 'ninguem' then false
    when 'seguidos' then public.segue(dono, ator) else true end and not exists (
    select 1 from bloqueios where (bloqueador = dono and bloqueado = ator) or (bloqueador = ator and bloqueado = dono));
$$;
revoke all on function public.aceita_mencao(uuid, uuid) from public, anon;
create or replace function public.pode_mencionar(u uuid) returns boolean
language sql stable security definer set search_path = public as $$ select public.aceita_mencao(u, auth.uid()); $$;
revoke all on function public.pode_mencionar(uuid) from public, anon;
grant execute on function public.pode_mencionar(uuid) to authenticated;
create or replace function public.notificar_mencoes() returns trigger
language plpgsql security definer set search_path = public as $$
declare txt text; ator uuid; pid uuid; cid uuid; u record; n int := 0;
begin
  if tg_table_name = 'posts' then txt := new.legenda; ator := new.autor; pid := new.id;
  else txt := new.texto; ator := new.autor; pid := new.post_id; cid := new.id; end if;
  if coalesce(txt, '') !~ '@[a-z0-9_.]{3,30}' then return new; end if;
  for u in select distinct p.id from regexp_matches(lower(txt), '@([a-z0-9_.]{3,30})', 'g') m join perfis p on p.usuario = m[1] loop
    n := n + 1; exit when n > 10;
    if u.id <> ator and public.aceita_mencao(u.id, ator)
       and exists (select 1 from posts x where x.id = pid and (x.grupo_id is null or exists (select 1 from grupo_membros gm where gm.grupo_id = x.grupo_id and gm.usuario_id = u.id))) then
      perform public.avisar(u.id, ator, 'mencao', pid, null, null, null, cid);
    end if;
  end loop;
  return new;
end $$;

-- ============ MOMENTOS: esconder de pessoas e quem pode responder ============
create table if not exists public.momentos_ocultos (
  dono uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  oculto_de uuid not null references public.perfis(id) on delete cascade,
  criado_em timestamptz not null default now(),
  primary key (dono, oculto_de), check (dono <> oculto_de));
alter table public.momentos_ocultos enable row level security;
revoke all on public.momentos_ocultos from anon, authenticated;
grant select, insert, delete on public.momentos_ocultos to authenticated;
drop policy if exists mo_ver on public.momentos_ocultos;
create policy mo_ver on public.momentos_ocultos for select to authenticated using (dono = auth.uid());
drop policy if exists mo_criar on public.momentos_ocultos;
create policy mo_criar on public.momentos_ocultos for insert to authenticated with check (dono = auth.uid());
drop policy if exists mo_tirar on public.momentos_ocultos;
create policy mo_tirar on public.momentos_ocultos for delete to authenticated using (dono = auth.uid());
create or replace function public.momentos_escondidos_de_mim(autor uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from momentos_ocultos where dono = autor and oculto_de = auth.uid());
$$;
create or replace function public.pode_ver_clarao(c uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from claroes k where k.id = c and (k.autor = auth.uid() or public.eh_moderador() or (
    k.expira_em > now() and not k.oculto and not public.bloqueio_entre(k.autor) and public.conta_ativa(k.autor)
    and not public.momentos_escondidos_de_mim(k.autor)
    and case when k.publico = 'melhores' then public.sou_melhor_amigo(k.autor)
      else exists (select 1 from seguidores s where s.seguidor = auth.uid() and s.seguido = k.autor) end)));
$$;
drop policy if exists cla_ver on public.claroes;
create policy cla_ver on public.claroes for select to authenticated using (
  autor = auth.uid() or public.eh_moderador() or (expira_em > now() and not oculto and not public.bloqueio_entre(autor) and public.conta_ativa(autor)
    and not public.momentos_escondidos_de_mim(autor)
    and case when publico = 'melhores' then public.sou_melhor_amigo(autor)
      else exists (select 1 from seguidores s where s.seguidor = auth.uid() and s.seguido = claroes.autor) end));
-- quem pode responder (e reagir): 'todos' | 'seguidos' (só quem eu sigo) | 'desligado'
create or replace function public.pode_responder_momento(c uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.pode_ver_clarao(c) and coalesce((select k.autor <> auth.uid() and case public.pref(k.autor, 'quem_responde_momentos', 'todos')
    when 'desligado' then false when 'seguidos' then public.segue(k.autor, auth.uid()) else true end from claroes k where k.id = c), false);
$$;
revoke all on function public.pode_responder_momento(uuid) from public, anon;
grant execute on function public.pode_responder_momento(uuid) to authenticated;
drop policy if exists rea_dar on public.clarao_reacoes;
create policy rea_dar on public.clarao_reacoes for insert to authenticated with check (
  usuario_id = auth.uid() and public.pode_responder_momento(clarao_id) and not public.estou_suspenso());
drop policy if exists rea_mudar on public.clarao_reacoes;
create policy rea_mudar on public.clarao_reacoes for update to authenticated using (usuario_id = auth.uid()) with check (usuario_id = auth.uid() and public.pode_responder_momento(clarao_id));
alter table public.mensagens add column if not exists clarao_id uuid references public.claroes(id) on delete set null;

-- ============ SOLICITAÇÕES DE MENSAGEM ============
-- conversa nova de quem você não segue chega em "Solicitações": você aceita ou apaga
alter table public.conversa_membros add column if not exists pedido boolean not null default false;
create or replace function public.conversa_direta_com(outro uuid, checar_regra boolean) returns uuid
language plpgsql security definer set search_path = public as $$
declare eu uuid := auth.uid(); k text; c uuid; regra text;
begin
  if eu is null then raise exception 'não autenticado'; end if;
  if outro = eu or not exists (select 1 from perfis where id = outro) then raise exception 'pessoa inválida'; end if;
  if public.bloqueio_entre(outro) or not public.conta_ativa(outro) then raise exception 'Não é possível conversar com essa pessoa.' using errcode = '42501'; end if;
  k := least(eu::text, outro::text) || ':' || greatest(eu::text, outro::text);
  select id into c from conversas where chave_direta = k;
  if c is null then
    if checar_regra and not public.aceita_de(outro, 'quem_mensagem') then
      regra := public.pref(outro, 'quem_mensagem', 'todos');
      raise exception '%', case regra when 'ninguem' then 'Essa pessoa não está recebendo mensagens novas.'
        when 'conexoes' then 'Essa pessoa só recebe mensagens das conexões dela.' else 'Essa pessoa só recebe mensagens de quem ela segue.' end using errcode = '42501';
    end if;
    insert into conversas (tipo, chave_direta) values ('direta', k) returning id into c;
    insert into conversa_membros (conversa_id, usuario_id, pedido) values (c, eu, false), (c, outro, not public.segue(outro, eu));
  end if;
  return c;
end $$;
revoke all on function public.conversa_direta_com(uuid, boolean) from public, anon, authenticated;
create or replace function public.abrir_conversa_direta(outro uuid) returns uuid
language sql security definer set search_path = public as $$ select public.conversa_direta_com(outro, true); $$;
revoke all on function public.abrir_conversa_direta(uuid) from public, anon;
grant execute on function public.abrir_conversa_direta(uuid) to authenticated;
-- quem ainda não aceitou a solicitação não responde (aceite primeiro)
create or replace function public.pode_enviar(c uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.eh_membro_conversa(c) and not public.estou_suspenso()
    and not exists (select 1 from conversa_membros where conversa_id = c and usuario_id = auth.uid() and pedido)
    and not exists (select 1 from conversas cv join conversa_membros cm on cm.conversa_id = cv.id
      where cv.id = c and cv.tipo = 'direta' and cm.usuario_id <> auth.uid() and public.bloqueio_entre(cm.usuario_id));
$$;
create or replace function public.aceitar_solicitacao(c uuid) returns void
language sql security definer set search_path = public as $$
  update conversa_membros set pedido = false where conversa_id = c and usuario_id = auth.uid() and public.mfa_ok();
$$;
-- apagar a solicitação apaga a conversa (quem mandou não é avisado)
create or replace function public.apagar_solicitacao(c uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from conversa_membros where conversa_id = c and usuario_id = auth.uid() and pedido) then
    raise exception 'Solicitação não encontrada.' using errcode = '42501'; end if;
  delete from conversas where id = c and tipo = 'direta';
end $$;
revoke all on function public.aceitar_solicitacao(uuid), public.apagar_solicitacao(uuid) from public, anon;
grant execute on function public.aceitar_solicitacao(uuid), public.apagar_solicitacao(uuid) to authenticated;
-- responder um Momento: vai para a conversa (ou para Solicitações), com o Momento junto
create or replace function public.responder_momento(c uuid, texto text) returns uuid
language plpgsql security definer set search_path = public as $$
declare dono uuid; conv uuid; m uuid;
begin
  if char_length(trim(coalesce(texto, ''))) = 0 or char_length(texto) > 1000 then raise exception 'Escreva uma resposta (até 1000 caracteres).'; end if;
  if public.estou_suspenso() then raise exception 'Sua conta está suspensa.' using errcode = '42501'; end if;
  if not public.pode_responder_momento(c) then raise exception 'Este Momento não aceita respostas suas.' using errcode = '42501'; end if;
  select autor into dono from claroes where id = c;
  conv := public.conversa_direta_com(dono, false);
  if exists (select 1 from conversa_membros where conversa_id = conv and usuario_id = auth.uid() and pedido) then
    update conversa_membros set pedido = false where conversa_id = conv and usuario_id = auth.uid(); end if; -- responder é aceitar
  insert into mensagens (conversa_id, autor, texto, clarao_id) values (conv, auth.uid(), trim(texto), c) returning id into m;
  return conv;
end $$;
revoke all on function public.responder_momento(uuid, text) from public, anon;
grant execute on function public.responder_momento(uuid, text) to authenticated;

-- ============ "VISTO" (confirmação de leitura) E ONLINE ============
-- a hora em que cada pessoa leu fica numa tabela só dela; os outros só veem "Visto" se os dois deixarem
create table if not exists public.leituras (
  conversa_id uuid not null references public.conversas(id) on delete cascade,
  usuario_id uuid not null references public.perfis(id) on delete cascade,
  lida_em timestamptz not null default now(),
  primary key (conversa_id, usuario_id));
alter table public.leituras enable row level security;
revoke all on public.leituras from anon, authenticated;
grant select on public.leituras to authenticated;
drop policy if exists lei_ver on public.leituras;
create policy lei_ver on public.leituras for select to authenticated using (usuario_id = auth.uid());
do $$ begin
  if not exists (select 1 from pg_trigger where tgname = 'leitura_privada') then
    insert into public.leituras (conversa_id, usuario_id, lida_em) select conversa_id, usuario_id, lida_em from public.conversa_membros on conflict do nothing;
    update public.conversa_membros set lida_em = '2000-01-01T00:00:00Z'; -- a coluna antiga deixa de mostrar a hora da leitura
  end if;
end $$;
-- quem ainda usa o app antigo (que grava conversa_membros.lida_em) também passa a gravar aqui, sem expor a hora.
-- Vale para quem entra numa conversa nova também: a coluna antiga fica sempre com uma data fixa.
create or replace function public.guardar_leitura() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' or new.lida_em is distinct from old.lida_em then
    if new.lida_em > '2000-01-02' then
      insert into leituras (conversa_id, usuario_id, lida_em) values (new.conversa_id, new.usuario_id, new.lida_em)
        on conflict (conversa_id, usuario_id) do update set lida_em = greatest(leituras.lida_em, excluded.lida_em);
    end if;
    new.lida_em := case when tg_op = 'INSERT' then '2000-01-01T00:00:00Z' else old.lida_em end;
  end if;
  return new;
end $$;
drop trigger if exists leitura_privada on public.conversa_membros;
create trigger leitura_privada before insert or update on public.conversa_membros for each row execute function public.guardar_leitura();
drop trigger if exists leitura_nova on public.conversa_membros;
drop function if exists public.ao_entrar_conversa();
create or replace function public.marcar_lida(c uuid) returns void
language sql security definer set search_path = public as $$
  insert into leituras (conversa_id, usuario_id, lida_em) select c, auth.uid(), now() where public.eh_membro_conversa(c) and public.mfa_ok()
    on conflict (conversa_id, usuario_id) do update set lida_em = now();
$$;
-- até onde a outra pessoa leu (conversa 1:1). Nulo se algum dos dois desligou "Visto" ou se é solicitação.
create or replace function public.visto_conversa(c uuid) returns timestamptz
language sql stable security definer set search_path = public as $$
  select l.lida_em from conversas cv
    join conversa_membros o on o.conversa_id = cv.id and o.usuario_id <> auth.uid()
    join leituras l on l.conversa_id = cv.id and l.usuario_id = o.usuario_id
  where cv.id = c and cv.tipo = 'direta' and public.eh_membro_conversa(c) and not o.pedido and public.mfa_ok()
    and not exists (select 1 from conversa_membros e where e.conversa_id = c and e.usuario_id = auth.uid() and e.pedido)
    and public.pref_sim(auth.uid(), 'visto', true) and public.pref_sim(o.usuario_id, 'visto', true)
    and not public.bloqueio_entre(o.usuario_id);
$$;
revoke all on function public.marcar_lida(uuid), public.visto_conversa(uuid) from public, anon;
grant execute on function public.marcar_lida(uuid), public.visto_conversa(uuid) to authenticated;
-- online: cada um grava "estou aqui"; os outros só veem se os dois mostram o status e já conversam (ou se seguem)
create table if not exists public.presenca (
  usuario_id uuid primary key references public.perfis(id) on delete cascade,
  visto_em timestamptz not null default now());
alter table public.presenca enable row level security;
revoke all on public.presenca from anon, authenticated;
create or replace function public.marcar_presenca() returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return; end if;
  if public.pref_sim(auth.uid(), 'mostrar_online', true) then
    insert into presenca (usuario_id, visto_em) values (auth.uid(), now()) on conflict (usuario_id) do update set visto_em = now();
  else delete from presenca where usuario_id = auth.uid(); end if;
end $$;
create or replace function public.status_online(outro uuid) returns timestamptz
language sql stable security definer set search_path = public as $$
  select p.visto_em from presenca p
  where p.usuario_id = outro and outro <> auth.uid() and public.mfa_ok()
    and public.pref_sim(auth.uid(), 'mostrar_online', true) and public.pref_sim(outro, 'mostrar_online', true)
    and not public.bloqueio_entre(outro) and public.conta_ativa(outro)
    and (exists (select 1 from conversas cv where cv.tipo = 'direta' and cv.chave_direta = least(auth.uid()::text, outro::text) || ':' || greatest(auth.uid()::text, outro::text))
      or (public.segue(auth.uid(), outro) and public.segue(outro, auth.uid())));
$$;
revoke all on function public.marcar_presenca(), public.status_online(uuid) from public, anon;
grant execute on function public.marcar_presenca(), public.status_online(uuid) to authenticated;

-- lista de conversas. minhas_conversas() mantém o formato antigo (o app v0.6.2 usa) e passa a contar as não lidas pela tabela de leituras;
-- conversas_v07() é a do app novo: traz também se a conversa é uma solicitação (o app novo não conta solicitações no ícone).
create or replace function public.conversas_v07()
returns table (id uuid, tipo text, grupo_id uuid, grupo_nome text, grupo_capa text, outro_id uuid, outro_nome text, outro_usuario text, outro_avatar text,
  ultima_texto text, ultima_midia text, ultima_autor uuid, ultima_em timestamptz, nao_lidas bigint, pedido boolean)
language sql stable security definer set search_path = public as $$
  select c.id, c.tipo, c.grupo_id, g.nome, g.capa_url, o.id, o.nome, o.usuario, o.avatar_url,
    m.texto, m.midia_tipo, m.autor, coalesce(m.criado_em, c.ultima_em),
    (select count(*) from mensagens x where x.conversa_id = c.id and x.autor <> auth.uid() and not x.oculto
      and x.criado_em > coalesce((select l.lida_em from leituras l where l.conversa_id = c.id and l.usuario_id = auth.uid()), '-infinity')),
    eu.pedido
  from conversa_membros eu
  join conversas c on c.id = eu.conversa_id
  left join grupos g on g.id = c.grupo_id
  left join lateral (select p.* from conversa_membros cm join perfis p on p.id = cm.usuario_id
                     where c.tipo = 'direta' and cm.conversa_id = c.id and cm.usuario_id <> auth.uid()
                       and not p.suspenso and p.exclusao_em is null and p.desativada_em is null limit 1) o on true
  left join lateral (select mm.* from mensagens mm where mm.conversa_id = c.id and (not mm.oculto or mm.autor = auth.uid()) order by mm.criado_em desc limit 1) m on true
  where eu.usuario_id = auth.uid() and public.mfa_ok()
    and (c.tipo = 'grupo' or (m.id is not null and o.id is not null and not public.bloqueio_entre(o.id)))
  order by coalesce(m.criado_em, c.ultima_em) desc;
$$;
create or replace function public.minhas_conversas()
returns table (id uuid, tipo text, grupo_id uuid, grupo_nome text, grupo_capa text, outro_id uuid, outro_nome text, outro_usuario text, outro_avatar text,
  ultima_texto text, ultima_midia text, ultima_autor uuid, ultima_em timestamptz, nao_lidas bigint)
language sql stable security definer set search_path = public as $$
  select v.id, v.tipo, v.grupo_id, v.grupo_nome, v.grupo_capa, v.outro_id, v.outro_nome, v.outro_usuario, v.outro_avatar,
    v.ultima_texto, v.ultima_midia, v.ultima_autor, v.ultima_em, v.nao_lidas from public.conversas_v07() v;
$$;
revoke all on function public.minhas_conversas(), public.conversas_v07() from public, anon;
grant execute on function public.minhas_conversas(), public.conversas_v07() to authenticated;

-- conta privada: as listas de seguidores e de quem ela segue só aparecem para quem pode ver o perfil.
-- Os números continuam aparecendo (como no perfil de qualquer rede), pela função contagem_seguidores.
drop policy if exists seg_ver on public.seguidores;
create policy seg_ver on public.seguidores for select to authenticated using (
  seguidor = auth.uid() or seguido = auth.uid() or (public.pode_ver_autor(seguido) and public.pode_ver_autor(seguidor)));
create or replace function public.contagem_seguidores(u uuid) returns table (seguidores bigint, seguindo bigint)
language sql stable security definer set search_path = public as $$
  select (select count(*) from seguidores s where s.seguido = u and public.conta_ativa(s.seguidor)),
         (select count(*) from seguidores s where s.seguidor = u and public.conta_ativa(s.seguido))
  where public.mfa_ok() and not public.me_bloqueou(u);
$$;
revoke all on function public.contagem_seguidores(uuid) from public, anon;
grant execute on function public.contagem_seguidores(uuid) to authenticated;

-- ============ ONDE VOCÊ ESTÁ CONECTADO ============
-- cada aparelho que entra se registra (pela sessão do login); dá para encerrar um aparelho ou todos os outros
create table if not exists public.sessoes (
  id uuid primary key,                          -- session_id do login (auth.sessions.id)
  usuario_id uuid not null references public.perfis(id) on delete cascade,
  aparelho text not null default '', navegador text not null default '', local text not null default '',
  criado_em timestamptz not null default now(), visto_em timestamptz not null default now(),
  check (char_length(aparelho) <= 80 and char_length(navegador) <= 80 and char_length(local) <= 120));
create index if not exists sessoes_usuario on public.sessoes (usuario_id, visto_em desc);
alter table public.sessoes enable row level security;
revoke all on public.sessoes from anon, authenticated;
grant select on public.sessoes to authenticated;
drop policy if exists ses_ver on public.sessoes;
create policy ses_ver on public.sessoes for select to authenticated using (usuario_id = auth.uid());
create or replace function public.sessao_atual() returns uuid
language sql stable set search_path = public as $$
  select nullif(nullif(current_setting('request.jwt.claims', true), '')::json->>'session_id', '')::uuid;
$$;
create or replace function public.registrar_sessao(p_aparelho text, p_navegador text, p_local text) returns void
language plpgsql security definer set search_path = public as $$
declare s uuid := public.sessao_atual();
begin
  if auth.uid() is null or s is null then return; end if;
  insert into sessoes (id, usuario_id, aparelho, navegador, local) values (s, auth.uid(), left(coalesce(p_aparelho, ''), 80), left(coalesce(p_navegador, ''), 80), left(coalesce(p_local, ''), 120))
    on conflict (id) do update set visto_em = now(), aparelho = excluded.aparelho, navegador = excluded.navegador, local = excluded.local
    where sessoes.usuario_id = auth.uid();
end $$;
create or replace function public.minhas_sessoes()
returns table (id uuid, aparelho text, navegador text, local text, criado_em timestamptz, visto_em timestamptz, atual boolean)
language plpgsql security definer set search_path = public as $$
begin
  -- tira da lista os aparelhos cuja sessão já acabou (saiu, expirou ou foi encerrada)
  delete from sessoes x where x.usuario_id = auth.uid() and not exists (select 1 from auth.sessions a where a.id = x.id);
  return query select x.id, x.aparelho, x.navegador, x.local, x.criado_em, x.visto_em, x.id = public.sessao_atual()
    from sessoes x where x.usuario_id = auth.uid() order by (x.id = public.sessao_atual()) desc, x.visto_em desc;
end $$;
create or replace function public.encerrar_sessao(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_id = public.sessao_atual() then raise exception 'Para sair deste aparelho, use Sair.'; end if;
  delete from auth.sessions where id = p_id and user_id = auth.uid();
  delete from sessoes where id = p_id and usuario_id = auth.uid();
end $$;
create or replace function public.encerrar_outras_sessoes() returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  delete from auth.sessions where user_id = auth.uid() and id is distinct from public.sessao_atual();
  delete from sessoes where usuario_id = auth.uid() and id is distinct from public.sessao_atual();
  get diagnostics n = row_count; return n;
end $$;
revoke all on function public.registrar_sessao(text, text, text), public.minhas_sessoes(), public.encerrar_sessao(uuid), public.encerrar_outras_sessoes() from public, anon;
grant execute on function public.registrar_sessao(text, text, text), public.minhas_sessoes(), public.encerrar_sessao(uuid), public.encerrar_outras_sessoes() to authenticated;

-- ============ VERIFICAÇÃO EM DUAS ETAPAS (app autenticador) ============
-- o cadastro do autenticador é do próprio Supabase Auth (MFA TOTP). Aqui: códigos de recuperação e a regra no banco.
do $$ declare t record; begin
  for t in select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
           where n.nspname = 'public' and c.relkind = 'r' and c.relrowsecurity loop
    execute format('drop policy if exists mfa_exigida on public.%I', t.relname);
    execute format('create policy mfa_exigida on public.%I as restrictive for all to authenticated using ((select public.mfa_ok())) with check ((select public.mfa_ok()))', t.relname);
  end loop;
end $$;
-- quem ligou as duas etapas e ainda não digitou o código (aal1) também não usa as funções do app (as que mexem em dados).
-- Acrescenta a conferência no começo de cada uma (só uma vez; rodar de novo não duplica).
do $$ declare f record; d text; begin
  for f in select p.oid from pg_proc p join pg_language l on l.oid = p.prolang
           where p.pronamespace = 'public'::regnamespace and l.lanname = 'plpgsql' and p.proname in (
             'conversa_direta_com', 'aceitar_termos', 'agendar_exclusao', 'cancelar_exclusao', 'decidir_revisao', 'definir_verificado', 'excluir_minha_conta',
             'lembrar_meus_encontros', 'moderar', 'pedir_conexao', 'responder_conexao', 'responder_pedido', 'apagar_solicitacao', 'responder_momento',
             'marcar_presenca', 'minhas_sessoes', 'encerrar_sessao', 'encerrar_outras_sessoes', 'registrar_sessao') loop
    d := pg_get_functiondef(f.oid);
    if position('mfa_ok' in d) = 0 then
      d := regexp_replace(d, '\mbegin\M', 'begin
  if not public.mfa_ok() then raise exception ''Digite o código da verificação em duas etapas.'' using errcode = ''42501''; end if;', 'i');
      execute d;
    end if;
  end loop;
end $$;
create table if not exists public.codigos_recuperacao (
  usuario_id uuid not null references public.perfis(id) on delete cascade,
  hash text not null, usado_em timestamptz, criado_em timestamptz not null default now(),
  primary key (usuario_id, hash));
alter table public.codigos_recuperacao enable row level security;
revoke all on public.codigos_recuperacao from anon, authenticated;
drop policy if exists mfa_exigida on public.codigos_recuperacao;
create policy mfa_exigida on public.codigos_recuperacao as restrictive for all to authenticated using ((select public.mfa_ok())) with check ((select public.mfa_ok()));
-- 8 códigos novos (os antigos deixam de valer). Só com o código do app digitado (aal2).
create or replace function public.gerar_codigos_recuperacao() returns text[]
language plpgsql security definer set search_path = public, extensions as $$
declare cods text[] := '{}'; c text; i int;
begin
  if auth.uid() is null then raise exception 'não autenticado'; end if;
  if public.nivel_login() <> 'aal2' then raise exception 'Digite o código do app autenticador primeiro.' using errcode = '42501'; end if;
  delete from codigos_recuperacao where usuario_id = auth.uid();
  for i in 1..8 loop
    c := upper(substr(encode(gen_random_bytes(6), 'hex'), 1, 5) || '-' || substr(encode(gen_random_bytes(6), 'hex'), 1, 5));
    cods := cods || c;
    insert into codigos_recuperacao (usuario_id, hash) values (auth.uid(), encode(digest(c, 'sha256'), 'hex'));
  end loop;
  return cods;
end $$;
create or replace function public.codigos_restantes() returns int
language sql stable security definer set search_path = public as $$
  select count(*)::int from codigos_recuperacao where usuario_id = auth.uid() and usado_em is null and public.mfa_ok();
$$;
-- perdeu o celular? um código de recuperação desliga as duas etapas (cada código vale uma vez)
create or replace function public.usar_codigo_recuperacao(codigo text) returns boolean
language plpgsql security definer set search_path = public, extensions as $$
declare h text := encode(digest(upper(trim(coalesce(codigo, ''))), 'sha256'), 'hex');
begin
  if auth.uid() is null then raise exception 'não autenticado'; end if;
  update codigos_recuperacao set usado_em = now() where usuario_id = auth.uid() and hash = h and usado_em is null;
  if not found then return false; end if;
  delete from auth.mfa_factors where user_id = auth.uid();
  return true;
end $$;
revoke all on function public.gerar_codigos_recuperacao(), public.codigos_restantes(), public.usar_codigo_recuperacao(text) from public, anon;
grant execute on function public.gerar_codigos_recuperacao(), public.codigos_restantes(), public.usar_codigo_recuperacao(text) to authenticated;

-- ============ BAIXAR SEUS DADOS (LGPD) ============
create or replace function public.exportar_meus_dados() returns jsonb
language sql stable security definer set search_path = public as $$
  select case when not public.mfa_ok() or auth.uid() is null then null else jsonb_build_object(
    'gerado_em', now(),
    'perfil', (select to_jsonb(p) from perfis p where p.id = auth.uid()),
    'dados_privados', (select to_jsonb(x) - 'id' from perfis_privados x where x.id = auth.uid()),
    'posts', coalesce((select jsonb_agg(to_jsonb(p) order by p.criado_em) from posts p where p.autor = auth.uid()), '[]'),
    'comentarios', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'post_id', c.post_id, 'texto', c.texto, 'criado_em', c.criado_em) order by c.criado_em) from comentarios c where c.autor = auth.uid()), '[]'),
    'curtidas', coalesce((select jsonb_agg(jsonb_build_object('post_id', c.post_id, 'criado_em', c.criado_em)) from curtidas c where c.usuario_id = auth.uid()), '[]'),
    'salvos', coalesce((select jsonb_agg(s.post_id) from salvos s where s.usuario_id = auth.uid()), '[]'),
    'momentos', coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'midia_tipo', k.midia_tipo, 'midia_path', k.midia_path, 'legenda', k.legenda, 'criado_em', k.criado_em) order by k.criado_em) from claroes k where k.autor = auth.uid()), '[]'),
    'seguindo', coalesce((select jsonb_agg(p.usuario) from seguidores s join perfis p on p.id = s.seguido where s.seguidor = auth.uid()), '[]'),
    'seguidores', coalesce((select jsonb_agg(p.usuario) from seguidores s join perfis p on p.id = s.seguidor where s.seguido = auth.uid()), '[]'),
    'conversas', coalesce((select jsonb_agg(jsonb_build_object('conversa_id', cm.conversa_id,
        'mensagens', coalesce((select jsonb_agg(jsonb_build_object('autor', (select usuario from perfis where id = m.autor), 'texto', m.texto, 'midia_tipo', m.midia_tipo, 'midia_path', m.midia_path, 'criado_em', m.criado_em) order by m.criado_em)
          from mensagens m where m.conversa_id = cm.conversa_id), '[]')))
      from conversa_membros cm where cm.usuario_id = auth.uid()), '[]'),
    'sessoes', coalesce((select jsonb_agg(jsonb_build_object('aparelho', s.aparelho, 'navegador', s.navegador, 'local', s.local, 'visto_em', s.visto_em)) from sessoes s where s.usuario_id = auth.uid()), '[]')) end;
$$;
revoke all on function public.exportar_meus_dados() from public, anon;
grant execute on function public.exportar_meus_dados() to authenticated;

-- versão do banco (conferir de fora, só leitura, com a chave pública)
create or replace function public.versao_banco() returns int language sql immutable as $$ select 10 $$;
revoke all on function public.versao_banco() from public;
grant execute on function public.versao_banco() to anon, authenticated;
