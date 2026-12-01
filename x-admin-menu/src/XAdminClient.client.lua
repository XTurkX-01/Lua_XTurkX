--[[
	X ADMIN MENÜ - ARAYÜZ (LocalScript)
	Yer: ServerScriptService > XAdminServer > XAdminClient
	Sunucu bu scripti yalnızca yetkili oyunculara kopyalar.
]]

-- ============================== GÖRSELLER ===================================
-- 0 bırakılırsa koda gömülü görseller (XAdminImages) kullanılır.
-- Roblox'a yüklersen buraya IMAGE ID yaz (yayınlanan oyunda en sağlam yol).
local LOGO_ASSET_ID = 0        -- assets/x-logo.png
local BACKGROUND_ASSET_ID = 0  -- assets/kara-delik.png
-- ============================================================================

local VERSION = "1.0.0"
local REPO_URL = "https://github.com/XTurkX-01/Lua_XTurkX"

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local TeleportService = game:GetService("TeleportService")
local Lighting = game:GetService("Lighting")
local StarterGui = game:GetService("StarterGui")
local AssetService = game:GetService("AssetService")

local player = Players.LocalPlayer
local gui = script.Parent
local remote = ReplicatedStorage:WaitForChild("XAdminRequest")
local eventRemote = ReplicatedStorage:WaitForChild("XAdminEvent")

local alive = true
local connections = {}
local function track(connection)
	table.insert(connections, connection)
	return connection
end

-- ============================== AYARLAR =====================================
local DEFAULTS = {
	walkOn = false, walkSpeed = 32, jumpOn = false, jumpPower = 75,
	fly = false, flySpeed = 60, flyVertical = 50, noclip = false, infJump = false,
	autoRespawn = false, respawnDelay = 1, keepPos = false,
	fullbright = false, fbBrightness = 2, camNoclip = false, perf = false,
	showFps = false, showPing = false, showCount = false, showCoords = false, hudPos = "top",
	antiAfk = false, afkMinutes = 18, autoRejoin = false, chatCmd = true,
	notifySuccess = true, notifyError = true, notifyWarning = true, notifyInfo = true,
	notifyTime = 3, notifyPos = "topRight",
	theme = "blackhole", accent = "theme", opacity = 95, bgOpacity = 22, scale = 100,
	font = "gotham", animations = true, orbSize = 58, orbSpin = 45,
	mobileButtons = true, mobileSize = 54, language = "tr",
	hideName = false, hideShot = true, confirm = true, autoSave = false, autoLoad = true,
	keyMenu = "RightControl", keyPanic = "End", keyFly = "F", keyNoclip = "None",
	keyJump = "None", keyBright = "None", keySpectate = "None",
}
local TRANSIENT = { fly = true, noclip = true } -- kayıttan otomatik açılmaz
local FEATURE_KEYS = {
	"walkOn", "jumpOn", "fly", "noclip", "infJump", "autoRespawn", "fullbright", "camNoclip",
	"perf", "showFps", "showPing", "showCount", "showCoords", "antiAfk", "autoRejoin", "hideName",
}
local LOOK_KEYS = {
	"theme", "accent", "opacity", "bgOpacity", "scale", "font", "animations", "orbSize",
	"orbSpin", "mobileButtons", "mobileSize", "language",
}

local S = table.clone(DEFAULTS)
local apply = {}     -- anahtar -> etkiyi uygulayan fonksiyon
local ranges = {}    -- slider sınırları
local choices = {}   -- dropdown değerleri
local refreshers = {}

local function L(tr, en)
	if S.language == "en" then return en end
	return tr
end

-- ============================== TEMA ========================================
local rgb = Color3.fromRGB
local THEMES = {
	blackhole = { bg = rgb(13, 5, 8), panel = rgb(30, 11, 16), row = rgb(42, 17, 24), text = rgb(250, 238, 240), sub = rgb(190, 150, 158), accent = rgb(225, 24, 40), off = rgb(84, 56, 63), art = rgb(255, 225, 225) },
	midnight = { bg = rgb(8, 11, 20), panel = rgb(16, 22, 38), row = rgb(25, 33, 54), text = rgb(235, 240, 255), sub = rgb(145, 158, 190), accent = rgb(60, 130, 246), off = rgb(55, 66, 94), art = rgb(210, 225, 255) },
	carbon = { bg = rgb(14, 14, 15), panel = rgb(26, 26, 28), row = rgb(38, 38, 41), text = rgb(244, 244, 245), sub = rgb(161, 161, 170), accent = rgb(225, 24, 40), off = rgb(72, 72, 78), art = rgb(255, 255, 255) },
	light = { bg = rgb(250, 246, 242), panel = rgb(240, 233, 228), row = rgb(228, 219, 214), text = rgb(30, 16, 18), sub = rgb(105, 84, 88), accent = rgb(196, 18, 34), off = rgb(170, 155, 152), art = rgb(25, 8, 10) },
}
local ACCENTS = {
	red = rgb(225, 24, 40), blue = rgb(60, 130, 246), green = rgb(34, 160, 90),
	purple = rgb(147, 80, 230), orange = rgb(234, 112, 20),
}
local FONTS = {
	gotham = { Enum.Font.Gotham, Enum.Font.GothamBold },
	source = { Enum.Font.SourceSans, Enum.Font.SourceSansBold },
	ubuntu = { Enum.Font.Ubuntu, Enum.Font.Ubuntu },
	mono = { Enum.Font.RobotoMono, Enum.Font.RobotoMono },
	arial = { Enum.Font.Arial, Enum.Font.ArialBold },
}

local function color(role)
	if role == "accent" and ACCENTS[S.accent] then
		return ACCENTS[S.accent]
	end
	if role == "white" then return rgb(255, 255, 255) end
	return THEMES[S.theme][role]
end

local painted, texts, fontUsers = {}, {}, {}

local function paint(object, property, role)
	painted[object] = painted[object] or {}
	painted[object][property] = role
	object[property] = color(role)
end

local function bindText(object, tr, en, property)
	property = property or "Text"
	texts[object] = { tr = tr, en = en, property = property }
	object[property] = L(tr, en)
end

local function setFont(object, bold)
	fontUsers[object] = bold and 2 or 1
	object.Font = FONTS[S.font][fontUsers[object]]
end

local function new(className, properties, parent)
	local object = Instance.new(className)
	for key, value in pairs(properties) do
		object[key] = value
	end
	object.Parent = parent
	return object
end

local function corner(object, radius)
	new("UICorner", { CornerRadius = UDim.new(0, radius or 6) }, object)
end

local function stroke(object, role, transparency)
	local line = new("UIStroke", {
		Thickness = 1, Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, object)
	paint(line, "Color", role)
	return line
end

local function label(parent, tr, en, properties, role, bold)
	local object = new("TextLabel", {
		BackgroundTransparency = 1, TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
	}, nil)
	for key, value in pairs(properties or {}) do
		object[key] = value
	end
	setFont(object, bold)
	paint(object, "TextColor3", role or "text")
	if tr then bindText(object, tr, en) end
	object.Parent = parent
	return object
end

local notify -- aşağıda tanımlanır

local function guard(callback, ...)
	local ok, err = pcall(callback, ...)
	if not ok then
		warn("[XAdmin] " .. tostring(err))
		notify("error", "İşlem başarısız oldu (ayrıntı Output'ta).", "Action failed (see Output).")
	end
end

local function button(parent, tr, en, properties, onClick, role)
	local object = new("TextButton", {
		BorderSizePixel = 0, TextSize = 12, AutoButtonColor = true,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, nil)
	for key, value in pairs(properties or {}) do
		object[key] = value
	end
	setFont(object, true)
	paint(object, "BackgroundColor3", role or "panel")
	paint(object, "TextColor3", role == "accent" and "white" or "text")
	if tr then bindText(object, tr, en) else object.Text = "" end
	corner(object, 6)
	object.Parent = parent
	if onClick then
		object.Activated:Connect(function()
			guard(onClick)
		end)
	end
	return object
end

local function purge(root)
	local list = root:GetDescendants()
	table.insert(list, root)
	for _, object in ipairs(list) do
		painted[object], texts[object], fontUsers[object] = nil, nil, nil
	end
	root:Destroy()
end

local function animate(object, goal)
	if S.animations then
		TweenService:Create(object, TweenInfo.new(0.15, Enum.EasingStyle.Quad), goal):Play()
	else
		for key, value in pairs(goal) do
			object[key] = value
		end
	end
end

-- ============================== ANA PENCERE =================================
local UI = { menuOpen = true, hidden = false, tab = "home" }

UI.window = new("Frame", {
	Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0,
	ClipsDescendants = true, Active = true,
}, gui)
paint(UI.window, "BackgroundColor3", "bg")
corner(UI.window, 12)
stroke(UI.window, "accent", 0.25)
UI.uiScale = new("UIScale", {}, UI.window)

UI.art = new("Frame", {
	Name = "Art", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -4, 0.5, 18), Size = UDim2.new(0.68, 0, 0.9, 0),
}, UI.window)
UI.artImage = new("ImageLabel", {
	BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ScaleType = Enum.ScaleType.Fit,
}, UI.art)
paint(UI.artImage, "ImageColor3", "art")

-- Görsel yüklenemezse çizilen basit kara delik
UI.artFallback = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, UI.art)
do
	local core = new("Frame", {
		Name = "Core", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(90, 90), BackgroundColor3 = rgb(0, 0, 0),
	}, UI.artFallback)
	corner(core, 999)
	stroke(core, "accent", 0.3)
	local ring = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(180, 42), BackgroundTransparency = 1, Rotation = 18,
	}, UI.artFallback)
	corner(ring, 999)
	stroke(ring, "accent", 0.3).Thickness = 5
end

UI.titleBar = new("Frame", { Size = UDim2.new(1, 0, 0, 42), BorderSizePixel = 0, Active = true }, UI.window)
paint(UI.titleBar, "BackgroundColor3", "panel")

UI.titleLogo = new("TextButton", {
	Text = "", Position = UDim2.fromOffset(6, 4), Size = UDim2.fromOffset(34, 34),
	BackgroundTransparency = 1,
}, UI.titleBar)

