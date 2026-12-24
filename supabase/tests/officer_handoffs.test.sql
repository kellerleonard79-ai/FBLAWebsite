-- Tries to break each rule for officer handoffs: when one starts, who sees it, who marks
-- its steps, and undoing a winner. Uses the made-up members in seed.sql.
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
create function pg_temp.account(account_name text) returns uuid
language sql security definer as $$
  select id from public.sga_accounts where name = account_name;
$$;
-- The newest handoff from one person to another.
create function pg_temp.handoff(old_number text, new_number text) returns bigint
language sql security definer as $$
  select max(id) from public.handoffs
  where old_officer_id = pg_temp.member(old_number) and new_officer_id = pg_temp.member(new_number);
$$;
-- Every handoff, such as "Executive President: 900003 to 900005".
create function pg_temp.all_handoffs() returns text[]
language sql security definer as $$
  select array(
    select handoffs.position || ': ' ||
      (select student_number from public.members where id = old_officer_id) || ' to ' ||
      (select student_number from public.members where id = new_officer_id)
    from public.handoffs order by id
  );
$$;
create function pg_temp.count_done(which_handoff bigint) returns integer
language sql security definer as $$
  select count(*)::integer from public.handoff_steps where handoff_id = which_handoff;
$$;
-- What the person asking sees in the list, such as "900003 to 900005, 1 of 6".
create function pg_temp.sees() returns text[]
language sql as $$
  select array(
    select old_officer_name || ' to ' || new_officer_name || ', ' || steps_done || ' of ' || steps_total
    from public.handoff_list()
  );
$$;
-- Gives a position the way an admin does on a profile page or the handoff page.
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
-- Tries to mark one of the four steps that have no account.
create function pg_temp.mark(which_handoff bigint, which_step text) returns void
language sql as $$
  insert into public.handoff_steps (handoff_id, step) values (which_handoff, which_step);
$$;

-- Starts with only these rows, so changes to seed.sql cannot break the tests.
delete from public.handoffs;
delete from public.job_guide_entries;
delete from public.sga_accounts;
delete from public.task_submissions;
delete from public.tasks;
delete from public.archive_items;
delete from public.candidates;
delete from public.elections;
-- Every position forgets who had it before the officers it has now.
delete from public.officer_terms where end_date is not null;

insert into public.sga_accounts (name, link, position, login_name, access_notes) values
  ('Instagram', 'https://example.com', 'Executive President', 'sga', 'Ask.'),
  ('Canva', 'https://example.com', 'Executive President', 'sga', 'Ask.'),
  ('Store', 'https://example.com', 'Executive Treasurer', 'sga', 'Ask.');


-- ===== When a handoff starts =====

select pg_temp.give('900005', 'Senior Class President');
select is(pg_temp.all_handoffs(), '{}', 'The first officer in a position gets no handoff');
select pg_temp.sign_in_as('900005');
select is(public.has_handoff(), false, 'The first officer gets no menu link');
select is_empty('select * from public.handoff_list()', 'The first officer sees no handoffs');

select pg_temp.give('900005', null);
select pg_temp.give('900005', 'Senior Class President');
select is(pg_temp.all_handoffs(), '{}', 'Someone who gets their own position back gets no handoff');
select pg_temp.give('900005', null);

insert into public.tasks (id, title, committee_id, everyone_must_submit, added_by) values
  ('00000000-0000-0000-0000-000000000001', 'Unfinished', null, false, pg_temp.member('900002')),
  ('00000000-0000-0000-0000-000000000002', 'Turned in', null, true, pg_temp.member('900002')),
  ('00000000-0000-0000-0000-000000000003', 'For a committee', (select id from public.committees limit 1),
    false, pg_temp.member('900002')),
  ('00000000-0000-0000-0000-000000000004', 'The new officer''s own', null, false, pg_temp.member('900002'));
insert into public.task_people (task_id, member_id)
select id, pg_temp.member('900003') from public.tasks where title <> 'The new officer''s own';
insert into public.task_people values
  ('00000000-0000-0000-0000-000000000004', pg_temp.member('900005'));
