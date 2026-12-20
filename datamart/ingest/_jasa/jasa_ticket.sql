-- optional-table: bctone_helpdesk_ticket
-- Tiket helpdesk BCTOne: terbuka semua + dibuat/ditutup 400 hari terakhir. Tanpa isi/kontak tiket.
SELECT t.id, coalesce(tm.name->>'id_ID', tm.name->>'en_US'), coalesce(s.name->>'id_ID', s.name->>'en_US'), t.priority, coalesce(t.is_closed, false),
       coalesce(t.sla_failed, false), t.create_date, t.date_closed, t.hours_close
FROM bctone_helpdesk_ticket t
LEFT JOIN bctone_helpdesk_team tm ON tm.id = t.team_id
LEFT JOIN bctone_helpdesk_stage s ON s.id = t.stage_id
WHERE t.active AND (NOT coalesce(t.is_closed, false) OR t.create_date >= now() - interval '400 days')
