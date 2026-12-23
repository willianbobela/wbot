-- WBOT modulo 46_cavequest: Snake Cave pela lista da quest de guilda (v2.218).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- Pedido do usuario: quest de guilda 476 (Stone of Sword; a 456, de reputacao, pede os mesmos mobs): matar exatamente a
-- lista, com o time todo, e so seguir quando todos completarem. Modo "2G" da aba Caves. Cada WBOT dentro da cave grava
-- os contadores "n/m" da quest dele (wbot_kill_<nome>.txt); quem puxa a rota (o capitao, ou quem roda o modo se o
-- capitao nao roda) para em cada grupo, espera o time chegar perto, mata so os mobs que alguem ainda precisa e pula o
-- grupo cujo mob todos ja completaram. Entre um ponto e outro anda pelo A* (rota.direto, v2.213).
-- Pontos na melhor ordem andando (distancias no .blb, 22/12). m = mobs do ponto; res = so se ainda faltar com o
-- contador lido; npc = acao da rota desenhada (WBOT_CAVE_ACAO); apos = so se o ponto anterior foi feito agora;
-- fim = so estando na ultima sala (o Soul of Snake Demon faz nascer a saida ali; sem ele, a volta e de ~800).
WBOT_KILL = {["2G"] = {cena = 2, nome = "Snake Cave", quests = {476, 456}, pega = {476}, rep = 456,
	alvos = {{146, "Elite Jungle King Boa", 6}, {147, "Elite Servant of Snake Head", 6}, {148, "Elite Snake Captor", 6},
		{149, "Elite Snake Head", 6}, {154, "Elite Golden Horn Boa", 6}, {155, "Elite Captain of Snake Head", 6},
		{156, "Dicephalous Snake", 1}, {158, "Avatar of Snake Demon", 1}},
	pontos = {
		{370, -123, m = {146}}, {418, -74, m = {146}}, {npc = 176, m = {156}},
		{324, -74, m = {146}}, {316, -55, m = {146}}, {318, -105, m = {146}},
		{329, -148, m = {146}, res = true}, {300, -43, m = {146}, res = true}, {319, -184, m = {146}, res = true},
		{380, -207, m = {146}, res = true},
		-- espiral, na ordem do caminho ate o Avatar
		{237, -143, m = {147, 148}}, {199, -172, m = {147}}, {58, -208, m = {147}}, {46, -167, m = {147, 148}},
		{43, -102, m = {147}}, {172, -97, m = {148}}, {169, -178, m = {147, 149}}, {82, -183, m = {149}},
		{79, -109, m = {149}}, {157, -160, m = {148, 149}}, {96, -172, m = {149}}, {96, -122, m = {148, 149}},
		{141, -148, m = {148, 149}}, {107, -142, m = {149}},
		-- o Avatar abre a porta 173 e o Ghost Wind Tao a 179 (a ultima sala)
		{npc = 158, m = {158, 154, 155}}, {npc = 180, apos = true}, {depois = 180, apos = true},
		{200, -78, m = {147}}, {204, -45, m = {148}}, {npc = 157, m = {154, 155}},
		{22, 185, m = {154, 155}}, {16, 202, m = {154}}, {34, 221, m = {154}}, {69, 221, m = {154, 155}},
		{98, 221, m = {154}}, {112, 212, m = {155}}, {112, 190, m = {155}}, {74, 182, m = {154}, res = true},
		{npc = 159, fim = true},
	}},
-- v2.224 (pedido do usuario): Happiness Hall, quests de guilda 477 (nivel 23+, guilda 3+, predio 3+) e 478 (nivel 28+,
-- guilda 4+, predio 4+), feitas juntas na mesma volta; 459 (reputacao) pede os mobs da 477 + Elite Lecher. lista = o que
-- cada quest pede: mob que nenhuma quest aceita pede conta como feito. Sem portas; pontos no centro de cada par de
-- spawns (npclocation_fb002, a ate 5), na ordem de menor caminho andando no .blb (~1420 ate a saida do Servant Child,
-- ao lado do ultimo boss).
["3G"] = {cena = 3, nome = "Happiness Hall", quests = {477, 478, 459}, pega = {477, 478}, rep = 459,
	lista = {
		[477] = {[267] = 1, [268] = 1, [269] = 1, [270] = 1, [260] = 1, [263] = 1},
		[478] = {[271] = 1, [276] = 1, [277] = 1, [262] = 1, [264] = 1, [266] = 1},
		[459] = {[267] = 1, [268] = 1, [269] = 1, [270] = 1, [271] = 1, [260] = 1, [263] = 1},
	},
	alvos = {{267, "Elite Bandit", 8}, {268, "Elite Mace Fatso", 8}, {269, "Elite Blackshirt Bandit", 8},
		{270, "Elite Play Boy", 8}, {271, "Elite Lecher", 6}, {276, "Elite Monk Ranger", 6},
		{277, "Elite Axe Monk Soldier", 6}, {260, "Monk Mao Tai", 1}, {263, "Fa-Yuan", 1}, {266, "Zaton", 1},
		{262, "Green Robe Master", 1}, {264, "Buddhist Monk Purple Moon", 1}},
	pontos = {
		{102, 46, m = {267}}, {133, 44, m = {267}}, {146, 100, m = {267}}, {175, 81, m = {267}},
		{151, 80, m = {267}, res = true}, {135, 72, m = {267}, res = true}, {113, 107, m = {267}, res = true},
		{87, 106, m = {267}, res = true}, {105, 167, m = {267}, res = true}, {62, 206, m = {267}, res = true},
		{187, 115, m = {268}}, {npc = 260, m = {260}}, {208, 150, m = {268}}, {191, 150, m = {268}}, {215, 190, m = {268}},
		{185, 190, m = {268}, res = true}, {167, 164, m = {268}, res = true}, {205, 85, m = {268}, res = true},
		{272, 193, m = {270}}, {287, 175, m = {270}}, {302, 199, m = {270}}, {325, 190, m = {270}}, {317, 180, m = {270}},
		{337, 180, m = {270}, res = true},
		{323, 161, m = {269}}, {316, 139, m = {269}}, {296, 144, m = {269}}, {285, 145, m = {269}}, {npc = 263, m = {263}},
		{366, 135, m = {269}},
		{339, 147, m = {269}, res = true}, {296, 133, m = {269}, res = true}, {285, 132, m = {269}, res = true},
		{368, 156, m = {271}}, {368, 189, m = {271}}, {393, 183, m = {271}},
		{380, 172, m = {271}, res = true}, {402, 175, m = {271}, res = true}, {381, 160, m = {271}, res = true},
		{412, 163, m = {271}, res = true},
		{393, 149, m = {266}}, {npc = 262, m = {262}},
		{454, 149, m = {276}}, {449, 130, m = {276}}, {460, 120, m = {276}},
		{455, 102, m = {276}, res = true}, {459, 170, m = {276}, res = true},
		{477, 109, m = {277}}, {498, 92, m = {277}}, {500, 128, m = {277}},
		{516, 94, m = {277}, res = true}, {516, 129, m = {277}, res = true},
		{npc = 264, m = {264}},
	}}}
