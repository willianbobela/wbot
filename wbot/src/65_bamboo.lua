-- WBOT modulo 65_bamboo: todas as quests da Bamboo Valley na melhor rota (v2.281).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- Pedido do usuario: "faca a melhor rota para as quests relacionadas a bamboo cave". Modo "19Q" da aba Caves. Dados do
-- client oficial (task.dat / npc.dat / npclocation):
--   dentro: 1675 Seize Treasures back (5 Stolen Property dos Lurker / Barren Blader), 1676 Battle in Bamboo Valley
--   (10 Flying Centipede + 10 Flying Snake), 1677 Exterminate Evil Chieftain (6 Lurker, 6 Barren Blader e o boss), 1682
--   Different Identities (falar com 4 pessoas); fora, nos mesmos NPCs: 103 (carta do Wounded Panda para o White Cloud
--   Master, que e a entrada da cave) e 104 (5 Apotropaion Letter das Green Bamboo Snake, ao sul da entrada).
-- Uma volta so: Panda -> Master -> cobras -> Master / cave -> Evil Chieftain -> Myth Stele ao lado dele (teleporta para a
-- porta) -> Master -> Panda. Rota de dentro: 913 passos (menor caminho entre os mobs pedidos e as 4 pessoas, com o
-- bloqueio do .blb); com a estela nao volta os 255 ate a saida.
-- Usa a lista de mobs do 46_cavequest (com K.passos no lugar do Stone of Sword do 47_guilda). Quem segue (Follow) pega,
-- fala com as 4 pessoas e entrega sozinho; quem roda o modo espera.
WBOT_KILL["19Q"] = {cena = 19, nome = "Bamboo Valley", quests = {1675, 1676, 1677, 1682},
	lista = {
		[1675] = {[5321] = 1, [5322] = 1}, [1676] = {[5323] = 1, [5324] = 1},
		[1677] = {[5321] = 1, [5322] = 1, [5325] = 1}, [1682] = {[5339] = 1, [5340] = 1, [5341] = 1, [5342] = 1},
	},
	alvos = {{5321, "Lurker", 6}, {5322, "Barren Blader", 6}, {5323, "Flying Centipede", 10}, {5324, "Flying Snake", 10},
		{5325, "Evil Chieftain", 1}, {5339, "Scout's Information", 1}, {5340, "Spy's Information", 1},
		{5341, "Survivor's Letter", 1}, {5342, "Caravan Seal", 1}},
	itens = {[1675] = {4989, "Stolen Property", 5, {5321, 5322}}},          -- item que cai de qualquer um dos tipos
	falas = {[5339] = {1682, 5576, "Scout's Information", "Scout of Cloud Mountain", 668, 145},
		[5340] = {1682, 5577, "Spy's Information", "Monk Huian", 546, 95},
		[5341] = {1682, 5578, "Survivor's Letter", "Caravan Survivor", 567, 221},
		[5342] = {1682, 5579, "Caravan Seal", "Caravan Captain", 715, 218}},
	estela = {83, 82},                                                       -- Myth Stele -> porta da cave
	passos = {
		{f = 5, npc = {1, 332, 157, "Wounded Panda", 40}, q = {1675, 103}},
		{f = 6, npc = {1, 397, 185, "White Cloud Master", 41}, q = {103}},
		{f = 5, npc = {1, 397, 185, "White Cloud Master", 41}, q = {104, 1676, 1677, 1682}},
		{caca = 104, tipo = 6, nome = "Green Bamboo Snake", cena = 1,          -- areas do npc_assign
			pts = {{413, -20}, {406, -62}, {387, -104}, {347, -102}, {353, -132}, {391, -158}, {471, -103}}},
		{f = 6, npc = {1, 397, 185, "White Cloud Master", 41}, q = {104}},
		{cave = true},
		{f = 6, npc = {1, 397, 185, "White Cloud Master", 41}, q = {1676, 1677, 1682}},
		{f = 6, npc = {1, 332, 157, "Wounded Panda", 40}, q = {1675}},
	},
	pontos = {
		{658, 85, m = {5322}}, {686, 86, m = {5322}}, {717, 81, m = {5322}}, {714, 98, m = {5322}}, {685, 99, m = {5322}},
		{662, 106, m = {5322}}, {680, 140, m = {5321}}, {693, 159, m = {5321}}, {702, 180, m = {5321}}, {710, 205, m = {5321}},
		{715, 218, m = {5342}, fala = 5342}, {682, 181, m = {5321}}, {675, 161, m = {5321}}, {668, 196, m = {5321}, res = true},
		{689, 198, m = {5321}, res = true}, {676, 212, m = {5321}, res = true}, {661, 212, m = {5321}, res = true},
		{700, 216, m = {5321}, res = true}, {662, 127, m = {5321}, res = true}, {718, 135, m = {5322}, res = true},
		{733, 142, m = {5322}, res = true}, {743, 135, m = {5322}, res = true}, {744, 111, m = {5322}, res = true},
		{729, 120, m = {5322}, res = true}, {731, 99, m = {5322}, res = true}, {668, 145, m = {5339}, fala = 5339},
		{635, 143, m = {5323}}, {629, 130, m = {5323}}, {607, 147, m = {5323}}, {599, 163, m = {5324}}, {600, 181, m = {5324}},
		{597, 200, m = {5324}}, {582, 213, m = {5324}}, {567, 221, m = {5341}, fala = 5341}, {553, 214, m = {5324}},
		{544, 198, m = {5324}}, {562, 190, m = {5324}}, {564, 169, m = {5324}}, {582, 172, m = {5324}},
		{580, 192, m = {5324}, res = true}, {546, 175, m = {5324}, res = true}, {585, 147, m = {5323}}, {565, 147, m = {5324}},
		{547, 152, m = {5323}}, {542, 130, m = {5323}}, {561, 125, m = {5323}}, {545, 110, m = {5323}},
		{546, 95, m = {5340}, fala = 5340}, {562, 104, m = {5323}}, {563, 85, m = {5323}}, {581, 97, m = {5323}, res = true},
		{580, 119, m = {5323}, res = true}, {npc = 5325, m = {5325}},
	}}
