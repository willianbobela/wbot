-- WBOT: botao oficial "Re-Login" do menu System (v2.185, so client oficial 6403).
-- O jogo deixou o botao btReturnSelectCharacter escondido e ele so mostra "request new version". O WBOT.bat carrega
-- frm_wbot_sys.xml ao entrar no jogo; aqui o botao aparece e passa a fazer o Re-Login: "WBOTG" chama a rotina de
-- conexao perdida do proprio jogo (limpa o mundo, fecha a conexao, mostra "Connection interrupted"), o OK dessa caixa
-- vai a tela de login (em vez de fechar o client) e o WBOT.bat entra de novo com a senha salva e para na selecao de
-- personagem. Globais WSYS_* (sem o resto do WBOT).
WSYS = WSYS or {t = 0, prox = 0}
WSYS_ENTRADAS = (WSYS_ENTRADAS or 0) + 1      -- v2.283: o jogo carrega este arquivo a cada entrada no mundo (memoria de time)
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
	pcall(WSYS_Recarga)
	pcall(WSYS_Chegou)
	WSYS.self = self
	local ok, e = pcall(WSYS_Cartao)
	if not ok and WSYS.erroCartao == nil then
		WSYS.erroCartao = tostring(e)
		if WCONTA_Log then pcall(WCONTA_Log, "character card error: " .. WSYS.erroCartao) end
	end
end

-- v2.262 (print do usuario: cartao do Char40 vazio; ele jogou a tarde sem carregar o WBOT): com o WBOT fechado quem grava
-- o cartao e daqui, com o mesmo codigo (ui/frm_wbot_grava.lua = src/56_cartao.lua) num ambiente proprio: as globais WBOT*
-- do jogo continuam nil e o -wbot carrega como sempre. Com o WBOT aberto, ele mesmo grava.
function WSYS_CartaoTime()
	local T = {membros = {}, temTime = false}
	local ok, nome, party = pcall(uiGetMyInfo, "Role")
	local ok2, nivel = pcall(uiGetMyInfo, "Exp")
	local G = getfenv(0)
	local function classe(p)
		for _, c in ipairs({{"EV_PARTY_BH", "fada", "Fairy"}, {"EV_PARTY_EM", "mago", "Wizard"}, {"EV_PARTY_FM", "monge", "Monk"},
				{"EV_PARTY_QC", "assassino", "Assassin"}, {"EV_PARTY_XQ", "tamer", "Tamer"}}) do
			if p ~= nil and G[c[1]] == p then return c[2], c[3] end
		end
		return nil, "?"
	end
	local ch, cn = classe(ok and party or nil)
	T.eu = {nome = ok and nome or "?", nivel = ok2 and tonumber(nivel) or nil, chave = ch, classe = cn}
	for i = 1, 4 do
		local okM, _, _, cap, _, _, _, mn, lv, mp = pcall(uiTeamGetMemberInfo, i)
		if okM and mn ~= nil and tostring(mn) ~= "" then
			local _, c2 = classe(mp)
			table.insert(T.membros, {nome = tostring(mn), nivel = tonumber(lv), classe = c2, lider = cap == true or (type(cap) == "number" and cap ~= 0)})
			T.temTime = true
		end
	end
	return T
end

function WSYS_Cartao()
	if WBOT_CartaoTick ~= nil then WSYS.card = nil; return end      -- o WBOT esta carregado: ele grava
	if WSYS.t < (WSYS.cardProx or 0) or io == nil or setfenv == nil or loadfile == nil then return end
	WSYS.cardProx = WSYS.t + 5
	local okL, lay = pcall(uiGetglobal, "laySelectChar")
	if okL and lay and lay:getVisible() then WSYS.cardDesde = nil; return end
	local ok, eu = pcall(uiGetMyInfo, "Role")
	if not ok or type(eu) ~= "string" or eu == "" then WSYS.cardDesde = nil; return end
	pcall(WSYS_Mundo, eu)
	WSYS.cardDesde = WSYS.cardDesde or WSYS.t
	if WSYS.t - WSYS.cardDesde < 9 then return end          -- deixa o personagem carregar
	local E = WSYS.card
	if E == nil then
		if WSYS.cardFalhou then return end
		local dir = WCONTA_DIR or WLOGIN_DIR or "ui/"
		local f, erro = loadfile(dir .. "frm_wbot_grava.lua")
		if f == nil then WSYS.cardFalhou = true; error(erro or "frm_wbot_grava.lua not found") end
		local G = getfenv(0)
		E = {WBOT = {}, WBOT_CFG_DIR = dir}
		E._G = E
		setmetatable(E, {__index = G})
		E.WBOT_CfgNome = function()
			local ok2, n = pcall(uiGetMyInfo, "Role")
			if ok2 and n ~= nil and n ~= "" then return tostring(n) end
			return nil
		end
		E.WBOT_BestMundoNome = function()
			local w = WLOGIN_MUNDO_ATUAL
			if (w == nil or w == "") and uiGetConfigureEntry then
				local ok2, v = pcall(uiGetConfigureEntry, "User", "LastLoginServer")
				if ok2 then w = v end
			end
			return tostring(w or "")
		end
		E.WBOT_EncantandoEu = function() return false end
		E.WBOT_PainelAvisos = function() return "" end
		E.WBOT_BestCaveAqui = function() return nil end
		E.WBOT_BestAreaAqui = function() return "?" end
		E.WBOT_Posicao = function()
			local c, x, y = uiWorldMap_GetSelfCurSceneInfo()
			if c == nil or x == nil or y == nil then return nil end
			return c, x, y
		end
		E.WBOT_Filho = function(n) return SAPI.GetChild(WSYS.self, n) end
		E.WBOT_Log = function(t) if WCONTA_Log then WCONTA_Log(t) end end
		setfenv(f, E)
		f()
		WSYS.card = E
	end
	E.WBOT.time = WSYS_CartaoTime()
	E.WBOT_CartaoTick(WSYS.t)
