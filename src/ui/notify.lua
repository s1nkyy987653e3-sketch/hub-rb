-- Всплывающие уведомления в правом верхнем углу.
local Notify = {}

Notify.new = function(env)
    env = env or {}
    local theme = env.theme
    local widgets = env.widgets
    local Util = env.util

    local self = {
        enabled = true,
        items = {},
        maxItems = 4,
    }

    local function parentGui()
        local api = env.api
        if api then
            local player = api.localPlayer()
            if player then
                local gui = api.resolvePath(player, "PlayerGui")
                if gui then
                    return gui
                end
            end
        end
        return nil
    end

    function self.push(text, kind)
        if not self.enabled then
            return nil
        end
        local gui = parentGui()
        if not gui then
            return nil
        end
        local color = theme.panel
        local accent = theme.accent
        if kind == "success" then
            accent = theme.green
        elseif kind == "error" then
            accent = theme.red
        elseif kind == "warn" then
            accent = theme.yellow
        end

        local holder = gui:FindFirstChild("TDSHubNotifications")
        if holder == nil then
            holder = widgets.create("ScreenGui", {
                Name = "TDSHubNotifications",
                ResetOnSpawn = false,
                IgnoreGuiInset = true,
                DisplayOrder = 100000,
                Parent = gui,
            })
        end

        local frame = widgets.frame(holder, {
            BackgroundColor3 = color,
            Size = UDim2.new(0, 260, 0, 44),
            Position = UDim2.new(1, -20, 0, 20),
            AnchorPoint = Vector2.new(1, 0),
        })
        widgets.corner(frame, theme.radiusSmall)
        widgets.stroke(frame, accent, 1)
        widgets.create("Frame", {
            BackgroundColor3 = accent,
            Size = UDim2.new(0, 3, 1, 0),
            BorderSizePixel = 0,
            Parent = frame,
        })
        widgets.label(frame, text, {
            Size = UDim2.new(1, -24, 1, 0),
            Position = UDim2.new(0, 14, 0, 0),
            TextWrapped = true,
            TextSize = 12,
            TextYAlignment = Enum.TextYAlignment.Center,
        })
        table.insert(self.items, 1, frame)
        while #self.items > self.maxItems do
            local oldest = table.remove(self.items)
            if oldest then
                oldest:Destroy()
            end
        end

        local spawnFn = type(task) == "table" and task.spawn or function(fn) pcall(fn) end
        spawnFn(function()
            local waitFn = type(task) == "table" and task.wait or wait
            pcall(waitFn, 3.5)
            pcall(function()
                for index, item in ipairs(self.items) do
                    if item == frame then
                        table.remove(self.items, index)
                        break
                    end
                end
                frame:Destroy()
            end)
        end)
        Util.log("уведомление: %s", text)
        return frame
    end

    function self.success(text)
        return self.push(text, "success")
    end

    function self.error(text)
        return self.push(text, "error")
    end

    function self.warn(text)
        return self.push(text, "warn")
    end

    return self
end

return Notify
