-- ===== v2.256: personagem travado / morte longe do time (cave da madrugada de 25/12) =====
-- 1) Bug visual do jogo (explicado pelo usuario): o client mostra o personagem parado num lugar e no servidor ele esta em
--    outro; nenhum pedido de andar funciona (Char9 15 min em 69,-127; Char1 10 min em 360,-126). Tirar um item do corpo e
--    por de volta atualiza a posicao (06:01:10: a Char9 pos a arma e foi de 69,-127 para 134,-107). O bot faz isso com a
--    arma: se ela nao voltar, o WBOT_ArmaGuarda (13_enc) equipa de qualquer jeito.
-- 2) O jogo nao tira a arma (o servidor nao responde) = conexao morta: pede ao WBOT.bat para reabrir o client.
-- 3) WBOT_Reagrupar: o lider que morre na cave espera o time no lugar onde nasceu (antes voltava sozinho ao boss, 5 mortes).
WBOT_DESTRAVA_S = 6           -- s pedindo para andar sem sair do lugar
WBOT_DESTRAVA_DE = {6, 15, 30, 50, 80}   -- s parado em cada tentativa
WBOT_DESTRAVA_RESP = 5        -- s para a arma sair do corpo
WBOT_DESTRAVA_MORTO = 3       -- vezes sem resposta = conexao morta
WBOT_DESTRAVA_MORTO_S = 90    -- s travado antes de pedir para reabrir (o client reaberto volta para a fila)
WBOT_REAGRUPA_PERTO = 22
WBOT_REAGRUPA_MAX = 600       -- s: depois disso segue se tem alguem do time junto
WBOT_REAGRUPA_AVISO = 120

function WBOT_DestravaNovo(agora, c, x, y)
	WBOT.destr = {c = c, x = x, y = y, t = agora, visto = agora, n = 0, ped = 0, saiu = 0, sem = 0}
	return false
end

-- v2.266 (log do Char11, 26/12, Rattan Cave: 20 min parado em 71,-229 estando de verdade em 135,-291): (1) a pausa de 20 s da
-- rota depois de "No way" zerava a conta e a 3a tentativa nunca vinha: agora a pausa so nao conta; (2) usuario: "tem alguma
-- coisa alem da arma?": reveza as pecas; (3) "box full dentro da cave": sem espaco para tirar, troca direto com uma peca
-- VINCULADA da bolsa (nao gasta espaco; peca livre poderia ficar vinculada) e destroca
WBOT_DESTRAVA_CADA = 90       -- s parado entre as tentativas depois da lista
WBOT_DESTRAVA_PAUSA = 90      -- s sem pedir para andar: ai sim a conta recomeca
WBOT_DESTRAVA_SEGURA = 2      -- s com a arma fora a partir da 2a tentativa
WBOT_DESTRAVA_PECAS = {"MAINTRUMP", "SHOES", "MAINTRUMP", "GLOVE", "SASH", "CUFF", "KNEEPAD"}
WBOT_DESTRAVA_TIPOS = {[1] = "MAINTRUMP", [3] = "CLOTHING", [4] = "GLOVE", [5] = "SHOES", [6] = "CUFF", [7] = "KNEEPAD", [8] = "SASH", [9] = "RING1", [10] = "AMULET1"}

-- id, tipo e numero da parte (id 0 = vazia); nil = o client nao tem essa parte
function WBOT_PecaSlot(nome)
	local parte = _G and _G["EV_EQUIP_PART_" .. tostring(nome)]
	if type(parte) ~= "number" or uiItemGetCurEquipItemByPart == nil then return nil end
	local ok, id, cls = pcall(uiItemGetCurEquipItemByPart, parte)
	if not ok then return nil end
	return id or 0, cls, parte
end

-- a peca que saiu do corpo pode ter outro id na bolsa: a do mesmo tipo que nao estava la antes
function WBOT_PecaNaBolsa(P)
	local qualquer
	for _, it in ipairs((WBOT_BolsaItens())) do
		if it.cid == P.cls then
			if it.oid == P.oid or not P.antes[it.oid] then return it.oid end
			qualquer = qualquer or it.oid
		end
	end
	return P.relida and qualquer or nil
