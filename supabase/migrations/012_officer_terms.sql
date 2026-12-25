-- Creates officer terms: who had each position, and when.
--
-- When a position changes hands, the old officer's term ends and their unfinished
-- tasks move to the new officer. For 4 weeks after that, the old officer can still
-- see what they could see before, but cannot change it.
--
-- Older functions and rules that must change are replaced here.


-- ===== One person for each position =====

update public.members set position = null where status = 'graduated';

-- If this line gives an error, two people have the same position. Change one of them
-- on their profile page, then run this file again.
alter table public.members
add constraint one_person_for_each_position unique (position);


-- ===== Table =====

create table public.officer_terms (
  -- Counts up, so the newest term always has the highest number. Dates cannot tell
  -- which of two terms from the same day came last.
  id bigint primary key generated always as identity,
  member_id uuid not null references public.members (id) on delete cascade,
  position text not null references public.positions (title),
  role text not null references public.roles (name),
  start_date date not null,
  -- Empty while they still have the position.
  end_date date check (end_date >= start_date),
  -- The unfinished tasks they had when the term ended. They wait here until someone
  -- gets the position, which can be much later.
  waiting_tasks uuid[] not null default '{}'
);

-- A position can have only one term that has not ended.
create unique index one_term_at_a_time on public.officer_terms (position)
where end_date is null;

create index on public.officer_terms (member_id);

-- Only the functions in this file use this table, so nobody gets access to it.
alter table public.officer_terms enable row level security;
revoke all on public.officer_terms from anon, authenticated;


-- ===== Small jobs that the triggers share =====

create function public.today_at_school()
returns date
language sql stable set search_path = ''
as $$
  select (now() at time zone 'America/Chicago')::date;
$$;

-- The role that a term saves. Admin never comes from a position, so an admin's term
-- saves the role that their position gives.
create function public.role_for_term(member public.members)
returns text
language sql stable set search_path = ''
as $$
  select case
    when member.role = 'Admin'
      then (select role from public.positions where title = member.position)
    else member.role
  end;
$$;

-- The tasks a member still has to do. It leaves out tasks that have a committee,
-- tasks they already turned in, and tasks that one other person already finished.
create function public.unfinished_tasks(which_member uuid)
returns uuid[]
language sql stable set search_path = ''
as $$
  select array(
    select tasks.id
    from public.tasks
    join public.task_people on task_people.task_id = tasks.id
    where task_people.member_id = which_member
      and tasks.committee_id is null
      and not exists (
        select 1 from public.task_submissions
        where task_submissions.task_id = tasks.id
          and (task_submissions.member_id = which_member or not tasks.everyone_must_submit)
      )
  );
$$;

create function public.move_tasks(task_list uuid[], old_person uuid, new_person uuid)
returns void
language plpgsql set search_path = ''
as $$
declare
  -- "intersect" keeps only the tasks that are in both lists. Some may have been
  -- finished since the first list was saved.
  moving uuid[] := array(
    select unnest(task_list) intersect select unnest(public.unfinished_tasks(old_person))
  );
begin
  -- Without this, the delete below would take the tasks away from their new owner.
  if old_person = new_person then
    return;
  end if;

  insert into public.task_people (task_id, member_id)
  select task_id, new_person from unnest(moving) as task_id
  on conflict do nothing;

  delete from public.task_people
  where member_id = old_person and task_id = any (moving);
end;
$$;


-- ===== When a member's position changes =====

-- These triggers work with the two in 001_members_and_roles.sql. The numbers in their
-- names put them in order: 0 and 1 fill in values, 2 checks permission, and 3 takes
-- the position from the old officer.
-- "security definer" lets them change rows that the person asking cannot.

create function public.clear_position_after_graduating()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if new.status = 'graduated' then
    new.position := null;
  end if;
  return new;
end;
$$;

create trigger member_update_0_graduate
before update on public.members
for each row execute function public.clear_position_after_graduating();

create function public.take_position_from_old_officer()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  -- Makes two admins who give out the same position at the same time take turns.
  perform 1 from public.positions where title = new.position for update;

  update public.members set position = null
  where position = new.position and id <> new.id;
  return new;
end;
$$;

create trigger member_update_3_take_position
before update on public.members
for each row when (new.position is distinct from old.position and new.position is not null)
execute function public.take_position_from_old_officer();

