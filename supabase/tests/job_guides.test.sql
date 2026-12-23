-- Tries to break each job guide rule. Uses the made-up members in seed.sql.
-- Run with: supabase test db
-- Everything is undone at the end, so the tests can run again and again.

begin;
create extension if not exists pgtap with schema extensions;
select plan(70);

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

-- Acts as the database's owner again, with nobody signed in.
create function pg_temp.sign_out() returns void
language plpgsql as $$
begin
  perform set_config('role', 'postgres', true);
  perform set_config('request.jwt.claims', '', true);
end;
$$;

-- Tries to add an entry. It does not ask for the row back, because that would test
-- the read rule too, and hide a mistake in the add rule.
create function pg_temp.add_entry(guide text, words text) returns void
language sql as $$
  insert into public.job_guide_entries (position, section, body)
  values (guide, 'What the job is', words);
$$;

-- Takes away a member's position, and pretends that it happened this many days ago.
create function pg_temp.end_term(number text, days_ago integer) returns void
language plpgsql as $$
begin
  perform pg_temp.sign_out();
  update public.members set position = null where student_number = number;
  update public.officer_terms
  set start_date = end_date - 100, end_date = end_date - days_ago
  where member_id = (select id from public.members where student_number = number);
end;
$$;

-- Starts with only the entries below, so changes to seed.sql cannot break the tests.
delete from public.job_guide_entries;

insert into public.job_guide_entries (position, section, body, written_by)
select new_entry.position, 'What the job is', new_entry.body, members.id
from (values
  ('Executive President', 'from Emery', '900003'),
  ('Executive Secretary', 'from Sam', '900009'),
  ('Junior Class President', 'from Casey', '900004'),
  -- Emery wrote this before becoming president.
  ('Executive Secretary', 'from Emery before', '900003'),
  ('Executive President', 'from Glenn before', '900005')
) as new_entry (position, body, student_number)
join public.members on members.student_number = new_entry.student_number;


-- ===== Visitors who are not signed in =====

set local role anon;
select throws_ok('select * from public.job_guide_entries', '42501', null, 'Visitors cannot read guides');
select throws_ok(
  $$select pg_temp.add_entry('Executive President', 'Hacked')$$, '42501', null, 'Visitors cannot add entries');
select throws_ok(
  $$update public.job_guide_entries set body = 'Hacked'$$, '42501', null, 'Visitors cannot edit entries');
select throws_ok('delete from public.job_guide_entries', '42501', null, 'Visitors cannot delete entries');
select throws_ok('select public.can_read_guides()', '42501', null, 'Visitors cannot call can_read_guides');
select throws_ok(
  $$select public.has_position('Executive President')$$, '42501', null, 'Visitors cannot call has_position');


-- ===== Members who are not officers =====

-- Tests everything that someone without an officer role must not do.
create function pg_temp.cannot_use_guides(who text) returns setof text
language plpgsql as $$
begin
  return next is(public.can_read_guides(), false, who || ' is told they cannot read guides');
  return next is_empty('select * from public.job_guide_entries', who || ' cannot read guides');
  return next throws_ok(
    $q$select pg_temp.add_entry('Executive President', 'Hacked')$q$,
    '42501', null, who || ' cannot add entries');
  -- With no "where", the read rule is skipped, so this tests the edit rule alone.
  update public.job_guide_entries set body = 'Hacked';
  return next throws_ok(
    'delete from public.job_guide_entries', '42501', null, who || ' cannot delete entries');
end;
$$;

select pg_temp.sign_out();
select pg_temp.sign_in_as('900005');
select pg_temp.cannot_use_guides('A general member');
reset role;
select pg_temp.sign_in_as('900007');
select pg_temp.cannot_use_guides('An applicant');

-- The first one has a position, but is still pending. The second one is an admin whose
-- term ended today, because they graduated.
select pg_temp.sign_out();
update public.members set position = 'Freshman Class President' where student_number = '900006';
update public.members set status = 'active', role = 'Admin', position = 'Freshman Class Secretary'
where student_number = '900012';
update public.members set status = 'graduated' where student_number = '900012';
select pg_temp.sign_in_as('900006');
select pg_temp.cannot_use_guides('A pending officer');
select throws_ok(
  $$select pg_temp.add_entry('Freshman Class President', 'Hacked')$$,
  '42501', null, 'A pending officer cannot add to their own guide');
