# QA report: PR #<number> — <feature>

<!-- Save as agents/qa/reports/<number>-<feature>.md. Write for someone who
does not read code. Delete hints in angle brackets. -->

| | |
| --- | --- |
| **Result** | <Pass / Pass with issues / Fail> |
| **Merge recommendation** | <Merge / Merge after fixes / Do not merge> |
| **Tested by / on** | QA tester agent, <date> |
| **Build** | <branch @ commit>, APK <CI run link>, web <URL or local> |
| **Backend** | <local seeded / hosted demo> (demo data only) |

## Summary

<Three to five sentences: what was tested, for whom, what works, the most
important problems, and why the recommendation.>

## Test plan

| # | Journey | Persona | Edge cases covered |
| --- | --- | --- | --- |
| J1 | <e.g. dine-in order → split bill → UPI + cash → print> | Cashier | Double tap, offline mid-payment, rounding |

Regression rows re-run: <IDs or "none">

## Automated checks

| Check | Result | Notes |
| --- | --- | --- |
| Backend tsc / build / jest | | |
| Flutter analyze / test | | |
| Web release build | | |
| Print agent build | | |
| CI: backend, frontend, print-agent, web, APK | | |

## Coverage

| Journey | Phone L | Phone D | Tablet L | Tablet D | Web L | Web D |
| --- | --- | --- | --- | --- | --- | --- |
| J1 | ✅ | ✅ | ⚠️ | ✅ | ✅ | ❌ |

✅ works · ⚠️ works with issues · ❌ broken · — not tested (say why)

Also tried: <largest text / low-end device / Hindi / rotate>

## Functional issues

### F1 — <short title> · <S1/S2/S3/S4>
- **Where:** <device, light/dark, screen, persona>
- **Steps to reproduce:**
  1. <…>
  2. <…>
- **Expected:** <…>
- **Actual:** <…>
- **Evidence:** <screenshot / recording / log line, with personal data blurred>
- **Regression row added:** <ID or "no">

## User-experience issues

### UX1 — <short title> · <S1/S2/S3/S4>
- **Who and when:** <persona, moment, device: e.g. "cashier at a busy till, tablet, dark">
- **What happens:** <the friction or confusion, with tap counts or timings>
- **Why it matters:** <effect on the person or the business>
- **Suggestion:** <what would make it easier, linked to the handoff if relevant>
- **Evidence:** <screenshot / recording>

Areas checked: friction · confusion · feedback · error messages · tap targets
· one-hand use · speed at the till · readability · numbers · consistency · undo

## What works well

- <Things that felt good to use, so they are kept>

## Merge recommendation

<Merge / Merge after fixes / Do not merge.> <If not "Merge": the list of
issues that must be fixed first, by ID.>

## Not tested

- <Anything skipped, and why (e.g. no printer available)>
