-- MatchService (ModuleScript)
-- Local no Studio: ServerScriptService > Services > MatchService
-- Roda em: servidor
-- Depende de: MatchConfig (ReplicatedStorage > Modules), CharacterService,
--             CombatService (evento Eliminated), RemoteEvent MatchEnded,
--             Workspace > Maps > Nexus > SpawnsAzul / SpawnsVermelho
-- Usado por: Main (chama Init)
--
-- Controla a partida de Team Deathmatch:
--   * cria os dois times e distribui os jogadores (sempre no time com menos gente);
--   * faz o spawn de cada jogador, com o corpo padronizado do CharacterService;
--   * conta eliminações (placar do time e Kills/Deaths de cada jogador);
--   * respawn 3 s depois de morrer;
--   * ciclo: Esperando -> Contagem -> Valendo -> Resultado -> Esperando...
--
-- COMO O CLIENTE FICA SABENDO DO ESTADO
-- O servidor grava o estado em atributos de ReplicatedStorage > MatchState
-- (State, BlueScore, RedScore, EndTime, Countdown). Atributos são replicados
-- automaticamente pelo Roblox, então não precisamos de RemoteEvent para isso.
-- Só o resultado final vai por RemoteEvent (MatchEnded), porque é uma tabela.
--
-- O tempo usa workspace:GetServerTimeNow(), que é o mesmo relógio no servidor
-- e em todos os clientes. Assim o timer mostra o mesmo valor para todo mundo.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Teams = game:GetService("Teams")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local MatchConfig = require(Modules:WaitForChild("MatchConfig"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local MatchEnded = Remotes:WaitForChild("MatchEnded")
local MatchState = ReplicatedStorage:WaitForChild("MatchState")

local States = MatchConfig.States

local MatchService = {}

local CharacterService
local CombatService

local teamInfoByTeam = {} -- [Team] = tabela de MatchConfig.Teams
local teamByKey = {} -- ["Blue"] = Team
local scores = {} -- ["Blue"] = número
local matchOver = false

-- ===================================================================
-- Estado publicado para os clientes
-- ===================================================================

local function setState(state)
	MatchState:SetAttribute("State", state)
end

local function getState()
	return MatchState:GetAttribute("State")
end

local function publishScores()
	MatchState:SetAttribute("BlueScore", scores.Blue)
	MatchState:SetAttribute("RedScore", scores.Red)
end

-- ===================================================================
-- Times e spawns
-- ===================================================================

local function createTeams()
	for _, info in ipairs(MatchConfig.Teams) do
		local team = Instance.new("Team")
		team.Name = info.Name
		team.TeamColor = info.BrickColor
		team.AutoAssignable = false -- quem escolhe o time é o MatchService
		team.Parent = Teams
		teamInfoByTeam[team] = info
		teamByKey[info.Key] = team
		scores[info.Key] = 0
	end
end

-- Liga cada SpawnLocation do mapa ao seu time. O Roblox então faz o jogador
-- nascer automaticamente num spawn com a mesma TeamColor do time dele.
local function setupSpawns()
	local map = Workspace:WaitForChild("Maps"):WaitForChild("Nexus")
	for _, info in ipairs(MatchConfig.Teams) do
		local folder = map:WaitForChild(info.SpawnFolder)
		for _, spawn in ipairs(folder:GetChildren()) do
			if spawn:IsA("SpawnLocation") then
				spawn.Neutral = false
				spawn.TeamColor = info.BrickColor
				spawn.AllowTeamChangeOnTouch = false
				spawn.Color = info.Accent
			end
		end
	end
end

-- Coloca o jogador no time com menos gente (empate: Azul).
local function assignTeam(player)
	local blue, red = teamByKey.Blue, teamByKey.Red
	local blueCount = #blue:GetPlayers()
	local redCount = #red:GetPlayers()
	if player.Team == blue then
		blueCount = blueCount - 1
	elseif player.Team == red then
		redCount = redCount - 1
	end
	player.Team = (redCount < blueCount) and red or blue
end

-- Faz o jogador nascer (ou renascer) com o corpo padronizado do time dele.
local function spawnPlayer(player)
	if player.Parent ~= Players then
		return -- saiu do jogo
	end
	local info = teamInfoByTeam[player.Team] or MatchConfig.Teams[1]
	local description = CharacterService.BuildDescription(info)
	-- LoadCharacterWithHumanoidDescription espera (yield) até o personagem
	-- existir, então rodamos em outra "thread" para não travar quem chamou.
	task.spawn(function()
		local ok, err = pcall(function()
			player:LoadCharacterWithHumanoidDescription(description)
		end)
		if not ok then
			warn("[MatchService] Falha ao criar personagem de " .. player.Name .. ": " .. tostring(err))
		end
	end)
end

-- ===================================================================
-- Estatísticas (leaderstats aparecem na lista de jogadores do Roblox)
-- ===================================================================

local function createLeaderstats(player)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats" -- este nome exato faz o Roblox mostrar na lista
	-- A pasta entra no jogador ANTES dos valores: a lista do Roblox mostra as
	-- colunas na ordem em que chegam, e assim Kills vem sempre primeiro.
	stats.Parent = player
	local kills = Instance.new("IntValue")
	kills.Name = "Kills"
	-- IsPrimary faz a lista ordenar os jogadores por Kills.
	local primary = Instance.new("BoolValue")
	primary.Name = "IsPrimary"
	primary.Value = true
	primary.Parent = kills
	kills.Parent = stats
	local deaths = Instance.new("IntValue")
	deaths.Name = "Deaths"
	deaths.Parent = stats
end

local function addStat(player, statName)
	local stats = player:FindFirstChild("leaderstats")
	local value = stats and stats:FindFirstChild(statName)
	if value then
		value.Value = value.Value + 1
	end
end

local function resetStats()
	for _, player in ipairs(Players:GetPlayers()) do
		local stats = player:FindFirstChild("leaderstats")
		if stats then
			stats.Kills.Value = 0
			stats.Deaths.Value = 0
		end
	end
end

-- ===================================================================
-- Fim da partida
-- ===================================================================

local function buildSummary(winnerKey)
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local stats = player:FindFirstChild("leaderstats")
		local info = teamInfoByTeam[player.Team]
		table.insert(list, {
			Name = player.DisplayName,
			UserId = player.UserId,
			TeamKey = info and info.Key or "",
			Kills = stats and stats.Kills.Value or 0,
			Deaths = stats and stats.Deaths.Value or 0,
		})
	end
	-- Mais eliminações primeiro; empate: menos mortes primeiro.
	table.sort(list, function(a, b)
		if a.Kills ~= b.Kills then
			return a.Kills > b.Kills
		end
		return a.Deaths < b.Deaths
	end)
	return {
		Winner = winnerKey, -- "Blue", "Red" ou "Draw"
		BlueScore = scores.Blue,
		RedScore = scores.Red,
		Players = list,
	}
end

local function endMatch()
	if getState() ~= States.InProgress then
		return
	end
	matchOver = true
	local winner = "Draw"
	if scores.Blue > scores.Red then
		winner = "Blue"
	elseif scores.Red > scores.Blue then
		winner = "Red"
	end
	setState(States.Ended)
	MatchEnded:FireAllClients(buildSummary(winner))
	print(string.format("[MatchService] Fim: Azul %d x %d Vermelho (%s)", scores.Blue, scores.Red, winner))
end

-- ===================================================================
-- Eliminações
-- ===================================================================

local function onEliminated(killer, victim)
	addStat(victim, "Deaths")

	local state = getState()
	if killer and killer ~= victim then
		addStat(killer, "Kills")
		local info = teamInfoByTeam[killer.Team]
		if state == States.InProgress and info and killer.Team ~= victim.Team then
			scores[info.Key] = scores[info.Key] + 1
			publishScores()
			if scores[info.Key] >= MatchConfig.KillsToWin then
				endMatch()
			end
		end
	end

	-- Respawn depois de RespawnTime, a não ser que a partida tenha acabado
	-- (no fim, todo mundo renasce junto quando a próxima começar).
	task.delay(MatchConfig.RespawnTime, function()
		if getState() ~= States.Ended then
			spawnPlayer(victim)
		end
	end)
end

-- ===================================================================
-- Ciclo da partida
-- ===================================================================

local function respawnEveryone()
	for _, player in ipairs(Players:GetPlayers()) do
		spawnPlayer(player)
	end
end

local function rebalanceTeams()
	-- Reorganiza do zero para equilibrar quem entrou e saiu.
	local list = Players:GetPlayers()
	for i, player in ipairs(list) do
		player.Team = (i % 2 == 1) and teamByKey.Blue or teamByKey.Red
	end
end

local function runMatchLoop()
	while true do
		-- 1. Esperando jogadores. Dá para treinar, mas nada conta.
		setState(States.Waiting)
		while #Players:GetPlayers() < MatchConfig.MinPlayers do
			task.wait(1)
		end

		-- 2. Contagem regressiva (volta a esperar se alguém sair).
		setState(States.Countdown)
		local cancelled = false
		for remaining = MatchConfig.CountdownTime, 1, -1 do
			MatchState:SetAttribute("Countdown", remaining)
			task.wait(1)
			if #Players:GetPlayers() < MatchConfig.MinPlayers then
				cancelled = true
				break
			end
		end

		if not cancelled then
			-- 3. Começa: zera tudo e todo mundo renasce na base do time.
			scores.Blue = 0
			scores.Red = 0
			publishScores()
			resetStats()
			rebalanceTeams()
			matchOver = false
			MatchState:SetAttribute("EndTime", Workspace:GetServerTimeNow() + MatchConfig.MatchDuration)
			setState(States.InProgress)
			respawnEveryone()

			-- Acaba por tempo ou quando um time chega a KillsToWin (endMatch).
			while not matchOver do
				if Workspace:GetServerTimeNow() >= MatchState:GetAttribute("EndTime") then
					endMatch()
				end
				task.wait(0.25)
			end

			-- 4. Tela de resultado; depois tudo recomeça.
			task.wait(MatchConfig.ResultsTime)
			respawnEveryone()
		end
	end
end

-- ===================================================================
-- Inicialização
-- ===================================================================

local function onPlayerAdded(player)
	createLeaderstats(player)
	assignTeam(player)
	spawnPlayer(player)
end

function MatchService.Init(characterService, combatService)
	CharacterService = characterService
	CombatService = combatService

	-- Nós controlamos quando cada jogador nasce (time, corpo, respawn).
	Players.CharacterAutoLoads = false

	createTeams()
	setupSpawns()
	scores.Blue = 0
	scores.Red = 0
	publishScores()
	setState(States.Waiting)

	-- Visual do time em cada personagem que nascer.
	local function watchCharacters(player)
		player.CharacterAdded:Connect(function(character)
			local info = teamInfoByTeam[player.Team] or MatchConfig.Teams[1]
			CharacterService.Decorate(character, info)
		end)
	end

	Players.PlayerAdded:Connect(function(player)
		watchCharacters(player)
		onPlayerAdded(player)
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		watchCharacters(player)
		onPlayerAdded(player)
	end

	CombatService.Eliminated:Connect(onEliminated)

	task.spawn(runMatchLoop)
end

-- Usado pelo WeaponService: no fim da partida ninguém atira.
function MatchService.IsCombatEnabled()
	return getState() ~= States.Ended
end

return MatchService
