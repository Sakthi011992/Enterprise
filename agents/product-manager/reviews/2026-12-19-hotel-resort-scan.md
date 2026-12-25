# Hotel and resort opportunity scan: 2026-12-19

| | |
| --- | --- |
| Scope | Both (India first). Opportunity scan, not a build plan. |
| Reviewer | Product Manager agent |

## Summary

India's hotel supply is growing fast and moving into tier 2 and tier 3 cities and leisure
destinations, which is where small independent hotels and resorts buy affordable cloud software.
The Indian property management system (PMS) market is crowded (eZee, Hotelogix, Djubo,
Stayflexi, mycloud, IDS Next, AxisRooms), but most of them treat **restaurants, bars, spa and
activities as a weak or separate product**. That is our way in: our F&B, bar, stock, accounting
and HR modules are already deeper than a PMS vendor's POS.

**Recommendation:** enter in three steps. (1) **Hotel F&B bridge** (room charge, PMS link,
in-room QR dining) sells our existing modules to hotels now. (2) **Stay Lite**: a small-property
PMS (up to about 50 rooms: reservations, front desk, housekeeping, folio, night audit, guest
ID and foreigner reporting) for resorts that also run a bar and restaurant, with the channel
manager through a partner, not built by us. (3) **Resort extras**: packages and meal plans,
spa and activities booking, banquets and events.

## Market signals

