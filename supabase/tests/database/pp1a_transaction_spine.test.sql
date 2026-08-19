begin;

create extension if not exists pgtap with schema extensions;

select plan(54);

insert into private.firebase_identity_providers (issuer, audience)
values (
  'https://securetoken.google.com/synthetic-project',
  'synthetic-project'
);

insert into private.owner_authorizations (subject, active, session_version)
values ('synthetic-owner', true, 7);

create temporary table pp1a_test_secret_ids (
  id uuid primary key
);

insert into pp1a_test_secret_ids (id)
select vault.create_secret(
  'synthetic-not-a-credential',
  'pp1a-synthetic-access-token',
  'PP-1A local database test only'
);

select has_table('private', 'plaid_items', 'private Plaid Item table exists');
select has_table('private', 'plaid_accounts', 'private Plaid account table exists');
select has_table('public', 'plaid_transactions', 'owner transaction fact table exists');

select ok(
  (
    select relrowsecurity and relforcerowsecurity
    from pg_class
    where oid = 'public.plaid_transactions'::regclass
  ),
  'transaction facts have forced row-level security'
);

select ok(
  not has_schema_privilege('authenticated', 'private', 'usage'),
  'authenticated cannot use the private schema'
);

select ok(
  not has_table_privilege('authenticated', 'private.plaid_items', 'select'),
  'authenticated cannot read Plaid Item internals'
);

select ok(
  not has_table_privilege('service_role', 'private.plaid_items', 'select'),
  'service role must use the reviewed Item function'
);

select ok(
  not has_table_privilege('authenticated', 'private.plaid_accounts', 'select'),
  'authenticated cannot read Plaid account internals'
);

select ok(
  not has_schema_privilege('authenticated', 'vault', 'usage'),
  'authenticated cannot use the Vault schema'
);

select ok(
  not has_table_privilege('authenticated', 'vault.decrypted_secrets', 'select'),
  'authenticated cannot read Vault plaintext'
);

select ok(
  has_table_privilege('authenticated', 'public.plaid_transactions', 'select'),
  'authenticated may request owner-scoped transaction facts'
);

select ok(
  not has_table_privilege('anon', 'public.plaid_transactions', 'select'),
  'anonymous cannot read transaction facts'
);

select ok(
  not has_table_privilege('service_role', 'public.plaid_transactions', 'select'),
  'service role must use the reviewed synchronization function'
);

select ok(
  not has_table_privilege('authenticated', 'public.plaid_transactions', 'insert'),
  'authenticated cannot insert transaction facts'
);

select ok(
  not has_table_privilege('authenticated', 'public.plaid_transactions', 'update'),
  'authenticated cannot update transaction facts'
);

select ok(
  not has_table_privilege('authenticated', 'public.plaid_transactions', 'delete'),
  'authenticated cannot delete transaction facts'
);

select ok(
  has_function_privilege(
    'service_role',
    'public.pm1_store_plaid_item(text,text,text,uuid)',
    'execute'
  ),
  'service role may store an Item through the reviewed function'
);

select ok(
  not has_function_privilege(
    'authenticated',
    'public.pm1_store_plaid_item(text,text,text,uuid)',
    'execute'
  ),
  'authenticated cannot store a Plaid Item'
);

select ok(
  has_function_privilege(
    'service_role',
    'public.pm1_apply_plaid_sync_batch(text,text,text,text,jsonb,jsonb,jsonb,jsonb,timestamp with time zone)',
    'execute'
  ),
  'service role may apply a sync batch through the reviewed function'
);

select ok(
  not has_function_privilege(
    'authenticated',
    'public.pm1_apply_plaid_sync_batch(text,text,text,text,jsonb,jsonb,jsonb,jsonb,timestamp with time zone)',
    'execute'
  ),
  'authenticated cannot apply a Plaid sync batch'
);

select ok(
  not public.pm1_store_plaid_item(
    'item-sandbox-missing-owner',
    'synthetic-non-owner',
    'sandbox',
    (select id from pp1a_test_secret_ids)
  ),
  'a missing owner cannot store a Plaid Item'
);

select ok(
  public.pm1_store_plaid_item(
    'item-sandbox-synthetic',
    'synthetic-owner',
    'sandbox',
    (select id from pp1a_test_secret_ids)
  ),
  'the active owner Item is stored with a Vault reference'
);

