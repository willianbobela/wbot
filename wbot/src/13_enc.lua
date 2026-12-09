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
	WBOT.enc.idle = WBOT_Agora()
	WBOT.enc.semItemSig, WBOT.enc.prox = nil, 0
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
	WBOT.enc.semItemSig, WBOT.enc.prox, WBOT.enc.cheios = nil, 0, {}
	WBOT_EncDesenha()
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
	if WBOT_EncArmaOn() or WBOT_EncAssistOn() then return true end   -- v2.139
	for i = 1, WBOT_ENC_SLOTS do
		local o, c = WBOT_EncSlot(i)
		if o or (c and c ~= 0) then return true end
	end
	return WBOT_GetCfg("WBotEncBag") == "1"
end

-- o item (id ou tipo) esta num dos campos? (a bolsa cheia nunca vende nem guarda)
function WBOT_EncEhItem(oid, cid)
	local A = WBOT.enc and WBOT.enc.alvo                -- v2.139: o item fora do corpo para encantar
	if A and oid and A.oid == oid then return true end
	for i = 1, WBOT_ENC_SLOTS do
		local o, c = WBOT_EncSlot(i)
		if (o and oid == o) or (c and c ~= 0 and cid == c) then return true end
	end
	return false
end

function WBOT_EncDesenha()
	for i, nome in ipairs(WBOT_ENC_BOTOES) do
		local bt = WBOT_Filho(nome)
		if bt then
			local _, cls = WBOT_EncSlot(i)
			local icon = 0
			if cls and cls > 0 then
				local info = uiItemGetItemClassInfoByTableIndex(cls)
				if info and info.Icon then icon = SAPI.GetImage(info.Icon) end
			end
			bt:SetNormalImage(icon)
		end
	end
	local cb = WBOT_Filho("cbEncBag")
	if cb then cb:SetChecked(WBOT_GetCfg("WBotEncBag") == "1") end
	-- v2.139
	for _, par in ipairs({{"cbEncArma", WBOT_EncArmaOn()}, {"cbEncAssist", WBOT_EncAssistOn()}, {"cbEncAway", WBOT_EncAway()},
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
	local t = "Energy " .. tostring(np or "?") .. "/" .. tostring(maxNp or "?")
	local E = WBOT.enc
	if not WBOT_EncLigado() then
		t = t .. "  -  Auto enhance is off"
	elseif E.rodando then
		t = t .. "  -  enhancing now"
	else
		local ok, id = pcall(WBOT_EncEscolher, WBOT_Agora(), true)
		if ok and id then
			local nome, n, m = WBOT_EncInfo(id)
			t = t .. "  -  next: " .. tostring(nome or id) .. ((n and m) and (" (" .. n .. "/" .. m .. ")") or "")
		else
			t = t .. "  -  nothing to enhance"
		end
	end
	lb:SetText(t)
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
	WBOT.enc.semItemSig, WBOT.enc.prox, WBOT.enc.cheios = nil, 0, {}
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

-- qual item encantar agora (v2.139): arma equipada (se ligada), assistentes equipados (se ligados), os campos e, com
-- todos cheios, qualquer item da bolsa (se ligado). Campo cujo item nao existe mais e pulado (log 1 vez), sem bloquear
-- os outros. Devolve id, tipo, parte, campo (-1 = equipado, 0 = bolsa); sem nenhum: nil, achou (algum item existe).
function WBOT_EncEscolher(agora, soOlhar)
	local E = WBOT.enc
	E.cheios = E.cheios or {}
	E.faltaLog = E.faltaLog or {}
	local achou = false
	local vistos = {}
	local function livre(id) return agora >= (E.cheios[id] or 0) and not WBOT_EncCheio(id) end
	local partes = {}
	if WBOT_EncArmaOn() then table.insert(partes, EV_EQUIP_PART_MAINTRUMP) end
	if WBOT_EncAssistOn() then
		table.insert(partes, EV_EQUIP_PART_SUBTRUMP1)
		table.insert(partes, EV_EQUIP_PART_SUBTRUMP2)
	end
	for _, p in ipairs(partes) do
		if p ~= nil then
			local id, classe = uiItemGetCurEquipItemByPart(p)
			if id and id ~= 0 then
				achou = true
				vistos[id] = true
				if livre(id) then return id, classe, p, -1 end
			end
		end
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
				if not vistos[id] and livre(id) then return id, c, parte, i end
				vistos[id] = true
			elseif not E.faltaLog[i] and not soOlhar then
				E.faltaLog[i] = true
				if WBOT_Log then pcall(WBOT_Log, string.format("ENC box %d: item %s (type %s) not found, skipping it", i, tostring(o), tostring(c))) end
			end
		end
	end
	if WBOT_GetCfg("WBotEncBag") == "1" and uiItemUpdate_CheckUpdateWeaponItem then
		local lst = WBOT_BolsaItens()
		for _, it in ipairs(lst) do
			if not vistos[it.oid] and agora >= (E.cheios[it.oid] or 0) then
				local ok, pode = pcall(uiItemUpdate_CheckUpdateWeaponItem, it.oid)
				if ok and pode == true and WBOT_EncInfo(it.oid) and not WBOT_EncCheio(it.oid) then
					return it.oid, it.cid, nil, 0
				end
			end
		end
		achou = true
	end
	return nil, achou
end

function WBOT_EncSig()
	local t = {}
	for i = 1, WBOT_ENC_SLOTS do
		local o, c = WBOT_EncSlot(i)
		table.insert(t, tostring(o) .. ":" .. tostring(c))
	end
	return table.concat(t, ",") .. (WBOT_GetCfg("WBotEncBag") == "1" and "b" or "")
end

-- chamado a cada quadro (mesmo com o bot parado); confere 1 vez por segundo
function WBOT_EncTick()
	local agora = WBOT_Agora()
	local E = WBOT.enc
	if agora < (E.prox1 or 0) then return end
	E.prox1 = agora + 1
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
	if E.forcar and E.pronto and agora - E.pronto > WBOT_ENC_TAREFA_MAX then
		WBOT_EncFimTarefa("took too long")
		pcall(WBOT_EncReequipar)
	end
	-- v1.81 / v2.139: "Energy at least N %"
	if WBOT_EncLigado() and WBOT_GetCfg("WBotEncCheia") == "1" and not E.forcar and not E.rodando and agora >= (E.proxCheia or 0) then
		E.proxCheia = agora + 5
		local np, maxNp = uiGetMyInfo("Np")
		local pct = WBOT_EncPct()
		if np and maxNp and maxNp > 0 and np * 100 >= maxNp * pct then
			E.proxCheia = agora + WBOT_ENC_CHEIA_DENOVO   -- v2.138: 120 -> 15 s (cada minuto cheio e energia perdida)
			WBOT_EncForcar(pct >= 100 and "energy full" or ("energy " .. pct .. "%"))
		end
	end
	-- v1.43: reequipa depois do encantamento (caixa "Equip it again after")
	if E.equipar and agora >= E.equipar and not E.rodando then
		E.equipar = nil
		WBOT_EncReequipar()
	end
	-- v1.186: encantamento que comecou e nao terminou (interrompido): depois de WBOT_ENC_MAX s solta o bot e reequipa
	if E.rodando and agora - (E.rodandoDesde or agora) > WBOT_ENC_MAX then
		E.rodando, E.encantou = false, nil
		E.prox = agora + 60
		WBOT_EncAviso("Enhance: no end signal, going on")
		if WBOT_Log then pcall(WBOT_Log, "ENC timeout: re-equipping") end
		WBOT_EncFimTarefa(nil)
		pcall(WBOT_EncReequipar)
	end
	-- v2.139: a arma tirada voltou ao corpo depois de encantar = fim da tarefa
	if E.forcar and E.pronto and E.reequipou and not E.rodando and not E.equipar then
		local A = E.alvo
		local _, pAgora = WBOT_EncResolver(A and A.oid, A and A.cls)
		if A == nil or pAgora then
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
			if agora - (E.forcarDesde or agora) < WBOT_ENC_PARADO then return end   -- v2.138: 5 -> 2 s
			if WBOT.ligado and WBOT_EncLutando(agora) then return end
			E.pronto = agora
			if WBOT_Log then pcall(WBOT_Log, "ENC start (" .. tostring(E.motivo) .. ")") end
		end
	else
		if not WBOT_EncAway() then return end
		if agora - E.idle < WBOT_ENC_AUSENTE then return end
	end
	if E.rodando or agora < E.prox then return end
	if not WBOT_EncTemItem() then
		if E.forcar then WBOT_EncFimTarefa(nil) end
		return
	end
	-- v2.138: o item da vez (fica o mesmo enquanto esta fora do corpo / encantando / voltando)
	local A = E.alvo
	-- o item tirado ja voltou ao corpo (reequipado): a vez dele acabou
	if A and E.parte and not E.encantou and not E.equipar then
		local _, pAgora = WBOT_EncResolver(A.oid, A.cls)
		if pAgora and E.reequipou then E.parte, E.alvo, A, E.reequipou = nil, nil, nil, nil end
	end
	if A == nil or not (E.parte or E.encantou or E.equipar) then
		if E.semItemSig == WBOT_EncSig() and agora < (E.semItemAte or 0) then
			if E.forcar then WBOT_EncFimTarefa(nil) end
			return
		end   -- v2.93
		local id, cls0, _, slot = WBOT_EncEscolher(agora)
		if id == nil then
			E.prox = agora + 60
			if cls0 then
				WBOT_EncAviso("Enhance: all items are full (or not enhanceable)")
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
			E.cheios = E.cheios or {}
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
		E.cheios = E.cheios or {}
		E.cheios[oid] = agora + 300
		if E.parte then E.equipar = agora end
		return
	end
	if nimbus and maxNimbus and nimbus >= maxNimbus then
		E.cheios = E.cheios or {}
		E.cheios[oid] = agora + 600   -- v2.138: cheio = o proximo campo (ou a bolsa)
		E.prox = agora + 2
		if E.parte then E.equipar = agora else E.alvo = nil end
		if WBOT_Log then pcall(WBOT_Log, "ENC " .. nome .. " is full: next item") end
		return
	end
	local np = uiGetMyInfo("Np")
	if np ~= nil and np <= 0 then
		E.prox = agora + 60
		if E.parte then E.equipar = agora else E.alvo = nil end
		if not E.parte then WBOT_EncFimTarefa(nil) end
		return
	end
	if uiGetConfigureEntry and uiGetConfigureEntry("game", "TrumpNimbusLock") == "true" and uiItemUpdate_GetItemBindType then
		local b = uiItemUpdate_GetItemBindType(oid)
		if b ~= EV_ITEM_BINDTYPE_BINDED then
			E.cheios = E.cheios or {}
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
	elseif event == "CEV_ITEM_UPTATE_WEAPON_END" then
		E.rodando = false
		E.prox = WBOT_Agora() + 60
		E.aviso = nil
		-- v1.186: a arma tirada pelo bot (E.parte) sempre volta; "Equip it again after" vale tambem para o que ja
		-- estava na bolsa
		if E.encantou and (E.parte or WBOT_GetCfg("WBotEncEquip") == "1") then E.equipar = WBOT_Agora() + 1 end
		if not E.equipar then E.alvo = nil end
		-- v2.139: sem arma para devolver = fim da tarefa (com arma, acaba quando ela voltar ao corpo)
		if not E.parte then WBOT_EncFimTarefa(nil) end
		E.encantou = nil
		E.proxCheia = WBOT_Agora() + 5
	end
end

WBOT_ENC_MAX = 90           -- v1.186: s maximos de encantamento sem o evento de fim
WBOT_ENC_TIRAR_VEZES = 3    -- v2.109: pedidos de desequipar sem o item sair do corpo
WBOT_ENC_TIRAR_DEPOIS = 600 -- v2.109: s sem tentar de novo depois disso
WBOT_ENC_TENTATIVAS = 2     -- v1.186: pedidos sem o evento de inicio antes de desistir
WBOT_ENC_CHEIA_DENOVO = 15  -- v2.138: s entre pedidos com a energia cheia (antes 120)
WBOT_ENC_PARADO = 2         -- v2.138: s parado antes de encantar no pedido do bot (antes 5)
WBOT_ENC_PARADO_DESCER = 1.0   -- v2.142: s parado (mesma posicao) antes de apertar a tecla de descer
WBOT_ENC_TAREFA_MAX = 60    -- v2.139: s maximos da tarefa depois de parado (tirar, encantar, devolver)

-- v2.138: alvo vivo e em batalha (o pedido de encantar espera a luta acabar)
function WBOT_EncLutando(agora)
	local id, _, _, _, _, _, _, _, hp = uiUserGetTargetInfo()
	local vivo = id and id ~= 0 and hp and hp > 0 and not (WBOT_IdAmigo and WBOT_IdAmigo(id))
	return (vivo and WBOT_EmBatalha(agora)) or agora < (WBOT.hpCaiuAte or 0)
end

-- v1.186: o bot tirou a arma/assistente para encantar e ela ainda nao voltou (e nao esta encantando)
function WBOT_EncFaltaArma()
	local E = WBOT.enc
	if E == nil or E.rodando or E.parte == nil then return false end
	if WBOT_Agora() < (E.tirouAte or 0) then return false end   -- acabou de tirar para encantar
	local A = E.alvo
	if A == nil then E.parte = nil return false end
	local id, parte = WBOT_EncResolver(A.oid, A.cls)
	if parte then E.parte, E.alvo = nil, nil return false end
	if id == nil then E.parte, E.alvo = nil, nil return false end   -- v2.138: o item sumiu: nao segura o bot
	-- o encantamento esta para comecar (pedido mandado ha menos de 30 s): espera
	if E.encantou and WBOT_Agora() < (E.prox or 0) then return false end
	return true
end

function WBOT_EncEquipClique(self)
	WBOT_SetCfg("WBotEncEquip", (self:getChecked() == true) and "1" or "0")
end

-- v1.43: equipa de novo o item encantado: no lugar de onde o bot o tirou; se ele ja estava na bolsa, "usa" (como o
-- clique direito na bolsa, que equipa)
function WBOT_EncReequipar()
	local E = WBOT.enc
	local A = E.alvo
	if A == nil then E.parte = nil return end
	local oid, parteAgora = WBOT_EncResolver(A.oid, A.cls)
	if oid == nil then return end
	if parteAgora then E.parte, E.alvo = nil, nil return end   -- ja equipado
	if E.parte and uiItemEquipItemByPart then
		uiItemEquipItemByPart(oid, E.parte)
	elseif Local_Item_UseItemDispatcher then
		Local_Item_UseItemDispatcher:Use(oid, false)
	end
	E.reequipou = true   -- v2.138: pedido de volta mandado (o EncTick libera a vez quando aparecer no corpo)
	-- v1.186: E.parte so sai quando o item aparece equipado (WBOT_EncFaltaArma confere e tenta de novo)
	WBOT_EncAviso("Equipping the enhanced item again")
end

-- v1.81: encantar agora (energia cheia, depois de morrer, depois de entregar quest): o bot segura o movimento ate
-- WBOT_ENC_SEGURA s (o encantamento so sai com o personagem parado 5 s; apanhando, ele luta)
WBOT_ENC_SEGURA = 20
function WBOT_EncForcar(motivo)
	if not WBOT_EncLigado() or not WBOT_EncTemItem() then return end
	local E, agora = WBOT.enc, WBOT_Agora()
	if E.rodando or E.forcar then return end
	if E.semItemSig == WBOT_EncSig() and agora < (E.semItemAte or 0) then return end   -- v2.93
	if agora < (E.semTirarAte or 0) then return end   -- v2.109: nao conseguiu desequipar ha pouco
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
	local cands = {}
	if A and A.oid then table.insert(cands, {A.oid, A.cls}) end
	table.insert(cands, {tonumber(WBOT_GetCfg("WBotArmaOid") or ""), tonumber(WBOT_GetCfg("WBotArmaCls") or "")})
	for _, c in ipairs(cands) do
		if c[2] and c[2] ~= 0 then
			local n, oid = WBOT_AcharItem(c[2])
			if n and oid then return oid, c[2] end
		end
	end
	-- qualquer arma da bolsa (m_Type 1)
	local tipoArma = EV_ITEM_TYPE_MAINTRUMP or 1
	local ok, lst = pcall(WBOT_BolsaItens)
	if ok and lst then
		for _, it in ipairs(lst) do
			local info = it.cid and uiItemGetItemClassInfoByTableIndex(it.cid)
			if info and (info.Type == tipoArma or info.Type == 1) then return it.oid, it.cid end
		end
	end
	return nil
end

-- true = sem arma e cuidando disso (o tick nao luta nem puxa mob); false = segue
function WBOT_ArmaGuarda(agora)
	local id, cls = WBOT_ArmaSlot()
	if id == nil then return false end
	local G = WBOT.arma or {}
	WBOT.arma = G
	if id ~= 0 then
		if G.faltaDesde then
			if WBOT_Log then pcall(WBOT_Log, string.format("WEAPON back on (%s) after %.1f s", tostring(id), agora - G.faltaDesde)) end
			G.faltaDesde, G.avisou = nil, nil
		end
		if tostring(id) ~= (WBOT_GetCfg("WBotArmaOid") or "") then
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
		local oid, c2 = WBOT_ArmaDaBolsa()
		G.tem = oid ~= nil
		if oid then
			G.faltaDesde = G.faltaDesde or agora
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
