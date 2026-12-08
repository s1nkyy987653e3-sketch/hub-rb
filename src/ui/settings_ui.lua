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
