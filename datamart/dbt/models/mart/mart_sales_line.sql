-- Baris penjualan per produk (POS + Sales Order) untuk produk terlaris; revenue = termasuk pajak, revenue_untaxed = DPP.
SELECT o.client_slug, o.env, o.channel, o.order_id, o.day, l.product_id,
       coalesce(p.name, 'Produk #' || l.product_id) AS product, coalesce(p.category, '-') AS category,
       l.qty, l.revenue, l.revenue_untaxed, now() AS refreshed_at
FROM (
  SELECT client_slug, env, 'pos'::text AS channel, order_id, product_id, qty, price_subtotal_incl AS revenue,
         price_subtotal AS revenue_untaxed
  FROM {{ ref('stg_pos_order_line') }}
  UNION ALL
  SELECT client_slug, env, 'so', order_id, product_id, qty, price_total, price_subtotal
  FROM {{ ref('stg_retail_sale_line') }}
) l
JOIN {{ ref('mart_sales_order') }} o ON o.client_slug = l.client_slug AND o.env = l.env AND o.channel = l.channel
  AND o.order_id = l.order_id
LEFT JOIN {{ ref('stg_pos_product') }} p ON p.client_slug = l.client_slug AND p.env = l.env AND p.id = l.product_id
