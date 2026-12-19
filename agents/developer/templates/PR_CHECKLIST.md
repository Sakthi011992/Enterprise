# <Phase N: feature name>

<!-- Copy this into the PR description. Write the summary for someone who
does not read code. Delete hints in angle brackets. -->

## Summary (plain language)

<What changed for the people using the app, in three to five sentences. Who
benefits, on which screens, and what they can now do.>

- **Designer handoff:** `agents/designer/designs/<feature>/HANDOFF.md` (or "no UI")
- **Phase plan:** `docs/phase-N/PLAN.md`
- **Assumptions made:** <anything decided without asking, and why>

## How to try it

1. <Sign in as …, go to …, tap …>
2. <What you should see>

## Known gaps

- <What is not done yet, and whether it is planned>

## Scenario check

Walked the whole journey for: <roles>. Logic gaps found are listed below,
fixed or not.

| Scenario | Result | Gap found / fixed |
| --- | --- | --- |
| Empty data | | |
| Offline or slow server | | |
| Double taps (pay, KOT, save, print) | | |
| Wrong roles (UI and server) | | |
| Money rounding, discounts, splits, refunds | | |
| Tax (GST incl./excl., CGST/SGST vs IGST, liquor) | | |
| Two devices at once | | |
| Day close / midnight / time zone | | |
| Tenant and outlet separation | | |

## Logging and telemetry

- [ ] Key events logged as structured lines with `requestId` (and order/bill id)
- [ ] Correct levels; no `debug` noise at `info`
- [ ] No passwords, PINs, tokens, card/UPI, phone or e-mail in logs or telemetry
- [ ] Nothing logged inside tight loops; repeated errors rate-limited
- [ ] Errors captured with version, device, tenant, screen
- [ ] Latency / failure / health metrics added where the feature needs them
- [ ] Usage counted without personal data; consent and opt-out respected
- [ ] Sampled and batched so the till is not slowed

## Code quality

- [ ] New files have a header (purpose, phase)
- [ ] Comments explain why; tricky money/tax/stock/time functions have a note
- [ ] Reused `core/ui` components; top selectors use `AppSegmentedBar`
- [ ] Theme tokens only, no raw hex
- [ ] Strings in `.arb` files (en and hi)

## Repo habits

- [ ] Did not run `dart format` on existing files
- [ ] Did not commit regenerated `app_localizations*.dart` files
- [ ] One phase only; no unrelated clean-ups

## Tests and CI

- [ ] Backend: `tsc`, `build`, `jest` pass; new specs for new rules
- [ ] Frontend: `flutter analyze`, `flutter test`, web build pass; widget tests for new screens
- [ ] Print agent builds (if touched)
- [ ] CI green: backend, frontend, print-agent, web build, Android APK
- [ ] No test skipped or deleted to get green

## Docs

- [ ] `docs/phase-N/INTEGRATION.md` updated, including "Known gaps / follow-ups"
- [ ] `docs/API.md` / `docs/ERD.md` updated if endpoints or tables changed

## Safety

- [ ] No secrets, keys, `.env` or business plans committed (public repo)
- [ ] No change to prices, real data or production settings
- [ ] Security issues found are listed here: <list or "none">
- [ ] Not merging this PR myself; waiting for owner review
