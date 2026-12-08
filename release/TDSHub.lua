--[[
  TDS Hub  v1.0.1
  ------------------------------------------------------------------
  Хабы для Tower Defense Simulator: авто-загрузка после телепорта,
  живой баланс монет/гемов, статистика фарма и менеджер заказов.

  Репозиторий : https://github.com/s1nkyy987653e3-sketch/hub-rb
  Загрузка    : loadstring(game:HttpGet("https://raw.githubusercontent.com/s1nkyy987653e3-sketch/hub-rb/main/release/TDSHub.lua"))()

  Скрипт работает на стороне клиента. Используй его только там,
  где это разрешено правилами игры/аккаунта.
]]
-- Шапка релиза: загрузчик для авто-перезапуска хаба.
--
-- При телепорте Roblox перезагружает место, и обычный скрипт исчезает.
-- Загрузчик умеет:
--   1) запустить хаб заново из уже скачанного исходника;
--   2) если исходника нет — скачать его заново по URL релиза.
-- Этим пользуются и queue_on_teleport, и мгновенная переинъекция.
do
    local RELEASE_URL = "https://raw.githubusercontent.com/s1nkyy987653e3-sketch/hub-rb/main/release/TDSHub.lua"

    local function getGenvSafe()
        if type(getgenv) == "function" then
            local ok, genv = pcall(getgenv)
            if ok and type(genv) == "table" then
                return genv
            end
        end
        return nil
    end

    local genv = getGenvSafe()
    if genv ~= nil then
        local sourcePath = "TDSHub/source.lua"

        local function httpGet(url)
            local ok, body = pcall(function()
                return game:HttpGet(url)
            end)
            if ok and type(body) == "string" and #body > 100 then
                return body
            end
            return nil
        end

        local function readSaved()
            if type(readfile) ~= "function" then
                return nil
            end
            local ok, body = pcall(readfile, sourcePath)
            if ok and type(body) == "string" and #body > 100 then
                return body
            end
            return nil
        end

        local function saveSource(body)
            if type(makefolder) == "function" and type(isfolder) == "function" then
                local ok, exists = pcall(isfolder, "TDSHub")
                if ok and not exists then
                    pcall(makefolder, "TDSHub")
                end
            end
            if type(writefile) == "function" then
                pcall(writefile, sourcePath, body)
            end
        end

        local loader = {
            url = RELEASE_URL,
            path = sourcePath,
            source = nil,
            lastInject = 0,
        }

        -- Код для queue_on_teleport: после телепорта заново скачиваем и запускаем.
        loader.queueString = string.format(
            'loadstring(game:HttpGet(%q))()',
            RELEASE_URL
        )

        loader.getSource = function(refresh)
            if loader.source and not refresh then
                return loader.source
            end
            local body = readSaved() or httpGet(RELEASE_URL)
            if body then
                loader.source = body
                saveSource(body)
            end
            return loader.source
        end

        loader.inject = function(reason)
            local now = os.clock()
            if reason ~= "force" and now - loader.lastInject < 1.5 then
                return false, "повтор слишком быстро"
            end
            loader.lastInject = now
            local code = loader.getSource(reason == "refresh")
            if type(code) ~= "string" or #code < 100 then
                return false, "исходник недоступен"
            end
            local fn, err = loadstring(code, "=TDSHub")
            if not fn then
                return false, tostring(err)
            end
            if type(task) == "table" and task.spawn then
                task.spawn(fn)
            elseif type(spawn) == "function" then
                spawn(fn)
            else
                fn()
            end
            return true
        end

        genv.TDSHubLoader = loader
    end
end

local MODULE_DEFS = {}

MODULE_DEFS['version'] = function(require)
-- Метаданные сборки. Редактировать здесь — build.py подставит их в шапку файла.
local Info = {}

Info.name = "TDS Hub"
Info.version = "1.0.1"
Info.repo = "s1nkyy987653e3-sketch/hub-rb"
Info.url = "https://raw.githubusercontent.com/s1nkyy987653e3-sketch/hub-rb/main/release/TDSHub.lua"
Info.channel = "main"

return Info
end

MODULE_DEFS['core.util'] = function(require)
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
end

MODULE_DEFS['core.events'] = function(require)
-- Простая шина событий: модули не зависят друг от друга напрямую.
local Events = {}

local listeners = {}

local function listFor(name)
    local bucket = listeners[name]
    if bucket == nil then
        bucket = {}
        listeners[name] = bucket
    end
    return bucket
end

function Events.on(name, callback)
    if type(callback) ~= "function" then
        return function() end
    end
    local bucket = listFor(name)
    local token = {}
    bucket[token] = callback
    local function disconnect()
        local current = listeners[name]
        if current then
            current[token] = nil
        end
    end
    return disconnect
end

function Events.once(name, callback)
    local disconnect
    disconnect = Events.on(name, function(...)
        disconnect()
        callback(...)
    end)
    return disconnect
end

function Events.emit(name, ...)
    local bucket = listeners[name]
    if bucket == nil then
        return 0
    end
    local count = 0
    for _, callback in pairs(bucket) do
        count = count + 1
        local ok, err = pcall(callback, ...)
        if not ok then
            pcall(warn, "[TDSHub] handler error (" .. tostring(name) .. "): " .. tostring(err))
        end
    end
    return count
end

function Events.clear(name)
    if name == nil then
        listeners = {}
        return
    end
    listeners[name] = {}
end

return Events
end

MODULE_DEFS['core.json'] = function(require)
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
end

MODULE_DEFS['core.store'] = function(require)
-- Хранилище профилей по ключу аккаунта.
--
-- Заказы привязаны к аккаунту: при смене аккаунта (другой UserId) грузится
-- отдельный профиль, поэтому заказы разных аккаунтов не смешиваются.
-- Данные пишутся на диск (writefile) и, если есть http_request, дублируются
-- в файл на сервере, чтобы пережить удаление кэша экзекьютора.
local Store = {}

function Store.new(env)
    env = env or {}
    local Json = env.json
    local Util = env.util

    local self = {}
    self.prefix = env.prefix or "TDSHub"
    self.getUserId = env.getUserId or function() return "0" end
    self.remoteUrl = env.remoteUrl or nil
    self.folder = env.folder or nil

    local memory = {}
    local profiles = {}
    local lastWrite = {}
    local pending = {}

    local function safeCall(fn, ...)
        if type(fn) ~= "function" then
            return false, nil
        end
        local results = { pcall(fn, ...) }
        if results[1] then
            return true, results[2]
        end
        return false, results[2]
    end

    local function fileExists(path)
        local ok, fileExistsFn = safeCall(rawget(env, "fileExists"), path)
        if ok and fileExistsFn ~= nil then
            return fileExistsFn == true
        end
        return false
    end

    local function readFile(path)
        local ok, content = safeCall(rawget(env, "readfile"), path)
        if ok and type(content) == "string" then
            return content
        end
        return nil
    end

    local function writeFile(path, content)
        local ok, err = safeCall(rawget(env, "writefile"), path, content)
        if ok then
            return true
        end
        Util.warn("не удалось записать %s: %s", path, tostring(err))
        return false
    end

    function self.key(accountId)
        accountId = tostring(accountId or self.getUserId())
        if self.folder and self.folder ~= "" then
            return self.folder .. "/" .. accountId .. ".json"
        end
        return self.prefix .. "_" .. accountId .. ".json"
    end

    function self.load(accountId)
        accountId = tostring(accountId or self.getUserId())
        if profiles[accountId] then
            return profiles[accountId]
        end
        if memory[accountId] then
            profiles[accountId] = memory[accountId]
            return memory[accountId]
        end
        local path = self.key(accountId)
        local raw = readFile(path)
        local data = nil
        if raw and raw ~= "" then
            local decoded, err = Json.decode(raw)
            if decoded then
                data = decoded
            else
                Util.warn("профиль повреждён (%s): %s", path, tostring(err))
                local backup = path .. ".broken"
                writeFile(backup, raw)
            end
        end
        if data == nil then
            data = {}
        end
        memory[accountId] = data
        profiles[accountId] = data
        return data
    end

    function self.get(accountId)
        return self.load(accountId)
    end

    function self.forget(accountId)
        accountId = tostring(accountId or self.getUserId())
        profiles[accountId] = nil
        memory[accountId] = nil
    end

    function self.markDirty(accountId)
        pending[tostring(accountId or self.getUserId())] = true
    end

    function self.persist(accountId, options)
        accountId = tostring(accountId or self.getUserId())
        options = options or {}
        local data = memory[accountId]
        if data == nil then
            return false, "нет данных"
        end
        local clockNow = Util.now()
        if not options.force and lastWrite[accountId] and clockNow - lastWrite[accountId] < 1 then
            pending[accountId] = true
            return false, "слишком часто"
        end
        local encoded = Json.encode(data)
        local path = self.key(accountId)
        local ok = writeFile(path, encoded)
        lastWrite[accountId] = clockNow
        pending[accountId] = nil
        if ok and self.remoteUrl then
            -- Дублирование на сервер: не блокирует игру, ошибки не критичны.
            local httpRequest = rawget(env, "httpRequest")
            if type(httpRequest) == "function" then
                local remotePath = self.remoteUrl:gsub("%s+$", "")
                local key = remotePath:gsub("/$", "") .. "/" .. accountId .. ".json"
                pcall(httpRequest, {
                    Url = key,
                    Method = "PUT",
                    Headers = { ["Content-Type"] = "application/json" },
                    Body = encoded,
                })
            end
        end
        return ok
    end

    function self.flushAll()
        for accountId in pairs(memory) do
            self.persist(accountId, { force = true })
        end
    end

    function self.hasPending()
        for _ in pairs(pending) do
            return true
        end
        return false
    end

    function self.exists(accountId)
        accountId = tostring(accountId or self.getUserId())
        if memory[accountId] then
            return true
        end
        return fileExists(self.key(accountId))
    end

    function self.debug()
        local rows = {}
        for _, accountId in ipairs(Util.sortedKeys(memory)) do
            rows[#rows + 1] = {
                account = accountId,
                path = self.key(accountId),
                size = #Json.encode(memory[accountId]),
            }
        end
        return rows
    end

    return self
end

return Store
end

MODULE_DEFS['core.config'] = function(require)
-- Конфиг: пути к валюте, правила определения лобби/игры, настройки авто-фарма.
-- Правится прямо в UI (раздел «Настройки») и сохраняется в файл.
local Config = {}

function Config.defaults()
    return {
        -- Сколько монет/гемов читать -------------------------------------------------
        currency = {
            -- Способы по порядку: remotes -> playerstats -> leaderstats -> ui -> cache.
            sources = { "remotes", "leaderstats", "playerstats", "ui" },
            remotes = {
                -- Имя RemoteEvent/RemoteFunction с балансом. Пути можно указать через точку:
                -- "ReplicatedStorage/Remotes/GetBalance" или "GetBalance".
                coins = "GetCoins",
                gems = "GetGems",
                tickets = "GetTickets",
                -- Как вызывать: "InvokeServer" (RemoteFunction) или "FireServer" (RemoteEvent).
                coinsMode = "InvokeServer",
                gemsMode = "InvokeServer",
                ticketsMode = "InvokeServer",
                -- Что считается ответом сервера, если он возвращает не число, а таблицу.
                coinsField = "coins",
                gemsField = "gems",
                ticketsField = "tickets",
                timeoutSeconds = 2,
            },
            -- Leaderstats-путь: обычно "leaderstats/Coins" у игрока.
            leaderstats = {
                coins = "leaderstats/Coins",
                gems = "leaderstats/Gems",
                tickets = "leaderstats/Tickets",
            },
            -- playerstats: у TDS часть данных лежит в Player:FindFirstChild("...")-подобных местах.
            playerstats = {
                coins = "PlayerStats/Coins",
                gems = "PlayerStats/Gems",
                tickets = "PlayerStats/Tickets",
            },
            -- Резервный вариант: ищем числа в тексте HUD игры по ключевым словам.
            ui = {
                coins = "coins",
                gems = "gems",
                tickets = "tickets",
                enabled = true,
            },
            -- Фолбэк: запоминаем последнее успешное значение.
            cacheOnFail = true,
            pollSeconds = 1.5,
        },

        -- Определение, где мы находимся ---------------------------------------------
        places = {
            -- PlaceId лобби и самой игры. Оставь 0, чтобы определять по ключевым словам.
            lobbyPlaceIds = { 0 },
            gamePlaceIds = { 0 },
            -- Ключевые слова: если в названии места они есть — это лобби / игра.
            lobbyKeywords = { "lobby", "hub", "menu", "lounge" },
            gameKeywords = { "tds", "tower", "defense", "match", "wave" },
            -- Имена кнопок в лобби, которые хаб нажимает для входа в игру.
            playButtonNames = { "Play", "PlayButton", "Start", "StartGame", "Solo", "TowerDefense" },
            -- Авто-вход в матч из лобби (можно выключить в UI).
            autoPlay = false,
            -- Если авто-определение ошибается: "auto" | "game" | "lobby".
            forceMode = "auto",
            -- Поднимать хаб заново после телепорта (лобби <-> матч).
            autoReload = true,
        },

        -- Таймеры --------------------------------------------------------------------
        timers = {
            onTeleportWait = 1.5,
            onTeleportRetry = 4,
            currencyPoll = 0.5,
            orderFlush = 2,
            uiRefresh = 0.35,
        },

        -- Авто-фарм -------------------------------------------------------------------
        autoplay = {
            enabled = false,
            -- Если true — сразу жмём «играть», если false — просто ждём.
            voteReady = false,
            -- Пауза между нажатиями "готов"/"играть".
            cooldown = 6,
            -- Автоматически принимать заказ при старте матча.
            autoAcceptOrders = false,
        },

        -- Интерфейс -------------------------------------------------------------------
        ui = {
            toggleKey = "RightShift",
            useTickets = true,
            accent = "#7C5CFF",
            -- Прозрачность окна 0..1
            transparency = 0.08,
            notifications = true,
        },

        -- Отслеживание фарма ----------------------------------------------------------
        tracking = {
            -- Показывать в статистике только завершённые матчи.
            settledOnly = false,
            -- Сохранять историю игр (число записей).
            historyLimit = 250,
        },
    }
end

-- Проверка и починка конфига после загрузки из файла.
function Config.sanitize(config)
    local defaults = Config.defaults()
    local out = {}
    for key, value in pairs(defaults) do
        if type(value) == "table" then
            out[key] = {}
            local userValue = type(config) == "table" and config[key]
            for innerKey, innerValue in pairs(value) do
                if type(innerValue) == "table" then
                    out[key][innerKey] = {}
                    local userInner = type(userValue) == "table" and userValue[innerKey]
                    for leafKey, leafValue in pairs(innerValue) do
                        local fromUser = type(userInner) == "table" and userInner[leafKey]
                        if fromUser ~= nil and type(fromUser) == type(leafValue) then
                            out[key][innerKey][leafKey] = fromUser
                        else
                            out[key][innerKey][leafKey] = leafValue
                        end
                    end
                else
                    local fromUser = type(userValue) == "table" and userValue[innerKey]
                    if fromUser ~= nil and type(fromUser) == type(innerValue) then
                        out[key][innerKey] = fromUser
                    else
                        out[key][innerKey] = innerValue
                    end
                end
            end
        else
            local fromUser = type(config) == "table" and config[key]
            if fromUser ~= nil and type(fromUser) == type(value) then
                out[key] = fromUser
            else
                out[key] = value
            end
        end
    end
    return out
end

return Config
end

MODULE_DEFS['game.state'] = function(require)
-- Текущее состояние: валюта, место, аккаунт.
local State = {}

function State.new()
    local self = {
        coins = 0,
        gems = 0,
        tickets = 0,
        coinsKnown = false,
        gemsKnown = false,
        ticketsKnown = false,
        currencySource = "-",
        placeKind = "unknown", -- "lobby" | "game" | "unknown"
        placeId = 0,
        placeName = "",
        accountId = "0",
        accountName = "",
    }

    function self.setCurrency(coins, gems, source, known, tickets)
        if coins ~= nil then
            self.coins = coins
            self.coinsKnown = known ~= false
        end
        if gems ~= nil then
            self.gems = gems
            self.gemsKnown = known ~= false
        end
        if tickets ~= nil then
            self.tickets = tickets
            self.ticketsKnown = known ~= false
        end
        if source then
            self.currencySource = source
        end
        return self
    end

    function self.setPlace(kind, placeId, placeName)
        self.placeKind = kind or "unknown"
        self.placeId = tonumber(placeId) or 0
        self.placeName = placeName or ""
        return self
    end

    function self.setAccount(accountId, accountName)
        self.accountId = tostring(accountId or "0")
        self.accountName = accountName or ""
        return self
    end

    function self.snapshot()
        return {
            coins = self.coins,
            gems = self.gems,
            tickets = self.tickets,
            coinsKnown = self.coinsKnown,
            gemsKnown = self.gemsKnown,
            ticketsKnown = self.ticketsKnown,
            currencySource = self.currencySource,
            placeKind = self.placeKind,
            placeId = self.placeId,
            placeName = self.placeName,
            accountId = self.accountId,
            accountName = self.accountName,
        }
    end

    return self
end

return State
end

MODULE_DEFS['game.orders'] = function(require)
-- Логика заказов: чистая модель без UI и Roblox API (её удобно тестировать).
--
-- Сценарий клиента:
--   создал заказ -> нажал «Принять заказ» -> с этого момента заработок идёт в заказ
--   -> набрал нужное -> «Выполнено» (зелёным), кнопка «Удалить заказ».
--   После принятия кнопка превращается в «Отменить выполнение»: тогда новые
--   монеты в заказ больше не добавляются (заработанное ранее остаётся в заказе).
local Orders = {}

