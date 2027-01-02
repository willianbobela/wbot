-- WBOT modulo 69_paineltime: o time escolhido no painel de entrada (tela de login) se monta sozinho no jogo.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- ===== v3.4 (pedido do usuario, 29/12: "montar o time dentro do jogo") =====
-- Arquivos (pasta ui/):
--   wbot_times.txt       (painel)    T id nome cor lider aoEntrar | M conta mundo personagem
--   wbot_time_ativo.txt  (WBOT.bat)  mundo personagem id chama acao    (os 2 ultimos: os.time do clique em ENTER TEAM)
-- "chama" muda em todo clique (quem tinha saido do time na mao volta a ser chamado); "acao" so para quem entrou por esse
-- clique ou mudou de time: o bot de quem ja estava jogando no mesmo time nao e mexido.
-- v3.7 (pedido do usuario, 30/12: "por que eles nao estao dando team quando logam?"): quem esta num time do wbot_times.txt e
-- entrou de outro jeito (volta de queda, login na mao, ja estava no jogo) tambem vale, com chama e acao vazias: so forma o
-- time, sem mexer no bot nem na lideranca. id "-" = "Enter alone": sem time do painel. acao "0" = so o botao "Form team".
-- v3.28 (pedido do usuario, 01/01: "tornar team ativo... que eles saiam do time atual que estao e entrem nesse novo"): caixa
-- "Active team": acao = hora + "a": sai do time em que houver alguem de fora (dentro de cave, so depois de sair dela) e
-- segue o lider novo, sem comecar a lista "On start".
-- O time do painel vale no lugar da Team memory (66_memtime faz os convites, o aceite e o Free): o lider do painel chama;
-- quem segue liga o Follow nele depois de estar no time com ele, uma vez por clique. O lider fica parado.
WBOT_PT_RELER = 2
WBOT_PT_LIDER_VALE = 86400    -- s: o clique no lider do painel vale ate ser cumprido (o usuario: "quero eu decidir no painel")
WBOT_PT_ESPERA = 10          -- s online antes de chamar / aceitar (a memoria de time espera 30)
WBOT_PT_VALE = 86400 * 2     -- clique mais velho que isso nao vale

function WBOT_PTLinhas(arq)
	local r = {}
	if io == nil or io.open == nil then return r end
	local ok, f = pcall(io.open, WBOT_CFG_DIR .. arq, "r")
	if not ok or f == nil then return nil end
	for l in f:lines() do
		local c = {}
		l = string.gsub(l, "\r$", "") .. "\t"
		for x in string.gfind(l, "([^\t]*)\t") do table.insert(c, x) end
		if table.getn(c) > 1 then table.insert(r, c) end
	end
	f:close()
	return r
end

