-- ===== Auctioneer (v2.120, pedido do usuario): aba Loot > Auction =====
-- Como o client oficial anuncia (frm_buy_ex.lua, desmontado): uiAuctionSetSaleItemObjectId(oid) ->
-- uiAuctionSetSaleDuration(0..2) -> uiAuctionSetSalePrice(lance inicial, compra ja) (cobres) ->
-- uiAuctionGetHandlingCharge() -> uiAuctionSaleItem(). Resposta: EVENT_UserAuctionRep / EVENT_AuctionUpdate.
-- Janela aberta pelo link "auction:NA?NA=0" do dialogo do Auctioneer (EVENT_UserViewAuction, arg[1] = NPC).
-- Busca: uiAuctionSetBrowseItemType/Name/Color/Party/CanUse + uiAuctionBrowseItem() -> EVENT_AuctionBrowseUpdate;
-- a lista inteira vem de uma vez: n = uiAuctionGetItemInfo(), uiAuctionGetBrowseItemInfo(0..n-1) (OwnerName,
-- BuyerName, BasePrice, UniquePrice, BidPrice, PassTime, Duration, ItemObjectId) e
-- uiAuctionGetItemInfoByObjectId(ItemObjectId) (TableId, Count, ColorShow).
-- Preco: cada tipo de item da grade tem lance inicial, compra ja, duracao e "preco por unidade" (x a pilha).
-- Sem preco salvo nao anuncia. Lance abaixo do que o NPC paga (m_Value x 0,3, CBusinessRule::GetItemSalePrice
-- no game_server) nao anuncia. So pelo botao "Go auctioneer" (nunca na bolsa cheia). Usa o motor da bolsa
-- (14_bolsa: fases "leilao" e "mercado").

WBOT_LE_N = 30
WBOT_LE_PRAZO = 300           -- s para chegar, abrir e terminar (muitos itens / muitas buscas)
WBOT_LE_NPC_FRACAO = 0.3       -- o NPC paga m_Value x 0,3
WBOT_LE_RESPOSTA = 6           -- s esperando o servidor depois de anunciar
WBOT_LE_TENTA = 2              -- tentativas por item
WBOT_LE_MERC_ESPERA = 8        -- s esperando a lista da busca
WBOT_LE_MERC_PASSO = 1.5       -- s entre uma busca e outra (devagar, para nao ser derrubado)
WBOT_LE_ARQ = "wbot_leilao.txt"   -- v2.208: so o nome antigo; cada personagem le/grava o seu (WBOT_LeArq)

-- v2.208 (pedido do usuario): o mercado lido era um arquivo comum do PC e os clients se misturavam.
-- Agora cada personagem tem o seu: ui/wbot_leilao_<nome>.txt.
function WBOT_LeArq()
	local nome = WBOT_CfgNome and WBOT_CfgNome()
	if nome == nil then return nil, nil end
	local limpo = string.gsub(nome, "[^%w]", function(ch) return string.format("_%02x", string.byte(ch)) end)
	return WBOT_CFG_DIR .. "wbot_leilao_" .. limpo .. ".txt", nome
end

-- v2.208: "Read only my Auction items" = so as buscas pelo nome dos itens da grade (sem as categorias)
function WBOT_LeSoGrade() return WBOT_GetCfg("WBotLeSo") == "1" end
function WBOT_LeSoClique(self)
	WBOT_SetCfg("WBotLeSo", self:getChecked() == true and "1" or "0")
end
WBOT_LE_SUG_DESCONTO = 0.95    -- compra ja sugerida = menor preco por unidade do mercado x isso
WBOT_LE_SUG_LANCE = 0.7        -- lance inicial sugerido = compra ja x isso (so sem lance no mercado)
WBOT_LE_NOMES_MAX = 30         -- v2.123: no maximo isso de buscas pelo nome (itens da grade)
WBOT_LE_SUG_SEM_MERC = {2, 4}  -- sem anuncio no mercado: lance / compra ja = o que o NPC paga x isso
-- categorias da busca (frm_buy_ex.lua); a 1a busca e "todas"
WBOT_LE_CATS = {"EV_ITEM_TYPE_MAINTRUMP", "EV_ITEM_TYPE_SUBTRUMP", "EV_ITEM_TYPE_CLOTHING", "EV_ITEM_TYPE_GLOVE",
	"EV_ITEM_TYPE_SHOES", "EV_ITEM_TYPE_CUFF", "EV_ITEM_TYPE_KNEEPAD", "EV_ITEM_TYPE_SASH", "EV_ITEM_TYPE_RING",
	"EV_ITEM_TYPE_AMULET", "EV_AUCTION_BROWSE_TYPE_EXPENDABLE", "EV_AUCTION_BROWSE_TYPE_MEDIC",
	"EV_AUCTION_BROWSE_TYPE_STONE", "EV_AUCTION_BROWSE_TYPE_OTHER"}

