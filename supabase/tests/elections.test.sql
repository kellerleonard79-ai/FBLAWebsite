-- Tries to break each election rule. Uses the made-up members in seed.sql.
-- Run with: supabase test db
-- Everything is undone at the end, so the tests can run again and again.

begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- Acts as a signed-in member, the same way the website's requests do.
create function pg_temp.sign_in_as(number text) returns void
language plpgsql security definer as $$
begin
  perform set_config('request.jwt.claims', json_build_object(
    'sub', (select id from public.members where student_number = number))::text, true);
end;
$$;

-- Goes back to being the database owner, with nobody signed in.
create function pg_temp.be_the_owner() returns void
language plpgsql as $$
begin
  perform set_config('role', 'postgres', true);
  perform set_config('request.jwt.claims', '', true);
end;
$$;

-- These look up ids for the tests, even for people who may not see the rows.
create function pg_temp.member(number text) returns uuid
language sql security definer as $$
  select id from public.members where student_number = number;
$$;
create function pg_temp.election() returns uuid
language sql security definer as $$
  select id from public.elections where name = 'Test election';
$$;
create function pg_temp.race(title text) returns uuid
language sql security definer as $$
  select id from public.races where position = title and election_id = pg_temp.election();
$$;
create function pg_temp.candidate(number text) returns uuid
language sql security definer as $$
  select id from public.candidates
  where member_id = pg_temp.member(number) and election_id = pg_temp.election();
$$;
create function pg_temp.interview(start time) returns uuid
language sql security definer as $$
  select id from public.interview_times
  where start_time = start and election_id = pg_temp.election();
$$;
create function pg_temp.file(number text) returns text
language sql security definer as $$ select pg_temp.member(number) || '/form.pdf'; $$;

create function pg_temp.apply(title text, number text) returns void
language sql as $$
  select public.save_application(pg_temp.race(title), pg_temp.file(number), true);
$$;

-- Starts with only the rows below, so changes to seed.sql cannot break the tests.
delete from public.candidates;
delete from public.elections;

-- 900020 and 900021 are two more general members. 900022 is a second student admin.
insert into auth.users (id, instance_id, aud, role, email, raw_user_meta_data)
select gen_random_uuid(), '00000000-0000-0000-0000-000000000000', 'authenticated',
  'authenticated', number || '@example.com',
  jsonb_build_object('student_number', number, 'full_name', name, 'grade', grade)
from (values ('900020', 'Nia Nine', 9), ('900021', 'Tia Ten', 10), ('900022', 'Bo Boss', 11))
  as people (number, name, grade);
update public.members set status = 'active' where student_number in ('900020', '900021', '900022');
update public.members set role = 'Admin' where student_number = '900022';

insert into storage.objects (bucket_id, name)
select 'endorsements', id || '/form.pdf' from public.members;


-- ===== People who can manage nothing =====

insert into public.elections (name, filing_deadline, rules) values
  ('Test election', now() + interval '1 day', 'Be kind.');
insert into public.races (election_id, position, voting_grade) values
  (pg_temp.election(), 'Executive President', null),
  (pg_temp.election(), 'Executive Secretary', null),
  (pg_temp.election(), 'Sophomore Class President', 9);
insert into public.interview_times (election_id, interview_date, start_time, end_time) values
  (pg_temp.election(), current_date + 5, '10:00', '10:10'),
  (pg_temp.election(), current_date + 5, '11:00', '11:10'),
  (pg_temp.election(), current_date - 5, '09:00', '09:10');
insert into public.candidates (election_id, race_id, member_id, rules_accepted, endorsement_path)
values (pg_temp.election(), pg_temp.race('Executive President'), pg_temp.member('900008'), true,
  pg_temp.file('900008'));
insert into public.interview_scores values (pg_temp.candidate('900008'), 70, 'Secret notes');
insert into public.election_voters values (pg_temp.election(), pg_temp.member('900008'));

