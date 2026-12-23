-- Creates what the Edit Site page changes: announcements, site settings, the
-- constitution file, and the newsletter list.
--
-- The edit_site permission comes from 001_members_and_roles.sql. Only the Admin
-- role has it.


-- ===== Announcements =====

create table public.announcements (
  id uuid primary key default gen_random_uuid(),
  -- '\S' means at least one character that is not a space.
  title text not null check (title ~ '\S'),
  body text not null check (body ~ '\S'),
  -- False means hidden: only admins can read it.
  is_published boolean not null default false,
  -- Does not reference the members table, so an announcement stays after the
  -- person who wrote it deletes their account.
  added_by uuid not null default auth.uid(),
  added_at timestamptz not null default now(),
  -- Empty until the first time it is published.
  published_at timestamptz
);

-- Saves the date by itself, so nobody can fake it. Hiding an announcement and
-- publishing it again keeps the first date.
create function public.set_published_date()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if new.is_published and new.published_at is null then
    new.published_at := now();
  end if;
  return new;
end;
$$;

create trigger set_published_date
before insert or update on public.announcements
for each row execute function public.set_published_date();

-- Members cannot read each other's rows, so this gives the page one name.
-- The website asks for it like a column: select("*, added_by_name")
create function public.added_by_name(announcement public.announcements)
returns text
language sql stable security definer set search_path = ''
as $$
  select members.full_name
  from public.members
  where members.id = announcement.added_by
    and public.has_permission('edit_site');
$$;


-- ===== Site settings =====

-- This table always has exactly one row. An empty setting is '', which means the
-- website leaves that part out.
create table public.site_settings (
  id integer primary key default 1 check (id = 1),
  signup_is_open boolean not null default true,
  about_text text not null default '',
  -- The name of the file in storage, or empty if there is no constitution yet.
  constitution_path text
    check (constitution_path ~ '^constitution-[0-9]+\.(pdf|doc|docx)$'),
  -- Only the kind of link that Google makes for showing a calendar on a website.
  calendar_url text not null default ''
    check (calendar_url ~ '^(https://calendar\.google\.com/calendar/embed\?\S+)?$'),
  contact_email text not null default ''
    check (contact_email ~ '^([^\s@]+@[^\s@]+\.[^\s@]+)?$'),
  address text not null default '',
  instagram_url text not null default '' check (instagram_url ~ '^(https://\S+)?$'),
  facebook_url text not null default '' check (facebook_url ~ '^(https://\S+)?$'),
  youtube_url text not null default '' check (youtube_url ~ '^(https://\S+)?$')
);

insert into public.site_settings default values;


-- ===== Turning sign-ups off =====

-- Runs before every new login account. Hiding the form on the Join page is not
-- enough, because anyone can ask Supabase for an account without our page.
-- "security definer" lets Supabase's login service read the setting.
create function public.check_signup_is_open()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if not (select signup_is_open from public.site_settings) then
    raise exception 'Sign-ups are closed.' using errcode = '42501';
  end if;
  return new;
end;
$$;

create trigger check_signup_is_open
before insert on auth.users
for each row execute function public.check_signup_is_open();


-- ===== Newsletter list =====

create table public.newsletter_emails (
  -- Lowercase, so the same address cannot be on the list twice.
  email text primary key check (
    email ~ '^[^\s@]+@[^\s@]+\.[^\s@]+$'
    and email = lower(email)
    and length(email) <= 254
  ),
  added_at timestamptz not null default now()
);

-- Visitors join with this function instead of adding a row themselves. An address
-- that is already on the list gets the same answer as a new one, so nobody can use
-- the form to find out who is on it.
-- "security definer" lets it add to a table that visitors cannot use.
create function public.join_newsletter(new_email text)
returns void
language sql security definer set search_path = ''
as $$
  insert into public.newsletter_emails (email)
  values (lower(trim(new_email)))
  on conflict do nothing;
$$;


-- ===== Officers on the About page =====