WBOT_LEILAO = {}   -- [espaco] = {c = tipo, i = lance, b = compra ja, d = 1..3, u = 0/1} (i = nil: sem preco)

function WBOT_LeGlobal(nome)
	if _G then return _G[nome] end
	return nil
end

-- duracoes: o client manda o codigo 0/1/2; o oficial e 2/8/24 h, o nosso servidor 24 h / 15 dias / 30 dias
function WBOT_LeDuracoes()
	if WBOT_FORM_OBJ ~= nil then return {"2 Hours", "8 Hours", "24 Hours"} end
	return {"24 Hours", "15 Days", "30 Days"}
end

function WBOT_LeilaoLer()
	WBOT_LEILAO = {}
	local s = WBOT_GetCfg("WBotLeilao") or ""
	for i, c, l, b, d, u in WBOT_Itera(s, "(%d+):(%d+):(%-?%d*):(%-?%d*):(%d):(%d)") do
		i = tonumber(i)
		if i and i >= 1 and i <= WBOT_LE_N then
			WBOT_LEILAO[i] = {c = tonumber(c), i = tonumber(l), b = tonumber(b), d = tonumber(d) or 3, u = tonumber(u) or 0}
		end
	end
	WBOT.leDe = WBOT_CfgNome and WBOT_CfgNome() or true
end

function WBOT_LeilaoGarante()
	if WBOT.leDe == nil or (WBOT_CfgNome and WBOT.leDe ~= WBOT_CfgNome()) then WBOT_LeilaoLer() end
end

function WBOT_LeilaoSalvarCfg()
	local partes = {}
	for i = 1, WBOT_LE_N do
		local p = WBOT_LEILAO[i]
		if p and p.c then
			table.insert(partes, string.format("%d:%d:%s:%s:%d:%d", i, p.c, p.i and tostring(p.i) or "",
				p.b and tostring(p.b) or "", p.d or 3, p.u or 0))
		end
	end
	WBOT_SetCfg("WBotLeilao", table.concat(partes, ","))
end

-- preco salvo do tipo (nil = sem preco)
function WBOT_LeilaoPreco(c)
	WBOT_LeilaoGarante()
	for k = 1, WBOT_LE_N do   -- v2.209: na ordem da grade (pairs podia pegar outro espaco do mesmo item)
		local p = WBOT_LEILAO[k]
		if p and p.c == c and p.i and p.i > 0 then return p end
	end
	return nil
end

-- v2.209 (pedido do usuario: "x stack nao soma, coloca preco de 1x por 99x"): a linha da quantidade mostra o
-- total que vai para a maior pilha da bolsa quando o preco e por unidade
function WBOT_LeQtdTxt(c, un, i, b)
	local q, pilhas, maior = 0, 0, 0
	for _, it in ipairs((WBOT_BolsaItens())) do
		if it.cid == c then
			local n = WBOT_LeQtd(it.oid)
			q = q + n; pilhas = pilhas + 1
			if n > maior then maior = n end
		end
	end
	local t = string.format("In bag: %d (%d slot%s)", q, pilhas, pilhas == 1 and "" or "s")
	if un and maior > 1 and i and i > 0 then
		t = t .. string.format(". x%d = %s / %s", maior, WBOT_LeTxtDinheiro(i * maior), WBOT_LeTxtDinheiro((b or 0) * maior))
	end
	return t
end

function WBOT_LeilaoTem(c)
	WBOT_LeilaoGarante()
	for _, p in pairs(WBOT_LEILAO) do
		if p.c == c then return true end
	end
	return false
end

-- o que o NPC paga por 1 unidade (nil = valor desconhecido)
function WBOT_LeNpcPaga(c)
	local tab = WBOT_BolsaDado(WBOT_VALOR_O, WBOT_VALOR_N)
	local v = tab and tab[c]
	if v == nil or v <= 0 then return nil end
	return math.floor(v * WBOT_LE_NPC_FRACAO)
end

function WBOT_LeQtd(oid)
	local info = uiItemGetBagItemInfoByObjectId(oid)
	local n = info and tonumber(info.Count)
	if n == nil or n < 1 then n = 1 end
	return n
end

function WBOT_LeTxtDinheiro(v)
	if v == nil then return "-" end
	v = math.floor(v)
	local g = math.floor(v / 10000)
	local s = math.floor((v - g * 10000) / 100)
	local c = v - g * 10000 - s * 100
	local t = {}
	if g > 0 then table.insert(t, g .. "g") end
	if s > 0 then table.insert(t, s .. "s") end
	if c > 0 or table.getn(t) == 0 then table.insert(t, c .. "c") end
	return table.concat(t, " ")
