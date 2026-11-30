-- MatchController (ModuleScript)
-- Local no Studio: StarterPlayer > StarterPlayerScripts > Controllers > MatchController
-- Roda em: cliente
-- Depende de: MatchConfig (ReplicatedStorage > Modules), ReplicatedStorage > MatchState,
--             RemoteEvent MatchEnded
-- Usado por: ClientMain
--
-- Mostra a partida na tela:
--   * Topo: placar Azul x Vermelho, timer e o estado ("Aguardando jogadores",
--     "Começa em 3").
--   * Tela de resultado quando a partida termina: vencedor, placar, seu
--     desempenho e o top 5.
--
-- Este controller só LÊ. O estado vem dos atributos de MatchState, que o
-- MatchService grava no servidor e o Roblox replica sozinho.
-- A lista de jogadores com Kills e Deaths (Tab no PC) é a nativa do Roblox,
-- alimentada pelos leaderstats que o servidor cria.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local MatchConfig = require(Modules:WaitForChild("MatchConfig"))
local MatchState = ReplicatedStorage:WaitForChild("MatchState")
local MatchEnded = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("MatchEnded")

local States = MatchConfig.States
local player = Players.LocalPlayer

local COLOR_TEXT = Color3.fromRGB(235, 240, 255)
local COLOR_MUTED = Color3.fromRGB(150, 160, 190)
local COLOR_PANEL = Color3.fromRGB(12, 14, 24)

local TEAM_COLORS = {}
local TEAM_NAMES = {}
for _, info in ipairs(MatchConfig.Teams) do
	TEAM_COLORS[info.Key] = info.Accent
	TEAM_NAMES[info.Key] = info.Name
end

local MatchController = {}

local ui -- elementos do HUD

local function create(className, props, parent)
	local inst = Instance.new(className)
	for key, value in pairs(props) do
		inst[key] = value
	end
	inst.Parent = parent
	return inst
end

local function label(props, parent)
	local base = {
		BackgroundTransparency = 1,
		TextColor3 = COLOR_TEXT,
		Font = Enum.Font.GothamBold,
		TextSize = 16,
	}
	for key, value in pairs(props) do
		base[key] = value
	end
	return create("TextLabel", base, parent)
end

-- ===================================================================
-- Construção da interface
-- ===================================================================

local function buildTopBar(screen)
	local bar = create("Frame", {
		Name = "ScoreBar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.fromOffset(300, 44),
		BackgroundColor3 = COLOR_PANEL,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
	}, screen)
	create("UICorner", { CornerRadius = UDim.new(0, 8) }, bar)

	local blue = label({
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(0, 80, 1, 0),
		Text = "0",
		TextColor3 = TEAM_COLORS.Blue,
		Font = Enum.Font.GothamBlack,
		TextSize = 28,
	}, bar)
	local red = label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 0),
		Size = UDim2.new(0, 80, 1, 0),
		Text = "0",
		TextColor3 = TEAM_COLORS.Red,
		Font = Enum.Font.GothamBlack,
		TextSize = 28,
	}, bar)
	local timer = label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 2),
		Size = UDim2.new(0, 120, 0, 26),
		Text = "5:00",
		TextSize = 22,
	}, bar)
	local goal = label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 26),
		Size = UDim2.new(0, 140, 0, 14),
		Text = "PRIMEIRO A " .. MatchConfig.KillsToWin,
		TextColor3 = COLOR_MUTED,
		TextSize = 11,
	}, bar)

	local status = label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 58),
		Size = UDim2.fromOffset(400, 24),
		Text = "",
		TextSize = 18,
		TextStrokeTransparency = 0.5,
	}, screen)

	return { Blue = blue, Red = red, Timer = timer, Goal = goal, Status = status }
end

