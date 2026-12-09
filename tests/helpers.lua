-- Тестовое окружение: подгружает модули из src/ без Roblox.
local Helpers = {}

local function loadModule(path)
    local chunk = assert(loadfile(path))
    return chunk()
end

Helpers.Util = loadModule("src/core/util.lua")
Helpers.Json = loadModule("src/core/json.lua")
Helpers.Store = loadModule("src/core/store.lua")
Helpers.Config = loadModule("src/core/config.lua")
Helpers.Orders = loadModule("src/game/orders.lua")
Helpers.Tracker = loadModule("src/game/tracker.lua")
Helpers.State = loadModule("src/game/state.lua")

-- Фейковые часы: os.clock не двигается между вызовами на чистом Lua,
-- поэтому подменяем Util.now на управляемый счётчик.
local clock = 0
Helpers.setNow = function(value)
    clock = value
end
Helpers.advance = function(seconds)
    clock = clock + seconds
end
Helpers.Util.now = function()
    return clock
end

Helpers.newSuite = function(name)
    local suite = { name = name, tests = {}, passed = 0, failed = 0, failures = {} }
    function suite:test(title, fn)
        self.tests[#self.tests + 1] = { title = title, fn = fn }
    end
    function suite:run()
        print(string.format("\n== %s ==", self.name))
        for _, case in ipairs(self.tests) do
            local ok, err = pcall(case.fn)
            if ok then
                self.passed = self.passed + 1
                print(string.format("  ok   %s", case.title))
            else
                self.failed = self.failed + 1
                self.failures[#self.failures + 1] = case.title .. ": " .. tostring(err)
                print(string.format("  FAIL %s\n       %s", case.title, tostring(err)))
            end
        end
        print(string.format("-- %s: %d ok, %d fail", self.name, self.passed, self.failed))
        return self.failed == 0
    end
    return suite
end

-- Файловая система для тестов хранилища (в памяти).
Helpers.newFs = function()
    local files = {}
    local fs = {
        files = files,
        readfile = function(path)
            return files[path]
        end,
        writefile = function(path, content)
            files[path] = content
            return true
        end,
        fileExists = function(path)
            return files[path] ~= nil
        end,
        makefolder = function()
            return true
        end,
        isfolder = function()
            return true
        end,
    }
    return fs
end

return Helpers
