-- WBOT modulo 13_enc: Encantar o talisma (Away 5 min).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- ===== v1.42: "Away 5 min: enhance" (encantar o talisma sozinho, igual a S > Enhance Talisman) =====
-- Campo: arrasta-se a arma ou um assistente (da bolsa ou do equipamento). Com a caixa marcada e o bot PARADO, se nem
-- o mouse nem o personagem se mexerem (e o HP nao cair) por WBOT_ENC_AUSENTE s, o WBOT acha o item: equipado (arma
-- ou assistente 1/2) -> desequipa para a bolsa (uiItemUnequip, igual ao clique direito na janela de itens); na bolsa ->
-- uiItemUpdate_ItemUpdateStart (o mesmo do OK da janela Enhance Talisman). Item ainda nao vinculado com o
-- TrumpNimbusLock ligado (o jogo pediria confirmacao para vincular): nao encanta e avisa (fazer a 1a vez a mao).
-- Guardado: WBotEnc (caixa), WBotEncOid (objeto) e WBotEncCls (tipo).
WBOT_ENC_AUSENTE = 300
WBOT.enc = {idle = 0, prox = 0, rodando = false}

function WBOT_EncClique(self)
	WBOT_SetCfg("WBotEnc", (self:getChecked() == true) and "1" or "0")
	local E = WBOT.enc
	E.idle = WBOT_Agora()
	E.semItemSig, E.prox = nil, 0
	-- v2.200: desligou no meio = Stop no item e equipa de volta
	if self:getChecked() ~= true and E.alvo then
		WBOT_EncParar(E.alvo.oid, "Auto enhance turned off")
		E.rodando, E.encantou = false, nil
		WBOT_EncFimTarefa("Auto enhance turned off")
		pcall(WBOT_EncReequipar)
	end
end

-- v2.139 (pedido do usuario: opcoes do Enhance organizadas): "Auto enhance" (WBotEnc) e a chave geral; o que
-- encantar: arma equipada (WBotEncArma, ligada se nunca mexida), assistentes equipados (WBotEncAssist), os 6 campos e
-- a bolsa (WBotEncBag); quando: energia >= WBotEncPct % (WBotEncCheia), depois de morrer, depois de quest e parado
-- 5 min (WBotEncAway; se nunca mexida, segue o WBotEnc, como antes).
function WBOT_EncLigado() return WBOT_GetCfg("WBotEnc") == "1" end
function WBOT_EncArmaOn() return WBOT_GetCfg("WBotEncArma") ~= "0" end
function WBOT_EncAssistOn() return WBOT_GetCfg("WBotEncAssist") == "1" end
function WBOT_EncAway()
	local v = WBOT_GetCfg("WBotEncAway")
	if v == nil or v == "" then return WBOT_EncLigado() end
	return v == "1"
end
function WBOT_EncPct()
	local n = tonumber(WBOT_GetCfg("WBotEncPct") or "")
	if n == nil then return 100 end
	if n < 10 then n = 10 elseif n > 100 then n = 100 end
	return math.floor(n)
end
function WBOT_EncCaixa(self, chave)
	WBOT_SetCfg(chave, (self:getChecked() == true) and "1" or "0")
	WBOT.enc.semItemSig, WBOT.enc.prox, WBOT.enc.cheios = nil, 0, WBOT_TabId()
	WBOT_EncDesenha()
end

-- ===== v2.200 (pedido do usuario, print da aba Enhance com a arma presa: "ela fica como se tivesse sendo usada") =====
-- 1) O jogo prende o item no encantamento ate o Stop (uiItemUpdate_ItemUpdateStop, o mesmo do Cancel e do fechar da
--    janela Enhance Talisman do jogo). O WBOT so chamava o Start: a arma ficava "em uso" (Blacksmith recusava). Agora
--    WBOT_EncParar no fim (evento de fim, energia acabou, prazo), antes de equipar de volta, ao desligar o Enhance e no
--    botao "Release items".
-- 2) Energia minima (WBotEncPct %) vale para TODOS os gatilhos (energia, morte, quest, ausente). Logs de 13/12 (Char30,
--    Char21): a cada 30 min, com 96 de energia, tirava a arma, encantava 1 s e devolvia.
-- 3) Slots fixos do corpo (arma, assistente 1, assistente 2: WBotEqFix<i>Oid/Cls): depois de encantar esses itens
--    ficam equipados. Vazio = o item que o bot tirou volta ao mesmo lugar (como antes). A lista "o que encantar" sao
--    os 6 campos (as caixas "Equipped weapon / assistants" sairam; migracao em WBOT_EncMigrar).
-- 4) Seguindo alguem (Follow), so encanta a ate WBOT_ENC_SEGUIDO (10) dele; ele se afastou mais que
--    WBOT_ENC_SEGUIDO_SAI durante o encantamento = para, equipa e segue (substitui a guarda do time da v2.107).
WBOT_ENC_SEGUIDO = 10
WBOT_ENC_SEGUIDO_SAI = 16
WBOT_ENC_FIX_N = 3
WBOT_ENC_FIX_BOTOES = {"btEncFix1", "btEncFix2", "btEncFix3"}
WBOT_ENC_FIX_NOMES = {"Weapon", "Assistant 1", "Assistant 2"}

function WBOT_EncFixParte(i)
	if i == 1 then return EV_EQUIP_PART_MAINTRUMP elseif i == 2 then return EV_EQUIP_PART_SUBTRUMP1 end
	return EV_EQUIP_PART_SUBTRUMP2
end

function WBOT_EncFixChaves(i) return "WBotEqFix" .. i .. "Oid", "WBotEqFix" .. i .. "Cls" end

function WBOT_EncFixSlot(i)
	local ko, kc = WBOT_EncFixChaves(i)
	return tonumber(WBOT_GetCfg(ko) or ""), tonumber(WBOT_GetCfg(kc) or "")
end

function WBOT_EncFixSlotDe(self)
	local n = self and self.getName and self:getName() or nil
	for i, b in ipairs(WBOT_ENC_FIX_BOTOES) do
		if n == b or (n and string.find(n, "%." .. b .. "$")) then return i end
	end
	return 1
end

function WBOT_EncFixGravar(i, oid, cls)
	local ko, kc = WBOT_EncFixChaves(i)
	WBOT_SetCfg(ko, oid and tostring(oid) or "")
	WBOT_SetCfg(kc, cls and tostring(cls) or "")
end

-- o item do slot fixo esta no corpo, na parte dele? (id igual, ou o mesmo tipo)
function WBOT_EncFixNoCorpo(i)
	local o, c = WBOT_EncFixSlot(i)
	if o == nil and (c == nil or c == 0) then return true end
	local p = WBOT_EncFixParte(i)
	if p == nil then return true end
	local id, cls = uiItemGetCurEquipItemByPart(p)
	if id and id ~= 0 and ((o and id == o) or (c and c ~= 0 and cls == c)) then
		if o ~= id then WBOT_SetCfg((WBOT_EncFixChaves(i)), tostring(id)) end   -- id novo (relogou)
		return true
	end
	return false
end

-- o item do slot fixo na bolsa (id, ou o mesmo tipo), para equipar
function WBOT_EncFixNaBolsa(i)
	local o, c = WBOT_EncFixSlot(i)
	if o and uiItemUpdate_GetItemInfo and uiItemUpdate_GetItemInfo(o) and not WBOT_EncParte(o, nil) then return o end
	if c and c ~= 0 then
		local n, o2 = WBOT_AcharItem(c)
		if n and o2 then return o2 end
	end
	return nil
end

function WBOT_EncFixDragIn(self, drag)
	local src = uiGetglobal(drag)
	if src == nil or src:Get(EV_UI_SHORTCUT_TYPE_KEY) ~= EV_SHORTCUT_OBJECT_ITEM then return end
	local dono = src:Get(EV_UI_SHORTCUT_OWNER_KEY)
	if dono ~= EV_UI_SHORTCUT_OWNER_ITEM and dono ~= EV_UI_SHORTCUT_OWNER_EQUIP then return end
	local oid = src:Get(EV_UI_SHORTCUT_OBJECTID_KEY)
	local cls = src:Get(EV_UI_SHORTCUT_CLASSID_KEY)
	if oid == nil or oid == 0 then return end
	local i = WBOT_EncFixSlotDe(self)
	local info = cls and uiItemGetItemClassInfoByTableIndex(cls)
	local tipo = info and tonumber(info.Type)
	local quer = (i == 1) and (EV_ITEM_TYPE_MAINTRUMP or 1) or (EV_ITEM_TYPE_SUBTRUMP or 2)
	if tipo and tipo ~= quer then
		uiClientMsg("WBOT: the " .. WBOT_ENC_FIX_NOMES[i] .. " slot takes a " .. ((i == 1) and "weapon" or "assistant talisman") .. ".", true)
		if uiClearDrag then uiClearDrag() end
		return
	end
	WBOT_EncFixGravar(i, oid, cls or 0)
	WBOT_EncDesenha()
	if uiClearDrag then uiClearDrag() end
end

function WBOT_EncFixLimpar(self)
	WBOT_EncFixGravar(WBOT_EncFixSlotDe(self), nil, nil)
	WBOT_EncDesenha()
end

