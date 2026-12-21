local ADDON, ns = ...

-- A large, resizable window for one item, with two tabs:
--   Price  : the item's auction price history
--   Margin : for crafted items, craft cost vs AH price, profit per day, best
--            weekdays, and a list of every known recipe by profit
local C, W = ns.C, ns.W

local LIST_W = 220
local LIST_ROWS = 14
local ROW_H = 26
local WEEK_H = 118

local frame, header, tabs, plotCard, stats, empty, hours, hoursText
local plot, mplot, week, weekText, overlay
local list, listRows, listOffset, listEntries = nil, {}, 0, {}
local cross, hiRing, hiDot
local current, hoverDay

local function Tab() return ns.Get("historyTab") end

-- 24 or 48 when the range is per scan ("24h" / "48h"), else nil.
local function ScanHours()
  local r = ns.Get("historyRange")
  return (r == "24h" and 24) or (r == "48h" and 48) or nil
end

-- Range in days for daily data (per-scan ranges fall back to 7 days).
local function DayRange()
  return ScanHours() and 7 or ns.Get("historyRange")
end

local function SetHeader(link, hist)
  local itemID = tonumber(link:match("item:(%d+)"))
  local icon = itemID and GetItemIcon and GetItemIcon(itemID)
  if not icon and itemID and C_Item and C_Item.GetItemIconByID then
    icon = C_Item.GetItemIconByID(itemID)
  end
  header.icon:SetTexture(icon or 134400)
  local name = link:match("%[(.-)%]")
  local color = link:match("^(|c%x+)")
  if not name then
    name = GetItemInfo(itemID or 0) or ("Item " .. (itemID or "?"))
  end
  header.name:SetText((color or ns.Hex(C.text)) .. name .. "|r")
  header.watch:Refresh()
  header.search:Refresh()

  local price, age = ns.CurrentPrice(link)
  local parts = {}
  if price then parts[#parts + 1] = "Auction: " .. ns.Money(price) end
  if age then
    parts[#parts + 1] = (age == 0 and "scanned today") or (age == 1 and "scanned yesterday") or ("scanned " .. age .. " days ago")
  end
  if hist then
    parts[#parts + 1] = #hist.points .. (hist.axis == "time" and " scans in range" or " days with data")
  end
  header.sub:SetText(#parts > 0 and table.concat(parts, "   ·   ") or "No auction data from Auctionator yet")
end

local function HideHover()
  hoverDay = nil
  if cross then cross:Hide(); hiRing:Hide(); hiDot:Hide() end
end

---------------------------------------------------------------------------
-- Craft list (Margin tab)
---------------------------------------------------------------------------
local function DrawList()
  if not list then return end
  local n = #listEntries
  listOffset = math.max(0, math.min(listOffset, n - LIST_ROWS))
  for i = 1, LIST_ROWS do
    local row, e = listRows[i], listEntries[i + listOffset]
    if e then
      row.entry = e
      row.icon:SetTexture((GetItemIcon and GetItemIcon(tonumber(e.link:match("item:(%d+)")))) or 134400)
      local color = e.link:match("^(|c%x+)") or ns.Hex(C.text)
      row.name:SetText(color .. e.name .. "|r")
      local v = ns.Get("craftSort") == "avg" and e.avg or e.profit
      if v then
        local c = v >= 0 and C.success or C.warning
        row.value:SetText(ns.Hex(c) .. (v >= 0 and "+" or "-") .. ns.ShortMoney(math.abs(v)) .. "|r")
      else
        row.value:SetText(ns.Hex(C.textMuted) .. "?|r")
      end
      row.sel:SetShown(current and ns.KeyFromLink(current) == e.key)
      row:Show()
    else
      row.entry = nil
      row:Hide()
    end
  end
  list.empty:SetShown(n == 0)
end

local function RefreshList()
  if not (list and list:IsShown()) then return end
  listEntries = ns.CraftList(ns.Get("craftSort"))
  DrawList()
end

---------------------------------------------------------------------------
-- Refresh
---------------------------------------------------------------------------
local HOURS_H = 56   -- height of the time-of-day strip

local function BlockName(i)
  return ((i - 1) * 4) .. "-" .. (i * 4) .. "h"
end

local function Pct(v)
  local p = math.floor(v * 100 + (v >= 0 and 0.5 or -0.5))
  return (p > 0 and "+" or "") .. p .. "%"
end

-- The "by time of day" strip under the price graph (hidden without data).
local function ShowHours(link)
  local prof = ns.HourProfile(link)
  if not (prof and prof.any) then
    hours:Hide(); hoursText:Hide()
    plot:SetPoint("BOTTOMRIGHT", -12, 32)
    return
  end
  plot:SetPoint("BOTTOMRIGHT", -12, 54 + HOURS_H + 14)
  hours:Show(); hoursText:Show()
  ns.RenderHours(hours, prof)
  if prof.ready then
    hoursText:SetText(string.format("By time of day:  usually cheapest %s%s (%s)|r,  priciest %s%s (%s)|r",
      ns.Hex(C.success), BlockName(prof.cheap), Pct(prof.blocks[prof.cheap]),
      ns.Hex(C.warning), BlockName(prof.dear), Pct(prof.blocks[prof.dear])))
  else
    hoursText:SetText(string.format("By time of day: not enough scans yet (%d of %d days)",
      math.min(prof.days, ns.HOUR_NEED_DAYS), ns.HOUR_NEED_DAYS))
  end
end

local function RefreshPrice(link)
  local hours = ScanHours()
  local hist
  if hours then
    hist = ns.GetScans(link, hours)
  else
    hist = ns.GetHistory(link, ns.Get("historyRange"), 2)
  end
  SetHeader(link, hist)
  mplot:Hide(); week:Hide(); weekText:Hide(); list:Hide()
  plotCard:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -14)
  plot:Show()
  ShowHours(link)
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
    if hours then
      empty:SetText("Not enough scans recorded in the last " .. hours .. " hours yet.\n"
        .. "Prices are saved after each Auctionator scan for watched, crafted\nand recently viewed items.")
    else
      empty:SetText("Not enough scans yet. Scan the auction house with Auctionator on a few days.")
    end
    empty:Show()
  end
end

local function RefreshMargin(link)
  SetHeader(link, nil)
  plot:Hide(); hours:Hide(); hoursText:Hide()
  list:Show()
  plotCard:SetPoint("TOPLEFT", header, "BOTTOMLEFT", LIST_W + 12, -14)
  RefreshList()

  local m, recipe = ns.GetMargin(link, DayRange())
  mplot.data = m
  if not recipe then
    mplot:Hide(); week:Hide(); weekText:Hide()
    stats:SetText("")
    empty:SetText("No recipe recorded for this item.\nOpen the profession window that makes it, so its recipe can be read.")
    empty:Show()
    return
  end
  if not m then
    mplot:Hide(); week:Hide(); weekText:Hide()
    stats:SetText("")
    empty:SetText("Not enough days with prices for this item and all its reagents yet.")
    empty:Show()
    return
  end

  empty:Hide()
  mplot:Show(); week:Show(); weekText:Show()
  ns.RenderMargin(mplot, m)

  local now = ns.CraftNow(recipe)
  local parts = { string.format("Avg profit %s%s%s|r", ns.Hex(m.avgProfit >= 0 and C.success or C.warning),
    m.avgProfit >= 0 and "+" or "-", ns.Money(math.abs(m.avgProfit))) }
  if now.cost then parts[#parts + 1] = "Craft now " .. ns.Money(now.cost) end
  if now.profit then
    parts[#parts + 1] = "Profit now " .. ns.Hex(now.profit >= 0 and C.success or C.warning)
      .. (now.profit >= 0 and "+" or "-") .. ns.Money(math.abs(now.profit)) .. "|r"
  end
  if recipe.made > 1 then parts[#parts + 1] = "makes " .. recipe.made end
  stats:SetText(table.concat(parts, "     "))

  local prof = ns.WeekdayProfile(link)
  ns.RenderWeekday(week, prof)
  if prof and prof.ready then
    weekText:SetText(string.format("Best day to buy reagents: %s%s|r     Best day to sell: %s%s|r",
      ns.Hex(C.success), ns.WEEKDAYS[prof.buyDay] or "?", ns.Hex(C.accent), ns.WEEKDAYS[prof.sellDay] or "?"))
  else
    weekText:SetText(string.format("Best weekdays: not enough data yet (%d of %d days)",
      math.min(prof and prof.sampleDays or 0, 14), 14))
  end
end

local function Refresh()
  if not (frame and frame:IsShown() and current) then return end
  HideHover()
  tabs:Refresh()
  if Tab() == "margin" then
    RefreshMargin(current)
  else
    RefreshPrice(current)
  end
end

---------------------------------------------------------------------------
-- Hover: nearest day under the cursor on whichever graph is showing
---------------------------------------------------------------------------
local function OnHoverUpdate()
  local target = (Tab() == "margin") and mplot or plot
  local g = target.pgfGeom
  local data = target.data
  if not (g and data and g.data == data and target:IsShown()) then return end
  local cx = GetCursorPosition() / target:GetEffectiveScale() - target:GetLeft()
  local best, bestDist
  for _, p in ipairs(data.points) do
    local d = math.abs(g.X(p.day) - cx)
    if not bestDist or d < bestDist then best, bestDist = p, d end
  end
  if not best or best.day == hoverDay then return end
  hoverDay = best.day

  local margin = Tab() == "margin"
  local x, y = g.X(best.day), g.Y(margin and best.price or best.low)
  cross:ClearAllPoints()
  cross:SetPoint("BOTTOMLEFT", target, "BOTTOMLEFT", x, g.bottom)
  cross:SetSize(1, g.ph)
  cross:Show()
  hiRing:ClearAllPoints(); hiRing:SetPoint("CENTER", target, "BOTTOMLEFT", x, y); hiRing:Show()
  hiDot:ClearAllPoints(); hiDot:SetPoint("CENTER", target, "BOTTOMLEFT", x, y); hiDot:Show()

  local L = { 0.85, 0.8, 0.7 }
  local ts = best.t or (time() - (data.today - best.day) * 86400)
  GameTooltip:SetOwner(overlay, "ANCHOR_CURSOR")
  GameTooltip:ClearLines()
  GameTooltip:AddLine(date(best.t and "%A %H:%M" or "%A, %d %B", ts), C.accent[1], C.accent[2], C.accent[3])
  if margin then
    GameTooltip:AddDoubleLine("AH price", ns.Money(best.price), L[1], L[2], L[3], 1, 1, 1)
    GameTooltip:AddDoubleLine("Craft cost", ns.Money(best.cost), L[1], L[2], L[3], 1, 1, 1)
    local c = best.profit >= 0 and C.success or C.warning
    local pct = best.cost > 0 and best.profit / best.cost * 100 or 0
    GameTooltip:AddDoubleLine("Profit (after 5% cut)", (best.profit >= 0 and "+" or "-") .. ns.Money(math.abs(best.profit))
      .. string.format("  (%s%.0f%%)", pct >= 0 and "+" or "", pct), L[1], L[2], L[3], c[1], c[2], c[3])
    if best.est then
      GameTooltip:AddLine("Some reagent prices carried over from an earlier day", 0.56, 0.53, 0.47)
    end
  else
    GameTooltip:AddDoubleLine(best.t and "Price" or "Lowest", ns.Money(best.low), L[1], L[2], L[3], 1, 1, 1)
    if best.high and best.high ~= best.low then
      GameTooltip:AddDoubleLine("Highest low", ns.Money(best.high), L[1], L[2], L[3], 1, 1, 1)
    end
    if best.qty then
      GameTooltip:AddDoubleLine("Listed", BreakUpLargeNumbers and BreakUpLargeNumbers(best.qty) or tostring(best.qty), L[1], L[2], L[3], 1, 1, 1)
    end
    local diff = (best.low - data.avg) / data.avg * 100
    local dc = diff > 0 and C.warning or C.success
    GameTooltip:AddDoubleLine("vs average", string.format("%s%.0f%%", diff > 0 and "+" or "", diff), L[1], L[2], L[3], dc[1], dc[2], dc[3])
  end
  GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------
local function CreateTabs(bar)
  local t = { buttons = {} }
  local items = { { "price", "Price" }, { "margin", "Margin" } }
  local prev
  for i, it in ipairs(items) do
    local b = CreateFrame("Button", nil, bar)
    b:SetSize(76, 44)
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 2, 0) else b:SetPoint("LEFT", bar, "LEFT", 150, 0) end
    b.text = ns.Text(b, "medium", 13)
    b.text:SetPoint("CENTER")
    b.text:SetText(it[2])
    b.line = b:CreateTexture(nil, "OVERLAY")
    b.line:SetTexture(W.WHITE)
    b.line:SetHeight(2)
    b.line:SetPoint("BOTTOMLEFT", 8, 0)
    b.line:SetPoint("BOTTOMRIGHT", -8, 0)
    ns.SetColor(b.line, C.accent)
    b:SetScript("OnClick", function() ns.Set("historyTab", it[1]) end)
    b.key = it[1]
    t.buttons[i] = b
    prev = b
  end
  function t:Refresh()
    for _, b in ipairs(self.buttons) do
      local on = Tab() == b.key
      b.line:SetShown(on)
      ns.SetColor(b.text, on and C.text or C.textMuted)
    end
  end
  return t
end

local function CreateListRow(parent, i)
  local row = CreateFrame("Button", nil, parent)
  row:SetHeight(ROW_H)
  row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
  row:SetPoint("RIGHT")
  row.sel = W.Fill(row, C.selected)
  row.sel:Hide()
  local hover = W.Fill(row, C.hover, "ARTWORK")
  hover:Hide()
  row.icon = row:CreateTexture(nil, "OVERLAY")
  row.icon:SetSize(18, 18)
  row.icon:SetPoint("LEFT", 6, 0)
  row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  row.value = ns.Text(row, "semibold", 11, C.text)
  row.value:SetPoint("RIGHT", -6, 0)
  row.value:SetJustifyH("RIGHT")
  row.name = ns.Text(row, "medium", 11, C.text)
  row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
  row.name:SetPoint("RIGHT", row.value, "LEFT", -6, 0)
  row.name:SetWordWrap(false)
  row:SetScript("OnEnter", function(self)
    hover:Show()
    if self.entry then
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:SetHyperlink(self.entry.link)
      GameTooltip:AddLine("Shift+click: search the auction house for its reagents", 0.56, 0.53, 0.47)
      GameTooltip:Show()
    end
  end)
  row:SetScript("OnLeave", function()
    hover:Hide()
    GameTooltip:Hide()
  end)
  row:SetScript("OnClick", function(self)
    if not self.entry then return end
    if IsShiftKeyDown() then
      ns.SearchReagents(self.entry.link)
    else
      current = self.entry.link
      Refresh()
    end
  end)
  return row
end

local function BuildList()
  list = CreateFrame("Frame", nil, frame)
  W.Fill(list, C.panel)
  W.Border(list, C.border)
  list:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -14)
  list:SetPoint("BOTTOM", 0, 18)
  list:SetWidth(LIST_W)

  local title = ns.Text(list, "semibold", 13, C.text)
  title:SetPoint("TOPLEFT", 10, -10)
  title:SetText("Your recipes")

  local function SortButton(value, label)
    local b = CreateFrame("Button", nil, list)
    b:SetSize(44, 18)
    b.text = ns.Text(b, "medium", 11, C.textMuted)
    b.text:SetPoint("CENTER")
    b.text:SetText(label)
    b:SetScript("OnClick", function() ns.Set("craftSort", value) end)
    function b:Refresh() ns.SetColor(self.text, ns.Get("craftSort") == value and C.accent or C.textMuted) end
    b:Refresh()
    W.controls[#W.controls + 1] = b
    return b
  end
  local avg = SortButton("avg", "7-day")
  avg:SetPoint("TOPRIGHT", -6, -9)
  local now = SortButton("today", "Now")
  now:SetPoint("RIGHT", avg, "LEFT", -2, 0)

  local rowsFrame = CreateFrame("Frame", nil, list)
  rowsFrame:SetPoint("TOPLEFT", 4, -34)
  rowsFrame:SetPoint("BOTTOMRIGHT", -4, 6)
  if rowsFrame.SetClipsChildren then rowsFrame:SetClipsChildren(true) end
  rowsFrame:EnableMouseWheel(true)
  rowsFrame:SetScript("OnMouseWheel", function(_, delta)
    listOffset = listOffset - delta
    DrawList()
  end)
  for i = 1, LIST_ROWS do
    listRows[i] = CreateListRow(rowsFrame, i)
  end
  list.empty = ns.Text(rowsFrame, "regular", 11, C.textMuted)
  list.empty:SetPoint("TOPLEFT", 6, -4)
  list.empty:SetPoint("RIGHT", -6, 0)
  list.empty:SetWordWrap(true)
  list.empty:SetText("No recipes yet. Open your profession windows once and they are remembered.")
  list:Hide()
end

local function Build()
  frame = W.Window("PriceGraphForeverHistory", 900, 480, "Price History")
  frame:SetResizable(true)
  if frame.SetResizeBounds then
    frame:SetResizeBounds(780, 400)
  elseif frame.SetMinResize then
    frame:SetMinResize(780, 400)
  end

  local pos = ns.DB().historyPos
  if pos then
    frame:ClearAllPoints()
    frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    if pos[5] and pos[6] then frame:SetSize(math.max(780, pos[5]), math.max(400, pos[6])) end
  end
  local function Save()
    local p, _, rp, x, y = frame:GetPoint()
    ns.DB().historyPos = { p, rp, x, y, frame:GetWidth(), frame:GetHeight() }
  end
  frame.OnMoved = Save

  tabs = CreateTabs(frame.bar)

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
  header.name:SetPoint("RIGHT", header, "RIGHT", -516, 0)
  header.sub = ns.Text(header, "regular", 11, C.textDim)
  header.sub:SetPoint("BOTTOMLEFT", header.icon, "BOTTOMRIGHT", 10, 1)
  header.sub:SetPoint("RIGHT", header, "RIGHT", -516, 0)

  local watch = W.Button(header, "Watch", function()
    if current then ns.ToggleWatch(current) end
  end, 92)
  watch:SetPoint("TOPRIGHT", header, "TOPRIGHT", -288, -16)
  watch:SetHeight(26)
  function watch:Refresh()
    local on = current and ns.IsWatched(current)
    self.text:SetText(on and "Watching" or "Watch")
    ns.SetColor(self.text, on and C.accent or C.text)
  end
  header.watch = watch
  ns.OnWatchChanged(function() watch:Refresh() end)

  -- Price tab: search this item; Margin tab: search the recipe's reagents
  local search = W.Button(header, "Search AH", function()
    if not current then return end
    if Tab() == "margin" and ns.RecipeFor(current) then
      ns.SearchReagents(current)
    else
      ns.SearchAH({ ns.ItemName(current) })
    end
  end, 110)
  search:SetPoint("RIGHT", watch, "LEFT", -8, 0)
  search:SetHeight(26)
  function search:Refresh()
    local reagents = Tab() == "margin" and current and ns.RecipeFor(current)
    self.text:SetText(reagents and "Buy reagents" or "Search AH")
  end
  header.search = search

  local range = W.Segmented(header, "Range", "historyRange", { { "24h", "24h" }, { "48h", "48h" },
    { 7, "7d" }, { 14, "14d" }, { 30, "30d" }, { "all", "All" } })
  range:SetPoint("TOPRIGHT", header, "TOPRIGHT", 0, 6)
  range:SetSize(276, 50)

  BuildList()

  -- Graph card
  plotCard = CreateFrame("Frame", nil, frame)
  W.Fill(plotCard, C.panel)
  W.Border(plotCard, C.border)
  plotCard:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -14)
  plotCard:SetPoint("BOTTOMRIGHT", -16, 18)

  stats = ns.Text(plotCard, "regular", 12, C.textDim)
  stats:SetPoint("BOTTOMLEFT", 12, 10)
  stats:SetPoint("RIGHT", plotCard, "RIGHT", -12, 0)
  stats:SetWordWrap(false)

  plot = CreateFrame("Frame", nil, plotCard)
  plot:SetPoint("TOPLEFT", 8, -12)
  plot:SetPoint("BOTTOMRIGHT", -12, 32)

  -- Price view: time-of-day strip under the graph
  hours = CreateFrame("Frame", nil, plotCard)
  hours:SetPoint("BOTTOMLEFT", 48, 54)
  hours:SetPoint("RIGHT", plotCard, "RIGHT", -18, 0)
  hours:SetHeight(HOURS_H)
  hours:Hide()
  hoursText = ns.Text(plotCard, "regular", 11, C.textDim)
  hoursText:SetPoint("BOTTOMLEFT", 12, 32)
  hoursText:Hide()

  -- Margin view: graph on top, weekday chart below
  week = CreateFrame("Frame", nil, plotCard)
  week:SetPoint("BOTTOMLEFT", 48, 54)
  week:SetPoint("RIGHT", plotCard, "RIGHT", -18, 0)
  week:SetHeight(WEEK_H - 40)
  weekText = ns.Text(plotCard, "regular", 11, C.textDim)
  weekText:SetPoint("BOTTOMLEFT", 12, 32)
  mplot = CreateFrame("Frame", nil, plotCard)
  mplot:SetPoint("TOPLEFT", 8, -12)
  mplot:SetPoint("RIGHT", plotCard, "RIGHT", -12, 0)
  mplot:SetPoint("BOTTOM", week, "TOP", 0, 16)

  for _, f in ipairs({ plot, mplot, week, hours }) do
    f:SetScript("OnSizeChanged", function()
      if frame:IsShown() then Refresh() end
    end)
  end

  empty = ns.Text(plotCard, "medium", 13, C.textMuted)
  empty:SetPoint("CENTER")
  empty:SetJustifyH("CENTER")
  empty:Hide()

  -- Hover layer covering both graphs
  overlay = CreateFrame("Frame", nil, plotCard)
  overlay:SetPoint("TOPLEFT", 8, -12)
  overlay:SetPoint("RIGHT", plotCard, "RIGHT", -12, 0)
  overlay:SetPoint("BOTTOM", plotCard, "BOTTOM", 0, 32)
  overlay:SetFrameLevel(plotCard:GetFrameLevel() + 10)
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
  HideHover()
  overlay:SetScript("OnEnter", function(self) self:SetScript("OnUpdate", OnHoverUpdate) end)
  overlay:SetScript("OnLeave", function(self)
    self:SetScript("OnUpdate", nil)
    HideHover()
    GameTooltip:Hide()
  end)

  -- Resize grip
  local grip = CreateFrame("Button", nil, frame)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -2, 2)
  grip:SetFrameLevel(overlay:GetFrameLevel() + 1)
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
if ns.OnRecipesChanged then ns.OnRecipesChanged(function() Refresh() end) end

function ns.RefreshHistory()
  if frame and frame:IsShown() then Refresh() end
end

function ns.ShowHistory(link, tab)
  if not link then return end
  if not frame then Build() end
  if tab then ns.DB().historyTab = tab end
  current = link
  frame:Show()
  frame:Raise()
  Refresh()
end

-- Opens the Margin tab on the most profitable known recipe.
function ns.ShowCrafts()
  local listNow = ns.CraftList(ns.Get("craftSort"))
  local link = (current and ns.RecipeFor(current) and current) or (listNow[1] and listNow[1].link)
  if not link then
    print("|cffffd100PriceGraphForever|r: no recipes recorded yet. Open your profession windows once, then try again.")
    return
  end
  ns.ShowHistory(link, "margin")
end

-- Alt+click an item (bags, chat links, loot...) opens its history.
local function OnModifiedClick(link)
  if ns.Get("altClick") and link and IsAltKeyDown() and not IsShiftKeyDown() and not IsControlKeyDown()
    and type(link) == "string" and link:find("item:", 1, true) then
    local tab = (Tab() == "margin" and ns.RecipeFor and ns.RecipeFor(link)) and "margin" or "price"
    ns.ShowHistory(link, tab)
  end
end
hooksecurefunc("HandleModifiedItemClick", function(link)
  ns.SafeCall("Alt+click", OnModifiedClick, link)
end)
