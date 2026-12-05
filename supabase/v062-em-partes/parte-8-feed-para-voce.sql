-- Clareira v0.6.2 · parte 8 (cópia da migração 9). Cole tudo no SQL Editor e clique em Run.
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
