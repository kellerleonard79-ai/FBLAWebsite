-- Tries to break each archives rule. Uses the made-up members in seed.sql.
-- Run with: supabase test db
-- Everything is undone at the end, so the tests can run again and again.

begin;
create extension if not exists pgtap with schema extensions;
select plan(67);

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

-- Tries to add a link that people with this role or higher can see. It does not
-- ask for the row back, because that would test the read rule too, and hide a
-- mistake in the add rule.
create function pg_temp.add_link(role_name text) returns void
language sql as $$
  insert into public.archive_items (title, category, folder, lowest_role, link)
  values ('Test link', 'Test', 'Test', role_name, 'https://example.com');
$$;

-- Starts with only the items below, so changes to seed.sql cannot break the tests.
delete from public.archive_items;

-- One file item for each member who needs one. The file is named after its item.
create function pg_temp.set_up_file_item(number text, item_title text, role_name text)
returns void language sql as $$
  insert into storage.objects (bucket_id, name)
  select 'archives', id || '/' || item_title from public.members where student_number = number;

  insert into public.archive_items (title, category, folder, lowest_role, file_path, added_by)
  select item_title, 'Test', 'Test', role_name, id || '/' || item_title, id
  from public.members where student_number = number;
$$;
select pg_temp.set_up_file_item('900005', 'general', 'General Member');
select pg_temp.set_up_file_item('900004', 'class', 'Class Officer');
select pg_temp.set_up_file_item('900003', 'executive', 'Executive Officer');
select pg_temp.set_up_file_item('900001', 'adviser', 'Admin');
-- The pending member and the applicant own these, from before they lost access.
select pg_temp.set_up_file_item('900006', 'pending', 'General Member');
select pg_temp.set_up_file_item('900007', 'applicant', 'Applicant');
-- An admin limited this one, so the general member can no longer see their own item.
select pg_temp.set_up_file_item('900005', 'raised', 'Admin');
-- This file was uploaded, but its item was never saved.
insert into storage.objects (bucket_id, name)
select 'archives', id || '/unsaved' from public.members where student_number = '900005';


-- ===== Order of the roles and the storage area =====

select results_eq(
  'select name from public.roles order by rank',
  $$values ('Applicant'), ('General Member'), ('Class Officer'), ('Executive Officer'), ('Admin')$$,
  'The roles are in order');
select results_eq(
  $$select public, file_size_limit from storage.buckets where id = 'archives'$$,
  $$values (false, 20971520::bigint)$$,
  'The storage area is private and limits files to 20 MB');


-- ===== Visitors who are not signed in =====

set local role anon;
select throws_ok('select * from public.archive_items', '42501', null, 'Visitors cannot read items');
select throws_ok(
  $$select pg_temp.add_link('General Member')$$, '42501', null, 'Visitors cannot add items');
select throws_ok('update public.archive_items set title = $$Hacked$$', '42501', null, 'Visitors cannot edit items');
select throws_ok('delete from public.archive_items', '42501', null, 'Visitors cannot delete items');
select throws_ok(
  $$select public.has_role_or_higher('Applicant')$$, '42501', null, 'Visitors cannot call has_role_or_higher');
select throws_ok(
  $$select public.can_see_archive_file('x')$$, '42501', null, 'Visitors cannot call can_see_archive_file');
select is_empty('select name from storage.objects', 'Visitors cannot open files');
select throws_ok(
  $$insert into storage.objects (bucket_id, name) values ('archives', 'visitor/file')$$,
  '42501', null, 'Visitors cannot upload files');


-- ===== Pending member =====

reset role;
select pg_temp.sign_in_as('900006');
select is_empty('select * from public.archive_items', 'A pending member cannot read items, even their own');
select throws_ok(
  $$select pg_temp.add_link('General Member')$$, '42501', null, 'A pending member cannot add items');
select is_empty(
  $$update public.archive_items set title = 'Hacked' returning id$$, 'A pending member cannot edit items');
select is_empty('delete from public.archive_items returning id', 'A pending member cannot delete items');
select is_empty('select name from storage.objects', 'A pending member cannot open files');
select throws_ok(
  $$insert into storage.objects (bucket_id, name) values ('archives', auth.uid() || '/new')$$,
  '42501', null, 'A pending member cannot upload files');
select is(public.has_role_or_higher('Applicant'), false, 'A pending member has no rank');

