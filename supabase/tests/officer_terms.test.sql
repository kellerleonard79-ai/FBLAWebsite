-- Tries to break each rule for officer terms: one person for each position, moving
-- tasks, undoing a winner, and what old officers can see. Uses the made-up members in
-- seed.sql.
-- Run with: supabase test db
-- Everything is undone at the end, so the tests can run again and again.

begin;
create extension if not exists pgtap with schema extensions;
select * from no_plan();

-- Acts as a signed-in member, the same way the website's requests do.
create function pg_temp.sign_in_as(number text) returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', pg_temp.member(number))::text, true);
  perform set_config('role', 'authenticated', true);
end;
$$;

-- Acts as us in the SQL Editor, where nobody is signed in.
create function pg_temp.be_the_owner() returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '', true);
  perform set_config('role', 'postgres', true);
end;
$$;

-- These look things up for the tests. "security definer" lets them do it even while
-- a test is acting as someone who cannot.
create function pg_temp.member(number text) returns uuid
language sql security definer as $$
  select id from public.members where student_number = number;
$$;
create function pg_temp.job(number text) returns text
language sql security definer as $$
  select role || ', ' || coalesce(position, 'none') from public.members where student_number = number;
$$;
-- Such as "Executive President (Executive Officer), ended".
create function pg_temp.terms(number text) returns text[]
language sql security definer as $$
  select array(
    select position || ' (' || role || '), ' || case when end_date is null then 'now' else 'ended' end
    from public.officer_terms where member_id = pg_temp.member(number) order by id
  );
$$;
create function pg_temp.people_on(task_title text) returns text[]
language sql security definer as $$
  select array(
    select student_number from public.members
    where id in (select member_id from public.task_people
      where task_id = (select id from public.tasks where title = task_title))
    order by student_number
  );
$$;
-- Gives a position the way an admin does on a profile page.
create function pg_temp.give(number text, new_position text) returns void
language plpgsql as $$
begin
  perform pg_temp.sign_in_as('900002');
  update public.members set position = new_position where id = pg_temp.member(number);
  perform pg_temp.be_the_owner();
end;
$$;
-- Makes every ended term look like it ended this many days ago.
create function pg_temp.set_days_ago(days integer) returns void
language sql security definer as $$
  update public.officer_terms
  set start_date = public.today_at_school() - 100, end_date = public.today_at_school() - days
  where end_date is not null;
$$;

-- Starts with only these rows, so changes to seed.sql cannot break the tests.
delete from public.task_submissions;
delete from public.tasks;
delete from public.meetings;
delete from public.archive_items;
delete from public.bookkeeping_accounts;
delete from public.candidates;
delete from public.elections;


-- ===== The terms we start with =====

select is(pg_temp.terms('900003'), array['Executive President (Executive Officer), now'],
  'An officer has a term');
select is(pg_temp.terms('900005'), '{}', 'A general member has no terms');
select results_eq(
  'select count(*)::integer from public.officer_terms where end_date is null',
  'select count(*)::integer from public.members where position is not null',
  'Every officer has one term that has not ended');


-- ===== Nobody can use the table =====

create function pg_temp.cannot_touch_terms(person text) returns setof text
language plpgsql as $$
begin
  return next throws_ok('select * from public.officer_terms', '42501', null,
    person || ' cannot read the terms table');
  return next throws_ok(
    $sql$insert into public.officer_terms (member_id, position, role, start_date, end_date)
      values (auth.uid(), 'Executive President', 'Admin', current_date, current_date)$sql$,
    '42501', null, person || ' cannot add a term');
  return next throws_ok('update public.officer_terms set end_date = current_date', '42501', null,
    person || ' cannot change a term');
  return next throws_ok('delete from public.officer_terms', '42501', null,
    person || ' cannot delete a term');
  return next throws_ok('select public.unfinished_tasks(gen_random_uuid())', '42501', null,
    person || ' cannot list someone''s unfinished tasks');
  return next throws_ok($sql$select public.move_tasks('{}', auth.uid(), auth.uid())$sql$,
    '42501', null, person || ' cannot move tasks');
  return next throws_ok($sql$select public.give_back_position(auth.uid(), 'Executive President')$sql$,
    '42501', null, person || ' cannot give back a position');