function WBOT_PTLerDisco(eu)
	local A = WBOT_PTLinhas("wbot_time_ativo.txt")
	if A == nil then return nil end
	local mundo, meu, so = WBOT_MundoChave(WBOT_ReconMundo()), nil, false
	local function daqui(m) return mundo == "" or (m or "") == "" or WBOT_MundoChave(m) == mundo end
	for _, l in ipairs(A) do
		if l[2] == eu and l[3] and l[3] ~= "" and daqui(l[1]) then
			so = l[3] == "-" and (tonumber(l[4]) or 0)
			meu = {id = l[3], chama = l[4] or "", acaoT = (l[5] ~= "0") and l[5] or ""}
		end
	end
	-- v3.20 (Char21 30/12 22:49: era a lider e tinha entrado por "Enter alone": ignorava o clique em Leader): sozinho so ate
	-- o jogador escolher um lider para o time dele no painel depois disso (conferido la embaixo)
	if so then meu = nil end
	-- v3.23: clique velho so nao chama de novo; o time continua sendo o que o jogador abriu (antes caia no 1o da lista)
	if meu and os.time() - (tonumber(meu.chama) or 0) > WBOT_PT_VALE then meu.chama, meu.acaoT = "", "" end
	local X = WBOT_PTLinhas("wbot_times.txt")
	if X == nil then return nil end
	-- em que times do painel eu estou? O do clique vale; sem clique (ou se me tiraram dele), o 1o com mais alguem
	local id, meus, tam = nil, {}, {}
	for _, l in ipairs(X) do
		if l[1] == "T" then id = l[2]
		elseif l[1] == "M" and id and l[4] and l[4] ~= "?" then      -- "?" = conta nova, sem personagem ainda (v3.10)
			tam[id] = (tam[id] or 0) + 1
			if l[4] == eu and daqui(l[3]) then table.insert(meus, id) end
		end
	end
	local achou = false
	for _, i in ipairs(meus) do if meu and i == meu.id then achou = true end end
	if not achou then
		meu = nil
		for _, i in ipairs(meus) do
			if meu == nil and tam[i] > 1 then meu = {id = i, chama = "", acaoT = ""} end
		end
	end
	if meu == nil then return nil end
	local T, m = nil, false
	for _, l in ipairs(X) do
		if l[1] == "T" then
			T = nil
			if l[2] == meu.id then
				T = meu
				T.liderT = l[7] or ""       -- v3.18: hora do clique que escolheu o lider no painel
				T.nome, T.lider, T.segueLider, T.lista, T.tarefas = l[3] or "", l[5] or "", l[6] == "segue" or (l[6] or "") == "", {}, {}
			end
		elseif l[1] == "R" and T and l[2] ~= "" then      -- v3.5: lista "On start" (71_rotina)
			table.insert(T.tarefas, {chave = l[2], n = tonumber(l[3]) or 1})
		elseif l[1] == "M" and T and l[4] and l[4] ~= "?" then
			if l[4] == eu then m = true else table.insert(T.lista, {nome = l[4]}) end
		end
	end
	if so and (tonumber(meu.liderT or "") or 0) <= so then return nil end
	if not m or meu.lista == nil or table.getn(meu.lista) == 0 or (meu.lider or "") == "" then return nil end
	-- id do personagem no servidor (para o aceite): so de quem ja foi do mesmo time; sem ele o aceite e pelo aviso do arquivo
	local V = WBOT_TMemLer()
	for _, p in ipairs(meu.lista) do
		local a = V and WBOT_TMemAcha(V.lista, p.nome)
		if a then p.id = a.id end
	end
	return meu
end

-- time do painel em que este personagem entrou, ou nil
function WBOT_PTLer(agora)
	local C = WBOT.ptime
	if C and agora < C.prox then return C.v end
	local eu = WBOT_CfgNome()
	local v = nil
	if eu and os and os.time then v = WBOT_PTLerDisco(eu) end
	-- leitura no meio de uma gravacao (arquivo vazio): fica o de antes por uma passada
	if v == nil and C and C.v and not C.faltou then
		WBOT.ptime = {prox = agora + 1, v = C.v, faltou = true}
		return C.v
	end
	WBOT.ptime = {prox = agora + WBOT_PT_RELER, v = v}
	local s = v and (v.id .. v.lider) or ""
	if s ~= (WBOT.ptimeLog or "") then
		WBOT.ptimeLog = s
		WBOT_TMemLog(v and ("panel team " .. v.nome .. ", leader " .. v.lider .. ", with " .. table.getn(v.lista) .. " more") or "no panel team")
	end
	return v
end

