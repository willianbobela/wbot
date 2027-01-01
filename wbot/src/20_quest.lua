-- WBOT modulo 20_quest: Quests: painel, analise do texto, objetivo, entrega, modo Quest.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- v1.63: "Hunt point after quests". WBotQPonto = "mapa,x,y" (botao "Set here" = onde o personagem esta).
function WBOT_QPontoLer()
	local v = WBOT_GetCfg("WBotQPonto")
	if v == nil then return nil end
	local _, _, c, x, y = string.find(v, "^(%-?%d+),(%-?%d+),(%-?%d+)$")
	if c == nil then return nil end
	return {tonumber(c), tonumber(x), tonumber(y)}
end

-- v1.64: o ponto (por personagem, no cfg) aparece ao lado do Start; a caixa fica no painel Quest
function WBOT_QPontoMostrar()
	local f = WBOT_Form()
	if f == nil then return end
	local pq = SAPI.GetChild(f, "wbQuest")
	local cb = pq and SAPI.GetChild(pq, "cbQPonto")
	if cb then cb:SetChecked(WBOT_GetCfg("WBotQPontoOn") == "1") end
	local lb, lb2 = SAPI.GetChild(f, "lbQPontoXY"), SAPI.GetChild(f, "lbQPontoXY2")
	local p = WBOT_QPontoLer()
	if lb then
		if p then lb:SetText("map " .. p[1]) else lb:SetText("(no point)") end
	end
	if lb2 then
		if p then lb2:SetText(p[2] .. ", " .. p[3]) else lb2:SetText("") end
	end
end

-- "Set here": grava onde o personagem esta. Clicado de novo no mesmo lugar (ate 3) = apaga o ponto (o Start volta a
-- cacar onde o personagem estiver)
function WBOT_QPontoMarcar()
	local c, x, y = uiWorldMap_GetSelfCurSceneInfo()   -- (WBOT_Posicao e local e vem depois no arquivo)
	if c == nil or x == nil or y == nil then
		WBOT_Estado("Hunt point: position not available")
		return
	end
	local p = WBOT_QPontoLer()
	if p and p[1] == c and math.abs(p[2] - x) <= 3 and math.abs(p[3] - y) <= 3 then
		WBOT_SetCfg("WBotQPonto", "")
		WBOT_QPontoMostrar()
		WBOT_Estado("Hunt point cleared")
		return
	end
	WBOT_SetCfg("WBotQPonto", string.format("%d,%d,%d", c, math.floor(x), math.floor(y)))
	WBOT_QPontoMostrar()
	WBOT_Estado(string.format("Hunt point set: %d, %d", math.floor(x), math.floor(y)))
end

-- fim das quests com a caixa marcada e o ponto gravado: vira o bot normal (WBOT.ini = ponto; "Going back" anda ate
-- la e caca no raio). true = trocou
function WBOT_QPontoDepois()
	if WBOT_GetCfg("WBotQPontoOn") ~= "1" then return false end
	local p = WBOT_QPontoLer()
	if p == nil then return false end
	WBOT.modoQuest = false
	WBOT.qCave, WBOT.qCaveDentro, WBOT.qSair, WBOT.qRota, WBOT.semCaca = nil, nil, nil, nil, false
	WBOT.qEntregando, WBOT.qAlvoNome, WBOT.qAlvoNomes = nil, nil, nil
	WBOT.ini = {p[1], p[2], p[3]}
	WBOT.voltando, WBOT.voltaLuta, WBOT.proxAndar = true, false, 0
	if WBOT_IrFim then WBOT_IrFim() end
	WBOT_QBotoes()
	WBOT_Estado("Quests done: going to hunt point")
	return true
end

WBOT_Q_ATACADO = 4             -- s depois de perder HP que o bot ainda conta como "sendo atacado"
-- ===== Quests (painel "Quest", abaixo da janela) =====
-- Lista as quests aceitas (uiTaskGetTaskList, a mesma da janela T); o jogador marca quais o bot faz. "Start quests"
-- faz uma por vez, na ordem da lista:
--  * objetivo: o texto da quest (uiTaskGetTaskInfo(id).Detail.request) traz links "task:locate?px=&py=&hint=&mapid="
--    (o mesmo que o clique no link usa). Os links antes do cabecalho "Quest Notify Spot" (msg_task_finish_coor) sao
--    objetivos; o contador "(n/m)" da mesma linha diz se ja acabou. Itens de quest sem link usam QT_ITENS/QT_LOCAIS
--    (quest_trace_locais.lua, so no client 003). O bot vai ate o ponto (uiTaskActiveLocate) e caca ali dentro do raio,
--    so alvos com o nome do link (hint); depois de WBOT_Q_ERROS TABs sem achar, ataca qualquer um por 60 s.
--  * entrega: quando uiTaskCanFinishTask(id), vai ao NPC do link depois do cabecalho (ou QT_ENTREGA), fala com ele
--    (uiAreaGetNearNpcInfo -> uiUserHelpInteractiveByClassId), pega no dialogo o link "task:TryFinish?id=<id>" e
--    manda (uiPost); no dialogo de concluir (event_show_task_dialog) escolhe a 1a recompensa, se precisar, e conclui
--    (uiTaskFinishTask). Se o bot nao conseguir abrir o dialogo, o jogador pode clicar no NPC: o resto e automatico.
WBOT_Q_LINHAS = 15           -- quests mostradas no painel (v1.91: era 10, sem rolagem)
WBOT_Q_PERTO_NPC = 6         -- distancia que conta como "chegou" no NPC
WBOT_Q_ANDAR = 6             -- s entre um pedido de caminho e outro (se nao estiver andando)
WBOT_Q_FALAR = 1             -- s entre tentativas de abrir o dialogo do NPC (v1.65: era 3)
WBOT_Q_ERROS = 12            -- TABs seguidos sem achar o alvo da quest antes de aceitar qualquer monstro
WBOT_Q_PULAR = 60            -- s que uma quest sem objetivo conhecido fica de lado
-- v1.31: entre entregar e pegar de novo, uma volta aleatoria (pegar logo depois derrubava a conexao)
WBOT_Q_VOLTA_MIN, WBOT_Q_VOLTA_MAX = 15, 35    -- distancia da volta
WBOT_Q_PAUSA_MIN, WBOT_Q_PAUSA_MAX = 2, 6      -- s parado no fim da volta
WBOT_Q_REACEITAR = 120       -- s tentando pegar de novo uma quest de reputacao antes de desistir
WBOT_Q_SEM_PROGRESSO = 240   -- s cacando no alvo sem nenhum contador mudar: passa para a proxima quest marcada
WBOT_Q_SEM_PROGRESSO_MATANDO = 900   -- v2.47: matando mobs no ponto (item que cai por sorte), desiste so depois disto
WBOT_Q_SEM_CHEGAR = 12     -- v1.100: s sem chegar mais perto do ponto do link (a ate 2x o raio) = caca dali
-- v2.91 (log: o Elite Wolf King com muita gente batendo; o bot ficou sem progresso): quest de boss (elite/myth ou alvo
-- "Elite"/"King"/"Boss") desiste em WBOT_Q_SEM_PROGRESSO_BOSS s sem o contador mudar, sem a extensao das mortes (v2.47)
-- e mesmo sem outra quest marcada (a rota escolhe outra)
WBOT_Q_SEM_PROGRESSO_BOSS = 180
WBOT_Q_DEPOIS = 300          -- s que essa quest fica de lado (depois volta a ela)
WBOT_Q_COLETAR = 2.5         -- s entre cliques num objeto de quest (Chest etc.)

WBOT.qSel = nil              -- {[id] = true} quests marcadas
WBOT.qLinhas = {}            -- [linha do painel] = id

function WBOT_QPainel()
	local f = WBOT_Form()
	if f == nil then return nil end
	return SAPI.GetChild(f, "wbQuest")
end

function WBOT_QFilho(nome)
	local p = WBOT_QPainel()
	if p == nil then return nil end
	local w = SAPI.GetChild(p, nome)
	if w == nil then              -- v3.15: Quest > Filters
		local p2 = SAPI.GetChild(WBOT_Form(), "wbQuest2")
		w = p2 and SAPI.GetChild(p2, nome)
	end
	return w
end

function WBOT_QCarregarSel()
	WBOT.qSel = {}
	local s = WBOT_GetCfg("WBotQSel") or ""
	for id in WBOT_Itera(s, "(%d+)") do WBOT.qSel[tonumber(id)] = true end
end

function WBOT_QSalvarSel()
	local partes = {}
	for id, v in pairs(WBOT.qSel or {}) do
		if v then table.insert(partes, tostring(id)) end
	end
	WBOT_SetCfg("WBotQSel", table.concat(partes, ","))
end
function WBOT_QSalvarSelG() WBOT_QSalvarSel() end   -- v1.111

-- caixa "Repeat reputation quests" (WBotQRep): depois de entregar uma quest de reputacao que nao e diaria nem de uma
-- vez so (campo r da WBOT_QDADOS), volta a quem a da e pega de novo
-- linha da secao REPUTATION: o que o botao vai fazer
function WBOT_QRepDesenhar()
	local lb = WBOT_QFilho("lbQRepSt")
	if lb == nil then return end
	local m, a = {}, {}
	for _, v in ipairs(WBOT_QLista()) do
		if WBOT_QRepetivel(v[1]) then
			table.insert(a, tostring(v[2]))
			if WBOT.qSel and WBOT.qSel[v[1]] then table.insert(m, tostring(v[2])) end
		end
	end
	local l = m[1] and m or a
	local txt = table.concat(l, ", ")
	if string.len(txt) > 46 then txt = string.sub(txt, 1, 44) .. ".." end
	if txt == "" then txt = (WBOT_GetCfg("WBotQRepIds") or "") ~= "" and "None accepted: takes the last ones again" or "None accepted yet" end
	lb:SetText(txt)
end

function WBOT_QRepetir()
	if WBOT_QModo() == "rep" then return true end   -- v3.24: botao "Start reputation"
	return WBOT_GetCfg("WBotQRep") == "1"   -- v1.77: de volta, agora com cliques de verdade (v1.66-1.76 desligado)
end

function WBOT_QRepClique(self)
	WBOT_SetCfg("WBotQRep", self:getChecked() and "1" or "0")
end

-- caixa "Revive and keep trying" (WBotQRev): morreu no modo Quest -> revive e continua (WBOT_Tick)
function WBOT_QReviverLigado()
	return WBOT_GetCfg("WBotQRev") == "1"
end

-- caixa "Do all first, then deliver" (WBotQTodas): faz todas as marcadas e so depois entrega as completas
function WBOT_QTodasLigado()
	return WBOT_GetCfg("WBotQTodas") == "1"
end

function WBOT_QTodasClique(self)
	WBOT_SetCfg("WBotQTodas", self:getChecked() and "1" or "0")
end

function WBOT_QReviverClique(self)
	WBOT_SetCfg("WBotQRev", self:getChecked() and "1" or "0")
end

-- quests aceitas, na ordem da janela T: {{id, nome}, ...}
function WBOT_QLista()
	local r = {}
	local todas = uiTaskGetTaskList()
	if todas == nil then return r end
	for _, grupo in pairs(todas) do
		for _, t in ipairs(grupo) do
			if t["Id"] then table.insert(r, {tonumber(t["Id"]), tostring(t["Name"] or t["Id"])}) end
		end
	end
	return r
end

function WBOT_QDesenhar()
	WBOT_QCarregarSel()                 -- sempre: pode ser outro personagem
	local lista = WBOT_QLista()
	WBOT.qLinhas = {}
	local ini = 0                       -- v1.91: sem rolagem (15 linhas fixas)
	for i = 1, WBOT_Q_LINHAS do
		local cb, lb = WBOT_QFilho("cbQ" .. i), WBOT_QFilho("lbQ" .. i)
		local q = lista[i + ini]
		if q then
			WBOT.qLinhas[i] = q[1]
			local texto = q[2]
			if uiTaskCanFinishTask(q[1]) == true then texto = texto .. " (done)" end
			if lb then lb:SetText(texto); lb:Show() end
			if cb then cb:SetChecked(WBOT.qSel[q[1]] == true); cb:Show() end
		else
			if lb then lb:Hide() end
			if cb then cb:Hide() end
		end
	end
	local cr = WBOT_QFilho("cbQRep")
	if cr then cr:SetChecked(WBOT_QRepetir()) end
	local cv = WBOT_QFilho("cbQReviver")
	if cv then cv:SetChecked(WBOT_QReviverLigado()) end
	local ct = WBOT_QFilho("cbQTodas")
	if ct then ct:SetChecked(WBOT_QTodasLigado()) end
	local cl = WBOT_QFilho("cbQLider")   -- v2.221
	if cl then cl:SetChecked(WBOT_QLiderLigado()) end
	-- v1.49: CAVE
	for _, par in ipairs({{"cbQProx", "WBotQProx"}, {"cbQPxS", "WBotQPxS"}, {"cbQPxE", "WBotQPxE"}, {"cbQPxO", "WBotQPxO"}, {"cbQPxM", "WBotQPxM"}}) do
		local cb = WBOT_QFilho(par[1])   -- v1.111
		if cb then cb:SetChecked(WBOT_GetCfg(par[2]) == "1") end
	end
	pcall(WBOT_MoonDesenhar)   -- v3.15
	pcall(WBOT_QRepDesenhar)
	WBOT_QBotoes()
	local crs = WBOT_QFilho("cbQRotaSel")   -- v1.117 (marcada se nunca mexida)
	if crs then crs:SetChecked(WBOT_GetCfg("WBotQRotaSel") ~= "0") end
	local cz = WBOT_QFilho("cbQMontaZona")   -- v1.74 (marcada se nunca mexida)
	if cz then cz:SetChecked(WBOT_GetCfg("WBotQMontaZona") ~= "0") end
	WBOT_QPontoMostrar()   -- v1.63
	WBOT_QBloqDesenhar()   -- v3.12
	WBOT_QObjCarregar()   -- v2.134
	local ch = WBOT_Filho("cbCvHp")
	if ch then ch:SetChecked(WBOT_GetCfg("WBotCvHpOn") == "1") end
	local eh = WBOT_Filho("ebCvHp")
	if eh then
		local v = WBOT_GetCfg("WBotCvHp")
		if v == nil or v == "" then v = "60" end
		eh:SetText(v)
		WBOT.cvHpCarregado = true
	end
	local lv = WBOT_QFilho("lbQVazio")
	if lv then
		if table.getn(lista) == 0 then lv:Show() else lv:Hide() end
	end
end

function WBOT_QClique(self, i)
	local id = WBOT.qLinhas[i]
	if id == nil then return end
	if WBOT.qSel == nil then WBOT_QCarregarSel() end
	WBOT.qSel[id] = self:getChecked() and true or nil
	WBOT_QSalvarSel()
	-- v2.83: so o desmarcar CLICADO aqui vale para o time ignorar a quest (WBotQDes); antes qualquer quest aceita fora do
	-- bot (a mao, por outro caminho) contava como desmarcada e o time inteiro deixava de pega-la
	local des = WBOT_QDesCarregar()
	des[id] = (not self:getChecked()) and true or nil
	local partes = {}
	for q in pairs(des) do table.insert(partes, tostring(q)) end
	WBOT_SetCfg("WBotQDes", table.concat(partes, ","))
end

-- v2.83: quests que o jogador desmarcou no painel (clicando): {[id] = true}
function WBOT_QDesCarregar()
	local t = {}
	for id in WBOT_Itera(WBOT_GetCfg("WBotQDes") or "", "(%d+)") do t[tonumber(id)] = true end
	return t
end

-- v1.41: o painel Quest fica a direita da janela (antes ficava embaixo e saia da tela): ao lado do painel Ext. quando
-- ele esta aberto (x 494 no XML) e colado na janela quando o Ext. esta fechado (x 262). Posicao conferida pelo
-- uiGetWidgetRect e corrigida com MoveTo_Offset (se o client nao mover, fica no x do XML, ao lado do Ext.).
WBOT_Q_X_EXT, WBOT_Q_X_SO = 494, 262

function WBOT_QPosicionar()
	-- (sem efeito)   -- v2.3: a pagina tem lugar fixo na janela
end

function WBOT_QAlternar()
	WBOT_Pagina("quest")   -- v2.3: aba Quest
end

-- ----- leitura do texto da quest -----
function WBOT_QDesescapa(s)
	s = string.gsub(s, "&amp;", "&")
	s = string.gsub(s, "&lt;", "<")
	s = string.gsub(s, "&gt;", ">")
	s = string.gsub(s, "&quot;", '"')
	return s
end

-- linhas do texto rico: {{texto, link}, ...} (texto = todos os text="" da linha juntos; link = o 1o hlink)
function WBOT_QLinhas(rico)
	local r = {}
	if type(rico) ~= "string" then return r end
	for linha in WBOT_Itera(rico, "<Line>(.-)</Line>") do
		local textos = {}
		for t in WBOT_Itera(linha, 'text="([^"]*)"') do table.insert(textos, t) end
		local _, _, link = string.find(linha, 'hlink="([^"]*)"')
		table.insert(r, {WBOT_QDesescapa(table.concat(textos, "")), link and WBOT_QDesescapa(link)})
	end
	return r
end

-- link "task:locate?..." -> {mapid, x, y, hint}
function WBOT_QLocal(link)
	if link == nil or not string.find(link, "task:locate", 1, true) then return nil end
	local _, _, px = string.find(link, "px=(%-?%d+)")
	local _, _, py = string.find(link, "py=(%-?%d+)")
	local _, _, mapa = string.find(link, "mapid=(%-?%d+)")
	local _, _, hint = string.find(link, "hint=([^&]*)")
	if px == nil or py == nil then return nil end
	return {tonumber(mapa) or 0, tonumber(px), tonumber(py), hint or ""}
end

-- contador "(n/m)" da linha: true = completo, false = falta, nil = sem contador
function WBOT_QCompleto(texto)
	local _, _, n, m = string.find(texto or "", "(%d+)%s*/%s*(%d+)")
	if n == nil then return nil end
	return tonumber(n) >= tonumber(m)
