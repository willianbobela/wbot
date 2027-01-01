-- WBOT modulo 63_entrega: v2.278 o guardador recebe e distribui sozinho; quem recebe busca no correio (aba Gear).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)
-- Usuario (28/12): "enviar automaticamente para quem precisa e usar".
-- Caixa "Share gear by itself" = 2a linha do wbot_keeper_<mundo>.txt (uma vez liga em todos os personagens da pasta).
--   quem tem peca livre que alguem do mundo ganha usando AGORA: manda ao guardador;
--   guardador: abre as cartas do WBOT, da cada peca a quem mais ganha com ela (defesa/ataque, depois cor) e manda;
--   quem recebeu: busca no correio e o 61_vestir veste.
-- So cartas com o assunto WBOT_ENTREGA_TITULO, de personagens da propria pasta. Ninguem manda o que ainda usaria (62).
-- Quando vai: Post Officer a ate WBOT_ENTREGA_PERTO; mais longe so sem seguir ninguem (ou com a bolsa quase cheia).
WBOT_ENTREGA_TITULO = "WBOT gear"
WBOT_ENTREGA_PERTO = 150
WBOT_ENTREGA_CADA = 30          -- s entre conferencias
WBOT_ENTREGA_FALHA = 600        -- s sem tentar depois de uma ida (ou de uma falha)
WBOT_ENTREGA_VIVO = 3 * 86400   -- s: personagem que nao entra ha mais que isso nao recebe
WBOT_ENTREGA_CARTA = 3 * 86400  -- s: registro de envio mais velho que isso nao conta

function WBOT_EntregaAuto(mundo)
	local _, a = WBOT_GuardLer(mundo or WBOT_BestMundoNome())
	return a == true
end

function WBOT_EntregaClique(self)
	local m = WBOT.gearMundo or ""
	local k = WBOT_GuardLer(m)
	WBOT_GuardGravar(m, k, self:getChecked() == true)
	WBOT.entregaProx = nil
	if k == nil and self:getChecked() == true then WBOT_GuardAviso("now pick a character in the list and click Set as keeper") end
end

function WBOT_EntregaSouGuard()
	local k = WBOT_GuardLer(WBOT_BestMundoNome())
	return k ~= nil and string.lower(k) == string.lower(uiGetMyInfo("Role") or "")
end

-- registro dos envios: {t, de, para, cid, cor, plus, niv}
function WBOT_EntregaEnvios()
	local r = {}
	local ok, f = pcall(io.open, WBOT_GuardEnviosArq(), "r")
	if not ok or not f then return r end
	local min = os.time() - WBOT_ENTREGA_CARTA
	for l in f:lines() do
		local c = WBOT_GearCampos((string.gsub(l, "\r$", "")))
		local t = tonumber(c[1])
		if t and t >= min and c[4] then
			table.insert(r, {t = t, de = c[2], para = c[3], cid = tonumber(c[4]) or 0, cor = tonumber(c[5]) or 0, plus = tonumber(c[6]) or 0, niv = tonumber(c[8] or "")})
		end
	end
	f:close()
	return r
end

-- cartas para mim que ainda nao busquei: quantas, hora da mais nova
function WBOT_EntregaPendentes()
	local eu, visto = uiGetMyInfo("Role"), tonumber(WBOT_GetCfg("WBotEntregaT") or "") or 0
	local n, novo = 0, 0
	for _, e in ipairs(WBOT_EntregaEnvios()) do
		if e.para == eu and e.t > visto then n = n + 1; novo = math.max(novo, e.t) end
	end
	return n, novo
end