insert into public.task_submissions (task_id, member_id, body) values
  ('00000000-0000-0000-0000-000000000002', pg_temp.member('900003'), 'Done');
-- 900004 and 900008 are both on this one.
insert into public.tasks (id, title, everyone_must_submit, added_by) values
  ('00000000-0000-0000-0000-000000000005', 'Finished while it waited', true, pg_temp.member('900002'));
insert into public.task_people values
  ('00000000-0000-0000-0000-000000000005', pg_temp.member('900008')),
  ('00000000-0000-0000-0000-000000000005', pg_temp.member('900004'));

-- 900005 takes over from 900003 as president.
select pg_temp.give('900005', 'Executive President');
select is(pg_temp.all_handoffs(), array['Executive President: 900003 to 900005'],
  'A handoff starts when someone gets a position that another person had');
select is((select moved_tasks from public.handoffs),
  array['00000000-0000-0000-0000-000000000001'::uuid],
  'The handoff lists only the task that moved');

select pg_temp.sign_in_as('900002');
update public.members set dues_paid = not dues_paid, position = position where student_number = '900005';
select is(array_length(pg_temp.all_handoffs(), 1), 1, 'Saving other details starts no handoff');

-- With nobody in the position for a while, the handoff waits for the next officer.
select pg_temp.give('900008', null);
select is(array_length(pg_temp.all_handoffs(), 1), 1, 'Leaving a position starts no handoff');
insert into public.task_submissions (task_id, member_id, body) values
  ('00000000-0000-0000-0000-000000000005', pg_temp.member('900008'), 'Done');
select pg_temp.give('900004', 'Executive Treasurer');
select is((select moved_tasks from public.handoffs order by id desc limit 1), '{}',
  'A task that the old officer finished while the position was empty is not listed');
select is(pg_temp.all_handoffs(),
  array['Executive President: 900003 to 900005', 'Executive Treasurer: 900008 to 900004'],
  'The handoff starts later, when someone gets the empty position');


-- ===== Who can use the tables and functions =====

create function pg_temp.cannot_touch_handoffs(person text) returns setof text
language plpgsql as $$
begin
  return next throws_ok('select * from public.handoffs', '42501', null,
    person || ' cannot read the handoffs table');
  return next throws_ok(
    $sql$insert into public.handoffs (position, old_officer_id, new_officer_id, moved_tasks)
      values ('Executive President', auth.uid(), auth.uid(), '{}')$sql$,
    '42501', null, person || ' cannot add a handoff');
  return next throws_ok('update public.handoffs set new_officer_id = auth.uid()', '42501', null,
    person || ' cannot make themselves the new officer');
  return next throws_ok('delete from public.handoffs', '42501', null,
    person || ' cannot delete a handoff');
  return next throws_ok($sql$update public.handoff_steps set step = 'Job guide'$sql$, '42501', null,
    person || ' cannot change a step');
  return next throws_ok(
    $sql$insert into public.handoff_steps (id, handoff_id, step)
      values (gen_random_uuid(), pg_temp.handoff('900003', '900005'), 'Job guide')$sql$,
    '42501', null, person || ' cannot choose a step''s id');
end;
$$;
select pg_temp.sign_in_as('900005');
select * from pg_temp.cannot_touch_handoffs('A new officer');
select pg_temp.sign_in_as('900003');
select * from pg_temp.cannot_touch_handoffs('An old officer');
select pg_temp.sign_in_as('900002');
select * from pg_temp.cannot_touch_handoffs('An admin');
select pg_temp.be_the_owner();
set local role anon;
select * from pg_temp.cannot_touch_handoffs('Someone signed out');
select throws_ok('select * from public.handoff_steps', '42501', null, 'Someone signed out cannot read steps');
select throws_ok('delete from public.handoff_steps', '42501', null, 'Someone signed out cannot undo steps');
select throws_ok('select * from public.handoff_list()', '42501', null, 'Someone signed out cannot list handoffs');
select throws_ok('select public.has_handoff()', '42501', null, 'Someone signed out cannot ask for a handoff');
select throws_ok('select public.is_new_officer(1)', '42501', null, 'Someone signed out cannot ask about an officer');
select throws_ok('select public.can_see_handoff(1)', '42501', null, 'Someone signed out cannot ask about a handoff');