-- Ends the term for the position they had, and starts one for the position they got.
create function public.save_officer_terms()
returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  last_term public.officer_terms;
begin
  update public.officer_terms
  set end_date = public.today_at_school(),
    -- An admin may have changed their role during the term, so save the last one.
    role = public.role_for_term(old),
    waiting_tasks = public.unfinished_tasks(old.id)
  where member_id = old.id and end_date is null;

  if new.position is not null then
    select * into last_term from public.officer_terms
    where position = new.position order by id desc limit 1;
    perform public.move_tasks(last_term.waiting_tasks, last_term.member_id, new.id);

    insert into public.officer_terms (member_id, position, role, start_date)
    values (new.id, new.position, public.role_for_term(new), public.today_at_school());
  end if;
  return null;
end;
$$;

create trigger save_officer_terms
after update on public.members
for each row when (new.position is distinct from old.position)
execute function public.save_officer_terms();

-- Nobody wrote down when the officers we have now started, so their terms start today.
insert into public.officer_terms (member_id, position, role, start_date)
select id, position, public.role_for_term(members), public.today_at_school()
from public.members where position is not null;


-- ===== Replaced: checking changes to members =====

-- Only the first "if" is new. An outgoing president who is an admin can give their own
-- position to someone else. That takes it away from their own row, and this trigger
-- would refuse it.
create or replace function public.check_member_changes()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  -- The website always changes members as "authenticated". It is "postgres" only
  -- inside our own "security definer" functions, which check permission themselves,
  -- and in the SQL Editor.
  if current_user = 'postgres' then
    return new;
  end if;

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


-- ===== Replaced: confirming and undoing a winner =====

-- Who had the position before the winner. It does not reference the members table, so
-- a winner stays after the old officer deletes their account.
alter table public.race_winners add column old_officer_id uuid;

-- Gives a position back only if nobody has it now. If the member has been given a
-- different position since then, they keep that one.
create function public.give_back_position(which_member uuid, position_title text)
returns void
language sql set search_path = ''
as $$
  update public.members set position = position_title
  where id = which_member
    and status = 'active'
    and position is null
    and not exists (select 1 from public.members where position = position_title);
$$;

