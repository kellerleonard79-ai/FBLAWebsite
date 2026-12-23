-- Tests who can manage the bookkeeping. Uses the made-up members in seed.sql.
-- Run with: supabase test db
-- Everything is undone at the end, so the tests can run again and again.

begin;
create extension if not exists pgtap with schema extensions;
select plan(20);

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


-- ===== Who can manage it =====

select results_eq(
  $$select title from public.positions
    where 'manage_bookkeeping' = any (extra_permissions) order by title$$,
  $$values ('Executive President'), ('Executive Treasurer')$$,
  'Only two positions give manage_bookkeeping');
select is_empty(
  $$select name from public.roles where 'manage_bookkeeping' = any (permissions)$$,
  'No role gives manage_bookkeeping');
select throws_ok(
  $$update public.positions set extra_permissions = array['view_voter_list']$$,
  '23514', null, 'No position can be given view_voter_list');

select pg_temp.sign_in_as('900003');
select is(public.has_permission('manage_bookkeeping'), true, 'The president can manage bookkeeping');

reset role;
select pg_temp.sign_in_as('900008');
select is(public.has_permission('manage_bookkeeping'), true, 'The treasurer can manage bookkeeping');

reset role;
select pg_temp.sign_in_as('900001');
select is(public.has_permission('manage_bookkeeping'), true, 'The adviser can manage bookkeeping');

reset role;
select pg_temp.sign_in_as('900009');
select is(public.has_permission('view_bookkeeping'), true, 'The secretary can view bookkeeping');
select is(public.has_permission('manage_bookkeeping'), false, 'The secretary cannot manage bookkeeping');

reset role;
select pg_temp.sign_in_as('900005');
select is(public.has_permission('manage_bookkeeping'), false, 'A general member cannot manage bookkeeping');


-- ===== Attempts to get it =====

-- The treasurer tries to share the permission.
reset role;
select pg_temp.sign_in_as('900008');
select throws_ok(
  $$update public.positions set extra_permissions = array['manage_bookkeeping']$$,
  '42501', null, 'The treasurer cannot change what positions give');

reset role;
select pg_temp.sign_in_as('900002');
select is(public.has_permission('view_bookkeeping'), true, 'A student admin can view bookkeeping');
select is(public.has_permission('manage_bookkeeping'), false, 'A student admin cannot manage bookkeeping');
select throws_ok(
  $$update public.members set position = 'Executive Treasurer' where id = auth.uid()$$,
  '42501', 'You cannot change your own student number, grade, role, position, status, or dues.',
  'An admin cannot make themselves treasurer');
select throws_ok(
  $$update public.positions set extra_permissions = array['manage_bookkeeping']$$,
  '42501', null, 'An admin cannot change what positions give');
select throws_ok(
  $$insert into public.positions (title, group_name, sort_order, role, extra_permissions)
    values ('Fake', 'Executive', 5, 'Admin', array['manage_bookkeeping'])$$,
  '42501', null, 'An admin cannot add a position');
select throws_ok(
  'delete from public.positions', '42501', null, 'An admin cannot delete positions');
select throws_ok(
  $$update public.roles set permissions = array['manage_bookkeeping'] where name = 'Admin'$$,
  '42501', null, 'An admin cannot change what roles give');


-- ===== Losing it =====

-- Still signed in as the student admin.
select results_eq(
  $$update public.members set position = null where student_number = '900008' returning role$$,
  $$values ('General Member')$$, 'An admin can remove the treasurer');
reset role;
select pg_temp.sign_in_as('900008');
select is(public.has_permission('manage_bookkeeping'), false, 'A former treasurer cannot manage bookkeeping');

-- A pending president has no permissions, like any other pending member.
reset role;
set local request.jwt.claims = '';
update public.members set status = 'pending' where student_number = '900003';
select pg_temp.sign_in_as('900003');
select is(public.has_permission('manage_bookkeeping'), false, 'A pending president cannot manage bookkeeping');

reset role;
select * from finish();
rollback;
