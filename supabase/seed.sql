-- Made-up members for testing on your own computer. None of them are real.
-- Never run this on the live project, because everyone here has the same
-- password: test-password

-- Adds the login accounts. The trigger in 001_members_and_roles.sql then adds
-- the member rows, the same way a real sign-up does.
insert into auth.users (
  id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  -- Supabase login fails if these four are null.
  confirmation_token, recovery_token, email_change, email_change_token_new
)
select
  gen_random_uuid(), '00000000-0000-0000-0000-000000000000',
  'authenticated', 'authenticated',
  'student' || student_number || '@example.com',
  extensions.crypt('test-password', extensions.gen_salt('bf')), now(),
  '{"provider": "email", "providers": ["email"]}',
  jsonb_build_object(
    'student_number', student_number, 'full_name', full_name, 'grade', grade
  ),
  now(), now(), '', '', '', ''
from (values
  ('900001', 'Avery Adviser', null),
  ('900002', 'Alex Admin', 12),
  ('900003', 'Emery Executive', 12),
  ('900004', 'Casey Class', 11),
  ('900005', 'Glenn General', 10),
  ('900006', 'Parker Pending', 9),
  ('900007', 'Ari Applicant', 9),
  ('900008', 'Terry Treasurer', 12),
  ('900009', 'Sam Secretary', 11),
  ('900011', 'Nico New', 9),
  ('900012', 'Gray Graduate', 12)
) as people (student_number, full_name, grade);

-- Everyone starts as a pending General Member, so set up the others here.
-- 900006 and 900011 stay pending.
update public.members set status = 'active' where student_number not in ('900006', '900011');
update public.members set role = 'Admin' where student_number in ('900001', '900002');
update public.members set is_adviser = true where student_number = '900001';
update public.members set role = 'Applicant' where student_number = '900007';
update public.members set dues_paid = true where student_number in ('900003', '900004');
update public.members set shirt_size = 'M' where student_number in ('900003', '900005');

-- These members get their roles from their positions.
update public.members set position = 'Executive President' where student_number = '900003';
update public.members set position = 'Junior Class President' where student_number = '900004';
-- 900012 is treasurer only until the end of this file, where 900008 takes over.
update public.members set position = 'Executive Treasurer' where student_number = '900012';
update public.members set position = 'Executive Secretary' where student_number = '900009';

-- Made-up archive items. They are all links, because a file has to be uploaded
-- on the website. The links do not lead to real documents.
insert into public.archive_items
  (added_by, title, description, category, tags, folder, lowest_role, link, added_at)
select
  members.id, new_item.title, new_item.description, new_item.category, new_item.tags,
  new_item.folder, new_item.lowest_role, new_item.link, new_item.added_at::timestamptz
from (values
  ('900009', 'September general meeting minutes', 'What we decided at the first meeting.',
    'Minutes', array['general meeting', 'fall'], '2025/Minutes', 'General Member',
    'https://example.com/september-minutes', '2025-09-09 15:00-05'),
  ('900009', 'October general meeting minutes', '',
    'Minutes', array['general meeting', 'fall'], '2025/Minutes', 'General Member',
    'https://example.com/october-minutes', '2025-10-14 15:00-05'),
  ('900005', 'Spirit week flyer', 'Ready to print. Change the dates before using it again.',
    'Flyers', array['spirit week'], '2025/Events', 'General Member',
    'https://example.com/spirit-week-flyer', '2025-10-20 12:00-05'),
  ('900004', 'Junior class fundraiser plan', 'Ideas and prices for the spring fundraiser.',
    'Plans', array['fundraiser', 'spring'], '2026/Class Officers', 'Class Officer',
    'https://example.com/fundraiser-plan', '2026-01-12 12:00-06'),
  ('900003', 'Executive board notes', 'Notes from the January planning meeting.',
    'Minutes', array['planning'], '2026/Executive Board', 'Executive Officer',
    'https://example.com/board-notes', '2026-01-15 12:00-06'),
  ('900001', 'Adviser contact list', 'Phone numbers for school staff.',
    'Contacts', '{}', '2026/Adviser', 'Admin',
    'https://example.com/contact-list', '2026-01-20 12:00-06')
) as new_item (student_number, title, description, category, tags, folder, lowest_role, link, added_at)
join public.members on members.student_number = new_item.student_number;

-- Made-up committees. The last one has nobody on it yet.
insert into public.committees (name, description) values
  ('Spirit Committee', 'Plans spirit week and pep rallies.'),
  ('Community Service Committee', 'Finds places to volunteer and runs the food drive.'),
  ('Dance Committee', 'Plans the homecoming dance.');

