-- Creates assignments: tasks, the people on each one, and the work they turn in.
--
-- assign_tasks comes from 001_members_and_roles.sql. A member with no permissions
-- can still see and do the tasks they are on.


-- ===== Tables =====

create table public.tasks (
  id uuid primary key default gen_random_uuid(),
  -- '\S' means at least one character that is not a space.
  title text not null check (title ~ '\S'),
  description text not null default '',
  due_date date,
  -- Only a label. Deleting the committee keeps the task and empties this.
  committee_id uuid references public.committees (id) on delete set null,
  -- True means everyone on the task must turn something in. False means that one
  -- submission finishes it.
  everyone_must_submit boolean not null,
  -- Does not reference the members table, so a task stays after the officer who
  -- made it deletes their account.
  added_by uuid not null default auth.uid(),
  added_at timestamptz not null default now()
);

create table public.task_people (
  task_id uuid not null references public.tasks (id) on delete cascade,
  member_id uuid not null references public.members (id) on delete cascade,
  -- A member can be on a task only once.
  primary key (task_id, member_id)
);

create table public.task_submissions (
  id uuid primary key default gen_random_uuid(),
  -- No "on delete cascade". The database refuses to delete a task that still has
  -- submissions, because their files would be left behind in storage.
  task_id uuid not null references public.tasks (id),
  -- Does not reference the members table. If a member deletes their account, their
  -- work stays, and officers can still find and delete its file.
  member_id uuid not null default auth.uid(),
  body text not null default '',
  -- Where the file is in storage. "unique" stops two submissions from sharing a
  -- file, because deleting one would break the other.
  file_path text unique,
  submitted_at timestamptz not null default now(),

  constraint has_text_or_a_file check (body ~ '\S' or file_path is not null),
  -- Stops a submission from pointing at someone else's file.
  constraint file_is_in_own_task_folder
    check (starts_with(file_path, task_id::text || '/' || member_id::text || '/'))
);

-- These find the tasks of one member and the submissions of one task quickly.
create index on public.task_people (member_id);
create index on public.task_submissions (task_id);


-- ===== Permission checks =====

-- "security definer" lets the functions in this file read tables that the person
-- asking cannot, so each one checks permission itself.

create function public.is_on_task(which_task uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1
    from public.task_people
    join public.members on members.id = task_people.member_id
    where task_people.task_id = which_task
      and members.id = auth.uid()
      and members.status = 'active'
  );
$$;