end;
$$;

select pg_temp.sign_in_as('900005');
select * from pg_temp.cannot_touch_terms('A general member');
select pg_temp.sign_in_as('900003');
select * from pg_temp.cannot_touch_terms('An officer');
select pg_temp.sign_in_as('900002');
select * from pg_temp.cannot_touch_terms('An admin');
select pg_temp.be_the_owner();
set local role anon;
select * from pg_temp.cannot_touch_terms('Someone signed out');
select throws_ok('select * from public.old_terms()', '42501', null, 'Someone signed out cannot ask for old terms');
select throws_ok($$select public.had_role_or_higher('Applicant')$$, '42501', null,
  'Someone signed out cannot ask about an old role');
select throws_ok($$select public.had_position('Executive President')$$, '42501', null,
  'Someone signed out cannot ask about an old position');


-- ===== When a position changes hands =====

select pg_temp.be_the_owner();
insert into public.tasks (id, title, committee_id, everyone_must_submit, added_by) values
  ('00000000-0000-0000-0000-000000000001', 'Unfinished', null, false, pg_temp.member('900002')),
  ('00000000-0000-0000-0000-000000000002', 'With the new officer', null, true, pg_temp.member('900002')),
  ('00000000-0000-0000-0000-000000000003', 'Turned in', null, true, pg_temp.member('900002')),
  ('00000000-0000-0000-0000-000000000004', 'Finished by someone else', null, false, pg_temp.member('900002')),
  ('00000000-0000-0000-0000-000000000005', 'Only someone else turned in', null, true, pg_temp.member('900002')),
  ('00000000-0000-0000-0000-000000000006', 'For a committee', (select id from public.committees limit 1),
    false, pg_temp.member('900002')),
  ('00000000-0000-0000-0000-000000000007', 'Not theirs', null, false, pg_temp.member('900002'));
insert into public.task_people (task_id, member_id)
select tasks.id, pg_temp.member('900003') from public.tasks where title <> 'Not theirs';
insert into public.task_people (task_id, member_id) values
  ('00000000-0000-0000-0000-000000000002', pg_temp.member('900005')),
  ('00000000-0000-0000-0000-000000000004', pg_temp.member('900008')),
  ('00000000-0000-0000-0000-000000000005', pg_temp.member('900008')),
  ('00000000-0000-0000-0000-000000000007', pg_temp.member('900008'));
insert into public.task_submissions (task_id, member_id, body) values
  ('00000000-0000-0000-0000-000000000003', pg_temp.member('900003'), 'Done'),
  ('00000000-0000-0000-0000-000000000004', pg_temp.member('900008'), 'Done'),
  ('00000000-0000-0000-0000-000000000005', pg_temp.member('900008'), 'Done');

-- 900005 replaces 900003 as president.
select pg_temp.sign_in_as('900002');
select lives_ok(
  $$update public.members set position = 'Executive President' where student_number = '900005'$$,
  'An admin can give out a position that someone has');
select pg_temp.be_the_owner();
select is(pg_temp.job('900005'), 'Executive Officer, Executive President', 'The new officer has the position and role');
select is(pg_temp.job('900003'), 'General Member, none', 'The old officer loses the position and role');
select is(pg_temp.terms('900003'), array['Executive President (Executive Officer), ended'],
  'The old officer''s term ends');
select is(pg_temp.terms('900005'), array['Executive President (Executive Officer), now'],
  'The new officer''s term starts');
select is((select end_date from public.officer_terms where member_id = pg_temp.member('900003')),
  public.today_at_school(), 'The term ends today');

select is(pg_temp.people_on('Unfinished'), array['900005'], 'An unfinished task moves');
select is(pg_temp.people_on('With the new officer'), array['900005'],
  'A task that both people had stays with the new officer');
select is(pg_temp.people_on('Turned in'), array['900003'], 'A task they turned in does not move');
select is(pg_temp.people_on('Finished by someone else'), array['900003', '900008'],
  'A task that someone else finished does not move');
