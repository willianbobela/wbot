-- WBOT modulo 66_memtime: memoria de time ("Team memory", aba Team).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- ===== v2.283 (pedido do usuario, 29/12): o personagem que loga volta sozinho ao time dele =====
-- So na entrada no mundo, e so depois de WBOT_TMEM_ESPERA (30 s) online: nesse tempo quem caiu pode continuar no time em
-- que estava, ou outra pessoa pode chamar. Ja esta num time = fica nele e o convite do lider nao e nem mandado.
-- Saiu do time por conta propria (alguem do time continua online) = nao e chamado ate entrar de novo no jogo.
-- Memoria: WBotTMem_<mundo> no cfg = "lider;segue;id:nome,id:nome" (os outros; so personagens com o WBOT nesta pasta).
-- Entre os clients: wbot_tmem_<nome>.txt = "seq estado convida|mundo|capitao" + os nomes da minha memoria.
--   estado: 0 esperando os 30 s, 1 pronto para ser chamado, 2 em time, 3 saiu por conta propria, 5 ocupado, 9 desligada
-- Quem chama: o lider guardado (sem time), ou o capitao de um time que ja tem alguem da memoria. O aceite e o do patch
-- (WBOTY<id>): so o convite de quem anunciou no arquivo e esta na minha memoria.
WBOT_TMEM_ESPERA = 30
WBOT_TMEM_ESTAVEL = 30        -- s com o mesmo time para guardar
WBOT_TMEM_DECIDE = 20         -- s depois de ficar sem time para saber se sai por conta propria ou se os outros cairam
WBOT_TMEM_AVISO = 4           -- s entre anunciar e convidar (o outro arma o aceite)
WBOT_TMEM_CONVITE = 8
WBOT_TMEM_VEZES = 4           -- convites seguidos; depois descansa
WBOT_TMEM_DESCANSO = 120
WBOT_TMEM_CAPITAO = 7200      -- s com outro capitao e o lider guardado offline = o capitao novo vira o lider guardado
WBOT_TMEM_BURACO = 60         -- s sem tick = entrou de novo no mundo
WBOT_TMEM = WBOT_TMEM or {}   -- sobrevive ao -wbotr (senao recarregar o bot contaria como entrar no jogo)

function WBOT_TMemLigada()
	return WBOT_GetCfg("WBotTMemOn") ~= "0"
end

function WBOT_TMemLog(s)
	if WBOT_Log then pcall(WBOT_Log, "TEAM memory: " .. s) end
end

function WBOT_TMemMundo()
	return (string.gsub(WBOT_ReconMundo(), "[^%w]", "_"))
end

-- {lider, segue, lista = {{id, nome}}} ou nil
function WBOT_TMemLer()
	local v = WBOT_GetCfg("WBotTMem_" .. WBOT_TMemMundo()) or ""
	if WBOT.tmemTxt == v then return WBOT.tmemVal end
	local _, _, lider, segue, ids = string.find(v, "^(.-);(.-);(.+)$")
	local m = nil
	if lider and lider ~= "" then
		m = {lider = lider, segue = segue ~= "" and segue or nil, lista = {}}
		for id, nome in string.gfind(ids, "(%d+):([^,]+)") do table.insert(m.lista, {id = id, nome = nome}) end
		if table.getn(m.lista) == 0 then m = nil end
	end
	WBOT.tmemTxt, WBOT.tmemVal = v, m
	return m
end

function WBOT_TMemAcha(lista, nome)
	for _, p in ipairs(lista) do if p.nome == nome then return p end end
	return nil
end

-- arquivo de outro personagem deste mundo: {estado, convida, cap, nomes} ou nil (offline, outro mundo, versao antiga)
-- lido uma vez por tick; todos os da memoria e do time sao lidos em TODO tick (WBOT_TMemLerTodos): lido de vez em quando,
-- um arquivo parado que mudou desde a ultima leitura pareceria de alguem online
function WBOT_TMemOutro(agora, nome)
	local L = WBOT.tmemLidos
	if L == nil or L.t ~= agora then L = {t = agora, o = {}}; WBOT.tmemLidos = L end
	if L.o[nome] == nil then L.o[nome] = WBOT_TMemArquivo(agora, nome) or false end
	return L.o[nome] or nil
end

