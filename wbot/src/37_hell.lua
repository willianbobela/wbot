-- WBOT modulo 37_hell: aba Hell Print (v2.205).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- ===== v2.205 (pedido do usuario): farm de Hell Print na Tide Cave =====
-- Damage (este client, Start com "Go to the cave as Damage"): vai a Green Scarp (Teleport Stone 903 ou viagem normal,
-- e marca o Return Spot no Teleport Stele), entra na Tide Cave (cena 7) pelo Fairy Prentice (loop ate entrar), pede ao
-- WBOT.bat as contas marcadas ("+ Open", ate 4 por vez), convida cada app pronta e mata o que os Hell Prints invocam.
-- App (client aberto pelo Damage; papel "hell" em ui/wbot_papel_<ficha>.txt, gravado pelo WBOT.bat): pega a 2955 no
-- Gentleman mais perto (com teleportes), espera o convite do Damage na entrada, entra, usa todos os Hell Print 15507,
-- sai do time (so quando o Damage deixa: o time nunca fica vazio, 60 s sem time = a cave reseta) e fecha o client.
-- Coletar (botao "Start collecting"): abre as contas marcadas em grupos; cada uma (papel "coleta") pega e entrega a
-- 2955 e fecha. O grupo seguinte sai quando o anterior termina (ou 3 min por conta online).
-- Arquivos (pasta ui/, clients do mesmo PC):
--   wbot_hell.txt            Damage: "seq TAB dano TAB cena TAB x TAB y TAB luta" / "convite TAB conta" / "sair TAB a,b"
--   wbot_hellapp_<conta>.txt App:    "seq TAB estado TAB personagem TAB tem item (1/0)"
WBOT_HELL_CENA = 7               -- Tide Cave
WBOT_HELL_QUEST = 2955           -- Seek for Ghost (a entrega da o Hell Print)
WBOT_HELL_ITEM = 15507           -- Hell Print
WBOT_HELL_PEDRA = 903            -- Teleport Stone (10 s, recarga 1 h, nao gasta)
WBOT_HELL_PEDRA_RECARGA = 3600
WBOT_HELL_APPS = 4               -- apps no time de uma vez
WBOT_HELL_VELHO = 15             -- s sem mudar o arquivo do Damage = Damage parado
WBOT_HELL_USO = 3                -- s entre um Hell Print e outro (so com o Damage sem luta)
WBOT_HELL_FIM_CALMO = 8          -- s sem luta do Damage depois do ultimo item = app terminou
WBOT_HELL_CONVITE = 4            -- s entre convites a mesma app
WBOT_HELL_QUEST_MAX = 300        -- s tentando pegar/entregar a 2955
WBOT_HELL_ABERTA_MAX = 1200      -- s de uma conta aberta sem terminar = desiste dela (Damage)
WBOT_HELL_COL_CONTA = 180        -- s por conta online no Coletar
WBOT_HELL_COL_LOGIN = 600        -- s esperando a conta aparecer online no Coletar
WBOT_HELL_PAG = 10
WBOT_HELL_ESTADOS_FIM = {fim = true, semitem = true, coletado = true}

function WBOT_HellOficial() return WBOT_FORM_OBJ ~= nil end
function WBOT_HellDadores() return (WBOT_HellOficial() and WBOT_HELL_DADORES_O or WBOT_HELL_DADORES_N) or {} end
function WBOT_HellStele() return WBOT_HellOficial() and WBOT_HELL_STELE_O or WBOT_HELL_STELE_N end

function WBOT_HellLog(s)
	if WBOT_Log then pcall(WBOT_Log, "HELL " .. s) end
end

-- ----- arquivos -----
function WBOT_HellLer(nome)
	local r = {}
	if io == nil or io.open == nil or WBOT_CFG_DIR == nil then return r end
	local ok, f = pcall(io.open, WBOT_CFG_DIR .. nome, "r")
	if not ok or f == nil then return r end
	while true do
		local l = f:read("*l")
		if l == nil then break end
		l = string.gsub(l, "[\r\n]", "")
		if l ~= "" then table.insert(r, l) end
	end
	f:close()
	return r
end

function WBOT_HellGravar(nome, linhas)
	if io == nil or io.open == nil or WBOT_CFG_DIR == nil then return false end
	local ok, f = pcall(io.open, WBOT_CFG_DIR .. nome, "w")
	if not ok or f == nil then return false end
	for _, l in ipairs(linhas) do f:write(l .. "\n") end
	f:close()
	return true
end

function WBOT_HellCampos(l)
	local r = {}
	for c in string.gfind((l or "") .. "\t", "([^\t]*)\t") do table.insert(r, c) end
	return r
end

function WBOT_HellArqConta(conta)
	return "wbot_hellapp_" .. string.gsub(string.lower(tostring(conta)), "[^%w_%-]", "_") .. ".txt"
end

-- arquivo que muda: guarda quando o 1o campo (seq) mudou por ultimo; devolve linhas e ha quantos s mudou
WBOT_HELL_VISTO = {}
function WBOT_HellLerVivo(agora, nome)
	local l = WBOT_HellLer(nome)
	if l[1] == nil then return nil, 99999 end
	local seq = WBOT_HellCampos(l[1])[1]
	local v = WBOT_HELL_VISTO[nome]
	if v == nil then
		v = {seq, agora - 60}         -- 1a leitura: nao sabe ha quanto tempo; trata como velho ate mudar
		WBOT_HELL_VISTO[nome] = v
	elseif v[1] ~= seq then
		v[1], v[2] = seq, agora
	end
	return l, agora - v[2]
end

-- ----- configuracao (caixas da aba) -----
function WBOT_HellCfg(k) return WBOT_GetCfg(k) == "1" end

function WBOT_HellCaixa(self, chave)
	WBOT_SetCfg(chave, (self:getChecked() == true) and "1" or "0")
	WBOT_HellDesenhar()
end

function WBOT_HellPickN()
	local n = tonumber(WBOT_GetCfg("WBotHlPick") or "") or 1
	if n < 1 or n > 3 then n = 1 end
	return n
end

function WBOT_HellPick(n)
	WBOT_SetCfg("WBotHlPick", tostring(n))
	WBOT_HellDesenhar()