local function buildResults(screen)
	local overlay = create("Frame", {
		Name = "Results",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(5, 6, 12),
		BackgroundTransparency = 0.25,
		Visible = false,
		ZIndex = 10,
	}, screen)

	local title = label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.12, 0),
		Size = UDim2.fromOffset(600, 60),
		Font = Enum.Font.GothamBlack,
		TextSize = 48,
		ZIndex = 11,
	}, overlay)
	local score = label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.12, 64),
		Size = UDim2.fromOffset(600, 30),
		TextSize = 24,
		ZIndex = 11,
	}, overlay)
	local mine = label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.12, 104),
		Size = UDim2.fromOffset(600, 24),
		TextColor3 = COLOR_MUTED,
		TextSize = 18,
		ZIndex = 11,
	}, overlay)

	local list = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.12, 146),
		Size = UDim2.fromOffset(360, 5 * 30),
		BackgroundTransparency = 1,
		ZIndex = 11,
	}, overlay)
	create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }, list)

	local footer = label({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0.92, 0),
		Size = UDim2.fromOffset(500, 24),
		TextColor3 = COLOR_MUTED,
		TextSize = 16,
		Text = "Próxima partida em instantes",
		ZIndex = 11,
	}, overlay)

	return { Frame = overlay, Title = title, Score = score, Mine = mine, List = list, Footer = footer }
end

-- ===================================================================
-- Atualização
-- ===================================================================

local function formatTime(seconds)
	seconds = math.max(0, math.floor(seconds + 0.5))
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function updateTopBar()
	local state = MatchState:GetAttribute("State")
	ui.Top.Blue.Text = tostring(MatchState:GetAttribute("BlueScore") or 0)
	ui.Top.Red.Text = tostring(MatchState:GetAttribute("RedScore") or 0)

	if state == States.InProgress then
		local endTime = MatchState:GetAttribute("EndTime") or 0
		ui.Top.Timer.Text = formatTime(endTime - Workspace:GetServerTimeNow())
		ui.Top.Status.Text = ""
	elseif state == States.Countdown then
		ui.Top.Timer.Text = formatTime(MatchConfig.MatchDuration)
		ui.Top.Status.Text = "Começa em " .. tostring(MatchState:GetAttribute("Countdown") or "")
	elseif state == States.Waiting then
		ui.Top.Timer.Text = formatTime(MatchConfig.MatchDuration)
		ui.Top.Status.Text = "Aguardando jogadores (treino livre)"
	elseif state == States.Ended then
		ui.Top.Timer.Text = "0:00"
		ui.Top.Status.Text = ""
	end

	-- A tela de resultado some quando a próxima partida começa.
	if state ~= States.Ended and ui.Results.Frame.Visible then
		ui.Results.Frame.Visible = false
	end
end

local function showResults(summary)
	local results = ui.Results
	local myTeam = nil
	for _, info in ipairs(MatchConfig.Teams) do
		if player.Team and player.Team.Name == info.Name then
			myTeam = info.Key
		end
	end

	if summary.Winner == "Draw" then
		results.Title.Text = "EMPATE"
		results.Title.TextColor3 = COLOR_TEXT
	elseif summary.Winner == myTeam then
		results.Title.Text = "VITÓRIA"
		results.Title.TextColor3 = TEAM_COLORS[summary.Winner]
	else
		results.Title.Text = "DERROTA"
		results.Title.TextColor3 = TEAM_COLORS[summary.Winner] or COLOR_TEXT
	end
	results.Score.Text = string.format("%s %d  x  %d %s", TEAM_NAMES.Blue, summary.BlueScore, summary.RedScore, TEAM_NAMES.Red)

	-- Limpa a lista anterior e mostra o top 5.
	for _, child in ipairs(results.List:GetChildren()) do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	results.Mine.Text = ""
	for index, entry in ipairs(summary.Players) do
		if entry.UserId == player.UserId then
			results.Mine.Text = string.format("Você: %d eliminações, %d mortes", entry.Kills, entry.Deaths)
		end
		if index <= 5 then
			label({
				Size = UDim2.new(1, 0, 0, 26),
				LayoutOrder = index,
				Text = string.format("%d.  %s   %d / %d", index, entry.Name, entry.Kills, entry.Deaths),
				TextColor3 = TEAM_COLORS[entry.TeamKey] or COLOR_TEXT,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextSize = 18,
				ZIndex = 11,
			}, results.List)
		end
	end

	results.Footer.Text = string.format("Próxima partida em %d segundos", MatchConfig.ResultsTime)
	results.Frame.Visible = true
end

-- ===================================================================
-- API
-- ===================================================================

function MatchController.Init()
	local screen = create("ScreenGui", {
		Name = "MatchHUD",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 5, -- por cima do HUD de combate
	}, player:WaitForChild("PlayerGui"))

	ui = {
		Top = buildTopBar(screen),
		Results = buildResults(screen),
	}

	MatchEnded.OnClientEvent:Connect(showResults)
	RunService.Heartbeat:Connect(updateTopBar)
end

return MatchController
