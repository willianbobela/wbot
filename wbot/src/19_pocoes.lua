-- ===== 19_pocoes: compra de pocao, atalho da pocao nova e racao do pet (v2.142) =====
-- Pedido do usuario (print da barra com a pocao do Assassin em 0): "opcao pra comprar potion que pode usar,
-- [quantidade] +5 -5 (cada compra no NPC = 5); ao acabar, depois de recuperar a vida e sem batalha, vai ao Apothecary
-- mais perto do nivel (andando, montado ou com teleporte/Stone City) e compra; se o item novo for diferente do que
-- acabou, troca o atalho; em batalha luta antes"; "pet food quando a vida do pet < 95".
--
-- Pocoes vigiadas = as que estao nos atalhos (qualquer barra), pela familia (dados/WBOT_POCOES: Healing Potion,
-- Mana Potion, Fighting Healing Potion, Vulnerary...). Familia sem nenhuma pocao que eu possa usar na bolsa = falta.
--   1. falta + caixa "Buy potions" + fora de luta + HP na % de "Back to fight" = ida "comprar" no motor da bolsa
--      (14_bolsa: anda, abre o dialogo, link "npc_shop:buy", janela frmNpcShopEx, botao Cancel).
--   2. loja: das lojas que vendem a melhor pocao da familia para o meu nivel, a de menor custo (andar, estacoes de
--      teleporte e Return Charm / Guild Token pela WBOT_FollowCusto; o caminho em si e o WBOT_QIr -> WBOT_QViagem).
--   3. na janela: uiBusinessAddBuyItem (1 clique = InitCount pocoes, 5) e uiBusinessBuy, como os botoes do jogo
--      (frm_business_ex.lua). Compra a melhor de cada familia dos atalhos que a loja tem, ate a quantidade.
--   4. atalho com a pocao que acabou (0 na bolsa) e outra da familia na bolsa = troca pelo melhor (igual ao arrastar:
--      Set tipo/objeto/classe + Shortcut_..._Refresh + _Save).
-- Pet: a Pet Food (m_Type 70) so faz AddEnjoy (felicidade), nao cura: a regra olha a felicidade do pet de combate
-- (uiUserGetCurrentCombatPetData, 5o retorno; maximo 100).
WBOT_POT_QTD_PADRAO = 50
WBOT_POT_PASSO_QTD = 5
WBOT_POT_QTD_MAX = 995
WBOT_POT_INTERVALO = 2        -- s entre conferencias dos atalhos
WBOT_POT_PRAZO = 600          -- s para a ida inteira (pode ter teleporte)
WBOT_POT_FALHOU = 600         -- s sem tentar de novo depois de falhar
WBOT_POT_SEM_LOJA = 300       -- s sem tentar quando nenhuma loja serve
WBOT_PET_INTERVALO = 3
WBOT_PET_PADRAO = 95
WBOT_PET_COMIDA = 70          -- m_Type da racao de pet (CanFeed / AddEnjoy)

function WBOT_PotLigado() return WBOT_GetCfg("WBotPot") == "1" end
function WBOT_PotTrocaLigada() return WBOT_GetCfg("WBotPotTroca") ~= "0" end
function WBOT_PetLigado() return WBOT_GetCfg("WBotPet") == "1" end

function WBOT_PotQtd()
	local eb = WBOT_Filho("ebPotQtd")
	local n = tonumber((eb and eb:getText()) or "") or tonumber(WBOT_GetCfg("WBotPotQtd") or "")
	if n == nil then n = WBOT_POT_QTD_PADRAO end
	n = math.floor(n / WBOT_POT_PASSO_QTD) * WBOT_POT_PASSO_QTD
	if n < WBOT_POT_PASSO_QTD then n = WBOT_POT_PASSO_QTD end
	if n > WBOT_POT_QTD_MAX then n = WBOT_POT_QTD_MAX end
	return n
end

function WBOT_PetPct()
	local eb = WBOT_Filho("ebPetPct")
	local t = eb and eb:getText()
	local n = tonumber(t or "") or tonumber(WBOT_GetCfg("WBotPetPct") or "") or WBOT_PET_PADRAO
	if n < 1 then n = 1 end
	if n > 100 then n = 100 end
	return n
end