Orders.new = function(env)
    env = env or {}
    local Util = env.util

    local self = {
        items = {},
        nextId = 1,
        acceptedId = nil,
        listeners = {},
    }

    local function emit(name, ...)
        for _, callback in pairs(self.listeners) do
            pcall(callback, name, ...)
        end
    end

    local function find(id)
        for _, order in pairs(self.items) do
            if order.id == id then
                return order
            end
        end
        return nil
    end

    function self.onChange(callback)
        local token = {}
        self.listeners[token] = callback
        return function()
            self.listeners[token] = nil
        end
    end

    function self.list()
        local out = {}
        for _, order in ipairs(self.items) do
            out[#out + 1] = order
        end
        return out
    end

    function self.get(id)
        return find(id)
    end

    function self.accepted()
        return find(self.acceptedId)
    end

    -- Создание ------------------------------------------------------------------
    -- payload = {name, account, coinsBefore, gemsBefore, coinsGoal, gemsGoal}
    function self.create(payload)
        payload = payload or {}
        local name = Util.trim(payload.name or "")
        if name == "" then
            return nil, "Укажи название заказа"
        end
        local coinsBefore = Util.number(payload.coinsBefore)
        local gemsBefore = Util.number(payload.gemsBefore)
        local coinsGoal = Util.number(payload.coinsGoal)
        local gemsGoal = Util.number(payload.gemsGoal)
        if coinsGoal < 0 or gemsGoal < 0 then
            return nil, "Цель не может быть отрицательной"
        end
        if coinsGoal <= 0 and gemsGoal <= 0 then
            return nil, "Нужно задать, сколько нафармить (монеты или гемы)"
        end
        local order = {
            id = self.nextId,
            name = name,
            account = Util.trim(payload.account or ""),
            coinsBefore = coinsBefore,
            gemsBefore = gemsBefore,
            coinsGoal = coinsGoal,
            gemsGoal = gemsGoal,
            coinsAfter = coinsBefore + coinsGoal,
            gemsAfter = gemsBefore + gemsGoal,
            coinsEarned = 0,
            gemsEarned = 0,
            status = "draft", -- draft | active | paused | done | unfit
            createdAt = Util.timestamp(),
            acceptedAt = nil,
            completedAt = nil,
            fits = true,
        }
        self.nextId = self.nextId + 1
        self.items[#self.items + 1] = order
        emit("created", order)
        return order
    end

    function self.remove(id)
        for index, order in ipairs(self.items) do
            if order.id == id then
                if self.acceptedId == id then
                    self.acceptedId = nil
                end
                table.remove(self.items, index)
                emit("removed", order)
                return true
            end
        end
        return false, "Заказ не найден"
    end

    -- Принять заказ: с этого момента заработанное учитывается.
    function self.accept(id)
        local order = find(id)
        if not order then
            return false, "Заказ не найден"
        end
        if order.status == "done" then
            return false, "Заказ уже выполнен"
        end
        if order.status == "active" then
            return false, "Заказ уже принят"
        end
        if self.acceptedId and self.acceptedId ~= id then
            local previous = find(self.acceptedId)
            if previous and previous.status == "active" then
                previous.status = "paused"
                previous.fits = false
            end
        end
        order.status = "active"
        order.fits = true
        order.acceptedAt = Util.timestamp()
        order.completedAt = nil
        self.acceptedId = id
        emit("accepted", order)
        return true
    end

    -- Отменить выполнение: заработок больше не прибавляется к заказу.
    function self.cancel(id)
        local order = find(id)
        if not order then
            return false, "Заказ не найден"
        end
        if order.status ~= "active" then
            return false, "Заказ не выполняется"
        end
        order.status = "paused"
        order.fits = false
        if self.acceptedId == id then
            self.acceptedId = nil
        end
        emit("cancelled", order)
        return true
    end

    function self.isComplete(order)
        if not order then
            return false
        end
        local coinsDone = order.coinsGoal <= 0 or order.coinsEarned >= order.coinsGoal
        local gemsDone = order.gemsGoal <= 0 or order.gemsEarned >= order.gemsGoal
        return coinsDone and gemsDone
    end

    function self.progress(order)
        if not order then
            return 0
        end
        local totalGoal = order.coinsGoal + order.gemsGoal
        if totalGoal <= 0 then
            return 0
        end
        local earned = math.min(order.coinsEarned, order.coinsGoal) + math.min(order.gemsEarned, order.gemsGoal)
        return Util.clamp((earned / totalGoal) * 100, 0, 100)
    end

    function self.remaining(order)
        return {
            coins = math.max(0, order.coinsGoal - order.coinsEarned),
            gems = math.max(0, order.gemsGoal - order.gemsEarned),
        }
    end

    -- Учёт заработка. Вызывается при каждом изменении баланса.
    -- deltaCoins/deltaGems — насколько вырос баланс с прошлого замера.
    -- Пока заказ выполняется, это прибавляется к нему; иначе — игнорируется.
    function self.applyDelta(deltaCoins, deltaGems)
        local order = find(self.acceptedId)
        if not order or order.status ~= "active" then
            return false
        end
        local changed = false
        if deltaCoins and deltaCoins > 0 then
            order.coinsEarned = order.coinsEarned + deltaCoins
            changed = true
        end
        if deltaGems and deltaGems > 0 then
            order.gemsEarned = order.gemsEarned + deltaGems
            changed = true
        end
        if not changed then
            return false
        end
        if self.isComplete(order) and order.status == "active" then
            order.status = "done"
            order.completedAt = Util.timestamp()
            order.fits = true
            if self.acceptedId == order.id then
                self.acceptedId = nil
            end
            emit("completed", order)
        else
            emit("progress", order)
        end
        return true
    end

    -- Сериализация ---------------------------------------------------------------

    function self.export()
        local items = {}
        for _, order in ipairs(self.items) do
            items[#items + 1] = Util.copy(order)
        end
        return {
            nextId = self.nextId,
            acceptedId = self.acceptedId,
            items = items,
        }
    end

    function self.load(data)
        if type(data) ~= "table" then
            return false
        end
        self.items = {}
        self.acceptedId = nil
        self.nextId = tonumber(data.nextId) or 1
        local accepted = tonumber(data.acceptedId)
        for _, raw in ipairs(data.items or {}) do
            if type(raw) == "table" and raw.id then
                local order = {
                    id = tonumber(raw.id) or self.nextId,
                    name = tostring(raw.name or "Заказ"),
                    account = tostring(raw.account or ""),
                    coinsBefore = Util.number(raw.coinsBefore),
                    gemsBefore = Util.number(raw.gemsBefore),
                    coinsGoal = Util.number(raw.coinsGoal),
                    gemsGoal = Util.number(raw.gemsGoal),
                    coinsEarned = Util.number(raw.coinsEarned),
                    gemsEarned = Util.number(raw.gemsEarned),
                    coinsAfter = Util.number(raw.coinsAfter),
                    gemsAfter = Util.number(raw.gemsAfter),
                    status = tostring(raw.status or "draft"),
                    createdAt = Util.number(raw.createdAt),
                    acceptedAt = raw.acceptedAt and Util.number(raw.acceptedAt) or nil,
                    completedAt = raw.completedAt and Util.number(raw.completedAt) or nil,
                    fits = raw.fits ~= false,
                }
                if order.status == "active" and accepted ~= order.id then
                    -- Может быть только один активный заказ.
                    order.status = "paused"
                    order.fits = false
                end
                if order.status == "active" then
                    self.acceptedId = order.id
                end
                self.items[#self.items + 1] = order
                if order.id >= self.nextId then
                    self.nextId = order.id + 1
                end
            end
        end
        emit("loaded")
        return true
    end

    function self.clear()
        self.items = {}
        self.acceptedId = nil
        self.nextId = 1
        emit("cleared")
    end

    return self
end

return Orders
end

MODULE_DEFS['game.tracker'] = function(require)
-- Трекер фарма: сколько получили за последнюю игру, сколько длилась игра,
-- сколько выходит в час. Так же обновляет заработок активного заказа.
local Tracker = {}

Tracker.new = function(env)
    env = env or {}
    local Util = env.util

    local self = {
        lastCoins = nil,
        lastGems = nil,
        lastTickets = nil,
        session = nil,
        lastGame = nil,
        gamesTotal = 0,
        coinsTotal = 0,
        gemsTotal = 0,
        history = {},
        earningsPerHour = { coins = 0, gems = 0 },
        startedAt = Util.now(),
    }

    local limit = (env.historyLimit or 250)

    local function pushHistory(entry)
        table.insert(self.history, 1, entry)
        while #self.history > limit do
            table.remove(self.history)
        end
    end

    function self.sessionElapsed()
        if not self.session then
            return 0
        end
        return math.max(0, Util.now() - self.session.startedAt)
    end

    -- Начать матч (вызывается при входе в игру).
    function self.beginGame(options)
        options = options or {}
        self.session = {
            startedAt = Util.now(),
            coinsAtStart = options.coins or 0,
            gemsAtStart = options.gems or 0,
            ticketsAtStart = options.tickets or 0,
            coinsEarned = 0,
            gemsEarned = 0,
            ticketsEarned = 0,
            known = false,
        }
        return self.session
    end

    function self.inGame()
        return self.session ~= nil
    end

    function self.endGame(reason)
        if not self.session then
            return nil
        end
        local session = self.session
        local duration = self.sessionElapsed()
        local entry = {
            coins = session.coinsEarned,
            gems = session.gemsEarned,
            tickets = session.ticketsEarned,
            duration = duration,
            reason = reason or "exit",
            finishedAt = Util.timestamp(),
        }
        self.lastGame = entry
        self.gamesTotal = self.gamesTotal + 1
        self.coinsTotal = self.coinsTotal + entry.coins
        self.gemsTotal = self.gemsTotal + entry.gems
        pushHistory(entry)
        self.session = nil
        self.refreshPerHour()
        return entry
    end

    -- Обработка нового значения баланса.
    -- Возвращает {coins = delta, gems = delta, earnedTotal = ...}
    function self.pushBalance(coins, gems, tickets)
        local deltaCoins = 0
        local deltaGems = 0
        local deltaTickets = 0
        local firstSample = self.lastCoins == nil

        if coins ~= nil then
            if self.lastCoins ~= nil and coins > self.lastCoins then
                deltaCoins = coins - self.lastCoins
            end
            self.lastCoins = coins
        end
        if gems ~= nil then
            if self.lastGems ~= nil and gems > self.lastGems then
                deltaGems = gems - self.lastGems
            end
            self.lastGems = gems
        end
        if tickets ~= nil then
            if self.lastTickets ~= nil and tickets > self.lastTickets then
                deltaTickets = tickets - self.lastTickets
            end
            self.lastTickets = tickets
        end

        if self.session then
            if firstSample and coins ~= nil then
                self.session.coinsAtStart = coins - deltaCoins
            end
            self.session.coinsEarned = self.session.coinsEarned + deltaCoins
            self.session.gemsEarned = self.session.gemsEarned + deltaGems
            self.session.ticketsEarned = self.session.ticketsEarned + deltaTickets
            self.session.known = true
        end

        self.refreshPerHour()
        return {
            coins = deltaCoins,
            gems = deltaGems,
            tickets = deltaTickets,
            sessionCoins = self.session and self.session.coinsEarned or 0,
            sessionGems = self.session and self.session.gemsEarned or 0,
        }
    end

    -- Сброс опорной точки (например, при смене аккаунта), чтобы не было ложных дельт.
    function self.resync(coins, gems, tickets)
        self.lastCoins = coins
        self.lastGems = gems
        self.lastTickets = tickets
        if self.session then
            self.session.coinsAtStart = coins or 0
            self.session.gemsAtStart = gems or 0
            self.session.ticketsAtStart = tickets or 0
        end
    end

    function self.refreshPerHour()
        local elapsed = self.sessionElapsed()
        if self.session and elapsed > 3 then
            local hours = elapsed / 3600
            self.earningsPerHour.coins = self.session.coinsEarned / hours
            self.earningsPerHour.gems = self.session.gemsEarned / hours
        elseif self.lastGame and self.lastGame.duration > 3 then
            local hours = self.lastGame.duration / 3600
            self.earningsPerHour.coins = self.lastGame.coins / hours
            self.earningsPerHour.gems = self.lastGame.gems / hours
        else
            self.earningsPerHour.coins = 0
            self.earningsPerHour.gems = 0
        end
        return self.earningsPerHour
    end

    function self.stats()
        local session = self.session
        return {
            inGame = session ~= nil,
            elapsed = self.sessionElapsed(),
            sessionCoins = session and session.coinsEarned or 0,
            sessionGems = session and session.gemsEarned or 0,
            sessionTickets = session and session.ticketsEarned or 0,
            lastGame = self.lastGame,
            gamesTotal = self.gamesTotal,
            coinsTotal = self.coinsTotal,
            gemsTotal = self.gemsTotal,
            perHourCoins = self.earningsPerHour.coins,
            perHourGems = self.earningsPerHour.gems,
        }
    end

    function self.historyRows(count)
        return self.history
    end

    function self.resetSession()
        self.session = nil
        self.lastCoins = nil
        self.lastGems = nil
        self.lastTickets = nil
        self.earningsPerHour = { coins = 0, gems = 0 }
    end

    function self.resetAll()
        self.resetSession()
        self.lastGame = nil
        self.gamesTotal = 0
        self.coinsTotal = 0
        self.gemsTotal = 0
        self.history = {}
    end

    return self
end

return Tracker
end

MODULE_DEFS['game.api'] = function(require)
-- Доступ к данным игры: баланс монет/гемов, определение места.
--
-- ВАЖНО: скрипт не угадывает внутренние названия игры. Все источники
-- задаются в конфиге (раздел «Настройки» -> «Источники валюты»).
--
-- Порядок попыток: remotes -> leaderstats -> playerstats -> ui -> last known.
-- Если у тебя есть точный путь к балансу — впиши его в конфиг, это надёжнее всего.
local Api = {}

Api.new = function(env)
    env = env or {}
    local Util = env.util
    local Config = env.config

    local self = {
        lastCoins = nil,
        lastGems = nil,
        lastSource = "-",
        remoteFound = {},
        guiCache = {},
        guiCacheAt = 0,
        scans = 0,
        errors = {},
    }

    local function roblox()
        if type(game) ~= "userdata" and type(game) ~= "table" then
            return nil
        end
        return game
    end

    local function service(name)
        local gameObject = roblox()
        if not gameObject then
            return nil
        end
        local ok, value = pcall(function()
            return gameObject:GetService(name)
        end)
        if ok then
            return value
        end
        return nil
    end

    function self.services()
        return {
            players = service("Players"),
            replicated = service("ReplicatedStorage"),
            runService = service("RunService"),
            marketplace = service("MarketplaceService"),
            userInput = service("UserInputService"),
        }
    end

    function self.localPlayer()
        local players = service("Players")
        if not players then
            return nil
        end
        local ok, player = pcall(function()
            return players.LocalPlayer
        end)
        if ok then
            return player
        end
        return nil
    end

    function self.myAccount()
        local player = self.localPlayer()
        if not player then
            return "0", "?"
        end
        local ok, id = pcall(function()
            return player.UserId
        end)
        local okName, name = pcall(function()
            return player.DisplayName or player.Name
        end)
        return tostring(ok and id or 0), tostring(okName and name or "?")
    end

    function self.placeId()
        local gameObject = roblox()
        if not gameObject then
            return 0
        end
        local ok, id = pcall(function()
            return gameObject.PlaceId
        end)
        return ok and tonumber(id) or 0
    end

    -- Поиск объекта по пути "A/B/C" или "A.B.C" --------------------------------
    local function resolvePath(root, path)
        if root == nil or path == nil then
            return nil
        end
        path = tostring(path)
        if path == "" then
            return nil
        end
        local current = root
        for part in path:gmatch("[^/%.\n]+") do
            if current == nil then
                return nil
            end
            local ok, child = pcall(function()
                if type(current) == "userdata" or type(current) == "table" then
                    return current:FindFirstChild(part)
                end
                return nil
            end)
            if not ok then
                return nil
            end
            current = child
        end
        return current
    end
    self.resolvePath = resolvePath

    local function valueOf(instance)
        if instance == nil then
            return nil
        end
        local ok, value = pcall(function()
            return instance.Value
        end)
        if ok and type(value) == "number" then
            return value
        end
        return nil
    end

    -- Ремуты -------------------------------------------------------------------
    -- Путь может быть полным ("Remotes/GetCoins") или просто именем объекта
    -- ("GetCoins"): во втором случае ищем по всему ReplicatedStorage, у игрока
    -- и в PlayerGui.
    local function searchByName(root, name)
        if root == nil or name == nil or name == "" then
            return nil
        end
        local ok, found = pcall(function()
            return root:FindFirstChild(name, true)
        end)
        if ok and found then
            return found
        end
        return nil
    end

    local function describeRemote(path)
        path = tostring(path or "")
        if path == "" then
            return nil
        end
        local replicated = service("ReplicatedStorage")
        local player = self.localPlayer()
        local target = resolvePath(replicated, path)
        if target == nil then
            target = resolvePath(player, path)
        end
        if target == nil and path:find("[/%.]") == nil then
            target = searchByName(replicated, path)
                or searchByName(player, path)
                or searchByName(resolvePath(player, "PlayerGui"), path)
        elseif target == nil then
            -- Путь указан частично: ищем последний сегмент по имени.
            local segments = {}
            for segment in path:gmatch("[^/]+") do
                segments[#segments + 1] = segment
            end
            local lastName = segments[#segments] or path
            target = searchByName(replicated, lastName) or searchByName(player, lastName)
        end
        return target
    end

    local unpackFn = unpack or table.unpack

    local function invokeRemote(target, mode, args, timeoutSeconds)
        if target == nil then
            return nil
        end
        args = args or {}
        local timeout = timeoutSeconds or 2
        local result = nil
        local finished = false
        local spawn = (typeof ~= nil and type(task) == "table" and task.spawn) or coroutine.wrap
        local yield = (type(task) == "table" and task.wait) or wait
        if type(yield) ~= "function" then
            yield = function(seconds)
                local until_ = os.clock() + (seconds or 0)
                while os.clock() < until_ do end
            end
        end
        if type(spawn) == "function" then
            pcall(spawn, function()
                local ok, value = pcall(function()
                    if mode == "FireServer" then
                        target:FireServer(unpackFn(args))
                        return nil
                    end
                    return target:InvokeServer(unpackFn(args))
                end)
                if ok then
                    result = value
                else
                    self.errors[#self.errors + 1] = tostring(value)
                end
                finished = true
            end)
        end
        local started = os.clock()
        while not finished and os.clock() - started < timeout do
            pcall(yield, 0.05)
        end
        return result, finished
    end

    local function readRemoteValue(path, mode, field, timeoutSeconds, capital)
        if path == nil or path == "" then
            return nil
        end
        local target = describeRemote(path)
        if target == nil then
            return nil
        end
        local value = invokeRemote(target, mode, {}, timeoutSeconds)
        if type(value) == "number" then
            return value
        end
        if type(value) == "table" then
            local lower = tostring(field or ""):lower()
            return tonumber(value[field])
                or tonumber(value[capital])
                or tonumber(value[lower])
                or tonumber(value[capital .. "s"])
        end
        return nil
    end

    local function readFromRemotes()
        local spec = Config.currency.remotes
        local coins = readRemoteValue(spec.coins, spec.coinsMode, spec.coinsField, spec.timeoutSeconds, "Coins")
        local gems = readRemoteValue(spec.gems, spec.gemsMode, spec.gemsField, spec.timeoutSeconds, "Gems")
        local tickets = nil
        if Config.ui and Config.ui.useTickets then
            tickets = readRemoteValue(spec.tickets, spec.ticketsMode, spec.ticketsField, spec.timeoutSeconds, "Tickets")
        end
        if coins == nil and gems == nil and tickets == nil then
            return nil
        end
        return coins, gems, "remote", tickets
    end

    -- leaderstats / папки игрока -------------------------------------------------
    local function readFromPlayerPath(path)
        local player = self.localPlayer()
        if not player then
            return nil
        end
        local instance = resolvePath(player, path)
        return valueOf(instance)
    end

    local function readFromPlayerFolders()
        local spec = Config.currency.leaderstats
        local alt = Config.currency.playerstats
        local wantTickets = Config.ui and Config.ui.useTickets
        local coins = readFromPlayerPath(spec.coins) or readFromPlayerPath(alt.coins)
        local gems = readFromPlayerPath(spec.gems) or readFromPlayerPath(alt.gems)
        local tickets = nil
        if wantTickets then
            tickets = readFromPlayerPath(spec.tickets) or readFromPlayerPath(alt.tickets)
        end
        if coins == nil and gems == nil and tickets == nil then
            return nil
        end
        return coins, gems, "leaderstats", tickets
    end


    -- Свои окна (HUD, меню, уведомления) не должны попадать в парсинг баланса.
    local OWN_GUI_PREFIX = "TDSHub"
    local function isOwnGui(instance)
        local current = instance
        local guard = 0
        while current and guard < 12 do
            guard = guard + 1
            local ok, name = pcall(function()
                return current.Name
            end)
            if ok and type(name) == "string" and name:sub(1, #OWN_GUI_PREFIX) == OWN_GUI_PREFIX then
                return true
            end
            local fine, parent = pcall(function()
                return current.Parent
            end)
            if not fine then
                break
            end
            current = parent
        end
        return false
    end

    -- HUD: ищем текст с числом рядом со словом coins/gems ------------------------
    local function collectGuiTexts(keyword)
        local player = self.localPlayer()
        if not player then
            return {}
        end
        local playerGui = resolvePath(player, "PlayerGui")
        if playerGui == nil then
            return {}
        end
        local out = {}
        local ok, descendants = pcall(function()
            return playerGui:GetDescendants()
        end)
        if not ok then
            return out
        end
        local needle = tostring(keyword or ""):lower()
        for _, instance in ipairs(descendants) do
            local fine, className = pcall(function()
                return instance.ClassName
            end)
            if fine and (className == "TextLabel" or className == "TextButton" or className == "TextBox")
                and not isOwnGui(instance) then
                local fineName, name = pcall(function()
                    return instance.Name
                end)
                local fineText, text = pcall(function()
                    return instance.Text
                end)
                if fineText and type(text) == "string" and text ~= "" then
                    local lowerName = fineName and (tostring(name):lower()) or ""
                    local lowerText = text:lower()
                    if (needle ~= "" and lowerName:find(needle, 1, true))
                        or (needle ~= "" and lowerText:find(needle, 1, true))
                        or lowerName:find("coin", 1, true) and lowerName == ""
                    then
                        out[#out + 1] = {
                            value = Util.parseNumberText(text),
                            name = name,
                            text = text,
                            hasDigits = text:find("%d") ~= nil,
                        }
                    end
                end
            end
        end
        return out
    end

    local function bestGuiValue(keyword)
        local candidates = collectGuiTexts(keyword)
        local best = nil
        for _, candidate in ipairs(candidates) do
            if candidate.hasDigits and candidate.value and candidate.value > 0 then
                if best == nil or candidate.value > best.value then
                    best = candidate
                end
            end
        end
        return best and best.value or nil
    end

    local function readFromGui()
        if not Config.currency.ui.enabled then
            return nil
        end
        local coins = bestGuiValue(Config.currency.ui.coins)
        local gems = bestGuiValue(Config.currency.ui.gems)
        local tickets = nil
        if Config.ui and Config.ui.useTickets then
            tickets = bestGuiValue(Config.currency.ui.tickets)
        end
        if coins == nil and gems == nil and tickets == nil then
            return nil
        end
        return coins, gems, "hud", tickets
    end

    -- Основная функция -----------------------------------------------------------
    -- Возвращает: coins, gems, source, diagnostic
    function self.readBalance()
        self.scans = self.scans + 1
        local sources = Config.currency.sources or {}
        local diagnostic = {}
        for _, source in ipairs(sources) do
            local ok, coins, gems, label, tickets = pcall(function()
                if source == "remotes" then
                    return readFromRemotes()
                elseif source == "leaderstats" or source == "playerstats" then
                    return readFromPlayerFolders()
                elseif source == "ui" then
                    return readFromGui()
                elseif source == "custom" and type(Config.currency.custom) == "function" then
                    local result = Config.currency.custom(env)
                    if type(result) == "table" then
                        return result.coins, result.gems, "custom", result.tickets
                    end
                end
                return nil
            end)
            diagnostic[#diagnostic + 1] = source .. (ok and "" or ":ошибка")
            if ok and (coins ~= nil or gems ~= nil or tickets ~= nil) then
                if coins ~= nil then
                    self.lastCoins = coins
                end
                if gems ~= nil then
                    self.lastGems = gems
                end
                if tickets ~= nil then
                    self.lastTickets = tickets
                end
                self.lastSource = label or source
                return coins, gems, self.lastSource, diagnostic, tickets
            end
        end
        if Config.currency.cacheOnFail then
            return self.lastCoins, self.lastGems, "cache", diagnostic, self.lastTickets
        end
        return nil, nil, "none", diagnostic, nil
    end


    -- Диагностика: ищем, откуда вообще можно взять баланс ------------------------
    -- Возвращает список кандидатов, чтобы пользователь выбрал нужный путь.
    local MONEY_WORDS = { "coin", "cash", "money", "gem", "diamond", "ticket", "currency", "balance", "token" }

    local function looksLikeMoney(text)
        local lowered = tostring(text or ""):lower()
        for _, word in ipairs(MONEY_WORDS) do
            if lowered:find(word, 1, true) then
                return true, word
            end
        end
        return false, nil
    end

    local function pathOf(instance, root)
        local parts = {}
        local current = instance
        local guard = 0
        while current and current ~= root and guard < 20 do
            guard = guard + 1
            local ok, name = pcall(function()
                return current.Name
            end)
            if not ok then
                break
            end
            table.insert(parts, 1, tostring(name))
            local fine, parent = pcall(function()
                return current.Parent
            end)
            if not fine then
                break
            end
            current = parent
        end
        if current == root then
            return table.concat(parts, "/")
        end
        return nil
    end

    function self.scan()
        local result = { numbers = {}, remotes = {}, hud = {}, notes = {} }

        local player = self.localPlayer()
        if player then
            local ok, descendants = pcall(function()
                return player:GetDescendants()
            end)
            if ok then
                for _, instance in ipairs(descendants) do
                    local fineClass, className = pcall(function()
                        return instance.ClassName
                    end)
                    if fineClass and (className == "IntValue" or className == "NumberValue" or className == "StringValue") then
                        local fineValue, value = pcall(function()
                            return instance.Value
                        end)
                        local numeric = tonumber(value)
                        if fineValue and numeric ~= nil then
                            local path = pathOf(instance, player)
                            if path then
                                local isMoney, word = looksLikeMoney(path)
                                result.numbers[#result.numbers + 1] = {
                                    path = path,
                                    value = numeric,
                                    money = isMoney,
                                    word = word,
                                }
                            end
                        end
                    end
                end
            end
        end

        local replicated = service("ReplicatedStorage")
        if replicated then
            local ok, descendants = pcall(function()
                return replicated:GetDescendants()
            end)
            if ok then
                for _, instance in ipairs(descendants) do
                    local fineClass, className = pcall(function()
                        return instance.ClassName
                    end)
                    if fineClass and (className == "RemoteFunction" or className == "RemoteEvent" or className == "BindableFunction") then
                        local fineName, name = pcall(function()
                            return instance.Name
                        end)
                        local isMoney, word = looksLikeMoney(fineName and name or "")
                        if fineName and isMoney then
                            local fullPath = pathOf(instance, replicated)
                            result.remotes[#result.remotes + 1] = {
                                path = fullPath or tostring(name),
                                name = tostring(name),
                                className = className,
                                word = word,
                                kind = (className == "RemoteFunction") and "InvokeServer" or "FireServer",
                            }
                        end
                    end
                end
            end
        end

        local gui = player and resolvePath(player, "PlayerGui")
        if gui then
            local ok, descendants = pcall(function()
                return gui:GetDescendants()
            end)
            if ok then
                for _, instance in ipairs(descendants) do
                    local fineClass, className = pcall(function()
                        return instance.ClassName
                    end)
                    if fineClass and (className == "TextLabel" or className == "TextButton") and not isOwnGui(instance) then
                        local fineText, text = pcall(function()
                            return instance.Text
                        end)
                        if fineText and type(text) == "string" and text:find("%d") then
                            local isMoney, word = looksLikeMoney(text)
                            local fineName, name = pcall(function()
                                return instance.Name
                            end)
                            if isMoney or (fineName and looksLikeMoney(name)) then
                                result.hud[#result.hud + 1] = {
                                    name = tostring(name),
                                    text = text,
                                    value = Util.parseNumberText(text),
                                    word = word,
                                }
                            end
                        end
                    end
                end
            end
        end

        if #result.numbers == 0 and #result.remotes == 0 then
            result.notes[#result.notes + 1] = "Ничего не найдено: у игры закрытые данные, впиши путь вручную."
        end
        return result
    end

    -- Быстрая попытка подставить лучший найденный источник в конфиг.
    function self.autoconfigure(scan)
        scan = scan or self.scan()
        local changed = {}
        for _, item in ipairs(scan.numbers) do
            if item.money then
                if item.word == "coin" or item.word == "cash" or item.word == "money" then
                    if changed.coins == nil then
                        Config.currency.leaderstats.coins = item.path
                        changed.coins = item.path
                    end
                elseif item.word == "gem" or item.word == "diamond" then
                    if changed.gems == nil then
                        Config.currency.leaderstats.gems = item.path
                        changed.gems = item.path
                    end
                elseif item.word == "ticket" then
                    if changed.tickets == nil then
                        Config.currency.leaderstats.tickets = item.path
                        changed.tickets = item.path
                    end
                end
            end
        end
        for _, item in ipairs(scan.remotes) do
            if item.name:lower():find("coin", 1, true) or item.name:lower():find("cash", 1, true) then
                if changed.remoteCoins == nil then
                    Config.currency.remotes.coins = item.path
                    Config.currency.remotes.coinsMode = item.kind
                    changed.remoteCoins = item.path
                end
            elseif item.name:lower():find("gem", 1, true) then
                if changed.remoteGems == nil then
                    Config.currency.remotes.gems = item.path
                    Config.currency.remotes.gemsMode = item.kind
                    changed.remoteGems = item.path
                end
            elseif item.name:lower():find("ticket", 1, true) then
                if changed.remoteTickets == nil then
                    Config.currency.remotes.tickets = item.path
                    Config.currency.remotes.ticketsMode = item.kind
                    changed.remoteTickets = item.path
                end
            end
        end
        return changed
    end

    function self.hint()
        return "Источники валюты настраиваются в «Настройки → Валюта». Сейчас: "
            .. table.concat(Config.currency.sources or {}, " → ")
    end

    return self
end

return Api
end

MODULE_DEFS['game.lobby'] = function(require)
-- Определение «лобби или матч» и авто-вход в игру из лобби.
local Lobby = {}

Lobby.new = function(env)
    env = env or {}
    local Util = env.util
    local Config = env.config

    local self = {}

    local function api()
        return env.api
    end

    local function lower(text)
        return tostring(text or ""):lower()
    end

    local function matchesAny(text, keywords)
        local haystack = lower(text)
        for _, keyword in ipairs(keywords or {}) do
            local needle = lower(keyword)
            if needle ~= "" and haystack:find(needle, 1, true) then
                return true
            end
        end
        return false
    end

    function self.placeName()
        local gameApi = api()
        if not gameApi then
            return ""
        end
        local ok, name = pcall(function()
            return game.Name
        end)
        if ok and type(name) == "string" then
            return name
        end
        return ""
    end

    function self.detect()
        local gameApi = api()
        if not gameApi then
            return "unknown"
        end
        local placeId = gameApi.placeId()
        local name = self.placeName()
        local rules = Config.places
        if rules.forceMode == "game" then
            return "game"
        elseif rules.forceMode == "lobby" then
            return "lobby"
        end
        if Util.contains(rules.lobbyPlaceIds, placeId) then
            return "lobby"
        end
        if Util.contains(rules.gamePlaceIds, placeId) then
            return "game"
        end
        if matchesAny(name, rules.lobbyKeywords) then
            return "lobby"
        end
        if matchesAny(name, rules.gameKeywords) then
            return "game"
        end
        -- Если в лобби игрок обычно стоит в «меню» — эвристика по персонажу.
        local player = gameApi.localPlayer()
        if player then
            local ok, character = pcall(function()
                return player.Character
            end)
            if ok and character == nil then
                return "lobby"
            end
        end
        return "unknown"
    end

    local function isButton(instance)
        if instance == nil then
            return false
        end
        local ok, className = pcall(function()
            return instance.ClassName
        end)
        if not ok then
            return false
        end
        return className == "TextButton" or className == "ImageButton"
    end

    local function buttonPressed(button)
        local ok, _ = pcall(function()
            -- У части кнопок срабатывает Activate, у остальных — через сигнал MouseButton1Click.
            if type(getconnections) == "function" then
                local connections = getconnections(button.MouseButton1Click)
                if connections and #connections > 0 then
                    for _, connection in ipairs(connections) do
                        if type(connection.Fire) == "function" then
                            connection:Fire()
                            return
                        end
                    end
                end
            end
            if type(firesignal) == "function" then
                firesignal(button.MouseButton1Click)
            end
        end)
        if not ok then
            return false
        end
        return true
    end

    -- Ищем кнопку «играть» в PlayerGui по списку имён.
    function self.findPlayButton()
        local gameApi = api()
        if not gameApi then
            return nil, "нет доступа к игре"
        end
        local player = gameApi.localPlayer()
        if not player then
            return nil, "нет LocalPlayer"
        end
        local playerGui = gameApi.resolvePath(player, "PlayerGui")
        if playerGui == nil then
            return nil, "нет PlayerGui"
        end
        local ok, descendants = pcall(function()
            return playerGui:GetDescendants()
        end)
        if not ok then
            return nil, "ошибка обхода GUI"
        end
        local wanted = {}
        for _, nameValue in ipairs(Config.places.playButtonNames or {}) do
            wanted[lower(nameValue)] = true
        end
        local fallback = nil
        for _, instance in ipairs(descendants) do
            if isButton(instance) then
                local fine, name = pcall(function()
                    return instance.Name
                end)
                local fineVisible, visible = pcall(function()
                    return instance.Visible
                end)
                if fine and visible ~= false then
                    local lowered = lower(name)
                    if wanted[lowered] then
                        return instance, nil
                    end
                    local fineText, text = pcall(function()
                        return instance.Text
                    end)
                    if fineText and type(text) == "string" then
                        local loweredText = lower(text)
                        if loweredText == "play" or loweredText == "играть" or loweredText == "start" then
                            return instance, nil
                        end
                        if rawget(Config.places, "fuzzyPlayButtons") and matchesAny(text, { "play", "start" }) then
                            fallback = fallback or instance
                        end
                    end
                end
            end
        end
        return fallback, fallback and nil or "кнопка не найдена"
    end

    function self.pressPlay()
        local button, reason = self.findPlayButton()
        if not button then
            return false, reason
        end
        buttonPressed(button)
        Util.log("нажал «играть»: %s", tostring(button.Name))
        return true
    end

    return self
end

return Lobby
end

MODULE_DEFS['game.teleport'] = function(require)
-- Авто-загрузка хаба после телепорта в игру/лобби.
--
-- Как это работает:
--   1) Шапка релиза сохраняет исходник скрипта в файл и создаёт загрузчик
--      (getgenv().TDSHubLoader), который умеет запускать скрипт заново.
--   2) При смене PlaceId (лобби <-> матч) хаб перезапускает сам себя из файла.
--   3) Если экзекьютор поддерживает queue_on_teleport — работаем и после
--      закрытия/пересоздания клиента.
local Teleport = {}

Teleport.new = function(env)
    env = env or {}
    local Util = env.util
    local Config = env.config

    local self = {
        lastPlaceId = nil,
        reinjectCount = 0,
        watching = false,
        queueRegistered = false,
    }

    local function api()
        return rawget(env, "api")
    end

    local function getLoader()
        if type(getgenv) ~= "function" then
            return nil
        end
        local ok, genv = pcall(getgenv)
        if not ok or type(genv) ~= "table" then
            return nil
        end
        local loader = genv.TDSHubLoader
        if type(loader) == "table" then
            return loader
        end
        return nil
    end
    self.getLoader = getLoader

    function self.placeId()
        local gameApi = api()
        if not gameApi then
            return 0
        end
        return gameApi.placeId()
    end

    function self.available()
        local loader = getLoader()
        return loader ~= nil and type(loader.inject) == "function"
    end

    -- Перезапуск хаба в текущем месте.
    function self.reinject(reason)
        local loader = getLoader()
        if not loader or type(loader.inject) ~= "function" then
            Util.warn("загрузчик недоступен — авто-перезапуск невозможен (%s)", tostring(reason))
            return false
        end
        self.reinjectCount = self.reinjectCount + 1
        Util.log("перезапуск хаба: %s", tostring(reason))
        local ok, err = pcall(loader.inject, reason or "reinject")
        if not ok then
            Util.warn("не удалось перезапустить: %s", tostring(err))
        end
        return ok
    end

    -- queue_on_teleport: работает даже при полной перезагрузке клиента.
    function self.registerQueueOnTeleport()
        if type(queue_on_teleport) ~= "function" then
            return false, "queue_on_teleport не поддерживается"
        end
        local loader = getLoader()
        if not loader then
            return false, "загрузчик не зарегистрирован"
        end
        local payload = loader.queueString
        if type(payload) ~= "string" or payload == "" then
            return false, "нет строки для queue_on_teleport"
        end
        local ok, err = pcall(queue_on_teleport, payload)
        if ok then
            self.queueRegistered = true
            Util.log("queue_on_teleport зарегистрирован")
            return true
        end
        Util.warn("queue_on_teleport: %s", tostring(err))
        return false, err
    end

    -- Наблюдение за сменой места.
    function self.watch()
        if self.watching then
            return
        end
        self.watching = true
        self.lastPlaceId = self.placeId()

        local gameApi = api()
        local services = gameApi and gameApi.services() or {}
        local runService = services.runService
        local players = services.players
        if not runService then
            Util.warn("RunService недоступен — авто-перезагрузка по телепорту отключена")
            return
        end

        local spawnFn = type(task) == "table" and task.spawn or coroutine.wrap
        pcall(spawnFn, function()
            local ok, err = pcall(function()
                runService.Heartbeat:Connect(function()
                    local nextPlace = self.placeId()
                    if nextPlace ~= self.lastPlaceId and nextPlace > 0 then
                        local previous = self.lastPlaceId
                        self.lastPlaceId = nextPlace
                        Util.log("смена места: %s -> %s", tostring(previous), tostring(nextPlace))
                        if env.onPlaceChanged then
                            pcall(env.onPlaceChanged, previous, nextPlace)
                        end
                    end
                end)
            end)
            if not ok then
                Util.warn("Heartbeat: %s", tostring(err))
                return
            end
            if players then
                local fine, teleportService = pcall(function()
                    return game:GetService("TeleportService")
                end)
                if fine and teleportService then
                    pcall(function()
                        teleportService.TeleportInitFailed:Connect(function(_, result, message)
                            Util.warn("телепорт не удался (%s): %s", tostring(result), tostring(message))
                        end)
                    end)
                end
            end
        end)
    end

    return self
end

return Teleport
end

MODULE_DEFS['game.autoplay'] = function(require)
-- Авто-вход в матч из лобби (по желанию). Ничего не делает, пока выключено.
local AutoPlay = {}

AutoPlay.new = function(env)
    env = env or {}
    local Util = env.util
    local Config = env.config

    local self = {
        lastAttempt = 0,
        attempts = 0,
        running = false,
    }

    function self.enabled()
        return Config.autoplay.enabled == true
    end

    function self.tryPlay(force)
        if not force and not self.enabled() then
            return false, "авто-фарм выключен"
        end
        local now = Util.now()
        if not force and now - self.lastAttempt < (Config.autoplay.cooldown or 6) then
            return false, "слишком рано"
        end
        self.lastAttempt = now
        self.attempts = self.attempts + 1
        local lobby = rawget(env, "lobby")
        if not lobby then
            return false, "нет модуля лобби"
        end
        local ok, pressed = lobby.pressPlay()
        if ok and pressed then
            return true
        end
        return false, "кнопка не найдена"
    end

    function self.stats()
        return {
            enabled = self.enabled(),
            attempts = self.attempts,
            lastAttempt = self.lastAttempt,
        }
    end

    return self
end

return AutoPlay
end

MODULE_DEFS['ui.theme'] = function(require)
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
end

MODULE_DEFS['ui.widgets'] = function(require)
-- Создание элементов интерфейса (без внешних библиотек, чтобы файл был один).
local Widgets = {}

Widgets.new = function(env)
    env = env or {}
    local Util = env.util
    local theme = env.theme

    local self = {}

    function self.create(className, props, children)
        local ok, object = pcall(Instance.new, className)
        if not ok or not object then
            Util.warn("не удалось создать %s: %s", tostring(className), tostring(object))
            return nil
        end
        for key, value in pairs(props or {}) do
            if key ~= "Parent" then
                pcall(function()
                    object[key] = value
                end)
            end
        end
        for _, child in ipairs(children or {}) do
            if child then
                pcall(function()
                    child.Parent = object
                end)
            end
        end
        if props and props.Parent then
            pcall(function()
                object.Parent = props.Parent
            end)
        end
        return object
    end

    function self.corner(parent, radius)
        self.create("UICorner", {
            CornerRadius = radius or theme.radius,
            Parent = parent,
        })
        return parent
    end

    function self.stroke(parent, color, thickness)
        return self.create("UIStroke", {
            Color = color or theme.stroke,
            Thickness = thickness or 1,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
            Parent = parent,
        })
    end

    function self.padding(parent, all)
        return self.create("UIPadding", {
            PaddingTop = UDim.new(0, all),
            PaddingBottom = UDim.new(0, all),
            PaddingLeft = UDim.new(0, all),
            PaddingRight = UDim.new(0, all),
            Parent = parent,
        })
    end

    function self.frame(parent, props)
        local options = {
            BackgroundColor3 = theme.panel,
            BorderSizePixel = 0,
            Parent = parent,
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        return self.create("Frame", options)
    end

    function self.label(parent, text, props)
        local options = {
            BackgroundTransparency = 1,
            Font = theme.font,
            TextSize = 14,
            TextColor3 = theme.text,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Center,
            Text = text or "",
            Parent = parent,
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        return self.create("TextLabel", options)
    end

    function self.button(parent, text, props)
        local options = {
            BackgroundColor3 = theme.caption or theme.panelAlt,
            AutoButtonColor = false,
            Font = theme.fontBold,
            TextSize = 13,
            TextColor3 = theme.text,
            Text = text or "",
            BorderSizePixel = 0,
            Parent = parent,
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        local button = self.create("TextButton", options)
        if button then
            self.corner(button, props and props.CornerRadius or theme.radiusSmall)
            local baseColor = button.BackgroundColor3
            button.MouseEnter:Connect(function()
                pcall(function()
                    button.BackgroundColor3 = Color3.fromRGB(
                        math.min(255, baseColor.R * 255 + 22),
                        math.min(255, baseColor.G * 255 + 22),
                        math.min(255, baseColor.B * 255 + 22)
                    )
                end)
            end)
            button.MouseLeave:Connect(function()
                pcall(function()
                    button.BackgroundColor3 = baseColor
                end)
            end)
        end
        return button
    end

    function self.textBox(parent, placeholder, props)
        local options = {
            BackgroundColor3 = theme.panelAlt,
            Font = theme.font,
            TextSize = 13,
            TextColor3 = theme.text,
            PlaceholderText = placeholder or "",
            PlaceholderColor3 = theme.muted,
            Text = "",
            ClearTextOnFocus = false,
            BorderSizePixel = 0,
            TextXAlignment = Enum.TextXAlignment.Left,
            Parent = parent,
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        local box = self.create("TextBox", options)
        self.corner(box, theme.radiusSmall)
        self.stroke(box, theme.stroke, 1)
        return box
    end

    function self.scroll(parent, props)
        local options = {
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ScrollBarThickness = 4,
            CanvasSize = UDim2.new(0, 0, 0, 0),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            Parent = parent,
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        local frame = self.create("ScrollingFrame", options)
        self.create("UIPadding", {
            PaddingRight = UDim.new(0, 6),
            PaddingTop = UDim.new(0, 2),
            PaddingBottom = UDim.new(0, 2),
            Parent = frame,
        })
        self.create("UIListLayout", {
            Padding = UDim.new(0, 8),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = frame,
        })
        return frame
    end

    -- Вертикальный список внутри карточки: элементы не накладываются друг на друга,
    -- а высота карточки подстраивается сама.
    function self.vlist(parent, padding)
        return self.create("UIListLayout", {
            Padding = UDim.new(0, padding or 6),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = parent,
        })
    end

    function self.divider(parent, props)
        return self.create("Frame", {
            BackgroundColor3 = theme.stroke,
            Size = UDim2.new(1, 0, 0, 1),
            BorderSizePixel = 0,
            Parent = parent,
        })
    end

    function self.toggle(parent, labelText, initial, onChange)
        local row = self.frame(parent, {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(1, 0, 0, 38),
        })
        self.corner(row, theme.radiusSmall)
        self.label(row, labelText, {
            Size = UDim2.new(1, -70, 1, 0),
            Position = UDim2.new(0, 12, 0, 0),
            TextSize = 13,
        })
        local track = self.frame(row, {
            BackgroundColor3 = initial and theme.accent or theme.stroke,
            Size = UDim2.new(0, 40, 0, 20),
            Position = UDim2.new(1, -52, 0.5, -10),
        })
        self.corner(track, UDim.new(1, 0))
        local knob = self.frame(track, {
            BackgroundColor3 = Color3.fromRGB(255, 255, 255),
            Size = UDim2.new(0, 14, 0, 14),
            Position = initial and UDim2.new(1, -17, 0.5, -7) or UDim2.new(0, 3, 0.5, -7),
        })
        self.corner(knob, UDim.new(1, 0))
        local click = self.create("TextButton", {
            BackgroundTransparency = 1,
            Text = "",
            Size = UDim2.new(1, 0, 1, 0),
            Parent = row,
        })
        local state = initial and true or false
        local function paint()
            pcall(function()
                track.BackgroundColor3 = state and theme.accent or theme.stroke
                knob.Position = state and UDim2.new(1, -17, 0.5, -7) or UDim2.new(0, 3, 0.5, -7)
            end)
        end
        click.MouseButton1Click:Connect(function()
            state = not state
            paint()
            if onChange then
                pcall(onChange, state)
            end
        end)
        row.setValue = function(value)
            state = value and true or false
            paint()
        end
        return row
    end

    function self.progress(parent, percent, color)
        local track = self.frame(parent, {
            BackgroundColor3 = theme.stroke,
            Size = UDim2.new(1, 0, 0, 8),
        })
        self.corner(track, UDim.new(1, 0))
        local fill = self.frame(track, {
            BackgroundColor3 = color or theme.accent,
            Size = UDim2.new(Util.clamp(percent or 0, 0, 100) / 100, 0, 1, 0),
        })
        self.corner(fill, UDim.new(1, 0))
        track.setPercent = function(value, fillColor)
            pcall(function()
                fill.Size = UDim2.new(Util.clamp(value or 0, 0, 100) / 100, 0, 1, 0)
                if fillColor then
                    fill.BackgroundColor3 = fillColor
                end
            end)
        end
        return track
    end

    function self.card(parent, props)
        local options = {
            BackgroundColor3 = theme.card,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Parent = parent,
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        local card = self.create("Frame", options)
        self.corner(card, theme.radius)
        self.create("UIPadding", {
            PaddingTop = UDim.new(0, 10),
            PaddingBottom = UDim.new(0, 10),
            PaddingLeft = UDim.new(0, 12),
            PaddingRight = UDim.new(0, 12),
            Parent = card,
        })
        return card
    end

    function self.statRow(parent, title)
        local row = self.frame(parent, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 22),
        })
        self.label(row, title, {
            Size = UDim2.new(0.55, 0, 1, 0),
            TextColor3 = theme.muted,
            TextSize = 13,
        })
        local value = self.label(row, "—", {
            Size = UDim2.new(0.45, -4, 1, 0),
            Position = UDim2.new(0.55, 0, 0, 0),
            TextColor3 = theme.text,
            TextXAlignment = Enum.TextXAlignment.Right,
            TextSize = 13,
            Font = theme.fontBold,
        })
        row.setValue = function(text, color)
            pcall(function()
                value.Text = text or "—"
                value.TextColor3 = color or theme.text
            end)
        end
        return row
    end

    function self.chip(parent, text, color)
        local chip = self.create("TextLabel", {
            BackgroundColor3 = color or theme.panelAlt,
            Font = theme.fontBold,
            TextSize = 11,
            TextColor3 = theme.text,
            Text = text or "",
            Size = UDim2.new(0, 0, 0, 20),
            AutomaticSize = Enum.AutomaticSize.X,
            BorderSizePixel = 0,
            Parent = parent,
        })
        self.corner(chip, UDim.new(1, 0))
        self.create("UIPadding", {
            PaddingLeft = UDim.new(0, 8),
            PaddingRight = UDim.new(0, 8),
            Parent = chip,
        })
        chip.setColor = function(newColor)
            pcall(function()
                chip.BackgroundColor3 = newColor
            end)
        end
        return chip
    end

    return self
end

return Widgets
end

MODULE_DEFS['ui.notify'] = function(require)
-- Всплывающие уведомления в правом верхнем углу.
local Notify = {}

Notify.new = function(env)
    env = env or {}
    local theme = env.theme
    local widgets = env.widgets
    local Util = env.util

    local self = {
        enabled = true,
        items = {},
        maxItems = 4,
    }

    local function parentGui()
        local api = env.api
        if api then
            local player = api.localPlayer()
            if player then
                local gui = api.resolvePath(player, "PlayerGui")
                if gui then
                    return gui
                end
            end
        end
        return nil
    end

    function self.push(text, kind)
        if not self.enabled then
            return nil
        end
        local gui = parentGui()
        if not gui then
            return nil
        end
        local color = theme.panel
        local accent = theme.accent
        if kind == "success" then
            accent = theme.green
        elseif kind == "error" then
            accent = theme.red
        elseif kind == "warn" then
            accent = theme.yellow
        end

        local holder = gui:FindFirstChild("TDSHubNotifications")
        if holder == nil then
            holder = widgets.create("ScreenGui", {
                Name = "TDSHubNotifications",
                ResetOnSpawn = false,
                IgnoreGuiInset = true,
                DisplayOrder = 100000,
                Parent = gui,
            })
        end

        local frame = widgets.frame(holder, {
            BackgroundColor3 = color,
            Size = UDim2.new(0, 260, 0, 44),
            Position = UDim2.new(1, -20, 0, 20),
            AnchorPoint = Vector2.new(1, 0),
        })
        widgets.corner(frame, theme.radiusSmall)
        widgets.stroke(frame, accent, 1)
        widgets.create("Frame", {
            BackgroundColor3 = accent,
            Size = UDim2.new(0, 3, 1, 0),
            BorderSizePixel = 0,
            Parent = frame,
        })
        widgets.label(frame, text, {
            Size = UDim2.new(1, -24, 1, 0),
            Position = UDim2.new(0, 14, 0, 0),
            TextWrapped = true,
            TextSize = 12,
            TextYAlignment = Enum.TextYAlignment.Center,
        })
        table.insert(self.items, 1, frame)
        while #self.items > self.maxItems do
            local oldest = table.remove(self.items)
            if oldest then
                oldest:Destroy()
            end
        end

        local spawnFn = type(task) == "table" and task.spawn or function(fn) pcall(fn) end
        spawnFn(function()
            local waitFn = type(task) == "table" and task.wait or wait
            pcall(waitFn, 3.5)
            pcall(function()
                for index, item in ipairs(self.items) do
                    if item == frame then
                        table.remove(self.items, index)
                        break
                    end
                end
                frame:Destroy()
            end)
        end)
        Util.log("уведомление: %s", text)
        return frame
    end

    function self.success(text)
        return self.push(text, "success")
    end

    function self.error(text)
        return self.push(text, "error")
    end

    function self.warn(text)
        return self.push(text, "warn")
    end

    return self
end

return Notify
end

MODULE_DEFS['ui.hud'] = function(require)
-- Маленький HUD на экране: монеты, гемы, статус заказа, кнопка открытия окна.
-- Именно его клиент называет «меню второе» — оно обновляется само.
local Hud = {}

Hud.new = function(env)
    env = env or {}
    local theme = env.theme
    local widgets = env.widgets
    local Util = env.util

    local self = {
        gui = nil,
        labels = {},
        visible = true,
    }

    local function parentGui()
        local api = env.api
        if not api then
            return nil
        end
        local player = api.localPlayer()
        if not player then
            return nil
        end
        local ok, gui = pcall(function()
            return player:WaitForChild("PlayerGui", 10)
        end)
        if ok and gui then
            return gui
        end
        return api.resolvePath(player, "PlayerGui")
    end

    function self.build()
        if self.gui then
            return self.gui
        end
        local guiParent = parentGui()
        if not guiParent then
            Util.warn("HUD: PlayerGui не найден")
            return nil
        end
        local gui = widgets.create("ScreenGui", {
            Name = "TDSHubHud",
            ResetOnSpawn = false,
            IgnoreGuiInset = true,
            DisplayOrder = 99999,
            Parent = guiParent,
        })
        self.gui = gui

        local panel = widgets.frame(gui, {
            BackgroundColor3 = theme.panel,
            BackgroundTransparency = theme.transparency,
            Size = UDim2.new(0, 230, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Position = UDim2.new(0, 16, 0, 16),
        })
        widgets.corner(panel, theme.radius)
        widgets.stroke(panel, theme.stroke, 1)
        widgets.create("UIPadding", {
            PaddingTop = UDim.new(0, 10),
            PaddingBottom = UDim.new(0, 10),
            PaddingLeft = UDim.new(0, 12),
            PaddingRight = UDim.new(0, 12),
            Parent = panel,
        })
        widgets.create("UIListLayout", {
            Padding = UDim.new(0, 4),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = panel,
        })

        local titleRow = widgets.frame(panel, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 20),
            LayoutOrder = 1,
        })
        widgets.label(titleRow, "TDS HUB", {
            Size = UDim2.new(0.6, 0, 1, 0),
            TextColor3 = theme.accent,
            Font = theme.fontBold,
            TextSize = 13,
        })
        local status = widgets.label(titleRow, "ожидание", {
            Size = UDim2.new(0.4, 0, 1, 0),
            Position = UDim2.new(0.6, 0, 0, 0),
            TextXAlignment = Enum.TextXAlignment.Right,
            TextColor3 = theme.muted,
            TextSize = 11,
        })
        self.labels.status = status

        local function moneyRow(order, icon, color, initial)
            local row = widgets.frame(panel, {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 24),
                LayoutOrder = order,
            })
            widgets.label(row, icon, {
                Size = UDim2.new(0, 16, 1, 0),
                TextColor3 = color,
                TextSize = 15,
                Font = theme.fontBold,
            })
            local value = widgets.label(row, initial, {
                Size = UDim2.new(1, -20, 1, 0),
                Position = UDim2.new(0, 20, 0, 0),
                TextSize = 15,
                Font = theme.fontBold,
            })
            return value
        end

        self.labels.coins = moneyRow(2, "●", theme.yellow, "0")
        self.labels.gems = moneyRow(3, "◆", theme.blue, "0")
        self.labels.tickets = moneyRow(4, "▲", theme.green, "0")
        self.labels.ticketsRow = self.labels.tickets.Parent

        local sourceRow = widgets.frame(panel, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 16),
            LayoutOrder = 4,
        })
        self.labels.source = widgets.label(sourceRow, "источник: —", {
            Size = UDim2.new(1, 0, 1, 0),
            TextColor3 = theme.muted,
            TextSize = 10,
        })

        self.labels.game = widgets.label(panel, "матч: —", {
            Size = UDim2.new(1, 0, 0, 18),
            TextColor3 = theme.muted,
            TextSize = 11,
            LayoutOrder = 5,
        })

        self.labels.order = widgets.label(panel, "заказ: не принят", {
            Size = UDim2.new(1, 0, 0, 18),
            TextColor3 = theme.muted,
            TextSize = 11,
            TextWrapped = true,
            LayoutOrder = 6,
        })

        self.progress = widgets.progress(panel, 0, theme.accent)
        self.progress.LayoutOrder = 7
        self.progress.Visible = false

        local openButton = widgets.button(panel, "Открыть меню  [RShift]", {
            BackgroundColor3 = theme.accent,
            Size = UDim2.new(1, 0, 0, 26),
            TextSize = 12,
            LayoutOrder = 8,
        })
        openButton.MouseButton1Click:Connect(function()
            if env.onOpenWindow then
                pcall(env.onOpenWindow)
            end
        end)

        return gui
    end

    function self.setVisible(state)
        self.visible = state and true or false
        if self.gui then
            pcall(function()
                self.gui.Enabled = self.visible
            end)
        end
    end

    function self.toggle()
        self.setVisible(not self.visible)
        return self.visible
    end

    function self.destroy()
        if self.gui then
            pcall(function()
                self.gui:Destroy()
            end)
            self.gui = nil
        end
    end

    -- Обновление данных на экране.
    function self.update(state, tracker, orderInfo)
        if not self.gui then
            return
        end
        local snap = state.snapshot and state:snapshot() or state
        pcall(function()
            self.labels.coins.Text = snap.coinsKnown and Util.shortNumber(snap.coins) or "—"
            self.labels.gems.Text = snap.gemsKnown and Util.shortNumber(snap.gems) or "—"
            if self.labels.ticketsRow then
                local useTickets = env.config and env.config.ui and env.config.ui.useTickets
                self.labels.ticketsRow.Visible = useTickets == true
            end
            self.labels.tickets.Text = snap.ticketsKnown and Util.shortNumber(snap.tickets) or "—"
            self.labels.source.Text = "источник: " .. tostring(snap.currencySource or "—")
            local placeText = snap.placeKind == "game" and "в матче"
                or (snap.placeKind == "lobby" and "в лобби" or "место: неизвестно")
            self.labels.status.Text = placeText
            self.labels.status.TextColor3 = snap.placeKind == "game" and theme.green
                or (snap.placeKind == "lobby" and theme.yellow or theme.muted)
            if tracker then
                local stats = tracker.stats()
                if stats.inGame then
                    self.labels.game.Text = ("матч: %s · %s/%s"):format(
                        Util.formatDuration(stats.elapsed),
                        Util.shortNumber(stats.sessionCoins),
                        Util.shortNumber(stats.sessionGems)
                    )
                elseif stats.lastGame then
                    self.labels.game.Text = ("прошлая игра: %s · %s"):format(
                        Util.formatDuration(stats.lastGame.duration),
                        Util.shortNumber(stats.lastGame.coins)
                    )
                else
                    self.labels.game.Text = "матч: —"
                end
            end
            if orderInfo then
                self.labels.order.Text = orderInfo.text
                self.labels.order.TextColor3 = orderInfo.color or theme.muted
                if orderInfo.percent and orderInfo.percent > 0 and orderInfo.percent < 100 then
                    self.progress.Visible = true
                    self.progress.setPercent(orderInfo.percent, orderInfo.color or theme.accent)
                else
                    self.progress.Visible = orderInfo.percent == 100
                    self.progress.setPercent(orderInfo.percent or 0, theme.green)
                end
            end
        end)
    end

    return self
end

return Hud
end

MODULE_DEFS['ui.farm'] = function(require)
-- Раздел «Фарм»: баланс, заработок за игру, длительность, доход в час,
-- переключатель тикетов и настройки авто-входа в матч.
local FarmTab = {}

FarmTab.new = function(env)
    env = env or {}
    local theme = env.theme
    local widgets = env.widgets
    local Util = env.util

    local self = { rows = {}, refs = {} }

    function self.build(parent, ctx)
        self.ctx = ctx
        local scroll = widgets.scroll(parent, {
            Size = UDim2.new(1, 0, 1, 0),
        })
        self.refs.scroll = scroll

        -- Баланс ---------------------------------------------------------------
        local balanceCard = widgets.card(scroll)
        balanceCard.LayoutOrder = 1
        widgets.vlist(balanceCard, 6)
        local header = widgets.frame(balanceCard, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 20),
            LayoutOrder = 1,
        })
        widgets.label(header, "БАЛАНС", {
            Size = UDim2.new(0.5, 0, 1, 0),
            TextColor3 = theme.muted,
            TextSize = 11,
            Font = theme.fontBold,
        })
        self.refs.balanceChip = widgets.chip(header, "—", theme.panelAlt)
        self.refs.balanceChip.Position = UDim2.new(1, -90, 0, 0)
        self.refs.balanceChip.Size = UDim2.new(0, 88, 0, 20)
        self.refs.balanceChip.TextXAlignment = Enum.TextXAlignment.Center

        local moneyRow = widgets.frame(balanceCard, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 44),
            LayoutOrder = 2,
        })
        local function moneyBlock(x, icon, color, caption)
            local holder = widgets.frame(moneyRow, {
                BackgroundColor3 = theme.panelAlt,
                Size = UDim2.new(0.5, -6, 1, 0),
                Position = UDim2.new(x, 0, 0, 0),
            })
            widgets.corner(holder, theme.radiusSmall)
            widgets.label(holder, icon, {
                Size = UDim2.new(0, 20, 1, 0),
                Position = UDim2.new(0, 10, 0, 0),
                TextColor3 = color,
                TextSize = 18,
                Font = theme.fontBold,
            })
            local value = widgets.label(holder, "—", {
                Size = UDim2.new(1, -36, 0, 22),
                Position = UDim2.new(0, 32, 0, 6),
                TextSize = 17,
                Font = theme.fontBold,
            })
            local cap = widgets.label(holder, caption, {
                Size = UDim2.new(1, -36, 0, 14),
                Position = UDim2.new(0, 32, 0, 26),
                TextColor3 = theme.muted,
                TextSize = 10,
            })
            return value, cap
        end
        self.refs.coins, self.refs.coinsCap = moneyBlock(0, "●", theme.yellow, "монеты")
        self.refs.gems, self.refs.gemsCap = moneyBlock(0.5, "◆", theme.blue, "гемы")
        local ticketsRow = widgets.frame(balanceCard, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 44),
            LayoutOrder = 3,
        })
        local ticketsHolder = widgets.frame(ticketsRow, {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(1, 0, 1, 0),
        })
        widgets.corner(ticketsHolder, theme.radiusSmall)
        widgets.label(ticketsHolder, "▲", {
            Size = UDim2.new(0, 20, 1, 0),
            Position = UDim2.new(0, 10, 0, 0),
            TextColor3 = theme.green,
            TextSize = 18,
            Font = theme.fontBold,
        })
        self.refs.ticketsValue = widgets.label(ticketsHolder, "—", {
            Size = UDim2.new(0.5, -36, 0, 22),
            Position = UDim2.new(0, 32, 0, 6),
            TextSize = 17,
            Font = theme.fontBold,
        })
        self.refs.ticketsCap = widgets.label(ticketsHolder, "тикеты · выключены в настройках", {
            Size = UDim2.new(0.6, -36, 0, 14),
            Position = UDim2.new(0, 32, 0, 26),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        self.refs.ticketsRow = ticketsRow

        -- Статистика фарма ----------------------------------------------------
        local farmCard = widgets.card(scroll)
        farmCard.LayoutOrder = 2
        widgets.vlist(farmCard, 6)
        widgets.label(farmCard, "ФАРМ", {
            Size = UDim2.new(1, 0, 0, 18),
            TextColor3 = theme.muted,
            TextSize = 11,
            Font = theme.fontBold,
        })
        local farmBody = widgets.frame(farmCard, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 2,
        })
        widgets.create("UIListLayout", {
            Padding = UDim.new(0, 2),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = farmBody,
        })
        self.refs.lastCoins = widgets.statRow(farmBody, "Получено монет за игру")
        self.refs.lastGems = widgets.statRow(farmBody, "Получено гемов за игру")
        self.refs.duration = widgets.statRow(farmBody, "Длительность игры")
        self.refs.coinsPerHour = widgets.statRow(farmBody, "Монет в час")
        self.refs.gemsPerHour = widgets.statRow(farmBody, "Гемов в час")
        self.refs.games = widgets.statRow(farmBody, "Игр в сессии")
        self.refs.session = widgets.statRow(farmBody, "Всего за сессию")

        -- Настройки фарма -----------------------------------------------------
        local optionsCard = widgets.card(scroll)
        optionsCard.LayoutOrder = 3
        widgets.vlist(optionsCard, 6)
        widgets.label(optionsCard, "НАСТРОЙКИ ФАРМА", {
            Size = UDim2.new(1, 0, 0, 18),
            TextColor3 = theme.muted,
        })
        local optionsBody = widgets.frame(optionsCard, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 2,
        })
        widgets.create("UIListLayout", {
            Padding = UDim.new(0, 6),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = optionsBody,
        })
        self.refs.tickets = widgets.toggle(optionsBody, "Использовать тикеты", ctx.config.ui.useTickets, function(value)
            ctx.config.ui.useTickets = value
            ctx.saveConfig()
            if not value then
                -- Тикеты перестаём читать, чтобы не тратить вызовы ремутов.
                ctx.state.setCurrency(nil, nil, nil, nil, nil)
                ctx.state.ticketsKnown = false
            end
            ctx.refreshNow()
            ctx.notify("Тикеты: " .. (value and "учитываются в фарме" or "не используются"), "warn")
        end)
        self.refs.autoPlay = widgets.toggle(optionsBody, "Авто-вход в матч из лобби", ctx.config.autoplay.enabled, function(value)
            ctx.config.autoplay.enabled = value
            ctx.saveConfig()
        end)
        self.refs.autoAccept = widgets.toggle(optionsBody, "Авто-принятие заказа", ctx.config.autoplay.autoAcceptOrders, function(value)
            ctx.config.autoplay.autoAcceptOrders = value
            ctx.saveConfig()
        end)

        local buttons = widgets.frame(optionsBody, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 30),
        })
        local playNow = widgets.button(buttons, "Играть сейчас", {
            BackgroundColor3 = theme.accent,
            Size = UDim2.new(0.5, -4, 1, 0),
        })
        playNow.MouseButton1Click:Connect(function()
            local ok, reason = ctx.autoplay.tryPlay(true)
            if ok then
                ctx.notify("Отправляю в матч…", "success")
            else
                ctx.notify("Не получилось: " .. tostring(reason), "error")
            end
        end)
        local refresh = widgets.button(buttons, "Обновить баланс", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0.5, -4, 1, 0),
            Position = UDim2.new(0.5, 4, 0, 0),
        })
        refresh.MouseButton1Click:Connect(function()
            ctx.refreshNow()
            ctx.notify("Баланс запрошен заново", "info")
        end)

        widgets.label(optionsBody, "Тикеты: в TDS это отдельная валюта. Пока переключатель включён, хаб читает и показывает тикеты. Выключи, если тикеты в игре не нужны — тогда хаб их не запрашивает.", {
            Size = UDim2.new(1, 0, 0, 40),
            TextWrapped = true,
            TextColor3 = theme.muted,
            TextSize = 10,
        })

        return scroll
    end

    function self.update(state, tracker)
        local snap = state.snapshot and state:snapshot() or state
        local refs = self.refs
        refs.coins.Text = snap.coinsKnown and Util.groupNumber(snap.coins) or "—"
        refs.gems.Text = snap.gemsKnown and Util.groupNumber(snap.gems) or "—"
        refs.coinsCap.Text = "монеты · " .. (snap.coinsKnown and Util.shortNumber(snap.coins) or "?")
        refs.gemsCap.Text = "гемы · " .. (snap.gemsKnown and Util.shortNumber(snap.gems) or "?")
        if refs.ticketsRow then
            local useTickets = self.ctx and self.ctx.config.ui.useTickets
            refs.ticketsRow.Visible = useTickets == true
        end
        if refs.ticketsValue then
            refs.ticketsValue.Text = snap.ticketsKnown and Util.groupNumber(snap.tickets) or "—"
            refs.ticketsCap.Text = snap.ticketsKnown and ("тикеты · " .. Util.shortNumber(snap.tickets)) or "тикеты · нет данных"
        end
        refs.balanceChip.Text = snap.placeKind == "game" and "матч" or (snap.placeKind == "lobby" and "лобби" or "место ?")
        refs.balanceChip.setColor(snap.placeKind == "game" and theme.greenDark
            or (snap.placeKind == "lobby" and Color3.fromRGB(90, 70, 20) or theme.panelAlt))

        local stats = tracker.stats()
        local last = stats.lastGame
        local coins = last and last.coins or (stats.inGame and stats.sessionCoins or 0)
        local gems = last and last.gems or (stats.inGame and stats.sessionGems or 0)
        local duration = stats.inGame and stats.elapsed or (last and last.duration or 0)
        refs.lastCoins.setValue(Util.shortNumber(coins), coins > 0 and theme.green or theme.text)
        refs.lastGems.setValue(Util.shortNumber(gems), gems > 0 and theme.green or theme.text)
        refs.duration.setValue(stats.inGame and (Util.formatDuration(duration) .. " · идёт") or Util.formatDuration(duration))
        refs.coinsPerHour.setValue(Util.shortNumber(stats.perHourCoins))
        refs.gemsPerHour.setValue(Util.shortNumber(stats.perHourGems))
        refs.games.setValue(tostring(stats.gamesTotal))
        refs.session.setValue(Util.shortNumber(stats.coinsTotal) .. " / " .. Util.shortNumber(stats.gemsTotal))
        if refs.tickets.setValue and not refs.tickets.__synced then
            refs.tickets.setValue(self.ctx and self.ctx.config.ui.useTickets)
        end
    end

    return self