end

function WBOT_PecaNova(nome, id, cls, troca, agora)
	local P = {nome = nome, oid = id, cls = cls, troca = troca, t = agora, antes = WBOT_TabId()}
	for _, it in ipairs((WBOT_BolsaItens())) do
		if it.cid == cls then P.antes[it.oid] = true end
	end
	WBOT.peca = P
	WBOT_SetCfg("WBotPeca", nome .. ":" .. tostring(cls) .. (troca and ":T" or ""))
	WBOT.destravaAte, WBOT.destravaCls = agora + 20, cls      -- 11_loot: volta a bolsa com outro id: nunca apagar
	return P
end

function WBOT_PecaFim()
	WBOT.peca = nil
	WBOT_SetCfg("WBotPeca", "")
end

-- poe de volta o que o Destravar tirou (roda tambem com o bot parado e depois do -wbotr); true = segura o tick
function WBOT_PecaGuarda(agora)
	local P = WBOT.peca
	if P == nil then
		if WBOT.pecaLida then return false end
		WBOT.pecaLida = true
		local v = WBOT_GetCfg("WBotPeca") or ""
		local _, _, nome, cls, tr = string.find(v, "^(%w+):(%d+)(.*)$")
		if nome == nil then return false end
		P = {nome = nome, oid = 0, cls = tonumber(cls), troca = tr == ":T", t = agora, antes = WBOT_TabId(), saiu = true, relida = true}
		WBOT.peca = P
	end
	local id, cls, parte = WBOT_PecaSlot(P.nome)
	if id == nil then WBOT_PecaFim() return false end
	if not P.saiu then
		if id == P.oid then
			if agora - P.t > (P.troca and 2 or WBOT_DESTRAVA_RESP) then WBOT_PecaFim() end   -- o jogo nao fez
			return false
		end
		P.saiu, P.saiuT = true, agora
	end
	if id ~= 0 and (not P.troca or cls == P.cls) then
		if WBOT_Log then pcall(WBOT_Log, string.format("WALK stuck: %s back on", P.nome)) end
		WBOT_PecaFim()
		return false
	end
	if P.segura and agora < P.segura and agora >= (WBOT.hpCaiuAte or 0) then
		WBOT_Estado("Stuck: refreshing the position")
		return true
	end
	if agora >= (P.prox or 0) then
		P.prox = agora + 1
		local oid = WBOT_PecaNaBolsa(P)
		if oid and uiItemEquipItemByPart then pcall(uiItemEquipItemByPart, oid, parte) end
		if agora - (P.saiuT or P.t) > 20 and not P.avisou then
			P.avisou = true
			if WBOT_Log then pcall(WBOT_Log, string.format("WALK stuck: %s did not go back on (in the bag: %s)", P.nome, tostring(oid ~= nil))) end
			pcall(uiClientMsg, "WBOT: could not put your equipment back on (" .. P.nome .. "). Please check your equipped items.", true)
		end
	end
	return false
end

-- bolsa cheia: troca direto com uma peca vinculada da bolsa; true = pediu; false = nenhuma serve
function WBOT_DestravaTroca(agora, D)
	D.trocas = D.trocas or WBOT_TabId()
	if uiItemUpdate_GetItemBindType == nil or EV_ITEM_BINDTYPE_BINDED == nil then return false end
	for _, it in ipairs((WBOT_BolsaItens())) do
		local info = not D.trocas[it.oid] and uiItemGetItemClassInfoByTableIndex(it.cid)
		local nome = info and info.Type ~= 1 and WBOT_DESTRAVA_TIPOS[info.Type]   -- v3.10: nunca outra arma no lugar da dele
		if nome then
			D.trocas[it.oid] = true
			local id, cls, parte = WBOT_PecaSlot(nome)
			local okB, vinc = pcall(uiItemUpdate_GetItemBindType, it.oid)
			if id and id ~= 0 and cls ~= it.cid and okB and vinc == EV_ITEM_BINDTYPE_BINDED then
				WBOT_PecaNova(nome, id, cls, true, agora)
				D.parte, D.oid = nome, id
				pcall(uiItemEquipItemByPart, it.oid, parte)
				if WBOT_Log then pcall(WBOT_Log, string.format("WALK stuck: bag full, swapping %s with item %s of the bag", nome, tostring(it.cid))) end
				return true
			end
		end
	end
	return false
