local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")

local lp = Players.LocalPlayer
local GENV = getgenv()

local CONFIG_FILE = "LirocHub_MVS.json"

local DEFAULTS = {
	MVSSuiteEnabled = true,
	MVSSilentAim = true,
	MVSSilentCone = 150,
	MVSSilentMode = "closest",
	MVSNoSpread = true,
	MVSWallBang = true,
	MVSWallBangKey = "F",
	MVSWallBangRange = 300,
	MVSWallBangGun = 2.6,
	MVSWallBangKnife = 0.95,
	MVSThrowRadius = 60,
	MVSAutoShootCooldown = 0.35,
	MVSHighlight = true,
	MVSHighlightRole = true,
	MVSSilentPart = "CharacterCenter",
	VulnGunAura = false,
	VulnKnifeAura = false,
	VulnVisualType = "Combo",
	VulnVisualTargetMode = "NearestEnemy",
	VulnVisualTargetName = "",
	VulnVisualDuration = 10,
	VulnVisualNonStop = false,
	VulnGriefEveryone = false,
	VulnNeonKnives = true,
	VulnFakeDuel = false,
	VulnStressFX = false,
	VulnStressPreset = "max",
	VulnStressKnifeInterval = 0.012,
	VulnStressTracerInterval = 0.006,
	VulnSelfBurst = false,
	VulnSelfKnifeBurst = 60,
	VulnSelfKnifeInterval = 0.2,
	VulnSelfTracerInterval = 0.02,
}

local function loadConfig()
	local cfg = {}
	for k, v in pairs(DEFAULTS) do cfg[k] = v end
	local ok, data = pcall(function()
		if isfile and not isfile(CONFIG_FILE) then return nil end
		local raw = readfile(CONFIG_FILE)
		if not raw or raw == "" then return nil end
		return HttpService:JSONDecode(raw)
	end)
	if ok and type(data) == "table" then
		for k, v in pairs(data) do
			if DEFAULTS[k] ~= nil and type(v) == type(DEFAULTS[k]) then
				cfg[k] = v
			end
		end
	end
	return cfg
end

local function saveConfig()
	local out = {}
	for k in pairs(DEFAULTS) do
		local v = GENV[k]
		if type(v) == type(DEFAULTS[k]) then out[k] = v end
	end
	pcall(function()
		writefile(CONFIG_FILE, HttpService:JSONEncode(out))
	end)
end

local loaded = loadConfig()
for k, v in pairs(loaded) do GENV[k] = v end

local ClientResources = require(RS:WaitForChild("ClientResources"))
local Remotes = RS:WaitForChild("Remotes")
local ReplicateBullet = Remotes:WaitForChild("ReplicateBullet")
local ReplicateKnife = Remotes:WaitForChild("ReplicateKnife")

local origSpread = ClientResources.spreadVector2
local origVector2ToVector3 = ClientResources.vector2ToVector3

local Theme = {
	bg = Color3.fromRGB(24, 24, 28),
	bgSoft = Color3.fromRGB(30, 30, 36),
	surface = Color3.fromRGB(20, 20, 24),
	surfaceHi = Color3.fromRGB(26, 26, 32),
	control = Color3.fromRGB(38, 38, 46),
	controlHi = Color3.fromRGB(46, 46, 54),
	controlOn = Color3.fromRGB(58, 58, 68),
	accent = Color3.fromRGB(88, 101, 242),
	accentHi = Color3.fromRGB(106, 118, 248),
	stroke = Color3.fromRGB(52, 52, 60),
	strokeSoft = Color3.fromRGB(42, 42, 50),
	text = Color3.fromRGB(235, 235, 240),
	textDim = Color3.fromRGB(160, 160, 170),
	textFaint = Color3.fromRGB(120, 120, 130),
	danger = Color3.fromRGB(200, 60, 60),
	ok = Color3.fromRGB(80, 200, 120),
}

local function myTeamName()
	local t = lp.Team
	return t and t.Name or "Joining"
end

local function isEnemyCharacter(character)
	if not character then return false end
	local player = Players:GetPlayerFromCharacter(character)
	if not player then return false end
	local myTeam = lp.Team
	if not myTeam or myTeam.Name == "Joining" then return false end
	if player.Team and player.Team.Name == "Joining" then return false end
	if myTeam == player.Team and myTeam.Name ~= "Players" then return false end
	if player == lp then return false end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then return false end
	if character:FindFirstChildOfClass("ForceField") then return false end
	return true
end

local function enemyPlayers()
	local out = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= lp and p.Character and isEnemyCharacter(p.Character) then
			table.insert(out, p)
		end
	end
	return out
end

local function aimPoint(character)
	local wanted = GENV.MVSSilentPart
	if wanted and wanted ~= "" then
		local part = character:FindFirstChild(wanted)
		if part then return part.Position end
	end
	local center = character:FindFirstChild("CharacterCenter")
	if center then return center.Position end
	local hrp = character:FindFirstChild("HumanoidRootPart")
	return hrp and hrp.Position or nil
end

local function lineOfSight(fromPos, toPos, ignoreChar)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignoreChar and { ignoreChar } or {}
	local dir = toPos - fromPos
	local hit = workspace:Raycast(fromPos, dir, params)
	if not hit then return true end
	return (hit.Position - toPos).Magnitude <= 4
end

local function pickSilentTarget()
	local cam = workspace.CurrentCamera
	if not cam then return nil end
	local center = cam.ViewportSize * 0.5
	local best, bestDist = nil, math.huge
	local char = lp.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")

	for _, p in ipairs(enemyPlayers()) do
		local point = aimPoint(p.Character)
		if point then
			local screen = cam:WorldToScreenPoint(point)
			if screen.Z > 0 then
				local dx = screen.X - center.X
				local dy = screen.Y - center.Y
				local px = math.sqrt(dx * dx + dy * dy)
				if px <= GENV.MVSSilentCone and px < bestDist then
					if GENV.MVSSilentMode == "visible" or GENV.MVSSilentMode == "auto shoot visible" then
						if hrp and lineOfSight(hrp.Position, point, char) then
							bestDist = px
							best = { player = p, character = p.Character, point = point, px = px }
						end
					else
						bestDist = px
						best = { player = p, character = p.Character, point = point, px = px }
					end
				end
			end
		end
	end
	return best
end

local PART_PRIORITY = {
	"Head", "UpperTorso", "Torso",
	"LeftUpperArm", "Left Arm", "RightUpperArm", "Right Arm",
	"LeftLowerArm", "Left Lower Arm", "RightLowerArm", "Right Lower Arm",
	"LeftUpperLeg", "Left Leg", "RightUpperLeg", "Right Leg",
	"LeftLowerLeg", "Left Lower Leg", "RightLowerLeg", "Right Lower Leg",
	"HumanoidRootPart",
}

local function pickWallbangTarget(mode)
	local char = lp.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return nil end
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or hrp.Position
	local camDir = cam and cam.CFrame.LookVector

	local range = mode == "knife"
		and math.min(GENV.MVSThrowRadius, GENV.MVSWallBangRange)
		or GENV.MVSWallBangRange

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { char }

	local ranked = {}
	for _, p in ipairs(enemyPlayers()) do
		local point = aimPoint(p.Character)
		if point then
			local d = (point - hrp.Position).Magnitude
			if d <= range then
				local dot = camDir and (point - camPos).Unit:Dot(camDir.Unit) or -1
				table.insert(ranked, { player = p, point = point, dist = d, dot = dot })
			end
		end
	end
	table.sort(ranked, function(a, b) return a.dot > b.dot end)

	for _, e in ipairs(ranked) do
		for _, partName in ipairs(PART_PRIORITY) do
			local part = e.player.Character:FindFirstChild(partName)
			if part and part:IsA("BasePart") then
				local hit = workspace:Raycast(hrp.Position, part.Position - hrp.Position, rayParams)
				if hit and hit.Instance == part then
					return {
						player = e.player, character = e.player.Character,
						part = part, hitPos = part.Position,
						dist = e.dist, visible = true,
					}
				end
			end
		end
	end

	local e = ranked[1]
	if e then
		local part = e.player.Character:FindFirstChild("UpperTorso")
			or e.player.Character:FindFirstChild("Torso")
			or e.player.Character:FindFirstChild("HumanoidRootPart")
		return {
			player = e.player, character = e.player.Character,
			part = part, hitPos = part and part.Position or e.point,
			dist = e.dist, visible = false,
		}
	end
	return nil
end

local suiteConn = nil
local silentTarget = nil
local highlights = {}
local highlightRunning = false
local lastGunShot = 0
local lastKnifeShot = 0
local lastAutoShoot = 0
local wallbangShots = 0
local autoShootShots = 0

local function installNoSpread()
	if GENV.MVSNoSpread then
		ClientResources.spreadVector2 = function(vector) return vector end
	end
end

local function installSilentAim()
	if GENV.MVSSilentAim then
		ClientResources.vector2ToVector3 = function(vector)
			local target = pickSilentTarget()
			if target then
				silentTarget = target
				return target.point
			end
			return origVector2ToVector3(vector)
		end
	end
end

local function highlightStep()
	local seen = {}
	if GENV.MVSHighlight then
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= lp and p.Character then
				local enemy = isEnemyCharacter(p.Character)
				if GENV.MVSHighlightRole then
					enemy = enemy and isEnemyCharacter(p.Character)
				end
				if enemy then
					local char = p.Character
					seen[char] = true
					local hl = highlights[char]
					if not hl or not hl.Parent then
						hl = Instance.new("Highlight")
						hl.Name = "MVSSuiteHighlight"
						hl.Adornee = char
						hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
						hl.FillColor = Color3.fromRGB(255, 30, 30)
						hl.FillTransparency = 0.4
						hl.OutlineColor = Color3.fromRGB(255, 255, 255)
						hl.OutlineTransparency = 0
						hl.Parent = char
						highlights[char] = hl
					end
					local hum = char:FindFirstChildOfClass("Humanoid")
					if hum and hum.MaxHealth > 0 then
						local frac = hum.Health / hum.MaxHealth
						if frac > 0.6 then hl.FillColor = Color3.fromRGB(255, 90, 40)
						elseif frac > 0.3 then hl.FillColor = Color3.fromRGB(255, 200, 40)
						else hl.FillColor = Color3.fromRGB(255, 30, 30) end
					end
				end
			end
		end
	end
	for char, hl in pairs(highlights) do
		if not seen[char] then
			if hl and hl.Parent then hl:Destroy() end
			highlights[char] = nil
		end
	end
end

local function highlightThread()
	highlightRunning = true
	while highlightRunning do
		pcall(highlightStep)
		task.wait(0.3)
	end
end

local function doWallbang()
	if not GENV.MVSWallBang then return false end
	local char = lp.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or not hrp or hum.Health <= 0 then return false end

	local knife = char:FindFirstChild("Knife")
	local gun = char:FindFirstChild("Gun")
	local tool, mode
	if knife then tool, mode = knife, "knife"
	elseif gun then tool, mode = gun, "gun"
	else return false end

	local toolDamage = tool:FindFirstChild("Damage")
	if not toolDamage then return false end

	local now = os.clock()
	if mode == "knife" then
		if now - lastKnifeShot < GENV.MVSWallBangKnife then return false end
		lastKnifeShot = now
	else
		if now - lastGunShot < GENV.MVSWallBangGun then return false end
		lastGunShot = now
	end

	local target = pickWallbangTarget(mode)
	if not target or not target.part then return false end

	if mode == "knife" then
		pcall(function() toolDamage:FireServer(target.part, "Throw") end)
	else
		local barrel = tool:FindFirstChild("Barrel")
		local hitPos = target.hitPos or target.point
		pcall(function() tool:Activate() end)
		task.wait(0.12)
		pcall(function()
			ReplicateBullet:FireServer({
				barrel and barrel.Position or hrp.Position,
				hitPos,
				{ PartType = "Character" },
				tool,
			})
		end)
		task.wait(0.1)
		pcall(function() toolDamage:FireServer(target.part, hitPos, hrp.Position) end)
		pcall(function() tool:Deactivate() end)
	end

	wallbangShots += 1
	return true
end

local function autoShootVisible()
	if GENV.MVSSilentMode ~= "auto shoot visible" then return false end
	if not GENV.MVSSilentAim then return false end
	local now = os.clock()
	if now - lastAutoShoot < GENV.MVSAutoShootCooldown then return false end
	lastAutoShoot = now

	local char = lp.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return false end

	local target = pickSilentTarget()
	if not target then return false end

	local knife = char:FindFirstChild("Knife")
	local gun = char:FindFirstChild("Gun")
	local tool, mode
	if gun then tool, mode = gun, "gun"
	elseif knife then tool, mode = knife, "knife"
	else return false end

	local toolDamage = tool:FindFirstChild("Damage")
	if not toolDamage then return false end

	if mode == "knife" then
		pcall(function() toolDamage:FireServer(target.character:FindFirstChild("UpperTorso") or target.character:FindFirstChild("Torso") or target.character:FindFirstChild("HumanoidRootPart"), "Throw") end)
	else
		local barrel = tool:FindFirstChild("Barrel")
		local part = target.character:FindFirstChild("UpperTorso")
			or target.character:FindFirstChild("Torso")
			or target.character:FindFirstChild("Head")
		if not part then return false end
		pcall(function() tool:Activate() end)
		task.wait(0.06)
		pcall(function()
			ReplicateBullet:FireServer({
				barrel and barrel.Position or (char.HumanoidRootPart and char.HumanoidRootPart.Position),
				target.point,
				{ PartType = "Character" },
				tool,
			})
		end)
		task.wait(0.05)
		pcall(function() toolDamage:FireServer(part, target.point, char.HumanoidRootPart.Position) end)
		pcall(function() tool:Deactivate() end)
	end
	autoShootShots += 1
	return true
