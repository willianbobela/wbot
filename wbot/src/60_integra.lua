-- WBOT modulo 60_integra: Chat (-wbot, -wbotr), -interface e embrulhos de funcoes do jogo.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- chamado pelo chat antes de enviar; true = o comando era daqui e nao vai para o servidor
-- ===== -interface (v1.30): configuracao padrao do servidor (Interface Basic/Advanced + Keys), para todos =====
-- mesmas funcoes do OK das janelas Interface Settings e Keys (system_menu_ex.lua, frm_key_settings.lua)
local function interface_basic_advanced()
	-- Basic
	uiInterfaceSetMapVisibleRate(100)
	uiInterfaceSetUse3DHud(false)
	uiInterfaceSetShowName(true)
	uiInterfaceSetShowSelfName(true)
	uiInterfaceSetShowNpcName(true)
	uiInterfaceSetShowLevel(true)
	uiInterfaceSetShowBlood(true)
	uiInterfaceSetShowTalk(true)
	uiInterfaceSetShowPetMasterName(true)
	uiInterfaceSetShowNpcBlood(true)
	uiInterfaceSetShowFaction(true)
	uiInterfaceSetShowFactionDuty(true)
	uiInterfaceSetShowSmallPet(true)
	uiInterfaceSetShowHelpPrompt(true)
	-- Advanced: Shortcut
	uiInterfaceSetLockActionBar(false)
	uiInterfaceSetAlwaysShowActionBar(false)
	uiInterfaceSetShowRight1ActionBar(true)
	uiInterfaceSetShowRight2ActionBar(true)
	uiInterfaceSetShowLeftDownActionBar(true)
	uiInterfaceSetShowRightDownActionBar(true)
	-- Advanced: Float Battle Info (modo Arc)
	uiInterfaceSetOpenUserFloatFightInfo(true)
	uiInterfaceSetFightInfoFloatType("msg_float_info3")   -- a janela passa uiLanString("Arc") = esta chave
	uiInterfaceSetEffect(true)
	uiInterfaceSetEffectRemove(true)
	uiInterfaceSetCombat(true)
	uiInterfaceSetDodgeParryMiss(true)
	uiInterfaceSetHitPoint(true)
	uiInterfaceSetTargetDamage(true)
	uiInterfaceSetTargetPetDamage(true)
	-- Advanced: Set Info to !
	uiInterfaceSetTeachSmall(true)
	uiInterfaceSetTeamSmall(true)
	uiInterfaceSetGuildSmall(true)
	uiInterfaceSetBuySmall(true)
	uiInterfaceSetTouchSmall(true)
	uiInterfaceSetFriendSmall(true)
	uiInterfaceSetDungeonTeamSmall(true)
	uiInterfaceEnsureSettings()
end

-- Main Hotkey Page1-3 ($msg_shortcut16-18): sem tecla ("Not setting yet")
local SEM_TECLA = {["$msg_shortcut16"] = true, ["$msg_shortcut17"] = true, ["$msg_shortcut18"] = true}

local function interface_teclas()
	local titulos, eventos = uiHotkeyGetHotkeyGroupList()
	local n = 0
	for _, t in ipairs(titulos or {}) do
		for _, ev in ipairs((eventos or {})[t] or {}) do
			if SEM_TECLA[uiHotkeyGetHotkeyInfo(ev)] then
				uiHotkeySetHotkeyCode(ev, 0, 0, false, false, false)
				uiHotkeySetHotkeyCode(ev, 1, 0, false, false, false)
				n = n + 1
			end
		end
	end
	uiHotkeySave()
	return n
end

-- ===== v2.34: -interface2 = tudo do -interface + Lower Right Shortcut 10/11/12 ($msg_shortcut64-66) = F8 / F9 / W no
-- 1o espaco, 2o espaco sem tecla ("Not setting yet"; print do usuario). Codigo = tecla virtual do Windows (o mesmo que o
-- OnKeyUp da janela Keys passa ao uiHotkeySetHotkeyCode: ESC = 27 no frm_key_settings.lua). Outra acao que ja use a
-- mesma tecla sem SHIFT/CTRL/ALT (ex.: W no Pet Skill 2) fica sem ela, senao o jogo recusa.
WBOT_INTERFACE2_TECLAS = {
	{"$msg_shortcut64", 119, "F8"},   -- Lower Right Shortcut 10
	{"$msg_shortcut65", 120, "F9"},   -- Lower Right Shortcut 11
	{"$msg_shortcut66", 87, "W"},     -- Lower Right Shortcut 12
}

