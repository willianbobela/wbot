-- WBOT modulo 36_reconexao: v2.191/v2.225 queda dentro do jogo ("Connection interrupted" ou o client que fecha).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)
-- Pedido do usuario: o personagem que cai entra de novo sozinho (WBOT.bat, wbot_login.py: tenta sem parar, com fila e
-- servidor ocupado) e o bot volta como estava; se quem caiu era o lider do time, quem ficou lider devolve a lideranca.
-- 1) WBotVivo = "<os.time>;<mundo>;<modo>" no cfg do personagem, a cada 10 s com o bot ligado (modo: q = modo Quest,
--    r = pela rota, x = fora do cave run: v3.11). O Stop apaga. Depois da queda o WLOGIN_Mundo (fila/frm_wbot_fila.lua) le e liga de novo.
-- 2) Lider que caiu: o jogo passa o capitao a outro membro e o que caiu fica no time offline. Quem virou capitao (com o
--    WBOT carregado, ligado ou nao) guarda o nome (WBotLiderVolta) e, quando ele volta online, manda "WBOTZ<id>"
--    (c2s_team_elevate_captain, wbot_client.py) ate ele ser o capitao de novo. Se o jogo tirou o que caiu do time,
--    convida pelo nome; o que volta aceita o convite de quem estava no time dele (WBotTimeUlt, aceite armado WBOTY).
--    v2.225: quem convida grava wbot_volta_<nome de quem caiu>.txt = "<os.time> <meu nome>": quem voltou arma o aceite
--    so para ele (o patch arma um id por vez; trocando de id a cada 3 s, o convite quase sempre chegava no id errado).

WBOT_RECON_VIVO = 10          -- s entre gravacoes do estado com o bot ligado
WBOT_RECON_VALE = 86400       -- s: estado mais velho que isso nao religa
WBOT_RECON_LIDER_VALE = 7200  -- s esperando o lider que caiu voltar
WBOT_RECON_Z = 5              -- s entre pedidos de passar a lideranca
WBOT_RECON_Z_VEZES = 12
WBOT_RECON_CONVITE = 10       -- s entre convites ao lider que saiu do time
WBOT_RECON_ACEITE = 3         -- s entre trocas do aceite armado (um id por vez)
WBOT_RECON_ACEITE_VALE = 600  -- s depois de voltar aceitando convite do time antigo

function WBOT_ReconMundo()
	if WBOT_BestMundoNome then
		local ok, w = pcall(WBOT_BestMundoNome)
		if ok and w then return w end
	end
	return ""
end

function WBOT_ReconGravar(agora)
	if not WBOT.ligado then return end
	if agora < (WBOT.reconProx or 0) then return end
	WBOT.reconProx = agora + WBOT_RECON_VIVO
	if not (os and os.time) then return end
	-- v3.11 (Char40, 30/12): seguia o lider com um modo de cave marcado na aba; caiu e voltou fazendo a cave sozinho
	local modo = (WBOT.modoQuest and "q" or "n") .. (({rota = "r", moon = "m", rep = "p"})[WBOT_QModo()] or "") .. (WBOT.caveRun == nil and "x" or "")
	WBOT_SetCfg("WBotVivo", tostring(os.time()) .. ";" .. WBOT_ReconMundo() .. ";" .. modo)
end

-- chamado pelo WBOT_Desligar: parado de proposito (ou pelo proprio bot) = nao religa depois de uma queda
function WBOT_ReconParou()
	WBOT.reconProx = 0
	if WBOT_CfgNome and WBOT_CfgNome() and (WBOT_GetCfg("WBotVivo") or "") ~= "" then WBOT_SetCfg("WBotVivo", "") end
end

-- membros do time (sem mim): {evid, nome, capitao, online}
function WBOT_ReconMembros()
	local l = {}
	if not uiTeamGetMemberInfo then return l end
	for n = 1, 4 do
		local ok, evid, _, cap, _, online, _, nome = pcall(uiTeamGetMemberInfo, n)
		if ok and evid ~= nil and nome ~= nil and nome ~= "" then
			table.insert(l, {evid = tostring(evid), nome = tostring(nome), cap = (cap == true or cap == 1),
				online = not (online == false or online == 0)})
		end
	end
	return l
