# Estify — Codex Project Instructions

## Mission
Build Estify into a reliable, demonstrable property-management SaaS product. The product should solve real operational problems for property owners and property-management organizations and serve as a flagship portfolio project demonstrating strong full-stack engineering.

## Repository and current baseline
- Repository: `fido1hn/estify-property-saas`
- The existing application is a React + TypeScript + Vite application.
- The inspected `package.json` includes React 19, Vite 6, TypeScript, React Router, TanStack Query, Supabase JS, React Hook Form, Tailwind-related tooling, and Recharts.
- Supabase is used for authentication, PostgreSQL, Storage and Row Level Security (RLS).
- Existing code includes authenticated routing, role-aware navigation and pages/modules for dashboard, properties, tenants, staff, maintenance, billing and messages.
- The README describes some workflows as planned or schema-ready. Do not assume a feature is complete just because a route, page, table or type exists. Verify its end-to-end behavior.

## Product direction
Estify is a multi-tenant property operations platform. Expected user groups include:
- Organization owners / property owners
- Organization administrators
- Property-management staff
- Tenants

Core product workflows to validate and complete:
1. Organization setup and secure membership.
2. Property and unit management.
3. Tenant invitations and onboarding.
4. Lease creation and management.
5. Invoice generation and payment recording/integration.
6. Maintenance request submission, assignment, status updates and closure.
7. Notifications and communication.
8. Financial and operational reporting.
9. Audit history for important administrative and financial actions.

Prioritize complete, secure workflows over adding many superficial features. Build for real use, but do not represent simulated payments or fabricated users/metrics as real production activity.

## Architecture decisions and guardrails
- **Do not migrate from Vite to Next.js by default.** The current product is primarily an authenticated, interactive dashboard. Preserve React + Vite unless a documented requirement demonstrates a material benefit from Next.js (for example, public SEO-critical pages, server rendering, or a deliberate consolidation of server-side application responsibilities).
- Keep the application architecture understandable. Do not introduce microservices or infrastructure solely to make the project appear sophisticated.
- Continue using Supabase/PostgreSQL and RLS where appropriate. Every organization-scoped data path must enforce tenant isolation in the database, not only in the UI.
- Use server-side code (a dedicated API, Supabase Edge Functions, or another justified server runtime) for privileged operations, payment-provider webhooks, scheduled jobs and secrets. Choose the simplest architecture that meets the actual requirement.
- Keep frontend code free of privileged secrets. Never expose Supabase service-role credentials or payment-provider secrets to the browser.
- Preserve TypeScript types and update generated database types when schema changes require it.
- Use migrations for schema and RLS changes. Review existing migrations and current schema before adding or altering them.
- Financial records must be designed for correctness: use database transactions where needed, clear status transitions, idempotency for external callbacks, and auditable history. Avoid floating-point arithmetic for money; verify and consistently use the project's minor-unit representation (for example, kobo for NGN) where applicable.
- Enforce permissions on the server/database as well as hiding unauthorized UI controls.
- Validate input at trust boundaries and handle loading, empty, error and retry states.
- Prefer small, reviewable changes. Do not rewrite working modules without a clear reason.

## Security requirements
- Never put a Supabase service-role key in a `VITE_*` variable. Vite exposes `VITE_*` variables to client-side bundles.
- Never commit `.env` files, credentials, API keys, private keys, wallet secrets or real customer data.
- Inspect `.env.example`, seed scripts and deployment configuration before changing environment-variable names or server/client boundaries.
- If a privileged secret may have been exposed in a deployed client bundle or public repository, flag it immediately and recommend rotation. Do not claim it has been rotated.
- Test RLS policies for both allowed and denied access across different organizations and roles.

## Testing and delivery expectations
- Inspect existing scripts and test setup before choosing commands.
- Add or update unit tests for business rules, integration tests for database/API workflows, and end-to-end tests for critical user journeys where practical.
- For every meaningful change, run relevant lint, typecheck, tests and production build commands that exist in the repository. Report commands that could not be run and why.
- Document setup steps, environment variables, migrations, seed/demo data and deployment.
- Keep demo data clearly separated from real user data. Provide safe demo accounts or a repeatable seed process for demonstrations.

## How to work in this repository
1. Start by inspecting the codebase, current migrations, RLS policies, environment handling, tests and deployment configuration.
2. Before implementing a feature, summarize the current behavior, identify the relevant files and describe the smallest safe implementation plan.
3. Do not make broad architectural changes or migrate frameworks without presenting the rationale and trade-offs first.
4. Never silently weaken or bypass RLS to make a feature work.
5. Do not invent completed features, metrics, integrations or production usage in documentation.
6. At the end of a task, summarize changed files, behavior delivered, tests run, remaining risks and any manual setup required.

## First task
Perform a read-only repository audit before changing code. Produce:
- Current architecture and data-flow summary.
- Feature status matrix: implemented, partial, schema-only/planned, missing.
- Database schema and RLS review, including cross-organization isolation risks.
- Authentication and role-authorization review.
- Environment-variable and secret-handling review, especially service-role key usage in frontend and seed scripts.
- Existing test coverage and missing critical tests.
- A prioritized implementation plan for the MVP, with dependencies and acceptance criteria.

Do not modify files during this first audit unless explicitly asked.