end

function WBOT_HellGrupoN()
	local n = tonumber(WBOT_GetCfg("WBotHlGrupo") or "") or 1
	if n < 1 or n > 6 then n = 1 end
	return n
end

function WBOT_HellGrupo(n)
	WBOT_SetCfg("WBotHlGrupo", tostring(n))
	if n == 6 then
		uiClientMsg("WBOT: logging in ALL accounts at once is risky (login queue, connection drops, server kicks).", true)
	end
	WBOT_HellDesenhar()
end

-- contas da lista Accounts (as mesmas da tela de login): {nome, temSenha, online}
function WBOT_HellContas()
	local fora, senha, on = {}, {}, {}
	for _, n in ipairs(WBOT_HellLer("wbot_contas_ocultas.txt")) do fora[string.lower(n)] = true end
	for _, n in ipairs(WBOT_HellLer("wbot_contas_senha.txt")) do senha[string.lower(n)] = true end
	for _, n in ipairs(WBOT_HellLer("wbot_contas_on.txt")) do on[string.lower(n)] = true end
	local todas = WBOT_HellLer("wbot_contas.txt")
	for _, n in ipairs(WBOT_HellLer("wbot_contas_extra.txt")) do table.insert(todas, n) end
	local r, visto = {}, {}
	for _, n in ipairs(todas) do
		local k = string.lower(n)
		if not fora[k] and not visto[k] then
			visto[k] = true
			table.insert(r, {n, senha[k] == true, on[k] == true})
		end
	end
	table.sort(r, function(a, b) return string.lower(a[1]) < string.lower(b[1]) end)
	return r
end

function WBOT_HellOn()
	local on = {}
	for _, n in ipairs(WBOT_HellLer("wbot_contas_on.txt")) do on[string.lower(n)] = true end
	return on
end

-- contas marcadas, na ordem da lista
function WBOT_HellMarcadas()
	local m, r = {}, {}
	for c in string.gfind((WBOT_GetCfg("WBotHlContas") or "") .. ",", "([^,]*),") do
		if c ~= "" then m[string.lower(c)] = true end
	end
	for _, c in ipairs(WBOT_HellContas()) do
		if m[string.lower(c[1])] then table.insert(r, c[1]) end
	end
	return r
end

function WBOT_HellMarcar(conta, sim)
	local lst, achou = {}, false
	for c in string.gfind((WBOT_GetCfg("WBotHlContas") or "") .. ",", "([^,]*),") do
		if c ~= "" then
			if string.lower(c) == string.lower(conta) then
				achou = true
				if sim then table.insert(lst, c) end
			else
				table.insert(lst, c)
			end
		end
	end
	if sim and not achou then table.insert(lst, conta) end
	WBOT_SetCfg("WBotHlContas", table.concat(lst, ","))
end

function WBOT_HellConta(self, k)
	local c = WBOT.hellLinhas and WBOT.hellLinhas[k]
	if c then WBOT_HellMarcar(c, self:getChecked() == true) end
	WBOT_HellDesenhar()
end

function WBOT_HellTodas(sim)
	for _, c in ipairs(WBOT_HellContas()) do WBOT_HellMarcar(c[1], sim) end
	WBOT_HellDesenhar()
end

function WBOT_HellPg(d)
	WBOT.hellPag = math.max(1, (WBOT.hellPag or 1) + d)
	WBOT_HellDesenhar()
end

-- estado de uma app (arquivo dela): estado, personagem, temItem, idade
function WBOT_HellApp(agora, conta)
	local l, idade = WBOT_HellLerVivo(agora, WBOT_HellArqConta(conta))
	if l == nil then return nil end
	local c = WBOT_HellCampos(l[1])
	return {estado = c[2] or "", pers = c[3] or "", item = c[4] == "1", idade = idade}
end

-- ----- desenho da aba -----
function WBOT_HellTexto(nome, txt)
	local w = WBOT_Filho(nome)
	if w then w:SetText(txt or "") end
end

function WBOT_HellDesenhar(forcar)
	local f = WBOT_Filho("wbHell")
	if f == nil then return end
	local agora = WBOT_Agora()
	local function chk(nome, v)
		local c = WBOT_Filho(nome)
		if c then c:SetChecked(v == true) end
	end
	chk("cbHlDano", WBOT_HellCfg("WBotHlDano"))
	chk("cbHlStele", WBOT_HellCfg("WBotHlStele"))
	chk("cbHlColeta", WBOT_HellCfg("WBotHlColeta"))
	local pk = WBOT_HellPickN()
	for i = 1, 3 do chk("cbHlPk" .. i, i == pk) end
	local g = WBOT_HellGrupoN()
	for i = 1, 6 do chk("cbHlG" .. i, i == g) end
	for i = 1, 3 do
		local r = WBOT_Filho("lbHlRisco" .. i)
		if r then if g == 6 then r:Show() else r:Hide() end end
	end
	local contas = WBOT_HellContas()
	local marc = {}
	for _, c in ipairs(WBOT_HellMarcadas()) do marc[string.lower(c)] = true end
	local pags = math.max(1, math.ceil(table.getn(contas) / WBOT_HELL_PAG))
	WBOT.hellPag = math.min(math.max(1, WBOT.hellPag or 1), pags)
	local ini = (WBOT.hellPag - 1) * WBOT_HELL_PAG
	WBOT.hellLinhas = {}
	for i = 1, WBOT_HELL_PAG do
		local c = contas[ini + i]
		local cbw, lbw, lbb = WBOT_Filho("cbHlA" .. i), WBOT_Filho("lbHlA" .. i), WBOT_Filho("lbHlA" .. i .. "b")
		if c then
			WBOT.hellLinhas[i] = c[1]
			if cbw then cbw:Show(); cbw:SetChecked(marc[string.lower(c[1])] == true) end
			if lbw then lbw:Show(); lbw:SetText(c[1] .. (c[2] and "" or "  (no password)")) end
			local ap = WBOT_HellApp(agora, c[1])
			local st = c[3] and "online" or "offline"
			if ap and ap.estado ~= "" then st = st .. " - " .. ap.estado .. (ap.pers ~= "" and (" (" .. ap.pers .. ")") or "") end
			if lbb then lbb:Show(); lbb:SetText(st) end
		else
			if cbw then cbw:Hide() end
			if lbw then lbw:Hide() end
			if lbb then lbb:Hide() end
		end
	end
	WBOT_HellTexto("lbHlPag", WBOT.hellPag .. "/" .. pags)
	local st = WBOT.hellSt or {}
	for i = 1, 8 do WBOT_HellTexto("lbHlSt" .. i, st[i] or (i == 1 and "Idle" or "")) end
	local co = WBOT.hellColSt or {}
	for i = 1, 5 do WBOT_HellTexto("lbHlCo" .. i, co[i] or (i == 1 and (WBOT.hellCol and "Collecting" or "Idle") or "")) end
	WBOT_HellTexto("btHlColeta", WBOT.hellCol and "Stop collecting" or "Start collecting")
