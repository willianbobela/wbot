-- v2.119: aba Cyclopedia: todos os itens do jogo por categoria (m_Type), com icone, descricao, quests envolvidas
-- e quem dropa. Dados em ui/wbot_cyc_o.lua (client oficial) / ui/wbot_cyc_n.lua (Nimbus), gerados por
-- ferramentas/evtool/wbot_cyclo.py e carregados com dofile na 1a vez que a aba abre:
--   WBOT_CYC.I[id] = {tipo, nivel, cor, item_de_quest, "icone", "nome", "desc", {pedem}, {usam}, {dao},
--                     {npc, fonte, ...}, total}   fonte 1 = drop de quest, 2 = drop do servidor (so Nimbus)
--   WBOT_CYC.Q[quest] = {"nome", nivel};  WBOT_CYC.N[npc] = {"nome", nivel}
-- Quem dropa junta os dados com o Bestiary (drops vistos pelos personagens do PC, pelo nome do item).

WBOT_CYC_LINHAS = 7      -- itens por pagina
WBOT_CYC_QLINHAS = 5     -- linhas de quests
WBOT_CYC_MLINHAS = 5     -- linhas de quem dropa
WBOT_CYC_DLINHAS = 6     -- linhas da descricao
WBOT_CYC_DLARG = 50      -- letras por linha da descricao

WBOT_CYC_CATS = {
	{"Weapons", {1}},
	{"Assistant talismans", {2}},
	{"Armor", {3, 4, 5, 6, 7, 8}},
	{"Jewelry", {9, 10}},
	{"Potions", {20, 21, 24}},
	{"Gems", {183, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39}},
	{"Refining", {40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 53, 54, 55, 56, 57, 65, 72, 73, 74, 75, 96, 120, 121}},
	{"Pets and mounts", {50, 52, 70, 107, 150, 160}},
	{"Packages", {80, 93, 94, 98}},
	{"Scrolls and charms", {59, 60, 61, 90, 91, 92, 95, 97, 99, 101, 102, 103, 104, 105, 106, 108, 109, 130, 140,
		170, 171, 172, 180, 181, 182, 184, 185, 186, 187, 188, 189, 190, 191, 192}},
	{"Quest items", {}},
	{"Others", {}},
}
WBOT_CYC_CAT_QUEST = 11
WBOT_CYC_CAT_OUTROS = 12
WBOT_CYC_PARTES = {{nil, "all"}, {3, "Robe"}, {4, "Armguard"}, {5, "Boots"}, {6, "Cuff"}, {7, "Kneepad"}, {8, "Belt"}}
WBOT_CYC_TIPOS = {[1] = "Weapon", [2] = "Assistant talisman", [3] = "Robe", [4] = "Armguard", [5] = "Boots",
	[6] = "Cuff", [7] = "Kneepad", [8] = "Belt", [9] = "Ring", [10] = "Amulet", [20] = "HP potion",
	[21] = "MP potion", [24] = "Energy", [50] = "Pet", [52] = "Mount", [70] = "Pet food", [80] = "Egg / box",
	[96] = "Titanium Stone", [98] = "Package", [100] = "Pill", [150] = "Pet Meta Scroll", [183] = "Inlay gem",
	[184] = "Skill scroll"}
WBOT_CYC_CORES = {[0] = "White", [1] = "Green", [2] = "Blue", [3] = "Golden"}

function WBOT_CycArquivo()
	return (WBOT_FORM_OBJ == nil) and "wbot_cyc_n.lua" or "wbot_cyc_o.lua"
end

-- carrega os dados (uma vez por carga do WBOT)
function WBOT_CycDados()
	if WBOT.cycCarregado then return WBOT_CYC ~= nil end
	WBOT.cycCarregado = true
	WBOT_CYC = nil
	local arq = (WBOT_CFG_DIR or "ui/") .. WBOT_CycArquivo()
	local okA, f = pcall(io.open, arq, "r")
	if not okA or f == nil then   -- sem o arquivo: a aba avisa (nao e erro)
		WBOT.cycErro = "missing"
		return false
	end
	f:close()
	local ok, err = pcall(dofile, arq)
	if not ok or WBOT_CYC == nil then
		WBOT.cycErro = tostring(err or "no data")
		WBOT_Log("CYC could not load " .. WBOT_CycArquivo() .. ": " .. WBOT.cycErro)
		return false
	end
	WBOT.cycCat = {}
	for k, c in ipairs(WBOT_CYC_CATS) do
		for _, t in ipairs(c[2]) do WBOT.cycCat[t] = k end
	end
	return true
