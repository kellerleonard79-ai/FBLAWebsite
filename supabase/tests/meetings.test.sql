-- Tries to break each rule for meetings, agendas, check-in, and attendance. Uses the
-- made-up members in seed.sql.
-- Run with: supabase test db
-- Everything is undone at the end, so the tests can run again and again.

begin;
create extension if not exists pgtap with schema extensions;
select plan(199);

-- Acts as a signed-in member, the same way the website's requests do.
create function pg_temp.sign_in_as(number text) returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', pg_temp.member(number))::text, true);
  perform set_config('role', 'authenticated', true);
end;
$$;

-- These look things up for the tests. "security definer" lets them do it even while
-- a test is acting as someone who cannot.
create function pg_temp.member(number text) returns uuid
language sql security definer as $$
  select id from public.members where student_number = number;
$$;
create function pg_temp.code_of(meeting uuid) returns text
language sql security definer as $$
  select code from public.meeting_codes where meeting_id = meeting;
$$;
create function pg_temp.is_open(meeting uuid) returns boolean
language sql security definer as $$
  select coalesce(check_in_closes_at > now(), false) from public.meetings where id = meeting;
$$;
-- Such as "Present, QR code".
create function pg_temp.attendance_of(number text) returns text
language sql security definer as $$
  select status || ', ' || method from public.attendance
  where meeting_id = '00000000-0000-0000-0000-00000000000a' and member_id = pg_temp.member(number);
$$;
create function pg_temp.agenda_order() returns text
language sql security definer as $$
  select string_agg(content, ' ' order by sort_order) from public.agenda_items;
$$;

-- Starts with only these rows, so changes to seed.sql cannot break the tests.
delete from public.meetings;
insert into public.meetings (id, title, meeting_date, start_time) values
  ('00000000-0000-0000-0000-00000000000a', 'Meeting A', '2026-01-10', '15:00'),
  ('00000000-0000-0000-0000-00000000000b', 'Meeting B', '2026-01-17', '15:00');
insert into public.agenda_items (id, meeting_id, section, content) values
  ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000a', 'Reports', 'one'),
  ('00000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-00000000000a', 'Reports', 'two'),
  ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-00000000000a', 'Reports', 'three'),
  ('00000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-00000000000a', 'Opening', 'other');
insert into public.attendance (meeting_id, member_id, status, method) values
  ('00000000-0000-0000-0000-00000000000b', pg_temp.member('900006'), 'Present', 'QR code'),
  ('00000000-0000-0000-0000-00000000000b', pg_temp.member('900008'), 'Present', 'QR code');
-- Check-in for meeting A is open, with a code that the tests know.
update public.meetings set check_in_closes_at = now() + interval '5 minutes' where title = 'Meeting A';
insert into public.meeting_codes values ('00000000-0000-0000-0000-00000000000a', 'code-a');


-- ===== Visitors who are not signed in =====

set local role anon;
select throws_ok('select * from public.meetings', '42501', null, 'Visitors cannot read meetings');
select throws_ok('select * from public.agenda_items', '42501', null, 'Visitors cannot read agendas');
select throws_ok('select * from public.attendance', '42501', null, 'Visitors cannot read attendance');
select throws_ok('select * from public.meeting_codes', '42501', null, 'Visitors cannot read codes');
select throws_ok('delete from public.meetings', '42501', null, 'Visitors cannot delete meetings');
select throws_ok($$select public.check_in('code-a')$$, '42501', null, 'Visitors cannot check in');
select is(has_function_privilege('anon', name, 'execute'), false, 'Visitors cannot call ' || name)
from unnest(array[
  'public.people_who_can_attend()', 'public.attended_count(public.meetings)',
  'public.meeting_roster(uuid)', 'public.meeting_quorum(uuid)',
  'public.open_check_in(uuid, integer)', 'public.close_check_in(uuid)',
  'public.open_code(uuid)', 'public.check_in(text)',
  'public.mark_attendance(uuid, uuid, text)', 'public.move_agenda_item(uuid, boolean)'
]) as name;


-- ===== People who can only read, or see nothing =====