function WBOT_TMemLerTodos(agora, V, M)
	for _, p in ipairs(V and V.lista or {}) do WBOT_TMemOutro(agora, p.nome) end
	for _, m in ipairs(M) do WBOT_TMemOutro(agora, m.nome) end
	for _, n in ipairs(WBOT_TMEM.tinha or {}) do WBOT_TMemOutro(agora, n) end
end

function WBOT_TMemArquivo(agora, nome)
	local l = WBOT_ResetLer(agora, "wbot_tmem_", nome)
	if l == nil then return nil end
	local _, _, st, conv, mundo, cap = string.find(l[1] or "", "^%d+ (%d) ([^|]*)|([^|]*)|(.*)$")
	if st == nil or mundo ~= WBOT_TMemMundo() then return nil end
	local o = {estado = tonumber(st), convida = conv ~= "" and conv or nil, cap = cap, nomes = {}}
	for i = 2, table.getn(l) do
		if string.sub(l[i], 1, 1) == "#" then o.time = string.sub(l[i], 2) else o.nomes[l[i]] = true end      -- #id = time do painel (v3.23)
	end
	return o
end

-- guarda o time em que estou (parado ha WBOT_TMEM_ESTAVEL s com as mesmas pessoas)
function WBOT_TMemGuardar(agora, T, eu, M, capitao)
	local s = capitao
	for _, m in ipairs(M) do s = s .. "/" .. m.nome .. (m.online and "+" or "-") end
	if T.sig ~= s then T.sig, T.sigT = s, agora end
	if agora - T.sigT < WBOT_TMEM_ESTAVEL or agora < (T.guardaProx or 0) then return end
	T.guardaProx = agora + 5
	local V = WBOT_TMemLer()
	local velha = V and V.lista or {}
	local nova, comum = {}, false
	for _, m in ipairs(M) do
		local antes = WBOT_TMemAcha(velha, m.nome)
		if antes then comum = true end
		if antes or WBOT_TMemOutro(agora, m.nome) then table.insert(nova, {id = m.evid, nome = m.nome}) end
	end
	-- time de outra pessoa (o capitao nao e meu personagem) ou sem personagem meu: a memoria fica como estava
	if table.getn(nova) == 0 or (capitao ~= eu and not WBOT_TMemAcha(nova, capitao)) then return end
	local lider = capitao
	if comum then
		-- quem falta e esta offline continua guardado; quem esta online fora do time por escolha (ou noutro time) sai
		for _, p in ipairs(velha) do
			if table.getn(nova) < 4 and not WBOT_TMemAcha(nova, p.nome) then
				local o = WBOT_TMemOutro(agora, p.nome)
				if o == nil or o.estado == 0 or o.estado == 1 or o.estado == 5 then table.insert(nova, p) end
			end
		end
		-- o lider guardado caiu: continua sendo ele (o 36_reconexao devolve a lideranca quando ele volta)
		if V.lider ~= capitao and (V.lider == eu or WBOT_TMemAcha(nova, V.lider)) then
			local on = V.lider == eu or WBOT_TMemOutro(agora, V.lider) ~= nil
			if not on then
				T.capT = T.capT or agora
				if agora - T.capT < WBOT_TMEM_CAPITAO then lider = V.lider end
			end
		else
			T.capT = nil
		end
	end
	local segue = V and comum and V.segue or nil
	if WBOT.followPessoa and WBOT.followPessoa.nome then segue = WBOT.followPessoa.nome end
	if segue and not WBOT_TMemAcha(nova, segue) then segue = nil end
	local ids, nomes = {}, {}
	for _, p in ipairs(nova) do
		table.insert(ids, p.id .. ":" .. p.nome)
		table.insert(nomes, p.nome)
	end
	local v = lider .. ";" .. (segue or "") .. ";" .. table.concat(ids, ",")
	if v ~= (WBOT_GetCfg("WBotTMem_" .. WBOT_TMemMundo()) or "") then
		WBOT_SetCfg("WBotTMem_" .. WBOT_TMemMundo(), v)
		WBOT_TMemLog("saved: leader " .. lider .. ", with " .. table.concat(nomes, ", "))
	end
end

-- v3.23: ele esta no mesmo time do painel que eu? (um personagem pode estar em varios times salvos: vale o que foi aberto)
function WBOT_TMemMesmoTime(o, V) return o.time == nil or V.id == nil or o.time == V.id end

