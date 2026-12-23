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
  ('900009', 'Sam Secretary', 11)
) as people (student_number, full_name, grade);

-- Everyone starts as a pending General Member, so set up the others here.
-- 900006 stays pending.
update public.members set status = 'active' where student_number <> '900006';
update public.members set role = 'Admin' where student_number in ('900001', '900002');
update public.members set is_adviser = true where student_number = '900001';
update public.members set role = 'Applicant' where student_number = '900007';
update public.members set dues_paid = true where student_number in ('900003', '900004');

-- These members get their roles from their positions.
update public.members set position = 'Executive President' where student_number = '900003';
update public.members set position = 'Junior Class President' where student_number = '900004';
update public.members set position = 'Executive Treasurer' where student_number = '900008';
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