-- Tries every change and every officer function as one member.
create function pg_temp.changes_nothing(number text, person text) returns setof text
language plpgsql as $$
begin
  perform pg_temp.sign_in_as(number);
  return next throws_ok(
    $sql$insert into public.meetings (title, meeting_date, start_time) values ('x', '2026-01-01', '15:00')$sql$,
    '42501', null, person || ' cannot add meetings');
  return next is_empty(
    $sql$update public.meetings set title = 'Hacked' returning id$sql$, person || ' cannot edit meetings');
  return next is_empty('delete from public.meetings returning id', person || ' cannot delete meetings');
  return next throws_ok(
    $sql$insert into public.agenda_items (meeting_id, section, content)
      values ('00000000-0000-0000-0000-00000000000a', 'Reports', 'x')$sql$,
    '42501', null, person || ' cannot add agenda items');
  return next is_empty(
    $sql$update public.agenda_items set content = 'Hacked' returning id$sql$,
    person || ' cannot edit agenda items');
  return next is_empty(
    'delete from public.agenda_items returning id', person || ' cannot delete agenda items');
  return next throws_ok(
    $sql$select public.move_agenda_item('00000000-0000-0000-0000-000000000001', false)$sql$,
    '42501', null, person || ' cannot move agenda items');
  return next throws_ok(
    $sql$select public.open_check_in('00000000-0000-0000-0000-00000000000b', 5)$sql$,
    '42501', null, person || ' cannot open check-in');
  return next throws_ok(
    $sql$select public.close_check_in('00000000-0000-0000-0000-00000000000a')$sql$,
    '42501', null, person || ' cannot close check-in');
  return next is_empty(
    $sql$select * from public.open_code('00000000-0000-0000-0000-00000000000a')$sql$,
    person || ' cannot get the code');
  return next throws_ok(
    'select * from public.meeting_codes', '42501', null, person || ' cannot read the table of codes');
  return next is_empty(
    $sql$select * from public.meeting_roster('00000000-0000-0000-0000-00000000000b')$sql$,
    person || ' cannot see who is at a meeting');
  return next is_empty(
    $sql$select * from public.meeting_quorum('00000000-0000-0000-0000-00000000000b')$sql$,
    person || ' cannot see the quorum');
  return next throws_ok(
    'select * from public.people_who_can_attend()', '42501', null, person || ' cannot list members');
  return next throws_ok(
    $sql$select public.mark_attendance('00000000-0000-0000-0000-00000000000a', auth.uid(), 'Present')$sql$,
    '42501', null, person || ' cannot mark themselves present');
  return next throws_ok(
    $sql$insert into public.attendance (meeting_id, member_id, status, method)
      values ('00000000-0000-0000-0000-00000000000a', auth.uid(), 'Present', 'QR code')$sql$,
    '42501', null, person || ' cannot add attendance without the code');
  return next throws_ok(
    $sql$update public.attendance set status = 'Present'$sql$,
    '42501', null, person || ' cannot change attendance');
  return next throws_ok(
    'delete from public.attendance', '42501', null, person || ' cannot delete attendance');
end;
$$;

create function pg_temp.sees_nothing(number text, person text) returns setof text
language plpgsql as $$
begin
  perform pg_temp.sign_in_as(number);
  return next is_empty('select * from public.meetings', person || ' cannot read meetings');
  return next is_empty('select * from public.agenda_items', person || ' cannot read agendas');
  return next is_empty('select * from public.attendance', person || ' cannot read attendance');
  return next throws_ok(
    $sql$select public.check_in('code-a')$sql$, '42501', null, person || ' cannot check in');
end;
$$;

-- "reset role" comes first each time, so the next person does not start as the last one.
select * from pg_temp.sees_nothing('900006', 'A pending member');
select * from pg_temp.changes_nothing('900006', 'A pending member');
reset role;
select * from pg_temp.sees_nothing('900007', 'An applicant');
select * from pg_temp.changes_nothing('900007', 'An applicant');
reset role;
select * from pg_temp.sees_nothing('900012', 'A graduated member');

-- A pending admin must be treated like any other pending member.
reset role;
set local request.jwt.claims = '';
update public.members set role = 'Admin' where student_number = '900006';
select * from pg_temp.sees_nothing('900006', 'A pending admin');
select * from pg_temp.changes_nothing('900006', 'A pending admin');

reset role;
select * from pg_temp.changes_nothing('900005', 'A general member');


-- ===== General member: reading =====

