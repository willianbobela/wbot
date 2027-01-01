-- WBOT v2.77: entrar sozinho no personagem depois da fila ("Queue to Login"), so no client oficial.
-- Carregado pelo gancho da fila (wbot_client.py) na tela de personagens, sem o resto do WBOT. Roda no Lua 5.0 do jogo.
-- Nao mexe em conta, senha nem PIN: so escolhe o personagem e chama o mesmo uiCharEnterGame do botao Enter Game.

WLOGIN = WLOGIN or {modo = "auto", t = 0, armada = nil, fase = nil, quando = 0, vezes = 0, alvo = nil, nome = nil}
WLOGIN_ESPERA = 8        -- s com o Cancel na tela antes de entrar
WLOGIN_REPETE = 32       -- s entre tentativas (o botao do jogo tem recarga de 30 s)
WLOGIN_VEZES = 10
WLOGIN_VALE = 120        -- s depois da fila para a lista de personagens chegar
WLOGIN_MODOS = {auto = "Auto (marked)", esq = "Left", centro = "Center", dir = "Right", off = "Off"}
-- posicao na tela -> indice da lista (lay_select_character2: 0 no centro, 1 a direita, 2 a esquerda)
WLOGIN_INDICE = {esq = 2, centro = 0, dir = 1}

function WLOGIN_Modo(m)
	WLOGIN.modo = m
	WLOGIN.fase, WLOGIN.alvo = nil, nil
end

-- v3.8: cfg por mundo (00_base, WBOT_NomeArq). mundo = nil: o que foi escolhido na lista de mundos
function WLOGIN_MundoChave(w)
	w = string.gsub(tostring(w or ""), "%s*[%[%(]%s*[Nn][Ee][Ww]%s*[%]%)]", "")
	return (string.gsub(w, "[^%w]", "_"))
end

function WLOGIN_Cfg(nome, mundo)
	mundo = mundo or WLOGIN_MUNDO_ATUAL
	if mundo == nil or mundo == "" then return (WLOGIN_CfgLer(nome, "")) end
	local v, tem = WLOGIN_CfgLer(nome, "@" .. WLOGIN_MundoChave(mundo))
	if tem then return v end
	v = WLOGIN_CfgLer(nome, "")                      -- de antes da v3.8: so se era deste mundo
	local w = v.WBotEntraMundo
	if w and w ~= "" and WLOGIN_MundoChave(w) ~= WLOGIN_MundoChave(mundo) then return {} end
	return v
end

function WLOGIN_CfgLer(nome, sfx)
	local limpo = string.gsub(nome, "[^%w]", function(ch) return string.format("_%02x", string.byte(ch)) end) .. sfx
	local v = {}
	local ok, f = pcall(io.open, (WLOGIN_DIR or "ui/") .. "wbot_" .. limpo .. ".cfg", "r")
	if ok and f then
		for linha in f:lines() do
			local _, _, k, x = string.find(linha, "^([%w_]+)=(.*)$")
			if k then v[k] = string.gsub(x, "\r$", "") end
		end
		f:close()
	end
	return v, ok and f ~= nil
end

function WLOGIN_Quantos()
	local ok, n = pcall(uiCharGetRoleCount, true)
	if ok and type(n) == "number" then return n end
	return 0
end

-- nome, nil se nao pode entrar (bloqueado, congelado/em exclusao ou a trocar de nome)
function WLOGIN_Personagem(i)
	local ok, nome, _, _, preso, renomear, congelado = pcall(uiCharGetRoleInfo, i, true)
	if not ok or type(nome) ~= "string" or nome == "" then return nil end
	if type(preso) == "number" and preso > 0 then return nil, nome end
	if congelado == true or renomear == true then return nil, nome end
	return nome, nome
end