select ok(
  public.pm1_store_plaid_item(
    'item-sandbox-synthetic',
    'synthetic-owner',
    'sandbox',
    (select id from pp1a_test_secret_ids)
  ),
  'an exact Item storage retry is idempotent'
);

select is(
  (select count(*) from private.plaid_items),
  1::bigint,
  'exactly one Plaid Item is stored'
);

select is(
  (
    select access_token_secret_id
    from private.plaid_items
    where item_id = 'item-sandbox-synthetic'
  ),
  (select id from pp1a_test_secret_ids),
  'the Item stores only the matching Vault secret UUID'
);

select ok(
  public.pm1_apply_plaid_sync_batch(
    'synthetic-owner',
    'item-sandbox-synthetic',
    null,
    'cursor-synthetic-1',
    '[
      {
        "account_id": "account-synthetic-1",
        "display_name": "Synthetic card",
        "official_name": "Synthetic test card",
        "mask": "0001",
        "account_type": "credit",
        "account_subtype": "credit card",
        "iso_currency_code": "USD"
      }
    ]'::jsonb,
    '[
      {
        "transaction_id": "transaction-pending-1",
        "account_id": "account-synthetic-1",
        "amount_minor": 1250,
        "iso_currency_code": "USD",
        "transaction_date": "2026-08-17",
        "authorized_date": "2026-08-17",
        "merchant_name": "Synthetic Cafe",
        "source_name": "Synthetic pending purchase",
        "pending": true,
        "personal_finance_category_primary": "FOOD_AND_DRINK",
        "personal_finance_category_detailed": "FOOD_AND_DRINK_COFFEE"
      },
      {
        "transaction_id": "transaction-posted-1",
        "account_id": "account-synthetic-1",
        "amount_minor": 5025,
        "iso_currency_code": "USD",
        "transaction_date": "2026-08-16",
        "merchant_name": "Synthetic Market",
        "source_name": "Synthetic posted purchase",
        "pending": false,
        "personal_finance_category_primary": "GENERAL_MERCHANDISE"
      }
    ]'::jsonb,
    '[]'::jsonb,
    '[]'::jsonb,
    '2026-08-18T12:00:00Z'::timestamptz
  ),
  'the first complete synthetic sync batch applies'
);

select is(
  (
    select sync_cursor
    from private.plaid_items
    where item_id = 'item-sandbox-synthetic'
  ),
  'cursor-synthetic-1',
  'the first final cursor advances with its transaction facts'
);

select is(
  (select count(*) from public.plaid_transactions),
  2::bigint,
  'the first batch stores two source transactions'
);

select set_config(
  'request.jwt.claims',
  '{"iss":"https://securetoken.google.com/synthetic-project","aud":"synthetic-project","role":"authenticated","sub":"synthetic-owner","session_version":7}',
  true
);
set local role authenticated;
select is(
  (select count(*) from public.plaid_transactions),
  2::bigint,
  'the exact active Firebase owner reads its transaction facts'
);
reset role;

select set_config(
  'request.jwt.claims',
  '{"iss":"https://securetoken.google.com/synthetic-project","aud":"synthetic-project","role":"authenticated","sub":"synthetic-non-owner","session_version":7}',
  true
);
set local role authenticated;
select is(
  (select count(*) from public.plaid_transactions),
  0::bigint,
  'a valid non-owner reads no transaction facts'
);
reset role;

select set_config(
  'request.jwt.claims',
  '{"iss":"https://securetoken.google.com/synthetic-project","aud":"synthetic-project","role":"authenticated","sub":"synthetic-owner","session_version":6}',
  true
);
set local role authenticated;
select is(
  (select count(*) from public.plaid_transactions),
  0::bigint,
  'a stale owner token reads no transaction facts'
);
reset role;

select set_config(
  'request.jwt.claims',
  '{"iss":"http://127.0.0.1:54321/auth/v1","aud":"authenticated","role":"authenticated","sub":"synthetic-owner","session_version":7}',
  true
);
set local role authenticated;
select is(
  (select count(*) from public.plaid_transactions),
  0::bigint,
  'a Supabase-native token reads no transaction facts'
);
reset role;

