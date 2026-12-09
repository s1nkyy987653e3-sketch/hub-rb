-- Конфиг: пути к валюте, правила определения лобби/игры, настройки авто-фарма.
-- Правится прямо в UI (раздел «Настройки») и сохраняется в файл.
local Config = {}

function Config.defaults()
    return {
        -- Сколько монет/гемов читать -------------------------------------------------
        currency = {
            -- Способы по порядку: remotes -> playerstats -> leaderstats -> ui -> cache.
            sources = { "remotes", "game", "leaderstats", "playerstats", "ui" },
            remotes = {
                -- Имя RemoteEvent/RemoteFunction с балансом. Пути можно указать через точку:
                -- "ReplicatedStorage/Remotes/GetBalance" или "GetBalance".
                coins = "GetCoins",
                gems = "GetGems",
                tickets = "GetTickets",
                -- Как вызывать: "InvokeServer" (RemoteFunction) или "FireServer" (RemoteEvent).
                coinsMode = "InvokeServer",
                gemsMode = "InvokeServer",
                ticketsMode = "InvokeServer",
                -- Что считается ответом сервера, если он возвращает не число, а таблицу.
                coinsField = "coins",
                gemsField = "gems",
                ticketsField = "tickets",
                timeoutSeconds = 2,
            },
            -- Leaderstats-путь: обычно "leaderstats/Coins" у игрока.
            leaderstats = {
                coins = "leaderstats/Coins",
                gems = "leaderstats/Gems",
                tickets = "leaderstats/Tickets",
            },
            -- playerstats: у TDS часть данных лежит в Player:FindFirstChild("...")-подобных местах.
            playerstats = {
                coins = "PlayerStats/Coins",
                gems = "PlayerStats/Gems",
                tickets = "PlayerStats/Tickets",
            },
            -- TDS-подобные профили: числа лежат вроде Player.Profile.Gems.
            profiles = {
                folders = { "Profile", "PlayerStats", "Data", "Stats", "PlayerData", "Save" },
            },
            -- Резервный вариант: ищем числа в тексте HUD игры по ключевым словам.
            ui = {
                coins = "coins",
                gems = "gems",
                tickets = "tickets",
                enabled = true,
            },
            -- Фолбэк: запоминаем последнее успешное значение.
            cacheOnFail = true,
            pollSeconds = 1.5,
        },

        -- Определение, где мы находимся ---------------------------------------------
        places = {
            -- PlaceId лобби и самой игры. Оставь 0, чтобы определять по ключевым словам.
            lobbyPlaceIds = { 0 },
            gamePlaceIds = { 0 },
            -- Места, где лобби и матч — ОДНО И ТО ЖЕ место (TDS). Тут нельзя
            -- различать по PlaceId или названию: смотрим на кнопки игры.
            samePlaceIds = { 3260590327 },
            -- Ключевые слова: если в названии места они есть — это лобби / игра.
            lobbyKeywords = { "lobby", "hub", "menu", "lounge" },
            gameKeywords = { "tds", "tower", "defense", "match", "wave" },
            -- Имена кнопок в лобби, которые хаб нажимает для входа в игру.
            playButtonNames = { "Play", "PlayButton", "Start", "StartGame", "Solo", "TowerDefense", "Играть" },
            -- Какой режим выбирать перед нажатием Play (TDS: Normal/Hard/Molten/Fallen).
            modeName = "Normal",
            -- Вход через ремут: многие игры открывают матч не кликом, а
            -- отправкой RemoteEvent/RemoteFunction с режимом и числом игроков.
            -- Пример TDS: RemoveEvent "StartGame" / аргументы: режим и слоты.
            startRemote = {
                enabled = true,
                -- Точное имя ремута (пусто = искать по словам start/play/match/join).
                name = "",
                -- Аргументы, которые уйдут на сервер. {mode} и {players}
                -- подставляются из полей ниже.
                args = { "{mode}", "{players}" },
                -- Значения по умолчанию.
                mode = "Normal",
                players = 1,
                -- FireServer (RemoteEvent) или InvokeServer (RemoteFunction).
                kind = "FireServer",
                -- Пробовать ремут до клика по кнопкам (иначе — после).
                beforeButtons = true,
            },
            -- Авто-вход в матч из лобби (можно выключить в UI).
            autoPlay = false,
            -- Если авто-определение ошибается: "auto" | "game" | "lobby".
            forceMode = "auto",
            -- Поднимать хаб заново после телепорта (лобби <-> матч).
            autoReload = true,
        },

        -- Таймеры --------------------------------------------------------------------
        timers = {
            onTeleportWait = 1.5,
            onTeleportRetry = 4,
            currencyPoll = 0.5,
            orderFlush = 2,
            uiRefresh = 0.35,
        },

        -- Авто-фарм -------------------------------------------------------------------
        autoplay = {
            enabled = false,
            -- Если true — сразу жмём «играть», если false — просто ждём.
            voteReady = false,
            -- Пауза между нажатиями "готов"/"играть".
            cooldown = 6,
            -- Автоматически принимать заказ при старте матча.
            autoAcceptOrders = false,
        },

        -- Интерфейс -------------------------------------------------------------------
        ui = {
            toggleKey = "RightShift",
            useTickets = true,
            -- Показывать мини-меню (HUD) на экране.
            showHud = true,
            accent = "#7C5CFF",
            -- Прозрачность окна 0..1
            transparency = 0.08,
            notifications = true,
        },

        -- Отслеживание фарма ----------------------------------------------------------
        tracking = {
            -- Показывать в статистике только завершённые матчи.
            settledOnly = false,
            -- Сохранять историю игр (число записей).
            historyLimit = 250,
        },
    }
end

-- Проверка и починка конфига после загрузки из файла.
function Config.sanitize(config)
    local defaults = Config.defaults()
    local out = {}
    for key, value in pairs(defaults) do
        if type(value) == "table" then
            out[key] = {}
            local userValue = type(config) == "table" and config[key]
            for innerKey, innerValue in pairs(value) do
                if type(innerValue) == "table" then
                    out[key][innerKey] = {}
                    local userInner = type(userValue) == "table" and userValue[innerKey]
                    for leafKey, leafValue in pairs(innerValue) do
                        local fromUser = type(userInner) == "table" and userInner[leafKey]
                        if fromUser ~= nil and type(fromUser) == type(leafValue) then
                            out[key][innerKey][leafKey] = fromUser
                        else
                            out[key][innerKey][leafKey] = leafValue
                        end
                    end
                else
                    local fromUser = type(userValue) == "table" and userValue[innerKey]
                    if fromUser ~= nil and type(fromUser) == type(innerValue) then
                        out[key][innerKey] = fromUser
                    else
                        out[key][innerKey] = innerValue
                    end
                end
            end
        else
            local fromUser = type(config) == "table" and config[key]
            if fromUser ~= nil and type(fromUser) == type(value) then
                out[key] = fromUser
            else
                out[key] = value
            end
        end
    end
    return out
end

return Config
