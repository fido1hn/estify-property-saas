# Feature Status

Status meanings:

- **Implemented:** available through the UI and data layer
- **Partial:** a workflow exists but is incomplete or has placeholder behavior
- **Demo-only:** visual behavior without a reliable end-to-end implementation
- **Schema-ready:** database support exists, but the complete workflow is missing
- **Paused:** explicitly disabled or left for later

| Feature | Status | Evidence and caveats |
| --- | --- | --- |
| Supabase session restore | Implemented | `AuthContext.tsx` loads sessions and subscribes to auth changes |
| Login | Implemented | Supabase Auth-backed login page |
| Owner signup and onboarding | Implemented | Organization setup and profile/role creation exist |
| Tenant signup invite flow | Implemented in parts | Edge Function exists; verify full UI and database flow |
| Staff signup invite flow | Implemented in parts | Edge Function exists; verify full UI and database flow |
| Protected routes | Implemented | Authentication guard prevents unauthenticated route access |
| Role-based routes | Implemented | Owner/admin/staff/tenant access is mapped in `App.tsx` |
| Organization CRUD | Partial | Owner organization operations exist; broader administration is incomplete |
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
| RLS test suite | Missing | No role- and organization-isolation test suite is visible |
| Automated tests | Missing | No test script or test configuration is present |
| CI/CD | Missing | No project workflow is documented or visible |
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