select is(pg_temp.people_on('Only someone else turned in'), array['900005', '900008'],
  'A task moves if everyone must turn something in and they did not');
select is(pg_temp.people_on('For a committee'), array['900003'], 'A committee''s task does not move');
select is(pg_temp.people_on('Not theirs'), array['900008'], 'Other people''s tasks do not move');

-- The database refuses two officers even if the triggers are off.
set local session_replication_role = replica;
select throws_ok(
  $$update public.members set position = 'Executive President' where student_number = '900003'$$,
  '23505', null, 'Two people can never have the same position');
set local session_replication_role = origin;

-- Saving a profile without changing the position must not start a new term.
select pg_temp.sign_in_as('900002');
update public.members set dues_paid = not dues_paid, position = position where student_number = '900005';
select pg_temp.be_the_owner();
select is(pg_temp.terms('900005'), array['Executive President (Executive Officer), now'],
  'Other changes do not start a new term');

-- With nobody in the position for a while, the tasks wait for the next officer.
select pg_temp.give('900005', null);
select is(pg_temp.people_on('Unfinished'), array['900005'], 'With no new officer, tasks stay where they are');
insert into public.task_submissions (task_id, member_id, body)
values ('00000000-0000-0000-0000-000000000005', pg_temp.member('900005'), 'Done late');
insert into public.tasks (title, everyone_must_submit, added_by) values ('New personal task', false, pg_temp.member('900002'));
insert into public.task_people select id, pg_temp.member('900005') from public.tasks where title = 'New personal task';
select pg_temp.give('900009', 'Executive President');
select is(pg_temp.people_on('Unfinished'), array['900009'], 'The next officer gets the waiting tasks');
select is(pg_temp.people_on('Only someone else turned in'), array['900005', '900008'],
  'A task they turned in while it waited does not move');
select is(pg_temp.people_on('New personal task'), array['900005'],
  'A task they got after their term does not move');
select is(pg_temp.terms('900009'),
  array['Executive Secretary (Executive Officer), ended', 'Executive President (Executive Officer), now'],
  'Someone who changes positions ends one term and starts another');


-- ===== Who can take a position =====

select pg_temp.sign_in_as('900005');
update public.members set position = 'Executive President' where student_number = '900008';
select is(pg_temp.job('900009'), 'Executive Officer, Executive President',
  'A general member cannot take away a position');
select throws_ok($$update public.members set position = 'Executive President' where id = auth.uid()$$,
  '42501', null, 'A general member cannot take a position');
select pg_temp.sign_in_as('900008');
select throws_ok($$update public.members set position = 'Executive President' where id = auth.uid()$$,
  '42501', null, 'An officer cannot take a different position');
select throws_ok('update public.members set position = null where id = auth.uid()',
  '42501', null, 'An officer cannot end their own term');
select pg_temp.sign_in_as('900002');
select throws_ok($$update public.members set position = 'Executive President' where id = auth.uid()$$,
  '42501', null, 'An admin cannot take a position');
select is(pg_temp.job('900009'), 'Executive Officer, Executive President', 'A refused change ends nobody''s term');

-- An admin who has a position can give it to someone else, but cannot change
-- anything else about themselves.
select pg_temp.be_the_owner();
update public.members set position = 'Executive Secretary' where student_number = '900002';
select pg_temp.sign_in_as('900002');
select throws_ok('update public.members set position = null where id = auth.uid()',
  '42501', null, 'An admin cannot clear their own position');
select lives_ok(
  $$update public.members set position = 'Executive Secretary' where student_number = '900005'$$,
  'An admin can give their own position to someone else');
select is(pg_temp.job('900002'), 'Admin, none', 'They lose the position, but stay an admin');
select is(pg_temp.terms('900002'), array['Executive Secretary (Executive Officer), ended'],
  'An admin''s term saves the position''s role, not Admin');
select throws_ok('update public.members set dues_paid = not dues_paid where id = auth.uid()',
  '42501', null, 'An admin still cannot change their own row');


-- ===== The 4 weeks =====

