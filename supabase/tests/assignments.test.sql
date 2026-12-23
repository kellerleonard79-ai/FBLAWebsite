-- Tries to break each assignment rule. Uses the made-up members in seed.sql.
-- Run with: supabase test db
-- Everything is undone at the end, so the tests can run again and again.

begin;
create extension if not exists pgtap with schema extensions;
select plan(118);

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

-- These look things up for the tests. "security definer" lets them do it even while
-- a test is acting as someone who cannot.
create function pg_temp.member(number text) returns uuid
language sql security definer as $$
  select id from public.members where student_number = number;
$$;
create function pg_temp.task(task_title text) returns uuid
language sql security definer as $$
  select id from public.tasks where title = task_title;
$$;
create function pg_temp.numbers_on(task_title text) returns text[]
language sql security definer as $$
  select array_agg(student_number order by student_number)
  from public.task_people join public.members on members.id = task_people.member_id
  where task_id = pg_temp.task(task_title);
$$;
create function pg_temp.count_submissions() returns integer
language sql security definer as $$
  select count(*)::integer from public.task_submissions;
$$;
-- Makes a file path in the right folder, such as task id/member id/plan.txt.
create function pg_temp.path(task_title text, number text, file_name text) returns text
language sql security definer as $$
  select concat_ws('/', pg_temp.task(task_title), pg_temp.member(number), file_name);
$$;
-- Saves a task that has only a title and people.
create function pg_temp.save(which_task uuid, new_title text, people uuid[]) returns uuid
language sql as $$
  select public.save_task(which_task, new_title, '', null, null, true, people);
$$;

-- Starts with only these rows, so changes to seed.sql cannot break the tests.
-- 900011 becomes a second general member. 900006 stays pending, and was put on a
-- task before losing access.
delete from public.task_submissions;
delete from public.tasks;
update public.members set status = 'active' where student_number = '900011';
insert into public.committees (name) values ('Test committee');
insert into public.tasks (title, everyone_must_submit, added_by, committee_id) values
  ('Flyer', true, pg_temp.member('900004'), (select id from public.committees where name = 'Test committee')),
  ('Budget', false, pg_temp.member('900003'), null);
insert into public.task_people (task_id, member_id) values
  (pg_temp.task('Flyer'), pg_temp.member('900005')),
  (pg_temp.task('Flyer'), pg_temp.member('900006')),
  (pg_temp.task('Flyer'), pg_temp.member('900011')),
  (pg_temp.task('Budget'), pg_temp.member('900008')),
  (pg_temp.task('Budget'), pg_temp.member('900011'));
insert into public.task_submissions (task_id, member_id, body, file_path) values
  (pg_temp.task('Flyer'), pg_temp.member('900011'), 'My flyer', pg_temp.path('Flyer', '900011', 'flyer.txt')),
  (pg_temp.task('Budget'), pg_temp.member('900008'), '', pg_temp.path('Budget', '900008', 'budget.txt'));
insert into storage.objects (bucket_id, name) values
  ('task-files', pg_temp.path('Flyer', '900011', 'flyer.txt')),
  ('task-files', pg_temp.path('Flyer', '900011', 'still-saving.txt')),
  ('task-files', pg_temp.path('Flyer', '900006', 'pending.txt')),
  ('task-files', pg_temp.path('Budget', '900008', 'budget.txt'));


-- ===== Visitors who are not signed in =====

set local role anon;
select throws_ok('select * from public.tasks', '42501', null, 'Visitors cannot read tasks');
select throws_ok('select * from public.task_people', '42501', null, 'Visitors cannot read who is on a task');
select throws_ok('select * from public.task_submissions', '42501', null, 'Visitors cannot read submissions');
select throws_ok('delete from public.tasks', '42501', null, 'Visitors cannot delete tasks');
select throws_ok('delete from public.task_submissions', '42501', null, 'Visitors cannot delete submissions');
select throws_ok(
  $$insert into public.task_submissions (task_id, body) values (pg_temp.task('Flyer'), 'Hi')$$,
  '42501', null, 'Visitors cannot turn in work');
