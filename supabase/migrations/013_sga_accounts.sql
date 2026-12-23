-- Creates the list of accounts that SGA has, such as Instagram and Canva, so new
-- officers can find them and get in.
--
-- NEVER ADD A COLUMN FOR PASSWORDS. This list says who to ask, not the password.
--
-- had_role_or_higher and had_position come from Officer Terms (012). They are true
-- only for 4 weeks after an officer's term ends, so they are only used for reading.


-- ===== Table =====

create table public.sga_accounts (
  id uuid primary key default gen_random_uuid(),
  -- '\S' means at least one character that is not a space.
  name text not null check (name ~ '\S'),
  -- Must start with https://, so a link can never run code.
  link text not null check (link ~ '^https://\S+$'),
  -- The position in charge, not a person, so it is still right after an election.
  position text not null references public.positions (title),
  -- The email or username that SGA logs in with.
  login_name text not null check (login_name ~ '\S'),
  -- How to get access, such as who to ask.
  access_notes text not null check (access_notes ~ '\S')
);


-- ===== Access rules =====

alter table public.sga_accounts enable row level security;

-- Remove the full access that Supabase may give, then allow only what is needed.
revoke all on public.sga_accounts from anon, authenticated;
grant select, delete on public.sga_accounts to authenticated;
grant insert (name, link, position, login_name, access_notes),
  update (name, link, position, login_name, access_notes)
  on public.sga_accounts to authenticated;

-- Admins and the adviser are higher than executive officers, so these rules include
-- them. The "had" functions are for officers whose term just ended.

create policy "New and old executive officers read every account"
on public.sga_accounts for select to authenticated
using (
  (select public.has_role_or_higher('Executive Officer'))
  or (select public.had_role_or_higher('Executive Officer'))
);

create policy "New and old class officers read their position's accounts"
on public.sga_accounts for select to authenticated
using (
  (
    (select public.has_role_or_higher('Class Officer'))
    and position = (select members.position from public.members where members.id = (select auth.uid()))
  )
  or (
    (select public.had_role_or_higher('Class Officer'))
    and public.had_position(position)
  )
);

create policy "Executive officers add accounts"
on public.sga_accounts for insert to authenticated
with check ((select public.has_role_or_higher('Executive Officer')));

create policy "Executive officers edit accounts"
on public.sga_accounts for update to authenticated
using ((select public.has_role_or_higher('Executive Officer')))
with check ((select public.has_role_or_higher('Executive Officer')));

create policy "Executive officers delete accounts"
on public.sga_accounts for delete to authenticated
using ((select public.has_role_or_higher('Executive Officer')));
