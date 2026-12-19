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
-- Auctionator scans: refresh everything right after its database changes
---------------------------------------------------------------------------
local pendingUpdate = false
local function OnAuctionatorUpdate()
  if pendingUpdate then return end
  pendingUpdate = true
  ns.After(3, "after a scan", function()
    pendingUpdate = false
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
    ns.After(5, "snapshot", ns.TakeSnapshot)
  end
end)