WBOT_BV_VER = 2.5            -- s lendo os arquivos de quem me segue em cada passo
WBOT_BV_FALA_MAX = 40        -- s no maximo em cada pessoa (com a espera de quem segue)
WBOT_BV_CACA_MAX = 600       -- s nas cobras sem o contador mudar
WBOT_BV_ENTRADAS = 3         -- vezes que entra de novo se saiu sem terminar

function WBOT_BvLigado(run)
	return run ~= nil and run.kill ~= nil and WBOT_KILL[run.kill] ~= nil and WBOT_KILL[run.kill].passos ~= nil
end

function WBOT_BvLog(s)
	if WBOT_Log then pcall(WBOT_Log, "CAVE quests: " .. s) end
end

-- lista do passo atual: ao pegar, sem as que ja terminei (de uma vez so)
function WBOT_BvLista(p)
	local r = {}
	for _, q in ipairs(p.q or {}) do
		if p.f == 6 or WBOT_QEstaAceita(q) or uiTaskIsFinished(q) ~= true then table.insert(r, q) end
	end
	return r
end

-- quest aceita e ainda incompleta, minha ou de quem me segue
function WBOT_BvIncompleta(agora, qs)
	local s = WBOT_GqSeguidores(agora)
	for _, q in ipairs(qs) do
		if WBOT_QEstaAceita(q) and uiTaskCanFinishTask(q) ~= true then return true end
		for _, a in ipairs(s) do
			local Q = WBOT_QTemLer(a.nome)
			if Q and Q.tem[q] and not Q.pronta[q] then return true end
		end
	end
	return false
end