select ok(
  public.pm1_apply_plaid_sync_batch(
    'synthetic-owner',
    'item-sandbox-synthetic',
    'cursor-synthetic-1',
    'cursor-synthetic-2',
    '[
      {
        "account_id": "account-synthetic-1",
        "display_name": "Synthetic card updated",
        "official_name": "Synthetic test card",
        "mask": "0001",
        "account_type": "credit",
        "account_subtype": "credit card",
        "iso_currency_code": "USD"
      }
    ]'::jsonb,
    '[
      {
        "transaction_id": "transaction-posted-2",
        "account_id": "account-synthetic-1",
        "amount_minor": 1450,
        "iso_currency_code": "USD",
        "transaction_date": "2026-08-18",
        "merchant_name": "Synthetic Cafe",
        "source_name": "Synthetic final purchase",
        "pending": false,
        "pending_transaction_id": "transaction-pending-1",
        "personal_finance_category_primary": "FOOD_AND_DRINK"
      }
    ]'::jsonb,
    '[
      {
        "transaction_id": "transaction-posted-1",
        "account_id": "account-synthetic-1",
        "amount_minor": 5125,
        "iso_currency_code": "USD",
        "transaction_date": "2026-08-16",
        "merchant_name": "Synthetic Market Updated",
        "source_name": "Synthetic posted purchase updated",
        "pending": false,
        "personal_finance_category_primary": "GENERAL_MERCHANDISE"
      }
    ]'::jsonb,
    '["transaction-pending-1"]'::jsonb,
    '2026-08-18T13:00:00Z'::timestamptz
  ),
  'added, modified, and removed facts apply in one second batch'
);

select is(
  (
    select sync_cursor
    from private.plaid_items
    where item_id = 'item-sandbox-synthetic'
  ),
  'cursor-synthetic-2',
  'the second final cursor advances atomically'
);

select is(
  (
    select count(*)
    from public.plaid_transactions
    where removed_at is null
  ),
  2::bigint,
  'only the two posted transactions remain active'
);

select ok(
  (
    select removed_at is not null
    from public.plaid_transactions
    where transaction_id = 'transaction-pending-1'
  ),
  'the removed pending source fact remains auditable'
);

select is(
  (
    select pending_transaction_id
    from public.plaid_transactions
    where transaction_id = 'transaction-posted-2'
  ),
  'transaction-pending-1',
  'the posted replacement retains its pending source relationship'
);

select is(
  (
    select amount_minor
    from public.plaid_transactions
    where transaction_id = 'transaction-posted-1'
  ),
  5125::bigint,
  'a modified transaction replaces the prior amount exactly'
);

select is(
  (
    select source_revision
    from public.plaid_transactions
    where transaction_id = 'transaction-posted-1'
  ),
  2::bigint,
  'a modified transaction advances its deterministic source revision'
);

select is(
  (
    select display_name
    from private.plaid_accounts
    where account_id = 'account-synthetic-1'
  ),
  'Synthetic card updated',
  'account facts update inside the same batch'
);

select is(
  (
    select sum(amount_minor)
    from public.plaid_transactions
    where removed_at is null
      and not pending
  ),
  6575::numeric,
  'active posted spend is not double-counted after pending replacement'
);

select ok(
  not public.pm1_apply_plaid_sync_batch(
    'synthetic-owner',
    'item-sandbox-synthetic',
    'cursor-synthetic-1',
    'cursor-synthetic-2',
    '[]'::jsonb,
    '[]'::jsonb,
    '[]'::jsonb,
    '[]'::jsonb,
    '2026-08-18T13:01:00Z'::timestamptz
  ),
  'a replay with a stale expected cursor is rejected before changes'
);

select is(
  (select count(*) from public.plaid_transactions),
  3::bigint,
  'a rejected replay creates no transaction duplicate'
);

select is(
  (
    select source_revision
    from public.plaid_transactions
    where transaction_id = 'transaction-posted-1'
  ),
  2::bigint,
  'a rejected replay does not advance source revisions'
);

