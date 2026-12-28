-- WBOT modulo 23_quest_extras: Quests especiais: duelo, coleta no chao, falar com NPC, usar item.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- ===== v1.116: quests de duelo (WBOT_QDUELO, do npc.lua oficial; ferramentas/evtool/wbot_duelo.py). O NPC e amigo
-- ate o link "NpcDialog:duel" do dialogo: anda ate ele, fala, clica o link (o servidor da o item ou comeca o duelo) e
-- luta com ele (seleciona pelo id do objeto; WBOT.atacadoAte segura os filtros de nome) ate a quest completar ou o
-- duelo acabar. Ex.: 559 The Test of Green Scarp (Nanmu Guard 3104, Jade Nanmu Leaf 6264).
WBOT_DUELO_LUTA = 90         -- s lutando antes de falar de novo
WBOT_DUELO_FALAR = 3         -- s entre aberturas do dialogo

function WBOT_QDuelo(agora, q)
	local lst = WBOT_QDUELO and WBOT_QDUELO[q]
	if lst == nil or uiTaskCanFinishTask(q) == true then return nil end
	local du = WBOT.qDuelo
	if du == nil or du.q ~= q then
		du = {q = q, fase = "ir", prox = 0, n = 0}
		WBOT.qDuelo = du
	end
	local c, x, y = WBOT_Posicao()
	-- o NPC mais perto da lista
	local e, md = nil, nil
	for _, v in ipairs(lst) do
		local d = (c == v[3] and x) and math.sqrt((x - v[4]) * (x - v[4]) + (y - v[5]) * (y - v[5])) or 99999
		if md == nil or d < md then e, md = v, d end
	end
	if du.fase == "luta" then
		if agora - du.desde > WBOT_DUELO_LUTA then
			du.fase, du.prox = "ir", agora
			return true
		end
		local tid, _, _, _, _, _, _, _, thp = WBOT_AlvoInfo()
		local vivo = tid ~= nil and tid ~= 0 and thp ~= nil and thp > 0
		if not vivo or not du.oid or tid ~= du.oid then
			local ids = WBOT_RotaObjs(e[1])
			if ids[1] then
				du.oid = ids[1]
				pcall(WBOT_AlvoSet, ids[1])
			end
		end
		WBOT.ini = {c, x, y}
		if du.oid then WBOT_AlvoPedir(agora, "quest:duelo", WBOT_PRIO_ACAO, du.oid, 1.5, "duelo") end   -- v2.0
		WBOT_Estado("Duel: " .. e[2])
		return false                    -- a caca normal ataca
	end
	-- ir ate o NPC e falar
	local loc = {e[3], e[4], e[5], e[2], e[1]}
	if md > WBOT_Q_PERTO_NPC then
		WBOT_QIr(agora, loc)
		WBOT_Estado(string.format("Going to %s for the duel (%d)", e[2], math.floor(md)))
		return true
	end
	WBOT_IrFim()
	if WBOT_Montado() then WBOT.desmontarN = 0; WBOT_Desmontar(agora) end
	if agora >= du.prox then
		du.prox = agora + WBOT_DUELO_FALAR
		du.esperaDialogo = true
		WBOT.qProxFalar = 0
		WBOT_QFalar(agora, e[2], e[1])
	end
	WBOT_Estado("Talking to " .. e[2] .. " (duel)")
	return true
end

-- dialogo (WBOT_QEvento): clica o link do duelo
function WBOT_QDueloDialogo(texto)
	local du = WBOT.qDuelo
	if du == nil or not du.esperaDialogo then return false end
	local _, _, l = string.find(texto, 'hlink="String:(NpcDialog:duel[^"]*)"')
	if l == nil then return false end
	du.esperaDialogo = nil
	WBOT_Fila(function() uiPost(l) end, WBOT_ESPERA_DIALOGO)
	du.fase, du.desde, du.oid = "luta", WBOT_Agora(), nil
	WBOT.qEsconder = WBOT_Agora() + 0.3
	WBOT_Estado("Duel started")
	if WBOT_Log then pcall(WBOT_Log, "DUEL " .. du.q .. " " .. l) end
	return true
end

