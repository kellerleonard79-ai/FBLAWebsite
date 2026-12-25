-- Creates the members and roles tables and their access rules.
--
-- MAKING THE FIRST ADMIN
-- Nobody becomes an admin by signing up, so the first one is set by hand:
--   1. Sign up on the website like any other member.
--   2. Open the Supabase dashboard, then the SQL Editor.
--   3. Run this with your own student number:
--        update public.members set role = 'Admin', status = 'active'
--        where student_number = '000000';
--   4. For the adviser's account only, also run:
--        update public.members set is_adviser = true
--        where student_number = '000000';
-- After that, admins can approve everyone else on the website.


-- ===== Tables =====

-- A list that may only contain these 15 names. Roles and positions both use it.
-- view_voter_list is left out on purpose, so no role or position can give it.
-- view_elections is not used yet. Some roles have it, but nothing checks it.
create domain public.permission_list as text[] check (value <@ array[
  'view_directory', 'edit_directory',
  'view_meetings', 'create_meetings', 'edit_agendas',
  'view_bookkeeping', 'manage_bookkeeping',
  'view_archives', 'upload_archives',
  'view_elections', 'manage_elections',
  'edit_site', 'manage_roles', 'manage_committees', 'assign_tasks'
]);

create table public.roles (
  name text primary key,
  permissions public.permission_list not null
);

-- "group" and "order" are reserved words in SQL, so the columns have longer names.
create table public.positions (
  title text primary key,
  group_name text not null,
  sort_order integer not null,
  role text not null references public.roles (name),
  -- Permissions this position has on top of the ones from its role.
  extra_permissions public.permission_list not null default '{}'
);

create table public.members (
  -- Same id as the login account, so deleting the account deletes the member.
  id uuid primary key references auth.users (id) on delete cascade,
  student_number text not null unique check (student_number ~ '^[0-9]+$'),
  full_name text not null,
  email text not null,
  -- Empty for the adviser, who is not in a grade.
  grade integer check (grade between 9 and 12),
  position text references public.positions (title),
  role text not null default 'General Member' references public.roles (name),
  dues_paid boolean not null default false,
  status text not null default 'pending' check (status in ('pending', 'active')),
  -- Gives view_voter_list and manage_bookkeeping. The website can never change
  -- this column.
  is_adviser boolean not null default false
);


-- ===== Starting roles and positions =====

insert into public.roles (name, permissions) values
  ('Applicant', '{}'),
  ('General Member', array[
    'view_directory', 'view_meetings', 'view_archives', 'upload_archives'
  ]),
  ('Class Officer', array[
    'view_directory', 'view_meetings', 'view_archives', 'upload_archives',
    'create_meetings', 'edit_agendas', 'assign_tasks', 'manage_committees'
  ]),
  ('Executive Officer', array[
    'view_directory', 'view_meetings', 'view_archives', 'upload_archives',
    'create_meetings', 'edit_agendas', 'assign_tasks', 'manage_committees',
    'view_bookkeeping', 'view_elections'
  ]),
  -- Admins can view the bookkeeping but not manage it. See the positions below.
  ('Admin', array[
    'view_directory', 'view_meetings', 'view_archives', 'upload_archives',
    'create_meetings', 'edit_agendas', 'assign_tasks', 'manage_committees',
    'view_bookkeeping', 'view_elections',
    'edit_directory', 'manage_elections', 'edit_site', 'manage_roles'
  ]);

