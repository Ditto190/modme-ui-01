-- 000_baseline_schema.sql
-- Self-contained baseline of the pipeline tables, introspected from the live
-- `modme-next-forge` project. Replaces the implicit "run `prisma db push` first"
-- precondition of 001-009, so `supabase db reset` works on an empty database.
-- Idempotent (IF NOT EXISTS) so it is a no-op on a database that already has these tables.
-- Not included (separate tracks, no repo migrations yet): documents/chunks/knowledge_*,
-- saved_urls/ingestion_runs, thunderstone_kb schema, Page stub.

CREATE SCHEMA IF NOT EXISTS extensions;
CREATE EXTENSION IF NOT EXISTS vector WITH SCHEMA extensions;
SET search_path = public, extensions;

-- ---------------------------------------------------------------- tables
CREATE TABLE IF NOT EXISTS tenants (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  slug text NOT NULL,
  name text NOT NULL,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT tenants_pkey PRIMARY KEY (id),
  CONSTRAINT tenants_slug_key UNIQUE (slug)
);

CREATE TABLE IF NOT EXISTS categories (
  id text NOT NULL DEFAULT gen_random_uuid(),
  name text NOT NULL,
  slug text NOT NULL,
  description text,
  parent_id text,
  created_at timestamp(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT categories_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS inbox_entries (
  id text NOT NULL DEFAULT gen_random_uuid(),
  content_hash text NOT NULL,
  source_file text NOT NULL,
  source_format text NOT NULL,
  raw_content text,
  extracted_text text,
  title text,
  summary text,
  agent_name text,
  agent_role text,
  session_id text,
  branch_name text,
  pr_number integer,
  tags text[],
  severity text NOT NULL DEFAULT 'medium',
  entry_type text,
  status text NOT NULL DEFAULT 'indexed',
  storage_url text,
  category_id text,
  created_at timestamp(3) NOT NULL DEFAULT now(),
  updated_at timestamp(3) NOT NULL DEFAULT now(),
  archived_at timestamp(3),
  archive_location text,
  embedding vector(384),
  CONSTRAINT inbox_entries_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS entry_relations (
  id text NOT NULL DEFAULT gen_random_uuid(),
  from_entry_id text NOT NULL,
  to_entry_id text NOT NULL,
  relation_type text NOT NULL,
  confidence double precision NOT NULL DEFAULT 1.0,
  created_at timestamp(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT entry_relations_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS output_schemas (
  id text NOT NULL DEFAULT gen_random_uuid(),
  schema_type text NOT NULL,
  name text NOT NULL,
  slug text NOT NULL,
  version text NOT NULL DEFAULT '1.0.0',
  schema jsonb NOT NULL,
  source_entry_id text,
  created_at timestamp(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT output_schemas_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS output_artefacts (
  id text NOT NULL DEFAULT gen_random_uuid(),
  artefact_type text NOT NULL,
  title text NOT NULL,
  content text NOT NULL,
  file_path text,
  status text NOT NULL DEFAULT 'draft',
  source_entry_id text,
  schema_id text,
  created_at timestamp(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT output_artefacts_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS copilot_sessions (
  session_id text NOT NULL,
  started_at timestamptz,
  ended_at timestamptz,
  model text,
  reasoning_effort text,
  branch text,
  repository text,
  cwd text,
  host_type text,
  producer text,
  copilot_version text,
  total_turns integer DEFAULT 0,
  total_tool_calls integer DEFAULT 0,
  tool_success_count integer DEFAULT 0,
  tool_failure_count integer DEFAULT 0,
  duration_ms bigint,
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now(),
  CONSTRAINT copilot_sessions_pkey PRIMARY KEY (session_id)
);

CREATE TABLE IF NOT EXISTS copilot_tool_calls (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  session_id text,
  tool_call_id text,
  tool_name text NOT NULL,
  turn_id text,
  interaction_id text,
  model text,
  started_at timestamptz,
  completed_at timestamptz,
  duration_ms bigint,
  success boolean,
  error_code text,
  error_message text,
  arguments jsonb DEFAULT '{}'::jsonb,
  created_at timestamptz DEFAULT now(),
  CONSTRAINT copilot_tool_calls_pkey PRIMARY KEY (id),
  CONSTRAINT copilot_tool_calls_tool_call_id_key UNIQUE (tool_call_id)
);

CREATE TABLE IF NOT EXISTS tool_metrics (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  tool_name text NOT NULL,
  metric_date date NOT NULL,
  invocations integer DEFAULT 0,
  success_count integer DEFAULT 0,
  failure_count integer DEFAULT 0,
  success_rate double precision,
  avg_duration_ms double precision,
  p95_duration_ms double precision,
  popularity_score double precision DEFAULT 0,
  trending_score double precision DEFAULT 0,
  updated_at timestamptz DEFAULT now(),
  CONSTRAINT tool_metrics_pkey PRIMARY KEY (id),
  CONSTRAINT tool_metrics_tool_name_metric_date_key UNIQUE (tool_name, metric_date)
);

CREATE TABLE IF NOT EXISTS agent_skills (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  skill_key text NOT NULL,
  name text NOT NULL,
  description text,
  author text,
  version text,
  tags text[],
  source text DEFAULT 'awesome-copilot',
  invocations integer DEFAULT 0,
  popularity_score double precision DEFAULT 0,
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now(),
  CONSTRAINT agent_skills_pkey PRIMARY KEY (id),
  CONSTRAINT agent_skills_skill_key_key UNIQUE (skill_key)
);

CREATE TABLE IF NOT EXISTS skill_invocations (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  session_id text,
  skill_key text,
  invoked_at timestamptz,
  success boolean,
  duration_ms bigint,
  eval_json jsonb DEFAULT '{}'::jsonb,
  created_at timestamptz DEFAULT now(),
  CONSTRAINT skill_invocations_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS intake_pipeline_runs (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  run_at timestamptz DEFAULT now(),
  source_path text,
  sessions_parsed integer DEFAULT 0,
  tool_calls_upserted integer DEFAULT 0,
  metrics_written integer DEFAULT 0,
  errors integer DEFAULT 0,
  status text DEFAULT 'pending',
  error_detail text,
  duration_ms bigint,
  CONSTRAINT intake_pipeline_runs_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS eval_themes (
  id text NOT NULL,
  label text NOT NULL,
  description text,
  taxonomy_code text,
  aliases jsonb NOT NULL DEFAULT '[]'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT eval_themes_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS eval_sessions (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  external_session_id text NOT NULL,
  agent text,
  worktree_path text,
  branch text,
  started_at timestamptz,
  ended_at timestamptz,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  tenant_id uuid NOT NULL DEFAULT '00000000-0000-4000-8000-000000000001'::uuid,
  CONSTRAINT eval_sessions_external_session_id_key UNIQUE (external_session_id),
  CONSTRAINT eval_sessions_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS eval_signals (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  session_id uuid,
  theme_id text,
  source text NOT NULL,
  title text NOT NULL,
  description text,
  impact text NOT NULL DEFAULT 'medium',
  evidence jsonb NOT NULL DEFAULT '{}'::jsonb,
  taxonomy_code text,
  created_at timestamptz NOT NULL DEFAULT now(),
  tenant_id uuid NOT NULL DEFAULT '00000000-0000-4000-8000-000000000001'::uuid,
  CONSTRAINT eval_signals_impact_check CHECK (impact = ANY (ARRAY['low','medium','high'])),
  CONSTRAINT eval_signals_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS eval_events (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  pipeline text NOT NULL DEFAULT 'agent-eval',
  mode text NOT NULL DEFAULT 'collect',
  trigger_source text NOT NULL DEFAULT 'manual',
  status text NOT NULL DEFAULT 'running',
  started_at timestamptz NOT NULL DEFAULT now(),
  finished_at timestamptz,
  stats jsonb NOT NULL DEFAULT '{}'::jsonb,
  error_message text,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  CONSTRAINT eval_events_pkey PRIMARY KEY (id),
  CONSTRAINT eval_events_status_check CHECK (status = ANY (ARRAY['running','completed','failed','skipped']))
);

CREATE TABLE IF NOT EXISTS eval_contract_results (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  eval_event_id uuid,
  contract_name text NOT NULL,
  rule_id text NOT NULL,
  passed boolean NOT NULL,
  severity text NOT NULL,
  evidence jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT eval_contract_results_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS eval_catalogue_scores (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  catalogue_item_id uuid,
  external_id text,
  timeframe text NOT NULL DEFAULT '30d',
  behavioral_score numeric(5,4),
  eval_pass_rate numeric(5,4),
  local_usage numeric(5,4),
  composite_score numeric(5,4),
  metrics jsonb NOT NULL DEFAULT '{}'::jsonb,
  captured_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT eval_catalogue_scores_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS scrape_manifests (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  slug text NOT NULL,
  seeds jsonb NOT NULL,
  rules jsonb NOT NULL,
  schedule text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT scrape_manifests_pkey PRIMARY KEY (id),
  CONSTRAINT scrape_manifests_slug_key UNIQUE (slug)
);

CREATE TABLE IF NOT EXISTS scrape_jobs (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  manifest_id uuid NOT NULL,
  status text NOT NULL DEFAULT 'pending',
  started_at timestamptz,
  completed_at timestamptz,
  error text,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT scrape_jobs_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS scrape_pages (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  job_id uuid NOT NULL,
  url text NOT NULL,
  content_hash text NOT NULL,
  html text,
  text text,
  status text NOT NULL DEFAULT 'raw',
  inbox_entry_id text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT scrape_pages_content_hash_key UNIQUE (content_hash),
  CONSTRAINT scrape_pages_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS scrape_classifications (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  page_id uuid NOT NULL,
  entry_type text NOT NULL,
  severity text NOT NULL DEFAULT 'medium',
  agent_role text,
  title text NOT NULL,
  summary text NOT NULL,
  tags text[] NOT NULL DEFAULT '{}'::text[],
  features jsonb NOT NULL DEFAULT '{}'::jsonb,
  promoted_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT scrape_classifications_page_id_key UNIQUE (page_id),
  CONSTRAINT scrape_classifications_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS telemetry_categories (
  id text NOT NULL,
  name text NOT NULL,
  description text,
  created_at timestamp(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT telemetry_categories_name_key UNIQUE (name),
  CONSTRAINT telemetry_categories_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS telemetry_events (
  id text NOT NULL DEFAULT gen_random_uuid(),
  session_id text,
  message text NOT NULL,
  source text NOT NULL,
  level text NOT NULL DEFAULT 'info',
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  category_id text,
  created_at timestamp(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  tenant_id uuid NOT NULL DEFAULT '00000000-0000-4000-8000-000000000001'::uuid,
  CONSTRAINT telemetry_events_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS pipeline_runs (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  tenant_id uuid NOT NULL DEFAULT '00000000-0000-4000-8000-000000000001'::uuid,
  pipeline text NOT NULL DEFAULT 'telemetry',
  mode text NOT NULL DEFAULT 'collect',
  trigger_source text NOT NULL DEFAULT 'manual',
  status text NOT NULL DEFAULT 'running',
  started_at timestamptz NOT NULL DEFAULT now(),
  finished_at timestamptz,
  source_path text,
  stats jsonb NOT NULL DEFAULT '{}'::jsonb,
  error_message text,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  sessions_parsed integer NOT NULL DEFAULT 0,
  tool_calls_upserted integer NOT NULL DEFAULT 0,
  metrics_written integer NOT NULL DEFAULT 0,
  errors integer NOT NULL DEFAULT 0,
  duration_ms bigint,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT pipeline_runs_pkey PRIMARY KEY (id),
  CONSTRAINT pipeline_runs_status_check CHECK (status = ANY (ARRAY['running','completed','failed','skipped']))
);

-- ---------------------------------------------------------------- foreign keys
DO $$
DECLARE fk record;
BEGIN
  FOR fk IN SELECT * FROM (VALUES
    ('categories','categories_parent_id_fkey','FOREIGN KEY (parent_id) REFERENCES categories(id) ON UPDATE CASCADE ON DELETE SET NULL'),
    ('copilot_tool_calls','copilot_tool_calls_session_id_fkey','FOREIGN KEY (session_id) REFERENCES copilot_sessions(session_id) ON DELETE CASCADE'),
    ('entry_relations','entry_relations_from_entry_id_fkey','FOREIGN KEY (from_entry_id) REFERENCES inbox_entries(id) ON UPDATE CASCADE ON DELETE RESTRICT'),
    ('entry_relations','entry_relations_to_entry_id_fkey','FOREIGN KEY (to_entry_id) REFERENCES inbox_entries(id) ON UPDATE CASCADE ON DELETE RESTRICT'),
    ('eval_contract_results','eval_contract_results_eval_event_id_fkey','FOREIGN KEY (eval_event_id) REFERENCES eval_events(id) ON DELETE CASCADE'),
    ('eval_sessions','eval_sessions_tenant_id_fkey','FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE RESTRICT'),
    ('eval_signals','eval_signals_session_id_fkey','FOREIGN KEY (session_id) REFERENCES eval_sessions(id) ON DELETE SET NULL'),
    ('eval_signals','eval_signals_tenant_id_fkey','FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE RESTRICT'),
    ('eval_signals','eval_signals_theme_id_fkey','FOREIGN KEY (theme_id) REFERENCES eval_themes(id) ON DELETE SET NULL'),
    ('inbox_entries','inbox_entries_category_id_fkey','FOREIGN KEY (category_id) REFERENCES categories(id) ON UPDATE CASCADE ON DELETE SET NULL'),
    ('output_artefacts','output_artefacts_schema_id_fkey','FOREIGN KEY (schema_id) REFERENCES output_schemas(id) ON UPDATE CASCADE ON DELETE SET NULL'),
    ('output_artefacts','output_artefacts_source_entry_id_fkey','FOREIGN KEY (source_entry_id) REFERENCES inbox_entries(id) ON UPDATE CASCADE ON DELETE SET NULL'),
    ('pipeline_runs','pipeline_runs_tenant_id_fkey','FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE RESTRICT'),
    ('scrape_classifications','scrape_classifications_page_id_fkey','FOREIGN KEY (page_id) REFERENCES scrape_pages(id) ON DELETE CASCADE'),
    ('scrape_jobs','scrape_jobs_manifest_id_fkey','FOREIGN KEY (manifest_id) REFERENCES scrape_manifests(id) ON DELETE CASCADE'),
    ('scrape_pages','scrape_pages_inbox_entry_id_fkey','FOREIGN KEY (inbox_entry_id) REFERENCES inbox_entries(id) ON DELETE SET NULL'),
    ('scrape_pages','scrape_pages_job_id_fkey','FOREIGN KEY (job_id) REFERENCES scrape_jobs(id) ON DELETE CASCADE'),
    ('skill_invocations','skill_invocations_session_id_fkey','FOREIGN KEY (session_id) REFERENCES copilot_sessions(session_id) ON DELETE CASCADE'),
    ('skill_invocations','skill_invocations_skill_key_fkey','FOREIGN KEY (skill_key) REFERENCES agent_skills(skill_key) ON DELETE SET NULL'),
    ('telemetry_events','telemetry_events_category_id_fkey','FOREIGN KEY (category_id) REFERENCES telemetry_categories(id) ON DELETE SET NULL'),
    ('telemetry_events','telemetry_events_tenant_id_fkey','FOREIGN KEY (tenant_id) REFERENCES tenants(id) ON DELETE RESTRICT')
  ) AS v(tbl, name, def)
  LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = fk.name AND conrelid = fk.tbl::regclass) THEN
      EXECUTE format('ALTER TABLE %I ADD CONSTRAINT %I %s', fk.tbl, fk.name, fk.def);
    END IF;
  END LOOP;
END $$;

-- ---------------------------------------------------------------- indexes
CREATE UNIQUE INDEX IF NOT EXISTS categories_name_key ON categories (name);
CREATE UNIQUE INDEX IF NOT EXISTS categories_slug_key ON categories (slug);
CREATE UNIQUE INDEX IF NOT EXISTS entry_relations_from_entry_id_to_entry_id_relation_type_key ON entry_relations (from_entry_id, to_entry_id, relation_type);
CREATE UNIQUE INDEX IF NOT EXISTS inbox_entries_content_hash_key ON inbox_entries (content_hash);
CREATE UNIQUE INDEX IF NOT EXISTS output_schemas_slug_key ON output_schemas (slug);

CREATE INDEX IF NOT EXISTS idx_agent_skills_popularity ON agent_skills (popularity_score DESC);
CREATE INDEX IF NOT EXISTS idx_agent_skills_skill_key ON agent_skills (skill_key);
CREATE INDEX IF NOT EXISTS idx_agent_skills_tags ON agent_skills USING gin (tags);
CREATE INDEX IF NOT EXISTS idx_copilot_sessions_model ON copilot_sessions (model);
CREATE INDEX IF NOT EXISTS idx_copilot_sessions_repository ON copilot_sessions (repository);
CREATE INDEX IF NOT EXISTS idx_copilot_sessions_started_at ON copilot_sessions (started_at);
CREATE INDEX IF NOT EXISTS idx_eval_catalogue_scores_external ON eval_catalogue_scores (external_id, captured_at DESC);
CREATE INDEX IF NOT EXISTS idx_eval_contract_results_event ON eval_contract_results (eval_event_id);
CREATE INDEX IF NOT EXISTS idx_eval_events_started ON eval_events (started_at DESC);
CREATE INDEX IF NOT EXISTS idx_eval_sessions_started ON eval_sessions (started_at DESC);
CREATE INDEX IF NOT EXISTS idx_eval_signals_created ON eval_signals (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_eval_signals_impact ON eval_signals (impact);
CREATE INDEX IF NOT EXISTS idx_eval_signals_theme ON eval_signals (theme_id);
CREATE INDEX IF NOT EXISTS idx_inbox_entries_category ON inbox_entries (category_id);
CREATE INDEX IF NOT EXISTS idx_inbox_entries_embedding ON inbox_entries USING ivfflat (embedding vector_cosine_ops) WITH (lists = 100);
CREATE INDEX IF NOT EXISTS idx_inbox_entries_format ON inbox_entries (source_format);
CREATE INDEX IF NOT EXISTS idx_inbox_entries_status_created ON inbox_entries (status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_inbox_entries_tags ON inbox_entries USING gin (tags);
CREATE INDEX IF NOT EXISTS idx_inbox_entries_text_search ON inbox_entries USING gin (to_tsvector('english'::regconfig, (COALESCE(extracted_text, '') || ' ' || COALESCE(title, ''))));
CREATE INDEX IF NOT EXISTS idx_pipeline_runs_pipeline_status ON pipeline_runs (pipeline, status, started_at DESC);
CREATE INDEX IF NOT EXISTS idx_pipeline_runs_tenant_created ON pipeline_runs (tenant_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_scrape_classifications_page_id ON scrape_classifications (page_id);
CREATE INDEX IF NOT EXISTS idx_scrape_classifications_unpromoted ON scrape_classifications (created_at) WHERE promoted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_scrape_jobs_manifest_id ON scrape_jobs (manifest_id);
CREATE INDEX IF NOT EXISTS idx_scrape_jobs_manifest_started ON scrape_jobs (manifest_id, started_at DESC);
CREATE INDEX IF NOT EXISTS idx_scrape_pages_inbox_entry_id ON scrape_pages (inbox_entry_id);
CREATE INDEX IF NOT EXISTS idx_scrape_pages_job_id ON scrape_pages (job_id);
CREATE INDEX IF NOT EXISTS idx_scrape_pages_job_status ON scrape_pages (job_id, status);
CREATE INDEX IF NOT EXISTS idx_scrape_pages_status_raw ON scrape_pages (job_id, created_at) WHERE status = 'raw';
CREATE INDEX IF NOT EXISTS idx_skill_invocations_at ON skill_invocations (invoked_at);
CREATE INDEX IF NOT EXISTS idx_skill_invocations_session ON skill_invocations (session_id);
CREATE INDEX IF NOT EXISTS idx_skill_invocations_skill ON skill_invocations (skill_key);
CREATE INDEX IF NOT EXISTS idx_tool_calls_session_id ON copilot_tool_calls (session_id);
CREATE INDEX IF NOT EXISTS idx_tool_calls_started_at ON copilot_tool_calls (started_at);
CREATE INDEX IF NOT EXISTS idx_tool_calls_success ON copilot_tool_calls (success);
CREATE INDEX IF NOT EXISTS idx_tool_calls_tool_name ON copilot_tool_calls (tool_name);
CREATE INDEX IF NOT EXISTS idx_tool_metrics_date ON tool_metrics (metric_date);
CREATE INDEX IF NOT EXISTS idx_tool_metrics_popularity ON tool_metrics (popularity_score DESC);
CREATE INDEX IF NOT EXISTS idx_tool_metrics_tool_name ON tool_metrics (tool_name);
