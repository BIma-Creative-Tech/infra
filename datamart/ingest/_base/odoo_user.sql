-- Hak dashboard dari grup Odoo (ADR 0016 #6), keanggotaan EFEKTIF (implied group). can_see_value = manajer POS,
-- manajer penjualan, akuntan/penasihat, atau admin. Tanpa grup tsb tetap boleh membuka dashboard (jumlah & qty saja).
WITH RECURSIVE implies(gid, hid) AS (
  SELECT gid, hid FROM res_groups_implied_rel
  UNION SELECT i.gid, r.hid FROM implies i JOIN res_groups_implied_rel r ON r.gid = i.hid
), grp AS (
  SELECT d.res_id AS gid FROM ir_model_data d
  WHERE d.model = 'res.groups' AND d.module || '.' || d.name IN
    ('point_of_sale.group_pos_manager', 'sales_team.group_sale_manager', 'account.group_account_manager',
     'base.group_erp_manager')
), eff AS (
  SELECT u.uid FROM res_groups_users_rel u JOIN grp g ON g.gid = u.gid
  UNION SELECT u.uid FROM res_groups_users_rel u JOIN implies i ON i.gid = u.gid JOIN grp g ON g.gid = i.hid
)
SELECT u.id, p.name, u.login, u.oauth_uid, u.active, EXISTS (SELECT 1 FROM eff WHERE eff.uid = u.id), false, false
FROM res_users u JOIN res_partner p ON p.id = u.partner_id
WHERE u.share IS NOT TRUE