end

-- v2.233: entrou no mundo pelo WBOT.bat (volta da queda) ou pelo Auto enter: 3 s com o nome do personagem conhecido =
-- liga o bot como estava / da o Start marcado (WLOGIN_Chegou, frm_wbot_fila.lua)
function WSYS_Chegou()
	-- v3.7: login na mao tambem passa por aqui, uma vez por entrada (time do painel)
	if WLOGIN_Chegou == nil or (WLOGIN_REATIVAR == nil and WLOGIN_ALVO == nil and WSYS.chegou == WSYS_ENTRADAS) then WSYS.desde = nil; return end
	local ok, lay = pcall(uiGetglobal, "laySelectChar")
	if ok and lay and WLOGIN_Visivel(lay) then WSYS.desde = nil; return end      -- ainda na tela de personagens
	local ok2, eu = pcall(uiGetMyInfo, "Role")
	if not ok2 or type(eu) ~= "string" or eu == "" then WSYS.desde = nil; return end
	WSYS.desde = WSYS.desde or WSYS.t
	if WSYS.t - WSYS.desde < 3 then return end
	WSYS.desde, WSYS.chegou = nil, WSYS_ENTRADAS
	WLOGIN_Chegou(eu)
end

-- v3.6: "Reload bot" do painel com o WBOT fechado neste client: carrega (com ele aberto quem atende e o WBOT_RecargaPedida)
function WSYS_RecargaLer(arq)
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

-- v3.8: login na mao: o mundo vem do titulo da janela (wbot_no_jogo.txt, WBOT.bat), como o WBOT_MundoAchar do 00_base
function WSYS_Mundo(eu)
	if (WLOGIN_MUNDO_ATUAL ~= nil and WLOGIN_MUNDO_ATUAL ~= "") or WSYS.t < (WSYS.mundoProx or 0) or not (os and os.time) then return end
	WSYS.mundoProx = WSYS.t + 2
	local ok, f = pcall(io.open, (WCONTA_DIR or "ui/") .. "wbot_no_jogo.txt", "r")
	if not ok or f == nil then return end
	local vale, ficha, nome, n = false, nil, nil, 0
	for l in f:lines() do
		local _, _, t = string.find(l, "^H\t(%d+)")
		if t then vale = math.abs(os.time() - tonumber(t)) < 30 end
		local _, _, a, b, c = string.find(l, "^F\t([^\t]*)\t([^\t]*)\t([^\t\r]+)")
		if a and b == eu then
			if a ~= "" and WCONTA and a == WCONTA.ficha then ficha = c end
			nome, n = c, n + 1
		end
	end
	f:close()
	if vale then WLOGIN_MUNDO_ATUAL = ficha or (n == 1 and nome) or nil end
end

function WSYS_Recarga()
	if WBOT_Tick ~= nil or io == nil or io.open == nil then return end
	local ok, eu = pcall(uiGetMyInfo, "Role")
	if not ok or type(eu) ~= "string" or eu == "" then return end
	WSYS_Mundo(eu)
	local w = WLOGIN_MUNDO_ATUAL
	local sfx = (w and w ~= "" and WLOGIN_MundoChave) and ("@" .. WLOGIN_MundoChave(w)) or ""
	if WSYS_RecargaLer((WCONTA_DIR or "ui/") .. "wbot_recarga_" .. eu .. sfx .. ".txt") then pcall(uiSendTestEvent, "WBOTR") end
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
