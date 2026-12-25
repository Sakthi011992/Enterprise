# Handoff: Pay screen

- **Status:** Option picked
- **Option picked:** A, UPI QR first (Sakthi, 19 Dec 2026)
- **Design images:** project files `design-review/2026-12-19/pay-*-today-vs-recommended.png` and `all-sizes/new-pay*`
- **Audit:** [`../../audits/2026-12-19-all-screens/01-till-and-kitchen.md`](../../audits/2026-12-19-all-screens/01-till-and-kitchen.md#3-pay-screen)
- **Users and context:** cashier at the till, captain at the table on phone

## What changes

| Area | Today | New |
| --- | --- | --- |
| Split mode | 4 chips that wrap to 2 lines on phone | One `AppSegmentedBar`: One bill, Equally, By seat, By item (icons on tablet and web) |
| Tender | Radio list: Cash, UPI (amount + reference fields), Card | Three tiles 76 dp: **UPI first**, Cash, Card |
| UPI | Type amount and UPI reference | Large QR with the amount (UPI intent `upi://pay?pa=…&am=…&tn=Order A-1`), payee name and UPI ID, "Waiting for payment…"; "Enter UPI reference by hand" as fallback |
| Cash | Keypad below the list | Shown when Cash is picked: quick notes (₹500, ₹2,000, Exact) + keypad, change to give |
| Tip | 4 chips | `AppSegmentedBar`: None, 5%, 10%, ✎ |
| Bill (tablet, web) | Share cards only | Left column: item list, totals, tip |
| After payment | — | `AppSegmentedBar`: WhatsApp, Print, None (remembers last choice per device) |
| Customer screen | — | "Show on customer screen" switch (needs Display Control Center later; hide until then) |

## Phases

1. **Now:** static outlet UPI ID from settings builds the QR with the amount; cashier taps "Paid" after the guest shows the success screen, reference optional.
2. **With gateway UPI** (PM proposal #2): dynamic QR, payment completes by itself on the callback.

## States

Waiting, paid (green tick + amount, then receipt choice), expired QR (refresh), partly paid (remaining due shown on the tiles), offline (UPI tile disabled with label "Needs internet", cash still works), no permission (exists today).

## Taps

UPI, full bill: **2 taps** in phase 2 (UPI, receipt), 3 in phase 1 (UPI, Paid, receipt). Cash with change: 3 (Cash, ₹500 or ₹2,000, Complete).

## Open questions

1. Where the outlet UPI ID lives (Settings → Payment methods looks right).
2. WhatsApp receipt uses the existing WhatsApp driver (log-only in demo).

## Accessibility check

- [x] QR on white with quiet zone in dark mode too
- [x] Amount 40 px, tabular
- [x] Status with icon + text, not colour alone
