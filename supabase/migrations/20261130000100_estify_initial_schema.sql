-- Estify greenfield initial schema. Apply only to an empty local database.
-- Business transaction functions and authorization policies are intentionally
-- deferred to E4.2/E4.3. RLS is enabled and client privileges are revoked here.

begin;

create extension if not exists pgcrypto with schema extensions;
create extension if not exists btree_gist with schema extensions;

create schema if not exists private;
revoke all on schema private from public, anon, authenticated, service_role;
revoke all on schema public from public;
grant usage on schema public to anon, authenticated, service_role;

create type public.organization_role as enum ('owner', 'admin', 'staff');
create type public.membership_status as enum ('active', 'suspended', 'removed');
create type public.staff_employment_status as enum ('active', 'inactive');
create type public.staff_permission_profile as enum ('property_manager', 'maintenance', 'leasing', 'finance', 'read_only');
create type public.property_type as enum ('residential', 'commercial', 'mixed_use');
create type public.tenant_status as enum ('prospect', 'active', 'former', 'archived');
create type public.invitation_status as enum ('pending', 'redeemed', 'expired', 'revoked');
create type public.organization_invitation_purpose as enum ('member', 'bootstrap_owner');
create type public.lease_status as enum ('draft', 'scheduled', 'active', 'ended', 'terminated', 'void');
create type public.lease_tenant_role as enum ('tenant', 'co_tenant', 'guarantor');
create type public.invoice_schedule_status as enum ('active', 'cancelled');
create type public.invoice_lifecycle as enum ('draft', 'issued', 'void');
create type public.payment_lifecycle as enum ('pending', 'succeeded', 'failed');
create type public.payment_method as enum ('manual_bank_transfer', 'manual_cash', 'manual_card', 'provider');
create type public.refund_lifecycle as enum ('pending', 'succeeded', 'failed');
create type public.maintenance_status as enum ('open', 'in_progress', 'resolved', 'closed');
create type public.maintenance_priority as enum ('low', 'medium', 'high', 'urgent');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  avatar_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(btrim(name)) > 0),
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  archived_at timestamptz,
  unique (id)
);

create table public.organization_memberships (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  user_id uuid not null references auth.users(id) on delete restrict,
  role public.organization_role not null,
  status public.membership_status not null default 'active',
  joined_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organization_id, user_id),
  unique (organization_id, id),
  unique (organization_id, id, role)
);

create table public.membership_events (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  membership_id uuid not null,
  actor_membership_id uuid,
  event_type text not null check (event_type in ('created', 'role_changed', 'suspended', 'reactivated', 'removed')),
  previous_role public.organization_role,
  new_role public.organization_role,
  previous_status public.membership_status,
  new_status public.membership_status,
  reason text,
  request_id text,
  occurred_at timestamptz not null default now(),
  unique (organization_id, id),
  foreign key (organization_id, membership_id)
    references public.organization_memberships(organization_id, id) on delete restrict,
  foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id) on delete restrict
);

create table public.properties (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  name text not null check (length(btrim(name)) > 0),
  address text not null check (length(btrim(address)) > 0),
  image_url text,
  property_type public.property_type not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  archived_at timestamptz,
  unique (organization_id, id)
);

create table public.units (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  property_id uuid not null,
  unit_code text not null check (length(btrim(unit_code)) > 0),
  description text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  archived_at timestamptz,
  unique (organization_id, id),
  unique (organization_id, property_id, id),
  unique (organization_id, property_id, unit_code),
  foreign key (organization_id, property_id)
    references public.properties(organization_id, id) on delete restrict
);

create table public.staff_profiles (
  organization_id uuid not null,
  membership_id uuid not null,
  membership_role public.organization_role not null default 'staff' check (membership_role = 'staff'),
  employment_status public.staff_employment_status not null default 'active',
  job_title text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (organization_id, membership_id),
  constraint staff_profiles_staff_membership_fkey
    foreign key (organization_id, membership_id, membership_role)
    references public.organization_memberships(organization_id, id, role) on delete restrict
);

