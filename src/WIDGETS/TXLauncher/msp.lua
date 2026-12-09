--[[
  TXLauncher · MSP over CRSF (Betaflight through the ELRS link)
  Betaflight's MSP-over-CRSF protocol:
  MSP v1, requests in 0x7A frames (writes 0x7C), replies in chunked 0x7B frames.
  One request in flight. The caller decides when asking is allowed (disarmed, telemetry up).

  Use:  local msp = loadScript(DIR .. "msp.lua")()(push, pop)
        msp.request(cmd, payload, function(buf, err) ... end)
        msp.tick(nowMs, allowed)     -- every widget refresh / background
]]
local REQ, WRITE, RESP = 0x7A, 0x7C, 0x7B
local ADDR_FC, ADDR_RADIO = 0xC8, 0xEA
local CHUNK = 8            -- MSP bytes per request frame after the status byte (as the BF scripts)
local TIMEOUT, TRIES = 1500, 3

return function(push, pop)
  local seq, rseq = 0, 0
  local rx = { started = false }
  local q, cur = {}, nil     -- queue of {cmd, payload, cb, write}; cur = the one in flight
  local tx, txi, txCrc, txType = {}, 1, 0, REQ

  -- send the next frame of the current request; true while more frames remain
  local function sendFrame()
    if not push() then return true end
    local f = { ADDR_FC, ADDR_RADIO, seq + 0x20 + (txi == 1 and 0x10 or 0) }
    seq = (seq + 1) % 16
    while #f - 3 < CHUNK and txi <= #tx do
      f[#f + 1] = tx[txi]
      txCrc = bit32.bxor(txCrc, tx[txi])
      txi = txi + 1
    end
    local more = txi <= #tx
    if not more and #f - 3 < CHUNK then f[#f + 1] = txCrc end
    push(txType, f)
    if not more and #f - 3 == CHUNK then return true end   -- CRC goes in one more frame
    return more
  end

  local function start(r, now)
    tx = { #r.payload, r.cmd % 256 }
    for i = 1, #r.payload do tx[i + 2] = r.payload[i] % 256 end
    txi, txCrc, txType = 1, 0, r.write and WRITE or REQ
    r.sentAt, r.sending = now, true
    rx.started = false
    cur = r
  end

  -- one reply frame (CRSF payload after the frame type); true when a reply is complete
  local function chunk(d)
    local st = d[3] or 0
    local i, s = 4, st % 16
    if bit32.band(st, 0x10) ~= 0 then
      rx.err = bit32.band(st, 0x80) ~= 0
      rx.size, rx.buf, rx.cmd = d[4] or 0, {}, cur and cur.cmd
      i = 5
      if bit32.band(st, 0x60) == 0x20 then rx.cmd, i = d[5], 6 end
      rx.started = true
    elseif not rx.started or (rseq + 1) % 16 ~= s then
      rx.started = false
      return false
    end
    while i <= #d and #rx.buf < rx.size do
      rx.buf[#rx.buf + 1] = d[i]
      i = i + 1
    end
    rseq = s
    if #rx.buf < rx.size then return false end
    rx.started = false   -- CRSF frames carry their own CRC8; the MSP CRC is not checked
    return true
  end

  local M = {}

  function M.request(cmd, payload, cb, write)
    q[#q + 1] = { cmd = cmd, payload = payload or {}, cb = cb, write = write, tries = 0 }
  end

  function M.busy() return cur ~= nil or #q > 0 end

  -- drop everything waiting (arming, link loss); callbacks get err = "cancelled"
  function M.cancel()
    local all = q
    if cur then table.insert(all, 1, cur) end
    q, cur = {}, nil
    for _, r in ipairs(all) do r.cb(nil, "cancelled") end
  end

  function M.tick(now, allowed)
    for _ = 1, 10 do                                   -- bounded: never stall a refresh
      local t, d = pop()
      if not t then break end
      if t == RESP and d[1] == ADDR_RADIO and d[2] == ADDR_FC and cur and not cur.sending and chunk(d)
        and rx.cmd == cur.cmd then
        local r = cur
        cur = nil
        r.cb(rx.buf, rx.err and "error" or nil)
      end
    end
    if cur and cur.sending then
      cur.sending = sendFrame()
    elseif cur and now - cur.sentAt > TIMEOUT then
      cur.tries = cur.tries + 1
      if cur.tries >= TRIES or not allowed then
        local r = cur
        cur = nil
        r.cb(nil, "timeout")
      else
        start(cur, now)
      end
    end
    if not cur and allowed and #q > 0 then
      start(table.remove(q, 1), now)
      cur.sending = sendFrame()
    end
  end

  return M
end
