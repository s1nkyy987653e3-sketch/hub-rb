-- Создание элементов интерфейса (без внешних библиотек, чтобы файл был один).
local Widgets = {}

Widgets.new = function(env)
    env = env or {}
    local Util = env.util
    local theme = env.theme

    local self = {}

    function self.create(className, props, children)
        local ok, object = pcall(Instance.new, className)
        if not ok or not object then
            Util.warn("не удалось создать %s: %s", tostring(className), tostring(object))
            return nil
        end
        for key, value in pairs(props or {}) do
            if key ~= "Parent" then
                pcall(function()
                    object[key] = value
                end)
            end
        end
        for _, child in ipairs(children or {}) do
            if child then
                pcall(function()
                    child.Parent = object
                end)
            end
        end
        if props and props.Parent then
            pcall(function()
                object.Parent = props.Parent
            end)
        end
        return object
    end

    function self.corner(parent, radius)
        self.create("UICorner", {
            CornerRadius = radius or theme.radius,
            Parent = parent,
        })
        return parent
    end

    function self.stroke(parent, color, thickness)
        return self.create("UIStroke", {
            Color = color or theme.stroke,
            Thickness = thickness or 1,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
            Parent = parent,
        })
    end

    function self.padding(parent, all)
        return self.create("UIPadding", {
            PaddingTop = UDim.new(0, all),
            PaddingBottom = UDim.new(0, all),
            PaddingLeft = UDim.new(0, all),
            PaddingRight = UDim.new(0, all),
            Parent = parent,
        })
    end

    function self.frame(parent, props)
        local options = {
            BackgroundColor3 = theme.panel,
            BorderSizePixel = 0,
            Parent = parent,
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        return self.create("Frame", options)
    end

    function self.label(parent, text, props)
        local options = {
            BackgroundTransparency = 1,
            Font = theme.font,
            TextSize = 14,
            TextColor3 = theme.text,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Center,
            Text = text or "",
            Parent = parent,
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        return self.create("TextLabel", options)
    end

    function self.button(parent, text, props)
        local options = {
            BackgroundColor3 = theme.caption or theme.panelAlt,
            AutoButtonColor = false,
            Font = theme.fontBold,
            TextSize = 13,
            TextColor3 = theme.text,
            Text = text or "",
            BorderSizePixel = 0,
            Parent = parent,
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        local button = self.create("TextButton", options)
        if button then
            self.corner(button, props and props.CornerRadius or theme.radiusSmall)
            local baseColor = button.BackgroundColor3
            button.MouseEnter:Connect(function()
                pcall(function()
                    button.BackgroundColor3 = Color3.fromRGB(
                        math.min(255, baseColor.R * 255 + 22),
                        math.min(255, baseColor.G * 255 + 22),
                        math.min(255, baseColor.B * 255 + 22)
                    )
                end)
            end)
            button.MouseLeave:Connect(function()
                pcall(function()
                    button.BackgroundColor3 = baseColor
                end)
            end)
        end
        return button
    end

    function self.textBox(parent, placeholder, props)
        local options = {
            BackgroundColor3 = theme.panelAlt,
            Font = theme.font,
            TextSize = 13,
            TextColor3 = theme.text,
            PlaceholderText = placeholder or "",
            PlaceholderColor3 = theme.muted,
            Text = "",
            ClearTextOnFocus = false,
            BorderSizePixel = 0,
            TextXAlignment = Enum.TextXAlignment.Left,
            Parent = parent,
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        local box = self.create("TextBox", options)
        self.corner(box, theme.radiusSmall)
        self.stroke(box, theme.stroke, 1)
        return box
    end

    function self.scroll(parent, props)
        local options = {
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ScrollBarThickness = 4,
            CanvasSize = UDim2.new(0, 0, 0, 0),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            Parent = parent,
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        local frame = self.create("ScrollingFrame", options)
        self.create("UIPadding", {
            PaddingRight = UDim.new(0, 6),
            PaddingTop = UDim.new(0, 2),
            PaddingBottom = UDim.new(0, 2),
            Parent = frame,
        })
        self.create("UIListLayout", {
            Padding = UDim.new(0, 8),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = frame,
        })
        return frame
    end

    -- Вертикальный список внутри карточки: элементы не накладываются друг на друга,
    -- а высота карточки подстраивается сама.
    function self.vlist(parent, padding)
        return self.create("UIListLayout", {
            Padding = UDim.new(0, padding or 6),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = parent,
        })
    end

    function self.divider(parent, props)
        return self.create("Frame", {
            BackgroundColor3 = theme.stroke,
            Size = UDim2.new(1, 0, 0, 1),
            BorderSizePixel = 0,
            Parent = parent,
        })
    end

    function self.toggle(parent, labelText, initial, onChange)
        local row = self.frame(parent, {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(1, 0, 0, 38),
        })
        self.corner(row, theme.radiusSmall)
        self.label(row, labelText, {
            Size = UDim2.new(1, -70, 1, 0),
            Position = UDim2.new(0, 12, 0, 0),
            TextSize = 13,
        })
        local track = self.frame(row, {
            BackgroundColor3 = initial and theme.accent or theme.stroke,
            Size = UDim2.new(0, 40, 0, 20),
            Position = UDim2.new(1, -52, 0.5, -10),
        })
        self.corner(track, UDim.new(1, 0))
        local knob = self.frame(track, {
            BackgroundColor3 = Color3.fromRGB(255, 255, 255),
            Size = UDim2.new(0, 14, 0, 14),
            Position = initial and UDim2.new(1, -17, 0.5, -7) or UDim2.new(0, 3, 0.5, -7),
        })
        self.corner(knob, UDim.new(1, 0))
        local click = self.create("TextButton", {
            BackgroundTransparency = 1,
            Text = "",
            Size = UDim2.new(1, 0, 1, 0),
            Parent = row,
        })
        local state = initial and true or false
        local function paint()
            pcall(function()
                track.BackgroundColor3 = state and theme.accent or theme.stroke
                knob.Position = state and UDim2.new(1, -17, 0.5, -7) or UDim2.new(0, 3, 0.5, -7)
            end)
        end
        click.MouseButton1Click:Connect(function()
            state = not state
            paint()
            if onChange then
                pcall(onChange, state)
            end
        end)
        row.setValue = function(value)
            state = value and true or false
            paint()
        end
        return row
    end

    function self.progress(parent, percent, color)
        local track = self.frame(parent, {
            BackgroundColor3 = theme.stroke,
            Size = UDim2.new(1, 0, 0, 8),
        })
        self.corner(track, UDim.new(1, 0))
        local fill = self.frame(track, {
            BackgroundColor3 = color or theme.accent,
            Size = UDim2.new(Util.clamp(percent or 0, 0, 100) / 100, 0, 1, 0),
        })
        self.corner(fill, UDim.new(1, 0))
        track.setPercent = function(value, fillColor)
            pcall(function()
                fill.Size = UDim2.new(Util.clamp(value or 0, 0, 100) / 100, 0, 1, 0)
                if fillColor then
                    fill.BackgroundColor3 = fillColor
                end
            end)
        end
        return track
    end

    function self.card(parent, props)
        local options = {
            BackgroundColor3 = theme.card,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Parent = parent,
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        local card = self.create("Frame", options)
        self.corner(card, theme.radius)
        self.create("UIPadding", {
            PaddingTop = UDim.new(0, 10),
            PaddingBottom = UDim.new(0, 10),
            PaddingLeft = UDim.new(0, 12),
            PaddingRight = UDim.new(0, 12),
            Parent = card,
        })
        return card
    end

    function self.statRow(parent, title)
        local row = self.frame(parent, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 22),
        })
        self.label(row, title, {
            Size = UDim2.new(0.55, 0, 1, 0),
            TextColor3 = theme.muted,
            TextSize = 13,
        })
        local value = self.label(row, "—", {
            Size = UDim2.new(0.45, -4, 1, 0),
            Position = UDim2.new(0.55, 0, 0, 0),
            TextColor3 = theme.text,
            TextXAlignment = Enum.TextXAlignment.Right,
            TextSize = 13,
            Font = theme.fontBold,
        })
        row.setValue = function(text, color)
            pcall(function()
                value.Text = text or "—"
                value.TextColor3 = color or theme.text
            end)
        end
        return row
    end

    function self.chip(parent, text, color)
        local chip = self.create("TextLabel", {
            BackgroundColor3 = color or theme.panelAlt,
            Font = theme.fontBold,
            TextSize = 11,
            TextColor3 = theme.text,
            Text = text or "",
            Size = UDim2.new(0, 0, 0, 20),
            AutomaticSize = Enum.AutomaticSize.X,
            BorderSizePixel = 0,
            Parent = parent,
        })
        self.corner(chip, UDim.new(1, 0))
        self.create("UIPadding", {
            PaddingLeft = UDim.new(0, 8),
            PaddingRight = UDim.new(0, 8),
            Parent = chip,
        })
        chip.setColor = function(newColor)
            pcall(function()
                chip.BackgroundColor3 = newColor
            end)
        end
        return chip
    end

    return self
end

return Widgets
