create extension if not exists supabase_vault with schema vault;

revoke all on schema vault from public, anon, authenticated;
revoke all on table vault.secrets
  from public, anon, authenticated, service_role;
revoke all on table vault.decrypted_secrets
  from public, anon, authenticated, service_role;
revoke all on function vault.create_secret(text, text, text, uuid)
  from public, anon, authenticated, service_role;

create table private.plaid_items (
  item_id text primary key,
  owner_subject text not null
    references private.owner_authorizations (subject),
  environment text not null,
  access_token_secret_id uuid
    references vault.secrets (id),
  state text not null default 'active',
  sync_cursor text,
  last_sync_status text not null default 'not_started',
  last_successful_sync_at timestamptz,
  created_at timestamptz not null default statement_timestamp(),
  updated_at timestamptz not null default statement_timestamp(),
  constraint plaid_item_id_is_bounded
    check (length(item_id) between 1 and 256),
  constraint plaid_item_environment_is_known
    check (environment in ('sandbox', 'production')),
  constraint plaid_item_state_is_known
    check (state in ('active', 'login_required', 'error', 'disconnected')),
  constraint plaid_item_sync_status_is_known
    check (last_sync_status in ('not_started', 'ready', 'error', 'disconnected')),
  constraint plaid_item_cursor_is_bounded
    check (sync_cursor is null or length(sync_cursor) between 1 and 256),
  constraint plaid_item_token_state_is_consistent
    check (
      (state = 'disconnected' and access_token_secret_id is null)
      or
      (state <> 'disconnected' and access_token_secret_id is not null)
    ),
  unique (item_id, owner_subject)
);

create table private.plaid_accounts (
  account_id text primary key,
  item_id text not null,
  owner_subject text not null,
  display_name text not null,
  official_name text,
  mask text,
  account_type text not null,
  account_subtype text,
  iso_currency_code text not null,
  closed_at timestamptz,
  created_at timestamptz not null default statement_timestamp(),
  updated_at timestamptz not null default statement_timestamp(),
  constraint plaid_account_item_owner_fk
    foreign key (item_id, owner_subject)
    references private.plaid_items (item_id, owner_subject),
  constraint plaid_account_id_is_bounded
    check (length(account_id) between 1 and 256),
  constraint plaid_account_display_name_is_bounded
    check (length(display_name) between 1 and 200),
  constraint plaid_account_official_name_is_bounded
    check (official_name is null or length(official_name) between 1 and 300),
  constraint plaid_account_mask_is_bounded
    check (mask is null or length(mask) between 1 and 8),
  constraint plaid_account_type_is_known
    check (account_type in ('depository', 'credit', 'loan', 'investment', 'other')),
  constraint plaid_account_subtype_is_bounded
    check (account_subtype is null or length(account_subtype) between 1 and 100),
  constraint plaid_account_currency_is_iso
    check (iso_currency_code ~ '^[A-Z]{3}$'),
  unique (account_id, item_id, owner_subject)
);

revoke all on table private.plaid_items
  from public, anon, authenticated, service_role;
revoke all on table private.plaid_accounts
  from public, anon, authenticated, service_role;

create table public.plaid_transactions (
  transaction_id text primary key,
  owner_subject text not null,
  item_id text not null,
  account_id text not null,
  amount_minor bigint not null,
  iso_currency_code text not null,
  transaction_date date not null,
  authorized_date date,
  merchant_name text,
  source_name text not null,
  pending boolean not null,
  pending_transaction_id text,
  personal_finance_category_primary text,
  personal_finance_category_detailed text,
  source_revision bigint not null default 1,
  first_seen_at timestamptz not null,
  last_seen_at timestamptz not null,
  removed_at timestamptz,
  constraint plaid_transaction_account_owner_fk
    foreign key (account_id, item_id, owner_subject)
    references private.plaid_accounts (account_id, item_id, owner_subject),
  constraint plaid_transaction_id_is_bounded
    check (length(transaction_id) between 1 and 256),
  constraint plaid_transaction_currency_is_iso
    check (iso_currency_code ~ '^[A-Z]{3}$'),
  constraint plaid_transaction_merchant_is_bounded
    check (merchant_name is null or length(merchant_name) between 1 and 500),
  constraint plaid_transaction_source_name_is_bounded
    check (length(source_name) between 1 and 500),
  constraint plaid_transaction_pending_id_is_bounded
    check (
      pending_transaction_id is null
      or length(pending_transaction_id) between 1 and 256
    ),
  constraint plaid_transaction_primary_category_is_bounded
    check (
      personal_finance_category_primary is null
      or length(personal_finance_category_primary) between 1 and 100
    ),
  constraint plaid_transaction_detailed_category_is_bounded
    check (
      personal_finance_category_detailed is null
      or length(personal_finance_category_detailed) between 1 and 150
    ),
  constraint plaid_transaction_source_revision_is_positive
    check (source_revision > 0),
  constraint plaid_transaction_seen_order_is_valid
    check (last_seen_at >= first_seen_at)
);