end

function WBOT_CycCategoriaDe(it)
	local c = WBOT.cycCat and WBOT.cycCat[it[1]]
	if c then return c end
	if it[4] == 1 or it[1] == -1 or it[1] == 200 or it[1] == 210 then return WBOT_CYC_CAT_QUEST end
	return WBOT_CYC_CAT_OUTROS
end

function WBOT_CycNum(nome)
	local eb = WBOT_Filho(nome)
	return eb and tonumber(eb:getText() or "")
end

function WBOT_CycLista()
	local cat, busca, parte = WBOT.cycCatSel, WBOT.cycBusca or "", WBOT.cycParte or 1
	local lv1, lv2 = WBOT.cycLv1, WBOT.cycLv2
	local chave = table.concat({tostring(cat), busca, tostring(parte), tostring(lv1), tostring(lv2)}, "|")
	if WBOT.cycLista and WBOT.cycListaChave == chave then return WBOT.cycLista end
	local l = {}
	if WBOT_CYC and (cat or busca ~= "") then
		local b = string.lower(busca)
		local pt = (cat == 3) and WBOT_CYC_PARTES[parte] and WBOT_CYC_PARTES[parte][1]
		for id, it in pairs(WBOT_CYC.I) do
			local ok = true
			if cat and WBOT_CycCategoriaDe(it) ~= cat then ok = false end
			if ok and pt and it[1] ~= pt then ok = false end
			if ok and b ~= "" and string.find(string.lower(it[6]), b, 1, true) == nil then ok = false end
			if ok and lv1 and it[2] < lv1 then ok = false end
			if ok and lv2 and it[2] > lv2 then ok = false end
			if ok then table.insert(l, id) end
		end
		local I = WBOT_CYC.I
		local function semNome(x) return string.sub(I[x][6], 1, 9) == "(no name)" end   -- itens sem traducao no fim
		table.sort(l, function(a, c)
			local sa, sc = semNome(a), semNome(c)
			if sa ~= sc then return sc end
			if I[a][2] ~= I[c][2] then return I[a][2] < I[c][2] end
			if I[a][6] ~= I[c][6] then return I[a][6] < I[c][6] end
			return a < c
		end)
	end
	WBOT.cycLista, WBOT.cycListaChave = l, chave
	return l
end

function WBOT_CycIcone(it)
	if it and it[5] and it[5] ~= "" then
		local ok, img = pcall(SAPI.GetImage, it[5])
		if ok and img then return img end
	end
	return 0
end

function WBOT_CycTexto(nome, txt)
	local c = WBOT_Filho(nome)
	if c then c:SetText(txt or "") end
	return c
end

function WBOT_CycMostrar(nome, sim)
	local c = WBOT_Filho(nome)
	if c then if sim then c:Show() else c:Hide() end end
	return c
end

function WBOT_CycNomeLinha(id, it)
	if it[2] and it[2] > 0 then return string.format("Lv%d %s", it[2], it[6]) end
	return it[6]
end

function WBOT_CycDesenhar()
	local tem = WBOT_CycDados()
	local l = WBOT_CycLista()
	local n = table.getn(l)
	local pg = WBOT.cycPag or 0
	local paginas = math.max(1, math.ceil(n / WBOT_CYC_LINHAS))
	if pg >= paginas then pg = paginas - 1 end
	if pg < 0 then pg = 0 end
	WBOT.cycPag = pg
	WBOT.cycLinhas = {}
	for i = 1, WBOT_CYC_LINHAS do
		local id = l[pg * WBOT_CYC_LINHAS + i]
		WBOT.cycLinhas[i] = id
		local bt = WBOT_Filho("btCy" .. i)
		local ic = WBOT_Filho("btCyI" .. i)
		if id then
			local it = WBOT_CYC.I[id]
			if bt then bt:SetText(((id == WBOT.cycSel) and "> " or "") .. WBOT_CycNomeLinha(id, it)); bt:Show() end
			if ic then pcall(function() ic:SetNormalImage(WBOT_CycIcone(it)) end); ic:Show() end
		else
			if bt then bt:Hide() end
			if ic then ic:Hide() end
		end
	end
	for k, c in ipairs(WBOT_CYC_CATS) do
		WBOT_CycTexto("btCyC" .. k, ((WBOT.cycCatSel == k) and "> " or "") .. c[1])
	end
	WBOT_CycMostrar("btCyParte", WBOT.cycCatSel == 3)
	WBOT_CycTexto("btCyParte", "Part: " .. WBOT_CYC_PARTES[WBOT.cycParte or 1][2])
	if not tem then
		WBOT_CycTexto("lbCyCont", "data file missing")
	elseif WBOT.cycCatSel == nil and (WBOT.cycBusca or "") == "" then
		WBOT_CycTexto("lbCyCont", "choose a category or search")
	else
		WBOT_CycTexto("lbCyCont", n .. " items")
	end
	WBOT_CycTexto("lbCyPag", string.format("%d/%d", pg + 1, paginas))
	WBOT_CycDetalhe()
