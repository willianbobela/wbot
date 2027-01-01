-- WBOT modulo 72_moon: quests diarias de Moon Dragon Village (v3.15).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)
--
-- Pedido do usuario (30/12, print com as 5): "em quests crie uma opcao pra fazer diarias de moon dragon village".
-- As cinco sao do Bulletin Board 5013 (1459,1370, cena 17), 1 vez por dia cada, nivel 61+ (task.dat t_248 / t_23c):
-- 1 item que cai por sorte dos monstros de uma area, entregue a 5 NPCs da vila. Caixa "Moon Dragon Village" na aba Quest
-- (WBotQMoon): no modo Quest vai ao quadro, pega as que faltam hoje, faz todas e so depois entrega; depois segue o resto
-- (marcadas, Auto pick, hunt point). WBotQMoonDia = "AAAA-MM-DD;1436,1437" = entregues hoje (dia do servidor). O que o
-- quadro nao oferece (ja feita na mao) fica 1 h sem perguntar.
WBOT_MOON_QUESTS = {1436, 1437, 1438, 1439, 1440}
WBOT_MOON_NIVEL = 61
WBOT_MOON_NPC = {17, 1459, 1370, "Bulletin Board", 5013}
WBOT_MOON_NAO = 3600         -- s sem perguntar de uma quest que o quadro nao ofereceu
WBOT_MOON_FALHOU = 900       -- s sem tentar quando nao chegou / o dialogo nao abriu

-- v3.24: o botao "Start dailies" (antes uma caixa que entrava em qualquer Start)
function WBOT_MoonLigado() return WBOT_QModo() == "moon" end

function WBOT_MoonEh(id)
	for _, q in ipairs(WBOT_MOON_QUESTS) do if q == id then return true end end
	return false
end

-- entregues hoje: {[id] = true}
function WBOT_MoonFeitas()
	local r = {}
	local _, _, dia, l = string.find(WBOT_GetCfg("WBotQMoonDia") or "", "^([^;]+);(.*)$")
	if dia == nil or dia ~= WBOT_DiaHoje() then return r end
	for id in WBOT_Itera(l, "(%d+)") do r[tonumber(id)] = true end
	return r
end

function WBOT_MoonEntregou(id)
	if not WBOT_MoonEh(id) then return end
	local f, t = WBOT_MoonFeitas(), {}
	f[id] = true
	for _, q in ipairs(WBOT_MOON_QUESTS) do if f[q] then table.insert(t, tostring(q)) end end
	local dia = WBOT_DiaHoje()
	WBOT_SetCfg("WBotQMoonDia", dia .. ";" .. table.concat(t, ","))
	if WBOT_Log then pcall(WBOT_Log, "QUEST Moon Dragon dailies: " .. id .. " delivered (" .. table.getn(t) .. " of 5 today)") end
	pcall(WBOT_MoonDesenhar)
end

function WBOT_MoonNivel()
	return tonumber((uiGetMyInfo("Exp"))) or 0
end

-- ainda por pegar hoje
function WBOT_MoonFaltam(agora)
	local r = {}
	if not WBOT_MoonLigado() or WBOT_MoonNivel() < WBOT_MOON_NIVEL then return r end
	local f, nao = WBOT_MoonFeitas(), WBOT.moonNao or {}
	for _, q in ipairs(WBOT_MOON_QUESTS) do
		if not f[q] and (nao[q] or 0) <= agora and not WBOT_QAceitaJa(q) and not WBOT_QBloqQuest(q) then table.insert(r, q) end
	end
	return r
end

-- aceitas = marcadas (menos a que o jogador desmarcou clicando); devolve quantas aceitas
function WBOT_MoonMarcar()
	if not WBOT_MoonLigado() then return 0 end
	if WBOT.qSel == nil then WBOT_QCarregarSel() end
	local des, n, mudou = nil, 0, false
	for _, q in ipairs(WBOT_MOON_QUESTS) do
		if WBOT_QAceitaJa(q) then
			n = n + 1
			if not WBOT.qSel[q] then
				des = des or WBOT_QDesCarregar()
				if not des[q] then WBOT.qSel[q], mudou = true, true end
			end
		end
	end
	if mudou then
		pcall(WBOT_QSalvarSelG)
		local p = WBOT_QPainel()
		if p and p:getVisible() then pcall(WBOT_QDesenhar) end
	end
	return n
