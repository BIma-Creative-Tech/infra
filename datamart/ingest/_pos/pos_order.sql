-- optional-table: pos_order
-- Transaksi POS 400 hari terakhir (draft/batal tidak dihitung). date_order UTC.
SELECT o.id, o.name, o.state, o.date_order, o.config_id, o.amount_total, o.amount_tax, coalesce(o.is_refund, false)
FROM pos_order o
WHERE o.state NOT IN ('draft', 'cancel') AND o.date_order >= now() - interval '400 days'