insert into public.committee_members (committee_id, member_id, joined_at)
select committees.id, members.id, new_member.joined_at::timestamptz
from (values
  ('Spirit Committee', '900004', '2025-09-09 15:00-05'),
  ('Spirit Committee', '900005', '2025-09-09 15:00-05'),
  ('Spirit Committee', '900009', '2025-10-14 15:00-05'),
  ('Community Service Committee', '900005', '2025-09-16 15:00-05'),
  ('Community Service Committee', '900008', '2025-09-16 15:00-05')
) as new_member (committee_name, student_number, joined_at)
join public.committees on committees.name = new_member.committee_name
join public.members on members.student_number = new_member.student_number;

-- The Community Service Committee has no chair yet.
update public.committees
set chair_id = (select id from public.members where student_number = '900004')
where name = 'Spirit Committee';

-- Made-up accounts and transactions for bookkeeping.
insert into public.bookkeeping_accounts
  (name, description, starting_balance, added_by, added_at)
select
  new_account.name, new_account.description, new_account.starting_balance,
  members.id, '2025-08-20 12:00-05'
from (values
  ('General Fund', 'Everyday costs, such as supplies and snacks.', 850.00),
  ('Homecoming', 'Tickets and decorations for the dance.', 200.00),
  ('Scholarship Fund', 'No spending until May.', 0)
) as new_account (name, description, starting_balance)
join public.members on members.student_number = '900001';

insert into public.bookkeeping_transactions
  (account_id, type, amount, transaction_date, note, added_by, added_at)
select
  bookkeeping_accounts.id, new_transaction.type, new_transaction.amount,
  new_transaction.date::date, new_transaction.note,
  members.id, new_transaction.date::date + time '15:00'
from (values
  ('General Fund', 'Money in', 420.00, '2025-09-09', 'Member dues'),
  ('General Fund', 'Money out', 63.48, '2025-09-15', 'Poster paper and markers'),
  ('General Fund', 'Money in', 275.25, '2025-10-03', 'Bake sale'),
  ('General Fund', 'Money out', 38.90, '2025-10-14', 'Snacks for the general meeting'),
  ('Homecoming', 'Money in', 1540.00, '2025-10-10', 'Ticket sales'),
  ('Homecoming', 'Money out', 615.75, '2025-10-11', 'Decorations and balloons'),
  ('Homecoming', 'Money out', 400.00, '2025-10-11', 'DJ')
) as new_transaction (account_name, type, amount, date, note)
join public.bookkeeping_accounts on bookkeeping_accounts.name = new_transaction.account_name
join public.members on members.student_number = '900008';

-- Made-up homecoming court candidates. Voting starts closed.
insert into public.court_candidates (title, name, sort_order) values
  ('Count', 'Finn Freshman', 1),
  ('Count', 'Felix Freshman', 2),
  ('Countess', 'Faye Freshman', 1),
  ('Countess', 'Flora Freshman', 2),
  ('Duke', 'Seth Sophomore', 1),
  ('Duke', 'Silas Sophomore', 2),
  ('Duchess', 'Sofia Sophomore', 1),
  ('Duchess', 'Stella Sophomore', 2),
  ('Prince', 'Jack Junior', 1),
  ('Prince', 'Jude Junior', 2),
  ('Princess', 'Jade Junior', 1),
  ('Princess', 'June Junior', 2),
  ('King', 'Sawyer Senior', 1),
  ('King', 'Spencer Senior', 2),
  ('Queen', 'Sadie Senior', 1),
  ('Queen', 'Sierra Senior', 2);

-- Made-up announcements, site settings, and newsletter emails for the public pages.
insert into public.announcements
  (title, body, is_published, added_by, added_at, published_at)
select
  new_announcement.title, new_announcement.body, new_announcement.is_published,
  members.id, new_announcement.added_at::timestamptz,
  case when is_published then new_announcement.added_at::timestamptz end
from (values
  ('Spirit week is coming', E'Dress up every day next week!\nMonday is pajama day.', true,
    '2025-10-06 12:00-05'),
  ('Food drive', 'Bring cans to the front office before Friday.', true, '2025-11-03 12:00-06'),
  ('Spring dance plans', 'Do not publish this until the date is final.', false,
    '2026-01-12 12:00-06')
) as new_announcement (title, body, is_published, added_at)
join public.members on members.student_number = '900002';

