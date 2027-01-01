-- WBOT modulo 59_gear: v2.269 aba Gear: relatorio do equipamento de todos os personagens.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)
-- Pedido do usuario: saber de cada personagem se usa itens do level e da cor certa, se estao identificados, o que falta
-- e onde esta uma peca melhor. Ordem de escolha (usuario): defesa e level que ja pode usar; depois a cor (conjunto roxo,
-- golden, blue, green, white).
-- Cada WBOT grava ui/wbot_gear_<mundo>_<nome>.txt (vestido + equipamento da bolsa) quando muda, e a hora a cada minuto:
--   v 1 | nome X | mundo W | nivel N | classe chave nome | hora os.time | livres N
--   e posicao <item> / b <item>     <item> = oid cid nome icone cor plus nivel_do_item ident bound trancado gema attrib
--   g cor quantos                    Identify Gems na bolsa
--   fim                              (posicao 0-12 = WBOT_CARTAO_PARTES; valor desconhecido = "-")
-- ui/wbot_gear_lista.txt = nomes desses arquivos (o Lua do jogo nao lista pastas).
-- Campos do jogo conferidos em 10 personagens do oficial (27/12, ui/wbot_gearraw_<nome>.txt = todos os campos, uma vez por
-- carga): Color 0-7; ColorActive 0 = branco, 1 = nao identificado, 2 ou mais = identificado; Bind 1 = bound (a funcao
-- uiItemUpdate_GetItemBindType so vale para a bolsa: diz "livre" para tudo que esta vestido); Level = nivel da peca (o
-- UpdateLevel da roupa e sempre 1; na arma e o nivel do encantamento). WBOT_GEAR_CERTO = false poria "?" de novo.
-- Dados das pecas: ui/wbot_gear_o.lua / _n.lua (ferramentas/evtool/wbot_gear_dados.py), so quando a aba abre.

WBOT_GEAR_CERTO = true
WBOT_GEAR_GEMA = {[30] = 1, [33] = 2, [36] = 3, [37] = 4, [34] = 5, [31] = 6, [39] = 7}   -- m_Type da Identify Gem -> cor
WBOT_GEAR_CADA = 5           -- s entre leituras do proprio equipamento
WBOT_GEAR_REGRAVA = 60       -- s: regrava a hora mesmo sem mudar nada
WBOT_GEAR_ESPERA = 20        -- s depois de carregar aceitando "nada vestido" como verdade
WBOT_GEAR_RELER = 10         -- s entre leituras dos arquivos com a aba aberta
WBOT_GEAR_LINHAS = 15
WBOT_GEAR_FAZER = 8          -- v2.285: linhas do que arrumar por pagina
WBOT_GEAR_LISTA = "wbot_gear_lista.txt"
WBOT_GEAR_POS = {[0] = {3, "Robe"}, {8, "Belt"}, {6, "Cuff"}, {4, "Armguard"}, {7, "Kneepad"}, {1, "Weapon"}, {2, "Assistant 1"},
	{2, "Assistant 2"}, {5, "Boots"}, {10, "Amulet 1"}, {10, "Amulet 2"}, {9, "Ring 1"}, {9, "Ring 2"}}
WBOT_GEAR_ORDEM = {5, 0, 3, 8, 2, 4, 1, 11, 12, 9, 10, 6, 7}   -- ordem na tela
WBOT_GEAR_CLASSE = {mago = 0, monge = 1, assassino = 2, fada = 3, tamer = 4}
WBOT_GEAR_CORES = {[0] = "White", "Green", "Blue", "Golden", "Dark golden", "Sky blue", "Jade green", "Platinum"}
-- formulas do game_server (cre_data.cpp: _ItemGetArmor, ItemGetArmor, ItemGetWeaponDPS) e data_itemsmith.csv
WBOT_GEAR_DEF_CLASSE = {[0] = 0.2, 0.45, 0.3, 0.22, 0.25}
WBOT_GEAR_DEF_COR = {[0] = 0, 0, 0.08, 0.15, 0.18, 0.21, 0.23, 0.25}
WBOT_GEAR_DEF_PARTE = {[3] = 0.25, [4] = 0.15, [5] = 0.2, [6] = 0.1, [7] = 0.15, [8] = 0.15}
WBOT_GEAR_ATQ_CLASSE = {[0] = 1.35, 1, 1.25, 1.1, 0.95}
WBOT_GEAR_ATQ_COR = {[0] = 1, 1, 1.25, 1.5, 1.75, 2, 2.25, 2.5}
WBOT_GEAR_JOIA_COR = {[0] = 0.5, 1, 1.5, 2, 2.5, 3, 3.5, 4}   -- anel/amuleto: sem defesa; vale o tamanho do atributo
WBOT_GEAR_MAIS = {[0] = 1, 1.05, 1.1, 1.15, 1.25, 1.35, 1.45, 1.6, 1.75, 1.9, 2.1, 2.3, 2.5}
WBOT_GEAR_MAIS_ATQ = {[0] = 0, 0, 0, 0, 10, 15, 20, 60, 80, 100, 160, 200, 250}

-- ===== gravar o proprio equipamento =====
function WBOT_GearArq(mundo, nome)
	local w = string.gsub(mundo, "[^%w]", "_")
	local n = string.gsub(nome, "[^%w]", "_")
	return "wbot_gear_" .. w .. "_" .. n .. ".txt"
end

-- verdadeiro/falso/numero do jogo -> "1" / "0" / "-" (nao sei)
function WBOT_GearSim(v)
	if v == nil then return "-" end
	if v == true or (type(v) == "number" and v ~= 0) then return "1" end
	return "0"
