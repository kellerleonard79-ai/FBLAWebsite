-- Creates Job Guides: what each officer writes down for the next person in their
-- position. A guide is all the entries for one position.
--
-- had_role_or_higher and had_position come from Officer Terms (012). They are true
-- only for 4 weeks after an officer's term ends.


-- ===== Table =====

create table public.job_guide_entries (
  id uuid primary key default gen_random_uuid(),
  -- Whose guide this is in.
  position text not null references public.positions (title),
  section text not null check (section in (
    'What the job is', 'What to do each month', 'Who to contact',
    'Advice for the next officer'
  )),
  -- 1 is January.
  month integer check (month between 1 and 12),
  -- '\S' means at least one character that is not a space.
  body text not null check (body ~ '\S'),

  -- Does not reference the members table, so an entry stays after its writer deletes
  -- their account. The name is saved here for the same reason.
  written_by uuid not null default auth.uid(),
  writer_name text not null,
  -- The year that the school year starts in, so 2026 means 2026-2027.
  school_year integer not null,
  added_at timestamptz not null default now(),

  constraint only_monthly_entries_have_a_month
    check ((section = 'What to do each month') = (month is not null))
);

-- Makes it fast to find one position's entries.
create index on public.job_guide_entries (position);


-- ===== Writer's name and school year =====

-- Fills these in when an entry is added. The website cannot send them, so nobody can
-- fake them. "coalesce" keeps the ones that seed.sql sends.
-- "security definer" lets it call school_year, which members cannot.
create function public.fill_in_writer()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  new.writer_name := coalesce(
    new.writer_name,
    (select full_name from public.members where id = new.written_by)
  );
  new.school_year := coalesce(
    new.school_year,
    public.school_year((now() at time zone 'America/Chicago')::date)
  );
  return new;
end;
$$;

create trigger fill_in_writer
before insert on public.job_guide_entries
for each row execute function public.fill_in_writer();


-- ===== Permission checks =====

-- The page also asks this, to decide if it should show the guides.
create function public.can_read_guides()
returns boolean
language sql stable set search_path = ''
as $$
  select public.has_role_or_higher('Class Officer')
    or public.had_role_or_higher('Class Officer');
$$;

-- True if the person asking is active and has this position now.
-- "security definer" lets it read the members table for the access rules below.
create function public.has_position(position_title text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.members
    where id = auth.uid() and status = 'active' and position = position_title
  );
$$;


-- ===== Access rules =====

alter table public.job_guide_entries enable row level security;

-- Remove the full access that Supabase may give, then allow only what is needed.
-- Nobody can delete an entry, so what an officer wrote stays for the next one.
revoke all on public.job_guide_entries from anon, authenticated;
grant select on public.job_guide_entries to authenticated;

-- The writer and the school year are left out, so nobody can fake them. The position
-- is left out of update, so an entry cannot move to a different guide.
grant insert (position, section, month, body), update (section, month, body)
  on public.job_guide_entries to authenticated;

create policy "Officers read every guide, even 4 weeks after their term"
on public.job_guide_entries for select to authenticated
using ((select public.can_read_guides()));

-- This is the only rule for changing something that uses had_position. An old officer
-- has 4 weeks to finish writing down what they know.
create policy "Officers add to their own guide, even 4 weeks after their term"
on public.job_guide_entries for insert to authenticated
with check (public.has_position(position) or public.had_position(position));

create policy "Officers edit their own entries and admins edit all"
on public.job_guide_entries for update to authenticated
using (
  (select public.is_admin())
  or (written_by = (select auth.uid()) and public.has_position(position))
)
with check (
  (select public.is_admin())
  or (written_by = (select auth.uid()) and public.has_position(position))
);


-- ===== Who can call the functions =====

revoke execute on function public.fill_in_writer() from public, anon, authenticated;
revoke execute on function public.can_read_guides() from public, anon;
revoke execute on function public.has_position(text) from public, anon;

grant execute on function public.can_read_guides() to authenticated;
grant execute on function public.has_position(text) to authenticated;