end

-- ===== grade =====
function WBOT_Leilao_Desenha(i)
	local bt = WBOT_Filho("btLe" .. i)
	if bt == nil then return end
	local icon = 0
	local p = WBOT_LEILAO[i]
	if p and p.c then
		local info = uiItemGetItemClassInfoByTableIndex(p.c)
		if info and info.Icon then icon = SAPI.GetImage(info.Icon) end
	end
	bt:SetNormalImage(icon)
	if bt.SetUltraTextNormal then
		local txt = ""
		if p and p.c and not (p.i and p.i > 0) then txt = "?" end
		if p and WBOT.leSel == i then txt = txt .. "*" end
		pcall(bt.SetUltraTextNormal, bt, txt)
	end
end

function WBOT_Leilao_Espaco(self)
	local _, _, n = string.find(self:getName() or "", "btLe(%d+)$")
	return tonumber(n)
end

function WBOT_Leilao_DragIn(self, drag)
	local src = uiGetglobal(drag)
	if src == nil or src:Get(EV_UI_SHORTCUT_OWNER_KEY) ~= EV_UI_SHORTCUT_OWNER_ITEM then return end
	local c = src:Get(EV_UI_SHORTCUT_CLASSID_KEY)
	local i = WBOT_Leilao_Espaco(self)
	if c == nil or c == 0 or i == nil then return end
	if uiClearDrag then uiClearDrag() end
	WBOT_LeilaoGarante()
	local velho = nil
	for k, v in pairs(WBOT_LEILAO) do
		if v.c == c then velho = v; WBOT_LEILAO[k] = nil; WBOT_Leilao_Desenha(k) end
	end
	WBOT_LEILAO[i] = velho or {c = c, d = 3, u = 0}
	WBOT.leSel = i
	WBOT_LeilaoSalvarCfg()
	WBOT_LeilaoDesenhar()
end

function WBOT_Leilao_Limpar(self)
	local i = WBOT_Leilao_Espaco(self)
	if i == nil or WBOT_LEILAO[i] == nil then return end
	WBOT_LEILAO[i] = nil
	if WBOT.leSel == i then WBOT.leSel = nil end
	WBOT_LeilaoSalvarCfg()
	WBOT_LeilaoDesenhar()
end

function WBOT_Leilao_Clique(self)
	local i = WBOT_Leilao_Espaco(self)
	if i == nil or WBOT_LEILAO[i] == nil then return end
	WBOT.leSel = i
	WBOT_LeilaoDesenhar()
end

-- ===== editor do item escolhido =====
function WBOT_LeSetDinheiro(pfx, v)
	local g, a, c = "", "", ""
	if v and v > 0 then
		g = math.floor(v / 10000)
		a = math.floor((v - g * 10000) / 100)
		c = v - g * 10000 - a * 100
		g, a, c = tostring(g), tostring(a), tostring(c)
	end
	for suf, t in pairs({G = g, A = a, C = c}) do
		local eb = WBOT_Filho(pfx .. suf)
		if eb then eb:SetText(t) end
	end
end

-- cobres; nil = as 3 caixas vazias
function WBOT_LeLerDinheiro(pfx)
	local tot, algum = 0, false
	for suf, mul in pairs({G = 10000, A = 100, C = 1}) do
		local eb = WBOT_Filho(pfx .. suf)
		local t = eb and eb:getText()
		local n = tonumber(t or "")
		if n then
			algum = true
			tot = tot + math.floor(n) * mul
		end
	end
	if not algum then return nil end
	return tot
end

function WBOT_LeEditorDur(d)
	for k = 1, 3 do
		local cb = WBOT_Filho("cbLeD" .. k)
		if cb then cb:SetChecked(k == d) end
	end
	WBOT.leDur = d
end

function WBOT_LeilaoDurClique(k)
	WBOT_LeEditorDur(k)
end

function WBOT_LeilaoUnClique(self)
	WBOT.leUn = self:getChecked() == true
	local p = WBOT.leSel and WBOT_LEILAO[WBOT.leSel]
	local lb = WBOT_Filho("lbLeQtd")
	if p and lb then lb:SetText(WBOT_LeQtdTxt(p.c, WBOT.leUn, WBOT_LeLerDinheiro("ebLeI"), WBOT_LeLerDinheiro("ebLeB"))) end
end

function WBOT_LeSt(txt)
	WBOT.leSt = txt
	local lb = WBOT_Filho("lbLeSt")
	if lb then lb:SetText(txt or "") end
end

