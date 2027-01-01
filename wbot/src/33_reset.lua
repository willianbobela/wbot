-- WBOT modulo 33_reset: Reset cave (opcoes gerais da pagina Caves).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- ===== v2.49 (pedido do usuario): "Reset cave" entre uma volta e outra do cave run (o run repete, tambem no modo full) =====
-- Sem time: espera WBOT_RESET_SOLO s FORA da cave. Com time: todos saem da cave, todos saem do time e, so quando todos
-- estao fora das duas coisas, o lider convida de novo (na mesma ordem) e o run continua.
-- Clients do mesmo PC, por arquivo:
--   wbot_reset_<lider>.txt    = "seq id fase" (0 sair da cave, 1 sair do time, 2 convidando, 9 fim) + um nome por linha
--   wbot_resetm_<membro>.txt  = "seq id semTime"
-- O membro so obedece a quem e o capitao do time dele na hora do pedido, com a caixa marcada ou seguindo ele, e so aceita o
-- convite desse capitao (WBOTY<id do personagem>: o patch aceita um convite desse id e mais nenhum).
WBOT_RESET_SOLO = 65          -- s fora da cave sem time (o jogo pede 60+)
WBOT_RESET_PASSO = 0.5
WBOT_RESET_LER = 4
WBOT_RESET_SAIR = 3           -- s entre pedidos de sair do time
WBOT_RESET_CONVITE = 4        -- s entre convites ao mesmo membro
WBOT_RESET_AVISO = 20         -- s numa fase sem andar = diz no chat quem falta
WBOT_RESET_MAX = 300          -- s no total: desiste (o lider para o bot: nao entra numa cave sem reset)
WBOT_RESET_VELHO = 5
WBOT_RESET_RESPOSTA = 30      -- v2.248: s com todos fora da cave esperando cada membro responder; sem resposta = nao desfaz o time
WBOT_RESET_MAO = 3            -- s fora do time; em time de novo depois disso = o jogador refez o time a mao
WBOT_RESET_VISTO = {}

function WBOT_ResetLigado()
	return WBOT_GetCfg("WBotCaveReset") == "1" or WBOT_GqReset()   -- v2.223
end

-- v2.282 (log do time do Char11, 29/12): so o lider tinha a caixa "Reset cave"; os 4 membros, em Follow nele, nao respondiam
-- e o time ficava inteiro. Quem segue o lider (direto ou em cadeia) obedece sem precisar da caixa.
function WBOT_ResetSigo(agora, lider)
	if not (WBOT.ligado and WBOT_FollowLigado() and WBOT.follow and WBOT.follow.nome) then return false end
	local nome = WBOT.follow.nome
	for _ = 1, 4 do
		if nome == lider then return true end
		local a = WBOT_GqLer(agora, nome)
		if a == nil or a.segue == nil or a.segue == "-" or a.segue == WBOT_CfgNome() then return false end
		nome = a.segue
	end
	return nome == lider
end

function WBOT_ResetClique(self)
	WBOT_SetCfg("WBotCaveReset", (self:getChecked() == true) and "1" or "0")
end

-- time agora: {nomes, tem, lider = nome (nil = eu), evid = id do lider (texto so com digitos)}
function WBOT_ResetTime()
	local T = {nomes = {}}
	for i = 1, 4 do
		local ok, evid, _, cap, _, _, _, nome = pcall(uiTeamGetMemberInfo, i)
		if ok and nome ~= nil and tostring(nome) ~= "" then
			table.insert(T.nomes, tostring(nome))
			if cap == true or (type(cap) == "number" and cap ~= 0) then
				T.lider = tostring(nome)
				local _, _, n = string.find(tostring(evid), "^(%d+)$")
				T.evid = n
			end
		end
	end
	T.tem = table.getn(T.nomes) > 0
	return T
end

function WBOT_ResetTem(T, nome)
	for _, n in ipairs(T.nomes) do if n == nome then return true end end
	return false
end

function WBOT_ResetArq(tipo, nome)
	return WBOT_CFG_DIR .. tipo .. string.gsub(tostring(nome), "[^%w_%-]", "_") .. WBOT_MundoSufixo() .. ".txt"
end

