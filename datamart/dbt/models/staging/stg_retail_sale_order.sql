-- Staging: gabungan raw_<slug>_<env>.retail_sale_order tenant BCTOne (profil _base); kosong bila belum ada tenant.
{{ union_tenants('retail_sale_order', empty="SELECT NULL::int AS id, NULL::text AS name, NULL::text AS state, NULL::timestamp AS date_order, NULL::numeric AS amount_untaxed, NULL::numeric AS amount_total, NULL::text AS invoice_status") }}
