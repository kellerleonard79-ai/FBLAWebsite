-- Tries to break each Member Directory rule. Uses the made-up members in seed.sql.
-- Run with: supabase test db
-- Everything is undone at the end, so the tests can run again and again.

begin;
create extension if not exists pgtap with schema extensions;
select plan(42);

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

-- Goes back to nobody being signed in, like the SQL Editor.
create function pg_temp.sign_out() returns void
language plpgsql as $$
begin
  perform set_config('role', 'postgres', true);
  perform set_config('request.jwt.claims', '', true);
end;
$$;

-- Remembers everyone's id, because members cannot look up other members.
create temporary table ids as select student_number, id from public.members;
grant select on ids to anon, authenticated;
create function pg_temp.id_of(number text) returns uuid
language sql as $$ select id from ids where student_number = number $$;


-- ===== Visitors who are not signed in =====

-- These check the exact message, because a later step gives the same error code.
set local role anon;
select throws_ok(
  $$select public.save_shirt_size('M')$$, '42501', 'permission denied for function save_shirt_size',
  'Visitors cannot save a shirt size');
select throws_ok(
  $$select public.can_manage_account(gen_random_uuid())$$, '42501', null,
  'Visitors cannot call can_manage_account');
select throws_ok(
  'select public.move_up_grades()', '42501', 'permission denied for function move_up_grades',
  'Visitors cannot move up grades');
select throws_ok('select * from public.grade_updates', '42501', null, 'Visitors cannot read grade_updates');


-- ===== Shirt size =====

reset role;
select pg_temp.sign_in_as('900005');
select lives_ok($$select public.save_shirt_size('L')$$, 'A member can save their own shirt size');
select results_eq(
  'select shirt_size from public.members where id = auth.uid()', $$values ('L')$$,
  'The new shirt size is saved');
select throws_ok(
  $$select public.save_shirt_size('Huge')$$, '23514', null, 'A made-up shirt size is refused');
select throws_ok(
  $$update public.members set shirt_size = 'S' where id = auth.uid()$$, '42501', null,
  'A member cannot update the shirt size column directly');
select pg_temp.sign_out();
select is(
  (select count(*)::integer from public.members where shirt_size = 'L'), 1,
  'Saving a shirt size changes nobody else');

select pg_temp.sign_in_as('900006');
select throws_ok(
  $$select public.save_shirt_size('M')$$, '42501', null, 'A pending member cannot save a shirt size');
reset role;
select pg_temp.sign_in_as('900012');
select throws_ok(
  $$select public.save_shirt_size('M')$$, '42501', null, 'A graduated member cannot save a shirt size');
reset role;
select pg_temp.sign_in_as('900002');
select throws_ok(
  $$update public.members set shirt_size = 'S' where id = pg_temp.id_of('900005')$$, '42501', null,
  'An admin cannot change someone else''s shirt size');


-- ===== Graduated members =====

reset role;
select pg_temp.sign_in_as('900012');
select is(public.has_permission('view_directory'), false, 'A graduated member has no permissions');
select is(public.has_role_or_higher('Applicant'), false, 'A graduated member has no role');
select is_empty('select * from public.member_directory()', 'A graduated member cannot use the directory');
select results_eq(
  'select student_number from public.members', $$values ('900012')$$,
  'A graduated member can read only their own row');
select throws_ok(
  $$update public.members set status = 'active' where id = auth.uid()$$, '42501', null,
  'A graduated member cannot make themselves active');

select pg_temp.sign_out();
update public.members set role = 'Admin' where student_number = '900012';
select pg_temp.sign_in_as('900012');
select is(public.is_admin(), false, 'An admin who graduated is not an admin anymore');
select is(
  public.can_manage_account(pg_temp.id_of('900005')), false,
  'An admin who graduated cannot manage accounts');

