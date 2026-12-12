--[[
  QuadDeck · MSP over CRSF (Betaflight through the ELRS link)
  Betaflight's MSP-over-CRSF protocol:
  MSP v1, requests in 0x7A frames (writes 0x7C), replies in chunked 0x7B frames.
  One request in flight. The caller decides when asking is allowed (disarmed, telemetry up).

  Use:  local msp = loadScript(DIR .. "msp.lua")()(push, pop)
        msp.request(cmd, payload, function(buf, err) ... end)
        msp.tick(nowMs, allowed)     -- every widget refresh / background
        msp.setUid(uid)              -- a new craft drops every question asked of the old one
  After a timeout, replies to that command are ignored for QUIET ms (a late answer to an earlier, maybe
  different, question must not be taken for the new one); a read is asked again after that, a write never.
  A question unanswered for WATCHDOG ms clears the whole queue (err "noreply").
  Nothing waits while asking is not allowed (link down, armed): the queue is dropped, so a question can never go to
  the next quad that links. A question asked for one quad (uid) is never sent to another.
  Writes (safety rule 1): msp.writeGate() -> nil, or why not ("Armed", "ARM switch on", ...), asked before every
  frame of a write; a refused write ends with err "refused" and msp.why, and its last frame is never sent.
]]
local REQ, WRITE, RESP = 0x7A, 0x7C, 0x7B
local ADDR_FC, ADDR_RADIO = 0xC8, 0xEA
local CHUNK = 7            -- MSP bytes per request frame after the status byte (BF scripts: 8 with the status)
local TIMEOUT, TRIES, QUIET, WATCHDOG = 1500, 3, 1000, 5000

return function(push, pop)
  local seq, rseq = 0, 0
  local rx = { started = false }
  local q, cur = {}, nil     -- queue of {cmd, payload, cb, write}; cur = the one in flight
  local quiet, uid = {}, nil -- cmd -> ignore its replies until this time
  local tx, txi, txCrc, txType = {}, 1, 0, REQ
  local M = {}

  -- send the next frame of the current request; true while more frames remain
  local function sendFrame()
    if not push() then return true end
    if txType == WRITE and M.writeGate then                -- every frame of a write: still safe to send?
      local why = M.writeGate()
      if why then M.why = why; return "refused" end
    end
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
    r.sentAt, r.sending, r.resendAt = now, true, nil
    r.firstAt = r.firstAt or now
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
      if rx.size == 0xFF and i == 6 and d[7] then rx.size, i = d[6] + d[7] * 256, 8 end   -- 255+ bytes: size follows (msp_shared.c)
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

  function M.request(cmd, payload, cb, write)
    q[#q + 1] = { cmd = cmd, payload = payload or {}, cb = cb, write = write, tries = 0, uid = uid }
  end

  function M.busy() return cur ~= nil or #q > 0 end

  -- drop everything waiting (arming, link loss, new craft); callbacks get err = why or "cancelled"
  function M.cancel(why)
    local all = q
    if cur then table.insert(all, 1, cur) end
    q, cur = {}, nil
    for _, r in ipairs(all) do r.cb(nil, why or "cancelled") end
  end

  function M.setUid(u)                               -- nil -> uid while identifying is not a change
    if u ~= uid then
      local old = uid
      uid = u
      if old and u then M.cancel() end               -- another craft; uid -> nil is a reconnect (state starts over)
    end
  end

  function M.tick(now, allowed)
    -- the CRSF queue is shared with every Lua script (ELRS, Betaflight TX Lua): read it only while waiting
    for _ = 1, (cur or #q > 0 or (M.waiting and M.waiting())) and 10 or 0 do   -- bounded: never stall a refresh
      local t, d = pop()
      if not t then break end
      if t == RESP and d[1] == ADDR_RADIO and d[2] == ADDR_FC and cur and not cur.sending and not cur.resendAt
        and chunk(d) and rx.cmd == cur.cmd and now >= (quiet[rx.cmd] or 0) then
        local r = cur
        cur = nil
        r.cb(rx.buf, rx.err and "error" or nil)
      end
    end
    if cur and now - cur.firstAt > WATCHDOG then
      M.cancel("noreply")
    elseif cur and cur.sending then
      cur.sending = sendFrame()
      if cur.sending == "refused" then local r = cur; cur = nil; r.cb(nil, "refused")
      elseif not cur.sending then cur.sentAt = now end        -- the reply timeout counts from the last frame
    elseif cur and cur.resendAt then
      if not allowed then
        local r = cur
        cur = nil
        r.cb(nil, "timeout")
      elseif now >= cur.resendAt then
        start(cur, now)
        cur.sending = sendFrame()
      end
    elseif cur and now - cur.sentAt > TIMEOUT then
      cur.tries = cur.tries + 1
      quiet[cur.cmd] = now + QUIET
      if cur.write or cur.tries >= TRIES or not allowed then   -- a write is never sent twice
        local r = cur
        cur = nil
        r.cb(nil, "timeout")
      else
        cur.resendAt = now + QUIET
      end
    end
    if not allowed and #q > 0 then                   -- nothing waits for the next link (or quad)
      local all = q
      q = {}
      for _, r in ipairs(all) do r.cb(nil, "cancelled") end
    end
    if not cur and allowed and #q > 0 and now >= (quiet[q[1].cmd] or 0) then
      local r = table.remove(q, 1)
      if r.uid and uid and r.uid ~= uid then r.cb(nil, "cancelled")   -- asked for another quad
      else
        start(r, now)
        cur.sending = sendFrame()
        if cur.sending == "refused" then cur = nil; r.cb(nil, "refused") end
      end
    end
  end

  return M
end