WBOT_KILL_VAZIO = 1.5       -- s no ponto sem achar mob da lista = grupo limpo
WBOT_KILL_ESPERA = 120      -- s no maximo esperando o time chegar em cada ponto
-- v2.222 (Char30 na espiral, 22/12): distancia do jogo (20 a 25 por unidade). Os mobs de cada ponto nascem a ate 5,5 dele e
-- os do outro lado da parede a partir de 15 (npclocation x .blb); com 330 (e com o TAB, sem limite) o bot mirava neles
-- e ficava 8 s parado em cada um
WBOT_KILL_DIST = 210
WBOT_KILL_PRESO = 2.5       -- s parado, sem tirar vida do alvo, = nao da para chegar nele daqui
WBOT_KILL_PRESO_D = 70      -- distancia do jogo (~3): mais perto que isso esta batendo, nao preso
WBOT_KILL_FORA = 60         -- s sem mirar nele de novo (so ate mudar de ponto)
WBOT_KILL_VALE = 10         -- s que o arquivo de um membro vale sem mudar

function WBOT_KillDaCena(cena)
	for _, k in pairs(WBOT_KILL) do if k.cena == cena then return k end end
	return nil
end

-- rota do modo: os pontos da tabela + os pontos de acao da rota desenhada
WBOT_KILL_CACHE = {}
function WBOT_CaveRotaKill(chave, rota, acao)
	local K = WBOT_KILL[chave]
	if K == nil or rota == nil or acao == nil then return rota end
	if WBOT_KILL_CACHE[rota] then return WBOT_KILL_CACHE[rota] end
	local function acha(npc)
		for i, p in ipairs(rota) do
			local ac = p[3] == 2 and acao[p[6]]
			if ac and ac.npc == npc then return i end
		end
		return nil
	end
	local nova = {direto = true, kill = K}
	for _, t in ipairs(K.pontos) do
		local q
		if t.npc then
			local o = rota[acha(t.npc) or 0]
			if o then q = {o[1], o[2], o[3], o[4], o[5], o[6]} end
			if o == nil and WBOT_Log then pcall(WBOT_Log, "CAVE quest: no action point for NPC " .. t.npc) end
		elseif t.depois then
			local o = rota[(acha(t.depois) or -1) + 1]
			if o then q = {o[1], o[2], 0, o[4], o[5]} end
		else
			q = {t[1], t[2], 1}
		end
		if q then
			q.k, q.m, q.res, q.apos, q.fim, q.npc = true, t.m, t.res, t.apos, t.fim, t.npc
			if t.m then
				for _, a in ipairs(K.alvos) do if a[1] == t.m[1] then q.nome = a[2] end end
			end
			table.insert(nova, q)
		end
	end
	WBOT_KILL_CACHE[rota] = nova
	return nova
