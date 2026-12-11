--[[
  TDS Hub  v1.5.0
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
Info.version = "1.5.0"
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
            sources = { "remotes", "game", "leaderstats", "playerstats", "ui" },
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
            -- TDS-подобные профили: числа лежат вроде Player.Profile.Gems.
            profiles = {
                folders = { "Profile", "PlayerStats", "Data", "Stats", "PlayerData", "Save" },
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
            -- Места, где лобби и матч — ОДНО И ТО ЖЕ место (TDS). Тут нельзя
            -- различать по PlaceId или названию: смотрим на кнопки игры.
            samePlaceIds = { 3260590327 },
            -- Ключевые слова: если в названии места они есть — это лобби / игра.
            lobbyKeywords = { "lobby", "hub", "menu", "lounge" },
            gameKeywords = { "tds", "tower", "defense", "match", "wave" },
            -- Имена кнопок в лобби, которые хаб нажимает для входа в игру.
            playButtonNames = { "Play", "PlayButton", "Start", "StartGame", "Solo", "TowerDefense", "Играть" },
            -- Какой режим выбирать перед нажатием Play (TDS: Normal/Hard/Molten/Fallen).
            modeName = "Normal",
            -- Вход через ремут: многие игры открывают матч не кликом, а
            -- отправкой RemoteEvent/RemoteFunction с режимом и числом игроков.
            -- Пример TDS: RemoveEvent "StartGame" / аргументы: режим и слоты.
            startRemote = {
                enabled = true,
                -- Точное имя ремута (пусто = искать по словам start/play/match/join).
                name = "",
                -- Аргументы, которые уйдут на сервер. {mode} и {players}
                -- подставляются из полей ниже.
                args = { "{mode}", "{players}" },
                -- Значения по умолчанию.
                mode = "Normal",
                players = 1,
                -- FireServer (RemoteEvent) или InvokeServer (RemoteFunction).
                kind = "FireServer",
                -- Пробовать ремут до клика по кнопкам (иначе — после).
                beforeButtons = true,
            },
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
            -- Показывать мини-меню (HUD) на экране.
            showHud = true,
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
        local levelsBefore = Util.number(payload.levelsBefore)
        local levelsGoal = Util.number(payload.levelsGoal)
        if coinsGoal < 0 or gemsGoal < 0 or levelsGoal < 0 then
            return nil, "Цель не может быть отрицательной"
        end
        if coinsGoal <= 0 and gemsGoal <= 0 and levelsGoal <= 0 then
            return nil, "Нужно задать цель: монеты, гемы или уровни"
        end
        local order = {
            id = self.nextId,
            name = name,
            account = Util.trim(payload.account or ""),
            coinsBefore = coinsBefore,
            gemsBefore = gemsBefore,
            coinsGoal = coinsGoal,
            gemsGoal = gemsGoal,
            levelsBefore = levelsBefore,
            levelsGoal = levelsGoal,
            levelsEarned = 0,
            coinsAfter = coinsBefore + coinsGoal,
            gemsAfter = gemsBefore + gemsGoal,
            levelsAfter = levelsBefore + levelsGoal,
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
        local levelsDone = order.levelsGoal <= 0 or order.levelsEarned >= order.levelsGoal
        return coinsDone and gemsDone and levelsDone
    end

    function self.progress(order)
        if not order then
            return 0
        end
        local totalGoal = order.coinsGoal + order.gemsGoal + order.levelsGoal
        if totalGoal <= 0 then
            return 0
        end
        local earned = math.min(order.coinsEarned, order.coinsGoal)
            + math.min(order.gemsEarned, order.gemsGoal)
            + math.min(order.levelsEarned, order.levelsGoal)
        return Util.clamp((earned / totalGoal) * 100, 0, 100)
    end

    function self.remaining(order)
        return {
            coins = math.max(0, order.coinsGoal - order.coinsEarned),
            gems = math.max(0, order.gemsGoal - order.gemsEarned),
            levels = math.max(0, order.levelsGoal - order.levelsEarned),
        }
    end

    -- Учёт заработка. Вызывается при каждом изменении баланса.
    -- deltaCoins/deltaGems — насколько вырос баланс с прошлого замера.
    -- Пока заказ выполняется, это прибавляется к нему; иначе — игнорируется.
    function self.applyDelta(deltaCoins, deltaGems, deltaLevels)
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
        if deltaLevels and deltaLevels > 0 then
            order.levelsEarned = (order.levelsEarned or 0) + deltaLevels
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

    -- Ручное добавление прогресса (например, засчитанные уровни или победы).
    function self.addEarned(coins, gems, levels)
        return self.applyDelta(coins or 0, gems or 0, levels or 0)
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
                    levelsBefore = Util.number(raw.levelsBefore),
                    levelsGoal = Util.number(raw.levelsGoal),
                    levelsEarned = Util.number(raw.levelsEarned),
                    coinsEarned = Util.number(raw.coinsEarned),
                    gemsEarned = Util.number(raw.gemsEarned),
                    coinsAfter = Util.number(raw.coinsAfter),
                    gemsAfter = Util.number(raw.gemsAfter),
                    levelsAfter = Util.number(raw.levelsAfter),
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
            teleportService = service("TeleportService"),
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


    -- ======================================================================
    -- Умный поиск валюты по данным игры
    --
    -- Игра часто не отдаёт баланс по одному фиксированному пути: у TDS это
    -- может быть Player.Profile.Gems, Player.Leaderstats.Coins, папка в
    -- ReplicatedStorage и т.п. Поэтому один раз обходим известные корни,
    -- запоминаем реальные пути найденных чисел и потом читаем только их.
    -- ======================================================================
    local CURRENCY_KEYWORDS = {
        coins = { "coin", "cash", "money", "монет", "деньг" },
        gems = { "gem", "diamond", "crystal", "гем", "алмаз" },
        tickets = { "ticket", "тикет", "билет" },
    }

    local function nameMatches(text, kind)
        local lowered = tostring(text or ""):lower()
        for _, word in ipairs(CURRENCY_KEYWORDS[kind] or {}) do
            if lowered:find(word, 1, true) then
                return true
            end
        end
        return false
    end

    -- Из «Gems», «GemsValue», «gems_amount» делаем ключ для поиска.
    local function scoreName(text, kind)
        local lowered = tostring(text or ""):lower()
        if lowered == kind:sub(1, #lowered) and lowered ~= "" then
            return 3
        end
        if nameMatches(lowered, kind) then
            return 2
        end
        return 0
    end

    local function scanRoot(root, kind, out, rootName)
        if root == nil then
            return
        end
        local ok, descendants = pcall(function()
            return root:GetDescendants()
        end)
        if not ok then
            return
        end
        for _, instance in ipairs(descendants) do
            local fineClass, className = pcall(function()
                return instance.ClassName
            end)
            if fineClass and (className == "IntValue" or className == "NumberValue"
                or className == "StringValue")
                and not isOwnGui(instance) then
                local fineName, name = pcall(function()
                    return instance.Name
                end)
                if fineName then
                    local score = scoreName(name, kind)
                    if score > 0 then
                        local fineValue, value = pcall(function()
                            return instance.Value
                        end)
                        local numeric = tonumber(fineValue and value or nil)
                        if numeric ~= nil then
                            out[#out + 1] = {
                                instance = instance,
                                value = numeric,
                                score = score,
                                path = rootName .. "/" .. tostring(name),
                            }
                        end
                    end
                end
            end
        end
    end

    -- Ищем числа-кандидаты в игроке, его папках и ReplicatedStorage.
    function self.findCurrencyValues(kind)
        local out = {}
        local player = self.localPlayer()
        if player then
            scanRoot(player, kind, out, "Player")
        end
        local replicated = service("ReplicatedStorage")
        if replicated then
            scanRoot(replicated, kind, out, "ReplicatedStorage")
        end
        table.sort(out, function(a, b)
            if a.score ~= b.score then
                return a.score > b.score
            end
            return a.value > b.value
        end)
        return out
    end

    local scannedAt = 0
    local scannedPaths = { coins = nil, gems = nil, tickets = nil }

    -- Пересобрать кэш путей (дорого, поэтому не чаще раза в 10 секунд).
    function self.refreshCurrencyPaths(force)
        local now = Util.now()
        if not force and now - scannedAt < 10 then
            return scannedPaths
        end
        scannedAt = now
        for _, kind in ipairs({ "coins", "gems", "tickets" }) do
            local found = self.findCurrencyValues(kind)
            local first = found[1]
            if first and first.score >= 2 then
                scannedPaths[kind] = first
            end
        end
        return scannedPaths
    end

    function self.currencyPaths()
        return scannedPaths
    end

    local function readFromGameData()
        -- Сначала профиль TDS (Player.Profile.<...>), затем общий поиск.
        local spec = Config.currency.profiles or {}
        local folders = spec.folders or { "Profile", "PlayerStats", "Data", "Stats" }
        local player = self.localPlayer()
        if player then
            for _, folderName in ipairs(folders) do
                local folder = resolvePath(player, folderName)
                if folder then
                    local coins = readFromPlayerPath(folderName .. "/Coins")
                        or readFromPlayerPath(folderName .. "/Cash")
                    local gems = readFromPlayerPath(folderName .. "/Gems")
                        or readFromPlayerPath(folderName .. "/Diamonds")
                    local tickets = nil
                    if Config.ui and Config.ui.useTickets then
                        tickets = readFromPlayerPath(folderName .. "/Tickets")
                    end
                    if coins ~= nil or gems ~= nil then
                        return coins, gems, "profile:" .. folderName, tickets
                    end
                end
            end
        end
        local paths = self.refreshCurrencyPaths(false)
        local coins = paths.coins and valueOf(paths.coins.instance) or nil
        local gems = paths.gems and valueOf(paths.gems.instance) or nil
        local tickets = nil
        if Config.ui and Config.ui.useTickets then
            tickets = paths.tickets and valueOf(paths.tickets.instance) or nil
        end
        if coins == nil and gems == nil and tickets == nil then
            return nil
        end
        return coins, gems, "game", tickets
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
                elseif source == "game" then
                    return readFromGameData()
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
        return "Источники валюты настраиваются в «Настройки -> Валюта». Сейчас: "
            .. table.concat(Config.currency.sources or {}, " -> ")
    end

    return self
end

return Api
end

MODULE_DEFS['game.lobby'] = function(require)
-- Определение «лобби или матч», поиск кнопок входа в игру и сам вход.
--
-- Почему так: в TDS нельзя телепортироваться «самому» — матч создаёт сервер.
-- Поэтому вход = нажать в лобби кнопку выбора режима (например «Normal»),
-- затем «Play», а в матче — «Ready»/«Готов». Плюс запасной вариант:
-- TeleportService:Teleport(placeId) для прямого перехода на место игры.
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
        if Util.contains(rules.lobbyPlaceIds, placeId) and not Util.contains(rules.samePlaceIds, placeId) then
            return "lobby"
        end
        if Util.contains(rules.gamePlaceIds, placeId) and not Util.contains(rules.samePlaceIds, placeId) then
            return "game"
        end
        -- TDS и подобные игры: лобби и матч — одно место. Различаем по тому,
        -- есть ли на экране кнопка «Play» (значит, мы в лобби).
        if Util.contains(rules.samePlaceIds, placeId) then
            local play = self.findPlayButton()
            if play then
                return "lobby"
            end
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

    --------------------------------------------------------------------------
    -- Поиск кнопок в интерфейсе игры
    --------------------------------------------------------------------------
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

    local function isOwnGui(instance)
        local current = instance
        local guard = 0
        while current and guard < 10 do
            guard = guard + 1
            local ok, name = pcall(function()
                return current.Name
            end)
            if ok and type(name) == "string" and name:sub(1, 6) == "TDSHub" then
                return true
            end
            local fine, parent = pcall(function()
                return current.Parent
            end)
            if not fine then
                return false
            end
            current = parent
        end
        return false
    end

    local function buttonText(button)
        local parts = {}
        local okText, text = pcall(function()
            return button.Text
        end)
        if okText and type(text) == "string" then
            parts[#parts + 1] = text
        end
        -- В TDS часть кнопок собрана из картинки и подписи внутри.
        local okKids, kids = pcall(function()
            return button:GetDescendants()
        end)
        if okKids then
            for _, kid in ipairs(kids) do
                local fine, kidText = pcall(function()
                    return kid.Text
                end)
                if fine and type(kidText) == "string" and kidText ~= "" then
                    parts[#parts + 1] = kidText
                end
            end
        end
        return table.concat(parts, " ")
    end

    local function visible(instance)
        local ok, value = pcall(function()
            return instance.Visible
        end)
        return (not ok) or value ~= false
    end

    local buttonCache = nil
    local buttonCacheAt = 0

    -- Сбросить кэш кнопок (после клика интерфейс игры меняется, а также
    -- когда тест/игра подменяет кнопки между вызовами).
    function self.invalidateButtons()
        buttonCache = nil
        buttonCacheAt = 0
    end

    -- Все видимые кнопки PlayerGui с их подписями.
    function self.listButtons(force)
        local now = Util.now()
        if not force and buttonCache and now - buttonCacheAt < 1.5 then
            return buttonCache
        end
        buttonCacheAt = now
        local gameApi = api()
        if not gameApi then
            return {}
        end
        local player = gameApi.localPlayer()
        if not player then
            return {}
        end
        local playerGui = gameApi.resolvePath(player, "PlayerGui")
        if playerGui == nil then
            return {}
        end
        local ok, descendants = pcall(function()
            return playerGui:GetDescendants()
        end)
        if not ok then
            return {}
        end
        local out = {}
        for _, instance in ipairs(descendants) do
            if isButton(instance) and visible(instance) and not isOwnGui(instance) then
                local fine, name = pcall(function()
                    return instance.Name
                end)
                out[#out + 1] = {
                    object = instance,
                    name = fine and tostring(name) or "",
                    text = buttonText(instance),
                }
            end
        end
        buttonCache = out
        return out
    end

    -- Кнопка «играть»: по списку имён/текста из конфига.
    function self.findPlayButton()
        local wanted = {}
        for _, nameValue in ipairs(Config.places.playButtonNames or {}) do
            wanted[lower(nameValue)] = true
        end
        local fallback = nil
        for _, entry in ipairs(self.listButtons()) do
            local name = lower(entry.name)
            local text = lower(entry.text)
            if wanted[name] or wanted[text] then
                return entry.object, entry
            end
            if text == "play" or text == "играть" or text == "start" then
                return entry.object, entry
            end
            if not fallback and (text:find("play", 1, true) or text:find("играть", 1, true)) then
                fallback = entry
            end
        end
        if fallback then
            return fallback.object, fallback
        end
        return nil, nil
    end

    -- Кнопка режима (Normal / Hard / Molten / Fallen).
    function self.findModeButton()
        local wanted = lower(Config.places.modeName or "Normal")
        if wanted == "" then
            return nil
        end
        for _, entry in ipairs(self.listButtons()) do
            local name = lower(entry.name)
            local text = lower(entry.text)
            if name == wanted or text == wanted or text:find(wanted, 1, true) then
                return entry.object, entry
            end
        end
        return nil
    end

    -- Кнопка «готов» в матче.
    function self.findReadyButton()
        local words = { "ready", "готов", "start", "старт", "continue", "продолжить" }
        for _, entry in ipairs(self.listButtons()) do
            local name = lower(entry.name)
            local text = lower(entry.text)
            for _, word in ipairs(words) do
                if name == word or text == word or text:find(word, 1, true) then
                    return entry.object, entry
                end
            end
        end
        return nil, nil
    end

    -- Какие способы клика доступны в этом экзекьюторе.
    function self.clickCapabilities()
        local caps = {}
        caps.firesignal = type(firesignal) == "function"
        caps.getconnections = type(getconnections) == "function"
        caps.virtualInput = false
        pcall(function()
            caps.virtualInput = game:GetService("VirtualInputManager") ~= nil
        end)
        caps.mouse1click = type(mouse1click) == "function" or type(mouse1click) == nil
        return caps
    end

    local function centre(button)
        local okPos, position = pcall(function()
            return button.AbsolutePosition
        end)
        local okSize, size = pcall(function()
            return button.AbsoluteSize
        end)
        if not okPos or position == nil then
            return nil, nil
        end
        local halfX = (okSize and size and size.X or 0) / 2
        local halfY = (okSize and size and size.Y or 0) / 2
        return position.X + halfX, position.Y + halfY
    end

    -- Клик по кнопке игры. Порядок важен: у внешних экзекьюторов (Solara)
    -- firesignal и getconnections отсутствуют, поэтому нужен виртуальный клик.
    local function buttonPressed(button)
        if button == nil then
            return false
        end
        -- 1) firesignal — самый надёжный путь там, где он есть.
        if type(firesignal) == "function" then
            local ok = pcall(firesignal, button.MouseButton1Click)
            if ok then
                return true
            end
        end
        -- 2) getconnections + Fire.
        if type(getconnections) == "function" then
            local ok = pcall(function()
                local connections = getconnections(button.MouseButton1Click)
                if connections and #connections > 0 then
                    for _, connection in ipairs(connections) do
                        if type(connection.Fire) == "function" then
                            connection:Fire()
                            return
                        end
                    end
                    error("нет Fire")
                end
                error("нет соединений")
            end)
            if ok then
                return true
            end
        end
        -- 3) Виртуальный клик мышью по центру кнопки.
        local x, y = centre(button)
        if x then
            local ok = pcall(function()
                local vim = game:GetService("VirtualInputManager")
                vim:SendMouseButtonEvent(x, y, 0, true, game, 1)
                vim:SendMouseButtonEvent(x, y, 0, false, game, 1)
            end)
            if ok then
                return true
            end
            -- 4) Классические mouse1click + mousemoveabs.
            local okMouse = pcall(function()
                if type(mousemoveabs) == "function" then
                    mousemoveabs(x, y)
                end
                if type(mouse1click) == "function" then
                    mouse1click()
                end
            end)
            if okMouse and (type(mouse1click) == "function") then
                return true
            end
        end
        -- 5) Последняя попытка — Activate.
        local okActivate = pcall(function()
            button:Activate()
        end)
        return okActivate
    end

    self.clickButton = buttonPressed

    -- Совместимость со старым кодом: просто нажать «играть».
    function self.pressPlay()
        local button, entry = self.findPlayButton()
        if not button then
            return false, "кнопка «Play» не найдена"
        end
        buttonPressed(button)
        Util.log("нажал «играть»: %s", tostring(entry and entry.text or button.Name))
        return true
    end

    --------------------------------------------------------------------------
    -- Вход через ремут (главный путь в играх вроде TDS)
    --
    -- TDS открывает матч не «кликом», а отправкой на сервер ремута с режимом и
    -- количеством игроков. Поэтому сначала пробуем ремут, а кнопки — как запасной
    -- вариант.
    --------------------------------------------------------------------------
    local START_WORDS = {
        "start", "play", "match", "join", "queue", "ready", "begin", "game",
        "teleport", "lobby", "solo", "difficulty", "launch", "spawn", "vote",
    }

    -- Покупки и награды трогать нельзя: их отправка списывает валюту или выдаёт
    -- предмет. Такие ремуты автопоиск пропускает.
    local BLOCK_WORDS = {
        "buy", "purchase", "shop", "robux", "crate", "trade", "sell", "reward",
        "claim", "spin", "gift", "daily", "premium",
    }

    local function hasWord(name, words)
        local lowered = lower(name)
        for _, word in ipairs(words) do
            if lowered:find(word, 1, true) then
                return true
            end
        end
        return false
    end

    local function looksLikeStart(name)
        if hasWord(name, BLOCK_WORDS) then
            return false
        end
        return hasWord(name, START_WORDS)
    end

    -- Найти ремут старта: ReplicatedStorage и PlayerGui.
    -- opts.all = true — брать все ремуты (кроме покупок и наград): нужен, когда
    -- имя старта вообще не похоже на «start/play» и поиск по словам пуст.
    function self.findStartRemotes(opts)
        opts = opts or {}
        local out = {}
        local seen = {}
        local gameApi = api()
        if not gameApi then
            return out
        end
        local spec = (Config.places.startRemote or {})
        local wanted = lower(spec.name or "")
        local roots = {}
        local services = gameApi.services()
        if services.replicated then
            roots[#roots + 1] = services.replicated
        end
        local player = gameApi.localPlayer()
        if player then
            roots[#roots + 1] = player
            local gui = gameApi.resolvePath(player, "PlayerGui")
            if gui then
                roots[#roots + 1] = gui
            end
        end
        for _, root in ipairs(roots) do
            local ok, descendants = pcall(function()
                return root:GetDescendants()
            end)
            if ok then
                for _, instance in ipairs(descendants) do
                    local fine, className = pcall(function()
                        return instance.ClassName
                    end)
                    if fine and (className == "RemoteEvent" or className == "RemoteFunction") then
                        local fineName, name = pcall(function()
                            return instance.Name
                        end)
                        if fineName then
                            local matched = false
                            if opts.all then
                                matched = not hasWord(name, BLOCK_WORDS)
                            elseif wanted ~= "" then
                                matched = lower(name) == wanted or lower(name):find(wanted, 1, true) ~= nil
                            else
                                matched = looksLikeStart(name)
                            end
                            -- PlayerGui лежит и у игрока, и сам по себе —
                            -- без этого один ремут попадал в список дважды.
                            if matched and not seen[instance] then
                                seen[instance] = true
                                out[#out + 1] = { object = instance, name = name, kind = className }
                            end
                        end
                    end
                end
            end
        end
        return out
    end

    local function buildArgs(spec)
        -- Приоритет: режим из настроек старта, затем общий modeName.
        local modeValue = spec.mode
        if modeValue == nil or modeValue == "" or modeValue == "Normal" then
            modeValue = Config.places.modeName or modeValue or "Normal"
        end
        local peopleValue = spec.players or 1
        local args = {}
        for _, piece in ipairs(spec.args or {}) do
            local text = tostring(piece)
            if text == "{mode}" then
                args[#args + 1] = modeValue
            elseif text == "{players}" then
                args[#args + 1] = peopleValue
            elseif text == "{modeLower}" then
                args[#args + 1] = lower(modeValue)
            elseif text ~= "" then
                local number = tonumber(text)
                args[#args + 1] = number or text
            end
        end
        return args
    end

    -- Отправить ремут старта. Возвращает: true/false, пояснение.
    function self.startViaRemote()
        local spec = Config.places.startRemote or {}
        if spec.enabled == false then
            return false, "ремут выключен в настройках"
        end
        local remotes = self.findStartRemotes()
        if #remotes == 0 then
            return false, "ремут старта не найден"
        end
        local args = buildArgs(spec)
        local chosen = remotes[1]
        local sendMode = spec.kind or "FireServer"
        local ok, err
        if chosen.kind == "RemoteFunction" or sendMode == "InvokeServer" then
            ok, err = pcall(function()
                chosen.object:InvokeServer(table.unpack(args))
            end)
        else
            ok, err = self.fireRemote(chosen.object, args)
        end
        if not ok then
            return false, "ремут " .. tostring(chosen.name) .. ": " .. tostring(err)
        end
        Util.log("отправил ремут старта: %s (%s)", tostring(chosen.name), tostring(sendMode))
        -- Если имя не было задано, запоминаем найденное: дальше не нужно
        -- каждый раз искать ремут по смыслу.
        if tostring(spec.name or "") == "" then
            spec.name = chosen.name
            Config.places.startRemote = spec
        end
        return true, "Ремут " .. tostring(chosen.name)
    end

    --------------------------------------------------------------------------
    -- Автопоиск рабочего ремута
    --
    -- Мы не знаем, как именно TDS называет ремут старта и какие аргументы ждёт.
    -- Поэтому перебираем кандидатов и определяем успех по факту: сервер начинает
    -- телепорт (PlaceId игры / Team / CFrame персонажа меняются) или просто
    -- меняется JobId. Найденный ремут сохраняется в настройки.
    --------------------------------------------------------------------------
    -- Признак того, что сервер начал телепорт: сменилось место, JobId, команда
    -- или персонаж уехал. Возвращает таблицу «снимок до» и функцию проверки.
    local function teleportSnapshot()
        local gameApi = api()
        if not gameApi then
            return nil
        end
        local player = gameApi.localPlayer()
        -- Помимо места/JobId смотрим на интерфейс: в TDS матч может начаться
        -- в том же сервере, и тогда единственный признак — пропала кнопка
        -- «Play» и появилась «Готов».
        local snap = {
            place = gameApi.placeId(),
            jobs = nil,
            team = nil,
            position = nil,
            lobby = (self.findPlayButton() ~= nil),
        }
        pcall(function()
            snap.jobs = game.JobId
        end)
        pcall(function()
            snap.team = player and player.Team
        end)
        pcall(function()
            local character = player and player.Character
            local root = character and character:FindFirstChild("HumanoidRootPart")
            snap.position = root and root.Position
        end)
        return snap
    end

    local function teleportChanged(snap)
        if not snap then
            return false
        end
        local gameApi = api()
        if not gameApi then
            return false
        end
        if gameApi.placeId() ~= snap.place then
            return true
        end
        -- Были в лобби (видна кнопка Play) — и она пропала: матч открылся.
        -- Кэш кнопок сбрасываем, иначе видим уже удалённую кнопку.
        if snap.lobby then
            self.invalidateButtons()
            if not self.findPlayButton() then
                return true
            end
        end
        local player = gameApi.localPlayer()
        local changed = false
        pcall(function()
            if game.JobId ~= snap.jobs then
                changed = true
            end
        end)
        pcall(function()
            if player and player.Team ~= snap.team then
                changed = true
            end
            local character = player and player.Character
            local root = character and character:FindFirstChild("HumanoidRootPart")
            if root and snap.position and not changed then
                if (root.Position - snap.position).Magnitude > 40 then
                    changed = true
                end
            end
        end)
        return changed
    end

    -- Ждём начала телепорта указанное время. Работает и без task.wait
    -- (в некоторых экзекьюторах его нет) — тогда просто опрашиваем мгновенно.
    local function watchTeleport(seconds)
        local snap = teleportSnapshot()
        if teleportChanged(snap) then
            return true
        end
        local deadline = os.clock() + (seconds or 2)
        local yield = (type(task) == "table" and task.wait) or wait
        while os.clock() < deadline do
            local stepped = pcall(yield, 0.2)
            if teleportChanged(snap) then
                return true
            end
            if not stepped then
                break
            end
        end
        return teleportChanged(snap)
    end

    function self.fireRemote(remote, args)
        if remote == nil then
            return false, "нет ремута"
        end
        local data = args or {}
        local ok, err = pcall(function()
            local className = remote.ClassName
            if className == "RemoteFunction" then
                remote:InvokeServer(table.unpack(data))
            else
                remote:FireServer(table.unpack(data))
            end
        end)
        return ok, err
    end

    -- Запомнить рабочий ремут в конфиг. Числа храним шаблоном {players},
    -- чтобы при следующей отправке тип остался числом, а строка — строкой.
    function self.rememberStart(name, args, people)
        local spec = Config.places.startRemote or {}
        spec.enabled = true
        spec.name = name
        spec.mode = args[1]
        spec.players = (type(args[2]) == "number" and args[2]) or people or 1
        local names = {}
        for _, piece in ipairs(args) do
            if type(piece) == "number" then
                names[#names + 1] = "{players}"
            else
                names[#names + 1] = tostring(piece)
            end
        end
        spec.args = names
        Config.places.startRemote = spec
        Util.log("рабочий ремут: %s (%s)", tostring(name), table.concat(names, ", "))
        return name .. " (" .. table.concat(names, ", ") .. ")"
    end

    -- Перебрать ремуты + варианты аргументов и найти тот, после которого
    -- начинается телепорт. Результат сохраняется в конфиг.
    function self.autoFindStart(progress, opts)
        local remotes = self.findStartRemotes()
        if #remotes == 0 and (opts and opts.broad == false) then
            return false, "ремутов старта не найдено"
        end
        local spec = Config.places.startRemote or {}
        local modeValue = spec.mode or Config.places.modeName or "Normal"
        local people = spec.players or 1

        -- Варианты аргументов: разные игры ждут разное.
        local variants = {
            { modeValue, people },
            { modeValue, people, 1 },
            { modeValue },
            { people },
            { modeValue, people, 1, 1 },
            { lower(modeValue), people },
            {},
        }

        local total = #remotes * #variants
        local tried = 0
        Util.log("автопоиск ремута: кандидатов %d, вариантов аргументов %d", #remotes, #variants)
        for _, remote in ipairs(remotes) do
            for _, args in ipairs(variants) do
                tried = tried + 1
                if progress then
                    pcall(progress, tried, total, remote.name)
                end
                local snap = teleportSnapshot()
                local ok, err = self.fireRemote(remote.object, args)
                local immediate = teleportChanged(snap)
                Util.log("  %s(%s) -> %s immediate=%s", tostring(remote.name), tostring(#args),
                    tostring(ok) .. " " .. tostring(err), tostring(immediate))
                if immediate then
                    return true, self.rememberStart(remote.name, args, people)
                end
                if ok then
                    local started = watchTeleport(1.5)
                    if started then
                        return true, self.rememberStart(remote.name, args, people)
                    end
                end
            end
        end
        -- Второй проход: имя старта может быть совсем другим (TDS его не
        -- афиширует). Тогда перебираем все ремуты, кроме покупок, но только с
        -- самыми вероятными аргументами — чтобы не тянуть минуты.
        if not opts or opts.broad ~= false then
            local all = self.findStartRemotes({ all = true })
            local quick = {
                { modeValue, people },
                { modeValue },
                { lower(modeValue), people },
            }
            local capped = 0
            for _, remote in ipairs(all) do
                local already = false
                for _, known in ipairs(remotes) do
                    if known.object == remote.object then
                        already = true
                    end
                end
                if not already and capped < 15 then
                    capped = capped + 1
                    for _, args in ipairs(quick) do
                        tried = tried + 1
                        if progress then
                            pcall(progress, tried, math.max(total, tried), remote.name)
                        end
                        local snap = teleportSnapshot()
                        local ok = self.fireRemote(remote.object, args)
                        if ok and (teleportChanged(snap) or watchTeleport(1.2)) then
                            return true, self.rememberStart(remote.name, args, people)
                        end
                    end
                end
            end
        end
        return false, string.format("проверил %d вариантов — телепорт не начался", tried)
    end

    --------------------------------------------------------------------------
    -- Прямой телепорт на место игры (если сервер не хочет запускать матч)
    --------------------------------------------------------------------------
    function self.teleportToGame()
        local gameApi = api()
        if not gameApi then
            return false, "нет доступа к игре"
        end
        local target = Config.places.gamePlaceIds and Config.places.gamePlaceIds[1]
        if not target or target == 0 then
            target = 3260590327
        end
        local current = gameApi.placeId()
        if current == target then
            return false, "уже в матче"
        end
        local ok, err = pcall(function()
            local services = gameApi.services()
            local teleportService = services.teleportService
                or game:GetService("TeleportService")
            teleportService:Teleport(target, gameApi.localPlayer())
        end)
        if ok then
            Util.log("телепорт на место %s", tostring(target))
            return true
        end
        return false, "телепорт не удался: " .. tostring(err)
    end

    --------------------------------------------------------------------------
    -- Полный вход в игру: режим -> Play, в матче -> Ready
    --------------------------------------------------------------------------
    -- Возвращает: true/false, текстовое пояснение для уведомления.
    function self.enterGame(options)
        options = options or {}
        -- Порядок именно такой: если на экране есть «Play» — мы в лобби,
        -- независимо от того, что думает detect() (в TDS место одно и то же).
        self.invalidateButtons()

        local spec = Config.places.startRemote or {}
        local remoteFirst = spec.enabled ~= false and spec.beforeButtons ~= false
        local remoteTried = false

        -- 0) Ремуты старта — до кнопок (TDS открывает матч именно ими).
        -- Отправка ремута сама по себе не ошибка, поэтому проверяем, начался
        -- ли телепорт: если нет — идём дальше по кнопкам, а не стоим на месте.
        if remoteFirst then
            local snap = teleportSnapshot()
            local sent, why = self.startViaRemote()
            remoteTried = true
            if sent then
                if options.verifyRemote == false or teleportChanged(snap) then
                    return true, why
                end
                if watchTeleport(1.2) then
                    return true, why
                end
                Util.log("ремут отправлен, но телепорт не начался — пробую кнопки")
            else
                Util.log("ремут старта не сработал: %s", tostring(why))
            end
        end

        -- 1) Режим (Normal по умолчанию) — до нажатия Play.
        if options.selectMode ~= false then
            local mode, modeEntry = self.findModeButton()
            if mode then
                buttonPressed(mode)
                Util.log("выбрал режим: %s", tostring(modeEntry and modeEntry.text or ""))
                self.invalidateButtons()
            end
        end

        -- 2) Play.
        local play, playEntry = self.findPlayButton()
        if play then
            buttonPressed(play)
            Util.log("нажал «Play»: %s", tostring(playEntry and playEntry.text or ""))
            self.invalidateButtons()
            return true, "Нажал «Play»"
        end

        -- 3) Если ремут не пробовали — пробуем сейчас.
        if not remoteTried then
            local sent, why = self.startViaRemote()
            if sent then
                return true, why
            end
        end

        -- 4) Кнопки Play нет — возможно, мы уже в матче и нужен «Готов».
        local ready, readyEntry = self.findReadyButton()
        if ready and options.pressReady ~= false then
            buttonPressed(ready)
            Util.log("нажал «готов»: %s", tostring(readyEntry and readyEntry.text or ""))
            self.invalidateButtons()
            return true, "Нажал «готов»"
        end

        -- 5) Ничего не нашли — прямой телепорт на место игры.
        if options.allowTeleport ~= false then
            local ok, reason = self.teleportToGame()
            if ok then
                return true, "Телепорт на место игры"
            end
            return false, reason
        end
        return false, "ни ремут, ни кнопка «Play» не найдены"
    end

    -- Что видно игроку: пригодится в диагностике.
    function self.describeButtons(limit)
        local lines = {}
        for index, entry in ipairs(self.listButtons()) do
            if index > (limit or 12) then
                break
            end
            lines[#lines + 1] = string.format("%s -> «%s»", entry.name, entry.text)
        end
        return lines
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
        -- После успешного нажатия не спамим (в том числе когда жмут кнопку
        -- несколько раз подряд): даём игре 4 секунды на реакцию.
        -- Важно: после Play матч может так и не начаться (в TDS клик по Play
        -- не всегда открывает матч), поэтому блокировка короткая и, если
        -- телепорта нет, следующий заход снова пробует ремут.
        if self.lastSuccess and now - self.lastSuccess < 2 then
            return true, self.lastReason or "уже нажал"
        end
        self.lastAttempt = now
        self.attempts = self.attempts + 1
        local lobby = rawget(env, "lobby")
        if not lobby then
            return false, "нет модуля лобби"
        end
        -- force = нажали кнопку руками: разрешаем прямой телепорт,
        -- авто-режим телепортом не пользуется (чтобы не дёргать игрока).
        local ok, reason = lobby.enterGame({
            selectMode = true,
            pressReady = true,
            allowTeleport = force and true or false,
        })
        if ok then
            self.lastSuccess = now
            self.lastReason = reason
            return true, reason
        end
        return false, reason or "кнопка не найдена"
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
--
-- Раскладка намеренно «ручная»: позиции и высоты задаются явно, без
-- AutomaticSize. В игре AutomaticSize на nested-фреймах ведёт себя непредсказуемо
-- (карточки схлопывались в ноль), а фиксированные размеры работают всегда.
local Widgets = {}

Widgets.new = function(env)
    env = env or {}
    local Util = env.util
    local theme = env.theme

    local self = { util = Util, theme = theme }

    function self.create(className, props, children)
        local ok, object = pcall(Instance.new, className)
        if not ok or not object then
            Util.warn("не удалось создать %s: %s", tostring(className), tostring(object))
            return nil
        end
        for key, value in pairs(props or {}) do
            if key ~= "Parent" then
                local applied, why = pcall(function()
                    object[key] = value
                end)
                if not applied then
                    Util.warn("свойство %s=%s не применилось к %s: %s",
                        tostring(key), tostring(value), tostring(className), tostring(why))
                end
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

    -- Безопасная установка свойства Instance (в Roblox нельзя писать в объекты
    -- произвольные поля, поэтому всё идёт только через настоящие свойства).
    function self.set(instance, props)
        if not instance then
            return nil
        end
        for key, value in pairs(props or {}) do
            local applied, why = pcall(function()
                instance[key] = value
            end)
            if not applied then
                Util.warn("свойство %s не применилось: %s", tostring(key), tostring(why))
            end
        end
        return instance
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
            Size = UDim2.new(0, 100, 0, 16),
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

    -- Многострочная подсказка: высота считается по количеству строк, чтобы текст
    -- никогда не наезжал на соседние элементы (в Roblox TextLabel не растягивается сам).
    function self.wrappedHeight(text, size, width)
        local font = theme.font or Enum.Font.Gotham
        local ok, bounds = pcall(function()
            return game:GetService("TextService"):GetTextSize(tostring(text or ""), size or 11, font,
                Vector2.new(math.max(40, width or 300), 10000))
        end)
        if ok and type(bounds) == "Vector2" then
            return math.ceil(bounds.Y) + 6
        end
        -- Фолбэк без TextService: приблизительно 0.52 * размер шрифта на символ.
        local perLine = math.max(8, math.floor((width or 300) / ((size or 11) * 0.52)))
        local lines = 1
        for paragraph in (tostring(text or "") .. "\n"):gmatch("(.-)\n") do
            lines = lines + math.max(1, math.ceil(#paragraph / perLine)) - 1
        end
        return math.ceil(lines * (size or 11) * 1.25) + 6
    end

    function self.hint(parent, text, props)
        local options = {
            Size = UDim2.new(1, -24, 0, 30),
            TextSize = 11,
            TextColor3 = theme.muted,
            TextWrapped = true,
            TextYAlignment = Enum.TextYAlignment.Top,
            Parent = parent,
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        local width = 300
        if options.Size and options.Size.X then
            local parentWidth = 320
            local rawParent = rawget(parent, "Size")
            if rawParent and type(rawParent) == "userdata" then
                parentWidth = rawParent.X.Offset + rawParent.X.Scale * 320
            end
            width = options.Size.X.Offset + options.Size.X.Scale * parentWidth
        end
        options.Size = UDim2.new(options.Size.X.Scale, options.Size.X.Offset, 0,
            self.wrappedHeight(text, options.TextSize, width))
        local label = self.label(parent, text, options)
        return label
    end

    --------------------------------------------------------------------------
    -- Иконки валют
    --
    -- Roblox не умеет рисовать emoji: вместо 🪙/💎/⭐ показывается квадрат.
    -- Поэтому иконки нарисованы из простых фигур (ImageLabel с rbxassetid тоже
    -- требует загрузки ассета — а фигуры видны всегда и не зависят от сети).
    -- kind: "coin" | "gem" | "star" | "ticket"
    --------------------------------------------------------------------------
    function self.icon(parent, kind, props)
        local size = (props and props.Size) or UDim2.new(0, 16, 0, 16)
        local position = (props and props.Position) or UDim2.new(0, 0, 0, 0)
        local holder = self.frame(parent, {
            BackgroundTransparency = 1,
            Size = size,
            Position = position,
        })
        local function part(className, partProps)
            return self.create(className, partProps)
        end
        if kind == "coin" then
            local disc = part("Frame", {
                BackgroundColor3 = theme.yellow,
                Size = UDim2.new(1, 0, 1, 0),
                Parent = holder,
            })
            self.corner(disc, UDim.new(1, 0))
            self.stroke(disc, Color3.fromRGB(150, 110, 20), 1)
            -- Внутренняя «монетка» меньшего диаметра.
            local inner = part("Frame", {
                BackgroundTransparency = 1,
                Size = UDim2.new(0.55, 0, 0.55, 0),
                Position = UDim2.new(0.225, 0, 0.225, 0),
                Parent = holder,
            })
            self.corner(inner, UDim.new(1, 0))
            self.stroke(inner, Color3.fromRGB(150, 110, 20), 1)
        elseif kind == "gem" then
            -- Ромб: квадрат, повёрнутый на 45°.
            local diamond = part("Frame", {
                BackgroundColor3 = theme.blue,
                Size = UDim2.new(0.72, 0, 0.72, 0),
                Position = UDim2.new(0.14, 0, 0.14, 0),
                Parent = holder,
            })
            self.corner(diamond, UDim.new(0, 1))
            self.stroke(diamond, Color3.fromRGB(30, 90, 170), 1)
            pcall(function()
                diamond.Rotation = 45
            end)
            local shine = part("Frame", {
                BackgroundColor3 = Color3.fromRGB(255, 255, 255),
                BackgroundTransparency = 0.45,
                Size = UDim2.new(0.22, 0, 0.22, 0),
                Position = UDim2.new(0.3, 0, 0.26, 0),
                Parent = holder,
            })
            self.corner(shine, UDim.new(1, 0))
        elseif kind == "star" then
            -- Пятиконечная звезда: две наклонённые полосы крест-накрест + верх.
            local bar = part("Frame", {
                BackgroundColor3 = theme.green,
                Size = UDim2.new(0.86, 0, 0.26, 0),
                Position = UDim2.new(0.07, 0, 0.3, 0),
                Parent = holder,
            })
            self.corner(bar, UDim.new(1, 0))
            local bar2 = part("Frame", {
                BackgroundColor3 = theme.green,
                Size = UDim2.new(0.86, 0, 0.26, 0),
                Position = UDim2.new(0.07, 0, 0.45, 0),
                Parent = holder,
            })
            self.corner(bar2, UDim.new(1, 0))
            local top = part("Frame", {
                BackgroundColor3 = theme.green,
                Size = UDim2.new(0.3, 0, 0.5, 0),
                Position = UDim2.new(0.35, 0, 0.06, 0),
                Parent = holder,
            })
            self.corner(top, UDim.new(0, 3))
        elseif kind == "ticket" then
            local body = part("Frame", {
                BackgroundColor3 = theme.green,
                Size = UDim2.new(1, 0, 0.72, 0),
                Position = UDim2.new(0, 0, 0.14, 0),
                Parent = holder,
            })
            self.corner(body, UDim.new(0, 3))
            -- «Корешок» билета.
            local stub = part("Frame", {
                BackgroundColor3 = theme.panel,
                Size = UDim2.new(0, 2, 0.72, 0),
                Position = UDim2.new(0.62, 0, 0.14, 0),
                Parent = holder,
            })
            self.corner(stub, UDim.new(1, 0))
        end
        return holder
    end

    function self.button(parent, text, props)
        local options = {
            Size = UDim2.new(0, 100, 0, 30),
            BackgroundColor3 = theme.panelAlt,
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
            self.corner(button, theme.radiusSmall)
            local baseColor = button.BackgroundColor3
            local function lighten(amount)
                return Color3.fromRGB(
                    math.min(255, math.floor(baseColor.R * 255 + amount)),
                    math.min(255, math.floor(baseColor.G * 255 + amount)),
                    math.min(255, math.floor(baseColor.B * 255 + amount))
                )
            end
            button.MouseEnter:Connect(function()
                pcall(function()
                    button.BackgroundColor3 = lighten(22)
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

    -- Скролл-контейнер. Высоту полотна (CanvasSize) задаёт вызывающий код.
    function self.scroll(parent, props)
        local options = {
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ScrollBarThickness = 4,
            CanvasSize = UDim2.new(0, 0, 0, 0),
            ScrollingDirection = Enum.ScrollingDirection.Y,
            Parent = parent,
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        local frame = self.create("ScrollingFrame", options)
        return frame
    end

    -- Карточка фиксированной высоты (элементы внутри позиционируются вручную).
    function self.card(parent, props)
        local options = {
            BackgroundColor3 = theme.card,
            Size = UDim2.new(1, 0, 0, 0),
            BorderSizePixel = 0,
            Parent = parent,
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        local card = self.create("Frame", options)
        self.corner(card, theme.radius)
        return card
    end

    function self.divider(parent, props)
        local options = {
            BackgroundColor3 = theme.stroke,
            BackgroundTransparency = 0.4,
            Size = UDim2.new(1, 0, 0, 1),
            BorderSizePixel = 0,
            Parent = parent,
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        return self.create("Frame", options)
    end

    function self.vlist(parent, padding)
        return self.create("UIListLayout", {
            Padding = UDim.new(0, padding or 6),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = parent,
        })
    end

    -- Заголовок карточки с иконкой-слешем слева.
    function self.cardTitle(card, text, color)
        return self.label(card, text, {
            Size = UDim2.new(1, -24, 0, 14),
            Position = UDim2.new(0, 12, 0, 8),
            TextColor3 = color or theme.muted,
            TextSize = 10,
            Font = theme.fontBold,
        })
    end

    function self.toggle(parent, labelText, initial, onChange)
        local row = self.frame(parent, {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(1, 0, 0, 38),
        })
        self.corner(row, theme.radiusSmall)
        self.label(row, labelText, {
            Size = UDim2.new(1, -74, 1, 0),
            Position = UDim2.new(0, 12, 0, 0),
            TextSize = 12,
            TextWrapped = true,
            TextYAlignment = Enum.TextYAlignment.Center,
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
        local control = {
            frame = row,
            click = click,
            getValue = function()
                return state
            end,
            setValue = function(value)
                state = value and true or false
                paint()
            end,
        }
        return control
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
        local bar = {
            track = track,
            fill = fill,
            setPercent = function(value, fillColor)
                pcall(function()
                    fill.Size = UDim2.new(Util.clamp(value or 0, 0, 100) / 100, 0, 1, 0)
                    if fillColor then
                        fill.BackgroundColor3 = fillColor
                    end
                end)
            end,
            setSize = function(size, position)
                self.set(track, { Size = size, Position = position })
            end,
        }
        return bar
    end

    -- Строка «подпись — значение» фиксированной высоты.
    function self.statRow(parent, title, props)
        local options = {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 18),
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        local row = self.frame(parent, options)
        local shift = 0
        if options.icon then
            self.icon(row, options.icon, {
                Size = UDim2.new(0, 12, 0, 12),
                Position = UDim2.new(0, 0, 0.5, -6),
            })
            shift = 18
        end
        self.label(row, title, {
            Size = UDim2.new(0.58, -shift, 1, 0),
            Position = UDim2.new(0, shift, 0, 0),
            TextColor3 = theme.muted,
            TextSize = 12,
        })
        local value = self.label(row, "—", {
            Size = UDim2.new(0.42, -2, 1, 0),
            Position = UDim2.new(0.58, 0, 0, 0),
            TextColor3 = theme.text,
            TextXAlignment = Enum.TextXAlignment.Right,
            TextSize = 12,
            Font = theme.fontBold,
        })
        return {
            frame = row,
            value = value,
            setValue = function(text, color)
                pcall(function()
                    value.Text = text or "—"
                    value.TextColor3 = color or theme.text
                end)
            end,
        }
    end

    function self.chip(parent, text, color)
        local chip = self.create("TextLabel", {
            BackgroundColor3 = color or theme.panelAlt,
            Font = theme.fontBold,
            TextSize = 10,
            TextColor3 = theme.text,
            Text = text or "",
            BorderSizePixel = 0,
            Parent = parent,
        })
        self.corner(chip, UDim.new(1, 0))
        return {
            frame = chip,
            setColor = function(newColor)
                pcall(function()
                    chip.BackgroundColor3 = newColor
                end)
            end,
            setText = function(text)
                pcall(function()
                    chip.Text = text
                end)
            end,
        }
    end

    -- Поле ввода с подписью сверху; height = высота под подпись + поле.
    function self.field(parent, caption, placeholder, value)
        local holder = self.frame(parent, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 44),
        })
        self.label(holder, caption, {
            Size = UDim2.new(1, 0, 0, 14),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        local box = self.textBox(holder, placeholder, {
            Size = UDim2.new(1, 0, 0, 28),
            Position = UDim2.new(0, 0, 0, 15),
            Text = value or "",
        })
        return box, holder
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

    local function panelDraggable(panel)
        local dragging = false
        local startPos = nil
        local pressPos = nil
        panel.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                pressPos = input.Position
                startPos = panel.Position
            end
        end)
        panel.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)
        local api = env.api
        local services = api and api.services()
        local inputService = services and services.userInput
        if inputService then
            pcall(function()
                inputService.InputChanged:Connect(function(input)
                    if not dragging or not pressPos then
                        return
                    end
                    if input.UserInputType ~= Enum.UserInputType.MouseMovement
                        and input.UserInputType ~= Enum.UserInputType.Touch then
                        return
                    end
                    local delta = input.Position - pressPos
                    panel.Position = UDim2.new(
                        startPos.X.Scale, startPos.X.Offset + delta.X,
                        startPos.Y.Scale, startPos.Y.Offset + delta.Y
                    )
                end)
            end)
        end
    end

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
            Size = UDim2.new(0, 216, 0, 168),
            Position = UDim2.new(0, 16, 0, 16),
        })
        widgets.corner(panel, theme.radius)
        self.panel = panel
        self.root = panel
        widgets.stroke(panel, theme.stroke, 1)
        panelDraggable(panel)

        local titleRow = widgets.label(panel, "TDS HUB", {
            Size = UDim2.new(0, 100, 0, 18),
            Position = UDim2.new(0, 10, 0, 6),
            TextColor3 = theme.accent,
            Font = theme.fontBold,
            TextSize = 12,
        })
        local status = widgets.label(panel, "—", {
            Size = UDim2.new(0, 96, 0, 18),
            Position = UDim2.new(1, -106, 0, 6),
            TextXAlignment = Enum.TextXAlignment.Right,
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        self.labels.status = status

        local function moneyRow(y, iconKind, color, initial)
            widgets.icon(panel, iconKind, {
                Size = UDim2.new(0, 13, 0, 13),
                Position = UDim2.new(0, 10, 0, y + 4),
            })
            return widgets.label(panel, initial, {
                Size = UDim2.new(1, -34, 0, 20),
                Position = UDim2.new(0, 26, 0, y),
                TextSize = 13,
                Font = theme.fontBold,
            })
        end

        self.labels.coins = moneyRow(24, "coin", theme.yellow, "—")
        self.labels.gems = moneyRow(44, "gem", theme.blue, "—")
        self.labels.tickets = moneyRow(64, "ticket", theme.green, "—")
        self.labels.ticketsRow = self.labels.tickets.Parent

        self.labels.source = widgets.label(panel, "источник: —", {
            Size = UDim2.new(1, -20, 0, 14),
            Position = UDim2.new(0, 10, 0, 86),
            TextColor3 = theme.muted,
            TextSize = 9,
        })
        self.labels.game = widgets.label(panel, "матч: —", {
            Size = UDim2.new(1, -20, 0, 14),
            Position = UDim2.new(0, 10, 0, 100),
            TextColor3 = theme.muted,
            TextSize = 9,
        })
        self.labels.order = widgets.label(panel, "заказ: не принят", {
            Size = UDim2.new(1, -20, 0, 14),
            Position = UDim2.new(0, 10, 0, 114),
            TextColor3 = theme.muted,
            TextSize = 9,
        })

        self.progress = widgets.progress(panel, 0, theme.accent)
        self.progress.setSize(UDim2.new(1, -20, 0, 6), UDim2.new(0, 10, 0, 130))

        local openButton = widgets.button(panel, "Открыть меню  [RShift]", {
            BackgroundColor3 = theme.accent,
            Size = UDim2.new(1, -20, 0, 22),
            Position = UDim2.new(0, 10, 0, 140),
            TextSize = 10,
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
        if not self.gui or not state then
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
-- переключатели и кнопки. Все высоты заданы явно — карточки не схлопываются.
local FarmTab = {}

FarmTab.new = function(env)
    env = env or {}
    local theme = env.theme
    local widgets = env.widgets
    local Util = env.util

    local self = { refs = {} }

    local function moneyBlock(parent, x, width, iconKind, color, caption)
        local holder = widgets.frame(parent, {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(width, -6, 1, 0),
            Position = UDim2.new(x, 0, 0, 0),
        })
        widgets.corner(holder, theme.radiusSmall)
        widgets.icon(holder, iconKind, {
            Size = UDim2.new(0, 16, 0, 16),
            Position = UDim2.new(0, 11, 0, 9),
        })
        local value = widgets.label(holder, "—", {
            Size = UDim2.new(1, -36, 0, 22),
            Position = UDim2.new(0, 32, 0, 6),
            TextSize = 16,
            Font = theme.fontBold,
        })
        local cap = widgets.label(holder, caption, {
            Size = UDim2.new(1, -36, 0, 14),
            Position = UDim2.new(0, 32, 0, 27),
            TextColor3 = theme.muted,
            TextSize = 9,
        })
        return value, cap
    end

    function self.build(parent, ctx)
        self.ctx = ctx
        local scroll = widgets.scroll(parent, {
            Size = UDim2.new(1, 0, 1, 0),
        })
        self.refs.scroll = scroll

        -- БАЛАНС ---------------------------------------------------------------
        local balanceCard = widgets.card(scroll, {
            Size = UDim2.new(1, 0, 0, 190),
            Position = UDim2.new(0, 0, 0, 0),
        })
        widgets.cardTitle(balanceCard, "БАЛАНС")
        self.refs.balanceChip = widgets.chip(balanceCard, "—", theme.panelAlt)
        widgets.set(self.refs.balanceChip.frame, {
            Size = UDim2.new(0, 84, 0, 18),
            Position = UDim2.new(1, -96, 0, 7),
            TextXAlignment = Enum.TextXAlignment.Center,
        })

        local moneyRow = widgets.frame(balanceCard, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, -24, 0, 44),
            Position = UDim2.new(0, 12, 0, 30),
        })
        self.refs.coins, self.refs.coinsCap = moneyBlock(moneyRow, 0, 0.5, "coin", theme.yellow, "монеты")
        self.refs.gems, self.refs.gemsCap = moneyBlock(moneyRow, 0.5, 0.5, "gem", theme.blue, "гемы")

        self.refs.ticketsRow = widgets.frame(balanceCard, {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(1, -24, 0, 42),
            Position = UDim2.new(0, 12, 0, 80),
        })
        widgets.corner(self.refs.ticketsRow, theme.radiusSmall)
        widgets.icon(self.refs.ticketsRow, "ticket", {
            Size = UDim2.new(0, 16, 0, 16),
            Position = UDim2.new(0, 11, 0, 8),
        })
        self.refs.ticketsValue = widgets.label(self.refs.ticketsRow, "—", {
            Size = UDim2.new(1, -36, 0, 22),
            Position = UDim2.new(0, 32, 0, 4),
            TextSize = 16,
            Font = theme.fontBold,
        })
        self.refs.ticketsCap = widgets.label(self.refs.ticketsRow, "тикеты", {
            Size = UDim2.new(1, -36, 0, 14),
            Position = UDim2.new(0, 32, 0, 25),
            TextColor3 = theme.muted,
            TextSize = 9,
        })

        local sourceLabel = widgets.label(balanceCard, "источник: —", {
            Size = UDim2.new(1, -24, 0, 14),
            Position = UDim2.new(0, 12, 0, 128),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        self.refs.source = sourceLabel

        local refresh = widgets.button(balanceCard, "Обновить баланс", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(1, -24, 0, 26),
            Position = UDim2.new(0, 12, 0, 148),
            TextSize = 11,
        })
        refresh.MouseButton1Click:Connect(function()
            ctx.refreshNow()
            ctx.notify("Баланс запрошен заново", "info")
        end)

        -- ФАРМ ----------------------------------------------------------------
        local farmCard = widgets.card(scroll, {
            Size = UDim2.new(1, 0, 0, 194),
            Position = UDim2.new(0, 0, 0, 200),
        })
        widgets.cardTitle(farmCard, "ФАРМ")
        self.refs.lastCoins = widgets.statRow(farmCard, "Монет за последнюю игру", {
            icon = "coin",
            Position = UDim2.new(0, 12, 0, 30),
            Size = UDim2.new(1, -24, 0, 18),
        })
        self.refs.lastGems = widgets.statRow(farmCard, "Гемов за последнюю игру", {
            icon = "gem",
            Position = UDim2.new(0, 12, 0, 52),
            Size = UDim2.new(1, -24, 0, 18),
        })
        self.refs.duration = widgets.statRow(farmCard, "Длительность игры", {
            Position = UDim2.new(0, 12, 0, 74),
            Size = UDim2.new(1, -24, 0, 18),
        })
        self.refs.coinsPerHour = widgets.statRow(farmCard, "Монет в час", {
            Position = UDim2.new(0, 12, 0, 96),
            Size = UDim2.new(1, -24, 0, 18),
        })
        self.refs.gemsPerHour = widgets.statRow(farmCard, "Гемов в час", {
            Position = UDim2.new(0, 12, 0, 118),
            Size = UDim2.new(1, -24, 0, 18),
        })
        self.refs.games = widgets.statRow(farmCard, "Игр за сессию", {
            icon = "star",
            Position = UDim2.new(0, 12, 0, 140),
            Size = UDim2.new(1, -24, 0, 18),
        })
        self.refs.session = widgets.statRow(farmCard, "Всего за сессию", {
            icon = "star",
            Position = UDim2.new(0, 12, 0, 162),
            Size = UDim2.new(1, -24, 0, 18),
        })

        -- НАСТРОЙКИ ФАРМА ------------------------------------------------------
        local optionsCard = widgets.card(scroll, {
            Size = UDim2.new(1, 0, 0, 222),
            Position = UDim2.new(0, 0, 0, 404),
        })
        widgets.cardTitle(optionsCard, "НАСТРОЙКИ ФАРМА")

        self.refs.ticketsControl = widgets.toggle(optionsCard, "Использовать тикеты", ctx.config.ui.useTickets, function(value)
            ctx.config.ui.useTickets = value
            ctx.saveConfig()
            if not value then
                ctx.state.ticketsKnown = false
            end
            ctx.refreshNow()
            ctx.notify("Тикеты: " .. (value and "учитываются" or "не используются"), "warn")
        end)
        widgets.set(self.refs.ticketsControl.frame, {
            Position = UDim2.new(0, 12, 0, 28),
            Size = UDim2.new(1, -24, 0, 34),
        })

        self.refs.autoPlayControl = widgets.toggle(optionsCard, "Авто-вход в матч из лобби", ctx.config.autoplay.enabled, function(value)
            ctx.config.autoplay.enabled = value
            ctx.saveConfig()
        end)
        widgets.set(self.refs.autoPlayControl.frame, {
            Position = UDim2.new(0, 12, 0, 66),
            Size = UDim2.new(1, -24, 0, 34),
        })

        self.refs.autoAcceptControl = widgets.toggle(optionsCard, "Авто-принятие заказа", ctx.config.autoplay.autoAcceptOrders, function(value)
            ctx.config.autoplay.autoAcceptOrders = value
            ctx.saveConfig()
        end)
        widgets.set(self.refs.autoAcceptControl.frame, {
            Position = UDim2.new(0, 12, 0, 104),
            Size = UDim2.new(1, -24, 0, 34),
        })

        local playNow = widgets.button(optionsCard, "Играть сейчас", {
            BackgroundColor3 = theme.accent,
            Size = UDim2.new(0.5, -18, 0, 30),
            Position = UDim2.new(0, 12, 0, 146),
            TextSize = 11,
        })
        playNow.MouseButton1Click:Connect(function()
            local ok, reason = ctx.autoplay.tryPlay(true)
            if ok then
                ctx.notify("Отправляю в матч…", "success")
            else
                ctx.notify("Не получилось: " .. tostring(reason), "error")
            end
        end)

        local hideButton = widgets.button(optionsCard, "Свернуть в кнопку", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0.5, -18, 0, 30),
            Position = UDim2.new(0.5, 6, 0, 146),
            TextSize = 11,
        })
        hideButton.MouseButton1Click:Connect(function()
            if ctx.minimizeWindow then
                ctx.minimizeWindow()
            end
        end)

        widgets.label(optionsCard, "Тикеты — отдельная валюта TDS. Пока переключатель включён, хаб их читает и показывает; выключи, чтобы не тратить запросы к игре.", {
            Size = UDim2.new(1, -24, 0, 26),
            Position = UDim2.new(0, 12, 0, 184),
            TextWrapped = true,
            TextColor3 = theme.muted,
            TextSize = 9,
        })

        scroll.CanvasSize = UDim2.new(0, 0, 0, 636)
        return scroll
    end

    function self.update(state, tracker)
        if not state or not self.ctx then
            return
        end
        local refs = self.refs
        if not refs.coins then
            return
        end
        local snap = state.snapshot and state:snapshot() or state
        refs.coins.Text = snap.coinsKnown and Util.groupNumber(snap.coins) or "—"
        refs.gems.Text = snap.gemsKnown and Util.groupNumber(snap.gems) or "—"
        refs.coinsCap.Text = "монеты · " .. (snap.coinsKnown and Util.shortNumber(snap.coins) or "?")
        refs.gemsCap.Text = "гемы · " .. (snap.gemsKnown and Util.shortNumber(snap.gems) or "?")

        local useTickets = self.ctx and self.ctx.config.ui.useTickets
        refs.ticketsRow.Visible = useTickets == true
        refs.ticketsValue.Text = snap.ticketsKnown and Util.groupNumber(snap.tickets) or "—"
        refs.ticketsCap.Text = snap.ticketsKnown
            and ("тикеты · " .. Util.shortNumber(snap.tickets))
            or "тикеты · нет данных"

        refs.balanceChip.setText(snap.placeKind == "game" and "в матче"
            or (snap.placeKind == "lobby" and "в лобби" or "место ?"))
        refs.balanceChip.setColor(snap.placeKind == "game" and theme.greenDark
            or (snap.placeKind == "lobby" and Color3.fromRGB(90, 70, 20) or theme.panelAlt))
        refs.source.Text = "источник: " .. tostring(snap.currencySource or "—")

        local stats = tracker.stats()
        local last = stats.lastGame
        local coins = last and last.coins or (stats.inGame and stats.sessionCoins or 0)
        local gems = last and last.gems or (stats.inGame and stats.sessionGems or 0)
        local duration = stats.inGame and stats.elapsed or (last and last.duration or 0)
        refs.lastCoins.setValue(Util.shortNumber(coins), coins > 0 and theme.green or theme.text)
        refs.lastGems.setValue(Util.shortNumber(gems), gems > 0 and theme.green or theme.text)
        refs.duration.setValue(stats.inGame
            and (Util.formatDuration(duration) .. " · идёт")
            or Util.formatDuration(duration))
        refs.coinsPerHour.setValue(Util.shortNumber(stats.perHourCoins))
        refs.gemsPerHour.setValue(Util.shortNumber(stats.perHourGems))
        refs.games.setValue(tostring(stats.gamesTotal))
        refs.session.setValue(Util.shortNumber(stats.coinsTotal) .. " / " .. Util.shortNumber(stats.gemsTotal))
        if refs.ticketsControl and refs.ticketsControl.setValue then
            refs.ticketsControl.setValue(useTickets)
        end
    end

    return self
end

return FarmTab
end

MODULE_DEFS['ui.orders_ui'] = function(require)
-- Раздел «Заказы»: подразделы «Создать заказ» и «Активные заказы».
-- Все размеры явные: карточки не зависят от AutomaticSize.
local OrdersUI = {}

OrdersUI.new = function(env)
    env = env or {}
    local theme = env.theme
    local widgets = env.widgets
    local Util = env.util

    local self = { refs = {} }

    local CARD_HEIGHT = 214
    local CARD_GAP = 8

    -- Подраздел «Создать заказ» ---------------------------------------------------
    function self.buildCreate(parent, ctx)
        self.ctx = ctx
        local scroll = widgets.scroll(parent, {
            Size = UDim2.new(1, 0, 1, 0),
        })
        self.refs.createScroll = scroll

        local card = widgets.card(scroll, {
            Size = UDim2.new(1, 0, 0, 364),
            Position = UDim2.new(0, 0, 0, 0),
        })
        widgets.cardTitle(card, "НОВЫЙ ЗАКАЗ")

        local function caption(text, x, y, width)
            return widgets.label(card, text, {
                Size = UDim2.new(width or 1, width and -24 or -24, 0, 12),
                Position = UDim2.new(0, x, 0, y),
                TextColor3 = theme.muted,
                TextSize = 10,
            })
        end

        caption("Название заказа", 12, 28, 1)
        self.refs.name = widgets.textBox(card, "например: 10k монет за час", {
            Size = UDim2.new(1, -24, 0, 26),
            Position = UDim2.new(0, 12, 0, 42),
        })

        caption("Ник аккаунта", 12, 72, 1)
        self.refs.account = widgets.textBox(card, "ник игрока, для которого фармим", {
            Size = UDim2.new(1, -24, 0, 26),
            Position = UDim2.new(0, 12, 0, 86),
        })

        widgets.label(card, "Монет было до заказа", {
            Size = UDim2.new(0.5, -18, 0, 12),
            Position = UDim2.new(0, 12, 0, 116),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        widgets.label(card, "Монет нужно нафармить", {
            Size = UDim2.new(0.5, -18, 0, 12),
            Position = UDim2.new(0.5, 6, 0, 116),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        self.refs.coinsBefore = widgets.textBox(card, "0", {
            Size = UDim2.new(0.5, -18, 0, 26),
            Position = UDim2.new(0, 12, 0, 130),
        })
        self.refs.coinsGoal = widgets.textBox(card, "0", {
            Size = UDim2.new(0.5, -18, 0, 26),
            Position = UDim2.new(0.5, 6, 0, 130),
        })

        widgets.label(card, "Гемов было до заказа", {
            Size = UDim2.new(0.5, -18, 0, 12),
            Position = UDim2.new(0, 12, 0, 160),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        widgets.label(card, "Гемов нужно нафармить", {
            Size = UDim2.new(0.5, -18, 0, 12),
            Position = UDim2.new(0.5, 6, 0, 160),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        self.refs.gemsBefore = widgets.textBox(card, "0", {
            Size = UDim2.new(0.5, -18, 0, 26),
            Position = UDim2.new(0, 12, 0, 174),
        })
        self.refs.gemsGoal = widgets.textBox(card, "0", {
            Size = UDim2.new(0.5, -18, 0, 26),
            Position = UDim2.new(0.5, 6, 0, 174),
        })

        widgets.label(card, "Уровни: было до заказа", {
            Size = UDim2.new(0.5, -18, 0, 12),
            Position = UDim2.new(0, 12, 0, 204),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        widgets.label(card, "Уровней нужно нафармить", {
            Size = UDim2.new(0.5, -18, 0, 12),
            Position = UDim2.new(0.5, 6, 0, 204),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        self.refs.levelsBefore = widgets.textBox(card, "0", {
            Size = UDim2.new(0.5, -18, 0, 26),
            Position = UDim2.new(0, 12, 0, 218),
        })
        self.refs.levelsGoal = widgets.textBox(card, "0", {
            Size = UDim2.new(0.5, -18, 0, 26),
            Position = UDim2.new(0.5, 6, 0, 218),
        })

        -- Предпросмотр ---------------------------------------------------------
        local preview = widgets.frame(card, {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(1, -24, 0, 64),
            Position = UDim2.new(0, 12, 0, 250),
        })
        widgets.corner(preview, theme.radiusSmall)
        self.refs.previewStart = widgets.label(preview, "Было: —", {
            Size = UDim2.new(1, -16, 0, 16),
            Position = UDim2.new(0, 8, 0, 6),
            TextSize = 10,
        })
        self.refs.previewGoal = widgets.label(preview, "Нафармить: —", {
            Size = UDim2.new(1, -16, 0, 16),
            Position = UDim2.new(0, 8, 0, 22),
            TextSize = 10,
        })
        self.refs.previewAfter = widgets.label(preview, "После фарма: —", {
            Size = UDim2.new(1, -16, 0, 16),
            Position = UDim2.new(0, 8, 0, 38),
            TextSize = 10,
            TextColor3 = theme.green,
        })
        self.refs.previewWarning = widgets.label(preview, "", {
            Size = UDim2.new(1, -16, 0, 14),
            Position = UDim2.new(0, 8, 0, 52),
            TextSize = 9,
            TextColor3 = theme.yellow,
        })

        local fillButton = widgets.button(card, "Подставить текущий баланс", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0.5, -18, 0, 30),
            Position = UDim2.new(0, 12, 0, 322),
            TextSize = 10,
        })
        fillButton.MouseButton1Click:Connect(function()
            local snap = ctx.state.snapshot()
            self.refs.coinsBefore.Text = snap.coinsKnown and tostring(math.floor(snap.coins)) or "0"
            self.refs.gemsBefore.Text = snap.gemsKnown and tostring(math.floor(snap.gems)) or "0"
            if self.refs.account.Text == "" and snap.accountName and snap.accountName ~= "?" then
                self.refs.account.Text = snap.accountName
            end
            self.refreshPreview()
        end)

        local createButton = widgets.button(card, "Создать заказ", {
            BackgroundColor3 = theme.accent,
            Size = UDim2.new(0.5, -18, 0, 30),
            Position = UDim2.new(0.5, 6, 0, 322),
            TextSize = 11,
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

        local tipsCard = widgets.card(scroll, {
            Size = UDim2.new(1, 0, 0, 66),
            Position = UDim2.new(0, 0, 0, 372),
        })
        widgets.label(tipsCard, "«Было до заказа» — баланс аккаунта перед фармом, «нужно нафармить» — сколько сверху получить. После «Принять заказ» всё заработанное автоматически идёт в зачёт заказа, даже если играть матч за матчем без выхода в лобби.", {
            Size = UDim2.new(1, -24, 0, 54),
            Position = UDim2.new(0, 12, 0, 6),
            TextWrapped = true,
            TextSize = 10,
            TextColor3 = theme.muted,
        })

        scroll.CanvasSize = UDim2.new(0, 0, 0, 446)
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
            levelsBefore = numOf(self.refs.levelsBefore),
            levelsGoal = numOf(self.refs.levelsGoal),
        }
    end

    function self.resetForm()
        if not self.refs.name then
            return
        end
        self.refs.name.Text = ""
        self.refs.coinsGoal.Text = ""
        self.refs.gemsGoal.Text = ""
        self.refs.levelsGoal.Text = ""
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
        local levelsBefore = numOf(self.refs.levelsBefore)
        local levelsGoal = numOf(self.refs.levelsGoal)

        self.refs.previewStart.Text = string.format("Было: %s монет / %s гемов",
            Util.shortNumber(coinsBefore), Util.shortNumber(gemsBefore))
        self.refs.previewGoal.Text = string.format("Нафармить: %s монет / %s гемов",
            Util.shortNumber(coinsGoal), Util.shortNumber(gemsGoal))
        local suffix = ""
        if levelsGoal > 0 then
            suffix = string.format(" / %s ур.", Util.shortNumber(levelsBefore + levelsGoal))
        end
        self.refs.previewAfter.Text = string.format("После фарма: %s монет / %s гемов%s",
            Util.shortNumber(coinsBefore + coinsGoal), Util.shortNumber(gemsBefore + gemsGoal), suffix)

        local warnings = {}
        if coinsGoal <= 0 and gemsGoal <= 0 and levelsGoal <= 0 then
            warnings[#warnings + 1] = "Укажи цель: монеты, гемы или уровни."
        end
        if self.ctx then
            local snap = self.ctx.state:snapshot()
            if snap.coinsKnown and coinsBefore > 0 and snap.coins > coinsBefore + 1 then
                warnings[#warnings + 1] = "Текущий баланс больше «было» — вероятно, фарм уже идёт."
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

        self.refs.count = widgets.label(holder, "ЗАКАЗЫ · 0", {
            Size = UDim2.new(0.5, 0, 0, 26),
            Position = UDim2.new(0, 2, 0, 0),
            TextColor3 = theme.muted,
            TextSize = 10,
            Font = theme.fontBold,
        })

        local clearButton = widgets.button(holder, "Удалить завершённые", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0, 150, 0, 26),
            Position = UDim2.new(1, -150, 0, 0),
            TextSize = 10,
        })
        clearButton.MouseButton1Click:Connect(function()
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
            Size = UDim2.new(1, 0, 1, -32),
            Position = UDim2.new(0, 0, 0, 32),
        })
        self.refs.scroll = scroll
        self.render(ctx)
        return holder
    end

    function self.render(ctx)
        ctx = ctx or self.ctx
        if not ctx then
            return
        end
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
            local empty = widgets.card(scroll, {
                Size = UDim2.new(1, 0, 0, 56),
                Position = UDim2.new(0, 0, 0, 0),
            })
            widgets.label(empty, "Заказов пока нет.\nСоздай первый во вкладке «Создать заказ».", {
                Size = UDim2.new(1, -24, 1, 0),
                Position = UDim2.new(0, 12, 0, 0),
                TextWrapped = true,
                TextSize = 11,
                TextColor3 = theme.muted,
            })
            self.refs.count.Text = "ЗАКАЗЫ · 0"
            scroll.CanvasSize = UDim2.new(0, 0, 0, 60)
            return
        end

        local done, active = 0, 0
        for _, order in ipairs(orders) do
            if order.status == "done" then
                done = done + 1
            elseif order.status == "active" then
                active = active + 1
            end
        end
        self.refs.count.Text = string.format("ЗАКАЗЫ · %d (активных %d, готово %d)", #orders, active, done)

        for index, order in ipairs(orders) do
            self.renderCard(scroll, ctx, order, index)
        end
        local total = #orders * (CARD_HEIGHT + CARD_GAP)
        scroll.CanvasSize = UDim2.new(0, 0, 0, total)
    end

    function self.renderCard(scroll, ctx, order, index)
        local percent = ctx.orders.progress(order)
        local isDone = order.status == "done"
        local card = widgets.card(scroll, {
            BackgroundColor3 = isDone and Color3.fromRGB(22, 52, 34) or theme.card,
            Size = UDim2.new(1, 0, 0, CARD_HEIGHT),
            Position = UDim2.new(0, 0, 0, (index - 1) * (CARD_HEIGHT + CARD_GAP)),
        })

        -- Шапка
        widgets.label(card, Util.truncate(order.name, 26), {
            Size = UDim2.new(1, -110, 0, 18),
            Position = UDim2.new(0, 12, 0, 8),
            Font = theme.fontBold,
            TextSize = 13,
        })
        local statusChip = widgets.chip(card, self.statusText(order), self.statusColor(order))
        widgets.set(statusChip.frame, {
            Size = UDim2.new(0, 92, 0, 18),
            Position = UDim2.new(1, -104, 0, 8),
            TextXAlignment = Enum.TextXAlignment.Center,
        })

        widgets.label(card, order.account ~= "" and ("аккаунт: " .. order.account) or "аккаунт не указан", {
            Size = UDim2.new(1, -24, 0, 14),
            Position = UDim2.new(0, 12, 0, 28),
            TextSize = 10,
            TextColor3 = theme.muted,
        })

        local rows = {
            { key = "start", title = "Было до заказа", y = 46 },
            { key = "goal", title = "Нужно нафармить", y = 64 },
            { key = "earned", title = "Нафармлено", y = 82 },
            { key = "after", title = "Должно быть после фарма", y = 100 },
            { key = "left", title = "Осталось", y = 118 },
        }
        local rowRefs = {}
        for _, row in ipairs(rows) do
            rowRefs[row.key] = widgets.statRow(card, row.title, {
                Position = UDim2.new(0, 12, 0, row.y),
                Size = UDim2.new(1, -24, 0, 16),
            })
        end
        local function withLevels(coins, gems, levels)
            if (levels or 0) > 0 then
                return string.format("%s / %s / %s ур.",
                    Util.shortNumber(coins), Util.shortNumber(gems), Util.shortNumber(levels))
            end
            return string.format("%s / %s", Util.shortNumber(coins), Util.shortNumber(gems))
        end
        rowRefs.start.setValue(withLevels(order.coinsBefore, order.gemsBefore, order.levelsBefore))
        rowRefs.goal.setValue(withLevels(order.coinsGoal, order.gemsGoal, order.levelsGoal))
        rowRefs.earned.setValue(withLevels(order.coinsEarned, order.gemsEarned, order.levelsEarned),
            isDone and theme.green or theme.text)
        rowRefs.after.setValue(withLevels(order.coinsAfter, order.gemsAfter, order.levelsAfter))
        local remaining = ctx.orders.remaining(order)
        rowRefs.left.setValue(withLevels(remaining.coins, remaining.gems, remaining.levels), theme.yellow)
        widgets.set(rowRefs.left.frame, { Visible = not isDone })

        -- Прогресс
        local percentLabel = widgets.label(card, isDone and "выполнено" or string.format("%.0f%%", percent), {
            Size = UDim2.new(0, 90, 0, 14),
            Position = UDim2.new(1, -102, 0, 140),
            TextXAlignment = Enum.TextXAlignment.Right,
            TextSize = 10,
            TextColor3 = isDone and theme.green or theme.text,
            Font = theme.fontBold,
        })
        local bar = widgets.progress(card, percent, isDone and theme.green or theme.accent)
        bar.setSize(UDim2.new(1, -114, 0, 8), UDim2.new(0, 12, 0, 157))

        -- Кнопки
        local buttons = widgets.frame(card, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, -24, 0, 28),
            Position = UDim2.new(0, 12, 0, 176),
        })

        local function addButton(text, color, x, width, onClick)
            local button = widgets.button(buttons, text, {
                BackgroundColor3 = color,
                Size = UDim2.new(width, 0, 1, 0),
                Position = UDim2.new(x, 0, 0, 0),
                TextSize = 10,
            })
            button.MouseButton1Click:Connect(function()
                onClick()
                ctx.persistOrders()
                ctx.refreshAll()
            end)
            return button
        end

        if isDone then
            addButton("Удалить заказ", theme.panelAlt, 0, 1, function()
                ctx.orders.remove(order.id)
                ctx.notify("Заказ удалён", "info")
            end)
        elseif order.status == "active" then
            addButton("Отменить выполнение", Color3.fromRGB(110, 46, 52), 0, 1, function()
                local ok, err = ctx.orders.cancel(order.id)
                if ok then
                    ctx.notify("Выполнение отменено — новые монеты в заказ не идут", "warn")
                else
                    ctx.notify(tostring(err), "error")
                end
            end)
        else
            addButton("Принять заказ", theme.accent, 0, 0.5, function()
                local ok, err = ctx.orders.accept(order.id)
                if ok then
                    ctx.notify("Заказ принят — заработок идёт в зачёт", "success")
                else
                    ctx.notify(tostring(err), "error")
                end
            end)
            addButton("Удалить заказ", theme.panelAlt, 0.5, 0.5, function()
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
            return Color3.fromRGB(26, 92, 48)
        elseif order.status == "active" then
            return theme.accentDark
        end
        return theme.panelAlt
    end

    return self
end

return OrdersUI
end

MODULE_DEFS['ui.settings_ui'] = function(require)
-- Раздел «Настройки»: источники валюты под конкретную игру, горячая клавиша,
-- поведение окна, диагностика. Всё сохраняется в конфиг.
local SettingsUI = {}

SettingsUI.new = function(env)
    env = env or {}
    local theme = env.theme
    local widgets = env.widgets
    local Util = env.util

    local self = { refs = {} }

    function self.build(parent, ctx)
        self.ctx = ctx
        local scroll = widgets.scroll(parent, {
            Size = UDim2.new(1, 0, 1, 0),
        })
        self.refs.scroll = scroll

        local function toggle(labelText, initial, onChange, y)
            local control = widgets.toggle(scroll, labelText, initial, onChange)
            widgets.set(control.frame, {
                Position = UDim2.new(0, 12, 0, y),
                Size = UDim2.new(1, -24, 0, 34),
            })
            return control
        end

        local function cardTitle(text, y)
            return widgets.label(scroll, text, {
                Size = UDim2.new(1, -24, 0, 14),
                Position = UDim2.new(0, 12, 0, y),
                TextColor3 = theme.accent,
                TextSize = 10,
                Font = theme.fontBold,
            })
        end

        -- ИНТЕРФЕЙС ------------------------------------------------------------
        local lookCard = widgets.card(scroll, {
            Size = UDim2.new(1, 0, 0, 168),
            Position = UDim2.new(0, 0, 0, 0),
        })
        cardTitle("ИНТЕРФЕЙС", 8)
        self.refs.showHud = widgets.toggle(lookCard, "Показывать мини-меню на экране",
            ctx.config.ui.showHud ~= false, function(value)
                ctx.config.ui.showHud = value
                ctx.saveConfig()
                ctx.setHudVisible(value)
            end)
        widgets.set(self.refs.showHud.frame, {
            Position = UDim2.new(0, 12, 0, 26),
            Size = UDim2.new(1, -24, 0, 34),
        })

        self.refs.notifications = widgets.toggle(lookCard, "Уведомления", ctx.config.ui.notifications, function(value)
            ctx.config.ui.notifications = value
            ctx.saveConfig()
            ctx.notifySetEnabled(value)
        end)
        widgets.set(self.refs.notifications.frame, {
            Position = UDim2.new(0, 12, 0, 64),
            Size = UDim2.new(1, -24, 0, 34),
        })

        widgets.label(lookCard, "Горячая клавиша окна", {
            Size = UDim2.new(1, -24, 0, 12),
            Position = UDim2.new(0, 12, 0, 106),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        self.refs.hotkey = widgets.textBox(lookCard, "RightShift", {
            Size = UDim2.new(0.5, -18, 0, 26),
            Position = UDim2.new(0, 12, 0, 120),
            Text = ctx.config.ui.toggleKey,
        })
        self.refs.hotkey.FocusLost:Connect(function()
            local key = self.refs.hotkey.Text:gsub("%s", "")
            if key == "" then
                return
            end
            ctx.config.ui.toggleKey = key
            ctx.saveConfig()
            ctx.applyHotkey()
            ctx.notify("Клавиша: " .. key, "info")
        end)
        local hideNow = widgets.button(lookCard, "Свернуть в кнопку", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0.5, -18, 0, 26),
            Position = UDim2.new(0.5, 6, 0, 120),
            TextSize = 10,
        })
        hideNow.MouseButton1Click:Connect(function()
            if ctx.minimizeWindow then
                ctx.minimizeWindow()
            end
        end)

        -- ВАЛЮТА --------------------------------------------------------------
        local currencyCard = widgets.card(scroll, {
            Size = UDim2.new(1, 0, 0, 470),
            Position = UDim2.new(0, 0, 0, 178),
        })
        cardTitle("ВАЛЮТА", 8)
        widgets.hint(currencyCard, "Пути берутся отсюда. «Найти баланс автоматически» покажет, откуда игра реально отдаёт числа.", {
            Size = UDim2.new(1, -24, 0, 0),
            Position = UDim2.new(0, 12, 0, 24),
            TextSize = 10,
        })

        local scanButton = widgets.button(currencyCard, "Найти баланс автоматически", {
            BackgroundColor3 = Color3.fromRGB(28, 88, 52),
            Size = UDim2.new(1, -24, 0, 26),
            Position = UDim2.new(0, 12, 0, 54),
            TextSize = 10,
        })
        scanButton.MouseButton1Click:Connect(function()
            local ok, scan = pcall(function()
                return ctx.api.scan()
            end)
            if not ok or not scan then
                ctx.notify("Диагностика не удалась", "error")
                return
            end
            local lines = {}
            for index, item in ipairs(scan.numbers) do
                if index <= 8 then
                    lines[#lines + 1] = string.format("%s = %s", item.path, Util.shortNumber(item.value))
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

        local function fieldOnCard(caption, x, y, width, placeholder, value, onCommit)
            widgets.label(currencyCard, caption, {
                Size = UDim2.new(width, -24, 0, 12),
                Position = UDim2.new(0, x, 0, y),
                TextColor3 = theme.muted,
                TextSize = 9,
            })
            local field = widgets.textBox(currencyCard, placeholder, {
                Size = UDim2.new(width, -20, 0, 24),
                Position = UDim2.new(0, x, 0, y + 13),
                Text = value or "",
            })
            field.FocusLost:Connect(function()
                onCommit(field.Text)
            end)
            return field
        end

        local c = ctx.config.currency
        widgets.label(currencyCard, "РЕМУТЫ / ФУНКЦИИ", {
            Size = UDim2.new(0.5, -20, 0, 12),
            Position = UDim2.new(0, 12, 0, 88),
            TextColor3 = theme.accent,
            TextSize = 9,
            Font = theme.fontBold,
        })
        widgets.label(currencyCard, "ПАПКИ ИГРОКА / HUD", {
            Size = UDim2.new(0.5, -20, 0, 12),
            Position = UDim2.new(0.5, 10, 0, 88),
            TextColor3 = theme.accent,
            TextSize = 9,
            Font = theme.fontBold,
        })
        fieldOnCard("Монеты", 12, 102, 0.5, "GetCoins", c.remotes.coins, function(text)
            c.remotes.coins = text
            ctx.saveConfig()
            ctx.refreshNow()
        end)
        fieldOnCard("Гемы", 12, 142, 0.5, "GetGems", c.remotes.gems, function(text)
            c.remotes.gems = text
            ctx.saveConfig()
            ctx.refreshNow()
        end)
        fieldOnCard("Тикеты", 12, 182, 0.5, "GetTickets", c.remotes.tickets, function(text)
            c.remotes.tickets = text
            ctx.saveConfig()
            ctx.refreshNow()
        end)
        fieldOnCard("Монеты (папка)", 12, 222, 0.5, "leaderstats/Coins", c.leaderstats.coins, function(text)
            c.leaderstats.coins = text
            ctx.saveConfig()
            ctx.refreshNow()
        end)
        fieldOnCard("Гемы (папка)", 12, 262, 0.5, "leaderstats/Gems", c.leaderstats.gems, function(text)
            c.leaderstats.gems = text
            ctx.saveConfig()
            ctx.refreshNow()
        end)
        fieldOnCard("Тикеты (папка)", 12, 302, 0.5, "leaderstats/Tickets", c.leaderstats.tickets, function(text)
            c.leaderstats.tickets = text
            ctx.saveConfig()
            ctx.refreshNow()
        end)
        fieldOnCard("Слово на HUD: монеты", 0.5, 102, 0.5, "coins", c.ui.coins, function(text)
            c.ui.coins = text
            ctx.saveConfig()
            ctx.refreshNow()
        end)
        fieldOnCard("Слово на HUD: гемы", 0.5, 142, 0.5, "gems", c.ui.gems, function(text)
            c.ui.gems = text
            ctx.saveConfig()
            ctx.refreshNow()
        end)
        fieldOnCard("Слово на HUD: тикеты", 0.5, 182, 0.5, "tickets", c.ui.tickets, function(text)
            c.ui.tickets = text
            ctx.saveConfig()
            ctx.refreshNow()
        end)

        local testButton = widgets.button(currencyCard, "Проверить источники", {
            BackgroundColor3 = theme.accent,
            Size = UDim2.new(0.5, -18, 0, 28),
            Position = UDim2.new(0, 12, 0, 330),
            TextSize = 10,
        })
        testButton.MouseButton1Click:Connect(function()
            local coins, gems, source, _, tickets = ctx.api.readBalance()
            if coins == nil and gems == nil and tickets == nil then
                ctx.notify("Баланс не найден. Проверь пути и ремуты.", "error")
            else
                ctx.notify(string.format("%s: %s монет / %s гемов / %s тикетов", tostring(source),
                    Util.shortNumber(coins or 0), Util.shortNumber(gems or 0),
                    Util.shortNumber(tickets or 0)), "success")
            end
        end)
        local saveButton = widgets.button(currencyCard, "Сохранить конфиг", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0.5, -18, 0, 28),
            Position = UDim2.new(0.5, 6, 0, 330),
            TextSize = 10,
        })
        saveButton.MouseButton1Click:Connect(function()
            ctx.saveConfig(true)
            ctx.notify("Конфиг сохранён", "success")
        end)
        widgets.hint(currencyCard, "Если ремут вернёт таблицу, хаб возьмёт поле coins/gems/tickets. Без путей работает распознавание чисел на HUD игры.", {
            Size = UDim2.new(1, -24, 0, 0),
            Position = UDim2.new(0, 12, 0, 366),
            TextSize = 10,
        })

        -- АВТО-ЗАГРУЗКА -------------------------------------------------------
        local placeCard = widgets.card(scroll, {
            Size = UDim2.new(1, 0, 0, 452),
            Position = UDim2.new(0, 0, 0, 658),
        })
        cardTitle("АВТО-ЗАГРУЗКА И МЕСТО", 8)
        local autoReload = widgets.toggle(placeCard, "Поднимать хаб после телепорта",
            ctx.config.places.autoReload ~= false, function(value)
                ctx.config.places.autoReload = value
                ctx.saveConfig()
                if value then
                    local ok, reason = ctx.teleport.registerQueueOnTeleport()
                    if not ok then
                        ctx.notify("queue_on_teleport: " .. tostring(reason), "warn")
                    end
                end
            end)
        widgets.set(autoReload.frame, {
            Position = UDim2.new(0, 12, 0, 26),
            Size = UDim2.new(1, -24, 0, 34),
        })

        local autoPlay = widgets.toggle(placeCard, "Авто-вход в матч из лобби",
            ctx.config.places.autoPlay, function(value)
                ctx.config.places.autoPlay = value
                ctx.config.autoplay.enabled = value
                ctx.saveConfig()
            end)
        widgets.set(autoPlay.frame, {
            Position = UDim2.new(0, 12, 0, 64),
            Size = UDim2.new(1, -24, 0, 34),
        })

        widgets.label(placeCard, "Определение места", {
            Size = UDim2.new(1, -24, 0, 12),
            Position = UDim2.new(0, 12, 0, 104),
            TextColor3 = theme.muted,
            TextSize = 9,
        })
        local modes = {
            { id = "auto", label = "авто" },
            { id = "game", label = "всегда матч" },
            { id = "lobby", label = "всегда лобби" },
        }
        local modeButtons = {}
        for index, mode in ipairs(modes) do
            local button = widgets.button(placeCard, mode.label, {
                BackgroundColor3 = (ctx.config.places.forceMode == mode.id) and theme.accent or theme.panelAlt,
                Size = UDim2.new(1 / 3, -10, 0, 24),
                Position = UDim2.new((index - 1) / 3, 12, 0, 118),
                TextSize = 9,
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

        widgets.label(placeCard, "Имена кнопок «играть» (через запятую)", {
            Size = UDim2.new(1, -24, 0, 12),
            Position = UDim2.new(0, 12, 0, 150),
            TextColor3 = theme.muted,
            TextSize = 9,
        })
        local playButtons = widgets.textBox(placeCard, "Play,Solo,Start", {
            Size = UDim2.new(1, -24, 0, 24),
            Position = UDim2.new(0, 12, 0, 163),
            Text = table.concat(ctx.config.places.playButtonNames or {}, ","),
        })
        playButtons.FocusLost:Connect(function()
            local names = {}
            for piece in tostring(playButtons.Text):gmatch("[^,]+") do
                local name = piece:gsub("^%s+", ""):gsub("%s+$", "")
                if name ~= "" then
                    names[#names + 1] = name
                end
            end
            if #names > 0 then
                ctx.config.places.playButtonNames = names
                ctx.saveConfig()
            end
        end)
        widgets.label(placeCard, "Режим, который выбирать перед Play", {
            Size = UDim2.new(0.5, -18, 0, 12),
            Position = UDim2.new(0, 12, 0, 194),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        local modeField = widgets.textBox(placeCard, "Normal", {
            Size = UDim2.new(0.5, -18, 0, 24),
            Position = UDim2.new(0, 12, 0, 208),
            Text = ctx.config.places.modeName or "Normal",
        })
        modeField.FocusLost:Connect(function()
            local value = tostring(modeField.Text):gsub("^%s+", ""):gsub("%s+$", "")
            if value ~= "" then
                ctx.config.places.modeName = value
                ctx.saveConfig()
            end
        end)
        local findButtons = widgets.button(placeCard, "Показать кнопки игры", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0.5, -18, 0, 24),
            Position = UDim2.new(0.5, 6, 0, 208),
            TextSize = 10,
        })
        findButtons.MouseButton1Click:Connect(function()
            local ok, lines = pcall(function()
                return ctx.lobby.describeButtons(14)
            end)
            if not ok or not lines or #lines == 0 then
                ctx.notify("Кнопки не найдены — открой лобби игры", "warn")
                return
            end
            self.showScan(ctx, { numbers = {}, remotes = {}, hud = {} }, lines)
        end)
        widgets.hint(placeCard, "Вход в игру: хаб нажимает режим, потом «Play», а в матче — «Готов». Если кнопки названы иначе — посмотри их список выше и впиши имя.", {
            Size = UDim2.new(1, -24, 0, 0),
            Position = UDim2.new(0, 12, 0, 238),
            TextSize = 10,
        })
        -- Вход через ремут -----------------------------------------------------
        widgets.label(placeCard, "Ремует старта матча (пусто = искать сам)", {
            Size = UDim2.new(1, -24, 0, 12),
            Position = UDim2.new(0, 12, 0, 300),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        local remoteField = widgets.textBox(placeCard, "StartGame", {
            Size = UDim2.new(0.5, -18, 0, 24),
            Position = UDim2.new(0, 12, 0, 314),
            Text = (ctx.config.places.startRemote or {}).name or "",
        })
        remoteField.FocusLost:Connect(function()
            ctx.config.places.startRemote = ctx.config.places.startRemote or {}
            ctx.config.places.startRemote.name = tostring(remoteField.Text):gsub("^%s+", ""):gsub("%s+$", "")
            ctx.saveConfig()
        end)
        local sendRemote = widgets.button(placeCard, "Отправить ремут", {
            BackgroundColor3 = theme.accent,
            Size = UDim2.new(0.5, -18, 0, 24),
            Position = UDim2.new(0.5, 6, 0, 314),
            TextSize = 10,
        })
        sendRemote.MouseButton1Click:Connect(function()
            local ok, reason = ctx.lobby.startViaRemote()
            if ok then
                ctx.notify(tostring(reason), "success")
            else
                ctx.notify("Не удалось: " .. tostring(reason), "error")
            end
        end)
        widgets.label(placeCard, "Игроков в матче", {
            Size = UDim2.new(0.5, -18, 0, 12),
            Position = UDim2.new(0, 12, 0, 342),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        local playersField = widgets.textBox(placeCard, "1", {
            Size = UDim2.new(0.5, -18, 0, 24),
            Position = UDim2.new(0, 12, 0, 356),
            Text = tostring((ctx.config.places.startRemote or {}).players or 1),
        })
        playersField.FocusLost:Connect(function()
            local value = math.floor(Util.parseNumberText(playersField.Text))
            ctx.config.places.startRemote = ctx.config.places.startRemote or {}
            ctx.config.places.startRemote.players = math.max(1, math.min(8, value or 1))
            playersField.Text = tostring(ctx.config.places.startRemote.players)
            ctx.saveConfig()
        end)
        local findRemotes = widgets.button(placeCard, "Найти ремуты старта", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0.5, -18, 0, 24),
            Position = UDim2.new(0.5, 6, 0, 356),
            TextSize = 10,
        })
        local autoFind = widgets.button(placeCard, "Подобрать ремут автоматически", {
            BackgroundColor3 = Color3.fromRGB(28, 88, 52),
            Size = UDim2.new(1, -24, 0, 26),
            Position = UDim2.new(0, 12, 0, 414),
            TextSize = 10,
        })
        autoFind.MouseButton1Click:Connect(function()
            ctx.notify("Перебираю ремуты, это ~30 секунд...", "info")
            local startedAt = os.clock()
            local ok, worked, info = pcall(function()
                return ctx.lobby.autoFindStart(function(index, total, name)
                    if index % 5 == 0 or index == total then
                        ctx.notify(string.format("Проверяю %d/%d: %s", index, total, tostring(name)), "info")
                    end
                end)
            end)
            if not ok then
                ctx.notify("Ошибка автопоиска: " .. tostring(info), "error")
                return
            end
            if worked then
                ctx.saveConfig(true)
                ctx.notify("Рабочий ремут: " .. tostring(info), "success")
            else
                ctx.notify("Не нашёл рабочий ремут (" .. string.format("%.0f сек", os.clock() - startedAt) .. ")", "warn")
            end
        end)
        findRemotes.MouseButton1Click:Connect(function()
            local ok, remotes = pcall(function()
                return ctx.lobby.findStartRemotes()
            end)
            if not ok or not remotes or #remotes == 0 then
                ctx.notify("Ремуты не найдены — впиши имя вручную", "warn")
                return
            end
            local lines = {}
            for index, item in ipairs(remotes) do
                if index > 10 then
                    break
                end
                lines[#lines + 1] = string.format("%s (%s)", item.name, item.kind)
            end
            self.showScan(ctx, { numbers = {}, remotes = {}, hud = {} }, lines)
        end)

        local compat = widgets.button(placeCard, "Совместимость экзекьютора", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(1, -24, 0, 24),
            Position = UDim2.new(0, 12, 0, 386),
            TextSize = 10,
        })
        compat.MouseButton1Click:Connect(function()
            local lines = {}
            local name, version = "?", "?"
            if type(identifyexecutor) == "function" then
                pcall(function()
                    name, version = identifyexecutor()
                end)
            end
            lines[#lines + 1] = string.format("экзекьютор: %s %s", tostring(name), tostring(version))
            local caps = ctx.lobby.clickCapabilities()
            lines[#lines + 1] = string.format("firesignal: %s", tostring(caps.firesignal))
            lines[#lines + 1] = string.format("getconnections: %s", tostring(caps.getconnections))
            lines[#lines + 1] = string.format("VirtualInputManager: %s", tostring(caps.virtualInput))
            lines[#lines + 1] = string.format("queue_on_teleport: %s", tostring(type(queue_on_teleport) == "function"))
            lines[#lines + 1] = string.format("writefile: %s", tostring(type(writefile) == "function"))
            for _, line in ipairs(ctx.lobby.describeButtons(6)) do
                lines[#lines + 1] = "кнопка " .. line
            end
            self.showScan(ctx, { numbers = {}, remotes = {}, hud = {} }, lines)
        end)

        -- ДАННЫЕ --------------------------------------------------------------
        local dataCard = widgets.card(scroll, {
            Size = UDim2.new(1, 0, 0, 140),
            Position = UDim2.new(0, 0, 0, 1120),
        })
        cardTitle("ДАННЫЕ", 8)
        self.refs.accountRow = widgets.label(dataCard, "аккаунт: —", {
            Size = UDim2.new(1, -24, 0, 14),
            Position = UDim2.new(0, 12, 0, 26),
            TextSize = 10,
            TextColor3 = theme.muted,
        })
        self.refs.storageRow = widgets.label(dataCard, "файл: —", {
            Size = UDim2.new(1, -24, 0, 14),
            Position = UDim2.new(0, 12, 0, 42),
            TextSize = 10,
            TextColor3 = theme.muted,
        })
        local saveOrders = widgets.button(dataCard, "Сохранить заказы", {
            BackgroundColor3 = theme.accent,
            Size = UDim2.new(0.5, -18, 0, 26),
            Position = UDim2.new(0, 12, 0, 60),
            TextSize = 10,
        })
        saveOrders.MouseButton1Click:Connect(function()
            ctx.persistOrders()
            ctx.notify("Заказы сохранены", "success")
        end)
        local resetStats = widgets.button(dataCard, "Сбросить статистику", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0.5, -18, 0, 26),
            Position = UDim2.new(0.5, 6, 0, 60),
            TextSize = 10,
        })
        resetStats.MouseButton1Click:Connect(function()
            ctx.tracker.resetAll()
            ctx.notify("Статистика сброшена", "info")
            ctx.refreshAll()
        end)
        widgets.hint(dataCard, "Заказы хранятся по аккаунту (UserId) и переживают перезапуск Roblox и смену аккаунта.", {
            Size = UDim2.new(1, -24, 0, 0),
            Position = UDim2.new(0, 12, 0, 94),
            TextSize = 10,
        })

        scroll.CanvasSize = UDim2.new(0, 0, 0, 1276)
        return scroll
    end

    -- Окно со списком найденных источников валюты.
    function self.showScan(ctx, scan, lines)
        local player = ctx.api.localPlayer()
        local gui = player and ctx.api.resolvePath(player, "PlayerGui")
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
            Size = UDim2.new(0, 430, 0, 330),
            Position = UDim2.new(0.5, -215, 0.5, -165),
        })
        widgets.corner(frame, theme.radius)
        widgets.stroke(frame, theme.accent, 1)
        widgets.label(frame, "НАЙДЕННЫЕ ИСТОЧНИКИ", {
            Size = UDim2.new(1, -60, 0, 22),
            Position = UDim2.new(0, 12, 0, 8),
            TextColor3 = theme.accent,
            Font = theme.fontBold,
            TextSize = 11,
        })
        local close = widgets.button(frame, "X", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0, 24, 0, 22),
            Position = UDim2.new(1, -36, 0, 8),
            TextSize = 11,
        })
        close.MouseButton1Click:Connect(function()
            screen:Destroy()
        end)

        local scroll = widgets.scroll(frame, {
            Size = UDim2.new(1, -20, 1, -84),
            Position = UDim2.new(0, 10, 0, 36),
        })
        for index, line in ipairs(lines) do
            widgets.label(scroll, line, {
                Size = UDim2.new(1, -10, 0, 18),
                Position = UDim2.new(0, 0, 0, (index - 1) * 19),
                TextSize = 10,
                TextColor3 = theme.text,
            })
        end
        scroll.CanvasSize = UDim2.new(0, 0, 0, #lines * 19 + 4)

        local auto = widgets.button(frame, "Подставить автоматически", {
            BackgroundColor3 = theme.accent,
            Size = UDim2.new(0.5, -16, 0, 28),
            Position = UDim2.new(0, 10, 1, -40),
            TextSize = 10,
        })
        auto.MouseButton1Click:Connect(function()
            local changed = ctx.api.autoconfigure(scan)
            ctx.saveConfig(true)
            local count = 0
            for _ in pairs(changed) do
                count = count + 1
            end
            if count == 0 then
                ctx.notify("Не понял, что подставить — впиши путь вручную", "warn")
            else
                ctx.notify(string.format("Подставлено источников: %d", count), "success")
            end
            ctx.refreshNow()
            screen:Destroy()
        end)
        local copyButton = widgets.button(frame, "Скопировать список", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0.5, -16, 0, 28),
            Position = UDim2.new(0.5, 6, 1, -40),
            TextSize = 10,
        })
        copyButton.MouseButton1Click:Connect(function()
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
        if not state then
            return
        end
        if self.refs.accountRow then
            local snap = state.snapshot and state:snapshot() or state
            self.refs.accountRow.Text = string.format("аккаунт: %s (UserId %s)",
                tostring(snap.accountName), tostring(snap.accountId))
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
-- Главное окно: перетаскивание, вкладки, подразделы, сворачивание в кнопку-шарик.
local Window = {}

Window.new = function(env)
    env = env or {}
    local theme = env.theme
    local widgets = env.widgets
    local Util = env.util

    local WIDTH = 640
    local HEIGHT = 520
    local TAB_HEIGHT = 36
    local TAB_GAP = 6
    local TAB_TOP = 8

    local self = {
        gui = nil,
        root = nil,
        pages = {},
        tabs = {},
        subTabs = {},
        currentTab = nil,
        visible = true,
        minimized = false,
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

    -- Перетаскивание любого элемента (окно и кнопка-шарик).
    local function makeDraggable(handle, target, dragButton, getStart)
        local dragging = false
        local dragStart = nil
        local startPos = nil

        handle.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                dragStart = input.Position
                startPos = target.Position
            end
        end)
        handle.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)
        local connection = nil
        local services = env.api and env.api.services()
        local inputService = services and services.userInput
        if not inputService and (type(game) == "userdata" or type(game) == "table") then
            local ok, service = pcall(function()
                return game:GetService("UserInputService")
            end)
            if ok then
                inputService = service
            end
        end
        if inputService then
            pcall(function()
                connection = inputService.InputChanged:Connect(function(input)
                    if not dragging or not dragStart then
                        return
                    end
                    if input.UserInputType ~= Enum.UserInputType.MouseMovement
                        and input.UserInputType ~= Enum.UserInputType.Touch then
                        return
                    end
                    local delta = input.Position - dragStart
                    target.Position = UDim2.new(
                        startPos.X.Scale, startPos.X.Offset + delta.X,
                        startPos.Y.Scale, startPos.Y.Offset + delta.Y
                    )
                end)
            end)
        end
        return function()
            dragging = false
            if connection then
                pcall(function()
                    connection:Disconnect()
                end)
            end
        end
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

        -- Окно -------------------------------------------------------------------
        local root = widgets.frame(gui, {
            BackgroundColor3 = theme.bg,
            BackgroundTransparency = theme.transparency,
            Size = UDim2.new(0, WIDTH, 0, HEIGHT),
            -- чуть выше центра: в игре снизу часто перекрывают панели
            Position = UDim2.new(0.5, -WIDTH / 2, 0.5, -HEIGHT / 2 - 30),
        })
        widgets.corner(root, UDim.new(0, 12))
        widgets.stroke(root, theme.stroke, 1)
        self.root = root

        -- Шапка: она же ручка перетаскивания.
        local bar = widgets.frame(root, {
            BackgroundColor3 = theme.panel,
            Size = UDim2.new(1, 0, 0, 40),
        })
        widgets.corner(bar, UDim.new(0, 12))
        widgets.label(bar, "TDS HUB", {
            Size = UDim2.new(0, 110, 1, 0),
            Position = UDim2.new(0, 14, 0, 0),
            TextColor3 = theme.accent,
            Font = theme.fontBold,
            TextSize = 15,
        })
        widgets.label(bar, "v" .. tostring(ctx.version), {
            Size = UDim2.new(0, 80, 1, 0),
            Position = UDim2.new(0, 112, 0, 0),
            TextColor3 = theme.muted,
            TextSize = 10,
        })

        local hide = widgets.button(bar, "—", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0, 28, 0, 26),
            Position = UDim2.new(1, -70, 0.5, -13),
            TextSize = 14,
        })
        hide.MouseButton1Click:Connect(function()
            self.setMinimized(true)
        end)
        local close = widgets.button(bar, "X", {
            BackgroundColor3 = Color3.fromRGB(84, 40, 48),
            Size = UDim2.new(0, 28, 0, 26),
            Position = UDim2.new(1, -36, 0.5, -13),
            TextSize = 13,
        })
        close.MouseButton1Click:Connect(function()
            self.setVisible(false)
        end)

        local dragHandle = widgets.create("TextButton", {
            BackgroundTransparency = 1,
            Text = "",
            Size = UDim2.new(1, -150, 1, 0),
            Position = UDim2.new(0, 0, 0, 0),
            Parent = bar,
        })
        self.stopDrag = makeDraggable(dragHandle, root, nil)

        -- Боковое меню ----------------------------------------------------------
        local sidebar = widgets.frame(root, {
            BackgroundColor3 = theme.panel,
            Size = UDim2.new(0, 132, 1, -52),
            Position = UDim2.new(0, 8, 0, 46),
        })
        widgets.corner(sidebar, theme.radius)

        local content = widgets.frame(root, {
            BackgroundColor3 = theme.panelAlt,
            BackgroundTransparency = 0.25,
            Size = UDim2.new(1, -156, 1, -52),
            Position = UDim2.new(0, 148, 0, 46),
        })
        widgets.corner(content, theme.radius)
        self.content = content

        local subBar = widgets.frame(content, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, -20, 0, 28),
            Position = UDim2.new(0, 10, 0, 8),
        })
        self.subBar = subBar

        local pageHolder = widgets.frame(content, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, -20, 1, -46),
            Position = UDim2.new(0, 10, 0, 40),
        })
        self.pageHolder = pageHolder

        local tabOrder = {
            { id = "farm", label = "Фарм" },
            { id = "orders", label = "Заказы" },
            { id = "settings", label = "Настройки" },
        }
        for index, tab in ipairs(tabOrder) do
            local button = widgets.button(sidebar, tab.label, {
                BackgroundColor3 = theme.panelAlt,
                Size = UDim2.new(1, -16, 0, TAB_HEIGHT),
                Position = UDim2.new(0, 8, 0, TAB_TOP + (index - 1) * (TAB_HEIGHT + TAB_GAP)),
                TextSize = 13,
            })
            button.MouseButton1Click:Connect(function()
                self.showTab(tab.id)
            end)
            self.tabs[tab.id] = button
        end

        local hint = widgets.label(sidebar, "перетаскивай за шапку\n- свернуть в кнопку\nX - закрыть", {
            Size = UDim2.new(1, -16, 0, 46),
            Position = UDim2.new(0, 8, 1, -54),
            TextSize = 9,
            TextColor3 = theme.muted,
            TextWrapped = true,
            TextYAlignment = Enum.TextYAlignment.Top,
        })

        -- Страницы ---------------------------------------------------------------
        for _, id in ipairs({ "farm", "orders", "settings" }) do
            self.pages[id] = widgets.frame(pageHolder, {
                BackgroundTransparency = 1,
                ClipsDescendants = false,
                Size = UDim2.new(1, 0, 1, 0),
                Visible = false,
            })
        end

        -- Каждая вкладка строится отдельно: если одна упадёт, остальные останутся.
        local function safeBuild(name, fn)
            local ok, err = pcall(fn)
            if not ok then
                Util.warn("не удалось собрать вкладку %s: %s", name, tostring(err))
                local broken = widgets.label(self.pages[name], "Раздел временно недоступен:\n"
                    .. tostring(err), {
                    Size = UDim2.new(1, -24, 0, 60),
                    Position = UDim2.new(0, 12, 0, 12),
                    TextWrapped = true,
                    TextSize = 11,
                    TextColor3 = theme.muted,
                })
                broken.Visible = true
            end
            return ok
        end
        safeBuild("farm", function()
            env.farmTab.build(self.pages.farm, ctx)
        end)
        safeBuild("orders", function()
            self.buildOrders(ctx)
        end)
        safeBuild("settings", function()
            env.settingsTab.build(self.pages.settings, ctx)
        end)

        -- Кнопка-шарик (свёрнутое состояние) -------------------------------------
        local bubble = widgets.create("TextButton", {
            BackgroundColor3 = theme.accent,
            AutoButtonColor = false,
            Text = "",
            Size = UDim2.new(0, 52, 0, 52),
            Position = UDim2.new(0, 16, 0, 120),
            Visible = false,
            Parent = gui,
        })
        widgets.corner(bubble, UDim.new(1, 0))
        widgets.stroke(bubble, Color3.fromRGB(255, 255, 255), 1)
        widgets.label(bubble, "TDS", {
            Size = UDim2.new(1, 0, 1, 0),
            TextColor3 = Color3.fromRGB(255, 255, 255),
            Font = theme.fontBold,
            TextSize = 13,
            TextXAlignment = Enum.TextXAlignment.Center,
        })
        local badge = widgets.label(bubble, "", {
            Size = UDim2.new(0, 22, 0, 14),
            Position = UDim2.new(1, -18, 1, -16),
            TextColor3 = theme.green,
            Font = theme.fontBold,
            TextSize = 9,
            TextXAlignment = Enum.TextXAlignment.Center,
        })
        self.bubbleBadge = badge
        self.bubble = bubble

        -- Кнопку можно и двигать, и нажимать: клик открывает окно только если
        -- её не сдвинули (иначе перетаскивание всегда разворачивало бы меню).
        local dragDistance = 0
        local pressPos = nil
        bubble.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                dragDistance = 0
                pressPos = input.Position
            end
        end)
        bubble.InputChanged:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseMovement
                or input.UserInputType == Enum.UserInputType.Touch then
                if pressPos then
                    local delta = input.Position - pressPos
                    dragDistance = math.max(dragDistance, math.abs(delta.X) + math.abs(delta.Y))
                end
            end
        end)
        bubble.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                pressPos = nil
            end
        end)
        bubble.MouseButton1Click:Connect(function()
            if dragDistance > 6 then
                return
            end
            self.setMinimized(false)
        end)
        self.stopBubbleDrag = makeDraggable(bubble, bubble, nil)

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
        env.ordersTab.buildCreate(self.subPages.create, ctx)
        env.ordersTab.buildList(self.subPages.list, ctx)
        self.ordersTab = env.ordersTab
    end

    function self.buildSubTabs()
        for _, child in ipairs(self.subBar:GetChildren()) do
            if child:IsA("TextButton") then
                child:Destroy()
            end
        end
        self.subTabs = {}
        if self.currentTab ~= "orders" then
            return
        end
        local defs = {
            { id = "create", label = "Создать заказ" },
            { id = "list", label = "Активные заказы" },
        }
        for index, def in ipairs(defs) do
            local button = widgets.button(self.subBar, def.label, {
                BackgroundColor3 = theme.panelAlt,
                Size = UDim2.new(0, 138, 1, 0),
                Position = UDim2.new((index - 1) * 0.5, (index - 1) * 6, 0, 0),
                TextSize = 10,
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
        self.setMinimized(false)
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
        pcall(function()
            self.subBar.Visible = (id == "orders")
        end)
        if id == "orders" then
            local ok, err = pcall(function()
                self.buildSubTabs()
            end)
            if not ok then
                Util.warn("подтабы заказов: %s", tostring(err))
            end
        end
        pcall(function()
            self.refresh(self.ctx and self.ctx.state, self.ctx and self.ctx.tracker)
        end)
    end

    function self.setVisible(state)
        self.visible = state and true or false
        if self.gui then
            pcall(function()
                self.gui.Enabled = self.visible
            end)
        end
    end

    -- Свернуть в кнопку / развернуть обратно.
    function self.setMinimized(state)
        self.minimized = state and true or false
        if self.root then
            pcall(function()
                self.root.Visible = not self.minimized
            end)
        end
        if self.bubble then
            pcall(function()
                self.bubble.Visible = self.minimized
            end)
        end
        if not self.minimized then
            self.setVisible(true)
        end
        return self.minimized
    end

    function self.toggle()
        if self.minimized then
            self.setMinimized(false)
            return true
        end
        self.setVisible(not self.visible)
        return self.visible
    end

    function self.setBubbleText(text)
        if self.bubbleBadge then
            pcall(function()
                self.bubbleBadge.Text = text or ""
            end)
        end
    end

    function self.refresh(state, tracker)
        if not self.gui or not self.visible or self.minimized then
            return
        end
        local ok, err = pcall(function()
            if self.currentTab == "farm" then
                env.farmTab.update(state, tracker)
            elseif self.currentTab == "settings" then
                env.settingsTab.update(state, self.ctx)
            end
        end)
        if not ok then
            Util.warn("обновление вкладки %s: %s", tostring(self.currentTab), tostring(err))
        end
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
                config.ui.showHud = value
                hud.setVisible(value and true or false)
            end,
            minimizeWindow = function()
                if self.window then
                    self.window.setMinimized(true)
                end
            end,
            notifySetEnabled = function(value)
                notify.enabled = value and true or false
                config.ui.notifications = value and true or false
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
        self.widgets = widgets

        local lobbyModule = LobbyModule.new({ util = Util, config = config, api = api })
        self.lobby = lobbyModule
        local autoplay = AutoPlayModule.new({ util = Util, config = config, lobby = lobbyModule })
        self.autoplay = autoplay
        ctx.autoplay = autoplay
        ctx.lobby = lobbyModule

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
            if active and window.setBubbleText then
                window.setBubbleText(string.format("%d%%", math.floor(orders.progress(active))))
            elseif window.setBubbleText then
                window.setBubbleText("")
            end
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
                    -- Засчитываем игру как +1 к цели заказа (если задана в уровнях).
                    if config.autoplay.countGames ~= false then
                        local order = orders.accepted()
                        if order and (order.levelsGoal or 0) > 0 then
                            orders.addEarned(0, 0, 1)
                            notify.push("Заказ: +1 сыгранная игра", "info")
                        end
                    end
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
                        window.toggle()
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

            hud.setVisible(config.ui.showHud ~= false)
            notify.success(string.format("TDS Hub v%s загружен. Меню: %s", ctx.version, config.ui.toggleKey))
            Util.log("хаб запущен: %s (%s)", tostring(state.placeName), tostring(state.placeKind))
            return self
        end

        self.saveProfile = saveProfile
        self.loadProfile = loadProfile

        if env.autoStart ~= false then
            local ok, err = pcall(self.start, self)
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