end

function WBOT_HellStatus(linhas)
	WBOT.hellSt = linhas
	if linhas[1] then WBOT_Estado(linhas[1]) end
end

-- ----- papel deste client (pelo WBOT.bat) -----
function WBOT_HellFicha()
	return WCONTA and WCONTA.ficha
end

function WBOT_HellPapelLer(agora)
	if agora < (WBOT.hellPapelProx or 0) then return WBOT.hellPapel end
	WBOT.hellPapelProx = agora + 3
	local fi = WBOT_HellFicha()
	if fi == nil then WBOT.hellPapel = nil; return nil end
	local l = WBOT_HellLer("wbot_papel_" .. fi .. ".txt")
	local c = WBOT_HellCampos(l[1])
	if (c[1] == "hell" or c[1] == "coleta") and c[2] and c[2] ~= "" then
		if WBOT.hellPapel == nil or WBOT.hellPapel.papel ~= c[1] then WBOT_HellLog("role " .. c[1] .. " for account " .. c[2]) end
		WBOT.hellPapel = {papel = c[1], conta = c[2]}
	else
		WBOT.hellPapel = nil
	end
	return WBOT.hellPapel
end

-- no OnUpdate: app aberta pelo Damage liga o bot sozinha (e o Coletar anda mesmo com o bot parado)
function WBOT_HellOnUpdate(agora)
	local P = WBOT_HellPapelLer(agora)
	if P and not WBOT.ligado and not WBOT.hellFechou and agora >= (WBOT.hellLigarProx or 0) then
		WBOT.hellLigarProx = agora + 10
		WBOT_HellLog("app (" .. P.papel .. "): starting the bot")
		pcall(WBOT_LigarDesligar)
	end
	if WBOT.hellCol then
		local ok, e = pcall(WBOT_HellColetaTick, agora)
		if not ok then WBOT_HellLog("collect error: " .. tostring(e)) end
	end
	if agora >= (WBOT.hellDesProx or 0) then
		WBOT.hellDesProx = agora + 2
		local p = WBOT_Filho("wbHell")
		if p and p:getVisible() then pcall(WBOT_HellDesenhar) end
	end
end

-- o modulo cuida deste tick?
function WBOT_HellAtivo()
	if WBOT.modoQuest or WBOT.caveRun then return false end
	if WBOT.hellPapel then return true end
	return WBOT_HellCfg("WBotHlDano")
end

-- tick: true = cuidando (o tick para); false = caca ali (WBOT.ini ja posto)
function WBOT_HellTick(agora)
	WBOT.hell = WBOT.hell or {}
	if WBOT.hellPapel then return WBOT_HellAppTick(agora, WBOT.hell, WBOT.hellPapel) end
	return WBOT_HellDanoTick(agora, WBOT.hell)
end

-- ----- pecas comuns -----
function WBOT_HellTimeAgora()
	local T = WBOT_ResetTime()
	T.n = table.getn(T.nomes) + (T.tem and 1 or 0)
	return T
end

function WBOT_HellParar(agora, F)
	local c, x, y = WBOT_Posicao()
	if c == nil then return false end
	local p = F.paradoEm
	if p == nil or p[1] ~= c or math.abs(p[2] - x) > 0.3 or math.abs(p[3] - y) > 0.3 then
		F.paradoEm, F.paradoDesde = {c, x, y}, agora
		WBOT_IrFim()
		pcall(WBOT_Andar, "hell:parar", c, x, y)
		return false
	end
	return agora - F.paradoDesde >= 1
end

-- usa a Teleport Stone (10 s parado, sem montaria, sem luta). true = ainda usando
function WBOT_HellPedra(agora, F, oid)
	local P = F.pedra
	if P == nil then
		P = {t = agora, vezes = 0}
		F.pedra = P
		WBOT_HellLog("Teleport Stone: going to use it")
	end
	local c, x, y = WBOT_Posicao()
	if P.usou then
		if c ~= P.pos[1] or math.abs(x - P.pos[2]) + math.abs(y - P.pos[3]) > 50 then
			WBOT_HellLog(string.format("Teleport Stone: teleported to %d %d,%d", c, x, y))
			F.pedra = nil
			return false
		end
		if math.abs(x - P.pos[2]) + math.abs(y - P.pos[3]) > 0.6 and agora - P.usou < 10 then
			WBOT_HellLog("Teleport Stone: moved while using it, trying again")
			P.usou = nil
		elseif agora - P.usou > 15 then
			WBOT_HellLog("Teleport Stone: did not teleport (cooldown or return spot elsewhere)")
			F.pedra = nil
			F.pedraRuimAte = agora + WBOT_HELL_PEDRA_RECARGA
			return false
		end
		WBOT_HellStatus({"Using Teleport Stone...", "(10 s, do not move)"})
		return true
	end
	if agora < (WBOT.hpCaiuAte or 0) or uiUserIsDead() == true then
		F.pedra = nil
		return false
	end
	if WBOT_Montado() then
		if not WBOT_Desmontar(agora) and agora - P.t > 12 then
			WBOT_HellLog("Teleport Stone: could not dismount (set the Mount key)")
			F.pedra, F.pedraRuimAte = nil, agora + 600
			return false
		end
		WBOT_HellStatus({"Teleport Stone: dismounting"})
		return true
	end
	if not WBOT_HellParar(agora, F) then
		WBOT_HellStatus({"Teleport Stone: stopping"})
		return true
	end
	P.vezes = P.vezes + 1
	if P.vezes > 2 then
		F.pedra, F.pedraRuimAte = nil, agora + 600
		return false
	end
	P.usou, P.pos = agora, {c, x, y}
	WBOT_SetCfg("WBotHlPedraT", tostring(os.time()))
	pcall(function() Local_Item_UseItemDispatcher:Use(oid) end)
	WBOT_HellLog("Teleport Stone: used (try " .. P.vezes .. ")")
	return true
