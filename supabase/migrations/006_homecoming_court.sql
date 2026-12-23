-- Creates Homecoming Court: the candidates, the voting, and the results.
--
-- A vote must never lead back to a student. So the numbers that voted and the
-- votes are in separate tables, and votes are only saved as totals. Neither table
-- has a time.


-- ===== Tables =====

-- The eight titles. Each grade votes for one person from each of its two lists.
create table public.court_titles (
  title text primary key,
  grade integer not null check (grade between 9 and 12),
  -- 1 is the first list a voter sees, and 2 is the second.
  list_number integer not null check (list_number in (1, 2)),
  unique (grade, list_number)
);

insert into public.court_titles (title, grade, list_number) values
  ('Count', 9, 1),
  ('Countess', 9, 2),
  ('Duke', 10, 1),
  ('Duchess', 10, 2),
  ('Prince', 11, 1),
  ('Princess', 11, 2),
  ('King', 12, 1),
  ('Queen', 12, 2);

create table public.court_candidates (
  id uuid primary key default gen_random_uuid(),
  title text not null references public.court_titles (title),
  -- No spaces at the ends, so "Sam" and "Sam " cannot both be used.
  name text not null check (name <> '' and name = trim(name)),
  -- Candidates with a lower number are higher on the list.
  sort_order integer not null default 1 check (sort_order between 1 and 100)
);

-- Votes are counted by name, so a list cannot have the same name twice.
-- "lower" makes "Sam" and "sam" count as the same name.
create unique index court_names_are_unique on public.court_candidates (title, lower(name));

-- The voting switch. It only ever has one row.
create table public.court_voting (
  id integer primary key default 1 check (id = 1),
  is_open boolean not null default false,
  voting_code text,
  constraint only_open_voting_has_a_code check (is_open = (voting_code is not null))
);

insert into public.court_voting default values;

-- The student numbers that have voted. "primary key" stops a number from being in
-- here twice, even if two votes arrive at the same moment.
create table public.court_voters (
  student_number text primary key check (student_number ~ '^[0-9]{6}$')
);

-- How many votes each name has. The name is a copy, so removing or renaming a
-- candidate does not change votes already cast.
create table public.court_totals (
  title text not null references public.court_titles (title),
  candidate_name text not null,
  votes integer not null,
  primary key (title, candidate_name)
);


-- ===== For the voting laptop =====

-- "security definer" lets these functions use tables that visitors cannot touch.
-- The website shows their error messages to the voter.

-- Stops with an error if voting is closed or the code is wrong.
create function public.check_court_code(code_typed text)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  voting public.court_voting;
begin
  -- "for share" makes closing wait until votes that are being saved are done, so
  -- the results cannot change afterward.
  select * into voting from public.court_voting for share;

  if not voting.is_open then
    raise exception 'Voting is closed.';
  end if;

  -- "is distinct from" also refuses an empty code.
  if voting.voting_code is distinct from upper(trim(code_typed)) then
    raise exception 'That voting code is not right.';
  end if;
end;
$$;

-- Gives the laptop the names to choose from. A list with nobody on it still gets
-- one row, with an empty name.
create function public.court_ballot(code_typed text)
returns table (title text, grade integer, list_number integer, name text)
language plpgsql security definer set search_path = ''
as $$
begin
  perform public.check_court_code(code_typed);

  return query
    select court_titles.title, court_titles.grade, court_titles.list_number,
      court_candidates.name
    from public.court_titles
    left join public.court_candidates on court_candidates.title = court_titles.title
    order by court_titles.grade, court_titles.list_number,
      court_candidates.sort_order, court_candidates.name;
end;
$$;

-- Saves one student's vote. An error anywhere undoes all of it, so a number is
-- never marked as used without its vote being counted.
create function public.cast_court_vote(
  code_typed text, number_typed text, voter_grade integer,
  first_choice text, second_choice text
)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  choices_found integer;
begin
  perform public.check_court_code(code_typed);

  -- Each choice must be on the right list for this grade.
  select count(*) into choices_found
  from public.court_candidates
  join public.court_titles on court_titles.title = court_candidates.title
  where court_titles.grade = voter_grade
    and (
      (court_titles.list_number = 1 and court_candidates.name = first_choice)
      or (court_titles.list_number = 2 and court_candidates.name = second_choice)
    );
  if choices_found <> 2 then
    raise exception 'The candidates have changed. Please choose again.';
  end if;

  -- Comes after the check above. Otherwise someone could find out if a number has
  -- voted by sending choices that do not exist.
  insert into public.court_voters (student_number) values (number_typed)
  on conflict do nothing;
  if not found then
    raise exception 'This student number has already voted.';
  end if;

  -- Adds one vote to each choice. The first vote for a name adds its row.
  insert into public.court_totals (title, candidate_name, votes)
  select
    court_titles.title,
    case court_titles.list_number when 1 then first_choice else second_choice end,
    1
  from public.court_titles
  where court_titles.grade = voter_grade
  -- Always the same order, so two votes at once cannot block each other.
  order by court_titles.list_number
  on conflict (title, candidate_name) do update set votes = court_totals.votes + 1;
