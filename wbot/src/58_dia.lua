-- WBOT modulo 58_dia: quantas quests de guilda cada personagem entregou hoje (v2.267).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- Pedido do usuario: "coloque tambem nos outros personagens que acompanham, um marcador diario, reseta as 00:00h do
-- servidor". Todo WBOT carregado (ligado ou nao, lider ou seguidor) conta as suas em ui/wbot_dia_<mundo>_<nome>.txt:
--   "AAAA-MM-DD quest:entregues[x] ..."   (x = o Stone of Sword nao oferece mais hoje, mesmo com menos de 3)
-- O dia vem da hora do servidor (uiGetServerTime, a do calendario do jogo). Ninguem e barrado pelo contador: quem decide e
-- a pedra; se ela oferecer com 3/3, o contador volta a 0. Aparece na aba Team (cada membro) e na Caves ("today n/3").
-- Bateu o limite = o modo dessa cave e desmarcado tambem em quem so segue.
WBOT_DIA_MAX = 3
WBOT_DIA_NOMES = {["5G"] = "RC", ["2G"] = "SC", ["3G"] = "HH"}
WBOT_DIA_ORDEM = {"5G", "2G", "3G"}
WBOT_DIA_SUMIU = 3          -- s fora da lista (pronta antes) = entregue; menos que isso pode ser carregamento de mapa

function WBOT_DiaHoje()
	if uiGetServerTime and uiFormatTime then
		local ok, a, m, d, h, mi = pcall(function() return uiFormatTime(uiGetServerTime()) end)
		a, m, d = tonumber(ok and a), tonumber(m), tonumber(d)
		if a and a > 2000 and m and d then
			return string.format("%04d-%02d-%02d", a, m, d), string.format("%02d:%02d", tonumber(h) or 0, tonumber(mi) or 0), true
		end
	end
	if os and os.date then return os.date("%Y-%m-%d"), os.date("%H:%M"), false end
	return "?", "", false
end

function WBOT_DiaArq(nome)
	local w = string.gsub(WBOT_BestMundoNome(), "[^%w]", "_")
	return WBOT_CFG_DIR .. "wbot_dia_" .. w .. "_" .. string.gsub(tostring(nome), "[^%w_%-]", "_") .. ".txt"
end

-- {[quest] = {n, fechada}} de hoje
function WBOT_DiaLer(nome)
	local r = {}
	local ok, f = pcall(io.open, WBOT_DiaArq(nome), "r")
	if not ok or f == nil then return r end
	local l = f:read("*l")
	f:close()
	local _, _, dia, resto = string.find(l or "", "^(%S+) ?(.*)$")
	if dia ~= WBOT_DiaHoje() then return r end
	for q, n, x in WBOT_Itera(resto, "(%d+):(%d+)(x?)") do r[tonumber(q)] = {tonumber(n), x == "x"} end
	return r
end

function WBOT_DiaGravar(D)
	local t = {}
	for q, v in pairs(D.n) do table.insert(t, q .. ":" .. v[1] .. (v[2] and "x" or "")) end
	table.sort(t)
	local ok, f = pcall(io.open, WBOT_DiaArq(D.nome), "w")
	if ok and f then
		f:write(D.dia .. " " .. table.concat(t, " ") .. "\n")
		f:close()
	end
end

function WBOT_DiaMuda(D, q, n, x, porque)
	D.n[q] = {n, x and true or false}
	WBOT_DiaGravar(D)
	WBOT_GqLog(string.format("today: quest %d %d/%d%s (%s)", q, n, WBOT_DIA_MAX, x and " closed" or "", porque))
	if n >= WBOT_DIA_MAX or x then D.desmarca = true end
end

-- as quests do modo acabaram por hoje?
function WBOT_DiaFeito(n, k)
	local K = WBOT_KILL[k]
	if K == nil or K.pega == nil then return false end
	for _, q in ipairs(K.pega) do
		if n[q] == nil or (n[q][1] < WBOT_DIA_MAX and not n[q][2]) then return false end
	end
	return true
end

