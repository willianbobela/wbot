-- WBOT modulo 51_act: Botoes na aba Act da janela C.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- ===== v1.130: botoes na aba Act da janela C (layWorld.frmAllEx.frmAction): "WBOT" (icone do Normal Attack, igual ao
-- -wbot) e "Reload WBOT" (espiral azul, igual ao -wbotr). O WBOT nao consegue criar widget DENTRO da janela do jogo:
-- frmWBotAct e uma janelinha propria (irma da frmWBot) que o tick poe logo depois do ultimo botao da aba (btNormalN)
-- enquanto a aba Act esta aberta, e traz para a frente quando a aba abre, quando a janela C anda ou com o mouse em cima.
-- Aparece depois que o WBOT foi carregado uma vez (-wbot) no client.
WBOT_ACT_X, WBOT_ACT_Y = 245, 39    -- sem os btNormalN (posicao do 7o botao na aba)

function WBOT_Act()
	local f = WBOT_Form()
	local p = f and SAPI.GetParent(f)
	local a = p and SAPI.GetChild(p, "frmWBotAct")
	if a == nil then a = uiGetglobal("layWorld.frmWBotAct") end
	return a
end

function WBOT_ActTick()
	local agora = WBOT_Agora()
	if agora < (WBOT.actProx or 0) then return end
	WBOT.actProx = agora + 0.1
	local a = WBOT_Act()
	if a == nil then return end
	-- depois do -wbotr: a janelinha da carga anterior fica parada na tela; esconde
	if WBOT_ACT_ULT and SAPI.Equal and not SAPI.Equal(WBOT_ACT_ULT, a) then pcall(WBOT_ACT_ULT.Hide, WBOT_ACT_ULT) end
	WBOT_ACT_ULT = a
	local c = uiGetglobal("layWorld.frmAllEx")
	local fa = c and SAPI.GetChild(c, "frmAction")
	if fa == nil or not c:getVisible() or not fa:getVisible() then
		if a:getVisible() then a:Hide() end
		WBOT.actPos = nil
		return
	end
	if not WBOT.actIcone then
		WBOT.actIcone = true
		local b1, b2 = SAPI.GetChild(a, "btActWbot"), SAPI.GetChild(a, "btActWbotr")
		if b1 then pcall(b1.SetNormalImage, b1, SAPI.GetImage("ic_action_attack", 2, 2, -2, -2)) end
		if b2 then pcall(b2.SetNormalImage, b2, SAPI.GetImage("ic_buff_coma", 2, 2, -2, -2)) end
	end
	local ax, ay = uiGetWidgetRect(fa)
	if ax == nil then return end
	local tx, ty = ax + WBOT_ACT_X, ay + WBOT_ACT_Y
	for i = 1, 12 do
		local ok, b = pcall(SAPI.GetChild, fa, "btNormal" .. i)
		if ok and b and b:getVisible() then
			local bx, by = uiGetWidgetRect(b)
			if bx then tx, ty = bx + 38, by end
		end
	end
	local trazer = false
	if not a:getVisible() then trazer = true end
	local pos = tx .. "," .. ty
	if WBOT.actPos ~= pos then trazer = true end    -- abriu agora ou a janela C andou
	WBOT.actPos = pos
	if trazer then
		pcall(a.ShowAndFocus, a)
		if not a:getVisible() then a:Show() end
	end
	local x, y = uiGetWidgetRect(a)
	if x and (x ~= tx or y ~= ty) and a.MoveTo_Offset then pcall(a.MoveTo_Offset, a, tx - x, ty - y) end
	-- mouse em cima (a janela C pode ter ficado na frente depois de um clique nela)
	local mx, my = uiGetMousePosition()
	if mx and mx >= tx and mx <= tx + 72 and my >= ty and my <= ty + 34 and agora >= (WBOT.actFoco or 0) then
		WBOT.actFoco = agora + 0.5
		pcall(a.ShowAndFocus, a)
	end
end

function WBOT_ActAbrir()
	WBOT_Alternar()
end

-- igual a digitar -wbotr: no oficial o desvio do chat (wbot_client.py) recarrega a janela e o Lua do disco; no Nimbus
-- (ui.xml) so o Lua, por dofile
function WBOT_ActRecarregar()
	local fj = WBOT_Form()
	WBOT_REABRIR = (fj ~= nil and fj:getVisible() == true) or nil   -- v3.15: janela aberta continua aberta
	if WBOT_FORM_OBJ == nil then
		local ok, err = pcall(dofile, WBOT_CFG_DIR .. "frm_wbot.lua")
		uiClientMsg(ok and ("WBOT reloaded (v" .. tostring(WBOT_VERSAO) .. ")") or ("WBOT: " .. tostring(err)), true)
		return
	end
	-- v2.55: oficial = o patch recarrega pelo uiSendTestEvent("WBOTR") (o chat nao tem mais desvio nativo:
	-- desvio no chat do client 6403 derrubava a conexao a cada mensagem)
	WBOT.recarga = WBOT_Agora() + 2.5   -- v2.243: nao recarregou (WBOT.bat antigo): WBOT_RecargaTick
	uiSendTestEvent("WBOTR")
end

-- v2.243: este Lua ainda esta vivo 2,5 s depois do pedido = o patch nao recarregou: carrega so o Lua, na mesma janela
function WBOT_RecargaTick(agora)
	if WBOT.recarga == nil then return end
	-- v3.15: o desenho foi reaplicado (a janela que estava aberta sumiu) e este Lua continua vivo: nao espera mais
	local fj = WBOT_REABRIR and WBOT_Form()
	if agora < WBOT.recarga and not (fj and not fj:getVisible()) then return end
	WBOT.recarga = nil
	WBOT_Log("LOAD the patch did not reload: loading the Lua again")
	local ok, err = pcall(dofile, WBOT_CFG_DIR .. "frm_wbot.lua")
	if not ok then
		WBOT_ORDEM_RELIGAR = nil
		WBOT_Log("LOAD reload failed: " .. tostring(err))
	end
	uiClientMsg(ok and "WBOT reloaded" or "WBOT: could not reload, run WBOT.bat again", true)
end

-- v3.6: botao "Reload bot" do painel de times: ui/wbot_recarga_<nome>.txt = "hora<TAB>espera". Igual ao -wbotr: bot
-- ligado volta ligado, parado volta parado
function WBOT_RecargaPedida()
	if WBOT.relogio < (WBOT.proxRecPed or 0) or WBOT.recarga then return false end
	WBOT.proxRecPed = WBOT.relogio + 1
	local eu = uiGetMyInfo and uiGetMyInfo("Role") or ""
	if eu == "" or not (io and io.open and os and os.time) then return false end
	local arq = WBOT_CFG_DIR .. "wbot_recarga_" .. eu .. WBOT_MundoSufixo() .. ".txt"
	local ok, f = pcall(io.open, arq, "r")
	if not ok or f == nil then return false end
	local l = f:read("*l") or ""
	f:close()
	local _, _, t, d = string.find(l, "^(%d+)\t(%d+)")
	if t == nil then return false end
	local passou = os.time() - tonumber(t)
	if passou >= 0 and passou < tonumber(d) then return false end      -- um client por vez
	if not (os.remove and os.remove(arq)) then
		f = io.open(arq, "w")
		if f then f:close() end
	end
	return passou >= 0 and passou < 60
end
