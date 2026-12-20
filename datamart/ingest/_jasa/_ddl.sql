-- Profil `_jasa` (konsultan/agensi/IT/kreatif; owner 2026-12-20), dipakai bersama `_base`: lead CRM, task proyek,
-- timesheet, tiket helpdesk. Minimisasi data: tanpa kontak pelanggan; nama karyawan hanya nama tampilan.
CREATE TABLE IF NOT EXISTS {{schema}}.jasa_lead (id int PRIMARY KEY, type text, stage text, status text,
  expected_revenue numeric, probability numeric, create_date timestamp, date_closed timestamp);
CREATE TABLE IF NOT EXISTS {{schema}}.jasa_task (id int PRIMARY KEY, project text, stage text, state text,
  is_closed boolean, date_deadline timestamp, date_end timestamp, create_date timestamp, allocated_hours numeric,
  effective_hours numeric);
CREATE TABLE IF NOT EXISTS {{schema}}.jasa_timesheet (id int PRIMARY KEY, date date, project text, employee text,
  hours numeric, billable boolean);
CREATE TABLE IF NOT EXISTS {{schema}}.jasa_ticket (id int PRIMARY KEY, team text, stage text, priority text,
  is_closed boolean, sla_failed boolean, create_date timestamp, date_closed timestamp, hours_close numeric);