-- com o time feito: a lideranca vai para o lider do painel e quem segue liga o Follow (uma vez por clique)
function WBOT_PTTick(agora, P, eu, M, capitao)
	if table.getn(M) == 0 or WBOT.reset then return end
	local L = WBOT_ReconAcha(M, P.lider)
	-- v3.18 (usuario: "quero mudar manualmente o lider da party mas nao consigo, nem pelo jogo e nem pelo painel"; log do Char30:
	-- virou lider na mao e o bot dele devolveu ao lider do painel em 4 s): cada clique em ENTER TEAM / Form team passa a
	-- lideranca UMA vez, gravado no cfg de todos; depois disso quem o jogador escolher no jogo fica. Clicar no lider no
	-- painel (liderT) passa na hora, com o time ja no jogo.
	local k = P.id .. P.lider .. P.chama
	local feito, feitoT = WBOT_GetCfg("WBotPTLid") == k, WBOT_GetCfg("WBotPTLidT") == P.liderT
	local novo = P.liderT ~= "" and not feitoT and math.abs(os.time() - (tonumber(P.liderT) or 0)) < WBOT_PT_LIDER_VALE
	local function marca()
		if not feito then WBOT_SetCfg("WBotPTLid", k) end
		if P.liderT ~= "" and not feitoT then WBOT_SetCfg("WBotPTLidT", P.liderT) end
	end
	if capitao == P.lider then
		marca()
		if novo then WBOT_PTLiderNovo(agora, P, eu) end
	elseif capitao == eu and L and L.online and ((P.chama ~= "" and not feito) or novo) then
		marca()
		WBOT_SetCfg("WBotLiderVolta", P.lider .. ";" .. os.time())       -- o 36_reconexao passa a lideranca
		WBOT.reconZ = nil
		WBOT_TMemLog("panel team: giving the leadership to " .. P.lider)
	end
	if P.acaoT == "" or WBOT_GetCfg("WBotPTFeito") == P.acaoT then return end
	if eu == P.lider or not P.segueLider then
		WBOT_SetCfg("WBotPTFeito", P.acaoT)
		if WBOT_PTAtivo(P) then WBOT_PTLiderNovo(agora, P, eu) end      -- seguia o lider do time antigo
		return
	end
	if L == nil or not L.online or capitao ~= P.lider then return end
	WBOT_SetCfg("WBotPTFeito", P.acaoT)
	WBOT_PTSegue(agora, P.lider)
end

-- v3.18: o lider mudou pelo painel com o time no jogo: quem seguia (Follow ligado) segue o novo; o novo lider para de seguir.
-- Bot parado e quem nao seguia ninguem ficam como estao
function WBOT_PTLiderNovo(agora, P, eu)
	if not P.segueLider or not WBOT_FollowLigado() then return end
	if eu == P.lider then
		WBOT_SetCfg("WBotFollow", "0")
		WBOT_FollowCarregar()
		if WBOT.ligado then WBOT_Desligar("You lead the team now (team panel)") end
	elseif WBOT.ligado then WBOT_PTSegue(agora, P.lider) end
end

-- v3.18: botao "Leader" do menu ao lado do retrato: passa a lideranca a esse membro
function WBOT_PassarLider(i)
	local nome = WBOT.tmNome and WBOT.tmNome[i]
	local evid, _, _, _, online, _, n = uiTeamGetMemberInfo(i)
	if nome == nil or evid == nil or n ~= nome then return end
	if not WBOT_SouLider() then uiClientMsg("WBOT: only the team leader can do that", true) return end
	if not online then uiClientMsg("WBOT: " .. nome .. " is offline", true) return end
	WBOT_SetCfg("WBotLiderVolta", nome .. ";" .. os.time())
	WBOT.reconZ = {nome = nome, n = 1, prox = WBOT_Agora() + WBOT_RECON_Z}
	pcall(uiSendTestEvent, "WBOTZ" .. tostring(evid))
	WBOT_Log("RECON leader button: giving the leadership to " .. nome)
end

function WBOT_PTAtivo(P) return P ~= nil and string.sub(P.acaoT or "", -1) == "a" end

-- v3.28: alguem do time em que estou nao e do time do painel
function WBOT_PTDeFora(P, M)
	for _, m in ipairs(M) do if WBOT_TMemAcha(P.lista, m.nome) == nil then return true end end
	return false
end

