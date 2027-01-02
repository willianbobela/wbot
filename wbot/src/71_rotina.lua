-- WBOT modulo 71_rotina: lista "On start" do time do painel (o que o time faz sozinho depois de entrar).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- ===== v3.5 (pedido do usuario, 29/12) =====
-- A lista vem do wbot_times.txt (linhas "R chave n" do time, 69_paineltime). Regras do usuario:
--   cada um, ao entrar: busca o correio (peca do guardador, e veste) -> armazem -> manda ao guardador o que sobra -> vende
--   o resto, nesta ordem. Faltando alguem: os que ja entraram vao cacar no ponto marcado do lider e voltam quando ele entrar.
--   Stop no lider = a lista pausa (Continue / Skip / Restart / Start now no painel). Dia novo do servidor = comeca de novo.
-- O lider comanda; quem segue continua no Follow (as caves e a quest de guilda ja levam o time) e faz as tarefas de itens
-- com as proprias regras. Arquivos: wbot_rot_<nome>.txt (WBOT_ResetGravar, 1 s):
--   lider:  "seq L|rodada|passo|fase|chave" e, na 2a linha, o texto para o painel
--   membro: "seq M|arrumado|feito"          feito = "rodada:passo:vez" da ultima tarefa de itens
--   wbot_rotcmd_<id do time>.txt (painel): "os.time comando"  (agora, segue, pula, zera)
-- Durante a lista as opcoes de cave / quest / Follow do lider sao trocadas so na memoria (WBOT.cfgPor, 00_base): o cfg dele
-- nao muda.
WBOT_ROT_ESPERA = 600        -- s esperando os outros terminarem uma tarefa de itens
WBOT_ROT_SUB_MAX = 420       -- s para cada ida (correio, armazem...)
WBOT_ROT_RECUSA = 120         -- pedidos de entrada recusados = passa para a proxima tarefa
WBOT_ROT_ITENS = {sort = {"mail", "wh", "keep", "sell"}, mail = {"mail"}, wh = {"wh"}, keep = {"keep"}, sell = {"sell"}, pot = {"pot"}, enc = {"enc"}}
WBOT_ROT_NOMES = {sort = "Mail, warehouse, keeper, sell", mail = "Check mail", wh = "Warehouse", keep = "Send spares to keeper",
	sell = "Sell", pot = "Buy potions", enc = "Enhance", quest = "Quest route", hunt = "Hunt"}
WBOT_ROT_GUILDA = {g2 = "2G", g3 = "3G", g5 = "5G"}

function WBOT_RotLog(s) if WBOT_Log then pcall(WBOT_Log, "TEAM list: " .. s) end end

function WBOT_RotNome(t)
	local k = t.chave
	local _, _, g, r = string.find(k, "^(g%d)(r?)$")
	if g and WBOT_ROT_GUILDA[g] then
		return "Guild quest: " .. (WBOT_CROpcao(WBOT_ROT_GUILDA[g]) or {}).nome .. (r == "r" and " + reputation" or "")
	end
	if string.sub(k, 1, 2) == "c:" then
		local o = WBOT_CROpcao(string.sub(k, 3))
		return o and (o.nome .. ", " .. o.modoNome .. (t.n > 1 and (" x" .. t.n) or "")) or k
	end
	return (WBOT_ROT_NOMES[k] or k) .. (k == "quest" and (" " .. t.n * 30 .. " min") or "")
end

function WBOT_RotGravar()
	local R = WBOT.rot
	WBOT_SetCfg("WBotRot", table.concat({R.papel, R.rodada, R.dia or "", R.passo or 1, R.fase or "", R.voltas or 0, R.arrumado and 1 or 0, R.feito or "", R.vez or 1, R.jaVai and 1 or 0}, ";"))
end

function WBOT_RotCarregar(papel, rodada)
	local c = {}
	for x in string.gfind((WBOT_GetCfg("WBotRot") or "") .. ";", "([^;]*);") do table.insert(c, x) end
	if c[1] == papel and c[2] == rodada then
		return {papel = papel, rodada = rodada, dia = c[3], passo = tonumber(c[4]) or 1, fase = c[5], voltas = tonumber(c[6]) or 0,
			arrumado = c[7] == "1", feito = c[8], vez = tonumber(c[9]) or 1, jaVai = c[10] == "1", voltou = true}
	end
	return {papel = papel, rodada = rodada, dia = (WBOT_DiaHoje()), passo = 1, fase = "arruma", voltas = 0, vez = 1}
