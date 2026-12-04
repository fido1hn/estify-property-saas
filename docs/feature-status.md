# Feature Status

Status meanings:

- **Implemented:** available through the UI and data layer
- **Partial:** a workflow exists but is incomplete or has placeholder behavior
- **Demo-only:** visual behavior without a reliable end-to-end implementation
- **Schema-ready:** database support exists, but the complete workflow is missing
- **Paused:** explicitly disabled or left for later

This matrix describes application workflows. The E4 greenfield schema now has organization/membership authorization and E4.3.1 transaction RPCs, but those database operations are not yet integrated with the frontend's legacy `user_roles` data contract. Database implementation status is in [Database](database.md).

| Feature | Status | Evidence and caveats |
| --- | --- | --- |
| Supabase session restore | Implemented | `AuthContext.tsx` loads sessions and subscribes to auth changes |
| Login | Implemented | Supabase Auth-backed login page |
| Owner signup and onboarding | Partial | Existing UI flow is not yet integrated with greenfield bootstrap and organization memberships |
| Tenant signup invite flow | Partial | Legacy Edge Function/UI exists; greenfield tenant invitation and identity-linking RPCs are implemented but not integrated |
| Staff signup invite flow | Partial | Legacy Edge Function/UI exists; greenfield organization invitation and membership RPCs are implemented but not integrated |
| Protected routes | Implemented | Authentication guard prevents unauthenticated route access |
| Role-based routes | Implemented | Owner/admin/staff/tenant access is mapped in `App.tsx` |
| Organization CRUD | Partial | Owner UI operations exist; greenfield bootstrap/membership transaction support exists, but app integration is incomplete |
| Property CRUD | Implemented | Create, edit, delete and detail flows exist |
| Property image display/upload | Partial | URL support and upload service exist; storage policies require verification |
| Unit CRUD | Implemented in parts | Unit data access and property detail UI exist |
| Tenant management | Partial | Tenant pages and data hooks exist; end-to-end lease relationships need validation |
| Staff management | Partial | Staff pages, invites and assignments exist; assignments need complete verification |
| Maintenance create/read/update/delete | Partial | Data operations exist, but request creation uses placeholder IDs |
| Maintenance status lifecycle | Partial | UI updates exist; event history and authorization need completion |
| AI maintenance categorization | Paused | Service/UI code exists, active handler is commented out |
| Invoice read/delete | Partial | Basic invoice UI and data operations exist |
| Invoice generation | Demo-only or missing | No complete lease-to-invoice workflow |
| Payment recording | Schema-ready | Database tables exist; no complete transaction workflow |
| Messaging | Partial | Basic text records and chat UI exist |
| Voice/video/attachments | Demo-only | Controls show placeholder development alerts |
| Dashboard analytics | Demo-only or paused | Several values are static or not derived consistently |
| Analytics route | Paused | Explicitly removed in `App.tsx` |
| Settings | Partial | Layout exists; verify that account/settings actions are real |
| Greenfield membership/invitation/lease transactions | Implemented in database | E4.3.1 RPCs cover bootstrap, membership lifecycle, separate invitation workflows and lease lifecycle; no frontend integration yet |
| RLS and database test suite | Implemented | pgTAP tests cover current schema, policies, effective grants and transactional operations |
| Automated tests | Implemented | Vitest, Playwright smoke tests, seed safety, pgTAP and independent-session concurrency harness are configured |
| CI | Configured, not verified remotely | GitHub Actions runs app/database suites and local concurrency checks; no observed workflow result is claimed |
| Production deployment | Missing | No deployment procedure is fully documented or verified |

## Status of Paused Routes

`App.tsx` pauses:

- The maintenance detail route
- The analytics route

Do not include these as completed demo features.

## Documentation Targets

Before release, every implemented workflow should have:

- A repeatable demo sequence
- Loading, empty and error states
- RLS verification
- A test covering the success path
- A test covering the permission-denied path
- Screenshots or a short recording
- Explicit known limitations
