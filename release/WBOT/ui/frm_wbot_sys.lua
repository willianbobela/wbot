-- WBOT: botao oficial "Re-Login" do menu System (v2.185, so client oficial 6403).
-- O jogo deixou o botao btReturnSelectCharacter escondido e ele so mostra "request new version". O WBOT.bat carrega
-- frm_wbot_sys.xml ao entrar no jogo; aqui o botao aparece e passa a fazer o Re-Login: "WBOTG" chama a rotina de
-- conexao perdida do proprio jogo (limpa o mundo, fecha a conexao, mostra "Connection interrupted"), o OK dessa caixa
-- vai a tela de login (em vez de fechar o client) e o WBOT.bat entra de novo com a senha salva e para na selecao de
-- personagem. Globais WSYS_* (sem o resto do WBOT).
WSYS = WSYS or {t = 0, prox = 0}
-- funcao original do jogo, guardada uma vez (um dofile de novo nao guarda o embrulho antigo como original)
if WSYS_MSG_REAL == nil and type(uiClientMsg) == "function" then WSYS_MSG_REAL = uiClientMsg end

function WSYS_Relogin()
	local m = uiGetglobal("layWorld.frmSystemMenuEx")
	if m then pcall(function() m:Hide() end) end
	WSYS.pediu = WSYS.t
	pcall(uiSendTestEvent, "WBOTG")
end

function WSYS_Botao(self)
	WSYS_Relogin()
end

-- o XML do oficial pode chamar o uiClientMsg direto (como o do Nimbus): a mensagem do botao vira o Re-Login
function WSYS_Msg(txt, a, b, c)
	if txt == "request new version" then
		WSYS_Relogin()
		return
	end
	if WSYS_MSG_REAL then return WSYS_MSG_REAL(txt, a, b, c) end
end

function WSYS_Tick(self, delta)
	WSYS.t = WSYS.t + (tonumber(delta) or 0) / 1000
	if WSYS.t < WSYS.prox then return end
	WSYS.prox = WSYS.t + 0.5
	local b = uiGetglobal("layWorld.frmSystemMenuEx.btReturnSelectCharacter")
	if b and not b:getVisible() then pcall(function() b:Show() end) end
	if layWorld_frmSystemMenuEx_btReturnSelectCharacter_OnLClick ~= WSYS_Botao then
		layWorld_frmSystemMenuEx_btReturnSelectCharacter_OnLClick = WSYS_Botao
	end
	if WSYS_MSG_REAL and uiClientMsg ~= WSYS_Msg then uiClientMsg = WSYS_Msg end
	pcall(WSYS_Hell)
	pcall(WSYS_Chegou)
end

-- v2.233: entrou no mundo pelo WBOT.bat (volta da queda) ou pelo Auto enter: 3 s com o nome do personagem conhecido =
-- liga o bot como estava / da o Start marcado (WLOGIN_Chegou, frm_wbot_fila.lua)
function WSYS_Chegou()
	if WLOGIN_Chegou == nil or (WLOGIN_REATIVAR == nil and WLOGIN_ALVO == nil) then WSYS.desde = nil; return end
	local ok, lay = pcall(uiGetglobal, "laySelectChar")
	if ok and lay and WLOGIN_Visivel(lay) then WSYS.desde = nil; return end      -- ainda na tela de personagens
	local ok2, eu = pcall(uiGetMyInfo, "Role")
	if not ok2 or type(eu) ~= "string" or eu == "" then WSYS.desde = nil; return end
	WSYS.desde = WSYS.desde or WSYS.t
	if WSYS.t - WSYS.desde < 3 then return end
	WSYS.desde = nil
	WLOGIN_Chegou(eu)
end

-- v2.205 (aba Hell Print): client aberto pelo "+ Open" do Damage (papel hell/coleta em ui/wbot_papel_<ficha>.txt,
-- gravado pelo WBOT.bat) carrega o WBOT sozinho; o WBOT liga o bot e segue o papel
function WSYS_Hell()
	if WBOT_Tick ~= nil or WCONTA == nil or WCONTA.ficha == nil or io == nil or io.open == nil then return end
	if WSYS.t < (WSYS.hellProx or 0) then return end
	WSYS.hellProx = WSYS.t + 3
	local ok, f = pcall(io.open, (WCONTA_DIR or "ui/") .. "wbot_papel_" .. WCONTA.ficha .. ".txt", "r")
	if not ok or f == nil then return end
	local l = f:read("*l") or ""
	f:close()
	if (string.find(l, "^hell\t") or string.find(l, "^coleta\t")) and WSYS.t >= (WSYS.hellCarga or 0) then
		WSYS.hellCarga = WSYS.t + 30
		pcall(uiSendTestEvent, "WBOTR")
	end
end