function WBOT_EncFixHint(self)
	local i = WBOT_EncFixSlotDe(self)
	local o, c = WBOT_EncFixSlot(i)
	local txt = nil
	if o and uiItemUpdate_GetItemInfo then
		local _, _, _, _, _, rich = uiItemUpdate_GetItemInfo(o)
		txt = rich
	end
	if txt then self:SetHintRichText(txt) else self:SetHintText(WBOT_ENC_FIX_NOMES[i] .. ": always equipped after enhancing (drag it here)") end
end

-- botao "Use equipped": os 3 slots = o que esta no corpo agora
function WBOT_EncFixAtual()
	for i = 1, WBOT_ENC_FIX_N do
		local p = WBOT_EncFixParte(i)
		local id, cls = nil, nil
		if p then id, cls = uiItemGetCurEquipItemByPart(p) end
		if id and id ~= 0 then WBOT_EncFixGravar(i, id, cls or 0) else WBOT_EncFixGravar(i, nil, nil) end
	end
	WBOT_EncDesenha()
end

-- migracao (1 vez por personagem): slots fixos vazios = o que esta no corpo; as caixas antigas "Equipped weapon /
-- assistants" viram itens no inicio da lista de encantar
function WBOT_EncMigrar()
	if WBOT.enc.migrado then return end
	local nome = WBOT_CfgNome and WBOT_CfgNome()
	if nome == nil or nome == "" or uiItemGetCurEquipItemByPart == nil or EV_EQUIP_PART_MAINTRUMP == nil then return end
	WBOT.enc.migrado = true
	if WBOT_GetCfg("WBotEncV2") == "1" then return end
	local vazio = true
	for i = 1, WBOT_ENC_FIX_N do
		local o, c = WBOT_EncFixSlot(i)
		if o or (c and c ~= 0) then vazio = false end
	end
	local corpo = {}
	for i = 1, WBOT_ENC_FIX_N do
		local id, cls = uiItemGetCurEquipItemByPart(WBOT_EncFixParte(i))
		if id and id ~= 0 then corpo[i] = {id, cls or 0} end
	end
	if vazio then
		for i = 1, WBOT_ENC_FIX_N do if corpo[i] then WBOT_EncFixGravar(i, corpo[i][1], corpo[i][2]) end end
	end
	local novos = {}
	if WBOT_GetCfg("WBotEncArma") ~= "0" and corpo[1] then table.insert(novos, corpo[1]) end
	if WBOT_GetCfg("WBotEncAssist") == "1" then
		if corpo[2] then table.insert(novos, corpo[2]) end
		if corpo[3] then table.insert(novos, corpo[3]) end
	end
	if WBOT_GetCfg("WBotEnc") == "1" and table.getn(novos) > 0 then
		local lista = {}
		for _, n in ipairs(novos) do table.insert(lista, n) end
		for i = 1, WBOT_ENC_SLOTS do
			local o, c = WBOT_EncSlot(i)
			if o or (c and c ~= 0) then
				local rep = false
				for _, n in ipairs(novos) do if (o and o == n[1]) or (c and c ~= 0 and c == n[2]) then rep = true end end
				if not rep then table.insert(lista, {o, c}) end
			end
		end
		for i = 1, WBOT_ENC_SLOTS do
			local ko, kc = WBOT_EncChaves(i)
			local it = lista[i]
			WBOT_SetCfg(ko, it and it[1] and tostring(it[1]) or "")
			WBOT_SetCfg(kc, it and it[2] and tostring(it[2]) or "")
		end
	end
	WBOT_SetCfg("WBotEncV2", "1")
	if WBOT_Log then pcall(WBOT_Log, "ENC settings moved to v2.200 (always-equipped slots + enhance list)") end
end

-- energia >= minimo (WBotEncPct %): vale para todos os gatilhos
function WBOT_EncEnergiaOk()
	local np, maxNp = uiGetMyInfo("Np")
	np, maxNp = tonumber(np), tonumber(maxNp)
	if np == nil or maxNp == nil or maxNp <= 0 then return true end
	return np * 100 >= maxNp * WBOT_EncPct(), np, maxNp
end

-- Stop do encantamento (solta o item preso no jogo)
function WBOT_EncParar(oid, motivo)
	if oid == nil or uiItemUpdate_ItemUpdateStop == nil then return end
	local ok = pcall(uiItemUpdate_ItemUpdateStop, oid)
	if WBOT_Log and motivo then pcall(WBOT_Log, string.format("ENC stop item %s (%s)%s", tostring(oid), motivo, ok and "" or " failed")) end
end

-- seguindo alguem: distancia a ele (nil = nao estou seguindo ninguem; 99999 = outro mapa ou posicao desconhecida)
function WBOT_EncDistSeguido(agora)
	if not (WBOT_FollowLigado and WBOT_FollowLigado()) then return nil end
	local E = WBOT.enc
	if E.segT and agora - E.segT < 0.5 then return E.segD, E.segNome end
	local n = WBOT_FollowAlvoN()
	local m = n and WBOT_FollowMembro(n)
	local d = nil
	if m then
		d = 99999
		local ok, _, posArq = pcall(WBOT_FollowLerLuta, agora, m.nome)
		if ok and posArq then m.c, m.x, m.y = posArq[1], posArq[2], posArq[3] end
		local c, x, y = WBOT_Posicao()
		if c and m.c and m.x and c == m.c then d = math.sqrt((x - m.x) * (x - m.x) + (y - m.y) * (y - m.y)) end
	end
	E.segT, E.segD, E.segNome = agora, d, m and m.nome
	return d, m and m.nome
end

-- longe demais do seguido para comecar a encantar
function WBOT_EncLongeSeguido(agora)
	local d = WBOT_EncDistSeguido(agora)
	return d ~= nil and d > WBOT_ENC_SEGUIDO
end

-- botao "Release items": Stop em tudo que o bot pode ter encantado (lista, slots fixos, corpo e bolsa) e equipa os
-- slots fixos. Para o item que ficou "em uso" (ex.: o Blacksmith nao aceita).
function WBOT_EncSoltar()
	local E = WBOT.enc
	local vistos, n = WBOT_TabId(), 0
	local function parar(id)
		if id and id ~= 0 and not vistos[id] then
			vistos[id] = true
			n = n + 1
			pcall(uiItemUpdate_ItemUpdateStop, id)
		end
	end
	if uiItemUpdate_ItemUpdateStop == nil then
		uiClientMsg("WBOT: this client has no enhance Stop function.", true)
		return
	end
	if E.alvo then parar(E.alvo.oid) end
	for i = 1, WBOT_ENC_SLOTS do parar((WBOT_EncResolver(WBOT_EncSlot(i)))) end
	for i = 1, WBOT_ENC_FIX_N do
		local o = WBOT_EncFixSlot(i)
		parar(o)
		local p = WBOT_EncFixParte(i)
		if p then parar((uiItemGetCurEquipItemByPart(p))) end
	end
	local ok, lst = pcall(WBOT_BolsaItens)
	if ok and lst and uiItemUpdate_CheckUpdateWeaponItem then
		for _, it in ipairs(lst) do
			local ok2, pode = pcall(uiItemUpdate_CheckUpdateWeaponItem, it.oid)
			if ok2 and pode == true then parar(it.oid) end
		end
	end
	E.rodando, E.encantou, E.tentou = false, nil, 0
	E.prox = WBOT_Agora() + 10
	WBOT_EncFimTarefa("released by the button")
	E.equipar = WBOT_Agora()
	if WBOT_Log then pcall(WBOT_Log, "ENC release button: stop sent to " .. n .. " items") end
	uiClientMsg("WBOT: enhance stopped on " .. n .. " items; they are free now.", true)
end

-- v2.138 (pedido do usuario: "mais campos de armas para enhance"): WBOT_ENC_SLOTS campos, em ordem; o 1o e o antigo
-- (WBotEncOid/WBotEncCls), os outros WBotEnc<i>Oid/WBotEnc<i>Cls. Encanta o 1o que nao estiver cheio.
WBOT_ENC_SLOTS = 6
WBOT_ENC_BOTOES = {"btEnc", "btEnc2", "btEnc3", "btEnc4", "btEnc5", "btEnc6"}

function WBOT_EncChaves(i)
	if i == 1 then return "WBotEncOid", "WBotEncCls" end
	return "WBotEnc" .. i .. "Oid", "WBotEnc" .. i .. "Cls"
end

function WBOT_EncSlot(i)
	local ko, kc = WBOT_EncChaves(i)
	return tonumber(WBOT_GetCfg(ko) or ""), tonumber(WBOT_GetCfg(kc) or "")
end

function WBOT_EncSlotDe(self)
	local n = self and self.getName and self:getName() or nil
	for i, b in ipairs(WBOT_ENC_BOTOES) do
		if n == b or (n and string.find(n, "%." .. b .. "$")) then return i end
	end
	return 1
end

-- algum campo com item (ou a opcao "qualquer item da bolsa")
function WBOT_EncTemItem()
	if WBOT_EncListaCheia() then return true end
	return WBOT_GetCfg("WBotEncBag") == "1" or WBOT_EncPadrao()[1] ~= nil
end

function WBOT_EncListaCheia()
	for i = 1, WBOT_ENC_SLOTS do
		local o, c = WBOT_EncSlot(i)
		if o or (c and c ~= 0) then return true end
	end
	return false
end

