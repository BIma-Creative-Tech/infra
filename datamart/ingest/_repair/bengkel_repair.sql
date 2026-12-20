-- optional-table: repair_order
-- Order Servis 400 hari + yang belum selesai. done_date = write_date saat state done (Odoo 20 tanpa kolom tanggal selesai).
SELECT r.id, r.name, r.state, r.priority, coalesce(pt.name->>'id_ID', pt.name->>'en_US'), coalesce(r.under_warranty, false),
       r.create_date, r.schedule_date, CASE WHEN r.state = 'done' THEN r.write_date END, r.sale_order_id
FROM repair_order r
LEFT JOIN product_product pp ON pp.id = r.product_id
LEFT JOIN product_template pt ON pt.id = pp.product_tmpl_id
WHERE r.state NOT IN ('done', 'cancel') OR r.create_date >= now() - interval '400 days'
