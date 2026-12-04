# Testing Foundation

The repository has Vitest, React Testing Library, jsdom, Playwright, pgTAP and a local independent-session database harness. GitHub Actions installs dependencies with the pinned pnpm version, runs the application suites, starts its own local Supabase stack, resets from migrations, runs pgTAP and the concurrency harness, and stops the stack in an `always()` cleanup step.

See [Testing](testing.md) for command-to-suite mapping and [local database test instructions](../supabase/tests/database/README.md) for prerequisites, fixture isolation and database coverage. The organization persona fixture at `tests/fixtures/organizations.json` is descriptive; database suites create their own disposable identities and do not use the demo seed script.

The current local database baseline is 440 pgTAP assertions and 16 independent-session concurrency scenarios. These are local results; they do not imply that GitHub Actions ran successfully.