create function pg_temp.manages_nothing(number text, person text) returns setof text
language plpgsql as $$
begin
  perform pg_temp.sign_in_as(number);
  perform set_config('role', 'authenticated', true);
  return next throws_ok(
    $sql$insert into public.elections (name, filing_deadline, rules) values ('x', now(), 'x')$sql$,
    '42501', null, person || ' cannot add an election');
  return next throws_ok(
    $sql$insert into public.races (election_id, position) values (pg_temp.election(), 'Senior Class President')$sql$,
    '42501', null, person || ' cannot add a race');
  return next throws_ok(
    $sql$insert into public.interview_times (election_id, interview_date, start_time, end_time)
      values (pg_temp.election(), current_date, '12:00', '12:10')$sql$,
    '42501', null, person || ' cannot add an interview time');
  return next throws_ok(
    $sql$select public.review_candidate(pg_temp.candidate('900008'), 'Approved')$sql$,
    '42501', null, person || ' cannot review');
  return next throws_ok(
    $sql$select public.save_interview_score(pg_temp.candidate('900008'), 100, '')$sql$,
    '42501', null, person || ' cannot score');
  return next throws_ok(
    'select public.open_voting(pg_temp.election())', '42501', null, person || ' cannot open voting');
  return next throws_ok(
    'select public.close_voting(pg_temp.election())', '42501', null, person || ' cannot close voting');
  return next throws_ok(
    $sql$select public.confirm_winner(pg_temp.candidate('900008'))$sql$,
    '42501', null, person || ' cannot confirm a winner');
  return next throws_ok(
    $sql$select public.undo_winner(pg_temp.race('Executive President'))$sql$,
    '42501', null, person || ' cannot undo a winner');
  return next throws_ok(
    'select * from public.candidate_totals', '42501', null, person || ' cannot read the totals');
  return next is_empty('select * from public.election_results(pg_temp.election())',
    person || ' gets no results');
  return next is(public.election_voter_names(pg_temp.election()), null,
    person || ' cannot see who voted');
  return next is_empty('select * from public.election_voters', person || ' cannot read the voter table');
  return next is_empty('select * from public.interview_scores', person || ' cannot read scores');
  return next is_empty('select * from public.candidates', person || ' cannot read other applications');
  return next is_empty('select * from public.interview_times', person || ' cannot see who booked a time');
  return next is_empty('select * from public.race_winners', person || ' cannot read the winner table');
  return next is_empty(
    $sql$select 1 from storage.objects where bucket_id = 'endorsements'
      and name = pg_temp.file('900008')$sql$, person || ' cannot open someone else''s endorsement');

  -- These have no "returning", so only their own rule can stop them.
  update public.elections set name = 'Hacked';
  delete from public.interview_times;
  update public.races set voting_grade = 12;
  delete from public.races where position <> 'Executive President';
  perform pg_temp.be_the_owner();
  return next is(
    (select count(*)::integer from public.races where voting_grade is distinct from 12), 3,
    person || ' cannot edit or delete races');
  return next is((select name from public.elections), 'Test election', person || ' cannot edit an election');
  return next is((select count(*)::integer from public.interview_times), 3,
    person || ' cannot delete interview times');
end;
$$;

select * from pg_temp.manages_nothing('900005', 'A general member');
select * from pg_temp.manages_nothing('900004', 'A class officer');
select * from pg_temp.manages_nothing('900003', 'An executive officer');
select * from pg_temp.manages_nothing('900007', 'An applicant');
select * from pg_temp.manages_nothing('900012', 'A graduated member');
-- A pending adviser and a pending admin must be treated like anyone else who is pending.
update public.members set status = 'pending' where student_number in ('900001', '900002');
select * from pg_temp.manages_nothing('900001', 'A pending adviser');
select * from pg_temp.manages_nothing('900002', 'A pending admin');
update public.members set status = 'active' where student_number in ('900001', '900002');


-- ===== Visitors and people who may not take part =====

set local role anon;
select throws_ok(format('select * from public.%I', one), '42501', null, 'A visitor cannot read ' || one)
from unnest(array['elections', 'races', 'candidates', 'interview_scores', 'interview_times',
  'election_voters', 'candidate_totals', 'race_winners']) as one;
select throws_ok($$select public.save_application(null, '', true)$$, '42501', null, 'A visitor cannot apply');
select throws_ok('select public.cast_vote(null, null)', '42501', null, 'A visitor cannot vote');
select throws_ok('select public.election_ballot()', '42501', null, 'A visitor cannot get a ballot');
select throws_ok('select public.election_results(null)', '42501', null, 'A visitor cannot get results');
select throws_ok('select public.election_voter_names(null)', '42501', null, 'A visitor cannot see who voted');

select is(has_function_privilege('anon', one, 'execute'), one like 'public.public_candidates%',
  'Visitors may only use public_candidates: ' || one)
from unnest(array[
  'public.can_take_part()', 'public.can_judge_race(uuid)', 'public.race_order(public.races)',
  'public.save_application(uuid, text, boolean)', 'public.open_interview_times(uuid)',
  'public.book_interview(uuid)', 'public.review_candidate(uuid, text)',
  'public.save_interview_score(uuid, integer, text)', 'public.open_voting(uuid)',
  'public.close_voting(uuid)', 'public.election_ballot()', 'public.cast_vote(uuid, uuid[])',
  'public.election_results(uuid)', 'public.undo_winner(uuid)', 'public.confirm_winner(uuid)',
  'public.election_voter_names(uuid)', 'public.public_candidates()'
]) as one;

create function pg_temp.takes_no_part(number text, person text) returns setof text
language plpgsql as $$
begin
  perform pg_temp.sign_in_as(number);
  perform set_config('role', 'authenticated', true);
  return next throws_ok(format('select pg_temp.apply(%L, %L)', 'Executive President', number),
    '42501', null, person || ' cannot apply');
  return next throws_ok($sql$select public.book_interview(pg_temp.interview('10:00'))$sql$,
    '42501', null, person || ' cannot book an interview');
  return next is_empty('select * from public.open_interview_times(pg_temp.election())',
    person || ' sees no interview times');
  return next throws_ok($sql$select public.cast_vote(pg_temp.election(), '{}')$sql$,
    '42501', null, person || ' cannot vote');
  return next throws_ok(format(
    'insert into storage.objects (bucket_id, name) values (%L, %L)', 'endorsements',
    pg_temp.member(number) || '/new.pdf'), '42501', null, person || ' cannot upload an endorsement');
  perform pg_temp.be_the_owner();
