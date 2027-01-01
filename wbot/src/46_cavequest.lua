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
	-- v3.26 (log da Char37 01/01: morreu no Ghost Wind Tao e, voltando da entrada, ficou presa em 363,-132, 341,-126, 130,64 e
	-- 65,99): mobs no caminho de volta que o lider nao encontra (ele vem pelo norte). limpa = tipos que morrem sempre, na
	-- ida, mesmo fora da lista da quest
	limpaNome = {[144] = "Elite Jungle Boa", [150] = "Elite Ghost Fire", [151] = "Elite Vampire Ghost"},
	pontos = {
		{370, -123, m = {146}}, {366, -121, limpa = {144}}, {418, -74, m = {146}}, {npc = 176, m = {156}},
		{324, -74, m = {146}}, {316, -55, m = {146}}, {318, -105, m = {146}}, {326, -126, limpa = {144}},
		{329, -148, m = {146}, res = true}, {300, -43, m = {146}, res = true}, {319, -184, m = {146}, res = true},
		{380, -207, m = {146}, res = true},
		-- espiral, na ordem do caminho ate o Avatar
		{237, -143, m = {147, 148}}, {199, -172, m = {147}}, {58, -208, m = {147}}, {46, -167, m = {147, 148}},
		{43, -102, m = {147}}, {172, -97, m = {148}}, {169, -178, m = {147, 149}}, {82, -183, m = {149}},
		{79, -109, m = {149}}, {157, -160, m = {148, 149}}, {96, -172, m = {149}}, {96, -122, m = {148, 149}},
		{141, -148, m = {148, 149}}, {107, -142, m = {149}},
		-- o Avatar abre a porta 173 e o Ghost Wind Tao a 179 (a ultima sala)
		{195, -24, ver = 158},
		{npc = 158, m = {158, 154, 155}}, {npc = 180, apos = true}, {depois = 180, apos = true},
		{200, -78, m = {147}}, {204, -45, m = {148}},
		{137, 57, limpa = {150, 151}}, {65, 109, limpa = {151}}, {npc = 157, m = {154, 155}},
		{22, 185, m = {154, 155}}, {16, 202, m = {154}}, {34, 221, m = {154}}, {69, 221, m = {154, 155}},
		{98, 221, m = {154}}, {112, 212, m = {155}}, {112, 190, m = {155}}, {74, 182, m = {154}, res = true},
		{npc = 159, fim = true},
	},
	-- v2.240: portas: boss que abre -> {tipo da porta, x, y, depois = y a partir do qual ja passei por ela,
	-- antes = {x0, y0, x1, y1} de onde vale olhar a porta antes de voltar ao boss}
	portas = {[158] = {173, 195, -11, depois = -5, antes = {180, -115, 215, -5}}, [157] = {179, 59, 164, depois = 170}}},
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
		{npc = 280}, {393, 149, m = {266}}, {npc = 262, m = {262}},
		{454, 149, m = {276}}, {449, 130, m = {276}}, {460, 120, m = {276}},
		{455, 102, m = {276}, res = true}, {459, 170, m = {276}, res = true},
		{477, 109, m = {277}}, {498, 92, m = {277}}, {500, 128, m = {277}},
		{516, 94, m = {277}, res = true}, {516, 129, m = {277}, res = true},
		{npc = 264, m = {264}},
	}},
