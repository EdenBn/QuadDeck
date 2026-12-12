-- QuadDeck lite for radios without colour screens (128x64, 212x64): keys and wheel, pages in a row.
--   FLY   link quality, pack voltage per cell, arm state, Timer 1 (or the armed time); the pack summary after
--         landing (ENTER closes it, ENTER on FLY opens the last one); a buzz on battery LOW / LAND.
--   LINK  ELRS packet rate, TX power, telemetry ratio and four presets (SCRIPTS/QD/pg_link.lua)
--   LEDS  only on radios with RGB LEDs (SCRIPTS/QD/pg_leds.lua + ltx.lua)
-- Wheel / + - : next page; ENTER: into the page; EXIT: back. Same core files as the widget: /WIDGETS/QuadDeck/
-- when there, else /SCRIPTS/QD/; data files only in that folder. Find my quad: SYS > Tools. © 2026 Eden Banim
local DIR = (fstat and fstat("/WIDGETS/QuadDeck/flight.lua")) and "/WIDGETS/QuadDeck/" or "/SCRIPTS/QD/"
local UI = "/SCRIPTS/QD/"
local floor = math.floor
local R, A, X, P, armed, link, hadLink, lastT, quietUntil, cellsG, helloed, lostAt
local page, focus = 1, false
local PAGES = { { "FLY" }, { "LINK", "pg_link.lua" } }
local U = { DIR = DIR }

local function tlm(n) local f = getFieldInfo(n); if not f then return nil end; local v = getValue(f.id); return type(v) == "number" and v or nil end
local function mmss(s)
  local a = math.abs(s)
  return (s < 0 and "-" or "") .. string.format("%d:%02d", floor(a / 60), a % 60)
end