end;
$$;
reset role;
select * from pg_temp.takes_no_part('900006', 'A pending member');
select * from pg_temp.takes_no_part('900007', 'An applicant');
select * from pg_temp.takes_no_part('900012', 'A graduated member');
select * from pg_temp.takes_no_part('900001', 'The adviser');

select pg_temp.sign_in_as('900006');
set local role authenticated;
select is_empty('select * from public.elections', 'A pending member cannot read elections');
select is_empty('select * from public.races', 'A pending member cannot read races');


-- ===== Applying =====

select pg_temp.sign_in_as('900005');
select throws_ok(
  $$select public.save_application(pg_temp.race('Executive President'), pg_temp.file('900005'), false)$$,
  'P0001', 'You must accept the rules.', 'Nobody can apply without accepting the rules');
select throws_ok(
  $$select public.save_application(pg_temp.race('Executive President'), pg_temp.file('900005'), null)$$,
  'P0001', 'You must accept the rules.', 'An empty answer does not accept the rules');
select throws_ok(
  $$select public.save_application(pg_temp.race('Executive President'), pg_temp.member('900005') || '/no.pdf', true)$$,
  'P0001', 'Upload your endorsement first.', 'An application needs a file that exists');
select throws_ok(
  $$select public.save_application(pg_temp.race('Executive President'), null, true)$$,
  'P0001', 'Upload your endorsement first.', 'An application needs an endorsement');
select throws_ok(
  $$select pg_temp.apply('Executive President', '900008')$$,
  'P0001', 'Upload your endorsement first.', 'Nobody can use someone else''s endorsement');
select throws_ok(
  $$select public.save_application(gen_random_uuid(), pg_temp.file('900005'), true)$$,
  'P0001', 'This race does not exist anymore.', 'An application needs a real race');
select throws_ok(
  $$insert into public.candidates (election_id, race_id, member_id, status, rules_accepted, endorsement_path)
    values (pg_temp.election(), pg_temp.race('Executive President'), auth.uid(), 'Approved', true, 'x')$$,
  '42501', null, 'Nobody can add an approved application by themselves');
select throws_ok(
  $$select public.book_interview(pg_temp.interview('10:00'))$$, 'P0001',
  'Apply for a position before you book an interview.', 'Only candidates can book an interview');

select lives_ok($$select pg_temp.apply('Executive President', '900005')$$, 'A general member can apply');
select results_eq(
  'select status, changes_used, member_id from public.candidates',
  $$values ('Submitted', 0, pg_temp.member('900005'))$$, 'They see only their own application, waiting for review');
select throws_ok(
  $$update public.candidates set status = 'Approved'$$, '42501', null, 'Candidates cannot approve themselves');
select throws_ok('update public.candidates set changes_used = 0', '42501', null,
  'Candidates cannot reset their changes');
select throws_ok('delete from public.candidates', '42501', null, 'Candidates cannot delete an application');

select lives_ok($$select pg_temp.apply('Executive President', '900005')$$, 'Sending the same position again works');
select is((select changes_used from public.candidates), 0, 'That does not use up a change');
select lives_ok($$select pg_temp.apply('Executive Secretary', '900005')$$, 'A candidate can change positions');
select results_eq('select race_id, changes_used from public.candidates',
  $$values (pg_temp.race('Executive Secretary'), 1)$$, 'It replaces the old position, and counts as a change');
select throws_ok($$select pg_temp.apply('Executive President', '900005')$$,
  'P0001', 'You cannot change your position again.', 'The change limit works');
select lives_ok($$select pg_temp.apply('Executive Secretary', '900005')$$,
  'Someone with no changes left can still replace their file');

-- An admin approves, and then the candidate changes something.
select pg_temp.be_the_owner();
update public.candidates set status = 'Approved' where id = pg_temp.candidate('900005');
select pg_temp.sign_in_as('900005');
set local role authenticated;
select pg_temp.apply('Executive Secretary', '900005');
select is((select status from public.candidates), 'Submitted', 'A changed application needs a new review');

select pg_temp.be_the_owner();
update public.elections set filing_deadline = now();
select pg_temp.sign_in_as('900004');
set local role authenticated;
select throws_ok($$select pg_temp.apply('Executive President', '900004')$$,
  'P0001', 'The filing deadline has passed.', 'Nobody can apply at or after the deadline');
select pg_temp.sign_in_as('900005');
select throws_ok($$select pg_temp.apply('Executive Secretary', '900005')$$,
  'P0001', 'The filing deadline has passed.', 'Nobody can change an application after the deadline');
select pg_temp.be_the_owner();
update public.elections set filing_deadline = now() + interval '1 day';