function WBOT_PotItemInfo(cid)
	local t = WBOT_BolsaDado(WBOT_POT_ITEM_O, WBOT_POT_ITEM_N)
	return t and cid and t[cid]
end

function WBOT_PotNome(cid)
	local ok, ci = pcall(uiItemGetItemClassInfoByTableIndex, cid)
	if ok and type(ci) == "table" and ci.Name then return tostring(ci.Name) end
	local info = WBOT_PotItemInfo(cid)
	return string.format("%s (use lv %d)", tostring(info and info[1]), info and info[2] or 0)
end

function WBOT_PotLojas()
	return WBOT_BolsaDado(WBOT_POT_LOJA_O, WBOT_POT_LOJA_N) or {}
end

-- ===== bolsa =====
-- {[cid] = {n = quantidade, oid = um objeto}} so das pocoes da tabela
function WBOT_PotNaBolsa()
	local r = {}
	local ok, lst = pcall(WBOT_BolsaItens)
	if not ok or type(lst) ~= "table" then return r end
	for _, it in ipairs(lst) do
		if it.cid and WBOT_PotItemInfo(it.cid) then
			local n = 1
			local okI, info = pcall(uiItemGetBagItemInfoByObjectId, it.oid)
			if okI and type(info) == "table" and tonumber(info.Count) then n = tonumber(info.Count) end
			local e = r[it.cid] or {n = 0}
			e.n = e.n + n
			e.oid = e.oid or it.oid
			e.oids = e.oids or WBOT_TabId()
			e.oids[it.oid] = true
			r[it.cid] = e
		end
	end
	return r
end

-- ===== atalhos =====
function WBOT_PotAtalhos()
	local r = {}
	local tipoItem = EV_SHORTCUT_OBJECT_ITEM
	for _, v in ipairs(WBOT_ListaAtalhos()) do
		local bt = SAPI.GetChild(v[1], "btShortcut" .. v[2])
		if bt then
			local tp = bt:Get(EV_UI_SHORTCUT_TYPE_KEY)
			local cid = tonumber(bt:Get(EV_UI_SHORTCUT_CLASSID_KEY) or 0)
			if (tipoItem == nil or tp == tipoItem) and cid and cid ~= 0 and WBOT_PotItemInfo(cid) then
				local tecla = uiHotkeyGetHotkeyName and uiHotkeyGetHotkeyName(v[3])
				table.insert(r, {bt = bt, cid = cid, oid = bt:Get(EV_UI_SHORTCUT_OBJECTID_KEY), tecla = tecla or v[3]})
			end
		end
	end
	return r
end

-- familias dos atalhos: {[familia] = {tipo = 1|2, atalhos = {...}, total = pocoes que posso usar na bolsa,
--   melhor = cid da melhor que posso usar na bolsa}}
function WBOT_PotFamilias(bolsa)
	local lv = WBOT_MeuNivel()
	local fams = {}
	for _, a in ipairs(WBOT_PotAtalhos()) do
		local info = WBOT_PotItemInfo(a.cid)
		local f = fams[info[1]] or {nome = info[1], tipo = info[3], atalhos = {}, total = 0}
		table.insert(f.atalhos, a)
		fams[info[1]] = f
	end
	for cid, e in pairs(bolsa) do
		local info = WBOT_PotItemInfo(cid)
		local f = info and fams[info[1]]
		if f and info[2] <= lv and e.n > 0 then
			f.total = f.total + e.n
			local m = f.melhor and WBOT_PotItemInfo(f.melhor)
			if m == nil or info[2] > m[2] then f.melhor = cid end
		end
	end
	return fams
end

function WBOT_PotAtalhoPor(a, cid, oid)
	local bt = a.bt
	bt:Set(EV_UI_SHORTCUT_TYPE_KEY, EV_SHORTCUT_OBJECT_ITEM)
	bt:Set(EV_UI_SHORTCUT_OBJECTID_KEY, oid)
	bt:Set(EV_UI_SHORTCUT_CLASSID_KEY, cid)
	if Shortcut_TemplateShortcutShortcutButton_Refresh then pcall(Shortcut_TemplateShortcutShortcutButton_Refresh, bt) end
	if Shortcut_TemplateShortcutShortcutButton_Save then pcall(Shortcut_TemplateShortcutShortcutButton_Save, bt) end
