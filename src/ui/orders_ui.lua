-- Раздел «Заказы»: подразделы «Создать заказ» и «Активные заказы».
local OrdersUI = {}

OrdersUI.new = function(env)
    env = env or {}
    local theme = env.theme
    local widgets = env.widgets
    local Util = env.util

    local self = { refs = {} }

    local function prefilledCoins(ctx)
        local snap = ctx.state:snapshot()
        return snap.coinsKnown and math.floor(snap.coins) or 0
    end

    local function prefilledGems(ctx)
        local snap = ctx.state:snapshot()
        return snap.gemsKnown and math.floor(snap.gems) or 0
    end

    -- Подраздел «Создать заказ» ---------------------------------------------------
    function self.buildCreate(parent, ctx)
        self.ctx = ctx
        local scroll = widgets.scroll(parent, {
            Size = UDim2.new(1, 0, 1, 0),
        })

        local card = widgets.card(scroll)
        widgets.vlist(card, 6)
        widgets.label(card, "НОВЫЙ ЗАКАЗ", {
            Size = UDim2.new(1, 0, 0, 18),
            TextColor3 = theme.muted,
            TextSize = 11,
            Font = theme.fontBold,
        })

        local body = widgets.frame(card, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 2,
        })
        widgets.create("UIListLayout", {
            Padding = UDim.new(0, 8),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = body,
        })

        local function field(labelText, placeholder, hintText)
            local holder = widgets.frame(body, {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 46),
            })
            widgets.label(holder, labelText, {
                Size = UDim2.new(1, 0, 0, 14),
                TextColor3 = theme.muted,
                TextSize = 11,
            })
            local box = widgets.textBox(holder, placeholder, {
                Size = UDim2.new(1, 0, 0, 28),
                Position = UDim2.new(0, 0, 0, 16),
            })
            return box, holder
        end

        local function pairFields(leftLabel, leftPlaceholder, rightLabel, rightPlaceholder)
            local row = widgets.frame(body, {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 46),
            })
            local function half(x, labelText, placeholder)
                local holder = widgets.frame(row, {
                    BackgroundTransparency = 1,
                    Size = UDim2.new(0.5, -4, 1, 0),
                    Position = UDim2.new(x, 0, 0, 0),
                })
                widgets.label(holder, labelText, {
                    Size = UDim2.new(1, 0, 0, 14),
                    TextColor3 = theme.muted,
                    TextSize = 11,
                })
                return widgets.textBox(holder, placeholder, {
                    Size = UDim2.new(1, 0, 0, 28),
                    Position = UDim2.new(0, 0, 0, 16),
                })
            end
            local left = half(0, leftLabel, leftPlaceholder)
            local right = half(0.5, rightLabel, rightPlaceholder)
            return left, right
        end

        self.refs.name = field("Название заказа", "например: 10k монет за час")
        self.refs.account = field("Ник аккаунта", "ник игрока, для которого фармим")
        self.refs.coinsBefore, self.refs.coinsGoal = pairFields(
            "Монет было до заказа", "0",
            "Монет нужно нафармить", "0"
        )
        self.refs.gemsBefore, self.refs.gemsGoal = pairFields(
            "Гемов было до заказа", "0",
            "Гемов нужно нафармить", "0"
        )

        local previewCard = widgets.frame(body, {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
        })
        widgets.corner(previewCard, theme.radiusSmall)
        widgets.create("UIPadding", {
            PaddingTop = UDim.new(0, 8),
            PaddingBottom = UDim.new(0, 8),
            PaddingLeft = UDim.new(0, 10),
            PaddingRight = UDim.new(0, 10),
            Parent = previewCard,
        })
        widgets.create("UIListLayout", {
            Padding = UDim.new(0, 3),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = previewCard,
        })
        widgets.label(previewCard, "ПРЕДПРОСМОТР", {
            Size = UDim2.new(1, 0, 0, 14),
            TextColor3 = theme.muted,
            TextSize = 10,
            Font = theme.fontBold,
        })
        self.refs.previewStart = widgets.label(previewCard, "Было: —", {
            Size = UDim2.new(1, 0, 0, 16),
            TextSize = 11,
        })
        self.refs.previewGoal = widgets.label(previewCard, "Нафармить: —", {
            Size = UDim2.new(1, 0, 0, 16),
            TextSize = 11,
        })
        self.refs.previewAfter = widgets.label(previewCard, "После фарма: —", {
            Size = UDim2.new(1, 0, 0, 16),
            TextSize = 11,
            TextColor3 = theme.green,
        })
        self.refs.previewWarning = widgets.label(previewCard, "", {
            Size = UDim2.new(1, 0, 0, 16),
            TextSize = 10,
            TextColor3 = theme.yellow,
            TextWrapped = true,
        })

        local actions = widgets.frame(body, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 32),
        })
        local fillButton = widgets.button(actions, "Подставить текущий баланс", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0.5, -4, 1, 0),
            TextSize = 11,
        })
        self.refs.fillButton = fillButton
        fillButton.MouseButton1Click:Connect(function()
            self.refs.coinsBefore.Text = tostring(prefilledCoins(ctx))
            self.refs.gemsBefore.Text = tostring(prefilledGems(ctx))
            local snap = ctx.state:snapshot()
            if self.refs.account.Text == "" and snap.accountName and snap.accountName ~= "?" then
                self.refs.account.Text = snap.accountName
            end
            self.refreshPreview()
        end)

        local createButton = widgets.button(actions, "Создать заказ", {
            BackgroundColor3 = theme.accent,
            Size = UDim2.new(0.5, -4, 1, 0),
            Position = UDim2.new(0.5, 4, 0, 0),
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

        local tips = widgets.label(scroll, "Подсказка: «было до заказа» — баланс на аккаунте перед фармом, «нужно нафармить» — сколько сверху надо получить. После нажатия «Принять заказ» всё заработанное автоматически идёт в счёт заказа.", {
            Size = UDim2.new(1, 0, 0, 44),
            TextWrapped = true,
            TextSize = 10,
            TextColor3 = theme.muted,
        })
        tips.LayoutOrder = 5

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
        }
    end

    function self.resetForm()
        if not self.refs.name then
            return
        end
        self.refs.name.Text = ""
        self.refs.coinsGoal.Text = ""
        self.refs.gemsGoal.Text = ""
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

        self.refs.previewStart.Text = ("Было: %s ● / %s ◆")
            :format(Util.shortNumber(coinsBefore), Util.shortNumber(gemsBefore))
        self.refs.previewGoal.Text = ("Нафармить: %s ● / %s ◆")
            :format(Util.shortNumber(coinsGoal), Util.shortNumber(gemsGoal))
        self.refs.previewAfter.Text = ("После фарма: %s ● / %s ◆")
            :format(Util.shortNumber(coinsBefore + coinsGoal), Util.shortNumber(gemsBefore + gemsGoal))

        local warnings = {}
        if coinsGoal <= 0 and gemsGoal <= 0 then
            warnings[#warnings + 1] = "Укажи, сколько нафармить."
        end
        if self.ctx then
            local snap = self.ctx.state:snapshot()
            if snap.coinsKnown and coinsBefore > 0 and snap.coins > coinsBefore + 1 then
                warnings[#warnings + 1] = "Текущий баланс больше «было» — возможно, фарм уже идёт."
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
        local toolbar = widgets.frame(holder, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 28),
        })
        local title = widgets.label(toolbar, "ЗАКАЗЫ", {
            Size = UDim2.new(0.6, 0, 1, 0),
            TextColor3 = theme.muted,
            TextSize = 11,
            Font = theme.fontBold,
        })
        self.refs.count = title
        local sortButton = widgets.button(toolbar, "Удалить завершённые", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0, 160, 1, 0),
            Position = UDim2.new(1, -160, 0, 0),
            TextSize = 11,
        })
        sortButton.MouseButton1Click:Connect(function()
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
            Size = UDim2.new(1, 0, 1, -34),
            Position = UDim2.new(0, 0, 0, 34),
        })
        self.refs.scroll = scroll
        self.render(ctx)
        return holder
    end

    function self.render(ctx)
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
            local empty = widgets.card(scroll)
            widgets.label(empty, "Заказов пока нет. Создай первый во вкладке «Создать заказ».", {
                Size = UDim2.new(1, 0, 0, 34),
                TextWrapped = true,
                TextSize = 12,
                TextColor3 = theme.muted,
            })
            self.refs.count.Text = "ЗАКАЗЫ · 0"
            return
        end

        local done, active, other = 0, 0, 0
        for _, order in ipairs(orders) do
            if order.status == "done" then
                done = done + 1
            elseif order.status == "active" then
                active = active + 1
            else
                other = other + 1
            end
        end
        self.refs.count.Text = ("ЗАКАЗЫ · %d (активных %d, готово %d)"):format(#orders, active, done)

        for index, order in ipairs(orders) do
            self.renderCard(scroll, ctx, order, index)
        end
    end

    function self.renderCard(scroll, ctx, order, index)
        local percent = ctx.orders.progress(order)
        local isDone = order.status == "done"
        local card = widgets.card(scroll, {
            BackgroundColor3 = isDone and Color3.fromRGB(24, 48, 32) or theme.card,
        })
        card.LayoutOrder = index
        widgets.vlist(card, 6)

        local head = widgets.frame(card, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 22),
            LayoutOrder = -2,
        })
        widgets.label(head, Util.truncate(order.name, 30), {
            Size = UDim2.new(0.62, 0, 1, 0),
            Font = theme.fontBold,
            TextSize = 13,
        })
        local statusChip = widgets.chip(head, self.statusText(order), self.statusColor(order))
        statusChip.Position = UDim2.new(1, -92, 0, 1)
        statusChip.Size = UDim2.new(0, 90, 0, 20)
        statusChip.TextXAlignment = Enum.TextXAlignment.Center

        local accountText = order.account ~= "" and ("аккаунт: " .. order.account) or "аккаунт не указан"
        widgets.label(card, accountText, {
            Size = UDim2.new(1, 0, 0, 16),
            LayoutOrder = -1,
            TextSize = 11,
            TextColor3 = theme.muted,
        })

        local details = widgets.frame(card, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 1,
        })
        widgets.create("UIListLayout", {
            Padding = UDim.new(0, 2),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = details,
        })
        local startValue = widgets.statRow(details, "Было до заказа")
        startValue.setValue(("%s ● / %s ◆"):format(Util.shortNumber(order.coinsBefore), Util.shortNumber(order.gemsBefore)))
        local goalValue = widgets.statRow(details, "Нужно нафармить")
        goalValue.setValue(("%s ● / %s ◆"):format(Util.shortNumber(order.coinsGoal), Util.shortNumber(order.gemsGoal)))
        local earnedValue = widgets.statRow(details, "Нафармлено")
        earnedValue.setValue(
            ("%s ● / %s ◆"):format(Util.shortNumber(order.coinsEarned), Util.shortNumber(order.gemsEarned)),
            isDone and theme.green or theme.text
        )
        local targetValue = widgets.statRow(details, "Должно быть после фарма")
        targetValue.setValue(("%s ● / %s ◆"):format(Util.shortNumber(order.coinsAfter), Util.shortNumber(order.gemsAfter)))
        local remaining = ctx.orders.remaining(order)
        if not isDone then
            local leftValue = widgets.statRow(details, "Осталось")
            leftValue.setValue(("%s ● / %s ◆"):format(Util.shortNumber(remaining.coins), Util.shortNumber(remaining.gems)), theme.yellow)
        end

        local progressHolder = widgets.frame(card, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 20),
            LayoutOrder = 2,
        })

        local percentLabel = widgets.label(progressHolder, string.format("%.0f%%", percent), {
            Size = UDim2.new(0, 44, 1, 0),
            Position = UDim2.new(1, -44, 0, 0),
            TextXAlignment = Enum.TextXAlignment.Right,
            TextSize = 11,
            TextColor3 = isDone and theme.green or theme.text,
            Font = theme.fontBold,
        })
        progressHolder.Visible = true
        local bar = widgets.progress(progressHolder, percent, isDone and theme.green or theme.accent)
        bar.Size = UDim2.new(1, -52, 0, 8)
        bar.Position = UDim2.new(0, 0, 0, 9)

        -- Кнопки -------------------------------------------------------------------
        local buttons = widgets.frame(card, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 30),
            LayoutOrder = 3,
        })
        widgets.create("UIListLayout", {
            Padding = UDim.new(0, 6),
            FillDirection = Enum.FillDirection.Horizontal,
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = buttons,
        })

        local function addButton(text, color, width, onClick)
            local button = widgets.button(buttons, text, {
                BackgroundColor3 = color,
                Size = UDim2.new(width, -6, 1, 0),
                TextSize = 11,
            })
            button.MouseButton1Click:Connect(function()
                onClick()
                ctx.persistOrders()
                ctx.refreshAll()
            end)
            return button
        end

        if isDone then
            addButton("Удалить заказ", theme.panelAlt, 1, function()
                ctx.orders.remove(order.id)
                ctx.notify("Заказ удалён", "info")
            end)
        elseif order.status == "active" then
            addButton("Отменить выполнение", Color3.fromRGB(120, 50, 50), 1, function()
                local ok, err = ctx.orders.cancel(order.id)
                if ok then
                    ctx.notify("Выполнение отменено — новые монеты в заказ не идут", "warn")
                else
                    ctx.notify(tostring(err), "error")
                end
            end)
        else
            local acceptButton = addButton("Принять заказ", theme.accent, 0.5, function()
                local ok, err = ctx.orders.accept(order.id)
                if ok then
                    ctx.notify("Заказ принят — заработок идёт в счёт", "success")
                else
                    ctx.notify(tostring(err), "error")
                end
            end)
            acceptButton.Size = UDim2.new(0.5, -6, 1, 0)
            addButton("Удалить заказ", theme.panelAlt, 0.5, function()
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
            return theme.greenDark
        elseif order.status == "active" then
            return theme.accent
        end
        return theme.panelAlt
    end

    function self.update(state, tracker, ctx)
        if ctx then
            self.ctx = ctx
        end
    end

    return self
end

return OrdersUI