end

-- vai ate o NPC e abre o dialogo (o evento do dialogo e tratado no WBOT_HellEvento); true = cuidando
function WBOT_HellIrNpc(agora, F, loc, rotulo)
	local d = 99999
	local c = WBOT_Posicao()
	if c == loc[1] then d = WBOT_QDist(loc) end
	if d > WBOT_Q_PERTO_NPC then
		F.npcE = nil
		local id = uiUserGetTargetInfo()
		if id and id ~= 0 then pcall(uiUserSetTarget, 0) end
		WBOT_QIr(agora, loc)
		return d
	end
	WBOT_IrFim()
	local dlg = uiGetglobal("layWorld.frmDialogerEx")
	if not (dlg and dlg:getVisible()) then
		F.npcE = F.npcE or {n = 0, prox = 0}
		WBOT_NpcAbrirDialogo(agora, F.npcE, rotulo, loc[1], loc[2], loc[3], loc[4], loc[5])
	end
	return d
end

function WBOT_HellCliqueLink(link)
	local dlg = uiGetglobal("layWorld.frmDialogerEx")
	local ed = dlg and SAPI.GetChild(dlg, "edtdialogerTest")
	if ed and layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink then
		pcall(layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink, ed, 0, link)
		return true
	end
	return false
end

-- ----- eventos (chamado no comeco do WBOT_QEvento) -----
function WBOT_HellEvento(event, arg)
	local F = WBOT.hell
	if F == nil or F.dlg == nil or arg == nil or not WBOT.ligado then return false end
	local agora = WBOT_Agora()
	if event == "event_interactive_with_npc" then
		local texto = arg[2]
		if type(texto) ~= "string" then return false end
		texto = string.gsub(texto, "&amp;", "&")
		if F.dlg == "sethome" then
			local _, _, l = string.find(texto, 'hlink="String:(sethome:[^"]*)"')
			if l then
				WBOT_HellCliqueLink(l)
				F.homeClicou = agora
				WBOT_HellLog("Teleport Stele: clicked " .. l)
			else
				F.homeSemLink = (F.homeSemLink or 0) + 1
				WBOT_HellLog("Teleport Stele: dialog without the sethome link")
			end
			return true
		elseif F.dlg == "quest" then
			local q = WBOT_HELL_QUEST
			local _, _, lf = string.find(texto, 'hlink="String:(task:TryFinish%?id=' .. q .. '[^%d][^"]*)"')
			if lf == nil then _, _, lf = string.find(texto, 'hlink="String:(task:TryFinish%?id=' .. q .. ')"') end
			local _, _, la = string.find(texto, 'hlink="String:(task:TryAccept%?id=' .. q .. '[^%d][^"]*)"')
			if la == nil then _, _, la = string.find(texto, 'hlink="String:(task:TryAccept%?id=' .. q .. ')"') end
			if lf then
				WBOT_Fila(function() uiPost(lf) end, WBOT_ESPERA_DIALOGO)
				F.qPasso = "entregando"
				WBOT_HellLog("quest " .. q .. ": deliver link")
			elseif la then
				WBOT_HellCliqueLink(la)   -- o tratador do clique no link (uiPost de TryAccept derrubava o oficial)
				F.qPasso = "aceitando"
				WBOT_HellLog("quest " .. q .. ": accept link")
			else
				F.qSemLink = (F.qSemLink or 0) + 1
				WBOT_HellLog("quest " .. q .. ": dialog without the quest (" .. F.qSemLink .. ")")
			end
			F.npcE = nil
			return true
		end
	elseif event == "event_show_task_dialog" and tonumber(arg[2]) == WBOT_HELL_QUEST and F.dlg == "quest" then
		if arg[1] == EV_TASK_DLG_TRYACCEPT then
			F.aceitarT = agora + 0.3
		elseif arg[1] == EV_TASK_DLG_TRYFINISH then
			F.concluirT = agora + 0.2
		end
		return true
	end
	return false
end

