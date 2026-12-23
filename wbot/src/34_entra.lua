-- WBOT modulo 34_entra: v2.77 entrar sozinho depois da fila do login (a tela de personagens fica em fila/frm_wbot_fila.lua).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)
-- WBotEntra = "1": personagem marcado; WBotEntraT = quando jogou por ultimo (desempate entre marcados da mesma conta);
-- WBotEntraStart = "1": depois de entrar pela fila, abre o WBOT e da Start (desligado por padrao).

WBOT_ENTRA_START = 5      -- s no mundo antes do Start

function WBOT_EntraDesenha()
	local a, b = WBOT_Filho("cbEntra"), WBOT_Filho("cbEntraStart")
	if a then a:SetChecked(WBOT_GetCfg("WBotEntra") == "1") end
	if b then b:SetChecked(WBOT_GetCfg("WBotEntraStart") == "1") end
end

function WBOT_EntraClique()
	local a, b = WBOT_Filho("cbEntra"), WBOT_Filho("cbEntraStart")
	if a == nil or b == nil then return end
	if WBOT_FORM_OBJ == nil then       -- Nimbus: sem o gancho da fila
		uiClientMsg("WBOT: auto enter only works in the official client.", true)
		WBOT_EntraDesenha()
		return
	end
	WBOT_SetCfg("WBotEntra", (a:getChecked() == true) and "1" or "0")
	WBOT_SetCfg("WBotEntraStart", (b:getChecked() == true) and "1" or "0")
	if b:getChecked() == true and WLOGIN_MUNDO_ATUAL then WBOT_SetCfg("WBotEntraMundo", WLOGIN_MUNDO_ATUAL) end
end

function WBOT_EntraTick(agora)
	local eu = WBOT_CfgNome()
	if eu == nil then return end
	if WBOT.entraDono ~= eu then
		WBOT.entraDono, WBOT.entraDesde = eu, agora
		if WBOT_GetCfg("WBotEntra") == "1" and os and os.time then WBOT_SetCfg("WBotEntraT", tostring(os.time())) end
	end
	-- v2.184: mundo do personagem (o cfg e por nome): gravado ao marcar "then open WBOT and Start" e, se vazio, com o bot
	-- ligado. O Start automatico depois do login so vale nesse mundo.
	if WLOGIN_MUNDO_ATUAL and WBOT.ligado and (WBOT_GetCfg("WBotEntraMundo") or "") == "" then
		WBOT_SetCfg("WBotEntraMundo", WLOGIN_MUNDO_ATUAL)
	end
	if WBOT_ENTRA_PEDIDO == nil or agora - WBOT.entraDesde < WBOT_ENTRA_START then return end
	local nome = WBOT_ENTRA_PEDIDO
	WBOT_ENTRA_PEDIDO = nil                 -- uma vez so
	if nome ~= eu or WBOT.ligado then return end
	WBOT_LigarDesligar()
end
