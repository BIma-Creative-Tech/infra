-- optional-table: pos_order
SELECT l.id, l.order_id, l.product_id, l.qty, l.price_subtotal, l.price_subtotal_incl
FROM pos_order_line l JOIN pos_order o ON o.id = l.order_id
WHERE o.state NOT IN ('draft', 'cancel') AND o.date_order >= now() - interval '400 days'