-- pega e entrega a 2955 no Gentleman de menor custo (andar / estacoes / item de Stone City). "ok" = tem o Hell Print,
-- "nao" = nao deu (ja feita hoje?), nil = cuidando
function WBOT_HellQuest(agora, F)
	if WBOT_AcharItem(WBOT_HELL_ITEM) and not F.qComecou then return "ok" end
	F.qComecou = F.qComecou or agora
	if agora - F.qComecou > WBOT_HELL_QUEST_MAX or (F.qSemLink or 0) >= 4 then
		F.dlg = nil
		return WBOT_AcharItem(WBOT_HELL_ITEM) and "ok" or "nao"
	end
	if F.aceitarT and agora >= F.aceitarT then
		F.aceitarT = nil
		local f = uiGetglobal("layWorld.frmTaskEx")
		local bt = f and f:getVisible() and SAPI.GetChild(f, "btAction")
		if bt then
			local x, y, w, h = uiGetWidgetRect(bt)
			if x and w then WBOT_ClicarUI(x + w / 2, y + h / 2) end
		end
		F.depoisAceitar = agora + 1.5
		return nil
	end
	if F.concluirT and agora >= F.concluirT then
		F.concluirT = nil
		local q = WBOT_HELL_QUEST
		WBOT_Fila(function() uiTaskFinishTask(q) end, WBOT_ESPERA_ENTREGA)
		F.concluiu = agora
		return nil
	end
	if F.concluiu and agora - F.concluiu < 4 then return nil end
	if F.concluiu and WBOT_AcharItem(WBOT_HELL_ITEM) then
		WBOT_QEsconde("layWorld.frmTaskEx")
		WBOT_QEsconde("layWorld.frmDialogerEx")
		F.dlg, F.qComecou, F.concluiu = nil, nil, nil
		WBOT_HellLog("quest " .. WBOT_HELL_QUEST .. " done: got the Hell Print")
		return "ok"
	end
	if F.depoisAceitar and agora < F.depoisAceitar then return nil end
	if F.depoisAceitar and WBOT_QEstaAceita(WBOT_HELL_QUEST) then
		F.depoisAceitar = nil              -- aceita: fala de novo para entregar
		WBOT_QEsconde("layWorld.frmTaskEx")
		WBOT_QEsconde("layWorld.frmDialogerEx")
		F.npcE = nil
	end
	-- Gentleman de menor custo
	if F.dador == nil or agora >= (F.dadorProx or 0) then
		F.dadorProx = agora + 30
		local c, x, y = WBOT_Posicao()
		local melhor, mc = nil, nil
		for _, d in ipairs(WBOT_HellDadores()) do
			local okc, custo = pcall(WBOT_PotCusto, c, x, y, d[3], d[4], d[5], agora)
			if not okc then custo = (c == d[3]) and math.sqrt((x - d[4]) * (x - d[4]) + (y - d[5]) * (y - d[5])) or 99999 end
			if custo < 99999 and (mc == nil or custo < mc) then melhor, mc = d, custo end
		end
		if melhor and (F.dador == nil or melhor[4] ~= F.dador[2] or melhor[5] ~= F.dador[3]) then
			F.dador = {melhor[3], melhor[4], melhor[5], melhor[2], melhor[1]}
			WBOT_HellLog(string.format("quest giver: %s at %d %d,%d (cost %d)", melhor[2], melhor[3], melhor[4], melhor[5], math.floor(mc)))
		end
	end
	if F.dador == nil then
		WBOT_HellStatus({"No known way to a Gentleman (quest " .. WBOT_HELL_QUEST .. ")"})
		return nil
	end
	F.dlg = "quest"
	local d = WBOT_HellIrNpc(agora, F, F.dador, "hell quest")
	WBOT_HellStatus({string.format("Hell Print quest: %s (%s)", F.dador[4], d >= 99999 and "other map" or tostring(math.floor(d)))})
	return nil
end

-- ===== Damage =====
function WBOT_HellDanoTick(agora, F)
	local c, x, y = WBOT_Posicao()
	if c == nil then return true end
	local ent = WBOT_CAVES and WBOT_CAVES[WBOT_HELL_CENA] and WBOT_CAVES[WBOT_HELL_CENA][1]
	if c == WBOT_HELL_CENA then
		if not F.dentro then
			F.dentro, F.ini = true, {c, x, y}
			F.run = nil
			WBOT_IrFim()
			WBOT_HellLog(string.format("Damage inside the Tide Cave at %d,%d", x, y))
		end
		return WBOT_HellDanoDentro(agora, F)
	end
	if F.dentro then
		F.dentro = false
		WBOT_HellLog("Damage left the cave")
	end
	if ent == nil then
		WBOT_Desligar("Hell Print: Tide Cave entrance unknown")
		return true
	end
	if agora < (WBOT.hpCaiuAte or 0) then   -- apanhando no caminho: luta ali
		F.pedra = nil
		WBOT_IrFim()
		WBOT.ini = {c, x, y}
		return false
	end
	local loc = {ent[4], ent[5], ent[6], ent[3], ent[2]}
	local st = WBOT_HellStele()
	-- 1) Teleport Stone (marcada, na bolsa, fora da recarga, Return Spot marcado aqui) quando estou longe de Green Scarp
	if WBOT_HellCfg("WBotHlStele") and st then
		local longe = (c ~= st[3]) or math.sqrt((x - st[4]) * (x - st[4]) + (y - st[5]) * (y - st[5])) > 300
		local _, oid = WBOT_AcharItem(WBOT_HELL_PEDRA)
		local recarga = os.time() - (tonumber(WBOT_GetCfg("WBotHlPedraT") or "") or 0) < WBOT_HELL_PEDRA_RECARGA
		if F.pedra or (longe and oid and not recarga and WBOT_GetCfg("WBotHlHome") == "1" and agora >= (F.pedraRuimAte or 0)) then
			if oid and WBOT_HellPedra(agora, F, oid) then return true end
		end
		-- 2) Return Spot ainda nao marcado neste personagem: vai ao Teleport Stele e clica "Set Return Spot"
		if WBOT_GetCfg("WBotHlHome") ~= "1" and agora >= (F.homeRuimAte or 0) then
			if F.homeClicou and agora - F.homeClicou > 1.5 then
				WBOT_SetCfg("WBotHlHome", "1")
				WBOT_QEsconde("layWorld.frmDialogerEx")
				F.dlg, F.homeClicou = nil, nil
				uiClientMsg("WBOT: return spot set at the Teleport Stele of Green Scarp", true)
			else
				F.dlg = "sethome"
				F.homeDesde = F.homeDesde or agora
				if agora - F.homeDesde > 180 or (F.homeSemLink or 0) >= 4 then
					WBOT_HellLog("Teleport Stele: could not set the return spot")
					F.homeRuimAte, F.dlg, F.homeDesde = agora + 1800, nil, nil
				else
					local d = WBOT_HellIrNpc(agora, F, {st[3], st[4], st[5], st[2], st[1]}, "hell stele")
					WBOT_HellStatus({string.format("Going to the Teleport Stele (%s)", d >= 99999 and "other map" or tostring(math.floor(d))),
						"to set the return spot"})
					return true
				end
			end
		end
	end
	-- 3) entrada da Tide Cave (loop ate entrar)
	F.dlg = nil
	local d = 99999
	if c == loc[1] then d = WBOT_QDist(loc) end
	if d > WBOT_Q_PERTO_NPC then
		WBOT_QIr(agora, loc)
		WBOT_HellStatus({string.format("Going to the Tide Cave (%s)", d >= 99999 and "other map" or tostring(math.floor(d)))})
	else
		WBOT_IrFim()
		F.run = F.run or {nome = "Tide Cave"}
		WBOT_CaveRunEntrar(agora, F.run, WBOT_HELL_CENA, loc)
		WBOT.hellSt = {"Entering the Tide Cave", "(keeps trying until it gets in)"}
	end
	return true
