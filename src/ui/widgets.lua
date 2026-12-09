-- Создание элементов интерфейса (без внешних библиотек, чтобы файл был один).
--
-- Раскладка намеренно «ручная»: позиции и высоты задаются явно, без
-- AutomaticSize. В игре AutomaticSize на nested-фреймах ведёт себя непредсказуемо
-- (карточки схлопывались в ноль), а фиксированные размеры работают всегда.
local Widgets = {}

Widgets.new = function(env)
    env = env or {}
    local Util = env.util
    local theme = env.theme

    local self = { util = Util, theme = theme }

    function self.create(className, props, children)
        local ok, object = pcall(Instance.new, className)
        if not ok or not object then
            Util.warn("не удалось создать %s: %s", tostring(className), tostring(object))
            return nil
        end
        for key, value in pairs(props or {}) do
            if key ~= "Parent" then
                local applied, why = pcall(function()
                    object[key] = value
                end)
                if not applied then
                    Util.warn("свойство %s=%s не применилось к %s: %s",
                        tostring(key), tostring(value), tostring(className), tostring(why))
                end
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

    -- Безопасная установка свойства Instance (в Roblox нельзя писать в объекты
    -- произвольные поля, поэтому всё идёт только через настоящие свойства).
    function self.set(instance, props)
        if not instance then
            return nil
        end
        for key, value in pairs(props or {}) do
            local applied, why = pcall(function()
                instance[key] = value
            end)
            if not applied then
                Util.warn("свойство %s не применилось: %s", tostring(key), tostring(why))
            end
        end
        return instance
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
            Size = UDim2.new(0, 100, 0, 16),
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

    -- Многострочная подсказка: высота считается по количеству строк, чтобы текст
    -- никогда не наезжал на соседние элементы (в Roblox TextLabel не растягивается сам).
    function self.wrappedHeight(text, size, width)
        local font = theme.font or Enum.Font.Gotham
        local ok, bounds = pcall(function()
            return game:GetService("TextService"):GetTextSize(tostring(text or ""), size or 11, font,
                Vector2.new(math.max(40, width or 300), 10000))
        end)
        if ok and type(bounds) == "Vector2" then
            return math.ceil(bounds.Y) + 6
        end
        -- Фолбэк без TextService: приблизительно 0.52 * размер шрифта на символ.
        local perLine = math.max(8, math.floor((width or 300) / ((size or 11) * 0.52)))
        local lines = 1
        for paragraph in (tostring(text or "") .. "\n"):gmatch("(.-)\n") do
            lines = lines + math.max(1, math.ceil(#paragraph / perLine)) - 1
        end
        return math.ceil(lines * (size or 11) * 1.25) + 6
    end

    function self.hint(parent, text, props)
        local options = {
            Size = UDim2.new(1, -24, 0, 30),
            TextSize = 11,
            TextColor3 = theme.muted,
            TextWrapped = true,
            TextYAlignment = Enum.TextYAlignment.Top,
            Parent = parent,
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        local width = 300
        if options.Size and options.Size.X then
            local parentWidth = 320
            local rawParent = rawget(parent, "Size")
            if rawParent and type(rawParent) == "userdata" then
                parentWidth = rawParent.X.Offset + rawParent.X.Scale * 320
            end
            width = options.Size.X.Offset + options.Size.X.Scale * parentWidth
        end
        options.Size = UDim2.new(options.Size.X.Scale, options.Size.X.Offset, 0,
            self.wrappedHeight(text, options.TextSize, width))
        local label = self.label(parent, text, options)
        return label
    end

    --------------------------------------------------------------------------
    -- Иконки валют
    --
    -- Roblox не умеет рисовать emoji: вместо 🪙/💎/⭐ показывается квадрат.
    -- Поэтому иконки нарисованы из простых фигур (ImageLabel с rbxassetid тоже
    -- требует загрузки ассета — а фигуры видны всегда и не зависят от сети).
    -- kind: "coin" | "gem" | "star" | "ticket"
    --------------------------------------------------------------------------
    function self.icon(parent, kind, props)
        local size = (props and props.Size) or UDim2.new(0, 16, 0, 16)
        local position = (props and props.Position) or UDim2.new(0, 0, 0, 0)
        local holder = self.frame(parent, {
            BackgroundTransparency = 1,
            Size = size,
            Position = position,
        })
        local function part(className, partProps)
            return self.create(className, partProps)
        end
        if kind == "coin" then
            local disc = part("Frame", {
                BackgroundColor3 = theme.yellow,
                Size = UDim2.new(1, 0, 1, 0),
                Parent = holder,
            })
            self.corner(disc, UDim.new(1, 0))
            self.stroke(disc, Color3.fromRGB(150, 110, 20), 1)
            -- Внутренняя «монетка» меньшего диаметра.
            local inner = part("Frame", {
                BackgroundTransparency = 1,
                Size = UDim2.new(0.55, 0, 0.55, 0),
                Position = UDim2.new(0.225, 0, 0.225, 0),
                Parent = holder,
            })
            self.corner(inner, UDim.new(1, 0))
            self.stroke(inner, Color3.fromRGB(150, 110, 20), 1)
        elseif kind == "gem" then
            -- Ромб: квадрат, повёрнутый на 45°.
            local diamond = part("Frame", {
                BackgroundColor3 = theme.blue,
                Size = UDim2.new(0.72, 0, 0.72, 0),
                Position = UDim2.new(0.14, 0, 0.14, 0),
                Parent = holder,
            })
            self.corner(diamond, UDim.new(0, 1))
            self.stroke(diamond, Color3.fromRGB(30, 90, 170), 1)
            pcall(function()
                diamond.Rotation = 45
            end)
            local shine = part("Frame", {
                BackgroundColor3 = Color3.fromRGB(255, 255, 255),
                BackgroundTransparency = 0.45,
                Size = UDim2.new(0.22, 0, 0.22, 0),
                Position = UDim2.new(0.3, 0, 0.26, 0),
                Parent = holder,
            })
            self.corner(shine, UDim.new(1, 0))
        elseif kind == "star" then
            -- Пятиконечная звезда: две наклонённые полосы крест-накрест + верх.
            local bar = part("Frame", {
                BackgroundColor3 = theme.green,
                Size = UDim2.new(0.86, 0, 0.26, 0),
                Position = UDim2.new(0.07, 0, 0.3, 0),
                Parent = holder,
            })
            self.corner(bar, UDim.new(1, 0))
            local bar2 = part("Frame", {
                BackgroundColor3 = theme.green,
                Size = UDim2.new(0.86, 0, 0.26, 0),
                Position = UDim2.new(0.07, 0, 0.45, 0),
                Parent = holder,
            })
            self.corner(bar2, UDim.new(1, 0))
            local top = part("Frame", {
                BackgroundColor3 = theme.green,
                Size = UDim2.new(0.3, 0, 0.5, 0),
                Position = UDim2.new(0.35, 0, 0.06, 0),
                Parent = holder,
            })
            self.corner(top, UDim.new(0, 3))
        elseif kind == "ticket" then
            local body = part("Frame", {
                BackgroundColor3 = theme.green,
                Size = UDim2.new(1, 0, 0.72, 0),
                Position = UDim2.new(0, 0, 0.14, 0),
                Parent = holder,
            })
            self.corner(body, UDim.new(0, 3))
            -- «Корешок» билета.
            local stub = part("Frame", {
                BackgroundColor3 = theme.panel,
                Size = UDim2.new(0, 2, 0.72, 0),
                Position = UDim2.new(0.62, 0, 0.14, 0),
                Parent = holder,
            })
            self.corner(stub, UDim.new(1, 0))
        end
        return holder
    end

    function self.button(parent, text, props)
        local options = {
            Size = UDim2.new(0, 100, 0, 30),
            BackgroundColor3 = theme.panelAlt,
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
            self.corner(button, theme.radiusSmall)
            local baseColor = button.BackgroundColor3
            local function lighten(amount)
                return Color3.fromRGB(
                    math.min(255, math.floor(baseColor.R * 255 + amount)),
                    math.min(255, math.floor(baseColor.G * 255 + amount)),
                    math.min(255, math.floor(baseColor.B * 255 + amount))
                )
            end
            button.MouseEnter:Connect(function()
                pcall(function()
                    button.BackgroundColor3 = lighten(22)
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

    -- Скролл-контейнер. Высоту полотна (CanvasSize) задаёт вызывающий код.
    function self.scroll(parent, props)
        local options = {
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ScrollBarThickness = 4,
            CanvasSize = UDim2.new(0, 0, 0, 0),
            ScrollingDirection = Enum.ScrollingDirection.Y,
            Parent = parent,
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        local frame = self.create("ScrollingFrame", options)
        return frame
    end

    -- Карточка фиксированной высоты (элементы внутри позиционируются вручную).
    function self.card(parent, props)
        local options = {
            BackgroundColor3 = theme.card,
            Size = UDim2.new(1, 0, 0, 0),
            BorderSizePixel = 0,
            Parent = parent,
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        local card = self.create("Frame", options)
        self.corner(card, theme.radius)
        return card
    end

    function self.divider(parent, props)
        local options = {
            BackgroundColor3 = theme.stroke,
            BackgroundTransparency = 0.4,
            Size = UDim2.new(1, 0, 0, 1),
            BorderSizePixel = 0,
            Parent = parent,
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        return self.create("Frame", options)
    end

    function self.vlist(parent, padding)
        return self.create("UIListLayout", {
            Padding = UDim.new(0, padding or 6),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = parent,
        })
    end

    -- Заголовок карточки с иконкой-слешем слева.
    function self.cardTitle(card, text, color)
        return self.label(card, text, {
            Size = UDim2.new(1, -24, 0, 14),
            Position = UDim2.new(0, 12, 0, 8),
            TextColor3 = color or theme.muted,
            TextSize = 10,
            Font = theme.fontBold,
        })
    end

    function self.toggle(parent, labelText, initial, onChange)
        local row = self.frame(parent, {
            BackgroundColor3 = theme.panelAlt,
            Size = UDim2.new(1, 0, 0, 38),
        })
        self.corner(row, theme.radiusSmall)
        self.label(row, labelText, {
            Size = UDim2.new(1, -74, 1, 0),
            Position = UDim2.new(0, 12, 0, 0),
            TextSize = 12,
            TextWrapped = true,
            TextYAlignment = Enum.TextYAlignment.Center,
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
        local control = {
            frame = row,
            click = click,
            getValue = function()
                return state
            end,
            setValue = function(value)
                state = value and true or false
                paint()
            end,
        }
        return control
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
        local bar = {
            track = track,
            fill = fill,
            setPercent = function(value, fillColor)
                pcall(function()
                    fill.Size = UDim2.new(Util.clamp(value or 0, 0, 100) / 100, 0, 1, 0)
                    if fillColor then
                        fill.BackgroundColor3 = fillColor
                    end
                end)
            end,
            setSize = function(size, position)
                self.set(track, { Size = size, Position = position })
            end,
        }
        return bar
    end

    -- Строка «подпись — значение» фиксированной высоты.
    function self.statRow(parent, title, props)
        local options = {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 18),
        }
        for key, value in pairs(props or {}) do
            options[key] = value
        end
        local row = self.frame(parent, options)
        local shift = 0
        if options.icon then
            self.icon(row, options.icon, {
                Size = UDim2.new(0, 12, 0, 12),
                Position = UDim2.new(0, 0, 0.5, -6),
            })
            shift = 18
        end
        self.label(row, title, {
            Size = UDim2.new(0.58, -shift, 1, 0),
            Position = UDim2.new(0, shift, 0, 0),
            TextColor3 = theme.muted,
            TextSize = 12,
        })
        local value = self.label(row, "—", {
            Size = UDim2.new(0.42, -2, 1, 0),
            Position = UDim2.new(0.58, 0, 0, 0),
            TextColor3 = theme.text,
            TextXAlignment = Enum.TextXAlignment.Right,
            TextSize = 12,
            Font = theme.fontBold,
        })
        return {
            frame = row,
            value = value,
            setValue = function(text, color)
                pcall(function()
                    value.Text = text or "—"
                    value.TextColor3 = color or theme.text
                end)
            end,
        }
    end

    function self.chip(parent, text, color)
        local chip = self.create("TextLabel", {
            BackgroundColor3 = color or theme.panelAlt,
            Font = theme.fontBold,
            TextSize = 10,
            TextColor3 = theme.text,
            Text = text or "",
            BorderSizePixel = 0,
            Parent = parent,
        })
        self.corner(chip, UDim.new(1, 0))
        return {
            frame = chip,
            setColor = function(newColor)
                pcall(function()
                    chip.BackgroundColor3 = newColor
                end)
            end,
            setText = function(text)
                pcall(function()
                    chip.Text = text
                end)
            end,
        }
    end

    -- Поле ввода с подписью сверху; height = высота под подпись + поле.
    function self.field(parent, caption, placeholder, value)
        local holder = self.frame(parent, {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 44),
        })
        self.label(holder, caption, {
            Size = UDim2.new(1, 0, 0, 14),
            TextColor3 = theme.muted,
            TextSize = 10,
        })
        local box = self.textBox(holder, placeholder, {
            Size = UDim2.new(1, 0, 0, 28),
            Position = UDim2.new(0, 0, 0, 15),
            Text = value or "",
        })
        return box, holder
    end

    return self
end

return Widgets