end

function WBOT_QLimpa(s)
	s = string.gsub(s or "", "%[.-%]", "")
	s = string.gsub(s, "%(.-%)", "")
	s = string.gsub(s, "^%s+", "")
	return (string.gsub(s, "%s+$", ""))
end

-- {obj = {{mapid,x,y,nome}, ...} (so os que faltam), entrega = {mapid,x,y,nome} ou nil}
-- v2.49: quest sem alvo proprio -> {quests que dao o item, alvo (cena, x, y, nome)}
WBOT_QEXTRA = {[1338] = {quests = {1337, 1335}, alvo = {8, 78, -400, "Blaze Skull Marshal"}}}

function WBOT_QAnalisar(id)
	local r = {obj = {}, entrega = nil, nomes = {}, feitos = {}}
	local info = uiTaskGetTaskInfo(id)
	local d = info and info.Detail
	if d == nil then return r end
	local cab = uiLanString("msg_task_finish_coor")
	local cabL = cab and WBOT_QLimpa(cab)
	local linhas = WBOT_QLinhas((d["target"] or "") .. (d["request"] or ""))
	-- v1.44: o texto da quest vale primeiro (testes no client OFICIAL). Antes: todo link depois do cabecalho
	-- "Quest Notify Spot" contava como entrega, e no oficial esse cabecalho vem NO TOPO, entao os alvos com link
	-- ("Blade Ranger [-1072,-1430]") eram ignorados e o bot usava a WBOT_QDADOS (tabelas do NOSSO servidor, onde o
	-- mesmo ID pode ser outra quest). Agora: so o 1o link depois do cabecalho e a entrega; os outros sao alvos, na
	-- ordem do texto, cada um com o contador "n/m" da propria linha ou da linha de cima ("Kill Blade Ranger 0/10").
	local esperaEntrega = false
	local txtObj, txtNomes, temLinkAlvo = {}, {}, false
	local textoTodo = {}
	for k, l in ipairs(linhas) do
		table.insert(textoTodo, l[1])
		local t = WBOT_QLimpa(l[1])
		if cabL and t == cabL and l[2] == nil then
			esperaEntrega = true
		else
			local loc = WBOT_QLocal(l[2])
			if loc then
				if t ~= "" then loc[4] = t end
				if esperaEntrega then
					if r.entrega == nil then r.entrega = loc end
					esperaEntrega = false
				else
					temLinkAlvo = true
					local cc = WBOT_QCompleto(l[1])
					if cc == nil and k > 1 and linhas[k - 1][2] == nil then cc = WBOT_QCompleto(linhas[k - 1][1]) end
					if cc == nil and linhas[k + 1] and linhas[k + 1][2] == nil and not string.find(linhas[k + 1][1], "%a%a%a") then
						cc = WBOT_QCompleto(linhas[k + 1][1])
					end
					if cc ~= true then
						table.insert(txtObj, loc)
						if loc[4] ~= "" then table.insert(txtNomes, loc[4]) end
					elseif loc[4] ~= "" then
						table.insert(r.feitos, loc[4])   -- v1.68: alvo ja completo ("Kill Mobster 10/10")
					end
				end
			end
		end
	end
	textoTodo = table.concat(textoTodo, "\n")
	-- tabela gerada (WBOT_QDADOS): so vale se bater com o texto (todos os monstros/itens dela aparecem no texto; sem
	-- monstros/itens, o NPC de entrega). No client 003 bate; no oficial, ID de outra quest nao bate e e ignorada.
	local dqTab = WBOT_QDADOS and WBOT_QDADOS[id]
	local dqOk = false
	if dqTab then
		local tem, ok = false, true
		for _, m in ipairs(dqTab.m or {}) do
			tem = true
			if not string.find(textoTodo, m[2], 1, true) then ok = false end
		end
		for _, it in ipairs(dqTab.i or {}) do
			if it[2] ~= "" then
				tem = true
				if not string.find(textoTodo, it[2], 1, true) then ok = false end
			end
		end
		if not tem then ok = dqTab.e ~= nil and string.find(textoTodo, dqTab.e[2], 1, true) ~= nil end
		dqOk = ok
	end
	-- quest de reputacao (recompensa "... reputation 300 points"): para o "Repeat reputation quests" sem a tabela
	local repTxt = false
	for _, v in pairs(d) do
		if type(v) == "string" and string.find(v, "[Rr]eputation%s+%d+") then repTxt = true end
	end
	WBOT.qInfo = WBOT.qInfo or {}
	WBOT.qInfo[id] = {dqOk = dqOk, rep = repTxt}
	if temLinkAlvo then
		r.obj, r.nomes = txtObj, txtNomes
		-- objeto de quest (Chest etc.) pela tabela, quando ela bate com o texto
		if dqOk then
			for _, o in ipairs(r.obj) do
				for _, it in ipairs(dqTab.i or {}) do
					if it[9] == 1 and it[5] == o[4] then o[5], o[6] = it[4], true end
				end
			end
		end
	end
	-- client 003: itens de quest sem link (QT_ITENS -> QT_LOCAIS) e NPC de entrega (QT_ENTREGA)
	-- tabela gerada (WBOT_QDADOS, fim deste arquivo): monstros a matar e quem dropa os itens, com lugar; vale mais que os
	-- links (o client do Nimbus nao poe link nos alvos de "matar"). Matar: o contador "n/m" da linha com o nome do
	-- monstro diz se acabou; item: a quantidade na bolsa.
	local dq = dqOk and dqTab or nil
	if dq and not temLinkAlvo then
		local obj = {}
		for _, m in ipairs(dq.m or {}) do
			-- contador "n/m" na linha com o nome do monstro (ou na linha seguinte, se a do nome nao tiver)
			local falta = true
			for k, l in ipairs(linhas) do
				if string.find(l[1], m[2], 1, true) then
					local c = WBOT_QCompleto(l[1])
					if c == nil and linhas[k + 1] and not string.find(linhas[k + 1][1], "%a%a%a") then
						c = WBOT_QCompleto(linhas[k + 1][1])
					end
					if c == true then falta = false end
				end
			end
			if falta then
				table.insert(obj, {m[3], m[4], m[5], m[2]})
				table.insert(r.nomes, m[2])
			end
		end
		for _, it in ipairs(dq.i or {}) do
			-- v1.25: o contador "n/m" da linha com o nome do item vale mais (a bolsa nem sempre conta os itens de quest)
			local c = nil
			if it[2] ~= "" then
				for k, l in ipairs(linhas) do
					if string.find(l[1], it[2], 1, true) then
						local ck = WBOT_QCompleto(l[1])
						if ck == nil and linhas[k + 1] and not string.find(linhas[k + 1][1], "%a%a%a") then
							ck = WBOT_QCompleto(linhas[k + 1][1])
						end
						if ck ~= nil then c = ck end
					end
				end
			end
			if c == nil then
				local n = uiGetBagItemInfoByTableIndex and uiGetBagItemInfoByTableIndex(it[1])
				c = (n and n >= it[3]) and true or false
			end
			if not c then
				-- v1.26: quem da o item nao e monstro (Chest etc., coleta = 1): o bot clica nele em vez de cacar
				local coleta = it[9] == 1
				table.insert(obj, {it[6], it[7], it[8], it[5], it[4], coleta})
				if not coleta then table.insert(r.nomes, it[5]) end
			end
		end
		if table.getn(obj) > 0 or (dq.m or dq.i) then r.obj = obj end
	end
	if dq and dq.e then
		if r.entrega == nil then
			r.entrega = {dq.e[3], dq.e[4], dq.e[5], dq.e[2], dq.e[1]}
		elseif r.entrega[4] == dq.e[2] then
			r.entrega[5] = dq.e[1]            -- mesmo NPC: o tipo da tabela ajuda a falar com ele
		end
	end
	WBOT.qInfo[id].entrega = r.entrega
	if dq == nil and not temLinkAlvo and QT_ITENS and QT_ITENS[id] and QT_LOCAIS then
		for _, it in ipairs(QT_ITENS[id]) do
			local falta = true
			for _, l in ipairs(linhas) do
				if string.find(l[1], it[1], 1, true) and WBOT_QCompleto(l[1]) == true then falta = false end
			end
			local lc = QT_LOCAIS[it[2]]
			if falta and lc then table.insert(r.obj, {lc[1], lc[2], lc[3], ""}) end
		end
	end
	if r.entrega == nil and QT_ENTREGA and QT_ENTREGA[id] then
		local e = QT_ENTREGA[id]
		r.entrega = {e[2], e[3], e[4], e[1]}
	end
	return r
end

-- todos os contadores "n/m" do texto da quest + itens na bolsa: muda quando a quest anda
function WBOT_QAssinatura(id)
	local partes = {}
	local info = uiTaskGetTaskInfo(id)
	local d = info and info.Detail
	if d then
		for n in WBOT_Itera((d["target"] or "") .. (d["request"] or ""), "(%d+%s*/%s*%d+)") do table.insert(partes, n) end
	end
	local dq = WBOT_QDADOS and WBOT_QDADOS[id]
	if WBOT.qInfo and WBOT.qInfo[id] and not WBOT.qInfo[id].dqOk then dq = nil end
	for _, it in ipairs((dq and dq.i) or {}) do
		local n = uiGetBagItemInfoByTableIndex and uiGetBagItemInfoByTableIndex(it[1])
		table.insert(partes, tostring(n or 0))
	end
	return table.concat(partes, ",")
end

-- ----- andar e falar -----
function WBOT_QDist(loc)
	local c, x, y = WBOT_Posicao()
	if x == nil then return 99999 end
	local dx, dy = x - loc[2], y - loc[3]
	return math.sqrt(dx * dx + dy * dy)
end

function WBOT_QEntregaPerto(lista)
	local c = WBOT_Posicao()
	local melhor, nomeM, dm = nil, nil, nil
	local agora = WBOT_Agora()
	for _, v in ipairs(lista) do
		-- v2.109: a entrega que nao sai fica de lado (WBOT_QEntregaTrava): antes a entrega ignorava o qPular
		if WBOT.qSel[v[1]] and uiTaskCanFinishTask(v[1]) == true and (WBOT.qPular[v[1]] or 0) <= agora then
			if v[1] == WBOT.qEntregando then return v[1], v[2] end
			local a = WBOT_QAnalisar(v[1])
			local e = a and a.entrega
			local d = 1000000000
			if e then
				d = WBOT_QDist(e)
				if c and e[1] ~= c then d = d + 100000 end
				-- v1.99: NPC dentro de cave: dentro dela = a distancia de verdade; fora = por ultimo (as de fora antes)
				local ec, en = WBOT_QEntregaCave(e)
				if ec then
					if c == ec then d = WBOT_QDist({ec, en[3], en[4]}) else d = d + 200000 end
				end
			end
			if dm == nil or d < dm then melhor, nomeM, dm = v[1], v[2], d end
		end
	end
	return melhor, nomeM
end

-- v1.66: qual quest fazer, entre as marcadas que faltam (nao completas, nao postas de lado):
--   1) a atual (WBOT.qAtual), enquanto faltar: nao troca no meio da caca;
--   2) uma que ainda pede o mesmo mob que o bot estava matando (WBOT.qUltAlvo): aproveita o lugar e mata a maior
--      quantidade daquele mob antes de seguir (um abate conta para todas as quests que pedem o mob);
--   3) a do alvo mais perto do personagem (mesmo mapa antes de outro mapa; sem alvo conhecido por ultimo).
function WBOT_QFazerPerto(lista, agora)
	local c = WBOT_Posicao()
	local melhor, nomeM, dm = nil, nil, nil
	for _, v in ipairs(lista) do
		local id = v[1]
		if WBOT.qSel[id] and (WBOT.qPular[id] or 0) <= agora and uiTaskCanFinishTask(id) ~= true then
			if id == WBOT.qAtual then return id, v[2] end
			local a = WBOT_QAnalisar(id)
			local d = 1000000000
			local o = a and a.obj and a.obj[1]
			if o then
				d = WBOT_QDist(o)
				if c and o[1] ~= c then d = d + 100000 end
				if WBOT.qUltAlvo and WBOT.qUltAlvo ~= "" then
					for _, ob in ipairs(a.obj) do
						if ob[4] == WBOT.qUltAlvo then d = -1 end   -- mesmo mob: antes de todas
					end
				end
			end
			if dm == nil or d < dm then melhor, nomeM, dm = id, v[2], d end
		end
	end
	return melhor, nomeM
end