local function logoGraphic(parent)
	local fallback = new("TextLabel", {
		Size = UDim2.fromScale(1, 1), Text = "X", TextScaled = true,
		Font = Enum.Font.GothamBlack, TextColor3 = rgb(255, 60, 70),
		BackgroundColor3 = rgb(45, 4, 10),
	}, parent)
	corner(fallback, 999)
	local image = new("ImageLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, parent)
	return { image = image, fallback = fallback }
end

UI.logos = { logoGraphic(UI.titleLogo) }

label(UI.titleBar, "X ADMIN", "X ADMIN", {
	Position = UDim2.fromOffset(48, 5), Size = UDim2.new(1, -130, 0, 18), TextSize = 15,
}, "text", true)
UI.subtitle = label(UI.titleBar, nil, nil, {
	Position = UDim2.fromOffset(48, 22), Size = UDim2.new(1, -130, 0, 14), TextSize = 11,
}, "sub")

UI.search = new("TextBox", {
	Position = UDim2.fromOffset(8, 48), Size = UDim2.new(1, -16, 0, 28), BorderSizePixel = 0,
	ClearTextOnFocus = false, Text = "", TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left,
}, UI.window)
paint(UI.search, "BackgroundColor3", "row")
paint(UI.search, "TextColor3", "text")
paint(UI.search, "PlaceholderColor3", "sub")
bindText(UI.search, "Özellik ara...", "Search features...", "PlaceholderText")
setFont(UI.search)
corner(UI.search)
new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, UI.search)

local function scroller(parent)
	local frame = new("ScrollingFrame", {
		BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3,
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, parent)
	new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, frame)
	return frame
end

UI.sidebar = scroller(UI.window)
UI.content = scroller(UI.window)

UI.orb = new("TextButton", {
	Name = "Orb", Text = "", AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1,
	Visible = false, AutoButtonColor = false,
}, gui)
table.insert(UI.logos, logoGraphic(UI.orb))
do
	local ring = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, UI.orb)
	corner(ring, 999)
	stroke(ring, "accent", 0.1).Thickness = 2
end

-- ============================== BİLDİRİM ====================================
UI.toasts = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(240, 220), ZIndex = 20 }, gui)
UI.toastLayout = new("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, UI.toasts)

local toastList, toastCount = {}, 0
local NOTIFY_KEYS = { success = "notifySuccess", error = "notifyError", warning = "notifyWarning", info = "notifyInfo" }
local NOTIFY_COLORS = { success = rgb(34, 150, 80), error = rgb(190, 30, 45), warning = rgb(190, 120, 15), info = rgb(45, 95, 180) }

function notify(kind, tr, en)
	if not alive or not tr or UI.hidden or not S[NOTIFY_KEYS[kind]] then return end
	toastCount = toastCount + 1
	local toast = new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = NOTIFY_COLORS[kind], BorderSizePixel = 0,
		TextColor3 = rgb(255, 255, 255), TextWrapped = true, TextSize = 12,
		Font = FONTS[S.font][2], Text = L(tr, en or tr), LayoutOrder = toastCount, ZIndex = 21,
	}, UI.toasts)
	corner(toast, 8)
	new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, toast)
	table.insert(toastList, toast)
	while #toastList > 4 do
		table.remove(toastList, 1):Destroy()
	end
	task.delay(S.notifyTime, function()
		local index = table.find(toastList, toast)
		if index then
			table.remove(toastList, index)
			toast:Destroy()
		end
	end)
end

function apply.notifyPos(value)
	local right = value == "topRight" or value == "bottomRight"
	local bottom = value == "bottomLeft" or value == "bottomRight"
	UI.toasts.AnchorPoint = Vector2.new(right and 1 or 0, bottom and 1 or 0)
	UI.toasts.Position = UDim2.new(right and 1 or 0, right and -8 or 8, bottom and 1 or 0, bottom and -8 or 8)
	UI.toastLayout.VerticalAlignment = bottom and Enum.VerticalAlignment.Bottom or Enum.VerticalAlignment.Top
end

-- ============================== SUNUCU İSTEĞİ ===============================
local function request(action, argument)
	local ok, result = pcall(function()
		return remote:InvokeServer(action, argument)
	end)
	if not ok or type(result) ~= "table" then
		return { ok = false, tr = "Sunucuya ulaşılamadı.", en = "Could not reach the server." }
	end
	return result
end

local function report(result)
	if result.tr then
		notify(result.ok and "success" or "error", result.tr, result.en)
	end
end

local function ask(action, argument)
	task.spawn(function()
		report(request(action, argument))
	end)
end

-- ============================== AÇILIR PENCERE ==============================
local function closeModal()
	if UI.modal then
		purge(UI.modal)
		UI.modal = nil
	end
end

local function openModal(tr, en, height)
	closeModal()
	local overlay = new("TextButton", {
		Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), Modal = true,
		BackgroundColor3 = rgb(0, 0, 0), BackgroundTransparency = 0.45, ZIndex = 10,
	}, gui)
	local screenHeight = gui.AbsoluteSize.Y > 0 and gui.AbsoluteSize.Y or 360
	local panel = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(280, math.min(height, screenHeight - 16)), BorderSizePixel = 0,
		Active = true, ZIndex = 11,
	}, overlay)
	paint(panel, "BackgroundColor3", "bg")
	corner(panel, 10)
	stroke(panel, "accent", 0.2)
	label(panel, tr, en, {
		Position = UDim2.fromOffset(10, 6), Size = UDim2.new(1, -20, 0, 36), TextWrapped = true, ZIndex = 12,
	}, "text", true)
	UI.modal = overlay
	return panel
end

local function confirmThen(tr, en, onYes)
	if not S.confirm then
		guard(onYes)
		return
	end
	local panel = openModal(tr, en, 94)
	button(panel, "Evet", "Yes", { Position = UDim2.new(0, 10, 1, -44), Size = UDim2.new(0.5, -14, 0, 34), ZIndex = 12 }, function()
		closeModal()
		onYes()
	end, "accent")
	button(panel, "Vazgeç", "Cancel", { Position = UDim2.new(0.5, 4, 1, -44), Size = UDim2.new(0.5, -14, 0, 34), ZIndex = 12 }, closeModal)
end

-- Roblox'ta oyun scriptleri panoya yazamaz: metin seçili gösterilir.
local function showCopy(tr, en, value)
	local panel = openModal(tr, en, 140)
	local box = new("TextBox", {
		Position = UDim2.fromOffset(10, 46), Size = UDim2.new(1, -20, 0, 40), BorderSizePixel = 0,
		Text = value, TextEditable = false, ClearTextOnFocus = false, TextWrapped = true,
		TextSize = 12, ZIndex = 12,
	}, panel)
	paint(box, "BackgroundColor3", "row")
	paint(box, "TextColor3", "text")
	setFont(box)
	corner(box)
	button(panel, "Kapat (metni basılı tutup kopyala)", "Close (hold the text to copy)", {
		Position = UDim2.new(0, 10, 1, -42), Size = UDim2.new(1, -20, 0, 32), ZIndex = 12,
	}, closeModal)
	task.defer(function()
		if box.Parent then
			box:CaptureFocus()
			box.SelectionStart = 1
			box.CursorPosition = #value + 1
		end
	end)
end

