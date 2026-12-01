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
