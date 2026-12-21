local ADDON, ns = ...

local C, W = ns.C, ns.W
local WIDTH, HEIGHT = 780, 484
local SIDE_W, CONTENT_W = 160, 276

local frame, preview, previewSource

local function UpdatePreview()
  if not (frame and frame:IsShown()) then return end
  local hist = ns.lastLink and ns.GetHistory(ns.lastLink)
  if hist then
    local name = ns.lastLink:match("%[(.-)%]") or "last item"
    previewSource:SetText("Showing: " .. name)
  else
    hist = ns.SampleHistory(ns.Get("days"))
    previewSource:SetText("Showing sample prices. Hover an item you scanned to preview it.")
  end
  preview:SetData(hist, ns.lastLink)
end

-- Stack cards top to bottom inside a page.
local function Stack(page, cards)
  local y = 0
  for _, card in ipairs(cards) do
    card:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
    card:SetPoint("RIGHT", page, "RIGHT")
    y = y - card:GetHeight() - 12
  end
end

local function BuildPages(content)
  local pages = {}

  -- General
  local p = CreateFrame("Frame", nil, content)
  p:SetAllPoints()
  local c1 = W.Card(p, "Tooltip graph")
  c1:Add(W.Toggle(c1, "Show the graph", "enabled", "In item tooltips, from your Auctionator scans"), 40)
  c1:Add(W.Segmented(c1, "When", "show", { { "always", "Always" }, { "shift", "Hold Shift" }, { "alt", "Hold Alt" } }), 50)
  c1:Add(W.Segmented(c1, "Where in the tooltip", "position", { { "bottom", "Bottom" }, { "afterPrice", "Near the top" } }), 50)
  c1:Add(W.Note(c1, "\"Near the top\" is best effort: other add-ons may still add lines above it. Takes effect on the next tooltip."), 28)
  local c2 = W.Card(p, "Look")
  c2:Add(W.Segmented(c2, "Line colour", "lineColor", { { "cyan", "Cyan" }, { "gold", "Gold" } }), 50)
  c2:Add(W.Toggle(c2, "Hide Auctionator's graph", "hideAuctionatorGraph", "Its small graph under item tooltips"), 40)
  Stack(p, { c1, c2 })
  pages.general = p

  -- History
  p = CreateFrame("Frame", nil, content)
  p:SetAllPoints()
  local h1 = W.Card(p, "History")
  h1:Add(W.Segmented(h1, "Days shown", "days", { { 3, "3" }, { 7, "7" }, { 14, "14" }, { 30, "30" } }), 50)
  h1:Add(W.Segmented(h1, "Days with data needed", "minDays", { { 2, "2" }, { 3, "3" }, { 4, "4" }, { 5, "5" } }), 50)
  h1:Add(W.Note(h1, "Auctionator only keeps as many days as its own \"price history\" setting allows, so long ranges show what it kept."), 28)
  local h2 = W.Card(p, "Price history window")
  h2:Add(W.Toggle(h2, "Alt+click opens it", "altClick", "Alt+click an item, or type /pgf item <item>"), 40)
  local openRow = CreateFrame("Frame", nil, h2)
  local open = W.Button(openRow, "Open for last item", function()
    if ns.lastLink then ns.ShowHistory(ns.lastLink) end
  end, 170)
  open:SetPoint("LEFT")
  h2:Add(openRow, 30)
  h2:Add(W.Note(h2, "Its 24h and 48h ranges show each scan: prices are saved after every Auctionator scan for watched, crafted and recently viewed items, for 14 days."), 44)
  Stack(p, { h1, h2 })
  pages.history = p

  -- Graph
  p = CreateFrame("Frame", nil, content)
  p:SetAllPoints()
  local g1 = W.Card(p, "Drawn on the graph")
  g1:Add(W.Toggle(g1, "Price line", "drawLine"), 26)
  g1:Add(W.Toggle(g1, "Area under the line", "drawFill"), 26)
  g1:Add(W.Toggle(g1, "Dots on scanned days", "drawDots"), 26)
  g1:Add(W.Toggle(g1, "Average line", "drawAvg"), 26)
  g1:Add(W.Toggle(g1, "Grid", "drawGrid"), 26)
  g1:Add(W.Toggle(g1, "Low to high band", "drawBand"), 26)
  g1:Add(W.Toggle(g1, "Listed quantity bars", "drawQty"), 26)
  Stack(p, { g1 })
  pages.graph = p

  -- Footer
  p = CreateFrame("Frame", nil, content)
  p:SetAllPoints()
  local f1 = W.Card(p, "Footer")
  f1:Add(W.Toggle(f1, "Average, min and max", "footerStats"), 26)
  f1:Add(W.Toggle(f1, "Current price, trend and listed", "footerCurrent"), 26)
  local f2 = W.Card(p, "Reset")
  local resetRow = CreateFrame("Frame", nil, f2)
  local reset = W.Button(resetRow, "Reset to defaults", function() ns.ResetSettings() end, 160)
  reset:SetPoint("LEFT")
  f2:Add(resetRow, 30)
  Stack(p, { f1, f2 })
  pages.footer = p

  -- Watchlist
  p = CreateFrame("Frame", nil, content)
  p:SetAllPoints()
  local w1 = W.Card(p, "Watchlist")
  w1:Add(W.Toggle(w1, "Mark watched items", "watchMark", "Says \"Watched\" on their tooltip graph"), 40)
  local wRow = CreateFrame("Frame", nil, w1)
  local wOpen = W.Button(wRow, "Open watchlist", function() ns.ToggleWatchlist() end, 160)
  wOpen:SetPoint("LEFT")
  w1:Add(wRow, 30)
  w1:Add(W.Note(w1, "Watch an item from its price history window (Alt+click it) or with /pgf watch <item>. Click a row to open its history, right-click to stop watching."), 44)
  Stack(p, { w1 })
  pages.watchlist = p

  -- Deals
  p = CreateFrame("Frame", nil, content)
  p:SetAllPoints()
  local d1 = W.Card(p, "Compared with the 7-day average")
  d1:Add(W.Segmented(d1, "Deal when below by", "dealPct", { { 10, "10%" }, { 20, "20%" }, { 30, "30%" }, { 40, "40%" } }), 50)
  d1:Add(W.Segmented(d1, "Good to sell when above by", "highPct", { { 10, "10%" }, { 20, "20%" }, { 30, "30%" }, { 40, "40%" } }), 50)
  local d2 = W.Card(p, "Show deals")
  d2:Add(W.Toggle(d2, "Tag on the tooltip graph", "dealTag"), 26)
  d2:Add(W.Toggle(d2, "Highlight auction house listings", "dealBrowse"), 26)
  d2:Add(W.Toggle(d2, "Chat alert while browsing", "dealAlert"), 26)
  d2:Add(W.Toggle(d2, "Play a sound with the alert", "dealSound"), 26)
  d2:Add(W.Segmented(d2, "Alert for", "alertScope", { { "watched", "Watched items" }, { "all", "All items" } }), 50)
  Stack(p, { d1, d2 })
  pages.deals = p

  -- Crafting
  p = CreateFrame("Frame", nil, content)
  p:SetAllPoints()
  local k1 = W.Card(p, "Crafted items")
  k1:Add(W.Toggle(k1, "Craft cost and profit", "footerCraft", "A line under the tooltip graph"), 40)
  k1:Add(W.Toggle(k1, "Margin graph in the tooltip", "marginTooltip", "Small cost vs price graph"), 40)
  local kRow = CreateFrame("Frame", nil, k1)
  local kOpen = W.Button(kRow, "What to craft", function() ns.ShowCrafts() end, 160)
  kOpen:SetPoint("LEFT")
  k1:Add(kRow, 30)
  k1:Add(W.Note(k1, "Recipes are read when you open a profession window. Profit is the auction price minus 5% auction cut minus reagent cost (cheaper of auction and merchant)."), 58)
  Stack(p, { k1 })
  pages.crafting = p

  return pages