end

function WBOT_GearBound(oid, info)
	if info and type(info.Bind) == "number" then return (info.Bind == 1) and "1" or "0" end
	if uiItemUpdate_GetItemBindType and EV_ITEM_BINDTYPE_BINDED ~= nil then
		local ok, b = pcall(uiItemUpdate_GetItemBindType, oid)
		if ok and b ~= nil then return (b == EV_ITEM_BINDTYPE_BINDED) and "1" or "0" end
	end
	return "-"
end

-- campos do item, separados por TAB
function WBOT_GearItem(oid, cid, info, classe)
	local function num(v) return tostring(tonumber(v) or "-") end
	info = info or {}
	local gema, ident = 0, "-"
	local at = tonumber(info.ColorActive)
	if at and at >= 1 then ident = (at >= 2) and "1" or "0" end
	for _, k in ipairs({"GemmyAttribId1", "GemmyAttribId2"}) do
		if (tonumber(info[k]) or 0) > 0 then gema = 1 end
	end
	return table.concat({tostring(oid), tostring(cid), WBOT_CartaoTexto(classe.Name), WBOT_CartaoTexto(classe.Icon), num(info.Color),
		num(info.SmithingLevel), num(info.Level), ident, WBOT_GearBound(oid, info),
		WBOT_GearSim(info.IsLocked), tostring(gema), num(info.ColorAttribId)}, "\t")
end

function WBOT_GearCru(onde, oid, cid, info, classe)
	local l = {}
	for k, v in pairs(info or {}) do
		if type(v) ~= "table" and type(v) ~= "userdata" and type(v) ~= "function" then table.insert(l, tostring(k) .. "=" .. tostring(v)) end
	end
	table.sort(l)
	return string.format("%s oid=%s id=%s %s bound=%s | %s", onde, tostring(oid), tostring(cid), tostring(classe.Name),
		WBOT_GearBound(oid, info), table.concat(l, " "))
end

function WBOT_GearLer()
	local L, cru, vestidos = {}, {}, 0
	local function classeDe(cid)
		local ok, cl = pcall(uiItemGetItemClassInfoByTableIndex, cid)
		if ok and type(cl) == "table" then return cl end
		return {}
	end
	for i = 0, 12 do
		local parte = _G["EV_EQUIP_PART_" .. WBOT_CARTAO_PARTES[i]]
		if parte ~= nil and uiItemGetCurEquipItemByPart then
			local ok, oid, cid = pcall(uiItemGetCurEquipItemByPart, parte)
			if ok and oid and oid ~= 0 and cid and cid ~= 0 then
				local info = nil
				for _, f in ipairs({uiItemGetEquipedItemInfoByObjectId or false, uiItemGetBagItemInfoByObjectId or false}) do
					if info == nil and f then
						local ok2, v = pcall(f, oid)
						if ok2 and type(v) == "table" then info = v end
					end
				end
				local cl = classeDe(cid)
				vestidos = vestidos + 1
				table.insert(L, "e\t" .. i .. "\t" .. WBOT_GearItem(oid, cid, info, cl))
				table.insert(cru, WBOT_GearCru("worn " .. i, oid, cid, info, cl))
			end
		end
	end
	local lst, livres = WBOT_BolsaItens()
	local gemas = {}
	for _, it in ipairs(lst) do
		local cl = classeDe(it.cid)
		local tp = tonumber(cl.Type)
		if tp and tp >= 1 and tp <= 10 then
			local ok2, info = pcall(uiItemGetBagItemInfoByObjectId, it.oid)
			if not ok2 or type(info) ~= "table" then info = nil end
			table.insert(L, "b\t" .. WBOT_GearItem(it.oid, it.cid, info, cl))
			table.insert(cru, WBOT_GearCru("bag", it.oid, it.cid, info, cl))
		elseif tp and WBOT_GEAR_GEMA[tp] then
			local ok2, info = pcall(uiItemGetBagItemInfoByObjectId, it.oid)
			local q = ok2 and type(info) == "table" and tonumber(info.Count) or 1
			gemas[WBOT_GEAR_GEMA[tp]] = (gemas[WBOT_GEAR_GEMA[tp]] or 0) + math.max(1, q)
		end
	end
	for cor = 1, 7 do
		if gemas[cor] then table.insert(L, "g\t" .. cor .. "\t" .. gemas[cor]) end
	end
	return L, livres, vestidos, cru
end

-- o Lua do jogo nao lista pastas: cada personagem acrescenta o nome do arquivo dele
function WBOT_GearRegistrar(arq)
	local p = WBOT_CFG_DIR .. WBOT_GEAR_LISTA
	local ok, f = pcall(io.open, p, "r")
	if ok and f then
		for l in f:lines() do
			if string.gsub(l, "\r$", "") == arq then f:close(); return end
		end
		f:close()
	end
	ok, f = pcall(io.open, p, "a")
	if ok and f then f:write(arq .. "\n"); f:close() end
end