-- 900003 was president, and is now a general member.
create function pg_temp.answers() returns text
language sql as $$
  select concat_ws(' ',
    public.had_role_or_higher('Admin'), public.had_role_or_higher('Executive Officer'),
    public.had_role_or_higher('Class Officer'), public.had_position('Executive President'),
    public.had_position('Executive Treasurer'));
$$;

select pg_temp.sign_in_as('900003');
select is(pg_temp.answers(), 'f t t t f', 'An old officer had their role, lower roles, and their position');
select is(public.had_role_or_higher('Not a role'), false, 'A role that does not exist is false');
select is(public.had_role_or_higher(null), false, 'An empty role is false');
select is(public.had_position(null), false, 'An empty position is false');
select results_eq('select officer_position, role, last_day from public.old_terms()',
  $$values ('Executive President', 'Executive Officer',
    (now() at time zone 'America/Chicago')::date + 28)$$, 'An old officer can ask for their last day');

select pg_temp.be_the_owner();
select pg_temp.set_days_ago(28);
select pg_temp.sign_in_as('900003');
select is(pg_temp.answers(), 'f t t t f', 'The access still works on the last day');
select pg_temp.be_the_owner();
select pg_temp.set_days_ago(29);
select pg_temp.sign_in_as('900003');
select is(pg_temp.answers(), 'f f f f f', 'The access ends by itself after the last day');
select is_empty('select * from public.old_terms()', 'After that, there is no old term to show');
select pg_temp.be_the_owner();
select pg_temp.set_days_ago(1);

select pg_temp.sign_in_as('900005');
select is(public.had_position('Executive President'), true, 'Someone with a new position still had the old one');
select is(public.had_position('Executive Secretary'), false, 'A position they have now is not an old one');
select pg_temp.sign_in_as('900008');
select is(pg_temp.answers(), 'f f f f f', 'An officer whose term has not ended has no old terms');
select pg_temp.sign_in_as('900002');
select is(public.had_role_or_higher('Admin'), false, 'An old position never gives the Admin role');

-- Accounts that are not active never get it.
select pg_temp.be_the_owner();
update public.members set status = 'pending' where student_number = '900003';
select pg_temp.sign_in_as('900003');
select is(pg_temp.answers(), 'f f f f f', 'A pending member has no old access');
select pg_temp.be_the_owner();
update public.members set status = 'active' where student_number = '900003';


-- ===== What old officers can see and change =====

insert into public.archive_items (id, title, category, folder, lowest_role, link, added_by) values
  ('00000000-0000-0000-0000-0000000000a1', 'For members', 'x', 'x', 'General Member', 'https://example.com', pg_temp.member('900003')),
  ('00000000-0000-0000-0000-0000000000a2', 'For class officers', 'x', 'x', 'Class Officer', 'https://example.com', pg_temp.member('900003')),
  ('00000000-0000-0000-0000-0000000000a3', 'For executives', 'x', 'x', 'Executive Officer', 'https://example.com', pg_temp.member('900003')),
  ('00000000-0000-0000-0000-0000000000a4', 'For admins', 'x', 'x', 'Admin', 'https://example.com', pg_temp.member('900002'));
insert into public.archive_items (title, category, folder, lowest_role, file_path, added_by) values
  ('Executive file', 'x', 'x', 'Executive Officer', pg_temp.member('900003') || '/executive.pdf', pg_temp.member('900003')),
  ('Admin file', 'x', 'x', 'Admin', pg_temp.member('900002') || '/admin.pdf', pg_temp.member('900002'));
insert into public.meetings (id, title, meeting_date, start_time) values
  ('00000000-0000-0000-0000-00000000000a', 'Meeting A', current_date, '15:00');
update public.meetings set check_in_closes_at = now() + interval '5 minutes';
insert into public.meeting_codes values ('00000000-0000-0000-0000-00000000000a', 'secret-code');
insert into public.agenda_items (id, meeting_id, section, content) values
  ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-00000000000a', 'Reports', 'one');
insert into public.agenda_links values
  ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a3');
insert into public.attendance (meeting_id, member_id, status, method) values
  ('00000000-0000-0000-0000-00000000000a', pg_temp.member('900008'), 'Present', 'QR code');
