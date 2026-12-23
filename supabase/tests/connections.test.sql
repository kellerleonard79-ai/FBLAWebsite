-- Tries to break each rule for archive links on agendas and for meeting counts.
-- Uses the made-up members in seed.sql.
-- Run with: supabase test db
-- Everything is undone at the end, so the tests can run again and again.

begin;
create extension if not exists pgtap with schema extensions;
select plan(83);

-- Acts as a signed-in member, the same way the website's requests do.
create function pg_temp.sign_in_as(number text) returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', pg_temp.member(number))::text, true);
  perform set_config('role', 'authenticated', true);
end;
$$;

-- "security definer" lets these look things up even while a test is acting as
-- someone who cannot.
create function pg_temp.member(number text) returns uuid
language sql security definer as $$
  select id from public.members where student_number = number;
$$;
create function pg_temp.link_count() returns integer
language sql security definer as $$
  select count(*)::integer from public.agenda_links;
$$;
-- Such as "1 attended, 2 missed".
create function pg_temp.counts(number text) returns text
language sql as $$
  select attended_count || ' attended, ' || missed_count || ' missed'
  from public.meeting_counts(pg_temp.member(number));
$$;

-- Starts with only these rows, so changes to seed.sql cannot break the tests.
delete from public.meetings;
delete from public.archive_items;

insert into public.meetings (id, title, meeting_date, start_time)
values ('00000000-0000-0000-0000-00000000000a', 'Meeting A', '2026-01-10', '15:00');
insert into public.agenda_items (id, meeting_id, section, content) values
  ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000a', 'Reports', 'one'),
  ('00000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-00000000000a', 'Reports', 'two');
insert into public.archive_items (id, title, category, folder, lowest_role, link, added_by) values
  ('00000000-0000-0000-0000-0000000000a1', 'For members', 'x', 'x', 'General Member',
    'https://example.com', pg_temp.member('900005')),
  ('00000000-0000-0000-0000-0000000000a2', 'For class officers', 'x', 'x', 'Class Officer',
    'https://example.com', pg_temp.member('900004')),
  ('00000000-0000-0000-0000-0000000000a3', 'For executive officers', 'x', 'x', 'Executive Officer',
    'https://example.com', pg_temp.member('900003')),
  ('00000000-0000-0000-0000-0000000000a4', 'For admins', 'x', 'x', 'Admin',
    'https://example.com', pg_temp.member('900001')),
  ('00000000-0000-0000-0000-0000000000a5', 'Not linked', 'x', 'x', 'General Member',
    'https://example.com', pg_temp.member('900005'));
insert into public.agenda_links (agenda_item_id, archive_item_id)
select '00000000-0000-0000-0000-000000000001', id
from public.archive_items where title <> 'Not linked';


-- ===== Visitors who are not signed in =====

set local role anon;
select throws_ok('select * from public.agenda_links', '42501', null, 'Visitors cannot read links');
select throws_ok(
  $$insert into public.agenda_links values
    ('00000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-0000000000a5')$$,
  '42501', null, 'Visitors cannot add links');
select throws_ok('delete from public.agenda_links', '42501', null, 'Visitors cannot remove links');
select throws_ok(
  'select * from public.meeting_counts(gen_random_uuid())', '42501', null, 'Visitors cannot get counts');
select is(
  has_function_privilege('anon', 'public.meeting_counts(uuid)', 'execute'), false,
  'Visitors cannot call meeting_counts');


-- ===== Who sees which links =====

create function pg_temp.sees_links(number text, person text, titles text[]) returns setof text
language plpgsql as $$
begin
  perform pg_temp.sign_in_as(number);
  return next is(
    (select count(*)::integer from public.agenda_links), cardinality(titles),
    person || ' gets the right number of links');
  return next results_eq(
    $sql$select archive_items.title from public.agenda_links
      join public.archive_items on archive_items.id = agenda_links.archive_item_id
      order by archive_items.id$sql$,
    titles, person || ' gets only links that their role can open');
end;
$$;

-- "reset role" comes first each time, so the next person does not start as the last one.
reset role;
select * from pg_temp.sees_links('900006', 'A pending member', '{}');
reset role;
select * from pg_temp.sees_links('900007', 'An applicant', '{}');
reset role;
select * from pg_temp.sees_links('900012', 'A graduated member', '{}');
reset role;
select * from pg_temp.sees_links('900005', 'A general member', array['For members']);
reset role;
select * from pg_temp.sees_links('900004', 'A class officer', array['For members', 'For class officers']);
reset role;
select * from pg_temp.sees_links('900003', 'An executive officer',
  array['For members', 'For class officers', 'For executive officers']);
reset role;
select * from pg_temp.sees_links('900002', 'A student admin',
  array['For members', 'For class officers', 'For executive officers', 'For admins']);
reset role;
select * from pg_temp.sees_links('900001', 'The adviser',
  array['For members', 'For class officers', 'For executive officers', 'For admins']);

