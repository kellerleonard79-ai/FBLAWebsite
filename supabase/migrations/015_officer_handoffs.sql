-- Creates officer handoffs: the steps a new officer follows to take over a position.
--
-- A handoff starts by itself when someone gets a position that another person had
-- before. The terms, the 4 weeks, and moving the tasks come from 012_officer_terms.sql.


-- ===== Tables =====

create table public.handoffs (
  -- Counts up, so the newest handoff always has the highest number.
  id bigint primary key generated always as identity,
  position text not null references public.positions (title),
  -- Does not reference the members table, so the new officer keeps their steps after
  -- the old officer's account is deleted.
  old_officer_id uuid not null,
  new_officer_id uuid not null references public.members (id) on delete cascade,
  -- The unfinished tasks that moved to the new officer.
  moved_tasks uuid[] not null,
  started_at timestamptz not null default now()
);

create index on public.handoffs (new_officer_id);

-- Each row is one step that is done. Undoing a step deletes its row.
create table public.handoff_steps (
  id uuid primary key default gen_random_uuid(),
  handoff_id bigint not null references public.handoffs (id) on delete cascade,
  step text not null check (step in (
    'Last officer', 'Job guide', 'Archive items', 'Unfinished tasks', 'SGA account'
  )),
  -- Every SGA account is its own step. The other steps leave this empty.
  account_id uuid references public.sga_accounts (id) on delete cascade,

  constraint only_account_steps_have_an_account
    check ((step = 'SGA account') = (account_id is not null)),
  -- "nulls not distinct" also stops two rows for a step that has no account.
  constraint each_step_only_once
    unique nulls not distinct (handoff_id, step, account_id)
);


-- ===== Starting a handoff =====

-- Runs each time a term starts. By then, save_officer_terms in 012 has already moved
-- the tasks.
-- "security definer" lets it save a row that the person asking cannot.
create function public.start_handoff()
returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  last_term public.officer_terms;
begin
  select * into last_term from public.officer_terms
  where position = new.position and id < new.id
  order by id desc limit 1;

  -- The first officer has nobody before them. Someone who gets their own position
  -- back, such as after an undone election, has nothing to learn.
  if last_term.id is null or last_term.member_id = new.member_id then
    return null;
  end if;

  insert into public.handoffs (position, old_officer_id, new_officer_id, moved_tasks)
  values (
    new.position, last_term.member_id, new.member_id,
    -- A task moved if the new officer has it and the old officer does not.
    array(
      select task_id from public.task_people
      where member_id = new.member_id and task_id = any (last_term.waiting_tasks)
      except
      select task_id from public.task_people where member_id = last_term.member_id
    )
  );
  return null;
end;
$$;

create trigger start_handoff
after insert on public.officer_terms
for each row execute function public.start_handoff();


-- ===== Undoing an election winner =====

-- Tells us which handoffs came after the win.
alter table public.race_winners
add column confirmed_at timestamptz not null default now();

-- undo_winner in 012 deletes the winner's row, and then this removes their handoff.
create function public.remove_undone_handoff()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  delete from public.handoffs
  where new_officer_id = (select member_id from public.candidates where id = old.candidate_id)
    and position = (select races.position from public.races where races.id = old.race_id)
    and started_at >= old.confirmed_at
    -- If they already had the position, the win did not start a handoff.
    and position is distinct from old.position_before;
  return null;
end;
$$;

create trigger remove_undone_handoff
after delete on public.race_winners
for each row execute function public.remove_undone_handoff();


-- ===== Permission checks =====

-- True if the person asking is the new officer in this handoff, and still has the
-- position. Only they can mark steps. They also need an officer's role, because
-- without it they cannot read the job guide or the accounts.
-- "security definer" lets the functions in this file read tables that the person
-- asking cannot, so each one checks permission itself.
create function public.is_new_officer(which_handoff bigint)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select public.has_role_or_higher('Class Officer') and exists (
    select 1 from public.handoffs
    where id = which_handoff
      and new_officer_id = auth.uid()
      and public.has_position(handoffs.position)
  );
$$;

