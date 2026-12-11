# Supabase (next-forge pipeline database)

`migrations/` is a complete, ordered chain that builds the schema on an **empty** database
(`000_baseline_schema.sql` → `010_enable_rls_remaining.sql`). Verified by replaying all 11 files
twice on a clean Postgres 16 + pgvector: no errors, 27/27 public tables with RLS, 19 seeded
categories, 1 default tenant. `deferred/` is not applied by the CLI (see its README).

## Access model

| Role | Access |
|---|---|
| `service_role` | Full access. All ingest/pipeline scripts use this key. Server-side only. |
| `authenticated` | Read on reference/taxonomy tables and `inbox_entries`; tenant-scoped on `telemetry_events`, `eval_sessions`, `eval_signals`, `pipeline_runs` via `app.current_tenant_id`. |
| `anon` | Nothing. |

## A. Run it locally (needs Docker + Bun)

```bash
cd next-forge
bun run db:start          # supabase start; prints API URL + anon/service_role keys
bun run db:local:push     # applies migrations/ to the local DB
bun run db:status         # re-print URLs and keys
```

Studio: http://127.0.0.1:54323 · API: http://127.0.0.1:54321 · DB: `postgresql://postgres:postgres@127.0.0.1:54322/postgres`

## B. Point it at a new cloud project

```bash
cd next-forge/packages/database
bunx supabase link --workdir ../.. --project-ref <NEW_PROJECT_REF>   # NOT `bun run db:link`: that script is pinned to the original project ref
bunx supabase db push --workdir ../..                                # applies 000..010
```

Then in the dashboard enable nothing extra: `vector` is created in the `extensions` schema by 000.

## C. Environment (repo root `.env`, never committed)

```
NEXT_PUBLIC_SUPABASE_URL=https://<ref>.supabase.co     # or http://127.0.0.1:54321
SUPABASE_SERVICE_ROLE_KEY=<service_role key>           # secret, server/scripts only
NEXT_PUBLIC_SUPABASE_ANON_KEY=<anon key>               # safe for browsers; RLS blocks it from pipeline tables
```

Check wiring: `node scripts/diagnose-supabase-env.mjs` (or `yarn supabase:env:diagnose`).

## D. Populate it

Run from the repo root, in this order. Dry-run first where one exists.

| Goal | Command |
|---|---|
| Preview what intake would ingest | `yarn intake:dry-run` |
| Ingest inbox files → `inbox_entries` (+ embeddings) | `yarn intake` |
| Session-aware intake | `yarn intake:orchestrate` |
| Everything (intake + code index) | `yarn intake:full` |
| Web scrape → staging → classify → promote | `yarn intake:scrape` (or `scrape:run`, `scrape:classify`, `scrape:promote`) |
| Telemetry + eval signals | `yarn telemetry:sync:dry-run`, then `yarn telemetry:sync` |

Seeded automatically by migrations: 19 taxonomy `categories` (002) and the default tenant
`00000000-0000-4000-8000-000000000001` (009). `seed.sql` is intentionally empty.

## E. Verify

```sql
select count(*) from categories;                                  -- 19
select relname from pg_class where relnamespace='public'::regnamespace
  and relkind='r' and not relrowsecurity;                         -- 0 rows
```

Cloud: run the Supabase security advisor; `rls_disabled_in_public` should be 0.

## Known gaps

- `documents`, `chunks`, `knowledge_*`, `saved_urls`, `ingestion_runs`, the `thunderstone_kb` schema and
  a few SECURITY DEFINER views exist only in the original cloud project (no repo migrations yet), so a
  new project will not have them.
- Local-first rule (`CLAUDE.md`): client data stays on this machine unless you opt in. Use option A for
  client work; use B only for non-client data.
