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