-- mercado lido (arquivo comum do PC): [tipo] = {n anuncios, min compra ja por unidade, min lance por unidade, quando}
function WBOT_LeilaoMercLer()
	local arq, dono = WBOT_LeArq()
	WBOT.leMerc, WBOT.leMercT, WBOT.leMercDono = {}, nil, dono
	if io == nil or io.open == nil or arq == nil then return end
	local ok, f = pcall(io.open, arq, "r")
	if not ok or f == nil then return end
	for l in f:lines() do
		local _, _, t = string.find(l, "^T (%d+)")
		if t then WBOT.leMercT = tonumber(t) end
		local _, _, c, cor, n, base, uni, bid = string.find(l, "^L (%d+) (%-?%d+) (%d+) (%d+) (%d+) (%d+)")
		if c then
			c, n, base, uni, bid = tonumber(c), tonumber(n), tonumber(base), tonumber(uni), tonumber(bid)
			if n < 1 then n = 1 end
			local m = WBOT.leMerc[c] or {n = 0}
			m.n = m.n + 1
			if uni > 0 and (m.uni == nil or uni / n < m.uni) then m.uni = uni / n end
			local lance = bid > 0 and bid or base
			if lance > 0 and (m.lance == nil or lance / n < m.lance) then m.lance = lance / n end
			WBOT.leMerc[c] = m
		end
	end
	f:close()
end

function WBOT_LeMerc(c)
	if WBOT.leMerc == nil or WBOT.leMercDono ~= (WBOT_CfgNome and WBOT_CfgNome()) then WBOT_LeilaoMercLer() end
	return WBOT.leMerc[c]
end

-- sugestao por unidade: lance, compra ja, de onde veio
function WBOT_LeilaoSugestao(c)
	local npc = WBOT_LeNpcPaga(c) or 0
	local m = WBOT_LeMerc(c)
	if m and m.uni then
		local b = math.max(math.floor(m.uni * WBOT_LE_SUG_DESCONTO), npc + 1)
		local i = math.floor(b * WBOT_LE_SUG_LANCE)
		if m.lance then i = math.floor(m.lance * WBOT_LE_SUG_DESCONTO) end   -- v2.123: lance pelo menor lance a venda
		i = math.max(i, npc + 1)
		if i > b then i = b end
		return i, b, "market"
	end
	if m and m.lance then
		local i = math.max(math.floor(m.lance), npc + 1)
		return i, 0, "market (bids only)"
	end
	if npc > 0 then
		return npc * WBOT_LE_SUG_SEM_MERC[1], npc * WBOT_LE_SUG_SEM_MERC[2], "NPC price x" .. WBOT_LE_SUG_SEM_MERC[1] .. "/x" .. WBOT_LE_SUG_SEM_MERC[2]
	end
	return nil
end

function WBOT_LeilaoDesenhar()
	WBOT_LeilaoGarante()
	for i = 1, WBOT_LE_N do WBOT_Leilao_Desenha(i) end
	local cbSo = WBOT_Filho("cbLeSo")
	if cbSo then cbSo:SetChecked(WBOT_LeSoGrade()) end
	local dur = WBOT_LeDuracoes()
	for k = 1, 3 do
		local lb = WBOT_Filho("lbLeD" .. k)
		if lb then lb:SetText(dur[k]) end
	end
	local p = WBOT.leSel and WBOT_LEILAO[WBOT.leSel]
	local function txt(n, t)
		local lb = WBOT_Filho(n)
		if lb then lb:SetText(t or "") end
	end
	if p == nil then
		WBOT.leSel = nil
		txt("lbLeNome", "(click an item)")
		txt("lbLeQtd", "")
		WBOT_LeSetDinheiro("ebLeI", nil)
		WBOT_LeSetDinheiro("ebLeB", nil)
		WBOT_LeEditorDur(3)
		for k = 1, 4 do txt("lbLeM" .. k, "") end
	else
		local info = uiItemGetItemClassInfoByTableIndex(p.c)
		txt("lbLeNome", tostring(info and info.Name or ("#" .. p.c)))
		txt("lbLeQtd", WBOT_LeQtdTxt(p.c, p.u == 1, p.i, p.b))
		WBOT_LeSetDinheiro("ebLeI", p.i)
		WBOT_LeSetDinheiro("ebLeB", p.b)
		WBOT_LeEditorDur(p.d or 3)
		local cb = WBOT_Filho("cbLeUn")
		if cb then cb:SetChecked(p.u == 1) end
		WBOT.leUn = p.u == 1
		local npc = WBOT_LeNpcPaga(p.c)
		txt("lbLeM1", "NPC pays: " .. (npc and (WBOT_LeTxtDinheiro(npc) .. " each") or "unknown"))
		local m = WBOT_LeMerc(p.c)
		if m then
			txt("lbLeM2", string.format("Market: %d listing%s", m.n, m.n == 1 and "" or "s"))
			txt("lbLeM3", "Cheapest each: buy " .. WBOT_LeTxtDinheiro(m.uni) .. ", bid " .. WBOT_LeTxtDinheiro(m.lance))
		else
			txt("lbLeM2", "Market: none seen" .. (WBOT.leMercT and "" or " (Read market)"))
			txt("lbLeM3", "")
		end
		local quando = ""
		if WBOT.leMercT and os and os.time then
			quando = string.format("market read %d min ago", math.floor((os.time() - WBOT.leMercT) / 60))
		end
		local tv = WBOT.leTaxaVista and WBOT.leTaxaVista[p.c]
		if tv then
			quando = string.format("Fee seen: %s (x%d, %s)", WBOT_LeTxtDinheiro(tv[1]), tv[2], WBOT_LeDuracoes()[tv[3]] or "?")
				.. (quando ~= "" and "; " .. quando or "")
		end
		txt("lbLeM4", quando)
	end
	WBOT_LeSt(WBOT.leSt)
