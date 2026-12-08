-- Раздел «Фарм»: баланс, заработок за игру, длительность, доход в час,
-- переключатель тикетов и настройки авто-входа в матч.
local FarmTab = {}

FarmTab.new = function(env)
    env = env or {}
    local theme = env.theme
    local widgets = env.widgets
    local Util = env.util

    local self = { rows = {}, refs = {} }

    function self.build(parent, ctx)
        self.ctx = ctx
        local scroll = widgets.scroll(parent, {
            Size = UDim2.new(1, 0, 1, 0),
        })
        self.refs.scroll = scroll

        -- Баланс ---------------------------------------------------------------
        local balanceCard = widgets.card(scroll)
        balanceCard.LayoutOrder = 1
        widgets.vlist(balanceCard, 6)
        local header = widgets.frame(balanceCard, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 20),
            LayoutOrder = 1,
        })
        widgets.label(header, "БАЛАНС", {
            Size = UDim2.new(0.5, 0, 1, 0),
            TextColor3 = theme.muted,
            TextSize = 11,
            Font = theme.fontBold,
        })
        self.refs.balanceChip = widgets.chip(header, "—", theme.panelAlt)
        self.refs.balanceChip.Position = UDim2.new(1, -90, 0, 0)
        self.refs.balanceChip.Size = UDim2.new(0, 88, 0, 20)
        self.refs.balanceChip.TextXAlignment = Enum.TextXAlignment.Center

        local moneyRow = widgets.frame(balanceCard, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 44),
            LayoutOrder = 2,
        })
        local function moneyBlock(x, icon, color, caption)
            local holder = widgets.frame(moneyRow, {
                BackgroundColor3 = theme.panelAlt,
                Size = UDim2.new(0.5, -6, 1, 0),
                Position = UDim2.new(x, 0, 0, 0),
            })
            widgets.corner(holder, theme.radiusSmall)
            widgets.label(holder, icon, {
                Size = UDim2.new(0, 20, 1, 0),
                Position = UDim2.new(0, 10, 0, 0),
                TextColor3 = color,
                TextSize = 18,
                Font = theme.fontBold,
            })
            local value = widgets.label(holder, "—", {
                Size = UDim2.new(1, -36, 0, 22),
                Position = UDim2.new(0, 32, 0, 6),
                TextSize = 17,
                Font = theme.fontBold,
            })
            local cap = widgets.label(holder, caption, {
                Size = UDim2.new(1, -36, 0, 14),
                Position = UDim2.new(0, 32, 0, 26),
                TextColor3 = theme.muted,
                TextSize = 10,
            })
            return value, cap
        end
        self.refs.coins, self.refs.coinsCap = moneyBlock(0, "●", theme.yellow, "монеты")
        self.refs.gems, self.refs.gemsCap = moneyBlock(0.5, "◆", theme.blue, "гемы")
        local ticketsRow = widgets.frame(balanceCard, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 44),
            LayoutOrder = 3,
        })
        local ticketsHolder = widgets.frame(ticketsRow, {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(1, 0, 1, 0),
        })
        widgets.corner(ticketsHolder, theme.radiusSmall)
        widgets.label(ticketsHolder, "▲", {
            Size = UDim2.new(0, 20, 1, 0),
            Position = UDim2.new(0, 10, 0, 0),
            TextColor3 = theme.green,
            TextSize = 18,
            Font = theme.fontBold,
        })
        self.refs.ticketsValue = widgets.label(ticketsHolder, "—", {
            Size = UDim2.new(0.5, -36, 0, 22),
            Position = UDim2.new(0, 32, 0, 6),
            TextSize = 17,
            Font = theme.fontBold,
        })
        self.refs.ticketsCap = widgets.label(ticketsHolder, "тикеты · выключены в настройках", {
            Size = UDim2.new(0.6, -36, 0, 14),
            Position = UDim2.new(0, 32, 0, 26),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        self.refs.ticketsRow = ticketsRow

        -- Статистика фарма ----------------------------------------------------
        local farmCard = widgets.card(scroll)
        farmCard.LayoutOrder = 2
        widgets.vlist(farmCard, 6)
        widgets.label(farmCard, "ФАРМ", {
            Size = UDim2.new(1, 0, 0, 18),
            TextColor3 = theme.muted,
            TextSize = 11,
            Font = theme.fontBold,
        })
        local farmBody = widgets.frame(farmCard, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 2,
        })
        widgets.create("UIListLayout", {
            Padding = UDim.new(0, 2),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = farmBody,
        })
        self.refs.lastCoins = widgets.statRow(farmBody, "Получено монет за игру")
        self.refs.lastGems = widgets.statRow(farmBody, "Получено гемов за игру")
        self.refs.duration = widgets.statRow(farmBody, "Длительность игры")
        self.refs.coinsPerHour = widgets.statRow(farmBody, "Монет в час")
        self.refs.gemsPerHour = widgets.statRow(farmBody, "Гемов в час")
        self.refs.games = widgets.statRow(farmBody, "Игр в сессии")
        self.refs.session = widgets.statRow(farmBody, "Всего за сессию")

        -- Настройки фарма -----------------------------------------------------
        local optionsCard = widgets.card(scroll)
        optionsCard.LayoutOrder = 3
        widgets.vlist(optionsCard, 6)
        widgets.label(optionsCard, "НАСТРОЙКИ ФАРМА", {
            Size = UDim2.new(1, 0, 0, 18),
            TextColor3 = theme.muted,
        })
        local optionsBody = widgets.frame(optionsCard, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 2,
        })
        widgets.create("UIListLayout", {
            Padding = UDim.new(0, 6),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = optionsBody,
        })
        self.refs.tickets = widgets.toggle(optionsBody, "Использовать тикеты", ctx.config.ui.useTickets, function(value)
            ctx.config.ui.useTickets = value
            ctx.saveConfig()
            if not value then
                -- Тикеты перестаём читать, чтобы не тратить вызовы ремутов.
                ctx.state.setCurrency(nil, nil, nil, nil, nil)
                ctx.state.ticketsKnown = false
            end
            ctx.refreshNow()
            ctx.notify("Тикеты: " .. (value and "учитываются в фарме" or "не используются"), "warn")
        end)
        self.refs.autoPlay = widgets.toggle(optionsBody, "Авто-вход в матч из лобби", ctx.config.autoplay.enabled, function(value)
            ctx.config.autoplay.enabled = value
            ctx.saveConfig()
        end)
        self.refs.autoAccept = widgets.toggle(optionsBody, "Авто-принятие заказа", ctx.config.autoplay.autoAcceptOrders, function(value)
            ctx.config.autoplay.autoAcceptOrders = value
            ctx.saveConfig()
        end)

        local buttons = widgets.frame(optionsBody, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 30),
        })
        local playNow = widgets.button(buttons, "Играть сейчас", {
            BackgroundColor3 = theme.accent,
            Size = UDim2.new(0.5, -4, 1, 0),
        })
        playNow.MouseButton1Click:Connect(function()
            local ok, reason = ctx.autoplay.tryPlay(true)
            if ok then
                ctx.notify("Отправляю в матч…", "success")
            else
                ctx.notify("Не получилось: " .. tostring(reason), "error")
            end
        end)
        local refresh = widgets.button(buttons, "Обновить баланс", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0.5, -4, 1, 0),
            Position = UDim2.new(0.5, 4, 0, 0),
        })
        refresh.MouseButton1Click:Connect(function()
            ctx.refreshNow()
            ctx.notify("Баланс запрошен заново", "info")
        end)

        widgets.label(optionsBody, "Тикеты: в TDS это отдельная валюта. Пока переключатель включён, хаб читает и показывает тикеты. Выключи, если тикеты в игре не нужны — тогда хаб их не запрашивает.", {
            Size = UDim2.new(1, 0, 0, 40),
            TextWrapped = true,
            TextColor3 = theme.muted,
            TextSize = 10,
        })

        return scroll
    end

    function self.update(state, tracker)
        local snap = state.snapshot and state:snapshot() or state
        local refs = self.refs
        refs.coins.Text = snap.coinsKnown and Util.groupNumber(snap.coins) or "—"
        refs.gems.Text = snap.gemsKnown and Util.groupNumber(snap.gems) or "—"
        refs.coinsCap.Text = "монеты · " .. (snap.coinsKnown and Util.shortNumber(snap.coins) or "?")
        refs.gemsCap.Text = "гемы · " .. (snap.gemsKnown and Util.shortNumber(snap.gems) or "?")
        if refs.ticketsRow then
            local useTickets = self.ctx and self.ctx.config.ui.useTickets
            refs.ticketsRow.Visible = useTickets == true
        end
        if refs.ticketsValue then
            refs.ticketsValue.Text = snap.ticketsKnown and Util.groupNumber(snap.tickets) or "—"
            refs.ticketsCap.Text = snap.ticketsKnown and ("тикеты · " .. Util.shortNumber(snap.tickets)) or "тикеты · нет данных"
        end
        refs.balanceChip.Text = snap.placeKind == "game" and "матч" or (snap.placeKind == "lobby" and "лобби" or "место ?")
        refs.balanceChip.setColor(snap.placeKind == "game" and theme.greenDark
            or (snap.placeKind == "lobby" and Color3.fromRGB(90, 70, 20) or theme.panelAlt))

        local stats = tracker.stats()
        local last = stats.lastGame
        local coins = last and last.coins or (stats.inGame and stats.sessionCoins or 0)
        local gems = last and last.gems or (stats.inGame and stats.sessionGems or 0)
        local duration = stats.inGame and stats.elapsed or (last and last.duration or 0)
        refs.lastCoins.setValue(Util.shortNumber(coins), coins > 0 and theme.green or theme.text)
        refs.lastGems.setValue(Util.shortNumber(gems), gems > 0 and theme.green or theme.text)
        refs.duration.setValue(stats.inGame and (Util.formatDuration(duration) .. " · идёт") or Util.formatDuration(duration))
        refs.coinsPerHour.setValue(Util.shortNumber(stats.perHourCoins))
        refs.gemsPerHour.setValue(Util.shortNumber(stats.perHourGems))
        refs.games.setValue(tostring(stats.gamesTotal))
        refs.session.setValue(Util.shortNumber(stats.coinsTotal) .. " / " .. Util.shortNumber(stats.gemsTotal))
        if refs.tickets.setValue and not refs.tickets.__synced then
            refs.tickets.setValue(self.ctx and self.ctx.config.ui.useTickets)
        end
    end

    return self
end

return FarmTab
