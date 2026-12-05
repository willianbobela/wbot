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
end

function WBOT_EncDesenha()
	local bt = WBOT_Filho("btEnc")
	if bt == nil then return end
	local cls = tonumber(WBOT_GetCfg("WBotEncCls") or "")
	local icon = 0
	if cls and cls > 0 then
		local info = uiItemGetItemClassInfoByTableIndex(cls)
		if info and info.Icon then icon = SAPI.GetImage(info.Icon) end
	end
	bt:SetNormalImage(icon)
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
	WBOT_SetCfg("WBotEncOid", tostring(oid))
	WBOT_SetCfg("WBotEncCls", tostring(cls or 0))
	WBOT_EncDesenha()
	if uiClearDrag then uiClearDrag() end
end

function WBOT_EncLimpar(self)
	WBOT_SetCfg("WBotEncOid", "")
	WBOT_SetCfg("WBotEncCls", "")
	WBOT_EncDesenha()
end

function WBOT_EncHint(self)
	local oid = tonumber(WBOT_GetCfg("WBotEncOid") or "")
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

-- chamado a cada quadro (mesmo com o bot parado); confere 1 vez por segundo
function WBOT_EncTick()
	local agora = WBOT_Agora()
	local E = WBOT.enc
	if agora < (E.prox1 or 0) then return end
	E.prox1 = agora + 1
	local mx, my = uiGetMousePosition()
	local c, x, y = WBOT_Posicao()
	local hp = uiGetMyInfo("Hp")
	-- v2.91 (log: a Char10 ficou 2 min em "Waiting to enhance (energy full)"): no encantar pedido pelo bot (energia cheia,
	-- depois de morrer/quest) o mouse nao conta; so o personagem andar ou apanhar
	local mouse = (mx ~= E.mx or my ~= E.my) and not E.forcar
	local mexeu = mouse or (x ~= nil and E.x ~= nil and (math.abs(x - E.x) + math.abs(y - E.y) > 1))
		or (hp and E.hp and hp < E.hp)
	E.mx, E.my, E.x, E.y, E.hp = mx, my, x, y, hp
	-- v1.81: desiste de esperar o personagem parar depois de WBOT_ENC_SEGURA s
	if E.forcar and E.forcarIni and agora - E.forcarIni > WBOT_ENC_SEGURA then E.forcar, E.forcarIni = nil, nil end
	-- v1.81: "Enhance when energy is full"
	if WBOT_GetCfg("WBotEncCheia") == "1" and not E.forcar and not E.rodando and agora >= (E.proxCheia or 0) then
		E.proxCheia = agora + 5
		local np, maxNp = uiGetMyInfo("Np")
		if np and maxNp and maxNp > 0 and np >= maxNp then
			E.proxCheia = agora + 120
			WBOT_EncForcar("energy full")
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
		pcall(WBOT_EncReequipar)
	end
	-- v1.43: vale com o bot ligado ou parado (so conta se o mouse, o personagem ou o HP mexeram); o bot pausa enquanto
	-- encanta (WBOT_Tick)
	if mexeu then
		E.idle, E.forcarDesde = agora, agora
		-- v1.186: mexeu com a arma fora e sem encantamento rodando: devolve a arma
		if E.parte and not E.rodando then
			E.encantou, E.tentou = nil, 0
			pcall(WBOT_EncReequipar)
		end
		return
	end
	if WBOT_GetCfg("WBotEnc") ~= "1" or uiUserIsDead() == true then
		E.idle, E.forcar = agora, nil
		return
	end
	if E.forcar then                       -- terminou as quests: encanta ja (5 s parado), sem esperar os 5 min
		if agora - (E.forcarDesde or agora) < 5 then return end
		E.idle = agora - WBOT_ENC_AUSENTE
		E.forcar = nil
	end
	if E.rodando or agora - E.idle < WBOT_ENC_AUSENTE or agora < E.prox then return end
	local oid = tonumber(WBOT_GetCfg("WBotEncOid") or "")
	local cls = tonumber(WBOT_GetCfg("WBotEncCls") or "")
	if oid == nil then return end
	if E.semItem == oid and agora < (E.semItemAte or 0) then return end   -- v2.93
	-- v1.186: o jogo so encanta a pe: desce da montaria antes (tecla do "Mount / key")
	if WBOT_Montado() then
		WBOT.followMontadoAte = nil
		WBOT.desmontarN = 0
		if not WBOT_Desmontar(agora) then
			E.prox = agora + 30
			WBOT_EncAviso("Enhance: dismount first (set the Mount / key)")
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
		return
	end
	-- equipado: desequipa primeiro (o jogo so encanta da bolsa)
	local parte = WBOT_EncParte(oid, nil)
	-- v2.109 (log do AKG04: 50 min em "Away: unequipping to enhance" a cada 2 s, a arma nunca saiu; provavel bolsa
	-- cheia): depois de WBOT_ENC_TIRAR_VEZES pedidos com o item ainda no corpo, desiste por WBOT_ENC_TIRAR_DEPOIS s
	-- (sem segurar o bot e sem chamar a guarda do time)
	if parte then
		if E.tirarOid ~= oid then E.tirarOid, E.tirarN = oid, 0 end
		E.tirarN = (E.tirarN or 0) + 1
		if E.tirarN > WBOT_ENC_TIRAR_VEZES then
			E.tirarN = 0
			E.parte, E.tirouAte = nil, nil
			E.forcar, E.forcarIni = nil, nil
			E.prox = agora + WBOT_ENC_TIRAR_DEPOIS
			E.semTirarAte = agora + WBOT_ENC_TIRAR_DEPOIS
			if WBOT_Log then pcall(WBOT_Log, string.format("ENC could not unequip item %d after %d tries (bag full?): waiting %d s",
				oid, WBOT_ENC_TIRAR_VEZES, WBOT_ENC_TIRAR_DEPOIS)) end
			WBOT_EncAviso("Enhance: could not unequip the item (bag full?)")
			return
		end
		uiItemUnequip(parte, -1, -1, -1)
		E.parte = parte                     -- v1.43: para reequipar no mesmo lugar
		E.tirouAte = agora + 10             -- v1.186: o tick nao devolve a arma enquanto o encantamento vai comecar
		E.prox = agora + 2
		WBOT_EncAviso("Away: unequipping to enhance")
		return
	end
	E.tirarN = 0
	local nome, _, _, nimbus, maxNimbus = nil, nil, nil, nil, nil
	if uiItemUpdate_GetItemInfo then nome, _, _, nimbus, maxNimbus = uiItemUpdate_GetItemInfo(oid) end
	-- v2.98 (log do Char1: "unequipping to enhance" e 2 s depois "item not found", a cada 30 min): depois de tirar
	-- do corpo o item pode voltar a bolsa com outro id de objeto. Procura pelo tipo (WBotEncCls) na bolsa e passa a
	-- usar o id novo; antes de dizer que sumiu, espera ate 3 conferencias (o item pode estar indo para a bolsa).
	if nome == nil and cls and cls ~= 0 then
		local n2, oid2 = WBOT_AcharItem(cls)
		local nome2
		if n2 and oid2 and oid2 ~= oid and uiItemUpdate_GetItemInfo then nome2, _, _, nimbus, maxNimbus = uiItemUpdate_GetItemInfo(oid2) end
		if nome2 then
			if WBOT_Log then pcall(WBOT_Log, string.format("ENC item %d not found, type %d found in the bag as %d: using it", oid, cls, oid2)) end
			WBOT_SetCfg("WBotEncOid", tostring(oid2))
			oid, nome = oid2, nome2
			E.procura = 0
		end
	end
	if nome == nil and (E.procura or 0) < 2 then
		E.procura = (E.procura or 0) + 1
		E.prox = agora + 2
		return
	end
	E.procura = 0
	if nome == nil then
		if WBOT_Log then pcall(WBOT_Log, string.format("ENC item %s (type %s) not found", tostring(oid), tostring(cls))) end
		E.prox = agora + 60
		E.semItem, E.semItemAte = oid, agora + 1800   -- v2.93: nao fica parando o bot a cada 2 min por um item que nao existe
		WBOT_EncAviso("Enhance: item not found, drag it to the box again")
		return
	end
	if nimbus and maxNimbus and nimbus >= maxNimbus then
		E.prox = agora + 300
		WBOT_EncAviso("Enhance: " .. nome .. " is full")
		return
	end
	local np = uiGetMyInfo("Np")
	if np ~= nil and np <= 0 then
		E.prox = agora + 60
		return
	end
	if uiGetConfigureEntry and uiGetConfigureEntry("game", "TrumpNimbusLock") == "true" and uiItemUpdate_GetItemBindType then
		local b = uiItemUpdate_GetItemBindType(oid)
		if b ~= EV_ITEM_BINDTYPE_BINDED then
			E.prox = agora + 300
			WBOT_EncAviso("Enhance: " .. nome .. " not bound yet, enhance it once by hand")
			return
		end
	end
	uiItemUpdate_ItemUpdateStart(oid)
	E.encantou = true
	E.tentou = (E.tentou or 0) + 1       -- v1.186
	E.prox = agora + 30                  -- sem o evento de inicio em 30 s, tenta de novo
	WBOT_EncAviso("Away: enhancing " .. nome)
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
		E.encantou = nil
	end
