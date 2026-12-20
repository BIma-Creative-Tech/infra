-- optional-table: stock_quant
-- Stok di lokasi internal per produk storable + batas minimum (aturan reorder; tanpa aturan → NULL).
SELECT pp.id, coalesce(sum(q.quantity), 0),
       (SELECT min(op.product_min_qty) FROM stock_warehouse_orderpoint op WHERE op.product_id = pp.id AND op.active)
FROM product_product pp JOIN product_template pt ON pt.id = pp.product_tmpl_id
LEFT JOIN stock_quant q ON q.product_id = pp.id
  AND q.location_id IN (SELECT id FROM stock_location WHERE usage = 'internal')
WHERE pt.is_storable AND pp.active AND pt.active AND pt.sale_ok
GROUP BY pp.id