-- indice, nome, motivo (quando nao ha quem entrar)
function WLOGIN_Escolher()
	local n = WLOGIN_Quantos()
	-- v2.191/2.225: volta depois da queda: sempre o mesmo personagem (mesmo com Off ou sem marca)
	if WLOGIN_REATIVAR and WLOGIN_REATIVAR ~= "" then
		for i = 0, n - 1 do
			local nome = WLOGIN_Personagem(i)
			if nome and string.lower(nome) == string.lower(WLOGIN_REATIVAR) then return i, nome end
		end
	end
	-- v3.0: personagem escolhido no painel de times: ele ou ninguem
	if WLOGIN_QUEM then
		for i = 0, n - 1 do
			local nome, todo = WLOGIN_Personagem(i)
			if nome and string.lower(nome) == string.lower(WLOGIN_QUEM) then return i, nome end
			if todo and string.lower(todo) == string.lower(WLOGIN_QUEM) then return nil, nil, todo .. " can not enter now" end
		end
		return nil, nil, WLOGIN_QUEM .. " is not in this account and world"
	end
	if WLOGIN.modo == "off" and not WLOGIN_QUALQUER then return nil, nil, "Off" end
	local pos = WLOGIN_INDICE[WLOGIN.modo]
	if pos then
		if pos >= n then return nil, nil, "no character in that position" end
		local nome, todo = WLOGIN_Personagem(pos)
		if nome == nil then return nil, nil, tostring(todo or "?") .. " can not enter now" end
		return pos, nome
	end
	local mi, mn, mt
	for i = 0, n - 1 do
		local nome = WLOGIN_Personagem(i)
		if nome then
			local c = WLOGIN_Cfg(nome)
			if c.WBotEntra == "1" then
				local t = tonumber(c.WBotEntraT or "") or 0
				if mt == nil or t > mt then mi, mn, mt = i, nome, t end
			end
		end
	end
	if mi then return mi, mn end
	if WLOGIN_QUALQUER then                       -- v3.10: conta nova do painel: o 1o que pode entrar
		for i = 0, n - 1 do
			local nome = WLOGIN_Personagem(i)
			if nome then return i, nome end
		end
	end
	return nil, nil, "no marked character in this account"
end

function WLOGIN_Visivel(w)
	local ok, v = pcall(function() return w:getVisible() end)
	return ok and v == true
end

function WLOGIN_NaFila()
	local ok, f = pcall(uiGetglobal, "laySelectChar.frmGameWatting")
	return ok and f ~= nil and WLOGIN_Visivel(f)
end

-- o PIN, se aparecer, e do jogador: espera
function WLOGIN_Pin()
	for _, n in ipairs({"lbLayerSelectChar", "lbLayerSelectChar1", "lbLayerSelectChar2"}) do
		local ok, f = pcall(uiGetglobal, "laySelectChar." .. n .. ".frmPin")
		if ok and f ~= nil and WLOGIN_Visivel(f) then return true end
	end
	return false
end

function WLOGIN_Botoes(self)
	local lb = SAPI.GetChild(self, "lbWL")
	if lb then lb:SetText("After queue: " .. (WLOGIN_MODOS[WLOGIN.modo] or "?")) end
end

function WLOGIN_Caixa(self, txt)
	local f = SAPI.GetChild(self, "frmWL")
	if f == nil then return end
	if txt == nil then
		if WLOGIN_Visivel(f) then f:Hide() end
		return
	end
	local lb = SAPI.GetChild(f, "lbWL2")
	if lb then lb:SetText(txt) end
	if not WLOGIN_Visivel(f) then f:ShowAndFocus() end
end

function WLOGIN_Cancelar()
	WLOGIN.armada, WLOGIN.fase, WLOGIN.alvo, WLOGIN.vezes = nil, nil, nil, 0
end


function WLOGIN_Tick(self, delta)
	local W = WLOGIN
	W.t = W.t + (tonumber(delta) or 0) / 1000
	-- a tela de personagens ficou sem rodar depois do pedido = entrou no mundo: voltando a ela nao entra de novo
	local real = os.time()
	if W.fase == "pediu" and W.real and real - W.real > 5 then WLOGIN_Cancelar() end
	W.real = real
	if WLOGIN_NaFila() then
		W.armada, W.fase, W.alvo, W.vezes = W.t, nil, nil, 0
		WLOGIN_Caixa(self, nil)
		return
	end
	if W.armada == nil then WLOGIN_Caixa(self, nil); return end
	local n = WLOGIN_Quantos()
	if n <= 0 then
		-- depois de pedir para entrar a lista some: saiu da tela
		if W.fase == "pediu" then WLOGIN_Cancelar() end
		if W.armada and W.t - W.armada > WLOGIN_VALE then WLOGIN_Cancelar() end
		WLOGIN_Caixa(self, nil)
		return
	end
	if WLOGIN_Pin() then
		W.fase, W.alvo = nil, nil
		WLOGIN_Caixa(self, nil)
		return
	end
	if W.modo == "off" and not (WLOGIN_REATIVAR and WLOGIN_REATIVAR ~= "") and not WLOGIN_QUEM and not WLOGIN_QUALQUER then WLOGIN_Cancelar(); return end
	if W.fase == nil then
		local i, nome, motivo = WLOGIN_Escolher()
		if i == nil then
			WLOGIN_Caixa(self, "Auto enter: " .. motivo .. ". Choose by hand.")
			return
		end
		W.fase, W.alvo, W.nome, W.quando = "conta", i, nome, W.t + WLOGIN_ESPERA
	end
	if W.fase == "conta" then
		local falta = W.quando - W.t
		if falta > 0 then
			WLOGIN_Caixa(self, "Entering with " .. W.nome .. " in " .. math.ceil(falta) .. " s")
			return
		end
		-- confere de novo: a lista pode ter mudado
		if WLOGIN_Personagem(W.alvo) ~= W.nome then W.fase = nil; return end
		pcall(uiCharSelectRole, W.alvo)
		W.fase, W.quando = "escolheu", W.t + 1
	elseif W.fase == "escolheu" then
		if W.t < W.quando then return end
		local ok, atual = pcall(uiCharGetCurrentRoleIndex)
		if ok and type(atual) == "number" and atual ~= W.alvo then
			-- o jogo nao aceitou (ou o jogador trocou): nunca entra num personagem diferente do anunciado
			W.vezes = W.vezes + 1
			if W.vezes >= WLOGIN_VEZES then WLOGIN_Cancelar(); return end
			W.fase, W.quando = "conta", W.t + WLOGIN_ESPERA
			return
		end
		W.vezes = W.vezes + 1
		W.fase, W.quando = "pediu", W.t + WLOGIN_REPETE
		WLOGIN_Mundo(W.nome)
		pcall(uiCharEnterGame)
	elseif W.fase == "pediu" then
		WLOGIN_Caixa(self, "Entering with " .. W.nome .. "... (try " .. W.vezes .. ")")
		if W.t < W.quando then return end
		if W.vezes >= WLOGIN_VEZES then WLOGIN_Cancelar(); return end
		W.fase, W.quando = "conta", W.t + 1
	end