-- ===== Endorsement files =====

select throws_ok(
  $$insert into public.candidates (election_id, race_id, member_id, rules_accepted, endorsement_path)
    values (pg_temp.election(), pg_temp.race('Executive President'), pg_temp.member('900004'), true,
      pg_temp.member('900003') || '/x.pdf')$$,
  '23514', null, 'An application cannot point at a file in someone else''s folder');
select results_eq(
  $$select public, file_size_limit, allowed_mime_types from storage.buckets where id = 'endorsements'$$,
  $$values (false, 10485760::bigint, array['application/pdf', 'image/jpeg', 'image/png'])$$,
  'Endorsements are private, at most 10 MB, and only PDF, JPG, or PNG');
select policies_are('storage', 'objects', array[
    'Members upload endorsements to their own folder', 'Members open their own endorsements',
    'Admins who are not running in a race open its endorsements',
    'Members delete their own endorsements that are not used'
  ] || (select array_agg(policyname::text) from pg_policies
    where schemaname = 'storage' and policyname not like '%endorsement%'),
  'There is no rule that lets anyone move or write over an endorsement');

select pg_temp.sign_in_as('900005');
set local role authenticated;
select isnt_empty($$select 1 from storage.objects where name = pg_temp.file('900005') and bucket_id = 'endorsements'$$,
  'Candidates can open their own endorsement');
select throws_ok(
  $$insert into storage.objects (bucket_id, name) values ('endorsements', pg_temp.member('900004') || '/x.pdf')$$,
  '42501', null, 'Nobody can upload to someone else''s folder');
select lives_ok(
  $$insert into storage.objects (bucket_id, name) values ('endorsements', pg_temp.member('900005') || '/new.pdf')$$,
  'Members can upload to their own folder');


-- ===== Interviews =====

select results_eq(
  'select start_time from public.open_interview_times(pg_temp.election())',
  $$values ('10:00'::time), ('11:00')$$, 'Candidates see open times that have not passed');
select throws_ok($$select public.book_interview(pg_temp.interview('09:00'))$$,
  'P0001', 'This time is not open anymore. Please choose another one.', 'Nobody can book a time that has passed');
select lives_ok($$select public.book_interview(pg_temp.interview('10:00'))$$, 'A candidate can book a time');
select results_eq('select start_time from public.interview_times', $$values ('10:00'::time)$$,
  'Candidates see only their own booking');
select throws_ok('update public.interview_times set candidate_id = null', '42501', null,
  'Nobody can change a booking directly');

select pg_temp.sign_in_as('900008');
select results_eq(
  'select start_time from public.open_interview_times(pg_temp.election())',
  $$values ('11:00'::time)$$, 'A booked time is not shown to other candidates');
select throws_ok($$select public.book_interview(pg_temp.interview('10:00'))$$,
  'P0001', 'This time is not open anymore. Please choose another one.', 'Two people cannot book the same time');
select public.book_interview(pg_temp.interview('11:00'));
select throws_ok($$select public.book_interview(pg_temp.interview('10:00'))$$,
  'P0001', null, 'Someone who has a time cannot take another person''s');
select results_eq('select start_time from public.interview_times', $$values ('11:00'::time)$$,
  'A refused change keeps the old time');
select pg_temp.be_the_owner();
insert into public.interview_times (election_id, interview_date, start_time, end_time) values
  (pg_temp.election(), current_date + 5, '12:00', '12:10');
select pg_temp.sign_in_as('900008');
set local role authenticated;
select public.book_interview(pg_temp.interview('12:00'));
select results_eq('select start_time from public.interview_times', $$values ('12:00'::time)$$,
  'Booking a new time gives up the old one');
select isnt_empty(
  $$select 1 from public.open_interview_times(pg_temp.election()) where start_time = '11:00'$$,
  'The old time is open again');

select pg_temp.be_the_owner();
update public.candidates set status = 'Rejected' where id = pg_temp.candidate('900008');
select pg_temp.sign_in_as('900008');
set local role authenticated;
select throws_ok($$select public.book_interview(pg_temp.interview('11:00'))$$, 'P0001', null,
  'A rejected candidate cannot book');
select throws_ok($$select pg_temp.apply('Executive Secretary', '900008')$$, 'P0001',
  'This application was not approved, so it cannot change.', 'A rejected candidate cannot apply again');


-- ===== Admins setting up =====

select pg_temp.sign_in_as('900022');
select throws_ok(
  $$insert into public.elections (name, filing_deadline, rules) values ('Second', now(), 'x')$$,
  '23505', null, 'Only one election can be unfinished');
select throws_ok(
  $$insert into public.elections (name, filing_deadline, rules, voting) values ('x', now(), 'x', 'Closed')$$,
  '42501', null, 'An admin cannot set the voting switch while adding');
select throws_ok($$update public.elections set voting = 'Open'$$, '42501', null,
  'An admin cannot set the voting switch directly');
