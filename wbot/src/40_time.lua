-- WBOT modulo 40_time: Time: arquivos wbot_luta/sync/qdes, lider e membro, quest em time, time na cave, Gather, Defend.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- ===== v1.97: Team / "Sync characters" (painel Team). Os clients do MESMO PC com o WBOT trocam o estado por arquivo
-- (<pasta do frm_wbot.lua>/wbot_sync_<personagem>.txt, linha "seq cena ponto x y"): lider = capitao do time
-- (uiTeamGetMemberInfo, 3o retorno; ninguem capitao = eu). Na rota da cave: o lider espera os membros sincronizados
-- chegarem perto antes de sair de um ponto de caca ou usar o transporte; os membros seguem o ponto do lider (andam
-- ate ele sem parar, nao passam dele) e nao falam com os chefes (o lider fala). Membro sem o arquivo mudar ha
-- WBOT_SYNC_VELHO s (bot parado, fechado, outro PC) nao conta.
WBOT_SYNC_GRAVA = 0.5
WBOT_SYNC_VELHO = 5
WBOT_SYNC_PERTO = 15
WBOT_SYNC_ESPERA_MAX = 40
WBOT_SYNC_SEGUE = 30           -- v1.185: s seguindo sem esperar depois de esperar 40 s por alguem
WBOT_SYNC = {seq = 0, prox = 0, vistos = {}, desenho = 0}

-- v1.156: o painel Team foi esvaziado (vai ser refeito de outro jeito, pedido do usuario). Tudo o que dependia
-- dele fica desligado: Sync, Defend, Gather (arquivo e chat), papel no boss. O codigo antigo continua aqui sem uso.
WBOT_TEAM_OFF = true

-- v1.157: a caixa Team so mostra (nada selecionavel) o papel no time e a vocacao; o bot guarda em WBOT.time para
-- os procedimentos de time que vem depois:
--   WBOT.time = {temTime, souLider, lider = nome, eu = {nome, nivel, classe, chave},
--                membros = {{nome, nivel, classe, chave, online, lider}, ...}}
--   chave da classe: "fada" (Fairy, EV_PARTY_BH), "mago" (Wizard, EM), "monge" (Monk, FM), "assassino" (Assassin, QC),
--   "tamer" (Tamer, XQ); nome = uiLanString("party_xx") do jogo. uiTeamGetMemberInfo(1..4) nao inclui voce; o lider
--   e o membro com is_captain; nenhum = voce.
WBOT_TIME_CLASSES = {{"EV_PARTY_BH", "fada", "party_bh", "Fairy"}, {"EV_PARTY_EM", "mago", "party_em", "Wizard"},
	{"EV_PARTY_FM", "monge", "party_fm", "Monk"}, {"EV_PARTY_QC", "assassino", "party_qc", "Assassin"},
	{"EV_PARTY_XQ", "tamer", "party_xq", "Tamer"}}

function WBOT_TimeClasse(party)
	for _, c in ipairs(WBOT_TIME_CLASSES) do
		local v = _G[c[1]]
		if v ~= nil and party == v then
			local nome = c[4]
			if uiLanString then
				local ok, t = pcall(uiLanString, c[3])
				if ok and t and tostring(t) ~= "" and tostring(t) ~= c[3] then nome = tostring(t) end
			end
			return c[2], nome
		end
	end
	return nil, (party ~= nil) and ("class " .. tostring(party)) or "?"
end

function WBOT_TimeLer()
	local T = {membros = {}, temTime = false, souLider = false}
	local nome, party = nil, nil
	if uiGetMyInfo then
		local ok, n, p = pcall(uiGetMyInfo, "Role")
		if ok then nome, party = n, p end
	end
	local nivel
	if uiGetMyInfo then
		nivel = WBOT_MeuNivel and WBOT_MeuNivel() or nil   -- v1.170: "Exp" (o "Level" nao existe)
		if nivel == 0 then nivel = nil end
	end
	local ch, cn = WBOT_TimeClasse(party)
	T.eu = {nome = nome and tostring(nome) or "?", nivel = nivel, classe = cn, chave = ch}
	if uiTeamGetMemberInfo then
		for i = 1, 4 do
			local ok, _, _, cap, _, online, _, mn, lv, mp = pcall(uiTeamGetMemberInfo, i)
			if ok and mn ~= nil and tostring(mn) ~= "" then
				local k, n2 = WBOT_TimeClasse(mp)
				local lid = (cap == true or (type(cap) == "number" and cap ~= 0))
				table.insert(T.membros, {nome = tostring(mn), nivel = tonumber(lv), classe = n2, chave = k,
					online = (online == true or (type(online) == "number" and online ~= 0)), lider = lid})
				if lid then T.lider = tostring(mn) end
			end
		end
	end
	T.temTime = table.getn(T.membros) > 0
	if T.temTime and T.lider == nil then T.lider = T.eu.nome end
	T.souLider = T.temTime and T.lider == T.eu.nome
	return T
end

function WBOT_TimeTick(agora)
	if agora < (WBOT.timeProx or 0) then return end
	WBOT.timeProx = agora + 1
	WBOT.time = WBOT_TimeLer()
	for _, m in ipairs(WBOT.time.membros) do pcall(WBOT_MembroFora, agora, m.nome) end   -- v2.255: conta o tempo fora
	local t = WBOT_Team()
	if t and t:getVisible() then WBOT_TimeDesenhar() end
end

function WBOT_TimeDesenhar()
	local T = WBOT.time or WBOT_TimeLer()
	WBOT.time = T
	local L = {}
	local papel = "No team"
	if T.temTime then papel = T.souLider and "Leader" or "Member" end
	L[1] = "You: " .. T.eu.nome .. " - " .. papel
	L[2] = "Class: " .. tostring(T.eu.classe) .. (T.eu.nivel and ("  (lv " .. T.eu.nivel .. ")") or "")
	local function hoje(nome)                          -- v2.267: quests de guilda entregues hoje
		local okD, s = pcall(WBOT_DiaTexto, nome)
		return (okD and s ~= "") and ("  [" .. s .. "]") or ""
	end
	L[2] = L[2] .. hoje(T.eu.nome)
	if T.temTime then
		L[3] = "Team (" .. (table.getn(T.membros) + 1) .. "):" .. (T.souLider and "" or (" leader " .. tostring(T.lider)))
		for i = 1, 4 do
			local m = T.membros[i]
			if m then
				local s = m.nome .. " - " .. tostring(m.classe)
				if m.nivel then s = s .. " lv " .. m.nivel end
				if m.lider then s = s .. " (leader)" end
				if not m.online then s = s .. " (offline)" end
				local okF, fora, porque = pcall(WBOT_MembroFora, WBOT_Agora(), m.nome)
				fora = okF and fora
				if fora then s = s .. (porque == "far" and " (far away)" or " (not with us)") end
				L[3 + i] = s .. hoje(m.nome)
				local cb = WBOT_Filho("cbTmA" .. i)
				if cb then cb:SetChecked(not fora); cb:Show() end
			end
		end
	end
	for i = 1, 4 do                                    -- v2.255
		local cb = WBOT_Filho("cbTmA" .. i)
		if cb and L[3 + i] == nil then cb:Hide() end
	end
	local dica = WBOT_Filho("lbTmDica")
	if dica then if T.temTime then dica:Show() else dica:Hide() end end
	for i = 1, 7 do
		local lb = WBOT_Filho("lbTm" .. i)
		if lb then lb:SetText(L[i] or "") end
	end
	pcall(WBOT_FollowNomes)   -- v1.162
end

-- grava o meu alvo de luta (todo WBOT ligado grava; quem me segue le)
-- v1.163: grava sempre que o WBOT esta carregado (bot ligado ou nao), com a posicao: "seq id cena x y". A posicao do
-- uiWorldMap_GetSelfTeamOtherPlayerInfo nao vale dentro de cave (teste: o membro do lado, na Happiness Hall, vinha
-- como Black Wind Camp -343,-289 e o auto path falhava sem parar). Bot parado: luta = alvo vivo cujo HP caiu nos
-- ultimos WBOT_FOLLOW_LUTA s (o jogador esta batendo nele).
-- v1.188: id de objeto que e eu ou alguem do meu time (a Fay seleciona aliados para curar; esse "alvo" nao pode ir
-- para os arquivos de luta/sync nem ser atacado pelos outros)
function WBOT_IdAmigo(id)
	if id == nil or id == 0 then return false end
	local ok, meu = pcall(uiGetMyInfo, "ObjectId")
	if ok and meu ~= nil and tonumber(meu) == tonumber(id) then return true end
	if uiTeamGetMemberInfo then
		for n = 1, 4 do
			local ok2, _, mid = pcall(uiTeamGetMemberInfo, n)
			if ok2 and mid ~= nil and tonumber(mid) == tonumber(id) then return true end
		end
	end
	if WBOT.fay and WBOT.fay.alvo == id then return true end
	return false
end

-- v1.188: alvo de outro WBOT so vale se for inimigo
function WBOT_AlvoDeOutro(id)
	if id == nil or id == 0 or WBOT_IdAmigo(id) or WBOT_ParedeId(WBOT_Agora(), id) then return nil end   -- v2.279: parede
	return id
end

function WBOT_SyncLigado()
	if WBOT_TEAM_OFF then return false end
	return WBOT_GetCfg("WBotSync") == "1"
end

function WBOT_SyncArq(nome)
	local limpo = WBOT_NomeArq(nome)
	return WBOT_CFG_DIR .. "wbot_sync_" .. limpo .. ".txt"
end

-- membros do time (sem mim), nome do lider, meu nome
function WBOT_SyncTime()
	local me = WBOT_CfgNome()
	local membros, lider = {}, nil
	if uiTeamGetMemberInfo == nil then return membros, nil, me end
	for i = 1, 4 do
		local ok, _, _, cap, _, online, _, nome = pcall(uiTeamGetMemberInfo, i)
		if ok and nome ~= nil and tostring(nome) ~= "" then
			table.insert(membros, {nome = tostring(nome), online = online})
			if cap == true or (type(cap) == "number" and cap ~= 0) then lider = tostring(nome) end
		end
	end
	if table.getn(membros) > 0 and lider == nil then lider = me end
	return membros, lider, me
end

-- v2.85 (log do usuario: o membro ia e voltava): os arquivos do time sao regravados a cada 0,5 s por outro client; a
-- leitura no meio da gravacao vem vazia (ou o arquivo nem existe naquele instante) e o membro achava que o lider tinha
-- parado: num tick ia fazer a quest propria ("Going to <alvo>"), no seguinte voltava a seguir. Agora a leitura que vem
-- vazia/sem numero devolve a ultima boa do mesmo arquivo por ate WBOT_ARQ_MEMORIA s.
WBOT_ARQ_MEMORIA = 3
WBOT_ARQ_CACHE = WBOT_ARQ_CACHE or {}
function WBOT_LerLinhas(arq, n)
	if io == nil or io.open == nil or arq == nil then return nil end
	local agora = WBOT.relogio or 0
	local ls = {}
	local ok, f = pcall(io.open, arq, "r")
	if ok and f then
		for i = 1, (n or 1) do ls[i] = f:read("*l") end
		f:close()
	end
	if ls[1] ~= nil and string.find(ls[1], "%d") then
		WBOT_ARQ_CACHE[arq] = {ls = ls, quando = agora}
		return ls
	end
	local c = WBOT_ARQ_CACHE[arq]
	if c and agora - c.quando <= WBOT_ARQ_MEMORIA then return c.ls end
	if ok and f then return ls end   -- arquivo existe e esta vazio de verdade
	return nil
