-- WBOT modulo 50_ui: Janela, campos, minimizar, arrastar.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- a janela: layWorld.frmWBot (Nimbus, pelo ui.xml) ou WBOT_FORM_OBJ (oficial: fica dentro do conteiner
-- wbWBot carregado pelo wbot_client.py, que guarda o objeto antes do dofile)
function WBOT_Form()
	if WBOT_FORM_OBJ then return WBOT_FORM_OBJ end
	return uiGetglobal("layWorld.frmWBot")
end

-- ===== v2.3: janela no layout do Shop (pedido do usuario) =====
-- Abas a esquerda (btAba*), a pagina da aba no centro (uma por vez) e o corpo base do bot a direita.
-- {chave, widget da pagina, botao da aba, texto da aba, funcao que desenha ao abrir}
WBOT_PAGINAS = {
	{"quest", "wbQuest", "btAbaQuest", "Quest", function() WBOT_QDesenhar() end},
	{"quest2", "wbQuest2", "btAbaQuest", "Quest", function() WBOT_QDesenhar() end},   -- v3.15: Quest > Filters
	{"team", "wbTeam", "btAbaTeam", "Team", function()
		pcall(WBOT_FollowCarregar)
		pcall(WBOT_TeamDesenhar, WBOT_Agora())
		pcall(WBOT_BossPapelDesenhar)
		WBOT.tmemCb, WBOT.tmemSt = nil, nil   -- v2.283: memoria de time (o tick redesenha)
		pcall(WBOT_TMemDesenhar, WBOT_Agora())
	end},
	{"loot", "wbBloq", "btAbaLoot", "Loot", function() WBOT_Bloq_Carregar() end},
	{"vende", "wbVende", "btAbaLoot", "Loot", function() WBOT_BolsaCarregar() end},   -- v2.110: Loot > Auto sell
	{"banco", "wbBanco", "btAbaLoot", "Loot", function() WBOT_BolsaCarregar() end},   -- v2.110: Loot > Warehouse
	{"mail", "wbMail", "btAbaLoot", "Loot", function() WBOT_BolsaCarregar() end},   -- v2.118: Loot > Mail
	{"leilao", "wbLeilao", "btAbaLoot", "Loot", function() WBOT_BolsaCarregar(); WBOT_LeilaoDesenhar() end},   -- v2.120: Loot > Auction
	{"pocoes", "wbPot", "btAbaLoot", "Loot", function() WBOT_BolsaCarregar(); WBOT_PotCarregar() end},   -- v2.142: Loot > Potions
	{"fay", "wbFay", "btAbaFay", "Fay", function() WBOT_FayCarregar() end},
	{"caves", "wbCaves", "btAbaCaves", "Caves", function() WBOT_CRDesenhar() end},
	{"hell", "wbHell", "btAbaHell", "Hell Print", function() WBOT_HellDesenhar(true) end},   -- v2.205
	{"trava", "wbTrava", "btAbaTrava", "Attack", function() WBOT_TravaDesenha(); WBOT_IntDesenhar() end},
	{"enc", "wbEnc", "btAbaEnc", "Enhance", function() WBOT_EncDesenha() end},
	{"gear", "wbGear", "btAbaGear", "Gear", function() WBOT_GearDesenhar() end},   -- v2.269
	{"best", "wbBest", "btAbaBest", "Bestiary", function() WBOT_BestDesenhar() end},   -- v2.54
	{"save", "wbSave", "btAbaSave", "Save", function() WBOT.saveTexto = nil; WBOT_SaveDesenhar(); WBOT_ReconDesenha() end},   -- v2.103
	{"cyc", "wbCyc", "btAbaCyc", "Cyclopedia", function() WBOT_CycDesenhar() end},   -- v2.119
	{"grank", "wbGRank", "btAbaGRank", "Guilds", function() WBOT_GRankDesenhar() end},   -- v3.27
}

