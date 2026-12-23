-- Tries to break each Edit Site rule. Uses the made-up members in seed.sql.
-- Run with: supabase test db
-- Everything is undone at the end, so the tests can run again and again.

begin;
create extension if not exists pgtap with schema extensions;
select plan(98);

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

-- Starts with only the rows below, so changes to seed.sql cannot break the tests.
delete from public.announcements;
delete from public.newsletter_emails;
-- Supabase blocks deleting from the file table by hand. This is how its own storage
-- service turns that off. The real files stay, because all of this is undone.
set local storage.allow_delete_query = 'true';
delete from storage.objects where bucket_id = 'constitution';
update public.site_settings set
  signup_is_open = true, about_text = '', constitution_path = null, calendar_url = '',
  contact_email = '', address = '', instagram_url = '', facebook_url = '', youtube_url = '';

insert into public.announcements (title, body, is_published, added_by)
select new_row.title, 'Text', new_row.is_published, members.id
from (values ('Shown', true), ('Secret', false)) as new_row (title, is_published)
join public.members on student_number = '900002';
insert into public.newsletter_emails (email) values ('first@example.com');
insert into storage.objects (bucket_id, name) values ('constitution', 'constitution-1.pdf');


-- ===== The setup =====

select is(
  (select count(*)::integer from public.site_settings), 1, 'There is one row of settings');
select results_eq(
  $$select name from public.roles where 'edit_site' = any (permissions)$$,
  $$values ('Admin')$$, 'Only the Admin role has edit_site');
select results_eq(
  $$select public, file_size_limit, allowed_mime_types from storage.buckets
    where id = 'constitution'$$,
  $$values (true, 10485760::bigint, array[
    'application/pdf', 'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document'])$$,
  'The constitution must be a PDF or Word file of 10 MB or less');


-- ===== Visitors who are not signed in =====

set local role anon;
select results_eq(
  'select title from public.announcements', $$values ('Shown')$$,
  'Visitors read only published announcements');
select throws_ok(
  'select added_by from public.announcements', '42501', null, 'Visitors cannot see the writer''s id');
select throws_ok(
  $$insert into public.announcements (title, body) values ('Hacked', 'Text')$$,
  '42501', null, 'Visitors cannot add announcements');
select throws_ok(
  'update public.announcements set is_published = true', '42501', null,
  'Visitors cannot publish announcements');
select throws_ok(
  'delete from public.announcements', '42501', null, 'Visitors cannot delete announcements');
select throws_ok(
  'select public.added_by_name(null::public.announcements)', '42501', null,
  'Visitors cannot call added_by_name');

select is(
  (select signup_is_open from public.site_settings), true, 'Visitors read the settings');
select throws_ok(
  'update public.site_settings set signup_is_open = false', '42501', null,
  'Visitors cannot change the settings');
select throws_ok(
  'delete from public.site_settings', '42501', null, 'Visitors cannot delete the settings');

select throws_ok(
  'select * from public.newsletter_emails', '42501', null, 'Visitors cannot read the newsletter list');
select throws_ok(
  $$insert into public.newsletter_emails (email) values ('direct@example.com')$$,
  '42501', null, 'Visitors cannot add to the newsletter table directly');
select throws_ok(
  'delete from public.newsletter_emails', '42501', null, 'Visitors cannot delete newsletter emails');
select lives_ok(
  $$select public.join_newsletter('  New@Example.com ')$$, 'Visitors can join the newsletter');
select lives_ok(
  $$select public.join_newsletter('FIRST@example.com')$$,
  'An email that is already on the list gets the same answer');
select throws_ok(
  $$select public.join_newsletter('not an email')$$, '23514', null, 'A wrong email is refused');
select throws_ok(
  $$select public.join_newsletter(null)$$, '23502', null, 'An empty email is refused');
select throws_ok(
  $$select public.join_newsletter(repeat('a', 250) || '@example.com')$$,
  '23514', null, 'A very long email is refused');

select is_empty(
  $$select name from storage.objects where bucket_id = 'constitution'$$,
  'Visitors cannot list the constitution files');
select throws_ok(
  $$insert into storage.objects (bucket_id, name) values ('constitution', 'constitution-2.pdf')$$,
  '42501', null, 'Visitors cannot upload a constitution');

reset role;
select results_eq(
  'select email from public.newsletter_emails order by email',
  $$values ('first@example.com'), ('new@example.com')$$,
  'Emails are saved once, in lowercase, without extra spaces');


-- ===== Officers on the About page =====

-- A position in a group that the website does not know about.
insert into public.positions (title, group_name, sort_order, role)
values ('Test Historian', 'Test Group', 1, 'General Member');
update public.members set position = 'Test Historian' where student_number = '900005';
-- A pending member with a position must not show.
update public.members set position = 'Executive Vice President' where student_number = '900006';