-- ===== The new officer marks their own steps =====

select pg_temp.sign_in_as('900005');
select is(public.has_handoff(), true, 'The new officer gets the menu link');
select is(pg_temp.sees(), array['Emery Executive to Glenn General, 0 of 6'],
  'The new officer sees only their own handoff, with one step for each account');
select lives_ok($$select pg_temp.mark(pg_temp.handoff('900003', '900005'), step)
  from unnest(array['Last officer', 'Job guide', 'Archive items', 'Unfinished tasks']) as step$$,
  'They can mark the four steps that are always there');
select lives_ok($$insert into public.handoff_steps (handoff_id, step, account_id)
  values (pg_temp.handoff('900003', '900005'), 'SGA account', pg_temp.account('Instagram'))$$,
  'They can mark one account');
select is(pg_temp.sees(), array['Emery Executive to Glenn General, 5 of 6'], 'Only the other account is left');

select throws_ok($$select pg_temp.mark(pg_temp.handoff('900003', '900005'), 'Job guide')$$,
  '23505', null, 'They cannot mark a step twice');
select throws_ok($$insert into public.handoff_steps (handoff_id, step, account_id)
  values (pg_temp.handoff('900003', '900005'), 'SGA account', pg_temp.account('Instagram'))$$,
  '23505', null, 'They cannot mark an account twice');
select throws_ok($$select pg_temp.mark(pg_temp.handoff('900003', '900005'), 'Made up')$$,
  '23514', null, 'They cannot mark a step that does not exist');
select throws_ok($$select pg_temp.mark(pg_temp.handoff('900003', '900005'), 'SGA account')$$,
  '23514', null, 'An account step needs an account');
select throws_ok($$insert into public.handoff_steps (handoff_id, step, account_id)
  values (pg_temp.handoff('900003', '900005'), 'Job guide', pg_temp.account('Canva'))$$,
  '23514', null, 'Other steps cannot have an account');
select throws_ok($$insert into public.handoff_steps (handoff_id, step, account_id)
  values (pg_temp.handoff('900003', '900005'), 'SGA account', pg_temp.account('Store'))$$,
  '42501', null, 'They cannot mark an account that another position is in charge of');
select throws_ok($$select pg_temp.mark(pg_temp.handoff('900008', '900004'), 'Job guide')$$,
  '42501', null, 'They cannot mark a step in someone else''s handoff');
select throws_ok('select pg_temp.mark(999999999, ''Job guide'')',
  '42501', null, 'They cannot mark a step in a handoff that does not exist');

select results_eq($$delete from public.handoff_steps where step = 'Job guide' returning step$$,
  $$values ('Job guide')$$, 'They can undo a step');
select is(pg_temp.sees(), array['Emery Executive to Glenn General, 4 of 6'], 'An undone step is left to do again');
select pg_temp.mark(pg_temp.handoff('900003', '900005'), 'Job guide');


-- ===== Nobody else changes the steps =====

create function pg_temp.cannot_change_steps(person text) returns setof text
language plpgsql as $$
begin
  return next throws_ok(
    $sql$select pg_temp.mark(pg_temp.handoff('900003', '900005'), 'Unfinished tasks')$sql$,
    '42501', null, person || ' cannot mark the new officer''s step');
  return next throws_ok(
    $sql$insert into public.handoff_steps (handoff_id, step, account_id)
      values (pg_temp.handoff('900003', '900005'), 'SGA account', pg_temp.account('Canva'))$sql$,
    '42501', null, person || ' cannot mark the new officer''s account');
  return next is_empty(
    $sql$delete from public.handoff_steps
      where handoff_id = pg_temp.handoff('900003', '900005') returning step$sql$,
    person || ' cannot undo the new officer''s steps');
end;
$$;
-- Leave one step to mark, so an insert is refused by the rule and not as a repeat.
select pg_temp.be_the_owner();
delete from public.handoff_steps where step = 'Unfinished tasks';