end

-- estado de um membro: {cena, i, x, y} se o arquivo dele mudou nos ultimos WBOT_SYNC_VELHO s, senao nil
function WBOT_SyncLer(agora, nome)
	if io == nil or io.open == nil or nome == nil then return nil end
	local ls = WBOT_LerLinhas(WBOT_SyncArq(nome), 1)
	if ls == nil then return nil end
	local l = ls[1]
	local _, _, seq, c, i, x, y = string.find(l or "", "^(%d+) (%-?%d+) (%-?%d+) (%-?%d+) (%-?%d+)")
	if seq == nil then return nil end
	local _, _, atk = string.find(l or "", "^%d+ %-?%d+ %-?%d+ %-?%d+ %-?%d+ (%d+)")   -- v1.107
	local _, _, luta = string.find(l or "", "^%d+ %-?%d+ %-?%d+ %-?%d+ %-?%d+ %d+ (%d+)")   -- v1.108
	local _, _, qa = string.find(l or "", "^%d+ %-?%d+ %-?%d+ %-?%d+ %-?%d+ %d+ %d+ (%d+)")   -- v1.119
	local _, _, pp = string.find(l or "", "^%d+ %-?%d+ %-?%d+ %-?%d+ %-?%d+ %d+ %d+ %d+ (%d+)")   -- v1.137: papel no boss
	local v = WBOT_SYNC.vistos[nome]
	if v == nil or v.seq ~= seq then
		v = {seq = seq, quando = agora}
		WBOT_SYNC.vistos[nome] = v
	end
	if agora - v.quando > WBOT_SYNC_VELHO then return nil end
	return {tonumber(c), tonumber(i), tonumber(x), tonumber(y), tonumber(atk or "0") or 0, tonumber(luta or "0") or 0, tonumber(qa or "0") or 0, tonumber(pp or "0") or 0}
end

