-- Connects features that were built apart: archive items on meeting agendas, and
-- meeting counts on the profile page.


-- ===== Archive items on agendas =====

-- Each row puts one archive item on one agenda item.
create table public.agenda_links (
  agenda_item_id uuid not null references public.agenda_items (id) on delete cascade,
  archive_item_id uuid not null references public.archive_items (id) on delete cascade,
  -- The same archive item can be on an agenda item only once.
  primary key (agenda_item_id, archive_item_id)
);

-- Makes it fast to remove the links when an archive item is deleted.
create index on public.agenda_links (archive_item_id);

alter table public.agenda_links enable row level security;

-- Remove the full access that Supabase may give, then allow only what is needed.
-- A link is only added or removed, so nobody can update one.
revoke all on public.agenda_links from anon, authenticated;
grant select, insert, delete on public.agenda_links to authenticated;

-- In these rules, "exists" only finds archive items that the person asking can
-- see, because archive_items has its own rules. So a link always follows the role
-- of its archive item, even if that role changes later.

create policy "Members read links to archive items they can see"
on public.agenda_links for select to authenticated
using (
  (select public.has_permission('view_meetings'))
  and exists (select 1 from public.archive_items where id = archive_item_id)
);

create policy "People with edit_agendas link archive items they can see"
on public.agenda_links for insert to authenticated
with check (
  (select public.has_permission('edit_agendas'))
  and exists (select 1 from public.archive_items where id = archive_item_id)
);

create policy "People with edit_agendas remove links they can see"
on public.agenda_links for delete to authenticated
using (
  (select public.has_permission('edit_agendas'))
  and exists (select 1 from public.archive_items where id = archive_item_id)
);


-- ===== Meeting counts on profiles =====

-- Counts the meetings that one member attended and missed. Members may ask about
-- themselves, and admins may ask about anyone.
-- "security definer" lets it read everyone's attendance and the date each account
-- was made, so it checks permission itself.
create function public.meeting_counts(which_member uuid)
returns table (attended_count bigint, missed_count bigint)
language plpgsql stable security definer set search_path = ''
as $$
declare
  today date := (now() at time zone 'America/Chicago')::date;
  joined date;
begin
  -- A plain "=" would let an empty which_member skip this error.
  if not (
    public.is_admin()
    or (which_member is not distinct from auth.uid() and public.has_permission('view_meetings'))
  ) then
    raise exception 'You cannot see these meeting counts.' using errcode = '42501';
  end if;

  select (users.created_at at time zone 'America/Chicago')::date into joined
  from auth.users where users.id = which_member;

  return query
    select
      count(*) filter (where attendance.status = 'Present'),
      -- "is distinct from" also counts meetings where they have no mark.
      count(*) filter (where attendance.status is distinct from 'Present')
    from public.meetings
    left join public.attendance
      on attendance.meeting_id = meetings.id and attendance.member_id = which_member
    where attendance.status is not null
      -- With no mark, a meeting only counts if it is over, they had an account and
      -- can go to meetings, and someone took attendance.
      or (
        meetings.meeting_date between joined and today - 1
        and which_member in (select people.id from public.people_who_can_attend() as people)
        and exists (
          select 1 from public.attendance as anyone where anyone.meeting_id = meetings.id
        )
      );
end;
$$;

revoke execute on function public.meeting_counts(uuid) from public, anon;
grant execute on function public.meeting_counts(uuid) to authenticated;
