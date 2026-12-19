local ADDON, ns = ...

-- Recipes the player knows (recorded from open profession windows), what
-- they cost to craft, and how the margin moves over time.
local C = ns.C
local AH_CUT = 0.05   -- the auction house keeps 5% of a sale
ns.AH_CUT = AH_CUT

local recipeListeners = {}
function ns.OnRecipesChanged(fn) recipeListeners[#recipeListeners + 1] = fn end

local function Recipes()
  local db = ns.DB()
  db.recipes = db.recipes or {}
  return db.recipes
end
ns.Recipes = Recipes

function ns.RecipeFor(link)
  local key = link and ns.KeyFromLink(link)
  local r = key and Recipes()[key]
  if r and ns.FixRecipeLinks then ns.FixRecipeLinks(r) end
  return r
end

---------------------------------------------------------------------------
-- Recording recipes
---------------------------------------------------------------------------
local function Store(link, minMade, maxMade, reagents, prof)
  local key = ns.KeyFromLink(link)
  if not key or #reagents == 0 then return false end
  minMade = minMade or 1
  maxMade = maxMade or minMade
  Recipes()[key] = { link = link, made = math.max(1, (minMade + maxMade) / 2), reagents = reagents, prof = prof }
  return true
end

local function ScanTradeSkills()
  if not (GetNumTradeSkills and GetTradeSkillItemLink) then return 0 end
  local prof = GetTradeSkillLine and GetTradeSkillLine()
  local stored = 0
  for i = 1, GetNumTradeSkills() do
    local _, kind = GetTradeSkillInfo(i)
    if kind and kind ~= "header" and kind ~= "subheader" then
      local link = GetTradeSkillItemLink(i)
      if link and link:find("item:", 1, true) then
        local reagents, complete = {}, true
        for r = 1, GetTradeSkillNumReagents(i) do
          local _, _, count = GetTradeSkillReagentInfo(i, r)
          local rlink = GetTradeSkillReagentItemLink(i, r)
          if not (rlink and count) then complete = false break end
          reagents[#reagents + 1] = { link = rlink, count = count }
        end
        if complete and Store(link, GetTradeSkillNumMade(i), select(2, GetTradeSkillNumMade(i)), reagents, prof) then
          stored = stored + 1
        end
      end
    end
  end
  return stored
end

-- Enchanting (the craft window): only recipes that make an item (oils, rods...)
local function ScanCrafts()
  if not (GetNumCrafts and GetCraftItemLink) then return 0 end
  local prof = GetCraftDisplaySkillLine and GetCraftDisplaySkillLine()
  local stored = 0
  for i = 1, GetNumCrafts() do
    local _, _, kind = GetCraftInfo(i)
    if kind ~= "header" then
      local link = GetCraftItemLink(i)
      if link and link:find("item:", 1, true) then
        local reagents, complete = {}, true
        for r = 1, GetCraftNumReagents(i) do
          local _, _, count = GetCraftReagentInfo(i, r)
          local rlink = GetCraftReagentItemLink(i, r)
          if not (rlink and count) then complete = false break end
          reagents[#reagents + 1] = { link = rlink, count = count }
        end
        if complete and Store(link, 1, 1, reagents, prof) then
          stored = stored + 1
        end
      end
    end
  end
  return stored
end

-- WoW Forever only has the modern profession API (C_TradeSkillUI); the
-- classic calls are used when a client has them.
local CLASSIC = GetTradeSkillLine and GetNumTradeSkills and true

local function Call(fn, ...)
  if not fn then return end
  local ok, a, b = pcall(fn, ...)
  if ok then return a, b end
end

-- Item link for an item ID, or "item:ID" until the client has the item cached.
local function LinkForID(id)
  if not id then return nil end
  local link = select(2, GetItemInfo(id))
  if not link and C_Item and C_Item.RequestLoadItemDataByID then
    pcall(C_Item.RequestLoadItemDataByID, id)
  end
  return link or ("item:" .. id)
end
ns.LinkForID = LinkForID

-- Someone else's profession (a chat link, guild, NPC crafting) is not recorded.
local function Foreign()
  local T = C_TradeSkillUI
  for _, fn in ipairs({ T and T.IsTradeSkillLinked, T and T.IsTradeSkillGuild, T and T.IsNPCCrafting, rawget(_G, "IsTradeSkillLinked") }) do
    if fn and Call(fn) then return true end
  end
end

local function ModernProfession()
  local base = C_TradeSkillUI and Call(C_TradeSkillUI.GetBaseProfessionInfo)
  if type(base) ~= "table" then return nil end
  for _, name in ipairs({ base.professionName, base.parentProfessionName }) do
    if name and name ~= "" then return name end
  end
end

local function ScanModern()
  local T = C_TradeSkillUI
  if not (T and T.GetRecipeInfo and T.GetRecipeSchematic) then return 0 end
  local prof = ModernProfession()
  local ids = Call(T.GetAllRecipeIDs)
  if type(ids) ~= "table" or #ids == 0 then ids = Call(T.GetFilteredRecipeIDs) end
  local stored = 0
  for _, id in ipairs(type(ids) == "table" and ids or {}) do
    local info = Call(T.GetRecipeInfo, id)
    local sch = info and info.learned and Call(T.GetRecipeSchematic, id, false)
    if sch and sch.outputItemID then
      local reagents, complete = {}, true
      for _, slot in ipairs(sch.reagentSlotSchematics or {}) do
        local r = slot.reagents and slot.reagents[1]
        if slot.required ~= false then
          if r and r.itemID then
            reagents[#reagents + 1] = { link = LinkForID(r.itemID), count = slot.quantityRequired or 1 }
          else
            complete = false
          end
        end
      end
      if complete and Store(LinkForID(sch.outputItemID), sch.quantityMin, sch.quantityMax, reagents, prof) then
        stored = stored + 1
      end
    end
  end
  return stored, prof
end

local announced = {}
local pending
local function Scan(which)
  if pending then return end
  pending = true
  C_Timer.After(0.5, function()
    pending = nil
    if Foreign() then return end
    local scan = (which == "craft" and ScanCrafts) or (CLASSIC and ScanTradeSkills) or ScanModern
    local ok, n, prof = pcall(scan)
    if not ok then return end
    if CLASSIC and which ~= "craft" then prof = GetTradeSkillLine() end
    if (n or 0) > 0 then
      if prof and not announced[prof] then
        announced[prof] = true
        print(string.format("|cffffd100PriceGraphForever|r: read %d %s recipes for crafting margins", n, prof))
      end
      for _, fn in ipairs(recipeListeners) do pcall(fn) end
    end
  end)
end

-- Unknown event names raise an error on some clients, so each one is tried.
for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "TRADE_SKILL_LIST_UPDATE",
  "TRADE_SKILL_DATA_SOURCE_CHANGED", "NEW_RECIPE_LEARNED", "CRAFT_SHOW", "CRAFT_UPDATE" }) do
  ns.On(e, function(event)
    Scan(event:find("^CRAFT") and "craft" or "trade")
  end)
end

-- Upgrades "item:ID" placeholders to full links once the client knows the item.
function ns.FixRecipeLinks(recipe)
  local function Fix(link)
    if link and not link:find("|H", 1, true) then
      local id = tonumber(link:match("item:(%d+)"))
      local full = id and select(2, GetItemInfo(id))
      return full or link
    end
    return link
  end
  recipe.link = Fix(recipe.link)
  for _, rg in ipairs(recipe.reagents or {}) do rg.link = Fix(rg.link) end
end

-- Names of a recipe's reagents (uncached items are left out).
function ns.ReagentNames(recipe)
  local names = {}
  for _, rg in ipairs(recipe and recipe.reagents or {}) do
    names[#names + 1] = ns.ItemName(rg.link)
  end
  return names
end

-- Searches the auction house for the reagents of the recipe that makes link.
function ns.SearchReagents(link)
  local recipe = ns.RecipeFor(link)
  if recipe then ns.SearchAH(ns.ReagentNames(recipe)) end
end

function ns.RecipeCount()
  local n = 0
  for _ in pairs(Recipes()) do n = n + 1 end
  return n
end

---------------------------------------------------------------------------
-- Prices
---------------------------------------------------------------------------
-- A reagent's price now: the cheaper of the auction house and a merchant.
local function NowPrice(link)
  local ah = ns.CurrentPrice(link)
  local v = ns.VendorBuyPrice(link)
  if ah and v then return math.min(ah, v) end
  return ah or v
end

-- { cost (per item made), price, profit (after the AH cut) } now; nil fields when unknown.
function ns.CraftNow(recipe)
  local cost = 0
  for _, rg in ipairs(recipe.reagents) do
    local p = NowPrice(rg.link)
    if not p then cost = nil break end
    cost = cost + p * rg.count
  end
  cost = cost and cost / recipe.made
  local price = ns.CurrentPrice(recipe.link)
  local profit = (cost and price) and (price * (1 - AH_CUT) - cost) or nil
  return { cost = cost, price = price, profit = profit }
end

-- Tooltip footer for a crafted item: left "Craft cost 18s 40c", right
-- "Profit +5s 70c (+28%)"; nil when the item has no recorded recipe.
function ns.CraftParts(link)
  local recipe = ns.RecipeFor(link)
  if not recipe then return nil end
  local now = ns.CraftNow(recipe)
  if not now.cost then
    return "Craft cost: reagent prices missing", ""
  end
  local right = ""
  if now.profit then
    local c = now.profit >= 0 and C.success or C.warning
    local pct = now.cost > 0 and math.floor(now.profit / now.cost * 100 + 0.5) or 0
    right = "Profit " .. ns.Hex(c) .. (now.profit >= 0 and "+" or "-") .. ns.Money(math.abs(now.profit))
      .. ns.Hex(c) .. " (" .. (pct >= 0 and "+" or "") .. pct .. "%)|r"
  end
  return "Craft cost " .. ns.Money(now.cost), right
end

---------------------------------------------------------------------------
-- Margin over time
---------------------------------------------------------------------------
local function Prepare(recipe)
  local data = {}
  for i, rg in ipairs(recipe.reagents) do
    local map = ns.GetDays(rg.link) or {}
    local sorted = {}
    for d in pairs(map) do sorted[#sorted + 1] = d end
    table.sort(sorted)
    data[i] = { map = map, sorted = sorted, vendor = ns.VendorBuyPrice(rg.link) }
  end
  return data
end

-- A reagent's price on day d, or on the nearest earlier scanned day (estimated).
local function PriceOn(r, d)
  local v = r.map[d]
  if v then return v.low, false end
  local best
  for _, day in ipairs(r.sorted) do
    if day < d then best = day else break end
  end
  if best then return r.map[best].low, true end
  return nil
end

local function CostOn(recipe, data, d)
  local total, est = 0, false
  for i, rg in ipairs(recipe.reagents) do
    local r = data[i]
    local p, e = PriceOn(r, d)
    if r.vendor and (not p or r.vendor < p) then p, e = r.vendor, false end
    if not p then return nil end
    total = total + p * rg.count
    est = est or e
  end
  return total / recipe.made, est
end

-- { today, first, days, points = { {day, price, cost, profit, est} }, avgProfit, recipe }
function ns.GetMargin(link, days)
  local recipe = ns.RecipeFor(link)
  if not recipe then return nil end
  local pmap = ns.GetDays(recipe.link)
  if not pmap or not next(pmap) then return nil, recipe end

  local newest, oldest
  for d in pairs(pmap) do
    if not newest or d > newest then newest = d end
    if not oldest or d < oldest then oldest = d end
  end
  local today = ns.Today() or newest
  days = days or 30
  if days == "all" then days = math.max(2, today - oldest + 1) end
  local first = today - (days - 1)

  local data = Prepare(recipe)
  local points, sum = {}, 0
  for d = first, today do
    local pv = pmap[d]
    if pv then
      local cost, est = CostOn(recipe, data, d)
      if cost then
        local profit = pv.low * (1 - AH_CUT) - cost
        points[#points + 1] = { day = d, price = pv.low, cost = cost, profit = profit, est = est }
        sum = sum + profit
      end
    end
  end
  if #points < 2 then return nil, recipe end
  return { today = today, first = first, days = days, points = points, avgProfit = sum / #points, recipe = recipe }, recipe
end

---------------------------------------------------------------------------
-- Best weekdays
---------------------------------------------------------------------------
ns.WEEKDAYS = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }
local NEED_PER_DAY = 2

-- { price = {avg by weekday 1..7}, cost = {...}, ready, buyDay, sellDay, sampleDays }
function ns.WeekdayProfile(link)
  local recipe = ns.RecipeFor(link)
  if not recipe then return nil end
  local pmap = ns.GetDays(recipe.link) or {}
  local today = ns.Today()
  if not today then
    for d in pairs(pmap) do today = math.max(today or d, d) end
  end
  if not today then return nil end

  local now = time()
  local function WD(d)
    local w = tonumber(date("%w", now - (today - d) * 86400))
    return w == 0 and 7 or w
  end

  local pSum, pN, cSum, cN = {}, {}, {}, {}
  for i = 1, 7 do pSum[i], pN[i], cSum[i], cN[i] = 0, 0, 0, 0 end

  local sampleDays = 0
  for d, v in pairs(pmap) do
    local i = WD(d)
    pSum[i] = pSum[i] + v.low
    pN[i] = pN[i] + 1
    sampleDays = sampleDays + 1
  end

  local data = Prepare(recipe)
  local days = {}
  for d in pairs(pmap) do days[d] = true end
  for _, r in ipairs(data) do
    for d in pairs(r.map) do days[d] = true end
  end
  for d in pairs(days) do
    local cost, est = CostOn(recipe, data, d)
    if cost and not est then
      local i = WD(d)
      cSum[i] = cSum[i] + cost
      cN[i] = cN[i] + 1
    end
  end

  local out = { price = {}, cost = {}, sampleDays = sampleDays, need = 7 * NEED_PER_DAY }
  local ready = true
  local buyDay, sellDay
  for i = 1, 7 do
    out.price[i] = pN[i] > 0 and pSum[i] / pN[i] or nil
    out.cost[i] = cN[i] > 0 and cSum[i] / cN[i] or nil
    if pN[i] < NEED_PER_DAY or cN[i] < NEED_PER_DAY then ready = false end
    if out.cost[i] and (not buyDay or out.cost[i] < out.cost[buyDay]) then buyDay = i end
    if out.price[i] and (not sellDay or out.price[i] > out.price[sellDay]) then sellDay = i end
  end
  out.ready = ready
  out.buyDay, out.sellDay = buyDay, sellDay
  return out
end

---------------------------------------------------------------------------
-- What to craft
---------------------------------------------------------------------------
-- Every known recipe with its profit now and its 7-day average profit, sorted.
function ns.CraftList(sortBy)
  local list = {}
  for key, r in pairs(Recipes()) do
    ns.FixRecipeLinks(r)
    local now = ns.CraftNow(r)
    local m = ns.GetMargin(r.link, 7)
    list[#list + 1] = {
      key = key,
      link = r.link,
      name = r.link:match("%[(.-)%]") or key,
      profit = now.profit,
      avg = m and m.avgProfit,
      cost = now.cost,
    }
  end
  local field = sortBy == "avg" and "avg" or "profit"
  table.sort(list, function(a, b)
    local x, y = a[field], b[field]
    if x and y then
      if x == y then return a.name < b.name end
      return x > y
    end
    if x or y then return x ~= nil end
    return a.name < b.name
  end)
  return list
end
