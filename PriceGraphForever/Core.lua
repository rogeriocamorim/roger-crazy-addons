local ADDON, ns = ...

ns.DAYS = 7

local function db()
  PriceGraphForeverDB = PriceGraphForeverDB or {}
  if PriceGraphForeverDB.enabled == nil then
    PriceGraphForeverDB.enabled = true
  end
  return PriceGraphForeverDB
end

function ns.IsEnabled()
  return db().enabled
end

-- Auctionator's database key for an item link (falls back to the plain item ID).
local function KeyFromLink(link)
  local A = rawget(_G, "Auctionator")
  if A and A.Utilities and type(A.Utilities.BasicDBKeyFromLink) == "function" then
    local ok, key = pcall(A.Utilities.BasicDBKeyFromLink, link)
    if ok and key then
      return key
    end
  end
  local id = link and link:match("item:(%d+)")
  return id
end

local function Today(newestDay)
  local A = rawget(_G, "Auctionator")
  local day0 = A and A.Constants and A.Constants.SCAN_DAY_0
  if type(day0) == "number" then
    return math.floor((time() - day0) / 86400)
  end
  return newestDay
end

-- Returns { today = n, points = { {day, low, high, qty}, ... } } sorted oldest first,
-- covering the last ns.DAYS days, or nil if fewer than 2 days have data.
function ns.GetHistory(link)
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
  local first = today - (ns.DAYS - 1)

  local points = {}
  for _, e in ipairs(entries) do
    local day = e.rawDay
    local low = e.minSeen or e.maxSeen
    local high = e.maxSeen or e.minSeen
    if type(day) == "number" and day >= first and day <= today and low then
      points[#points + 1] = { day = day, low = low, high = math.max(high, low), qty = e.available }
    end
  end

  if #points < 2 then
    return nil
  end

  table.sort(points, function(a, b) return a.day < b.day end)
  return { today = today, first = first, points = points }
end

SLASH_PRICEGRAPHFOREVER1 = "/pgf"
SlashCmdList.PRICEGRAPHFOREVER = function()
  local d = db()
  d.enabled = not d.enabled
  print("|cffffd200PriceGraphForever|r: tooltip graph " .. (d.enabled and "|cff20ff20on|r" or "|cffff4040off|r"))
end
