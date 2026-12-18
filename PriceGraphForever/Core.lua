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
function ns.ShortMoney(copper)
  copper = math.floor(copper + 0.5)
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
local function KeyFromLink(link)
  local A = rawget(_G, "Auctionator")
  if A and A.Utilities and type(A.Utilities.BasicDBKeyFromLink) == "function" then
    local ok, key = pcall(A.Utilities.BasicDBKeyFromLink, link)
    if ok and key then
      return key
    end
  end
  return link and link:match("item:(%d+)")
end

local function Today(newestDay)
  local A = rawget(_G, "Auctionator")
  local day0 = A and A.Constants and A.Constants.SCAN_DAY_0
  if type(day0) == "number" then
    return math.floor((time() - day0) / 86400)
  end
  return newestDay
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
-- configured number of days, or nil when fewer than minDays days have data.
function ns.GetHistory(link, days, minDays)
  days = days or ns.Get("days")
  minDays = minDays or ns.Get("minDays")
  local A = rawget(_G, "Auctionator")
  if not (link and A and A.Database and type(A.Database.GetPriceHistory) == "function") then
    return nil
  end
  local key = KeyFromLink(link)
  if not key then
    return nil
  end
  local ok, entries = pcall(A.Database.GetPriceHistory, A.Database, key)
  if not ok or type(entries) ~= "table" or #entries == 0 then
    return nil
  end

  local newest
  for _, e in ipairs(entries) do
    if type(e.rawDay) == "number" and (not newest or e.rawDay > newest) then
      newest = e.rawDay
    end
  end
  local today = Today(newest)
  if not today then
    return nil
  end
  local first = today - (days - 1)

  local points = {}
  for _, e in ipairs(entries) do
    local day = e.rawDay
    local low = e.minSeen or e.maxSeen
    local high = e.maxSeen or e.minSeen
    if type(day) == "number" and day >= first and day <= today and low then
      points[#points + 1] = { day = day, low = low, high = math.max(high, low), qty = e.available }
    end
  end
  if #points < math.max(2, minDays) then
    return nil
  end
  table.sort(points, function(a, b) return a.day < b.day end)
  return ns.Summarize({ today = today, first = first, days = days, points = points })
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
  elseif cmd == "help" then
    Print("/pgf opens the settings window")
    Print("/pgf toggle turns the tooltip graph on or off")
    Print("/pgf reset restores the default settings")
  else
    ns.ToggleOptions()
  end
end