end

-- confere o preco (por unidade ou da pilha) contra o NPC; devolve texto do problema ou nil
function WBOT_LeilaoProblema(c, i, b, qtd)
	if i == nil or i <= 0 then return "no start price" end
	if b and b > 0 and b < i then return "buy now below start price" end
	local npc = WBOT_LeNpcPaga(c)
	if npc and npc > 0 and i < npc * qtd then
		return "start price below what the NPC pays (" .. WBOT_LeTxtDinheiro(npc * qtd) .. ")"
	end
	return nil
end

function WBOT_LeilaoSalvarClique()
	local p = WBOT.leSel and WBOT_LEILAO[WBOT.leSel]
	if p == nil then WBOT_LeSt("Click an item of the grid first."); return end
	local i, b = WBOT_LeLerDinheiro("ebLeI"), WBOT_LeLerDinheiro("ebLeB")
	local un = WBOT.leUn == true
	local prob = WBOT_LeilaoProblema(p.c, i, b, 1)
	if prob then WBOT_LeSt("Not saved: " .. prob .. ".") return end
	p.i, p.b, p.d, p.u = i, b or 0, WBOT.leDur or 3, un and 1 or 0
	WBOT_LeilaoSalvarCfg()
	WBOT_LeSt("Price saved" .. (un and " (per unit)." or " (whole stack)."))
	WBOT_LeilaoDesenhar()
end

function WBOT_LeilaoSugerirClique()
	local p = WBOT.leSel and WBOT_LEILAO[WBOT.leSel]
	if p == nil then WBOT_LeSt("Click an item of the grid first."); return end
	WBOT_LeilaoMercLer()
	local i, b, de = WBOT_LeilaoSugestao(p.c)
	if i == nil then WBOT_LeSt("No suggestion: item value unknown and not seen in the market."); return end
	WBOT_LeSetDinheiro("ebLeI", i)
	WBOT_LeSetDinheiro("ebLeB", b)
	local cb = WBOT_Filho("cbLeUn")
	if cb then cb:SetChecked(true) end
	WBOT.leUn = true
	WBOT_LeSt("Suggested per unit (" .. de .. "). Check it and Save price.")
end

-- ===== itens da bolsa a anunciar =====
function WBOT_LeilaoParaVender()
	local out = {}
	local lst = WBOT_BolsaItens()
	for _, it in ipairs(lst) do
		if WBOT_LeilaoTem(it.cid) and not WBOT_BolsaItemEnc(it) then table.insert(out, it) end
	end
	return out
end

-- botoes
function WBOT_LeilaoFuncoes(fase)
	if fase == "mercado" then return uiAuctionBrowseItem ~= nil and uiAuctionGetBrowseItemInfo ~= nil end
	return uiAuctionSaleItem ~= nil and uiAuctionSetSalePrice ~= nil and uiAuctionSetSaleItemObjectId ~= nil
end