end

local function Build()
  frame = W.Window("PriceGraphForeverOptions", WIDTH, HEIGHT, "PriceGraphForever", "Settings")

  local pos = ns.DB().windowPos
  if pos then
    frame:ClearAllPoints()
    frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  end
  function frame:OnMoved()
    local p, _, rp, x, y = self:GetPoint()
    ns.DB().windowPos = { p, rp, x, y }
  end

  -- Sidebar
  local side = CreateFrame("Frame", nil, frame)
  side:SetPoint("TOPLEFT", 0, -45)
  side:SetPoint("BOTTOMLEFT")
  side:SetWidth(SIDE_W)
  local div = side:CreateTexture(nil, "ARTWORK")
  div:SetTexture(W.WHITE)
  div:SetWidth(1)
  div:SetPoint("TOPRIGHT")
  div:SetPoint("BOTTOMRIGHT")
  ns.SetColor(div, C.divider)

  local hint = ns.Text(side, "regular", 11, C.textMuted)
  hint:SetPoint("BOTTOMLEFT", 16, 14)
  hint:SetText("/pgf help for commands")

  -- Pages
  local content = CreateFrame("Frame", nil, frame)
  content:SetPoint("TOPLEFT", side, "TOPRIGHT", 16, -16)
  content:SetPoint("BOTTOM", 0, 16)
  content:SetWidth(CONTENT_W)
  local pages = BuildPages(content)

  local nav = W.Nav(side, {
    { "general", "General" },
    { "history", "History" },
    { "graph", "Graph" },
    { "footer", "Footer" },
    { "watchlist", "Watchlist" },
    { "deals", "Deals" },
    { "crafting", "Crafting" },
  }, function(key)
    for k, page in pairs(pages) do
      page:SetShown(k == key)
    end
  end)

  -- Preview column
  local col = CreateFrame("Frame", nil, frame)
  col:SetPoint("TOPLEFT", content, "TOPRIGHT", 16, 0)
  col:SetPoint("BOTTOMRIGHT", -16, 16)
  local label = ns.Text(col, "semibold", 11, C.textMuted)
  label:SetPoint("TOPLEFT", 0, 0)
  label:SetText("PREVIEW")

  preview = ns.CreateBlock(col)
  preview.isPreview = true
  preview:SetPoint("TOPLEFT", 0, -20)
  preview:SetPoint("RIGHT")
  preview:SetHeight(172)

  previewSource = ns.Text(col, "regular", 11, C.textMuted)
  previewSource:SetPoint("TOPLEFT", preview, "BOTTOMLEFT", 0, -10)
  previewSource:SetPoint("RIGHT", col, "RIGHT")
  previewSource:SetWordWrap(true)

  frame:SetScript("OnShow", UpdatePreview)
  nav:Select("general")
