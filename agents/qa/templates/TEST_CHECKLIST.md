# Test checklist

<!-- Work through this for every PR. Tick what was done; write "n/a" with a
reason where something does not apply. Copy the results into the report. -->

## Before testing
- [ ] Read the PR description, changed files and CI results
- [ ] Read the Designer handoff note (or noted "no UI")
- [ ] Read the phase plan and its "Known gaps"
- [ ] Picked the regression rows for the touched area
- [ ] Wrote the test plan: journeys, personas, edge cases, devices

## Automated checks
- [ ] Backend: `tsc`, `build`, `jest`
- [ ] Frontend: `flutter analyze`, `flutter test`, web release build
- [ ] Print agent build (if touched)
- [ ] CI on the PR: backend, frontend, print-agent, web build, Android APK

## Devices and modes
Each journey on each cell:

| | Light | Dark |
| --- | --- | --- |
| Phone (APK, and web 390 × 844) | [ ] | [ ] |
| Tablet landscape (APK, and web 1024 × 768) | [ ] | [ ] |
| Tablet portrait (768 × 1024) | [ ] | [ ] |
| Web (1440 × 900 and 1280 × 800) | [ ] | [ ] |

- [ ] Largest system text size
- [ ] Low-end or throttled device
- [ ] Hindi (`hi`)
- [ ] Rotate / resize mid-task

## Functional behaviour
- [ ] Happy path for every journey in the plan
- [ ] Every state in the handoff: empty, loading, error, offline, success, no permission
- [ ] Empty data (first run)
- [ ] Offline, slow server, server down mid-action; retry does not duplicate
- [ ] Double taps on pay, KOT, save, print, refund
- [ ] Wrong roles: hidden in UI **and** rejected by the server
- [ ] Money: rounding, discounts, splits, refunds, zero/negative, large amounts, ₹ format
- [ ] Tax: GST incl./excl., CGST/SGST vs IGST, liquor; bill matches totals
- [ ] Two devices on the same table or bill
- [ ] Day close, midnight, time zone on reports
- [ ] Outlet and tenant separation
- [ ] Bad input: long text, Hindi, emoji, letters in numbers, huge quantities
- [ ] Interruptions: background, refresh, back button, rotate
- [ ] Printing (KOT and bill) where the feature prints
- [ ] Reports and totals match the transactions just made

## User experience (per persona)
- [ ] **Friction:** counted taps for the most common task; compare with the handoff
- [ ] **Confusion:** every label, icon and message understood without help
- [ ] **Feedback:** every action shows it worked (or why not, and what to do)
- [ ] **Errors:** messages are plain language and say the next step
- [ ] **Tap targets:** ≥ 48 × 48 dp; destructive buttons apart from normal ones
- [ ] **One hand:** main actions reachable by thumb on phone
- [ ] **Speed at the till:** no slow screens or endless spinners in the core journey
- [ ] **Readability:** contrast in light and dark on glass; readable at arm's length
- [ ] **Numbers:** ₹ amounts and quantities easy to scan; no cut-off totals
- [ ] **Consistency:** same patterns as the rest of the app (`AppSegmentedBar` for top selectors)
- [ ] **Undo / correction:** mistakes are easy to fix without a manager where safe

## After testing
- [ ] Report written from `TEST_REPORT.md`, with evidence for each issue
- [ ] No passwords, PINs, tokens, real phones or e-mails in report or screenshots
- [ ] Summary posted on the PR
- [ ] Regression rows added for S1/S2 and near misses