-- A pending admin must be treated like any other pending member.
reset role;
set local request.jwt.claims = '';
update public.members set role = 'Admin' where student_number = '900006';
select pg_temp.sign_in_as('900006');
select is_empty('select * from public.archive_items', 'A pending admin cannot read items');
select throws_ok(
  $$select pg_temp.add_link('General Member')$$, '42501', null, 'A pending admin cannot add items');
select is_empty('select name from storage.objects', 'A pending admin cannot open files');


-- ===== Applicant =====

reset role;
select pg_temp.sign_in_as('900007');
select is_empty(
  'select * from public.archive_items', 'An applicant cannot read items, even ones set to Applicant');
select throws_ok(
  $$select pg_temp.add_link('Applicant')$$, '42501', null, 'An applicant cannot add items');
select is_empty(
  $$update public.archive_items set title = 'Hacked' returning id$$, 'An applicant cannot edit items');
select is_empty('delete from public.archive_items returning id', 'An applicant cannot delete items');
select is_empty('select name from storage.objects', 'An applicant cannot open files');
select throws_ok(
  $$insert into storage.objects (bucket_id, name) values ('archives', auth.uid() || '/new')$$,
  '42501', null, 'An applicant cannot upload files');


-- ===== General member: items =====

reset role;
select pg_temp.sign_in_as('900005');
select results_eq(
  'select title from public.archive_items order by title',
  $$values ('applicant'), ('general'), ('pending')$$,
  'A general member reads only items at or below their role');
select is(
  (select public.added_by_name(archive_items) from public.archive_items where title = 'general'),
  'Glenn General', 'A member can see who added an item');
select lives_ok(
  $$select pg_temp.add_link('General Member')$$, 'A general member can add an item');
select throws_ok(
  $$select pg_temp.add_link('Class Officer')$$, '42501', null, 'A member cannot add an item above their role');
select throws_ok(
  $$update public.archive_items set lowest_role = 'Admin' where title = 'general'$$,
  '42501', null, 'A member cannot limit their item to a role above their own');
select results_eq(
  $$update public.archive_items set description = 'New' where title = 'general' returning description$$,
  $$values ('New')$$, 'A member can edit their own item');
select is_empty(
  $$update public.archive_items set title = 'Hacked' where added_by <> auth.uid() returning id$$,
  'A member cannot edit someone else''s item');
select is_empty(
  'delete from public.archive_items where added_by <> auth.uid() returning id',
  'A member cannot delete someone else''s item');
select is_empty(
  $$update public.archive_items set lowest_role = 'General Member' where title = 'raised' returning id$$,
  'A member cannot lower an item that is above their role, even their own');
-- With no "where", the read rule is skipped, so these test the other rules alone.
update public.archive_items set lowest_role = 'General Member';
select is_empty(
  $$select title from public.archive_items where title = 'raised'$$,
  'An update with no filter cannot lower it either');
select throws_ok(
  $$update public.archive_items set lowest_role = 'Admin'$$,
  '42501', null, 'An update with no filter cannot limit an item to a higher role');
select throws_ok(
  $$insert into public.archive_items (title, category, folder, lowest_role, link, added_by)
    values ('Fake', 'Test', 'Test', 'General Member', 'https://example.com', gen_random_uuid())$$,
  '42501', null, 'A member cannot add an item in someone else''s name');
select throws_ok(
  'update public.archive_items set added_by = gen_random_uuid()',
  '42501', null, 'A member cannot change who added an item');
select throws_ok(
  'update public.archive_items set added_at = now()',
  '42501', null, 'A member cannot change when an item was added');


-- ===== General member: files =====

select results_eq(
  $$select split_part(name, '/', 2) from storage.objects order by 1$$,
  $$values ('applicant'), ('general'), ('pending'), ('unsaved')$$,
  'A member opens only files they may see');
select throws_ok(
  $$insert into public.archive_items (title, category, folder, lowest_role, file_path)
    select 'Stolen', 'Test', 'Test', 'General Member', file_path
    from public.archive_items where title = 'pending'$$,
  '23514', null, 'A member cannot add an item that points at someone else''s file');
select throws_ok(
  $$update public.archive_items set file_path = gen_random_uuid() || '/adviser' where title = 'general'$$,
  '23514', null, 'A member cannot switch their item to someone else''s file');
select throws_ok(
  $$insert into public.archive_items (title, category, folder, lowest_role, file_path)
    values ('Copy', 'Test', 'Test', 'General Member', auth.uid() || '/raised')$$,
  '23505', null, 'A member cannot reach a file above their role by adding a second item');