function WBOT_LeilaoIr(fase)
	local agora = WBOT_Agora()
	local B = WBOT.bolsa
	if B then   -- v2.126: botao = Cancel
		WBOT_BolsaCancelar(agora)
		return
	end
	if not WBOT_LeilaoFuncoes(fase) then
		WBOT_LeSt("This client has no auction functions in Lua: not supported here.")
		if WBOT_Log then pcall(WBOT_Log, "AUCTION " .. fase .. ": uiAuction functions missing in this client") end
		return
	end
	if fase == "leilao" then
		local n, sem = 0, {}
		for _, it in ipairs(WBOT_LeilaoParaVender()) do
			if WBOT_LeilaoPreco(it.cid) then n = n + 1 else sem[it.cid] = true end
		end
		if n == 0 then
			local algum = false
			for _ in pairs(sem) do algum = true end
			WBOT_LeSt(algum and "Items in the bag have no price saved." or "Nothing in the bag is in the Auction grid.")
			return
		end
	elseif fase == "mercado" and WBOT_LeSoGrade() and table.getn(WBOT_LeilaoNomesBusca()) == 0 then
		WBOT_LeSt("Read only my items: the Auction grid is empty.")
		return
	end
	if WBOT_BolsaNpc("auction") == nil then
		WBOT_LeSt("No Auctioneer known on this map.")
		return
	end
	WBOT.bolsaSemAte = nil
	WBOT.bolsa = {inicio = agora, ini = WBOT_GuardaIniCaca(), correio = {}, so = fase}
	WBOT_LeSt(fase == "leilao" and "Going to the Auctioneer..." or "Going to read the market...")
	if WBOT_Log then pcall(WBOT_Log, "AUCTION go " .. fase .. " (button)") end
end

function WBOT_LeilaoIrClique() WBOT_LeilaoIr("leilao") end
function WBOT_LeilaoMercadoClique() WBOT_LeilaoIr("mercado") end

-- ===== na janela: anunciar um por vez =====
function WBOT_LeilaoVender(agora, B)
	B.leFora = B.leFora or {}
	B.leTent = B.leTent or {}
	if not B.leCond and uiAuctionGetSaleCondition then
		B.leCond = true
		local ok, a1, a2, a3, a4, a5 = pcall(uiAuctionGetSaleCondition)
		if WBOT_Log then pcall(WBOT_Log, "AUCTION sale condition: " .. table.concat({tostring(a1), tostring(a2), tostring(a3), tostring(a4), tostring(a5)}, " ")) end
	end
	local L = B.le
	if L then
		local noBag = uiItemGetBagItemInfoByObjectId(L.oid) ~= nil
		if not noBag then
			B.leilados = (B.leilados or 0) + 1
			B.leTaxa = (B.leTaxa or 0) + (L.taxa or 0)
			if WBOT_Log then pcall(WBOT_Log, string.format("AUCTION listed %s x%d: start %d buy %d (%s), fee %s", L.nome, L.qtd, L.i, L.b, L.dur, tostring(L.taxa))) end
			B.le = nil
			WBOT_LeSt(string.format("Listed %d (fee %s)", B.leilados, WBOT_LeTxtDinheiro(B.leTaxa)))
			return
		end
		if agora - L.desde < WBOT_LE_RESPOSTA then return end
		B.le = nil
		if (B.leTent[L.oid] or 0) >= WBOT_LE_TENTA then
			B.leFora[L.oid] = true
			B.leFalhou = (B.leFalhou or 0) + 1
			if WBOT_Log then pcall(WBOT_Log, "AUCTION " .. L.nome .. ": not listed (server did not take it; limit reached or not enough money?)") end
		end
		return
	end
	for _, it in ipairs(WBOT_LeilaoParaVender()) do
		local p = WBOT_LeilaoPreco(it.cid)
		if p and not B.leFora[it.oid] then
			local info = uiItemGetItemClassInfoByTableIndex(it.cid)
			local nome = tostring(info and info.Name or it.cid)
			local qtd = WBOT_LeQtd(it.oid)
			local mult = (p.u == 1) and qtd or 1
			local i, b = p.i * mult, (p.b or 0) * mult
			local prob = WBOT_LeilaoProblema(it.cid, i, b, qtd)
			if prob then
				B.leFora[it.oid] = true
				if WBOT_Log then pcall(WBOT_Log, "AUCTION " .. nome .. " x" .. qtd .. ": skipped, " .. prob) end
				WBOT_LeSt("Skipped " .. nome .. ": " .. prob)
				return
			end
			if uiAuctionSetSaleItemObjectId(it.oid) == false then
				B.leFora[it.oid] = true
				if WBOT_Log then pcall(WBOT_Log, "AUCTION " .. nome .. ": the game refused the item (bound?)") end
				return
			end
			if uiAuctionSetSaleDuration then uiAuctionSetSaleDuration((p.d or 3) - 1) end
			if uiAuctionSetSalePrice(i, b) == false then
				B.leFora[it.oid] = true
				if WBOT_Log then pcall(WBOT_Log, "AUCTION " .. nome .. ": the game refused the price " .. i .. "/" .. b) end
				return
			end
			local taxa = uiAuctionGetHandlingCharge and tonumber(uiAuctionGetHandlingCharge()) or nil
			if taxa and taxa > 0 then
				WBOT.leTaxaVista = WBOT.leTaxaVista or {}
				WBOT.leTaxaVista[it.cid] = {taxa, qtd, p.d or 3}
			end
			-- v2.121 (print do usuario: "You lost 3 Silver 60 Copper" por item barato): lance ou compra ja que nao
			-- passam da taxa = prejuizo certo; nao anuncia
			if taxa and taxa > 0 and (i <= taxa or (b > 0 and b <= taxa)) then
				B.leFora[it.oid] = true
				B.leCaro = (B.leCaro or 0) + 1
				pcall(uiAuctionSetSaleItemObjectId, 0)
				if WBOT_Log then pcall(WBOT_Log, string.format("AUCTION %s x%d: skipped, price %d/%d not above the fee %d", nome, qtd, i, b, taxa)) end
				WBOT_LeSt("Skipped " .. nome .. ": price not above the fee " .. WBOT_LeTxtDinheiro(taxa))
				return
			end
			B.leTent[it.oid] = (B.leTent[it.oid] or 0) + 1
			if WBOT_Log then pcall(WBOT_Log, string.format("AUCTION list %s x%d: %s, start %d, buy now %d (saved %d/%d)",
				nome, qtd, p.u == 1 and "per unit" or "whole stack", i, b, p.i or 0, p.b or 0)) end
			uiAuctionSaleItem()
			B.le = {oid = it.oid, cid = it.cid, nome = nome, qtd = qtd, i = i, b = b, taxa = taxa, desde = agora,
				dur = WBOT_LeDuracoes()[p.d or 3]}
			WBOT_Estado("Auction: listing " .. nome)
			return
		end
	end
	B.feita = "leilao"
	B.fase = nil
