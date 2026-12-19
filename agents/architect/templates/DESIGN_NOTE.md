# Design note: <feature>

| | |
| --- | --- |
| Status | Draft / Waiting for owner / Decided (see DECISIONS.md #N) / Superseded |
| Date | YYYY-MM-DD |
| Related | `docs/ERP_REQUIREMENTS.md` §…, `docs/phase-N/`, Designer handoff (if any) |

## Summary
One paragraph a non-developer can follow: what the feature is, who uses it,
the recommended option and why.

## The problem
- What the feature must do, for which roles (owner, manager, cashier, captain,
  bartender, kitchen, storekeeper, guest) and on which devices.
- What is out of scope for now.
- What exists today in the code that this builds on or changes.

## Options

### Option A: <name>
- **How it works:** …
- **Good:** …
- **Bad:** …
- **Effort:** S / M / L · **Risk:** low / medium / high · **Hard to change later?** yes / no

### Option B: <name>
…

### Option C: <name> (optional)
…

| | A | B | C |
| --- | --- | --- | --- |
| Effort | | | |
| Risk | | | |
| Running cost | | | |
| Works offline | | | |
| Easy to change later | | | |

## Recommendation
Option X, because … What would make us choose differently.

## Design (for the recommended option)

### Data model
- New / changed tables and fields (with tenant and outlet scoping).
- Indexes.
- What is history (append-only) vs current state.
- Migration plan (additive first; backfill; when old columns go).

### API
- Endpoints under `/api/v1/...`, method, permission, request/response shape.
- Idempotency keys for anything that takes money or stock.
- Realtime events, if any.
- Backward compatibility with older app versions.

### Screens (for the Designer)
- Screens and roles; phone / tablet / web.
- States to cover: empty, loading, error, offline, no permission, approval.
- Not visual design; that is the Designer's job.

### Sync and offline
- What keeps working without the server.
- What is queued, and in what order it syncs.
- How conflicts are resolved (who wins, what the user sees).
- Print agent / KOT behaviour.

## Build vs buy
| Choice | Effort to build | Effort to keep up | Cost | Lock-in | Privacy / compliance |
| --- | --- | --- | --- | --- | --- |
| Build | | | | | |
| <provider / library> | | | | | |

## Risks and edge cases
- For the owner: …
- For QA (edge cases to test): …

## Open questions for the owner
1. …

## Sources
- <link> (checked YYYY-MM-DD)
