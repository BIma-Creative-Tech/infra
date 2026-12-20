-- optional-table: project_task
-- Task proyek (bukan template): terbuka semua + yang selesai/dibuat 400 hari terakhir.
SELECT t.id, coalesce(p.name->>'id_ID', p.name->>'en_US'), coalesce(st.name->>'id_ID', st.name->>'en_US'), t.state,
       t.state IN ('1_done', '1_canceled') OR coalesce(st.fold, false), t.date_deadline, t.date_end, t.create_date,
       t.allocated_hours, t.effective_hours
FROM project_task t
LEFT JOIN project_project p ON p.id = t.project_id
LEFT JOIN project_task_type st ON st.id = t.stage_id
WHERE t.active AND t.project_id IS NOT NULL AND NOT coalesce(t.is_template, false)
  AND (t.state NOT IN ('1_done', '1_canceled') OR t.create_date >= now() - interval '400 days'
       OR t.date_end >= now() - interval '400 days')
