-- optional-table: pos_config
SELECT c.id, coalesce(c.name->>'id_ID', c.name->>'en_US'), c.active FROM pos_config c
