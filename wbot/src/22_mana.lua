-- 22_mana (v2.246, pedido do usuario: "esta acabando a mana muito rapido e e caro repor"; "aguardar sentado quando esta sem
-- mana, so para quem usa mana"; "controle da intensidade que pressionamos os ataques: alta, media e baixa")
-- A pocao de mana comum leva 15 s e para se o personagem anda ou apanha; no Follow o descanso era cortado a cada passo do
-- seguido. Aqui o descanso de mana de quem segue vai ate encher ("Back to fight %") ou ate acabarem os 15 s; so quem apanha
-- levanta antes. A Fay descansando cura quem esta ao alcance, sem andar.
-- v2.247 (pedido do usuario: "mais pensando no bot comum mesmo, nao so no follow"): vale tambem no Start, quest e cave
-- (WBOT_DescMp / WBOT_Descanso): 3 = nao para por mana; 2 = como sempre (ate "Back to fight %"); 1 = mais WBotIntExtra s.
-- Intensidade no Follow (WBotInt): 3 alta = ataca junto com o tank e ajuda em qualquer mob ja em combate, sem ligar para a
-- mana; 2 media (padrao) = o alvo do seguido ate morrer e espera o proximo, mana entre uma luta e outra; 1 baixa = so depois
-- do 1o golpe do seguido, com a mana baixa senta antes de entrar na luta e fica WBotIntExtra s a mais.
WBOT_MANA_POCAO = 15        -- s da pocao
WBOT_MANA_SECA = 8          -- %: as skills nao saem mais: senta mesmo no meio da luta
WBOT_MANA_VALE = 8          -- s sem conseguir sentar nem beber: comeca a contar assim mesmo
WBOT_MANA_COMECA = 25       -- so comeca a descansar ate essa distancia do seguido
WBOT_MANA_LARGA = 60        -- o seguido foi embora: larga e vai atras
WBOT_MANA_LIVRE = 20        -- s sem descansar de novo depois que o tempo acabou
WBOT_MANA_TENTA = 12        -- apertos da pocao por descanso

function WBOT_ManaClasse()
	local _, party = uiGetMyInfo("Role")
	local k = WBOT_TimeClasse(party)
	if k == nil then return nil end
	return k == "fada" or k == "mago" or k == "tamer"      -- monge e assassino usam outra barra
end

-- tecla da pocao de mana de descanso; true = usa mana, mas sem tecla (so senta); nil = nao descansa por mana
function WBOT_DescMp(agora)
	if agora < (WBOT.followAte or 0) then return nil end   -- no Follow quem decide e o WBOT_FollowMana
	if WBOT_Intensidade() == 3 then return nil end
	local k = WBOT_ManaClasse()
	if k == false then return nil end
	return WBOT_Num("ebRMpTecla", nil) or k
end

function WBOT_Intensidade()
	local n = tonumber(WBOT_GetCfg("WBotInt") or "")
	if n == 1 or n == 3 then return n end
	return 2
end

function WBOT_ManaDescansando()
	return WBOT.mana ~= nil and WBOT_Agora() - WBOT.mana.visto <= 3
end

function WBOT_ManaFim(agora, motivo, livre)
	if WBOT.mana == nil then return false end
	local mp, maxmp = uiGetMyInfo("MpSp")
	WBOT_Log(string.format("FOLLOW mana rest over: %s (MP %d%%, %d s)", motivo, math.floor(WBOT_Pct(mp, maxmp)), math.floor(agora - WBOT.mana.ini)))
	WBOT.mana, WBOT.manaLivre = nil, agora + livre
	return false
end

-- true = descansando a mana (o Follow para aqui)
function WBOT_FollowMana(agora, F, m, c, x, y, dist, emLuta, correndo)
	local I = WBOT_Intensidade()
	local R = WBOT.mana
	if I == 3 or not WBOT_ManaClasse() or correndo or c == nil then return WBOT_ManaFim(agora, "off", 0) end
	local mp, maxmp = uiGetMyInfo("MpSp")
	local pmp, pct, volta = WBOT_Pct(mp, maxmp), WBOT_Num("ebRMpPct", 0), WBOT_Num("ebVolta", 90)
	local seca = pmp < math.min(WBOT_MANA_SECA, pct)
	if R and agora - R.visto > 3 then WBOT_ManaFim(agora, "interrupted", 0); R = nil end
	if WBOT_FollowApanhando(agora) then return WBOT_ManaFim(agora, "attacked", WBOT_REVIDAR) end
	if R == nil then
		if pmp >= pct or agora < (WBOT.manaLivre or 0) or F.tele or F.npcV or WBOT.qProx or WBOT.qEntregando or (F.q and F.q.ent) then return false end
		if not m.online or dist > WBOT_MANA_COMECA or WBOT_FollowLootPendente() then return false end
		if not seca then
			local id, _, _, _, _, _, _, _, hp = WBOT_AlvoInfo()
			local meu = id and id ~= 0 and hp and hp > 0 and id == WBOT.alvoLuta
			if meu or (emLuta and I == 2) then return false end   -- media: termina a luta; baixa: termina so o mob dela
		end
		R = {ini = agora, visto = agora, x = x, y = y, parou = agora, n = 0}
		WBOT.mana = R
		WBOT_AlvoSet(0)
		WBOT_Andar("follow:mana", c, x, y)
		WBOT_IrFim()
		WBOT_Log(string.format("FOLLOW mana rest: MP %d%% below %d%% (intensity %d)", math.floor(pmp), pct, I))
	end
	R.visto = agora
	if pmp >= volta then return WBOT_ManaFim(agora, "full", 0) end
	if dist > WBOT_MANA_LARGA then return WBOT_ManaFim(agora, m.nome .. " left", WBOT_MANA_LIVRE) end
	if math.abs(x - R.x) + math.abs(y - R.y) > 0.3 then R.x, R.y, R.parou = x, y, agora end
	local tecla = WBOT_Num("ebRMpTecla", nil)
	if agora - R.parou >= 0.6 then
		-- outra pocao so com a mana ainda abaixo da %: o resto volta sozinho, de graca
		if tecla and pmp < pct and R.n < WBOT_MANA_TENTA then
			local bt = WBOT_Botao(tecla)
			local st = WBOT.pot.rmp
			if st and bt and WBOT_Recarga(bt) ~= nil then st.tent = 0 end   -- em batalha a pocao nao sai: tenta de novo
			if WBOT_UsarPocao(agora, "rmp", tecla, WBOT_EFEITO_DESCANSO) then R.n = R.n + 1 end
		end
		local th = WBOT_Num("ebRHpTecla", nil)
		local hp, maxhp = uiGetMyInfo("Hp")
		if th and WBOT_Pct(hp, maxhp) < WBOT_Num("ebRHpPct", 0) then WBOT_UsarPocao(agora, "rhp", th, WBOT_EFEITO_DESCANSO) end
		if WBOT.descSit and WBOT.descSit.n >= WBOT_DESC_SIT_VEZES and agora >= WBOT.descSit.prox + 3 then WBOT.descSit.n = 0 end
		WBOT_DescSentar(agora)
	end
	local bebeu = WBOT.pot.rmp and WBOT.pot.rmp.conf == nil and WBOT.pot.rmp.prox - WBOT_EFEITO_DESCANSO >= R.ini
	if R.vale == nil and (bebeu or (tecla == nil and WBOT_SentadoEu(agora) == true) or agora - R.ini >= WBOT_MANA_VALE) then R.vale = agora end
	local limite = WBOT_MANA_POCAO + (I == 1 and WBOT_Num("ebIntExtra", 10) or 0)
	local falta = R.vale and limite - (agora - R.vale) or limite
	if falta <= 0 and (dist > 15 or (emLuta and not seca)) then return WBOT_ManaFim(agora, "time is up", WBOT_MANA_LIVRE) end
	if falta > 0 then
		WBOT_FollowSt(string.format("Mana: resting %d%% (to %d%%, %d s)", math.floor(pmp), volta, math.ceil(falta)))
	else
		WBOT_FollowSt(string.format("Mana: resting %d%% (to %d%%)", math.floor(pmp), volta))
	end
	return true
end

-- ===== janela: cartoes de intensidade (aba Attack; as descricoes sao fixas no XML) =====
WBOT_INT_NOMES = {"LOW", "MEDIUM", "HIGH"}
function WBOT_IntDesenhar()
	local n = WBOT_Intensidade()
	for i, t in ipairs(WBOT_INT_NOMES) do
		local bt = WBOT_Filho("btInt" .. i)
		if bt then bt:SetText(i == n and ("> " .. t .. " <") or t) end
		local on = WBOT_Filho("lbIntOn" .. i)            -- termometro: acende ate a escolhida
		if on then if i <= n then on:Show() else on:Hide() end end
		local cx = WBOT_Filho("lbIntSel" .. i)
		if cx then if i == n then cx:Show() else cx:Hide() end end
	end
	local ir = WBOT_Filho("btIntIr")                     -- atalho na secao Follow da aba Team
	if ir then ir:SetText("Attack intensity: " .. WBOT_INT_NOMES[n]) end
end

function WBOT_IntClique(n)
	WBOT_SetCfg("WBotInt", tostring(n))
	if n == 3 then WBOT.mana = nil end
	WBOT.descExtra = nil
	WBOT_IntDesenhar()
end