select pg_temp.sign_in_as('900003');
select * from pg_temp.cannot_change_steps('The old officer');
select pg_temp.sign_in_as('900002');
select * from pg_temp.cannot_change_steps('An admin');
select pg_temp.sign_in_as('900001');
select * from pg_temp.cannot_change_steps('The adviser');
select pg_temp.sign_in_as('900009');
select * from pg_temp.cannot_change_steps('Another officer');
select pg_temp.sign_in_as('900004');
select * from pg_temp.cannot_change_steps('Another new officer');
select pg_temp.sign_in_as('900007');
select * from pg_temp.cannot_change_steps('An applicant');
select pg_temp.sign_in_as('900006');
select * from pg_temp.cannot_change_steps('A pending member');
select is(pg_temp.count_done(pg_temp.handoff('900003', '900005')), 4, 'After all of that, nothing changed');


-- ===== Who sees a handoff =====

select pg_temp.sign_in_as('900003');
select is(pg_temp.sees(), array['Emery Executive to Glenn General, 4 of 6'],
  'The old officer sees how far along the new one is, and no other handoff');
select is((select count(*)::integer from public.handoff_steps), 4, 'The old officer sees which steps are done');
select is(public.has_handoff(), false, 'An old officer is not a new officer');

select pg_temp.sign_in_as('900002');
select is(pg_temp.sees(),
  array['Terry Treasurer to Casey Class, 0 of 5', 'Emery Executive to Glenn General, 4 of 6'],
  'An admin sees every handoff, with the newest first');
select is(public.has_handoff(), false, 'Seeing every handoff does not make an admin a new officer');
select pg_temp.sign_in_as('900001');
select is(array_length(pg_temp.sees(), 1), 2, 'The adviser sees every handoff');

select pg_temp.sign_in_as('900009');
select is(pg_temp.sees(), '{}', 'Another officer sees no handoffs');
select is_empty('select * from public.handoff_steps', 'Another officer sees no steps');
select is(public.can_see_handoff(pg_temp.handoff('900003', '900005')), false, 'Another officer is told no');
select pg_temp.sign_in_as('900007');
select is(pg_temp.sees(), '{}', 'An applicant sees no handoffs');
select pg_temp.sign_in_as('900006');
select is(pg_temp.sees(), '{}', 'A pending member sees no handoffs');
select is(public.can_see_handoff(null), false, 'An empty handoff is never visible');

-- The old officer has 4 weeks.
select pg_temp.be_the_owner();
select pg_temp.set_days_ago(28);
select pg_temp.sign_in_as('900003');
select is(array_length(pg_temp.sees(), 1), 1, 'The old officer still sees the handoff on their last day');
select pg_temp.be_the_owner();
select pg_temp.set_days_ago(29);
select pg_temp.sign_in_as('900003');
select is(pg_temp.sees(), '{}', 'After 4 weeks, the old officer sees nothing');
select is_empty('select * from public.handoff_steps', 'After 4 weeks, the old officer sees no steps');
select pg_temp.sign_in_as('900005');
select is(array_length(pg_temp.sees(), 1), 1, 'After 4 weeks, the new officer still sees their handoff');
select pg_temp.be_the_owner();
select pg_temp.set_days_ago(0);

-- Admins see this school year. The new officer keeps their handoff.
update public.handoffs set started_at = make_timestamptz(
    public.school_year(public.today_at_school()), 8, 10, 0, 0, 1, 'America/Chicago')
where id = pg_temp.handoff('900003', '900005');
select pg_temp.sign_in_as('900002');
select is(array_length(pg_temp.sees(), 1), 2, 'An admin sees a handoff from the first day of this school year');
select pg_temp.be_the_owner();
update public.handoffs set started_at = make_timestamptz(
    public.school_year(public.today_at_school()), 8, 9, 23, 59, 59, 'America/Chicago')
where id = pg_temp.handoff('900003', '900005');
select pg_temp.sign_in_as('900002');
select is(pg_temp.sees(), array['Terry Treasurer to Casey Class, 0 of 5'],
  'An admin does not see a handoff from last school year');
