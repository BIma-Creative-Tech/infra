-- Dashboard Penjualan: transaksi unik per kanal; baris & pembayaran selalu bertransaksi induk (join inner, cek
-- tanpa client_slug NULL); stok berstatus valid.
SELECT 'order_dup' FROM {{ ref('mart_sales_order') }} GROUP BY client_slug, env, channel, order_id HAVING count(*) > 1
UNION ALL
SELECT 'order_no_client' FROM {{ ref('mart_sales_order') }} WHERE client_slug IS NULL OR day IS NULL
UNION ALL
SELECT 'line_no_client' FROM {{ ref('mart_sales_line') }} WHERE client_slug IS NULL
UNION ALL
SELECT 'payment_no_client' FROM {{ ref('mart_sales_payment') }} WHERE client_slug IS NULL
UNION ALL
SELECT 'stock_status' FROM {{ ref('mart_stock_level') }} WHERE status NOT IN ('habis', 'menipis', 'aman')
