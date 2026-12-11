-- Дымовой тест: запускаем собранный релиз в мок-окружении Roblox.
-- Проверяем, что UI строится, баланс читается, заказы работают и сохраняются.
local Mock = dofile("tests/mock_roblox.lua")
-- Мок перехватывает print ради проверки логов, поэтому запоминаем настоящий.
local out = print

-- Хаб пишет предупреждения через Util.warn; в тестах считаем любое предупреждение
-- о свойствах/размерах провалом, иначе баги вроде «пустых вкладок» проходят молча.
local warnings = {}
local function captureWarnings(Util)
    if Util and Util.warn and not Util._captured then
        local original = Util.warn
        Util._captured = true
        Util.warn = function(fmt, ...)
            local text = tostring(fmt)
            if select("#", ...) > 0 then
                local ok, formatted = pcall(string.format, text, ...)
                text = ok and formatted or (text .. " " .. tostring((...)))
            end
            warnings[#warnings + 1] = text
            return original(fmt, ...)
        end
    end
end

local T = {}
local tests = {}
T.test = function(name, fn)
    tests[#tests + 1] = { name = name, fn = fn }
end

local RELEASE_SOURCE = (function()
    local handle = assert(io.open("release/TDSHub.lua", "rb"))
    local content = handle:read("*a")
    handle:close()
    return content
end)()

local function bootRelease(options)
    options = options or {}
    warnings = {}
    -- Ремуты по умолчанию лежат в ReplicatedStorage/Remotes/...
    if options.remotesFolder then
        options.currencyRemotes = options.remotesFolder
    end
    Mock.setup(options)
    Mock.httpBody = RELEASE_SOURCE
    local chunk = assert(loadfile("release/TDSHub.lua"))
    local ok, err = pcall(chunk)
    if not ok then
        error("релиз упал при запуске: " .. tostring(err), 0)
    end
    local api = Mock.genv.TDSHub
    -- перехват ставим и на таблицу модуля (Util.warn ищется динамически),
    -- и на живые ссылки внутри собранного UI
    captureWarnings(Mock.genv.TDSHubUtil or (api and api.hub and api.hub.widgets and api.hub.widgets.util))
    if api and api.hub and api.hub.widgets then
        captureWarnings(api.hub.widgets.util)
    end
    return api
end

T.test("релиз запускается и создаёт окно, HUD и API", function()
    local api = bootRelease({ coins = 4321, gems = 77 })
    assert(Mock.logs, "логи")
    local hub = api.hub
    assert(hub, "hub создан")
    assert(hub.window and hub.window.gui, "окно создано")
    assert(hub.hud and hub.hud.gui, "HUD создан")
    local guiNames = {}
    for _, child in ipairs(Mock.playerGui:GetChildren()) do
        guiNames[child.Name] = true
    end
    assert(guiNames["TDSHubWindow"], "ScreenGui окна в PlayerGui")
    assert(guiNames["TDSHubHud"], "ScreenGui HUD в PlayerGui")
    assert(api.version ~= nil, "версия доступна")
end)

T.test("баланс читается из ремутов и обновляется", function()
    local api = bootRelease({ coins = 2500, gems = 40 })
    local snap = api.snapshot()
    assert(snap.coins == 2500, "монеты: " .. tostring(snap.coins) .. " src=" .. tostring(snap.currencySource))
    assert(snap.gems == 40, "гемы: " .. tostring(snap.gems))

    Mock.balance.coins = 8000
    api.hub.pollCurrency(true)
    snap = api.snapshot()
    assert(snap.coins == 8000, "обновились монеты: " .. tostring(snap.coins))
end)

T.test("создание заказа через API и учёт заработка", function()
    local api = bootRelease({ coins = 1000, gems = 10 })
    local order = api.createOrder({
        name = "тест-заказ",
        account = "TestPlayer",
        coinsBefore = 1000,
        gemsBefore = 10,
        coinsGoal = 500,
        gemsGoal = 0,
    })
    assert(order, "заказ создан")
    assert(#api.listOrders() == 1, "в списке один заказ")

    -- До принятия ничего не добавляется.
    Mock.balance.coins = 1400
    api.hub.pollCurrency(true)
    assert(order.coinsEarned == 0, "до принятия пусто")

    assert(api.acceptOrder(order.id), "принят")
    Mock.balance.coins = 1700
    api.hub.pollCurrency(true)
    assert(order.coinsEarned == 300, "начислено 300, а не " .. tostring(order.coinsEarned))

    Mock.balance.coins = 1900
    api.hub.pollCurrency(true)
    assert(order.coinsEarned == 500, "начислено 500")
    assert(order.status == "done", "заказ выполнен: " .. tostring(order.status))
    assert(api.listOrders()[1].status == "done")
end)

T.test("заказы сохраняются и переживают перезапуск клиента", function()
    local api = bootRelease({ coins = 500, gems = 5, userId = 555 })
    local order = api.createOrder({ name = "переживи перезапуск", coinsGoal = 100 })
    api.acceptOrder(order.id)
    Mock.balance.coins = 700
    api.hub.pollCurrency(true)
    api.save()

    local path = "TDSHub/accounts/555.json"
    assert(Mock.files[path] ~= nil, "файл профиля записан")

    -- Новый клиент, тот же файл, тот же аккаунт.
    local files = Mock.files
    local api2 = bootRelease({ coins = 700, gems = 5, userId = 555, files = files })
    local restored = api2.listOrders()
    assert(#restored == 1, "заказ на месте")
    assert(restored[1].name == "переживи перезапуск")
    assert(restored[1].coinsEarned == 200, "заработок сохранён: " .. tostring(restored[1].coinsEarned))
end)

T.test("другой аккаунт видит свои заказы", function()
    local files = {}
    local api = bootRelease({ userId = 111, coins = 100, files = files })
    api.createOrder({ name = "аккаунт 111", coinsGoal = 50 })
    api.save()

    files = Mock.files
    local api2 = bootRelease({ userId = 222, coins = 100, files = files })
    assert(#api2.listOrders() == 0, "у другого аккаунта пусто")
    api2.createOrder({ name = "аккаунт 222", coinsGoal = 50 })
    api2.save()

    files = Mock.files
    local api3 = bootRelease({ userId = 111, coins = 100, files = files })
    assert(#api3.listOrders() == 1, "у первого аккаунта снова свой заказ")
    assert(api3.listOrders()[1].name == "аккаунт 111")
end)

T.test("UI: переключение вкладок и подразделов не падает", function()
    local api = bootRelease({})
    local hub = api.hub
    hub.window.showTab("orders")
    hub.window.showSubTab("list")
    hub.window.showSubTab("create")
    hub.window.showTab("settings")
    hub.window.showTab("farm")
    api.createOrder({ name = "для UI", coinsGoal = 10 })
    hub.ctx.refreshAll()
    hub.window.showOrdersList()
    assert(hub.window.currentTab == "orders", "вкладка заказов")
end)

T.test("горячая клавиша переключает окно", function()
    local api = bootRelease({})
    local hub = api.hub
    local input = Mock.services.UserInputService
    input.InputBegan:MockFire({ KeyCode = Enum.KeyCode.RightShift, UserInputType = Enum.UserInputType.Keyboard }, false)
    assert(hub.window.visible == false, "окно скрылось")
    input.InputBegan:MockFire({ KeyCode = Enum.KeyCode.RightShift, UserInputType = Enum.UserInputType.Keyboard }, false)
    assert(hub.window.visible == true, "окно вернулось")
end)

T.test("отмена выполнения останавливает начисление", function()
    local api = bootRelease({ coins = 0, gems = 0 })
    local order = api.createOrder({ name = "отмена", coinsGoal = 1000 })
    api.acceptOrder(order.id)
    Mock.balance.coins = 100
    api.hub.pollCurrency(true)
    assert(order.coinsEarned == 100)
    api.hub.orders.cancel(order.id)
    Mock.balance.coins = 900
    api.hub.pollCurrency(true)
    assert(order.coinsEarned == 100, "после отмены не растёт: " .. tostring(order.coinsEarned))
end)

T.test("повторный запуск не плодит дубли окон", function()
    local api = bootRelease({})
    local countBefore = #Mock.playerGui:GetChildren()
    local chunk = assert(loadfile("release/TDSHub.lua"))
    assert(pcall(chunk), "второй запуск без ошибок")
    local countAfter = #Mock.playerGui:GetChildren()
    assert(countAfter <= countBefore + 1, "окон не стало заметно больше: " .. countBefore .. " -> " .. countAfter)
end)

T.test("вход в матч начинает статистику, возврат в лобби её закрывает", function()
    local api = bootRelease({ coins = 1000, gems = 0, placeId = 111, gameName = "TDS Lobby" })
    local hub = api.hub
    assert(hub.state.placeKind == "lobby", "старт в лобби: " .. tostring(hub.state.placeKind))

    -- «Телепорт» в матч: меняем PlaceId и сообщаем хабу.
    game.PlaceId = 3260590327
    game.Name = "Tower Defense Simulator"
    Mock.balance.coins = 1000
    hub.pollCurrency(true)
    hub.onPlaceChanged()
    assert(hub.state.placeKind == "game", "теперь матч")
    assert(hub.tracker.inGame(), "матч начат")

    Mock.advance(600)
    Mock.balance.coins = 4000
    hub.pollCurrency(true)
    local stats = hub.tracker.stats()
    assert(stats.sessionCoins == 3000, "заработано 3000: " .. tostring(stats.sessionCoins))

    -- Возврат в лобби.
    game.PlaceId = 111
    game.Name = "TDS Lobby"
    hub.onPlaceChanged()
    assert(hub.tracker.inGame() == false, "матч закрыт")
    local last = hub.tracker.stats().lastGame
    assert(last and last.coins == 3000, "последняя игра запомнена")
end)

T.test("queue_on_teleport получает команду запуска", function()
    local api = bootRelease({})
    local ok, err = api.hub.teleport.registerQueueOnTeleport()
    assert(ok, "зарегистрировано: " .. tostring(err))
    assert(#Mock.queued >= 1, "в очередь добавлена команда")
    assert(Mock.queued[1]:find("loadstring") and Mock.queued[1]:find("HttpGet"), "команда скачивает и запускает")
end)

T.test("загрузчик перезапускает хаб (авто-загрузка после телепорта)", function()
    local api = bootRelease({ coins = 10 })
    local loader = Mock.genv.TDSHubLoader
    assert(loader, "загрузчик зарегистрирован")
    assert(type(loader.queueString) == "string" and loader.queueString:find("loadstring"), "строка для queue_on_teleport")
    assert(type(loader.getSource()) == "string" and #loader.getSource() > 100, "исходник доступен")
    Mock.advance(5)
    local ok, err = loader.inject("smoke")
    assert(ok, "inject сработал: " .. tostring(err))
    assert(Mock.genv.TDSHub ~= nil, "новый экземпляр поднялся")
end)

T.test("диагностика находит раздатчики чисел и ремуты", function()
    local api = bootRelease({})
    local db = Mock.newInstance("Folder", "Data")
    db.Parent = Mock.player
    local coins = Mock.newInstance("IntValue", "Coins")
    coins.Value = 777
    coins.Parent = db
    local gems = Mock.newInstance("IntValue", "Gems")
    gems.Value = 9
    gems.Parent = db

    local scan = api.hub.api.scan()
    local paths = {}
    for _, item in ipairs(scan.numbers) do
        paths[item.path] = item
    end
    assert(paths["Data/Coins"], "нашёл Data/Coins")
    assert(paths["Data/Coins"].money, "распознал как валюту")
    assert(paths["Data/Gems"].value == 9, "значение гемов")

    local foundRemote = false
    for _, item in ipairs(scan.remotes) do
        if item.name == "GetCoins" and item.kind == "InvokeServer" then
            foundRemote = true
        end
    end
    assert(foundRemote, "нашёл ремут GetCoins")
end)

T.test("авто-настройка подставляет найденные источники", function()
    local api = bootRelease({})
    local db = Mock.newInstance("Folder", "PlayerData")
    db.Parent = Mock.player
    local coins = Mock.newInstance("IntValue", "Coins")
    coins.Value = 321
    coins.Parent = db
    local gems = Mock.newInstance("IntValue", "Gems")
    gems.Value = 4
    gems.Parent = db

    local changed = api.hub.api.autoconfigure()
    assert(changed.coins == "PlayerData/Coins", "монеты: " .. tostring(changed.coins))
    assert(changed.gems == "PlayerData/Gems", "гемы: " .. tostring(changed.gems))
end)

T.test("подписи хаба не читаются как баланс игры", function()
    local api = bootRelease({ useRemotes = false, hudCoins = "1234", hudGems = "56" })
    local hub = api.hub
    -- В настройках есть поле «RemoteEvent/RemoteFunction для монет» с текстом GetCoins —
    -- если парсер читает свои же окна, это испортит баланс.
    hub.window.showTab("settings")
    hub.ctx.refreshAll()
    local coins, gems, source = hub.api.readBalance()
    assert(source == "hud", "источник должен быть HUD игры: " .. tostring(source))
    assert(coins == 1234, "монеты с HUD игры: " .. tostring(coins))
    assert(gems == 56, "гемы с HUD игры: " .. tostring(gems))
end)

T.test("конфиг переживает перезапуск (пути валюты)", function()
    local api = bootRelease({ useRemotes = false })
    api.hub.config.ui.toggleKey = "F5"
    api.hub.config.currency.leaderstats.coins = "PlayerData/Coins"
    assert(api.hub.saveConfig(true), "конфиг записан")
    assert(Mock.files["TDSHub/config.json"] ~= nil, "файл конфига создан")

    local api2 = bootRelease({ useRemotes = false, files = Mock.files })
    assert(api2.hub.config.ui.toggleKey == "F5", "клавиша восстановлена: " .. tostring(api2.hub.config.ui.toggleKey))
    assert(api2.hub.config.currency.leaderstats.coins == "PlayerData/Coins", "путь монет восстановлен")
end)

T.test("тикеты читаются и отключаются переключателем", function()
    local api = bootRelease({ coins = 100, gems = 5, tickets = 300 })
    local snap = api.snapshot()
    assert(snap.tickets == 300, "тикеты прочитаны: " .. tostring(snap.tickets))

    -- Выключаем тикеты: читаться больше не должны.
    api.hub.config.ui.useTickets = false
    api.hub.state.ticketsKnown = false
    Mock.balance.tickets = 999
    api.hub.pollCurrency(true)
    local snap2 = api.snapshot()
    assert(snap2.ticketsKnown == false, "тикеты не читаются при выключенном переключателе")

    -- Включаем обратно.
    api.hub.config.ui.useTickets = true
    api.hub.pollCurrency(true)
    assert(api.snapshot().tickets == 999, "снова читаются: " .. tostring(api.snapshot().tickets))
end)

-- Инварианты вёрстки: у всех видимых элементов должны быть реальные размеры.
-- Абсолютные размеры в пикселях: учитываем Scale относительно родителя.
local function sizeOf(guiObject)
    local size = guiObject.Size
    if not size then
        return 0, 0
    end
    local parentWidth, parentHeight = 0, 0
    local parent = guiObject.Parent
    if parent and parent.Size then
        parentWidth, parentHeight = sizeOf(parent)
    end
    return size.X.Scale * parentWidth + size.X.Offset,
        size.Y.Scale * parentHeight + size.Y.Offset
end

local function collectProblems(root, label)
    local problems = {}
    local function walk(node, inheritedVisible)
        local visible = inheritedVisible
        if node.Visible == false then
            visible = false
        end
        if visible then
            local className = node.ClassName
            if className == "Frame" or className == "TextButton" or className == "TextLabel"
                or className == "ScrollingFrame" or className == "TextBox" then
                local w, h = sizeOf(node)
                if h <= 1 and #node:GetChildren() > 2 then
                    problems[#problems + 1] = string.format("%s: %s:%s высота %d", label, className, node.Name, h)
                end
            end
        end
        for _, child in ipairs(node:GetChildren()) do
            walk(child, visible)
        end
    end
    walk(root, true)
    return problems
end

T.test("вёрстка: у видимых элементов есть размеры", function()
    local api = bootRelease({})
    local hub = api.hub
    local problems = {}
    for _, tab in ipairs({ { "farm", nil }, { "orders", "create" }, { "orders", "list" }, { "settings", nil } }) do
        hub.window.showTab(tab[1])
        if tab[2] then
            hub.window.showSubTab(tab[2])
        end
        hub.ctx.refreshAll()
        for _, item in ipairs(collectProblems(hub.window.gui, tab[1] .. ":" .. tostring(tab[2]))) do
            problems[#problems + 1] = item
        end
    end
    assert(#problems == 0, table.concat(problems, " | "))
end)

T.test("вёрстка: карточки «Фарм» видны на экране", function()
    local api = bootRelease({})
    local hub = api.hub
    hub.window.showTab("farm")
    local cards = {}
    for _, node in ipairs(hub.window.gui:GetDescendants()) do
        if node.ClassName == "Frame" and node.Visible ~= false then
            local w, h = sizeOf(node)
            local okParent = node.Parent and node.Parent.Visible ~= false
            if okParent and w > 300 and h >= 140 then
                cards[#cards + 1] = node
            end
        end
    end
    assert(#cards >= 3, "ожидались 3 карточки (баланс, фарм, настройки), найдено " .. tostring(#cards))
end)

T.test("HUD виден и показывает валюту", function()
    local api = bootRelease({ coins = 1500, gems = 25, tickets = 40 })
    local hub = api.hub
    assert(hub.hud.gui ~= nil, "HUD создан")
    assert(hub.hud.gui.Enabled ~= false, "HUD включён")
    local texts = {}
    for _, node in ipairs(hub.hud.gui:GetDescendants()) do
        if node.ClassName == "TextLabel" and node.Text and node.Text ~= "" then
            texts[node.Text] = true
        end
    end
    assert(texts["1.5K"] or texts["1.50K"] or texts["1500"], "монеты в HUD: " .. table.concat((function()
        local list = {}
        for text in pairs(texts) do list[#list + 1] = text end
        return list
    end)(), ","))
end)

T.test("сворачивание в кнопку и обратно", function()
    local api = bootRelease({})
    local hub = api.hub
    local window = hub.window
    assert(window.root.Visible ~= false, "окно развёрнуто")
    assert(window.bubble.Visible == false, "кнопка спрятана")

    window.setMinimized(true)
    assert(window.root.Visible == false, "окно скрыто")
    assert(window.bubble.Visible == true, "кнопка показана")

    window.setMinimized(false)
    assert(window.root.Visible == true, "окно вернулось")
    assert(window.bubble.Visible == false, "кнопка спрятана")
end)

T.test("кнопка-шарик не открывает окно после перетаскивания", function()
    local api = bootRelease({})
    local window = api.hub.window
    window.setMinimized(true)
    local bubble = window.bubble
    local before = bubble.Position.X.Offset
    bubble.InputBegan:MockFire({ UserInputType = Enum.UserInputType.MouseButton1, Position = Vector2.new(10, 10) })
    bubble.InputChanged:MockFire({ UserInputType = Enum.UserInputType.MouseMovement, Position = Vector2.new(60, 40) })
    Mock.services.UserInputService.InputChanged:MockFire({ UserInputType = Enum.UserInputType.MouseMovement, Position = Vector2.new(60, 40) })
    bubble.InputEnded:MockFire({ UserInputType = Enum.UserInputType.MouseButton1, Position = Vector2.new(60, 40) })
    bubble.MouseButton1Click:MockFire()
    assert(bubble.Position.X.Offset ~= before, "кнопка сдвинулась: " .. before .. " -> " .. bubble.Position.X.Offset)
    assert(window.minimized == true, "после перетаскивания окно не открылось")

    -- А обычный клик открывает.
    bubble.InputBegan:MockFire({ UserInputType = Enum.UserInputType.MouseButton1, Position = Vector2.new(10, 10) })
    bubble.InputEnded:MockFire({ UserInputType = Enum.UserInputType.MouseButton1, Position = Vector2.new(10, 10) })
    bubble.MouseButton1Click:MockFire()
    assert(window.minimized == false, "клик развернул окно")
end)

T.test("окно перетаскивается за шапку", function()
    local api = bootRelease({})
    local window = api.hub.window
    local handle = nil
    -- Ручка перетаскивания — прямой потомок шапки (шапка сама лежит в root).
    for _, child in ipairs(window.root:GetDescendants()) do
        if child.ClassName == "TextButton" and child.Text == "" and child.Parent
            and child.Parent.Parent == window.root then
            handle = child
        end
    end
    assert(handle, "нашлась ручка перетаскивания")
    local startX = window.root.Position.X.Offset
    handle.InputBegan:MockFire({ UserInputType = Enum.UserInputType.MouseButton1, Position = Vector2.new(100, 100) })
    Mock.services.UserInputService.InputChanged:MockFire({
        UserInputType = Enum.UserInputType.MouseMovement,
        Position = Vector2.new(180, 160),
    })
    assert(window.root.Position.X.Offset == startX + 80,
        string.format("окно сдвинулось по X: %s -> %s (ручка %s)", tostring(startX),
            tostring(window.root.Position.X.Offset), tostring(handle and handle.Name)))
    handle.InputEnded:MockFire({ UserInputType = Enum.UserInputType.MouseButton1, Position = Vector2.new(180, 160) })
end)

T.test("кнопки в «Фарм» действительно срабатывают", function()
    local api = bootRelease({})
    local hub = api.hub
    hub.window.showTab("farm")
    local buttons = {}
    for _, node in ipairs(hub.window.gui:GetDescendants()) do
        if node.ClassName == "TextButton" and node.Text ~= "" and node.Visible ~= false then
            buttons[node.Text] = node
        end
    end
    assert(buttons["Обновить баланс"], "кнопка обновления есть")
    buttons["Обновить баланс"].MouseButton1Click:MockFire()
    assert(buttons["Играть сейчас"], "кнопка игры есть")
    buttons["Играть сейчас"].MouseButton1Click:MockFire()
    assert(buttons["Свернуть в кнопку"], "кнопка сворачивания есть")
    buttons["Свернуть в кнопку"].MouseButton1Click:MockFire()
    assert(hub.window.minimized, "окно свернулось по кнопке")
end)

T.test("переключатель тикетов в «Фарм» меняет настройку", function()
    local api = bootRelease({ tickets = 5 })
    local hub = api.hub
    hub.window.showTab("farm")
    local toggleButton = nil
    for _, node in ipairs(hub.window.gui:GetDescendants()) do
        if node.ClassName == "TextButton" and node.Text == "" and node.Parent
            and node.Parent.ClassName == "Frame" and node.Parent.Parent
            and node.Parent.Parent.ClassName == "Frame" then
            -- ищем строку с подписью «Использовать тикеты»
            for _, label in ipairs(node.Parent:GetChildren()) do
                if label.ClassName == "TextLabel" and label.Text == "Использовать тикеты" then
                    toggleButton = node
                end
            end
        end
    end
    assert(toggleButton, "переключатель найден")
    local before = hub.config.ui.useTickets
    toggleButton.MouseButton1Click:MockFire()
    assert(hub.config.ui.useTickets == not before, "настройка переключилась")
end)

T.test("заказ в уровнях: игра засчитывается как +1", function()
    local api = bootRelease({ coins = 0, gems = 0, placeId = 111, gameName = "TDS Lobby" })
    local hub = api.hub
    local order = api.createOrder({ name = "уровни", levelsBefore = 10, levelsGoal = 2 })
    assert(order, "заказ создан")
    api.acceptOrder(order.id)

    game.PlaceId = 3260590327
    game.Name = "Tower Defense Simulator"
    hub.onPlaceChanged()      -- вход в матч
    hub.pollCurrency(true)
    game.PlaceId = 111
    game.Name = "TDS Lobby"
    hub.onPlaceChanged()      -- возврат в лобби => +1 игра
    assert(order.levelsEarned == 1, "засчитана игра: " .. tostring(order.levelsEarned))

    game.PlaceId = 3260590327
    game.Name = "Tower Defense Simulator"
    hub.onPlaceChanged()
    hub.pollCurrency(true)   -- лобби -> матч начинает новую игровую сессию
    game.PlaceId = 111
    game.Name = "TDS Lobby"
    hub.onPlaceChanged()
    assert(order.levelsEarned == 2, "две игры: " .. tostring(order.levelsEarned))
    assert(order.status == "done", "две игры закрыли заказ: " .. tostring(order.status))
end)

-- Каждая вкладка должна быть наполнена: раньше в «Фарм» оставалась одна надпись
-- «БАЛАНС», потому что построение молча падало на первом же setValue.
T.test("в каждой вкладке есть содержимое", function()
    local api = bootRelease({})
    local window = api.hub.window
    local expected = { farm = 12, orders = 6, settings = 10 }
    for tab, minimum in pairs(expected) do
        window.showTab(tab)
        local page = window.pages[tab]
        assert(page, "страница " .. tab .. " есть")
        local visible = 0
        for _, node in ipairs(page:GetDescendants()) do
            if node.Visible ~= false and (node.ClassName == "TextLabel"
                or node.ClassName == "TextButton") and node.Text ~= "" then
                visible = visible + 1
            end
        end
        assert(visible >= minimum,
            string.format("вкладка %s: видимых подписей %d, ожидалось >= %d", tab, visible, minimum))
    end
end)

T.test("карточки «Фарм» идут подряд без наложений", function()
    local api = bootRelease({})
    local window = api.hub.window
    window.showTab("farm")
    local cards = {}
    for _, node in ipairs(window.pages.farm:GetDescendants()) do
        if node.ClassName == "Frame" and node.Size.Y.Offset >= 150 and node.Size.X.Scale == 1 then
            cards[#cards + 1] = node
        end
    end
    assert(#cards >= 3, "карточек " .. #cards)
    table.sort(cards, function(a, b)
        return a.Position.Y.Offset < b.Position.Y.Offset
    end)
    for i = 2, #cards do
        local prev = cards[i - 1]
        local prevBottom = prev.Position.Y.Offset + prev.Size.Y.Offset
        assert(cards[i].Position.Y.Offset >= prevBottom,
            string.format("карточка %d начинается на %d, а предыдущая кончается на %d",
                i, cards[i].Position.Y.Offset, prevBottom))
    end
end)

-- Мок должен вести себя как Roblox: запись произвольного поля в Instance падает.
T.test("мок строгий: поля на Instance запрещены", function()
    local frame = Mock.newInstance("Frame", "Probe")
    local ok = pcall(function()
        frame.setValue = function() end
    end)
    assert(ok == false, "мок разрешил записать поле в Frame — тогда он не поймает баг из игры")
    local ok2 = pcall(function()
        frame.Size = UDim2.new(0, 10, 0, 10)
    end)
    assert(ok2 == true, "настоящее свойство записывается")
end)

-- Ключевая проверка: у GuiObject не должно остаться нулевого размера, кроме
-- служебных оболочек (UICorner/UIStroke/UIPadding — это не GuiObject).
T.test("ни у одного видимого элемента нет нулевого размера", function()
    local api = bootRelease({})
    local window = api.hub.window
    local allowed = {
        UICorner = true, UIStroke = true, UIPadding = true, UIGridLayout = true,
        UIListLayout = true, UIScale = true,
    }
    for _, tab in ipairs({ "farm", "orders", "settings" }) do
        window.showTab(tab)
        local bad = {}
        for _, node in ipairs(window.pages[tab]:GetDescendants()) do
            if not allowed[node.ClassName] and node.Visible ~= false then
                local w, h = sizeOf(node)
                if w < 1 or h < 1 then
                    bad[#bad + 1] = string.format("%s '%s' %dx%d", node.ClassName,
                        tostring(node.Text or ""), w, h)
                end
            end
        end
        assert(#bad == 0, "вкладка " .. tab .. ": схлопнутые элементы → "
            .. table.concat(bad, "; ", 1, math.min(#bad, 5)))
    end
end)

T.test("при сборке всех вкладок нет предупреждений о свойствах", function()
    local api = bootRelease({})
    local window = api.hub.window
    for _, tab in ipairs({ "farm", "orders", "settings" }) do
        window.showTab(tab)
    end
    window.showOrdersList()
    window.showSubTab("create")
    local problems = {}
    for _, text in ipairs(warnings) do
        if text:find("не применилось") or text:find("не удалось создать") then
            problems[#problems + 1] = text
        end
    end
    assert(#problems == 0, "предупреждения: " .. table.concat(problems, " | ", 1, math.min(#problems, 4)))
end)

-- Считаем реальные пиксельные координаты (с учётом Scale) и проверяем, что
-- содержимое вкладки не уезжает за пределы окна, а не только «где-то есть».
T.test("контент вкладок умещается в окно по X", function()
    local api = bootRelease({})
    local window = api.hub.window
    local pageW = 412
    for _, tab in ipairs({ "farm", "orders", "settings" }) do
        window.showTab(tab)
        local broken = {}
        local function walk(node, pw, ox)
            for _, ch in ipairs(node:GetChildren()) do
                local cn = ch.ClassName
                if cn ~= "UICorner" and cn ~= "UIStroke" and cn ~= "UIPadding" then
                    local x = ox + ch.Position.X.Offset + ch.Position.X.Scale * pw
                    local w = ch.Size.X.Offset + ch.Size.X.Scale * pw
                    if (cn == "TextLabel" or cn == "TextButton" or cn == "Frame")
                        and ch.Visible ~= false and (x + w > pageW + 2 or x < -2) then
                        broken[#broken + 1] = string.format("%s '%s' x=%d w=%d",
                            cn, tostring(ch.Text or ""), x, w)
                    end
                    walk(ch, w, x)
                end
            end
        end
        walk(window.pages[tab], pageW, 0)
        assert(#broken == 0, "вкладка " .. tab .. " вылезает за окно: "
            .. table.concat(broken, "; ", 1, math.min(#broken, 3)))
    end
end)

T.test("высота окна вмещает контент вкладок", function()
    local api = bootRelease({})
    local window = api.hub.window
    assert(window.root.Size.Y.Offset >= 500, "окно достаточно высокое: " .. window.root.Size.Y.Offset)
    window.showTab("farm")
    local scroll = window.pages.farm:GetChildren()[1]
    assert(scroll.ClassName == "ScrollingFrame", "первым идёт скролл")
    assert(scroll.Size.Y.Scale == 1, "скролл занимает всю высоту страницы")
end)

-- Гемы и тикеты: раньше читались только монеты, потому что игра не отдаёт их
-- по фиксированному пути. Теперь есть поиск по профилю игрока.
T.test("гемы и тикеты читаются из профиля игрока", function()
    local api = bootRelease({ coins = 0, gems = 0 })
    local hub = api.hub
    hub.config.currency.sources = { "game" }
    hub.config.currency.remotes.coins = ""
    hub.config.currency.remotes.gems = ""
    hub.config.currency.remotes.tickets = ""

    local profile = Mock.newInstance("Folder", "Profile")
    profile.Parent = Mock.player
    for _, pair in ipairs({ { "Coins", 98765 }, { "Gems", 1234 }, { "Tickets", 7 } }) do
        local value = Mock.newInstance("IntValue", pair[1])
        value.Value = pair[2]
        value.Parent = profile
    end

    local coins, gems, source, _, tickets = hub.api.readBalance()
    assert(coins == 98765, "монеты: " .. tostring(coins))
    assert(gems == 1234, "гемы: " .. tostring(gems))
    assert(tickets == 7, "тикеты: " .. tostring(tickets))
    assert(tostring(source):find("profile") or tostring(source):find("game"),
        "источник осмысленный: " .. tostring(source))
end)

T.test("валюта находится и без папки Profile", function()
    local api = bootRelease({ coins = 0, gems = 0 })
    local hub = api.hub
    hub.config.currency.sources = { "game" }
    hub.config.currency.remotes.coins = ""
    hub.config.currency.remotes.gems = ""
    hub.config.currency.remotes.tickets = ""

    local folder = Mock.newInstance("Folder", "PlayerData")
    folder.Parent = Mock.player
    for _, pair in ipairs({ { "Cash", 555 }, { "Diamonds", 42 } }) do
        local value = Mock.newInstance("IntValue", pair[1])
        value.Value = pair[2]
        value.Parent = folder
    end
    local coins, gems = hub.api.readBalance()
    assert(coins == 555, "монеты (Cash): " .. tostring(coins))
    assert(gems == 42, "гемы (Diamonds): " .. tostring(gems))
end)

T.test("вход в игру нажимает режим и Play", function()
    local api = bootRelease({ placeId = 111, gameName = "TDS Lobby" })
    local hub = api.hub
    local playerGui = Mock.playerGui

    -- Кнопки без firesignal/getconnections нажимаются виртуальным кликом,
    -- поэтому им нужны координаты и регистрация «на экране».
    local presses = {}
    local mode = Mock.newInstance("TextButton", "NormalButton")
    mode.Text = "Normal"
    mode.Parent = playerGui
    rawset(mode, "AbsolutePosition", Vector2.new(40, 40))
    rawset(mode, "AbsoluteSize", Vector2.new(120, 40))
    mode.MouseButton1Click:Connect(function()
        presses[#presses + 1] = "mode"
    end)
    local play = Mock.newInstance("TextButton", "PlayButton")
    play.Text = "Play"
    play.Parent = playerGui
    rawset(play, "AbsolutePosition", Vector2.new(40, 100))
    rawset(play, "AbsoluteSize", Vector2.new(120, 40))
    play.MouseButton1Click:Connect(function()
        presses[#presses + 1] = "play"
    end)
    Mock.absoluteGui = { mode, play }

    local ok = hub.autoplay.tryPlay(true)
    assert(ok, "вход выполнен")
    assert(#presses >= 2, "нажаты две кнопки: " .. table.concat(presses, ","))
    assert(presses[1] == "mode", "сначала режим: " .. table.concat(presses, ","))
    assert(presses[2] == "play", "потом Play: " .. table.concat(presses, ","))
end)

T.test("в матче кнопка «в игру» нажимает Ready", function()
    local api = bootRelease({ placeId = 3260590327, gameName = "Tower Defense Simulator" })
    local hub = api.hub
    local playerGui = Mock.playerGui
    local pressed = false
    local ready = Mock.newInstance("TextButton", "ReadyButton")
    ready.Text = "Ready"
    ready.Parent = playerGui
    rawset(ready, "AbsolutePosition", Vector2.new(60, 60))
    rawset(ready, "AbsoluteSize", Vector2.new(140, 40))
    ready.MouseButton1Click:Connect(function()
        pressed = true
    end)
    Mock.absoluteGui = { ready }
    local ok, reason = hub.autoplay.tryPlay(true)
    assert(pressed, "Ready нажат (" .. tostring(reason) .. ")")
end)

-- После жалобы «в настройках текст накладывается друг на друга»
T.test("в настройках текст не наезжает на другие элементы", function()
    local api = bootRelease({})
    api.hub.window.showTab("settings")
    local items = {}
    local function walk(node, pw, ph, ox, oy)
        for _, child in ipairs(node:GetChildren()) do
            local cn = child.ClassName
            if cn == "Frame" or cn == "TextLabel" or cn == "TextBox" or cn == "TextButton" then
                local w = child.Size.X.Offset + child.Size.X.Scale * pw
                local h = child.Size.Y.Offset + child.Size.Y.Scale * ph
                local x = ox + child.Position.X.Offset + child.Position.X.Scale * pw
                local y = oy + child.Position.Y.Offset + child.Position.Y.Scale * ph
                items[#items + 1] = { cn = cn, text = child.Text or "", x = x, y = y, w = w, h = h }
                walk(child, w, h, x, y)
            end
        end
    end
    walk(api.hub.window.pages.settings, 412, 424, 0, 0)

    local problems = {}
    for i, a in ipairs(items) do
        if (a.cn == "TextLabel" or a.cn == "TextBox") and a.text ~= "" and a.h > 0 then
            for j, b in ipairs(items) do
                if i ~= j and (b.cn == "Frame" or b.cn == "TextBox" or b.cn == "TextButton") and b.h > 0 then
                    local overlapX = math.min(a.x + a.w, b.x + b.w) - math.max(a.x, b.x)
                    local overlapY = math.min(a.y + a.h, b.y + b.h) - math.max(a.y, b.y)
                    if overlapX > 2 and overlapY > 2 then
                        problems[#problems + 1] = string.format("'%s' на %s", a.text, b.cn)
                    end
                end
            end
        end
    end
    assert(#problems == 0, "наложения: " .. table.concat(problems, "; ", 1, math.min(#problems, 4)))
end)

T.test("подсказки получают высоту под текст", function()
    local api = bootRelease({})
    local window = api.hub.window
    window.showTab("settings")
    local hints = 0
    for _, node in ipairs(window.pages.settings:GetDescendants()) do
        if node.ClassName == "TextLabel" and node.TextWrapped and #tostring(node.Text) > 60 then
            hints = hints + 1
            assert(node.Size.Y.Offset >= 24, "у подсказки есть высота: " .. node.Size.Y.Offset)
        end
    end
    assert(hints >= 3, "многострочных подсказок: " .. hints)
end)

-- Roblox не рисует emoji и редкие символы: вместо них появляется квадрат.
T.test("в интерфейсе нет символов, которые Roblox показывает квадратом", function()
    local api = bootRelease({})
    local window = api.hub.window
    local banned = { "✕", "●", "◆", "▲", "→", "🪙", "💎", "⭐", "★", "☑" }
    local found = {}
    local function check(instance)
        local ok, text = pcall(function()
            return instance.Text
        end)
        if ok and type(text) == "string" then
            for _, symbol in ipairs(banned) do
                if text:find(symbol, 1, true) then
                    found[#found + 1] = symbol .. " в «" .. text .. "»"
                end
            end
        end
    end
    for _, tab in ipairs({ "farm", "orders", "settings" }) do
        window.showTab(tab)
        for _, node in ipairs(window.pages[tab]:GetDescendants()) do
            check(node)
        end
    end
    for _, node in ipairs(window.root:GetDescendants()) do
        check(node)
    end
    for _, node in ipairs(api.hub.hud.root:GetDescendants()) do
        check(node)
    end
    assert(#found == 0, "опасные символы: " .. table.concat(found, "; ", 1, math.min(#found, 4)))
end)

T.test("иконки валют нарисованы фигурами, а не символами", function()
    local api = bootRelease({ coins = 5000, gems = 40, tickets = 3 })
    local window = api.hub.window
    window.showTab("farm")
    local icons = 0
    for _, node in ipairs(window.pages.farm:GetDescendants()) do
        if node.ClassName == "Frame" and node.BackgroundTransparency == 1
            and node.Size.X.Offset > 0 and node.Size.X.Offset <= 20
            and node.Size.Y.Offset > 0 and node.Size.Y.Offset <= 20 then
            icons = icons + 1
        end
    end
    assert(icons >= 6, "иконок нарисовано: " .. icons)
end)

-- Solara: firesignal и getconnections отсутствуют (sUNC 59%). Хаб должен
-- нажимать кнопки через VirtualInputManager, иначе вход в игру не работает.
T.test("вход работает без firesignal и getconnections (как в Solara)", function()
    local api = bootRelease({ placeId = 111, gameName = "TDS Lobby" })
    -- Solara: этих функций нет вовсе. Убираем ПОСЛЕ запуска, потому что мок
    -- создаёт их в Mock.setup.
    local savedFiresignal = rawget(_G, "firesignal")
    local savedConnections = rawget(_G, "getconnections")
    _G.firesignal = nil
    _G.getconnections = nil
    local hub = api.hub
    local playerGui = Mock.playerGui
    local pressed = false

    local play = Mock.newInstance("TextButton", "PlayButton")
    play.Text = "Play"
    play.Parent = playerGui
    rawset(play, "AbsolutePosition", Vector2.new(100, 100))
    rawset(play, "AbsoluteSize", Vector2.new(200, 40))
    play.MouseButton1Click:Connect(function()
        pressed = true
    end)
    Mock.absoluteGui = { play }

    local ok, reason = hub.autoplay.tryPlay(true)
    _G.firesignal = savedFiresignal
    _G.getconnections = savedConnections
    Mock.absoluteGui = {}

    assert(pressed, "кнопка нажата виртуальным кликом (" .. tostring(reason) .. ")")
    assert(ok, "вход выполнен: " .. tostring(reason))
end)

T.test("хаб сообщает, какие способы клика доступны", function()
    local api = bootRelease({})
    local caps = api.hub.lobby.clickCapabilities()
    assert(type(caps) == "table", "таблица способностей")
    assert(caps.virtualInput ~= nil, "VirtualInputManager проверен")
end)

-- Главная причина «не телепортирует в матч»: у TDS лобби и матч — одно и то же
-- место (3260590327). Хаб считал, что мы уже в игре, и не нажимал Play.
T.test("в лобби TDS (то же место, что и матч) хаб нажимает Play", function()
    local api = bootRelease({ placeId = 3260590327, gameName = "Tower Defense Simulator" })
    local hub = api.hub
    local play = Mock.newInstance("TextButton", "PlayButton")
    play.Text = "Play"
    play.Parent = Mock.playerGui
    rawset(play, "AbsolutePosition", Vector2.new(100, 100))
    rawset(play, "AbsoluteSize", Vector2.new(200, 40))
    local pressed = false
    play.MouseButton1Click:Connect(function()
        pressed = true
    end)
    Mock.absoluteGui = { play }

    assert(hub.lobby.detect() == "lobby", "место определяется как лобби: " .. hub.lobby.detect())
    local ok, reason = hub.lobby.enterGame({ selectMode = true, pressReady = true, allowTeleport = false })
    Mock.absoluteGui = {}
    assert(pressed, "Play нажат (" .. tostring(reason) .. ")")
    assert(ok, "вход выполнен: " .. tostring(reason))
    assert(tostring(reason):find("Play"), "сообщение про Play: " .. tostring(reason))
end)

-- Ремует отправлен, но сервер матч не открыл — хаб не должен стоять на месте:
-- пробует кнопку Play, а не сообщает «вход выполнен».
T.test("если ремут не дал телепорт, хаб всё равно жмёт Play", function()
    local api = bootRelease({ placeId = 3260590327, gameName = "Tower Defense Simulator" })
    local hub = api.hub
    local folder = Mock.newInstance("Folder", "Remotes")
    folder.Parent = game:GetService("ReplicatedStorage")
    local start = Mock.newInstance("RemoteEvent", "StartGame")
    start.Parent = folder
    local fired = 0
    rawset(start, "OnFireServer", function()
        fired = fired + 1
    end)
    local play = Mock.newInstance("TextButton", "PlayButton")
    play.Text = "Play"
    play.Parent = Mock.playerGui
    rawset(play, "AbsolutePosition", Vector2.new(100, 100))
    rawset(play, "AbsoluteSize", Vector2.new(200, 40))
    local pressed = false
    play.MouseButton1Click:Connect(function()
        pressed = true
    end)
    Mock.absoluteGui = { play }

    local ok, reason = hub.lobby.enterGame({ selectMode = true, pressReady = true, allowTeleport = false })
    Mock.absoluteGui = {}
    assert(fired >= 1, "ремут пробовали")
    assert(ok and pressed, "Play нажат после неудачного ремута: " .. tostring(reason))
    assert(tostring(reason):find("Play"), "сообщение про Play: " .. tostring(reason))
end)

-- А если ремут реально открыл матч, второй раз Play жать не нужно.
T.test("если ремут дал телепорт, Play не нажимается", function()
    local api = bootRelease({ placeId = 3260590327, gameName = "Tower Defense Simulator" })
    local hub = api.hub
    local folder = Mock.newInstance("Folder", "Remotes")
    folder.Parent = game:GetService("ReplicatedStorage")
    local start = Mock.newInstance("RemoteEvent", "StartGame")
    start.Parent = folder
    rawset(start, "OnFireServer", function(mode, players)
        if type(mode) == "string" and type(players) == "number" then
            game.PlaceId = 55566677
        end
    end)
    local play = Mock.newInstance("TextButton", "PlayButton")
    play.Text = "Play"
    play.Parent = Mock.playerGui
    rawset(play, "AbsolutePosition", Vector2.new(100, 100))
    rawset(play, "AbsoluteSize", Vector2.new(200, 40))
    local pressed = false
    play.MouseButton1Click:Connect(function()
        pressed = true
    end)
    Mock.absoluteGui = { play }

    local ok, reason = hub.lobby.enterGame({ selectMode = true, pressReady = true, allowTeleport = false })
    Mock.absoluteGui = {}
    assert(ok, "вход выполнен: " .. tostring(reason))
    assert(not pressed, "Play не нажат, матч уже открылся ремутом")
    assert(tostring(reason):find("Ремут"), "сообщение про ремут: " .. tostring(reason))
end)

-- В TDS матч часто стартует в том же сервере: Place ID не меняется, поэтому
-- единственный честный признак — пропала кнопка Play.
T.test("ремут, после которого в лобби пропала кнопка Play, считается рабочим", function()
    local api = bootRelease({ placeId = 3260590327, gameName = "Tower Defense Simulator" })
    local hub = api.hub
    local play = Mock.newInstance("TextButton", "PlayButton")
    play.Text = "Play"
    play.Parent = Mock.playerGui
    rawset(play, "AbsolutePosition", Vector2.new(100, 100))
    rawset(play, "AbsoluteSize", Vector2.new(200, 40))
    Mock.absoluteGui = { play }

    local folder = Mock.newInstance("Folder", "Remotes")
    folder.Parent = game:GetService("ReplicatedStorage")
    local start = Mock.newInstance("RemoteEvent", "StartGame")
    start.Parent = folder
    rawset(start, "OnFireServer", function(mode, players)
        if type(mode) == "string" and type(players) == "number" then
            play.Parent = nil
            Mock.absoluteGui = {}
        end
    end)

    local ok, reason = hub.lobby.enterGame({ selectMode = true, pressReady = true, allowTeleport = false })
    Mock.absoluteGui = {}
    assert(ok, "вход выполнен: " .. tostring(reason))
    assert(tostring(reason):find("Ремут"), "матч открыл ремут, а не кнопка: " .. tostring(reason))
    assert(hub.config.places.startRemote.name == "StartGame", "рабочий ремут запомнился")
end)

T.test("без кнопки Play место считается матчем", function()
    local api = bootRelease({ placeId = 3260590327, gameName = "Tower Defense Simulator" })
    assert(api.hub.lobby.detect() == "game", "в матче нет кнопки Play: " .. api.hub.lobby.detect())
end)

T.test("кнопка «Играть сейчас» реально жмёт Play в лобби TDS", function()
    local api = bootRelease({ placeId = 3260590327, gameName = "Tower Defense Simulator" })
    local hub = api.hub
    local play = Mock.newInstance("TextButton", "PlayButton")
    play.Text = "Play"
    play.Parent = Mock.playerGui
    rawset(play, "AbsolutePosition", Vector2.new(100, 100))
    rawset(play, "AbsoluteSize", Vector2.new(200, 40))
    local pressed = false
    play.MouseButton1Click:Connect(function()
        pressed = true
    end)
    Mock.absoluteGui = { play }

    -- Как в настоящем TDS: клик по Play ничего не делает, матч открывает ремут.
    local folder = Mock.newInstance("Folder", "Remotes")
    folder.Parent = game:GetService("ReplicatedStorage")
    local start = Mock.newInstance("RemoteEvent", "StartGame")
    start.Parent = folder
    local jumped = false
    rawset(start, "OnFireServer", function(mode, players)
        if type(mode) == "string" and type(players) == "number" then
            jumped = true
            game.PlaceId = 77889900
        end
    end)

    hub.window.showTab("farm")
    local button = nil
    for _, node in ipairs(hub.window.pages.farm:GetDescendants()) do
        if node.ClassName == "TextButton" and node.Text == "Играть сейчас" then
            button = node
        end
    end
    assert(button, "кнопка есть")
    button.MouseButton1Click:MockFire()
    Mock.absoluteGui = {}
    assert(jumped, "матч открылся ремутом после «Играть сейчас»")
    assert(hub.config.places.startRemote.name == "StartGame",
        "рабочий ремут запомнился: " .. tostring(hub.config.places.startRemote.name))
end)

T.test("повторное «Играть сейчас» не спамит бесконечно", function()
    local api = bootRelease({ placeId = 3260590327, gameName = "Tower Defense Simulator" })
    local hub = api.hub
    local play = Mock.newInstance("TextButton", "PlayButton")
    play.Text = "Play"
    play.Parent = Mock.playerGui
    rawset(play, "AbsolutePosition", Vector2.new(100, 100))
    rawset(play, "AbsoluteSize", Vector2.new(200, 40))
    local count = 0
    play.MouseButton1Click:Connect(function()
        count = count + 1
    end)
    Mock.absoluteGui = { play }

    hub.autoplay.tryPlay(true)
    hub.autoplay.tryPlay(true)
    hub.autoplay.tryPlay(true)
    Mock.absoluteGui = {}
    assert(count == 1, "Play нажат один раз за серию: " .. count)
end)

-- TDS открывает матч ремутом с режимом и числом игроков, а не кликом.
T.test("вход через ремут: режим и количество игроков уходят на сервер", function()
    local api = bootRelease({ placeId = 3260590327, gameName = "Tower Defense Simulator" })
    local hub = api.hub
    hub.config.places.modeName = "Hard"
    hub.config.places.startRemote.players = 2

    local remotes = Mock.newInstance("Folder", "Remotes")
    remotes.Parent = game:GetService("ReplicatedStorage")
    local start = Mock.newInstance("RemoteEvent", "StartGame")
    start.Parent = remotes
    local received = nil
    rawset(start, "OnFireServer", function(...)
        received = { ... }
    end)

    local ok, reason = hub.lobby.startViaRemote()
    assert(ok, "ремут отправлен: " .. tostring(reason))
    assert(received, "сервер получил вызов")
    assert(received[1] == "Hard", "первый аргумент — режим: " .. tostring(received[1]))
    assert(received[2] == 2, "второй аргумент — игроки: " .. tostring(received[2]))
end)

T.test("вход через ремут ищется по смыслу, если имя не задано", function()
    local api = bootRelease({})
    local hub = api.hub
    local folder = Mock.newInstance("Folder", "Net")
    folder.Parent = game:GetService("ReplicatedStorage")
    for _, name in ipairs({ "JoinMatch", "BuyItem", "StartGame" }) do
        local remote = Mock.newInstance("RemoteEvent", name)
        remote.Parent = folder
    end
    local found = hub.lobby.findStartRemotes()
    local names = {}
    for _, item in ipairs(found) do
        names[#names + 1] = item.name
    end
    assert(#found >= 2, "нашлись стартовые ремуты: " .. table.concat(names, ","))
    for _, item in ipairs(found) do
        assert(item.name ~= "BuyItem", "покупка не считается стартом")
    end
end)

T.test("ремут не попадает в список дважды (PlayerGui у игрока и отдельно)", function()
    local api = bootRelease({})
    local hub = api.hub
    local gui = Mock.playerGui
    local inner = Mock.newInstance("RemoteEvent", "StartGame")
    inner.Parent = gui
    local found = hub.lobby.findStartRemotes()
    local count = 0
    for _, item in ipairs(found) do
        if item.name == "StartGame" then
            count = count + 1
        end
    end
    assert(count == 1, "StartGame один раз в списке: " .. tostring(count))
end)

-- TDS не афиширует имя ремута: оно может быть вообще не похоже на «start».
-- Тогда автопоиск должен пройти по всем ремутам (кроме покупок).
T.test("автопоиск находит ремут со «слепым» именем", function()
    local api = bootRelease({ placeId = 3260590327, gameName = "Tower Defense Simulator" })
    local hub = api.hub
    local folder = Mock.newInstance("Folder", "Net")
    folder.Parent = game:GetService("ReplicatedStorage")
    local odd = Mock.newInstance("RemoteEvent", "Sig_Zx9")
    odd.Parent = folder
    local buy = Mock.newInstance("RemoteEvent", "BuyZx9")
    buy.Parent = folder
    local bought = false
    rawset(buy, "OnFireServer", function()
        bought = true
    end)
    rawset(odd, "OnFireServer", function(mode, players)
        if type(mode) == "string" and type(players) == "number" then
            game.PlaceId = 42424242
        end
    end)
    local ok, info = hub.lobby.autoFindStart()
    assert(ok, "нашёл рабочий ремут: " .. tostring(info))
    assert(hub.config.places.startRemote.name == "Sig_Zx9",
        "запомнил «слепой» ремут: " .. tostring(hub.config.places.startRemote.name))
    assert(not bought, "покупку не трогали")
end)

T.test("автопоиск не трогает ремуты покупок и наград", function()
    local api = bootRelease({ placeId = 3260590327, gameName = "Tower Defense Simulator" })
    local hub = api.hub
    local folder = Mock.newInstance("Folder", "Shop")
    folder.Parent = game:GetService("ReplicatedStorage")
    local risky = {}
    for _, name in ipairs({ "BuyGamePass", "PurchaseCrate", "ClaimGameReward", "SpinGame" }) do
        local remote = Mock.newInstance("RemoteEvent", name)
        remote.Parent = folder
        risky[#risky + 1] = remote
    end
    local touched = nil
    for _, remote in ipairs(risky) do
        rawset(remote, "OnFireServer", function()
            touched = remote.Name
        end)
    end
    hub.lobby.autoFindStart()
    assert(touched == nil, "автопоиск не отправил покупку: " .. tostring(touched))
    local found = hub.lobby.findStartRemotes()
    for _, item in ipairs(found) do
        assert(item.name ~= "BuyGamePass" and item.name ~= "ClaimGameReward"
            and item.name ~= "SpinGame", "покупка в кандидатах: " .. item.name)
    end
end)

T.test("точное имя ремута из настроек имеет приоритет", function()
    local api = bootRelease({})
    local hub = api.hub
    hub.config.places.startRemote.name = "CustomLaunch"
    local folder = Mock.newInstance("Folder", "Net")
    folder.Parent = game:GetService("ReplicatedStorage")
    local start = Mock.newInstance("RemoteEvent", "StartGame")
    start.Parent = folder
    local custom = Mock.newInstance("RemoteEvent", "CustomLaunch")
    custom.Parent = folder
    local found = hub.lobby.findStartRemotes()
    assert(#found >= 1 and found[1].name == "CustomLaunch",
        "первым идёт указанный ремут: " .. tostring(found[1] and found[1].name))
end)

T.test("кнопка «Отправить ремут» в настройках работает", function()
    local api = bootRelease({ placeId = 3260590327, gameName = "Tower Defense Simulator" })
    local hub = api.hub
    local remotes = Mock.newInstance("Folder", "Remotes")
    remotes.Parent = game:GetService("ReplicatedStorage")
    local start = Mock.newInstance("RemoteEvent", "StartGame")
    start.Parent = remotes
    local called = false
    rawset(start, "OnFireServer", function()
        called = true
    end)

    hub.window.showTab("settings")
    local button = nil
    for _, node in ipairs(hub.window.pages.settings:GetDescendants()) do
        if node.ClassName == "TextButton" and node.Text == "Отправить ремут" then
            button = node
        end
    end
    assert(button, "кнопка есть")
    button.MouseButton1Click:MockFire()
    assert(called, "ремут отправлен из интерфейса")
end)

-- Мы не знаем имя ремута TDS, поэтому хаб должен сам найти рабочий.
T.test("автопоиск ремута находит рабочий и сохраняет его", function()
    local api = bootRelease({ placeId = 3260590327, gameName = "Tower Defense Simulator" })
    local hub = api.hub
    local folder = Mock.newInstance("Folder", "Remotes")
    folder.Parent = game:GetService("ReplicatedStorage")
    local buy = Mock.newInstance("RemoteEvent", "BuyItem")
    buy.Parent = folder
    local start = Mock.newInstance("RemoteEvent", "StartGame")
    start.Parent = folder
    -- настоящий старт принимает (режим, игроки) и начинает телепорт
    rawset(start, "OnFireServer", function(mode, players)
        if type(mode) == "string" and type(players) == "number" then
            game.PlaceId = 112233445
        end
    end)

    local ok, info = hub.lobby.autoFindStart()
    assert(ok, "рабочий ремут найден: " .. tostring(info))
    assert(hub.config.places.startRemote.name == "StartGame", "имя сохранено: " .. tostring(hub.config.places.startRemote.name))
    assert(hub.config.places.startRemote.args[1] == "Normal", "аргумент режима сохранён")
    assert(hub.config.places.startRemote.args[2] == "{players}",
        "аргумент игроков сохранён шаблоном: " .. tostring(hub.config.places.startRemote.args[2]))
    -- и при повторной отправке это снова число
    local sent = nil
    rawset(start, "OnFireServer", function(mode, players)
        sent = { mode, players }
    end)
    hub.lobby.startViaRemote()
    assert(sent and sent[2] == 1, "на сервер уходит число игроков: " .. tostring(sent and sent[2]))
end)

T.test("автопоиск не считает рабочим ремут без телепорта", function()
    local api = bootRelease({ placeId = 3260590327, gameName = "Tower Defense Simulator" })
    local hub = api.hub
    local folder = Mock.newInstance("Folder", "Remotes")
    folder.Parent = game:GetService("ReplicatedStorage")
    local start = Mock.newInstance("RemoteEvent", "StartGame")
    start.Parent = folder
    -- ничего не делает
    local ok, info = hub.lobby.autoFindStart()
    assert(not ok, "ложный ремут не принят: " .. tostring(info))
    assert(hub.config.places.startRemote.name == "", "конфиг не испорчен")
end)

T.test("кнопка «Подобрать ремут автоматически» в настройках работает", function()
    local api = bootRelease({ placeId = 3260590327, gameName = "Tower Defense Simulator" })
    local hub = api.hub
    local folder = Mock.newInstance("Folder", "Remotes")
    folder.Parent = game:GetService("ReplicatedStorage")
    local start = Mock.newInstance("RemoteEvent", "StartGame")
    start.Parent = folder
    rawset(start, "OnFireServer", function(mode, players)
        if type(mode) == "string" and type(players) == "number" then
            game.PlaceId = 99887766
        end
    end)
    hub.window.showTab("settings")
    local button = nil
    for _, node in ipairs(hub.window.pages.settings:GetDescendants()) do
        if node.ClassName == "TextButton" and node.Text == "Подобрать ремут автоматически" then
            button = node
        end
    end
    assert(button, "кнопка есть")
    local notes = {}
    local notify = hub.ctx and hub.ctx.notify
    hub.ctx.notify = function(text) notes[#notes + 1] = tostring(text) end
    button.MouseButton1Click:MockFire()
    hub.ctx.notify = notify
    assert(hub.config.places.startRemote.name == "StartGame",
        "ремут найден из интерфейса: " .. tostring(hub.config.places.startRemote.name))
    -- успешный автопоиск не должен ругаться ошибкой
    for _, text in ipairs(notes) do
        assert(not text:find("Ошибка"), "неожиданное сообщение: " .. text)
    end
end)

-- Запуск ---------------------------------------------------------------------
local failed = 0
out("\n== Дымовой тест (мок Roblox) ==")
for _, case in ipairs(tests) do
    local ok, err = pcall(case.fn)
    if ok then
        out("  ok   " .. case.name)
    else
        failed = failed + 1
        out("  FAIL " .. case.name .. "\n       " .. tostring(err))
    end
end
out(string.format("-- smoke: %d ok, %d fail", #tests - failed, failed))
if failed > 0 then
    os.exit(1)
end
