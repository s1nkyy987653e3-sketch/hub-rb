-- Главное окно: перетаскивание, вкладки, подразделы.
local Window = {}

Window.new = function(env)
    env = env or {}
    local theme = env.theme
    local widgets = env.widgets
    local Util = env.util

    local self = {
        gui = nil,
        root = nil,
        pages = {},
        tabs = {},
        subTabs = {},
        currentTab = nil,
        visible = true,
        built = {},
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

        local root = widgets.frame(gui, {
            BackgroundColor3 = theme.bg,
            BackgroundTransparency = theme.transparency,
            Size = UDim2.new(0, 620, 0, 420),
            Position = UDim2.new(0.5, -310, 0.5, -210),
        })
        widgets.corner(root, UDim.new(0, 12))
        widgets.stroke(root, theme.stroke, 1)
        self.root = root

        -- Заголовок / перетаскивание -------------------------------------------
        local bar = widgets.frame(root, {
            BackgroundColor3 = theme.panel,
            Size = UDim2.new(1, 0, 0, 42),
        })
        widgets.corner(bar, UDim.new(0, 12))
        widgets.label(bar, "TDS HUB", {
            Size = UDim2.new(0, 120, 1, 0),
            Position = UDim2.new(0, 14, 0, 0),
            TextColor3 = theme.accent,
            Font = theme.fontBold,
            TextSize = 15,
        })
        self.versionLabel = widgets.label(bar, "v—", {
            Size = UDim2.new(0, 80, 1, 0),
            Position = UDim2.new(0, 118, 0, 0),
            TextColor3 = theme.muted,
            TextSize = 11,
        })
        local close = widgets.button(bar, "✕", {
            BackgroundColor3 = Color3.fromRGB(80, 40, 46),
            Size = UDim2.new(0, 26, 0, 26),
            Position = UDim2.new(1, -36, 0.5, -13),
            TextSize = 13,
        })
        close.MouseButton1Click:Connect(function()
            self.setVisible(false)
        end)

        local dragArea = widgets.create("TextButton", {
            BackgroundTransparency = 1,
            Text = "",
            Size = UDim2.new(1, -170, 1, 0),
            Position = UDim2.new(0, 0, 0, 0),
            Parent = bar,
        })
        local dragging = false
        local dragStart, startPos
        dragArea.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                dragStart = input.Position
                startPos = root.Position
            end
        end)
        dragArea.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)
        widgets.create("UIScale", { Scale = 1, Parent = root })
        if type(game) == "userdata" or type(game) == "table" then
            pcall(function()
                game:GetService("UserInputService").InputChanged:Connect(function(input)
                    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
                        or input.UserInputType == Enum.UserInputType.Touch) then
                        local delta = input.Position - dragStart
                        root.Position = UDim2.new(
                            startPos.X.Scale, startPos.X.Offset + delta.X,
                            startPos.Y.Scale, startPos.Y.Offset + delta.Y
                        )
                    end
                end)
            end)
        end

        -- Левое меню -----------------------------------------------------------
        local sidebar = widgets.frame(root, {
            BackgroundColor3 = theme.panel,
            Size = UDim2.new(0, 132, 1, -54),
            Position = UDim2.new(0, 8, 0, 46),
        })
        widgets.corner(sidebar, theme.radius)
        widgets.create("UIListLayout", {
            Padding = UDim.new(0, 6),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = sidebar,
        })
        widgets.create("UIPadding", {
            PaddingTop = UDim.new(0, 8),
            PaddingBottom = UDim.new(0, 8),
            PaddingLeft = UDim.new(0, 8),
            PaddingRight = UDim.new(0, 8),
            Parent = sidebar,
        })

        local content = widgets.frame(root, {
            BackgroundColor3 = theme.panelAlt,
            BackgroundTransparency = 0.3,
            Size = UDim2.new(1, -156, 1, -54),
            Position = UDim2.new(0, 148, 0, 46),
        })
        widgets.corner(content, theme.radius)
        widgets.create("UIPadding", {
            PaddingTop = UDim.new(0, 10),
            PaddingBottom = UDim.new(0, 10),
            PaddingLeft = UDim.new(0, 10),
            PaddingRight = UDim.new(0, 10),
            Parent = content,
        })
        self.content = content

        local subBar = widgets.frame(content, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 28),
        })
        widgets.create("UIListLayout", {
            FillDirection = Enum.FillDirection.Horizontal,
            Padding = UDim.new(0, 6),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = subBar,
        })
        self.subBar = subBar

        local pageHolder = widgets.frame(content, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 1, -34),
            Position = UDim2.new(0, 0, 0, 34),
        })
        self.pageHolder = pageHolder

        -- Кнопки вкладок -------------------------------------------------------
        local tabOrder = { { id = "farm", label = "Фарм" }, { id = "orders", label = "Заказы" }, { id = "settings", label = "Настройки" } }
        for index, tab in ipairs(tabOrder) do
            local button = widgets.button(sidebar, tab.label, {
                BackgroundColor3 = theme.panelAlt,
                Size = UDim2.new(1, 0, 0, 34),
                TextSize = 13,
                LayoutOrder = index,
            })
            button.MouseButton1Click:Connect(function()
                self.showTab(tab.id)
            end)
            self.tabs[tab.id] = button
        end

        self.versionLabel.Text = "v" .. tostring(ctx.version)

        -- Сборка страниц -------------------------------------------------------
        self.pages.farm = widgets.frame(pageHolder, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 1, 0),
        })
        self.pages.orders = widgets.frame(pageHolder, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 1, 0),
        })
        self.pages.settings = widgets.frame(pageHolder, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 1, 0),
        })

        self.farmPage = env.farmTab.build(self.pages.farm, ctx)
        self.buildOrders(ctx)
        self.settingsPage = env.settingsTab.build(self.pages.settings, ctx)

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
        self.createPage = env.ordersTab.buildCreate(self.subPages.create, ctx)
        self.listPage = env.ordersTab.buildList(self.subPages.list, ctx)
        self.ordersTab = env.ordersTab
    end

    function self.buildSubTabs()
        for _, child in ipairs(self.subBar:GetChildren()) do
            if child:IsA("TextButton") then
                child:Destroy()
            end
        end
        if self.currentTab ~= "orders" then
            return
        end
        local defs = {
            { id = "create", label = "Создать заказ" },
            { id = "list", label = "Активные заказы" },
        }
        self.subTabs = {}
        for index, def in ipairs(defs) do
            local button = widgets.button(self.subBar, def.label, {
                BackgroundColor3 = theme.panelAlt,
                Size = UDim2.new(0, 130, 1, 0),
                TextSize = 11,
                LayoutOrder = index,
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
        self.subBar.Visible = (id == "orders")
        if id == "orders" then
            self.buildSubTabs()
        end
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

    function self.refresh(state, tracker)
        if not self.gui or not self.visible then
            return
        end
        pcall(function()
            if self.currentTab == "farm" and env.farmTab.update then
                env.farmTab.update(state, tracker)
            end
            if self.currentTab == "settings" and env.settingsTab.update then
                env.settingsTab.update(state, self.ctx)
            end
        end)
    end

    return self
end

return Window