select throws_ok('select * from public.people_for_tasks()', '42501', null, 'Visitors cannot list members');
select throws_ok(
  $$select public.save_task(null, 'Hacked', '', null, null, true, '{}')$$,
  '42501', 'permission denied for function save_task', 'Visitors cannot save tasks');
select throws_ok('select public.is_on_task(null)', '42501', null, 'Visitors cannot call is_on_task');
select throws_ok('select public.can_see_task(null)', '42501', null, 'Visitors cannot call can_see_task');
select throws_ok('select public.roster(null::public.tasks)', '42501', null, 'Visitors cannot call roster');
select throws_ok(
  'select public.added_by_name(null::public.tasks)', '42501', null, 'Visitors cannot call added_by_name');
select throws_ok(
  'select public.submitted_by_name(null::public.task_submissions)', '42501', null,
  'Visitors cannot call submitted_by_name');
select throws_ok('select public.can_upload_task_file(null)', '42501', null, 'Visitors cannot call can_upload_task_file');
select throws_ok('select public.can_delete_task_file(null)', '42501', null, 'Visitors cannot call can_delete_task_file');
select throws_ok('select public.can_see_task_file(null)', '42501', null, 'Visitors cannot call can_see_task_file');
select is_empty(
  $$select * from storage.objects where bucket_id = 'task-files'$$, 'Visitors cannot see files');


-- ===== Pending member, who was put on a task earlier =====

reset role;
select pg_temp.sign_in_as('900006');
select is_empty('select * from public.tasks', 'A pending member cannot read tasks, even their own');
select is_empty('select * from public.task_submissions', 'A pending member cannot read submissions');
select is_empty('select * from public.people_for_tasks()', 'A pending member cannot list members');
select throws_ok(
  $$insert into public.task_submissions (task_id, body) values (pg_temp.task('Flyer'), 'Hi')$$,
  '42501', null, 'A pending member cannot turn in work');
select is_empty(
  $$select * from storage.objects where bucket_id = 'task-files'$$,
  'A pending member cannot see files, even in their own folder');
select is(
  public.can_upload_task_file(pg_temp.path('Flyer', '900006', 'new.txt')), false,
  'A pending member cannot upload files');
select is(
  public.can_delete_task_file(pg_temp.path('Flyer', '900006', 'pending.txt')), false,
  'A pending member cannot delete files');

-- A pending admin must be treated like any other pending member.
reset role;
set local request.jwt.claims = '';
update public.members set role = 'Admin' where student_number = '900006';
select pg_temp.sign_in_as('900006');
select is_empty('select * from public.tasks', 'A pending admin cannot read tasks');
select is_empty('select * from public.people_for_tasks()', 'A pending admin cannot list members');
select throws_ok(
  $$select pg_temp.save(null, 'Hacked', array[pg_temp.member('900005')])$$, '42501', null,
  'A pending admin cannot save tasks');
select is_empty(
  $$select * from storage.objects where bucket_id = 'task-files'$$, 'A pending admin cannot see files');
-- Asking for the rows back would also test the read rule, so count afterward.
delete from public.task_submissions;
delete from public.tasks;
reset role;
select is((select count(*)::integer from public.tasks), 2, 'A pending admin cannot delete tasks');
select is(pg_temp.count_submissions(), 2, 'A pending admin cannot delete submissions');

-- A graduated member is not active either.
set local request.jwt.claims = '';
update public.members set role = 'General Member', status = 'graduated' where student_number = '900006';
select pg_temp.sign_in_as('900006');
select is_empty('select * from public.tasks', 'A graduated member cannot read tasks');
select throws_ok(
  $$insert into public.task_submissions (task_id, body) values (pg_temp.task('Flyer'), 'Hi')$$,
  '42501', null, 'A graduated member cannot turn in work');


-- ===== General member: reading =====