-- ============================== SÜRÜKLEME ===================================
local drag
local function isPress(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function beginDrag(input, onMove, onEnd)
	if drag or not isPress(input) then return end
	drag = { input = input, start = input.Position, onMove = onMove, onEnd = onEnd, moved = false }
end

track(UserInputService.InputChanged:Connect(function(input)
	if not drag then return end
	local mouse = drag.input.UserInputType == Enum.UserInputType.MouseButton1
		and input.UserInputType == Enum.UserInputType.MouseMovement
	if input ~= drag.input and not mouse then return end
	local delta = input.Position - drag.start
	if math.abs(delta.X) + math.abs(delta.Y) > 7 then
		drag.moved = true
	end
	drag.onMove(input.Position, delta, drag.moved)
end))

track(UserInputService.InputEnded:Connect(function(input)
	if not drag then return end
	local mouse = drag.input.UserInputType == Enum.UserInputType.MouseButton1
		and input.UserInputType == Enum.UserInputType.MouseButton1
	if input == drag.input or mouse then
		local finished = drag
		drag = nil
		if finished.onEnd then
			guard(finished.onEnd, finished.moved)
		end
	end
end))

-- ============================== YERLEŞİM ====================================
local function screenSize()
	local size = gui.AbsoluteSize
	if size.X < 10 or size.Y < 10 then
		local camera = workspace.CurrentCamera
		size = camera and camera.ViewportSize or Vector2.new(800, 450)
	end
	return size
end

local function clampCenter(position, width, height)
	local screen = screenSize()
	local x = math.clamp(position.X, width / 2, math.max(width / 2, screen.X - width / 2))
	local y = math.clamp(position.Y, height / 2, math.max(height / 2, screen.Y - height / 2))
	return Vector2.new(x, y)
end

local function layout()
	local screen = screenSize()
	local wanted = S.scale / 100
	local width = math.clamp(math.floor(screen.X / wanted) - 16, 300, 470)
	local height = math.clamp(math.floor(screen.Y / wanted) - 16, 230, 320)
	local scale = math.min(wanted, (screen.X - 8) / width, (screen.Y - 8) / height)
	UI.uiScale.Scale = scale
	UI.window.Size = UDim2.fromOffset(width, height)
	UI.windowPos = clampCenter(UI.windowPos or Vector2.new(screen.X / 2, screen.Y / 2), width * scale, height * scale)
	UI.window.Position = UDim2.fromOffset(UI.windowPos.X, UI.windowPos.Y)

	local side = width < 400 and 84 or 104
	UI.sidebar.Position = UDim2.fromOffset(8, 82)
	UI.sidebar.Size = UDim2.new(0, side, 1, -90)
	UI.content.Position = UDim2.fromOffset(side + 14, 82)
	UI.content.Size = UDim2.new(1, -(side + 20), 1, -90)

	UI.orb.Size = UDim2.fromOffset(S.orbSize, S.orbSize)
	UI.orbPos = clampCenter(UI.orbPos or Vector2.new(S.orbSize, screen.Y * 0.4), S.orbSize, S.orbSize)
	UI.orb.Position = UDim2.fromOffset(UI.orbPos.X, UI.orbPos.Y)
end

local function showState()
	UI.window.Visible = not UI.hidden and UI.menuOpen
	UI.orb.Visible = not UI.hidden and not UI.menuOpen
end

local function setMenu(open)
	UI.menuOpen = open
	UI.hidden = false
	if not open then closeModal() end
	showState()
	layout()
end

UI.titleBar.InputBegan:Connect(function(input)
	local origin = UI.windowPos
	beginDrag(input, function(_, delta)
		UI.windowPos = origin + Vector2.new(delta.X, delta.Y)
		layout()
	end)
end)

-- Balona dokun: aç. Sürükle: taşı.
UI.orb.InputBegan:Connect(function(input)
	local origin = UI.orbPos
	beginDrag(input, function(_, delta, moved)
		if moved then
			UI.orbPos = origin + Vector2.new(delta.X, delta.Y)
			layout()
		end
	end, function(moved)
		if not moved then setMenu(true) end
	end)
end)

UI.titleLogo.Activated:Connect(function()
	setMenu(false)
end)

-- ============================== ÖZELLİK DURUMU ==============================
local bulk, saveToken = false, 0

local function refresh(key)
	for _, callback in ipairs(refreshers[key] or {}) do
		callback()
	end
end

local function refreshAll()
	for key in pairs(refreshers) do
		refresh(key)
	end
end

local function persistable()
	local copy = {}
	for key in pairs(DEFAULTS) do
		if not TRANSIENT[key] then
			copy[key] = S[key]
		end
	end
	return copy
end

local function markDirty(key)
	if bulk or not alive or not (S.autoSave or key == "autoSave" or key == "autoLoad") then return end
	saveToken = saveToken + 1
	local token = saveToken
	task.delay(6, function()
		if alive and token == saveToken then
			local result = request("save", persistable())
			if not result.ok then report(result) end
		end
	end)
end

local function set(key, value)
	local previous = S[key]
	if previous == value then return true end
	S[key] = value
	local success = true
	if apply[key] then
		local ok, result = pcall(apply[key], value)
		if not ok or result == false then
			success = false
			if not ok then
				warn("[XAdmin] " .. key .. ": " .. tostring(result))
				notify("error", "Özellik uygulanamadı.", "Could not apply the feature.")
			end
			if type(value) == "boolean" then
				S[key] = false
			else
				S[key] = previous
			end
			pcall(apply[key], S[key])
		end
	end
	refresh(key)
	markDirty(key)
	return success
end

local function validKey(name)
	if name == "None" then return true end
	local ok, code = pcall(function() return Enum.KeyCode[name] end)
	return ok and code ~= nil
end

local function applyConfig(data)
	bulk = true
	for key, default in pairs(DEFAULTS) do
		local value = data[key]
		if not TRANSIENT[key] and type(value) == type(default) then
			local valid = true
			if ranges[key] then
				value = math.clamp(value, ranges[key][1], ranges[key][2])
			elseif choices[key] then
				valid = table.find(choices[key], value) ~= nil
			elseif string.sub(key, 1, 3) == "key" and type(value) == "string" then
				valid = validKey(value)
			end
			if valid then set(key, value) end
		end
	end
	bulk = false
	refreshAll()
end

-- Birden fazla ayar aynı Roblox özelliğini değiştirse bile eski değer korunur.
local Override = { entries = {} }

local function same(a, b)
	if type(a) == "number" and type(b) == "number" then
		return math.abs(a - b) < 0.01
	end
	return a == b
end

local function currentValue(entry)
	return entry.values[entry.order[#entry.order]]
end

function Override.set(owner, object, property, value)
	local byProperty = Override.entries[object]
	if not byProperty then
		byProperty = {}
		Override.entries[object] = byProperty
	end
	local entry = byProperty[property]
	if not entry then
		entry = { original = object[property], values = {}, order = {} }
		byProperty[property] = entry
	end
	if entry.values[owner] == nil then
		table.insert(entry.order, owner)
	end
	entry.values[owner] = value
	object[property] = currentValue(entry)
	if not entry.connection then
		entry.connection = object:GetPropertyChangedSignal(property):Connect(function()
			if #entry.order > 0 and not same(object[property], currentValue(entry)) then
				entry.original = object[property] -- oyun değeri değiştirdi: hatırla
				object[property] = currentValue(entry)
			end
		end)
	end
end

function Override.release(owner)
	for object, byProperty in pairs(Override.entries) do
		for property, entry in pairs(byProperty) do
			local index = table.find(entry.order, owner)
			if index then
				table.remove(entry.order, index)
				entry.values[owner] = nil
				if #entry.order == 0 then
					if entry.connection then entry.connection:Disconnect() end
					byProperty[property] = nil
					pcall(function() object[property] = entry.original end)
				else
					pcall(function() object[property] = currentValue(entry) end)
				end
			end
		end
		if next(byProperty) == nil then
			Override.entries[object] = nil
		end
	end
end

-- ============================== KARAKTER ====================================
local Char = { token = 0, connections = {} }

local function isAliveCharacter()
	return Char.humanoid ~= nil and Char.root ~= nil and Char.root.Parent ~= nil and Char.humanoid.Health > 0
end

local function applyWalk()
	if S.walkOn and Char.humanoid then
		Override.set("walk", Char.humanoid, "WalkSpeed", S.walkSpeed)
	end
end

local function applyJump()
	if S.jumpOn and Char.humanoid then
		Override.set("jump", Char.humanoid, "UseJumpPower", true)
		Override.set("jump", Char.humanoid, "JumpPower", S.jumpPower)
	end
end

function apply.walkOn(on) if on then applyWalk() else Override.release("walk") end end
function apply.walkSpeed() applyWalk() end
function apply.jumpOn(on) if on then applyJump() else Override.release("jump") end end
function apply.jumpPower() applyJump() end

-- ----------------------------- Uçma -----------------------------------------
local Fly = { up = false, down = false }
task.spawn(function()
	pcall(function()
		local module = player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 10)
		Fly.controls = require(module):GetControls()
	end)
end)

function Fly.stop()
	if not Fly.parts then return end
	for _, part in ipairs(Fly.parts) do
		part:Destroy()
	end
	Fly.parts = nil
	Override.release("fly")
	if Char.humanoid and Char.humanoid.Health > 0 then
		Char.humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
end

function Fly.start()
	if Fly.parts or not isAliveCharacter() then return end
	Char.humanoid.Sit = false
	local attachment = new("Attachment", { Name = "XFlyAttachment" }, Char.root)
	local velocity = new("LinearVelocity", {
		Attachment0 = attachment, MaxForce = math.huge, VectorVelocity = Vector3.zero,
		RelativeTo = Enum.ActuatorRelativeTo.World,
	}, Char.root)
	local align = new("AlignOrientation", {
		Attachment0 = attachment, Mode = Enum.OrientationAlignmentMode.OneAttachment,
		MaxTorque = math.huge, Responsiveness = 60, CFrame = Char.root.CFrame,
	}, Char.root)
	Fly.velocity, Fly.align = velocity, align
	Fly.parts = { velocity, align, attachment }
	Override.set("fly", Char.humanoid, "PlatformStand", true)
end

function Fly.moveVector(camera)
	if Fly.controls then
		local ok, vector = pcall(function() return Fly.controls:GetMoveVector() end)
		if ok then return vector end
	end
	local direction = Char.humanoid.MoveDirection
	local frame = camera.CFrame
	return Vector3.new(direction:Dot(frame.RightVector), 0, -direction:Dot(frame.LookVector))
end

local function held(...)
	for _, key in ipairs({ ... }) do
		if UserInputService:IsKeyDown(key) then return 1 end
	end
	return 0
end

function Fly.step()
	if not Fly.parts or not isAliveCharacter() then return end
	local camera = workspace.CurrentCamera
	if not camera then return end
	local velocity = Vector3.zero
	if not UI.spectating and not UserInputService:GetFocusedTextBox() then
		local move = Fly.moveVector(camera)
		local frame = camera.CFrame
		velocity = (frame.RightVector * move.X - frame.LookVector * move.Z) * S.flySpeed
		local up = math.max(held(Enum.KeyCode.Space, Enum.KeyCode.E), Fly.up and 1 or 0)
		local down = math.max(held(Enum.KeyCode.LeftControl, Enum.KeyCode.Q), Fly.down and 1 or 0)
		velocity = velocity + Vector3.new(0, (up - down) * S.flyVertical, 0)
		local look = Vector3.new(frame.LookVector.X, 0, frame.LookVector.Z)
		if look.Magnitude > 0.05 then
			Fly.align.CFrame = CFrame.lookAt(Vector3.zero, look.Unit)
		end
	end
	Fly.velocity.VectorVelocity = velocity
end

-- Mobil yükselme / alçalma tuşları
local function holdButton(text, field)
	local object = button(gui, text, text, { Visible = false, TextSize = 22, BackgroundTransparency = 0.25 })
	local active
	object.InputBegan:Connect(function(input)
		if isPress(input) then
			active = input
			Fly[field] = true
		end
	end)
	track(UserInputService.InputEnded:Connect(function(input)
		if input == active then
			active = nil
			Fly[field] = false
		end
	end))
	return object
end
UI.flyUp = holdButton("▲", "up")
UI.flyDown = holdButton("▼", "down")

local function updateMobile()
	local visible = S.fly and S.mobileButtons and UserInputService.TouchEnabled and not UI.hidden
	local size = S.mobileSize
	UI.flyUp.Visible, UI.flyDown.Visible = visible, visible
	UI.flyUp.Size = UDim2.fromOffset(size, size)
	UI.flyDown.Size = UDim2.fromOffset(size, size)
	UI.flyUp.Position = UDim2.new(1, -size - 12, 0.5, -size - 5)
	UI.flyDown.Position = UDim2.new(1, -size - 12, 0.5, 5)
	if not visible then Fly.up, Fly.down = false, false end
end

function apply.fly(on)
	if on then Fly.start() else Fly.stop() end
	updateMobile()
end
function apply.mobileButtons() updateMobile() end
function apply.mobileSize() updateMobile() end
track(RunService.Heartbeat:Connect(function() Fly.step() end))

-- ----------------------------- Noclip ---------------------------------------
local Noclip = {}

function Noclip.stop()
	if not Noclip.step then return end
	Noclip.step:Disconnect()
	Noclip.added:Disconnect()
	for part in pairs(Noclip.changed) do
		pcall(function() part.CanCollide = true end)
	end
	Noclip.step, Noclip.added, Noclip.parts, Noclip.changed = nil, nil, nil, nil
end

function Noclip.start()
	local character = player.Character
	if Noclip.step or not character then return end
	local parts, changed = {}, {}
	local function add(object)
		if object:IsA("BasePart") then table.insert(parts, object) end
	end
	for _, object in ipairs(character:GetDescendants()) do add(object) end
	Noclip.parts, Noclip.changed = parts, changed
	Noclip.added = character.DescendantAdded:Connect(add)
	Noclip.step = RunService.Stepped:Connect(function()
		for _, part in ipairs(parts) do
			if part.CanCollide then
				changed[part] = true
				part.CanCollide = false
			end
		end
	end)
end

function apply.noclip(on) if on then Noclip.start() else Noclip.stop() end end

track(UserInputService.JumpRequest:Connect(function()
	if not S.infJump or S.fly or not isAliveCharacter() then return end
	local now = os.clock()
	if now - (Char.lastJump or 0) < 0.2 then return end
	Char.lastJump = now
	Char.humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
end))

local function respawn()
	ask("respawn", S.keepPos)
end

local function dropCharacter()
	Fly.stop()
	Noclip.stop()
	Override.release("walk")
	Override.release("jump")
	for _, connection in ipairs(Char.connections) do
		connection:Disconnect()
	end
	Char.connections = {}
	Char.humanoid, Char.root = nil, nil
end

local function onCharacter(character)
	Char.token = Char.token + 1
	local token = Char.token
	dropCharacter()
	local humanoid = character:WaitForChild("Humanoid", 20)
	local root = character:WaitForChild("HumanoidRootPart", 20)
	if token ~= Char.token or not alive or not humanoid or not root then return end
	Char.humanoid, Char.root = humanoid, root
	table.insert(Char.connections, humanoid.Died:Connect(function()
		Fly.stop()
		if S.autoRespawn then
			task.delay(S.respawnDelay, function()
				if alive and S.autoRespawn and token == Char.token then respawn() end
			end)
		end
	end))
	applyWalk()
	applyJump()
	if S.fly then Fly.start() end
	if S.noclip then Noclip.start() end
end

function apply.autoRespawn(on)
	if on and Char.humanoid and Char.humanoid.Health <= 0 then respawn() end
end

-- ============================== GÖRSELLİK ===================================
local function applyFullbright()
	if not S.fullbright then return end
	Override.set("fb", Lighting, "Brightness", S.fbBrightness)
	Override.set("fb", Lighting, "ClockTime", 14)
	Override.set("fb", Lighting, "FogEnd", 100000)
	Override.set("fb", Lighting, "GlobalShadows", false)
	Override.set("fb", Lighting, "Ambient", rgb(178, 178, 178))
	Override.set("fb", Lighting, "OutdoorAmbient", rgb(178, 178, 178))
	for _, child in ipairs(Lighting:GetChildren()) do
		if child:IsA("Atmosphere") then
			Override.set("fb", child, "Density", 0)
		end
	end
end
function apply.fullbright(on) if on then applyFullbright() else Override.release("fb") end end
function apply.fbBrightness() applyFullbright() end

function apply.camNoclip(on)
	if on then
		Override.set("cam", player, "DevCameraOcclusionMode", Enum.DevCameraOcclusionMode.Invisicam)
	else
		Override.release("cam")
	end
end

local Perf = { token = 0, saved = {}, connections = {} }
local EFFECTS = { "ParticleEmitter", "Trail", "Beam", "Smoke", "Fire", "Sparkles", "PostEffect" }

function Perf.disable(object)
	for _, className in ipairs(EFFECTS) do
		if object:IsA(className) then
			if object.Enabled then
				Perf.saved[object] = true
				object.Enabled = false
			end
			return
		end
	end
end

function apply.perf(on)
	Perf.token = Perf.token + 1
	local token = Perf.token
	for _, connection in ipairs(Perf.connections) do
		connection:Disconnect()
	end
	Perf.connections = {}
	if not on then
		for object in pairs(Perf.saved) do
			pcall(function() object.Enabled = true end)
		end
		Perf.saved = {}
		Override.release("perf")
		return
	end
	Override.set("perf", Lighting, "GlobalShadows", false)
	local roots = { workspace, Lighting }
	for _, root in ipairs(roots) do
		table.insert(Perf.connections, root.DescendantAdded:Connect(Perf.disable))
	end
	task.spawn(function()
		for _, root in ipairs(roots) do
			for index, object in ipairs(root:GetDescendants()) do
				if token ~= Perf.token then return end
				Perf.disable(object)
				if index % 1500 == 0 then task.wait() end
			end
		end
	end)
end

-- ----------------------------- Gösterge -------------------------------------
UI.hud = new("TextLabel", {
	BackgroundTransparency = 0.25, BorderSizePixel = 0, AutomaticSize = Enum.AutomaticSize.XY,
	TextSize = 13, Visible = false, Text = "",
}, gui)
paint(UI.hud, "BackgroundColor3", "bg")
paint(UI.hud, "TextColor3", "text")
setFont(UI.hud, true)
corner(UI.hud)
new("UIPadding", {
	PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8),
	PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4),
}, UI.hud)