-- v2.53 (pedido do usuario): no modo Quest, para ir ao local usa as estacoes de teleporte quando encurtam o caminho
-- e, se o melhor caminho passa por Stone City, o Stone City Return Charm / Guild Token (teclas da secao Follow do
-- painel Team). Mesmo planejador e mesmas rotinas do Follow (WBOT_FollowPlano / WBOT_FollowTele /
-- WBOT_FollowStoneCity) com o destino da quest no lugar do seguido. WBotQTele = "0" desliga.
-- v2.219 (usuario: "ao clicar pra ir na cave, o player esta indo a pe, sem utilizar transport fay"): de Stone City a
-- entrada da Snake Cave a Transport Fay (32 -> 75) economiza 93 de 499 e o minimo era 150 (o do Follow, que persegue
-- alguem que anda). Destino fixo (cave, quest, loja): basta WBOT_Q_TELE_GANHO. loc.ganho = outro minimo.
WBOT_Q_TELE_GANHO = 30
function WBOT_QViagem(agora, loc, aPe)
	if aPe or WBOT_GetCfg("WBotQTele") == "0" or loc == nil or loc[1] == nil then return false end
	local c, x, y = WBOT_Posicao()
	if c == nil or x == nil then return false end
	WBOT.follow = WBOT.follow or {}
	local F = WBOT.follow
	F.ruim = F.ruim or {}
	local dist = 99999
	if c == loc[1] then dist = math.sqrt((x - loc[2]) * (x - loc[2]) + (y - loc[3]) * (y - loc[3])) end
	local chave = loc[1] .. ":" .. math.floor(loc[2]) .. ":" .. math.floor(loc[3])
	if F.qDest ~= chave then
		F.qDest = chave
		F.tele, F.plano, F.planoProx, F.scProx, F.volta = nil, nil, 0, 0, nil
	end
	local m = {c = loc[1], x = loc[2], y = loc[3], nome = tostring(loc[4] or "quest target")}
	if dist > WBOT_FOLLOW_TELE_MIN then pcall(WBOT_EcoVigia, agora, c, x, y, loc[1]) end   -- v2.220
	-- v3.17 (Char 30/12 20:27: ja em Moon Dragon, o bot insistia no teleporte planejado em Rattan e o levou embora):
	-- troquei de mapa ou de lugar sem ser pela estacao planejada = o plano velho nao vale
	local T, U = F.tele, F.qVi
	if T and T.cIni then
		local ep = WBOT_ESTACOES[T.para]
		local naChegada = ep and c == ep[1] and math.abs(x - ep[2]) + math.abs(y - ep[3]) < 40
		if not naChegada and (c ~= T.cIni or (U and U[1] == c and agora - U[4] < 5 and math.abs(x - U[2]) + math.abs(y - U[3]) > 120)) then
			if WBOT_Log then pcall(WBOT_Log, string.format("QUEST travel: I am at %d %d,%d now, dropping the old plan (station %d->%d)", c, math.floor(x), math.floor(y), T.de, T.para)) end
			F.tele, F.plano, F.planoProx = nil, nil, 0
			WBOT_IrFim()
			WBOT.qIndo = nil
		end
	end
	F.qVi = {c, x, y, agora}
	WBOT.qViagemDentro = true
	WBOT.viagemQuest = true
	local ok, r = pcall(function()
		if WBOT_FollowStoneCity(agora, F, m, c, x, y, dist) then return true end
		if WBOT_FollowScMontar(agora, F) then return true end
		local function planejar()
			if F.tele == nil and dist > WBOT_FOLLOW_TELE_MIN and agora >= (F.planoProx or 0) then
				F.planoProx = agora + WBOT_FOLLOW_PLANO
				local p = WBOT_FollowPlano(c, x, y, m.c, m.x, m.y, WBOT_MeuNivel(), F.ruim, agora,
					loc.ganho or WBOT_Q_TELE_GANHO)
				if p then
					F.tele = {de = p.de, para = p.para, ini = agora, cIni = c}
					F.alvoViagem = {m.c, m.x, m.y}
					if WBOT_Log then pcall(WBOT_Log, string.format("QUEST travel to %s: station %d->%d cost %d (walk %s)",
						m.nome, p.de, p.para, math.floor(p.custo), tostring(p.direto and math.floor(p.direto)))) end
				elseif WBOT_TerrVale(c) then F.planoProx = agora + 10   -- v3.17: a conta andando e mais cara
				end
			end
		end
		planejar()
		if F.tele then
			if WBOT_FollowTele(agora, F, c, x, y) then return true end
			-- v2.227 (usuario: "vai ate o centro da vila, fica parado e depois volta pro teleport pra pegar a proxima
			-- estacao"): chegou de uma estacao e ainda falta outra = planeja na hora e fala com a Fay dali mesmo; antes
			-- pedia o caminho direto ate a cave por 1 s e tinha de voltar. So na ida a cave (cave run)
			if WBOT.viagemTerreno and F.tele == nil then
				planejar()
				local dl = F.tele and uiGetglobal("layWorld.frmDialogerEx")
				if dl and dl:getVisible() then dl:Hide() end      -- dialogo da estacao anterior: abre o desta ja
				if F.tele and WBOT_FollowTele(agora, F, c, x, y) then return true end
			end
		end
		return false
	end)
	WBOT.qViagemDentro = false
	WBOT.viagemQuest = nil
	if not ok and WBOT_Log then pcall(WBOT_Log, "QUEST travel error: " .. tostring(r)) end
	return ok and r
end

-- v2.108 (print do usuario: "Failed to auto-path [Belvedere (50,-389)->Moon Dragon Village(1413,1325)]" sem parar; a
-- quest route mandou o Char11 a Flower Faerie (quest 2568) em outro continente, sem teleporte do nivel dele, e o prazo
-- da ida era de 18 min): indo a outro mapa sem teleporte, WBOT_Q_MAPA_PRESO s sem sair do lugar = nao ha caminho
-- daqui para esse mapa (WBOT.mapaSemCaminho por WBOT_Q_MAPA_SEM s): a quest da rota e pulada e a quest atual fica de lado.
WBOT_Q_MAPA_PRESO = 20
WBOT_Q_MAPA_SEM = 1800

function WBOT_MapaSemCaminho(c, tc, agora)
	if c == nil or tc == nil or c == tc or WBOT.mapaSemCaminho == nil then return false end
	return (WBOT.mapaSemCaminho[c .. ">" .. tc] or 0) > agora
end

function WBOT_QMapaPreso(agora, loc)
	local c, x, y = WBOT_Posicao()
	if c == nil or x == nil or loc[1] == nil or c == loc[1] then WBOT.qMapaIr = nil; return false end
	local chave = c .. ">" .. loc[1]
	local M = WBOT.qMapaIr
	if M == nil or M.chave ~= chave or math.abs(x - M.x) + math.abs(y - M.y) > 3 then
		WBOT.qMapaIr = {chave = chave, x = x, y = y, desde = agora}
		return false
	end
	if agora - M.desde < WBOT_Q_MAPA_PRESO then return false end
	WBOT.qMapaIr = nil
	WBOT.mapaSemCaminho = WBOT.mapaSemCaminho or {}
	WBOT.mapaSemCaminho[chave] = agora + WBOT_Q_MAPA_SEM
	if WBOT_Log then pcall(WBOT_Log, string.format("QUEST no way from map %d to map %d (%s): did not move in %d s",
		c, loc[1], tostring(loc[4]), WBOT_Q_MAPA_PRESO)) end
	WBOT_IrFim()
	if WBOT.qProx and WBOT.qProx.alvo then
		WBOT_RotaQPular(WBOT.qProx.alvo, "no way to map " .. loc[1])
		WBOT.qProx = nil
	elseif WBOT.qAtual then
		WBOT.qPular[WBOT.qAtual] = agora + WBOT_Q_DEPOIS
		WBOT.qMotivo = "No way to map " .. loc[1] .. ", quest set aside"
		WBOT_Estado(WBOT.qMotivo)
		WBOT.qAtual, WBOT.qEntregando = nil, nil
	end
	return true
end

function WBOT_QIr(agora, loc, aPe)
	if not WBOT.qViagemDentro and WBOT_QViagem(agora, loc, aPe) then WBOT.qMapaIr = nil; return "travel" end
	if WBOT_QMapaPreso(agora, loc) then return "stuck" end
	-- v2.266 (Char21 presa 2 min na Fay de Tiger Mountain, com o lider ja dentro da cave): quem vai a entrada da Rattan Cave
	-- (seguindo, quest) tambem usa o atalho
	if not WBOT.qViagemDentro and WBOT_AtalhoPara(agora, loc) then WBOT.qIndo = nil; return "shortcut" end
	-- v2.241 (Char18/06/09 em 339,101 indo pegar a 476): na Guild Demesne a reta bate na parede: vai pelo A*
	if loc[1] == WBOT_GQ_CENA and WBOT_Posicao() == WBOT_GQ_CENA and WBOT_AstarIr(agora, "gq", loc[1], loc[2], loc[3], true) ~= "sem" then
		return "A*"
	end
	local chave = "q:" .. loc[1] .. ":" .. loc[2] .. ":" .. loc[3]
	if WBOT.qIndo ~= chave then        -- destino novo (ou o modo Quest zerou o qIndo): comeca de novo
		WBOT.qIndo = chave
		WBOT_IrFim()
		-- v1.74: "Mount in the same area" desmarcada + alvo na mesma zona = vai a pe
		-- v2.17: aPe = quem chamou pede a pe (coleta: pontos perto um do outro)
		WBOT.qIrAPe = aPe or (WBOT_GetCfg("WBotQMontaZona") == "0" and WBOT_MesmaZona(loc))
	end
	return WBOT_Ir(agora, chave, function()
		-- auto path do jogo com o nome (WBOT_Andar cai no uiWorldMap_AutoWalk se o client nao tiver o auto path)
		WBOT_Fila(function() WBOT_Andar("quest:ir", loc[1], loc[2], loc[3], loc[4]) end)
	end)
end

-- NPC perto com esse nome -> id de tipo (lista da area, a mesma da janela "NPCs por perto")
function WBOT_QNpcPerto(nome)
	if uiAreaGetNearNpcList == nil then return nil end
	local _, lista = uiAreaGetNearNpcList()
	if lista == nil then return nil end
	local melhor, md = nil, 99999
	for _, v in ipairs(lista) do
		local id, n, x, y = uiAreaGetNearNpcInfo(v)
		if id and n == nome then
			local d = WBOT_QDist({0, x, y})
			if d < md then melhor, md = id, d end
		end
	end
	return melhor
end

-- v2.95 (print do usuario: parado na frente do Wounded Panda sem entregar): o ponto do NPC nos dados (Coor do npc.dat
-- ou link da quest) pode nao ser onde ele nasce (Wounded Panda: 326,164 na beira do lago; spawn 332,157). Com o NPC a
-- vista na lista da area (mesmo tipo ou nome, a ate WBOT_Q_NPC_AJUSTE do ponto), usa a posicao real dele.
WBOT_Q_NPC_AJUSTE = 40
function WBOT_QNpcAjustar(loc)
	if loc == nil or uiAreaGetNearNpcList == nil then return loc end
	local c = WBOT_Posicao()
	if c == nil or loc[1] == nil or c ~= loc[1] then return loc end
	local _, lista = uiAreaGetNearNpcList()
	if lista == nil then return loc end
	local base = WBOT_QNomeBase(loc[4])
	local bx, by, md = nil, nil, WBOT_Q_NPC_AJUSTE
	for _, v in ipairs(lista) do
		local id, n, x, y = uiAreaGetNearNpcInfo(v)
		if id and x and y and ((loc[5] ~= nil and id == loc[5]) or (base ~= "" and WBOT_QNomeBase(n) == base)) then
			local dx, dy = x - loc[2], y - loc[3]
			local d = math.sqrt(dx * dx + dy * dy)
			if d <= md then bx, by, md = x, y, d end
		end
	end
	if bx and (bx ~= loc[2] or by ~= loc[3]) then
		local ch = tostring(loc[4]) .. ":" .. bx .. ":" .. by     -- v2.183: uma vez por NPC (era a cada segundo)
		WBOT.qNpcLogados = WBOT.qNpcLogados or {}
		if WBOT_Log and md > 2 and not WBOT.qNpcLogados[ch] then
			WBOT.qNpcLogados[ch] = true
			pcall(WBOT_Log, string.format("QUEST npc %s: data %d,%d, seen at %d,%d", tostring(loc[4]), loc[2], loc[3], bx, by)) end
		loc[2], loc[3] = bx, by
	end
	return loc
end

-- v1.110: nome sem o "(right-click me)" etc. (o link da quest pode vir cortado ou diferente)
function WBOT_QNomeBase(n)
	n = string.lower(tostring(n or ""))
	n = string.gsub(n, "%s*%(.*$", "")
	n = string.gsub(n, "^%s+", "")
	n = string.gsub(n, "%s+$", "")
	return n
end

-- v1.110: todos os tipos de NPC da area com esse nome (ex.: "Talisman Fairy (right-click me)" = 5038 e 5378, e so o
-- 5038 recebe a Birth Gift 822) + o tipo da tabela
function WBOT_QNpcTipos(nome, tipoTabela)
	local r, visto = {}, {}
	local base = WBOT_QNomeBase(nome)
	if uiAreaGetNearNpcList then
		local _, lista = uiAreaGetNearNpcList()
		for _, v in ipairs(lista or {}) do
			local id, n = uiAreaGetNearNpcInfo(v)
			if id and not visto[id] and (n == nome or (base ~= "" and WBOT_QNomeBase(n) == base)) then
				visto[id] = true
				table.insert(r, id)
			end
		end
	end
	if tipoTabela and not visto[tipoTabela] then table.insert(r, tipoTabela) end
	return r
end

-- v1.110: em rodizio pelos tipos com esse nome; a cada 2a tentativa, pacote de interacao pelo id do objeto (WBOTI, =
-- clique direito no NPC; o que abriu a saida da cave na v1.98)
function WBOT_QFalar(agora, nome, tipoTabela)
	if agora < (WBOT.qProxFalar or 0) then return end   -- v2.22: cave run nao inicia o campo (erro na Fantasy Palace)
	WBOT.qProxFalar = agora + WBOT_Q_FALAR
	WBOT.qTentativas = (WBOT.qTentativas or 0) + 1
	local k = WBOT.qTentativas
	local tipos = WBOT_QNpcTipos(nome, tipoTabela)
	local n = table.getn(tipos)
	if n == 0 then
		local tipo = WBOT_QNpcPerto(nome)
		if tipo then tipos, n = {tipo}, 1 end
	end
	if n == 0 then return end
	local volta = math.floor((k - 1) / 2)
	if k - 2 * math.floor(k / 2) == 0 then
		local ids = {}
		for _, t in ipairs(tipos) do
			for _, oid in ipairs(WBOT_RotaObjs(t)) do table.insert(ids, oid) end
		end
		local ni = table.getn(ids)
		if ni > 0 then
			local oid = ids[volta - ni * math.floor(volta / ni) + 1]
			WBOT_Fila(function()
				pcall(WBOT_AlvoSet, oid)
				uiSendTestEvent("WBOTI" .. oid)
			end, WBOT_ESPERA_DIALOGO)
			return
		end
	end
	local tipo = tipos[volta - n * math.floor(volta / n) + 1]
	if uiUserHelpInteractiveByClassId then WBOT_Fila(function() uiUserHelpInteractiveByClassId(tipo) end, WBOT_ESPERA_DIALOGO) end
end

-- v2.91: quest de boss = tipo elite/myth ou alvo com nome de chefe (o boss que todo mundo disputa)
function WBOT_QEhBoss(q, o)
	local tp = WBOT_QTipoDe and WBOT_QTipoDe(q)
	if tp == 1 or tp == 2 then return true end
	local n = o and o[4]
	if type(n) ~= "string" then return false end
	if string.find(n, "Elite") ~= nil or string.find(n, " King") ~= nil or string.find(n, "Boss") ~= nil then return true end
	-- v2.140 (log do Char25: 11 mortes no Callet Head Young Stand-in, quest 179, e a vigia nao pegou pelo nome): a ficha
	-- do Bestiary marca boss (DropType 2/5/6/8)
	local f = WBOT_BestFicha and WBOT_BestFicha(n, nil)
	return f ~= nil and f[7] == 1
end

-- v2.140 (log do Char25: morreu 11 vezes em 25 min no mesmo boss de quest): morrer WBOT_Q_MORTES_MAX vezes na mesma
-- quest em WBOT_Q_MORTES_JANELA s = quest de lado por WBOT_Q_MORTES_DEPOIS s (o time, que segue o lider, vai junto);
-- o alvo que me matou fica ignorado o mesmo tempo. Chamado uma vez por morte (90_tick).
WBOT_Q_MORTES_MAX = 2
WBOT_Q_MORTES_JANELA = 600
WBOT_Q_MORTES_DEPOIS = 1800
function WBOT_QMorreu(agora)
	if not WBOT.modoQuest then return end
	local q = WBOT.qAtual
	if q == nil then return end
	WBOT.qMortes = WBOT.qMortes or {}
	local l = WBOT.qMortes[q] or {}
	local nova = {}
	for _, t in ipairs(l) do if agora - t < WBOT_Q_MORTES_JANELA then table.insert(nova, t) end end
	table.insert(nova, agora)
	WBOT.qMortes[q] = nova
	local tid, tnome = WBOT_AlvoInfo()
	if WBOT_Log then pcall(WBOT_Log, string.format("QUEST died on quest %d (%d in %d s), target %s", q, table.getn(nova),
		WBOT_Q_MORTES_JANELA, tostring(tnome))) end
	if table.getn(nova) < WBOT_Q_MORTES_MAX then return end
	WBOT.qMortes[q] = nil
	WBOT.qPular = WBOT.qPular or {}
	WBOT.qPular[q] = agora + WBOT_Q_MORTES_DEPOIS
	if WBOT.rotaPular then WBOT.rotaPular[q] = agora + WBOT_Q_MORTES_DEPOIS end
	if tid and tid ~= 0 then
		WBOT.ignorados = WBOT.ignorados or WBOT_TabId()
		WBOT.ignorados[tid] = agora + WBOT_Q_MORTES_DEPOIS
	end
	WBOT.qMotivo = "Died " .. table.getn(nova) .. " times on this quest, next quest"
	WBOT.qLutaAntes, WBOT.qAtual, WBOT.qNoPonto, WBOT.qProg, WBOT.qBossProg = nil, nil, nil, nil, nil
	if WBOT_Log then pcall(WBOT_Log, string.format("QUEST %d set aside for %d s: died %d times (target %s)", q,
		WBOT_Q_MORTES_DEPOIS, table.getn(nova), tostring(tnome))) end
	pcall(uiClientMsg, "WBOT: quest " .. q .. " set aside (died " .. table.getn(nova) .. " times).", true)
end

function WBOT_QAceitaJa(id)
	for _, v in ipairs(WBOT_QLista()) do
		if v[1] == id then return true end
	end
	return false
end

-- v1.128: quest repetivel sem ser de reputacao (once 0, nao diaria; WBOT_QREPETE)
function WBOT_QRepetivel(id)
	if WBOT_QREPETE ~= nil and WBOT_QREPETE[id] ~= nil then return true end
	-- v2.113: reputacao tambem se pega de novo (once 0, nao diaria)
	local d = WBOT_QDADOR and WBOT_QDADOR[id]
	return d ~= nil and d[6] == 1
end

-- v2.113: quem da a quest = {cena, x, y, nome, tipo}: dados da rota; senao WBOT_QDADOR (todas as quests,
-- inclusive reputacao/diarias, que ficam fora da rota e o time nao achava)
-- v2.224: Stone of Sword 4561 (quests de guilda) nao tem spawn nas tabelas (vem do guild_building.csv, Guild Demesne);
-- sem isto quem segue via "accepted quest 476" e nao sabia onde pegar (log do Char21, 22/12)
WBOT_Q_PEDRA_GUILDA = {[475] = 1, [476] = 1, [477] = 1, [478] = 1, [479] = 1, [480] = 1, [481] = 1, [482] = 1, [495] = 1,
	[496] = 1, [497] = 1, [898] = 1, [899] = 1}
function WBOT_QDadorLoc(q)
	if WBOT_Q_PEDRA_GUILDA[q] then return {9, 384, 77, "Stone of Sword", 4561} end
	if WBOT_QBloqQuest(q) then return nil end   -- v3.12: NPC bloqueado pelo jogador
	local r = WBOT_QROTA and WBOT_QROTA[q]
	local n = r and WBOT_QROTA_NPC and WBOT_QROTA_NPC[r[7]]
	if n then return {n[2], n[3], n[4], n[1], r[7]} end
	local d = WBOT_QDADOR and WBOT_QDADOR[q] or (WBOT_QREPETE and WBOT_QREPETE[q])      -- v3.24: repetiveis
	if d then return {d[3], d[4], d[5], d[2], d[1]} end
	return nil
end

-- eventos (do wtWBotTick): dialogo do NPC e dialogo de concluir
function WBOT_QEvento(event, arg)
	if event == "event_update_task" then
		local p = WBOT_QPainel()
		if p and p:getVisible() then WBOT_QDesenhar() end
		return
	end
	if WBOT_GqEvento(event, arg) then return end     -- v2.223: Stone of Sword / Janitor
	if WBOT_HellEvento(event, arg) then return end   -- v2.205: dialogos da aba Hell Print
	local fv = (WBOT.followViagem or 0) > WBOT_Agora()   -- v1.166: Follow entrando/saindo de cave
	local fq = (WBOT.followQAte or 0) > WBOT_Agora()   -- v2.94: Follow pegando/entregando as quests do lider
	-- v2.104: a resposta do servidor pode vir depois dos 2 s (fila ocupada): entregando/pegando no Follow tambem vale
	if not fq and not WBOT.modoQuest and WBOT_FollowQLigado and WBOT_FollowQLigado()
			and (WBOT.qEntregando or WBOT.qConcluir or (WBOT.qProx and WBOT.qProx.follow)) then fq = true end
	local ov = WBOT.vem ~= nil or (WBOT.ordemViaja or 0) > WBOT_Agora()   -- v2.235: Come / Sell / Mail com o bot parado
	if not (WBOT.ligado or ov) or not (WBOT.modoQuest or WBOT.caveRun or WBOT.huntIr or fv or fq) or arg == nil then return end   -- v1.149: cave run
	if event == "event_interactive_with_npc" then
		local texto = arg[2]
		if type(texto) ~= "string" then return end
		texto = string.gsub(texto, "&amp;", "&")
		if WBOT_FollowDialogo(texto) then return end   -- v1.168: estacao do Follow
		-- v1.93: rota da cave: falar com o chefe (links NpcDialog:Step2 / NpcDialog:Ready, nessa ordem de preferencia) e
		-- transporte da Snake Head Witch (1o link com "traffic" ou "Station")
		local rf = WBOT.qRotaFala
		if rf and WBOT_Agora() < rf.ate then
			for _, nome in ipairs(rf.links) do
				local _, _, l = string.find(texto, 'hlink="String:(NpcDialog:' .. nome .. '[^"]*)"')
				if l then
					WBOT_Fila(function() uiPost(l) end, WBOT_ESPERA_DIALOGO)
					WBOT.qEsconder = WBOT_Agora() + 0.3
					WBOT_Estado("Cave: " .. nome)
					if WBOT_Log then pcall(WBOT_Log, "CAVE talk " .. tostring(rf.ac and rf.ac.nome) .. ": click " .. l) end
					-- v2.214: conversou = clicou no ultimo passo (Ready quando ha dois)
					if rf.R and nome == rf.links[table.getn(rf.links)] then rf.R.conversou = WBOT_Agora() end
					return
				end
			end
		end
		local rt = WBOT.qRotaTransp
		if rt and WBOT_Agora() < rt.ate then
			if WBOT_QPassaDialogo(texto) then return end   -- v1.165
			-- v2.30: transporte com links preferidos (Devil Realm: teleportes em Lua NpcDialog:traffic1, pilares
			-- NpcDialog:pilar2 = plataforma, Wuhua Guide do Ding Yin NpcDialog:chuansong): o 1o da lista que aparecer
			for _, nome in ipairs(rt.links or {}) do
				local _, _, l = string.find(texto, 'hlink="String:(NpcDialog:' .. nome .. '[^"]*)"')
				if l then
					WBOT_Fila(function() uiPost(l) end, WBOT_ESPERA_DIALOGO)
					WBOT.qRotaTransp = nil
					WBOT.qEsconder = WBOT_Agora() + 0.3
					WBOT_Estado("Cave: transport (" .. nome .. ")")
					return
				end
			end
			for l in WBOT_Itera(texto, 'hlink="String:([^"]*)"') do
				local ll = string.lower(l)
				if string.find(ll, "traffic", 1, true) or string.find(ll, "station", 1, true) then
					if rt.A and string.find(l, "NpcDialog:", 1, true) then rt.A.linkLua = l end   -- v2.214 (Nimbus)
					if WBOT_Log then pcall(WBOT_Log, "TRANSPORT dialog click " .. l) end
					WBOT_Fila(function() uiPost(l) end, WBOT_ESPERA_DIALOGO)
					WBOT.qRotaTransp = nil
					WBOT.qEsconder = WBOT_Agora() + 0.3
					WBOT_Estado("Cave: transport")
					return
				end
			end
		end
		-- v1.45: entrar na cave da quest: o link "String:RequestIntoEctype:...?id=<cave>" do dialogo do NPC de entrada
		if WBOT.qCave then
			for l in WBOT_Itera(texto, 'hlink="String:(RequestIntoEctype[^"]*)"') do
				local _, _, idc = string.find(l, "id=(%d+)")
				if tonumber(idc) == WBOT.qCave then
					WBOT_CaveLinkGuardar(WBOT.qCave, l)   -- v1.60: proximas tentativas mandam o link direto
					if WBOT_CaveEntrando(WBOT_Agora()) == WBOT.qCave then return end   -- v3.13: o WBOT_CaveRunEntrar clica
					if WBOT.caveRun then WBOT.caveTent = (WBOT.caveTent or 0) + 1 end   -- v2.229: conta as recusas
					WBOT_Fila(function() uiPost(l) end, WBOT_ESPERA_DIALOGO)
					WBOT.qEsconder = WBOT_Agora() + 0.3
					WBOT_Estado("Entering cave")
					return
				end
			end
		end
		-- v1.46: sair da cave: o link "String:RequestLeaveEctype:...?id=<cave>" do NPC de saida
		if WBOT.qSair then
			for l in WBOT_Itera(texto, 'hlink="String:(RequestLeaveEctype[^"]*)"') do
				local _, _, idc = string.find(l, "id=(%d+)")
				if idc == nil or tonumber(idc) == WBOT.qSair then
					WBOT_Fila(function() uiPost(l) end, WBOT_ESPERA_DIALOGO)
					WBOT.qEsconder = WBOT_Agora() + 0.3
					WBOT_Estado("Leaving cave")
					return
				end
			end
		end
		if WBOT_QDueloDialogo(texto) then return end   -- v1.116: duelo
		if WBOT_QProxDialogo(texto) then return end   -- v1.111: pegar proximas quests
		-- pegar de novo (Repeat reputation quests): link "task:TryAccept?id=.." em "Quests could be accepted"
		local ra = WBOT.qReaceitar
		if ra then
			local _, _, la = string.find(texto, 'hlink="String:(task:TryAccept%?id=' .. ra.id .. '[^%d][^"]*)"')
			if la == nil then _, _, la = string.find(texto, 'hlink="String:(task:TryAccept%?id=' .. ra.id .. ')"') end
			if la then
				-- v1.77: clique de verdade no link (o uiPost aqui derrubava o client no oficial); o dialogo ja esta aberto
				WBOT.qClicarLink = {link = la, quando = WBOT_Agora() + 0.3, tent = 0}   -- v1.83: era 0.6
				-- v1.78: o texto que aparece no link ("Sky Village Crisis"): o uiFindHyperLinkRectInEditBox procura por ele
				local _, _, tx = string.find(texto, 'text="([^"]*)"[^>]-hlink="String:task:TryAccept%?id=' .. ra.id .. '[^%d]')
				if tx == nil then _, _, tx = string.find(texto, 'text="([^"]*)"[^>]-hlink="String:task:TryAccept%?id=' .. ra.id .. '"') end
				WBOT.qClicarLink.texto = tx
				WBOT_Estado("Accepting quest again")
			end
			return
		end
		local q = WBOT.qEntregando
		if q == nil then return end
		local _, _, link = string.find(texto, 'hlink="String:(task:TryFinish%?id=' .. q .. '[^%d][^"]*)"')
		if link == nil then _, _, link = string.find(texto, 'hlink="String:(task:TryFinish%?id=' .. q .. ')"') end
		WBOT_QEntregaDialogo(q, texto, link)   -- v2.109: o dialogo abriu (com ou sem o link de entrega)
		if link then
			WBOT_Fila(function() uiPost(link) end, WBOT_ESPERA_DIALOGO)
			local _, _, obj = string.find(link, "npc=(%d+)")
			WBOT.qNpcObj = obj and {tonumber(obj), WBOT.qEntregando} or nil
			WBOT.qEsconder = WBOT_Agora() + 0.3
			WBOT.qFimPostou = WBOT_Agora()   -- v2.104: o Follow nao fala de novo com o NPC enquanto espera a resposta
			WBOT_Estado("Delivering quest")
		end
	elseif event == "event_show_task_dialog" then
		local qp = WBOT.qPassa   -- v1.165: entrega/aceite no NPC do transporte da cave
		if qp and tonumber(arg[2]) == qp.id and arg[1] == EV_TASK_DLG_TRYFINISH and qp.tipo == "fim" then
			WBOT.qConcluir = {qp.id, WBOT_Agora() + 0.17}
			qp.espera = WBOT_Agora() + 6
		elseif qp and tonumber(arg[2]) == qp.id and arg[1] == EV_TASK_DLG_TRYACCEPT and qp.tipo == "aceitar" then
			WBOT.qAceitar = {qp.id, WBOT_Agora() + 0.3}
			qp.espera = WBOT_Agora() + 3
		elseif arg[1] == EV_TASK_DLG_TRYFINISH and WBOT.qEntregando and tonumber(arg[2]) == WBOT.qEntregando then
			WBOT.qConcluir = {WBOT.qEntregando, WBOT_Agora() + 0.17}   -- v1.65: era 0.5
		elseif arg[1] == EV_TASK_DLG_TRYACCEPT and WBOT.qReaceitar and tonumber(arg[2]) == WBOT.qReaceitar.id then
			WBOT.qAceitar = {WBOT.qReaceitar.id, WBOT_Agora() + 0.3}   -- v1.83: era 0.5
		elseif arg[1] == EV_TASK_DLG_TRYACCEPT and WBOT.qProx and WBOT.qProx.id and tonumber(arg[2]) == WBOT.qProx.id then
			WBOT.qAceitar = {WBOT.qProx.id, WBOT_Agora() + 0.3}   -- v1.111
		end
	end
end

-- v2.109 (log do Char30: 5h30 em "Click Coward Aborigine to deliver" com a quest 86 pronta; o time inteiro esperando):
-- a entrega nao tinha limite. Perto do NPC sem entregar por WBOT_Q_ENTREGA_MAX s = a quest fica de lado
-- WBOT_Q_ENTREGA_DEPOIS s e o log diz se o dialogo abriu e quais links ele trouxe.
WBOT_Q_ENTREGA_MAX = 120
WBOT_Q_ACEITE_CLIQUES = 5
WBOT_Q_ACEITE_ESPERA = 2.5
WBOT_Q_ENTREGA_DEPOIS = 900

function WBOT_QEntregaReg(q, agora)
	WBOT.qEntregaT = WBOT.qEntregaT or {}
	local T = WBOT.qEntregaT[q]
	if T == nil or agora - (T.visto or 0) > 30 then
		T = {ini = agora, dialogos = 0, semLink = 0}
		WBOT.qEntregaT[q] = T
	end
	T.visto = agora
	return T
end

-- event_interactive_with_npc durante a entrega
function WBOT_QEntregaDialogo(q, texto, link)
	local T = WBOT_QEntregaReg(q, WBOT_Agora())
	T.dialogos = T.dialogos + 1
	if link then return end
	T.semLink = T.semLink + 1
	local ls = {}
	for l in WBOT_Itera(texto, 'hlink="String:([^"]*)"') do
		table.insert(ls, l)
		if table.getn(ls) >= 8 then break end
	end
	T.links = table.concat(ls, " | ")
	if T.semLink == 1 and WBOT_Log then
		pcall(WBOT_Log, string.format("QUEST deliver %d: the NPC dialog has no TryFinish link for it; links: %s",
			q, T.links ~= "" and T.links or "(none)"))
	end
end

-- true = a quest foi posta de lado (o tick ja cuidou)
function WBOT_QEntregaTrava(agora, q, e, nome)
	local T = WBOT_QEntregaReg(q, agora)
	if agora - T.ini < WBOT_Q_ENTREGA_MAX then return false end
	local motivo
	if T.dialogos == 0 then
		motivo = "the NPC dialog never opened"
	elseif T.semLink > 0 then
		motivo = "the NPC does not offer the delivery (no TryFinish link)"
	else
		motivo = "the game did not finish it (bag full?)"
	end
	if WBOT_Log then
		pcall(WBOT_Log, string.format("QUEST %d %s: not delivered to %s in %d s (%d tries, %d dialogs): %s; set aside %d s",
			q, tostring(nome), tostring(e[4]), WBOT_Q_ENTREGA_MAX, WBOT.qTentativas or 0, T.dialogos, motivo,
			WBOT_Q_ENTREGA_DEPOIS))
	end
	WBOT.qEntregaT[q] = nil
	WBOT.qPular[q] = agora + WBOT_Q_ENTREGA_DEPOIS
	WBOT.qMotivo = "Cannot deliver " .. tostring(nome) .. ": " .. motivo
	if uiClientMsg then pcall(uiClientMsg, "WBOT: " .. WBOT.qMotivo, true) end
	WBOT.qEntregando, WBOT.qTentativas, WBOT.qAtual = nil, 0, nil
	WBOT_QEsconde("layWorld.frmDialogerEx")
	WBOT_QEsconde("layWorld.frmTaskEx")
	WBOT_Estado(WBOT.qMotivo)
	return true
end

function WBOT_QEsconde(nome)
	local f = uiGetglobal(nome)
	if f and f:getVisible() then f:Hide() end
end

function WBOT_QConcluir(agora)
	local c = WBOT.qConcluir
	if c == nil or agora < c[2] then return false end
	WBOT.qConcluir = nil
	local q = c[1]
	local info = uiTaskGetTaskInfo(q)
	local escolhe = info and info.NeedSelectReward == true
	WBOT.qFimOk = nil
	-- v1.89: Monk e Assassin nao pegam a opcao que da mana (WBOT_QRECOMP, do oficial); os outros, a 1a
	local idx, outro = 0, 1
	local _, party = uiGetMyInfo("Role")
	local tab = WBOT_QRECOMP and WBOT_QRECOMP[q]
	if tab and (party == EV_PARTY_FM or party == EV_PARTY_QC) then
		for i, m in ipairs(tab) do
			if m == 0 then idx = i - 1; break end
		end
		outro = idx
	end
	if escolhe then WBOT_Fila(function() uiTaskSelectRewardItem(idx) end, WBOT_ESPERA_DIALOGO) end
	WBOT_Fila(function() WBOT.qFimOk = uiTaskFinishTask(q) end, WBOT_ESPERA_ENTREGA)
	if escolhe then
		WBOT_Fila(function()
			if WBOT.qFimOk == false then uiTaskSelectRewardItem(outro) else WBOT.proxAcao = WBOT_Agora() end
		end, WBOT_ESPERA_DIALOGO)
		WBOT_Fila(function()
			if WBOT.qFimOk == false then WBOT.qFimOk = uiTaskFinishTask(q) else WBOT.proxAcao = WBOT_Agora() end
		end, WBOT_ESPERA_ENTREGA)
	end
	WBOT_Fila(function() WBOT_QDepoisConcluir(q) end, 0)
	return true
end

function WBOT_QDepoisConcluir(q)
	local agora = WBOT_Agora()
	local ok = WBOT.qFimOk
	WBOT_QEsconde("layWorld.frmTaskEx")
	WBOT_QEsconde("layWorld.frmDialogerEx")
	WBOT.qEntregando, WBOT.qTentativas = nil, 0
	WBOT_Estado(ok == false and "Finish failed (reward?)" or "Quest finished")
	if ok ~= false then pcall(WBOT_MoonEntregou, q) end   -- v3.15
	-- v1.44: quem da a quest de novo: a tabela (quando bate com o texto) ou, no oficial, o NPC de entrega do texto se a
	-- recompensa for de reputacao. npc = {mapa, x, y, nome, tipo} (antes ia o formato da tabela {tipo, nome, mapa, x, y}
	-- e a distancia era calculada com o nome no lugar do x)
	local dq = WBOT_QDADOS and WBOT_QDADOS[q]
	local info = WBOT.qInfo and WBOT.qInfo[q]
	local npcRep = nil
	if dq and dq.r and (info == nil or info.dqOk) then
		npcRep = {dq.r[3], dq.r[4], dq.r[5], dq.r[2], dq.r[1]}
	elseif info and info.rep and info.entrega then
		local e = info.entrega
		npcRep = {e[1], e[2], e[3], e[4], e[5]}
	elseif WBOT_QREPETE and WBOT_QREPETE[q] and not WBOT_NpcAusente(WBOT_QREPETE[q][1]) then
		-- v1.128: repetivel sem ser de reputacao (once 0, nao diaria): pega de novo com quem da
		local r = WBOT_QREPETE[q]
		npcRep = {r[3], r[4], r[5], r[2], r[1]}
	end
	-- v1.81: "Enhance after a quest (not rep.)": quest entregue que nao e de reputacao
	local ehRep = (info and info.rep) or (dq and dq.r ~= nil)
	if ok ~= false and not ehRep and WBOT_GetCfg("WBotEncQuest") == "1" and WBOT_EncForcar then
		WBOT_EncForcar("after a quest")
	end
	-- v1.111: "Take next quests": volta a falar com quem recebeu a quest
	if (WBOT.followQAte or 0) > agora then npcRep = nil end   -- v2.94: no Follow so o que o lider faz
	if npcRep and WBOT_QBloqTem(npcRep[5], npcRep[4]) then npcRep = nil end   -- v3.12
	if ok ~= false and WBOT_QProxLigado() and not (npcRep and WBOT_QRepetir()) then
		local e = (info and info.entrega) or nil
		if e == nil and dq and dq.e then e = {dq.e[3], dq.e[4], dq.e[5], dq.e[2], dq.e[1]} end
		if e then WBOT_QProxComecar({e[1], e[2], e[3], e[4], e[5]}) end
	end
	if ok ~= false and npcRep and WBOT_QRepetir() then
		WBOT.qReaceitar = {id = q, npc = npcRep, ate = agora + WBOT_Q_REACEITAR, posts = 0, proxPost = agora + 1}
		-- v1.21: quem recebe e quem da sao o mesmo NPC: pede a quest direto, com o objeto do NPC do link da entrega
		-- (o dialogo nao reabre pelo tipo logo depois de entregar)
		local no = WBOT.qNpcObj
		-- v1.31: sem o pedido direto (TryAccept com o objeto do NPC sem dialogo aberto); so pelo dialogo
		-- if no and no[2] == q and dq.e and dq.e[1] == dq.r[1] then WBOT.qReaceitar.obj = no[1] end
		WBOT.qProxFalar = agora + 1.5      -- deixa o servidor tirar a quest da lista antes de falar de novo
	end
	return true
end

function WBOT_QEstaAceita(id)
	for _, v in ipairs(WBOT_QLista()) do
		if v[1] == id then return true end
	end
	return false
end

-- centro do link do dialogo do NPC (layWorld.frmDialogerEx.edtdialogerTest) ou nil
function WBOT_QLinkCentro(link, nome, texto)
	local f = uiGetglobal("layWorld.frmDialogerEx")
	if f == nil or not f:getVisible() or uiFindHyperLinkRectInEditBox == nil then return nil end
	local ed = SAPI.GetChild(f, "edtdialogerTest")
	if ed == nil then return nil end
	for _, chave in ipairs({texto or "", link, "String:" .. link, nome or "", (string.gsub(link, "&", "&amp;"))}) do
		if chave and chave ~= "" then
			local ok, l, t, r, b, achou = pcall(uiFindHyperLinkRectInEditBox, ed, chave)
			if ok and achou and l and r and t and b then return (l + r) / 2, (t + b) / 2 end
		end
	end
	return nil
end

function WBOT_QReaceitar(agora)
	-- v1.77: aceitar de novo = cliques de verdade (uiPost/uiTaskAcceptTask derrubavam o client no oficial):
	-- 1) clique no link da quest no dialogo do NPC; 2) clique no botao de aceitar da janela da quest (frmTaskEx.btAction)
	local cl = WBOT.qClicarLink
	if cl and agora >= cl.quando then
		local x, y = WBOT_QLinkCentro(cl.link, WBOT.qNomes and WBOT.qReaceitar and WBOT.qNomes[WBOT.qReaceitar.id], cl.texto)
		cl.tent = cl.tent + 1
		if x then
			WBOT_ClicarUI(x, y)
			WBOT.qClicarLink = nil
			WBOT_Estado("Clicking the quest link")
		elseif cl.tent >= 1 then   -- v1.83: era 3 (no oficial a busca nunca acha)
			-- v1.79: o uiFindHyperLinkRectInEditBox nao acha o link no oficial (nem pelo texto). Abre a janela da quest
			-- pelo mesmo tratador que o jogo roda no clique de um link do dialogo (o Accept continua com clique real)
			WBOT.qClicarLink = nil
			local f = uiGetglobal("layWorld.frmDialogerEx")
			local ed = f and SAPI.GetChild(f, "edtdialogerTest")
			if ed and layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink then
				pcall(layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink, ed, 0, cl.link)
				WBOT_Estado("Opening the quest (dialog link)")
			else
				WBOT_Estado("Quest link not found in the dialog")
			end
		else
			cl.quando = agora + 0.5
		end
		return true
	end
	local re = WBOT.qAceiteRe
	if re and agora >= re[2] then
		WBOT.qAceiteRe = nil
		local f = uiGetglobal("layWorld.frmTaskEx")
		if WBOT.qAceitar == nil and f and f:getVisible() == true and not WBOT_QAceitaJa(re[1]) then
			WBOT_Log("QUEST " .. re[1] .. ": Accept did not answer, clicking again (" .. re[3] .. ")")
			WBOT.qAceitar = {re[1], agora, re[3]}
		end
	end
	local a = WBOT.qAceitar
	if a and agora >= a[2] then
		WBOT.qAceitar = nil
		local f = uiGetglobal("layWorld.frmTaskEx")
		local bt = f and f:getVisible() and SAPI.GetChild(f, "btAction")
		if bt then
			local x, y, w, h = uiGetWidgetRect(bt)
			if x and w then
				WBOT_ClicarUI(x + w / 2, y + h / 2)
				WBOT_Estado("Clicking Accept")
				-- v2.277: o clique pode se perder: com a janela ainda aberta e a quest fora da lista, clica de novo
				local n = a[3] or 1
				WBOT.qViuAceite = WBOT.qViuAceite or {}
				WBOT.qViuAceite[a[1]] = agora
				if n < WBOT_Q_ACEITE_CLIQUES then
					WBOT.qAceiteRe = {a[1], agora + WBOT_Q_ACEITE_ESPERA, n + 1}
					local px = WBOT.qProx
					if px and px.idAte then px.idAte = math.max(px.idAte, agora + WBOT_Q_ACEITE_ESPERA + 4) end
				end
			end
		end
		return true
	end
	local r = WBOT.qReaceitar
	if r == nil then return false end
	local aceita = WBOT_QEstaAceita(r.id)
	if not aceita then r.saiu = true end           -- so conta "aceitou de novo" depois de a quest sair da lista
	if r.saiu and aceita then
		WBOT.qReaceitar, WBOT.qTentativas = nil, 0
		WBOT.qAtual, WBOT.qNoPonto = nil, nil      -- comeca a quest do zero (volta ao 1o alvo)
		WBOT.qEsconder = agora + 0.3
		WBOT_Estado("Quest accepted again")
		return true
	end
	if agora >= r.ate then
		WBOT.qReaceitar, WBOT.qTentativas = nil, 0
		WBOT_Estado("Could not accept again: " .. r.npc[4])
		return false
	end
	if r.saiu and not r.voltaFeita then
		-- v1.82: sem a volta da v1.31 (andar para longe, parar e voltar): a queda vinha do aceitar pela funcao, e o
		-- Accept agora e clique real. So fecha os dialogos e fala com o NPC de novo
		WBOT_QEsconde("layWorld.frmTaskEx")
		WBOT_QEsconde("layWorld.frmDialogerEx")
		r.voltaFeita = true
		r.ate = agora + WBOT_Q_REACEITAR
		WBOT.qTentativas, WBOT.qProxFalar = 0, agora + 0.2   -- v1.83: era 0.5
	end
	-- depois da volta: fala com o NPC normalmente; o pedido direto (objeto do NPC) so se o dialogo nao abrir
	if r.obj and r.saiu and r.posts < 3 and (WBOT.qTentativas or 0) > 4 then
		if agora >= r.proxPost then
			r.posts, r.proxPost = r.posts + 1, agora + 3
			local pedido = "task:TryAccept?id=" .. r.id .. "&npc=" .. r.obj
			WBOT_Fila(function() uiPost(pedido) end, WBOT_ESPERA_DIALOGO)
		end
		WBOT_Estado("Accepting quest again")
		return true
	end
	if not r.saiu then
		WBOT_Estado("Waiting quest to leave the list")
		return true
	end
	if WBOT_QSairCave(agora, r.npc[1], r.npc[2], r.npc[3]) then return true end   -- v1.46
	WBOT_QNpcAjustar(r.npc)   -- v2.95
	local d = WBOT_QDist(r.npc)
	if d > WBOT_Q_PERTO_NPC then
		WBOT_QIr(agora, r.npc)
		WBOT_Estado(string.format("Going to %s (%d)", r.npc[4], math.floor(d)))
	else
		WBOT_QFalar(agora, r.npc[4], r.npc[5])
		if (WBOT.qTentativas or 0) > 4 then
			WBOT_Estado("Click " .. r.npc[4] .. " to accept again")
		else
			WBOT_Estado("Talking to " .. r.npc[4])
		end
	end
	return true