---------------------------------------------------------------- shared with the page files
-- the quad is armed right now (link up), or the radio's CH5 is on (ELRS's own "armed", seen even with telemetry off)
function U.armed() return (armed and link) or ((getOutputValue and getOutputValue(4) or 0) > 0) end
function U.quiet() quietUntil = getTime() + 400 end        -- packet rate change: the short drop is not a landing
function U.flash(ok) if X and X.Lt then X.Lt.flash(ok) end end
function U.read(p)
  local f = io.open(p, "r")
  if not f then return nil end
  local t = {}
  while true do
    local c = io.read(f, 1024)
    if not c or c == "" then break end
    t[#t + 1] = c
  end
  io.close(f)
  return table.concat(t)
end
-- safe write: <p>.new written and read back first, then it takes the old file's place
function U.write(p, body)
  local f = io.open(p .. ".new", "w")
  if not f then return false end
  io.write(f, body); io.close(f)
  if U.read(p .. ".new") ~= body then return false end
  if rename and del then
    del(p)
    if rename(p .. ".new", p) == 0 then return true end
  end
  f = io.open(p, "w")
  if not f then return false end
  io.write(f, body); io.close(f)
  if del then del(p .. ".new") end
  return U.read(p) == body
end
-- top line: title on the left, page number on the right; inverted = EdgeTX menu style
function U.bar(text, inv)
  local f = inv and INVERS or 0
  if inv then lcd.drawFilledRectangle(0, 0, LCD_W, 9) else lcd.drawLine(0, 9, LCD_W - 1, 9, SOLID, 0) end
  lcd.drawText(1, 1, text, f + BOLD)
  lcd.drawText(LCD_W - 1, 1, page .. "/" .. #PAGES, f + RIGHT)
end
-- one list row (13 px): label left, value right in the bigger font (small: a status word, or a long value, in the
-- body font);
-- sel = row selected, edit = value being changed
function U.row(y, label, value, sel, edit, small)
  local f = 0
  small = small or (value and (#label * 6 + #value * 9 > LCD_W - 8))   -- too long for the big font
  if sel and not edit then lcd.drawFilledRectangle(0, y, LCD_W, 13); f = INVERS end
  lcd.drawText(2, y + 3, label, f)
  if value then lcd.drawText(LCD_W - 2, small and y + 3 or y + 1, value, (small and 0 or MIDSIZE) + RIGHT + f + (edit and INVERS + BLINK or 0)) end
end
-- a row of buttons at y; the selected one filled
function U.buttons(y, list, sel)
  local w = floor(LCD_W / #list)
  for i, t in ipairs(list) do
    local x = (i - 1) * w
    if i == sel then lcd.drawFilledRectangle(x + 1, y, w - 2, 12) else lcd.drawRectangle(x + 1, y, w - 2, 12) end
    lcd.drawText(x + floor(w / 2), y + 2, t, CENTER + (i == sel and INVERS or 0))
  end
end
-- word wrap to the screen width; returns the y under the last line
function U.wrap(s, y, flags, lines)
  local n, line = floor(LCD_W / 6) - 1, ""
  for w in string.gmatch(s .. " ", "(%S+)%s") do
    if line ~= "" and #line + 1 + #w > n then
      if lines == 1 then break end
      lcd.drawText(1, y, line, flags or 0); y, line = y + 9, w
      lines = lines and lines - 1
    else line = line == "" and w or (line .. " " .. w) end
  end
  if line ~= "" then lcd.drawText(1, y, line, flags or 0); y = y + 9 end
  return y
end

local function init()
  R = loadScript(DIR .. "flight.lua")()()
  A = loadScript(DIR .. "alerts.lua")()()
  if setRGBLedColor and applyRGBLedColors then       -- radios with LED rings / RGB buttons (stock or modified)
    X = loadScript(UI .. "ltx.lua")()(U)
    U.X = X
    X.boot()
    PAGES[3] = { "TXled", "pg_leds.lua" }
  end
end

local function swPos(n) local v = getValue(n); if type(v) ~= "number" then return nil end; return v > 300 end

-- every cycle, screen shown or not: the pack recorder, the warnings, the LEDs and an open LINK page keep running
local function background()
  local t = getTime() * 10
  if lastT == t then return end
  lastT = t
  local lq = tlm("RQly")
  local f = getSourceValue and getFieldInfo("RQly")
  if f and select(2, getSourceValue(f.id)) == false then lq = nil end   -- frozen LQ (sensor stopped) is no link
  link = (lq or 0) > 0
  if link then hadLink = true end
  if link then lostAt = nil                      -- Lights hello: once per connect (a drop under 3 s is the same one)
    if not helloed and X and X.Lt then helloed = true; X.Lt.hello(255, 255, 255) end
  elseif helloed then lostAt = lostAt or t; if t - lostAt > 3000 then helloed = nil end end
  local fm = getValue("FM")                      -- Betaflight ends the flight mode with "*" while disarmed
  if link and type(fm) == "string" and fm ~= "" and fm ~= "!FS!" then armed = not string.find(fm, "[%*!%?]$") end   -- disarmed: * (2025+ also ! and ?)
  local v = tlm("RxBt")
  if not (v and v > 0) and not armed then cellsG = nil end   -- one guess per pack, at rest (not under load)
  if not cellsG and v and v > 0 and not armed then cellsG = floor(v / 4.4) + 1 end
  local cells = cellsG
  local s = { link = link or getTime() < (quietUntil or 0), armed = armed, v = v, cells = cells, a = tlm("Curr"),
    mah = tlm("Capa"), lq = lq, thr = getValue("thr"), ail = getValue("ail"), ele = getValue("ele"), rud = getValue("rud") }
  R.step(t, s)
  if R.pack ~= A.pk then A.pk = R.pack; A.newPack() end      -- a new pack: LOW and LAND warn again
  local say = A.step(t, { armed = armed, link = link, perCell = cells and v and v / cells, warnV = 3.5, minV = 3.3, lq = link and lq })
  if say and (say.file == "batlow" or say.file == "landnow") and playHaptic then
    playHaptic(say.file == "landnow" and 60 or 20, 0)
  end
  if X then
    s.failsafe = armed and hadLink and not link
    s.pack = cells and v and math.max(0, math.min(1, (v / cells - 3.3) / 0.9))
    s.lq = link and lq or nil
    s.inUse = X.inUse
    if X.cfg and X.cfg.buttons == "all" then s.btn = {}; for j = 1, 6 do s.btn[j] = (X.inUse[j] and swPos("SW" .. j)) or false end end   -- None = never on
    X.step(t, s)
  end
  if P and P.tick then P.tick(t) end
end

---------------------------------------------------------------- FLY
local function fly()
  local p = R.pack
  local fm = getValue("FM")
  fm = type(fm) == "string" and string.gsub(fm, "[%*!%?]$", "") or ""
  if armed and link then U.bar("ARMED " .. fm, true)
  elseif hadLink and not link then U.bar(armed and "LINK LOST" or "No link", armed)
  else U.bar(link and ("Disarmed " .. fm) or "No link", false) end
  -- link on the left, battery on the right (as on the colour widget)
  local lq = tlm("RQly")
  lcd.drawText(1, 12, link and (floor(lq) .. "%") or "--", DBLSIZE + (link and lq < 70 and INVERS or 0))
  local rs = LCD_W > 150 and link and tlm("1RSS")      -- wide screens: the signal too
  lcd.drawText(1, 30, rs and string.format("LQ  %ddBm", rs) or "LQ", 0)
  local v = tlm("RxBt")
  local cells = cellsG
  local pc = cells and v and v > 0 and v / cells
  local low = pc and (pc <= 3.3 and "LAND " or pc <= 3.5 and "LOW ") or ""
  lcd.drawText(LCD_W - 1, 12, pc and string.format("%.2fV", pc) or "-.--V", DBLSIZE + RIGHT + (low ~= "" and INVERS or 0))
  lcd.drawText(LCD_W - 1, 30, cells and string.format("%s%dS %.1fV", low, cells, v) or "Pack", RIGHT)
  lcd.drawLine(0, 40, LCD_W - 1, 40, DOTTED, 0)
  local tm = model.getTimer and model.getTimer(0)
  local label, sec = "Armed", p and floor(p.armedMs / 1000) or 0
  if tm and (tm.mode or 0) ~= 0 then label, sec = (tm.name and tm.name ~= "") and tm.name or "Timer 1", tm.value or 0 end
  lcd.drawText(1, 50, label, 0)
  lcd.drawText(LCD_W - 1, 45, mmss(sec), DBLSIZE + RIGHT)
end

local function summary(k)
  if k == "enter" or k == "exit" then R.close() return end
  local S = R.summary(nil, tlm("Curr") ~= nil)
  if not S then R.close() return end
  lcd.drawText(1, 1, "Pack summary", BOLD)
  lcd.drawText(LCD_W - 1, 1, mmss(S.time), BOLD + RIGHT)
  lcd.drawLine(0, 9, LCD_W - 1, 9, SOLID, 0)
  U.row(11, "Lowest", S.vLoadMin and string.format("%.2fV", S.vLoadMin) or "-")
  U.row(24, "At rest", S.restAfter and string.format("%.2fV", S.restAfter) or "-")
  local h = S.health[1]                              -- the worst finding first, else the flights and mAh
  local y = U.wrap(h and h[2] or "Pack OK", 39, h and h[1] >= 3 and INVERS or 0, 3)
  if y <= 48 then lcd.drawText(2, y, S.arms .. (S.arms == 1 and " flight" or " flights") .. (S.mah and ("  " .. S.mah .. "mAh") or ""), 0); y = y + 9 end
  if y <= 57 then lcd.drawText(LCD_W - 1, 57, "ENTER close", SMLSIZE + RIGHT) end
end

---------------------------------------------------------------- keys and pages
local function key(e)
  if not e or e == 0 then return nil end
  if e == EVT_VIRTUAL_NEXT or e == EVT_VIRTUAL_NEXT_REPT or e == EVT_ROT_RIGHT then return "next" end
  if e == EVT_VIRTUAL_PREV or e == EVT_VIRTUAL_PREV_REPT or e == EVT_ROT_LEFT then return "prev" end
  if e == EVT_VIRTUAL_ENTER or e == EVT_ENTER_BREAK then return "enter" end
  if e == EVT_VIRTUAL_EXIT or e == EVT_EXIT_BREAK then return "exit" end
  if e == EVT_VIRTUAL_NEXT_PAGE then return "pgnext" end
  if e == EVT_VIRTUAL_PREV_PAGE then return "pgprev" end
end

local function goPage(n)
  if P and P.busy and P.busy() then return end      -- a write in progress finishes first
  if P and P.close then P.close() end
  P, focus = nil, false
  collectgarbage()
  if X and X.Lt and n ~= page then X.Lt.nav(true, n < page and -1 or 1) end   -- Lights: a sweep that way
  page = (n - 1) % #PAGES + 1
  if PAGES[page][2] then P = loadScript(UI .. PAGES[page][2])()(U) end
end

local function run(event)
  background()
  lcd.clear()
  local k = key(event)
  local modal = P and P.modal and P.modal()
  if R.open and not modal then summary(k) return 0 end
  if k == "pgnext" or k == "pgprev" then goPage(page + (k == "pgnext" and 1 or -1)); k = nil end
  if focus and P then
    if k and P.key(k) == "exit" then focus = false end
  elseif k == "next" or k == "prev" then goPage(page + (k == "next" and 1 or -1))
  elseif k == "enter" then
    if P then focus = true; if P.key then P.key("open") end
    elseif R.pack and R.pack.arms > 0 and not armed then R.open = true; summary() return 0 end
  elseif k == "exit" and page ~= 1 then goPage(1) end
  if not P then fly() return 0 end
  if not (P.modal and P.modal()) then U.bar(PAGES[page][1], true) end
  P.draw(focus)
  return 0
end

return { init = init, background = background, run = run }
