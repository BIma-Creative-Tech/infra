-- optional-table: sale_order
-- Sales Order terkonfirmasi (grosir/online/Order Jasa/Order Servis), 400 hari terakhir.
SELECT so.id, so.name, so.state, so.date_order, so.amount_untaxed, so.amount_total, so.invoice_status
FROM sale_order so
WHERE so.state = 'sale' AND so.date_order >= now() - interval '400 days'