end

-- true = segura o tick (tirando a peca)
function WBOT_Destravar(agora)
	local c, x, y = WBOT_Posicao()
	if c == nil or x == nil or WBOT_GetCfg("WBotDestrava") == "0" then return false end
	local D = WBOT.destr
	if D == nil or D.c ~= c or agora - D.visto > 10 then return WBOT_DestravaNovo(agora, c, x, y) end
	local dt = agora - D.visto
	D.visto = agora
	local andou = math.abs(x - D.x) + math.abs(y - D.y)
	if andou > 1 then
		if D.n > 0 and WBOT_Log then
			pcall(WBOT_Log, string.format("WALK unstuck: %d,%d -> %d,%d after taking %s off and on (%d s stuck, try %d)", math.floor(D.x),
				math.floor(D.y), math.floor(x), math.floor(y), D.parte == "MAINTRUMP" and "the weapon" or tostring(D.parte), math.floor(agora - D.t), D.n))
		end
		if D.n > 0 then                          -- os lugares "presos" do A* eram falsos
			WBOT.astar = nil
			local G = WBOT_AstarGrade(c)
			if G and G.pune then G.pune = {} end
		end
		return WBOT_DestravaNovo(agora, c, x, y)
	end
	if D.tirou then
		local id = WBOT_PecaSlot(D.parte)
		if id == 0 or (id ~= D.oid and not D.fora) then D.fora = true return false end   -- o WBOT_PecaGuarda poe de volta
		if D.fora then
			if WBOT.peca then return false end   -- ainda destrocando
			D.tirou, D.fora, D.sem = nil, nil, 0
			WBOT_IrFim()                         -- voltou: pede o caminho de novo
			WBOT.astar = nil
			if WBOT.follow then WBOT.follow.dest, WBOT.follow.ct, WBOT.follow.cr = nil, nil, nil end
			return false
		end
		if agora - D.tirou < (D.troca and 2.5 or WBOT_DESTRAVA_RESP) then
			WBOT_Estado("Stuck: refreshing the position")
			return true
		end
		D.tirou = nil
		if D.troca then D.n = D.n - 1 return false end          -- essa peca nao serve (classe, nivel): tenta a proxima
		D.sem = D.sem + 1
		if WBOT_Log then pcall(WBOT_Log, string.format("WALK stuck: the game did not take %s off (%d)", tostring(D.parte), D.sem)) end
		-- v2.270: so com muito tempo travado e nenhum sinal do servidor nesse tempo (apanhou, matou = conexao viva)
		local sinal = math.max(WBOT.hpCaiuT or -999, WBOT.ultMorte or -999)
		if D.sem >= WBOT_DESTRAVA_MORTO and agora - D.t >= WBOT_DESTRAVA_MORTO_S and agora - sinal > WBOT_DESTRAVA_MORTO_S then
			WBOT_DestravaReabrir(agora, D)
		end
		return false
	end
	local M = WBOT.mover
	if M and M.quando ~= D.quando and (M.cena ~= c or math.abs(M.x - x) + math.abs(M.y - y) > 3) then
		D.quando, D.ultPed, D.ped = M.quando, agora, D.ped + 1
	end
	-- parado porque quer (ninguem pediu para andar), lutando, sentado, encantando...: esse tempo nao conta
	local E = WBOT.enc
	if D.ultPed == nil or uiUserIsDead() == true then
		D.t, D.ped, D.ultPed, D.pausa = agora, 0, nil, 0
		return false
	end
	if agora - D.ultPed > 8 or agora - (WBOT.hpCaiuT or -99) < 4 or WBOT.descSit
			or WBOT.loot or agora < (WBOT.montandoAte or 0)   -- v2.271: abrindo corpo / montando (5 s parado)
			or WBOT.segura or agora < (WBOT.usandoItemAte or 0) or (E and (E.rodando or (E.forcar and E.pronto))) or WBOT_EmVoo() then
		D.t, D.pausa = D.t + dt, (D.pausa or 0) + dt
		if D.pausa > WBOT_DESTRAVA_PAUSA then D.t, D.ped, D.ultPed, D.pausa = agora, 0, nil, 0 end
		return false
	end
	D.pausa = 0
	local ult = table.getn(WBOT_DESTRAVA_DE)
	local espera = WBOT_DESTRAVA_DE[D.n + 1] or (WBOT_DESTRAVA_DE[ult] + (D.n + 1 - ult) * WBOT_DESTRAVA_CADA)
	if D.ped < 2 or agora - D.t < espera or WBOT.peca then return false end
	if uiItemUnequip == nil or uiItemEquipItemByPart == nil then return false end
	if WBOT_BolsaCheia() then
		if WBOT_DestravaTroca(agora, D) then
			D.n, D.tirou, D.fora, D.troca = D.n + 1, agora, nil, true
			WBOT_Estado("Stuck: refreshing the position")
			return true
		end
		if not D.avisou then
			D.avisou = true
			if WBOT_Log then pcall(WBOT_Log, "WALK stuck: bag full and nothing to swap, cannot refresh the position") end
			pcall(uiClientMsg, "WBOT: the character is stuck and the bag is full. Free one slot so the bot can fix it.", true)
		end
		D.trocas = agora - (D.trocasT or agora) > 60 and WBOT_TabId() or D.trocas
		D.trocasT = D.trocasT or agora
		return false
	end
	-- a peca da vez; parte vazia = a arma
	local np = table.getn(WBOT_DESTRAVA_PECAS)
	local nome = WBOT_DESTRAVA_PECAS[math.mod(D.n, np) + 1]
	local id, cls, parte = WBOT_PecaSlot(nome)
	if id == nil or id == 0 then
		nome = "MAINTRUMP"
		id, cls, parte = WBOT_PecaSlot(nome)
	end
	if id == nil or id == 0 then return false end
	-- v2.270: D.tirou so depois do pedido: um erro no meio (log de 27/12) contava como "o jogo nao tirou a peca", o bot dava a
	-- conexao por morta e o WBOT.bat fechava o client
	local P = WBOT_PecaNova(nome, id, cls, false, agora)
	D.n, D.fora, D.troca, D.parte, D.oid = D.n + 1, nil, nil, nome, id
	if D.n > 1 and nome == "MAINTRUMP" then P.segura = agora + WBOT_DESTRAVA_SEGURA end
	if WBOT_Log then pcall(WBOT_Log, string.format("WALK stuck at %d,%d for %d s (asked %d,%d): taking %s off and on, try %d", math.floor(x),
		math.floor(y), math.floor(agora - D.t), math.floor(M and M.x or 0), math.floor(M and M.y or 0),
		nome == "MAINTRUMP" and "the weapon" or nome, D.n)) end
	pcall(uiItemUnequip, parte, -1, -1, -1)
	D.tirou = agora
	WBOT.pecaHpAte = agora + 1.5
	WBOT_Estado("Stuck: refreshing the position")
	return true
