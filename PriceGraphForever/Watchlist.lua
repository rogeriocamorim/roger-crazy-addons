local ADDON, ns = ...

-- Watched items and the small watchlist panel.
local C, W = ns.C, ns.W

local ROW_H = 30
local MAX_ROWS = 10
local PANEL_W = 340

---------------------------------------------------------------------------
-- Data
---------------------------------------------------------------------------
local watchListeners = {}

local function List()
  local db = ns.DB()
  db.watch = db.watch or {}
  return db.watch
end

local function KeyOf(link)
  return link and link:match("item:(%d+)")
end

function ns.IsWatched(link)
  local key = KeyOf(link)
  return key and List()[key] ~= nil or false
end

local function Changed()
  for _, fn in ipairs(watchListeners) do pcall(fn) end
end

function ns.OnWatchChanged(fn)
  watchListeners[#watchListeners + 1] = fn
end

function ns.SetWatched(link, on)
  local key = KeyOf(link)
  if not key then return end
  if on then
    List()[key] = { link = link, added = time() }
  else
    List()[key] = nil
  end
  Changed()
end

function ns.ToggleWatch(link)
  local on = not ns.IsWatched(link)
  ns.SetWatched(link, on)
  local name = link:match("%[(.-)%]") or ("item " .. (KeyOf(link) or "?"))
  print("|cffffd100PriceGraphForever|r: " .. (on and "watching " or "stopped watching ") .. name)
  return on
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------
local function BuildEntries()
  local entries = {}
  for key, w in pairs(List()) do
    local link = w.link
    local hist = ns.GetHistory(link, 7, 2)
    local price = ns.CurrentPrice(link)
    price = price or (hist and hist.current)
    local vsAvg = (hist and price and hist.avg > 0) and (price - hist.avg) / hist.avg or nil
    entries[#entries + 1] = {
      key = key,
      link = link,
      name = link:match("%[(.-)%]") or GetItemInfo(tonumber(key)) or ("Item " .. key),
      price = price,
      vsAvg = vsAvg,
    }
  end
  if ns.Get("watchSort") == "name" then
    table.sort(entries, function(a, b) return a.name < b.name end)
  else
    table.sort(entries, function(a, b)
      local x, y = a.vsAvg or math.huge, b.vsAvg or math.huge
      if x == y then return a.name < b.name end
      return x < y
    end)
  end
  return entries
end

local panel, rows, emptyText, offset, entries = nil, {}, nil, 0, {}

local function Draw()
  if not (panel and panel:IsShown()) then return end
  local n = #entries
  offset = math.max(0, math.min(offset, n - MAX_ROWS))
  local shown = math.min(n, MAX_ROWS)
  for i = 1, MAX_ROWS do
    local row, e = rows[i], entries[i + offset]
    if i <= shown and e then
      row.entry = e
      row.icon:SetTexture((GetItemIcon and GetItemIcon(tonumber(e.key))) or 134400)
      local color = e.link:match("^(|c%x+)") or ns.Hex(C.text)
      row.name:SetText(color .. e.name .. "|r")
      row.price:SetText(e.price and ns.Money(e.price) or "|cff8f8778no data|r")
      if e.vsAvg then
        local pct = math.floor(e.vsAvg * 100 + 0.5)
        local cc = (pct > 0 and C.warning) or (pct < 0 and C.success) or C.textDim
        row.change:SetText(ns.Hex(cc) .. (pct > 0 and "+" or "") .. pct .. "%|r")
      else
        row.change:SetText("|cff8f8778-|r")
      end
      row:Show()
    else
      row.entry = nil
      row:Hide()
    end
  end
  emptyText:SetShown(n == 0)
  local listH = n == 0 and 50 or shown * ROW_H
  panel.list:SetHeight(listH)
  panel:SetHeight(78 + listH + 12)
  panel.count:SetText(n > MAX_ROWS and string.format("%d-%d of %d", offset + 1, offset + shown, n) or (n .. (n == 1 and " item" or " items")))
end

local function Refresh()
  if not (panel and panel:IsShown()) then return end
  entries = BuildEntries()
  Draw()
end
ns.RefreshWatchlist = Refresh

---------------------------------------------------------------------------
-- Panel
---------------------------------------------------------------------------
local function CreateRow(parent, i)
  local row = CreateFrame("Button", nil, parent)
  row:SetHeight(ROW_H)
  row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
  row:SetPoint("RIGHT")
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

  local hover = W.Fill(row, C.hover, "ARTWORK")
  hover:Hide()
  local line = row:CreateTexture(nil, "BORDER")
  line:SetTexture(W.WHITE)
  line:SetHeight(1)
  line:SetPoint("BOTTOMLEFT")
  line:SetPoint("BOTTOMRIGHT")
  ns.SetColor(line, C.rowLine)

  row.icon = row:CreateTexture(nil, "OVERLAY")
  row.icon:SetSize(20, 20)
  row.icon:SetPoint("LEFT", 6, 0)
  row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  row.change = ns.Text(row, "semibold", 12, C.textDim)
  row.change:SetPoint("RIGHT", -8, 0)
  row.change:SetJustifyH("RIGHT")
  row.change:SetWidth(46)
  row.price = ns.Text(row, "regular", 12, C.text)
  row.price:SetPoint("RIGHT", row.change, "LEFT", -8, 0)
  row.price:SetJustifyH("RIGHT")
  row.name = ns.Text(row, "medium", 12, C.text)
  row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
  row.name:SetPoint("RIGHT", row.price, "LEFT", -8, 0)
  row.name:SetWordWrap(false)

  row:SetScript("OnEnter", function(self)
    hover:Show()
    if self.entry then
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:SetHyperlink(self.entry.link)
      GameTooltip:AddLine("Click: price history   Right-click: stop watching", 0.56, 0.53, 0.47)
      GameTooltip:AddLine("Shift+click: search the auction house", 0.56, 0.53, 0.47)
      GameTooltip:Show()
    end
  end)
  row:SetScript("OnLeave", function()
    hover:Hide()
    GameTooltip:Hide()
  end)
  row:SetScript("OnClick", function(self, button)
    if not self.entry then return end
    if button == "RightButton" then
      ns.SetWatched(self.entry.link, false)
      GameTooltip:Hide()
    elseif IsShiftKeyDown() then
      ns.SearchAH({ ns.ItemName(self.entry.link) })
    else
      ns.ShowHistory(self.entry.link)
    end
  end)
  return row
end

local function Build()
  panel = W.Window("PriceGraphForeverWatchlist", PANEL_W, 200, "Watchlist", nil, true)
  panel:SetFrameStrata("MEDIUM")

  local pos = ns.DB().watchPos
  if pos then
    panel:ClearAllPoints()
    panel:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  else
    panel:ClearAllPoints()
    panel:SetPoint("RIGHT", UIParent, "RIGHT", -60, 60)
  end
  function panel:OnMoved()
    local p, _, rp, x, y = self:GetPoint()
    ns.DB().watchPos = { p, rp, x, y }
  end

  -- Column header: count + sort choice
  local head = CreateFrame("Frame", nil, panel)
  head:SetPoint("TOPLEFT", 12, -50)
  head:SetPoint("RIGHT", -12, 0)
  head:SetHeight(22)
  panel.count = ns.Text(head, "regular", 11, C.textMuted)
  panel.count:SetPoint("LEFT")

  local function SortButton(value, label, anchor)
    local b = CreateFrame("Button", nil, head)
    b:SetSize(56, 20)
    b.text = ns.Text(b, "medium", 11, C.textDim)
    b.text:SetPoint("CENTER")
    b.text:SetText(label)
    b:SetScript("OnClick", function() ns.Set("watchSort", value) end)
    function b:Refresh()
      ns.SetColor(self.text, ns.Get("watchSort") == value and C.accent or C.textMuted)
    end
    b:Refresh()
    W.controls[#W.controls + 1] = b
    return b
  end
  local byName = SortButton("name", "Name")
  byName:SetPoint("RIGHT")
  local byChange = SortButton("change", "Change")
  byChange:SetPoint("RIGHT", byName, "LEFT", -2, 0)
  local sortLabel = ns.Text(head, "regular", 11, C.textMuted)
  sortLabel:SetPoint("RIGHT", byChange, "LEFT", -4, 0)
  sortLabel:SetText("Sort:")

  local list = CreateFrame("Frame", nil, panel)
  panel.list = list
  list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -6)
  list:SetPoint("RIGHT", -12, 0)
  list:SetHeight(ROW_H * MAX_ROWS)
  for i = 1, MAX_ROWS do
    rows[i] = CreateRow(list, i)
  end
  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(_, delta)
    offset = offset - delta
    Draw()
  end)

  emptyText = ns.Text(list, "regular", 12, C.textMuted)
  emptyText:SetPoint("TOPLEFT", 4, -6)
  emptyText:SetPoint("RIGHT", -4, 0)
  emptyText:SetWordWrap(true)
  emptyText:SetText("Nothing watched yet. Alt+click an item and press Watch, or type /pgf watch and shift-click an item.")

  panel:SetScript("OnShow", function()
    ns.DB().watchShown = true
    Refresh()
  end)
  panel:SetScript("OnHide", function()
    ns.DB().watchShown = false
  end)

  -- Refresh now and then while open, and after the auction house closes
  -- (Auctionator saves a scan's prices a moment after it finishes).
  C_Timer.NewTicker(30, function() ns.SafeCall("watchlist", Refresh) end)
end

function ns.ToggleWatchlist()
  if not panel then Build() end
  panel:SetShown(not panel:IsShown())
end

ns.OnWatchChanged(Refresh)
ns.OnSettingChanged(function(key)
  if key == nil or key == "watchSort" then Refresh() end
end)

ns.On("PLAYER_LOGIN", function()
  if ns.DB().watchShown then
    ns.ToggleWatchlist()
  end
end)
ns.On("AUCTION_HOUSE_CLOSED", function()
  ns.After(3, "watchlist", Refresh)
end)