-- grava o meu estado (ponto = indice na rota da cave, 0 fora dela); chamado pelo tick
-- v1.185: time no modo Quest (pedido do usuario): o lider (capitao) faz a rota de quests; os membros pegam a mesma quest
-- (se der), senao acompanham o lider e ajudam (o Sync da v1.119-1.148, religado so para isso; WBotTimeQuest = "0"
-- desliga). Quest aceita e DESMARCADA no painel de qualquer um do time = todos ignoram (wbot_qdes_<nome>.txt).
-- v2.221 (usuario: Char25 com uma quest marcada, "Start quests", foi pegar a 459 do lider e entrou na cave dela: "era so
-- ele completar a quest"): caixa "Team: do the leader's quests" (cbQLider, WBotQLider, desligada por padrao) no OPTIONS
-- da aba Quest. Desligada, o membro no modo Quest faz so as quests dele, sem seguir o lider, e o lider nao espera por
-- ele (nao grava o wbot_sync_). Quem segue pelo Follow nao muda.
function WBOT_QLiderLigado()
	return WBOT_GetCfg("WBotQLider") == "1"
end

function WBOT_QSozinho()   -- modo Quest por conta propria (so vale para quem nao e o capitao)
	return WBOT.ligado and WBOT.modoQuest and not WBOT_SyncLigado() and not WBOT_QLiderLigado()
end

function WBOT_QLiderClique(self)
	WBOT_SetCfg("WBotQLider", (self:getChecked() == true) and "1" or "0")
	-- comeca limpo: larga o que estava fazendo pelo lider (ou por conta propria)
	WBOT.syncQ, WBOT.syncAcompanha, WBOT.syncSoEntrega, WBOT.qAtual = nil, nil, nil, nil
	if WBOT.qProx and WBOT.qProx.sync then WBOT.qProx = nil end
	if WBOT.ligado and WBOT.modoQuest then WBOT_IrFim() end
end

function WBOT_TimeQuestLigado()
	return WBOT_GetCfg("WBotTimeQuest") ~= "0"
end

function WBOT_QDesArq(nome)
	local limpo = WBOT_NomeArq(tostring(nome))
	return WBOT_CFG_DIR .. "wbot_qdes_" .. limpo .. ".txt"
end

-- quests aceitas e desmarcadas por alguem do time (inclusive eu): {[id] = true}
function WBOT_TimeDesligadas(agora)
	if WBOT.timeDesAte and agora < WBOT.timeDesAte then return WBOT.timeDes or {} end
	WBOT.timeDesAte = agora + 2
	local t = {}
	local nomes = {}
	local me = WBOT_CfgNome()
	if me then table.insert(nomes, me) end
	if uiTeamGetMemberInfo then
		for i = 1, 4 do
			local ok, _, _, _, _, _, _, nome = pcall(uiTeamGetMemberInfo, i)
			if ok and nome ~= nil and tostring(nome) ~= "" then table.insert(nomes, tostring(nome)) end
		end
	end
	for _, n in ipairs(nomes) do
		if n == me or WBOT_SyncLer(agora, n) then          -- so de quem esta com o WBOT vivo
			local ok, f = pcall(io.open, WBOT_QDesArq(n), "r")
			if ok and f then
				local l = f:read("*l") or ""
				f:close()
				for id in WBOT_Itera(l, "(%d+)") do t[tonumber(id)] = true end
			end
		end
	end
	WBOT.timeDes = t
	return t
end

-- ===== v2.70: time pega as MESMAS quests (pedido do usuario: "o lider nao esta esperando") =====
-- wbot_qtem_<nome>.txt: linha 1 = quests aceitas (na ordem da lista do jogo); linha 2 = quests do lider que eu nao
-- consigo pegar (ja terminei, sem NPC nos dados da rota, ou fui ao NPC e nao consegui). O membro pega todas as do lider
-- (a que ele esta fazendo primeiro); o lider, parado, espera ate WBOT_QTEM_ESPERA s por membro e quest.
WBOT_QTEM_ESPERA = 120

function WBOT_QTemArq(nome)
	local limpo = WBOT_NomeArq(tostring(nome))
	return WBOT_CFG_DIR .. "wbot_qtem_" .. limpo .. ".txt"
end

-- {lista = {ids na ordem}, tem = {[id] = true}, nao = {[id] = true}} ou nil
function WBOT_QTemLer(nome)
	if io == nil or io.open == nil or nome == nil then return nil end
	local ls = WBOT_LerLinhas(WBOT_QTemArq(nome), 5)   -- v2.85
	if ls == nil then return nil end
	local l1 = ls[1] or ""
	local l2 = ls[2] or ""
	local l3 = ls[3] or ""
	local r = {lista = {}, tem = {}, nao = {}, pronta = {}, feita = {}, pede = {}}
	for nm, id in WBOT_Itera(ls[5] or "", "([^,:]+):(%d+)") do r.pede[nm] = tonumber(id) end   -- v2.131
	for id in WBOT_Itera(ls[4] or "", "(%d+)") do r.feita[tonumber(id)] = true end   -- v2.93
	for id in WBOT_Itera(l1, "(%d+)") do
		local n = tonumber(id)
		table.insert(r.lista, n); r.tem[n] = true
	end
	for id in WBOT_Itera(l2, "(%d+)") do r.nao[tonumber(id)] = true end
	for id in WBOT_Itera(l3, "(%d+)") do r.pronta[tonumber(id)] = true end   -- v2.86
	return r
end

-- a quest do lider que eu nao consigo pegar? (tentativa em andamento nao conta)
function WBOT_QTemNaoPosso(agora, q)
	if uiTaskIsFinished(q) == true and not WBOT_QRepetivel(q) then return true end
	if WBOT_TimeDesligadas(agora)[q] then return true end
	if not WBOT_QDadorLoc(q) then return true end   -- v2.113
	if WBOT.followNaoPode and (WBOT.followNaoPode[q] or 0) > agora then return true end   -- v2.277
	if WBOT.syncPular and (WBOT.syncPular[q] or 0) > agora and not (WBOT.qProx and WBOT.qProx.alvo == q) then return true end
	return false
end

function WBOT_QTemGravar(agora, me, sempre)
	if not sempre and not (WBOT.ligado and WBOT.modoQuest) then return end   -- v2.94: sempre = Follow
	local tem = {}
	local temSet = {}
	local pronta = {}   -- v2.86: quests com o objetivo completo (prontas para entregar)
	for _, v in ipairs(WBOT_QLista()) do
		table.insert(tem, v[1]); temSet[v[1]] = true
		if uiTaskCanFinishTask(v[1]) == true then table.insert(pronta, v[1]) end
	end
	-- v2.93: quest que estava pronta e saiu da minha lista = entreguei agora (linha 4; o time confere quem falta entregar)
	local F = WBOT.qEntregueAgora or {}
	WBOT.qEntregueAgora = F
	for q in pairs(WBOT.qProntaAntes or {}) do
		if not temSet[q] then F[q] = agora end
	end
	WBOT.qProntaAntes = {}
	for _, q in ipairs(pronta) do WBOT.qProntaAntes[q] = true end
	local feita = {}
	for q, quando in pairs(F) do
		if not temSet[q] and agora - quando <= WBOT_QFEITA_VALE then table.insert(feita, q) end
	end
	for _, q in ipairs(tem) do F[q] = nil end
	local nao = {}
	local papel, _, _, liderNome = WBOT_SyncPapel(agora)
	if papel == "membro" then
		local L = WBOT_QTemLer(liderNome)
		for _, q in ipairs((L and L.lista) or {}) do
			if not temSet[q] and WBOT_QTemNaoPosso(agora, q) then table.insert(nao, q) end
		end
	end
	-- v2.131: linha 5 = "membro:quest" que o lider esta esperando pegar
	local pede = ""
	-- v3.24: o lider so anuncia como prontas as que esta fazendo (o membro ia sozinho fazer uma que o lider desmarcou)
	if papel == "lider" and WBOT.ligado and WBOT.modoQuest then
		local p2 = {}
		for _, q in ipairs(pronta) do if WBOT_QConta(q) then table.insert(p2, q) end end
		pronta = p2
	end
	local P = WBOT.qTemPede
	if P and agora < P[3] then pede = string.gsub(tostring(P[1]), "[,:]", "_") .. ":" .. P[2] end
	local ok, f = pcall(io.open, WBOT_QTemArq(me), "w")
	if ok and f then
		f:write(table.concat(tem, ",") .. "\n" .. table.concat(nao, ",") .. "\n" .. table.concat(pronta, ",") .. "\n"
			.. table.concat(feita, ",") .. "\n" .. pede .. "\n")
		f:close()
	end
end

-- membro: proxima quest do lider para pegar (a que ele esta fazendo primeiro), ou nil
function WBOT_QTemPegar(agora, liderNome, qLider)
	local L = WBOT_QTemLer(liderNome)
	local lista = {}
	if qLider then table.insert(lista, qLider) end
	for _, q in ipairs((L and L.lista) or {}) do table.insert(lista, q) end
	for _, q in ipairs(lista) do
		if not WBOT_QAceitaJa(q) and not WBOT_QTemNaoPosso(agora, q) then return q end
	end
	return nil
end

-- v2.86 (print do usuario: o lider terminou "The Test of Green Scarp" e foi entregar com a Char9 ainda 0/1): o lider so
-- segue (entregar, outra quest) depois que TODOS do time com o WBOT ligado e com a mesma quest tem o objetivo completo.
-- Espera ate WBOT_QFIM_ESPERA s por membro e quest; enquanto isso caca ali (ajuda nos mobs). O membro que falta faz o
-- objetivo dele sozinho (WBOT_QFimMinha).
WBOT_QFIM_ESPERA = 300
WBOT_QESPERA_ESQUECE = 1800   -- v2.133: espera vencida so recomeca depois de 30 min sem conferir
WBOT_QFEITA_VALE = 900   -- v2.93: s em que a quest que entreguei ainda e conferida nos outros

-- lider: membro com uma quest que eu ja completei e ele nao -> nome, quest
function WBOT_QFimFalta(agora, membros)
	local prontas = {}
	for _, v in ipairs(WBOT_QLista()) do
		-- v3.24 (Char34: 300 s "waiting Char38 to finish quest 85", que ele nem tinha marcado): so as quests que estou fazendo
		if uiTaskCanFinishTask(v[1]) == true and WBOT_QConta(v[1]) and not WBOT_TimeDesligadas(agora)[v[1]] then table.insert(prontas, v[1]) end
	end
	-- v2.93 (log: o lider entregou a 36 e foi embora com a fada ainda por entregar): tambem as que ja entreguei
	local feitas = {}
	for q, quando in pairs(WBOT.qEntregueAgora or {}) do
		if agora - quando <= WBOT_QFEITA_VALE and WBOT_QConta(q) and not WBOT_TimeDesligadas(agora)[q] then feitas[q] = true; table.insert(prontas, q) end
	end
	if table.getn(prontas) == 0 then return nil end
	WBOT.qFimEsp = WBOT.qFimEsp or {}
	for _, m in ipairs(membros or {}) do
		if WBOT_SyncLer(agora, m.nome) then
			local M = WBOT_QTemLer(m.nome)
			if M then
				for _, q in ipairs(prontas) do
					if M.tem[q] and (feitas[q] or not M.pronta[q]) then
						local k = m.nome .. ":" .. q
						local e = WBOT.qFimEsp[k]
						-- v2.133 (log do Char25: 1h10 esperando o Char28 terminar a 112): antes um intervalo de 10 s sem
						-- conferir (luta, entrega) recomecava a conta dos 300 s; agora so esquece depois de 30 min
						if e == nil or agora - e.ult > WBOT_QESPERA_ESQUECE then e = {desde = agora}; WBOT.qFimEsp[k] = e end
						e.ult = agora
						if agora - e.desde < WBOT_QFIM_ESPERA then return m.nome, q, M.pronta[q] end
						if not e.avisou then
							e.avisou = true
							WBOT_Log("QUEST team: gave up waiting " .. m.nome .. " to finish quest " .. q .. " (" .. WBOT_QFIM_ESPERA .. " s)")
						end
					end
				end
			end
		end
	end
	return nil
end

-- membro: quest que o lider ja completou e eu ainda nao (faco o objetivo sozinho) -> id, ou nil
function WBOT_QFimMinha(agora, liderNome)
	local L = WBOT_QTemLer(liderNome)
	if L == nil then return nil end
	for _, v in ipairs(WBOT_QLista()) do
		local q = v[1]
		if (L.pronta[q] or L.feita[q]) and uiTaskCanFinishTask(q) ~= true and not WBOT_TimeDesligadas(agora)[q]
				and ((WBOT.qPular or {})[q] or 0) <= agora then
			return q
		end
	end
	return nil
end

-- v2.93: membro: quest pronta que o lider ja entregou: entrega antes de qualquer outra coisa, a qualquer distancia (antes
-- ia pegar a proxima, que o NPC so oferece depois desta). Ate WBOT_QFIM_ESPERA s por quest -> id, ou nil
function WBOT_QEntregarMinha(agora, liderNome)
	local L = WBOT_QTemLer(liderNome)
	if L == nil then return nil end
	WBOT.qEntMinha = WBOT.qEntMinha or {}
	for _, v in ipairs(WBOT_QLista()) do
		local q = v[1]
		if L.feita[q] and uiTaskCanFinishTask(q) == true and not WBOT_TimeDesligadas(agora)[q] then
			WBOT.qEntMinha[q] = WBOT.qEntMinha[q] or agora
			if agora - WBOT.qEntMinha[q] < WBOT_QFIM_ESPERA then return q end
		else
			WBOT.qEntMinha[q] = nil
		end
	end
	return nil
end

-- lider: membro que ainda nao pegou uma quest minha que ele pode pegar -> nome, quest
function WBOT_QTemFalta(agora, membros)
	local minhas = {}
	for _, v in ipairs(WBOT_QLista()) do
		if WBOT_QConta(v[1]) and not WBOT_TimeDesligadas(agora)[v[1]] then table.insert(minhas, v[1]) end
	end
	if table.getn(minhas) == 0 then return nil end
	WBOT.qTemEsp = WBOT.qTemEsp or {}
	for _, m in ipairs(membros or {}) do
		if WBOT_SyncLer(agora, m.nome) then
			local M = WBOT_QTemLer(m.nome)
			if M then
				for _, q in ipairs(minhas) do
					if not M.tem[q] and not M.nao[q] then
						local k = m.nome .. ":" .. q
						local e = WBOT.qTemEsp[k]
						if e == nil or agora - e.ult > WBOT_QESPERA_ESQUECE then e = {desde = agora}; WBOT.qTemEsp[k] = e end
						e.ult = agora
						if agora - e.desde < WBOT_QTEM_ESPERA then return m.nome, q end
						if not e.avisou then
							e.avisou = true
							WBOT_Log("QUEST team: gave up waiting " .. m.nome .. " to take quest " .. q .. " (" .. WBOT_QTEM_ESPERA .. " s)")
						end
					end
				end
			end
		end
	end
	return nil
end

function WBOT_SyncTick(agora)
	if WBOT_TEAM_OFF and not WBOT_TimeQuestLigado() then return end
	if not (WBOT_SyncLigado() or WBOT_DefLigado() or WBOT.ligado) or agora < WBOT_SYNC.prox then return end
	WBOT_SYNC.prox = agora + WBOT_SYNC_GRAVA
	local me = WBOT_CfgNome()
	if me == nil or io == nil or io.open == nil then return end
	if WBOT_QSozinho() and WBOT_TimeQuestLigado() then   -- v2.221: por conta propria: o lider nao me espera
		local ms, lid = WBOT_SyncTime()
		if lid and lid ~= me then
			pcall(WBOT_QTemGravar, agora, me)
			return
		end
	end
	local c, x, y = WBOT_Posicao()
	local i = 0
	if WBOT.ligado and WBOT.qRota and WBOT.qRota.cena == c and agora < (WBOT.rotaCaveAte or 0) then i = WBOT.qRota.i end
	WBOT_SYNC.seq = WBOT_SYNC.seq + 1
	local ok, f = pcall(io.open, WBOT_SyncArq(me), "w")
	if ok and f then
		-- v1.107: 6o campo = mob que esta batendo em mim (perdi HP nos ultimos s e tenho alvo vivo), 0 = ninguem
		local atk, luta = 0, 0
		local tid, _, _, _, _, _, _, _, thp = WBOT_AlvoInfo()
		if tid and tid ~= 0 and thp and thp > 0 then
			if agora < (WBOT.atacadoAte or 0) then atk = tid end
			if WBOT.ligado and agora - (WBOT.ultLuta or -999) < WBOT_BATALHA_FIM then luta = tid end   -- v1.108
			if WBOT_IdAmigo(tid) then atk, luta = 0, 0 end   -- v1.188: aliado selecionado (cura) nao e alvo
		end
		local qa = (WBOT.ligado and WBOT.modoQuest and (WBOT.syncAcompanha or WBOT.qAtual)) or 0   -- v1.119 (v1.127: acompanhando)
		f:write(string.format("%d %d %d %d %d %d %d %d %d\n", WBOT_SYNC.seq, c or 0, i, math.floor(x or 0), math.floor(y or 0), atk, luta, qa, WBOT_BossPapelNum()))
		pcall(WBOT_QTemGravar, agora, me)   -- v2.70: quests aceitas (o lider espera o time pegar as mesmas)
		if WBOT.qSel then   -- v1.185: aceitas e desmarcadas (v2.83: so as desmarcadas clicando no painel)
			local des = {}
			local clicadas = WBOT_QDesCarregar()
			for _, v in ipairs(WBOT_QLista()) do if not WBOT.qSel[v[1]] and clicadas[v[1]] then table.insert(des, v[1]) end end
			local ok2, f2 = pcall(io.open, WBOT_QDesArq(me), "w")
			if ok2 and f2 then f2:write(table.concat(des, ",") .. "\n"); f2:close() end
		end
		f:close()
	end
	local t = WBOT_Team and WBOT_Team()
	if t and t:getVisible() and agora >= WBOT_SYNC.desenho then
		WBOT_SYNC.desenho = agora + 1
		pcall(WBOT_TeamDesenhar, agora)
	end
end

-- papel na sincronia: "lider", "membro" (com o estado do lider) ou nil (sem sync / sem time)
function WBOT_SyncPapel(agora)
	if not (WBOT_SyncLigado() or WBOT_TimeQuestLigado()) then return nil end
	local membros, lider, me = WBOT_SyncTime()
	if lider == nil or me == nil then return nil end
	if lider == me then return "lider", nil, membros end
	if WBOT_QSozinho() then return nil end   -- v2.221
	return "membro", WBOT_SyncLer(agora, lider), membros, lider
end

-- lider: alguem do time sincronizado na mesma cena esta longe do ponto p? -> nome dele
function WBOT_SyncFalta(agora, membros, cena, p)
	if membros and membros.caveTime then   -- v1.181: posicoes dos wbot_luta_<nome>.txt
		for _, m in ipairs(membros) do
			if m.pos and m.pos[1] == cena then
				local dx, dy = m.pos[2] - p[1], m.pos[3] - p[2]
				if math.sqrt(dx * dx + dy * dy) > WBOT_SYNC_PERTO then return m.nome end
			end
		end
		return nil
	end
	for _, m in ipairs(membros or {}) do
		local s = WBOT_SyncLer(agora, m.nome)
		if s and s[1] == cena then
			local dx, dy = s[3] - p[1], s[4] - p[2]
			if math.sqrt(dx * dx + dy * dy) > WBOT_SYNC_PERTO then return m.nome end
		end
	end
	return nil
end

-- lider: espera (true) enquanto alguem do time esta longe do ponto, ate WBOT_SYNC_ESPERA_MAX s nesse ponto
-- v2.27: caixa "Wait for team members" (WBotEsperaTime, marcada se nunca mexida). Desmarcada, o lider nao espera
-- ninguem (pontos e acoes da rota da cave, modo Quest em time); os membros continuam seguindo/ajudando o lider.
function WBOT_EsperaTimeLigado()
	return WBOT_GetCfg("WBotEsperaTime") ~= "0"
end

function WBOT_EsperaTimeClique(self)
	WBOT_SetCfg("WBotEsperaTime", (self:getChecked() == true) and "1" or "0")
end

function WBOT_SyncEspera(agora, R, membros, cena, p)
	if not WBOT_EsperaTimeLigado() then return false end
	local quem = WBOT_SyncFalta(agora, membros, cena, p)
	if quem == nil then return false end
	if R.syncPonto ~= R.i then R.syncPonto, R.syncDesde = R.i, agora end
	if agora - (R.syncDesde or agora) >= (membros.espera or WBOT_SYNC_ESPERA_MAX) then return false end
	WBOT_Estado((membros.caveTime and "Team: waiting " or "Sync: waiting ") .. quem)
	return true
end

-- ===== v1.181: TIME JUNTO NA CAVE (pedido do usuario: "muitos players ficando para tras, eles tem que matar juntos").
-- Automatico (desliga com WBotCaveTime = "0"): time + membros com o WBOT carregado na mesma cave (wbot_luta_<nome>.txt
-- com a cena e o ponto da rota, campos 10-11). Lider = capitao do time (uiTeamGetMemberInfo; sem capitao entre os
-- outros = eu). Lider: antes de sair de um ponto de caca e de qualquer acao (boss/falar/transporte) espera todos a ate
-- WBOT_SYNC_PERTO (15), no maximo WBOT_SYNC_ESPERA_MAX (40 s) por ponto. Membro: nao passa do ponto do lider (espera
-- nele), atras corre pela rota ate ele (so luta se apanhar) e, a ate WBOT_CTIME_AJUDA do lider, ataca o alvo dele.
WBOT_CTIME_AJUDA = 30

-- papel, {cena, ponto do lider}, membros (lider) e info (membro: lider, pos, alvo)
function WBOT_CaveTime(agora, cena)
	if WBOT_GetCfg("WBotCaveTime") == "0" or uiTeamGetMemberInfo == nil then return nil end
	local lider, membros = nil, {caveTime = true}
	for n = 1, 4 do
		local ok, _, _, capitao, _, online, _, nome = pcall(uiTeamGetMemberInfo, n)
		if ok and nome ~= nil and tostring(nome) ~= "" then
			nome = tostring(nome)
			local idl, pos, _, _, rota, apanhando = WBOT_FollowLerLuta(agora, nome)
			local m = {nome = nome, pos = pos, rota = rota, alvo = idl, apanhando = apanhando,
				capitao = (capitao == true or capitao == 1)}
			-- v2.25: so quem RODA a rota dessa cave (campos 10-11 do arquivo); WBOT so carregado na entrada (cena/ponto
			-- 0 0) fazia o lider esperar 40 s em cada acao (log da Fantasy Palace: "Team: waiting Char16")
			if pos and pos[1] == cena and idl ~= nil and rota and rota[1] == cena and not WBOT_MembroFora(agora, nome) then table.insert(membros, m) end
			if m.capitao then lider = m end
		end
	end
	if table.getn(membros) == 0 then return nil end
	if lider == nil then return "lider", nil, membros end          -- o capitao sou eu
	if not (lider.pos and lider.pos[1] == cena and lider.alvo ~= nil) then return nil end   -- lider fora/sem WBOT
	local info = {lider = lider.nome, pos = lider.pos, alvo = lider.alvo}
	local lid = (lider.rota and lider.rota[1] == cena) and {cena, lider.rota[2]} or nil
	return "membro", lid, membros, info
end

-- ===== v2.32: alguem do time em combate na rota da cave (pedido do usuario: "esta seguindo a rota sem verificar se
-- tem algum membro do time em combate"). Membro da lista do WBOT_CaveTime (roda a rota desta cave) com alvo de luta
-- (campo 2 do wbot_luta_<nome>.txt) a ate WBOT_CTIME_AJUDA, ou apanhando (campo 12) a ate WBOT_CTIME_AJUDA_SEM_ALVO.
-- Mais longe, ate WBOT_CTIME_COMBATE_LONGE: devolvido a parte (quem chama volta pela rota ate ele).
WBOT_CTIME_AJUDA_SEM_ALVO = 15
WBOT_CTIME_COMBATE_LONGE = 80

function WBOT_CaveTimeCombate(agora, membros, cc, cx, cy)
	local perto, longe = nil, nil
	if cx == nil then return nil end
	for _, m in ipairs(membros or {}) do
		local alvo = WBOT_AlvoDeOutro(m.alvo)
		if m.pos and m.pos[1] == cc and (alvo or m.apanhando) then
			local d = math.sqrt((cx - m.pos[2]) * (cx - m.pos[2]) + (cy - m.pos[3]) * (cy - m.pos[3]))
			local lim = alvo and WBOT_CTIME_AJUDA or WBOT_CTIME_AJUDA_SEM_ALVO
			local x = {nome = m.nome, alvo = alvo, d = d, pos = m.pos, rota = m.rota}
			if d <= lim then
				if perto == nil or d < perto.d then perto = x end
			elseif d <= WBOT_CTIME_COMBATE_LONGE then
				if longe == nil or d < longe.d then longe = x end
			end
		end
	end
	return perto, longe
end

-- ===== v1.137: BOSS na rota da cave (2 amarelo do desenho do usuario; acao "boss" da WBOT_CAVE_ACAO). Papel de cada
-- personagem (painel Team, WBotBossPapel): "tank" vai primeiro e ataca; "fada" fica no ponto e cura (a Fay do WBOT,
-- se ligada), nunca ataca o boss; "damage" espera WBOT_BOSS_DANO_ESPERA s depois de o tank comecar (senao o boss vira
-- para ele); "carregado" fica no ponto anterior ate o boss morrer e depois segue. Sem papel = ataca como sempre. O time
-- so vai ao ponto do boss sem mob batendo nele nem em ninguem do time (arquivos do Sync). Boss morto = a quest nao pede
-- mais o nome dele, ou ele sumiu com o personagem no ponto.
WBOT_BOSS_DANO_ESPERA = 5
WBOT_BOSS_PAPEIS = {"tank", "fada", "damage", "carregado"}

function WBOT_BossPapel()
	if WBOT_TEAM_OFF then return nil end
	local v = WBOT_GetCfg("WBotBossPapel")
	for _, x in ipairs(WBOT_BOSS_PAPEIS) do
		if v == x then return v end
	end
	return nil
end

function WBOT_BossPapelNum()
	local v = WBOT_BossPapel()
	for i, x in ipairs(WBOT_BOSS_PAPEIS) do
		if v == x then return i end
	end
	return 0
end

function WBOT_BossPapelClique(self, papel)
	if self:getChecked() == true then WBOT_SetCfg("WBotBossPapel", papel) else WBOT_SetCfg("WBotBossPapel", "") end
	WBOT_BossPapelDesenhar()
end

function WBOT_BossPapelDesenhar()
	if WBOT_TEAM_OFF then return end
	local v = WBOT_BossPapel()
	for _, par in ipairs({{"cbBossT", "tank"}, {"cbBossF", "fada"}, {"cbBossD", "damage"}, {"cbBossC", "carregado"}}) do
		local cb = WBOT_Filho(par[1])
		if cb then cb:SetChecked(v == par[2]) end
	end
end

-- alguem do time (arquivo do Sync) apanhando agora?
function WBOT_TimeApanhando(agora)
	local membros = WBOT_SyncTime()
	for _, m in ipairs(membros or {}) do
		local st = WBOT_SyncLer(agora, m.nome)
		if st and st[5] and st[5] ~= 0 then return m.nome end
	end
	return nil
end

-- tank do time atacando o boss (id do objeto) desde quando; sem nenhum tank no time = 0 (pode atacar ja)
function WBOT_BossTankDesde(agora, A, boss)
	local membros = WBOT_SyncTime()
	local temTank = false
	for _, m in ipairs(membros or {}) do
		local st = WBOT_SyncLer(agora, m.nome)
		if st and st[8] == 1 then
			temTank = true
			if st[6] == boss then
				A.tankDesde = A.tankDesde or agora
				return A.tankDesde
			end
		end
	end
	if not temTank then return 0 end
	return nil
end

-- algum membro do time ja passou deste ponto da rota (o boss dele acabou)?
function WBOT_TimePassou(agora, cena, i)
	local membros = WBOT_SyncTime()
	for _, m in ipairs(membros or {}) do
		local st = WBOT_SyncLer(agora, m.nome)
		if st and st[1] == cena and st[2] and st[2] > i then return true end
	end
	return false
end

-- true = o modo Quest cuidou do tick (andando/entregando); false = caca no ponto do objetivo (WBOT.ini)
-- ===== v1.121: "Gather team here" (painel Team): quem aperta grava o ponto em wbot_reunir.txt ("seq nome cena x y";
-- "0" = soltou). Os outros bots do time (WBOT ligado, mesmo PC) terminam a luta em andamento, andam ate o ponto
-- (ate de outro mapa) e ficam ali esperando ate o "Release team". Quem chamou nao se mexe.
WBOT_REUNIR_CHEGOU = 6       -- distancia que conta como chegou

function WBOT_ReunirArq()
	return WBOT_CFG_DIR .. "wbot_reunir.txt"
end

function WBOT_ReunirLer()
	if io == nil or io.open == nil then return nil end
	local ok, f = pcall(io.open, WBOT_ReunirArq(), "r")
	if not ok or f == nil then return nil end
	local l = f:read("*l")
	f:close()
	local _, _, seq, nome, c, x, y = string.find(l or "", "^(%d+) (%S+) (%-?%d+) (%-?%d+) (%-?%d+)")
	if seq == nil then return nil end
	return {seq = seq, nome = nome, c = tonumber(c), x = tonumber(x), y = tonumber(y)}
end

function WBOT_ReunirGravar(txt)
	if io == nil or io.open == nil then return false end
	local ok, f = pcall(io.open, WBOT_ReunirArq(), "w")
	if not ok or f == nil then return false end
	f:write(txt)
	f:close()
	return true
end

function WBOT_ReunirClique()
	local me = WBOT_CfgNome and WBOT_CfgNome() or tostring(uiGetMyInfo("Role"))
	local r = WBOT_ReunirLer()
	local bt = WBOT_Filho("btReunir")
	if r and r.nome == me then
		WBOT_ReunirGravar("0")
		WBOT_ChatTime("WBOT RELEASE " .. string.gsub(me or "?", "%s", "_"))   -- v1.123
		if bt then bt:SetText("Gather team here") end
		WBOT_Estado("Team released")
		return
	end
	local c, x, y = WBOT_Posicao()
	if c == nil then return end
	local nome = string.gsub(me or "?", "%s", "_")
	WBOT_ReunirGravar(string.format("%d %s %d %d %d", math.floor(WBOT_Agora() * 10), nome, c, math.floor(x), math.floor(y)))
	WBOT_ChatTime(string.format("WBOT GATHER %s %d %d %d", nome, c, math.floor(x), math.floor(y)))   -- v1.123
	if bt then bt:SetText("Release team") end
	WBOT_Estado(string.format("Team gathering at %d,%d", math.floor(x), math.floor(y)))
end

-- ===== v1.123: "Gather" pelo chat do TIME (funciona entre PCs): quem aperta manda no canal Team
-- "WBOT GATHER <nome> <cena> <x> <y>" (ou "WBOT RELEASE <nome>"); cada client com o WBOT le o canal Team
-- (evento event_chat_received + uiChatGetLastChatMessage; o texto da linha sai de uma caixa escondida, ebChatLer)
function WBOT_CanalTime()
	if WBOT.canalTime then return WBOT.canalTime end
	if uiChatGetChannelInfo == nil then return nil end
	for id = 1, 30 do
		local ok, _id, _, nome = pcall(uiChatGetChannelInfo, id)
		if ok and _id == id and type(nome) == "string" then
			local l = string.lower(nome)
			if string.find(l, "team", 1, true) or string.find(l, "party", 1, true) or string.find(l, "equipe", 1, true)
					or string.find(l, "grupo", 1, true) then
				WBOT.canalTime = id
				return id
			end
		end
	end
	return nil
end

function WBOT_ChatTime(msg)
	local ch = WBOT_CanalTime()
	if ch == nil then
		uiClientMsg("WBOT: team chat channel not found", true)
		return false
	end
	local eb = WBOT_Filho("ebChatLer")
	local line = nil
	if eb then
		eb:SetText(msg)
		line = eb:getLine(0)
	end
	local ok, r = pcall(uiChatSendChatMessage, ch, "", msg, line)
	if WBOT_Log then pcall(WBOT_Log, "TEAMCHAT send ch " .. ch .. " " .. msg .. " -> " .. tostring(ok) .. " " .. tostring(r)) end
	return ok and r ~= false
end

-- evento do chat (do widget do tick): procura as ordens do WBOT nas linhas novas do canal Team
-- v1.126: texto de uma linha do chat (objeto do jogo): pela caixa escondida, por tostring ou campos de tabela
function WBOT_ChatTexto(ln)
	if type(ln) == "string" then return ln end
	local eb = WBOT_Filho("ebChatLer")
	local txt = ""
	if eb then
		pcall(function() eb:RemoveAllLines() end)
		pcall(function() eb:InsertLine(ln, -1) end)
		local ok, t = pcall(function() return eb:getText() end)
		if ok and type(t) == "string" then txt = t end
		if txt == "" then
			local ok2, l0 = pcall(function() return eb:getLine(0) end)
			if ok2 and l0 then
				local ok3, t3 = pcall(function() return l0:getText() end)
				if ok3 and type(t3) == "string" then txt = t3 end
			end
		end
	end
	if txt == "" and type(ln) == "table" then
		local partes = {}
		for _, v in pairs(ln) do
			if type(v) == "string" then table.insert(partes, v) end
			if type(v) == "table" then
				for _, w in pairs(v) do if type(w) == "string" then table.insert(partes, w) end end
			end
		end
		txt = table.concat(partes, " ")
	end
	if txt == "" then txt = tostring(ln) end
	return txt
end

function WBOT_ChatRecebido(arg)
	if WBOT_TEAM_OFF then return end
	local ch = arg and tonumber(arg[1])
	if ch == nil or uiChatGetLastChatMessage == nil then return end
	local doTime = (ch == WBOT_CanalTime())
	local ok, linhas = pcall(uiChatGetLastChatMessage, ch)
	if not ok or linhas == nil then linhas = {} end
	if type(linhas) ~= "table" then linhas = {linhas} end
	-- v1.148: textos que vierem no proprio evento (arg[2..]) tambem
	for k = 2, 6 do
		if arg and type(arg[k]) == "string" and string.find(arg[k], "WBOT ", 1, true) then table.insert(linhas, arg[k]) end
	end
	local me = string.gsub(tostring(WBOT_CfgNome and WBOT_CfgNome() or uiGetMyInfo("Role")), "%s", "_")
	for _, ln in ipairs(linhas) do
		local txt = WBOT_ChatTexto(ln) or ""
		if not doTime and not string.find(string.lower(txt), "[team]", 1, true) then txt = "" end
		if WBOT_Log then pcall(WBOT_Log, "TEAMCHAT recv " .. txt) end
		local _, _, nome, c, x, y = string.find(txt, "WBOT GATHER (%S+) (%-?%d+) (%-?%d+) (%-?%d+)")
		-- v1.124: quem falou (o "<nome>:" antes da ordem, quando a linha traz) tem de ser o da ordem, e marcado
		local _, _, falou = string.find(txt, "([^%s%]%[:]+)%s*:%s*WBOT GATHER")
		if nome and nome ~= me then
			if falou and WBOT_ConfNorm(falou) ~= nome then
				if WBOT_Log then pcall(WBOT_Log, "TEAMCHAT refused: " .. falou .. " sent an order as " .. nome) end
			elseif not WBOT_ConfOk(nome) then
				if WBOT_Log then pcall(WBOT_Log, "TEAMCHAT refused: " .. nome .. " is not checked in Team") end
				WBOT_Estado("Gather from " .. nome .. " ignored (not checked in Team)")
				uiClientMsg("WBOT: Gather from " .. nome .. " ignored (check " .. nome .. " in the Team panel)", true)
			else
				WBOT.reunirChat = {seq = "chat", nome = nome, c = tonumber(c), x = tonumber(x), y = tonumber(y)}
				uiClientMsg("WBOT: Gather from " .. nome .. " accepted" .. (WBOT.ligado and "" or " (press Start)"), true)
			end
		end
		local _, _, solto = string.find(txt, "WBOT RELEASE (%S+)")
		if solto and WBOT.reunirChat and WBOT.reunirChat.nome == solto then WBOT.reunirChat = nil end
	end
end

-- tick: true = cuidou (indo ou esperando no ponto)
function WBOT_Reunir(agora)
	if WBOT_TEAM_OFF then return false end
	if agora < (WBOT.reunirProx or 0) then
		if WBOT.reunir == nil and WBOT.reunirChat == nil then return false end   -- v1.126: chat tambem
	else
		WBOT.reunirProx = agora + 0.5
		local r = WBOT_ReunirLer()
		local me = string.gsub(tostring(WBOT_CfgNome and WBOT_CfgNome() or uiGetMyInfo("Role")), "%s", "_")
		WBOT.reunir = nil
		-- v1.148: pelo arquivo (mesmo PC) basta ser do meu time; a confirmacao por nome fica so para o chat (outro PC)
		if r and r.nome ~= me then
			-- so atende quem esta no meu time
			local membros = WBOT_SyncTime()
			for _, m in ipairs(membros or {}) do
				if string.gsub(m.nome, "%s", "_") == r.nome then WBOT.reunir = r end
			end
		end
	end
	local r = WBOT.reunirChat or WBOT.reunir   -- v1.123: a ordem pelo chat do time vale primeiro
	if r == nil then return false end
	local tid, _, _, _, _, _, _, _, thp = WBOT_AlvoInfo()
	local lutando = (tid and tid ~= 0 and thp and thp > 0 and WBOT_EmBatalha(agora)) or agora < (WBOT.atacadoAte or 0)   -- v1.123: luta de verdade
	if lutando and WBOT.ligado then return false end   -- termina a luta (com o bot parado nao ha luta do bot)
	local c, x, y = WBOT_Posicao()
	if c == nil then return true end
	local d = 99999
	if c == r.c then d = math.sqrt((x - r.x) * (x - r.x) + (y - r.y) * (y - r.y)) end
	if d > WBOT_REUNIR_CHEGOU then
		if tid and tid ~= 0 then pcall(WBOT_AlvoSet, 0) end
		if c ~= r.c and WBOT.ligado then
			WBOT_QIr(agora, {r.c, r.x, r.y, r.nome})
		elseif c ~= r.c then                         -- v1.148: bot parado (a fila nao roda): direto
			if agora >= (WBOT.reunirAndar or 0) then
				WBOT.reunirAndar = agora + 3
				pcall(WBOT_Andar, "time:reunir", r.c, r.x, r.y)
			end
		elseif agora >= (WBOT.reunirAndar or 0) then
			WBOT.reunirAndar = agora + 2
			pcall(WBOT_Andar, "time:reunir", c, r.x, r.y)
		end
		WBOT_Estado(string.format("Gathering at %s (%s)", r.nome, d >= 99999 and "other map" or tostring(math.floor(d))))
		return true
	end
	WBOT_IrFim()
	WBOT.ini = {c, r.x, r.y}
	WBOT_Estado("Gathered: waiting " .. r.nome)
	return true
end

-- ===== v1.119: Sync no modo Quest (painel Team, "Sync characters"): o lider (capitao) grava a quest atual no
-- wbot_sync_<nome>.txt (8o campo); os membros fazem a MESMA quest (se nao tiverem, vao pegar com o NPC dela, pela rota),
-- seguem o lider quando ficam longe e nao escolhem rota propria; o lider espera quem ficou para tras (fora de luta).
WBOT_SYNC_SEGUIR = 18        -- membro a mais que isso do lider (mesmo mapa, sem luta) anda ate ele
WBOT_SYNC_ESPERAR = 25       -- lider espera membro a mais que isso (mesmo mapa)
WBOT_SYNC_ESPERA_Q = 30      -- (v1.119, sem uso desde a v1.120)
WBOT_SYNC_ESPERA_QUEST = 90  -- v1.120: s esperando um membro pegar a mesma quest
WBOT_SYNC_SEGUIR_Q = 45      -- v1.122: na MESMA quest o membro so volta ao lider passando disso (antes 18: ia e voltava)
WBOT_SYNC_ESPERAR_Q = 50     -- v1.122: na mesma quest o lider so espera membro passando disso

-- true = cuidou do tick
-- v1.189: membro do time (modo Quest) monta como o lider: lider montado (campo 9 do wbot_luta_<lider>.txt) ou longe
-- (> WBOT_SYNC_MONTA_LONGE) = monta; perto com o lider a pe = desce. Usa a tecla do "Mount / key". Antes o membro andava
-- ate o lider com uiWorldMap_AutoWalk direto, sem montar, e ficava para tras.
WBOT_SYNC_MONTA_LONGE = 25
function WBOT_SyncMontar(agora, lider, d)
	local tecla = WBOT_MontaTecla()
	if tecla == nil or lider == nil then return end
	local c = WBOT_Posicao()
	if c and WBOT_FollowEhCave and WBOT_FollowEhCave(c) then return end
	local _, _, _, montLider = WBOT_FollowLerLuta(agora, lider)
	local quer
	local lento = WBOT_MontaTempo() > 1 and not WBOT_Montado()
	-- v2.217: montaria lenta: parado ate o efeito aparecer (andar cancela); true = o membro nao anda neste tick
	if lento and WBOT.syncMontando and agora < WBOT.syncMontando and agora >= (WBOT.hpCaiuAte or 0) then return true end
	WBOT.syncMontando = nil
	if montLider ~= true and lento and d > WBOT_SYNC_MONTA_LONGE then   -- v2.217: montaria lenta so com ele fora da visao
		local id
		for i = 1, 4 do
			local ok, _, oid, _, _, _, _, nome = pcall(uiTeamGetMemberInfo, i)
			if ok and nome ~= nil and tostring(nome) == lider then id = oid end
		end
		if WBOT_LiderVisto(agora, lider, id, d) ~= false then return end
	end
	if d > WBOT_SYNC_MONTA_LONGE or montLider == true then quer = true
	elseif montLider == false then quer = false
	else return end
	if quer then WBOT.followMontadoAte = agora + 1.5 end   -- a caca nao desce enquanto o lider esta montado
	local montado = WBOT_Montado()
	if montado == quer then WBOT.syncMontaN = 0; return end
	if quer and WBOT_EmBatalha(agora) then return end
	if agora < (WBOT.syncMontaProx or 0) then return end
	if (WBOT.syncMontaN or 0) >= 3 then
		WBOT.syncMontaN, WBOT.syncMontaProx = 0, agora + 30
		if WBOT_Log then pcall(WBOT_Log, "QUEST team mount: key " .. tecla .. " did not work") end
		return
	end
	if quer then
		if not WBOT_ApertarMontaria(tecla) then WBOT.syncMontaProx = agora + 30; return end
	else
		WBOT.followMontadoAte = nil
		WBOT_Desmontar(agora)
	end
	WBOT.syncMontaN = (WBOT.syncMontaN or 0) + 1
	WBOT.syncMontaProx = agora + (quer and WBOT_MontaEspera() or 4)
	if quer and lento then WBOT.syncMontando = agora + WBOT_MontaTempo() + 1 end
	if WBOT_Log then pcall(WBOT_Log, string.format("QUEST team mount: %s (leader %s, %s mounted=%s)", quer and "mount" or "dismount", lider, tostring(math.floor(d)), tostring(montLider))) end
	return WBOT.syncMontando ~= nil
end

function WBOT_SyncQuest(agora)
	if WBOT_TEAM_OFF and not WBOT_TimeQuestLigado() then WBOT.syncQ = nil; return false end
	local papel, L, membros, liderNome = WBOT_SyncPapel(agora)
	WBOT.syncQ = nil
	if papel == nil then return false end
	if membros and table.getn(membros) > 0 then WBOT.timeQuestAte = agora + 3 end   -- v1.190
	local c, x, y = WBOT_Posicao()
	if c == nil then return false end
	local tid, _, _, _, _, _, _, _, thp = WBOT_AlvoInfo()
	local lutando = (tid and tid ~= 0 and thp and thp > 0) or agora < (WBOT.atacadoAte or 0)   -- v1.122: alvo vivo = luta
	if papel == "lider" then
		-- v1.120: so segue com TODOS (que estao com o WBOT ligado) perto e na mesma quest; longe = espera sem limite
		-- (o membro anda ate o lider, ate de outro mapa); quest diferente = espera ate WBOT_SYNC_ESPERA_QUEST s por quest
		-- (o membro vai pegar a quest; se nao conseguir, nao trava o time). Lutando, o lider luta.
		-- v2.86: conferencia do time antes de tudo (com um mob selecionado o lider saia por aqui e ia entregar)
		if WBOT_EsperaTimeLigado() and (WBOT.qProx == nil or WBOT_QProxLonge()) then
			local quem2, q2, soEntregar = WBOT_QFimFalta(agora, membros)
			if quem2 then
				-- v2.131 (log do Char30, quest 275: o lider entregou no Sun Nan e esperou ali 300 s o Char18 terminar; os
				-- Guards ficam longe): espera cacando no lugar onde cacou essa quest
				local lg = WBOT.qLugar and WBOT.qLugar[q2]
				-- v2.273 (Char34: entregou e saiu do NPC andando 496 com os outros ainda entregando ali): se a quest dele ja
				-- esta completa, espera no NPC
				if lg and lg[1] == c and not soEntregar then
					WBOT.ini = {lg[1], lg[2], lg[3]}
				else
					lg = nil
					if not lutando then WBOT_IrFim() end
					WBOT.ini = {c, x, y}
				end
				if not lutando then WBOT_Estado(string.format("Team: waiting %s to finish %s%s", quem2, WBOT_QNomeDoId(q2), lg and " (at the quest place)" or "")) end
				local k = quem2 .. ":fim:" .. q2
				if WBOT.qTemLog ~= k then
					WBOT.qTemLog = k
					if WBOT_Log then pcall(WBOT_Log, string.format("QUEST team: waiting %s to finish quest %d", quem2, q2)) end
				end
				return "cacar"
			end
		end
		if lutando then return false end
		for _, m in ipairs(membros or {}) do
			local st = WBOT_SyncLer(agora, m.nome)
			if st then
				local longe = st[1] ~= c
				local dm
				if not longe then
					local dx, dy = st[3] - x, st[4] - y
					local lim = (WBOT.qAtual and st[7] == WBOT.qAtual) and WBOT_SYNC_ESPERAR_Q or WBOT_SYNC_ESPERAR
					dm = math.sqrt(dx * dx + dy * dy)
					longe = dm > lim
				end
				if longe and WBOT_EsperaTimeLigado() then
					-- v1.185: igual as caves: espera ate WBOT_SYNC_ESPERA_MAX (40 s) por membro; passou disso, segue por
					-- WBOT_SYNC_SEGUE (30 s) sem esperar ele (membro travado/morto nao segura o time)
					WBOT.syncEsp = WBOT.syncEsp or {}
					local e = WBOT.syncEsp[m.nome]
					if e == nil or agora - e.ult > 5 then e = {desde = agora}; WBOT.syncEsp[m.nome] = e end
					e.ult = agora
					-- v2.93: enquanto ele vem chegando (em outro mapa: andando) a espera recomeca
					if dm == nil then
						if e.mx == nil or math.abs(st[3] - e.mx) + math.abs(st[4] - e.my) > 8 then
							e.desde, e.mx, e.my = agora, st[3], st[4]
						end
					elseif e.melhor == nil or dm < e.melhor - 4 then
						e.melhor, e.desde = dm, agora
					end
					if agora - e.desde < WBOT_SYNC_ESPERA_MAX then
						WBOT_IrFim()
						WBOT_Estado("Team: waiting " .. m.nome)
						return true
					elseif agora - e.desde > WBOT_SYNC_ESPERA_MAX + WBOT_SYNC_SEGUE then
						e.desde, e.melhor = agora, nil   -- volta a esperar
					end
				elseif WBOT.syncEsp then
					WBOT.syncEsp[m.nome] = nil
				end
				-- v1.148: sem a espera por "quest diferente" (o membro agora acompanha o lider e pega a quest dele no
				-- caminho; esperar a quest deixava o lider parado e o membro indo e voltando)
			end
		end
		-- v2.70: espera os membros pegarem as mesmas quests que eu (cada um grava as dele no wbot_qtem_<nome>.txt)
		if WBOT_EsperaTimeLigado() and (WBOT.qProx == nil or WBOT_QProxLonge()) then
			local quem, q = WBOT_QTemFalta(agora, membros)
			if quem then
				WBOT.qTemPede = {quem, q, agora + 3}   -- v2.131: linha 5 do qtem (quem segue vai buscar a quest)
				WBOT_IrFim()
				WBOT.ini = {c, x, y}
				WBOT_Estado(string.format("Team: waiting %s to take %s", quem, WBOT_QNomeDoId(q)))
				local k = quem .. ":" .. q
				if WBOT.qTemLog ~= k then
					WBOT.qTemLog = k
					if WBOT_Log then pcall(WBOT_Log, string.format("QUEST team: waiting %s to take quest %d", quem, q)) end
				end
				return true
			end
		end
		return false
	end
	-- membro
	if L == nil then
		-- v2.0: o lider parou (arquivo dele parado ha mais de WBOT_SYNC_VELHO s). Com quest propria marcada, segue
		-- sozinho; sem nenhuma, espera o lider ali (antes caia no fluxo normal: desligava ou cacava longe do time)
		WBOT.syncQ, WBOT.syncAcompanha, WBOT.syncSoEntrega = nil, nil, nil
		if WBOT_QTemPropria(agora) then return false end
		if WBOT_Apanhando(agora) and not WBOT_Correndo(agora) then
			WBOT.ini = {c, x, y}
			return "cacar"
		end
		WBOT_IrFim()
		WBOT.ini = {c, x, y}
		WBOT_Estado("Team: waiting for " .. tostring(liderNome or "the leader"))
		return true
	end
	WBOT.syncQ = (L[7] and L[7] > 0) and L[7] or nil
	if WBOT.syncQ and WBOT_TimeDesligadas(agora)[WBOT.syncQ] then WBOT.syncQ = nil end   -- v1.185
	-- a quest do lider ainda nao esta comigo: vai pegar (mesmo caminho da rota) se der
	-- v2.1: o membro nao escolhe quest propria: uma ida ao NPC "por conta" (Take next quests) da lugar a do lider
	-- v2.70: pega TODAS as quests do lider (a que ele esta fazendo primeiro), nao so a atual
	local entMinha = WBOT_QEntregarMinha(agora, liderNome)   -- v2.93
	if entMinha and not (WBOT.qProx and WBOT.qProx.id) then
		WBOT.qProx = nil
		WBOT.syncQ, WBOT.syncAcompanha, WBOT.syncSoEntrega = nil, nil, entMinha
		if WBOT.qEntLog ~= entMinha then
			WBOT.qEntLog = entMinha
			if WBOT_Log then pcall(WBOT_Log, "QUEST team: leader " .. tostring(liderNome) .. " delivered quest " .. entMinha .. ", delivering mine first") end
		end
		return false
	end
	local pegar = WBOT_QTemPegar(agora, liderNome, WBOT.syncQ)
	if pegar and WBOT.qProx and WBOT.qProx.alvo ~= pegar then
		local LT = WBOT_QTemLer(liderNome)
		if not (WBOT.qProx.alvo and LT and LT.tem[WBOT.qProx.alvo]) then WBOT.qProx = nil end   -- ida "por conta" da lugar
	end
	-- v2.1: por que nao pega a quest do lider (log uma vez por motivo; teste do usuario: "so o lider pegou a task")
	if WBOT.syncQ then
		local motivo
		if WBOT_QAceitaJa(WBOT.syncQ) then motivo = "I already have it"
		elseif uiTaskIsFinished(WBOT.syncQ) == true and not WBOT_QRepetivel(WBOT.syncQ) then motivo = "I already finished it"
		elseif WBOT.qProx and WBOT.qProx.alvo == WBOT.syncQ then motivo = "taking it now"
		elseif WBOT.syncPular and (WBOT.syncPular[WBOT.syncQ] or 0) > agora then
			motivo = string.format("tried, waiting %d s", math.ceil(WBOT.syncPular[WBOT.syncQ] - agora))
		elseif not WBOT_QDadorLoc(WBOT.syncQ) then
			motivo = "no NPC for it in the route data"
		end
		local chave = tostring(WBOT.syncQ) .. ":" .. tostring(motivo and string.gsub(motivo, "%d+", "N"))
		if motivo and WBOT.syncMotivoLog ~= chave then
			WBOT.syncMotivoLog = chave
			if WBOT_Log then pcall(WBOT_Log, "QUEST team: leader " .. tostring(liderNome) .. " on quest " .. WBOT.syncQ .. ": " .. motivo) end
		end
	end
	if pegar and WBOT.qProx == nil then
		local a = WBOT_QDadorLoc(pegar)   -- v2.113: tambem reputacao
		if a then
			if WBOT_Log then pcall(WBOT_Log, "QUEST team: taking leader's quest " .. pegar .. " at " .. tostring(a[4])) end
			WBOT.syncPular = WBOT.syncPular or {}
			WBOT.syncPular[pegar] = agora + 300
			WBOT.qProx = {npc = a, ate = agora + 180, falas = 0, proxFalar = agora,
				tentou = {}, alvo = pegar, sync = true}   -- v2.88: sync = so esta quest (sem lote, sem mesmo NPC)
			WBOT_Estado("Sync: taking the leader's quest")
			return true
		end
	end
	-- v1.148: o membro ACOMPANHA o lider (nao escolhe objetivo proprio; antes cada um ia ao seu alvo, voltava ao lider a
	-- mais de 45 e o lider ficava esperando: os dois se puxavam). Ordem: entrega a quest pronta se o NPC de entrega esta
	-- perto (o lider entrega no mesmo NPC); luta com quem bate em mim; ajuda na luta do lider; senao fica perto dele.
	-- v2.86: o lider ja completou uma quest que eu tenho e ainda falta para mim: faco o objetivo sozinho (o lider espera
	-- ali); apanhando, a luta vem antes (o WBOT_Quest luta com quem bate)
	local fim = WBOT_QFimMinha(agora, liderNome)
	if fim then
		WBOT.syncQ, WBOT.syncAcompanha, WBOT.syncSoEntrega = fim, nil, nil
		if WBOT.qFimLog ~= fim then
			WBOT.qFimLog = fim
			if WBOT_Log then pcall(WBOT_Log, "QUEST team: leader " .. tostring(liderNome) .. " finished quest " .. fim .. ", doing my part") end
		end
		return false
	end
	WBOT.syncAcompanha = WBOT.syncQ
	local qe = WBOT_SyncEntregaPerto(c, x, y, L, liderNome)
	WBOT.syncSoEntrega = qe
	if qe then return false end                -- o WBOT_Quest entrega essa quest
	-- v2.52 (print do usuario: em time so um personagem catava os itens de quest): o membro ajudava o lider e, com o
	-- mob morto, ia direto a "with the leader" sem passar pelo WBOT_Loot da caca. Corpo do alvo morto (ou loot em
	-- andamento) = devolve a caca, que abre o corpo e pega
	if WBOT.loot or (WBOT_LootLigado() and WBOT_LootFilaTem(agora)) or (WBOT_LootLigado() and ((tid and tid ~= 0 and thp and thp <= 0 and not WBOT.lootados[tid])
			or (WBOT.ultimoAlvo and not WBOT.lootados[WBOT.ultimoAlvo] and (tid == nil or tid == 0)))) then
		WBOT.ini = {c, x, y}
		return "cacar"
	end
	local d = 99999
	if L[1] == c then d = math.sqrt((L[3] - x) * (L[3] - x) + (L[4] - y) * (L[4] - y)) end
	-- apanhando: luta perto do lider ou com um alvo vivo; longe dele e sem alvo, volta para o lider (o mob que vier
	-- atras apanha do time junto; antes o membro cacava ali para sempre: cada TAB puxava outro mob)
	local alvoVivo = tid and tid ~= 0 and thp and thp > 0
	if WBOT_Apanhando(agora) and not WBOT_Correndo(agora) and (d <= WBOT_SYNC_SEGUIR or (alvoVivo and WBOT_FbLigado())) then   -- v2.228
		WBOT.ini = {c, x, y}
		WBOT_Estado("Sync: fighting attacker")
		return "cacar"
	end
	-- v2.0: ajuda o lider pelo arbitro (antes marcava atacadoAte e o modo Quest lia como "apanhando": loop
	-- "Sync: helping the leader" <-> "Fighting attackers first")
	if L[6] and L[6] ~= 0 and d <= WBOT_CTIME_AJUDA
			and WBOT_AlvoPedir(agora, "time:quest", WBOT_PRIO_TIME, L[6], 1.5, "lider " .. tostring(liderNome)) then
		WBOT.ini = {c, x, y}
		WBOT_Estado("Sync: helping the leader")
		return "cacar"
	end
	-- luta propria so perto do lider (longe dele larga e vai atras)
	if tid and tid ~= 0 and thp and thp > 0 and WBOT_EmBatalha(agora) and d <= WBOT_SYNC_SEGUIR then
		WBOT.ini = {c, x, y}
		return "cacar"
	end
	local okMt, rMt = pcall(WBOT_SyncMontar, agora, liderNome, d)   -- v1.189
	if okMt and rMt then   -- v2.217
		WBOT_Estado("Sync: mounting")
		return true
	end
	-- v2.2: faixa de folga (junto do lider, so volta a andar a mais de 1,8x WBOT_SYNC_JUNTO)
	local limJunto = WBOT.syncJunto and WBOT_SYNC_JUNTO * 1.8 or WBOT_SYNC_JUNTO
	WBOT.syncJunto = d <= limJunto
	if d > limJunto then
		if tid and tid ~= 0 then pcall(WBOT_AlvoSet, 0) end
		-- v2.87 (log: o lider pegou a Transport Fay 53->13 e os membros andaram 630 atras dele): longe do lider (mais de
		-- WBOT_FOLLOW_TELE_MIN) tambem na mesma cena usa o planejador de viagem (estacoes de teleporte, Return Charm), o
		-- mesmo do lider; o destino vai arredondado (WBOT_SYNC_TELE_GRADE) para o plano nao recomecar a cada passo dele
		local g = WBOT_SYNC_TELE_GRADE
		local destino = {L[1], math.floor(L[3] / g + 0.5) * g, math.floor(L[4] / g + 0.5) * g, "leader", ganho = WBOT_FOLLOW_GANHO}
		if L[1] ~= c then
			WBOT_QIr(agora, {L[1], L[3], L[4], "leader"})
		elseif (d > WBOT_FOLLOW_TELE_MIN or (WBOT.follow and WBOT.follow.tele)) and WBOT_QViagem(agora, destino) then
			WBOT_Estado(string.format("Sync: going to the leader by teleport (%d)", math.floor(d)))
			return true
		else
			WBOT_Perseguir(agora, "time:seguir", c, L[3], L[4])   -- v2.2: sem repedir a cada 1,5 s
		end
		WBOT_Estado(string.format("Sync: following the leader (%s)", d >= 99999 and "other map" or tostring(math.floor(d))))
		return true
	end
	WBOT_IrFim()
	WBOT.ini = {c, x, y}
	WBOT_Estado("Sync: with the leader")
	return true
end

-- v1.148: membro do Sync: quest marcada pronta para entregar com o NPC de entrega perto (mesmo mapa, ate
-- WBOT_SYNC_ENTREGA) -> id da quest
WBOT_SYNC_TELE_GRADE = 40   -- v2.87
WBOT_SYNC_JUNTO = 10         -- membro a mais que isso do lider anda ate ele
WBOT_SYNC_ENTREGA = 40
-- v2.91 (pergunta do usuario: "os players entregaram quest sem o lider?"; log: com "Do all first, then deliver" o lider
-- deixou a 6 para depois e foi ao Elite Wolf King; os membros perto do Hunter Zhang entregaram na hora): o membro so
-- entrega a quest que o lider esta entregando agora (campo 8 do arquivo dele) ou que o lider ja nao tem (ja entregou)
function WBOT_SyncEntregaPerto(c, x, y, L, liderNome)
	if WBOT.qSel == nil then WBOT_QCarregarSel() end
	local LT = liderNome and WBOT_QTemLer(liderNome)
	for _, v in ipairs(WBOT_QLista()) do
		local comLider = L == nil or LT == nil or not LT.tem[v[1]] or (L[7] == v[1] and LT.pronta[v[1]])
		if comLider and WBOT.qSel and WBOT.qSel[v[1]] and uiTaskCanFinishTask(v[1]) == true then
			local ok, a = pcall(WBOT_QAnalisar, v[1])
			local e = ok and a and a.entrega
			-- v2.85: ja entregando esta = folga ate 2x (na fronteira dos 40 o membro alternava entregar <-> seguir)
			local lim = (v[1] == WBOT.syncSoEntrega) and WBOT_SYNC_ENTREGA * 2 or WBOT_SYNC_ENTREGA
			if e and e[1] == c and math.sqrt((e[2] - x) * (e[2] - x) + (e[3] - y) * (e[3] - y)) <= lim then
				return v[1]
			end
		end
	end
	return nil
end

-- ===== v1.97: painel Team (abaixo da janela): "Sync characters" e o estado de cada membro
WBOT_TEAM_LINHAS = 5

function WBOT_Team()
	local f = WBOT_Form()
	return f and SAPI.GetChild(f, "wbTeam")
end

-- ===== v1.107: "Defend team" (painel Team) =====
-- Contas no mesmo PC com o WBOT: cada uma grava no wbot_sync_<nome>.txt o id do mob que esta batendo nela (6o campo);
-- os outros membros do time leem e, sem luta propria, selecionam esse mob (uiUserSetTarget; o id de objeto e o mesmo
-- para todos os clients) e atacam. Membro sem o WBOT: HP do membro caindo (uiTeamGetMemberInfo, 10o retorno) = TAB no
-- inimigo mais perto. Defender marca WBOT.atacadoAte (como apanhar): os filtros (quest, trava, ignorados) nao trocam
-- o alvo.
WBOT_DEF_DIST = 60          -- membro a mais que isso (mesma cena) nao e ajudado
WBOT_DEF_HP_JANELA = 3      -- s: HP do membro caiu nesse tempo = apanhando (membro sem WBOT)

function WBOT_DefLigado()
	if WBOT_TEAM_OFF then return false end
	return WBOT_GetCfg("WBotDef") ~= "0"   -- v1.108: ligado se nunca mexido
end

function WBOT_DefClique(self)
	WBOT_SetCfg("WBotDef", (self:getChecked() == true) and "1" or "0")
end

function WBOT_Defender(agora)
	if WBOT_TEAM_OFF then return false end
	if not WBOT_DefLigado() or agora < (WBOT.atacadoAte or 0) then return false end
	if WBOT_TravaLigada and WBOT_TravaLigada() then return false end   -- v1.147: com a trava, so o mob travado
	-- v1.115: com quest pronta para entregar nao ajuda nem defende o time (so luta se apanhar): antes ficava ajudando o
	-- colega que ainda matava os mesmos mobs e nunca ia entregar
	if WBOT_QTemEntrega(agora) then WBOT.defAlvo = nil; return false end
	local tid, _, _, _, _, _, _, _, thp = WBOT_AlvoInfo()
	local vivo = tid ~= nil and tid ~= 0 and thp ~= nil and thp > 0
	if vivo and tid == WBOT.defAlvo then          -- ja defendendo: segue com o mesmo alvo
		WBOT_AlvoPedir(agora, "time:defend", WBOT_PRIO_TIME, tid, 1.5, "defend")   -- v2.0: arbitro
		return true
	end
	WBOT.defAlvo = nil
	local membros = WBOT_SyncTime()
	if table.getn(membros) == 0 then return false end
	local c, x, y = WBOT_Posicao()
	-- 1) membro com WBOT: o arquivo diz quem esta batendo nele
	for _, m in ipairs(membros) do
		local st = WBOT_SyncLer(agora, m.nome)
		if st and st[5] and st[5] ~= 0 and st[1] == c and x then
			local dx, dy = st[3] - x, st[4] - y
			if math.sqrt(dx * dx + dy * dy) <= WBOT_DEF_DIST then
				if WBOT_AlvoPedir(agora, "time:defend", WBOT_PRIO_TIME, st[5], 1.5, "defend " .. m.nome) then   -- v2.0
					WBOT.defAlvo = st[5]
					WBOT_Estado("Defending " .. m.nome)
					if WBOT_Log then pcall(WBOT_Log, "DEFEND " .. m.nome .. " target " .. tostring(st[5])) end
					return true
				end
			end
		end
	end
	-- v1.108: 2) sem alvo vivo meu: o mob com que um colega (com WBOT) ja esta lutando, em vez de dar TAB e puxar
	-- outro bicho para o time
	if not vivo and x then
		for _, m in ipairs(membros) do
			local st = WBOT_SyncLer(agora, m.nome)
			if st and st[6] and st[6] ~= 0 and st[1] == c then
				local dx, dy = st[3] - x, st[4] - y
				if math.sqrt(dx * dx + dy * dy) <= WBOT_DEF_DIST then
					if WBOT_AlvoDeOutro(st[6]) then pcall(WBOT_AlvoSet, st[6]) end
					local nid, nnome, _, _, _, _, _, _, nhp = WBOT_AlvoInfo()
					-- v1.109: no modo Quest so ajuda em mob da quest (senao matava bicho sem relacao com a task)
					local serve = true
					if WBOT.modoQuest and WBOT.qAlvoNome and WBOT_QNomeOk and not WBOT_QNomeOk(nnome) then serve = false end
					-- v1.115: mob de alvo ja completo nas minhas quests: nao ajuda
					if WBOT.modoQuest and WBOT_QNomeFeito and WBOT_QNomeFeito(nnome) then serve = false end
					if nid == st[6] and nhp and nhp > 0 and not serve then pcall(WBOT_AlvoSet, 0) end
					if nid == st[6] and nhp and nhp > 0 and serve
							and WBOT_AlvoPedir(agora, "time:assist", WBOT_PRIO_TIME, st[6], 1.5, "assist " .. m.nome) then   -- v2.0
						WBOT.defAlvo = st[6]
						WBOT_Estado("Assisting " .. m.nome)
						return true
					end
				end
			end
		end
	end
	-- 3) membro sem WBOT: HP caindo -> TAB no mais perto (sem alvo vivo meu)
	if vivo then return false end
	WBOT.defHp = WBOT.defHp or {}
	for i = 1, 4 do
		local ok, _, _, _, _, online, _, nome, _, _, hp = pcall(uiTeamGetMemberInfo, i)
		if ok and nome and hp then
			local h = WBOT.defHp[nome]
			if h and hp < h.hp then h.caiu = agora end
			WBOT.defHp[nome] = {hp = hp, caiu = h and h.caiu}
			local st = WBOT_SyncLer(agora, nome)
			if st == nil and h and h.caiu and agora - h.caiu <= WBOT_DEF_HP_JANELA and hp > 0
					and agora >= (WBOT.proxAlvo or 0) then
				WBOT.proxAlvo = agora + 0.6
				WBOT_AlvoTab()
				local nid = WBOT_AlvoInfo()
				if nid and nid ~= 0 then WBOT_AlvoPedir(agora, "time:assist", WBOT_PRIO_TIME, nid, 1.5, "help " .. tostring(nome)) end
				WBOT_Estado("Helping " .. tostring(nome))
				return true
			end
		end
	end
	return false
