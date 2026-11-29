-- Clareira v0.5 · parte 6 de 6: nome da música dos Clarões (migração 7)
-- Gerado de supabase/migrations/20261129000006_cidades_enquetes.sql (não edite à mão). Pode rodar de novo sem problema.

-- ============ Clareira v0.5 — migração 7: nome da música dos Clarões (e dos destaques) em coluna própria ============
-- Idempotente. Só acrescenta: o app publicado continua funcionando (ele guardava o nome da música no fim da legenda).
-- O som já vai misturado no vídeo do Clarão; aqui fica só o nome que aparece no selo "♫" e o ponto de início do trecho.
alter table public.claroes add column if not exists musica text;
alter table public.claroes add column if not exists musica_inicio numeric(7,2);
alter table public.destaque_itens add column if not exists musica text;
alter table public.destaque_itens add column if not exists musica_inicio numeric(7,2);

do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'claroes_musica_ck') then
    alter table public.claroes add constraint claroes_musica_ck check ((musica is null or char_length(musica) between 1 and 60) and (musica_inicio is null or musica_inicio between 0 and 36000));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'destaque_itens_musica_ck') then
    alter table public.destaque_itens add constraint destaque_itens_musica_ck check ((musica is null or char_length(musica) between 1 and 60) and (musica_inicio is null or musica_inicio between 0 and 36000));
  end if;
end $$;

-- quem posta pode mandar o nome da música junto (só as colunas liberadas)
grant insert (midia_tipo, midia_path, legenda, musica, musica_inicio) on public.claroes to authenticated;

-- destacar um Clarão leva a música junto
create or replace function public.destacar_clarao(p_clarao uuid, p_destaque uuid default null, p_titulo text default null) returns uuid
language plpgsql security invoker set search_path = public as $$
declare c claroes; d uuid := p_destaque;
begin
  select * into c from claroes where id = p_clarao and autor = auth.uid();
  if c.id is null then raise exception 'Só dá para destacar os seus Clarões.' using errcode = '42501'; end if;
  if d is null then insert into destaques (autor, titulo) values (auth.uid(), coalesce(nullif(trim(p_titulo), ''), 'Destaques')) returning id into d; end if;
  insert into destaque_itens (destaque_id, autor, midia_tipo, midia_path, legenda, musica, musica_inicio) values (d, auth.uid(), c.midia_tipo, c.midia_path, c.legenda, c.musica, c.musica_inicio);
  return d;
end $$;
revoke all on function public.destacar_clarao(uuid, uuid, text) from public, anon;
grant execute on function public.destacar_clarao(uuid, uuid, text) to authenticated;
