-- Dashboard Penjualan (BCTOne fnb/retail, owner 2026-12-20): satu baris per transaksi — POS (per outlet) dan Sales Order
-- terkonfirmasi (kanal grosir/online). Waktu lokal WIB (tenant BCTOne: Asia/Jakarta). Refund POS = nilai negatif (neto).
SELECT o.client_slug, o.env, 'pos'::text AS channel, o.id AS order_id, o.name,
       (o.date_order AT TIME ZONE 'UTC') AT TIME ZONE 'Asia/Jakarta' AS ts_local,
       ((o.date_order AT TIME ZONE 'UTC') AT TIME ZONE 'Asia/Jakarta')::date AS day,
       coalesce(c.name, 'POS') AS outlet, o.amount_total, o.amount_total - coalesce(o.amount_tax, 0) AS amount_untaxed,
       o.is_refund, now() AS refreshed_at
FROM {{ ref('stg_pos_order') }} o
LEFT JOIN {{ ref('stg_pos_config') }} c ON c.client_slug = o.client_slug AND c.env = o.env AND c.id = o.config_id
UNION ALL
SELECT s.client_slug, s.env, 'so', s.id, s.name,
       (s.date_order AT TIME ZONE 'UTC') AT TIME ZONE 'Asia/Jakarta',
       ((s.date_order AT TIME ZONE 'UTC') AT TIME ZONE 'Asia/Jakarta')::date,
       'Sales Order', s.amount_total, s.amount_untaxed, false, now()
FROM {{ ref('stg_retail_sale_order') }} s
