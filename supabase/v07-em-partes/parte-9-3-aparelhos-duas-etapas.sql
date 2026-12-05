-- Clareira v0.7 · parte 3 de 3: onde você está conectado, verificação em duas etapas, baixar seus dados e versão 10 (rode por último)
-- Gerado de supabase/migrations/20261205000010_seguranca_privacidade_v07.sql (não edite à mão). Pode rodar de novo sem problema.
-- Rode depois da parte 2.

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
