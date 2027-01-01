-- WBOT modulo 47_guilda: quest de guilda da Snake Cave do comeco ao fim (v2.223).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- Pedido do usuario: rota ate o Stone of Sword (Guild Demesne) para pegar e entregar a quest 476 do modo "Guild quest
-- (kill list)"; quem segue pega e entrega junto e o seguido espera todos; saiu da cave = Guild Token e entrega; repetir
-- ate o limite do dia. Dados oficiais: task.dat 476 = 3 por dia por personagem (t_23c) e 100 de contribuicao da guilda
-- por entrega (TodayGuildContributeLeft >= 100, GuildBuildingLevel(3) >= 1); guild_building.csv: Stone of Sword 4561 em
-- 384,77 da cena 9 (sbp002); Janitor 4566 (Stone City) entra e 4567 sai. O limite nao e contado aqui: o NPC deixa de
-- oferecer a quest (dialogo sem o link TryAccept) = acabou por hoje (ou a guilda nao tem mais contribuicao no dia).
-- Caixas da aba Caves (Snake Cave): WBotGqPega (pegar/entregar) e WBotGqRep (repetir).
-- Quem roda o modo (o seguido) grava ui/wbot_gq_<nome>.txt; quem segue le o dele e grava o seu:
--   "seq fase id tem pronta naoId rep modo segue" (tem: 0 nenhuma, 1 alguma, 2 todas; modo = chave de WBOT_KILL): fase 1 pegar, 2 cave, 3 entregar, 4 reset da cave,
--   5 pegar / 6 entregar a de reputacao (v2.229), 0 = so seguindo; depois de rep: tem e pronta da de reputacao (2 digitos);
--   id = rodada do seguido; naoId = rodada em que ja tentei tudo (pegar / entregar); segue = nome de quem eu sigo ("-" = ninguem).
WBOT_GQ_CENA = 9
WBOT_GQ_TOKEN = 4034
WBOT_GQ_LOCAIS = {
	pedra = {9, 384, 77, "Stone of Sword", 4561},
	entra = {1, 244, -477, "Janitor of Guild Demesne", 4566},
	sai = {9, 336, 101, "Janitor of Guild Demesne", 4567},
}
WBOT_GQ_ESPERA_VELHO = 60   -- v2.224: idem, membro com um WBOT de versao antiga (nao da para saber se ele me segue)
WBOT_GQ_ESPERA = 180        -- s no maximo esperando quem segue pegar / entregar
WBOT_GQ_MAX = 600           -- s no total tentando pegar / entregar (com a viagem)
WBOT_GQ_NPC_MAX = 90        -- s do lado de um NPC sem conseguir
WBOT_GQ_SEM = 3             -- dialogos sem a quest = nao oferece
WBOT_GQ_VALE = 6            -- s que o arquivo vale sem mudar
WBOT_GQ_VER = 3             -- s lendo os arquivos do time antes de decidir

function WBOT_GqLog(s)
	if WBOT_Log then pcall(WBOT_Log, "CAVE guild quest: " .. s) end
end

function WBOT_GqLigado(run)
	return run ~= nil and run.kill ~= nil and (WBOT_GqGuilda() or WBOT_GqRepu())
end

-- v2.229 (pedido do usuario): "Reputation quest too": a quest de reputacao da mesma cave (WBOT_KILL.rep: 459 na HH, 456 na
-- SC; Reputation Merchant, repetivel sem limite) e pega antes da cave e entregue na saida, a criterio do jogador
-- v2.230 (log do Char30 23/12): a caixa foi desmarcada com o bot rodando e o lider largou o time na Guild Demesne: vale o que
-- estava marcado no Start (caveRun.gqOp); a mudanca entra no proximo Start
function WBOT_GqGuilda()
	local r = WBOT.caveRun
	if r and r.gqOp then return r.gqOp[1] end
	return WBOT_GetCfg("WBotGqPega") == "1"
end
-- v2.264: a caixa vale so onde ha quest de reputacao para a cave (a Rattan Cave nao tem)
function WBOT_GqRepuCfg(k)
	return WBOT_GetCfg("WBotGqRepu") == "1" and not (k and WBOT_KILL[k] and WBOT_KILL[k].rep == nil)
end
function WBOT_GqRepu()
	local r = WBOT.caveRun
	if r and r.gqOp then return r.gqOp[2] end
	return WBOT_GqRepuCfg(WBOT.gqKill)
end

function WBOT_GqClique(self, chave)
	local sim = self:getChecked() == true
	WBOT_SetCfg(chave, sim and "1" or "0")
	local re = WBOT_GqRepuCfg(WBOT_GqModo(WBOT.cvSel))
	if (chave == "WBotGqRep" or chave == "WBotGqAjuda") and sim and not re then WBOT_SetCfg("WBotGqPega", "1") end
	if WBOT_GetCfg("WBotGqPega") ~= "1" and not re then WBOT_SetCfg("WBotGqRep", "0") end
	if chave ~= "WBotGqRep" and chave ~= "WBotGqAjuda" and WBOT.ligado and WBOT.caveRun and WBOT.caveRun.kill then
		uiClientMsg("WBOT: the new quest choice starts on the next Start.", true)
	end
	if chave == "WBotGqPega" and sim and WBOT_GetCfg("WBotCavePonto") == "1" then WBOT_SetCfg("WBotGqRep", "1") end   -- v2.229
	local k = WBOT_GqModo(WBOT.cvSel)
	if sim and k then WBOT_SetCfg("WBotCaveRun", k) end   -- as duas sao do modo Guild quest da cave aberta
	WBOT_CRDesenhar()
end

