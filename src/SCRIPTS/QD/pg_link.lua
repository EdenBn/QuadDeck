-- QuadDeck lite · LINK page: ELRS packet rate, TX power, telemetry ratio (read from the module with elrs.lua)
-- and four presets (Race, Freestyle, Long range, Custom) kept in crafts/elrsfav.txt, the same file as the colour
-- widget. Every change: pick > confirm > write > read back > result. Disarmed only. © 2026 Eden Banim
return function(U)
  local floor = math.floor
  local E = loadScript(U.DIR .. "elrs.lua")()(function(c, b) if crossfireTelemetryPush then crossfireTelemetryPush(c, b) end end)
  local KEYS = { { "rate", "Rate", "", "Packet rate", "Link drops a moment" }, { "power", "Power", "mW", "TX power", "Module runs warmer" },
                 { "tlm", "Telem", "", "Telem ratio", "Sensor rate changes" } }
  local DEF = { "Race", "Freestyle", "Long range", "Custom" }
  -- ready-made until saved over (as the colour widget): rate + telemetry, the power stays yours
  local READY = { { rate = "500Hz", tlm = "Std" }, { rate = "250Hz", tlm = "Std" }, { rate = "50Hz", tlm = "Std" }, {} }
  local FAV = U.DIR .. "crafts/elrsfav"
  local M = {}
  local sel, ph, list, li, btn, q, msg, okr, fv, steps = 1, nil, nil, 1, 1, nil, nil, nil, 1, 0
  local FV, FT

  -- presets file: key=value lines, a .bak kept; a newer format (later QuadDeck) is never overwritten
  local function kv(s)
    local t = {}
    for k, v in string.gmatch(s or "", "([%w_]+)=([^\n]*)") do local n = tonumber(v); t[k] = n and tostring(n) == v and n or v end
    return next(t) and t
  end
  local function favs()
    local t = kv(U.read(FAV .. ".txt")) or kv(U.read(FAV .. ".bak")) or {}
    FV, FT = {}, t
    for k, d in ipairs(DEF) do
      local f, mine = { name = t["n" .. k] or d }, t["rate" .. k] ~= nil or t["power" .. k] ~= nil
      for _, fk in ipairs(KEYS) do f[fk[1]] = mine and t[fk[1] .. k] or (not mine and READY[k][fk[1]]) or nil end
      f.set = f.rate ~= nil or f.power ~= nil
      FV[k] = f
    end
  end
  local function cur(key) local f = E.f[key]; return f and f.options and f.options[(f.value or 0) + 1] end
  local function idx(key, name)
    local f = E.f[key]
    if not (f and f.options and name) then return nil end
    for k, o in ipairs(f.options) do if o == tostring(name) then return k - 1 end end
  end
  local function save(k)
    if (tonumber(FT.v) or 0) > 1 then return false end
    for _, fk in ipairs(KEYS) do FT[fk[1] .. k] = cur(fk[1]) end
    FT["n" .. k], FT.v = FV[k].name, 1
    local out = {}
    for key, v in pairs(FT) do out[#out + 1] = key .. "=" .. tostring(v) .. "\n" end
    table.sort(out)
    if mkdir and fstat and not fstat(U.DIR .. "crafts") then mkdir(U.DIR .. "crafts") end
    local old = U.read(FAV .. ".txt")
    if old and #old > 0 then U.write(FAV .. ".bak", old) end
    local ok = U.write(FAV .. ".txt", table.concat(out))
    favs()
    return ok
  end
  -- the preset that matches the module now
  local function active()
    for k, f in ipairs(FV) do
      if f.set then
        local same = true
        for _, fk in ipairs(KEYS) do if f[fk[1]] ~= nil and tostring(f[fk[1]]) ~= cur(fk[1]) then same = false end end
        if same then return k end
      end
    end
  end
  favs()

  local function done(ok, m) ph, okr, msg, btn, q, E.result = "result", ok, m, 1, nil, nil; U.flash(ok) end

  function M.tick(now)
    if crossfireTelemetryPop then                     -- module replies; nothing else is read on this page
      for _ = 1, 8 do
        local c, d = crossfireTelemetryPop()
        if not c then break end
        if c == 0x29 or c == 0x2B then E.handle(c, d) end
      end
    end
    if U.armed() then
      if ph == "busy" then done(false, "Armed - stopped") end
      return
    end
    E.tick(now)
    if ph ~= "busy" then return end
    if E.result == "failed" or E.state == "failed" then done(false, "The module did not take it")
    elseif q then                                     -- a preset: one setting at a time, each read back
      if E.state == "done" then
        E.result = nil
        local n = table.remove(q, 1)
        if n then
          if n[1] == "rate" then U.quiet() end
          E.set(n[1], n[2], now)
        else done(true, "Preset applied and checked") end
      end
    elseif E.result then done(E.result == "ok", E.result == "ok" and "Changed and checked" or "The module did not take it") end
  end

  function M.busy() return ph == "busy" end
  function M.modal() return ph ~= nil end
  function M.close() E = nil end

  local function move(k, n, v, lo) if k == "next" then return math.min(n, v + 1) elseif k == "prev" then return math.max(lo or 1, v - 1) end return v end
  local function queue(f)
    local t = {}
    for _, fk in ipairs(KEYS) do
      local want = f[fk[1]]
      local i = idx(fk[1], want)
      if i and tostring(want) ~= cur(fk[1]) then t[#t + 1] = { fk[1], i } end
    end
    return t
  end

  function M.key(k)
    local now = getTime() * 10
    if k == "open" then sel = 1; if E.state == "failed" then E.start(now) end return end
    if ph == "busy" then return end
    if ph == "result" then if k == "enter" or k == "exit" then ph = nil end return end
    if not ph then
      if k == "exit" then return "exit" end
      sel = move(k, 4, sel)
      if k ~= "enter" then return end
      if E.state == "failed" then E.start(now) return end
      if E.state ~= "done" then return end
      if U.armed() then return done(false, "Armed - disarm to change") end
      if sel == 4 then ph, fv = "presets", 1 return end
      local key = KEYS[sel][1]
      if not E.f[key] then return end
      list = {}
      for i, o in ipairs(E.f[key].options) do
        if o ~= "" then list[#list + 1] = { i - 1, o }; if i - 1 == E.f[key].value then li = #list end end
      end
      ph = "pick"
    elseif ph == "pick" then
      if k == "exit" then ph = nil return end
      li = move(k, #list, li)
      if k == "enter" then
        if list[li][1] == E.f[KEYS[sel][1]].value then ph = nil else ph, btn = "confirm", 1 end
      end
    elseif ph == "confirm" then
      if k == "exit" then ph = "pick" return end
      btn = move(k, 2, btn)
      if k ~= "enter" then return end
      if btn == 2 then ph = "pick" return end
      if U.armed() then return done(false, "Armed - nothing changed") end
      local key = KEYS[sel][1]
      if key == "rate" then U.quiet() end
      if E.set(key, list[li][1], now) then ph = "busy"; steps = 1 else done(false, "Not a valid choice") end
    elseif ph == "presets" then
      if k == "exit" then ph = nil return end
      fv = move(k, 4, fv)
      if k == "enter" then ph, btn = FV[fv].set and "fav" or "favsave", 1 end
    elseif ph == "fav" then
      if k == "exit" then ph = "presets" return end
      btn = move(k, 3, btn)
      if k ~= "enter" then return end
      if btn == 3 then ph = "presets" return end
      if btn == 2 then ph, btn = "favsave", 1 return end
      local t = queue(FV[fv])
      if #t == 0 then ph = "presets" return end
      if U.armed() then return done(false, "Armed - nothing changed") end
      q, steps, ph = t, #t, "busy"
    elseif ph == "favsave" then
      if k == "exit" then ph = "presets" return end
      btn = move(k, 2, btn)
      if k ~= "enter" then return end
      if btn == 2 then ph = FV[fv].set and "fav" or "presets"; btn = 1 return end
      local name = FV[fv].name
      if save(fv) then done(true, "Saved as " .. name) else done(false, "Could not save to the SD card") end
    end
  end

  local function title(t) lcd.drawFilledRectangle(0, 0, LCD_W, 9); lcd.drawText(1, 1, t, BOLD + INVERS) end
  local function unit(key, o) return o and (o .. (key == "power" and tonumber(o) and "mW" or "")) or "-" end

  function M.draw(focus)
    if ph == "pick" then
      local fk = KEYS[sel]
      title(fk[4])
      local top = math.max(1, math.min(li - 1, #list - 3))
      for n = top, math.min(#list, top + 3) do
        local y = 11 + (n - top) * 13
        U.row(y, list[n][1] == E.f[fk[1]].value and "now" or "", unit(fk[1], list[n][2]), n == li)
      end
    elseif ph == "confirm" then
      local fk = KEYS[sel]
      title(fk[4] .. "?")
      U.row(11, "Now", unit(fk[1], cur(fk[1])))
      U.row(24, "New", unit(fk[1], list[li][2]))
      lcd.drawText(1, 39, fk[5] .. ".", 0)
      U.buttons(51, { "Change", "Back" }, btn)
    elseif ph == "presets" then
      title("Presets")
      local a = active()
      for n = 1, 4 do
        local y = 11 + (n - 1) * 13
        U.row(y, FV[n].name, a == n and "now" or not FV[n].set and "empty" or nil, n == fv, false, true)
      end
    elseif ph == "fav" or ph == "favsave" then
      local f = FV[fv]
      title(ph == "fav" and ("Apply " .. f.name .. "?") or ("Save as " .. f.name .. "?"))
      for n, fk in ipairs(KEYS) do
        local y, now = 2 + n * 10, cur(fk[1])
        local want = ph == "fav" and f[fk[1]]
        lcd.drawText(1, y, fk[2], 0)
        local t = unit(fk[1], now)
        if ph == "fav" then
          t = want == nil and (t .. " kept") or not idx(fk[1], want) and (unit(fk[1], want) .. " n/a")
            or tostring(want) == now and (t .. " same") or ((now or "-") .. ">" .. unit(fk[1], want))
          if #t * 6 > LCD_W - 41 then t = "> " .. unit(fk[1], want) end
        end
        lcd.drawText(40, y, t, 0)
      end
      if ph == "fav" then U.buttons(51, { #queue(f) > 0 and "Apply" or "Same", "Save", "Back" }, btn)
      else U.buttons(51, { "Save", "Back" }, btn) end
    elseif ph == "busy" then
      title("LINK")
      lcd.drawText(floor(LCD_W / 2), 22, "Changing", MIDSIZE + CENTER)
      if q then lcd.drawText(floor(LCD_W / 2), 40, "Step " .. math.max(1, steps - #q) .. " of " .. steps, CENTER) end
    elseif ph == "result" then
      title(okr and "Done" or "Not changed")
      U.wrap(msg or "", 14, 0, 3)
      U.buttons(51, { "OK" }, 1)
    elseif E.state == "failed" then
      U.wrap("No answer from the ELRS module.", 14, 0, 2)
      lcd.drawText(1, 40, "ENTER: try again", 0)
    elseif E.state ~= "done" then
      lcd.drawText(floor(LCD_W / 2), 28, U.armed() and "Disarm first" or "Reading ELRS", MIDSIZE + CENTER)
    else
      local a = active()
      for n, fk in ipairs(KEYS) do U.row(11 + (n - 1) * 13, fk[2], unit(fk[1], cur(fk[1])), focus and sel == n) end
      U.row(50, "Presets", a and FV[a].name or ">", focus and sel == 4)
    end
  end

  return M
end