comment on column public.staff_profiles.membership_role is
  'Integrity discriminator fixed to staff; composite FK prevents owner/admin staff profiles and assignments.';

create table public.property_staff_assignments (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  property_id uuid not null,
  membership_id uuid not null,
  permission_profile public.staff_permission_profile not null,
  starts_at timestamptz not null default now(),
  ends_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_at is null or ends_at > starts_at),
  unique (organization_id, property_id, id),
  foreign key (organization_id, property_id)
    references public.properties(organization_id, id) on delete restrict,
  foreign key (organization_id, membership_id)
    references public.staff_profiles(organization_id, membership_id) on delete restrict
);

create table public.tenants (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  auth_user_id uuid references auth.users(id) on delete set null,
  full_name text not null check (length(btrim(full_name)) > 0),
  normalized_email text,
  phone text,
  status public.tenant_status not null default 'prospect',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  archived_at timestamptz,
  anonymized_at timestamptz,
  check (normalized_email is null or (length(btrim(normalized_email)) > 0 and normalized_email = lower(btrim(normalized_email)))),
  unique (organization_id, id)
);

create table public.organization_invitations (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  target_email text not null check (length(btrim(target_email)) > 0 and target_email = lower(btrim(target_email))),
  target_role public.organization_role not null,
  purpose public.organization_invitation_purpose not null default 'member',
  token_digest text not null unique check (length(token_digest) >= 32),
  status public.invitation_status not null default 'pending',
  expires_at timestamptz not null,
  created_by_membership_id uuid,
  bootstrap_user_id uuid references auth.users(id) on delete restrict,
  redeemed_by uuid references auth.users(id) on delete restrict,
  redeemed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (
    (purpose = 'member' and target_role in ('admin', 'staff') and created_by_membership_id is not null and bootstrap_user_id is null)
    or
    (purpose = 'bootstrap_owner' and target_role = 'owner' and created_by_membership_id is null and bootstrap_user_id is not null)
  ),
  check (
    (status = 'redeemed' and redeemed_at is not null and redeemed_by is not null)
    or (status <> 'redeemed' and redeemed_at is null and redeemed_by is null)
  ),
  unique (organization_id, id),
  foreign key (organization_id, created_by_membership_id)
    references public.organization_memberships(organization_id, id) on delete restrict
);

create table public.tenant_invitations (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  tenant_id uuid not null,
  property_id uuid not null,
  target_email text not null check (length(btrim(target_email)) > 0 and target_email = lower(btrim(target_email))),
  token_digest text not null unique check (length(token_digest) >= 32),
  status public.invitation_status not null default 'pending',
  expires_at timestamptz not null,
  created_by_membership_id uuid not null,
  redeemed_by uuid references auth.users(id) on delete set null,
  redeemed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (
    (status = 'redeemed' and redeemed_at is not null and redeemed_by is not null)
    or (status <> 'redeemed' and redeemed_at is null and redeemed_by is null)
  ),
  foreign key (organization_id, tenant_id)
    references public.tenants(organization_id, id) on delete restrict,
  foreign key (organization_id, property_id)
    references public.properties(organization_id, id) on delete restrict,
  foreign key (organization_id, created_by_membership_id)
    references public.organization_memberships(organization_id, id) on delete restrict
);

