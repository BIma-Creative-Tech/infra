-- Stok produk storable di lokasi internal (retail). status: habis (≤ 0), menipis (≤ minimum aturan reorder), aman.
SELECT s.client_slug, s.env, s.product_id, coalesce(p.name, 'Produk #' || s.product_id) AS product,
       coalesce(p.category, '-') AS category, s.qty_on_hand, s.min_qty,
       CASE WHEN s.qty_on_hand <= 0 THEN 'habis'
            WHEN s.min_qty IS NOT NULL AND s.qty_on_hand <= s.min_qty THEN 'menipis'
            ELSE 'aman' END AS status,
       now() AS refreshed_at
FROM {{ ref('stg_stock_level') }} s
LEFT JOIN {{ ref('stg_pos_product') }} p ON p.client_slug = s.client_slug AND p.env = s.env AND p.id = s.product_id