-- pega de novo a quest de reputacao recem-entregue; true = cuidou do tick
-- v1.77: clique esquerdo de verdade na posicao x,y da UI: o wbot_client.py (janela do WBOT.bat) le "x,y" (copiado pelo
-- uiSendTestEvent("WBOTE..") para diag+0x10) e clica quando o contador K sobe (uiSendTestEvent("WBOTK"))
function WBOT_ClicarUI(x, y)
	WBOT.cliqueT = WBOT_Agora()   -- v2.277: o nome do personagem (41_follow) nao apaga a posicao do clique
	uiSendTestEvent("WBOTE" .. math.floor(x) .. "," .. math.floor(y))
	uiSendTestEvent("WBOTK")
	if WBOT_Log then pcall(WBOT_Log, "CLICK " .. math.floor(x) .. "," .. math.floor(y)) end
end

-- NPC da cave que ainda falta para a quest q (o mais perto, se estiver na cave) ou nil
-- v1.86: item da quest para usar num lugar (WBOT_QUSAR, fim do arquivo) que esta na bolsa; nil se nao ha
WBOT_Q_USO_ESPERA = 4        -- s entre usos (o uso pode ter barra de progresso)
-- v1.87: acha o item (tipo) em TODAS as bolsas, inclusive a de quest (o uiGetBagItemInfoByTableIndex so olha a bolsa
-- comum: o Fireworks da 1722 fica na aba Quest). Mesmo jeito da janela de itens (frm_item_ex.lua). Devolve 1, oid ou nil
function WBOT_AcharItem(tipo)
	if uiItemGetItemBagCount == nil or uiItemGetItemInfoByCoord == nil then
		local n, oid = uiGetBagItemInfoByTableIndex(tipo)
		if n and n > 0 then return n, oid end
		return nil
	end
	local nb = uiItemGetItemBagCount() or 0
	for bag = 0, nb - 1 do
		local linhas, colunas = uiItemGetItemBagInfoByIndex(bag)
		for l = 0, (linhas or 0) - 1 do
			for c = 0, (colunas or 0) - 1 do
				local oid, t = uiItemGetItemInfoByCoord(bag, l, c)
				if oid and t == tipo then return 1, oid end
			end
		end
	end
	return nil
end

function WBOT_QUsoPendente(q)
	for _, e in ipairs((WBOT_QUSAR and WBOT_QUSAR[q]) or {}) do
		local n, oid = WBOT_AcharItem(e[1])
		if n and n > 0 and oid then
			return {item = e[1], nome = (e[2] ~= "" and e[2]) or "quest item", cena = e[3], x = e[4], y = e[5], raio = e[6]}
		end
	end
	return nil
end

function WBOT_QFalaPendente(q)
	local cc, cx, cy = WBOT_Posicao()
	local melhor, md = nil, nil
	-- v1.85: fora de cave (WBOT_QFALAR, de todas as IAs do servidor oficial; ex.: 1721 Hide and Seek, as criancas)
	for _, f in ipairs((WBOT_QFALAR and WBOT_QFALAR[q]) or {}) do
		if WBOT_QItemFalta(q, f[1], f[2]) then
			local dd = 100000
			if cc == f[5] and cx then dd = math.abs(f[6] - cx) + math.abs(f[7] - cy) end
			if md == nil or dd < md then
				melhor, md = {cena = f[5], item = f[1], itemNome = f[2], tipo = f[3], npcNome = f[4], x = f[6], y = f[7],
					fora = true}, dd
			end
		end
	end
	if melhor then return melhor end
	if WBOT_CAVE_FALAR == nil then return nil end
	for cena, l in pairs(WBOT_CAVE_FALAR) do
		for _, f in ipairs(l) do
			if f[1] == q and WBOT_QItemFalta(q, f[2], f[3]) then
				local dd = 0
				if cc == cena and cx then dd = math.abs(f[6] - cx) + math.abs(f[7] - cy) end
				if md == nil or dd < md then
					melhor, md = {cena = cena, item = f[2], itemNome = f[3], tipo = f[4], npcNome = f[5], x = f[6], y = f[7]}, dd
				end
			end
		end
	end
	return melhor
end