select is((select count(*)::integer from public.meetings), 2, 'A general member can read meetings');
select is((select count(*)::integer from public.agenda_items), 4, 'A general member can read agendas');
select is_empty('select * from public.attendance', 'A general member cannot read attendance of others');
select is(
  (select public.attended_count(meetings) from public.meetings where title = 'Meeting B'), null,
  'A general member gets no count, instead of a wrong one');


-- ===== Checking in =====

select throws_ok($$select public.check_in('wrong')$$, 'P0001', null, 'A wrong code does not work');
select throws_ok('select public.check_in(null)', 'P0001', null, 'An empty code does not work');
select throws_ok(
  $$select public.check_in('00000000-0000-0000-0000-00000000000a')$$, 'P0001', null,
  'The id of a meeting does not work as a code');
select is(pg_temp.attendance_of('900005'), null, 'A failed check-in saves nothing');
select is(public.check_in('code-a'), 'Meeting A', 'The right code checks a member in');
select results_eq(
  'select member_id, status, method, marked_by, marked_at from public.attendance',
  $$values (auth.uid(), 'Present', 'QR code', null::uuid, now())$$,
  'The database saves who, how, and when, and the member can read only their own row');

-- Pretend they checked in earlier.
reset role;
update public.attendance set marked_at = '2026-01-10 15:00'
where member_id = pg_temp.member('900005');
select pg_temp.sign_in_as('900005');
select is(public.check_in('code-a'), 'Meeting A', 'Scanning twice is not an error');
select results_eq(
  'select marked_at from public.attendance', $$values ('2026-01-10 15:00'::timestamptz)$$,
  'Scanning twice keeps one row and the first time');

-- The time has just run out.
reset role;
update public.meetings set check_in_closes_at = now() where title = 'Meeting A';
select pg_temp.sign_in_as('900003');
select throws_ok(
  $$select public.check_in('code-a')$$, 'P0001', null, 'The right code stops working when the time is up');
select is_empty(
  $$select * from public.open_code('00000000-0000-0000-0000-00000000000a')$$,
  'Officers get no code when check-in is closed');


-- ===== Opening and closing check-in =====

reset role;
select pg_temp.sign_in_as('900004');
select throws_ok(
  $$select public.open_check_in('00000000-0000-0000-0000-00000000000a', 0)$$,
  'P0001', null, 'Check-in cannot open for 0 minutes');
select throws_ok(
  $$select public.open_check_in('00000000-0000-0000-0000-00000000000a', 61)$$,
  'P0001', null, 'Check-in cannot open for more than an hour');
select throws_ok(
  $$select public.open_check_in('00000000-0000-0000-0000-00000000000a', null)$$,
  'P0001', null, 'Check-in cannot open without an end');
select throws_ok(
  'select public.open_check_in(gen_random_uuid(), 5)', 'P0001', null, 'A meeting that is gone cannot open');

select lives_ok(
  $$select public.open_check_in('00000000-0000-0000-0000-00000000000a', 5)$$,
  'A class officer can open check-in');
select isnt(pg_temp.code_of('00000000-0000-0000-0000-00000000000a'), 'code-a', 'Opening again makes a new code');
select ok(
  length(pg_temp.code_of('00000000-0000-0000-0000-00000000000a')) >= 32, 'The code is long');
select results_eq(
  $$select code, closes_at from public.open_code('00000000-0000-0000-0000-00000000000a')$$,
  $$values (pg_temp.code_of('00000000-0000-0000-0000-00000000000a'), now() + interval '5 minutes')$$,
  'An officer gets the code and the closing time');
select throws_ok($$select public.check_in('code-a')$$, 'P0001', null, 'The old code stops working');

select lives_ok(
  $$select public.open_check_in('00000000-0000-0000-0000-00000000000b', 5)$$, 'Another meeting can open');
select is(
  pg_temp.is_open('00000000-0000-0000-0000-00000000000a'), false, 'Opening one meeting closes the others');
select is(pg_temp.is_open('00000000-0000-0000-0000-00000000000b'), true, 'The new meeting stays open');
select lives_ok(
  $$select public.close_check_in('00000000-0000-0000-0000-00000000000b')$$, 'An officer can close check-in early');
select is(
  pg_temp.is_open('00000000-0000-0000-0000-00000000000b'), false, 'Closing early works right away');
