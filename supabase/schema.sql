-- =====================================================================
-- Supabase Schema & Row Level Security (RLS) for acharyaprem.com.np
-- Run this in Supabase Dashboard -> SQL Editor (or via Supabase CLI/MCP)
-- Safe to re-run (idempotent where possible).
-- =====================================================================

-- 1. PROFILES TABLE (authoritative source of user roles; NEVER trust user_metadata.role)
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  full_name text not null default '',
  role text not null default 'guest' check (role in ('guest', 'admin')),
  created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

-- Helper: check if the currently signed-in user is an admin
create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.profiles
    where id = (select auth.uid())
      and role = 'admin'
  );
$$;

revoke execute on function public.is_admin() from public, anon;
grant execute on function public.is_admin() to authenticated;

-- Automatically create a guest profile when a new user signs up
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name, role)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'full_name', ''),
    'guest'
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

revoke execute on function public.handle_new_user() from public, anon, authenticated;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- Backfill profiles for any existing auth.users rows
insert into public.profiles (id, full_name, role)
select
  u.id,
  coalesce(u.raw_user_meta_data ->> 'full_name', ''),
  'guest'
from auth.users u
on conflict (id) do nothing;

-- Profiles RLS: users can read only their own profile; admins can read all.
-- Role updates are intentionally NOT allowed from client JWTs.
drop policy if exists "profiles_select_own_or_admin" on public.profiles;
create policy "profiles_select_own_or_admin"
  on public.profiles for select
  to authenticated
  using (id = auth.uid() or public.is_admin());

drop policy if exists "profiles_update_name_own" on public.profiles;
create policy "profiles_update_name_own"
  on public.profiles for update
  to authenticated
  using (id = auth.uid())
  with check (
    id = auth.uid()
    and role = (select p.role from public.profiles p where p.id = auth.uid())
  );

-- 2. PROJECTS TABLE (public read, admin write)
create table if not exists public.projects (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(trim(title)) between 1 and 200),
  description text not null default '' check (char_length(description) <= 2000),
  tags text[] not null default '{}',
  link text check (link is null or link = '' or link ~* '^https?://'),
  created_at timestamptz not null default now()
);

alter table public.projects enable row level security;

drop policy if exists "projects_select_public" on public.projects;
create policy "projects_select_public"
  on public.projects for select
  to anon, authenticated
  using (true);

drop policy if exists "projects_insert_admin" on public.projects;
create policy "projects_insert_admin"
  on public.projects for insert
  to authenticated
  with check (public.is_admin());

drop policy if exists "projects_update_admin" on public.projects;
create policy "projects_update_admin"
  on public.projects for update
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

drop policy if exists "projects_delete_admin" on public.projects;
create policy "projects_delete_admin"
  on public.projects for delete
  to authenticated
  using (public.is_admin());

-- 3. RESEARCH PAPERS TABLE (authenticated read only, admin write)
create table if not exists public.research_papers (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(trim(title)) between 1 and 250),
  file_url text check (file_url is null or file_url ~* '^https?://'),
  storage_path text,
  created_at timestamptz not null default now()
);

alter table public.research_papers
  add column if not exists storage_path text;

alter table public.research_papers
  alter column file_url drop not null;

alter table public.research_papers enable row level security;

drop policy if exists "research_papers_select_public" on public.research_papers;
drop policy if exists "research_papers_select_auth" on public.research_papers;
create policy "research_papers_select_auth"
  on public.research_papers for select
  to authenticated
  using (true);

drop policy if exists "research_papers_insert_admin" on public.research_papers;
create policy "research_papers_insert_admin"
  on public.research_papers for insert
  to authenticated
  with check (public.is_admin());

drop policy if exists "research_papers_update_admin" on public.research_papers;
create policy "research_papers_update_admin"
  on public.research_papers for update
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

drop policy if exists "research_papers_delete_admin" on public.research_papers;
create policy "research_papers_delete_admin"
  on public.research_papers for delete
  to authenticated
  using (public.is_admin());