-- dentro da cave: anda pela rota ate o ponto mais perto do NPC, de la em linha reta ate ele, e fala. true = cuidando
function WBOT_QFalaNaCave(agora, cena)
	local f = WBOT.qFala
	local cc, cx, cy = WBOT_Posicao()
	if cx == nil then return true end
	local dn = math.sqrt((cx - f.x) * (cx - f.x) + (cy - f.y) * (cy - f.y))
	if dn <= WBOT_Q_PERTO_NPC then
		WBOT_IrFim()
		WBOT.qFalaReto = nil
		WBOT_QFalar(agora, f.npcNome, f.tipo)
		WBOT.qEsconder = agora + 1.5
		WBOT_Estado("Talking to " .. f.npcNome .. " (" .. f.itemNome .. ")")
		return true
	end
	-- apanhando no caminho (secao CAVE): luta antes
	if agora < (WBOT.atacadoAte or 0) and WBOT_FbRevida(agora, true) then
		WBOT.ini = {cc, cx, cy}
		WBOT_IrFim()
		return false
	end
	local rota = WBOT_CAVE_ROTA and WBOT_CAVE_ROTA[cena]
	local function reto()
		local st = WBOT_Ir(agora, "fala:" .. f.tipo, function()
			WBOT_Andar("quest:falar", cena, f.x, f.y)
		end)
		WBOT.proxTick = agora + WBOT_ROTA_TICK
		WBOT_Estado(string.format("Going to %s (%d) - %s", f.npcNome, math.floor(dn), st))
		return true
	end
	if rota == nil then return reto() end
	local R = WBOT.qRota
	if R == nil or R.cena ~= cena then
		local melhor, md = 1, nil
		for i, p in ipairs(rota) do
			local dd = math.abs(p[1] - cx) + math.abs(p[2] - cy)
			if md == nil or dd < md then melhor, md = i, dd end
		end
		R = {cena = cena, i = melhor, passo = 1, alvo = agora, voltas = 0}
		WBOT.qRota = R
	end
	R.ate = nil
	local alvo, md = 1, nil
	for i, p in ipairs(rota) do
		local dd = math.abs(p[1] - f.x) + math.abs(p[2] - f.y)
		if md == nil or dd < md then alvo, md = i, dd end
	end
	local p = rota[R.i]
	local dp = math.sqrt((cx - p[1]) * (cx - p[1]) + (cy - p[2]) * (cy - p[2]))
	-- v1.53: depois de chegar no ponto da rota mais perto do NPC, segue reto ate ele SEM voltar ao ponto (antes, ao se
	-- afastar do ponto, voltava a ele e ficava em loop entre o ponto e o NPC). Vale ate falar com esse NPC.
	if WBOT.qFalaReto == f.tipo then return reto() end
	if R.i == alvo and dp <= WBOT_ROTA_CHEGOU then
		WBOT.qFalaReto = f.tipo
		WBOT_IrFim()
		return reto()
	end
	-- v1.55: no caminho ate o NPC os pontos sao de passagem: troca a WBOT_ROTA_ANTES, sem parar
	if R.i ~= alvo and dp <= (((p[4] or 0) <= 0) and WBOT_ROTA_QUINA or math.max(WBOT_ROTA_PASSA, p[4])) then   -- v1.164
		WBOT_IrFim()
		R.i = R.i + ((alvo > R.i) and 1 or -1)
		p = rota[R.i]
		dp = math.sqrt((cx - p[1]) * (cx - p[1]) + (cy - p[2]) * (cy - p[2]))
		if R.i == alvo and dp <= WBOT_ROTA_CHEGOU then
			WBOT.qFalaReto = f.tipo
			return reto()
		end
	end
	if dp > WBOT_ROTA_CHEGOU then
		local st = WBOT_Ir(agora, "rota:" .. cena .. ":" .. R.i, function()
			WBOT_Andar("quest:coleta", cena, p[1], p[2])
		end)
		WBOT.proxTick = agora + WBOT_ROTA_TICK
		WBOT_Estado(string.format("Going to %s: path %d -> %d - %s", f.npcNome, R.i, alvo, st))
		return true
	end
	WBOT_IrFim()
	R.i = R.i + ((alvo > R.i) and 1 or -1)
	return true
end