reset role;
select pg_temp.sign_in_as('900005');
select is_empty(
  $$select * from public.member_directory() where full_name in ('Gray Graduate', 'Nico New')$$,
  'The directory leaves out graduated and pending members');


-- ===== Who can set passwords and delete accounts =====

select is(
  public.can_manage_account(pg_temp.id_of('900006')), false, 'A general member cannot manage accounts');
select throws_ok(
  $$delete from public.members where id = pg_temp.id_of('900006')$$, '42501', null,
  'A general member cannot delete a member row');

reset role;
select pg_temp.sign_in_as('900003');
select is(
  public.can_manage_account(pg_temp.id_of('900005')), false, 'An executive officer cannot manage accounts');

reset role;
select pg_temp.sign_in_as('900002');
select is(public.can_manage_account(pg_temp.id_of('900005')), true, 'An admin can manage a member');
select is(public.can_manage_account(pg_temp.id_of('900006')), true, 'An admin can manage a pending member');
select is(public.can_manage_account(pg_temp.id_of('900001')), false, 'An admin cannot manage the adviser');
select is(public.can_manage_account(auth.uid()), false, 'An admin cannot manage their own account');
select is(public.can_manage_account(gen_random_uuid()), false, 'An account that does not exist is refused');
select throws_ok(
  $$delete from public.members where id = pg_temp.id_of('900005')$$, '42501', null,
  'An admin cannot delete a member row without the server');
select results_eq(
  $$update public.members set status = 'graduated' where id = pg_temp.id_of('900005') returning status$$,
  $$values ('graduated')$$, 'An admin can mark a member as graduated');

reset role;
select pg_temp.sign_in_as('900001');
select is(public.can_manage_account(pg_temp.id_of('900002')), true, 'The adviser can manage an admin');
select is(public.can_manage_account(auth.uid()), false, 'The adviser cannot manage their own account');


-- ===== Moving grades up =====

select throws_ok(
  'select public.move_up_grades()', '42501', 'permission denied for function move_up_grades',
  'Nobody can move up grades from the website');

select pg_temp.sign_out();
select results_eq(
  $$select public.school_year('2026-08-09'), public.school_year('2026-08-10'), public.school_year('2027-01-05')$$,
  'values (2025, 2026, 2026)', 'A new school year starts on August 10');
select results_eq(
  $$select command, active from cron.job where jobname = 'move-up-grades'$$,
  $$values ('select public.move_up_grades()', true)$$, 'The move is scheduled');

-- Gives the adviser a grade, to be sure it is never touched.
update public.members set status = 'active', grade = 10 where student_number = '900005';
update public.members set grade = 12 where student_number = '900001';
create temporary table before_move as select student_number, grade, status from public.members;

select public.move_up_grades();
select results_eq(
  'select student_number, grade, status from public.members order by 1',
  'select * from before_move order by 1', 'Nothing moves twice in the same school year');

-- Pretends that this school year has not been done yet.
delete from public.grade_updates;
select public.move_up_grades();
select results_eq(
  $$select grade, status from public.members where student_number = '900005'$$,
  $$values (11, 'active')$$, '10th grade becomes 11th');
select results_eq(
  $$select grade, status from public.members where student_number = '900004'$$,
  $$values (12, 'active')$$, '11th grade becomes 12th and does not graduate');
select results_eq(
  $$select grade, status from public.members where student_number = '900003'$$,
  $$values (12, 'graduated')$$, '12th grade graduates');
select results_eq(
  $$select grade, status from public.members where student_number = '900006'$$,
  $$values (10, 'pending')$$, 'A pending member moves up and stays pending');
select results_eq(
  $$select grade, status from public.members where student_number = '900001'$$,
  $$values (12, 'active')$$, 'The adviser never moves up or graduates');

select public.move_up_grades();
select results_eq(
  $$select grade from public.members where student_number = '900005'$$,
  'values (11)', 'Running it the next night changes nothing');

select * from finish();
rollback;