select is_empty($$select * from public.handoff_steps$$, 'An admin does not see its steps either');
select pg_temp.sign_in_as('900005');
select is(array_length(pg_temp.sees(), 1), 1, 'The new officer still sees it in a new school year');
select lives_ok($$select pg_temp.mark(pg_temp.handoff('900003', '900005'), 'Unfinished tasks')$$,
  'The new officer can still finish it');
select pg_temp.be_the_owner();
update public.handoffs set started_at = now();


-- ===== What the steps show =====

insert into public.archive_items (title, category, folder, lowest_role, link, added_by) values
  ('For members', 'x', 'x', 'General Member', 'https://example.com', pg_temp.member('900008')),
  ('For class officers', 'x', 'x', 'Class Officer', 'https://example.com', pg_temp.member('900008')),
  ('For admins', 'x', 'x', 'Admin', 'https://example.com', pg_temp.member('900008')),
  ('By someone else', 'x', 'x', 'General Member', 'https://example.com', pg_temp.member('900009'));
create function pg_temp.last_officers_items() returns text[]
language sql as $$
  select array(
    select title from public.archive_items
    where added_by = (select old_officer_id from public.handoff_list() limit 1) order by title
  );
$$;
select pg_temp.sign_in_as('900004');
select is(pg_temp.last_officers_items(), array['For class officers', 'For members'],
  'The new officer gets the last officer''s archive items, but not the ones above their role');

-- 900004 was the Junior Class President before. 900007 takes that over.
select pg_temp.be_the_owner();
insert into public.sga_accounts (name, link, position, login_name, access_notes) values
  ('Juniors', 'https://example.com', 'Junior Class President', 'juniors', 'Ask.');
select pg_temp.give('900007', 'Junior Class President');
select pg_temp.sign_in_as('900007');
select is(pg_temp.sees(), array['Casey Class to Ari Applicant, 0 of 5'], 'A new class officer gets a handoff too');
select results_eq('select name from public.sga_accounts', $$values ('Juniors')$$,
  'A new class officer can read the accounts in their steps');
select lives_ok($$insert into public.handoff_steps (handoff_id, step, account_id)
  values (pg_temp.handoff('900004', '900007'), 'SGA account', pg_temp.account('Juniors'))$$,
  'A new class officer can mark their account');
-- 900004 is now a new officer in one handoff and the old officer in another.
select pg_temp.sign_in_as('900004');
select is(pg_temp.sees(),
  array['Casey Class to Ari Applicant, 1 of 5', 'Terry Treasurer to Casey Class, 0 of 5'],
  'Someone who changed positions sees both of their handoffs');
select lives_ok($$select pg_temp.mark(pg_temp.handoff('900008', '900004'), 'Job guide')$$,
  'They can mark steps where they are the new officer');
select throws_ok($$select pg_temp.mark(pg_temp.handoff('900004', '900007'), 'Job guide')$$,
  '42501', null, 'They cannot mark steps where they are the old officer');


-- ===== Accounts that change =====

select pg_temp.sign_in_as('900005');
select is(pg_temp.sees(), array['Emery Executive to Glenn General, 5 of 6'], 'One account is left before the changes');
select lives_ok($$insert into public.sga_accounts (name, link, position, login_name, access_notes)
  values ('New one', 'https://example.com', 'Executive President', 'x', 'x')$$, 'An executive adds an account');
select is(pg_temp.sees(), array['Emery Executive to Glenn General, 5 of 7'], 'A new account adds a step');
update public.sga_accounts set position = 'Executive Treasurer' where name = 'Instagram';
select is(pg_temp.sees(), array['Emery Executive to Glenn General, 4 of 6'],
  'An account that moves to another position is not counted, even if it was done');
update public.sga_accounts set position = 'Executive President' where name = 'Instagram';
select is(pg_temp.sees(), array['Emery Executive to Glenn General, 5 of 7'], 'It counts again if it comes back');
delete from public.sga_accounts where name in ('Instagram', 'New one');
select is(pg_temp.sees(), array['Emery Executive to Glenn General, 4 of 5'],
  'Deleting an account deletes its step, and is not stopped by it');


