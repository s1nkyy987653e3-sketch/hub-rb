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
