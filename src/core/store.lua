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
