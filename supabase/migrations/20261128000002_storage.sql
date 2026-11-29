-- Clareira · migração 2: arquivos (fotos, vídeos e áudios) no Supabase Storage
-- avatares e posts: leitura pública (link difícil de adivinhar); cada pessoa só grava na própria pasta (<id>/...)
-- mensagens: privado; só participantes da conversa leem e enviam (pasta <conversa_id>/...)

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('avatares', 'avatares', true, 5242880, array['image/jpeg', 'image/png', 'image/webp']),
  ('posts', 'posts', true, 52428800, array['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'video/mp4', 'video/webm', 'video/quicktime', 'audio/webm', 'audio/ogg', 'audio/mpeg', 'audio/mp4', 'audio/aac', 'audio/wav']),
  ('mensagens', 'mensagens', false, 26214400, array['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'video/mp4', 'video/webm', 'video/quicktime', 'audio/webm', 'audio/ogg', 'audio/mpeg', 'audio/mp4', 'audio/aac', 'audio/wav'])
on conflict (id) do nothing;

drop policy if exists "avatar: dono grava" on storage.objects;
create policy "avatar: dono grava" on storage.objects for insert to authenticated
  with check (bucket_id = 'avatares' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "avatar: dono troca" on storage.objects;
create policy "avatar: dono troca" on storage.objects for update to authenticated
  using (bucket_id = 'avatares' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "avatar: dono apaga" on storage.objects;
create policy "avatar: dono apaga" on storage.objects for delete to authenticated
  using (bucket_id = 'avatares' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "post: dono grava" on storage.objects;
create policy "post: dono grava" on storage.objects for insert to authenticated
  with check (bucket_id = 'posts' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "post: dono apaga" on storage.objects;
create policy "post: dono apaga" on storage.objects for delete to authenticated
  using (bucket_id = 'posts' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "mensagem: participante lê" on storage.objects;
create policy "mensagem: participante lê" on storage.objects for select to authenticated
  using (bucket_id = 'mensagens' and public.eh_membro_conversa(((storage.foldername(name))[1])::uuid));
drop policy if exists "mensagem: participante envia" on storage.objects;
create policy "mensagem: participante envia" on storage.objects for insert to authenticated
  with check (bucket_id = 'mensagens' and public.eh_membro_conversa(((storage.foldername(name))[1])::uuid));
