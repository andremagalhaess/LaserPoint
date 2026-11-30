-- CharacterService (ModuleScript)
-- Local no Studio: ServerScriptService > Services > CharacterService
-- Roda em: servidor
-- Depende de: nada (recebe as cores do time como tabela)
-- Usado por: MatchService
--
-- Responsável pelo visual dos personagens. Duas ideias principais:
--
-- 1. CORPO PADRONIZADO (justiça competitiva)
--    Num FPS, o tamanho do corpo é o tamanho do alvo. Se cada jogador usasse o
--    próprio avatar, alguém pequeno ou fino seria mais difícil de acertar.
--    Por isso todo mundo nasce com o mesmo corpo: partes padrão do Roblox,
--    escala 1, sem acessórios e sem roupas. Usamos HumanoidDescription, o
--    jeito oficial do Roblox de definir a aparência de um personagem.
--
-- 2. VISUAL NEON POR TIME
--    Depois que o personagem nasce, colamos peças finas de neon (visor no
--    capacete, núcleo no peito, faixas nos braços e pernas) na cor do time.
--    Essas peças são só visuais: CanQuery = false, então tiros passam direto
--    por elas e a hitbox continua igual para todos.
--
-- Skins de personagem (cosméticos do GDD) entram aqui no futuro, trocando
-- cores e peças, nunca o tamanho do corpo.

local CharacterService = {}

local HELMET_COLOR = Color3.fromRGB(18, 20, 30)

-- Cria a aparência padrão, pintada com a cor do time.
-- style = { Body = Color3, Accent = Color3 } (vem de MatchConfig.Teams)
function CharacterService.BuildDescription(style)
	local description = Instance.new("HumanoidDescription")

	-- Partes do corpo = 0 significa "corpo padrão do Roblox" (blocado).
	description.Head = 0
	description.Torso = 0
	description.LeftArm = 0
	description.RightArm = 0
	description.LeftLeg = 0
	description.RightLeg = 0
	description.Face = 0

	-- Mesma escala para todos.
	description.HeightScale = 1
	description.WidthScale = 1
	description.DepthScale = 1
	description.HeadScale = 1
	description.BodyTypeScale = 0
	description.ProportionScale = 0

	-- Sem roupas: a cor do corpo é o "uniforme".
	description.Shirt = 0
	description.Pants = 0
	description.GraphicTShirt = 0

	description.HeadColor = style.Body
	description.TorsoColor = style.Body
	description.LeftArmColor = style.Body
	description.RightArmColor = style.Body
	description.LeftLegColor = style.Body
	description.RightLegColor = style.Body

	return description
end

-- ===================================================================
-- Peças decorativas
-- ===================================================================

-- Procura a primeira parte que existir (R15 ou R6).
local function findPart(character, names)
	for _, name in ipairs(names) do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			return part
		end
	end
	return nil
end

-- Cria uma peça decorativa presa a "base", na posição "offset" relativa a ela.
local function addPiece(base, name, size, offset, color, material)
	local piece = Instance.new("Part")
	piece.Name = name
	piece.Size = size
	piece.Color = color
	piece.Material = material
	piece.CanCollide = false
	piece.CanQuery = false -- tiros atravessam: a hitbox é só o corpo
	piece.CanTouch = false
	piece.Massless = true
	piece.CastShadow = false
	piece.CFrame = base.CFrame * offset

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = base
	weld.Part1 = piece
	weld.Parent = piece

	piece.Parent = base
	return piece
end

-- Faixa que abraça um membro (braço ou perna) na altura "yOffset".
local function addBand(limb, name, yOffset, color)
	if not limb then
		return
	end
	local size = Vector3.new(limb.Size.X + 0.06, 0.14, limb.Size.Z + 0.06)
	addPiece(limb, name, size, CFrame.new(0, yOffset, 0), color, Enum.Material.Neon)
end

-- Aplica o visual do time num personagem que acabou de nascer.
function CharacterService.Decorate(character, style)
	local head = character:WaitForChild("Head", 5)
	local humanoid = character:WaitForChild("Humanoid", 5)
	if not head or not humanoid then
		return
	end
	local torso = findPart(character, { "UpperTorso", "Torso" })
	local lowerTorso = findPart(character, { "LowerTorso", "Torso" })

	-- Nome: aliados aparecem através das paredes, inimigos não.
	-- Vida dos outros escondida (só o seu HUD mostra a sua).
	humanoid.NameOcclusion = Enum.NameOcclusion.EnemyOcclusion
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff

	-- Capacete: some com o rosto e cobre a cabeça com uma "casca" escura.
	local face = head:FindFirstChild("face")
	if face then
		face:Destroy()
	end
	local helmetSize = head.Size * 1.08
	addPiece(head, "Helmet", helmetSize, CFrame.new(), HELMET_COLOR, Enum.Material.Metal)

	-- Visor neon na frente do capacete (a frente do Roblox é o -Z).
	addPiece(
		head,
		"Visor",
		Vector3.new(helmetSize.X * 0.86, helmetSize.Y * 0.26, 0.12),
		CFrame.new(0, head.Size.Y * 0.08, -helmetSize.Z / 2 - 0.04),
		style.Accent,
		Enum.Material.Neon
	)

	-- Núcleo de energia no peito e faixa nas costas.
	if torso then
		addPiece(
			torso,
			"ChestCore",
			Vector3.new(0.5, 0.5, 0.1),
			CFrame.new(0, torso.Size.Y * 0.12, -torso.Size.Z / 2 - 0.05),
			style.Accent,
			Enum.Material.Neon
		)
		addPiece(
			torso,
			"BackStrip",
			Vector3.new(0.18, torso.Size.Y * 0.8, 0.1),
			CFrame.new(0, 0, torso.Size.Z / 2 + 0.05),
			style.Accent,
			Enum.Material.Neon
		)
	end

	-- Cinto.
	if lowerTorso then
		local beltY = lowerTorso == torso and -torso.Size.Y * 0.42 or lowerTorso.Size.Y * 0.3
		addBand(lowerTorso, "Belt", beltY, style.Accent)
	end

	-- Faixas nos braços e nas pernas.
	addBand(findPart(character, { "LeftUpperArm", "Left Arm" }), "ArmBand", 0, style.Accent)
	addBand(findPart(character, { "RightUpperArm", "Right Arm" }), "ArmBand", 0, style.Accent)
	addBand(findPart(character, { "LeftLowerLeg", "Left Leg" }), "LegBand", 0, style.Accent)
	addBand(findPart(character, { "RightLowerLeg", "Right Leg" }), "LegBand", 0, style.Accent)
end

return CharacterService
