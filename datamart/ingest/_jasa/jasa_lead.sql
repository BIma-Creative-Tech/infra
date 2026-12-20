-- optional-table: crm_lead
-- Lead/peluang CRM 400 hari + yang masih terbuka. status: open / won / lost (active=false & probability 0 = lost).
SELECT l.id, l.type, coalesce(s.name->>'id_ID', s.name->>'en_US'),
       CASE WHEN s.is_won THEN 'won' WHEN NOT l.active AND coalesce(l.probability, 0) = 0 THEN 'lost' ELSE 'open' END,
       l.expected_revenue, l.probability, l.create_date, l.date_closed
FROM crm_lead l LEFT JOIN crm_stage s ON s.id = l.stage_id
WHERE (l.active OR l.date_closed IS NOT NULL OR coalesce(l.probability, 0) = 0)
  AND (l.create_date >= now() - interval '400 days' OR l.active)