end

-- v1.108: painel Team a direita: depois do Quest (se aberto), senao depois do Ext. (se aberto), senao da janela
function WBOT_TeamPosicionar()
	-- (sem efeito)   -- v2.3: a pagina tem lugar fixo na janela
end

function WBOT_TeamAlternar()
	WBOT_Pagina("team")   -- v2.3: aba Team
end

function WBOT_SyncClique(self)
	WBOT_SetCfg("WBotSync", (self:getChecked() == true) and "1" or "0")
	pcall(WBOT_TeamDesenhar, WBOT_Agora())
end

function WBOT_TeamDesenhar(agora)
	if WBOT_TEAM_OFF then return WBOT_TimeDesenhar() end
	local linhas = {}
	local membros, lider, me = WBOT_SyncTime()
	if table.getn(membros) == 0 then
		table.insert(linhas, "Not in a team")
	else
		table.insert(linhas, "Leader: " .. tostring(lider) .. ((lider == me) and " (you)" or ""))
		for _, m in ipairs(membros) do
			local st = WBOT_SyncLer(agora, m.nome)
			local txt
			if st == nil then
				txt = "no sync"
			elseif st[2] and st[2] > 0 then
				txt = string.format("cave %d, point %d", st[1], st[2])
			else
				txt = string.format("map %d (%d,%d)", st[1], st[3], st[4])
			end
			if st and st[7] and st[7] > 0 then txt = txt .. " q" .. st[7] end   -- v1.119 (v1.124: st pode ser nil)
			if st and st[5] and st[5] ~= 0 then txt = txt .. " - UNDER ATTACK" end   -- v1.108
			table.insert(linhas, m.nome .. ": " .. txt)
		end
	end
	for i = 1, WBOT_TEAM_LINHAS do
		local lb = WBOT_Filho("lbTeam" .. i)
		if lb then lb:SetText(linhas[i] or "") end
	end
	-- v1.124: caixas de confianca (linhas 2..5 = membros 1..4)
	WBOT.teamNomes = {}
	for i = 1, 4 do
		local cb = WBOT_Filho("cbTM" .. i)
		local m = membros[i]
		if cb then
			if m then
				WBOT.teamNomes[i] = m.nome
				cb:SetChecked(WBOT_ConfOk(m.nome))
				cb:Show()
			else
				cb:Hide()
			end
		end
	end