end

ns.OnSettingChanged(function() UpdatePreview() end)
ns.OnLastItem = UpdatePreview

function ns.ToggleOptions()
  if not frame then Build() end
  frame:SetShown(not frame:IsShown())
end

---------------------------------------------------------------------------
-- The game's add-on menu (by the minimap); named in the TOC
---------------------------------------------------------------------------
function PriceGraphForever_OnAddonCompartmentClick(_, button)
  ns.SafeCall("add-on menu", function()
    if IsShiftKeyDown() then
      ns.ShowCrafts()
    elseif button == "RightButton" then
      ns.ToggleWatchlist()
    else
      ns.ToggleOptions()
    end
  end)
end

function PriceGraphForever_OnAddonCompartmentEnter(_, menuButton)
  GameTooltip:SetOwner(menuButton or UIParent, "ANCHOR_LEFT")
  GameTooltip:AddLine("PriceGraphForever", C.accent[1], C.accent[2], C.accent[3])
  GameTooltip:AddLine("Click: settings", 1, 1, 1)
  GameTooltip:AddLine("Right-click: watchlist", 1, 1, 1)
  GameTooltip:AddLine("Shift+click: what to craft", 1, 1, 1)
  GameTooltip:Show()
end

function PriceGraphForever_OnAddonCompartmentLeave()
  GameTooltip:Hide()
end

---------------------------------------------------------------------------
-- Entry in Esc > Options > AddOns
---------------------------------------------------------------------------
ns.On("PLAYER_LOGIN", function()
  local panel = CreateFrame("Frame")
  panel.name = "PriceGraphForever"
  local title = ns.Text(panel, "semibold", 16, C.text)
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("PriceGraphForever")
  local open = W.Button(panel, "Open settings", function()
    if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
    if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then HideUIPanel(InterfaceOptionsFrame) end
    if not frame or not frame:IsShown() then ns.ToggleOptions() end
  end, 160)
  open:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -14)

  if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
    Settings.RegisterAddOnCategory(category)
  elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(panel)
  end
end)