end

-- dentro da cave: chama as apps, convida, mata o que nasce, libera quem terminou
function WBOT_HellDanoDentro(agora, F)
	local c, x, y = WBOT_Posicao()
	WBOT.ini = F.ini
	local id, _, _, _, _, _, _, _, hp = uiUserGetTargetInfo()
	local vivo = id ~= nil and id ~= 0 and hp ~= nil and hp > 0
	if vivo or agora < (WBOT.hpCaiuAte or 0) then F.lutaT = agora end
	local luta = agora - (F.lutaT or -99) < 3
	if agora < (F.proxApps or 0) then return false end
	F.proxApps = agora + 1
	local T = WBOT_HellTimeAgora()
	if T.lider ~= nil then
		WBOT_HellStatus({"Hell Print: I am not the team leader", "(leader: " .. T.lider .. ")"})
		return false
	end
	F.abertas = F.abertas or {}
	F.feitas = F.feitas or {}
	F.conv = F.conv or {}
	local marc = WBOT_HellMarcadas()
	local on = WBOT_HellOn()
	F.fimVisto = F.fimVisto or {}
	local apps = {}
	local ativas, pend = 0, 0
	local antes = 0                    -- apps que ainda nao terminaram (fora as "done")
	for _, conta in ipairs(marc) do
		local k = string.lower(conta)
		local ap = WBOT_HellApp(agora, conta)
		apps[k] = ap
		-- terminou = disse que acabou e o client ja fechou (ou 15 s depois de dizer): so entao abre a proxima
		if ap and WBOT_HELL_ESTADOS_FIM[ap.estado] then
			F.fimVisto[k] = F.fimVisto[k] or agora
			if not on[k] or agora - F.fimVisto[k] > 15 then F.feitas[k] = F.feitas[k] or agora end
		end
		if F.abertas[k] and not F.feitas[k] and agora - F.abertas[k] > WBOT_HELL_ABERTA_MAX
				and (ap == nil or ap.idade > 300) then
			F.feitas[k] = agora
			WBOT_HellLog("account " .. conta .. ": no news for too long, skipping it")
		end
		if F.feitas[k] then
		elseif F.abertas[k] then
			ativas = ativas + 1
			if not (ap and ap.estado == "done") then antes = antes + 1 end
		else
			pend = pend + 1
		end
	end
	-- abre as proximas (ate WBOT_HELL_APPS ao mesmo tempo)
	if ativas < WBOT_HELL_APPS and pend > 0 and agora >= (F.proxAbrir or 0) then
		local lst = {}
		for _, conta in ipairs(marc) do
			local k = string.lower(conta)
			if not F.abertas[k] and not F.feitas[k] and ativas + table.getn(lst) < WBOT_HELL_APPS then
				table.insert(lst, conta)
				F.abertas[k] = agora
			end
		end
		if table.getn(lst) > 0 then
			F.proxAbrir = agora + 5
			F.abrirSeq = (F.abrirSeq or math.floor(agora)) + 1
			local linha = F.abrirSeq .. ""
			if WLOGIN_MUNDO_ATUAL then linha = linha .. "\t@" .. WLOGIN_MUNDO_ATUAL end
			linha = linha .. "\t#hell\t" .. table.concat(lst, "\t")
			WBOT_HellGravar("wbot_abrir.txt", {linha})
			WBOT_HellLog("opening apps: " .. table.concat(lst, ", "))
			ativas = ativas + table.getn(lst)
			antes = antes + table.getn(lst)
		end
	end
	-- convida a primeira app pronta que nao esta no time
	local convite = ""
	if T.n < 5 then
		for _, conta in ipairs(marc) do
			local k = string.lower(conta)
			local ap = apps[k]
			if F.abertas[k] and not F.feitas[k] and ap and ap.estado == "pronto" and ap.pers ~= ""
					and ap.idade < WBOT_HELL_VELHO and not WBOT_ResetTem(T, ap.pers) then
				convite = conta
				if agora >= (F.conv[k] or 0) then
					F.conv[k] = agora + WBOT_HELL_CONVITE
					WBOT_HellLog("inviting " .. ap.pers .. " (" .. conta .. ")")
					pcall(uiTeamInviteByName, ap.pers)
				end
				break
			end
		end
	end
	-- time cresceu = Pick Mode escolhido
	if T.n > (F.timeN or 1) and T.n >= 2 then
		pcall(uiSendTestEvent, "WBOTF" .. WBOT_HellPickN())
		WBOT_HellLog("team now " .. T.n .. ": pick mode " .. WBOT_HellPickN())
	end
	F.timeN = T.n
	-- quem pode sair do time: o time nunca fica so comigo enquanto ainda ha app por vir (60 s sem time = reset)
	local sair = {}
	if not luta then
		for _, conta in ipairs(marc) do
			local k = string.lower(conta)
			local ap = apps[k]
			if F.abertas[k] and ap and (ap.estado == "done" or ap.estado == "fim") then
				local podeSair = (T.n - table.getn(sair)) >= 3 or (pend == 0 and antes == 0)
				if podeSair then table.insert(sair, conta) end
			end
		end
	end
	F.seq = (F.seq or math.floor(agora * 10)) + 1
	WBOT_HellGravar("wbot_hell.txt", {
		table.concat({F.seq, WBOT_CfgNome() or "", c or 0, math.floor(x or 0), math.floor(y or 0), luta and 1 or 0}, "\t"),
		"convite\t" .. convite,
		"sair\t" .. table.concat(sair, ","),
	})
	local feitas = 0
	for _ in pairs(F.feitas) do feitas = feitas + 1 end
	WBOT_HellStatus({string.format("Hell Print: team %d, apps %d", T.n, ativas),
		string.format("done %d of %d accounts", feitas, table.getn(marc)),
		convite ~= "" and ("inviting " .. convite) or (luta and "fighting" or "waiting apps"),
		table.getn(sair) > 0 and ("may leave: " .. table.concat(sair, ", ")) or ""})
	if table.getn(marc) > 0 and feitas >= table.getn(marc) and T.n <= 1 then
		WBOT_Desligar("Hell Print: all accounts done")
		return true
	end
	return false                       -- caca ali (mata os Hell Fiend que nascem)
