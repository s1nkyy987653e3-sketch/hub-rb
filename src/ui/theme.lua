-- Палитра и размеры интерфейса.
local Theme = {}

function Theme.hex(text, fallback)
    if type(text) ~= "string" then
        return fallback or Color3.fromRGB(255, 255, 255)
    end
    local value = text:gsub("#", "")
    if #value == 3 then
        value = value:sub(1, 1):rep(2) .. value:sub(2, 2):rep(2) .. value:sub(3, 3):rep(2)
    end
    if #value ~= 6 then
        return fallback or Color3.fromRGB(255, 255, 255)
    end
    local r = tonumber(value:sub(1, 2), 16)
    local g = tonumber(value:sub(3, 4), 16)
    local b = tonumber(value:sub(5, 6), 16)
    if not r or not g or not b then
        return fallback or Color3.fromRGB(255, 255, 255)
    end
    return Color3.fromRGB(r, g, b)
end

function Theme.build(options)
    options = options or {}
    local accent = Theme.hex(options.accent or "#7C5CFF", Color3.fromRGB(124, 92, 255))
    local palette = {
        accent = accent,
        accentDark = Color3.fromRGB(
            math.max(0, 255 * accent.R * 0.7),
            math.max(0, 255 * accent.G * 0.7),
            math.max(0, 255 * accent.B * 0.7)
        ),
        bg = Color3.fromRGB(14, 14, 20),
        panel = Color3.fromRGB(22, 22, 31),
        panelAlt = Color3.fromRGB(28, 28, 39),
        card = Color3.fromRGB(33, 33, 46),
        stroke = Color3.fromRGB(51, 51, 68),
        text = Color3.fromRGB(236, 236, 246),
        muted = Color3.fromRGB(150, 150, 172),
        green = Color3.fromRGB(74, 222, 128),
        greenDark = Color3.fromRGB(22, 101, 52),
        red = Color3.fromRGB(248, 113, 113),
        yellow = Color3.fromRGB(250, 204, 21),
        blue = Color3.fromRGB(96, 165, 250),
        font = Enum.Font.GothamMedium,
        fontBold = Enum.Font.GothamBold,
        transparency = options.transparency or 0.05,
        radius = UDim.new(0, 10),
        radiusSmall = UDim.new(0, 7),
        padding = 12,
    }
    return palette
end

return Theme
