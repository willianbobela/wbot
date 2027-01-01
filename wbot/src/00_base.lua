-- WBOT modulo 00_base: Estado (WBOT), relogio, configuracao por personagem e log.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- WBOT (auto-caca), so ADM por enquanto. Abre com "-wbot" (ou "-bot") no chat.
-- O comando e pego embrulhando a funcao do chat (fim deste arquivo); nao precisa mexer no chat_ex.lua.
-- Alvo: uiSendTestEvent("TargetNearestEnemy") = o TAB (precisa do ferramentas/inlay/bot_client.py, chamado pelo iniciar.py).
-- Skills e pocoes: os botoes da barra principal (teclas 1-9 e 0), pelo mesmo caminho da tecla
-- (Shortcut_TemplateShortcutShortcutButton_Process, shortcut_ex.lua). O loot fica com o pet.
-- Volta para o ponto onde foi ligado quando passa do raio (uiWorldMap_AutoWalk).

WBOT_VERSAO = "3.26"         -- mudar a cada atualizacao (titulo da janela e README tambem)
WBOT_NIVEL_MIN = 0          -- uiGetMyInfo("Authority"); 0 = every player, 9 = GM only

-- v2.177: o -wbotr recarrega com o bot parado; se estava ligado, o tick liga de novo (o Char6 parou de cacar
-- depois do -wbotr das 02:56 de 09/12)
WBOT_RELIGAR = nil
-- v2.191/2.225: volta depois da queda (frm_wbot_fila.lua, WLOGIN_Reativar): liga como estava
if WLOGIN_RELIGAR and WLOGIN_RELIGAR.t and os and os.time and os.time() - WLOGIN_RELIGAR.t < 60 then WBOT_RELIGAR = WLOGIN_RELIGAR end
-- v2.234: "Reset" do menu do time (54_ordens): liga mesmo se estava parado
if WBOT_ORDEM_RELIGAR and os and os.time and os.time() - WBOT_ORDEM_RELIGAR.t < 30 then WBOT_RELIGAR = WBOT_ORDEM_RELIGAR end   -- @carga-anterior
WBOT_ORDEM_RELIGAR = nil
if WBOT and WBOT.ligado then WBOT_RELIGAR = {quest = WBOT.modoQuest, rota = WBOT.qPorRota, soFay = WBOT.soFay, semCave = WBOT.caveRun == nil} end   -- @carga-anterior

-- v3.25 (client travado: Char40 01/01 09:28, Char26, Char29, Char39): o jogo troca a precisao da conta do processador
-- (simples ao desenhar, dupla no resto). O Lua 5.0 soma 1 ao numero para achar o lugar dele na tabela; com numero maior
-- que 16777216 (id de mob, item, jogador) a soma da valores diferentes em cada modo: o mesmo id entra duas vezes e o
-- pairs volta para a mesma chave para sempre. Tabela com id de objeto como chave = WBOT_TabId() (guarda a chave como
-- texto) e, para percorrer, WBOT_IdLista(t) = {{id, valor}, ...}. Nunca pairs direto numa tabela dessas.
function WBOT_TabId()
	local val, ids = {}, {}
	return setmetatable({}, {
		val = val, ids = ids,
		__index = function(_, k)
			if k == nil then return nil end
			return val["i" .. tostring(k)]
		end,
		__newindex = function(_, k, v)
			local s = "i" .. tostring(k)
			val[s] = v
			if v ~= nil then ids[s] = k else ids[s] = nil end
		end,
	})
end

function WBOT_IdLista(t)
	local r = {}
	local m = t and getmetatable(t)
	if m == nil or m.ids == nil then return r end
	for s, id in pairs(m.ids) do table.insert(r, {id, m.val[s]}) end
	return r
end

