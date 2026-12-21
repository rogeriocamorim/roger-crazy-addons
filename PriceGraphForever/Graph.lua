local ADDON, ns = ...

local C, W = ns.C, ns.W
local WHITE, CIRCLE = W.WHITE, W.CIRCLE

local BLOCK_W = 290   -- width the tooltip reserves for the block (and the block's width)
local SPACER = "Interface\\AddOns\\PriceGraphForever\\Media\\blank"  -- fully transparent
local BLOCK_H = 172   -- height the tooltip reserves for the block

---------------------------------------------------------------------------
-- Pools
---------------------------------------------------------------------------
local function Acquire(pool, create)
  pool.used = (pool.used or 0) + 1
  local obj = pool[pool.used]
  if not obj then
    obj = create()
    pool[pool.used] = obj
  end
  obj:Show()
  return obj
end

local function ReleaseAll(pool)
  for i = 1, #pool do pool[i]:Hide() end
  pool.used = 0
end

local function NiceStep(range, ticks)
  local raw = range / ticks
  if raw <= 0 then return 1 end
  local mag = 10 ^ math.floor(math.log10(raw))
  local n = raw / mag
  local step = (n <= 1 and 1) or (n <= 2 and 2) or (n <= 5 and 5) or 10
  return math.max(1, step * mag)
end

---------------------------------------------------------------------------
-- Render a history into a plot frame (tooltip block, preview, later windows)
---------------------------------------------------------------------------
function ns.Render(plot, data, o)
  local pool = plot.pgf
  if not pool then
    pool = { tex = {}, lines = {}, fonts = {} }
    plot.pgf = pool
  end
  ReleaseAll(pool.tex); ReleaseAll(pool.lines); ReleaseAll(pool.fonts)
  if not data then return end

  local Wd, Ht = ns.PlotSize(plot)
  if not Wd or Wd < 80 or not Ht or Ht < 40 then return end

  local function Tex(layer, sub, path)
    local t = Acquire(pool.tex, function() return plot:CreateTexture(nil, "ARTWORK") end)
    t:SetDrawLayer(layer, sub or 0)
    t:SetTexture(path or WHITE)
    t:ClearAllPoints()
    return t
  end
  local function Line(x1, y1, x2, y2, thick, c, a, sub)
    local l = Acquire(pool.lines, function() return plot:CreateLine(nil, "ARTWORK") end)
    l:SetDrawLayer("ARTWORK", sub or 0)
    l:SetTexture(WHITE)
    l:SetVertexColor(c[1], c[2], c[3], a or 1)
    l:SetThickness(thick)
    l:SetStartPoint("BOTTOMLEFT", plot, x1, y1)
    l:SetEndPoint("BOTTOMLEFT", plot, x2, y2)
  end
  local function Label(text, point, x, y)
    local f = Acquire(pool.fonts, function() return ns.Text(plot, "regular", 10, C.textMuted) end)
    f:ClearAllPoints()
    f:SetPoint(point, plot, "BOTTOMLEFT", x, y)
    f:SetText(text)
  end

  local pts = data.points
  local days = data.today - data.first + 1
  local left, bottom, top = 36, 14, 4
  local function AxisLeft(yMax, step)
    local _, wide = ns.AxisMoney(yMax, step)
    return wide and 52 or 36
  end
  local pw, ph = Wd - left - 6, Ht - bottom - top
  local lineC = (o.lineColor == "gold") and C.accent or C.cyan

  -- Y range
  local lo, hi = math.huge, 0
  for _, p in ipairs(pts) do
    lo = math.min(lo, p.low)
    hi = math.max(hi, o.drawBand and p.high or p.low)
  end
  if o.drawAvg then
    lo = math.min(lo, data.avg)
    hi = math.max(hi, data.avg)
  end
  if hi == lo then lo, hi = lo * 0.9, hi * 1.1 + 1 end
  local step = NiceStep(hi - lo, math.max(4, math.floor(ph / 35)))
  local yMin = math.floor(lo / step) * step
  local yMax = math.ceil(hi / step) * step
  if yMax == yMin then yMax = yMin + step end
  -- Two-coin labels (2s 5c) need a wider margin
  left = AxisLeft(yMax, step)
  pw = Wd - left - 6

  local function X(day) return left + (day - data.first) / math.max(1, days - 1) * pw end
  local function Y(v) return bottom + (v - yMin) / (yMax - yMin) * ph end

  -- Geometry for hover handling (history window)
  plot.pgfGeom = { X = X, Y = Y, left = left, pw = pw, bottom = bottom, ph = ph, data = data }

  -- Horizontal grid + price labels
  local v = yMin
  while v <= yMax + 0.5 do
    local y = Y(v)
    if o.drawGrid then
      local g = Tex("BACKGROUND", 1)
      ns.SetColor(g, C.rowLine)
      g:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", left, y)
      g:SetSize(pw, 1)
    end
    Label((ns.AxisMoney(v, step)), "RIGHT", left - 5, y)
    v = v + step
  end

  local timeAxis = data.axis == "time"
  if timeAxis then
    -- Vertical grid + hour labels: every 3 hours (24h) or 6 hours (48h); the
    -- weekday at midnight.
    local stepH = (data.hours or 24) <= 24 and 3 or 6
    local tEnd = data.t0 + (data.hours or 24) * 3600
    local t = data.t0 - (data.t0 % 3600) + 3600
    while t <= tEnd do
      local hour = tonumber(date("%H", t))
      if hour % stepH == 0 then
        local x = X(data.first + (t - data.t0) / 86400)
        if x > left + 10 and x < left + pw - 10 then
          if o.drawGrid then
            local g = Tex("BACKGROUND", 1)
            ns.SetColor(g, C.rowLine)
            g:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", x, bottom)
            g:SetSize(1, ph)
          end
          Label(hour == 0 and date("%a", t) or date("%H:%M", t), "BOTTOM", x, 0)
        end
      end
      t = t + 3600
    end
  else
    -- Vertical grid + day labels (weekday names up to 7 days, dates beyond)
    local maxLabels = math.max(4, math.floor(pw / 48))
    local every = (days <= 7 and 1) or math.max(1, math.ceil(days / maxLabels))
    if days > 7 and days <= 14 then every = 2 end
    local now = time()
    for d = data.first, data.today do
      if (data.today - d) % every == 0 then
        local x = X(d)
        if o.drawGrid then
          local g = Tex("BACKGROUND", 1)
          ns.SetColor(g, C.rowLine)
          g:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", x, bottom)
          g:SetSize(1, ph)
        end
        local ts = now - (data.today - d) * 86400
        Label(date(days <= 7 and "%a" or "%d/%m", ts), "BOTTOM", x, 0)
      end
    end
  end

  -- Listed quantity bars (bottom quarter)
  if o.drawQty and not timeAxis then
    local maxQ = 0
    for _, p in ipairs(pts) do maxQ = math.max(maxQ, p.qty or 0) end
    if maxQ > 0 then
      for _, p in ipairs(pts) do
        if p.qty and p.qty > 0 then
          local b = Tex("BACKGROUND", 2)
          ns.SetColor(b, C.textMuted, 0.35)
          b:SetPoint("BOTTOM", plot, "BOTTOMLEFT", X(p.day), bottom)
          b:SetSize(5, math.max(1, p.qty / maxQ * ph * 0.25))
        end
      end
    end
  end

  -- Low-high band
  if o.drawBand and not timeAxis then
    for _, p in ipairs(pts) do
      local b = Tex("ARTWORK", 1)
      ns.SetColor(b, lineC, 0.22)
      b:SetPoint("BOTTOM", plot, "BOTTOMLEFT", X(p.day), Y(p.low))
      b:SetSize(6, math.max(1, Y(p.high) - Y(p.low)))
    end
  end

  -- Area under the line (thin vertical strips)
  if o.drawFill then
    local STRIP = 2
    for i = 1, #pts - 1 do
      local a, b = pts[i], pts[i + 1]
      local x1, x2 = X(a.day), X(b.day)
      local y1, y2 = Y(a.low), Y(b.low)
      local x = x1
      while x < x2 do
        local t = math.min(1, (x + STRIP / 2 - x1) / (x2 - x1))
        local yy = y1 + (y2 - y1) * t
        local s = Tex("ARTWORK", 0)
        ns.SetColor(s, lineC, 0.15)
        s:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", x, bottom)
        s:SetSize(math.min(STRIP, x2 - x), math.max(1, yy - bottom))
        x = x + STRIP
      end
    end
  end

  -- Dashed average line
  if o.drawAvg then
    local ay = Y(data.avg)
    local x = left
    while x < left + pw do
      local dash = Tex("ARTWORK", 2)
      ns.SetColor(dash, C.textDim, 0.7)
      dash:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", x, ay)
      dash:SetSize(math.min(4, left + pw - x), 1)
      x = x + 7
    end
  end

  -- Price line
  if o.drawLine then
    for i = 1, #pts - 1 do
      local a, b = pts[i], pts[i + 1]
      Line(X(a.day), Y(a.low), X(b.day), Y(b.low), 2, lineC, 1, 3)
    end
  end

  -- Dots
  if o.drawDots then
    local size = days > 14 and 5 or 7
    for _, p in ipairs(pts) do
      local px, py = X(p.day), Y(p.low)
      local ring = Tex("OVERLAY", 4, CIRCLE)
      ring:SetVertexColor(0, 0, 0, 0.85)
      ring:SetSize(size + 3, size + 3)
      ring:SetPoint("CENTER", plot, "BOTTOMLEFT", px, py)
      local dot = Tex("OVERLAY", 5, CIRCLE)
      ns.SetColor(dot, C.text)
      dot:SetSize(size, size)
      dot:SetPoint("CENTER", plot, "BOTTOMLEFT", px, py)
    end
  end
end

---------------------------------------------------------------------------
-- The block: a Halo card with title, plot and footer
---------------------------------------------------------------------------
local TREND = {
  rising = { "Rising", C.success },
  falling = { "Falling", C.warning },
  stable = { "Stable", C.textDim },
}

ns.blocks = {}
ns.MARGIN_H = 58

-- Extra tooltip height for a crafted item's footer line and margin sparkline.
function ns.BlockExtra(link)
  if not (link and ns.RecipeFor and ns.RecipeFor(link)) then return 0 end
  local extra = 0
  if ns.Get("footerCraft") then extra = extra + 16 end
  if ns.Get("marginTooltip") and ns.GetMargin(link, ns.Get("days")) then extra = extra + ns.MARGIN_H end
  return extra
end

function ns.CreateBlock(parent)
  local b = CreateFrame("Frame", nil, parent)
  W.Fill(b, C.panel)
  W.Border(b, C.border)

  b.title = ns.Text(b, "semibold", 13, C.accent)
  b.title:SetPoint("TOPLEFT", 10, -9)
  b.change = ns.Text(b, "semibold", 12, C.text)
  b.change:SetPoint("TOPRIGHT", -10, -10)
  b.stats = ns.Text(b, "regular", 11, C.textDim)
  b.current = ns.Text(b, "regular", 11, C.textDim)
  b.listed = ns.Text(b, "regular", 11, C.textDim)
  b.listed:SetJustifyH("RIGHT")
  b.craft = ns.Text(b, "regular", 11, C.textDim)
  b.profit = ns.Text(b, "regular", 11, C.textDim)
  b.profit:SetJustifyH("RIGHT")
  b.mlabel = ns.Text(b, "medium", 10, C.textMuted)
  b.mlabel:SetText("Craft margin  " .. ns.Hex(C.cyan) .. "AH|r  " .. ns.Hex(C.textDim) .. "cost|r")

  b.plot = CreateFrame("Frame", nil, b)
  b.plot:SetScript("OnSizeChanged", function() b:Draw() end)
  b.note = ns.Text(b.plot, "medium", 11, C.textMuted)
  b.note:SetPoint("TOP", 0, -6)
  b.note:SetJustifyH("CENTER")
  b.note:SetText("Only one day scanned so far.\nThe trend appears after a scan on another day.")
  b.mplot = CreateFrame("Frame", nil, b)
  b.mplot:SetScript("OnSizeChanged", function() b:Draw() end)

  function b:SetData(hist, link)
    self.data = hist
    self.link = link
    self:Layout()
  end

  function b:Layout()
    local h = self.data
    if not h then return end
    local o = ns.Options()
    if o.watchMark and self.link and ns.IsWatched and ns.IsWatched(self.link) then
      self.title:SetText("Price History (" .. (h.days or o.days) .. " Days)  " .. ns.Hex(C.textMuted) .. "Watched|r")
    else
      self.title:SetText("Auction Price History (" .. (h.days or o.days) .. " Days)")
    end

    local single = #h.points < 2
    self.note:SetShown(single)
    local pct = math.floor(h.change * 100 + 0.5)
    local cc = (pct > 0 and C.success) or (pct < 0 and C.warning) or C.textDim
    self.change:SetText(single and "1 day" or ((pct > 0 and "+" or "") .. pct .. "%"))
    ns.SetColor(self.change, single and C.textMuted or cc)

    -- Deal / High tag in place of the change, against the 7-day average
    if o.dealTag and ns.DealTag and not h.sample and not single then
      local avg = h.avg
      if h.days ~= 7 and self.link then
        local h7 = ns.GetHistory(self.link, 7, 2)
        avg = h7 and h7.avg
      end
      local price = (self.link and ns.CurrentPrice(self.link)) or h.current
      local tag = ns.DealTag(price, avg)
      if tag then
        self.change:SetText(tag)
      end
    end

    local y = 8
    -- Crafted items: cost / profit line and an optional margin sparkline
    local left, right
    if o.footerCraft and self.link and not h.sample and ns.CraftParts then
      left, right = ns.CraftParts(self.link)
    end
    self.craft:SetShown(left ~= nil)
    self.profit:SetShown(left ~= nil)
    if left then
      self.craft:ClearAllPoints()
      self.craft:SetPoint("BOTTOMLEFT", 10, y)
      self.craft:SetText(left)
      self.profit:ClearAllPoints()
      self.profit:SetPoint("BOTTOMRIGHT", -10, y)
      self.profit:SetText(right or "")
      y = y + 16
    end
    self.margin = nil
    if o.marginTooltip and self.link and not h.sample and ns.GetMargin then
      self.margin = ns.GetMargin(self.link, o.days)
    end
    self.mplot:SetShown(self.margin ~= nil)
    self.mlabel:SetShown(self.margin ~= nil)
    if self.margin then
      self.mplot:ClearAllPoints()
      self.mplot:SetPoint("BOTTOMLEFT", 8, y)
      self.mplot:SetPoint("RIGHT", self, "RIGHT", -8, 0)
      self.mplot:SetHeight(ns.MARGIN_H - 18)
      self.mlabel:ClearAllPoints()
      self.mlabel:SetPoint("BOTTOMLEFT", 10, y + ns.MARGIN_H - 16)
      y = y + ns.MARGIN_H
    end

    self.current:SetShown(o.footerCurrent)
    self.listed:SetShown(o.footerCurrent)
    if o.footerCurrent then
      local t = TREND[h.trend] or TREND.stable
      self.current:ClearAllPoints()
      self.current:SetPoint("BOTTOMLEFT", 10, y)
      self.current:SetText("Current: " .. ns.Money(h.current) .. "  " .. ns.Hex(t[2]) .. t[1] .. "|r")
      self.listed:ClearAllPoints()
      self.listed:SetPoint("BOTTOMRIGHT", -10, y)
      self.listed:SetText(h.listed and ("Listed: " .. (BreakUpLargeNumbers and BreakUpLargeNumbers(h.listed) or h.listed)) or "")
      y = y + 16
    end
    self.stats:SetShown(o.footerStats)
    if o.footerStats then
      self.stats:ClearAllPoints()
      self.stats:SetPoint("BOTTOMLEFT", 10, y)
      self.stats:SetText(string.format("Avg %s   Min %s   Max %s", ns.Money(h.avg), ns.Money(h.min), ns.Money(h.max)))
      y = y + 16
    end

    self.plot:ClearAllPoints()
    self.plot:SetPoint("TOPLEFT", 6, -30)
    self.plot:SetPoint("BOTTOMRIGHT", -8, y + 2)
    -- Tooltip blocks have a known size; the plots are drawn at sizes worked
    -- out here, never read back from the tooltip.
    if self.fixedW then
      self.plot.pgfW, self.plot.pgfH = self.fixedW - 14, self.fixedH - 30 - (y + 2)
      self.mplot.pgfW, self.mplot.pgfH = self.fixedW - 16, ns.MARGIN_H - 18
    else
      self.plot.pgfW, self.plot.pgfH, self.mplot.pgfW, self.mplot.pgfH = nil, nil, nil, nil
    end
    self:Draw()
  end

  function b:Draw()
    if self.data then
      ns.Render(self.plot, self.data, ns.Options())
    end
    if ns.RenderMargin then
      ns.RenderMargin(self.mplot, self.margin, true)
    end
  end

  ns.blocks[#ns.blocks + 1] = b
  return b
end

-- Redraw every visible block when a setting changes.
ns.OnSettingChanged(function()
  for _, b in ipairs(ns.blocks) do
    if b:IsShown() and b.data and not b.isPreview then
      b:Layout()
    end
  end
end)

---------------------------------------------------------------------------
-- Tooltip integration
---------------------------------------------------------------------------
local tooltipBlocks = {}

local function Hide(tooltip)
  tooltip.pgfAdded = nil
  local b = tooltipBlocks[tooltip]
  if b then
    b.data = nil
    b:Hide()
  end
end

local function ModifierOK()
  local show = ns.Get("show")
  if show == "shift" then return IsShiftKeyDown() end
  if show == "alt" then return IsAltKeyDown() end
  return true
end

local function OnItem(tooltip, early)
  if tooltip.pgfAdded or not tooltip.GetItem or not tooltip:GetName() then return end
  if (ns.Get("position") == "afterPrice") ~= early then return end
  if not ns.Get("enabled") or not ModifierOK() then return end

  local ok, _, link = pcall(tooltip.GetItem, tooltip)
  if not ok or not link or ns.IsSecret(link) then return end
  local hist = ns.GetHistory(link, nil, nil, true)
  if not hist then return end
  tooltip.pgfAdded = true

  ns.lastLink = link
  if ns.NoteViewed then ns.NoteViewed(link) end
  if ns.OnLastItem then ns.OnLastItem() end

  local name = tooltip:GetName()
  local sample = _G[name .. "TextLeft2"] or _G[name .. "TextLeft1"]
  local fh
  if sample then
    local _, size = sample:GetFont()
    fh = size
  end
  if not fh or ns.IsSecret(fh) then fh = 12 end
  local height = BLOCK_H + ns.BlockExtra(link)
  local lines = math.ceil((height + 6) / (fh + 2))

  tooltip:AddLine(" ")
  tooltip:AddLine("|T" .. SPACER .. ":1:" .. BLOCK_W .. "|t") -- an invisible line that sets the tooltip's minimum width
  local firstIdx = tooltip:NumLines()
  for _ = 2, lines do tooltip:AddLine(" ") end

  local b = tooltipBlocks[tooltip]
  if not b then
    b = ns.CreateBlock(tooltip)
    tooltipBlocks[tooltip] = b
  end
  b:SetFrameLevel(tooltip:GetFrameLevel() + 2)
  b:ClearAllPoints()
  b.fixedW, b.fixedH = BLOCK_W, height
  b:SetSize(b.fixedW, b.fixedH)
  b:SetPoint("TOPLEFT", _G[name .. "TextLeft" .. firstIdx], "TOPLEFT", 0, 3)
  b:Show()
  b:SetData(hist, link)
  tooltip:Show()
end

local function Allowed(tooltip)
  return tooltip == GameTooltip or tooltip == ItemRefTooltip
end

local function Hook(early)
  local TDP = rawget(_G, "TooltipDataProcessor")
  if TDP and TDP.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TDP.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip)
      if Allowed(tooltip) then ns.SafeCall("tooltip", OnItem, tooltip, early) end
    end)
  else
    GameTooltip:HookScript("OnTooltipSetItem", function(tt) ns.SafeCall("tooltip", OnItem, tt, early) end)
    ItemRefTooltip:HookScript("OnTooltipSetItem", function(tt) ns.SafeCall("tooltip", OnItem, tt, early) end)
  end