-- A pending admin must be treated like any other pending member.
reset role;
set local request.jwt.claims = '';
update public.members set role = 'Admin' where student_number = '900006';
select * from pg_temp.sees_links('900006', 'A pending admin', '{}');

-- Links follow the item when its role changes.
reset role;
update public.archive_items set lowest_role = 'Admin' where title = 'For members';
select * from pg_temp.sees_links('900005', 'A general member, after an item was limited,', '{}');
reset role;
update public.archive_items set lowest_role = 'General Member' where title = 'For members';

-- Each permission is needed.
update public.roles set permissions = array['view_archives'] where name = 'General Member';
select * from pg_temp.sees_links('900005', 'Someone with only view_archives', '{}');
reset role;
update public.roles set permissions = array['view_meetings'] where name = 'General Member';
select * from pg_temp.sees_links('900005', 'Someone with only view_meetings', '{}');
reset role;
update public.roles set permissions = array[
  'view_directory', 'view_meetings', 'view_archives', 'upload_archives'
] where name = 'General Member';


-- ===== People who cannot change links =====

create function pg_temp.changes_nothing(number text, person text) returns setof text
language plpgsql as $$
begin
  perform pg_temp.sign_in_as(number);
  return next throws_ok(
    $sql$insert into public.agenda_links values
      ('00000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-0000000000a5')$sql$,
    '42501', null, person || ' cannot add a link');
  return next is_empty(
    'delete from public.agenda_links returning *', person || ' cannot remove a link');
  -- Without "returning", only the delete rule protects the links.
  delete from public.agenda_links;
  return next is(pg_temp.link_count(), 4, person || ' cannot remove a link without seeing it');
  return next throws_ok(
    $sql$update public.agenda_links set archive_item_id = '00000000-0000-0000-0000-0000000000a5'$sql$,
    '42501', null, person || ' cannot change a link');
end;
$$;

select * from pg_temp.changes_nothing('900006', 'A pending admin');
reset role;
select * from pg_temp.changes_nothing('900007', 'An applicant');
reset role;
select * from pg_temp.changes_nothing('900012', 'A graduated member');
reset role;
select * from pg_temp.changes_nothing('900005', 'A general member');


-- ===== Officers changing links =====

create function pg_temp.manages_links(number text, person text) returns setof text
language plpgsql as $$
begin
  perform pg_temp.sign_in_as(number);
  return next lives_ok(
    $sql$insert into public.agenda_links values
      ('00000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-0000000000a5')$sql$,
    person || ' can add a link');
  return next results_eq(
    $sql$delete from public.agenda_links
      where agenda_item_id = '00000000-0000-0000-0000-000000000002' returning archive_item_id$sql$,
    $sql$values ('00000000-0000-0000-0000-0000000000a5'::uuid)$sql$,
    person || ' can remove a link');
end;
$$;

reset role;
select * from pg_temp.manages_links('900001', 'The adviser');
reset role;
select * from pg_temp.manages_links('900002', 'A student admin');
reset role;
select * from pg_temp.manages_links('900003', 'An executive officer');
reset role;
select * from pg_temp.manages_links('900004', 'A class officer');

-- 900004 is a class officer, so executive items are above their role.
select throws_ok(
  $$insert into public.agenda_links values
    ('00000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-0000000000a3')$$,
  '42501', null, 'An officer cannot link an item above their role');
select throws_ok(
  $$insert into public.agenda_links values
    ('00000000-0000-0000-0000-000000000002', gen_random_uuid())$$,
  '42501', null, 'An item that does not exist gives the same error, so nobody can find hidden ones');
select throws_ok(
  $$insert into public.agenda_links values
    ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000a3')$$,
  '42501', null, 'An officer cannot find out that a hidden item is already linked');
select throws_ok(
  $$insert into public.agenda_links values
    ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000a1')$$,
  '23505', null, 'The same item cannot be linked twice');
select throws_ok(
  $$insert into public.agenda_links values (gen_random_uuid(), '00000000-0000-0000-0000-0000000000a1')$$,
  '23503', null, 'A link needs a real agenda item');
select throws_ok(
  $$update public.agenda_links set archive_item_id = '00000000-0000-0000-0000-0000000000a5'$$,
  '42501', null, 'An officer cannot change a link into another one');

-- Someone who can only create meetings cannot change links.
reset role;
update public.roles set permissions = array['view_meetings', 'view_archives', 'create_meetings']
where name = 'Class Officer';
select * from pg_temp.changes_nothing('900004', 'Someone without edit_agendas');
reset role;
update public.roles set permissions = array[
  'view_directory', 'view_meetings', 'view_archives', 'upload_archives',
  'create_meetings', 'edit_agendas', 'assign_tasks', 'manage_committees'
] where name = 'Class Officer';

-- Deleting everything removes only the links that the officer can see.
select pg_temp.sign_in_as('900004');
delete from public.agenda_links;
select is(pg_temp.link_count(), 2, 'An officer cannot remove links above their role');


-- ===== Deleting what a link points to =====

reset role;
insert into public.agenda_links values
  ('00000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-0000000000a5');
