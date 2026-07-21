## Why every PR's Vercel check fails while "verify" passes

Every Preview deployment dies at build time (log from spark-53udd6afh, PR #27, identical across PRs):

```
Collecting page data ...
Error: DATABASE_URL environment variable is not set
  at .next/server/app/api/user/push-subscription/route.js
> Build error occurred
[Error: Failed to collect page data for /api/user/push-subscription]
```

Root cause: `lib/db/index.ts` read `DATABASE_URL` and threw at module import. `next build` imports every route module during page-data collection, so the whole build hard-requires the secret. On Vercel, `DATABASE_URL` is scoped to Production only (`vercel env ls`), so Production deploys pass and ALL Preview deploys fail. The GitHub `verify` job never catches this because it only runs biome + tsc, never `next build`.

## Fix

Lazy-init the Drizzle/Neon client: a `Proxy` creates the real client on first property access. One file, zero call-site changes, and a genuinely missing `DATABASE_URL` still throws the exact same error, just at first query instead of at import.

Previews no longer need the production DB secret in Preview scope just to build, which is the safer default for a live payments app. (DB-backed routes in a preview still need a `DATABASE_URL` at runtime to serve data; wiring a separate preview/branch database later is optional and orthogonal.)

## Verification

- `bun run check` (biome): clean
- `bunx tsc --noEmit`: clean
- No module-scope `db.` usage anywhere in `app/` or `lib/` (grepped), so nothing touches the proxy at build time
- The Vercel Preview build on THIS PR is the end-to-end test: it runs the exact failing phase in the exact failing environment (every preview build before this fix died within ~70s)
- Same lazy-env pattern as b81a40e5 (qstash service fix)

Per the real-customer gate this needs Muammar's manual approval to merge. Merging this (or rebasing the other open PRs onto it) should turn the Vercel check green on #20, #21, #22, #24, #25, #26, #27.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