end

-- ===== na janela: ler o mercado (busca "todas" e depois cada categoria) =====
function WBOT_LeilaoMercado(agora, B)
	local M = B.merc
	if M == nil then
		M = {passo = 0, lidos = {}, n = 0, prox = 0, nomes = WBOT_LeilaoNomesBusca(), porNome = {}, so = WBOT_LeSoGrade()}
		M.passo = -table.getn(M.nomes)   -- v2.123: passos negativos = busca pelo nome de cada item da grade
		B.merc = M
	end
	if M.esperando then
		if B.mercEv == nil and agora < M.esperaAte then return end
		M.esperando = nil
		local n = uiAuctionGetItemInfo and uiAuctionGetItemInfo() or 0
		local novos = 0
		for k = 0, (tonumber(n) or 0) - 1 do
			local ok, info = pcall(uiAuctionGetBrowseItemInfo, k)
			if ok and type(info) == "table" and info.ItemObjectId then
				local chave = tostring(info.Id64 or info.ItemObjectId)
				if M.lidos[chave] == nil then
					local it = uiAuctionGetItemInfoByObjectId and uiAuctionGetItemInfoByObjectId(info.ItemObjectId)
					if type(it) == "table" and it.TableId then
						local q = tonumber(it.Count) or 1
						local cl = uiItemGetItemClassInfoByTableIndex(it.TableId)
						if cl and cl.IsCountable == false then q = 1 end
						M.lidos[chave] = {it.TableId, tonumber(it.ColorShow) or 0, q, tonumber(info.BasePrice) or 0,
							tonumber(info.UniquePrice) or 0, tonumber(info.BidPrice) or 0, tonumber(info.Duration) or 0,
							tonumber(info.PassTime) or 0, tostring(info.OwnerName or "")}
						M.n = M.n + 1
						novos = novos + 1
					end
				end
			end
		end
		local rotulo = tostring(M.passo)
		if M.passo < 0 then
			local alvo = M.nomes[table.getn(M.nomes) + M.passo + 1]
			rotulo = '"' .. alvo[2] .. '"'
			M.porNome[alvo[1]] = tonumber(n) or 0
		end
		if WBOT_Log then pcall(WBOT_Log, string.format("AUCTION market search %s: %s results, %d new", rotulo, tostring(n), novos)) end
		M.passo = M.passo + 1
		M.prox = agora + WBOT_LE_MERC_PASSO
		WBOT_LeSt(string.format("Reading market: %d listings", M.n))
		return
	end
	if agora < M.prox then return end
	if M.passo > table.getn(WBOT_LE_CATS) or (M.so and M.passo >= 0) then
		WBOT_LeilaoMercGravar(M)
		B.mercLidos = M.n
		B.feita = "mercado"
		B.fase = nil
		return
	end
	local todos = WBOT_LeGlobal("EV_AUCTION_BROWSE_TYPE_ALL")
	local tipo = todos
	local nome = ""
	if M.passo > 0 then tipo = WBOT_LeGlobal(WBOT_LE_CATS[M.passo]) end
	if M.passo < 0 then nome = M.nomes[table.getn(M.nomes) + M.passo + 1][2] end
	if tipo == nil then M.passo = M.passo + 1; return end
	if M.passo < 0 and uiAuctionSetBrowseName == nil then
		M.passo = 0
		if M.so then M.so = nil end   -- sem busca por nome: le tudo
		return
	end
	if uiAuctionSetBrowseItemType then pcall(uiAuctionSetBrowseItemType, tipo, todos) end
	if uiAuctionSetBrowseName then pcall(uiAuctionSetBrowseName, nome) end
	if uiAuctionSetBrowseColor and WBOT_LeGlobal("EV_AUCTION_BROWSE_COLOR_ALL") then pcall(uiAuctionSetBrowseColor, WBOT_LeGlobal("EV_AUCTION_BROWSE_COLOR_ALL")) end
	if uiAuctionSetBrowseParty and WBOT_LeGlobal("EV_PARTY_ALL") then pcall(uiAuctionSetBrowseParty, WBOT_LeGlobal("EV_PARTY_ALL")) end
	if uiAuctionSetBrowseCanUse then pcall(uiAuctionSetBrowseCanUse, false) end
	B.mercEv = nil
	uiAuctionBrowseItem()
	M.esperando = true
	M.esperaAte = agora + WBOT_LE_MERC_ESPERA
	if M.passo < 0 then
		WBOT_Estado("Auction: reading the market (" .. nome .. ")")
	else
		WBOT_Estado("Auction: reading the market (" .. M.passo .. "/" .. table.getn(WBOT_LE_CATS) .. ")")
	end
