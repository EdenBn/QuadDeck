# Changelog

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
- Installer: creates a TXLauncher model with its own picture; one-click package.

## 0.4
- LINK: ELRS packet rate and TX power, analog VTX band/channel/power, link margin and range left.
- TUNE: rate and PID profile switch. CRAFT: trends, sensor calibration, blackbox space.
- Pack summary: failsafe record, time left, packs per day; lost-quad GPS card.
