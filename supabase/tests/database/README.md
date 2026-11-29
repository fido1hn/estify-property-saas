# Database test baseline

Run `supabase test db` only against the disposable local Supabase stack. The baseline suite asserts that all 17 existing public tables have RLS enabled and checks metadata for policies that exist today. The test named “messages currently have no policies” is a passing **gap inventory assertion**, not a security pass for messages.

Current migration policy coverage exists only on organizations, profiles, properties, staff invites, tenant invites, units, and user roles. Other RLS-enabled tables have no policy declared by the checked-in migration, which means browser access is denied under the migrated baseline; any remote policy drift is untested here.

The two-organization authenticated fixtures and action-level RLS matrix are deliberately not fabricated in this phase. The migration has no consistent organization membership model and multiple domain columns in seed scripts disagree with the migration. Add auth-user fixtures and `set_config('request.jwt.claims', ...)` cases only after reconciling schema and selecting safe row shapes. Never run those tests against a hosted project.