function WBOT_Interface2Teclas()
	local titulos, eventos = uiHotkeyGetHotkeyGroupList()
	local todos, porDesc = {}, {}
	for _, t in ipairs(titulos or {}) do
		for _, ev in ipairs((eventos or {})[t] or {}) do
			table.insert(todos, ev)
			porDesc[uiHotkeyGetHotkeyInfo(ev)] = ev
		end
	end
	local feitos, tirados, falhas = 0, {}, {}
	for _, k in ipairs(WBOT_INTERFACE2_TECLAS) do
		local alvo = porDesc[k[1]]
		if alvo == nil then
			table.insert(falhas, k[3])
		else
			for _, ev in ipairs(todos) do               -- tira a tecla de quem ja a usa
				if ev ~= alvo then
					for i = 0, 1 do
						local code, shift, ctrl, alt = uiHotkeyGetHotkeyCodeInfo(ev, i)
						if tonumber(code) == k[2] and not shift and not ctrl and not alt then
							uiHotkeySetHotkeyCode(ev, i, 0, false, false, false)
							table.insert(tirados, k[3] .. " from " .. tostring(ev))
						end
					end
				end
			end
			local ok = uiHotkeySetHotkeyCode(alvo, 0, k[2], false, false, false)
			uiHotkeySetHotkeyCode(alvo, 1, 0, false, false, false)
			if ok == false then table.insert(falhas, k[3]) else feitos = feitos + 1 end
		end
	end
	uiHotkeySave()
	return feitos, tirados, falhas
end

function WBOT_Interface2Aplicar()
	INTERFACE_Aplicar()
	local ok, feitos, tirados, falhas = pcall(WBOT_Interface2Teclas)
	if not ok then
		uiClientMsg("Interface2: error " .. tostring(feitos), true)
		return
	end
	uiClientMsg(string.format("Interface2: Lower Right Shortcut 10/11/12 = F8/F9/W (%d of 3 set).", feitos), true)
	if table.getn(tirados) > 0 then uiClientMsg("Interface2: key removed from " .. table.concat(tirados, ", ") .. ".", true) end
	if table.getn(falhas) > 0 then uiClientMsg("Interface2: could not set " .. table.concat(falhas, ", ") .. ".", true) end
end

function INTERFACE_Aplicar()
	local ok1, e1 = pcall(interface_basic_advanced)
	local ok2, n = pcall(interface_teclas)
	if ok1 and ok2 then
		uiClientMsg("Interface: default settings applied (Interface + Keys).", true)
	if WBOT_InstalarChat then WBOT_InstalarChat() end
	else
		uiClientMsg("Interface: error " .. tostring(e1 or n), true)
	end
end

-- v2.46 -wcam: camera livre (scroll sem limite de distancia e giro vertical sem trava), igual ao Nimbus. O patch do
-- wbot_client.py troca o "FreeXXX" do CCamera do client oficial ([cam+0x48]) pelo uiSendTestEvent("WBOTW"); sem o Lua
-- carregado, o desvio do chat pega o "-wcam" direto. No Nimbus a camera ja e livre (FreeXXX = true no client_user.ini).
-- v2.50 (pedido do usuario): botao "Camera" na barra das abas. Liga/desliga explicito (WBOTW1/WBOTW0): o "-wcam"
-- digitado no oficial troca direto no patch, sem o Lua saber; assim o botao nunca faz o contrario do que diz.
-- WBOT_WCAM e global para sobreviver ao -wbotr.
WBOT_WCAM = WBOT_WCAM or false
function WBOT_CameraDesenha()
	local bt = WBOT_Filho("btAbaCam")
	if bt then bt:SetText(WBOT_WCAM and "Camera: ON" or "Camera") end
end