end

-- atalho cuja pocao acabou: a melhor da mesma familia que tenho; mesma pocao com o objeto velho = so o objeto
function WBOT_PotTrocarAtalhos(fams, bolsa)
	for _, f in pairs(fams) do
		for _, a in ipairs(f.atalhos) do
			local tenho = bolsa[a.cid]
			if tenho and tenho.n > 0 then
				if a.oid == nil or not tenho.oids[a.oid] then WBOT_PotAtalhoPor(a, a.cid, tenho.oid) end
			elseif f.melhor and WBOT_PotTrocaLigada() then
				local novo = bolsa[f.melhor]
				WBOT_PotAtalhoPor(a, f.melhor, novo.oid)
				local txt = string.format("hotkey %s: %s -> %s", tostring(a.tecla), WBOT_PotNome(a.cid), WBOT_PotNome(f.melhor))
				if WBOT_Log then pcall(WBOT_Log, "POT " .. txt) end
				WBOT_PotSt(txt)
				if uiClientMsg then pcall(uiClientMsg, "WBOT: " .. txt, false) end
			end
		end
	end
end

-- ===== loja e caminho =====
-- melhor pocao da familia que esta loja tem para o meu nivel (cid, nivel)
function WBOT_PotMelhorNaLoja(loja, fam, lv)
	local mc, ml
	for _, cid in ipairs(loja[6]) do
		local info = WBOT_PotItemInfo(cid)
		if info and info[1] == fam and info[2] <= lv and (ml == nil or info[2] > ml) then mc, ml = cid, info[2] end
	end
	return mc, ml
end