function WBOT_ResetGravar(tipo, texto)
	local me = WBOT_CfgNome()
	if me == nil or io == nil or io.open == nil then return end
	WBOT.resetSeq = (WBOT.resetSeq or math.floor(WBOT_Agora() * 10)) + 1
	local ok, f = pcall(io.open, WBOT_ResetArq(tipo, me), "w")
	if ok and f then
		f:write(WBOT.resetSeq .. " " .. texto .. "\n")
		f:close()
	end
end

-- linhas do arquivo, so se ele mudou nos ultimos WBOT_RESET_VELHO s (a 1a leitura so registra: arquivo velho nao vale)
function WBOT_ResetLer(agora, tipo, nome)
	if io == nil or io.open == nil then return nil end
	local arq = WBOT_ResetArq(tipo, nome)
	local ok, f = pcall(io.open, arq, "r")
	if not ok or f == nil then return nil end
	local l = {}
	while true do
		local s = f:read("*l")
		if s == nil then break end
		table.insert(l, s)
	end
	f:close()
	if l[1] == nil then return nil end
	local v = WBOT_RESET_VISTO[arq]
	if v == nil then
		WBOT_RESET_VISTO[arq] = {l[1], -999}
		return nil
	end
	if v[1] ~= l[1] then v[1], v[2] = l[1], agora end
	if agora - v[2] > WBOT_RESET_VELHO then return nil end
	return l
end

function WBOT_ResetLog(s)
	if WBOT_Log then pcall(WBOT_Log, "CAVE reset: " .. s) end
end

function WBOT_ResetSairTime(agora, R)
	if agora < (R.proxSair or 0) then return end
	R.proxSair = agora + WBOT_RESET_SAIR
	R.nSair = (R.nSair or 0) + 1
	R.saiuTime = R.saiuTime or agora
	WBOT_ResetLog("leaving the team, try " .. R.nSair)
	uiSendTestEvent("WBOTL")
	if R.nSair == 4 then
		uiClientMsg("WBOT: could not leave the team. Close and run the new WBOT.bat (it updates the client).", true)
	end
end

-- estou fora de qualquer cave?
function WBOT_ResetFora()
	local c = WBOT_Posicao()
	return c ~= nil and not WBOT_FollowEhCave(c)
end

-- comeca o reset (T = time que tinha DENTRO da cave)
function WBOT_ResetComecar(agora, T)
	T = T or {nomes = {}}
	local R = {desde = agora, faseDesde = agora}
	if not T.tem then
		R.papel, R.ate = "solo", agora + WBOT_RESET_SOLO
	elseif T.lider then
		R.papel, R.lider, R.evid = "membro", T.lider, T.evid
	else
		R.papel, R.fase, R.nomes, R.conv = "lider", 0, T.nomes, {}
		R.id = math.floor(agora * 10) + 1
	end
	WBOT.reset = R
	WBOT_ResetLog("start as " .. R.papel .. (T.tem and (" with " .. table.concat(T.nomes, ", ")) or ""))
end

function WBOT_ResetFim(motivo)
	local R = WBOT.reset
	if R and R.armado then uiSendTestEvent("WBOTY0") end
	if R and R.manual and R.papel == "lider" and motivo == "team is back" then uiClientMsg("WBOT: team rebuilt, pick mode Free", true) end
	if R and R.papel == "lider" then WBOT_ResetGravar("wbot_reset_", R.id .. " 9") end
	if R then WBOT.resetFeito = R.id end
	WBOT.reset = nil
	WBOT_ResetLog("end: " .. motivo)
end

function WBOT_ResetFase(agora, R, f)
	R.fase, R.faseDesde, R.avisou = f, agora, nil
	WBOT_ResetLog("phase " .. f)
end

-- v2.248: ja tinha saido do time e estou num time de novo, ainda na fase de sair = o jogador colocou a mao
function WBOT_ResetMao(agora, R, T)
	if not T.tem then
		R.foraT = R.foraT or agora
		return false
	end
	local t = R.foraT
	R.foraT = nil
	return t ~= nil and (R.nSair or 0) > 0 and agora - t >= WBOT_RESET_MAO
end

-- resposta do membro ao pedido R: nil = nao respondeu, "0" / "1" = 1 fora do time e da cave
function WBOT_ResetResposta(agora, R, nome)
	local l = WBOT_ResetLer(agora, "wbot_resetm_", nome)
	local _, _, id, st = string.find((l and l[1]) or "", "^%d+ (%d+) (%d)")
	if tonumber(id) ~= R.id then return nil end
	return st
