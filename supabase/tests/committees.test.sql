-- Tries to break each committee rule. Uses the made-up members in seed.sql.
-- Run with: supabase test db
-- Everything is undone at the end, so the tests can run again and again.

begin;
create extension if not exists pgtap with schema extensions;
select plan(66);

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

-- These two look up ids for the tests. "security definer" lets them do it even
-- while a test is acting as someone who cannot.
create function pg_temp.member(number text) returns uuid
language sql security definer as $$
  select id from public.members where student_number = number;
$$;
create function pg_temp.committee(committee_name text) returns uuid
language sql security definer as $$
  select id from public.committees where name = committee_name;
$$;
create function pg_temp.chair_of(committee_name text) returns uuid
language sql security definer as $$
  select chair_id from public.committees where name = committee_name;
$$;

-- Starts with only these rows, so changes to seed.sql cannot break the tests.
delete from public.committees;
insert into public.committees (name, description) values ('Spirit', 'Plans pep rallies.'), ('Dance', '');
insert into public.committee_members (committee_id, member_id) values
  (pg_temp.committee('Spirit'), pg_temp.member('900004')),
  (pg_temp.committee('Spirit'), pg_temp.member('900005')),
  (pg_temp.committee('Dance'), pg_temp.member('900005'));
update public.committees set chair_id = pg_temp.member('900004') where name = 'Spirit';


-- ===== Visitors who are not signed in =====

set local role anon;
select results_eq(
  'select name, description from public.committees order by name',
  $$values ('Dance', ''), ('Spirit', 'Plans pep rallies.')$$,
  'Visitors can read committee names and descriptions');
select throws_ok('select chair_id from public.committees', '42501', null, 'Visitors cannot read the chair');
select throws_ok('select * from public.committee_members', '42501', null, 'Visitors cannot read rosters');
select throws_ok('select * from public.committee_rosters()', '42501', null, 'Visitors cannot call committee_rosters');
select throws_ok('select * from public.active_members()', '42501', null, 'Visitors cannot call active_members');
select throws_ok(
  $$insert into public.committees (name) values ('Hacked')$$, '42501', null, 'Visitors cannot add committees');
select throws_ok('update public.committees set name = $$Hacked$$', '42501', null, 'Visitors cannot edit committees');
select throws_ok('delete from public.committees', '42501', null, 'Visitors cannot delete committees');
select throws_ok(
  $$insert into public.committee_members (committee_id, member_id)
    values (pg_temp.committee('Dance'), pg_temp.member('900004'))$$,
  '42501', null, 'Visitors cannot add committee members');
select throws_ok('delete from public.committee_members', '42501', null, 'Visitors cannot remove committee members');


-- ===== Pending member =====

reset role;
-- This person was on a committee before they lost access.
insert into public.committee_members (committee_id, member_id)
values (pg_temp.committee('Dance'), pg_temp.member('900006'));
select pg_temp.sign_in_as('900006');
select is(
  (select count(*)::integer from (select name from public.committees) as names), 2,
  'A pending member can read committee names, like a visitor');
select throws_ok(
  'select chair_id from public.committees', '42501', null, 'A pending member cannot read the chair');
select is_empty('select * from public.committee_members', 'A pending member cannot read rosters');
select is_empty('select * from public.committee_rosters()', 'A pending member gets no names');
select is_empty('select * from public.active_members()', 'A pending member cannot list members');

-- A pending admin must be treated like any other pending member.
reset role;
set local request.jwt.claims = '';
update public.members set role = 'Admin' where student_number = '900006';
select pg_temp.sign_in_as('900006');
select is_empty('select * from public.committee_rosters()', 'A pending admin gets no names');
select is_empty('select * from public.active_members()', 'A pending admin cannot list members');
select throws_ok(
  $$insert into public.committees (name) values ('Hacked')$$, '42501', null, 'A pending admin cannot add committees');
select is_empty(
  $$update public.committees set description = 'Hacked' returning id$$, 'A pending admin cannot edit committees');