WBOT = {
	ligado = false,
	ini = nil,               -- {continente, x, y} onde foi ligado
	proxAlvo = 0, proxSkill = 0, proxHp = 0, proxMp = 0, proxAndar = 0, proxNormal = 0, proxTick = 0,
	alvoId = nil, alvoHp = nil, alvoDesde = 0,
	voltando = false,
	relogio = 0,             -- segundos, somados em layWorld_wtWBotTick_OnUpdate
	skillIdx = 0,            -- posicao na lista da ultima tecla usada (rodizio)
	esperando = nil,         -- {tecla, quando}: esperando a skill apertada sair
	descansando = false,     -- modo descanso (pocoes de "esperar": param se andar ou for atacado)
	descHp = nil,            -- HP no ultimo tick do descanso (se cair = atacado)
	proxDescHp = 0, proxDescMp = 0,
	qProxFalar = 0,          -- v2.22: falar com NPC (WBOT_QFalar) tambem fora do modo Quest (cave run, Follow)
	semDescansoAte = 0,      -- depois de ser atacado no descanso, luta antes de descansar de novo
	loot = nil,              -- corpo sendo saqueado pelo bot
	lootados = WBOT_TabId(), nLootados = 0,
}

function WBOT_Agora()
	return WBOT.relogio
end

function WBOT_Estado(texto)
	-- v2.228: andando sem revidar (Fight back desligado / voltando depois de morrer): o status diz isso
	if texto and WBOT.fbAvisoAte and WBOT_Agora() < WBOT.fbAvisoAte then texto = WBOT.fbAvisoTxt end
	WBOT.estadoTick = texto   -- v2.0: vigia de loop (03_alvo) olha o ultimo estado de cada tick
	WBOT.estadoTexto = texto
	if WBOT.minimizado then   -- v2.3: janela minimizada: status no titulo
		local em = WBOT_Filho and WBOT_Filho("lbEstadoMin")
		if em and em.LastText ~= texto then em.LastText = texto; em:SetText(texto) end
	end
	-- v1.58: no log, so quando muda (os numeros nao contam: "Cave path 3/78 (12)" igual a "Cave path 3/78 (11)")
	if WBOT_Log and texto then
		local chave = string.gsub(tostring(texto), "[%d%.%-]+", "#")
		-- v2.228: com o tick rapido os pares de estado da luta enchiam o log: o mesmo estado no maximo a cada 3 s
		WBOT.logEstT = WBOT.logEstT or {}
		local ag = WBOT_Agora()
		if WBOT.logEstado ~= chave and ag - (WBOT.logEstT[chave] or -99) >= 3 then
			WBOT.logEstado = chave
			WBOT.logEstT[chave] = ag
			pcall(WBOT_Log, "STATE " .. tostring(texto))
		end
	end
	local lb = WBOT_Filho("lbEstado")
	if lb and lb.LastText ~= texto then
		lb.LastText = texto
		lb:SetText(texto)
	end
end

-- v1.27: configuracao por personagem num arquivo proprio, gravado na hora de cada mudanca:
--   <pasta do frm_wbot.lua>/wbot_<personagem>.cfg   (linhas "chave=valor")
-- O uiSetUserConfig do jogo so vai para o disco/servidor quando o personagem sai direito; se a conexao caia, tudo o que
-- foi mudado se perdia. O uiSetUserConfig continua sendo chamado (reserva, se o Lua do jogo nao tiver io).
WBOT_CFG_DIR = "ui/"
do
	local info = debug and debug.getinfo and debug.getinfo(1, "S")
	local src = info and info.source
	if type(src) == "string" then
		if string.sub(src, 1, 1) == "@" then src = string.sub(src, 2) end
		local _, _, dir = string.find(src, "^(.*[/\\])")
		if dir then WBOT_CFG_DIR = dir end
	end
end
WBOT_CFG = {dono = nil, v = {}, arquivo = nil, ok = nil}

function WBOT_CfgNome()
	local nome = uiGetMyInfo and uiGetMyInfo("Role")
	if nome == nil or nome == "" then return nil end
	return tostring(nome)
end

