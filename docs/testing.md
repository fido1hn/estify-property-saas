# Testing

## Current State

The repository currently has no visible test script or test configuration in `package.json`.

The immediate verification command is:

```bash
pnpm build
```

This validates the production frontend build but does not cover database authorization or business workflows.

## Recommended Test Layers

## 1. Unit and Component Tests

Use Vitest and React Testing Library when test tooling is added.

Start with:

- User-role mapping
- Route guard behavior
- Loading and error states
- Form validation
- Currency formatting
- Maintenance status transition rules
- Invoice status transition rules

## 2. Supabase Integration Tests

Run against a disposable local Supabase database.

Test:

- Migration application
- Seed script behavior
- Profile and role creation
- Organization ownership
- Property and unit CRUD
- Tenant invite redemption
- Staff invite redemption
- Maintenance create/update/delete
- Invoice and payment operations

## 3. RLS Authorization Tests

Test the same operations under separate authenticated users.

Cover:

- Owner allowed within their organization
- Admin allowed within their organization
- Staff allowed for assigned work
- Tenant allowed for owned/occupied records
- Cross-organization denial
- Anonymous denial
- Missing profile/role denial

RLS tests are a release blocker for organization-scoped features.

## 4. Edge Function Tests

Test:

- Valid pending invite
- Expired invite
- Redeemed invite
- Revoked invite
- Invalid code
- Missing authenticated user
- Replay/redeem attempt
- Partial database failure

## 5. End-to-End Tests

Add Playwright or another browser runner for critical journeys:

1. Owner signup and organization setup
2. Property and unit creation
3. Tenant invite redemption
4. Tenant maintenance submission
5. Staff status update
6. Invoice visibility
7. Sign out and protected-route behavior

## CI Expectations

A baseline pull-request workflow should:

1. Install with pnpm
2. Run formatting or lint checks if configured
3. Run TypeScript or build validation
4. Start or connect to disposable Supabase
5. Apply migrations
6. Run integration/RLS tests
7. Run selected end-to-end tests
8. Block merges on failures
