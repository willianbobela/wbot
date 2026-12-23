-- ===== v2.228: "Fight back" (dentro / fora de cave) e a volta ao time depois de morrer =====
-- Pedido do usuario: "um dos jogadores do time morre, nasce longe e pra voltar passa por N mobs muito fortes; ele desce
-- da montaria e luta; quando acontece com mais de um, todos descem e lutam e ficam por la, enquanto o tank morre".
--   WBotFbFora / WBotFbCave (caixas "Fight back outside" / "in caves", marcadas se nunca mexidas; substituem o
--     WBotCvAtac, que estava desmarcado em quase todo personagem): desmarcada, no CAMINHO nao para para lutar; no ponto
--     de caca / da quest luta normalmente.
--   WBotCorre ("Died: run back, no fight", marcada se nunca mexida) + WBotCorrePct (padrao 60): depois de morrer volta
--     direto (WBOT.corre), sem lutar, sem descer da montaria e sem defender quem tambem esta voltando, ate chegar perto do
--     lugar da morte, do seguido/capitao ou do ponto do Start. Time em luta = sai do descanso com essa % de vida e nao
--     encanta; morreu de novo na volta = descanso completo ("Back to fight %").
WBOT_CORRE_PERTO = 20     -- chegou: perto do lugar da morte ou de quem eu sigo / do capitao
WBOT_CORRE_MAX = 600      -- s: depois disso volta ao normal

function WBOT_CorreLigado() return WBOT_GetCfg("WBotCorre") ~= "0" end

function WBOT_CorrePct()
	local eb = WBOT_Filho("ebCorre")
	local v = eb and tonumber(eb:getText() or "")
	if v == nil then v = tonumber(WBOT_GetCfg("WBotCorrePct") or "") end
	return v or 60
end

function WBOT_Correndo(agora)
	return WBOT.corre ~= nil and WBOT.corre.fase == "volta" and WBOT.ligado == true
end

function WBOT_FbLigado(emCave)
	if emCave == nil then
		local c = WBOT_Posicao()
		emCave = c ~= nil and WBOT_FollowEhCave(c)
	end
	if emCave then return WBOT_GetCfg("WBotFbCave") ~= "0" end
	return WBOT_GetCfg("WBotFbFora") ~= "0"
end

-- apanhando no caminho: paro para lutar?
function WBOT_FbRevida(agora, emCave)
	if WBOT_Correndo(agora) then return false end
	return WBOT_FbLigado(emCave)
end

-- chamada quando anda (WBOT_Ir): apanhando com a opcao desligada = o status diz por que nao luta
function WBOT_FbAviso(agora)
	if WBOT_Correndo(agora) or agora >= (WBOT.hpCaiuAte or 0) or WBOT_FbLigado() then return end
	WBOT.fbAvisoTxt, WBOT.fbAvisoAte = "Under attack, moving on (Fight back is off)", agora + 0.3
end

-- alguem do time (com o WBOT) em luta?
function WBOT_CorreTimeLuta(agora)
	if uiTeamGetMemberInfo == nil then return false end
	for n = 1, 4 do
		local ok, _, _, _, _, _, _, nome = pcall(uiTeamGetMemberInfo, n)
		if ok and nome ~= nil and tostring(nome) ~= "" then
			local alvo, _, _, _, _, ap = WBOT_FollowLerLuta(agora, tostring(nome))
			if (alvo and alvo ~= 0) or ap then return true end
		end
	end
	return false
end

-- 1 vez por morte
function WBOT_CorreMorreu(agora)
	local C = WBOT.corre
	local c, x, y = WBOT_Posicao()
	local vezes = 0
	if C and C.fase == "volta" then
		vezes = (C.vezes or 0) + 1
		c, x, y = C.c, C.x, C.y          -- morreu na volta: o destino continua o lugar da 1a morte
	end
	if c == nil or x == nil then WBOT.corre = nil; return end
	WBOT.corre = {fase = "morto", c = c, x = x, y = y, vezes = vezes}
end

function WBOT_CorreFim(agora, motivo)
	if WBOT.corre == nil then return end
	if WBOT.corre.fase == "volta" and WBOT_Log then
		pcall(WBOT_Log, string.format("RUN back: done after %d s (%s)", math.floor(agora - (WBOT.corre.ini or agora)), motivo))
	end
	WBOT.corre, WBOT.fbAvisoAte = nil, nil
end