function apply.hudPos(value)
	local map = {
		top = { Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 4) },
		topLeft = { Vector2.new(0, 0), UDim2.new(0, 8, 0, 4) },
		bottomLeft = { Vector2.new(0, 1), UDim2.new(0, 8, 1, -8) },
		bottomRight = { Vector2.new(1, 1), UDim2.new(1, -8, 1, -8) },
	}
	UI.hud.AnchorPoint = map[value][1]
	UI.hud.Position = map[value][2]
end

local Stats = { frames = 0, fps = 0, since = os.clock() }
track(RunService.RenderStepped:Connect(function(delta)
	Stats.frames = Stats.frames + 1
	local now = os.clock()
	if now - Stats.since >= 0.5 then
		Stats.fps = math.floor(Stats.frames / (now - Stats.since) + 0.5)
		Stats.frames, Stats.since = 0, now
	end
	if UI.orb.Visible and S.animations then
		for _, object in ipairs({ UI.logos[2].image, UI.logos[2].fallback }) do
			object.Rotation = (object.Rotation + delta * S.orbSpin) % 360
		end
	end
end))

function Stats.ping()
	local ok, value = pcall(function()
		return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()
	end)
	if not ok then
		ok, value = pcall(function() return player:GetNetworkPing() * 2000 end)
	end
	return ok and math.floor(value + 0.5) or 0
end

function Stats.coords()
	if not Char.root then return "-" end
	local p = Char.root.Position
	return string.format("%.0f, %.0f, %.0f", p.X, p.Y, p.Z)
end

function Stats.count()
	return #Players:GetPlayers() .. "/" .. Players.MaxPlayers
end

local function updateHud()
	local lines = {}
	if S.showFps then table.insert(lines, "FPS: " .. Stats.fps) end
	if S.showPing then table.insert(lines, "Ping: " .. Stats.ping() .. " ms") end
	if S.showCount then table.insert(lines, L("Oyuncu: ", "Players: ") .. Stats.count()) end
	if S.showCoords then table.insert(lines, "XYZ: " .. Stats.coords()) end
	UI.hud.Text = table.concat(lines, "\n")
	UI.hud.Visible = #lines > 0 and not UI.hidden
end
function apply.showFps() updateHud() end
function apply.showPing() updateHud() end
function apply.showCount() updateHud() end
function apply.showCoords() updateHud() end

-- ============================== OYUNCULAR ===================================
local aliases, aliasCount = {}, 0
local function displayName(target)
	if S.hideName then
		if not aliases[target.UserId] then
			aliasCount = aliasCount + 1
			aliases[target.UserId] = aliasCount
		end
		return L("Oyuncu ", "Player ") .. aliases[target.UserId]
	end
	return target.DisplayName .. " (@" .. target.Name .. ")"
end

local function maskHumanoids()
	for _, target in ipairs(Players:GetPlayers()) do
		local humanoid = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			Override.set("hide", humanoid, "DisplayDistanceType", Enum.HumanoidDisplayDistanceType.None)
		end
	end
end

local function stopSpectate()
	if not UI.spectating then return end
	UI.spectating = nil
	local camera = workspace.CurrentCamera
	if camera and Char.humanoid then
		camera.CameraSubject = Char.humanoid
	end
end

local function followTarget()
	local target = UI.spectating
	if not target then return end
	if target.Parent ~= Players then
		stopSpectate()
		notify("warning", "İzlenen oyuncu oyundan çıktı.", "The spectated player left.")
		return
	end
	local humanoid = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
	local camera = workspace.CurrentCamera
	if humanoid and camera and camera.CameraSubject ~= humanoid then
		camera.CameraSubject = humanoid
	end
	if workspace.StreamingEnabled and os.clock() - (UI.lastStream or 0) > 4 then
		UI.lastStream = os.clock()
		task.spawn(request, "stream", target.UserId)
	end
end

local function spectate(target)
	if target == player then return end
	UI.spectating = target
	UI.lastStream = 0
	followTarget()
	notify("info", "İzleniyor: " .. displayName(target), "Spectating: " .. displayName(target))
end

local function teleportTo(target)
	stopSpectate()
	ask("teleportTo", target.UserId)
end

local function bring(target)
	ask("bring", target.UserId)
end

-- ============================== SUNUCU ======================================
local function rejoin()
	local info = UI.info or {}
	if RunService:IsStudio() then
		notify("error", "Teleport Studio'da çalışmaz.", "Teleport does not work in Studio.")
		return
	end
	if info.privateServerId and info.privateServerId ~= "" then
		notify("error", "Özel sunucuya yeniden katılma desteklenmiyor.", "Rejoining a private server is not supported.")
		return
	end
	notify("info", "Yeniden bağlanılıyor...", "Rejoining...")
	local ok = pcall(function()
		if #Players:GetPlayers() > 1 and game.JobId ~= "" then
			TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, player)
		else
			TeleportService:Teleport(game.PlaceId, player)
		end
	end)
	if not ok then
		notify("error", "Yeniden bağlanma başlatılamadı.", "Could not start rejoining.")
	end
end

track(TeleportService.TeleportInitFailed:Connect(function(who, result)
	if who == player then
		notify("error", "Teleport başarısız: " .. tostring(result), "Teleport failed: " .. tostring(result))
	end
end))

