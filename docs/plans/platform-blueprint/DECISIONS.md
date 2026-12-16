# Decisions (platform blueprint round)

Lives in `docs/plans/platform-blueprint/`.

| # | Date | Decision | Reason |
|---|---|---|---|
| D1 | 2026-12-16 | Brand/org/domain = existing: repo `infra`, GitHub org `BIma-Creative-Tech`, domain `bimacreative.tech`. No new `<BRAND>` name. | Platform already exists under these names; renaming adds risk, no value. |
| D2 | 2026-12-16 | DNS assumed manual at the registrar (ADR 0002 tls-dns-manual), not Cloudflare. Verify in Phase 2 before any DNS-dependent step. | Owner accepted default; ADR 0002 says manual DNS. |
| D3 | 2026-12-16 | Apply the blueprint onto `/opt/infra` (gap analysis). No rebuild under `/srv/<brand>`. | Most blueprint principles already exist there (single Postgres, header dbfilter, Traefik file provider, restic + B2, Keycloak, monitoring). |
| D4 | 2026-12-16 | Commit and PR the 48 uncommitted `/opt/infra` changes before any plan step. | Running config must be reproducible and rollback-able. |
| D5 | 2026-12-16 | Port in-house modules to Odoo 20 on staging now, while expomedia_prod has no accounting/stock entries. | Cheapest moment for the cutover. |
| D6 | 2026-12-16 | Postgres 16 → 17 not in this round. | Not needed for Odoo 20; separate risk. |
| D7 | 2026-12-16 | ~~Pacetara and ditled-stg own Postgres containers are out of scope.~~ **Superseded by D8.** | Separate stacks (PostGIS / isolated staging). |
| D8 | 2026-12-16 | Scope = **every running app** on the VPS, incl. pacetara, ditled, fitlokal, DRMS, control-plane, websites, 9router/ollama, mail-mcp. Supersedes D7. | Owner: earlier scope was a mistake. |
| D9 | 2026-12-16 | Phase 1 defaults accepted: no postings on Odoo 19 until cutover; P0–P3 now, go/no-go on full port after a spike (sh_* + custom_core); replace vitraining l10n_id with core; bake addons into the CI image from Odoo 20. PLAN.md approved. | Owner accepted all defaults. |
| D10 | 2026-12-16 | P0 defaults accepted: infra `main` protected (PR + CI checks, 0 approvals, admins not enforced); secret-bearing `.env.bak`/acme `.bak` files left for the owner; P1b drafted read-only before any app change. | Owner accepted all defaults. |
| D11 | 2026-12-16 | P1b approved. e2e tenants + pk_drms_stg__old removed (after dump); pacetara PostGIS **moves into the shared cluster** (owner overrides default); reboot immediately for kernel 6.8.0-155; pacetara deployer replaced by tag-based deploys from pacetara CI. | Owner answers to P1b Q1–Q4. |
