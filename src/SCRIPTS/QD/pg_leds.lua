-- QuadDeck lite · LEDS page (radios with RGB LEDs only): Lights on / off, the Disarmed and Armed look, brightness,
-- feedback lights and the SW1-SW6 button mode. ENTER on a value: the wheel changes it, shown on the LEDs at once (disarmed);
-- ENTER keeps it, EXIT puts it back. Same lights.txt as the colour widget. © 2026 Eden Banim
return function(U)
  local floor, X = math.floor, U.X
  local Lt, cfg = X.get()
  local LOOKS = { { "White", "solid", { 200, 200, 200 } }, { "Green", "solid", { 0, 220, 60 } }, { "Blue", "solid", { 0, 80, 255 } },
    { "Red", "solid", { 255, 0, 0 } }, { "Yellow", "solid", { 255, 200, 0 } }, { "Breathe", "breathe", { 0, 80, 255 } },
    { "Sticks", "stick", { 200, 200, 200 } }, { "Rainbow", "rainbow", { 200, 200, 200 } }, { "Off", "off", { 0, 0, 0 } } }
  local BTN = { { "auto", "Auto" }, { "radio", "Radio" }, { "all", "All six" } }
  local ROWS = { "Lights", "Disarmed", "Armed", "Bright", "Feedback" }   -- Feedback: connect, page, write lights
  if #(Lt.layout.buttons or {}) > 0 then ROWS[6] = "Buttons" end
  local M = {}
  local sel, top, edit, ph, btn, msg = 1, 1, nil, nil, 1, nil

  local function same(a, b) return a[1] == b[1] and a[2] == b[2] and a[3] == b[3] end
  local function lookIdx(l)
    for i, d in ipairs(LOOKS) do
      if d[2] == l.effect and (d[2] ~= "solid" or same(d[3], l.color)) then return i end
    end
    return 0                                           -- set on the colour widget: "Custom" until changed
  end
  local function btnIdx() for i, b in ipairs(BTN) do if b[1] == cfg.buttons then return i end end return 1 end
  local function value(r, c)
    c = c or cfg
    if r == 1 then return c.on and "On" or "Off" end
    if r == 2 or r == 3 then local i = lookIdx(r == 2 and c.disarmed or c.armed); return i > 0 and LOOKS[i][1] or "Custom" end
    if r == 4 then return floor(c.maxBright * 100 + 0.5) .. "%" end
    if r == 5 then return c.fb and "On" or "Off" end
    for _, b in ipairs(BTN) do if b[1] == c.buttons then return b[2] end end
  end

  -- the value being edited is a copy; the LEDs show it at once
  local function copy(c) local t = {}; for k, v in pairs(c) do t[k] = v end; return t end
  local function step(k)
    local d = k == "next" and 1 or -1
    local e = edit
    if sel == 2 or sel == 3 then
      local f = sel == 2 and "disarmed" or "armed"
      if e.i == 0 then e.i = d > 0 and 1 or #LOOKS else e.i = (e.i + d - 1) % #LOOKS + 1 end
      local L = LOOKS[e.i]
      e.c[f] = { effect = L[2], color = L[3], color2 = { 0, 0, 0 }, bright = e.c[f].bright }
      Lt.preview(e.c[f])
    elseif sel == 4 then
      e.c.maxBright = math.max(0.1, math.min(1, floor(e.c.maxBright * 10 + 0.5) / 10 + d * 0.1))
      Lt.config(e.c)
    elseif sel == 5 then
      e.c.fb = not e.c.fb
      Lt.config(e.c)
    elseif sel == 6 then
      e.i = (e.i + d - 1) % #BTN + 1
      e.c.buttons = BTN[e.i][1]
      Lt.config(e.c)
    end
  end
  local function stop(keep)
    Lt.preview(nil)
    if keep then
      if X.save(edit.c) then cfg = X.cfg else ph, msg, btn = "result", "Could not save to the SD card", 1; Lt.config(cfg) end
    else Lt.config(cfg) end
    edit = nil
  end

  function M.tick() if edit and U.armed() then stop(false) end end
  function M.modal() return ph ~= nil end
  function M.close() if edit then stop(false) end; X.release() end

  function M.key(k)
    if k == "open" then sel, top = 1, 1 return end
    if ph == "result" then if k == "enter" or k == "exit" then ph = nil end return end
    if ph == "on" then                                  -- turning Lights on: one confirm
      if k == "exit" then ph = nil return end
      if k == "next" or k == "prev" then btn = 3 - btn return end
      if k ~= "enter" then return end
      ph = nil
      if btn == 2 then return end
      local c = copy(cfg); c.on = true
      if not X.own(true) then ph, msg = "result", "Could not save to the SD card - nothing changed" return end
      if X.save(c) then cfg = X.cfg; U.flash(true) else X.own(false); ph, msg = "result", "Could not save to the SD card" end
      return
    end
    if edit then
      if k == "next" or k == "prev" then step(k) elseif k == "enter" then stop(true) elseif k == "exit" then stop(false) end
      return
    end
    if k == "exit" then return "exit" end
    if k == "next" then sel = math.min(#ROWS, sel + 1) elseif k == "prev" then sel = math.max(1, sel - 1) end
    top = math.max(1, math.min(top, sel, #ROWS - 3), sel - 3)
    if k ~= "enter" then return end
    if U.armed() then ph, msg, btn = "result", "Armed - disarm to change the lights", 1 return end
    if sel == 1 then
      if not cfg.on then ph, btn = "on", 1 return end
      local c = copy(cfg); c.on = false
      if X.save(c) then cfg = X.cfg; X.own(false) else ph, msg = "result", "Could not save to the SD card" end
      return
    end
    edit = { c = copy(cfg), i = sel == 6 and btnIdx() or lookIdx(sel == 2 and cfg.disarmed or cfg.armed) }
  end

  function M.draw(focus)
    if ph == "on" then
      lcd.drawFilledRectangle(0, 0, LCD_W, 9); lcd.drawText(1, 1, "Lights on?", BOLD + INVERS)
      U.wrap("Pauses this model's RGB LED function. Off puts it back.", 13, 0, 3)
      U.buttons(51, { "Turn on", "Back" }, btn)
      return
    elseif ph == "result" then
      lcd.drawFilledRectangle(0, 0, LCD_W, 9); lcd.drawText(1, 1, "Not changed", BOLD + INVERS)
      U.wrap(msg or "", 14, 0, 3)
      U.buttons(51, { "OK" }, 1)
      return
    end
    for n = top, math.min(#ROWS, top + 3) do
      local on = focus and n == sel
      U.row(11 + (n - top) * 13, ROWS[n], value(n, on and edit and edit.c or cfg), on, on and edit)
    end
  end

  return M
end