end

return FarmTab
end

MODULE_DEFS['ui.orders_ui'] = function(require)
-- Раздел «Заказы»: подразделы «Создать заказ» и «Активные заказы».
local OrdersUI = {}

OrdersUI.new = function(env)
    env = env or {}
    local theme = env.theme
    local widgets = env.widgets
    local Util = env.util

    local self = { refs = {} }

    local function prefilledCoins(ctx)
        local snap = ctx.state:snapshot()
        return snap.coinsKnown and math.floor(snap.coins) or 0
    end

    local function prefilledGems(ctx)
        local snap = ctx.state:snapshot()
        return snap.gemsKnown and math.floor(snap.gems) or 0
    end

    -- Подраздел «Создать заказ» ---------------------------------------------------
    function self.buildCreate(parent, ctx)
        self.ctx = ctx
        local scroll = widgets.scroll(parent, {
            Size = UDim2.new(1, 0, 1, 0),
        })

        local card = widgets.card(scroll)
        widgets.vlist(card, 6)
        widgets.label(card, "НОВЫЙ ЗАКАЗ", {
            Size = UDim2.new(1, 0, 0, 18),
            TextColor3 = theme.muted,
            TextSize = 11,
            Font = theme.fontBold,
        })

        local body = widgets.frame(card, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 2,
        })
        widgets.create("UIListLayout", {
            Padding = UDim.new(0, 8),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = body,
        })

        local function field(labelText, placeholder, hintText)
            local holder = widgets.frame(body, {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 46),
            })
            widgets.label(holder, labelText, {
                Size = UDim2.new(1, 0, 0, 14),
                TextColor3 = theme.muted,
                TextSize = 11,
            })
            local box = widgets.textBox(holder, placeholder, {
                Size = UDim2.new(1, 0, 0, 28),
                Position = UDim2.new(0, 0, 0, 16),
            })
            return box, holder
        end

        local function pairFields(leftLabel, leftPlaceholder, rightLabel, rightPlaceholder)
            local row = widgets.frame(body, {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 46),
            })
            local function half(x, labelText, placeholder)
                local holder = widgets.frame(row, {
                    BackgroundTransparency = 1,
                    Size = UDim2.new(0.5, -4, 1, 0),
                    Position = UDim2.new(x, 0, 0, 0),
                })
                widgets.label(holder, labelText, {
                    Size = UDim2.new(1, 0, 0, 14),
                    TextColor3 = theme.muted,
                    TextSize = 11,
                })
                return widgets.textBox(holder, placeholder, {
                    Size = UDim2.new(1, 0, 0, 28),
                    Position = UDim2.new(0, 0, 0, 16),
                })
            end
            local left = half(0, leftLabel, leftPlaceholder)
            local right = half(0.5, rightLabel, rightPlaceholder)
            return left, right
        end

        self.refs.name = field("Название заказа", "например: 10k монет за час")
        self.refs.account = field("Ник аккаунта", "ник игрока, для которого фармим")
        self.refs.coinsBefore, self.refs.coinsGoal = pairFields(
            "Монет было до заказа", "0",
            "Монет нужно нафармить", "0"
        )
        self.refs.gemsBefore, self.refs.gemsGoal = pairFields(
            "Гемов было до заказа", "0",
            "Гемов нужно нафармить", "0"
        )

        local previewCard = widgets.frame(body, {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
        })
        widgets.corner(previewCard, theme.radiusSmall)
        widgets.create("UIPadding", {
            PaddingTop = UDim.new(0, 8),
            PaddingBottom = UDim.new(0, 8),
            PaddingLeft = UDim.new(0, 10),
            PaddingRight = UDim.new(0, 10),
            Parent = previewCard,
        })
        widgets.create("UIListLayout", {
            Padding = UDim.new(0, 3),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = previewCard,
        })
        widgets.label(previewCard, "ПРЕДПРОСМОТР", {
            Size = UDim2.new(1, 0, 0, 14),
            TextColor3 = theme.muted,
            TextSize = 10,
            Font = theme.fontBold,
        })
        self.refs.previewStart = widgets.label(previewCard, "Было: —", {
            Size = UDim2.new(1, 0, 0, 16),
            TextSize = 11,
        })
        self.refs.previewGoal = widgets.label(previewCard, "Нафармить: —", {
            Size = UDim2.new(1, 0, 0, 16),
            TextSize = 11,
        })
        self.refs.previewAfter = widgets.label(previewCard, "После фарма: —", {
            Size = UDim2.new(1, 0, 0, 16),
            TextSize = 11,
            TextColor3 = theme.green,
        })
        self.refs.previewWarning = widgets.label(previewCard, "", {
            Size = UDim2.new(1, 0, 0, 16),
            TextSize = 10,
            TextColor3 = theme.yellow,
            TextWrapped = true,
        })

        local actions = widgets.frame(body, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 32),
        })
        local fillButton = widgets.button(actions, "Подставить текущий баланс", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0.5, -4, 1, 0),
            TextSize = 11,
        })
        self.refs.fillButton = fillButton
        fillButton.MouseButton1Click:Connect(function()
            self.refs.coinsBefore.Text = tostring(prefilledCoins(ctx))
            self.refs.gemsBefore.Text = tostring(prefilledGems(ctx))
            local snap = ctx.state:snapshot()
            if self.refs.account.Text == "" and snap.accountName and snap.accountName ~= "?" then
                self.refs.account.Text = snap.accountName
            end
            self.refreshPreview()
        end)

        local createButton = widgets.button(actions, "Создать заказ", {
            BackgroundColor3 = theme.accent,
            Size = UDim2.new(0.5, -4, 1, 0),
            Position = UDim2.new(0.5, 4, 0, 0),
        })
        createButton.MouseButton1Click:Connect(function()
            local payload = self.readForm(ctx)
            local order, err = ctx.orders.create(payload)
            if not order then
                ctx.notify(tostring(err), "error")
                return
            end
            ctx.persistOrders()
            ctx.notify(string.format("Заказ «%s» создан", order.name), "success")
            self.resetForm()
            ctx.refreshAll()
            if ctx.showOrdersList then
                ctx.showOrdersList()
            end
        end)

        for _, box in ipairs({
            self.refs.coinsBefore, self.refs.gemsBefore,
            self.refs.coinsGoal, self.refs.gemsGoal,
        }) do
            box:GetPropertyChangedSignal("Text"):Connect(function()
                self.refreshPreview()
            end)
        end

        local tips = widgets.label(scroll, "Подсказка: «было до заказа» — баланс на аккаунте перед фармом, «нужно нафармить» — сколько сверху надо получить. После нажатия «Принять заказ» всё заработанное автоматически идёт в счёт заказа.", {
            Size = UDim2.new(1, 0, 0, 44),
            TextWrapped = true,
            TextSize = 10,
            TextColor3 = theme.muted,
        })
        tips.LayoutOrder = 5

        self.refreshPreview()
        return scroll
    end

    function self.readForm(ctx)
        local function numOf(box)
            return Util.parseNumberText(box and box.Text or "0")
        end
        return {
            name = self.refs.name.Text,
            account = self.refs.account.Text,
            coinsBefore = numOf(self.refs.coinsBefore),
            gemsBefore = numOf(self.refs.gemsBefore),
            coinsGoal = numOf(self.refs.coinsGoal),
            gemsGoal = numOf(self.refs.gemsGoal),
        }
    end

    function self.resetForm()
        if not self.refs.name then
            return
        end
        self.refs.name.Text = ""
        self.refs.coinsGoal.Text = ""
        self.refs.gemsGoal.Text = ""
        self.refreshPreview()
    end

    function self.refreshPreview()
        if not self.refs.previewStart then
            return
        end
        local function numOf(box)
            return Util.parseNumberText(box and box.Text or "0")
        end
        local coinsBefore = numOf(self.refs.coinsBefore)
        local gemsBefore = numOf(self.refs.gemsBefore)
        local coinsGoal = numOf(self.refs.coinsGoal)
        local gemsGoal = numOf(self.refs.gemsGoal)

        self.refs.previewStart.Text = ("Было: %s ● / %s ◆")
            :format(Util.shortNumber(coinsBefore), Util.shortNumber(gemsBefore))
        self.refs.previewGoal.Text = ("Нафармить: %s ● / %s ◆")
            :format(Util.shortNumber(coinsGoal), Util.shortNumber(gemsGoal))
        self.refs.previewAfter.Text = ("После фарма: %s ● / %s ◆")
            :format(Util.shortNumber(coinsBefore + coinsGoal), Util.shortNumber(gemsBefore + gemsGoal))

        local warnings = {}
        if coinsGoal <= 0 and gemsGoal <= 0 then
            warnings[#warnings + 1] = "Укажи, сколько нафармить."
        end
        if self.ctx then
            local snap = self.ctx.state:snapshot()
            if snap.coinsKnown and coinsBefore > 0 and snap.coins > coinsBefore + 1 then
                warnings[#warnings + 1] = "Текущий баланс больше «было» — возможно, фарм уже идёт."
            end
        end
        self.refs.previewWarning.Text = table.concat(warnings, " ")
    end

    -- Подраздел «Активные заказы» -------------------------------------------------
    function self.buildList(parent, ctx)
        self.ctx = ctx
        local holder = widgets.frame(parent, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 1, 0),
        })
        local toolbar = widgets.frame(holder, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 28),
        })
        local title = widgets.label(toolbar, "ЗАКАЗЫ", {
            Size = UDim2.new(0.6, 0, 1, 0),
            TextColor3 = theme.muted,
            TextSize = 11,
            Font = theme.fontBold,
        })
        self.refs.count = title
        local sortButton = widgets.button(toolbar, "Удалить завершённые", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0, 160, 1, 0),
            Position = UDim2.new(1, -160, 0, 0),
            TextSize = 11,
        })
        sortButton.MouseButton1Click:Connect(function()
            local removed = 0
            for _, order in ipairs(ctx.orders.list()) do
                if order.status == "done" then
                    ctx.orders.remove(order.id)
                    removed = removed + 1
                end
            end
            if removed > 0 then
                ctx.persistOrders()
                ctx.notify(string.format("Удалено завершённых: %d", removed), "info")
                ctx.refreshAll()
            else
                ctx.notify("Завершённых заказов нет", "info")
            end
        end)

        local scroll = widgets.scroll(holder, {
            Size = UDim2.new(1, 0, 1, -34),
            Position = UDim2.new(0, 0, 0, 34),
        })
        self.refs.scroll = scroll
        self.render(ctx)
        return holder
    end

    function self.render(ctx)
        local scroll = self.refs.scroll
        if not scroll then
            return
        end
        for _, child in ipairs(scroll:GetChildren()) do
            if child:IsA("Frame") then
                child:Destroy()
            end
        end
        local orders = ctx.orders.list()
        if #orders == 0 then
            local empty = widgets.card(scroll)
            widgets.label(empty, "Заказов пока нет. Создай первый во вкладке «Создать заказ».", {
                Size = UDim2.new(1, 0, 0, 34),
                TextWrapped = true,
                TextSize = 12,
                TextColor3 = theme.muted,
            })
            self.refs.count.Text = "ЗАКАЗЫ · 0"
            return
        end

        local done, active, other = 0, 0, 0
        for _, order in ipairs(orders) do
            if order.status == "done" then
                done = done + 1
            elseif order.status == "active" then
                active = active + 1
            else
                other = other + 1
            end
        end
        self.refs.count.Text = ("ЗАКАЗЫ · %d (активных %d, готово %d)"):format(#orders, active, done)

        for index, order in ipairs(orders) do
            self.renderCard(scroll, ctx, order, index)
        end
    end

    function self.renderCard(scroll, ctx, order, index)
        local percent = ctx.orders.progress(order)
        local isDone = order.status == "done"
        local card = widgets.card(scroll, {
            BackgroundColor3 = isDone and Color3.fromRGB(24, 48, 32) or theme.card,
        })
        card.LayoutOrder = index
        widgets.vlist(card, 6)

        local head = widgets.frame(card, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 22),
            LayoutOrder = -2,
        })
        widgets.label(head, Util.truncate(order.name, 30), {
            Size = UDim2.new(0.62, 0, 1, 0),
            Font = theme.fontBold,
            TextSize = 13,
        })
        local statusChip = widgets.chip(head, self.statusText(order), self.statusColor(order))
        statusChip.Position = UDim2.new(1, -92, 0, 1)
        statusChip.Size = UDim2.new(0, 90, 0, 20)
        statusChip.TextXAlignment = Enum.TextXAlignment.Center

        local accountText = order.account ~= "" and ("аккаунт: " .. order.account) or "аккаунт не указан"
        widgets.label(card, accountText, {
            Size = UDim2.new(1, 0, 0, 16),
            LayoutOrder = -1,
            TextSize = 11,
            TextColor3 = theme.muted,
        })

        local details = widgets.frame(card, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 1,
        })
        widgets.create("UIListLayout", {
            Padding = UDim.new(0, 2),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = details,
        })
        local startValue = widgets.statRow(details, "Было до заказа")
        startValue.setValue(("%s ● / %s ◆"):format(Util.shortNumber(order.coinsBefore), Util.shortNumber(order.gemsBefore)))
        local goalValue = widgets.statRow(details, "Нужно нафармить")
        goalValue.setValue(("%s ● / %s ◆"):format(Util.shortNumber(order.coinsGoal), Util.shortNumber(order.gemsGoal)))
        local earnedValue = widgets.statRow(details, "Нафармлено")
        earnedValue.setValue(
            ("%s ● / %s ◆"):format(Util.shortNumber(order.coinsEarned), Util.shortNumber(order.gemsEarned)),
            isDone and theme.green or theme.text
        )
        local targetValue = widgets.statRow(details, "Должно быть после фарма")
        targetValue.setValue(("%s ● / %s ◆"):format(Util.shortNumber(order.coinsAfter), Util.shortNumber(order.gemsAfter)))
        local remaining = ctx.orders.remaining(order)
        if not isDone then
            local leftValue = widgets.statRow(details, "Осталось")
            leftValue.setValue(("%s ● / %s ◆"):format(Util.shortNumber(remaining.coins), Util.shortNumber(remaining.gems)), theme.yellow)
        end

        local progressHolder = widgets.frame(card, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 20),
            LayoutOrder = 2,
        })

        local percentLabel = widgets.label(progressHolder, string.format("%.0f%%", percent), {
            Size = UDim2.new(0, 44, 1, 0),
            Position = UDim2.new(1, -44, 0, 0),
            TextXAlignment = Enum.TextXAlignment.Right,
            TextSize = 11,
            TextColor3 = isDone and theme.green or theme.text,
            Font = theme.fontBold,
        })
        progressHolder.Visible = true
        local bar = widgets.progress(progressHolder, percent, isDone and theme.green or theme.accent)
        bar.Size = UDim2.new(1, -52, 0, 8)
        bar.Position = UDim2.new(0, 0, 0, 9)

        -- Кнопки -------------------------------------------------------------------
        local buttons = widgets.frame(card, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 30),
            LayoutOrder = 3,
        })
        widgets.create("UIListLayout", {
            Padding = UDim.new(0, 6),
            FillDirection = Enum.FillDirection.Horizontal,
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = buttons,
        })

        local function addButton(text, color, width, onClick)
            local button = widgets.button(buttons, text, {
                BackgroundColor3 = color,
                Size = UDim2.new(width, -6, 1, 0),
                TextSize = 11,
            })
            button.MouseButton1Click:Connect(function()
                onClick()
                ctx.persistOrders()
                ctx.refreshAll()
            end)
            return button
        end

        if isDone then
            addButton("Удалить заказ", theme.panelAlt, 1, function()
                ctx.orders.remove(order.id)
                ctx.notify("Заказ удалён", "info")
            end)
        elseif order.status == "active" then
            addButton("Отменить выполнение", Color3.fromRGB(120, 50, 50), 1, function()
                local ok, err = ctx.orders.cancel(order.id)
                if ok then
                    ctx.notify("Выполнение отменено — новые монеты в заказ не идут", "warn")
                else
                    ctx.notify(tostring(err), "error")
                end
            end)
        else
            local acceptButton = addButton("Принять заказ", theme.accent, 0.5, function()
                local ok, err = ctx.orders.accept(order.id)
                if ok then
                    ctx.notify("Заказ принят — заработок идёт в счёт", "success")
                else
                    ctx.notify(tostring(err), "error")
                end
            end)
            acceptButton.Size = UDim2.new(0.5, -6, 1, 0)
            addButton("Удалить заказ", theme.panelAlt, 0.5, function()
                ctx.orders.remove(order.id)
            end)
        end
    end

    function self.statusText(order)
        if order.status == "done" then
            return "выполнено"
        elseif order.status == "active" then
            return "выполняется"
        elseif order.status == "paused" then
            return "на паузе"
        end
        return "не принят"
    end

    function self.statusColor(order)
        if order.status == "done" then
            return theme.greenDark
        elseif order.status == "active" then
            return theme.accent
        end
        return theme.panelAlt
    end

    function self.update(state, tracker, ctx)
        if ctx then
            self.ctx = ctx
        end
    end

    return self
