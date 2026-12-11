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
            ctx.notify("Перебираю ремуты, это ~30 секунд…", "info")
            local startedAt = os.clock()
            local ok, worked, info = pcall(function()
                return ctx.lobby.autoFindStart(function(index, total, name)
                    if index % 5 == 0 or index == total then
                        ctx.notify(string.format("Проверяю %d/%d: %s", index, total, tostring(name)), "info")
                    end
                end)
            end)
            if not ok then
                ctx.notify("Ошибка автопоиска: " .. tostring(reason), "error")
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
