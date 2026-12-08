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

    local function panelDraggable(panel)
        local dragging = false
        local startPos = nil
        local pressPos = nil
        panel.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                pressPos = input.Position
                startPos = panel.Position
            end
        end)
        panel.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)
        local api = env.api
        local services = api and api.services()
        local inputService = services and services.userInput
        if inputService then
            pcall(function()
                inputService.InputChanged:Connect(function(input)
                    if not dragging or not pressPos then
                        return
                    end
                    if input.UserInputType ~= Enum.UserInputType.MouseMovement
                        and input.UserInputType ~= Enum.UserInputType.Touch then
                        return
                    end
                    local delta = input.Position - pressPos
                    panel.Position = UDim2.new(
                        startPos.X.Scale, startPos.X.Offset + delta.X,
                        startPos.Y.Scale, startPos.Y.Offset + delta.Y
                    )
                end)
            end)
        end
    end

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
            Size = UDim2.new(0, 216, 0, 168),
            Position = UDim2.new(0, 16, 0, 16),
        })
        widgets.corner(panel, theme.radius)
        self.panel = panel
        self.root = panel
        widgets.stroke(panel, theme.stroke, 1)
        panelDraggable(panel)

        local titleRow = widgets.label(panel, "TDS HUB", {
            Size = UDim2.new(0, 100, 0, 18),
            Position = UDim2.new(0, 10, 0, 6),
            TextColor3 = theme.accent,
            Font = theme.fontBold,
            TextSize = 12,
        })
        local status = widgets.label(panel, "—", {
            Size = UDim2.new(0, 96, 0, 18),
            Position = UDim2.new(1, -106, 0, 6),
            TextXAlignment = Enum.TextXAlignment.Right,
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        self.labels.status = status

        local function moneyRow(y, icon, color, initial)
            widgets.label(panel, icon, {
                Size = UDim2.new(0, 14, 0, 20),
                Position = UDim2.new(0, 10, 0, y),
                TextColor3 = color,
                TextSize = 13,
                Font = theme.fontBold,
            })
            return widgets.label(panel, initial, {
                Size = UDim2.new(1, -34, 0, 20),
                Position = UDim2.new(0, 26, 0, y),
                TextSize = 13,
                Font = theme.fontBold,
            })
        end

        self.labels.coins = moneyRow(24, "●", theme.yellow, "—")
        self.labels.gems = moneyRow(44, "◆", theme.blue, "—")
        self.labels.tickets = moneyRow(64, "▲", theme.green, "—")
        self.labels.ticketsRow = self.labels.tickets.Parent

        self.labels.source = widgets.label(panel, "источник: —", {
            Size = UDim2.new(1, -20, 0, 14),
            Position = UDim2.new(0, 10, 0, 86),
            TextColor3 = theme.muted,
            TextSize = 9,
        })
        self.labels.game = widgets.label(panel, "матч: —", {
            Size = UDim2.new(1, -20, 0, 14),
            Position = UDim2.new(0, 10, 0, 100),
            TextColor3 = theme.muted,
            TextSize = 9,
        })
        self.labels.order = widgets.label(panel, "заказ: не принят", {
            Size = UDim2.new(1, -20, 0, 14),
            Position = UDim2.new(0, 10, 0, 114),
            TextColor3 = theme.muted,
            TextSize = 9,
        })

        self.progress = widgets.progress(panel, 0, theme.accent)
        self.progress.setSize(UDim2.new(1, -20, 0, 6), UDim2.new(0, 10, 0, 130))

        local openButton = widgets.button(panel, "Открыть меню  [RShift]", {
            BackgroundColor3 = theme.accent,
            Size = UDim2.new(1, -20, 0, 22),
            Position = UDim2.new(0, 10, 0, 140),
            TextSize = 10,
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
        if not self.gui or not state then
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