select throws_ok(
  $$select public.check_in(pg_temp.code_of('00000000-0000-0000-0000-00000000000b'))$$,
  'P0001', null, 'Nobody can check in after an officer closes it');
select throws_ok(
  $$update public.meetings set check_in_closes_at = now() + interval '9 years'$$,
  '42501', null, 'Officers cannot set the closing time themselves');
select throws_ok(
  'select * from public.meeting_codes', '42501', null, 'Officers cannot read the table of codes');


-- ===== Marking attendance =====

create function pg_temp.mark(number text, new_status text) returns void
language sql as $$
  select public.mark_attendance(
    '00000000-0000-0000-0000-00000000000a', pg_temp.member(number), new_status);
$$;

select lives_ok($$select pg_temp.mark('900009', 'Present')$$, 'An officer can mark someone present');
select results_eq(
  $$select status, method, marked_by, marked_at from public.attendance
    where member_id = pg_temp.member('900009')$$,
  $$values ('Present', 'Officer', auth.uid(), now())$$, 'The database saves which officer marked them');
select results_eq(
  $$select full_name, status, method, marked_by_name
    from public.meeting_roster('00000000-0000-0000-0000-00000000000a') where status is not null$$,
  $$values ('Glenn General', 'Present', 'QR code', null),
    ('Sam Secretary', 'Present', 'Officer', 'Casey Class')$$,
  'Officers see how each person was marked, and by whom');
select lives_ok($$select pg_temp.mark('900009', 'Excused absence')$$, 'An officer can change a mark to excused');
select lives_ok($$select pg_temp.mark('900008', 'Unexcused absence')$$, 'An officer can mark an unexcused absence');
select is(pg_temp.attendance_of('900009'), 'Excused absence, Officer', 'The new mark replaces the old one');

select throws_ok(
  $$select pg_temp.mark('900005', 'Unexcused absence')$$, '23505', null,
  'An officer cannot mark someone absent who used the QR code');
select throws_ok(
  $$select pg_temp.mark('900005', null)$$, 'P0001', null, 'An officer cannot clear a QR code check-in');
select is(pg_temp.attendance_of('900005'), 'Present, QR code', 'The QR code check-in is still there');
select throws_ok(
  $$select pg_temp.mark('900009', 'Late')$$, '23514', null, 'A status that is not on the list is refused');
select is(pg_temp.attendance_of('900009'), 'Excused absence, Officer', 'A refused mark keeps the old one');
select throws_ok(
  $$select pg_temp.mark('900006', 'Present')$$, 'P0001', null, 'A pending member cannot be marked');
select throws_ok(
  $$select pg_temp.mark('900007', 'Present')$$, 'P0001', null, 'An applicant cannot be marked');
select throws_ok(
  $$select pg_temp.mark('900012', 'Present')$$, 'P0001', null, 'A graduated member cannot be marked');

select lives_ok($$select pg_temp.mark('900008', null)$$, 'An officer can clear a mark');
select is(pg_temp.attendance_of('900008'), null, 'A cleared mark is gone');
select throws_ok($$select pg_temp.mark('900008', null)$$, 'P0001', null, 'There must be a mark to clear');

-- Officers have no other way to write attendance.
select throws_ok(
  $$insert into public.attendance (meeting_id, member_id, status, method)
    values ('00000000-0000-0000-0000-00000000000a', auth.uid(), 'Present', 'QR code')$$,
  '42501', null, 'An officer cannot fake a QR code check-in');
select throws_ok(
  $$update public.attendance set marked_by = pg_temp.member('900003')$$,
  '42501', null, 'An officer cannot blame a mark on someone else');
select throws_ok('delete from public.attendance', '42501', null, 'An officer cannot delete attendance');

-- Someone marked absent shows up late.
select public.open_check_in('00000000-0000-0000-0000-00000000000a', 5);
reset role;
select pg_temp.sign_in_as('900009');
select lives_ok(
  $$select public.check_in((select code from public.open_code('00000000-0000-0000-0000-00000000000a')))$$,
  'Someone marked absent can still check in');
select results_eq(
  $$select status, method, marked_by from public.attendance where member_id = auth.uid()
    and meeting_id = '00000000-0000-0000-0000-00000000000a'$$,
  $$values ('Present', 'QR code', null::uuid)$$, 'Checking in replaces the absence');

