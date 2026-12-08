-- JSON без внешних зависимостей: нужен для файлового хранилища заказов.
local Json = {}

Json.null = setmetatable({}, { __tostring = function() return "null" end })

local ESCAPES = {
    ['"'] = '\\"',
    ["\\"] = "\\\\",
    ["\b"] = "\\b",
    ["\f"] = "\\f",
    ["\n"] = "\\n",
    ["\r"] = "\\r",
    ["\t"] = "\\t",
}

local function escapeChar(char)
    local mapped = ESCAPES[char]
    if mapped then
        return mapped
    end
    return string.format("\\u%04x", string.byte(char))
end

local function encodeString(value)
    return '"' .. value:gsub('[%c"\\]', escapeChar) .. '"'
end

local function isArray(value)
    local count = 0
    local maxIndex = 0
    for key in pairs(value) do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 then
            return false
        end
        count = count + 1
        if key > maxIndex then
            maxIndex = key
        end
    end
    return count == maxIndex
end

local function encodeValue(value, depth, seen)
    local kind = type(value)
    if value == nil or value == Json.null then
        return "null"
    elseif kind == "boolean" then
        return value and "true" or "false"
    elseif kind == "number" then
        if value ~= value or value == math.huge or value == -math.huge then
            return "null"
        end
        if value % 1 == 0 and math.abs(value) < 1e15 then
            return string.format("%d", value)
        end
        return string.format("%.14g", value)
    elseif kind == "string" then
        return encodeString(value)
    elseif kind == "table" then
        if seen[value] then
            return "null"
        end
        if depth > 40 then
            return "null"
        end
        seen[value] = true
        local parts = {}
        if isArray(value) and #value > 0 then
            for index = 1, #value do
                parts[#parts + 1] = encodeValue(value[index], depth + 1, seen)
            end
            seen[value] = nil
            return "[" .. table.concat(parts, ",") .. "]"
        end
        local keys = {}
        for key in pairs(value) do
            if type(key) == "string" or type(key) == "number" then
                keys[#keys + 1] = key
            end
        end
        table.sort(keys, function(a, b)
            return tostring(a) < tostring(b)
        end)
        for _, key in ipairs(keys) do
            local item = value[key]
            if item ~= nil then
                parts[#parts + 1] = encodeString(tostring(key)) .. ":" .. encodeValue(item, depth + 1, seen)
            end
        end
        seen[value] = nil
        return "{" .. table.concat(parts, ",") .. "}"
    end
    return "null"
end

function Json.encode(value)
    local ok, result = pcall(encodeValue, value, 0, {})
    if ok then
        return result
    end
    return "null"
end

-- Декодер -------------------------------------------------------------------

local function skipWhitespace(text, position)
    while true do
        local char = text:sub(position, position)
        if char == " " or char == "\n" or char == "\t" or char == "\r" then
            position = position + 1
        else
            return position
        end
    end
end

local decodeValue

local function decodeString(text, position)
    local out = {}
    local index = position + 1
    while index <= #text do
        local char = text:sub(index, index)
        if char == '"' then
            return table.concat(out), index + 1
        elseif char == "\\" then
            local nextChar = text:sub(index + 1, index + 1)
            if nextChar == "u" then
                local hex = text:sub(index + 2, index + 5)
                local code = tonumber(hex, 16)
                if code then
                    if code < 128 then
                        out[#out + 1] = string.char(code)
                    else
                        -- UTF-8 для BMP (суррогатные пары упрощаем)
                        if code < 2048 then
                            out[#out + 1] = string.char(
                                192 + math.floor(code / 64),
                                128 + (code % 64)
                            )
                        else
                            out[#out + 1] = string.char(
                                224 + math.floor(code / 4096),
                                128 + (math.floor(code / 64) % 64),
                                128 + (code % 64)
                            )
                        end
                    end
                    index = index + 6
                else
                    index = index + 2
                end
            else
                local mapped = ({
                    b = "\b", f = "\f", n = "\n", r = "\r", t = "\t",
                    ['"'] = '"', ["\\"] = "\\", ["/"] = "/",
                })[nextChar] or nextChar
                out[#out + 1] = mapped
                index = index + 2
            end
        else
            out[#out + 1] = char
            index = index + 1
        end
    end
    error("JSON: незакрытая строка")
end

local function decodeNumber(text, position)
    local start = position
    local index = position
    while index <= #text do
        local char = text:sub(index, index)
        if char:match("[%-%+%.eE%d]") then
            index = index + 1
        else
            break
        end
    end
    local raw = text:sub(start, index - 1)
    local value = tonumber(raw)
    if value == nil then
        error("JSON: плохое число '" .. raw .. "'")
    end
    return value, index
end

decodeValue = function(text, position)
    position = skipWhitespace(text, position)
    local char = text:sub(position, position)
    if char == "{" then
        local out = {}
        position = skipWhitespace(text, position + 1)
        if text:sub(position, position) == "}" then
            return out, position + 1
        end
        while true do
            position = skipWhitespace(text, position)
            if text:sub(position, position) ~= '"' then
                error("JSON: ожидался ключ объекта")
            end
            local key
            key, position = decodeString(text, position)
            position = skipWhitespace(text, position)
            if text:sub(position, position) ~= ":" then
                error("JSON: ожидалось ':'")
            end
            local value
            value, position = decodeValue(text, position + 1)
            out[key] = value
            position = skipWhitespace(text, position)
            local sep = text:sub(position, position)
            if sep == "," then
                position = position + 1
            elseif sep == "}" then
                return out, position + 1
            else
                error("JSON: ожидалось ',' или '}'")
            end
        end
    elseif char == "[" then
        local out = {}
        position = skipWhitespace(text, position + 1)
        if text:sub(position, position) == "]" then
            return out, position + 1
        end
        while true do
            local value
            value, position = decodeValue(text, position)
            out[#out + 1] = value
            position = skipWhitespace(text, position)
            local sep = text:sub(position, position)
            if sep == "," then
                position = position + 1
            elseif sep == "]" then
                return out, position + 1
            else
                error("JSON: ожидалось ',' или ']'")
            end
        end
    elseif char == '"' then
        return decodeString(text, position)
    elseif text:sub(position, position + 3) == "true" then
        return true, position + 4
    elseif text:sub(position, position + 4) == "false" then
        return false, position + 5
    elseif text:sub(position, position + 3) == "null" then
        return Json.null, position + 4
    elseif char == "" then
        error("JSON: неожиданный конец данных")
    else
        return decodeNumber(text, position)
    end
end

function Json.decode(text)
    if type(text) ~= "string" or text == "" then
        return nil, "пустой ввод"
    end
    local ok, value, err = pcall(function()
        local result, position = decodeValue(text, 1)
        position = skipWhitespace(text, position)
        if position <= #text then
            error("JSON: лишние данные в конце")
        end
        return result
    end)
    if not ok then
        return nil, tostring(value)
    end
    return value
end

-- Удобные обёртки: null в nil (для таблиц результат приходит уже с null-объектом).
function Json.isNull(value)
    return value == Json.null
end

return Json
