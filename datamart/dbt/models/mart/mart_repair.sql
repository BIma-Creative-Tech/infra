-- Order Servis bengkel (repair.order): status, unit yang diservis, garansi, masuk/jadwal/selesai (WIB), durasi jam.
SELECT client_slug, env, id AS repair_id, name, state, priority = '1' AS urgent, coalesce(unit, '-') AS unit, under_warranty,
       ((create_date AT TIME ZONE 'UTC') AT TIME ZONE 'Asia/Jakarta') AS created_at, ((create_date AT TIME ZONE 'UTC') AT TIME ZONE 'Asia/Jakarta')::date AS created_day, ((schedule_date AT TIME ZONE 'UTC') AT TIME ZONE 'Asia/Jakarta')::date AS schedule_day,
       ((done_date AT TIME ZONE 'UTC') AT TIME ZONE 'Asia/Jakarta')::date AS done_day,
       CASE WHEN done_date IS NOT NULL THEN round(extract(epoch FROM done_date - create_date) / 3600.0, 1) END AS hours_to_done,
       sale_order_id, now() AS refreshed_at
FROM {{ ref('stg_bengkel_repair') }}
