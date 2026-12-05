-- Clareira v0.7 · parte 1 de 3: ajudantes, desativar a conta, palavras ocultas e menções (rode esta primeiro)
-- Gerado de supabase/migrations/20261205000010_seguranca_privacidade_v07.sql (não edite à mão). Pode rodar de novo sem problema.
-- Precisa do banco da v0.6.2 (parte-8-feed-para-voce.sql) já instalado.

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