select throws_ok(
  $test$
    select public.pm1_apply_plaid_sync_batch(
      'synthetic-owner',
      'item-sandbox-synthetic',
      'cursor-synthetic-2',
      'cursor-synthetic-3',
      '[]'::jsonb,
      '[{"transaction_id":"transaction-invalid-account","account_id":"account-unknown","amount_minor":100,"iso_currency_code":"USD","transaction_date":"2026-08-18","source_name":"Synthetic invalid account","pending":false}]'::jsonb,
      '[]'::jsonb,
      '[]'::jsonb,
      '2026-08-18T14:00:00Z'::timestamptz
    )
  $test$,
  '22023',
  'Plaid transaction references an unknown account',
  'an unknown account rolls back the complete sync batch'
);

select is(
  (
    select sync_cursor
    from private.plaid_items
    where item_id = 'item-sandbox-synthetic'
  ),
  'cursor-synthetic-2',
  'an invalid account leaves the cursor unchanged'
);

select is(
  (
    select count(*)
    from public.plaid_transactions
    where transaction_id = 'transaction-invalid-account'
  ),
  0::bigint,
  'an invalid account leaves no partial transaction fact'
);

select throws_ok(
  $test$
    select public.pm1_apply_plaid_sync_batch(
      'synthetic-owner',
      'item-sandbox-synthetic',
      'cursor-synthetic-2',
      'cursor-synthetic-3',
      '[]'::jsonb,
      '[{"transaction_id":"transaction-invalid-currency","account_id":"account-synthetic-1","amount_minor":100,"iso_currency_code":"US","transaction_date":"2026-08-18","source_name":"Synthetic invalid currency","pending":false}]'::jsonb,
      '[]'::jsonb,
      '[]'::jsonb,
      '2026-08-18T14:01:00Z'::timestamptz
    )
  $test$,
  '22023',
  'invalid Plaid transaction batch',
  'a malformed currency rolls back the complete sync batch'
);

select is(
  (
    select sync_cursor
    from private.plaid_items
    where item_id = 'item-sandbox-synthetic'
  ),
  'cursor-synthetic-2',
  'a malformed currency leaves the cursor unchanged'
);

select throws_ok(
  $test$
    select public.pm1_apply_plaid_sync_batch(
      'synthetic-owner',
      'item-sandbox-synthetic',
      'cursor-synthetic-2',
      'cursor-synthetic-3',
      '[]'::jsonb,
      '[{"transaction_id":"transaction-invalid-amount","account_id":"account-synthetic-1","amount_minor":12.5,"iso_currency_code":"USD","transaction_date":"2026-08-18","source_name":"Synthetic invalid amount","pending":false}]'::jsonb,
      '[]'::jsonb,
      '[]'::jsonb,
      '2026-08-18T14:02:00Z'::timestamptz
    )
  $test$,
  '22023',
  'invalid Plaid transaction batch',
  'a non-integer amount rolls back the complete sync batch'
);

select is(
  (
    select sync_cursor
    from private.plaid_items
    where item_id = 'item-sandbox-synthetic'
  ),
  'cursor-synthetic-2',
  'a non-integer amount leaves the cursor unchanged'
);

select ok(
  not public.pm1_apply_plaid_sync_batch(
    'synthetic-non-owner',
    'item-sandbox-synthetic',
    'cursor-synthetic-2',
    'cursor-synthetic-3',
    '[]'::jsonb,
    '[]'::jsonb,
    '[]'::jsonb,
    '[]'::jsonb,
    '2026-08-18T14:03:00Z'::timestamptz
  ),
  'a cross-owner synchronization attempt reveals and changes nothing'
);

update private.owner_authorizations
set active = false,
    updated_at = statement_timestamp()
where subject = 'synthetic-owner';

select ok(
  not public.pm1_apply_plaid_sync_batch(
    'synthetic-owner',
    'item-sandbox-synthetic',
    'cursor-synthetic-2',
    'cursor-synthetic-3',
    '[]'::jsonb,
    '[]'::jsonb,
    '[]'::jsonb,
    '[]'::jsonb,
    '2026-08-18T14:04:00Z'::timestamptz
  ),
  'an inactive owner cannot synchronize an existing Item'
);

select set_config(
  'request.jwt.claims',
  '{"iss":"https://securetoken.google.com/synthetic-project","aud":"synthetic-project","role":"authenticated","sub":"synthetic-owner","session_version":7}',
  true
);
set local role authenticated;
select is(
  (select count(*) from public.plaid_transactions),
  0::bigint,
  'an inactive owner immediately loses transaction visibility'
);
reset role;

select * from finish();

rollback;