-- modo "Guild quest" da cave (chave de WBOT_KILL) ou nil
function WBOT_GqModo(cena)
	for k, v in pairs(WBOT_KILL) do if v.cena == cena and v.pega then return k end end   -- v2.281: so os de guilda
	return nil
end

function WBOT_GqDesenhar(cena)
	local modo = cena ~= nil and WBOT_GqModo(cena) or nil
	for _, p in ipairs({{"GqPega", "WBotGqPega"}, {"GqRepu", "WBotGqRepu"}, {"GqRep", "WBotGqRep"}, {"GqAjuda", "WBotGqAjuda"}}) do
		local cb, lb = WBOT_CRFilho("cb" .. p[1]), WBOT_CRFilho("lb" .. p[1])
		local tem = modo ~= nil and (p[1] ~= "GqRepu" or WBOT_KILL[modo].rep ~= nil)   -- v2.264
		if cb then
			cb:SetChecked(WBOT_GetCfg(p[2]) == "1")
			if tem then cb:Show() else cb:Hide() end
		end
		if lb then if tem then lb:Show() else lb:Hide() end end
		if lb and p[1] == "GqRep" and modo then      -- v2.267: contador do dia
			local okD, s = pcall(WBOT_DiaTexto, WBOT_CfgNome(), modo)
			lb:SetText("Repeat (today: " .. (okD and s or "?") .. ")")
		end
	end
end

-- ===== arquivo =====
function WBOT_GqArq(nome)
	return WBOT_CFG_DIR .. "wbot_gq_" .. string.gsub(tostring(nome), "[^%w_%-]", "_") .. WBOT_MundoSufixo() .. ".txt"
end

-- quests que o modo pega no Stone of Sword: as minhas (rodando) ou as do seguido (WBOT.gqKill)
-- rep: a de reputacao (nil = a da fase atual, WBOT.gqRepu)
function WBOT_GqK()
	return WBOT_KILL[(WBOT.caveRun and WBOT.caveRun.kill) or WBOT.gqKill or "2G"]
end

function WBOT_GqLista(rep)
	local K = WBOT_GqK()
	if rep == nil then rep = WBOT.gqRepu end
	if rep and WBOT.gqPasso then return K and K.passos and K.passos[WBOT.gqPasso] and WBOT_BvLista(K.passos[WBOT.gqPasso]) or {} end   -- v2.281
	if rep then return K and K.rep and {K.rep} or {} end
	return (K and K.pega) or {}
end

function WBOT_GqEhMinha(q)
	for _, v in ipairs(WBOT_GqLista()) do if v == q then return true end end
	return false
end

-- tenho alguma?, alguma pronta?, tenho todas?, quantas prontas, quantas aceitas
function WBOT_GqEu(rep)
	local n, np, total = 0, 0, 0
	for _, q in ipairs(WBOT_GqLista(rep)) do
		total = total + 1
		if WBOT_QEstaAceita(q) then
			n = n + 1
			if uiTaskCanFinishTask(q) == true then np = np + 1 end
		end
	end
	return n > 0, np > 0, n == total, np, n
end

-- v2.275 (usuario: "ha um membro sem guild Char21, mesmo assim o Char30 fica esperando"): quem nao tem guilda nao entra na Guild
-- Demesne: clicava no Janitor sem parar e o lider esperava 180 s por rodada. O Janitor clicado e nada de entrar
-- (WBOT_GQ_ENTRA_VEZES; 2 se o jogo diz que nao ha guilda) = "sem guilda": nao tenta mais por WBOT_GQ_SEMG_VALE s, avisa o
-- time (campo "tem" = 3 no wbot_gq_) e espera do lado de fora. Start ou entrar na Demesne = esquece.
WBOT_GQ_ENTRA_VEZES = 4
WBOT_GQ_SEMG_VALE = 1800
function WBOT_GqSemGuilda(agora)
	local S = WBOT_SEM_GUILDA
	if S == nil then return false end
	if S.nome ~= WBOT_CfgNome() or agora - S.t > WBOT_GQ_SEMG_VALE or agora < S.t or WBOT_Posicao() == WBOT_GQ_CENA then
		WBOT_SEM_GUILDA = nil
		return false
	end
	return true
end

-- nome da guilda segundo o jogo ("" = nenhuma, nil = nao sei)
function WBOT_GqGuildaNome()
	if uiGuild_GetGuildData == nil then return nil end
	local ok, n = pcall(uiGuild_GetGuildData)
	if not ok then return nil end
	return type(n) == "string" and n or ""
end

function WBOT_GqMarcaSemGuilda(agora)
	local n = WBOT_GqGuildaNome()
	WBOT_SEM_GUILDA = {nome = WBOT_CfgNome(), t = agora}
	WBOT_GqLog("the Janitor does not let me in (guild: " .. (n == nil and "unknown" or n == "" and "none" or n) .. "): not trying again for "
		.. math.floor(WBOT_GQ_SEMG_VALE / 60) .. " min")
	uiClientMsg("WBOT: this character cannot enter the Guild Demesne (no guild?). It helps in the cave and the team does not wait for it there.", true)
end