-- v3.7: clique em "Form team" / ENTER TEAM com o pessoal espalhado: estou no time errado? (nunca dentro de cave)
function WBOT_PTTimeErrado(agora, P, eu, M, capitao)
	local misto = WBOT_PTAtivo(P) and WBOT_PTDeFora(P, M)      -- v3.28: time ativo: os de fora ocupam as vagas
	if not misto and WBOT_ReconAcha(M, P.lider) then return false end
	local fora = misto or capitao ~= eu and WBOT_TMemAcha(P.lista, capitao) == nil      -- o capitao e de fora do time do painel
	-- v3.23: ou esta salvo nos dois times, mas joga pelo outro
	local oc = capitao ~= eu and WBOT_TMemOutro(agora, capitao)
	if oc and oc.time and oc.time ~= P.id then fora = true end
	if eu ~= P.lider and not fora then
		local o = WBOT_TMemOutro(agora, P.lider)
		fora = o ~= nil and o.estado == 2                                     -- o lider ja tem outro time
	end
	if not fora then return false end
	-- v3.28: quem me segue, vai para o mesmo time e ainda esta na cave ficaria preso la sem ninguem para seguir: espero ele sair
	if misto then
		for _, s in ipairs(WBOT_GqSeguidores(agora)) do
			local _, pos = WBOT_FollowLerLuta(agora, s.nome)
			if WBOT_TMemAcha(P.lista, s.nome) and pos and (WBOT_FollowEhCave(pos[1]) or WBOT_FollowNaCave(pos[1])) then
				WBOT_TMEM.esperaCave = WBOT_TMEM.esperaCave or agora
				if agora - WBOT_TMEM.esperaCave < 600 then return false end
			end
		end
	end
	-- a 1a leitura do arquivo de quem me segue so registra: confere por 4 s antes de sair
	if misto then
		WBOT_TMEM.mistoT = WBOT_TMEM.mistoT or agora
		if agora - WBOT_TMEM.mistoT < 4 then return false end
	end
	local c = WBOT_Posicao()
	return c ~= nil and not WBOT_FollowEhCave(c) and not WBOT_FollowNaCave(c)
end

function WBOT_PTSegue(agora, lider)
	local n
	for i = 1, 4 do
		local m = WBOT_FollowMembro(i)
		if m and m.nome == lider then n = i end
	end
	if n == nil then return end
	WBOT_TMemLog("panel team: following " .. lider)
	if WBOT.ligado and WBOT_FollowLigado() and WBOT.followPessoa and WBOT.followPessoa.nome == lider
			and not WBOT.modoQuest and not WBOT.caveRun then return end
	WBOT.follow, WBOT.followMontadoAte = nil, nil
	WBOT_SetCfg("WBotFollow", "1")
	WBOT_SetCfg("WBotFollowAlvo", tostring(n))
	WBOT.followPessoa = {nome = lider}
	WBOT_FollowCarregar()
	if WBOT.ligado and (WBOT.modoQuest or WBOT.caveRun or WBOT.huntIr) then WBOT_Desligar("Following " .. lider .. " (team panel)") end
	if not WBOT.ligado then WBOT_RELIGAR = {segue = true} end       -- o OnUpdate da o Start
	uiClientMsg("WBOT: team ready, following " .. lider, true)
end

-- ===== avisos para o painel (vao no cartao do personagem, 56_cartao) =====
-- "livres total vida mana gearOk gearTotal dia": -1 = nao sei / nao usa. vida e mana = pocoes usaveis das familias dos atalhos
WBOT_PT_AVISO_CADA = 55
function WBOT_PainelAvisos(agora)
	local A = WBOT.ptAvisos
	if A and agora < A.prox then return A.txt end
	A = A or {n = 0}
	WBOT.ptAvisos = A
	A.prox, A.n = agora + WBOT_PT_AVISO_CADA, A.n + 1
	local _, livres, total = WBOT_BolsaItens()
	local v = {-1, -1}
	local okP, fams = pcall(function() return WBOT_PotFamilias(WBOT_PotNaBolsa()) end)
	if okP then for _, f in pairs(fams) do
		if f.tipo == 1 or f.tipo == 2 then v[f.tipo] = math.max(v[f.tipo], 0) + f.total end
	end end
	-- nota do equipamento: so depois do 1o minuto (o arquivo do personagem ja foi gravado)
	local gok, gt = -1, -1
	if A.n > 1 and WBOT_GearArq and WBOT_GearDados() then
		pcall(function()
			local P = WBOT_GearLerArq(WBOT_GearArq(WBOT_TMemMundo(), WBOT_CfgNome()))
			if P then
				P.ficam = WBOT_GuardFicam(P)
				WBOT_GearAvaliar(P, {})
				gok, gt = P.ok, P.total
			end
		end)
	end
	local okD, dia = pcall(WBOT_DiaTexto, WBOT_CfgNome())
	A.txt = table.concat({total > 0 and livres or -1, total, v[1], v[2], gok, gt, okD and dia or ""}, "\t")
	return A.txt
end
