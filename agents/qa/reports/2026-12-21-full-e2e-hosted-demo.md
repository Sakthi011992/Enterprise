# QA report: full end-to-end test of the hosted demo (21 Dec 2026)

**Tester:** QA agent · **Build:** `main` at c46e901 (PR 53 merged), web app built locally against the hosted API
**Backend:** hosted demo API on Render · **Data:** demo data only (all test orders voided afterwards)
**Result:** **Fail** (2 blockers, 4 major). Most journeys work; the blockers are fixable and listed first.

## How it was tested
- **API:** 145 read endpoints × 14 demo personas (2,030 calls, 0 server errors, all under 3 s), then a scripted
  money journey: dine-in order → KOT/BOT → discount → bill → split UPI + cash → close → refund → X report, Z preview, GST summary.
- **App (Flutter web, Playwright):** 56 screens on **web 1440×900 light** (admin), **tablet 1024×768 light** (manager)
  and **phone 390×844 dark** (admin) = 168 screenshots; sign-in for 8 personas + wrong password;
  a tapped-through takeaway sale as cashier; guest pages (table QR, queue, booking, online ordering, kiosk).
- Note: GitHub Pages is blocked from the test machine, so the same web app was served locally. Everything else is the real hosted demo.

## Feature results

| Area | Result | Notes |
| --- | --- | --- |
| Sign-in | ✅ Pass | All 14 personas sign in; each lands on its home screen; wrong password shows "Wrong username or password." |
| Home / Dashboard | ⚠️ Pass with issues | Numbers match the sales made. "Open tables 2 of 23" counts tables in *Cleaning* (B-7) |
| POS / Start an order | ❌ **Fail** | Takeaway can be paid and closed without ever sending the KOT (B-1) |
| Pay | ✅ Pass | Split equally, UPI + cash with change, tip options, double payment blocked, captain blocked, refund needs manager |
| Bill / GST maths | ✅ Pass | 10% discount skips liquor; GST 5% split CGST/SGST to the paisa; VAT 20% on liquor; round-off correct; Rooftop +10% applied |
| Floor plan | ✅ Pass | Map and list load on all sizes; status chips correct |
| KDS | ✅ Pass | KOT to kitchen, BOT to bar, start → bump → "Ready to serve" → captain sees it; double bump blocked |
| Menu | ⚠️ Pass with issues | 3 items with no category (Coffee, Pizza, Water Bottle); Modifier groups broken on phone (U-2) |
| Inventory / Stock count | ✅ Pass | Stock value, below-par, items, counts load |
| Purchasing / Supply | ✅ Pass | Orders, reorder suggestions (2 draft POs), supply board load. No PO was created (not to change demo stock) |
| Accounting / GST | ⚠️ Pass with issues | GST summary correct. Books, journals and trial balance are empty because no day was ever closed on the demo (B-6) |
| Day close | ✅ Pass | Z preview right: cash ₹668 (₹718 − ₹50 refund), UPI ₹718, discount and refund counted. Day was **not** locked (would freeze the demo) |
| Staff / HR | ✅ Pass | Roster, leave, staff load for manager/HR; admin's "My shifts" explains there is no staff profile |
| Guests / Table QR | ❌ **Fail** | Printed QR links open a 404 page (B-2). Inside the app the guest flow works: OTP, menu, order round, call waiter |
| Walk-in queue / Booking | ⚠️ Pass with issues | Pages work in the app; the WhatsApp status links have the same 404 problem (B-2) |
| Online orders | ⚠️ Pass with issues | Simulated Swiggy order arrives with alarm; it stayed "Placed" long after the 3-minute accept window (B-5); food photos missing (U-5) |
| Settings / Themes | ⚠️ Pass with issues | Fine for admin. Manager sees raw error text on Branding, Kiosk and Themes (B-4); Personas loads slowly |
| Roles / permissions | ⚠️ Needs a decision | Server blocks what it should (captain can't take payment, cashier can't refund or void without a manager). But cashier, storekeeper and HR can read the full books (B-3) |

## Functional issues (for the Developer)