end

return OrdersUI
end

MODULE_DEFS['ui.settings_ui'] = function(require)
-- Раздел «Настройки»: источники валюты под конкретную игру, горячая клавиша,
-- прозрачность, прочее. Всё сохраняется в конфиг.
local SettingsUI = {}

SettingsUI.new = function(env)
    env = env or {}
    local theme = env.theme
    local widgets = env.widgets

    local self = { refs = {} }

    local function inputRow(parent, labelText, value, onCommit, hintText)
        local holder = widgets.frame(parent, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 46),
        })
        widgets.label(holder, labelText, {
            Size = UDim2.new(1, 0, 0, 14),
            TextColor3 = theme.muted,
            TextSize = 11,
        })
        local box = widgets.textBox(holder, "", {
            Size = UDim2.new(1, 0, 0, 28),
            Position = UDim2.new(0, 0, 0, 16),
            Text = tostring(value or ""),
        })
        box.FocusLost:Connect(function()
            onCommit(box.Text)
        end)
        if hintText then
            box.PlaceholderText = hintText
        end
        return box
    end

    function self.build(parent, ctx)
        self.ctx = ctx
        local scroll = widgets.scroll(parent, {
            Size = UDim2.new(1, 0, 1, 0),
        })

        -- Внешний вид ---------------------------------------------------------
        local look = widgets.card(scroll)
        widgets.vlist(look, 6)
        look.LayoutOrder = 1
        widgets.label(look, "ИНТЕРФЕЙС", {
            LayoutOrder = 1,
            Size = UDim2.new(1, 0, 0, 18),
            TextColor3 = theme.muted,
            TextSize = 11,
            Font = theme.fontBold,
        })
        local lookBody = widgets.frame(look, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 2,
        })
        widgets.create("UIListLayout", {
            Padding = UDim.new(0, 6),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = lookBody,
        })
        self.refs.showHud = widgets.toggle(lookBody, "Показывать мини-меню на экране", true, function(value)
            ctx.setHudVisible(value)
        end)
        self.refs.notifications = widgets.toggle(lookBody, "Уведомления", ctx.config.ui.notifications, function(value)
            ctx.config.ui.notifications = value
            ctx.notify.setEnabled(value)
            ctx.saveConfig()
        end)
        inputRow(lookBody, "Горячая клавиша окна", ctx.config.ui.toggleKey, function(text)
            local key = text:gsub("%s", "")
            if key == "" then
                return
            end
            ctx.config.ui.toggleKey = key
            ctx.saveConfig()
            ctx.applyHotkey()
            ctx.notify("Клавиша: " .. key, "info")
        end, "RightShift")

        -- Валюта ---------------------------------------------------------------
        local currency = widgets.card(scroll)
        widgets.vlist(currency, 6)
        currency.LayoutOrder = 2
        widgets.label(currency, "ВАЛЮТА (ВАЖНО ДЛЯ ТВОЕЙ ИГРЫ)", {
            LayoutOrder = 1,
            Size = UDim2.new(1, 0, 0, 18),
            TextColor3 = theme.yellow,
            TextSize = 11,
            Font = theme.fontBold,
        })
        local currencyBody = widgets.frame(currency, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 2,
        })
        widgets.create("UIListLayout", {
            Padding = UDim.new(0, 6),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = currencyBody,
        })
        widgets.label(currencyBody, "Хаб не угадывает внутренние имена игры. Впиши путь к балансу (например «leaderstats/Coins» или имя RemoteEvent «GetCoins»). Пока пути не заданы, работает только распознавание чисел на HUD.", {
            Size = UDim2.new(1, 0, 0, 44),
            TextWrapped = true,
            TextSize = 10,
            TextColor3 = theme.muted,
        })
        self.refs.remoteCoins = inputRow(currencyBody, "RemoteEvent/RemoteFunction для монет", ctx.config.currency.remotes.coins, function(text)
            ctx.config.currency.remotes.coins = text
            ctx.saveConfig()
            ctx.notify("Источник монет: " .. text, "info")
        end, "GetCoins")
        self.refs.remoteGems = inputRow(currencyBody, "RemoteEvent/RemoteFunction для гемов", ctx.config.currency.remotes.gems, function(text)
            ctx.config.currency.remotes.gems = text
            ctx.saveConfig()
            ctx.notify("Источник гемов: " .. text, "info")
        end, "GetGems")
        self.refs.remoteTickets = inputRow(currencyBody, "RemoteEvent/RemoteFunction для тикетов", ctx.config.currency.remotes.tickets, function(text)
            ctx.config.currency.remotes.tickets = text
            ctx.saveConfig()
        end, "GetTickets")
        self.refs.leaderCoins = inputRow(currencyBody, "Путь к монетам у игрока", ctx.config.currency.leaderstats.coins, function(text)
            ctx.config.currency.leaderstats.coins = text
            ctx.saveConfig()
        end, "leaderstats/Coins")
        self.refs.leaderGems = inputRow(currencyBody, "Путь к гемам у игрока", ctx.config.currency.leaderstats.gems, function(text)
            ctx.config.currency.leaderstats.gems = text
            ctx.saveConfig()
        end, "leaderstats/Gems")
        self.refs.uiCoins = inputRow(currencyBody, "Слово для поиска монет на HUD", ctx.config.currency.ui.coins, function(text)
            ctx.config.currency.ui.coins = text
            ctx.saveConfig()
        end, "coins")
        self.refs.uiGems = inputRow(currencyBody, "Слово для поиска гемов на HUD", ctx.config.currency.ui.gems, function(text)
            ctx.config.currency.ui.gems = text
            ctx.saveConfig()
        end, "gems")
        self.refs.uiTickets = inputRow(currencyBody, "Слово для поиска тикетов на HUD", ctx.config.currency.ui.tickets, function(text)
            ctx.config.currency.ui.tickets = text
            ctx.saveConfig()
        end, "tickets")

        local scanButton = widgets.button(currencyBody, "Найти баланс автоматически (диагностика)", {
            BackgroundColor3 = theme.greenDark,
            Size = UDim2.new(1, 0, 0, 28),
            TextSize = 11,
        })
        scanButton.MouseButton1Click:Connect(function()
            local scan = ctx.api.scan()
            local lines = {}
            for index, item in ipairs(scan.numbers) do
                if index <= 8 then
                    lines[#lines + 1] = string.format("%s = %s", item.path, ctx.util.shortNumber(item.value))
                end
            end
            for index, item in ipairs(scan.remotes) do
                if index <= 6 then
                    lines[#lines + 1] = string.format("ремут %s (%s)", item.path, item.kind)
                end
            end
            for index, item in ipairs(scan.hud) do
                if index <= 6 then
                    lines[#lines + 1] = string.format("HUD %s: «%s»", item.name, item.text)
                end
            end
            if #lines == 0 then
                ctx.notify("Ничего не нашлось — впиши путь вручную", "warn")
                return
            end
            self.showScan(ctx, scan, lines)
        end)

        local currencyButtons = widgets.frame(currencyBody, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 30),
        })
        local testButton = widgets.button(currencyButtons, "Проверить источники", {
            BackgroundColor3 = theme.accent,
            Size = UDim2.new(0.5, -4, 1, 0),
            TextSize = 11,
        })
        testButton.MouseButton1Click:Connect(function()
            local coins, gems, source, _, tickets = ctx.api.readBalance()
            if coins == nil and gems == nil and tickets == nil then
                ctx.notify("Баланс не найден. Проверь пути/ремуты.", "error")
            else
                ctx.notify(string.format("Источник %s: %s ● / %s ◆ / %s ▲", tostring(source),
                    ctx.util.shortNumber(coins or 0), ctx.util.shortNumber(gems or 0),
                    ctx.util.shortNumber(tickets or 0)), "success")
            end
        end)
        local reloadButton = widgets.button(currencyButtons, "Сохранить в файл", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0.5, -4, 1, 0),
            Position = UDim2.new(0.5, 4, 0, 0),
            TextSize = 11,
        })
        reloadButton.MouseButton1Click:Connect(function()
            ctx.saveConfig(true)
            ctx.notify("Конфиг сохранён", "success")
        end)

        -- Место / телепорт -----------------------------------------------------
        local place = widgets.card(scroll)
        widgets.vlist(place, 6)
        place.LayoutOrder = 3
        widgets.label(place, "АВТО-ЗАГРУЗКА ХАБА", {
            LayoutOrder = 1,
            Size = UDim2.new(1, 0, 0, 18),
            TextColor3 = theme.muted,
            TextSize = 11,
            Font = theme.fontBold,
        })
        local placeBody = widgets.frame(place, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 2,
        })
        widgets.create("UIListLayout", {
            Padding = UDim.new(0, 6),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = placeBody,
        })
        self.refs.autoReload = widgets.toggle(placeBody, "Поднимать хаб после телепорта автоматически", ctx.config.places.autoReload ~= false, function(value)
            ctx.config.places.autoReload = value
            ctx.saveConfig()
            if value then
                local ok, reason = ctx.teleport.registerQueueOnTeleport()
                if not ok then
                    ctx.notify("queue_on_teleport: " .. tostring(reason), "warn")
                end
            end
        end)
        self.refs.queueOnTeleport = widgets.toggle(placeBody, "queue_on_teleport (если поддерживается)", true, function(value)
            if value then
                local ok, reason = ctx.teleport.registerQueueOnTeleport()
                if not ok then
                    ctx.notify("Не вышло: " .. tostring(reason), "error")
                end
            end
        end)
        self.refs.autoPlay = widgets.toggle(placeBody, "Авто-вход в матч из лобби", ctx.config.places.autoPlay, function(value)
            ctx.config.places.autoPlay = value
            ctx.config.autoplay.enabled = value
            ctx.saveConfig()
        end)
        local modes = { { id = "auto", label = "авто" }, { id = "game", label = "всегда матч" }, { id = "lobby", label = "всегда лобби" } }
        local modeRow = widgets.frame(placeBody, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 46),
        })
        widgets.label(modeRow, "Определение места", {
            Size = UDim2.new(1, 0, 0, 14),
            TextColor3 = theme.muted,
            TextSize = 11,
        })
        local modeButtons = {}
        for index, mode in ipairs(modes) do
            local button = widgets.button(modeRow, mode.label, {
                BackgroundColor3 = (ctx.config.places.forceMode == mode.id) and theme.accent or theme.panelAlt,
                Size = UDim2.new(1 / 3, -4, 0, 26),
                Position = UDim2.new((index - 1) / 3, 0, 0, 18),
                TextSize = 10,
            })
            button.MouseButton1Click:Connect(function()
                ctx.config.places.forceMode = mode.id
                ctx.saveConfig()
                for name, item in pairs(modeButtons) do
                    pcall(function()
                        item.BackgroundColor3 = (name == mode.id) and theme.accent or theme.panelAlt
                    end)
                end
                ctx.notify("Режим места: " .. mode.label, "info")
            end)
            modeButtons[mode.id] = button
        end
        self.refs.playButtons = inputRow(placeBody, "Имена кнопок «играть» (через запятую)", table.concat(ctx.config.places.playButtonNames, ","), function(text)
            local names = {}
            for piece in tostring(text):gmatch("[^,]+") do
                local name = piece:gsub("^%s+", ""):gsub("%s+$", "")
                if name ~= "" then
                    names[#names + 1] = name
                end
            end
            if #names > 0 then
                ctx.config.places.playButtonNames = names
                ctx.saveConfig()
            end
        end, "Play,Solo")

        -- Данные ---------------------------------------------------------------
        local data = widgets.card(scroll)
        widgets.vlist(data, 6)
        data.LayoutOrder = 4
        widgets.label(data, "ДАННЫЕ", {
            LayoutOrder = 1,
            Size = UDim2.new(1, 0, 0, 18),
            TextColor3 = theme.muted,
            TextSize = 11,
            Font = theme.fontBold,
        })
        local dataBody = widgets.frame(data, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 2,
        })
        widgets.create("UIListLayout", {
            Padding = UDim.new(0, 6),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = dataBody,
        })
        self.refs.accountRow = widgets.label(dataBody, "аккаунт: —", {
            Size = UDim2.new(1, 0, 0, 16),
            TextSize = 11,
            TextColor3 = theme.muted,
        })
        self.refs.storageRow = widgets.label(dataBody, "файл: —", {
            Size = UDim2.new(1, 0, 0, 16),
            TextSize = 11,
            TextColor3 = theme.muted,
            TextWrapped = true,
        })
        local storageButtons = widgets.frame(dataBody, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 30),
        })
        local saveOrders = widgets.button(storageButtons, "Сохранить заказы", {
            BackgroundColor3 = theme.accent,
            Size = UDim2.new(0.5, -4, 1, 0),
            TextSize = 11,
        })
        saveOrders.MouseButton1Click:Connect(function()
            ctx.persistOrders()
            ctx.notify("Заказы сохранены", "success")
        end)
        local resetStats = widgets.button(storageButtons, "Сбросить статистику", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0.5, -4, 1, 0),
            Position = UDim2.new(0.5, 4, 0, 0),
            TextSize = 11,
        })
        resetStats.MouseButton1Click:Connect(function()
            ctx.tracker.resetAll()
            ctx.notify("Статистика сброшена", "info")
            ctx.refreshAll()
        end)
        widgets.label(dataBody, "Заказы хранятся по аккаунту (по UserId) в файле экзекьютора и переживают перезапуск Roblox и смену аккаунта. Если в файл писать нельзя — заказы живут до закрытия клиента.", {
            Size = UDim2.new(1, 0, 0, 44),
            TextWrapped = true,
            TextSize = 10,
            TextColor3 = theme.muted,
        })

        return scroll
    end

    -- Показываем найденные варианты отдельным окном со списком.
    function self.showScan(ctx, scan, lines)
        local gui = ctx.api.localPlayer() and ctx.api.resolvePath(ctx.api.localPlayer(), "PlayerGui")
        if not gui then
            return
        end
        local existing = gui:FindFirstChild("TDSHubScan")
        if existing then
            existing:Destroy()
        end
        local screen = widgets.create("ScreenGui", {
            Name = "TDSHubScan",
            ResetOnSpawn = false,
            DisplayOrder = 100002,
            Parent = gui,
        })
        local frame = widgets.frame(screen, {
            BackgroundColor3 = theme.panel,
            Size = UDim2.new(0, 420, 0, 320),
            Position = UDim2.new(0.5, -210, 0.5, -160),
        })
        widgets.corner(frame, theme.radius)
        widgets.stroke(frame, theme.accent, 1)
        widgets.label(frame, "НАЙДЕННЫЕ ИСТОЧНИКИ", {
            Size = UDim2.new(1, -60, 0, 24),
            Position = UDim2.new(0, 12, 0, 10),
            TextColor3 = theme.accent,
            Font = theme.fontBold,
            TextSize = 12,
        })
        local close = widgets.button(frame, "✕", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0, 24, 0, 24),
            Position = UDim2.new(1, -34, 0, 8),
            TextSize = 12,
        })
        close.MouseButton1Click:Connect(function()
            screen:Destroy()
        end)
        local scroll = widgets.scroll(frame, {
            Size = UDim2.new(1, -20, 1, -80),
            Position = UDim2.new(0, 10, 0, 38),
        })
        for index, line in ipairs(lines) do
            widgets.label(scroll, line, {
                Size = UDim2.new(1, 0, 0, 18),
                LayoutOrder = index,
                TextSize = 11,
                TextColor3 = theme.text,
                TextWrapped = true,
            })
        end
        local auto = widgets.button(frame, "Подставить автоматически", {
            BackgroundColor3 = theme.accent,
            Size = UDim2.new(0.5, -16, 0, 28),
            Position = UDim2.new(0, 10, 1, -38),
            TextSize = 11,
        })
        auto.MouseButton1Click:Connect(function()
            local changed = ctx.api.autoconfigure(scan)
            ctx.saveConfig(true)
            local count = 0
            for _ in pairs(changed) do
                count = count + 1
            end
            if count == 0 then
                ctx.notify("Не понял, какой источник использовать — выбери путь из списка", "warn")
            else
                ctx.notify(string.format("Подставлено источников: %d", count), "success")
            end
            screen:Destroy()
        end)
        local copyHint = widgets.button(frame, "Скопировать список в буфер", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0.5, -16, 0, 28),
            Position = UDim2.new(0.5, 6, 1, -38),
            TextSize = 11,
        })
        copyHint.MouseButton1Click:Connect(function()
            local text = table.concat(lines, "\n")
            if type(setclipboard) == "function" then
                pcall(setclipboard, text)
                ctx.notify("Скопировано в буфер обмена", "success")
            else
                pcall(print, text)
                ctx.notify("setclipboard нет — список выведен в консоль", "warn")
            end
        end)
    end

    function self.update(state, ctx)
        if self.refs.accountRow then
            local snap = state.snapshot and state:snapshot() or state
            self.refs.accountRow.Text = string.format("аккаунт: %s (UserId %s)", tostring(snap.accountName), tostring(snap.accountId))
        end
        if self.refs.storageRow and ctx and ctx.store then
            self.refs.storageRow.Text = "файл: " .. ctx.store.key()
        end
    end

    return self