create index plaid_transactions_owner_date_idx
  on public.plaid_transactions (owner_subject, transaction_date desc, transaction_id);

create index plaid_transactions_owner_active_idx
  on public.plaid_transactions (owner_subject, removed_at, pending, transaction_date desc);

alter table public.plaid_transactions enable row level security;
alter table public.plaid_transactions force row level security;

revoke all on table public.plaid_transactions
  from public, anon, authenticated, service_role;
grant select on table public.plaid_transactions to authenticated;

create policy "exact Firebase owner reads matching Plaid transaction facts"
  on public.plaid_transactions
  as permissive
  for select
  to authenticated
  using (owner_subject = public.pm0_active_owner_subject());

create or replace function public.pm1_store_plaid_item(
  p_item_id text,
  p_owner_subject text,
  p_environment text,
  p_access_token_secret_id uuid
)
returns boolean
language plpgsql
volatile
security definer
set search_path = pg_catalog
as $$
declare
  changed_rows integer;
begin
  if p_item_id is null
    or length(p_item_id) not between 1 and 256
    or p_environment not in ('sandbox', 'production')
    or p_access_token_secret_id is null
  then
    return false;
  end if;

  insert into private.plaid_items (
    item_id,
    owner_subject,
    environment,
    access_token_secret_id
  )
  select
    p_item_id,
    owner.subject,
    p_environment,
    secret.id
  from private.owner_authorizations as owner
  join vault.secrets as secret
    on secret.id = p_access_token_secret_id
  where owner.subject = p_owner_subject
    and owner.active
  on conflict (item_id) do nothing;

  get diagnostics changed_rows = row_count;
  if changed_rows = 1 then
    return true;
  end if;

  return exists (
    select 1
    from private.plaid_items as item
    join private.owner_authorizations as owner
      on owner.subject = item.owner_subject
    where item.item_id = p_item_id
      and item.owner_subject = p_owner_subject
      and item.environment = p_environment
      and item.access_token_secret_id = p_access_token_secret_id
      and item.state = 'active'
      and owner.active
  );
end;
$$;

create or replace function public.pm1_apply_plaid_sync_batch(
  p_owner_subject text,
  p_item_id text,
  p_expected_cursor text,
  p_next_cursor text,
  p_accounts jsonb,
  p_added jsonb,
  p_modified jsonb,
  p_removed jsonb,
  p_synced_at timestamptz
)
returns boolean
language plpgsql
volatile
security definer
set search_path = pg_catalog
as $$
declare
  current_cursor text;
