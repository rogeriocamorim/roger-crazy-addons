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
-- Auction house browse list (the default Blizzard browse tab)
---------------------------------------------------------------------------
local cache = {}      -- itemID -> history (7 days) for this auction house visit
local alerted = {}    -- itemID -> true once alerted this visit

local function History7(link, id)
  local h = cache[id]
  if h == nil then
    h = ns.GetHistory(link, 7, 2) or false
    cache[id] = h
  end
  return h or nil
end

local function Decorate(button)
  if button.pgfTint then return end
  button.pgfTint = W.Fill(button, C.success, "BACKGROUND", 1)
  button.pgfTint:Hide()
  local icon = _G[button:GetName() .. "Item"] or button
  local tag = button:CreateFontString(nil, "OVERLAY")
  tag:SetFontObject(ns.Font("semibold", 10))
  tag:SetShadowOffset(1, -1)
  tag:SetPoint("TOPLEFT", icon, "TOPLEFT", 1, -1)
  button.pgfTag = tag
end

local function Alert(link, unit, diff)
  print(string.format("|cffffd100PriceGraphForever|r: %s on the auction house for %s (%s%d%% vs 7-day average)",
    link, ns.Money(unit), ns.Hex(C.success), math.floor(diff * 100 + 0.5)) .. "|r")
  if ns.Get("dealSound") then
    PlaySound(SOUNDKIT and SOUNDKIT.MAP_PING or 3175)
  end
end

local function UpdateBrowse()
  if not ns.Get("dealBrowse") and not ns.Get("dealAlert") then return end
  local offset = (BrowseScrollFrame and FauxScrollFrame_GetOffset) and FauxScrollFrame_GetOffset(BrowseScrollFrame) or 0
  local perPage = NUM_BROWSE_TO_DISPLAY or 8
  for i = 1, perPage do
    local button = _G["BrowseButton" .. i]
    if button then
      Decorate(button)
      button.pgfTint:Hide()
      button.pgfTag:SetText("")
      local index = offset + i
      local link = button:IsShown() and GetAuctionItemLink("list", index)
      if link then
        local count = select(3, GetAuctionItemInfo("list", index)) or 1
        local buyout = select(10, GetAuctionItemInfo("list", index)) or 0
        local id = link:match("item:(%d+)")
        local hist = id and buyout > 0 and History7(link, id)
        if hist then
          local unit = buyout / math.max(1, count)
          local kind, diff = ns.DealKind(unit, hist.avg)
          if kind and ns.Get("dealBrowse") then
            local pct = math.floor(math.abs(diff) * 100 + 0.5)
            local c = kind == "deal" and C.success or C.warning
            ns.SetColor(button.pgfTint, c, 0.14)
            button.pgfTint:Show()
            button.pgfTag:SetText(ns.Hex(c) .. (kind == "deal" and "-" or "+") .. pct .. "%|r")
          end
          if kind == "deal" and ns.Get("dealAlert") and not alerted[id]
            and (ns.Get("alertScope") == "all" or (ns.IsWatched and ns.IsWatched(link))) then
            alerted[id] = true
            Alert(link, unit, diff)
          end
        end
      end
    end
  end
end

local hooked = false
local function HookBrowse()
  if hooked or type(AuctionFrameBrowse_Update) ~= "function" then return end
  hooked = true
  hooksecurefunc("AuctionFrameBrowse_Update", UpdateBrowse)
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("AUCTION_HOUSE_SHOW")
events:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" and name == "Blizzard_AuctionUI" then
    HookBrowse()
  elseif event == "AUCTION_HOUSE_SHOW" then
    wipe(cache)
    wipe(alerted)
    HookBrowse()
  end
end)
HookBrowse()

-- Settings changes redraw the list at once.
ns.OnSettingChanged(function()
  wipe(cache)
  if hooked and AuctionFrame and AuctionFrame:IsShown() then
    UpdateBrowse()
  end
end)