function WBOT_GearTick(agora)
	local G = WBOT.gear
	if G == nil then G = {ini = agora, prox = 0}; WBOT.gear = G end
	if agora < G.prox then return end
	G.prox = agora + WBOT_GEAR_CADA
	if io == nil or io.open == nil then return end
	-- peca fora do corpo por causa do bot (encantando, destravando): nao e o equipamento de verdade
	if WBOT_EncantandoEu() or (WBOT.arma and WBOT.arma.faltaDesde) or tostring(WBOT_GetCfg("WBotPeca") or "") ~= "" then return end
	local eu = WBOT_CfgNome()
	local T = WBOT.time
	if eu == nil or T == nil or T.eu == nil or T.eu.nivel == nil or WBOT_Posicao() == nil then return end
	local itens, livres, vestidos, cru = WBOT_GearLer()
	if vestidos == 0 and agora - G.ini < WBOT_GEAR_ESPERA then return end
	local mundo = WBOT_BestMundoNome()
	local arq = WBOT_GearArq(mundo, eu)
	if G.arq ~= arq then
		G.arq, G.feito = arq, nil
		WBOT_GearRegistrar(arq)
		local okR, fr = pcall(io.open, WBOT_CFG_DIR .. "wbot_gearraw_" .. string.gsub(eu, "[^%w]", "_") .. WBOT_MundoSufixo() .. ".txt", "w")
		if okR and fr then
			fr:write(os.date("%Y-%m-%d %H:%M:%S") .. " WBOT v" .. tostring(WBOT_VERSAO) .. "\n" .. table.concat(cru, "\n") .. "\n")
			fr:close()
		end
	end
	local fixo = table.concat(itens, "\n") .. "\n" .. tostring(T.eu.nivel) .. "\n" .. tostring(livres)
	if fixo == G.feito and agora < (G.regrava or 0) then return end
	local L = {"v\t1", "nome\t" .. WBOT_CartaoTexto(eu), "mundo\t" .. WBOT_CartaoTexto(mundo), "nivel\t" .. tostring(T.eu.nivel),
		"classe\t" .. tostring(T.eu.chave or "") .. "\t" .. WBOT_CartaoTexto(T.eu.classe), "hora\t" .. os.time(), "livres\t" .. tostring(livres)}
	for _, l in ipairs(itens) do table.insert(L, l) end
	table.insert(L, "fim")
	local tmp = WBOT_CFG_DIR .. string.gsub(arq, "%.txt$", ".tmp")
	local ok, f = pcall(io.open, tmp, "w")
	if not ok or not f then return end
	f:write(table.concat(L, "\n") .. "\n")
	f:close()
	pcall(os.remove, WBOT_CFG_DIR .. arq)
	pcall(os.rename, tmp, WBOT_CFG_DIR .. arq)
	G.feito, G.regrava = fixo, agora + WBOT_GEAR_REGRAVA
end

-- ===== ler todos =====
function WBOT_GearTexto(s)
	s = string.gsub(s or "", "\\(.)", function(c)
		if c == "n" then return "\n" elseif c == "t" then return "\t" end
		return c
	end)
	return s
end

function WBOT_GearCampos(l)
	local r = {}
	for c in WBOT_Itera(l .. "\t", "([^\t]*)\t") do table.insert(r, c) end
	return r
end

function WBOT_GearDeLinha(c, k)
	local function num(v) return tonumber(v) end
	return {oid = c[k], cid = num(c[k + 1]) or 0, nome = WBOT_GearTexto(c[k + 2]), icone = WBOT_GearTexto(c[k + 3]), cor = num(c[k + 4]),
		plus = num(c[k + 5]) or 0, niv = num(c[k + 6]), ident = num(c[k + 7]), bound = num(c[k + 8]), preso = num(c[k + 9]),
		gema = num(c[k + 10]), attrib = num(c[k + 11])}
end

function WBOT_GearLerArq(arq)
	local ok, f = pcall(io.open, WBOT_CFG_DIR .. arq, "r")
	if not ok or not f then return nil end
	local P = {arq = arq, veste = {}, bolsa = {}, gemas = {}}
	local fim = false
	for l in f:lines() do
		l = string.gsub(l, "\r$", "")
		local c = WBOT_GearCampos(l)
		local k = c[1]
		if k == "fim" then fim = true
		elseif k == "e" then P.veste[tonumber(c[2]) or -1] = WBOT_GearDeLinha(c, 3)
		elseif k == "b" then table.insert(P.bolsa, WBOT_GearDeLinha(c, 2))
		elseif k == "g" then P.gemas[tonumber(c[2]) or -1] = tonumber(c[3]) or 0
		elseif k == "nome" or k == "mundo" then P[k] = WBOT_GearTexto(c[2])
		elseif k == "nivel" or k == "hora" or k == "livres" then P[k] = tonumber(c[2])
		elseif k == "classe" then P.chave, P.classe = c[2], WBOT_GearTexto(c[3]) end
	end
	f:close()
	if not fim or P.nome == nil or P.nivel == nil then return nil end
	P.mundo = P.mundo or ""
	return P
end

-- arquivo pego no meio da troca = fica o que eu ja tinha lido
function WBOT_GearLerTodos()
	local antes = WBOT.gearTodos or {}
	local r, vistos = {}, {}
	local ok, f = pcall(io.open, WBOT_CFG_DIR .. WBOT_GEAR_LISTA, "r")
	if ok and f then
		for l in f:lines() do
			l = string.gsub(l, "%s+$", "")
			if not vistos[l] and string.find(l, "^wbot_gear_[%w_]+%.txt$") and l ~= WBOT_GEAR_LISTA then
				vistos[l] = true
				local P = WBOT_GearLerArq(l) or antes[l]
				if P then r[l] = P end
			end
		end
		f:close()
	end
	WBOT.gearTodos = r
	return r
end