begin
  if p_next_cursor is null
    or length(p_next_cursor) not between 1 and 256
    or (p_expected_cursor is not null and length(p_expected_cursor) not between 1 and 256)
    or p_synced_at is null
    or jsonb_typeof(p_accounts) <> 'array'
    or jsonb_typeof(p_added) <> 'array'
    or jsonb_typeof(p_modified) <> 'array'
    or jsonb_typeof(p_removed) <> 'array'
  then
    raise exception using
      errcode = '22023',
      message = 'invalid Plaid synchronization envelope';
  end if;

  select item.sync_cursor
  into current_cursor
  from private.plaid_items as item
  join private.owner_authorizations as owner
    on owner.subject = item.owner_subject
  where item.item_id = p_item_id
    and item.owner_subject = p_owner_subject
    and item.state = 'active'
    and owner.active
  for update of item;

  if not found or current_cursor is distinct from p_expected_cursor then
    return false;
  end if;

  if exists (
    select 1
    from jsonb_array_elements(p_accounts) as source(entry)
    where jsonb_typeof(entry) <> 'object'
      or not coalesce(length(entry ->> 'account_id') between 1 and 256, false)
      or not coalesce(length(entry ->> 'display_name') between 1 and 200, false)
      or coalesce(entry ->> 'account_type', '') not in (
        'depository', 'credit', 'loan', 'investment', 'other'
      )
      or coalesce(entry ->> 'iso_currency_code', '') !~ '^[A-Z]{3}$'
      or (
        entry ? 'official_name'
        and entry -> 'official_name' <> 'null'::jsonb
        and not coalesce(length(entry ->> 'official_name') between 1 and 300, false)
      )
      or (
        entry ? 'mask'
        and entry -> 'mask' <> 'null'::jsonb
        and not coalesce(length(entry ->> 'mask') between 1 and 8, false)
      )
      or (
        entry ? 'account_subtype'
        and entry -> 'account_subtype' <> 'null'::jsonb
        and not coalesce(length(entry ->> 'account_subtype') between 1 and 100, false)
      )
  ) then
    raise exception using
      errcode = '22023',
      message = 'invalid Plaid account batch';
  end if;

  if exists (
    select 1
    from jsonb_array_elements(p_accounts) as source(entry)
    group by entry ->> 'account_id'
    having count(*) > 1
  ) then
    raise exception using
      errcode = '22023',
      message = 'duplicate Plaid account in batch';
  end if;

  if exists (
    select 1
    from jsonb_array_elements(p_accounts) as source(entry)
    join private.plaid_accounts as existing
      on existing.account_id = entry ->> 'account_id'
    where existing.item_id <> p_item_id
      or existing.owner_subject <> p_owner_subject
  ) then
    raise exception using
      errcode = '23505',
      message = 'Plaid account ownership conflict';
  end if;

  insert into private.plaid_accounts as target (
    account_id,
    item_id,
    owner_subject,
    display_name,
    official_name,
    mask,
    account_type,
    account_subtype,
    iso_currency_code,
    updated_at
  )
  select
    entry ->> 'account_id',
    p_item_id,
    p_owner_subject,
    entry ->> 'display_name',
    nullif(entry ->> 'official_name', ''),
    nullif(entry ->> 'mask', ''),
    entry ->> 'account_type',
    nullif(entry ->> 'account_subtype', ''),
    entry ->> 'iso_currency_code',
    p_synced_at
  from jsonb_array_elements(p_accounts) as source(entry)
  on conflict (account_id) do update
  set
    display_name = excluded.display_name,
    official_name = excluded.official_name,
    mask = excluded.mask,
    account_type = excluded.account_type,
    account_subtype = excluded.account_subtype,
    iso_currency_code = excluded.iso_currency_code,
    closed_at = null,
    updated_at = excluded.updated_at;

  if exists (
    with entries as (
      select entry from jsonb_array_elements(p_added) as source(entry)
      union all
      select entry from jsonb_array_elements(p_modified) as source(entry)
    )
    select 1
    from entries
    where jsonb_typeof(entry) <> 'object'
      or not coalesce(length(entry ->> 'transaction_id') between 1 and 256, false)
      or not coalesce(length(entry ->> 'account_id') between 1 and 256, false)
      or coalesce(entry ->> 'amount_minor', '') !~ '^-?[0-9]{1,18}$'
      or coalesce(entry ->> 'iso_currency_code', '') !~ '^[A-Z]{3}$'
      or coalesce(entry ->> 'transaction_date', '') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
      or jsonb_typeof(entry -> 'pending') <> 'boolean'
      or not coalesce(length(entry ->> 'source_name') between 1 and 500, false)
      or (
        entry ? 'authorized_date'
        and entry -> 'authorized_date' <> 'null'::jsonb
        and coalesce(entry ->> 'authorized_date', '') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
      )
      or (
        entry ? 'merchant_name'
        and entry -> 'merchant_name' <> 'null'::jsonb
        and not coalesce(length(entry ->> 'merchant_name') between 1 and 500, false)
      )
      or (
        entry ? 'pending_transaction_id'
        and entry -> 'pending_transaction_id' <> 'null'::jsonb
        and not coalesce(length(entry ->> 'pending_transaction_id') between 1 and 256, false)
      )
      or (
        entry ? 'personal_finance_category_primary'
        and entry -> 'personal_finance_category_primary' <> 'null'::jsonb
        and not coalesce(
          length(entry ->> 'personal_finance_category_primary') between 1 and 100,
          false
        )
      )
      or (
        entry ? 'personal_finance_category_detailed'
        and entry -> 'personal_finance_category_detailed' <> 'null'::jsonb
        and not coalesce(
          length(entry ->> 'personal_finance_category_detailed') between 1 and 150,
          false
        )
      )
  ) then
    raise exception using
      errcode = '22023',
      message = 'invalid Plaid transaction batch';
  end if;

  if exists (
    with entries as (
      select entry from jsonb_array_elements(p_added) as source(entry)
      union all
      select entry from jsonb_array_elements(p_modified) as source(entry)
    )
    select 1
    from entries
    group by entry ->> 'transaction_id'
    having count(*) > 1
  ) then
    raise exception using
      errcode = '22023',
      message = 'duplicate Plaid transaction in batch';
  end if;

  if exists (
    with entries as (
      select entry from jsonb_array_elements(p_added) as source(entry)
      union all
      select entry from jsonb_array_elements(p_modified) as source(entry)
    )
    select 1
    from entries
    left join private.plaid_accounts as account
      on account.account_id = entry ->> 'account_id'
      and account.item_id = p_item_id
      and account.owner_subject = p_owner_subject
    where account.account_id is null
  ) then
    raise exception using
      errcode = '22023',
      message = 'Plaid transaction references an unknown account';
  end if;

  if exists (
    with entries as (
      select entry from jsonb_array_elements(p_added) as source(entry)
      union all
      select entry from jsonb_array_elements(p_modified) as source(entry)
    )
    select 1
    from entries
    join public.plaid_transactions as existing
      on existing.transaction_id = entry ->> 'transaction_id'
    where existing.item_id <> p_item_id
      or existing.owner_subject <> p_owner_subject
  ) then
    raise exception using
      errcode = '23505',
      message = 'Plaid transaction ownership conflict';
  end if;

  if exists (
    select 1
    from jsonb_array_elements(p_removed) as source(entry)
    where jsonb_typeof(entry) <> 'string'
      or not coalesce(length(entry #>> '{}') between 1 and 256, false)
  ) then
    raise exception using
      errcode = '22023',
      message = 'invalid Plaid removal batch';
  end if;

  insert into public.plaid_transactions as target (
    transaction_id,
    owner_subject,
    item_id,
    account_id,
    amount_minor,
    iso_currency_code,
    transaction_date,
    authorized_date,
    merchant_name,
    source_name,
    pending,
    pending_transaction_id,
    personal_finance_category_primary,
    personal_finance_category_detailed,
    first_seen_at,
    last_seen_at,
    removed_at
  )
  select
    entry ->> 'transaction_id',
    p_owner_subject,
    p_item_id,
    entry ->> 'account_id',
    (entry ->> 'amount_minor')::bigint,
    entry ->> 'iso_currency_code',
    (entry ->> 'transaction_date')::date,
    nullif(entry ->> 'authorized_date', '')::date,
    nullif(entry ->> 'merchant_name', ''),
    entry ->> 'source_name',
    (entry ->> 'pending')::boolean,
    nullif(entry ->> 'pending_transaction_id', ''),
    nullif(entry ->> 'personal_finance_category_primary', ''),
    nullif(entry ->> 'personal_finance_category_detailed', ''),
    p_synced_at,
    p_synced_at,
    null
  from (
    select entry from jsonb_array_elements(p_added) as source(entry)
    union all
    select entry from jsonb_array_elements(p_modified) as source(entry)
  ) as transaction_batch
  on conflict (transaction_id) do update
  set
    account_id = excluded.account_id,
    amount_minor = excluded.amount_minor,
    iso_currency_code = excluded.iso_currency_code,
    transaction_date = excluded.transaction_date,
    authorized_date = excluded.authorized_date,
    merchant_name = excluded.merchant_name,
    source_name = excluded.source_name,
    pending = excluded.pending,
    pending_transaction_id = excluded.pending_transaction_id,
    personal_finance_category_primary = excluded.personal_finance_category_primary,
    personal_finance_category_detailed = excluded.personal_finance_category_detailed,
    source_revision = target.source_revision + 1,
    last_seen_at = excluded.last_seen_at,
    removed_at = null;

  update public.plaid_transactions as transaction
  set
    source_revision = transaction.source_revision + 1,
    last_seen_at = p_synced_at,
    removed_at = p_synced_at
  where transaction.item_id = p_item_id
    and transaction.owner_subject = p_owner_subject
    and transaction.transaction_id in (
      select jsonb_array_elements_text(p_removed)
    )
    and transaction.removed_at is null;

  update private.plaid_items as item
  set
    sync_cursor = p_next_cursor,
    last_sync_status = 'ready',
    last_successful_sync_at = p_synced_at,
    updated_at = p_synced_at
  where item.item_id = p_item_id
    and item.owner_subject = p_owner_subject;

  return true;
end;
$$;

revoke all on function public.pm1_store_plaid_item(text, text, text, uuid)
  from public, anon, authenticated;
revoke all on function public.pm1_apply_plaid_sync_batch(
  text, text, text, text, jsonb, jsonb, jsonb, jsonb, timestamptz
) from public, anon, authenticated;

grant execute on function public.pm1_store_plaid_item(text, text, text, uuid)
  to service_role;
grant execute on function public.pm1_apply_plaid_sync_batch(
  text, text, text, text, jsonb, jsonb, jsonb, jsonb, timestamptz
) to service_role;

comment on table private.plaid_items is
  'Owner-bound Plaid Item synchronization state. Stores only a Vault secret UUID, never access-token plaintext.';
comment on table private.plaid_accounts is
  'Private Plaid account facts used to validate transaction ownership and future Actual mappings.';
comment on table public.plaid_transactions is
  'Owner-readable Plaid source facts with forced RLS and soft removal history.';
comment on function public.pm1_apply_plaid_sync_batch(
  text, text, text, text, jsonb, jsonb, jsonb, jsonb, timestamptz
) is
  'Service-only atomic application of one complete Plaid transactions/sync batch and its final cursor.';