end

-- ===== tarefas de itens (cada um as suas) =====
function WBOT_RotLivre(agora)
	if WBOT.bolsa or WBOT.loot or WBOT.reset or WBOT_Apanhando(agora) or WBOT_EncantandoEu() then return false end
	local hp = uiGetMyInfo("Hp")
	return (tonumber(hp) or 0) > 0
end

-- comeca a ida; false = nada a fazer
function WBOT_RotSub(agora, s)
	if s == "mail" or s == "keep" then
		if not WBOT_GearDados() or WBOT_BolsaNpc("mail") == nil then return false end
		local _, livres = WBOT_BolsaItens()
		if s == "mail" then
			local pend = WBOT_EntregaPendentes()
			if livres < 1 or (pend == 0 and not WBOT_EntregaSouGuard()) then return false end
			WBOT_EntregaIr("team list")
		else
			local m1, m2 = uiGetMyInfo("Money")
			local dest = WBOT_GuardLer(WBOT_BestMundoNome())
			local P = WBOT_VestirEu()
			if P == nil or dest == nil or WBOT_EntregaSouGuard() or (tonumber(m1) or 0) + (tonumber(m2) or 0) < WBOT_BOLSA_POSTAGEM then return false end
			local n = table.getn(WBOT_GuardLista(P, false))
			if n == 0 then return false end
			WBOT_GuardIr(dest, false, n)
		end
	elseif s == "wh" then WBOT_BolsaIrAgora("banco", {quiet = true})
	elseif s == "sell" then WBOT_BolsaIrAgora("vender", {quiet = true})
	elseif s == "pot" then
		local lst = {}
		for nome, f in pairs(WBOT_PotFamilias(WBOT_PotNaBolsa())) do if f.total < WBOT_PotQtd() then table.insert(lst, nome) end end
		table.sort(lst)
		if table.getn(lst) > 0 then WBOT_PotIr(agora, lst, true) end
	elseif s == "enc" then                       -- v3.8: a aba Enhance de cada um (itens e energia minima)
		WBOT.enc.pausaAte = nil
		WBOT_EncForcar("team list")
		return WBOT.enc.forcar == true
	end
	return WBOT.bolsa ~= nil
end

-- true = terminou tudo
function WBOT_RotItens(agora, chave)
	local R = WBOT.rot
	local I = R.itens
	if I == nil or I.chave ~= chave then I = {chave = chave, k = 0, prox = agora + 1}; R.itens = I end
	if WBOT.bolsa then
		if I.t and agora - I.t > WBOT_ROT_SUB_MAX then
			WBOT_RotLog("item step took too long: skipped")
			pcall(WBOT_BolsaCancelar, agora)
		end
		return false
	end
	if agora < I.prox or not WBOT_RotLivre(agora) then return false end
	local c = WBOT_Posicao()
	local l = WBOT_ROT_ITENS[chave]
	if c == nil then return false end
	if c == WBOT_GQ_CENA or WBOT_FollowEhCave(c) then            -- dentro de cave: nao sai so por isso
		WBOT_RotLog("inside a cave: item steps skipped")
		R.itens = nil
		return true
	end
	I.k = I.k + 1
	if l[I.k] == nil then R.itens = nil; return true end
	local ok, foi = pcall(WBOT_RotSub, agora, l[I.k])
	if not ok then WBOT_RotLog("error in " .. l[I.k] .. ": " .. tostring(foi)) end
	if ok and foi then
		I.t = agora
		WBOT_RotLog("items: " .. WBOT_ROT_NOMES[l[I.k]])
	end
	I.prox = agora + ((foi and l[I.k] == "mail") and 12 or 2)     -- depois do correio: tempo de vestir
	return false
end

-- ===== lider =====
function WBOT_RotFase(fase, passo)
	local R = WBOT.rot
	R.fase, R.desde, R.ligou, R.itens = fase, WBOT_Agora(), nil, nil
	if passo then R.passo, R.voltas = passo, 0 end
	WBOT_RotGravar()
end

-- liga o bot do lider com as opcoes da tarefa
function WBOT_RotLigar(cfg, quest)
	if WBOT.ligado then WBOT_Desligar("Team list") end
	local c = {WBotFollow = "0", WBotRev = "1", WBotCavePonto = "0", WBotCaveRun = "", WBotGqPega = "0", WBotGqRep = "0", WBotGqRepu = "0", WBotCaveReset = "0"}
	for k, v in pairs(cfg or {}) do c[k] = v end
	WBOT.cfgPor = c
	WBOT.rot.voltasRun = 0
	if quest then WBOT_QLigarDesligar(true) else WBOT_LigarDesligar() end
	WBOT.rot.ligou = WBOT.ligado
	return WBOT.ligado
