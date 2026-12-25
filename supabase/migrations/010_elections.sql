-- Creates Elections: applying for a position, interviews, voting, and winners.
--
-- A vote must never lead back to a member. So who voted and the votes are in
-- separate tables, and votes are only saved as totals. Neither table has a time.
--
-- view_meetings, manage_elections, and view_voter_list come from
-- 001_members_and_roles.sql.


-- ===== Tables =====

create table public.elections (
  id uuid primary key default gen_random_uuid(),
  -- '\S' means at least one character that is not a space.
  name text not null check (name ~ '\S'),
  filing_deadline timestamptz not null,
  -- What everyone must accept before they can apply.
  rules text not null check (rules ~ '\S'),
  -- How many times someone may switch to a different position.
  changes_allowed integer not null default 1 check (changes_allowed between 0 and 10),
  -- Only open_voting and close_voting change this.
  voting text not null default 'Not open yet'
    check (voting in ('Not open yet', 'Open', 'Closed')),
  added_at timestamptz not null default now()
);

-- Only one election can be unfinished. The Apply and Vote page always shows the
-- newest one, so applications from an old election can never show up in a new one.
create unique index one_election_at_a_time on public.elections ((true))
where voting <> 'Closed';

-- One position that people are running for.
create table public.races (
  id uuid primary key default gen_random_uuid(),
  election_id uuid not null references public.elections (id) on delete cascade,
  position text not null references public.positions (title),
  -- Empty means everyone votes in this race.
  voting_grade integer check (voting_grade between 9 and 12),
  unique (election_id, position),
  -- The candidates table needs this for its link to both columns.
  unique (id, election_id)
);

create table public.candidates (
  id uuid primary key default gen_random_uuid(),
  election_id uuid not null,
  race_id uuid not null,
  member_id uuid not null references public.members (id) on delete cascade,
  status text not null default 'Submitted'
    check (status in ('Submitted', 'Approved', 'Rejected')),
  rules_accepted boolean not null check (rules_accepted),
  -- Where the file is in storage. "unique" stops two people from sharing a file.
  endorsement_path text not null unique,
  changes_used integer not null default 0,
  -- A member can run for only one position in each election.
  unique (election_id, member_id),
  -- The race_winners table needs this for its link to both columns.
  unique (race_id, id),
  -- Makes sure the race belongs to the election. There is no "on delete cascade",
  -- so a race or election that has applications cannot be deleted.
  foreign key (race_id, election_id) references public.races (id, election_id),
  constraint file_is_in_own_folder
    check (starts_with(endorsement_path, member_id::text || '/'))
);

-- Separate from the candidates table, so candidates can read their application but
-- not their score. No row, or an empty score, means there is no score yet.
create table public.interview_scores (
  candidate_id uuid primary key references public.candidates (id) on delete cascade,
  score integer check (score between 0 and 100),
  notes text not null default ''
);

create table public.interview_times (
  id uuid primary key default gen_random_uuid(),
  election_id uuid not null references public.elections (id) on delete cascade,
  interview_date date not null,
  start_time time not null,
  end_time time not null check (end_time > start_time),
  -- Who booked it. "unique" stops a candidate from booking two times.
  candidate_id uuid unique references public.candidates (id) on delete set null,
  -- Stops the same time from being added twice.
  unique (election_id, interview_date, start_time)
);

-- Who voted, and nothing else. The primary key stops anyone from voting twice, even
-- if two votes arrive at the same moment.
create table public.election_voters (
  election_id uuid not null references public.elections (id) on delete cascade,
  member_id uuid not null references public.members (id) on delete cascade,
  primary key (election_id, member_id)
);

-- How many votes each candidate has. A candidate with no votes has no row.
create table public.candidate_totals (
  candidate_id uuid primary key references public.candidates (id) on delete cascade,
  votes integer not null
);

-- The primary key means a race can never have two winners.
create table public.race_winners (
  race_id uuid primary key references public.races (id),
  candidate_id uuid not null,
  -- What the winner was before, so undoing a winner can put it back.
  position_before text references public.positions (title),
  -- Makes sure the winner ran in this race.
  foreign key (race_id, candidate_id)
    references public.candidates (race_id, id) on delete cascade
);

-- Makes it fast to find one member's applications and votes.
create index on public.candidates (member_id);
create index on public.election_voters (member_id);


-- ===== Permission checks =====

-- "security definer" lets the functions in this file read and save rows that the
-- person asking cannot, so each one checks permission itself.