reset role;
select pg_temp.sign_in_as('900005');
select results_eq(
  'select title from public.tasks', $$values ('Flyer')$$, 'A member sees only the tasks they are on');
select is(
  (select string_agg(person ->> 'full_name', ', ')
    from public.tasks, json_array_elements(public.roster(tasks)) as person),
  'Glenn General, Nico New', 'A member sees who else is on the task, but not people who are not active');
select is(
  (select array_agg(distinct key order by key)
    from public.tasks, json_array_elements(public.roster(tasks)) as person, json_object_keys(person) as key),
  array['full_name', 'member_id'], 'The list of people has no emails or student numbers');
select is(
  (select public.added_by_name(tasks) from public.tasks), 'Casey Class', 'A member sees who made the task');
select results_eq(
  'select body, public.submitted_by_name(task_submissions) from public.task_submissions',
  $$values ('My flyer', 'Nico New')$$, 'A member sees what others turned in on the same task, and nothing else');
select throws_ok('select * from public.task_people', '42501', null, 'Members cannot read the people table directly');
select is_empty('select * from public.people_for_tasks()', 'A general member cannot get the list used for adding');
select results_eq(
  'select student_number from public.members', $$values ('900005')$$,
  'Sharing a task does not show anyone else''s profile');

-- Someone could send a made-up row to these functions, with a real id inside.
select is(
  public.roster(jsonb_populate_record(null::public.tasks,
    jsonb_build_object('id', pg_temp.task('Budget'))))::text,
  '[]', 'A made-up task row does not show the people on another task');
select is(
  public.added_by_name(jsonb_populate_record(null::public.tasks,
    jsonb_build_object('id', pg_temp.task('Flyer'), 'added_by', pg_temp.member('900002')))),
  'Casey Class', 'A made-up task row cannot be used to look up a name');
select is(
  public.submitted_by_name(jsonb_populate_record(null::public.task_submissions,
    jsonb_build_object('task_id', pg_temp.task('Flyer'), 'member_id', pg_temp.member('900002')))),
  null, 'A made-up submission row cannot be used to look up a name');
select is(
  public.added_by_name(jsonb_populate_record(null::public.tasks,
    jsonb_build_object('id', pg_temp.task('Budget')))),
  null, 'A member cannot find out who made a task they are not on');
reset role;
create temporary table budget_submission as
  select * from public.task_submissions where task_id = pg_temp.task('Budget');
grant select on budget_submission to authenticated;
select pg_temp.sign_in_as('900005');
select is(
  (select public.submitted_by_name(jsonb_populate_record(null::public.task_submissions, to_jsonb(one)))
    from budget_submission as one),
  null, 'A member cannot find out who turned in work on a task they are not on');


-- ===== General member: changing tasks =====

select throws_ok(
  $$select pg_temp.save(null, 'Hacked', array[auth.uid()])$$, '42501', null, 'A general member cannot add tasks');
select throws_ok(
  $$select pg_temp.save(pg_temp.task('Flyer'), 'Hacked', array[auth.uid()])$$, '42501', null,
  'A general member cannot edit tasks');
select throws_ok(
  $$insert into public.tasks (title, everyone_must_submit) values ('Hacked', true)$$, '42501', null,
  'A general member cannot add tasks without save_task');
select throws_ok(
  $$update public.tasks set title = 'Hacked'$$, '42501', null, 'A general member cannot edit tasks without save_task');
select throws_ok(
  $$insert into public.task_people values (pg_temp.task('Budget'), auth.uid())$$, '42501', null,
  'A general member cannot put themselves on a task');
select throws_ok('delete from public.task_people', '42501', null, 'A general member cannot take people off a task');
select is_empty('delete from public.tasks returning id', 'A general member cannot delete tasks');


-- ===== General member: turning in work =====

select lives_ok(
  $$insert into public.task_submissions (task_id, body) values (pg_temp.task('Flyer'), 'Text only')$$,
  'A member can turn in text');
select lives_ok(
  $$insert into public.task_submissions (task_id, file_path)
    values (pg_temp.task('Flyer'), pg_temp.path('Flyer', '900005', 'file.txt'))$$,
  'A member can turn in a file');