end

function WBOT_RotSoltar()
	WBOT.cfgPor = nil
	WBOT.rot.ligou = nil
end

-- quem ainda nao esta no time / quem ainda nao arrumou os itens
function WBOT_RotTime(agora, P, M)
	local faltam, arrumando = {}, {}
	for _, p in ipairs(P.lista) do
		local m = WBOT_ReconAcha(M, p.nome)
		local l = WBOT_ResetLer(agora, "wbot_rot_", p.nome)
		if m == nil or not m.online then table.insert(faltam, p.nome)
		elseif l then
			local _, _, a, f = string.find(l[1], "^%d+ M|(%d)|(.*)$")
			p.feito = f
			if a == "0" then table.insert(arrumando, p.nome) end
		end
	end
	return faltam, arrumando
end

-- comeca a tarefa do passo; false = nao ha o que fazer nela
function WBOT_RotComecar(agora, P)
	local R = WBOT.rot
	local t = P.tarefas[R.passo]
	local k = t.chave
	WBOT_RotLog("step " .. R.passo .. " of " .. table.getn(P.tarefas) .. ": " .. WBOT_RotNome(t))
	if WBOT_ROT_ITENS[k] then R.vez = (R.vez or 1) + 1; WBOT_RotSoltar(); WBOT_RotGravar(); return true end
	local _, _, g, r = string.find(k, "^(g%d)(r?)$")
	if g then
		local modo = WBOT_ROT_GUILDA[g]
		if modo == nil then return false end
		if r ~= "r" and WBOT.dia and WBOT_DiaFeito(WBOT.dia.n, modo) and WBOT_GetCfg("WBotGqAjuda") ~= "1" then
			WBOT_RotLog("already done today")
			return false
		end
		return WBOT_RotLigar({WBotCaveRun = modo, WBotGqPega = "1", WBotGqRep = "1", WBotGqRepu = (r == "r") and "1" or "0"})
	end
	if string.sub(k, 1, 2) == "c:" then
		local o = WBOT_CROpcao(string.sub(k, 3))
		if o == nil or o.off then return false end
		local falta = t.n - R.voltas
		if falta < 1 then return false end
		if not WBOT_RotLigar({WBotCaveRun = o.chave, WBotCaveReset = (t.n > 1) and "1" or "0"}) then return false end
		if WBOT.caveRun and not o.kill then WBOT.caveRun.rotN = falta end
		return true
	end
	if k == "quest" then return WBOT_RotLigar(nil, true) end
	if k == "hunt" then return WBOT_RotLigar() end
	return false
end

function WBOT_RotProximo(agora, P)
	local R = WBOT.rot
	WBOT_RotSoltar()
	if P.tarefas[R.passo + 1] then WBOT_RotFase("junta", R.passo + 1)
	else
		WBOT_RotFase("fim", R.passo)
		uiClientMsg("WBOT: team list done", true)
		WBOT_RotLog("done")
	end
end

function WBOT_RotPausa(txt)
	WBOT_RotSoltar()
	WBOT_RotFase("pausa")
	uiClientMsg("WBOT: team list paused (" .. txt .. "). Continue it in the teams panel.", true)
	WBOT_RotLog("paused: " .. txt)
end

function WBOT_RotComando(agora, P)
	local R = WBOT.rot
	local l = WBOT_PTLinhas("wbot_rotcmd_" .. P.id .. ".txt")
	local _, _, t, cmd = string.find((l and l[1] and l[1][1] ~= "" and (l[1][1] .. " " .. (l[1][2] or ""))) or "", "^(%d+) (%a+)$")
	if t == nil or t == WBOT_GetCfg("WBotRotCmd") then return end
	WBOT_SetCfg("WBotRotCmd", t)
	if os.time() - tonumber(t) > 120 then return end            -- clique velho (o lider estava fora)
	WBOT_RotLog("panel: " .. cmd)
	local parar = function() if R.ligou and WBOT.ligado then WBOT_Desligar("Team list") end; WBOT_RotSoltar() end
	if cmd == "agora" then
		R.jaVai = true
		WBOT_RotGravar()
		if R.fase == "pausa" or R.fase == "fim" then parar(); WBOT_RotFase("junta", R.fase == "fim" and 1 or R.passo) end
	elseif cmd == "segue" and R.fase == "pausa" then WBOT_RotFase("junta")
	elseif cmd == "pausa" and R.fase ~= "fim" then parar(); WBOT_RotPausa("panel")
	elseif cmd == "pula" and R.fase ~= "fim" then parar(); WBOT_RotProximo(agora, P)
	elseif cmd == "zera" then
		parar()
		R.dia, R.jaVai = (WBOT_DiaHoje()), nil
		WBOT_RotFase("arruma", 1)
	end
