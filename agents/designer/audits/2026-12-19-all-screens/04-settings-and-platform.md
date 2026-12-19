# Sign-in, settings and platform screens

Users: owner, admin, the platform team. Mostly web, used rarely. Lowest
priority, but sign-in is the first screen a buyer sees in a demo.

---

## 1. Sign-in, forgot and reset password, outlet picker

`/login`, `/forgot-password`, `/reset-password`, `/select-outlet`

**Works today:** username and password, forgot password, "Use staff PIN",
server address option; outlet picker with "All outlets (head office)".

**Behind the market**
- Plain form on the glass backdrop. Toast, Square and Petpooja sign-in pages
  carry the brand on one side (photo or product shot) and the form on the
  other on web; centred card on phone.
- No phone number + OTP sign-in, which Indian owners expect (Petpooja,
  Zomato partner app); WhatsApp OTP is common.
- Outlet picker should be a searchable list with the last-used outlet first.

**Options:** A. Split layout on web (brand panel + form), centred card on
phone, OTP as a second tab on an `AppSegmentedBar` (Password | Mobile OTP)
(recommended). B. Keep layout, polish spacing and logo. **Recommendation:** A,
OTP only once the backend supports it.

---

## 2. Settings pages (18)

General (payment and login methods), personas and permissions, users, outlets,
devices, tax, hardware, floor setup, branding, localisation, kiosk, queue,
reservations, guest ordering, accounting, HR, online channels, subscription,
monitoring.

**Works today:** each page works on its own; data tables for devices,
printers and station routes; floor setup is a snap grid with table shapes;
subscription shows plan cards, usage, invoices and data export.

**Behind the market**
- No settings home: 18 separate menu entries (see navigation option B in
  [03-back-office.md](03-back-office.md#shell-and-navigation)).
- Mixed patterns: `TabBar` on general, tax and localisation; plain forms
  elsewhere; raw `Error: $e` on general, branding, localisation and kiosk
  admin (X5).
- No "unsaved changes" bar; Shopify's admin shows a sticky Save / Discard
  bar as soon as a field changes, which stops lost edits.
- Hardware: printer status is colour + label already; add a "Test print"
  result inline.
- Floor setup: snap grid is good; add drag to move, multi-select and
  duplicate.

**Options:** A. **Settings home with search + cards; every settings page uses
one layout: left section list on web, sticky save bar, `ErrorState`**
(recommended). B. Keep pages, only add the sticky save bar.
**Recommendation:** A.

---

## 3. Appearance, themes list and theme editor

`/settings/appearance`, `/themes`, `/themes/:id`

**Works today:** one row per platform (Web, Android, iOS) to pick the live
theme; token editor with fields left and live preview right.

**Behind the market:** preview shows one sample; the spec asks for preview
across POS, KDS, kiosk and signage, and automatic WCAG AA checks on every
text and background pair. Theme assignment per device mode (KDS dark
high-contrast) is in the spec but not here yet.

**Options:** A. Preview tabs on an `AppSegmentedBar` (POS, KDS, Guest, Kiosk)
and a contrast check list with pass / fail icons (recommended). B. Add per
device-mode assignment rows. **Recommendation:** A now, B with the Display
Control Center.

---

## 4. Subscription

`/settings/subscription`

**Works today:** plan cards, per-outlet feature switches, usage, invoices,
data export; changes are requests the platform approves.

**Behind the market:** module selling (PM proposal #3) needs a "your modules"
view: each module as a card with status (Active, Trial, Locked) as icon +
label, price per outlet and an Add button, like Shopify's app list. Hold until the owner decides the module and pricing model
(open in PR #28 and the pricing review).

---

## 5. Monitoring, devices

`/settings/monitoring`, `/settings/devices`

**Works today:** device list per outlet; monitoring page.

**Behind the market:** device list should show last seen and online status
with icon + label and a live thumbnail later (spec 1.17 Display Control
Center). Design together with the signage feature.

---

## 6. Platform console

`/platform/*`: sign-in, tenants, plans and flag rollout, revenue, support
console and support session

**Works today:** tenants table (cards below 1000 px) with filters, plan
request inbox, new tenant dialog, detail panel; flag rollout card; revenue;
support console with live log tail and view-as session.

**Behind the market:** internal tool, no market pressure. Make it visually
distinct from the tenant app (a fixed "Platform" accent band) so staff never
confuse view-as with their own account. Keep glass off here.

**Recommendation:** only the accent band now; no redesign.

---

## 7. Component gallery

`/dev/components` (debug only). Use it as the place to show every component
in light and dark after the shared-kit changes (X1 to X5) land, so the QA
agent can check them in one place.