-- The calendar is Google's public list of United States holidays.
update public.site_settings set
  about_text = E'We plan events, share student ideas, and help our school.\n\nEvery student is welcome.',
  calendar_url = 'https://calendar.google.com/calendar/embed?src=en.usa%23holiday%40group.v.calendar.google.com&ctz=America%2FChicago',
  contact_email = 'sga@example.com',
  address = '100 Example Street, Example City',
  instagram_url = 'https://example.com/instagram';

insert into public.newsletter_emails (email, added_at) values
  ('parent@example.com', '2025-09-10 12:00-05'),
  ('neighbor@example.com', '2025-10-02 12:00-05');

-- Made-up meetings. The upcoming one is always a week away.
insert into public.meetings
  (title, meeting_date, start_time, end_time, led_by, summary, next_meeting_date)
values
  ('November general meeting', '2026-11-10', '15:00', '15:45', 'Emery Executive',
    'We picked the food drive dates.', '2026-12-08'),
  ('December general meeting', '2026-12-08', '15:00', '15:40', 'Emery Executive',
    'We planned the winter dance.', null),
  ('Spirit week planning', current_date + 7, '15:00', null, 'Casey Class',
    'Bring your theme ideas. We will vote on one.', null);

insert into public.agenda_items (meeting_id, section, content, status, notes)
select meetings.id, new_item.section, new_item.content, new_item.status, new_item.notes
from (values
  (1, 'December general meeting', 'Opening', 'Call to order', 'Done', ''),
  (2, 'December general meeting', 'Reports', 'Treasurer''s report', 'Approved', ''),
  (3, 'December general meeting', 'New Business', 'Winter dance theme', 'Tabled',
    'We ran out of time.'),
  (4, 'Spirit week planning', 'Opening', 'Call to order', 'Not started', ''),
  (5, 'Spirit week planning', 'New Business', 'Vote on the spirit week theme', 'Not started', ''),
  (6, 'Spirit week planning', 'New Business', 'Choose who makes the posters', 'Not started', ''),
  (7, 'Spirit week planning', 'Open Floor', 'Questions from members', 'Not started', '')
) as new_item (place, meeting_title, section, content, status, notes)
join public.meetings on meetings.title = new_item.meeting_title
order by new_item.place;

insert into public.attendance (meeting_id, member_id, status, method, marked_by, marked_at)
select
  meetings.id, members.id, new_row.status, new_row.method, officers.id,
  new_row.marked_at::timestamptz
from (values
  ('November general meeting', '900003', 'Present', 'QR code', null, '2026-11-10 15:01-06'),
  ('November general meeting', '900004', 'Present', 'QR code', null, '2026-11-10 15:02-06'),
  ('November general meeting', '900005', 'Present', 'Officer', '900009', '2026-11-10 15:10-06'),
  ('November general meeting', '900008', 'Excused absence', 'Officer', '900009', '2026-11-10 15:12-06'),
  ('December general meeting', '900003', 'Present', 'QR code', null, '2026-12-08 15:00-06'),
  ('December general meeting', '900008', 'Present', 'QR code', null, '2026-12-08 15:03-06'),
  ('December general meeting', '900009', 'Present', 'QR code', null, '2026-12-08 15:03-06'),
  ('December general meeting', '900005', 'Unexcused absence', 'Officer', '900003', '2026-12-08 15:41-06')
) as new_row (meeting_title, student_number, status, method, officer_number, marked_at)
join public.meetings on meetings.title = new_row.meeting_title
join public.members on members.student_number = new_row.student_number
-- "left join" keeps the rows that no officer marked.
left join public.members as officers on officers.student_number = new_row.officer_number;

-- Pretend every account was made before the made-up meetings, so profiles can count
-- the ones that each member missed.
update auth.users set created_at = '2025-08-20 12:00-05';

-- Made-up archive links on agendas. Only executive officers and admins see the last one.
insert into public.agenda_links (agenda_item_id, archive_item_id)
select agenda_items.id, archive_items.id
from (values
  ('Vote on the spirit week theme', 'Spirit week flyer'),
  ('Treasurer''s report', 'October general meeting minutes'),
  ('Treasurer''s report', 'Executive board notes')
) as new_link (agenda_content, archive_title)
join public.agenda_items on agenda_items.content = new_link.agenda_content
join public.archive_items on archive_items.title = new_link.archive_title;

-- Made-up assignments. One is due soon, one is overdue, and one is finished.
insert into public.tasks
  (title, description, due_date, committee_id, everyone_must_submit, added_by)
select
  new_task.title, new_task.description, new_task.due_date, committees.id,
  new_task.everyone_must_submit, members.id
