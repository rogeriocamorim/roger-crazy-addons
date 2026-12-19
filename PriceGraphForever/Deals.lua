local ADDON, ns = ...

-- Deal detection: a price compared with the item's 7-day average.
local C, W = ns.C, ns.W

-- "deal", "high" or nil, and the difference as a fraction (-0.27 = 27% below).
function ns.DealKind(price, avg)
  if not (price and avg and avg > 0) then return nil end
  local diff = (price - avg) / avg
  if diff <= -ns.Get("dealPct") / 100 then
    return "deal", diff
  elseif diff >= ns.Get("highPct") / 100 then
    return "high", diff
  end
  return nil, diff
end

-- Coloured "Deal -27%" / "High +24%" text, or nil.
function ns.DealTag(price, avg)
  local kind, diff = ns.DealKind(price, avg)
  if not kind then return nil end
  local pct = math.floor(math.abs(diff) * 100 + 0.5)
  if kind == "deal" then
    return ns.Hex(C.success) .. "Deal -" .. pct .. "%|r"
  end
  return ns.Hex(C.warning) .. "High +" .. pct .. "%|r"
end

---------------------------------------------------------------------------
-- The auction house (WoW Forever uses the retail auction house:
-- C_AuctionHouse and AuctionHouseFrame)
---------------------------------------------------------------------------
local cache = {}      -- itemID -> 7-day history (or false) for this visit
local alerted = {}    -- itemID -> true once alerted this visit

local function History7(id)
  local h = cache[id]
  if h == nil then
    h = ns.GetHistory(ns.LinkForID(id), 7, 2) or false
    cache[id] = h
  end
  return h or nil
end

local function Alert(link, unit, diff)
  print(string.format("|cffffd100PriceGraphForever|r: %s on the auction house for %s (%s%d%% vs 7-day average|r)",
    link, ns.Money(unit), ns.Hex(C.success), math.floor(diff * 100 + 0.5)))
  if ns.Get("dealSound") then
    PlaySound(SOUNDKIT and SOUNDKIT.MAP_PING or 3175)
  end
end

-- A price seen on the auction house for an item: alert once per visit if it is a deal.
local function Check(id, unit, link)
  if not (id and unit and unit > 0) or ns.IsSecret(unit) then return end
  if not ns.Get("dealAlert") or alerted[id] then return end
  local hist = History7(id)
  if not hist then return end
  local kind, diff = ns.DealKind(unit, hist.avg)
  if kind ~= "deal" then return end
  link = link or ns.LinkForID(id)
  if ns.Get("alertScope") == "all" or (ns.IsWatched and ns.IsWatched(link)) then
    alerted[id] = true
    Alert(link, unit, diff)
  end
end

local function AH() return rawget(_G, "C_AuctionHouse") end

-- Browse results: one row per item, with its lowest price (per unit for commodities).
local function OnBrowse()
  local api = AH()
  if not (api and api.GetBrowseResults) then return end
  local ok, results = pcall(api.GetBrowseResults)
  if not ok or type(results) ~= "table" then return end
  for _, r in ipairs(results) do
    local id = r.itemKey and r.itemKey.itemID
    Check(id, r.minPrice)
  end
end

-- A commodity's price list (cheapest first)
local function OnCommodity(_, itemID)
  local api = AH()
  if not (itemID and api and api.GetCommoditySearchResultInfo) then return end
  local ok, info = pcall(api.GetCommoditySearchResultInfo, itemID, 1)
  if ok and type(info) == "table" then
    Check(itemID, info.unitPrice)
  end
end

-- An item's auctions (cheapest buyout first)
local function OnItemSearch(_, itemKey)
  local api = AH()
  if not (itemKey and itemKey.itemID and api and api.GetItemSearchResultInfo) then return end
  local ok, info = pcall(api.GetItemSearchResultInfo, itemKey, 1)
  if ok and type(info) == "table" and info.buyoutAmount then
    Check(itemKey.itemID, info.buyoutAmount / math.max(1, info.quantity or 1), info.itemLink)
  end
end

---------------------------------------------------------------------------
-- Browse list rows: tint and a % tag (best effort; skipped if the frames differ)
---------------------------------------------------------------------------
local function DecorateRow(row, data)
  if not row.pgfTint then
    row.pgfTint = W.Fill(row, C.success, "BACKGROUND", 2)
    row.pgfTag = row:CreateFontString(nil, "OVERLAY")
    row.pgfTag:SetFontObject(ns.Font("semibold", 10))
    row.pgfTag:SetShadowOffset(1, -1)
    row.pgfTag:SetPoint("RIGHT", row, "RIGHT", -6, 0)
  end
  row.pgfTint:Hide()
  row.pgfTag:SetText("")
  if not ns.Get("dealBrowse") or type(data) ~= "table" then return end
  local id = data.itemKey and data.itemKey.itemID
  local price = data.minPrice
  if not (id and price) or ns.IsSecret(price) then return end
  local hist = History7(id)
  local kind, diff = ns.DealKind(price, hist and hist.avg)
  if not kind then return end
  local c = kind == "deal" and C.success or C.warning
  ns.SetColor(row.pgfTint, c, 0.14)
  row.pgfTint:Show()
  row.pgfTag:SetText(ns.Hex(c) .. (kind == "deal" and "-" or "+") .. math.floor(math.abs(diff) * 100 + 0.5) .. "%|r")
end

local scrollBox
local function HookRows()
  if scrollBox then return end
  local f = rawget(_G, "AuctionHouseFrame")
  local box = f and f.BrowseResultsFrame and f.BrowseResultsFrame.ItemList and f.BrowseResultsFrame.ItemList.ScrollBox
  local util = rawget(_G, "ScrollUtil")
  if not (box and util and util.AddInitializedFrameCallback) then return end
  -- Registered callbacks get the owner first; rows already shown do not.
  local function OnRow(a, b, c)
    local row, data = a, b
    if a == ns then row, data = b, c end
    if type(row) == "table" and row.CreateTexture then
      ns.SafeCall("auction house row", DecorateRow, row, data)
    end
  end
  -- No pass over existing rows: the list may not be set up yet. Marked hooked
  -- only when registering worked, so a failure is tried again next visit.
  if pcall(util.AddInitializedFrameCallback, box, OnRow, ns, false) then
    scrollBox = box
  end
end

local function RedrawRows()
  if scrollBox and scrollBox.ForEachFrame then
    pcall(scrollBox.ForEachFrame, scrollBox, function(row)
      local data = row.GetElementData and row:GetElementData()
      DecorateRow(row, data)
    end)
  end
end

ns.On("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", OnBrowse)
ns.On("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", OnBrowse)
ns.On("COMMODITY_SEARCH_RESULTS_UPDATED", OnCommodity)
ns.On("ITEM_SEARCH_RESULTS_UPDATED", OnItemSearch)
ns.On("AUCTION_HOUSE_SHOW", function()
  wipe(cache)
  wipe(alerted)
  HookRows()
end)

-- Settings changes redraw the rows at once.
ns.OnSettingChanged(function()
  wipe(cache)
  ns.SafeCall("auction house rows", RedrawRows)
end)