insert into public.bookkeeping_accounts (id, name, starting_balance, added_by) values
  ('00000000-0000-0000-0000-0000000000c1', 'Main', 10, pg_temp.member('900008'));
insert into public.bookkeeping_transactions (account_id, type, amount, transaction_date, added_by) values
  ('00000000-0000-0000-0000-0000000000c1', 'Money in', 5, current_date, pg_temp.member('900008'));

-- Lists everything that this person can see.
create function pg_temp.sees() returns text[]
language sql as $$
  select array[
    'archives ' || (select count(*) from public.archive_items),
    'file ' || public.can_see_archive_file(pg_temp.member('900003') || '/executive.pdf'),
    'admin file ' || public.can_see_archive_file(pg_temp.member('900002') || '/admin.pdf'),
    'tasks ' || (select count(*) from public.tasks where title = 'Not theirs'),
    'attendance ' || (select count(*) from public.attendance),
    'count ' || coalesce((select attended_count::text from (
      select public.attended_count(meetings) as attended_count from public.meetings) as counts), 'hidden'),
    'roster ' || (select count(*) > 0 from public.meeting_roster('00000000-0000-0000-0000-00000000000a')),
    'quorum ' || (select count(*) from public.meeting_quorum('00000000-0000-0000-0000-00000000000a')),
    'accounts ' || (select count(*) from public.bookkeeping_accounts),
    'transactions ' || (select count(*) from public.bookkeeping_transactions)
  ];
$$;

select pg_temp.sign_in_as('900003');
select is(pg_temp.sees(), array['archives 4', 'file true', 'admin file false', 'tasks 1', 'attendance 1',
  'count 1', 'roster true', 'quorum 1', 'accounts 1', 'transactions 1'],
  'An old executive officer still sees what they could, but nothing for admins');
select is((select public.added_by_name(bookkeeping_accounts) from public.bookkeeping_accounts),
  'Terry Treasurer', 'An old executive officer sees who added an account');
select is_empty($$select * from public.open_code('00000000-0000-0000-0000-00000000000a')$$,
  'An old officer cannot get the check-in code');

-- 900003 used to have manage_bookkeeping. None of these may work now.
select throws_ok($$insert into public.bookkeeping_accounts (name, starting_balance) values ('Mine', 1)$$,
  '42501', null, 'An old president cannot add an account');
select is_empty($$update public.bookkeeping_accounts set name = 'Mine' returning id$$, 'An old president cannot edit an account');
select is_empty('delete from public.bookkeeping_accounts returning id', 'An old president cannot delete an account');
select throws_ok($$insert into public.bookkeeping_transactions (account_id, type, amount, transaction_date)
  values ('00000000-0000-0000-0000-0000000000c1', 'Money out', 1, current_date)$$,
  '42501', null, 'An old president cannot add a transaction');
select is_empty('update public.bookkeeping_transactions set amount = 1 returning id', 'An old president cannot edit a transaction');
select is_empty('delete from public.bookkeeping_transactions returning id', 'An old president cannot delete a transaction');

select throws_ok($$insert into public.archive_items (title, category, folder, lowest_role, link)
  values ('x', 'x', 'x', 'Executive Officer', 'https://example.com')$$,
  '42501', null, 'An old officer cannot add an item above their role now');
select results_eq($$update public.archive_items set title = title || '!' returning lowest_role$$,
  $$values ('General Member')$$, 'An old officer can edit their own items only at their role now');
select results_eq('delete from public.archive_items returning lowest_role',
  $$values ('General Member')$$, 'An old officer can delete their own items only at their role now');
select is(public.role_allows_archive_file(pg_temp.member('900003') || '/executive.pdf'), false,
  'An old officer cannot delete a file above their role now');

select throws_ok($$select public.save_task('00000000-0000-0000-0000-000000000007', 'x', '', null, null, false,
  array[auth.uid()])$$, '42501', null, 'An old officer cannot edit a task');
select is_empty('delete from public.tasks returning id', 'An old officer cannot delete a task');
select is_empty('delete from public.task_submissions where member_id <> auth.uid() returning id',
  'An old officer cannot delete other people''s work');
