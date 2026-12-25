# Regression checklist

Grows with every bug the QA tester agent finds. Re-run the rows for the area a
PR touches on every PR, and the whole list before a release.

Add a row for every S1 or S2 issue (and any near miss worth guarding). Keep
steps short and use demo personas by role, never passwords.

| ID | Area | Steps | Expected | Devices | Added (PR / date) |
| --- | --- | --- | --- | --- | --- |
| R1 | Billing | Cashier: open table, add 3 items, tap **Pay** twice fast | One payment recorded, one bill | All | Starter |
| R2 | Billing | Split a bill with a discount into 3; pay each part | Parts add up to the bill to the paisa; tax matches | All | Starter |
| R3 | KOT | Captain: send KOT with network off, then back on | KOT sent once, no duplicate in kitchen | Phone, tablet | Starter |
| R4 | Refunds | Manager: partial refund on a paid bill | Refund amount, tax reversal and report totals all agree | Tablet, web | Starter |
| R5 | Roles | Sign in as cashier; try owner reports via menu and direct URL | Hidden in UI and rejected by server | Web, phone | Starter |
| R6 | Outlets | Manager of two outlets switches outlet | Only that outlet's orders, stock and reports show | All | Starter |
| R7 | Stock | Storekeeper: receive stock, then sell; check stock level | Stock moves by the right quantity and unit | Tablet, web | Starter |
| R8 | Day close | Order before and after midnight; close the day | Each order on the right business day; totals match | Web | Starter |
| R9 | Theme | Every touched screen in light and dark | Text readable on glass, nothing invisible | All | Starter |
| R10 | Layout | Every touched screen at 390, 1024 and 1440 wide | No overflow, cut-off totals or unreachable buttons | All | Starter |
| R11 | Takeaway | Cashier: takeaway, add an item, pay without tapping Send | Kitchen gets the KOT (or Pay is blocked until sent); no paid order with unsent items | Web, tablet | 2026-12-21 full E2E (B-1) |
| R12 | Guest links | Scan a printed table QR; open a queue and a booking WhatsApp link on the hosted web app | Guest page opens, not a 404 | Phone | 2026-12-21 full E2E (B-2) |
| R13 | Roles | Manager opens every Settings entry | Either the screen works or a plain no-access message; never raw error text | Tablet, web | 2026-12-21 full E2E (B-4) |
