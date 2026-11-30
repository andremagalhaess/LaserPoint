-- Main (Script)
-- Local no Studio: ServerScriptService > Main
-- Roda em: servidor
--
-- Único ponto de entrada do servidor. Ele carrega os serviços e chama Init()
-- de cada um, numa ordem explícita. Assim você sempre sabe onde o servidor
-- começa e quem depende de quem.
--
-- Ordem:
--   1. CombatService    (não depende de ninguém)
--   2. WeaponService    (usa CombatService para dano e MatchService para saber se pode atirar)
--   3. MatchService     (usa CharacterService para o visual e escuta CombatService.Eliminated)
--
-- CharacterService não tem Init: é só um conjunto de funções.
-- Serviços futuros (DataService, RankService...) entram aqui, na fase deles.

local Services = script.Parent:WaitForChild("Services")

local CharacterService = require(Services:WaitForChild("CharacterService"))
local CombatService = require(Services:WaitForChild("CombatService"))
local MatchService = require(Services:WaitForChild("MatchService"))
local WeaponService = require(Services:WaitForChild("WeaponService"))

CombatService.Init()
WeaponService.Init(CombatService, MatchService)
MatchService.Init(CharacterService, CombatService)

print("[LaserPoint] Servidor iniciado")
