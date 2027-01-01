-- WBOT modulo 30_cave: Rotas das caves, acoes (boss/falar/transporte/matar), entrada e saida.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

WBOT_ROTA_LONGE = 4          -- s com o alvo sem tirar HP dele (e sem apanhar) = longe / inalcancavel

-- v1.60: entrada da cave. Sem fila no servidor: cada pedido e avaliado na hora ("Scenario just reached maximum amount
-- limit" = o servidor nao cria mais instancias agora); quem pedir logo depois de uma vaga abrir entra. Em time, o
-- servidor poe o jogador na instancia ja aberta por alguem do time, sem criar outra (por isso time entra mais rapido).
WBOT_CAVE_TENTAR = 1.5       -- s entre pedidos de entrada com o link guardado (sem abrir o dialogo)
WBOT_CAVE_REABRIR = 15       -- s: com o link guardado, abre o dialogo de novo de tempo em tempo

-- link "RequestIntoEctype:...?id=<cena>" do dialogo do NPC de entrada, guardado por cena no cfg do personagem
function WBOT_CaveLink(cena)
	WBOT.caveLinks = WBOT.caveLinks or {}
	local l = WBOT.caveLinks[cena]
	if l == nil then
		local v = WBOT_GetCfg("WBotCvLink" .. tostring(cena))
		if v and v ~= "" and string.find(v, "^RequestIntoEctype") then
			l = v
			WBOT.caveLinks[cena] = l
		end
	end
	return l
end

function WBOT_CaveLinkGuardar(cena, l)
	if cena == nil or l == nil or not string.find(l, "^RequestIntoEctype") then return end
	WBOT.caveLinks = WBOT.caveLinks or {}
	WBOT.caveLinks[cena] = l
	WBOT_SetCfg("WBotCvLink" .. tostring(cena), l)
end

-- manda o pedido de entrar (link guardado) se ja passou o intervalo. true = tem link guardado
function WBOT_CaveTentar(agora, cena)
	local l = WBOT_CaveLink(cena)
	if l == nil then return false end
	if agora >= (WBOT.caveProx or 0) then
		WBOT.caveProx = agora + WBOT_CAVE_TENTAR
		WBOT.caveTent = (WBOT.caveTent or 0) + 1
		pcall(uiPost, l)
	end
	return true
end
-- ===== v1.47/v1.48: rotas NOSSAS dentro das caves (a cave nao tem path.dat; o uiWorldMap_AutoWalk anda em linha
-- reta e falha com "Failed to auto-path" se houver obstaculo). Os monstros da cave nao renascem: a rota passa por
-- todos os grupos, em sequencia. WBOT_CAVE_ROTA (fim do arquivo) e gerada por ferramentas/evtool/wbot_cave_rota.py a
-- partir do mapa de bloqueio (.blb) do oficial: trechos retos sem parede; {x, y, caca}: caca 1 = grupo de monstros
-- (para e mata), 0 = passagem (segue direto).
WBOT_ROTA_ESPERA = 1.5       -- s no ponto sem alvo vivo antes de ir ao proximo (v1.51: 5 -> 3; v1.55: 3 -> 1.5)
WBOT_ROTA_ANTES = 7          -- v1.55: ponto de passagem: troca para o proximo a essa distancia, sem parar nele
-- v1.56: o raio de troca vem de cada ponto (4o campo de WBOT_CAVE_ROTA, calculado no mapa de bloqueio pelo
-- wbot_cave_rota.py nos dois sentidos da rota); com 0 o bot chega a WBOT_ROTA_PASSA do ponto antes de virar
-- (trocar a 7 cortava quinas: "Failed to auto-path" de 585,147 para 561,125)
WBOT_ROTA_PASSA = 3
WBOT_ROTA_QUINA = 1.5        -- v1.164: ponto sem raio seguro (quina) e o "exato" da recuperacao: so troca chegando nele
WBOT_ROTA_FALHAS = 3         -- v1.164: o mesmo trecho falhou isso mesmo chegando exato = pula para o ponto seguinte
WBOT_ROTA_TICK = 0.1         -- v1.55: andando na rota, confere a posicao a cada 0,1 s (o tick normal e 0,25 s)
WBOT_ROTA_CHEGOU = 5         -- distancia que conta como "chegou no ponto"

-- v1.179: proximo ponto no caminho mais curto de i ate j pelo grafo da rota da cave (pontos seguidos ligados, mais os
-- que ficam a ate 12 um do outro, onde a rota passa de novo pelo mesmo lugar)
function WBOT_RotaGrafoProx(rota, i, j, atalho)
	atalho = atalho or 12   -- v2.33: pontos a ate isso um do outro (onde a rota passa de novo) tambem se ligam
	local n = table.getn(rota)
	local function d(a, b)
		local qa, qb = rota[a], rota[b]
		return math.sqrt((qa[1] - qb[1]) * (qa[1] - qb[1]) + (qa[2] - qb[2]) * (qa[2] - qb[2]))
	end
	local dist, ant, feito = {[j] = 0}, {}, {}
	while true do
		local u, du = nil, nil
		for v, dv in pairs(dist) do if not feito[v] and (du == nil or dv < du) then u, du = v, dv end end
		if u == nil or u == i then break end
		feito[u] = true
		for v = 1, n do
			if v ~= u and not feito[v] then
				local w = d(u, v)
				if math.abs(v - u) == 1 or w <= atalho then
					if dist[v] == nil or du + w < dist[v] then dist[v], ant[v] = du + w, u end
				end
			end
		end
	end
	return ant[i]                       -- busca a partir de j: o "anterior" de i e o proximo passo de i para j
end

-- ===== v1.93: rota por SECOES (Snake Cave, cena 2; ferramentas/evtool/wbot_cave_rota.py, SECOES). Pontos
-- {x, y, caca, raio, secao, acao}: caca 2 = acao (WBOT_CAVE_ACAO[cena][acao]): "falar" = chefe que so aparece / vira
-- inimigo depois do dialogo (links NpcDialog:Step2/Ready do npc.lua do servidor; ex. Polluted Poison Mushroom 176 ->
-- Dicephalous Snake 156, Avatar of Snake Demon 158, Ghost Wind Tao 157); "transporte" = abrir o dialogo da Snake Head
-- Witch 180 com clique simulado e clicar no link do transporte. Secao sem nada que as quests marcadas ainda pedem
-- (WBOT_CAVE_SECOES = nomes dos mobs de cada secao) vira passagem: o bot passa direto (so luta se apanhar).
WBOT_ROTA_ACAO_MAX = 180     -- s no ponto da acao sem terminar: desiste e segue a rota
WBOT_FALAR_SEM_ALVO = 8        -- v2.287: s apanhando sem alvo ao alcance antes de conversar assim mesmo
WBOT_ROTA_REFALAR = 25       -- s depois de falar com o chefe sem briga nenhuma: fala de novo
WBOT_ROTA_ACAO_CHEGOU = 2    -- distancia do ponto da acao (o transporte precisa estar em cima da Witch)
WBOT_ROTA_FIM = 10           -- v1.95: s no fim da rota sem alvo: a cave terminou (sai e deixa a quest de lado)
WBOT_FALAR_VIRA = 4            -- v2.214: s depois da conversa: o NPC vira o chefe (Avatar of Snake Demon: 3 s)
WBOT_ROTA_CLIQUE = 1.5         -- s entre tentativas de abrir o dialogo do transporte

function WBOT_RotaNomeBate(a, b)
	if a == nil or b == nil or a == "" or b == "" then return false end
	return a == b or string.find(a, b, 1, true) ~= nil or string.find(b, a, 1, true) ~= nil
end

-- alguma quest marcada ainda pede um destes nomes dentro da cave? Objetivo da cave que nao e nenhum mob conhecido
-- (item etc.) = sim (faz tudo, como antes). Sem os dados (WBOT.qCaveFalta) = sim.
function WBOT_RotaPendente(cena, nomes)
	if WBOT.caveRun and WBOT.caveRun.cena == cena then return true end   -- v1.149: cave run = a cave inteira
	local sn = WBOT_CAVE_SECOES and WBOT_CAVE_SECOES[cena]
	local falta = WBOT.qCaveFalta and WBOT.qCaveFalta[cena]
	if sn == nil or falta == nil or nomes == nil then return true end
	for _, x in ipairs(falta) do
		local conhecido = false
		for _, l in pairs(sn) do
			for _, n in ipairs(l) do
				if WBOT_RotaNomeBate(n, x) then conhecido = true end
			end
		end
		if not conhecido then return true end
		for _, n in ipairs(nomes) do
			if WBOT_RotaNomeBate(n, x) then return true end
		end
	end
	return false
end

function WBOT_RotaSecaoPrecisa(cena, sec)
	local sn = WBOT_CAVE_SECOES and WBOT_CAVE_SECOES[cena]
	if sn == nil or sec == nil or sn[sec] == nil then return true end
	return WBOT_RotaPendente(cena, sn[sec])
end

-- acao "falar": precisa se o chefe e pedido; com porta (o chefe abre a porta selada do caminho), tambem se alguma
-- secao depois dela ainda precisa
function WBOT_RotaAcaoPrecisa(cena, sec, ac)
	if WBOT_RotaPendente(cena, {ac.chefe_nome or ac.nome}) then return true end
	if ac.porta then
		local sn = WBOT_CAVE_SECOES and WBOT_CAVE_SECOES[cena] or {}
		for s, _ in pairs(sn) do
			if s > (sec or 0) and WBOT_RotaSecaoPrecisa(cena, s) then return true end
		end
	end
	return false
end

-- v2.214: o client Nimbus nao tem as funcoes de achar o NPC pelo tipo e falar com ele
-- (uiUserHelpFindNpcObjectIdListByTableId / uiUserHelpInteractiveByClassId, so do oficial): o patch do WBOT.bat as registra
-- no Lua do jogo com o "WBOTT". Tenta a cada 2 s ate existirem; com o WBOT.bat antigo avisa uma vez no chat.
function WBOT_NpcNativo()
	local agora = WBOT.relogio or 0
	if agora < (WBOT.npcNatProx or 0) then return end
	WBOT.npcNatProx = agora + 2
	uiSendTestEvent("WBOTT")
	if uiUserHelpInteractiveByClassId then
		if WBOT_Log then pcall(WBOT_Log, "LOAD npc functions added to this client") end
		return
	end
	WBOT.npcNatN = (WBOT.npcNatN or 0) + 1
	if WBOT.npcNatN == 5 then
		if WBOT_Log then pcall(WBOT_Log, "LOAD npc functions missing: the new WBOT.bat is not running") end
		pcall(uiClientMsg, "WBOT: open the new WBOT.bat (needed to talk to NPCs in this client).", true)
	end
end

-- ids dos NPCs desse tipo por perto
function WBOT_RotaObjs(tipo)
	local r = {}
	if tipo == nil or uiUserHelpFindNpcObjectIdListByTableId == nil then return r end
	local ok, lista = pcall(uiUserHelpFindNpcObjectIdListByTableId, tipo)
	if not ok or lista == nil then return r end
	if type(lista) ~= "table" then lista = {lista} end
	for _, id in pairs(lista) do
		if type(id) == "number" and id ~= 0 then table.insert(r, id) end
	end
	return r
end

-- v1.96: objeto de quest no chao dentro da cave (ex.: Polluted Mushroom 174 -> Mushroom Spore, quest 111, Snake
-- Cave). WBOT.qCaveColeta[cena] (WBOT_QCaveFaltaCalc) = entradas da WBOT_QCOLETA das quests marcadas que ainda pedem o
-- item. No ponto de caca da rota com um desses objetos a ate WBOT_ROTA_COLETA_RAIO: anda ate ele, desce da montaria,
-- clique direito simulado (WBOTC, como a caixa de fora) e "Pick up all" na janela de loot. nil = nada a pegar ali.
WBOT_ROTA_COLETA_RAIO = 8
WBOT_ROTA_COLETA_MAX = 40    -- s num objeto sem conseguir: segue

function WBOT_RotaColeta(agora, cena, R, p, cc, cx, cy)
	local lista = WBOT.qCaveColeta and WBOT.qCaveColeta[cena]
	if lista == nil or cx == nil then return nil end
	R.colFeito = R.colFeito or {}
	local C = R.col
	if C == nil or C.i ~= R.i then
		C = nil
		for _, e in ipairs(lista) do
			local pts = e[4]
			for k = 1, math.floor(table.getn(pts) / 2) do
				local px, py = pts[2 * k - 1], pts[2 * k]
				local chave = e[1] .. ":" .. px .. ":" .. py
				if not R.colFeito[chave] and math.abs(px - p[1]) + math.abs(py - p[2]) <= WBOT_ROTA_COLETA_RAIO then
					C = {i = R.i, e = e, x = px, y = py, chave = chave, tent = 0, desde = agora}
					break
				end
			end
			if C then break end
		end
		R.col = C
		if C == nil then return nil end
	end
	local function fim()
		R.colFeito[C.chave] = true
		R.col = nil
	end
	if agora - C.desde > WBOT_ROTA_COLETA_MAX then fim() return nil end
	local d = math.sqrt((C.x - cx) * (C.x - cx) + (C.y - cy) * (C.y - cy))
	if d > WBOT_COLETA_PERTO and not C.abriu and C.tent == 0 then
		WBOT_Ir(agora, "rotacol:" .. C.chave, function() WBOT_Andar("rota:coleta", cena, C.x, C.y) end)
		WBOT.proxTick = agora + WBOT_ROTA_TICK
		WBOT_Estado(string.format("Cave: going to pick %s (%d)", C.e[2], math.floor(d)))
		return true
	end
	WBOT_IrFim()
	-- v2.16: o mesmo fluxo da coleta de fora (Lost Book): em cima do ponto, a pe, clique no centro, "Pick up all"
	C.tipo = C.e[1]
	local r = WBOT_ColetaPegar(agora, C, C.e[2], cena, C.x, C.y, cx, cy, "rota:coleta")
	if r == "pegou" or r == "nada" then fim() return nil end
	if r == "andando" then WBOT.proxTick = agora + WBOT_ROTA_TICK end
	return true
end

function WBOT_RotaBoss(agora, R, p, ac, cc, vivo, A)
	local nome = ac.nome or "boss"
	local papel = WBOT_BossPapel()
	if WBOT_CAVE_SECOES and WBOT_CAVE_SECOES[R.cena] and WBOT.qCaveFalta and WBOT.qCaveFalta[R.cena]
			and not WBOT_RotaPendente(R.cena, {nome}) then
		return false                                       -- a quest nao pede mais: morreu
	end
	local objs = WBOT_RotaObjs(ac.npc)
	if table.getn(objs) == 0 then
		if agora - (A.visto or A.ini) > 8 then return false end
		WBOT_Estado("Boss: looking for " .. nome)
		return true
	end
	A.visto = agora
	local boss = objs[1]
	local id = WBOT_AlvoInfo()
	if papel == "fada" then
		if id == boss then pcall(WBOT_AlvoSet, 0) end
		WBOT.semCaca = true
		WBOT_Estado("Boss " .. nome .. ": healer ready (no attack)")
		return true
	end
	if papel == "damage" then
		local desde = WBOT_BossTankDesde(agora, A, boss)
		if desde == nil or agora - desde < WBOT_BOSS_DANO_ESPERA then
			if id == boss then pcall(WBOT_AlvoSet, 0) end
			WBOT.semCaca = true
			WBOT_Estado(desde and string.format("Boss %s: waiting %d s", nome, math.ceil(WBOT_BOSS_DANO_ESPERA - (agora - desde)))
				or ("Boss " .. nome .. ": waiting the tank"))
			return true
		end
	end
	-- tank, damage liberado ou sem papel: ataca o boss
	WBOT_AlvoPedir(agora, "rota:boss", WBOT_PRIO_ACAO, boss, 1.5, "boss " .. tostring(nome))   -- v2.0: arbitro
	WBOT_Estado("Boss " .. nome .. ": attacking" .. (papel and (" (" .. papel .. ")") or ""))
	return true
end

WBOT_PORTAO_ESPERA = 8   -- v2.38: s parado depois de cada tentativa de abrir o portao (ele quebra ~5 s depois)
WBOT_PORTAO_VEZES = 6    -- v2.38: tentativas de abrir
WBOT_PORTAO_PROCURA = 160   -- v2.39: ticks procurando o portao (TAB + varredura de cliques) antes de desistir
WBOT_PORTAO_VARRE_ESPERA = 2.5   -- v2.41: era 1,2 (clique novo durante a barra de abertura pode corta-la)
WBOT_PORTAO_TESTE_CADA = 3   -- v2.40: cliques da varredura entre testes de passagem
WBOT_PORTAO_QUEBRA = 6       -- v2.40: s depois do ultimo clique antes de testar (o portao some ~5 s depois)
WBOT_PORTAO_TESTE = 3        -- v2.40: s andando para o proximo ponto no teste
WBOT_PORTAO_ANDOU = 4        -- v2.40: andou isso = passou pelo portao
-- v2.39: cliques direitos em volta do personagem (px a partir do centro da tela; y negativo = para cima)
WBOT_PORTAO_VARRE = {{0, -120}, {0, -200}, {-90, -160}, {90, -160}, {0, -280}, {-170, -230}, {170, -230},
	{-200, -120}, {200, -120}, {0, -70}, {-120, -60}, {120, -60}, {0, -360}, {-260, -300}, {260, -300}}

-- no ponto da acao. true = ainda cuidando (o bot fica ali cacando: luta com quem aparecer); false = acabou
function WBOT_RotaAcao(agora, R, p, ac, cc, vivo)
	local A = R.acao
	if A == nil or A.i ~= R.i then
		A = {i = R.i, ini = agora, falou = 0, cliques = 0, prox = 0}
		R.acao, R.conversou = A, nil
	end
	WBOT.ini = {cc, p[1], p[2]}
	if agora - A.ini > WBOT_ROTA_ACAO_MAX and not (ac.tipo == "falar" and agora < (WBOT.ultLuta or 0) + 10) then
		WBOT.qRotaFala, WBOT.qRotaTransp = nil, nil
		return false
	end
	if ac.tipo == "boss" then return WBOT_RotaBoss(agora, R, p, ac, cc, vivo, A) end   -- v1.137
	if ac.tipo == "matar" then                          -- v1.144: matar o NPC que libera o proximo boss (Vitals 4667)
		-- v1.145: o que ele libera ja existe (alguem matou o Vitals: o General de luta 4675 nasceu) = segue na hora
		if ac.libera and table.getn(WBOT_RotaObjs(ac.libera)) > 0 then return false end
		local objs = WBOT_RotaObjs(ac.npc)
		if table.getn(objs) == 0 then
			if A.visto or agora - A.ini > 3 then return false end
			WBOT_Estado("Cave: looking for " .. (ac.nome or ""))
			return true
		end
		A.visto = agora
		WBOT_AlvoPedir(agora, "rota:matar", WBOT_PRIO_ACAO, objs[1], 1.5, "matar " .. tostring(ac.nome))   -- v2.0
		WBOT_Estado("Cave: killing " .. (ac.nome or ""))
		return true
	end
	if ac.tipo == "clicar" then                         -- v1.137: clique direito num NPC/objeto
		-- v2.38 (teste do usuario no Ice Gate: "clicar com o direito na gate, esperar o cooldown dela, ela quebra, ai sim o
		-- player passa"; log: nenhum clique, a acao acabava em 5 s porque a lista de objetos do tipo vinha vazia e o bot
		-- estava lutando). npc.lua do servidor (CAI_4352/4351): o clique de abrir chama OnOpen -> estado Special e ~5 s
		-- depois o portao some e solta os monstros. Agora: o portao e achado tambem pelo alvo selecionado e pelo TAB (o TAB
		-- pega o Ice Gate); so acaba quando o portao, depois de visto, some; depois de cada tentativa espera
		-- WBOT_PORTAO_ESPERA s PARADO (sem TAB nem ataque: A.parado); apanhando = luta e o tempo nao conta.
		A.parado = false
		if agora < (WBOT.hpCaiuAte or 0) then           -- apanhando: luta (a caca) e recomeca a espera depois
			A.prox = math.max(A.prox, agora + 1)
			A.lutou = agora
			return true
		end
		local objs = WBOT_RotaObjs(ac.npc)
		local gid = objs[1]
		local tid, tnome, _, _, _, _, _, _, thp = WBOT_AlvoInfo()
		-- v2.41: o jogo mostra o portao com HP 0 (log: alvo=Prison Gate vivo=false): aceita pelo nome; quando ele some, o
		-- alvo some junto
		if gid == nil and tid and tid ~= 0 and WBOT_RotaNomeBate(tnome, ac.nome) then gid = tid end
		if gid then
			if A.visto == nil and A.varreu and agora - A.varreu < 3 then   -- v2.39: achou pelo clique da varredura
				A.cliques, A.prox = A.cliques + 1, agora + WBOT_PORTAO_ESPERA
				if WBOT_Log then pcall(WBOT_Log, "CAVE click " .. tostring(ac.nome) .. ": selected by the screen click, waiting") end
			end
			A.visto, A.gid, A.sumiu = agora, gid, nil
		elseif A.visto then                              -- ja visto e agora nao: quebrou (ou alguem abriu)
			A.sumiu = A.sumiu or agora
			if agora - A.sumiu >= 2 then
				if WBOT_Log then pcall(WBOT_Log, "CAVE click " .. tostring(ac.nome) .. ": gone, path open") end
				return false
			end
		end
		if gid == nil then                                -- ainda nao achou: TAB ate pegar o portao
			A.procura = (A.procura or 0) + 1
			-- v2.40 (teste do usuario: um clique da varredura quebrou o Ice Gate, mas o clique nao deixou o portao
			-- selecionado e o bot ficou procurando): teste de passagem. A cada WBOT_PORTAO_TESTE_CADA cliques da
			-- varredura, espera WBOT_PORTAO_QUEBRA s (o portao some ~5 s depois do clique) e anda ate o proximo ponto da
			-- rota por WBOT_PORTAO_TESTE s: andou WBOT_PORTAO_ANDOU = o portao abriu, a rota segue; parado = procura de novo.
			local T = A.teste
			if T then
				local _, tx, ty = WBOT_Posicao()
				if tx and math.abs(tx - T.x) + math.abs(ty - T.y) >= WBOT_PORTAO_ANDOU then
					if WBOT_Log then pcall(WBOT_Log, string.format("CAVE click %s: walked through (%d,%d -> %d,%d), path open",
						tostring(ac.nome), T.x, T.y, tx, ty)) end
					return false
				end
				if agora < T.ate then
					A.parado = true
					WBOT_Estado("Cave: checking if " .. (ac.nome or "") .. " is open")
					return true
				end
				A.teste = nil
				pcall(WBOT_Andar, "rota:porta", cc, p[1], p[2])   -- volta ao ponto da acao e procura de novo
			elseif A.varreu and A.varreN and A.varreN >= WBOT_PORTAO_TESTE_CADA and agora - A.varreu >= WBOT_PORTAO_QUEBRA then
				local rotaC = WBOT_CAVE_ROTA and WBOT_CAVE_ROTA[cc]
				local q = rotaC and rotaC[R.i + 1]
				local _, tx, ty = WBOT_Posicao()
				if q and tx then
					A.varreN = 0
					A.teste = {x = tx, y = ty, ate = agora + WBOT_PORTAO_TESTE}
					pcall(WBOT_Andar, "rota:porta", cc, q[1], q[2])
					if WBOT_Log then pcall(WBOT_Log, string.format("CAVE click %s: testing the way to %d,%d", tostring(ac.nome), q[1], q[2])) end
					A.parado = true
					return true
				end
			end
			if (A.procura > WBOT_PORTAO_PROCURA and not A.visto) or (A.visto and A.sumiu) then
				if not A.visto then
					if WBOT_Log then pcall(WBOT_Log, "CAVE click " .. tostring(ac.nome) .. ": not found, going on") end
					return false
				end
				A.parado = true
				return true
			end
			-- v2.39 (teste do usuario no 003: a lista por tipo vem vazia e o TAB nunca pega o Ice Gate; o portao impede
			-- chegar perto e o clique no centro da tela pega o personagem): em rodizio com o TAB, clique direito EM VOLTA
			-- do personagem (WBOT_PORTAO_VARRE, pixels a partir do centro da tela, primeiro para cima, onde o portao fica
			-- quando o personagem anda ate ele). O clique que acerta seleciona o portao (e ja e o clique de abrir): achou
			-- o id = espera parado e o resto segue como acima. Precisa do ajudante de clique (WBOT.bat / launcher).
			if agora >= (A.tab or 0) and (A.varreN or 0) < WBOT_PORTAO_TESTE_CADA then   -- v2.40: pausa para o teste
				A.tab = agora + WBOT_PORTAO_VARRE_ESPERA
				A.varre = (A.varre or 0) + 1
				if A.varre - 2 * math.floor(A.varre / 2) == 1 then
					WBOT_AlvoTab()
				else
					local k = math.floor(A.varre / 2)
					local o = WBOT_PORTAO_VARRE[1 + math.mod(k - 1, table.getn(WBOT_PORTAO_VARRE))]
					if WBOT_Montado() then WBOT.desmontarN = 0; WBOT_Desmontar(agora) end
					WBOT.cliqueT = WBOT_Agora(); uiSendTestEvent("WBOTER" .. o[1] .. "," .. o[2])
					uiSendTestEvent("WBOTK")
					A.varreu = agora                     -- se este clique selecionar o portao, ele ja abriu
					A.varreN = (A.varreN or 0) + 1        -- v2.40: cliques desde o ultimo teste de passagem
					if WBOT_Log then pcall(WBOT_Log, string.format("CAVE click %s: searching, right click screen %+d,%+d",
						tostring(ac.nome), o[1], o[2])) end
				end
			end
			A.parado = true
			WBOT_Estado("Cave: looking for " .. (ac.nome or ""))
			return true
		end
		A.parado = true
		if WBOT_Montado() then                           -- so abre a pe
			WBOT.desmontarN = 0
			WBOT_Desmontar(agora)
			WBOT_Estado("Cave: dismounting to click " .. (ac.nome or ""))
			return true
		end
		if agora < A.prox then
			WBOT_Estado(string.format("Cave: %s opening, %d s", ac.nome or "", math.ceil(A.prox - agora)))
			return true
		end
		if A.cliques >= WBOT_PORTAO_VEZES then
			if WBOT_Log then pcall(WBOT_Log, "CAVE click " .. tostring(ac.nome) .. ": did not open after " .. A.cliques .. " tries") end
			return false
		end
		A.cliques = A.cliques + 1
		A.prox = agora + WBOT_PORTAO_ESPERA
		pcall(WBOT_AlvoSet, gid)
		-- rodizio: interacao do jogo pelo tipo (igual ao clique direito) / pacote do clique no objeto (WBOTI)
		local k2 = A.cliques - 2 * math.floor(A.cliques / 2)
		if k2 == 1 and uiUserHelpInteractiveByClassId then
			pcall(uiUserHelpInteractiveByClassId, ac.npc)
		else
			uiSendTestEvent("WBOTI" .. gid)
		end
		if WBOT_Log then pcall(WBOT_Log, string.format("CAVE click %s try %d way %s (id %s)", tostring(ac.nome), A.cliques,
			k2 == 1 and "interact" or "WBOTI", tostring(gid))) end
		WBOT_Estado("Cave: clicking " .. (ac.nome or "") .. " " .. A.cliques)
		return true
	end
	if ac.tipo == "transporte" then
		-- v1.165: no NPC do transporte (ex.: Snake Head Witch no altar da Snake Cave) entrega as quests prontas e pega
		-- as que ele oferece antes de usar o transporte (WBOT_QPassaDialogo no dialogo)
		-- v2.51 (pedido do usuario no Altar Stone da BC: nao matar os mobs antes, entrar direto no teleporte): no ponto
		-- do transporte nao caca nem segura alvo (so luta apanhando) e a 1a tentativa e a interacao pelo tipo
		A.parado = not WBOT_Apanhando(agora)
		-- v2.62: speed run (pedido do usuario): no teleporte nao ataca nem apanhando; entra mesmo sendo atacado
		A.parado = true   -- v2.63: em todo modo (pedido do usuario): no NPC do teleporte nao procura mob nem luta, entra
		if A.parado then
			local tid = WBOT_AlvoInfo()
			if tid and tid ~= 0 and not WBOT_RotaObjsTem(ac.npc, tid) then pcall(WBOT_AlvoSet, 0) end
		end
		if WBOT_QPassaTick and WBOT_QPassaTick(agora) then return true end
		if agora < A.prox then return true end
		A.prox = agora + WBOT_ROTA_CLIQUE
		A.cliques = A.cliques + 1
		WBOT.qRotaTransp = {ate = agora + 8, i = R.i, links = ac.links, A = A}   -- v2.30: links preferidos (Devil Realm)
		-- v1.142: o link do transporte SO com o dialogo aberto, pelo tratador do clique no link do dialogo (o mesmo que
		-- o jogo roda no clique; mandar o link sem o dialogo derruba a conexao). Para abrir o dialogo: seleciona o NPC e
		-- manda o pacote do clique nele (WBOTI<id>; o clique simulado no centro da tela pegava o personagem, nao o
		-- White Parrot), em rodizio com o clique simulado e a funcao de falar.
		local dlg = uiGetglobal("layWorld.frmDialogerEx")
		local k3 = A.cliques - 3 * math.floor(A.cliques / 3)
		local objs = WBOT_RotaObjs(ac.npc)
		-- v2.25: nao desce da montaria (o dialogo do NPC de transporte abre montado; pedido do usuario)
		if ac.de and ac.para and dlg and dlg:getVisible() then
			-- v2.214: no Nimbus o teleporte do NPC e em Lua (NpcDialog:traffic39): usa o link que o dialogo ofereceu
			local link = A.linkLua or ("traffic:Station?from=" .. ac.de .. "&to=" .. ac.para)
			local ed = SAPI.GetChild(dlg, "edtdialogerTest")
			if ed and layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink then
				pcall(layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink, ed, 0, link)
				if WBOT_Log then pcall(WBOT_Log, "TRANSPORT click " .. link) end
			end
		elseif k3 == 1 and uiUserHelpInteractiveByClassId then   -- v2.51: interacao pelo tipo primeiro (abre no 003 e no oficial)
			pcall(uiUserHelpInteractiveByClassId, ac.npc)
		elseif k3 == 2 and objs[1] then
			pcall(WBOT_AlvoSet, objs[1])
			uiSendTestEvent("WBOTI" .. objs[1])
		else
			uiSendTestEvent("WBOTC")
		end
		WBOT_Estado("Cave: transport (" .. (ac.nome or "") .. ") " .. A.cliques)
		return true
	end
	-- falar: o NPC (ou o chefe que ele cria) some quando morre
	local npcs = WBOT_RotaObjs(ac.npc)
	local chefes = WBOT_RotaObjs(ac.chefe)
	local nome = ac.chefe_nome or ac.nome or ""
	if table.getn(npcs) == 0 and table.getn(chefes) == 0 then
		if A.falou > 0 or agora - A.ini > 5 then
			WBOT.qRotaFala = nil
			return false
		end
		return true
	end
	if table.getn(chefes) > 0 then
		if not vivo then pcall(WBOT_AlvoSet, chefes[1]) end
		WBOT_Estado("Cave: fighting " .. nome)
		return true
	end
	-- conversou ha pouco ou esta brigando (ondas do chefe): espera ali
	if (R.conversou and agora - R.conversou < WBOT_ROTA_REFALAR) or (agora < (WBOT.ultLuta or 0) + 10
			and agora - (A.brigou or agora) <= WBOT_FALAR_SEM_ALVO) then
		WBOT_Estado("Cave: waiting " .. nome)
		return true
	end
	-- v2.214: ate o link da conversa ser clicado (R.conversou, WBOT_QEvento) tenta abrir o dialogo a cada 2 s, em rodizio
	-- interacao / clique na tela / pacote (WBOT_NpcAbrirDialogo). Antes falava uma vez e esperava 25 s.
	R.conversou = nil
	A.falou = agora
	WBOT.qRotaFala = {links = ac.links or {}, ate = agora + 15, R = R, ac = ac}
	local dlg = uiGetglobal("layWorld.frmDialogerEx")
	if dlg and dlg:getVisible() then
		A.dlgVisto = A.dlgVisto or agora
		if agora - A.dlgVisto > 5 then               -- aberto sem o link esperado: fecha e fala de novo
			A.dlgVisto = nil
			pcall(function() dlg:Hide() end)
		end
	else
		A.dlgVisto = nil
		A.E = A.E or {}
		WBOT_NpcAbrirDialogo(agora, A.E, "talk", cc, ac.pos and ac.pos[1] or p[1], ac.pos and ac.pos[2] or p[2], ac.nome, ac.npc)
	end
	WBOT_Estado("Cave: talking to " .. (ac.nome or ""))
	return true
end

-- v1.140: nome de NPC da cave que nao se ataca (acoes de transporte/clique e NPC de saida)
function WBOT_RotaNpcAmigo(cena, nome)
	if nome == nil or nome == "" or cena == nil then return false end
	for _, ac in ipairs((WBOT_CAVE_ACAO and WBOT_CAVE_ACAO[cena]) or {}) do
		if ac.tipo ~= "boss" and ac.tipo ~= "matar" and WBOT_RotaNomeBate(ac.nome, nome) then return true end
	end
	for _, e in ipairs((WBOT_CAVES_SAIDA and WBOT_CAVES_SAIDA[cena]) or {}) do
		if WBOT_RotaNomeBate(e[2], nome) then return true end
	end
	return false
end

-- v1.184: o nome e de um chefe de acao da rota (boss, ou chefe chamado pela fala)?
function WBOT_RotaEhChefe(cena, nome)
	if nome == nil or nome == "" or cena == nil then return false end
	for _, ac in ipairs((WBOT_CAVE_ACAO and WBOT_CAVE_ACAO[cena]) or {}) do
		if (ac.tipo == "boss" or ac.tipo == "falar") and ac.chefe_nome and WBOT_RotaNomeBate(ac.chefe_nome, nome) then return true end
	end
	return false
end

-- v2.15: o nome esta na lista "evita" da rota extra em uso (WBOT_CAVE_VARIANTES[..].evita)?
function WBOT_RotaEvita(cena, nome)
	if nome == nil or nome == "" or cena == nil then return false end
	for _, n in ipairs((WBOT.caveEvita and WBOT.caveEvita[cena]) or {}) do
		if WBOT_RotaNomeBate(n, nome) then return true end
	end
	return false
end

-- v1.140: o nome e de algum mob/boss desta cave?
function WBOT_RotaNomeDaCave(cena, nome)
	if nome == nil or nome == "" or cena == nil then return false end
	for _, l in pairs((WBOT_CAVE_SECOES and WBOT_CAVE_SECOES[cena]) or {}) do
		for _, n in ipairs(l) do
			if WBOT_RotaNomeBate(n, nome) then return true end
		end
	end
	return false
end

-- v1.139: ponto da rota para (x, y): o mais cedo (indice <= ate) entre os que ficam a ate 30 do mais perto
WBOT_ROTA_PERTO_FOLGA = 8
WBOT_ROTA_RESYNC = 60        -- v1.182: mais longe que isso do ponto da rota = procura o ponto mais perto de novo
function WBOT_RotaPerto(rota, x, y, ate, de)
	de = de or 1
	local function dd(p) return math.abs(p[1] - (x or 0)) + math.abs(p[2] - (y or 0)) end
	local md = nil
	for i, p in ipairs(rota) do
		if i > ate then break end
		if i >= de and (md == nil or dd(p) < md) then md = dd(p) end
	end
	if md == nil then return 1 end
	-- v1.180: o mais cedo a ate md + 8 (era + 30: em (301,-43) da Snake Cave escolhia o ponto 41 (319,-48), atras da
	-- pedra, e o bot ia reto ate ele: "Failed to auto-path" sem fim)
	local e8
	for i, p in ipairs(rota) do
		if i > ate then break end
		if i >= de and dd(p) <= md + WBOT_ROTA_PERTO_FOLGA then e8 = i; break end
	end
	e8 = e8 or de
	-- ... menos quando esse ponto e a chegada de um teleporte da propria cave (Laurel: a entrada 98,41 e tambem o
	-- destino do White Parrot): entrando, comeca pelo ponto mais cedo a ate md + 30 antes do teleporte (v1.139)
	local acoes = WBOT_CAVE_ACAO and WBOT_CAVE_ACAO[WBOT_RotaCenaDe and WBOT_RotaCenaDe(rota) or 0]
	local q = rota[e8 - 1]
	if q and q[3] == 2 and acoes and q[6] and acoes[q[6]] and acoes[q[6]].tipo == "transporte" then
		for i, p in ipairs(rota) do
			if i >= e8 - 1 then break end
			if i >= de and dd(p) <= md + 30 then return i end
		end
	end
	return e8
end

-- cena de uma rota (para achar as acoes dela)
function WBOT_RotaCenaDe(rota)
	for c, r in pairs(WBOT_CAVE_ROTA or {}) do if r == rota then return c end end
	return nil
end

-- v1.139: primeiro ponto depois do ultimo transporte antes de i (morreu depois do teleporte: nao refaz o trecho de
-- antes dele)
function WBOT_RotaDepoisTransp(rota, acoes, i)
	local de = 1
	for k = 1, math.min(i, table.getn(rota)) - 1 do
		local q = rota[k]
		if q[3] == 2 and acoes and q[6] and acoes[q[6]] and acoes[q[6]].tipo == "transporte" then de = k + 1 end
	end
	return de
end

-- v2.213: rota direta (bosses escolhidos na aba Caves): anda ate o ponto pelo A*, montando como na rota normal.
-- "andando" / "chegou" / "pular" (sem caminho por WBOT_DIRETA_SEM s: segue para o proximo)
WBOT_DIRETA_PERTO = 12
WBOT_DIRETA_SEM = 120
function WBOT_RotaDiretaIr(agora, R, cena, p, acoes)
	local st = WBOT_Ir(agora, "rota:" .. cena .. ":" .. R.i, function()
		if WBOT.astar then WBOT.astar.pediu, WBOT.astar.parT = nil, nil end
	end)
	local ac = p[3] == 2 and acoes and acoes[p[6]]
	local nome = ac and (ac.chefe_nome or ac.nome) or p.nome or "the next boss"
	if WBOT.anda and WBOT.anda.montar then
		WBOT_Estado("Going to " .. nome .. " - " .. st)
		return "andando"
	end
	local r = WBOT_AstarIr(agora, "rota:direta", cena, p[1], p[2], true)
	if r == "sem" then
		R.semDesde = R.semDesde or agora
		if agora - R.semDesde > WBOT_DIRETA_SEM then
			R.semDesde = nil
			WBOT_Log("ROUTE direct: no way to " .. nome .. ", next")
			return "pular"
		end
		WBOT_Estado("No way to " .. nome .. " now, trying again")
		return "andando"
	end
	if r == "andando" then
		if WBOT.astar and WBOT.astar.presos == 0 then R.semDesde = nil end
		local _, x, y = WBOT_Posicao()
		WBOT_Estado(string.format("Going to %s (%d)", nome, math.sqrt((x - p[1]) * (x - p[1]) + (y - p[2]) * (y - p[2]))))
	end
	return r
end

-- dentro de uma cave com rota: acha um mob, mata, vai ao proximo ponto. true = andando (o tick para aqui); false =
-- caca no ponto atual (WBOT.ini = ponto)
function WBOT_QRotaCave(agora, cena, a)
	if WBOT_CaveVarSync() then WBOT.qRota = nil end   -- v2.15: rota extra da cave (cave run "QG") trocada
	-- v2.31: voando pelo Teleport Pillar (voo guiado do servidor): espera; na chegada o "pulo" para a frente segue a rota
	if WBOT_EmVoo() then
		if WBOT.qRotaTransp then WBOT.qRotaTransp = nil end
		WBOT_Estado("Cave: flying (teleport)")
		return true
	end
	local rota = WBOT_CAVE_ROTA[cena]
	local cc, cx, cy = WBOT_Posicao()
	local R = WBOT.qRota
	if R == nil or R.cena ~= cena then
		-- comeca no ponto mais perto de onde esta (v1.139: o MAIS CEDO da rota entre os perto: a entrada aparece de novo
		-- depois do teleporte do White Parrot e o bot pulava os 3 primeiros bosses)
		R = {cena = cena, i = rota.direto and 1 or WBOT_RotaPerto(rota, cx, cy, table.getn(rota)), passo = 1, alvo = agora, voltas = 0, feito = {},
			morreuN = WBOT.morreuN or 0, portao = true}   -- v2.67: so comeca com o time todo dentro da cave (lider na frente)
		WBOT.qRota = R
		if WBOT_RotaMemUsar(agora, R, rota, cena, cx, cy, cc) == "fim" then   -- v2.284
			WBOT.caveFim = WBOT.caveFim or {}
			WBOT.caveFim[cena] = agora + WBOT_Q_DEPOIS
			WBOT.qRota = nil
			return true
		end
	else
		WBOT_RotaMemGuardar(R, rota, cena)   -- v2.284: o que ja foi feito nesta cave
	end
	local n = table.getn(rota)
	-- v1.93: rota por secoes: tipo efetivo do ponto (secao sem nada a fazer = passagem; acao ja feita = passagem;
	-- transporte so indo para a frente) e o que as quests ainda pedem dentro da cave (a cada 3 s)
	local acoes = WBOT_CAVE_ACAO and WBOT_CAVE_ACAO[cena]
	R.feito = R.feito or {}
	if acoes and agora >= (R.faltaProx or 0) then
		R.faltaProx = agora + 3
		if WBOT_QCaveFaltaCalc then pcall(WBOT_QCaveFaltaCalc) end
	end
	-- v1.97: Sync characters: membro segue o ponto do lider (L) na mesma cave
	local papel, lid, sMembros = nil, nil, nil
	local ctime = nil
	if WBOT_SyncLigado() then papel, lid, sMembros = WBOT_SyncPapel(agora) end
	if papel == nil then papel, lid, sMembros, ctime = WBOT_CaveTime(agora, cena) end   -- v1.181: time junto na cave
	local L = (papel == "membro" and lid and lid[1] == cena and lid[2] and lid[2] > 0) and lid[2] or nil
	-- v2.61: speed run em time (pedido do usuario): cada um vai como se estivesse sozinho (sem ajudar quem esta em
	-- combate, sem esperar a cada ponto, membro nao fica preso ao ponto do lider); o time so se espera logo depois
	-- do teleporte e no ultimo ponto de caca antes do boss (antes de atacar)
	local speed = WBOT.caveRun ~= nil and WBOT.caveRun.cena == cena and WBOT.caveRun.modo == "S"
	if speed then L = nil end
	-- v2.243: quem so me segue (Follow, sem rodar a rota) tambem e do time
	local segue = nil
	if not speed and papel ~= "membro" then
		segue = WBOT_CaveTimeTodos(agora, cena, sMembros)
		if table.getn(segue) > 0 and not rota.kill and (sMembros == nil or sMembros.caveTime) then papel, sMembros = "lider", segue end
	end
	-- v2.218: lista da quest de guilda (46_cavequest): o time conta tambem quem so segue; ponto que ninguem precisa mais
	-- e pulado; membro que roda o modo vai ao ponto do lider (sem pular o transporte dele)
	if rota.kill then
		if papel ~= "membro" or L == nil then
			papel, L, sMembros = "lider", nil, WBOT_KillTime(agora, cena)
			local iN = WBOT_KillAvancar(agora, R, rota, cy)
			if iN == nil then
				WBOT_KillFim(agora, cena, rota.kill)
				return true
			end
			if iN ~= R.i then R.i, R.chegou, R.acao = iN, nil, nil; WBOT_IrFim() end
		elseif L ~= R.i and not R.teleportou then
			local alvoI = math.min(n, L)
			for i = R.i, alvoI - 1 do
				local ac = rota[i][3] == 2 and acoes and acoes[rota[i][6]]
				if ac and ac.tipo == "transporte" and not R.feito[i] and alvoI > i then alvoI = i end
			end
			if alvoI ~= R.i then R.i, R.chegou, R.acao = alvoI, nil, nil; WBOT_IrFim() end
		end
		R.ate, R.passo = nil, 1
	end
	local function tipo(q, idx)
		if q[3] == 1 then
			if q[5] and acoes and not WBOT_RotaSecaoPrecisa(cena, q[5]) then return 0 end
			return 1
		elseif q[3] == 2 then
			local ac = acoes and q[6] and acoes[q[6]]
			if ac == nil or R.feito[idx] then return 0 end
			if ac.tipo == "transporte" then
				if (R.ate and R.ate > idx) or (not R.ate and R.passo == 1) then return 2 end
				return 0
			end
			if ac.tipo == "boss" then                    -- v1.137: o time todo vai ao boss (cada um no seu papel)
				if R.ate or not WBOT_RotaAcaoPrecisa(cena, q[5], ac) then return 0 end
				return 2
			end
			if R.ate or L or not WBOT_RotaAcaoPrecisa(cena, q[5], ac) then return 0 end   -- v1.97: o lider fala
			return 2
		elseif q[3] == 3 then
			return 3                                 -- v1.176: passagem "so luta se apanhar" (trilha verde)
		end
		return 0
	end
	-- v1.50: o personagem "pulou" (morreu e reviveu no inicio da cave, ou foi teleportado): ir direto ao ponto onde
	-- estava dava "Failed to auto-path" (parede no meio). Agora volta PELA ROTA: recomeca no ponto mais perto e segue
	-- os pontos em ordem ate o de antes (R.ate), sem parar nos grupos ja limpos (so luta se apanhar)
	-- v1.93: pulo depois do transporte: segue do ponto seguinte ao da Witch (o destino)
	local dest = R.teleportou and rota[R.teleportou + 1]
	if cx and R.ultPos and dest and (math.abs(cx - R.ultPos[1]) + math.abs(cy - R.ultPos[2]) > 40)
			and math.abs(cx - dest[1]) + math.abs(cy - dest[2]) <= 40 then
		R.feito[R.teleportou] = true
		R.portao, R.portaoPerto, R.portaoDesde, R.portaoLider, R.portaoSaiu = true, true, nil, nil, nil   -- v2.67
		R.i = math.min(n, R.teleportou + 1)
		R.teleportou, R.chegou, R.acao, R.exato = nil, nil, nil, nil
		if R.ate and R.ate <= R.i then R.ate = nil end
		WBOT.qRotaTransp = nil
		WBOT_IrFim()
		R.ultPos = {cx, cy, cc}
	end
	if rota.direto and cx and R.ultPos and math.abs(cx - R.ultPos[1]) + math.abs(cy - R.ultPos[2]) > 40 then
		-- v2.213: rota direta (bosses escolhidos): morreu/pulou = continua indo ao mesmo boss, de onde estiver (A*)
		R.chegou, WBOT.astar = nil, nil
		WBOT_IrFim()
	elseif cx and R.ultPos and (math.abs(cx - R.ultPos[1]) + math.abs(cy - R.ultPos[2]) > 40 or cc ~= R.ultPos[3]) then
		local melhor = WBOT_RotaPerto(rota, cx, cy, n, WBOT_RotaDepoisTransp(rota, acoes, R.i))   -- v1.139
		if melhor > R.i then
			-- v1.182: pulou para a FRENTE (andou com o time/lutando): segue dali, sem voltar
			R.i, R.chegou, R.exato, R.passo, R.ate = melhor, nil, nil, 1, nil
			WBOT_IrFim()
		elseif melhor < R.i then
			R.ate = R.ate or R.i
			R.passo = (R.ate >= melhor) and 1 or -1
			R.i, R.chegou = melhor, nil
			WBOT_IrFim()
		end
	end
	if cx then R.ultPos = {cx, cy, cc} end
	if (WBOT.morreuN or 0) ~= R.morreuN then   -- v2.243: morri e revivi: cura, espera e acao do boss do zero
		if not speed and papel ~= "membro" then R.reagrupa = {} end   -- v2.256
		R.morreuN = WBOT.morreuN or 0
		R.curaOk, R.curaI, R.curaDesistiu, R.saude, R.saudeLivre, R.coleira, R.prot, R.chefeB = nil, nil, nil, nil, nil, nil, nil, nil
		local ac = R.acao and rota[R.i] and acoes and acoes[rota[R.i][6]]
		if ac and (ac.tipo == "boss" or ac.tipo == "falar") then R.acao = nil end
	end
	-- v1.182: longe demais do ponto atual sem ter "pulado" (lutando/seguindo o time andou para a frente: o lider ficou
	-- com o ponto 146 (204,-122) estando em 191,51 e tentava voltar 173 em linha reta) = recomeca no ponto da rota mais
	-- perto, depois do ultimo teleporte, procurando tambem para a frente
	do
		local q0 = rota[R.i]
		if cx and q0 and not rota.direto and not R.ate and not R.teleportou and math.abs(cx - q0[1]) + math.abs(cy - q0[2]) > WBOT_ROTA_RESYNC then
			local novo = WBOT_RotaPerto(rota, cx, cy, n, WBOT_RotaDepoisTransp(rota, acoes, R.i))
			if novo ~= R.i then
				if WBOT_Log then pcall(WBOT_Log, string.format("ROUTE resync %d -> %d (me %d,%d)", R.i, novo, cx, cy)) end
				R.i, R.chegou, R.exato, R.passo = novo, nil, nil, 1
				WBOT_IrFim()
			end
		end
	end
	-- v1.97: membro atras do lider: anda pela rota ate o ponto dele sem parar (so luta se apanhar)
	if L and not rota.kill and L > R.i and (R.ate == nil or R.ate < L) then
		R.ate = math.min(n, L)
		R.passo = 1
	end
	if R.ate and R.i == R.ate then R.ate = nil end
	local p = rota[R.i]
	local tp = tipo(p, R.i)
	-- v1.94: alvo longe (solto pela caca, WBOT_AlvoPerto) vale so ate o proximo ponto da rota
	WBOT.rotaCaveAte = agora + 1
	if R.longePonto ~= R.i then R.longePonto, WBOT.rotaLonge = R.i, WBOT_TabId() end
	-- caca sem filtro de nome: na cave mata o que encontrar no caminho (os da quest estao entre eles)
	WBOT.qAlvoNome, WBOT.qAlvoNomes = nil, nil
	local id, tnome, _, _, _, _, _, _, hp = WBOT_AlvoInfo()
	local vivo = id ~= nil and id ~= 0 and hp ~= nil and hp > 0 and not WBOT_IdAmigo(id)   -- v2.238: eu mesmo / do time nao e alvo
	if vivo and WBOT.rotaLonge and WBOT.rotaLonge[id] then vivo = false end
	-- v2.43 (print do usuario no speed run da Fantasy Palace, Inner Hall 152,444: o TAB pegava sempre o Powerful Fantasy
	-- Guard do outro lado da parede; marcado como inalcancavel a cada 8 s, mas a rota o contava como alvo vivo do ponto e o
	-- ponto de caca nunca acabava): alvo ignorado como inalcancavel nao conta; sem outro, a rota segue (sem apanhar)
	local ferindo = vivo and WBOT_AlvoFerindo(agora, id)   -- v2.239
	local dono = WBOT.alvoDono
	if vivo and dono and dono.fonte == "rota:colado" and dono.id == id and dono.ate > agora then ferindo = true end   -- v2.242
	if vivo and not ferindo and WBOT.ignorados and (WBOT.ignorados[id] or 0) > agora and agora >= (WBOT.hpCaiuAte or 0) then
		pcall(WBOT_AlvoSet, 0)
		vivo = false
	end
	-- v1.140: NPC da cave que nao se ataca (saida, transporte, clique) pego pelo TAB: solta (ficava "lutando" com o
	-- Scrapped Machine Man parado na entrada)
	-- v2.38: no ponto da acao "clicar" o portao dessa acao fica selecionado (a acao precisa do id dele), sem atacar
	local acPorta = tp == 2 and acoes and acoes[p[6]]
	if vivo and acPorta and acPorta.tipo == "clicar" and WBOT_RotaNomeBate(tnome, acPorta.nome) then
		vivo = false
	elseif vivo and R.conversou and acPorta and acPorta.tipo == "falar" and WBOT_RotaNomeBate(tnome, acPorta.nome) then
		-- v2.214: Avatar of Snake Demon / Ghost Wind Tao: o proprio NPC da conversa vira o chefe; depois de conversar
		-- nao e mais "amigo" (antes o alvo era solto em todo tick)
		vivo = agora - R.conversou > WBOT_FALAR_VIRA
		if not vivo then pcall(WBOT_AlvoSet, 0) end   -- depois, so o TAB (que nao pega quem ainda nao se ataca)
	elseif vivo and WBOT_RotaNpcAmigo(cena, tnome) and not (rota.kill and WBOT_KillNomeQuer(agora, rota.kill, tnome)) then
		pcall(WBOT_AlvoSet, 0)
		vivo = false
	end
	local dx, dy = (cx or 0) - p[1], (cy or 0) - p[2]
	local d = math.sqrt(dx * dx + dy * dy)
	if agora >= (R.logProx or 0) and WBOT_Log then   -- v1.180: rastro da rota (log sempre ligado)
		local rk = R.i .. ":" .. math.floor(cx or 0) .. ":" .. math.floor(cy or 0) .. ":" .. tostring(tnome)
		R.logProx = agora + (rk == R.logK and 30 or 3)   -- v2.256: parado no mesmo lugar enchia o log
		R.logK = rk
		pcall(WBOT_Log, string.format("ROUTE %d %d/%d tp=%d d=%.1f me %d,%d -> %d,%d alvo=%s vivo=%s ate=%s exato=%s falhas=%s",
			cena, R.i, n, tp, d, math.floor(cx or 0), math.floor(cy or 0), p[1], p[2], tostring(tnome), tostring(vivo),
			tostring(R.ate), tostring(R.exato), tostring(WBOT.anda and WBOT.anda.n)))
	end
	-- v1.49: secao CAVE do painel Quest. "Attack target if attacked" (WBotCvAtac, ligado se nunca mexido): apanhando,
	-- para e luta. "Attack target if HP % >=" (WBotCvHpOn + WBotCvHp): so procura/ataca alvo com o HP nessa % ou mais;
	-- abaixo, no ponto de caca espera (o descanso normal do bot pode usar as pocoes de descanso) sem puxar monstro.
	-- As duas ligam a caca normal do bot (a mesma do Start) ali onde o personagem esta.
	local atacado = WBOT_Apanhando(agora)   -- v2.0: so HP caindo (o alvo do time e do arbitro)
	-- v2.218: na lista da quest so pancada fresca, depois da ultima morte (na janela de 4 s o TAB puxava outro mob)
	-- v2.243: em toda rota direta (log do Char30 16:00:04: matou um, o TAB pegou um parado e puxou)
	local fresco = rota.kill or (rota.direto and not speed)
	if fresco then atacado = WBOT_FollowApanhando(agora) end
	local optAtac = WBOT_FbRevida(agora, true)   -- v2.228: "Fight back in caves"; voltando depois de morrer nunca
	local correndo = WBOT_Correndo(agora)
	if ferindo and vivo then atacado = true end   -- v2.239: termina a briga que comecou
	if atacado and not optAtac then atacado = false end
	local hpOk = true
	if WBOT_GetCfg("WBotCvHpOn") == "1" then
		local php = 100
		local h, hm = uiGetMyInfo("Hp")
		if h and hm and hm > 0 then php = h * 100 / hm end
		hpOk = php >= (tonumber(WBOT_GetCfg("WBotCvHp") or "") or 60)
	end
	WBOT.semCaca = not hpOk                -- a caca normal nao procura alvo (TAB) com o HP baixo
	-- v1.58: sem alvo vivo e com HP/MP abaixo da % de descanso: descansa ALI (o descanso normal usa as pocoes de
	-- descanso ate "Back to fight %") antes de puxar o proximo mob ou andar. Antes a rota seguia de mob em mob (sempre
	-- havia outro alvo) e o descanso nunca entrava: o personagem ia ate morrer.
	if not vivo and not (atacado and optAtac) and WBOT_PrecisaDescanso(agora) then
		if not WBOT.descansando or WBOT.ini == nil or WBOT.ini[1] ~= cc then WBOT.ini = {cc, cx, cy} end
		WBOT_IrFim()
		WBOT.semCaca = true
		R.alvo = agora
		return false
	end
	-- v2.280: boss ja em luta com o time (mesmo sem bater em mim): ataca, nao pula
	local noTime = false
	if cx and not speed and not correndo and optAtac and not R.ate and WBOT_ChefeNoTime(agora, R, segue, cena, cc, cx, cy, tp == 2) then
		noTime = true
		id, tnome, _, _, _, _, _, _, hp = WBOT_AlvoInfo()
		vivo = true
		ferindo = WBOT_AlvoFerindo(agora, id)
	end
	-- v1.184: chefe da rota (boss / chefe chamado pela fala) pego pelo TAB antes do passo dele: pula (o time todo
	-- atacava a Soul of Snake Demon no ponto de caca antes do boss). Batendo em mim, luta.
	WBOT.ignorados = WBOT.ignorados or WBOT_TabId()
	-- v2.243 (log do Char30 16:03:31): matou um bandido e o TAB pegou o Fa-Yuan parado; a pancada de antes valia 4 s e o boss
	-- foi puxado sem cura e sem o time. Com a vida cheia so luta se ele insistir (WBOT_ChefeBatendo)
	if vivo and tp ~= 2 and not ferindo and (agora >= (WBOT.hpCaiuAte or 0) or (not speed and not WBOT_ChefeBatendo(agora, R, id)))
			and not WBOT_AlvoProtegido(agora, WBOT_PRIO_TIME) and WBOT_RotaEhChefe(cena, tnome) then
		WBOT.ignorados[id] = agora + ((WBOT_FollowApanhando(agora) and (WBOT_AlvoDist() or 999) <= WBOT_KILL_COLADO) and 0.8 or 3)
		pcall(WBOT_AlvoSet, 0)
		vivo = false
		WBOT_Estado("Skipping " .. tostring(tnome) .. " (boss: later)")
	elseif vivo and not ferindo and (agora >= (WBOT.hpCaiuAte or 0) or (not speed and not WBOT_ChefeBatendo(agora, R, id)))
			and not WBOT_AlvoProtegido(agora, WBOT_PRIO_TIME) and WBOT_RotaEvita(cena, tnome) then
		-- v2.15: mob que a rota manda nunca puxar pelo TAB (Zaton ao lado do Callet Head Young na rota QG da HH: puxa
		-- o salao inteiro). Batendo em mim, luta.
		WBOT.ignorados[id] = agora + 3
		pcall(WBOT_AlvoSet, 0)
		vivo = false
		WBOT_Estado("Skipping " .. tostring(tnome) .. " (do not pull)")
	elseif vivo and tp == 2 then
		WBOT.ignorados[id] = nil
	end
	-- v2.218: lista da quest: mob que ninguem precisa (e nao esta batendo) nao e puxado
	if vivo and rota.kill and tp ~= 2 and not atacado and not WBOT_AlvoProtegido(agora, WBOT_PRIO_TIME)
			and not WBOT_KillNomeQuer(agora, rota.kill, tnome) then
		pcall(WBOT_AlvoSet, 0)
		vivo = false
	end
	-- v2.244: chefe da rota morto (mesmo antes do passo dele) = passo feito: nao fica procurando por ele
	-- (a lista da quest de guilda tem a propria memoria dos bosses e das portas: 46_cavequest)
	if not rota.kill and tnome and id and id ~= 0 and WBOT_RotaEhChefe(cena, tnome) then
		if hp and hp > 0 then
			if ferindo then R.chefeVivo = {id = id, nome = tnome, t = agora} end
		elseif R.chefeVivo and R.chefeVivo.id == id and agora - R.chefeVivo.t < 30 then
			for k, q in ipairs(rota) do
				local ac = q[3] == 2 and acoes and acoes[q[6]]
				if ac and ac.tipo == "boss" and not R.feito[k] and WBOT_RotaNomeBate(ac.chefe_nome or ac.nome, tnome) then
					R.feito[k] = true
					if WBOT_Log then pcall(WBOT_Log, "ROUTE " .. tostring(tnome) .. " is dead: step " .. k .. " done") end
					if rota.direto and k < n and (R.i == k or R.i == k - 1) then   -- nem volta ao ponto de caca nem vai ao lugar dele
						R.i, R.chegou, R.exato, R.acao = k + 1, nil, nil, nil
						WBOT_IrFim()
						p = rota[R.i]
						tp = tipo(p, R.i)
						dx, dy = (cx or 0) - p[1], (cy or 0) - p[2]
						d = math.sqrt(dx * dx + dy * dy)
					end
				end
			end
			R.chefeVivo = nil
		end
	end
	if noTime and vivo then
		R.alvo, R.fimDesde, R.coleira = agora, nil, nil
		WBOT.lutaTime = {id = id, ate = agora + 0.6}
		WBOT.ini = {cc, cx, cy}
		WBOT.semCaca = false
		WBOT_IrFim()
		WBOT_Estado("Team: fighting " .. tostring(tnome))
		return false
	end
	-- v2.222: mob do outro lado da parede (espiral da Snake Cave): larga logo
	if vivo and rota.direto and tp ~= 2 and WBOT_DiretaLarga(agora, R, rota, id, tnome, hp, cx, cy, atacado, tp == 1 and d <= WBOT_DIRETA_PERTO) then
		pcall(WBOT_AlvoSet, 0)
		if WBOT.alvoDono and WBOT.alvoDono.id == id then WBOT.alvoDono = nil end
		vivo = false
	end
	-- v2.287 (log do Char40, 29/12 02:56, 48,115): alvo recusado pela parede renovava R.alvo a cada TAB e o ponto nunca acabava
	if vivo and not noTime and WBOT_ParedeCorta(agora, id, tnome, hp) then
		pcall(WBOT_AlvoSet, 0)
		if WBOT.alvoDono and WBOT.alvoDono.id == id then WBOT.alvoDono = nil end
		vivo = false
	end
	-- v2.287: no lugar da conversa nao puxa mob parado de longe (ia e voltava ate os Cacodaemon do corredor sem conversar)
	local fala = tp == 2 and acoes and acoes[p[6]] and acoes[p[6]].tipo == "falar" and d <= WBOT_DIRETA_PERTO
	if fala and vivo and not noTime and not atacado and not ferindo and not WBOT_AlvoProtegido(agora, WBOT_PRIO_TIME)
			and not WBOT_RotaEhChefe(cena, tnome) and (WBOT_AlvoDist() or 0) > WBOT_KILL_DIST then
		pcall(WBOT_AlvoSet, 0)
		WBOT.ignorados[id] = agora + 3
		vivo = false
	end
	if fala and not vivo and not atacado and not R.conversou then WBOT.semCaca = true end
	-- v2.287: no ponto da conversa, apanhando sem ninguem que eu alcance ha WBOT_FALAR_SEM_ALVO s: nao espera, conversa
	if tp == 2 and acoes and acoes[p[6]] and acoes[p[6]].tipo == "falar" and R.acao and R.acao.i == R.i then
		if vivo or R.acao.brigou == nil then R.acao.brigou = agora end
		if atacado and agora - R.acao.brigou > WBOT_FALAR_SEM_ALVO then atacado = false end
	end
	-- v2.45: so depois dos pulos (boss: later / do not pull). Antes o alvo pulado renovava R.alvo a cada TAB e o
	-- ponto de caca nunca acabava (Char15 na HH: Fa-Yuan atras da parede no ponto 39, Zaton no 59)
	if vivo then R.alvo, R.fimDesde = agora, nil end
	-- v1.181/v2.32: time na cave (lider e membros): alguem do time em combate perto = para a rota e ajuda (bate no
	-- alvo dele; sem o alvo dele, a caca normal ali pega quem esta batendo). Antes so o membro ajudava o lider e o
	-- resto seguia a rota com um colega apanhando atras (pedido do usuario).
	-- v2.67 (pedido do usuario): portao do time ao entrar na cave e depois de cada teleporte (todo modo): espera todos
	-- os membros do time com o WBOT (dentro da cave; depois do teleporte, perto de mim); o lider sai na frente e os
	-- membros so saem WBOT_PORTAO_ATRASO (4 s) depois de o lider comecar a andar
	if R.reagrupa and cx and not speed and papel ~= "membro" and WBOT_Reagrupar(agora, R, cc, cx, cy) then return true end   -- v2.256
	if R.portao and cx then
		if WBOT_RotaPortao(agora, R, cena, cc, cx, cy) then return false end
	end
	if speed and R.esperaTele and sMembros and cx then
		if WBOT_SyncEspera(agora, R, sMembros, cena, {cx, cy}) then
			WBOT_IrFim()
			WBOT.ini = {cc, cx, cy}   -- v2.65: sem isso o "Going back" puxava de volta ao ponto de antes do teleporte
			WBOT.semCaca = true
			return false
		end
		R.esperaTele = nil
	end
	-- v2.243 (print do usuario: "o time lutando contra um mob, o lider simplesmente abandona e segue a rota")
	if segue and cx and not correndo and not atacado and not R.teleportou then
		local acB = tp == 2 and acoes and acoes[p[6]]
		local boss = acB and (acB.tipo == "boss" or acB.tipo == "falar") and d <= WBOT_CURA_BOSS_D and not (R.acao and R.acao.i == R.i)
		local aj = WBOT_CaveProtegeTime(agora, R, segue, cena, cc, cx, cy, vivo, boss and (acB.chefe_nome or acB.nome) or nil)
		if aj ~= nil then return aj end
	end
	if sMembros and sMembros.caveTime and cx and not speed and not correndo then
		local cb, cbLonge = WBOT_CaveTimeCombate(agora, sMembros, cc, cx, cy)
		if cb and cb.alvo and tp ~= 2 and (WBOT.ignorados[cb.alvo] or 0) > agora then cb = nil end   -- boss: depois
		if cb and cb.alvo then WBOT.lutaTime = {id = cb.alvo, ate = agora + 0.6} end   -- v2.228: corpo fica para depois
		if cb then
			local meu = cb.alvo and WBOT_AlvoPedir(agora, "time:cave", WBOT_PRIO_TIME, cb.alvo, 3,
				"time " .. tostring(cb.nome))   -- v2.0: arbitro (a caca nao solta por "longe" nem por filtro)
			if meu and WBOT.rotaLonge then WBOT.rotaLonge[cb.alvo] = nil end
			WBOT.ini = {cc, cx, cy}
			WBOT.semCaca = false
			WBOT_IrFim()
			if R.logAjuda ~= cb.nome and WBOT_Log then
				R.logAjuda = cb.nome
				pcall(WBOT_Log, string.format("ROUTE team: %s in combat (%.0f away, target %s), helping",
					tostring(cb.nome), cb.d, tostring(cb.alvo)))
			end
			WBOT_Estado("Team: helping " .. tostring(cb.nome))
			return false
		end
		R.logAjuda = nil
		-- em combate mais longe e atras de mim na rota: volto pela rota ate ele (ali a regra de cima ajuda)
		if cbLonge and cbLonge.rota and cbLonge.rota[1] == cena and cbLonge.rota[2] < R.i and not R.ate then
			R.ate = math.max(1, cbLonge.rota[2])   -- anda ponto a ponto para tras ate o ponto dele
			R.passo = 1                             -- depois segue para a frente
			R.chegou, R.exato = nil, nil
			WBOT_IrFim()
			if WBOT_Log then pcall(WBOT_Log, string.format("ROUTE team: %s in combat at point %d, going back",
				tostring(cbLonge.nome), cbLonge.rota[2])) end
		end
		-- eu apanhando com o time na cave: luto ali mesmo num ponto de passagem (o time para e vem ajudar)
		if atacado and optAtac then
			WBOT.ini = {cc, cx, cy}
			WBOT.semCaca = false
			WBOT_IrFim()
			WBOT_Estado("Team: fighting (under attack)")
			return false
		end
	end
	-- v2.228: corpos que ficaram para depois da luta: antes de seguir a rota
	if not vivo and not correndo and not speed and WBOT_LootLigado() and (WBOT.loot or WBOT_LootFilaTem(agora)) then
		WBOT.ini = {cc, cx, cy}
		WBOT_IrFim()
		R.alvo = agora
		WBOT.semCaca = true   -- v2.243: so o corpo; sem TAB depois dele
		return false
	end
	-- v2.242: rota direta: nao sai andando logo depois de matar um, com os outros ainda batendo (arrastava a cave)
	local acTp = tp == 2 and acoes and acoes[p[6]]
	local transp = acTp and acTp.tipo == "transporte"
	if rota.direto and not speed and not vivo and not correndo and optAtac and tp ~= 0 and not transp and not R.ate and cx then
		local calma = WBOT_CaveCalma(agora)
		if calma then
			WBOT.ini = {cc, cx, cy}
			WBOT_IrFim()
			R.alvo = agora
			WBOT.semCaca = calma ~= "luta"
			if calma == "luta" then WBOT_Estado("Team: fighting (still on me)") return false end
			return true
		end
	end
	-- v2.242: time curado antes do boss
	if vivo and acTp and (acTp.tipo == "boss" or acTp.tipo == "falar") and not ferindo and not atacado and not correndo
			and not (R.acao and R.acao.i == R.i) and not WBOT_AlvoProtegido(agora, WBOT_PRIO_TIME) then
		pcall(WBOT_AlvoSet, 0)      -- v2.243: pego pelo TAB antes de o time estar pronto
		vivo = false
	end
	if acTp and not transp and not R.ate and not correndo and not vivo and not atacado and cx
			and (acTp.tipo == "boss" or acTp.tipo == "falar") and not (R.acao and R.acao.i == R.i)
			and WBOT_CuraAntesBoss(agora, R, acTp.chefe_nome or acTp.nome, cena, d) then
		WBOT.ini = {cc, cx, cy}
		R.alvo = agora
		WBOT.semCaca = true
		return true
	end
	-- v1.140: voltando ao ponto onde morreu (R.ate): vai direto, so luta se apanhar
	if vivo and R.ate and not atacado then
		pcall(WBOT_AlvoSet, 0)
		vivo = false
	end
	-- v1.149: ponto de passagem (roxo no mapa da rota): so passa, nao bate em nada (nem apanhando; pedido do usuario)
	if tp == 0 and not R.ate then
		if vivo then pcall(WBOT_AlvoSet, 0) end
		vivo, atacado = false, false
		WBOT.semCaca = true
	end
	-- v1.176: trilha verde (passagem com defesa): nao puxa nada, mas apanhando luta com quem bate e depois segue
	-- v2.213: rota direta, ainda longe do ponto: igual (nao puxa os mobs do caminho)
	if (tp == 3 or (rota.direto and tp ~= 0 and d > WBOT_DIRETA_PERTO)) and not R.ate then
		local apanhando = agora < (WBOT.hpCaiuAte or 0)
		if fresco then apanhando = atacado end
		if not optAtac then apanhando = false end   -- v2.228
		if not apanhando then
			-- v2.238: o alvo pego no ponto me levou para longe dele sem eu tirar vida (do outro lado da parede): fica fora
			-- ate o proximo ponto; senao voltava ao ponto, o TAB pegava ele de novo e assim sem fim
			local P = R.pego
			if vivo and P and P.id == id and P.i == R.i and R.fora and hp >= P.hp then
				R.fora[id], R.pego = true, nil
				WBOT.ignorados[id] = agora + WBOT_KILL_FORA
				if WBOT_Log then pcall(WBOT_Log, string.format("ROUTE %s took me away from the point %d,%d: next one", tostring(tnome), p[1], p[2])) end
			end
			if vivo then pcall(WBOT_AlvoSet, 0) end
			vivo, atacado = false, false
		else
			atacado = true
		end
		WBOT.semCaca = not apanhando
	end
	-- v2.228: voltando depois de morrer: no ponto de caca acabou a volta; no caminho solta qualquer alvo
	if correndo then
		if tp == 1 and not R.ate and d <= WBOT_ROTA_CHEGOU then
			WBOT_CorreFim(agora, "at the route point")
		else
			if vivo then pcall(WBOT_AlvoSet, 0) end
			vivo, atacado = false, false
			WBOT.semCaca = true
		end
	end
	-- v2.65: no ponto do teleporte (Altar Stone da BC) nunca entrega a vez a caca: sem lutar nem abrir corpo, nem com
	-- mob vivo selecionado nem apanhando (log do Char13: "Fighting"/"Opening body" no ponto 57 antes de clicar)
	if tp == 2 and acoes and acoes[p[6]] and acoes[p[6]].tipo == "transporte" then
		if vivo and not WBOT_RotaObjsTem(acoes[p[6]].npc, id) then pcall(WBOT_AlvoSet, 0) end
		vivo, atacado = false, false
		WBOT.semCaca = true
	end
	if (atacado and optAtac) or (vivo and hpOk) then
		if vivo and rota.direto and tp == 1 and (R.pego == nil or R.pego.id ~= id or R.pego.i ~= R.i) then
			R.pego = {id = id, hp = hp, i = R.i}   -- v2.238
		end
		if d > WBOT_ROTA_CHEGOU then WBOT.ini = {cc, cx, cy} else WBOT.ini = {cc, p[1], p[2]} end
		WBOT_IrFim()
		return false
	end
	if vivo and not hpOk and not (atacado and optAtac) then pcall(WBOT_AlvoSet, 0) end
	-- v1.55: ponto de passagem (ou voltando pela rota): ja troca para o proximo a WBOT_ROTA_ANTES, sem parar nele
	local guarda = 0
	-- v1.164: raio 0 = o gerador nao achou distancia segura (quina): so troca chegando nele. Antes trocava a 3 e
	-- cortava a quina (Happiness Hall 368,188 -> 370,190 -> 402,192: "Failed to auto-path" sem fim)
	local function raio(q)
		if (q[4] or 0) <= 0 then return WBOT_ROTA_QUINA end
		return math.max(WBOT_ROTA_PASSA, q[4])
	end
	while (tp == 0 or tp == 3 or (R.ate and tp ~= 2)) and d <= raio(p) and R.exato ~= true and guarda < 6 do
		guarda = guarda + 1
		if R.exato == "feito" and R.falhas then R.falhas[R.i] = nil end
		local prox
		if R.ate then prox = R.i + ((R.ate > R.i) and 1 or -1) else prox = R.i + R.passo end
		if L and not R.ate and prox > L then break end   -- v1.97: membro nao passa do lider
		if prox > n or prox < 1 then
			if R.ate or acoes then break end    -- v1.93: rota com acoes nao volta (transporte, portas)
			R.passo = -R.passo
			R.voltas = R.voltas + 1
			prox = R.i + R.passo
		end
		R.i = math.max(1, math.min(n, prox))
		if R.ate and R.i == R.ate then R.ate = nil end
		p = rota[R.i]
		tp = tipo(p, R.i)
		dx, dy = (cx or 0) - p[1], (cy or 0) - p[2]
		d = math.sqrt(dx * dx + dy * dy)
		R.chegou = nil
	end
	-- v2.40: teste de passagem do portao (acao "clicar"): o personagem saiu do ponto de proposito; a rota nao o puxa de
	-- volta, a acao decide (passou = segue; nao passou = ela mesma volta ao ponto)
	-- v2.41: tambem com a acao em andamento no ponto (parado abrindo): a rota nao manda andar de novo (o log do Prison
	-- Gate tinha "Stuck, path again" / "Walking (retry)" no meio da abertura, que cancelava a barra)
	if tp == 2 and R.acao and R.acao.i == R.i and (R.acao.teste or R.acao.parado) and acoes and acoes[p[6]] and acoes[p[6]].tipo == "clicar" then
		local acT = acoes and acoes[p[6]]
		if acT and WBOT_RotaAcao(agora, R, p, acT, cc, vivo) then
			R.alvo = agora
			if R.acao and not R.acao.parado and not R.acao.teste then return false end   -- apanhando: a caca luta
			return true
		end
		R.feito[R.i] = true
		R.acao = nil
		R.i = math.min(n, R.i + 1)
		R.chegou, R.exato = nil, nil
		WBOT_IrFim()
		return true
	end
	-- v1.55: travou indo a um ponto (o atalho antes de chegar cortou uma quina): volta ao ponto anterior e chega
	-- nele exatamente antes de seguir
	-- v1.164: o mesmo trecho falhou de novo mesmo depois de chegar exato: depois de WBOT_ROTA_FALHAS, pula o ponto
	if not rota.direto and d > WBOT_ROTA_QUINA and WBOT.anda and WBOT.anda.n and WBOT.anda.n >= 1 and R.exato == "feito" then
		R.falhas = R.falhas or {}
		R.falhas[R.i] = (R.falhas[R.i] or 0) + 1
		WBOT_IrFim()
		if R.falhas[R.i] >= WBOT_ROTA_FALHAS then
			local de = R.i
			local prox = R.i + (R.ate and ((R.ate > R.i) and 1 or -1) or R.passo)
			if prox >= 1 and prox <= n then
				R.i = prox
				if R.ate and R.i == R.ate then R.ate = nil end
				if WBOT_Log then pcall(WBOT_Log, "ROUTE stuck " .. de .. "->" .. prox) end
			end
			R.falhas[de], R.exato = nil, nil
		else
			R.exato = nil
		end
		p = rota[R.i]
		tp = tipo(p, R.i)
		dx, dy = (cx or 0) - p[1], (cy or 0) - p[2]
		d = math.sqrt(dx * dx + dy * dy)
	end
	if not rota.direto and d > WBOT_ROTA_CHEGOU and WBOT.anda and WBOT.anda.n and WBOT.anda.n >= 1 and not R.exato then
		local ant = R.i - (R.ate and ((R.ate > R.i) and 1 or -1) or R.passo)
		if ant >= 1 and ant <= n then
			R.i, R.exato = ant, true
			WBOT_IrFim()
			p = rota[R.i]
			tp = tipo(p, R.i)
			dx, dy = (cx or 0) - p[1], (cy or 0) - p[2]
			d = math.sqrt(dx * dx + dy * dy)
		end
	end
	local lim = math.max(WBOT_ROTA_PASSA, math.min(WBOT_ROTA_CHEGOU, p[4] or WBOT_ROTA_CHEGOU))   -- ponto de caca
	if tp == 0 or tp == 3 or (R.ate and tp ~= 2) then lim = raio(p) end
	if tp == 2 then lim = WBOT_ROTA_ACAO_CHEGOU end
	if R.exato == true then lim = math.min(lim, WBOT_ROTA_QUINA) end   -- v1.164: exato = chega nele mesmo
	if d <= lim and R.exato == true then R.exato = "feito" elseif d <= lim then R.exato = nil end
	-- v1.137: ponto de boss: so vai sem ninguem do time apanhando; "carregado" espera no ponto anterior
	if tp == 2 and acoes[p[6]] and acoes[p[6]].tipo == "boss" and not R.ate then
		local quem = WBOT_TimeApanhando(agora)
		if quem and d > lim then
			WBOT.ini = {cc, cx, cy}
			WBOT_IrFim()
			WBOT_Estado("Boss: " .. quem .. " is under attack, helping first")
			return false
		end
		if WBOT_BossPapel() == "carregado" and table.getn(WBOT_SyncTime() or {}) > 0 then
			local ac = acoes[p[6]]
			local acabou = WBOT_TimePassou(agora, cena, R.i)
			if not acabou and WBOT_CAVE_SECOES and WBOT_CAVE_SECOES[cena] and WBOT.qCaveFalta and WBOT.qCaveFalta[cena] then
				acabou = not WBOT_RotaPendente(cena, {ac.nome})
			end
			if acabou then
				R.feito[R.i] = true
				tp = 0
			else
				WBOT.ini = {cc, cx, cy}
				WBOT_IrFim()
				WBOT.semCaca = true
				WBOT_Estado("Boss " .. (ac.nome or "") .. ": carried, waiting the team")
				return false
			end
		end
	end
	if d > lim and rota.direto then
		local r = WBOT_RotaDiretaIr(agora, R, cena, p, acoes)
		if r == "andando" then
			WBOT.proxTick = agora + WBOT_ROTA_TICK
			R.chegou = nil
			return true
		elseif r == "pular" then
			R.feito[R.i] = true
			R.pulou = R.pulou or {}
			R.pulou[R.i] = true   -- v2.240: nao chegou la: nao conta como feito no proximo Start
			R.i = math.min(n, R.i + 1)
			R.chegou = nil
			return true
		end
	elseif d > lim then
		-- v1.55: anda direto (sem a fila de acoes, que esperava 0,2 s a cada pedido) e confere a posicao a cada 0,1 s
		local st = WBOT_Ir(agora, "rota:" .. cena .. ":" .. R.i, function()
			WBOT_Andar("rota", cena, p[1], p[2])
		end)
		WBOT.proxTick = agora + WBOT_ROTA_TICK
		R.chegou = nil
		if R.ate then
			WBOT_Estado(string.format("Cave path back to %d: %d/%d (%d) - %s", R.ate, R.i, n, math.floor(d), st))
		else
			WBOT_Estado(string.format("Cave path %d/%d (%d) - %s", R.i, n, math.floor(d), st))
		end
		return true
	end
	-- no ponto: procura alvo (o TAB da caca) por WBOT_ROTA_ESPERA s; sem nada, vai ao proximo. Ponto de passagem
	-- (caca 0): segue direto
	if R.chegou == nil then R.chegou = agora end
	WBOT.ini = {cc, p[1], p[2]}
	if R.esperouCaca and R.esperouCaca ~= R.i then R.esperouCaca = nil end
	-- v2.61: speed run: no ponto de caca antes do boss, todos esperam o time chegar antes de atacar
	if speed and tp == 1 and sMembros and not R.ate and not R.esperouCaca then
		if WBOT_SyncEspera(agora, R, sMembros, cena, p) then
			R.chegou = agora
			WBOT.semCaca = true
			if vivo and not atacado then pcall(WBOT_AlvoSet, 0) end
			return false
		end
		R.esperouCaca = R.i
	end
	-- v1.93: ponto de acao (falar com o chefe / transporte)
	if tp == 2 then
		local ac = acoes[p[6]]
		-- v1.97: lider espera o time antes do transporte
		if papel == "lider" and not speed and not R.acao and WBOT_SyncEspera(agora, R, sMembros, cena, p) then   -- v1.181: toda acao
			return false
		end
		if WBOT_RotaAcao(agora, R, p, ac, cc, vivo) then
			if ac.tipo == "transporte" then R.teleportou = R.i end
			R.alvo = agora
			if R.acao and R.acao.parado then return true end   -- v2.38: abrindo o portao: parado, sem TAB nem ataque
			return false
		end
		R.feito[R.i] = true
		R.acao, R.teleportou = nil, nil
		tp = 0
	end
	-- v1.96: objeto de quest no chao perto deste ponto de caca (clique simulado + Pick up all)
	if tp == 1 and not R.ate then
		local rc = WBOT_RotaColeta(agora, cena, R, p, cc, cx, cy)
		if rc ~= nil then
			R.alvo = agora
			return rc
		end
	end
	if tp ~= 0 and tp ~= 3 and not hpOk and not R.ate then
		R.alvo = agora                      -- v1.49: espera o HP voltar antes de atacar o grupo
		WBOT_Estado("Cave: waiting HP to attack")
		WBOT_DescSentar(agora)   -- v2.239
		return false
	end
	if rota.kill and tp == 1 then   -- v2.218
		local rk = WBOT_KillPonto(agora, R, rota, cena, p, sMembros, papel == "lider")
		if rk ~= nil then return rk end
		R.feito[R.i] = papel == "lider" or nil
	end
	if tp == 0 or tp == 3 or R.ate or agora - math.max(R.chegou, R.alvo) >= WBOT_ROTA_ESPERA then
		-- v1.97: membro no ponto do lider espera ele seguir; lider espera o time chegar antes de sair do ponto de caca
		if L and not R.ate and R.i >= L then
			WBOT_Estado("Sync: following leader (" .. R.i .. ")")
			return false
		end
		if papel == "lider" and not speed and tp == 1 and not R.ate and WBOT_SyncEspera(agora, R, sMembros, cena, p) then
			return false
		end
		WBOT_IrFim()
		R.chegou = nil
		local prox = R.i + R.passo
		if R.ate then                       -- voltando ao ponto de antes: anda na direcao dele
			R.i = R.i + ((R.ate > R.i) and 1 or -1)
			return true
		end
		if prox > n or prox < 1 then        -- fim da rota: volta pelo mesmo caminho (os mobs nao renascem)
			local run = WBOT.caveRun and WBOT.caveRun.cena == cena   -- v1.149
			if acoes or run then            -- v1.93: rota com acoes (transporte, portas): fica cacando no fim
				-- v1.95: WBOT_ROTA_FIM s no fim sem nada para matar: a cave terminou (a quest fica de lado e o bot sai)
				R.fimDesde = R.fimDesde or agora
				if agora - R.fimDesde >= (run and WBOT_CAVERUN_FIM or WBOT_ROTA_FIM) then
					WBOT.caveFim = WBOT.caveFim or {}
					WBOT.caveFim[cena] = agora + WBOT_Q_DEPOIS
					WBOT_RotaMemFim(cena)
					WBOT.qRota = nil              -- na volta a cave, a rota recomeca do ponto mais perto
				end
				R.chegou = agora
				return false
			end
			R.passo = -R.passo
			R.voltas = R.voltas + 1
			prox = R.i + R.passo
		end
		R.i = math.max(1, math.min(n, prox))
		return true
	end
	return false
end

-- v1.139: dentro de uma cave com rota DESENHADA (tem WBOT_CAVE_ACAO: Laurel Wonderland, Snake Cave), o bot cumpre a
-- rota ate o fim, sem a analise da quest decidir sair (o link do alvo pode vir com o mapa de fora e o bot ia para a
-- saida). Vale no modo Quest e no Start normal. A rota terminada (WBOT.caveFim) devolve o controle a quest.
-- true = andando (o tick para); false = caca ali (WBOT.ini = ponto); nil = nao e o caso
-- v2.0: so a pergunta (sem efeito): estou numa cave com rota desenhada ainda nao terminada?
function WBOT_RotaCaveForcadaAtiva(agora)
	local cc = WBOT_Posicao()
	if cc == nil or WBOT_CAVE_ROTA == nil or WBOT_CAVE_ROTA[cc] == nil or WBOT_CAVE_ACAO == nil or WBOT_CAVE_ACAO[cc] == nil then
		return nil
	end
	if WBOT.caveFim and (WBOT.caveFim[cc] or 0) > agora then return nil end
	return cc
end

function WBOT_RotaCaveForcada(agora)
	local cc = WBOT_RotaCaveForcadaAtiva(agora)
	if cc == nil then return nil end
	WBOT.qCave, WBOT.qSair, WBOT.qSairN = nil, nil, 0
	if WBOT.qRotaForcadaLog ~= cc and WBOT_Log then
		WBOT.qRotaForcadaLog = cc
		pcall(WBOT_Log, "CAVE route " .. cc .. ": following the drawn route")
	end
	return WBOT_QRotaCave(agora, cc, {nomes = {}})
end

-- v1.45: cave do alvo -> {cena, id do link, tipo do NPC de entrada, nome, mapa, x, y} ou nil. WBOT_CAVES (fim do
-- arquivo, ferramentas/evtool/wbot_caves.py, dados do OFICIAL): o mapid do link ja e a cena da cave, ou o link aponta
-- (ate 3 de distancia) para o NPC de entrada de uma cave e o alvo nao e esse proprio NPC
function WBOT_QCaveDe(o)
	if WBOT_CAVES == nil or o == nil then return nil end
	local function monta(cena, e) return {cena, e[1], e[2], e[3], e[4], e[5], e[6]} end
	local lista = WBOT_CAVES[o[1]]
	if lista and lista[1] then return monta(o[1], lista[1]) end
	for cena, l in pairs(WBOT_CAVES) do
		for _, e in ipairs(l) do
			if (o[1] == 0 or o[1] == e[4]) and math.abs(e[5] - o[2]) <= 3 and math.abs(e[6] - o[3]) <= 3 and e[3] ~= o[4] then
				return monta(cena, e)
			end
		end
	end
	return nil
end

-- v1.46: dentro de uma cave e o destino e fora dela (entregar, outro alvo, pegar de novo): anda ate o NPC de saida
-- mais perto (WBOT_CAVES_SAIDA, do oficial) e o WBOT_QEvento clica no link "RequestLeaveEctype...?id=<cave>" do
-- dialogo. true = cuidando da saida (o tick para aqui)
-- v1.54: o ponto (mapa m, x, y) e dentro da cave cc? O link de um alvo dentro da cave pode vir com outro numero de
-- mapa (ex.: a zona 38 da Bamboo Valley, nao a cena 19), entao vale tambem a posicao: dentro do contorno da rota da
-- cave (+30) e fora do mapa da entrada da cave
function WBOT_QDentroDaCave(cc, m, x, y, nome)
	-- v1.138: o alvo e um mob/boss desta cave (WBOT_CAVE_SECOES / WBOT_CAVE_ACAO) = dentro, qualquer que seja o mapa
	-- do link (Laurel Wonderland: o link do boss vinha com o mapa de fora e o bot ia para a saida)
	if nome and nome ~= "" and cc then
		for _, l in pairs((WBOT_CAVE_SECOES and WBOT_CAVE_SECOES[cc]) or {}) do
			for _, n in ipairs(l) do
				if WBOT_RotaNomeBate(n, nome) then return true end
			end
		end
		for _, ac in ipairs((WBOT_CAVE_ACAO and WBOT_CAVE_ACAO[cc]) or {}) do
			if WBOT_RotaNomeBate(ac.nome, nome) or WBOT_RotaNomeBate(ac.chefe_nome, nome) then return true end
		end
	end
	local rota = WBOT_CAVE_ROTA and cc and WBOT_CAVE_ROTA[cc]
	if rota == nil or x == nil or y == nil then return m ~= nil and m == cc end
	if m == cc then return true end
	local ent = WBOT_CAVES and WBOT_CAVES[cc] and WBOT_CAVES[cc][1]
	if ent and m == ent[4] then return false end
	local x0, x1, y0, y1 = 99999, -99999, 99999, -99999
	for _, p in ipairs(rota) do
		if p[1] < x0 then x0 = p[1] end
		if p[1] > x1 then x1 = p[1] end
		if p[2] < y0 then y0 = p[2] end
		if p[2] > y1 then y1 = p[2] end
	end
	return x >= x0 - 30 and x <= x1 + 30 and y >= y0 - 30 and y <= y1 + 30
end

-- v1.95: dentro de uma cave com NPC de saida conhecido: sai (destino = o NPC de entrada, fora). true = saindo
WBOT_SAIDA_PERTO = 15

WBOT_PORTAO_ATRASO = 4
WBOT_PORTAO_PERTO = 20
WBOT_PORTAO_MAX = 120

-- v2.67: true = segura a rota (esperando o time / o lider sair na frente)
WBOT_PORTAO_COMPRA = 420
function WBOT_RotaPortao(agora, R, cena, cc, cx, cy)
	if not WBOT_EsperaTimeLigado() or uiTeamGetMemberInfo == nil then R.portao = nil; return false end
	R.portaoDesde = R.portaoDesde or agora
	R.portaoIni = R.portaoIni or agora
	-- v3.13: quem segue ainda esta comprando pocao: o limite de espera nao corre (ate WBOT_PORTAO_COMPRA)
	if not R.portaoPerto and agora - R.portaoIni < WBOT_PORTAO_COMPRA and WBOT_SfComprando(agora) then R.portaoDesde = agora end
	if agora - R.portaoDesde > WBOT_PORTAO_MAX then R.portao = nil; return false end
	local lider, falta = nil, nil
	for k = 1, 4 do
		local ok, _, _, capitao, _, _, _, nome = pcall(uiTeamGetMemberInfo, k)
		if ok and nome ~= nil and tostring(nome) ~= "" then
			nome = tostring(nome)
			local idl, pos = WBOT_FollowLerLuta(agora, nome)
			if idl ~= nil and pos and not WBOT_MembroFora(agora, nome) then   -- so quem tem o WBOT carregado
				local dentro = pos[1] == cena
				if dentro and R.portaoPerto then
					local dx, dy = pos[2] - cx, pos[3] - cy
					dentro = math.sqrt(dx * dx + dy * dy) <= WBOT_PORTAO_PERTO
				end
				if not dentro and falta == nil then falta = nome end
				if capitao == true or capitao == 1 then lider = {nome = nome, pos = pos} end
			end
		end
	end
	local function segura(txt)
		WBOT_IrFim()
		WBOT.ini = {cc, cx, cy}
		WBOT.semCaca = true
		WBOT_Estado(txt)
		return true
	end
	if falta then
		if R.portaoLog ~= falta and WBOT_Log then
			R.portaoLog = falta
			pcall(WBOT_Log, "ROUTE team gate: waiting " .. falta .. (R.portaoPerto and " (after teleport)" or " (enter the cave)"))
		end
		return segura("Team: waiting " .. falta .. (R.portaoPerto and " (teleport)" or " (cave)"))
	end
	if lider == nil then R.portao = nil; return false end   -- eu sou o lider (sem capitao entre os outros): vou na frente
	-- membro: espera o lider sair e mais WBOT_PORTAO_ATRASO s
	if R.portaoLider == nil then R.portaoLider = {lider.pos[2], lider.pos[3]} end
	if R.portaoSaiu == nil then
		local dx, dy = lider.pos[2] - R.portaoLider[1], lider.pos[3] - R.portaoLider[2]
		if lider.pos[1] ~= cena or math.sqrt(dx * dx + dy * dy) >= 3 then R.portaoSaiu = agora end
	end
	if R.portaoSaiu == nil or agora < R.portaoSaiu + WBOT_PORTAO_ATRASO then
		return segura("Team: " .. lider.nome .. " goes first")
	end
	R.portao = nil
	return false
end

function WBOT_RotaObjsTem(tipo, id)
	for _, o in ipairs(WBOT_RotaObjs(tipo)) do if o == id then return true end end
	return false
end

function WBOT_QSairCaveFim(agora)
	local cc = WBOT_Posicao()
	local ent = cc and WBOT_CAVES and WBOT_CAVES[cc] and WBOT_CAVES[cc][1]
	if ent == nil or WBOT_CAVES_SAIDA == nil or WBOT_CAVES_SAIDA[cc] == nil then return false end
	if WBOT_QSairCave(agora, ent[4], ent[5], ent[6]) then
		WBOT_Estado("Leaving cave")
		return true
	end
	return false
end

WBOT_SAIDA_CRIADA = {[2] = {[178] = true}}   -- v2.213: Soul in Durance (criado no OnDead do Soul of Snake Demon)
function WBOT_QSairCave(agora, mapaDestino, dx, dy, nome)
	local cc, cx, cy = WBOT_Posicao()
	local lista = WBOT_CAVES_SAIDA and cc and WBOT_CAVES_SAIDA[cc]
	if lista == nil or mapaDestino == cc or (dx and WBOT_QDentroDaCave(cc, mapaDestino, dx, dy, nome)) then
		WBOT.qSair, WBOT.qSairN, WBOT.qSairE = nil, 0, nil
		return false
	end
	local melhor, md = nil, nil
	for _, e in ipairs(lista) do
		local d = math.abs(e[3] - (cx or 0)) + math.abs(e[4] - (cy or 0))
		-- v2.213: NPC de saida que so nasce com a morte do ultimo boss: so conta visto ou aqui perto (do centro da
		-- Snake Cave ele parecia o mais perto e o bot ia para um NPC que nao existia)
		local criado = WBOT_SAIDA_CRIADA[cc] and WBOT_SAIDA_CRIADA[cc][e[1]]
		if criado and d > 40 and table.getn(WBOT_RotaObjs(e[1])) == 0 then d = nil end
		if not WBOT_SaidaServe(cc, e[1], e[3], e[4]) then d = nil end   -- v2.242
		if d and (md == nil or d < md) then melhor, md = e, d end
	end
	if melhor == nil then return false end
	local sd = {cc, melhor[3], melhor[4], melhor[2], melhor[1]}
	if WBOT.qSair ~= cc and WBOT_Log then   -- v1.138: por que saiu
		pcall(WBOT_Log, string.format("LEAVE cave %s: destination map %s %s,%s %s (quest %s)", tostring(cc), tostring(mapaDestino),
			tostring(dx), tostring(dy), tostring(nome), tostring(WBOT.qAtual)))
	end
	WBOT.qSair = cc
	local d = WBOT_QDist(sd)
	-- v2.264: a menos de 15, mas do outro lado da parede (Captured Child da Rattan Cave, atras da torre do ultimo boss)
	if d > WBOT_SAIDA_PERTO or (d > 2 and WBOT_AstarParede(cc, cx, cy, sd[2], sd[3])) then   -- v2.51: perto (15) o WBOT_NpcAbrirDialogo anda ate em cima e abre
		local id = WBOT_AlvoInfo()
		if id and id ~= 0 then WBOT_Fila(function() WBOT_AlvoSet(0) end) end
		-- v2.213: cave com mapa de bloqueio: vai pelo A* (a reta batia na pedra)
		if WBOT_AstarIr(agora, "sair", cc, sd[2], sd[3]) == "sem" then WBOT_QIr(agora, sd) end
		WBOT_Estado(string.format("Leaving cave: going to %s (%d)", sd[4] ~= "" and sd[4] or "exit", math.floor(d)))
	else
		-- v1.98: o NPC de saida pode ter sido criado por script (Soul in Durance 178 na Snake Cave, sem nome em cima e
		-- fora da lista de NPCs da area): em rodizio, pacote de interacao pelo id (WBOTI, = clique no NPC), clique
		-- simulado em cima dele (WBOTC) e a funcao de falar
		-- v2.44 (print do usuario no 003: "bot nao abre dialogo com npc de saida, mesma situacao do npc de entrada"; log:
		-- parado a 2 do Skull Herald 4334 clicando dali, sem chegar em cima): o mesmo rodizio da entrada
		-- (WBOT_NpcAbrirDialogo: interacao pelo tipo / anda ate EM CIMA do NPC e clique direito / pacote WBOTI). Com o
		-- dialogo aberto o WBOT_QEvento clica no RequestLeaveEctype; se em 3 s nao clicou, o link pelo tratador do dialogo.
		local E = WBOT.qSairE
		if E == nil or E.cena ~= cc then E = {cena = cc, n = 0, prox = 0}; WBOT.qSairE = E end
		local dlg = uiGetglobal("layWorld.frmDialogerEx")
		-- v2.279: dialogo velho (de outro NPC) aberto: o link de sair nunca valia e o bot nem chegava ao NPC de saida
		if E.fechou == nil or (E.cliques or 0) >= 2 then
			E.fechou, E.cliques, E.abertoDesde = true, 0, nil
			if dlg and dlg:getVisible() then WBOT_QEsconde("layWorld.frmDialogerEx") end
		end
		local aberto = dlg and dlg:getVisible()
		if aberto then
			E.abertoDesde = E.abertoDesde or agora
			if agora - E.abertoDesde >= 3 and agora >= (E.link or 0) then
				E.link = agora + 2
				E.cliques = (E.cliques or 0) + 1
				local ed = SAPI.GetChild(dlg, "edtdialogerTest")
				local l = "RequestLeaveEctype?id=" .. cc
				if ed and layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink then
					pcall(layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink, ed, 0, l)
					if WBOT_Log then pcall(WBOT_Log, "CAVE exit " .. cc .. ": click " .. l) end
				end
			end
		else
			E.abertoDesde = nil
			WBOT_NpcAbrirDialogo(agora, E, "exit " .. cc, cc, sd[2], sd[3], sd[4], sd[5])
		end
		WBOT.qSairN = E.n
		if (WBOT.qSairN or 0) > 9 then
			WBOT_Estado("Click " .. (sd[4] ~= "" and sd[4] or "the exit NPC") .. " to leave the cave")
		else
			WBOT_Estado("Leaving cave (" .. (sd[4] ~= "" and sd[4] or "exit") .. ")")
		end
	end
	return true
end

-- v1.62: entre as quests marcadas que ja podem ser entregues, a do NPC de entrega mais perto (mesmo mapa antes de
-- outro mapa; sem NPC conhecido por ultimo). A que ja esta sendo entregue (WBOT.qEntregando) continua ate entregar,
-- para nao trocar de alvo no caminho. Devolve id, nome (ou nil).
-- v1.99: a entrega e com um NPC que fica DENTRO de uma cave (WBOT_CAVE_NPCS; no texto/npc.dat o lugar e o da
-- entrada da cave, ex.: Polluted Mushroom 177 da Snake Cave, quests 111/113)? -> cena, {tipo, nome, x, y}
function WBOT_QEntregaCave(e)
	if e == nil or WBOT_CAVE_NPCS == nil then return nil end
	for cena, l in pairs(WBOT_CAVE_NPCS) do
		for _, n in ipairs(l) do
			if n[2] == e[4] or (e[5] ~= nil and e[5] == n[1]) then
				local cv = WBOT_QCaveDe(e)
				if e[1] == cena or (cv and cv[1] == cena) then return cena, n end
			end
		end
	end
	return nil
end

-- v1.93: nomes que as quests marcadas ainda pedem DENTRO de cada cave com rota: WBOT.qCaveFalta[cena] = {nomes}
-- (alvo cujo link aponta para o NPC de entrada da cave ou cai dentro dela). Usado para pular secao da rota da cave
-- sem nada a fazer (WBOT_RotaPendente).
function WBOT_QCaveFaltaCalc()
	local r, col = {}, {}
	for _, v in ipairs(WBOT_QLista()) do
		if WBOT.qSel and WBOT.qSel[v[1]] then
			local a = WBOT_QAnalisar(v[1])
			for _, o in ipairs(a.obj or {}) do
				local cv = WBOT_QCaveDe(o)
				local cena = cv and cv[1]
				if cena == nil and WBOT_CAVE_ROTA then
					for c, _ in pairs(WBOT_CAVE_ROTA) do
						if WBOT_QDentroDaCave(c, o[1], o[2], o[3]) then cena = c end
					end
				end
				if cena and o[4] and o[4] ~= "" then
					r[cena] = r[cena] or {}
					table.insert(r[cena], WBOT_QLimpa(o[4]))
					-- v1.96: objeto no chao que da esse item (WBOT_QCOLETA) nessa cave
					local tab = WBOT_QCOLETA and WBOT_QCOLETA[v[1]]
					local e = WBOT_QColetaDe(v[1], o)
					if e == nil and tab and table.getn(tab) == 1 then e = tab[1] end
					if e and e[3] == cena then
						col[cena] = col[cena] or {}
						table.insert(col[cena], e)
					end
				end
			end
		end
	end
	WBOT.qCaveFalta = r
	WBOT.qCaveColeta = col
end
