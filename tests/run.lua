-- Запуск всех тестов: lua tests/run.lua
package.path = "./?.lua;" .. package.path
local suites = {
    "tests/orders_test.lua",
    "tests/tracker_test.lua",
    "tests/store_test.lua",
}

local failed = 0
for _, path in ipairs(suites) do
    local suite = dofile(path)
    if not suite:run() then
        failed = failed + 1
    end
end

print("")
if failed > 0 then
    print("ПРОВАЛЕНО наборов: " .. tostring(failed))
    os.exit(1)
end
print("Все тесты прошли")