-- ===== avaliar =====
function WBOT_GearDados()
	if WBOT.gearCarregado then return WBOT_GEAR ~= nil end
	WBOT.gearCarregado = true
	WBOT_GEAR = nil
	local arq = (WBOT_CFG_DIR or "ui/") .. ((WBOT_FORM_OBJ == nil) and "wbot_gear_n.lua" or "wbot_gear_o.lua")
	local okA, f = pcall(io.open, arq, "r")
	if not okA or f == nil then return false end   -- sem o arquivo: a aba avisa (nao e erro)
	f:close()
	local ok, err = pcall(dofile, arq)
	if not ok or WBOT_GEAR == nil then
		WBOT_Log("LOAD gear data failed: " .. tostring(err))
		return false
	end
	return true
end

-- defesa (roupa), ataque (arma) ou tamanho do atributo (anel/amuleto) da peca para um personagem de nivel nv
function WBOT_GearValor(cid, cor, plus, niv, nv)
	local d = WBOT_GEAR and WBOT_GEAR.I[cid]
	if d == nil then return 0 end
	local parte, classe = d[1], d[4]
	cor = math.max(0, math.min(7, cor or 0))
	plus = math.max(0, math.min(12, plus or 0))
	local n = (niv and niv > 0) and niv or d[3]
	if parte == 1 then
		-- a arma nova vem no nivel 1 e sobe com energia ate o nivel dela + 10 (MaxUpdateLevel), sem passar do personagem:
		-- compara o que cada uma pode chegar a ser
		n = math.min(nv or 200, d[2] + 10)
		local r = n + 5
		return math.floor((r + math.floor(r * r / 30)) * WBOT_GEAR_ATQ_COR[cor] * (WBOT_GEAR_ATQ_CLASSE[classe] or 1) * WBOT_GEAR_MAIS[plus]
			+ WBOT_GEAR_MAIS_ATQ[plus] + 3 * plus)
	end
	if parte == 9 or parte == 10 then return math.floor((n + 5) * WBOT_GEAR_JOIA_COR[cor] + 0.5) end
	local fp = WBOT_GEAR_DEF_PARTE[parte]
	if fp == nil then return 0 end
	local x = 1 - (1 - (WBOT_GEAR_DEF_CLASSE[classe] or 0.2) - WBOT_GEAR_DEF_COR[cor]) / WBOT_GEAR_MAIS[plus]
	return math.floor(math.floor(65 * (n + 5) * x / (1 - x)) * fp)
end

-- v3.6: ataque da arma como ela esta AGORA (Level = nivel ja encantado). Conferido no print do usuario: branca nivel 10 =
-- 20-23, azul nivel 1 = 7-8, azul nivel 10 = 26-29
function WBOT_GearAtaque(it)
	local d = WBOT_GEAR and WBOT_GEAR.I[it.cid]
	if d == nil then return 0 end
	local r, m = (it.niv or 1) + 5, math.max(0, math.min(12, it.plus or 0))
	return (r + math.floor(r * r / 30)) * WBOT_GEAR_ATQ_COR[math.max(0, math.min(7, it.cor or 0))] * (WBOT_GEAR_ATQ_CLASSE[d[4]] or 1)
		* WBOT_GEAR_MAIS[m] + WBOT_GEAR_MAIS_ATQ[m] + 3 * m
end

function WBOT_GearCorOrdem(it)
	if WBOT_ItemConjunto(it.cid) then return 10 end
	return it.cor or 0
end

function WBOT_GearDescr(it)
	local d = WBOT_GEAR and WBOT_GEAR.I[it.cid]
	local cor = WBOT_ItemConjunto(it.cid) and "Set" or (it.cor and WBOT_GEAR_CORES[it.cor] or "?")
	return it.nome .. (d and (" Lv" .. d[2]) or "") .. " " .. cor .. ((it.plus or 0) > 0 and (" +" .. it.plus) or "")
end

function WBOT_GearServe(it, P, parte)
	local d = WBOT_GEAR.I[it.cid]
	return d ~= nil and d[1] == parte and d[2] <= P.nivel and (d[4] == 5 or d[4] == WBOT_GEAR_CLASSE[P.chave or ""])
end

-- a peca comum (branca) que o personagem ja pode usar nessa parte: id, nivel
function WBOT_GearEsperado(P, parte)
	local e = WBOT_GEAR.E[parte]
	if e == nil then return nil end
	e = e[(parte > 8) and 5 or (WBOT_GEAR_CLASSE[P.chave or ""] or -1)]
	local r = nil
	for _, id in ipairs(e or {}) do
		if WBOT_GEAR.I[id][2] <= P.nivel then r = id end
	end
	return r, r and WBOT_GEAR.I[r][2]
end

-- a melhor peca das bolsas (dele, ou livre na de outro do mesmo mundo) que ganha da vestida "it" (nil = vazio)
function WBOT_GearMelhor(P, parte, it, todos, usados)
	if parte == 2 then return nil end                         -- talismas assistentes: cada um faz uma coisa
	local mv = it and WBOT_GearValor(it.cid, it.cor, it.plus, it.niv, P.nivel) or -1
	local mc = it and WBOT_GearCorOrdem(it) or -1
	local best = nil
	for _, Q in pairs(todos) do
		if Q.mundo == P.mundo then
			local meu = Q.arq == P.arq
			local function ver(b)
				-- v2.285: a peca que o outro dono ainda vai usar nao e oferecida
				if WBOT_GearServe(b, P, parte) and not usados[b]
						and not (parte == 1 and meu and it and WBOT_GearAtaque(b) <= WBOT_GearAtaque(it))   -- v3.6: a mais forte agora
						and (meu or b.carta or (b.bound ~= 1 and b.preso ~= 1 and not (Q.ficam and Q.ficam[b.oid]))) then
					local v, c = WBOT_GearValor(b.cid, b.cor, b.plus, b.niv, P.nivel), WBOT_GearCorOrdem(b)
					if v > mv or (v == mv and (c > mc or (c == mc and best ~= nil and meu and best.dono ~= P.nome))) then
						best, mv, mc = {it = b, dono = Q.nome, meu = meu, valor = v, Q = Q, carta = b.carta}, v, c
					end
				end
			end
			for _, b in ipairs(Q.bolsa) do ver(b) end
			for _, b in ipairs(Q.correio or {}) do ver(b) end
		end
	end
	if best then usados[best.it] = true end
	return best
