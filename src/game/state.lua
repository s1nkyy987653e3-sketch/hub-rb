-- Текущее состояние: валюта, место, аккаунт.
local State = {}

function State.new()
    local self = {
        coins = 0,
        gems = 0,
        tickets = 0,
        coinsKnown = false,
        gemsKnown = false,
        ticketsKnown = false,
        currencySource = "-",
        placeKind = "unknown", -- "lobby" | "game" | "unknown"
        placeId = 0,
        placeName = "",
        accountId = "0",
        accountName = "",
    }

    function self.setCurrency(coins, gems, source, known, tickets)
        if coins ~= nil then
            self.coins = coins
            self.coinsKnown = known ~= false
        end
        if gems ~= nil then
            self.gems = gems
            self.gemsKnown = known ~= false
        end
        if tickets ~= nil then
            self.tickets = tickets
            self.ticketsKnown = known ~= false
        end
        if source then
            self.currencySource = source
        end
        return self
    end

    function self.setPlace(kind, placeId, placeName)
        self.placeKind = kind or "unknown"
        self.placeId = tonumber(placeId) or 0
        self.placeName = placeName or ""
        return self
    end

    function self.setAccount(accountId, accountName)
        self.accountId = tostring(accountId or "0")
        self.accountName = accountName or ""
        return self
    end

    function self.snapshot()
        return {
            coins = self.coins,
            gems = self.gems,
            tickets = self.tickets,
            coinsKnown = self.coinsKnown,
            gemsKnown = self.gemsKnown,
            ticketsKnown = self.ticketsKnown,
            currencySource = self.currencySource,
            placeKind = self.placeKind,
            placeId = self.placeId,
            placeName = self.placeName,
            accountId = self.accountId,
            accountName = self.accountName,
        }
    end

    return self
end

return State
