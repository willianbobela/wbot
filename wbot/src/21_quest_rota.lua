-- WBOT modulo 21_quest_rota: Rota de quests e "Take next quests".
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- ===== v1.111: "Take next quests" (painel Quest): depois de entregar, fala de novo com o NPC e aceita as quests novas
-- dos tipos marcados (Scenario / Elite / Others), pelo mesmo caminho do "pegar de novo": abre a quest pelo link do
-- dialogo e clica no Accept (clique real). A quest aceita entra marcada no painel. Tipo: WBOT_QTIPO (task.dat oficial)
-- ou o sufixo do nome no link (" (elite)", " (scenario)", " (myth)", msg_task_dif_1..3).
WBOT_QPROX_TEMPO = 90        -- s procurando quests novas depois de uma entrega
WBOT_QPROX_FALAS = 8         -- vezes que abre o dialogo do NPC
WBOT_QPROX_ACEITAR = 15      -- s esperando uma quest entrar na lista depois do clique

function WBOT_QProxLigado()
	local m = WBOT_QModo()
	if m == "moon" or m == "rep" then return false end   -- v3.24: so as daquele tipo
	return WBOT_GetCfg("WBotQProx") == "1"
end

function WBOT_QTipoDe(id, texto)
	local t = WBOT_QTIPO and WBOT_QTIPO[id]
	if t == nil and texto then
		local l = string.lower(texto)
		if string.find(l, "(scenario)", 1, true) then t = 11
		elseif string.find(l, "(elite)", 1, true) then t = 1
		elseif string.find(l, "(myth)", 1, true) then t = 2 end
	end
	return t or 0
end

-- v1.158: quest e mobs no maximo WBOT_ROTA_ACIMA niveis acima do personagem (WBOT_QNIVEL = {nivel da quest, maior
-- nivel dos mobs}, do task.dat/npc.dat oficial). true = pode, false = alta demais, nil = quest fora da tabela
WBOT_ROTA_ACIMA = 1   -- v1.159: 1 nivel acima (antes 2)
function WBOT_QNivelOk(id)
	local n = WBOT_QNIVEL and WBOT_QNIVEL[id]
	if n == nil then return nil end
	local lv = tonumber((uiGetMyInfo("Exp")))
	if lv == nil then return nil end
	if n[1] - lv > WBOT_ROTA_ACIMA then return false end
	if n[2] > 0 and n[2] - lv > WBOT_ROTA_ACIMA then return false end
	return true
end

-- v2.19 (pedido do usuario: "falhou miseravelmente, retire essas quests"): quest com objetivo de pegar objeto no
-- chao (WBOT_QCOLETA: Wooden Box, Withered Grass Pile, Fresh Wild Fruit...). A quest route nao pega e o modo Quest
-- pula mesmo marcada (WBOT_Quest poe de lado). O codigo da coleta (23_quest_extras) fica, sem uso.
function WBOT_QEhColeta(id)
	return id ~= nil and WBOT_QCOLETA ~= nil and WBOT_QCOLETA[id] ~= nil
end

-- ===== v2.134 (pedido do usuario): secao "QUEST OBJECTIVES" do painel Quest = que tipos de objetivo o bot pode ir fazer.
-- faz = o bot faz; teste = em testes (deixa marcar, avisa); nao = o bot ainda nao faz (nao deixa marcar).
-- Quest com algum objetivo de tipo desmarcado (ou que o bot nao faz) fica fora da rota e do "Take next quests" e,
-- marcada no painel, fica de lado.
WBOT_QOBJ = {
	{k = "kill",    cb = "cbQoKill",    chave = "WBotQoKill",    nome = "Kill monsters"},
	{k = "drop",    cb = "cbQoDrop",    chave = "WBotQoDrop",    nome = "Items from monsters"},
	{k = "fala",    cb = "cbQoFala",    chave = "WBotQoFala",    nome = "Items from NPC talk"},
	{k = "usar",    cb = "cbQoUsar",    chave = "WBotQoUsar",    nome = "Use item at a place"},
	{k = "duelo",   cb = "cbQoDuelo",   chave = "WBotQoDuelo",   nome = "Duel / challenge"},
	{k = "chao",    cb = "cbQoChao",    chave = "WBotQoChao",    nome = "Pick up ground objects", teste = true},
	{k = "escolta", cb = "cbQoEscolta", chave = "WBotQoEscolta", nome = "Escort / protect", nao = true},
	{k = "captura", cb = "cbQoCaptura", chave = "WBotQoCaptura", nome = "Capture / special hunt", nao = true},
	{k = "sneak",   cb = "cbQoSneak",   chave = "WBotQoSneak",   nome = "Sneak", nao = true},
}

function WBOT_QObjDef(k)
	for _, o in ipairs(WBOT_QOBJ) do
		if o.k == k or o.cb == k then return o end
	end
	return nil
end

function WBOT_QObjLigado(k)
	local o = WBOT_QObjDef(k)
	if o == nil then return true end
	if o.nao then return false end
	local v = WBOT_GetCfg(o.chave)
	if o.teste then return v == "1" end
	return v ~= "0"
end

-- tipos de objetivo da quest (lista de chaves de WBOT_QOBJ; "semdados" = duelo sem os dados do NPC)
function WBOT_QObjTipos(id)
	local t, viu = {}, {}
	local function por(k) if not viu[k] then viu[k] = true; table.insert(t, k) end end
	if id == nil then return t end
	local rel = WBOT_QRELAC and WBOT_QRELAC[id]
	if rel == 2 then por("escolta") elseif rel == 3 then por("captura") elseif rel == 5 then por("sneak") end
	if (WBOT_QDUELO and WBOT_QDUELO[id]) then por("duelo") elseif rel == 4 then por("semdados") end
	if WBOT_QCOLETA and WBOT_QCOLETA[id] and not WBOT_MoonEh(id) then por("chao") end   -- v3.15: a 1436 cai de monstro
	if WBOT_QFALAR and WBOT_QFALAR[id] then por("fala") end
	for _, lst in pairs(WBOT_CAVE_FALAR or {}) do
		for _, e in ipairs(lst) do if e[1] == id then por("fala") end end
	end
	if WBOT_QUSAR and WBOT_QUSAR[id] then por("usar") end
	local mobs = WBOT_QMOBS and WBOT_QMOBS[id]
	local dq = WBOT_QDADOS and WBOT_QDADOS[id]
	if (mobs and table.getn(mobs) > 0) or (dq and dq.m) then por("kill") end
	if dq and dq.i then
		for _, it in ipairs(dq.i) do
			if it[9] == 1 then por("chao") elseif not viu["fala"] then por("drop") end
		end
	end
	return t
end

-- nome do primeiro tipo desmarcado (ou que o bot nao faz) da quest, e se e "nao faz"; nil = pode
function WBOT_QObjBloqueado(id)
	for _, k in ipairs(WBOT_QObjTipos(id)) do
		if k == "semdados" then return "Duel (no NPC data)", true end
		if not WBOT_QObjLigado(k) then
			local o = WBOT_QObjDef(k)
			return o.nome, o.nao
		end
	end
	return nil
end

function WBOT_QObjCarregar()
	for _, o in ipairs(WBOT_QOBJ) do
		local cb = WBOT_QFilho(o.cb)
		if cb then cb:SetChecked(WBOT_QObjLigado(o.k)) end
	end
end

function WBOT_QObjClique(cb, k)
	local o = WBOT_QObjDef(k)
	if o == nil or cb == nil then return end
	if o.nao then
		cb:SetChecked(false)
		uiClientMsg("WBOT: " .. o.nome .. " quests are not supported yet.", false)
		return
	end
	local v = (cb:getChecked() == true) and "1" or "0"
	WBOT_SetCfg(o.chave, v)
	if o.teste and v == "1" then
		uiClientMsg("WBOT: " .. o.nome .. " is in testing, it may fail.", false)
	end
end

