# Owner analytics graphs

Source revision: `69efda1e8ba3fe8b0a81f4565bd45a212817650d` in the existing QuoteAuthority Sites repository.

The cumulative `portal.patch` includes these changes and all earlier analytics work, relative to the original portal baseline `895fabeba76018eea81903a42d2bb4903e07cd42`. Do not apply the cumulative patch on top of an already patched checkout.

Four responsive graph cards now precede the detailed owner analytics tables:

- Website funnel: measured visits through confirmed requests, with percentages of measured visits. Submission errors remain a separate overlapping count.
- Lead outcomes: requests, contact, quote and policy-sale milestones. These include recorded history and overlap; they are not exclusive pipeline statuses.
- Sources: switch between homepage views and customer leads. The largest sources are shown individually and remaining sources retain their full combined count.
- Financial performance: recorded lead revenue, advertising, direct costs, overhead and pre-tax profit on a shared dollar scale. Losses extend left of zero; unknown amounts remain unknown, distinct from verified zero.

Graphs use the existing owner-only `/api/agent/matrix` response and inclusive date range. No database schema, authentication, sharing, customer form or notification changes are needed. Lead/referral revenue is not insurance premium revenue. Financial coverage and the separate ad-account/website timezones remain labeled.

Implementation: `src/matrix-charts.mjs`, imported by the existing portal and bundled as a local asset. No third-party chart library or tracking script is added. Existing tables remain available under “View detailed figures and performance tables.” Refresh, lead edits and financial saves refresh open owner reports.

Validation: 75 Node tests passed, including five chart calculation tests plus existing auth, analytics, forms, notifications and Meta import checks. Browser checks covered desktop, 390px and 320px layouts; source switching; date-range empty states; missing financials; negative profit; and reconciliation with detailed tables.

Local-only visual fixtures: `/preview-mode?mode=charts`, `missing`, `loss` or `empty`. These live only in the development server; they are not production routes or records. Fixture data is dated December 1, 2026.