insert into public.positions (title, group_name, sort_order, role) values
  ('Executive President', 'Executive', 1, 'Executive Officer'),
  ('Executive Vice President', 'Executive', 2, 'Executive Officer'),
  ('Executive Secretary', 'Executive', 3, 'Executive Officer'),
  ('Executive Treasurer', 'Executive', 4, 'Executive Officer'),
  ('Senior Class President', 'Senior', 1, 'Class Officer'),
  ('Senior Class Vice President', 'Senior', 2, 'Class Officer'),
  ('Senior Class Secretary', 'Senior', 3, 'Class Officer'),
  ('Senior Class Treasurer', 'Senior', 4, 'Class Officer'),
  ('Junior Class President', 'Junior', 1, 'Class Officer'),
  ('Junior Class Vice President', 'Junior', 2, 'Class Officer'),
  ('Junior Class Secretary', 'Junior', 3, 'Class Officer'),
  ('Junior Class Treasurer', 'Junior', 4, 'Class Officer'),
  ('Sophomore Class President', 'Sophomore', 1, 'Class Officer'),
  ('Sophomore Class Vice President', 'Sophomore', 2, 'Class Officer'),
  ('Sophomore Class Secretary', 'Sophomore', 3, 'Class Officer'),
  ('Sophomore Class Treasurer', 'Sophomore', 4, 'Class Officer'),
  ('Freshman Class President', 'Freshman', 1, 'Class Officer'),
  ('Freshman Class Vice President', 'Freshman', 2, 'Class Officer'),
  ('Freshman Class Secretary', 'Freshman', 3, 'Class Officer'),
  ('Freshman Class Treasurer', 'Freshman', 4, 'Class Officer');

-- Only these two students (and the adviser) can manage the SGA's money.
update public.positions set extra_permissions = array['manage_bookkeeping']
where title in ('Executive President', 'Executive Treasurer');


-- ===== Permission checks =====

-- "security definer" lets these two functions read the members table for the
-- access rules below. Without it, the rules would have to check themselves
-- forever. Each one only answers true or false about the person asking.

create function public.is_admin()
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.members
    where id = auth.uid() and status = 'active' and role = 'Admin'
  );
$$;

create function public.has_permission(permission_name text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1
    from public.members
    join public.roles on roles.name = members.role
    -- "left join" keeps members who have no position.
    left join public.positions on positions.title = members.position
    where members.id = auth.uid()
      and members.status = 'active'
      and (
        permission_name = any (roles.permissions)
        or permission_name = any (positions.extra_permissions)
        or (
          members.is_adviser
          and permission_name in ('view_voter_list', 'manage_bookkeeping')
        )
      )
  );
$$;


-- ===== New accounts =====

-- Adds a member row when someone signs up. The sign-up form can send any extra
-- values it wants, so role and status are never read from it. They use the
-- table defaults: General Member and pending.
create function public.add_new_member()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.members (id, student_number, full_name, email, grade)
  values (
    new.id,
    new.raw_user_meta_data ->> 'student_number',
    new.raw_user_meta_data ->> 'full_name',
    new.email,
    (new.raw_user_meta_data ->> 'grade')::integer
  );
  return new;
end;
$$;

create trigger add_new_member
after insert on auth.users
for each row execute function public.add_new_member();


-- ===== Changes to members =====

-- Triggers run in alphabetical order. The names have 1 and 2 in them so the role
-- is filled in first and then checked.

-- Gives a member the role that comes with their new position. Losing a position
-- also loses its role. Admins stay admins.
create function public.set_role_from_position()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if new.position is distinct from old.position
    and new.role = old.role
    and old.role <> 'Admin'
  then
    new.role := coalesce(
      (select role from public.positions where title = new.position),
      'General Member'
    );
  end if;
  return new;
end;
$$;

create trigger member_update_1_set_role
before update on public.members
for each row execute function public.set_role_from_position();

