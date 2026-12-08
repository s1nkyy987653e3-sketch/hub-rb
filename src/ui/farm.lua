-- Раздел «Фарм»: баланс, заработок за игру, длительность, доход в час,
-- переключатели и кнопки. Все высоты заданы явно — карточки не схлопываются.
local FarmTab = {}

FarmTab.new = function(env)
    env = env or {}
    local theme = env.theme
    local widgets = env.widgets
    local Util = env.util

    local self = { refs = {} }

    local function moneyBlock(parent, x, width, icon, color, caption)
        local holder = widgets.frame(parent, {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(width, -6, 1, 0),
            Position = UDim2.new(x, 0, 0, 0),
        })
        widgets.corner(holder, theme.radiusSmall)
        widgets.label(holder, icon, {
            Size = UDim2.new(0, 20, 0, 22),
            Position = UDim2.new(0, 10, 0, 8),
            TextColor3 = color,
            TextSize = 16,
            Font = theme.fontBold,
        })
        local value = widgets.label(holder, "—", {
            Size = UDim2.new(1, -36, 0, 22),
            Position = UDim2.new(0, 32, 0, 6),
            TextSize = 16,
            Font = theme.fontBold,
        })
        local cap = widgets.label(holder, caption, {
            Size = UDim2.new(1, -36, 0, 14),
            Position = UDim2.new(0, 32, 0, 27),
            TextColor3 = theme.muted,
            TextSize = 9,
        })
        return value, cap
    end

    function self.build(parent, ctx)
        self.ctx = ctx
        local scroll = widgets.scroll(parent, {
            Size = UDim2.new(1, 0, 1, 0),
        })
        self.refs.scroll = scroll

        -- БАЛАНС ---------------------------------------------------------------
        local balanceCard = widgets.card(scroll, {
            Size = UDim2.new(1, 0, 0, 190),
            Position = UDim2.new(0, 0, 0, 0),
        })
        widgets.cardTitle(balanceCard, "БАЛАНС")
        self.refs.balanceChip = widgets.chip(balanceCard, "—", theme.panelAlt)
        widgets.set(self.refs.balanceChip.frame, {
            Size = UDim2.new(0, 84, 0, 18),
            Position = UDim2.new(1, -96, 0, 7),
            TextXAlignment = Enum.TextXAlignment.Center,
        })

        local moneyRow = widgets.frame(balanceCard, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, -24, 0, 44),
            Position = UDim2.new(0, 12, 0, 30),
        })
        self.refs.coins, self.refs.coinsCap = moneyBlock(moneyRow, 0, 0.5, "●", theme.yellow, "монеты")
        self.refs.gems, self.refs.gemsCap = moneyBlock(moneyRow, 0.5, 0.5, "◆", theme.blue, "гемы")

        self.refs.ticketsRow = widgets.frame(balanceCard, {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(1, -24, 0, 42),
            Position = UDim2.new(0, 12, 0, 80),
        })
        widgets.corner(self.refs.ticketsRow, theme.radiusSmall)
        widgets.label(self.refs.ticketsRow, "▲", {
            Size = UDim2.new(0, 20, 0, 22),
            Position = UDim2.new(0, 10, 0, 6),
            TextColor3 = theme.green,
            TextSize = 16,
            Font = theme.fontBold,
        })
        self.refs.ticketsValue = widgets.label(self.refs.ticketsRow, "—", {
            Size = UDim2.new(1, -36, 0, 22),
            Position = UDim2.new(0, 32, 0, 4),
            TextSize = 16,
            Font = theme.fontBold,
        })
        self.refs.ticketsCap = widgets.label(self.refs.ticketsRow, "тикеты", {
            Size = UDim2.new(1, -36, 0, 14),
            Position = UDim2.new(0, 32, 0, 25),
            TextColor3 = theme.muted,
            TextSize = 9,
        })

        local sourceLabel = widgets.label(balanceCard, "источник: —", {
            Size = UDim2.new(1, -24, 0, 14),
            Position = UDim2.new(0, 12, 0, 128),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        self.refs.source = sourceLabel

        local refresh = widgets.button(balanceCard, "Обновить баланс", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(1, -24, 0, 26),
            Position = UDim2.new(0, 12, 0, 148),
            TextSize = 11,
        })
        refresh.MouseButton1Click:Connect(function()
            ctx.refreshNow()
            ctx.notify("Баланс запрошен заново", "info")
        end)

        -- ФАРМ ----------------------------------------------------------------
        local farmCard = widgets.card(scroll, {
            Size = UDim2.new(1, 0, 0, 194),
            Position = UDim2.new(0, 0, 0, 200),
        })
        widgets.cardTitle(farmCard, "ФАРМ")
        self.refs.lastCoins = widgets.statRow(farmCard, "Монет за последнюю игру", {
            Position = UDim2.new(0, 12, 0, 30),
            Size = UDim2.new(1, -24, 0, 18),
        })
        self.refs.lastGems = widgets.statRow(farmCard, "Гемов за последнюю игру", {
            Position = UDim2.new(0, 12, 0, 52),
            Size = UDim2.new(1, -24, 0, 18),
        })
        self.refs.duration = widgets.statRow(farmCard, "Длительность игры", {
            Position = UDim2.new(0, 12, 0, 74),
            Size = UDim2.new(1, -24, 0, 18),
        })
        self.refs.coinsPerHour = widgets.statRow(farmCard, "Монет в час", {
            Position = UDim2.new(0, 12, 0, 96),
            Size = UDim2.new(1, -24, 0, 18),
        })
        self.refs.gemsPerHour = widgets.statRow(farmCard, "Гемов в час", {
            Position = UDim2.new(0, 12, 0, 118),
            Size = UDim2.new(1, -24, 0, 18),
        })
        self.refs.games = widgets.statRow(farmCard, "Игр за сессию", {
            Position = UDim2.new(0, 12, 0, 140),
            Size = UDim2.new(1, -24, 0, 18),
        })
        self.refs.session = widgets.statRow(farmCard, "Всего за сессию", {
            Position = UDim2.new(0, 12, 0, 162),
            Size = UDim2.new(1, -24, 0, 18),
        })

        -- НАСТРОЙКИ ФАРМА ------------------------------------------------------
        local optionsCard = widgets.card(scroll, {
            Size = UDim2.new(1, 0, 0, 222),
            Position = UDim2.new(0, 0, 0, 404),
        })
        widgets.cardTitle(optionsCard, "НАСТРОЙКИ ФАРМА")

        self.refs.ticketsControl = widgets.toggle(optionsCard, "Использовать тикеты", ctx.config.ui.useTickets, function(value)
            ctx.config.ui.useTickets = value
            ctx.saveConfig()
            if not value then
                ctx.state.ticketsKnown = false
            end
            ctx.refreshNow()
            ctx.notify("Тикеты: " .. (value and "учитываются" or "не используются"), "warn")
        end)
        widgets.set(self.refs.ticketsControl.frame, {
            Position = UDim2.new(0, 12, 0, 28),
            Size = UDim2.new(1, -24, 0, 34),
        })

        self.refs.autoPlayControl = widgets.toggle(optionsCard, "Авто-вход в матч из лобби", ctx.config.autoplay.enabled, function(value)
            ctx.config.autoplay.enabled = value
            ctx.saveConfig()
        end)
        widgets.set(self.refs.autoPlayControl.frame, {
            Position = UDim2.new(0, 12, 0, 66),
            Size = UDim2.new(1, -24, 0, 34),
        })

        self.refs.autoAcceptControl = widgets.toggle(optionsCard, "Авто-принятие заказа", ctx.config.autoplay.autoAcceptOrders, function(value)
            ctx.config.autoplay.autoAcceptOrders = value
            ctx.saveConfig()
        end)
        widgets.set(self.refs.autoAcceptControl.frame, {
            Position = UDim2.new(0, 12, 0, 104),
            Size = UDim2.new(1, -24, 0, 34),
        })

        local playNow = widgets.button(optionsCard, "Играть сейчас", {
            BackgroundColor3 = theme.accent,
            Size = UDim2.new(0.5, -18, 0, 30),
            Position = UDim2.new(0, 12, 0, 146),
            TextSize = 11,
        })
        playNow.MouseButton1Click:Connect(function()
            local ok, reason = ctx.autoplay.tryPlay(true)
            if ok then
                ctx.notify("Отправляю в матч…", "success")
            else
                ctx.notify("Не получилось: " .. tostring(reason), "error")
            end
        end)

        local hideButton = widgets.button(optionsCard, "Свернуть в кнопку", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0.5, -18, 0, 30),
            Position = UDim2.new(0.5, 6, 0, 146),
            TextSize = 11,
        })
        hideButton.MouseButton1Click:Connect(function()
            if ctx.minimizeWindow then
                ctx.minimizeWindow()
            end
        end)

        widgets.label(optionsCard, "Тикеты — отдельная валюта TDS. Пока переключатель включён, хаб их читает и показывает; выключи, чтобы не тратить запросы к игре.", {
            Size = UDim2.new(1, -24, 0, 26),
            Position = UDim2.new(0, 12, 0, 184),
            TextWrapped = true,
            TextColor3 = theme.muted,
            TextSize = 9,
        })

        scroll.CanvasSize = UDim2.new(0, 0, 0, 636)
        return scroll
    end

    function self.update(state, tracker)
        if not state or not self.ctx then
            return
        end
        local refs = self.refs
        if not refs.coins then
            return
        end
        local snap = state.snapshot and state:snapshot() or state
        refs.coins.Text = snap.coinsKnown and Util.groupNumber(snap.coins) or "—"
        refs.gems.Text = snap.gemsKnown and Util.groupNumber(snap.gems) or "—"
        refs.coinsCap.Text = "монеты · " .. (snap.coinsKnown and Util.shortNumber(snap.coins) or "?")
        refs.gemsCap.Text = "гемы · " .. (snap.gemsKnown and Util.shortNumber(snap.gems) or "?")

        local useTickets = self.ctx and self.ctx.config.ui.useTickets
        refs.ticketsRow.Visible = useTickets == true
        refs.ticketsValue.Text = snap.ticketsKnown and Util.groupNumber(snap.tickets) or "—"
        refs.ticketsCap.Text = snap.ticketsKnown
            and ("тикеты · " .. Util.shortNumber(snap.tickets))
            or "тикеты · нет данных"

        refs.balanceChip.setText(snap.placeKind == "game" and "в матче"
            or (snap.placeKind == "lobby" and "в лобби" or "место ?"))
        refs.balanceChip.setColor(snap.placeKind == "game" and theme.greenDark
            or (snap.placeKind == "lobby" and Color3.fromRGB(90, 70, 20) or theme.panelAlt))
        refs.source.Text = "источник: " .. tostring(snap.currencySource or "—")

        local stats = tracker.stats()
        local last = stats.lastGame
        local coins = last and last.coins or (stats.inGame and stats.sessionCoins or 0)
        local gems = last and last.gems or (stats.inGame and stats.sessionGems or 0)
        local duration = stats.inGame and stats.elapsed or (last and last.duration or 0)
        refs.lastCoins.setValue(Util.shortNumber(coins), coins > 0 and theme.green or theme.text)
        refs.lastGems.setValue(Util.shortNumber(gems), gems > 0 and theme.green or theme.text)
        refs.duration.setValue(stats.inGame
            and (Util.formatDuration(duration) .. " · идёт")
            or Util.formatDuration(duration))
        refs.coinsPerHour.setValue(Util.shortNumber(stats.perHourCoins))
        refs.gemsPerHour.setValue(Util.shortNumber(stats.perHourGems))
        refs.games.setValue(tostring(stats.gamesTotal))
        refs.session.setValue(Util.shortNumber(stats.coinsTotal) .. " / " .. Util.shortNumber(stats.gemsTotal))
        if refs.ticketsControl and refs.ticketsControl.setValue then
            refs.ticketsControl.setValue(useTickets)
        end
    end

    return self
end

return FarmTab