end

-- lider: um passo. true = terminou, "mao" = time refeito pelo jogador, "sem" = alguem nao respondeu
function WBOT_ResetLider(agora, R)
	local T = WBOT_ResetTime()
	local falta = {}
	if R.fase == 0 then
		for _, n in ipairs(R.nomes) do
			local _, pos = WBOT_FollowLerLuta(agora, n)
			if pos == nil or WBOT_FollowEhCave(pos[1]) then table.insert(falta, n) end
		end
		R.texto = "waiting to leave the cave: "
		-- v2.223: com todos ja fora da cave o lider saia do time em 0,5 s, antes de os membros lerem o pedido (e ai eles
		-- nao sabiam mais quem era o capitao): a fase 0 dura pelo menos WBOT_RESET_LER s
		-- v2.248 (log do Char30 24/12): sai do time so com a resposta de todos; antes um que nao respondia deixava o lider
		-- saindo do time sem parar
		if table.getn(falta) == 0 then
			for _, n in ipairs(R.nomes) do
				if WBOT_ResetResposta(agora, R, n) == nil then table.insert(falta, n) end
			end
			R.foraCave = R.foraCave or agora
			if table.getn(falta) > 0 then
				R.texto = "no answer from: "
				if agora - R.foraCave > WBOT_RESET_RESPOSTA then
					R.falta = table.concat(falta, ", ")
					return "sem"
				end
			end
		else R.foraCave = nil end
		if table.getn(falta) == 0 and agora - R.faseDesde >= WBOT_RESET_LER then WBOT_ResetFase(agora, R, 1) end
	elseif R.fase == 1 then
		if WBOT_ResetMao(agora, R, T) then return "mao" end
		if T.tem then
			WBOT_ResetSairTime(agora, R)
			table.insert(falta, "my own team")
		end
		for _, n in ipairs(R.nomes) do
			if WBOT_ResetResposta(agora, R, n) ~= "1" then table.insert(falta, n) end
		end
		R.texto = "waiting to leave the team: "
		if table.getn(falta) == 0 then WBOT_ResetFase(agora, R, 2) end
	else
		for _, n in ipairs(R.nomes) do
			if not WBOT_ResetTem(T, n) then table.insert(falta, n) end
		end
		-- v2.257: membros sem o WBOT: convida, sem esperar para sempre (aceitam a mao)
		if table.getn(falta) == 0 and R.outros and agora - R.faseDesde < WBOT_RESET_OUTROS then
			for _, n in ipairs(R.outros) do
				if not WBOT_ResetTem(T, n) then table.insert(falta, n) end
			end
		end
		if table.getn(falta) == 0 then
			-- v2.66 (pedido do usuario): time refeito = Pick Mode "Free" (c2s_team_set_attrib atributo 1, valor 1)
			WBOT_ResetLog("team rebuilt: pick mode Free")
			pcall(uiSendTestEvent, "WBOTF1")
			return true
		end
		-- um por vez, na mesma ordem (o Follow guarda a posicao no time)
		local n = falta[1]
		if agora >= (R.conv[n] or 0) then
			R.conv[n] = agora + WBOT_RESET_CONVITE
			WBOT_ResetLog("inviting " .. n)
			pcall(uiTeamInviteByName, n)
		end
		R.texto = "inviting: "
	end
	WBOT_ResetGravar("wbot_reset_", R.id .. " " .. R.fase .. "\n" .. table.concat(R.nomes, "\n"))
	R.falta = table.concat(falta, ", ")
	return false
end

function WBOT_ResetArmar(agora, R)
	if R.evid == nil or agora < (R.proxArma or 0) then return end
	R.proxArma, R.armado = agora + 2, true
	uiSendTestEvent("WBOTY" .. R.evid)
end

