-- Clareira v0.7 · parte 2 de 3: Momentos (responder e esconder), solicitações de mensagem, Visto e online
-- Gerado de supabase/migrations/20261205000010_seguranca_privacidade_v07.sql (não edite à mão). Pode rodar de novo sem problema.
-- Rode depois da parte 1.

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
