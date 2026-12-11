-- 010_enable_rls_remaining.sql
-- Closes Supabase advisor `rls_disabled` (critical) for 16 public tables that were
-- exposed to anon/authenticated via PostgREST.
--
-- Access model (matches 007_scrape_staging / 009_observability_tenant):
--   service_role   : full access on every table (all ingest/pipeline scripts use the service key;
--                    Prisma/direct-DB connections bypass RLS as table owner)
--   authenticated  : tenant-scoped read/write where the table has tenant_id
--                    (app.current_tenant_id), read-only on static reference tables,
--                    no access to everything else
--   anon           : no access
--
-- Idempotent: safe to re-run. Tables missing from a given database are skipped.

DO $$
DECLARE
  tbl text;

  -- tables with tenant_id: tenant isolation for authenticated
  tenant_tables text[] := ARRAY['telemetry_events', 'eval_sessions', 'eval_signals'];

  -- static reference/taxonomy tables: authenticated read-only
  reference_tables text[] := ARRAY[
    'categories', 'output_schemas', 'telemetry_categories',
    'eval_themes', 'agent_skills', 'eval_catalogue_scores'
  ];

  -- internal pipeline/telemetry tables: service_role only
  internal_tables text[] := ARRAY[
    'copilot_sessions', 'copilot_tool_calls', 'tool_metrics',
    'skill_invocations', 'intake_pipeline_runs',
    'eval_events', 'eval_contract_results'
  ];
BEGIN
  FOREACH tbl IN ARRAY tenant_tables || reference_tables || internal_tables
  LOOP
    IF to_regclass(format('public.%I', tbl)) IS NULL THEN
      RAISE NOTICE 'skip %: table not present', tbl;
      CONTINUE;
    END IF;

    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', tbl);

    -- service_role: full access
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', tbl || '_service_all', tbl);
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR ALL TO service_role USING (true) WITH CHECK (true)',
      tbl || '_service_all', tbl
    );
  END LOOP;

  FOREACH tbl IN ARRAY tenant_tables
  LOOP
    IF to_regclass(format('public.%I', tbl)) IS NULL THEN CONTINUE; END IF;
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', tbl || '_tenant_isolation', tbl);
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR ALL TO authenticated
         USING (tenant_id = nullif(current_setting(''app.current_tenant_id'', true), '''')::uuid)
         WITH CHECK (tenant_id = nullif(current_setting(''app.current_tenant_id'', true), '''')::uuid)',
      tbl || '_tenant_isolation', tbl
    );
  END LOOP;

  FOREACH tbl IN ARRAY reference_tables
  LOOP
    IF to_regclass(format('public.%I', tbl)) IS NULL THEN CONTINUE; END IF;
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', tbl || '_authenticated_select', tbl);
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR SELECT TO authenticated USING (true)',
      tbl || '_authenticated_select', tbl
    );
  END LOOP;
END $$;