-- membro: um passo. true = terminou
function WBOT_ResetMembro(agora, R)
	local T = WBOT_ResetTime()
	if T.tem and T.lider == R.lider and T.evid then R.evid = T.evid end
	local l = WBOT_ResetLer(agora, "wbot_reset_", R.lider)
	local _, _, id, fase = string.find((l and l[1]) or "", "^%d+ (%d+) (%d)")
	id, fase = tonumber(id), tonumber(fase)
	R.texto, R.falta = "waiting for the leader: ", R.lider
	if id and R.id == nil and fase ~= 9 then
		for i = 2, table.getn(l) do if l[i] == WBOT_CfgNome() then R.id = id end end
	end
	if id and R.id == id then
		R.desde = agora
		if fase == 9 then return true end
		if fase == 1 and WBOT_ResetMao(agora, R, T) then return true end   -- v2.248
		if T.tem and fase == 1 then
			if WBOT_ResetFora() then WBOT_ResetSairTime(agora, R) end
		elseif T.tem and fase == 2 then
			if T.lider == R.lider then return true end
		elseif not T.tem then
			if R.evid == nil then R.texto = "accept the invite by hand from: " end
			WBOT_ResetArmar(agora, R)
		end
	end
	WBOT_ResetGravar("wbot_resetm_", (R.id or 0) .. " " .. ((not T.tem and WBOT_ResetFora()) and 1 or 0))
	return false
end

-- membro que nao esta num cave run (Follow ou bot parado): ve o pedido do capitao do time dele
function WBOT_ResetVigiar(agora)
	if WBOT.reset or agora < (WBOT.resetVigia or 0) then return end
	WBOT.resetVigia = agora + WBOT_RESET_PASSO
	local T = WBOT_ResetTime()
	if not T.tem or T.lider == nil then return end
	local sigo = WBOT_ResetSigo(agora, T.lider)
	if not sigo and not WBOT_ResetLigado() then return end
	local l = WBOT_ResetLer(agora, "wbot_reset_", T.lider)
	local _, _, id, fase = string.find((l and l[1]) or "", "^%d+ (%d+) (%d)")
	if id == nil or tonumber(id) == WBOT.resetFeito or (fase ~= "0" and fase ~= "1") then return end
	for i = 2, table.getn(l) do
		if l[i] == WBOT_CfgNome() then
			WBOT_ResetComecar(agora, T)
			WBOT.reset.sigo = sigo   -- vai ate o fim, mesmo sem a caixa
			return
		end
	end
end

-- no OnUpdate (o membro responde mesmo com o bot parado, se a caixa esta marcada nele)
function WBOT_ResetTick(agora)
	WBOT_ResetVigiar(agora)
	local R = WBOT.reset
	if R == nil or agora < (R.prox or 0) then return end
	R.prox = agora + WBOT_RESET_PASSO
	if not R.manual and not R.sigo and ((R.papel ~= "membro" and not WBOT.ligado) or not WBOT_ResetLigado()) then
		WBOT_ResetFim("stopped by the player")
		return
	end
	if R.papel == "solo" then
		if not WBOT_ResetFora() then R.ate = agora + WBOT_RESET_SOLO end   -- entrou de novo: conta do zero
		R.texto, R.falta = "outside the cave, ", math.max(0, math.ceil(R.ate - agora)) .. " s"
		if agora >= R.ate then WBOT_ResetFim("solo wait done") end
		return
	end
	local fim
	if R.papel == "lider" then fim = WBOT_ResetLider(agora, R) else fim = WBOT_ResetMembro(agora, R) end
	local titulo = R.manual and "Reset team" or "Reset cave"
	if fim == "mao" and R.manual then
		WBOT_ResetFim("team put back by the player")
		return
	elseif fim == "mao" then
		-- o jogador refez o time: nao saio mais dele; so completo o tempo fora da cave
		local ate = math.max(agora + 1, (R.saiuTime or agora) + WBOT_RESET_SOLO)
		WBOT_ResetFim("team put back by the player")
		uiClientMsg("WBOT: team put back by hand, going on without leaving it again.", true)
		WBOT.reset = {papel = "solo", desde = agora, faseDesde = agora, ate = ate}
		return
	elseif fim == "sem" then
		local s = titulo .. " stopped, the team was kept: no answer from " .. tostring(R.falta)
		WBOT_ResetFim(s)
		if R.manual then
			uiClientMsg("WBOT: " .. s .. ". Type -wbotr there (it needs this WBOT version).", true)
			return
		end
		uiClientMsg("WBOT: " .. s .. ". There: bot on (Start) with Follow on, or 'Reset cave' checked, and this WBOT version.", true)
		if WBOT.ligado and WBOT.caveRun and not WBOT_HuntDepois(s) then WBOT_Desligar(s) end
		return
	elseif fim then
		WBOT_ResetFim("team is back")
		return
	end
	if R.papel == "lider" and not R.manual and agora - R.faseDesde > WBOT_RESET_AVISO and not R.avisou then
		R.avisou = true
		uiClientMsg("WBOT: Reset cave " .. R.texto .. R.falta .. " (there: Follow on with the bot running, or Reset cave checked; same PC)", true)
	end
	if agora - R.desde > (R.manual and WBOT_RESET_MANUAL_MAX or WBOT_RESET_MAX) then
		local s = titulo .. " stopped, " .. R.texto .. tostring(R.falta)
		WBOT_ResetFim(s)
		uiClientMsg("WBOT: " .. s, true)
		if WBOT.ligado and not R.manual and WBOT.caveRun and not WBOT_HuntDepois(s) then WBOT_Desligar(s) end
	end