end

return SettingsUI
end

MODULE_DEFS['ui.window'] = function(require)
-- Главное окно: перетаскивание, вкладки, подразделы.
local Window = {}

Window.new = function(env)
    env = env or {}
    local theme = env.theme
    local widgets = env.widgets
    local Util = env.util

    local self = {
        gui = nil,
        root = nil,
        pages = {},
        tabs = {},
        subTabs = {},
        currentTab = nil,
        visible = true,
        built = {},
    }

    local function parentGui()
        local api = env.api
        if not api then
            return nil
        end
        local player = api.localPlayer()
        if not player then
            return nil
        end
        local ok, gui = pcall(function()
            return player:WaitForChild("PlayerGui", 10)
        end)
        if ok and gui then
            return gui
        end
        return api.resolvePath(player, "PlayerGui")
    end

    function self.build(ctx)
        if self.gui then
            return self.gui
        end
        local guiParent = parentGui()
        if not guiParent then
            Util.warn("окно: PlayerGui не найден")
            return nil
        end
        self.ctx = ctx
        local gui = widgets.create("ScreenGui", {
            Name = "TDSHubWindow",
            ResetOnSpawn = false,
            IgnoreGuiInset = true,
            DisplayOrder = 100001,
            Parent = guiParent,
        })
        self.gui = gui

        local root = widgets.frame(gui, {
            BackgroundColor3 = theme.bg,
            BackgroundTransparency = theme.transparency,
            Size = UDim2.new(0, 620, 0, 420),
            Position = UDim2.new(0.5, -310, 0.5, -210),
        })
        widgets.corner(root, UDim.new(0, 12))
        widgets.stroke(root, theme.stroke, 1)
        self.root = root

        -- Заголовок / перетаскивание -------------------------------------------
        local bar = widgets.frame(root, {
            BackgroundColor3 = theme.panel,
            Size = UDim2.new(1, 0, 0, 42),
        })
        widgets.corner(bar, UDim.new(0, 12))
        widgets.label(bar, "TDS HUB", {
            Size = UDim2.new(0, 120, 1, 0),
            Position = UDim2.new(0, 14, 0, 0),
            TextColor3 = theme.accent,
            Font = theme.fontBold,
            TextSize = 15,
        })
        self.versionLabel = widgets.label(bar, "v—", {
            Size = UDim2.new(0, 80, 1, 0),
            Position = UDim2.new(0, 118, 0, 0),
            TextColor3 = theme.muted,
            TextSize = 11,
        })
        local close = widgets.button(bar, "✕", {
            BackgroundColor3 = Color3.fromRGB(80, 40, 46),
            Size = UDim2.new(0, 26, 0, 26),
            Position = UDim2.new(1, -36, 0.5, -13),
            TextSize = 13,
        })
        close.MouseButton1Click:Connect(function()
            self.setVisible(false)
        end)

        local dragArea = widgets.create("TextButton", {
            BackgroundTransparency = 1,
            Text = "",
            Size = UDim2.new(1, -170, 1, 0),
            Position = UDim2.new(0, 0, 0, 0),
            Parent = bar,
        })
        local dragging = false
        local dragStart, startPos
        dragArea.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                dragStart = input.Position
                startPos = root.Position
            end
        end)
        dragArea.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)
        widgets.create("UIScale", { Scale = 1, Parent = root })
        if type(game) == "userdata" or type(game) == "table" then
            pcall(function()
                game:GetService("UserInputService").InputChanged:Connect(function(input)
                    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
                        or input.UserInputType == Enum.UserInputType.Touch) then
                        local delta = input.Position - dragStart
                        root.Position = UDim2.new(
                            startPos.X.Scale, startPos.X.Offset + delta.X,
                            startPos.Y.Scale, startPos.Y.Offset + delta.Y
                        )
                    end
                end)
            end)
        end

        -- Левое меню -----------------------------------------------------------
        local sidebar = widgets.frame(root, {
            BackgroundColor3 = theme.panel,
            Size = UDim2.new(0, 132, 1, -54),
            Position = UDim2.new(0, 8, 0, 46),
        })
        widgets.corner(sidebar, theme.radius)
        widgets.create("UIListLayout", {
            Padding = UDim.new(0, 6),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = sidebar,
        })
        widgets.create("UIPadding", {
            PaddingTop = UDim.new(0, 8),
            PaddingBottom = UDim.new(0, 8),
            PaddingLeft = UDim.new(0, 8),
            PaddingRight = UDim.new(0, 8),
            Parent = sidebar,
        })

        local content = widgets.frame(root, {
            BackgroundColor3 = theme.panelAlt,
            BackgroundTransparency = 0.3,
            Size = UDim2.new(1, -156, 1, -54),
            Position = UDim2.new(0, 148, 0, 46),
        })
        widgets.corner(content, theme.radius)
        widgets.create("UIPadding", {
            PaddingTop = UDim.new(0, 10),
            PaddingBottom = UDim.new(0, 10),
            PaddingLeft = UDim.new(0, 10),
            PaddingRight = UDim.new(0, 10),
            Parent = content,
        })
        self.content = content

        local subBar = widgets.frame(content, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 28),
        })
        widgets.create("UIListLayout", {
            FillDirection = Enum.FillDirection.Horizontal,
            Padding = UDim.new(0, 6),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = subBar,
        })
        self.subBar = subBar

        local pageHolder = widgets.frame(content, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 1, -34),
            Position = UDim2.new(0, 0, 0, 34),
        })
        self.pageHolder = pageHolder

        -- Кнопки вкладок -------------------------------------------------------
        local tabOrder = { { id = "farm", label = "Фарм" }, { id = "orders", label = "Заказы" }, { id = "settings", label = "Настройки" } }
        for index, tab in ipairs(tabOrder) do
            local button = widgets.button(sidebar, tab.label, {
                BackgroundColor3 = theme.panelAlt,
                Size = UDim2.new(1, 0, 0, 34),
                TextSize = 13,
                LayoutOrder = index,
            })
            button.MouseButton1Click:Connect(function()
                self.showTab(tab.id)
            end)
            self.tabs[tab.id] = button
        end

        self.versionLabel.Text = "v" .. tostring(ctx.version)

        -- Сборка страниц -------------------------------------------------------
        self.pages.farm = widgets.frame(pageHolder, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 1, 0),
        })
        self.pages.orders = widgets.frame(pageHolder, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 1, 0),
        })
        self.pages.settings = widgets.frame(pageHolder, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 1, 0),
        })

        self.farmPage = env.farmTab.build(self.pages.farm, ctx)
        self.buildOrders(ctx)
        self.settingsPage = env.settingsTab.build(self.pages.settings, ctx)

        self.showTab("farm")
        return gui
    end

    function self.buildOrders(ctx)
        local page = self.pages.orders
        self.subPages = {
            create = widgets.frame(page, {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 1, 0),
            }),
            list = widgets.frame(page, {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 1, 0),
            }),
        }
        self.createPage = env.ordersTab.buildCreate(self.subPages.create, ctx)
        self.listPage = env.ordersTab.buildList(self.subPages.list, ctx)
        self.ordersTab = env.ordersTab
    end

    function self.buildSubTabs()
        for _, child in ipairs(self.subBar:GetChildren()) do
            if child:IsA("TextButton") then
                child:Destroy()
            end
        end
        if self.currentTab ~= "orders" then
            return
        end
        local defs = {
            { id = "create", label = "Создать заказ" },
            { id = "list", label = "Активные заказы" },
        }
        self.subTabs = {}
        for index, def in ipairs(defs) do
            local button = widgets.button(self.subBar, def.label, {
                BackgroundColor3 = theme.panelAlt,
                Size = UDim2.new(0, 130, 1, 0),
                TextSize = 11,
                LayoutOrder = index,
            })
            button.MouseButton1Click:Connect(function()
                self.showSubTab(def.id)
            end)
            self.subTabs[def.id] = button
        end
        self.showSubTab("create")
    end

    function self.showSubTab(id)
        if not self.subPages then
            return
        end
        for name, page in pairs(self.subPages) do
            page.Visible = (name == id)
        end
        for name, button in pairs(self.subTabs) do
            pcall(function()
                button.BackgroundColor3 = (name == id) and theme.accent or theme.panelAlt
            end)
        end
        if id == "list" and self.ordersTab then
            self.ordersTab.render(self.ctx)
        end
    end

    function self.showOrdersList()
        self.showTab("orders")
        self.showSubTab("list")
    end

    function self.showTab(id)
        self.currentTab = id
        for name, page in pairs(self.pages) do
            page.Visible = (name == id)
        end
        for name, button in pairs(self.tabs) do
            pcall(function()
                button.BackgroundColor3 = (name == id) and theme.accent or theme.panelAlt
            end)
        end
        self.subBar.Visible = (id == "orders")
        if id == "orders" then
            self.buildSubTabs()
        end
    end

    function self.setVisible(state)
        self.visible = state and true or false
        if self.gui then
            pcall(function()
                self.gui.Enabled = self.visible
            end)
        end
    end

    function self.toggle()
        self.setVisible(not self.visible)
        return self.visible
    end

    function self.refresh(state, tracker)
        if not self.gui or not self.visible then
            return
        end
        pcall(function()
            if self.currentTab == "farm" and env.farmTab.update then
                env.farmTab.update(state, tracker)
            end
            if self.currentTab == "settings" and env.settingsTab.update then
                env.settingsTab.update(state, self.ctx)
            end
        end)
    end

    return self
