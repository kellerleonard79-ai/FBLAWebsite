-- Creates the committees, who is on each one, and their access rules.


-- ===== Tables =====

create table public.committees (
  id uuid primary key default gen_random_uuid(),
  -- No spaces at the ends, so "Spirit" and "Spirit " cannot both be used.
  name text not null check (name <> '' and name = trim(name)),
  description text not null default '',
  -- One column can only hold one person, so a committee never has two chairs.
  -- It is empty when there is no chair.
  chair_id uuid
);

-- "lower" makes "Spirit" and "spirit" count as the same name.
create unique index committee_names_are_unique on public.committees (lower(name));

create table public.committee_members (
  committee_id uuid not null references public.committees (id) on delete cascade,
  member_id uuid not null references public.members (id) on delete cascade,
  joined_at timestamptz not null default now(),
  -- A member can be on a committee only once.
  primary key (committee_id, member_id)
);

-- Makes it fast to find the committees of one member.
create index committee_members_by_member on public.committee_members (member_id);

-- The chair must be on the committee. Taking the chair off the committee also
-- empties chair_id. This is added last because it needs both tables.
alter table public.committees
add constraint chair_is_on_the_committee
foreign key (id, chair_id) references public.committee_members (committee_id, member_id)
on delete set null (chair_id);


-- ===== Lists of names =====

-- Members cannot read each other's rows, so these two functions give the page the
-- names. They never return emails or student numbers. "security definer" lets
-- them read the members table, so each one checks permission itself.

-- Everyone on every committee. Rosters are names, so they need the same permission
-- as the member directory.
create function public.committee_rosters()
returns table (
  committee_id uuid, member_id uuid, full_name text, member_position text,
  grade integer, joined_at timestamptz, is_chair boolean
)
language sql stable security definer set search_path = ''
as $$
  select
    committees.id, members.id, members.full_name, members.position,
    members.grade, committee_members.joined_at,
    -- A plain "=" would give an empty answer when there is no chair.
    committees.chair_id is not distinct from members.id
  from public.committee_members
  join public.committees on committees.id = committee_members.committee_id
  join public.members on members.id = committee_members.member_id
  where members.status = 'active'
    and public.has_permission('view_directory')
  order by members.full_name;
$$;

-- The people who can be added to a committee.
create function public.active_members()
returns table (member_id uuid, full_name text, member_position text, grade integer)
language sql stable security definer set search_path = ''
as $$
  select members.id, members.full_name, members.position, members.grade
  from public.members
  where members.status = 'active'
    and public.has_permission('manage_committees')
  order by members.full_name;
$$;


-- ===== Access rules =====

alter table public.committees enable row level security;
alter table public.committee_members enable row level security;

-- Remove the full access that Supabase may give, then allow only what is needed.
revoke all on public.committees, public.committee_members from anon, authenticated;

-- Visitors can read names and descriptions, for the About page. chair_id is left
-- out, so only committee_rosters tells who the chair is.
grant select (id, name, description) on public.committees to anon, authenticated;
grant insert (name, description) on public.committees to authenticated;
grant update (name, description, chair_id) on public.committees to authenticated;
grant delete on public.committees to authenticated;

-- joined_at is left out of insert, so nobody can fake the date.
grant select, delete on public.committee_members to authenticated;
grant insert (committee_id, member_id) on public.committee_members to authenticated;

create policy "Everyone reads committee names and descriptions"
on public.committees for select to anon, authenticated
using (true);

create policy "Managers add committees"
on public.committees for insert to authenticated
with check ((select public.has_permission('manage_committees')));

create policy "Managers edit committees and choose chairs"
on public.committees for update to authenticated
using ((select public.has_permission('manage_committees')))
with check ((select public.has_permission('manage_committees')));

create policy "Managers delete committees"
on public.committees for delete to authenticated
using ((select public.has_permission('manage_committees')));

create policy "Members read who is on each committee"
on public.committee_members for select to authenticated
using ((select public.has_permission('view_directory')));

create policy "Managers add active members to committees"
on public.committee_members for insert to authenticated
with check (
  (select public.has_permission('manage_committees'))
  and member_id in (select active_members.member_id from public.active_members())
);

create policy "Managers remove members from committees"
on public.committee_members for delete to authenticated
using ((select public.has_permission('manage_committees')));


-- ===== Who can call the functions =====

revoke execute on function public.committee_rosters() from public, anon;
revoke execute on function public.active_members() from public, anon;

grant execute on function public.committee_rosters() to authenticated;
grant execute on function public.active_members() to authenticated;