create table public.leases (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  unit_id uuid not null,
  start_date date not null,
  end_date date,
  terminated_on date,
  status public.lease_status not null default 'draft',
  rent_minor bigint not null check (rent_minor > 0),
  currency text not null default 'NGN' check (currency = 'NGN'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  archived_at timestamptz,
  check (end_date is null or end_date > start_date),
  check (
    (status = 'terminated' and terminated_on > start_date and (end_date is null or terminated_on < end_date))
    or (status <> 'terminated' and terminated_on is null)
  ),
  check (status <> 'ended' or end_date is not null),
  unique (organization_id, id),
  foreign key (organization_id, unit_id)
    references public.units(organization_id, id) on delete restrict,
  exclude using gist (
    organization_id with =,
    unit_id with =,
    daterange(start_date, case when status = 'terminated' then terminated_on else end_date end, '[)') with &&
  ) where (status in ('scheduled', 'active', 'ended', 'terminated'))
);

create table public.lease_tenants (
  organization_id uuid not null,
  lease_id uuid not null,
  tenant_id uuid not null,
  tenant_role public.lease_tenant_role not null default 'tenant',
  is_primary boolean not null default false,
  occupancy_start_date date not null,
  occupancy_end_date date,
  created_at timestamptz not null default now(),
  primary key (organization_id, lease_id, tenant_id),
  check (occupancy_end_date is null or occupancy_end_date > occupancy_start_date),
  foreign key (organization_id, lease_id)
    references public.leases(organization_id, id) on delete restrict,
  foreign key (organization_id, tenant_id)
    references public.tenants(organization_id, id) on delete restrict,
  exclude using gist (
    organization_id with =,
    lease_id with =,
    daterange(occupancy_start_date, occupancy_end_date, '[)') with &&
  ) where (is_primary)
);

create table public.lease_events (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  lease_id uuid not null,
  event_type text not null check (event_type in ('created', 'scheduled', 'activated', 'ended', 'terminated', 'voided', 'tenant_changed', 'terms_amended')),
  previous_status public.lease_status,
  new_status public.lease_status,
  terms_snapshot jsonb not null default '{}'::jsonb,
  actor_membership_id uuid,
  actor_tenant_id uuid,
  occurred_at timestamptz not null default now(),
  reason text,
  request_id text,
  check (actor_membership_id is null or actor_tenant_id is null),
  unique (organization_id, id),
  foreign key (organization_id, lease_id)
    references public.leases(organization_id, id) on delete restrict,
  foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id) on delete restrict,
  foreign key (organization_id, actor_tenant_id)
    references public.tenants(organization_id, id) on delete restrict
);

create table public.recurring_invoice_schedules (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  lease_id uuid not null,
  cadence text not null default 'monthly' check (cadence = 'monthly'),
  anchor_day smallint not null check (anchor_day between 1 and 31),
  next_period_start date not null,
  due_days_offset integer not null default 0 check (due_days_offset >= 0),
  status public.invoice_schedule_status not null default 'active',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organization_id, id),
  unique (organization_id, id, lease_id),
  foreign key (organization_id, lease_id)
    references public.leases(organization_id, id) on delete restrict
);

create table public.invoices (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  lease_id uuid not null,
  schedule_id uuid,
  period_start date not null,
  period_end date not null,
  issued_on date not null,
  due_on date not null,
  amount_minor bigint not null check (amount_minor > 0),
  currency text not null default 'NGN' check (currency = 'NGN'),
  lifecycle_state public.invoice_lifecycle not null default 'draft',
  created_by_membership_id uuid,
  idempotency_key text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  voided_at timestamptz,
  check (period_start < period_end),
  check (due_on >= issued_on),
  check ((lifecycle_state = 'void') = (voided_at is not null)),
  unique (organization_id, id),
  unique (organization_id, schedule_id, period_start),
  unique (organization_id, idempotency_key),
  foreign key (organization_id, lease_id)
    references public.leases(organization_id, id) on delete restrict,
  foreign key (organization_id, schedule_id, lease_id)
    references public.recurring_invoice_schedules(organization_id, id, lease_id) on delete restrict,
  foreign key (organization_id, created_by_membership_id)
    references public.organization_memberships(organization_id, id) on delete restrict,
  exclude using gist (
    organization_id with =,
    lease_id with =,
    daterange(period_start, period_end, '[)') with &&
  ) where (lifecycle_state in ('draft', 'issued'))
);

-- Void invoices remain historical rows but release the exact-period key.
create unique index invoices_nonvoid_exact_period_key
  on public.invoices (organization_id, lease_id, period_start, period_end)
  where (lifecycle_state <> 'void');