end

-- ===== v1.124: confianca por nome (painel Team): o "Gather" (chat ou arquivo) so vale de membro marcado.
-- WBotConf = "nome1,nome2" (com _ no lugar de espaco)
function WBOT_ConfNorm(n)
	return (string.gsub(tostring(n or ""), "%s", "_"))   -- v1.125: so o texto (o gsub devolve 2 valores)
end

function WBOT_ConfOk(nome)
	local s = "," .. tostring(WBOT_GetCfg("WBotConf") or "") .. ","
	return string.find(s, "," .. WBOT_ConfNorm(nome) .. ",", 1, true) ~= nil
end

function WBOT_ConfClique(self, i)
	local nome = WBOT.teamNomes and WBOT.teamNomes[i]
	if nome == nil then return end
	local lst = {}
	for n in WBOT_Itera(tostring(WBOT_GetCfg("WBotConf") or ""), "([^,]+)") do
		if n ~= WBOT_ConfNorm(nome) then table.insert(lst, n) end
	end
	if self:getChecked() == true then table.insert(lst, WBOT_ConfNorm(nome)) end
	WBOT_SetCfg("WBotConf", table.concat(lst, ","))
end

-- ===== v2.255 (usuario: "a tamer nao esta cacando com nos, mas ta no time; como faco pra fada nao verificar ela?") =====
-- Quem esta no time mas nao na caca: a Fay nao cura/reanima e o lider nao espera por ele.
-- 1) Na mao: caixa de cada membro na aba Team. Uma escolha vale para todos os personagens do PC (ui/wbot_fora.txt, linhas
--    "sinal hora nome": "-" = fora, "+" = esta com a gente, manda mais que a regra 2), por WBOT_FORA_VALE.
-- 2) Sozinho (so membro sem o WBOT): pela posicao do mapa do time. Dentro de cave o jogo da o lugar da ENTRADA para quem
--    esta la dentro (visto na Happiness Hall: -343,-289 no mapa 1), entao fora = nem na cave nem perto da entrada dela.
WBOT_FORA_VALE = 12 * 3600    -- s
WBOT_FORA_PORTA = 60          -- unidades da entrada da cave
WBOT_FORA_CONFIRMA = 5        -- s longe antes de valer