end

-- P.linhas = {{pos, nome, it, st, txt, melhor}}; P.ok, P.total. st: ok / vazio / nivel / cor
function WBOT_GearAvaliar(P, todos)
	P.linhas, P.ok, P.total = {}, 0, 0
	local usados = {}
	for _, pos in ipairs(WBOT_GEAR_ORDEM) do
		local parte = WBOT_GEAR_POS[pos][1]
		local it = P.veste[pos]
		local esp, espNv = WBOT_GearEsperado(P, parte)
		local l = {pos = pos, nome = WBOT_GEAR_POS[pos][2], it = it, st = "ok", txt = "OK"}
		local espTxt = esp and (WBOT_GEAR.I[esp][6] .. " Lv" .. espNv) or ""
		if it == nil then
			if esp then l.st, l.txt = "vazio", "EMPTY: " .. espTxt
			elseif parte == 2 and P.nivel >= 10 then l.st, l.txt = "vazio", "EMPTY"
			else l.st, l.txt = "nada", "(no item for this level yet)" end
		else
			local d = WBOT_GEAR.I[it.cid]
			if d and esp and d[2] < espNv
					and WBOT_GearValor(it.cid, it.cor, it.plus, it.niv, P.nivel) < WBOT_GearValor(esp, 0, 0, nil, P.nivel) then
				l.st, l.txt = "nivel", "LOW LEVEL: " .. espTxt
			elseif d and esp and d[2] < espNv then
				l.txt = "OK (old, still as strong)"
			elseif parte ~= 2 and it.cor == 0 and not WBOT_ItemConjunto(it.cid) then
				l.st, l.txt = "cor", "WHITE: get a colored one"
			end
			if parte ~= 2 and (it.cor or 0) > 0 and it.ident == 0 then
				l.ident = true
				if WBOT_GEAR_CERTO and l.st == "ok" then l.st = "ident" end
				l.txt = (l.txt == "OK" and "" or l.txt .. ", ") .. (WBOT_GEAR_CERTO and "NOT IDENTIFIED" or "identified?")
				if WBOT_GEAR_CERTO then
					l.txt = l.txt .. ((P.gemas[it.cor] or 0) > 0 and " (gem in the bag)" or (" (" .. (WBOT_GEAR_CORES[it.cor] or "?") .. " Identify Gem)"))
				end
			end
		end
		l.melhor = WBOT_GearMelhor(P, parte, it, todos, usados)
		if l.st ~= "nada" then
			P.total = P.total + 1
			if l.st == "ok" then P.ok = P.ok + 1 end
		end
		table.insert(P.linhas, l)
	end
end

function WBOT_GearAtualizar(agora)
	if not WBOT_GearDados() then return false end
	local todos = WBOT_GearLerTodos()
	for _, P in pairs(todos) do P.ficam = WBOT_GuardFicam(P) end
	WBOT_GearCorreio(todos)
	for _, P in pairs(todos) do WBOT_GearAvaliar(P, todos); P.fazer = WBOT_GearFazer(P) end
	WBOT.gearLido = agora
	return true
end

function WBOT_GearMundos()
	local m, r = {}, {}
	for _, P in pairs(WBOT.gearTodos or {}) do m[P.mundo] = true end
	for w in pairs(m) do table.insert(r, w) end
	table.sort(r)
	return r
end

function WBOT_GearLista(mundo)
	local r = {}
	for _, P in pairs(WBOT.gearTodos or {}) do
		if P.mundo == mundo then table.insert(r, P) end
	end
	table.sort(r, function(a, b)                          -- v2.285: quem tem o que arrumar primeiro
		local na, nb = table.getn(a.fazer or {}) > 0, table.getn(b.fazer or {}) > 0
		if na ~= nb then return na end
		return string.lower(a.nome) < string.lower(b.nome)
	end)
	return r
end

function WBOT_GearIdade(P)
	local s = os.time() - (P.hora or 0)
	if s < 150 then return "online" end
	if s < 3600 then return math.floor(s / 60) .. " min ago" end
	if s < 86400 then return math.floor(s / 3600) .. " h ago" end
	return math.floor(s / 86400) .. " d ago"
end

function WBOT_GearMelhorTxt(l)
	if l == nil or l.melhor == nil then return "" end
	local b = l.melhor
	return WBOT_GearDescr(b.it) .. " - " .. (b.meu and "in the own bag" or ("bag of " .. b.dono .. ((b.it.bound == nil or not WBOT_GEAR_CERTO) and " (bound?)" or "")))
end

-- ===== tela =====
function WBOT_GearMostra(nome, sim, txt)
	local c = WBOT_Filho(nome)
	if c == nil then return end
	if txt ~= nil then c:SetText(txt) end
	if sim then c:Show() else c:Hide() end
end