select lives_ok(
  $$insert into public.task_submissions (task_id, body, file_path)
    values (pg_temp.task('Flyer'), 'Both', pg_temp.path('Flyer', '900005', 'both.txt'))$$,
  'A member can turn in text and a file');
select is(
  (select count(*)::integer from public.task_submissions where member_id = auth.uid()), 3,
  'Work is saved under the name of the person who turned it in');
select throws_ok(
  $$insert into public.task_submissions (task_id) values (pg_temp.task('Flyer'))$$, '23514', null,
  'A submission needs text or a file');
select throws_ok(
  $$insert into public.task_submissions (task_id, body) values (pg_temp.task('Flyer'), E' \n ')$$, '23514', null,
  'Spaces do not count as text');
select throws_ok(
  $$insert into public.task_submissions (task_id, member_id, body)
    values (pg_temp.task('Flyer'), pg_temp.member('900011'), 'Fake')$$,
  '42501', null, 'A member cannot turn in work as someone else');
select throws_ok(
  $$insert into public.task_submissions (task_id, body, submitted_at)
    values (pg_temp.task('Flyer'), 'Fake', '2020-01-01')$$,
  '42501', null, 'A member cannot fake the time');
select throws_ok(
  $$insert into public.task_submissions (task_id, body) values (pg_temp.task('Budget'), 'Hi')$$, '42501', null,
  'A member cannot turn in work for a task they are not on');
select throws_ok(
  $$insert into public.task_submissions (task_id, body) values (gen_random_uuid(), 'Hi')$$, '42501', null,
  'A member cannot turn in work for a task that does not exist');
select throws_ok(
  $$insert into public.task_submissions (task_id, file_path)
    values (pg_temp.task('Flyer'), pg_temp.path('Flyer', '900011', 'still-saving.txt'))$$,
  '23514', null, 'A submission cannot point at someone else''s file');
select throws_ok(
  $$insert into public.task_submissions (task_id, file_path)
    values (pg_temp.task('Flyer'), pg_temp.path('Budget', '900005', 'file.txt'))$$,
  '23514', null, 'A submission cannot point at a file from another task');
select throws_ok(
  $$insert into public.task_submissions (task_id, file_path)
    values (pg_temp.task('Flyer'), pg_temp.path('Flyer', '900005', 'file.txt'))$$,
  '23505', null, 'Two submissions cannot share a file');
select throws_ok(
  $$update public.task_submissions set member_id = auth.uid()$$, '42501', null, 'Nobody can change a submission');
select is_empty(
  $$delete from public.task_submissions where member_id = pg_temp.member('900011') returning id$$,
  'A member cannot delete someone else''s submission');
select results_eq(
  $$delete from public.task_submissions where body = 'Text only' returning body$$,
  $$values ('Text only')$$, 'A member can delete their own submission');


-- ===== General member: files =====

select results_eq(
  $$select name from storage.objects where bucket_id = 'task-files'$$,
  $$values (pg_temp.path('Flyer', '900011', 'flyer.txt'))$$,
  'A member sees only files that were turned in on their own tasks');
select is(
  public.can_upload_task_file(pg_temp.path('Flyer', '900005', 'new.txt')), true,
  'A member can upload to their own folder of their own task');
select lives_ok(
  $$insert into storage.objects (bucket_id, name)
    values ('task-files', pg_temp.path('Flyer', '900005', 'new.txt'))$$,
  'The storage rule allows that upload');
select throws_ok(
  $$insert into storage.objects (bucket_id, name)
    values ('task-files', pg_temp.path('Flyer', '900011', 'new.txt'))$$,
  '42501', null, 'A member cannot upload to someone else''s folder');
select throws_ok(
  $$insert into storage.objects (bucket_id, name)
    values ('task-files', pg_temp.path('Budget', '900005', 'new.txt'))$$,
  '42501', null, 'A member cannot upload for a task they are not on');
