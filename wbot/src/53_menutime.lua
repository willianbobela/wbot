-- WBOT modulo 53_menutime: menu ao lado do retrato de cada membro do time (v2.211).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- Cada membro do time com o WBOT carregado (arquivo wbot_luta_<nome>.txt vivo) ganha um botao "+" a direita do
-- retrato; ele abre um menu com 10 botoes (2 linhas de 5), da altura do quadro do membro (nao entra no de baixo).
-- Como na aba Act, o WBOT nao cria widget dentro da janela do jogo: frmWBotTm1..4 sao janelinhas proprias que o tick
-- poe ao lado de layWorld.frmTeamEx.frmMember1..4.
WBOT_TM_N = 4
WBOT_TM_BOTOES = 15                    -- v2.237: 3 linhas de 5 (a 3a em branco); 74 de altura = passo entre os membros
WBOT_TM_X, WBOT_TM_Y = 206, 8         -- a partir do canto do quadro do membro (v2.215: fora da frmTeamEx, 204 de largura)
WBOT_TM_TODOS_Y = 78                  -- v2.236: painel "All" acima do 1o membro com o menu
WBOT_TM_FOCO = 0.5                    -- com o mouse em cima: traz para a frente
WBOT_TM_FUNCAO = "frmTeamEx_TemplateFrmTeamMember_Reresh"
WBOT_TM_ULT = WBOT_TM_ULT or {}             -- janelinhas da carga anterior (-wbotr)
WBOT_TM_QUADROS = WBOT_TM_QUADROS or {}     -- [n] = quadro do jogo, guardado quando o jogo o redesenha

function WBOT_TmForm(i)
	local f = WBOT_Form()
	local p = f and SAPI.GetParent(f)
	local a = p and SAPI.GetChild(p, "frmWBotTm" .. i)
	if a == nil then a = uiGetglobal("layWorld.frmWBotTm" .. i) end
	return a
end

-- o jogo chama esta funcao para redesenhar o membro self.ID: guarda o quadro (reserva para o caso de o client oficial
-- ter outro nome nos quadros; o XML dele e criptografado)
function WBOT_TmRedesenha(self)
	if self ~= nil then pcall(function() if self.ID then WBOT_TM_QUADROS[self.ID] = self end end) end
	if WBOT_TM_ORIG then WBOT_TM_ORIG(self) end
end
WBOT_EMBRULHOS[WBOT_TmRedesenha] = true

function WBOT_TmInstalar()
	local atual = _G[WBOT_TM_FUNCAO]
	if atual == nil or atual == WBOT_TmRedesenha then return end
	if not WBOT_EhEmbrulho(atual) then WBOT_TM_ORIG = atual end
	if WBOT_TM_ORIG == nil then return end
	_G[WBOT_TM_FUNCAO] = WBOT_TmRedesenha
end

function WBOT_TmQuadro(i)
	local ok, q = pcall(uiGetglobal, "layWorld.frmTeamEx.frmMember" .. i)
	if ok and q ~= nil then return q end
	return WBOT_TM_QUADROS[i]
end

-- aberto = mostra o fundo e os 10 botoes
function WBOT_TmDesenhar(i, a, aberto)
	local function ver(nome, sim)
		local w = SAPI.GetChild(a, nome)
		if w then if sim then w:Show() else w:Hide() end end
	end
	ver("btTm" .. i .. "Mais", not aberto)
	ver("btTm" .. i .. "Menos", aberto)
	ver("lbTm" .. i .. "Fundo", aberto)
	for k = 1, WBOT_TM_BOTOES do
		-- v2.257: 3a linha do painel All = comandos do lider (Reset team ocupa o lugar de dois)
		ver("btTm" .. i .. "_" .. k, aberto and (i ~= 0 or k <= 10 or (k ~= 12 and WBOT.tmLider == true)))
	end
	if i == 0 then
		local f = SAPI.GetChild(a, "lbTm0Fundo")
		if f and f.SetSize then pcall(f.SetSize, f, 320, WBOT.tmLider and 74 or 50) end
	end
	if aberto and WBOT.tmNome and WBOT.tmNome[i] then WBOT_TmTextos(i, a, WBOT.tmNome[i]) end   -- v2.234
end

function WBOT_TmAlternar(i)
	local nome = WBOT.tmNome and WBOT.tmNome[i]
	local a = WBOT_TmForm(i)
	if nome == nil or a == nil then return end
	WBOT.tmAberto = WBOT.tmAberto or {}
	WBOT.tmAberto[nome] = not WBOT.tmAberto[nome]
	WBOT_TmDesenhar(i, a, WBOT.tmAberto[nome])
	WBOT_Log("LOAD team menu " .. i .. " (" .. nome .. "): " .. (WBOT.tmAberto[nome] and "open" or "closed"))
end