end

function WBOT_MoonPendente()
	return WBOT_MoonMarcar() > 0 or table.getn(WBOT_MoonFaltam(WBOT_Agora())) > 0
end

-- alguma diaria marcada ainda por fazer: faz todas antes de entregar (quem recebe fica tudo na vila)
function WBOT_MoonTodas(lista, agora)
	if not WBOT_MoonLigado() then return false end
	for _, v in ipairs(lista) do
		if WBOT_MoonEh(v[1]) and WBOT.qSel[v[1]] and (WBOT.qPular[v[1]] or 0) <= agora and uiTaskCanFinishTask(v[1]) ~= true then return true end
	end
	return false
end

-- modo Quest: vai ao quadro pegar as que faltam; true = cuidou
function WBOT_MoonPegar(agora)
	if WBOT.qProx or WBOT.qEntregando or agora < (WBOT.moonAte or 0) or WBOT_SouMembroTime(agora) then return false end
	local l = WBOT_MoonFaltam(agora)
	if table.getn(l) == 0 then return false end
	local c, x, y = WBOT_Posicao()
	local n = WBOT_MOON_NPC
	if c == nil or WBOT_MapaSemCaminho(c, n[1], agora) then return false end
	local ida = WBOT_RotaDist(c, x, y, n[1], n[2], n[3]) or 0
	WBOT.qProx = {npc = {n[1], n[2], n[3], n[4], n[5]}, ate = agora + 240 + math.min(ida, 3000) / 2, falas = 0, proxFalar = agora,
		tentou = {}, alvo = l[1], moon = true}
	WBOT_Estado("Moon Dragon dailies: going to the Bulletin Board")
	if WBOT_Log and WBOT.moonLogN ~= table.getn(l) then
		WBOT.moonLogN = table.getn(l)
		pcall(WBOT_Log, "QUEST Moon Dragon dailies: to take " .. table.concat(l, ","))
	end
	return true
end

-- dialogo do quadro: troca o alvo por uma que ele oferece
function WBOT_MoonDialogo(px, texto)
	for _, q in ipairs(WBOT_MoonFaltam(WBOT_Agora())) do
		if string.find(texto, "task:TryAccept%?id=" .. q .. "[^%d]") then px.alvo = q return end
	end
end

-- o quadro abriu e nao oferece nenhuma das que faltam (feitas na mao hoje)
function WBOT_MoonNaoTem()
	local agora = WBOT_Agora()
	local l = WBOT_MoonFaltam(agora)
	WBOT.moonNao = WBOT.moonNao or {}
	for _, q in ipairs(l) do WBOT.moonNao[q] = agora + WBOT_MOON_NAO end
	if WBOT_Log then pcall(WBOT_Log, "QUEST Moon Dragon dailies: the board does not offer " .. table.concat(l, ",")) end
	pcall(WBOT_MoonDesenhar)
end

function WBOT_MoonFalhou(porque)
	WBOT.moonAte = WBOT_Agora() + WBOT_MOON_FALHOU
	if WBOT_Log then pcall(WBOT_Log, "QUEST Moon Dragon dailies: " .. porque .. ", trying again in 15 min") end
end

function WBOT_MoonDesenhar()
	local lb = WBOT_QFilho("lbQMoonSt")
	if lb == nil then return end
	local n, a, x = 0, 0, 0
	local f, nao = WBOT_MoonFeitas(), WBOT.moonNao or {}
	for _, q in ipairs(WBOT_MOON_QUESTS) do
		if f[q] then n = n + 1
		elseif WBOT_QAceitaJa(q) then a = a + 1
		elseif (nao[q] or 0) > WBOT_Agora() then x = x + 1 end
	end
	local lv = WBOT_MoonNivel()
	if lv > 0 and lv < WBOT_MOON_NIVEL then lb:SetText("Needs level " .. WBOT_MOON_NIVEL .. " (you are " .. lv .. ")")
	else
		lb:SetText("Today: " .. n .. " of 5 delivered" .. (a > 0 and (", " .. a .. " in progress") or "") ..
			(x > 0 and (", " .. x .. " not offered") or ""))
	end
end
