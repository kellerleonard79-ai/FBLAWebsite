-- Tries to break each homecoming court rule. Uses the made-up members in seed.sql.
-- Run with: supabase test db
-- Everything is undone at the end, so the tests can run again and again.

begin;
create extension if not exists pgtap with schema extensions;
select plan(100);

-- Acts as a signed-in member, the same way the website's requests do.
-- Run "reset role" first, because members cannot look up other members.
create function pg_temp.sign_in_as(number text) returns void
language plpgsql as $$
declare
  member_id uuid := (select id from public.members where student_number = number);
begin
  perform set_config('request.jwt.claims', json_build_object('sub', member_id)::text, true);
  perform set_config('role', 'authenticated', true);
end;
$$;

-- Goes back to being a visitor, like the voting laptop.
create function pg_temp.be_a_visitor() returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '', true);
  perform set_config('role', 'anon', true);
end;
$$;

-- Starts with only the rows below, so changes to seed.sql cannot break the tests.
delete from public.court_totals;
delete from public.court_voters;
delete from public.court_candidates;
update public.court_voting set is_open = false, voting_code = null;
insert into public.court_candidates (title, name, sort_order) values
  ('Count', 'Zed', 1), ('Count', 'Abe', 2), ('Countess', 'Cora', 1),
  ('Countess', 'Cleo', 2), ('King', 'Ken', 1), ('Queen', 'Quinn', 1), ('Duke', 'Dan', 1);


-- ===== The titles =====

select results_eq(
  'select title, grade from public.court_titles order by grade, list_number',
  $$values ('Count', 9), ('Countess', 9), ('Duke', 10), ('Duchess', 10),
    ('Prince', 11), ('Princess', 11), ('King', 12), ('Queen', 12)$$,
  'Each grade has its two titles');


-- ===== People who can manage nothing =====

-- Tries everything as the person who is signed in. A blocked read, update, or
-- delete gives an error to visitors, and no rows to members.
create function pg_temp.manages_nothing(person text) returns setof text
language plpgsql as $$
begin
  return next throws_ok(
    $sql$insert into public.court_candidates (title, name) values ('King', 'Fake')$sql$,
    '42501', null, person || ' cannot add candidates');
  return next throws_ok('select public.open_court_voting()', '42501', null, person || ' cannot open voting');
  return next throws_ok('select public.close_court_voting()', '42501', null, person || ' cannot close voting');
  return next throws_ok('select public.clear_court_votes()', '42501', null, person || ' cannot clear votes');
  return next throws_ok('select * from public.court_voters', '42501', null, person || ' cannot read the voter table');
  return next throws_ok('select * from public.court_totals', '42501', null, person || ' cannot read the vote table');
end;
$$;

create function pg_temp.member_sees_nothing(number text, person text) returns setof text
language plpgsql as $$
begin
  perform pg_temp.sign_in_as(number);
  return query select * from pg_temp.manages_nothing(person);
  return next is_empty('select * from public.court_candidates', person || ' cannot read candidates');
  return next is_empty('select * from public.court_voting', person || ' cannot read the voting code');
  return next is_empty('select * from public.court_results()', person || ' cannot read the results');
  return next is(public.court_numbers_that_voted(), null, person || ' cannot see who voted');

  -- These have no "where" or "returning", so only their own rule can stop them.
  update public.court_candidates set sort_order = 99;
  delete from public.court_candidates;
  perform set_config('role', 'postgres', true);
  return next is(
    (select count(*)::integer from public.court_candidates where sort_order <> 99), 7,
    person || ' cannot edit or remove candidates');
end;
$$;

-- There are votes, so an empty answer means the rule worked.
insert into public.court_voters values ('111111');
insert into public.court_totals values ('King', 'Ken', 1), ('Queen', 'Quinn', 1);

select pg_temp.be_a_visitor();
select * from pg_temp.manages_nothing('A visitor');
select throws_ok('select * from public.court_candidates', '42501', null, 'A visitor cannot read candidates');
select throws_ok('select * from public.court_voting', '42501', null, 'A visitor cannot read the voting code');
select throws_ok('select * from public.court_results()', '42501', null, 'A visitor cannot read the results');
select throws_ok('select public.court_numbers_that_voted()', '42501', null, 'A visitor cannot see who voted');
select throws_ok($$select public.check_court_code('x')$$, '42501', null, 'A visitor cannot test codes directly');

reset role;
select * from pg_temp.member_sees_nothing('900005', 'A general member');
select * from pg_temp.member_sees_nothing('900003', 'An executive officer');

-- A pending adviser must be treated like any other pending member.
reset role;
set local request.jwt.claims = '';
update public.members set status = 'pending' where student_number = '900001';
select * from pg_temp.member_sees_nothing('900001', 'A pending adviser');
reset role;
set local request.jwt.claims = '';
update public.members set status = 'active' where student_number = '900001';