-- The new officer, the old officer for their 4 weeks, and admins can see a handoff.
-- Admins see the ones from this school year. The adviser has the Admin role.
create function public.can_see_handoff(which_handoff bigint)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select public.is_new_officer(which_handoff) or exists (
    select 1 from public.handoffs
    where id = which_handoff
      and (
        (old_officer_id = auth.uid() and public.had_position(handoffs.position))
        or (
          public.is_admin()
          and public.school_year((started_at at time zone 'America/Chicago')::date)
            = public.school_year(public.today_at_school())
        )
      )
  );
$$;

-- The menu asks this, to decide if a new officer sees the Officer Handoff link.
create function public.has_handoff()
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.handoffs where public.is_new_officer(handoffs.id));
$$;


-- ===== Listing handoffs =====

-- Every handoff that the person asking may see, with the newest first.
create function public.handoff_list()
returns table (
  id bigint, officer_position text, started_on date,
  old_officer_id uuid, old_officer_name text,
  new_officer_id uuid, new_officer_name text,
  moved_tasks uuid[], steps_total bigint, steps_done bigint, warn_about_admin boolean
)
language sql stable security definer set search_path = ''
as $$
  select
    handoffs.id, handoffs.position,
    (handoffs.started_at at time zone 'America/Chicago')::date,
    -- The old officer's name is empty if their account was deleted.
    handoffs.old_officer_id, old_officer.full_name,
    handoffs.new_officer_id, new_officer.full_name,
    handoffs.moved_tasks,

    -- Four steps are always there, and each account adds one.
    4 + (
      select count(*) from public.sga_accounts
      where sga_accounts.position = handoffs.position
    ),
    -- Leaves out an account that was given to a different position later.
    (
      select count(*) from public.handoff_steps
      left join public.sga_accounts on sga_accounts.id = handoff_steps.account_id
      where handoff_steps.handoff_id = handoffs.id
        and (handoff_steps.account_id is null or sga_accounts.position = handoffs.position)
    ),

    -- Losing a position does not remove the Admin role, so admins get a warning.
    public.is_admin() and exists (
      select 1 from public.members
      where members.id = handoffs.old_officer_id
        and members.role = 'Admin'
        and members.status = 'active'
        and members.position is distinct from handoffs.position
    )
  from public.handoffs
  join public.members as new_officer on new_officer.id = handoffs.new_officer_id
  left join public.members as old_officer on old_officer.id = handoffs.old_officer_id
  where public.can_see_handoff(handoffs.id)
  order by handoffs.id desc;
$$;


-- ===== Access rules =====

alter table public.handoffs enable row level security;
alter table public.handoff_steps enable row level security;

-- Remove the full access that Supabase may give, then allow only what is needed.
-- handoffs gets nothing back, because only the functions above use it.
revoke all on public.handoffs, public.handoff_steps from anon, authenticated;
grant select, delete on public.handoff_steps to authenticated;
grant insert (handoff_id, step, account_id) on public.handoff_steps to authenticated;

create policy "People who can see a handoff read its steps"
on public.handoff_steps for select to authenticated
using (public.can_see_handoff(handoff_id));

-- The new officer has the handoff's position, so that position must be in charge of
-- the account too.
create policy "New officers mark their own steps"
on public.handoff_steps for insert to authenticated
with check (
  public.is_new_officer(handoff_id)
  and (
    account_id is null
    or exists (
      select 1 from public.sga_accounts
      where sga_accounts.id = account_id and public.has_position(sga_accounts.position)
    )
  )
);

create policy "New officers undo their own steps"
on public.handoff_steps for delete to authenticated
using (public.is_new_officer(handoff_id));


-- ===== Who can call the functions =====

revoke execute on function public.start_handoff() from public, anon, authenticated;
revoke execute on function public.remove_undone_handoff() from public, anon, authenticated;

revoke execute on function public.is_new_officer(bigint) from public, anon;
revoke execute on function public.can_see_handoff(bigint) from public, anon;
revoke execute on function public.has_handoff() from public, anon;
revoke execute on function public.handoff_list() from public, anon;

grant execute on function public.is_new_officer(bigint) to authenticated;
grant execute on function public.can_see_handoff(bigint) to authenticated;
grant execute on function public.has_handoff() to authenticated;
grant execute on function public.handoff_list() to authenticated;