-- ===== v2.79 (pedido do usuario, print do M da Golden Peak Mountain): zonas cujas quests o bot ignora. Quest com quem
-- da, quem recebe, alvo ou entrega dentro de uma delas: a rota e o "Take next quests" nao pegam e, marcada, fica de lado.
-- Ids do map_zone (WBOT_ZONAS): 11 = Golden Peak Mountain (mapa principal, -108..140 x 902..1434).
WBOT_Q_ZONAS_IGNORAR = {11, 14, 13}   -- v2.99: 13 = Darkness Valley
-- v2.92 (print do usuario): Flowers Mountain inteira. O retangulo da zona 14 cobre so o lado esquerdo do mapa; o lado
-- direito (Piedmont, entrada) vem das areas de reborn. {cena, esquerda, cima, direita, baixo, nome}
WBOT_Q_AREAS_IGNORAR = {{1, -518, -1535, -261, -1795, "Flowers Mountain"}, {1, -774, -1555, -517, -2288, "Flowers Mountain"},
	{1, -262, -1785, 522, -2309, "Darkness Valley"}}   -- v2.99 (print do usuario): areas de reborn "Darkness Valley Front Square" (o retangulo da zona 13 cobre so o meio)
-- v2.92: quests do NPC Charm Shop 5373 (npc.dat): 1374 Costume Party, 2618 Charm Shop
WBOT_Q_IDS_IGNORAR = {[1374] = "Charm Shop", [2618] = "Charm Shop"}

-- v2.100 (print do usuario: "Going to Lady Cristina for next quests"; pedido: excluir esse NPC da quest route): NPCs
-- ignorados (tipo = nome). Quest que esse NPC da ou recebe fica fora da rota e do "Take next quests" (como a zona
-- ignorada) e nunca se vai a ele pegar quest nova. Lady Cristina 5306 (Stone City 473,-517): quests 874 e 875.
WBOT_Q_NPCS_IGNORAR = {[5306] = "Lady Cristina"}

function WBOT_QNpcIgnorado(tipo, nome)
	if tipo and WBOT_Q_NPCS_IGNORAR[tipo] then return WBOT_Q_NPCS_IGNORAR[tipo] end
	if nome then
		local n = string.lower(tostring(nome))
		for _, v in pairs(WBOT_Q_NPCS_IGNORAR) do
			if string.lower(v) == n then return v end
		end
	end
	return nil
end

-- ===== v3.12 (pedido do usuario, print da Flower Faerie de Moon Dragon Village): NPC de quests de amizade. As quests dele
-- so sao pegas em time e com alguem do time na lista de amigos; fora disso e como se o NPC nao existisse. Tipo
-- desmarcado (2536/2537 = scenario, 2571 = elite) continua fora. 2568/2569 pedem a relacao Close Friend ja feita
-- (task.dat RelationMemberCnt(1)>=1 / RelationMinIntimateByType(1)>=10). 2944-2946 (diarias) cobram 5, 10 e 15 de ouro:
-- o bot nunca pega sozinho. Quest ja aceita e marcada no painel continua sendo feita.
WBOT_Q_NPCS_AMIGO = {[8408] = "Flower Faerie"}
-- sem XP e repetiveis (sobem a relacao): fora da regra do "sem XP", mas o bot pega cada uma so uma vez por carga
WBOT_Q_AMIGO_BOSS = {[2536] = 1, [2537] = 1, [2571] = 1}
WBOT_Q_RELACAO = {[2568] = 1, [2569] = 1}
WBOT_Q_PAGA = {[2944] = 1, [2945] = 1, [2946] = 1}

-- nomes dos amigos e de quem tem relacao comigo (janela Friends: frm_friends_ex.lua oficial)
function WBOT_QAmigos()
	local ami, rel = {}, {}
	if uiConnectionGetConnectionList and uiConnectionGetConnectionInfoByEvId then
		local ok, l = pcall(uiConnectionGetConnectionList, EV_CONNECTION_FRIEND)
		if ok and type(l) == "table" then
			for _, id in pairs(l) do
				local okI, nome = pcall(uiConnectionGetConnectionInfoByEvId, id)
				if okI and nome ~= nil then ami[tostring(nome)] = true end
			end
		end
	end
	if uiRelationGetMyInfo then
		local ok, l = pcall(uiRelationGetMyInfo)
		if ok and type(l) == "table" then
			for _, v in pairs(l) do
				if type(v) == "table" and v.Name and v.Relation and v.Relation ~= 0 then
					ami[tostring(v.Name)], rel[tostring(v.Name)] = true, true
				end
			end
		end
	end
	return ami, rel
end

-- alguem online do meu time e amigo? 2o valor: tem relacao (Close Friend ou mais)
function WBOT_QTimeAmigo()
	local agora = WBOT_Agora()
	local C = WBOT.qAmigo
	if C == nil or agora >= C.prox or agora < C.prox - 5 then
		C = {prox = agora + 5, ami = false, rel = false}
		local M = WBOT_ReconMembros()
		if table.getn(M) > 0 then
			local ami, rel = WBOT_QAmigos()
			for _, m in ipairs(M) do
				if m.online and ami[m.nome] then C.ami = true end
				if m.online and rel[m.nome] then C.rel = true end
			end
		end
		WBOT.qAmigo = C
	end
	return C.ami, C.rel
end

-- motivo para nao PEGAR a quest agora, ou nil
function WBOT_QSoAmigo(id)
	if id == nil then return nil end
	local bl = WBOT_QBloqQuest(id)
	if bl then return bl .. ": blocked by you" end
	if WBOT_Q_PAGA[id] then return "costs gold every day" end
	local r = WBOT_QROTA and WBOT_QROTA[id]
	local d = WBOT_QDADOR and WBOT_QDADOR[id]
	local npc = (r and (WBOT_Q_NPCS_AMIGO[r[7]] or WBOT_Q_NPCS_AMIGO[r[8]])) or (d and WBOT_Q_NPCS_AMIGO[d[1]])
	if not npc then return nil end
	local ami, rel = WBOT_QTimeAmigo()
	if not ami then return npc .. ": only in a team with a friend" end
	if WBOT_Q_RELACAO[id] and not rel then return npc .. ": needs a Close Friend in the team" end
	return nil
end

function WBOT_QPontoIgnorado(c, x, y)
	if c == nil or x == nil or y == nil or WBOT_ZONAS == nil then return nil end
	for _, id in ipairs(WBOT_Q_ZONAS_IGNORAR) do
		for _, z in ipairs(WBOT_ZONAS) do
			if z[1] == id and z[2] == c and x >= z[3] and x <= z[5] and y <= z[4] and y >= z[6] then return z[9] end
		end
	end
	for _, a in ipairs(WBOT_Q_AREAS_IGNORAR) do
		if a[1] == c and x >= a[2] and x <= a[4] and y <= a[3] and y >= a[5] then return a[6] end
	end
	return nil
end

-- nome da zona ignorada onde a quest acontece (pelas tabelas e, se ja foi lida, pelo texto da quest), ou nil
function WBOT_QZonaIgnorada(id)
	if id == nil then return nil end
	if WBOT_Q_IDS_IGNORAR[id] then return WBOT_Q_IDS_IGNORAR[id] end
	WBOT.qZonaCache = WBOT.qZonaCache or {}
	local cc = WBOT.qZonaCache[id]
	if cc ~= nil then return cc or nil end
	local pts = {}
	local r = WBOT_QROTA and WBOT_QROTA[id]
	local dq0 = WBOT_QDADOS and WBOT_QDADOS[id]
	local npcIg = (r and (WBOT_QNpcIgnorado(r[7]) or WBOT_QNpcIgnorado(r[8])))   -- v2.100
		or (dq0 and dq0.e and WBOT_QNpcIgnorado(dq0.e[1], dq0.e[2]))
		or (dq0 and dq0.r and WBOT_QNpcIgnorado(dq0.r[1], dq0.r[2]))
	if npcIg then
		WBOT.qZonaCache[id] = npcIg
		return npcIg
	end
	if r then
		for _, tp in ipairs({r[7], r[8]}) do
			local n = WBOT_QROTA_NPC and WBOT_QROTA_NPC[tp]
			if n then table.insert(pts, {n[2], n[3], n[4]}) end
		end
		local a = r[9] or {}
		for i = 1, table.getn(a) - 2, 4 do table.insert(pts, {a[i], a[i + 1], a[i + 2]}) end
	end
	local dq = WBOT_QDADOS and WBOT_QDADOS[id]
	if dq then
		for _, m in ipairs(dq.m or {}) do table.insert(pts, {m[3], m[4], m[5]}) end
		for _, it in ipairs(dq.i or {}) do table.insert(pts, {it[6], it[7], it[8]}) end
		if dq.e then table.insert(pts, {dq.e[3], dq.e[4], dq.e[5]}) end
	end
	local info = WBOT.qInfo and WBOT.qInfo[id]
	if info and info.entrega then table.insert(pts, info.entrega) end
	for _, o in ipairs((WBOT.qObjZona or {})[id] or {}) do table.insert(pts, o) end
	local achou = false
	for _, p in ipairs(pts) do
		local z = WBOT_QPontoIgnorado(p[1], p[2], p[3])
		if z then achou = z; break end
	end
	WBOT.qZonaCache[id] = achou
	return achou or nil
