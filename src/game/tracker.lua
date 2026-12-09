-- Трекер фарма: сколько получили за последнюю игру, сколько длилась игра,
-- сколько выходит в час. Так же обновляет заработок активного заказа.
local Tracker = {}

Tracker.new = function(env)
    env = env or {}
    local Util = env.util

    local self = {
        lastCoins = nil,
        lastGems = nil,
        lastTickets = nil,
        session = nil,
        lastGame = nil,
        gamesTotal = 0,
        coinsTotal = 0,
        gemsTotal = 0,
        history = {},
        earningsPerHour = { coins = 0, gems = 0 },
        startedAt = Util.now(),
    }

    local limit = (env.historyLimit or 250)

    local function pushHistory(entry)
        table.insert(self.history, 1, entry)
        while #self.history > limit do
            table.remove(self.history)
        end
    end

    function self.sessionElapsed()
        if not self.session then
            return 0
        end
        return math.max(0, Util.now() - self.session.startedAt)
    end

    -- Начать матч (вызывается при входе в игру).
    function self.beginGame(options)
        options = options or {}
        self.session = {
            startedAt = Util.now(),
            coinsAtStart = options.coins or 0,
            gemsAtStart = options.gems or 0,
            ticketsAtStart = options.tickets or 0,
            coinsEarned = 0,
            gemsEarned = 0,
            ticketsEarned = 0,
            known = false,
        }
        return self.session
    end

    function self.inGame()
        return self.session ~= nil
    end

    function self.endGame(reason)
        if not self.session then
            return nil
        end
        local session = self.session
        local duration = self.sessionElapsed()
        local entry = {
            coins = session.coinsEarned,
            gems = session.gemsEarned,
            tickets = session.ticketsEarned,
            duration = duration,
            reason = reason or "exit",
            finishedAt = Util.timestamp(),
        }
        self.lastGame = entry
        self.gamesTotal = self.gamesTotal + 1
        self.coinsTotal = self.coinsTotal + entry.coins
        self.gemsTotal = self.gemsTotal + entry.gems
        pushHistory(entry)
        self.session = nil
        self.refreshPerHour()
        return entry
    end

    -- Обработка нового значения баланса.
    -- Возвращает {coins = delta, gems = delta, earnedTotal = ...}
    function self.pushBalance(coins, gems, tickets)
        local deltaCoins = 0
        local deltaGems = 0
        local deltaTickets = 0
        local firstSample = self.lastCoins == nil

        if coins ~= nil then
            if self.lastCoins ~= nil and coins > self.lastCoins then
                deltaCoins = coins - self.lastCoins
            end
            self.lastCoins = coins
        end
        if gems ~= nil then
            if self.lastGems ~= nil and gems > self.lastGems then
                deltaGems = gems - self.lastGems
            end
            self.lastGems = gems
        end
        if tickets ~= nil then
            if self.lastTickets ~= nil and tickets > self.lastTickets then
                deltaTickets = tickets - self.lastTickets
            end
            self.lastTickets = tickets
        end

        if self.session then
            if firstSample and coins ~= nil then
                self.session.coinsAtStart = coins - deltaCoins
            end
            self.session.coinsEarned = self.session.coinsEarned + deltaCoins
            self.session.gemsEarned = self.session.gemsEarned + deltaGems
            self.session.ticketsEarned = self.session.ticketsEarned + deltaTickets
            self.session.known = true
        end

        self.refreshPerHour()
        return {
            coins = deltaCoins,
            gems = deltaGems,
            tickets = deltaTickets,
            sessionCoins = self.session and self.session.coinsEarned or 0,
            sessionGems = self.session and self.session.gemsEarned or 0,
        }
    end

    -- Сброс опорной точки (например, при смене аккаунта), чтобы не было ложных дельт.
    function self.resync(coins, gems, tickets)
        self.lastCoins = coins
        self.lastGems = gems
        self.lastTickets = tickets
        if self.session then
            self.session.coinsAtStart = coins or 0
            self.session.gemsAtStart = gems or 0
            self.session.ticketsAtStart = tickets or 0
        end
    end

    function self.refreshPerHour()
        local elapsed = self.sessionElapsed()
        if self.session and elapsed > 3 then
            local hours = elapsed / 3600
            self.earningsPerHour.coins = self.session.coinsEarned / hours
            self.earningsPerHour.gems = self.session.gemsEarned / hours
        elseif self.lastGame and self.lastGame.duration > 3 then
            local hours = self.lastGame.duration / 3600
            self.earningsPerHour.coins = self.lastGame.coins / hours
            self.earningsPerHour.gems = self.lastGame.gems / hours
        else
            self.earningsPerHour.coins = 0
            self.earningsPerHour.gems = 0
        end
        return self.earningsPerHour
    end

    function self.stats()
        local session = self.session
        return {
            inGame = session ~= nil,
            elapsed = self.sessionElapsed(),
            sessionCoins = session and session.coinsEarned or 0,
            sessionGems = session and session.gemsEarned or 0,
            sessionTickets = session and session.ticketsEarned or 0,
            lastGame = self.lastGame,
            gamesTotal = self.gamesTotal,
            coinsTotal = self.coinsTotal,
            gemsTotal = self.gemsTotal,
            perHourCoins = self.earningsPerHour.coins,
            perHourGems = self.earningsPerHour.gems,
        }
    end

    function self.historyRows(count)
        return self.history
    end

    function self.resetSession()
        self.session = nil
        self.lastCoins = nil
        self.lastGems = nil
        self.lastTickets = nil
        self.earningsPerHour = { coins = 0, gems = 0 }
    end

    function self.resetAll()
        self.resetSession()
        self.lastGame = nil
        self.gamesTotal = 0
        self.coinsTotal = 0
        self.gemsTotal = 0
        self.history = {}
    end

    return self
end

return Tracker
