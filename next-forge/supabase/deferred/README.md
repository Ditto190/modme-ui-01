# Deferred migrations

Not applied by the Supabase CLI (it only reads `../migrations/`).

- `011_catalogue_items.sql`, `012_catalogue_rls.sql` need the `catalogue_items` and
  `catalogue_popularity_snapshots` tables, which exist in neither `schema.prisma` nor any
  migration. Add the Prisma models and create the tables first, then move both files into
  `../migrations/` (renumber if 011+ is taken).