reset role;
select pg_temp.sign_in_as('900012');
select pg_temp.cannot_use_guides('A graduated admin');
select throws_ok(
  $$select pg_temp.add_entry('Freshman Class Secretary', 'Hacked')$$,
  '42501', null, 'A graduated officer cannot add to their own guide');

select pg_temp.sign_out();
select is_empty(
  $$select id from public.job_guide_entries where body = 'Hacked'$$,
  'None of them changed an entry, even with no filter');


-- ===== Class officer =====

select pg_temp.sign_in_as('900004');
select is(public.can_read_guides(), true, 'A class officer is told they can read guides');
select is(
  (select count(*)::integer from public.job_guide_entries), 5, 'A class officer reads every guide');
select lives_ok(
  $$select pg_temp.add_entry('Junior Class President', 'new from Casey')$$,
  'An officer can add to their own guide');
select results_eq(
  $$select writer_name, written_by, school_year from public.job_guide_entries
    where body = 'new from Casey'$$,
  $$select 'Casey Class', auth.uid(), case
      when to_char(now() at time zone 'America/Chicago', 'MMDD') >= '0810'
        then extract(year from now() at time zone 'America/Chicago')::integer
      else extract(year from now() at time zone 'America/Chicago')::integer - 1
    end$$,
  'A new entry gets the writer''s name and the school year');
select throws_ok(
  $$select pg_temp.add_entry('Executive President', 'Hacked')$$,
  '42501', null, 'An officer cannot add to someone else''s guide');
select results_eq(
  $$update public.job_guide_entries set body = 'edited' where body = 'new from Casey' returning body$$,
  $$values ('edited')$$, 'An officer can edit their own entry');
select is_empty(
  $$update public.job_guide_entries set body = 'Hacked' where written_by <> auth.uid() returning id$$,
  'An officer cannot edit someone else''s entry');
select throws_ok(
  'delete from public.job_guide_entries', '42501', null, 'An officer cannot delete an entry, even their own');

-- Things that nobody may choose or change.
select throws_ok(
  $$insert into public.job_guide_entries (position, section, body, writer_name)
    values ('Junior Class President', 'What the job is', 'Fake', 'Someone Else')$$,
  '42501', null, 'An officer cannot choose the writer''s name');
select throws_ok(
  $$insert into public.job_guide_entries (position, section, body, written_by)
    values ('Junior Class President', 'What the job is', 'Fake', gen_random_uuid())$$,
  '42501', null, 'An officer cannot add an entry as someone else');
select throws_ok(
  $$insert into public.job_guide_entries (position, section, body, school_year)
    values ('Junior Class President', 'What the job is', 'Fake', 1999)$$,
  '42501', null, 'An officer cannot choose the school year');
select throws_ok(
  $$update public.job_guide_entries set position = 'Executive President'$$,
  '42501', null, 'An officer cannot move an entry to another guide');
select throws_ok(
  $$update public.job_guide_entries set writer_name = 'Someone Else'$$,
  '42501', null, 'An officer cannot change the writer''s name');


-- ===== What an entry must have =====

select throws_ok(
  $$select pg_temp.add_entry('Junior Class President', E' \n ')$$,
  '23514', null, 'An entry cannot be empty');
select throws_ok(
  $$insert into public.job_guide_entries (position, section, body)
    values ('Junior Class President', 'Gossip', 'Test')$$,
  '23514', null, 'An entry must be in one of the four parts');
select throws_ok(
  $$insert into public.job_guide_entries (position, section, body)
    values ('Junior Class President', 'What to do each month', 'Test')$$,
  '23514', null, 'A monthly entry needs a month');
select throws_ok(
  $$insert into public.job_guide_entries (position, section, month, body)
    values ('Junior Class President', 'Who to contact', 3, 'Test')$$,
  '23514', null, 'Other entries cannot have a month');
select throws_ok(
  $$insert into public.job_guide_entries (position, section, month, body)
    values ('Junior Class President', 'What to do each month', 13, 'Test')$$,
  '23514', null, 'There is no month 13');


-- ===== Executive officer =====

select pg_temp.sign_out();
select pg_temp.sign_in_as('900003');
select throws_ok(
  $$select pg_temp.add_entry('Junior Class President', 'Hacked')$$,
  '42501', null, 'An executive officer cannot add to a class officer''s guide');
select is_empty(
  $$update public.job_guide_entries set body = 'Hacked' where body = 'from Casey' returning id$$,
  'An executive officer cannot edit a class officer''s entry');
select is_empty(
  $$update public.job_guide_entries set body = 'Hacked' where body = 'from Emery before' returning id$$,
  'An officer cannot edit their entry in the guide of a position they do not have now');
