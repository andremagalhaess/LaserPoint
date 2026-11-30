-- MatchConfig (ModuleScript)
-- Local no Studio: ReplicatedStorage > Modules > MatchConfig
-- Usado por: MatchService (servidor) e MatchController (cliente)
--
-- Regras da partida de Team Deathmatch, definidas no GDD. Para mudar o tempo
-- ou o número de eliminações, altere aqui.

local MatchConfig = {}

MatchConfig.KillsToWin = 40 -- primeiro time a chegar aqui vence
MatchConfig.MatchDuration = 300 -- segundos (5 minutos)
MatchConfig.RespawnTime = 3 -- segundos entre morrer e voltar
MatchConfig.MinPlayers = 2 -- jogadores necessários para começar
MatchConfig.CountdownTime = 5 -- contagem antes de começar
MatchConfig.ResultsTime = 10 -- tempo da tela de resultado

-- Times. "Key" é usado no código; "Name" aparece na lista de jogadores.
MatchConfig.Teams = {
	{
		Key = "Blue",
		Name = "Azul",
		BrickColor = BrickColor.new("Cyan"),
		Accent = Color3.fromRGB(0, 229, 255),
		Body = Color3.fromRGB(58, 72, 112),
		SpawnFolder = "SpawnsAzul",
	},
	{
		Key = "Red",
		Name = "Vermelho",
		BrickColor = BrickColor.new("Really red"),
		Accent = Color3.fromRGB(255, 50, 90),
		Body = Color3.fromRGB(104, 48, 64),
		SpawnFolder = "SpawnsVermelho",
	},
}

-- Estados da partida (o servidor publica o estado atual como atributo).
MatchConfig.States = {
	Waiting = "Waiting", -- esperando jogadores; eliminações não contam
	Countdown = "Countdown", -- contagem regressiva
	InProgress = "InProgress", -- valendo
	Ended = "Ended", -- tela de resultado; ninguém atira
}

return MatchConfig
