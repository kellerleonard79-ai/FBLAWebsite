-- Tries to break each rule for the SGA accounts list. Uses the made-up members in
-- seed.sql. Run with: supabase test db
-- Everything is undone at the end, so the tests can run again and again.

begin;
create extension if not exists pgtap with schema extensions;
select plan(68);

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

-- Goes back to being the database's owner, with nobody signed in.
create function pg_temp.sign_out() returns void
language plpgsql as $$
begin
  perform set_config('role', 'postgres', true);
  perform set_config('request.jwt.claims', '', true);
end;
$$;

-- Tries to add an account. It does not ask for the row back, because that would test
-- the read rule too, and hide a mistake in the add rule.
create function pg_temp.add_account(position_title text) returns void
language sql as $$
  insert into public.sga_accounts (name, link, position, login_name, access_notes)
  values ('New', 'https://example.com', position_title, 'sga', 'Ask the adviser.');
$$;

-- The accounts that the person asking can see, in ABC order.
create function pg_temp.seen_accounts() returns text
language sql as $$
  select coalesce(string_agg(name, ', ' order by name), 'none') from public.sga_accounts;
$$;

-- Changes every account the person asking can change. With no "where", the read rule
-- is skipped, so this tests the edit rule alone.
create function pg_temp.count_edits() returns integer
language plpgsql as $$
declare
  rows_changed integer;
begin
  update public.sga_accounts set access_notes = 'Hacked';
  get diagnostics rows_changed = row_count;
  return rows_changed;
end;
$$;
create function pg_temp.count_deletes() returns integer
language plpgsql as $$
declare
  rows_changed integer;
begin
  delete from public.sga_accounts;
  get diagnostics rows_changed = row_count;
  return rows_changed;
end;
$$;

-- Takes away a member's position, as if their term ended this many days ago.
create function pg_temp.end_term(number text, days_ago integer) returns void
language sql as $$
  update public.members set position = null where student_number = number;
  update public.officer_terms
  set start_date = start_date - days_ago, end_date = end_date - days_ago
  where member_id = (select id from public.members where student_number = number);
$$;

-- Starts with only these rows, so changes to seed.sql cannot break the tests.
delete from public.sga_accounts;
insert into public.sga_accounts (name, link, position, login_name, access_notes) values
  ('Canva', 'https://example.com/canva', 'Executive Secretary', 'sga', 'Ask the adviser.'),
  ('Juniors', 'https://example.com/juniors', 'Junior Class President', 'juniors', 'Ask Casey.'),
  ('Seniors', 'https://example.com/seniors', 'Senior Class President', 'seniors', 'Ask Sky.');


-- ===== Passwords =====

-- This fails if anyone adds a column, so they have to read the warning in 013.
select columns_are(
  'public', 'sga_accounts',
  array['id', 'name', 'link', 'position', 'login_name', 'access_notes'],
  'The list has no place for a password');


-- ===== Visitors who are not signed in =====

set local role anon;
select throws_ok('select * from public.sga_accounts', '42501', null, 'Visitors cannot read accounts');
select throws_ok(
  $$select pg_temp.add_account('Executive Secretary')$$, '42501', null, 'Visitors cannot add accounts');
select throws_ok('select pg_temp.count_edits()', '42501', null, 'Visitors cannot edit accounts');
select throws_ok('select pg_temp.count_deletes()', '42501', null, 'Visitors cannot delete accounts');


-- ===== People who are not officers =====

-- The pending member and the graduate also get the Admin role here, because only an
-- active member's role should count.
select pg_temp.sign_out();
update public.members set role = 'Admin' where student_number in ('900006', '900012');

select pg_temp.sign_in_as('900006');
select is(pg_temp.seen_accounts(), 'none', 'A pending admin sees no accounts');
select throws_ok(
  $$select pg_temp.add_account('Executive Secretary')$$, '42501', null, 'A pending admin cannot add accounts');
select is(pg_temp.count_edits(), 0, 'A pending admin cannot edit accounts');
select is(pg_temp.count_deletes(), 0, 'A pending admin cannot delete accounts');

select pg_temp.sign_out();
select pg_temp.sign_in_as('900012');
select is(pg_temp.seen_accounts(), 'none', 'A graduated admin sees no accounts');
select throws_ok(
  $$select pg_temp.add_account('Executive Secretary')$$, '42501', null, 'A graduated admin cannot add accounts');
select is(pg_temp.count_edits(), 0, 'A graduated admin cannot edit accounts');
select is(pg_temp.count_deletes(), 0, 'A graduated admin cannot delete accounts');

