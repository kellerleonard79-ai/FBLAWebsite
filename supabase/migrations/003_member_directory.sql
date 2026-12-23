-- Adds what the Member Directory needs: shirt sizes, moving grades up each
-- August, and a check for setting passwords and deleting accounts.


-- ===== Shirt size =====

alter table public.members add column shirt_size text
  check (shirt_size in ('XS', 'S', 'M', 'L', 'XL', '2XL', '3XL'));

-- Members save their own shirt size with this function. They cannot update the
-- column directly, so nobody can change someone else's.
-- "security definer" lets it save the column that members cannot.
create function public.save_shirt_size(new_size text)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  update public.members set shirt_size = new_size
  where id = auth.uid() and status = 'active';

  -- Without this, a blocked save would look like it worked.
  if not found then
    raise exception 'Only approved members can save a shirt size.'
      using errcode = '42501';
  end if;
end;
$$;


-- ===== Graduated members =====

-- Every permission check asks for the status 'active', so a graduated member
-- loses access to everything.
alter table public.members drop constraint members_status_check;
alter table public.members add constraint members_status_check
  check (status in ('pending', 'active', 'graduated'));


-- ===== Moving grades up each August 10 =====

-- Gives the year that a school year starts in. August 9, 2026 is still in the
-- 2025 school year, and August 10, 2026 is in the 2026 one.
create function public.school_year(day date)
returns integer
language sql immutable set search_path = ''
as $$
  select case
    when day >= make_date(extract(year from day)::integer, 8, 10)
      then extract(year from day)::integer
    else extract(year from day)::integer - 1
  end;
$$;

-- One row for each school year whose grades are already right.
create table public.grade_updates (
  school_year integer primary key
);

-- Grades are right today, so the first move is next August.
insert into public.grade_updates (school_year)
values (public.school_year((now() at time zone 'America/Chicago')::date));

create function public.move_up_grades()
returns void
language plpgsql set search_path = ''
as $$
begin
  -- If this year is already in the table, the grades have moved up, so stop.
  insert into public.grade_updates (school_year)
  values (public.school_year((now() at time zone 'America/Chicago')::date))
  on conflict do nothing;
  if not found then
    return;
  end if;

  -- 12th grade goes first. Otherwise 11th graders would graduate too.
  update public.members set status = 'graduated' where grade = 12 and not is_adviser;
  update public.members set grade = grade + 1 where grade < 12 and not is_adviser;
end;
$$;

-- Runs every night instead of once a year. If Supabase is paused or down on
-- August 10, the next night catches up. The time is 7:00 UTC, which is 1 or 2 AM
-- here.
create extension if not exists pg_cron with schema pg_catalog;
select cron.schedule('move-up-grades', '0 7 * * *', 'select public.move_up_grades()');


-- ===== Setting passwords and deleting accounts =====

-- The manage-account function on the server asks this before it does anything.
-- Admins may manage every account except their own and the adviser's.
-- "security definer" lets it read the other person's row.
create function public.can_manage_account(member_id uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select public.is_admin() and exists (
    select 1 from public.members
    where id = member_id and id <> auth.uid() and not is_adviser
  );
$$;


-- ===== Access rules =====

-- Only the database uses this table, so nobody gets access to it.
alter table public.grade_updates enable row level security;
revoke all on public.grade_updates from anon, authenticated;

revoke execute on function public.save_shirt_size(text) from public, anon;
revoke execute on function public.can_manage_account(uuid) from public, anon;
revoke execute on function public.school_year(date) from public, anon, authenticated;
revoke execute on function public.move_up_grades() from public, anon, authenticated;

grant execute on function public.save_shirt_size(text) to authenticated;
grant execute on function public.can_manage_account(uuid) to authenticated;
