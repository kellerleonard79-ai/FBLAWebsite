-- Tries to break each access rule. Uses the made-up members in seed.sql.
-- Run with: supabase test db
-- Everything is undone at the end, so the tests can run again and again.

begin;
create extension if not exists pgtap with schema extensions;
select plan(84);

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


-- ===== Setup of tables and permissions =====

select is(
  (select count(*)::integer from pg_class
   where relnamespace = 'public'::regnamespace and relkind = 'r' and not relrowsecurity),
  0, 'Every table has row level security on');
select is(
  (select cardinality(permissions) from public.roles where name = 'Admin'),
  14, 'Admin has every normal permission except manage_bookkeeping');
select throws_ok(
  $$update public.roles set permissions = array['view_voter_list'] where name = 'Admin'$$,
  '23514', null, 'No role can be given view_voter_list');


-- ===== Signing up =====

-- This person tries to sneak in a role and status with the sign-up form.
insert into auth.users (id, email, raw_user_meta_data) values (
  gen_random_uuid(), 'sneaky@example.com',
  '{"student_number": "900099", "full_name": "Sneaky Student", "grade": 9,
    "role": "Admin", "status": "active", "dues_paid": true, "is_adviser": true}');

select results_eq(
  $$select role, status, dues_paid, is_adviser from public.members
    where student_number = '900099'$$,
  $$values ('General Member', 'pending', false, false)$$,
  'A new account is a pending General Member, whatever the form sends');

-- A full name can have 100 characters, but not 101.
select lives_ok(
  $$insert into auth.users (id, email, raw_user_meta_data) values (
    gen_random_uuid(), 'long-name@example.com',
    json_build_object('student_number', '900098', 'full_name', repeat('a', 100), 'grade', 9))$$,
  'Someone with a name of 100 characters can sign up');
select throws_ok(
  $$insert into auth.users (id, email, raw_user_meta_data) values (
    gen_random_uuid(), 'too-long-name@example.com',
    json_build_object('student_number', '900097', 'full_name', repeat('a', 101), 'grade', 9))$$,
  '23514', null, 'Someone with a name of 101 characters cannot sign up');


-- ===== Visitors who are not signed in =====

set local role anon;
select throws_ok('select * from public.members', '42501', null, 'Visitors cannot read members');
select throws_ok('select * from public.roles', '42501', null, 'Visitors cannot read roles');
select throws_ok('select * from public.positions', '42501', null, 'Visitors cannot read positions');
select throws_ok('select * from public.member_directory()', '42501', null, 'Visitors cannot use the directory');
select throws_ok('select public.is_admin()', '42501', null, 'Visitors cannot call is_admin');
select throws_ok(
  $$select public.has_permission('view_directory')$$, '42501', null, 'Visitors cannot call has_permission');


-- ===== Pending member =====

reset role;
select pg_temp.sign_in_as('900006');
select results_eq(
  'select student_number from public.members', $$values ('900006')$$,
  'A pending member can read only their own row');
select is_empty('select * from public.member_directory()', 'A pending member cannot use the directory');
select is(public.has_permission('view_directory'), false, 'A pending member has no permissions');
select throws_ok(
  $$update public.members set status = 'active' where id = auth.uid()$$,
  '42501', null, 'A pending member cannot make themselves active');
select throws_ok(
  $$update public.members set role = 'Admin', status = 'active' where id = auth.uid()$$,
  '42501', null, 'A pending member cannot make themselves an admin');
select throws_ok(
  $$update public.members set full_name = 'New Name' where id = auth.uid()$$,
  '42501', null, 'A pending member cannot change their own name');
select throws_ok(
  $$update public.members set grade = 12 where id = auth.uid()$$,
  '42501', null, 'A pending member cannot change their own grade');
select is_empty(
  $$update public.members set full_name = 'Hacked' where id <> auth.uid() returning id$$,
  'A pending member cannot edit anyone else, including the adviser');

-- A pending admin must be treated like any other pending member.
reset role;
set local request.jwt.claims = '';
update public.members set role = 'Admin', is_adviser = true where student_number = '900006';
select pg_temp.sign_in_as('900006');
select is(public.is_admin(), false, 'is_admin is false for a pending admin');
select is(public.has_permission('manage_roles'), false, 'has_permission is false for a pending admin');
select is(public.has_permission('view_voter_list'), false, 'A pending adviser cannot view the voter list');
select throws_ok(
  $$update public.members set status = 'active' where id = auth.uid()$$,
  '42501', null, 'A pending admin cannot make themselves active');


-- ===== General member: own row =====

reset role;
select pg_temp.sign_in_as('900005');
select results_eq(
  'select student_number from public.members', $$values ('900005')$$,
  'A general member can read only their own row');
select throws_ok(
  $$update public.members set role = 'Executive Officer' where id = auth.uid()$$,
  '42501', null, 'A member cannot change their own role');
select throws_ok(
  $$update public.members set status = 'pending' where id = auth.uid()$$,
  '42501', null, 'A member cannot change their own status');
