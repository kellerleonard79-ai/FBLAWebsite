-- Tries to break the rules for accounts and transactions. Uses the made-up
-- members in seed.sql. bookkeeping.test.sql tests who gets the permissions.
-- Run with: supabase test db
-- Everything is undone at the end, so the tests can run again and again.

begin;
create extension if not exists pgtap with schema extensions;
select plan(76);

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

-- These two do not ask for the new row back, because that would test the read
-- rule too, and hide a mistake in the add rule.
create function pg_temp.add_account(new_balance numeric) returns void
language sql as $$
  insert into public.bookkeeping_accounts (name, starting_balance)
  values ('New account', new_balance);
$$;

create function pg_temp.add_transaction(new_type text, new_amount numeric) returns void
language sql as $$
  insert into public.bookkeeping_transactions (account_id, type, amount, transaction_date)
  values ('00000000-0000-0000-0000-000000000001', new_type, new_amount, '2026-01-15');
$$;

-- Starts with only the rows below, so changes to seed.sql cannot break the tests.
delete from public.bookkeeping_accounts;
insert into public.bookkeeping_accounts (id, name, starting_balance, added_by)
select '00000000-0000-0000-0000-000000000001', 'Test account', 100.10, id
from public.members where student_number = '900008';
insert into public.bookkeeping_transactions
  (account_id, type, amount, transaction_date, added_by)
select '00000000-0000-0000-0000-000000000001', new_row.type, new_row.amount, '2026-01-10', members.id
from (values ('Money in', 50.25), ('Money out', 20.05)) as new_row (type, amount)
join public.members on student_number = '900008';


-- ===== Visitors who are not signed in =====

set local role anon;
select throws_ok('select * from public.bookkeeping_accounts', '42501', null, 'Visitors cannot read accounts');
select throws_ok('select * from public.bookkeeping_transactions', '42501', null, 'Visitors cannot read transactions');
select throws_ok('select pg_temp.add_account(1)', '42501', null, 'Visitors cannot add accounts');
select throws_ok($$select pg_temp.add_transaction('Money in', 1)$$, '42501', null, 'Visitors cannot add transactions');
select throws_ok('delete from public.bookkeeping_accounts', '42501', null, 'Visitors cannot delete accounts');
select throws_ok('delete from public.bookkeeping_transactions', '42501', null, 'Visitors cannot delete transactions');
select is(
  has_function_privilege('public.balance(public.bookkeeping_accounts)', 'execute'),
  false, 'Visitors cannot call balance');
select is(
  has_function_privilege('public.added_by_name(public.bookkeeping_accounts)', 'execute'),
  false, 'Visitors cannot look up who added an account');
select is(
  has_function_privilege('public.added_by_name(public.bookkeeping_transactions)', 'execute'),
  false, 'Visitors cannot look up who added a transaction');


-- ===== People who can see nothing =====

-- Tries everything as one member. Each blocked update or delete changes no rows.
create function pg_temp.sees_nothing(number text, person text) returns setof text
language plpgsql as $$
begin
  perform pg_temp.sign_in_as(number);
  return next is_empty('select * from public.bookkeeping_accounts', person || ' cannot read accounts');
  return next is_empty('select * from public.bookkeeping_transactions', person || ' cannot read transactions');
  return next throws_ok('select pg_temp.add_account(1)', '42501', null, person || ' cannot add accounts');
  return next throws_ok(
    $sql$select pg_temp.add_transaction('Money in', 1)$sql$, '42501', null, person || ' cannot add transactions');
  -- A made-up row with a real id must not give away the balance.
  return next is(
    public.balance(row('00000000-0000-0000-0000-000000000001', 'x', '', 0, null, null)::public.bookkeeping_accounts),
    0::numeric, person || ' cannot work out a balance');
end;
$$;

reset role;
select * from pg_temp.sees_nothing('900006', 'A pending member');
reset role;
select * from pg_temp.sees_nothing('900007', 'An applicant');
reset role;
select * from pg_temp.sees_nothing('900005', 'A general member');
reset role;
select * from pg_temp.sees_nothing('900004', 'A class officer');

-- A pending treasurer must be treated like any other pending member.
reset role;
set local request.jwt.claims = '';
update public.members set status = 'pending' where student_number = '900008';
select * from pg_temp.sees_nothing('900008', 'A pending treasurer');
reset role;
set local request.jwt.claims = '';
update public.members set status = 'active' where student_number = '900008';


-- ===== People who can only look =====

