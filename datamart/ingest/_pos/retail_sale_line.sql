-- optional-table: sale_order
SELECT l.id, l.order_id, l.product_id, l.product_uom_qty, l.price_subtotal, l.price_total
FROM sale_order_line l JOIN sale_order so ON so.id = l.order_id
WHERE so.state = 'sale' AND so.date_order >= now() - interval '400 days'
  AND l.display_type IS NULL AND l.product_id IS NOT NULL
