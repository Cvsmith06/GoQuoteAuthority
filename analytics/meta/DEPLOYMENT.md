# Verified deployment — December 2, 2026 (Central)

- Site source: `1db5b405743816fee291979c0b37b729f94607cf`.
- Supabase: `xbvtbukcmysvfkwprjha`; Meta importer version 2; signed owner gateway version 4.
- Live API read succeeded at 2026-12-03 00:27:01 UTC. Correct business account, USD, account timezone `America/Chihuahua`.
- Imported 35 completed dates through December 1, with no campaign spend. Reports correctly return a verified $0, not missing data.
- Cron job `quoteauthority-meta-spend` is active at 13:15 UTC daily.
- All 70 site tests passed. Database transaction checks passed and rolled back every fixture. No new security warnings; the new tables intentionally have deny-by-default RLS.
- Portal sign-in still requires the existing agent account. The authenticated browser view was not inspected because that browser was signed out.
- Existing customer form, notifications, access policy and status colors were not changed.
- Renew the Meta read-only token by January 30, 2027.

The sibling `../matrix/portal.patch` is the complete Sites change against baseline `895fabeba76018eea81903a42d2bb4903e07cd42`, including frontend, importer source and migrations. Apply only to that baseline. These Meta source files are also included separately for review. Run the standalone importer checks with `node --test analytics/meta/import.test.mjs`.