function WBOT_Filho(nome)
	local f = WBOT_Form()
	if f == nil then return nil end
	local c = SAPI.GetChild(f, nome)
	if c == nil then                      -- campos que ficam dentro das paginas
		for _, pg in ipairs(WBOT_PAGINAS) do
			local p = SAPI.GetChild(f, pg[2])
			if p then c = SAPI.GetChild(p, nome) end
			if c then break end
		end
	end
	return c
end

-- mostra a pagina "chave" (as outras escondem) e marca a aba
function WBOT_Pagina(chave)
	local f = WBOT_Form()
	if f == nil then return end
	local achou = nil
	for _, pg in ipairs(WBOT_PAGINAS) do
		if pg[1] == chave then achou = pg end
	end
	if achou == nil then achou = WBOT_PAGINAS[1] end
	for _, pg in ipairs(WBOT_PAGINAS) do
		local p = SAPI.GetChild(f, pg[2])
		local bt = SAPI.GetChild(f, pg[3])
		if p then
			if pg == achou then
				pcall(pg[5])
				p:Show()
			else
				p:Hide()
			end
		end
		-- v2.110: as 3 paginas da aba Loot dividem o mesmo botao
		if bt and (pg == achou or pg[3] ~= achou[3]) then bt:SetText(pg[3] == achou[3] and ("> " .. pg[4]) or pg[4]) end
	end
	if WBOT_CameraDesenha then WBOT_CameraDesenha() end   -- v2.50
	WBOT.pagina = achou[1]
	WBOT_SetCfg("WBotPagina", achou[1])
end

function WBOT_Num(nome, padrao)
	local eb = WBOT_Filho(nome)
	local v = eb and tonumber(eb:getText())
	if v == nil then return padrao end
	return v
end

WBOT_CAMPOS = {
	{"ebSkills", "WBotSkills", "123"},
	{"ebHpTecla", "WBotHpTecla", "9"}, {"ebHpPct", "WBotHpPct", "50"},
	{"ebMpTecla", "WBotMpTecla", "0"}, {"ebMpPct", "WBotMpPct", "30"},
	{"ebRHpTecla", "WBotRHpTecla", ""}, {"ebRHpPct", "WBotRHpPct", "40"},
	{"ebRMpTecla", "WBotRMpTecla", ""}, {"ebRMpPct", "WBotRMpPct", "40"},
	{"ebVolta", "WBotVolta", "90"},
	{"ebRaio", "WBotRaio", "40"},
	{"ebMonta", "WBotMonta", ""},
	{"ebCorre", "WBotCorrePct", "60"},          -- v2.228
	{"ebTravaRange", "WBotTravaRange", "15"},   -- v1.103
	{"ebEncPct", "WBotEncPct", "100"},           -- v2.139
	{"ebPotQtd", "WBotPotQtd", "50"}, {"ebPetPct", "WBotPetPct", "95"},   -- v2.142: aba Loot > Potions
	{"ebFollowWait", "WBotFollowWait", "2"},    -- v1.162
	{"ebIntExtra", "WBotIntExtra", "10"},   -- v2.246
	{"ebFollowDefHp", "WBotFollowDefHp", "60"},   -- v2.216
	{"ebFollowCharm", "WBotFollowCharm", ""}, {"ebFollowToken", "WBotFollowToken", ""},   -- v2.33
	-- painel Fay
	{"ebFBuff", "WBotFBuff", ""}, {"ebFIni", "WBotFIni", "70"}, {"ebFKeys", "WBotFKeys", ""},
	{"ebFAte", "WBotFAte", "95"}, {"ebFEmerg", "WBotFEmerg", "30"},
	{"ebFSup", "WBotFSup", ""}, {"ebFSupN", "WBotFSupN", "3"}, {"ebFSupPct", "WBotFSupPct", "50"},
	{"ebFRev", "WBotFRev", ""}, {"ebFRevPct", "WBotFRevPct", "50"},   -- v2.156
}