from (values
  ('Make a spirit week poster', 'Each person makes one poster. Turn in a photo of it.',
    current_date + 5, 'Spirit Committee', true, '900004'),
  ('Call food banks', 'Ask when they can take our cans.',
    current_date - 3, 'Community Service Committee', false, '900003'),
  ('Turn in the budget form', '', current_date - 10, null, false, '900003')
) as new_task (title, description, due_date, committee_name, everyone_must_submit, student_number)
join public.members on members.student_number = new_task.student_number
-- "left join" keeps the task that has no committee.
left join public.committees on committees.name = new_task.committee_name;

insert into public.task_people (task_id, member_id)
select tasks.id, members.id
from (values
  ('Make a spirit week poster', '900004'),
  ('Make a spirit week poster', '900005'),
  ('Make a spirit week poster', '900009'),
  ('Call food banks', '900005'),
  ('Call food banks', '900008'),
  ('Turn in the budget form', '900005'),
  ('Turn in the budget form', '900008')
) as new_person (task_title, student_number)
join public.tasks on tasks.title = new_person.task_title
join public.members on members.student_number = new_person.student_number;

insert into public.task_submissions (task_id, member_id, body, submitted_at)
select tasks.id, members.id, new_work.body, now() - new_work.age::interval
from (values
  ('Make a spirit week poster', '900009', 'My poster is hanging by the gym.', '1 day'),
  ('Turn in the budget form', '900008', 'I gave it to the front office.', '11 days')
) as new_work (task_title, student_number, body, age)
join public.tasks on tasks.title = new_work.task_title
join public.members on members.student_number = new_work.student_number;

-- A made-up election that is taking applications. The deadline is always two weeks
-- away. The endorsement files do not exist, because a file has to be uploaded on the
-- website, so opening one gives an error.
insert into public.elections (name, filing_deadline, rules, changes_allowed) values
  ('Spring officer election', now() + interval '14 days',
    'Keep posters inside the approved areas. Be kind to the other candidates. ' ||
    'Your endorsement needs a signature from a teacher.', 1);

-- An empty grade means everyone votes. 9th graders vote for next year's sophomores.
insert into public.races (election_id, position, voting_grade)
select elections.id, new_race.position, new_race.voting_grade
from public.elections
cross join (values
  ('Executive President', null),
  ('Executive Secretary', null),
  ('Junior Class President', 10),
  ('Sophomore Class President', 9)
) as new_race (position, voting_grade);

insert into public.candidates
  (election_id, race_id, member_id, status, rules_accepted, endorsement_path)
select races.election_id, races.id, members.id, new_candidate.status, true,
  members.id || '/made-up-endorsement.pdf'
from (values
  ('900003', 'Executive President', 'Approved'),
  ('900008', 'Executive President', 'Submitted'),
  ('900002', 'Executive Secretary', 'Submitted'),
  ('900009', 'Executive Secretary', 'Approved')
) as new_candidate (student_number, position, status)
join public.members on members.student_number = new_candidate.student_number
join public.races on races.position = new_candidate.position;

insert into public.interview_times
  (election_id, interview_date, start_time, end_time, candidate_id)
select elections.id, current_date + 15, new_time.start_time::time, new_time.end_time::time,
  candidates.id
from (values
  ('15:00', '15:10', '900003'),
  ('15:10', '15:20', null),
  ('15:20', '15:30', null)
) as new_time (start_time, end_time, student_number)
cross join public.elections
-- "left join" keeps the times that nobody has booked.
left join public.members on members.student_number = new_time.student_number
left join public.candidates on candidates.member_id = members.id;

insert into public.interview_scores (candidate_id, score, notes)
select candidates.id, 88, 'Clear plans for spirit week.'
from public.candidates
join public.members on members.id = candidates.member_id
where members.student_number = '900003';

-- Made-up SGA accounts. The Junior Class President is in charge of only one.
insert into public.sga_accounts (name, link, position, login_name, access_notes) values
  ('Instagram', 'https://example.com/instagram-login', 'Executive Secretary',
    'sga@example.com', 'Ask the adviser to add you. The code goes to the SGA phone.'),
  ('Canva', 'https://example.com/canva-login', 'Executive Vice President',
    'sga@example.com', 'The president can invite you to the SGA team.'),
  ('Junior class Instagram', 'https://example.com/junior-instagram-login',
    'Junior Class President', 'example_juniors', 'Ask the last Junior Class President.');

-- Made-up job guide entries. The first writer left SGA and has no account anymore.
insert into public.job_guide_entries
  (position, section, month, body, written_by, writer_name, school_year, added_at)