create table public.payments (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  amount_minor bigint not null check (amount_minor > 0),
  currency text not null default 'NGN' check (currency = 'NGN'),
  method public.payment_method not null,
  provider text,
  lifecycle_state public.payment_lifecycle not null default 'pending',
  provider_reference text,
  actor_membership_id uuid,
  idempotency_key text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  succeeded_at timestamptz,
  unique (organization_id, id),
  unique (organization_id, idempotency_key),
  foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id) on delete restrict,
  check ((provider is null) = (provider_reference is null)),
  check ((method = 'provider') = (provider is not null)),
  check ((lifecycle_state = 'succeeded') = (succeeded_at is not null))
);

create table public.payment_allocations (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  payment_id uuid not null,
  invoice_id uuid not null,
  amount_minor bigint not null check (amount_minor > 0),
  idempotency_key text not null,
  created_at timestamptz not null default now(),
  unique (organization_id, id),
  unique (organization_id, id, payment_id),
  unique (organization_id, idempotency_key),
  foreign key (organization_id, payment_id)
    references public.payments(organization_id, id) on delete restrict,
  foreign key (organization_id, invoice_id)
    references public.invoices(organization_id, id) on delete restrict
);

create table public.payment_refunds (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  payment_id uuid not null,
  amount_minor bigint not null check (amount_minor > 0),
  unallocated_amount_minor bigint not null default 0 check (unallocated_amount_minor >= 0),
  currency text not null default 'NGN' check (currency = 'NGN'),
  idempotency_key text not null,
  lifecycle_state public.refund_lifecycle not null default 'pending',
  provider_reference text,
  actor_membership_id uuid,
  reason text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  completed_at timestamptz,
  check ((lifecycle_state = 'pending') = (completed_at is null)),
  check (unallocated_amount_minor <= amount_minor),
  unique (organization_id, id),
  unique (organization_id, id, payment_id),
  unique (organization_id, idempotency_key),
  foreign key (organization_id, payment_id)
    references public.payments(organization_id, id) on delete restrict,
  foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id) on delete restrict
);

create table public.refund_allocations (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  payment_id uuid not null,
  refund_id uuid not null,
  payment_allocation_id uuid not null,
  amount_minor bigint not null check (amount_minor > 0),
  created_at timestamptz not null default now(),
  unique (organization_id, id),
  unique (organization_id, refund_id, payment_allocation_id),
  foreign key (organization_id, payment_id, refund_id)
    references public.payment_refunds(organization_id, payment_id, id) on delete restrict,
  foreign key (organization_id, payment_allocation_id, payment_id)
    references public.payment_allocations(organization_id, id, payment_id) on delete restrict
);

create table public.financial_events (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  invoice_id uuid,
  payment_id uuid,
  payment_allocation_id uuid,
  refund_id uuid,
  event_type text not null,
  amount_minor bigint check (amount_minor is null or amount_minor > 0),
  currency text not null default 'NGN' check (currency = 'NGN'),
  actor_membership_id uuid,
  occurred_at timestamptz not null default now(),
  operation_id text not null,
  event_sequence integer not null check (event_sequence >= 0),
  metadata jsonb not null default '{}'::jsonb,
  check (num_nonnulls(invoice_id, payment_id, payment_allocation_id, refund_id) = 1),
  unique (organization_id, id),
  unique (organization_id, operation_id, event_sequence),
  foreign key (organization_id, invoice_id)
    references public.invoices(organization_id, id) on delete restrict,
  foreign key (organization_id, payment_id)
    references public.payments(organization_id, id) on delete restrict,
  foreign key (organization_id, payment_allocation_id)
    references public.payment_allocations(organization_id, id) on delete restrict,
  foreign key (organization_id, refund_id)
    references public.payment_refunds(organization_id, id) on delete restrict,
  foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id) on delete restrict
);

