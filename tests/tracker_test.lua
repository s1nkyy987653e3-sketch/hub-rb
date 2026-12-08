-- Тесты трекера фарма: дельта, длительность игры, доход в час.
local H = dofile("tests/helpers.lua")
local Util = H.Util
local Tracker = H.Tracker

local T = H.newSuite("Трекер фарма")

T:test("первый замер не считается доходом", function()
    local tracker = Tracker.new({ util = Util })
    tracker.beginGame({ coins = 1000, gems = 10 })
    local delta = tracker.pushBalance(1000, 10)
    assert(delta.coins == 0 and delta.gems == 0)
end)

T:test("рост баланса превращается в дельту", function()
    local tracker = Tracker.new({ util = Util })
    tracker.pushBalance(1000, 10)
    local delta = tracker.pushBalance(1500, 15)
    assert(delta.coins == 500, "500 монет")
    assert(delta.gems == 5, "5 гемов")
end)

T:test("уменьшение баланса не даёт отрицательный фарм", function()
    local tracker = Tracker.new({ util = Util })
    tracker.pushBalance(1000, 0)
    local delta = tracker.pushBalance(400, 0)
    assert(delta.coins == 0, "минус не учитывается")
end)

T:test("игра: заработок, длительность и доход в час", function()
    H.setNow(100)
    local tracker = Tracker.new({ util = Util })
    tracker.pushBalance(1000, 0)
    tracker.beginGame({ coins = 1000 })
    H.advance(1800) -- 30 минут
    tracker.pushBalance(1000, 0)
    H.advance(600)
    tracker.pushBalance(4000, 0)
    H.advance(900)
    tracker.pushBalance(7000, 0)

    local stats = tracker.stats()
    assert(stats.inGame, "в игре")
    assert(stats.sessionCoins == 6000, "заработано 6000, получено " .. tostring(stats.sessionCoins))
    assert(math.abs(stats.elapsed - 3300) < 1, "длительность 55 минут: " .. tostring(stats.elapsed))
    -- 6000 монет за 55 минут ~= 6545 в час
    assert(stats.perHourCoins > 6000 and stats.perHourCoins < 7000, "в час: " .. tostring(stats.perHourCoins))

    H.advance(60)
    local entry = tracker.endGame("lobby")
    assert(entry.coins == 6000)
    assert(entry.duration >= 3360)
    assert(tracker.inGame() == false)
    assert(#tracker.historyRows() == 1)
    assert(tracker.stats().gamesTotal == 1)
end)

T:test("resync не создаёт ложных начислений при смене аккаунта", function()
    local tracker = Tracker.new({ util = Util })
    tracker.pushBalance(1000, 0)
    tracker.resync(20000, 0)
    local delta = tracker.pushBalance(20500, 0)
    assert(delta.coins == 500, "после resync дельта считается от нового баланса")
end)

T:test("история ограничена", function()
    local tracker = Tracker.new({ util = Util, historyLimit = 3 })
    for index = 1, 6 do
        tracker.beginGame({ coins = 0 })
        tracker.pushBalance(index * 100, 0)
        tracker.pushBalance(index * 100 + 10, 0)
        tracker.endGame("lobby")
    end
    assert(#tracker.historyRows() == 3, "лимит истории")
    assert(tracker.stats().gamesTotal == 6, "всего игр считается полностью")
end)

return T