-- ===== v1.69 / v2.16 / v2.17: itens que se pegam clicando num objeto no chao (Wooden Box, Withered Grass Pile...) =====
-- WBOT_QCOLETA[quest] (src/dados, gerado por wbot_coleta.py) = {{tipo, nome, cena, {x,y,...}, exato}}.
-- v2.16 (pedido do usuario: "copie a ideia do Lost Book", o unico que funcionou): o fluxo da v1.76, sem lista de
-- objetos, medida de distancia nem pacote WBOTI (no oficial a lista volta vazia e o bot pulava os pontos sem clicar).
-- Em cada ponto:
--   1) anda ate o ponto e da um ultimo passo exato (o clique e no centro da tela = o personagem);
--   2) desce da montaria e espera WBOT_COLETA_A_PE_ESPERA s a pe (objeto nao se pega montado); entre pontos perto
--      (mesmo mapa, ate WBOT_COLETA_A_PE) anda a pe, sem montar e desmontar a cada ponto;
--   3) clique direito no centro (WBOTC) ate WBOT_COLETA_TENTAR vezes, conferindo antes de cada um que esta a pe;
--   4) janela de loot aberta ("Searching") = "Pick up all" ate ela fechar;
--   5) ponto visitado por WBOT_COLETA_REVISITA s e vai ao proximo mais perto.
-- v2.17 (pedido do usuario):
--   - memoria: onde a janela de loot abriu (= o objeto estava debaixo do personagem), a posicao exata e gravada em
--     <pasta ui>/wbot_coleta_pontos.txt ("tipo cena x y"; vale para todos os personagens do PC) e esses pontos sao
--     visitados antes dos da tabela;
--   - WBOT_COLETA_FALHAS (50) cliques sem pegar nada numa quest = a quest sai das marcadas (caixa desmarcada), a
--     lista e atualizada e o bot segue para a proxima.
-- Apanhando = luta ali (a caca normal) e depois continua.
WBOT_COLETA_PERTO = 4
WBOT_COLETA_TENTAR = 2
WBOT_COLETA_ESPERA = 5       -- s depois de cada clique (pegar leva alguns segundos)
WBOT_COLETA_EM_CIMA = 1      -- ultimo passo: ate ficar a isso do ponto
WBOT_COLETA_AJUSTE = 4       -- s no maximo para o ultimo passo
WBOT_COLETA_REVISITA = 90
WBOT_COLETA_DESISTE = 60     -- s tentando chegar a um ponto (inalcancavel) antes de marcar e seguir
WBOT_COLETA_A_PE = 80        -- v2.17: proximo ponto ate essa distancia no mesmo mapa = vai a pe
WBOT_COLETA_A_PE_ESPERA = 1  -- v2.17: s a pe antes do 1o clique (a montaria some aos poucos)
WBOT_COLETA_FALHAS = 50      -- v2.17: pontos sem pegar nada antes de largar a quest (v2.18: conta por ponto)
-- v2.18: onde clicar (pixels a partir do centro da tela): o centro, depois 8 direcoes a ~50 px e a ~100 px. O
-- personagem para do lado do objeto; o clique direito no objeto faz ele ir ate la e pegar.
WBOT_COLETA_VOLTA = {{0, 0}, {0, 0},
	{-50, 0}, {50, 0}, {0, -45}, {0, 45}, {-40, -30}, {40, -30}, {-40, 30}, {40, 30},
	{-100, 0}, {100, 0}, {0, -85}, {0, 85}, {-80, -60}, {80, -60}, {-80, 60}, {80, 60}}
WBOT_COLETA_ESPERA_VOLTA = 1.5   -- s entre os cliques em volta (sem pegar nada)
WBOT_COLETA_ANDOU_ESPERA = 4     -- s a mais quando o personagem andou depois do clique (foi ate o objeto)

-- entrada da tabela para o objetivo o ({mapa, x, y, nome}) da quest q, ou nil
function WBOT_QColetaDe(q, o)
	local t = WBOT_QCOLETA and WBOT_QCOLETA[q]
	if t == nil or o == nil or o[4] == nil or o[4] == "" then return nil end
	for _, e in ipairs(t) do
		if e[2] == o[4] then return e end
	end
	for _, e in ipairs(t) do
		if WBOT_QPalavraIgual(e[2], o[4]) then return e end
	end
	return nil
end