-- v2.276 (Char35 e o time, energia 3292/3292 e "nothing to enhance"): parte 2 vazia = encanta os itens da parte 1 (arma e
-- depois os assistentes); parte 1 vazia tambem = a arma que esta no corpo
function WBOT_EncPadrao()
	local t = {}
	for i = 1, WBOT_ENC_FIX_N do
		local o, c = WBOT_EncFixSlot(i)
		if o or (c and c ~= 0) then table.insert(t, {o, c}) end
	end
	if t[1] == nil and EV_EQUIP_PART_MAINTRUMP ~= nil and uiItemGetCurEquipItemByPart then
		local ok, o, c = pcall(uiItemGetCurEquipItemByPart, EV_EQUIP_PART_MAINTRUMP)
		if ok and o and o ~= 0 then t[1] = {o, c} end
	end
	return t
end

-- o item (id ou tipo) esta num dos campos? (a bolsa cheia nunca vende nem guarda)
function WBOT_EncEhItem(oid, cid)
	local A = WBOT.enc and WBOT.enc.alvo                -- v2.139: o item fora do corpo para encantar
	if A and oid and A.oid == oid then return true end
	for i = 1, WBOT_ENC_SLOTS do
		local o, c = WBOT_EncSlot(i)
		if (o and oid == o) or (c and c ~= 0 and cid == c) then return true end
	end
	for i = 1, WBOT_ENC_FIX_N do   -- v2.200
		local o, c = WBOT_EncFixSlot(i)
		if (o and oid == o) or (c and c ~= 0 and cid == c) then return true end
	end
	return false
end

function WBOT_EncDesenha()
	local function icone(bt, cls)
		local icon = 0
		if cls and cls > 0 then
			local info = uiItemGetItemClassInfoByTableIndex(cls)
			if info and info.Icon then icon = SAPI.GetImage(info.Icon) end
		end
		bt:SetNormalImage(icon)
	end
	for i, nome in ipairs(WBOT_ENC_BOTOES) do
		local bt = WBOT_Filho(nome)
		if bt then
			local _, c = WBOT_EncSlot(i)
			icone(bt, c)
		end
	end
	for i, nome in ipairs(WBOT_ENC_FIX_BOTOES) do   -- v2.200
		local bt = WBOT_Filho(nome)
		if bt then
			local _, c = WBOT_EncFixSlot(i)
			icone(bt, c)
		end
	end
	local cb = WBOT_Filho("cbEncBag")
	if cb then cb:SetChecked(WBOT_GetCfg("WBotEncBag") == "1") end
	-- v2.139
	for _, par in ipairs({{"cbEncAway", WBOT_EncAway()}, {"cbEncMorte", WBOT_GetCfg("WBotEncMorte") == "1"}, {"cbEncQuest", WBOT_GetCfg("WBotEncQuest") == "1"},
			{"cbEnc", WBOT_EncLigado()}, {"cbEncCheia", WBOT_GetCfg("WBotEncCheia") == "1"}}) do
		local c = WBOT_Filho(par[1])
		if c then c:SetChecked(par[2] == true) end
	end
	WBOT_EncStatus()
end

-- v2.139: linha de status da aba (energia e o proximo item)
function WBOT_EncStatus()
	local lb = WBOT_Filho("lbEncSt")
	if lb == nil then return end
	local np, maxNp = uiGetMyInfo("Np")
	local t = "Energy " .. tostring(np or "?") .. "/" .. tostring(maxNp or "?") .. " (min " .. WBOT_EncPct() .. "%)"
	local E = WBOT.enc
	if not WBOT_EncLigado() then
		t = t .. "  -  off"
	elseif E.rodando then
		t = t .. "  -  enhancing now"
	elseif not WBOT_EncEnergiaOk() then
		t = t .. "  -  waiting for energy"
	else
		local ok, id, cls = pcall(WBOT_EncEscolher, WBOT_Agora(), true)
		if ok and id then
			local nome, n, m = WBOT_EncInfo(id)
			if nome == nil and cls and cls ~= 0 then   -- v2.200: item no corpo (a funcao so le a bolsa): nome pelo tipo
				local info = uiItemGetItemClassInfoByTableIndex(cls)
				nome = info and info.Name
			end
			local est, lv, mx = WBOT_EncEstado(id)       -- v3.10: nivel / maximo agora
			t = t .. "  -  next: " .. tostring(nome or id) .. (est and (" Lv " .. lv .. "/" .. mx) or ((n and m) and (" (" .. n .. "/" .. m .. ")") or ""))
		else
			t = t .. "  -  " .. (cls and "all at the maximum for your level" or "nothing to enhance")
		end
	end
	lb:SetText(t)
	local lb2 = WBOT_Filho("lbEncSt2")   -- v2.200: segue alguem = so a ate 10 dele
	if lb2 then
		local d, quem = WBOT_EncDistSeguido(WBOT_Agora())
		if d and quem then
			lb2:SetText(string.format("Following %s: enhances only within %d of him (now %s).", quem, WBOT_ENC_SEGUIDO,
				d >= 99999 and "far" or tostring(math.floor(d))))
		else
			lb2:SetText("Hunting: finishes the fight, stops, enhances, goes on.")
		end
	end
end

function WBOT_EncBagClique(self)
	WBOT_SetCfg("WBotEncBag", (self:getChecked() == true) and "1" or "0")
	WBOT.enc.semItemSig, WBOT.enc.prox = nil, 0
end

function WBOT_EncDragIn(self, drag)
	local src = uiGetglobal(drag)
	if src == nil or src:Get(EV_UI_SHORTCUT_TYPE_KEY) ~= EV_SHORTCUT_OBJECT_ITEM then return end
	local dono = src:Get(EV_UI_SHORTCUT_OWNER_KEY)
	if dono ~= EV_UI_SHORTCUT_OWNER_ITEM and dono ~= EV_UI_SHORTCUT_OWNER_EQUIP then return end
	local oid = src:Get(EV_UI_SHORTCUT_OBJECTID_KEY)
	local cls = src:Get(EV_UI_SHORTCUT_CLASSID_KEY)
	if oid == nil or oid == 0 then return end
	if dono == EV_UI_SHORTCUT_OWNER_ITEM and uiItemUpdate_CheckUpdateWeaponItem and uiItemUpdate_CheckUpdateWeaponItem(oid) == false then
		uiClientMsg("WBOT: this item cannot be enhanced.", true)
		if uiClearDrag then uiClearDrag() end
		return
	end
	local ko, kc = WBOT_EncChaves(WBOT_EncSlotDe(self))
	WBOT_SetCfg(ko, tostring(oid))
	WBOT_SetCfg(kc, tostring(cls or 0))
	WBOT.enc.semItemSig, WBOT.enc.prox, WBOT.enc.cheios = nil, 0, WBOT_TabId()
	WBOT_EncDesenha()
	if uiClearDrag then uiClearDrag() end
end

function WBOT_EncLimpar(self)
	local ko, kc = WBOT_EncChaves(WBOT_EncSlotDe(self))
	WBOT_SetCfg(ko, "")
	WBOT_SetCfg(kc, "")
	WBOT_EncDesenha()
end

function WBOT_EncHint(self)
	local oid = WBOT_EncSlot(WBOT_EncSlotDe(self))
	local txt = nil
	if oid and uiItemUpdate_GetItemInfo then
		local _, _, _, _, _, rich = uiItemUpdate_GetItemInfo(oid)
		txt = rich
	end
	if txt then self:SetHintRichText(txt) else self:SetHintRichText(0) end
end

-- parte do equipamento onde o item esta (arma / assistente 1 / assistente 2), ou nil
function WBOT_EncParte(oid, cls)
	local partes = {EV_EQUIP_PART_MAINTRUMP, EV_EQUIP_PART_SUBTRUMP1, EV_EQUIP_PART_SUBTRUMP2}
	for _, p in ipairs(partes) do
		if p ~= nil then
			local id, classe = uiItemGetCurEquipItemByPart(p)
			if id and id ~= 0 and (id == oid or (oid == nil and cls and classe == cls)) then return p, id end
		end
	end
	return nil
end

function WBOT_EncAviso(txt)
	if WBOT.enc.aviso ~= txt then
		WBOT.enc.aviso = txt
		uiClientMsg("WBOT: " .. txt, true)
	end
	WBOT_Estado(txt)
end

-- v2.138 (logs Char12/Char28: "ENC item ... not found" e 30 min sem encantar, energia perdida): o id do objeto muda
-- quando o personagem reloga; antes so a arma com o id antigo era achada no corpo. Agora: id; senao o mesmo tipo
-- equipado (arma / assistente 1 / 2); senao o mesmo tipo na bolsa. Devolve id, parte (equipado) ou nil.
function WBOT_EncResolver(oid, cls)
	local parte, id = WBOT_EncParte(oid, nil)
	if oid and parte then return id, parte end
	if cls and cls ~= 0 then
		parte, id = WBOT_EncParte(nil, cls)
		if parte then return id, parte end
	end
	if oid and uiItemUpdate_GetItemInfo and uiItemUpdate_GetItemInfo(oid) then return oid, nil end
	if cls and cls ~= 0 then
		local n, o2 = WBOT_AcharItem(cls)
		if n and o2 then return o2, nil end
	end
	return nil
end

