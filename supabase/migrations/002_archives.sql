-- Puts the roles in order, and creates the archives: SGA's shared files and links.


-- ===== Order of the roles =====

-- A higher number is a higher role.
alter table public.roles add column rank integer unique;

update public.roles set rank = 1 where name = 'Applicant';
update public.roles set rank = 2 where name = 'General Member';
update public.roles set rank = 3 where name = 'Class Officer';
update public.roles set rank = 4 where name = 'Executive Officer';
update public.roles set rank = 5 where name = 'Admin';

alter table public.roles alter column rank set not null;

-- True if the person asking is active and has this role or a higher one.
-- "security definer" lets it read the members table for the access rules below.
create function public.has_role_or_higher(role_name text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1
    from public.members
    join public.roles as own_role on own_role.name = members.role
    join public.roles as needed_role on needed_role.name = role_name
    where members.id = auth.uid()
      and members.status = 'active'
      and own_role.rank >= needed_role.rank
  );
$$;


-- ===== Archive items =====

create table public.archive_items (
  id uuid primary key default gen_random_uuid(),
  -- '\S' means at least one character that is not a space.
  title text not null check (title ~ '\S'),
  description text not null default '',
  category text not null check (category ~ '\S'),
  tags text[] not null default '{}',
  -- Such as 2025/Minutes.
  folder text not null check (folder ~ '\S'),
  lowest_role text not null references public.roles (name),
  -- Where the file is in storage. "unique" stops two items from sharing a file,
  -- because deleting one item would break the other.
  file_path text unique,
  link text check (link ~ '^https://\S+$'),
  -- Does not reference the members table, so an item stays in the archives after
  -- the person who added it deletes their account.
  added_by uuid not null default auth.uid(),
  added_at timestamptz not null default now(),

  constraint file_or_link_but_not_both check (num_nonnulls(file_path, link) = 1),
  -- Stops an item from pointing at someone else's file.
  constraint file_is_in_own_folder check (starts_with(file_path, added_by::text || '/'))
);

-- Members cannot read each other's rows, so this gives the page one name.
-- The website asks for it like a column: select("*, added_by_name")
create function public.added_by_name(item public.archive_items)
returns text
language sql stable security definer set search_path = ''
as $$
  select members.full_name
  from public.members
  where members.id = item.added_by
    and public.has_permission('view_archives');
$$;


-- ===== Access rules for items =====

alter table public.archive_items enable row level security;

-- Remove the full access that Supabase may give, then allow only what is needed.
revoke all on public.archive_items from anon, authenticated;

-- added_by and added_at are left out, so nobody can fake who added an item.
grant select, delete on public.archive_items to authenticated;
grant insert (title, description, category, tags, folder, lowest_role, file_path, link)
  on public.archive_items to authenticated;
grant update (title, description, category, tags, folder, lowest_role, file_path, link)
  on public.archive_items to authenticated;

create policy "Members read items at or below their role"
on public.archive_items for select to authenticated
using (
  (select public.has_permission('view_archives'))
  and public.has_role_or_higher(lowest_role)
);

create policy "Members add items at or below their role"
on public.archive_items for insert to authenticated
with check (
  (select public.has_permission('upload_archives'))
  and public.has_role_or_higher(lowest_role)
);

-- "using" decides which items can be edited. "with check" decides what they can
-- be changed to. Both check the role, or a member could lower the role on their
-- own item after an admin raised it.
create policy "Members edit their own items and admins edit all"
on public.archive_items for update to authenticated
using (
  (select public.has_permission('upload_archives'))
  and public.has_role_or_higher(lowest_role)
  and (added_by = (select auth.uid()) or (select public.is_admin()))
)
with check (public.has_role_or_higher(lowest_role));

create policy "Members delete their own items and admins delete all"
on public.archive_items for delete to authenticated
using (
  (select public.has_permission('upload_archives'))
  and public.has_role_or_higher(lowest_role)
  and (added_by = (select auth.uid()) or (select public.is_admin()))
);


-- ===== File storage =====

-- "public = false" means a file only opens with a private link. The size limit
-- is 20 MB, written in bytes.
insert into storage.buckets (id, name, public, file_size_limit)
values ('archives', 'archives', false, 20971520);

-- A file follows the rule of its item. A file with no item, such as one that is
-- still being saved, can only be seen by the person whose folder it is in.
-- "security definer" lets this find items that are above the member's role.
create function public.can_see_archive_file(path text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select public.has_permission('view_archives') and coalesce(
    (select public.has_role_or_higher(lowest_role)
     from public.archive_items where file_path = path),
    starts_with(path, auth.uid()::text || '/') or public.is_admin()
  );
$$;

create policy "Members open archive files they can see"
on storage.objects for select to authenticated
using (bucket_id = 'archives' and public.can_see_archive_file(name));

-- Admins may use every folder, so they can replace the file of any item.
create policy "Members upload archive files to their own folder"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'archives'
  and (select public.has_permission('upload_archives'))
  and (starts_with(name, (select auth.uid())::text || '/') or (select public.is_admin()))
);

create policy "Members delete archive files in their own folder"
on storage.objects for delete to authenticated
using (
  bucket_id = 'archives'
  and (select public.has_permission('upload_archives'))
  and public.can_see_archive_file(name)
  and (starts_with(name, (select auth.uid())::text || '/') or (select public.is_admin()))
);

-- There is no update rule, so nobody can move a file or write over one.


-- ===== Who can call the functions =====

revoke execute on function public.has_role_or_higher(text) from public, anon;
revoke execute on function public.added_by_name(public.archive_items) from public, anon;
revoke execute on function public.can_see_archive_file(text) from public, anon;

grant execute on function public.has_role_or_higher(text) to authenticated;
grant execute on function public.added_by_name(public.archive_items) to authenticated;
grant execute on function public.can_see_archive_file(text) to authenticated;