-- posso chamar gente agora? (lider guardado sem time, ou capitao de um time com alguem da memoria)
function WBOT_TMemPossoChamar(agora, V, eu, M, capitao)
	if table.getn(M) > 0 then
		if capitao ~= eu or table.getn(M) >= 4 then return false end
		for _, m in ipairs(M) do if WBOT_TMemAcha(V.lista, m.nome) then return true end end
		return false                                   -- num time com outras pessoas: descarta
	end
	if V.lider ~= eu then return false end
	for _, p in ipairs(V.lista) do
		local o = WBOT_TMemOutro(agora, p.nome)
		if o and o.estado == 2 and WBOT_TMemMesmoTime(o, V) and (o.cap == p.nome or WBOT_TMemAcha(V.lista, o.cap)) then return false end   -- o time ja existe: eles me chamam
	end
	return true
end

-- devolve quem estou chamando (vai no arquivo)
function WBOT_TMemChamar(agora, T, V, eu, M, capitao)
	local C = T.chama
	if C and (not WBOT_TMemPossoChamar(agora, V, eu, M, capitao) or table.getn(M) > C.eram) then
		if table.getn(M) > C.eram then T.free = agora + 3 end
		C, T.chama = nil, nil
	end
	if C == nil and WBOT_TMemPossoChamar(agora, V, eu, M, capitao) then
		for _, p in ipairs(V.lista) do
			local ruim = T.ruim and T.ruim[p.nome] or 0
			if C == nil and agora >= ruim and WBOT_ReconAcha(M, p.nome) == nil then
				local o = WBOT_TMemOutro(agora, p.nome)
				if o and o.estado == 1 and o.nomes[eu] and WBOT_TMemMesmoTime(o, V) then
					C = {nome = p.nome, prox = agora + WBOT_TMEM_AVISO, n = 0, eram = table.getn(M)}
					T.chama, T.free = C, nil
				end
			end
		end
	end
	if C then
		local o = WBOT_TMemOutro(agora, C.nome)
		if o == nil or o.estado ~= 1 or C.n >= WBOT_TMEM_VEZES and agora >= C.prox then
			T.ruim = T.ruim or {}
			T.ruim[C.nome] = agora + ((o and o.estado == 1) and WBOT_TMEM_DESCANSO or 5)
			if table.getn(M) > 0 then T.free = agora + 3 end
			if C.n >= WBOT_TMEM_VEZES then
				-- v2.289: o servidor nao manda outro convite enquanto o 1o estiver sem resposta
				WBOT_TMemLog(C.nome .. " did not accept: an invite box may be open there, or his WBOT.bat is old")
				T.avisei = T.avisei or {}
				if not T.avisei[C.nome] then
					T.avisei[C.nome] = true
					uiClientMsg("WBOT: " .. C.nome .. " did not accept the team invite. Answer the invite box on his client, or open the new WBOT.bat", true)
				end
			end
			T.chama = nil
			return nil
		end
		if agora >= C.prox and C.n < WBOT_TMEM_VEZES then
			C.n, C.prox = C.n + 1, agora + WBOT_TMEM_CONVITE
			WBOT_TMemLog("inviting " .. C.nome .. " (try " .. C.n .. ")")
			pcall(uiTeamInviteByName, C.nome)
		end
		return C.nome
	end
	if T.free and agora >= T.free then
		T.free = nil
		if table.getn(M) > 0 and capitao == eu then
			WBOT_TMemLog("team is back: pick mode Free")
			pcall(uiSendTestEvent, "WBOTF1")
		end
	end
	return nil
end

function WBOT_ReconAcha(M, nome)
	for _, m in ipairs(M) do if m.nome == nome then return m end end
	return nil
end

-- pronto para ser chamado: arma o aceite so para quem anunciou o meu nome e esta na minha memoria
function WBOT_TMemAceitar(agora, T, V, eu)
	for _, p in ipairs(V.lista) do
		local o = WBOT_TMemOutro(agora, p.nome)
		if o and o.convida == eu and WBOT_TMemMesmoTime(o, V) then
			WBOT.tmemArmaAte = agora + 6                -- o 36_reconexao nao troca o aceite enquanto isso
			if agora >= (T.arma or 0) then
				T.arma, T.armado = agora + 3, true
				pcall(uiSendTestEvent, "WBOTY" .. (p.id or "A"))       -- A = o proximo convite (id ainda nao conhecido)
				WBOT_TMemLog("accepting the invite of " .. p.nome)
			end
			return
		end
	end
	WBOT_TMemDesarmar(T)
end

