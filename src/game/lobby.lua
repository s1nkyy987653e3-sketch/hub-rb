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

    -- Все видимые кнопки PlayerGui с их подписями.
    function self.listButtons()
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

    local function buttonPressed(button)
        if button == nil then
            return false
        end
        -- 1) Пробуем «человеческий» путь: виртуальный клик через mouse1click/clickdetector
        --    не нужен — достаточно сигнала, который слушает игра.
        local pressed = false
        local okSignal = pcall(function()
            if type(firesignal) == "function" then
                firesignal(button.MouseButton1Click)
                pressed = true
            end
        end)
        if pressed and okSignal then
            return true
        end
        -- 2) getconnections (Xeno/Solara/Wave поддерживают).
        local okConnections = pcall(function()
            if type(getconnections) == "function" then
                local connections = getconnections(button.MouseButton1Click)
                if connections and #connections > 0 then
                    for _, connection in ipairs(connections) do
                        if type(connection.Fire) == "function" then
                            connection:Fire()
                            pressed = true
                            return
                        end
                    end
                end
            end
        end)
        if pressed and okConnections then
            return true
        end
        -- 3) Прямой вызов Activate у кнопки.
        local okActivate = pcall(function()
            button:Activate()
            pressed = true
        end)
        return pressed and okActivate
    end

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
        local kind = self.detect()
        if kind == "game" then
            local ready, readyEntry = self.findReadyButton()
            if ready and options.pressReady ~= false then
                buttonPressed(ready)
                Util.log("нажал «готов»: %s", tostring(readyEntry and readyEntry.text or ""))
                return true, "Нажал «готов»"
            end
            return false, "Уже в матче"
        end

        -- 1) Режим (Normal по умолчанию).
        if options.selectMode ~= false then
            local mode, modeEntry = self.findModeButton()
            if mode then
                buttonPressed(mode)
                Util.log("выбрал режим: %s", tostring(modeEntry and modeEntry.text or ""))
            end
        end

        -- 2) Play.
        local play, playEntry = self.findPlayButton()
        if play then
            buttonPressed(play)
            Util.log("нажал «Play»: %s", tostring(playEntry and playEntry.text or ""))
            return true, "Нажал «Play»"
        end

        -- 3) Кнопки нет — пробуем прямой телепорт.
        if options.allowTeleport ~= false then
            local ok, reason = self.teleportToGame()
            if ok then
                return true, "Телепорт на место игры"
            end
            return false, reason
        end
        return false, "кнопка «Play» не найдена"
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