end

-- v2.89 (pedido do usuario: "a ultima quest do NPC leva ao proximo NPC; o bot pula e depois faz a mesma rota duas
-- vezes"): quest da cadeia = de uma vez so (WBOT_QUNICA 1, sem reputacao) entregue a OUTRO NPC (ex.: 12 "The Power of
-- Wolf King", Villager -> Hunter Zhang, elite). No NPC (noNpc = dialogo aberto) ela e pega mesmo com o tipo desmarcado
-- na QUEST ROUTE e mesmo sem XP; nivel, zona ignorada e item no chao continuam valendo.
function WBOT_QCadeia(id)
	return WBOT_QCADEIA ~= nil and WBOT_QCADEIA[id] ~= nil   -- gerada pelo wbot_rota_quests.py
end

function WBOT_QProxTipoOk(id, texto, noNpc)
	if WBOT_QZonaIgnorada(id) then return false end   -- v2.79
	if WBOT_QSoAmigo(id) then return false end   -- v3.12
	if WBOT_QNivelOk(id) == false then return false end   -- v1.158
	if WBOT_QObjBloqueado(id) then return false end   -- v2.134: tipo de objetivo desmarcado (antes v2.19: item no chao sempre fora)
	-- v2.125 (print do usuario: pegou o Mysterious Altar (scenario) com Scenario desmarcado): a cadeia so passa por cima
	-- do tipo comum/elite; scenario e myth desmarcados nunca entram
	if noNpc and WBOT_QCadeia(id) then
		local t = WBOT_QTipoDe(id, texto)
		if (t ~= 11 and t ~= 2) or WBOT_QTipoMarcado(id, texto) then return true end
		return false
	end
	-- v1.187: quest de troca (item que nao se consegue no caminho, ex. 50 Illustration para o Mount Admin) ou sem XP:
	-- nem a rota nem o "Take next quests" pegam
	if WBOT_Q_AMIGO_BOSS[id] then return not (WBOT.qAmigoVez or {})[id] and WBOT_QTipoMarcado(id, texto) end   -- v3.12
	if WBOT_QFORA and WBOT_QFORA[id] then return false end
	return WBOT_QTipoMarcado(id, texto)
end

-- tipo da quest (scenario / elite / myth / comum) marcado na secao QUEST ROUTE?
function WBOT_QTipoMarcado(id, texto)
	local t = WBOT_QTipoDe(id, texto)
	if t == 11 then return WBOT_GetCfg("WBotQPxS") == "1" end
	if t == 1 then return WBOT_GetCfg("WBotQPxE") == "1" end
	if t == 2 then return WBOT_GetCfg("WBotQPxM") == "1" end   -- v1.112: Myth separado
	return WBOT_GetCfg("WBotQPxO") == "1"
end

-- chamado no WBOT_QDepoisConcluir: npc = {mapa, x, y, nome, tipo} de quem recebeu a quest
-- v2.88 (print do usuario: a Char9, membro, pegou quests que o time nao tinha): membro de time no modo Quest so pega as
-- quests do lider (WBOT_QTemPegar); nada de "Next quests after delivery", lote da rota nem extras do mesmo NPC
function WBOT_SouMembroTime(agora)
	return (WBOT_SyncLigado() or WBOT_TimeQuestLigado()) and WBOT_SyncPapel(agora or WBOT_Agora()) == "membro"
end

function WBOT_QProxComecar(npc)
	if not WBOT_QProxLigado() or npc == nil then return end
	if WBOT_QNpcIgnorado(npc[5], npc[4]) or WBOT_QBloqTem(npc[5], npc[4]) then return end   -- v2.100, v3.12
	if WBOT_SouMembroTime() then return end   -- v2.88
	if (WBOT.followQAte or 0) > WBOT_Agora() then return end   -- v2.94
	local agora = WBOT_Agora()
	WBOT.qProx = {npc = npc, ate = agora + WBOT_QPROX_TEMPO, falas = 0, proxFalar = agora + 1.5, tentou = {}}
end

-- v2.273: por que o bot nao pega esta quest (so para o log)
function WBOT_QProxMotivo(id)
	local z, b = WBOT_QZonaIgnorada(id), WBOT_QObjBloqueado(id)
	if z then return "ignored: " .. tostring(z) end
	if WBOT_QSoAmigo(id) then return WBOT_QSoAmigo(id) end
	if WBOT_QNivelOk(id) == false then return "level too high" end
	if b then return tostring(b) end
	if WBOT_QFORA and WBOT_QFORA[id] then return "no XP / trade" end
	return "type unchecked"
end

-- dialogo do NPC aberto (WBOT_QEvento): escolhe a 1a quest nova de um tipo marcado; true = cuidou
function WBOT_QProxDialogo(texto)
	local px = WBOT.qProx
	if px == nil or not px.esperaDialogo then return false end
	px.esperaDialogo = nil
	if px.alvo then return WBOT_RotaQDialogo(px, texto) end   -- v1.112: rota de quests
	for la in WBOT_Itera(texto, 'hlink="String:(task:TryAccept%?id=[^"]*)"') do
		local _, _, sid = string.find(la, "id=(%d+)")
		local id = tonumber(sid)
		if id and not px.tentou[id] and not WBOT_QAceitaJa(id) then
			local _, _, tx = string.find(texto, 'text="([^"]*)"[^>]-hlink="String:task:TryAccept%?id=' .. id .. '[^%d]')
			if tx == nil then _, _, tx = string.find(texto, 'text="([^"]*)"[^>]-hlink="String:task:TryAccept%?id=' .. id .. '"') end
			if WBOT_QProxTipoOk(id, tx, true) then
				px.tentou[id] = true
				if WBOT_Q_AMIGO_BOSS[id] then WBOT.qAmigoVez = WBOT.qAmigoVez or {}; WBOT.qAmigoVez[id] = true end   -- v3.12
				px.id, px.idAte = id, WBOT_Agora() + WBOT_QPROX_ACEITAR
				WBOT.qNomes = WBOT.qNomes or {}
				WBOT.qNomes[id] = tx
				WBOT.qClicarLink = {link = la, quando = WBOT_Agora() + 0.3, tent = 0, texto = tx}
				WBOT.qAceitePend = WBOT.qAceitePend or {}
				WBOT.qAceitePend[id] = WBOT_Agora() + 600   -- v2.183
				WBOT_Estado("Taking next quest: " .. tostring(tx or id))
				if WBOT_Log then pcall(WBOT_Log, "NEXT QUEST " .. id .. " " .. tostring(tx) .. " type " .. WBOT_QTipoDe(id, tx)) end
				return true
			end
		end
	end
	-- nenhuma nova dos tipos marcados nesse NPC
	-- v2.273: o log diz o que o NPC ofereceu e por que nao pegou; logo depois da entrega pergunta mais uma vez (o
	-- dialogo pode ter sido montado antes de o servidor fechar a quest entregue)
	if WBOT_Log then
		local l = {}
		for id in WBOT_Itera(texto, 'hlink="String:task:TryAccept%?id=(%d+)') do
			local n = tonumber(id)
			table.insert(l, id .. " " .. (WBOT_QAceitaJa(n) and "already mine" or px.tentou[n] and "tried" or WBOT_QProxMotivo(n)))
		end
		pcall(WBOT_Log, "QUEST " .. tostring(px.npc and px.npc[4]) .. " offers: " .. (l[1] and table.concat(l, ", ") or "nothing"))
	end
	if not px.denovo then
		px.denovo = true
		px.falas, px.proxFalar = 0, WBOT_Agora() + 1
		WBOT_Estado("Looking for next quests")
		return true
	end
	WBOT.qProx = nil
	WBOT.qEsconder = WBOT_Agora() + 0.3
	WBOT_Estado("No more quests to take here")
	return true
end

-- no tick do modo Quest; true = cuidou
-- v2.93: ida a um NPC longe (ainda no caminho, sem dialogo nem aceite em andamento)
function WBOT_QProxLonge()
	local px = WBOT.qProx
	if px == nil or px.id or px.esperaDialogo or px.npc == nil then return false end
	return WBOT_QDist(px.npc) > WBOT_ROTA_LOTE_NPC
end

WBOT_QPROX_REFALAR = 1.5     -- v2.128
function WBOT_QProximas(agora)
	local px = WBOT.qProx
	if px == nil then return false end
	if agora > px.ate then WBOT.qProx = nil; return false end
	if px.id then
		if WBOT_QAceitaJa(px.id) then
			WBOT.qSel = WBOT.qSel or {}
			WBOT.qSel[px.id] = true
			pcall(WBOT_QSalvarSelG)
			local p = WBOT_QPainel and WBOT_QPainel()
			if p and p:getVisible() then pcall(WBOT_QDesenhar) end
			WBOT_Estado("Next quest accepted")
			if px.alvo and px.id ~= px.alvo then
				-- v2.84: era uma do mesmo NPC (unica/diaria): fala de novo e segue para a proxima / a escolhida
				px.id = nil
				px.falas = 0
				px.proxFalar = agora + 0.8
				local f = uiGetglobal("layWorld.frmTaskEx")
				if f and f:getVisible() then f:Hide() end
				return true
			end
			if px.alvo then
				WBOT.qProx = nil; WBOT.rotaAtual = nil
				-- v2.80: pega tambem as quests muito perto antes de ir fazer (v2.88: nao no membro do time)
				if not px.sync and not px.moon and not WBOT_SouMembroTime(agora) then WBOT_RotaQMais(agora, px) end
				return true
			end
			px.id = nil
			px.proxFalar = agora + 0.8
			local f = uiGetglobal("layWorld.frmTaskEx")
			if f and f:getVisible() then f:Hide() end
			return true
		end
		if agora > px.idAte then px.id = nil end
		return true
	end
	if px.esperaDialogo and agora < (px.esperaAte or 0) then
		WBOT_Estado("Looking for next quests")
		return true
	end
	if px.falas >= WBOT_QPROX_FALAS then
		if px.moon then WBOT_MoonFalhou("the board did not open")   -- v3.15
		elseif px.alvo then WBOT_RotaQPular(px.alvo, "NPC did not offer it") end   -- v1.112
		WBOT.qProx = nil
		return false
	end
	WBOT_QNpcAjustar(px.npc)   -- v2.95: NPC a vista fora do ponto dos dados
	local d = WBOT_QDist(px.npc)
	if d > WBOT_Q_PERTO_NPC then
		if d > WBOT_ROTA_LOTE_NPC and WBOT_RotaQLargar(agora, px) then return true end   -- v2.273
		WBOT_QIr(agora, px.npc)
		WBOT_Estado(string.format("Going to %s for next quests (%d)", tostring(px.npc[4]), math.floor(d)))
		return true
	end
	-- v1.128: chegou e o NPC nao esta (nao existe mais no servidor): marca como ausente e segue
	if WBOT_NpcPresente(px.npc[5], px.npc[4]) then
		px.chegouSem = nil
	else
		px.chegouSem = px.chegouSem or agora
		if agora - px.chegouSem >= WBOT_NPC_AUS_ESPERA then
			if px.moon then WBOT_MoonFalhou("board not found") else WBOT_NpcAusenteMarcar(px.npc[5], px.npc[4]) end
			if px.alvo and not px.moon then WBOT_RotaQPular(px.alvo, "NPC " .. tostring(px.npc[4]) .. " is not here") end
			WBOT.qProx = nil
			return false
		end
		WBOT_Estado("Looking for " .. tostring(px.npc[4]))
		return true
	end
	if agora >= px.proxFalar then
		local f = uiGetglobal("layWorld.frmDialogerEx")
		if f and f:getVisible() then f:Hide() end
		WBOT.qProxFalar = 0
		-- v2.128: a 1a tentativa de cada ida e a interacao pelo tipo (a que abre); o contador vinha da ida anterior e
		-- a 1a podia ser o pacote WBOTI, que nao abre: 3 s perdidos. Nova tentativa em WBOT_QPROX_REFALAR (era 3 s)
		if px.falas == 0 then WBOT.qTentativas = 0 end
		WBOT_QFalar(agora, px.npc[4], px.npc[5])
		px.falas = px.falas + 1
		px.esperaDialogo, px.esperaAte = true, agora + WBOT_QPROX_REFALAR
		px.proxFalar = agora + WBOT_QPROX_REFALAR
	end
	WBOT_Estado("Looking for next quests")
	return true
end

function WBOT_QProxClique(self, chave)
	WBOT_SetCfg(chave, (self:getChecked() == true) and "1" or "0")
end

-- ===== v1.112: rota de quests (painel Quest, "Quest route"): sem quest marcada para fazer, escolhe a proxima pela
-- tabela WBOT_QROTA (task.dat oficial, ferramentas/evtool/wbot_rota_quests.py) com mais XP por "custo" (andar ate quem
-- da, ate os alvos e ate quem recebe + mobs a matar + extra por tipo), so dos tipos marcados (Scenario / Elite / Myth /
-- Common), do nivel do personagem (nao vermelha: nivel da quest < nivel + WBOT_ROTA_VERMELHA), com os
-- pre-requisitos feitos e ainda nao feita. Vai ao NPC, aceita (mesmo caminho do "Take next quests") e a quest entra
-- marcada; o modo Quest faz e entrega; depois escolhe de novo (replaneja a cada quest, com o nivel novo).
WBOT_ROTA_K_MOB = 12         -- custo de cada mob/item (em unidades de distancia)
WBOT_ROTA_K_FIXO = 80        -- custo fixo por quest (falar, aceitar, entregar)
WBOT_ROTA_OUTRO_MAPA = 3000  -- custo de trocar de mapa
WBOT_ROTA_EXTRA = {[11] = 600, [1] = 200, [2] = 300}   -- scenario (entrar na cave), elite, myth
WBOT_ROTA_VERMELHA = 5       -- quest 5+ niveis acima = vermelha (mesma regra da janela T do oficial): fica fora
WBOT_ROTA_PULAR = 900        -- s sem tentar de novo uma quest que o NPC nao ofereceu

-- v1.128: NPC de quest que nao existe: WBOT_NPC_FALTA (sem spawn no oficial, wbot_rota_quests.py) ou visto ausente
-- no lugar (WBotNpcAus, gravado quando o bot chega ao ponto e o NPC nao esta la)
WBOT_NPC_AUS_ESPERA = 5      -- s no ponto sem ver o NPC = ausente

function WBOT_NpcAusente(tipo)
	tipo = tonumber(tipo)
	if tipo == nil or tipo == 0 then return false end
	if WBOT_NPC_FALTA and WBOT_NPC_FALTA[tipo] then return true end
	local lst = "," .. tostring(WBOT_GetCfg("WBotNpcAus") or "") .. ","
	return string.find(lst, "," .. tipo .. ",", 1, true) ~= nil
end

function WBOT_NpcAusenteMarcar(tipo, nome)
	tipo = tonumber(tipo)
	if tipo == nil or tipo == 0 or WBOT_NpcAusente(tipo) then return end
	local v = tostring(WBOT_GetCfg("WBotNpcAus") or "")
	WBOT_SetCfg("WBotNpcAus", (v == "" and "" or (v .. ",")) .. tipo)
	if WBOT_Log then pcall(WBOT_Log, "NPC missing " .. tipo .. " " .. tostring(nome)) end
end

-- v1.128: o NPC (tipo/nome) esta por perto?
function WBOT_NpcPresente(tipo, nome)
	if tipo and table.getn(WBOT_RotaObjs(tipo)) > 0 then return true end
	local base = WBOT_QNomeBase(nome)
	if uiAreaGetNearNpcList and base ~= "" then
		local _, lista = uiAreaGetNearNpcList()
		for _, v in ipairs(lista or {}) do
			local id, n, nx, ny = uiAreaGetNearNpcInfo(v)
			if id and (id == tipo or WBOT_QNomeBase(n) == base) and WBOT_QDist({0, nx, ny}) < 30 then return true end
		end
	end
	return false
end

-- v3.24: a rota e o botao "Start route" (antes uma caixa que tambem valia no Start quests)
function WBOT_RotaQLigado()
	return WBOT_QModo() == "rota"
end

function WBOT_RotaQPular(id, motivo)
	WBOT.rotaPular = WBOT.rotaPular or {}
	WBOT.rotaPular[id] = WBOT_Agora() + ((WBOT.rotaPergunta == id) and WBOT_ROTA_PERGUNTA_PULAR or WBOT_ROTA_PULAR)
	WBOT.rotaAtual = nil
	WBOT_Estado("Route: quest " .. id .. " skipped (" .. tostring(motivo) .. ")")
	if WBOT_Log then pcall(WBOT_Log, "ROUTE skip " .. id .. " " .. tostring(motivo)) end
end

function WBOT_RotaDist(c1, x1, y1, c2, x2, y2)
	if c1 ~= c2 then return WBOT_ROTA_OUTRO_MAPA end
	local dx, dy = x1 - x2, y1 - y2
	return math.sqrt(dx * dx + dy * dy)
end

-- v1.114: quests que o personagem PODE pegar agora, segundo o proprio jogo: a lista "Current Suitable Quests" da
-- janela T (uiTaskGetCanAcceptTaskInfo(0, EV_LIST_TASK_ALL, false)) traz um link por quest:
-- "task:locate?px=..&py=..&hint=<npc>&mapid=..&npcid=..&taskid=..". Devolve {[quest] = {mapa, x, y, nome, npc}} ou nil
-- (funcao ausente / lista vazia). A rota so escolhe quest que esteja aqui (antes ia atras de quest ja feita).
function WBOT_RotaQPodem()
	if uiTaskGetCanAcceptTaskInfo == nil then return nil end
	local ok, txt = pcall(uiTaskGetCanAcceptTaskInfo, 0, EV_LIST_TASK_ALL or 0, false)
	if not ok or type(txt) ~= "string" then return nil end
	txt = string.gsub(txt, "&amp;", "&")
	local r, n = {}, 0
	for l in WBOT_Itera(txt, 'hlink="String:(task:locate%?[^"]*)"') do
		local _, _, tid = string.find(l, "taskid=(%d+)")
		if tid then
			local _, _, px = string.find(l, "px=(%-?%d+)")
			local _, _, py = string.find(l, "py=(%-?%d+)")
			local _, _, mp = string.find(l, "mapid=(%d+)")
			local _, _, nid = string.find(l, "npcid=(%d+)")
			local _, _, hint = string.find(l, "hint=([^&]*)")
			r[tonumber(tid)] = {tonumber(mp), tonumber(px), tonumber(py), hint or "", tonumber(nid)}
			n = n + 1
		end
	end
	if n == 0 then return nil end
	return r, n
end

-- ===== v2.80 (pedido do usuario): na quest route, depois de aceitar uma quest, pega tambem as outras do MESMO MAPA
-- (v2.81: quem da, alvos e quem recebe no mapa em que estou). Ate WBOT_ROTA_LOTE quests por vez; depois o modo Quest
-- faz todas (a mais perto primeiro) e entrega.
WBOT_ROTA_LOTE = 4
-- v2.89 (log: o lote mandou o lider ao Hunter Hun, 478 de distancia; o prazo de 120 s acabou na chegada e a quest nao foi
-- pega): quem da a quest do lote tem de estar a ate WBOT_ROTA_LOTE_NPC de mim (alem de tudo na mesma zona)
WBOT_ROTA_LOTE_NPC = 40

-- ponto de referencia de uma quest da rota: 1o alvo, senao quem recebe
function WBOT_RotaQRef(id)
	local q = WBOT_QROTA and WBOT_QROTA[id]
	if q == nil then return nil end
	local al = q[9] or {}
	if al[1] then return {al[1], al[2], al[3]} end
	local e = WBOT_QROTA_NPC and WBOT_QROTA_NPC[q[8]]
	if e then return {e[2], e[3], e[4]} end
	return nil
end

-- v2.82: "mapa" = a zona do M (Green Scarp, Sky Village...: WBOT_ZONAS do map_zone), nao a cena (o continente inteiro e
-- a cena 1; a v2.81 mandou o Char11 de Green Scarp a Sky Village). Ponto dentro de mais de uma zona = a menor; fora de
-- todas (as zonas tem buracos entre si) = a mais perto ate WBOT_ZONA_FOLGA; senao a cena ("c<cena>").
WBOT_ZONA_FOLGA = 80
function WBOT_ZonaChave(c, x, y)
	if c == nil or x == nil or y == nil then return nil end
	local dentro, area, perto, dp = nil, nil, nil, nil
	for _, z in ipairs(WBOT_ZONAS or {}) do
		if z[2] == c then
			local x1, x2 = math.min(z[3], z[5]), math.max(z[3], z[5])
			local y1, y2 = math.min(z[4], z[6]), math.max(z[4], z[6])
			if x >= x1 and x <= x2 and y >= y1 and y <= y2 then
				local a = (x2 - x1) * (y2 - y1)
				if area == nil or a < area then dentro, area = z[1], a end
			else
				local dx = math.max(x1 - x, 0, x - x2)
				local dy = math.max(y1 - y, 0, y - y2)
				local d = math.sqrt(dx * dx + dy * dy)
				if dp == nil or d < dp then perto, dp = z[1], d end
			end
		end
	end
	if dentro then return "z" .. dentro end
	if perto and dp <= WBOT_ZONA_FOLGA then return "z" .. perto end
	return "c" .. c
end

-- a quest acontece toda na zona z? (quem da = a, os alvos e quem recebe)
function WBOT_RotaQNaZona(q, a, z)
	if z == nil or a == nil or WBOT_ZonaChave(a[2], a[3], a[4]) ~= z then return false end
	local e = WBOT_QROTA_NPC and WBOT_QROTA_NPC[q[8]]
	if e == nil or WBOT_ZonaChave(e[2], e[3], e[4]) ~= z then return false end
	local al = q[9] or {}
	for i = 1, table.getn(al), 4 do
		if WBOT_ZonaChave(al[i], al[i + 1], al[i + 2]) ~= z then return false end
	end
	return true
end

-- o lote so aceita quest com TUDO na zona (mapa do M) em que estou: quem da, os alvos e quem recebe
-- (v2.81, pedido do usuario: "pegar mais quests proximas = do mesmo mapa")
function WBOT_RotaQPerto(id, q, a, perto)
	local c, x, y = WBOT_Posicao()
	if c == nil or WBOT_RotaDist(c, x, y, a[2], a[3], a[4]) > WBOT_ROTA_LOTE_NPC then return false end   -- v2.89
	return WBOT_RotaQNaZona(q, a, WBOT_ZonaChave(c, x, y))
end

function WBOT_RotaQMais(agora, px)
	local lote = px.lote or {n = 1, ref = WBOT_RotaQRef(px.alvo), ids = {px.alvo}}
	if lote.n >= WBOT_ROTA_LOTE then return false end
	local id, q = WBOT_RotaQEscolher(agora, lote)
	if id == nil then
		if lote.n > 1 and WBOT_Log then pcall(WBOT_Log, "ROUTE batch of " .. lote.n .. " quests: " .. table.concat(lote.ids, ",")) end
		return false
	end
	local a = WBOT_QROTA_NPC[q[7]]
	local tipoNpc = q[7]
	local pg = WBOT.rotaPodem and WBOT.rotaPodem[id]
	if pg and pg[1] and pg[2] then
		a = {(pg[4] ~= "" and pg[4]) or (a and a[1]) or "NPC", pg[1], pg[2], pg[3]}
		if pg[5] and pg[5] > 0 then tipoNpc = pg[5] end
	end
	lote.n = lote.n + 1
	table.insert(lote.ids, id)
	WBOT.rotaAtual = id
	-- v2.89: o prazo conta a ida ate o NPC (antes 120 s fixos acabavam no caminho)
	local cc, cx, cy = WBOT_Posicao()
	local ida = (cc and WBOT_RotaDist(cc, cx, cy, a[2], a[3], a[4])) or 0
	WBOT.qProx = {npc = {a[2], a[3], a[4], a[1], tipoNpc}, ate = agora + 120 + math.min(ida, 3000) / 2, falas = 0,
		proxFalar = agora + 0.5, tentou = {}, alvo = id, lote = lote}
	WBOT_RotaQMostrar(string.format("%d lv%d %dxp (+%d near)", id, q[1], q[5], lote.n - 1))
	WBOT_Estado("Route: also taking a quest nearby from " .. a[1])
	if WBOT_Log then pcall(WBOT_Log, "ROUTE also take " .. id .. " (near, " .. lote.n .. " of " .. WBOT_ROTA_LOTE .. ") npc " .. a[1]) end
	return true
end

-- melhor quest agora: id, tabela, xp/custo (nil = nenhuma). v2.80: perto = so as quests do lote (WBOT_RotaQPerto)
-- v2.82: soZona = so quest toda na zona (mapa do M) em que estou
-- v2.273 (Char34, 28/12 15:15: entregou a 12 no Hunter Zhang e foi atras da 62 a 1980 de distancia com a 25 dele por
-- pegar): a lista "Current Suitable Quests" do jogo nem sempre traz tudo. Sem quest nesta zona, antes de ir longe
-- pergunta aos NPCs daqui (a ate WBOT_ROTA_PERGUNTA) que, pela tabela, tem quest para este personagem. "Nao ofereceu" =
-- nao pergunta de novo por WBOT_ROTA_PERGUNTA_PULAR s.
WBOT_ROTA_PERGUNTA = 300
WBOT_ROTA_PERGUNTA_PULAR = 3600
-- v3.17: quem da, quem recebe e os alvos ficam em lugar aonde da para ir (o bot ainda nao pega o voo das ilhas)?
function WBOT_RotaQChega(c, x, y, a, e, al)
	if not WBOT_Alcanca(c, x, y, a[2], a[3], a[4]) or not WBOT_Alcanca(c, x, y, e[2], e[3], e[4]) then return false end
	for i = 1, table.getn(al or {}), 4 do
		if not WBOT_Alcanca(c, x, y, al[i], al[i + 1], al[i + 2]) then return false end
	end
	return true
end

function WBOT_RotaQEscolher(agora, perto, soZona)
	if WBOT_QROTA == nil or WBOT_QROTA_NPC == nil then return nil end
	local lv = tonumber((uiGetMyInfo("Exp")))
	local c, x, y = uiWorldMap_GetSelfCurSceneInfo()
	if lv == nil or c == nil then return nil end
	local aceitas = {}
	for _, v in ipairs(WBOT_QLista()) do aceitas[v[1]] = true end
	WBOT.rotaPular = WBOT.rotaPular or {}
	local podem = WBOT_RotaQPodem()   -- v1.114: so o que o jogo diz que pode pegar
	WBOT.rotaPodem = podem
	local des = WBOT_TimeQuestLigado() and WBOT_SyncPapel(agora) and WBOT_TimeDesligadas(agora) or {}   -- v1.185
	local melhor, mq, ms = nil, nil, 0
	local lm, lq, ls = nil, nil, 0      -- v1.128: melhor so deste mapa
	local pm, pq, pd = nil, nil, WBOT_ROTA_PERGUNTA     -- v2.273: perto, fora da lista do jogo
	WBOT.rotaPergunta = nil
	local zonaAqui = WBOT_ZonaChave(c, x, y)   -- v2.82
	for id, q in pairs(WBOT_QROTA) do
		if not aceitas[id] and not des[id] and (podem == nil or podem[id] or (not perto and not soZona)) and (WBOT.rotaPular[id] or 0) <= agora and lv >= q[2] and lv <= q[3]
				and q[1] - lv <= WBOT_ROTA_ACIMA and WBOT_QNivelOk(id) ~= false and WBOT_QProxTipoOk(id) then
			local a, e = WBOT_QROTA_NPC[q[7]], WBOT_QROTA_NPC[q[8]]
			-- v1.114: NPC que da a quest = o da lista do jogo (posicao do servidor em que se esta)
			local pg = podem and podem[id]
			if pg and pg[1] and pg[2] then a = {(pg[4] ~= "" and pg[4]) or (a and a[1]) or "NPC", pg[1], pg[2], pg[3]} end
			if pg and WBOT_NpcAusente(pg[5]) then a = nil end   -- v1.128: NPC que nao existe
			if WBOT_NpcAusente(q[7]) or WBOT_NpcAusente(q[8]) then a = nil end
			if a and perto and not WBOT_RotaQPerto(id, q, a, perto) then a = nil end   -- v2.80
			-- v2.108: mapa sem caminho daqui (visto ao tentar ir)
			if a and e and (WBOT_MapaSemCaminho(c, a[2], agora) or WBOT_MapaSemCaminho(c, e[2], agora)) then a = nil end
			if a and e and not WBOT_RotaQChega(c, x, y, a, e, q[9]) then a = nil end   -- v3.17: ilhas do world2
			if a and e and (uiTaskIsFinished(id) ~= true or (WBOT_QRepetivel(id) and pg ~= nil)) then
				local ok = true
				for _, pre in ipairs(q[6]) do
					if uiTaskIsFinished(pre) ~= true then ok = false; break end
				end
				if ok then
					local custo = WBOT_ROTA_K_FIXO + (WBOT_ROTA_EXTRA[q[4]] or 0)
					custo = custo + WBOT_RotaDist(c, x, y, a[2], a[3], a[4])
					local pc, px, py = a[2], a[3], a[4]
					local al = q[9]
					for i = 1, table.getn(al), 4 do
						custo = custo + WBOT_RotaDist(pc, px, py, al[i], al[i + 1], al[i + 2]) + al[i + 3] * WBOT_ROTA_K_MOB
						pc, px, py = al[i], al[i + 1], al[i + 2]
					end
					custo = custo + WBOT_RotaDist(pc, px, py, e[2], e[3], e[4])
					local sc = q[5] / custo
					local fora = podem ~= nil and pg == nil
					if fora then
						local dn = WBOT_RotaDist(c, x, y, a[2], a[3], a[4])
						if dn < pd and WBOT_RotaQNaZona(q, a, zonaAqui) then pm, pq, pd = id, q, dn end
						sc = -1
					end
					if sc > ms then melhor, mq, ms = id, q, sc end
					-- v1.128: tudo neste mapa (quem da, alvos, quem recebe); v2.82: mapa = zona do M
					if WBOT_RotaQNaZona(q, a, zonaAqui) and sc > ls then lm, lq, ls = id, q, sc end
				end
			end
		end
	end
	-- v1.128 "Prefer current map"; v2.82 (pedido do usuario: "pega quest distante"): sempre a da zona em que estou
	-- primeiro; so sem nenhuma aqui vai a melhor de qualquer lugar
	if lm then melhor, mq, ms = lm, lq, ls
	elseif pm and not perto and not soZona then
		WBOT.rotaPergunta = pm
		return pm, pq, 0
	end
	if soZona then return lm, lq, ls end
	-- v1.114: nenhuma da tabela (ex.: quests do servidor que nao estao no oficial): a mais perto da lista do jogo
	if melhor == nil and podem and not perto then
		local md = nil
		for id, pg in pairs(podem) do
			if not aceitas[id] and not des[id] and (WBOT.rotaPular[id] or 0) <= agora and WBOT_QProxTipoOk(id) and pg[1] and pg[2]
					and not WBOT_MapaSemCaminho(c, pg[1], agora) and WBOT_Alcanca(c, x, y, pg[1], pg[2], pg[3])
					and not WBOT_NpcAusente(pg[5]) and WBOT_QNivelOk(id) == true then   -- v1.128; v1.158: nivel conhecido
				local dd = WBOT_RotaDist(c, x, y, pg[1], pg[2], pg[3])
				if md == nil or dd < md then
					md = dd
					melhor, mq = id, {0, 0, 99, WBOT_QTipoDe(id), 0, {}, pg[5] or 0, pg[5] or 0, {}}
				end
			end
		end
	end
	return melhor, mq, ms
end

-- tick (modo Quest sem quest marcada para fazer); true = cuidou
-- v2.273: quests aceitas e marcadas agora ({[id] = true})
function WBOT_RotaQMarcadas()
	local t = {}
	for _, v in ipairs(WBOT_QLista()) do
		if WBOT.qSel and WBOT.qSel[v[1]] then t[v[1]] = true end
	end
	return t
end

-- v2.273: indo longe pegar quest da rota e o jogador pegou / marcou outra: larga a ida e faz a marcada primeiro
function WBOT_RotaQLargar(agora, px)
	if px.marcadas == nil or px.sync or px.follow or px.id or px.esperaDialogo then return false end
	if WBOT_GetCfg("WBotQRotaSel") == "0" or agora < (px.proxMarc or 0) then return false end
	px.proxMarc = agora + 2
	for id in pairs(WBOT_RotaQMarcadas()) do
		if not px.marcadas[id] and ((WBOT.qPular or {})[id] or 0) <= agora and not WBOT_QObjBloqueado(id) then
			if WBOT_Log then pcall(WBOT_Log, "ROUTE trip to " .. tostring(px.npc[4]) .. " dropped: quest " .. id .. " was checked") end
			WBOT.qProx, WBOT.rotaAtual = nil, nil
			WBOT_IrFim()
			return true
		end
	end
	return false
end

function WBOT_RotaQ(agora, soZona)
	if not WBOT_RotaQLigado() or WBOT.qProx then return false end
	-- v1.119: membro do Sync segue o lider (nao escolhe quest propria)
	if WBOT_SyncLigado() or WBOT_TimeQuestLigado() then
		local papel, L = WBOT_SyncPapel(agora)
		if papel == "membro" and L then
			WBOT_Estado("Sync: waiting the leader's quest")
			return true
		end
	end
	local id, q = WBOT_RotaQEscolher(agora, nil, soZona)
	if id == nil then
		if soZona then return false end
		WBOT_RotaQMostrar(WBOT.rotaPodem and "none of the checked types" or "no quest for you")
		return false
	end
	local a = WBOT_QROTA_NPC[q[7]]
	local tipoNpc = q[7]
	local pg = WBOT.rotaPodem and WBOT.rotaPodem[id]   -- v1.114
	if pg and pg[1] and pg[2] then
		a = {(pg[4] ~= "" and pg[4]) or (a and a[1]) or "NPC", pg[1], pg[2], pg[3]}
		if pg[5] and pg[5] > 0 then tipoNpc = pg[5] end
	end
	WBOT.rotaAtual = id
	local cc, cx, cy = WBOT_Posicao()   -- v2.89: o prazo conta a ida ate o NPC
	local ida = (cc and WBOT_RotaDist(cc, cx, cy, a[2], a[3], a[4])) or 0
	WBOT.qProx = {npc = {a[2], a[3], a[4], a[1], tipoNpc}, ate = agora + 240 + math.min(ida, 3000) / 2, falas = 0, proxFalar = agora,
		tentou = {}, alvo = id, marcadas = WBOT_RotaQMarcadas()}
	WBOT_RotaQMostrar(string.format("%d lv%d %dxp", id, q[1], q[5]))
	WBOT_Estado("Route: going to " .. a[1])
	if WBOT_Log then pcall(WBOT_Log, "ROUTE next " .. id .. " lv " .. q[1] .. " xp " .. q[5] .. " npc " .. a[1] ..
		string.format(" (%d away%s)", ida, WBOT.rotaPergunta == id and ", not on the game list: asking" or "")) end
	return true
end

function WBOT_RotaQMostrar(txt)
	local lb = WBOT_QPainel and WBOT_QPainel() and SAPI.GetChild(WBOT_QPainel(), "lbQRota")
	if lb then lb:SetText("Next: " .. tostring(txt)) end
end

-- v2.84 (pedido do usuario): no NPC da rota, antes da quest escolhida, pega tambem as outras que ele oferece de UMA
-- VEZ SO ou DIARIAS (WBOT_QUNICA, sem reputacao); repetiveis sem restricao e de reputacao ficam de fora. Tambem fora:
-- zona ignorada, item no chao, nivel alto e tipo desmarcado na QUEST ROUTE.
function WBOT_QMesmoNpcOk(id, tx)
	if WBOT_QUNICA == nil or WBOT_QUNICA[id] == nil then return false end
	if WBOT_QZonaIgnorada(id) or WBOT_QObjBloqueado(id) or WBOT_QSoAmigo(id) then return false end
	if WBOT_QNivelOk(id) == false then return false end
	if WBOT_QCadeia(id) then return true end   -- v2.89
	return WBOT_QTipoMarcado(id, tx)
end

function WBOT_RotaQMesmoNpc(px, texto)
	for la in WBOT_Itera(texto, 'hlink="String:(task:TryAccept%?id=[^"]*)"') do
		local _, _, sid = string.find(la, "id=(%d+)")
		local id = tonumber(sid)
		if id and id ~= px.alvo and not px.tentou[id] and not WBOT_QAceitaJa(id) then
			local _, _, tx = string.find(texto, 'text="([^"]*)"[^>]-hlink="String:task:TryAccept%?id=' .. id .. '[^%d]')
			if tx == nil then _, _, tx = string.find(texto, 'text="([^"]*)"[^>]-hlink="String:task:TryAccept%?id=' .. id .. '"') end
			if WBOT_QMesmoNpcOk(id, tx) then
				px.tentou[id] = true
				px.id, px.idAte = id, WBOT_Agora() + WBOT_QPROX_ACEITAR
				WBOT.qNomes = WBOT.qNomes or {}
				WBOT.qNomes[id] = tx
				WBOT.qClicarLink = {link = la, quando = WBOT_Agora() + 0.3, tent = 0, texto = tx}
				WBOT_Estado("Route: also taking " .. tostring(tx or id) .. " (same NPC)")
				if WBOT_Log then pcall(WBOT_Log, string.format("ROUTE same NPC: take %d %s (%s)", id, tostring(tx),
					WBOT_QUNICA[id] == 2 and "daily" or "once")) end
				return true
			end
		end
	end
	return false
end

-- dialogo do NPC da rota: so a quest escolhida
function WBOT_RotaQDialogo(px, texto)
	if px.moon then WBOT_MoonDialogo(px, texto) end   -- v3.15
	if not px.sync and not px.moon and not WBOT_SouMembroTime() and WBOT_RotaQMesmoNpc(px, texto) then return true end   -- v2.84 (v2.88: nao no membro)
	local id = px.alvo
	local _, _, la = string.find(texto, 'hlink="String:(task:TryAccept%?id=' .. id .. '[^%d][^"]*)"')
	if la == nil then _, _, la = string.find(texto, 'hlink="String:(task:TryAccept%?id=' .. id .. ')"') end
	if la == nil then
		px.semAlvo = (px.semAlvo or 0) + 1
		if px.semAlvo >= 2 then
			if px.moon then WBOT_MoonNaoTem() else WBOT_RotaQPular(id, "not offered") end
			if px.follow and WBOT_FollowRecusa then WBOT_FollowRecusa(id) end   -- v2.140
			-- v2.93: com quest pronta por entregar (pode ser o pre-requisito) tenta de novo logo
			if px.sync and WBOT.syncPular then
				for _, v in ipairs(WBOT_QLista()) do
					if uiTaskCanFinishTask(v[1]) == true then WBOT.syncPular[id] = WBOT_Agora() + 20 end
				end
			end
			WBOT.qProx = nil
			WBOT.qEsconder = WBOT_Agora() + 0.3
		end
		return true
	end
	local _, _, tx = string.find(texto, 'text="([^"]*)"[^>]-hlink="String:task:TryAccept%?id=' .. id .. '[^%d]')
	if tx == nil then _, _, tx = string.find(texto, 'text="([^"]*)"[^>]-hlink="String:task:TryAccept%?id=' .. id .. '"') end
	px.id, px.idAte = id, WBOT_Agora() + WBOT_QPROX_ACEITAR
	WBOT.qNomes = WBOT.qNomes or {}
	WBOT.qNomes[id] = tx
	WBOT.qClicarLink = {link = la, quando = WBOT_Agora() + 0.3, tent = 0, texto = tx}
	WBOT_RotaQMostrar(tostring(tx or id))
	WBOT_Estado("Route: taking " .. tostring(tx or id))
	return true
end

-- v1.113: botao Play da secao QUEST ROUTE: liga a rota e o modo Quest mesmo sem quest marcada (o bot vai pegar as
-- quests sozinho); com o bot ligado, para
-- v2.5: a secao QUEST ROUTE e uma coluna fixa da pagina Quest (o minimizar da v1.129 saiu)

function WBOT_RotaPlay()
	local algum = false
	for _, k in ipairs({"WBotQPxS", "WBotQPxE", "WBotQPxM", "WBotQPxO"}) do
		if WBOT_GetCfg(k) == "1" then algum = true end
	end
	if not algum then
		WBOT_QRecusa("New quests: check at least one type (Common, Elite...)", "lbQRota")
		return
	end
	WBOT_QLigarDesligar(true)
end

-- ===== v3.12 (pedido do usuario): NPCs bloqueados pelo jogador (aba Quest, "BLOCKED NPCS") =====
-- Quest que um NPC bloqueado da ou recebe nunca e PEGA pelo bot (rota, "Next quests", mesmo NPC, time, Follow, repetir).
-- "Block target" = o NPC selecionado; "Block route" = para onde o bot vai agora: indo pegar quest = bloqueia o NPC; fazendo
-- ou entregando uma quest = desmarca essa quest. Quest ja aceita e marcada continua sendo feita. WBotQBloq = "tipo~nome;..."
function WBOT_QBloqLer()
	local v = WBOT_GetCfg("WBotQBloq") or ""
	local C = WBOT.qBloq
	if C and C.v == v then return C.l end
	local l = {}
	for t, n in WBOT_Itera(v, "(%d+)~([^;]*)") do table.insert(l, {tonumber(t), n}) end
	WBOT.qBloq = {v = v, l = l}
	return l
end

function WBOT_QBloqGravar(l)
	local p = {}
	for _, b in ipairs(l) do table.insert(p, b[1] .. "~" .. b[2]) end
	WBOT_SetCfg("WBotQBloq", table.concat(p, ";"))
	WBOT.qBloq = nil
	WBOT_QBloqDesenhar()
end

-- nome do bloqueio que vale para esse NPC, ou nil (com o tipo dos dois lados vale o tipo: ha NPCs com o mesmo nome)
function WBOT_QBloqTem(tipo, nome)
	for _, b in ipairs(WBOT_QBloqLer()) do
		if b[1] ~= 0 and tipo and tipo ~= 0 then
			if b[1] == tipo then return b[2] end
		elseif nome and WBOT_QNomeBase(nome) == WBOT_QNomeBase(b[2]) then return b[2] end
	end
	return nil
end

function WBOT_QBloqQuest(id)
	if id == nil or table.getn(WBOT_QBloqLer()) == 0 then return nil end
	local r, d, q = WBOT_QROTA and WBOT_QROTA[id], WBOT_QDADOR and WBOT_QDADOR[id], WBOT_QDADOS and WBOT_QDADOS[id]
	if r then
		for _, tp in ipairs({r[7], r[8]}) do
			local n = WBOT_QROTA_NPC and WBOT_QROTA_NPC[tp]
			local b = WBOT_QBloqTem(tp, n and n[1])
			if b then return b end
		end
	end
	return (d and WBOT_QBloqTem(d[1], d[2])) or (q and q.e and WBOT_QBloqTem(q.e[1], q.e[2])) or nil
end

-- tipo do NPC de quest com esse nome mais perto de mim (nas tabelas), ou nil
function WBOT_QBloqTipo(nome)
	local c, x, y = WBOT_Posicao()
	local base, melhor, md = WBOT_QNomeBase(nome), nil, nil
	local function ve(tp, n, nc, nx, ny)
		if tp == nil or n == nil or nc ~= c or x == nil or WBOT_QNomeBase(n) ~= base then return end
		local d = (nx - x) * (nx - x) + (ny - y) * (ny - y)
		if md == nil or d < md then melhor, md = tp, d end
	end
	for tp, n in pairs(WBOT_QROTA_NPC or {}) do ve(tp, n[1], n[2], n[3], n[4]) end
	for _, d in pairs(WBOT_QDADOR or {}) do ve(d[1], d[2], d[3], d[4], d[5]) end
	return melhor
end

function WBOT_QBloqPor(tipo, nome)
	nome = string.gsub(string.gsub(tostring(nome or ""), "[;~%c]", ""), "%s*%(.*$", "")
	if nome == "" then return false end
	if WBOT_QBloqTem(tipo, nome) then
		uiClientMsg("WBOT: " .. nome .. " is already blocked.", true)
		return false
	end
	local l = {}
	for _, b in ipairs(WBOT_QBloqLer()) do table.insert(l, b) end
	table.insert(l, {tonumber(tipo) or 0, nome})
	WBOT_QBloqGravar(l)
	uiClientMsg("WBOT: " .. nome .. " blocked, no more quests from this NPC.", true)
	if WBOT_Log then pcall(WBOT_Log, "QUEST NPC blocked: " .. nome .. " (" .. tostring(tipo) .. ")") end
	-- indo ate ele pegar quest: larga a ida
	local px = WBOT.qProx
	if px and px.npc and WBOT_QBloqTem(px.npc[5], px.npc[4]) then WBOT_QBloqLargar() end
	return true
end

function WBOT_QBloqLargar()
	local px = WBOT.qProx
	if px and px.alvo and not px.sync then WBOT_RotaQPular(px.alvo, "blocked by you") end
	WBOT.qProx, WBOT.rotaAtual, WBOT.qClicarLink, WBOT.qReaceitar = nil, nil, nil, nil
	if WBOT.follow then WBOT.follow.tele, WBOT.follow.plano, WBOT.follow.qDest = nil, nil, nil end
	WBOT.qIndo = nil
	WBOT_IrFim()
	local c, x, y = WBOT_Posicao()
	if WBOT.ligado and x then pcall(WBOT_Andar, "bloq:parar", c, x, y) end   -- o caminho ja pedido continuaria
	WBOT_Estado("Route blocked")
end

function WBOT_QBloqAlvo()
	local id, nome = WBOT_AlvoDoJogador()   -- o que o jogador selecionou, mesmo que o bot o tenha largado
	if id == nil or id == 0 or nome == nil or nome == "" then
		uiClientMsg("WBOT: select the NPC first, then click Block target.", true)
		return
	end
	local tipo = WBOT_QBloqTipo(nome)
	if tipo == nil and (WBOT_IdAmigo(id) or WBOT_BestFicha(nome) ~= nil) then
		uiClientMsg("WBOT: " .. tostring(nome) .. " is not a quest NPC.", true)
		return
	end
	WBOT_QBloqPor(tipo, nome)
end

function WBOT_QBloqRota()
	local px = WBOT.qProx or (WBOT.qReaceitar and WBOT.qReaceitar.npc and WBOT.qReaceitar)
	if WBOT.ligado and px and px.npc then
		local n = px.npc
		if not WBOT_QBloqPor(n[5] or WBOT_QBloqTipo(n[4]), n[4]) then WBOT_QBloqLargar() end
		return
	end
	local q = WBOT.ligado and WBOT.modoQuest and (WBOT.qEntregando or WBOT.qAtual)
	if type(q) ~= "number" then
		uiClientMsg("WBOT: the bot is not going to any quest now.", true)
		return
	end
	local nome = tostring((WBOT.qNomes or {})[q] or q)
	for _, v in ipairs(WBOT_QLista()) do if v[1] == q then nome = tostring(v[2] or nome) end end
	WBOT.qSel = WBOT.qSel or {}
	WBOT.qSel[q] = nil
	WBOT_QSalvarSelG()
	local des = WBOT_QDesCarregar()
	des[q] = true
	local p = {}
	for k in pairs(des) do table.insert(p, tostring(k)) end
	WBOT_SetCfg("WBotQDes", table.concat(p, ","))
	WBOT.qLutaAntes, WBOT.qAtual, WBOT.qNoPonto, WBOT.qProg, WBOT.qEntregando, WBOT.qConcluir = nil, nil, nil, nil, nil, nil
	WBOT_QBloqLargar()
	pcall(WBOT_QDesenhar)
	uiClientMsg("WBOT: quest " .. nome .. " unchecked, the bot will not go there.", true)
	if WBOT_Log then pcall(WBOT_Log, "QUEST " .. q .. " unchecked by Block route") end
end

WBOT_Q_BLOQ_LINHAS = 5
function WBOT_QBloqTirar(i)
	local l = {}
	local k = (WBOT.qBloqPag or 0) * WBOT_Q_BLOQ_LINHAS + i
	for j, b in ipairs(WBOT_QBloqLer()) do
		if j ~= k then table.insert(l, b) else uiClientMsg("WBOT: " .. b[2] .. " unblocked.", true) end
	end
	WBOT_QBloqGravar(l)
end

function WBOT_QBloqMais()
	WBOT.qBloqPag = (WBOT.qBloqPag or 0) + 1
	WBOT_QBloqDesenhar()
end

function WBOT_QBloqDesenhar()
	local l = WBOT_QBloqLer()
	local n = table.getn(l)
	local pags = math.max(1, math.ceil(n / WBOT_Q_BLOQ_LINHAS))
	if (WBOT.qBloqPag or 0) >= pags then WBOT.qBloqPag = 0 end
	local function v(nome, sim)
		local w = WBOT_QFilho(nome)
		if w then if sim then w:Show() else w:Hide() end end
		return w
	end
	for i = 1, WBOT_Q_BLOQ_LINHAS do
		local b = l[(WBOT.qBloqPag or 0) * WBOT_Q_BLOQ_LINHAS + i]
		local w = v("lbQBl" .. i, b ~= nil)
		if w and b then w:SetText(b[2]) end
		v("btQBl" .. i, b ~= nil)
	end
	v("lbQBlVazio", n == 0)
	local m = v("btQBlMais", pags > 1)
	if m then m:SetText("More " .. ((WBOT.qBloqPag or 0) + 1) .. "/" .. pags) end
end