end

-- no tick do bot: true = espera parado. Dentro da cave o membro continua saindo (Follow / cave run); apanhando, luta
function WBOT_ResetEspera(agora)
	local R = WBOT.reset
	if R == nil or not WBOT_ResetFora() or agora < (WBOT.hpCaiuAte or 0) then return false end
	WBOT_IrFim()
	WBOT_Estado((R.manual and "Reset team: " or "Reset cave: ") .. (R.texto or "") .. tostring(R.falta or ""))
	return true
end

-- ===== v2.257 (pedido do usuario): botao "Reset team" do painel All, so para o lider: todos saem do time, o lider convida
-- de novo na mesma ordem e poe o Pick Mode em Free. Mesmo caminho do Reset cave, sem precisar da caixa dele nem do bot
-- ligado: cada membro com o WBOT recebe a ordem "refaz" (54_ordens). Nao vale com alguem dentro de cave.
WBOT_RESET_OUTROS = 45        -- s convidando quem nao tem o WBOT
WBOT_RESET_MANUAL_MAX = 120

function WBOT_SouLider()
	local T = WBOT_ResetTime()
	return T.tem and T.lider == nil, T
end

-- nil = pode; senao o motivo
function WBOT_RefazNaoPode(agora)
	local sou, T = WBOT_SouLider()
	if not sou then return "only the team leader can do that" end
	if WBOT.reset then return "already resetting the team" end
	if not WBOT_ResetFora() then return "not inside caves" end
	for _, n in ipairs(T.nomes) do
		local idl, pos = WBOT_FollowLerLuta(agora, n)
		if idl ~= nil and pos and WBOT_FollowEhCave(pos[1]) then return n .. " is inside a cave" end
	end
	return nil
end

function WBOT_RefazTime()
	local agora = WBOT_Agora()
	local nao = WBOT_RefazNaoPode(agora)
	if nao then uiClientMsg("WBOT: Reset team: " .. nao, true) return end
	local T = WBOT_ResetTime()
	local com, sem = {}, {}
	for _, n in ipairs(T.nomes) do
		if WBOT_FollowLerLuta(agora, n) ~= nil then table.insert(com, n) else table.insert(sem, n) end
	end
	WBOT_ResetComecar(agora, T)
	local R = WBOT.reset
	R.manual, R.nomes, R.outros = true, com, sem
	for _, n in ipairs(com) do WBOT_OrdemMandar(n, "refaz", R.id, true) end
	uiClientMsg("WBOT: Reset team: everyone leaves and is invited again" .. (table.getn(sem) > 0 and
		" (without WBOT, accept by hand: " .. table.concat(sem, ", ") .. ")" or ""), true)
end

-- membro: a ordem chegou
function WBOT_RefazMembro(agora, de, id)
	local T = WBOT_ResetTime()
	if not T.tem or T.lider ~= de or id == nil then return end
	WBOT_ResetComecar(agora, T)
	WBOT.reset.manual, WBOT.reset.id = true, id
end

-- Pick Mode: 1 Free, 2 Dice, 3 Teamlead
function WBOT_PickMode(n)
	if not WBOT_SouLider() then uiClientMsg("WBOT: only the team leader can do that", true) return end
	uiSendTestEvent("WBOTF" .. n)
	uiClientMsg("WBOT: pick mode " .. ({"Free", "Dice", "Leader"})[n], true)
end