end

-- meus contadores: id da quest, {[tipo] = {feitos, pedidos}} (tipo sem contador no texto = nao aparece)
function WBOT_KillMeus(K)
	local tem = {}
	for _, v in ipairs(WBOT_QLista()) do tem[v[1]] = true end
	local primeira, soma, falta = 0, {}, {}   -- v2.224: varias quests ao mesmo tempo (K.lista): o que falta mais em cada mob
	for _, q in ipairs(K.quests) do
		if tem[q] then
			local r = {}
			local info = uiTaskGetTaskInfo(q)
			local d = info and info.Detail
			local linhas = d and WBOT_QLinhas((d["target"] or "") .. (d["request"] or "")) or {}
			for _, a in ipairs(K.alvos) do
				for k, l in ipairs(linhas) do
					if r[a[1]] == nil and string.find(l[1], a[2], 1, true) then
						local _, _, n, m = string.find(l[1], "(%d+)%s*/%s*(%d+)")
						local pr = linhas[k + 1]
						if n == nil and pr and not string.find(pr[1], "%a%a%a") then
							_, _, n, m = string.find(pr[1], "(%d+)%s*/%s*(%d+)")
						end
						if n then r[a[1]] = {tonumber(n), tonumber(m)} end
					end
				end
			end
			if uiTaskCanFinishTask(q) == true then
				for _, a in ipairs(K.alvos) do r[a[1]] = {a[3], a[3]} end
			end
			if K.lista == nil then return q, r end
			if primeira == 0 then primeira = q end
			for _, a in ipairs(K.alvos) do
				if K.lista[q][a[1]] then
					local c, s = r[a[1]], soma[a[1]]
					if c == nil then falta[a[1]] = true
					elseif s == nil or c[2] - c[1] > s[2] - s[1] then soma[a[1]] = c end
				end
			end
		end
	end
	if primeira == 0 then return 0, {} end
	for _, a in ipairs(K.alvos) do
		if falta[a[1]] then soma[a[1]] = nil                      -- pedido, sem contador no texto
		elseif soma[a[1]] == nil then soma[a[1]] = {0, 0} end     -- nenhuma quest minha pede
	end
	return primeira, soma
end

function WBOT_KillArq(nome)
	return WBOT_CFG_DIR .. "wbot_kill_" .. string.gsub(tostring(nome), "[^%w_%-]", "_") .. ".txt"
end