-- Everyone can see this, so it only gives names and positions. A position group
-- that is not in the list goes last, so a new group still shows.
-- "security definer" lets it read the members table for visitors.
create function public.public_officers()
returns table (full_name text, member_position text, group_name text)
language sql stable security definer set search_path = ''
as $$
  select members.full_name, positions.title, positions.group_name
  from public.members
  join public.positions on positions.title = members.position
  where members.status = 'active'
  order by
    array_position(
      array['Executive', 'Senior', 'Junior', 'Sophomore', 'Freshman'], positions.group_name
    ),
    positions.group_name, positions.sort_order, members.full_name;
$$;


-- ===== Access rules =====

alter table public.announcements enable row level security;
alter table public.site_settings enable row level security;
alter table public.newsletter_emails enable row level security;

-- Remove the full access that Supabase may give, then allow only what is needed.
revoke all on public.announcements, public.site_settings, public.newsletter_emails
  from anon, authenticated;

-- added_by is left out for visitors, because it is a member's id.
grant select (id, title, body, is_published, published_at) on public.announcements to anon;
grant select, delete on public.announcements to authenticated;
-- The writer and the dates are left out, so nobody can fake them.
grant insert (title, body, is_published), update (title, body, is_published)
  on public.announcements to authenticated;

-- Nobody can add or delete a row, because there must always be exactly one.
grant select on public.site_settings to anon, authenticated;
grant update (
  signup_is_open, about_text, constitution_path, calendar_url, contact_email,
  address, instagram_url, facebook_url, youtube_url
) on public.site_settings to authenticated;

grant select, delete on public.newsletter_emails to authenticated;

create policy "Everyone reads published announcements"
on public.announcements for select to anon, authenticated
using (is_published);

create policy "People with edit_site read hidden announcements"
on public.announcements for select to authenticated
using ((select public.has_permission('edit_site')));

create policy "People with edit_site add announcements"
on public.announcements for insert to authenticated
with check ((select public.has_permission('edit_site')));

create policy "People with edit_site edit announcements"
on public.announcements for update to authenticated
using ((select public.has_permission('edit_site')))
with check ((select public.has_permission('edit_site')));

create policy "People with edit_site delete announcements"
on public.announcements for delete to authenticated
using ((select public.has_permission('edit_site')));

create policy "Everyone reads the site settings"
on public.site_settings for select to anon, authenticated
using (true);

create policy "People with edit_site change the site settings"
on public.site_settings for update to authenticated
using ((select public.has_permission('edit_site')))
with check ((select public.has_permission('edit_site')));

create policy "People with edit_site read the newsletter list"
on public.newsletter_emails for select to authenticated
using ((select public.has_permission('edit_site')));

create policy "People with edit_site delete newsletter emails"
on public.newsletter_emails for delete to authenticated
using ((select public.has_permission('edit_site')));


-- ===== Constitution file =====

-- "public = true" means anyone with the address can open a file, because visitors
-- read the constitution. The size limit is 10 MB, written in bytes. The three
-- types are PDF, old Word files, and new Word files.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('constitution', 'constitution', true, 10485760, array[
  'application/pdf',
  'application/msword',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
]);

create policy "People with edit_site upload the constitution"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'constitution'
  and (select public.has_permission('edit_site'))
  and name ~ '^constitution-[0-9]+\.(pdf|doc|docx)$'
);

-- Supabase must be able to find a file before it can delete it.
create policy "People with edit_site find constitution files"
on storage.objects for select to authenticated
using (bucket_id = 'constitution' and (select public.has_permission('edit_site')));

create policy "People with edit_site delete constitution files"
on storage.objects for delete to authenticated
using (bucket_id = 'constitution' and (select public.has_permission('edit_site')));


-- ===== Who can call the functions =====

revoke execute on function public.set_published_date() from public, anon, authenticated;
revoke execute on function public.check_signup_is_open() from public, anon, authenticated;
revoke execute on function public.added_by_name(public.announcements) from public, anon;
revoke execute on function public.join_newsletter(text) from public;
revoke execute on function public.public_officers() from public;

grant execute on function public.added_by_name(public.announcements) to authenticated;
grant execute on function public.join_newsletter(text) to anon, authenticated;
grant execute on function public.public_officers() to anon, authenticated;