function WBOT_TMemDesarmar(T)
	if T.armado then
		T.armado, T.arma = nil, nil
		pcall(uiSendTestEvent, "WBOTY0")
	end
end

WBOT_TMEM_ATIVO = 7200      -- s que o clique em "Active team" espera o personagem sair da cave
function WBOT_TMemTick(agora)
	local eu = WBOT_CfgNome and WBOT_CfgNome()
	if eu == nil or not (os and os.time) then return end
	local T, s = WBOT_TMEM, os.time()
	-- entrou no mundo: client novo, outro personagem, ou o jogo carregou o mundo de novo. No -wbotr o relogio recomeca
	if T.eu ~= eu or T.entrada ~= WSYS_ENTRADAS or T.visto == nil or s - T.visto > WBOT_TMEM_BURACO then
		T = {eu = eu, entrada = WSYS_ENTRADAS, desde = agora}
		WBOT_TMEM = T
		WBOT_TMemLog("new login of " .. eu .. " (world entry " .. tostring(WSYS_ENTRADAS) .. ")")
		WBOT.tmemCarga = true
	elseif not WBOT.tmemCarga then
		WBOT.tmemCarga = true
		T.desde, T.sigT, T.guardaProx, T.chama, T.ruim, T.free, T.arma, T.capT = agora, agora, 0, nil, nil, nil, nil, nil
		if T.decide then T.decide = agora + WBOT_TMEM_DECIDE end
	end
	T.visto = s
	-- v3.4: o time escolhido no painel de entrada vale no lugar do guardado (69_paineltime)
	local P = WBOT_PTLer(agora)
	local V = P or WBOT_TMemLer()
	local espera = P and WBOT_PT_ESPERA or WBOT_TMEM_ESPERA
	if P and P.chama ~= "" and T.chamaP ~= P.chama then     -- clique novo no painel: quem tinha saido na mao volta a ser chamado
		T.saiu, T.ruim, T.tinha, T.decide = nil, nil, nil, nil
		if s - tonumber(P.chama) < 60 then T.trocaAte = agora + 25 end      -- v3.7: e quem esta noutro time sai dele
		-- v3.28: time ativo: espera sair da cave; vale ate o time ficar certo uma vez
		if WBOT_PTAtivo(P) and s - tonumber(P.chama) < WBOT_TMEM_ATIVO then T.trocaAte = agora + WBOT_TMEM_ATIVO end
		T.chamaP, T.esperaCave, T.mistoT = P.chama, nil, nil
	end
	local M = WBOT_ReconMembros()
	WBOT_TMemLerTodos(agora, V, M)
	local tem = table.getn(M) > 0
	local capitao = eu
	for _, m in ipairs(M) do if m.cap then capitao = m.nome end end
	local estado, convida = 0, nil
	if P == nil and not WBOT_TMemLigada() then
		estado, T.tinha, T.chama, T.decide = 9, nil, nil, nil
		WBOT_TMemDesarmar(T)
	elseif WBOT.reset or WBOT.hellPapel or (WBOT.ligado and WBOT_HellCfg("WBotHlDano")) then
		estado, T.chama = 5, nil                       -- Reset cave / Reset team / Hell Print cuidam do time
	elseif tem then
		estado, T.saiu, T.decide = 2, nil, nil
		WBOT_TMemDesarmar(T)
		T.tinha = {}
		for _, m in ipairs(M) do table.insert(T.tinha, m.nome) end
		pcall(WBOT_TMemGuardar, agora, T, eu, M, capitao)
		V = P or WBOT_TMemLer()
		if P then WBOT_PTTick(agora, P, eu, M, capitao) end
		if T.trocaAte and WBOT_PTAtivo(P) and not WBOT_PTDeFora(P, M) and (eu == P.lider or WBOT_ReconAcha(M, P.lider)) then T.trocaAte = nil end
		if P and T.trocaAte and agora < T.trocaAte and WBOT_PTTimeErrado(agora, P, eu, M, capitao) then
			if agora >= (T.trocaProx or 0) then
				T.trocaProx = agora + 5
				WBOT_TMemLog("panel team: leaving the team of " .. capitao .. " to join " .. P.nome)
				pcall(uiSendTestEvent, "WBOTL")
			end
			T.saindo = agora + 15
		end
		-- quem eu seguia (a ordem do time refeito pode ser outra)
		if V and V.segue and not T.segueOk and WBOT.followPessoa == nil and WBOT_ReconAcha(M, V.segue) then
			WBOT.followPessoa = {nome = V.segue}
		end
		if WBOT.followPessoa then T.segueOk = true end
	else
		T.sig = nil
		if T.saindo and agora < T.saindo then T.tinha, T.decide = nil, nil end      -- sai para trocar de time: nao foi o jogador
		T.saindo = nil
		if T.tinha and T.decide == nil then T.decide = agora + WBOT_TMEM_DECIDE end
		if T.decide then
			estado = 5
			if agora >= T.decide then
				-- alguem do time que acabou continua online, e nao acabou de entrar: eu sai (ou me tiraram)
				local fica = false
				for _, n in ipairs(T.tinha or {}) do
					local o = WBOT_TMemOutro(agora, n)
					if o and (o.estado == 2 or o.estado == 3 or o.estado == 5) then fica = true end
				end
				T.tinha, T.decide, T.saiu, T.desde = nil, nil, fica, agora
				WBOT_TMemLog(fica and "left the team by hand: no invites until the next login" or "the team ended (the others went offline): waiting for them")
			end
		elseif T.saiu then
			estado = 3
		elseif agora - T.desde >= espera and V then
			estado = 1
		end
	end
	if V and (estado == 1 or estado == 2) and agora - T.desde >= espera then
		convida = WBOT_TMemChamar(agora, T, V, eu, M, capitao)
	else
		T.chama = nil
	end
	if estado == 1 and convida == nil then WBOT_TMemAceitar(agora, T, V, eu)
	elseif estado ~= 2 and estado ~= 9 then WBOT_TMemDesarmar(T) end
	local l = estado .. " " .. (convida or "") .. "|" .. WBOT_TMemMundo() .. "|" .. (tem and capitao or "")
	for _, p in ipairs(V and V.lista or {}) do l = l .. "\n" .. p.nome end
	if P then l = l .. "\n#" .. P.id end
	WBOT_ResetGravar("wbot_tmem_", l)
	T.estado, T.convida = estado, convida
	WBOT_TMemDesenhar(agora)
