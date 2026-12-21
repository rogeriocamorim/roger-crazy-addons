local ADDON, ns = ...

ns.defaults = {
  enabled = true,
  days = 7,             -- 3, 7, 14 or 30
  minDays = 2,          -- days with data needed before the graph shows
  show = "always",      -- "always", "shift" or "alt"
  position = "bottom",  -- "bottom" or "afterPrice" (near the top, best effort)
  lineColor = "cyan",   -- "cyan" or "gold"

  drawLine = true,
  drawFill = true,
  drawDots = true,
  drawAvg = true,
  drawGrid = true,
  drawBand = false,     -- shaded band from each day's low to its high
  drawQty = false,      -- faint bars of how many were listed

  footerStats = true,
  footerCurrent = true,

  altClick = true,       -- Alt+click an item opens the price history window
  historyRange = 30,     -- "24h", "48h" (per scan), 7, 14, 30 or "all" in the history window

  watchMark = true,      -- say "Watched" on the tooltip card of watched items
  watchSort = "change",  -- "change" (biggest drop first) or "name"

  dealPct = 20,          -- % below the 7-day average that counts as a deal
  highPct = 20,          -- % above the 7-day average that counts as a good time to sell
  dealTag = true,        -- Deal / High tag on the tooltip graph
  dealBrowse = true,     -- highlight deals in the auction house browse list
  dealAlert = true,      -- chat alert for deals while browsing
  dealSound = true,      -- play a sound with the alert
  alertScope = "watched", -- "watched" or "all" items alert

  historyTab = "price",  -- "price" or "margin" in the history window
  craftSort = "today",   -- craft list order: "today" (profit now) or "avg" (7-day average)
  footerCraft = true,    -- craft cost / profit line on the tooltip graph of crafted items
  marginTooltip = false, -- small margin graph on the tooltip of crafted items
  hideAuctionatorGraph = true, -- hide Auctionator's own small graph under item tooltips
}

local listeners = {}

local function DB()
  PriceGraphForeverDB = PriceGraphForeverDB or {}
  return PriceGraphForeverDB
end
ns.DB = DB

function ns.Get(key)
  local v = DB()[key]
  if v == nil then
    return ns.defaults[key]
  end
  return v
end

local function Fire(key, value)
  for _, fn in ipairs(listeners) do
    pcall(fn, key, value)
  end
end

function ns.Set(key, value)
  DB()[key] = value
  Fire(key, value)
end

function ns.OnSettingChanged(fn)
  listeners[#listeners + 1] = fn
end

function ns.ResetSettings()
  local db = DB()
  for key in pairs(ns.defaults) do
    db[key] = nil
  end
  Fire()
end

-- A snapshot of every setting, for drawing.
function ns.Options()
  local t = {}
  for key in pairs(ns.defaults) do
    t[key] = ns.Get(key)
  end
  return t
end