-- v2.11: alvo selecionado com o nome do objeto da coleta (objeto tem barra de vida e contava como alvo vivo):
-- a caca solta e procura quem bate. Vale ate WBOT_COLETA_OBJ_VALE s depois da ultima coleta.
WBOT_COLETA_OBJ_VALE = 30
function WBOT_AlvoEhObjetoColeta(agora, id, nome)
	local C = WBOT.qCol
	if C == nil or id == nil or id == 0 or agora > (C.vivoAte or 0) then return false end
	return nome ~= nil and C.nome ~= nil and nome == C.nome
end

-- ===== v2.17: memoria dos pontos exatos (wbot_coleta_pontos.txt) =====
function WBOT_ColetaArq()
	return (WBOT_CFG_DIR or "ui/") .. "wbot_coleta_pontos.txt"
end

-- {["tipo:cena"] = {{x, y}, ...}}; lido do arquivo uma vez por carga (e de novo depois de gravar)
function WBOT_ColetaMemoria()
	if WBOT.colMem then return WBOT.colMem end
	local m = {}
	if io and io.open then
		local ok, f = pcall(io.open, WBOT_ColetaArq(), "r")
		if ok and f then
			for l in f:lines() do
				local _, _, t, c, x, y = string.find(l, "^(%d+)%s+(%d+)%s+(%-?%d+)%s+(%-?%d+)")
				if t then
					local k = t .. ":" .. c
					m[k] = m[k] or {}
					table.insert(m[k], {tonumber(x), tonumber(y)})
				end
			end
			f:close()
		end
	end
	WBOT.colMem = m
	return m
end

-- guarda o ponto onde a coleta deu certo (sem repetir: ate 2 de distancia = o mesmo ponto)
function WBOT_ColetaLembrar(tipo, cena, x, y)
	x, y = math.floor(x + 0.5), math.floor(y + 0.5)
	local m = WBOT_ColetaMemoria()
	local k = tipo .. ":" .. cena
	m[k] = m[k] or {}
	for _, p in ipairs(m[k]) do
		if math.abs(p[1] - x) <= 2 and math.abs(p[2] - y) <= 2 then return end
	end
	table.insert(m[k], {x, y})
	if io and io.open then
		local ok, f = pcall(io.open, WBOT_ColetaArq(), "a")
		if ok and f then
			f:write(string.format("%d %d %d %d\n", tipo, cena, x, y))
			f:close()
		end
	end
	WBOT_Log(string.format("PICK remembered type %d at %d,%d (map %d)", tipo, x, y, cena))
end

-- pontos a visitar: os lembrados (primeiro) e os da tabela, cada um {x, y, lembrado}
function WBOT_ColetaPontosDe(e)
	local r = {}
	for _, p in ipairs(WBOT_ColetaMemoria()[e[1] .. ":" .. e[3]] or {}) do
		table.insert(r, {p[1], p[2], true})
	end
	local pts = e[4]
	for k = 1, math.floor(table.getn(pts) / 2) do
		local x, y = pts[2 * k - 1], pts[2 * k]
		local repetido = false
		for _, p in ipairs(r) do
			if math.abs(p[1] - x) <= 2 and math.abs(p[2] - y) <= 2 then repetido = true end
		end
		if not repetido then table.insert(r, {x, y, false}) end
	end
	return r
end

-- v2.17: a quest nao deu nada em WBOT_COLETA_FALHAS cliques: desmarca a caixa dela e atualiza a lista
function WBOT_ColetaLargarQuest(q, nome)
	WBOT.qColFalhas = WBOT.qColFalhas or {}
	WBOT.qColFalhas[q] = nil
	if WBOT.qSel == nil then WBOT_QCarregarSel() end
	WBOT.qSel[q] = nil
	WBOT_QSalvarSel()
	WBOT.qCol = nil
	if WBOT.qAtual == q then WBOT.qAtual = nil end
	WBOT_IrFim()
	pcall(WBOT_QDesenhar)
	WBOT_Log(string.format("PICK quest %d (%s): %d clicks without picking anything, unchecked", q, tostring(nome),
		WBOT_COLETA_FALHAS))
	if uiClientMsg then
		pcall(uiClientMsg, string.format("WBOT: could not pick %s after %d tries - quest unchecked, next one.",
			tostring(nome), WBOT_COLETA_FALHAS), true)
	end