create function public.can_see_task(which_task uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select public.has_permission('assign_tasks') or public.is_on_task(which_task);
$$;


-- ===== Names =====

-- Members cannot read each other's rows, so these functions give the page the
-- names. They never return emails or student numbers.

-- Everyone who can be put on a task.
create function public.people_for_tasks()
returns table (member_id uuid, full_name text, member_position text, grade integer)
language sql stable security definer set search_path = ''
as $$
  select members.id, members.full_name, members.position, members.grade
  from public.members
  where members.status = 'active'
    and public.has_permission('assign_tasks')
  order by members.full_name;
$$;

-- The website asks for these three like columns, such as select("*, roster").
-- Each one looks up the real row by its id, because someone could send a fake one.

-- The people on a task, as one list. Supabase sends at most 1,000 rows at a time,
-- but a list counts as part of its task's row. People who graduated are left out.
create function public.roster(task public.tasks)
returns json
language sql stable security definer set search_path = ''
as $$
  select coalesce(
    json_agg(
      json_build_object('member_id', members.id, 'full_name', members.full_name)
      order by members.full_name
    ),
    '[]'
  )
  from public.task_people
  join public.members on members.id = task_people.member_id
  where task_people.task_id = task.id
    and members.status = 'active'
    and public.can_see_task(task.id);
$$;

create function public.added_by_name(task public.tasks)
returns text
language sql stable security definer set search_path = ''
as $$
  select members.full_name
  from public.tasks
  join public.members on members.id = tasks.added_by
  where tasks.id = task.id
    and public.can_see_task(tasks.id);
$$;

create function public.submitted_by_name(submission public.task_submissions)
returns text
language sql stable security definer set search_path = ''
as $$
  select members.full_name
  from public.task_submissions
  join public.members on members.id = task_submissions.member_id
  where task_submissions.id = submission.id
    and public.can_see_task(task_submissions.task_id);
$$;


-- ===== Saving a task =====

-- Adds a task, or changes one, along with its people. This is the only way to save
-- them. An error anywhere undoes all of it, so a task is never saved with nobody on
-- it. "which_task" is null for a new task.
create function public.save_task(
  which_task uuid, new_title text, new_description text, new_due_date date,
  new_committee_id uuid, new_everyone_must_submit boolean, people uuid[]
)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  saved_id uuid;
begin
  if not public.has_permission('assign_tasks') then
    raise exception 'You cannot save tasks.' using errcode = '42501';
  end if;

  -- "cardinality" counts the people. It is empty if there is no list at all.
  if coalesce(cardinality(people), 0) = 0 then
    raise exception 'A task needs at least one person.';
  end if;
  if exists (
    select 1 from unnest(people) as person_id
    where person_id not in (select member_id from public.people_for_tasks())
  ) then
    raise exception 'Someone you picked is no longer an active member.';
  end if;

  if which_task is null then
    insert into public.tasks
      (title, description, due_date, committee_id, everyone_must_submit)
    values
      (new_title, new_description, new_due_date, new_committee_id, new_everyone_must_submit)
    returning id into saved_id;
  else
    -- This also makes two officers who save the same task take turns.
    update public.tasks
    set title = new_title, description = new_description, due_date = new_due_date,
      committee_id = new_committee_id, everyone_must_submit = new_everyone_must_submit
    where id = which_task
    returning id into saved_id;
    if not found then
      raise exception 'This task was deleted.';
    end if;
  end if;

  -- Work that someone already turned in stays, even if they are taken off here.
  delete from public.task_people
  where task_id = saved_id and member_id <> all (people);

  insert into public.task_people (task_id, member_id)
  select saved_id, person_id from unnest(people) as person_id
  on conflict do nothing;

  return saved_id;
end;
$$;


-- ===== Access rules =====

alter table public.tasks enable row level security;
alter table public.task_people enable row level security;
alter table public.task_submissions enable row level security;

-- Remove the full access that Supabase may give, then allow only what is needed.
-- task_people gets nothing back, because only the functions above use it.
revoke all on public.tasks, public.task_people, public.task_submissions
  from anon, authenticated;

grant select, delete on public.tasks to authenticated;

-- member_id and submitted_at are left out, so nobody can turn in work as someone
-- else or fake the time.
grant select, delete on public.task_submissions to authenticated;
grant insert (task_id, body, file_path) on public.task_submissions to authenticated;

create policy "People on a task and people with assign_tasks read it"
on public.tasks for select to authenticated
using (public.can_see_task(id));

create policy "People with assign_tasks delete tasks"
on public.tasks for delete to authenticated
using ((select public.has_permission('assign_tasks')));

create policy "People who can see a task read its submissions"
on public.task_submissions for select to authenticated
using (public.can_see_task(task_id));

create policy "Members turn in work for their own tasks"
on public.task_submissions for insert to authenticated
with check (member_id = (select auth.uid()) and public.is_on_task(task_id));

create policy "Members delete their own work and people with assign_tasks delete all"
on public.task_submissions for delete to authenticated
using (
  (select public.has_permission('assign_tasks'))
  or (member_id = (select auth.uid()) and public.is_on_task(task_id))
);


-- ===== File storage =====

-- "public = false" means a file only opens with a private link. The size limit
-- is 20 MB, written in bytes.
insert into storage.buckets (id, name, public, file_size_limit)
values ('task-files', 'task-files', false, 20971520);

-- A file's path is the task's id, the member's id, and then the file's name, with
-- slashes between them.

create function public.can_upload_task_file(path text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.task_people
    where member_id = auth.uid()
      and public.is_on_task(task_id)
      and starts_with(path, task_id::text || '/' || member_id::text || '/')
  );
$$;

-- Members can delete their own file even after they are taken off the task, so the
-- page can clean up if that happens while they turn something in. Every active
-- member is an Applicant or higher, so that check only refuses people who are not
-- active.
create function public.can_delete_task_file(path text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select public.has_permission('assign_tasks')
    or (
      public.has_role_or_higher('Applicant')
      and split_part(path, '/', 2) = auth.uid()::text
    );
$$;

-- Other people on the task can open a file only after it has been turned in.
create function public.can_see_task_file(path text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select public.can_delete_task_file(path)
    or exists (
      select 1 from public.task_submissions
      where file_path = path and public.is_on_task(task_id)
    );
$$;

create policy "Members open files of tasks they can see"
on storage.objects for select to authenticated
using (bucket_id = 'task-files' and public.can_see_task_file(name));

create policy "Members upload files for their own tasks"
on storage.objects for insert to authenticated
with check (bucket_id = 'task-files' and public.can_upload_task_file(name));

create policy "Members delete their own task files and officers delete all"
on storage.objects for delete to authenticated
using (bucket_id = 'task-files' and public.can_delete_task_file(name));

-- There is no update rule, so nobody can move a file or write over one.


-- ===== Who can call the functions =====

revoke execute on function public.is_on_task(uuid) from public, anon;
revoke execute on function public.can_see_task(uuid) from public, anon;
revoke execute on function public.people_for_tasks() from public, anon;
revoke execute on function public.roster(public.tasks) from public, anon;
revoke execute on function public.added_by_name(public.tasks) from public, anon;
revoke execute on function public.submitted_by_name(public.task_submissions) from public, anon;
revoke execute on function
  public.save_task(uuid, text, text, date, uuid, boolean, uuid[]) from public, anon;
revoke execute on function public.can_upload_task_file(text) from public, anon;
revoke execute on function public.can_delete_task_file(text) from public, anon;
revoke execute on function public.can_see_task_file(text) from public, anon;

grant execute on function public.is_on_task(uuid) to authenticated;
grant execute on function public.can_see_task(uuid) to authenticated;
grant execute on function public.people_for_tasks() to authenticated;
grant execute on function public.roster(public.tasks) to authenticated;
grant execute on function public.added_by_name(public.tasks) to authenticated;
grant execute on function public.submitted_by_name(public.task_submissions) to authenticated;
grant execute on function
  public.save_task(uuid, text, text, date, uuid, boolean, uuid[]) to authenticated;
grant execute on function public.can_upload_task_file(text) to authenticated;
grant execute on function public.can_delete_task_file(text) to authenticated;
grant execute on function public.can_see_task_file(text) to authenticated;