| ID | Sev | Issue | Steps to reproduce | Expected | Actual | Evidence |
| --- | --- | --- | --- | --- | --- | --- |
| B-1 | **S1** | Paid takeaway never reaches the kitchen | Cashier → Sell → *Skip, no number* → tap Chicken Biryani → **Pay ₹399** → Cash → Exact → Complete payment | Paying sends the unsent items (or Pay is blocked until sent) | Order is Paid and Closed; item stays **New**; no KOT on the KDS. Guest pays and never gets food | `02-takeaway-paid-never-sent-web.png` (project files, qa/2026-12-21-e2e) |
| B-2 | **S1** | Table QR codes and WhatsApp links open a 404 | Settings → Floor → print QR sheet; scan any code (e.g. `…/Enterprise/t/<token>`) | Guest menu for that table | The app uses `#/` links; GitHub Pages has no fallback, so `/t/…`, `/q/s/…`, `/book/s/…`, `/reset-password` all 404. `#/t/<token>` works. Fix: build links with `/#/`, or switch to path URLs and add a `404.html` copy of `index.html` | `13-qr-table-page-phone.png` (project files, qa/2026-12-21-e2e) (works only via `#/`) |
| B-3 | S2 | Cashier, storekeeper and HR can read the full accounts (fails regression row R5) | Sign in as cashier → open Money → Accounting (or call trial balance) | Cashier sees till-level numbers only | Cashier sees chart of accounts, journals, trial balance, expenses and the sales dashboard. Storekeeper and HR also read journals and trial balance. This follows the persona catalog (`accounting.view: VIEW`), so it needs an owner decision | API matrix in this report |
| B-4 | S2 | Manager hits raw "DioException 403" text | Sign in as manager → Settings → Branding & logos (also Kiosk, Appearance → Themes) | Screen hidden for manager, or a plain "You don't have access" | Raw developer error text on screen | `05-…`, `06-…` |
| B-5 | S3 | Unaccepted online order never expires | Online → Simulate order; don't accept | After the 3-minute window the order is auto-rejected or marked missed | Still "Placed" after 15+ min; red banner "oldest has 0:00 left" stays on every screen | `sheet-web-1.png` |
| B-6 | S3 | Hosted demo is missing the PR 53 demo activity | Sign in as admin → Home | Busy demo: sales history, running tables, closed days | Only today's test sales; no running tables, no closed days, so accounting is empty. Render probably still runs the pre-PR-53 build: needs a manual deploy | `09-dashboard-web.png` (project files, qa/2026-12-21-e2e) |
| B-7 | S3 | "Open tables" counts tables being cleaned | Pay and close a dine-in table → Home | Open tables 0 | "2 of 23" (R1 and Bar 10 are Cleaning, no bill) | `09-dashboard-web.png` (project files, qa/2026-12-21-e2e) |
| B-8 | S3 | Settings → General → Payment methods does nothing | Admin → Settings → General: UPI and Card show **Disabled** | POS hides disabled methods, or the screen is removed | POS and API still take UPI and Card. Old screen on a separate `storeId=default` config | `11-…` |
| B-9 | S4 | Background calls fail on every sign-in | Sign in as any non-admin | No failing calls | `GET /diagnostics/consent` 403 for every non-admin; Bar tabs calls `/auth/pin/staff` → 401; Hop House admin gets 403s from AI insights, HO outlets and accounting config on Home | console/network log |
| B-10 | S4 | Persona details text wrong | Settings → Personas → select Kiosk display | Text about the Kiosk persona | "The Admin persona is built in…" | `04-…` |
| B-11 | S4 | Kiosk settings say no kiosk devices | Admin → Settings → Kiosk | Lists the seeded kiosk1 device | "No kiosk devices configured yet" | sheet-web-2 |

## User-experience issues

| ID | Sev | Persona · moment | Issue | Better |
| --- | --- | --- | --- | --- |
| U-1 | S2 | Cashier · queue at the till | After *Complete payment* the screen stays on the paid order ("Paid." toast). The next customer needs an extra tap back, and each *Skip, no number* tap leaves an empty ₹0 open order behind | Return to Start an order after payment; don't create an order until the first item |
| U-2 | S3 | Manager · phone | Menu → Modifier groups: the detail panel is squeezed into a 1-letter-wide column ("P i c k a g r o u p" vertically) | Stack list and detail on phones | 
| U-3 | S3 | Owner · phone | Settings → Personas: permission list is cut to 2 letters per row next to the details card | Same: one column on phones |
| U-4 | S3 | Chef · start of shift | Chef signs in to **Menu**, not the Kitchen display | Make `/kds` the chef's home screen |
| U-5 | S3 | Guest · ordering online | Food photos missing (`/demo-images/*.jpg` 404 on both the web host and the API); big letters shown instead | Serve the demo images, or hide the image box |
| U-6 | S4 | Cashier · first seconds of a sale | While the menu loads the grid says "Nothing here yet · Try another category" | Show a loading state |
| U-7 | S4 | Manager · phone | Customers table wraps "Custo/mer" and names ("Vikra/m S"); Request a reorder squeezes item names | Card layout on phones |
| U-8 | S4 | Any · phone | Queue monitor (TV screen) is unreadable at phone width | Fine for a TV; maybe a "best on a TV" note |
| U-9 | S4 | Admin | Branding, Kiosk and Localisation still use the old screen style (no page header, own dark-mode button) | Move to the new settings layout |
| U-10 | S4 | Owner (India, Tamil Nadu venues) | Localisation offers Hindi, Japanese, Kannada but not Tamil | Add Tamil |
| U-11 | S4 | Admin | Settings → Personas takes over 4 s to show its list | Faster load or a skeleton with progress |

## What passed and is worth keeping in the regression list
- Discount over the cashier's 10% limit is refused with "A manager must approve this discount".
- Sending a KOT twice: "No new items to send". Paying a paid bill: "This order cannot take payments".
- Captain cannot take payment; cashier cannot refund or void a sent item without a manager.
- Guest QR: table must be seated by staff before a guest can order ("Ask staff to seat you to start ordering").
- Hop House (second tenant) sees none of the main venue's sales.

## Not tested this round
Real printers and the cash drawer, the Android APK on a device, offline mode, two devices on one table, Hindi text,
locking a day (it would freeze the demo), creating POs/GRNs and checking stock movements, the platform super-admin console.

## Test data
I created orders A-2 to A-8 and one simulated Swiggy order. A-2 and A-8 are paid (visible in today's sales);
A-3 to A-7 were voided and the Swiggy order rejected, so the demo is clean apart from today's two test sales.