function WBOT_ForaLer()
	local agora = WBOT.relogio or 0
	local C = WBOT.foraCache
	if C and agora < C.ate and agora >= C.ate - 1 then return C.t end
	local t = {}
	local ok, f = pcall(io.open, WBOT_CFG_DIR .. "wbot_fora.txt", "r")
	if ok and f then
		local l = f:read("*l")
		while l do
			local _, _, s, h, nome = string.find(l, "^([%+%-]) (%d+) (.+)$")
			if nome and os.time() - tonumber(h) < WBOT_FORA_VALE then t[nome] = {s, h} end      -- nome@mundo (v3.8)
			l = f:read("*l")
		end
		f:close()
	end
	WBOT.foraCache = {ate = agora + 1, t = t}
	return t
end

function WBOT_ForaGravar(nome, sinal)
	WBOT.foraCache = nil
	local t = WBOT_ForaLer()
	t[nome .. WBOT_MundoSufixo()] = {sinal, tostring(os.time())}
	local ok, f = pcall(io.open, WBOT_CFG_DIR .. "wbot_fora.txt", "w")
	if ok and f then
		for n, v in pairs(t) do f:write(v[1] .. " " .. v[2] .. " " .. n .. "\n") end
		f:close()
	end
	if WBOT_Log then pcall(WBOT_Log, "FAY team: " .. nome .. (sinal == "-" and " marked as NOT with us" or " marked as with us")) end