-- todo WBOT carregado dentro da cave grava (bot ligado, seguindo ou parado): "seq quest tipo:n/m,..."
function WBOT_KillGravar(agora, me, cc)
	local K = cc and WBOT_KillDaCena(cc)
	if K == nil or me == nil or agora < (WBOT.killGravaProx or 0) then return end
	WBOT.killGravaProx = agora + 1
	local q, r = WBOT_KillMeus(K)
	local t = {}
	for _, a in ipairs(K.alvos) do
		if r[a[1]] then table.insert(t, a[1] .. ":" .. r[a[1]][1] .. "/" .. r[a[1]][2]) end
	end
	WBOT.killSeq = (WBOT.killSeq or 0) + 1
	local txt = table.concat(t, ",")
	if WBOT.killLog ~= q .. txt then
		WBOT.killLog = q .. txt
		WBOT_Log("CAVE quest " .. q .. " " .. (txt ~= "" and txt or "(no counters in the quest text)"))
	end
	local ok, f = pcall(io.open, WBOT_KillArq(me), "w")
	if ok and f then
		f:write(WBOT.killSeq .. " " .. q .. " " .. txt .. "\n")
		f:close()
	end
end

function WBOT_KillLer(agora, nome)
	local ls = WBOT_LerLinhas(WBOT_KillArq(nome), 1)
	if ls == nil or ls[1] == nil then return nil end
	local _, _, seq, q, resto = string.find(ls[1], "^(%d+) (%d+) ?(.*)$")
	if seq == nil then return nil end
	WBOT.killVisto = WBOT.killVisto or {}
	local v = WBOT.killVisto[nome]
	if v == nil or v[1] ~= seq then v = {seq, agora}; WBOT.killVisto[nome] = v end
	if agora - v[2] > WBOT_KILL_VALE then return nil end
	local r = {}
	for t, n, m in WBOT_Itera(resto or "", "(%d+):(%d+)/(%d+)") do r[tonumber(t)] = {tonumber(n), tonumber(m)} end
	return tonumber(q), r
end

-- membros do time com o WBOT vivo dentro da cave (rodando a rota ou seguindo)
function WBOT_KillTime(agora, cena)
	local r = {caveTime = true, espera = WBOT_KILL_ESPERA}
	if uiTeamGetMemberInfo == nil then return r end
	for n = 1, 4 do
		local ok, _, _, capitao, _, online, _, nome = pcall(uiTeamGetMemberInfo, n)
		if ok and nome ~= nil and tostring(nome) ~= "" and online then
			nome = tostring(nome)
			local idl, pos, _, _, rota, apanhando = WBOT_FollowLerLuta(agora, nome)
			if idl ~= nil and pos and pos[1] == cena then
				table.insert(r, {nome = nome, pos = pos, rota = rota, alvo = idl, apanhando = apanhando,
					capitao = (capitao == true or capitao == 1)})
			end
		end
	end
	return r
end

-- o que o time ainda precisa: {[tipo] = {menor contador, pedido, quem}}, lido = todos com contador lido
function WBOT_KillFalta(agora, K)
	local F = WBOT.killFalta
	if F and F.K == K and agora < F.ate then return F end
	F = {K = K, ate = agora + 0.5, falta = {}, lido = true, sem = {}, com = 0}
	local function soma(nome, q, r)
		if q == nil then return end
		if q == 0 then table.insert(F.sem, nome); return end
		F.com = F.com + 1
		for _, a in ipairs(K.alvos) do
			local c = r[a[1]]
			if c == nil then
				F.lido = false
				if F.falta[a[1]] == nil then F.falta[a[1]] = {0, a[3], nome} end
			elseif c[1] < c[2] then
				local v = F.falta[a[1]]
				if v == nil or c[2] - c[1] > v[2] - v[1] then F.falta[a[1]] = {c[1], c[2], nome} end
			end
		end
	end
	local q, r = WBOT_KillMeus(K)
	soma(WBOT_CfgNome() or "me", q, r)
	for _, m in ipairs(WBOT_KillTime(agora, K.cena)) do soma(m.nome, WBOT_KillLer(agora, m.nome)) end
	if F.com == 0 then   -- ninguem tem a quest: faz a lista uma vez, sem conferir contador
		F.lido = false
		for _, a in ipairs(K.alvos) do F.falta[a[1]] = {0, a[3], "team"} end
	end
	WBOT.killFalta = F
	return F
