-- Авто-вход в матч из лобби (по желанию). Ничего не делает, пока выключено.
local AutoPlay = {}

AutoPlay.new = function(env)
    env = env or {}
    local Util = env.util
    local Config = env.config

    local self = {
        lastAttempt = 0,
        attempts = 0,
        running = false,
    }

    function self.enabled()
        return Config.autoplay.enabled == true
    end

    function self.tryPlay(force)
        if not force and not self.enabled() then
            return false, "авто-фарм выключен"
        end
        local now = Util.now()
        if not force and now - self.lastAttempt < (Config.autoplay.cooldown or 6) then
            return false, "слишком рано"
        end
        -- После успешного нажатия не спамим (в том числе когда жмут кнопку
        -- несколько раз подряд): даём игре 4 секунды на реакцию.
        -- Важно: после Play матч может так и не начаться (в TDS клик по Play
        -- не всегда открывает матч), поэтому блокировка короткая и, если
        -- телепорта нет, следующий заход снова пробует ремут.
        if self.lastSuccess and now - self.lastSuccess < 2 then
            return true, self.lastReason or "уже нажал"
        end
        self.lastAttempt = now
        self.attempts = self.attempts + 1
        local lobby = rawget(env, "lobby")
        if not lobby then
            return false, "нет модуля лобби"
        end
        -- force = нажали кнопку руками: разрешаем прямой телепорт,
        -- авто-режим телепортом не пользуется (чтобы не дёргать игрока).
        local ok, reason = lobby.enterGame({
            selectMode = true,
            pressReady = true,
            allowTeleport = force and true or false,
        })
        if ok then
            self.lastSuccess = now
            self.lastReason = reason
            return true, reason
        end
        return false, reason or "кнопка не найдена"
    end

    function self.stats()
        return {
            enabled = self.enabled(),
            attempts = self.attempts,
            lastAttempt = self.lastAttempt,
        }
    end

    return self
end

return AutoPlay
