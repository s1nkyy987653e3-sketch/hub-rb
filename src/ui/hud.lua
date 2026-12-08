-- Маленький HUD на экране: монеты, гемы, статус заказа, кнопка открытия окна.
-- Именно его клиент называет «меню второе» — оно обновляется само.
local Hud = {}

Hud.new = function(env)
    env = env or {}
    local theme = env.theme
    local widgets = env.widgets
    local Util = env.util

    local self = {
        gui = nil,
        labels = {},
        visible = true,
    }

    local function parentGui()
        local api = env.api
        if not api then
            return nil
        end
        local player = api.localPlayer()
        if not player then
            return nil
        end
        local ok, gui = pcall(function()
            return player:WaitForChild("PlayerGui", 10)
        end)
        if ok and gui then
            return gui
        end
        return api.resolvePath(player, "PlayerGui")
    end

    function self.build()
        if self.gui then
            return self.gui
        end
        local guiParent = parentGui()
        if not guiParent then
            Util.warn("HUD: PlayerGui не найден")
            return nil
        end
        local gui = widgets.create("ScreenGui", {
            Name = "TDSHubHud",
            ResetOnSpawn = false,
            IgnoreGuiInset = true,
            DisplayOrder = 99999,
            Parent = guiParent,
        })
        self.gui = gui

        local panel = widgets.frame(gui, {
            BackgroundColor3 = theme.panel,
            BackgroundTransparency = theme.transparency,
            Size = UDim2.new(0, 230, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Position = UDim2.new(0, 16, 0, 16),
        })
        widgets.corner(panel, theme.radius)
        widgets.stroke(panel, theme.stroke, 1)
        widgets.create("UIPadding", {
            PaddingTop = UDim.new(0, 10),
            PaddingBottom = UDim.new(0, 10),
            PaddingLeft = UDim.new(0, 12),
            PaddingRight = UDim.new(0, 12),
            Parent = panel,
        })
        widgets.create("UIListLayout", {
            Padding = UDim.new(0, 4),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = panel,
        })

        local titleRow = widgets.frame(panel, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 20),
            LayoutOrder = 1,
        })
        widgets.label(titleRow, "TDS HUB", {
            Size = UDim2.new(0.6, 0, 1, 0),
            TextColor3 = theme.accent,
            Font = theme.fontBold,
            TextSize = 13,
        })
        local status = widgets.label(titleRow, "ожидание", {
            Size = UDim2.new(0.4, 0, 1, 0),
            Position = UDim2.new(0.6, 0, 0, 0),
            TextXAlignment = Enum.TextXAlignment.Right,
            TextColor3 = theme.muted,
            TextSize = 11,
        })
        self.labels.status = status

        local function moneyRow(order, icon, color, initial)
            local row = widgets.frame(panel, {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 24),
                LayoutOrder = order,
            })
            widgets.label(row, icon, {
                Size = UDim2.new(0, 16, 1, 0),
                TextColor3 = color,
                TextSize = 15,
                Font = theme.fontBold,
            })
            local value = widgets.label(row, initial, {
                Size = UDim2.new(1, -20, 1, 0),
                Position = UDim2.new(0, 20, 0, 0),
                TextSize = 15,
                Font = theme.fontBold,
            })
            return value
        end

        self.labels.coins = moneyRow(2, "●", theme.yellow, "0")
        self.labels.gems = moneyRow(3, "◆", theme.blue, "0")
        self.labels.tickets = moneyRow(4, "▲", theme.green, "0")
        self.labels.ticketsRow = self.labels.tickets.Parent

        local sourceRow = widgets.frame(panel, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 16),
            LayoutOrder = 4,
        })
        self.labels.source = widgets.label(sourceRow, "источник: —", {
            Size = UDim2.new(1, 0, 1, 0),
            TextColor3 = theme.muted,
            TextSize = 10,
        })

        self.labels.game = widgets.label(panel, "матч: —", {
            Size = UDim2.new(1, 0, 0, 18),
            TextColor3 = theme.muted,
            TextSize = 11,
            LayoutOrder = 5,
        })

        self.labels.order = widgets.label(panel, "заказ: не принят", {
            Size = UDim2.new(1, 0, 0, 18),
            TextColor3 = theme.muted,
            TextSize = 11,
            TextWrapped = true,
            LayoutOrder = 6,
        })

        self.progress = widgets.progress(panel, 0, theme.accent)
        self.progress.LayoutOrder = 7
        self.progress.Visible = false

        local openButton = widgets.button(panel, "Открыть меню  [RShift]", {
            BackgroundColor3 = theme.accent,
            Size = UDim2.new(1, 0, 0, 26),
            TextSize = 12,
            LayoutOrder = 8,
        })
        openButton.MouseButton1Click:Connect(function()
            if env.onOpenWindow then
                pcall(env.onOpenWindow)
            end
        end)

        return gui
    end

    function self.setVisible(state)
        self.visible = state and true or false
        if self.gui then
            pcall(function()
                self.gui.Enabled = self.visible
            end)
        end
    end

    function self.toggle()
        self.setVisible(not self.visible)
        return self.visible
    end

    function self.destroy()
        if self.gui then
            pcall(function()
                self.gui:Destroy()
            end)
            self.gui = nil
        end
    end

    -- Обновление данных на экране.
    function self.update(state, tracker, orderInfo)
        if not self.gui then
            return
        end
        local snap = state.snapshot and state:snapshot() or state
        pcall(function()
            self.labels.coins.Text = snap.coinsKnown and Util.shortNumber(snap.coins) or "—"
            self.labels.gems.Text = snap.gemsKnown and Util.shortNumber(snap.gems) or "—"
            if self.labels.ticketsRow then
                local useTickets = env.config and env.config.ui and env.config.ui.useTickets
                self.labels.ticketsRow.Visible = useTickets == true
            end
            self.labels.tickets.Text = snap.ticketsKnown and Util.shortNumber(snap.tickets) or "—"
            self.labels.source.Text = "источник: " .. tostring(snap.currencySource or "—")
            local placeText = snap.placeKind == "game" and "в матче"
                or (snap.placeKind == "lobby" and "в лобби" or "место: неизвестно")
            self.labels.status.Text = placeText
            self.labels.status.TextColor3 = snap.placeKind == "game" and theme.green
                or (snap.placeKind == "lobby" and theme.yellow or theme.muted)
            if tracker then
                local stats = tracker.stats()
                if stats.inGame then
                    self.labels.game.Text = ("матч: %s · %s/%s"):format(
                        Util.formatDuration(stats.elapsed),
                        Util.shortNumber(stats.sessionCoins),
                        Util.shortNumber(stats.sessionGems)
                    )
                elseif stats.lastGame then
                    self.labels.game.Text = ("прошлая игра: %s · %s"):format(
                        Util.formatDuration(stats.lastGame.duration),
                        Util.shortNumber(stats.lastGame.coins)
                    )
                else
                    self.labels.game.Text = "матч: —"
                end
            end
            if orderInfo then
                self.labels.order.Text = orderInfo.text
                self.labels.order.TextColor3 = orderInfo.color or theme.muted
                if orderInfo.percent and orderInfo.percent > 0 and orderInfo.percent < 100 then
                    self.progress.Visible = true
                    self.progress.setPercent(orderInfo.percent, orderInfo.color or theme.accent)
                else
                    self.progress.Visible = orderInfo.percent == 100
                    self.progress.setPercent(orderInfo.percent or 0, theme.green)
                end
            end
        end)
    end

    return self
end

return Hud