function WBOT_BvPasso(agora, run, i)
	local g, K = run.gq, WBOT_KILL[run.kill]
	g.passo = i
	local p = K.passos[i]
	WBOT.gqPasso, WBOT.bvCaca = p and p.f and i or nil, nil
	if WBOT.gqG then WBOT_GqFechar() end
	WBOT.semCaca = false
	if p == nil then return end
	WBOT_GqFase(agora, g, p.f or 2)
	WBOT_BvLog(string.format("step %d/%d %s", i, table.getn(K.passos),
		p.f and ((p.f == 5 and "take at " or "deliver at ") .. p.npc[4]) or p.caca and p.nome or "cave"))
end

function WBOT_BvAcabou(run)
	local g = run.gq
	local txt = (g.feitas or 0) > 0 and string.format("Bamboo Valley quests: delivered %d", g.feitas)
		or "Bamboo Valley quests: nothing to do (level 10+, or already finished)"
	WBOT.gqRepu, WBOT.gqPasso = nil, nil
	uiClientMsg("WBOT: " .. txt, true)
	WBOT_BvLog(txt)
	if (g.feitas or 0) > 0 and WBOT_HuntDepois(txt) then return end
	WBOT_SetCfg("WBotCaveRun", "")                      -- quests de uma vez so
	pcall(WBOT_CRDesenhar)
	WBOT_Desligar(txt)
end

-- fora da cave: true = cuidando; false = caca aqui; nil = segue para a cave
function WBOT_BvCaveRun(agora, run)
	local K = WBOT_KILL[run.kill]
	if run.gq == nil then
		run.gq = {feitas = 0, entradas = 0}
		WBOT_BvPasso(agora, run, 1)
	end
	local g = run.gq
	local p = K.passos[g.passo]
	if p == nil then WBOT_BvAcabou(run) return true end
	local segue = WBOT_GqSeguidores(agora)
	if p.cave then
		if WBOT_BvIncompleta(agora, K.quests) and g.entradas < WBOT_BV_ENTRADAS then return nil end
		WBOT_BvPasso(agora, run, g.passo + 1)
		return true
	end
	if p.caca then
		if not WBOT_BvIncompleta(agora, {p.caca}) then
			WBOT_BvPasso(agora, run, g.passo + 1)
			return true
		end
		return WBOT_BvCaca(agora, run, p)
	end
	if g.eu == nil then                                 -- a minha parte
		local tem, pronta, todas, np = WBOT_GqEu()
		if p.f == 6 then
			if pronta then g.minha = math.max(g.minha or 0, np) end
			if not pronta then
				g.feitas = g.feitas + (g.minha or 0)
				g.minha, g.eu = nil, "ok"
				WBOT_GqFechar()
			else
				local r = WBOT_GqPasso(agora, "entregar")
				if r == "nao" then g.eu, g.minha = r, nil end
				return true
			end
		elseif todas then g.eu = "ok"
		else
			g.eu = WBOT_GqPasso(agora, "pegar")
			return true
		end
		g.euT = agora
	end
	if segue[1] and agora - g.desde < WBOT_BV_VER then
		WBOT_IrFim()
		WBOT_Estado("Quests: checking the team")
		return true
	end
	local falta = WBOT_GqFalta(agora, g)
	if falta[1] and agora - (g.euT or g.desde) < WBOT_GQ_ESPERA then
		if WBOT_Posicao() == p.npc[1] and WBOT_QDist(p.npc) > 15 then WBOT_QIr(agora, p.npc) else WBOT_IrFim() end
		WBOT_Estado("Quests: waiting " .. table.concat(falta, ", ") .. (p.f == 6 and " to deliver at " or " to take at ") .. p.npc[4])
		return true
	end
	if falta[1] then WBOT_BvLog("gave up waiting " .. table.concat(falta, ", ")) end
	WBOT_BvPasso(agora, run, g.passo + 1)
	return true
end

-- saiu da cave
function WBOT_BvSaiu(agora, run, fim)
	local g = run.gq or {feitas = 0, entradas = 0}
	run.gq = g
	g.entradas = (g.entradas or 0) + 1
	run.estela = nil
	local K = WBOT_KILL[run.kill]
	for i, p in ipairs(K.passos) do if p.cave then g.passo = i end end
	if fim or not WBOT_BvIncompleta(agora, K.quests) then WBOT_BvPasso(agora, run, g.passo + 1) end
