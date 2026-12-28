-- WBOT modulo 57_janelaguilda: v2.261 botoes presos a janela da guilda (tecla G) que levam o personagem ate la.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)
-- Pedido do usuario: "ao apertar G, senti falta de ter um botao de levar ate o guild warehouse, stone de quests".
-- frmWBotGuilda e uma janelinha propria, posta pelo tick a esquerda da janela do jogo (layWorld.frmGuildIndexPageEx, o mesmo
-- nome nos dois clients; o WBOT nao cria widget dentro da janela do jogo).
-- A ida usa o caminho da quest de guilda (47_guilda, WBOT_GqNpc): Guild Token se houver, Janitor 4566, A* dentro da Guild
-- Demesne (cena 9). Chegou = abre o dialogo e o jogador decide; no armazem clica o link dele.
-- Com o bot ligado o clique da Stop antes (senao ele iria embora cacar); Start durante a ida cancela a ida.
-- Lugares: guild_building.csv (igual nos dois clients). Predio que a guilda nao construiu = o NPC nao existe la.
WBOT_GQ_LOCAIS.banco = {9, 389, 110, "Ancient Vessel of Nature", 4550}
WBOT_GQ_LOCAIS.vida = {9, 391, 125, "Stone of Life", 4560}
WBOT_GQ_LOCAIS.loja = {9, 429, 117, "Master Qingxuzi", 4562}
-- botao -> {lugar, texto, link que o bot clica no dialogo}
WBOT_GJ_BOTOES = {{"banco", "Guild warehouse", "guildbank"}, {"pedra", "Stone of Sword"}, {"vida", "Stone of Life"},
	{"loja", "Guild shop"}, {"sai", "Leave demesne"}}
WBOT_GJ_LARG, WBOT_GJ_ALT = 126, 152
WBOT_GJ_MAX = 600            -- s na ida inteira
WBOT_GJ_NPC_MAX = 25         -- s ao lado do NPC sem conseguir abrir o dialogo

function WBOT_GjForm()
	local f = WBOT_Form()
	local p = f and SAPI.GetParent(f)
	local a = p and SAPI.GetChild(p, "frmWBotGuilda")
	if a == nil then a = uiGetglobal("layWorld.frmWBotGuilda") end
	return a
end

function WBOT_GjDiz(txt)
	uiClientMsg("WBOT: " .. txt, true)
	if WBOT_Log then pcall(WBOT_Log, "GUILD button: " .. txt) end
end

function WBOT_GjTextos(a)
	local J = WBOT.gJ
	for i, b in ipairs(WBOT_GJ_BOTOES) do
		local bt = SAPI.GetChild(a, "btGj" .. i)
		local t = (J and J.i == i) and "Cancel" or b[2]
		if bt and bt.LastText ~= t then bt.LastText = t; bt:SetText(t) end
	end
end

-- chamado no OnUpdate (bot ligado ou parado): mostra a janelinha enquanto a da guilda esta aberta
function WBOT_GjJanela()
	local agora = WBOT_Agora()
	if agora < (WBOT.gjProx or 0) then return end
	WBOT.gjProx = agora + 0.1
	local a = WBOT_GjForm()
	if a == nil then return end
	if WBOT_GJ_ULT and SAPI.Equal and not SAPI.Equal(WBOT_GJ_ULT, a) then pcall(WBOT_GJ_ULT.Hide, WBOT_GJ_ULT) end   -- a da carga anterior
	WBOT_GJ_ULT = a
	local g = uiGetglobal("layWorld.frmGuildIndexPageEx")
	if g == nil or not g:getVisible() then
		if a:getVisible() then a:Hide() end
		WBOT.gjPos = nil
		return
	end
	local gx, gy, gw = uiGetWidgetRect(g)
	if gx == nil then return end
	local tx, ty = gx - WBOT_GJ_LARG, gy + 34
	if tx < 0 then tx = gx + (gw or 560) - 16 end          -- sem lugar a esquerda: a direita
	WBOT_GjTextos(a)
	local pos = tx .. "," .. ty
	if WBOT.gjPos ~= pos or not a:getVisible() then         -- abriu agora ou a janela da guilda andou
		WBOT.gjPos = pos
		pcall(a.ShowAndFocus, a)
		if not a:getVisible() then a:Show() end
	end
	local x, y = uiGetWidgetRect(a)
	if x and (x ~= tx or y ~= ty) and a.MoveTo_Offset then pcall(a.MoveTo_Offset, a, tx - x, ty - y) end
	local mx, my = uiGetMousePosition()
	if mx and mx >= tx and mx <= tx + WBOT_GJ_LARG and my >= ty and my <= ty + WBOT_GJ_ALT and agora >= (WBOT.gjFoco or 0) then
		WBOT.gjFoco = agora + 0.5
		pcall(a.ShowAndFocus, a)
	end
end

