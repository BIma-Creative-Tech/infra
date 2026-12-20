-- Suku cadang per Order Servis (dipasang = add); nama produk dari stg_pos_product (profil _base).
SELECT pa.client_slug, pa.env, pa.id AS move_id, pa.repair_id, r.created_day, pa.product_id,
       coalesce(p.name, 'Produk #' || pa.product_id) AS product, coalesce(p.category, '-') AS category, pa.qty, pa.line_type,
       now() AS refreshed_at
FROM {{ ref('stg_bengkel_part') }} pa
JOIN {{ ref('mart_repair') }} r ON r.client_slug = pa.client_slug AND r.env = pa.env AND r.repair_id = pa.repair_id
LEFT JOIN {{ ref('stg_pos_product') }} p ON p.client_slug = pa.client_slug AND p.env = pa.env AND p.id = pa.product_id
