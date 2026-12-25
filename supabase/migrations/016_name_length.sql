-- Limits a member's full name to 100 characters. Without this, someone could sign up
-- with a name thousands of letters long and make the member lists hard to read.
--
-- The limit is on the table, so it covers both signing up and an admin's edit.

alter table public.members
  add constraint full_name_length check (length(full_name) <= 100);