end

-- ===== v1.52: item de quest que se ganha FALANDO com um NPC dentro da cave =====
-- Ex.: Different Identities (1682, Bamboo Valley): Scout of Cloud Mountain 5339, Monk Huian 5340, Caravan Survivor
-- 5341 e Caravan Captain 5342 dao cada um o seu item quando se fala com eles com a quest ativa (IA oficial
-- wanzhujian.lua: OnInteractive "defaulttalk" -> AddItem). Tabela WBOT_CAVE_FALAR (fim do arquivo, wbot_caves.py).

-- falta o item? contador "n/m" da linha com o nome do item no texto da quest; sem contador, a bolsa
function WBOT_QItemFalta(q, item, nome)
	local info = uiTaskGetTaskInfo(q)
	local d = info and info.Detail
	if d and nome ~= "" then
		for _, l in ipairs(WBOT_QLinhas((d["target"] or "") .. (d["request"] or ""))) do
			if string.find(l[1], nome, 1, true) then
				local ck = WBOT_QCompleto(l[1])
				if ck ~= nil then return not ck end
			end
		end
	end
	local n = uiGetBagItemInfoByTableIndex and uiGetBagItemInfoByTableIndex(item)
	return not (n and n >= 1)
end

-- v2.91: vigia da quest de boss (vale tambem lutando: apanhando do boss o modo Quest fica em "Fighting attackers first"
-- e nao chega a conferencia de progresso). Quest atual de boss com o objetivo marcado (WBOT.qNoPonto) sem o contador
-- mudar por WBOT_Q_SEM_PROGRESSO_BOSS s = de lado por WBOT_Q_DEPOIS s; solta o boss e deixa de lutar com ele
function WBOT_QBossVigia(agora)
	local q = WBOT.qAtual
	if q == nil or WBOT.qNoPonto == nil or uiTaskCanFinishTask(q) == true then WBOT.qBossProg = nil; return false end
	local ok, a = pcall(WBOT_QAnalisar, q)
	local o = ok and a and a.obj and a.obj[1]
	if o == nil or not WBOT_QEhBoss(q, o) then WBOT.qBossProg = nil; return false end
	local sig = WBOT_QAssinatura(q)
	local B = WBOT.qBossProg
	if B == nil or B.q ~= q or B.sig ~= sig then
		WBOT.qBossProg = {q = q, sig = sig, t = agora}
		return false
	end
	if agora - B.t <= WBOT_Q_SEM_PROGRESSO_BOSS then return false end
	WBOT.qBossProg = nil
	WBOT.qPular = WBOT.qPular or {}
	WBOT.qPular[q] = agora + WBOT_Q_DEPOIS
	WBOT.qMotivo = "Boss not killed (too many players?), next quest"
	local tid, _, _, _, _, _, _, tnome = WBOT_AlvoInfo()
	if tid and tid ~= 0 then
		WBOT.ignorados = WBOT.ignorados or WBOT_TabId()
		WBOT.ignorados[tid] = agora + WBOT_Q_DEPOIS
		pcall(WBOT_AlvoSet, 0)
	end
	WBOT.qLutaAntes, WBOT.qAtual, WBOT.qNoPonto, WBOT.qProg = nil, nil, nil, nil
	WBOT_IrFim()
	if WBOT_Log then pcall(WBOT_Log, "QUEST " .. q .. " set aside: boss " .. tostring(o[4]) .. " not killed in " .. WBOT_Q_SEM_PROGRESSO_BOSS .. " s") end
	WBOT_Estado(WBOT.qMotivo)
	return true