function apply.autoRejoin(on)
	task.spawn(function()
		local result = request("autoRejoin", on)
		if not result.ok then report(result) end
	end)
end

-- AFK takibi: son girdiden beri geçen süre
local lastInput = os.clock()
local function touchInput() lastInput = os.clock() end
track(UserInputService.InputBegan:Connect(touchInput))
track(UserInputService.InputChanged:Connect(touchInput))
function apply.antiAfk() touchInput() end

-- ============================== DİĞER AYARLAR ===============================
function apply.hideName(on)
	if on then
		local ok, enabled = pcall(function()
			return StarterGui:GetCoreGuiEnabled(Enum.CoreGuiType.PlayerList)
		end)
		UI.playerListWasOn = not ok or enabled
		pcall(function() StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false) end)
		maskHumanoids()
	else
		Override.release("hide")
		if UI.playerListWasOn then
			pcall(function() StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, true) end)
		end
	end
	if UI.rebuildPlayers then UI.rebuildPlayers() end
end

pcall(function()
	local capture = game:GetService("CaptureService")
	track(capture.CaptureBegan:Connect(function()
		if S.hideShot then gui.Enabled = false end
	end))
	track(capture.CaptureEnded:Connect(function()
		gui.Enabled = true
	end))
end)

local function repaint()
	for object, properties in pairs(painted) do
		for property, role in pairs(properties) do
			object[property] = color(role)
		end
	end
	refreshAll()
end
function apply.theme() repaint() end
function apply.accent() repaint() end
function apply.font()
	for object, weight in pairs(fontUsers) do
		object.Font = FONTS[S.font][weight]
	end
end
function apply.language()
	for object, entry in pairs(texts) do
		object[entry.property] = L(entry.tr, entry.en)
	end
	UI.subtitle.Text = L("Yönetici paneli · v", "Admin panel · v") .. VERSION
	refreshAll()
	if UI.rebuildPlayers then UI.rebuildPlayers() end
	if UI.rebuildServers then UI.rebuildServers() end
	updateHud()
end
function apply.opacity(value)
	local transparency = 1 - value / 100
	UI.window.BackgroundTransparency = transparency
	UI.titleBar.BackgroundTransparency = transparency
end
function apply.bgOpacity(value)
	UI.artImage.ImageTransparency = 1 - value / 100
	for _, object in ipairs(UI.artFallback:GetDescendants()) do
		if object:IsA("UIStroke") then
			object.Transparency = 1 - value / 100
		elseif object.Name == "Core" then
			object.BackgroundTransparency = 1 - value / 100
		end
	end
end
function apply.scale() layout() end
function apply.orbSize() layout() end

-- ============================== SATIRLAR ====================================
local TABS = {
	{ "home", "Ana Sayfa", "Home" }, { "server", "Sunucu", "Server" },
	{ "players", "Oyuncular", "Players" }, { "character", "Karakter", "Character" },
	{ "visual", "Görsel", "Visual" }, { "gameplay", "Oynanış", "Gameplay" },
	{ "utility", "Yardımcı", "Utility" }, { "tools", "Araçlar", "Tools" },
	{ "settings", "Ayarlar", "Settings" }, { "privacy", "Gizlilik", "Privacy" },
	{ "about", "Hakkında", "About" },
}

local rows, orders, sections, tabButtons, infoRows = {}, {}, {}, {}, {}
for index, tab in ipairs(TABS) do
	orders[tab[1]] = index * 100000
end

local function normalize(text)
	for from, to in pairs({
		["İ"] = "i", ["I"] = "i", ["ı"] = "i", ["Ş"] = "s", ["ş"] = "s", ["Ğ"] = "g", ["ğ"] = "g",
		["Ç"] = "c", ["ç"] = "c", ["Ö"] = "o", ["ö"] = "o", ["Ü"] = "u", ["ü"] = "u",
	}) do
		text = string.gsub(text, from, to)
	end
	return string.lower(text)
end

local function filter()
	local query = normalize(UI.search.Text)
	local used = {}
	for _, row in ipairs(rows) do
		if not row.header then
			local visible
			if query == "" then
				visible = row.tab == UI.tab
			else
				visible = string.find(row.search, query, 1, true) ~= nil
			end
			row.frame.Visible = visible
			if visible and row.section then used[row.section] = true end
		end
	end
	for _, row in ipairs(rows) do
		if row.header then
			row.frame.Visible = used[row] == true
		end
	end
end

local function selectTab(id)
	UI.tab = id
	UI.search.Text = ""
	for tabId, object in pairs(tabButtons) do
		local role = tabId == id and "accent" or "panel"
		paint(object, "BackgroundColor3", role)
		paint(object, "TextColor3", tabId == id and "white" or "text")
	end
	filter()
	UI.content.CanvasPosition = Vector2.new(0, 0)
	if id == "server" and not UI.serversLoaded and UI.loadServers then
		UI.serversLoaded = true
		UI.loadServers()
	end
end

local function addRow(tab, height, search, order)
	if not order then
		orders[tab] = orders[tab] + 10
		order = orders[tab]
	end
	local frame = new("Frame", {
		Size = UDim2.new(1, -6, 0, height), BorderSizePixel = 0, LayoutOrder = order,
		BackgroundTransparency = 0.22, Visible = false,
	}, UI.content)
	paint(frame, "BackgroundColor3", "row")
	corner(frame, 7)
	local row = { frame = frame, tab = tab, search = normalize(search), section = sections[tab] }
	table.insert(rows, row)
	return frame, row
end

local function section(tab, tr, en)
	sections[tab] = nil
	local frame, row = addRow(tab, 20, "")
	frame.BackgroundTransparency = 1
	row.header = true
	sections[tab] = row
	label(frame, tr, en, { Position = UDim2.fromOffset(2, 0), Size = UDim2.new(1, -4, 1, 0), TextSize = 12 }, "accent", true)
end

local function onRefresh(key, callback)
	refreshers[key] = refreshers[key] or {}
	table.insert(refreshers[key], callback)
	callback()
end

local function toggle(tab, key, tr, en, descTr, descEn)
	local frame = addRow(tab, 52, tr .. " " .. en .. " " .. (descTr or "") .. " " .. (descEn or ""))
	label(frame, tr, en, { Position = UDim2.fromOffset(9, 5), Size = UDim2.new(1, -66, 0, 17) }, "text", true)
	label(frame, descTr or "", descEn or "", {
		Position = UDim2.fromOffset(9, 22), Size = UDim2.new(1, -66, 0, 28), TextSize = 10,
		TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top,
	}, "sub")
	local switch = new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(44, 24), BorderSizePixel = 0,
	}, frame)
	corner(switch, 999)
	local knob = new("Frame", { Size = UDim2.fromOffset(18, 18), BackgroundColor3 = rgb(255, 255, 255), BorderSizePixel = 0 }, switch)
	corner(knob, 999)
	local hit = new("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2 }, frame)
	hit.Activated:Connect(function()
		local target = not S[key]
		if set(key, target) then
			notify("success", tr .. (target and ": açık" or ": kapalı"), en .. (target and ": on" or ": off"))
		end
	end)
	onRefresh(key, function()
		animate(switch, { BackgroundColor3 = color(S[key] and "accent" or "off") })
		animate(knob, { Position = UDim2.fromOffset(S[key] and 23 or 3, 3) })
	end)
end

local function slider(tab, key, tr, en, minimum, maximum, step)
	ranges[key] = { minimum, maximum }
	local frame = addRow(tab, 48, tr .. " " .. en)
	label(frame, tr, en, { Position = UDim2.fromOffset(9, 5), Size = UDim2.new(1, -62, 0, 17) })
	local value = label(frame, nil, nil, {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -9, 0, 5), Size = UDim2.fromOffset(46, 17),
		TextXAlignment = Enum.TextXAlignment.Right,
	}, "text", true)
	local hit = new("TextButton", {
		Text = "", BackgroundTransparency = 1, AutoButtonColor = false,
		Position = UDim2.fromOffset(12, 23), Size = UDim2.new(1, -24, 0, 24),
	}, frame)
	local bar = new("Frame", { Position = UDim2.new(0, 0, 0.5, -3), Size = UDim2.new(1, 0, 0, 6), BorderSizePixel = 0 }, hit)
	paint(bar, "BackgroundColor3", "off")
	corner(bar, 999)
	local fill = new("Frame", { BorderSizePixel = 0 }, bar)
	paint(fill, "BackgroundColor3", "accent")
	corner(fill, 999)
	local knob = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = rgb(255, 255, 255), BorderSizePixel = 0,
	}, bar)
	corner(knob, 999)
	local pending
	local function show(number)
		local ratio = (number - minimum) / (maximum - minimum)
		fill.Size = UDim2.fromScale(ratio, 1)
		knob.Position = UDim2.fromScale(ratio, 0.5)
		value.Text = string.format("%d", number)
	end
	hit.InputBegan:Connect(function(input)
		if drag or not isPress(input) then return end
		local function read(position)
			local ratio = math.clamp((position.X - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1)
			local raw = ratio * (maximum - minimum)
			pending = math.clamp(minimum + math.floor(raw / step + 0.5) * step, minimum, maximum)
			show(pending)
			-- ölçek sürüklerken uygulanırsa çubuk parmağın altından kayar
			if key ~= "scale" then set(key, pending) end
		end
		UI.content.ScrollingEnabled = false
		beginDrag(input, read, function()
			UI.content.ScrollingEnabled = true
			if pending then set(key, pending) end
		end)
		read(input.Position)
	end)
	onRefresh(key, function() show(S[key]) end)
end

local function dropdown(tab, key, tr, en, options)
	choices[key] = {}
	for _, option in ipairs(options) do
		table.insert(choices[key], option[1])
	end
	local frame = addRow(tab, 40, tr .. " " .. en)
	label(frame, tr, en, { Position = UDim2.fromOffset(9, 0), Size = UDim2.new(0.52, -12, 1, 0) })
	local picker = button(frame, nil, nil, {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -7, 0.5, 0), Size = UDim2.new(0.46, 0, 0, 28),
	}, function()
		local panel = openModal(tr, en, 52 + #options * 36)
		local list = scroller(panel)
		list.Position = UDim2.fromOffset(10, 44)
		list.Size = UDim2.new(1, -20, 1, -52)
		list.ZIndex = 12
		for index, option in ipairs(options) do
			button(list, option[2], option[3], { Size = UDim2.new(1, -6, 0, 32), LayoutOrder = index, ZIndex = 13 }, function()
				closeModal()
				set(key, option[1])
			end, S[key] == option[1] and "accent" or "panel")
		end
	end)
	onRefresh(key, function()
		for _, option in ipairs(options) do
			if option[1] == S[key] then picker.Text = L(option[2], option[3]) .. "  ▾" end
		end
	end)
end

local function action(tab, tr, en, onClick, role)
	local frame = addRow(tab, 36, tr .. " " .. en)
	frame.BackgroundTransparency = 1
	button(frame, tr, en, { Size = UDim2.fromScale(1, 1) }, onClick, role or "panel")
end

local function infoRow(tab, height, search, producer)
	local frame = addRow(tab, height, search)
	local text = label(frame, nil, nil, {
		Position = UDim2.fromOffset(9, 4), Size = UDim2.new(1, -18, 1, -8), TextSize = 12,
		TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top,
	})
	table.insert(infoRows, { label = text, frame = frame, producer = producer })
end

local function note(tab, tr, en, height)
	infoRow(tab, height or 40, tr .. " " .. en, function() return L(tr, en) end)
end

local function keybind(tab, key, tr, en)
	local frame = addRow(tab, 40, tr .. " " .. en .. " keybind tus")
	label(frame, tr, en, { Position = UDim2.fromOffset(9, 0), Size = UDim2.new(0.52, -12, 1, 0) })
	local picker = button(frame, nil, nil, {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -7, 0.5, 0), Size = UDim2.new(0.46, 0, 0, 28),
	})
	picker.Activated:Connect(function()
		if not UserInputService.KeyboardEnabled then
			notify("warning", "Tuş atamak için klavye gerekir.", "A keyboard is required for keybinds.")
			return
		end
		local previous = UI.capture
		UI.capture = key
		if previous then refresh(previous) end
		picker.Text = L("Tuşa bas...", "Press a key...")
	end)
	onRefresh(key, function()
		picker.Text = S[key] == "None" and L("Yok", "None") or S[key]
	end)