function WBOT_GearDesenhar()
	WBOT_VestirDesenhar()   -- v2.277
	local agora = WBOT_Agora()
	if WBOT.gearLido == nil or agora - WBOT.gearLido >= WBOT_GEAR_RELER or agora < WBOT.gearLido then
		if not WBOT_GearAtualizar(agora) then
			WBOT_GearMostra("lbGrVazio", true, "Data file missing: extract the full zip")
			return
		end
	end
	local mundos = WBOT_GearMundos()
	local mundo, tem = WBOT.gearMundo or WBOT_BestMundoNome(), false
	for _, w in ipairs(mundos) do if w == mundo then tem = true end end
	if not tem then mundo = mundos[1] or "" end
	WBOT.gearMundo = mundo
	WBOT_GearMostra("btGrMundo", true, "World: " .. (mundo ~= "" and mundo or "-"))
	local lst = WBOT_GearLista(mundo)
	WBOT.gearLst = lst
	local n = table.getn(lst)
	local pags = math.max(1, math.ceil(n / WBOT_GEAR_LINHAS))
	WBOT.gearPag = math.max(0, math.min(pags - 1, WBOT.gearPag or 0))
	local sel = nil
	for _, P in ipairs(lst) do if P.arq == WBOT.gearSel then sel = P end end
	if sel == nil then
		local meu = WBOT.gear and WBOT.gear.arq
		for _, P in ipairs(lst) do if P.arq == meu then sel = P end end
		sel = sel or lst[1]
	end
	WBOT.gearSel = sel and sel.arq
	for k = 1, WBOT_GEAR_LINHAS do
		local P = lst[WBOT.gearPag * WBOT_GEAR_LINHAS + k]
		WBOT_GearMostra("btGr" .. k, P ~= nil, P and ((P == sel and "> " or "") .. P.nome .. " " .. P.nivel .. "  "
			.. (table.getn(P.fazer) == 0 and "ok" or table.getn(P.fazer) .. " to fix")) or "")
	end
	WBOT_GearMostra("lbGrPag", true, n .. " chars " .. (WBOT.gearPag + 1) .. "/" .. pags)
	WBOT_GearMostra("lbGrVazio", sel == nil, "No character yet: each one shows up after it enters with this version.")
	WBOT_GearDetalhe(sel)
	WBOT_GuardDesenhar()   -- v2.277
end

-- ===== v2.285 (usuario: "muita informacao e pouca utilidade"): so o que ha para arrumar, com o botao que resolve =====
-- cartas do WBOT a caminho (registro dos envios do meu mundo) = pecas "no correio" de quem vai receber
function WBOT_GearCorreio(todos)
	for _, P in pairs(todos) do P.correio = {} end
	local mundo, env = WBOT_BestMundoNome(), WBOT_EntregaEnvios()
	for i, e in ipairs(env) do
		local foi = os.time() - e.t > 86400
		for k = i + 1, table.getn(env) do                  -- o guardador ja mandou adiante
			local x = env[k]
			if not foi and not x.usado and x.de == e.para and x.cid == e.cid and x.cor == e.cor then x.usado = true; foi = true end
		end
		for _, P in pairs(todos) do
			if not foi and P.mundo == mundo and P.nome == e.para and not WBOT_EntregaTem(P, e) then
				local d = WBOT_GEAR.I[e.cid]
				table.insert(P.correio, {oid = "carta" .. i, cid = e.cid, cor = e.cor, plus = e.plus, niv = e.niv, bound = 0,
					nome = d and d[6] or tostring(e.cid), carta = true})
			end
		end
	end
end

function WBOT_GearOnline(P)
	return P ~= nil and ((WBOT.gear and P.arq == WBOT.gear.arq) or os.time() - (P.hora or 0) < 150)
end

-- {{ordem, titulo, solucao, texto do botao, acao, l}}; sem botao = so informacao
function WBOT_GearFazer(P)
	local r = {}
	for i, l in ipairs(P.linhas) do
		local b, esp = l.melhor, WBOT_GearEsperado(P, WBOT_GEAR_POS[l.pos][1])
		if b or (l.st ~= "ok" and l.st ~= "nada") then
			local f = {l = l, i = i, ordem = 6}
			local por = ({vazio = "EMPTY", nivel = "too low level", cor = "white", ident = "not identified"})[l.st] or "can be better"
			f.titulo = l.nome .. ": " .. (l.it and (WBOT_GearDescr(l.it) .. " - " .. por) or por)
			if b then
				f.sol = WBOT_GearDescr(b.it) .. (b.carta and (b.meu and ": arrived by mail" or (": in the mail to " .. b.dono))
					or (b.meu and ": in the bag" or (": spare in the bag of " .. b.dono)))
				f.ordem = b.carta and 2 or (b.meu and 1 or 3)
				if WBOT_GearOnline(b.Q) then
					f.bt = b.meu and (b.carta and "Collect" or "Wear") or "Send"
				else
					f.sol, f.ordem = f.sol .. " (offline)", 4
				end
			elseif l.st == "ident" then
				local cor = WBOT_GEAR_CORES[l.it.cor] or "?"
				if (P.gemas[l.it.cor] or 0) > 0 then f.sol, f.ordem = cor .. " Identify Gem in the bag: use it at the Blacksmith", 4
				else f.sol, f.ordem, f.bt, f.busca = "Needs a " .. cor .. " Identify Gem", 5, "Where", cor .. " Identify Gem" end
			elseif esp then
				local d = WBOT_GEAR.I[esp]
				f.sol = "Get: " .. d[6] .. " Lv" .. d[2] .. (l.st == "cor" and ", green or better" or "")
				f.bt, f.busca, f.id = "Where", d[6], esp
			else
				f.sol = "Nobody has a spare one"
			end
			table.insert(r, f)
		end
	end
	table.sort(r, function(a, b)
		if a.ordem ~= b.ordem then return a.ordem < b.ordem end
		return a.i < b.i
	end)
	return r
