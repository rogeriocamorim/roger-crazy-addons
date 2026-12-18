local ADDON, ns = ...

-- Colours in the style of Polestar's "Halo" look (our own code, same palette idea).
local function hex(h, a)
  return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255, a or 1 }
end

ns.C = {
  window    = hex("0B0806", 0.94),
  panel     = hex("120E0A", 0.97),
  control   = hex("FFFFFF", 0.06),
  border    = hex("FFFFFF", 0.14),
  divider   = hex("FFFFFF", 0.12),
  rowLine   = hex("FFFFFF", 0.08),
  hover     = hex("FFFFFF", 0.07),
  selected  = hex("FFD100", 0.12),
  track     = hex("3D3934"),        -- switch track when off (opaque so its pieces don't overlap darker)
  text      = hex("F4EFE6"),
  textDim   = hex("C2B9A9"),
  textMuted = hex("8F8778"),
  accent    = hex("FFD100"),
  onAccent  = hex("17130E"),
  success   = hex("5FD068"),
  warning   = hex("FF9A3C"),
  link      = hex("8CCBFF"),
  cyan      = hex("40E6F2"),
  shadow    = hex("080604", 0.72),
}

function ns.Hex(c)
  return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end

---------------------------------------------------------------------------
-- Fonts: Inter (SIL OFL, see Media/Fonts/Inter-OFL.txt); the game's font for
-- locales Inter does not cover.
---------------------------------------------------------------------------
local MEDIA = "Interface\\AddOns\\PriceGraphForever\\Media\\Fonts\\"
local FILES = { regular = "Inter-Regular.ttf", medium = "Inter-Medium.ttf", semibold = "Inter-SemiBold.ttf" }
local GAME_FONT_LOCALES = { koKR = true, zhCN = true, zhTW = true, ruRU = true }
local useGameFont = GAME_FONT_LOCALES[GetLocale()]

local cache = {}

function ns.Font(weight, size)
  weight = FILES[weight] and weight or "regular"
  local key = weight .. size
  if cache[key] then
    return cache[key]
  end
  local font = CreateFont("PriceGraphForeverFont_" .. key)
  local fallback = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
  local ok = (not useGameFont) and font:SetFont(MEDIA .. FILES[weight], size, "")
  if not ok then
    font:SetFont(fallback, size, "")
  end
  cache[key] = font
  return font
end

function ns.Text(parent, weight, size, color, layer)
  local fs = parent:CreateFontString(nil, layer or "OVERLAY")
  fs:SetFontObject(ns.Font(weight, size))
  local c = color or ns.C.text
  fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
  fs:SetJustifyH("LEFT")
  return fs
end

function ns.SetColor(region, c, alpha)
  if region.SetTextColor then
    region:SetTextColor(c[1], c[2], c[3], alpha or c[4] or 1)
  else
    region:SetVertexColor(c[1], c[2], c[3], alpha or c[4] or 1)
  end
end