end

-- true = nao esta com a gente; 2o retorno: "manual" ou "far"
function WBOT_MembroFora(agora, nome)
	if nome == nil or nome == "" then return false end
	nome = tostring(nome)
	local m = WBOT_ForaLer()[nome .. WBOT_MundoSufixo()]
	if m then
		if m[1] == "-" then return true, "manual" end
		return false
	end
	if WBOT_FollowLerLuta(agora, nome) ~= nil or uiWorldMap_GetSelfTeamOtherPlayerInfo == nil then return false end
	local c, x, y = WBOT_Posicao()
	if c == nil or x == nil then return false end
	local longe = false
	local ok, lt = pcall(uiWorldMap_GetSelfTeamOtherPlayerInfo)
	if ok and type(lt) == "table" then
		for _, t in ipairs(lt) do
			if t.Name ~= nil and tostring(t.Name) == nome and t.PosX and t.PosY and tonumber(t.ContinentId) and tonumber(t.ContinentId) > 0 then
				local tc, dx, dy = tonumber(t.ContinentId), nil, nil
				if WBOT_FollowNaCave(c) then
					local ent = WBOT_CAVES and WBOT_CAVES[c]
					if tc ~= c and ent then
						longe = true
						for _, e in ipairs(ent) do
							if e[4] == tc and math.sqrt((t.PosX - e[5]) * (t.PosX - e[5]) + (t.PosY - e[6]) * (t.PosY - e[6])) <= WBOT_FORA_PORTA then longe = false end
						end
					end
				elseif tc ~= c then longe = true
				else
					dx, dy = t.PosX - x, t.PosY - y
					longe = math.sqrt(dx * dx + dy * dy) > WBOT_FAY_LONGE_MAX
				end
			end
		end
	end
	WBOT.foraDesde = WBOT.foraDesde or {}
	local D = WBOT.foraDesde
	if not longe then
		if D[nome] and D[nome].log and WBOT_Log then pcall(WBOT_Log, "FAY team: " .. nome .. " is with us again") end
		D[nome] = nil
		return false
	end
	D[nome] = D[nome] or {t = agora}
	if agora - D[nome].t < WBOT_FORA_CONFIRMA then return false end
	if not D[nome].log then
		D[nome].log = true
		if WBOT_Log then pcall(WBOT_Log, "FAY team: " .. nome .. " is far away: not healing / not waiting for him") end
	end
	return true, "far"
end

function WBOT_ForaClique(self, i)
	local T = WBOT.time or WBOT_TimeLer()
	local m = T.membros[i]
	if m == nil then return end
	local com = self:getChecked() == true
	WBOT_ForaGravar(m.nome, com and "+" or "-")
	uiClientMsg("WBOT: " .. m.nome .. (com and " is with us: the Fay heals and the leader waits." or " is not with us: the Fay and the leader ignore him (12 h)."), true)
	pcall(WBOT_TimeDesenhar)
end
