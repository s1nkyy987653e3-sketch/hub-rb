-- Тесты хранилища: заказы переживают перезапуск и смену аккаунта.
local H = dofile("tests/helpers.lua")
local Util = H.Util
local Json = H.Json
local Store = H.Store
local Orders = H.Orders

local T = H.newSuite("Хранилище")

local function newStore(fs, account)
    return Store.new({
        json = Json,
        util = Util,
        prefix = "TDSHub",
        folder = "TDSHub/accounts",
        getUserId = function()
            return account
        end,
        readfile = fs.readfile,
        writefile = fs.writefile,
        fileExists = fs.fileExists,
        makefolder = fs.makefolder,
        isfolder = fs.isfolder,
    })
end

T:test("JSON: сериализация и разбор", function()
    local value = {
        nextId = 3,
        acceptedId = 2,
        items = {
            { id = 1, name = "тест «ё»", coinsGoal = 1000, status = "active" },
            { id = 2, name = "второй", gemsGoal = 5.5, status = "draft" },
        },
    }
    local encoded = Json.encode(value)
    local decoded = Json.decode(encoded)
    assert(decoded and decoded.nextId == 3, "nextId")
    assert(decoded.items[1].name == "тест «ё»", "кириллица и кавычки")
    assert(decoded.items[2].gemsGoal == 5.5, "дробное число")
end)

T:test("сохранение заказов и восстановление после перезапуска", function()
    local fs = H.newFs()
    local account = "12345"

    H.setNow(10)
    local store = newStore(fs, account)
    local orders = Orders.new({ util = Util })
    local order = orders.create({ name = "заказ", coinsBefore = 100, coinsGoal = 500 })
    orders.accept(order.id)
    orders.applyDelta(200, 0)

    local profile = store.load(account)
    profile.orders = orders.export()
    store.persist(account, { force = true })
    assert(fs.files["TDSHub/accounts/12345.json"] ~= nil, "файл создан")

    -- Имитируем закрытие Roblox: свежие объекты, но тот же файл.
    H.setNow(500)
    local store2 = newStore(fs, account)
    local orders2 = Orders.new({ util = Util })
    orders2.load(store2.load(account).orders)
    local restored = orders2.accepted()
    assert(restored ~= nil, "заказ восстановлен")
    assert(restored.name == "заказ" and restored.coinsEarned == 200)
    assert(restored.status == "active")
end)

T:test("смена аккаунта не смешивает заказы", function()
    local fs = H.newFs()
    H.setNow(1)
    local storeA = newStore(fs, "111")
    local ordersA = Orders.new({ util = Util })
    ordersA.create({ name = "аккаунт А", coinsGoal = 10 })
    local profileA = storeA.load("111")
    profileA.orders = ordersA.export()
    storeA.persist("111", { force = true })

    local storeB = newStore(fs, "222")
    local ordersB = Orders.new({ util = Util })
    ordersB.load(storeB.load("222").orders)
    assert(#ordersB.list() == 0, "у второго аккаунта пусто")

    ordersB.create({ name = "аккаунт Б", coinsGoal = 20 })
    local profileB = storeB.load("222")
    profileB.orders = ordersB.export()
    storeB.persist("222", { force = true })

    local rereadA = newStore(fs, "111").load("111")
    assert(#rereadA.orders.items == 1 and rereadA.orders.items[1].name == "аккаунт А")
    assert(fs.files["TDSHub/accounts/111.json"] ~= nil)
    assert(fs.files["TDSHub/accounts/222.json"] ~= nil)
end)

T:test("повреждённый файл не роняет хаб и уходит в бэкап", function()
    local fs = H.newFs()
    fs.files["TDSHub/accounts/777.json"] = "{это не json"
    local store = newStore(fs, "777")
    local profile = store.load("777")
    assert(type(profile) == "table", "вернулась пустая таблица")
    assert(fs.files["TDSHub/accounts/777.json.broken"] ~= nil, "бэкап создан")
end)

T:test("без функций файловой системы заказы живут в памяти", function()
    local store = Store.new({
        json = Json,
        util = Util,
        getUserId = function()
            return "999"
        end,
    })
    local orders = Orders.new({ util = Util })
    orders.create({ name = "в памяти", coinsGoal = 5 })
    store.load("999").orders = orders.export()
    store.persist("999", { force = true })
    assert(store.load("999").orders.items[1].name == "в памяти")
end)

return T