end

-- ============================== GENEL İŞLEMLER ==============================
local function stopAll()
	stopSpectate()
	for _, key in ipairs(FEATURE_KEYS) do
		set(key, false)
	end
end

local function panic()
	stopAll()
	closeModal()
	if UserInputService.KeyboardEnabled then
		UI.hidden = true
		showState()
		updateHud()
		updateMobile()
	else
		setMenu(false)
	end
end

local function resetAll()
	saveToken = saveToken + 1 -- bekleyen otomatik kaydı iptal et
	bulk = true
	for key, value in pairs(DEFAULTS) do
		set(key, value)
	end
	bulk = false
	stopSpectate()
	refreshAll()
end

local function shutdown()
	bulk = true
	stopAll()
	dropCharacter()
	closeModal()
	alive = false
	for _, connection in ipairs(connections) do
		connection:Disconnect()
	end
	gui:Destroy()
end

local function closeMenu()
	confirmThen("Menü kapatılsın mı? Tüm özellikler durur. Sohbete /x menu yazarak geri açabilirsin.",
		"Close the menu? All features stop. Type /x menu in chat to get it back.", shutdown)
end

button(UI.titleBar, "—", "—", {
	AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -44, 0.5, 0), Size = UDim2.fromOffset(34, 30),
}, function() setMenu(false) end, "row")
button(UI.titleBar, "✕", "✕", {
	AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.fromOffset(34, 30),
}, closeMenu, "accent")

for index, tab in ipairs(TABS) do
	tabButtons[tab[1]] = button(UI.sidebar, tab[2], tab[3], { Size = UDim2.new(1, -5, 0, 30), LayoutOrder = index }, function()
		selectTab(tab[1])
	end)
end

-- ============================== SEKMELER ====================================
local function yesNo(value)
	if value then return L("açık", "on") end
	return L("kapalı", "off")
end

do -- Ana sayfa
	section("home", "DURUM", "STATUS")
	infoRow("home", 86, "durum status fps ping oyuncu koordinat", function()
		return L("Hoş geldin, ", "Welcome, ") .. displayName(player)
			.. "\nFPS: " .. Stats.fps .. "   Ping: " .. Stats.ping() .. " ms"
			.. "\n" .. L("Oyuncu: ", "Players: ") .. Stats.count()
			.. "\nXYZ: " .. Stats.coords()
			.. "\n" .. L("Uçma: ", "Fly: ") .. yesNo(S.fly) .. "   Noclip: " .. yesNo(S.noclip)
	end)
	section("home", "HIZLI İŞLEMLER", "QUICK ACTIONS")
	action("home", "Tüm Özellikleri Durdur", "Stop All Features", function()
		stopAll()
		notify("success", "Tüm özellikler durduruldu.", "All features stopped.")
	end)
	action("home", "Acil Durum (Panik)", "Panic Button", panic, "accent")
	action("home", "Balona Küçült", "Minimize to Bubble", function() setMenu(false) end)
end

do -- Sunucu
	section("server", "BU SUNUCU", "THIS SERVER")
	infoRow("server", 54, "sunucu bilgi server info job id", function()
		local job = game.JobId ~= "" and game.JobId or L("(Studio: yok)", "(Studio: none)")
		return "Job ID: " .. job .. "\n" .. L("Oyuncu: ", "Players: ") .. Stats.count()
	end)
	action("server", "Yeniden Katıl (Rejoin)", "Rejoin", function()
		confirmThen("Yeniden bağlanılsın mı?", "Rejoin now?", rejoin)
	end)
	action("server", "Sunucu Değiştir (Server Hop)", "Server Hop", function()
		confirmThen("Başka sunucuya geçilsin mi?", "Hop to another server?", function() ask("serverHop") end)
	end)
	action("server", "Job ID Kopyala", "Copy Job ID", function()
		if game.JobId == "" then
			notify("error", "Studio'da Job ID yok.", "There is no Job ID in Studio.")
		else
			showCopy("Job ID", "Job ID", game.JobId)
		end
	end)
	action("server", "Sunucu ID Kopyala (özel sunucu)", "Copy Server ID (private server)", function()
		local id = UI.info and UI.info.privateServerId or ""
		if id == "" then
			notify("warning", "Herkese açık sunucuda ayrı bir Server ID yok; Job ID kullan.",
				"Public servers have no separate Server ID; use the Job ID.")
		else
			showCopy("Sunucu ID", "Server ID", id)
		end
	end)
	section("server", "SUNUCU LİSTESİ", "SERVER BROWSER")
	local serverSection = sections.server
	local serverRows, serverData = {}, {}
	local base
	function UI.rebuildServers()
		for _, row in ipairs(serverRows) do
			local index = table.find(rows, row)
			if index then table.remove(rows, index) end
			purge(row.frame)
		end
		serverRows = {}
		for index, server in ipairs(serverData) do
			sections.server = serverSection
			local frame, row = addRow("server", 40, "sunucu server " .. server.jobId, base + index)
			table.insert(serverRows, row)
			local text = server.players .. "/" .. server.max .. "  ·  " .. math.floor(server.uptime / 60) .. L(" dk", " min")
				.. "  ·  " .. string.sub(server.jobId, 1, 6)
			label(frame, text, text, { Position = UDim2.fromOffset(9, 0), Size = UDim2.new(1, -80, 1, 0), TextSize = 12 })
			button(frame, "Katıl", "Join", {
				AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.fromOffset(62, 28),
			}, function()
				confirmThen("Bu sunucuya katılınsın mı?", "Join this server?", function() ask("joinServer", server.jobId) end)
			end, "accent")
		end
		filter()
	end
	function UI.loadServers()
		task.spawn(function()
			local result = request("servers")
			report(result)
			if result.ok then
				serverData = result.data or {}
				UI.rebuildServers()
				if #serverData == 0 then
					notify("info", "Başka açık sunucu yok.", "No other servers are running.")
				end
			end
		end)
	end
	action("server", "Listeyi Yenile", "Refresh List", UI.loadServers)
	base = orders.server
end

do -- Oyuncular
	section("players", "İZLEME", "SPECTATE")
	infoRow("players", 26, "izle spectate", function()
		if UI.spectating then
			return L("İzlenen: ", "Spectating: ") .. displayName(UI.spectating)
		end
		return L("Kimse izlenmiyor.", "Not spectating anyone.")
	end)
	action("players", "İzlemeyi Durdur", "Stop Spectating", stopSpectate)
	section("players", "OYUNCU LİSTESİ", "PLAYER LIST")
	local playerSection, base = sections.players, orders.players
	local playerRows = {}
	function UI.rebuildPlayers()
		for _, row in ipairs(playerRows) do
			local index = table.find(rows, row)
			if index then table.remove(rows, index) end
			purge(row.frame)
		end
		playerRows = {}
		local list = Players:GetPlayers()
		table.sort(list, function(a, b) return string.lower(a.Name) < string.lower(b.Name) end)
		for index, target in ipairs(list) do
			if target ~= player then
				sections.players = playerSection
				local name = displayName(target)
				local frame, row = addRow("players", 62, "oyuncu player " .. name, base + index)
				table.insert(playerRows, row)
				label(frame, name, name, { Position = UDim2.fromOffset(9, 4), Size = UDim2.new(1, -18, 0, 17), TextSize = 12 }, "text", true)
				local buttons = {
					{ "İzle", "Spectate", spectate },
					{ "Yanına Git", "Teleport", teleportTo },
					{ "Getir", "Bring", bring },
				}
				for column, entry in ipairs(buttons) do
					button(frame, entry[1], entry[2], {
						Position = UDim2.new((column - 1) / 3, 6, 0, 27), Size = UDim2.new(1 / 3, -9, 0, 29),
					}, function()
						entry[3](target)
					end)
				end
			end
		end
		filter()
	end
	orders.players = base + 1000
	note("players", "\"Getir\" sadece sunucuda yetki açıksa çalışır.", "\"Bring\" only works if the server allows it.", 34)
end

