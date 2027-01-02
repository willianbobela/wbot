-- WBOT modulo 11_loot: Loot, grade "Never pick", equipamento a manter, itens conhecidos.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- ===== Extensao "Ext.": itens que o jogador NAO quer pegar =====
-- O pet pega o loot pelo servidor (o client nao escolhe), entao o WBOT apaga (uiItemDeleteItem, o mesmo do "apagar
-- item" da bolsa) todo item cujo TIPO esteja na grade, quando ele cai num espaco novo da bolsa e o bot esta ligado.
-- Arrastar um item da bolsa para a grade guarda o tipo (o item continua na bolsa); clique direito tira.
WBOT_BLOQ_N = 60   -- v2.6: 10 linhas de 6 (era 30)
WBOT_BLOQ = {}               -- [espaco] = indice da tabela de itens (tipo)
function WBOT_Ext()
	local f = WBOT_Form()
	if f == nil then return nil end
	return SAPI.GetChild(f, "wbBloq")
end

function WBOT_Bloq_Desenha(i)
	local e = WBOT_Ext()
	local bt = e and SAPI.GetChild(e, "btB" .. i)
	if bt == nil then return end
	local icon = 0
	local c = WBOT_BLOQ[i]
	if c then
		local info = uiItemGetItemClassInfoByTableIndex(c)
		if info and info.Icon then icon = SAPI.GetImage(info.Icon) end
	end
	bt:SetNormalImage(icon)
end

function WBOT_Bloq_Carregar()
	WBOT_BLOQ = {}
	local s = WBOT_GetCfg("WBotBloq") or ""
	for i, c in WBOT_Itera(s, "(%d+):(%d+)") do
		i, c = tonumber(i), tonumber(c)
		if i and c and i >= 1 and i <= WBOT_BLOQ_N then WBOT_BLOQ[i] = c end
	end
	for i = 1, WBOT_BLOQ_N do WBOT_Bloq_Desenha(i) end
	WBOT_Eq_Carregar()
end

function WBOT_Bloq_Salvar()
	local partes = {}
	for i = 1, WBOT_BLOQ_N do
		if WBOT_BLOQ[i] then table.insert(partes, i .. ":" .. WBOT_BLOQ[i]) end
	end
	WBOT_SetCfg("WBotBloq", table.concat(partes, ","))
end

function WBOT_Bloq_Espaco(self)
	local _, _, n = string.find(self:getName() or "", "btB(%d+)$")
	return tonumber(n)
end

function WBOT_Bloq_DragIn(self, drag)
	local src = uiGetglobal(drag)
	if src == nil or src:Get(EV_UI_SHORTCUT_OWNER_KEY) ~= EV_UI_SHORTCUT_OWNER_ITEM then return end
	local c = src:Get(EV_UI_SHORTCUT_CLASSID_KEY)
	local i = WBOT_Bloq_Espaco(self)
	if c == nil or c == 0 or i == nil then return end
	for k, v in pairs(WBOT_BLOQ) do         -- o mesmo tipo nao fica em dois espacos
		if v == c then WBOT_BLOQ[k] = nil; WBOT_Bloq_Desenha(k) end
	end
	WBOT_BLOQ[i] = c
	WBOT_Bloq_Desenha(i)
	WBOT_Bloq_Salvar()
	if uiClearDrag then uiClearDrag() end
end

function WBOT_Bloq_Limpar(self)
	local i = WBOT_Bloq_Espaco(self)
	if i == nil or WBOT_BLOQ[i] == nil then return end
	WBOT_BLOQ[i] = nil
	WBOT_Bloq_Desenha(i)
	WBOT_Bloq_Salvar()
end

-- v2.8: botao "Arrange": junta os itens no comeco da grade, na ordem atual, sem buracos
function WBOT_Bloq_Arrumar()
	local lista = {}
	for i = 1, WBOT_BLOQ_N do
		if WBOT_BLOQ[i] then table.insert(lista, WBOT_BLOQ[i]) end
	end
	WBOT_BLOQ = {}
	for k, c in ipairs(lista) do WBOT_BLOQ[k] = c end
	for i = 1, WBOT_BLOQ_N do WBOT_Bloq_Desenha(i) end
	WBOT_Bloq_Salvar()
end

function WBOT_Bloq_Alternar()
	WBOT_Pagina("loot")   -- v2.3: aba Loot
end

-- v2.204: peca de conjunto (as roxas; WBOT_CONJ_O/_N gerados por ferramentas/evtool/wbot_conjuntos.py do itemsuit.csv)
function WBOT_ItemConjunto(cid)
	cid = tonumber(cid)
	if cid == nil then return false end
	local t
	if WBOT_FORM_OBJ == nil then t = WBOT_CONJ_N or WBOT_CONJ_O else t = WBOT_CONJ_O or WBOT_CONJ_N end
	return t ~= nil and t[cid] ~= nil
end

-- ===== Equipamento a manter (painel "Ext.", abaixo da grade) =====
-- Tabela parte x cor: marcado = MANTER; desmarcado = o item e apagado quando cai na bolsa (bot ligado). Parte =
-- m_Type da tabela de itens (classInfo.Type), cor = Color da instancia (uiItemGetBagItemInfoByObjectId). As cores
-- "plus" (4-7) nao tem caixa e sempre ficam. Sem configuracao salva, tudo vem marcado (nao apaga nada).
-- Amuleto: por numero de status, nao por cor. No attrib.csv o branco/verde sai com 1 status (1 resistencia) e o azul
-- ou melhor com 2 (Con + 1 resistencia) ou 7 (Con + as 5 resistencias + Max HP%). O de 7 e o unico com mais de uma
-- resistencia: conta os elementos no texto (hint) do item, 4 ou mais = 7 status.
WBOT_EQ_PARTES = {   -- {m_Type, constante do client}
	{3, "EV_ITEM_TYPE_CLOTHING"}, {8, "EV_ITEM_TYPE_SASH"}, {4, "EV_ITEM_TYPE_GLOVE"}, {7, "EV_ITEM_TYPE_KNEEPAD"},
	{5, "EV_ITEM_TYPE_SHOES"}, {6, "EV_ITEM_TYPE_CUFF"}, {9, "EV_ITEM_TYPE_RING"},
	{1, "EV_ITEM_TYPE_MAINTRUMP"}, {2, "EV_ITEM_TYPE_SUBTRUMP"},   -- v2.7: arma e talisma assistente
}
WBOT_EQ_CORES = {{0, "EV_ITEM_COLOR_WHITE", "White"}, {1, "EV_ITEM_COLOR_GREEN", "Green"},
	{2, "EV_ITEM_COLOR_BLUE", "Blue"}, {3, "EV_ITEM_COLOR_GOLDEN", "Golden"}}
WBOT_EQ_STATS = {1, 2, 7}
WBOT_EQ_ELEMENTOS = {   -- {chave do idioma, texto de reserva}
	{"msg_firearm", "Fire"}, {"msg_watorarm", "Water"}, {"msg_foarm", "Buddha"},
	{"msg_poisonarm", "Poison"}, {"msg_lightarm", "Lightning"},
}
WBOT_EQ_MIN_ELEMENTOS = 4
WBOT_EQ = nil   -- {apaga = {[tipo] = {[cor] = nome}}, amuleto = {[1|2|7] = true se apaga}}

function WBOT_Eq_Caixa(nome)
	local e = WBOT_Ext()
	return e and SAPI.GetChild(e, nome)
end

-- "WBotEqK" = "v,3:0,3:1,...,a1,a2,a7" (o que fica). Sem o "v" inicial = nunca salvo = tudo fica.
function WBOT_Eq_Mantidos()
	local s = tostring(WBOT_GetCfg("WBotEqK") or "")
	if string.sub(s, 1, 1) ~= "v" then return nil end
	local t = {}
	for k in WBOT_Itera(s, "([%w:]+)") do t[k] = true end
	-- v2.7: configuracao salva antes da arma/assistente (sem a marca "w12") = essas linhas ficam todas marcadas
	if t["w12"] == nil then
		for _, tp in ipairs({1, 2}) do
			for c = 0, 3 do t[tp .. ":" .. c] = true end
		end
	end
	return t
end

function WBOT_Eq_Carregar()
	local m = WBOT_Eq_Mantidos()
	WBOT_EQ = {apaga = {}, amuleto = {}}
	for _, p in ipairs(WBOT_EQ_PARTES) do
		local tipo = WBOT_Constante(p[2], p[1])
		for _, c in ipairs(WBOT_EQ_CORES) do
			local fica = (m == nil) or m[p[1] .. ":" .. c[1]] == true
			local cb = WBOT_Eq_Caixa("cbE" .. p[1] .. "_" .. c[1])
			if cb then cb:SetChecked(fica) end
			if not fica then
				WBOT_EQ.apaga[tipo] = WBOT_EQ.apaga[tipo] or {}
				WBOT_EQ.apaga[tipo][WBOT_Constante(c[2], c[1])] = c[3]
			end
		end
	end
	for _, n in ipairs(WBOT_EQ_STATS) do
		local fica = (m == nil) or m["a" .. n] == true
		local cb = WBOT_Eq_Caixa("cbAm" .. n)
		if cb then cb:SetChecked(fica) end
		if not fica then WBOT_EQ.amuleto[n] = true end
	end
end

function WBOT_Eq_Clique(self)
	local l = {"v", "w12"}
	for _, p in ipairs(WBOT_EQ_PARTES) do
		for _, c in ipairs(WBOT_EQ_CORES) do
			local cb = WBOT_Eq_Caixa("cbE" .. p[1] .. "_" .. c[1])
			if cb and cb:getChecked() == true then table.insert(l, p[1] .. ":" .. c[1]) end
		end
	end
	for _, n in ipairs(WBOT_EQ_STATS) do
		local cb = WBOT_Eq_Caixa("cbAm" .. n)
		if cb and cb:getChecked() == true then table.insert(l, "a" .. n) end
	end
	WBOT_SetCfg("WBotEqK", table.concat(l, ","))
	WBOT_Eq_Carregar()
end

-- quantos dos 5 elementos aparecem no texto do item (nil = sem texto)
function WBOT_Eq_Elementos(id)
	if uiItemGetBagItemHintByObjectId == nil then return nil end
	local hint = uiItemGetBagItemHintByObjectId(id)
	if type(hint) ~= "string" or hint == "" then return nil end
	local n = 0
	for _, el in ipairs(WBOT_EQ_ELEMENTOS) do
		local achou = string.find(hint, el[2], 1, true)
		if not achou and uiLanString then
			local t = uiLanString(el[1])
			if type(t) == "string" and t ~= "" and t ~= el[1] then achou = string.find(hint, t, 1, true) end
		end
		if achou then n = n + 1 end
	end
	return n
end

-- motivo para apagar o equipamento (nil = fica)
function WBOT_Eq_Motivo(id, classe)
	if WBOT_EQ == nil then WBOT_Eq_Carregar() end
	local tipo = classe.Type
	if tipo == WBOT_Constante("EV_ITEM_TYPE_AMULET", 10) then
		if next(WBOT_EQ.amuleto) == nil then return nil end
		local info = uiItemGetBagItemInfoByObjectId(id)
		if info == nil or info.Color == nil then return nil end
		local stats
		if info.Color <= WBOT_Constante("EV_ITEM_COLOR_GREEN", 1) then
			stats = 1
		else
			local n = WBOT_Eq_Elementos(id)
			if n == nil then return nil end
			stats = (n >= WBOT_EQ_MIN_ELEMENTOS) and 7 or 2
		end
		if WBOT_EQ.amuleto[stats] then return "amulet " .. stats .. " stat" .. ((stats > 1) and "s" or "") end
		return nil
	end
	local cores = WBOT_EQ.apaga[tipo]
	if cores == nil then return nil end
	local info = uiItemGetBagItemInfoByObjectId(id)
	if info and info.Color ~= nil and cores[info.Color] then return cores[info.Color] end
	return nil
end

-- v1.106: so apaga DROP. Desequipar, tirar do banco, comprar etc. tambem dispara "bag_item_added". Agora:
--  * WBOT.conhecidos = ids de objeto que ja estavam na bolsa ou equipados (varredura no Start e a cada
--    WBOT_CONHECIDOS_INTERVALO s); item com id conhecido = so mudou de lugar, fica;
--  * item novo com janela de loja/banco/armazem/correio/troca/lojinha/quest aberta = nao e drop, fica.
WBOT_CONHECIDOS_INTERVALO = 3
WBOT_JANELAS_NAO_DROP = {"frmNpcShopEx", "frmSaleShopEx", "frmFreeShopEx", "frmLookFreeShopEx", "frmWarehouseEx",
	"frmWarebagEx", "frmGuildWarehouseEx", "frmMailEx", "frmMailTextsEx", "frmSendMail", "frmStallTalkEx",
	"frmOtherStallTalkEx", "frmTaskEx", "frmPointCardEx", "frmItemPointEx", "frmTradeEx", "frmUserTradeEx",
	"frmAuctionEx", "frmPointShop", "frmPointShopEx"}

function WBOT_JanelaNaoDrop()
	for _, n in ipairs(WBOT_JANELAS_NAO_DROP) do
		local f = uiGetglobal("layWorld." .. n)
		if f and f:getVisible() then return n end
	end
	return nil
end
WBOT_EQUIP_PARTES = {"EV_EQUIP_PART_AMULET1", "EV_EQUIP_PART_AMULET2", "EV_EQUIP_PART_CLOAK", "EV_EQUIP_PART_CLOTHING",
	"EV_EQUIP_PART_CUFF", "EV_EQUIP_PART_GLOVE", "EV_EQUIP_PART_HELM", "EV_EQUIP_PART_KNEEPAD", "EV_EQUIP_PART_MAINTRUMP",
	"EV_EQUIP_PART_PANTS", "EV_EQUIP_PART_RING1", "EV_EQUIP_PART_RING2", "EV_EQUIP_PART_SASH", "EV_EQUIP_PART_SHOES",
	"EV_EQUIP_PART_SHOULDER", "EV_EQUIP_PART_SUBTRUMP1", "EV_EQUIP_PART_SUBTRUMP2", "EV_EQUIP_PART_WEAPON"}

function WBOT_ConhecidosScan()
	local t = WBOT.conhecidos or WBOT_TabId()
	if uiItemGetItemBagCount and uiItemGetItemBagInfoByIndex and uiItemGetItemInfoByCoord then
		local nb = uiItemGetItemBagCount() or 0
		for bag = 0, nb - 1 do
			local linhas, colunas = uiItemGetItemBagInfoByIndex(bag)
			for l = 0, (linhas or 0) - 1 do
				for c = 0, (colunas or 0) - 1 do
					local oid = uiItemGetItemInfoByCoord(bag, l, c)
					if oid and oid ~= 0 then t[oid] = true end
				end
			end
		end
	end
	if uiItemGetCurEquipItemByPart then
		for _, nome in ipairs(WBOT_EQUIP_PARTES) do
			local parte = _G and _G[nome]
			if type(parte) == "number" then
				local ok, oid = pcall(uiItemGetCurEquipItemByPart, parte)
				if ok and oid and oid ~= 0 then t[oid] = true end
			end
		end
	end
	WBOT.conhecidos = t
end

-- evento da bolsa (registrado no widget do tick, que fica sempre visivel): item novo num espaco -> apaga se o tipo
-- estiver na grade ou se o filtro de equipamento pegar. So "bag_item_added" (espaco novo): um item que entra numa
-- pilha que o jogador ja tinha nao e apagado, para nao levar junto as copias dele.
-- v2.249 (log do Char30 24/12): cada -wbotr deixa um widget do tick antigo no client, e todos recebem os eventos: com 11, um
-- dialogo virava 11 cliques, e a fila ficava mais de 1 min cheia (bot parado). So conta o widget atual (como no OnUpdate)
-- e, sem saber qual e, o mesmo dialogo repetido no mesmo instante so vale uma vez
function WBOT_EventoRepetido(self, event, arg)
	if WBOT_TICK_OBJ and SAPI.Equal then
		local ok, igual = pcall(SAPI.Equal, self, WBOT_TICK_OBJ)
		if ok then return not igual end
	end
	if (event ~= "event_interactive_with_npc" and event ~= "event_show_task_dialog") or type(arg) ~= "table" then return false end
	local k = event .. "|" .. tostring(arg[1]) .. "|" .. tostring(arg[2]) .. "|" .. tostring(arg[3])
	local u, agora = WBOT.evUlt, WBOT_Agora()
	if u and u[1] == k and agora - u[2] < 0.1 then return true end
	WBOT.evUlt = {k, agora}
	return false
end

function WBOT_Bloq_OnEvent(self, event, arg)
	if WBOT_EventoRepetido(self, event, arg) then return end
	if event == "RefreshRankResult" then WBOT_GRankEvento(); return end   -- v3.27
	pcall(WBOT_LogEvento, event, arg)       -- v1.58
	if event == "CEV_ITEM_UPTATE_WEAPON_BEGIN" or event == "CEV_ITEM_UPTATE_WEAPON_END" then
		WBOT_EncEvento(event)             -- v1.42
		return
	end
	if WBOT_BolsaEvento(event, arg) then return end   -- v2.110: venda / armazem / correio (bolsa cheia)
	if event == "bag_item_update" then return end   -- v1.105: so para o log (pilha que ja existia)
	if event == "event_chat_received" then pcall(WBOT_ChatRecebido, arg); return end   -- v1.123
	if event ~= "bag_item_added" then          -- eventos das quests (dialogo do NPC, concluir, lista)
		WBOT_QEvento(event, arg)
		return
	end
	-- v1.105: cada item novo vai para o log (-wbotlog) com a decisao, para conferir grade/tabela (ex.: em time)
	if arg == nil then return end
	local id, c = uiItemGetItemInfoByCoord(arg[2], arg[3], arg[4])
	local info = c and uiItemGetItemClassInfoByTableIndex(c)
	local function log(dec)
		if not WBOT_LogLigado() then return end
		local cor = "?"
		if id then
			local ok, bi = pcall(uiItemGetBagItemInfoByObjectId, id)
			if ok and bi and bi.Color ~= nil then cor = tostring(bi.Color) end
		end
		WBOT_Log(string.format("ITEM %s class=%s type=%s color=%s bag=%s,%s,%s -> %s", tostring(info and info.Name),
			tostring(c), tostring(info and info.Type), cor, tostring(arg[2]), tostring(arg[3]), tostring(arg[4]), dec))
	end
	-- v2.72 (pedido do usuario): a grade e a tabela de equipamento valem tambem com o bot parado, com as mesmas regras
	-- v2.73 (pedido do usuario): "No Auto Loot" e a chave principal da aba Loot: desligada, a grade e a tabela Keep
	-- nao apagam nada
	if not WBOT_LootLigado() then pcall(log, "kept (No Auto Loot off)"); return end
	if WBOT.conhecidos == nil then pcall(WBOT_ConhecidosScan) end   -- 1o evento depois de carregar: o que ja tem fica
	if id == nil or c == nil then pcall(log, "kept (no item at that slot)"); return end
	-- v1.106: so drop: id ja visto (desequipou/moveu) ou janela de loja/banco/troca aberta = fica
	WBOT.conhecidos = WBOT.conhecidos or WBOT_TabId()
	if WBOT.conhecidos[id] then pcall(log, "kept (already had it: moved/unequipped)"); return end
	-- v2.256: o bot acabou de tirar a arma do corpo (55_destrava); ela pode voltar a bolsa com outro id
	if WBOT_Agora() < (WBOT.destravaAte or 0) and (c == WBOT.destravaCls or (info and (info.Type == 1 or info.Type == EV_ITEM_TYPE_MAINTRUMP))) then
		WBOT.conhecidos[id] = true
		pcall(log, "kept (equipment taken off by the bot)")
		return
	end
	local okj, jan = pcall(WBOT_JanelaNaoDrop)
	if okj and jan then
		WBOT.conhecidos[id] = true
		pcall(log, "kept (not a drop: " .. jan .. " open)")
		return
	end
	-- v2.204 (relato de jogador: bot apagou a armadura do conjunto roxo de nivel 40, que o jogo informa como cor
	-- branca/verde/azul): peca de conjunto (itemsuit.csv) nunca e apagada, nem pela grade nem pela tabela Keep
	if WBOT_ItemConjunto(c) then
		WBOT.conhecidos[id] = true
		pcall(log, "kept (set piece: never deleted)")
		return
	end
	for _, v in pairs(WBOT_BLOQ) do
		if v == c then
			uiItemDeleteItem(id)
			WBOT_Estado("Deleted: " .. tostring((info and info.Name) or c))
			pcall(log, "DELETED (grid)")
			return
		end
	end
	if info == nil then pcall(log, "kept (no class info)"); return end
	local motivo = WBOT_Eq_Motivo(id, info)
	if motivo then
		uiItemDeleteItem(id)
		WBOT_Estado("Deleted (" .. motivo .. "): " .. tostring(info.Name or c))
		pcall(log, "DELETED (" .. motivo .. ")")
	else
		WBOT.conhecidos[id] = true
		pcall(log, "kept")
	end
end

-- ===== Loot pelo bot (sem o Auto Pick do pet) =====
-- Depois que o alvo morre (fica selecionado com HP 0): uiSendTestEvent("WBOTV<id>") faz o wbot_client.py mandar o
-- mesmo pedido do clique no corpo (EV_C2S_ViewDropItem); o servidor abre a janela de loot e o bot pega, um por um
-- (uiLootBody_LootOne), o ouro e os itens que NAO estao na grade "Ext." (compara icone e nome, que a janela de loot
-- mostra: uiLootBody_GetBodyItemInfo). Depois fecha a janela (o OnHide dela cancela a visao do corpo).
WBOT_LOOT_ESPERA = 1.5        -- s esperando a lista do corpo antes de desistir
WBOT_LOOT_MAX = 10          -- s no maximo por corpo
WBOT_LOOT_INTERVALO = 0.3   -- s entre um item e outro

function WBOT_LootLigado()
	local cb = WBOT_Filho("cbLoot")
	return cb ~= nil and cb:getChecked() == true
end

function WBOT_LootClique(self)
	WBOT_SetCfg("WBotLoot", (self:getChecked() == true) and "1" or "0")
end

function WBOT_LootCarregar()
	local cb = WBOT_Filho("cbLoot")
	if cb then cb:SetChecked(WBOT_GetCfg("WBotLoot") == "1") end
	local cr = WBOT_Filho("cbRev")
	if cr then cr:SetChecked(WBOT_GetCfg("WBotRev") == "1") end
	local cm = WBOT_Filho("cbMonta")
	if cm then cm:SetChecked(WBOT_GetCfg("WBotMontar") == "1") end
	local cv = WBOT_Filho("cbVoltaMorte")
	if cv then cv:SetChecked(WBOT_GetCfg("WBotVoltaMorte") == "1") end
	local ct = WBOT_Filho("cbEsperaTime")         -- v2.27
	if ct then ct:SetChecked(WBOT_EsperaTimeLigado()) end
	WBOT_FbCarregar()                              -- v2.228
	local ceco = WBOT_Filho("cbEco")               -- v2.220
	if ceco then ceco:SetChecked(WBOT_EcoLigado()) end
	WBOT_EntraDesenha()                            -- v2.77
	local ce = WBOT_Filho("cbEnc")
	if ce then ce:SetChecked(WBOT_GetCfg("WBotEnc") == "1") end
	local cq = WBOT_Filho("cbEncEquip")
	if cq then cq:SetChecked(WBOT_GetCfg("WBotEncEquip") == "1") end
	for _, par in ipairs({{"cbEncCheia", "WBotEncCheia"}, {"cbEncMorte", "WBotEncMorte"}, {"cbEncQuest", "WBotEncQuest"}, {"cbTravaRange", "WBotTravaRangeOn"}}) do
		local cb = WBOT_Filho(par[1])                -- v1.81
		if cb then cb:SetChecked(WBOT_GetCfg(par[2]) == "1") end
	end
	if WBOT_EncDesenha then WBOT_EncDesenha() end
	if WBOT_TravaDesenha then WBOT_TravaDesenha() end   -- v1.102
end

-- true se o item do corpo e de um tipo da grade
function WBOT_LootBloqueado(corpo, dropid)
	local img, nome = uiLootBody_GetBodyItemInfo(corpo, dropid)
	if img == nil then return false end
	for _, c in pairs(WBOT_BLOQ) do
		local info = uiItemGetItemClassInfoByTableIndex(c)
		if info and info.Icon == img and (nome == nil or info.Name == nil or string.find(nome, info.Name, 1, true)) then
			return true
		end
	end
	return false
end

-- v2.266 (usuario: "box full dentro da cave e ele nao conseguir tirar uma arma"): dentro de cave o ultimo espaco da bolsa
-- fica livre (o 55_destrava precisa dele). Pega assim mesmo: item que ja tem pilha na bolsa e item de uma quest aceita.
function WBOT_LootReserva(agora, corpo, dropid)
	if not WBOT_FollowEhCave(WBOT_Posicao()) then return false end
	local lst, livres, total = WBOT_BolsaItens()
	if total == 0 or livres ~= 1 then return false end
	local _, nome = uiLootBody_GetBodyItemInfo(corpo, dropid)
	if nome == nil then return false end
	for _, it in ipairs(lst) do
		local info = uiItemGetItemClassInfoByTableIndex(it.cid)
		if info and info.Name and info.Name ~= "" and string.find(nome, info.Name, 1, true) then
			local ok, inst = pcall(uiItemGetBagItemInfoByObjectId, it.oid)
			if ok and type(inst) == "table" and (tonumber(inst.Count) or 1) > 1 then return false end
		end
	end
	local okQ, quests = pcall(WBOT_QLista)
	for _, q in ipairs(okQ and quests or {}) do
		local okI, info = pcall(uiTaskGetTaskInfo, q[1])
		local d = okI and info and info.Detail
		if d and string.find((d["target"] or "") .. (d["request"] or ""), nome, 1, true) then return false end
	end
	if agora >= (WBOT.reservaLog or 0) then
		WBOT.reservaLog = agora + 60
		if WBOT_Log then pcall(WBOT_Log, "BAG only 1 free slot inside the cave: leaving " .. tostring(nome) .. " on the ground") end
		pcall(uiClientMsg, "WBOT: bag almost full. Inside the cave the last slot is kept free, so new items stay on the ground.", true)
	end
	return true
end

function WBOT_LootFechar(id)
	local frm = uiGetglobal("layWorld.frmLootBodyEx")
	if frm and frm:getVisible() then
		frm:Hide()
	elseif uiLootBody_CancelViewDropItem then
		uiLootBody_CancelViewDropItem(id)
	end
	WBOT.lootados[id] = true
	WBOT.nLootados = WBOT.nLootados + 1
	if WBOT.nLootados > 200 then WBOT.lootados, WBOT.nLootados = WBOT_TabId(), 0 end
	WBOT.loot = nil
end

-- v2.71 (pedido do usuario: "que ele funcione so de selecionar esse modo"): com "No Auto Loot" marcado e o bot
-- parado, o corpo de todo alvo que o jogador viu vivo selecionado e morreu e aberto e lootado do mesmo jeito (a grade
-- "Never pick" fica no chao). So o OnUpdate chama, com o bot parado.
function WBOT_LootParado(agora)
	if not WBOT_LootLigado() then WBOT.loot = nil; return end
	if agora < (WBOT.lootParadoProx or 0) then return end
	WBOT.lootParadoProx = agora + 0.2
	pcall(WBOT_CorpoVer, agora)
	local id, _, _, _, _, _, _, _, hp = WBOT_AlvoInfo()
	if id and id ~= 0 and hp and hp > 0 and not WBOT_IdAmigo(id) then WBOT.ultimoAlvo = id end
	WBOT_Loot(agora, id, hp)
end

-- ===== v2.276 (usuario: "quem esta fazendo uma acao nao cata o item que esta no chao; verifique o chao cada vez que
-- finalizar um mob"; Char34 28/12 16:29:32: matou o ultimo mob da quest e saiu andando sem abrir o corpo). Antes so o ULTIMO
-- alvo era lembrado, e o modo Quest / Follow / cave run andavam antes do loot. Agora todo mob em que bati (ou que alguem do
-- time, com o WBOT, estava matando perto de mim) fica anotado em WBOT.corpos = {[id] = {t, c, x, y, nome}}; quando ele morre ou some do
-- alvo, o corpo e conferido antes do proximo passo. Valem as mesmas regras de sempre (grade Never pick, Keep, "No Auto
-- Loot" desligado = nada). No servidor abrir o corpo so exige que ele seja meu/do time, sem distancia (CheckBodyValid).
WBOT_CORPO_VALE = 60          -- s lembrando de um corpo
WBOT_CORPO_LONGE = 25
WBOT_CORPO_SUMIU = 0.6        -- s sem ver o mob vivo como alvo
WBOT_CORPO_MUITOS = 3         -- com tantos corpos (ou um esperando WBOT_CORPO_VELHO s) nao espera a luta do time acabar
WBOT_CORPO_VELHO = 12

-- mobs que dao item de uma quest minha ainda incompleta ({[nome] = true}, refeito a cada 2 s)
function WBOT_CorpoQuest(nome)
	if nome == nil or nome == "" then return false end
	local agora = WBOT_Agora()
	local Q = WBOT.corpoQuest
	if Q == nil or agora >= Q.ate then
		Q = {ate = agora + 2, nomes = {}}
		WBOT.corpoQuest = Q
		local ok, lista = pcall(WBOT_QLista)
		for _, v in ipairs(ok and lista or {}) do
			local d = WBOT_QDADOS and WBOT_QDADOS[v[1]]
			if d and d.i and uiTaskCanFinishTask(v[1]) ~= true then
				for _, it in ipairs(d.i) do
					if it[9] ~= 1 and it[5] then Q.nomes[string.lower(it[5])] = true end
				end
			end
		end
	end
	return Q.nomes[string.lower(nome)] == true
end

-- anota quem esta sendo morto (todo tick)
function WBOT_CorpoVer(agora)
	if not WBOT_LootLigado() then WBOT.corpos = nil; return end
	local C = WBOT.corpos or WBOT_TabId()
	WBOT.corpos = C
	local c, x, y = WBOT_Posicao()
	if c == nil then return end
	local id, nome, _, _, _, _, _, _, hp, maxhp = WBOT_AlvoInfo()
	hp, maxhp = tonumber(hp), tonumber(maxhp)
	if id and id ~= 0 and hp and hp > 0 and not WBOT_IdAmigo(id) and (id == WBOT.alvoLuta or (maxhp and hp < maxhp)) then
		C[id] = {t = agora, c = c, x = x, y = y, nome = nome, meu = true}
	end
	if WBOT.ligado and uiTeamGetMemberInfo and agora >= (WBOT.corpoTimeProx or 0) then
		WBOT.corpoTimeProx = agora + 0.5
		for i = 1, 4 do
			local ok, _, _, _, _, online, _, nm = pcall(uiTeamGetMemberInfo, i)
			if ok and online and nm ~= nil and tostring(nm) ~= "" then
				local a, pos = WBOT_FollowLerLuta(agora, tostring(nm))
				if a and a ~= 0 and pos and pos[1] == c and math.abs(pos[2] - x) + math.abs(pos[3] - y) <= WBOT_CORPO_LONGE and not WBOT_IdAmigo(a) then
					local e = C[a]
					if e then e.t = agora else C[a] = {t = agora, c = c, x = x, y = y} end
				end
			end
		end
	end
end

-- id de um corpo por conferir agora, ou nil
function WBOT_CorpoPendente(agora)
	local C = WBOT.corpos
	if C == nil or WBOT.loot or WBOT_FollowApanhando(agora) then return nil end
	local c, x, y = WBOT_Posicao()
	if c == nil then return nil end
	local cur, _, _, _, _, _, _, _, chp, cmax = WBOT_AlvoInfo()
	chp, cmax = tonumber(chp) or 0, tonumber(cmax) or 0
	local vivo = cur ~= nil and cur ~= 0 and chp > 0
	if vivo and (not WBOT.ligado or cur == WBOT.alvoLuta or chp < cmax) then return nil end   -- lutando (ou bot parado: nao mexe no alvo do jogador)
	local melhor, n = nil, 0
	for _, ie in ipairs(WBOT_IdLista(C)) do     -- v3.25: pairs direto nos ids = laco sem fim (client travado)
		local id, e = ie[1], ie[2]
		if WBOT.lootados[id] or agora - e.t > WBOT_CORPO_VALE or e.c ~= c or math.abs(e.x - x) + math.abs(e.y - y) > WBOT_CORPO_LONGE then
			C[id] = nil
		elseif agora >= (e.prox or 0) and (agora - e.t >= WBOT_CORPO_SUMIU or (id == cur and chp <= 0)) then
			n = n + 1
			if melhor == nil or e.t < C[melhor].t then melhor = id end
		end
	end
	if melhor == nil then return nil end
	local e = C[melhor]
	local T = WBOT.lutaTime
	if T and agora < T.ate and n < WBOT_CORPO_MUITOS and agora - e.t < WBOT_CORPO_VELHO and not WBOT_CorpoQuest(e.nome) then return nil end
	if melhor ~= cur then
		-- ainda vivo (outro esta batendo nele, ou eu troquei de alvo)? seleciona para ver e volta ao alvo de antes
		pcall(WBOT_AlvoSet, melhor)
		local nid, nnome, _, _, _, _, _, _, nhp = WBOT_AlvoInfo()
		local estaVivo = nid == melhor and (tonumber(nhp) or 0) > 0
		if nid == melhor and e.nome == nil then e.nome = nnome end
		if vivo then pcall(WBOT_AlvoSet, cur) elseif estaVivo then pcall(WBOT_AlvoSet, 0) end
		if estaVivo then C[melhor] = nil; return nil end
	end
	return melhor
end

-- o alvo com que eu lutava morreu (HP 0 ou sumiu) ou troquei de alvo: marca a morte. Chamada no WBOT_LootAntes (o loot vem
-- antes do resto do tick) e na caca (90_tick)
function WBOT_MorteVer(agora, id, hp)
	if WBOT.alvoLuta then
		if id == WBOT.alvoLuta and hp ~= nil and hp <= 0 then
			WBOT.alvoLuta, WBOT.voltaAposMorte = nil, WBOT_VoltaMorteLigado()
			WBOT.ultMorte = agora   -- v2.47: matou (o modo Quest conta como tentativa de drop)
		elseif id == nil or id == 0 then
			pcall(WBOT_BestMorte, WBOT.alvoLuta)   -- v2.54: o jogo desmarcou o alvo morto
			WBOT.alvoLuta, WBOT.voltaAposMorte = nil, WBOT_VoltaMorteLigado()
			WBOT.ultMorte = agora   -- v2.47: matou (o modo Quest conta como tentativa de drop)
		elseif id ~= WBOT.alvoLuta then
			WBOT.alvoLuta = nil                -- trocou de alvo (TAB) sem matar
		end
	end
end

-- antes do Follow / quest / cave run: true = conferindo um corpo
function WBOT_LootAntes(agora)
	if not WBOT_LootLigado() or WBOT_Correndo(agora) or WBOT_QuestOcupado(agora) or WBOT_FilaOcupada()
			or (WBOT.caveRun and WBOT.caveRun.modo == "S") then return false end
	local id, _, _, _, _, _, _, _, hp = WBOT_AlvoInfo()
	if WBOT_FollowLootPendente() or WBOT_CorpoPendente(agora) then
		if id and id ~= 0 and WBOT_IdAmigo(id) then WBOT_MorteVer(agora, nil, nil) else WBOT_MorteVer(agora, id, tonumber(hp)) end
		if WBOT_Loot(agora, id, hp) then return true end
	end
	-- no modo Quest: o corpo entrou na fila agora mesmo; espera a calma em vez de sair andando
	local F = WBOT.lootFila
	if WBOT.modoQuest and F and F[1] and agora - F[table.getn(F)][2] < WBOT_LOOT_FILA_CALMA and not WBOT_LootAdia(agora)
			and not (id and id ~= 0 and (tonumber(hp) or 0) > 0) then
		WBOT_Estado("Checking the ground")
		return true
	end
	return false
end

-- true = esta cuidando do loot (o tick para aqui)
-- v2.228: corpo no meio da luta (alguem batendo em mim, ou o time em luta com outro mob) fica para depois: abrir o corpo
-- custava 4 a 6 s por mob e so o tank batia. Fila WBOT.lootFila = {{id, t, cena, x, y}}, lootada quando a briga acaba
WBOT_LOOT_FILA_VALE = 60
WBOT_LOOT_FILA_LONGE = 25
WBOT_LOOT_FILA_CALMA = 1.2     -- s depois da ultima morte (o tank ainda pode estar pegando o proximo alvo)
function WBOT_LootAdia(agora)
	if WBOT.ligado ~= true then return false end
	if WBOT_FollowApanhando(agora) then return true end
	local T = WBOT.lutaTime
	return T ~= nil and agora < T.ate
end

function WBOT_LootFilaTem(agora)
	local F = WBOT.lootFila
	if F == nil then return false end
	local c, x, y = WBOT_Posicao()
	while F[1] and (agora - F[1][2] > WBOT_LOOT_FILA_VALE or c ~= F[1][3]
			or math.abs(x - F[1][4]) + math.abs(y - F[1][5]) > WBOT_LOOT_FILA_LONGE) do
		table.remove(F, 1)
	end
	return F[1] ~= nil and agora - F[table.getn(F)][2] >= WBOT_LOOT_FILA_CALMA and not WBOT_LootAdia(agora)
end

function WBOT_Loot(agora, id, hp)   -- global: o WBOT_Tick (acima) a chama
	local L = WBOT.loot
	if L == nil then
		-- se o jogo desmarcou o alvo morto, usa o ultimo alvo vivo
		if (id == nil or id == 0) and WBOT.ultimoAlvo then id, hp = WBOT.ultimoAlvo, 0 end
		local morto = id ~= nil and id ~= 0 and hp ~= nil and hp <= 0 and not WBOT.lootados[id]
		local e0 = id and WBOT.corpos and WBOT.corpos[id]
		if WBOT_LootLigado() and morto and WBOT_LootAdia(agora) and not (e0 and WBOT_CorpoQuest(e0.nome) and not WBOT_FollowApanhando(agora)) then
			local c0, x0, y0 = WBOT_Posicao()
			WBOT.lootFila = WBOT.lootFila or {}
			if c0 then table.insert(WBOT.lootFila, {id, agora, c0, x0, y0}) end
			WBOT.lootados[id], WBOT.nLootados, WBOT.ultimoAlvo = true, WBOT.nLootados + 1, nil
			if WBOT_AlvoInfo() == id then pcall(WBOT_AlvoSet, 0) end
			return false
		end
		if WBOT_LootLigado() and not morto and (hp == nil or hp <= 0 or id == nil or id == 0) and WBOT_LootFilaTem(agora) then
			id, hp = table.remove(WBOT.lootFila, 1)[1], 0
			WBOT.lootados[id] = nil
		elseif WBOT_LootLigado() and not morto then      -- v2.276: corpo que ficou para tras
			local p = WBOT_CorpoPendente(agora)
			if p then
				id, hp = p, 0
				local e = WBOT.corpos[p]
				if WBOT_Log then pcall(WBOT_Log, string.format("LOOT going back to a body: %s (%d s ago%s)", tostring(e.nome or p), math.floor(agora - e.t), e.meu and "" or ", killed by the team")) end
			end
		end
		if not WBOT_LootLigado() or id == nil or id == 0 or hp == nil or hp > 0 or WBOT.lootados[id] then
			return false
		end
		WBOT.ultimoAlvo = nil
		WBOT.loot = {id = id, desde = agora, prox = agora, feitos = WBOT_TabId(), lista = false}
		uiSendTestEvent("WBOTV" .. id)
		WBOT_Estado("Opening body")
		return true
	end
	if agora - L.desde > WBOT_LOOT_MAX then WBOT_LootFechar(L.id); return false end
	local count, lista = uiLootBody_GetViewItemInfo(L.id)
	if count == nil or count == 0 or lista == nil then
		if agora - L.desde > WBOT_LOOT_ESPERA then
			local e = WBOT.corpos and WBOT.corpos[L.id]
			WBOT_LootFechar(L.id)
			if e and not e.denovo and WBOT_CorpoQuest(e.nome) then     -- mob de quest: o corpo pode ter demorado, tenta mais uma vez
				e.denovo, e.prox, e.t = true, agora + 1.5, agora
				WBOT.lootados[L.id] = nil
			end
			return false
		end
		return true
	end
	if not L.best then
		L.best = true
		-- v3.16: o Char6 travou 3 vezes ao abrir um corpo: o log diz o que havia nele antes de mexer
		local t = {}
		for _, item in ipairs(lista) do
			local ok, _, nm = pcall(uiLootBody_GetBodyItemInfo, L.id, item.Id)
			table.insert(t, (ok and nm and nm ~= "") and string.gsub(tostring(nm), "#c%x%x%x%x%x%x", "") or "gold")
		end
		if WBOT_Log then pcall(WBOT_Log, "LOOT body " .. tostring(L.id) .. ": " .. table.concat(t, ", ")) end
		pcall(WBOT_BestCorpo, L.id, lista)   -- v2.54 Bestiary
	end
	if agora < L.prox then return true end
	for _, item in ipairs(lista) do
		if not item.IsLoot and not L.feitos[item.Id] then
			L.feitos[item.Id] = true
			local ouro = EV_NPC_BODY_DROP_TYPE_GOLD and item.Type == EV_NPC_BODY_DROP_TYPE_GOLD
			local okR, reserva = pcall(WBOT_LootReserva, agora, L.id, item.Id)
			if ouro or not (WBOT_LootBloqueado(L.id, item.Id) or (okR and reserva)) then
				uiLootBody_LootOne(L.id, item.Id)
				L.prox = agora + WBOT_LOOT_INTERVALO
				WBOT_Estado("Looting")
				return true
			end
		end
	end
	WBOT_LootFechar(L.id)   -- nada mais a pegar (o que sobrou esta na grade)
	return false
end