end

local function inputHandler(input, gameProcessed)
	if not GENV.MVSSuiteEnabled then return end
	if gameProcessed then return end
	if not GENV.MVSWallBang then return end
	local key = Enum.KeyCode[GENV.MVSWallBangKey] or Enum.KeyCode.F
	if input.KeyCode == key then
		doWallbang()
	end
end

local function startSuite()
	if suiteConn then return end
	GENV.MVSSuiteEnabled = true
	installNoSpread()
	installSilentAim()
	task.spawn(highlightThread)
	suiteConn = UIS.InputBegan:Connect(inputHandler)

	task.spawn(function()
		local lastSilent = GENV.MVSSilentAim
		local lastSpread = GENV.MVSNoSpread
		local lastMode = GENV.MVSSilentMode
		while GENV.MVSSuiteEnabled do
			if GENV.MVSSilentAim ~= lastSilent then
				lastSilent = GENV.MVSSilentAim
				if lastSilent then installSilentAim()
				else ClientResources.vector2ToVector3 = origVector2ToVector3 end
			end
			if GENV.MVSNoSpread ~= lastSpread then
				lastSpread = GENV.MVSNoSpread
				if lastSpread then installNoSpread()
				else ClientResources.spreadVector2 = origSpread end
			end
			if GENV.MVSSilentMode ~= lastMode then
				lastMode = GENV.MVSSilentMode
				if GENV.MVSSilentAim then installSilentAim() end
			end
			if GENV.MVSSilentMode == "auto shoot visible" and GENV.MVSSilentAim then
				pcall(autoShootVisible)
			end
			task.wait(0.05)
		end
	end)
end

local function stopSuite()
	GENV.MVSSuiteEnabled = false
	if suiteConn then suiteConn:Disconnect(); suiteConn = nil end
	ClientResources.vector2ToVector3 = origVector2ToVector3
	ClientResources.spreadVector2 = origSpread
	highlightRunning = false
	for _, hl in pairs(highlights) do
		if hl and hl.Parent then hl:Destroy() end
	end
	highlights = {}
end

local VCFG = {
	GunAura = GENV.VulnGunAura == true,
	KnifeAura = GENV.VulnKnifeAura == true,
	VisualStorm = false,
	VisualType = GENV.VulnVisualType or "Combo",
	VisualTargetMode = GENV.VulnVisualTargetMode or "NearestEnemy",
	VisualTargetName = GENV.VulnVisualTargetName or "",
	VisualDuration = tonumber(GENV.VulnVisualDuration) or 10,
	VisualNonStop = GENV.VulnVisualNonStop == true,
	GriefEveryone = GENV.VulnGriefEveryone == true,
	NeonKnives = GENV.VulnNeonKnives ~= false,
	GunVisualInterval = 0.02,
	KnifeVisualInterval = 0.05,
}

local Vulns = { config = VCFG, onStatus = nil }
GENV.MVS_Vulns = Vulns

local function vnotify(msg)
	if Vulns.onStatus then pcall(Vulns.onStatus, msg) end
end

local function humOf(p) return p and p.Character and p.Character:FindFirstChildOfClass("Humanoid") end
local function hrpOf(p) return p and p.Character and p.Character:FindFirstChild("HumanoidRootPart") end
local function myHum() local c = lp.Character; return c and c:FindFirstChildOfClass("Humanoid") end
local function myHrp() local c = lp.Character; return c and c:FindFirstChild("HumanoidRootPart") end
local function isAlive(p) local h = humOf(p); return h ~= nil and h.Health > 0 end

local function isEnemy(p)
	if p == lp then return false end
	if lp.Team and p.Team and p.Team.Name ~= "Joining" and p.Team.Name ~= lp.Team.Name then return true end
	return false
end

local function nearestEnemy()
	local my = myHrp()
	if not my then return nil, nil end
	local best, bestD = nil, math.huge
	for _, p in ipairs(Players:GetPlayers()) do
		if isEnemy(p) and isAlive(p) then
			local ph = hrpOf(p)
			if ph then
				local d = (ph.Position - my.Position).Magnitude
				if d < bestD then best, bestD = p, d end
			end
		end
	end
	return best, bestD
end

local function aliveEnemies()
	local out = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if isEnemy(p) and isAlive(p) then table.insert(out, p) end
	end
	return out
end

local function resolveVisualTargets()
	if VCFG.VisualTargetMode == "Specific" then
		if VCFG.VisualTargetName == "" then return {} end
		local p = Players:FindFirstChild(VCFG.VisualTargetName)
		if p and p ~= lp and isAlive(p) then return {p} end
		return {}
	end
	if VCFG.GriefEveryone or VCFG.VisualTargetMode == "Everyone" then
		local out = {}
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= lp and isAlive(p) then table.insert(out, p) end
		end
		return out
	end
	local e = nearestEnemy()
	return e and {e} or {}
end

local function getToolOfType(name)
	local ch = lp.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	local tool = (ch and ch:FindFirstChild(name)) or lp.Backpack:FindFirstChild(name)
	return tool, hum
end

local function getAnyTool()
	local ch = lp.Character
	return (ch and ch:FindFirstChildOfClass("Tool")) or lp.Backpack:FindFirstChildOfClass("Tool")
end

local function doGunShot()
	local tool = getToolOfType("Gun")
	local hum = myHum()
	if not tool or not hum or hum.Health <= 0 then return false end
	if tool.Parent == lp.Backpack then hum:EquipTool(tool); task.wait(0.3) end
	local dmgR = tool:FindFirstChild("Damage")
	local hrp = myHrp()
	local target = nearestEnemy()
	local tph = target and hrpOf(target)
	if not dmgR or not hrp or not tph then return false end
	tool:Activate()
	task.wait(0.12)
	dmgR:FireServer(tph, tph.Position, hrp.Position)
	tool:Deactivate()
	return true
end

local function doKnifeShot()
	local tool = getToolOfType("Knife")
	local hum = myHum()
	if not tool or not hum or hum.Health <= 0 then return false end
	if tool.Parent == lp.Backpack then hum:EquipTool(tool); task.wait(0.3) end
	local dmgR = tool:FindFirstChild("Damage")
	local hrp = myHrp()
	local target, dist = nearestEnemy()
	local tph = target and hrpOf(target)
	if not dmgR or not hrp or not tph then return false end
	dmgR:FireServer(tph, dist < 19 and "Slash" or "Throw")
	return true
end

function Vulns.gunShotOnce(targetPlayer)
	local tool = getToolOfType("Gun")
	local hum = myHum()
	if not tool or not hum then return false end
	if tool.Parent == lp.Backpack then hum:EquipTool(tool); task.wait(0.3) end
	local dmgR = tool:FindFirstChild("Damage")
	local hrp = myHrp()
	local p = targetPlayer or nearestEnemy()
	local tph = p and hrpOf(p)
	if not dmgR or not hrp or not tph then return false end
	tool:Activate()
	task.wait(0.12)
	dmgR:FireServer(tph, tph.Position, hrp.Position)
	tool:Deactivate()
	return true
end

function Vulns.knifeSlashOnce(targetPlayer)
	local tool = getToolOfType("Knife")
	local hum = myHum()
	if not tool or not hum then return false end
	if tool.Parent == lp.Backpack then hum:EquipTool(tool); task.wait(0.3) end
	local dmgR = tool:FindFirstChild("Damage")
	local p = targetPlayer or nearestEnemy()
	local tph = p and hrpOf(p)
	if not dmgR or not tph then return false end
	dmgR:FireServer(tph, "Slash")
	return true
end

function Vulns.knifeThrowOnce(targetPlayer)
	local tool = getToolOfType("Knife")
	local hum = myHum()
	if not tool or not hum then return false end
	if tool.Parent == lp.Backpack then hum:EquipTool(tool); task.wait(0.3) end
	local dmgR = tool:FindFirstChild("Damage")
	local p = targetPlayer or nearestEnemy()
	local tph = p and hrpOf(p)
	if not dmgR or not tph then return false end
	dmgR:FireServer(tph, "Throw")
	return true
end

local NEON = {
	Color3.fromRGB(255, 0, 150), Color3.fromRGB(0, 200, 255),
	Color3.fromRGB(255, 200, 0), Color3.fromRGB(0, 255, 120),
}
local visualCounter = 0

local function fireGunVisual(targetPos)
	local tool = getAnyTool()
	if not tool then return false end
	local origin = targetPos + Vector3.new(math.random(-25, 25), math.random(8, 30), math.random(-25, 25))
	if math.random(1, 5) == 1 then
		origin = targetPos + Vector3.new(math.random(-20, 20), math.random(25, 45), math.random(-20, 20))
	end
	local dest = targetPos + Vector3.new(math.random(-7, 7), math.random(-3, 4), math.random(-7, 7))
	local pt = (visualCounter % 5 == 0) and "Character" or "Default"
	ReplicateBullet:FireServer({origin, dest, {PartType = pt}, tool})
	return true
end

local function fireKnifeVisual(targetPos, attacker)
	local ch = lp.Character
	local knife = (ch and ch:FindFirstChild("Knife")) or lp.Backpack:FindFirstChild("Knife")
	local tool = knife or getAnyTool()
	local handle = tool and tool:FindFirstChild("Handle")
	if not handle then return false end
	local ang = math.rad(math.random(0, 360))
	local radius = math.random(12, 38)
	local sp = targetPos + Vector3.new(math.cos(ang) * radius, math.random(4, 18), math.sin(ang) * radius)
	local en = targetPos + Vector3.new(math.random(-6, 6), math.random(0, 5), math.random(-6, 6))
	local app
	if VCFG.NeonKnives then
		app = {TextureID = handle.TextureID, Color = NEON[(visualCounter % 4) + 1], Material = Enum.Material.Neon, Transparency = 0}
	else
		app = {TextureID = handle.TextureID, Color = handle.Color, Material = handle.Material, Transparency = handle.Transparency}
	end
	ReplicateKnife:FireServer({Action = "CreateKnife", Handle = handle, AppearanceInfo = app, StartPosition = sp, EndPosition = en, Attacker = attacker or lp})
	return true
end

function Vulns.fakeTracerSky(targetPlayer)
	local p = targetPlayer or resolveVisualTargets()[1]
	local tp = p and hrpOf(p)
	local tool = getAnyTool()
	if not tp or not tool then return false end
	ReplicateBullet:FireServer({tp.Position + Vector3.new(0, 30, 0), tp.Position + Vector3.new(5, -3, 0), {PartType = "Default"}, tool})
	return true
end

function Vulns.fakeTracerBehind(targetPlayer)
	local p = targetPlayer or resolveVisualTargets()[1]
	local tp = p and hrpOf(p)
	local tool = getAnyTool()
	if not tp or not tool then return false end
	local back = tp.Position - tp.CFrame.LookVector * 20 + Vector3.new(0, 2, 0)
	ReplicateBullet:FireServer({back, tp.Position + tp.CFrame.LookVector * 30, {PartType = "Default"}, tool})
	return true
end

function Vulns.knifeRing(targetPlayer)
	local p = targetPlayer or resolveVisualTargets()[1]
	local tp = p and hrpOf(p)
	local ch = lp.Character
	local tool = (ch and ch:FindFirstChildOfClass("Tool")) or lp.Backpack:FindFirstChildOfClass("Tool")
	local handle = tool and tool:FindFirstChild("Handle")
	if not tp or not handle then return false end
	task.spawn(function()
		for k = 0, 11 do
			local ep = hrpOf(p) and hrpOf(p).Position
			if not ep then break end
			local ang = math.rad(k * 30)
			local sp = ep + Vector3.new(math.cos(ang) * 22, 6, math.sin(ang) * 22)
			local app = VCFG.NeonKnives
				and {TextureID = handle.TextureID, Color = Color3.fromRGB(0, 200, 255), Material = Enum.Material.Neon, Transparency = 0}
				or {TextureID = handle.TextureID, Color = handle.Color, Material = handle.Material, Transparency = handle.Transparency}
			ReplicateKnife:FireServer({Action = "CreateKnife", Handle = handle, AppearanceInfo = app, StartPosition = sp, EndPosition = ep + Vector3.new(0, 3, 0), Attacker = lp})
			task.wait(0.12)
		end
	end)
	return true