end

-- ===== opcional: abrir o WBOT e dar Start ao chegar no mundo =====
-- Nao ha chat nem widget nosso no mundo ainda: embrulha por um instante uma funcao que o jogo chama o tempo todo no
-- mundo (coordenadas do minimapa) e devolve a original assim que o WBOT foi pedido.
-- v2.191/2.225: o WBOT.bat entrou de novo depois da queda ("jogar ... R"): o bot volta como estava (WBotVivo do cfg,
-- gravado a cada 10 s com o bot ligado e apagado no Stop). Devolve true se cuidou do Start.
function WLOGIN_Reativar(eu, cfg)
	local alvo = WLOGIN_REATIVAR
	if alvo == nil then return false end
	if alvo ~= "" and string.lower(alvo) ~= string.lower(eu) then return false end
	WLOGIN_REATIVAR = nil
	local _, _, t, mundo, modo = string.find(cfg.WBotVivo or "", "^(%d+);(.-);(%a*)$")
	if t == nil then return false end                 -- o bot estava parado: nada a ligar
	if os.time() - tonumber(t) > 86400 then return false end
	local R = {quest = string.find(modo, "q") ~= nil, rota = (string.find(modo, "m") and "moon") or (string.find(modo, "p") and "rep") or string.find(modo, "r") ~= nil, recon = true,
		semCave = string.find(modo, "x") ~= nil}      -- v3.11: seguia / cacava: nao comeca a cave marcada
	pcall(uiClientMsg, "WBOT: reconnected after the drop, starting the bot again" .. (R.quest and " (quests)" or ""), true)
	if WBOT_Tick ~= nil and WBOT ~= nil then
		if not WBOT.ligado then WBOT_RELIGAR = R end   -- o WBOT continua carregado: o tick liga de novo
		return true
	end
	R.t = os.time()
	WLOGIN_RELIGAR = R
	uiSendTestEvent("WBOTR")
	return true
end

