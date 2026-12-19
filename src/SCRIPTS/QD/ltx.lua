-- QuadDeck lite · Lights on mono radios with RGB LEDs (stock or modified: rings, SW1-SW6 6POS buttons).
-- Runs the widget's engine (lights.lua) from lights.txt, the same file format. One LED owner at a time: Lights on
-- pauses this model's RGB LED special functions (their numbers saved in lightsf.txt first), Lights off puts them
-- back. Nothing under RADIO/ or MODELS/ is opened; the model is changed through the EdgeTX model API only.
-- © 2026 Eden Banim
return function(U)
  local LIGHTF, LIGHTSF = U.DIR .. "lights.txt", U.DIR .. "lightsf.txt"
  local RGB_SF = FUNC_SET_SCREEN and FUNC_SET_SCREEN + 2            -- FUNC_RGB_LED has no Lua constant
  local X = {}


  X.inUse = {}
  function X.get()
    if not X.Lt then
      X.Lt = loadScript(U.DIR .. "lights.lua")()({
        set = function(i, r, g, b)                 -- a button set as a switch refuses: colour it as an override
          local took = setRGBLedColor(i, r or 0, g or 0, b or 0) ~= false
          for j, id in ipairs(X.Lt.layout.buttons or {}) do
            if id == i then
              X.inUse[j] = not took                    -- refused = a switch use is set for this button
              if not took and setCFSLedColor then if r then setCFSLedColor("SW" .. j, r, g, b) else setCFSLedColor("SW" .. j) end end
            end
          end
        end,
        apply = function() applyRGBLedColors() end })   -- the engine finds the LED layout itself
      X.cfg = X.Lt.config(X.Lt.parse(U.read(LIGHTF)))
    end
    return X.Lt, X.cfg
  end
  function X.save(cfg) X.cfg = X.Lt.config(cfg); return U.write(LIGHTF, X.Lt.serialize(X.cfg)) end

  local function modelName() local i = model.getInfo and model.getInfo(); return i and i.name or "" end
  -- lightsf.txt, shared with the colour widget: one line per model, "<model name>|<paused function numbers>"
  function X.own(on)
    if not RGB_SF then return not on end
    local me, rows, mine = modelName(), {}, nil
    for l in string.gmatch(U.read(LIGHTSF) or "", "[^\n]+") do
      local name, list = string.match(l, "^(.*)|([%d,]*)$")
      if name == me then mine = list elseif name then rows[#rows + 1] = l end
    end
    local function save(extra)
      if extra then rows[#rows + 1] = extra end
      return U.write(LIGHTSF, #rows > 0 and (table.concat(rows, "\n") .. "\n") or "")
    end
    if on then
      if mine then return true end                   -- already paused on this model: keep that list
      local idx = {}
      for i = 0, 63 do
        local cf = model.getCustomFunction(i)
        if not cf then break end
        if cf.func == RGB_SF and cf.active == 1 then idx[#idx + 1] = i end
      end
      if not save(me .. "|" .. table.concat(idx, ",")) then return false end   -- nothing changes unless saved
      for _, i in ipairs(idx) do local cf = model.getCustomFunction(i); cf.active = 0; model.setCustomFunction(i, cf) end
      return true
    end
    if not mine then return true end
    for n in string.gmatch(mine, "%d+") do
      local cf = model.getCustomFunction(tonumber(n))
      if cf and cf.func == RGB_SF then cf.active = 1; model.setCustomFunction(tonumber(n), cf) end
    end
    save()
    return true
  end

  -- start: Lights was on → the engine runs; off but a special function still paused → put it back
  function X.boot()
    local t = U.read(LIGHTF)
    if t and string.find(t, "\non=1", 1, true) then X.get()
    elseif #(U.read(LIGHTSF) or "") > 0 then X.own(false) end
  end

  function X.step(now, s) if X.Lt then X.Lt.step(now, s) end end
  -- LEDs page closed with Lights off: hand the buttons back once, then free the engine
  function X.release() if X.Lt and not X.cfg.on then X.Lt.at = nil; X.Lt.step(getTime() * 10, {}); X.Lt, X.cfg = nil, nil end end

  return X
end
