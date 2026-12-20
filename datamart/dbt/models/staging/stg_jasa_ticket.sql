-- Staging: gabungan raw_<slug>_<env>.jasa_ticket tenant BCTOne (profil _jasa); kosong bila belum ada tenant.
{{ union_tenants('jasa_ticket', empty="SELECT NULL::int AS id, NULL::text AS team, NULL::text AS stage, NULL::text AS priority, NULL::boolean AS is_closed, NULL::boolean AS sla_failed, NULL::timestamp AS create_date, NULL::timestamp AS date_closed, NULL::numeric AS hours_close") }}