end

-- cobras da 104: anda pelas areas e ataca so elas
function WBOT_BvCaca(agora, run, p)
	local B = WBOT.bvCaca
	local c, x, y = WBOT_Posicao()
	if c == nil then return true end
	local cont = WBOT_QAssinatura and tostring(WBOT_QAssinatura(p.caca)) or ""
	if B == nil then
		B = {i = 1, desde = agora, cont = cont}
		local md
		for i, q in ipairs(p.pts) do
			local d = math.abs(q[1] - x) + math.abs(q[2] - y)
			if c == p.cena and (md == nil or d < md) then B.i, md = i, d end
		end
		WBOT.bvCaca = B
	end
	if B.cont ~= cont then B.cont, B.desde = cont, agora end
	if agora - B.desde > WBOT_BV_CACA_MAX then
		WBOT_BvLog("no progress with " .. p.nome .. ", going on")
		WBOT_BvPasso(agora, run, run.gq.passo + 1)
		return true
	end
	if WBOT_FollowLootPendente() then
		WBOT.ini, WBOT.semCaca = {c, x, y}, true
		WBOT_IrFim()
		return false
	end
	local loc = {p.cena, p.pts[B.i][1], p.pts[B.i][2], p.nome}
	local id, nome, _, _, _, _, _, _, hp = WBOT_AlvoInfo()
	local bom = id and id ~= 0 and hp and hp > 0 and nome == p.nome and ((WBOT.ignorados or {})[id] or 0) <= agora
	if not bom and c == p.cena and agora >= (B.prox or 0) then
		B.prox = agora + 0.6
		local melhor, md
		for _, oid in ipairs(WBOT_RotaObjs(p.tipo)) do
			if ((WBOT.ignorados or {})[oid] or 0) <= agora then
				pcall(WBOT_AlvoSet, oid)
				local tid, _, _, _, _, _, _, _, thp = WBOT_AlvoInfo()
				local d = WBOT_AlvoDist() or 999
				if tid == oid and thp and thp > 0 and d <= 500 and (md == nil or d < md) then melhor, md = oid, d end
			end
		end
		if melhor then bom = WBOT_AlvoPedir(agora, "quest:bv", WBOT_PRIO_QUEST, melhor, 3, p.nome)
		else pcall(WBOT_AlvoSet, 0) end
	end
	if bom then
		B.vazio = nil
		WBOT.ini, WBOT.semCaca = {c, x, y}, false
		WBOT_IrFim()
		return false
	end
	WBOT.semCaca = true
	if c == p.cena and WBOT_QDist(loc) <= 6 then
		B.vazio = B.vazio or agora
		if agora - B.vazio < 1.5 then return true end
		B.vazio, B.i = nil, math.mod(B.i, table.getn(p.pts)) + 1
		WBOT_IrFim()
		return true
	end
	WBOT_QIr(agora, loc)
	WBOT_Estado(string.format("Quests: looking for %s", p.nome))
	return true
end

-- ===== dentro da cave =====
-- falta falar com esta pessoa?
function WBOT_BvFalta(K, tipo)
	local f = K.falas and K.falas[tipo]
	if f == nil or not WBOT_QEstaAceita(f[1]) or uiTaskCanFinishTask(f[1]) == true then return false end
	return WBOT_QItemFalta(f[1], f[2], f[3]) and WBOT_AcharItem(f[2]) == nil
end