select
  new_entry.position, new_entry.section, new_entry.month, new_entry.body,
  coalesce(members.id, gen_random_uuid()), new_entry.writer_name, new_entry.school_year,
  new_entry.added_at::timestamptz
from (values
  ('Executive President', 'What the job is', null,
    'You lead the meetings, and you speak for the students.',
    null, 'Frankie Former', 2025, '2026-04-20 12:00-05'),
  ('Executive President', 'What to do each month', 9,
    E'Plan homecoming week.\nBook the DJ before the month ends.',
    null, 'Frankie Former', 2025, '2026-04-20 12:05-05'),
  ('Executive President', 'What to do each month', 1,
    'Set the date for the spring election.',
    '900003', 'Emery Executive', 2026, '2026-09-15 12:00-05'),
  ('Executive President', 'Who to contact', null,
    'Ask the front office to reserve the gym.',
    '900003', 'Emery Executive', 2026, '2026-09-15 12:05-05'),
  ('Executive Treasurer', 'Advice for the next officer', null,
    'Save every receipt on the day you get it.',
    '900008', 'Terry Treasurer', 2026, '2026-10-05 12:00-05'),
  ('Junior Class President', 'What to do each month', 2,
    'Start selling prom tickets.',
    '900004', 'Casey Class', 2026, '2026-10-12 12:00-05')
) as new_entry (position, section, month, body, student_number, writer_name, school_year, added_at)
-- "left join" keeps the entries whose writer has no account.
left join public.members on members.student_number = new_entry.student_number;

-- A made-up handoff that is partly done. Gray Graduate was the treasurer, and Terry
-- Treasurer takes over. First, add what Gray leaves behind.
insert into public.archive_items
  (added_by, title, description, category, tags, folder, lowest_role, link, added_at)
select
  members.id, new_item.title, new_item.description, 'Money', array['budget'],
  '2026/Treasurer', new_item.lowest_role, new_item.link, '2026-08-28 12:00-05'
from (values
  ('Budget from last year', 'What we planned to spend, and what we spent.',
    'Executive Officer', 'https://example.com/last-budget'),
  ('Money request form', 'Members fill this in to ask for money.',
    'General Member', 'https://example.com/money-request')
) as new_item (title, description, lowest_role, link)
join public.members on members.student_number = '900012';

insert into public.job_guide_entries
  (position, section, month, body, written_by, writer_name, school_year, added_at)
select 'Executive Treasurer', new_entry.section, new_entry.month, new_entry.body,
  members.id, members.full_name, 2026, '2026-09-10 12:00-05'
from (values
  ('What the job is', null, 'You keep track of every dollar that comes in and goes out.'),
  ('What to do each month', 10, 'Count the homecoming ticket money the same night.')
) as new_entry (section, month, body)
join public.members on members.student_number = '900012';

insert into public.sga_accounts (name, link, position, login_name, access_notes) values
  ('Online store', 'https://example.com/store-login', 'Executive Treasurer',
    'sga@example.com', 'Ask the adviser to change the phone number for the code.'),
  ('Ticket sales', 'https://example.com/tickets-login', 'Executive Treasurer',
    'sga@example.com', 'The adviser can invite you as a manager.');

insert into public.tasks (title, description, due_date, everyone_must_submit, added_by)
select 'Thank the homecoming sponsors', 'Send a card to each business that gave us money.',
  current_date + 9, false, members.id
from public.members where student_number = '900003';

insert into public.task_people (task_id, member_id)
select tasks.id, members.id
from public.tasks
join public.members on members.student_number = '900012'
where tasks.title = 'Thank the homecoming sponsors';

-- These two lines start the handoff and move the task, the same way the website does.
update public.members set status = 'graduated' where student_number = '900012';
update public.members set position = 'Executive Treasurer' where student_number = '900008';

-- Pretend it happened in September.
update public.officer_terms set start_date = '2026-08-10', end_date = '2026-09-14'
where member_id = (select id from public.members where student_number = '900012');
update public.officer_terms set start_date = '2026-09-14'
where member_id = (select id from public.members where student_number = '900008');
update public.handoffs set started_at = '2026-09-14 12:00-05';

-- Three of the six steps are done.
insert into public.handoff_steps (handoff_id, step, account_id)
select handoffs.id, new_step.step, sga_accounts.id
from (values
  ('Last officer', null),
  ('Job guide', null),
  ('SGA account', 'Online store')
) as new_step (step, account_name)
cross join public.handoffs
-- "left join" keeps the steps that are not about an account.
left join public.sga_accounts on sga_accounts.name = new_step.account_name;
