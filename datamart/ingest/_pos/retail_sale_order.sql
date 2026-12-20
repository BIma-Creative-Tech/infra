-- optional-table: sale_order
-- Penjualan lewat Sales Order (grosir/online) yang sudah dikonfirmasi, 400 hari terakhir.
SELECT so.id, so.name, so.state, so.date_order, so.amount_untaxed, so.amount_total
FROM sale_order so
WHERE so.state = 'sale' AND so.date_order >= now() - interval '400 days'