select throws_ok($$update public.elections set name = ' '$$, '23514', null, 'An election needs a name');
select throws_ok($$update public.elections set rules = ' '$$, '23514', null, 'An election needs rules');
select throws_ok('update public.elections set changes_allowed = -1', '23514', null, 'The change limit cannot be negative');
select results_eq(
  $$insert into public.races (election_id, position, voting_grade)
    values (pg_temp.election(), 'Senior Class President', 11) returning voting_grade$$,
  'values (11)', 'An admin can add a race and choose its grade');
select results_eq(
  $$update public.races set voting_grade = null where position = 'Senior Class President' returning voting_grade$$,
  'values (null::integer)', 'An admin can change a race to everyone');
select throws_ok($$update public.races set voting_grade = 8$$, '23514', null, 'A race needs a real grade');
select throws_ok(
  $$update public.races set position = 'Senior Class Secretary' where position = 'Senior Class President'$$,
  '42501', null, 'A race cannot change its position');
select throws_ok(
  $$insert into public.races (election_id, position) values (pg_temp.election(), 'Senior Class President')$$,
  '23505', null, 'An election cannot have the same race twice');
select results_eq(
  $$delete from public.races where position = 'Senior Class President' returning 1$$, 'values (1)',
  'An admin can delete a race that has no applications');
select throws_ok(
  $$delete from public.races where position = 'Executive Secretary'$$, '23503', null,
  'A race with applications cannot be deleted');
select throws_ok('delete from public.elections', '23503', null,
  'An election with applications cannot be deleted');
select throws_ok(
  $$insert into public.interview_times (election_id, interview_date, start_time, end_time)
    values (pg_temp.election(), current_date, '12:00', '11:00')$$,
  '23514', null, 'An interview cannot end before it starts');
select throws_ok(
  $$insert into public.interview_times (election_id, interview_date, start_time, end_time)
    values (pg_temp.election(), current_date + 5, '10:00', '10:30')$$,
  '23505', null, 'The same interview time cannot be added twice');
select throws_ok(
  $$insert into public.interview_times (election_id, interview_date, start_time, end_time, candidate_id)
    values (pg_temp.election(), current_date, '13:00', '13:10', pg_temp.candidate('900008'))$$,
  '42501', null, 'An admin cannot book a time for someone');


-- ===== Reviewing and scoring =====

select lives_ok($$select public.review_candidate(pg_temp.candidate('900008'), 'Approved')$$,
  'An admin can approve a candidate');
select throws_ok($$select public.review_candidate(pg_temp.candidate('900008'), 'Winner')$$,
  '23514', null, 'A status must be real');
select lives_ok($$select public.save_interview_score(pg_temp.candidate('900005'), null, 'Was nervous.')$$,
  'An admin can save notes with no score');
select results_eq(
  $$select score, notes from public.interview_scores where candidate_id = pg_temp.candidate('900005')$$,
  $$values (null::integer, 'Was nervous.')$$, 'A missing score stays empty and is not zero');
select throws_ok($$select public.save_interview_score(pg_temp.candidate('900005'), 101, '')$$,
  '23514', null, 'A score cannot be over 100');
select throws_ok($$insert into public.interview_scores values (pg_temp.candidate('900005'), 5)$$,
  '42501', null, 'Scores cannot be saved directly');
select isnt_empty($$select 1 from storage.objects where name = pg_temp.file('900008') and bucket_id = 'endorsements'$$,
  'An admin can open an endorsement');

select pg_temp.sign_in_as('900005');
select is_empty('select * from public.interview_scores', 'Candidates cannot see their own score');


-- ===== An admin who is running =====

-- 900002 runs against 900008 for president. 900022 is an admin who is not running.
select pg_temp.sign_in_as('900002');
select pg_temp.apply('Executive President', '900002');
select throws_ok($$select public.review_candidate(pg_temp.candidate('900002'), 'Approved')$$,
  '42501', 'You cannot review this race.', 'A running admin cannot approve themselves');
select throws_ok($$select public.review_candidate(pg_temp.candidate('900008'), 'Rejected')$$,
  '42501', 'You cannot review this race.', 'A running admin cannot reject a rival');
select throws_ok($$select public.save_interview_score(pg_temp.candidate('900002'), 100, '')$$,
  '42501', null, 'A running admin cannot score themselves');
select throws_ok($$select public.save_interview_score(pg_temp.candidate('900008'), 0, '')$$,
  '42501', null, 'A running admin cannot score a rival');
select is_empty($$select 1 from public.interview_scores where candidate_id = pg_temp.candidate('900008')$$,
  'A running admin cannot see a rival''s score');
select isnt_empty($$select 1 from public.interview_scores where candidate_id = pg_temp.candidate('900005')$$,
  'A running admin can see scores in other races');
select is_empty($$select 1 from storage.objects where name = pg_temp.file('900008') and bucket_id = 'endorsements'$$,
  'A running admin cannot open a rival''s endorsement');
select is_empty(
  $$update public.races set voting_grade = 12 where position = 'Executive President' returning 1$$,
  'A running admin cannot change who votes in their race');
select lives_ok($$select public.review_candidate(pg_temp.candidate('900005'), 'Approved')$$,
  'A running admin can review a different race');