-- chamado no WBOT_FollowGravar (bot ligado ou nao): so quem roda o modo ou segue alguem grava
function WBOT_GqGravar(agora, me)
	if agora < (WBOT.gqGravaProx or 0) then return end
	local run = WBOT.caveRun
	local g = run and (WBOT_GqLigado(run) or WBOT_BvLigado(run)) and run.gq or nil
	local segue = WBOT.ligado and run == nil and WBOT_FollowLigado() and WBOT.follow and WBOT.follow.nome or nil
	if not WBOT.ligado then g = nil end                 -- v2.224: grava sempre (segue "-"): sem arquivo vivo = versao antiga
	WBOT.gqGravaProx = agora + 0.5
	WBOT.gqSeq = (WBOT.gqSeq or 0) + 1
	local tem, pronta, todas = WBOT_GqEu(false)
	local temR, prontaR, todasR = WBOT_GqEu(true)
	if WBOT.gqPasso then temR = todasR end              -- v2.281
	local ok, f = pcall(io.open, WBOT_GqArq(me), "w")
	if ok and f then
		f:write(string.format("%d %d %d %d %d %d %d %d%d %s %s\n", WBOT.gqSeq, g and g.fase or 0, g and g.id or 0, todas and 2 or (tem and 1 or (WBOT_GqSemGuilda(agora) and 3 or 0)),
			pronta and 1 or 0, WBOT.gqNaoId or 0, (g and WBOT_GetCfg("WBotGqRep") == "1") and 1 or 0, temR and 1 or 0, prontaR and 1 or 0, g and (run.kill .. (g.passo and ("/" .. g.passo) or "")) or "-", segue or "-"))
		f:close()
	end
end

function WBOT_GqLer(agora, nome)
	if nome == nil then return nil end
	local ls = WBOT_LerLinhas(WBOT_GqArq(nome), 1)
	if ls == nil then return nil end
	local _, _, seq, fase, id, tem, pronta, nao, rep, temR, prontaR, kill, segue = string.find(ls[1] or "", "^(%d+) (%d) (%d+) (%d) (%d) (%d+) (%d) (%d)(%d) (%S+) (.+)$")
	if seq == nil then return nil end
	WBOT.gqVisto = WBOT.gqVisto or {}
	local v = WBOT.gqVisto[nome]
	if v == nil then
		WBOT.gqVisto[nome] = {seq, -999}      -- a 1a leitura so registra (arquivo velho nao vale)
		return nil
	end
	if v[1] ~= seq then v[1], v[2] = seq, agora end
	if agora - v[2] > WBOT_GQ_VALE then return nil end
	local _, _, kb, passo = string.find(kill, "^(.-)/(%d+)$")      -- v2.281: modo com passos (Bamboo Valley)
	kill = kb or kill
	return {fase = tonumber(fase), id = tonumber(id), tem = tem == "1" or tem == "2", semGuilda = tem == "3", todas = tem == "2", kill = kill, pronta = pronta == "1", nao = tonumber(nao),
		rep = rep == "1", temR = temR == "1", prontaR = prontaR == "1", segue = segue, passo = tonumber(passo or "")}
end

-- v2.224 (log do Char30 22/12, "o lider nao esperou os demais pegarem a quest"): so o lider tinha recarregado o bot; os
-- outros, com a versao antiga, nao gravam o wbot_gq_ e ele achou que estava sozinho. Membro do time com o WBOT vivo e sem
-- esse arquivo: leio as quests dele no wbot_qtem_ (existe desde a v2.70) e aviso para recarregar.
function WBOT_GqVelho(agora, nome)
	if WBOT_FollowLerLuta(agora, nome) == nil then return nil end
	local Q = WBOT_QTemLer(nome)
	if Q == nil then return nil end
	local a = {nome = nome, velho = true, fase = 0, id = 0, nao = 0, tem = false, pronta = false, todas = true}
	for _, q in ipairs(WBOT_GqLista(false)) do
		if Q.tem[q] then
			a.tem = true
			if Q.pronta[q] then a.pronta = true end
		elseif WBOT_QEstaAceita(q) then a.todas = false end    -- eu peguei e ele ainda nao
	end
	if not a.tem then a.todas = false end
	for _, q in ipairs(WBOT_GqLista(true)) do a.temR, a.prontaR = Q.tem[q] and true, Q.pronta[q] and true end
	WBOT.gqAvisou = WBOT.gqAvisou or {}
	if not WBOT.gqAvisou[nome] then
		WBOT.gqAvisou[nome] = true
		WBOT_GqLog(nome .. " runs an older WBOT")
		uiClientMsg("WBOT: " .. nome .. " runs an older WBOT version: type -wbotr on that character.", true)
	end
	return a
end

-- v2.248 (log do Char30 24/12: Char18 e Char21 seguiam o Char20, que seguia o Char30; o pedido de reset da cave so valia para quem
-- segue o lider direto, os dois nao sairam do time e o Char30 ficou preso): vale quem segue em cadeia.
-- nome de quem roda a quest seguindo a corrente a partir de "nome" (quem eu sigo), com o arquivo dele; nil = ninguem
function WBOT_GqRaiz(agora, nome)
	local a = nil
	for _ = 1, 4 do
		a = WBOT_GqLer(agora, nome)
		if a == nil or a.fase ~= 0 or a.segue == "-" or a.segue == WBOT_CfgNome() then break end
		nome = a.segue
	end
	if a == nil or a.fase == 0 then return nil, nil end
	return nome, a
end

-- "a" (arquivo de um membro) segue "me", direto ou por outro
function WBOT_GqMeSegue(agora, a, me)
	for _ = 1, 4 do
		if a == nil or a.segue == "-" then return false end
		if a.segue == me then return true end
		a = WBOT_GqLer(agora, a.segue)
	end
	return false
end

-- quem me segue (nome, arquivo)
function WBOT_GqSeguidores(agora)
	local r = {}
	local me = WBOT_CfgNome()
	for i = 1, 4 do
		local ok, _, _, _, _, online, _, nome = pcall(uiTeamGetMemberInfo, i)
		if ok and nome ~= nil and tostring(nome) ~= "" and online and not WBOT_MembroFora(agora, nome) then
			nome = tostring(nome)
			local a = WBOT_GqLer(agora, nome)
			WBOT.gqSemArq = WBOT.gqSemArq or {}
			if a then WBOT.gqSemArq[nome] = nil
			else
				WBOT.gqSemArq[nome] = WBOT.gqSemArq[nome] or agora
				if agora - WBOT.gqSemArq[nome] >= WBOT_GQ_VER - 0.5 then
					local v = WBOT_GqVelho(agora, nome)
					if v then table.insert(r, v) end
				end
			end
			if a and WBOT_GqMeSegue(agora, a, me) then a.nome = tostring(nome); table.insert(r, a) end
		end
	end
	return r