end

-- passos 2 a 4 no ponto (x, y) ja perto. C = estado do ponto (tent, abriu...). Devolve "andando", "pegando",
-- "pegou" ou "nada".
function WBOT_ColetaPegar(agora, C, nome, cena, x, y, cx, cy, fonte)
	local jl = uiGetglobal("layWorld.frmLootBodyEx")
	if jl and jl:getVisible() then
		if not C.abriu then
			C.abriu = true
			if C.tipo then WBOT_ColetaLembrar(C.tipo, cena, cx, cy) end   -- v2.17: o objeto estava aqui
		end
		if agora >= (C.pegarTodos or 0) then
			C.pegarTodos = agora + 1.5
			local bt = SAPI.GetChild(jl, "btPickAll")
			if layWorld_frmLootBodyEx_btPickAll_OnLClick then pcall(layWorld_frmLootBodyEx_btPickAll_OnLClick, bt) end
		end
		WBOT_Estado("Taking " .. nome .. " item")
		return "pegando"
	end
	if C.abriu then
		WBOT_Log(string.format("PICK %s at %d,%d: taken", nome, x, y))
		return "pegou"
	end
	-- objeto nao se pega montado: desce e so clica depois de WBOT_COLETA_A_PE_ESPERA s a pe
	if WBOT_Montado() then
		C.apeDesde = nil
		WBOT.desmontarN = 0
		WBOT_Desmontar(agora)
		WBOT_Estado("Dismounting to pick " .. nome)
		return "andando"
	end
	C.apeDesde = C.apeDesde or agora
	-- ultimo passo: o auto path para perto; o clique e no centro da tela (o personagem), entao fica em cima do ponto
	local d = math.sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy))
	if C.tent == 0 and d > WBOT_COLETA_EM_CIMA then
		C.ajusteDesde = C.ajusteDesde or agora
		if agora - C.ajusteDesde < WBOT_COLETA_AJUSTE then
			if not C.ajustou then
				C.ajustou = true
				WBOT_Andar(fonte, cena, x, y)
			end
			WBOT_Estado(string.format("Stepping onto %s (%.1f)", nome, d))
			return "andando"
		end
	end
	if agora - C.apeDesde < WBOT_COLETA_A_PE_ESPERA then
		WBOT_Estado("On foot, picking " .. nome)
		return "andando"
	end
	local total = table.getn(WBOT_COLETA_VOLTA)
	if agora < (C.prox or 0) then
		-- v2.18: o clique pegou o objeto ao lado e o personagem foi andando ate ele: espera ele parar e pegar
		if C.cliquePos and math.abs(cx - C.cliquePos[1]) + math.abs(cy - C.cliquePos[2]) > 0.5 then
			C.cliquePos = {cx, cy}
			C.prox = math.max(C.prox, agora + WBOT_COLETA_ANDOU_ESPERA)
		end
		WBOT_Estado("Picking " .. nome .. " " .. C.tent .. "/" .. total)
		return "pegando"
	end
	if C.tent >= total then
		WBOT_Log(string.format("PICK %s at %d,%d: nothing after %d clicks", nome, x, y, C.tent))
		return "nada"
	end
	C.tent = C.tent + 1
	C.cliquePos = {cx, cy}
	pcall(WBOT_AlvoSet, 0)
	local o = WBOT_COLETA_VOLTA[C.tent]
	if o[1] == 0 and o[2] == 0 then
		C.prox = agora + WBOT_COLETA_ESPERA
		uiSendTestEvent("WBOTC")                     -- clique direito no centro (o personagem)
	else
		-- v2.18 (pedido do usuario: o personagem parava do lado da fruta): clique direito em volta do centro; o
		-- ajudante do WBOT.bat le "R<dx>,<dy>" (pixels a partir do centro da tela)
		C.prox = agora + WBOT_COLETA_ESPERA_VOLTA
		WBOT.cliqueT = WBOT_Agora(); uiSendTestEvent("WBOTER" .. o[1] .. "," .. o[2])
		uiSendTestEvent("WBOTK")
	end
	WBOT_Log(string.format("PICK %s click %d at %d,%d me %.1f,%.1f (screen %+d,%+d)", nome, C.tent, x, y, cx, cy,
		o[1], o[2]))
	WBOT_Estado("Picking " .. nome .. " " .. C.tent .. "/" .. total)
	return "pegando"