end;
$$;


-- ===== For admins =====

-- Opens voting with a new random code.
create function public.open_court_voting()
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not public.is_admin() then
    raise exception 'Only an admin can open voting.' using errcode = '42501';
  end if;

  update public.court_voting
  set is_open = true, voting_code = upper(left(gen_random_uuid()::text, 8))
  -- If another admin already opened it, a new code would lock out the laptop.
  where not is_open;
  if not found then
    raise exception 'Voting is already open.';
  end if;
end;
$$;

create function public.close_court_voting()
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not public.is_admin() then
    raise exception 'Only an admin can close voting.' using errcode = '42501';
  end if;

  -- Supabase refuses an update with no "where".
  update public.court_voting set is_open = false, voting_code = null where id = 1;
end;
$$;

-- Erases every vote, and lets every number vote again.
create function public.clear_court_votes()
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not public.is_admin() then
    raise exception 'Only an admin can clear votes.' using errcode = '42501';
  end if;

  -- "for update" stops another admin from opening voting until this is done.
  if (select is_open from public.court_voting for update) then
    raise exception 'Close voting before clearing the votes.';
  end if;

  delete from public.court_totals where true;
  delete from public.court_voters where true;
end;
$$;

-- Everyone's votes, including candidates with none. It is empty while voting is
-- open. Otherwise someone could check it before and after a student votes, and see
-- who that student chose.
create function public.court_results()
returns table (title text, name text, votes integer)
language sql stable security definer set search_path = ''
as $$
  select
    coalesce(court_totals.title, court_candidates.title),
    coalesce(court_totals.candidate_name, court_candidates.name),
    coalesce(court_totals.votes, 0)
  -- "full join" keeps removed candidates who have votes, and candidates who have
  -- none.
  from public.court_totals
  full join public.court_candidates
    on court_candidates.title = court_totals.title
    and court_candidates.name = court_totals.candidate_name
  where public.is_admin()
    and not (select is_open from public.court_voting);
$$;


-- ===== For the adviser =====

-- The numbers that voted, as one list. Supabase sends at most 1,000 rows at a
-- time, but a list counts as one row. It checks view_voter_list and never
-- is_admin(), because student admins must not see this.
create function public.court_numbers_that_voted()
returns text[]
language sql stable security definer set search_path = ''
as $$
  select array_agg(student_number order by student_number)
  from public.court_voters
  where public.has_permission('view_voter_list');
$$;


-- ===== Access rules =====

alter table public.court_titles enable row level security;
alter table public.court_candidates enable row level security;
alter table public.court_voting enable row level security;
alter table public.court_voters enable row level security;
alter table public.court_totals enable row level security;

-- Remove the full access that Supabase may give, then allow only what is needed.
-- Nobody gets court_voters or court_totals. Only the functions above use them.
revoke all on
  public.court_titles, public.court_candidates, public.court_voting,
  public.court_voters, public.court_totals
  from anon, authenticated;

grant select on public.court_titles, public.court_candidates, public.court_voting
  to authenticated;
grant insert (title, name, sort_order), update (title, name, sort_order), delete
  on public.court_candidates to authenticated;

create policy "Admins read the titles"
on public.court_titles for select to authenticated
using ((select public.is_admin()));

create policy "Admins read the voting switch and code"
on public.court_voting for select to authenticated
using ((select public.is_admin()));

create policy "Admins read candidates"
on public.court_candidates for select to authenticated
using ((select public.is_admin()));

create policy "Admins add candidates"
on public.court_candidates for insert to authenticated
with check ((select public.is_admin()));

create policy "Admins edit candidates"
on public.court_candidates for update to authenticated
using ((select public.is_admin()))
with check ((select public.is_admin()));

create policy "Admins remove candidates"
on public.court_candidates for delete to authenticated
using ((select public.is_admin()));


-- ===== Who can call the functions =====

revoke execute on function public.check_court_code(text) from public, anon, authenticated;
revoke execute on function public.court_ballot(text) from public;
revoke execute on function public.cast_court_vote(text, text, integer, text, text) from public;
revoke execute on function public.open_court_voting() from public, anon;
revoke execute on function public.close_court_voting() from public, anon;
revoke execute on function public.clear_court_votes() from public, anon;
revoke execute on function public.court_results() from public, anon;
revoke execute on function public.court_numbers_that_voted() from public, anon;

-- Voters do not log in, so visitors can call these two. Both need the voting code.
grant execute on function public.court_ballot(text) to anon, authenticated;
grant execute on function public.cast_court_vote(text, text, integer, text, text)
  to anon, authenticated;

grant execute on function public.open_court_voting() to authenticated;
grant execute on function public.close_court_voting() to authenticated;
grant execute on function public.clear_court_votes() to authenticated;
grant execute on function public.court_results() to authenticated;
grant execute on function public.court_numbers_that_voted() to authenticated;