-- ===== An old officer with the Admin role =====

create function pg_temp.warnings() returns integer
language sql as $$
  select count(*)::integer from public.handoff_list() where warn_about_admin;
$$;
select pg_temp.sign_in_as('900002');
select is(pg_temp.warnings(), 0, 'There is no warning about old officers who are not admins');
update public.members set role = 'Admin' where student_number = '900003';
select is(pg_temp.warnings(), 1, 'Admins are warned about an old officer who is still an admin');
select pg_temp.sign_in_as('900001');
select is(pg_temp.warnings(), 1, 'The adviser is warned too');
select pg_temp.sign_in_as('900005');
select is(pg_temp.warnings(), 0, 'The new officer is not told who is an admin');
select pg_temp.be_the_owner();
update public.members set status = 'pending' where student_number = '900003';
select pg_temp.sign_in_as('900002');
select is(pg_temp.warnings(), 0, 'There is no warning if their account cannot be used');
select pg_temp.be_the_owner();
update public.members set status = 'active' where student_number = '900003';
select pg_temp.sign_in_as('900002');
update public.members set role = 'General Member' where student_number = '900003';
select is(pg_temp.warnings(), 0, 'The warning ends after the role changes');

-- An admin who loses a position keeps the role, which is why there is a warning.
select pg_temp.be_the_owner();
update public.members set position = 'Executive Secretary' where student_number = '900002';
select pg_temp.sign_in_as('900002');
select is(array_length(pg_temp.sees(), 1), 4, 'An admin can be the new officer in a handoff');
select is(public.has_handoff(), true, 'An admin who is a new officer has a handoff');
select lives_ok($$select pg_temp.mark(pg_temp.handoff('900009', '900002'), 'Job guide')$$,
  'An admin can mark their own steps');
select pg_temp.give('900009', 'Executive Secretary');
select pg_temp.sign_in_as('900001');
select is(pg_temp.warnings(), 1, 'Losing a position does not remove the Admin role, so the adviser is warned');

-- 900002 gets the position back, so they are not an old officer anymore.
select pg_temp.be_the_owner();
update public.members set position = 'Executive Secretary' where student_number = '900002';
select pg_temp.sign_in_as('900001');
select is(pg_temp.warnings(), 0, 'There is no warning about an admin who has the position again');
select pg_temp.give('900009', 'Executive Secretary');


-- ===== Starting a handoff, and losing the position =====

select pg_temp.sign_in_as('900005');
update public.members set position = 'Executive Treasurer' where student_number = '900008';
select throws_ok($$update public.members set position = 'Executive Treasurer' where id = auth.uid()$$,
  '42501', null, 'A new officer cannot start another handoff for themselves');
select pg_temp.sign_in_as('900003');
select throws_ok($$update public.members set position = 'Executive President' where id = auth.uid()$$,
  '42501', null, 'An old officer cannot take the position back');
select is(array_length(pg_temp.all_handoffs(), 1), 7, 'Members who are not admins started no handoffs');

-- 900008 takes over from 900005, who has marked some steps.
select pg_temp.give('900008', 'Executive President');
select pg_temp.sign_in_as('900005');
select is(public.has_handoff(), false, 'Someone who lost the position has no handoff');
select throws_ok($$select pg_temp.mark(pg_temp.handoff('900003', '900005'), 'Job guide')$$,
  '42501', null, 'They cannot mark their old steps');
select is_empty($$delete from public.handoff_steps where handoff_id = pg_temp.handoff('900003', '900005') returning step$$,
  'They cannot undo their old steps');
select is(pg_temp.sees(), array['Glenn General to Terry Treasurer, 0 of 5'], 'They now see the next officer''s progress');
select pg_temp.sign_in_as('900008');
select is(public.has_handoff(), true, 'The next officer starts their own handoff');
select is(pg_temp.count_done(pg_temp.handoff('900005', '900008')), 0, 'It starts with no steps done');
select is(public.can_see_handoff(pg_temp.handoff('900003', '900005')), false,
  'They do not see the handoff from before theirs');