end

-- quem me segue e ainda falta nesta fase (nomes)
function WBOT_GqFalta(agora, g)
	local t = {}
	for _, a in ipairs(WBOT_GqSeguidores(agora)) do
		local falta
		if g.fase == 1 then falta = not a.todas or a.pronta
		elseif g.fase == 5 and g.passo then falta = not a.temR      -- v2.281
		elseif g.fase == 5 then falta = not a.temR or a.prontaR
		elseif g.fase == 6 then falta = a.prontaR
		else falta = a.pronta end
		if falta and a.velho and agora - (g.desde or agora) > WBOT_GQ_ESPERA_VELHO then falta = false end
		if a.semGuilda and (g.fase == 1 or g.fase == 3) then falta = false end   -- v2.275
		if falta and a.nao ~= g.id then table.insert(t, a.nome) end
	end
	return t
end

-- o seguido repete a quest = a cave precisa do reset (vale sem a caixa "Reset cave", so enquanto ele esta nisso)
function WBOT_GqReset()
	local run = WBOT.caveRun
	if run then return WBOT_GqLigado(run) and run.gq ~= nil and run.gq.fase == 4 end
	if not (WBOT.ligado and WBOT_FollowLigado() and WBOT.follow and WBOT.follow.nome) then return false end
	local _, a = WBOT_GqRaiz(WBOT_Agora(), WBOT.follow.nome)
	return a ~= nil and a.fase == 4
end

-- ===== ir ate um NPC e falar =====
function WBOT_GqLocal(qual)
	if qual ~= "rep" then return WBOT_GQ_LOCAIS[qual] end
	local K = WBOT_GqK()
	if WBOT.gqPasso and K and K.passos and K.passos[WBOT.gqPasso] then return K.passos[WBOT.gqPasso].npc end   -- v2.281
	local d = K and K.rep and WBOT_QDADOR[K.rep]        -- {tipo, nome, cena, x, y}
	return d and {d[3], d[4], d[5], d[2], d[1]} or WBOT_GQ_LOCAIS.entra
end

function WBOT_GqNpc(agora, G, qual)
	local c = WBOT_Posicao()
	if c == nil then return 99999 end
	G.locais = G.locais or {}
	if G.locais[qual] == nil then
		local o = WBOT_GqLocal(qual)
		G.locais[qual] = {o[1], o[2], o[3], o[4], o[5]}
	end
	local loc = G.locais[qual]
	if c == loc[1] then WBOT_QNpcAjustar(loc) end      -- posicao real do NPC, se ele estiver a vista
	local d = c == loc[1] and WBOT_QDist(loc) or 99999
	if d <= WBOT_Q_PERTO_NPC then
		WBOT_IrFim()
		if G.dlg ~= qual then G.dlg, G.npcE, G.pertoDesde = qual, nil, agora end
		G.pertoDesde = G.pertoDesde or agora
		local dlg = uiGetglobal("layWorld.frmDialogerEx")
		if dlg and dlg:getVisible() then
			G.dlgDesde = G.dlgDesde or agora
			if agora - G.dlgDesde > 4 then          -- dialogo parado: fecha e fala de novo
				WBOT_QEsconde("layWorld.frmDialogerEx")
				G.dlgDesde = nil
			end
		else
			G.dlgDesde = nil
			G.npcE = G.npcE or {n = 0, prox = 0}
			WBOT_NpcAbrirDialogo(agora, G.npcE, "guild " .. qual, loc[1], loc[2], loc[3], loc[4], loc[5])
		end
		return d
	end
	G.dlg, G.npcE, G.pertoDesde, G.dlgDesde = nil, nil, nil, nil
	local id = WBOT_AlvoInfo()
	if id and id ~= 0 then pcall(WBOT_AlvoSet, 0) end
	if c == WBOT_GQ_CENA and WBOT_AstarIr(agora, "gq", c, loc[2], loc[3], true) ~= "sem" then return d end
	if qual == "rep" then                               -- v2.229: perto da cave: viagem comum (teleporte se compensar)
		if WBOT_FollowEhCave(c) then
			local kb = WBOT.gqPasso and WBOT_GqK()
			if kb and kb.passos and c == kb.cena then       -- v2.281: quem segue tambem sai pela Myth Stele
				G.bv = G.bv or {kill = WBOT.caveRun and WBOT.caveRun.kill or WBOT.gqKill}
				local _, bx, by = WBOT_Posicao()
				if WBOT_BvEstela(agora, G.bv, c, bx, by) then return d end
			end
			WBOT.followViagem = agora + 2
			if WBOT_QSairCave(agora, loc[1], loc[2], loc[3]) then return d end
		end
		-- v2.242: saindo da entrada da HH: contorna o boss do corredor (se nao for viajar de teleporte)
		if WBOT_QViagem(agora, loc) then return d end
		if WBOT_Chegada(agora, WBOT_GqK() and WBOT_GqK().cena, -1) then return d end
		WBOT_QIr(agora, loc)
		return d
	end
	-- Guild Token (da tecla ou direto da bolsa): deixa do lado do Janitor; vale tambem dentro da cave
	WBOT.gqToken = agora + 1
	WBOT.follow = WBOT.follow or {}
	WBOT.follow.montarAte = nil                         -- nao monta para andar 5 passos
	if WBOT_FollowEhCave(c) and (WBOT_FollowScItens(c)[1] == nil or agora < (WBOT.follow.voltaFalhou or 0)) then
		WBOT.followViagem = agora + 2                   -- sem token: sai pelo NPC da cave
		if WBOT_QSairCave(agora, loc[1], loc[2], loc[3]) then return d end
	end
	-- v2.265: saiu da cave e vai a pe ate a Transport Fay do comeco do atalho (Rattan Cave): volta pelas pontes
	local W = WBOT_GqK() and WBOT_CAVE_CHEGADA[WBOT_GqK().cena]
	local T = WBOT.follow.tele
	local e = T and WBOT_ESTACOES[T.de]
	if W and W.bx == nil and e and e[1] == W.mapa and math.abs(e[2] - W[1][1]) + math.abs(e[3] - W[1][2]) < 20
			and WBOT_Chegada(agora, WBOT_GqK().cena, -1) then
		return d
	end
	WBOT_QIr(agora, loc)
	return d