end

WBOT_ENC_MAX = 90           -- v1.186: s maximos de encantamento sem o evento de fim
WBOT_ENC_TIRAR_VEZES = 3    -- v2.109: pedidos de desequipar sem o item sair do corpo
WBOT_ENC_TIRAR_DEPOIS = 600 -- v2.109: s sem tentar de novo depois disso
WBOT_ENC_TENTATIVAS = 2     -- v1.186: pedidos sem o evento de inicio antes de desistir

-- v1.186: o bot tirou a arma/assistente para encantar e ela ainda nao voltou (e nao esta encantando)
function WBOT_EncFaltaArma()
	local E = WBOT.enc
	if E == nil or E.rodando or E.parte == nil then return false end
	if WBOT_Agora() < (E.tirouAte or 0) then return false end   -- acabou de tirar para encantar
	local oid = tonumber(WBOT_GetCfg("WBotEncOid") or "")
	if oid == nil then E.parte = nil return false end
	if WBOT_EncParte(oid, nil) then E.parte = nil return false end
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
	local oid = tonumber(WBOT_GetCfg("WBotEncOid") or "")
	if oid == nil or WBOT_EncParte(oid, nil) then E.parte = nil return end   -- ja equipado
	if E.parte and uiItemEquipItemByPart then
		uiItemEquipItemByPart(oid, E.parte)
	elseif Local_Item_UseItemDispatcher then
		Local_Item_UseItemDispatcher:Use(oid, false)
	end
	-- v1.186: E.parte so sai quando o item aparece equipado (WBOT_EncFaltaArma confere e tenta de novo)
	WBOT_EncAviso("Equipping the enhanced item again")
