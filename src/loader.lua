-- Шапка релиза: загрузчик для авто-перезапуска хаба.
--
-- При телепорте Roblox перезагружает место, и обычный скрипт исчезает.
-- Загрузчик умеет:
--   1) запустить хаб заново из уже скачанного исходника;
--   2) если исходника нет — скачать его заново по URL релиза.
-- Этим пользуются и queue_on_teleport, и мгновенная переинъекция.
do
    local RELEASE_URL = "{{URL}}"

    local function getGenvSafe()
        if type(getgenv) == "function" then
            local ok, genv = pcall(getgenv)
            if ok and type(genv) == "table" then
                return genv
            end
        end
        return nil
    end

    local genv = getGenvSafe()
    if genv ~= nil then
        local sourcePath = "TDSHub/source.lua"

        local function httpGet(url)
            local ok, body = pcall(function()
                return game:HttpGet(url)
            end)
            if ok and type(body) == "string" and #body > 100 then
                return body
            end
            return nil
        end

        local function readSaved()
            if type(readfile) ~= "function" then
                return nil
            end
            local ok, body = pcall(readfile, sourcePath)
            if ok and type(body) == "string" and #body > 100 then
                return body
            end
            return nil
        end

        local function saveSource(body)
            if type(makefolder) == "function" and type(isfolder) == "function" then
                local ok, exists = pcall(isfolder, "TDSHub")
                if ok and not exists then
                    pcall(makefolder, "TDSHub")
                end
            end
            if type(writefile) == "function" then
                pcall(writefile, sourcePath, body)
            end
        end

        local loader = {
            url = RELEASE_URL,
            path = sourcePath,
            source = nil,
            lastInject = 0,
        }

        -- Код для queue_on_teleport: после телепорта заново скачиваем и запускаем.
        loader.queueString = string.format(
            'loadstring(game:HttpGet(%q))()',
            RELEASE_URL
        )

        loader.getSource = function(refresh)
            if loader.source and not refresh then
                return loader.source
            end
            local body = readSaved() or httpGet(RELEASE_URL)
            if body then
                loader.source = body
                saveSource(body)
            end
            return loader.source
        end

        loader.inject = function(reason)
            local now = os.clock()
            if reason ~= "force" and now - loader.lastInject < 1.5 then
                return false, "повтор слишком быстро"
            end
            loader.lastInject = now
            local code = loader.getSource(reason == "refresh")
            if type(code) ~= "string" or #code < 100 then
                return false, "исходник недоступен"
            end
            local fn, err = loadstring(code, "=TDSHub")
            if not fn then
                return false, tostring(err)
            end
            if type(task) == "table" and task.spawn then
                task.spawn(fn)
            elseif type(spawn) == "function" then
                spawn(fn)
            else
                fn()
            end
            return true
        end

        genv.TDSHubLoader = loader
    end
end
