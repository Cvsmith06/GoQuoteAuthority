-- Once daily at 13:15 UTC; always read completed days, never today's partial total.
select cron.schedule('quoteauthority-meta-spend','15 13 * * *','select public.qa_meta_enqueue();');