select pg_temp.sign_out();
select pg_temp.sign_in_as('900007');
select is(pg_temp.seen_accounts(), 'none', 'An applicant sees no accounts');
select throws_ok(
  $$select pg_temp.add_account('Executive Secretary')$$, '42501', null, 'An applicant cannot add accounts');
select is(pg_temp.count_edits(), 0, 'An applicant cannot edit accounts');
select is(pg_temp.count_deletes(), 0, 'An applicant cannot delete accounts');

select pg_temp.sign_out();
select pg_temp.sign_in_as('900005');
select is(pg_temp.seen_accounts(), 'none', 'A general member sees no accounts');
select throws_ok(
  $$select pg_temp.add_account('Executive Secretary')$$, '42501', null, 'A general member cannot add accounts');
select is(pg_temp.count_edits(), 0, 'A general member cannot edit accounts');
select is(pg_temp.count_deletes(), 0, 'A general member cannot delete accounts');


-- ===== Class officers =====

select pg_temp.sign_out();
select pg_temp.sign_in_as('900004');
select is(pg_temp.seen_accounts(), 'Juniors', 'A class officer sees only their position''s account');
select throws_ok(
  $$select pg_temp.add_account('Junior Class President')$$,
  '42501', null, 'A class officer cannot add an account, even for their position');
select is(pg_temp.count_edits(), 0, 'A class officer cannot edit accounts, even their own position''s');
select is(pg_temp.count_deletes(), 0, 'A class officer cannot delete accounts, even their own position''s');

select pg_temp.sign_out();
update public.sga_accounts set position = 'Senior Class President' where name = 'Juniors';
select pg_temp.sign_in_as('900004');
select is(pg_temp.seen_accounts(), 'none', 'A class officer loses an account that moves to another position');
select pg_temp.sign_out();
update public.sga_accounts set position = 'Junior Class President' where name = 'Juniors';

-- Someone waiting for approval could already have a position.
update public.members set status = 'pending' where student_number = '900004';
select pg_temp.sign_in_as('900004');
select is(pg_temp.seen_accounts(), 'none', 'A pending class officer sees no accounts');
select pg_temp.sign_out();
update public.members set status = 'active' where student_number = '900004';

-- An admin can lower someone's role and leave their position.
update public.members set role = 'General Member' where student_number = '900004';
select pg_temp.sign_in_as('900004');
select is(pg_temp.seen_accounts(), 'none', 'A position without an officer role sees no accounts');
select pg_temp.sign_out();
update public.members set role = 'Class Officer' where student_number = '900004';


-- ===== Executive officers, admins, and the adviser =====

select pg_temp.sign_in_as('900009');
select is(pg_temp.seen_accounts(), 'Canva, Juniors, Seniors', 'An executive officer sees every account');
select lives_ok(
  $$select pg_temp.add_account('Freshman Class President')$$,
  'An executive officer can add an account for any position');
select is(pg_temp.count_edits(), 4, 'An executive officer can edit every account');
select results_eq(
  $$delete from public.sga_accounts where name = 'New' returning name$$,
  $$values ('New')$$, 'An executive officer can delete an account');

select pg_temp.sign_out();
select pg_temp.sign_in_as('900002');
select is(pg_temp.seen_accounts(), 'Canva, Juniors, Seniors', 'An admin sees every account');
select lives_ok(
  $$select pg_temp.add_account('Freshman Class President')$$, 'An admin can add an account');
select is(pg_temp.count_edits(), 4, 'An admin can edit every account');
select results_eq(
  $$delete from public.sga_accounts where name = 'New' returning name$$,
  $$values ('New')$$, 'An admin can delete an account');

select pg_temp.sign_out();
select pg_temp.sign_in_as('900001');
select is(pg_temp.seen_accounts(), 'Canva, Juniors, Seniors', 'The adviser sees every account');
select lives_ok(
  $$select pg_temp.add_account('Freshman Class President')$$, 'The adviser can add an account');
select is(pg_temp.count_edits(), 4, 'The adviser can edit every account');
select results_eq(
  $$delete from public.sga_accounts where name = 'New' returning name$$,
  $$values ('New')$$, 'The adviser can delete an account');


-- ===== What an account must have =====

select throws_ok(
  $$update public.sga_accounts set name = '  '$$, '23514', null, 'An account needs a name');
select throws_ok(
  $$update public.sga_accounts set login_name = ''$$, '23514', null, 'An account needs a login');
select throws_ok(
  $$update public.sga_accounts set access_notes = E'\n '$$,
  '23514', null, 'An account needs notes on how to get access');
select throws_ok(
  $$update public.sga_accounts set link = 'http://example.com'$$,
  '23514', null, 'A link cannot start with http://');
