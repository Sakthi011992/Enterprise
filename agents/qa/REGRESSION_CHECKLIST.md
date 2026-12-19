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