end

-- este ponto ainda precisa ser feito?
function WBOT_KillPrecisa(agora, R, rota, i, cy)
	local p = rota[i]
	if not p.k then return true end
	if R.feito[i] then return false end
	if p.apos then return R.feito[i - 1] == true end
	-- v2.223 (log do Char30: 10 s em "Boss: looking for Soul of Snake Demon" com ele ja morto): a saida 178 nasce quando ele morre
	if p.fim then return cy ~= nil and cy > 166 and table.getn(WBOT_RotaObjs(178)) == 0 end
	local F = WBOT_KillFalta(agora, rota.kill)
	if p.res and not F.lido then return false end
	for _, t in ipairs(p.m or {}) do if F.falta[t] then return true end end
	return false
end

-- indice do ponto a fazer agora; nil = acabou a lista
function WBOT_KillAvancar(agora, R, rota, cy)
	local n = table.getn(rota)
	if R.killIni == nil then
		-- recomecou (Start) ja depois de uma porta: nao volta ao Avatar / Ghost Wind Tao
		R.killIni = true
		for i, p in ipairs(rota) do
			if p.npc == 157 and cy and cy > -5 then R.i = (cy > 170) and i + 1 or i end
		end
		local F = WBOT_KillFalta(agora, rota.kill)
		if F.com == 0 then
			uiClientMsg("WBOT: nobody in the team has the guild quest; killing the list once.", true)
		elseif table.getn(F.sem) > 0 then
			uiClientMsg("WBOT: without the guild quest: " .. table.concat(F.sem, ", "), true)
		end
	end
	local i = R.i
	if not WBOT_KillPrecisa(agora, R, rota, i, cy) then
		-- ultimo mob do ponto acabou de morrer: abre o corpo antes de seguir
		if R.chegou and WBOT_FollowLootPendente() then
			R.lootDesde = R.lootDesde or agora
			if agora - R.lootDesde < 8 then return i end
		end
		if rota[i][3] == 2 and R.acao then R.feito[i] = true end   -- boss morto: o transporte logo depois vale
	end
	R.lootDesde = nil
	while i <= n and not WBOT_KillPrecisa(agora, R, rota, i, cy) do i = i + 1 end
	if i > n then return nil end
	return i
end

-- lista de quem/o que falta, para o aviso do fim
function WBOT_KillResumo(agora, K)
	local F = WBOT_KillFalta(agora, K)
	local t = {}
	for _, a in ipairs(K.alvos) do
		local v = F.falta[a[1]]
		if v then table.insert(t, a[2] .. " " .. v[1] .. "/" .. v[2] .. " (" .. v[3] .. ")") end
	end
	return table.concat(t, ", ")
end

function WBOT_KillFim(agora, cena, K)
	WBOT.killFalta = nil
	local F = WBOT_KillFalta(agora, K)
	local txt
	if F.com == 0 or not F.lido then
		txt = "list done (no counters read)"
	else
		txt = WBOT_KillResumo(agora, K)
		if txt == "" then txt = "everyone finished the quest" else txt = "route done, still missing: " .. txt end
	end
	uiClientMsg("WBOT: " .. K.nome .. ": " .. txt, true)
	WBOT_Log("CAVE quest: " .. txt)
	WBOT.caveFim = WBOT.caveFim or {}
	WBOT.caveFim[cena] = agora + WBOT_Q_DEPOIS
	WBOT.qRota = nil
	WBOT_IrFim()
end

-- o mob com este nome ainda serve para alguem?
function WBOT_KillNomeQuer(agora, K, nome)
	if nome == nil then return false end
	local F = WBOT_KillFalta(agora, K)
	for _, a in ipairs(K.alvos) do
		if F.falta[a[1]] and string.find(tostring(nome), a[2], 1, true) then return true end
	end
	return false
end