-- Row rules cannot protect single columns, so this trigger does. It raises an
-- error, because a silent failure would make the website say "Saved".
create function public.check_member_changes()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  -- Nobody is signed in when we use the SQL Editor, so allow every change there.
  if auth.uid() is null then
    return new;
  end if;

  -- Comes before the admin check, so admins cannot edit the adviser either.
  if old.is_adviser and old.id <> auth.uid() then
    raise exception 'Only the adviser can edit the adviser''s row.'
      using errcode = '42501';
  end if;

  -- Also comes before the admin check. Otherwise an admin could make themselves
  -- treasurer, or change their grade to vote in another class's election.
  if new.id = auth.uid()
    and (new.role, new.position, new.status, new.dues_paid, new.grade, new.student_number)
      is distinct from
        (old.role, old.position, old.status, old.dues_paid, old.grade, old.student_number)
  then
    raise exception
      'You cannot change your own student number, grade, role, position, status, or dues.'
      using errcode = '42501';
  end if;

  if public.is_admin() then
    return new;
  end if;

  -- Stops someone with manage_roles from making or removing admins.
  if old.role = 'Admin' or new.role = 'Admin' then
    raise exception 'Only an admin can edit an admin.' using errcode = '42501';
  end if;

  if (new.role, new.position, new.status)
    is distinct from (old.role, old.position, old.status)
    and not public.has_permission('manage_roles')
  then
    raise exception 'You cannot change this role, position, or status.'
      using errcode = '42501';
  end if;

  -- Admins returned above, so they are the only ones who can change their own name.
  if (new.student_number, new.full_name, new.grade, new.dues_paid)
    is distinct from (old.student_number, old.full_name, old.grade, old.dues_paid)
    and (new.id = auth.uid() or not public.has_permission('edit_directory'))
  then
    raise exception 'You cannot change this student number, name, grade, or dues.'
      using errcode = '42501';
  end if;

  return new;
end;
$$;

create trigger member_update_2_check
before update on public.members
for each row execute function public.check_member_changes();


-- ===== Member directory =====

-- Row rules show whole rows, which would include emails and student numbers.
-- This function returns only the three columns that every member may see.
create function public.member_directory()
returns table (full_name text, member_position text, grade integer)
language sql stable security definer set search_path = ''
as $$
  select members.full_name, members.position, members.grade
  from public.members
  where members.status = 'active'
    and public.has_permission('view_directory')
  order by members.full_name;
$$;


-- ===== Access rules =====

alter table public.roles enable row level security;
alter table public.positions enable row level security;
alter table public.members enable row level security;

-- Supabase may give every visitor full access to new tables. Remove that first,
-- then allow only what the website needs.
revoke all on public.roles, public.positions, public.members
  from anon, authenticated;

-- Roles and positions are read-only, so nobody can change which permissions
-- they give. Those changes are made in a new migration file.
grant select on public.roles, public.positions, public.members to authenticated;

-- Nobody can change id, email, or is_adviser through the website. The email is
-- a copy of the login email, so changing only this copy would make them differ.
grant update (
  student_number, full_name, grade, position, role, dues_paid, status
) on public.members to authenticated;

-- The login function uses this to find the account for a student number.
grant select on public.members to service_role;

create policy "Signed-in people can read roles"
on public.roles for select to authenticated
using (true);

create policy "Signed-in people can read positions"
on public.positions for select to authenticated
using (true);

create policy "Members read their own row and managers read all"
on public.members for select to authenticated
using (
  id = (select auth.uid())
  or (select public.has_permission('edit_directory'))
  or (select public.has_permission('manage_roles'))
);

-- This decides which rows an update can reach. The trigger above decides what
-- may change. Members reach their own row only so the trigger can show them an
-- error. Without that, the update would do nothing and look like it worked.
create policy "Updates reach your own row, or all rows for managers"
on public.members for update to authenticated
using (
  id = (select auth.uid())
  or (select public.has_permission('edit_directory'))
  or (select public.has_permission('manage_roles'))
)
with check (
  id = (select auth.uid())
  or (select public.has_permission('edit_directory'))
  or (select public.has_permission('manage_roles'))
);

-- New functions can be called by everyone, so limit them to signed-in people.
revoke execute on function public.is_admin() from public, anon;
revoke execute on function public.has_permission(text) from public, anon;
revoke execute on function public.member_directory() from public, anon;
revoke execute on function public.add_new_member() from public, anon, authenticated;

grant execute on function public.is_admin() to authenticated;
grant execute on function public.has_permission(text) to authenticated;
grant execute on function public.member_directory() to authenticated;
