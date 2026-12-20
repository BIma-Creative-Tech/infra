-- optional-table: account_move
-- Invoice & nota kredit pelanggan yang sudah diposting: 400 hari terakhir + semua yang masih ada sisa (piutang).
SELECT m.id, m.name, m.move_type, m.invoice_date, m.invoice_date_due, m.amount_untaxed, m.amount_total,
       m.amount_residual, m.payment_state
FROM account_move m
WHERE m.move_type IN ('out_invoice', 'out_refund') AND m.state = 'posted'
  AND (m.invoice_date >= now() - interval '400 days' OR m.amount_residual <> 0)
