-- optional-table: account_analytic_line
-- Timesheet 400 hari (baris analitik bertask/berproyek dengan karyawan). billable = tertaut baris SO.
SELECT a.id, a.date, coalesce(p.name->>'id_ID', p.name->>'en_US'), e.name, a.unit_amount, a.so_line IS NOT NULL
FROM account_analytic_line a
LEFT JOIN project_project p ON p.id = a.project_id
LEFT JOIN hr_employee e ON e.id = a.employee_id
WHERE a.project_id IS NOT NULL AND a.employee_id IS NOT NULL AND a.date >= now() - interval '400 days'
