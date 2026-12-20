-- optional-table: pos_order
SELECT p.id, p.pos_order_id, p.payment_method_id, p.amount
FROM pos_payment p JOIN pos_order o ON o.id = p.pos_order_id
WHERE o.state NOT IN ('draft', 'cancel') AND o.date_order >= now() - interval '400 days'
