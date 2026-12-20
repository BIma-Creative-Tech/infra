-- optional-table: pos_payment_method
SELECT m.id, coalesce(m.name->>'id_ID', m.name->>'en_US'), m.type FROM pos_payment_method m