function WBOT_Carregar()
	WBOT.camposDe = WBOT_CfgNome()
	for _, c in ipairs(WBOT_CAMPOS) do
		local eb = WBOT_Filho(c[1])
		if eb then
			local v = WBOT_GetCfg(c[2])
			-- v1.40: campo deixado vazio pelo jogador fica vazio (antes voltava o padrao, ex.: 9 e 0 nas pocoes);
			-- o padrao so vale para o que nunca foi salvo no wbot_<personagem>.cfg
			if v == nil or (v == "" and not (WBOT_CFG and WBOT_CFG.v and WBOT_CFG.v[c[2]] ~= nil)) then v = c[3] end
			eb:SetText(v)
		end
	end
end

function WBOT_Salvar()
	for _, c in ipairs(WBOT_CAMPOS) do
		local eb = WBOT_Filho(c[1])
		if eb then WBOT_SetCfg(c[2], eb:getText() or "") end
	end
end

-- a cada 2 s grava o que mudou nas caixas de texto (antes so gravava no Start); so depois de a janela carregar os
-- valores deste personagem (senao gravaria os do anterior)
function WBOT_AutoSalvar()
	local agora = WBOT_Agora()
	if agora < (WBOT.proxAutoSalvar or 0) then return end
	WBOT.proxAutoSalvar = agora + 2
	local nome = WBOT_CfgNome()
	if nome == nil or WBOT.camposDe ~= nome then return end
	WBOT_Salvar()
	-- v1.49: campo "HP %" da secao CAVE (painel Quest), so depois de o painel carregar o valor deste personagem
	local eh = WBOT_Filho("ebCvHp")   -- v2.167: na coluna principal
	if eh and WBOT.cvHpCarregado then WBOT_SetCfg("WBotCvHp", eh:getText() or "") end
end

-- ===== Mover a janela (arrastar pelo titulo) =====
-- Segurar o titulo e mexer o mouse: OnLDown comeca, OnLUp/OnLClick termina. Enquanto arrasta, o tick (OnUpdate do
-- wtWBotTick, a cada quadro) le uiGetMousePosition e desloca pelo tanto que o mouse andou, tentando, nesta ordem:
-- o conteiner wbWBot (oficial), a propria janela (MoveTo_Offset) e MoveTo absoluto; confere pela posicao da janela
-- qual deu certo. O titulo nao sai da area do jogo.
-- Teste de 14/11 no oficial (contadores da v1.12): o titulo recebe OnLUp e OnLClick, mas NUNCA o OnLDown. Por isso
-- o arrasto comeca pelo OnDragOut (titulo com DragOut="true": dispara quando se segura e arrasta, como os icones da
-- barra) e termina no OnDragNull (soltou fora de tudo), OnLUp ou OnLClick. O OnLDown continua ligado para o Nimbus.
-- O OnDragOut tambem cria a "sombra" de arrasto do jogo (copia do titulo presa ao cursor). v1.14 a cancelava com
-- uiClearDrag ja no inicio, e entao o jogo nao mandava mais o OnLUp/OnDragNull: a janela nao soltava do mouse.
-- v1.15: a sombra fica durante o arrasto e e cancelada so no fim (OnDragNull/OnLUp/OnLClick).
function WBOT_Arrastar_Inicio(self)
	if WBOT.arrasto then return end
	local mx, my = uiGetMousePosition()
	if mx == nil then return end
	WBOT.arrasto = {x = mx, y = my}
end

function WBOT_Arrastar_Fim(self)
	WBOT.arrasto = nil
	if uiClearDrag then pcall(uiClearDrag) end
end

function WBOT_Mover(alvo, dx, dy, absoluto)
	if absoluto then
		local px, py = uiGetWidgetRect(alvo)
		local pai = SAPI.GetParent(alvo)
		local qx, qy = 0, 0
		if pai then qx, qy = uiGetWidgetRect(pai) end
		if px and alvo.MoveTo then pcall(alvo.MoveTo, alvo, px - (qx or 0) + dx, py - (qy or 0) + dy) end
	elseif alvo.MoveTo_Offset then
		pcall(alvo.MoveTo_Offset, alvo, dx, dy)
	end
