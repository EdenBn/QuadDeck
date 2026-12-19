# QuadDeck – how it is built

One EdgeTX Lua widget (LVGL, full screen) plus two small scripts. The logic modules don't draw anything,
so the colour widget and the mono lite version share them.

## Files

| File | Job | Draws? |
|---|---|---|
| `main.lua` | FLY, the pack summary, tab bar, touch / keys, the frame pump, the shared screen kit, writes to files | yes (LVGL) |
| `tab_tune.lua` `tab_link.lua` `tab_switches.lua` `tab_craft.lua` | one tab's screens each. Loaded the first time the tab opens (one frame loads, the next builds), freed when you leave it: FLY runs in about 520 KB instead of 760 KB, and main.lua stays well under Lua's 200-locals limit. They get the screen kit (`UI`) from main.lua | yes (LVGL) |
| `msp.lua` | MSP v1 over CRSF: one request at a time, chunked writes (0x7C), timeouts, a quiet window after a timeout | no |
| `parse.lua` | MSP reply parsers; each checks the layout and returns nil for one it doesn't know | no |
| `state.lua` | link / FC state, the connect read steps, craft identification (UID, never writes) | no |
| `flight.lua` | pack recorder and pack summary | no |
| `alerts.lua` | battery LOW / LAND, link warnings (buzz only) | no |
| `tune.lua` | the checked write (`T.writer`), rates maths and the Betaflight ⇄ Actual conversion, PID preview | no |
| `elrs.lua` | ELRS parameter protocol (0x2C / 0x2B / 0x2D), INFO, commands | no |
| `find.lua` | Find my quad: path loss, trend, auto power, backup / restore | no |
| `lights.lua` | gimbal rings + SW buttons: looks, overlays, button feedback; ≤ 20 Hz, only changed LEDs | no |
| `logs.lua` `heat.lua` `pit.lua` | flight log files, heat heads-up, Digital PIT Mode slots | no |
| `demo.lua` | a fake FC + ELRS module + flights for the Demo option and the tests | no |
| `SCRIPTS/TOOLS/QD_Find.lua` | Find from the Tools menu (any radio) | yes (lcd) |
| `SCRIPTS/TELEMETRY/qd.lua` | lite screen for 128×64 radios | yes (lcd) |

## Where it runs: flying comes first

```mermaid
flowchart LR
  subgraph radio["EdgeTX on the radio"]
    MIX["Mixer task, priority 4<br/>sticks → channels → ELRS"]
    UI["Menus task, priority 1<br/>screens + Lua: QuadDeck"]
  end
  MIX -- "RC packets" --> QUAD["Quad"]
  UI -. "MSP / ELRS settings<br/>disarmed only" .-> QUAD
  QUAD -. "telemetry" .-> UI
```

The mixer always runs before Lua (`tasks.h`), so a slow or crashed widget can't delay your sticks. EdgeTX stops
a widget call above 20 000 Lua instructions (`lua_widget.cpp`); it stops the widget, not the radio.

## Armed or not: what QuadDeck sends

```mermaid
flowchart TD
  A{"Quad armed?"} -- "yes" --> R["Read telemetry only.<br/>No MSP, no ELRS settings, no writes.<br/>Alerts: voice / buzz only, screen never changes"]
  A -- "no" --> D["Reads: STATUS_EX every 1–5 s, ESC temp every 5 s<br/>LINK open: ELRS settings<br/>Writes: only after a confirm"]
  R -- "link lost" --> L["Failsafe, not a landing.<br/>Find may raise ELRS power"]
```

One exception: a quad without the flight-mode sensor gets STATUS_EX every 2 s while armed, the only way to see
the disarm (one small request).

## Data flow

```mermaid
flowchart LR
  T["CRSF telemetry"] --> S["sensors<br/>getValue"] --> IN["readInputs"] --> M["state · flight · alerts<br/>heat · lights"]
  T --> P["crossfireTelemetryPop<br/>(only the widget pops)"]
  P -- "0x7B MSP" --> MSP["msp → parse"] --> F["state.fc → TUNE, CRAFT"]
  P -- "0x29 / 0x2B ELRS" --> E["elrs"] --> LK["LINK, Find, favorites"]
```

