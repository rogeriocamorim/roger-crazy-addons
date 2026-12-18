local ADDON, ns = ...

-- A large, resizable price history window for one item.
local C, W = ns.C, ns.W

local frame, header, plotCard, plot, overlay, empty, stats
local cross, hiRing, hiDot
local current, hoverDay

local function Refresh()
  if not (frame and frame:IsShown() and current) then return end
  local link = current
  local hist = ns.GetHistory(link, ns.Get("historyRange"), 2)

  -- Header: icon, coloured name, current price and age
  local itemID = tonumber(link:match("item:(%d+)"))
  local icon = itemID and GetItemIcon and GetItemIcon(itemID)
  if not icon and itemID and C_Item and C_Item.GetItemIconByID then
    icon = C_Item.GetItemIconByID(itemID)
  end
  header.icon:SetTexture(icon or 134400)
  local name = link:match("%[(.-)%]")
  local color = link:match("^(|c%x+)")
  if not name then
    local id = link:match("item:(%d+)")
    name = GetItemInfo(tonumber(id) or 0) or ("Item " .. (id or "?"))
  end
  header.name:SetText((color or ns.Hex(C.text)) .. name .. "|r")
  header.watch:Refresh()

  local price, age = ns.CurrentPrice(link)
  local parts = {}
  if price then parts[#parts + 1] = "Auction: " .. ns.Money(price) end
  if age then
    parts[#parts + 1] = (age == 0 and "scanned today") or (age == 1 and "scanned yesterday") or ("scanned " .. age .. " days ago")
  end
  if hist then parts[#parts + 1] = #hist.points .. " days with data" end
  header.sub:SetText(#parts > 0 and table.concat(parts, "   ·   ") or "No auction data from Auctionator yet")

  plot.data = hist
  if hist then
    empty:Hide()
    local pct = math.floor(hist.change * 100 + 0.5)
    local cc = (pct > 0 and C.success) or (pct < 0 and C.warning) or C.textDim
    stats:SetText(string.format("Avg %s     Min %s     Max %s     Change %s%s%d%%|r",
      ns.Money(hist.avg), ns.Money(hist.min), ns.Money(hist.max), ns.Hex(cc), pct > 0 and "+" or "", pct))
    ns.Render(plot, hist, ns.Options())
  else
    ns.Render(plot, nil)
    stats:SetText("")
    empty:Show()
  end
  hoverDay = nil
  cross:Hide(); hiRing:Hide(); hiDot:Hide()
end

-- Hover: nearest scanned day under the cursor
local function OnHoverUpdate()
  local g = plot.pgfGeom
  local hist = plot.data
  if not (g and hist and g.data == hist) then return end
  local scale = plot:GetEffectiveScale()
  local cx = GetCursorPosition() / scale - plot:GetLeft()
  local best, bestDist
  for _, p in ipairs(hist.points) do
    local d = math.abs(g.X(p.day) - cx)
    if not bestDist or d < bestDist then best, bestDist = p, d end
  end
  if not best or best.day == hoverDay then return end
  hoverDay = best.day

  local x, y = g.X(best.day), g.Y(best.low)
  cross:ClearAllPoints()
  cross:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", x, g.bottom)
  cross:SetSize(1, g.ph)
  cross:Show()
  hiRing:ClearAllPoints(); hiRing:SetPoint("CENTER", plot, "BOTTOMLEFT", x, y); hiRing:Show()
  hiDot:ClearAllPoints(); hiDot:SetPoint("CENTER", plot, "BOTTOMLEFT", x, y); hiDot:Show()

  local ts = time() - (hist.today - best.day) * 86400
  GameTooltip:SetOwner(overlay, "ANCHOR_CURSOR")
  GameTooltip:ClearLines()
  GameTooltip:AddLine(date("%A, %d %B", ts), C.accent[1], C.accent[2], C.accent[3])
  GameTooltip:AddDoubleLine("Lowest", ns.Money(best.low), 0.85, 0.8, 0.7, 1, 1, 1)
  if best.high and best.high ~= best.low then
    GameTooltip:AddDoubleLine("Highest low", ns.Money(best.high), 0.85, 0.8, 0.7, 1, 1, 1)
  end
  if best.qty then
    GameTooltip:AddDoubleLine("Listed", BreakUpLargeNumbers and BreakUpLargeNumbers(best.qty) or tostring(best.qty), 0.85, 0.8, 0.7, 1, 1, 1)
  end
  local diff = (best.low - hist.avg) / hist.avg * 100
  local dc = diff > 0 and C.warning or C.success
  GameTooltip:AddDoubleLine("vs average", string.format("%s%.0f%%", diff > 0 and "+" or "", diff), 0.85, 0.8, 0.7, dc[1], dc[2], dc[3])
  GameTooltip:Show()
end

local function Build()
  frame = W.Window("PriceGraphForeverHistory", 680, 420, "Price History")
  frame:SetResizable(true)
  if frame.SetResizeBounds then
    frame:SetResizeBounds(440, 300)
  elseif frame.SetMinResize then
    frame:SetMinResize(440, 300)
  end

  local pos = ns.DB().historyPos
  if pos then
    frame:ClearAllPoints()
    frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    if pos[5] and pos[6] then frame:SetSize(pos[5], pos[6]) end
  end
  local function Save()
    local p, _, rp, x, y = frame:GetPoint()
    ns.DB().historyPos = { p, rp, x, y, frame:GetWidth(), frame:GetHeight() }
  end
  frame.OnMoved = Save

  -- Header
  header = CreateFrame("Frame", nil, frame)
  header:SetPoint("TOPLEFT", 16, -58)
  header:SetPoint("RIGHT", -16, 0)
  header:SetHeight(40)
  header.icon = header:CreateTexture(nil, "ARTWORK")
  header.icon:SetSize(36, 36)
  header.icon:SetPoint("LEFT")
  header.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  header.name = ns.Text(header, "semibold", 15, C.text)
  header.name:SetPoint("TOPLEFT", header.icon, "TOPRIGHT", 10, -1)
  header.name:SetPoint("RIGHT", header, "RIGHT", -330, 0)
  header.sub = ns.Text(header, "regular", 11, C.textDim)
  header.sub:SetPoint("BOTTOMLEFT", header.icon, "BOTTOMRIGHT", 10, 1)
  header.sub:SetPoint("RIGHT", header, "RIGHT", -330, 0)

  local watch = W.Button(header, "Watch", function()
    if current then ns.ToggleWatch(current) end
  end, 92)
  watch:SetPoint("TOPRIGHT", header, "TOPRIGHT", -222, -16)
  watch:SetHeight(26)
  function watch:Refresh()
    local on = current and ns.IsWatched(current)
    self.text:SetText(on and "Watching" or "Watch")
    ns.SetColor(self.text, on and C.accent or C.text)
  end
  header.watch = watch
  ns.OnWatchChanged(function() watch:Refresh() end)

  local range = W.Segmented(header, "Range", "historyRange", { { 7, "7d" }, { 14, "14d" }, { 30, "30d" }, { "all", "All" } })
  range:SetPoint("TOPRIGHT", header, "TOPRIGHT", 0, 6)
  range:SetSize(210, 50)

  -- Plot card
  plotCard = CreateFrame("Frame", nil, frame)
  W.Fill(plotCard, C.panel)
  W.Border(plotCard, C.border)
  plotCard:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -14)
  plotCard:SetPoint("BOTTOMRIGHT", -16, 18)

  stats = ns.Text(plotCard, "regular", 12, C.textDim)
  stats:SetPoint("BOTTOMLEFT", 12, 10)

  plot = CreateFrame("Frame", nil, plotCard)
  plot:SetPoint("TOPLEFT", 8, -12)
  plot:SetPoint("BOTTOMRIGHT", -12, 32)
  plot:SetScript("OnSizeChanged", function()
    if frame:IsShown() then Refresh() end
  end)

  empty = ns.Text(plotCard, "medium", 13, C.textMuted)
  empty:SetPoint("CENTER")
  empty:SetText("Not enough scans yet. Scan the auction house with Auctionator on a few days.")
  empty:Hide()

  -- Hover layer
  overlay = CreateFrame("Frame", nil, plot)
  overlay:SetAllPoints()
  overlay:SetFrameLevel(plot:GetFrameLevel() + 5)
  overlay:EnableMouse(true)
  cross = overlay:CreateTexture(nil, "OVERLAY", nil, 1)
  cross:SetTexture(W.WHITE)
  ns.SetColor(cross, C.textDim, 0.5)
  hiRing = overlay:CreateTexture(nil, "OVERLAY", nil, 2)
  hiRing:SetTexture(W.CIRCLE)
  hiRing:SetSize(14, 14)
  hiRing:SetVertexColor(0, 0, 0, 0.9)
  hiDot = overlay:CreateTexture(nil, "OVERLAY", nil, 3)
  hiDot:SetTexture(W.CIRCLE)
  hiDot:SetSize(10, 10)
  ns.SetColor(hiDot, C.accent)
  overlay:SetScript("OnEnter", function(self) self:SetScript("OnUpdate", OnHoverUpdate) end)
  overlay:SetScript("OnLeave", function(self)
    self:SetScript("OnUpdate", nil)
    hoverDay = nil
    cross:Hide(); hiRing:Hide(); hiDot:Hide()
    GameTooltip:Hide()
  end)

  -- Resize grip
  local grip = CreateFrame("Button", nil, frame)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -2, 2)
  for i = 1, 2 do
    local l = grip:CreateLine(nil, "OVERLAY")
    l:SetTexture(W.WHITE)
    l:SetThickness(1)
    ns.SetColor(l, C.textMuted)
    local o = i * 5
    l:SetStartPoint("BOTTOMRIGHT", grip, -2, 2 + o)
    l:SetEndPoint("BOTTOMRIGHT", grip, -2 - o, 2)
  end
  grip:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
  grip:SetScript("OnMouseUp", function()
    frame:StopMovingOrSizing()
    Save()
  end)

  frame:SetScript("OnShow", Refresh)
end

ns.OnSettingChanged(function() Refresh() end)

function ns.ShowHistory(link)
  if not link then return end
  if not frame then Build() end
  current = link
  frame:Show()
  frame:Raise()
  Refresh()
end

-- Alt+click an item (bags, chat links, loot...) opens its history.
hooksecurefunc("HandleModifiedItemClick", function(link)
  if ns.Get("altClick") and link and IsAltKeyDown() and not IsShiftKeyDown() and not IsControlKeyDown()
    and type(link) == "string" and link:find("item:", 1, true) then
    ns.ShowHistory(link)
  end
end)
