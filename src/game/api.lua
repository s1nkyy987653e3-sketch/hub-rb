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
