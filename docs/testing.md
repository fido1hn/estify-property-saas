# Testing

## Available checks

| Command | Coverage |
| --- | --- |
| `pnpm test` | Vitest unit/component tests |
| `pnpm test:coverage` | Vitest with V8 coverage report |
| `pnpm test:e2e` | Playwright browser smoke test against local Vite preview |
| `pnpm test:seed-safety` | Runtime tests for safe seed configuration and cleanup rules |
| `pnpm typecheck:frontend` | React/Vite TypeScript project |
| `pnpm typecheck:seed` | Seed/runtime TypeScript project |
| `pnpm typecheck:edge:gemini` | Deno check for the Gemini Edge Function |
| `pnpm verify:security` | Production Vite build and configured client-secret scan |
| `supabase test db` | Full local pgTAP schema, RLS, grant and transaction suites |
| `bash supabase/tests/database/transaction_concurrency.sh` | Independent-session database races; requires local Supabase and `psql` |

For database setup, safety guards and limitations, see the [local database test instructions](../supabase/tests/database/README.md). The CI workflow runs application/browser/database suites with local services and no hosted project credentials. GitHub Actions has not been reported as passing unless a workflow run is observed.

## E4.3.1 coverage

Database tests use PostgreSQL's actual `authenticated`/`anon` roles and synthetic local Auth identities. They cover organization isolation; membership, invitation and tenant identity operations; staff eligibility and assignment closure; lease status/date/occupancy rules; immutable history; effective SQL privileges; and selected rollback behavior.

The independent-session harness verifies contested outcomes and final persisted state. Its current 16 scenarios cover invitation races, owner lifecycle, staff assignment/authorization races, lease overlap and property archival. Sequential pgTAP assertions are not treated as concurrency tests.

## Gaps before production

Passing database tests do not mean the app is production-ready. The frontend still uses the legacy `user_roles` data contract and must be integrated with organization memberships and transaction RPCs. Invoice, payment, allocation, refund, maintenance and messaging operations are not implemented in E4.3.1. Production deployments, real email delivery, provider webhooks and retention policies need their own tests and operational review.
