-- Creates bookkeeping: SGA's accounts, money in, and money out.
--
-- view_bookkeeping and manage_bookkeeping come from 001_members_and_roles.sql.


-- ===== Tables =====

create table public.bookkeeping_accounts (
  id uuid primary key default gen_random_uuid(),
  -- '\S' means at least one character that is not a space.
  name text not null check (name ~ '\S'),
  description text not null default '',
  -- The limits also block "NaN" and "Infinity", which count as numbers here.
  starting_balance numeric not null default 0 check (
    starting_balance between -1000000 and 1000000
    and starting_balance = round(starting_balance, 2)
  ),
  -- Does not reference the members table, so the records stay after the person
  -- who added them deletes their account.
  added_by uuid not null default auth.uid(),
  added_at timestamptz not null default now()
);

create table public.bookkeeping_transactions (
  id uuid primary key default gen_random_uuid(),
  -- "on delete cascade" deletes the transactions along with their account.
  account_id uuid not null
    references public.bookkeeping_accounts (id) on delete cascade,
  type text not null check (type in ('Money in', 'Money out')),
  -- Checking against round() refuses a third decimal place. A column limited to
  -- two decimal places would quietly round the amount instead.
  amount numeric not null check (
    amount between 0.01 and 1000000 and amount = round(amount, 2)
  ),
  transaction_date date not null,
  note text not null default '',
  added_by uuid not null default auth.uid(),
  added_at timestamptz not null default now()
);

-- Finds the transactions of one account quickly.
create index on public.bookkeeping_transactions (account_id);


-- ===== Values that are worked out, not saved =====

-- The website asks for these like columns: select("*, balance, added_by_name")

-- The database adds, because it sends the website at most 1,000 rows at a time.
-- Adding only those could show a wrong balance.
create function public.balance(account public.bookkeeping_accounts)
returns numeric
language sql stable set search_path = ''
as $$
  select account.starting_balance + coalesce(
    sum(case when type = 'Money in' then amount else -amount end), 0
  )
  from public.bookkeeping_transactions
  where account_id = account.id;
$$;

-- Members cannot read each other's rows. "security definer" lets these two look
-- up one name.
create function public.added_by_name(account public.bookkeeping_accounts)
returns text
language sql stable security definer set search_path = ''
as $$
  select members.full_name
  from public.members
  where members.id = account.added_by
    and public.has_permission('view_bookkeeping');
$$;

create function public.added_by_name(one_transaction public.bookkeeping_transactions)
returns text
language sql stable security definer set search_path = ''
as $$
  select members.full_name
  from public.members
  where members.id = one_transaction.added_by
    and public.has_permission('view_bookkeeping');
$$;


-- ===== Access rules =====

alter table public.bookkeeping_accounts enable row level security;
alter table public.bookkeeping_transactions enable row level security;

-- Remove the full access that Supabase may give, then allow only what is needed.
revoke all on public.bookkeeping_accounts, public.bookkeeping_transactions
  from anon, authenticated;

-- added_by and added_at are left out, so nobody can fake who added something.
grant select, delete on public.bookkeeping_accounts, public.bookkeeping_transactions
  to authenticated;
grant insert (name, description, starting_balance), update (name, description, starting_balance)
  on public.bookkeeping_accounts to authenticated;
grant insert (account_id, type, amount, transaction_date, note),
  update (type, amount, transaction_date, note)
  on public.bookkeeping_transactions to authenticated;

-- Balances can be worked out from transactions, so both tables have the same rules.
create policy "People with view_bookkeeping read accounts"
on public.bookkeeping_accounts for select to authenticated
using ((select public.has_permission('view_bookkeeping')));

create policy "People with view_bookkeeping read transactions"
on public.bookkeeping_transactions for select to authenticated
using ((select public.has_permission('view_bookkeeping')));

-- These check manage_bookkeeping and never is_admin(), because being an admin is
-- not enough to change SGA's money records.
create policy "People with manage_bookkeeping add accounts"
on public.bookkeeping_accounts for insert to authenticated
with check ((select public.has_permission('manage_bookkeeping')));

create policy "People with manage_bookkeeping edit accounts"
on public.bookkeeping_accounts for update to authenticated
using ((select public.has_permission('manage_bookkeeping')))
with check ((select public.has_permission('manage_bookkeeping')));

create policy "People with manage_bookkeeping delete accounts"
on public.bookkeeping_accounts for delete to authenticated
using ((select public.has_permission('manage_bookkeeping')));

create policy "People with manage_bookkeeping add transactions"
on public.bookkeeping_transactions for insert to authenticated
with check ((select public.has_permission('manage_bookkeeping')));

create policy "People with manage_bookkeeping edit transactions"
on public.bookkeeping_transactions for update to authenticated
using ((select public.has_permission('manage_bookkeeping')))
with check ((select public.has_permission('manage_bookkeeping')));

create policy "People with manage_bookkeeping delete transactions"
on public.bookkeeping_transactions for delete to authenticated
using ((select public.has_permission('manage_bookkeeping')));


-- ===== Who can call the functions =====

revoke execute on function public.balance(public.bookkeeping_accounts) from public, anon;
revoke execute on function public.added_by_name(public.bookkeeping_accounts) from public, anon;
revoke execute on function public.added_by_name(public.bookkeeping_transactions) from public, anon;

grant execute on function public.balance(public.bookkeeping_accounts) to authenticated;
grant execute on function public.added_by_name(public.bookkeeping_accounts) to authenticated;
grant execute on function public.added_by_name(public.bookkeeping_transactions) to authenticated;