end

function WBOT_RotLider(agora, P, M)
	local R = WBOT.rot
	WBOT_RotComando(agora, P)
	local n = table.getn(P.tarefas)
	if R.passo > n then R.passo = math.max(1, n); if R.fase ~= "fim" then WBOT_RotFase("fim") end end
	local t = P.tarefas[R.passo]
	local pre = R.passo .. "/" .. n .. " "
	-- o jogador apertou Stop (ou mandou parar) no meio
	if R.ligou and not WBOT.ligado and WBOT.reset == nil then
		local m = WBOT.desligouPor or ""
		if m == "" or m == "Stopped" or string.find(m, "^Stopped") then WBOT_RotPausa("Stop"); return "Paused at " .. pre .. WBOT_RotNome(t) end
	end
	if R.fase == "pausa" then return "Paused at " .. pre .. WBOT_RotNome(t) end
	if (R.fase == "fim" or (R.fase == "tarefa" and t.chave == "hunt")) and R.dia ~= (WBOT_DiaHoje()) and WBOT_RotLivre(agora) then
		WBOT_RotLog("new day: starting again")
		if R.ligou and WBOT.ligado then WBOT_Desligar("Team list") end
		WBOT_RotSoltar()
		R.dia, R.jaVai = (WBOT_DiaHoje()), nil
		WBOT_RotFase("arruma", 1)
	end
	if R.fase == "fim" then return "List done" end
	if R.fase == "arruma" then
		if not WBOT_RotItens(agora, "sort") then return "Sorting items" end
		R.arrumado = true
		WBOT_RotFase("junta")
	end
	local faltam, arrumando = WBOT_RotTime(agora, P, M)
	if R.fase == "junta" then
		local nf, na = table.getn(faltam), table.getn(arrumando)
		R.arrDesde = (na > 0) and (R.arrDesde or agora) or nil
		if (nf == 0 or R.jaVai) and (na == 0 or agora - R.arrDesde > WBOT_ROT_ESPERA) then
			if R.ligou then                                       -- cacando enquanto esperava: termina a luta
				if WBOT_Apanhando(agora) or not WBOT_RotLivre(agora) then return "Everybody is here: finishing the fight" end
				WBOT_Desligar("Team list")
				WBOT_RotSoltar()
			end
			if not WBOT_RotLivre(agora) then return pre .. "Getting ready" end
			WBOT_RotFase("tarefa")
			if WBOT_RotComecar(agora, P) == false then WBOT_RotProximo(agora, P) end
			return pre .. WBOT_RotNome(t)
		end
		if nf > 0 and not R.jaVai then
			if na == 0 and not R.ligou and WBOT_QPontoLer() and WBOT_RotLivre(agora) then
				WBOT_RotLog("missing " .. table.concat(faltam, ", ") .. ": hunting until he is back")
				WBOT_RotLigar()
			end
			return "Waiting for " .. table.concat(faltam, ", ") .. (R.ligou and " (hunting)" or "")
		end
		return "Waiting for " .. table.concat(arrumando, ", ") .. " (sorting items)"
	end
	-- tarefa em andamento
	if WBOT_ROT_ITENS[t.chave] then
		if not R.euFiz then
			if not WBOT_RotItens(agora, t.chave) then return pre .. WBOT_RotNome(t) end
			R.euFiz = true
		end
		local tag = R.rodada .. ":" .. R.passo .. ":" .. R.vez
		local esp = {}
		for _, p in ipairs(P.lista) do
			local m = WBOT_ReconAcha(M, p.nome)
			if m and m.online and p.feito and p.feito ~= tag then table.insert(esp, p.nome) end
		end
		if table.getn(esp) > 0 and agora - (R.desde or agora) < WBOT_ROT_ESPERA then return pre .. WBOT_RotNome(t) .. ": waiting " .. table.concat(esp, ", ") end
		R.euFiz = nil
		WBOT_RotProximo(agora, P)
		return pre .. WBOT_RotNome(t)
	end
	if not R.ligou then                                              -- depois do -wbotr / queda: a mesma tarefa de novo
		if WBOT_RotLivre(agora) and WBOT_RotComecar(agora, P) == false then WBOT_RotProximo(agora, P) end
		return pre .. WBOT_RotNome(t)
	end
	if not WBOT.ligado then
		if WBOT.reset then return pre .. WBOT_RotNome(t) end
		WBOT_RotLog("step " .. R.passo .. " ended: " .. tostring(WBOT.desligouPor))
		WBOT_RotProximo(agora, P)
		return pre .. WBOT_RotNome(t)
	end
	local run = WBOT.caveRun
	if run then
		if run.rotN and (run.voltas or 0) > (R.voltasRun or 0) then
			R.voltas, R.voltasRun = R.voltas + run.voltas - (R.voltasRun or 0), run.voltas
			WBOT_RotGravar()
		end
		if run.entrar and run.tent0 and (WBOT.caveTent or 0) - run.tent0 >= WBOT_ROT_RECUSA then
			uiClientMsg("WBOT: " .. run.nome .. " did not let the team in: next task of the list", true)
			WBOT_Desligar("Team list: entry refused")
		end
	end
	if t.chave == "quest" and agora - (R.desde or agora) > t.n * 1800 and WBOT_RotLivre(agora) and not WBOT.qEntregando then
		WBOT_Desligar("Team list: quest time is over")
	end
	return pre .. WBOT_RotNome(t)