select throws_ok($$select pg_temp.mark(pg_temp.handoff('900003', '900005'), 'Archive items')$$,
  '42501', null, 'They cannot mark the last officer''s steps, even in the same position');

-- 900005 gets a different position, so they have an officer's role again.
select pg_temp.give('900005', 'Senior Class President');
select pg_temp.sign_in_as('900005');
select is(public.has_handoff(), false, 'An officer role does not bring back the handoff of a lost position');
select is_empty($$delete from public.handoff_steps where handoff_id = pg_temp.handoff('900003', '900005') returning step$$,
  'They still cannot undo their old steps');

-- Without an officer's role, they could not open the guide or the accounts.
select pg_temp.sign_in_as('900002');
update public.members set role = 'General Member' where student_number = '900008';
select pg_temp.sign_in_as('900008');
select is(public.has_handoff(), false, 'Someone without an officer''s role has no handoff');
select throws_ok($$select pg_temp.mark(pg_temp.handoff('900005', '900008'), 'Job guide')$$,
  '42501', null, 'They cannot mark steps');
select pg_temp.sign_in_as('900002');
update public.members set role = 'Executive Officer' where student_number = '900008';


-- ===== Accounts that are not active or are gone =====

select pg_temp.be_the_owner();
update public.members set status = 'pending' where student_number = '900008';
select pg_temp.sign_in_as('900008');
select is(pg_temp.sees(), '{}', 'A new officer who is not active sees nothing');
select throws_ok($$select pg_temp.mark(pg_temp.handoff('900005', '900008'), 'Job guide')$$,
  '42501', null, 'A new officer who is not active cannot mark steps');
select pg_temp.be_the_owner();
update public.members set status = 'active' where student_number = '900008';

delete from auth.users where id = pg_temp.member('900005');
select pg_temp.sign_in_as('900008');
select results_eq($$select old_officer_name, steps_total from public.handoff_list()
    where new_officer_id = auth.uid()$$, $$values (null::text, 5::bigint)$$,
  'The new officer keeps their steps after the old officer''s account is deleted');
select lives_ok($$select pg_temp.mark(id, 'Last officer') from public.handoff_list()
  where new_officer_id = auth.uid()$$,
  'They can still mark them');
select pg_temp.be_the_owner();
select lives_ok($$delete from auth.users where id = pg_temp.member('900008')$$,
  'A new officer''s account can be deleted');
select is((select count(*)::integer from public.handoffs where position = 'Executive President'), 0,
  'Deleting a new officer''s account deletes their handoffs');


-- ===== Undoing an election winner =====

-- 900020 is the vice president. 900021 and 900022 run for it.
insert into auth.users (id, email, email_confirmed_at, raw_user_meta_data)
select gen_random_uuid(), 'student' || number || '@example.com', now(),
  json_build_object('full_name', 'Person ' || number, 'student_number', number, 'grade', '10')::jsonb
from unnest(array['900020', '900021', '900022', '900023']) as number;
update public.members set status = 'active' where student_number in ('900020', '900021', '900022', '900023');
delete from public.handoffs;
select pg_temp.give('900020', 'Executive Vice President');
select pg_temp.give('900002', null);

alter table public.races disable trigger check_race_can_change;
insert into public.elections (id, name, filing_deadline, rules, voting)
values ('00000000-0000-0000-0000-0000000000e1', 'Test', now(), 'x', 'Closed');
insert into public.races (id, election_id, position) values
  ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-0000000000e1', 'Executive Vice President');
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
select pg_temp.confirm('d1');
select is(pg_temp.all_handoffs(), array['Executive Vice President: 900020 to 900021'], 'A winner gets a handoff');
select pg_temp.sign_in_as('900021');
select pg_temp.mark(pg_temp.handoff('900020', '900021'), 'Job guide');
select pg_temp.sign_in_as('900002');
select pg_temp.undo();
select is(pg_temp.all_handoffs(), '{}', 'Undoing the winner removes their handoff, and starts none for the old officer');
select pg_temp.be_the_owner();
select is((select count(*)::integer from public.handoff_steps), 0, 'Its steps are gone too');
select pg_temp.sign_in_as('900021');
select is(public.has_handoff(), false, 'The undone winner loses the menu link');
select pg_temp.sign_in_as('900020');
select is(pg_temp.sees(), '{}', 'The old officer is an officer again, with no handoff to watch');