end

-- o WBOT.bat le ui/wbot_congelado_<nome>.txt (so arquivo novo, com a hora), fecha o client e abre de novo
function WBOT_DestravaReabrir(agora, D)
	local me = WBOT_CfgNome()
	if me == nil or io == nil or os == nil or WBOT_CFG_DIR == nil or agora < (WBOT.congProx or 0) then return end
	WBOT.congProx = agora + 600
	local limpo = WBOT_NomeArq(tostring(me))
	local ok, f = pcall(io.open, WBOT_CFG_DIR .. "wbot_congelado_" .. limpo .. ".txt", "w")
	if ok and f then
		f:write(tostring(os.time()) .. "\n")
		f:close()
	end
	if WBOT_Log then pcall(WBOT_Log, string.format("WALK the server does not answer (%d s stuck): asking WBOT.bat to reopen the client", math.floor(agora - D.t))) end
end

-- quem me segue (tambem em cadeia), com o WBOT vivo e o bot ligado, em qualquer mapa
function WBOT_ReagrupaTime(agora)
	local r = {}
	if uiTeamGetMemberInfo == nil then return r end
	local eu = WBOT_CfgNome()
	local minha, time = {}, {}
	if eu then minha[WBOT_OrdemSoma(eu)] = true end
	for n = 1, 4 do
		local ok, _, _, _, _, online, _, nome = pcall(uiTeamGetMemberInfo, n)
		if ok and nome ~= nil and tostring(nome) ~= "" and online then
			nome = tostring(nome)
			local idl, pos, _, _, _, ap = WBOT_FollowLerLuta(agora, nome)
			if idl ~= nil and pos and WBOT_OrdemCampo(nome, 21) == 1 and not WBOT_MembroFora(agora, nome) then
				table.insert(time, {nome = nome, pos = pos, alvo = WBOT_AlvoDeOutro(idl), ap = ap})
			end
		end
	end
	for _ = 1, 4 do
		for _, m in ipairs(time) do
			if minha[WBOT_OrdemCampo(m.nome, 22) or "-"] then minha[WBOT_OrdemSoma(m.nome)] = true end
		end
	end
	for _, m in ipairs(time) do
		if minha[WBOT_OrdemSoma(m.nome)] and (WBOT_OrdemCampo(m.nome, 20) or 0) ~= 1 then table.insert(r, m) end
	end
	return r