select throws_ok(
  $$insert into storage.objects (bucket_id, name) values ('task-files', 'new.txt')$$,
  '42501', null, 'A file must be in a folder');
select is(
  public.can_delete_task_file(pg_temp.path('Flyer', '900011', 'flyer.txt')), false,
  'A member cannot delete someone else''s file');
select is(
  public.can_delete_task_file(pg_temp.path('Flyer', '900005', 'new.txt')), true,
  'A member can delete their own file');
select is(
  public.can_see_task_file(pg_temp.path('Budget', '900008', 'budget.txt')), false,
  'A member cannot open a file from a task they are not on');
select is(
  public.can_see_task_file(pg_temp.path('Flyer', '900011', 'still-saving.txt')), false,
  'A member cannot open someone''s file before it is turned in');
reset role;
select is(
  (select public from storage.buckets where id = 'task-files'), false, 'The file storage is private');
select is(
  (select file_size_limit from storage.buckets where id = 'task-files'), 20971520::bigint, 'Files can be up to 20 MB');


-- ===== Applicant =====

select pg_temp.sign_in_as('900007');
select is_empty('select * from public.tasks', 'An applicant sees no tasks until they are put on one');
select is_empty('select * from public.people_for_tasks()', 'An applicant cannot list members');


-- ===== Class officer: saving tasks =====

reset role;
select pg_temp.sign_in_as('900004');
select is(
  (select count(*)::integer from public.tasks), 2, 'A class officer sees every task, even ones they are not on');
select is(pg_temp.count_submissions(), (select count(*)::integer from public.task_submissions),
  'A class officer sees every submission');
select is(
  (select count(*)::integer from public.people_for_tasks()
    where member_id in (pg_temp.member('900005'), pg_temp.member('900006'))),
  1, 'An officer can pick from active members, but not others');
select results_eq(
  'select student_number from public.members', $$values ('900004')$$, 'An officer cannot read full profiles');
select isnt(
  public.save_task(null, 'New task', 'Details', '2026-12-31', null, false,
    array[pg_temp.member('900005'), pg_temp.member('900007')]),
  null, 'A class officer can add a task');
select results_eq(
  $$select description, due_date, everyone_must_submit, added_by from public.tasks where title = 'New task'$$,
  $$values ('Details', '2026-12-31'::date, false, pg_temp.member('900004'))$$,
  'The details are saved, along with who made it');
select is(pg_temp.numbers_on('New task'), array['900005', '900007'], 'The people are saved');
select throws_ok(
  $$select pg_temp.save(null, 'Empty', '{}')$$, 'P0001', 'A task needs at least one person.',
  'A task needs at least one person');
select throws_ok(
  $$select pg_temp.save(null, 'Empty', null)$$, 'P0001', 'A task needs at least one person.',
  'A task needs a list of people');
select throws_ok(
  $$select pg_temp.save(null, 'Empty', array[pg_temp.member('900005'), pg_temp.member('900006')])$$, 'P0001',
  'Someone you picked is no longer an active member.', 'Someone who is not active cannot be put on a task');
select throws_ok(
  $$select pg_temp.save(null, 'Empty', array[gen_random_uuid()])$$, 'P0001',
  'Someone you picked is no longer an active member.', 'Someone who does not exist cannot be put on a task');
select throws_ok(
  $$select pg_temp.save(null, 'Empty', array[null::uuid])$$, '23502', null, 'An empty person is refused');
select is(pg_temp.task('Empty'), null, 'If saving the people fails, no empty task is left behind');
select throws_ok(
  $$select pg_temp.save(null, ' ', array[auth.uid()])$$, '23514', null, 'A task needs a title');
select lives_ok(
  $$select pg_temp.save(null, 'Twice', array[auth.uid(), auth.uid()])$$, 'Picking someone twice is not an error');
select is(pg_temp.numbers_on('Twice'), array['900004'], 'That person is on the task only once');


-- ===== Class officer: changing tasks =====