select throws_ok(
  $$update public.members set position = 'Executive President' where id = auth.uid()$$,
  '42501', null, 'A member cannot change their own position');
select throws_ok(
  $$update public.members set dues_paid = true where id = auth.uid()$$,
  '42501', null, 'A member cannot change their own dues');
select throws_ok(
  $$update public.members set student_number = '123456' where id = auth.uid()$$,
  '42501', null, 'A member cannot change their own student number');
select throws_ok(
  $$update public.members set email = 'new@example.com' where id = auth.uid()$$,
  '42501', null, 'A member cannot change their own email');
select throws_ok(
  $$update public.members set is_adviser = true where id = auth.uid()$$,
  '42501', null, 'A member cannot make themselves the adviser');
select throws_ok(
  $$update public.members set full_name = 'New Name' where id = auth.uid()$$,
  '42501', null, 'A member cannot change their own name');
select throws_ok(
  $$update public.members set grade = 12 where id = auth.uid()$$,
  '42501', null, 'A member cannot change their own grade');
select throws_ok(
  $$insert into public.members (id, student_number, full_name, email)
    values (gen_random_uuid(), '900200', 'Extra', 'extra@example.com')$$,
  '42501', null, 'A member cannot add members');
select throws_ok(
  'delete from public.members', '42501', null, 'A member cannot delete members');


-- ===== General member: other people =====

select is_empty(
  $$update public.members set full_name = 'Hacked' where id <> auth.uid() returning id$$,
  'A general member cannot edit anyone else');
select is(
  (select count(*)::integer from public.member_directory()), 8,
  'The directory lists the 8 active members and no pending ones');
select results_eq(
  $$select key from json_each(
      (select row_to_json(d) from public.member_directory() d limit 1)) order by key$$,
  $$values ('full_name'), ('grade'), ('member_position')$$,
  'The directory shows only names, positions, and grades');
select throws_ok(
  $$update public.roles set permissions = array['manage_roles'] where name = 'General Member'$$,
  '42501', null, 'A member cannot give their role more permissions');
select throws_ok(
  $$update public.positions set role = 'Admin'$$,
  '42501', null, 'A member cannot change what a position gives');


-- ===== Officers and applicants =====

reset role;
select pg_temp.sign_in_as('900003');
select results_eq(
  'select student_number from public.members', $$values ('900003')$$,
  'An executive officer cannot read other full rows');
select is_empty(
  $$update public.members set status = 'active' where id <> auth.uid() returning id$$,
  'An executive officer cannot approve members');

reset role;
select pg_temp.sign_in_as('900007');
select is_empty('select * from public.member_directory()', 'An applicant cannot use the directory');


-- ===== Admin =====

reset role;
select pg_temp.sign_in_as('900002');
select is(public.is_admin(), true, 'is_admin is true for an active admin');
select is(public.has_permission('manage_roles'), true, 'An admin has normal permissions');
select is(public.has_permission('made_up_name'), false, 'A made-up permission name is false');
select is(public.has_permission('view_voter_list'), false, 'An admin cannot view the voter list');
select throws_ok(
  $$update public.members set is_adviser = true where id = auth.uid()$$,
  '42501', null, 'An admin cannot make themselves the adviser');
select results_eq(
  $$update public.members set status = 'active' where student_number = '900099' returning status$$,
  $$values ('active')$$, 'An admin can approve a member');
select results_eq(
  $$update public.members set position = 'Senior Class President'
    where student_number = '900005' returning role$$,
  $$values ('Class Officer')$$, 'A new position gives its role');
select results_eq(
  $$update public.members set position = null where student_number = '900005' returning role$$,
  $$values ('General Member')$$, 'Losing a position loses its role');
select results_eq(
  $$update public.members set full_name = 'Alex A.' where id = auth.uid() returning full_name$$,
  $$values ('Alex A.')$$, 'An admin can change their own name');
select results_eq(
  $$update public.members set full_name = repeat('b', 100)
    where student_number = '900098' returning length(full_name)$$,
  'values (100)', 'An admin can give a member a name of 100 characters');
select throws_ok(
  $$update public.members set full_name = repeat('a', 101) where student_number = '900098'$$,
  '23514', null, 'An admin cannot give a member a name of 101 characters');
select throws_ok(
  $$update public.members set grade = 11 where id = auth.uid()$$,
  '42501', null, 'An admin cannot change their own grade');
select throws_ok(
  $$update public.members set student_number = '123456' where id = auth.uid()$$,
  '42501', null, 'An admin cannot change their own student number');
select throws_ok(
  $$update public.members set role = 'General Member' where id = auth.uid()$$,
  '42501', null, 'An admin cannot change their own role');
select throws_ok(
  $$update public.members set status = 'pending' where id = auth.uid()$$,
  '42501', null, 'An admin cannot change their own status');
select throws_ok(
  $$update public.members set dues_paid = true where id = auth.uid()$$,
  '42501', null, 'An admin cannot change their own dues');


-- ===== The adviser's row =====

