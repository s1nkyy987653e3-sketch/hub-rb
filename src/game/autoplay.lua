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
        self.lastAttempt = now
        self.attempts = self.attempts + 1
        local lobby = rawget(env, "lobby")
        if not lobby then
            return false, "нет модуля лобби"
        end
        local ok, pressed = lobby.pressPlay()
        if ok and pressed then
            return true
        end
        return false, "кнопка не найдена"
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