end

function WBOT_GearDetalhe(P)
	local lst = P and P.fazer or {}
	local n = table.getn(lst)
	local pags = math.max(1, math.ceil(n / WBOT_GEAR_FAZER))
	if (WBOT.gearFzPag or 0) >= pags then WBOT.gearFzPag = 0 end
	local ini = (WBOT.gearFzPag or 0) * WBOT_GEAR_FAZER
	WBOT.gearFz = {}
	WBOT_GearMostra("lbGrNome", P ~= nil, P and (P.nome .. " - " .. tostring(P.classe) .. " Lv" .. P.nivel .. ": " .. (n == 0 and "all good" or n .. " to fix")) or "")
	WBOT_GearMostra("lbGrHora", P ~= nil, P and WBOT_GearIdade(P) or "")
	for k = 1, WBOT_GEAR_FAZER do
		local f = lst[ini + k]
		WBOT.gearFz[k] = f
		WBOT_GearMostra("lbGrT" .. k, f ~= nil, f and f.titulo or "")
		WBOT_GearMostra("lbGrS" .. k, f ~= nil, f and f.sol or "")
		WBOT_GearMostra("btGrF" .. k, f ~= nil and f.bt ~= nil, f and f.bt or "")
	end
	WBOT_GearMostra("lbGrResto", P ~= nil, P and (table.getn(P.linhas) - n) .. " of " .. table.getn(P.linhas) .. " parts need nothing" or "")
	WBOT_GearMostra("btGrMais", pags > 1, "More")
end

function WBOT_GearMaisClique() WBOT.gearFzPag = (WBOT.gearFzPag or 0) + 1; WBOT_GearDesenhar() end

function WBOT_GearSelecionado()
	for _, P in pairs(WBOT.gearTodos or {}) do if P.arq == WBOT.gearSel then return P end end
	return nil
end

-- o botao da linha k
function WBOT_GearFazerClique(k)
	local f, P = WBOT.gearFz and WBOT.gearFz[k], WBOT_GearSelecionado()
	if f == nil or f.bt == nil or P == nil then return end
	if f.bt == "Where" then WBOT_CycProcurar(f.busca, f.id); return end
	local b = f.l.melhor
	if f.bt == "Wear" then
		WBOT_GearPedir(P, "veste", f.l.pos, b.it.oid)
		WBOT_GearAvisar(P.nome .. " will wear " .. WBOT_GearDescr(b.it) .. " as soon as it is out of battle")
	elseif f.bt == "Collect" then
		WBOT_GearPedir(P, "correio")
		WBOT_GearAvisar(P.nome .. " is going to the Post Officer to collect it")
	else
		local guard, auto = WBOT_GuardLer(P.mundo)
		if guard == nil then WBOT_GearAvisar("First pick the keeper: click a character, then Set as keeper"); return end
		if not auto then WBOT_GearAvisar("First turn on \"Pass spare gear to who needs it\""); return end
		WBOT_GearPedir(b.Q, "correio")
		WBOT_GearAvisar(b.dono .. " is going to mail it to " .. (b.dono == guard and P.nome or "the keeper, " .. guard))
	end
end

function WBOT_GearAvisar(txt)
	WBOT_GearMostra("lbGrD1", true, txt)
	pcall(uiClientMsg, "WBOT: " .. txt, true)
end

-- pedido a outro personagem do PC: ui/wbot_gearped_<mundo>_<nome>.txt = hora TAB acao TAB posicao TAB oid
function WBOT_GearPedArq(arq) return WBOT_CFG_DIR .. (string.gsub(arq, "^wbot_gear_", "wbot_gearped_")) end
function WBOT_GearPedir(P, acao, pos, oid)
	if WBOT.gear and P.arq == WBOT.gear.arq then WBOT_GearReceber(WBOT_Agora(), acao, pos, oid); return end
	local ok, f = pcall(io.open, WBOT_GearPedArq(P.arq), "w")
	if ok and f then
		f:write(string.format("%d\t%s\t%s\t%s\tfim\n", os.time(), acao, tostring(pos or 0), tostring(oid or 0)))
		f:close()
	end
end

WBOT_GEAR_PED_VALE = 60        -- s: pedido mais velho que isso nao vale
WBOT_GEAR_PED_TENTA = 300      -- s esperando o personagem ficar livre para cumprir
function WBOT_GearReceber(agora, acao, pos, oid)
	WBOT_Log("GEAR asked: " .. acao .. " " .. tostring(oid or ""))
	if acao == "veste" then
		WBOT.vestPedido = {pos = tonumber(pos) or -1, oid = tostring(oid), ate = agora + WBOT_GEAR_PED_TENTA}
	elseif acao == "correio" then
		WBOT.gearIr = agora + WBOT_GEAR_PED_TENTA
	end
end

