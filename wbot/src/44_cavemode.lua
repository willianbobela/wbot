-- WBOT modulo 44_cavemode: v2.156 "Cave mode" do time (pedido do usuario).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)
--
-- O lider (capitao do time) liga "Cave mode" na aba Team: ninguem do time revive sozinho (nem o lider; a caixa
-- "Revive and keep trying" e o reviver do modo Quest nao valem) e a Fay revive quem morre (tecla "Revive key" da aba
-- Fay, 12_fay). O lider grava o modo no campo 17 do wbot_luta_<nome>.txt; cada membro le o do lider. Sem time, ou com
-- um lider sem o WBOT, vale a caixa do proprio personagem.
-- Morto no cave mode: o bot fica ligado esperando e manda "WBOTU" (wbot_client.py) a cada WBOT_CAVEMODE_ACEITA s =
-- o mesmo que o "Yes" da caixa "[X] is trying to revive you here": aceita assim que a Fay termina o Revive Spell,
-- sem esperar a caixa. Sem pedido pendente o servidor ignora. O reviver automatico do proprio jogo (o contador da
-- janela de morte) continua: o WBOT nao consegue segurar esse.
WBOT_CAVEMODE_ACEITA = 1.0     -- s entre um aceite e outro (morto)
WBOT_CAVEMODE_CACHE = 1.0      -- s de cache do modo (le o arquivo do lider)

function WBOT_CaveModeMeu()
	return WBOT_GetCfg("WBotCaveMode") == "1"
end

function WBOT_CaveModeCarregar()
	local cb = WBOT_Filho("cbCaveMode")
	if cb then cb:SetChecked(WBOT_CaveModeMeu()) end
	pcall(WBOT_CaveModeDesenhar, WBOT_Agora())
end

function WBOT_CaveModeClique(self)
	WBOT_SetCfg("WBotCaveMode", (self:getChecked() == true) and "1" or "0")
	WBOT.cmCache = nil
	if WBOT_Log then pcall(WBOT_Log, "CAVEMODE my box " .. ((self:getChecked() == true) and "ON" or "OFF")) end
	pcall(WBOT_CaveModeDesenhar, WBOT_Agora())
end

-- nome do capitao do time (nil = sou eu, ou sem time)
function WBOT_CaveModeLider()
	if uiTeamGetMemberInfo == nil then return nil end
	for n = 1, 4 do
		local ok, _, _, capitao, _, _, _, nome = pcall(uiTeamGetMemberInfo, n)
		if ok and nome ~= nil and tostring(nome) ~= "" and (capitao == true or capitao == 1) then
			return tostring(nome)
		end
	end
	return nil
end

-- true = cave mode valendo para mim; 2o retorno = nome do lider de quem veio (nil = minha caixa)
function WBOT_CaveModeAtivo(agora)
	agora = agora or WBOT_Agora()
	local C = WBOT.cmCache
	if C and agora < C.ate then return C.v, C.lider end
	local v, lider = WBOT_CaveModeMeu(), nil
	local nl = WBOT_CaveModeLider()
	if nl and WBOT_FollowLerLuta then
		local ok, _, _, _, _, _, _, _, _, _, cm = pcall(WBOT_FollowLerLuta, agora, nl)
		if ok and cm ~= nil then v, lider = cm, nl end   -- lider sem WBOT = vale a minha caixa
	end
	WBOT.cmCache = {v = v, lider = lider, ate = agora + WBOT_CAVEMODE_CACHE}
	if WBOT.cmUlt ~= v and WBOT_Log then
		pcall(WBOT_Log, "CAVEMODE " .. (v and "ON" or "OFF") .. (lider and (" (leader " .. lider .. ")") or " (my box)"))
	end
	WBOT.cmUlt = v
	return v, lider
end

-- o que gravo no arquivo do time (campo 17): o modo valendo para mim
function WBOT_CaveModeGravar(agora)
	local ok, v = pcall(WBOT_CaveModeAtivo, agora)
	return (ok and v) and 1 or 0
end

function WBOT_CaveModeDesenhar(agora)
	local lb = WBOT_Filho("lbCaveModeSt")
	if lb == nil then return end
	local v, lider = WBOT_CaveModeAtivo(agora)
	local s
	if v then
		s = "Cave mode: ON" .. (lider and (" (leader " .. lider .. ")") or "")
	else
		s = "Cave mode: off" .. (lider and (" (leader " .. lider .. ")") or "")
	end
	if WBOT.cmTexto ~= s then
		WBOT.cmTexto = s
		lb:SetText(s)
	end
end

-- morto com o cave mode: nao revive sozinho; aceita o Revive da Fay. Chamado no WBOT_Tick (bot ligado) e no
-- OnUpdate (bot parado).
function WBOT_CaveModeMorto(agora, ligado)
	if not WBOT.cmMorto then
		WBOT.cmMorto = agora
		if WBOT_Log then pcall(WBOT_Log, "CAVEMODE dead: not reviving myself, waiting for the Fay's Revive") end
	end
	if agora >= (WBOT.cmAceita or 0) then
		WBOT.cmAceita = agora + WBOT_CAVEMODE_ACEITA
		pcall(uiSendTestEvent, "WBOTU")
	end
	if ligado then
		local falta = uiGetAutoReviveTimeLeft and uiGetAutoReviveTimeLeft()
		WBOT_Estado(string.format("Dead (cave mode) - waiting for Fay revive%s",
			falta and (" (game revives in " .. tostring(math.floor(falta)) .. " s)") or ""))
	end
end

-- vivo de novo depois do cave mode
function WBOT_CaveModeReviveu(agora)
	if not WBOT.cmMorto then return end
	if WBOT_Log then pcall(WBOT_Log, string.format("CAVEMODE revived after %d s", math.floor(agora - WBOT.cmMorto))) end
	WBOT.cmMorto, WBOT.cmAceita = nil, nil
	WBOT.alvoId, WBOT.voltando = nil, false
	pcall(uiUserSetTarget, 0)
end

-- OnUpdate (bot parado): o aceite vale tambem jogando na mao
function WBOT_CaveModeOnUpdate(agora)
	if agora >= (WBOT.cmDesenhoProx or 0) then
		WBOT.cmDesenhoProx = agora + 1
		pcall(WBOT_CaveModeDesenhar, agora)
	end
	if WBOT.ligado then return end
	if uiUserIsDead() == true then
		if WBOT_CaveModeAtivo(agora) then WBOT_CaveModeMorto(agora, false) end
	elseif WBOT.cmMorto then
		WBOT_CaveModeReviveu(agora)
	end
end
