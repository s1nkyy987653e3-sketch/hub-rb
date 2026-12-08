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
