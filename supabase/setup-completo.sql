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
