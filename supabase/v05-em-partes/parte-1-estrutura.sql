-- Clareira v0.5 · parte 1 de 6: tabelas, permissões e funções novas (rode esta primeiro)
-- Gerado de supabase/migrations/20261129000006_cidades_enquetes.sql (não edite à mão). Pode rodar de novo sem problema.
-- Precisa do banco da v0.4 (migrações 1 a 5) já instalado.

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