do -- Karakter
	section("character", "HAREKET", "MOVEMENT")
	toggle("character", "walkOn", "Yürüme Hızı", "WalkSpeed", "Aşağıdaki hızı uygular.", "Applies the speed below.")
	slider("character", "walkSpeed", "Hız değeri", "Speed value", 0, 200, 1)
	toggle("character", "jumpOn", "Zıplama Gücü", "JumpPower", "Aşağıdaki gücü uygular.", "Applies the power below.")
	slider("character", "jumpPower", "Güç değeri", "Power value", 0, 300, 5)
	section("character", "YAŞAM", "LIFE")
	action("character", "Karakteri Sıfırla", "Reset Character", function()
		confirmThen("Karakter sıfırlansın mı?", "Reset your character?", function() ask("reset") end)
	end)
	action("character", "Yeniden Doğ", "Respawn", function()
		confirmThen("Yeniden doğulsun mu?", "Respawn now?", respawn)
	end)
	toggle("character", "autoRespawn", "Otomatik Yeniden Doğ", "Auto Respawn", "Ölünce bekleme süresi sonunda doğar.", "Respawns after the delay when you die.")
	slider("character", "respawnDelay", "Doğma bekleme (sn)", "Respawn delay (s)", 0, 5, 1)
	toggle("character", "keepPos", "Konumu Koru", "Keep Position", "Yeniden doğunca aynı yere döner.", "Return to the same spot on respawn.")
end

do -- Oynanış
	section("gameplay", "UÇMA", "FLIGHT")
	toggle("gameplay", "fly", "Uçma", "Fly", "PC: WASD, Boşluk/E yukarı, Ctrl/Q aşağı. Mobil: joystick ve ▲▼.", "PC: WASD, Space/E up, Ctrl/Q down. Mobile: stick and ▲▼.")
	slider("gameplay", "flySpeed", "Uçma hızı", "Fly speed", 10, 250, 5)
	slider("gameplay", "flyVertical", "Yükselme hızı", "Vertical speed", 10, 200, 5)
	section("gameplay", "FİZİK", "PHYSICS")
	toggle("gameplay", "noclip", "Duvardan Geçme", "Noclip", "Kendi karakterinin çarpışmasını kapatır.", "Disables your character's collisions.")
	toggle("gameplay", "infJump", "Sınırsız Zıplama", "Infinite Jump", "Havadayken tekrar zıplayabilirsin.", "Jump again while airborne.")
end

do -- Görsel
	section("visual", "IŞIK VE KAMERA", "LIGHT AND CAMERA")
	toggle("visual", "fullbright", "Tam Aydınlık", "Fullbright", "Yalnızca senin ekranında.", "Only on your screen.")
	slider("visual", "fbBrightness", "Parlaklık", "Brightness", 1, 5, 1)
	toggle("visual", "camNoclip", "Kamera Noclip", "No Clip Camera", "Kamera duvarlara takılmaz.", "The camera ignores walls.")
	toggle("visual", "perf", "Performans Modu", "Performance Mode", "Gölge, parçacık ve ekran efektlerini kapatır.", "Disables shadows, particles and post effects.")
	section("visual", "EKRAN GÖSTERGELERİ", "ON-SCREEN COUNTERS")
	toggle("visual", "showFps", "FPS Sayacı", "FPS Counter")
	toggle("visual", "showPing", "Ping Sayacı", "Ping Counter")
	toggle("visual", "showCount", "Oyuncu Sayacı", "Player Counter")
	toggle("visual", "showCoords", "Koordinatlar", "Coordinates")
	dropdown("visual", "hudPos", "Gösterge konumu", "Counter position", {
		{ "top", "Üst orta", "Top centre" }, { "topLeft", "Sol üst", "Top left" },
		{ "bottomLeft", "Sol alt", "Bottom left" }, { "bottomRight", "Sağ alt", "Bottom right" },
	})
end

do -- Yardımcı
	section("utility", "BAĞLANTI", "CONNECTION")
	toggle("utility", "antiAfk", "AFK Koruması", "Anti-AFK", "Normal script AFK atılmasını engelleyemez; süre dolmadan yeniden bağlanır.", "Scripts cannot block the idle kick; this rejoins before it happens.")
	slider("utility", "afkMinutes", "AFK süresi (dk)", "Idle time (min)", 5, 19, 1)
	toggle("utility", "autoRejoin", "Otomatik Yeniden Katıl", "Auto Rejoin", "Sunucu kapanırken aktarır. Atılma/internet kopmasında çalışmaz.", "Moves you on server shutdown. Not on kicks or lost internet.")
	section("utility", "SOHBET", "CHAT")
	toggle("utility", "chatCmd", "Sohbet Komutları", "Chat Commands", "/x help yazınca liste açılır.", "Type /x help for the list.")
	section("utility", "BİLDİRİMLER", "NOTIFICATIONS")
	toggle("utility", "notifySuccess", "Başarı Bildirimleri", "Success Notifications")
	toggle("utility", "notifyError", "Hata Bildirimleri", "Error Notifications")
	toggle("utility", "notifyWarning", "Uyarı Bildirimleri", "Warning Notifications")
	toggle("utility", "notifyInfo", "Bilgi Bildirimleri", "Info Notifications")
	slider("utility", "notifyTime", "Bildirim süresi (sn)", "Duration (s)", 1, 10, 1)
	dropdown("utility", "notifyPos", "Bildirim konumu", "Position", {
		{ "topRight", "Sağ üst", "Top right" }, { "topLeft", "Sol üst", "Top left" },
		{ "bottomRight", "Sağ alt", "Bottom right" }, { "bottomLeft", "Sol alt", "Bottom left" },
	})
end

do -- Araçlar
	section("tools", "AYAR KAYDI", "CONFIG")
	action("tools", "Ayarları Kaydet", "Save Config", function() ask("save", persistable()) end, "accent")
	action("tools", "Ayarları Yükle", "Load Config", function()
		task.spawn(function()
			local result = request("load")
			if result.ok then applyConfig(result.data) end
			report(result)
		end)
	end)
	toggle("tools", "autoSave", "Otomatik Kayıt", "Auto Save", "Değişiklikten 6 sn sonra kaydeder.", "Saves 6 s after a change.")
	toggle("tools", "autoLoad", "Açılışta Yükle", "Auto Load", "Kayıtlı ayarları girişte uygular.", "Applies saved settings on join.")
	section("tools", "KISAYOL TUŞLARI", "KEYBINDS")
	keybind("tools", "keyMenu", "Menü aç/kapat", "Toggle menu")
	keybind("tools", "keyPanic", "Panik", "Panic")
	keybind("tools", "keyFly", "Uçma", "Fly")
	keybind("tools", "keyNoclip", "Noclip", "Noclip")
	keybind("tools", "keyJump", "Sınırsız zıplama", "Infinite jump")
	keybind("tools", "keyBright", "Tam aydınlık", "Fullbright")
	keybind("tools", "keySpectate", "İzlemeyi durdur", "Stop spectating")
	note("tools", "Tuşu silmek için Backspace'e bas.", "Press Backspace to clear a key.", 28)
end

do -- Ayarlar
	section("settings", "GÖRÜNÜM", "APPEARANCE")
	dropdown("settings", "theme", "Tema", "Theme", {
		{ "blackhole", "Kara Delik", "Black Hole" }, { "midnight", "Gece Mavisi", "Midnight" },
		{ "carbon", "Karbon", "Carbon" }, { "light", "Açık", "Light" },
	})
	dropdown("settings", "accent", "Vurgu rengi", "Accent colour", {
		{ "theme", "Temadan", "From theme" }, { "red", "Kırmızı", "Red" }, { "blue", "Mavi", "Blue" },
		{ "green", "Yeşil", "Green" }, { "purple", "Mor", "Purple" }, { "orange", "Turuncu", "Orange" },
	})
	slider("settings", "opacity", "Pencere opaklığı", "Window opacity", 50, 100, 1)
	slider("settings", "bgOpacity", "Kara delik görünürlüğü", "Black hole visibility", 0, 70, 1)
	slider("settings", "scale", "Menü ölçeği (%)", "Menu scale (%)", 70, 140, 5)
	dropdown("settings", "font", "Yazı tipi", "Font", {
		{ "gotham", "Gotham", "Gotham" }, { "source", "Source Sans", "Source Sans" },
		{ "ubuntu", "Ubuntu", "Ubuntu" }, { "mono", "Roboto Mono", "Roboto Mono" }, { "arial", "Arial", "Arial" },
	})
	toggle("settings", "animations", "Animasyonlar", "Animations", "Geçişler ve dönen balon.", "Transitions and the spinning bubble.")
	section("settings", "BALON", "BUBBLE")
	slider("settings", "orbSize", "Balon boyutu", "Bubble size", 44, 90, 2)
	slider("settings", "orbSpin", "Dönüş hızı", "Spin speed", 0, 180, 5)
	section("settings", "MOBİL", "MOBILE")
	toggle("settings", "mobileButtons", "Mobil Uçuş Tuşları", "Mobile Fly Buttons", "Uçarken ▲▼ tuşlarını gösterir.", "Shows ▲▼ while flying.")
	slider("settings", "mobileSize", "Tuş boyutu", "Button size", 44, 80, 2)
	section("settings", "DİL VE PERFORMANS", "LANGUAGE AND PERFORMANCE")
	dropdown("settings", "language", "Dil", "Language", { { "tr", "Türkçe", "Türkçe" }, { "en", "English", "English" } })
	toggle("settings", "perf", "Performans Modu", "Performance Mode", "Gölge ve efektleri kapatır.", "Disables shadows and effects.")
	action("settings", "Görünümü Varsayılana Döndür", "Reset Appearance", function()
		confirmThen("Görünüm sıfırlansın mı?", "Reset appearance?", function()
			for _, key in ipairs(LOOK_KEYS) do
				set(key, DEFAULTS[key])
			end
		end)
	end)
end