end

-- quebra o texto em linhas de ate "larg" letras (por palavra)
function WBOT_CycQuebrar(txt, larg)
	local linhas, atual = {}, ""
	for p in WBOT_Itera(txt or "", "%S+") do
		if atual == "" then
			atual = p
		elseif string.len(atual) + 1 + string.len(p) <= larg then
			atual = atual .. " " .. p
		else
			table.insert(linhas, atual)
			atual = p
		end
		while string.len(atual) > larg do
			table.insert(linhas, string.sub(atual, 1, larg))
			atual = string.sub(atual, larg + 1)
		end
	end
	if atual ~= "" then table.insert(linhas, atual) end
	return linhas
end

-- quests do item: {{"Needs"|"Use"|"Reward", quest}, ...}
function WBOT_CycQuests(it)
	local r = {}
	for _, par in ipairs({{8, "Needs"}, {9, "Use"}, {10, "Reward"}}) do
		for _, q in ipairs(it[par[1]] or {}) do table.insert(r, {par[2], q}) end
	end
	return r
end

-- quem dropa: dados (quest / servidor) + Bestiary (visto), um por nome de mob
function WBOT_CycMobs(it)
	local por, lst = {}, {}
	local function pega(nome)
		local e = por[nome]
		if e == nil then
			e = {nome = nome, lev = 0}
			por[nome] = e
			table.insert(lst, e)
		end
		return e
	end
	local d = it[11] or {}
	local k = 1
	while d[k] do
		local npc = WBOT_CYC.N[d[k]]
		if npc then
			local e = pega(npc[1])
			e.lev = npc[2] or 0
			if d[k + 1] == 1 then e.quest = true else e.server = true end
		end
		k = k + 2
	end
	local okB, B = pcall(WBOT_BestVista)
	if okB and B and B.mobs then
		for nome, m in pairs(B.mobs) do
			local x = m.drops and m.drops[it[6]]
			if x and (x.n or 0) > 0 then
				local e = pega(nome)
				e.visto, e.kills = x.n, m.kills or 0
				if e.lev == 0 then
					local okN, lv = pcall(WBOT_BestNivel, nome, m)
					if okN and lv then e.lev = lv end
				end
			end
		end
	end
	table.sort(lst, function(a, b)
		if (a.visto or 0) ~= (b.visto or 0) then return (a.visto or 0) > (b.visto or 0) end
		if (a.quest and 1 or 0) ~= (b.quest and 1 or 0) then return a.quest == true end
		if a.lev ~= b.lev then return a.lev < b.lev end
		return a.nome < b.nome
	end)
	return lst
end

