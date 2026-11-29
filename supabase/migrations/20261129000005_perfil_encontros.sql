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