set local role anon;
select results_eq(
  'select * from public.public_officers()',
  $$values
    ('Emery Executive', 'Executive President', 'Executive'),
    ('Sam Secretary', 'Executive Secretary', 'Executive'),
    ('Terry Treasurer', 'Executive Treasurer', 'Executive'),
    ('Casey Class', 'Junior Class President', 'Junior'),
    ('Glenn General', 'Test Historian', 'Test Group')$$,
  'Visitors see active officers in order, even in a new group, and nothing private');
select throws_ok(
  'select * from public.members', '42501', null, 'Visitors still cannot read the members table');


-- ===== Everyone who is not an admin =====

-- Tries every change as one member. Each member must fail all of them.
create function pg_temp.check_cannot_edit(number text, who text) returns setof text
language plpgsql as $$
begin
  reset role;
  perform pg_temp.sign_in_as(number);
  return next is(
    (select string_agg(title, ', ') from public.announcements), 'Shown',
    who || ' reads only published announcements');
  return next is(
    (select string_agg(public.added_by_name(announcements), ', ') from public.announcements), null,
    who || ' cannot see who wrote an announcement');
  return next throws_ok(
    $sql$insert into public.announcements (title, body) values ('Hacked', 'Text')$sql$,
    '42501', null, who || ' cannot add announcements');
  return next is_empty(
    $sql$update public.announcements set title = 'Hacked' returning id$sql$,
    who || ' cannot edit announcements');
  return next is_empty(
    'delete from public.announcements returning id', who || ' cannot delete announcements');
  return next is_empty(
    'update public.site_settings set signup_is_open = false returning id',
    who || ' cannot change the settings');
  return next is_empty(
    'select * from public.newsletter_emails', who || ' cannot read the newsletter list');
  return next is_empty(
    'delete from public.newsletter_emails returning email',
    who || ' cannot delete newsletter emails');
  return next throws_ok(
    $sql$insert into storage.objects (bucket_id, name)
      values ('constitution', 'constitution-2.pdf')$sql$,
    '42501', null, who || ' cannot upload a constitution');
end;
$$;
select pg_temp.check_cannot_edit('900005', 'A general member');
select pg_temp.check_cannot_edit('900004', 'A class officer');
select pg_temp.check_cannot_edit('900003', 'An executive officer');

-- A pending admin must be treated like any other pending member.
reset role;
set local request.jwt.claims = '';
update public.members set role = 'Admin' where student_number = '900006';
select pg_temp.check_cannot_edit('900006', 'A pending admin');

-- With no "where" and nothing returned, the read rule is skipped, so these test the
-- other rules alone.
reset role;
select pg_temp.sign_in_as('900003');
update public.announcements set title = 'Hacked';
delete from public.announcements;
update public.site_settings set about_text = 'Hacked';
delete from public.newsletter_emails;
delete from storage.objects;
reset role;
select is(
  (select count(*)::integer from public.announcements where title in ('Shown', 'Secret')), 2,
  'Changes with no filter do not reach the announcements');
select is(
  (select about_text from public.site_settings), '', 'A change with no filter does not reach the settings');
select is(
  (select count(*)::integer from public.newsletter_emails), 2,
  'A delete with no filter does not reach the newsletter list');
select is(
  (select count(*)::integer from storage.objects where bucket_id = 'constitution'), 1,
  'A delete with no filter does not reach the constitution');


-- ===== Admin: announcements =====

select pg_temp.sign_in_as('900002');
select results_eq(
  'select title from public.announcements order by title', $$values ('Secret'), ('Shown')$$,
  'An admin reads hidden announcements');
select is(
  (select public.added_by_name(announcements) from public.announcements where title = 'Secret'),
  'Alex Admin', 'An admin sees who wrote an announcement');
select results_eq(
  $$insert into public.announcements (title, body) values ('New', 'Text')
    returning is_published, added_by = auth.uid(), published_at$$,
  $$values (false, true, null::timestamptz)$$,
  'A new announcement starts hidden, with its writer saved');
select isnt(
  (select published_at from public.announcements where title = 'Shown'), null,
  'A published announcement has a date');
select results_eq(
  $$update public.announcements set is_published = true where title = 'Secret'
    returning published_at is not null$$,
  $$values (true)$$, 'Publishing saves the date');
select throws_ok(
  'update public.announcements set published_at = now()', '42501', null,
  'An admin cannot fake the published date');
select throws_ok(
  'update public.announcements set added_by = gen_random_uuid()', '42501', null,
  'An admin cannot change who wrote an announcement');
select throws_ok(
  $$insert into public.announcements (title, body, added_by)
    values ('Fake', 'Text', gen_random_uuid())$$,
  '42501', null, 'An admin cannot write in someone else''s name');