end

function WBOT_Arrastar_Tick()
	local a = WBOT.arrasto
	if a == nil then return end
	local mx, my = uiGetMousePosition()
	if mx == nil then return end
	local dx, dy = mx - a.x, my - a.y
	if dx == 0 and dy == 0 then return end
	local f = WBOT_Form()
	if f == nil then WBOT.arrasto = nil return end
	local bt = SAPI.GetChild(f, "btTitulo")
	local x, y, w, h = uiGetWidgetRect(bt or f)
	local vx, vy, vw, vh = uiGetGameViewRect()
	if x and w and vx and vw then
		if x + dx < vx then dx = vx - x end
		if y + dy < vy then dy = vy - y end
		if x + w + dx > vx + vw then dx = vx + vw - x - w end
		if y + h + dy > vy + vh then dy = vy + vh - y - h end
	end
	a.x, a.y = mx, my
	if dx == 0 and dy == 0 then return end
	local modos = {}
	local pai = SAPI.GetParent(f)
	if WBOT_FORM_OBJ and pai then table.insert(modos, {"cont", pai, false}) end
	table.insert(modos, {"win", f, false})
	table.insert(modos, {"abs", f, true})
	-- v1.16: depois de achar o jeito que move, usa so ele, sem conferir (a conferencia a cada quadro, com a posicao
	-- ainda nao atualizada, trocava de jeito no meio e deixava o arrasto aos trancos). Vale para os proximos arrastos.
	if WBOT.arrastoModo then
		for _, m in ipairs(modos) do
			if m[1] == WBOT.arrastoModo then
				WBOT_Mover(m[2], dx, dy, m[3])
				return
			end
		end
	end
	local fx, fy = uiGetWidgetRect(f)
	for _, m in ipairs(modos) do
		WBOT_Mover(m[2], dx, dy, m[3])
		local nx, ny = uiGetWidgetRect(f)
		if nx ~= fx or ny ~= fy then
			WBOT.arrastoModo = m[1]
			return
		end
	end
end

-- v1.61: minimizar como o Quest Trace. Minimizada, a janela fica so com o titulo, o status (lbEstado) e os botoes
-- "+"/X; o resto (filhos diretos de frmWBot, lista abaixo = a do frm_wbot.xml) e escondido e volta como estava.
-- Ao acrescentar um controle direto na janela, acrescentar o nome aqui.
WBOT_CORPO = {   -- v2.3: filhos diretos da janela que somem ao minimizar (fica o titulo com o status)
	"lbFundo", "lbAbasFundo", "btAbaQuest", "btAbaTeam", "btAbaLoot", "btAbaFay", "btAbaCaves", "btAbaHell", "btAbaTrava", "btAbaEnc", "btAbaGear", "btAbaCam", "btAbaBest", "btAbaSave", "btAbaCyc", "btAbaGRank",
	"wbQuest", "wbQuest2", "wbTeam", "wbBloq", "wbVende", "wbBanco", "wbMail", "wbLeilao", "wbPot", "wbFay", "wbCaves", "wbHell", "wbTrava", "wbEnc", "wbGear", "wbBest", "wbSave", "wbCyc", "wbGRank",
	"lbCorpoFundo", "lbEstado", "lbSkills", "ebSkills", "lbHp", "ebHpTecla", "ebHpPct", "lbMp", "ebMpTecla", "ebMpPct",
	"lbRHp", "ebRHpTecla", "ebRHpPct", "lbRMp", "ebRMpTecla", "ebRMpPct", "lbVolta", "ebVolta", "lbRaio", "ebRaio",
	"cbRev", "lbRev", "cbMonta", "lbMonta", "ebMonta",
	"cbVoltaMorte", "lbVoltaMorte", "cbEsperaTime", "lbEsperaTime", "cbEco", "lbEco", "cbFbFora", "lbFbFora", "cbFbCave", "lbFbCave", "cbCorre", "lbCorre", "lbCorreHp", "ebCorre", "cbCvHp", "lbCvHp", "ebCvHp", "cbEntra", "lbEntra", "cbEntraStart", "lbEntraStart", "btLigar", "btQPonto", "lbQPontoXY", "lbQPontoXY2",
}