end

return Window
end

MODULE_DEFS['ui.app'] = function(require)
-- Приложение: связывает состояние, заказы, трекер, UI и игровые модули.
local App = {}

App.new = function(env)
    env = env or {}
    local Util = env.Util
    local Events = env.Events
    local Json = env.Json
    local Store = env.Store
    local ConfigModule = env.Config
    local StateModule = env.State
    local OrdersModule = env.Orders
    local TrackerModule = env.Tracker
    local ApiModule = env.Api
    local LobbyModule = env.Lobby
    local TeleportModule = env.Teleport
    local AutoPlayModule = env.AutoPlay

    local Theme = env.Theme
    local Widgets = env.Widgets
    local Notify = env.Notify
    local Hud = env.Hud
    local Window = env.Window
    local FarmTab = env.FarmTab
    local OrdersTab = env.OrdersTab
    local SettingsTab = env.SettingsTab

    -- Окружение для файлового хранилища ---------------------------------------
    local genv = nil
    pcall(function()
        genv = getgenv and getgenv() or nil
    end)

    local function pick(name)
        if genv and type(genv[name]) == "function" then
            return genv[name]
        end
        local value = rawget(_G, name)
        if type(value) == "function" then
            return value
        end
        return nil
    end

    local function accountId()
        local api = self.api
        if not api then
            return "0"
        end
        local id = api.myAccount()
        return tostring(id)
    end

    local configPath = "TDSHub/config.json"
    local function readText(path)
        local reader = pick("readfile")
        if not reader then
            return nil
        end
        local ok, value = pcall(reader, path)
        if ok then
            return value
        end
        return nil
    end
    local function writeText(path, content)
        local writer = pick("writefile")
        if not writer then
            return false
        end
        local ok = pcall(writer, path, content)
        return ok
    end
    local function ensureFolder(path)
        local maker = pick("makefolder")
        local isFolder = pick("isfolder")
        if isFolder then
            local ok, exists = pcall(isFolder, path)
            if ok and exists then
                return true
            end
        end
        if maker then
            local ok = pcall(maker, path)
            return ok
        end
        return false
    end

    return function()
        local self = { env = env }

        -- Конфиг ----------------------------------------------------------------
        ensureFolder("TDSHub")
        local loadedConfig = nil
        local rawConfig = readText(configPath)
        if rawConfig and rawConfig ~= "" then
            local decoded = Json.decode(rawConfig)
            if type(decoded) == "table" then
                loadedConfig = decoded
            else
                Util.warn("конфиг повреждён, беру настройки по умолчанию")
            end
        end
        local defaults = ConfigModule.defaults()
        if loadedConfig and type(loadedConfig.currency) == "table" then
            -- Пользовательские пути не затираем дефолтами.
            defaults.currency = Util.merge(defaults.currency, loadedConfig.currency)
        end
        if loadedConfig and type(loadedConfig.places) == "table" then
            defaults.places = Util.merge(defaults.places, loadedConfig.places)
        end
        for key, value in pairs(loadedConfig or {}) do
            if type(value) ~= "table" and defaults[key] ~= nil then
                defaults[key] = value
            elseif type(value) == "table" and type(defaults[key]) == "table" and key ~= "currency" and key ~= "places" then
                defaults[key] = Util.merge(defaults[key], value)
            end
        end
        local config = defaults
        self.config = config

        -- Базовые сервисы -------------------------------------------------------
        local state = StateModule.new()
        local api = ApiModule.new({
            util = Util,
            config = config,
        })
        self.api = api
        self.state = state

        local store = Store.new({
            json = Json,
            util = Util,
            prefix = "TDSHub",
            folder = "TDSHub/accounts",
            getUserId = accountId,
            readfile = pick("readfile"),
            writefile = pick("writefile"),
            fileExists = pick("isfile") or pick("fileExists"),
            makefolder = pick("makefolder"),
            isfolder = pick("isfolder"),
        })
        self.store = store
        ensureFolder("TDSHub/accounts")

        local orders = OrdersModule.new({ util = Util })
        self.orders = orders

        local tracker = TrackerModule.new({
            util = Util,
            historyLimit = config.tracking.historyLimit,
        })
        self.tracker = tracker

        -- Загрузка профиля аккаунта --------------------------------------------
        local function currentAccount()
            local id, name = api.myAccount()
            state.setAccount(id, name)
            return tostring(id)
        end

        local function loadProfile()
            local id = currentAccount()
            local profile = store.load(id)
            orders.load(profile.orders)
            tracker.resetSession()
            if profile.lastCoins ~= nil or profile.lastGems ~= nil or profile.lastTickets ~= nil then
                state.setCurrency(profile.lastCoins, profile.lastGems, "cache", false, profile.lastTickets)
            end
            Util.log("профиль аккаунта %s загружен (заказов: %d)", id, #orders.list())
            return profile
        end

        local function saveProfile(force)
            local id = tostring(state.accountId)
            local profile = store.load(id)
            profile.orders = orders.export()
            profile.lastCoins = state.coinsKnown and state.coins or profile.lastCoins
            profile.lastGems = state.gemsKnown and state.gems or profile.lastGems
            profile.lastTickets = state.ticketsKnown and state.tickets or profile.lastTickets
            profile.updatedAt = Util.timestamp()
            profile.version = tostring(env.Info and env.Info.version or "1")
            store.persist(id, { force = force })
        end

        local function saveConfig(force)
            -- Сохраняем всё, кроме колбэков (их в JSON не положить).
            local serializable = {}
            for key, value in pairs(config) do
                if type(value) ~= "function" then
                    serializable[key] = value
                end
            end
            if type(serializable.currency) == "table" then
                serializable.currency.custom = nil
            end
            local ok = writeText(configPath, Json.encode(serializable))
            if not ok then
                Util.warn("конфиг не сохранён: экзекьютор не даёт доступ к файлам")
                return false
            end
            if force then
                Util.log("конфиг сохранён: %s", configPath)
            end
            return true
        end

        self.saveConfig = saveConfig

        -- UI-каркас -------------------------------------------------------------
        local theme = Theme.build({ accent = config.ui.accent, transparency = config.ui.transparency })
        local widgets = Widgets.new({ util = Util, theme = theme })
        local notify = Notify.new({ theme = theme, widgets = widgets, util = Util, api = api })
        notify.enabled = config.ui.notifications ~= false
        notify.setEnabled = function(value)
            notify.enabled = value and true or false
        end
        self.notify = notify

        local hud = Hud.new({
            theme = theme,
            widgets = widgets,
            util = Util,
            api = api,
            config = config,
            onOpenWindow = function()
                if self.window then
                    self.window.setVisible(true)
                end
            end,
        })
        self.hud = hud

        local ctx = {
            util = Util,
            theme = theme,
            widgets = widgets,
            config = config,
            state = state,
            api = api,
            orders = orders,
            tracker = tracker,
            store = store,
            notify = notify,
            version = env.Info and env.Info.version or "1.0.0",
            saveConfig = saveConfig,
            persistOrders = function()
                saveProfile(true)
            end,
            refreshNow = function()
                self.pollCurrency(true)
            end,
            notify = notify.push,
            autoplay = function() return self.autoplay end,
            teleport = function() return self.teleport end,
            setHudVisible = function(value)
                hud.setVisible(value)
            end,
            applyHotkey = function()
                self.applyHotkey()
            end,
            refreshAll = function()
                if self.window then
                    self.window.refresh(state, tracker)
                    if self.window.ordersTab and self.window.currentTab == "orders" then
                        self.window.ordersTab.render(ctx)
                    end
                end
                self.updateHud()
            end,
            showOrdersList = function()
                if self.window then
                    self.window.showOrdersList()
                end
            end,
        }
        -- Совместимость: код UI вызывает ctx.notify(text, kind) и ctx.autoplay.tryPlay()
        ctx.notify = function(text, kind)
            if kind == "success" then
                notify.success(text)
            elseif kind == "error" then
                notify.error(text)
            elseif kind == "warn" then
                notify.warn(text)
            else
                notify.push(text, "info")
            end
        end
        self.ctx = ctx

        local autoplay = AutoPlayModule.new({ util = Util, config = config, lobby = LobbyModule.new({ util = Util, config = config, api = api }) })
        self.autoplay = autoplay
        ctx.autoplay = autoplay

        -- Заказы: при изменении сразу сохраняем профиль.
        orders.onChange(function(name)
            saveProfile()
        end)

        -- UI: окно ---------------------------------------------------------------
        local window = Window.new({
            theme = theme,
            widgets = widgets,
            util = Util,
            api = api,
            farmTab = FarmTab.new({ theme = theme, widgets = widgets, util = Util }),
            ordersTab = OrdersTab.new({ theme = theme, widgets = widgets, util = Util }),
            settingsTab = SettingsTab.new({ theme = theme, widgets = widgets, util = Util }),
        })
        self.window = window
        self.teleport = TeleportModule.new({
            util = Util,
            config = config,
            api = api,
            onPlaceChanged = function(previous, nextPlace)
                -- Перезагрузка не нужна, если хаб уже работает в новом месте,
                -- но статистику матча и авто-вход надо обновить.
                Util.log("место изменилось (%s -> %s)", tostring(previous), tostring(nextPlace))
                self.onPlaceChanged()
            end,
        })
        ctx.teleport = self.teleport

        -- Замеры ----------------------------------------------------------------
        local function placeKind()
            local lobby = LobbyModule.new({ util = Util, config = config, api = api })
            return lobby.detect(), lobby
        end

        function self.updateHud()
            local snap = state.snapshot()
            local orderInfo = nil
            local active = orders.accepted()
            if active then
                local percent = orders.progress(active)
                orderInfo = {
                    percent = percent,
                    text = string.format("заказ «%s»: %d%%", active.name, math.floor(percent)),
                    color = percent >= 100 and theme.green or theme.accent,
                }
            else
                local done = 0
                for _, order in ipairs(orders.list()) do
                    if order.status == "done" then
                        done = done + 1
                    end
                end
                orderInfo = {
                    percent = 0,
                    text = done > 0 and string.format("готово заказов: %d", done) or "заказ: не принят",
                    color = done > 0 and theme.green or theme.muted,
                }
            end
            hud.update(state, tracker, orderInfo)
            window.refresh(state, tracker)
        end

        -- Опрос баланса ---------------------------------------------------------
        local lastPoll = 0
        function self.pollCurrency(force)
            local now = Util.now()
            if not force and now - lastPoll < config.currency.pollSeconds then
                return
            end
            lastPoll = now
            local coins, gems, source, _, tickets = api.readBalance()
            if coins == nil and gems == nil and tickets == nil then
                state.currencySource = "нет данных"
                return
            end
            local known = source ~= "cache"
            state.setCurrency(coins, gems, source, known, tickets)
            local delta = tracker.pushBalance(coins, gems, tickets)
            if delta.coins > 0 or delta.gems > 0 then
                local applied = orders.applyDelta(delta.coins, delta.gems)
                if applied and active then
                    ctx.refreshAll()
                end
                if env.onEarning then
                    pcall(env.onEarning, delta)
                end
            end
            self.updateHud()
        end

        function self.onPlaceChanged()
            local kind, lobby = placeKind()
            state.setPlace(kind, api.placeId(), lobby.placeName())
            if kind == "game" and not tracker.inGame() then
                tracker.beginGame({ coins = state.coins or 0, gems = state.gems or 0 })
                Util.log("матч начат: %s", tostring(state.placeName))
                if config.autoplay.autoAcceptOrders then
                    for _, order in ipairs(orders.list()) do
                        if order.status == "draft" then
                            orders.accept(order.id)
                            notify.success("Заказ «" .. order.name .. "» принят автоматически")
                            break
                        end
                    end
                end
            elseif kind == "lobby" and tracker.inGame() then
                local entry = tracker.endGame("lobby")
                if entry then
                    Util.log("игра закончена: %s монет за %s", Util.shortNumber(entry.coins), Util.formatDuration(entry.duration))
                end
            end
            self.updateHud()
        end

        -- Горячая клавиша -------------------------------------------------------
        function self.applyHotkey()
            if self.hotkeyConnection then
                pcall(function()
                    self.hotkeyConnection:Disconnect()
                end)
                self.hotkeyConnection = nil
            end
            local keyName = tostring(config.ui.toggleKey or "RightShift")
            local services = api.services()
            local input = services and services.userInput
            if not input then
                local ok, service = pcall(function()
                    return game:GetService("UserInputService")
                end)
                if ok then
                    input = service
                end
            end
            if not input then
                Util.warn("UserInputService недоступен — горячая клавиша не работает")
                return
            end
            local ok, connection = pcall(function()
                return input.InputBegan:Connect(function(inputObject, processed)
                    if processed then
                        return
                    end
                    local keyCode = inputObject.KeyCode
                    local name = tostring(keyCode):gsub("Enum.KeyCode.", "")
                    if name == keyName then
                        local visible = window.toggle()
                        if hud.gui then
                            hud.setVisible(visible)
                        end
                    end
                end)
            end)
            if ok then
                self.hotkeyConnection = connection
            end
        end

        -- Инициализация ---------------------------------------------------------
        self.alive = true

        function self.destroy()
            self.alive = false
            if self.hotkeyConnection then
                pcall(function()
                    self.hotkeyConnection:Disconnect()
                end)
                self.hotkeyConnection = nil
            end
            pcall(function()
                saveProfile(true)
            end)
            if hud.destroy then
                pcall(hud.destroy)
            end
            if window.gui then
                pcall(function()
                    window.gui:Destroy()
                end)
                window.gui = nil
            end
            local holder = api.localPlayer() and api.resolvePath(api.localPlayer(), "PlayerGui/TDSHubNotifications")
            if holder then
                pcall(function()
                    holder:Destroy()
                end)
            end
            Util.log("хаб выгружен")
        end

        function self.start()
            loadProfile()
            local kind, lobby = placeKind()
            state.setPlace(kind, api.placeId(), lobby.placeName())
            state.setAccount(api.myAccount())
            window.build(ctx)
            hud.build()
            hud.setVisible(true)
            self.applyHotkey()

            if kind == "game" then
                tracker.beginGame({ coins = state.coins or 0, gems = state.gems or 0 })
            end

            self.pollCurrency(true)
            self.updateHud()

            self.teleport.watch()
            if config.places.autoReload ~= false then
                local ok, reason = self.teleport.registerQueueOnTeleport()
                if not ok then
                    Util.warn("queue_on_teleport недоступен (%s) — после телепорта запусти скрипт заново вручную", tostring(reason))
                end
            end

            -- Цикл опроса и сохранения.
            local spawnFn = type(task) == "table" and task.spawn or coroutine.wrap
            pcall(spawnFn, function()
                local waitFn = type(task) == "table" and task.wait or wait
                while self.alive do
                    pcall(waitFn, math.max(0.15, config.timers.uiRefresh))
                    pcall(function()
                        self.pollCurrency(false)
                        self.updateHud()
                        if store.hasPending() then
                            saveProfile(false)
                        end
                        -- Раз в ~5 секунд переоцениваем место (лобби/матч).
                        if Util.now() - (self.lastPlaceCheck or 0) > 5 then
                            self.lastPlaceCheck = Util.now()
                            local nextKind = placeKind()
                            if nextKind ~= state.placeKind then
                                self.onPlaceChanged()
                            end
                        end
                        if config.autoplay.enabled and state.placeKind == "lobby" then
                            self.autoplay.tryPlay(false)
                        end
                    end)
                end
            end)

            notify.success(string.format("TDS Hub v%s загружен. Меню: %s", ctx.version, config.ui.toggleKey))
            Util.log("хаб запущен: %s (%s)", tostring(state.placeName), tostring(state.placeKind))
            return self
        end

        self.saveProfile = saveProfile
        self.loadProfile = loadProfile

        if env.autoStart ~= false then
            local ok, err = pcall(self.start)
            if not ok then
                Util.warn("ошибка запуска: %s", tostring(err))
                notify.error("Ошибка запуска: " .. tostring(err))
            end
        end

        return self
    end
end

return App
end

MODULE_DEFS['init'] = function(require)
-- Точка входа: собирает модули и запускает хаб.
local Info = require("version")
local Util = require("core.util")
local Events = require("core.events")
local Json = require("core.json")
local Store = require("core.store")
local ConfigModule = require("core.config")
local StateModule = require("game.state")
local OrdersModule = require("game.orders")
local TrackerModule = require("game.tracker")
local ApiModule = require("game.api")
local LobbyModule = require("game.lobby")
local TeleportModule = require("game.teleport")
local AutoPlayModule = require("game.autoplay")
local Theme = require("ui.theme")
local Widgets = require("ui.widgets")
local Notify = require("ui.notify")
local Hud = require("ui.hud")
local Window = require("ui.window")
local FarmTab = require("ui.farm")
local OrdersTab = require("ui.orders_ui")
local SettingsTab = require("ui.settings_ui")
local App = require("ui.app")

local env = {
    Info = Info,
    Util = Util,
    Events = Events,
    Json = Json,
    Store = Store,
    Config = ConfigModule,
    State = StateModule,
    Orders = OrdersModule,
    Tracker = TrackerModule,
    Api = ApiModule,
    Lobby = LobbyModule,
    Teleport = TeleportModule,
    AutoPlay = AutoPlayModule,
    Theme = Theme,
    Widgets = Widgets,
    Notify = Notify,
    Hud = Hud,
    Window = Window,
    FarmTab = FarmTab,
    OrdersTab = OrdersTab,
    SettingsTab = SettingsTab,
    autoStart = true,
}

local function stopPrevious()
    if type(getgenv) ~= "function" then
        return
    end
    local ok, genv = pcall(getgenv)
    if not ok or type(genv) ~= "table" then
        return
    end
    local previous = genv.TDSHub
    if type(previous) == "table" and previous.hub and type(previous.hub.destroy) == "function" then
        pcall(previous.hub.destroy)
    end
end

stopPrevious()

local factory = App.new(env)
local hub = factory()

local function publicApi()
    if type(getgenv) ~= "function" then
        return nil
    end
    local ok, genv = pcall(getgenv)
    if not ok or type(genv) ~= "table" then
        return nil
    end
    local api = {
        version = Info.version,
        repo = Info.repo,
        hub = hub,
        toggle = function()
            if hub.window then
                return hub.window.toggle()
            end
            return false
        end,
        show = function()
            if hub.window then
                hub.window.setVisible(true)
            end
        end,
        hide = function()
            if hub.window then
                hub.window.setVisible(false)
            end
        end,
        showOrders = function()
            if hub.ctx then
                hub.ctx.showOrdersList()
            end
        end,
        createOrder = function(payload)
            local order, err = hub.orders.create(payload)
            if order then
                hub.saveProfile(true)
                hub.ctx.refreshAll()
            end
            return order, err
        end,
        acceptOrder = function(id)
            local ok, err = hub.orders.accept(id)
            if ok then
                hub.saveProfile(true)
                hub.ctx.refreshAll()
            end
            return ok, err
        end,
        listOrders = function()
            return hub.orders.list()
        end,
        removeOrder = function(id)
            local ok = hub.orders.remove(id)
            if ok then
                hub.saveProfile(true)
                hub.ctx.refreshAll()
            end
            return ok
        end,
        save = function()
            hub.saveProfile(true)
            return true
        end,
        snapshot = function()
            return hub.state.snapshot()
        end,
    }
    genv.TDSHub = api
    return api
end

publicApi()

Util.log("TDS Hub v%s готов", Info.version)

return hub
end

local MODULE_CACHE = {}
local function __require(name)
  local cached = MODULE_CACHE[name]
  if cached ~= nil then return cached end
  local factory = MODULE_DEFS[name]
  if factory == nil then error('TDSHub: module not found: ' .. tostring(name), 0) end
  local result = factory(__require)
  MODULE_CACHE[name] = result
  return result
end
return __require('init')