-- ===== Opening voting =====

select pg_temp.sign_in_as('900022');
select throws_ok('select public.open_voting(pg_temp.election())', 'P0001',
  'Voting cannot open before the filing deadline.', 'Voting cannot open before the deadline');
update public.elections set filing_deadline = now() - interval '1 minute';
select throws_ok('select public.open_voting(pg_temp.election())', 'P0001',
  'Approve or reject every application before you open voting.', 'Every application must be reviewed first');
select throws_ok('select public.close_voting(pg_temp.election())', 'P0001',
  'Voting is not open in this election.', 'Voting cannot close before it opens');
select throws_ok($$select public.confirm_winner(pg_temp.candidate('900008'))$$, 'P0001',
  'A winner can be confirmed only after voting closes.', 'Nobody can win before voting');
select pg_temp.sign_in_as('900005');
select throws_ok($$select public.cast_vote(pg_temp.election(), array[pg_temp.candidate('900008')])$$,
  'P0001', 'Voting is not open.', 'Nobody can vote before voting opens');
select is_empty('select * from public.election_ballot()', 'There is no ballot before voting opens');

-- 900003 also runs for president but is rejected. 900004 runs for sophomore president.
select pg_temp.be_the_owner();
insert into public.candidates
  (election_id, race_id, member_id, status, rules_accepted, endorsement_path)
values
  (pg_temp.election(), pg_temp.race('Executive President'), pg_temp.member('900003'), 'Rejected', true, pg_temp.file('900003')),
  (pg_temp.election(), pg_temp.race('Sophomore Class President'), pg_temp.member('900004'), 'Approved', true, pg_temp.file('900004'));
delete from public.election_voters;

set local role anon;
select results_eq(
  $$select race_position, full_name from public.public_candidates()$$,
  $$values ('Executive President', 'Terry Treasurer'), ('Executive Secretary', 'Glenn General'),
    ('Sophomore Class President', 'Casey Class')$$,
  'Visitors see only approved candidates, in order');

reset role;
select pg_temp.sign_in_as('900022');
set local role authenticated;
select public.review_candidate(pg_temp.candidate('900002'), 'Approved');
select lives_ok('select public.open_voting(pg_temp.election())', 'An admin can open voting');
select throws_ok('select public.open_voting(pg_temp.election())', 'P0001', null, 'Voting cannot open twice');

-- Nothing about the ballot can change now.
select throws_ok($$select public.review_candidate(pg_temp.candidate('900008'), 'Rejected')$$, 'P0001',
  'Applications cannot change after voting opens.', 'The ballot cannot change during voting');
select throws_ok(
  $$insert into public.races (election_id, position) values (pg_temp.election(), 'Senior Class President')$$,
  'P0001', 'Races cannot change after voting opens.', 'A race cannot be added during voting');
select throws_ok('update public.races set voting_grade = 12', 'P0001',
  'Races cannot change after voting opens.', 'A race cannot change grades during voting');
select throws_ok('delete from public.races', 'P0001',
  'Races cannot change after voting opens.', 'A race cannot be deleted during voting');
select is_empty($$update public.elections set filing_deadline = now() + interval '1 day' returning 1$$,
  'The deadline cannot move during voting');
select is_empty('delete from public.elections returning 1', 'An election cannot be deleted during voting');
select pg_temp.be_the_owner();
-- Even if the deadline did move, nobody could apply during voting.
update public.elections set filing_deadline = now() + interval '1 day';
select pg_temp.sign_in_as('900021');
set local role authenticated;
select throws_ok($$select pg_temp.apply('Executive President', '900021')$$, 'P0001',
  'The filing deadline has passed.', 'Nobody can apply during voting');
select pg_temp.be_the_owner();
select throws_ok($$delete from auth.users where id = pg_temp.member('900008')$$, 'P0001',
  'This candidate cannot be deleted until their race has a winner.',
  'Deleting a rival''s account cannot take them off the ballot');


-- ===== Voting =====

create function pg_temp.vote(variadic numbers text[]) returns void
language sql as $$
  select public.cast_vote(pg_temp.election(),
    (select array_agg(pg_temp.candidate(number)) from unnest(numbers) as number));
$$;

select pg_temp.sign_in_as('900020');
set local role authenticated;
select results_eq('select race_position, full_name from public.election_ballot()',
  $$values ('Executive President', 'Alex Admin'), ('Executive President', 'Terry Treasurer'),
    ('Executive Secretary', 'Glenn General'), ('Sophomore Class President', 'Casey Class')$$,
  'A 9th grader''s ballot has everyone''s races and grade 9''s, with no rejected candidates');
select throws_ok($$select public.cast_vote(pg_temp.election(), '{}')$$, 'P0001',
  'Choose at least one candidate.', 'An empty vote is refused');
select throws_ok('select public.cast_vote(pg_temp.election(), null)', 'P0001',
  'Choose at least one candidate.', 'A missing vote is refused');

