---
name: QuadDeck
description: Dark Betaflight-style dashboard on a 480x320 radio touch screen, read outdoors at arm's length, mostly between flights.
colors:
  # neutrals
  bg:        "#1C1C1C"
  surface:   "#2E2E2E"
  hairline:  "#424242"
  text:      "#EBEBEB"   # 11.4:1 on surface
  muted:     "#A8A8A8"   # 5.7:1 on surface - labels, units
  disabled:  "#6E6E6E"   # decoration only, never text
  # one accent: selection and "do this next"
  accent:    "#F3BF2D"   # dark text on it (10:1)
  # status - only for status, never for the normal state
  ok:        "#2EB45A"   # ARMED, "saved and verified"
  warn:      "#FF8C1A"   # low battery, weak link, stale data
  error:     "#C8102E"   # fill with white text (5.9:1); as text on surface use "#FF7A8A"
  info:      "#2E9BF3"   # LAUNCH only
typography:
  family: EdgeTX built-in font (Roboto-like)
  scale:   # px, mapped to EdgeTX LVGL font sizes - confirm each in Companion before coding
    small: 13      # labels, units - nothing smaller anywhere
    body:  16
    title: 24
    value: 32      # key numbers: volts, timer
    hero:  48      # one per screen at most
  weights: [400, 700]
spacing: 4px base: 4, 8, 12, 16
rounded: { card: 8, control: 6, chip: 4 }
targets: min 40x40 px with 4+ px between; tab bar 40 px high
---

# QuadDeck design

## Where it is used
A 3.5" screen held at chest height, often in sun, by a pilot with goggles on their forehead.
In flight nobody looks at it: in-flight information is voice and haptic only (safety rule 3).
So every screen is built for a 2-second glance on the ground.

## Rules
- Normal is grey. Colour appears only when something needs attention (warn / error) or is live (ARMED).
- Every status is symbol + word + colour (e.g. "▲ LOW 3.42 V"), never colour alone.
- One accent (yellow): the selected tab/value and the one switch to move next.
- Key value first: each card leads with one big number; labels are small, sentence case.
- Codes stay upper case (ARM, ANGLE, SA, LQ); other labels are sentence case.
- Data age is always visible when telemetry stops: values grey out with "12 s ago".
- Icons: small monochrome line icons (16–18 px) paired with a value, never alone; they take the state colour.
- FLY layout (the layout pilots know from other dashboards): link left, sticks centre, battery right
  as big numbers; arm block and switches below.
- No gradients, glow, shadows, emoji, cards inside cards, background images.
- Depth = surface change plus 1 px hairline.

## Components
- No header (0.9.0): every page has the full height. Sub-pages start with a back button ("< Tune", 84 x 36) and the page title beside it.
- Tab bar 40 px at the bottom, 5 tabs: first tab = the craft's name (FLY when none) · TUNE · LINK · SWITCH · CRAFT, then the radio battery (volts in a battery outline; amber / red only when low). A heat chip or "PIT ON" takes the battery's place when it matters. Also PAGE keys / scroll wheel.
- Touch targets: 36 px minimum for header buttons, 40 px for rows and list items, 44 px on confirm sheets.
- Names a pilot knows from Betaflight Configurator are copied from the reference (rates columns, PID slider names and order, mode names), never retyped.
- Confirm sheets list what changes, old > new, before any write.
- Card: surface, radius 8, padding 8, label 13 muted on top, value under it.
- Stepper: [−] value [+], 40 px buttons; the value turns accent when changed from the FC's value.
- Write flow: changed values → Save → confirm sheet listing "old → new" → progress "Writing · Saving · Checking" → "✓ Saved and verified" in place.

## Reference
Betaflight Configurator dark theme + ISA-101 "grey normal" (Design References/domain-ops/isa-101.md).

## Craft colour (identity, the one exception to "grey is normal")
Each craft has one identity colour, used only on its drawing (muted: props, whoop frame, printed parts) and on the gimbal LEDs.
Palette (never a status hue): teal #38C9C9, violet #8E7CFF, magenta #E0457B, sky #5CC8FF, lime #9BD84A,
sand #D9B38C; grey #A8A8A8 when unset. Drawings: `art/craft3d.js` only (3/4 view); header and craft settings only. Keep it plain: no glow, no outlines in colour, no animation.