select throws_ok($$insert into public.task_submissions (task_id, body)
  values ('00000000-0000-0000-0000-000000000007', 'x')$$, '42501', null,
  'An old officer cannot turn in work for a task they can only see');
select is(public.can_delete_task_file('00000000-0000-0000-0000-000000000007/' || pg_temp.member('900008') || '/x.pdf'),
  false, 'An old officer cannot delete other people''s task files');

select throws_ok($$insert into public.meetings (title, meeting_date, start_time) values ('x', current_date, '15:00')$$,
  '42501', null, 'An old officer cannot add a meeting');
select is_empty($$update public.meetings set title = 'x' returning id$$, 'An old officer cannot edit a meeting');
select is_empty('delete from public.meetings returning id', 'An old officer cannot delete a meeting');
select throws_ok($$select public.mark_attendance('00000000-0000-0000-0000-00000000000a', auth.uid(), 'Present')$$,
  '42501', null, 'An old officer cannot mark attendance');
select throws_ok($$select public.open_check_in('00000000-0000-0000-0000-00000000000a', 5)$$,
  '42501', null, 'An old officer cannot open check-in');
select throws_ok($$select public.close_check_in('00000000-0000-0000-0000-00000000000a')$$,
  '42501', null, 'An old officer cannot close check-in');
select throws_ok($$insert into public.agenda_links values
  ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a2')$$,
  '42501', null, 'An old officer cannot link an archive item');
select is_empty('delete from public.agenda_links returning agenda_item_id', 'An old officer cannot remove a link');

-- A class officer who used to be an executive can edit agendas, but may link only
-- what a class officer can.
select pg_temp.give('900003', 'Senior Class President');
select pg_temp.sign_in_as('900003');
select is((select count(*)::integer from public.archive_items where title = 'For executives'), 1,
  'A class officer who was an executive still sees executive items');
select throws_ok($$insert into public.agenda_links values
  ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a3')$$,
  '42501', null, 'They cannot link an executive item');
select is_empty('delete from public.agenda_links returning agenda_item_id', 'They cannot remove a link to an executive item');
select lives_ok($$insert into public.agenda_links values
  ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a2')$$,
  'They can link a class officer item');
select is_empty('update public.bookkeeping_accounts set name = name returning id',
  'They still cannot change bookkeeping');

-- An old class officer sees less than an old executive officer.
select pg_temp.give('900004', null);
select pg_temp.sign_in_as('900004');
select is(pg_temp.sees(), array['archives 1', 'file false', 'admin file false', 'tasks 1', 'attendance 1',
  'count 1', 'roster true', 'quorum 1', 'accounts 0', 'transactions 0'],
  'An old class officer sees tasks and attendance, but not bookkeeping');

-- After 4 weeks, they see what any other member does.
select pg_temp.give('900003', null);
select pg_temp.set_days_ago(29);
select pg_temp.sign_in_as('900003');
select is(pg_temp.sees(), array['archives 0', 'file false', 'admin file false', 'tasks 0', 'attendance 0',
  'count hidden', 'roster false', 'quorum 0', 'accounts 0', 'transactions 0'],
  'After 4 weeks, an old officer sees only what a general member does');
select is((select count(*)::integer from public.meetings), 1, 'They still use the site as a member');


-- ===== Graduating =====

select pg_temp.sign_in_as('900002');
update public.members set status = 'graduated' where student_number = '900008';
select pg_temp.be_the_owner();
select is((select position from public.members where student_number = '900008'), null, 'Graduating clears the position');
select is(pg_temp.terms('900008'), array['Executive Treasurer (Executive Officer), ended'], 'Graduating ends the term');
select pg_temp.sign_in_as('900008');
select is(pg_temp.answers(), 'f f f f f', 'A graduate has no old access');
select is(pg_temp.sees(), array['archives 0', 'file false', 'admin file false', 'tasks 0', 'attendance 0',
  'count hidden', 'roster false', 'quorum 0', 'accounts 0', 'transactions 0'], 'A graduate sees nothing');
