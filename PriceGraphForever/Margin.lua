local ADDON, ns = ...

-- Drawing for crafting margins: the margin graph and the weekday chart.
local C, W = ns.C, ns.W
local WHITE, CIRCLE = W.WHITE, W.CIRCLE

local function Tools(plot, field)
  local pool = plot[field]
  if not pool then
    pool = { tex = {}, lines = {}, fonts = {} }
    plot[field] = pool
  end
  local function Acquire(list, create)
    list.used = (list.used or 0) + 1
    local obj = list[list.used]
    if not obj then
      obj = create()
      list[list.used] = obj
    end
    obj:Show()
    return obj
  end
  local function Release()
    for _, list in pairs(pool) do
      for i = 1, #list do list[i]:Hide() end
      list.used = 0
    end
  end
  local function Tex(layer, sub, path)
    local t = Acquire(pool.tex, function() return plot:CreateTexture(nil, "ARTWORK") end)
    t:SetDrawLayer(layer, sub or 0)
    t:SetTexture(path or WHITE)
    t:SetVertexColor(1, 1, 1, 1)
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
  local function Label(text, point, x, y, color)
    local f = Acquire(pool.fonts, function() return ns.Text(plot, "regular", 10, C.textMuted) end)
    ns.SetColor(f, color or C.textMuted)
    f:ClearAllPoints()
    f:SetPoint(point, plot, "BOTTOMLEFT", x, y)
    f:SetText(text)
    return f
  end
  return Release, Tex, Line, Label
end

local function NiceStep(range, ticks)
  local raw = range / ticks
  if raw <= 0 then return 1 end
  local mag = 10 ^ math.floor(math.log10(raw))
  local n = raw / mag
  local step = (n <= 1 and 1) or (n <= 2 and 2) or (n <= 5 and 5) or 10
  return math.max(1, step * mag)
end

-- m from ns.GetMargin; compact = no labels (tooltip sparkline)
function ns.RenderMargin(plot, m, compact)
  local Release, Tex, Line, Label = Tools(plot, "pgfMargin")
  Release()
  plot.pgfGeom = nil
  if not m then return end
  local Wd, Ht = ns.PlotSize(plot)
  if not Wd or Wd < 60 or not Ht or Ht < 24 then return end

  local o = ns.Options()
  local priceC = (o.lineColor == "gold") and C.accent or C.cyan
  local pts = m.points
  local days = m.today - m.first + 1
  local left = compact and 2 or 40
  local bottom = compact and 2 or 14
  local top = 4
  local pw, ph = Wd - left - 6, Ht - bottom - top

  local lo, hi = 0, 0
  for _, p in ipairs(pts) do
    lo = math.min(lo, p.profit, p.cost)
    hi = math.max(hi, p.price, p.cost, p.profit)
  end
  if hi == lo then hi = lo + 1 end
  local step = NiceStep(hi - lo, compact and 2 or math.max(4, math.floor(ph / 35)))
  local yMin = math.floor(lo / step) * step
  local yMax = math.ceil(hi / step) * step
  if not compact then
    -- Two-coin labels (2s 5c), or a minus sign, need a wider margin
    local _, wideTop = ns.AxisMoney(yMax, step)
    local _, wideBottom = ns.AxisMoney(yMin, step)
    left = (wideTop or wideBottom) and 58 or 40
    pw = Wd - left - 6
  end

  local function X(day) return left + (day - m.first) / math.max(1, days - 1) * pw end
  local function Y(v) return bottom + (v - yMin) / (yMax - yMin) * ph end
  plot.pgfGeom = { X = X, Y = Y, bottom = bottom, ph = ph, data = m }

  if not compact then
    local v = yMin
    while v <= yMax + 0.5 do
      local g = Tex("BACKGROUND", 1)
      ns.SetColor(g, C.rowLine)
      g:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", left, Y(v))
      g:SetSize(pw, 1)
      Label((ns.AxisMoney(v, step)), "RIGHT", left - 5, Y(v))
      v = v + step
    end
    local maxLabels = math.max(4, math.floor(pw / 48))
    local every = (days <= 7 and 1) or math.max(1, math.ceil(days / maxLabels))
    local now = time()
    for d = m.first, m.today do
      if (m.today - d) % every == 0 then
        Label(date(days <= 7 and "%a" or "%d/%m", now - (m.today - d) * 86400), "BOTTOM", X(d), 0)
      end
    end
  end

  -- Zero line (dashed)
  local zy = Y(0)
  local x = left
  while x < left + pw do
    local dash = Tex("ARTWORK", 2)
    ns.SetColor(dash, C.textDim, 0.6)
    dash:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", x, zy)
    dash:SetSize(math.min(4, left + pw - x), 1)
    x = x + 7
  end

  -- Profit bars
  local bw = math.max(2, math.min(12, pw / math.max(1, days) * 0.6))
  for _, p in ipairs(pts) do
    local b = Tex("ARTWORK", 1)
    ns.SetColor(b, p.profit >= 0 and C.success or C.warning, 0.5)
    local y1, y2 = Y(0), Y(p.profit)
    b:SetPoint("BOTTOM", plot, "BOTTOMLEFT", X(p.day), math.min(y1, y2))
    b:SetSize(bw, math.max(1, math.abs(y2 - y1)))
  end

  -- Craft cost and AH price lines
  for i = 1, #pts - 1 do
    local a, b = pts[i], pts[i + 1]
    Line(X(a.day), Y(a.cost), X(b.day), Y(b.cost), compact and 1 or 1.5, C.textDim, 0.9, 3)
    Line(X(a.day), Y(a.price), X(b.day), Y(b.price), compact and 1.5 or 2, priceC, 1, 4)
  end

  if not compact then
    for _, p in ipairs(pts) do
      -- price dot
      local ring = Tex("OVERLAY", 4, CIRCLE)
      ring:SetVertexColor(0, 0, 0, 0.85)
      ring:SetSize(9, 9)
      ring:SetPoint("CENTER", plot, "BOTTOMLEFT", X(p.day), Y(p.price))
      local dot = Tex("OVERLAY", 5, CIRCLE)
      ns.SetColor(dot, C.text)
      dot:SetSize(6, 6)
      dot:SetPoint("CENTER", plot, "BOTTOMLEFT", X(p.day), Y(p.price))
      -- cost dot: hollow when some reagent price was carried over
      local cr = Tex("OVERLAY", 4, CIRCLE)
      ns.SetColor(cr, C.textDim)
      cr:SetSize(7, 7)
      cr:SetPoint("CENTER", plot, "BOTTOMLEFT", X(p.day), Y(p.cost))
      if p.est then
        local hole = Tex("OVERLAY", 5, CIRCLE)
        ns.SetColor(hole, C.panel, 1)
        hole:SetSize(4, 4)
        hole:SetPoint("CENTER", plot, "BOTTOMLEFT", X(p.day), Y(p.cost))
      end
    end
  end