select pg_temp.sign_in_as('900005');
select lives_ok(
  $$delete from public.archive_items where title = 'Not linked'$$,
  'A general member can delete their own item, even when an agenda links to it');
select is(pg_temp.link_count(), 2, 'Deleting an archive item removes its links');
reset role;
select pg_temp.sign_in_as('900004');
delete from public.agenda_items where content = 'one';
select is(pg_temp.link_count(), 0, 'Deleting an agenda item removes its links, even hidden ones');
select is(
  (select count(*)::integer from public.archive_items where title = 'For members'), 1,
  'Deleting an agenda item keeps the archive item');


-- ===== Meeting counts =====

-- Everyone's account was made on January 12. The database's clock says that
-- January 13 at 3:00 UTC is still January 12 here.
reset role;
set local request.jwt.claims = '';
update auth.users set created_at = '2026-01-13 03:00+00';
delete from public.meetings;
insert into public.meetings (id, title, meeting_date, start_time) values
  ('00000000-0000-0000-0000-0000000000b1', 'Before the account', '2026-01-11', '15:00'),
  ('00000000-0000-0000-0000-0000000000b2', 'The same day', '2026-01-12', '15:00'),
  ('00000000-0000-0000-0000-0000000000b3', 'Attended', '2026-01-20', '15:00'),
  ('00000000-0000-0000-0000-0000000000b4', 'Excused', '2026-01-27', '15:00'),
  ('00000000-0000-0000-0000-0000000000b5', 'Unexcused', '2026-02-03', '15:00'),
  ('00000000-0000-0000-0000-0000000000b6', 'Nobody was marked', '2026-02-10', '15:00'),
  ('00000000-0000-0000-0000-0000000000b7', 'Today', (now() at time zone 'America/Chicago')::date, '00:00');
-- 900003 went to every meeting except the one where nobody was marked.
insert into public.attendance (meeting_id, member_id, status, method)
select id, pg_temp.member('900003'), 'Present', 'QR code'
from public.meetings where title <> 'Nobody was marked';
insert into public.attendance (meeting_id, member_id, status, method, marked_by) values
  ('00000000-0000-0000-0000-0000000000b3', pg_temp.member('900005'), 'Present', 'Officer', pg_temp.member('900003')),
  ('00000000-0000-0000-0000-0000000000b4', pg_temp.member('900005'), 'Excused absence', 'Officer', pg_temp.member('900003')),
  ('00000000-0000-0000-0000-0000000000b5', pg_temp.member('900005'), 'Unexcused absence', 'Officer', pg_temp.member('900003'));

select pg_temp.sign_in_as('900005');
select is(pg_temp.counts('900005'), '1 attended, 3 missed',
  'Missed counts both kinds of absence and a past meeting with no mark, but nothing else');
select throws_ok(
  $$select pg_temp.counts('900003')$$, '42501', null, 'A general member cannot see the counts of others');
select throws_ok(
  'select * from public.meeting_counts(null)', '42501', null, 'Asking about nobody is refused');
reset role;
select pg_temp.sign_in_as('900004');
select throws_ok(
  $$select pg_temp.counts('900005')$$, '42501', null, 'A class officer cannot see the counts of others');
reset role;
select pg_temp.sign_in_as('900003');
select is(pg_temp.counts('900003'), '6 attended, 0 missed',
  'A mark always counts, even today or from before the account was made');
select throws_ok(
  $$select pg_temp.counts('900005')$$, '42501', null, 'An executive officer cannot see the counts of others');

-- These roles have nothing to do with meetings.
reset role;
select pg_temp.sign_in_as('900006');
select throws_ok(
  $$select pg_temp.counts('900006')$$, '42501', null, 'A pending admin cannot see their own counts');
select throws_ok(
  $$select pg_temp.counts('900005')$$, '42501', null, 'A pending admin cannot see the counts of others');
reset role;
select pg_temp.sign_in_as('900007');
select throws_ok(
  $$select pg_temp.counts('900007')$$, '42501', null, 'An applicant cannot see their own counts');
reset role;
select pg_temp.sign_in_as('900012');
select throws_ok(
  $$select pg_temp.counts('900012')$$, '42501', null, 'A graduated member cannot see their own counts');

reset role;
select pg_temp.sign_in_as('900002');
select is(pg_temp.counts('900005'), '1 attended, 3 missed', 'A student admin sees the counts of others');
select is(pg_temp.counts('900006'), '0 attended, 0 missed', 'A pending member has missed nothing');
select is(pg_temp.counts('900007'), '0 attended, 0 missed', 'An applicant has missed nothing');
select is(pg_temp.counts('900001'), '0 attended, 4 missed', 'The adviser is counted like everyone else');

-- A graduated member keeps the marks they have, but misses nothing new.
reset role;
set local request.jwt.claims = '';
update public.members set status = 'graduated' where student_number = '900005';
select pg_temp.sign_in_as('900001');
select is(pg_temp.counts('900005'), '1 attended, 2 missed',
  'The adviser sees the counts of others, and a graduated member misses nothing new');

select * from finish();
rollback;