-- v2.215: a janela do WBOT minimizada continua com 990x480 (transparente) por cima dos "+"; clicada, vai para a frente
-- e fica com os cliques. Com o mouse em cima do botao (ou do menu aberto) a janelinha volta para a frente (como a Act).
function WBOT_TmFrente(agora, i, a, tx, ty, aberto)
	local mx, my = uiGetMousePosition()
	local larg, alt = 24, 26
	if aberto then larg, alt = 344, 74 end
	if mx == nil or mx < tx or mx > tx + larg or my < ty or my > ty + alt then
		if WBOT.tmFocoI == i then WBOT.tmFocoI = nil end
		return
	end
	if WBOT.tmFocoI == i and agora < (WBOT.tmFoco or 0) then return end
	WBOT.tmFocoI = i
	WBOT.tmFoco = agora + WBOT_TM_FOCO
	pcall(a.ShowAndFocus, a)
end

function WBOT_TmTick(agora)
	if agora < (WBOT.tmProx or 0) then return end
	WBOT.tmProx = agora + 0.1
	WBOT_TmInstalar()
	WBOT.tmNome = WBOT.tmNome or {}
	WBOT.tmAberto = WBOT.tmAberto or {}
	WBOT.tmVivo = WBOT.tmVivo or {}
	local ler = agora >= (WBOT.tmLer or 0)       -- arquivos do time: 1 vez por segundo
	if ler then WBOT.tmLer = agora + 1 end
	local topoX, topoY                     -- canto do menu do 1o membro (o painel "All" fica acima dele)
	for i = 1, WBOT_TM_N do
		local a = WBOT_TmForm(i)
		if a ~= nil then
			local velho = WBOT_TM_ULT[i]
			if velho and SAPI.Equal and not SAPI.Equal(velho, a) then pcall(velho.Hide, velho) end
			WBOT_TM_ULT[i] = a
			local evid, _, _, _, online, _, nome = uiTeamGetMemberInfo(i)
			if evid == nil or not online then nome = nil end
			if ler or nome ~= WBOT.tmNome[i] then
				WBOT.tmVivo[i] = nome ~= nil and WBOT_FollowLerLuta(agora, nome) ~= nil
			end
			local q = nome and WBOT.tmVivo[i] and WBOT_TmQuadro(i)
			if nome and WBOT.tmVivo[i] and not q and not WBOT.tmAvisou then
				WBOT.tmAvisou = true
				WBOT_Log("LOAD team menu: member frame " .. i .. " not found")
			end
			local qx, qy
			if q and q:getVisible() then qx, qy = uiGetWidgetRect(q) end
			if qx == nil then
				if a:getVisible() then a:Hide() end
				WBOT.tmNome[i] = nome
			else
				if nome ~= WBOT.tmNome[i] or not a:getVisible() then
					WBOT.tmNome[i] = nome
					a:Show()
					WBOT_TmDesenhar(i, a, WBOT.tmAberto[nome] == true)
				end
				if ler and WBOT.tmAberto[nome] then WBOT_TmTextos(i, a, nome) end   -- v2.234: Hold/Free, Come/Coming
				local x, y = uiGetWidgetRect(a)
				local tx, ty = qx + WBOT_TM_X, qy + WBOT_TM_Y
				if topoY == nil or ty < topoY then topoX, topoY = tx, ty end
				if x and (x ~= tx or y ~= ty) and a.MoveTo_Offset then pcall(a.MoveTo_Offset, a, tx - x, ty - y) end
				WBOT_TmFrente(agora, i, a, tx, ty, WBOT.tmAberto[nome] == true)
			end
		end
	end
	pcall(WBOT_TmTickTodos, agora, ler, topoX, topoY)
end

-- v2.236: janelinha 0 = painel "All"
function WBOT_TmTickTodos(agora, ler, topoX, topoY)
	local a = WBOT_TmForm(0)
	if a == nil then return end
	local velho = WBOT_TM_ULT[0]
	if velho and SAPI.Equal and not SAPI.Equal(velho, a) then pcall(velho.Hide, velho) end
	WBOT_TM_ULT[0] = a
	if topoY == nil then
		if a:getVisible() then a:Hide() end
		return
	end
	local aberto = WBOT.tmAberto["*"] == true
	if ler then
		local sou = WBOT_SouLider() == true
		if sou ~= WBOT.tmLider then
			WBOT.tmLider = sou
			if a:getVisible() then WBOT_TmDesenhar(0, a, aberto) end
		end
		local b = SAPI.GetChild(a, "btTm0_11")
		if b and sou then
			b:SetText(WBOT.reset and WBOT.reset.manual and "Resetting..." or "Reset team")
			if WBOT_RefazNaoPode(agora) then b:Disable() else b:Enable() end
		end
	end
	WBOT.tmNome[0] = "*"
	if not a:getVisible() then
		a:Show()
		WBOT_TmDesenhar(0, a, aberto)
	elseif ler and aberto then WBOT_TmTextos(0, a, "*") end
	local x, y = uiGetWidgetRect(a)
	local tx, ty = topoX, math.max(0, topoY - WBOT_TM_TODOS_Y)
	if x and (x ~= tx or y ~= ty) and a.MoveTo_Offset then pcall(a.MoveTo_Offset, a, tx - x, ty - y) end
	WBOT_TmFrente(agora, 0, a, tx, ty, aberto)
end