-- 4. PEER MESSAGES TABLE (authenticated users send; admin reads/deletes)
create table if not exists public.peer_messages (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users (id) on delete set null default auth.uid(),
  sender_email text not null check (char_length(trim(sender_email)) between 3 and 254),
  message text not null check (char_length(trim(message)) between 1 and 3000),
  created_at timestamptz not null default now()
);

alter table public.peer_messages
  add column if not exists user_id uuid references auth.users (id) on delete set null default auth.uid();

alter table public.peer_messages enable row level security;

drop policy if exists "peer_messages_insert_auth" on public.peer_messages;
create policy "peer_messages_insert_auth"
  on public.peer_messages for insert
  to authenticated
  with check (
    user_id = auth.uid()
    and lower(sender_email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );

drop policy if exists "peer_messages_select_admin_or_own" on public.peer_messages;
create policy "peer_messages_select_admin_or_own"
  on public.peer_messages for select
  to authenticated
  using (public.is_admin() or user_id = auth.uid());

drop policy if exists "peer_messages_delete_admin" on public.peer_messages;
create policy "peer_messages_delete_admin"
  on public.peer_messages for delete
  to authenticated
  using (public.is_admin());

-- 5. WEBSITE FEEDBACK TABLE (public insert from index.html; admin reads/deletes)
create table if not exists public.feedback (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(trim(name)) between 1 and 150),
  email text not null check (char_length(trim(email)) between 3 and 254),
  message text not null check (char_length(trim(message)) between 1 and 3000),
  created_at timestamptz not null default now()
);

alter table public.feedback enable row level security;

drop policy if exists "feedback_insert_public" on public.feedback;
create policy "feedback_insert_public"
  on public.feedback for insert
  to anon, authenticated
  with check (
    char_length(trim(name)) between 1 and 150
    and char_length(trim(coalesce(email, ''))) between 3 and 254
    and trim(coalesce(email, '')) ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$'
    and char_length(trim(coalesce(message, ''))) between 1 and 3000
  );

-- Defense-in-depth: revoke unneeded table-level privileges from anon
revoke select, update, delete on public.feedback from anon;
revoke select, insert, update, delete on public.peer_messages from anon;
revoke select, insert, update, delete on public.profiles from anon;
revoke insert, update, delete on public.projects from anon;
revoke select, insert, update, delete on public.research_papers from anon;

drop policy if exists "feedback_select_admin" on public.feedback;
create policy "feedback_select_admin"
  on public.feedback for select
  to authenticated
  using (public.is_admin());

drop policy if exists "feedback_delete_admin" on public.feedback;
create policy "feedback_delete_admin"
  on public.feedback for delete
  to authenticated
  using (public.is_admin());

-- 6. STORAGE BUCKET FOR RESEARCH PAPERS (Private bucket: signed URLs for authenticated users only; PDFs only, 25 MB limit)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('research_papers', 'research_papers', false, 26214400, array['application/pdf'])
on conflict (id) do update
set public = false,
    file_size_limit = 26214400,
    allowed_mime_types = array['application/pdf'];

drop policy if exists "research_papers_bucket_read" on storage.objects;
create policy "research_papers_bucket_read"
  on storage.objects for select
  to authenticated
  using (bucket_id = 'research_papers');

drop policy if exists "research_papers_bucket_insert_admin" on storage.objects;
create policy "research_papers_bucket_insert_admin"
  on storage.objects for insert
  to authenticated
  with check (bucket_id = 'research_papers' and public.is_admin());

drop policy if exists "research_papers_bucket_delete_admin" on storage.objects;
create policy "research_papers_bucket_delete_admin"
  on storage.objects for delete
  to authenticated
  using (bucket_id = 'research_papers' and public.is_admin());

-- =====================================================================
-- AFTER CREATING YOUR ACCOUNT ON cyber_login_toggle.html, PROMOTE IT:
--
--   update public.profiles
--   set role = 'admin'
--   where id = (
--     select id from auth.users where email = 'iampremacharya@gmail.com'
--   );
--
-- (Replace email if your admin account uses a different address.)
-- =====================================================================
