# Smart Attend — Deployment Guide

This guide covers deploying Supabase database migrations, Edge Functions, required secrets, and verification tests.

## 1. Prerequisites

- [Supabase CLI](https://supabase.com/docs/guides/cli) (`supabase login` and `supabase link --project-ref <PROJECT_REF>`)
- Node.js 24+ (or Deno) for Edge Function unit tests
- Flutter SDK for app analysis and widget/unit tests

## 2. Apply Database Migrations

Push all timestamped migrations in `supabase/migrations/` to your linked Supabase project:

```bash
supabase db push
```

Verify the schema and RPCs locally (optional, requires Docker):

```bash
supabase start
supabase db reset
```

## 3. Configure Edge Function Secrets

Set required secrets in Supabase before deploying Edge Functions:

```bash
# Play Integrity enforcement for submit-presence ('true' in production, 'false' in staging/dev)
supabase secrets set REQUIRE_INTEGRITY=true

# Required when REQUIRE_INTEGRITY=true (used by verify-integrity)
supabase secrets set PLAY_INTEGRITY_PACKAGE_NAME=com.example.gstu_attendence
supabase secrets set GOOGLE_SERVICE_ACCOUNT_JSON="$(cat path/to/service-account.json)"
```

> `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `SUPABASE_SERVICE_ROLE_KEY` are injected automatically by Supabase Edge Functions.

## 4. Deploy Edge Functions

Deploy `submit-presence` and `verify-integrity` (plus optional helper functions):

```bash
supabase functions deploy verify-integrity
supabase functions deploy submit-presence
supabase functions deploy device-heartbeat
supabase functions deploy maps-places
```

## 5. Run Verification Tests

### Edge Function unit tests (scoring & validation)
```bash
node --test supabase/functions/submit-presence/scoring.test.ts
# or with Deno:
deno test supabase/functions/submit-presence/scoring.test.ts
```

### Flutter static analysis & tests
```bash
flutter analyze
flutter test
```

### SQL RPC tests (against a migrated Postgres/Supabase DB)
```bash
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/part9a_zone_model.test.sql
```