select pg_temp.sign_in_as('900002');
select pg_temp.confirm('d1');
select pg_temp.confirm('d2');
select is(pg_temp.all_handoffs(), array['Executive Vice President: 900020 to 900022'],
  'A second winner in a tie replaces the first one''s handoff');
select pg_temp.undo();

-- The winner may have lost the position already. Their handoff still goes away.
select pg_temp.confirm('d1');
select pg_temp.give('900023', 'Executive Vice President');
select pg_temp.sign_in_as('900002');
select pg_temp.undo();
select is(pg_temp.all_handoffs(), array['Executive Vice President: 900021 to 900023'],
  'Undoing a winner who was replaced keeps the next officer''s handoff');

-- An officer who wins again keeps the handoff they already had. "started_at" is set by
-- hand because every change in this test happens at the same moment.
select pg_temp.be_the_owner();
delete from public.handoffs;
select pg_temp.give('900020', 'Executive Vice President');
update public.handoffs set started_at = now() - interval '30 days';
select pg_temp.sign_in_as('900002');
select pg_temp.confirm('d3');
select pg_temp.undo();
select is(pg_temp.all_handoffs(), array['Executive Vice President: 900023 to 900020'],
  'Undoing a second term keeps the handoff from the first one');

-- An undone win gives an unfinished handoff back to the old officer.
select pg_temp.sign_in_as('900020');
select pg_temp.mark(pg_temp.handoff('900023', '900020'), 'Job guide');
select pg_temp.sign_in_as('900002');
select pg_temp.confirm('d1');
select pg_temp.undo();
select is(pg_temp.all_handoffs(), array['Executive Vice President: 900023 to 900020'], 'Only the winner''s handoff is removed');
select pg_temp.sign_in_as('900020');
select is(pg_temp.sees(), array['Person 900023 to Person 900020, 1 of 4'], 'The old officer gets their own steps back');

-- 900021 had the position a year ago, lost it, and wins it now.
select pg_temp.be_the_owner();
insert into public.handoffs (position, old_officer_id, new_officer_id, moved_tasks, started_at) values
  ('Executive Vice President', pg_temp.member('900022'), pg_temp.member('900021'), '{}', now() - interval '1 year');
select pg_temp.sign_in_as('900002');
select pg_temp.confirm('d1');
select pg_temp.undo();
select is(pg_temp.all_handoffs(),
  array['Executive Vice President: 900023 to 900020', 'Executive Vice President: 900022 to 900021'],
  'Undoing a winner keeps a handoff they had before the win');

-- 900020 wins again, loses the position to 900023, and then gets it back.
select pg_temp.be_the_owner();
delete from public.handoffs;
select pg_temp.sign_in_as('900002');
select pg_temp.confirm('d3');
select pg_temp.give('900023', 'Executive Vice President');
select pg_temp.give('900020', 'Executive Vice President');
select pg_temp.sign_in_as('900002');
select pg_temp.undo();
select is(pg_temp.all_handoffs(),
  array['Executive Vice President: 900020 to 900023', 'Executive Vice President: 900023 to 900020'],
  'Undoing a second term keeps the handoffs that the win did not start');

-- Nobody can remove a handoff by deleting the winner themselves.
select pg_temp.sign_in_as('900020');
select throws_ok('delete from public.race_winners', '42501', null, 'An officer cannot remove a winner');
select throws_ok('select public.remove_undone_handoff()', '42501', null, 'Nobody can call the undo trigger');
select throws_ok('select public.start_handoff()', '42501', null, 'Nobody can call the start trigger');
select pg_temp.sign_in_as('900002');
select throws_ok('update public.race_winners set confirmed_at = now()', '42501', null,
  'An admin cannot change when a winner was confirmed');


select * from finish();
rollback;