-- Everyone who can see meetings may apply and vote, except the adviser, who is not
-- a student. Pending members have no permissions, so they cannot.
create function public.can_take_part()
returns boolean
language sql stable security definer set search_path = ''
as $$
  select public.has_permission('view_meetings') and exists (
    select 1 from public.members where id = auth.uid() and not is_adviser
  );
$$;

-- An admin who is running may not judge their own race. That means no reviewing,
-- scoring, counting, or confirming, for themselves or for their rivals.
create function public.can_judge_race(which_race uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select public.has_permission('manage_elections') and not exists (
    select 1 from public.candidates
    where race_id = which_race and member_id = auth.uid()
  );
$$;


-- ===== Order of the races =====

-- Executive officers go first, then the oldest class. The website asks for this
-- like a column: select("*, race_order")
create function public.race_order(race public.races)
returns integer
language sql stable set search_path = ''
as $$
  select sort_order + 100 * array_position(
    array['Executive', 'Senior', 'Junior', 'Sophomore', 'Freshman'], group_name
  )
  from public.positions where title = race.position;
$$;


-- ===== Applying =====

-- The only way to add or change an application, so nothing can get around the
-- deadline or the limit on changing positions.
create function public.save_application(
  which_race uuid, endorsement text, accepts_rules boolean
)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  election public.elections;
  application public.candidates;
begin
  if not public.can_take_part() then
    raise exception 'You cannot apply for a position.' using errcode = '42501';
  end if;

  -- "for share" makes opening the voting wait until this is saved.
  select elections.* into election
  from public.elections
  join public.races on races.election_id = elections.id
  where races.id = which_race
  for share of elections;
  if not found then
    raise exception 'This race does not exist anymore.';
  end if;

  if now() >= election.filing_deadline or election.voting <> 'Not open yet' then
    raise exception 'The filing deadline has passed.';
  end if;
  -- "is not true" also refuses an empty answer.
  if accepts_rules is not true then
    raise exception 'You must accept the rules.';
  end if;
  if not exists (
    select 1 from storage.objects
    where bucket_id = 'endorsements' and name = endorsement
      and starts_with(name, auth.uid()::text || '/')
  ) then
    raise exception 'Upload your endorsement first.';
  end if;

  select * into application from public.candidates
  where election_id = election.id and member_id = auth.uid()
  for update;
  if not found then
    insert into public.candidates
      (election_id, race_id, member_id, rules_accepted, endorsement_path)
    values (election.id, which_race, auth.uid(), true, endorsement);
    return;
  end if;

  if application.status = 'Rejected' then
    raise exception 'This application was not approved, so it cannot change.';
  end if;
  if application.race_id <> which_race then
    if application.changes_used >= election.changes_allowed then
      raise exception 'You cannot change your position again.';
    end if;
    application.changes_used := application.changes_used + 1;
  end if;

  -- An admin must look at the changes, so it goes back to Submitted.
  update public.candidates
  set race_id = which_race, endorsement_path = endorsement, status = 'Submitted',
    changes_used = application.changes_used
  where id = application.id;
end;
$$;


-- ===== Interviews =====

-- The times a candidate can still book. It never says who booked the others.
-- Interview times are school times, so compare them with the time at school.
create function public.open_interview_times(which_election uuid)
returns table (id uuid, interview_date date, start_time time, end_time time)
language sql stable security definer set search_path = ''
as $$
  select times.id, times.interview_date, times.start_time, times.end_time
  from public.interview_times as times
  where times.election_id = which_election
    and times.candidate_id is null
    and times.interview_date + times.start_time > now() at time zone 'America/Chicago'
    and public.can_take_part()
  order by times.interview_date, times.start_time;
$$;

-- Books a time for the person asking, and gives up the one they had before.
create function public.book_interview(which_time uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  application public.candidates;
begin
  if not public.can_take_part() then
    raise exception 'You cannot book an interview.' using errcode = '42501';
  end if;

  select candidates.* into application
  from public.candidates
  join public.interview_times on interview_times.election_id = candidates.election_id
  where interview_times.id = which_time and candidates.member_id = auth.uid();
  if not found then
    raise exception 'Apply for a position before you book an interview.';
  end if;
  if application.status = 'Rejected' then
    raise exception 'This application was not approved, so it cannot change.';
  end if;

  update public.interview_times set candidate_id = null
  where candidate_id = application.id;

  -- If two people choose the same time, only the first one finds it empty. The
  -- error undoes the update above, so the other person keeps their old time.
  update public.interview_times set candidate_id = application.id
  where id = which_time
    and candidate_id is null
    and id in (
      select open_times.id
      from public.open_interview_times(application.election_id) as open_times
    );
  if not found then
    raise exception 'This time is not open anymore. Please choose another one.';
  end if;
end;
$$;


-- ===== Reviewing and scoring =====

create function public.review_candidate(which_candidate uuid, new_status text)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  candidate public.candidates;
begin
  -- "for share" makes opening the voting wait, so the ballot cannot change after it.
  perform 1 from public.elections
  where id = (select election_id from public.candidates where id = which_candidate)
    and voting = 'Not open yet'
  for share;
  if not found then
    raise exception 'Applications cannot change after voting opens.';
  end if;

  -- "for update" stops the candidate from changing races until this is done.
  select * into candidate from public.candidates where id = which_candidate for update;
  if not public.can_judge_race(candidate.race_id) then
    raise exception 'You cannot review this race.' using errcode = '42501';
  end if;

  update public.candidates set status = new_status where id = which_candidate;
end;
$$;

-- Scores are only for admins to look at. Nothing here uses them to pick a winner.
create function public.save_interview_score(
  which_candidate uuid, new_score integer, new_notes text
)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not public.can_judge_race(
    (select race_id from public.candidates where id = which_candidate)
  ) then
    raise exception 'You cannot score this race.' using errcode = '42501';
  end if;

  insert into public.interview_scores (candidate_id, score, notes)
  values (which_candidate, new_score, new_notes)
  on conflict (candidate_id) do update set score = new_score, notes = new_notes;
end;
$$;


-- ===== Opening and closing the voting =====

create function public.open_voting(which_election uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  election public.elections;
begin
  if not public.has_permission('manage_elections') then
    raise exception 'You cannot open voting.' using errcode = '42501';
  end if;

  select * into election from public.elections
  where id = which_election and voting = 'Not open yet'
  for update;
  if not found then
    raise exception 'Voting already opened in this election.';
  end if;
  if now() < election.filing_deadline then
    raise exception 'Voting cannot open before the filing deadline.';
  end if;
  -- Otherwise someone could be left off the ballot by accident.
  if exists (
    select 1 from public.candidates
    where election_id = which_election and status = 'Submitted'
  ) then
    raise exception 'Approve or reject every application before you open voting.';
  end if;

  update public.elections set voting = 'Open' where id = which_election;
end;
$$;

-- Closing is final. If voting could open again, someone could check the totals
-- before and after one member votes, and see who that member chose.
create function public.close_voting(which_election uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not public.has_permission('manage_elections') then
    raise exception 'You cannot close voting.' using errcode = '42501';
  end if;

  update public.elections set voting = 'Closed'
  where id = which_election and voting = 'Open';
  if not found then
    raise exception 'Voting is not open in this election.';
  end if;
end;
$$;

-- After voting opens, a race cannot be added, changed, or deleted.
create function public.check_race_can_change()
returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  voting_now text;
begin
  -- There is no "new" row when a race is deleted, and no "old" row when one is added.
  select voting into voting_now from public.elections
  where id = coalesce(new.election_id, old.election_id)
  for share;
  if voting_now <> 'Not open yet' then
    raise exception 'Races cannot change after voting opens.';
  end if;
  return coalesce(new, old);
end;
$$;

create trigger check_race_can_change
before insert or update or delete on public.races
for each row execute function public.check_race_can_change();


-- ===== Voting =====

-- The races that the person asking may vote in, and the approved candidates. It is
-- empty when voting is not open. A member's grade comes from their profile, which
-- they cannot change.
create function public.election_ballot()
returns table (race_id uuid, race_position text, candidate_id uuid, full_name text)
language sql stable security definer set search_path = ''
as $$
  select races.id, races.position, candidates.id, members.full_name
  from public.elections
  join public.races on races.election_id = elections.id
  join public.candidates on candidates.race_id = races.id
  join public.members on members.id = candidates.member_id
  where elections.voting = 'Open'
    and candidates.status = 'Approved'
    and public.can_take_part()
    and (
      races.voting_grade is null
      or races.voting_grade = (select grade from public.members where id = auth.uid())
    )
  order by public.race_order(races), members.full_name, candidates.id;
$$;

-- Saves one member's vote. An error anywhere undoes all of it, so nobody is ever
-- marked as voted without their vote being counted.
create function public.cast_vote(which_election uuid, choices uuid[])
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  races_found integer;
begin
  if not public.can_take_part() then
    raise exception 'You cannot vote.' using errcode = '42501';
  end if;

  -- "for share" makes closing wait until votes that are being saved are done, so
  -- the results cannot change afterward.
  perform 1 from public.elections
  where id = which_election and voting = 'Open'
  for share;
  if not found then
    raise exception 'Voting is not open.';
  end if;

  if coalesce(cardinality(choices), 0) = 0 then
    raise exception 'Choose at least one candidate.';
  end if;

  -- Every choice must be on this member's own ballot, and in a different race. So
  -- there must be as many races as choices.
  select count(distinct ballot.race_id) into races_found
  from public.election_ballot() as ballot
  where ballot.candidate_id = any (choices);
  if races_found <> cardinality(choices) then
    raise exception 'These choices do not match your ballot. Reload the page and choose again.';
  end if;

  insert into public.election_voters (election_id, member_id)
  values (which_election, auth.uid())
  on conflict do nothing;
  if not found then
    raise exception 'You have already voted.';
  end if;

  -- Adds one vote to each choice. The first vote for a candidate adds their row.
  insert into public.candidate_totals (candidate_id, votes)
  select choice, 1 from unnest(choices) as choice
  -- Always the same order, so two votes at once cannot block each other.
  order by choice
  on conflict (candidate_id) do update set votes = candidate_totals.votes + 1;
end;
$$;


-- ===== Results and winners =====

-- Every candidate's votes. It is empty until voting closes, and it leaves out a race
-- that the person asking is running in.
create function public.election_results(which_election uuid)
returns table (race_id uuid, candidate_id uuid, full_name text, votes integer)
language sql stable security definer set search_path = ''
as $$
  select candidates.race_id, candidates.id, members.full_name,
    coalesce(candidate_totals.votes, 0)
  from public.elections
  join public.candidates on candidates.election_id = elections.id
  join public.members on members.id = candidates.member_id
  -- "left join" keeps candidates who have no votes.
  left join public.candidate_totals on candidate_totals.candidate_id = candidates.id
  where elections.id = which_election
    and elections.voting = 'Closed'
    and candidates.status = 'Approved'
    and public.can_judge_race(candidates.race_id)
  order by coalesce(candidate_totals.votes, 0) desc, members.full_name;
$$;

-- Removes a race's winner, and gives them back the position they had before. The
-- trigger in 001_members_and_roles.sql changes their role to match.
create function public.undo_winner(which_race uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  winner public.race_winners;
begin
  if not public.can_judge_race(which_race) then
    raise exception 'You cannot change the winner of this race.' using errcode = '42501';
  end if;

  delete from public.race_winners where race_id = which_race returning * into winner;
  if not found then
    raise exception 'This race has no winner to undo.';
  end if;

  update public.members set position = winner.position_before
  where id = (select member_id from public.candidates where id = winner.candidate_id)
    -- If an admin has given them a different position since then, keep that one.
    and position = (select races.position from public.races where races.id = which_race);
end;
$$;

-- Makes a candidate the winner, and gives them the position. The candidate with the
-- most votes wins. If there is a tie, the admin picks one of the tied candidates.
create function public.confirm_winner(which_candidate uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  candidate public.candidates;
  most_votes integer;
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

  insert into public.race_winners (race_id, candidate_id, position_before)
  select candidate.race_id, candidate.id, members.position
  from public.members where members.id = candidate.member_id;

  update public.members
  set position = (select races.position from public.races where races.id = candidate.race_id)
  where id = candidate.member_id and status = 'active';
  if not found then
    raise exception 'This candidate''s account is not active, so they cannot win.';
  end if;
end;
$$;

-- Deleting an account also deletes that member's application. This stops anyone from
-- changing a result that way before the winner is confirmed.
create function public.keep_candidates_until_confirmed()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if old.status = 'Approved'
    and exists (
      select 1 from public.elections
      where id = old.election_id and voting <> 'Not open yet'
    )
    and not exists (select 1 from public.race_winners where race_id = old.race_id)
  then
    raise exception 'This candidate cannot be deleted until their race has a winner.';
  end if;
  return old;
end;
$$;

create trigger keep_candidates_until_confirmed
before delete on public.candidates
for each row execute function public.keep_candidates_until_confirmed();


-- ===== For the adviser =====

-- The names of everyone who voted, as one list. Supabase sends at most 1,000 rows at
-- a time, but a list counts as one row. It checks view_voter_list and never
-- is_admin(), because student admins must not see this.
create function public.election_voter_names(which_election uuid)
returns text[]
language sql stable security definer set search_path = ''
as $$
  select array_agg(members.full_name order by members.full_name)
  from public.election_voters
  join public.members on members.id = election_voters.member_id
  where election_voters.election_id = which_election
    and public.has_permission('view_voter_list');
$$;


-- ===== For visitors =====

-- The approved candidates in the election that is going on now. A race with nobody
-- approved still gets one row, with an empty name.
create function public.public_candidates()
returns table (election_name text, race_position text, full_name text)
language sql stable security definer set search_path = ''
as $$
  select elections.name, races.position, members.full_name
  from public.elections
  join public.races on races.election_id = elections.id
  left join public.candidates
    on candidates.race_id = races.id and candidates.status = 'Approved'
  left join public.members on members.id = candidates.member_id
  where elections.voting <> 'Closed'
  order by public.race_order(races), members.full_name;
$$;


-- ===== Access rules =====

alter table public.elections enable row level security;
alter table public.races enable row level security;
alter table public.candidates enable row level security;
alter table public.interview_scores enable row level security;
alter table public.interview_times enable row level security;
alter table public.election_voters enable row level security;
alter table public.candidate_totals enable row level security;
alter table public.race_winners enable row level security;

-- Remove the full access that Supabase may give, then allow only what is needed.
-- candidate_totals gets nothing back. Only the functions above use it.
revoke all on
  public.elections, public.races, public.candidates, public.interview_scores,
  public.interview_times, public.election_voters, public.candidate_totals,
  public.race_winners
  from anon, authenticated;

-- "voting" is left out, so only the functions above can change it.
grant select, delete on public.elections to authenticated;
grant insert (name, filing_deadline, rules, changes_allowed),
  update (name, filing_deadline, rules, changes_allowed)
  on public.elections to authenticated;

-- The position is left out of update, because people may have already applied for it.
grant select, delete on public.races to authenticated;
grant insert (election_id, position, voting_grade), update (voting_grade)
  on public.races to authenticated;

-- candidate_id is left out, so only book_interview can book a time.
grant select, delete on public.interview_times to authenticated;
grant insert (election_id, interview_date, start_time, end_time)
  on public.interview_times to authenticated;

-- These are read-only here. The functions above save them.
grant select on
  public.candidates, public.interview_scores, public.election_voters, public.race_winners
  to authenticated;

create policy "People with view_meetings read elections"
on public.elections for select to authenticated
using ((select public.has_permission('view_meetings')));

create policy "People with manage_elections add elections"
on public.elections for insert to authenticated
with check ((select public.has_permission('manage_elections')));

create policy "People with manage_elections edit elections before voting opens"
on public.elections for update to authenticated
using ((select public.has_permission('manage_elections')) and voting = 'Not open yet')
with check ((select public.has_permission('manage_elections')));

create policy "People with manage_elections delete unopened elections"
on public.elections for delete to authenticated
using ((select public.has_permission('manage_elections')) and voting = 'Not open yet');

create policy "People with view_meetings read races"
on public.races for select to authenticated
using ((select public.has_permission('view_meetings')));

create policy "People with manage_elections add races"
on public.races for insert to authenticated
with check ((select public.has_permission('manage_elections')));

create policy "Admins who are not running in a race edit it"
on public.races for update to authenticated
using (public.can_judge_race(id))
with check (public.can_judge_race(id));

create policy "Admins who are not running in a race delete it"
on public.races for delete to authenticated
using (public.can_judge_race(id));

create policy "Members read their own application and managers read all"
on public.candidates for select to authenticated
using (
  (select public.has_permission('manage_elections'))
  or (member_id = (select auth.uid()) and (select public.can_take_part()))
);

create policy "Admins who are not running in a race read its scores"
on public.interview_scores for select to authenticated
using (
  exists (
    select 1 from public.candidates
    where candidates.id = candidate_id and public.can_judge_race(candidates.race_id)
  )
);

create policy "Members read their own interview time and managers read all"
on public.interview_times for select to authenticated
using (
  (select public.has_permission('manage_elections'))
  or (
    (select public.can_take_part())
    and candidate_id in (
      select candidates.id from public.candidates
      where candidates.member_id = (select auth.uid())
    )
  )
);

create policy "People with manage_elections add interview times"
on public.interview_times for insert to authenticated
with check ((select public.has_permission('manage_elections')));

create policy "People with manage_elections delete interview times"
on public.interview_times for delete to authenticated
using ((select public.has_permission('manage_elections')));

-- Lets the page tell members that they have voted. Nobody can read other people's
-- rows, not even admins. The adviser uses election_voter_names.
create policy "Members see if they voted"
on public.election_voters for select to authenticated
using (member_id = (select auth.uid()) and (select public.can_take_part()));

create policy "People with manage_elections read the winners"
on public.race_winners for select to authenticated
using ((select public.has_permission('manage_elections')));


-- ===== Endorsement files =====

-- "public = false" means a file only opens with a private link. The size limit is
-- 10 MB, written in bytes.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('endorsements', 'endorsements', false, 10485760, array[
  'application/pdf', 'image/jpeg', 'image/png'
]);

create policy "Members upload endorsements to their own folder"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'endorsements'
  and (select public.can_take_part())
  and starts_with(name, (select auth.uid())::text || '/')
);

create policy "Members open their own endorsements"
on storage.objects for select to authenticated
using (
  bucket_id = 'endorsements'
  and (select public.can_take_part())
  and starts_with(name, (select auth.uid())::text || '/')
);

create policy "Admins who are not running in a race open its endorsements"
on storage.objects for select to authenticated
using (
  bucket_id = 'endorsements'
  and exists (
    select 1 from public.candidates
    where candidates.endorsement_path = name and public.can_judge_race(candidates.race_id)
  )
);

-- A file that an application uses must stay, so only an old one can be deleted.
create policy "Members delete their own endorsements that are not used"
on storage.objects for delete to authenticated
using (
  bucket_id = 'endorsements'
  and (select public.can_take_part())
  and starts_with(name, (select auth.uid())::text || '/')
  and not exists (select 1 from public.candidates where candidates.endorsement_path = name)
);

-- There is no update rule, so nobody can move a file or write over one.


-- ===== Who can call the functions =====

revoke execute on function public.check_race_can_change() from public, anon, authenticated;
revoke execute on function public.keep_candidates_until_confirmed()
  from public, anon, authenticated;
revoke execute on function public.can_take_part() from public, anon;
revoke execute on function public.can_judge_race(uuid) from public, anon;
revoke execute on function public.race_order(public.races) from public, anon;
revoke execute on function public.save_application(uuid, text, boolean) from public, anon;
revoke execute on function public.open_interview_times(uuid) from public, anon;
revoke execute on function public.book_interview(uuid) from public, anon;
revoke execute on function public.review_candidate(uuid, text) from public, anon;
revoke execute on function public.save_interview_score(uuid, integer, text) from public, anon;
revoke execute on function public.open_voting(uuid) from public, anon;
revoke execute on function public.close_voting(uuid) from public, anon;
revoke execute on function public.election_ballot() from public, anon;
revoke execute on function public.cast_vote(uuid, uuid[]) from public, anon;
revoke execute on function public.election_results(uuid) from public, anon;
revoke execute on function public.undo_winner(uuid) from public, anon;
revoke execute on function public.confirm_winner(uuid) from public, anon;
revoke execute on function public.election_voter_names(uuid) from public, anon;
revoke execute on function public.public_candidates() from public;

grant execute on function public.can_take_part() to authenticated;
grant execute on function public.can_judge_race(uuid) to authenticated;
grant execute on function public.race_order(public.races) to authenticated;
grant execute on function public.save_application(uuid, text, boolean) to authenticated;
grant execute on function public.open_interview_times(uuid) to authenticated;
grant execute on function public.book_interview(uuid) to authenticated;
grant execute on function public.review_candidate(uuid, text) to authenticated;
grant execute on function public.save_interview_score(uuid, integer, text) to authenticated;
grant execute on function public.open_voting(uuid) to authenticated;
grant execute on function public.close_voting(uuid) to authenticated;
grant execute on function public.election_ballot() to authenticated;
grant execute on function public.cast_vote(uuid, uuid[]) to authenticated;
grant execute on function public.election_results(uuid) to authenticated;
grant execute on function public.undo_winner(uuid) to authenticated;
grant execute on function public.confirm_winner(uuid) to authenticated;
grant execute on function public.election_voter_names(uuid) to authenticated;
grant execute on function public.public_candidates() to anon, authenticated;
