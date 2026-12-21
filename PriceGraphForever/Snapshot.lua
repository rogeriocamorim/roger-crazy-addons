local ADDON, ns = ...

-- Keeps this addon's own copy of daily prices for the items it cares about
-- (watched items, recipe products and their reagents), so graphs can go back
-- further than Auctionator's own price history setting. Also remembers what
-- merchants charge for reagents they sell without limit.
local KEEP_DAYS = 90

local function Tracked()
  local links = {}
  local db = ns.DB()
  for _, w in pairs(db.watch or {}) do
    if w.link then links[#links + 1] = w.link end
  end
  for _, r in pairs(db.recipes or {}) do
    if r.link then links[#links + 1] = r.link end
    for _, rg in ipairs(r.reagents or {}) do
      if rg.link then links[#links + 1] = rg.link end
    end
  end
  return links
end

-- Prices differ between the Alliance and Horde auction houses, so the copy
-- is kept per faction: db.snap[faction][key][day] = { low, high, qty }.
local function FactionSnap(create)
  local db = ns.DB()
  if db.snapVersion ~= 2 then return nil end
  db.snap = db.snap or {}
  local f = ns.Faction()
  if create and not db.snap[f] then db.snap[f] = {} end
  return db.snap[f]
end

-- This faction's saved days for an item key (or nil).
function ns.SnapFor(key)
  local snap = FactionSnap(false)
  return snap and snap[key]
end

-- Version 1 kept one flat table; it moves under the faction of the first
-- character to log in after the update.
local function Migrate()
  local db = ns.DB()
  if db.snapVersion == 2 then return end
  local old = db.snap
  db.snap = {}
  db.snapVersion = 2
  if type(old) == "table" and next(old) then
    db.snap[ns.Faction()] = old
  end
end

function ns.TakeSnapshot()
  local snap = FactionSnap(true)
  if not snap then return end
  local today = ns.Today()
  local cutoff = today and (today - KEEP_DAYS)
  local seen = {}
  for _, link in ipairs(Tracked()) do
    local key = ns.KeyFromLink(link)
    if key and not seen[key] then
      seen[key] = true
      local s = snap[key] or {}
      for _, e in ipairs(ns.AuctionatorEntries(key)) do
        local low = e.minSeen or e.maxSeen
        if type(e.rawDay) == "number" and low then
          s[e.rawDay] = { low, math.max(e.maxSeen or low, low), e.available }
        end
      end
      if cutoff then
        for day in pairs(s) do
          if tonumber(day) < cutoff then s[day] = nil end
        end
      end
      if next(s) then snap[key] = s end
    end
  end
end

---------------------------------------------------------------------------
-- Prices per scan: db.scans[faction][key] = { {t, price, qty}, ... }
---------------------------------------------------------------------------
local FULL_HOURS = 48       -- every scan kept this long
local KEEP_SCAN_DAYS = 14   -- then one point per hour, kept this long
local RECENT_DAYS = 3       -- hovered items are recorded this long after
local SAME_SCAN = 120       -- seconds: a second callback for one scan

-- Items you looked at are recorded for a few days.
function ns.NoteViewed(link)
  local key = ns.KeyFromLink(link)
  if not key then return end
  local db = ns.DB()
  db.recent = db.recent or {}
  local now = time()
  local last = db.recent[key]
  if not last or now - last.t > 60 then
    db.recent[key] = { t = now, link = link }
  end
end

local function ScanStore()
  local db = ns.DB()
  db.scans = db.scans or {}
  local f = ns.Faction()
  db.scans[f] = db.scans[f] or {}
  return db.scans[f]
end

-- This faction's scan points for an item key (or nil).
function ns.ScansFor(key)
  local db = ns.DB()
  local s = db.scans and db.scans[ns.Faction()]
  return s and s[key]
end

-- Points older than FULL_HOURS become one per hour; older than 14 days go.
local function Compact(list, now)
  local fullFrom = now - FULL_HOURS * 3600
  local dropBefore = now - KEEP_SCAN_DAYS * 86400
  local out, bucket = {}, nil
  local function Flush()
    if bucket then
      out[#out + 1] = { bucket.t, math.floor(bucket.sum / bucket.n + 0.5), bucket.qty }
      bucket = nil
    end
  end
  for _, p in ipairs(list) do
    local t = p[1]
    if t >= dropBefore then
      if t >= fullFrom then
        Flush()
        out[#out + 1] = p
      else
        local hour = math.floor(t / 3600)
        if bucket and bucket.hour ~= hour then Flush() end
        if not bucket then bucket = { hour = hour, t = hour * 3600 + 1800, sum = 0, n = 0 } end
        bucket.sum = bucket.sum + p[2]
        bucket.n = bucket.n + 1
        bucket.qty = p[3]
      end
    end
  end
  Flush()
  return out
end

-- When in the day an item is cheapest: each scan's price against the average
-- of that item's scans on the same day, grouped in 6 blocks of 4 hours.
-- { blocks = {fraction or nil x6}, counts, cheap, dear, days, ready, any }
local HOUR_BLOCKS, NEED_DAYS, NEED_PER_BLOCK = 6, 5, 2
ns.HOUR_NEED_DAYS = NEED_DAYS
function ns.HourProfile(link)
  local key = link and ns.KeyFromLink(link)
  local list = key and ns.ScansFor(key)
  if not list or #list == 0 then return nil end
  local daySum, dayN = {}, {}
  for _, p in ipairs(list) do
    local d = date("%Y%m%d", p[1])
    daySum[d] = (daySum[d] or 0) + p[2]
    dayN[d] = (dayN[d] or 0) + 1
  end
  local sum, n = {}, {}
  for i = 1, HOUR_BLOCKS do sum[i], n[i] = 0, 0 end
  local days = 0
  for d in pairs(dayN) do days = days + 1 end
  for _, p in ipairs(list) do
    local d = date("%Y%m%d", p[1])
    local avg = daySum[d] / dayN[d]
    -- a day with a single scan says nothing about the time of day
    if dayN[d] > 1 and avg > 0 then
      local i = math.floor(tonumber(date("%H", p[1])) / 4) + 1
      sum[i] = sum[i] + p[2] / avg
      n[i] = n[i] + 1
    end
  end
  local out = { blocks = {}, counts = n, days = days }
  local filled = 0
  for i = 1, HOUR_BLOCKS do
    if n[i] >= NEED_PER_BLOCK then
      out.blocks[i] = sum[i] / n[i] - 1
      filled = filled + 1
      if not out.cheap or out.blocks[i] < out.blocks[out.cheap] then out.cheap = i end
      if not out.dear or out.blocks[i] > out.blocks[out.dear] then out.dear = i end
    end
  end
  out.any = filled > 0
  out.ready = days >= NEED_DAYS and filled >= 2
  return out
end

local function TodayQty(key)
  local today = ns.Today()
  for _, e in ipairs(ns.AuctionatorEntries(key)) do
    if e.rawDay == today then return e.available end
  end
end

function ns.RecordScan()
  local store = ScanStore()
  local db = ns.DB()
  local now = time()
  local links, seen = Tracked(), {}
  db.recent = db.recent or {}
  for key, r in pairs(db.recent) do
    if type(r) ~= "table" or now - (r.t or 0) > RECENT_DAYS * 86400 then
      db.recent[key] = nil
    else
      links[#links + 1] = r.link
    end
  end
  for _, link in ipairs(links) do
    local key = link and ns.KeyFromLink(link)
    if key and not seen[key] then
      seen[key] = true
      local price, age = ns.CurrentPrice(link)
      if price and price > 0 and age == 0 then
        local list = store[key] or {}
        local last = list[#list]
        if not last or now - last[1] >= SAME_SCAN then
          list[#list + 1] = { now, price, TodayQty(key) }
        end
        store[key] = Compact(list, now)
      end
    end
  end
end

---------------------------------------------------------------------------
-- Auctionator scans: refresh everything right after its database changes
---------------------------------------------------------------------------
local pendingUpdate = false
local function OnAuctionatorUpdate()
  if pendingUpdate then return end
  pendingUpdate = true
  ns.After(3, "after a scan", function()
    pendingUpdate = false
    ns.RecordScan()
    ns.ClearHistoryCache()
    ns.TakeSnapshot()
    if ns.RefreshWatchlist then ns.RefreshWatchlist() end
    if ns.RefreshHistory then ns.RefreshHistory() end
  end)
end

local dbUpdateHooked = false
local function HookAuctionator()
  local api = rawget(_G, "Auctionator") and Auctionator.API and Auctionator.API.v1
  if api and api.RegisterForDBUpdate then
    dbUpdateHooked = pcall(api.RegisterForDBUpdate, "PriceGraphForever", OnAuctionatorUpdate)
  end
end

---------------------------------------------------------------------------
-- Merchant prices (unlimited stock only)
---------------------------------------------------------------------------
function ns.VendorBuyPrice(link)
  local key = link and ns.KeyFromLink(link)
  local v = key and ns.DB().vendorBuy
  return v and v[key]
end

-- One merchant slot: price, stack size, numAvailable (-1 = unlimited), extended cost.
-- Newer clients only have C_MerchantFrame.GetItemInfo, which returns a table.
local function MerchantItem(i)
  local M = rawget(_G, "C_MerchantFrame")
  if M and M.GetItemInfo then
    local ok, info = pcall(M.GetItemInfo, i)
    if ok and type(info) == "table" then
      return info.price, info.stackCount, info.numAvailable, info.hasExtendedCost or (info.currencyID ~= nil)
    end
    return nil
  end
  local old = rawget(_G, "GetMerchantItemInfo")
  if old then
    local ok, _, _, price, quantity, numAvailable, _, _, extendedCost = pcall(old, i)
    if ok then return price, quantity, numAvailable, extendedCost end
  end
end

local function NumMerchantItems()
  local M = rawget(_G, "C_MerchantFrame")
  local fn = (M and M.GetNumItems) or rawget(_G, "GetMerchantNumItems")
  local ok, n = pcall(fn or function() return 0 end)
  return ok and tonumber(n) or 0
end

local function RecordMerchant()
  local n = NumMerchantItems()
  if n == 0 then return end
  local db = ns.DB()
  db.vendorBuy = db.vendorBuy or {}
  for i = 1, n do
    local price, quantity, numAvailable, extendedCost = MerchantItem(i)
    local ok, link = pcall(GetMerchantItemLink, i)
    if ok and link and price and price > 0 and not extendedCost and numAvailable == -1 then
      local key = ns.KeyFromLink(link)
      if key then
        db.vendorBuy[key] = price / math.max(1, quantity or 1)
      end
    end
  end
end

ns.On("PLAYER_LOGIN", function()
  Migrate()
  HookAuctionator()
  ns.After(10, "snapshot", ns.TakeSnapshot)
end)
ns.On("MERCHANT_SHOW", function()
  ns.After(0.5, "merchant prices", RecordMerchant)
end)
-- Fallback when Auctionator cannot tell us about its scans
ns.On("AUCTION_HOUSE_CLOSED", function()
  if not dbUpdateHooked then
    ns.After(5, "snapshot", function()
      ns.RecordScan()
      ns.ClearHistoryCache()
      ns.TakeSnapshot()
    end)
  end
end)