function WBOT_CycDetalhe()
	local id = WBOT.cycSel
	local it = id and WBOT_CYC and WBOT_CYC.I[id]
	local det = {"btCyIco", "lbCyNome", "lbCySub", "lbCyQTit", "btCyQCima", "btCyQBaixo", "lbCyMTit", "btCyMCima",
		"btCyMBaixo", "lbCyMNota"}
	for k = 1, WBOT_CYC_DLINHAS do table.insert(det, "lbCyD" .. k) end
	for k = 1, WBOT_CYC_QLINHAS do table.insert(det, "lbCyQ" .. k) end
	for k = 1, WBOT_CYC_MLINHAS do table.insert(det, "btCyM" .. k) end
	for _, nm in ipairs(det) do WBOT_CycMostrar(nm, it ~= nil) end
	if it == nil then
		local msg = "Click an item on the list."
		if WBOT_CYC == nil then msg = "Data file " .. WBOT_CycArquivo() .. " not found in ui/." end
		WBOT_CycTexto("lbCyVazio", msg)
		return
	end
	WBOT_CycTexto("lbCyVazio", "")
	local ic = WBOT_Filho("btCyIco")
	if ic then pcall(function() ic:SetNormalImage(WBOT_CycIcone(it)) end) end
	WBOT_CycTexto("lbCyNome", it[6])
	local sub = {WBOT_CYC_TIPOS[it[1]] or ((it[1] >= 0) and ("Type " .. it[1]) or "No type")}
	if it[2] > 0 then table.insert(sub, "Lv " .. it[2]) end
	table.insert(sub, WBOT_CYC_CORES[it[3]] or ("Color " .. it[3]))
	if it[4] == 1 then table.insert(sub, "quest item") end
	table.insert(sub, "ID " .. id)
	WBOT_CycTexto("lbCySub", table.concat(sub, " - "))
	-- descricao
	local dl = WBOT_CycQuebrar(it[7], WBOT_CYC_DLARG)
	if table.getn(dl) == 0 then dl = {"No description."} end
	if table.getn(dl) > WBOT_CYC_DLINHAS then
		dl[WBOT_CYC_DLINHAS] = string.sub(dl[WBOT_CYC_DLINHAS], 1, WBOT_CYC_DLARG - 3) .. "..."
	end
	for k = 1, WBOT_CYC_DLINHAS do WBOT_CycTexto("lbCyD" .. k, dl[k] or "") end
	-- quests
	local ql = WBOT_CycQuests(it)
	local nq = table.getn(ql)
	local qi = math.max(0, math.min(WBOT.cycQIni or 0, nq - WBOT_CYC_QLINHAS))
	WBOT.cycQIni = qi
	WBOT_CycTexto("lbCyQTit", (nq > WBOT_CYC_QLINHAS)
		and string.format("Quests (%d-%d of %d)", qi + 1, math.min(nq, qi + WBOT_CYC_QLINHAS), nq)
		or string.format("Quests (%d)", nq))
	WBOT_CycMostrar("btCyQCima", nq > WBOT_CYC_QLINHAS)
	WBOT_CycMostrar("btCyQBaixo", nq > WBOT_CYC_QLINHAS)
	for k = 1, WBOT_CYC_QLINHAS do
		local e = ql[qi + k]
		local txt = ""
		if e then
			local q = WBOT_CYC.Q[e[2]]
			if q then
				txt = string.format("%s: %s (Lv%d) #%d", e[1], q[1], q[2] or 0, e[2])
			else
				txt = string.format("%s: quest #%d", e[1], e[2])
			end
		elseif k == 1 and nq == 0 then
			txt = "No quest uses this item."
		end
		WBOT_CycTexto("lbCyQ" .. k, txt)
	end
	-- quem dropa
	local ml = WBOT_CycMobs(it)
	WBOT.cycMobs = ml
	local nm = table.getn(ml)
	local mi = math.max(0, math.min(WBOT.cycMIni or 0, nm - WBOT_CYC_MLINHAS))
	WBOT.cycMIni = mi
	WBOT_CycTexto("lbCyMTit", (nm > WBOT_CYC_MLINHAS)
		and string.format("Dropped by (%d-%d of %d)", mi + 1, math.min(nm, mi + WBOT_CYC_MLINHAS), nm)
		or string.format("Dropped by (%d)", nm))
	WBOT_CycMostrar("btCyMCima", nm > WBOT_CYC_MLINHAS)
	WBOT_CycMostrar("btCyMBaixo", nm > WBOT_CYC_MLINHAS)
	for k = 1, WBOT_CYC_MLINHAS do
		local e = ml[mi + k]
		local bt = WBOT_Filho("btCyM" .. k)
		if e and bt then
			local f = {}
			if e.quest then table.insert(f, "quest drop") end
			if e.server then table.insert(f, "server") end
			if e.visto then
				table.insert(f, string.format("seen %dx (%.1f%%)", e.visto,
					(e.kills and e.kills > 0) and (100 * e.visto / e.kills) or 0))
			end
			local lv = (e.lev and e.lev > 0) and ("Lv" .. e.lev .. " ") or ""
			bt:SetText(lv .. e.nome .. " - " .. table.concat(f, ", "))
			bt:Show()
		elseif bt then
			if k == 1 and nm == 0 then
				bt:SetText("No known drop (not seen in the Bestiary yet).")
				bt:Show()
			else
				bt:Hide()
			end
		end
	end
	local nota = WBOT.cycNota
	if nota == nil then
		local resto = (it[12] or 0) - table.getn(it[11] or {}) / 2
		if resto > 0 then
			nota = string.format("+%d more NPCs on the server. Click a seen mob = Bestiary.", resto)
		elseif WBOT_FORM_OBJ ~= nil then
			nota = "Official: server drops unknown; 'seen' comes from the Bestiary."
		else
			nota = "Click a mob seen in the Bestiary to open it there."
		end
	end
	WBOT_CycTexto("lbCyMNota", nota)