end

for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
  tt:HookScript("OnTooltipCleared", Hide)
  tt:HookScript("OnHide", Hide)
end

-- "Near the top" registers now, before most add-ons add their tooltip lines;
-- "Bottom" registers once the world is up, after them.
Hook(true)

local function RefreshTooltip(tt)
  if not tt:IsShown() then return end
  local _, link = tt:GetItem()
  if not link then return end
  if tt.RefreshData then
    tt:RefreshData()
    return
  end
  local owner = tt:GetOwner()
  local onEnter = owner and owner.GetScript and owner:GetScript("OnEnter")
  if onEnter and owner:IsMouseOver() then
    onEnter(owner)
  end
end

local lateHooked = false
ns.On("PLAYER_ENTERING_WORLD", function()
  if lateHooked then return end
  lateHooked = true
  Hook(false)
end)
ns.On("MODIFIER_STATE_CHANGED", function()
  if ns.Get("show") ~= "always" then
    RefreshTooltip(GameTooltip)
  end
end)

---------------------------------------------------------------------------
-- Auctionator's own tooltip graph
---------------------------------------------------------------------------
-- Newer Auctionator builds draw a small price graph under item tooltips, with
-- no setting for it. It shows the same data as ours, so it is hidden each
-- time Auctionator shows it (Auctionator's files are not changed).
local function AuctionatorGraphFrame()
  local g = rawget(_G, "AuctionatorPriceGraph")
  return type(g) == "table" and g.tooltipFrame or nil
end

local auctionatorHooked = false
local function HookAuctionatorGraph()
  local g = rawget(_G, "AuctionatorPriceGraph")
  if auctionatorHooked or type(g) ~= "table" or type(g.ShowTooltipGraph) ~= "function" then return end
  auctionatorHooked = true
  hooksecurefunc(g, "ShowTooltipGraph", function()
    if ns.Get("hideAuctionatorGraph") then
      local f = AuctionatorGraphFrame()
      if f then f:Hide() end
    end
  end)
end

HookAuctionatorGraph()
ns.On("PLAYER_LOGIN", HookAuctionatorGraph)
ns.OnSettingChanged(function(key)
  if (key == nil or key == "hideAuctionatorGraph") and ns.Get("hideAuctionatorGraph") then
    local f = AuctionatorGraphFrame()
    if f then f:Hide() end
  end
end)