-- perto dela: fala (o servidor da o item na conversa) e fecha o dialogo
function WBOT_BvFalar(agora, K, tipo)
	local f = K.falas[tipo]
	local E = WBOT.bvE
	if E == nil or E.tipo ~= tipo then E = {tipo = tipo, n = 0, prox = 0}; WBOT.bvE = E end
	local dlg = uiGetglobal("layWorld.frmDialogerEx")
	if dlg and dlg:getVisible() then
		E.visto = E.visto or agora
		if agora - E.visto >= 0.8 then E.visto = nil; WBOT_QEsconde("layWorld.frmDialogerEx") end
	else
		E.visto = nil
		WBOT_NpcAbrirDialogo(agora, E, "talk", K.cena, f[5], f[6], f[4], tipo)
	end
	WBOT_Estado("Quests: talking to " .. f[4])
end

-- ponto de conversa da rota: true = parado aqui; nil = pronto
function WBOT_BvPonto(agora, R, rota, p)
	local K = rota.kill
	if R.falaP ~= p then R.falaP, R.falaIni = p, agora end
	if agora - R.falaIni > WBOT_BV_FALA_MAX then
		WBOT_BvLog("gave up at " .. K.falas[p.fala][4])
		R.pulou = R.pulou or {}
		R.pulou[R.i] = true
		return nil
	end
	R.alvo = agora
	WBOT.semCaca = true
	if WBOT_BvFalta(K, p.fala) then WBOT_BvFalar(agora, K, p.fala) return true end
	local v = WBOT_KillFalta(agora, K).falta[p.fala]
	if v then WBOT_Estado("Quests: waiting " .. tostring(v[3]) .. " to talk to " .. K.falas[p.fala][4]) return true end
	return nil
end

-- quem segue, dentro da cave: passa por uma das 4 pessoas = fala com ela. true = cuidando
function WBOT_BvSegue(agora, K)
	local c, x, y = WBOT_Posicao()
	if c ~= K.cena or x == nil or agora < (WBOT.bvFora or 0) then return false end
	for tipo, f in pairs(K.falas or {}) do
		local d = math.sqrt((x - f[5]) * (x - f[5]) + (y - f[6]) * (y - f[6]))
		if d <= 18 and not WBOT_AstarParede(c, x, y, f[5], f[6]) and WBOT_BvFalta(K, tipo) then
			if WBOT.bvSeg ~= tipo then WBOT.bvSeg, WBOT.bvSegT = tipo, agora end
			if agora - WBOT.bvSegT > WBOT_BV_FALA_MAX then WBOT.bvSeg, WBOT.bvFora = nil, agora + 60 return false end
			if d > 4 and WBOT_AstarIr(agora, "bv:fala", c, f[5], f[6]) == "andando" then
				WBOT_Estado("Quests: going to " .. f[4])
				return true
			end
			WBOT_IrFim()
			WBOT_BvFalar(agora, K, tipo)
			return true
		end
	end
	return false
end

-- lista feita: Myth Stele ao lado do boss -> porta. true = cuidando
function WBOT_BvEstela(agora, run, c, x, y)
	local K = WBOT_KILL[run.kill]
	if run.estela == "fim" or K.estela == nil or WBOT_ESTACOES == nil then return false end
	local e = WBOT_ESTACOES[K.estela[1]]
	WBOT.follow = WBOT.follow or {}
	local F = WBOT.follow
	F.ruim = F.ruim or {}
	if run.estela == nil then
		local s = WBOT_ESTACOES[K.estela[2]]
		if e == nil or math.abs(s[2] - x) + math.abs(s[3] - y) < 60 or (F.ruim[K.estela[1]] or 0) > agora then
			run.estela = "fim"
			return false
		end
		run.estela = "indo"
		run.T = {de = K.estela[1], para = K.estela[2], ini = agora, seguiu = true}
		WBOT_QEsconde("layWorld.frmDialogerEx")
		WBOT_BvLog("leaving by the Myth Stele")
	end
	local id = WBOT_AlvoInfo()
	if id and id ~= 0 then pcall(WBOT_AlvoSet, 0) end
	F.tele = run.T                                      -- (o Follow apaga o F.tele a cada tick)
	if WBOT_FollowTele(agora, F, c, x, y) and F.tele then
		WBOT_Estado("Quests done: leaving by the Myth Stele")
		return true
	end
	run.estela, F.tele = "fim", nil
	return false
end
