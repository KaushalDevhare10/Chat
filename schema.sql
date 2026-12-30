-- Run once in Supabase: SQL Editor > New query > paste > Run
create table profiles (
  id uuid primary key references auth.users on delete cascade,
  username text unique not null
);
create table messages (
  id bigint generated always as identity primary key,
  sender uuid not null references profiles on delete cascade,
  recipient uuid not null references profiles on delete cascade,
  body text,
  file_path text,
  file_name text,
  created_at timestamptz not null default now()
);
alter table profiles enable row level security;
alter table messages enable row level security;

create policy "logged in users see profiles" on profiles
  for select to authenticated using (true);
create policy "only the two people read" on messages
  for select to authenticated using (auth.uid() in (sender, recipient));
create policy "send as yourself" on messages
  for insert to authenticated with check (
    auth.uid() = sender and (file_path is null or file_path like sender::text || '/' || recipient::text || '/%'));

create function new_profile() returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into profiles values (new.id, new.raw_user_meta_data->>'username');
  return new;
end $$;
create trigger on_signup after insert on auth.users for each row execute function new_profile();

insert into storage.buckets (id, name, public) values ('files', 'files', false);
create policy "upload to own folder" on storage.objects
  for insert to authenticated with check (bucket_id = 'files' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "sender or recipient opens" on storage.objects
  for select to authenticated using (bucket_id = 'files' and auth.uid()::text in ((storage.foldername(name))[1], (storage.foldername(name))[2]));

alter publication supabase_realtime add table messages;
