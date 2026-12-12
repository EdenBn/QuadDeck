# Changelog

## 0.13.0 – beta: the wheel, the web installer
- **The wheel works on every page.** In full screen the buttons inside a page are EdgeTX buttons: turn the wheel to
  move between them (blue frame), ENTER presses. The tab row stays touch and PAGE. Touch works as before.
- **Web installer** (`QuadDeck-installer.html`, Chrome or Edge): checks the radio, asks which model to start from,
  asks about gimbal rings and frees the SW1–SW6 buttons you don't use for QuadDeck's lights, shows the plan, backs up
  the whole card and checks it, then installs and makes the QuadDeck model.
- **No rings fitted**: the installer tells QuadDeck, and TXled then lights the six buttons only.
- Colour touch-screen radios only, for now (the black-and-white lite version is out of the download).

## 0.12.0 – TXled, VTX presets, one download
- **New name: QuadDeck** (was TXLauncher). The installer moves your crafts, logs and settings to the new folder and removes the old one.
- **Touch on the radio**: a tap acts once, on what is under the finger (the tab row included); slides scroll.
- **The wheel instead of touch**: it rings every button on the page but never the tabs (PAGE changes the page).
- **Find: which way first.** Turn on the spot with the radio at your chest: "Strongest this way: walk" when you face the quad. Walking but no closer: "Not closer: change direction".
- **Sim switches, asked once.** When a sim starts, QuadDeck asks you to flip your ARM switch, then a Reset switch (or Skip). TXled shows armed by it, and a reset brings back the green "go" flash. Change them in SWITCHES › Sim.
- **Hold to open**: before full screen, the logo and one "Hold to open" button instead of a page of instructions.
- **Lock tabs while armed** (CRAFT > Settings, off by default): a tap on a tab does nothing in flight; PAGE still works.
  ENTER on a value (TXled's Bright, 6POS, Feedback, In sim; TUNE cells) edits it with the wheel; ENTER ends.
- **Lighter on the radio**: moving the focus no longer refreshes the whole screen each step; pack, power, GPS and
  screen checks run 4 times a second (link, sticks and arming every update); on-screen values refresh 4 times a
  second; the lights update 15 times a second, and only twice a second while nothing on them moves.
- **TXled**: Sparks removed; Throttle heat shows in flight only; the Arm state overlay now pulses amber in PREARM;
  Theme is an animated show (Christmas: waves, chase, slow glow, twinkle; Hanukkah candles; Birthday comet and
  confetti; Halloween fire and lightning) that plays while TXled is open, never saved or flown.
- **Police** is a light bar: wig-wag, turning beacons, red / blue beams, double flashes with white bursts, a turning split.
- **TXled in a sim**: a sim never tells the radio it armed, so SWITCHES > Sim has "Set sim ARM switch" (flip the
  switch you arm with in the sim). While a sim runs, that switch on = the Armed look; none set = never armed.
- **TXled** is the new name of the lights controller (was Radio LEDs), on the widget and on mono radios.
- **VTX presets** (analog): up to 3 per craft on the VTX screen. "+ Save" keeps the current choice; a tap fills
  band, channel, power and Pit Mode, and Send still asks and checks.
- **LINK, ELRS in two tiles**: "Settings now" (rate / power / telemetry in one line; tap to change one) and
  "Presets" (names the one running now). Race, Freestyle and Long range come ready-made (rate + telemetry, your
  TX power kept) until you save over them; a fifth preset is saved per quad. Mono gets the same ready-made presets.
- **"Saved by you" looks the same everywhere it appears**: an outlined tile, and the line under it says where it
  applies ("All quads" or "This quad only").
- **Every Rates Type** from the radio: Quick, KISS and Raceflight join Actual and Betaflight. Actual ⇄ Betaflight keeps
  the feel; any other change starts from Configurator's own values for that type (about 667 °/s), the same compare,
  Try and Save steps. KISS and Raceflight now draw their curve and max °/s.
- **Lighter on the radio**: TUNE, LINK, SWITCHES and CRAFT are their own files, loaded when the tab opens and
  freed when you leave it. FLY uses about a third less memory (measured 762 → 520 KB on the desktop); the same
  refresh cost. The lights engine does less per LED.
- **TXled on / off** is a switch next to the title, as in Settings (it was a button reading "TXled off: turn on").
- **One download** for every radio: colour radios use SD\ (or install.cmd), mono radios the Mono folder.
- **Quad connected**: one soft light goes once round both gimbal rings and the free 6POS buttons fade in and out.
  Once per connect (a drop under 3 s is the same one), disarmed only. Also in Lite.
- **Page change**: a light sweeps across the radio in the tab's direction: left ring > SW1…SW6 > right ring,
  back = the other way (0.4 s, 30 %). A sub-page change blinks the free buttons once.
- **6POS buttons**: Automatic (new default): a button set as a switch keeps EdgeTX's ON / OFF colours, even on
  failsafe; the free ones follow the rings. Radio's own: never touched. All six: the one that is on bright, the
  rest dim. "Same as rings", "Show which is on" and "Rings + on light" move to Automatic / All six.
- **Free buttons animate with the look** (breathe, rainbow, gradient run across SW1–SW6).
- **Feedback lights** on / off: connect, page sweeps and write progress. Failsafe always shows.
- Feedback lights sit above the overlays (a pack gauge no longer hides them), below failsafe.
- **ELRS presets are editable**: Edit sets each value from the module's own list, or "keep yours". An empty preset
  opens the editor filled with the settings now.
- **While LINK reads the module and the VTX**, the 6POS buttons run a loading sweep.
- **Safer writes**:
  - Every frame of every write checks again: link up, disarmed, no failsafe, your ARM switch off, the same quad.
  - Nothing waits in a queue for the next link, and a change made for one quad never reaches another.
  - With no flight-mode telemetry (Telem Ratio Race or Off, no FM sensor), the ARM switch counts as armed.
  - Leaving Find puts ELRS back only when the quad can't be flying, and gives up after 30 s with no answer
    (the backup is kept).
  - If the backup can't be saved, nothing is written.
  - Leaving TUNE in the middle of a Rates Type change puts the old values back.
- **CPU limit held with a season of use**: Logs costs the same after 100 flying days, craft files are read two a
  frame, and a tap with the lights on no longer adds a full LED pass.
- Reconnecting the same quad keeps your TUNE edits and a running trial.
- Another quad on the bench: the LOW and LAND warnings start fresh.
- Cell count from Betaflight when the craft has none set (a low 6S no longer reads as 5S).
- Frame-type names fixed (Octo X8, Octo flat +/X, Quad X 1234). MSP requests use 7 data bytes a frame, as the
  reference scripts.
- **Touch fixed on the radio**: a tap now acts once, on what is under your finger. EdgeTX reports the tap's
  release in screen coordinates and its press inside the widget, and the two could also arrive far apart after
  a slow page build: one tap could press two things (Back, then the tile under it).
- **RTN goes back**: closes a dialog or picker, a sub-page goes up to its tiles, a tab returns to the one before.
- **TELE** reaches CRAFT › TXled.
- **Guide**: `docs/GUIDE.md` with screenshots and "How it works" diagrams.

## 0.11.1 – checked against the sources
Four independent reviews of the code and the guide against Betaflight (4.3 to 2026.12), EdgeTX (2.12, 3.0),
ExpressLRS (3.6, 4.1) and the hard rules. Each fix has a test where it can.
- **Link margin on a real radio**: the RSSI value was lost (shown "-", no margin, no long-range check).
- **Failsafe**: Betaflight's "!FS!" was read as disarmed. Without an FM sensor "armed" could stick.
- **Quad swap on TUNE**: values read for one quad are dropped when another connects (Save could send them to it).
- **Battery buzz**: LOW / LAND warn again on every new pack. A pack swapped during a failsafe keeps its summary.
- **Writes**: only the 5 checked Betaflight APIs; the History backup only once a write really goes; Revert saves;
  a trial outlives a radio restart; Try and PIT no longer show as "changed in Betaflight"; current calibration
  only with the ADC sensor; voltage calibration from the FC's 0.01 V reading (1S).
- **ELRS**: rate names and sensitivity per version and band (4.x numbers per band; 50Hz is -115 dBm on 2.4 GHz);
  changes refused while CH5 (ELRS's own arm) is on; Find's backup kept per Receiver number; the module's Telem
  Ratio remembered from the last start; the shared CRSF queue is read only while waiting (other Lua scripts keep
  their replies).
- **EdgeTX**: caches and 6POS overrides reset on another model; a file survives a power cut mid-save; a button
  turned into a switch is noticed; + Switch in a group picks the button going on; Lite and widget share the LED
  pause file; the timer tip only for a timer in use; the per-craft armed picture works.
- **Texts**: arming hints checked (RUNAWAY, CRASH, ARM switch, turtle, OSD menu, RPM data…); LiHV confirm says
  what else changes; guide and README say what can be restored and what removal leaves in the model.

## 0.11.0 – Betaflight 4.3 to 2026.12, LiHV
- **Betaflight versions**: every MSP layout checked against the source of 4.3.2, 4.4.3, 4.5.2, 2025.12.5 and 2026.12.2. 2026.12 (API 1.49) was read-only: rates and PIDs are now writable there, with its arming flag names (AUTOPILOT_SW).
- **LiHV**: pack type in the new-craft steps; a pack resting over 4.22 V a cell marks the craft. CRAFT then offers Betaflight's Max Cell Voltage 4.40 V (at 4.30 a full 4S LiHV counts as 5S and warns at once), written the checked way.
- **6POS buttons**: the failsafe red double blink with the rings; a soft sweep on a page change and one blink on a sub-page change (disarmed only). A button showing "on" keeps the model's colours.
- **LED layout** found the same way in the widget and Lite (EdgeTX 3.0 map, TX15 on 2.12, else one ring).
- **Fixes**: current scale read as signed (a negative scale could be written back wrong); "Restore previous" goes through History's checks; replies over 254 bytes; mode lists over 32 modes; a linked mode slot is never taken for PIT; VTX Pit Mode is reported, not claimed as checked; Telem Ratio Off / Race no longer reads as a failsafe; ELRS chunks and full radio queues handled.

## 0.10.1 – bug sweep
Four passes over all the code (logic, Betaflight MSP, EdgeTX, ELRS). Each fix has a test where it can.
- **Landing**: saving the flight log ran over the radio's CPU limit and retried every frame; now split over frames, saved once (worst frame 14 200).
- **Touch**: a finger lift is read where the finger was, not at 0,0 (a tap could press the wrong button).
- **Betaflight 2025+**: disarmed flight modes ending in `!` or `?` were read as armed.
- **Single-antenna receivers**: the unused antenna's 0 dBm no longer breaks Find and the link margin.
- **Reconnect**: the quad is read again after a cancelled read.
- **Filters**: no false "check failed" (Betaflight recalculates some bytes after the write).
- **"Changed in Betaflight"**: no false alert on every connect.
- **Battery**: cells guessed once per pack at rest, never under load; set the cell count for 5S+ or HV packs.
- **Same pack flown twice**: one pack, only the new air time added, the new part logged on its own line.
- **Radio LEDs**: 6POS "on" only for a button set as a switch; the model's LED special functions are kept per model; buttons that are switches are coloured as an override (EdgeTX refuses the plain call).
- **FC writes**: an interrupted write says the new values may be running; Restore in History has the same checks as Save (known layout, same firmware and profile, backup first).
- **Digital PIT Mode**: never takes a linked mode's slot; the write sets logic OR and no link.
- **Find / LINK**: every restored setting is checked, the backup belongs to its model, arming stops a preset, Telem Ratio Off / Race warns, the rate and its floor come from the module's own list, a frozen LQ is not a link.

## 0.10.0 – first tab, rates page, radio LEDs
- **First tab**: FLY until a quad is known, then its name; CRAFT › Settings can keep FLY.
- **Armed time on FLY** when the model has no timer 1; the pack summary shows armed time and timer 1.
- **Rates like Betaflight's page**: "Rates Type: Actual ›" picker, a type change in 3 steps (pick, compare old and new curves, Try or Save), a Max °/s column, a **Throttle** view (Mid, Expo, Limit Type, Limit %, Hover Point), Quick / KISS / Raceflight with their own names.
- **PIDs Numbers view**: P, I, D, D Max, FF per axis as the FC works them out from the sliders, old > new.
- **Filters**: Gyro / D Tuning and multipliers, Betaflight's simplified filter sliders, same checked write.
- **Radio LEDs** (was Lights): **6POS buttons** – radio's own, same as rings, or show which is on; SW1–SW6 can switch a look. Theme / Max bright / 6POS / In the sim open a short picker instead of cycling.
- **LINK**: Telem Ratio; **Presets** in a picker that shows what each holds (Race, Freestyle, Long range, Custom; empty ones show an example). Analog VTX in Betaflight's words: Band, Channel, Power 3 (200 mW), **Pit Mode** on / off.
- **Firmware name**: "Betaflight 4.5.2" and the board instead of the MSP API number (kept in Settings).
- **Long range pre-flight check** per craft: GPS 8+ sats and link margin 20 dB+ on the pre-flight card.
- **Step by step**: a new craft (what it is, battery, long range, Radio LEDs; nothing written to the FC); Digital PIT Mode (switch, video off, video back).
- **Scroll wheel**: past the first / last row of a list it scrolls the list; CRAFT › Logs also scrolls with a finger slide; pickers start the ring on the current choice.
- **CPU**: the LEDs never run in a screen-build frame (a measured 22 780-instruction spike is gone); FLY builds in 14 160 (was 14 960).

## 0.9.1 – clearer screens
A pass over every screen by a UI designer, an FPV pilot and the author.
- **Profiles ask first**: tapping a PID / Rate Profile opens "Switch … to PID Profile 2?" before anything is written (rule 1). A blocked tap says why.
- **Confirm lists the changes**, old > new in Configurator words ("Roll Center Sensitivity 70 > 80"); a Rates Type change lists max °/s per axis. Buttons: Cancel · Try · Save to FC.
- **PIDs match Betaflight**: the 8 simplified-tuning sliders in the Configurator's order and names (Damping, Tracking, Stick Response, Dynamic Damping, Drift - Wobble, Pitch Damping, Pitch Tracking, Master Multiplier), 4 a page at finger size, with "PID Tuning: OFF / RP / RPY".
- **Rates in Configurator words**: Center Sens. / Max Rate / Expo and RC Rate / Super Rate / RC Expo; "Rates Type ACTUAL"; "Convert to Betaflight"; the curve shows the max before a change ("(was 670)").
- **A trial blocks other saves** (PIT setup, safe writes): a tried value lives in the FC's RAM and any save would keep it.
- **Mode names as Betaflight**: FLIP OVER AFTER CRASH, LAUNCH CONTROL (FLY keeps TURTLE / LAUNCH).
- **Clearer lists**: Logs get column heads and 34 px rows; Packs show "-" until 6 flights; Settings toggles say what they do; LINK labels the presets and sets VTX apart.
- **Colour only with meaning** on CRAFT; "Got it" instead of a yellow OK; "+N more" when suggestions don't fit; the Filters placeholder is gone.
- **Bigger targets**: back and header buttons 36 px, trial Keep / Revert 36 px, the whole pre-flight card closes on tap.
- **Lite**: "ACRO" without Betaflight's "*", "No flight yet" before the first arm.

## 0.9.0
- **One bar.** The header is gone: the first tab carries the craft's name (FLY without one), the radio battery sits at the end of the bar, a heat chip or "PIT ON" takes its place when it matters. The model timer shows inside the arm block only when one is set.
- **TUNE opens on tiles**: Rates, PIDs, Profiles, History (dated backups, one-tap restore).
- **Try before saving**: a checked write without the EEPROM save. Betaflight runs the new values until power-off; Keep saves them, Revert (or unplugging the pack) puts the saved values back. A short link drop keeps the trial.
- **Rates type switch**: Betaflight ⇄ Actual with the same feel (fitted along the whole stick, within about 5 % of max), written only with Save.
- **PID preview**: under the sliders, the P / I / D / F the FC will use (the FC calculates it, nothing is saved).
- **CRAFT opens on tiles**: Quad, Packs (sag and capacity trends per numbered pack), Logs (every pack by day, tap for that flight's summary), Settings (versions against tested ones, memory, errors, toggles), Lights, and Digital PIT Mode when the FC has it.
- **Find my quad** (LINK, and SYS › Tools on any radio): path loss, warmer / colder, 30 s history, power raised by itself with a reason line and tones; ELRS power / Dynamic / packet rate backed up first and put back when you leave, even after a power-off.
- **ELRS favorites**: Race / Free / Long / Own hold packet rate, power, Dynamic and telemetry ratio; apply with one confirm, every setting read back.
- **Digital PIT Mode**: put the FC's USER mode (PINIO video power) on a switch by moving the switch; checked write of one mode slot, backup and undo; goggles test once per craft.
- **Lights** (gimbal rings and SW buttons): looks for Disarmed, Armed and any switch, live preview, overlays (throttle heat, pack / LQ gauge, arm state, GPS, sparks), holiday themes, brightness cap. The buttons show write progress and a green / red result. The model's RGB LED special function is paused while Lights is on and put back when it is off.
- **SWITCHES**: Betaflight modes / radio switches / Sim selector; a switch you move lights its rows. Sim view: channels 1–8 live and each quad's rates to copy into the sim.
- **Heat heads-up**: FC / ESC / VTX temperature when the quad sends it; a chip and one buzz, never a screen change. No data, nothing shown.
- **Lite for mono radios** (128×64): telemetry screen with pack, link, arm, armed time, pack summary and the LOW / LAND buzz; Find in Tools. Same core files, its own package.
- A bench arm under 10 s is not a flight. Saved files carry a format version; a newer file is never overwritten.
- Every page and create() stay under 15 000 instructions (the radio stops a script at 20 000): screens build over a few frames.

## 0.5
- Wireless simulator: one tap starts the ELRS module's WiFi or Bluetooth joystick; runs until Stop, no menus.
- USB simulator button: turns the internal RF module and gimbal LEDs off, Stop restores them exactly (survives a power cycle). No sim model needed.
- App mode layout on EdgeTX 2.12+: touch and hold opens full screen at once. A short MDL, SYS or TELE leaves full screen (long presses untouched).
- Pre-flight card on FLY before the first arm of a pack (pack, packs today, props, profiles, beeper, blackbox); x hides it.
- Day summary on CRAFT: packs, air time, worst link. Pack history saved even with the summary screen off.
- Changed in Betaflight: each connect compares rates, PID sliders, modes, battery, VTX, frame and firmware with last time; shown on the pre-flight card and CRAFT.
- Pre-flight steps aside by itself after 10 s when every line is green; a warning keeps it up.
- Props diagram (CRAFT → Props): motor numbers and spin with drawn props and arrows; frame and prop direction kept per craft.
- Sims show big sticks.
- Sensors read by id (less work per frame).
- Faster stick view: sticks redraw every frame on their own; the rest of the screen ~7 times a second (at once after a press).
- Wheel navigation on every page (ring + ENTER, edit values on TUNE); RTN cancels dialogs.
- Layout fixes for 480x272 and portrait 320x480 screens.
- Radio switches and their AUX channels shown when no quad is connected.
- Touch: instant highlight, acts on release, near misses count for the closest button.
- "Touch and hold" hint until the widget is opened full screen.
- No voice of its own: EdgeTX's alarms speak; the widget adds a battery buzz.
- Installer: creates a QuadDeck model with its own picture; one-click package.

## 0.4
- LINK: ELRS packet rate and TX power, analog VTX band/channel/power, link margin and range left.
- TUNE: rate and PID profile switch. CRAFT: trends, sensor calibration, blackbox space.
- Pack summary: failsafe record, time left, packs per day; lost-quad GPS card.
