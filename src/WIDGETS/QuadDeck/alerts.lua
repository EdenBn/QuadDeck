--[[
  QuadDeck · in-flight warnings (the screen never changes by itself). The widget plays no voice:
  EdgeTX speaks its own telemetry / link alarms; main.lua turns battery LOW / LAND into a buzz only.
  Pure logic, tested on the PC. Call every refresh while armed or just after a link drop:
    local say = alerts.step(nowMs, { armed, link, perCell, warnV, minV, lq, margin })
  Returns nil or { file = "batlow", haptic = 0|1|2 } (0 none, 1 short, 2 long). Rules:
    LOW   below the FC warning cell voltage for 3 s → "Battery low" + short; again after 30 s
    LAND  below the FC minimum cell voltage for 3 s → "Land now" + long; every 15 s
    LINK  LQ < 80 % or margin < 10 dB → "Link weak" once per dip (re-armed after 10 s good)
    CRIT  LQ < 60 % or margin < 5 dB → "Link critical" + short; every 5 s
    LOST  link gone while armed → "Telemetry lost" once; "Telemetry back" when it returns
  At most one message per 3 s; the most urgent waiting one goes first.
]]
return function()
  local A = { lowSince = nil, landSince = nil, lastLow = nil, lastLand = nil, packLow = false,
    weakDip = false, goodSince = nil, lastCrit = nil, lost = false, lastMsg = -1e9 }

  -- a new pack (voltage back up) clears the LOW mark
  function A.newPack() A.packLow, A.lastLow, A.lastLand = false, nil, nil end

  function A.step(now, s)
    local want = {}                                   -- {priority, file, haptic}
    local function add(p, f, h) want[#want + 1] = { p, f, h } end

    -- telemetry lost / back (only meaningful once we have been armed)
    if not s.link then
      if s.armed and not A.lost then A.lost = true; add(1, "tlmlost", 2) end
    elseif A.lost then
      A.lost = false; add(4, "tlmback", 0)
    end

    if s.armed and s.link then
      -- battery, per cell, with 3 s grace for punch-out sag
      local pc = s.perCell
      if pc and s.minV and pc < s.minV then
        A.landSince = A.landSince or now
        if now - A.landSince >= 3000 and (not A.lastLand or now - A.lastLand >= 15000) then
          A.lastLand = now; A.packLow = true; add(1, "landnow", 2)
        end
      else A.landSince = nil end
      if pc and s.warnV and pc < s.warnV then
        A.lowSince = A.lowSince or now
        if now - A.lowSince >= 3000 and not A.lastLand and (not A.lastLow or (now - A.lastLow >= 30000 and A.lastLow > 0)) then
          if not A.lastLow then A.lastLow = now; A.packLow = true; add(2, "batlow", 1)
          elseif now - A.lastLow >= 30000 then A.lastLow = -1; add(2, "batlow", 1) end  -- once more, then quiet
        end
      else A.lowSince = nil end

      -- link
      local crit = (s.lq and s.lq < 60) or (s.margin and s.margin < 5)
      local weak = crit or (s.lq and s.lq < 80) or (s.margin and s.margin < 10)
      if crit then
        if not A.lastCrit or now - A.lastCrit >= 5000 then A.lastCrit = now; add(1, "linkcrit", 1) end
      end
      if weak then
        A.goodSince = nil
        if not A.weakDip and not crit then A.weakDip = true; add(3, "linkweak", 0) end
        if crit then A.weakDip = true end
      else
        A.goodSince = A.goodSince or now
        if now - A.goodSince >= 10000 then A.weakDip = false end
      end
    end

    if A.pending then                                  -- what waits joins the new ones (a newer, milder one must not drop a waiting LAND)
      for _, w in ipairs(want) do A.pending[#A.pending + 1] = w end
      want = A.pending
    end
    if #want == 0 then return nil end
    if now - A.lastMsg < 3000 then A.pending = want; return nil end   -- kept for the next free slot
    A.pending = nil
    table.sort(want, function(a, b) return a[1] < b[1] end)
    A.lastMsg = now
    return { file = want[1][2], haptic = want[1][3] }
  end

  return A
end
