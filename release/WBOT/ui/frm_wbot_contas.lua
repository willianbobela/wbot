-- WBOT v2.180: login automatico do client oficial 6403 (lado do client). Refeito do zero a pedido do usuario.
-- Carregado pelo gancho da tela de login (wbot_client.py, montar_login) dentro do layLogin e pelo gancho da tela de
-- personagens (frm_wbot_mundo.xml), sem o resto do WBOT. Roda no Lua 5.0 do jogo (sem #, %, goto).
--
-- A senha NAO e mais digitada. O WBOT.bat poe a senha salva na memoria do client e o comando nativo "WBOTJ<f>" a entrega
-- ao script de protecao do login por dentro do client (sem teclado, sem clique, sem janela na frente), com f = 1 apertando
-- o OK. O motivo e o protocolo estao no comeco do ferramentas/inlay/wbot_login.py.
--
-- Secoes: 1 estado | 2 utilidades | 3 mensagens (WBOT.bat) | 4 contas e senhas | 5 login | 6 lista Accounts (tela)
--         7 tela de personagens (mundos)

-- ===================================================================================================== 1. estado
WCONTA_VERSAO = "3.30"     -- trocado pelo publicar.py
WCONTA_N = 10               -- contas por pagina
WCONTA_RELER = 1            -- s entre leituras dos arquivos da lista
WCONTA_MARGEM = 8           -- px entre o quadro de login e a lista
WCONTA_AVISO = 0.5          -- s entre os avisos de presenca ao WBOT.bat
WCONTA_ENVIO = 0.25         -- s entre duas mensagens pela memoria (o WBOT.bat le a cada 0,1 s; o texto e um so)
WCONTA_ESPERA_BAT = 15      -- s esperando o WBOT.bat responder ao pedido de senha
WCONTA_CONFERE = 1          -- s depois do WBOTJ0 para conferir os asteriscos
WCONTA_REFAZ = 2            -- vezes que pede a senha de novo se o campo nao ficou com o tamanho certo
WCONTA_LINHAS_ARQ = 8       -- linhas guardadas no arquivo de pedidos

WCONTA = WCONTA or {}
local function WCONTA_Padrao(k, v) if WCONTA[k] == nil then WCONTA[k] = v end end
WCONTA_Padrao("t", 0)
WCONTA_Padrao("pag", 0)
WCONTA_Padrao("proxLer", 0)
WCONTA_Padrao("lista", {})
WCONTA_Padrao("on", {})
WCONTA_Padrao("senhas", {})
WCONTA_Padrao("min", true)
WCONTA_Padrao("proxAviso", 0)
WCONTA_Padrao("saida", {})        -- mensagens pela memoria esperando a vez: {texto, contador}
WCONTA_Padrao("proxEnvio", 0)
WCONTA_Padrao("lqSeq", 0)         -- seq dos pedidos (arquivo wbot_lq_<ficha>.txt)
WCONTA_Padrao("lqLinhas", {})
WCONTA_Padrao("rSeq", -1)         -- maior seq de resposta ja tratada (arquivo wbot_r_<ficha>.txt)
WCONTA_Padrao("pwTinha", false)
if WCONTA.ficha == nil then
	WCONTA.ficha = string.sub(string.gsub(tostring({}), "[^%w]", ""), -10) .. math.mod(os.time(), 100000)
end

-- ================================================================================================= 2. utilidades
function WCONTA_Visivel(w)
	if w == nil then return false end
	local ok, v = pcall(function() return w:getVisible() end)
	return ok and v == true
end

function WCONTA_Mostrar(w, sim)
	if w == nil then return end
	if sim and not WCONTA_Visivel(w) then w:Show()
	elseif not sim and WCONTA_Visivel(w) then w:Hide() end
end

function WCONTA_Texto(w)
	if w == nil then return "" end
	local ok, v = pcall(function() return w:getText() end)
	if ok and type(v) == "string" then return v end
	return ""
end

function WCONTA_PorTexto(w, txt)
	if w then pcall(function() w:SetText(txt) end) end
end

function WCONTA_Marcado(cb)
	local ok, v = pcall(function() return cb:getChecked() end)
	return ok and v == true
end

function WCONTA_Linhas(nome)
	local r = {}
	local ok, f = pcall(io.open, (WCONTA_DIR or "ui/") .. nome, "r")
	if not ok or not f then return r end
	for linha in f:lines() do
		linha = string.gsub(linha, "[\r\n]", "")
		linha = string.gsub(linha, "^%s+", "")
		linha = string.gsub(linha, "%s+$", "")
		if linha ~= "" then table.insert(r, linha) end
	end
	f:close()
	return r
end

function WCONTA_Gravar(nome, linhas, modo)
	local ok, f = pcall(io.open, (WCONTA_DIR or "ui/") .. nome, modo or "w")
	if not ok or not f then return false end
	for _, l in ipairs(linhas) do f:write(l .. "\n") end
	f:close()
	return true
end

function WCONTA_Campos(l)
	local p = {}
	for c in string.gfind(l .. "\t", "([^\t]*)\t") do table.insert(p, c) end
	return p
end

function WCONTA_Campo(nome)
	local ok, w = pcall(uiGetglobal, "layLogin.frmLogin." .. nome)
	if ok then return w end
	return nil
end

function WCONTA_Centro(w)
	if w == nil then return nil end
	local x, y, lw, lh = uiGetWidgetRect(w)
	if x == nil or lw == nil then return nil end
	return math.floor(x + lw / 2), math.floor(y + (lh or 0) / 2)
end

function WCONTA_Dica(txt, s)
	WCONTA.dica, WCONTA.dicaAte = txt, WCONTA.t + (s or 8)
	if WCONTA.self then WCONTA_Desenhar(WCONTA.self) end
end

function WCONTA_ContaDoCampo()
	return string.gsub(WCONTA_Texto(WCONTA_Campo("edtUsername")), "[%s\t]", "")
end

-- ======================================================================================== 3. mensagens (WBOT.bat)
-- Pela memoria do client vai um texto por vez ("WBOTE<texto>" + "WBOT<contador>"): duas mensagens seguidas apagavam a
-- primeira antes de o WBOT.bat ler. Tudo que usa o texto passa por esta fila, uma a cada WCONTA_ENVIO s.
function WCONTA_Enviar(texto, contador, unico)
	if unico then        -- aviso de presenca: so o mais novo vale
		for i = table.getn(WCONTA.saida), 1, -1 do
			if WCONTA.saida[i][3] == unico then table.remove(WCONTA.saida, i) end
		end
	end
	table.insert(WCONTA.saida, {texto, contador, unico})
end

function WCONTA_EnvioTick()
	if WCONTA.t < WCONTA.proxEnvio or table.getn(WCONTA.saida) == 0 then return end
	local m = table.remove(WCONTA.saida, 1)
	pcall(uiSendTestEvent, "WBOTE" .. m[1])
	pcall(uiSendTestEvent, "WBOT" .. m[2])
	WCONTA.proxEnvio = WCONTA.t + WCONTA_ENVIO
end

-- pedidos ao WBOT.bat por arquivo (nao se perdem): wbot_lq_<ficha>.txt, ultimas WCONTA_LINHAS_ARQ linhas
function WCONTA_Pedir(...)
	WCONTA.lqSeq = WCONTA.lqSeq + 1
	local l = tostring(WCONTA.lqSeq)
	for i = 1, table.getn(arg) do l = l .. "\t" .. tostring(arg[i]) end
	table.insert(WCONTA.lqLinhas, l)
	while table.getn(WCONTA.lqLinhas) > WCONTA_LINHAS_ARQ do table.remove(WCONTA.lqLinhas, 1) end
	WCONTA_Gravar("wbot_lq_" .. WCONTA.ficha .. ".txt", WCONTA.lqLinhas)
end

-- v2.181: o que o client ve vai para o log do WBOT.bat (ui/wbot_ajudante.txt, linhas "[game]")
function WCONTA_Log(txt)
	WCONTA_Pedir("log", (string.gsub(tostring(txt), "%c", " ")))
end

-- respostas do WBOT.bat: wbot_r_<ficha>.txt, linhas "seq\tcomando\t...". Cada uma e tratada uma vez; o que so vale
-- numa tela fica guardado ate a tela certa (WCONTA.pend / WMUNDO.pend)
function WCONTA_Respostas(mundo)
	local novas = {}
	for _, l in ipairs(WCONTA_Linhas("wbot_r_" .. WCONTA.ficha .. ".txt")) do
		local p = WCONTA_Campos(l)
		local s = tonumber(p[1])
		if s and s > WCONTA.rSeq then table.insert(novas, {s, p}) end
	end
	table.sort(novas, function(a, b) return a[1] < b[1] end)
	for _, n in ipairs(novas) do
		WCONTA.rSeq = n[1]
		local p = n[2]
		local cmd = p[2]
		if cmd == "cartao" then WCARTAO_RESP = p end    -- v2.258: quem vai logar (frm_wbot_cartao.lua)
		-- v2.272: servidor de login fora do ar: o WBOT.bat espera ele voltar e entra sozinho
		if cmd == "fora" then
			local txt = (p[3] == "internet") and "No internet: waiting..." or "Server offline: waiting..."
			if mundo then
				WMUNDO.msgFora, WMUNDO.msgAte = "WBOT: " .. txt, WMUNDO.t + 65
			else
				WCONTA_Dica(txt, 65)
			end
		end
		if cmd == "senha" or cmd == "entrar" or cmd == "semsenha" then
			WCONTA.pend = {cmd = cmd, conta = p[3], n = tonumber(p[4]), ok = p[5], motivo = p[5]}
		elseif cmd == "voltar" or cmd == "mundo" or cmd == "escolha" or cmd == "jogar" or cmd == "cancelar" then
			WMUNDO.pend = {cmd = cmd, nome = p[3], reativar = (p[4] == "R"), painel = (p[4] == "P")}
		end
	end
end

-- ================================================================================================ 4. contas e senhas
function WCONTA_Ler()
	local fora = {}
	for _, n in ipairs(WCONTA_Linhas("wbot_contas_ocultas.txt")) do fora[string.lower(n)] = true end
	local lista, visto = {}, {}
	local todas = WCONTA_Linhas("wbot_contas.txt")
	for _, n in ipairs(WCONTA_Linhas("wbot_contas_extra.txt")) do table.insert(todas, n) end
	for _, n in ipairs(todas) do
		local k = string.lower(n)
		if not fora[k] and not visto[k] then
			visto[k] = true
			table.insert(lista, n)
		end
	end
	table.sort(lista, function(a, b)
		local la, lb = string.lower(a), string.lower(b)
		if la == lb then return a < b end
		return la < lb
	end)
	WCONTA.lista = lista
	WCONTA.on = {}
	for _, n in ipairs(WCONTA_Linhas("wbot_contas_on.txt")) do WCONTA.on[string.lower(n)] = true end
	WCONTA.senhas = {}
	for _, n in ipairs(WCONTA_Linhas("wbot_contas_senha.txt")) do WCONTA.senhas[string.lower(n)] = true end
	if WCONTA.entrar == nil then
		WCONTA.entrar, WCONTA.retry = false, true
		for _, l in ipairs(WCONTA_Linhas("wbot_contas_cfg.txt")) do
			if l == "entrar=1" then WCONTA.entrar = true end
			if l == "retry=0" then WCONTA.retry = false end
			local _, _, pm = string.find(l, "^pmundo=(.+)$")       -- v3.8: mundo escolhido no painel ("*" = todos)
			if pm then WCONTA.pmundo = pm end
			if l == "taskbar=0" then WCONTA.barra = false end       -- v3.0: barra do Windows por time
			local _, _, m = string.find(l, "^mundo=(.+)$")
			if m then WCONTA.mundoAbrir = m end
		end
	end
	-- v2.182: mundos conhecidos (pastas misc/account/<conta>/<mundo>, gravado pelo WBOT.bat) para o "+ Open"
	WCONTA.mundos = WCONTA_Linhas("wbot_mundos.txt")
	local paginas = math.max(1, math.ceil(table.getn(lista) / WCONTA_N))
	if WCONTA.pag >= paginas then WCONTA.pag = paginas - 1 end
	if WCONTA.pag < 0 then WCONTA.pag = 0 end
end

function WCONTA_Nome(i) return WCONTA.lista[WCONTA.pag * WCONTA_N + i] end
function WCONTA_Logada(nome) return nome ~= nil and WCONTA.on[string.lower(nome)] == true end
function WCONTA_TemSenha(nome) return nome ~= nil and WCONTA.senhas[string.lower(nome)] == true end

function WCONTA_GravarCfg()
	WCONTA_Gravar("wbot_contas_cfg.txt", {"entrar=" .. (WCONTA.entrar and "1" or "0"),
		"retry=" .. (WCONTA.retry == false and "0" or "1"), "mundo=" .. (WCONTA.mundoAbrir or ""),
		"taskbar=" .. (WCONTA.barra == false and "0" or "1"), "pmundo=" .. (WCONTA.pmundo or "")})
end

-- senha digitada na caixa da lista + Save = ui/wbot_senhas.txt ("conta<TAB>senha", texto puro; aviso na lista).
-- Caixa vazia + Save = apaga a senha da conta do campo Account.
function WCONTA_SenhaSalvar()
	local f = WCONTA.self and SAPI.GetChild(WCONTA.self, "frmWC")
	local eb = f and SAPI.GetChild(f, "ebWCs")
	local conta = WCONTA_ContaDoCampo()
	local senha = string.gsub(WCONTA_Texto(eb), "[\r\n\t]", "")
	if conta == "" then return WCONTA_Dica("Type the account first", 6) end
	local linhas = {}
	for _, l in ipairs(WCONTA_Linhas("wbot_senhas.txt")) do
		if string.lower(string.gsub(l, "\t.*$", "")) ~= string.lower(conta) then table.insert(linhas, l) end
	end
	if senha ~= "" then table.insert(linhas, conta .. "\t" .. senha) end
	WCONTA_Gravar("wbot_senhas.txt", linhas)
	local nomes = {}
	for _, l in ipairs(linhas) do table.insert(nomes, (string.gsub(l, "\t.*$", ""))) end
	WCONTA_Gravar("wbot_contas_senha.txt", nomes)
	WCONTA_PorTexto(eb, "")
	WCONTA_Ler()
	if senha ~= "" then WCONTA_Dica("Password saved: " .. conta, 6) else WCONTA_Dica("Password removed: " .. conta, 6) end
end

-- "Add" = poe na lista a conta do campo Account (volta se estava tirada); com texto na caixa, salva a senha tambem
function WCONTA_Adicionar()
	local conta = WCONTA_ContaDoCampo()
	if conta == "" then return WCONTA_Dica("Type the account in Account first", 6) end
	local k = string.lower(conta)
	local fora, mudou = {}, false
	for _, n in ipairs(WCONTA_Linhas("wbot_contas_ocultas.txt")) do
		if string.lower(n) == k then mudou = true else table.insert(fora, n) end
	end
	if mudou then WCONTA_Gravar("wbot_contas_ocultas.txt", fora) end
	local tem = false
	for _, n in ipairs(WCONTA_Linhas("wbot_contas_extra.txt")) do
		if string.lower(n) == k then tem = true end
	end
	if not tem then WCONTA_Gravar("wbot_contas_extra.txt", {conta}, "a") end
	local f = WCONTA.self and SAPI.GetChild(WCONTA.self, "frmWC")
	local comSenha = WCONTA_Texto(f and SAPI.GetChild(f, "ebWCs")) ~= ""
	if comSenha then WCONTA_SenhaSalvar() end
	WCONTA_Ler()
	for i, n in ipairs(WCONTA.lista) do
		if string.lower(n) == k then WCONTA.pag = math.floor((i - 1) / WCONTA_N) end
	end
	WCONTA_Dica((comSenha and "Added with password: " or "Account added: ") .. conta, 6)
end

function WCONTA_Atualizar()
	WCONTA_Ler()
	WCONTA_Dica("List refreshed: " .. table.getn(WCONTA.lista) .. " accounts", 4)
end

-- clique direito = tira a conta da lista (o WBOT.bat apaga a senha dela)
function WCONTA_Ocultar(i)
	local nome = WCONTA_Nome(i)
	if nome == nil then return end
	WCONTA_Gravar("wbot_contas_ocultas.txt", {nome}, "a")
	WCONTA_Ler()
	if WCONTA.self then WCONTA_Desenhar(WCONTA.self) end
end

-- "+ Open": caixas marcadas = cada conta num client novo (o WBOT.bat abre e entra)
function WCONTA_Marcada(nome)
	if WCONTA.marca == nil then
		WCONTA.marca = {}
		for _, n in ipairs(WCONTA_Linhas("wbot_contas_marca.txt")) do WCONTA.marca[string.lower(n)] = true end
	end
	return nome ~= nil and WCONTA.marca[string.lower(nome)] == true
end

function WCONTA_Marcar(i, cb)
	local nome = WCONTA_Nome(i)
	if nome == nil then return end
	WCONTA_Marcada(nome)
	WCONTA.marca[string.lower(nome)] = WCONTA_Marcado(cb) or nil
	local l = {}
	for k, v in pairs(WCONTA.marca) do if v then table.insert(l, k) end end
	WCONTA_Gravar("wbot_contas_marca.txt", l)
end

-- v2.182: mundo em que o "+ Open" entra ("" = o ultimo mundo de cada conta). Clique = proximo, direito = anterior.
function WCONTA_MundoAbrir(d)
	local op = {""}
	for _, m in ipairs(WCONTA.mundos or {}) do table.insert(op, m) end
	local atual = WCONTA.mundoAbrir or ""
	local i = 1
	for k, m in ipairs(op) do if m == atual then i = k end end
	i = math.mod(i - 1 + d + table.getn(op), table.getn(op)) + 1
	WCONTA.mundoAbrir = op[i]
	WCONTA_GravarCfg()
	if table.getn(op) == 1 then WCONTA_Dica("No world known yet: log in once", 6) end
	if WCONTA.self then WCONTA_Desenhar(WCONTA.self) end
end

function WCONTA_Abrir()
	local lst, sem = {}, 0
	for _, nome in ipairs(WCONTA.lista) do
		if WCONTA_Marcada(nome) and not WCONTA_Logada(nome) then
			table.insert(lst, nome)
			if not WCONTA_TemSenha(nome) then sem = sem + 1 end
		end
	end
	if table.getn(lst) == 0 then return WCONTA_Dica("Check the accounts to open", 8) end
	local seq = os.time() .. math.mod(math.floor(WCONTA.t * 10), 10)
	local m = ""
	if WCONTA.mundoAbrir and WCONTA.mundoAbrir ~= "" then m = "@" .. WCONTA.mundoAbrir .. "\t" end
	if not WCONTA_Gravar("wbot_abrir.txt", {seq .. "\t" .. m .. table.concat(lst, "\t")}) then
		return WCONTA_Dica("Could not write wbot_abrir.txt", 10)
	end
	local d = "Opening " .. table.getn(lst) .. " client(s)"
	WCONTA_Log("Accounts: + Open " .. table.concat(lst, " ") .. " in " ..
		((m ~= "") and WCONTA.mundoAbrir or "each last world"))
	if sem > 0 then d = d .. " (" .. sem .. " without password)" end
	WCONTA_Dica(d, 10)
end

function WCONTA_EntrarClique(cb)
	WCONTA.entrar = WCONTA_Marcado(cb)
	WCONTA_GravarCfg()
end

function WCONTA_RetryClique(cb)
	WCONTA.retry = WCONTA_Marcado(cb)
	WCONTA_GravarCfg()
end

-- ============================================================================================================ 5. login
-- WCONTA.enc = a senha a caminho do campo: {conta, ok, estado = "pedindo" | "conferir", t0, n, refez}
function WCONTA_Preparar(conta)
	WCONTA_PorTexto(WCONTA_Campo("edtUsername"), conta)
	WCONTA_PorTexto(WCONTA_Campo("edtPassword"), "")
	WLOGIN_QUEM, WLOGIN_QUALQUER = nil, nil                -- v3.0 / v3.10
	WCONTA.pwTinha = false
end

-- clique numa conta da lista: poe o nome no Account e, com senha salva, pede a senha ao WBOT.bat
function WCONTA_Clique(i)
	local nome = WCONTA_Nome(i)
	if nome == nil then return end
	WCONTA_Preparar(nome)
	if not WCONTA_TemSenha(nome) then
		WCONTA.enc = nil
		local pw = WCONTA_Campo("edtPassword")
		if pw then pcall(function() pw:SetFocus() end) end
		return WCONTA_Dica("No password: type it below + Save", 8)
	end
	WCONTA.enc = {conta = nome, ok = WCONTA.entrar and 1 or 0, estado = "pedindo", t0 = WCONTA.t, refez = 0}
	WCONTA_Pedir("senha", nome, WCONTA.enc.ok)
	WCONTA_Dica("Password of " .. nome .. "...", 6)
end

-- a senha esta na memoria do client: entrega pelo WBOTJ (com ok = 1 aperta o OK junto)
function WCONTA_Entregar(conta, n, ok)
	WCONTA_Preparar(conta)
	-- v2.210: no client Nimbus (003) o WBOTJ nao desenha os asteriscos: vao aqui (o OK so confere o tamanho do campo;
	-- a senha de verdade vai pelo script de protecao)
	if WCONTA_NIMBUS and n and n > 0 then WCONTA_PorTexto(WCONTA_Campo("edtPassword"), string.rep("*", n)) end
	pcall(uiSendTestEvent, "WBOTJ" .. ok)
	WCONTA.enc = {conta = conta, ok = ok, estado = "conferir", t0 = WCONTA.t, n = n,
		refez = (WCONTA.enc and WCONTA.enc.refez) or 0}
end

function WCONTA_LoginTick()
	local P = WCONTA.pend
	WCONTA.pend = nil
	if P and P.cmd == "senha" and WCONTA.enc and WCONTA.enc.estado == "pedindo"
			and string.lower(P.conta or "") == string.lower(WCONTA.enc.conta) then
		WCONTA_Entregar(P.conta, P.n, tonumber(P.ok) == 1 and 1 or 0)
		WCONTA_Log("login screen: filling the password of " .. P.conta .. (tonumber(P.ok) == 1 and " + Ok" or ""))
	elseif P and P.cmd == "entrar" and P.conta then
		-- nova tentativa pedida pelo WBOT.bat (Retry, queda, + Open): fecha as caixas e entra
		pcall(uiSendTestEvent, "WBOTX")
		WCONTA.enc = nil
		WCONTA_Log("login screen: " .. (P.motivo or "retry") .. ": closing boxes, filling the password of " ..
			P.conta .. " + Ok (field had " .. string.len(WCONTA_Texto(WCONTA_Campo("edtPassword"))) .. " chars)")
		WCONTA_Entregar(P.conta, P.n, 1)
		WCONTA_Dica((P.motivo or "Retrying") .. ": " .. P.conta, 20)
	elseif P and P.cmd == "semsenha" then
		WCONTA.enc = nil
		WCONTA_Dica("No password: type it below + Save", 8)
	end
	local E = WCONTA.enc
	local pw = WCONTA_Campo("edtPassword")
	local txt = WCONTA_Texto(pw)
	if E and E.estado == "pedindo" and WCONTA.t - E.t0 > WCONTA_ESPERA_BAT then
		WCONTA.enc = nil
		WCONTA.avisoAte = WCONTA.t + 8         -- titulo "Open WBOT.bat"
		WCONTA_Log("login screen: no answer from WBOT.bat for the password")
		return
	end
	if E and E.estado == "conferir" and WCONTA.t - E.t0 >= WCONTA_CONFERE then
		WCONTA.enc = nil
		WCONTA_Log("login screen: 1 s after filling, the password field has " .. string.len(txt) .. " chars (password " ..
			tostring(E.n) .. "), account field '" .. WCONTA_ContaDoCampo() .. "'")
		if E.ok == 1 then
			WCONTA_Dica("Logging in " .. E.conta .. "...", 10)
		elseif E.n and string.len(txt) == E.n then
			WCONTA_Dica("Password ready: press Ok", 8)
			WCONTA.pwTinha = true
		elseif E.refez < WCONTA_REFAZ then
			-- o campo nao ficou com o tamanho da senha: pede de novo (limpa o campo e a copia do jogo)
			WCONTA_Preparar(E.conta)
			WCONTA.enc = {conta = E.conta, ok = 0, estado = "pedindo", t0 = WCONTA.t, refez = E.refez + 1}
			WCONTA_Pedir("senha", E.conta, 0)
		else
			WCONTA_Dica("Could not fill the password: open WBOT.bat", 15)
		end
		return
	end
	-- o jogador apertou OK (o jogo esvazia o campo de senha): o WBOT.bat conta a tentativa (Retry)
	if E == nil then
		if txt ~= "" then
			WCONTA.pwTinha = true
		elseif WCONTA.pwTinha then
			WCONTA.pwTinha = false
			local conta = WCONTA_ContaDoCampo()
			if conta ~= "" then WCONTA_Pedir("tentou", conta) end
			WCONTA_Log("login screen: Ok pressed by the player (account '" .. conta .. "')")
		end
	end
end

-- ============================================================================================ 6. lista Accounts (tela)
function WCONTA_Pagina(d)
	WCONTA.pag = WCONTA.pag + d
	WCONTA_Ler()
	WCONTA.proxLer = WCONTA.t + WCONTA_RELER
	if WCONTA.self then WCONTA_Desenhar(WCONTA.self) end
end

function WCONTA_Minimizar(sim)
	WCONTA.min = sim
	if WCONTA.self then
		WCONTA_Ler()
		WCONTA_Desenhar(WCONTA.self)
		WCONTA.pos = nil
		WCONTA_Tick(WCONTA.self, 0)
	end
end

function WCONTA_Desenhar(self)
	local f = SAPI.GetChild(self, "frmWC")
	if f == nil then return end
	local n = table.getn(WCONTA.lista)
	for i = 1, WCONTA_N do
		local nome = WCONTA_Nome(i)
		local on = WCONTA_Logada(nome)
		local txt = nome or ""
		if WCONTA_TemSenha(nome) then txt = txt .. " *" end
		local lb, lbOn = SAPI.GetChild(f, "lbWC" .. i), SAPI.GetChild(f, "lbWC" .. i .. "on")
		WCONTA_PorTexto(lb, txt)
		WCONTA_PorTexto(lbOn, txt)
		WCONTA_Mostrar(SAPI.GetChild(f, "btWC" .. i), nome ~= nil)
		local cm = SAPI.GetChild(f, "cbWM" .. i)
		WCONTA_Mostrar(cm, nome ~= nil and not on)
		if cm and nome then pcall(function() cm:SetChecked(WCONTA_Marcada(nome)) end) end
		WCONTA_Mostrar(lb, nome ~= nil and not on)
		WCONTA_Mostrar(lbOn, nome ~= nil and on)
	end
	local mw = WCONTA.mundoAbrir
	if mw == nil or mw == "" then mw = "last world" end
	WCONTA_PorTexto(SAPI.GetChild(f, "btWCw"), "Open in: " .. mw)
	local cr, ce = SAPI.GetChild(f, "cbWCr"), SAPI.GetChild(f, "cbWCe")
	if cr then pcall(function() cr:SetChecked(WCONTA.retry ~= false) end) end
	if ce then pcall(function() ce:SetChecked(WCONTA.entrar == true) end) end
	local titulo = "Accounts  WBOT v" .. WCONTA_VERSAO
	local tm = SAPI.GetChild(self, "frmWCm")
	WCONTA_PorTexto(tm and SAPI.GetChild(tm, "lbWCmt"), titulo)
	if WCONTA.avisoAte and WCONTA.t < WCONTA.avisoAte then titulo = "Open WBOT.bat" end
	WCONTA_PorTexto(SAPI.GetChild(f, "lbWCt"), titulo)
	local d = "[x] = open in new client | * = saved"
	if WCONTA.dicaAte and WCONTA.t < WCONTA.dicaAte then d = WCONTA.dica or "" end
	WCONTA_PorTexto(SAPI.GetChild(f, "lbWCd"), d)
	local paginas = math.max(1, math.ceil(n / WCONTA_N))
	WCONTA_PorTexto(SAPI.GetChild(f, "lbWCp"), (WCONTA.pag + 1) .. "/" .. paginas)
	for _, b in ipairs({"btWCa", "btWCb", "lbWCp"}) do WCONTA_Mostrar(SAPI.GetChild(f, b), paginas > 1) end
end

-- a lista fica a direita do quadro de login (o quadro e centralizado e muda com o tamanho da janela)
function WCONTA_Posicionar(self, f, chave)
	local ok, frm = pcall(uiGetglobal, "layLogin.frmLogin")
	if not ok or frm == nil then return false end
	local x, y, w = uiGetWidgetRect(frm)
	if WPAINEL_LoginLugar then x, y, w = WPAINEL_LoginLugar() end      -- v2.290: quadro do jogo escondido
	if x == nil or w == nil then return false end
	local sx, sy = uiGetWidgetRect(self)
	local nx, ny = x + w + WCONTA_MARGEM - (sx or 0), y - (sy or 0)
	local p = WCONTA.pos
	if p == nil or p[1] ~= nx or p[2] ~= ny or p[3] ~= chave then
		WCONTA.pos = {nx, ny, chave}
		pcall(function() f:MoveTo(nx, ny) end)
	end
	return WCONTA_Visivel(frm)
end

function WCONTA_Tick(self, delta)
	WCONTA.self = self
	local f, fm = SAPI.GetChild(self, "frmWC"), SAPI.GetChild(self, "frmWCm")
	if f == nil or fm == nil then return end
	local ativo, inativo = f, fm
	if WCONTA.min then ativo, inativo = fm, f end
	local naTela = WCONTA_Posicionar(self, ativo, WCONTA.min and "m" or "M")
	-- v3.0: no client oficial o painel de times (frm_wbot_painel.lua) fica no lugar desta lista
	local lista = WCONTA_NIMBUS or WPAINEL_Tick == nil or WCONTA.painelRuim
	WCONTA_Mostrar(inativo, false)
	WCONTA_Mostrar(ativo, lista and naTela and table.getn(WCONTA.lista) > 0)
	if not naTela then
		WCONTA.pwTinha = false
		WCONTA.naTela = false
		return
	end
	if WMUNDO and (WMUNDO.voltarT or WMUNDO.sel) then
		-- v2.181: de volta ao login: acabou a volta pedida pela queda (o flag Q fazia o WBOT.bat apertar Enter aqui,
		-- e Enter no login = OK com o campo vazio = "User name or password error")
		WMUNDO.voltarT, WMUNDO.voltarF, WMUNDO.voltarN, WMUNDO.sel = nil, nil, nil, nil
	end
	if WMUNDO and WMUNDO.voltarF then WMUNDO.voltarF = nil end
	if not WCONTA.naTela then
		WCONTA.naTela = true
		WCONTA_Log("login screen shown (account field '" .. WCONTA_ContaDoCampo() .. "')")
	end
	WCONTA.t = WCONTA.t + (tonumber(delta) or 0) / 1000
	if WCONTA.t >= WCONTA.proxLer then
		WCONTA.proxLer = WCONTA.t + WCONTA_RELER
		WCONTA_Ler()
		WCONTA_Desenhar(self)
	end
	if WCONTA.t >= WCONTA.proxAviso then
		WCONTA.proxAviso = WCONTA.t + WCONTA_AVISO
		local conta = string.sub(string.gsub(WCONTA_Texto(WCONTA_Campo("edtUsername")), "[^%w%._%-@]", ""), 1, 60)
		WCONTA_Enviar("ML\t" .. WCONTA.ficha .. "\t" .. conta ..
			((WPAINEL_Tick and not WCONTA_NIMBUS and not WCONTA.painelRuim) and "\tP" or ""), "M", "aviso")      -- P = tem o painel de times
		WCONTA_Respostas()
	end
	WCONTA_LoginTick()
	WCONTA_EnvioTick()
	if WPAINEL_Tick and not WCONTA_NIMBUS and not WCONTA.painelRuim then
		local ok, e = pcall(WPAINEL_Tick, (tonumber(delta) or 0) / 1000)
		if not ok and WCONTA.erroP ~= e then
			WCONTA.erroP = e
			WCONTA_Log("teams panel error: " .. tostring(e))
		end
		WCONTA.erroN = ok and 0 or ((WCONTA.erroN or 0) + 1)
		if WCONTA.erroN >= 10 then          -- 2 s com erro: volta o login original e a lista antiga
			WCONTA.painelRuim = true
			WCONTA_Log("teams panel: turned off, original login is back")
			pcall(WPAINEL_Esconder, false)
			for _, n in ipairs({"frmWP", "frmWPm"}) do
				local f = SAPI.GetChild(self, n)
				if f then f:Hide() end
			end
		end
	end
end

-- ================================================================================== 7. tela de personagens (mundos)
WMUNDO = WMUNDO or {t = 0, prox = 0}
WMUNDO_TELAS = {"laySelectChar.lbLayerSelectChar2", "laySelectChar.lbLayerSelectChar1", "laySelectChar.lbLayerSelectChar"}
WMUNDO_LINHA = 20           -- SelectServerLineHeight (game_special.ini)

function WMUNDO_Lista()
	for _, b in ipairs(WMUNDO_TELAS) do
		local ok, fr = pcall(uiGetglobal, b .. ".frServies")
		if ok and fr and WCONTA_Visivel(fr) then
			local _, l = pcall(uiGetglobal, b .. ".frServies.lstServers")
			local _, o = pcall(uiGetglobal, b .. ".frServies.btServiesOk")
			local _, c = pcall(uiGetglobal, b .. ".frServies.ckbAgree")
			return fr, l, o, c
		end
	end
	return nil
end

-- v2.272: caixa da fila ("Queue to Login") na tela: o WBOT.bat nao mexe
function WMUNDO_NaFila()
	local ok, f = pcall(uiGetglobal, "laySelectChar.frmGameWatting")
	return ok and f ~= nil and WCONTA_Visivel(f)
end

function WMUNDO_Norm(s) return string.lower(string.gsub(s or "", "%s", "")) end

-- clique esquerdo (feito pelo WBOT.bat): a lista de mundos so muda de verdade com o clique
function WMUNDO_Clicar(w, dx, dy)
	if w == nil then return false end
	local x, y, lw, lh = uiGetWidgetRect(w)
	if x == nil then return false end
	x = math.floor(x + (dx or (lw or 0) / 2))
	y = math.floor(y + (dy or (lh or 0) / 2))
	WCONTA_Enviar(x .. "," .. y, "K")
	return true
end

function WMUNDO_Selecionado(l)
	if l == nil then return nil end
	local ok, i = pcall(function() return l:getSelectLine() end)
	if not ok or type(i) ~= "number" or i < 0 then return nil end
	for col = 0, 3 do
		local ok2, s = pcall(function() return l:getLineItemText(i, col) end)
		if ok2 and type(s) == "string" and string.find(s, "%S") then
			return string.sub(string.gsub(s, "[\t\r\n]", " "), 1, 60)
		end
	end
	return nil
end

function WMUNDO_Achar(l, nome)
	if l == nil then return nil end
	local alvo = WMUNDO_Norm(nome)
	local ok, n = pcall(function() return l:getLineCount() end)
	if not ok or type(n) ~= "number" then return nil end
	for i = 0, n - 1 do
		for col = 0, 3 do
			local ok2, s = pcall(function() return l:getLineItemText(i, col) end)
			if ok2 and type(s) == "string" and s ~= "" then
				local v = WMUNDO_Norm(s)
				if v == alvo or (string.len(v) >= 3 and (string.find(v, alvo, 1, true) or string.find(alvo, v, 1, true))) then
					return i
				end
			end
		end
	end
	return nil
end

-- setas para cima/baixo (lidas pelo WBOT.bat; ui/wbot_k_<ficha>.txt = "subidas descidas")
function WMUNDO_Setas(l)
	if l == nil or WMUNDO.t < (WMUNDO.proxSeta or 0) then return end
	WMUNDO.proxSeta = WMUNDO.t + 0.1
	local linha = WCONTA_Linhas("wbot_k_" .. WCONTA.ficha .. ".txt")[1]
	if linha == nil then return end
	local _, _, a, b = string.find(linha, "^(%d+)%s+(%d+)")
	a, b = tonumber(a), tonumber(b)
	if a == nil then return end
	local K = WMUNDO.setas
	if K == nil then WMUNDO.setas = {a = a, b = b}; return end
	local d = (b - K.b) - (a - K.a)
	K.a, K.b = a, b
	if d == 0 then return end
	local ok, n = pcall(function() return l:getLineCount() end)
	if not ok or type(n) ~= "number" or n <= 0 then return end
	local ok2, cur = pcall(function() return l:getSelectLine() end)
	if not ok2 or type(cur) ~= "number" or cur < 0 then cur = (d > 0) and -1 or n end
	local i = math.max(0, math.min(n - 1, cur + d))
	if i == cur then return end
	pcall(function() l:SetSelect(i) end)
	WMUNDO_Clicar(l, 60, i * WMUNDO_LINHA + WMUNDO_LINHA / 2)
end

function WMUNDO_Status(self, txt)
	local f = SAPI.GetChild(self, "frmWM")
	WCONTA_PorTexto(f and SAPI.GetChild(f, "lbWM"), txt or "")
	WCONTA_Mostrar(f, txt ~= nil and txt ~= "")
end

-- v2.182: depois do mundo, entra no jogo pelo mesmo "Auto enter" que o WBOT ja tem (fila/frm_wbot_fila.lua):
-- personagem marcado com "Auto enter after login queue" (o mais recente da conta) ou a posicao escolhida na caixa da
-- fila; sem marca, o ultimo que entrou nessa conta e mundo (pastas do jogo, vem do WBOT.bat) ou o selecionado.
-- "Off" na caixa da fila = nao entra. PIN na tela = espera o jogador.
function WMUNDO_Fila()
	if WLOGIN_Escolher == nil and WCONTA_DIR then
		WLOGIN_DIR = WLOGIN_DIR or WCONTA_DIR
		pcall(dofile, WCONTA_DIR .. "frm_wbot_fila.lua")
	end
	return WLOGIN_Escolher ~= nil
end

function WMUNDO_Jogar(fr, self)
	local J = WMUNDO.jogo
	if J == nil or WMUNDO.t < J.prox then return end
	if fr then J.prox = WMUNDO.t + 0.5; return end           -- a lista de mundos ainda esta aberta
	local fila = WMUNDO_Fila()
	if fila and WLOGIN.armada then
		WMUNDO.jogo = nil                        -- houve fila: o Auto enter da fila ja cuida (nao entra duas vezes)
		WCONTA_Log("character screen: login queue seen, the queue Auto enter takes it")
		return
	end
	if fila and WLOGIN_Pin() then J.prox = WMUNDO.t + 1; return end
	if J.passo == 1 then
		local n = fila and WLOGIN_Quantos() or 0
		if not fila then
			local ok, q = pcall(uiCharGetRoleCount, true)
			n = (ok and type(q) == "number") and q or 0
		end
		if n == 0 then
			J.prox, J.vazio = WMUNDO.t + 1, (J.vazio or 0) + 1
			if J.vazio >= 10 and not J.reativar then WMUNDO.jogo = nil; WCONTA_Log("character screen: no character on this world") end
			return
		end
		if fila and WLOGIN.modo == "off" and not J.reativar and not WLOGIN_QUEM and not WLOGIN_QUALQUER then
			WMUNDO.jogo = nil
			WCONTA_Log("character screen: Auto enter is Off (queue box): not entering")
			return
		end
		local alvo, nome, motivo
		if fila then alvo, nome, motivo = WLOGIN_Escolher() end
		if WLOGIN_QUEM and alvo == nil then      -- v3.0: nunca entra com outro no lugar do escolhido
			WMUNDO.jogo = nil
			WMUNDO_Status(self, "WBOT: " .. WLOGIN_QUEM .. " is not here")
			WCONTA_Log("character screen: " .. tostring(motivo) .. ": not entering")
			return
		end
		if alvo == nil and J.nome ~= "" then
			for i = 0, n - 1 do
				local ok2, nm = pcall(uiCharGetRoleInfo, i, true)
				if ok2 and type(nm) == "string" and string.lower(nm) == string.lower(J.nome) then alvo, nome = i, nm end
			end
		end
		if alvo then
			pcall(uiCharSelectRole, alvo)
			WCONTA_Log("character screen: selecting " .. tostring(nome) .. " (" .. (alvo + 1) .. " of " .. n .. ")")
		else
			local ok3, cur = pcall(uiCharGetCurrentRoleIndex)
			local _, nm = pcall(uiCharGetRoleInfo, (ok3 and type(cur) == "number") and cur or 0, true)
			nome = nm
			WCONTA_Log("character screen: " .. (motivo or "no marked character") .. ", using the selected " ..
				tostring(nm) .. " (" .. n .. " here)")
		end
		J.alvo, J.nomeP, J.passo, J.prox = alvo, nome, 2, WMUNDO.t + 1
	else
		if J.alvo then
			local ok, atual = pcall(uiCharGetCurrentRoleIndex)
			if ok and type(atual) == "number" and atual ~= J.alvo then
				-- nunca entra num personagem diferente do escolhido
				WMUNDO.jogo = nil
				WCONTA_Log("character screen: the selection did not change to " .. tostring(J.nomeP) .. ": not entering")
				return
			end
		end
		WCONTA_Log("character screen: Enter Game with " .. tostring(J.nomeP))
		if (fila or J.reativar) and type(J.nomeP) == "string" and WMUNDO_Fila() then pcall(WLOGIN_Mundo, J.nomeP) end   -- abre o WBOT e o Start, se marcado
		pcall(uiCharEnterGame)
		WMUNDO.jogo = nil
	end
end

function WMUNDO_Tick(self, delta)
	local okL, lay = pcall(uiGetglobal, "laySelectChar")
	if okL and lay and not WCONTA_Visivel(lay) then WMUNDO.naTela = false; return end    -- no jogo: sem avisos (o WBOT.bat ve que entrou)
	local dt = (tonumber(delta) or 0) / 1000
	WMUNDO.t = WMUNDO.t + dt
	WCONTA.t = WCONTA.t + dt           -- a fila de mensagens usa o relogio do WCONTA (a tela de login esta escondida)
	local fr, l, o, c = WMUNDO_Lista()
	if WMUNDO.t >= WMUNDO.prox then
		WMUNDO.prox = WMUNDO.t + WCONTA_AVISO
		local w = fr and WMUNDO_Selecionado(l)
		if w then WLOGIN_MUNDO_ATUAL = w end    -- v2.184: mundo em que este client entra (Start so no mundo certo)
		local flags = (fr and "L" or "-") .. ((WMUNDO.voltarT and WMUNDO.t - WMUNDO.voltarT > 1.5) and "Q" or "") .. (WMUNDO_NaFila() and "F" or "")
		WCONTA_Enviar("MS\t" .. WCONTA.ficha .. "\t" .. flags .. "\t" .. (w or ""), "M", "aviso")
		WCONTA_Respostas(true)
	end
	local P = WMUNDO.pend
	WMUNDO.pend = nil
	if not WMUNDO.naTela then
		WMUNDO.naTela = true
		WCONTA_Log("character screen shown" .. (fr and " (world list open)" or ""))
	end
	if P and P.cmd == "cancelar" then
		-- v3.0: login cancelado no painel de times: sai da fila / da tela de personagens e fica no login
		WCONTA_Log("character screen: cancelled in the teams panel, going back to login")
		WMUNDO.sel, WMUNDO.jogo, WLOGIN_QUEM, WLOGIN_REATIVAR, WLOGIN_QUALQUER = nil, nil, nil, nil, nil
		if WLOGIN_Cancelar then pcall(WLOGIN_Cancelar) end
		WMUNDO_Status(self, "WBOT: login cancelled")
		WMUNDO.msgAte = WMUNDO.t + 8
		WMUNDO.voltarT, WMUNDO.voltarF, WMUNDO.voltarN = nil, WMUNDO.t, 0
	elseif P and P.cmd == "voltar" then
		WCONTA_Log("character screen: connection lost, going back to login")
		-- o WBOT.bat ja apertou Enter na caixa (o OK dela volta ao login); ainda aqui em 1,5 s = fecha a caixa e volta
		-- pela funcao da tela, alternando, ate sair (60 s = pede ao jogador)
		WMUNDO.sel = nil
		WMUNDO_Status(self, "WBOT: connection lost, logging in again...")
		WMUNDO.msgAte = WMUNDO.t + 8
		WMUNDO.voltarT, WMUNDO.voltarF, WMUNDO.voltarN = WMUNDO.t, WMUNDO.t + 1.5, 0
	elseif P and P.cmd == "escolha" then
		WMUNDO.sel = nil
		WMUNDO_Status(self, "WBOT: choose the world (none saved for this account)")
		WMUNDO.msgAte = WMUNDO.t + 15
	elseif P and P.cmd == "jogar" then
		WMUNDO.jogo = {nome = P.nome or "", prox = WMUNDO.t + 0.5, passo = 1, reativar = P.reativar}
		-- v2.191/2.225: volta depois da queda: o personagem e o mesmo e o bot volta como estava (WLOGIN_Mundo)
		if P.reativar then WLOGIN_REATIVAR = P.nome or "" end
		WLOGIN_QUEM = (P.painel and P.nome ~= "") and P.nome or nil       -- v3.0: personagem escolhido no painel de times
		WLOGIN_QUALQUER = (P.painel and P.nome == "") or nil              -- v3.10: conta nova, o que houver
	elseif P and P.cmd == "mundo" and P.nome then
		WMUNDO.sel = {nome = P.nome, t0 = WMUNDO.t, passo = 1, prox = WMUNDO.t + 1}
		WCONTA_Log("character screen: choosing the world " .. P.nome)
	end
	if WMUNDO.voltarF and WMUNDO.t >= WMUNDO.voltarF then
		WMUNDO.voltarN = WMUNDO.voltarN + 1
		WMUNDO.voltarF = WMUNDO.t + 3
		if math.mod(WMUNDO.voltarN, 2) == 0 then pcall(uiSendTestEvent, "WBOTX") end
		pcall(uiCharStageReturn)
	end
	if WMUNDO.voltarT and WMUNDO.t - WMUNDO.voltarT > 60 then
		WMUNDO.voltarT, WMUNDO.voltarF, WMUNDO.voltarN = nil, nil, nil
		WMUNDO_Status(self, "WBOT: press OK to go back to login")
		WMUNDO.msgAte = WMUNDO.t + 15
	end
	WMUNDO_Jogar(fr, self)
	if fr and WMUNDO.sel == nil then WMUNDO_Setas(l) else WMUNDO.setas = nil end
	local S = WMUNDO.sel
	if S then
		WMUNDO_Status(self, "WBOT: entering " .. S.nome)
		if WMUNDO.t - S.t0 > 30 then
			WMUNDO.sel = nil
			WMUNDO_Status(self, "WBOT: world " .. S.nome .. " not found")
			WCONTA_Log("character screen: world " .. S.nome .. " not found on the list")
			WMUNDO.msgAte = WMUNDO.t + 10
		elseif WMUNDO.t >= S.prox and fr then
			S.prox = WMUNDO.t + 0.7
			if S.passo == 1 then
				local i = WMUNDO_Achar(l, S.nome)
				if i then
					S.i = i
					pcall(function() l:SetSelect(i) end)
					S.passo = 2
				end
			elseif S.passo == 2 then
				local ok, v = pcall(function() return l:getSelectLine() end)
				if not ok or v ~= S.i then WMUNDO_Clicar(l, 60, S.i * WMUNDO_LINHA + WMUNDO_LINHA / 2) end
				S.passo = 3
			elseif S.passo == 3 then
				local ok, v = pcall(function() return c:getChecked() end)
				if c and ok and v == false then WMUNDO_Clicar(c) end
				S.passo = 4
			else
				WMUNDO_Clicar(o)
				WCONTA_Log("character screen: world " .. S.nome .. " selected (line " .. tostring(S.i) .. "), Ok clicked")
				WMUNDO.sel = nil
				WMUNDO.msgAte = WMUNDO.t + 6
			end
		end
	elseif WMUNDO.msgFora then
		WMUNDO_Status(self, WMUNDO.msgFora)
		WMUNDO.msgFora = nil
	elseif WMUNDO.t >= (WMUNDO.msgAte or 0) then
		WMUNDO_Status(self, nil)
	end
	WCONTA_EnvioTick()
end