-- esconde o corpo (guarda o que estava visivel; chamado de novo so acrescenta)
function WBOT_MinAplicar()
	local f = WBOT_Form()
	if f == nil then return end
	WBOT.minVisiveis = WBOT.minVisiveis or {}
	for _, n in ipairs(WBOT_CORPO) do
		local c = SAPI.GetChild(f, n)
		if c and c:getVisible() then
			WBOT.minVisiveis[n] = true
			c:Hide()
		end
	end
	local bmin, bmax = SAPI.GetChild(f, "btMin"), SAPI.GetChild(f, "btMax")
	if bmin then bmin:Hide() end
	if bmax then bmax:Show() end
	local em = SAPI.GetChild(f, "lbEstadoMin")   -- v2.3: minimizada, o status fica no titulo
	if em then em:SetText(WBOT.estadoTexto or ""); em:Show() end
end

function WBOT_Minimizar()
	local f = WBOT_Form()
	if f == nil then return end
	if not WBOT.minimizado then
		WBOT.minimizado = true
		WBOT.minVisiveis = {}
		WBOT_MinAplicar()
	else
		WBOT.minimizado = false
		for n, _ in pairs(WBOT.minVisiveis or {}) do
			local c = SAPI.GetChild(f, n)
			if c then c:Show() end
		end
		WBOT.minVisiveis = {}
		local bmin, bmax = SAPI.GetChild(f, "btMin"), SAPI.GetChild(f, "btMax")
		if bmax then bmax:Hide() end
		if bmin then bmin:Show() end
		local em = SAPI.GetChild(f, "lbEstadoMin")
		if em then em:Hide() end
	end
	WBOT_SetCfg("WBotMin", WBOT.minimizado and "1" or "0")
end

-- v3.15 (pedido do usuario: "quando reloga o bot ele some, e tenho que digitar -wbot"): no -wbotr o jogo so reaplica o
-- desenho na janela que ja existe (que comeca escondida); a carga nova do Lua abre de novo, na aba e no estado de antes
function WBOT_JanelaReabrir()
	local frm = WBOT_Form()
	if frm == nil or (frm:getVisible() and WBOT.pagina ~= nil) then return end   -- a carga completa ja abriu
	frm:Hide()
	for _, n in ipairs(WBOT_CORPO) do
		if string.sub(n, 1, 2) ~= "wb" then
			local c = SAPI.GetChild(frm, n)
			if c then c:Show() end
		end
	end
	local bmin, bmax, em = SAPI.GetChild(frm, "btMin"), SAPI.GetChild(frm, "btMax"), SAPI.GetChild(frm, "lbEstadoMin")
	if bmin then bmin:Show() end
	if bmax then bmax:Hide() end
	if em then em:Hide() end
	WBOT_Alternar()
end

function WBOT_Alternar()
	local frm = WBOT_Form()
	if frm == nil then return end
	if frm:getVisible() then
		frm:Hide()
	else
		WBOT_Carregar()
		WBOT_LootCarregar()
		WBOT_FayCarregar()
		WBOT_QPontoMostrar()   -- v1.64
		frm:Show()
		WBOT_Pagina(WBOT.pagina or WBOT_GetCfg("WBotPagina") or "quest")   -- v2.3: abre na ultima aba usada
		-- v1.61: abre como ficou (minimizada ou nao); o FayCarregar pode ter mostrado o painel Fay
		if WBOT.minimizado == nil then WBOT.minimizado = WBOT_GetCfg("WBotMin") == "1" end
		if WBOT.minimizado then WBOT_MinAplicar() end
	end
end