select pg_temp.give('900008', 'Executive Treasurer');
select is((select position from public.members where student_number = '900008'), null, 'A graduate cannot be given a position');
select pg_temp.give('900004', 'Executive Treasurer');
select is(pg_temp.people_on('Not theirs'), array['900004'], 'A graduate''s tasks move to the next officer');

-- The nightly job that moves up grades does the same.
-- 900002 is the admin for the rest of the tests, so they must not graduate too.
update public.members set grade = 9 where student_number = '900002';
update public.members set grade = 12 where student_number = '900004';
-- Pretends that this school year has not been done yet.
delete from public.grade_updates;
select public.move_up_grades();
select is(pg_temp.terms('900004'), array['Junior Class President (Class Officer), ended',
  'Executive Treasurer (Executive Officer), ended'], 'Graduating at the end of the year ends the term');


-- ===== Winning and undoing an election =====

-- 900020 is the president. 900021 runs for president, and is the secretary now.
select pg_temp.be_the_owner();
insert into auth.users (id, email, email_confirmed_at, raw_user_meta_data)
select gen_random_uuid(), 'student' || number || '@example.com', now(),
  json_build_object('full_name', 'Person ' || number, 'student_number', number, 'grade', '10')::jsonb
from unnest(array['900020', '900021', '900022']) as number;
update public.members set status = 'active', role = 'General Member'
where student_number in ('900020', '900021', '900022');
update public.members set position = 'Executive President' where student_number = '900020';
update public.members set position = 'Executive Secretary' where student_number = '900021';
delete from public.tasks where title = 'Unfinished';
insert into public.tasks (title, everyone_must_submit, added_by) values
  ('President''s job', false, pg_temp.member('900002')),
  ('Winner''s own', false, pg_temp.member('900002'));
insert into public.task_people
select id, pg_temp.member('900020') from public.tasks where title = 'President''s job';

alter table public.races disable trigger check_race_can_change;
insert into public.elections (id, name, filing_deadline, rules, voting)
values ('00000000-0000-0000-0000-0000000000e1', 'Test', now(), 'x', 'Closed');
insert into public.races (id, election_id, position) values
  ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-0000000000e1', 'Executive President');
insert into public.candidates (id, election_id, race_id, member_id, status, rules_accepted, endorsement_path)
select new_candidate.id::uuid, '00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000f1',
  pg_temp.member(number), 'Approved', true, pg_temp.member(number) || '/x.pdf'
from (values ('00000000-0000-0000-0000-0000000000d1', '900021'),
  ('00000000-0000-0000-0000-0000000000d2', '900022'),
  ('00000000-0000-0000-0000-0000000000d3', '900020')) as new_candidate (id, number);
insert into public.candidate_totals
select id, 3 from public.candidates where election_id = '00000000-0000-0000-0000-0000000000e1'
on conflict (candidate_id) do update set votes = 3;

create function pg_temp.confirm(which_candidate text) returns void language sql as $$
  select public.confirm_winner(('00000000-0000-0000-0000-0000000000' || which_candidate)::uuid);
$$;
create function pg_temp.undo() returns void language sql as $$
  select public.undo_winner('00000000-0000-0000-0000-0000000000f1');
$$;

select pg_temp.sign_in_as('900002');
select lives_ok($$select pg_temp.confirm('d1')$$, 'An admin can confirm a winner for a taken position');
select is(pg_temp.job('900021'), 'Executive Officer, Executive President', 'The winner gets the position right away');
select is(pg_temp.job('900020'), 'General Member, none', 'The old officer''s term ends right away');
select is(pg_temp.people_on('President''s job'), array['900021'], 'The old officer''s task moves to the winner');

select pg_temp.be_the_owner();
insert into public.task_people
select id, pg_temp.member('900021') from public.tasks where title = 'Winner''s own';
select pg_temp.sign_in_as('900002');
select lives_ok('select pg_temp.undo()', 'An admin can undo the winner');
select is(pg_temp.job('900020'), 'Executive Officer, Executive President', 'Undoing gives the position back to the old officer');
select is(pg_temp.job('900021'), 'Executive Officer, Executive Secretary', 'The winner goes back to their old position');
select is(pg_temp.people_on('President''s job'), array['900020'], 'The old officer''s task goes back');
select is(pg_temp.people_on('Winner''s own'), array['900021'], 'The winner''s own task stays with them');
select pg_temp.sign_in_as('900021');
select is(public.had_position('Executive President'), false, 'An undone win gives no old access');
select pg_temp.sign_in_as('900020');
select is_empty('select * from public.old_terms()', 'The old officer is an officer again, with no old term');