-- ===== v3.8 (pedido do usuario: "o bot tem que diferenciar os mundos"): Char30, Char12, Char16... existem em mais de um
-- mundo e dividiam o cfg e os arquivos entre os clients. Agora o nome do arquivo leva o mundo: wbot_luta_<nome>@<mundo>.txt,
-- wbot_<nome>@<mundo>.cfg. O "(NEW)" / "[NEW]" do nome do mundo nao conta (White Horse [NEW] virou White Horse).
-- Mundo: o da lista de mundos (WLOGIN_MUNDO_ATUAL); login na mao = o titulo da janela, que o WBOT.bat grava em
-- ui/wbot_no_jogo.txt ("H hora" e "ficha personagem mundo"). Sem mundo (client Nimbus) = os nomes de antes.
WBOT_MUNDO_VALE = 30
function WBOT_MundoChave(w)
	w = string.gsub(tostring(w or ""), "%s*[%[%(]%s*[Nn][Ee][Ww]%s*[%]%)]", "")
	return (string.gsub(w, "[^%w]", "_"))
end

function WBOT_MundoAchar()
	if WLOGIN_MUNDO_ATUAL ~= nil and WLOGIN_MUNDO_ATUAL ~= "" then return end
	local r = WBOT and WBOT.relogio or 0
	if WBOT_MUNDO_PROX and r < WBOT_MUNDO_PROX and WBOT_MUNDO_PROX - r < 5 then return end
	WBOT_MUNDO_PROX = r + 2
	if io == nil or io.open == nil or not (os and os.time) then return end
	local eu = WBOT_CfgNome()
	local ok, f = pcall(io.open, WBOT_CFG_DIR .. "wbot_no_jogo.txt", "r")
	if not ok or f == nil then return end
	local vale, ficha, nome, quantos = false, nil, nil, 0
	for l in f:lines() do
		local _, _, t = string.find(l, "^H\t(%d+)")
		if t then vale = math.abs(os.time() - tonumber(t)) < WBOT_MUNDO_VALE end
		local _, _, a, b, c = string.find(l, "^F\t([^\t]*)\t([^\t]*)\t([^\t\r]+)")
		if a and b == eu then
			if a ~= "" and WCONTA and a == WCONTA.ficha then ficha = c end
			nome, quantos = c, quantos + 1
		end
	end
	f:close()
	if vale and eu then getfenv(0)["WLOGIN_MUNDO_ATUAL"] = ficha or (quantos == 1 and nome) or WLOGIN_MUNDO_ATUAL end
end

-- "@<mundo>" ou ""
function WBOT_MundoSufixo()
	WBOT_MundoAchar()
	local w = WBOT_BestMundoNome and WBOT_BestMundoNome() or ""
	if w == "" then return "" end
	return "@" .. WBOT_MundoChave(w)
end

-- nome do personagem para nome de arquivo, ja com o mundo (os do time estao sempre no meu mundo)
function WBOT_NomeArq(nome)
	return string.gsub(tostring(nome), "[^%w]", function(ch) return string.format("_%02x", string.byte(ch)) end) .. WBOT_MundoSufixo()
end

function WBOT_CfgArquivo(nome)
	-- so letras/numeros no nome do arquivo (o resto vira _xx)
	return WBOT_CFG_DIR .. "wbot_" .. WBOT_NomeArq(nome) .. ".cfg"
end