select throws_ok(
  $$update public.announcements set title = '  '$$, '23514', null, 'An announcement needs a title');
select throws_ok(
  $$update public.announcements set body = E' \n '$$, '23514', null, 'An announcement needs text');
select results_eq(
  $$delete from public.announcements where title = 'New' returning title$$,
  $$values ('New')$$, 'An admin can delete an announcement');

-- Hiding and publishing again must keep the first date.
reset role;
alter table public.announcements disable trigger set_published_date;
update public.announcements set published_at = '2025-01-01' where title = 'Shown';
alter table public.announcements enable trigger set_published_date;
select pg_temp.sign_in_as('900002');
update public.announcements set is_published = false where title = 'Shown';
update public.announcements set is_published = true where title = 'Shown';
select is(
  (select published_at from public.announcements where title = 'Shown'),
  '2025-01-01'::timestamptz, 'Publishing again keeps the first date');


-- ===== Admin: settings =====

select results_eq(
  $$update public.site_settings set
      about_text = 'Hello', constitution_path = 'constitution-1.pdf',
      calendar_url = 'https://calendar.google.com/calendar/embed?src=test',
      contact_email = 'sga@example.com', address = 'Test Street',
      instagram_url = 'https://example.com/a', facebook_url = 'https://example.com/b',
      youtube_url = 'https://example.com/c'
    returning about_text$$,
  $$values ('Hello')$$, 'An admin can change the settings');
select throws_ok(
  'insert into public.site_settings (id) values (2)', '42501', null, 'An admin cannot add a second row');
select throws_ok(
  'delete from public.site_settings', '42501', null, 'An admin cannot delete the settings');

-- Tries to save one wrong value in one setting.
create function pg_temp.check_refused(setting text, wrong_value text) returns text
language sql as $$
  select throws_ok(
    format('update public.site_settings set %I = %L', setting, wrong_value),
    '23514', null, setting || ' cannot be ' || wrong_value);
$$;
select pg_temp.check_refused('instagram_url', 'http://example.com');
select pg_temp.check_refused('facebook_url', 'javascript:alert(1)//https://');
select pg_temp.check_refused('youtube_url', 'https://exa mple.com');
select pg_temp.check_refused('calendar_url', 'https://example.com/calendar');
select pg_temp.check_refused('calendar_url', 'https://calendar.google.com.example.com/calendar/embed?x');
select pg_temp.check_refused('contact_email', 'not an email');
select pg_temp.check_refused('constitution_path', '../archives/file.pdf');
select pg_temp.check_refused('constitution_path', 'constitution-1.html');


-- ===== Admin: newsletter and constitution =====

select is(
  (select count(*)::integer from public.newsletter_emails), 2, 'An admin reads the newsletter list');
select results_eq(
  $$delete from public.newsletter_emails where email = 'new@example.com' returning email$$,
  $$values ('new@example.com')$$, 'An admin can delete a newsletter email');
select lives_ok(
  $$insert into storage.objects (bucket_id, name) values ('constitution', 'constitution-2.docx')$$,
  'An admin can upload a constitution');
select throws_ok(
  $$insert into storage.objects (bucket_id, name) values ('constitution', 'page.html')$$,
  '42501', null, 'An admin cannot upload another kind of file');
select is_empty(
  $$update storage.objects set name = 'constitution-3.pdf'
    where bucket_id = 'constitution' returning name$$,
  'Nobody can move or replace a constitution file');
select results_eq(
  $$delete from storage.objects where name = 'constitution-1.pdf' returning name$$,
  $$values ('constitution-1.pdf')$$, 'An admin can delete a constitution file');


-- ===== Turning sign-ups off =====

-- Adds a login account the same way Supabase does.
create function pg_temp.sign_up(number text) returns void
language sql as $$
  insert into auth.users (id, email, raw_user_meta_data)
  values (gen_random_uuid(), number || '@example.com',
    jsonb_build_object('student_number', number, 'full_name', 'Test', 'grade', 9));
$$;

reset role;
select lives_ok($$select pg_temp.sign_up('995001')$$, 'People can sign up while sign-ups are on');
select pg_temp.sign_in_as('900002');
select results_eq(
  'update public.site_settings set signup_is_open = false returning signup_is_open',
  $$values (false)$$, 'An admin can turn sign-ups off');
reset role;
select throws_ok(
  $$select pg_temp.sign_up('995002')$$, '42501', 'Sign-ups are closed.',
  'The database refuses new accounts while sign-ups are off');
update public.site_settings set signup_is_open = true;
select lives_ok($$select pg_temp.sign_up('995002')$$, 'Turning sign-ups on again works');

select * from finish();
rollback;