create table public.payment_provider_events (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  payment_id uuid not null,
  provider text not null,
  provider_event_id text not null,
  event_type text not null,
  payload_digest text not null,
  processing_status text not null default 'received' check (processing_status in ('received', 'processed', 'rejected', 'failed')),
  received_at timestamptz not null default now(),
  processed_at timestamptz,
  outcome jsonb,
  unique (provider, provider_event_id),
  unique (organization_id, id),
  foreign key (organization_id, payment_id)
    references public.payments(organization_id, id) on delete restrict
);

create table public.maintenance_requests (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  property_id uuid not null,
  unit_id uuid,
  created_by_membership_id uuid,
  created_by_tenant_id uuid,
  assigned_assignment_id uuid,
  title text not null check (length(btrim(title)) > 0),
  description text not null check (length(btrim(description)) > 0),
  status public.maintenance_status not null default 'open',
  priority public.maintenance_priority not null default 'medium',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  archived_at timestamptz,
  check (num_nonnulls(created_by_membership_id, created_by_tenant_id) = 1),
  unique (organization_id, id),
  foreign key (organization_id, property_id)
    references public.properties(organization_id, id) on delete restrict,
  foreign key (organization_id, property_id, unit_id)
    references public.units(organization_id, property_id, id) on delete restrict,
  foreign key (organization_id, created_by_membership_id)
    references public.organization_memberships(organization_id, id) on delete restrict,
  foreign key (organization_id, created_by_tenant_id)
    references public.tenants(organization_id, id) on delete restrict,
  foreign key (organization_id, property_id, assigned_assignment_id)
    references public.property_staff_assignments(organization_id, property_id, id) on delete restrict
);

create table public.maintenance_events (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  request_id uuid not null,
  from_status public.maintenance_status,
  to_status public.maintenance_status,
  actor_membership_id uuid,
  actor_tenant_id uuid,
  detail text,
  occurred_at timestamptz not null default now(),
  check (actor_membership_id is null or actor_tenant_id is null),
  unique (organization_id, id),
  foreign key (organization_id, request_id)
    references public.maintenance_requests(organization_id, id) on delete restrict,
  foreign key (organization_id, actor_membership_id)
    references public.organization_memberships(organization_id, id) on delete restrict,
  foreign key (organization_id, actor_tenant_id)
    references public.tenants(organization_id, id) on delete restrict
);

create table public.conversations (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  created_by_membership_id uuid,
  created_by_tenant_id uuid,
  created_at timestamptz not null default now(),
  archived_at timestamptz,
  check (num_nonnulls(created_by_membership_id, created_by_tenant_id) = 1),
  unique (organization_id, id),
  foreign key (organization_id, created_by_membership_id)
    references public.organization_memberships(organization_id, id) on delete restrict,
  foreign key (organization_id, created_by_tenant_id)
    references public.tenants(organization_id, id) on delete restrict
);

create table public.conversation_participants (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  conversation_id uuid not null,
  membership_id uuid,
  tenant_id uuid,
  joined_at timestamptz not null default now(),
  left_at timestamptz,
  last_read_at timestamptz,
  check (num_nonnulls(membership_id, tenant_id) = 1),
  check (left_at is null or left_at > joined_at),
  unique (organization_id, id),
  unique (organization_id, conversation_id, id),
  foreign key (organization_id, conversation_id)
    references public.conversations(organization_id, id) on delete restrict,
  foreign key (organization_id, membership_id)
    references public.organization_memberships(organization_id, id) on delete restrict,
  foreign key (organization_id, tenant_id)
    references public.tenants(organization_id, id) on delete restrict
);

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  conversation_id uuid not null,
  sender_participant_id uuid not null,
  body text not null check (length(btrim(body)) > 0),
  idempotency_key text,
  created_at timestamptz not null default now(),
  edited_at timestamptz,
  deleted_at timestamptz,
  unique (organization_id, id),
  foreign key (organization_id, conversation_id)
    references public.conversations(organization_id, id) on delete restrict,
  foreign key (organization_id, conversation_id, sender_participant_id)
    references public.conversation_participants(organization_id, conversation_id, id) on delete restrict
);

