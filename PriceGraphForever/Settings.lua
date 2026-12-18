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
  historyRange = 30,     -- 7, 14, 30 or "all" in the history window

  watchMark = true,      -- say "Watched" on the tooltip card of watched items
  watchSort = "change",  -- "change" (biggest drop first) or "name"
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
