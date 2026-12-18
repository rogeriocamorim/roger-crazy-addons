local ADDON, ns = ...

-- Small flat widgets in the Halo style: window, sidebar nav, cards, switches,
-- segmented choices and buttons.
local W = {}
ns.W = W

local WHITE = "Interface\\Buttons\\WHITE8X8"
local CIRCLE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
W.WHITE, W.CIRCLE = WHITE, CIRCLE

-- Every control that shows a setting; refreshed when any setting changes.
W.controls = {}
ns.OnSettingChanged(function()
  for _, c in ipairs(W.controls) do
    c:Refresh()
  end
end)

function W.Fill(frame, color, layer, sub)
  local t = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
  t:SetTexture(WHITE)
  t:SetAllPoints()
  ns.SetColor(t, color)
  return t
end

function W.Border(frame, color)
  local e = frame.pgfBorder
  if not e then
    e = {}
    for i = 1, 4 do
      e[i] = frame:CreateTexture(nil, "BORDER")
      e[i]:SetTexture(WHITE)
    end
    e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT"); e[1]:SetHeight(1)
    e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT"); e[2]:SetHeight(1)
    e[3]:SetPoint("TOPLEFT", 0, -1); e[3]:SetPoint("BOTTOMLEFT", 0, 1); e[3]:SetWidth(1)
    e[4]:SetPoint("TOPRIGHT", 0, -1); e[4]:SetPoint("BOTTOMRIGHT", 0, 1); e[4]:SetWidth(1)
    frame.pgfBorder = e
  end
  for i = 1, 4 do
    ns.SetColor(e[i], color)
  end
end

function W.Shadow(frame)
  local s = ns.C.shadow
  for i = 1, 4 do
    local t = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    t:SetTexture(WHITE)
    t:SetVertexColor(s[1], s[2], s[3], 0.16)
    t:SetPoint("TOPLEFT", -i * 2, i * 2)
    t:SetPoint("BOTTOMRIGHT", i * 2, -i * 2)
  end
end

local function HoverWash(button, layer)
  local h = W.Fill(button, ns.C.hover, layer or "ARTWORK")
  h:Hide()
  button:HookScript("OnEnter", function() h:Show() end)
  button:HookScript("OnLeave", function() h:Hide() end)
  return h
end

function W.CloseButton(parent)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(26, 26)
  HoverWash(b, "BACKGROUND")
  for i = 1, 2 do
    local l = b:CreateLine(nil, "ARTWORK")
    l:SetTexture(WHITE)
    l:SetThickness(1.5)
    ns.SetColor(l, ns.C.textDim)
    if i == 1 then
      l:SetStartPoint("TOPLEFT", b, 8, -8)
      l:SetEndPoint("BOTTOMRIGHT", b, -8, 8)
    else
      l:SetStartPoint("TOPRIGHT", b, -8, -8)
      l:SetEndPoint("BOTTOMLEFT", b, 8, 8)
    end
  end
  return b
end

