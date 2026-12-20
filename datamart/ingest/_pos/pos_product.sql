-- Produk (varian) yang bisa dijual: nama template + kategori. Tanpa harga beli.
-- optional-table: product_template
SELECT pp.id, coalesce(pt.name->>'id_ID', pt.name->>'en_US'), coalesce(pc.name->>'id_ID', pc.name->>'en_US'),
       coalesce(pt.is_storable, false), pp.active AND pt.active
FROM product_product pp JOIN product_template pt ON pt.id = pp.product_tmpl_id
LEFT JOIN product_category pc ON pc.id = pt.categ_id
WHERE pt.sale_ok
