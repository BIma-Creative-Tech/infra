-- Tiket helpdesk BCTOne (dashboard jasa): terbuka/ditutup, SLA gagal, jam penyelesaian. Tanggal lokal WIB.
SELECT client_slug, env, id AS ticket_id, coalesce(team, '-') AS team, coalesce(stage, '-') AS stage, priority, is_closed,
       sla_failed, ((create_date AT TIME ZONE 'UTC') AT TIME ZONE 'Asia/Jakarta')::date AS created_day, ((date_closed AT TIME ZONE 'UTC') AT TIME ZONE 'Asia/Jakarta')::date AS closed_day, hours_close,
       now() AS refreshed_at
FROM {{ ref('stg_jasa_ticket') }}
