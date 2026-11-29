# Testing foundation

## Local commands

```sh
pnpm test
pnpm test:coverage
pnpm test:e2e
pnpm test:seed-safety
supabase start
pnpm test:db
```

Playwright uses a Vite production preview and dummy local Supabase URL/public key; the smoke test does not submit credentials or call Supabase. Browser tests should block external requests and use only local/disposable services. Chromium installation is required: `pnpm exec playwright install chromium`.

## Database tests and current gaps

`supabase/tests/database/rls_baseline.test.sql` checks RLS flags on all 17 migration tables and confirms selected current policy metadata. Its assertion that `messages` has no policy is a gap inventory check, not evidence that message access is safe. The checked-in migration defines policies only for organizations, profiles, properties, staff invites, tenant invites, units and user roles. Tables without policies deny ordinary anon/authenticated row access under this baseline, but deployed out-of-band policy changes are not covered.

`tests/fixtures/organizations.json` captures the desired two-organization personas: owner, admin, assigned and unassigned staff, tenant, and a user without membership. It is descriptive only. The current schema has no membership model and the existing seed script has schema mismatches; do not translate these personas into DB rows until the schema baseline is reconciled. DB tests require Docker and a disposable local Supabase instance. Never run `supabase db reset` on a hosted/shared project.

## Browser workflow expansion

Add owner, staff and tenant Playwright specs after local auth/database fixtures can create users against the disposable stack. Keep sign-in state under generated test storage-state files (ignored by Git) and do not use hosted credentials.

## Coverage

Vitest uses V8 coverage and writes text, HTML and LCOV reports. Current tests focus on pure role mapping and navigation filtering. Raise thresholds as meaningful unit-tested logic grows; do not lower thresholds to hide regressions.