-- custo da viagem ate (tc,tx,ty): andar / estacoes / Return Charm ou Guild Token (o que a WBOT_QViagem fara)
function WBOT_PotCusto(c, x, y, tc, tx, ty, agora)
	local lv = WBOT_MeuNivel()
	local ruim = (WBOT.follow and WBOT.follow.ruim) or {}
	local daqui = WBOT_FollowCusto(c, x, y, tc, tx, ty, lv, ruim, agora)
	local como = "walk/stations"
	-- v2.178 (Char12 09/12: "Failed to auto-path [Market of Clear Water Dam -> Violent Wind Valley]"): outro mapa sem
	-- caminho conhecido (sem estacoes que levem ate la) dava o custo fixo de "outro mapa" e o bot ia pelo auto path
	-- do jogo, que nao passa de um mapa para o outro. Sem plano = sem caminho.
	if c ~= tc then
		local okP, pl = pcall(WBOT_FollowPlano, c, x, y, tc, tx, ty, lv, ruim, agora)
		if not (okP and pl) then daqui, como = 99999, "no known way" end
	end
	local okI, itens = pcall(WBOT_FollowScItens, c)
	if okI and itens and table.getn(itens) > 0 and not WBOT_EmStoneCity(c, x, y) and not WBOT_EcoAnda(c, tc, agora) then
		local deSC = WBOT_FOLLOW_SC_CUSTO + WBOT_FollowCusto(1, 178, -516, tc, tx, ty, lv, ruim, agora)
		-- v2.188 (Char12 11/12, Dai's Field -> Doctor of Torn Land no mapa 31 = "3060 (Stone City item)"): de Stone City
		-- ate outro mapa sem estacoes dava o custo fixo de "outro mapa" e a loja parecia alcancavel. Sem plano = nao vale.
		if tc ~= 1 then
			local okS, plS = pcall(WBOT_FollowPlano, 1, 178, -516, tc, tx, ty, lv, ruim, agora)
			if not (okS and plS) then deSC = 99999 end
		end
		if deSC + WBOT_FOLLOW_SC_GANHO < daqui then daqui, como = deSC, "Stone City item" end
	end
	return daqui, como
end

-- v3.11 (usuario + log do Char6, 30/12 16:48: cacando no mundo 2 em 1400,1716, foi comprar no mundo 1): a conta era so a
-- da ida (146 com o Guild Token x 334 ate o Apothecary do mapa dele); a volta (~590 e 4 teleportes) nao entrava. Agora
-- soma a volta ate o ponto de caca, e loja de outro mapa paga WBOT_POT_OUTRO_MAPA: so vale se a do mapa for muito longe.
WBOT_POT_OUTRO_MAPA = 600
function WBOT_PotRetorno(c, x, y)
	local p = WBOT.ligado and WBOT.caveRun == nil and (WBOT.huntIr or WBOT_GuardaIniCaca())
	if p and p[1] and p[2] and p[3] and p[1] ~= WBOT_GQ_CENA and not WBOT_FollowEhCave(p[1]) then return p[1], p[2], p[3] end
	return c, x, y
end

-- escolhe a loja: maior soma de niveis das familias em falta (a melhor pocao que posso usar) e, empatado, a mais barata
function WBOT_PotEscolherLoja(agora, faltam)
	local antes = WBOT.viagemQuest       -- v3.17: distancia andando no world2 / world4
	WBOT.viagemQuest = true
	local ok, r = pcall(WBOT_PotEscolher2, agora, faltam)
	WBOT.viagemQuest = antes
	if not ok then
		if WBOT_Log then pcall(WBOT_Log, "POT error: " .. tostring(r)) end
		return nil
	end
	return r
end

function WBOT_PotEscolher2(agora, faltam)
	local c, x, y = WBOT_Posicao()
	if c == nil then return nil end
	-- v2.288: de dentro da cave / Guild Demesne a viagem comeca do lado de fora da porta
	local porta = c ~= WBOT_GQ_CENA and WBOT_FollowEhCave(c) and WBOT_CAVES and WBOT_CAVES[c] and WBOT_CAVES[c][1]
	if porta then c, x, y = porta[4], porta[5], porta[6]
	elseif c == WBOT_GQ_CENA then c, x, y = WBOT_ROTAS_NPC[1][1], WBOT_ROTAS_NPC[1][2], WBOT_ROTAS_NPC[1][3] end
	local vc, vx, vy = WBOT_PotRetorno(c, x, y)
	local lv = WBOT_MeuNivel()
	local ruim = WBOT.potLojaRuim or {}
	local cands, melhorSoma = {}, nil
	for _, loja in ipairs(WBOT_PotLojas()) do
		local chave = loja[1] .. ":" .. loja[4] .. ":" .. loja[5]
		if (ruim[chave] or 0) <= agora and WBOT_Alcanca(c, x, y, loja[3], loja[4], loja[5]) and not (WBOT_FollowNaCave and WBOT_FollowNaCave(loja[3]))
				and not (WBOT.mapaSemCaminho and WBOT.mapaSemCaminho[c .. ">" .. loja[3]] and agora < WBOT.mapaSemCaminho[c .. ">" .. loja[3]]) then
			local soma, tem = 0, false
			for _, fam in ipairs(faltam) do
				local cid, nl = WBOT_PotMelhorNaLoja(loja, fam, lv)
				if cid then soma, tem = soma + nl + 1, true end
			end
			if tem then
				table.insert(cands, {loja = loja, soma = soma, chave = chave})
				if melhorSoma == nil or soma > melhorSoma then melhorSoma = soma end
			end
		end
	end
	-- v2.178: a melhor soma entre as lojas que tem caminho (antes so as de melhor soma, alcancaveis ou nao)
	local esc, txts = nil, {}
	for _, k in ipairs(cands) do
		local l = k.loja
		k.custo, k.como = WBOT_PotCusto(c, x, y, l[3], l[4], l[5], agora)
		local ida, volta = k.custo, 0
		if ida < 99999 then
			volta = WBOT_FollowCusto(l[3], l[4], l[5], vc, vx, vy, lv, (WBOT.follow and WBOT.follow.ruim) or {}, agora)
			k.custo = math.min(99998, ida + volta + (l[3] ~= vc and WBOT_POT_OUTRO_MAPA or 0))
		end
		if k.custo < 99999 and (esc == nil or k.soma > esc.soma or (k.soma == esc.soma and k.custo < esc.custo)) then esc = k end
		table.insert(txts, string.format("%s %d,%d map %d = %d (go %d, back %d%s, %s)", l[2], l[4], l[5], l[3],
			math.floor(math.min(k.custo, 99999)), math.floor(math.min(ida, 99999)), math.floor(volta), l[3] ~= vc and ", other map" or "", k.como))
	end
	if esc == nil and table.getn(cands) > 0 and WBOT_Log then
		pcall(WBOT_Log, "POT no shop with a known way for " .. table.concat(faltam, ", "))
	end
	if WBOT_Log then pcall(WBOT_Log, "POT shops for " .. table.concat(faltam, ", ") .. " (lv " .. lv .. "): " .. table.concat(txts, "; ")) end
	return esc
end

-- ===== compra na janela =====
-- itens da loja aberta: {[cid] = {tipo da lista, indice}}
function WBOT_PotLojaItens(npcId, npcOid)
	local out = {}
	if uiBusinessGetNpcShopInfo == nil or uiBusinessGetItemInfo == nil then return out end
	local ok, info = pcall(uiBusinessGetNpcShopInfo, npcId, npcOid)
	if not ok or type(info) ~= "table" or type(info.ItemCount) ~= "table" then return out end
	local listas = {{EV_NPC_SHOP_ITEM_NORMAL, info.ItemCount.NormalItem, "NormalItemList"},
		{EV_NPC_SHOP_ITEM_LIMIT, info.ItemCount.LimitItem, "LimitItemList"}}
	for _, L in ipairs(listas) do
		for i = 0, (tonumber(L[2]) or 0) - 1 do
			local okI, t = pcall(uiBusinessGetItemInfo, npcId, npcOid, L[1], i)
			local it = okI and type(t) == "table" and t[L[3]]
			if type(it) == "table" and it.TableID and out[it.TableID] == nil then out[it.TableID] = {L[1], i} end
		end
	end
	return out
end

function WBOT_PotPorClique(cid)
	local ok, ci = pcall(uiItemGetItemClassInfoByTableIndex, cid)
	local n = ok and type(ci) == "table" and tonumber(ci.InitCount)
	if n == nil or n < 1 then n = WBOT_POT_PASSO_QTD end
	return n
end

-- plano de compra: para cada familia dos atalhos, a melhor que a loja tem para o meu nivel, ate a quantidade
function WBOT_PotPlano(P, lista)
	local lv = WBOT_MeuNivel()
	local qtd = WBOT_PotQtd()
	local bolsa = WBOT_PotNaBolsa()
	local fams = WBOT_PotFamilias(bolsa)
	local plano = {}
	for nome, f in pairs(fams) do
		local mc, ml
		for cid in pairs(lista) do
			local info = WBOT_PotItemInfo(cid)
			if info and info[1] == nome and info[2] <= lv and (ml == nil or info[2] > ml) then mc, ml = cid, info[2] end
		end
		if mc and f.total < qtd then
			local por = WBOT_PotPorClique(mc)
			local cliques = math.ceil((qtd - f.total) / por)
			table.insert(plano, {cid = mc, fam = nome, cliques = cliques, por = por, feitos = 0})
		end
	end
	return plano
end

function WBOT_PotComprar(agora, B)
	local P = B.pot
	local f = uiGetglobal("layWorld.frmNpcShopEx")
	local npcId = (f and f:Get("NpcId")) or B.npcIdT
	local npcOid = (f and f:Get("NpcObjectId")) or B.npcOid
	if npcId == nil or npcOid == nil then
		WBOT_Estado("Potions: waiting for the shop window")
		return
	end
	if P.plano == nil then
		local lista = WBOT_PotLojaItens(npcId, npcOid)
		P.plano = WBOT_PotPlano(P, lista)
		local txt = {}
		for _, it in ipairs(P.plano) do
			table.insert(txt, string.format("%s x%d", WBOT_PotNome(it.cid), it.cliques * it.por))
		end
		if WBOT_Log then pcall(WBOT_Log, "POT shop open: buying " .. (table.concat(txt, ", ") ~= "" and table.concat(txt, ", ") or "nothing")) end
	end
	-- um carrinho por vez: poe ate encher (AddBuyItem false) e compra
	local noCarro = 0
	for _, it in ipairs(P.plano) do
		while it.feitos < it.cliques do
			local lista = P.lista or WBOT_PotLojaItens(npcId, npcOid)
			P.lista = lista
			local pos = lista[it.cid]
			if pos == nil then it.feitos = it.cliques; break end
			local ok, r = pcall(uiBusinessAddBuyItem, npcId, npcOid, pos[1], pos[2])
			if not ok or r == false then break end
			it.feitos = it.feitos + 1
			it.noCarro = (it.noCarro or 0) + 1
			noCarro = noCarro + 1
		end
		if it.feitos < it.cliques then break end
	end
	if noCarro == 0 then
		local falta = false
		for _, it in ipairs(P.plano) do if it.feitos < it.cliques then falta = true end end
		if falta then P.erro = "the shop did not accept more (money or bag full?)" end
		B.feita, B.fase = "comprar", nil
		WBOT_QEsconde("layWorld.frmNpcShopEx")
		return
	end
	local ok, r = pcall(uiBusinessBuy, npcOid)
	if ok and r ~= false then
		for _, it in ipairs(P.plano) do
			P.compradas = (P.compradas or 0) + (it.noCarro or 0) * it.por
			it.noCarro = 0
		end
		if WBOT_Log then pcall(WBOT_Log, "POT bought " .. tostring(P.compradas) .. " so far") end
		WBOT_Estado("Potions: bought " .. tostring(P.compradas))
	else
		P.erro = "not enough money"
		for _, it in ipairs(P.plano) do it.feitos = it.feitos - (it.noCarro or 0); it.noCarro = 0 end
		B.feita, B.fase = "comprar", nil
		WBOT_QEsconde("layWorld.frmNpcShopEx")
		return
	end
	local falta = false
	for _, it in ipairs(P.plano) do if it.feitos < it.cliques then falta = true end end
	if not falta then B.feita, B.fase = "comprar", nil end
	-- fecha a janela: com mais para comprar, o motor da bolsa abre de novo (carrinho novo, como o botao Buy do jogo)
	WBOT_QEsconde("layWorld.frmNpcShopEx")
	P.lista = nil
end

function WBOT_PotFimTxt(B)
	local P = B.pot or {}
	local txt = string.format("potions: bought %d at %s", P.compradas or 0, tostring(P.npc and P.npc[4]))
	if P.erro then
		txt = txt .. " (" .. P.erro .. ")"
		if B.sf then WBOT.potSemAte = WBOT_Agora() + WBOT_POT_FALHOU end   -- v2.288: sem dinheiro: nao fica indo e voltando
	end
	if (P.compradas or 0) == 0 then
		WBOT.potSemAte = WBOT_Agora() + WBOT_POT_FALHOU
		if P.npc then
			WBOT.potLojaRuim = WBOT.potLojaRuim or {}
			WBOT.potLojaRuim[P.npc[5] .. ":" .. P.npc[2] .. ":" .. P.npc[3]] = WBOT_Agora() + WBOT_POT_FALHOU
		end
	end
	WBOT.potProx = 0
	WBOT_PotSt(txt)
	return txt
end

-- ===== ida =====
function WBOT_PotIr(agora, faltam, botao)
	local esc = WBOT_PotEscolherLoja(agora, faltam)
	if esc == nil then
		WBOT.potSemAte = agora + WBOT_POT_SEM_LOJA
		local txt = "no shop known with " .. table.concat(faltam, ", ") .. " for my level"
		-- v3.17 (Char nv 61: "Fighting Healing Potion" so vende em Torn Land / Wuhua, mapa de nivel 85+): diz onde
		if string.find(txt, "Fighting ", 1, true) and WBOT_MeuNivel() < 85 then
			txt = "Fighting potions are only sold at Torn Land / Wuhua (level 85+). Use the Auctioneer, or put Healing/Mana Potion on the hotkey"
		end
		WBOT_PotSt(txt)
		if uiClientMsg then pcall(uiClientMsg, "WBOT: " .. txt, false) end
		if WBOT_Log then pcall(WBOT_Log, "POT " .. txt) end
		return false
	end
	local l = esc.loja
	local npc = {l[3], l[4], l[5], l[2], l[1]}
	WBOT.bolsaSemAte = nil
	WBOT.bolsa = {inicio = agora, ini = WBOT_GuardaIniCaca(), correio = WBOT_TabId(), so = "comprar", pot = {npc = npc, faltam = faltam},
		auto = not botao}   -- v2.161: sem botao = ida automatica (o Stop cancela)
	local txt = string.format("out of %s: going to %s (%d,%d map %d, %s)", table.concat(faltam, ", "), tostring(l[2]), l[4], l[5], l[3], esc.como)
	WBOT_PotSt(txt)
	if WBOT_Log then pcall(WBOT_Log, "POT " .. txt .. (botao and " [button]" or "")) end
	return true
end

-- familias dos atalhos sem nenhuma pocao que eu possa usar
function WBOT_PotFaltam(fams)
	local r = {}
	for nome, f in pairs(fams) do
		if f.total <= 0 then table.insert(r, nome) end
	end
	table.sort(r)
	return r
end

-- botao "Go buy now": todas as familias dos atalhos abaixo da quantidade (ou Cancel)
function WBOT_PotIrClique()
	local agora = WBOT_Agora()
	if WBOT.bolsa then WBOT_BolsaCancelar(agora); return end
	local fams = WBOT_PotFamilias(WBOT_PotNaBolsa())
	local lst = {}
	for nome, f in pairs(fams) do
		if f.total < WBOT_PotQtd() then table.insert(lst, nome) end
	end
	table.sort(lst)
	if table.getn(lst) == 0 then
		WBOT_PotSt("no potion on the hotkeys below the quantity")
		return
	end
	WBOT_PotIr(agora, lst, true)
	WBOT_BolsaBotoes()
end

-- tick (bot ligado), antes da bolsa: troca de atalho e, se faltar, comeca a ida
function WBOT_PotTick(agora)
	if WBOT.bolsa ~= nil or agora < (WBOT.potProx or 0) then return false end
	WBOT.potProx = agora + WBOT_POT_INTERVALO
	local bolsa = WBOT_PotNaBolsa()
	local fams = WBOT_PotFamilias(bolsa)
	WBOT_PotTrocarAtalhos(fams, bolsa)
	WBOT_PotDesenhar(fams)
	if not WBOT_PotLigado() or agora < (WBOT.potSemAte or 0) then return false end
	local faltam = WBOT_PotFaltam(fams)
	if table.getn(faltam) == 0 then return false end
	local c = WBOT_Posicao()
	if c == nil or WBOT.caveRun or WBOT_EmVoo() or (WBOT_FollowNaCave and WBOT_FollowNaCave(c)) then return false end
	-- em luta: termina antes; depois espera a vida voltar a % de "Back to fight"
	if WBOT_EmBatalha(agora) or agora < (WBOT.hpCaiuAte or 0) then return false end
	local id, _, _, _, _, _, _, _, hp = WBOT_AlvoInfo()
	if id and id ~= 0 and hp and hp > 0 and not WBOT_IdAmigo(id) then return false end
	local h, hm = uiGetMyInfo("Hp")
	local volta = tonumber(WBOT_GetCfg("WBotVolta") or "") or 90
	if h and hm and hm > 0 and h * 100 / hm < volta then
		WBOT_PotSt(string.format("out of %s: resting to %d%% before going", table.concat(faltam, ", "), volta))
		return false
	end
	return WBOT_PotIr(agora, faltam, false)
end

-- ===== pet =====
function WBOT_PetComida()
	local ok, lst = pcall(WBOT_BolsaItens)
	if not ok or type(lst) ~= "table" then return nil end
	for _, it in ipairs(lst) do
		local okC, ci = pcall(uiItemGetItemClassInfoByTableIndex, it.cid)
		if okC and type(ci) == "table" and tonumber(ci.Type) == WBOT_PET_COMIDA then return it.oid, it.cid end
	end
	return nil
end

function WBOT_PetTick(agora)
	if not WBOT_PetLigado() or agora < (WBOT.petProx or 0) or uiUserGetCurrentCombatPetData == nil then return end
	WBOT.petProx = agora + WBOT_PET_INTERVALO
	local ok, pid, morto, _, _, alegria = pcall(uiUserGetCurrentCombatPetData)
	if not ok or not pid or pid == 0 or morto then
		WBOT_PetSt("no combat pet out")
		return
	end
	alegria = tonumber(alegria) or 100
	local pct = WBOT_PetPct()
	if alegria >= pct then
		WBOT_PetSt(string.format("pet happiness %d (feeds below %d)", alegria, pct))
		return
	end
	local oid, cid = WBOT_PetComida()
	if oid == nil then
		WBOT_PetSt(string.format("pet happiness %d: no pet food in the bag", alegria))
		if agora >= (WBOT.petAvisoAte or 0) then
			WBOT.petAvisoAte = agora + 300
			if uiClientMsg then pcall(uiClientMsg, "WBOT: pet happiness " .. alegria .. ", no pet food in the bag", false) end
		end
		return
	end
	if Local_Item_UseItemDispatcher and type(Local_Item_UseItemDispatcher) == "table" then
		pcall(Local_Item_UseItemDispatcher.Use, Local_Item_UseItemDispatcher, oid)
		local okP, proc = pcall(Local_Item_UseItemDispatcher.IsProcessing, Local_Item_UseItemDispatcher)
		if okP and proc then pcall(Local_Item_UseItemDispatcher.Target, Local_Item_UseItemDispatcher, pid) end
	end
	WBOT_PetSt(string.format("pet happiness %d: feeding (item %d)", alegria, cid or 0))
	if WBOT_Log then pcall(WBOT_Log, string.format("PET happiness %d below %d: feeding item %d", alegria, pct, cid or 0)) end
end

-- ===== janela (aba Loot > Potions) =====
function WBOT_PotSt(txt)
	WBOT.potSt = txt
	local l = WBOT_Filho("lbPotSt")
	if l then pcall(l.SetText, l, tostring(txt)) end
end

function WBOT_PetSt(txt)
	local l = WBOT_Filho("lbPetSt")
	if l then pcall(l.SetText, l, tostring(txt)) end
end

function WBOT_PotDesenhar(fams)
	fams = fams or WBOT_PotFamilias(WBOT_PotNaBolsa())
	local nomes = {}
	for nome in pairs(fams) do table.insert(nomes, nome) end
	table.sort(nomes)
	for i = 1, 4 do
		local l = WBOT_Filho("lbPot" .. i)
		if l then
			local f = fams[nomes[i] or ""]
			local txt = ""
			if f then
				local m = f.melhor and WBOT_PotItemInfo(f.melhor)
				txt = string.format("%s: %d usable%s", f.nome, f.total, m and (" (best lvl " .. m[2] .. ")") or "")
			elseif i == 1 then
				txt = "(no potion on the hotkeys)"
			end
			pcall(l.SetText, l, txt)
		end
	end
end

function WBOT_PotCarregar()
	local cb = WBOT_Filho("cbPot")
	if cb then pcall(cb.SetChecked, cb, WBOT_PotLigado()) end
	cb = WBOT_Filho("cbPotTroca")
	if cb then pcall(cb.SetChecked, cb, WBOT_PotTrocaLigada()) end
	cb = WBOT_Filho("cbPotSF")
	if cb then pcall(cb.SetChecked, cb, WBOT_SfLigado()) end
	cb = WBOT_Filho("cbPet")
	if cb then pcall(cb.SetChecked, cb, WBOT_PetLigado()) end
	pcall(WBOT_PotDesenhar)
	if WBOT.potSt then WBOT_PotSt(WBOT.potSt) end
end

function WBOT_PotClique(self)
	WBOT_SetCfg("WBotPot", self:getChecked() and "1" or "0")
	WBOT.potSemAte, WBOT.potProx = nil, 0
end

function WBOT_PotTrocaClique(self)
	WBOT_SetCfg("WBotPotTroca", self:getChecked() and "1" or "0")
end

function WBOT_PetClique(self)
	WBOT_SetCfg("WBotPet", self:getChecked() and "1" or "0")
	WBOT.petProx = 0
end

function WBOT_PotQtdMudar(delta)
	local n = WBOT_PotQtd() + delta
	if n < WBOT_POT_PASSO_QTD then n = WBOT_POT_PASSO_QTD end
	if n > WBOT_POT_QTD_MAX then n = WBOT_POT_QTD_MAX end
	WBOT_SetCfg("WBotPotQtd", tostring(n))
	local q = WBOT_Filho("ebPotQtd")
	if q then pcall(q.SetText, q, tostring(n)) end
end

function WBOT_PotMais() WBOT_PotQtdMudar(WBOT_POT_PASSO_QTD) end
function WBOT_PotMenos() WBOT_PotQtdMudar(-WBOT_POT_PASSO_QTD) end