end

-- ----- aba Team -----
function WBOT_TMemTexto(agora)
	local P = WBOT_PTLer(agora)
	local T, V = WBOT_TMEM, P or WBOT_TMemLer()
	if P == nil and not WBOT_TMemLigada() then return "Off" end
	if V == nil then return "No team saved yet (30 s together saves it)" end
	if T.convida then return "Inviting " .. T.convida end
	if T.estado == 0 then return "Rejoins in " .. math.max(0, math.ceil((P and WBOT_PT_ESPERA or WBOT_TMEM_ESPERA) - (agora - (T.desde or agora)))) .. " s: " .. V.lider end
	if T.estado == 1 and V.lider ~= T.eu then return "Waiting for " .. V.lider .. " to invite" end
	if T.estado == 3 then return "You left the team: next login only" end
	local n = {}
	for _, p in ipairs(V.lista) do if p.nome ~= V.lider then table.insert(n, p.nome) end end
	if V.lider ~= T.eu and T.eu then table.insert(n, T.eu) end
	return (P and "Panel: " or "") .. V.lider .. " (leader), " .. table.concat(n, ", ")
end

function WBOT_TMemDesenhar(agora)
	local p = WBOT_Filho("wbTeam")
	if p == nil or not p:getVisible() then return end
	local cb, lb = WBOT_Filho("cbTMem"), WBOT_Filho("lbTMemSt")
	if cb and WBOT.tmemCb ~= WBOT_TMemLigada() then
		WBOT.tmemCb = WBOT_TMemLigada()
		cb:SetChecked(WBOT.tmemCb)
	end
	local s = WBOT_TMemTexto(agora)
	if lb and WBOT.tmemSt ~= s then WBOT.tmemSt = s; lb:SetText(s) end
end

function WBOT_TMemClique(self)
	WBOT_SetCfg("WBotTMemOn", (self:getChecked() == true) and "1" or "0")
	WBOT.tmemCb = nil
	WBOT_TMemDesenhar(WBOT_Agora())
end

function WBOT_TMemEsquecer()
	WBOT_SetCfg("WBotTMem_" .. WBOT_TMemMundo(), "")
	WBOT_TMEM.sigT = WBOT_Agora() + 600      -- no time atual nao guarda de novo na hora
	WBOT_TMemLog("forgotten by the player")
	uiClientMsg("WBOT: saved team forgotten on this character", true)
	WBOT_TMemDesenhar(WBOT_Agora())
end
