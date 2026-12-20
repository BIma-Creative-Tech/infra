-- Task proyek (dashboard jasa): terbuka/selesai, tenggat, jam rencana vs aktual. Tanggal lokal WIB.
SELECT client_slug, env, id AS task_id, coalesce(project, '-') AS project, coalesce(stage, '-') AS stage, state, is_closed,
       ((date_deadline AT TIME ZONE 'UTC') AT TIME ZONE 'Asia/Jakarta')::date AS deadline_day, ((date_end AT TIME ZONE 'UTC') AT TIME ZONE 'Asia/Jakarta')::date AS done_day, ((create_date AT TIME ZONE 'UTC') AT TIME ZONE 'Asia/Jakarta')::date AS created_day,
       coalesce(allocated_hours, 0) AS allocated_hours, coalesce(effective_hours, 0) AS effective_hours, now() AS refreshed_at
FROM {{ ref('stg_jasa_task') }}