end

-- prof from ns.HourProfile: six bars (4-hour blocks) around a zero line,
-- green below the day's average price, orange above.
function ns.RenderHours(plot, prof)
  local Release, Tex, _, Label = Tools(plot, "pgfHours")
  Release()
  if not prof then return end
  local Wd, Ht = ns.PlotSize(plot)
  if not Wd or Wd < 100 or not Ht or Ht < 30 then return end
  local bottom = 14
  local ph = Ht - bottom - 2
  local mid = bottom + ph / 2
  local maxV = 0.02
  for i = 1, 6 do
    if prof.blocks[i] then maxV = math.max(maxV, math.abs(prof.blocks[i])) end
  end
  local zero = Tex("ARTWORK", 0)
  ns.SetColor(zero, C.textDim, 0.5)
  zero:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", 0, mid)
  zero:SetSize(Wd, 1)
  local slot = Wd / 6
  local bw = math.max(6, math.min(28, slot * 0.4))
  for i = 1, 6 do
    local cx = (i - 0.5) * slot
    local v = prof.blocks[i]
    if v then
      local h = math.max(1, math.abs(v) / maxV * (ph / 2))
      local b = Tex("ARTWORK", 1)
      ns.SetColor(b, v < 0 and C.success or C.warning, 0.8)
      if v < 0 then
        b:SetPoint("TOP", plot, "BOTTOMLEFT", cx, mid)
      else
        b:SetPoint("BOTTOM", plot, "BOTTOMLEFT", cx, mid)
      end
      b:SetSize(bw, h)
    end
    local color = C.textMuted
    if prof.ready and i == prof.cheap then color = C.success end
    if prof.ready and i == prof.dear then color = C.warning end
    Label(((i - 1) * 4) .. "h", "BOTTOM", cx, 0, color)
  end
end

-- prof from ns.WeekdayProfile: two bars per weekday (craft cost, AH price).
function ns.RenderWeekday(plot, prof)
  local Release, Tex, _, Label = Tools(plot, "pgfWeek")
  Release()
  if not prof then return end
  local Wd, Ht = ns.PlotSize(plot)
  if not Wd or Wd < 100 or not Ht or Ht < 40 then return end

  local o = ns.Options()
  local priceC = (o.lineColor == "gold") and C.accent or C.cyan
  local bottom, top = 16, 4
  local ph = Ht - bottom - top
  local maxV = 0
  for i = 1, 7 do
    maxV = math.max(maxV, prof.price[i] or 0, prof.cost[i] or 0)
  end
  if maxV <= 0 then return end
  local slot = Wd / 7
  local bw = math.max(4, math.min(16, slot * 0.28))
  for i = 1, 7 do
    local cx = (i - 0.5) * slot
    if prof.cost[i] then
      local b = Tex("ARTWORK", 1)
      ns.SetColor(b, C.textDim, 0.75)
      b:SetPoint("BOTTOMRIGHT", plot, "BOTTOMLEFT", cx - 1, bottom)
      b:SetSize(bw, math.max(1, prof.cost[i] / maxV * ph))
    end
    if prof.price[i] then
      local b = Tex("ARTWORK", 1)
      ns.SetColor(b, priceC, 0.85)
      b:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", cx + 1, bottom)
      b:SetSize(bw, math.max(1, prof.price[i] / maxV * ph))
    end
    local color = C.textMuted
    if prof.ready and i == prof.buyDay then color = C.success end
    if prof.ready and i == prof.sellDay then color = C.accent end
    Label(ns.WEEKDAYS[i], "BOTTOM", cx, 0, color)
  end
end