end

-- v2.124 (print do usuario: Char39 com 12% de HP saindo para a quest e lutando): "Attack target if HP % >="
-- (WBotCvHpOn + WBotCvHp, painel Quest) so valia dentro da rota da cave (v1.49). Agora vale no modo Quest em todo
-- lugar: com o HP abaixo da %, nao vai ao proximo passo da quest (alvo, entrega, NPC) nem puxa monstro (TAB); fica
-- parado esperando o HP subir (o descanso normal usa as pocoes de descanso). Apanhando, luta ("Fighting attackers
-- first", como antes). Na rota da cave continua a regra da 30_cave.
function WBOT_QHpAbaixo()
	if WBOT_GetCfg("WBotCvHpOn") ~= "1" then return false end
	local h, hm = uiGetMyInfo("Hp")
	if not (h and hm and hm > 0) then return false end
	local lim = tonumber(WBOT_GetCfg("WBotCvHp") or "") or 60
	local php = h * 100 / hm
	return php < lim, math.floor(php), lim
end

function WBOT_QHpEspera(agora)
	local cc, cx, cy = WBOT_Posicao()
	local naCave = cc and WBOT_CAVE_ROTA and WBOT_CAVE_ROTA[cc]
	local baixo, php, lim = WBOT_QHpAbaixo()
	if naCave or not baixo or not cx or WBOT_Apanhando(agora) or WBOT_Correndo(agora) then
		if WBOT.semCacaHp then WBOT.semCaca, WBOT.semCacaHp = false, nil end
		WBOT.qHpEsperando = nil
		return false
	end
	local lid, _, _, _, _, _, _, _, lhp = WBOT_AlvoInfo()
	if WBOT.qLutaAntes and lid and lid ~= 0 and lhp and lhp > 0 and WBOT_EmBatalha(agora) then return false end
	if lid and lid ~= 0 and lhp and lhp > 0 and not WBOT_AlvoProtegido(agora, WBOT_PRIO_TIME) then
		pcall(WBOT_AlvoSet, 0)       -- mob vivo que nao esta batendo: nao puxa com o HP baixo
	end
	if not WBOT.qHpEsperando then
		WBOT.qHpEsperando = true
		WBOT_IrFim()
		if WBOT_Log then pcall(WBOT_Log, string.format("QUEST HP %d%% below %d%%: waiting before the next step", php, lim)) end
	end
	if not WBOT.descansando or WBOT.ini == nil or WBOT.ini[1] ~= cc then WBOT.ini = {cc, cx, cy} end
	WBOT.semCaca, WBOT.semCacaHp = true, true
	WBOT.qHpTxt = string.format("Waiting HP %d%% (attack at %d%%)", php, lim)
	return true
end

-- v2.183: quest que o bot foi pegar e que apareceu na lista depois (aceite atrasado por encantar/guarda) = marcada
function WBOT_QAceitePendentes(agora)
	local P = WBOT.qAceitePend
	if P == nil or agora < (WBOT.qAceiteProx or 0) then return end
	WBOT.qAceiteProx = agora + 1
	for id, ate in pairs(P) do
		if WBOT_QAceitaJa(id) then
			P[id] = nil
			WBOT.qSel = WBOT.qSel or {}
			if not WBOT.qSel[id] then
				WBOT.qSel[id] = true
				pcall(WBOT_QSalvarSelG)
				if WBOT_Log then pcall(WBOT_Log, "QUEST " .. id .. " accepted by the bot: checked") end
			end
		elseif agora > ate then
			P[id] = nil
		end
	end
end

function WBOT_Quest(agora)
	WBOT_QAceitePendentes(agora)
	WBOT.qAlvoNome = nil
	if WBOT_FilaOcupada() then return true end
	if WBOT_QBossVigia(agora) then return true end   -- v2.91
	if WBOT.qEsconder and agora >= WBOT.qEsconder then
		WBOT.qEsconder = nil
		WBOT_QEsconde("layWorld.frmDialogerEx")
	end
	if WBOT_QConcluir(agora) then return true end
	if WBOT_QReaceitar(agora) then return true end
	if WBOT_QHpEspera(agora) then return false end   -- v2.124
	-- v2.93: o lider indo a um NPC longe pegar quest nao passava pelas esperas do time
	if WBOT.qProx and (WBOT_SyncLigado() or WBOT_TimeQuestLigado()) and WBOT_QProxLonge()
			and not WBOT_Apanhando(agora) and WBOT_SyncPapel(agora) == "lider" then
		local sr = WBOT_SyncQuest(agora)
		if sr and WBOT.qProx then WBOT.qProx.ate = math.max(WBOT.qProx.ate, agora + 120) end   -- o prazo nao corre na espera
		if sr == "cacar" then return false end
		if sr then return true end
	end
	if WBOT_QProximas(agora) then return true end   -- v1.111
	-- v1.92: apanhando (perdeu HP nos ultimos WBOT_Q_ATACADO s): luta ali antes de qualquer passo da quest (ir ao
	-- proximo alvo, entregar, falar). Antes, ao terminar uma task, saia andando para a proxima com os mobs batendo.
	-- Na cave vale a opcao "Attack target if attacked".
	-- v1.101: a luta continua enquanto o alvo estiver vivo e em batalha (antes acabava 4 s depois do ultimo golpe
	-- recebido e o bot voltava a andar/entregar com o mob vivo atras); fecha os dialogos e desce da montaria
	local lid, _, _, _, _, _, _, _, lhp = WBOT_AlvoInfo()
	local lvivo = lid ~= nil and lid ~= 0 and lhp ~= nil and lhp > 0
	-- v2.0: membro do time: a logica do time decide primeiro (luta com quem bate so perto do lider; longe, volta para ele).
	-- Antes este bloco vinha antes e o membro que apanhava ficava cacando longe do time para sempre.
	local membro = (WBOT_SyncLigado() or WBOT_TimeQuestLigado()) and WBOT_SyncPapel(agora) == "membro"
	if membro and WBOT_RotaCaveForcadaAtiva(agora) == nil then
		local sr = WBOT_SyncQuest(agora)
		if sr == "cacar" then return false end
		if sr then return true end
	end
	if not membro and (agora < (WBOT.atacadoAte or 0) or (WBOT.qLutaAntes and lvivo and WBOT_EmBatalha(agora))) then
		local cc, cx, cy = WBOT_Posicao()
		local naCave = cc and WBOT_CAVE_ROTA and WBOT_CAVE_ROTA[cc]
		if cx and WBOT_FbRevida(agora, naCave and true or false) then   -- v2.228
			if WBOT.qLutaAntes == nil then
				WBOT_IrFim()
				WBOT_QEsconde("layWorld.frmTaskEx")
				WBOT_QEsconde("layWorld.frmDialogerEx")
				WBOT.desmontarN = 0
			end
			WBOT.qLutaAntes = true
			WBOT.ini = {cc, cx, cy}
			if WBOT_Montado() and WBOT_Desmontar(agora) then return true end
			WBOT_Estado("Fighting attackers first")
			return false
		end
	end
	if WBOT.qLutaAntes then              -- acabou a briga: pede o caminho de novo e continua a entrega/objetivo
		WBOT_IrFim()
		WBOT.qProxFalar = 0
	end
	WBOT.qLutaAntes = nil
	do   -- v1.139: dentro de cave com rota desenhada: cumpre a rota
		local rf = WBOT_RotaCaveForcada(agora)
		if rf ~= nil then return rf end
	end
	if membro then
		-- v2.0: o membro ja passou pelo WBOT_SyncQuest la em cima (antes da luta)
	elseif WBOT_SyncLigado() or WBOT_TimeQuestLigado() then   -- v1.119 (v1.148: "cacar" = luta ali; v1.185: time)
		local sr = WBOT_SyncQuest(agora)
		if sr == "cacar" then return false end
		if sr then return true end
	else
		WBOT.syncSoEntrega, WBOT.syncAcompanha = nil, nil
	end
	if WBOT.qSel == nil then WBOT_QCarregarSel() end
	WBOT.qPular = WBOT.qPular or {}
	if WBOT_TimeQuestLigado() and WBOT_SyncPapel(agora) then   -- v1.185: quest desmarcada por alguem do time = de lado para todos
		for id in pairs(WBOT_TimeDesligadas(agora)) do
			if WBOT.qSel[id] then WBOT.qPular[id] = math.max(WBOT.qPular[id] or 0, agora + 5) end
		end
	end
	-- v2.19: quest de item no chao fica sempre de lado, mesmo marcada (aviso uma vez por quest)
	WBOT.qColetaAvisada = WBOT.qColetaAvisada or {}
	for id, v in pairs(WBOT.qSel) do
		local bloq, naoFaz = nil, nil
		if v then bloq, naoFaz = WBOT_QObjBloqueado(id) end   -- v2.134: QUEST OBJECTIVES (antes v2.19: so item no chao)
		if bloq then
			WBOT.qPular[id] = agora + 3600
			if not WBOT.qColetaAvisada[id] then
				WBOT.qColetaAvisada[id] = true
				WBOT_Log(string.format("QUEST %d skipped: %s (%s)", id, bloq,
					naoFaz and "not supported yet" or "unchecked in QUEST OBJECTIVES"))
			end
		elseif v and WBOT.qColetaAvisada[id] then
			WBOT.qColetaAvisada[id] = nil
			WBOT.qPular[id] = 0
		end
	end
	-- v2.79: quest marcada que acontece numa zona ignorada (WBOT_Q_ZONAS_IGNORAR) fica de lado
	if agora >= (WBOT.qZonaProx or 0) then
		WBOT.qZonaProx = agora + 10
		WBOT.qZonaCache, WBOT.qObjZona = {}, {}
		WBOT.qZonaAvisada = WBOT.qZonaAvisada or {}
		for id, v in pairs(WBOT.qSel) do
			if v then
				local okA, a = pcall(WBOT_QAnalisar, id)
				if okA and a then
					local l = {}
					for _, o in ipairs(a.obj or {}) do table.insert(l, o) end
					if a.entrega then table.insert(l, a.entrega) end
					WBOT.qObjZona[id] = l
				end
				local z = WBOT_QZonaIgnorada(id)
				if z then
					WBOT.qPular[id] = agora + 3600
					if not WBOT.qZonaAvisada[id] then
						WBOT.qZonaAvisada[id] = true
						WBOT_Log(string.format(WBOT_Q_NPCS_IGNORAR and WBOT_QNpcIgnorado(nil, z) and "QUEST %d skipped: %s (ignored NPC)" or "QUEST %d skipped: in %s (ignored map)", id, z))
					end
				end
			end
		end
	end
	WBOT_MoonMarcar()   -- v3.15: diarias de Moon Dragon Village aceitas = marcadas
	local q, nome, marcadas, livres = nil, nil, 0, 0
	local lista = WBOT_QLista()
	local modo = WBOT_QModo()
	if modo == "moon" or modo == "rep" then     -- v3.24: so as daquele botao
		local so = {}
		for _, v in ipairs(lista) do if WBOT_QConta(v[1]) then table.insert(so, v) end end
		lista = so
	end
	-- v1.25: primeiro as marcadas que ja podem ser entregues; depois a 1a livre (nao posta de lado)
	-- v1.29: com "Do all first, then deliver", ao contrario: primeiro a 1a livre que ainda falta; so quando nao sobra
	-- nenhuma para fazer (todas completas ou postas de lado) entrega as completas
	local todas = WBOT_QTodasLigado() or WBOT_MoonTodas(lista, agora)   -- v3.15
	for _, v in ipairs(lista) do
		if WBOT.qSel[v[1]] then
			marcadas = marcadas + 1
			if (WBOT.qPular[v[1]] or 0) <= agora then livres = livres + 1 end
		end
	end
	WBOT.qLivres = livres   -- v1.109
	if WBOT_MoonPegar(agora) then return true end   -- v3.15
	-- v1.117: rota com "Do checked quests first" desmarcada: pega primeiro todas as quests novas da rota (cada aceita
	-- entra marcada e some da lista do jogo) e so depois faz tudo. Sem quest nova: espera 30 s para procurar de novo.
	if WBOT_RotaQLigado() and WBOT_GetCfg("WBotQRotaSel") == "0" and WBOT.qEntregando == nil and WBOT.qProx == nil
			and agora >= (WBOT.rotaAntesAte or 0) then
		-- v2.82: antes de fazer as aceitas so pega as novas da MESMA zona (antes ia atras de quest em outra zona com
		-- quest aceita para fazer; log do Char11: Green Scarp -> Wu Wenqi em Sky Village)
		if WBOT_RotaQ(agora, true) then return true end
		WBOT.rotaAntesAte = agora + 30
	end
	-- v1.66: fazer = mesma quest enquanto falta; depois a que pede o mesmo mob; depois o alvo mais perto
	if todas then q, nome = WBOT_QFazerPerto(lista, agora) end
	-- v1.62: entregar = a quest completa com o NPC de entrega mais perto de onde o personagem esta (antes: a 1a da
	-- lista); depois de cada entrega escolhe de novo a partir dali
	if not todas then q, nome = WBOT_QEntregaPerto(lista) end
	if q == nil then
		if todas then
			q, nome = WBOT_QEntregaPerto(lista)
		else
			q, nome = WBOT_QFazerPerto(lista, agora)
		end
	end
	-- v1.119: Sync: membro faz a quest do lider (se ela estiver comigo)
	if WBOT.syncQ then
		for _, v in ipairs(lista) do
			if v[1] == WBOT.syncQ then q, nome = v[1], v[2]; break end
		end
	end
	-- v1.148: membro do Sync com quest pronta e o NPC de entrega perto: entrega essa
	if WBOT.syncSoEntrega then
		for _, v in ipairs(lista) do
			if v[1] == WBOT.syncSoEntrega then q, nome = v[1], v[2]; break end
		end
	end
	if q == nil then
		if WBOT_RotaQ(agora) then return true end   -- v1.112: rota de quests
		if modo == "rep" then
			if WBOT_QRepPegar(agora) then return true end
			if marcadas == 0 then
				WBOT_Estado("Reputation: the NPC did not give it again, trying later")
				return true
			end
		elseif modo == "moon" and marcadas == 0 and table.getn(WBOT_MoonFaltam(agora)) > 0 then
			WBOT_Estado("Moon Dragon dailies: could not reach the board, trying later")
			return true
		end
		if marcadas == 0 then
			-- v1.63: com "Hunt point after quests", vira o bot normal no ponto gravado
			local pp = WBOT_GetCfg("WBotQPontoOn") == "1" and WBOT_QPontoLer()
			if pp and WBOT_QSairCave(agora, pp[1], pp[2], pp[3]) then   -- dentro de cave: sai antes (auto path nao sai)
				WBOT_Estado("Quests done: leaving cave")
				return true
			end
			if WBOT_QSairCaveFim(agora) then return true end   -- v1.95: sai da cave antes de desligar
			if WBOT_QPontoDepois() then return true end
			WBOT_Desligar("Quests: nothing left to do")
			if WBOT_EncDepoisQuests then WBOT_EncDepoisQuests() end   -- v1.43: encanta em seguida
		else
			-- todas de lado por enquanto: nao desliga, mostra o motivo e tenta de novo depois de WBOT_Q_PULAR s
			-- v1.95: dentro de cave, espera fora dela
			if WBOT_QSairCaveFim(agora) then return true end
			WBOT_Estado(WBOT.qMotivo or "Quests: waiting")
		end
		return true
	end
	if WBOT.qAtual ~= q then
		WBOT.qAtual, WBOT.qTentativas, WBOT.qErros, WBOT.qSemFiltroAte = q, 0, 0, 0
		WBOT.qNomes = WBOT.qNomes or {}
		WBOT.qNomes[q] = nome           -- v1.77: para achar o link da quest no dialogo ao pegar de novo
		WBOT.qEntregando, WBOT.qIndo, WBOT.qNoPonto, WBOT.qProg = nil, nil, nil, nil
	end
	local a = WBOT_QAnalisar(q)
	local entCave = nil
	if uiTaskCanFinishTask(q) == true then
		local e = a.entrega
		if e == nil then
			WBOT.qPular[q] = agora + WBOT_Q_PULAR
			WBOT.qMotivo = "No reply NPC: " .. nome
			WBOT_Estado(WBOT.qMotivo)
			return true
		end
		-- v1.99: NPC de entrega dentro de cave: dentro = anda ate ele la (posicao de dentro); fora = entra na cave pelo
		-- caminho normal (abaixo, como objetivo de cave)
		local ec, en = WBOT_QEntregaCave(e)
		if ec then
			if WBOT_Posicao() == ec then
				e = {ec, en[3], en[4], en[2], en[1]}
			else
				entCave = {ec, en[3], en[4], en[2]}
			end
		end
	end
	if uiTaskCanFinishTask(q) == true and entCave == nil then
		local e = a.entrega
		local ec, en = WBOT_QEntregaCave(e)
		if ec then e = {ec, en[3], en[4], en[2], en[1]} end
		if WBOT_QSairCave(agora, e[1], e[2], e[3]) then return true end   -- v1.46: entrega fora da cave
		local id = WBOT_AlvoInfo()
		if id and id ~= 0 and WBOT.qEntregando == nil then WBOT_Fila(function() WBOT_AlvoSet(0) end) end
		WBOT.qEntregando = q
		WBOT_QNpcAjustar(e)   -- v2.95
		local d = WBOT_QDist(e)
		if d > WBOT_Q_PERTO_NPC then
			WBOT_QIr(agora, e)
			WBOT_Estado(string.format("Going to %s (%d)", e[4], math.floor(d)))
		else
			if WBOT_QEntregaTrava(agora, q, e, nome) then return true end   -- v2.109
			WBOT_QFalar(agora, e[4], e[5])
			if (WBOT.qTentativas or 0) > 4 then
				WBOT_Estado("Click " .. e[4] .. " to deliver")
			else
				WBOT_Estado("Talking to " .. e[4])
			end
		end
		return true
	end
	WBOT.qEntregando = nil
	-- v1.116: quest de duelo (o NPC so vira inimigo pelo link "duel" do dialogo)
	if entCave == nil then
		local rd = WBOT_QDuelo(agora, q)
		if rd ~= nil then return rd end
	end
	local o = a.obj[1]
	-- v2.106: mob com ponto de caca fixo (WBOT_Q_MOB_PONTO) entre os alvos que faltam: vai a ele, nesse ponto
	WBOT.qPontoFixo = nil
	for _, ob in ipairs(a.obj or {}) do
		local pf = WBOT_QMobPonto(ob[4])
		if pf then
			o = {pf[1], pf[2], pf[3], ob[4], ob[5], ob[6]}
			WBOT.qPontoFixo = {pf[1], pf[2], pf[3], nome = ob[4], ate = agora + 2}
			break
		end
	end
	-- v2.49: quest que so pede um item ganho em OUTRA quest (1338 Mystic Key <- Blaze Token das 1337/1335): faz ou entrega
	-- a outra, se ela esta aceita; senao vai ao chefe da cave mesmo assim
	local ex = WBOT_QEXTRA[q]
	if o == nil and ex and not entCave then
		for _, q2 in ipairs(ex.quests) do
			if WBOT_QAceitaJa(q2) and not WBOT.qSel[q2] then
				WBOT.qSel[q2] = true
				pcall(WBOT_QSalvarSelG)
				if WBOT_Log then pcall(WBOT_Log, "QUEST " .. q .. " needs quest " .. q2 .. ": checked") end
				uiClientMsg("WBOT: " .. tostring(nome) .. " needs another quest (" .. q2 .. "), checked it too.", true)
				return true
			end
		end
		o = ex.alvo
		if ex.aviso ~= q then
			ex.aviso = q
			if WBOT_Log then pcall(WBOT_Log, "QUEST " .. q .. ": no target of its own, going to cave " .. o[1]) end
		end
	end
	if entCave then o = entCave end
	-- v1.52: item que se ganha falando com um NPC dentro da cave: vai a cave (entrada) e, dentro, ao NPC
	local fala = (entCave == nil) and WBOT_QFalaPendente(q) or nil
	WBOT.qFala = fala
	if fala then o = {fala.cena, fala.x, fala.y, fala.npcNome} end
	-- v1.86: quest de "usar o item num lugar" (WBOT_QUSAR; ex.: 1722 Fireworks em -710,-340): sem outro alvo e com o
	-- item na bolsa, vai ao lugar e usa
	WBOT.qUso = nil
	-- v1.88: vale mesmo com link de lugar no texto (antes so sem alvo: o link virava "caca ali" e o bot atacava os
	-- monstros em volta em vez de usar o item)
	if not fala and not entCave then
		local u = WBOT_QUsoPendente(q)
		if u then
			WBOT.qUso = u
			local cc0, cx0, cy0 = WBOT_Posicao()
			if u.cena == 0 then o = {cc0 or 0, cx0 or 0, cy0 or 0, u.nome} else o = {u.cena, u.x, u.y, u.nome} end
		end
	end
	if o == nil then
		WBOT.qPular[q] = agora + WBOT_Q_PULAR
		WBOT.qMotivo = "No target known: " .. nome
		WBOT_Estado(WBOT.qMotivo)
		return true
	end
	-- v1.45: alvo dentro de cave (scenario). No oficial o link do alvo aponta para o NPC de entrada da cave (ex.:
	-- "Evil Chieftain [397,185]" = White Cloud Master, cave 19). Fora da cave: anda ate esse NPC, abre o dialogo e o
	-- WBOT_QEvento clica no link "RequestIntoEctype...?id=<cave>" (o mesmo do dialogo). Dentro: caca ali mesmo pelo nome.
	local cave = WBOT_QCaveDe(o)
	-- v1.54: ja dentro de uma cave com rota e o alvo e dela (pela posicao): segue a rota da cave, nao vai reto
	if cave == nil then
		local ccq = WBOT_Posicao()
		if ccq and WBOT_CAVE_ROTA and WBOT_CAVE_ROTA[ccq] and WBOT_QDentroDaCave(ccq, o[1], o[2], o[3], o[4]) then
			local e = (WBOT_CAVES and WBOT_CAVES[ccq] and WBOT_CAVES[ccq][1]) or {ccq, 0, "", 0, 0, 0}
			cave = {ccq, e[1], e[2], e[3], e[4], e[5], e[6]}
		end
	end
	if cave then
		-- v1.95: a rota dessa cave ja chegou ao fim e a quest nao fechou (ex.: item que nenhum mob da rota da): deixa a
		-- quest de lado; o proximo passo (outra quest, entrega) e fora, e o bot sai pelo NPC de saida
		if WBOT.caveFim and (WBOT.caveFim[cave[1]] or 0) > agora and not entCave then
			WBOT.qPular[q] = agora + WBOT_Q_DEPOIS
			WBOT.qMotivo = "Cave route finished, quest set aside: " .. nome
			WBOT_Estado(WBOT.qMotivo)
			return true
		end
		local cc, cx, cy = WBOT_Posicao()
		if cc ~= cave[1] then
			if WBOT_QSairCave(agora, cave[5]) then return true end   -- v1.46: esta em outra cave
			local ent = {cave[5], cave[6], cave[7], cave[4], cave[3]}
			WBOT.qCave, WBOT.qCaveDentro = cave[1], nil
			local d = WBOT_QDist(ent)
			if cc ~= ent[1] then d = 99999 end
			if d > WBOT_Q_PERTO_NPC then
				local id = WBOT_AlvoInfo()
				if id and id ~= 0 then WBOT_Fila(function() WBOT_AlvoSet(0) end) end
				WBOT_QIr(agora, ent)
				-- (v2.49: sem pedir a entrada no caminho: o dialogo tem de estar aberto com o NPC)
				WBOT_Estado(string.format("Going to cave entrance %s (%s)", ent[4], d >= 99999 and "other map" or tostring(math.floor(d))))
			else
				-- v2.49: a mesma entrada do cave run (dialogo aberto com o NPC e o link clicado nele); antes o link guardado
				-- ia direto, sem o dialogo, e o dialogo so abria a cada 15 s
				local E = WBOT.qEntrar
				if E == nil or E.cena ~= cave[1] then
					E = {cena = cave[1], nome = WBOT_CaveNomeCurto(cave[1])}
					WBOT.qEntrar = E
				end
				WBOT_IrFim()
				WBOT_CaveRunEntrar(agora, E, cave[1], ent)
			end
			return true
		end
		-- dentro da cave: com rota nossa (WBOT_CAVE_ROTA), segue a rota; sem rota, caca a partir de onde entrou
		if WBOT.caveTent and WBOT.caveTent > 0 and WBOT_Log then
			pcall(WBOT_Log, "CAVE entered after " .. WBOT.caveTent .. " tries")
		end
		WBOT.caveTent, WBOT.caveReabrir, WBOT.qEntrar = 0, 0, nil
		WBOT.qCave = nil
		if WBOT.qFala and WBOT.qFala.cena == cave[1] then return WBOT_QFalaNaCave(agora, cave[1]) end   -- v1.52
		if WBOT_CAVE_ROTA[cave[1]] then return WBOT_QRotaCave(agora, cave[1], a) end
		WBOT.semCaca = false
		if WBOT.qCaveDentro == nil or WBOT.qCaveDentro[1] ~= cave[1] then
			WBOT.qCaveDentro = {cave[1], cx, cy}
			WBOT.qTentativas = 0
		end
		WBOT.ini = {cc, WBOT.qCaveDentro[2], WBOT.qCaveDentro[3]}
		WBOT.qNoPonto = "cave:" .. cave[1]
		if o[4] ~= "" and agora >= (WBOT.qSemFiltroAte or 0) then
			WBOT.qAlvoNome = o[4]
			WBOT.qAlvoNomes = a.nomes
			WBOT.qUltAlvo = o[4]
		end
		return false
	end
	WBOT.qCave, WBOT.qCaveDentro, WBOT.semCaca = nil, nil, false
	if WBOT_QSairCave(agora, o[1], o[2], o[3], o[4]) then return true end   -- v1.46: o alvo e fora da cave
	-- v1.86: usar o item no lugar
	if WBOT.qUso then
		local u = WBOT.qUso
		local cc3, cx3, cy3 = WBOT_Posicao()
		if agora < (WBOT.atacadoAte or 0) and cx3 and WBOT_FbRevida(agora) then        -- apanhando: luta ali primeiro
			WBOT.ini = {cc3, cx3, cy3}
			WBOT_IrFim()
			return false
		end
		local d = 0
		if u.cena ~= 0 then
			d = WBOT_QDist({u.cena, u.x, u.y})
			if cc3 ~= u.cena then d = 99999 end
		end
		local perto = math.max(3, math.min(u.raio * 0.5, 10))
		if d > perto then
			WBOT_QIr(agora, {u.cena, u.x, u.y, u.nome})
			WBOT_Estado(string.format("Going to use %s (%s)", u.nome, d >= 99999 and "other map" or tostring(math.floor(d))))
			return true
		end
		WBOT_IrFim()
		if WBOT_Montado() then
			WBOT.desmontarN = 0
			WBOT_Desmontar(agora)
			WBOT_Estado("Dismounting to use " .. u.nome)
			return true
		end
		if agora >= (WBOT.qProxUso or 0) then
			WBOT.qProxUso = agora + WBOT_Q_USO_ESPERA
			local n, oid = WBOT_AcharItem(u.item)
			if oid and Local_Item_UseItemDispatcher then
				pcall(function() Local_Item_UseItemDispatcher:Use(oid) end)
				if WBOT_Log then pcall(WBOT_Log, "USE " .. u.nome .. " (" .. tostring(oid) .. ")") end
			end
		end
		WBOT_Estado("Using " .. u.nome)
		return true
	end
	-- v1.85: item que se ganha falando com um NPC fora de cave: vai ate ele e fala (o servidor da o item no OnInteractive)
	if WBOT.qFala and WBOT.qFala.fora then
		local f = WBOT.qFala
		local cc2, cx2, cy2 = WBOT_Posicao()
		if agora < (WBOT.atacadoAte or 0) and cx2 and WBOT_FbRevida(agora) then        -- apanhando: luta ali primeiro
			WBOT.ini = {cc2, cx2, cy2}
			WBOT_IrFim()
			return false
		end
		local loc = {f.cena, f.x, f.y, f.npcNome}
		local d = WBOT_QDist(loc)
		if cc2 ~= f.cena then d = 99999 end
		local nomeNpc = (f.npcNome ~= nil and string.find(f.npcNome, "%a")) and f.npcNome or "NPC"
		if d > WBOT_Q_PERTO_NPC then
			WBOT_QIr(agora, loc)
			WBOT_Estado(string.format("Going to %s for %s (%s)", nomeNpc, f.itemNome, d >= 99999 and "other map" or tostring(math.floor(d))))
		else
			WBOT_IrFim()
			if WBOT_Montado() then WBOT.desmontarN = 0; WBOT_Desmontar(agora) end
			WBOT_QFalar(agora, f.npcNome, f.tipo)
			WBOT.qEsconder = agora + 1.5
			WBOT_Estado("Talking to " .. nomeNpc .. " (" .. f.itemNome .. ")")
		end
		return true
	end
	-- v1.69: objetivo e um objeto no chao (tabela do oficial): pega nos pontos de spawn, sem cacar
	local col = WBOT_QColetaDe(q, o)
	if col then
		local r = WBOT_QColetar(agora, col, q)
		if r then return true end
		return false
	end
	local raio = WBOT_Num("ebRaio", 40)
	local perto = math.max(raio / 2, 10)
	local chave = o[1] .. ":" .. o[2] .. ":" .. o[3]
	if WBOT.qNoPonto ~= chave then
		local dq = WBOT_QDist(o)
		-- v1.100: o ponto do link pode ser inalcancavel (dentro de templo/parede): sem chegar mais perto por
		-- WBOT_Q_SEM_CHEGAR s e ja a ate 2x o raio = chegou; caca a partir de onde parou
		local m = WBOT.qMelhor
		-- v2.140 (log do Char25: depois de morrer e reviver longe, a melhor distancia era a de antes da morte; nunca
		-- "melhorava" e o bot dava por chegado no meio do caminho): ficou bem mais longe = recomeca a conta
		if m == nil or m.chave ~= chave or dq > m.d + 30 then
			m = {chave = chave, d = dq, t = agora}
			WBOT.qMelhor = m
		elseif dq < m.d - 2 then
			m.d, m.t = dq, agora
		end
		if dq > perto and dq <= raio * 2 and agora - m.t >= WBOT_Q_SEM_CHEGAR then
			local cc3, cx3, cy3 = WBOT_Posicao()
			if cx3 then
				WBOT.qPontoReal = {chave, cx3, cy3}
				WBOT_IrFim()
				dq = 0
			end
		end
		if dq > perto then
			local id = WBOT_AlvoInfo()
			if id and id ~= 0 then WBOT_Fila(function() WBOT_AlvoSet(0) end) end
			WBOT_QIr(agora, o)
			WBOT_Estado(string.format("Going to %s (%d)", (o[4] ~= "" and o[4]) or "target", math.floor(WBOT_QDist(o))))
			return true
		end
		WBOT.qNoPonto = chave
		WBOT.qErros, WBOT.qSemFiltroAte = 0, 0
	end
	-- v1.25: cacando sem nenhum contador mudar por WBOT_Q_SEM_PROGRESSO s e com outra quest marcada livre: deixa esta
	-- de lado por WBOT_Q_DEPOIS s e vai para a proxima (antes ficava para sempre na 1a)
	local sig = WBOT_QAssinatura(q)
	if WBOT.qProg == nil or WBOT.qProg[1] ~= q or WBOT.qProg[2] ~= sig then
		WBOT.qProg = {q, sig, agora, agora}
	elseif WBOT.ultMorte and agora - WBOT.ultMorte < WBOT_Q_SEM_PROGRESSO and agora - (WBOT.qProg[4] or agora) < WBOT_Q_SEM_PROGRESSO_MATANDO then
		-- v2.47 (log do Char15, "Find Astrology Scroll 3": item que cai por sorte dos Fighting Disciple; desistia em 240 s
		-- matando os mobs certos e ia embora): matando no ponto, cada morte conta como tentativa; so desiste depois de
		-- WBOT_Q_SEM_PROGRESSO_MATANDO s sem o contador mudar
		WBOT.qProg[3] = math.max(WBOT.qProg[3], WBOT.ultMorte)
	elseif (agora - WBOT.qProg[3] > WBOT_Q_SEM_PROGRESSO or agora - (WBOT.qProg[4] or agora) >= WBOT_Q_SEM_PROGRESSO_MATANDO) and livres > 1 then
		WBOT.qPular[q] = agora + WBOT_Q_DEPOIS
		WBOT.qMotivo = "No progress, next quest: " .. nome
		WBOT.qProg = nil
		WBOT_Estado(WBOT.qMotivo)
		return true
	end
	-- v1.26: objeto de quest (nao e monstro, o TAB nao pega): clica nele (anda ate o mais perto desse tipo e interage)
	if o[6] then
		if agora >= (WBOT.qProxColeta or 0) then
			WBOT.qProxColeta = agora + WBOT_Q_COLETAR
			local tipo = o[5]
			if uiUserHelpInteractiveByClassId then WBOT_Fila(function() uiUserHelpInteractiveByClassId(tipo) end, WBOT_ESPERA_DIALOGO) end
		end
		WBOT_Estado("Collecting " .. o[4])
		return true
	end
	-- chegou: caca ali (a caca normal volta a este ponto se passar do raio)
	local c = WBOT_Posicao()
	pcall(WBOT_QSpawnVigia, agora)   -- v2.78
	local sp = WBOT.qSpawn
	if WBOT.qPontoFixo then
		WBOT.ini = {WBOT.qPontoFixo[1], WBOT.qPontoFixo[2], WBOT.qPontoFixo[3]}   -- v2.106: ponto fixo, sem trocar de spawn
		WBOT.qSpawn = nil
	elseif sp and sp.q == q and sp.ponto == chave and agora < sp.ate and sp[1] == c then
		WBOT.ini = {c, sp[2], sp[3]}   -- v1.164: so havia mobs completos no ponto: caca no spawn do que falta
	elseif WBOT.qPontoReal and WBOT.qPontoReal[1] == chave then
		WBOT.ini = {c, WBOT.qPontoReal[2], WBOT.qPontoReal[3]}   -- v1.100: ponto do link inalcancavel
	else
		WBOT.ini = {c, o[2], o[3]}
	end
	-- v2.131: lugar onde cacei esta quest (o lider volta para ca enquanto espera o time terminar)
	if WBOT.ini and WBOT.ini[1] == c then
		WBOT.qLugar = WBOT.qLugar or {}
		WBOT.qLugar[q] = {WBOT.ini[1], WBOT.ini[2], WBOT.ini[3]}
	end
	if o[4] ~= "" and agora >= (WBOT.qSemFiltroAte or 0) then
		WBOT.qAlvoNome = o[4]
		WBOT.qAlvoNomes = a.nomes   -- monstros de todos os alvos que faltam: ataca qualquer um deles que aparecer
		WBOT.qUltAlvo = o[4]        -- v1.66: a proxima quest escolhida prefere o mesmo mob
	end
	if WBOT.qErros == 0 and WBOT.qAlvoNome == nil and agora < (WBOT.qSemFiltroAte or 0) then
		WBOT_Estado("Any monster (target not found)")
	end
	return false
end

-- v1.68: os dois nomes tem uma palavra igual de 4+ letras? (item "Mushroom Venom" x mob "Poison Mushroom": no oficial o
-- objetivo de item traz o nome do ITEM, nao o do mob que dropa)
WBOT_Q_PALAVRAS_COMUNS = {guard = true, elite = true, village = true, king = true, leader = true, master = true,
	soldier = true, captain = true, demon = true, monster = true, spirit = true, ghost = true, evil = true, wild = true,
	giant = true, small = true, little = true, great = true, black = true, white = true, green = true, blue = true}   -- v1.132

function WBOT_QPalavraIgual(a, b)
	local pa = {}
	for w in WBOT_Itera(string.lower(a), "%a+") do
		if string.len(w) >= 4 and not WBOT_Q_PALAVRAS_COMUNS[w] then pa[w] = true end
	end
	for w in WBOT_Itera(string.lower(b), "%a+") do
		if string.len(w) >= 4 and pa[w] then return true end
	end
	return false
end

-- caca da quest: o nome do alvo bate com o do objetivo?
function WBOT_QNomeOk(nomeAlvo)
	local n = WBOT.qAlvoNome
	if n == nil or nomeAlvo == nil then return true end
	nomeAlvo = tostring(nomeAlvo)
	local lista = WBOT.qAlvoNomes or {}
	if table.getn(lista) == 0 then lista = {n} end
	for _, x in ipairs(lista) do
		if nomeAlvo == x or string.find(nomeAlvo, x, 1, true) then return true end
	end
	-- v1.132: palavra igual (item "Mushroom Venom" x mob "Poison Mushroom") so para nome que NAO e de mob conhecido da
	-- quest (WBOT_QMOBS); antes "Machine Guard" passava por "Guard of Wei's Village" (palavra "guard")
	local mobs = {}
	local lst = WBOT_QMOBS and WBOT.qAtual and WBOT_QMOBS[WBOT.qAtual]
	for _, m in ipairs(lst or {}) do
		mobs[m[2]] = true
		if nomeAlvo == m[2] then return true end
	end
	for _, x in ipairs(lista) do
		if not mobs[x] and WBOT_QPalavraIgual(nomeAlvo, x) then return true end
	end
	return false
end

-- v1.132: nome exato de alvo da quest (para a trava de mira no modo Quest)
function WBOT_QNomeExato(nomeAlvo)
	if nomeAlvo == nil then return false end
	for _, x in ipairs(WBOT.qAlvoNomes or {WBOT.qAlvoNome}) do
		if nomeAlvo == x then return true end
	end
	local lst = WBOT_QMOBS and WBOT.qAtual and WBOT_QMOBS[WBOT.qAtual]
	for _, m in ipairs(lst or {}) do
		if nomeAlvo == m[2] then return true end
	end
	return false
end

-- v1.68: nomes de alvos ja completos em alguma quest marcada e que nenhuma marcada ainda pede (WBOT.qFeitos)
function WBOT_QFeitosCalc()
	local feito, falta = {}, {}
	for _, v in ipairs(WBOT_QLista()) do
		if WBOT.qSel and WBOT.qSel[v[1]] then
			local a = WBOT_QAnalisar(v[1])
			for _, n in ipairs(a.feitos or {}) do feito[n] = true end
			for _, n in ipairs(a.nomes or {}) do falta[n] = true end
		end
	end
	local r = {}
	for n, _ in pairs(feito) do
		if not falta[n] then table.insert(r, n) end
	end
	WBOT.qFeitos = r
end

-- v1.118: seleciona o mob da quest pelo TIPO (WBOT_QMOBS, do task.dat oficial), sem TAB: o TAB pega sempre o mais
-- perto (ex.: quest 12, os Guard of Wolf King 4/4 em volta do Elite Wolf King, e o bot nunca chegava nele). So mobs com o
-- nome de um alvo que falta (WBOT_QNomeOk) e nao completo; true = selecionou um vivo
WBOT_Q_TIPO_MAX = 20   -- v1.131: quantos objetos do tipo comparar pela distancia

function WBOT_QAlvoPorTipo(agora)
	if not WBOT.modoQuest or WBOT.qAlvoNome == nil or agora < (WBOT.qTipoProx or 0) then return false end
	WBOT.qTipoProx = agora + 0.8
	local lst = WBOT_QMOBS and WBOT.qAtual and WBOT_QMOBS[WBOT.qAtual]
	if lst == nil then return false end
	local ign = WBOT.ignorados or {}
	-- v1.131: o MAIS PERTO (antes o 1o da lista do jogo, que podia estar longe/atras de parede: selecionava, nao
	-- chegava a bater, era ignorado depois de 8 s e passava para o proximo sem matar nenhum)
	local melhor, md, mn = nil, nil, nil
	local n = 0
	for _, m in ipairs(lst) do
		if WBOT_QNomeOk(m[2]) and not WBOT_QNomeFeito(m[2]) then
			for _, oid in ipairs(WBOT_RotaObjs(m[1])) do
				if (ign[oid] or 0) <= agora and n < WBOT_Q_TIPO_MAX then
					n = n + 1
					pcall(WBOT_AlvoSet, oid)
					local tid, _, _, _, _, _, _, _, thp = WBOT_AlvoInfo()
					if tid == oid and thp and thp > 0 then
						local d = WBOT_AlvoDist and WBOT_AlvoDist() or nil
						if type(d) ~= "number" then d = 99999 end
						if md == nil or d < md then melhor, md, mn = oid, d, m[2] end
					end
				end
			end
		end
	end
	if melhor then
		pcall(WBOT_AlvoSet, melhor)
		WBOT.qFeitoN = 0   -- v1.164
		WBOT_Estado("Target: " .. mn)
		return true
	end
	pcall(WBOT_AlvoSet, 0)
	return false
end

-- v1.164: o alvo selecionado e de um objetivo ja completo e nao ha mob do que falta na lista do jogo: ignora esse
-- mob por WBOT_Q_FEITO_IGNORA s, conta erro (WBOT_QErro: com outra quest livre, esta vai para o lado) e, depois de
-- WBOT_Q_FEITO_SPAWN vezes, troca o ponto de caca para o spawn mais perto da quest (WBOT_QROTA[q][9]) ainda nao visitado
WBOT_Q_FEITO_IGNORA = 30
WBOT_Q_FEITO_SPAWN = 3
WBOT_Q_SPAWN_LONGE = 25      -- spawn a menos disso de onde estou nao conta
WBOT_Q_SPAWN_VISTO = 120     -- s sem voltar a um spawn ja escolhido

function WBOT_QFeitoSemAlvo(agora, nome)
	local tid = WBOT_AlvoInfo()
	WBOT.ignorados = WBOT.ignorados or WBOT_TabId()
	if tid and tid ~= 0 then
		WBOT.ignorados[tid] = agora + WBOT_Q_FEITO_IGNORA
		pcall(WBOT_AlvoSet, 0)
	end
	if agora < (WBOT.qFeitoProx or 0) then return end
	WBOT.qFeitoProx = agora + 1
	WBOT.qFeitoN = (WBOT.qFeitoN or 0) + 1
	if WBOT_Log then pcall(WBOT_Log, "QUEST skip done " .. tostring(nome) .. " (" .. WBOT.qFeitoN .. ")") end
	WBOT_QErro(agora)
	local falta = WBOT.qAlvoNome or "target"
	if WBOT.qFeitoN >= WBOT_Q_FEITO_SPAWN then
		local sp = WBOT_QSpawnProximo(agora)
		if sp then
			WBOT.qFeitoN = 0
			if WBOT_Log then pcall(WBOT_Log, string.format("QUEST go spawn %s %d,%d", falta, sp[2], sp[3])) end
			WBOT_Estado(string.format("Only done mobs here, going to %s spawn (%d,%d)", falta, sp[2], sp[3]))
			return
		end
		WBOT_Estado("Waiting for " .. falta .. " (only done mobs here)")
		return
	end
	WBOT_AlvoTab()
	WBOT_Estado("Skipping " .. tostring(nome) .. " (done)")
end

-- proximo spawn da quest atual: o mais perto, a mais de WBOT_Q_SPAWN_LONGE e nao visitado nos ultimos
-- WBOT_Q_SPAWN_VISTO s; vira o ponto de caca (WBOT.qSpawn, lido no WBOT_Quest)
function WBOT_QSpawnProximo(agora)
	local q = WBOT.qAtual
	local r = q and WBOT_QROTA and WBOT_QROTA[q]
	local pos = WBOT_QSpawnsDe(q) or (r and r[9])
	if type(pos) ~= "table" then return nil end
	local cc, cx, cy = WBOT_Posicao()
	if cc == nil then return nil end
	WBOT.qSpawnVisto = WBOT.qSpawnVisto or {}
	local melhor, md = nil, nil
	local passo = pos.passo or 4
	-- o grupo onde estou conta como visitado
	for i = 1, table.getn(pos) - 2, passo do
		local dx, dy = pos[i + 1] - cx, pos[i + 2] - cy
		if pos[i] == cc and dx * dx + dy * dy <= WBOT_Q_SPAWN_LONGE * WBOT_Q_SPAWN_LONGE then
			WBOT.qSpawnVisto[pos[i] .. ":" .. pos[i + 1] .. ":" .. pos[i + 2]] = agora + WBOT_Q_SPAWN_VISTO
		end
	end
	for i = 1, table.getn(pos) - 2, passo do
		local pc, px, py = pos[i], pos[i + 1], pos[i + 2]
		if pc == cc and px and py then
			local k = pc .. ":" .. px .. ":" .. py
			local d = math.sqrt((px - cx) * (px - cx) + (py - cy) * (py - cy))
			if d > WBOT_Q_SPAWN_LONGE and d <= WBOT_Q_SPAWN_MAX and (WBOT.qSpawnVisto[k] or 0) <= agora and (md == nil or d < md) then
				melhor, md = {pc, px, py, k}, d
			end
		end
	end
	if melhor == nil then return nil end
	WBOT.qSpawnVisto[melhor[4]] = agora + WBOT_Q_SPAWN_VISTO
	WBOT.qSpawn = {q = q, ponto = WBOT.qNoPonto, melhor[1], melhor[2], melhor[3], ate = agora + WBOT_Q_SPAWN_VALE, d = md, t = agora, k = melhor[4]}
	WBOT.qErros, WBOT.qOcioso = 0, nil
	if WBOT_Log then pcall(WBOT_Log, string.format("QUEST spawn %s -> %d,%d (%d)", tostring(WBOT.qAlvoNome), melhor[2], melhor[3], math.floor(md))) end
	WBOT.ini = {melhor[1], melhor[2], melhor[3]}
	WBOT.voltando, WBOT.proxAndar = true, 0
	WBOT_IrFim()
	return melhor
end

-- ===== v2.78 (log do Char14, diaria da Moon Dragon): o link da quest e a "casa" do npc.dat (1899,1419), na beira da
-- area dos Fighting Disciple (68 spawns ate 124 de distancia). O bot matava os de perto e ficava parado em "Looking for
-- Fighting Disciple" (as diarias nao estao na WBOT_QROTA, entao nem a troca de spawn da v1.164 valia). Agora, sem nenhum
-- mob do objetivo por WBOT_Q_OCIOSO s, vai ao grupo de spawns mais perto ainda nao visitado (WBOT_QMOBPOS).
WBOT_Q_OCIOSO = 6
WBOT_Q_SPAWN_MAX = 250
WBOT_Q_SPAWN_VALE = 900
WBOT_Q_SPAWN_TRAVADO = 12    -- s sem chegar mais perto = grupo inalcancavel, proximo

function WBOT_QSpawnsDe(q)
	local lst = WBOT_QMOBS and q and WBOT_QMOBS[q]
	if lst == nil or WBOT_QMOBPOS == nil then return nil end
	local r = {passo = 3}
	for _, m in ipairs(lst) do
		local p = WBOT_QMOBPOS[m[1]]
		if p and WBOT_QNomeOk(m[2]) and not WBOT_QNomeFeito(m[2]) then
			for i = 1, table.getn(p) do table.insert(r, p[i]) end
		end
	end
	if table.getn(r) == 0 then return nil end
	return r
end

-- v2.106 (pedido do usuario: o Elite Wolf King nao era achado; o link e o npc.dat dao 415,613 e ele fica perto de
-- 413,626; o bot seguia um Guard of Wolf King e o ponto ia para 397,597): mob que se caca num ponto fixo. Nome do mob =
-- {cena, x, y}. O ponto nao muda (sem troca de grupo de spawns nem "seguir o mob").
WBOT_Q_MOB_PONTO = {
	["Elite Wolf King"] = {1, 413, 626},
}

function WBOT_QMobPonto(nome)
	if type(nome) ~= "string" or nome == "" then return nil end
	if WBOT_Q_MOB_PONTO[nome] then return WBOT_Q_MOB_PONTO[nome] end
	for k, p in pairs(WBOT_Q_MOB_PONTO) do
		if string.find(nome, k, 1, true) then return p end   -- "Kill Elite Wolf King 0/1"
	end
	return nil
end

function WBOT_QSpawnPode(agora)
	if WBOT.qPontoFixo and agora < (WBOT.qPontoFixo.ate or 0) then return false end   -- v2.106
	if not WBOT.modoQuest or WBOT.qNoPonto == nil or WBOT.qAlvoNome == nil or WBOT.qAtual == nil then return false end
	if agora < (WBOT.rotaCaveAte or 0) or agora < (WBOT.atacadoAte or 0) then return false end
	-- em time quem escolhe o lugar e o lider
	if agora < (WBOT.timeQuestAte or 0) and WBOT.time and WBOT.time.temTime and not WBOT.time.souLider then return false end
	return true
end

-- chamado sem mob do objetivo para atacar. true = foi para outro grupo
function WBOT_QSemMob(agora)
	if not WBOT_QSpawnPode(agora) or WBOT.voltando then WBOT.qOcioso = nil; return false end
	if agora - (WBOT.qOcioUlt or 0) > 1.5 then WBOT.qOcioso = nil end   -- acabou de chegar / estava fazendo outra coisa
	WBOT.qOcioUlt = agora
	WBOT.qOcioso = WBOT.qOcioso or agora
	if agora - WBOT.qOcioso < WBOT_Q_OCIOSO then return false end
	local sp = WBOT_QSpawnProximo(agora)
	WBOT.qOcioso = agora
	if sp == nil then return false end
	WBOT_Estado(string.format("No %s here, going to the next spawn (%d,%d)", tostring(WBOT.qAlvoNome), sp[2], sp[3]))
	return true
end

-- correndo ate o alvo: andou 3 desde a ultima conferencia e ainda nao passou de WBOT_Q_INDO s no mesmo alvo
WBOT_Q_INDO = 20
function WBOT_AlvoIndo(agora)
	local p = WBOT.alvoPos
	if p == nil or agora - p[3] > WBOT_Q_INDO then return false end
	local _, x, y = WBOT_Posicao()
	if x == nil or math.abs(x - p[1]) + math.abs(y - p[2]) < 3 then return false end
	p[1], p[2] = x, y
	return true
end

-- mob do objetivo fora do raio: passa o ponto de caca para o grupo de spawns mais perto de mim. true = mudou
function WBOT_QSegueMob(agora, nome)
	if not WBOT_QSpawnPode(agora) or not WBOT_QNomeExato(nome) then return false end
	local pos = WBOT_QSpawnsDe(WBOT.qAtual)
	local c, x, y = WBOT_Posicao()
	if pos == nil or c == nil then return false end
	local mi, md = nil, WBOT_Num("ebRaio", 30)
	for i = 1, table.getn(pos) - 2, 3 do
		local d = math.sqrt((pos[i + 1] - x) * (pos[i + 1] - x) + (pos[i + 2] - y) * (pos[i + 2] - y))
		if pos[i] == c and d < md then mi, md = i, d end
	end
	if mi == nil then return false end
	local k = pos[mi] .. ":" .. pos[mi + 1] .. ":" .. pos[mi + 2]
	if WBOT.qSpawn and WBOT.qSpawn.k == k and WBOT.qSpawn.q == WBOT.qAtual and WBOT.qSpawn.ponto == WBOT.qNoPonto and agora < WBOT.qSpawn.ate then return false end
	WBOT.qSpawn = {q = WBOT.qAtual, ponto = WBOT.qNoPonto, pos[mi], pos[mi + 1], pos[mi + 2], ate = agora + WBOT_Q_SPAWN_VALE, t = agora, k = k}
	WBOT.ini = {pos[mi], pos[mi + 1], pos[mi + 2]}
	if WBOT_Log then pcall(WBOT_Log, string.format("QUEST spawn follow %s -> %d,%d", tostring(nome), pos[mi + 1], pos[mi + 2])) end
	return true
end

-- indo a um grupo sem chegar mais perto: inalcancavel
function WBOT_QSpawnVigia(agora)
	local sp = WBOT.qSpawn
	if sp == nil or sp.d == nil or not WBOT_QSpawnPode(agora) then
		if sp then sp.t = agora end
		return
	end
	local c, x, y = WBOT_Posicao()
	if c ~= sp[1] then return end
	local d = math.sqrt((x - sp[2]) * (x - sp[2]) + (y - sp[3]) * (y - sp[3]))
	local id, _, _, _, _, _, _, _, hp = WBOT_AlvoInfo()
	if d <= WBOT_CHEGOU_VOLTA + 3 then sp.d = nil; return end        -- chegou
	if d < sp.d - 2 or (id and id ~= 0 and hp and hp > 0 and WBOT_EmBatalha(agora)) then
		sp.d, sp.t = math.min(sp.d, d), agora
		return
	end
	if agora - sp.t < WBOT_Q_SPAWN_TRAVADO then return end
	WBOT.qSpawnVisto[sp.k] = agora + WBOT_Q_SPAWN_VALE
	if WBOT_Log then pcall(WBOT_Log, string.format("QUEST spawn %d,%d unreachable", sp[2], sp[3])) end
	if WBOT_QSpawnProximo(agora) == nil then WBOT.qSpawn = nil end
end

-- o mob e de um alvo ja completo?
function WBOT_QNomeFeito(nomeAlvo)
	if nomeAlvo == nil or WBOT.qFeitos == nil then return false end
	-- v1.190: em time no modo Quest ninguem pula mob "ja completo" (o colega ainda precisa dele): o membro ia ajudar o
	-- lider, o filtro soltava o mob e ele voltava ao lider sem parar (loop de follow)
	if WBOT_Agora() < (WBOT.timeQuestAte or 0) then return false end
	nomeAlvo = tostring(nomeAlvo)
	for _, x in ipairs(WBOT.qFeitos) do
		if nomeAlvo == x then return true end
	end
	return false
end

-- mais um TAB sem achar o alvo da quest
-- v1.109: passou do limite = NAO ataca qualquer monstro (antes: 60 s atacando o que aparecesse, mobs sem relacao com
-- a task). Com outra quest marcada livre, deixa esta de lado (WBOT_Q_DEPOIS s); sozinha, continua procurando.
function WBOT_QErro(agora)
	WBOT.qErros = (WBOT.qErros or 0) + 1
	if WBOT.qErros < WBOT_Q_ERROS then return false end
	WBOT.qErros = 0
	-- v2.78: antes de desistir da quest, procura nos outros lugares onde o mob nasce
	if WBOT_QSpawnPode(agora) and not WBOT.voltando and WBOT_QSpawnProximo(agora) then return true end
	if WBOT.qAtual and (WBOT.qLivres or 0) > 1 then
		WBOT.qPular = WBOT.qPular or {}
		WBOT.qPular[WBOT.qAtual] = agora + WBOT_Q_DEPOIS
		WBOT.qMotivo = "Target not found here, next quest"
		WBOT.qNoPonto, WBOT.qIndo = nil, nil
		WBOT_Estado(WBOT.qMotivo)
	end
	return false
end

-- v3.24 (usuario, 01/01, print da aba: "agora tem somente um botao de start, quando era pra ter um em cada tipo de quest"):
-- rota = nil: as marcadas em My quests; true: quests novas (rota); "moon": diarias; "rep": reputacao / repetiveis.
-- Fica em WBOT.qPorRota, que o -wbotr, o Reset do menu e a volta da queda ja guardam.
function WBOT_QModo()
	local m = WBOT.qPorRota
	if m == true then return "rota" end
	return m or "minhas"
end

-- esta quest faz parte do que o botao ligado faz?
function WBOT_QConta(q)
	local m = WBOT_QModo()
	if m == "moon" then return WBOT_MoonEh(q) end
	if m == "rep" then return WBOT.repIds ~= nil and WBOT.repIds[q] == true end
	return WBOT.qSel ~= nil and WBOT.qSel[q] == true
end

function WBOT_QNomeDoId(q)
	for _, v in ipairs(WBOT_QLista()) do if v[1] == q then return tostring(v[2]) end end
	return "quest " .. tostring(q)
end

WBOT_Q_BOTOES = {minhas = {"btQLigar", "Start my quests"}, moon = {"btQDia", "Start dailies"}, rota = {"btQNovas", "Start route"},
	rep = {"btQRepete", "Start reputation"}}

-- so o botao do tipo que esta rodando mostra Stop
function WBOT_QBotoes()
	local m = WBOT.ligado and WBOT.modoQuest and WBOT_QModo() or nil
	for k, v in pairs(WBOT_Q_BOTOES) do
		local b = WBOT_QFilho(v[1])
		if b then b:SetText((k == m) and "Stop" or v[2]) end
	end
end

-- nao comecou: diz por que tambem no chat (o status fica longe do botao)
function WBOT_QRecusa(txt, rotulo)
	WBOT_Estado(txt)
	local lb = rotulo and WBOT_QFilho(rotulo)
	if lb then lb:SetText(txt) end
	pcall(uiClientMsg, "WBOT: " .. txt, true)
end

-- botao de cada tipo: rodando esse = Stop; rodando outra coisa = troca
function WBOT_QBotao(tipo)
	tipo = tipo or "minhas"
	if WBOT.ligado then
		local era = WBOT.modoQuest and WBOT_QModo()
		WBOT_Desligar()
		if era == tipo then return end
	end
	if tipo == "rota" then WBOT_RotaPlay()
	elseif tipo == "minhas" then WBOT_QLigarDesligar()
	else WBOT_QLigarDesligar(tipo) end
	WBOT_QBotoes()
end

-- reputacao / repetiveis: as marcadas; sem marcada, as aceitas; sem aceita, as da ultima vez (vai pegar de novo)
function WBOT_QRepEscolher()
	local marc, aceitas, r = {}, {}, {}
	for _, v in ipairs(WBOT_QLista()) do
		if WBOT_QRepetivel(v[1]) then
			table.insert(aceitas, v[1])
			if WBOT.qSel[v[1]] then table.insert(marc, v[1]) end
		end
	end
	local l = marc
	if l[1] == nil then l = aceitas end
	if l[1] == nil then
		for id in WBOT_Itera(WBOT_GetCfg("WBotQRepIds") or "", "(%d+)") do
			id = tonumber(id)
			if WBOT_QRepetivel(id) and WBOT_QDadorLoc(id) then table.insert(l, id) end
		end
	end
	if l[1] == nil then return nil end
	for _, id in ipairs(l) do r[id] = true; WBOT.qSel[id] = true end
	WBOT_SetCfg("WBotQRepIds", table.concat(l, ","))
	pcall(WBOT_QSalvarSelG)
	return r
end

-- nenhuma repetivel comigo: vai a quem da pegar de novo. true = cuidou
function WBOT_QRepPegar(agora)
	if WBOT_QModo() ~= "rep" or WBOT.repIds == nil or WBOT.qProx or WBOT.qReaceitar then return false end
	local melhor, n, dist = nil, nil, nil
	for id in pairs(WBOT.repIds) do
		local l = WBOT_QDadorLoc(id)
		if l and not WBOT_QAceitaJa(id) and ((WBOT.rotaPular or {})[id] or 0) <= agora then
			local d = WBOT_QDist(l)
			if dist == nil or d < dist then melhor, n, dist = id, l, d end
		end
	end
	if melhor == nil then return false end
	WBOT.qProx = {npc = {n[1], n[2], n[3], n[4], n[5]}, ate = agora + 240 + math.min(dist, 3000) / 2, falas = 0, proxFalar = agora,
		tentou = {}, alvo = melhor, rep = true, sync = true}      -- sync: so essa quest, sem as outras do NPC
	WBOT_Estado("Reputation: going to " .. tostring(n[4]) .. " to take it again")
	return true
end

function WBOT_QLigarDesligar(rota)
	if WBOT.ligado then WBOT_Desligar() return end
	WBOT_QCarregarSel()
	WBOT.repIds = nil
	if rota == "moon" then
		local lv = WBOT_MoonNivel()
		if lv < WBOT_MOON_NIVEL then
			return WBOT_QRecusa("Moon Dragon dailies need level " .. WBOT_MOON_NIVEL .. " (you are " .. lv .. ")", "lbQMoonSt")
		end
		WBOT.qPorRota = "moon"
		local tem = WBOT_MoonPendente()
		WBOT.qPorRota = nil
		if not tem then return WBOT_QRecusa("Moon Dragon dailies: nothing left today", "lbQMoonSt") end
	elseif rota == "rep" then
		local r = WBOT_QRepEscolher()
		if r == nil then
			return WBOT_QRecusa("Reputation: take one first (Reputation Merchant, Sun Nan...)", "lbQRepSt")
		end
		WBOT.repIds = r
	elseif not rota then
		local alguma = false
		for _, v in ipairs(WBOT_QLista()) do if WBOT.qSel[v[1]] then alguma = true end end
		if not alguma then return WBOT_QRecusa("My quests: check a quest in the list first") end
	end
	WBOT_LigarDesligar()
	if not WBOT.ligado then return end
	WBOT.modoQuest = true
	WBOT.caveRun = nil   -- v1.149: o modo Quest manda
	WBOT.qAtual, WBOT.qPular, WBOT.qNoPonto, WBOT.qIndo, WBOT.qPos = nil, {}, nil, nil, nil
	WBOT.qEntregando, WBOT.qConcluir, WBOT.qEsconder = nil, nil, nil
	WBOT.qCave, WBOT.qCaveDentro, WBOT.qSair, WBOT.qRota, WBOT.semCaca = nil, nil, nil, nil, false
	WBOT.qReaceitar, WBOT.qAceitar = nil, nil
	-- v2.273: a ida ao NPC da quest da rota sobrevivia ao Stop/Start (ate 20 min): escolhe de novo
	WBOT.qProx, WBOT.rotaAtual, WBOT.rotaAntesAte = nil, nil, nil
	WBOT.moonAte, WBOT.moonLogN = nil, nil   -- v3.15
	WBOT.qMorto, WBOT.qReviveu, WBOT.qDescReviver, WBOT.qProxReviver = false, nil, nil, 0
	WBOT.qProxAndar, WBOT.qProxFalar = 0, 0
	WBOT.qPorRota = rota or nil
	WBOT_QBotoes()
	WBOT_Estado(({rota = "Quest route: starting", moon = "Moon Dragon dailies: starting", rep = "Reputation quests: starting"})[WBOT_QModo()]
		or "Quests: starting")
end

-- true = selecionou um alvo para defender (a caca segue e ataca)
-- v1.115: modo Quest com quest marcada pronta para entregar? (cache de 1 s)
function WBOT_QTemEntrega(agora)
	if not WBOT.modoQuest then return false end
	if agora < (WBOT.qTemEntregaAte or 0) then return WBOT.qTemEntrega end
	WBOT.qTemEntregaAte = agora + 1
	local r = false
	for _, v in ipairs(WBOT_QLista()) do
		if WBOT.qSel and WBOT.qSel[v[1]] and uiTaskCanFinishTask(v[1]) == true then r = true; break end
	end
	WBOT.qTemEntrega = r
	return r
end

-- v2.0: tenho alguma quest marcada na lista (fazer ou entregar) que nao esta de lado? (membro do time sem o lider)
function WBOT_QTemPropria(agora)
	if WBOT.qSel == nil then WBOT_QCarregarSel() end
	for _, v in ipairs(WBOT_QLista()) do
		if WBOT.qSel[v[1]] and ((WBOT.qPular or {})[v[1]] or 0) <= agora then return true end
	end
	return false
end
