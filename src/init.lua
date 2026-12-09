-- Точка входа: собирает модули и запускает хаб.
local Info = require("version")
local Util = require("core.util")
local Events = require("core.events")
local Json = require("core.json")
local Store = require("core.store")
local ConfigModule = require("core.config")
local StateModule = require("game.state")
local OrdersModule = require("game.orders")
local TrackerModule = require("game.tracker")
local ApiModule = require("game.api")
local LobbyModule = require("game.lobby")
local TeleportModule = require("game.teleport")
local AutoPlayModule = require("game.autoplay")
local Theme = require("ui.theme")
local Widgets = require("ui.widgets")
local Notify = require("ui.notify")
local Hud = require("ui.hud")
local Window = require("ui.window")
local FarmTab = require("ui.farm")
local OrdersTab = require("ui.orders_ui")
local SettingsTab = require("ui.settings_ui")
local App = require("ui.app")

local env = {
    Info = Info,
    Util = Util,
    Events = Events,
    Json = Json,
    Store = Store,
    Config = ConfigModule,
    State = StateModule,
    Orders = OrdersModule,
    Tracker = TrackerModule,
    Api = ApiModule,
    Lobby = LobbyModule,
    Teleport = TeleportModule,
    AutoPlay = AutoPlayModule,
    Theme = Theme,
    Widgets = Widgets,
    Notify = Notify,
    Hud = Hud,
    Window = Window,
    FarmTab = FarmTab,
    OrdersTab = OrdersTab,
    SettingsTab = SettingsTab,
    autoStart = true,
}

local function stopPrevious()
    if type(getgenv) ~= "function" then
        return
    end
    local ok, genv = pcall(getgenv)
    if not ok or type(genv) ~= "table" then
        return
    end
    local previous = genv.TDSHub
    if type(previous) == "table" and previous.hub and type(previous.hub.destroy) == "function" then
        pcall(previous.hub.destroy)
    end
end

stopPrevious()

local factory = App.new(env)
local hub = factory()

local function publicApi()
    if type(getgenv) ~= "function" then
        return nil
    end
    local ok, genv = pcall(getgenv)
    if not ok or type(genv) ~= "table" then
        return nil
    end
    local api = {
        version = Info.version,
        repo = Info.repo,
        hub = hub,
        toggle = function()
            if hub.window then
                return hub.window.toggle()
            end
            return false
        end,
        show = function()
            if hub.window then
                hub.window.setVisible(true)
            end
        end,
        hide = function()
            if hub.window then
                hub.window.setVisible(false)
            end
        end,
        showOrders = function()
            if hub.ctx then
                hub.ctx.showOrdersList()
            end
        end,
        createOrder = function(payload)
            local order, err = hub.orders.create(payload)
            if order then
                hub.saveProfile(true)
                hub.ctx.refreshAll()
            end
            return order, err
        end,
        acceptOrder = function(id)
            local ok, err = hub.orders.accept(id)
            if ok then
                hub.saveProfile(true)
                hub.ctx.refreshAll()
            end
            return ok, err
        end,
        listOrders = function()
            return hub.orders.list()
        end,
        removeOrder = function(id)
            local ok = hub.orders.remove(id)
            if ok then
                hub.saveProfile(true)
                hub.ctx.refreshAll()
            end
            return ok
        end,
        save = function()
            hub.saveProfile(true)
            return true
        end,
        snapshot = function()
            return hub.state.snapshot()
        end,
    }
    genv.TDSHub = api
    return api
end

publicApi()

Util.log("TDS Hub v%s готов", Info.version)

return hub