end

-- ===== App =====
function WBOT_HellAppGravar(agora, F, P, estado)
	if estado ~= F.estado then
		WBOT_HellLog("app " .. P.conta .. ": " .. estado)
		F.estado = estado
	end
	if agora < (F.proxGrav or 0) and not F.gravarJa then return end
	F.proxGrav, F.gravarJa = agora + 1, nil
	F.aseq = (F.aseq or math.floor(agora * 10)) + 1
	WBOT_HellGravar(WBOT_HellArqConta(P.conta), {table.concat({F.aseq, estado, WBOT_CfgNome() or "",
		WBOT_AcharItem(WBOT_HELL_ITEM) and "1" or "0"}, "\t")})
end

function WBOT_HellAppFechar(agora, F, P, estado)
	F.gravarJa = true
	WBOT_HellAppGravar(agora, F, P, estado)
	if not F.fecharT then F.fecharT = agora + 2 end
	if agora >= F.fecharT and not WBOT.hellFechou then
		WBOT.hellFechou = true
		WBOT_HellLog("app " .. P.conta .. ": closing the client")
		if WCONTA_Pedir then pcall(WCONTA_Pedir, "fechar", "hell print " .. estado) end
		WBOT_Desligar("Hell Print: " .. estado .. " (closing)")
	end
	WBOT_HellStatus({"Hell Print app: " .. estado, "closing the client"})
	return true
end

function WBOT_HellAppTick(agora, F, P)
	local c, x, y = WBOT_Posicao()
	if c == nil then return true end
	if F.fechando then return WBOT_HellAppFechar(agora, F, P, F.fechando) end
	-- quest (pega e entrega a 2955) se ainda nao tem o item
	if not F.temItem then
		local r = WBOT_HellQuest(agora, F)
		if r == "ok" then
			F.temItem = true
			if P.papel == "coleta" then F.fechando = "coletado"; return WBOT_HellAppFechar(agora, F, P, "coletado") end
		elseif r == "nao" then
			F.fechando = "semitem"
			return WBOT_HellAppFechar(agora, F, P, "semitem")
		else
			WBOT_HellAppGravar(agora, F, P, "quest")
			if agora < (WBOT.hpCaiuAte or 0) then WBOT.ini = {c, x, y}; return false end
			return true
		end
	end
	-- Damage
	local l, idade = WBOT_HellLerVivo(agora, "wbot_hell.txt")
	local h = WBOT_HellCampos(l and l[1])
	local dano = h[2]
	local convite, sair = "", {}
	for _, linha in ipairs(l or {}) do
		local cc = WBOT_HellCampos(linha)
		if cc[1] == "convite" then convite = cc[2] or "" end
		if cc[1] == "sair" then for s in string.gfind((cc[2] or "") .. ",", "([^,]*),") do if s ~= "" then sair[string.lower(s)] = true end end end
	end
	local T = WBOT_HellTimeAgora()
	-- no time de outro capitao = sai
	if T.tem and dano and T.lider ~= nil and T.lider ~= dano and agora >= (F.proxSairErr or 0) then
		F.proxSairErr = agora + 3
		WBOT_HellLog("app " .. P.conta .. ": team of " .. T.lider .. " (not the Damage): leaving")
		pcall(uiSendTestEvent, "WBOTL")
		return true
	end
	local noTime = T.tem and dano ~= nil and T.lider == dano
	if agora < (WBOT.hpCaiuAte or 0) then WBOT.ini = {c, x, y}; return false end   -- apanhando: luta ali
	if not noTime then
		if F.usouAlgum then            -- ja estava no time e saiu: terminou
			F.fechando = "fim"
			return WBOT_HellAppFechar(agora, F, P, "fim")
		end
		-- espera o convite do Damage na entrada da Tide Cave
		local ent = WBOT_CAVES and WBOT_CAVES[WBOT_HELL_CENA] and WBOT_CAVES[WBOT_HELL_CENA][1]
		if ent and c ~= WBOT_HELL_CENA then
			local loc = {ent[4], ent[5], ent[6], ent[3], ent[2]}
			local d = (c == loc[1]) and WBOT_QDist(loc) or 99999
			if d > 15 then
				WBOT_QIr(agora, loc)
				WBOT_HellAppGravar(agora, F, P, "indo")
				WBOT_HellStatus({string.format("Going to the Tide Cave (%s)", d >= 99999 and "other map" or tostring(math.floor(d)))})
				return true
			end
			WBOT_IrFim()
		end
		WBOT_HellAppGravar(agora, F, P, "pronto")
		if idade < WBOT_HELL_VELHO and string.lower(convite) == string.lower(P.conta) and agora >= (F.proxArma or 0) then
			F.proxArma = agora + 2
			pcall(uiSendTestEvent, "WBOTYA")      -- aceita o proximo convite (o do Damage), uma vez
		end
		WBOT_HellStatus({"Hell Print app: waiting the invite", dano and ("from " .. dano) or "(Damage not seen yet)"})
		return true
	end
	-- no time do Damage: entra na cave
	if c ~= WBOT_HELL_CENA then
		local ent = WBOT_CAVES and WBOT_CAVES[WBOT_HELL_CENA] and WBOT_CAVES[WBOT_HELL_CENA][1]
		if ent == nil then return true end
		local loc = {ent[4], ent[5], ent[6], ent[3], ent[2]}
		local d = (c == loc[1]) and WBOT_QDist(loc) or 99999
		WBOT_HellAppGravar(agora, F, P, "cave")
		if d > WBOT_Q_PERTO_NPC then
			WBOT_QIr(agora, loc)
		else
			WBOT_IrFim()
			F.run = F.run or {nome = "Tide Cave"}
			WBOT_CaveRunEntrar(agora, F.run, WBOT_HELL_CENA, loc)
		end
		return true
	end
	F.run = nil
	-- dentro: vai ate o Damage
	local dx, dy = tonumber(h[4]), tonumber(h[5])
	local dd = (dx and tonumber(h[3]) == c) and math.sqrt((x - dx) * (x - dx) + (y - dy) * (y - dy)) or 0
	if dd > 5 then
		if agora >= (F.proxAndar or 0) then
			F.proxAndar = agora + 2
			pcall(WBOT_Andar, "hell:dano", c, dx, dy)
		end
		WBOT_HellAppGravar(agora, F, P, "cave")
		WBOT_HellStatus({string.format("Going to the Damage (%d)", math.floor(dd))})
		return true
	end
	local lutaDano = h[6] == "1" and idade < WBOT_HELL_VELHO
	if lutaDano then F.lutaT = agora end
	local calmo = agora - (F.lutaT or -99)
	local _, oid = WBOT_AcharItem(WBOT_HELL_ITEM)
	if oid then
		WBOT_HellAppGravar(agora, F, P, "usando")
		if calmo >= 2 and agora >= (F.proxUso or 0) and not WBOT_Montado() then
			F.proxUso, F.usouAlgum, F.ultUso = agora + WBOT_HELL_USO, true, agora
			pcall(function() Local_Item_UseItemDispatcher:Use(oid) end)
			WBOT_HellLog("app " .. P.conta .. ": used a Hell Print")
		elseif WBOT_Montado() then
			pcall(WBOT_Desmontar, agora)
		end
		WBOT_HellStatus({"Hell Print app: using the Hell Prints", lutaDano and "(Damage fighting)" or ""})
		return true
	end
	-- sem item: terminou quando o Damage ficou sem luta por um tempo
	F.usouAlgum = true
	if agora - (F.ultUso or 0) < WBOT_HELL_FIM_CALMO or calmo < WBOT_HELL_FIM_CALMO then
		WBOT_HellAppGravar(agora, F, P, "usando")
		WBOT_HellStatus({"Hell Print app: waiting the Damage to finish"})
		return true
	end
	WBOT_HellAppGravar(agora, F, P, "done")
	if sair[string.lower(P.conta)] then
		if agora >= (F.proxSair or 0) then
			F.proxSair = agora + 3
			WBOT_HellLog("app " .. P.conta .. ": leaving the team")
			pcall(uiSendTestEvent, "WBOTL")
		end
		WBOT_HellStatus({"Hell Print app: leaving the team"})
	else
		WBOT_HellStatus({"Hell Print app: done", "(waiting the next app to join first)"})
	end
	return true