-- 1 vez por segundo, bot ligado ou nao (WBOT_FollowGravar)
function WBOT_DiaTick(agora, me)
	if me == nil or agora < (WBOT.diaProx or 0) or WBOT_CFG_DIR == nil then return end
	WBOT.diaProx = agora + 1
	local dia, hora, servidor = WBOT_DiaHoje()
	local D = WBOT.dia
	if D == nil or D.nome ~= me or D.dia ~= dia then
		if D == nil or D.nome ~= me then
			WBOT_GqLog(string.format("today: %s %s (%s clock; this PC %s)", dia, hora, servidor and "server" or "PC", (os and os.date) and os.date("%Y-%m-%d %H:%M") or "?"))
			D = {nome = me, dia = dia, n = WBOT_DiaLer(me), pronta = {}, aceita = {}}
		else                                     -- 00:00 do servidor
			WBOT_GqLog("today: new day " .. dia .. ", counters back to 0")
			D.dia, D.n, D.desmarca = dia, {}, nil
			WBOT_DiaGravar(D)
		end
		WBOT.dia = D
	end
	local c = WBOT_Posicao()
	if c == nil then return end                  -- carregando
	for _, k in ipairs(WBOT_DIA_ORDEM) do
		for _, q in ipairs(WBOT_KILL[k] and WBOT_KILL[k].pega or {}) do
			local v = D.n[q] or {0, false}
			if WBOT_QEstaAceita(q) then
				if D.aceita[q] == false and (v[1] >= WBOT_DIA_MAX or v[2]) then
					WBOT_DiaMuda(D, q, v[1] >= WBOT_DIA_MAX and 0 or v[1], false, "offered again")
					D.desmarca = nil
				end
				D.aceita[q], D.sumiu = true, D.sumiu or {}
				D.sumiu[q] = nil
				local pr = uiTaskCanFinishTask(q) == true
				-- estava pronta e agora esta aceita e incompleta (2 leituras) = entregou e ja pegou a proxima
				D.volta = D.volta or {}
				if D.pronta[q] and not pr then
					D.volta[q] = (D.volta[q] or 0) + 1
					if D.volta[q] >= 2 then
						D.volta[q], D.pronta[q] = nil, false
						WBOT_DiaMuda(D, q, v[1] + 1, v[2], "delivered and taken again")
					end
				else D.pronta[q], D.volta[q] = pr, nil end
			elseif D.aceita[q] and D.pronta[q] then
				D.sumiu = D.sumiu or {}
				D.sumiu[q] = D.sumiu[q] or agora
				if agora - D.sumiu[q] >= WBOT_DIA_SUMIU then
					D.aceita[q], D.pronta[q], D.sumiu[q] = false, false, nil
					WBOT_DiaMuda(D, q, v[1] + 1, v[2], "delivered")
				end
			else D.aceita[q] = false end
		end
	end
	if D.desmarca and WBOT.caveRun == nil then  -- com o modo rodando quem desmarca e o WBOT_GqParar
		D.desmarca = nil
		local k = WBOT_GetCfg("WBotCaveRun") or ""
		if WBOT_DiaFeito(D.n, k) then
			WBOT_SetCfg("WBotCaveRun", "")
			uiClientMsg("WBOT: guild quest done for today: the cave mode was unchecked (Caves tab).", true)
			pcall(WBOT_CRDesenhar)
		end
	end
end

-- o Stone of Sword nao ofereceu (WBOT_GqPasso)
function WBOT_DiaRecusou()
	local D = WBOT.dia
	if D == nil then return end
	for _, q in ipairs(WBOT_GqLista(false)) do
		local v = D.n[q] or {0, false}
		if not WBOT_QEstaAceita(q) and not v[2] and v[1] < WBOT_DIA_MAX then WBOT_DiaMuda(D, q, v[1], true, "not offered") end
	end
end

-- "RC 3/3 SC 1/3" ("" = nenhuma hoje). HH tem 2 quests: soma (n/6)
function WBOT_DiaTexto(nome, so)
	local n = (WBOT.dia and WBOT.dia.nome == nome) and WBOT.dia.n or WBOT_DiaLer(nome)
	local t = {}
	for _, k in ipairs(WBOT_DIA_ORDEM) do
		local soma, max, fechada, algo = 0, 0, true, false
		for _, q in ipairs(WBOT_KILL[k] and WBOT_KILL[k].pega or {}) do
			local v = n[q]
			max = max + WBOT_DIA_MAX
			if v then soma, algo = soma + math.min(v[1], WBOT_DIA_MAX), true end
			if v == nil or not v[2] then fechada = false end
		end
		local s = soma .. "/" .. max .. ((fechada and soma < max) and " closed" or "")
		if so == k then return s end
		if algo and so == nil then table.insert(t, WBOT_DIA_NOMES[k] .. " " .. s) end
	end
	return table.concat(t, " ")
end