end

-- dialogos (WBOT_QEvento); true = era meu
function WBOT_GqEvento(event, arg)
	local G = WBOT.gqG
	if G == nil or G.dlg == nil or arg == nil or not (WBOT.ligado or WBOT.gJ) then return false end   -- v2.261: botoes da janela G
	local agora = WBOT_Agora()
	if agora - (G.visto or -99) > 3 then return false end
	if event == "event_interactive_with_npc" then
		local texto = arg[2]
		if type(texto) ~= "string" then return false end
		texto = string.gsub(texto, "&amp;", "&")
		if G.dlg == "entra" or G.dlg == "sai" then
			local cmd = G.dlg == "entra" and "guildterrenter" or "guildterrleave"
			local _, _, l = string.find(texto, 'hlink="String:(' .. cmd .. '[^"]*)"')
			WBOT_GqLog("Janitor: " .. (l and ("clicking " .. l) or "dialog without the link"))
			if l then G.clicar = {l, agora + 0.3} end
			return true
		end
		if G.quero == "ir" then WBOT_GjDialogo(texto); return true end      -- v2.261
		local lf, la
		for l in WBOT_Itera(texto, 'hlink="String:(task:Try[^"]*)"') do
			local _, _, cmd, id = string.find(l, "^task:Try(%a+)%?id=(%d+)")
			id = tonumber(id)
			if id and WBOT_GqEhMinha(id) then
				if cmd == "Finish" and lf == nil and uiTaskCanFinishTask(id) == true then lf = l
				elseif cmd == "Accept" and la == nil and not WBOT_QEstaAceita(id) then la = l end
			end
		end
		if G.quero == "entregar" and lf then
			WBOT_Fila(function() uiPost(lf) end, WBOT_ESPERA_DIALOGO)
			G.esconder = agora + 0.4                    -- com o dialogo aberto a janela de concluir nao vem (v2.104)
			G.pausa = agora + 4
		elseif G.quero == "pegar" and la then
			G.clicar = {la, agora + 0.3}                -- o tratador do clique (uiPost de TryAccept derrubava o oficial)
			G.pausa = agora + 4
		else
			G.semLink = (G.semLink or 0) + 1
			G.pausa, G.esconder = agora + 1.5, agora + 0.4
			WBOT_GqLog(string.format("%s does not offer to %s more (%d)", G.dlg == "rep" and WBOT_GqLocal("rep")[4] or "Stone of Sword", G.quero == "pegar" and "take" or "deliver", G.semLink))
		end
		return true
	elseif event == "event_show_task_dialog" and WBOT_GqEhMinha(tonumber(arg[2])) and (G.dlg == "pedra" or G.dlg == "rep") then
		if arg[1] == EV_TASK_DLG_TRYACCEPT then G.aceitarT = agora + 0.3
		elseif arg[1] == EV_TASK_DLG_TRYFINISH then G.concluirT, G.concluirQ = agora + 0.2, tonumber(arg[2]) end
		return true
	end
	return false
end

function WBOT_GqFechar()
	WBOT_QEsconde("layWorld.frmTaskEx")
	WBOT_QEsconde("layWorld.frmDialogerEx")
	WBOT.gqG = nil
end

-- cliques marcados pelos dialogos; true = esperando
function WBOT_GqCliques(agora, G)
	if G.clicar and agora >= G.clicar[2] then
		local l = G.clicar[1]
		G.clicar = nil
		WBOT_HellCliqueLink(l)
		if string.find(l, "guildterrenter", 1, true) then G.entraN, G.entraT = (G.entraN or 0) + 1, agora end
		G.esconder = agora + 0.4
		return true
	end
	if G.esconder and agora >= G.esconder then
		G.esconder = nil
		WBOT_QEsconde("layWorld.frmDialogerEx")
	end
	if G.aceitarT and agora >= G.aceitarT then
		G.aceitarT = nil
		local f = uiGetglobal("layWorld.frmTaskEx")
		local bt = f and f:getVisible() and SAPI.GetChild(f, "btAction")
		if bt then
			local x, y, w, h = uiGetWidgetRect(bt)
			if x and w then WBOT_ClicarUI(x + w / 2, y + h / 2) end
		end
		G.pausa = agora + 3
		return true
	end
	if G.concluirT and agora >= G.concluirT then
		G.concluirT = nil
		local q = G.concluirQ
		WBOT_Fila(function() uiTaskFinishTask(q) end, WBOT_ESPERA_ENTREGA)
		G.pausa = agora + 3
		return true
	end
	return G.clicar ~= nil or G.aceitarT ~= nil or G.concluirT ~= nil or agora < (G.pausa or 0)
end