-- ===== Student admins =====

select pg_temp.sign_in_as('900002');
select results_eq(
  $$select title, name, votes from public.court_results() where votes > 0 order by title$$,
  $$values ('King', 'Ken', 1), ('Queen', 'Quinn', 1)$$, 'An admin can read the results');
select is(public.court_numbers_that_voted(), null, 'A student admin cannot see who voted');
select throws_ok('select * from public.court_voters', '42501', null, 'A student admin cannot read the voter table');
select throws_ok('select * from public.court_totals', '42501', null, 'A student admin cannot read the vote table');
select throws_ok(
  $$insert into public.court_voters values ('222222')$$, '42501', null, 'An admin cannot mark a number as used');
select throws_ok(
  $$insert into public.court_totals values ('King', 'Ken', 99)$$, '42501', null, 'An admin cannot add votes');
select throws_ok(
  'update public.court_totals set votes = 99', '42501', null, 'An admin cannot change votes');
select throws_ok(
  $$update public.court_voting set is_open = true, voting_code = 'EASY'$$,
  '42501', null, 'An admin cannot choose the voting code');
select throws_ok(
  $$update public.court_titles set grade = 9$$, '42501', null, 'An admin cannot change the titles');

select results_eq(
  $$insert into public.court_candidates (title, name, sort_order) values ('Prince', 'Pat', 3) returning name$$,
  $$values ('Pat')$$, 'An admin can add a candidate');
select results_eq(
  $$update public.court_candidates set sort_order = 4 where name = 'Pat' returning sort_order$$,
  'values (4)', 'An admin can edit a candidate');
select results_eq(
  $$delete from public.court_candidates where name = 'Pat' returning name$$,
  $$values ('Pat')$$, 'An admin can remove a candidate');
select throws_ok(
  $$insert into public.court_candidates (title, name) values ('King', 'KEN')$$,
  '23505', null, 'A list cannot have the same name twice');
select throws_ok(
  $$insert into public.court_candidates (title, name) values ('King', ' ')$$,
  '23514', null, 'A candidate needs a name');
select throws_ok(
  $$insert into public.court_candidates (title, name) values ('Jester', 'Jo')$$,
  '23503', null, 'A candidate needs a real title');


-- ===== Voting while it is closed =====

select lives_ok('select public.clear_court_votes()', 'An admin can clear votes after a test');
select is(
  (select sum(votes)::integer from public.court_results()), 0, 'Clearing erases every vote');

select pg_temp.be_a_visitor();
select throws_ok(
  $$select * from public.court_ballot('ANYTHING')$$, 'P0001', 'Voting is closed.', 'The laptop gets no names while voting is closed');
select throws_ok(
  $$select public.cast_court_vote(null, '123456', 9, 'Abe', 'Cora')$$,
  'P0001', 'Voting is closed.', 'Nobody can vote while voting is closed, even with an empty code');


-- ===== The voting code =====

reset role;
select pg_temp.sign_in_as('900002');
select lives_ok('select public.open_court_voting()', 'An admin can open voting');
select matches(
  (select voting_code from public.court_voting), '^[0-9A-F]{8}$', 'Opening makes a code');
select throws_ok(
  'select public.open_court_voting()', 'P0001', 'Voting is already open.',
  'Opening twice does not change the code');
select is_empty('select * from public.court_results()', 'Nobody can read the results while voting is open');
select throws_ok(
  'select public.clear_court_votes()', 'P0001', 'Close voting before clearing the votes.',
  'Votes cannot be cleared while voting is open');

-- Saves the code where the visitor below can use it, like typing it on the laptop.
select set_config('test.code', voting_code, true) from public.court_voting;
create function pg_temp.vote(number text, grade integer, first_name text, second_name text)
returns void language sql as $$
  select public.cast_court_vote(current_setting('test.code'), number, grade, first_name, second_name);
$$;

select pg_temp.be_a_visitor();
select throws_ok(
  $$select public.cast_court_vote('WRONG', '123456', 9, 'Abe', 'Cora')$$,
  'P0001', 'That voting code is not right.', 'A wrong code cannot vote');
select throws_ok(
  $$select public.cast_court_vote(null, '123456', 9, 'Abe', 'Cora')$$,
  'P0001', 'That voting code is not right.', 'An empty code cannot vote');
select throws_ok(
  $$select * from public.court_ballot('WRONG')$$,
  'P0001', 'That voting code is not right.', 'A wrong code gets no names');
