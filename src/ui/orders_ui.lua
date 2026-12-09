-- Раздел «Заказы»: подразделы «Создать заказ» и «Активные заказы».
-- Все размеры явные: карточки не зависят от AutomaticSize.
local OrdersUI = {}

OrdersUI.new = function(env)
    env = env or {}
    local theme = env.theme
    local widgets = env.widgets
    local Util = env.util

    local self = { refs = {} }

    local CARD_HEIGHT = 214
    local CARD_GAP = 8

    -- Подраздел «Создать заказ» ---------------------------------------------------
    function self.buildCreate(parent, ctx)
        self.ctx = ctx
        local scroll = widgets.scroll(parent, {
            Size = UDim2.new(1, 0, 1, 0),
        })
        self.refs.createScroll = scroll

        local card = widgets.card(scroll, {
            Size = UDim2.new(1, 0, 0, 364),
            Position = UDim2.new(0, 0, 0, 0),
        })
        widgets.cardTitle(card, "НОВЫЙ ЗАКАЗ")

        local function caption(text, x, y, width)
            return widgets.label(card, text, {
                Size = UDim2.new(width or 1, width and -24 or -24, 0, 12),
                Position = UDim2.new(0, x, 0, y),
                TextColor3 = theme.muted,
                TextSize = 10,
            })
        end

        caption("Название заказа", 12, 28, 1)
        self.refs.name = widgets.textBox(card, "например: 10k монет за час", {
            Size = UDim2.new(1, -24, 0, 26),
            Position = UDim2.new(0, 12, 0, 42),
        })

        caption("Ник аккаунта", 12, 72, 1)
        self.refs.account = widgets.textBox(card, "ник игрока, для которого фармим", {
            Size = UDim2.new(1, -24, 0, 26),
            Position = UDim2.new(0, 12, 0, 86),
        })

        widgets.label(card, "Монет было до заказа", {
            Size = UDim2.new(0.5, -18, 0, 12),
            Position = UDim2.new(0, 12, 0, 116),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        widgets.label(card, "Монет нужно нафармить", {
            Size = UDim2.new(0.5, -18, 0, 12),
            Position = UDim2.new(0.5, 6, 0, 116),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        self.refs.coinsBefore = widgets.textBox(card, "0", {
            Size = UDim2.new(0.5, -18, 0, 26),
            Position = UDim2.new(0, 12, 0, 130),
        })
        self.refs.coinsGoal = widgets.textBox(card, "0", {
            Size = UDim2.new(0.5, -18, 0, 26),
            Position = UDim2.new(0.5, 6, 0, 130),
        })

        widgets.label(card, "Гемов было до заказа", {
            Size = UDim2.new(0.5, -18, 0, 12),
            Position = UDim2.new(0, 12, 0, 160),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        widgets.label(card, "Гемов нужно нафармить", {
            Size = UDim2.new(0.5, -18, 0, 12),
            Position = UDim2.new(0.5, 6, 0, 160),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        self.refs.gemsBefore = widgets.textBox(card, "0", {
            Size = UDim2.new(0.5, -18, 0, 26),
            Position = UDim2.new(0, 12, 0, 174),
        })
        self.refs.gemsGoal = widgets.textBox(card, "0", {
            Size = UDim2.new(0.5, -18, 0, 26),
            Position = UDim2.new(0.5, 6, 0, 174),
        })

        widgets.label(card, "Уровни: было до заказа", {
            Size = UDim2.new(0.5, -18, 0, 12),
            Position = UDim2.new(0, 12, 0, 204),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        widgets.label(card, "Уровней нужно нафармить", {
            Size = UDim2.new(0.5, -18, 0, 12),
            Position = UDim2.new(0.5, 6, 0, 204),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        self.refs.levelsBefore = widgets.textBox(card, "0", {
            Size = UDim2.new(0.5, -18, 0, 26),
            Position = UDim2.new(0, 12, 0, 218),
        })
        self.refs.levelsGoal = widgets.textBox(card, "0", {
            Size = UDim2.new(0.5, -18, 0, 26),
            Position = UDim2.new(0.5, 6, 0, 218),
        })

        -- Предпросмотр ---------------------------------------------------------
        local preview = widgets.frame(card, {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(1, -24, 0, 64),
            Position = UDim2.new(0, 12, 0, 250),
        })
        widgets.corner(preview, theme.radiusSmall)
        self.refs.previewStart = widgets.label(preview, "Было: —", {
            Size = UDim2.new(1, -16, 0, 16),
            Position = UDim2.new(0, 8, 0, 6),
            TextSize = 10,
        })
        self.refs.previewGoal = widgets.label(preview, "Нафармить: —", {
            Size = UDim2.new(1, -16, 0, 16),
            Position = UDim2.new(0, 8, 0, 22),
            TextSize = 10,
        })
        self.refs.previewAfter = widgets.label(preview, "После фарма: —", {
            Size = UDim2.new(1, -16, 0, 16),
            Position = UDim2.new(0, 8, 0, 38),
            TextSize = 10,
            TextColor3 = theme.green,
        })
        self.refs.previewWarning = widgets.label(preview, "", {
            Size = UDim2.new(1, -16, 0, 14),
            Position = UDim2.new(0, 8, 0, 52),
            TextSize = 9,
            TextColor3 = theme.yellow,
        })

        local fillButton = widgets.button(card, "Подставить текущий баланс", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0.5, -18, 0, 30),
            Position = UDim2.new(0, 12, 0, 322),
            TextSize = 10,
        })
        fillButton.MouseButton1Click:Connect(function()
            local snap = ctx.state.snapshot()
            self.refs.coinsBefore.Text = snap.coinsKnown and tostring(math.floor(snap.coins)) or "0"
            self.refs.gemsBefore.Text = snap.gemsKnown and tostring(math.floor(snap.gems)) or "0"
            if self.refs.account.Text == "" and snap.accountName and snap.accountName ~= "?" then
                self.refs.account.Text = snap.accountName
            end
            self.refreshPreview()
        end)

        local createButton = widgets.button(card, "Создать заказ", {
            BackgroundColor3 = theme.accent,
            Size = UDim2.new(0.5, -18, 0, 30),
            Position = UDim2.new(0.5, 6, 0, 322),
            TextSize = 11,
        })
        createButton.MouseButton1Click:Connect(function()
            local payload = self.readForm(ctx)
            local order, err = ctx.orders.create(payload)
            if not order then
                ctx.notify(tostring(err), "error")
                return
            end
            ctx.persistOrders()
            ctx.notify(string.format("Заказ «%s» создан", order.name), "success")
            self.resetForm()
            ctx.refreshAll()
            if ctx.showOrdersList then
                ctx.showOrdersList()
            end
        end)

        for _, box in ipairs({
            self.refs.coinsBefore, self.refs.gemsBefore,
            self.refs.coinsGoal, self.refs.gemsGoal,
        }) do
            box:GetPropertyChangedSignal("Text"):Connect(function()
                self.refreshPreview()
            end)
        end

        local tipsCard = widgets.card(scroll, {
            Size = UDim2.new(1, 0, 0, 66),
            Position = UDim2.new(0, 0, 0, 372),
        })
        widgets.label(tipsCard, "«Было до заказа» — баланс аккаунта перед фармом, «нужно нафармить» — сколько сверху получить. После «Принять заказ» всё заработанное автоматически идёт в зачёт заказа, даже если играть матч за матчем без выхода в лобби.", {
            Size = UDim2.new(1, -24, 0, 54),
            Position = UDim2.new(0, 12, 0, 6),
            TextWrapped = true,
            TextSize = 10,
            TextColor3 = theme.muted,
        })

        scroll.CanvasSize = UDim2.new(0, 0, 0, 446)
        self.refreshPreview()
        return scroll
    end

    function self.readForm(ctx)
        local function numOf(box)
            return Util.parseNumberText(box and box.Text or "0")
        end
        return {
            name = self.refs.name.Text,
            account = self.refs.account.Text,
            coinsBefore = numOf(self.refs.coinsBefore),
            gemsBefore = numOf(self.refs.gemsBefore),
            coinsGoal = numOf(self.refs.coinsGoal),
            gemsGoal = numOf(self.refs.gemsGoal),
            levelsBefore = numOf(self.refs.levelsBefore),
            levelsGoal = numOf(self.refs.levelsGoal),
        }
    end

    function self.resetForm()
        if not self.refs.name then
            return
        end
        self.refs.name.Text = ""
        self.refs.coinsGoal.Text = ""
        self.refs.gemsGoal.Text = ""
        self.refs.levelsGoal.Text = ""
        self.refreshPreview()
    end

    function self.refreshPreview()
        if not self.refs.previewStart then
            return
        end
        local function numOf(box)
            return Util.parseNumberText(box and box.Text or "0")
        end
        local coinsBefore = numOf(self.refs.coinsBefore)
        local gemsBefore = numOf(self.refs.gemsBefore)
        local coinsGoal = numOf(self.refs.coinsGoal)
        local gemsGoal = numOf(self.refs.gemsGoal)
        local levelsBefore = numOf(self.refs.levelsBefore)
        local levelsGoal = numOf(self.refs.levelsGoal)

        self.refs.previewStart.Text = string.format("Было: %s монет / %s гемов",
            Util.shortNumber(coinsBefore), Util.shortNumber(gemsBefore))
        self.refs.previewGoal.Text = string.format("Нафармить: %s монет / %s гемов",
            Util.shortNumber(coinsGoal), Util.shortNumber(gemsGoal))
        local suffix = ""
        if levelsGoal > 0 then
            suffix = string.format(" / %s ур.", Util.shortNumber(levelsBefore + levelsGoal))
        end
        self.refs.previewAfter.Text = string.format("После фарма: %s монет / %s гемов%s",
            Util.shortNumber(coinsBefore + coinsGoal), Util.shortNumber(gemsBefore + gemsGoal), suffix)

        local warnings = {}
        if coinsGoal <= 0 and gemsGoal <= 0 and levelsGoal <= 0 then
            warnings[#warnings + 1] = "Укажи цель: монеты, гемы или уровни."
        end
        if self.ctx then
            local snap = self.ctx.state:snapshot()
            if snap.coinsKnown and coinsBefore > 0 and snap.coins > coinsBefore + 1 then
                warnings[#warnings + 1] = "Текущий баланс больше «было» — вероятно, фарм уже идёт."
            end
        end
        self.refs.previewWarning.Text = table.concat(warnings, " ")
    end

    -- Подраздел «Активные заказы» -------------------------------------------------
    function self.buildList(parent, ctx)
        self.ctx = ctx
        local holder = widgets.frame(parent, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 1, 0),
        })

        self.refs.count = widgets.label(holder, "ЗАКАЗЫ · 0", {
            Size = UDim2.new(0.5, 0, 0, 26),
            Position = UDim2.new(0, 2, 0, 0),
            TextColor3 = theme.muted,
            TextSize = 10,
            Font = theme.fontBold,
        })

        local clearButton = widgets.button(holder, "Удалить завершённые", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0, 150, 0, 26),
            Position = UDim2.new(1, -150, 0, 0),
            TextSize = 10,
        })
        clearButton.MouseButton1Click:Connect(function()
            local removed = 0
            for _, order in ipairs(ctx.orders.list()) do
                if order.status == "done" then
                    ctx.orders.remove(order.id)
                    removed = removed + 1
                end
            end
            if removed > 0 then
                ctx.persistOrders()
                ctx.notify(string.format("Удалено завершённых: %d", removed), "info")
                ctx.refreshAll()
            else
                ctx.notify("Завершённых заказов нет", "info")
            end
        end)

        local scroll = widgets.scroll(holder, {
            Size = UDim2.new(1, 0, 1, -32),
            Position = UDim2.new(0, 0, 0, 32),
        })
        self.refs.scroll = scroll
        self.render(ctx)
        return holder
    end

    function self.render(ctx)
        ctx = ctx or self.ctx
        if not ctx then
            return
        end
        local scroll = self.refs.scroll
        if not scroll then
            return
        end
        for _, child in ipairs(scroll:GetChildren()) do
            if child:IsA("Frame") then
                child:Destroy()
            end
        end

        local orders = ctx.orders.list()
        if #orders == 0 then
            local empty = widgets.card(scroll, {
                Size = UDim2.new(1, 0, 0, 56),
                Position = UDim2.new(0, 0, 0, 0),
            })
            widgets.label(empty, "Заказов пока нет.\nСоздай первый во вкладке «Создать заказ».", {
                Size = UDim2.new(1, -24, 1, 0),
                Position = UDim2.new(0, 12, 0, 0),
                TextWrapped = true,
                TextSize = 11,
                TextColor3 = theme.muted,
            })
            self.refs.count.Text = "ЗАКАЗЫ · 0"
            scroll.CanvasSize = UDim2.new(0, 0, 0, 60)
            return
        end

        local done, active = 0, 0
        for _, order in ipairs(orders) do
            if order.status == "done" then
                done = done + 1
            elseif order.status == "active" then
                active = active + 1
            end
        end
        self.refs.count.Text = string.format("ЗАКАЗЫ · %d (активных %d, готово %d)", #orders, active, done)

        for index, order in ipairs(orders) do
            self.renderCard(scroll, ctx, order, index)
        end
        local total = #orders * (CARD_HEIGHT + CARD_GAP)
        scroll.CanvasSize = UDim2.new(0, 0, 0, total)
    end

    function self.renderCard(scroll, ctx, order, index)
        local percent = ctx.orders.progress(order)
        local isDone = order.status == "done"
        local card = widgets.card(scroll, {
            BackgroundColor3 = isDone and Color3.fromRGB(22, 52, 34) or theme.card,
            Size = UDim2.new(1, 0, 0, CARD_HEIGHT),
            Position = UDim2.new(0, 0, 0, (index - 1) * (CARD_HEIGHT + CARD_GAP)),
        })

        -- Шапка
        widgets.label(card, Util.truncate(order.name, 26), {
            Size = UDim2.new(1, -110, 0, 18),
            Position = UDim2.new(0, 12, 0, 8),
            Font = theme.fontBold,
            TextSize = 13,
        })
        local statusChip = widgets.chip(card, self.statusText(order), self.statusColor(order))
        widgets.set(statusChip.frame, {
            Size = UDim2.new(0, 92, 0, 18),
            Position = UDim2.new(1, -104, 0, 8),
            TextXAlignment = Enum.TextXAlignment.Center,
        })

        widgets.label(card, order.account ~= "" and ("аккаунт: " .. order.account) or "аккаунт не указан", {
            Size = UDim2.new(1, -24, 0, 14),
            Position = UDim2.new(0, 12, 0, 28),
            TextSize = 10,
            TextColor3 = theme.muted,
        })

        local rows = {
            { key = "start", title = "Было до заказа", y = 46 },
            { key = "goal", title = "Нужно нафармить", y = 64 },
            { key = "earned", title = "Нафармлено", y = 82 },
            { key = "after", title = "Должно быть после фарма", y = 100 },
            { key = "left", title = "Осталось", y = 118 },
        }
        local rowRefs = {}
        for _, row in ipairs(rows) do
            rowRefs[row.key] = widgets.statRow(card, row.title, {
                Position = UDim2.new(0, 12, 0, row.y),
                Size = UDim2.new(1, -24, 0, 16),
            })
        end
        local function withLevels(coins, gems, levels)
            if (levels or 0) > 0 then
                return string.format("%s / %s / %s ур.",
                    Util.shortNumber(coins), Util.shortNumber(gems), Util.shortNumber(levels))
            end
            return string.format("%s / %s", Util.shortNumber(coins), Util.shortNumber(gems))
        end
        rowRefs.start.setValue(withLevels(order.coinsBefore, order.gemsBefore, order.levelsBefore))
        rowRefs.goal.setValue(withLevels(order.coinsGoal, order.gemsGoal, order.levelsGoal))
        rowRefs.earned.setValue(withLevels(order.coinsEarned, order.gemsEarned, order.levelsEarned),
            isDone and theme.green or theme.text)
        rowRefs.after.setValue(withLevels(order.coinsAfter, order.gemsAfter, order.levelsAfter))
        local remaining = ctx.orders.remaining(order)
        rowRefs.left.setValue(withLevels(remaining.coins, remaining.gems, remaining.levels), theme.yellow)
        widgets.set(rowRefs.left.frame, { Visible = not isDone })

        -- Прогресс
        local percentLabel = widgets.label(card, isDone and "выполнено" or string.format("%.0f%%", percent), {
            Size = UDim2.new(0, 90, 0, 14),
            Position = UDim2.new(1, -102, 0, 140),
            TextXAlignment = Enum.TextXAlignment.Right,
            TextSize = 10,
            TextColor3 = isDone and theme.green or theme.text,
            Font = theme.fontBold,
        })
        local bar = widgets.progress(card, percent, isDone and theme.green or theme.accent)
        bar.setSize(UDim2.new(1, -114, 0, 8), UDim2.new(0, 12, 0, 157))

        -- Кнопки
        local buttons = widgets.frame(card, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, -24, 0, 28),
            Position = UDim2.new(0, 12, 0, 176),
        })

        local function addButton(text, color, x, width, onClick)
            local button = widgets.button(buttons, text, {
                BackgroundColor3 = color,
                Size = UDim2.new(width, 0, 1, 0),
                Position = UDim2.new(x, 0, 0, 0),
                TextSize = 10,
            })
            button.MouseButton1Click:Connect(function()
                onClick()
                ctx.persistOrders()
                ctx.refreshAll()
            end)
            return button
        end

        if isDone then
            addButton("Удалить заказ", theme.panelAlt, 0, 1, function()
                ctx.orders.remove(order.id)
                ctx.notify("Заказ удалён", "info")
            end)
        elseif order.status == "active" then
            addButton("Отменить выполнение", Color3.fromRGB(110, 46, 52), 0, 1, function()
                local ok, err = ctx.orders.cancel(order.id)
                if ok then
                    ctx.notify("Выполнение отменено — новые монеты в заказ не идут", "warn")
                else
                    ctx.notify(tostring(err), "error")
                end
            end)
        else
            addButton("Принять заказ", theme.accent, 0, 0.5, function()
                local ok, err = ctx.orders.accept(order.id)
                if ok then
                    ctx.notify("Заказ принят — заработок идёт в зачёт", "success")
                else
                    ctx.notify(tostring(err), "error")
                end
            end)
            addButton("Удалить заказ", theme.panelAlt, 0.5, 0.5, function()
                ctx.orders.remove(order.id)
            end)
        end
    end

    function self.statusText(order)
        if order.status == "done" then
            return "выполнено"
        elseif order.status == "active" then
            return "выполняется"
        elseif order.status == "paused" then
            return "на паузе"
        end
        return "не принят"
    end

    function self.statusColor(order)
        if order.status == "done" then
            return Color3.fromRGB(26, 92, 48)
        elseif order.status == "active" then
            return theme.accentDark
        end
        return theme.panelAlt
    end

    return self
end

return OrdersUI