-- pegar / entregar / sair da Guild Demesne: "ok", "nao" ou nil (cuidando)
function WBOT_GqPasso(agora, quero)
	local G = WBOT.gqG
	if G == nil or G.quero ~= quero or G.rep ~= WBOT.gqRepu or G.passo ~= WBOT.gqPasso or agora - (G.visto or agora) > 10 then
		if G then WBOT_GqFechar() end
		G = {quero = quero, rep = WBOT.gqRepu, passo = WBOT.gqPasso, ini = agora}
		WBOT.gqG = G
	end
	G.visto = agora
	local c = WBOT_Posicao()
	if c == nil then return nil end                     -- carregando
	local tem, pronta, todas, np, na = WBOT_GqEu()
	local fim
	if G.conta ~= np * 100 + na then                    -- entregou ou pegou uma: segue para a proxima
		if G.conta then
			G.pausa = agora + 0.8
			WBOT_QEsconde("layWorld.frmTaskEx")
			WBOT_QEsconde("layWorld.frmDialogerEx")
			if G.pertoDesde then G.pertoDesde = agora end
		end
		G.conta, G.semLink = np * 100 + na, 0
	end
	if c == WBOT_GQ_CENA then G.entraN = nil
	elseif (G.entraN or 0) >= (WBOT_GqGuildaNome() == "" and 2 or WBOT_GQ_ENTRA_VEZES) and agora - G.entraT > 4 then
		WBOT_GqMarcaSemGuilda(agora)
	end
	if not WBOT.gqRepu and quero ~= "sair" and WBOT_GqSemGuilda(agora) then fim = "nao"   -- v2.275
	elseif quero == "pegar" and todas then fim = "ok"
	elseif quero == "pegar" and tem and (G.semLink or 0) >= WBOT_GQ_SEM - 1 then fim = "ok"   -- as outras nao sao oferecidas
	elseif quero == "entregar" and not pronta then fim = "ok"
	elseif quero == "sair" and c ~= WBOT_GQ_CENA then fim = "ok"
	elseif (G.semLink or 0) >= WBOT_GQ_SEM then fim = "nao"
	elseif agora - G.ini > WBOT_GQ_MAX and G.dlg == nil and (G.voltas or 0) < 3 then
		G.voltas, G.ini = (G.voltas or 0) + 1, agora       -- v2.241: nao chegou ao NPC: ninguem recusou nada, continua tentando
		WBOT_GqLog("still on the way after " .. WBOT_GQ_MAX .. " s, trying again")
		WBOT_IrFim()
	elseif agora - G.ini > WBOT_GQ_MAX or (G.pertoDesde and agora - G.pertoDesde > WBOT_GQ_NPC_MAX) then
		fim = "nao"
		WBOT_GqLog("gave up (" .. quero .. ") at " .. tostring(G.dlg or "the way"))
	end
	if fim then
		if quero == "pegar" and not WBOT.gqRepu and (G.semLink or 0) >= WBOT_GQ_SEM - 1 then pcall(WBOT_DiaRecusou) end   -- v2.267
		WBOT_GqLog(quero .. ": " .. fim)
		WBOT_GqFechar()
		WBOT_IrFim()
		return fim
	end
	if WBOT_GqCliques(agora, G) then return nil end
	local qual = quero == "sair" and "sai" or (c == WBOT_GQ_CENA and "pedra" or "entra")
	if WBOT.gqRepu and quero ~= "sair" then qual = (c == WBOT_GQ_CENA) and "sai" or "rep" end
	local d = WBOT_GqNpc(agora, G, qual)
	WBOT_Estado(string.format((WBOT.gqPasso and "Bamboo Valley" or WBOT.gqRepu and "Reputation" or "Guild") .. " quest (%s): %s%s", quero == "pegar" and "take" or (quero == "entregar" and "deliver" or "leave"),
		WBOT_GqLocal(qual)[4], d >= 99999 and " (other map)" or string.format(" (%d)", math.floor(d))))
	return nil
end

-- ===== quem roda o modo (cave run) =====
function WBOT_GqFase(agora, g, f)
	g.fase, g.desde, g.eu = f, agora, nil
	WBOT.gqRepu = f >= 5                                -- v2.229
	if f == 1 or f == 3 or f >= 5 then g.id = math.max((g.id or 0) + 1, math.floor(agora * 10)) end
	WBOT_GqLog("phase " .. ({"take", "cave", "deliver", "reset", "take reputation", "deliver reputation"})[f])
end

-- saiu da cave (WBOT_CaveRun). fim = a rota terminou
function WBOT_GqSaiu(agora, run, fim)
	run.gq = run.gq or {feitas = 0}
	local g = run.gq
	g.saiuT = agora
	local _, pronta = WBOT_GqEu(false)
	local _, prontaR = WBOT_GqEu(true)
	for _, a in ipairs(WBOT_GqSeguidores(agora)) do pronta, prontaR = pronta or a.pronta, prontaR or a.prontaR end
	-- v2.280 (usuario: "entregar primeiro a da QG, depois voltar pro campo entregar a da reputation"): da cave vai direto a
	-- Guild Demesne (Token); o Reputation Merchant fica ao lado da Transport Fay por onde se volta para a cave
	if pronta and WBOT_GqGuilda() then
		WBOT_GqFase(agora, g, 3)
	elseif prontaR and WBOT_GqRepu() then
		WBOT_GqFase(agora, g, 6)
	elseif fim then
		WBOT_GqParar(g, "route done, quest not finished")
	else
		WBOT_GqFase(agora, g, 2)                        -- saiu sem terminar (morte, teleporte): entra de novo
	end
end