-- Choosing a different winner in a tie.
select pg_temp.sign_in_as('900002');
select pg_temp.confirm('d1');
select pg_temp.confirm('d2');
select is(pg_temp.job('900022'), 'Executive Officer, Executive President', 'A second winner replaces the first');
select is(pg_temp.job('900021'), 'Executive Officer, Executive Secretary', 'The first winner goes back');
select is(pg_temp.people_on('President''s job'), array['900022'], 'The task follows to the second winner');
select pg_temp.undo();
select is(pg_temp.job('900020'), 'Executive Officer, Executive President',
  'Undoing the second winner still gives it back to the real old officer');
select is(pg_temp.people_on('President''s job'), array['900020'], 'And so does their task');

-- Undoing must not push anyone else out.
select pg_temp.confirm('d1');
select pg_temp.give('900005', 'Executive President');
select pg_temp.give('900022', 'Executive Secretary');
select pg_temp.sign_in_as('900002');
select pg_temp.undo();
select is(pg_temp.job('900005'), 'Executive Officer, Executive President',
  'Undoing keeps someone who was given the position later');
select is(pg_temp.job('900022'), 'Executive Officer, Executive Secretary',
  'Undoing keeps someone who was given the winner''s old position');
select is(pg_temp.job('900021'), 'General Member, none', 'So the winner has no position');
select is(pg_temp.job('900020'), 'General Member, none', 'And the old officer has none either');

-- The old officer may have a new position, or be gone, before the undo.
select pg_temp.give('900020', 'Executive President');
select pg_temp.sign_in_as('900002');
select pg_temp.confirm('d1');
select pg_temp.give('900020', 'Junior Class President');
select pg_temp.sign_in_as('900002');
select pg_temp.undo();
select is(pg_temp.job('900020'), 'Class Officer, Junior Class President',
  'An old officer with a new position keeps the new one');
select pg_temp.give('900022', 'Executive President');
select pg_temp.sign_in_as('900002');
select pg_temp.confirm('d1');
select pg_temp.be_the_owner();
update public.members set status = 'graduated' where student_number = '900022';
select pg_temp.sign_in_as('900002');
select lives_ok('select pg_temp.undo()', 'Undoing works after the old officer graduates');
select is(pg_temp.job('900022'), 'General Member, none', 'A graduate does not get the position back');

-- An officer who wins again keeps their term, even if the win is undone.
select pg_temp.give('900020', 'Executive President');
select pg_temp.sign_in_as('900002');
select pg_temp.confirm('d3');
select pg_temp.undo();
select is(pg_temp.job('900020'), 'Executive Officer, Executive President', 'Undoing a second term keeps the first one');

-- An admin whose position went to the winner can undo it.
select pg_temp.give('900020', null);
update public.members set position = 'Executive President' where student_number = '900002';
select pg_temp.sign_in_as('900002');
select lives_ok($$select pg_temp.confirm('d1')$$, 'An admin can confirm the person who replaces them');
select is(pg_temp.job('900002'), 'Admin, none', 'The admin loses the position');
select lives_ok('select pg_temp.undo()', 'The admin can undo it');
select is(pg_temp.job('900002'), 'Admin, Executive President', 'The admin gets the position back');

-- Nobody else can.
select pg_temp.confirm('d1');
select pg_temp.sign_in_as('900020');
select throws_ok('select pg_temp.undo()', '42501', null, 'An old officer cannot undo the winner to get their position back');
select throws_ok($$select pg_temp.confirm('d3')$$, '42501', null, 'An old officer cannot confirm themselves');
select pg_temp.be_the_owner();
select lives_ok($$delete from auth.users where email = 'student900020@example.com'$$,
  'An old officer''s account can be deleted');


select * from finish();
rollback;
