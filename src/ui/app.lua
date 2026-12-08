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