select lives_ok(
  $$insert into storage.objects (bucket_id, name) values ('archives', auth.uid() || '/new')$$,
  'A member can upload to their own folder');
select throws_ok(
  $$insert into storage.objects (bucket_id, name) values ('archives', gen_random_uuid() || '/new')$$,
  '42501', null, 'A member cannot upload to someone else''s folder');
select throws_ok(
  $$insert into storage.objects (bucket_id, name) values ('archives', auth.uid() || '-fake/new')$$,
  '42501', null, 'A member cannot upload to a folder that only starts with their id');
select is_empty(
  $$update storage.objects set name = auth.uid() || '/moved' returning name$$,
  'A member cannot move or replace files, even their own');

-- Supabase blocks deleting from this table by hand. This is how its own storage
-- service turns that off, so the access rule can be tested.
set local storage.allow_delete_query = 'true';
select is_empty(
  $$delete from storage.objects where not starts_with(name, auth.uid()::text) returning name$$,
  'A member cannot delete someone else''s file');
select results_eq(
  $$delete from storage.objects where name like '%/unsaved' returning split_part(name, '/', 2)$$,
  $$values ('unsaved')$$, 'A member can delete their own file');
select results_eq(
  $$delete from public.archive_items where title = 'general' returning title$$,
  $$values ('general')$$, 'A member can delete their own item');


-- ===== What an item must have =====

select throws_ok(
  $$insert into public.archive_items (title, category, folder, lowest_role)
    values ('Neither', 'Test', 'Test', 'General Member')$$,
  '23514', null, 'An item needs a file or a link');
select throws_ok(
  $$insert into public.archive_items (title, category, folder, lowest_role, file_path, link)
    values ('Both', 'Test', 'Test', 'General Member', auth.uid() || '/new', 'https://example.com')$$,
  '23514', null, 'An item cannot have both a file and a link');
select throws_ok(
  $$update public.archive_items set link = 'http://example.com' where title = 'Test link'$$,
  '23514', null, 'A link cannot start with http://');
select throws_ok(
  $$update public.archive_items set link = 'javascript:alert(1)//https://' where title = 'Test link'$$,
  '23514', null, 'A link cannot run code');
select throws_ok(
  $$update public.archive_items set title = '  ' where title = 'Test link'$$,
  '23514', null, 'An item needs a title');


-- ===== Officers =====

reset role;
select pg_temp.sign_in_as('900004');
select results_eq(
  'select title from public.archive_items order by title',
  $$values ('applicant'), ('class'), ('pending'), ('Test link')$$,
  'A class officer reads class officer items, but no higher ones');
select lives_ok(
  $$select pg_temp.add_link('Class Officer')$$, 'A class officer can limit an item to their role');
select throws_ok(
  $$select pg_temp.add_link('Executive Officer')$$,
  '42501', null, 'A class officer cannot limit an item to executive officers');
-- Committees and archives are separate jobs, so one must not give the other.
select is(public.has_permission('manage_committees'), true, 'A class officer can manage committees');
select is_empty(
  $$update public.archive_items set title = 'Hacked' where added_by <> auth.uid() returning id$$,
  'Managing committees does not let someone edit archive items');
select is_empty(
  'delete from public.archive_items where added_by <> auth.uid() returning id',
  'Managing committees does not let someone delete archive items');

reset role;
select pg_temp.sign_in_as('900003');
select is(
  (select count(*)::integer from public.archive_items where title in ('class', 'executive', 'adviser')),
  2, 'An executive officer reads executive and class items, but not admin ones');


-- ===== Admin =====

reset role;
select pg_temp.sign_in_as('900002');
select is(
  (select count(*)::integer from public.archive_items), 8, 'An admin reads every item');
select results_eq(
  $$update public.archive_items set title = 'Fixed' where title = 'class' returning title$$,
  $$values ('Fixed')$$, 'An admin can edit someone else''s item');
select results_eq(
  $$delete from public.archive_items where title = 'executive' returning title$$,
  $$values ('executive')$$, 'An admin can delete someone else''s item');
select results_eq(
  $$delete from storage.objects where name like '%/executive' returning split_part(name, '/', 2)$$,
  $$values ('executive')$$, 'An admin can delete someone else''s file');

reset role;
select * from finish();
rollback;