-- v2.280: acabou, mas ainda ha a de reputacao pronta (minha ou de quem me segue): entrega antes de parar
function WBOT_GqAcabar(agora, g, motivo, limite)
	if g.fimDepois == nil and g.fase ~= 6 and WBOT_GqRepu() then
		local _, p = WBOT_GqEu(true)
		for _, a in ipairs(WBOT_GqSeguidores(agora)) do p = p or a.prontaR end
		if p then
			g.fimDepois = {motivo, limite}
			WBOT_GqLog(motivo .. ": delivering the reputation quest before stopping")
			WBOT_GqFase(agora, g, 6)
			return
		end
	end
	WBOT_GqParar(g, motivo, limite)
end

function WBOT_GqParar(g, motivo, limite)
	if g.fimDepois then motivo, limite = g.fimDepois[1], g.fimDepois[2] end   -- v2.280
	local txt = string.format("Guild quest: %s (delivered %d%s)", motivo, g.feitas or 0,
		(g.feitasR or 0) > 0 and (", reputation " .. g.feitasR) or "")
	WBOT.gqRepu = nil
	uiClientMsg("WBOT: " .. txt, true)
	WBOT_GqLog(motivo)
	-- v2.266 (usuario: "depois de fazer as 3x, ele tem que desmarcar as opcoes de cave da cave concluida"): o Start seguinte
	-- nao faz a cave de novo. As caixas "Guild: take" / "repeat" ficam (valem para as outras caves)
	if limite then
		WBOT_SetCfg("WBotCaveRun", "")
		uiClientMsg("WBOT: this cave is done for today: its mode was unchecked (Caves tab).", true)
		pcall(WBOT_CRDesenhar)
	end
	if WBOT_HuntDepois(txt) then return end             -- v2.229
	WBOT_Desligar(txt)
end