end

-- true = espera aqui; nil = segue
function WBOT_Reagrupar(agora, R, cc, cx, cy)
	local G = R.reagrupa
	if G == nil then return nil end
	if not WBOT_EsperaTimeLigado() then R.reagrupa = nil return nil end
	local time = WBOT_ReagrupaTime(agora)
	if table.getn(time) == 0 then R.reagrupa = nil return nil end
	if agora < (WBOT.hpCaiuAte or 0) then return nil end
	local longe, perto = nil, 0
	for _, m in ipairs(time) do
		if m.alvo or m.ap then                   -- o time ainda luta: volta correndo para ajudar
			if m.pos[1] == cc then return nil end
		end
		local d = 9999
		if m.pos[1] == cc then d = math.sqrt((cx - m.pos[2]) * (cx - m.pos[2]) + (cy - m.pos[3]) * (cy - m.pos[3])) end
		if d <= WBOT_REAGRUPA_PERTO then perto = perto + 1
		elseif longe == nil or d > longe.d then longe = {nome = m.nome, d = d} end
	end
	if G.ini == nil then
		G.ini, G.aviso = agora, agora + WBOT_REAGRUPA_AVISO
		if longe and WBOT_Log then pcall(WBOT_Log, string.format("ROUTE died: waiting the team here (%s %s) before going back", longe.nome,
			longe.d < 9999 and math.floor(longe.d) .. " away" or "in another map")) end
	end
	if longe == nil or (perto > 0 and agora - G.ini > WBOT_REAGRUPA_MAX) then
		if WBOT_Log then pcall(WBOT_Log, string.format("ROUTE team together again after %d s (%d with me%s)", math.floor(agora - G.ini), perto,
			longe and ", without " .. longe.nome or "")) end
		R.reagrupa = nil
		WBOT_CorreFim(agora, "the team is together")
		return nil
	end
	if agora >= G.aviso then
		G.aviso = agora + 300
		pcall(uiClientMsg, "WBOT: died in the cave, waiting " .. longe.nome .. " to come before going back.", true)
	end
	if WBOT.corre and WBOT.corre.ini then WBOT.corre.ini = agora end
	WBOT_IrFim()
	WBOT.ini = {cc, cx, cy}
	WBOT.semCaca = true
	R.alvo = agora
	WBOT.fbAvisoAte = nil
	WBOT_Estado(string.format("Died: waiting the team, %s %s", longe.nome, longe.d < 9999 and "(" .. math.floor(longe.d) .. ")" or "(other map)"))
	WBOT_DescSentar(agora)
	return true
end