-- v2.264 (pedido do usuario): Rattan Cave, quest de guilda 475 (nivel 15+, predio 3 nivel 2+; nenhuma quest de reputacao
-- pede estes mobs). Sem portas. Os mobs da lista que ficam no caminho entre os bosses bastam (~1240 ate o ultimo, ao lado
-- da saida Captured Child 416); reservas = o resto dos spawns (npclocation_fb004), depois do ultimo ponto de cada mob.
["5G"] = {cena = 5, nome = "Rattan Cave", quests = {475}, pega = {475},
	alvos = {{398, "Elite Aborigine Guard", 8}, {401, "Elite Tree Man", 8}, {357, "Ancient City Evil Ghost", 8},
		{351, "Golden Macaque Head", 1}, {353, "Tiger King", 1}, {355, "Aborigine Officer", 1}, {94, "Evil Tao Beard", 1}},
	pontos = {
		{npc = 351, m = {351}}, {npc = 353, m = {353}},
		{150, -89, m = {398}}, {151, -58, m = {398}}, {113, -60, m = {398}}, {77, -60, m = {398}},
		{npc = 355, m = {355}},
		{49, -57, m = {398}, res = true}, {122, -7, m = {398}, res = true}, {182, -45, m = {398}, res = true},
		{67, 45, m = {357}}, {85, 71, m = {401}}, {93, 87, m = {357, 401}}, {97, 110, m = {401}},
		{95, 137, m = {401}}, {96, 160, m = {401}},
		{98, 185, m = {401}, res = true}, {92, 221, m = {401}, res = true},
		{114, 201, m = {357}}, {140, 193, m = {357}}, {158, 190, m = {357}},
		{138, 210, m = {357}, res = true}, {70, 200, m = {357}, res = true}, {119, 143, m = {357, 401}, res = true},
		{54, 141, m = {357, 401}, res = true}, {147, 229, m = {401}, res = true}, {138, 46, m = {357}, res = true}, {158, 41, m = {357}, res = true},
		{173, 53, m = {357}, res = true}, {149, 66, m = {357}, res = true},
		{npc = 94, m = {94}},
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
			q.k, q.m, q.res, q.apos, q.fim, q.npc, q.ver = true, t.m, t.res, t.apos, t.fim, t.npc, t.ver
			q.fala = t.fala                                   -- v2.281: pessoa com quem falar
			q.limpa = t.limpa                                 -- v3.26
			if t.limpa then q.nome = K.limpaNome[t.limpa[1]] end
			if t.ver then q.nome = "the sealed gate" end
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
			-- v2.281: item que cai de varios mobs (o contador do item manda) e pessoas com quem falar
			local it = K.itens and K.itens[q]
			if it then
				for _, t in ipairs(it[4]) do r[t] = nil end
				for k, l in ipairs(linhas) do
					if string.find(l[1], it[2], 1, true) then
						local _, _, n, m = string.find(l[1], "(%d+)%s*/%s*(%d+)")
						if n == nil and linhas[k + 1] then _, _, n, m = string.find(linhas[k + 1][1], "^%s*(%d+)%s*/%s*(%d+)") end
						if n then for _, t in ipairs(it[4]) do r[t] = {tonumber(n), tonumber(m)} end end
					end
				end
			end
			for t, f in pairs(K.falas or {}) do
				if f[1] == q then r[t] = {WBOT_BvFalta(K, t) and 0 or 1, 1} end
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
	return WBOT_CFG_DIR .. "wbot_kill_" .. string.gsub(tostring(nome), "[^%w_%-]", "_") .. WBOT_MundoSufixo() .. ".txt"
end

-- todo WBOT carregado dentro da cave grava (bot ligado, seguindo ou parado): "seq quest tipo:n/m,..."
function WBOT_KillGravar(agora, me, cc)
	WBOT_KillMem(cc, me)
	WBOT_RotaMemVer(cc, me)   -- v2.284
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

-- v2.240 (usuario: "se der play na metade do caminho, ele continuar do ponto que parou, verificando pela quest"): o que ja
-- foi feito NESTA cave (pontos limpos, bosses, portas abertas). Global: vale depois do Stop/Start e do -wbotr; some ao
-- sair da cave ou trocar de personagem.
function WBOT_KillMem(cena, me)
	local M = WBOT_KILL_INST
	if cena == nil or me == nil then return M end
	if M and (M.cena ~= cena or M.me ~= me) then M = nil end
	if M == nil and WBOT_KillDaCena(cena) then M = {cena = cena, me = me, feito = {}, porta = {}} end
	WBOT_KILL_INST = M
	return M
end

-- distancia andando (bloqueio da cave) de x,y ate cada quadradinho; so no Start
function WBOT_KillDist(cena, x, y)
	local G = WBOT_AstarGrade(cena)
	local s = G and WBOT_AstarLivre(G, x, y)
	if s == nil then return nil end
	local c, w, D, fila, a, b = G.c, G.w, {[s] = 0}, {s}, 1, 1
	local viz = {{1, 1}, {-1, 1}, {w, 1}, {-w, 1}, {w + 1, 1.41}, {w - 1, 1.41}, {-w + 1, 1.41}, {-w - 1, 1.41}}
	while a <= b do
		local i = fila[a]
		a = a + 1
		for _, v in ipairs(viz) do
			local k = i + v[1]
			if c[k] and D[k] == nil then
				D[k] = D[i] + v[2]
				b = b + 1
				fila[b] = k
			end
		end
	end
	return function(px, py)
		local k = WBOT_AstarLivre(G, px, py)
		return k and D[k]
	end
end

-- este ponto ainda precisa ser feito?
function WBOT_KillPrecisa(agora, R, rota, i, cy)
	local p = rota[i]
	if not p.k then return true end
	local M = WBOT_KILL_INST
	if p.ver then   -- olha se a porta ainda esta fechada antes de voltar ao boss que a abre
		local pt = rota.kill.portas[p.ver]
		if not R.ver or M == nil or M.porta[p.ver] then return false end
		local _, x, y = WBOT_Posicao()
		if x and math.abs(x - pt[2]) + math.abs(y - pt[3]) <= 16 then
			if table.getn(WBOT_RotaObjs(pt[1])) > 0 then
				R.ver = nil
				WBOT_Log("CAVE quest: the sealed gate is still closed")
				return false
			end
			R.verT = R.verT or agora
			if agora - R.verT >= 1 then
				M.porta[p.ver] = true
				WBOT_Log("CAVE quest: the sealed gate is open, going on")
				return false
			end
		end
		return true
	end
	if R.feito[i] then return false end
	if p.apos then return R.feito[i - 1] == true or R.transp == i end
	if M and (M.feito[i] or (p.npc and M.porta[p.npc])) then return false end
	-- v2.242: boss marcado na aba Caves: vai mesmo que a quest nao peca
	if p.npc and WBOT.caveRun and WBOT.caveRun.killBoss and WBOT.caveRun.killBoss[p.npc] then return true end
	-- v2.223 (log do Char30: 10 s em "Boss: looking for Soul of Snake Demon" com ele ja morto): a saida 178 nasce quando ele morre
	if p.fim then return cy ~= nil and cy > 166 and table.getn(WBOT_RotaObjs(178)) == 0 end
	local F = WBOT_KillFalta(agora, rota.kill)
	if p.limpa then return i >= (R.iniI or 1) and next(F.falta) ~= nil end   -- v3.26: so na ida
	if p.res and not F.lido then return false end
	for _, t in ipairs(p.m or {}) do if F.falta[t] then return true end end
	return false
end

-- indice do ponto a fazer agora; nil = acabou a lista
function WBOT_KillAvancar(agora, R, rota, cy)
	local n = table.getn(rota)
	local M = WBOT_KillMem(rota.kill.cena, WBOT_CfgNome() or "me")
	-- memoria desta cave: pontos feitos (menos os que so desistiu) e portas por onde ja passei
	for i in pairs(R.feito) do
		local p = rota[i]
		if p and p.k and not p.apos and not p.ver and not (R.pulou and R.pulou[i]) then
			M.feito[i] = true
			if p.npc and rota.kill.portas and rota.kill.portas[p.npc] then M.porta[p.npc] = true end
		end
	end
	for npc, pt in pairs(rota.kill.portas or {}) do
		if cy and cy > pt.depois then M.porta[npc] = true end
	end
	if R.killIni == nil then
		R.killIni = true
		WBOT_KillInicio(agora, R, rota, M, cy)
		local F = WBOT_KillFalta(agora, rota.kill)
		if F.com == 0 then
			uiClientMsg("WBOT: nobody in the team has the guild quest; killing the list once.", true)
		elseif table.getn(F.sem) > 0 then
			uiClientMsg("WBOT: without the " .. (rota.kill.passos and "quests: " or "guild quest: ") .. table.concat(F.sem, ", "), true)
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
	local ate = R.fimI or n
	while i <= ate and not WBOT_KillPrecisa(agora, R, rota, i, cy) do i = i + 1 end
	-- comecou no meio e vai pegar o teleporte (Snake Head Witch): o que ficou para tras deste lado e perto vai antes
	if i <= ate and rota[i].apos and rota[i].npc and R.fimI == nil and (R.iniI or 1) > 1 and not R.antesTp then
		R.antesTp = true
		local k = WBOT_KillPerto(agora, R, rota, 1, R.iniI - 1, cy)
		if k then
			WBOT_Log("CAVE quest: before the teleport, going back for " .. tostring(rota[k].nome))
			R.transp, R.i = i, k
			return k
		end
	end
	if i <= ate then return i end
	-- comecou no meio: o que ficou para tras e ainda falta, uma vez
	if R.fimI == nil and (R.iniI or 1) > 1 then
		R.fimI = R.iniI - 1
		for k = 1, R.fimI do
			if WBOT_KillPrecisa(agora, R, rota, k, cy) then
				WBOT_Log("CAVE quest: going back for " .. tostring(rota[k].nome) .. ", still missing")
				return k
			end
		end
	end
	return nil
end

-- Start: por qual ponto comecar. O primeiro que ainda falta, a nao ser que ele fique bem mais longe (andando) que outro
-- mais adiante; o que ficar para tras e feito no fim
WBOT_KILL_LONGE = 60
WBOT_KILL_ANTES_TP = 600      -- passos andando: mais longe que isso compensa buscar depois do teleporte

-- primeiro ponto (de..ate) que ainda falta e fica a ate WBOT_KILL_ANTES_TP andando de mim
function WBOT_KillPerto(agora, R, rota, de, ate, cy)
	local _, x, y = WBOT_Posicao()
	local dist
	for k = de, ate do
		local p = rota[k]
		if p.k and not p.apos and not p.ver and not p.limpa and WBOT_KillPrecisa(agora, R, rota, k, cy) then
			dist = dist or (x and WBOT_KillDist(rota.kill.cena, x, y))
			local d = dist and dist(p[1], p[2])
			if d and d <= WBOT_KILL_ANTES_TP then return k end
		end
	end
	return nil
end
function WBOT_KillInicio(agora, R, rota, M, cy)
	local K = rota.kill
	local _, x, y = WBOT_Posicao()
	if x == nil then return end
	local n = table.getn(rota)
	local F = WBOT_KillFalta(agora, K)
	local function lista()
		local L = {}
		for i, p in ipairs(rota) do
			if p.k and not p.apos and not p.fim and not p.ver and not p.limpa and WBOT_KillPrecisa(agora, R, rota, i, cy) then
				table.insert(L, i)
				if p.npc and K.portas and K.portas[p.npc] then break end   -- o resto fica depois da porta
			end
		end
		return L
	end
	local L = lista()
	if L[1] == nil and next(F.falta) ~= nil and next(M.feito) ~= nil then
		-- tudo feito nesta cave e ainda falta mob: passa de novo pelos pontos de caca (as portas continuam abertas)
		for i in pairs(M.feito) do if rota[i] and rota[i][3] == 1 then M.feito[i] = nil end end
		WBOT_Log("CAVE quest: still missing mobs, checking the points again")
		L = lista()
	end
	local dist = L[1] and WBOT_KillDist(K.cena, x, y)
	for i, p in ipairs(rota) do
		if p.ver then
			local a = K.portas[p.ver].antes
			if not M.porta[p.ver] and x >= a[1] and x <= a[3] and y >= a[2] and y <= a[4] then R.ver = true end
		elseif p.apos and p.npc and dist and M.porta[158] then
			-- boss ja morto: o teleporte dele vale se fica mais perto (andando) que o proximo ponto do outro lado
			local dt, depois = dist(p[1], p[2]), nil
			for _, j in ipairs(L) do if j > i and depois == nil then depois = dist(rota[j][1], rota[j][2]) or 99999 end end
			if dt and depois and dt < depois then R.transp = i end
		end
	end
	local ini = L[1]
	if dist then
		local md
		for _, i in ipairs(L) do
			local d = not rota[i].res and dist(rota[i][1], rota[i][2])
			if d and (md == nil or d < md) then md = d end
		end
		local d1 = dist(rota[ini][1], rota[ini][2])
		if md and (d1 == nil or d1 > md + WBOT_KILL_LONGE) then
			for _, i in ipairs(L) do
				local d = not rota[i].res and dist(rota[i][1], rota[i][2])
				if d and d <= md + 30 then ini = i break end
			end
		end
	end
	if R.transp then ini = WBOT_KillPerto(agora, R, rota, 1, R.transp - 1, cy) or R.transp end
	if R.ver and ini and rota[ini].npc and rota[ini - 1] and rota[ini - 1].ver then ini = ini - 1 end
	if ini == nil then return end
	-- v3.26: os mobs do caminho de volta entram so se ficam no caminho daqui ate o primeiro ponto
	local di = dist and ini == L[1] and dist(rota[ini][1], rota[ini][2])
	local dp
	for k = 1, di and ini - 1 or 0 do
		if rota[k].limpa and WBOT_KillPrecisa(agora, R, rota, k, cy) then
			dp = dp or WBOT_KillDist(K.cena, rota[ini][1], rota[ini][2])
			local a, b = dist(rota[k][1], rota[k][2]), dp and dp(rota[k][1], rota[k][2])
			if a and b and a + b <= di + WBOT_KILL_LONGE then ini = k break end
		end
	end
	R.i, R.iniI = ini, ini
	WBOT_Log(string.format("CAVE quest: starting at point %d/%d (%s) from %d,%d", ini, n, tostring(rota[ini].nome or rota[ini].npc), x, y))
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
	local lp = WBOT.killLimpa   -- v3.26: no ponto de limpeza os mobs dele tambem servem
	if lp and agora < lp[2] then
		for _, t in ipairs(lp[1]) do if string.find(tostring(nome), K.limpaNome[t], 1, true) then return true end end
	end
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
	for _, t in ipairs(p.limpa or p.m or {}) do
		if p.limpa or F.falta[t] then
			for _, oid in ipairs(WBOT_RotaObjs(t)) do
				if ((WBOT.ignorados and WBOT.ignorados[oid]) or 0) <= agora and not (WBOT.rotaLonge and WBOT.rotaLonge[oid]) then
					pcall(WBOT_AlvoSet, oid)
					local tid, _, _, _, _, _, _, _, thp = WBOT_AlvoInfo()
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
	pcall(WBOT_AlvoSet, melhor or 0)
	return melhor ~= nil
end

-- alvo selecionado que nao serve na rota direta: longe demais para este ponto (lista da quest, sem estar batendo em mim)
-- ou inalcancavel (WBOT_KILL_PRESO s sem eu sair do lugar nem a vida dele cair; vale tambem apanhando de outro e para o
-- alvo do time). true = larga
WBOT_KILL_COLADO = 110      -- distancia do jogo (~5): corpo a corpo
function WBOT_DiretaLarga(agora, R, rota, id, nome, hp, cx, cy, atacado, noPonto)
	if R.foraPonto ~= R.i then      -- outro ponto: dali o mob pode ser alcancavel
		for _, ov in ipairs(WBOT_IdLista(R.fora)) do WBOT.ignorados[ov[1]] = nil end
		R.fora, R.foraPonto, R.preso = WBOT_TabId(), R.i, nil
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
	if agora - (WBOT.ultAtacar or -9) > 1 then P.t = agora; return false end   -- v2.287: parado sem estar atacando nao e prova
	if d == nil or d <= WBOT_KILL_PRESO_D or agora - P.t < WBOT_KILL_PRESO then return false end
	-- v2.244 (log do Char30 16:16:21: "cannot reach Green Robe Master (game distance 79)" lutando com ele: 1 min parado apanhando):
	-- corpo a corpo e apanhando = alcanco sim, ele so esquivou / bloqueou
	if d <= WBOT_KILL_COLADO and WBOT_FollowApanhando(agora) then P.t = agora; return false end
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
	if p.limpa then WBOT.killLimpa = {p.limpa, agora + 2} end
	if WBOT_FollowLootPendente() then R.alvo = agora; return false end
	if p.fala then return WBOT_BvPonto(agora, R, rota, p) end   -- v2.281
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
		if p.limpa then WBOT_Estado("Cave: clearing the way back (" .. tostring(p.nome) .. ")"); return true end
		WBOT_Estado((K.passos and "Quests: " or "Guild quest: ") .. tostring(p.nome) .. (v and (" " .. v[1] .. "/" .. v[2] .. " " .. v[3]) or ""))
		return true
	end
	return nil
end