function WBOT_EncInfo(oid)
	if uiItemUpdate_GetItemInfo == nil or oid == nil then return nil end
	local nome, _, _, n, m = uiItemUpdate_GetItemInfo(oid)
	return nome, n, m
end

function WBOT_EncCheio(oid)
	local nome, n, m = WBOT_EncInfo(oid)
	return nome ~= nil and n ~= nil and m ~= nil and m > 0 and n >= m
end

-- ===== v3.10 (usuario: "esta encantando armas aleatorias da bolsa; deve fazer isso, mas so depois de encantar no nivel
-- maximo o item que esta encantando, do level atual do personagem") =====
-- Nivel da arma = Level do item: vai ate o MaxUpdateLevel dela e nunca passa do level do personagem (logs de 30/12: nivel
-- 22, arma 20/20 ou 12/30). O talisma assistente sobe de 2 em 2 (UpdateLevel ate o MaxUpdateLevel). Item no maximo dele nao
-- responde ao uiItemUpdate_GetItemInfo: era o "item not found", e o bot passava para a bolsa.
function WBOT_ItemInfoDe(oid)
	for _, f in ipairs({uiItemGetBagItemInfoByObjectId or false, uiItemGetEquipedItemInfoByObjectId or false}) do
		if f and oid then
			local ok, v = pcall(f, oid)
			if ok and type(v) == "table" and tonumber(v.MaxUpdateLevel) then return v end
		end
	end
	return nil
end

-- "max" = no maximo do item; "cap" = no maximo para o level do personagem; "falta"; nil = nao sei. Mais: nivel, maximo agora
function WBOT_EncEstado(oid)
	local v = WBOT_ItemInfoDe(oid)
	local nv = WBOT_MeuNivel()
	local lv, mx, tp = v and tonumber(v.Level), v and tonumber(v.MaxUpdateLevel), v and tonumber(v.Type)
	if lv == nil or mx == nil or mx <= 0 or nv <= 0 then return nil end
	if tp == 1 then
		if lv >= mx then return "max", lv, mx end
		if lv >= nv then return "cap", lv, nv end
		return "falta", lv, math.min(mx, nv)
	elseif tp == 2 then
		if (tonumber(v.UpdateLevel) or 0) >= mx then return "max", lv, lv end
		if lv + 2 > nv then return "cap", lv, lv end
		return "falta", lv, nv
	end
	return nil
end

-- tipo da arma (Bow, Crossbow, Shovel, Staff...): a ultima palavra do nome. Outro tipo = outras magias
function WBOT_ArmaFamilia(cid)
	local nome
	if WBOT_GEAR and WBOT_GEAR.I and WBOT_GEAR.I[cid] then nome = WBOT_GEAR.I[cid][6] end
	if nome == nil and cid and cid ~= 0 then
		local ok, info = pcall(uiItemGetItemClassInfoByTableIndex, cid)
		if ok and type(info) == "table" then nome = info.Name end
	end
	local _, _, f = string.find(tostring(nome or ""), "(%S+)%s*$")
	return f and string.lower(f) or ""
end

-- item da bolsa para encantar: o que ja estava sendo encantado; senao arma do mesmo tipo da que uso, maior level, cor.
-- Item marcado para vender no Auto sell fica fora (encantado, ele nao poderia mais ser vendido)
function WBOT_EncDaBolsa(agora, vistos, soOlhar)
	local E = WBOT.enc
	local salvo = tonumber(WBOT_GetCfg("WBotEncBagOid") or "")
	local minha = ""
	if EV_EQUIP_PART_MAINTRUMP and uiItemGetCurEquipItemByPart then
		local ok, id, cls = pcall(uiItemGetCurEquipItemByPart, EV_EQUIP_PART_MAINTRUMP)
		if ok and id and id ~= 0 then minha = WBOT_ArmaFamilia(cls) end
	end
	local marcados = WBOT_VendeMarcados()
	local best, bv, cheio
	for _, it in ipairs((WBOT_BolsaItens())) do
		if not vistos[it.oid] and agora >= (E.cheios[it.oid] or 0) then
			local ok, pode = pcall(uiItemUpdate_CheckUpdateWeaponItem, it.oid)
			local est = WBOT_EncEstado(it.oid)
			if ok and pode == true and est ~= "max" and est ~= "cap" and WBOT_EncInfo(it.oid) and not WBOT_EncCheio(it.oid)
					and not WBOT_VendeItem(it, marcados) then
				local v = WBOT_ItemInfoDe(it.oid) or {}
				local val = (it.oid == salvo) and 1000000000 or 0
				if minha ~= "" and WBOT_ArmaFamilia(it.cid) == minha then val = val + 1000000 end
				val = val + (tonumber(v.EquipNeedLevel) or 0) * 1000 + (tonumber(v.Color) or 0) * 100 + (tonumber(v.Level) or 0) / 100
				if best == nil or val > bv then best, bv = it, val end
			end
		end
	end
	if best and not soOlhar and best.oid ~= salvo then WBOT_SetCfg("WBotEncBagOid", tostring(best.oid)) end
	return best
end

-- qual item encantar agora: (1) os campos em ordem (ou a parte 1), o primeiro que ainda nao chegou ao nivel maximo;
-- (2) a bolsa (se ligada), so com todos eles no maximo: item meu parado por pouco tempo (bolsa cheia, o jogo cortou...)
-- nao libera a bolsa; (3) sobra de energia na barra dos meus que esperam o personagem subir de level.
-- Devolve id, tipo, parte, campo (-1 = equipado, 0 = bolsa); sem nenhum: nil, achou (algum item existe), esperando (id)
function WBOT_EncEscolher(agora, soOlhar)
	local E = WBOT.enc
	E.cheios = E.cheios or WBOT_TabId()
	E.capNv = E.capNv or WBOT_TabId()
	E.faltaLog = E.faltaLog or {}
	local achou, espera = false, nil
	local vistos, caps = WBOT_TabId(), {}
	local nivel = WBOT_MeuNivel()
	local function serve(id, c, parte, slot)
		if vistos[id] then return false end
		vistos[id] = true
		local est = WBOT_EncEstado(id)
		if est == "max" then return false end
		local livre = agora >= (E.cheios[id] or 0) and not WBOT_EncCheio(id)
		if est == "cap" then
			if livre and E.capNv[id] ~= nivel then table.insert(caps, {id, c, parte, slot}) end
			return false
		end
		if est == "falta" and not livre then espera = espera or id end
		return livre
	end
	for i = 1, WBOT_ENC_SLOTS do
		local o, c = WBOT_EncSlot(i)
		if o or (c and c ~= 0) then
			local id, parte = WBOT_EncResolver(o, c)
			if id then
				achou = true
				E.faltaLog[i] = nil
				if id ~= o and not soOlhar then
					local ko = WBOT_EncChaves(i)
					WBOT_SetCfg(ko, tostring(id))
				end
				if serve(id, c, parte, i) then return id, c, parte, i end
			elseif not E.faltaLog[i] and not soOlhar then
				E.faltaLog[i] = true
				if WBOT_Log then pcall(WBOT_Log, string.format("ENC box %d: item %s (type %s) not found, skipping it", i, tostring(o), tostring(c))) end
			end
		end
	end
	if not WBOT_EncListaCheia() then                     -- v2.276
		for _, p in ipairs(WBOT_EncPadrao()) do
			local id, parte = WBOT_EncResolver(p[1], p[2])
			if id then
				achou = true
				if serve(id, p[2], parte, -1) then return id, p[2], parte, -1 end
			end
		end
	end
	if WBOT_GetCfg("WBotEncBag") == "1" and uiItemUpdate_CheckUpdateWeaponItem then
		achou = true
		local it = espera == nil and WBOT_EncDaBolsa(agora, vistos, soOlhar)
		if it then return it.oid, it.cid, nil, 0 end
	end
	if espera == nil and caps[1] then return caps[1][1], caps[1][2], caps[1][3], caps[1][4] end
	return nil, achou, espera
end

function WBOT_EncSig()
	local t = {}
	for i = 1, WBOT_ENC_SLOTS do
		local o, c = WBOT_EncSlot(i)
		table.insert(t, tostring(o) .. ":" .. tostring(c))
	end
	for _, p in ipairs(WBOT_EncPadrao()) do table.insert(t, tostring(p[2])) end   -- v2.276
	return table.concat(t, ",") .. (WBOT_GetCfg("WBotEncBag") == "1" and "b" or "")
end

-- chamado a cada quadro (mesmo com o bot parado); confere 1 vez por segundo
function WBOT_EncTick()
	local agora = WBOT_Agora()
	local E = WBOT.enc
	if agora < (E.prox1 or 0) then return end
	E.prox1 = agora + 1
	pcall(WBOT_EncMigrar)   -- v2.200
	local mx, my = uiGetMousePosition()
	local c, x, y = WBOT_Posicao()
	local hp, hpMax = uiGetMyInfo("Hp")
	-- v2.139 (logs Char11/Char12/Char9: tirava a arma e 1 s depois devolvia, 30+ vezes, sem encantar): no encantar pedido
	-- pelo bot (E.forcar = a tarefa, que agora vai ate a arma voltar) so conta apanhar; andar e o mouse nao cancelam
	-- (o tick segura o bot parado). No "away 5 min" vale a regra antiga (mouse, posicao ou HP).
	-- v2.177 (log do Char6 em 09/12: a cada 5 min tirava a arma e 1 s depois devolvia, sem encantar): tirar a arma
	-- baixa a vida maxima e a vida, e isso contava como apanhar. Vida maxima menor ou logo depois de tirar = nao conta.
	local apanhou = hp and E.hp and hp < E.hp and not (hpMax and E.hpMax and hpMax < E.hpMax)
		and not (E.tirouAte and agora < E.tirouAte - 7)
	local mexeu
	if E.forcar then
		mexeu = apanhou
	else
		mexeu = (mx ~= E.mx or my ~= E.my) or (x ~= nil and E.x ~= nil and (math.abs(x - E.x) + math.abs(y - E.y) > 1)) or apanhou
	end
	E.mx, E.my, E.x, E.y, E.hp, E.hpMax = mx, my, x, y, hp, hpMax
	if WBOT.pagina == "enc" and math.mod(math.floor(agora), 2) == 0 then pcall(WBOT_EncStatus) end
	-- v1.81: desiste de esperar o personagem parar depois de WBOT_ENC_SEGURA s
	-- v2.138: lutando (alvo vivo em batalha) o prazo do pedido nao corre: encanta quando a luta acabar
	if E.forcar and WBOT.ligado and not E.pronto and WBOT_EncLutando(agora) then E.forcarIni, E.forcarDesde = agora, agora end
	if E.forcar and not E.pronto and E.forcarIni and agora - E.forcarIni > WBOT_ENC_SEGURA then WBOT_EncFimTarefa("could not stop in time") end
	-- v2.139: a tarefa (ja parado, tirando / encantando / devolvendo) tem prazo
	if E.rodando then E.pronto = E.pronto and math.max(E.pronto, agora - 1) end   -- v2.183: o jogo ainda encanta
	if E.forcar and E.pronto and agora - E.pronto > WBOT_ENC_TAREFA_MAX then
		WBOT_EncFimTarefa("took too long")
		pcall(WBOT_EncReequipar)
	end
	-- v1.81 / v2.139: "Energy at least N %"
	if WBOT_EncLigado() and WBOT_GetCfg("WBotEncCheia") == "1" and not E.forcar and not E.rodando and agora >= (E.proxCheia or 0) then
		E.proxCheia = agora + 5
		local pct = WBOT_EncPct()
		local okE, np = WBOT_EncEnergiaOk()
		if okE and np then
			E.proxCheia = agora + WBOT_ENC_CHEIA_DENOVO   -- v2.138: 120 -> 15 s (cada minuto cheio e energia perdida)
			WBOT_EncForcar(pct >= 100 and "energy full" or ("energy " .. pct .. "%"))
		end
	end
	-- v1.43: reequipa depois do encantamento (caixa "Equip it again after")
	if E.equipar and agora >= E.equipar and not E.rodando then
		E.equipar = nil
		WBOT_EncReequipar()
	end
	-- v2.200: o encantamento gasta a energia (logs de 13/12: 17063 -> 96 em 182 s) e o jogo manda o fim quando ela
	-- acaba. Sem o evento: energia parada por WBOT_ENC_PARADA s (depois de WBOT_ENC_TESTA s) = acabou. Antes (v2.183)
	-- o bot tentava equipar a arma no meio do encantamento, o que podia corta-lo.
	if E.rodando then
		local np = tonumber((uiGetMyInfo("Np")))
		if np then
			if E.npVisto == nil or np < E.npVisto then E.npVisto, E.npT = np, agora end
			if agora - (E.rodandoDesde or agora) > WBOT_ENC_TESTA and agora - (E.npT or agora) > WBOT_ENC_PARADA then
				if WBOT_Log then pcall(WBOT_Log, "ENC energy stopped at " .. np .. ": enhancing finished") end
				E.encantou = true
				WBOT_EncEvento("CEV_ITEM_UPTATE_WEAPON_END")
			end
		end
	end
	-- v2.200: seguindo alguem e ele se afastou durante o encantamento = Stop, equipa e segue
	if E.rodando or (E.forcar and E.pronto) then
		local d, quem = WBOT_EncDistSeguido(agora)
		if d and d > WBOT_ENC_SEGUIDO_SAI then
			if WBOT_Log then pcall(WBOT_Log, string.format("ENC %s moved away (%s): stopping and following", tostring(quem),
				d >= 99999 and "other map" or tostring(math.floor(d)))) end
			if E.alvo then WBOT_EncParar(E.alvo.oid, "followed moved away") end
			E.rodando, E.encantou, E.tentou = false, nil, 0
			E.prox = agora + 5
			WBOT_EncFimTarefa("followed moved away")
			E.equipar = agora
			WBOT_EncAviso("Enhance: " .. tostring(quem) .. " moved away, following")
			return
		end
	end
	-- v1.186: encantamento que comecou e nao terminou (interrompido): depois de WBOT_ENC_MAX s solta o bot e reequipa
	if E.rodando and agora - (E.rodandoDesde or agora) > WBOT_ENC_MAX then
		E.rodando, E.encantou = false, nil
		E.prox = agora + 60
		if E.alvo then WBOT_EncParar(E.alvo.oid, "no end signal") end   -- v2.200
		WBOT_EncAviso("Enhance: no end signal, going on")
		if WBOT_Log then pcall(WBOT_Log, "ENC timeout: re-equipping") end
		WBOT_EncFimTarefa(nil)
		pcall(WBOT_EncReequipar)
	end
	-- v2.139: a arma tirada voltou ao corpo depois de encantar = fim da tarefa
	if E.forcar and E.pronto and E.reequipou and not E.rodando and not E.equipar then
		if WBOT_EncCorpoOk() then   -- v2.200: os slots fixos (ou o item tirado) estao no corpo
			E.parte, E.alvo, E.reequipou = nil, nil, nil
			WBOT_EncFimTarefa(nil)
			return
		end
	end
	if mexeu then
		E.idle, E.forcarDesde = agora, agora
		-- v1.186: mexeu com a arma fora e sem encantamento rodando: devolve a arma
		-- v2.139: na tarefa, so apanhando; a tarefa recomeca depois da luta (sem contar falha)
		if E.parte and not E.rodando then
			E.encantou, E.tentou, E.tirarN = nil, 0, 0
			pcall(WBOT_EncReequipar)
		end
		if E.forcar then
			E.pronto, E.reequipou = nil, nil
			E.forcarIni = agora
		end
		return
	end
	if not WBOT_EncLigado() or uiUserIsDead() == true then
		E.idle = agora
		if E.forcar then WBOT_EncFimTarefa(nil) end
		return
	end
	if E.forcar then
		if not E.pronto then
			-- v2.200: seguindo alguem, so comeca a ate WBOT_ENC_SEGUIDO dele (o Follow anda ate la; o prazo nao corre)
			if WBOT_EncLongeSeguido(agora) then
				E.forcarIni, E.forcarDesde = agora, agora
				return
			end
			if agora - (E.forcarDesde or agora) < WBOT_ENC_PARADO then return end   -- v2.138: 5 -> 2 s
			if WBOT.ligado and WBOT_EncLutando(agora) then return end
			-- v2.183 (log do Char33: comecou no meio de "Taking next quest: The Test of Green Scarp" e a quest ficou de
			-- fora): pegando/entregando quest, espera terminar
			if WBOT.ligado and WBOT_QuestOcupado and WBOT_QuestOcupado(agora) then return end
			E.pronto = agora
			if WBOT_Log then pcall(WBOT_Log, "ENC start (" .. tostring(E.motivo) .. ")") end
		end
	else
		if not WBOT_EncAway() then return end
		if agora - E.idle < WBOT_ENC_AUSENTE then return end
		if WBOT_EncLongeSeguido(agora) then return end   -- v2.200
	end
	if E.rodando or agora < E.prox then return end
	-- v2.200: energia abaixo do minimo = nada (vale para todos os gatilhos; antes o "away 5 min" tirava a arma com 96
	-- de energia, encantava 1 s e devolvia, a cada 30 min)
	if not E.parte and not E.encantou and not E.equipar and not WBOT_EncEnergiaOk() then
		E.idle = agora
		E.prox = agora + 30
		if E.forcar then WBOT_EncFimTarefa("energy below the minimum") end
		return
	end
	if not WBOT_EncTemItem() then
		if E.forcar then WBOT_EncFimTarefa(nil) end
		return
	end
	-- v2.138: o item da vez (fica o mesmo enquanto esta fora do corpo / encantando / voltando)
	local A = E.alvo
	-- o item tirado ja voltou ao corpo (reequipado): a vez dele acabou
	if A and E.parte and not E.encantou and not E.equipar then
		if E.reequipou and WBOT_EncCorpoOk() then E.parte, E.alvo, A, E.reequipou = nil, nil, nil, nil end
	end
	if A == nil or not (E.parte or E.encantou or E.equipar) then
		if E.semItemSig == WBOT_EncSig() and agora < (E.semItemAte or 0) then
			if E.forcar then WBOT_EncFimTarefa(nil) end
			return
		end   -- v2.93
		local id, cls0, espera, slot = WBOT_EncEscolher(agora)
		if id == nil then
			E.prox = agora + 60
			if cls0 then
				WBOT_EncAviso(espera and "Enhance: your item can not be enhanced now, trying again later"
					or "Enhance: all items are at the maximum for your level")
				E.pausaAte = agora + WBOT_ENC_PAUSA   -- v2.186: sem isso a energia cheia pedia de novo a cada 15 s
			else
				if WBOT_Log then pcall(WBOT_Log, "ENC no item to enhance (equipped, boxes or bag)") end
				E.semItemSig, E.semItemAte = WBOT_EncSig(), agora + 1800
				WBOT_EncAviso("Enhance: nothing to enhance, check the Enhance tab")
			end
			WBOT_EncFimTarefa(nil)
			return
		end
		A = {oid = id, cls = cls0, slot = slot}
		E.alvo = A
		E.tirarN, E.tentou = 0, 0
		if WBOT_Log then pcall(WBOT_Log, string.format("ENC item %d (type %s, %s)", id, tostring(cls0),
			slot == -1 and "equipped" or (slot == 0 and "bag" or ("box " .. slot)))) end
	end
	do
		local id = WBOT_EncResolver(A.oid, A.cls)
		if id and id ~= A.oid then
			if WBOT_Log then pcall(WBOT_Log, string.format("ENC item %d now has id %d", A.oid, id)) end
			A.oid = id
			if A.slot and A.slot > 0 then WBOT_SetCfg((WBOT_EncChaves(A.slot)), tostring(id)) end
		end
	end
	local oid, cls = A.oid, A.cls
	-- v1.186: o jogo so encanta a pe: desce da montaria antes (tecla do "Mount / key")
	-- v2.142 (usuario: "seguindo e montado, ele desce mas nao encanta; em movimento nao pode nem tentar descer"):
	-- so aperta a tecla depois de WBOT_ENC_PARADO_DESCER s na mesma posicao
	if WBOT_Montado() then
		local pc, px, py = WBOT_Posicao()
		local P = E.paradoDesc
		if px == nil or P == nil or P.c ~= pc or math.abs(P.x - px) + math.abs(P.y - py) > 0.3 then
			E.paradoDesc = {c = pc, x = px or 0, y = py or 0, t = agora}
			E.prox = agora + 0.25
			if P ~= nil and WBOT_Log and agora >= (E.paradoLog or 0) then
				E.paradoLog = agora + 5
				pcall(WBOT_Log, "ENC moving: waiting to stop before dismounting")
			end
			WBOT_EncAviso("Enhance: waiting to stop before dismounting")
			return
		end
		if agora - P.t < WBOT_ENC_PARADO_DESCER then
			E.prox = agora + 0.25
			WBOT_EncAviso("Enhance: waiting to stop before dismounting")
			return
		end
		WBOT.followMontadoAte = nil
		WBOT.desmontarN = 0
		if not WBOT_Desmontar(agora) then
			E.prox = agora + 30
			WBOT_EncAviso("Enhance: dismount first (set the Mount / key)")
			WBOT_EncFimTarefa(nil)
		else
			E.prox = agora + 2
			WBOT_EncAviso("Enhance: dismounting")
		end
		return
	end
	-- v1.186: o pedido de encantar ja foi mandado WBOT_ENC_TENTATIVAS vezes sem o evento de inicio: desiste por 5 min e
	-- devolve a arma (antes tentava a cada 30 s para sempre, com a arma fora)
	if E.encantou and (E.tentou or 0) >= WBOT_ENC_TENTATIVAS then
		E.encantou, E.tentou = nil, 0
		E.prox = agora + 300
		E.cheios = E.cheios or WBOT_TabId()
		E.cheios[oid] = agora + WBOT_ENC_CURTO_FORA   -- v2.186: o mesmo item a cada 5 min = loop; tenta o proximo
		WBOT_EncAviso("Enhance: the game did not start it, trying again later")
		if WBOT_Log then pcall(WBOT_Log, "ENC start failed: re-equipping") end
		pcall(WBOT_EncReequipar)
		WBOT_EncFimTarefa(nil)
		return
	end
	-- equipado: desequipa primeiro (o jogo so encanta da bolsa)
	local parte = WBOT_EncParte(oid, nil)
	-- v2.109 / v2.139: so conta como falha o pedido em que o item ficou no corpo com o personagem parado (antes o bot
	-- devolvia a arma ao andar e isso contava); antes do aviso, confere se ha espaco na bolsa
	if parte then
		if E.tirarOid ~= oid then E.tirarOid, E.tirarN = oid, 0 end
		E.tirarN = (E.tirarN or 0) + 1
		if E.tirarN > WBOT_ENC_TIRAR_VEZES then
			E.tirarN = 0
			E.parte, E.tirouAte = nil, nil
			E.prox = agora + 2
			E.cheios = E.cheios or WBOT_TabId()
			E.cheios[oid] = agora + WBOT_ENC_TIRAR_DEPOIS   -- v2.138: tenta o proximo campo
			E.alvo = nil
			local okc, cheia = pcall(WBOT_BolsaCheia)
			local porque = (okc and cheia) and "bag full: no room to unequip" or "the game did not unequip it"
			if WBOT_Log then pcall(WBOT_Log, string.format("ENC could not unequip item %d after %d tries (%s): waiting %d s",
				oid, WBOT_ENC_TIRAR_VEZES, porque, WBOT_ENC_TIRAR_DEPOIS)) end
			WBOT_EncAviso("Enhance: could not unequip the item (" .. porque .. ")")
			WBOT_EncFimTarefa(nil)
			return
		end
		uiItemUnequip(parte, -1, -1, -1)
		E.parte = parte                     -- v1.43: para reequipar no mesmo lugar
		E.reequipou = nil
		E.tirouAte = agora + 10             -- v1.186: o tick nao devolve a arma enquanto o encantamento vai comecar
		E.prox = agora + 2
		WBOT_EncAviso("Enhance: unequipping")
		return
	end
	E.tirarN = 0
	local nome, _, _, nimbus, maxNimbus = nil, nil, nil, nil, nil
	if uiItemUpdate_GetItemInfo then nome, _, _, nimbus, maxNimbus = uiItemUpdate_GetItemInfo(oid) end
	-- v3.10: no level do personagem a barra enche ate faltar 1: volta a ele so quando o personagem subir
	if nome and nimbus and maxNimbus and nimbus >= maxNimbus - 1 and WBOT_EncEstado(oid) == "cap" then
		E.capNv = E.capNv or WBOT_TabId()
		E.capNv[oid] = WBOT_MeuNivel()
		nimbus = maxNimbus
	end
	-- v2.98: depois de tirar do corpo o item pode voltar a bolsa com outro id; espera ate 3 conferencias
	if nome == nil and (E.procura or 0) < 2 then
		E.procura = (E.procura or 0) + 1
		E.prox = agora + 2
		return
	end
	E.procura = 0
	if nome == nil then
		if WBOT_Log then pcall(WBOT_Log, string.format("ENC item %s (type %s) not found", tostring(oid), tostring(cls))) end
		E.alvo, E.prox = nil, agora + 2   -- v2.138: escolhe de novo (outro campo)
		E.cheios = E.cheios or WBOT_TabId()
		E.cheios[oid] = agora + 300
		if E.parte then E.equipar = agora end
		return
	end
	if nimbus and maxNimbus and nimbus >= maxNimbus then
		E.cheios = E.cheios or WBOT_TabId()
		if not (E.capNv and E.capNv[oid] == WBOT_MeuNivel()) then   -- v3.10: esperando o personagem subir: nao precisa de prazo
			E.cheios[oid] = agora + 600   -- v2.138: cheio = o proximo campo (ou a bolsa)
		end
		E.prox = agora + 2
		if E.parte then E.equipar = agora else E.alvo = nil end
		if WBOT_Log then pcall(WBOT_Log, "ENC " .. nome .. " is full: next item") end
		return
	end
	if not WBOT_EncEnergiaOk() then   -- v2.200: minimo (antes so energia 0)
		E.prox = agora + 60
		if E.parte then E.equipar = agora else E.alvo = nil end
		if not E.parte then WBOT_EncFimTarefa(nil) end
		return
	end
	if uiGetConfigureEntry and uiGetConfigureEntry("game", "TrumpNimbusLock") == "true" and uiItemUpdate_GetItemBindType then
		local b = uiItemUpdate_GetItemBindType(oid)
		if b ~= EV_ITEM_BINDTYPE_BINDED then
			E.cheios = E.cheios or WBOT_TabId()
			E.cheios[oid] = agora + 300   -- v2.138: passa ao proximo item
			E.prox = agora + 2
			if E.parte then E.equipar = agora else E.alvo = nil end
			WBOT_EncAviso("Enhance: " .. nome .. " not bound yet, enhance it once by hand")
			return
		end
	end
	uiItemUpdate_ItemUpdateStart(oid)
	E.encantou = true
	E.tentou = (E.tentou or 0) + 1       -- v1.186
	E.prox = agora + 30                  -- sem o evento de inicio em 30 s, tenta de novo
	WBOT_EncAviso("Enhance: enhancing " .. nome)
end

-- v2.186 (logs de 11/12, Char6/Char3/Char21/Char11: o jogo mandava o inicio e o fim do encantamento em ~1 s, a
-- energia ficava cheia e o bot tirava e devolvia o item a cada 10 s, sem fim): fim em menos de WBOT_ENC_CURTO s sem o
-- nimbus subir = o jogo nao encanta esse item agora: fora por WBOT_ENC_CURTO_FORA s e o proximo item.
WBOT_ENC_CURTO = 10
WBOT_ENC_CURTO_FORA = 1800
WBOT_ENC_PAUSA = 300
function WBOT_EncNimbus(oid)
	if oid == nil or uiItemUpdate_GetItemInfo == nil then return nil end
	local _, _, lev, n, m = uiItemUpdate_GetItemInfo(oid)
	return n, m, lev
end
function WBOT_EncCurto(dur)
	local E, agora = WBOT.enc, WBOT_Agora()
	local A = E.alvo
	local np, npMax = uiGetMyInfo("Np")
	local n, m, lev = WBOT_EncNimbus(A and A.oid)
	if WBOT_Log then pcall(WBOT_Log, string.format("ENC ended after %s s: energy %s -> %s/%s, item nimbus %s -> %s/%s (lv %s)",
		dur and string.format("%.1f", dur) or "?", tostring(E.iniNp), tostring(np), tostring(npMax),
		tostring(E.iniNimbus), tostring(n), tostring(m), tostring(lev))) end
	if A == nil or dur == nil or dur >= WBOT_ENC_CURTO then return end
	if n and E.iniNimbus and n > E.iniNimbus then return end   -- encantou (rapido): segue normal
	E.cheios = E.cheios or WBOT_TabId()
	E.cheios[A.oid] = agora + WBOT_ENC_CURTO_FORA
	E.proxCheia = agora + 5
	local nome = (uiItemUpdate_GetItemInfo and uiItemUpdate_GetItemInfo(A.oid)) or tostring(A.oid)
	WBOT_EncAviso("Enhance: the game stopped " .. tostring(nome) .. " right away, skipping it for 30 min")
	if WBOT_Log then pcall(WBOT_Log, "ENC " .. tostring(nome) .. " stopped right away: skipped for " .. WBOT_ENC_CURTO_FORA .. " s") end
end

-- v2.139: fim da tarefa de encantar (o bot volta ao que fazia)
function WBOT_EncFimTarefa(motivo)
	local E = WBOT.enc
	if E.forcar and motivo and WBOT_Log then pcall(WBOT_Log, "ENC task ended: " .. motivo) end
	E.forcar, E.forcarIni, E.pronto = nil, nil, nil
end

-- eventos do encantamento (registrados no widget do tick)
function WBOT_EncEvento(event)
	local E = WBOT.enc
	if event == "CEV_ITEM_UPTATE_WEAPON_BEGIN" then
		E.rodando, E.rodandoDesde, E.tentou = true, WBOT_Agora(), 0   -- v1.186
		E.npVisto, E.npT = nil, nil   -- v2.200
		-- v2.186: energia e nimbus no comeco (o fim compara: o jogo parar logo = item fora por 30 min)
		E.iniNp = uiGetMyInfo("Np")
		E.iniNimbus = WBOT_EncNimbus(E.alvo and E.alvo.oid)
	elseif event == "CEV_ITEM_UPTATE_WEAPON_END" then
		if not E.rodando and not E.encantou then return end   -- v3.10: o mesmo fim chegava ate 10 vezes (cada -wbotr deixa um widget)
		local dur = E.rodandoDesde and (WBOT_Agora() - E.rodandoDesde) or nil
		if E.alvo then WBOT_EncParar(E.alvo.oid, "enhancing ended") end   -- v2.200: solta o item no jogo
		E.rodando = false
		E.prox = WBOT_Agora() + 60
		E.aviso = nil
		pcall(WBOT_EncCurto, dur)
		-- v1.186: a arma tirada pelo bot (E.parte) sempre volta; "Equip it again after" vale tambem para o que ja
		-- estava na bolsa
		if E.encantou or E.parte then E.equipar = WBOT_Agora() + 1 end   -- v2.200: slots fixos (ou o item tirado)
		if not E.equipar then E.alvo = nil end
		-- v2.139: sem arma para devolver = fim da tarefa (com arma, acaba quando ela voltar ao corpo)
		if not E.parte then WBOT_EncFimTarefa(nil) end
		E.encantou = nil
		E.proxCheia = WBOT_Agora() + 5
	end
end

WBOT_ENC_MAX = 300          -- v1.186: s maximos de encantamento sem o evento de fim (v2.183: 90 -> 300, encantar leva minutos)
WBOT_ENC_TESTA = 20         -- v2.183: s de encantamento antes de testar o fim (v2.200: pela energia parada)
WBOT_ENC_PARADA = 15        -- v2.200: s com a energia sem cair = o encantamento acabou
WBOT_ENC_TIRAR_VEZES = 3    -- v2.109: pedidos de desequipar sem o item sair do corpo
WBOT_ENC_TIRAR_DEPOIS = 600 -- v2.109: s sem tentar de novo depois disso
WBOT_ENC_TENTATIVAS = 2     -- v1.186: pedidos sem o evento de inicio antes de desistir
WBOT_ENC_CHEIA_DENOVO = 15  -- v2.138: s entre pedidos com a energia cheia (antes 120)
WBOT_ENC_PARADO = 2         -- v2.138: s parado antes de encantar no pedido do bot (antes 5)
WBOT_ENC_PARADO_DESCER = 1.0   -- v2.142: s parado (mesma posicao) antes de apertar a tecla de descer
WBOT_ENC_TAREFA_MAX = 60    -- v2.139: s maximos da tarefa depois de parado (tirar, encantar, devolver)

-- v2.138: alvo vivo e em batalha (o pedido de encantar espera a luta acabar)
function WBOT_EncLutando(agora)
	local id, _, _, _, _, _, _, _, hp = WBOT_AlvoInfo()
	local vivo = id and id ~= 0 and hp and hp > 0 and not (WBOT_IdAmigo and WBOT_IdAmigo(id))
	return (vivo and WBOT_EmBatalha(agora)) or agora < (WBOT.hpCaiuAte or 0)
end

-- v1.186: o bot tirou a arma/assistente para encantar e ela ainda nao voltou (e nao esta encantando)
function WBOT_EncFaltaArma()
	local E = WBOT.enc
	if E == nil or E.rodando or E.parte == nil then return false end
	if WBOT_Agora() < (E.tirouAte or 0) then return false end   -- acabou de tirar para encantar
	if WBOT_EncCorpoOk() then E.parte, E.alvo = nil, nil return false end   -- v2.200
	-- o encantamento esta para comecar (pedido mandado ha menos de 30 s): espera
	if E.encantou and WBOT_Agora() < (E.prox or 0) then return false end
	return true
end

-- v2.200: slot fixo configurado para esta parte e o item existe (no corpo ou na bolsa)
function WBOT_EncFixPorParte(p)
	for i = 1, WBOT_ENC_FIX_N do
		if WBOT_EncFixParte(i) == p then
			local o, c = WBOT_EncFixSlot(i)
			if (o or (c and c ~= 0)) and (WBOT_EncFixNoCorpo(i) or WBOT_EncFixNaBolsa(i)) then return i end
		end
	end
	return nil
end

-- v2.200: o corpo esta como deve depois de encantar: os slots fixos equipados e, na parte sem slot fixo, o item que o
-- bot tirou de volta
function WBOT_EncCorpoOk()
	local E = WBOT.enc
	for i = 1, WBOT_ENC_FIX_N do
		if not WBOT_EncFixNoCorpo(i) and WBOT_EncFixNaBolsa(i) then return false end
	end
	if E.parte and not WBOT_EncFixPorParte(E.parte) and E.alvo then
		local id, p = WBOT_EncResolver(E.alvo.oid, E.alvo.cls)
		if id and not p then return false end
	end
	return true
end

function WBOT_EncEquipClique(self)
	WBOT_SetCfg("WBotEncEquip", (self:getChecked() == true) and "1" or "0")
end

-- v1.43 / v2.200: depois de encantar: Stop no item (o jogo o solta), equipa os slots fixos (arma, assistente 1 e 2) e,
-- na parte sem slot fixo, o item que o bot tirou volta ao mesmo lugar
function WBOT_EncReequipar()
	local E = WBOT.enc
	local A = E.alvo
	if A then WBOT_EncParar(A.oid, "before equipping") end
	local pediu = false
	if uiItemEquipItemByPart then
		for i = 1, WBOT_ENC_FIX_N do
			if not WBOT_EncFixNoCorpo(i) then
				local oid = WBOT_EncFixNaBolsa(i)
				local p = WBOT_EncFixParte(i)
				if oid and p then
					pcall(uiItemEquipItemByPart, oid, p)
					pediu = true
				end
			end
		end
		if A and E.parte and not WBOT_EncFixPorParte(E.parte) then
			local oid, pAgora = WBOT_EncResolver(A.oid, A.cls)
			if oid and not pAgora then
				pcall(uiItemEquipItemByPart, oid, E.parte)
				pediu = true
			end
		end
	end
	E.reequipou = true   -- v2.138: pedido de volta mandado (o EncTick libera a vez quando o corpo estiver certo)
	if WBOT_EncCorpoOk() then E.parte, E.alvo = nil, nil end
	if pediu then WBOT_EncAviso("Equipping the always-equipped items again") end
end

-- v1.81: encantar agora (energia cheia, depois de morrer, depois de entregar quest): o bot segura o movimento ate
-- WBOT_ENC_SEGURA s (o encantamento so sai com o personagem parado 5 s; apanhando, ele luta)
WBOT_ENC_SEGURA = 20
function WBOT_EncForcar(motivo)
	if not WBOT_EncLigado() or not WBOT_EncTemItem() then return end
	local E, agora = WBOT.enc, WBOT_Agora()
	if E.rodando or E.forcar then return end
	if WBOT.corre and (WBOT_Correndo(agora) or WBOT_CorreTimeLuta(agora)) then return end   -- v2.228: volta ao time primeiro
	if E.semItemSig == WBOT_EncSig() and agora < (E.semItemAte or 0) then return end   -- v2.93
	if agora < (E.semTirarAte or 0) then return end   -- v2.109: nao conseguiu desequipar ha pouco
	if agora < (E.pausaAte or 0) then return end      -- v2.186: nenhum item encantavel agora
	if not WBOT_EncEnergiaOk() then return end         -- v2.200: energia abaixo do minimo (todos os gatilhos)
	-- v3.10: nada a encantar = nao para o personagem para descobrir isso (Char37: a cada 5 min)
	local okE, tem, achou = pcall(WBOT_EncEscolher, agora, true)
	if okE and tem == nil and achou then E.pausaAte = agora + WBOT_ENC_PAUSA; return end
	E.forcar, E.forcarDesde, E.forcarIni, E.prox, E.motivo = true, agora, agora, 0, motivo
	E.pronto, E.reequipou = nil, nil
end

-- v1.43: chamado quando o modo Quest termina tudo (inclusive as de reputacao que nao da mais para pegar)
function WBOT_EncDepoisQuests()
	if not WBOT_EncLigado() then return end
	WBOT_EncForcar("quests done")
end

-- v2.141 (print do usuario: Char23 lutando com os Fierce Tiger sem arma; "em hipotese nenhuma o jogador deve ficar sem
-- arma durante batalha, forcar o uso dela"): com o bot ligado, arma (talisma principal) fora do corpo = equipa antes
-- de qualquer luta: a arma que estava no corpo por ultimo (WBotArmaOid/WBotArmaCls, gravados enquanto equipada), o
-- item da vez do Enhance ou qualquer arma da bolsa. Tenta a cada WBOT_ARMA_TENTAR s; sem apanhar nao puxa mob;
-- apanhando, luta e continua tentando. So nao age enquanto o Enhance esta encantando a propria arma (parado).
WBOT_ARMA_TENTAR = 1
function WBOT_ArmaSlot()
	if EV_EQUIP_PART_MAINTRUMP == nil or uiItemGetCurEquipItemByPart == nil then return nil end
	local id, cls = uiItemGetCurEquipItemByPart(EV_EQUIP_PART_MAINTRUMP)
	if id and id ~= 0 then return id, cls end
	return 0
end

function WBOT_ArmaDaBolsa()
	local A = WBOT.enc and WBOT.enc.alvo
	-- v2.266: a arma que o 55_destrava acabou de tirar, e nao outra igual da bolsa
	if WBOT.peca and WBOT.peca.nome == "MAINTRUMP" then
		local oid = WBOT_PecaNaBolsa(WBOT.peca)
		if oid then return oid, WBOT.peca.cls end
	end
	local cands = {}
	local fo, fc = WBOT_EncFixSlot(1)   -- v2.200: a arma do slot fixo primeiro
	if fc and fc ~= 0 then table.insert(cands, {fo, fc}) end
	if A and A.oid then table.insert(cands, {A.oid, A.cls}) end
	table.insert(cands, {tonumber(WBOT_GetCfg("WBotArmaOid") or ""), tonumber(WBOT_GetCfg("WBotArmaCls") or "")})
	for _, c in ipairs(cands) do
		if c[2] and c[2] ~= 0 then
			local n, oid = WBOT_AcharItem(c[2])
			if n and oid then return oid, c[2] end
		end
	end
	-- qualquer arma da bolsa (m_Type 1), v3.10: as do mesmo tipo da ultima primeiro (outro tipo = outras magias)
	local tipoArma = EV_ITEM_TYPE_MAINTRUMP or 1
	local ok, lst = pcall(WBOT_BolsaItens)
	local fam, outra = WBOT_ArmaFamilia(tonumber(WBOT_GetCfg("WBotArmaCls") or "")), nil
	if ok and lst then
		for _, it in ipairs(lst) do
			local info = it.cid and uiItemGetItemClassInfoByTableIndex(it.cid)
			if info and (info.Type == tipoArma or info.Type == 1) then
				if fam == "" or WBOT_ArmaFamilia(it.cid) == fam then return it.oid, it.cid, true end
				outra = outra or it
			end
		end
	end
	if outra then return outra.oid, outra.cid, true end
	return nil
end

-- v3.10: o jogador trocou de arma na mao: "ALWAYS EQUIPPED: Weapon" e o campo do Enhance que tinha a antiga passam para a
-- nova (senao, depois de encantar, o bot punha a antiga de volta)
function WBOT_ArmaTrocada(id, cls)
	local velha = tonumber(WBOT_GetCfg("WBotArmaCls") or "")
	local _, c = WBOT_EncFixSlot(1)
	if c and c ~= 0 and c ~= cls then WBOT_EncFixGravar(1, id, cls) end
	if velha == nil or velha == 0 or velha == cls then return end
	local ja = false
	for i = 1, WBOT_ENC_SLOTS do
		local _, c2 = WBOT_EncSlot(i)
		if c2 == cls then ja = true end
	end
	for i = 1, WBOT_ENC_SLOTS do
		local _, c2 = WBOT_EncSlot(i)
		if c2 == velha and not ja then
			local ko, kc = WBOT_EncChaves(i)
			WBOT_SetCfg(ko, tostring(id))
			WBOT_SetCfg(kc, tostring(cls))
			ja = true
		end
	end
	if WBOT_Log then pcall(WBOT_Log, string.format("WEAPON changed by the player: type %s -> %s", tostring(velha), tostring(cls))) end
end

-- true = sem arma e cuidando disso (o tick nao luta nem puxa mob); false = segue
function WBOT_ArmaGuarda(agora)
	if WBOT_GuardTirando() then return false end   -- v2.277: mandando tudo ao guardador
	local id, cls = WBOT_ArmaSlot()
	if id == nil then return false end
	local G = WBOT.arma or {}
	WBOT.arma = G
	if id ~= 0 then
		if G.faltaDesde then
			if WBOT_Log then pcall(WBOT_Log, string.format("WEAPON back on (%s) after %.1f s", tostring(id), agora - G.faltaDesde)) end
			G.faltaDesde, G.avisou = nil, nil
		end
		local E = WBOT.enc or {}
		if (E.parte or E.forcar or E.rodando or E.equipar) or WBOT.peca or G.reserva == cls then return false end   -- v3.10: arma posta pelo bot
		G.reserva = nil
		if tostring(id) ~= (WBOT_GetCfg("WBotArmaOid") or "") or WBOT_GetCfg("WBotArmaV4") ~= "1" then
			pcall(WBOT_ArmaTrocada, id, cls or 0)
			WBOT_SetCfg("WBotArmaV4", "1")
			WBOT_SetCfg("WBotArmaOid", tostring(id))
			WBOT_SetCfg("WBotArmaCls", tostring(cls or 0))
		end
		return false
	end
	local E = WBOT.enc or {}
	local apanhando = agora < (WBOT.hpCaiuAte or 0)
	-- o Enhance tirou a arma para encantar e esta parado encantando (sem apanhar): espera
	if not apanhando and (E.rodando or (E.forcar and E.pronto) or agora < (E.tirouAte or 0)) then return false end
	if agora >= (G.prox or 0) then
		G.prox = agora + WBOT_ARMA_TENTAR
		local oid, c2, reserva = WBOT_ArmaDaBolsa()
		G.tem = oid ~= nil
		G.reserva = reserva and c2 or nil
		if oid then
			G.faltaDesde = G.faltaDesde or agora
			-- v2.200: arma presa num encantamento antigo nao equipa: Stop nela antes da 2a tentativa
			if agora - G.faltaDesde >= 1.5 and G.parouOid ~= oid then
				G.parouOid = oid
				WBOT_EncParar(oid, "weapon would not equip")
			end
			if uiItemEquipItemByPart then pcall(uiItemEquipItemByPart, oid, EV_EQUIP_PART_MAINTRUMP) end
			if type(Local_Item_UseItemDispatcher) == "table" and math.mod(math.floor(agora), 2) == 1 then
				pcall(function() Local_Item_UseItemDispatcher:Use(oid, false) end)
			end
			if WBOT_Log and not G.avisou then pcall(WBOT_Log, string.format("WEAPON missing: equipping %s (type %s)", tostring(oid), tostring(c2))) end
			G.avisou = true
		elseif not G.semArma then
			G.semArma = true
			if WBOT_Log then pcall(WBOT_Log, "WEAPON missing and none found in the bag") end
			pcall(uiClientMsg, "WBOT: no weapon equipped and none found in the bag.", true)
		end
	end
	if apanhando or not G.tem then return false end   -- apanhando: luta enquanto tenta; sem arma nenhuma: so avisa
	WBOT_Estado("No weapon: equipping it before fighting")
	return true
end
