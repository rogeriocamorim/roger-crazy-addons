local ADDON, ns = ...

local WHITE = "Interface\\Buttons\\WHITE8X8"
local CIRCLE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"

local GOLD = { 1, 0.82, 0 }
local CREAM = { 0.85, 0.78, 0.6 }
local CYAN = { 0.25, 0.9, 0.95 }

local PLOT_LINES = 8        -- blank tooltip lines reserved for the plot
local Y_LABEL_W = 34        -- room for price labels on the left
local X_LABEL_H = 14        -- room for weekday labels at the bottom
local TOP_PAD = 4

---------------------------------------------------------------------------
-- Formatting
---------------------------------------------------------------------------
local function Money(copper)
  copper = math.floor((copper or 0) + 0.5)
  local g = math.floor(copper / 10000)
  local s = math.floor(copper / 100) % 100
  local c = copper % 100
  local out = {}
  if g > 0 then out[#out + 1] = g .. "|cffffd700g|r" end
  if s > 0 or (g > 0 and c > 0) then out[#out + 1] = s .. "|cffc7c7cfs|r" end
  if c > 0 or #out == 0 then out[#out + 1] = c .. "|cffeda55fc|r" end
  return table.concat(out, " ")
end

-- Short axis label: the largest denomination only.
local function ShortMoney(copper)
  copper = math.floor(copper + 0.5)
  if copper >= 10000 then
    local g = copper / 10000
    return (g >= 10 and string.format("%d", g) or string.format("%.1f", g):gsub("%.0$", "")) .. "|cffffd700g|r"
  elseif copper >= 100 then
    return math.floor(copper / 100) .. "|cffc7c7cfs|r"
  end
  return copper .. "|cffeda55fc|r"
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
-- Graph widget (one per tooltip)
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

local function CreateWidget(tooltip)
  local w = {}

  local box = CreateFrame("Frame", nil, tooltip, BackdropTemplateMixin and "BackdropTemplate" or nil)
  box:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
                    insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  box:SetBackdropBorderColor(GOLD[1] * 0.75, GOLD[2] * 0.75, GOLD[3] * 0.4, 0.9)
  box:Hide()
  w.box = box

  local plot = CreateFrame("Frame", nil, tooltip)
  plot:Hide()
  w.plot = plot
  w.tex, w.lines, w.fonts = {}, {}, {}

  plot:SetScript("OnSizeChanged", function() if w.data then ns.Draw(w) end end)
  return w
end

local function Tex(w, layer, sub)
  local t = Acquire(w.tex, function() return w.plot:CreateTexture(nil, "ARTWORK") end)
  t:SetDrawLayer(layer or "ARTWORK", sub or 0)
  t:SetTexture(WHITE)
  t:ClearAllPoints()
  return t
end

local function Line(w, x1, y1, x2, y2, thick, r, g, b, a, sub)
  local l = Acquire(w.lines, function() return w.plot:CreateLine(nil, "ARTWORK") end)
  l:SetDrawLayer("ARTWORK", sub or 0)
  l:SetTexture(WHITE)
  l:SetVertexColor(r, g, b, a or 1)
  l:SetThickness(thick)
  l:SetStartPoint("BOTTOMLEFT", w.plot, x1, y1)
  l:SetEndPoint("BOTTOMLEFT", w.plot, x2, y2)
  return l
end

local function Label(w, text, point, x, y, justify)
  local f = Acquire(w.fonts, function()
    local fs = w.plot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    return fs
  end)
  f:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
  f:ClearAllPoints()
  f:SetPoint(point, w.plot, "BOTTOMLEFT", x, y)
  f:SetJustifyH(justify or "CENTER")
  f:SetText(text)
  return f
end

function ns.Draw(w)
  ReleaseAll(w.tex); ReleaseAll(w.lines); ReleaseAll(w.fonts)
  local data = w.data
  local W, H = w.plot:GetSize()
  if not data or not W or W < 60 or H < 30 then return end

  local pts = data.points
  local left, bottom = Y_LABEL_W, X_LABEL_H
  local pw, ph = W - left - 4, H - bottom - TOP_PAD

  -- Y range with nice ticks
  local lo, hi = math.huge, 0
  for _, p in ipairs(pts) do
    lo = math.min(lo, p.low); hi = math.max(hi, p.low)
  end
  lo = math.min(lo, data.avg); hi = math.max(hi, data.avg)
  if hi == lo then lo, hi = lo * 0.9, hi * 1.1 + 1 end
  local step = NiceStep(hi - lo, 4)
  local yMin = math.floor(lo / step) * step
  local yMax = math.ceil(hi / step) * step
  if yMax == yMin then yMax = yMin + step end

  local function X(day) return left + (day - data.first) / (ns.DAYS - 1) * pw end
  local function Y(v) return bottom + (v - yMin) / (yMax - yMin) * ph end

  -- Horizontal grid + price labels
  local v = yMin
  while v <= yMax + 0.5 do
    local y = Y(v)
    local g = Tex(w, "BACKGROUND", 1)
    g:SetVertexColor(1, 1, 1, 0.08)
    g:SetPoint("BOTTOMLEFT", w.plot, "BOTTOMLEFT", left, y)
    g:SetSize(pw, 1)
    Label(w, ShortMoney(v), "RIGHT", left - 4, y, "RIGHT")
    v = v + step
  end

  -- Vertical grid + weekday labels
  local now = time()
  for d = data.first, data.today do
    local x = X(d)
    local g = Tex(w, "BACKGROUND", 1)
    g:SetVertexColor(1, 1, 1, 0.08)
    g:SetPoint("BOTTOMLEFT", w.plot, "BOTTOMLEFT", x, bottom)
    g:SetSize(1, ph)
    Label(w, date("%a", now - (data.today - d) * 86400), "BOTTOM", x, 0)
  end

  -- Filled area under the price line (thin vertical strips)
  local STRIP = 2
  for i = 1, #pts - 1 do
    local a, b = pts[i], pts[i + 1]
    local x1, x2 = X(a.day), X(b.day)
    local y1, y2 = Y(a.low), Y(b.low)
    local x = x1
    while x < x2 do
      local t = (x + STRIP / 2 - x1) / (x2 - x1)
      local yy = y1 + (y2 - y1) * math.min(1, t)
      local s = Tex(w, "ARTWORK", 0)
      s:SetVertexColor(CYAN[1], CYAN[2], CYAN[3], 0.18)
      s:SetPoint("BOTTOMLEFT", w.plot, "BOTTOMLEFT", x, bottom)
      s:SetSize(math.min(STRIP, x2 - x), math.max(1, yy - bottom))
      x = x + STRIP
    end
  end

  -- Dashed 7-day average line
  local ay = Y(data.avg)
  local x = left
  while x < left + pw do
    local dash = Tex(w, "ARTWORK", 2)
    dash:SetVertexColor(CREAM[1], CREAM[2], CREAM[3], 0.7)
    dash:SetPoint("BOTTOMLEFT", w.plot, "BOTTOMLEFT", x, ay)
    dash:SetSize(math.min(4, left + pw - x), 1)
    x = x + 7
  end

  -- Price line
  for i = 1, #pts - 1 do
    local a, b = pts[i], pts[i + 1]
    Line(w, X(a.day), Y(a.low), X(b.day), Y(b.low), 2, CYAN[1], CYAN[2], CYAN[3], 1, 3)
  end

  -- Dots
  for _, p in ipairs(pts) do
    local px, py = X(p.day), Y(p.low)
    local ring = Tex(w, "OVERLAY", 4)
    ring:SetTexture(CIRCLE)
    ring:SetVertexColor(0, 0, 0, 0.85)
    ring:SetSize(9, 9)
    ring:SetPoint("CENTER", w.plot, "BOTTOMLEFT", px, py)
    local dot = Tex(w, "OVERLAY", 5)
    dot:SetTexture(CIRCLE)
    dot:SetVertexColor(1, 0.97, 0.85, 1)
    dot:SetSize(6, 6)
    dot:SetPoint("CENTER", w.plot, "BOTTOMLEFT", px, py)
  end
end

---------------------------------------------------------------------------
-- Tooltip integration
---------------------------------------------------------------------------
local widgets = {}

local function Hide(tooltip)
  tooltip.pgfAdded = nil
  local w = widgets[tooltip]
  if w then
    w.data = nil
    w.box:Hide()
    w.plot:Hide()
  end
end

local function TextLeft(tooltip, i)
  return _G[tooltip:GetName() .. "TextLeft" .. i]
end

local function Summarize(hist)
  local sum, mn, mx = 0, math.huge, 0
  for _, p in ipairs(hist.points) do
    sum = sum + p.low
    mn = math.min(mn, p.low)
    mx = math.max(mx, p.low)
  end
  hist.avg = sum / #hist.points
  hist.min, hist.max = mn, mx
  local last = hist.points[#hist.points]
  hist.current = last.low
  hist.listed = last.qty
  local diff = (hist.current - hist.avg) / hist.avg
  hist.trend = (diff > 0.05 and "|cff20ff20Rising|r") or (diff < -0.05 and "|cffff4040Falling|r") or "Stable"
  return hist
end

local function OnItem(tooltip)
  if tooltip.pgfAdded or not ns.IsEnabled() or not tooltip.GetItem or not tooltip:GetName() then return end
  local _, link = tooltip:GetItem()
  if not link then return end
  local hist = ns.GetHistory(link)
  if not hist then return end
  tooltip.pgfAdded = true
  Summarize(hist)

  local cr, cg, cb = CREAM[1], CREAM[2], CREAM[3]
  tooltip:AddLine(" ")
  tooltip:AddLine("Auction Price History (" .. ns.DAYS .. " Days)", GOLD[1], GOLD[2], GOLD[3])
  local titleIdx = tooltip:NumLines()
  for _ = 1, PLOT_LINES do tooltip:AddLine(" ") end
  local plotLast = tooltip:NumLines()
  tooltip:AddLine(string.format("%d-Day Avg: %s  |  Min: %s  |  Max: %s",
    ns.DAYS, Money(hist.avg), Money(hist.min), Money(hist.max)), cr, cg, cb)
  tooltip:AddDoubleLine("Current: " .. Money(hist.current) .. " (" .. hist.trend .. ")",
    hist.listed and ("Listed: " .. (BreakUpLargeNumbers and BreakUpLargeNumbers(hist.listed) or hist.listed)) or " ", cr, cg, cb, cr, cg, cb)
  local footerIdx = tooltip:NumLines()

  local w = widgets[tooltip]
  if not w then
    w = CreateWidget(tooltip)
    widgets[tooltip] = w
  end
  w.data = hist

  local title, firstBlank = TextLeft(tooltip, titleIdx), TextLeft(tooltip, titleIdx + 1)
  local lastBlank, footer = TextLeft(tooltip, plotLast), TextLeft(tooltip, footerIdx)

  w.box:ClearAllPoints()
  w.box:SetPoint("TOPLEFT", title, "TOPLEFT", -6, 7)
  w.box:SetPoint("BOTTOM", footer, "BOTTOM", 0, -6)
  w.box:SetPoint("RIGHT", tooltip, "RIGHT", -4, 0)
  w.box:SetFrameLevel(tooltip:GetFrameLevel() + 1)
  w.box:Show()

  w.plot:ClearAllPoints()
  w.plot:SetPoint("TOPLEFT", firstBlank, "TOPLEFT", 0, 0)
  w.plot:SetPoint("BOTTOM", lastBlank, "BOTTOM", 0, 0)
  w.plot:SetPoint("RIGHT", tooltip, "RIGHT", -12, 0)
  w.plot:SetFrameLevel(tooltip:GetFrameLevel() + 2)
  w.plot:Show()

  tooltip:Show()
  ns.Draw(w)
end

local hookedClear = {}
local function Watch(tooltip)
  if not tooltip or hookedClear[tooltip] then return end
  hookedClear[tooltip] = true
  tooltip:HookScript("OnTooltipCleared", Hide)
  tooltip:HookScript("OnHide", Hide)
end

local function Allowed(tooltip)
  return tooltip == GameTooltip or tooltip == ItemRefTooltip
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function()
  Watch(GameTooltip)
  Watch(ItemRefTooltip)
  local TDP = rawget(_G, "TooltipDataProcessor")
  if TDP and TDP.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TDP.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip)
      if Allowed(tooltip) then OnItem(tooltip) end
    end)
  else
    GameTooltip:HookScript("OnTooltipSetItem", OnItem)
    ItemRefTooltip:HookScript("OnTooltipSetItem", OnItem)
  end
end)