create table public.audit_events (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  actor_user_id uuid references auth.users(id) on delete restrict,
  action text not null,
  entity_kind text not null,
  entity_id uuid,
  occurred_at timestamptz not null default now(),
  request_id text,
  data jsonb not null default '{}'::jsonb
);

create unique index organization_invitations_pending_email_uq
  on public.organization_invitations (organization_id, target_email) where (status = 'pending');
create unique index organization_invitations_single_bootstrap_uq
  on public.organization_invitations (organization_id)
  where (purpose = 'bootstrap_owner' and status = 'pending');
create unique index tenant_invitations_pending_email_uq
  on public.tenant_invitations (organization_id, target_email) where (status = 'pending');
create unique index tenants_linked_auth_user_uq
  on public.tenants (organization_id, auth_user_id) where (auth_user_id is not null);
create unique index property_staff_assignments_active_profile_uq
  on public.property_staff_assignments (organization_id, property_id, membership_id) where (ends_at is null);
create unique index recurring_invoice_schedules_active_lease_uq
  on public.recurring_invoice_schedules (organization_id, lease_id) where (status = 'active');
create unique index payments_provider_reference_uq
  on public.payments (provider, provider_reference) where (provider_reference is not null);
create unique index conversation_participants_membership_uq
  on public.conversation_participants (organization_id, conversation_id, membership_id) where (membership_id is not null);
create unique index conversation_participants_tenant_uq
  on public.conversation_participants (organization_id, conversation_id, tenant_id) where (tenant_id is not null);
create unique index messages_idempotency_uq
  on public.messages (organization_id, idempotency_key) where (idempotency_key is not null);

