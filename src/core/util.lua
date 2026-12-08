-- Общие утилиты: логирование, работа со строками/числами, клонирование, время.
local Util = {}

local LOG_LIMIT = 250
Util.logLines = {}

local function push(line)
    local lines = Util.logLines
    lines[#lines + 1] = line
    while #lines > LOG_LIMIT do
        table.remove(lines, 1)
    end
    local handler = Util.onLine
    if type(handler) == "function" then
        pcall(handler, line)
    end
end

function Util.log(fmt, ...)
    local ok, message = pcall(string.format, fmt, ...)
    if not ok then
        message = tostring(fmt)
    end
    local clock = ""
    if type(os.date) == "function" then
        local fine, value = pcall(os.date, "%H:%M:%S")
        if fine then
            clock = value
        end
    end
    local line = string.format("[%s] %s", clock, message)
    push(line)
    pcall(print, "[TDSHub] " .. message)
    return line
end

function Util.warn(fmt, ...)
    local ok, message = pcall(string.format, fmt, ...)
    if not ok then
        message = tostring(fmt)
    end
    local clock = ""
    if type(os.date) == "function" then
        local fine, value = pcall(os.date, "%H:%M:%S")
        if fine then
            clock = value
        end
    end
    local line = string.format("[%s] ! %s", clock, message)
    push(line)
    pcall(warn, "[TDSHub] " .. message)
    return line
end

function Util.recentLog(count)
    local out = {}
    local total = #Util.logLines
    local from = math.max(1, total - (count or 5) + 1)
    for index = from, total do
        out[#out + 1] = Util.logLines[index]
    end
    return out
end

-- Числа ---------------------------------------------------------------------

function Util.round(value, decimals)
    local mult = 10 ^ (decimals or 0)
    return math.floor(value * mult + 0.5) / mult
end

function Util.clamp(value, low, high)
    if value < low then
        return low
    end
    if value > high then
        return high
    end
    return value
end

function Util.isFinite(value)
    if type(value) ~= "number" then
        return false
    end
    if value ~= value then
        return false
    end
    if value == math.huge or value == -math.huge then
        return false
    end
    return true
end

local UNITS = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

function Util.shortNumber(value)
    value = tonumber(value) or 0
    if not Util.isFinite(value) then
        return "0"
    end
    local sign = ""
    if value < 0 then
        sign = "-"
        value = -value
    end
    if value < 1000 then
        if value % 1 == 0 then
            return sign .. string.format("%d", math.floor(value))
        end
        return sign .. tostring(Util.round(value, 1))
    end
    local tier = math.min(#UNITS, math.floor(math.log(value, 10) / 3) + 1)
    local scaled = value / (1000 ^ (tier - 1))
    local shown
    if scaled >= 100 then
        shown = string.format("%d", math.floor(scaled))
    elseif scaled >= 10 then
        shown = string.format("%.1f", scaled)
    else
        shown = string.format("%.2f", scaled)
    end
    return sign .. shown .. UNITS[tier]
end

function Util.groupNumber(value)
    local negative = value < 0
    local text = tostring(math.floor(math.abs(value) + 0.5))
    local out = {}
    local count = 0
    for index = #text, 1, -1 do
        out[#out + 1] = text:sub(index, index)
        count = count + 1
        if count % 3 == 0 and index > 1 then
            out[#out + 1] = " "
        end
    end
    local reversed = table.concat(out)
    local escaped = reversed:reverse()
    if negative then
        return "-" .. escaped
    end
    return escaped
end

function Util.number(value)
    if type(value) == "number" then
        return value
    end
    return tonumber(value) or 0
end

function Util.formatDelta(value)
    local rounded = Util.round(value or 0, 1)
    if rounded > 0 then
        return "+" .. Util.shortNumber(rounded)
    end
    return Util.shortNumber(rounded)
end

function Util.formatDuration(seconds)
    seconds = math.max(0, math.floor(seconds or 0))
    local minutes = math.floor(seconds / 60)
    if minutes >= 60 then
        return string.format("%dч %02dм", math.floor(minutes / 60), minutes % 60)
    end
    return string.format("%d:%02d", minutes, seconds % 60)
end

function Util.formatDurationLong(seconds)
    seconds = math.max(0, math.floor(seconds or 0))
    local minutes = math.floor(seconds / 60) % 60
    local hours = math.floor(seconds / 3600)
    if hours > 0 then
        return string.format("%dч %dм", hours, minutes)
    end
    if minutes > 0 then
        return string.format("%dм %dс", minutes, seconds % 60)
    end
    return string.format("%dс", seconds % 60)
end

function Util.percent(part, whole)
    part = tonumber(part) or 0
    whole = tonumber(whole) or 0
    if whole <= 0 then
        if part > 0 then
            return 100
        end
        return 0
    end
    return Util.clamp((part / whole) * 100, 0, 100)
end

-- Строки --------------------------------------------------------------------

function Util.trim(text)
    return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

function Util.truncate(text, limit)
    text = tostring(text or "")
    if #text <= limit then
        return text
    end
    return text:sub(1, math.max(0, limit - 1)) .. "…"
end

function Util.parseNumberText(text)
    if type(text) == "number" then
        return text
    end
    text = tostring(text or "")
    local digits = text:gsub("[^%d%.%-]", "")
    local plain = tonumber(digits)
    if plain then
        return plain
    end
    local num, suffix = text:match("([%-%d%.]+)%s*(%a+)")
    if num then
        local base = tonumber(num)
        local letter = tostring(suffix):upper():sub(1, 1)
        local mult = 1
        if letter == "K" then
            mult = 1e3
        elseif letter == "M" then
            mult = 1e6
        elseif letter == "B" then
            mult = 1e9
        elseif letter == "T" then
            mult = 1e12
        end
        if base then
            return base * mult
        end
    end
    return 0
end

-- Таблицы -------------------------------------------------------------------

function Util.copy(value, seen)
    if type(value) ~= "table" then
        return value
    end
    seen = seen or {}
    if seen[value] then
        return seen[value]
    end
    local out = {}
    seen[value] = out
    for key, item in pairs(value) do
        out[Util.copy(key, seen)] = Util.copy(item, seen)
    end
    return out
end

function Util.count(tableValue)
    local total = 0
    for _ in pairs(tableValue or {}) do
        total = total + 1
    end
    return total
end

function Util.sortedKeys(tableValue)
    local keys = {}
    for key in pairs(tableValue or {}) do
        keys[#keys + 1] = key
    end
    table.sort(keys, function(a, b)
        return tostring(a) < tostring(b)
    end)
    return keys
end

function Util.merge(base, extra)
    local out = Util.copy(base or {})
    for key, value in pairs(extra or {}) do
        if type(value) == "table" and type(out[key]) == "table" then
            out[key] = Util.merge(out[key], value)
        else
            out[key] = Util.copy(value)
        end
    end
    return out
end

function Util.contains(list, needle)
    for _, item in ipairs(list or {}) do
        if item == needle then
            return true
        end
    end
    return false
end

-- Время ---------------------------------------------------------------------

function Util.now()
    if type(tick) == "function" then
        local ok, value = pcall(tick)
        if ok and type(value) == "number" then
            return value
        end
    end
    if type(os.clock) == "function" then
        return os.clock()
    end
    return 0
end

function Util.timestamp()
    if type(os.time) == "function" then
        local ok, value = pcall(os.time)
        if ok then
            return value
        end
    end
    return 0
end

function Util.today()
    if type(os.date) == "function" then
        local ok, value = pcall(os.date, "%Y-%m-%d")
        if ok then
            return value
        end
    end
    return "unknown"
end

return Util