end

function Vulns.knifeSoundSpam()
	local ch = lp.Character
	local tool = (ch and ch:FindFirstChildOfClass("Tool")) or lp.Backpack:FindFirstChildOfClass("Tool")
	local handle = tool and tool:FindFirstChild("Handle")
	if not handle then return false end
	task.spawn(function()
		for i = 1, 10 do
			ReplicateKnife:FireServer({Action = "PlayKnifeSound", Handle = handle, KnifeAction = "Throw"})
			task.wait(0.15)
		end
		for i = 1, 4 do
			ReplicateKnife:FireServer({Action = "PlayKnifeSound", Handle = handle, KnifeAction = "Slash"})
			task.wait(0.4)
		end
	end)
	return true
end

local vstate = {
	killAll = false,
	visualDeadline = 0,
	flip = false,
	targetIdx = 0,
	nextGun = 0,
	nextKnife = 0,
	loopStarted = false,
}

local function visualWait()
	if VCFG.VisualType == "Gun" then return VCFG.GunVisualInterval end
	if VCFG.VisualType == "Knife" then return VCFG.KnifeVisualInterval end
	return math.max(VCFG.GunVisualInterval, VCFG.KnifeVisualInterval)
end

local function mainLoop()
	while true do
		local anyActive = vstate.killAll or VCFG.GunAura or VCFG.KnifeAura or VCFG.VisualStorm
		if not anyActive then
			task.wait(0.25)
			continue
		end
		local hum = myHum()
		local hrp = myHrp()
		if not hum or hum.Health <= 0 or not hrp then
			task.wait(0.25)
			continue
		end
		local imSheriff = lp.Team and lp.Team.Name == "Sheriffs"
		local imMurderer = lp.Team and lp.Team.Name == "Murderers"

		if vstate.killAll and #aliveEnemies() == 0 then
			vstate.killAll = false
			vnotify("[Vulns] Kill All complete (team wipe)")
		end

		local now = os.clock()
		if (VCFG.GunAura or (vstate.killAll and imSheriff)) and now >= vstate.nextGun then
			if doGunShot() then vstate.nextGun = os.clock() + 0.5 end
		end
		if (VCFG.KnifeAura or (vstate.killAll and imMurderer)) and now >= vstate.nextKnife then
			if doKnifeShot() then vstate.nextKnife = os.clock() + 0.4 end
		end

		if VCFG.VisualStorm then
			if not VCFG.VisualNonStop and VCFG.VisualDuration > 0 and os.clock() >= vstate.visualDeadline then
				VCFG.VisualStorm = false
				vnotify("[Vulns] Visual storm finished (duration reached)")
			else
				local targets = resolveVisualTargets()
				if #targets > 0 then
					vstate.targetIdx += 1
					visualCounter += 1
					local t = targets[((vstate.targetIdx - 1) % #targets) + 1]
					local tp = hrpOf(t)
					if tp then
						local ep = tp.Position
						local kind = VCFG.VisualType
						if kind == "Combo" then
							kind = vstate.flip and "Knife" or "Gun"
							vstate.flip = not vstate.flip
						end
						if kind == "Gun" then
							fireGunVisual(ep)
						else
							fireKnifeVisual(ep)
						end
					end
				end
				task.wait(visualWait())
				continue
			end
		end
		task.wait(0.1)
	end
end

local function ensureLoop()
	if vstate.loopStarted then return end
	vstate.loopStarted = true
	task.spawn(mainLoop)
end

function Vulns.setGunAura(on)
	VCFG.GunAura = on == true
	GENV.VulnGunAura = VCFG.GunAura
	ensureLoop()
	saveConfig()
	vnotify("[Vulns] Gun Aura " .. (VCFG.GunAura and "ON" or "OFF"))
end

function Vulns.setKnifeAura(on)
	VCFG.KnifeAura = on == true
	GENV.VulnKnifeAura = VCFG.KnifeAura
	ensureLoop()
	saveConfig()
	vnotify("[Vulns] Knife Aura " .. (VCFG.KnifeAura and "ON" or "OFF"))
end

function Vulns.killAll()
	vstate.killAll = true
	ensureLoop()
	vnotify("[Vulns] Kill All started (role-adaptive)")
	return true
end

function Vulns.stopKillAll()
	vstate.killAll = false
	vnotify("[Vulns] Kill All stopped")
end

function Vulns.setVisualStorm(on)
	VCFG.VisualStorm = on == true
	if VCFG.VisualStorm then
		local dur = tonumber(VCFG.VisualDuration) or 0
		vstate.visualDeadline = (VCFG.VisualNonStop or dur <= 0) and math.huge or (os.clock() + dur)
		ensureLoop()
		vnotify("[Vulns] Visual storm ON type=" .. tostring(VCFG.VisualType))
	else
		vnotify("[Vulns] Visual storm OFF")
	end
end

function Vulns.stopVisual()
	Vulns.setVisualStorm(false)
end

function Vulns.stopAll()
	vstate.killAll = false
	VCFG.GunAura = false
	VCFG.KnifeAura = false
	VCFG.VisualStorm = false
	GENV.VulnGunAura = false
	GENV.VulnKnifeAura = false
	vnotify("[Vulns] All vulns stopped")
end

function Vulns.status()
	return {
		gunAura = VCFG.GunAura,
		knifeAura = VCFG.KnifeAura,
		killAll = vstate.killAll,
		visualStorm = VCFG.VisualStorm,
		visualType = VCFG.VisualType,
		targetMode = VCFG.VisualTargetMode,
		griefEveryone = VCFG.GriefEveryone,
		nonStop = VCFG.VisualNonStop,
		duration = VCFG.VisualDuration,
	}
end

-- Shared tool/target resolution for Fake Duel & Self Burst.
-- Fixes idle loops when the weapon is still in Backpack (or during intermission).
local function handleOfItem(item)
	if not item then return nil end
	if item:IsA("BasePart") then return item end
	return item:FindFirstChild("Handle") or RS:FindFirstChild("KnifeMesh")
end

local function resolveTool(preferredName)
	local ch = lp.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	local held = ch and ch:FindFirstChildOfClass("Tool")
	if held then return held end
	local bp = lp.Backpack
	local cand = (preferredName and bp:FindFirstChild(preferredName))
		or bp:FindFirstChild("Gun") or bp:FindFirstChild("Knife") or bp:FindFirstChildOfClass("Tool")
	if cand and cand:IsA("Tool") then
		if hum then pcall(function() hum:EquipTool(cand) end) end
		local now = ch and ch:FindFirstChildOfClass("Tool")
		if now then return now end
		return cand
	end
	return RS:FindFirstChild("GunMesh") or RS:FindFirstChild("KnifeMesh")
end

local function aliveTargets(preferOppositeTeam)
	local hrp = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	if not hrp then return {} end
	local enemies, others = {}, {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= lp and p.Character then
			local h = p.Character:FindFirstChildOfClass("Humanoid")
			local ph = p.Character:FindFirstChild("HumanoidRootPart") or p.Character:FindFirstChild("Head")
			if h and ph and h.Health > 0 then
				if p.Team and lp.Team and p.Team ~= lp.Team then table.insert(enemies, p)
				else table.insert(others, p) end
			end
		end
	end
	if preferOppositeTeam and #enemies > 0 then return enemies end
	for _, p in ipairs(others) do table.insert(enemies, p) end
	return enemies
end

local function torsoOfPlayer(p)
	if not p or not p.Character then return nil end
	local part = p.Character:FindFirstChild("UpperTorso")
		or p.Character:FindFirstChild("Torso")
		or p.Character:FindFirstChild("HumanoidRootPart")
	return part and part.Position or nil
end

local function fallbackDest()
	local ch = lp.Character
	local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
	return hrp and (hrp.Position + hrp.CFrame.LookVector * 100) or nil
end

local EquipGen = {}
GENV.__MVSEquipGen = EquipGen
GENV.MVSEquippedVisualEnabled = GENV.VulnFakeDuel == true
GENV.MVSEquippedVisualInterval = 0.3
GENV.MVSEquippedVisualKnivesPerTick = 3
GENV.MVSTracerInterval = 0.03
GENV.MVSEquippedVisualStatus = { tracers = 0, knives = 0, role = "init", tool = "none" }

local ESt = GENV.MVSEquippedVisualStatus

local E_COLORS = {
	Color3.fromRGB(0, 200, 255), Color3.fromRGB(255, 0, 150),
	Color3.fromRGB(255, 200, 0), Color3.fromRGB(0, 255, 120),
}

local function eEquipped(preferred)
	return resolveTool(preferred)
end

local function eIsGun(tool)
	if not tool then return false end
	if tool.Name == "Gun" or tool.Name == "Glockinator" then return true end
	return tool:FindFirstChild("Barrel") ~= nil
end

local function eIsKnife(tool)
	if not tool then return false end
	if tool.Name == "Knife" then return true end
	local wt = tool:FindFirstChild("WeaponType")
	return wt and tostring(wt.Value):lower():find("knife") ~= nil or false
end

local function eMuzzleTip(tool)
	if not tool then return nil end
	if tool:IsA("BasePart") then return tool.Position + tool.CFrame.LookVector * 1.5 end
	local barrel = tool:FindFirstChild("Barrel")
	local handle = tool:FindFirstChild("Handle")
	if not barrel then
		return handle and handle.Position + handle.CFrame.LookVector * 1.5
	end
	local dir = handle and (barrel.Position - handle.Position).Unit or barrel.CFrame.LookVector
	if dir.Magnitude < 0.1 then dir = barrel.CFrame.LookVector end
	return barrel.Position + dir * (barrel.Size.Magnitude * 0.5 + 0.3)
end

local function eKnifeTip(tool)
	local handle = handleOfItem(tool)
	if not handle then return nil end
	return handle.Position + handle.CFrame.LookVector * 1.5
end

local function eAllTargets()
	return aliveTargets(false)
end

local function eDestOf(p, spread)
	local base = p and torsoOfPlayer(p) or fallbackDest()
	if not base then return nil end
	return base + Vector3.new(math.random(-spread, spread), math.random(-2, 3), math.random(-spread, spread))
end

local eKnifeTargetIdx, eTracerTargetIdx = 0, 0

task.spawn(function()
	while GENV.__MVSEquipGen == EquipGen do
		if GENV.MVSEquippedVisualEnabled ~= true then
			ESt.role = "off"
			task.wait(0.3)
			continue
		end
		local tool = eEquipped("Knife")
		local targets = eAllTargets()
		local enemy = targets[(eKnifeTargetIdx % math.max(#targets, 1)) + 1]
		local dest = eDestOf(enemy, 6)
		ESt.role = lp.Team and lp.Team.Name or "?"
		ESt.tool = tool and tool.Name or "none"
		local handle = handleOfItem(tool)
		local start = eKnifeTip(tool)
		if handle and dest and start then
			local count = tonumber(GENV.MVSEquippedVisualKnivesPerTick) or 3
			for k = 1, count do
				local col = E_COLORS[(ESt.knives % #E_COLORS) + 1]
				ReplicateKnife:FireServer({
					Action = "CreateKnife",
					Handle = handle,
					AppearanceInfo = {TextureID = handle.TextureID, Color = col, Material = Enum.Material.Neon, Transparency = 0},
					StartPosition = start + Vector3.new(math.random(-1, 1), math.random(-1, 1), math.random(-1, 1)),
					EndPosition = dest + Vector3.new(math.random(-4, 4), math.random(-2, 3), math.random(-4, 4)),
					Attacker = lp,
				})
				ESt.knives += 1
			end
		end
		eKnifeTargetIdx += 1
		task.wait(tonumber(GENV.MVSEquippedVisualInterval) or 0.3)
	end
end)

task.spawn(function()
	while GENV.__MVSEquipGen == EquipGen do
		if GENV.MVSEquippedVisualEnabled ~= true then
			task.wait(0.3)
			continue
		end
		local tool = eEquipped("Gun")
		local targets = eAllTargets()
		local enemy = targets[(eTracerTargetIdx % math.max(#targets, 1)) + 1]
		local dest = eDestOf(enemy, 6)
		if tool and dest then
			local origin = eIsGun(tool) and eMuzzleTip(tool) or eKnifeTip(tool)
			local toolArg = tool:IsA("Tool") and tool or RS:FindFirstChild("GunMesh")
			if origin and toolArg then
				ReplicateBullet:FireServer({origin, dest, {PartType = "Default"}, toolArg})
				ESt.tracers += 1
			end
		end
		eTracerTargetIdx += 1
		task.wait(tonumber(GENV.MVSTracerInterval) or 0.03)
	end
end)

GENV.MVSEquippedVisual = {
	start = function() GENV.MVSEquippedVisualEnabled = true end,
	stop = function() GENV.MVSEquippedVisualEnabled = false end,
}

local RoleFXGen = {}
GENV.__MVSRoleFXGen = RoleFXGen
GENV.MVSRoleFXEnabled = GENV.VulnStressFX == true
GENV.MVSRoleFXPreset = GENV.VulnStressPreset or "max"
GENV.MVSRoleFXKnifeInterval = tonumber(GENV.VulnStressKnifeInterval) or 0.012
GENV.MVSRoleFXTracerInterval = tonumber(GENV.VulnStressTracerInterval) or 0.006
GENV.MVSRoleFXStatus = { knives = 0, tracers = 0, pairs = "0x0" }

local RSt = GENV.MVSRoleFXStatus

local R_COLORS = {
	Color3.fromRGB(0, 200, 255), Color3.fromRGB(255, 0, 150),
	Color3.fromRGB(255, 200, 0), Color3.fromRGB(0, 255, 120),
}

local function rAliveOn(team)
	local out = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Team and p.Team.Name == team and p.Character then
			local h = p.Character:FindFirstChildOfClass("Humanoid")
			local ph = p.Character:FindFirstChild("HumanoidRootPart")
			if h and ph and h.Health > 0 then table.insert(out, p) end
		end
	end
	return out
end

local function rKnifeHandleOf(p)
	local ch = p.Character
	if not ch then return nil end
	local k = ch:FindFirstChild("Knife") or p.Backpack:FindFirstChild("Knife")
	if k and k:FindFirstChild("Handle") then return k.Handle end
	local t = ch:FindFirstChildOfClass("Tool") or p.Backpack:FindFirstChildOfClass("Tool")
	if t and t:FindFirstChild("Handle") then return t.Handle end
	return RS:FindFirstChild("KnifeMesh")
end

local function rGunTipOf(p)
	local ch = p.Character
	if not ch then return nil, nil end
	local gun = ch:FindFirstChild("Gun") or p.Backpack:FindFirstChild("Gun")
	if not gun then return nil, nil end
	local barrel = gun:FindFirstChild("Barrel")
	local handle = gun:FindFirstChild("Handle")
	if not barrel then return handle and handle.Position, gun end
	local dir = handle and (barrel.Position - handle.Position).Unit or barrel.CFrame.LookVector
	if dir.Magnitude < 0.1 then dir = barrel.CFrame.LookVector end
	return barrel.Position + dir * (barrel.Size.Magnitude * 0.5 + 0.3), gun
end

local function rTorsoOf(p)
	local ch = p.Character
	if not ch then return nil end
	local part = ch:FindFirstChild("UpperTorso") or ch:FindFirstChild("Torso") or ch:FindFirstChild("HumanoidRootPart")
	if not part then return nil end
	return part.Position + Vector3.new(math.random(-4, 4), math.random(-2, 3), math.random(-4, 4))
end

local rKnifeIdx, rTracerIdx = 0, 0

task.spawn(function()
	while GENV.__MVSRoleFXGen == RoleFXGen do
		if GENV.MVSRoleFXEnabled ~= true then
			task.wait(0.3)
			continue
		end
		local murderers = rAliveOn("Murderers")
		local sheriffs = rAliveOn("Sheriffs")
		RSt.pairs = #murderers .. "M x " .. #sheriffs .. "S"
		if #murderers > 0 and #sheriffs > 0 then
			rKnifeIdx = (rKnifeIdx % (#murderers * #sheriffs)) + 1
			local mi = math.ceil(rKnifeIdx / #sheriffs)
			local si = ((rKnifeIdx - 1) % #sheriffs) + 1
			local m, s = murderers[mi], sheriffs[si]
			local handle, dest = rKnifeHandleOf(m), rTorsoOf(s)
			local mhrp = m.Character and m.Character:FindFirstChild("HumanoidRootPart")
			if handle and dest and mhrp then
				local start = mhrp.Position + Vector3.new(math.random(-1, 1), math.random(0, 2), math.random(-1, 1))
				local col = R_COLORS[(RSt.knives % #R_COLORS) + 1]
				ReplicateKnife:FireServer({
					Action = "CreateKnife",
					Handle = handle,
					AppearanceInfo = {TextureID = handle.TextureID, Color = col, Material = Enum.Material.Neon, Transparency = 0},
					StartPosition = start,
					EndPosition = dest,
					Attacker = m,
				})
				RSt.knives += 1
			end
		end
		task.wait(tonumber(GENV.MVSRoleFXKnifeInterval) or 0.012)
	end
end)

task.spawn(function()
	while GENV.__MVSRoleFXGen == RoleFXGen do
		if GENV.MVSRoleFXEnabled ~= true then
			task.wait(0.3)
			continue
		end
		local murderers = rAliveOn("Murderers")
		local sheriffs = rAliveOn("Sheriffs")
		if #murderers > 0 and #sheriffs > 0 then
			rTracerIdx = (rTracerIdx % (#murderers * #sheriffs)) + 1
			local si = math.ceil(rTracerIdx / #murderers)
			local mi = ((rTracerIdx - 1) % #murderers) + 1
			local s, m = sheriffs[si], murderers[mi]
			local origin, gun = rGunTipOf(s)
			local dest = rTorsoOf(m)
			if not origin then
				local shrp = s.Character and s.Character:FindFirstChild("HumanoidRootPart")
				origin = shrp and shrp.Position
			end
			if origin and dest and gun then
				ReplicateBullet:FireServer({origin, dest, {PartType = "Default"}, gun})
				RSt.tracers += 1
			end
		end
		task.wait(tonumber(GENV.MVSRoleFXTracerInterval) or 0.006)
	end
end)

GENV.MVSRoleFX = {
	start = function() GENV.MVSRoleFXEnabled = true end,
	stop = function() GENV.MVSRoleFXEnabled = false end,
	setPreset = function(name)
		local presets = {
			low = { bullet = 0.08, knife = 0.12 },
			med = { bullet = 0.03, knife = 0.05 },
			high = { bullet = 0.012, knife = 0.02 },
			max = { bullet = 0.006, knife = 0.012 },
		}
		local p = presets[name]
		if p then
			GENV.MVSRoleFXKnifeInterval = p.knife
			GENV.MVSRoleFXTracerInterval = p.bullet
		end
	end,
}

local SelfGen = {}
GENV.__MVSSelfFXGen = SelfGen
GENV.MVSSelfFXEnabled = GENV.VulnSelfBurst == true
GENV.MVSSelfFXKnifeBurst = tonumber(GENV.VulnSelfKnifeBurst) or 60
GENV.MVSSelfFXKnifeInterval = tonumber(GENV.VulnSelfKnifeInterval) or 0.2
GENV.MVSSelfFXTracerInterval = tonumber(GENV.VulnSelfTracerInterval) or 0.02
GENV.MVSSelfFXStatus = { knives = 0, tracers = 0, bursts = 0, role = "init", tool = "none" }

local SSt = GENV.MVSSelfFXStatus

local S_COLORS = {
	Color3.fromRGB(0, 200, 255), Color3.fromRGB(255, 0, 150),
	Color3.fromRGB(255, 200, 0), Color3.fromRGB(0, 255, 120),
}

local function sEquipped(preferred)
	return resolveTool(preferred)
end

local function sMuzzleTip(tool)
	if not tool then return nil end
	if tool:IsA("BasePart") then return tool.Position + tool.CFrame.LookVector * 1.5 end
	local barrel = tool:FindFirstChild("Barrel")
	local handle = tool:FindFirstChild("Handle")
	if not barrel then
		return handle and handle.Position + handle.CFrame.LookVector * 1.5
	end
	local dir = handle and (barrel.Position - handle.Position).Unit or barrel.CFrame.LookVector
	if dir.Magnitude < 0.1 then dir = barrel.CFrame.LookVector end
	return barrel.Position + dir * (barrel.Size.Magnitude * 0.5 + 0.3)
end

local function sKnifeTip(tool)
	local handle = handleOfItem(tool)
	return handle and handle.Position + handle.CFrame.LookVector * 1.5
end

local function sNearestEnemy()
	local hrp = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	if not hrp then return nil end
	local best, bestD = nil, math.huge
	for _, p in ipairs(aliveTargets(true)) do
		local ph = p.Character:FindFirstChild("HumanoidRootPart") or p.Character:FindFirstChild("Head")
		if ph then
			local d = (ph.Position - hrp.Position).Magnitude
			if d < bestD then best, bestD = p, d end
		end
	end
	return best
end

local function sDestOf(p)
	local base = p and torsoOfPlayer(p) or fallbackDest()
	return base and base + Vector3.new(math.random(-8, 8), math.random(-3, 4), math.random(-8, 8)) or nil
end

task.spawn(function()
	while GENV.__MVSSelfFXGen == SelfGen do
		if GENV.MVSSelfFXEnabled ~= true then
			SSt.role = "off"
			task.wait(0.3)
			continue
		end
		local tool = sEquipped("Knife")
		local handle = handleOfItem(tool)
		local start = tool and sKnifeTip(tool)
		local dest = sDestOf(sNearestEnemy())
		SSt.role = lp.Team and lp.Team.Name or "?"
		SSt.tool = tool and tool.Name or "none"
		if handle and start and dest then
			local count = math.clamp(tonumber(GENV.MVSSelfFXKnifeBurst) or 60, 1, 100)
			for k = 1, count do
				local col = S_COLORS[(SSt.knives % #S_COLORS) + 1]
				ReplicateKnife:FireServer({
					Action = "CreateKnife",
					Handle = handle,
					AppearanceInfo = {TextureID = handle.TextureID, Color = col, Material = Enum.Material.Neon, Transparency = 0},
					StartPosition = start + Vector3.new(math.random(-1, 1), math.random(-1, 1), math.random(-1, 1)),
					EndPosition = dest + Vector3.new(math.random(-6, 6), math.random(-3, 4), math.random(-6, 6)),
					Attacker = lp,
				})
				SSt.knives += 1
			end
			SSt.bursts += 1
		end
		task.wait(tonumber(GENV.MVSSelfFXKnifeInterval) or 0.2)
	end
end)

task.spawn(function()
	while GENV.__MVSSelfFXGen == SelfGen do
		if GENV.MVSSelfFXEnabled ~= true then
			task.wait(0.3)
			continue
		end
		local tool = sEquipped("Gun")
		local origin = tool and sMuzzleTip(tool)
		local dest = sDestOf(sNearestEnemy())
		local toolArg = tool and (tool:IsA("Tool") and tool or RS:FindFirstChild("GunMesh"))
		if origin and dest and toolArg then
			ReplicateBullet:FireServer({origin, dest, {PartType = "Default"}, toolArg})
			SSt.tracers += 1
		end
		task.wait(tonumber(GENV.MVSSelfFXTracerInterval) or 0.02)
	end
end)

GENV.MVSSelfFX = {
	start = function() GENV.MVSSelfFXEnabled = true end,
	stop = function() GENV.MVSSelfFXEnabled = false end,
	setKnifeBurst = function(n) GENV.MVSSelfFXKnifeBurst = math.clamp(tonumber(n) or 60, 1, 100) end,
	setKnifeInterval = function(sec) GENV.MVSSelfFXKnifeInterval = math.max(tonumber(sec) or 0.2, 0.02) end,
	setTracerInterval = function(sec) GENV.MVSSelfFXTracerInterval = math.max(tonumber(sec) or 0.02, 0.005) end,
	setKnifeRate = function(perBurst, interval)
		GENV.MVSSelfFX.setKnifeBurst(perBurst)
		GENV.MVSSelfFX.setKnifeInterval(interval)
	end,
	rates = function()
		local kb = GENV.MVSSelfFXKnifeBurst or 60
		local ki = GENV.MVSSelfFXKnifeInterval or 0.2
		local ti = GENV.MVSSelfFXTracerInterval or 0.02
		return string.format("knives=%d per %.2fs (%.0f/s) | tracers=%.0f/s", kb, ki, kb / ki, 1 / ti)
	end,
}

local existing = lp:WaitForChild("PlayerGui"):FindFirstChild("ModernGui")
if existing then existing:Destroy() end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "ModernGui"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = lp:WaitForChild("PlayerGui")

local root = Instance.new("Frame")
root.Name = "Root"
root.Size = UDim2.fromOffset(400, 300)
root.Position = UDim2.new(0.5, -200, 0.5, -150)
root.BackgroundColor3 = Theme.bg
root.BorderSizePixel = 0
root.ClipsDescendants = true
root.Active = true
root.Parent = screenGui

local rc = Instance.new("UICorner"); rc.CornerRadius = UDim.new(0, 12); rc.Parent = root
local rs = Instance.new("UIStroke"); rs.Color = Theme.stroke; rs.Thickness = 1; rs.Parent = root

local overlay = Instance.new("Frame")
overlay.Name = "Overlay"
overlay.Size = UDim2.fromScale(1, 1)
overlay.BackgroundTransparency = 1
overlay.BorderSizePixel = 0
overlay.ZIndex = 100
overlay.ClipsDescendants = false
overlay.Parent = screenGui

local titleBar = Instance.new("Frame")
titleBar.Size = UDim2.new(1, 0, 0, 40)
titleBar.BackgroundColor3 = Theme.bgSoft
titleBar.BorderSizePixel = 0
titleBar.Parent = root
local tbc = Instance.new("UICorner"); tbc.CornerRadius = UDim.new(0, 12); tbc.Parent = titleBar
local tbm = Instance.new("Frame")
tbm.Size = UDim2.new(1, 0, 0, 12)
tbm.Position = UDim2.new(0, 0, 1, -12)
tbm.BackgroundColor3 = Theme.bgSoft
tbm.BorderSizePixel = 0
tbm.Parent = titleBar

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, -80, 1, 0)
titleLabel.Position = UDim2.fromOffset(16, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Text = "Liroc Hub"
titleLabel.TextColor3 = Theme.text
titleLabel.TextSize = 16
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Parent = titleBar

local subtitleLabel = Instance.new("TextLabel")
subtitleLabel.Size = UDim2.new(0, 120, 1, 0)
subtitleLabel.Position = UDim2.new(1, -156, 0, 0)
subtitleLabel.BackgroundTransparency = 1
subtitleLabel.Text = "MVS Suite"
subtitleLabel.TextColor3 = Theme.textFaint
subtitleLabel.TextSize = 11
subtitleLabel.Font = Enum.Font.Gotham
subtitleLabel.TextXAlignment = Enum.TextXAlignment.Right
subtitleLabel.Parent = titleBar

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(28, 28)
closeBtn.Position = UDim2.new(1, -36, 0.5, -14)
closeBtn.BackgroundColor3 = Theme.control
closeBtn.BorderSizePixel = 0
closeBtn.Text = "×"
closeBtn.TextColor3 = Theme.textDim
closeBtn.TextSize = 18
closeBtn.Font = Enum.Font.GothamBold
closeBtn.AutoButtonColor = false
closeBtn.Parent = titleBar
local cc = Instance.new("UICorner"); cc.CornerRadius = UDim.new(0, 6); cc.Parent = closeBtn

local tabStrip = Instance.new("Frame")
tabStrip.Size = UDim2.new(1, -32, 0, 32)
tabStrip.Position = UDim2.fromOffset(16, 48)
tabStrip.BackgroundTransparency = 1
tabStrip.Parent = root
local tl = Instance.new("UIListLayout")
tl.FillDirection = Enum.FillDirection.Horizontal
tl.Padding = UDim.new(0, 6)
tl.SortOrder = Enum.SortOrder.LayoutOrder
tl.Parent = tabStrip

local tabNames = { "Main", "Aimbot", "Wallbang", "Vulns", "Settings" }
local tabButtons = {}
local pages = {}
local activeTab = "Main"

local contentArea = Instance.new("Frame")
contentArea.Size = UDim2.new(1, -32, 1, -132)
contentArea.Position = UDim2.fromOffset(16, 88)
contentArea.BackgroundColor3 = Theme.surface
contentArea.BorderSizePixel = 0
contentArea.Parent = root
local cac = Instance.new("UICorner"); cac.CornerRadius = UDim.new(0, 8); cac.Parent = contentArea
local cas = Instance.new("UIStroke"); cas.Color = Theme.strokeSoft; cas.Thickness = 1; cas.Parent = contentArea

local function selectTab(name)
	activeTab = name
	for tabName, btn in tabButtons do
		btn.BackgroundColor3 = tabName == name and Theme.controlOn or Theme.control
		btn.TextColor3 = tabName == name and Theme.text or Theme.textDim
	end
	for pageName, page in pages do
		page.Visible = pageName == name
	end
end

for i, name in tabNames do
	local btn = Instance.new("TextButton")
	btn.Name = "Tab_" .. name
	btn.Size = UDim2.new(0, 68, 1, 0)
	btn.BackgroundColor3 = Theme.control
	btn.BorderSizePixel = 0
	btn.Text = name
	btn.TextColor3 = Theme.textDim
	btn.TextSize = 11
	btn.Font = Enum.Font.GothamMedium
	btn.AutoButtonColor = false
	btn.LayoutOrder = i
	btn.Parent = tabStrip
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 6); c.Parent = btn
	btn.MouseEnter:Connect(function() if activeTab ~= name then btn.BackgroundColor3 = Theme.controlHi end end)
	btn.MouseLeave:Connect(function() if activeTab ~= name then btn.BackgroundColor3 = Theme.control end end)
	btn.MouseButton1Click:Connect(function() selectTab(name) end)
	tabButtons[name] = btn

	local page = Instance.new("Frame")
	page.Name = "Page_" .. name
	page.Size = UDim2.fromScale(1, 1)
	page.BackgroundTransparency = 1
	page.Visible = false
	page.Parent = contentArea
	pages[name] = page
end

local Components = {}

function Components.Button(parent, props)
	local btn = Instance.new("TextButton")
	btn.Name = props.name or "Button"
	btn.Size = props.size or UDim2.new(0, 120, 0, 32)
	btn.BackgroundColor3 = props.accent and Theme.accent or Theme.control
	btn.BorderSizePixel = 0
	btn.Text = props.text or "Button"
	btn.TextColor3 = Theme.text
	btn.TextSize = 13
	btn.Font = Enum.Font.GothamMedium
	btn.AutoButtonColor = false
	btn.Parent = parent
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 6); c.Parent = btn
	local base = btn.BackgroundColor3
	btn.MouseEnter:Connect(function() btn.BackgroundColor3 = props.accent and Theme.accentHi or Theme.controlHi end)
	btn.MouseLeave:Connect(function() btn.BackgroundColor3 = base end)
	btn.MouseButton1Click:Connect(function() if props.onClick then props.onClick(btn) end end)
	return btn
end

function Components.TextBox(parent, props)
	local box = Instance.new("TextBox")
	box.Name = props.name or "TextBox"
	box.Size = props.size or UDim2.new(1, 0, 0, 32)
	box.BackgroundColor3 = Theme.surfaceHi
	box.BorderSizePixel = 0
	box.Text = props.text or ""
	box.PlaceholderText = props.placeholder or "Type..."
	box.PlaceholderColor3 = Theme.textFaint
	box.TextColor3 = Theme.text
	box.TextSize = 13
	box.Font = Enum.Font.Gotham
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.ClearTextOnFocus = false
	box.ClipsDescendants = true
	box.Parent = parent
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 6); c.Parent = box
	local s = Instance.new("UIStroke"); s.Color = Theme.strokeSoft; s.Thickness = 1; s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; s.Parent = box
	local pad = Instance.new("UIPadding"); pad.PaddingLeft = UDim.new(0, 10); pad.PaddingRight = UDim.new(0, 10); pad.Parent = box
	box.Focused:Connect(function() TweenService:Create(s, TweenInfo.new(0.12), { Color = Theme.accent }):Play() end)
	box.FocusLost:Connect(function() TweenService:Create(s, TweenInfo.new(0.12), { Color = Theme.strokeSoft }):Play() end)
	if props.onChanged then
		box:GetPropertyChangedSignal("Text"):Connect(function() props.onChanged(box.Text) end)
	end
	return box
end

function Components.Slider(parent, props)
	local min = props.min or 0
	local max = props.max or 100
	local step = props.step or 1
	local value = props.value or min
	local format = props.format or function(v) return tostring(v) end
	local holder = Instance.new("Frame")
	holder.Name = props.name or "Slider"
	holder.Size = props.size or UDim2.new(1, 0, 0, 44)
	holder.BackgroundTransparency = 1
	holder.Parent = parent

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -60, 0, 16)
	label.BackgroundTransparency = 1
	label.Text = props.label or "Slider"
	label.TextColor3 = Theme.text
	label.TextSize = 13
	label.Font = Enum.Font.Gotham
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = holder

	local valueLabel = Instance.new("TextLabel")
	valueLabel.Size = UDim2.new(0, 60, 0, 16)
	valueLabel.Position = UDim2.new(1, -60, 0, 0)
	valueLabel.BackgroundTransparency = 1
	valueLabel.Text = format(value)
	valueLabel.TextColor3 = Theme.textDim
	valueLabel.TextSize = 12
	valueLabel.Font = Enum.Font.GothamMedium
	valueLabel.TextXAlignment = Enum.TextXAlignment.Right
	valueLabel.Parent = holder

	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, 0, 0, 6)
	track.Position = UDim2.new(0, 0, 0, 28)
	track.BackgroundColor3 = Theme.control
	track.BorderSizePixel = 0
	track.Parent = holder
	local tcc = Instance.new("UICorner"); tcc.CornerRadius = UDim.new(1, 0); tcc.Parent = track

	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(0, 0, 1, 0)
	fill.BackgroundColor3 = Theme.accent
	fill.BorderSizePixel = 0
	fill.Parent = track
	local fc = Instance.new("UICorner"); fc.CornerRadius = UDim.new(1, 0); fc.Parent = fill

	local knob = Instance.new("Frame")
	knob.Size = UDim2.fromOffset(14, 14)
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.new(0, 0, 0.5, 0)
	knob.BackgroundColor3 = Theme.text
	knob.BorderSizePixel = 0
	knob.ZIndex = 2
	knob.Parent = track
	local kc = Instance.new("UICorner"); kc.CornerRadius = UDim.new(1, 0); kc.Parent = knob

	local function setValue(v, fire)
		v = math.clamp(v, min, max)
		if step > 0 then v = math.floor((v - min) / step + 0.5) * step + min end
		value = v
		local alpha = (max > min) and (v - min) / (max - min) or 0
		fill.Size = UDim2.new(alpha, 0, 1, 0)
		knob.Position = UDim2.new(alpha, 0, 0.5, 0)
		valueLabel.Text = format(v)
		if fire and props.onChanged then props.onChanged(v) end
	end
	setValue(value, false)

	local dragging = false
	local function updateFromX(x)
		local absPos = track.AbsolutePosition.X
		local absSize = track.AbsoluteSize.X
		local alpha = math.clamp((x - absPos) / absSize, 0, 1)
		setValue(min + alpha * (max - min), true)
	end
	track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			updateFromX(input.Position.X)
		end
	end)
	UIS.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			updateFromX(input.Position.X)
		end
	end)
	UIS.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
	return holder
end

function Components.Dropdown(parent, props)
	local options = props.options or {}
	local selected = props.value or (options[1] or "")
	local holder = Instance.new("Frame")
	holder.Name = props.name or "Dropdown"
	holder.Size = props.size or UDim2.new(1, 0, 0, 32)
	holder.BackgroundTransparency = 1
	holder.ClipsDescendants = false
	holder.Parent = parent

	local button = Instance.new("TextButton")
	button.Size = UDim2.fromScale(1, 1)
	button.BackgroundColor3 = Theme.surfaceHi
	button.BorderSizePixel = 0
	button.Text = ""
	button.AutoButtonColor = false
	button.Parent = holder
	local bc = Instance.new("UICorner"); bc.CornerRadius = UDim.new(0, 6); bc.Parent = button
	local bs = Instance.new("UIStroke"); bs.Color = Theme.strokeSoft; bs.Thickness = 1; bs.Parent = button

	local selectedLabel = Instance.new("TextLabel")
	selectedLabel.Size = UDim2.new(1, -40, 1, 0)
	selectedLabel.Position = UDim2.fromOffset(10, 0)
	selectedLabel.BackgroundTransparency = 1
	selectedLabel.Text = selected
	selectedLabel.TextColor3 = Theme.text
	selectedLabel.TextSize = 13
	selectedLabel.Font = Enum.Font.Gotham
	selectedLabel.TextXAlignment = Enum.TextXAlignment.Left
	selectedLabel.Parent = button

	local arrow = Instance.new("TextLabel")
	arrow.Size = UDim2.fromOffset(24, 24)
	arrow.Position = UDim2.new(1, -28, 0.5, -12)
	arrow.BackgroundTransparency = 1
	arrow.Text = "▾"
	arrow.TextColor3 = Theme.textDim
	arrow.TextSize = 14
	arrow.Font = Enum.Font.GothamBold
	arrow.Parent = button

	local list = Instance.new("Frame")
	list.Name = "DropdownList_" .. (props.name or "Dropdown")
	list.Size = UDim2.new(0, 0, 0, math.min(#options, 5) * 28 + 8)
	list.BackgroundColor3 = Theme.bgSoft
	list.BorderSizePixel = 0
	list.Visible = false
	list.ZIndex = 101
	list.ClipsDescendants = true
	list.Parent = overlay
	local lc = Instance.new("UICorner"); lc.CornerRadius = UDim.new(0, 6); lc.Parent = list
	local ls = Instance.new("UIStroke"); ls.Color = Theme.stroke; ls.Thickness = 1; ls.Parent = list

	local listScroll = Instance.new("ScrollingFrame")
	listScroll.Size = UDim2.new(1, -8, 1, -8)
	listScroll.Position = UDim2.fromOffset(4, 4)
	listScroll.BackgroundTransparency = 1
	listScroll.BorderSizePixel = 0
	listScroll.ScrollBarThickness = 3
	listScroll.ScrollBarImageColor3 = Theme.stroke
	listScroll.ScrollingDirection = Enum.ScrollingDirection.Y
	listScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	listScroll.ZIndex = 101
	listScroll.Parent = list
	local ll = Instance.new("UIListLayout"); ll.Padding = UDim.new(0, 2); ll.SortOrder = Enum.SortOrder.LayoutOrder; ll.Parent = listScroll

	for i, opt in options do
		local item = Instance.new("TextButton")
		item.Size = UDim2.new(1, 0, 0, 26)
		item.BackgroundColor3 = opt == selected and Theme.controlOn or Theme.control
		item.BorderSizePixel = 0
		item.Text = opt
		item.TextColor3 = Theme.text
		item.TextSize = 12
		item.Font = Enum.Font.Gotham
		item.TextXAlignment = Enum.TextXAlignment.Left
		item.AutoButtonColor = false
		item.LayoutOrder = i
		item.ZIndex = 102
		item.Parent = listScroll
		local ic = Instance.new("UICorner"); ic.CornerRadius = UDim.new(0, 4); ic.Parent = item
		local pad = Instance.new("UIPadding"); pad.PaddingLeft = UDim.new(0, 8); pad.Parent = item
		item.MouseEnter:Connect(function() item.BackgroundColor3 = Theme.controlHi end)
		item.MouseLeave:Connect(function() item.BackgroundColor3 = opt == selected and Theme.controlOn or Theme.control end)
		item.MouseButton1Click:Connect(function()
			selected = opt
			selectedLabel.Text = opt
			list.Visible = false
			for _, other in listScroll:GetChildren() do
				if other:IsA("TextButton") then
					other.BackgroundColor3 = other.Text == opt and Theme.controlOn or Theme.control
				end
			end
			if props.onChanged then props.onChanged(opt) end
		end)
	end

	local function positionList()
		local bAbs = button.AbsolutePosition
		local bSize = button.AbsoluteSize
		local listH = list.Size.Y.Offset
		local screenH = overlay.AbsoluteSize.Y
		local x = bAbs.X
		local y = bAbs.Y + bSize.Y + 4
		if y + listH > screenH - 4 then y = bAbs.Y - listH - 4 end
		list.Position = UDim2.fromOffset(x, y)
		list.Size = UDim2.fromOffset(bSize.X, listH)
	end

	local updateConn = nil
	local function startTracking()
		if updateConn then return end
		updateConn = RunService.RenderStepped:Connect(function()
			if list.Visible then positionList() end
		end)
	end
	local function stopTracking()
		if updateConn then updateConn:Disconnect(); updateConn = nil end
	end

	button.MouseButton1Click:Connect(function()
		list.Visible = not list.Visible
		if list.Visible then positionList(); startTracking()
		else stopTracking() end
	end)

	UIS.InputBegan:Connect(function(input)
		if list.Visible and input.UserInputType == Enum.UserInputType.MouseButton1 then
			local pos = input.Position
			local abs = list.AbsolutePosition
			local size = list.AbsoluteSize
			local insideList = pos.X >= abs.X and pos.X <= abs.X + size.X and pos.Y >= abs.Y and pos.Y <= abs.Y + size.Y
			local bAbs = button.AbsolutePosition
			local bSize = button.AbsoluteSize
			local insideBtn = pos.X >= bAbs.X and pos.X <= bAbs.X + bSize.X and pos.Y >= bAbs.Y and pos.Y <= bAbs.Y + bSize.Y
			if not insideList and not insideBtn then
				list.Visible = false
				stopTracking()
			end
		end
	end)
	return holder
end

function Components.Toggle(parent, props)
	local row = Instance.new("Frame")
	row.Name = props.name or "Toggle"
	row.Size = props.size or UDim2.new(1, 0, 0, 28)
	row.BackgroundTransparency = 1
	row.Parent = parent
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -60, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = props.label or "Toggle"
	lbl.TextColor3 = Theme.text
	lbl.TextSize = 13
	lbl.Font = Enum.Font.Gotham
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = row

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(44, 22)
	btn.Position = UDim2.new(1, -44, 0.5, -11)
	btn.BackgroundColor3 = props.value and Theme.accent or Theme.control
	btn.BorderSizePixel = 0
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.Parent = row
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(1, 0); c.Parent = btn

	local knob = Instance.new("Frame")
	knob.Size = UDim2.fromOffset(16, 16)
	knob.Position = props.value and UDim2.fromOffset(25, 3) or UDim2.fromOffset(3, 3)
	knob.BackgroundColor3 = Theme.text
	knob.BorderSizePixel = 0
	knob.Parent = btn
	local kc = Instance.new("UICorner"); kc.CornerRadius = UDim.new(1, 0); kc.Parent = knob

	local state = props.value and true or false
	btn.MouseButton1Click:Connect(function()
		state = not state
		local targetPos = state and UDim2.fromOffset(25, 3) or UDim2.fromOffset(3, 3)
		local targetColor = state and Theme.accent or Theme.control
		TweenService:Create(knob, TweenInfo.new(0.15, Enum.EasingStyle.Quad), { Position = targetPos }):Play()
		TweenService:Create(btn, TweenInfo.new(0.15, Enum.EasingStyle.Quad), { BackgroundColor3 = targetColor }):Play()
		if props.onChanged then props.onChanged(state) end
	end)
	return btn
end

local function makeScroll(parent)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.stroke
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ElasticBehavior = Enum.ElasticBehavior.Never
	scroll.ClipsDescendants = true
	scroll.Parent = parent
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 10)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = scroll
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 12)
	pad.PaddingTop = UDim.new(0, 12)
	pad.PaddingBottom = UDim.new(0, 12)
	pad.Parent = scroll
	return scroll
end

local function finalizeScroll(scroll)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
end

local statusLabel
local function setStatus(msg)
	if statusLabel then statusLabel.Text = msg end
end

local function refreshStatus()
	local s = Vulns.status()
	local victimStr = ""
	if s.targetMode == "Specific" then
		victimStr = " Victim=" .. tostring(VCFG.VisualTargetName)
	end
	local selfRates = ""
	if GENV.MVSSelfFX and GENV.MVSSelfFX.rates then
		local ok, r = pcall(GENV.MVSSelfFX.rates)
		if ok and r then selfRates = " SelfBurst=" .. tostring(GENV.MVSSelfFXEnabled == true) .. " [" .. tostring(r) .. "]" end
	end
	setStatus(("GunAura=%s KnifeAura=%s KillAll=%s Storm=%s(%s) Target=%s%s GriefAll=%s Neon=%s Duel=%s Stress=%s%s")
		:format(tostring(s.gunAura), tostring(s.knifeAura), tostring(s.killAll),
			tostring(s.visualStorm), tostring(s.visualType), tostring(s.targetMode),
			victimStr, tostring(s.griefEveryone), tostring(VCFG.NeonKnives),
			tostring(GENV.MVSEquippedVisualEnabled == true),
			tostring(GENV.MVSRoleFXEnabled == true),
			selfRates))
end

Vulns.onStatus = function(msg)
	setStatus(msg)
end

local mainPage = pages["Main"]
local mainScroll = makeScroll(mainPage)

statusLabel = Instance.new("TextLabel")
statusLabel.LayoutOrder = 0
statusLabel.Size = UDim2.new(1, 0, 0, 18)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = "Idle."
statusLabel.TextColor3 = Theme.textDim
statusLabel.TextSize = 12
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.Parent = mainScroll

local hlToggle = Components.Toggle(mainScroll, {
	label = "Enemy highlights",
	value = GENV.MVSHighlight,
	size = UDim2.new(1, 0, 0, 28),
	onChanged = function(v)
		GENV.MVSHighlight = v
		saveConfig()
		setStatus("Highlights " .. (v and "ON" or "OFF"))
	end,
})
hlToggle.Parent.LayoutOrder = 1

local noSpreadToggle = Components.Toggle(mainScroll, {
	label = "No spread",
	value = GENV.MVSNoSpread,
	size = UDim2.new(1, 0, 0, 28),
	onChanged = function(v)
		GENV.MVSNoSpread = v
		saveConfig()
		setStatus("No spread " .. (v and "ON" or "OFF"))
	end,
})
noSpreadToggle.Parent.LayoutOrder = 2

local stats = Instance.new("TextLabel")
stats.LayoutOrder = 3
stats.Size = UDim2.new(1, 0, 0, 36)
stats.BackgroundTransparency = 1
stats.Text = "Wallbang shots: 0\nAuto-shoot shots: 0"
stats.TextColor3 = Theme.textDim
stats.TextSize = 12
stats.Font = Enum.Font.Gotham
stats.TextXAlignment = Enum.TextXAlignment.Left
stats.Parent = mainScroll

finalizeScroll(mainScroll)

local aimPage = pages["Aimbot"]
local aimScroll = makeScroll(aimPage)

local silentToggle = Components.Toggle(aimScroll, {
	label = "Silent aim",
	value = GENV.MVSSilentAim,
	size = UDim2.new(1, 0, 0, 28),
	onChanged = function(v)
		GENV.MVSSilentAim = v
		saveConfig()
		setStatus("Silent aim " .. (v and "ON" or "OFF"))
	end,
})
silentToggle.Parent.LayoutOrder = 1

local modeLabel = Instance.new("TextLabel")
modeLabel.LayoutOrder = 2
modeLabel.Size = UDim2.new(1, 0, 0, 16)
modeLabel.BackgroundTransparency = 1
modeLabel.Text = "Silent aim targeting"
modeLabel.TextColor3 = Theme.text
modeLabel.TextSize = 13
modeLabel.Font = Enum.Font.Gotham
modeLabel.TextXAlignment = Enum.TextXAlignment.Left
modeLabel.Parent = aimScroll

local modeDropdown = Components.Dropdown(aimScroll, {
	name = "SilentModeDropdown",
	options = { "closest", "visible", "auto shoot visible" },
	value = GENV.MVSSilentMode,
	size = UDim2.new(1, 0, 0, 32),
	onChanged = function(v)
		GENV.MVSSilentMode = v
		saveConfig()
		setStatus("Mode: " .. v)
	end,
})
modeDropdown.LayoutOrder = 3

local coneSlider = Components.Slider(aimScroll, {
	name = "ConeSlider",
	label = "Silent cone (px)",
	min = 10, max = 400, value = GENV.MVSSilentCone, step = 5,
	format = function(v) return string.format("%d px", math.floor(v)) end,
	size = UDim2.new(1, 0, 0, 44),
	onChanged = function(v)
		GENV.MVSSilentCone = v
		saveConfig()
		setStatus("Cone: " .. math.floor(v) .. " px")
	end,
})
coneSlider.LayoutOrder = 4

local partLabel = Instance.new("TextLabel")
partLabel.LayoutOrder = 5
partLabel.Size = UDim2.new(1, 0, 0, 16)
partLabel.BackgroundTransparency = 1
partLabel.Text = "Aim part"
partLabel.TextColor3 = Theme.text
partLabel.TextSize = 13
partLabel.Font = Enum.Font.Gotham
partLabel.TextXAlignment = Enum.TextXAlignment.Left
partLabel.Parent = aimScroll

local partDropdown = Components.Dropdown(aimScroll, {
	name = "AimPartDropdown",
	options = { "CharacterCenter", "Head", "UpperTorso" },
	value = GENV.MVSSilentPart,
	size = UDim2.new(1, 0, 0, 32),
	onChanged = function(v)
		GENV.MVSSilentPart = v
		saveConfig()
		setStatus("Aim part: " .. v)
	end,
})
partDropdown.LayoutOrder = 6

local autoCooldownSlider = Components.Slider(aimScroll, {
	name = "AutoCooldownSlider",
	label = "Auto shoot cooldown (s)",
	min = 0.1, max = 2.0, value = GENV.MVSAutoShootCooldown, step = 0.05,
	format = function(v) return string.format("%.2f s", v) end,
	size = UDim2.new(1, 0, 0, 44),
	onChanged = function(v)
		GENV.MVSAutoShootCooldown = v
		saveConfig()
		setStatus(string.format("Auto cooldown: %.2f s", v))
	end,
})
autoCooldownSlider.LayoutOrder = 7

finalizeScroll(aimScroll)

local wbPage = pages["Wallbang"]
local wbScroll = makeScroll(wbPage)

local wbToggle = Components.Toggle(wbScroll, {
	label = "Wallbang enabled",
	value = GENV.MVSWallBang,
	size = UDim2.new(1, 0, 0, 28),
	onChanged = function(v)
		GENV.MVSWallBang = v
		saveConfig()
		setStatus("Wallbang " .. (v and "ON" or "OFF"))
	end,
})
wbToggle.Parent.LayoutOrder = 1

local throwLabel = Instance.new("TextLabel")
throwLabel.LayoutOrder = 2
throwLabel.Size = UDim2.new(1, 0, 0, 16)
throwLabel.BackgroundTransparency = 1
throwLabel.Text = "Auto throw radius (studs) — knife target search"
throwLabel.TextColor3 = Theme.text
throwLabel.TextSize = 12
throwLabel.Font = Enum.Font.Gotham
throwLabel.TextXAlignment = Enum.TextXAlignment.Left
throwLabel.Parent = wbScroll

local throwBox = Components.TextBox(wbScroll, {
	name = "ThrowRadiusBox",
	placeholder = "10 - 300",
	text = tostring(GENV.MVSThrowRadius),
	size = UDim2.new(1, 0, 0, 32),
	onChanged = function(text)
		local n = tonumber(text)
		if n then
			n = math.clamp(n, 10, 300)
			GENV.MVSThrowRadius = n
			saveConfig()
			setStatus("Throw radius: " .. n .. " studs")
		end
	end,
})
throwBox.LayoutOrder = 3

local wbRangeSlider = Components.Slider(wbScroll, {
	name = "WallbangRangeSlider",
	label = "Wallbang range (studs)",
	min = 50, max = 500, value = GENV.MVSWallBangRange, step = 10,
	format = function(v) return string.format("%d studs", math.floor(v)) end,
	size = UDim2.new(1, 0, 0, 44),
	onChanged = function(v)
		GENV.MVSWallBangRange = v
		saveConfig()
		setStatus("Wallbang range: " .. math.floor(v) .. " studs")
	end,
})
wbRangeSlider.LayoutOrder = 4

local wbKeyLabel = Instance.new("TextLabel")
wbKeyLabel.LayoutOrder = 5
wbKeyLabel.Size = UDim2.new(1, 0, 0, 16)
wbKeyLabel.BackgroundTransparency = 1
wbKeyLabel.Text = "Wallbang key (single key name, e.g. F, G, H)"
wbKeyLabel.TextColor3 = Theme.text
wbKeyLabel.TextSize = 12
wbKeyLabel.Font = Enum.Font.Gotham
wbKeyLabel.TextXAlignment = Enum.TextXAlignment.Left
wbKeyLabel.Parent = wbScroll

local wbKeyBox = Components.TextBox(wbScroll, {
	name = "WallbangKeyBox",
	placeholder = "F",
	text = GENV.MVSWallBangKey,
	size = UDim2.new(1, 0, 0, 32),
	onChanged = function(text)
		local up = text:upper()
		if Enum.KeyCode[up] then
			GENV.MVSWallBangKey = up
			saveConfig()
			setStatus("Wallbang key: " .. up)
		end
	end,
})
wbKeyBox.LayoutOrder = 6

local wbGunSlider = Components.Slider(wbScroll, {
	name = "WallbangGunSlider",
	label = "Gun wallbang cooldown (s)",
	min = 0.5, max = 5.0, value = GENV.MVSWallBangGun, step = 0.1,
	format = function(v) return string.format("%.1f s", v) end,
	size = UDim2.new(1, 0, 0, 44),
	onChanged = function(v)
		GENV.MVSWallBangGun = v
		saveConfig()
		setStatus(string.format("Gun cooldown: %.1f s", v))
	end,
})
wbGunSlider.LayoutOrder = 7

local wbKnifeSlider = Components.Slider(wbScroll, {
	name = "WallbangKnifeSlider",
	label = "Knife wallbang cooldown (s)",
	min = 0.2, max = 3.0, value = GENV.MVSWallBangKnife, step = 0.05,
	format = function(v) return string.format("%.2f s", v) end,
	size = UDim2.new(1, 0, 0, 44),
	onChanged = function(v)
		GENV.MVSWallBangKnife = v
		saveConfig()
		setStatus(string.format("Knife cooldown: %.2f s", v))
	end,
})
wbKnifeSlider.LayoutOrder = 8

finalizeScroll(wbScroll)

local vulnPage = pages["Vulns"]
local vulnScroll = makeScroll(vulnPage)

local gunAuraToggle = Components.Toggle(vulnScroll, {
	label = "Gun Aura",
	value = VCFG.GunAura,
	size = UDim2.new(1, 0, 0, 28),
	onChanged = function(v)
		Vulns.setGunAura(v)
		GENV.VulnGunAura = v
		saveConfig()
		refreshStatus()
	end,
})
gunAuraToggle.Parent.LayoutOrder = 1

local knifeAuraToggle = Components.Toggle(vulnScroll, {
	label = "Knife Aura",
	value = VCFG.KnifeAura,
	size = UDim2.new(1, 0, 0, 28),
	onChanged = function(v)
		Vulns.setKnifeAura(v)
		GENV.VulnKnifeAura = v
		saveConfig()
		refreshStatus()
	end,
})
knifeAuraToggle.Parent.LayoutOrder = 2

local killAllBtn = Components.Button(vulnScroll, {
	text = "Kill All (role-adaptive)",
	accent = true,
	size = UDim2.new(1, 0, 0, 32),
	onClick = function()
		Vulns.killAll()
		refreshStatus()
	end,
})
killAllBtn.LayoutOrder = 3

local stopAllBtn = Components.Button(vulnScroll, {
	text = "Stop All Vulns",
	size = UDim2.new(1, 0, 0, 32),
	onClick = function()
		Vulns.stopAll()
		VCFG.GunAura = false
		VCFG.KnifeAura = false
		VCFG.VisualStorm = false
		GENV.VulnGunAura = false
		GENV.VulnKnifeAura = false
		GENV.MVSEquippedVisualEnabled = false
		GENV.MVSRoleFXEnabled = false
		GENV.MVSSelfFXEnabled = false
		saveConfig()
		refreshStatus()
	end,
})
stopAllBtn.LayoutOrder = 4

local stormToggle = Components.Toggle(vulnScroll, {
	label = "Visual storm",
	value = VCFG.VisualStorm,
	size = UDim2.new(1, 0, 0, 28),
	onChanged = function(v)
		Vulns.setVisualStorm(v)
		saveConfig()
		refreshStatus()
	end,
})
stormToggle.Parent.LayoutOrder = 5

local nonStopToggle = Components.Toggle(vulnScroll, {
	label = "Visual storm non-stop",
	value = VCFG.VisualNonStop,
	size = UDim2.new(1, 0, 0, 28),
	onChanged = function(v)
		VCFG.VisualNonStop = v
		GENV.VulnVisualNonStop = v
		if VCFG.VisualStorm then
			local dur = tonumber(VCFG.VisualDuration) or 0
			vstate.visualDeadline = (v or dur <= 0) and math.huge or (os.clock() + dur)
		end
		saveConfig()
		refreshStatus()
	end,
})
nonStopToggle.Parent.LayoutOrder = 6

local griefAllToggle = Components.Toggle(vulnScroll, {
	label = "Grief everyone (incl. teammates)",
	value = VCFG.GriefEveryone,
	size = UDim2.new(1, 0, 0, 28),
	onChanged = function(v)
		VCFG.GriefEveryone = v
		GENV.VulnGriefEveryone = v
		saveConfig()
		refreshStatus()
	end,
})
griefAllToggle.Parent.LayoutOrder = 7

local neonToggle = Components.Toggle(vulnScroll, {
	label = "Neon knives",
	value = VCFG.NeonKnives,
	size = UDim2.new(1, 0, 0, 28),
	onChanged = function(v)
		VCFG.NeonKnives = v
		GENV.VulnNeonKnives = v
		saveConfig()
		refreshStatus()
	end,
})
neonToggle.Parent.LayoutOrder = 8

local fakeDuelToggle = Components.Toggle(vulnScroll, {
	label = "Fake Duel (all players)",
	value = GENV.MVSEquippedVisualEnabled == true,
	size = UDim2.new(1, 0, 0, 28),
	onChanged = function(v)
		GENV.VulnFakeDuel = v
		GENV.MVSEquippedVisualEnabled = v
		saveConfig()
		refreshStatus()
	end,
})
fakeDuelToggle.Parent.LayoutOrder = 9

local stressToggle = Components.Toggle(vulnScroll, {
	label = "Stress FX (role-sourced visuals)",
	value = GENV.MVSRoleFXEnabled == true,
	size = UDim2.new(1, 0, 0, 28),
	onChanged = function(v)
		GENV.VulnStressFX = v
		GENV.MVSRoleFXEnabled = v
		saveConfig()
		refreshStatus()
	end,
})
stressToggle.Parent.LayoutOrder = 10

local stressPresetLabel = Instance.new("TextLabel")
stressPresetLabel.LayoutOrder = 11
stressPresetLabel.Size = UDim2.new(1, 0, 0, 16)
stressPresetLabel.BackgroundTransparency = 1
stressPresetLabel.Text = "Stress FX preset"
stressPresetLabel.TextColor3 = Theme.text
stressPresetLabel.TextSize = 12
stressPresetLabel.Font = Enum.Font.Gotham
stressPresetLabel.TextXAlignment = Enum.TextXAlignment.Left
stressPresetLabel.Parent = vulnScroll

local stressPresetDropdown = Components.Dropdown(vulnScroll, {
	name = "StressPresetDropdown",
	options = { "low", "med", "high", "max" },
	value = GENV.VulnStressPreset or "max",
	size = UDim2.new(1, 0, 0, 32),
	onChanged = function(v)
		GENV.VulnStressPreset = v
		local presets = {
			low = { bullet = 0.08, knife = 0.12 },
			med = { bullet = 0.03, knife = 0.05 },
			high = { bullet = 0.012, knife = 0.02 },
			max = { bullet = 0.006, knife = 0.012 },
		}
		local p = presets[v]
		if p then
			GENV.MVSRoleFXKnifeInterval = p.knife
			GENV.MVSRoleFXTracerInterval = p.bullet
			GENV.VulnStressKnifeInterval = p.knife
			GENV.VulnStressTracerInterval = p.bullet
		end
		saveConfig()
		refreshStatus()
	end,
})
stressPresetDropdown.LayoutOrder = 12

local stressKnifeLabel = Instance.new("TextLabel")
stressKnifeLabel.LayoutOrder = 13
stressKnifeLabel.Size = UDim2.new(1, 0, 0, 16)
stressKnifeLabel.BackgroundTransparency = 1
stressKnifeLabel.Text = "Knife interval (s, lower=faster)"
stressKnifeLabel.TextColor3 = Theme.text
stressKnifeLabel.TextSize = 12
stressKnifeLabel.Font = Enum.Font.Gotham
stressKnifeLabel.TextXAlignment = Enum.TextXAlignment.Left
stressKnifeLabel.Parent = vulnScroll

local stressKnifeBox = Components.TextBox(vulnScroll, {
	name = "StressKnifeIntervalBox",
	placeholder = "0.012",
	text = tostring(GENV.VulnStressKnifeInterval or 0.012),
	size = UDim2.new(1, 0, 0, 32),
	onChanged = function(text)
		local n = tonumber(text)
		if n then
			n = math.clamp(n, 0.001, 1.0)
			GENV.VulnStressKnifeInterval = n
			GENV.MVSRoleFXKnifeInterval = n
			saveConfig()
			refreshStatus()
		end
	end,
})
stressKnifeBox.LayoutOrder = 14

local stressTracerLabel = Instance.new("TextLabel")
stressTracerLabel.LayoutOrder = 15
stressTracerLabel.Size = UDim2.new(1, 0, 0, 16)
stressTracerLabel.BackgroundTransparency = 1
stressTracerLabel.Text = "Tracer interval (s, lower=faster)"
stressTracerLabel.TextColor3 = Theme.text
stressTracerLabel.TextSize = 12
stressTracerLabel.Font = Enum.Font.Gotham
stressTracerLabel.TextXAlignment = Enum.TextXAlignment.Left
stressTracerLabel.Parent = vulnScroll

local stressTracerBox = Components.TextBox(vulnScroll, {
	name = "StressTracerIntervalBox",
	placeholder = "0.006",
	text = tostring(GENV.VulnStressTracerInterval or 0.006),
	size = UDim2.new(1, 0, 0, 32),
	onChanged = function(text)
		local n = tonumber(text)
		if n then
			n = math.clamp(n, 0.001, 1.0)
			GENV.VulnStressTracerInterval = n
			GENV.MVSRoleFXTracerInterval = n
			saveConfig()
			refreshStatus()
		end
	end,
})
stressTracerBox.LayoutOrder = 16

local selfBurstToggle = Components.Toggle(vulnScroll, {
	label = "Self Burst (own gun tip)",
	value = GENV.MVSSelfFXEnabled == true,
	size = UDim2.new(1, 0, 0, 28),
	onChanged = function(v)
		GENV.VulnSelfBurst = v
		GENV.MVSSelfFXEnabled = v
		saveConfig()
		refreshStatus()
	end,
})
selfBurstToggle.Parent.LayoutOrder = 17

local selfBurstLabel = Instance.new("TextLabel")
selfBurstLabel.LayoutOrder = 18
selfBurstLabel.Size = UDim2.new(1, 0, 0, 16)
selfBurstLabel.BackgroundTransparency = 1
selfBurstLabel.Text = "Knives per burst (1-100)"
selfBurstLabel.TextColor3 = Theme.text
selfBurstLabel.TextSize = 12
selfBurstLabel.Font = Enum.Font.Gotham
selfBurstLabel.TextXAlignment = Enum.TextXAlignment.Left
selfBurstLabel.Parent = vulnScroll

local selfBurstBox = Components.TextBox(vulnScroll, {
	name = "SelfBurstKnivesBox",
	placeholder = "60",
	text = tostring(GENV.VulnSelfKnifeBurst or 60),
	size = UDim2.new(1, 0, 0, 32),
	onChanged = function(text)
		local n = tonumber(text)
		if n then
			n = math.clamp(math.floor(n), 1, 100)
			GENV.VulnSelfKnifeBurst = n
			GENV.MVSSelfFXKnifeBurst = n
			saveConfig()
			refreshStatus()
		end
	end,
})
selfBurstBox.LayoutOrder = 19

local selfKnifeIntLabel = Instance.new("TextLabel")
selfKnifeIntLabel.LayoutOrder = 20
selfKnifeIntLabel.Size = UDim2.new(1, 0, 0, 16)
selfKnifeIntLabel.BackgroundTransparency = 1
selfKnifeIntLabel.Text = "Burst interval (s, >= 0.02)"
selfKnifeIntLabel.TextColor3 = Theme.text
selfKnifeIntLabel.TextSize = 12
selfKnifeIntLabel.Font = Enum.Font.Gotham
selfKnifeIntLabel.TextXAlignment = Enum.TextXAlignment.Left
selfKnifeIntLabel.Parent = vulnScroll

local selfKnifeIntBox = Components.TextBox(vulnScroll, {
	name = "SelfKnifeIntervalBox",
	placeholder = "0.2",
	text = tostring(GENV.VulnSelfKnifeInterval or 0.2),
	size = UDim2.new(1, 0, 0, 32),
	onChanged = function(text)
		local n = tonumber(text)
		if n then
			n = math.max(n, 0.02)
			GENV.VulnSelfKnifeInterval = n
			GENV.MVSSelfFXKnifeInterval = n
			saveConfig()
			refreshStatus()
		end
	end,
})
selfKnifeIntBox.LayoutOrder = 21

local selfTracerIntLabel = Instance.new("TextLabel")
selfTracerIntLabel.LayoutOrder = 22
selfTracerIntLabel.Size = UDim2.new(1, 0, 0, 16)
selfTracerIntLabel.BackgroundTransparency = 1
selfTracerIntLabel.Text = "Tracer interval (s, >= 0.005)"
selfTracerIntLabel.TextColor3 = Theme.text
selfTracerIntLabel.TextSize = 12
selfTracerIntLabel.Font = Enum.Font.Gotham
selfTracerIntLabel.TextXAlignment = Enum.TextXAlignment.Left
selfTracerIntLabel.Parent = vulnScroll

local selfTracerIntBox = Components.TextBox(vulnScroll, {
	name = "SelfTracerIntervalBox",
	placeholder = "0.02",
	text = tostring(GENV.VulnSelfTracerInterval or 0.02),
	size = UDim2.new(1, 0, 0, 32),
	onChanged = function(text)
		local n = tonumber(text)
		if n then
			n = math.max(n, 0.005)
			GENV.VulnSelfTracerInterval = n
			GENV.MVSSelfFXTracerInterval = n
			saveConfig()
			refreshStatus()
		end
	end,
})
selfTracerIntBox.LayoutOrder = 23

local vtypeLabel = Instance.new("TextLabel")
vtypeLabel.LayoutOrder = 24
vtypeLabel.Size = UDim2.new(1, 0, 0, 16)
vtypeLabel.BackgroundTransparency = 1
vtypeLabel.Text = "Visual type"
vtypeLabel.TextColor3 = Theme.text
vtypeLabel.TextSize = 12
vtypeLabel.Font = Enum.Font.Gotham
vtypeLabel.TextXAlignment = Enum.TextXAlignment.Left
vtypeLabel.Parent = vulnScroll

local vtypeDropdown = Components.Dropdown(vulnScroll, {
	name = "VisualTypeDropdown",
	options = { "Gun", "Knife", "Combo" },
	value = VCFG.VisualType,
	size = UDim2.new(1, 0, 0, 32),
	onChanged = function(v)
		VCFG.VisualType = v
		GENV.VulnVisualType = v
		saveConfig()
		refreshStatus()
	end,
})
vtypeDropdown.LayoutOrder = 25

local vtargetLabel = Instance.new("TextLabel")
vtargetLabel.LayoutOrder = 26
vtargetLabel.Size = UDim2.new(1, 0, 0, 16)
vtargetLabel.BackgroundTransparency = 1
vtargetLabel.Text = "Visual target"
vtargetLabel.TextColor3 = Theme.text
vtargetLabel.TextSize = 12
vtargetLabel.Font = Enum.Font.Gotham
vtargetLabel.TextXAlignment = Enum.TextXAlignment.Left
vtargetLabel.Parent = vulnScroll

local vtargetDropdown = Components.Dropdown(vulnScroll, {
	name = "VisualTargetDropdown",
	options = { "NearestEnemy", "Everyone", "Specific" },
	value = VCFG.VisualTargetMode,
	size = UDim2.new(1, 0, 0, 32),
	onChanged = function(v)
		VCFG.VisualTargetMode = v
		GENV.VulnVisualTargetMode = v
		saveConfig()
		refreshStatus()
	end,
})
vtargetDropdown.LayoutOrder = 27

local targetSpecificLabel = Instance.new("TextLabel")
targetSpecificLabel.LayoutOrder = 28
targetSpecificLabel.Size = UDim2.new(1, 0, 0, 16)
targetSpecificLabel.BackgroundTransparency = 1
targetSpecificLabel.Text = "Specific victim"
targetSpecificLabel.TextColor3 = Theme.text
targetSpecificLabel.TextSize = 12
targetSpecificLabel.Font = Enum.Font.Gotham
targetSpecificLabel.TextXAlignment = Enum.TextXAlignment.Left
targetSpecificLabel.Parent = vulnScroll

local function playerNames()
	local names = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= lp then table.insert(names, p.Name) end
	end
	table.sort(names)
	return names
end

local specificDropdown
local function rebuildSpecificDropdown()
	local names = playerNames()
	local current = VCFG.VisualTargetName or ""
	if current == "" or not table.find(names, current) then
		current = names[1] or ""
		VCFG.VisualTargetName = current
		GENV.VulnVisualTargetName = current
	end
	if specificDropdown and specificDropdown.Parent then
		specificDropdown:Destroy()
	end
	specificDropdown = Components.Dropdown(vulnScroll, {
		name = "SpecificVictimDropdown",
		options = (#names > 0) and names or { "(no players)" },
		value = current ~= "" and current or "(no players)",
		size = UDim2.new(1, 0, 0, 32),
		onChanged = function(v)
			if v == "(no players)" then return end
			VCFG.VisualTargetName = v
			GENV.VulnVisualTargetName = v
			saveConfig()
			refreshStatus()
		end,
	})
	specificDropdown.LayoutOrder = 29
end

rebuildSpecificDropdown()
Players.PlayerAdded:Connect(function() task.defer(rebuildSpecificDropdown) end)
Players.PlayerRemoving:Connect(function() task.defer(rebuildSpecificDropdown) end)

local durationLabel = Instance.new("TextLabel")
durationLabel.LayoutOrder = 30
durationLabel.Size = UDim2.new(1, 0, 0, 16)
durationLabel.BackgroundTransparency = 1
durationLabel.Text = "Duration (s, ignored if non-stop)"
durationLabel.TextColor3 = Theme.text
durationLabel.TextSize = 12
durationLabel.Font = Enum.Font.Gotham
durationLabel.TextXAlignment = Enum.TextXAlignment.Left
durationLabel.Parent = vulnScroll

local durationBox = Components.TextBox(vulnScroll, {
	name = "DurationBox",
	placeholder = "10",
	text = tostring(VCFG.VisualDuration),
	size = UDim2.new(1, 0, 0, 32),
	onChanged = function(text)
		local n = tonumber(text)
		if n then
			n = math.clamp(n, 0, 3600)
			VCFG.VisualDuration = n
			GENV.VulnVisualDuration = n
			if VCFG.VisualStorm and not VCFG.VisualNonStop then
				vstate.visualDeadline = n <= 0 and math.huge or (os.clock() + n)
			end
			saveConfig()
			refreshStatus()
		end
	end,
})
durationBox.LayoutOrder = 31

local fakeSkyBtn = Components.Button(vulnScroll, {
	text = "Fake Tracer (Sky)",
	size = UDim2.new(1, 0, 0, 32),
	onClick = function()
		Vulns.fakeTracerSky()
		refreshStatus()
	end,
})
fakeSkyBtn.LayoutOrder = 32

local fakeBehindBtn = Components.Button(vulnScroll, {
	text = "Fake Tracer (Behind)",
	size = UDim2.new(1, 0, 0, 32),
	onClick = function()
		Vulns.fakeTracerBehind()
		refreshStatus()
	end,
})
fakeBehindBtn.LayoutOrder = 33

local knifeRingBtn = Components.Button(vulnScroll, {
	text = "Knife Ring",
	size = UDim2.new(1, 0, 0, 32),
	onClick = function()
		Vulns.knifeRing()
		refreshStatus()
	end,
})
knifeRingBtn.LayoutOrder = 34

local knifeSoundBtn = Components.Button(vulnScroll, {
	text = "Knife Sound Spam",
	size = UDim2.new(1, 0, 0, 32),
	onClick = function()
		Vulns.knifeSoundSpam()
		refreshStatus()
	end,
})
knifeSoundBtn.LayoutOrder = 35

finalizeScroll(vulnScroll)

local settingsPage = pages["Settings"]
local settingsScroll = makeScroll(settingsPage)

local roleToggle = Components.Toggle(settingsScroll, {
	label = "Highlight enemy role only",
	value = GENV.MVSHighlightRole,
	size = UDim2.new(1, 0, 0, 28),
	onChanged = function(v)
		GENV.MVSHighlightRole = v
		saveConfig()
		setStatus("Highlight role-only " .. (v and "ON" or "OFF"))
	end,
})
roleToggle.Parent.LayoutOrder = 1

local resetBtn = Components.Button(settingsScroll, {
	text = "Reset config to defaults",
	size = UDim2.new(1, 0, 0, 32),
	onClick = function()
		for k, v in pairs(DEFAULTS) do GENV[k] = v end
		saveConfig()
		setStatus("Config reset. Re-exec to apply UI state.")
	end,
})
resetBtn.LayoutOrder = 2

local info = Instance.new("TextLabel")
info.LayoutOrder = 3
info.Size = UDim2.new(1, 0, 0, 80)
info.BackgroundTransparency = 1
info.Text = "Left Ctrl — hide/show this panel\nF (default) — wallbang\nTarget: Murderers vs Sheriffs\nPlace 5154858502"
info.TextColor3 = Theme.textDim
info.TextSize = 12
info.Font = Enum.Font.Gotham
info.TextXAlignment = Enum.TextXAlignment.Left
info.TextYAlignment = Enum.TextYAlignment.Top
info.Parent = settingsScroll

finalizeScroll(settingsScroll)

task.spawn(function()
	while screenGui.Parent do
		pcall(function()
			stats.Text = ("Wallbang shots: %d\nAuto-shoot shots: %d"):format(wallbangShots, autoShootShots)
		end)
		task.wait(0.25)
	end
end)

local guiVisible = true
local function isTextInputFocused()
	local focused = UIS:GetFocusedTextBox()
	return focused ~= nil
end

UIS.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end
	if input.KeyCode == Enum.KeyCode.LeftControl then
		if isTextInputFocused() then return end
		guiVisible = not guiVisible
		screenGui.Enabled = guiVisible
	end
end)

local dragging = false
local dragStart
local startPos

titleBar.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		dragStart = input.Position
		startPos = root.Position
	end
end)

UIS.InputChanged:Connect(function(input)
	if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local delta = input.Position - dragStart
		root.Position = UDim2.new(
			startPos.X.Scale, startPos.X.Offset + delta.X,
			startPos.Y.Scale, startPos.Y.Offset + delta.Y
		)
	end
end)

UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)

closeBtn.MouseEnter:Connect(function() closeBtn.BackgroundColor3 = Theme.danger end)
closeBtn.MouseLeave:Connect(function() closeBtn.BackgroundColor3 = Theme.control end)
closeBtn.MouseButton1Click:Connect(function()
	saveConfig()
	stopSuite()
	Vulns.stopAll()
	GENV.MVSEquippedVisualEnabled = false
	GENV.MVSRoleFXEnabled = false
	GENV.MVSSelfFXEnabled = false
	overlay:Destroy()
	local info = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(root, info, {
		Size = UDim2.fromOffset(0, 0),
		Position = UDim2.new(root.Position.X.Scale, root.Position.X.Offset + 200, root.Position.Y.Scale, root.Position.Y.Offset + 150),
	}):Play()
	task.wait(0.16)
	screenGui:Destroy()
end)

selectTab("Main")
startSuite()
setStatus("Ready. Left Ctrl toggles panel.")

return screenGui