end

-- ===== membro =====
function WBOT_RotMembro(agora, P)
	local R = WBOT.rot
	if not R.arrumado then
		if WBOT_RotItens(agora, "sort") then R.arrumado = true; WBOT_RotGravar() end
		return
	end
	local l = WBOT_ResetLer(agora, "wbot_rot_", P.lider)
	if l == nil then return end
	local _, _, rodada, passo, fase, chave, vez = string.find(l[1], "^%d+ L|([^|]*)|(%d+)|([^|]*)|([^|]*)|(%d+)$")
	if fase ~= "tarefa" or WBOT_ROT_ITENS[chave] == nil then
		if R.itens then R.itens = nil end
		return
	end
	local tag = rodada .. ":" .. passo .. ":" .. vez
	if R.feito == tag then return end
	if WBOT_RotItens(agora, chave) then R.feito = tag; WBOT_RotGravar() end
end

-- chamada pelo OnUpdate (1 vez por segundo), com o bot ligado ou parado
function WBOT_RotTick(agora)
	local P = WBOT_PTLer(agora)
	local eu = WBOT_CfgNome()
	if P == nil or eu == nil or P.acaoT == "" or WBOT_PTAtivo(P) or table.getn(P.tarefas or {}) == 0 or WBOT.hellPapel then
		if WBOT.rot then
			if WBOT.rot.ligou and WBOT.ligado then WBOT_Desligar("Team list removed") end
			WBOT.rot, WBOT.cfgPor = nil, nil
		end
		return
	end
	local papel = (eu == P.lider) and "L" or "M"
	local rodada = P.id .. "-" .. P.acaoT
	if WBOT.rot == nil or WBOT.rot.papel ~= papel or WBOT.rot.rodada ~= rodada then
		if WBOT.rot and WBOT.rot.ligou and WBOT.ligado then WBOT_Desligar("Team list") end
		WBOT.cfgPor = nil
		WBOT.rot = WBOT_RotCarregar(papel, rodada)
		WBOT.rot.nasceu = agora
		WBOT_RotLog((papel == "L" and "leading" or "following " .. P.lider) .. ", " .. table.getn(P.tarefas) .. " task(s)" .. (WBOT.rot.voltou and ", continuing at " .. WBOT.rot.passo or ""))
	end
	local R = WBOT.rot
	if agora - R.nasceu < WBOT_PT_ESPERA then return end          -- deixa o personagem carregar
	if papel == "M" then
		WBOT_RotMembro(agora, P)
		WBOT_ResetGravar("wbot_rot_", "M|" .. (R.arrumado and 1 or 0) .. "|" .. (R.feito or ""))
		return
	end
	R.txt = WBOT_RotLider(agora, P, WBOT_ReconMembros())
	local t = P.tarefas[R.passo]
	WBOT_ResetGravar("wbot_rot_", "L|" .. R.rodada .. "|" .. R.passo .. "|" .. R.fase .. "|" .. (t and t.chave or "") .. "|" .. (R.vez or 1) .. "\n" .. tostring(R.txt))
end