-- fora da cave: true = cuidando; nil = segue para a cave
function WBOT_GqCaveRun(agora, run)
	if not WBOT_GqLigado(run) then return nil end
	local g = run.gq
	if g == nil then
		g = {feitas = 0, fase = 2, verAte = agora + WBOT_GQ_VER}
		run.gq = g
	end
	if g.verAte then                                    -- le os arquivos do time e decide por onde comecar
		local s = WBOT_GqSeguidores(agora)
		if agora < g.verAte then
			WBOT_Estado("Guild quest: checking the team")
			return true
		end
		g.verAte = nil
		local gu, re = WBOT_GqGuilda(), WBOT_GqRepu()
		local tem, pronta = WBOT_GqEu(false)
		local temR, prontaR = WBOT_GqEu(true)
		for _, a in ipairs(s) do
			tem, pronta, temR, prontaR = tem and (a.tem or a.semGuilda), pronta or a.pronta, temR and a.temR, prontaR or a.prontaR
		end
		local f = 2
		if gu and pronta then f = 3
		elseif gu and not tem then f = 1
		elseif re and prontaR then f = 6
		elseif re and not temR then f = 5 end
		WBOT_GqFase(agora, g, f)
	end
	if g.fase == 2 then
		if WBOT_Posicao() == WBOT_GQ_CENA then
			if WBOT_GqPasso(agora, "sair") == "nao" then WBOT_GqParar(g, "could not leave the Guild Demesne") end
			return true
		end
		return nil
	end
	if g.fase == 4 then
		if WBOT.reset ~= nil then return true end       -- (o WBOT_ResetEspera cuida do tick)
		WBOT_GqFase(agora, g, 2)
		return true
	end
	local entrega = g.fase == 3 or g.fase == 6
	if g.eu == nil then                                 -- a minha parte
		local tem, pronta, _, np = WBOT_GqEu()
		if entrega and not pronta then
			local k = g.fase == 3 and "feitas" or "feitasR"
			g[k] = (g[k] or 0) + (g.minha or 0)            -- estavam prontas e sairam da lista = entreguei
			g.eu, g.minha, g.desde = "ok", nil, agora
			WBOT_GqFechar()
		else
			if entrega then g.minha = math.max(g.minha or 0, np) end
			local r = WBOT_GqPasso(agora, entrega and "entregar" or "pegar")
			if r == nil then return true end
			if entrega and r == "ok" then return true end   -- conta no proximo tick
			g.eu, g.desde, g.minha = r, agora, nil
			if r == "nao" and g.fase == 3 then WBOT_GqAcabar(agora, g, "could not deliver it"); return true end
			-- v2.266 (usuario: "ficou fazendo RC sem parar, mesmo nao pegando quest nenhuma depois das 3x"; Char30 11:02 e Char11
			-- 12:42): quem roda bateu o limite = para, mesmo que alguem do time ainda consiga pegar
			-- v2.268 (usuario: "utilizo personagens mais fortes pra acompanhar o time, apesar de fazer 3x"; "coloque uma opcao
			-- pra concluir mesmo sem task, mas da o comando pros que seguirem"): caixa "Help team without quest" (WBotGqAjuda):
			-- faz a cave sem a quest e manda quem segue pegar e entregar, ate ninguem conseguir mais
			if r == "nao" and g.fase == 1 and WBOT_GetCfg("WBotGqAjuda") == "1" and not g.ajuda then
				g.ajuda = true
				WBOT_GqLog("I have no quest: helping the team until nobody can take it")
				uiClientMsg("WBOT: no guild quest for me today: helping the team until nobody can take it.", true)
			end
			if r == "nao" and g.fase == 1 and WBOT_GetCfg("WBotGqAjuda") ~= "1" and (run.voltas > 0 or not WBOT_GqRepu()) then
				uiClientMsg('WBOT: to run this cave for the others anyway, check "Help team without quest" (Caves tab).', true)
				if WBOT_GqSemGuilda(agora) then WBOT_GqAcabar(agora, g, "this character cannot enter the Guild Demesne (no guild?)") return true end
				WBOT_GqAcabar(agora, g, "the Stone of Sword does not offer it to me: daily limit (3) or guild contribution used up", true)
				return true
			end
		end
	end
	local falta = WBOT_GqFalta(agora, g)
	if falta[1] and agora - g.desde < WBOT_GQ_ESPERA then
		WBOT_IrFim()
		WBOT_Estado("Guild quest: waiting " .. table.concat(falta, ", ") .. (entrega and " to deliver it" or " to take it"))
		return true
	end
	if g.fase >= 5 and WBOT_BolsaNoRep(agora, g) then return true end   -- v2.251: vende no Reputation Merchant
	if falta[1] then WBOT_GqLog("gave up waiting " .. table.concat(falta, ", ")) end
	local tem, _ = WBOT_GqEu(false)
	local temR = WBOT_GqEu(true)
	local pronta, prontaR
	do local _, p = WBOT_GqEu(false); pronta = p end
	do local _, p = WBOT_GqEu(true); prontaR = p end
	for _, a in ipairs(WBOT_GqSeguidores(agora)) do
		tem, temR, pronta, prontaR = tem or a.tem, temR or a.temR, pronta or a.pronta, prontaR or a.prontaR
	end
	if g.fase == 6 and g.fimDepois then WBOT_GqParar(g) return true end   -- v2.280
	if g.fase == 6 and pronta and WBOT_GqGuilda() then
		WBOT_GqFase(agora, g, 3)
		return true
	end
	if entrega then
		if run.voltas > 0 and WBOT_GetCfg("WBotGqRep") ~= "1" then WBOT_GqAcabar(agora, g, "delivered") return true end
		WBOT_GqFase(agora, g, (WBOT_GqGuilda() and not (g.fase == 6 and (tem or g.pegou == run.voltas))) and 1 or 5)
		return true
	end
	if g.fase == 1 then g.pegou = run.voltas end      -- v2.280: ja passou na pedra nesta volta
	if g.fase == 1 and not tem and (run.voltas > 0 or not WBOT_GqRepu()) then
		WBOT_GqAcabar(agora, g, "the Stone of Sword does not offer it: daily limit (3) or guild contribution used up", true)
		return true
	end
	if g.fase == 1 and WBOT_GqRepu() then              -- (sem a de guilda na 1a volta: faz so a de reputacao)
		WBOT_GqFase(agora, g, prontaR and 6 or 5)
		return true
	end
	if g.fase == 5 and not temR and not tem then
		WBOT_GqParar(g, "the Reputation Merchant does not offer it")
		return true
	end
	if run.voltas > 0 then                              -- repetindo: cave nova
		local T = WBOT_ResetTime()
		if T.tem and T.lider then
			WBOT_GqParar(g, "to repeat with a team, run it on the team captain (the cave needs a reset)")
			return true
		end
		if T.tem or agora - (g.saiuT or agora) < WBOT_RESET_SOLO then
			WBOT_GqFase(agora, g, 4)
			WBOT_ResetComecar(agora, T)
			if not T.tem and WBOT.reset then WBOT.reset.ate = (g.saiuT or agora) + WBOT_RESET_SOLO end
			return true
		end
	end
	WBOT_GqFase(agora, g, 2)
	return true
end

-- ===== quem segue (WBOT_Follow): true = cuidando =====
function WBOT_GqSeguidor(agora, F, nome)
	local raiz, a = WBOT_GqRaiz(agora, nome)
	nome = raiz or nome
	if a == nil or a.fase == 4 then
		if WBOT.gqG then WBOT_GqFechar() end
		WBOT.gqPasso = nil
		return false
	end
	WBOT.gqKill = WBOT_KILL[a.kill] and a.kill or nil
	WBOT.gqRepu = a.fase >= 5
	WBOT.gqPasso = a.fase >= 5 and a.passo or nil
	if WBOT_FollowApanhando(agora) then return false end
	if a.fase == 2 and a.passo and WBOT.gqKill and WBOT_BvSegue(agora, WBOT_KILL[a.kill]) then return true end   -- v2.281
	local c = WBOT_Posicao()
	local tem, pronta, todas = WBOT_GqEu()
	local quero
	if a.fase == 2 then
		local _, pos = WBOT_FollowLerLuta(agora, nome)
		if c == WBOT_GQ_CENA and pos and pos[1] ~= WBOT_GQ_CENA then quero = "sair" end
	elseif WBOT.gqNaoId ~= a.id then
		if a.passo then                                 -- v2.281: cada passo so pega ou so entrega
			if a.fase == 6 then quero = pronta and "entregar" or nil elseif not todas then quero = "pegar" end
		elseif pronta then quero = "entregar" elseif (a.fase == 1 or a.fase == 5) and not todas then quero = "pegar" end
	end
	if quero ~= nil and quero ~= "sair" and not WBOT.gqRepu and WBOT_GqSemGuilda(agora) then   -- v2.275: nem tenta
		WBOT.gqNaoId, quero = a.id, nil
	end
	if quero == nil then
		if WBOT.gqG then WBOT_GqFechar() end
		local _, pos = WBOT_FollowLerLuta(agora, nome)
		if (a.fase == 1 or a.fase == 3) and c == WBOT_GQ_CENA and pos and pos[1] ~= WBOT_GQ_CENA then   -- cheguei antes dele: espero aqui
			WBOT_FollowSt("Guild quest: waiting for " .. nome .. " here")
			return true
		end
		return false
	end
	F.npcV, F.linkPend, F.tele = nil, nil, F.qDest and F.tele or nil
	local r = WBOT_GqPasso(agora, quero)
	if r == "nao" or (r == "ok" and quero == "pegar") then WBOT.gqNaoId = a.id end   -- tentei tudo nesta rodada
	return true
end
