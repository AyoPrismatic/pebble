--!strict
--!optimize 2

--[[

simple theme engine for computing colors
]]

local vide = require(script.Parent.Parent.Parent.vide)
local oklch_to_color3 = require(script.Parent.oklch)

local source = vide.source

local function oklch(l: number, c: number, h: number)
    return table.freeze {
        l = l,
        c = c,
        h = h,
        color = oklch_to_color3(l, c, h)
    }
end

type Shade = typeof(oklch(0, 0, 0))
type PaletteEntry = (() -> Color3) & ((true) -> Shade) & ((false) -> Color3)

-- Don't convert a placeholder colour for every unused depth at module load.
local function cached_oklch()
    local last: Shade?
    return function(l: number, c: number, h: number): Shade
        if not last or last.l ~= l or last.c ~= c or last.h ~= h then
            last = oklch(l, c, h)
        end
        return last :: Shade
    end
end

local background = source(oklch(0.2012, 0.01, 0.6))
local accent = source(oklch(0.52, 0.21, 0.71))

local BODY_SIZE = 18
local HEADER_SIZE = 24
local FONT = Font.fromName(
    "BuilderSans",
    Enum.FontWeight.Regular,
    Enum.FontStyle.Normal
)
local FONT_CODE = Font.new(
    "rbxassetid://16658246179",
    Enum.FontWeight.Regular,
    Enum.FontStyle.Normal
)

--- determines when it should be decreasing instead of increasing
local function should_flip(lightness: number)
    return lightness > 0.65
end

local CONTRAST_LOW = 0.4
local CONTRAST_HIGH = 0.7

local function compute_shade(setting: () -> Shade, depth: number): PaletteEntry
    local cached = cached_oklch()
    return function(raw: boolean?)
        local base = setting()
        local shade = cached(math.clamp(base.l + 0.02 * depth, 0, 1), base.c, base.h)
        -- Effects pass their previous value. Only true asks for the raw shade.
        return if raw == true then shade else shade.color
    end :: PaletteEntry
end

local function compute_fg(get_bg: PaletteEntry, contrast: number)
    local cached = cached_oklch()
    return function()
        local bg = get_bg(true)
        local l = if should_flip(bg.l) then bg.l - contrast else bg.l + contrast
        return cached(l, bg.c, bg.h).color
    end
end

local function compute_theme()

    local MAX_DEPTH = 20
    local MIN_DEPTH = -20

    local theme = {
        bg = {},
        acc = {},

        fg_on_bg_high = {},
        fg_on_bg_low = {},
        fg_on_acc_high = {},
        fg_on_acc_low = {},
        
        body = BODY_SIZE,
        header = HEADER_SIZE,
        font = FONT,
        code = FONT_CODE
    }

    for i = MIN_DEPTH, MAX_DEPTH do
        local bg = compute_shade(background, i)
        local acc = compute_shade(accent, i)
        theme.bg[i] = bg
        theme.acc[i] = acc
        theme.fg_on_acc_high[i] = compute_fg(acc, CONTRAST_HIGH)
        theme.fg_on_acc_low[i] = compute_fg(acc, CONTRAST_LOW)
        theme.fg_on_bg_high[i] = compute_fg(bg, CONTRAST_HIGH)
        theme.fg_on_bg_low[i] = compute_fg(bg, CONTRAST_LOW)
    end

    return theme

end

return setmetatable({

    settings = {
        background = background,
        accent = accent
    },

}, {
    __index = compute_theme()
})