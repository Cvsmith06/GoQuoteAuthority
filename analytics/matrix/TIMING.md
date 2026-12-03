# Quote request timing analytics

Published as Site version 44 on December 2, 2026 (Central Time).
Site source commit: 7764e8adb1afecd7052926738abe5707ecc37036.
The cumulative portal.patch includes this change against baseline 895fabeba76018eea81903a42d2bb4903e07cd42.

## Behavior
The existing owner-only matrix report now includes aggregated quote request receipt timing, using the same date bounds and customer-lead cohort as the other owner reports. No new database migration is required. Existing timestamps are available immediately.

The portal shows weekday and hourly bar charts, a 7 × 24 heatmap with exact counts, busiest weekday/hour summaries, and per-weekday averages. Timing source and paid-attribution filters intersect and apply only to these charts. Empty selections do not invent peak times.

All timing uses America/Chicago, including daylight saving transitions. Each request occupies exactly one hour cell; repeated fall-back hours combine and skipped spring hours receive no fabricated events. Weekday averages include zero-request calendar dates, omit future dates and label today as partial. Tests are excluded. Timing responses contain only aggregate counts, no contact details or lead identifiers.

Paid attribution requires a paid UTM medium or recognized Google ad-click attribution. Facebook/Instagram traffic and a Meta click ID alone do not prove paid acquisition. The shared classifier also maintains the owner matrix's paid-lead denominator.

## Interpretation
Receipt volume does not measure hourly advertising cost or profitability. The report explains that ad delivery and the lag from click to submission can affect patterns. No advertising schedule or budget was changed; imported Meta spend remains daily.

## Validation
- Build succeeded; all 82 automated tests passed.
- Added seven timing tests covering Central midnight, inclusive ranges, both DST transitions, date denominators, filtering, ties/empty states, aggregation privacy and authenticated owner API behavior.
- Existing authorization, notification, customer-form, finance and funnel tests pass.
- Browser checked desktop and 320px mobile layouts, source/paid filters, a single-date range and a zero-result selection.
- Production deployment succeeded with unchanged environment revision 10 and sharing permissions.
