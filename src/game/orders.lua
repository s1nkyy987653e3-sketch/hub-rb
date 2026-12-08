-- Логика заказов: чистая модель без UI и Roblox API (её удобно тестировать).
--
-- Сценарий клиента:
--   создал заказ -> нажал «Принять заказ» -> с этого момента заработок идёт в заказ
--   -> набрал нужное -> «Выполнено» (зелёным), кнопка «Удалить заказ».
--   После принятия кнопка превращается в «Отменить выполнение»: тогда новые
--   монеты в заказ больше не добавляются (заработанное ранее остаётся в заказе).
local Orders = {}

Orders.new = function(env)
    env = env or {}
    local Util = env.util

    local self = {
        items = {},
        nextId = 1,
        acceptedId = nil,
        listeners = {},
    }

    local function emit(name, ...)
        for _, callback in pairs(self.listeners) do
            pcall(callback, name, ...)
        end
    end

    local function find(id)
        for _, order in pairs(self.items) do
            if order.id == id then
                return order
            end
        end
        return nil
    end

    function self.onChange(callback)
        local token = {}
        self.listeners[token] = callback
        return function()
            self.listeners[token] = nil
        end
    end

    function self.list()
        local out = {}
        for _, order in ipairs(self.items) do
            out[#out + 1] = order
        end
        return out
    end

    function self.get(id)
        return find(id)
    end

    function self.accepted()
        return find(self.acceptedId)
    end

    -- Создание ------------------------------------------------------------------
    -- payload = {name, account, coinsBefore, gemsBefore, coinsGoal, gemsGoal}
    function self.create(payload)
        payload = payload or {}
        local name = Util.trim(payload.name or "")
        if name == "" then
            return nil, "Укажи название заказа"
        end
        local coinsBefore = Util.number(payload.coinsBefore)
        local gemsBefore = Util.number(payload.gemsBefore)
        local coinsGoal = Util.number(payload.coinsGoal)
        local gemsGoal = Util.number(payload.gemsGoal)
        local levelsBefore = Util.number(payload.levelsBefore)
        local levelsGoal = Util.number(payload.levelsGoal)
        if coinsGoal < 0 or gemsGoal < 0 or levelsGoal < 0 then
            return nil, "Цель не может быть отрицательной"
        end
        if coinsGoal <= 0 and gemsGoal <= 0 and levelsGoal <= 0 then
            return nil, "Нужно задать цель: монеты, гемы или уровни"
        end
        local order = {
            id = self.nextId,
            name = name,
            account = Util.trim(payload.account or ""),
            coinsBefore = coinsBefore,
            gemsBefore = gemsBefore,
            coinsGoal = coinsGoal,
            gemsGoal = gemsGoal,
            levelsBefore = levelsBefore,
            levelsGoal = levelsGoal,
            levelsEarned = 0,
            coinsAfter = coinsBefore + coinsGoal,
            gemsAfter = gemsBefore + gemsGoal,
            levelsAfter = levelsBefore + levelsGoal,
            coinsEarned = 0,
            gemsEarned = 0,
            status = "draft", -- draft | active | paused | done | unfit
            createdAt = Util.timestamp(),
            acceptedAt = nil,
            completedAt = nil,
            fits = true,
        }
        self.nextId = self.nextId + 1
        self.items[#self.items + 1] = order
        emit("created", order)
        return order
    end

    function self.remove(id)
        for index, order in ipairs(self.items) do
            if order.id == id then
                if self.acceptedId == id then
                    self.acceptedId = nil
                end
                table.remove(self.items, index)
                emit("removed", order)
                return true
            end
        end
        return false, "Заказ не найден"
    end

    -- Принять заказ: с этого момента заработанное учитывается.
    function self.accept(id)
        local order = find(id)
        if not order then
            return false, "Заказ не найден"
        end
        if order.status == "done" then
            return false, "Заказ уже выполнен"
        end
        if order.status == "active" then
            return false, "Заказ уже принят"
        end
        if self.acceptedId and self.acceptedId ~= id then
            local previous = find(self.acceptedId)
            if previous and previous.status == "active" then
                previous.status = "paused"
                previous.fits = false
            end
        end
        order.status = "active"
        order.fits = true
        order.acceptedAt = Util.timestamp()
        order.completedAt = nil
        self.acceptedId = id
        emit("accepted", order)
        return true
    end

    -- Отменить выполнение: заработок больше не прибавляется к заказу.
    function self.cancel(id)
        local order = find(id)
        if not order then
            return false, "Заказ не найден"
        end
        if order.status ~= "active" then
            return false, "Заказ не выполняется"
        end
        order.status = "paused"
        order.fits = false
        if self.acceptedId == id then
            self.acceptedId = nil
        end
        emit("cancelled", order)
        return true
    end

    function self.isComplete(order)
        if not order then
            return false
        end
        local coinsDone = order.coinsGoal <= 0 or order.coinsEarned >= order.coinsGoal
        local gemsDone = order.gemsGoal <= 0 or order.gemsEarned >= order.gemsGoal
        local levelsDone = order.levelsGoal <= 0 or order.levelsEarned >= order.levelsGoal
        return coinsDone and gemsDone and levelsDone
    end

    function self.progress(order)
        if not order then
            return 0
        end
        local totalGoal = order.coinsGoal + order.gemsGoal + order.levelsGoal
        if totalGoal <= 0 then
            return 0
        end
        local earned = math.min(order.coinsEarned, order.coinsGoal)
            + math.min(order.gemsEarned, order.gemsGoal)
            + math.min(order.levelsEarned, order.levelsGoal)
        return Util.clamp((earned / totalGoal) * 100, 0, 100)
    end

    function self.remaining(order)
        return {
            coins = math.max(0, order.coinsGoal - order.coinsEarned),
            gems = math.max(0, order.gemsGoal - order.gemsEarned),
            levels = math.max(0, order.levelsGoal - order.levelsEarned),
        }
    end

    -- Учёт заработка. Вызывается при каждом изменении баланса.
    -- deltaCoins/deltaGems — насколько вырос баланс с прошлого замера.
    -- Пока заказ выполняется, это прибавляется к нему; иначе — игнорируется.
    function self.applyDelta(deltaCoins, deltaGems, deltaLevels)
        local order = find(self.acceptedId)
        if not order or order.status ~= "active" then
            return false
        end
        local changed = false
        if deltaCoins and deltaCoins > 0 then
            order.coinsEarned = order.coinsEarned + deltaCoins
            changed = true
        end
        if deltaGems and deltaGems > 0 then
            order.gemsEarned = order.gemsEarned + deltaGems
            changed = true
        end
        if deltaLevels and deltaLevels > 0 then
            order.levelsEarned = (order.levelsEarned or 0) + deltaLevels
            changed = true
        end
        if not changed then
            return false
        end
        if self.isComplete(order) and order.status == "active" then
            order.status = "done"
            order.completedAt = Util.timestamp()
            order.fits = true
            if self.acceptedId == order.id then
                self.acceptedId = nil
            end
            emit("completed", order)
        else
            emit("progress", order)
        end
        return true
    end

    -- Ручное добавление прогресса (например, засчитанные уровни или победы).
    function self.addEarned(coins, gems, levels)
        return self.applyDelta(coins or 0, gems or 0, levels or 0)
    end

    -- Сериализация ---------------------------------------------------------------

    function self.export()
        local items = {}
        for _, order in ipairs(self.items) do
            items[#items + 1] = Util.copy(order)
        end
        return {
            nextId = self.nextId,
            acceptedId = self.acceptedId,
            items = items,
        }
    end

    function self.load(data)
        if type(data) ~= "table" then
            return false
        end
        self.items = {}
        self.acceptedId = nil
        self.nextId = tonumber(data.nextId) or 1
        local accepted = tonumber(data.acceptedId)
        for _, raw in ipairs(data.items or {}) do
            if type(raw) == "table" and raw.id then
                local order = {
                    id = tonumber(raw.id) or self.nextId,
                    name = tostring(raw.name or "Заказ"),
                    account = tostring(raw.account or ""),
                    coinsBefore = Util.number(raw.coinsBefore),
                    gemsBefore = Util.number(raw.gemsBefore),
                    coinsGoal = Util.number(raw.coinsGoal),
                    gemsGoal = Util.number(raw.gemsGoal),
                    levelsBefore = Util.number(raw.levelsBefore),
                    levelsGoal = Util.number(raw.levelsGoal),
                    levelsEarned = Util.number(raw.levelsEarned),
                    coinsEarned = Util.number(raw.coinsEarned),
                    gemsEarned = Util.number(raw.gemsEarned),
                    coinsAfter = Util.number(raw.coinsAfter),
                    gemsAfter = Util.number(raw.gemsAfter),
                    levelsAfter = Util.number(raw.levelsAfter),
                    status = tostring(raw.status or "draft"),
                    createdAt = Util.number(raw.createdAt),
                    acceptedAt = raw.acceptedAt and Util.number(raw.acceptedAt) or nil,
                    completedAt = raw.completedAt and Util.number(raw.completedAt) or nil,
                    fits = raw.fits ~= false,
                }
                if order.status == "active" and accepted ~= order.id then
                    -- Может быть только один активный заказ.
                    order.status = "paused"
                    order.fits = false
                end
                if order.status == "active" then
                    self.acceptedId = order.id
                end
                self.items[#self.items + 1] = order
                if order.id >= self.nextId then
                    self.nextId = order.id + 1
                end
            end
        end
        emit("loaded")
        return true
    end

    function self.clear()
        self.items = {}
        self.acceptedId = nil
        self.nextId = 1
        emit("cleared")
    end

    return self
end

return Orders
