-- Простая шина событий: модули не зависят друг от друга напрямую.
local Events = {}

local listeners = {}

local function listFor(name)
    local bucket = listeners[name]
    if bucket == nil then
        bucket = {}
        listeners[name] = bucket
    end
    return bucket
end

function Events.on(name, callback)
    if type(callback) ~= "function" then
        return function() end
    end
    local bucket = listFor(name)
    local token = {}
    bucket[token] = callback
    local function disconnect()
        local current = listeners[name]
        if current then
            current[token] = nil
        end
    end
    return disconnect
end

function Events.once(name, callback)
    local disconnect
    disconnect = Events.on(name, function(...)
        disconnect()
        callback(...)
    end)
    return disconnect
end

function Events.emit(name, ...)
    local bucket = listeners[name]
    if bucket == nil then
        return 0
    end
    local count = 0
    for _, callback in pairs(bucket) do
        count = count + 1
        local ok, err = pcall(callback, ...)
        if not ok then
            pcall(warn, "[TDSHub] handler error (" .. tostring(name) .. "): " .. tostring(err))
        end
    end
    return count
end

function Events.clear(name)
    if name == nil then
        listeners = {}
        return
    end
    listeners[name] = {}
end

return Events