end

-- v2.123: cada busca do leilao volta no maximo 48 anuncios (wbot_leilao.txt de 05/12: todas as categorias grandes
-- pararam em 48 e nenhuma Medium Emerald entrou, com 34 a venda). Antes das categorias, uma busca pelo nome de
-- cada item da grade Auction (e do selecionado): {tipo, nome}, sem repetir nome.
function WBOT_LeilaoNomesBusca()
	WBOT_LeilaoGarante()
	local lst, visto = {}, {}
	local function por(c)
		if c == nil then return end
		local info = uiItemGetItemClassInfoByTableIndex(c)
		local nome = info and info.Name
		if nome == nil or nome == "" or visto[nome] then return end
		visto[nome] = true
		table.insert(lst, {c, tostring(nome)})
	end
	local sel = WBOT.leSel and WBOT_LEILAO[WBOT.leSel]
	if sel then por(sel.c) end
	for i = 1, WBOT_LE_N do
		local p = WBOT_LEILAO[i]
		if p and p.c then por(p.c) end
	end
	while table.getn(lst) > WBOT_LE_NOMES_MAX do table.remove(lst) end
	return lst
end

function WBOT_LeilaoMercGravar(M)
	local arq = WBOT_LeArq()
	if io == nil or io.open == nil or arq == nil then return end
	-- v2.208: so os itens da grade = os outros itens ja lidos antes continuam no arquivo
	local manter = {}
	if M.so then
		local buscados = {}
		for _, a in ipairs(M.nomes) do buscados[a[1]] = true end
		local ok0, f0 = pcall(io.open, arq, "r")
		if ok0 and f0 then
			for l in f0:lines() do
				local _, _, c = string.find(l, "^L (%d+) ")
				if c and not buscados[tonumber(c)] then table.insert(manter, l) end
			end
			f0:close()
		end
	end
	local ok, f = pcall(io.open, arq, "w")
	if not ok or f == nil then return end
	f:write("T " .. tostring(os and os.time and os.time() or 0) .. "\n")
	f:write("# L tipo cor qtd lance_inicial compra_ja lance_atual duracao passou dono\n")
	for _, r in pairs(M.lidos) do
		f:write(string.format("L %d %d %d %d %d %d %d %d %s\n", r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9]))
	end
	for _, l in ipairs(manter) do f:write(l .. "\n") end
	f:close()
	WBOT_LeilaoMercLer()
end

-- texto do fim (WBOT_Bolsa)
function WBOT_LeilaoFimTxt(B)
	if B.so == "mercado" then
		return string.format("market read: %d listings", B.mercLidos or 0)
	end
	local t = string.format("auction: listed %d, fee %s", B.leilados or 0, WBOT_LeTxtDinheiro(B.leTaxa or 0))
	if (B.leFalhou or 0) > 0 then t = t .. string.format(", %d not taken by the server", B.leFalhou) end
	if (B.leCaro or 0) > 0 then t = t .. string.format(", %d skipped (price not above the fee)", B.leCaro) end
	return t
end
