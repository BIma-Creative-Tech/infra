-- Staging: gabungan raw_<slug>_<env>.jasa_lead tenant BCTOne (profil _jasa); kosong bila belum ada tenant.
{{ union_tenants('jasa_lead', empty="SELECT NULL::int AS id, NULL::text AS type, NULL::text AS stage, NULL::text AS status, NULL::numeric AS expected_revenue, NULL::numeric AS probability, NULL::timestamp AS create_date, NULL::timestamp AS date_closed") }}
