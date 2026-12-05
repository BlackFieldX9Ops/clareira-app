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
