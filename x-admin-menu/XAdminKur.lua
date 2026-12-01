-- X ADMIN MENÜ - TEK DOSYA (Roblox Studio Command Bar için, otomatik üretildi)
-- Studio'da oyununu aç > View > Command Bar > bu dosyanın TAMAMINI yapıştır > Enter > Play
local ServerScriptService = game:GetService("ServerScriptService")

local function make(className, name, source, parent)
	local object = Instance.new(className)
	object.Name = name
	object.Source = source
	object.Parent = parent
	return object
end

local server = make("Script", "XAdminServer", [======[
--[[
	X ADMIN MENÜ - SUNUCU (Script)
	Yer: ServerScriptService > XAdminServer
	Altında: XAdminClient (LocalScript) > XAdminImages (ModuleScript)

	Menü yalnızca yetkili oyunculara verilir. Her istek sunucuda tekrar kontrol edilir.
]]

-- ============================== AYARLAR =====================================
local ADMIN_USER_IDS = {
	-- 123456789, -- ek adminlerin UserId'lerini buraya yaz
}
local OWNER_IS_ADMIN = true          -- oyun sahibi (veya grup sahibi) otomatik admin
local STUDIO_EVERYONE_ADMIN = true   -- Studio testinde herkes admin
local ALLOW_BRING = true             -- "Oyuncuyu Getir" açık mı
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local DataStoreService = game:GetService("DataStoreService")
local TextChatService = game:GetService("TextChatService")
local HttpService = game:GetService("HttpService")

local clientTemplate = script:WaitForChild("XAdminClient")

local GUI_NAME = "XAdminGui"
local HEARTBEAT_SECONDS = 30
local SERVER_TTL_SECONDS = 90

local oldRemote = ReplicatedStorage:FindFirstChild("XAdminRequest")
if oldRemote then oldRemote:Destroy() end
local oldEvent = ReplicatedStorage:FindFirstChild("XAdminEvent")
if oldEvent then oldEvent:Destroy() end

local requestRemote = Instance.new("RemoteFunction")
requestRemote.Name = "XAdminRequest"
requestRemote.Parent = ReplicatedStorage

local eventRemote = Instance.new("RemoteEvent")
eventRemote.Name = "XAdminEvent"
eventRemote.Parent = ReplicatedStorage

local adminCache = {}
local autoRejoin = {}
local buckets = {}

-- ============================== YETKİ =======================================
local function computeAdmin(player)
	if table.find(ADMIN_USER_IDS, player.UserId) then
		return true
	end
	if STUDIO_EVERYONE_ADMIN and RunService:IsStudio() then
		return true
	end
	if OWNER_IS_ADMIN then
		if game.CreatorType == Enum.CreatorType.User then
			return player.UserId == game.CreatorId
		end
		local ok, rank = pcall(function()
			return player:GetRankInGroup(game.CreatorId)
		end)
		return ok and rank == 255
	end
	return false
end

local function isAdmin(player)
	if adminCache[player] == nil then
		adminCache[player] = computeAdmin(player)
	end
	return adminCache[player]
end

local function giveMenu(player)
	local playerGui = player:FindFirstChildOfClass("PlayerGui") or player:WaitForChild("PlayerGui", 30)
	if not playerGui or playerGui:FindFirstChild(GUI_NAME) then
		return false
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 50
	clientTemplate:Clone().Parent = gui
	gui.Parent = playerGui
	return true
end

-- ============================== YARDIMCILAR =================================
local function reply(ok, tr, en, data)
	return { ok = ok, tr = tr, en = en, data = data }
end

local function allow(player, key, perSecond, burst)
	local now = os.clock()
	buckets[player] = buckets[player] or {}
	local bucket = buckets[player][key]
	if not bucket then
		bucket = { tokens = burst, last = now }
		buckets[player][key] = bucket
	end
	bucket.tokens = math.min(burst, bucket.tokens + (now - bucket.last) * perSecond)
	bucket.last = now
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens = bucket.tokens - 1
	return true
end

local function getParts(player)
	local character = player.Character
	if not character then return nil end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or humanoid.Health <= 0 then return nil end
	return character, humanoid, root
end

local function findTarget(userId)
	if type(userId) ~= "number" then return nil end
	return Players:GetPlayerByUserId(userId)
end

local function moveTo(mover, destination)
	local character, humanoid = getParts(mover)
	local _, _, targetRoot = getParts(destination)
	if not character or not targetRoot then
		return false
	end
	if humanoid.SeatPart then
		local weld = humanoid.SeatPart:FindFirstChild("SeatWeld")
		if weld then weld:Destroy() end
		humanoid.Sit = false
		task.wait()
	end
	local goal = targetRoot.CFrame * CFrame.new(0, 0, 4)
	pcall(function()
		mover:RequestStreamAroundAsync(goal.Position, 3)
	end)
	if character.Parent == nil then
		return false
	end
	character:PivotTo(goal)
	return true
end

-- ============================== SUNUCU LİSTESİ ==============================
-- Roblox oyun sunucuları roblox.com web API'lerine istek atamaz; bu yüzden
-- bu oyunun çalışan sunucuları MemoryStore ile birbirini bildirir.
local registry
pcall(function()
	registry = MemoryStoreService:GetSortedMap("XAdminServers_" .. tostring(game.PlaceId))
end)

local function isPublicLiveServer()
	return not RunService:IsStudio() and game.JobId ~= "" and game.PrivateServerId == ""
end

local closing = false

local function heartbeat()
	if not registry or closing or not isPublicLiveServer() then return end
	local ok, err = pcall(function()
		registry:SetAsync(game.JobId, {
			players = #Players:GetPlayers(),
			max = Players.MaxPlayers,
			started = math.floor(os.time() - workspace.DistributedGameTime),
		}, SERVER_TTL_SECONDS)
	end)
	if not ok then
		warn("[XAdmin] sunucu listesi güncellenemedi: " .. tostring(err))
	end
end

task.spawn(function()
	while not closing do
		heartbeat()
		task.wait(HEARTBEAT_SECONDS)
	end
end)

local function listServers()
	if RunService:IsStudio() then
		return false, "Sunucu listesi Studio'da çalışmaz (oyunu yayınla).",
			"The server list does not work in Studio (publish the game)."
	end
	if not registry then
		return false, "MemoryStore kullanılamıyor.", "MemoryStore is unavailable."
	end
	local ok, items = pcall(function()
		return registry:GetRangeAsync(Enum.SortDirection.Ascending, 100)
	end)
	if not ok then
		return false, "Sunucu listesi alınamadı.", "Could not read the server list."
	end
	local list = {}
	for _, item in ipairs(items) do
		local value = item.value
		if item.key ~= game.JobId and type(value) == "table" then
			table.insert(list, {
				jobId = item.key,
				players = value.players or 0,
				max = value.max or 0,
				uptime = os.time() - (value.started or os.time()),
			})
		end
	end
	return true, "Sunucu listesi güncellendi.", "Server list updated.", list
end

local function teleport(playerList, jobId)
	local options = Instance.new("TeleportOptions")
	if jobId then
		options.ServerInstanceId = jobId
	end
	return pcall(function()
		TeleportService:TeleportAsync(game.PlaceId, playerList, options)
	end)
end

TeleportService.TeleportInitFailed:Connect(function(player, result)
	if isAdmin(player) then
		eventRemote:FireClient(player, "teleportFailed", tostring(result))
	end
end)

-- ============================== AYAR KAYDI ==================================
local store
pcall(function()
	store = DataStoreService:GetDataStore("XAdminConfig_v1")
end)

-- İstemciden gelen tabloyu güvenli, düz bir tabloya indirger.
local function sanitizeConfig(input)
	if type(input) ~= "table" then return nil end
	local output, count = {}, 0
	for key, value in pairs(input) do
		if type(key) == "string" and #key <= 40 then
			local kind = type(value)
			local valid = kind == "boolean"
				or (kind == "number" and value == value and math.abs(value) < 1e7)
				or (kind == "string" and #value <= 64 and utf8.len(value) ~= nil)
			if valid then
				count = count + 1
				if count > 150 then return nil end
				output[key] = value
			end
		end
	end
	local ok, encoded = pcall(HttpService.JSONEncode, HttpService, output)
	if not ok or #encoded > 10000 then return nil end
	return output
end

local function storeFailure()
	return reply(false,
		"Kayıt servisi hata verdi (Studio'da: Game Settings > Security > API Services açık olmalı).",
		"Data store failed (in Studio enable Game Settings > Security > API Services).")
end

-- ============================== İSTEKLER ====================================
local actions = {}

function actions.ping()
	return reply(true)
end

function actions.info()
	return reply(true, nil, nil, {
		jobId = game.JobId,
		privateServerId = game.PrivateServerId,
		placeId = game.PlaceId,
		studio = RunService:IsStudio(),
		allowBring = ALLOW_BRING,
	})
end

function actions.servers(player)
	if not allow(player, "servers", 0.3, 2) then
		return reply(false, "Biraz bekle.", "Please wait a moment.")
	end
	local ok, tr, en, list = listServers()
	return reply(ok, tr, en, list)
end

local function joinListed(player, jobId)
	local ok = teleport({ player }, jobId)
	if not ok then
		return reply(false, "Sunucuya geçiş başlatılamadı.", "Could not start the teleport.")
	end
	return reply(true, "Sunucuya geçiliyor...", "Teleporting...")
end

function actions.joinServer(player, jobId)
	if not allow(player, "teleport", 0.2, 2) then
		return reply(false, "Biraz bekle.", "Please wait a moment.")
	end
	local ok, tr, en, list = listServers()
	if not ok then return reply(false, tr, en) end
	for _, server in ipairs(list) do
		if server.jobId == jobId then
			if server.players >= server.max then
				return reply(false, "Sunucu dolu.", "That server is full.")
			end
			return joinListed(player, jobId)
		end
	end
	return reply(false, "Sunucu artık listede yok.", "That server is no longer listed.")
end

function actions.serverHop(player)
	if not allow(player, "teleport", 0.2, 2) then
		return reply(false, "Biraz bekle.", "Please wait a moment.")
	end
	local ok, tr, en, list = listServers()
	if not ok then return reply(false, tr, en) end
	local open = {}
	for _, server in ipairs(list) do
		if server.players < server.max then
			table.insert(open, server)
		end
	end
	if #open == 0 then
		return reply(false, "Geçilecek başka açık sunucu yok.", "There is no other open server.")
	end
	return joinListed(player, open[math.random(1, #open)].jobId)
end

function actions.teleportTo(player, userId)
	if not allow(player, "move", 2, 4) then
		return reply(false, "Biraz bekle.", "Please wait a moment.")
	end
	local target = findTarget(userId)
	if not target or target == player then
		return reply(false, "Oyuncu bulunamadı.", "Player not found.")
	end
	if moveTo(player, target) then
		return reply(true, target.Name .. " yanına ışınlandın.", "Teleported to " .. target.Name .. ".")
	end
	return reply(false, "Karakter hazır değil.", "Character is not ready.")
end

function actions.bring(player, userId)
	if not ALLOW_BRING then
		return reply(false, "Bu oyunda getirme kapalı.", "Bring is disabled in this game.")
	end
	if not allow(player, "move", 2, 4) then
		return reply(false, "Biraz bekle.", "Please wait a moment.")
	end
	local target = findTarget(userId)
	if not target or target == player then
		return reply(false, "Oyuncu bulunamadı.", "Player not found.")
	end
	if moveTo(target, player) then
		return reply(true, target.Name .. " yanına getirildi.", "Brought " .. target.Name .. ".")
	end
	return reply(false, "Karakter hazır değil.", "Character is not ready.")
end

-- StreamingEnabled açıkken uzaktaki oyuncuyu izleyebilmek için
function actions.stream(player, userId)
	if not allow(player, "stream", 0.5, 2) then return reply(false) end
	local target = findTarget(userId)
	if not target then return reply(false) end
	local _, _, root = getParts(target)
	if not root then return reply(false) end
	local ok = pcall(function()
		player:RequestStreamAroundAsync(root.Position, 3)
	end)
	return reply(ok)
end

function actions.reset(player)
	local _, humanoid = getParts(player)
	if not humanoid then
		return reply(false, "Karakter hazır değil.", "Character is not ready.")
	end
	humanoid.Health = 0
	return reply(true, "Karakter sıfırlandı.", "Character reset.")
end

function actions.respawn(player, keepPosition)
	if not allow(player, "respawn", 0.5, 2) then
		return reply(false, "Biraz bekle.", "Please wait a moment.")
	end
	local saved
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if keepPosition == true and root then
		saved = root.CFrame
	end
	local ok = pcall(function()
		player:LoadCharacter()
	end)
	if not ok then
		return reply(false, "Yeniden doğulamadı.", "Respawn failed.")
	end
	if saved then
		task.wait(0.2)
		if player.Character then
			player.Character:PivotTo(saved)
		end
	end
	return reply(true, "Yeniden doğdun.", "Respawned.")
end

function actions.autoRejoin(player, enabled)
	autoRejoin[player] = enabled == true or nil
	return reply(true)
end

function actions.save(player, config)
	if not allow(player, "save", 1 / 6, 2) then
		return reply(false, "Kaydetmeden önce birkaç saniye bekle.", "Wait a few seconds before saving.")
	end
	local clean = sanitizeConfig(config)
	if not clean then
		return reply(false, "Ayar verisi geçersiz.", "Invalid settings data.")
	end
	if not store then return storeFailure() end
	local ok = pcall(function()
		store:SetAsync("u_" .. player.UserId, clean, { player.UserId })
	end)
	if not ok then return storeFailure() end
	return reply(true, "Ayarlar kaydedildi.", "Settings saved.")
end

function actions.load(player)
	if not allow(player, "load", 1 / 6, 3) then
		return reply(false, "Biraz bekle.", "Please wait a moment.")
	end
	if not store then return storeFailure() end
	local ok, data = pcall(function()
		return store:GetAsync("u_" .. player.UserId)
	end)
	if not ok then return storeFailure() end
	if type(data) ~= "table" then
		return reply(false, "Kayıtlı ayar yok.", "No saved settings.")
	end
	return reply(true, "Ayarlar yüklendi.", "Settings loaded.", data)
end

function actions.delete(player)
	if not allow(player, "delete", 1 / 6, 2) then
		return reply(false, "Biraz bekle.", "Please wait a moment.")
	end
	if not store then return storeFailure() end
	local ok = pcall(function()
		store:RemoveAsync("u_" .. player.UserId)
	end)
	if not ok then return storeFailure() end
	return reply(true, "Kayıtlı verilerin silindi.", "Your saved data was deleted.")
end

-- Menü kapatıldıktan sonra sohbetten "/x menu" ile geri istenebilir.
requestRemote.OnServerInvoke = function(player, action, argument)
	if not isAdmin(player) then
		return reply(false, "Yetkin yok.", "Not authorised.")
	end
	local handler = type(action) == "string" and actions[action]
	if not handler then
		return reply(false, "Bilinmeyen istek.", "Unknown request.")
	end
	if not allow(player, "all", 10, 20) then
		return reply(false, "Çok hızlı istek.", "Too many requests.")
	end
	local ok, result = pcall(handler, player, argument)
	if not ok then
		warn("[XAdmin] " .. action .. " hatası: " .. tostring(result))
		return reply(false, "Sunucu hatası oluştu.", "A server error occurred.")
	end
	return result
end

-- ============================== SOHBET KOMUTU ===============================
local oldCommand = TextChatService:FindFirstChild("XAdminCommand")
if oldCommand then oldCommand:Destroy() end
local command = Instance.new("TextChatCommand")
command.Name = "XAdminCommand"
command.PrimaryAlias = "/x"
command.SecondaryAlias = "/xadmin"
pcall(function() command.DeliverMessage = false end) -- komut metni argümanlarıyla gelsin, sohbette görünmesin
command.Parent = TextChatService
command.Triggered:Connect(function(source, text)
	local player = source and Players:GetPlayerByUserId(source.UserId)
	if not player or not isAdmin(player) or not allow(player, "chat", 2, 5) then return end
	local words = {}
	for word in string.gmatch(string.sub(tostring(text), 1, 120), "%S+") do
		table.insert(words, word)
	end
	table.remove(words, 1) -- "/x"
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if playerGui and not playerGui:FindFirstChild(GUI_NAME) then
		if string.lower(words[1] or "") == "menu" then
			giveMenu(player)
		end
		return
	end
	eventRemote:FireClient(player, "chat", words)
end)

-- ============================== OYUNCULAR ===================================
local function onPlayerAdded(player)
	if isAdmin(player) then
		giveMenu(player)
	end
	task.spawn(heartbeat)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

Players.PlayerRemoving:Connect(function(player)
	adminCache[player] = nil
	autoRejoin[player] = nil
	buckets[player] = nil
end)

game:BindToClose(function()
	closing = true
	if registry and isPublicLiveServer() then
		pcall(function()
			registry:RemoveAsync(game.JobId)
		end)
	end
	if RunService:IsStudio() then return end
	local list = {}
	for player in pairs(autoRejoin) do
		if player.Parent == Players then
			table.insert(list, player)
		end
	end
	if #list > 0 and teleport(list) then
		task.wait(8)
	end
end)
]======], nil)
local client = make("LocalScript", "XAdminClient", [======[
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
]======], server)
make("ModuleScript", "XAdminImages", [======[
-- XAdminImages (ModuleScript) - gorseller kodun icine gomulu (otomatik uretildi, elle duzenleme)
-- Roblox'a gorsel yuklemeden calismasi icin EditableImage kullanilir.
local Images = {}

local DATA = {
	logo = { width = 128, height = 128, format = "rgbCircle", data = table.concat({
		"EwIEEwIEEwIEEgIEEwIFEgIEEgMFEgIFEgIFEQIFEgIFEgMGEgMGEwMGFAIGFQIGFwMGGAMGGgMGHAMGHgUIIAcKIgcKIwcLJQgMJwgMKQgMKggMMwkNQAwRRw0SSAwSRgwSPAcNMwUKMQUKMAUKKQQIIwQIIwQI",
		"IwQJJAUJJAUKJQYKJQYKJwYKKAYLKQYLKAUJJgMHJgIHKQIHLwQKOAcNQgoRTA0WVBAZWxMfXxQgYRUhYhYiYxYhYxYeYRYeYBUdXhUdXRQdWhQcVhIbUxEaTxAYSg4XQgwTOwkQNAcOLQULKQQJJwQJJwUJKAUK",
		"KQYLKAYLJwYKJgYKJQUKJQQJJAQJJAQJJAQIJQQIJQQIJgQIJgQIJwQIJgQIJwQIJgQIJQMHJAMHIwMHIQMHHwMHHQMHGgMGGQMGGAMGFgMGFQMGFAMGFAMGFQMGFQMGFQMGFgMGFgIGFwIGGAIGGQMIGQMJGgMJ",
		"GgMJGgIIGgIIGgIIGQIHGQIHGQIIGQIHEwIFEwIEEwIFEwIFFAIEEwMFEwIFEwIFEwIFEwIFEgIGEgMGEwMGEwMGFAMGFQMGFwMGGAMGGgMGHAMGHgMGIAYKIQcLJAcKJggLKAgMKggMKwgMKwgMLQgMMAgNMAgM",
		"LwgMMQcMMwQJMQUJLQQJJwQIJgQJJgQJJQQJJQQJJwUKKAYLKQYLJwUJJQMIKAQJMQYMPwsSTBAYWBUdXxcfYRcfXxYdWxQaWBIYUxAZUA4XTg0WSwwVSgsUSAsQRwsPRQsQRQsQRAsQRAwRRQ0RRw0SSg8UTRAW",
		"TxEXUhIYVRIaUxEZTg8XRg0UPAkQMQYNKgUKJwUJKAUKKAYKKAUKJwUJJgQJJgQJJwQJJwQJJwQJKAQIKAQIKAQIKQQIKAQIJwQIJwQIJQQIJAMHIgMHIAMHHgMHGwMHGQMHGAMGFwMGFgMGFQMGFQMGFgMGFgMG",
		"FwMGFwMGGAIGGQMGGQIIGgMJGgMJGwMJGwMJGwIJGgIIGgIIGgIIGQIHGQIHGAIHEwIEEwIEFAIFFAIEFAMFFAIFEwMFFAIFFAIFEwIGEwIGEwMGFAMGFAMGFAMGFQMGFgMGFwMGGQMGGgMGHQMGHwMHIQcLJAcL",
		"JwcLKQgMKwgMLAkMLgkNLgkNLgkNLggMLQgMLQgMLQQJLAQIKgQJKQUJKAUJKAUJKQUKKQUKJwQIJQMHKwUKOgoRTRIaXBghYRoiXRgeVBQZSw8URAwQQgoPQQgOQwgORQkPSAkTSQkUSgoVSwoVSwoVSwoSSgsT",
		"SQsTSAoSRgoSRQoSQwoSQgoRQAoRPwoRPgoQPgoQPgsQQQwRRg4TTBAVUhEYUxEZTw8XRQwUOAgPLQULKAQIKAQJKgUJKQUJKAUJKQUJKQQJKgQJKgQJKwQIKgQIKgQIKQQIKAQIJgQIJQQIIwQIIQMHHwMHHAMH",
		"GgMHGQMHFwMGFgMGFwMGFgMGFgMGFwMGGAMGGAMGGQMGGgIIGwMJGwMJHAMJGwMJGwMJHAIJGwIJGgIIGgIIGgIIGQIHGAIHEwIFFAIEFAIEFQMFFQIFFQMFFQMFFQIFFAIGFAIGFAMGFAMGFAMGFAMGFAMGFQMG",
		"FgMGFwMGGQMGGgMGHQMGIAMGIgUJJAgLJwcLKQgMLAkNLgkNLwkNMQkNMQkNMAkNMAgMLgkNLQcMLQQJLAUJKwUJLAUKKwQJJwIHKgMIOQkQUBMbYBojYBsiVRYcSBAVPwsQPAgOPggPQgkRRgoSSAsTSgsTTAsT",
		"TQsSTAsUTAsVTAsUTAsUSwsTSwsQSQsQSAsQRwsQRgsQRQsRRQsRRAsRRQsSRQsTRQsURQsURQsURAsTQgsTPwoRPgoQPwsQQw0SSw8VURAXUA8XRgsUOAcOLQQKKgQILAUJLAUJKwUJKwUJLAQJLAQJLAQJLAQI",
		"KwQIKQQIJwQIJgQIJAQIIgQIIAMHHgMHHAMHGgMHGQMHGAMGFwMGGAMGGAMGGAMGGQMGGgMGGgMHHAMJHAIJHAMJHAMJHAMJHAMJHAIJHAIJGwIJGgMIGgIIGQMIGAIHEwMEFAIEFQMFFQIFFQMFFgMFFQMFFgIG",
		"FQIGFQMGFQIGFQMGFQMGFQMGFAMGFQMGFwMGFwMGGQMGGwMGHgMHIQMHJAMHJgYLKAgMKwgMLQgMMAkNMQkNMQkNMgkNMgkNMggNMQgNMAgNMAUKMQUKLgQIKgIGMwULSxAYYBoiYhsiVBUaRA0SPAoPPQkQQQoS",
		"RAsTRgsTRgsTRgsSRgsRRgsQRgsQRwoPRwoPRwoQRwkSRwkSRggSRQgRRQgORAgOQwgOQggOQQgOQAgOQAkPQAkPQAoPQQsQQQsQQgwRQwwRQwwSRAwTRQsTRQsURQsUQgsTPwoRPgoQQQsQSQ0TUA8WTw0WQwkS",
		"NQUMLgQJLgQJMAUJLwUJLQUJLQUJLQQJLAQJKgQIKAQIJwQIJQQIIwQIIQQIHwQHHQMHHAMHGwMHGgMHGQMHGQMGGQMGGQMGGgMGHAMIHAMJHQMJHgMJHQMJHQMJHgMJHQMJHAIJHAIJGwIJGwIJGQIIGAIIFwII",
		"EwIEFAIFFQIFFQMFFgMFFgMFFgMGFgIGFgMGFgIGFgMGFgMGFQMGFQMGFgMGFgMGFwMGGAMGGQMHHAMHHwMHIQMHJAMHJwQIKQgMLAgMLggMMAkNMgkNMgkNMwkONAoONAkOMwkNNAkOMQYKLwIGPggPWBUeZRsk",
		"WxcdRw4TPAgOPQgOQwoSRQsURQsURAsTQwsSQgsQQQoPQQkPQAgPQAgOQAcOQQYNQQYNQQYOQQYQQQYQQAYQQAYOQAYMPgYMPQYMPAYMOwYMOgYMOQYMOQYMOgYNOgcOOwcPPAgPPgkPPwkQQAoQQQsQQgwRQwwS",
		"RAwSRQsURQsTQwoSQAoRPwoPQwsQTA0TUg4VSwoTPAYNMQQJMQQJMQUJLwUJLgQJLAQJKwQJKQQJJwQIJQQIIwQIIgQIIAQIHwQIHgQHHAMHHAMHGwMHGwMHGwMGGwMGHAMHHQMKHgMKHgMJHgMJHgMJHgMJHgMJ",
		"HgMJHQIJGwIJGwIJGgMJGQIJGAMIFgIHEwMFFAIFFAMFFQMFFgMFFgMGFwMGFwMGFgIGFwMGFwMGFwMGFgMGFgMGFwMGFwMGGAMGGQMHGgMHHAMHHwMHIgQHJAQIJwMHKQUKLAgMLggMMAgNMgkONAkONQkONgoO",
		"NwoPNQgMMgYKQw0TYBggaRwkVxQZQwoPPggOQwoRRgsTRQsTRAsRQwwRQQsQQAsQPgkPPQcOOwYNOwYNOwYMOwYMPAYLPAYLPQYLPQYLPQYNPgYPPgYPPQYNPQYLPAYLOwYLOgYLOAYLNwYLNgYLNgYLNgYLNgcM",
		"NgcMNwcMNwcMOAcNOQcOOwcOPAgPPgkPQAoQQQsQQwsQRAsRRQsSRwsTRQoSQgoQQwoPSgwRUg0UTgsTPgYOMgQJMQQJMQUJLgQJKwUJKgQJKAQJJgQIJQQIIwQIIQQIIAQIHwQIHgQIHgMHHgMHHgMHHgMGHQMH",
		"HQMJHwMKHwMKHgMKHwMJHwMJHwMJHgMJHgMJHQIJHAIJGwIJGgMJGAIIFwMHFgIFEgIFEwIFFAMFFQMFFgMGFwMGGAMGGAIGFwMGGAMGGAMGFwMGFwMGGAMGFwMGGAMGGQMHGgMHGwMHHgMHIAQIIgQIJQQIJwQI",
		"KgQILAcLLggNMAgNMwkNNQoONwoOOAkNNAcKRAwSZBskbB8oVRQZRAkNRAgPSAsSSQsTRwsSRAsQQgoPQAkPPggPPAcPOgcOOAcNNwYLNgYLNwYLNwYLOAYLOgYLOgYLOwYLPAYLPAYNPQYPPQYPPAYNPQYLOwYL",
		"OgYLOQYLOAYLNwYLNgYLNQYLNQcLNQcMNQcMNQcMNQcMNQcMNgcMNgcMNwcMOAcNOQcOOwcOPQcOPwkOQgoPRAsQRwsRSQsTSQsTRgoRRAoPSgwQUg0TTgoTPQYNMQQJMAUJLgUJKgQJKQQJJwQJJgQJJAQIIwQI",
		"IgQIIQQIIQQIIAQIIAMHIAMHIQMHIAMJIAMKHwMKHwMKIAMKHwMKIAMJIAMJHwMJHQMJHAMJHAIJGwIJGQMIGAIHFwMFFQIFEgIFEwIFFAMFFQMGFgMGFgMGFwMGGAMGGQMGGAMGGAMGGAMGGAMGGAMGGQMGGgMH",
		"GwMHHAMHHQMHHwQIIQQIIwQIJQQIJwQIKgQILAUJLggNMQkNNAkNOAoONQcLPgoPYRojbyApWRUbRgsRSAwTTQsUTQsTSQsRRgsQQwoPPwgOPQcOOQYMOAYMNwcMNgcMNQcMNQYLNQYLNQYLNwYLOAYLOgYLOwYL",
		"PAYLPgYLPgYMPgYPPgYOPgYMPgYLPQYLPAYLOgYLOgYLOAYLNwYLNgYLNgcLNgcMNgcMNQcMNQcMNQcMNQcMNQcMNQcMNQcMNgcMNgYLNwULOwcOPggPPwgOQwoPRgsPSAsRSwsSTAsTSAoSRQoPSQsQUgwTSgkR",
		"NwULLwQJLgUJKgUJKAQJJwQJJQQJJAQIJAQIIwQIIwQIIwQIIwQIIwQHIwMJIwMLIgMLIQMKIAMKIAMKIAMKIAMKHwMJHwMJHgMJHQIJGwMJGgIIGAMHFgIEFAIEFAIFEgMFEwIFFAMGFQMGFgMGFgMGFwMGGAMG",
		"GQMGGQMGGQMGGQMGGQMGGgMHGwMHHAMHHAMHHgMHHwQIIAQIIgQIJAQIJgQIKAQJKgQJLAQJLwYKMwkONAgMNQYKVBQccSIrYBkfSQ0SSgsSUA4WTw4WTA0TSQoPRQkPQQcOPgYNOwYMOAYLNgYLNQYLNQcLNQcM",
		"NQcMNQYLNQYLNgYLOAYLOQYLOwYLPAcMPgcMPwcMQAcMQAcPQAcPQQcNQAcMQAcMPgcMPgcMOwcMPAcNOgcMOgcMOAcMOAgNNwcMNwcMNwcMNgcMNgcMNQcMNQcMNQcMNQcMNQYLNQYKOQkNOwgNOgULPQYNQAcO",
		"RAkPRwoPSgsRTAsSTAsTSQoRRAoPSgsQTwsTQgcQMQQKLQUJKwUJKAQJJwUJJgQJJgQJJQQIJQQIJQQIJgQIJQQJJgMLJQMLJAMLIwMLIgMKIQMKIAMKIAMKHwMKHgMJHgMJHQMJGwIIGQMHFwIFGgYKHAoMEwEE",
		"EgIFEwIGEwMGFAMGFQMGFwMGGAMGGAMGGAMGGQMGGQMGGgMGGwMGHAMHHQMHHgMHHgMHHwQIIAQIIQQIIwQIJQQIJgQJKQQJKgQJLgUJMwUKLwQIPwsRax4oah4lTQ8USQwSUg8XUg4WTw4UTA4TSAwSRAcOQAYN",
		"PQYMOwYLOAYLNgYLNQYLNQYLNQcLNgcMNgcMNwcLNwcMOAcLOwcMOwcMPggNPgcMQQgNQAcMQgcMQQcOQQcPQQcMQQcMQAcMPwcMPwcMPQcMPAcMOwcMOwcNOgcMOwkOOggNOwgOOQgNOQgNOAgNOAgNNgcMNggM",
		"NgcLNQYLNQYLNQYLNwYLOAYLOgYLPAYLPwYNQgYORQkPSAoPSgsRTAsSSwsTRgoRQwsPSgwRSgoSNwUMLQQJKwUJKQUJKAUJKAUJKAQIKAQJKAQIKAQJKAQLJwQMJwQLJgMLJQMLJAMLIgMKIQMKIAMKHwMKHgMK",
		"HQMJGwMIGgIHGQMGFwMGFwQIFwYJEwIEEQMGEgIGEwMGFAMGFgMGFwMGFwMGGAMGGQMGGQMGGgMGGwMHHQMHHgMHHwMHIAMHIAQIIQQIIQQIIwQIJAQJJgQJJwQJKQQJLAUKLwUJLgEGUhEabyIrVRQaRQoQTw0V",
		"Ug8XUQ8WTw8USwwSRwoSQwkRQAcOPQYKOwYLOgYLOAYLNwYLNwYLNgYLNwcLNwcMOQgNOgcMOwcNOwcMPAcMPAcMPgcMPwcMQAcMQQcMQgcMQgcMQgcMQwcMQgcMQQcMQAcMPwcMPgcMPQcMPAcMOwcMOwcMOggN",
		"OwgNOggNOwgNOggNOwgOOggNOggOOQgNOAcMNwYLNwYLOAYLOAYLOAYLOgYLOwYLPAYLPQYLQAYMQwYORgkPRwsPSQsRSwsTTA8XQgkQQwsPSwsSPwcPLwQJLAUJKwUJKgQJKQUJKgQIKgQJKgQMKgQMKQQMKQQM",
		"KAQLJwMLJQMLJAMLIgMKIAMKHwMKHgMKHQMJGwMHGQMGFwIGFgMGFAIGEwIFEwIGEQMGEgIGEwMGFAMGFQMGFgMGFwMGGAMGGQMGGgMGGwMHHQMHHgMHIAMHIQQHIQQIIgQIIwQIJAQIJAQIJQQJJwUJKAQJLAUK",
		"KwMHMwQKZBskZxwiRQoPSAwTUA4XUA0VTw4UTQ0TSgsTRgkRQwkPQQkPPwkPPQYLPAYLOwYLOgYLOQYLOQcLOgcMOQcMOwgNOggNOgcMOQYLOwcMPAcMPgcMPwcMQAcMQgcNQwcNQwcNRAcNRAcNRAcNRAcNRAcN",
		"QwcNQgcNQAcNPwcNPgcNPgcNPQcNPQgOPAgNPAgNOwgNOwgNOggNOggNOwgNOgcMOwcNOgcMOwcMOQYLOgYLOgYLOgYLOwYLOwYLOwYLPQYKPgYLQAYMQgcORQkPRwsQSAsSSAsTRAoRQAoPRwsRRgkRNAULLgQJ",
		"LQUJLAQJLAUJLAQMLAQMKwQMKwQMKgQMKgQMKAQLJwMLJQMLIwMLIQMLHwMKHQMJGwMHGgMGGQMGFwMGFgMGFAMGEwMGEgIGEgMGEgIGEwMGFAMGFQMGFQMGFgMGGAMGGQMGGgMHHQMHHgMHIAMHIQQHIgQIIwQI",
		"JAQIJAQIJQQJJgQJJwUJKAQJLAUKKQIGPgoRbCAoVhQZQAcMSwoSTg0VTQ4UTA0SSgsSRwkRRAkQQgkPQQkPQAkPPwkPPggNPQYLPgcMPAcLPgcNOwcMPAcNOgcMOgcMOgcMPAgNPwoPPQcMPgcNPwcNQQcNQgcN",
		"RAcNRQcNRQcNRgcNRwcNRgcNRgcNRgcNRAcNQwcNQggNQQcNQAgNPwcNPwgNPwgOPwgOPwgOPggOPQgOPQgOPAgNOwgNOwcMOgcMOwcMOwcMPQcMPQcMPAcMPAcMPAYLPAYLOwYLPAYLPAYLPAYKPQYLPwYNQQgO",
		"RAoPRgsRSAsTRwsTQQoQRAsPSQoSOgYNMAQJMAUKLwQMLgUNLQQNLQQNLQQMLQQMKwQMKQQMKAQLJgMLJAMLIgMLHwMJHAMHGgMGGQMGGAMGFwMGFQMGFAMGEwMGEgMGEgMGEgIGEwMGFAMGFAMGFQMGFwMGGAMG",
		"GQMHGwMHHQMHHwMHIQQHIgQIIwQIJQQIJQQIJgQJJwQJKAUJKQUJLAUKKAEGShAYbSEpSA4SQAgOSwsTTAoSSgsQSAwSRgoSRAkQQwkPQgkPQQkPQQkPQQkPQAkPQAkPPwcMQAcMQAcMPgcMPQcMPAcMPAcMPAcM",
		"PQcMPggNQAkOPwcNQAcNQQcNQwcNRAcNRggNRwcNRwcNSAcNSAcNSAgOSAgNSAgORwgORgcORAgORAcOQwgOQgcNQQcNQQgOQAgOQAgOQAgOPwgOPwgOPggOPggNPQcMPQcMPQcMPQcMPQcMPQcMQAgNPwcMPwcM",
		"PQYLPAYLPAYLOwYLOwYLOwYLOwYKOwULPwYNQQgORAoPRgoSSAsTRQoRQwoPSgoRQAYOMwQLMgUNMAUNLwUNLgQNLgQNLgQMLAQMKgQMKAQMJgQLJQMLIgMKIAMHHQMGGgMGGAMGFwMGFgMGFQMGFAIGEwMGEgIG",
		"EgQHEgMGEwMGEwMGFQMGFgMGFgMGGAMHGgMHHAMHHgMHIAMHIgQIIwQIJQQIJgQIJwQJKAQJKQQJKQUJLQUJKQEGVhYeaB4lPwkOQwkQSgsTSAsRRwsQRQgOQgYOQAkPQQkOQQkPQQkPQgkPQgkPQgkPQwoQQwoQ",
		"QwkPQAcMQAcMPwcMPwcMPwcMPwcNPwcNPwcNPwcNQAcNQQcNQgcNQwgNRAcNRggOSAgOSQcOSQcOSgcOSggOSggOSggOSggOSQgORwcORwgORQgORAgORAcORAgOQwgOQwgOQwgOQggOQQgOQQgOQAgOQAcNPwcN",
		"PwcNPwcNPwcMPwcMPwcMPwcMPwcMQQcMQAcMQAcMPQYLPAYLOwYLOgYLPAYLQwcMSQgOSwcQSggQRgoPRwoRSQsTRwoSRAoPSgoSRQcSNQQNMwUNMQUNMAUNLgQNLgQMLQQMKgQMKQQMJwQLJQQKIgMHIAMHHQMH",
		"GgMHGAMGFwMGFQMGFAMGEwMGEwMGEgMGEgQHEwQHEwMGFAIGFAMGFQMGFwMHGAMGGgMHHAMHHwMHIQQIIgQIJAQIJgQIJwQJKQQJKQQJKgUJLQUJKwIHXRkiYhwiPAcMRQoSSAsTRgsRRAoPQQcOPwYMPQYKPwkO",
		"QAoQQAkPQQkPQgkPRQoQRQoPRQoQRAoQQwkPQgcMQgcMQgcNQQcNQQcNQQcNQQcNQQcNQgcNQgcNQwcORAgORQgORwcOSAgNSQgOSwgNSwcNTAcNTAgNTAgOTAgOSwgOSwgOSgcNSAgOSAgNRwgORgcNRQgNRQgO",
		"RQgORAgORAgORAgOQwgOQggOQQcNQQcNQQcNQQcNQQcNQQcNQQcNQQcMQAcMQAcMQAcMQAcMQQcNPgcMOwYLPgYLSwkPUwsRVAsSVQsRVgoSUQkSRwkPRwsQSgsSSwoTRgoTSQoTRwcTOAQNNAUMMgUNMAUNLgQN",
		"LQQNLAQMKgQMJwQKJQQIIgMHIAMHHQMHGgMHGAMHFgMGFgMGFAMGEwMGEwMGEgMHEwQHEwQHFAQHFAMHFQMGFQMGFwMGGQMHGwMHHQMHHwQIIQQIIwQIJQQIJgQIKAQJKQQJKwUJLQUJLQMIZBwlXBkeOwcMRwsT",
		"SAsSRQsQQgkPPwYOPAYLOwYKPAYLPQcMPwkPQAkQQgoPRQoQRQoQRgoQRQoPRQoQRQoQRAgORAcMRAgNRAcNQwcNQwcNQwcNQwcORAcORAcORQcNRggNRwgNSAgNSggOSwgOTAgOTQgNTggNTggOTggOTggOTQgO",
		"TQgOTAgOSwgOSggOSQgOSAgNSAgORwgPRwgPRwgORggORQgORQgORAgORAcOQwgOQwcNQwcNQwcNQwcNQwcNQwcNQwcMQgcMQQcMQAcMQAcMPwcMQAcMSQgOVQsSVQwSVAsSVAsSVQsRVwsSTgcRRAgOSAsRTAoV",
		"TAoVSAoUSQoTSAgTOQUNNAUMMgUNLwUNLQQNLAQMKgQKJwQIJQQIIgQIIAMHHQMHGwMHGAMGFgMHFQMGFAMGFAMGEwQHEwQHEwQHEwMHFAQHFAQHFQMHFgMGGAMHGQMHGwMHHgQIIAQJIgQIJAQIJgQJKAQJKAQJ",
		"KwUJLQUJLgIIZx0nWhcdPAcMSAsTRwsSRAsQQQgOPQYNOwYLOgYKOgYLOwYLPQYLPgYMQgoQRAoPRQoQRQoPRgoQRwoQRwoQRwoQRwoQRgcNRgcNRggNRgcORQcORQcORQcNRQgNRggNRwgNSAgOSQgOSwgOTAgO",
		"TQgOTggOTwgOTwgOUAgOUAgOTwgOTwgOTwgOTggOTQgOTAgOSwgOSggOSggOSQgPSQkPSAkPSAgPSAkPRwgORggNRggNRggNRgcORQcORgcNRQgNRQcNRQcNRAcNRAcNQwcMQgcMQAcMPwcMQgcMUwoRWAwTVQsS",
		"VQsSVAsSVAsSVwsSUwkQRAUORAgRSQsTTAsVTQoWSQoUSQoTSAcTOQUNMwUMMAUNLgUMLAQLKgQIJwQIJQQIIgQIIAQIHQMHGwMHGQMHFwMGFQMGFAMGFAQHFAQHEwMHEwQHFAQHFQQHFQQHFgQIGAQHGQMHGgMH",
		"HAQHHwQIIQQIIgQIJAQJJgQIKAUJKgUJLQUJLQIHZx4nWRccPAYMSQsTSAoSRAsQQAgOPAYMOQYKOAYLOAYLOgYLOwYLPgcMQAcMQggOQwoQRAoPRgoQRwoQSAoQSQsQSQsQSQsRSQkPSAcNSQgOSAgNSAgNSAgN",
		"SAgOSAgOSAgOSQgOSggOSwgOTAgOTggOTwgOUAgOUQgOUQgOUggPUggOUQgPUggPUQgPUAgPTwgPTggPTQgOTAgOTAgOTAkQSwkPSwkPSgkPSQkPSQgOSAgNSAgOSAgNSAgNSAgNRwcNRwgORwgORwcNRgcNRgcN",
		"RAcNQwcNQgcNPwcMQwcNVAsSWQwTWQwTVgwSVgsSVgsSVwsSVAoRQwYOQAUPRQcSSgsTTAsVTQoWSQoURwoTRgcTNwUNMgUMLwULKwUJKQQJJwQJJAQIIgQIIAQIHgQHGwMHGQMHGAMHFgMHFQQHFAQHFAQHEwQH",
		"FAQHFAQHFAQHFgQIFwQHGQQIGgQIGwMHHQQIHwQIIQQIIwQIJQQIJwUJKAQJLAUKKwEGZBwlWhgdPAcMSQsTRwoSRQsPQAgOPAYMOQYKOAYLOAYLOQYLOgYLPQYLPwYLQgcMQQYLRAgORgkPSAkPSQoPSwoQTAoQ",
		"TAoQTAoQTAkQTAcNTAcNSwcNSwcNSwcNSwgOSwgOSwgOSwgOTAgOTQgOTwgPUAgPUQgPUwgPUwgPVAgPVAgPVAkPVAkPVAkQVAkQUwgQUgkPUQkPUAkPTwgPTggPTgkQTQkQTQkQTAkQTAkPSwgOSggOSggOSggO",
		"SggOSggOSggNSggNSQgNSQcNSAcNSAcNRgcNRQcNQwcNQQYMRAYMVAoRWQwSWQwTWQwTWQwTVwsSWAwSUgoSQAYOPQYOQQYQRQcSSQoSTAsVTQoWSAoURwoTRQcSNQQLMAUJLAQJKQUJJwQJJQQIIgQIIAQIHgQI",
		"HAQHGgMHGQMHFwQIFgQIFQQHFAQHFAMHFAQHFAQHFQQHFwQHGAQIGgQIGwQIHQQIHgQIIAQIIQQIIwQIJQUJJwQJKwUKKQEGXhkiXRkfPAYMSQsTRwoSRQsQQAcOPQUMOgUKOAUKOQUKOgUKPAUKPgUKQgYLQgYL",
		"QwYLRQYLRwYLSQkOSwkPTQkPTgkQTwkQUAkQUAoQUAoQUAcNTwYMUAcNTwcNTwcNTgcNTgcNTgcOTwcOTwgOUAgPUQgPUwkQVAkQVQkQVgkQVwkQVwkQWAkQVwkQVwkQVwkQVgkQVQkQVAkQUwkQUgkQUQkQUQoR",
		"UQoRUAkRTwkRTgkPTggPTQgOTQgOTAgOTAgOTAgOTAgOTAcNTAcNTAcMSwcMSgcMSQYMSAYMRgYMRQYMRAYLTwcOWwsSWwsSWwsSWwsSXAsSWQsTSggRPQYOPQYPPwYOQQYQRQcSSQoTTAoVTAoVRwoURgoQQwcP",
		"MgQKLgUJKQQJJwUJJQQIIwQIIQQIHgQIHQQIGwQIGgQIGAQIFwQHFQQHFQQHFAQHFAQHFQQHFgQIGAQIGQQIGgQIHAUIHgUJHwUJIQQIIgQJJAQJJgQJKgUKJgEFVRYeYxwjOgYMSAsTSAoSRQsQQAcOPQUMOwUJ",
		"OwUKOwUKPAUKPQUKQAYLQwYMQgYLRQYLRwYLSQYMSwYLTQcNTwkQUQkPUwoQVAkQVQkQVgkQVgoQVQgPVQYNVQcNVQcNVAcNVAcOUwcOUwcOUwgOVAgPVAgPVQgPVQkQVwkQWAkRWQkRWgkRWgkRWgkRWgkRWgkR",
		"WgkRWQkRWAkRVwkRVgkRVQkRVAkRVAoRUwoRUwoRUgoRUQkQUAkQUAgPTwgPTwgPTwgOTwcOTwcNTwcNUAcNTwcNTwcMTgcMTgYMTQcMTAYMSgYMSAYMSQYLVQgOXQoRXgoSXQsRXAoSUQgRQwUOPgYPPgYPPgYP",
		"PwYOQQYQRAcSSAsSSwoUSwoTRQoQRQoPQAcPLwQJKwUJJwQJJQQJIwQJIQQIIAQIHgQIHAUJGwQIGQQIGAQIFwQHFQQHFAQHFAQHFgQHFwQHGQQIGgQIHAUIHQUJHwUJIAUJIgUJIwQJJQQJKQUKJgIGSBAXaB8m",
		"OwcMRgsTRwoSRAsQQQgOPQULPAUJOwUKPAUKPgUKPwUKRAYMRQYLRgYLSQYLSwYLTQYLTwYLUQYLUwYLVgcNWAkPWQkPWwkPXAkPXQkQXQkQXQoQXQcNXAcNXAcNWwcNWgcOWggOWQgPWQgPWAgPWAgPWQgPWgkQ",
		"WgkRWwoRWwoRXAoRXQoRXQoRXQoRXQoRXQoRXAoRWwoRWgoRWQoRWAoRWAoRVwoSVgoRVQoRVQoRVAkRUwkQUwkQUgkQUggPUwcOUwcOUwcNUwcNVAcNVAYNVAYNVAYMUwYMUgYMUgYLUQYLTwYLTQYLTQYLUQYM",
		"VQcOVAcOTAYORgYOQwYOQAUNPwYPPgYPPQYPPgYOPwYPRAcRRwsQSgoSSAoSQgoQRAoQOwYOLAQJKQUJJgUJIwQJIgQIIQQJHwUJHgUJHAUIGgQIGQQIFwQIFgQIFQQHFQQHFgQHGAQIGgQIGwQIHQUJHgUJIAUJ",
		"IgUJIwUKJAUKKAUKJgMHOgoQbSEpPQkORAoSRgoSRAsQQAgOPAUMOwUJOwUKPAUKPwUKQQUKRwYLSAYKSgYLTQYMUAYMUgUOVQUPWAYPWgYQXAYQXgYQYAgTYgkUYwkUZQoUZQoUZgoUZgoVZgkUZgcRZQgRZAgQ",
		"YwgPYggPYAgPXwgPXgkPXQkQXQkQXQkQXgkQXgoQXgoRXwoRYAoRYAoRXwoRXwoSXwoRXwoSXgoRXQoRXAoRWwoRWgoRWgsSWQsSWAoSWAoSVwoRVwkRVgkRVgkQVggPVwgPVwgOWAcOWQcOWQcNWgcNWwcNWwcN",
		"WwcOWwcOWgYOWQYOVwYNVQYNUwYMUAYLTgULSwYNSAYNRgYORAYORQYPQAUNPgYPPQYPPAYOPQYNPwUMQgcORgsQSAoSRgoSQAoPRAoQNgUNKgQJJwUJJQQJIwUJIgUKIAUJHwUJHQUJGwUIGgQIGAQIFwQHFQQH",
		"FgQIFwQIGQQIGwQIHAUIHgUJHwUJIQUJIwUKJAUKJgYKKAUKLQQJaiApRQ4TQAkQRgsTQwsQQAgOPAUMOgUJOgUKOwUKPwUKQwYLRwYLSwYLTwUNUgUPVgUQWQURXAURYAUSYgUSZQUSZwYSaQYSawYTbQgVbgkV",
		"bwgWcQgWcgkWcgkWcgkWcgcUcAcUbwgUbggUbAgUaQkTZwkRZQkQYwkQYgkQYQkQYQoQYgkRYgoRYgsSYgsSYgsSYgsSYwsSYgsSYQsSYQsSYAsSXwsSXgsSXQsSXQsTXAsTXAoSWwoRWgoRWgoRWQkRWggQWwgP",
		"WwgPXAgPXQgOXwgOYAcOYgcQYwcSZAcSZAYTZQYTZAYTYwYSYQYSXwYSXAYRWAUPVQYOUQYOTQYOSwYPRwYORAYORAYPPwYOPQYOPAYOOwYLPAYKPQUMQQgORQsQRgoSRAoSPwoPQwkRMQULKQQJJwUKJAYKIwUJ",
		"IQUJIAUJHgUJHAUIGwQIGQQIGAQIFgQIFwQHGAQIGgQIGwQIHQUJHwUJIAUJIgUKIwUJJQUKKQYLJQIHXhskUxUaOwcNRQsTQwsRQAkOOwYNOAUKOAUJOwUKPQYKQQUKRwYLTgcNUgcQWAYSXQYSYQYTZgcTagkS",
		"bQoTcQsTcwsTdgsUdwsUeQsUewwVfQ4Xfg4Xfw4XgA4XgQ4XgQ8YgA0WfwwVfQwVewkVeAkWdAkWcQkWbgkUawkRaQkRZwkRZgoRZgoSZQoSZQsSZQsTZQsTZgsTZgsTZQsTZQsTZAsTYwsTYgsTYQsTYAsTYAsT",
		"XwsTXgsSXgsSXQsSXQoRXgkQXgkQXwkQYAkQYggPZAgPZggRaQgTbAgTbwcUcAcUcQkTcgsTcQoTcAoTbggSawcTZwYSYgYUXQYUWAYRUwYOTgYPSgYORgYORAYOQQYOPgcOPAYLOgYLOQYLOgYKPAUMQAgOQwsQ",
		"RQoSQQoRPwoPQQgQLAUKKAYKJgUKJAUKIgUKIQUJHwUJHgUJHAUIGgQIGQQIFwQHGAQIGQQIGwQIHAUIHgUJIAUJIgUJIwUJJAUKKAYLJQMHSREZYx4lOAgNRQsTQwsRQAoPOwYNNwYLNgUKOAUKOwUKPgUJRgYL",
		"SwYLSwAJUgAJWQALYAALZgIKbQYLcgYNdwcPegcPfQgQgAgRgggRgwgRhQgRhwkSiAsUiQwUigwUiwwUiwwVigsUiQoShgoSgwkRgAUQfwcVewgVdwkWcwoVcAoTbQoSawoSagoTaQoTaQoTaAsTaAsUaQsUaAsU",
		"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",
		"FgMGGAMHGgMHHQMHHwQHIgQIJAMIJwQIKgQKLgQMMQQLQQUQTwsVSQ0TUA4WUA4VTQ0TSQoSRgoQQwkPQgoPQwkORQkORwgNSgYOSwQMTQQMTAMOSwMNRwMLQwIKPwQJPgYJPgYJPgYJPgYJPgYJPgYJPwQJRQQL",
		"SgQMUAUOVQYPWAYPWQYNWQcNWAgPVwgPWAgPWAgQWAkRWAkRWQoRWQoSWQoSWQoSWgoSWgoSWgoSWwoSXAoSXQoSXgsSXwoSYAoSYAoSYQoSYQoSYQoSYgkRYgkRYwkRZAkQZwkQaQgQawcSawcTaAYSYgUPVwUM",
		"UAcLSwgLSQcKSAcLSAcLSAcLRwcLRgcLRgcLRQcKQwcKQwYKQgYKQQcKQAYKQgcKQAYKOgYINwUINQIINQIINwIJOQIKPQMJQQUJPQQJOwQJOgUJOgUJOwULQAUQRgkSSwoUTgoVRgsTWhMaVxAZNggLOAkONgkN",
		"NQkNMwkNMgkNMAgMLQgMKggMJwgMJQcLFgMGGAMGGgMGHQMHIAMHIwMHJQQIKQQLKwQMLgQMMgQMNQYMSwsUTw4UTQ4UUg4WUQ4VTQ0SSAkRRAoPQgkPQQkPQggOQwUNRgYORwQMSQQKSgQKSQQNSAQMSQQMSwQM",
		"SwQMTAYMSwYLSQYLSQYMSQQMSQQNSgUNTQUOUQUOUwUMVAYMVAYMVAcNVAcOVQcOVAgPVAkQVQkQVQkQVgkQVgkRVgkRVgoRVgoRVwoRVwoSWAoSWQoSWQoSWgoSXAoSXQoSXQoSXgoSXgoSXgoSXgkRXgkQXwkQ",
		"XwkQYAgQYggPZAcOZQcRZQcSYgcRXwYQWwUOWAcOVwgOVwcNVgcNVgcNVQcMVAcMUgcMUQcMUAYMTwYMTgYMTQYMTAYMTQcMSwYMRgULQwQMQAQMPgQMPQMMPQMKPgUJOwQJOgQIOAQJOAQJOAUJPAUMQggOSAoT",
		"SwoVRwkUTgwVYBIcNwgMNwkNNQkONAkNNAkNMwgNMQkMMAgMLggMKwgLKQgLJggLFgMGGAMGGwMHHgMGIQMHJAQIJwQLKgQMLAMMLgUMMggNNgoNPAkOUQwVTg4TUA4VUg4WUA4UTAwSRgkRQgoPQAgOPwUNQAUN",
		"QAUNRQYLRAQJRAQJRgQJSwQLTwUOUQUPUgUPUwUQUwUQTwQPTAQPTAUOTAUOTAUNTQUMTgULTwULUAYMUQcNUAcNUQcNUQcOUQgPUggPUggPUgkQUwkQUwkQUwkQUwkQUwkQUwkQVAkRVQkRVQkRVgkRVwkRWQoR",
		"WgoRWgkRWwkRWwkRWwkRWwkRWwkQWwgPWwgPWwgPXQgPXggPXwcNYAYOXwYPXwYQXgYQXQYRXQgSXAYRXAUPWgUPWQUPWAQOVgQOVQQOUwQOUgQOUQQOTwQOTgQOTQQOSwQOSAQORgQOQwQNQAQLPwUKPQQJOgQJ",
		"OAQINgMINgQJNwUJOQQLPwcORAoPSAoSRwoTRAoTYRIdPAUPMwUMMwkNMwkNMgkNMggNMgkNMAgMLwgMLggMLAgMKQgLJwgLFgIGGQMGGwMGHwMHIgMJJQMLKAMLKwMLLQYMMAkNMwkNNgkOOQkMQgkPVA0VTQ4T",
		"UQ4WUg4WTw4USQwSQwgQPwYNPQUNPAUNPgULPgUJQAUKQgQJRQQJTQUKTwYMUAYMUQYNUwYOVAcOUwYNTQUMSgULSgUKSgUKSwUKSwULSwULTAYMTQYNTgYNTgcNTggOTwgPUAgPUAgPUAgPUAgPUAkPUAkPUAkQ",
		"UAkQUQkQUQkQUQkQUgkQUwkQVAkQVgkQVwkQWAkQWAkQWQkQWQkQWQkQWAkQWAgPWAcOVwgOWAcOWQcOWgcOWgYMWwYMWwYMXAUNXAYPXAgRWwgSWwcRWQUPWAUPVwUPVgUOVAUOUgUOUAUOTwQOTQQOTAQNSgUO",
		"SQUNRwUMRQULQgQKQAUJPgUKOwUKOAQJNQQINAQINgUJNwQKPAcNQQoPRQoRRgoSPgkNXRIaRAkTLwMLMQQNLwUMLwgNMAkNMAgNMAgMLwgMLggMLQgMKwgLKQgLKAgLFwIGGgMGHQMHIAMJIwMLJgMLKQQLLAcM",
		"LwkNMAgMMwgMNgkNOAkOOwkMRgoRUg4VTA4TUA4WUA4WTA0TRgcRQAUQPAYNOwULOgUJOwUJOwUKPQQJRgULSgULSgULTAYLTgYMTwcNUAcNUQcMSwULRgUKRgULRwULRwULSAYMSAYMSQYMSgYMSwcNSwcNTAcO",
		"TQcOTQgOTggOTggPTQgPTQgPTQgPTQgPTQgPTggPTggPTwgQUAkQUQkPUgkQUwkQVAkQVQgQVgkQVgkPVgkQVggPVggPVQgPVAgPVAcOVAcNVAcNVAcNVQcNVQYMVgYMVwULVwYMVwgOVwgOVwgOVQYMVAUKUgUK",
		"UQUKTwUKTQUKTAUKSQUKSAUKRgQKRQUKQwUKQgUKQAUKPwUKPgYLOgUKNwUJNQUJNQUJNQUJNwQKOgYNPwoPQwoRRQoSOwgNVREWTAwUKwMHLwQMLAQMLAQMLQQMLgYMLgkMLQkMLQgMLAgLKwgLKggLKQgLKAcL",
		"GAIGGgIIHgMKIQMKJAMKJwQLKggMLQkMLwcMNw4SNwwQNQgMNwkNOQkOOwkMSAoSTw4USg4TTg0WTAoUSAoTQwcSPQUNOQUJNwUJNwUJNwUJOQQJQwcMRwcNRwcNSAcNSggOSggOSwgOTAgOSAYMQgYLQgYMQwYM",
		"RAYMRQYMRgcMRwcNSAcNSAgOSQgNSgcNSwcNSwcNSwcOSwgOSwgOSwgOSwgOSwgPSwgPTAgPTAgPTAgPTQgPTggPTwgPUAgPUggPUwgPUwgPUwgPVAgPVAgPUwgPUwkQUwoRUAcOUQcOUAcNUAcNUAYNUAYNUAYN",
		"UQYMUgYNUgkPUgkPUgkPUQkPUAYMTgYMTAYMSwYLSAYLRgYLRAYLQwYLQQYLQAULPwYLPQYLPQYLPAcMOAYKNwYKNQYKNQUKNQYKNgULOgYNPgoOQgoRRAoSOggOTg8UUQ4XKgMHLAQJKQQIKgQKKgQMKgMMKgML",
		"KgULKggMKggMKQgMKQgLKQgLKAcLJwcLGQIIHAIKHgIKIQMKJAYLJwgMKggMLggMMAgLNQsPNQoPNQgNNgkNNgkOOQkNOgkMRwsTSwwTRwoTSwoVSgoURQoQQAcNOgUMNgYKNQUKNAUKNQQJPQULRAcNRQcORQcN",
		"RQcNRgcNRwgOSAcNQgYLPgYLQAYLQAYLQQYMQwcMRAcNRQgNRggNRwcNSAgNSQgOSAgOSAgNSQcNSAcNSAcNSAcOSAgOSAcOSAgOSQkPSQgOSggOSwgOSwgOTQgOTggPTwgOUAgOUQgOUQgOUggOUggOUQgOUAgO",
		"TwcOTgcOTQcOTAcNTAcNTAYNTAYMTAYMTQYMTgYMTgkPTgkPTgkPTQkPTAgOSgYLSAYLRgYLRAYLQgYLQAYLPgYLPQUKOwUKOgUKOwcMOAYLNgYKNQYKNAYKNAYKNAYKNgYLOgcOPgsQQgoRQwoSOggOSQ4TVhAZ",
		"KgMIKQQJJwQJJwQIJwQIJwQJJwQLJwQLJwMLJwQLJwcLJwgLJwgLJggLJgcLJgcKHwEJIAEJHwMJIgcLJggLKAgLKwgLLggMMAgNMQgOMggPNAkNNQkNNQkNNQkONgoNNwcMRQYRRwoTRQoTSAoTRwoRQwoPPgcN",
		"OAULNQYKMwYKMgUKNwULPwgNQQgORAgQQgcOQwgORAgOQwcNPAYLOwYMPQcMPgcMQAcMQQcMQwcNRAcNRQcNRgcNRwcNRwcNRwgNRwgNRggNRggORQgNRQcNRQcORgcNRggORggORwgORwcNSAgOSQgOSggOSwgO",
		"TQgOTgcOTggOTwgNUAgOUAgQTwcOTgcNTQcOTAcNSwcNSggOSQgNSQgNSQcNSQcNSgcNSgcNSwkPSwoQSwkPSgkPSQkPRwcNRQYLQwYLQgYLPwYLPgYLPAYLOQUKOAYLOAYLNQYLNQYLMwYLMgYLMgYLMwcKNgYM",
		"OggOPgsPQQsSQwsTOgkPRg0SVxEZKwQJJwQIJgQJJAQIJAQIJAQIJAMHJAQIJAMKJAMLJAMLIwMKIwYLIwgLJAcLJAcLJQcKKgQLKgYLJgcKJAcKJwgLKQgLLAgMLggOMAgPMQgQMgkNMggMMgkNMgkNMgkNMgcN",
		"MgQMNAQMQgYRRAoPQgoPRQoRRAoRQQoPPAcONwUMNAUKMgYKMwYLOQcMPggOPwgOQgkQQwkPQAgOPAYLOQYLOgcMPAcMPQcMPwcMQAcMQgcMQwcMRAcNRQcORQcNRQcNRQcNRAcNRAgNRAgNRAgNQwgNQwgNQwgO",
		"RAgORAgORAgORQcNRQcNRgcOSAcNSQcOSgcOSwcNTAcOTQcNTQgPTQsSTQgPTAcNSwgOSggOSQgNSAgNSAgNSAcNRwgNRwgNRwgNSAcNSAkPSQoRSAoQSAoQRwoQRgoPRAcMQgcMQQcMPwcMPAYLOQYLOgcMNgYL",
		"NQYLNAYLMwcLMgcLMgcLMwcLNgYMOggPPgsQQQsSQwsTOgkQRQ4SWBIbLAQKJgQIJQQJIwQIIgQIIQQIIQMIIQQHIQMHIQMHIQMJIQMKIQMKIAIKIAQKIQcLIgcKIwcKLQgMMAoNLgkMJwcKJwcLKQgNKwgOLQgP",
		"LggPLwgNMAgMMAgMMAgNLwkNLgYMLgQMLgQNMAQMMQQKPgYOQQoOPwoPQwoRQwoRQAoPPAgOOAUMNAYLMwcLMgYLNgYLOgcMOwcMOwcMOwcMNgYLNwYLOQYLOwYLPAcMPgcMPwcMQAcMQgcMQwcOQwcORAcMRAcM",
		"RAcNQwcNQwcNQgcNQgcNQQgNQQgNQggNQggOQggOQggOQggNQwgORAgORQgNRwgOSAgOSQgOSggOTAgNTAkQTAsRTAoRSwgOSggNSAcNSAgNRwcNRgcNRQcNRQcNRQcNRgcNRgcMRwgNRwoQRwoPRwoPRwoPRQoP",
		"RAgOQgYLQAYLPgYLPAYLOwcMOAYLNQYLNAYLMgUKMgYKMgcLNAYLNwYNOwgPPwsQQgsSQwsTOgkPRg4TWBIbLQULJgUJJQUJIgQIIQQIIAQIHwMIHwQHHgMHHgMHHQMGHQMGHQMHHgMJHQMKHgIKHwMKIAYKIQgJ",
		"LwgMMQkNMQkMKQcLJwcMKQgOKwgOLAgPLQgOLQgMLQgMLggMLgkMLQYMLAMMKwQMKwQLKwQJLAQILgQJPAYOQAkOPQoPQQoRQgoRQAoPPQoPOAcONQYLMwcLMgYLMgYLMwYLMwcLNAYLNgcLOAcMOAYLOgYLOwYL",
		"PQYMPwcMQAcMQQcOQQcOQgcOQwcMQgcMQgcMQQcMQQcNQAcNQAcNQAcNQAcNQQgNQQgOQQgOQQgNQQcNQgcNQwcNRAcNRQcNRwcNSAcNSAcNSgcNSwkQSwoRSwsRSggPSAcNRwcNRwcNRQcNRAcNRAcNRAcMRAcM",
		"RAcMRAcMRQcMRgkPRgoPRgkPRgkPRAkOQwkPQQcMPwYLQAcMPAYLOgYLNgYLNAYLMwYKMgUKMwYKNQYLOAYNPAkPQAsQQgsSQgsTOQkPSA8UVhIaLAULJgUJJQUKIgUJIQQJHwQIHgMIHQQHHAMHGwMHGwMHGgMH",
		"GgMGGgMGGgMGGgIIHAMKHQIJHQIJHgUJMQgMMgkNMAgNKAcMKAgNKAkNKQgOKgcNKggLKggMKggMKggMKgULKQMLKQQMKQQLKAQIJwQIKAQJKQQIKwQJOQYOPwkPOwoOQAoRQgsSQQsRPQoPOgcONgYMNAcLMgcL",
		"MgcLMgcLMwYKNAYLNQYLOQcMOgYLOwYLPAYLPgYLPwYNPwcPQAcPQAcOQQcMQAcMQAcMQAcMPwcMPwcMPwcMPgcMPwcNPwgOPwcNQAgOQAcNQAcNQAcNQQcNQgcNRAcNRQcNRwcNRwcNSAcNSQoQSgoQSQoQSAkP",
		"RwcNRgcNRQcNRAcMQwcMQgcMQgcMQgcMQgcMQwcMQwcMRAgORAoPRQkORAkORAkPQgkPQgkQQAcLPgYLOwYLOAYLNgYKNAUKNAYKNAYKNQULOQYNPQoPQAsRQgsTQQsTOAkOTRAVVBEZKgUKJgUJJQUKIgUJIQUJ",
		"IAUJHgUJHQQIGwMHGgMHGQMHGQMHGAMGGAMGFwMGGAIGGAIFGQIHGgIJGwIJHQIILggMLggOKQgNJggMKAkNKAgNJwcMKAcLKAgLJwgLJwgLJwULJwMLJwQLJgQKJQMIJQQIJQQIJQQIJgQIKAQIKQQJNgUNQAkQ",
		"OwsPPwsSQgsTQQsSPgsQOwgONwYNNAYLMwcLMgYKMgUKMwYLNAYLNQYLOAYLPAcMOwYLPgYMPQYOPwYOQAYPPwYOPwcMPwcMPwcMPgcMPQcMPQcMPQcMPAcMPQcNPQgNPQcNPggNPgcNPgcMPwcNQAcMQAcMQgcN",
		"RAcNRQcNRgcMRwcNSAoQSAoQSAoQSAoQRgcNRAcMRAcMQwcMQQcMQAcMQAcMQAcMQAcMQQcMQQYLQgcMQwkPRAkPRAkPRAoQRAoQQAkPPwgNPAYKOgYLOAYKNgUKNQYKNgUKNwUMOwcNPgoOQQsRQwsTQAsSOQoO",
		"UxIXTg8XJwQJJgUJJQUKIgUJIQUJHwUJHgQJHQUIHAQIGgQIGQMHFwMGFwMGFgMGFQMGFQIGFgIGFgIGFwIFGAIGGQIIGgIIJgcMJgcMJggMJggMJwgNJwcMJgcLJQcLJQgLJAgLJAQKJAMKJAMLIwMJIwMHIgQH",
		"IgMIIgMIIgQIIwQIJAQIJgQIKAQIMwYNQAoRPAsPPQsRQgsTQgsSQAsQPAoPOQcONgYMNAUKMwYKMwYKNAYKNQYKNwYLOQYKOwYLPAYNPgcPPgYOPgYOPgYNPgYLPQYMPQcMPAYMPAcMOwcMOwcMOwcMOwcNPAcN",
		"PAcNPAcNPAcNPAcMPQcMPgcMPwcMQAcMQgcMRAcMRAcMRQcMRwoPRwoPRwoPRgoQRQgORAcMQwcMQQcMQAcMPwcMPgYMPgYMPwYLPwYLPwYLPwYLQgkPQgkQRQoQQgoPQQoQPwkPPgkOPAYLOgYKOgYKOQUKOQUL",
		"OwYNPggOQAoPQgoRQwoSPAoRPAsPVxMaRg0UJQQIJwUJJAUKIgUJIQUJHwUJHgQJHQUIHAQIGgQIGQQIFwQHFgMHFQIGFAMGEwIGEwIGFAIGFAIFFQIGFgIFFgIGFwIHJQcMJgcMJggMJggMJgcMJQcKJAcKIwgL",
		"IgcLIQMKIQIKIQMKIAMJIAMHIAMHHwMHHwQHIAMHIAQIIAQIIQQIIwQJJgUKJwUJMAUMPwkRPgsQPAsQQQsSQgsTQQsRPgsQOwgOOAUMNQULNQYKNQYKNQUKNgYKOAYKOQYMOgYNPQYOPAYOPwcPPQYNPAYLOwYL",
		"OwYLOgYLOgYLOgcMOQYLOgcMOggNOwcNOwcNOwgNOwcNOwcMPAcMPAcMPgcMPwcMQAcMQgcMQwcMRAcMRQkPRQoPRgkPRQoPRAkOQwYMQQcMQAYMPwYMPQYLPAYLPAYLPQYLPQYLPwcMQAYLQAgOQQkPQAkPQAoQ",
		"QAoQPwkPPgkOPQcNPAYKPQUKPQUMPwcNQQkOQgoQRAoSQgoSOQgORA0SWRMbOwkQJAQIJwUKJAUJIQUJIAUJHwUJHgQJHQUIHAQIGgQIGQQIGAQHFgQHFQQHFAMGEgIGEgIGEgMGEwIFEgIFEwIFFAIFFAIFFQIF",
		"JAcLJQcMJQcMJAcMJAcJIwcJIgcKIAcKHwMKHgIKHgMKHgMIHQMGHQMHHAMHHQMHHQMHHgQHHgQHHwMIIAQIIQUJIgUJJQUKJwUJKwULPAgQQQsROwsPPgsRQgsTQgsSQAoPPQkOOwcNOAUMNwULNgYKNwYKNwYK",
		"OQYNOgYNOgYNOwYNOwYOOwYMPAcMOwYLOwYLOQYLOAYLNwYLNwYLOAcMOAcMOQcMOQcMOQgNOQcMOgcMOgYMOwcMPAcMPgcMPwcMQAcMQgYMQwcMRAoPRAoPRAkPRAoPQwkOQQcLPwYLPwYLPQYLOwYLOwYLPAcM",
		"OwYLPQcMPAYLPQYLPQYLPgkPPwkPQAoQQAoPQAoPQAkOQAgOQAYNQgYNRAkORQoPRQoRRQoSQAkQOgkNTxAVVBAZMAYMJAQIJgUKIwUJIQUJIAUJHwUJHgQJHQUIGwQIGgQIGQQIFwQHFgQHFQQHFAQHEgMHEgMG",
		"EgIFEQIFEQIFEQIFEQIFEgIFEwIFEwIFJAcLJAcMIwcLIwcJIgcJIQcKHwYJHgIJHQIKGwMKGgIHGgMGGgMGGgMGGgMHGgMHGgMHGwMHHAMHHgQIHwUJIAUJIQUJIgUJJAUKJgUJKAUJNQYOQgoRPgsPPAsQQQoS",
		"QgoSQgoRQAoPPggOPQYNOgUMOgUKOQYLOgYNOQUNOQYNOQYNOQYNOQYLOAYKOAYLNwYLOAcMNwYLNwcMNgYLNwcMNwcMNwcMNwcMNwcMNwcMNwYLOAYLOQYLOgYLOwYLPQYLPwYLPwYLQQcMQgkOQwkOQwkOQwkP",
		"QgkPQAcMPwYLPwcMPAYLPQcMOgYLOwcLOQYLOQYLOgYKOwYKOwYKPQgNPgkOQAkPQQoPQgkPQwkQRQkSRgoRSAoOSQoQSQoSRgoRPQgOQwwQWRIZRwwUJwMIJgQIJQUKIgUJIQUJIAUJHwUJHgQIHQUIGwQIGgQI",
		"GQQIFwQIFgQHFQQHFAQHEgMHEgMGEgMHEQMGEQIGEAIFEAIFEAIFEQIFEQIFEQIFIwcLIgYLIgYJIAYJIAcKHgYJHQIIHAIJGwIJGQIHGAIFFwIGFwMGFwMGFwMGGAMHGAMHGQMHGwQIHAUIHQUIHgQJHwUJIQUJ",
		"IgUJIwUJJgUKJwUJLgULPggQQgsRPAoOPQoQQgoRRAoRQwoQQgoPQQgNPwYNPQUPPAUOOwYNOgYNOQYNOAUMNwYKNgYKNQYKNQYKNAYLNAYKNwgNNwkNNgcMNgcMOAgNNgcMNwgNNgcMNwYLNwYLOAYLOQYLOgYL",
		"PAYLPgYLPwYLPwcMQgkQQgkPQwoQQgkQQgoQQAgOPwYLPQYLOwYLOQYLOAYLNgYKNgYKNwYKOAYKOgYKOwYKPAcMPwkOQQkPRAkRRwoSSQwSSw4TTA0TTAsTSwoSQwkPQQoOUhAVVxEZNwcNJQMHJwQJJAQJIgUJ",
		"IQUJIAUJHgUJHgQIHAUIGwQIGgQIGQQIFwQIFgQHFQQHFAQHEgMHEgMGEgMHEQMGEQMGEQMGEAMGDwIFDwIFEAIFEAIFEAIFIQYKIAYJIAYJHgYJHQUJHAIIGwIIGQIJGAIHFwIFFgIGFQIGFQIGFQIGFQMGFgMG",
		"FwMGGAQHGQQIGwQIHAQIHQUIHgQJHwUJIAUJIQUJIwUJJQUKJgUJKAUKNQYOQgkQQQoPPQoOQAoQRAoSRgoRRgoQRQoQQwkRQQYRPwUQPQUOOwUNOQYLNwYKNgYKNQYKNAUKMwYKMwYKMwYLMwcLMwcLNAcLNAcM",
		"NQcMNQcMNQcMNgYLNgcLNgYLOAcLOQYLPAcMPAYLPwcLPgYMQQoQQAkPQQkPQAkPQAkPPggOPAYKOwYLOQYLOAYKNgYKNQYKNQYKNgYKNwYKOgYKPAUKPgULQggQRgoSSQwSTA4TTg4UTw4VTw0WSQwUQwkOTw0S",
		"XREZSQsTLAMIJwMHJwQJIwQIIQQIIAQIHwUJHgQIHQUIHAQIGwQIGgQIGAQIFwQIFgQHFQQHFAQHEgMHEgMHEgMHEQMGEQMHEQMGEAMGDwMGDwMGDwIFDwIFDwIFDwIFIAYJHgYJHQYJHAQJGwIIGgIIGQIIFwIG",
		"FgIFFQIGFAIFFAIGEwIGEwIGEwIGFAMGFQMHFwQIGAQIGQQIGgQIGwQIHQUIHgQJHwUJIAUJIQUJIgUJJAUJJgUJJgQILAQKPAcPRQoRQgoPPwoOQwoQRwoSSAoUSAoTRwoSRQkRQgcRPwYQPAUNOQULNwUKNQYK",
		"NAYKMwYKMgUKMgYKMgcLMgcLMgcLMgcLMwcLMwcLMwcLMwYLMwYKNAYLNQYLNgYLOAYLOgYLOwYKPQYLPgkOPwkOPwkOPwkOPgkOPQgOOwYLOgYKOQYKNwUKNgYKNQYKNgYKNwUKOQULPQUMQAYNQwcNRwsQSw0T",
		"Tg4UUA4WUA4WTA0URw0STxAWXhMaVg4WOAULKwMHKwQJJwQJJAQIIgQIIAQIHwQIHgQIHQUIHAQIGgQIGQQIGAQHFwQIFgQHFQQHEwQHEgMHEgMGEgMHEQMHEQMGEQMGEAMGDwMGDwMGDwMGDwMGDgIFDgIFDgIF",
		"HQYJHAYJGwQIGgIIGQIIGAIIFgIGFQIFFAIFEwIFEgIFEwIGEgMGEgIFEgIGEwMGFAQHFQQHFgQHFwQHGQQIGgQIGwQIHAUIHQUIHgQJHwUJIAUJIQUJIgUJJAQIJgQIKAQIMQQLQQcQSAoRRQoPQgoQRQoTSAoU",
		"SgoUSQoTRwoTRQoRQQkOPwcNOwYNOAUMNgULNAULMwUKMwYKMgcLMgcLMgcLMgcLMgcLMgcLMgcLMgYLMgYKMwYLNAYLNQYLNgYLOQYLOwYKOwYLPQkOPgkOPgkOPggOPgkOPQkOOwYLOwYKOgYKOQYKOAUKOAUL",
		"OgUMPAUNPgcNQQgNRQoOSAoPSwsSTg0VTg4VSw0USA0SURAWXxQcWxIbQQsRMAQILwQILQQJKAQIJgQIIwQIIQQIHwQIHgMHHQQIGwQIGgQIGQQIGAQHFwQHFgQHFAQHEwMHEgMHEgMHEQMHEQMHEQMGEQMGEAMG",
		"DwMGDwMGDwMGDwMGDgMGDgMFDgMFDQIFGwYIGgQIGQIIGAIIFwIHFgIFFAIFEwIFEwIFEgIFEQIFEQIGEQIFEgIFEgMGEgMHEwMHFAQHFQQHFgQHFwQHGAQIGQQIGwQIHAQIHQUIHgQIHwQJIAUJIQQIIQQIJAQI",
		"JgQJKAQIKwQINQULQwgQTAoUSAsTRAoSRAkSRwoUSQoVSAoTRgoQQwoPQQoOPgkOPAcNOQYNOAYNNwYNNQYMNQYLNAYLMwYLMwYLMwcLMgcLMgYKMgYKMwYKNAYKNQYKNgYKOQYKOwYKOwYLPQkOPwkNPwkOPwgO",
		"QAgOPwgOPgYNPQULPQUMPAUMPQYNPgcNQAgOQQoOQwsPSQ0TSAoRSwsSSQkRRgsSSA0SUxEXYBQcXBIbRgwSNQgMMggLMgcMLgQIKgQIKAQIJQQIIwQIIAMHHgQHHAMHGwMHGgQIGAQIFwQIFgQHFQQHFAQHEwMH",
		"EgMHEgMHEgMHEQMGEQMGEAMGEAMGDwMGDwMGDwMGDwMGDgMGDgMFDgMFDQMFDQMFGQMIGAIIFwIIFgIHFAIFFAIFEgIFEgIFEQIFEQIFEAIFEAIFEQIFEQMGEQMGEgMGEgMHEgMHFAQHFQQHFgQHFwQHGAQIGQQI",
		"GgQIGwQIHAQIHQUIHgQIHwQIIAQIIgQIJAQIJgQIKQQJLAQILgQKNwUNRAcRTAoUSwsTRQoSQgkSQwkRRQoRRQoSRAoRQwoRQQoPPwoPPgoPPAoPOwkOOggOOQcOOAcONwYNNwYNNgYNNQULNQULNgULNgULNwUL",
		"OQULOwULPQULPgUMQAgQQggQQwgQRAkRRAgRRAkRRAkQSAgOTwoQTgwRSQsQQwoPQwoRRQoRRgoSRQoSQgkPQgkOSAoPVBAWXhMbVxEZRAsRNggLNQgMNQkOMgkNLwgMLAUJKwMIKAQIJQMHIgMHHwMHHQMHGwMH",
		"GQMHGAMHFwQHFgQHFQQHFAMHEwMHEgMHEgMHEQMGEQMGEQMGEQMGEAMGDwMGDwMGDwMGDwMGDgMGDgMFDgMFDQMFDQMFDAMFFwEHFgIIFQIHEwIFEwIFEgIFEQIFEAIFEAIFDwIFDwIFDwIFEAMGEQMGEQMGEQMG",
		"EgMHEgMHEgMHEwMHFAQHFQQHFgQHFwQHGAQIGQQIGwQIHAQIHQQIHgMHHwQIIQQIIwQIJQQIJwQIKQQJLAQMLgQLLwMLNAQMPwYQSgkTTAsUSAsQQQoOPwoPPwkPQQoRQgoRQgoSQgsSQQsSQAsRQAsQPwsQPgsP",
		"PQoPPQoPPAkPOwgOOwcNOwcNPAcNPgcNPwcNQQcNQwcNRAgORgsSSAsSSQwSSg0TSg0SSw0SVQ8VZBAXahEZaREZYxAZUgwUQwkRPgkPPQkOQgoPTA0TVg8WWA8XSwsTOwkOMwgLNAkMNgkNNAkOMwkNMQkNLggN",
		"LAcLKgQIJwMHJAQHIQQHHgMHHAMHGgMHGAMHFwMGFgMHFAQHEwQHEgMHEgMHEgMHEQMHEQMGEQMGEAMGDwMGDwMGDwMGDwMGDwMGDgMGDgMFDgMFDQMFDQMFDAMFDAMFFQIHFAIGEwIEEgIEEQIFEAIFDwIFEAIF",
		"DwIFDwIFDwIFDwMGDwMGEAMGEQMGEQMGEQMGEQMGEgMHEgMGEwMHFAQHFQQHFgQHFwQHGAQIGQQIGgQIGwMHHAMHHgQHIAMHIgQIJAQIJgQIKAQKKgQLKwQLLgQNLwQMLgQLMAQLNwUNQQcPSAoSSAoRRQsQQAoP",
		"PAoOOwoPPQoRPwoSQAsSQgsTQgsTQgsSQgsSQQsSQQsRQQoRQAoQQQoQQgoPQwoPRAoPRgoPSAoQSgoQSw0TTQ0UTg4VTw4VTg4VVA4WaBMcbhIbbBAZaBAYZhAYXxAXTA0SSw0TUg8WUw8XSgsUPAcOMQMJLgMH",
		"MQcLMwkNMwkOMwkNMwkNMgkNMAkNLggNLAgMKQUJJwMHJAMHIQMHHgMHGwMGGQMGFwMGFQIGFAMGEwMHEgMHEgMGEgQHEQMGEQMGEQMGEAMGDwMGDwMGDwMGDwMGDwMGDgMGDgMFDgMFDQMFDQMFDAMFDAMFDAMF",
		"EwEGEgIEEQIEEAIEEAIEDgIFDgIFDgIFDgIFDgIFDwMGDwMGDwMGDwMGEAMGEQMGEQMGEQMGEQMGEgMHEgMHEgMHEwMHFAMHFQQHFgQHFwQHGAMHGQMHGwMHHQMHHwMHIQQHIwMHJQQIKAQLKQQLKgQMKwQMKwQM",
		"LAQLLQQMKwQJKwMILAMIOAoRPQgPQwkSSAsTRwwSRAwSQQwQPQsPPAsPPAoPPAoQPQoRPgoRPwoSQAoRQAoRQQoRQwoRRAoRRQoRRwoRSAoRSQoRSg0USwwUSw0USg0USA0TVw8WahQbaxIabhMZcRQcdBYedhYf",
		"YREaRQoSOAcNLAQJKAMHKgMHLQQJLgQILgUKLwgMMAkNMQkNMQkNMAkNMAgMLgkMLAgMKQcLJgMHJAMHIAMHHQMGGgMGGAMGFgMGFAMGEgIGEgMGEgQHEQMGEQMGEQMGEQMGEAMGDwMGDwMGDwMGDwMGDgMGDgMF",
		"DgMFDgMFDQMFDQMFDAMFDAMFDAMFDAMEEQIEEAEEDwIEDgIEDgIEDQIEDQIFDQIFDgIFDgMFDgMGDwMGDwMGDwMGDwMGDwMGEQMGEQMGEQMGEQQHEQMHEQMGEgMHEwMHFAQHFQQHFgQHFwMGGAMGGQMHGwMHHgMH",
		"IAMHIgMHJAQJJwMLKAQLKQQMKgQMKgQLKgQLKQQLKAQIKAQIKAQIKwgMJgQIJwMILAQKMwYNOwgQQgoSRgwTSAwUSA0TRw0SRQ0SQwwRQQwQQAsQPgoPPgoOPgoOPwoOQQoOQwoORQoOSAoPSg4TTQ4UURAWUxAX",
		"VhEYaBUceRchdxYgcxMdbBEbYw8YWw0VQQgNJwMHJgMIKAQIKAQJKAQIKQQIKgQIKwQILQcLLggMLwkNMAkMMAkMLwgMLQgMKwgMKAgLJgUJIwMGIAMGHQMGGgMGFwMGFQIGEwIGEgIFEQIGEQMGEQMGEQMGEQMG",
		"EAMGDwMGDwMGDwMGDwMGDgMGDgMFDgMFDgMFDQMFDQMFDAMFDAMFDAMFDAMFCwMEDwEEDgIEDQIEDQIEDQIEDAIEDQIEDQIFDQMFDgMFDgMFDgMGDwMGDwMGDwMGDwMGDwMGEAMGEQMGEQMGEQMGEQMGEQMGEgMH",
		"EgMHEwMHFAMHFQMGFgMGGAMGGgMGHAMHHwMHIQMHJAMKJgMKJwQLKAMLKAQMKQQLKAQLJwQKJgQIJgQIJQQIJAMHJQQIJQQIJQQIJAUJJQQJJgQJKQUKLQUMMwcOOQgPPgkRQwoTRgsUSAwUSQwUSgwUTAwUTw0V",
		"UQ0VUg0VVA0VVQ0VVRAYVA8YUg8XTw4WSQwUTw0UXxAYXQ8XWAsSVQsSVAwTUgwSOgcMJgQIJQQIJAQIJQQIJQQIJwQIKAQIKgMHKwYKLAgMLggMLggMLggMLQgMLAgMKggMJwgMJQcLIwMHIAIGHAIGGQIGFwIG",
		"FAIFEwIFEgMGEQIFEQMGEQMHEAMGDwMGDwMGDwMGDwMGDwMGDgMGDgMFDgMFDgMFDQMFDQMFDAMFDAMFDAMFDAMFDAMFCwMF",
	}) },
	hole = { width = 234, height = 320, format = "alphaRle", data = table.concat({
		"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",
		"Cx4JXw4Nfw4IAhAECg0ODAYC8CADBxoIAzADBxoGAiAREgHwUAcPBguPBQMeDw4BAAMOHd8DEBowAg4vDA0PBfDwwAgEBR8OAXAEAxAIHw4MCAcDASAGLw4KBw7/LwsGARAFCw4PDAcCIAHgAgcFAUABAwkKCAYB",
		"EBEiAfAAEQsPBw6PDQMJDh0EAAEFHd8NAwYNATALXwfw8MAEDwQLDw0JgAUQAQ5vDgsJAwlPCgQIDv8vDgsGAhAECg4PCwYC8GAEAjADBwgEATABAwIB4AEEDhyvGwkNBQkRBAb/Dw0CMAhfCfDw0AMGAg4fBHAU",
		"EAcODf8PDgcN/28LBSAFCg0OCgXwQAYKBwNAAgFQAQAxsAgPCA2vDAgOCQwLBAAHAgv/DgYBEARfCfDwsAEwCA4PDQFwBQEQCggABAUGCw0O//9vDQcCIAUKHQgDgAIDgAYbBQKQBgkDAgABAAECYAECHQu/BwEL",
		"DAoNDAEGBwL/Dw4GEg1PCfDwsAECMA0fCHASIAIBUAEEBwoNzw6fCQy/CgYBIAUIGwgCUAMLB5AEBwwKBgFgAQYJDAoHAwEyMAIFDwUJDQ6fCgAGDwoGDwoACgAJTwwKnwsHDk8J8PDwEAQOCA8CcAQC4AEDBwkO",
		"/wsfDAkDDk8OLw4vCwYBEAUHBgcaBgFAAkABUAEFDA0KBHABBQkaBAEAEgEFCAUNDAABAw6vBQcdFw8DCQMCDg8OHwwCCP8K8PDwIAsNBw1wAQPwMAEDCw8JDK8KBg8GDAQGPw0GDh8JAg8IAQIhAgMHCQgGBwoJ",
		"BIADCgVgAwgMDQgCgAIFAzACBggdCAMKHJ8OGQcPBQYZBQAKDwkGDwwOFt8K8PDwAwUAAQ8cB3ABAvBgDAkBHp8HCQ4GCwINPw4/AxhAAgEAAwgKCQYIDQsFcAMZAnAECg0MBwQgAQSQAgUGCAwezw4DHgUKDgQA",
		"BQ8NAAsMBA8FB78M8PDwAAECAAQPGwJwAvBwAw8CBa8OBQwGCQQGC38MAQVgARACBgkMDR8KA3AEA5ABBwwPDgkEAQOQBAgJBwYDBQcKDq8FAh8ODwUAAx8SDwQHDwIIHx1vDgfw8PAgCQ8XgAHwgAoMAAyfDgkE",
		"DQQLAAQLDw4PDj8GEYARAAMHDR8OCQLwQAIIDg8NCAQBQAUEIAEGCAoHBQIBBAoNfw0GCgwfBAABDA8FAAsOAAsNAAkPDQQLXw4PBvDwoAMEMAENDwYH8PAgAg8FBF8KDh8OBgQYBwUBAwoLHw0vDhIBkBECAQUK",
		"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",
	}) },
}

local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

local function decodeBase64(text)
	local lookup = {}
	for i = 1, #ALPHABET do
		lookup[string.byte(ALPHABET, i)] = i - 1
	end
	local out, count, accumulator, bits = {}, 0, 0, 0
	for i = 1, #text do
		local value = lookup[string.byte(text, i)]
		if value then
			accumulator = accumulator * 64 + value
			bits = bits + 6
			if bits >= 8 then
				bits = bits - 8
				local divisor = 2 ^ bits
				count = count + 1
				out[count] = math.floor(accumulator / divisor)
				accumulator = accumulator % divisor
			end
		end
	end
	return out
end

-- RGBA buffer, genislik, yukseklik dondurur
function Images.build(name)
	local info = DATA[name]
	assert(info, "bilinmeyen gorsel")
	local width, height = info.width, info.height
	local bytes = decodeBase64(info.data)
	local pixels = buffer.create(width * height * 4)
	local function put(index, r, g, b, a)
		local offset = index * 4
		buffer.writeu8(pixels, offset, r)
		buffer.writeu8(pixels, offset + 1, g)
		buffer.writeu8(pixels, offset + 2, b)
		buffer.writeu8(pixels, offset + 3, a)
	end
	if info.format == "rgbCircle" then
		local radius = width / 2
		for y = 0, height - 1 do
			for x = 0, width - 1 do
				local index = y * width + x
				local dx, dy = x + 0.5 - radius, y + 0.5 - radius
				local edge = math.clamp(radius - math.sqrt(dx * dx + dy * dy), 0, 1)
				put(index, bytes[index * 3 + 1], bytes[index * 3 + 2], bytes[index * 3 + 3], math.floor(edge * 255))
			end
		end
	else
		local index = 0
		for _, packed in ipairs(bytes) do
			local run = math.floor(packed / 16) + 1
			local alpha = (packed % 16) * 17
			for _ = 1, run do
				put(index, 255, 255, 255, alpha)
				index = index + 1
			end
		end
		assert(index == width * height, "gorsel verisi bozuk")
	end
	return pixels, width, height
end

return Images
]======], client)

local old = ServerScriptService:FindFirstChild("XAdminServer")
if old then
	old:Destroy()
end
server.Parent = ServerScriptService
print("[XAdmin] Kuruldu. Şimdi Play'e bas.")
