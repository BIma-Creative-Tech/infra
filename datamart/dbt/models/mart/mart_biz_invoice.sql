-- Penagihan pelanggan (BCTOne jasa/bengkel/…; owner 2026-12-20): invoice & nota kredit terposting. Nilai bertanda
-- (nota kredit negatif). Umur piutang dihitung aplikasi terhadap tanggal hari ini (WIB).
SELECT client_slug, env, id AS invoice_id, name, move_type, invoice_date, invoice_date_due,
       CASE WHEN move_type = 'out_refund' THEN -1 ELSE 1 END * amount_untaxed AS amount_untaxed,
       CASE WHEN move_type = 'out_refund' THEN -1 ELSE 1 END * amount_total AS amount_total,
       CASE WHEN move_type = 'out_refund' THEN -1 ELSE 1 END * amount_residual AS amount_residual,
       payment_state, now() AS refreshed_at
FROM {{ ref('stg_biz_invoice') }}