function WBOT_CameraLivre()
	if WBOT_FORM_OBJ == nil then   -- Nimbus (so o oficial carrega a janela por WBOT_FORM_OBJ)
		uiClientMsg("WBOT: the camera is already free in this client.", true)
		return
	end
	WBOT_WCAM = not WBOT_WCAM
	pcall(uiSendTestEvent, WBOT_WCAM and "WBOTW1" or "WBOTW0")
	if WBOT_WCAM then
		uiClientMsg("WBOT: free camera ON (scroll without limit). Click Camera again to switch it off.", true)
	else
		uiClientMsg("WBOT: free camera OFF (normal limits).", true)
	end
	WBOT_CameraDesenha()
end

function WBOT_Comando(msg)
	if msg == "-interface" then INTERFACE_Aplicar(); return true end
	if msg == "-interface2" then WBOT_Interface2Aplicar(); return true end   -- v2.34
	if msg == "-wcam" then WBOT_CameraLivre(); return true end   -- v2.46
	if msg == "-wbotr" and WBOT_FORM_OBJ ~= nil then uiSendTestEvent("WBOTR"); return true end   -- v2.55
	if msg == "-wbotlog" then WBOT_LogComando(); return true end   -- v1.58
	if msg == "-wbotmail" then WBOT_BolsaTesteMail(); return true end   -- v2.110: abrir o correio longe do NPC (teste)
	if msg == "-wbotmapa" or msg == "-wbotmap" then WBOT_MapaComando(); return true end   -- v1.134
	if WBOT_AstarComando(msg) then return true end   -- v2.212: -wir x y / -wastar
	if msg ~= "-wbot" and msg ~= "-bot" then return false end
	if not WBOT_PodeUsar() then return false end   -- jogador comum: segue como texto normal
	if WBOT_Form() == nil then return false end      -- oficial com o Lua carregado so pelo -interface: o patch carrega a janela
	WBOT_Alternar()
	return true
end

if WBOT_ChatEmbrulho then WBOT_EMBRULHOS[WBOT_ChatEmbrulho] = true end   -- o da carga anterior  --@carga-anterior: le o valor deixado pela carga anterior (-wbotr)

function WBOT_EhEmbrulho(f)
	if f == nil then return false end
	if WBOT_EMBRULHOS[f] then return true end
	if type(f) ~= "function" or debug == nil or debug.getinfo == nil then return false end
	local ok, info = pcall(debug.getinfo, f, "S")
	local src = ok and info and info.source
	if type(src) == "string" and string.find(string.lower(src), "frm_wbot", 1, true) then
		WBOT_EMBRULHOS[f] = true
		return true
	end
	return false
end

-- o original guardado e um embrulho (client que fez varios -wbotr com a v1.31 ou anterior): recarrega o chat do jogo
function WBOT_ConsertarChat()
	if WBOT.chatConsertado then return false end
	WBOT.chatConsertado = true
	WBOT_ChatOriginal = nil
	if uiInterfaceEnsureSettings then pcall(uiInterfaceEnsureSettings) end
	local atual = layWorld_wtLayerChatEx_frmChatInput_ebInput_OnUpdateText
	if atual ~= nil and not WBOT_EhEmbrulho(atual) then
		WBOT_ChatOriginal = atual
		layWorld_wtLayerChatEx_frmChatInput_ebInput_OnUpdateText = WBOT_ChatEmbrulho
		return true
	end
	return false
end

function WBOT_ChatEmbrulho(self)
	local msg = self and self:getText()
	if msg ~= nil and WBOT_Comando(msg) then
		self:RemoveAllLines()
		return
	end
	local orig = WBOT_ChatOriginal
	if orig == nil or WBOT_EhEmbrulho(orig) then
		if WBOT_ConsertarChat() then
			uiClientMsg("WBOT: chat repaired, send the message again.", true)
		else
			uiClientMsg("WBOT: chat hook lost, reopen the client (or type -interface).", true)
		end
		return
	end
	local r = orig(self)                 -- sem chamada de cauda
	return r
end
WBOT_EMBRULHOS[WBOT_ChatEmbrulho] = true

function WBOT_InstalarChat()
	local atual = layWorld_wtLayerChatEx_frmChatInput_ebInput_OnUpdateText
	if atual ~= nil and atual ~= WBOT_ChatEmbrulho then
		if not WBOT_EhEmbrulho(atual) then WBOT_ChatOriginal = atual end
		layWorld_wtLayerChatEx_frmChatInput_ebInput_OnUpdateText = WBOT_ChatEmbrulho
	end
end
