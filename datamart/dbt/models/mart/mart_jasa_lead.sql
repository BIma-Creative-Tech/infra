-- Lead/peluang CRM (dashboard jasa). Tanggal lokal WIB.
SELECT client_slug, env, id AS lead_id, type, coalesce(stage, '-') AS stage, status, coalesce(expected_revenue, 0) AS expected_revenue,
       coalesce(probability, 0) AS probability, ((create_date AT TIME ZONE 'UTC') AT TIME ZONE 'Asia/Jakarta')::date AS created_day, ((date_closed AT TIME ZONE 'UTC') AT TIME ZONE 'Asia/Jakarta')::date AS closed_day,
       now() AS refreshed_at
FROM {{ ref('stg_jasa_lead') }}