Each refresh and `background()`: inputs → state → find / lights / logs → the screen, only if something changed.

## Tabs load when opened

```mermaid
flowchart LR
  FLY["main.lua<br/>FLY, tab bar, background work, screen kit"]
  FLY -- "open TUNE" --> TT["tab_tune.lua"]
  FLY -- "open LINK" --> TL["tab_link.lua"]
  FLY -- "open SWITCH" --> TS["tab_switches.lua"]
  FLY -- "open CRAFT" --> TC["tab_craft.lua"]
```

One frame loads the file, the next builds the screen. Leaving a tab frees its code; what you were editing lives
in `wgt`, so it is still there when you come back. A missing file is named on screen; restart goes to FLY.

Only one script may pop CRSF frames, or it steals replies. The Tools Find script is a standalone script; EdgeTX
is expected to pause widgets while one runs (to confirm on the radio, see the radio checklist).

## Writing to the flight controller

```mermaid
flowchart LR
  C["Confirm<br/>old > new"] --> B["Back up<br/>old values"] --> AR{"Armed?<br/>STATUS_EX"}
  AR -- "yes" --> X["Stop"]
  AR -- "no" --> RD["Read + check layout"] --> W["Write"] --> E["EEPROM 250<br/>(not for Try)"] --> RB["Read back,<br/>compare"] --> OK["Show result"]
```

`T.writer(msp, P, api).run(read, write, new, done, step, profile, check, try)`:

1. MSP_STATUS_EX (150): armed → stop. Wrong profile → stop.
2. Read the current values, check the layout and size.
3. Write (chunked when long). Never re-sent after a timeout: it reads back instead.
4. MSP_EEPROM_WRITE (250) – skipped for **Try** (the FC runs it from RAM).
5. Read back and compare byte by byte.
6. Result: saved / trying / active until power off / unknown / nothing changed.

`main.lua` backs up the old values (`crafts/<uid>-bak-<cmd>.txt`, with a date) before step 1 and asks for
confirmation before any of it. The confirm sheet expires after 60 s.

## Screen building and the CPU limit

EdgeTX stops a script at about 20 000 Lua instructions per call. A page build is spread over frames: the
first 16 objects are made at once, then 30 per refresh (`K.later`); live values update a third of the list per
frame. Heavy jobs run in steps: the log timeline (80 points a tick), the rates conversion (7 expo values a
tick). `tests/test_budget.lua` counts instructions for create(), every page and sub-page build, every refresh,
background(), Lights running on FLY and the rates conversion; the target is 15 000.

## Files on the SD card

All under `/WIDGETS/QuadDeck/` (the mono lite only reads `/SCRIPTS/QD/`).

| File | What |
|---|---|
| `crafts/<uid>.txt` | one craft: name, cells, packs, cached reads, history (`v=1`; a newer version is never overwritten) |
| `crafts/<uid>-bak-<cmd>.txt` | the values before the last write |
| `logs/` | per-craft flight index + timelines |
| `settings.txt` | options that override the widget options |
| `lights.txt` / `lightsf.txt` | Lights setup / the model's RGB LED lines paused while Lights is on |
| `find_state.txt` | ELRS settings to put back after Find |
| `usbsim.txt` | the RF module and LED lines to put back after the USB sim |
| `crafts/elrsfav.txt` | ELRS favorites |
| `errors.txt` | caught errors (20 KB cap) |

Saves go to `<file>.new`, are read back, then renamed over the old file.

## Tests

Plain Lua 5.3+, no radio: `for t in tests/test_*.lua; do lua $t; done`. `harness.lua` fakes the EdgeTX and
LVGL API with in-memory files; `demo.lua` answers MSP and ELRS. `test_lint.lua` rejects string methods
(`s:find`), which EdgeTX doesn't support.
