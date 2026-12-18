# Handoff: <Feature name>

- **Status:** Research brief / Option picked / Designs ready / Built
- **Option picked:** <A, B or C, and date>
- **Canva design:** <link>
- **Spec reference:** `docs/ERP_REQUIREMENTS.md` § <section>
- **Users and context:** <who, where, device>

## Research summary

| Pattern | Link | Verdict (Adopt / Adapt / Skip) | Why |
| --- | --- | --- | --- |
| | | | |

## Screen list

| # | Screen | Phone | Tablet | Web | TV / signage | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | | ✓ | ✓ | ✓ | – | |

## States (per main screen)

| Screen | Empty | Loading | Error | Offline | Success | No permission | Other |
| --- | --- | --- | --- | --- | --- | --- | --- |
| | | | | | | | |

## Theme tokens used

Frosted Glass (`backend/prisma/themes/frosted-glass.json`), light and dark.

| Element | Token | Notes |
| --- | --- | --- |
| Screen background | `color.background.canvas` | |
| Cards / panels | `color.background.surface` | |
| Dense text / totals | `color.background.raised` | for contrast on glass |
| Primary action | `color.background.accent` / `color.content.onAccent` | |
| | | |

**Proposed new tokens** (if any): <name, value light / dark, why>

## Components

| Component | Existing (`frontend/lib/core/ui/`) or new | Notes |
| --- | --- | --- |
| Top selector | `AppSegmentedBar` | no stacked full-width option buttons |
| | | |

## Interactions and flows

- Most common task: <steps>, **<n> taps**
- <other flows, gestures, shortcuts, motion>

## Accessibility check

- [ ] Text contrast meets WCAG AA on worst-case glass background (light and dark)
- [ ] Touch targets ≥ 48 dp (≥ 56 dp for till actions)
- [ ] Status shown with icon or label, not colour alone
- [ ] Phone primary actions within thumb reach
- [ ] Works with larger system font size

## Open questions

- <question, and the assumption used meanwhile>