select is_empty('delete from public.committees returning id', 'A pending admin cannot delete committees');
select throws_ok(
  $$insert into public.committee_members (committee_id, member_id)
    values (pg_temp.committee('Dance'), pg_temp.member('900004'))$$,
  '42501', null, 'A pending admin cannot add committee members');
-- Asking for the row back would also test the read rule, so count afterward.
delete from public.committee_members;
reset role;
select is(
  (select count(*)::integer from public.committee_members), 4, 'A pending admin cannot remove committee members');


-- ===== Applicant =====

select pg_temp.sign_in_as('900007');
select is_empty('select * from public.committee_members', 'An applicant cannot read rosters');
select is_empty('select * from public.committee_rosters()', 'An applicant gets no names');
select throws_ok(
  $$insert into public.committees (name) values ('Hacked')$$, '42501', null, 'An applicant cannot add committees');


-- ===== General member =====

reset role;
select pg_temp.sign_in_as('900005');
select results_eq(
  $$select full_name, member_position, grade, is_chair from public.committee_rosters()
    where committee_id = pg_temp.committee('Spirit')$$,
  $$values ('Casey Class', 'Junior Class President', 11, true), ('Glenn General', null, 10, false)$$,
  'A general member sees real names and the chair');
select results_eq(
  $$select full_name, is_chair from public.committee_rosters()
    where committee_id = pg_temp.committee('Dance')$$,
  $$values ('Glenn General', false)$$,
  'A committee with no chair shows none, and people who are pending are left out');
select is(
  (select count(*)::integer from public.committee_members), 4, 'A general member can read who is on each committee');
select is_empty('select * from public.active_members()', 'A general member cannot get the list used for adding');
select throws_ok(
  $$insert into public.committees (name) values ('Hacked')$$, '42501', null, 'A general member cannot add committees');
select is_empty(
  $$update public.committees set description = 'Hacked' returning id$$, 'A general member cannot edit committees');
select is_empty(
  $$update public.committees set chair_id = auth.uid() where name = 'Spirit' returning id$$,
  'A general member cannot make themselves chair');
select is_empty('delete from public.committees returning id', 'A general member cannot delete committees');
select throws_ok(
  $$insert into public.committee_members (committee_id, member_id)
    values (pg_temp.committee('Dance'), pg_temp.member('900004'))$$,
  '42501', null, 'A general member cannot add committee members');
select is_empty(
  'delete from public.committee_members returning member_id', 'A general member cannot remove committee members');


-- ===== Managers: committees =====

reset role;
select pg_temp.sign_in_as('900004');
select lives_ok(
  $$insert into public.committees (name, description) values ('Service', 'Volunteers.')$$,
  'A class officer can add a committee');
select results_eq(
  $$update public.committees set description = 'New' where name = 'Service' returning description$$,
  $$values ('New')$$, 'A class officer can edit a committee');
select throws_ok(
  $$insert into public.committees (name) values ('Spirit')$$, '23505', null, 'Two committees cannot share a name');
select throws_ok(
  $$insert into public.committees (name) values ('sPIRIT')$$, '23505', null, 'Capital letters do not make a new name');
select throws_ok(
  $$update public.committees set name = 'Spirit' where name = 'Service'$$,
  '23505', null, 'A committee cannot be renamed to a name that is used');
select throws_ok(
  $$insert into public.committees (name) values ('Spirit ')$$, '23514', null, 'A name cannot end with a space');
select throws_ok(
  $$insert into public.committees (name) values ('')$$, '23514', null, 'A committee needs a name');
select throws_ok(
  $$insert into public.committees (name, chair_id) values ('New', auth.uid())$$,
  '42501', null, 'A committee cannot start with a chair who is not on it');


-- ===== Managers: members =====

select results_eq(
  $$select full_name from public.active_members()
    where member_id in (pg_temp.member('900005'), pg_temp.member('900006'))$$,
  $$values ('Glenn General')$$, 'A manager can choose from active members, but not pending ones');
select lives_ok(
  $$insert into public.committee_members (committee_id, member_id)
    values (pg_temp.committee('Service'), pg_temp.member('900005'))$$,
  'A class officer can add an active member');
