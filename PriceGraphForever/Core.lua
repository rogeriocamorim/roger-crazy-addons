local ADDON, ns = ...

---------------------------------------------------------------------------
-- Money formatting
---------------------------------------------------------------------------
function ns.Money(copper)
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

-- Axis label: the largest denomination only.
-- A value the client hides from add-ons in secure code (newer clients).
function ns.IsSecret(v)
  local f = rawget(_G, "issecretvalue")
  return f ~= nil and f(v) == true
end

-- Size to draw a plot at: the size set by the addon when known (tooltips,
-- where the client hides frame sizes), else the frame's size; nil if hidden.
function ns.PlotSize(f)
  if f.pgfW then return f.pgfW, f.pgfH end
  local w, h = f:GetSize()
  if ns.IsSecret(w) or ns.IsSecret(h) then return nil end
  return w, h
end

function ns.ShortMoney(copper)
  copper = math.floor(copper + 0.5)
  if copper < 0 then
    return "-" .. ns.ShortMoney(-copper)
  end
  if copper >= 10000 then
    local g = copper / 10000
    local text = g >= 10 and string.format("%d", g) or (string.format("%.1f", g):gsub("%.0$", ""))
    return text .. "|cffffd700g|r"
  elseif copper >= 100 then
    return math.floor(copper / 100) .. "|cffc7c7cfs|r"
  end
  return copper .. "|cffeda55fc|r"
end

---------------------------------------------------------------------------
-- Price history from Auctionator
---------------------------------------------------------------------------
function ns.KeyFromLink(link)
  local A = rawget(_G, "Auctionator")
  if A and A.Utilities and type(A.Utilities.BasicDBKeyFromLink) == "function" then
    local ok, key = pcall(A.Utilities.BasicDBKeyFromLink, link)
    if ok and key then
      return key
    end
  end
  return link and link:match("item:(%d+)")
end

-- Auctionator's day number for today (its scan days), or nil.
function ns.Today()
  local A = rawget(_G, "Auctionator")
  local day0 = A and A.Constants and A.Constants.SCAN_DAY_0
  if type(day0) == "number" then
    return math.floor((time() - day0) / 86400)
  end
  return nil
end

-- Auctionator's raw history entries for a key (empty table when none).
function ns.AuctionatorEntries(key)
  local A = rawget(_G, "Auctionator")
  if not (key and A and A.Database and type(A.Database.GetPriceHistory) == "function") then
    return {}
  end
  local ok, entries = pcall(A.Database.GetPriceHistory, A.Database, key)
  return (ok and type(entries) == "table") and entries or {}
end

-- Every known day for an item: day -> { low, high, qty }, from Auctionator,
-- then filled with this addon's own snapshot for days Auctionator dropped.
function ns.GetDays(link)
  local key = link and ns.KeyFromLink(link)
  if not key then return nil end
  local map = {}
  for _, e in ipairs(ns.AuctionatorEntries(key)) do
    local low = e.minSeen or e.maxSeen
    if type(e.rawDay) == "number" and low then
      map[e.rawDay] = { low = low, high = math.max(e.maxSeen or low, low), qty = e.available }
    end
  end
  local snap = ns.DB().snap and ns.DB().snap[key]
  if snap then
    for day, v in pairs(snap) do
      day = tonumber(day)
      if day and not map[day] and v[1] then
        map[day] = { low = v[1], high = v[2] or v[1], qty = v[3] }
      end
    end
  end
  return map, key
end

