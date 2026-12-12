--[[
  QuadDeck · Digital PIT Mode: video power from a switch, through a Betaflight USER mode (PINIO). Pure logic.
  A USER mode (permanent id 40-43) is in BOXIDS only when the board wires it to a PINIO pad, so "found" means
  the FC can switch something; what it switches is learned by the user's test (goggles on, flip, video off?).
    X.users(boxIds, names) -> { { id, name }, ... }   names = X.names(BOXNAMES 116 reply) or nil
    X.mapped(ranges, id)   -> the mode range of that USER mode (P.modeRanges row) or nil
    X.freeSlot(raw34)      -> 0-based index of the first empty slot (start step == end step) or nil
    X.payload(slot, id, aux, lo, hi) -> MSP_SET_MODE_RANGE 35 bytes; aux 0 = AUX1, lo / hi in µs (900-2100)
    X.check(slot, id, aux, lo, hi)   -> function(raw34) -> ok, byte  (read-back of that slot)
    X.undo(raw34, slot)    -> the payload that puts the slot back as it was before
  Layout (Betaflight 4.5 and 2026.12): 34 = 20 slots x { permanentId, aux, startStep, endStep },
  step = (µs - 900) / 25; 35 = { slot, permanentId, aux, startStep, endStep }.
]]
local X = {}
local USER = { [40] = "USER1", [41] = "USER2", [42] = "USER3", [43] = "USER4" }

function X.names(b)
  if not b then return nil end
  local t, cur = {}, {}
  for i = 1, #b do
    if b[i] == 59 then t[#t + 1] = table.concat(cur); cur = {}   -- ';'
    else cur[#cur + 1] = string.char(b[i]) end
  end
  if #cur > 0 then t[#t + 1] = table.concat(cur) end
  return t
end

function X.users(ids, names)
  local out = {}
  for k, id in ipairs(ids or {}) do
    if USER[id] then
      local n = names and names[k]
      out[#out + 1] = { id = id, name = (n and n ~= "" and n ~= USER[id]) and n or USER[id], user = USER[id] }
    end
  end
  return out
end

function X.mapped(ranges, id)
  for _, r in ipairs(ranges or {}) do if r.id == id then return r end end
end

local function step(us) return math.floor((math.max(900, math.min(2100, us)) - 900) / 25 + 0.5) end

function X.freeSlot(raw, extra)   -- extra: MODE_RANGES_EXTRA 238 { n, (id, logic, linkedTo) x n }; a linked slot is in use
  if not raw or #raw % 4 ~= 0 then return nil end
  -- free = never used: mode 0 with an empty range. A linked mode also has an empty range but its own mode id
  -- (and a link the 5-byte write would keep), so it is not free.
  for i = 1, #raw, 4 do
    local s = (i - 1) / 4
    local lk = extra and extra[1] and s < extra[1] and extra[2 + 3 * s + 2]
    if raw[i] == 0 and raw[i + 2] == raw[i + 3] and not (lk and lk ~= 0) then return s end
  end
end

-- 7 bytes: + mode logic OR (0) and linked to none (0), so nothing left in the slot changes how it works
function X.payload(slot, id, aux, lo, hi) return { slot, id, aux, step(lo), step(hi), 0, 0 } end

function X.check(slot, id, aux, lo, hi)
  local want = { id, aux, step(lo), step(hi) }
  return function(raw)
    if not raw or #raw < (slot + 1) * 4 then return false, 1 end
    for k = 1, 4 do
      if raw[slot * 4 + k] ~= want[k] then return false, slot * 4 + k end
    end
    return true
  end
end

function X.undo(raw, slot)
  local o = slot * 4
  if not raw or not raw[o + 4] then return nil end
  return { slot, raw[o + 1], raw[o + 2], raw[o + 3], raw[o + 4] }
end

return X