-- An officer already marked this person present.
reset role;
select pg_temp.sign_in_as('900004');
select pg_temp.mark('900003', 'Present');
reset role;
select pg_temp.sign_in_as('900003');
select public.check_in(pg_temp.code_of('00000000-0000-0000-0000-00000000000a'));
select is(
  pg_temp.attendance_of('900003'), 'Present, Officer', 'Scanning after an officer marked them changes nothing');


-- ===== Counts and quorum =====

-- Meeting A now has 900003, 900005, and 900009 present. Seven members can attend: the
-- adviser, the student admin, and 900003, 900004, 900005, 900008, and 900009.
-- Anyone added to seed.sql would change these, so everyone else is removed first.
reset role;
set local request.jwt.claims = '';
delete from auth.users where id in (
  select id from public.members where student_number not in
    ('900001', '900002', '900003', '900004', '900005', '900006', '900007', '900008', '900009', '900012')
);
select pg_temp.sign_in_as('900004');
create function pg_temp.quorum() returns text
language sql as $$
  select present_count || ' of ' || needed_count
  from public.meeting_quorum('00000000-0000-0000-0000-00000000000a');
$$;
select is(
  (select public.attended_count(meetings) from public.meetings where title = 'Meeting A'),
  3::bigint, 'An officer sees how many attended');
select is(pg_temp.quorum(), '3 of 4', 'Half of 7 active members rounds up to 4');
select pg_temp.mark('900008', 'Excused absence');
select is(pg_temp.quorum(), '3 of 4', 'An excused absence does not count as present');
select is(
  (select public.attended_count(meetings) from public.meetings where title = 'Meeting A'),
  3::bigint, 'An excused absence does not count as attended');
update public.meetings set quorum_rule = 'Half of officers' where title = 'Meeting A';
select is(pg_temp.quorum(), '2 of 2', 'Half of officers counts only people with a position');
update public.meetings set quorum_rule = 'A set number', quorum_number = 6 where title = 'Meeting A';
select is(pg_temp.quorum(), '3 of 6', 'A set number is used as it is');
select throws_ok(
  $$update public.meetings set quorum_number = null where title = 'Meeting A'$$,
  '23514', null, 'A set number needs a number');
select throws_ok(
  $$update public.meetings set quorum_number = 0 where title = 'Meeting A'$$,
  '23514', null, 'Quorum cannot be zero');
select results_eq(
  $$select full_name from public.meeting_roster('00000000-0000-0000-0000-00000000000b')$$,
  $$values ('Alex Admin'), ('Avery Adviser'), ('Casey Class'), ('Emery Executive'),
    ('Glenn General'), ('Parker Pending'), ('Sam Secretary'), ('Terry Treasurer')$$,
  'The list has everyone who can attend, and people who already have a row');


-- ===== Editing meetings =====

select throws_ok(
  $$insert into public.meetings (title, meeting_date, start_time) values (' ', '2026-01-01', '15:00')$$,
  '23514', null, 'A meeting needs a title');
select throws_ok(
  $$insert into public.meetings (title, meeting_date, start_time, end_time)
    values ('x', '2026-01-01', '15:00', '14:00')$$,
  '23514', null, 'A meeting cannot end before it starts');
select throws_ok(
  $$update public.meetings set quorum_rule = 'Nobody' where title = 'Meeting B'$$, '23514', null, 'A quorum rule must be on the list');


-- ===== Agendas =====

select lives_ok(
  $$insert into public.agenda_items (meeting_id, section, content)
    values ('00000000-0000-0000-0000-00000000000a', 'Reports', 'four')$$,
  'A class officer can add an agenda item');
select is(pg_temp.agenda_order(), 'one two three other four', 'A new item goes last');
select public.move_agenda_item('00000000-0000-0000-0000-000000000003', true);
select is(pg_temp.agenda_order(), 'one three two other four', 'An item can move up');
select public.move_agenda_item('00000000-0000-0000-0000-000000000001', false);
select is(pg_temp.agenda_order(), 'three one two other four', 'An item can move down');
select public.move_agenda_item('00000000-0000-0000-0000-000000000003', true);
select is(pg_temp.agenda_order(), 'three one two other four', 'The first item stays first');
-- "other" is in another section, so "two" trades places with "four".
select public.move_agenda_item('00000000-0000-0000-0000-000000000002', false);
select is(pg_temp.agenda_order(), 'three one four other two', 'An item only moves within its own section');
select throws_ok(
  'select public.move_agenda_item(gen_random_uuid(), true)', 'P0001', null, 'An item that is gone cannot move');