create function pg_temp.can_only_look(number text, person text) returns setof text
language plpgsql as $$
begin
  perform pg_temp.sign_in_as(number);
  return next results_eq(
    'select name, a.balance, a.added_by_name from public.bookkeeping_accounts a',
    $sql$values ('Test account', 130.30, 'Terry Treasurer')$sql$, person || ' can see accounts and balances');
  return next is(
    (select count(*)::integer from public.bookkeeping_transactions), 2, person || ' can see transactions');
  return next throws_ok('select pg_temp.add_account(1)', '42501', null, person || ' cannot add accounts');
  return next throws_ok(
    $sql$select pg_temp.add_transaction('Money in', 1)$sql$, '42501', null, person || ' cannot add transactions');

  -- These have no "where" or "returning", so only their own rule can stop them.
  update public.bookkeeping_accounts set starting_balance = 0;
  update public.bookkeeping_transactions set amount = 1;
  delete from public.bookkeeping_transactions;
  delete from public.bookkeeping_accounts;
  return next results_eq(
    'select a.balance from public.bookkeeping_accounts a', 'values (130.30)',
    person || ' cannot edit or delete anything');
end;
$$;

reset role;
select * from pg_temp.can_only_look('900009', 'The secretary');
reset role;
select * from pg_temp.can_only_look('900002', 'A student admin');


-- ===== People who can manage it =====

create function pg_temp.can_manage(number text, person text) returns setof text
language plpgsql as $$
begin
  perform pg_temp.sign_in_as(number);
  return next lives_ok('select pg_temp.add_account(-5.50)', person || ' can add an account');
  return next results_eq(
    $sql$update public.bookkeeping_accounts set description = 'Changed'
      where name = 'New account' returning added_by$sql$,
    'select auth.uid()', person || ' can edit an account, and is saved as who added it');
  return next lives_ok(
    $sql$select pg_temp.add_transaction('Money out', 0.01)$sql$, person || ' can add a transaction');
  return next results_eq(
    $sql$update public.bookkeeping_transactions set amount = 0.02
      where amount = 0.01 returning added_by$sql$,
    'select auth.uid()', person || ' can edit a transaction, and is saved as who added it');
  return next results_eq(
    'delete from public.bookkeeping_transactions where amount = 0.02 returning amount',
    'values (0.02)', person || ' can delete a transaction');
  return next results_eq(
    $sql$delete from public.bookkeeping_accounts where name = 'New account' returning name$sql$,
    $sql$values ('New account')$sql$, person || ' can delete an account');
end;
$$;

reset role;
select * from pg_temp.can_manage('900003', 'The president');
reset role;
select * from pg_temp.can_manage('900001', 'The adviser');
reset role;
select * from pg_temp.can_manage('900008', 'The treasurer');


-- ===== Wrong values =====

-- Still signed in as the treasurer.
select throws_ok($$select pg_temp.add_transaction('Money in', 0)$$, '23514', null, 'An amount cannot be zero');
select throws_ok($$select pg_temp.add_transaction('Money in', -5)$$, '23514', null, 'An amount cannot be negative');
select throws_ok(
  $$select pg_temp.add_transaction('Money in', 5.001)$$, '23514', null, 'An amount cannot have three decimal places');
select throws_ok(
  $$select pg_temp.add_transaction('Money in', 'NaN')$$, '23514', null, 'An amount must be a real number');
select throws_ok(
  $$select pg_temp.add_transaction('Money in', 'Infinity')$$, '23514', null, 'An amount cannot be infinite');
select throws_ok(
  $$select pg_temp.add_transaction('Gift', 5)$$, '23514', null, 'The type must be money in or money out');
select throws_ok(
  'select pg_temp.add_account(1.001)', '23514', null, 'A starting balance cannot have three decimal places');
select throws_ok(
  $$select pg_temp.add_account('NaN')$$, '23514', null, 'A starting balance must be a real number');
select throws_ok(
  $$insert into public.bookkeeping_accounts (name) values ('  ')$$, '23514', null, 'An account needs a name');


-- ===== Faking who added something =====

select throws_ok(
  $$insert into public.bookkeeping_accounts (name, added_by) values ('Fake', gen_random_uuid())$$,
  '42501', null, 'Nobody can fake who added an account');
select throws_ok(
  'update public.bookkeeping_transactions set added_by = gen_random_uuid()',
  '42501', null, 'Nobody can change who added a transaction');
select throws_ok(
  'update public.bookkeeping_transactions set added_at = now()',
  '42501', null, 'Nobody can change when a transaction was added');


-- ===== Balances and deleting =====

-- Supabase sends the website at most 1,000 rows, so try more than that.
insert into public.bookkeeping_transactions (account_id, type, amount, transaction_date)
select '00000000-0000-0000-0000-000000000001', 'Money in', 0.10, '2026-01-20'
from generate_series(1, 1500);
select is(
  (select a.balance from public.bookkeeping_accounts a), 280.30,
  'A balance counts every transaction, even with more than 1,000');

delete from public.bookkeeping_accounts;
select is_empty(
  'select * from public.bookkeeping_transactions', 'Deleting an account deletes its transactions');

reset role;
select * from finish();
rollback;