-- ===== v3.11 (Char40, 30/12: 58 mortes em 1h13, sozinho, na entrada da Rattan Cave) =====
-- Cave run: WBOT_CAVE_SO_MORTES mortes seguidas sem avancar e sem ninguem do time na mesma cave = desiste da cave.
-- Avancar = outro ponto da rota, outra volta ou o contador da quest mudou. Com alguem junto nao conta (cura, tank).
-- Depois: lista "On start" = proxima tarefa; time do painel = segue o lider; Follow ligado = segue; "Hunt point after
-- cave" = ponto de caca; senao para. O modo Quest tem o limite dele (WBOT_QMorreu).
WBOT_CAVE_SO_MORTES = 3
WBOT_CAVE_SO_JANELA = 900      -- s entre uma morte e a outra

-- alguem do time na mesma cave (com o WBOT: o arquivo diz; sem ele: o mapa do time)
function WBOT_CaveComAlguem(agora, cena)
	for _, m in ipairs(WBOT_ReconMembros()) do
		if m.online then
			local idl, pos = WBOT_FollowLerLuta(agora, m.nome)
			if idl ~= nil then
				if pos and pos[1] == cena then return true end
			elseif not WBOT_MembroFora(agora, m.nome) then return true end
		end
	end
	return false
end

-- 1 vez por morte
function WBOT_CaveMorreuSo(agora)
	local run = WBOT.caveRun
	local c = WBOT_Posicao()
	if run == nil or c == nil or c ~= run.cena then WBOT.caveSo = nil return end
	if WBOT_CaveComAlguem(agora, c) then WBOT.caveSo = nil return end
	local R = WBOT.qRota
	local ponto = R and R.cena == c and (R.ate or R.i) or 0
	local soma = 0
	local ok, _, cont = pcall(WBOT_KillLer, agora, WBOT_CfgNome() or "")
	if ok and type(cont) == "table" then for _, v in pairs(cont) do soma = soma + (v[1] or 0) end end
	local S = WBOT.caveSo
	if S == nil or agora - S.t > WBOT_CAVE_SO_JANELA or ponto > S.ponto or soma > S.soma or (run.voltas or 0) ~= S.voltas then
		S = {n = 0, ponto = ponto, soma = soma, voltas = run.voltas or 0}
	end
	S.n, S.t = S.n + 1, agora
	WBOT.caveSo = S
	if WBOT_Log then pcall(WBOT_Log, string.format("CAVE died alone (%d of %d, point %d)", S.n, WBOT_CAVE_SO_MORTES, ponto)) end
	if S.n >= WBOT_CAVE_SO_MORTES then WBOT.caveDesiste = true end
end

-- no 1o tick depois de reviver; true = cuidou deste tick
function WBOT_CaveDesistir(agora)
	WBOT.caveDesiste, WBOT.caveSo = nil, nil
	local run = WBOT.caveRun
	if run == nil then return false end
	local txt = run.nome .. ": died " .. WBOT_CAVE_SO_MORTES .. " times alone without moving on, giving up"
	local function diz(oque)
		uiClientMsg("WBOT: " .. txt .. ". " .. oque, true)
		if WBOT_Log then pcall(WBOT_Log, "CAVE " .. txt .. ": " .. oque) end
	end
	WBOT.qMorto, WBOT.qReviveu, WBOT.qDescReviver, WBOT.corre = false, nil, nil, nil
	if WBOT.rot and WBOT.rot.ligou then
		diz("Next task of the list.")
		WBOT_Desligar(txt)
		return true
	end
	local eu = WBOT_CfgNome()
	local P = WBOT_PTLer(agora)
	local L = P and P.lider ~= eu and WBOT_ReconAcha(WBOT_ReconMembros(), P.lider)
	if L and L.online then
		diz("Following " .. P.lider .. ".")
		WBOT_PTSegue(agora, P.lider)
		if WBOT.caveRun == nil then return true end
	end
	if WBOT_FollowLigado() then
		diz("Following again.")
		WBOT_Desligar(txt)
		WBOT_RELIGAR = {segue = true}
		return true
	end
	if WBOT_HuntDepois(txt) then return true end
	diz("Stopped.")
	WBOT_Desligar(txt)
	return true
end