end

function WBOT_CycCategoria(k)
	if WBOT.cycCatSel == k then WBOT.cycCatSel = nil else WBOT.cycCatSel = k end
	WBOT.cycPag = 0
	WBOT_CycDesenhar()
end

function WBOT_CycLerFiltros()
	local eb = WBOT_Filho("ebCyBusca")
	local b = eb and eb:getText() or ""
	b = string.gsub(b, "^%s+", "")
	b = string.gsub(b, "%s+$", "")
	WBOT.cycBusca = b
	WBOT.cycLv1 = WBOT_CycNum("ebCyLv1")
	WBOT.cycLv2 = WBOT_CycNum("ebCyLv2")
end

function WBOT_CycBuscar()
	WBOT_CycLerFiltros()
	WBOT.cycPag = 0
	WBOT_CycDesenhar()
end

function WBOT_CycLimpar()
	for _, n in ipairs({"ebCyBusca", "ebCyLv1", "ebCyLv2"}) do
		local eb = WBOT_Filho(n)
		if eb then pcall(function() eb:SetText("") end) end
	end
	WBOT.cycBusca, WBOT.cycLv1, WBOT.cycLv2, WBOT.cycParte = "", nil, nil, 1
	WBOT.cycPag = 0
	WBOT_CycDesenhar()
end

-- v2.285: aberta por outra aba (Gear, "Where") ja no item procurado
function WBOT_CycProcurar(nome, id)
	WBOT_Pagina("cyc")
	WBOT.cycCatSel = nil
	WBOT_CycLimpar()
	local eb = WBOT_Filho("ebCyBusca")
	if eb then pcall(function() eb:SetText(nome) end) end
	WBOT.cycBusca, WBOT.cycPag = nome, 0
	for i, x in ipairs(WBOT_CycLista()) do
		if x == id or (id == nil and WBOT_CYC.I[x][6] == nome) then
			WBOT.cycSel, WBOT.cycPag = x, math.floor((i - 1) / WBOT_CYC_LINHAS)
			WBOT.cycQIni, WBOT.cycMIni, WBOT.cycNota = 0, 0, nil
			break
		end
	end
	WBOT_CycDesenhar()
end

function WBOT_CycParte()
	WBOT.cycParte = math.mod(WBOT.cycParte or 1, table.getn(WBOT_CYC_PARTES)) + 1
	WBOT.cycPag = 0
	WBOT_CycDesenhar()
end

function WBOT_CycPagina(d)
	WBOT.cycPag = (WBOT.cycPag or 0) + d
	WBOT_CycDesenhar()
end

function WBOT_CycLinha(i)
	local id = WBOT.cycLinhas and WBOT.cycLinhas[i]
	if id then
		WBOT.cycSel = id
		WBOT.cycQIni, WBOT.cycMIni, WBOT.cycNota = 0, 0, nil
		WBOT_CycDesenhar()
	end
end

function WBOT_CycRolar(qual, d)
	if qual == "q" then
		WBOT.cycQIni = (WBOT.cycQIni or 0) + d * 3
	else
		WBOT.cycMIni = (WBOT.cycMIni or 0) + d * 3
	end
	WBOT_CycDetalhe()
end

-- clique num mob: abre a ficha dele no Bestiary (so os que ja foram mortos com o WBOT)
function WBOT_CycMob(k)
	local e = WBOT.cycMobs and WBOT.cycMobs[(WBOT.cycMIni or 0) + k]
	if e == nil then return end
	local okB, B = pcall(WBOT_BestVista)
	local m = okB and B and B.mobs and B.mobs[e.nome]
	if m == nil or (m.kills or 0) <= 0 then
		WBOT.cycNota = e.nome .. " was not killed with the WBOT yet (not in the Bestiary)."
		WBOT_CycDetalhe()
		WBOT.cycNota = nil
		return
	end
	WBOT.bestAba = WBOT_BestEhBoss(e.nome, m) and "boss" or "mob"
	local area = nil
	for a in pairs(WBOT_BestAreasMob(e.nome, m)) do
		if area == nil or a < area then area = a end
	end
	WBOT.bestArea = area
	WBOT.bestSel = e.nome
	WBOT.bestDropIni = 0
	local l = WBOT_BestLista()
	WBOT.bestPag = 0
	for i, nome in ipairs(l) do
		if nome == e.nome then WBOT.bestPag = math.floor((i - 1) / WBOT_BEST_LINHAS) end
	end
	WBOT_Pagina("best")
end