end

-- true = cuidou do tick; false = esta apanhando: luta ali. q = quest (para largar depois de muitas falhas)
function WBOT_QColetar(agora, e, q)
	local c, x, y = WBOT_Posicao()
	if x == nil then return true end
	WBOT.qColVis = WBOT.qColVis or {}
	WBOT.qColFalhas = WBOT.qColFalhas or {}
	local C = WBOT.qCol
	if C == nil or C.tipo ~= e[1] then
		C = {tipo = e[1]}
		WBOT.qCol = C
	end
	C.nome, C.vivoAte = e[2], agora + WBOT_COLETA_OBJ_VALE
	if agora < (WBOT.atacadoAte or 0) then
		WBOT.ini = {c, x, y}
		WBOT_IrFim()
		local tid, tnome = WBOT_AlvoInfo()
		if tid and tid ~= 0 and tnome == e[2] then   -- objeto selecionado: solta e procura quem bate
			pcall(WBOT_AlvoSet, 0)
			WBOT.alvoId, WBOT.alvoHp = nil, nil
			WBOT_AlvoTab()
			WBOT.proxAlvo = agora + 0.6
		end
		C.ajusteDesde, C.ajustou = nil, nil       -- o ultimo passo recomeca depois da luta
		return false
	end
	if C.x == nil then
		local pts = WBOT_ColetaPontosDe(e)
		local function chaveDe(p) return e[1] .. ":" .. p[1] .. ":" .. p[2] end
		local melhor, dm = nil, nil
		for volta = 1, 2 do
			for _, p in ipairs(pts) do
				if volta == 2 or (WBOT.qColVis[chaveDe(p)] or 0) <= agora then
					local d = math.sqrt((p[1] - x) * (p[1] - x) + (p[2] - y) * (p[2] - y))
					if c ~= e[3] then d = d + 100000 end
					if not p[3] then d = d + 50000 end    -- v2.17: os lembrados primeiro
					if dm == nil or d < dm then melhor, dm = p, d end
				end
			end
			if melhor then break end
			for _, p in ipairs(pts) do WBOT.qColVis[chaveDe(p)] = nil end   -- todos visitados: recomeca
		end
		if melhor == nil then return true end
		C.x, C.y, C.lembrado, C.chave, C.desde, C.tent = melhor[1], melhor[2], melhor[3], chaveDe(melhor), agora, 0
		C.abriu, C.pegarTodos, C.prox, C.ajusteDesde, C.ajustou, C.apeDesde = nil, nil, nil, nil, nil, nil
	end
	local d = math.sqrt((C.x - x) * (C.x - x) + (C.y - y) * (C.y - y))
	if c ~= e[3] then d = 99999 end
	if d > WBOT_COLETA_PERTO and not C.abriu and C.tent == 0 then
		if agora - C.desde > WBOT_COLETA_DESISTE then
			WBOT.qColVis[C.chave] = agora + WBOT_COLETA_REVISITA
			C.x = nil
			return true
		end
		WBOT_QIr(agora, {e[3], C.x, C.y, e[2]}, d <= WBOT_COLETA_A_PE)   -- v2.17: perto = a pe
		WBOT_Estado(string.format("Going to pick %s (%s)%s", e[2], d >= 99999 and "other map" or tostring(math.floor(d)),
			C.lembrado and " - remembered spot" or ""))
		return true
	end
	WBOT_IrFim()
	local r = WBOT_ColetaPegar(agora, C, e[2], e[3], C.x, C.y, x, y, "quest:coleta")
	if r == "pegou" or r == "nada" then
		WBOT.qColVis[C.chave] = agora + WBOT_COLETA_REVISITA
		if r == "pegou" then
			WBOT.qColFalhas[q or 0] = 0
		elseif q then
			WBOT.qColFalhas[q] = (WBOT.qColFalhas[q] or 0) + 1
			WBOT_Log(string.format("PICK quest %d: %d/%d failed spots", q, WBOT.qColFalhas[q], WBOT_COLETA_FALHAS))
			if WBOT.qColFalhas[q] >= WBOT_COLETA_FALHAS then
				WBOT_ColetaLargarQuest(q, e[2])
				return true
			end
		end
		C.x = nil
	end
	return true