end

function WBOT_ReconLider(agora)
	if agora < (WBOT.reconLiderProx or 0) then return end
	WBOT.reconLiderProx = agora + 1
	local eu = WBOT_CfgNome and WBOT_CfgNome()
	if eu == nil then return end
	local M = WBOT_ReconMembros()
	local agoraS = (os and os.time) and os.time() or 0
	-- ids do time (o que volta aceita o convite deles)
	if table.getn(M) > 0 then
		local ids = {}
		for _, m in ipairs(M) do table.insert(ids, m.evid .. ":" .. m.nome) end
		local v = tostring(agoraS) .. ";" .. table.concat(ids, ",")
		if agora >= (WBOT.reconIdsProx or 0) then
			WBOT.reconIdsProx = agora + 30
			WBOT_SetCfg("WBotTimeUlt", v)
		end
	end
	local capitao, souCap = nil, table.getn(M) > 0
	for _, m in ipairs(M) do if m.cap then capitao = m; souCap = false end end
	-- lider visto online (outro): se cair e eu virar capitao, devolvo
	if capitao and capitao.online then WBOT.reconUltLider = capitao.nome end
	if souCap and WBOT.reconUltLider then
		for _, m in ipairs(M) do
			if m.nome == WBOT.reconUltLider and not m.online then
				WBOT_SetCfg("WBotLiderVolta", m.nome .. ";" .. tostring(agoraS))
				WBOT_Log("RECON leader " .. m.nome .. " went offline and I am the leader now: giving it back when he returns")
				WBOT.reconUltLider = nil
				WBOT.reconZ = nil
			end
		end
	end
	local _, _, volta, t = string.find(WBOT_GetCfg("WBotLiderVolta") or "", "^(.-);(%d+)$")
	if volta == nil then return end
	if agoraS - (tonumber(t) or 0) > WBOT_RECON_LIDER_VALE or table.getn(M) == 0 and agoraS - (tonumber(t) or 0) > 600 then
		WBOT_SetCfg("WBotLiderVolta", "")
		WBOT_Log("RECON gave up giving the leadership back to " .. volta)
		return
	end
	local ele
	for _, m in ipairs(M) do if m.nome == volta then ele = m end end
	if ele and ele.cap then
		WBOT_SetCfg("WBotLiderVolta", "")
		WBOT_Log("RECON " .. volta .. " is the leader again")
		WBOT.reconZ = nil
		return
	end
	if not souCap then
		if capitao and capitao.nome ~= volta then WBOT_SetCfg("WBotLiderVolta", "") end   -- outro cuida
		return
	end
	if ele == nil then
		-- o jogo tirou ele do time: convida pelo nome (ele aceita o convite de quem estava no time dele)
		if uiTeamInviteByName and agora >= (WBOT.reconConvite or 0) then
			-- 1o o arquivo (quem voltou arma o aceite), o convite na passada seguinte
			local avisado = WBOT.reconAviso == volta
			WBOT_ReconAvisar(volta, eu, agoraS)
			WBOT.reconConvite = agora + (avisado and WBOT_RECON_CONVITE or WBOT_RECON_ACEITE + 1)
			if not avisado then WBOT.reconAviso = volta; return end
			pcall(uiTeamInviteByName, volta)
			WBOT_Log("RECON " .. volta .. " is not in the team: inviting him again")
		end
		return
	end
	if not ele.online then return end
	local Z = WBOT.reconZ
	if Z == nil or Z.nome ~= volta then Z = {nome = volta, n = 0, prox = agora + 2}; WBOT.reconZ = Z end
	if agora < Z.prox or Z.n >= WBOT_RECON_Z_VEZES then return end
	Z.n, Z.prox = Z.n + 1, agora + WBOT_RECON_Z
	pcall(uiSendTestEvent, "WBOTZ" .. ele.evid)
	WBOT_Log("RECON " .. volta .. " is back: giving him the leadership (try " .. Z.n .. ")")