select throws_ok(
  $$insert into public.tasks (title, everyone_must_submit) values ('Empty', true)$$, '42501', null,
  'An officer cannot skip save_task and add a task with nobody on it');
select throws_ok('delete from public.task_people', '42501', null, 'An officer cannot take everyone off a task');
select lives_ok(
  $$select pg_temp.save(pg_temp.task('Flyer'), 'Poster', array[pg_temp.member('900005'), auth.uid()])$$,
  'An officer can edit a task that someone else is on');
select is(
  pg_temp.numbers_on('Poster'), array['900004', '900005'], 'Editing adds new people and takes others off');
select is(
  (select added_by from public.tasks where title = 'Poster'), pg_temp.member('900004'),
  'Editing keeps who made the task');
select is(
  (select public.submitted_by_name(task_submissions) from public.task_submissions where body = 'My flyer'),
  'Nico New', 'Work stays after the person who turned it in is taken off the task');
select throws_ok(
  $$select pg_temp.save(pg_temp.task('Poster'), 'Broken', array[pg_temp.member('900006')])$$, 'P0001', null,
  'A failed edit gives an error');
select is(
  pg_temp.numbers_on('Poster'), array['900004', '900005'], 'A failed edit changes nothing');
select throws_ok(
  $$select pg_temp.save(gen_random_uuid(), 'Gone', array[auth.uid()])$$, 'P0001', 'This task was deleted.',
  'Editing a task that was deleted gives an error');

-- Someone who was taken off a task loses it right away.
reset role;
select pg_temp.sign_in_as('900011');
select is_empty(
  $$select id from public.tasks where title = 'Poster'$$, 'Someone taken off a task cannot see it');
select throws_ok(
  $$insert into public.task_submissions (task_id, body) values (pg_temp.task('Poster'), 'Late')$$, '42501', null,
  'Someone taken off a task cannot turn in work');
select is(
  public.can_delete_task_file(pg_temp.path('Poster', '900011', 'still-saving.txt')), true,
  'Someone taken off a task can still clean up their own file');


-- ===== Deleting =====

reset role;
select pg_temp.sign_in_as('900004');
select throws_ok(
  $$delete from public.tasks where title = 'Poster'$$, '23503', null,
  'A task with submissions cannot be deleted, because their files would be left behind');
select is(
  public.can_delete_task_file(pg_temp.path('Poster', '900011', 'flyer.txt')), true,
  'An officer can delete any task file');
select isnt_empty(
  $$delete from public.task_submissions where task_id = pg_temp.task('Poster') returning id$$,
  'An officer can delete any submission');
select results_eq(
  $$delete from public.tasks where title = 'Poster' returning title$$, $$values ('Poster')$$,
  'An officer can then delete the task');

-- Deleting a committee or an account must not delete anyone's work.
reset role;
set local request.jwt.claims = '';
update public.tasks set committee_id = (select id from public.committees where name = 'Test committee')
where title = 'Budget';
delete from public.committees where name = 'Test committee';
select results_eq(
  $$select committee_id from public.tasks where title = 'Budget'$$, $$values (null::uuid)$$,
  'Deleting a committee keeps its tasks, with no committee');
delete from auth.users where id in (pg_temp.member('900008'), pg_temp.member('900003'));
select pg_temp.sign_in_as('900002');
select results_eq(
  $$select public.submitted_by_name(task_submissions), file_path is not null
    from public.task_submissions where task_id = pg_temp.task('Budget')$$,
  $$values (null, true)$$, 'Work stays, with its file, after its owner deletes their account');


-- ===== Executive officers and admins =====

reset role;
select pg_temp.sign_in_as('900009');
select lives_ok(
  $$select pg_temp.save(null, 'Executive test', array[auth.uid()])$$, 'An executive officer can add a task');

reset role;
select pg_temp.sign_in_as('900002');
select lives_ok(
  $$select pg_temp.save(null, 'Admin test', array[auth.uid()])$$, 'An admin can add a task');

reset role;
select * from finish();
rollback;