end

-- ===== v1.165: quests no NPC do transporte da cave (pedido do usuario: no altar da Snake Cave a Snake Head Witch 180
-- recebe "Mysterious Altar" e da "Ancient Statuary"; iniciantes quase sempre tem para entregar). Com o dialogo do
-- transporte aberto: 1o entrega cada "task:TryFinish" (o servidor so lista as prontas), depois pega cada
-- "task:TryAccept" ainda nao aceita (clique real no link e no Accept, como o "pegar de novo"); so entao o transporte.
-- Cada quest e tentada uma vez a cada WBOT_QPASSA_DE_NOVO s.
WBOT_QPASSA_DE_NOVO = 60
WBOT_QPASSA_TEMPO = 15       -- s maximos esperando a janela da quest

function WBOT_QPassaDialogo(texto)
	local agora = WBOT_Agora()
	WBOT.qPassaTentou = WBOT.qPassaTentou or {}
	local T = WBOT.qPassaTentou
	for l in WBOT_Itera(texto, 'hlink="String:(task:TryFinish%?id=[^"]*)"') do
		local _, _, sid = string.find(l, "id=(%d+)")
		local id = tonumber(sid)
		if id and agora >= (T["f" .. id] or 0) then
			T["f" .. id] = agora + WBOT_QPASSA_DE_NOVO
			WBOT.qPassa = {id = id, tipo = "fim", ate = agora + WBOT_QPASSA_TEMPO, espera = agora + 4}
			WBOT_Fila(function() uiPost(l) end, WBOT_ESPERA_DIALOGO)
			WBOT_Estado("Cave: delivering quest " .. id)
			if WBOT_Log then pcall(WBOT_Log, "CAVE NPC deliver " .. id) end
			return true
		end
	end
	for la in WBOT_Itera(texto, 'hlink="String:(task:TryAccept%?id=[^"]*)"') do
		local _, _, sid = string.find(la, "id=(%d+)")
		local id = tonumber(sid)
		if id and agora >= (T["a" .. id] or 0) and not WBOT_QAceitaJa(id) then
			T["a" .. id] = agora + WBOT_QPASSA_DE_NOVO
			local _, _, tx = string.find(texto, 'text="([^"]*)"[^>]-hlink="String:task:TryAccept%?id=' .. id .. '[^%d]')
			if tx == nil then _, _, tx = string.find(texto, 'text="([^"]*)"[^>]-hlink="String:task:TryAccept%?id=' .. id .. '"') end
			WBOT.qPassa = {id = id, tipo = "aceitar", ate = agora + WBOT_QPASSA_TEMPO, espera = agora + 4}
			WBOT.qNomes = WBOT.qNomes or {}
			WBOT.qNomes[id] = tx
			WBOT.qClicarLink = {link = la, quando = agora + 0.3, tent = 0, texto = tx}
			WBOT_Estado("Cave: taking quest " .. tostring(tx or id))
			if WBOT_Log then pcall(WBOT_Log, "CAVE NPC accept " .. id .. " " .. tostring(tx)) end
			return true
		end
	end
	return false
end

-- na acao de transporte: true = ainda cuidando da entrega/aceite (nao clica no NPC nem no transporte)
function WBOT_QPassaTick(agora)
	local qp = WBOT.qPassa
	if qp == nil then return false end
	if WBOT_FilaOcupada() then return true end
	if WBOT_QConcluir(agora) then return true end
	if WBOT.qClicarLink or WBOT.qAceitar then
		WBOT_QReaceitar(agora)
		return true
	end
	if qp.tipo == "aceitar" and WBOT_QAceitaJa(qp.id) then qp.ok = true end
	if qp.tipo == "fim" and not WBOT_QAceitaJa(qp.id) then qp.ok = true end
	if qp.ok or agora >= qp.ate then
		WBOT.qPassa = nil
		local d = uiGetglobal("layWorld.frmTaskEx")
		if d and d:getVisible() then d:Hide() end
		return false                  -- volta a abrir o dialogo: o proximo link (ou o transporte)
	end
	return agora < (qp.espera or 0)
end