| # | Signal | Tag | Source (link, date seen) | Confirmed? |
| --- | --- | --- | --- | --- |
| 1 | Branded rooms in India forecast to grow from about 100,000 to 300,000 by 2030 (IHCL's CEO); IHG ~50 open, ~100 in development; ITC focusing on tier 2/3 and pilgrimage cities. | India | [CoStar, 5 Aug 2026](https://www.costar.com/article/1390128527/hotel-development-in-india-booms-as-access-to-smaller-cities-grows), 2026-12-19 | Unconfirmed (news quoting executives) |
| 2 | GST 2.0 (from 22 Sep 2025): mid-priced rooms 5%; a hotel restaurant is "specified premises" (18% with ITC) if any room sold above ₹7,500/day last year. | India | [Taxscan](https://www.taxscan.in/gst/gst-on-the-hospitality-industry-in-india-everything-you-need-to-know-about-gst-20-2), 2026-12-19 | Unconfirmed |
| 3 | Under the Immigration and Foreigners Act, 2025, accommodation providers (Visakhapatnam report) must upload foreign guests' arrival and departure within 24 hours via a portal or app; penalties up to 3 years or ₹3 lakh. Historically this was "Form C". | India | [Deccan Chronicle, 7 Nov 2026](https://www.deccanchronicle.com/amp/southern-states/andhra-pradesh/vizag-hotels-told-to-report-foreign-guests-details-within-24-hours-2002590), 2026-12-19 | Unconfirmed (news; check the Bureau of Immigration rules before building) |
| 4 | Toast sells room charge and guest lookup to 12 PMSs as a paid add-on. | Global | [Toast support](https://support.toasttab.com/en/article/Hotel-Property-Management-Systems-PMS-Integrations-with-Toast), 2026-12-19 | Confirmed |

## Competitors

Prices below are as reported by one comparison page whose author sells a competing PMS
(it ranks itself first), converted at ₹85/$: treat all as **Unconfirmed** until checked on
each vendor's site. Source: [Codingclave, checked 4 Oct 2026](https://codingclave.com/blog/best-hotel-management-software-india-2026), seen 2026-12-19.

| Product | Price (as reported) | Channel manager | Booking engine | Restaurant POS | Tag |
| --- | --- | --- | --- | --- | --- |
| eZee Absolute | ~₹2,000/month (5 rooms) | Separate product (eZee Centrix) | Yes | Separate product (eZee BurrP) | India |
| Hotelogix | ~₹340/room/month + ~$350 setup | 100+ OTAs on higher plans | Yes | Not stated | India |
| Djubo | from ~₹3,900/month | 130+ OTAs | Yes, with Google Hotel Ads | Not included | India |
| Stayflexi | from ~₹3,400/month | Not stated | Not stated | Not stated | India |
| mycloud Hospitality | ~₹680–1,360/room/month | In suite | Not stated | In suite | India |
| AxisRooms | ~₹4,250–23,000/month | 100+ OTAs (PMS basic) | Add-on | Not stated | India |
| IDS Next FortuneNEXT | Quote | — | — | — | India |
| Mews, Cloudbeds, Opera Cloud | Not checked | Yes | Yes | Partner POS (Toast etc.) | Global |

Takeaway: the Indian PMS players are strong on rooms and OTAs and thin on F&B; the global
PMSs leave F&B to partner POSs. Both leave room for an F&B-first vendor.

## Must-have features

From the market (resort buyer's guide: [Hotelogix](https://www.hotelogix.com/blog/resort-management-software), seen 2026-12-19, vendor article, Unconfirmed) and Indian rules.

| Feature | Hotel | Resort | We have today | Tag |
| --- | --- | --- | --- | --- |
| Reservations (direct, OTA, walk-in, group) and room calendar | Must | Must | No (table reservations only) | Both |
| Rates, seasons, room types, inventory | Must | Must | No | Both |
| Front desk: check-in/out, room assignment, guest ID capture | Must | Must | No | Both |
| Foreign guest reporting within 24 hours (Form C / new portal) | Must | Must | No | India |
| Housekeeping room status (clean, dirty, inspected, out of order) | Must | Must | No | Both |
| Guest folio with POS posting (restaurant, bar, spa, activities) | Must | Must | Partly (house accounts, POS) | Both |
| Night audit and day close | Must | Must | Partly (Z report and day lock for F&B) | Both |
| GST by room tariff slab; specified-premises rule for the restaurant | Must | Must | Partly (tax classes) | India |
| Channel manager and OTA sync | Must | Must | No (recommend partner) | Both |
| Booking engine on the hotel's website | Must | Must | Partly (own online ordering page pattern) | Both |
| Packages and meal plans (CP, MAP, AP, all-inclusive) | Nice | Must | No | Both |
| Spa and activities booking (therapists, rooms, slots) | — | Must | No (reservations engine could extend) | Both |
| Banquets and events | Nice | Must | No (events is a spec candidate) | Both |
| Guest profiles, preferences, stay history | Must | Must | Yes for diners (CRM) | Both |
| Reports: occupancy, ADR, RevPAR, source, department revenue | Must | Must | F&B reports only | Both |
| Multi-property | Nice | Nice | Yes (multi-outlet, head office) | Both |
| Stock, procurement, accounting, HR | Nice in a PMS | Nice | **Yes, already deeper than most PMSs** | Both |

## What to build first

1. **Hotel F&B bridge** (proposal [`hotel-fnb-bridge.md`](../proposals/hotel-fnb-bridge.md)):
   room as a table type, in-room QR dining, room-charge payment to a folio, one PMS
   integration, specified-premises GST switch. Effort M. Sells now.
2. **Stay Lite** (not proposed yet; next review): reservations calendar, room types and rates,
   front desk, housekeeping, folio, night audit, guest ID and foreign guest reporting, booking
   engine; **channel manager via a partner** (for example STAAH, AxisRooms or SiteMinder; APIs
   and partner terms to be checked). Target: independent hotels and resorts up to about 50
   rooms that also run a bar or restaurant. Effort L (more than one phase).
3. **Resort extras**: packages and meal plans, spa and activity scheduling (reuse the
   reservations engine), banquets and events (overlaps the events spec candidate). Effort L.

The "sell modules separately" proposal should reserve a **Stay** module key so hotels can buy
Stay alone, F&B alone, or both.

## Risks and open questions

- Owner: do you want to target hotels with their own bars (pubs in resorts, beach shacks,
  boutique hotels) first? That fits our bar strength.
- Owner: any first hotel or resort customer? Its current PMS decides the first integration.
- Architect: Stay Lite needs a room-night inventory model and a folio that spans outlets;
  design note before any build.
- Compliance: confirm the current foreign guest reporting rule and portal with the Bureau of
  Immigration before designing it.
