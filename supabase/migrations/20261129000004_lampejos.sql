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