-- Still signed in as the student admin.
select throws_ok(
  $$update public.members set full_name = 'Hacked' where student_number = '900001'$$,
  '42501', 'Only the adviser can edit the adviser''s row.',
  'A student admin cannot change the adviser''s name');
select throws_ok(
  $$update public.members set role = 'General Member' where student_number = '900001'$$,
  '42501', 'Only the adviser can edit the adviser''s row.',
  'A student admin cannot change the adviser''s role');
select throws_ok(
  $$update public.members set status = 'pending' where student_number = '900001'$$,
  '42501', 'Only the adviser can edit the adviser''s row.',
  'A student admin cannot lock out the adviser');
select throws_ok(
  $$update public.members set student_number = '123456' where student_number = '900001'$$,
  '42501', 'Only the adviser can edit the adviser''s row.',
  'A student admin cannot change the adviser''s student number');
select throws_ok(
  $$update public.members set is_adviser = false where student_number = '900001'$$,
  '42501', null, 'A student admin cannot remove the adviser');

reset role;
select pg_temp.sign_in_as('900001');
select is(public.has_permission('view_voter_list'), true, 'The adviser can view the voter list');
select results_eq(
  $$update public.members set full_name = 'Avery A.' where id = auth.uid() returning full_name$$,
  $$values ('Avery A.')$$, 'The adviser can edit their own name');
select throws_ok(
  $$update public.members set dues_paid = true where id = auth.uid()$$,
  '42501', null, 'The adviser cannot change their own dues');
select throws_ok(
  $$update public.members set student_number = '123456' where id = auth.uid()$$,
  '42501', null, 'The adviser cannot change their own student number');
select results_eq(
  $$update public.members set grade = 11, student_number = '900010'
    where student_number = '900002' returning grade, student_number$$,
  $$values (11, '900010')$$, 'Another admin can change an admin''s grade and student number');
select results_eq(
  $$update public.members set role = 'General Member', dues_paid = true
    where student_number = '900010' returning role, dues_paid$$,
  $$values ('General Member', true)$$, 'Another admin can change an admin''s role and dues');


-- ===== Someone who has manage_roles but is not an admin =====

-- No role is set up this way now, but a later change could do it.
reset role;
set local request.jwt.claims = '';
update public.roles set permissions = array['manage_roles'] where name = 'Class Officer';
-- The adviser removed this admin above, so make them an admin again.
update public.members set role = 'Admin' where student_number = '900010';
select pg_temp.sign_in_as('900004');
select results_eq(
  $$update public.members set status = 'pending' where student_number = '900005' returning status$$,
  $$values ('pending')$$, 'manage_roles can change the status of others');
select throws_ok(
  $$update public.members set role = 'Admin' where student_number = '900005'$$,
  '42501', null, 'manage_roles cannot make an admin');
select throws_ok(
  $$update public.members set status = 'pending' where student_number = '900010'$$,
  '42501', null, 'manage_roles cannot lock out an admin');
select throws_ok(
  $$update public.members set role = 'Executive Officer' where id = auth.uid()$$,
  '42501', null, 'manage_roles cannot change their own role');
select throws_ok(
  $$update public.members set dues_paid = true where student_number = '900005'$$,
  '42501', null, 'manage_roles alone cannot change dues');
select throws_ok(
  $$update public.members set grade = 12 where student_number = '900005'$$,
  '42501', null, 'manage_roles alone cannot change a grade');

-- The same idea for edit_directory.
reset role;
set local request.jwt.claims = '';
update public.roles set permissions = array['edit_directory'] where name = 'Class Officer';
select pg_temp.sign_in_as('900004');
select results_eq(
  $$update public.members set dues_paid = true where student_number = '900005' returning dues_paid$$,
  $$values (true)$$, 'edit_directory can change the dues of others');
select results_eq(
  $$update public.members set full_name = 'Glenn G.', grade = 11 where student_number = '900005'
    returning full_name, grade$$,
  $$values ('Glenn G.', 11)$$, 'edit_directory can change the name and grade of others');
select throws_ok(
  $$update public.members set full_name = 'New Name' where id = auth.uid()$$,
  '42501', null, 'edit_directory cannot change their own name');
select throws_ok(
  $$update public.members set grade = 12 where id = auth.uid()$$,
  '42501', null, 'edit_directory cannot change their own grade');
select throws_ok(
  $$update public.members set full_name = 'Hacked' where student_number = '900001'$$,
  '42501', 'Only the adviser can edit the adviser''s row.',
  'edit_directory cannot edit the adviser');
select throws_ok(
  $$update public.members set status = 'active' where student_number = '900005'$$,
  '42501', null, 'edit_directory alone cannot approve members');


-- ===== The very first sign-up =====

-- This is last because it removes every member first.
reset role;
set local request.jwt.claims = '';
delete from auth.users;
insert into auth.users (id, email, raw_user_meta_data) values (
  gen_random_uuid(), 'first@example.com',
  '{"student_number": "900100", "full_name": "First Student", "grade": 9}');
select results_eq(
  $$select role, status from public.members$$,
  $$values ('General Member', 'pending')$$,
  'The first person to sign up is not an admin');

select * from finish();
rollback;
