-- WBOT modulo 35_relogin: v2.185 Re-Login e reconectar na queda dentro do jogo (so client oficial 6403).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)
-- O trabalho e do WBOT.bat (ferramentas/inlay/wbot_client.py montar_jogo + wbot_login.py): na queda dentro do jogo o
-- OK da caixa "Connection interrupted" vai a tela de login (antes fechava o client) e o WBOT.bat entra de novo com a
-- senha salva, no mesmo mundo e personagem. O botao "Re-Login" (menu System, fila/frm_wbot_sys.lua, e aqui) faz o
-- mesmo e para na selecao de personagem. Opcao do PC (todos os personagens): ui/wbot_reconectar.txt "1"/"0"
-- (sem arquivo = ligado).

function WBOT_ReconArq()
	return (WBOT_CFG_DIR or "ui/") .. "wbot_reconectar.txt"
end

function WBOT_ReconLigado()
	if io == nil or io.open == nil then return true end
	local ok, f = pcall(io.open, WBOT_ReconArq(), "r")
	if not ok or f == nil then return true end
	local l = f:read("*l")
	f:close()
	return l == nil or string.sub(l, 1, 1) ~= "0"
end

function WBOT_ReconDesenha()
	local cb = WBOT_Filho("cbRecon")
	if cb then cb:SetChecked(WBOT_ReconLigado()) end
end

function WBOT_ReconClique(cb)
	local liga = cb and cb:getChecked() == true
	if io and io.open then
		local ok, f = pcall(io.open, WBOT_ReconArq(), "w")
		if ok and f then f:write(liga and "1\n" or "0\n"); f:close() end
	end
	local l = WBOT_Filho("lbReSt")
	if l then
		l:SetText(liga and "On: the WBOT.bat logs in again after a drop." or "Off: a drop closes the client (game default).")
	end
end

function WBOT_ReloginClique()
	local l = WBOT_Filho("lbReSt")
	if WBOT_FORM_OBJ == nil then
		if l then l:SetText("Official client only.") end
		return
	end
	if l then l:SetText("Re-Login: going to the login screen...") end
	if WSYS_Relogin then
		WSYS_Relogin()
	else
		pcall(uiSendTestEvent, "WBOTG")
	end
end