-- Removes a race's winner. The winner goes back to the position they had before, and
-- the old officer gets this position back.
create or replace function public.undo_winner(which_race uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  winner public.race_winners;
  winner_id uuid;
  won_position text;
  old_term public.officer_terms;
begin
  if not public.can_judge_race(which_race) then
    raise exception 'You cannot change the winner of this race.' using errcode = '42501';
  end if;

  delete from public.race_winners where race_id = which_race returning * into winner;
  if not found then
    raise exception 'This race has no winner to undo.';
  end if;

  select member_id into winner_id from public.candidates where id = winner.candidate_id;
  select position into won_position from public.races where id = which_race;

  -- They already had this position before they won, so they keep it.
  if winner.position_before = won_position then
    return;
  end if;

  -- The win did not count, so its term is deleted, not ended. If it only ended, the
  -- winner could see an officer's pages for 4 more weeks.
  delete from public.officer_terms
  where member_id = winner_id and position = won_position and end_date is null;
  update public.members set position = null
  where id = winner_id and position = won_position;

  -- Only the tasks that came with the position go back.
  select * into old_term from public.officer_terms
  where position = won_position order by id desc limit 1;
  perform public.move_tasks(old_term.waiting_tasks, winner_id, old_term.member_id);

  perform public.give_back_position(winner_id, winner.position_before);
  perform public.give_back_position(winner.old_officer_id, won_position);
end;
$$;

-- Only the last part is new. It remembers the old officer, so undo_winner can give the
-- position back.
create or replace function public.confirm_winner(which_candidate uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  candidate public.candidates;
  most_votes integer;
  won_position text;
begin
  select * into candidate from public.candidates where id = which_candidate;
  if not public.can_judge_race(candidate.race_id) then
    raise exception 'You cannot confirm the winner of this race.' using errcode = '42501';
  end if;

  -- Makes admins who confirm at the same time take turns.
  perform 1 from public.races where id = candidate.race_id for update;

  select max(results.votes) into most_votes
  from public.election_results(candidate.election_id) as results
  where results.race_id = candidate.race_id;
  if most_votes is null then
    raise exception 'A winner can be confirmed only after voting closes.';
  end if;
  if not exists (
    select 1 from public.election_results(candidate.election_id) as results
    where results.candidate_id = which_candidate and results.votes = most_votes
  ) then
    raise exception 'Only a candidate with the most votes can win.';
  end if;

  -- Takes the position away from the first winner before choosing another.
  if exists (select 1 from public.race_winners where race_id = candidate.race_id) then
    perform public.undo_winner(candidate.race_id);
  end if;

  select position into won_position from public.races where id = candidate.race_id;

  insert into public.race_winners (race_id, candidate_id, position_before, old_officer_id)
  select candidate.race_id, candidate.id, members.position,
    (select id from public.members where position = won_position)
  from public.members where members.id = candidate.member_id;

  -- The triggers above end the old officer's term and move their tasks.
  update public.members set position = won_position
  where id = candidate.member_id and status = 'active';
  if not found then
    raise exception 'This candidate''s account is not active, so they cannot win.';
  end if;
end;
$$;


-- ===== Checking for old officers =====

-- The terms of the person asking that ended in the last 4 weeks (28 days). It is empty
-- if they are not active. It leaves out a position they have again now.
-- "last_day" is the last full day that they can still see more than other members.
create function public.old_terms()
returns table (
  officer_position text, role text, role_rank integer, permissions text[], last_day date
)
language sql stable security definer set search_path = ''
as $$
  select officer_terms.position, roles.name, roles.rank, roles.permissions::text[],
    max(officer_terms.end_date) + 28
  from public.officer_terms
  join public.members on members.id = officer_terms.member_id
  join public.roles on roles.name = officer_terms.role
  where members.id = auth.uid()
    and members.status = 'active'
    and members.position is distinct from officer_terms.position
    and public.today_at_school() <= officer_terms.end_date + 28
  -- Someone can have two terms in the same position, so show only the later one.
  group by officer_terms.position, roles.name
  order by max(officer_terms.end_date) desc;
$$;

-- USE THESE TWO ONLY IN RULES FOR READING. Old officers must not change anything.
-- One exception: 014 lets old officers add to their job guide.

-- True if the person asking had this role or a higher one in the last 4 weeks.
create function public.had_role_or_higher(role_name text)
returns boolean
language sql stable set search_path = ''
as $$
  select exists (
    select 1 from public.old_terms()
    where role_rank >= (select rank from public.roles where name = role_name)
  );
$$;

-- True if the person asking had this position in the last 4 weeks.
create function public.had_position(position_title text)
returns boolean
language sql stable set search_path = ''
as $$
  select exists (
    select 1 from public.old_terms() where officer_position = position_title
  );
$$;


-- ===== Replaced: reading archives =====

alter policy "Members read items at or below their role" on public.archive_items
using (
  (select public.has_permission('view_archives'))
  and (public.has_role_or_higher(lowest_role) or public.had_role_or_higher(lowest_role))
);

-- The rule for deleting files used can_see_archive_file, which now includes old
-- officers. So deleting gets its own check, which works the way the old one did.
create function public.role_allows_archive_file(path text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select public.has_permission('view_archives') and coalesce(
    (select public.has_role_or_higher(lowest_role)
     from public.archive_items where file_path = path),
    starts_with(path, auth.uid()::text || '/') or public.is_admin()
  );
$$;

alter policy "Members delete archive files in their own folder" on storage.objects
using (
  bucket_id = 'archives'
  and (select public.has_permission('upload_archives'))
  and public.role_allows_archive_file(name)
  and (starts_with(name, (select auth.uid())::text || '/') or (select public.is_admin()))
);

create or replace function public.can_see_archive_file(path text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select public.role_allows_archive_file(path) or (
    public.has_permission('view_archives') and exists (
      select 1 from public.archive_items
      where file_path = path and public.had_role_or_higher(lowest_role)
    )
  );
$$;

-- These two rules let officers link any archive item they can see. An old executive
-- officer who is now a class officer can see more than they may link.
alter policy "People with edit_agendas link archive items they can see" on public.agenda_links
with check (
  (select public.has_permission('edit_agendas'))
  and exists (
    select 1 from public.archive_items
    where id = archive_item_id and public.has_role_or_higher(lowest_role)
  )
);

alter policy "People with edit_agendas remove links they can see" on public.agenda_links
using (
  (select public.has_permission('edit_agendas'))
  and exists (
    select 1 from public.archive_items
    where id = archive_item_id and public.has_role_or_higher(lowest_role)
  )
);


-- ===== Replaced: reading assignments =====

-- Class officers and higher have assign_tasks, so old ones can still see every task.
create or replace function public.can_see_task(which_task uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select public.has_permission('assign_tasks')
    or public.had_role_or_higher('Class Officer')
    or public.is_on_task(which_task);
$$;

create or replace function public.can_see_task_file(path text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select public.can_delete_task_file(path)
    or public.had_role_or_higher('Class Officer')
    or exists (
      select 1 from public.task_submissions
      where file_path = path and public.is_on_task(task_id)
    );
$$;


-- ===== Replaced: reading attendance =====

-- Class officers and higher have create_meetings, so old ones can still see attendance.
-- open_code is not here. It gives the code for checking in, which is not for reading.
create function public.can_see_attendance()
returns boolean
language sql stable set search_path = ''
as $$
  select public.has_permission('create_meetings')
    or public.had_role_or_higher('Class Officer');
$$;

alter policy "Members read their own attendance and officers read all" on public.attendance
using (
  (select public.can_see_attendance())
  or (member_id = (select auth.uid()) and (select public.has_permission('view_meetings')))
);

create or replace function public.attended_count(meeting public.meetings)
returns bigint
language sql stable security definer set search_path = ''
as $$
  select case when public.can_see_attendance() then (
    select count(*) from public.attendance
    where attendance.meeting_id = meeting.id and attendance.status = 'Present'
  ) end;
$$;

create or replace function public.meeting_roster(which_meeting uuid)
returns table (
  member_id uuid, full_name text, member_position text, grade integer,
  status text, method text, marked_by_name text, marked_at timestamptz
)
language sql stable security definer set search_path = ''
as $$
  select
    members.id, members.full_name, members.position, members.grade,
    attendance.status, attendance.method, officers.full_name, attendance.marked_at
  from public.members
  left join public.attendance
    on attendance.member_id = members.id and attendance.meeting_id = which_meeting
  left join public.members as officers on officers.id = attendance.marked_by
  where public.can_see_attendance()
    and (
      attendance.member_id is not null
      or members.id in (select people.id from public.people_who_can_attend() as people)
    )
  order by members.full_name;
$$;

create or replace function public.meeting_quorum(which_meeting uuid)
returns table (present_count bigint, needed_count integer)
language sql stable security definer set search_path = ''
as $$
  select
    count(attendance.member_id),
    -- Half is rounded up, and at least one person is always needed.
    coalesce(meetings.quorum_number, greatest(1, ceil(count(people.id) / 2.0))::integer)
  from public.meetings
  left join public.people_who_can_attend() as people
    on meetings.quorum_rule <> 'Half of officers' or people.position is not null
  left join public.attendance
    on attendance.meeting_id = meetings.id
    and attendance.member_id = people.id
    and attendance.status = 'Present'
  where meetings.id = which_meeting
    and public.can_see_attendance()
  group by meetings.id;
$$;


-- ===== Replaced: reading bookkeeping =====

-- Executive officers and higher have view_bookkeeping, so old ones can still see it.
create function public.can_see_bookkeeping()
returns boolean
language sql stable set search_path = ''
as $$
  select public.has_permission('view_bookkeeping')
    or public.had_role_or_higher('Executive Officer');
$$;

alter policy "People with view_bookkeeping read accounts" on public.bookkeeping_accounts
using ((select public.can_see_bookkeeping()));

alter policy "People with view_bookkeeping read transactions" on public.bookkeeping_transactions
using ((select public.can_see_bookkeeping()));

create or replace function public.added_by_name(account public.bookkeeping_accounts)
returns text
language sql stable security definer set search_path = ''
as $$
  select members.full_name
  from public.members
  where members.id = account.added_by
    and public.can_see_bookkeeping();
$$;

create or replace function public.added_by_name(one_transaction public.bookkeeping_transactions)
returns text
language sql stable security definer set search_path = ''
as $$
  select members.full_name
  from public.members
  where members.id = one_transaction.added_by
    and public.can_see_bookkeeping();
$$;


-- ===== Who can call the functions =====

-- Only the triggers and the election functions use these.
revoke execute on function public.today_at_school() from public, anon, authenticated;
revoke execute on function public.role_for_term(public.members) from public, anon, authenticated;
revoke execute on function public.unfinished_tasks(uuid) from public, anon, authenticated;
revoke execute on function public.move_tasks(uuid[], uuid, uuid) from public, anon, authenticated;
revoke execute on function public.clear_position_after_graduating()
  from public, anon, authenticated;
revoke execute on function public.take_position_from_old_officer()
  from public, anon, authenticated;
revoke execute on function public.save_officer_terms() from public, anon, authenticated;
revoke execute on function public.give_back_position(uuid, text) from public, anon, authenticated;

revoke execute on function public.old_terms() from public, anon;
revoke execute on function public.had_role_or_higher(text) from public, anon;
revoke execute on function public.had_position(text) from public, anon;
revoke execute on function public.role_allows_archive_file(text) from public, anon;
revoke execute on function public.can_see_attendance() from public, anon;
revoke execute on function public.can_see_bookkeeping() from public, anon;

grant execute on function public.old_terms() to authenticated;
grant execute on function public.had_role_or_higher(text) to authenticated;
grant execute on function public.had_position(text) to authenticated;
grant execute on function public.role_allows_archive_file(text) to authenticated;
grant execute on function public.can_see_attendance() to authenticated;
grant execute on function public.can_see_bookkeeping() to authenticated;