-- quanto o personagem Q ganha vestindo b agora; nil = nada
function WBOT_EntregaGanho(Q, b)
	local d = WBOT_GEAR.I[b.cid]
	if d == nil or not WBOT_GearServe(b, Q, d[1]) then return nil end
	local v, c = WBOT_VestirValor(b, Q, d[1]), WBOT_GearCorOrdem(b)
	local usados, melhor = {}, nil
	for _, pos in ipairs(WBOT_GEAR_ORDEM) do
		if WBOT_GEAR_POS[pos][1] == d[1] then
			local it = Q.veste[pos]
			local mv = it and WBOT_VestirValor(it, Q, d[1]) or -1
			local mc = it and WBOT_GearCorOrdem(it) or -1
			local best = nil
			for _, x in ipairs(Q.bolsa) do
				if not usados[x] and WBOT_GearServe(x, Q, d[1]) then
					local xv, xc = WBOT_VestirValor(x, Q, d[1]), WBOT_GearCorOrdem(x)
					if xv > mv or (xv == mv and xc > mc) then best, mv, mc = x, xv, xc end
				end
			end
			if best then usados[best] = true end
			local g = nil
			if mv < 0 then g = 1000 + v
			elseif v > mv then g = (v - mv) / math.max(mv, 1)
			elseif v == mv and c > mc then g = 0.0001 * (c - mc) end
			if g and (melhor == nil or g > melhor) then melhor = g end
		end
	end
	return melhor
end

-- os outros personagens do meu mundo, com o que ja esta a caminho deles
function WBOT_EntregaOutros()
	local eu, mundo, agora = uiGetMyInfo("Role"), WBOT_BestMundoNome(), os.time()
	local env = WBOT_EntregaEnvios()
	local r = {}
	for _, P in pairs(WBOT_GearLerTodos()) do
		if P.mundo == mundo and P.nome ~= eu and agora - (P.hora or 0) <= WBOT_ENTREGA_VIVO then
			for _, e in ipairs(env) do
				-- a caminho ate o arquivo dele mostrar que buscou (WBotEntregaT dele nao e visivel daqui): 1 dia
				if e.para == P.nome and (e.t > (P.hora or 0) or agora - e.t < 86400) and not WBOT_EntregaTem(P, e) then
					table.insert(P.bolsa, {oid = "env" .. e.t, cid = e.cid, cor = e.cor, plus = e.plus, niv = e.niv})
				end
			end
			table.insert(r, P)
		end
	end
	return r
end

function WBOT_EntregaTem(P, e)
	for _, x in pairs(P.veste) do if x.cid == e.cid and (x.cor or 0) == e.cor then return true end end
	for _, x in ipairs(P.bolsa) do if x.cid == e.cid and (x.cor or 0) == e.cor and not x.env then return true end end
	return false
end

-- minhas pecas livres e sem uso -> {{b, Q}}: cada uma para quem mais ganha; uma peca muda a conta da proxima
function WBOT_EntregaPlano(P, soSe)
	local livres = WBOT_GuardLista(P, false)
	local r = {}
	if table.getn(livres) == 0 then return r end
	local outros = WBOT_EntregaOutros()
	table.sort(livres, function(a, b)
		local va, vb = WBOT_GearValor(a.cid, a.cor, a.plus, a.niv, 200), WBOT_GearValor(b.cid, b.cor, b.plus, b.niv, 200)
		if va ~= vb then return va > vb end
		return tostring(a.oid) < tostring(b.oid)
	end)
	for _, b in ipairs(livres) do
		local melhor, mg = nil, nil
		for _, Q in ipairs(outros) do
			if soSe == nil or soSe(Q) then
				local g = WBOT_EntregaGanho(Q, b)
				if g and (mg == nil or g > mg or (g == mg and Q.nivel > melhor.nivel)) then melhor, mg = Q, g end
			end
		end
		if melhor then
			table.insert(melhor.bolsa, b)
			table.insert(r, {b, melhor})
		end
	end
	return r
end

function WBOT_EntregaPodeReceber(Q)
	return os.time() >= ((WBOT.entregaRuim or {})[Q.nome] or 0) and (Q.livres == nil or Q.livres >= 2)
end

-- correio aberto e cartas buscadas: monta a lista do que sai
function WBOT_EntregaMontar(B)
	local G = B.gear
	B.correio = WBOT_TabId()
	local P = WBOT_VestirEu()
	if P == nil then return end
	local oids = {}
	for _, it in ipairs((WBOT_BolsaItens())) do oids[tostring(it.oid)] = it end
	local function por(b, dest)
		local it = oids[b.oid]
		if it then
			B.correio[it.oid] = it.cid
			G.nomes[b.oid] = b
			G.destinos[b.oid] = dest
		end
	end
	if G.guard then
		for _, x in ipairs(WBOT_EntregaPlano(P, WBOT_EntregaPodeReceber)) do por(x[1], x[2].nome) end
	elseif G.dest then
		for _, x in ipairs(WBOT_EntregaPlano(P)) do por(x[1], G.dest) end
	end