-- Index FK columns and common organization-scoped lookup paths.
create index organization_memberships_user_status_idx on public.organization_memberships (user_id, status, organization_id);
create index organization_memberships_org_role_status_idx on public.organization_memberships (organization_id, role, status);
create index membership_events_membership_time_idx on public.membership_events (organization_id, membership_id, occurred_at desc);
create index membership_events_actor_idx on public.membership_events (organization_id, actor_membership_id) where (actor_membership_id is not null);
create index organizations_created_by_idx on public.organizations (created_by) where (created_by is not null);
create index properties_org_created_idx on public.properties (organization_id, created_at desc);
create index units_property_idx on public.units (organization_id, property_id);
create index staff_assignments_membership_idx on public.property_staff_assignments (organization_id, membership_id, ends_at);
create index staff_assignments_membership_fk_idx on public.property_staff_assignments (organization_id, membership_id);
create index tenants_org_email_idx on public.tenants (organization_id, normalized_email);
create index organization_invitations_creator_idx on public.organization_invitations (organization_id, created_by_membership_id);
create index organization_invitations_bootstrap_user_idx on public.organization_invitations (bootstrap_user_id) where (bootstrap_user_id is not null);
create index organization_invitations_redeemer_idx on public.organization_invitations (redeemed_by) where (redeemed_by is not null);
create index tenant_invitations_tenant_idx on public.tenant_invitations (organization_id, tenant_id, status);
create index tenant_invitations_property_idx on public.tenant_invitations (organization_id, property_id, status);
create index tenant_invitations_creator_idx on public.tenant_invitations (organization_id, created_by_membership_id);
create index tenant_invitations_redeemer_idx on public.tenant_invitations (redeemed_by) where (redeemed_by is not null);
create index leases_unit_dates_idx on public.leases (organization_id, unit_id, start_date desc);
create index lease_tenants_tenant_idx on public.lease_tenants (organization_id, tenant_id, lease_id);
create index lease_events_lease_time_idx on public.lease_events (organization_id, lease_id, occurred_at desc);
create index lease_events_actor_membership_idx on public.lease_events (organization_id, actor_membership_id) where (actor_membership_id is not null);
create index lease_events_actor_tenant_idx on public.lease_events (organization_id, actor_tenant_id) where (actor_tenant_id is not null);
create index recurring_invoice_schedules_lease_idx on public.recurring_invoice_schedules (organization_id, lease_id, status);
create index invoices_lease_period_idx on public.invoices (organization_id, lease_id, period_start desc);
create index invoices_due_idx on public.invoices (organization_id, due_on, lifecycle_state);
create index invoices_schedule_idx on public.invoices (organization_id, schedule_id, period_start);
create index invoices_schedule_lease_fk_idx on public.invoices (organization_id, schedule_id, lease_id) where (schedule_id is not null);
create index invoices_creator_idx on public.invoices (organization_id, created_by_membership_id) where (created_by_membership_id is not null);
create index payments_org_created_idx on public.payments (organization_id, created_at desc);
create index payments_actor_idx on public.payments (organization_id, actor_membership_id) where (actor_membership_id is not null);
create index payment_allocations_payment_idx on public.payment_allocations (organization_id, payment_id);
create index payment_allocations_invoice_idx on public.payment_allocations (organization_id, invoice_id);
create index payment_refunds_payment_idx on public.payment_refunds (organization_id, payment_id, created_at desc);
create unique index payment_refunds_provider_reference_uq on public.payment_refunds (organization_id, provider_reference) where (provider_reference is not null);
create index payment_refunds_actor_idx on public.payment_refunds (organization_id, actor_membership_id) where (actor_membership_id is not null);
create index refund_allocations_allocation_idx on public.refund_allocations (organization_id, payment_allocation_id);
create index refund_allocations_refund_fk_idx on public.refund_allocations (organization_id, payment_id, refund_id);
create index refund_allocations_payment_allocation_fk_idx on public.refund_allocations (organization_id, payment_allocation_id, payment_id);
create index financial_events_org_time_idx on public.financial_events (organization_id, occurred_at desc);
create index financial_events_actor_idx on public.financial_events (organization_id, actor_membership_id) where (actor_membership_id is not null);
create index financial_events_invoice_idx on public.financial_events (organization_id, invoice_id) where (invoice_id is not null);
create index financial_events_payment_idx on public.financial_events (organization_id, payment_id) where (payment_id is not null);
create index financial_events_allocation_idx on public.financial_events (organization_id, payment_allocation_id) where (payment_allocation_id is not null);
create index financial_events_refund_idx on public.financial_events (organization_id, refund_id) where (refund_id is not null);
create index provider_events_payment_idx on public.payment_provider_events (organization_id, payment_id, received_at desc);
create index maintenance_requests_property_status_idx on public.maintenance_requests (organization_id, property_id, status, created_at desc);
create index maintenance_requests_unit_idx on public.maintenance_requests (organization_id, property_id, unit_id) where (unit_id is not null);
create index maintenance_requests_assignee_idx on public.maintenance_requests (organization_id, property_id, assigned_assignment_id) where (assigned_assignment_id is not null);
create index maintenance_requests_creator_membership_idx on public.maintenance_requests (organization_id, created_by_membership_id) where (created_by_membership_id is not null);
create index maintenance_requests_creator_tenant_idx on public.maintenance_requests (organization_id, created_by_tenant_id) where (created_by_tenant_id is not null);
create index maintenance_events_request_time_idx on public.maintenance_events (organization_id, request_id, occurred_at desc);
create index maintenance_events_actor_membership_idx on public.maintenance_events (organization_id, actor_membership_id) where (actor_membership_id is not null);
create index maintenance_events_actor_tenant_idx on public.maintenance_events (organization_id, actor_tenant_id) where (actor_tenant_id is not null);
create index conversations_org_created_idx on public.conversations (organization_id, created_at desc);
create index conversations_creator_membership_idx on public.conversations (organization_id, created_by_membership_id) where (created_by_membership_id is not null);
create index conversations_creator_tenant_idx on public.conversations (organization_id, created_by_tenant_id) where (created_by_tenant_id is not null);
create index conversation_participants_membership_idx on public.conversation_participants (organization_id, membership_id) where (membership_id is not null);
create index conversation_participants_tenant_idx on public.conversation_participants (organization_id, tenant_id) where (tenant_id is not null);
create index messages_conversation_time_idx on public.messages (organization_id, conversation_id, created_at desc);
create index messages_sender_idx on public.messages (organization_id, conversation_id, sender_participant_id);
create index audit_events_org_time_idx on public.audit_events (organization_id, occurred_at desc);
create index audit_events_actor_idx on public.audit_events (actor_user_id) where (actor_user_id is not null);
create index audit_events_entity_idx on public.audit_events (organization_id, entity_kind, entity_id) where (entity_id is not null);