-- carrega o arquivo do personagem atual (troca de personagem = outro arquivo)
function WBOT_CfgCarregar()
	local nome = WBOT_CfgNome()
	if nome == nil then return false end
	local sfx = WBOT_MundoSufixo()
	if WBOT_CFG.dono == nome .. sfx then return true end
	if WBOT_CFG.dono ~= nil then WBOT.cfgTrocou = true end        -- o tick refaz a janela (WBOT_SaveJanela)
	WBOT_CFG.dono, WBOT_CFG.v, WBOT_CFG.arquivo = nome .. sfx, {}, WBOT_CfgArquivo(nome)
	if io == nil or io.open == nil then
		WBOT_CFG.ok = false
		return true
	end
	local ok, f = pcall(io.open, WBOT_CFG.arquivo, "r")
	WBOT_CFG.ok = ok and true or false
	local velho = false
	if sfx ~= "" and ok and f == nil then          -- 1a vez neste mundo: comeca com o cfg de antes (sem mundo)
		ok, f = pcall(io.open, WBOT_CFG_DIR .. "wbot_" .. string.gsub(nome, "[^%w]", function(ch) return string.format("_%02x", string.byte(ch)) end) .. ".cfg", "r")
		velho = ok and f ~= nil
	end
	if ok and f then
		for linha in f:lines() do
			local _, _, k, v = string.find(linha, "^([%w_]+)=(.*)$")
			if k then
				v = string.gsub(v, "\r$", "")
				WBOT_CFG.v[k] = v
			end
		end
		f:close()
	end
	if velho then
		-- o cfg de antes era do personagem deste nome em OUTRO mundo: ficam as opcoes, saem quests, ponto de caca, armas...
		local w = WBOT_CFG.v.WBotEntraMundo
		if w == nil or w == "" then
			local _, _, w2 = string.find(WBOT_CFG.v.WBotVivo or "", "^%d+;(.-);")
			w = w2
		end
		if w and w ~= "" and "@" .. WBOT_MundoChave(w) ~= sfx and WBOT_SaveFora then
			local fora = {}
			for k, _ in pairs(WBOT_CFG.v) do if WBOT_SaveFora(k) then table.insert(fora, k) end end
			for _, k in ipairs(fora) do WBOT_CFG.v[k] = nil end
		end
		WBOT_CfgGravar()
	end
	return true
end

function WBOT_CfgGravar()
	if not WBOT_CFG.ok or WBOT_CFG.arquivo == nil then return end
	local ok, f = pcall(io.open, WBOT_CFG.arquivo, "w")
	if not ok or f == nil then
		WBOT_CFG.ok = false
		return
	end
	local chaves = {}
	for k, _ in pairs(WBOT_CFG.v) do table.insert(chaves, k) end
	table.sort(chaves)
	for _, k in ipairs(chaves) do f:write(k .. "=" .. WBOT_CFG.v[k] .. "\n") end
	f:close()
end

-- v3.5: WBOT.cfgPor = opcoes trocadas so na memoria enquanto a lista "On start" do time roda (71_rotina); o cfg nao muda
function WBOT_GetCfg(k)
	if WBOT.cfgPor and WBOT.cfgPor[k] ~= nil then return WBOT.cfgPor[k] end
	if WBOT_CfgCarregar() and WBOT_CFG.v[k] ~= nil then return WBOT_CFG.v[k] end
	return uiGetUserConfig(k)
end

function WBOT_SetCfg(k, v)
	v = string.gsub(tostring(v or ""), "[\r\n]", " ")
	if WBOT.cfgPor and WBOT.cfgPor[k] ~= nil then WBOT.cfgPor[k] = v; return end
	-- v1.37: o auto-salvar passa por aqui a cada 2 s para todos os campos; so chama o jogo / grava se mudou
	if WBOT_CfgCarregar() then
		if WBOT_CFG.v[k] == v then return end
		WBOT_CFG.v[k] = v
		uiSetUserConfig(k, v)
		WBOT_CfgGravar()
		return
	end
	uiSetUserConfig(k, v)
end

-- ===== v1.58: log do WBOT =====
-- "-wbotlog" no chat liga/desliga (fica gravado no cfg). Arquivo: <pasta do frm_wbot.lua>/wbot_log_<personagem>.txt
-- Grava: o que o client manda ao servidor por uiPost (do bot E dos cliques do jogador: links de dialogo, entrar/sair de
-- cave, quests), falar com NPC, auto path, aceitar/concluir quest e reviver pedidos pelo bot ou pela interface; os
-- dialogos (links) e janelas de quest que chegam; as mudancas de estado do bot; as pocoes; e, a cada 2 s com o bot
-- ligado, HP/MP/posicao/alvo.
WBOT_LOG_MAX = 3000000      -- bytes; passou disso, o arquivo comeca de novo
WBOT_LOG_ORIG = WBOT_LOG_ORIG or {}    -- funcoes originais do jogo (sobrevive ao -wbotr)

function WBOT_LogLigado()
	return WBOT_GetCfg("WBotLog") == "1"
end

function WBOT_LogArquivo()
	local nome = WBOT_CfgNome() or "sem_nome"
	local limpo = WBOT_NomeArq(nome)
	return WBOT_CFG_DIR .. "wbot_log_" .. limpo .. ".txt"