end

-- correio aberto: pega as cartas do WBOT mandadas pelos meus personagens. Roda ate nao sobrar nenhuma
function WBOT_EntregaReceber(agora, B)
	local G = B.gear
	B.desde = agora
	local R = G.rec
	if R == nil then
		local meus = {}
		for _, P in pairs(WBOT_GearLerTodos()) do meus[P.nome] = true end
		R = {prox = agora + 1.5, tent = WBOT_TabId(), n = 0, meus = meus}
		G.rec = R
		WBOT_Estado("Gear: opening the mail")
	end
	if agora < R.prox then return end
	R.prox = agora + 0.6
	local ok, n, lst = false, nil, nil
	if uiMailGetList then ok, n, lst = pcall(uiMailGetList) end
	if not ok or type(lst) ~= "table" then
		R.vazio = (R.vazio or 0) + 1
		if R.vazio < 5 then return end
		lst = {}
	end
	local function nossa(m)
		return type(m) == "table" and m.Title == WBOT_ENTREGA_TITULO and R.meus[m.SenderName or ""] == true
	end
	if R.oid then                                        -- esperando o item sair da carta
		local ainda = false
		for _, m in pairs(lst) do
			if nossa(m) and type(m.Item) == "table" and m.Item.Icon ~= nil and m.Item.ObjectId == R.oid then ainda = true end
		end
		if ainda and agora < R.ate then return end
		if not ainda then
			R.n = R.n + 1
			WBOT_Log("GEAR got a piece from the mail (" .. tostring(R.de) .. ")")
		end
		R.oid = nil
	end
	local _, livres = WBOT_BolsaItens()
	for k, m in pairs(lst) do
		if nossa(m) and type(m.Item) == "table" and m.Item.Icon ~= nil and (R.tent[m.Item.ObjectId] or 0) < 2 then
			if livres < 1 then R.cheia = true; break end
			R.tent[m.Item.ObjectId] = (R.tent[m.Item.ObjectId] or 0) + 1
			R.oid, R.de, R.ate = m.Item.ObjectId, m.SenderName, agora + 6
			pcall(uiMailGetItem, (tonumber(k) or 1) - 1)
			WBOT_Estado("Gear: getting the pieces from the mail (" .. (R.n + 1) .. ")")
			return
		end
	end
	-- a carta do WBOT ja vazia sai da caixa (so as nossas)
	if uiMailDeleteMail and (R.apagou or 0) < 60 then
		for k, m in pairs(lst) do
			if nossa(m) and (type(m.Item) ~= "table" or m.Item.Icon == nil) and (type(m.Money) ~= "table" or m.Money.Icon == nil) and not R.tent["d" .. tostring(k) .. ":" .. tostring(m.StartTime)] then
				R.tent["d" .. tostring(k) .. ":" .. tostring(m.StartTime)] = 1
				R.apagou = (R.apagou or 0) + 1
				pcall(uiMailDeleteMail, (tonumber(k) or 1) - 1)
				return
			end
		end
	end
	G.receber = false
	local pend, novo = WBOT_EntregaPendentes()
	if pend > 0 and not R.cheia and (R.n >= pend or os.time() - novo > 7200) then WBOT_SetCfg("WBotEntregaT", tostring(novo)) end
	WBOT_Log(string.format("GEAR mail: %d piece(s) received, %d expected%s", R.n, pend, R.cheia and ", bag full" or ""))
	WBOT_EntregaMontar(B)
end

function WBOT_EntregaIr(motivo)
	local agora = WBOT_Agora()
	local guard = WBOT_EntregaSouGuard()
	WBOT.bolsaSemAte = nil
	WBOT.entregaProx = agora + WBOT_ENTREGA_FALHA
	WBOT.bolsa = {inicio = agora, ini = WBOT_GuardaIniCaca(), correio = WBOT_TabId(), so = "correio",
		gear = {dest = not guard and WBOT_GuardLer(WBOT_BestMundoNome()) or nil, nomes = {}, tirei = {}, destinos = {}, receber = true, guard = guard, auto = true}}
	WBOT_Log("GEAR going to the Post Officer: " .. motivo)