-- seleciona o mob mais perto do ponto que alguem ainda precisa; true = selecionou
function WBOT_KillAlvo(agora, K, p)
	if agora < (WBOT.killAlvoProx or 0) then return false end
	WBOT.killAlvoProx = agora + 0.4
	local F = WBOT_KillFalta(agora, K)
	local melhor, md, longe
	for _, t in ipairs(p.m or {}) do
		if F.falta[t] then
			for _, oid in ipairs(WBOT_RotaObjs(t)) do
				if ((WBOT.ignorados and WBOT.ignorados[oid]) or 0) <= agora and not (WBOT.rotaLonge and WBOT.rotaLonge[oid]) then
					pcall(uiUserSetTarget, oid)
					local tid, _, _, _, _, _, _, _, thp = uiUserGetTargetInfo()
					if tid == oid and thp and thp > 0 then
						local d = WBOT_AlvoDist() or 0
						if d <= WBOT_KILL_DIST and (md == nil or d < md) then melhor, md = oid, d end
						if d > WBOT_KILL_DIST and (longe == nil or d < longe) then longe = d end
					end
				end
			end
		end
	end
	if melhor == nil and longe and WBOT.killLongeP ~= p and WBOT_Log then   -- para conferir o limite no jogo
		WBOT.killLongeP = p
		pcall(WBOT_Log, string.format("ROUTE point %d,%d: nearest list mob at game distance %d (limit %d), not from here", p[1], p[2], longe, WBOT_KILL_DIST))
	end
	pcall(uiUserSetTarget, melhor or 0)
	return melhor ~= nil
end

-- alvo selecionado que nao serve na rota direta: longe demais para este ponto (lista da quest, sem estar batendo em mim)
-- ou inalcancavel (WBOT_KILL_PRESO s sem eu sair do lugar nem a vida dele cair; vale tambem apanhando de outro e para o
-- alvo do time). true = larga
function WBOT_DiretaLarga(agora, R, rota, id, nome, hp, cx, cy, atacado, noPonto)
	if R.foraPonto ~= R.i then      -- outro ponto: dali o mob pode ser alcancavel
		for oid in pairs(R.fora or {}) do WBOT.ignorados[oid] = nil end
		R.fora, R.foraPonto, R.preso = {}, R.i, nil
	end
	if R.fora[id] and (WBOT.ignorados[id] or 0) > agora then return true end
	local d = WBOT_AlvoDist()
	if rota.kill and noPonto and d and d > WBOT_KILL_DIST and not atacado and not WBOT_AlvoProtegido(agora, WBOT_PRIO_TIME) then
		return true
	end
	local P = R.preso
	if P == nil or P.id ~= id or P.hp ~= hp or cx == nil or math.abs(cx - P.x) + math.abs(cy - P.y) > 1.5 then
		R.preso = cx and {id = id, hp = hp, x = cx, y = cy, t = agora} or nil
		return false
	end
	if d == nil or d <= WBOT_KILL_PRESO_D or agora - P.t < WBOT_KILL_PRESO then return false end
	R.fora[id], R.preso = true, nil
	WBOT.ignorados[id] = agora + WBOT_KILL_FORA
	if WBOT_Log then
		pcall(WBOT_Log, string.format("ROUTE cannot reach %s from %d,%d (game distance %d): next one", tostring(nome), cx, cy, d))
	end
	return true
end

-- no ponto de caca: true = parado aqui; false = a caca ataca; nil = grupo limpo, pode seguir
function WBOT_KillPonto(agora, R, rota, cena, p, membros, lider)
	local K = rota.kill
	if WBOT_FollowLootPendente() then R.alvo = agora; return false end
	if lider and R.killEsperou ~= R.i then
		if WBOT_SyncEspera(agora, R, membros, cena, p) then   -- todos perto antes de atacar (a morte conta para o time)
			R.chegou = agora
			return true
		end
		R.killEsperou = R.i
	end
	local F = WBOT_KillFalta(agora, K)
	if WBOT_KillAlvo(agora, K, p) then
		R.alvo = agora
		return false
	end
	if agora - math.max(R.chegou or agora, R.alvo or 0) < WBOT_KILL_VAZIO then
		local v
		for _, t in ipairs(p.m or {}) do v = v or F.falta[t] end
		WBOT_Estado("Guild quest: " .. tostring(p.nome) .. (v and (" " .. v[1] .. "/" .. v[2] .. " " .. v[3]) or ""))
		return true
	end
	return nil
end