select throws_ok(
  $$insert into public.committee_members (committee_id, member_id)
    values (pg_temp.committee('Service'), pg_temp.member('900005'))$$,
  '23505', null, 'A member can be on a committee only once');
select throws_ok(
  $$insert into public.committee_members (committee_id, member_id)
    values (pg_temp.committee('Service'), pg_temp.member('900006'))$$,
  '42501', null, 'A pending member cannot be added');
select throws_ok(
  $$insert into public.committee_members (committee_id, member_id)
    values (pg_temp.committee('Service'), gen_random_uuid())$$,
  '42501', null, 'Someone who does not exist cannot be added');
select throws_ok(
  $$insert into public.committee_members (committee_id, member_id, joined_at)
    values (pg_temp.committee('Service'), pg_temp.member('900004'), '2020-01-01')$$,
  '42501', null, 'Nobody can fake the date a member joined');
select throws_ok(
  $$update public.committee_members set member_id = pg_temp.member('900006')$$,
  '42501', null, 'A pending member cannot be swapped in for someone else');


-- ===== Managers: chairs =====

select throws_ok(
  $$update public.committees set chair_id = pg_temp.member('900004') where name = 'Service'$$,
  '23503', null, 'The chair must be on the committee');
select results_eq(
  $$update public.committees set chair_id = pg_temp.member('900005') where name = 'Spirit' returning name$$,
  $$values ('Spirit')$$, 'A class officer can change the chair');
select results_eq(
  $$select full_name from public.committee_rosters()
    where is_chair and committee_id = pg_temp.committee('Spirit')$$,
  $$values ('Glenn General')$$, 'The new chair replaces the old one');
-- This fails, so the chair above must stay.
select throws_ok(
  $$update public.committees set chair_id = pg_temp.member('900009') where name = 'Spirit'$$,
  '23503', null, 'Someone from outside the committee cannot become chair');
select is(pg_temp.chair_of('Spirit'), pg_temp.member('900005'), 'A failed change keeps the old chair');
select results_eq(
  $$delete from public.committee_members
    where committee_id = pg_temp.committee('Spirit') and member_id = pg_temp.member('900005')
    returning member_id$$,
  $$values (pg_temp.member('900005'))$$, 'A class officer can remove a member');
select is(pg_temp.chair_of('Spirit'), null, 'Removing the chair leaves the committee with no chair');
select isnt(pg_temp.committee('Spirit'), null, 'Removing the chair keeps the committee');
update public.committees set chair_id = pg_temp.member('900004') where name = 'Spirit';
select results_eq(
  $$update public.committees set chair_id = null where name = 'Spirit' returning name$$,
  $$values ('Spirit')$$, 'A chair can step down and stay on the committee');
select is(
  (select count(*)::integer from public.committee_members
    where committee_id = pg_temp.committee('Spirit') and member_id = pg_temp.member('900004')),
  1, 'Stepping down does not remove them from the committee');


-- ===== Deleting =====

update public.committees set chair_id = pg_temp.member('900004') where name = 'Spirit';
select results_eq(
  $$delete from public.committees where name = 'Spirit' returning name$$,
  $$values ('Spirit')$$, 'A class officer can delete a committee, even one with a chair');
select is(
  (select count(*)::integer from public.committee_members), 3, 'Deleting a committee deletes only its own roster');

update public.committees set chair_id = pg_temp.member('900005') where name = 'Dance';
reset role;
set local request.jwt.claims = '';
delete from auth.users where id = pg_temp.member('900005');
select isnt(pg_temp.committee('Dance'), null, 'A committee stays when its chair deletes their account');
select is(pg_temp.chair_of('Dance'), null, 'That committee then has no chair');


-- ===== Executive officers and admins =====

select pg_temp.sign_in_as('900003');
select lives_ok(
  $$insert into public.committees (name) values ('Executive test')$$, 'An executive officer can add a committee');

reset role;
select pg_temp.sign_in_as('900002');
select lives_ok(
  $$insert into public.committees (name) values ('Admin test')$$, 'An admin can add a committee');

reset role;
select * from finish();
rollback;