select is_empty(
  $$update public.job_guide_entries set body = 'Hacked' where body = 'from Glenn before' returning id$$,
  'An officer cannot edit someone else''s entry in their own guide');


-- ===== Admins and the adviser =====

reset role;
select pg_temp.sign_in_as('900002');
select results_eq(
  $$update public.job_guide_entries set body = 'fixed by Alex' where body = 'from Sam'
    returning writer_name$$,
  $$values ('Sam Secretary')$$, 'An admin can edit any entry, and it keeps the writer''s name');
select throws_ok(
  $$select pg_temp.add_entry('Executive President', 'Hacked')$$,
  '42501', null, 'An admin without the position cannot add to its guide');
select throws_ok(
  $$update public.job_guide_entries set position = 'Executive President'$$,
  '42501', null, 'An admin cannot move an entry to another guide');
select throws_ok(
  'delete from public.job_guide_entries', '42501', null, 'An admin cannot delete an entry');
reset role;
select pg_temp.sign_in_as('900001');
select results_eq(
  $$update public.job_guide_entries set body = 'fixed by Avery' where body = 'fixed by Alex'
    returning body$$,
  $$values ('fixed by Avery')$$, 'The adviser can edit any entry');


-- ===== When a position changes hands =====

-- Terry was the treasurer. Now Terry takes over from Sam as secretary.
select pg_temp.sign_out();
insert into public.job_guide_entries (position, section, body, written_by)
select 'Executive Treasurer', 'What the job is', 'from Terry', id
from public.members where student_number = '900008';
update public.members set position = 'Executive Secretary' where student_number = '900008';

select pg_temp.sign_in_as('900008');
select lives_ok(
  $$select pg_temp.add_entry('Executive Secretary', 'new from Terry')$$,
  'A new officer can add to their new guide');
select lives_ok(
  $$select pg_temp.add_entry('Executive Treasurer', 'late from Terry')$$,
  'Someone who changed positions can still add to their old guide');
select results_eq(
  $$update public.job_guide_entries set body = 'edited' where written_by = auth.uid()
    returning position$$,
  $$values ('Executive Secretary')$$, 'They can edit their entries only in their new guide');

reset role;
select pg_temp.sign_in_as('900009');
select lives_ok(
  $$select pg_temp.add_entry('Executive Secretary', 'late from Sam')$$,
  'The officer they replaced can still add to that guide');
select throws_ok(
  $$select pg_temp.add_entry('Executive Treasurer', 'Hacked')$$,
  '42501', null, 'The officer they replaced cannot add to any other guide');


-- ===== The 4 weeks after a term ends =====

-- Emery's access ends tonight, and Casey's ended yesterday.
select pg_temp.end_term('900003', 28);
select pg_temp.sign_in_as('900003');
select is(public.can_read_guides(), true, 'An old officer is told they can read guides on the last day');
select is(
  (select count(distinct position)::integer from public.job_guide_entries), 4,
  'An old officer reads every guide on the last day');
select lives_ok(
  $$select pg_temp.add_entry('Executive President', 'late from Emery')$$,
  'An old officer can add to their old guide on the last day');
select throws_ok(
  $$select pg_temp.add_entry('Executive Secretary', 'Hacked')$$,
  '42501', null, 'An old officer cannot add to any other guide');
select is_empty(
  $$update public.job_guide_entries set body = 'Hacked' where written_by = auth.uid() returning id$$,
  'An old officer cannot edit their own entries');
update public.job_guide_entries set body = 'Hacked';
select throws_ok(
  'delete from public.job_guide_entries', '42501', null, 'An old officer cannot delete entries');

select pg_temp.end_term('900004', 29);
select is_empty(
  $$select id from public.job_guide_entries where body = 'Hacked'$$,
  'An update with no filter cannot edit entries either');
select pg_temp.sign_in_as('900004');
select pg_temp.cannot_use_guides('After 4 weeks, an old officer');
select throws_ok(
  $$select pg_temp.add_entry('Junior Class President', 'Hacked')$$,
  '42501', null, 'After 4 weeks, an old officer cannot add to their old guide');


-- ===== After the writer deletes their account =====

select pg_temp.sign_out();
delete from auth.users where email = 'student900004@example.com';
select results_eq(
  $$select writer_name from public.job_guide_entries where body = 'from Casey'$$,
  $$values ('Casey Class')$$, 'An entry keeps its writer''s name after the account is deleted');

select * from finish();
rollback;