select throws_ok(
  $$update public.agenda_items set section = 'Secret'$$, '23514', null, 'A section must be on the list');
select throws_ok(
  $$update public.agenda_items set status = 'Secret'$$, '23514', null, 'A status must be on the list');
select throws_ok(
  $$update public.agenda_items set content = ' '$$, '23514', null, 'An agenda item needs text');
select throws_ok(
  $$update public.agenda_items set meeting_id = '00000000-0000-0000-0000-00000000000b'$$,
  '42501', null, 'An item cannot move to another meeting');

-- The two permissions are checked separately.
reset role;
update public.roles set permissions = array['view_meetings', 'edit_agendas'] where name = 'Class Officer';
select pg_temp.sign_in_as('900004');
select results_eq(
  $$update public.agenda_items set notes = 'New' where content = 'one' returning notes$$,
  $$values ('New')$$, 'Someone with only edit_agendas can edit the agenda');
select is_empty(
  $$update public.meetings set title = 'Hacked' returning id$$,
  'Someone with only edit_agendas cannot edit the meeting');
select throws_ok(
  $$insert into public.meetings (title, meeting_date, start_time) values ('x', '2026-01-01', '15:00')$$,
  '42501', null, 'Someone with only edit_agendas cannot add a meeting');
select is_empty(
  'delete from public.meetings returning id', 'Someone with only edit_agendas cannot delete a meeting');
select is_empty(
  $$select * from public.open_code('00000000-0000-0000-0000-00000000000a')$$,
  'Someone with only edit_agendas cannot get the code');
reset role;
update public.roles set permissions = array['view_meetings', 'create_meetings'] where name = 'Class Officer';
select pg_temp.sign_in_as('900004');
select is_empty(
  $$update public.agenda_items set notes = 'Hacked' returning id$$,
  'Someone with only create_meetings cannot edit the agenda');
select throws_ok(
  $$insert into public.agenda_items (meeting_id, section, content)
    values ('00000000-0000-0000-0000-00000000000a', 'Reports', 'x')$$,
  '42501', null, 'Someone with only create_meetings cannot add agenda items');
select is_empty(
  'delete from public.agenda_items returning id',
  'Someone with only create_meetings cannot delete agenda items');


-- ===== Executive officers, admins, and the adviser =====

create function pg_temp.manages_meetings(number text, person text) returns setof text
language plpgsql as $$
begin
  perform pg_temp.sign_in_as(number);
  return next lives_ok(
    $sql$insert into public.meetings (title, meeting_date, start_time) values ('x', '2026-01-01', '15:00')$sql$,
    person || ' can add a meeting');
  return next lives_ok(
    $sql$select public.open_check_in('00000000-0000-0000-0000-00000000000a', 5)$sql$,
    person || ' can open check-in');
end;
$$;

reset role;
select * from pg_temp.manages_meetings('900003', 'An executive officer');
reset role;
select * from pg_temp.manages_meetings('900002', 'A student admin');
reset role;
select * from pg_temp.manages_meetings('900001', 'The adviser');


-- ===== Deleting =====

select results_eq(
  $$delete from public.meetings where title = 'Meeting A' returning title$$,
  $$values ('Meeting A')$$, 'A meeting can be deleted');
reset role;
select is((select count(*)::integer from public.agenda_items), 0, 'Deleting a meeting deletes its agenda');
select is(
  (select count(*)::integer from public.attendance), 2, 'Deleting a meeting deletes only its own attendance');

-- 900008 checked in to meeting B, and marks 900005 there before leaving.
select pg_temp.sign_in_as('900008');
select public.mark_attendance(
  '00000000-0000-0000-0000-00000000000b', pg_temp.member('900005'), 'Present');
reset role;
set local request.jwt.claims = '';
delete from auth.users where id = pg_temp.member('900008');
select results_eq(
  $$select status from public.attendance where member_id = pg_temp.member('900005')$$,
  $$values ('Present')$$, 'A mark stays after the officer deletes their account');

select * from finish();
rollback;