function WBOT_GearPedTick(agora)
	local G = WBOT.gear
	if G == nil or G.arq == nil or io == nil or io.open == nil then return end
	local p = WBOT_GearPedArq(G.arq)
	local ok, f = pcall(io.open, p, "r")
	if ok and f then
		local l = f:read("*l") or ""
		f:close()
		local c = WBOT_GearCampos((string.gsub(l, "\r$", "")))
		if c[5] == "fim" then
			pcall(os.remove, p)
			if os.time() - (tonumber(c[1]) or 0) <= WBOT_GEAR_PED_VALE then WBOT_GearReceber(agora, c[2], c[3], c[4]) end
		end
	end
	if WBOT.gearIr then
		if agora > WBOT.gearIr then
			WBOT.gearIr = nil
			WBOT_Log("GEAR gave up the trip to the Post Officer: busy")
		elseif not WBOT_VestirOcupado(agora) and not WBOT.caveRun and not WBOT.hell then
			local cena = WBOT_Posicao()
			if cena and not WBOT_FollowEhCave(cena) and WBOT_GearDados() then
				WBOT.gearIr = nil
				WBOT_EntregaAgora()
			end
		end
	end
end

function WBOT_GearLinhaClique(k)
	local P = WBOT.gearLst and WBOT.gearLst[(WBOT.gearPag or 0) * WBOT_GEAR_LINHAS + k]
	if P then WBOT.gearSel = P.arq; WBOT.gearFzPag = 0; WBOT_GearDesenhar() end
end
function WBOT_GearPagina(d) WBOT.gearPag = (WBOT.gearPag or 0) + d; WBOT_GearDesenhar() end
function WBOT_GearMundoClique()
	local m = WBOT_GearMundos()
	local p = 1
	for i, w in ipairs(m) do if w == WBOT.gearMundo then p = i + 1 end end
	WBOT.gearMundo = m[p] or m[1]
	WBOT.gearPag, WBOT.gearSel = 0, nil
	WBOT_GearDesenhar()
end

function WBOT_GearTelaTick(agora)
	local p = WBOT_Filho("wbGear")
	if p and p:getVisible() == true and WBOT.gearLido and agora - WBOT.gearLido >= WBOT_GEAR_RELER then WBOT_GearDesenhar() end
end

-- ===== relatorio em HTML (todos do mundo mostrado) =====
function WBOT_GearHtml(mundo)
	local function h(s)
		s = string.gsub(tostring(s or ""), "&", "&amp;")
		s = string.gsub(s, "<", "&lt;")
		s = string.gsub(s, ">", "&gt;")
		return s
	end
	local lst = WBOT_GearLista(mundo)
	local L = {"<!DOCTYPE html><html><head><meta charset=\"iso-8859-1\"><title>WBOT gear " .. h(mundo) .. "</title><style>",
		"body{font:14px sans-serif;background:#14181d;color:#e6e6e6;margin:24px}table{border-collapse:collapse;margin:6px 0 26px;width:100%}",
		"td,th{border-bottom:1px solid #2c343d;padding:4px 10px;text-align:left}th{color:#9fb0c0;font-weight:normal}",
		"h2{margin:18px 0 0;font-size:17px}a{color:#8fc7ff}.ok{color:#7fd48a}.ruim{color:#ffc060}.mel{color:#8fc7ff}</style></head><body>",
		"<h1>Gear report - " .. h(mundo) .. "</h1><p>" .. os.date("%Y-%m-%d %H:%M") .. " - WBOT v" .. h(WBOT_VERSAO) .. " - " .. table.getn(lst) .. " characters</p>",
		"<table><tr><th>Character</th><th>Class</th><th>Level</th><th>Ok</th><th>Seen</th></tr>"}
	for i, P in ipairs(lst) do
		table.insert(L, "<tr><td><a href=\"#p" .. i .. "\">" .. h(P.nome) .. "</a></td><td>" .. h(P.classe) .. "</td><td>" .. P.nivel
			.. "</td><td class=\"" .. (P.ok == P.total and "ok" or "ruim") .. "\">" .. P.ok .. "/" .. P.total .. "</td><td>" .. WBOT_GearIdade(P) .. "</td></tr>")
	end
	table.insert(L, "</table>")
	for i, P in ipairs(lst) do
		table.insert(L, "<h2 id=\"p" .. i .. "\">" .. h(P.nome) .. " - " .. h(P.classe) .. " Lv" .. P.nivel .. " (" .. P.ok .. "/" .. P.total .. ")</h2>"
			.. "<table><tr><th>Part</th><th>Wearing</th><th>Status</th><th>Better one available</th></tr>")
		for _, l in ipairs(P.linhas) do
			table.insert(L, "<tr><td>" .. l.nome .. "</td><td>" .. (l.it and h(WBOT_GearDescr(l.it)) or "-") .. "</td><td class=\""
				.. ((l.st == "ok" or l.st == "nada") and "ok" or "ruim") .. "\">" .. h(l.txt) .. "</td><td class=\"mel\">" .. h(WBOT_GearMelhorTxt(l)) .. "</td></tr>")
		end
		table.insert(L, "</table>")
	end
	table.insert(L, "</body></html>")
	return table.concat(L, "\n")
end

function WBOT_GearSalvarHtml()
	if not WBOT_GearAtualizar(WBOT_Agora()) then return end
	WBOT_GearDesenhar()
	local arq = "wbot_report_" .. string.gsub(WBOT.gearMundo or "", "[^%w]", "_") .. ".html"
	local ok, f = pcall(io.open, WBOT_CFG_DIR .. arq, "w")
	if not ok or not f then uiClientMsg("WBOT: could not save the report", true); return end
	f:write(WBOT_GearHtml(WBOT.gearMundo or ""))
	f:close()
	WBOT_GearMostra("lbGrD1", true, "Saved: open ui/" .. arq .. " (game folder)")
	uiClientMsg("WBOT: report saved in ui/" .. arq, true)
end
