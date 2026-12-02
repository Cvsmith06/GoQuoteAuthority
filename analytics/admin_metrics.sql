-- Admin-only reporting query; run via authenticated, authorized backend.
-- Parameters are UTC instants delimiting the chosen Central Time reporting period.
-- Lead cohort outcomes reflect current recorded outcomes for leads created in period.
with l as (
 select count(*) as requests,
 count(*) filter (where first_contact_at is not null) as contacted,
 count(*) filter (where quoted_at is not null or sold_at is not null or lower(status) in ('quoted','sold')) as quoted,
 count(*) filter (where sold_at is not null or lower(status)='sold') as sold,
 count(*) filter (where lower(status)='dnr') as dnr,
 count(*) filter (where lead_revenue>0) as revenue_bearing_leads,
 sum(lead_revenue) as recorded_revenue,
 avg(extract(epoch from first_contact_at-created_at)/60) filter (where first_contact_at>=created_at) as avg_first_contact_minutes
 from quoteauthority.leads where created_at >= $1::timestamptz and created_at < $2::timestamptz
), a as (
 select count(*) as spend_records,sum(spend) as spend,sum(impressions) as impressions,sum(clicks) as clicks
 from quoteauthority.ad_spend where spend_date >= ($1::timestamptz at time zone 'America/Chicago')::date
 and spend_date < ($2::timestamptz at time zone 'America/Chicago')::date
)
select l.*,a.*,
 round(100.0*contacted/nullif(requests,0),2) as recorded_contact_pct,
 round(100.0*quoted/nullif(requests,0),2) as quote_pct,
 round(100.0*sold/nullif(requests,0),2) as close_pct,
 round(100.0*sold/nullif(quoted,0),2) as quote_to_sale_pct,
 round(100.0*clicks/nullif(impressions,0),2) as ctr_pct,
 round(spend/nullif(clicks,0),2) as cpc,
 round(1000*spend/nullif(impressions,0),2) as cpm,
 round(spend/nullif(requests,0),2) as blended_cpl,
 recorded_revenue-spend as recorded_revenue_less_ads
from l cross join a;
-- Missing spend is NULL, not zero. No paid-only CPL or valid CPL until
-- attribution and validity are verified. Exclude test records before launch.
-- Revenue is recorded lead revenue, not necessarily collected cash.
-- Daily spend comparisons require midnight-to-midnight Central Time bounds.
