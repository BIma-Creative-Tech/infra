-- Staging: gabungan raw_<slug>_<env>.jasa_timesheet tenant BCTOne (profil _jasa); kosong bila belum ada tenant.
{{ union_tenants('jasa_timesheet', empty="SELECT NULL::int AS id, NULL::date AS date, NULL::text AS project, NULL::text AS employee, NULL::numeric AS hours, NULL::boolean AS billable") }}
