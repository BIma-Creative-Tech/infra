-- Jam kerja (timesheet) per hari/proyek/karyawan (dashboard jasa); billable = tertaut baris Order Jasa.
SELECT client_slug, env, id AS line_id, date AS day, coalesce(project, '-') AS project, coalesce(employee, '-') AS employee,
       coalesce(hours, 0) AS hours, billable, now() AS refreshed_at
FROM {{ ref('stg_jasa_timesheet') }}