select results_eq(
  $$select title, name from public.court_ballot(' ' || lower(current_setting('test.code')) || ' ')
    where grade = 9 or title = 'Duchess'$$,
  $$values ('Count', 'Zed'), ('Count', 'Abe'), ('Countess', 'Cora'), ('Countess', 'Cleo'),
    ('Duchess', null)$$,
  'The right code gets the names in order, in small letters or with spaces');


-- ===== Voting =====

select lives_ok($$select pg_temp.vote('123456', 9, 'Abe', 'Cora')$$, 'A visitor with the code can vote');
select throws_ok(
  $$select pg_temp.vote('123456', 9, 'Zed', 'Cora')$$,
  'P0001', 'This student number has already voted.', 'A number cannot vote twice');
select throws_ok(
  $$select pg_temp.vote('123456', 12, 'Ken', 'Quinn')$$,
  'P0001', 'This student number has already voted.', 'A number cannot vote again in another grade');
select lives_ok($$select pg_temp.vote('000001', 9, 'Abe', 'Cora')$$, 'A second number can vote');

select throws_ok($$select pg_temp.vote('12345', 9, 'Abe', 'Cora')$$, '23514', null, 'A number cannot have 5 digits');
select throws_ok($$select pg_temp.vote('1234567', 9, 'Abe', 'Cora')$$, '23514', null, 'A number cannot have 7 digits');
select throws_ok($$select pg_temp.vote('12345a', 9, 'Abe', 'Cora')$$, '23514', null, 'A number cannot have letters');
select throws_ok($$select pg_temp.vote('123456 ', 9, 'Abe', 'Cora')$$, '23514', null, 'A space does not make a new number');
select throws_ok($$select pg_temp.vote(null, 9, 'Abe', 'Cora')$$, '23502', null, 'A vote needs a number');

-- Tries choices that are not one name from each of the grade's lists.
create function pg_temp.refuses(grade integer, first_name text, second_name text, rule text)
returns text language sql as $$
  select throws_ok(
    format('select pg_temp.vote(%L, %L, %L, %L)', '222222', grade, first_name, second_name),
    'P0001', 'The candidates have changed. Please choose again.', rule);
$$;
select pg_temp.refuses(9, 'Ken', 'Quinn', 'A grade cannot vote for another grade''s court');
select pg_temp.refuses(9, 'Cora', 'Abe', 'The two choices cannot be switched');
select pg_temp.refuses(9, 'Abe', 'Zed', 'Nobody can choose two names from the first list');
select pg_temp.refuses(9, 'Cora', 'Cleo', 'Nobody can choose two names from the second list');
select pg_temp.refuses(9, 'Abe', null, 'Nobody can choose only one name');
select pg_temp.refuses(9, 'Abe', 'Nobody', 'Nobody can choose a name that is not on the list');
select pg_temp.refuses(null, 'Abe', 'Cora', 'A vote needs a grade');
select pg_temp.refuses(10, 'Dan', '', 'A grade with an empty list cannot vote');
-- 123456 has voted, but made-up choices must not reveal it.
select throws_ok(
  $$select pg_temp.vote('123456', 9, 'x', 'x')$$,
  'P0001', 'The candidates have changed. Please choose again.',
  'Nobody can find out who voted by sending made-up choices');


-- ===== What is saved =====

reset role;
select results_eq(
  'select student_number from public.court_voters order by 1',
  $$values ('000001'), ('123456')$$, 'A refused vote does not use up a number');
select columns_are('public', 'court_voters', array['student_number'], 'Only the number is saved, with no time');
select columns_are(
  'public', 'court_totals', array['title', 'candidate_name', 'votes'],
  'Votes are saved only as totals, with no number');


-- ===== After voting =====

select pg_temp.sign_in_as('900002');
delete from public.court_candidates where name = 'Abe';
update public.court_candidates set name = 'Coral' where name = 'Cora';
select lives_ok('select public.close_court_voting()', 'An admin can close voting');
select is((select voting_code from public.court_voting), null, 'Closing erases the code');
select results_eq(
  $$select title, name, votes from public.court_results() where title like 'Count%' order by title, name$$,
  $$values ('Count', 'Abe', 2), ('Count', 'Zed', 0), ('Countess', 'Cleo', 0),
    ('Countess', 'Cora', 2), ('Countess', 'Coral', 0)$$,
  'Removing or renaming a candidate does not change votes already cast');
select lives_ok('select public.open_court_voting()', 'Voting can open again');

select pg_temp.be_a_visitor();
select throws_ok(
  $$select pg_temp.vote('333333', 9, 'Zed', 'Coral')$$,
  'P0001', 'That voting code is not right.', 'The old code stops working when voting opens again');


-- ===== The adviser =====

reset role;
select pg_temp.sign_in_as('900001');
select is(
  public.court_numbers_that_voted(), array['000001', '123456'], 'The adviser can see which numbers voted');

reset role;
select * from finish();
rollback;