end

-- a carta para esse personagem nao saiu (nome apagado, caixa cheia): 1 dia sem mandar para ele; segue com as outras
function WBOT_EntregaFalhou(B, oid)
	local G = B.gear
	if G == nil or not G.guard then return false end
	local d = G.destinos[tostring(oid)]
	WBOT.entregaRuim = WBOT.entregaRuim or {}
	if d then WBOT.entregaRuim[d] = os.time() + 86400 end
	WBOT_Log("GEAR the letter to " .. tostring(d) .. " did not go")
	for _, oc in ipairs(WBOT_IdLista(B.correio)) do
		local o = oc[1]
		if G.destinos[tostring(o)] == d then B.correio[o] = nil end
	end
	return true
end

function WBOT_EntregaTick(agora)
	if WBOT.bolsa or agora < (WBOT.entregaProx or 0) then return end
	WBOT.entregaProx = agora + WBOT_ENTREGA_CADA
	if not WBOT_EntregaAuto() or not WBOT_GearDados() then return end
	local guard = WBOT_EntregaSouGuard()
	if not guard and WBOT_GuardLer(WBOT_BestMundoNome()) == nil then return end
	if WBOT_VestirOcupado(agora) or WBOT.caveRun or WBOT.segura or WBOT.hell then return end
	local c, x, y = WBOT_Posicao()
	if c == nil or c == WBOT_GQ_CENA or WBOT_FollowEhCave(c) then return end
	local npc = WBOT_BolsaNpc("mail")
	if npc == nil or npc[1] ~= c then return end
	local d = math.sqrt((npc[2] - x) * (npc[2] - x) + (npc[3] - y) * (npc[3] - y))
	if not WBOT.ligado and d > 8 then return end                    -- bot parado: so quem esta ao lado do Post Officer
	local _, livres = WBOT_BolsaItens()
	local perto = d <= WBOT_ENTREGA_PERTO
	local preso = WBOT_FollowLigado() or WBOT_SouMembroTime(agora)  -- seguindo alguem: nao larga o time por isso
	local pend = WBOT_EntregaPendentes()
	if pend > 0 and livres > 0 and (perto or not preso) then WBOT_EntregaIr(pend .. " letter(s) for me"); return end
	if not perto and (preso or (not guard and livres > 3)) then return end
	local P = WBOT_VestirEu()
	if P == nil then return end
	local m1, m2 = uiGetMyInfo("Money")
	if (tonumber(m1) or 0) + (tonumber(m2) or 0) < WBOT_BOLSA_POSTAGEM then return end
	local n = table.getn(WBOT_EntregaPlano(P, guard and WBOT_EntregaPodeReceber or nil))
	if n > 0 then WBOT_EntregaIr(n .. " piece(s) that others need") end
end

-- botao "Send unused" no guardador: buscar as cartas e entregar agora
function WBOT_EntregaAgora()
	if WBOT_VestirEu() == nil then WBOT_GuardAviso("still reading this character, try again"); return end
	if WBOT_BolsaNpc("mail") == nil then WBOT_GuardAviso("no Post Officer known on this map"); return end
	WBOT_EntregaIr("button")
end

-- o Auto sell nao vende: o que o dono vai usar e, com a entrega ligada, o que alguem precisa (guardador: nada livre)
function WBOT_GuardProtege(it)
	local agora = WBOT_Agora()
	local S = WBOT.guardProt
	if S == nil or agora >= S.ate or agora < S.ate - 10 then
		S = {ate = agora + 10, oids = {}}
		WBOT.guardProt = S
		local auto = WBOT_EntregaAuto()
		if not auto and not WBOT_VestirLigado() then return false end
		if not WBOT_GearDados() then S.ate = agora + 60; return false end
		local P = WBOT_VestirEu()
		if P == nil then return false end
		S.oids = WBOT_GuardFicam(P)
		if auto and WBOT_EntregaSouGuard() then
			for _, b in ipairs(P.bolsa) do if WBOT_GuardLivre(b) then S.oids[b.oid] = true end end
		elseif auto then
			for _, x in ipairs(WBOT_EntregaPlano(P)) do S.oids[x[1].oid] = true end
		end
	end
	return S.oids[tostring(it.oid)] == true
end
