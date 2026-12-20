-- optional-table: repair_order
-- Suku cadang per Order Servis (stock.move repair_line_type add = dipasang, remove = dilepas, recycle).
SELECT m.id, m.repair_id, m.product_id, coalesce(nullif(m.quantity, 0), m.product_uom_qty), m.repair_line_type
FROM stock_move m JOIN repair_order r ON r.id = m.repair_id
WHERE m.state <> 'cancel' AND (r.state NOT IN ('done', 'cancel') OR r.create_date >= now() - interval '400 days')