end

-- v1.180: o -wbotlog nao funciona no client oficial (nenhum wbot_log_* foi criado); estas linhas vao sempre para o
-- arquivo do WBOT_FollowLog (estado do bot, rota da cave, quests, follow)
WBOT_LOG_SEMPRE = {"FOLLOW", "STATE", "ROUTE", "CAVE", "QUEST", "LEAVE", "TRANSPORT", "LOOP", "WALK", "PICK", "ENC", "FAY", "NOFAY", "GUARD", "BAG", "AUCTION", "LOAD", "POT", "PET", "ASTAR", "RECON", "RUN", "ORDER", "GUILD", "LOOT", "GEAR", "TEAM memory", "TEAM list"}
function WBOT_Log(txt)
	local t0 = tostring(txt)
	for _, pf in ipairs(WBOT_LOG_SEMPRE) do
		if string.sub(t0, 1, string.len(pf)) == pf then pcall(WBOT_FollowLog, txt); break end
	end
	if not WBOT_LogLigado() or io == nil or io.open == nil then return end
	local arq = WBOT_LogArquivo()
	local ok, f = pcall(io.open, arq, "a")
	if not ok or f == nil then return end
	if WBOT.logTam == nil then WBOT.logTam = f:seek("end") or 0 end
	if WBOT.logTam > WBOT_LOG_MAX then
		f:close()
		ok, f = pcall(io.open, arq, "w")
		if not ok or f == nil then return end
		WBOT.logTam = 0
	end
	local h = ""
	if os and os.date then h = os.date("%H:%M:%S") end
	local corpo = string.gsub(tostring(txt), "[\r\n]+", " | ")
	local linha = string.format("%s %9.2f %s\n", h, WBOT.relogio or 0, corpo)
	f:write(linha)
	f:close()
	WBOT.logTam = WBOT.logTam + string.len(linha)
end

function WBOT_LogArgs(a, b, c, d, e)
	local t = {a, b, c, d, e}
	local n = 0
	for i = 1, 5 do if t[i] ~= nil then n = i end end
	local out = ""
	for i = 1, n do
		if i > 1 then out = out .. ", " end
		out = out .. tostring(t[i])
	end
	return out
end

-- embrulha uma funcao global do jogo so para registrar a chamada; o original e sempre chamado. Nunca guarda um embrulho
-- do WBOT (de qualquer carga) como original (ver v1.37: embrulho chamando embrulho congelava o client).
WBOT_LOG_FUNCOES = {
	{"uiPost", "POST"}, {"uiUserHelpInteractiveByClassId", "TALK"}, {"uiWorldMap_AutoWalk", "WALK"},
	{"uiTaskAcceptTask", "ACCEPT"}, {"uiTaskFinishTask", "FINISH"}, {"uiUserRevive", "REVIVE"},
}
WBOT_LOG_EMB = {}

function WBOT_LogInstalar()
	if not WBOT_LogLigado() or _G == nil or WBOT_EhEmbrulho == nil then return end
	for _, par in ipairs(WBOT_LOG_FUNCOES) do
		local nome, rotulo = par[1], par[2]
		local atual = _G[nome]
		if type(atual) == "function" and atual ~= WBOT_LOG_EMB[nome] then
			if not WBOT_EhEmbrulho(atual) then WBOT_LOG_ORIG[nome] = atual end
			if WBOT_LOG_ORIG[nome] ~= nil then
				local emb = function(a, b, c, d, e)
					pcall(WBOT_Log, rotulo .. " " .. WBOT_LogArgs(a, b, c, d, e))
					local orig = WBOT_LOG_ORIG[nome]
					if orig == nil or WBOT_EhEmbrulho(orig) then return end
					return orig(a, b, c, d, e)
				end
				WBOT_LOG_EMB[nome] = emb
				_G[nome] = emb
			end
		end
	end
end