select throws_ok(
  $$update public.sga_accounts set link = 'javascript:alert(1)//https://'$$,
  '23514', null, 'A link cannot run code');
select throws_ok(
  $$update public.sga_accounts set link = E'javascript:alert(1)\nhttps://example.com'$$,
  '23514', null, 'A link cannot hide code on another line');
select throws_ok(
  $$update public.sga_accounts set link = 'https://example.com two words'$$,
  '23514', null, 'A link cannot have spaces');
select throws_ok(
  $$select pg_temp.add_account(null)$$, '23502', null, 'An account needs a position');
select throws_ok(
  $$select pg_temp.add_account('Mascot')$$, '23503', null, 'The position must be a real one');
select throws_ok(
  'update public.sga_accounts set id = gen_random_uuid()',
  '42501', null, 'Nobody can change an account''s id');


-- ===== Officers whose term just ended =====

select pg_temp.sign_out();
select pg_temp.end_term('900009', 0);
select pg_temp.end_term('900004', 0);

select pg_temp.sign_in_as('900009');
select is(pg_temp.seen_accounts(), 'Canva, Juniors, Seniors', 'An old executive officer still sees every account');
select throws_ok(
  $$select pg_temp.add_account('Executive Secretary')$$,
  '42501', null, 'An old executive officer cannot add accounts');
select is(pg_temp.count_edits(), 0, 'An old executive officer cannot edit accounts');
select is(pg_temp.count_deletes(), 0, 'An old executive officer cannot delete accounts');

select pg_temp.sign_out();
select pg_temp.sign_in_as('900004');
select is(pg_temp.seen_accounts(), 'Juniors', 'An old class officer still sees only their old position''s account');
select throws_ok(
  $$select pg_temp.add_account('Junior Class President')$$,
  '42501', null, 'An old class officer cannot add accounts');
select is(pg_temp.count_edits(), 0, 'An old class officer cannot edit accounts');
select is(pg_temp.count_deletes(), 0, 'An old class officer cannot delete accounts');

select pg_temp.sign_out();
select pg_temp.sign_in_as('900005');
select is(pg_temp.seen_accounts(), 'none', 'Someone else''s old term shows a general member nothing');

-- The next officer sees the account right away.
select pg_temp.sign_out();
update public.members set position = 'Junior Class President' where student_number = '900005';
select pg_temp.sign_in_as('900005');
select is(pg_temp.seen_accounts(), 'Juniors', 'The new class officer sees their position''s account');

-- An old executive officer who is now a class officer.
select pg_temp.sign_out();
update public.members set position = 'Senior Class President' where student_number = '900009';
select pg_temp.sign_in_as('900009');
select is(
  pg_temp.seen_accounts(), 'Canva, Juniors, Seniors',
  'An old executive officer with a class position still sees every account');
select is(pg_temp.count_edits(), 0, 'An old executive officer with a class position cannot edit accounts');

-- People who lose their account's approval or graduate lose this too.
select pg_temp.sign_out();
update public.members set status = 'pending' where student_number = '900009';
update public.members set status = 'graduated' where student_number = '900004';
select pg_temp.sign_in_as('900009');
select is(pg_temp.seen_accounts(), 'none', 'An old executive officer who is pending sees no accounts');
select pg_temp.sign_out();
select pg_temp.sign_in_as('900004');
select is(pg_temp.seen_accounts(), 'none', 'An old class officer who graduated sees no accounts');

-- An admin lowered this officer's role during their term, so they could not see the
-- account then either.
select pg_temp.sign_out();
update public.members set position = 'Junior Class President' where student_number = '900007';
update public.members set role = 'General Member' where student_number = '900007';
select pg_temp.end_term('900007', 0);
select pg_temp.sign_in_as('900007');
select is(pg_temp.seen_accounts(), 'none', 'An old officer without an officer role sees no accounts');


-- ===== After 4 weeks =====
-- The last day to see accounts is 28 days after the term ends.

select pg_temp.sign_out();
select pg_temp.end_term('900008', 28);
select pg_temp.sign_in_as('900008');
select is(
  pg_temp.seen_accounts(), 'Canva, Juniors, Seniors',
  'An old executive officer still sees every account after 28 days');

select pg_temp.sign_out();
select pg_temp.end_term('900003', 29);
select pg_temp.end_term('900005', 29);
select pg_temp.sign_in_as('900003');
select is(pg_temp.seen_accounts(), 'none', 'An old executive officer sees no accounts after 4 weeks');
select pg_temp.sign_out();
select pg_temp.sign_in_as('900005');
select is(pg_temp.seen_accounts(), 'none', 'An old class officer sees no accounts after 4 weeks');

reset role;

select * from finish();
rollback;
