-- Pembayaran POS per metode (tunai, QRIS, kartu, …) per transaksi.
SELECT o.client_slug, o.env, o.order_id, o.day, coalesce(m.name, 'Lainnya') AS method, m.type AS method_type,
       p.amount, now() AS refreshed_at
FROM {{ ref('stg_pos_payment') }} p
JOIN {{ ref('mart_sales_order') }} o ON o.client_slug = p.client_slug AND o.env = p.env AND o.channel = 'pos'
  AND o.order_id = p.pos_order_id
LEFT JOIN {{ ref('stg_pos_payment_method') }} m ON m.client_slug = p.client_slug AND m.env = p.env
  AND m.id = p.payment_method_id