-- quem e a referencia: o seguido (Follow) ou o capitao do time (quest / cave)
function WBOT_CorreRef()
	if WBOT_FollowLigado() and not WBOT.modoQuest and not WBOT.caveRun then
		return WBOT.follow and WBOT.follow.nome
	end
	if not (WBOT.modoQuest or WBOT.caveRun) or uiTeamGetMemberInfo == nil then return nil end
	for n = 1, 4 do
		local ok, _, _, capitao, _, _, _, nome = pcall(uiTeamGetMemberInfo, n)
		if ok and nome ~= nil and tostring(nome) ~= "" and (capitao == true or capitao == 1) then return tostring(nome) end
	end
	return nil
end

-- % de vida para sair do descanso depois de reviver (nil = a normal)
function WBOT_CorreMeta(agora)
	local C = WBOT.corre
	if C == nil or (C.vezes or 0) > 0 or not WBOT_CorreTimeLuta(agora) then return nil end
	return WBOT_CorrePct()
end

-- vivo, no tick (antes e depois do descanso de quem reviveu)
function WBOT_CorreTick(agora)
	local C = WBOT.corre
	if C == nil then return end
	if not WBOT_CorreLigado() or WBOT.soFay or WBOT.bolsa ~= nil or (WBOT_HellAtivo and WBOT_HellAtivo()) then
		WBOT_CorreFim(agora, "not used now")
		return
	end
	if C.fase == "morto" then
		C.fase = "viva"
		WBOT.ultimoAlvo, WBOT.loot = nil, nil     -- o corpo de antes ficou la
	end
	if C.fase == "viva" and WBOT.qReviveu then return end
	local c, x, y = WBOT_Posicao()
	if c == nil or x == nil then return end
	local d = 99999
	if c == C.c then d = math.sqrt((x - C.x) * (x - C.x) + (y - C.y) * (y - C.y)) end
	if C.fase == "viva" then
		C.fase, C.ini = "volta", agora
		if d > WBOT_CORRE_PERTO and WBOT_Log then
			pcall(WBOT_Log, string.format("RUN back: from %d %d,%d to %d %d,%d (death place), not fighting on the way%s", c, math.floor(x),
				math.floor(y), C.c, math.floor(C.x), math.floor(C.y), C.vezes > 0 and ", again" or ""))
		end
	end
	if d <= WBOT_CORRE_PERTO then return WBOT_CorreFim(agora, "back at the place") end
	if agora - C.ini > WBOT_CORRE_MAX then return WBOT_CorreFim(agora, "time limit") end
	local ref = WBOT_CorreRef()
	if ref then
		local idl, pos, _, _, _, _, _, _, _, _, _, corre = WBOT_FollowLerLuta(agora, ref)
		if idl == nil then                       -- sem o WBOT dele: distancia do Follow (mapa do time)
			if WBOT.followDist and WBOT.followDist <= WBOT_CORRE_PERTO and agora - (WBOT.followDistT or -99) < 3 then
				return WBOT_CorreFim(agora, "with " .. ref)
			end
		elseif pos and pos[1] == c and not corre
				and math.sqrt((x - pos[2]) * (x - pos[2]) + (y - pos[3]) * (y - pos[3])) <= WBOT_CORRE_PERTO then
			return WBOT_CorreFim(agora, "with " .. ref)
		end
	elseif not WBOT.modoQuest and not WBOT.caveRun and not WBOT_FollowLigado() and WBOT_Distancia() <= WBOT_CHEGOU_VOLTA + 3 then
		return WBOT_CorreFim(agora, "at the hunt point")
	end
	if WBOT.modoQuest and WBOT.qNoPonto and string.sub(tostring(WBOT.qNoPonto), 1, 5) ~= "cave:" then
		return WBOT_CorreFim(agora, "at the quest place")
	end
	WBOT.fbAvisoTxt = d < 99999 and string.format("Running back, not fighting (%d)", math.floor(d)) or "Running back, not fighting (other map)"
	WBOT.fbAvisoAte = agora + 0.3
end

function WBOT_FbCarregar()
	for _, p in ipairs({{"cbFbFora", "WBotFbFora"}, {"cbFbCave", "WBotFbCave"}, {"cbCorre", "WBotCorre"}}) do
		local cb = WBOT_Filho(p[1])
		if cb then cb:SetChecked(WBOT_GetCfg(p[2]) ~= "0") end
	end
end