create function private.reject_event_mutation()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception using errcode = '55000', message = 'append-only event rows cannot be updated or deleted';
end;
$$;

revoke all on function private.reject_event_mutation() from public, anon, authenticated, service_role;

create trigger membership_events_append_only before update or delete on public.membership_events
  for each row execute function private.reject_event_mutation();
create trigger lease_events_append_only before update or delete on public.lease_events
  for each row execute function private.reject_event_mutation();
create trigger financial_events_append_only before update or delete on public.financial_events
  for each row execute function private.reject_event_mutation();
create trigger maintenance_events_append_only before update or delete on public.maintenance_events
  for each row execute function private.reject_event_mutation();
create trigger audit_events_append_only before update or delete on public.audit_events
  for each row execute function private.reject_event_mutation();

-- RLS is enabled now; policies and client grants are intentionally added later.
do $$
declare
  table_name text;
begin
  foreach table_name in array array[
    'profiles', 'organizations', 'organization_memberships', 'membership_events',
    'properties', 'units', 'staff_profiles', 'property_staff_assignments', 'tenants',
    'organization_invitations', 'tenant_invitations', 'leases', 'lease_tenants', 'lease_events',
    'recurring_invoice_schedules', 'invoices', 'payments', 'payment_allocations', 'payment_refunds',
    'refund_allocations', 'financial_events', 'payment_provider_events', 'maintenance_requests',
    'maintenance_events', 'conversations', 'conversation_participants', 'messages', 'audit_events'
  ] loop
    execute format('alter table public.%I enable row level security', table_name);
  end loop;
end;
$$;

revoke all privileges on all tables in schema public from public, anon, authenticated, service_role;
revoke all privileges on all sequences in schema public from public, anon, authenticated, service_role;
revoke all privileges on all functions in schema private from public, anon, authenticated, service_role;
revoke usage on type
  public.organization_role,
  public.membership_status,
  public.staff_employment_status,
  public.staff_permission_profile,
  public.property_type,
  public.tenant_status,
  public.invitation_status,
  public.organization_invitation_purpose,
  public.lease_status,
  public.lease_tenant_role,
  public.invoice_schedule_status,
  public.invoice_lifecycle,
  public.payment_lifecycle,
  public.payment_method,
  public.refund_lifecycle,
  public.maintenance_status,
  public.maintenance_priority
from public, anon, authenticated;

-- Supabase migrations run as postgres. Future objects remain closed to browser roles.
alter default privileges for role postgres in schema public
  revoke all on tables from public, anon, authenticated, service_role;
alter default privileges for role postgres in schema public
  revoke all on sequences from public, anon, authenticated, service_role;
alter default privileges for role postgres
  revoke execute on functions from public, anon, authenticated, service_role;
alter default privileges for role postgres in schema public
  revoke execute on functions from public, anon, authenticated, service_role;
alter default privileges for role postgres in schema public
  revoke usage on types from public, anon, authenticated;
alter default privileges for role postgres in schema private
  revoke all on tables from public, anon, authenticated, service_role;
alter default privileges for role postgres in schema private
  revoke all on sequences from public, anon, authenticated, service_role;
alter default privileges for role postgres in schema private
  revoke execute on functions from public, anon, authenticated, service_role;
alter default privileges for role postgres in schema private
  revoke usage on types from public, anon, authenticated, service_role;

commit;
