-- Мок Roblox API: позволяет прогнать собранный релиз в обычном Lua
-- и поймать ошибки UI/логики без запуска игры.
local Mock = {}

local function newSignal(name)
    local signal = { _name = name or "Signal", _handlers = {} }
    function signal:Connect(callback)
        local connection = { _callback = callback, Connected = true }
        table.insert(self._handlers, connection)
        function connection:Disconnect()
            self.Connected = false
            for index, item in ipairs(signal._handlers) do
                if item == self then
                    table.remove(signal._handlers, index)
                    break
                end
            end
        end
        return connection
    end
    function signal:Once(callback)
        return self:Connect(callback)
    end
    function signal:Wait()
        return nil
    end
    function signal:MockFire(...)
        local copy = {}
        for index, item in ipairs(self._handlers) do
            copy[index] = item
        end
        for _, connection in ipairs(copy) do
            if connection.Connected then
                local ok, err = pcall(connection._callback, ...)
                if not ok then
                    Mock.log("signal error " .. self._name .. ": " .. tostring(err))
                end
            end
        end
    end
    return signal
end

Mock.log = function(message)
    Mock.logs[#Mock.logs + 1] = message
end

Mock.newSignal = newSignal

local EVENT_NAMES = {
    MouseButton1Click = true, MouseButton1Down = true, MouseButton1Up = true,
    MouseEnter = true, MouseLeave = true, Activated = true,
    InputBegan = true, InputEnded = true, InputChanged = true,
    FocusLost = true, Focused = true, Changed = true,
    Heartbeat = true, RenderStepped = true, Stepped = true,
    TeleportInitFailed = true, TeleportToPlace = true, GamePlayPaused = true,
    ChildAdded = true, ChildRemoved = true, AncestryChanged = true,
    CharacterAdded = true, PlayerAdded = true, PlayerRemoving = true,
}

local InstanceMethods = {}

function InstanceMethods:FindFirstChild(name, recursive)
    for _, child in ipairs(self._children) do
        if child.Name == name then
            return child
        end
    end
    if recursive then
        for _, child in ipairs(self._children) do
            local found = child:FindFirstChild(name, true)
            if found then
                return found
            end
        end
    end
    return nil
end

function InstanceMethods:FindFirstChildOfClass(className)
    for _, child in ipairs(self._children) do
        if child.ClassName == className then
            return child
        end
    end
    return nil
end

function InstanceMethods:WaitForChild(name, timeout)
    local found = self:FindFirstChild(name)
    return found
end

function InstanceMethods:GetChildren()
    local out = {}
    for index, child in ipairs(self._children) do
        out[index] = child
    end
    return out
end

function InstanceMethods:GetDescendants()
    local out = {}
    local function walk(node)
        for _, child in ipairs(node._children) do
            out[#out + 1] = child
            walk(child)
        end
    end
    walk(self)
    return out
end

function InstanceMethods:IsA(className)
    if self.ClassName == className then
        return true
    end
    if className == "Instance" then
        return true
    end
    if className == "GuiObject" then
        return self.ClassName:find("Button") ~= nil
            or self.ClassName:find("Frame") ~= nil
            or self.ClassName:find("Label") ~= nil
            or self.ClassName == "TextBox"
    end
    if className == "GuiBase2d" then
        return true
    end
    return false
end

function InstanceMethods:Destroy()
    self._destroyed = true
    if self.Parent and self.Parent._children then
        for index, child in ipairs(self.Parent._children) do
            if child == self then
                table.remove(self.Parent._children, index)
                break
            end
        end
    end
    for _, child in ipairs(self._children) do
        child._destroyed = true
    end
    self._children = {}
end

function InstanceMethods:GetPropertyChangedSignal(property)
    local key = "__prop_" .. tostring(property)
    if self._signals[key] == nil then
        self._signals[key] = newSignal("Changed:" .. tostring(property))
    end
    return self._signals[key]
end

function InstanceMethods:Clone()
    local copy = Mock.newInstance(self.ClassName, self.Name)
    return copy
end

function InstanceMethods:Activate()
    -- В Roblox :Activate() вызывает Activated, но НЕ MouseButton1Click сразу —
    -- клики обрабатывает движок. Поэтому здесь ничего не «нажимаем», иначе
    -- тесты зелёные на способе, который в игре не работает.
    local signal = self._signals and self._signals.Activated
    if signal then
        signal:MockFire()
    end
end

function InstanceMethods:SetAttribute() end

function InstanceMethods:GetAttribute()
    return nil
end

function InstanceMethods:Fire(eventName, ...)
    local signal = self._signals[eventName]
    if signal then
        signal:MockFire(...)
    end
end

local InstanceMeta = {}

InstanceMeta.__index = function(self, key)
    local raw = rawget(self, key)
    if raw ~= nil then
        return raw
    end
    if key == "Parent" then
        return rawget(self, "_parent")
    end
    local method = InstanceMethods[key]
    if method then
        return method
    end
    if EVENT_NAMES[key] then
        local signals = rawget(self, "_signals")
        if signals[key] == nil then
            signals[key] = newSignal(key)
        end
        return signals[key]
    end
    local defaults = Mock.propertyDefaults
    if defaults[key] ~= nil then
        return defaults[key]
    end
    if key == "Size" or key == "Position" or key == "AnchorPoint" then
        -- как в Roblox: у GuiObject эти свойства есть всегда, по умолчанию нулевые
        return UDim2.new(0, 0, 0, 0)
    end
    return nil
end

-- Набор «настоящих» свойств: всё остальное в Roblox писать нельзя.
Mock.knownProperties = {
    Parent = true, Name = true, Size = true, Position = true, AnchorPoint = true,
    BackgroundColor3 = true, BackgroundTransparency = true, BorderSizePixel = true,
    Text = true, TextSize = true, TextColor3 = true, TextXAlignment = true,
    TextYAlignment = true, TextWrapped = true, TextTransparency = true,
    Font = true, Visible = true, Enabled = true, AutoButtonColor = true,
    PlaceholderText = true, PlaceholderColor3 = true, ClearTextOnFocus = true,
    ResetOnSpawn = true, IgnoreGuiInset = true, DisplayOrder = true,
    ScrollBarThickness = true, CanvasSize = true, ScrollingDirection = true,
    AutomaticSize = true, AutomaticCanvasSize = true, ClipsDescendants = true,
    ZIndex = true, LayoutOrder = true, CornerRadius = true, Color = true,
    Thickness = true, ApplyStrokeMode = true, PaddingTop = true, PaddingBottom = true,
    PaddingLeft = true, PaddingRight = true, Scale = true, FillDirection = true,
    SortOrder = true, Padding = true, UserId = true, DisplayName = true,
    LocalPlayer = true, PlaceId = true, GetPlayers = true, InvokeServer = true,
    FireServer = true, Character = true, ClassName = true, Value = true,
    ScreenInsets = true, IgnoreGuiInset = true, Rotation = true,
}

InstanceMeta.__newindex = function(self, key, value)
    local isInternal = type(key) == "string" and string.sub(key, 1, 1) == "_"
    if not isInternal and not Mock.knownProperties[key] then
        error(string.format("%s не является действительным членом %s",
            tostring(key), tostring(rawget(self, "ClassName"))), 2)
    end
    if key == "Parent" then
        -- ВАЖНО: в Lua __newindex срабатывает только когда ключа ещё нет в
        -- таблице. Поэтому Parent храним НЕ в самой таблице (иначе повторные
        -- присваивания, включая nil, проходили бы мимо этой логики и «удалённые»
        -- объекты оставались в дереве — из-за этого тесты видели фантомные кнопки).
        local old = rawget(self, "_parent")
        if old ~= nil then
            local children = rawget(old, "_children")
            if children then
                for index = #children, 1, -1 do
                    if children[index] == self then
                        table.remove(children, index)
                    end
                end
            end
        end
        if value == nil then
            rawset(self, "_parent", nil)
            return
        end
        rawset(self, "_parent", value)
        if rawget(value, "_children") == nil then
            rawset(value, "_children", {})
        end
        table.insert(rawget(value, "_children"), self)
        return
    end
    rawset(self, key, value)
end

Mock.propertyDefaults = {
    Visible = true,
    Text = "",
    Enabled = true,
    Transparency = 0,
    BackgroundTransparency = 0,
    TextTransparency = 0,
    ClipsDescendants = false,
    ZIndex = 1,
}

-- ВАЖНО: как в настоящем Roblox у GuiObject по умолчанию Size = (0,0). Раньше мок
-- подставлял 100x50, из-за этого «схлопнутые» элементы выглядели нормально
-- и баг с пустыми вкладками проходил тесты незамеченным.
function Mock.guiDefaults(_className)
    return nil
end

function Mock.newInstance(className, name)
    local instance = {
        ClassName = className,
        Name = name or className,
        _children = {},
        _signals = {},
    }
    return setmetatable(instance, InstanceMeta)
end

local function makeEnum()
    local enumGlobal = {}
    return setmetatable(enumGlobal, {
        __index = function(store, groupName)
            local group = {}
            group = setmetatable({}, {
                __index = function(_, itemName)
                    local item = {
                        Name = itemName,
                        EnumType = groupName,
                        Value = 0,
                    }
                    setmetatable(item, {
                        __tostring = function(self)
                            return "Enum." .. self.EnumType .. "." .. self.Name
                        end,
                    })
                    rawset(group, itemName, item)
                    return item
                end,
            })
            rawset(store, groupName, group)
            return group
        end,
    })
end

local function makeVector2(x, y)
    local vector = { X = x or 0, Y = y or 0 }
    return setmetatable(vector, {
        __sub = function(a, b)
            return makeVector2(a.X - b.X, a.Y - b.Y)
        end,
        __add = function(a, b)
            return makeVector2(a.X + b.X, a.Y + b.Y)
        end,
    })
end

-- Установка окружения --------------------------------------------------------
Mock.logs = {}

function Mock.setup(options)
    options = options or {}
    Mock.logs = {}
    Mock.clock = 0
    Mock.httpCalls = {}
    Mock.httpBody = nil
    Mock.queued = {}
    Mock.files = options.files or {}
    Mock.genv = {}

    local previousClock = os.clock
    local previousTime = os.time
    local spawned = {}
    Mock.spawned = spawned

    os.clock = function()
        return Mock.clock
    end
    os.time = function()
        return 1700000000 + math.floor(Mock.clock)
    end

    local function makeTask()
        local taskLib = {}
        taskLib.spawn = function(fn, ...)
            local co = coroutine.create(fn)
            spawned[#spawned + 1] = co
            local ok, err = coroutine.resume(co, ...)
            if not ok then
                error("task.spawn: " .. tostring(err), 0)
            end
            return co
        end
        taskLib.defer = function(fn, ...)
            return taskLib.spawn(fn, ...)
        end
        taskLib.delay = function(_, fn, ...)
            local co = coroutine.create(fn)
            spawned[#spawned + 1] = co
            return co
        end
        taskLib.wait = function(seconds)
            if coroutine.isyieldable() then
                coroutine.yield(seconds)
            else
                Mock.clock = Mock.clock + (seconds or 0)
            end
            return seconds
        end
        taskLib.cancel = function() end
        return taskLib
    end

    _G.task = makeTask()
    _G.wait = _G.task.wait
    _G.delay = function(seconds, fn, ...)
        return _G.task.delay(seconds, fn, ...)
    end
    _G.spawn = function(fn, ...)
        return _G.task.spawn(fn, ...)
    end
    _G.typeof = function(value)
        if type(value) == "table" and value.ClassName and value._children then
            return "Instance"
        end
        return type(value)
    end

    -- RemoteEvent/RemoteFunction: записываем, что именно отправили.
    Mock.sent = {}
    function InstanceMethods:FireServer(...)
        local args = { ... }
        Mock.sent[#Mock.sent + 1] = { name = self.Name, kind = "FireServer", args = args }
        local handler = rawget(self, "OnFireServer")
        if type(handler) == "function" then
            handler(...)
        end
    end

    function InstanceMethods:InvokeServer(...)
        local handler = rawget(self, "OnInvokeServer")
        if type(handler) == "function" then
            return handler(...)
        end
        return nil
    end

    _G.Instance = { new = function(className, parent)
        local instance = Mock.newInstance(className)
        if parent then
            instance.Parent = parent
        end
        return instance
    end }

    _G.Enum = makeEnum()
    _G.UDim = { new = function(scale, offset)
        return { Scale = scale or 0, Offset = offset or 0 }
    end }
    _G.UDim2 = { new = function(xs, xo, ys, yo)
        return {
            X = { Scale = xs or 0, Offset = xo or 0 },
            Y = { Scale = ys or 0, Offset = yo or 0 },
        }
    end }
    _G.Vector2 = { new = makeVector2 }
    -- Как в экзекьюторах: firesignal шлёт сигнал от имени игры.
    _G.firesignal = function(signal, ...)
        if signal and type(signal.MockFire) == "function" then
            signal:MockFire(...)
            return true
        end
        return false
    end
    _G.getconnections = function(signal)
        local out = {}
        local handlers = signal and rawget(signal, "_handlers")
        if type(handlers) ~= "table" then
            return out
        end
        for index, connection in ipairs(handlers) do
            out[index] = {
                Fire = function(_, ...)
                    if connection._callback then
                        connection._callback(...)
                    end
                end,
            }
        end
        return out
    end
    _G.Color3 = { fromRGB = function(r, g, b)
        return { R = (r or 0) / 255, G = (g or 0) / 255, B = (b or 0) / 255 }
    end }

    -- Виртуальный ввод: как в настоящем Roblox, клик по координатам попадает
    -- в элемент интерфейса под курсором.
    Mock.absoluteGui = {}
    local virtualInput = Mock.newInstance("VirtualInputManager", "VirtualInputManager")
    rawset(virtualInput, "SendMouseButtonEvent", function(_, x, y, button, down)
        if not down then
            return
        end
        for _, instance in ipairs(Mock.absoluteGui) do
            local position = instance.AbsolutePosition
            local size = instance.AbsoluteSize
            if position and size and x >= position.X and x <= position.X + size.X
                and y >= position.Y and y <= position.Y + size.Y then
                local signal = instance.MouseButton1Click
                if signal and type(signal.MockFire) == "function" then
                    signal:MockFire()
                    return
                end
            end
        end
    end)

    -- Игровое дерево -----------------------------------------------------------
    local playerGui = Mock.newInstance("PlayerGui", "PlayerGui")
    local player = Mock.newInstance("Player", options.playerName or "TestPlayer")
    player.UserId = options.userId or 123456
    player.DisplayName = options.playerName or "TestPlayer"
    player.Parent = nil
    playerGui.Parent = player

    -- Элементы HUD игры (для резервного чтения баланса).
    local hudFrame = Mock.newInstance("Frame", "Hud")
    hudFrame.Parent = playerGui
    local coinsLabel = Mock.newInstance("TextLabel", "Coins")
    coinsLabel.Text = options.hudCoins or "0"
    coinsLabel.Parent = hudFrame
    local gemsLabel = Mock.newInstance("TextLabel", "Gems")
    gemsLabel.Text = options.hudGems or "0"
    gemsLabel.Parent = hudFrame

    local players = Mock.newInstance("Players", "Players")
    players.LocalPlayer = player
    players.GetPlayers = function()
        return { player }
    end

    local replicated = Mock.newInstance("ReplicatedStorage", "ReplicatedStorage")
    local remotes = Mock.newInstance("Folder", "Remotes")
    remotes.Parent = replicated

    Mock.balance = { coins = options.coins or 1000, gems = options.gems or 100, tickets = options.tickets or 0 }
    if options.useRemotes ~= false then
        local coinsRemote = Mock.newInstance("RemoteFunction", "GetCoins")
        coinsRemote.InvokeServer = function()
            return Mock.balance.coins
        end
        coinsRemote.Parent = remotes
        local gemsRemote = Mock.newInstance("RemoteFunction", "GetGems")
        gemsRemote.InvokeServer = function()
            return Mock.balance.gems
        end
        gemsRemote.Parent = remotes
        local ticketsRemote = Mock.newInstance("RemoteFunction", "GetTickets")
        ticketsRemote.InvokeServer = function()
            return Mock.balance.tickets
        end
        ticketsRemote.Parent = remotes
    end

    local services = {
        Players = players,
        ReplicatedStorage = replicated,
        RunService = Mock.newInstance("RunService", "RunService"),
        UserInputService = Mock.newInstance("UserInputService", "UserInputService"),
        TeleportService = Mock.newInstance("TeleportService", "TeleportService"),
        MarketplaceService = Mock.newInstance("MarketplaceService", "MarketplaceService"),
        VirtualInputManager = virtualInput,
    }

    _G.game = {
        PlaceId = options.placeId or 3260590327,
        Name = options.gameName or "Tower Defense Simulator",
        GetService = function(_, name)
            return services[name] or Mock.newInstance(name, name)
        end,
        HttpGet = function(_, url)
            Mock.httpCalls[#Mock.httpCalls + 1] = url
            return Mock.httpBody
        end,
    }

    _G.getgenv = function()
        return Mock.genv
    end

    _G.readfile = function(path)
        local content = Mock.files[path]
        if content == nil then
            error("нет файла " .. tostring(path), 0)
        end
        return content
    end
    _G.writefile = function(path, content)
        Mock.files[path] = content
        return true
    end
    _G.isfile = function(path)
        return Mock.files[path] ~= nil
    end
    _G.fileExists = _G.isfile
    _G.isfolder = function()
        return true
    end
    _G.makefolder = function()
        return true
    end
    _G.loadstring = load
    _G.queue_on_teleport = function(payload)
        Mock.queued[#Mock.queued + 1] = payload
        return true
    end

    _G.syn = { request = function() return true end }
    _G.identifyexecutor = function()
        return "MockExecutor", "1.0"
    end

    Mock.player = player
    Mock.playerGui = playerGui
    Mock.services = services
    Mock.remotes = remotes
    Mock.players = players
    Mock.replicated = replicated

    local prints = {}
    _G.print = function(...)
        local parts = {}
        for index = 1, select("#", ...) do
            parts[index] = tostring(select(index, ...))
        end
        prints[#prints + 1] = table.concat(parts, " ")
    end
    _G.warn = function(...)
        local parts = {}
        for index = 1, select("#", ...) do
            parts[index] = tostring(select(index, ...))
        end
        Mock.logs[#Mock.logs + 1] = "WARN " .. table.concat(parts, " ")
    end
    Mock.prints = prints

    Mock.setTime = function(seconds)
        Mock.clock = seconds
    end
    Mock.advance = function(seconds)
        Mock.clock = Mock.clock + seconds
    end
    Mock.resumeAll = function(times)
        for _ = 1, times or 1 do
            for _, co in ipairs(spawned) do
                if coroutine.status(co) == "suspended" then
                    local ok, err = coroutine.resume(co)
                    if not ok then
                        Mock.log("resume error: " .. tostring(err))
                    end
                end
            end
        end
    end

    return Mock
end

return Mock