end

-- ===== Coletar Hell Print (este client so organiza; pode estar com o bot parado) =====
function WBOT_HellColetaClique()
	if WBOT.hellCol then
		WBOT.hellCol = nil
		WBOT.hellColSt = {"Stopped"}
		WBOT_HellLog("collect: stopped")
	else
		local marc = WBOT_HellMarcadas()
		if table.getn(marc) == 0 then
			uiClientMsg("WBOT: check the accounts in the Apps Login list first.", true)
			return
		end
		if not WBOT_HellCfg("WBotHlColeta") then
			uiClientMsg("WBOT: check 'Take + deliver quest' first.", true)
			return
		end
		WBOT.hellCol = {fila = marc, i = 1, grupo = {}, t = WBOT_Agora(), feitas = 0}
		WBOT_HellLog("collect: " .. table.getn(marc) .. " accounts, group " .. WBOT_HellGrupoN())
		if WBOT_HellGrupoN() == 6 then uiClientMsg("WBOT: ALL accounts at once: risky (queue, drops, kicks).", true) end
	end
	WBOT_HellDesenhar()
end

function WBOT_HellColetaTick(agora)
	local C = WBOT.hellCol
	if agora < (C.prox or 0) then return end
	C.prox = agora + 2
	local on = WBOT_HellOn()
	local abertas = 0
	for k, g in pairs(C.grupo) do
		local ap = WBOT_HellApp(agora, g.conta)
		if on[k] then g.visto = g.visto or agora end
		-- terminou = disse que acabou e ja saiu do jogo (ou 15 s depois de dizer), ou saiu do jogo depois de entrar
		if ap and WBOT_HELL_ESTADOS_FIM[ap.estado] and g.visto then g.acabou = g.acabou or agora end
		local fim = (g.acabou and (not on[k] or agora - g.acabou > 15))
			or (g.visto and not on[k] and agora - g.visto > 20)
			or (g.visto and agora - g.visto > WBOT_HELL_COL_CONTA)
			or (not g.visto and agora - g.t > WBOT_HELL_COL_LOGIN)
		if fim then
			WBOT_HellLog("collect: " .. g.conta .. " finished (" .. tostring(ap and ap.estado) .. ")")
			C.grupo[k] = nil
			C.feitas = C.feitas + 1
		else
			abertas = abertas + 1
		end
	end
	local n = table.getn(C.fila)
	if abertas == 0 and C.i <= n then
		local g = WBOT_HellGrupoN()
		if g == 6 then g = n end
		local lst = {}
		while C.i <= n and table.getn(lst) < g do
			local conta = C.fila[C.i]
			C.i = C.i + 1
			table.insert(lst, conta)
			C.grupo[string.lower(conta)] = {conta = conta, t = agora}
		end
		C.seq = (C.seq or math.floor(agora)) + 1
		local linha = C.seq .. ""
		if WLOGIN_MUNDO_ATUAL then linha = linha .. "\t@" .. WLOGIN_MUNDO_ATUAL end
		WBOT_HellGravar("wbot_abrir.txt", {linha .. "\t#coleta\t" .. table.concat(lst, "\t")})
		WBOT_HellLog("collect: opening " .. table.concat(lst, ", "))
		abertas = table.getn(lst)
	end
	if abertas == 0 and C.i > n then
		WBOT.hellCol = nil
		WBOT.hellColSt = {"Collect done: " .. C.feitas .. " accounts"}
		uiClientMsg("WBOT: Hell Print collect done (" .. C.feitas .. " accounts).", true)
		WBOT_HellLog("collect: done")
		return
	end
	local nomes = {}
	for _, g in pairs(C.grupo) do table.insert(nomes, g.conta) end
	WBOT.hellColSt = {string.format("Collecting: %d of %d done", C.feitas, n), "now: " .. table.concat(nomes, ", ")}
end
