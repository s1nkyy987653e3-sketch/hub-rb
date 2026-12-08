-- Главное окно: перетаскивание, вкладки, подразделы, сворачивание в кнопку-шарик.
local Window = {}

Window.new = function(env)
    env = env or {}
    local theme = env.theme
    local widgets = env.widgets
    local Util = env.util

    local WIDTH = 640
    local HEIGHT = 520
    local TAB_HEIGHT = 36
    local TAB_GAP = 6
    local TAB_TOP = 8

    local self = {
        gui = nil,
        root = nil,
        pages = {},
        tabs = {},
        subTabs = {},
        currentTab = nil,
        visible = true,
        minimized = false,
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

    -- Перетаскивание любого элемента (окно и кнопка-шарик).
    local function makeDraggable(handle, target, dragButton, getStart)
        local dragging = false
        local dragStart = nil
        local startPos = nil

        handle.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                dragStart = input.Position
                startPos = target.Position
            end
        end)
        handle.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)
        local connection = nil
        local services = env.api and env.api.services()
        local inputService = services and services.userInput
        if not inputService and (type(game) == "userdata" or type(game) == "table") then
            local ok, service = pcall(function()
                return game:GetService("UserInputService")
            end)
            if ok then
                inputService = service
            end
        end
        if inputService then
            pcall(function()
                connection = inputService.InputChanged:Connect(function(input)
                    if not dragging or not dragStart then
                        return
                    end
                    if input.UserInputType ~= Enum.UserInputType.MouseMovement
                        and input.UserInputType ~= Enum.UserInputType.Touch then
                        return
                    end
                    local delta = input.Position - dragStart
                    target.Position = UDim2.new(
                        startPos.X.Scale, startPos.X.Offset + delta.X,
                        startPos.Y.Scale, startPos.Y.Offset + delta.Y
                    )
                end)
            end)
        end
        return function()
            dragging = false
            if connection then
                pcall(function()
                    connection:Disconnect()
                end)
            end
        end
    end

    function self.build(ctx)
        if self.gui then
            return self.gui
        end
        local guiParent = parentGui()
        if not guiParent then
            Util.warn("окно: PlayerGui не найден")
            return nil
        end
        self.ctx = ctx

        local gui = widgets.create("ScreenGui", {
            Name = "TDSHubWindow",
            ResetOnSpawn = false,
            IgnoreGuiInset = true,
            DisplayOrder = 100001,
            Parent = guiParent,
        })
        self.gui = gui

        -- Окно -------------------------------------------------------------------
        local root = widgets.frame(gui, {
            BackgroundColor3 = theme.bg,
            BackgroundTransparency = theme.transparency,
            Size = UDim2.new(0, WIDTH, 0, HEIGHT),
            -- чуть выше центра: в игре снизу часто перекрывают панели
            Position = UDim2.new(0.5, -WIDTH / 2, 0.5, -HEIGHT / 2 - 30),
        })
        widgets.corner(root, UDim.new(0, 12))
        widgets.stroke(root, theme.stroke, 1)
        self.root = root

        -- Шапка: она же ручка перетаскивания.
        local bar = widgets.frame(root, {
            BackgroundColor3 = theme.panel,
            Size = UDim2.new(1, 0, 0, 40),
        })
        widgets.corner(bar, UDim.new(0, 12))
        widgets.label(bar, "TDS HUB", {
            Size = UDim2.new(0, 110, 1, 0),
            Position = UDim2.new(0, 14, 0, 0),
            TextColor3 = theme.accent,
            Font = theme.fontBold,
            TextSize = 15,
        })
        widgets.label(bar, "v" .. tostring(ctx.version), {
            Size = UDim2.new(0, 80, 1, 0),
            Position = UDim2.new(0, 112, 0, 0),
            TextColor3 = theme.muted,
            TextSize = 10,
        })

        local hide = widgets.button(bar, "—", {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(0, 28, 0, 26),
            Position = UDim2.new(1, -70, 0.5, -13),
            TextSize = 14,
        })
        hide.MouseButton1Click:Connect(function()
            self.setMinimized(true)
        end)
        local close = widgets.button(bar, "X", {
            BackgroundColor3 = Color3.fromRGB(84, 40, 48),
            Size = UDim2.new(0, 28, 0, 26),
            Position = UDim2.new(1, -36, 0.5, -13),
            TextSize = 13,
        })
        close.MouseButton1Click:Connect(function()
            self.setVisible(false)
        end)

        local dragHandle = widgets.create("TextButton", {
            BackgroundTransparency = 1,
            Text = "",
            Size = UDim2.new(1, -150, 1, 0),
            Position = UDim2.new(0, 0, 0, 0),
            Parent = bar,
        })
        self.stopDrag = makeDraggable(dragHandle, root, nil)

        -- Боковое меню ----------------------------------------------------------
        local sidebar = widgets.frame(root, {
            BackgroundColor3 = theme.panel,
            Size = UDim2.new(0, 132, 1, -52),
            Position = UDim2.new(0, 8, 0, 46),
        })
        widgets.corner(sidebar, theme.radius)

        local content = widgets.frame(root, {
            BackgroundColor3 = theme.panelAlt,
            BackgroundTransparency = 0.25,
            Size = UDim2.new(1, -156, 1, -52),
            Position = UDim2.new(0, 148, 0, 46),
        })
        widgets.corner(content, theme.radius)
        self.content = content

        local subBar = widgets.frame(content, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, -20, 0, 28),
            Position = UDim2.new(0, 10, 0, 8),
        })
        self.subBar = subBar

        local pageHolder = widgets.frame(content, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, -20, 1, -46),
            Position = UDim2.new(0, 10, 0, 40),
        })
        self.pageHolder = pageHolder

        local tabOrder = {
            { id = "farm", label = "Фарм" },
            { id = "orders", label = "Заказы" },
            { id = "settings", label = "Настройки" },
        }
        for index, tab in ipairs(tabOrder) do
            local button = widgets.button(sidebar, tab.label, {
                BackgroundColor3 = theme.panelAlt,
                Size = UDim2.new(1, -16, 0, TAB_HEIGHT),
                Position = UDim2.new(0, 8, 0, TAB_TOP + (index - 1) * (TAB_HEIGHT + TAB_GAP)),
                TextSize = 13,
            })
            button.MouseButton1Click:Connect(function()
                self.showTab(tab.id)
            end)
            self.tabs[tab.id] = button
        end

        local hint = widgets.label(sidebar, "перетаскивай за шапку\n- свернуть в кнопку\nX - закрыть", {
            Size = UDim2.new(1, -16, 0, 46),
            Position = UDim2.new(0, 8, 1, -54),
            TextSize = 9,
            TextColor3 = theme.muted,
            TextWrapped = true,
            TextYAlignment = Enum.TextYAlignment.Top,
        })

        -- Страницы ---------------------------------------------------------------
        for _, id in ipairs({ "farm", "orders", "settings" }) do
            self.pages[id] = widgets.frame(pageHolder, {
                BackgroundTransparency = 1,
                ClipsDescendants = false,
                Size = UDim2.new(1, 0, 1, 0),
                Visible = false,
            })
        end

        -- Каждая вкладка строится отдельно: если одна упадёт, остальные останутся.
        local function safeBuild(name, fn)
            local ok, err = pcall(fn)
            if not ok then
                Util.warn("не удалось собрать вкладку %s: %s", name, tostring(err))
                local broken = widgets.label(self.pages[name], "Раздел временно недоступен:\n"
                    .. tostring(err), {
                    Size = UDim2.new(1, -24, 0, 60),
                    Position = UDim2.new(0, 12, 0, 12),
                    TextWrapped = true,
                    TextSize = 11,
                    TextColor3 = theme.muted,
                })
                broken.Visible = true
            end
            return ok
        end
        safeBuild("farm", function()
            env.farmTab.build(self.pages.farm, ctx)
        end)
        safeBuild("orders", function()
            self.buildOrders(ctx)
        end)
        safeBuild("settings", function()
            env.settingsTab.build(self.pages.settings, ctx)
        end)

        -- Кнопка-шарик (свёрнутое состояние) -------------------------------------
        local bubble = widgets.create("TextButton", {
            BackgroundColor3 = theme.accent,
            AutoButtonColor = false,
            Text = "",
            Size = UDim2.new(0, 52, 0, 52),
            Position = UDim2.new(0, 16, 0, 120),
            Visible = false,
            Parent = gui,
        })
        widgets.corner(bubble, UDim.new(1, 0))
        widgets.stroke(bubble, Color3.fromRGB(255, 255, 255), 1)
        widgets.label(bubble, "TDS", {
            Size = UDim2.new(1, 0, 1, 0),
            TextColor3 = Color3.fromRGB(255, 255, 255),
            Font = theme.fontBold,
            TextSize = 13,
            TextXAlignment = Enum.TextXAlignment.Center,
        })
        local badge = widgets.label(bubble, "", {
            Size = UDim2.new(0, 22, 0, 14),
            Position = UDim2.new(1, -18, 1, -16),
            TextColor3 = theme.green,
            Font = theme.fontBold,
            TextSize = 9,
            TextXAlignment = Enum.TextXAlignment.Center,
        })
        self.bubbleBadge = badge
        self.bubble = bubble

        -- Кнопку можно и двигать, и нажимать: клик открывает окно только если
        -- её не сдвинули (иначе перетаскивание всегда разворачивало бы меню).
        local dragDistance = 0
        local pressPos = nil
        bubble.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                dragDistance = 0
                pressPos = input.Position
            end
        end)
        bubble.InputChanged:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseMovement
                or input.UserInputType == Enum.UserInputType.Touch then
                if pressPos then
                    local delta = input.Position - pressPos
                    dragDistance = math.max(dragDistance, math.abs(delta.X) + math.abs(delta.Y))
                end
            end
        end)
        bubble.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                pressPos = nil
            end
        end)
        bubble.MouseButton1Click:Connect(function()
            if dragDistance > 6 then
                return
            end
            self.setMinimized(false)
        end)
        self.stopBubbleDrag = makeDraggable(bubble, bubble, nil)

        self.showTab("farm")
        return gui
    end

    function self.buildOrders(ctx)
        local page = self.pages.orders
        self.subPages = {
            create = widgets.frame(page, {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 1, 0),
            }),
            list = widgets.frame(page, {
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 1, 0),
            }),
        }
        env.ordersTab.buildCreate(self.subPages.create, ctx)
        env.ordersTab.buildList(self.subPages.list, ctx)
        self.ordersTab = env.ordersTab
    end

    function self.buildSubTabs()
        for _, child in ipairs(self.subBar:GetChildren()) do
            if child:IsA("TextButton") then
                child:Destroy()
            end
        end
        self.subTabs = {}
        if self.currentTab ~= "orders" then
            return
        end
        local defs = {
            { id = "create", label = "Создать заказ" },
            { id = "list", label = "Активные заказы" },
        }
        for index, def in ipairs(defs) do
            local button = widgets.button(self.subBar, def.label, {
                BackgroundColor3 = theme.panelAlt,
                Size = UDim2.new(0, 138, 1, 0),
                Position = UDim2.new((index - 1) * 0.5, (index - 1) * 6, 0, 0),
                TextSize = 10,
            })
            button.MouseButton1Click:Connect(function()
                self.showSubTab(def.id)
            end)
            self.subTabs[def.id] = button
        end
        self.showSubTab("create")
    end

    function self.showSubTab(id)
        if not self.subPages then
            return
        end
        for name, page in pairs(self.subPages) do
            page.Visible = (name == id)
        end
        for name, button in pairs(self.subTabs) do
            pcall(function()
                button.BackgroundColor3 = (name == id) and theme.accent or theme.panelAlt
            end)
        end
        if id == "list" and self.ordersTab then
            self.ordersTab.render(self.ctx)
        end
    end

    function self.showOrdersList()
        self.setMinimized(false)
        self.showTab("orders")
        self.showSubTab("list")
    end

    function self.showTab(id)
        self.currentTab = id
        for name, page in pairs(self.pages) do
            page.Visible = (name == id)
        end
        for name, button in pairs(self.tabs) do
            pcall(function()
                button.BackgroundColor3 = (name == id) and theme.accent or theme.panelAlt
            end)
        end
        pcall(function()
            self.subBar.Visible = (id == "orders")
        end)
        if id == "orders" then
            local ok, err = pcall(function()
                self.buildSubTabs()
            end)
            if not ok then
                Util.warn("подтабы заказов: %s", tostring(err))
            end
        end
        pcall(function()
            self.refresh(self.ctx and self.ctx.state, self.ctx and self.ctx.tracker)
        end)
    end

    function self.setVisible(state)
        self.visible = state and true or false
        if self.gui then
            pcall(function()
                self.gui.Enabled = self.visible
            end)
        end
    end

    -- Свернуть в кнопку / развернуть обратно.
    function self.setMinimized(state)
        self.minimized = state and true or false
        if self.root then
            pcall(function()
                self.root.Visible = not self.minimized
            end)
        end
        if self.bubble then
            pcall(function()
                self.bubble.Visible = self.minimized
            end)
        end
        if not self.minimized then
            self.setVisible(true)
        end
        return self.minimized
    end

    function self.toggle()
        if self.minimized then
            self.setMinimized(false)
            return true
        end
        self.setVisible(not self.visible)
        return self.visible
    end

    function self.setBubbleText(text)
        if self.bubbleBadge then
            pcall(function()
                self.bubbleBadge.Text = text or ""
            end)
        end
    end

    function self.refresh(state, tracker)
        if not self.gui or not self.visible or self.minimized then
            return
        end
        local ok, err = pcall(function()
            if self.currentTab == "farm" then
                env.farmTab.update(state, tracker)
            elseif self.currentTab == "settings" then
                env.settingsTab.update(state, self.ctx)
            end
        end)
        if not ok then
            Util.warn("обновление вкладки %s: %s", tostring(self.currentTab), tostring(err))
        end
    end

    return self
end

return Window