create function pg_temp.refuses(choices uuid[], rule text) returns text
language sql as $$
  select throws_ok(format('select public.cast_vote(pg_temp.election(), %L)', choices), 'P0001',
    'These choices do not match your ballot. Reload the page and choose again.', rule);
$$;
select pg_temp.refuses(array[pg_temp.candidate('900008'), pg_temp.candidate('900002')],
  'Nobody can choose two candidates in one race');
select pg_temp.refuses(array[pg_temp.candidate('900008'), pg_temp.candidate('900008')],
  'Nobody can vote for the same candidate twice');
select pg_temp.refuses(array[pg_temp.candidate('900003')], 'Nobody can vote for a rejected candidate');
select pg_temp.refuses(array[gen_random_uuid()], 'Nobody can vote for someone who does not exist');
select pg_temp.refuses(array[pg_temp.candidate('900008'), null], 'An empty choice is refused');
select throws_ok(
  $$select public.cast_vote(gen_random_uuid(), array[pg_temp.candidate('900008')])$$,
  'P0001', 'Voting is not open.', 'A vote needs the right election');
select is_empty('select * from public.election_voters', 'A refused vote does not use up someone''s vote');

select lives_ok($$select pg_temp.vote('900008', '900004')$$, 'A member can vote and skip a race');
select throws_ok($$select pg_temp.vote('900002')$$, 'P0001', 'You have already voted.', 'Nobody can vote twice');
select throws_ok($$select pg_temp.vote('900005')$$, 'P0001', 'You have already voted.',
  'Nobody can come back for a race they skipped');
select results_eq('select member_id from public.election_voters',
  $$values (pg_temp.member('900020'))$$, 'Members can see that they voted');
select throws_ok('insert into public.election_voters values (pg_temp.election(), auth.uid())',
  '42501', null, 'Nobody can change the voter list');
select throws_ok('delete from public.election_voters', '42501', null, 'Nobody can remove themselves and vote again');

select pg_temp.sign_in_as('900021');
select pg_temp.refuses(array[pg_temp.candidate('900004')], 'A 10th grader cannot vote in grade 9''s race');
select is_empty($$select 1 from public.election_ballot() where race_position = 'Sophomore Class President'$$,
  'Another grade''s race is not on the ballot');
select throws_ok('update public.members set grade = 9 where id = auth.uid()', '42501', null,
  'Nobody can change their own grade to vote in another race');
select pg_temp.vote('900002');
select is_empty('select * from public.election_voters where member_id <> auth.uid()',
  'Members cannot see who else voted');

select pg_temp.sign_in_as('900002');
select lives_ok($$select pg_temp.vote('900002', '900005')$$, 'A student admin can vote, even for themselves');
select is_empty('select * from public.election_results(pg_temp.election())',
  'A student admin cannot see results while voting is open');
select is(public.election_voter_names(pg_temp.election()), null, 'A student admin cannot see who voted');
select is_empty('select * from public.election_voters where member_id <> auth.uid()',
  'A student admin cannot read the voter table');
select throws_ok('select * from public.candidate_totals', '42501', null, 'A student admin cannot read the totals');
select throws_ok('update public.candidate_totals set votes = 99', '42501', null, 'A student admin cannot change votes');

select pg_temp.sign_in_as('900001');
select is(public.election_voter_names(pg_temp.election()),
  array['Alex Admin', 'Nia Nine', 'Tia Ten'], 'The adviser can see who voted');
select is_empty('select * from public.election_results(pg_temp.election())',
  'The adviser cannot see results while voting is open');
select throws_ok('select * from public.candidate_totals', '42501', null, 'The adviser cannot read the totals table');

select pg_temp.be_the_owner();
select columns_are('public', 'election_voters', array['election_id', 'member_id'],
  'Who voted is saved with no time and no choices');
select columns_are('public', 'candidate_totals', array['candidate_id', 'votes'],
  'Votes are saved only as totals, with no member');


-- ===== Results =====

-- One more vote for 900008 makes a tie: two votes each for president.
select pg_temp.sign_in_as('900003');
set local role authenticated;
select pg_temp.vote('900008');

select pg_temp.sign_in_as('900002');
select throws_ok($$select public.confirm_winner(pg_temp.candidate('900005'))$$, 'P0001',
  'A winner can be confirmed only after voting closes.', 'Nobody can win while voting is open');
select lives_ok('select public.close_voting(pg_temp.election())', 'An admin can close voting');
select is_empty(
  $$select 1 from public.election_results(pg_temp.election()) where race_id = pg_temp.race('Executive President')$$,
  'A running admin cannot count their own race');
select isnt_empty('select 1 from public.election_results(pg_temp.election())',
  'A running admin can count other races');
select throws_ok($$select public.confirm_winner(pg_temp.candidate('900002'))$$, '42501', null,
  'A running admin cannot confirm themselves');
select throws_ok($$select public.confirm_winner(pg_temp.candidate('900008'))$$, '42501', null,
  'A running admin cannot confirm a rival');

