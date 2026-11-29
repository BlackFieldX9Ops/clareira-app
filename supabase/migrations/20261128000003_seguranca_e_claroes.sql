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
