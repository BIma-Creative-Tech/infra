-- Dashboard jasa/bengkel: kunci unik per tenant-env, tanpa client_slug NULL, status Order Servis dikenal.
SELECT 'invoice_dup' FROM {{ ref('mart_biz_invoice') }} GROUP BY client_slug, env, invoice_id HAVING count(*) > 1
UNION ALL SELECT 'task_dup' FROM {{ ref('mart_jasa_task') }} GROUP BY client_slug, env, task_id HAVING count(*) > 1
UNION ALL SELECT 'ticket_dup' FROM {{ ref('mart_jasa_ticket') }} GROUP BY client_slug, env, ticket_id HAVING count(*) > 1
UNION ALL SELECT 'repair_dup' FROM {{ ref('mart_repair') }} GROUP BY client_slug, env, repair_id HAVING count(*) > 1
UNION ALL SELECT 'repair_state' FROM {{ ref('mart_repair') }} WHERE state NOT IN ('draft', 'confirmed', 'under_repair', 'done', 'cancel')
UNION ALL SELECT 'lead_status' FROM {{ ref('mart_jasa_lead') }} WHERE status NOT IN ('open', 'won', 'lost')
UNION ALL SELECT 'no_client' FROM {{ ref('mart_jasa_timesheet') }} WHERE client_slug IS NULL
UNION ALL SELECT 'no_client' FROM {{ ref('mart_repair_part') }} WHERE client_slug IS NULL