function WBOT_LogEvento(event, arg)
	if not WBOT_LogLigado() then return end
	arg = arg or {}
	if event == "event_interactive_with_npc" then
		local texto = arg[2]
		local links = ""
		if type(texto) == "string" then
			texto = string.gsub(texto, "&amp;", "&")
			for l in (string.gmatch or string.gfind)(texto, 'hlink="([^"]*)"') do links = links .. " [" .. l .. "]" end
		end
		WBOT_Log("DIALOG npc=" .. tostring(arg[1]) .. links)
	elseif event == "event_show_task_dialog" then
		WBOT_Log("TASKDLG " .. WBOT_LogArgs(arg[1], arg[2], arg[3], arg[4]))
	elseif event ~= "event_update_task" then
		WBOT_Log("EVENT " .. tostring(event) .. " " .. WBOT_LogArgs(arg[1], arg[2], arg[3], arg[4]))
	end
end

function WBOT_LogComando()
	local liga = not WBOT_LogLigado()
	WBOT_SetCfg("WBotLog", liga and "1" or "0")
	if liga then
		WBOT.logTam = nil
		WBOT_Log("LOG ON - WBOT v" .. WBOT_VERSAO)
		WBOT_LogInstalar()
		uiClientMsg("WBOT log ON: " .. WBOT_LogArquivo(), true)
	else
		uiClientMsg("WBOT log OFF", true)
	end
end

WBOT_Itera = string.gmatch or string.gfind

function WBOT_Constante(nome, padrao)
	local v = _G and _G[nome]
	if type(v) == "number" then return v end
	return padrao
end

-- v1.170: o nivel vem de uiGetMyInfo("Exp") (1o retorno; igual ao frm_user_ex.lua). "Level" nao existe no oficial
-- (devolvia nada = nivel 0: nenhuma linha de teleporte passava e o Follow ia andando)
function WBOT_MeuNivel()
	local ok, lv = pcall(uiGetMyInfo, "Exp")
	lv = ok and tonumber(lv) or nil
	if lv == nil or lv <= 0 then
		local ok2, l2 = pcall(uiGetMyInfo, "Level")
		lv = ok2 and tonumber(l2) or 0
	end
	return lv
end

function WBOT_NomeIgual(a, b)
	a = string.lower(string.gsub(tostring(a or ""), "^%s*(.-)%s*$", "%1"))
	b = string.lower(string.gsub(tostring(b or ""), "^%s*(.-)%s*$", "%1"))
	return a ~= "" and a == b
end

WBOT_EMBRULHOS = WBOT_EMBRULHOS or {}
WBOT_EMBRULHOS = WBOT_EMBRULHOS or {}
-- embrulho da funcao do chat (chat_ex.lua): "-wbot"/"-bot"/"-interface" nao vao para o servidor.
-- O uiInterfaceEnsureSettings (-interface) recarrega o chat e a funcao volta a original: o tick e o proprio
-- -interface chamam WBOT_InstalarChat, que embrulha de novo quando o embrulho sumiu.
-- v1.32: depois de um -wbotr (dofile de novo) o embrulho novo guardava o antigo como "original"; o antigo chama o
-- WBOT_ChatOriginal global (= ele mesmo) e o chat entrava em recursao sem fim: mensagem normal e o proprio -wbotr
-- paravam de funcionar. Agora os embrulhos de qualquer carga ficam marcados e nunca viram o "original".
-- v1.37: o embrulho antigo (v1.30/v1.31) termina em "return WBOT_ChatOriginal(self)", uma chamada de cauda: quando o
-- original guardado era ele mesmo, o Lua girava para sempre (sem estourar a pilha) e o client CONGELAVA (CPU de um
-- nucleo, "Nao respondendo"; visto em 3 clients do usuario em 15/11). A marca da v1.32 so pegava o embrulho da carga
-- anterior. Agora qualquer funcao definida num frm_wbot.lua (qualquer versao, pela origem do debug.getinfo) conta como
-- embrulho e nunca e chamada como "original"; se o original guardado for um embrulho, o chat e recarregado pelo
-- uiInterfaceEnsureSettings (o mesmo que o -interface faz, sem mudar nenhuma opcao) e o embrulho e refeito.
WBOT_EMBRULHOS = WBOT_EMBRULHOS or {}