select pg_temp.sign_in_as('900021');
select throws_ok($$select pg_temp.vote('900005')$$, 'P0001', 'Voting is not open.', 'Nobody can vote after voting closes');
select pg_temp.sign_in_as('900022');
select throws_ok('select public.open_voting(pg_temp.election())', 'P0001', null, 'Voting can never open again');
select is_empty('select * from public.public_candidates()', 'A finished election leaves the public list');
select results_eq(
  $$select full_name, votes from public.election_results(pg_temp.election())
    where race_id = pg_temp.race('Executive President')$$,
  $$values ('Alex Admin', 2), ('Terry Treasurer', 2)$$, 'An admin sees every candidate''s votes');


-- ===== Winners =====

create function pg_temp.job(number text) returns text
language sql security definer as $$
  select role || ', ' || coalesce(position, 'none') from public.members where student_number = number;
$$;

select throws_ok($$select public.confirm_winner(pg_temp.candidate('900003'))$$, 'P0001',
  'Only a candidate with the most votes can win.', 'A rejected candidate cannot win');
select throws_ok('select public.confirm_winner(gen_random_uuid())', 'P0001', null, 'A winner must be a real candidate');
select throws_ok($$insert into public.race_winners values (pg_temp.race('Executive President'), pg_temp.candidate('900008'))$$,
  '42501', null, 'Winners cannot be saved directly');

-- The first tied candidate is an admin, and stays one. The second is the treasurer.
select lives_ok($$select public.confirm_winner(pg_temp.candidate('900002'))$$, 'In a tie, an admin can pick one');
select is(pg_temp.job('900002'), 'Admin, Executive President', 'The winner gets the position');
select pg_temp.sign_in_as('900008');
select is_empty('select * from public.race_winners', 'Members cannot read the winner table');
select pg_temp.sign_in_as('900022');
select lives_ok($$select public.confirm_winner(pg_temp.candidate('900008'))$$, 'In a tie, an admin can pick the other');
select is(pg_temp.job('900002'), 'Admin, none', 'Picking a new winner takes the position from the first');
select is(pg_temp.job('900008'), 'Executive Officer, Executive President', 'The new winner has it instead');
select is((select count(*)::integer from public.race_winners), 1, 'A race has only one winner');
select lives_ok($$select public.undo_winner(pg_temp.race('Executive President'))$$, 'A winner can be undone');
select is(pg_temp.job('900008'), 'Executive Officer, Executive Treasurer', 'Undoing gives back the old position');
select throws_ok($$select public.undo_winner(pg_temp.race('Executive President'))$$, 'P0001',
  'This race has no winner to undo.', 'There must be a winner to undo');

select public.confirm_winner(pg_temp.candidate('900005'));
select is(pg_temp.job('900005'), 'Executive Officer, Executive Secretary', 'A general member gets the new role');
select public.undo_winner(pg_temp.race('Executive Secretary'));
select is(pg_temp.job('900005'), 'General Member, none', 'Undoing also takes away the new role');

select pg_temp.be_the_owner();
update public.members set status = 'graduated' where student_number = '900005';
select pg_temp.sign_in_as('900022');
set local role authenticated;
select throws_ok($$select public.confirm_winner(pg_temp.candidate('900005'))$$, 'P0001', null,
  'Someone who is not active cannot win');
select is_empty('select 1 from public.race_winners', 'A refused winner is not saved');

-- Without a tie, the interview score must not matter. 900004 has 1 vote, and 900021
-- has none but a perfect score.
select pg_temp.be_the_owner();
alter table public.races disable trigger check_race_can_change;
insert into public.candidates
  (election_id, race_id, member_id, status, rules_accepted, endorsement_path)
values (pg_temp.election(), pg_temp.race('Sophomore Class President'), pg_temp.member('900021'),
  'Approved', true, pg_temp.file('900021'));
select pg_temp.sign_in_as('900022');
set local role authenticated;
select public.save_interview_score(pg_temp.candidate('900021'), 100, '');
select throws_ok($$select public.confirm_winner(pg_temp.candidate('900021'))$$, 'P0001',
  'Only a candidate with the most votes can win.', 'A high interview score does not win');
select lives_ok($$select public.confirm_winner(pg_temp.candidate('900004'))$$, 'The most votes wins');
-- An admin gives them a different position by hand. Undoing must not erase it.
update public.members set position = 'Senior Class President' where student_number = '900004';
select public.undo_winner(pg_temp.race('Sophomore Class President'));
select is(pg_temp.job('900004'), 'Class Officer, Senior Class President',
  'Undoing keeps a position that an admin gave later');


-- ===== The next election =====

select lives_ok(
  $$insert into public.elections (name, filing_deadline, rules) values ('Next', now() + interval '1 day', 'x')$$,
  'A new election can start after the last one closes');
select pg_temp.be_the_owner();
insert into public.races (election_id, position)
select id, 'Executive President' from public.elections where name = 'Next';
set local role anon;
select results_eq('select election_name, race_position, full_name from public.public_candidates()',
  $$values ('Next', 'Executive President', null::text)$$, 'Old candidates do not carry over');

reset role;
select * from finish();
rollback;