-- v2.233 (Char21/Char23, 23/12: reabertos depois da queda e o bot veio desligado): o embrulho da funcao do minimapa nunca
-- disparou no client oficial. Quem chama agora e o frm_wbot_sys.lua (WSYS_Chegou), que o jogo carrega ao entrar no
-- mundo; o embrulho fica de reserva. Vale uma vez por entrada.
-- v3.4: entrou por um time do painel (wbot_time_ativo.txt, gravado pelo WBOT.bat): o WBOT abre sozinho para montar o time.
-- v3.7: esta num time do wbot_times.txt sem ter entrado por ele = "abre": so abre o WBOT, que forma o time
-- Devolve nil (sem time), "segue" (o time cuida do bot; o "+ Start" do personagem nao vale) ou "nada"
function WLOGIN_TimePainel(eu)
	local dir = WLOGIN_DIR or "ui/"
	local function linhas(arq)
		local r = {}
		local ok, f = pcall(io.open, dir .. arq, "r")
		if ok and f then
			for l in f:lines() do
				local c = {}
				for x in string.gfind(string.gsub(l, "\r$", "") .. "\t", "([^\t]*)\t") do table.insert(c, x) end
				table.insert(r, c)
			end
			f:close()
		end
		return r
	end
	local id, t
	for _, c in ipairs(linhas("wbot_time_ativo.txt")) do
		if c[2] == eu and (WLOGIN_MUNDO_ATUAL == nil or c[1] == "" or WLOGIN_MundoChave(c[1]) == WLOGIN_MundoChave(WLOGIN_MUNDO_ATUAL)) then id, t = c[3], tonumber(c[4]) end
	end
	if id == "-" then return nil end                       -- "Enter alone"
	local X = linhas("wbot_times.txt")
	if id and t and os.time() - t <= 172800 then
		for _, c in ipairs(X) do
			if c[1] == "T" and c[2] == id then return (c[6] == "nada" or c[6] == "volta" or c[6] == "parado") and c[6] or "segue" end
		end
	end
	local n, dele = 0, false
	for _, c in ipairs(X) do
		if c[1] == "T" then
			if dele and n > 1 then return "abre" end
			n, dele = 0, false
		elseif c[1] == "M" and c[4] ~= "?" then
			n = n + 1
			if c[4] == eu and (WLOGIN_MUNDO_ATUAL == nil or c[3] == "" or WLOGIN_MundoChave(c[3]) == WLOGIN_MundoChave(WLOGIN_MUNDO_ATUAL)) then dele = true end
		end
	end
	return (dele and n > 1) and "abre" or nil
end

function WLOGIN_Chegou(eu)
	local alvo = WLOGIN_ALVO
	WLOGIN_ALVO = nil
	local volta = WLOGIN_REATIVAR ~= nil
	-- v3.8: "back as it was" do time: o bot liga como estava da ultima vez (se nao foi parado com Stop)
	local okT, time = pcall(WLOGIN_TimePainel, eu)
	if okT and time == "volta" and not volta then WLOGIN_REATIVAR = eu end
	local function diz(t) if WCONTA_Log then pcall(WCONTA_Log, "in the world with " .. tostring(eu) .. ": " .. t) end end
	local cfg = WLOGIN_Cfg(eu)
	if WLOGIN_Reativar(eu, cfg) then diz("starting the bot again as it was"); return end   -- volta depois da queda
	WLOGIN_REATIVAR = nil
	if volta then diz("the bot was stopped before the drop: not starting it") end
	local abriu = false
	if okT and time then
		diz("team from the panel: opening WBOT")
		if WBOT_OnTick == nil and WBOT_Tick == nil then uiSendTestEvent("WBOTR"); abriu = true end
		if time == "segue" or time == "parado" or time == "volta" then return end
	end
	if eu ~= alvo or cfg.WBotEntraStart ~= "1" then return end
	-- v2.184: o wbot_<nome>.cfg e por nome; o mesmo nome em outro mundo (ex.: personagem de teste) nao da Start
	if WLOGIN_MUNDO_ATUAL == nil or cfg.WBotEntraMundo == nil or WLOGIN_MundoChave(cfg.WBotEntraMundo) ~= WLOGIN_MundoChave(WLOGIN_MUNDO_ATUAL) then
		pcall(uiClientMsg, "WBOT: auto Start skipped (" .. tostring(WLOGIN_MUNDO_ATUAL) .. " is not the world saved for " .. eu .. ": " .. tostring(cfg.WBotEntraMundo) .. ")", true)
		return
	end
	if volta then return end       -- parado com Stop antes da queda: nem o "+ Start" liga
	diz("auto Start")
	WBOT_ENTRA_PEDIDO = eu
	if WBOT_OnTick == nil and WBOT_Tick == nil and not abriu then uiSendTestEvent("WBOTR") end
end

function WLOGIN_Mundo(nome)
	local chave = "layWorld_frmMapEx_lbUserPos_OnUpdate"
	local orig = getfenv(0)[chave]
	WLOGIN_ALVO = nome
	if type(orig) ~= "function" or WLOGIN_EMBRULHO then return end
	WLOGIN_EMBRULHO = true
	WBOT_ENTRA_PEDIDO = nil
	local quadros = 0
	getfenv(0)[chave] = function(a, b, c)
		orig(a, b, c)
		quadros = quadros + 1
		if quadros < 60 then return end
		local ok, eu = pcall(uiGetMyInfo, "Role")
		if not ok or eu == nil or eu == "" then return end
		getfenv(0)[chave] = orig
		WLOGIN_EMBRULHO = nil
		WLOGIN_Cancelar()
		WLOGIN_Chegou(eu)
	end
end