-- Adds avg/min/max/current/listed/trend/change to a history table.
function ns.Summarize(hist)
  local sum, mn, mx = 0, math.huge, 0
  for _, p in ipairs(hist.points) do
    sum = sum + p.low
    mn = math.min(mn, p.low)
    mx = math.max(mx, p.low)
  end
  hist.avg = sum / #hist.points
  hist.min, hist.max = mn, mx
  local first, last = hist.points[1], hist.points[#hist.points]
  hist.current = last.low
  hist.listed = last.qty
  hist.change = first.low > 0 and (last.low - first.low) / first.low or 0
  local diff = (hist.current - hist.avg) / hist.avg
  hist.trend = (diff > 0.05 and "rising") or (diff < -0.05 and "falling") or "stable"
  return hist
end

-- { today, first, points = { {day, low, high, qty}, ... }, avg, ... } for the
-- given number of days (or "all"), or nil when fewer than minDays days have data.
-- allowOne: also return a single day (the tooltip shows it with a hint).
function ns.GetHistory(link, days, minDays, allowOne)
  days = days or ns.Get("days")
  minDays = minDays or ns.Get("minDays")
  local map = ns.GetDays(link)
  if not map then return nil end

  local newest, oldest
  for day in pairs(map) do
    if not newest or day > newest then newest = day end
    if not oldest or day < oldest then oldest = day end
  end
  if not newest then return nil end
  local today = ns.Today() or newest
  if days == "all" then
    days = math.max(2, today - oldest + 1)
  end
  local first = today - (days - 1)

  local points = {}
  for day, v in pairs(map) do
    if day >= first and day <= today then
      points[#points + 1] = { day = day, low = v.low, high = v.high, qty = v.qty }
    end
  end
  if #points < math.max(2, minDays) and not (allowOne and #points == 1) then
    return nil
  end
  table.sort(points, function(a, b) return a.day < b.day end)
  return ns.Summarize({ today = today, first = first, days = days, points = points })
end

-- Auctionator's current price and its age in days for a link (either may be nil).
function ns.CurrentPrice(link)
  local api = rawget(_G, "Auctionator") and Auctionator.API and Auctionator.API.v1
  if not api then return nil end
  local price, age
  if type(api.GetAuctionPriceByItemLink) == "function" then
    local ok, v = pcall(api.GetAuctionPriceByItemLink, ADDON, link)
    if ok then price = v end
  end
  if type(api.GetAuctionAgeByItemLink) == "function" then
    local ok, v = pcall(api.GetAuctionAgeByItemLink, ADDON, link)
    if ok then age = v end
  end
  return price, age
end

-- Pull an item link (or "item:ID") out of slash command text.
function ns.LinkFromText(text)
  if not text then return nil end
  local link = text:match("(|c%x+|Hitem:.-|h.-|h|r)") or text:match("(|Hitem:.-|h.-|h)")
  if link then return link end
  local id = tonumber(text:match("^%s*(%d+)%s*$"))
  if id then
    local _, l = GetItemInfo(id)
    return l or ("item:" .. id)
  end
  return nil
end

-- Made-up prices for the settings preview when no item has been seen yet.
function ns.SampleHistory(days)
  local today = 1000
  local first = today - days + 1
  local points = {}
  for d = first, today do
    local t = d - first
    if days <= 7 or t % 6 ~= 4 then
      local low = 2200 + math.floor(math.sin(t * 0.9) * 450 + (t % 3) * 130)
      points[#points + 1] = { day = d, low = low, high = low + 300 + (t % 4) * 90, qty = 700 + (t * 37) % 800 }
    end
  end
  return ns.Summarize({ today = today, first = first, days = days, points = points, sample = true })
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function Print(msg)
  print("|cffffd100PriceGraphForever|r: " .. msg)
end

SLASH_PRICEGRAPHFOREVER1 = "/pgf"
SLASH_PRICEGRAPHFOREVER2 = "/pricegraph"
SlashCmdList.PRICEGRAPHFOREVER = function(msg)
  local cmd = (msg or ""):lower():match("^%s*(%S*)")
  if cmd == "toggle" then
    ns.Set("enabled", not ns.Get("enabled"))
    Print("tooltip graph " .. (ns.Get("enabled") and "|cff5fd068on|r" or "|cffff9a3coff|r"))
  elseif cmd == "reset" then
    ns.ResetSettings()
    Print("settings reset to defaults")
  elseif cmd == "item" then
    local link = ns.LinkFromText((msg or ""):match("^%s*%S+%s*(.*)$"))
    if link then
      ns.ShowHistory(link)
    else
      Print("usage: /pgf item <shift-click an item, or an item ID>")
    end
  elseif cmd == "watch" or cmd == "w" then
    local rest = (msg or ""):match("^%s*%S+%s*(.*)$")
    local link = ns.LinkFromText(rest)
    if link then
      ns.ToggleWatch(link)
    else
      ns.ToggleWatchlist()
    end
  elseif cmd == "craft" or cmd == "crafts" then
    ns.ShowCrafts()
  elseif cmd == "help" then
    Print("/pgf opens the settings window")
    Print("/pgf item <item> opens an item's price history (or Alt+click the item)")
    Print("/pgf watch opens the watchlist; /pgf watch <item> watches or unwatches an item")
    Print("/pgf craft opens the craft margins (what is worth crafting now)")
    Print("/pgf toggle turns the tooltip graph on or off")
    Print("/pgf reset restores the default settings")
  else
    ns.ToggleOptions()
  end
end