function W.Window(name, width, height, title, subtitle, keepOnEscape)
  local f = CreateFrame("Frame", name, UIParent)
  f:SetSize(width, height)
  f:SetPoint("CENTER")
  f:SetFrameStrata("DIALOG")
  f:SetToplevel(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:SetClampedToScreen(true)
  W.Shadow(f)
  W.Fill(f, ns.C.window)
  W.Border(f, ns.C.border)

  local bar = CreateFrame("Frame", nil, f)
  bar:SetPoint("TOPLEFT")
  bar:SetPoint("TOPRIGHT")
  bar:SetHeight(44)
  bar:EnableMouse(true)
  bar:RegisterForDrag("LeftButton")
  bar:SetScript("OnDragStart", function() f:StartMoving() end)
  bar:SetScript("OnDragStop", function()
    f:StopMovingOrSizing()
    if f.OnMoved then f:OnMoved() end
  end)

  local t = ns.Text(bar, "semibold", 16, ns.C.text)
  t:SetPoint("LEFT", 16, 0)
  t:SetText(title)
  if subtitle then
    local s = ns.Text(bar, "regular", 12, ns.C.textMuted)
    s:SetPoint("LEFT", t, "RIGHT", 10, -1)
    s:SetText(subtitle)
  end

  local div = bar:CreateTexture(nil, "ARTWORK")
  div:SetTexture(WHITE)
  div:SetHeight(1)
  div:SetPoint("BOTTOMLEFT")
  div:SetPoint("BOTTOMRIGHT")
  ns.SetColor(div, ns.C.divider)

  local close = W.CloseButton(bar)
  close:SetPoint("RIGHT", -10, 0)
  close:SetScript("OnClick", function() f:Hide() end)

  f.bar = bar
  if name and not keepOnEscape then
    tinsert(UISpecialFrames, name)
  end
  f:Hide()
  return f
end

-- Sidebar navigation. items = { {key, label}, ... }
function W.Nav(parent, items, onSelect)
  local nav = { buttons = {} }
  for i, it in ipairs(items) do
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(32)
    b:SetPoint("TOPLEFT", 10, -12 - (i - 1) * 34)
    b:SetPoint("RIGHT", parent, "RIGHT", -10, 0)
    b.sel = W.Fill(b, ns.C.selected)
    HoverWash(b)
    b.bar = b:CreateTexture(nil, "OVERLAY")
    b.bar:SetTexture(WHITE)
    b.bar:SetPoint("TOPLEFT")
    b.bar:SetPoint("BOTTOMLEFT")
    b.bar:SetWidth(2)
    ns.SetColor(b.bar, ns.C.accent)
    b.text = ns.Text(b, "medium", 13)
    b.text:SetPoint("LEFT", 14, 0)
    b.text:SetText(it[2])
    b.key = it[1]
    b:SetScript("OnClick", function() nav:Select(it[1]) end)
    nav.buttons[i] = b
  end

  function nav:Select(key)
    for _, b in ipairs(self.buttons) do
      local on = b.key == key
      b.sel:SetShown(on)
      b.bar:SetShown(on)
      ns.SetColor(b.text, on and ns.C.text or ns.C.textDim)
    end
    onSelect(key)
  end

  return nav
end

-- A card: panel ground, 1px border, optional title, rows stacked top to bottom.
function W.Card(parent, title)
  local c = CreateFrame("Frame", nil, parent)
  W.Fill(c, ns.C.panel)
  W.Border(c, ns.C.border)
  c.y = -12
  if title then
    local t = ns.Text(c, "semibold", 14, ns.C.text)
    t:SetPoint("TOPLEFT", 14, -12)
    t:SetText(title)
    c.y = -40
  end

  function c:Add(widget, height)
    widget:SetPoint("TOPLEFT", self, "TOPLEFT", 14, self.y)
    widget:SetPoint("RIGHT", self, "RIGHT", -14, 0)
    widget:SetHeight(height)
    self.y = self.y - height - 4
    self:SetHeight(-self.y + 10)
  end

  c:SetHeight(40)
  return c
end

-- Muted wrapping note inside a card.
function W.Note(parent, text)
  local f = CreateFrame("Frame", nil, parent)
  local fs = ns.Text(f, "regular", 11, ns.C.textMuted)
  fs:SetPoint("TOPLEFT")
  fs:SetPoint("RIGHT")
  fs:SetJustifyV("TOP")
  fs:SetWordWrap(true)
  fs:SetText(text)
  return f
end

-- Pill switch bound to a boolean setting.
function W.Toggle(parent, label, key, desc)
  local row = CreateFrame("Button", nil, parent)

  local l = ns.Text(row, "medium", 12, ns.C.text)
  l:SetPoint("TOPLEFT", 0, desc and -3 or -7)
  l:SetText(label)
  if desc then
    local d = ns.Text(row, "regular", 11, ns.C.textMuted)
    d:SetPoint("TOPLEFT", l, "BOTTOMLEFT", 0, -3)
    d:SetPoint("RIGHT", row, "RIGHT", -48, 0)
    d:SetText(desc)
  end

  local sw = CreateFrame("Frame", nil, row)
  sw:SetSize(34, 18)
  sw:SetPoint("TOPRIGHT", 0, desc and -6 or -4)
  local L = sw:CreateTexture(nil, "ARTWORK")
  L:SetTexture(CIRCLE); L:SetSize(18, 18); L:SetPoint("LEFT")
  local R = sw:CreateTexture(nil, "ARTWORK")
  R:SetTexture(CIRCLE); R:SetSize(18, 18); R:SetPoint("RIGHT")
  local M = sw:CreateTexture(nil, "ARTWORK")
  M:SetTexture(WHITE); M:SetPoint("TOPLEFT", 9, 0); M:SetPoint("BOTTOMRIGHT", -9, 0)
  local knob = sw:CreateTexture(nil, "OVERLAY")
  knob:SetTexture(CIRCLE)
  knob:SetSize(14, 14)

  function row:Refresh()
    local on = ns.Get(key) and true or false
    local c = on and ns.C.accent or ns.C.track
    ns.SetColor(L, c); ns.SetColor(R, c); ns.SetColor(M, c)
    knob:ClearAllPoints()
    if on then
      knob:SetPoint("RIGHT", sw, "RIGHT", -2, 0)
    else
      knob:SetPoint("LEFT", sw, "LEFT", 2, 0)
    end
    ns.SetColor(knob, on and ns.C.onAccent or ns.C.text)
  end

  row:SetScript("OnClick", function()
    ns.Set(key, not ns.Get(key))
    PlaySound(SOUNDKIT and SOUNDKIT.U_CHAT_SCROLL_BUTTON or 1115)
  end)
  row:Refresh()
  W.controls[#W.controls + 1] = row
  return row
end

-- Segmented choice bound to a setting. options = { {value, text}, ... }
function W.Segmented(parent, label, key, options)
  local row = CreateFrame("Frame", nil, parent)
  local l = ns.Text(row, "medium", 12, ns.C.text)
  l:SetPoint("TOPLEFT", 0, -2)
  l:SetText(label)

  local group = CreateFrame("Frame", nil, row)
  group:SetPoint("TOPLEFT", 0, -22)
  group:SetPoint("RIGHT")
  group:SetHeight(26)
  W.Fill(group, ns.C.control)
  W.Border(group, ns.C.border)

  row.buttons = {}
  for i, o in ipairs(options) do
    local b = CreateFrame("Button", nil, group)
    b.sel = W.Fill(b, ns.C.selected)
    HoverWash(b)
    b.text = ns.Text(b, "medium", 12)
    b.text:SetPoint("CENTER")
    b.text:SetText(o[2])
    b.value = o[1]
    b:SetScript("OnClick", function()
      ns.Set(key, o[1])
      PlaySound(SOUNDKIT and SOUNDKIT.U_CHAT_SCROLL_BUTTON or 1115)
    end)
    row.buttons[i] = b
  end

  local function Layout(w)
    if not w or w <= 0 then return end
    local bw = w / #options
    for i, b in ipairs(row.buttons) do
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", group, "TOPLEFT", (i - 1) * bw, 0)
      b:SetSize(bw, 26)
    end
  end
  group:SetScript("OnSizeChanged", function(_, w) Layout(w) end)

  function row:Refresh()
    local v = ns.Get(key)
    for _, b in ipairs(self.buttons) do
      local on = b.value == v
      b.sel:SetShown(on)
      ns.SetColor(b.text, on and ns.C.accent or ns.C.textDim)
    end
  end

  row:Refresh()
  W.controls[#W.controls + 1] = row
  return row
end

function W.Button(parent, text, onClick, width)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(width or 150, 28)
  W.Fill(b, ns.C.control)
  W.Border(b, ns.C.border)
  HoverWash(b)
  local t = ns.Text(b, "medium", 12)
  t:SetPoint("CENTER")
  t:SetText(text)
  b.text = t
  b:SetScript("OnClick", onClick)
  return b
end