end

-- v1.81: encantar agora (energia cheia, depois de morrer, depois de entregar quest): o bot segura o movimento ate
-- WBOT_ENC_SEGURA s (o encantamento so sai com o personagem parado 5 s; apanhando, ele luta)
WBOT_ENC_SEGURA = 20
function WBOT_EncForcar(motivo)
	if WBOT_GetCfg("WBotEnc") ~= "1" or WBOT_GetCfg("WBotEncOid") == nil or WBOT_GetCfg("WBotEncOid") == "" then return end
	local E, agora = WBOT.enc, WBOT_Agora()
	if E.rodando then return end
	if E.semItem and E.semItem == tonumber(WBOT_GetCfg("WBotEncOid")) and agora < (E.semItemAte or 0) then return end   -- v2.93
	if agora < (E.semTirarAte or 0) then return end   -- v2.109: nao conseguiu desequipar ha pouco
	E.forcar, E.forcarDesde, E.forcarIni, E.prox, E.motivo = true, agora, agora, 0, motivo
end

-- v1.43: chamado quando o modo Quest termina tudo (inclusive as de reputacao que nao da mais para pegar)
function WBOT_EncDepoisQuests()
	if WBOT_GetCfg("WBotEnc") ~= "1" then return end
	WBOT.enc.forcar, WBOT.enc.forcarDesde, WBOT.enc.prox = true, WBOT_Agora(), 0
end