end

function WBOT_ReconArqVolta(nome)
	return WBOT_CFG_DIR .. "wbot_volta_" .. string.gsub(tostring(nome), "[^%w_%-]", "_") .. WBOT_MundoSufixo() .. ".txt"
end

function WBOT_ReconAvisar(quem, eu, agoraS)
	if io == nil or io.open == nil then return end
	local ok, f = pcall(io.open, WBOT_ReconArqVolta(quem), "w")
	if not ok or f == nil then return end
	f:write(tostring(agoraS) .. " " .. tostring(eu) .. "\n")
	f:close()
end

-- nome de quem esta me convidando (arquivo de ate 60 s)
function WBOT_ReconQuemConvida()
	local eu = WBOT_CfgNome()
	if eu == nil or io == nil or io.open == nil then return nil end
	local ok, f = pcall(io.open, WBOT_ReconArqVolta(eu), "r")
	if not ok or f == nil then return nil end
	local l = f:read("*l") or ""
	f:close()
	local _, _, t, nome = string.find(l, "^(%d+) (.+)$")
	if t == nil or math.abs(os.time() - tonumber(t)) > 60 then return nil end
	return nome
end

-- quem voltou da queda e ficou sem time: aceita o convite de quem estava no time (um id armado por vez)
function WBOT_ReconAceite(agora)
	local A = WBOT.reconAceite
	if A == nil then return end
	if agora > A.ate or table.getn(WBOT_ReconMembros()) > 0 then
		WBOT.reconAceite = nil
		pcall(uiSendTestEvent, "WBOTY")    -- desarma
		return
	end
	if agora < A.prox or agora < (WBOT.tmemArmaAte or 0) then return end   -- v2.283: a memoria de time esta aceitando um convite
	A.prox = agora + WBOT_RECON_ACEITE
	local quem = WBOT_ReconQuemConvida()
	for _, p in ipairs(A.ids) do
		if quem and p.nome == quem then
			pcall(uiSendTestEvent, "WBOTY" .. p.id)
			return
		end
	end
	A.i = math.mod(A.i, table.getn(A.ids)) + 1      -- ninguem avisou ainda: um por vez
	pcall(uiSendTestEvent, "WBOTY" .. A.ids[A.i].id)
end

-- chamado uma vez quando o bot liga de novo depois da queda
function WBOT_ReconVoltou(agora)
	local _, _, t, ids = string.find(WBOT_GetCfg("WBotTimeUlt") or "", "^(%d+);(.*)$")
	local agoraS = (os and os.time) and os.time() or 0
	if t == nil or agoraS - tonumber(t) > WBOT_RECON_VALE then return end
	local l = {}
	for p in string.gfind(ids or "", "[^,]+") do
		local _, _, id, nome = string.find(p, "^(%d+):?(.*)$")
		if id then table.insert(l, {id = id, nome = nome}) end
	end
	if table.getn(l) == 0 or table.getn(WBOT_ReconMembros()) > 0 then return end
	-- v2.283 (pedido do usuario): com a memoria de time ligada, 30 s online antes de aceitar
	local espera = 1
	if (WBOT_TMemLigada() or WBOT_PTLer(agora)) and WBOT_TMEM.desde then espera = math.max(1, WBOT_TMEM_ESPERA - (agora - WBOT_TMEM.desde)) end
	WBOT.reconAceite = {ids = l, i = 0, prox = agora + espera, ate = agora + WBOT_RECON_ACEITE_VALE}
	WBOT_Log("RECON back without a team: accepting the invite of my old team (" .. table.getn(l) .. " members)")
end

function WBOT_ReconTick(agora)
	WBOT_ReconGravar(agora)
	WBOT_ReconAceite(agora)
	WBOT_ReconLider(agora)
end