function WBOT_GjFim(txt, parar)
	local J = WBOT.gJ
	WBOT.gJ, WBOT.gqG, WBOT.gqRepu = nil, nil, nil
	WBOT_IrFim()
	WBOT.astar, WBOT.fila = nil, {}
	if parar then                                           -- o caminho ja pedido continuaria
		local c, x, y = WBOT_Posicao()
		if x then pcall(WBOT_Andar, "guild:parar", c, x, y) end
	end
	if J and txt then WBOT_GjDiz(txt) end
end

function WBOT_GjClique(i)
	local b = WBOT_GJ_BOTOES[i]
	if b == nil then return end
	local J = WBOT.gJ
	if J then
		WBOT_GjFim("cancelled (" .. WBOT_GJ_BOTOES[J.i][2] .. ")", true)
		if J.i == i then return end
	end
	local c = WBOT_Posicao()
	if c == nil then return end
	if uiUserIsDead() == true then WBOT_GjDiz("the character is dead"); return end
	if b[1] == "sai" and c ~= WBOT_GQ_CENA then WBOT_GjDiz("you are not in the Guild Demesne"); return end
	if WBOT.bolsa or WBOT.mailJob then WBOT_GjDiz("busy with a bag trip: cancel it first (Loot tab)"); return end
	local parou = WBOT.ligado
	if parou then WBOT_Desligar("Stopped: going to " .. b[2]) end
	WBOT_IrFim()
	WBOT.follow = nil                                       -- viagem nova, sem o plano do Follow / quest de antes
	WBOT.astar, WBOT.gqRepu = nil, nil
	WBOT.gJ = {i = i, qual = b[1], link = b[3], ini = WBOT_Agora()}
	WBOT.gqG = {quero = "ir", ini = WBOT_Agora()}
	WBOT_GjDiz("going to " .. WBOT_GQ_LOCAIS[b[1]][4] .. " (" .. b[2] .. ")" .. (parou and ". Bot stopped: press Start when you are done" or ""))
end

-- dialogo do NPC (WBOT_GqEvento com G.quero == "ir"): Janitor ja foi tratado la
function WBOT_GjDialogo(texto)
	local J, G = WBOT.gJ, WBOT.gqG
	if J == nil or G == nil or G.dlg ~= J.qual then return end
	if J.link then
		local _, _, l = string.find(texto, 'hlink="String:(' .. J.link .. '[^"]*)"')
		if l == nil then
			WBOT_GjFim(WBOT_GJ_BOTOES[J.i][2] .. ": the NPC does not offer it to this character")
			return
		end
		J.clicar, J.clicarT = l, WBOT_Agora() + 0.3
		return
	end
	WBOT_GjFim("arrived at " .. WBOT_GQ_LOCAIS[J.qual][4])  -- o dialogo fica aberto para o jogador
end

-- 1 vez por segundo no OnUpdate; true = cuidando
function WBOT_GjTick(agora)
	local J = WBOT.gJ
	if J == nil then return false end
	if WBOT.ligado then WBOT_GjFim("cancelled by Start"); return false end
	if uiUserIsDead() == true then WBOT_GjFim("cancelled: the character died"); return true end
	WBOT_FilaTick()
	if WBOT_FilaOcupada() then return true end
	local c = WBOT_Posicao()
	if c == nil then return true end                        -- carregando
	if J.clicar then
		if agora >= J.clicarT then
			WBOT_HellCliqueLink(J.clicar)
			WBOT_GjFim(WBOT_GJ_BOTOES[J.i][2] .. " opened")
		end
		return true
	end
	if J.qual == "sai" and c ~= WBOT_GQ_CENA then WBOT_GjFim("out of the Guild Demesne"); return true end
	if agora - J.ini > WBOT_GJ_MAX then WBOT_GjFim("could not get there in " .. WBOT_GJ_MAX .. " s", true); return true end
	local G = WBOT.gqG
	if G == nil or G.quero ~= "ir" then G = {quero = "ir", ini = agora}; WBOT.gqG = G end
	G.visto = agora
	WBOT.ordemViaja, WBOT.followViagem = agora + 2, agora + 2   -- dialogos de estacao / cave com o bot parado (WBOT_QEvento)
	if WBOT_GqCliques(agora, G) then return true end
	local qual = J.qual
	if c ~= WBOT_GQ_CENA then qual = "entra" end
	local d = WBOT_GqNpc(agora, G, qual)
	if qual == J.qual and G.pertoDesde and agora - G.pertoDesde > WBOT_GJ_NPC_MAX then
		WBOT_GjFim(WBOT_GQ_LOCAIS[qual][4] .. " did not answer (maybe the guild has not built it)", true)
		return true
	end
	WBOT_Estado(string.format("Guild: going to %s%s", WBOT_GQ_LOCAIS[qual][4], d >= 99999 and " (other map)" or string.format(" (%d)", math.floor(d))))
	return true
end