do -- Gizlilik
	section("privacy", "GİZLİLİK VE GÜVENLİK", "PRIVACY AND SAFETY")
	toggle("privacy", "hideName", "Kullanıcı Adlarını Gizle", "Hide Username", "Menü, baş üstü adlar ve oyuncu listesi (sohbet hariç).", "Menu, name tags and player list (not chat).")
	toggle("privacy", "hideShot", "Çekimde Menüyü Gizle", "Hide During Screenshots", "Roblox'un kendi ekran görüntüsünde. Telefonun tuşlarını algılayamaz.", "Roblox captures only; device screenshots can't be detected.")
	action("privacy", "Menüyü 5 sn Gizle", "Hide UI for 5 s", function()
		gui.Enabled = false
		task.delay(5, function() gui.Enabled = true end)
	end)
	toggle("privacy", "confirm", "Onay Pencereleri", "Confirmation Dialogues", "Önemli işlemlerden önce sorar.", "Ask before important actions.")
	action("privacy", "Tüm Özellikleri Durdur", "Stop All Features", stopAll)
	action("privacy", "Panik Butonu", "Panic Button", panic, "accent")
	section("privacy", "VERİ", "DATA")
	action("privacy", "Yerel Ayarları Temizle", "Clear Local Configuration", function()
		confirmThen("Bu oturumdaki ayarlar sıfırlansın mı? (Kayıt silinmez)", "Reset this session's settings? (Save is kept)", resetAll)
	end)
	action("privacy", "Kişisel Verileri Sil", "Reset Personal Data", function()
		confirmThen("Kayıtlı ayarların kalıcı olarak silinsin mi?", "Permanently delete your saved settings?", function()
			resetAll()
			ask("delete")
		end)
	end, "accent")
end

do -- Hakkında
	section("about", "HAKKINDA", "ABOUT")
	note("about", "X Admin Menü · Sürüm " .. VERSION .. "\nGeliştirici: XTurkX\nEmeği geçenler: XTurkX (görseller ve fikir), Claude (kod yardımı)",
		"X Admin Menu · Version " .. VERSION .. "\nDeveloper: XTurkX\nCredits: XTurkX (art and idea), Claude (coding help)", 62)
	note("about", "Değişiklikler 1.0.0: ilk sürüm.\nGüncelleme: GitHub'daki yeni XAdminMenu.rbxmx dosyasını Studio'da eskisinin yerine koy.",
		"Changelog 1.0.0: first release.\nUpdating: replace the old model in Studio with the new XAdminMenu.rbxmx from GitHub.", 66)
	action("about", "Hata Bildir (bağlantı)", "Bug Report (link)", function()
		showCopy("Hata bildirimi", "Bug report", REPO_URL .. "/issues")
	end)
	action("about", "Belgeler (bağlantı)", "Documentation (link)", function()
		showCopy("Belgeler", "Documentation", REPO_URL)
	end)
end

-- ============================== KOMUTLAR ====================================
local function findPlayer(text)
	text = string.lower(text or "")
	if text == "" then return nil end
	for _, target in ipairs(Players:GetPlayers()) do
		if target ~= player and (string.sub(string.lower(target.Name), 1, #text) == text
			or string.sub(string.lower(target.DisplayName), 1, #text) == text) then
			return target
		end
	end
	return nil
end

local function runCommand(words)
	local name = string.lower(words[1] or "help")
	local argument = words[2]
	if name == "menu" then
		setMenu(true)
	elseif name == "panic" then
		panic()
	elseif not S.chatCmd then
		notify("warning", "Sohbet komutları kapalı.", "Chat commands are off.")
	elseif name == "stop" then
		stopAll()
	elseif name == "fly" or name == "noclip" or name == "jump" or name == "bright" then
		local key = ({ fly = "fly", noclip = "noclip", jump = "infJump", bright = "fullbright" })[name]
		local value = not S[key]
		if argument == "on" then value = true elseif argument == "off" then value = false end
		set(key, value)
	elseif name == "speed" or name == "jp" then
		local key = name == "speed" and "walkSpeed" or "jumpPower"
		local number = tonumber(argument)
		if number and number == number then
			set(key, math.floor(math.clamp(number, ranges[key][1], ranges[key][2])))
			set(name == "speed" and "walkOn" or "jumpOn", true)
		else
			notify("error", "Sayı yaz: /x " .. name .. " 50", "Give a number: /x " .. name .. " 50")
		end
	elseif name == "tp" or name == "bring" or name == "spectate" then
		local target = findPlayer(argument)
		if not target then
			notify("error", "Oyuncu bulunamadı.", "Player not found.")
		elseif name == "tp" then
			teleportTo(target)
		elseif name == "bring" then
			bring(target)
		else
			spectate(target)
		end
	elseif name == "unspectate" then
		stopSpectate()
	elseif name == "rejoin" then
		rejoin()
	elseif name == "hop" then
		ask("serverHop")
	else
		local panel = openModal("Komutlar", "Commands", 220)
		label(panel, nil, nil, {
			Position = UDim2.fromOffset(12, 40), Size = UDim2.new(1, -24, 1, -86), TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 12, TextSize = 12,
		}).Text = "/x menu · panic · stop\n/x fly | noclip | jump | bright [on/off]\n/x speed 50 · /x jp 80\n/x tp | bring | spectate <ad>\n/x unspectate · rejoin · hop"
		button(panel, "Kapat", "Close", { Position = UDim2.new(0, 10, 1, -40), Size = UDim2.new(1, -20, 0, 30), ZIndex = 12 }, closeModal)
	end
end

track(eventRemote.OnClientEvent:Connect(function(kind, data)
	if kind == "chat" and type(data) == "table" then
		guard(runCommand, data)
	elseif kind == "teleportFailed" then
		notify("error", "Teleport başarısız: " .. tostring(data), "Teleport failed: " .. tostring(data))
	end
end))

-- ============================== KISAYOLLAR ==================================
track(UserInputService.InputBegan:Connect(function(input, processed)
	if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
	local name = input.KeyCode.Name
	if UI.capture then
		local key = UI.capture
		UI.capture = nil
		if name == "Escape" then
			refresh(key)
			return
		elseif name == "Backspace" then
			set(key, "None")
		else
			-- aynı tuş iki işe atanamaz
			for other in pairs(DEFAULTS) do
				if other ~= key and string.sub(other, 1, 3) == "key" and S[other] == name then
					set(other, "None")
				end
			end
			set(key, name)
		end
		refresh(key)
		return
	end
	if processed or UserInputService:GetFocusedTextBox() then return end
	if name == S.keyMenu then
		setMenu(UI.hidden or not UI.menuOpen)
		updateHud()
		updateMobile()
	elseif name == S.keyPanic then
		panic()
	elseif name == S.keyFly then
		set("fly", not S.fly)
	elseif name == S.keyNoclip then
		set("noclip", not S.noclip)
	elseif name == S.keyJump then
		set("infJump", not S.infJump)
	elseif name == S.keyBright then
		set("fullbright", not S.fullbright)
	elseif name == S.keySpectate then
		stopSpectate()
	end
end))

-- ============================== GÖRSEL YÜKLEME ==============================
local function loadPicture(label_, name, assetId)
	if assetId > 0 then
		label_.Image = "rbxassetid://" .. assetId
		return true
	end
	return pcall(function()
		local pixels, width, height = require(script:WaitForChild("XAdminImages", 5)).build(name)
		local size = Vector2.new(width, height)
		local editable = AssetService:CreateEditableImage({ Size = size })
		assert(editable, "EditableImage olusturulamadi")
		editable:WritePixelsBuffer(Vector2.zero, size, pixels)
		label_.ImageContent = Content.fromObject(editable)
		-- aynı görseli kullanan diğer etiketler için
		UI.contents = UI.contents or {}
		UI.contents[name] = label_.ImageContent
	end)
end

task.spawn(function()
	local logoOk, logoError = loadPicture(UI.logos[1].image, "logo", LOGO_ASSET_ID)
	if logoOk then
		if LOGO_ASSET_ID > 0 then
			UI.logos[2].image.Image = UI.logos[1].image.Image
		else
			UI.logos[2].image.ImageContent = UI.contents.logo
		end
		for _, logo in ipairs(UI.logos) do logo.fallback.Visible = false end
	end
	local holeOk, holeError = loadPicture(UI.artImage, "hole", BACKGROUND_ASSET_ID)
	if holeOk then
		UI.artFallback.Visible = false
	end
	if not logoOk or not holeOk then
		warn("[XAdmin] gömülü görsel açılamadı: " .. tostring(logoError or holeError))
		notify("warning", "Görsel açılamadı: Mesh/Image API'lerini aç ya da Image ID gir (README).",
			"Images unavailable: enable Mesh/Image APIs or set image IDs (README).")
	end
end)

-- ============================== BAŞLAT ======================================
for _, key in ipairs({ "notifyPos", "hudPos", "opacity", "bgOpacity" }) do
	apply[key](S[key])
end
UI.subtitle.Text = L("Yönetici paneli · v", "Admin panel · v") .. VERSION
track(UI.search:GetPropertyChangedSignal("Text"):Connect(function()
	filter()
	UI.content.CanvasPosition = Vector2.new(0, 0)
end))
track(gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))

track(player.CharacterAdded:Connect(onCharacter))
track(player.CharacterRemoving:Connect(function()
	Char.token = Char.token + 1
	dropCharacter()
end))
if player.Character then
	task.spawn(onCharacter, player.Character)
end

local function playersChanged()
	task.defer(function()
		if alive then UI.rebuildPlayers() end
	end)
end
track(Players.PlayerAdded:Connect(playersChanged))
track(Players.PlayerRemoving:Connect(playersChanged))

UI.rebuildPlayers()
selectTab("home")
setMenu(true)

-- Tek bir yavaş döngü: göstergeler, bilgi satırları, izleme, AFK
task.spawn(function()
	local ticks = 0
	while alive do
		ticks = ticks + 1
		local ok, err = pcall(function()
			followTarget()
			if ticks % 2 == 0 then
				updateHud()
				if UI.window.Visible then
					for _, info in ipairs(infoRows) do
						if info.frame.Visible then info.label.Text = info.producer() end
					end
				end
				if S.hideName then maskHumanoids() end
				if S.antiAfk and os.clock() - lastInput >= S.afkMinutes * 60 then
					lastInput = os.clock()
					notify("warning", "AFK süresi doldu, yeniden bağlanılıyor.", "Idle time reached, rejoining.")
					rejoin()
				end
			end
		end)
		if not ok then warn("[XAdmin] döngü: " .. tostring(err)) end
		task.wait(0.25)
	end
end)

task.spawn(function()
	local info = request("info")
	if info.ok then UI.info = info.data end
	local saved = request("load")
	if saved.ok and saved.data.autoLoad ~= false then
		applyConfig(saved.data)
		notify("success", "Kayıtlı ayarlar yüklendi.", "Saved settings loaded.")
	end
	notify("info", "X Admin hazır.", "X Admin is ready.")
end)
