-- WBOT modulo 12_fay: Fay: cura e buff do time.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- ===== Fay: cura e buff do time (painel a esquerda, abre com a caixa "Fay") =====
-- Time: o proprio personagem (uiGetMyInfo) + uiTeamGetMemberInfo(1..4) (id, buffs, online, HP), o mesmo do painel do
-- time (frm_team_ex.lua). Para lancar a skill num membro: uiUserSetTarget(id) e a tecla; se a skill pedir o cursor de
-- alvo, Local_Skill_UseSkillDispatcher:Target(id), igual ao clique no retrato do time. Depois devolve o alvo inimigo
-- (senao a caca atacaria o aliado).
-- Buff: Robust Spell (skill 425/455) poe o efeito 424 "Defense Increase (Robust Spell)" (+HP). Membro sem o 424 (nem
-- outro efeito com o mesmo icone) recebe o buff.
-- Cura: alguem abaixo de "Heal at HP %" -> cura o de menor HP ate "Heal until HP %"; durante a cura, se outro cair
-- abaixo de "Switch below %" (e o atual estiver acima disso), troca para ele.
-- Super skill: quando ao menos N membros (contando voce) estao abaixo da %, usa a tecla (em voce).
WBOT_FAY_BUFF_EFEITO = 424
WBOT_FAY_INTERVALO = 1.0     -- s entre uma acao da Fay e outra (tempo de lancar)
-- v2.105 (log das Fays Char18/06/07: 2min44s em "Fay: healing Char23 (45%)", a vida dele nao subia, e o lider foi
-- embora): cura sem efeito = desiste do membro por um tempo; com o Follow e o seguido longe, a Fay nao segura o tick
WBOT_FAY_ATAQUE = 290        -- v2.228: distancia do jogo (alcance 300 das skills de ataque da fada)
WBOT_FAY_SEM_EFEITO = 10     -- s curando sem a vida do membro subir
WBOT_FAY_DESISTE = 30        -- s sem curar esse membro depois disso
WBOT_FAY_FOLLOW_LONGE = 12   -- seguido mais longe que isto = segue (cura de novo quando chegar perto)
-- v2.122 (log das Fays e pedido do usuario: "nao fazem nada se alguem precisa de ajuda; o erro e estarem longe ou em
-- montarias; tem que ter o alcance minimo para curar, mas nao na coordenada absoluta de quem precisa"): as curas da
-- fada (skill.csv SkillParty 3, Benefit 1) tem TargetRange 300 = 15 unidades do mapa (20 internas por unidade).
-- Longe = anda ate ficar a WBOT_FAY_CHEGAR dele (na linha entre os dois, nao em cima); montada = desce antes de curar.
WBOT_FAY_ALCANCE = 13        -- unidades: dentro disto cura dali (o alcance do jogo e 15)
WBOT_FAY_CHEGAR = 9          -- unidades: para de andar a esta distancia de quem precisa
WBOT_FAY_LONGE_MAX = 120     -- mais longe que isto (ou em outro mapa) = nao vai; deixa para depois
WBOT_FAY_REBUFF = 6          -- s sem tentar de novo o buff no mesmo membro (a lista de buffs demora a chegar)
-- v2.158 (Happiness Hall, Fa-Yuan: skills 1131/1132 com area de 5 em volta dele e do alvo; as Fays a 0-4 do tank morriam
-- junto com o time): no Follow, em luta, a Fay fica a uma distancia do seguido (o tank) entre o raio da area do alvo
-- dele + WBOT_FAY_SEGURA_FOLGA e WBOT_FAY_CURA_MAX (dentro do alcance da cura). O boss fica a ate 3 do tank (alcance de
-- ataque), por isso a distancia e medida do tank. Area >= 13 (39 bosses tem 15) = fica no limite da cura.
WBOT_FAY_CURA_MAX = 13       -- unidades: o mais longe do tank (= WBOT_FAY_ALCANCE: dali a cura ainda sai)
WBOT_FAY_SEGURA_FOLGA = 2    -- unidades alem do raio da area
WBOT_FAY_SEGURA_PADRAO = 6   -- luta com raio desconhecido
-- v2.156 (cave mode, pedido do usuario): "Revive key" = Revive Spell (skill 311: TargetRange 150 = 7,5 unidades,
-- preparo 5000 ms, IsAttackState=0 = nao sai em combate). A Fay anda ate WBOT_FAY_REV_CHEGAR do morto, para, desce da
-- montaria e lanca; fica parada WBOT_FAY_REV_CAST s (o preparo; andar cancela). "Revive if healed HP % >=": curando
-- alguem abaixo dessa %, a Fay continua curando e so revive depois.
-- v2.207 (usuario: "o revive da fada nao precisa ir em cima do morto, pode reviver de onde for possivel o alcance"):
-- dentro do alcance lanca de onde esta; longe, anda so ate a beira do alcance (antes ia ate 3 do corpo)
WBOT_FAY_REV_ALCANCE = 6.8   -- unidades: dentro disto lanca dali (alcance do Revive 7,5)
WBOT_FAY_REV_CHEGAR = 5.5    -- unidades: longe, para de andar a esta distancia do morto
WBOT_FAY_REV_FICA = 7.3      -- v2.189: ja parada para lancar neste morto = vale ate aqui (alcance 7,5). O "parar" pede
                             -- a posicao arredondada e a Fay andava ~1 para longe: 6,x > 6 = ia de novo, sem fim (Char20)
WBOT_FAY_REV_CAST = 6.5      -- s parada depois de apertar (preparo de 5 s + folga)
WBOT_FAY_REV_VEZES = 4       -- tentativas no mesmo morto antes de desistir dele por WBOT_FAY_REV_DESISTE
WBOT_FAY_REV_DESISTE = 45

function WBOT_FayLigada()
	local cb = WBOT_Filho("cbFay")
	return cb ~= nil and cb:getChecked() == true
end

function WBOT_FaySemSkills()
	local eb = WBOT_Filho("ebSkills")
	local s = eb and eb:getText() or ""
	return not string.find(s, "%d")
end

function WBOT_FayBuffLigado()
	local cb = WBOT_Filho("cbFayBuff")
	return cb ~= nil and cb:getChecked() == true
end

function WBOT_FayCarregar()
	local cb, cbb = WBOT_Filho("cbFay"), WBOT_Filho("cbFayBuff")
	local liga = WBOT_GetCfg("WBotFay") == "1"
	if cb then cb:SetChecked(liga) end
	if cbb then cbb:SetChecked(WBOT_GetCfg("WBotFayBuff") ~= "0") end
	local cbn = WBOT_Filho("cbFayNonstop")
	local ns = WBOT_GetCfg("WBotFayNS") == "1"
	if cbn then cbn:SetChecked(ns) end
	local alvo = WBOT_FayAlvo()
	local lt = WBOT_Filho("lbFayTime")
	if lt then if ns then lt:Show() else lt:Hide() end end
	for n = 0, 4 do
		local c, l = WBOT_Filho("cbFayT" .. n), WBOT_Filho("lbFayT" .. n)
		if c then
			c:SetChecked(n == alvo)
			if ns then c:Show() else c:Hide() end
		end
		if l then if ns then l:Show() else l:Hide() end end
	end
	-- v2.3: a caixa Fay liga a funcao; a pagina abre pela aba Fay
	if WBOT_CaveModeCarregar then pcall(WBOT_CaveModeCarregar) end   -- v2.156
end

function WBOT_FayClique(self)
	WBOT_SetCfg("WBotFay", (self:getChecked() == true) and "1" or "0")
	WBOT_FayCarregar()
end

function WBOT_FayBuffClique(self)
	WBOT_SetCfg("WBotFayBuff", (self:getChecked() == true) and "1" or "0")
end

function WBOT_FayNonstop()
	local cb = WBOT_Filho("cbFayNonstop")
	return cb ~= nil and cb:getChecked() == true
end

function WBOT_FayNonstopClique(self)
	WBOT_SetCfg("WBotFayNS", (self:getChecked() == true) and "1" or "0")
	WBOT_FayCarregar()
end

-- quem o "Heal nonstop" cura: 0 = voce, 1-4 = membros (a mesma ordem do painel do time)
function WBOT_FayAlvo()
	local n = tonumber(WBOT_GetCfg("WBotFayAlvo") or "")
	if n == nil or n < 0 or n > 4 then n = 1 end
	return n
end

-- so uma caixa marcada por vez
function WBOT_FayAlvoClique(self, n)
	WBOT_SetCfg("WBotFayAlvo", tostring(n))
	WBOT_FayCarregar()
end

-- "Start Fay only": liga so a Fay (pocoes + buff + cura + super skill), sem caca
function WBOT_FayLigarDesligar()
	if WBOT.ligado then
		WBOT_Desligar()
		return
	end
	if not WBOT_PodeUsar() then
		WBOT_Estado("GM only")
		return
	end
	WBOT_Salvar()
	WBOT.ligado = true
	WBOT.soFay = true
	WBOT.ini = nil
	WBOT.voltando = false
	WBOT.loot, WBOT.lootados, WBOT.nLootados = nil, WBOT_TabId(), 0
	WBOT.fayCura, WBOT.fayProx, WBOT.fayBuffou, WBOT.fayTrocou = nil, 0, WBOT_TabId(), false
	WBOT.fayIdx, WBOT.fayEspera = 0, nil
	local bt = WBOT_Filho("btLigar")
	if bt then bt:SetText("Stop") end
	local bf = WBOT_Filho("btFayLigar")
	if bf then bf:SetText("Stop Fay") end
	WBOT_Estado("Fay only: watching team")
end

function WBOT_FayTime()
	local t = {}
	local eu = uiGetMyInfo("ObjectId")
	local hp, maxhp = uiGetMyInfo("Hp")
	if eu and hp and maxhp and maxhp > 0 then
		table.insert(t, {id = eu, n = 0, hp = hp, max = maxhp, pct = hp * 100 / maxhp, nome = "me", eu = true,
			buffs = uiGetMyInfo("EffectList")})
	end
	for i = 1, 4 do
		local evid, id, _, buffs, online, _, nome, _, _, mhp, mmax = uiTeamGetMemberInfo(i)
		if evid and id and id ~= 0 and id ~= eu and online and mhp and mmax and mmax > 0
				and not WBOT_MembroFora(WBOT_Agora(), nome) then      -- v2.255: no time, mas nao na caca
			table.insert(t, {id = id, n = i, hp = mhp, max = mmax, pct = mhp * 100 / mmax, nome = nome or "?", buffs = buffs})
		end
	end
	return t
end

function WBOT_FayTemBuff(m)
	if type(m.buffs) ~= "table" then return true end    -- sem lista: nao insiste
	local _, icone = uiSkill_GetEffectClassInfo(WBOT_FAY_BUFF_EFEITO)
	for _, e in pairs(m.buffs) do
		e = tonumber(e)
		if e == WBOT_FAY_BUFF_EFEITO then return true end
		if e and icone then
			local _, ic = uiSkill_GetEffectClassInfo(e)
			if ic == icone then return true end
		end
	end
	return false
end

-- posicao do membro: o proprio personagem, o arquivo do WBOT dele (wbot_luta_<nome>.txt) ou o mapa do time
function WBOT_FayPosMembro(agora, m)
	if m.eu then return WBOT_Posicao() end
	if WBOT_FollowLerLuta then
		local ok, _, pos = pcall(WBOT_FollowLerLuta, agora, m.nome)
		if ok and pos then return pos[1], pos[2], pos[3] end
	end
	local c = WBOT_Posicao()
	if uiWorldMap_GetSelfTeamOtherPlayerInfo and not (WBOT_FollowNaCave and WBOT_FollowNaCave(c)) then
		local ok, lt = pcall(uiWorldMap_GetSelfTeamOtherPlayerInfo)
		if ok and type(lt) == "table" then
			for _, t in ipairs(lt) do
				if t.Name ~= nil and tostring(t.Name) == m.nome and t.PosX and t.PosY then
					return t.ContinentId, t.PosX, t.PosY
				end
			end
		end
	end
	return nil
end

-- v2.160 (print do usuario: "Failed to auto-path [Happiness Hall Visitor Room(317,199)->Happiness Hall Cella(422,162)]"
-- sem parar; log da Char18: "Fay: going to revive Char30 (117)" pedindo o caminho reto ate o corpo; dentro da cave o auto
-- path do jogo nao passa de uma sala para outra): na cave com rota desenhada (WBOT_CAVE_ROTA) e longe do destino, a Fay
-- vai pela rota da cave (grafo dos pontos, como o Follow) ate o ponto mais perto do destino; so o fim e reto.
WBOT_FAY_CAVE_RETA = 15      -- ate isso do destino (ou no ponto da rota mais perto dele) vai reto
WBOT_FAY_CAVE_PONTO = 4      -- chegou no ponto da rota
WBOT_FAY_CAVE_REPEDE = 3     -- s: pede o mesmo ponto de novo (parado)

-- v2.201 (log da Char9 em Villa Ruins, Thunder Ridge: "Fay: going to heal Char11 (102)" por quase 2 min, o usuario
-- teve de andar na mao): fora de cave a ida pedia o caminho reto de novo a cada 3 s; longe, cada pedido faz o jogo
-- replanejar e a reta para no obstaculo (o Follow, no mesmo lugar, so passava pelo auto path). Agora, fora de cave:
-- pedido espacado como o Follow (WBOT_Perseguir) e, sem chegar WBOT_FAY_PRESO_ANDOU mais perto em WBOT_FAY_PRESO s,
-- auto path do jogo (uiTaskActiveLocate, caminho pelos nos do mapa) pedido a cada WBOT_FAY_AP_PEDIR s, ate chegar,
-- o destino mudar mais que WBOT_FAY_AP_MOVEU ou WBOT_FAY_AP_MAX s.
WBOT_FAY_PRESO = 4
WBOT_FAY_PRESO_ANDOU = 2
WBOT_FAY_AP_PEDIR = 6
WBOT_FAY_AP_MOVEU = 10
WBOT_FAY_AP_MAX = 60

function WBOT_FayAndarFora(agora, fonte, c, dx, dy, hint, x, y)
	local d = math.sqrt((dx - x) * (dx - x) + (dy - y) * (dy - y))
	local I = WBOT.fayIda
	if I == nil or I.fonte ~= fonte or I.c ~= c or agora - I.visto > 5 then
		I = {fonte = fonte, c = c, melhor = d, tMelhor = agora}
	end
	I.visto = agora
	if d < I.melhor - WBOT_FAY_PRESO_ANDOU then I.melhor, I.tMelhor = d, agora end
	if I.ap and (math.abs(dx - I.ap.x) + math.abs(dy - I.ap.y) > WBOT_FAY_AP_MOVEU or agora - I.ap.t > WBOT_FAY_AP_MAX) then
		I.ap = nil
		I.melhor, I.tMelhor = d, agora
	end
	if not I.ap and agora - I.tMelhor >= WBOT_FAY_PRESO and d > 3 then
		I.ap = {x = dx, y = dy, t = agora, prox = 0}
		if WBOT_Log then
			pcall(WBOT_Log, string.format("FAY %s stuck at %d,%d (%d away): auto path to %d,%d", fonte, math.floor(x),
				math.floor(y), math.floor(d), math.floor(dx), math.floor(dy)))
		end
	end
	WBOT.fayIda = I
	if I.ap then
		if agora >= I.ap.prox then
			I.ap.prox = agora + WBOT_FAY_AP_PEDIR
			pcall(WBOT_Andar, fonte .. ":ap", c, math.floor(dx), math.floor(dy), hint or "Fay")
		end
		return
	end
	WBOT_Perseguir(agora, fonte, c, dx, dy)
end

function WBOT_FayAndar(agora, fonte, c, dx, dy, hint)
	local r = WBOT_AstarIr(agora, fonte, c, dx, dy)   -- v2.212: cave com mapa de bloqueio = A*
	if r ~= "sem" then return end
	local rota = WBOT_CAVE_ROTA and WBOT_CAVE_ROTA[c]
	local _, x, y = WBOT_Posicao()
	local destino = {dx, dy}
	if rota and x and table.getn(rota) >= 2 then
		local function perto(px, py)
			local mi, md = 1, nil
			for k, q in ipairs(rota) do
				local dd = (q[1] - px) * (q[1] - px) + (q[2] - py) * (q[2] - py)
				if md == nil or dd < md then mi, md = k, dd end
			end
			return mi, math.sqrt(md or 0)
		end
		local d = math.sqrt((dx - x) * (dx - x) + (dy - y) * (dy - y))
		local j = perto(dx, dy)
		local K = WBOT.fayCaveK
		if d > WBOT_FAY_CAVE_RETA then
			-- ponto atual guardado (so avanca ao chegar nele): recalcular o mais perto a cada passo fazia vai-e-volta
			if K == nil or K.c ~= c or K.j ~= j or agora - K.t > 10 then
				local i = perto(x, y)
				K = {c = c, j = j, k = i, t = agora}
			end
			local q = rota[K.k]
			local dk = math.sqrt((q[1] - x) * (q[1] - x) + (q[2] - y) * (q[2] - y))
			if dk <= WBOT_FAY_CAVE_PONTO and K.k ~= j then
				K.k = WBOT_RotaGrafoProx(rota, K.k, j, 9) or j
			end
			K.t = agora
			WBOT.fayCaveK = K
			if not (K.k == j and dk <= WBOT_FAY_CAVE_PONTO) then
				destino = {rota[K.k][1], rota[K.k][2]}
			end
		else
			WBOT.fayCaveK = nil
		end
	end
	if not (rota and x) and x then
		return WBOT_FayAndarFora(agora, fonte, c, dx, dy, hint, x, y)
	end
	local A = WBOT.fayAnda
	if A and A.fonte == fonte and A.x == destino[1] and A.y == destino[2] and agora < A.ate then return end
	WBOT.fayAnda = {fonte = fonte, x = destino[1], y = destino[2], ate = agora + WBOT_FAY_CAVE_REPEDE}
	if (destino[1] ~= dx or destino[2] ~= dy) and WBOT_Log then
		pcall(WBOT_Log, string.format("FAY cave route: %s to %d,%d via route point %d,%d", fonte, math.floor(dx),
			math.floor(dy), math.floor(destino[1]), math.floor(destino[2])))
	end
	WBOT_Andar(fonte, c, destino[1], destino[2])
end

-- v2.122: "ok" = cura dali; "andando" = indo ficar ao alcance; "longe" = outro mapa ou longe demais
function WBOT_FayAlcance(agora, m)
	if m.eu then return "ok", 0 end
	local c, x, y = WBOT_Posicao()
	local mc, mx, my = WBOT_FayPosMembro(agora, m)
	if c == nil or mc == nil or x == nil or mx == nil then return "ok", nil end   -- posicao desconhecida: tenta dali
	if mc ~= c then return "longe", nil end
	local d = math.sqrt((mx - x) * (mx - x) + (my - y) * (my - y))
	if d <= WBOT_FAY_ALCANCE then return "ok", d end
	if d > WBOT_FAY_LONGE_MAX then return "longe", d end
	if WBOT.segura or WBOT_ManaDescansando() then return "longe", d end     -- v2.234: Hold: cura so quem esta ao alcance
	local k = WBOT_FayChegar(agora) / d   -- v2.158: em luta de boss, para mais longe (fora da area)
	WBOT_FayAndar(agora, "fay", c, mx + (x - mx) * k, my + (y - my) * k, m.nome)
	return "andando", d
end

-- guarda o alvo inimigo antes de mirar num aliado
function WBOT_FayMirar(m, time)
	if not WBOT.fayTrocou then
		local id = WBOT_AlvoInfo()
		local aliado = false
		for _, x in ipairs(time) do
			if x.id == id then aliado = true end
		end
		WBOT.fayAlvoAntes = (not aliado) and id or nil
		WBOT.fayTrocou = true
	end
	pcall(WBOT_AlvoSet, m.id)
end

-- aperta a tecla em cima do membro m; true = apertou
function WBOT_FayLancar(tecla, m, time)
	local bt = WBOT_Botao(tecla)
	if not WBOT_Pronto(bt) then return false end
	WBOT_FayMirar(m, time)
	Shortcut_TemplateShortcutShortcutButton_Process(bt, m.eu)
	if Local_Skill_UseSkillDispatcher and Local_Skill_UseSkillDispatcher:IsProcessing() then
		Local_Skill_UseSkillDispatcher:Target(m.id)
	end
	return true
end

function WBOT_FayTeclas()
	local l = {}
	local eb = WBOT_Filho("ebFKeys")
	local s = eb and eb:getText() or ""
	for i = 1, string.len(s) do
		local c = string.sub(s, i, i)
		if string.find(c, "%d") then table.insert(l, c) end
	end
	return l
end

-- buff em quem estiver sem; true = lancou
function WBOT_FayBuffar(time, agora)
	local bk = WBOT_Num("ebFBuff", nil)
	if not bk or not WBOT_FayBuffLigado() then return false end
	WBOT.fayBuffou = WBOT.fayBuffou or WBOT_TabId()
	for _, m in ipairs(time) do
		if m.hp > 0 and agora >= (WBOT.fayBuffou[m.id] or 0) and not WBOT_FayTemBuff(m) then
			if WBOT_FayLancar(bk, m, time) then
				WBOT.fayBuffou[m.id] = agora + WBOT_FAY_REBUFF
				WBOT.fayProx = agora + WBOT_FAY_INTERVALO
				WBOT_Estado("Fay: buff on " .. tostring(m.nome))
				return true
			end
			return false     -- tecla em recarga: tenta depois
		end
	end
	return false
end

-- true = a Fay esta ocupada (o tick para aqui)
function WBOT_Fay(agora)
	if not WBOT_FayLigada() then return false end
	if agora < (WBOT.fayProx or 0) then return true end
	local time = WBOT_FayTime()
	if table.getn(time) == 0 then return false end

	local ini, ate = WBOT_Num("ebFIni", 70), WBOT_Num("ebFAte", 95)
	if WBOT_CuraPedida(agora) then ini, ate = math.max(ini, 95), math.max(ate, 98) end   -- v2.242: o tank espera antes do boss
	local emerg = WBOT_Num("ebFEmerg", 30)
	WBOT.fayDesiste = WBOT.fayDesiste or WBOT_TabId()
	-- v2.122: alguem precisa de cura (abaixo de "Heal at") = a Fay vai ate ele, mesmo com o seguido longe
	local precisa = false
	for _, m in ipairs(time) do
		if m.hp > 0 and m.pct < ini and agora >= (WBOT.fayDesiste[m.id] or 0) then precisa = true end
	end
	-- v2.156: lancando o Revive = fica parada; alguem morto com a tecla de reviver = tambem precisa
	if WBOT.fayRev and agora < WBOT.fayRev.ate then
		local ok, r = pcall(WBOT_FayReviver, agora, time, ini)
		if ok and r then return true end
	end
	if WBOT_Num("ebFRev", nil) then
		for _, m in ipairs(time) do
			if not m.eu and m.hp <= 0 and agora >= ((WBOT.fayRevDesiste or {})[m.id] or 0) then precisa = true end
		end
	end
	-- v2.105: Follow com o seguido longe: a Fay nao segura (o Follow anda; cura de novo perto dele)
	if not precisa and WBOT_FollowLigado and WBOT_FollowLigado() and WBOT.followDistT and agora - WBOT.followDistT < 2
			and (WBOT.followDist or 0) > WBOT_FAY_FOLLOW_LONGE then
		if WBOT.fayCura and WBOT_Log and not WBOT.fayLongeLog then
			WBOT.fayLongeLog = true
			pcall(WBOT_Log, string.format("FAY follow target %d away: following instead of healing", math.floor(WBOT.followDist)))
		end
		WBOT.fayCura, WBOT.fayEspera = nil, nil
		return false
	end
	WBOT.fayLongeLog = nil
	local menor = nil
	for _, m in ipairs(time) do
		if m.hp > 0 and agora >= (WBOT.fayDesiste[m.id] or 0) and (menor == nil or m.pct < menor.pct) then menor = m end
	end

	-- Super skill: N membros (contando voce) abaixo da %
	local sup = WBOT_Num("ebFSup", nil)
	if sup then
		local n, pct = WBOT_Num("ebFSupN", 3), WBOT_Num("ebFSupPct", 50)
		if n < 2 then n = 2 end
		if n > 5 then n = 5 end
		local abaixo = 0
		for _, m in ipairs(time) do
			if m.hp > 0 and m.pct < pct then abaixo = abaixo + 1 end
		end
		if abaixo >= n and time[1].eu and WBOT_FayLancar(sup, time[1], time) then
			WBOT.fayProx = agora + WBOT_FAY_INTERVALO
			WBOT_Estado(string.format("Fay: super skill (%d low)", abaixo))
			return true
		end
	end

	-- v2.156: reviver quem morreu (respeita a cura em andamento abaixo de "Revive if healed HP % >=")
	do
		local ok, r = pcall(WBOT_FayReviver, agora, time, ini)
		if ok and r then return true end
		if not ok and WBOT_Log then pcall(WBOT_Log, "FAY revive error: " .. tostring(r)) end
	end

	-- cura
	local teclas = WBOT_FayTeclas()
	if table.getn(teclas) > 0 and menor then
		local atual = nil
		for _, m in ipairs(time) do
			if m.id == WBOT.fayCura then atual = m end
		end
		if atual and agora < (WBOT.fayDesiste[atual.id] or 0) then atual = nil end
		if atual == nil or atual.hp <= 0 or atual.pct >= ate then
			atual = nil
		elseif menor.id ~= atual.id and menor.pct < emerg and atual.pct >= emerg then
			atual = menor      -- alguem ficou com a vida muito baixa: troca
		end
		if atual == nil and menor.pct < ini then atual = menor end
		WBOT.fayCura = atual and atual.id or nil
		-- "Heal nonstop": as regras acima (Heal at / until / Switch below) continuam valendo para o time todo, e o
		-- buff tambem; so quando ninguem precisa, cura o escolhido na tabela (sem guardar em fayCura, para que cada
		-- ciclo confira o time de novo)
		if atual == nil and WBOT_FayNonstop() and not WBOT_ManaDescansando() then
			if WBOT_FayBuffar(time, agora) then return true end
			local alvo = WBOT_FayAlvo()
			for _, m in ipairs(time) do
				if m.n == alvo and m.hp > 0 then atual = m end
			end
		end
		-- v2.105: a vida do membro curado tem de subir; WBOT_FAY_SEM_EFEITO s sem subir = desiste dele por um tempo
		if atual then
			local P = WBOT.fayProg
			if P == nil or P.id ~= atual.id then
				WBOT.fayProg = {id = atual.id, pct = atual.pct, desde = agora}
			elseif atual.pct > P.pct + 0.5 or atual.pct >= 99.5 then   -- v2.157: vida cheia (Heal nonstop) nao e cura sem efeito
				P.pct, P.desde = atual.pct, agora
			elseif agora - P.desde > WBOT_FAY_SEM_EFEITO then
				WBOT.fayDesiste[atual.id] = agora + WBOT_FAY_DESISTE
				WBOT.fayProg, WBOT.fayCura, WBOT.fayEspera = nil, nil, nil
				if WBOT_Log then pcall(WBOT_Log, string.format("FAY healing %s did not raise HP (%d%%) in %d s: skipping %d s",
					tostring(atual.nome), math.floor(atual.pct), WBOT_FAY_SEM_EFEITO, WBOT_FAY_DESISTE)) end
				atual = nil
			end
		else
			WBOT.fayProg = nil
		end
		-- v2.122: alcance e montaria antes de apertar a cura
		if atual then
			local st, d = WBOT_FayAlcance(agora, atual)
			if st == "longe" then
				WBOT.fayDesiste[atual.id] = agora + ((WBOT.segura or WBOT_ManaDescansando()) and 1 or WBOT_FAY_DESISTE)
				WBOT.fayProg, WBOT.fayCura, WBOT.fayEspera = nil, nil, nil
				if WBOT_Log and not WBOT.segura and not WBOT_ManaDescansando() then pcall(WBOT_Log, string.format("FAY %s needs heal but is too far (%s): skipping %d s",
					tostring(atual.nome), d and tostring(math.floor(d)) or "other map", WBOT_FAY_DESISTE)) end
				return false
			end
			if st == "andando" then
				WBOT.fayProg = {id = atual.id, pct = atual.pct, desde = agora}   -- andando nao conta como cura sem efeito
				if WBOT.fayIndo ~= atual.id and WBOT_Log then
					pcall(WBOT_Log, string.format("FAY going to heal %s: %d away (range %d)", tostring(atual.nome), math.floor(d), WBOT_FAY_ALCANCE))
				end
				WBOT.fayIndo = atual.id
				WBOT.fayProx = agora + 0.5
				WBOT_Estado(string.format("Fay: going to heal %s (%d)", tostring(atual.nome), math.floor(d)))
				return true
			end
			WBOT.fayIndo = nil
			if WBOT_Montado() then
				WBOT.followMontadoAte = 0             -- o Follow segura a montaria; para curar tem de descer
				WBOT.fayProg = {id = atual.id, pct = atual.pct, desde = agora}
				if WBOT_Desmontar(agora) then
					if not WBOT.fayDesceuLog and WBOT_Log then pcall(WBOT_Log, "FAY dismounting to heal " .. tostring(atual.nome)) end
					WBOT.fayDesceuLog = true
					WBOT_Estado("Fay: dismounting to heal " .. tostring(atual.nome))
					return true
				end
			else
				WBOT.fayDesceuLog = nil
			end
		end
		if atual then
			-- rodizio igual ao ataque: depois de apertar uma tecla, espera a recarga dela comecar (no maximo
			-- WBOT_ESPERA_SKILL) e a proxima procura comeca na tecla seguinte, pulando as que estao em recarga
			local livre = true
			if WBOT.fayEspera then
				local r = WBOT_Recarga(WBOT_Botao(WBOT.fayEspera[1]))
				if (r == nil or r <= 0) and agora - WBOT.fayEspera[2] < WBOT_ESPERA_SKILL then
					livre = false
				else
					WBOT.fayEspera = nil
				end
			end
			if livre then
				local n = table.getn(teclas)
				for k = 1, n do
					local i = (WBOT.fayIdx or 0) + k
					while i > n do i = i - n end
					if WBOT_FayLancar(teclas[i], atual, time) then
						WBOT.fayIdx = i
						WBOT.fayEspera = {teclas[i], agora}
						WBOT.fayProx = agora + 0.3
						break
					end
				end
			end
			WBOT_Estado(string.format("Fay: healing %s (%d%%)", tostring(atual.nome), math.floor(atual.pct)))
			return true          -- curando: espera a recarga sem atacar
		end
	end

	-- buff
	if WBOT_FayBuffar(time, agora) then return true end

	-- nada a fazer (terminou a cura/buff): solta o aliado e da TAB (monstro mais perto)
	if WBOT.fayTrocou then
		WBOT.fayTrocou = false
		WBOT.fayAlvoAntes = nil
		pcall(WBOT_AlvoSet, 0)
		if WBOT_FollowLigado and WBOT_FollowLigado() then   -- v2.158: no Follow a Fay nao puxa mob
			return false   -- v2.228: o Follow decide neste mesmo tick (volta a bater no alvo do seguido)
		end
		WBOT_AlvoTab()
		WBOT.proxAlvo = WBOT_Agora() + 0.6
		WBOT_Estado("Fay: done, TAB")
		WBOT.fayProx = agora + 0.3
		return true
	end
	return false
end

-- v2.156: reviver um membro morto com a tecla "Revive key". true = a Fay esta ocupada com isso (o tick para aqui)
function WBOT_FayReviver(agora, time, ini)
	local tecla = WBOT_Num("ebFRev", nil)
	if not tecla then return false end
	WBOT.fayRevDesiste = WBOT.fayRevDesiste or WBOT_TabId()
	WBOT.fayRevVezes = WBOT.fayRevVezes or WBOT_TabId()
	local function acha(id)
		for _, m in ipairs(time) do
			if m.id == id then return m end
		end
		return nil
	end
	-- lancando: fica parada ate o preparo acabar; o morto vivo = pronto
	local R = WBOT.fayRev
	if R then
		local m = acha(R.id)
		if m == nil or m.hp > 0 then
			if m and WBOT_Log then pcall(WBOT_Log, "FAY revive: " .. tostring(R.nome) .. " is alive again") end
			if m then WBOT.fayRevVezes[R.id] = nil end
			WBOT.fayRev = nil
			return false
		end
		if agora < R.ate then
			WBOT_Estado(string.format("Fay: reviving %s (try %d)", tostring(R.nome), R.n))
			return true
		end
		WBOT.fayRev = nil          -- o preparo passou e ele continua morto: tenta de novo
	end
	-- morto mais perto da minha vez (o primeiro da lista que nao foi deixado de lado)
	local morto = nil
	for _, m in ipairs(time) do
		if not m.eu and m.hp <= 0 and agora >= (WBOT.fayRevDesiste[m.id] or 0) then
			morto = m
			break
		end
	end
	if morto == nil then
		WBOT.fayRevParar = nil
		return false
	end
	-- cura em andamento (ou a proxima: o de menor vida abaixo de "Heal at") abaixo da % = continua curando
	local pct = WBOT_Num("ebFRevPct", 50)
	local cura = nil
	if WBOT.fayCura then
		local c = acha(WBOT.fayCura)
		if c and c.hp > 0 then cura = c end
	end
	if cura == nil then
		for _, m in ipairs(time) do
			if m.hp > 0 and m.pct < (ini or 70) and agora >= ((WBOT.fayDesiste or {})[m.id] or 0)
					and (cura == nil or m.pct < cura.pct) then cura = m end
		end
	end
	if cura and cura.pct < pct then
		if WBOT.fayRevEspLog ~= morto.id and WBOT_Log then
			WBOT.fayRevEspLog = morto.id
			pcall(WBOT_Log, string.format("FAY %s is dead, but healing %s (%d%% < %d%%) first", tostring(morto.nome),
				tostring(cura.nome), math.floor(cura.pct), pct))
		end
		return false
	end
	WBOT.fayRevEspLog = nil
	-- alcance do Revive (7,5): anda ate perto do corpo
	local c, x, y = WBOT_Posicao()
	local mc, mx, my = WBOT_FayPosMembro(agora, morto)
	if c and mc and x and mx then
		if mc ~= c then
			WBOT.fayRevDesiste[morto.id] = agora + WBOT_FAY_REV_DESISTE
			if WBOT_Log then pcall(WBOT_Log, "FAY " .. tostring(morto.nome) .. " is dead in another map: skipping") end
			return false
		end
		local d = math.sqrt((mx - x) * (mx - x) + (my - y) * (my - y))
		if (WBOT.segura or WBOT_ManaDescansando()) and d > WBOT_FAY_REV_ALCANCE then    -- v2.234: Hold
			WBOT.fayRevDesiste[morto.id] = agora + 2
			return false
		end
		if d > WBOT_FAY_LONGE_MAX then
			WBOT.fayRevDesiste[morto.id] = agora + WBOT_FAY_REV_DESISTE
			if WBOT_Log then pcall(WBOT_Log, string.format("FAY %s is dead %d away: too far, skipping", tostring(morto.nome), math.floor(d))) end
			return false
		end
		local lim = WBOT_FAY_REV_ALCANCE
		if WBOT.fayRevParar ~= nil and WBOT.fayRevParadaId == morto.id then lim = WBOT_FAY_REV_FICA end
		if d > lim then
			local k = WBOT_FAY_REV_CHEGAR / d
			WBOT_FayAndar(agora, "fay:rev", c, mx + (x - mx) * k, my + (y - my) * k, morto.nome)
			WBOT.fayRevParar = nil
			if WBOT.fayRevIndo ~= morto.id and WBOT_Log then
				pcall(WBOT_Log, string.format("FAY going to revive %s: %d away", tostring(morto.nome), math.floor(d)))
			end
			WBOT.fayRevIndo = morto.id
			WBOT.fayProx = agora + 0.5
			WBOT_Estado(string.format("Fay: going to revive %s (%d)", tostring(morto.nome), math.floor(d)))
			return true
		end
	end
	WBOT.fayRevIndo = nil
	-- montada: desce
	if WBOT_Montado() then
		WBOT.followMontadoAte = 0
		if WBOT_Desmontar(agora) then
			WBOT_Estado("Fay: dismounting to revive " .. tostring(morto.nome))
			return true
		end
	end
	-- parada antes de lancar (o preparo de 5 s e cancelado andando)
	if WBOT.fayRevParar == nil then
		WBOT.fayRevParar = agora
		WBOT.fayRevParadaId = morto.id
		if c and x then pcall(WBOT_Andar, "fay:revparar", c, x, y) end
		WBOT_Estado("Fay: stopping to revive " .. tostring(morto.nome))
		return true
	end
	if agora - WBOT.fayRevParar < 0.6 then return true end
	-- lanca
	if WBOT_FayLancar(tecla, morto, time) then
		local n = (WBOT.fayRevVezes[morto.id] or 0) + 1
		WBOT.fayRevVezes[morto.id] = n
		WBOT.fayRev = {id = morto.id, nome = morto.nome, ate = agora + WBOT_FAY_REV_CAST, n = n}
		WBOT.fayRevParar = nil
		WBOT.fayProx = agora + 0.3
		if WBOT_Log then pcall(WBOT_Log, string.format("FAY casting Revive (key %s) on %s, try %d", tostring(tecla), tostring(morto.nome), n)) end
		if n >= WBOT_FAY_REV_VEZES then
			WBOT.fayRevDesiste[morto.id] = agora + WBOT_FAY_REV_CAST + WBOT_FAY_REV_DESISTE
			WBOT.fayRevVezes[morto.id] = nil
			if WBOT_Log then pcall(WBOT_Log, string.format("FAY revive on %s: last try (%d), then skipping %d s",
				tostring(morto.nome), n, WBOT_FAY_REV_DESISTE)) end
		end
		WBOT_Estado(string.format("Fay: reviving %s (try %d)", tostring(morto.nome), n))
		return true
	end
	-- tecla em recarga / sem botao: cura os outros enquanto isso
	if agora >= (WBOT.fayRevTeclaLog or 0) and WBOT_Log then
		WBOT.fayRevTeclaLog = agora + 15
		pcall(WBOT_Log, "FAY revive key " .. tostring(tecla) .. " not ready (cooldown, no button, or in combat)")
	end
	return false
end

-- v2.158: faixa segura (min, max) do tank para um raio de area
function WBOT_FaySeguraFaixa(area)
	local mn = (area and area > 0) and (area + WBOT_FAY_SEGURA_FOLGA) or WBOT_FAY_SEGURA_PADRAO
	local mx = WBOT_FAY_CURA_MAX
	if mn > mx then mn = mx end
	return mn, mx
end

-- distancia de parada ao ir curar alguem: em luta de boss (Follow), fora da area
function WBOT_FayChegar(agora)
	local A = WBOT.fayAreaTank
	if A and agora < A.ate then
		local mn = WBOT_FaySeguraFaixa(A.area)
		if mn > WBOT_FAY_CHEGAR then return math.min(mn, WBOT_FAY_ALCANCE) end
	end
	return WBOT_FAY_CHEGAR
end

-- fica entre min e max do tank (tc, tx, ty), na linha tank -> eu; true sempre (a Fay nao ataca)
function WBOT_FaySegura(agora, tc, tx, ty, area, nome)
	local c, x, y = WBOT_Posicao()
	if c == nil or x == nil or tx == nil or c ~= tc then return true end
	local mn, mx = WBOT_FaySeguraFaixa(area)
	local dx, dy = x - tx, y - ty
	local d = math.sqrt(dx * dx + dy * dy)
	if d >= mn and d <= mx then
		WBOT.fayLado = {dx / math.max(d, 0.01), dy / math.max(d, 0.01)}
		WBOT_Estado(string.format("Fay: safe from %s's fight (%d, area %d)", tostring(nome), math.floor(d), math.floor(area or 0)))
		return "faixa"
	end
	local ux, uy
	if d < 0.5 then
		local L = WBOT.fayLado or {1, 0}
		ux, uy = L[1], L[2]
	else
		ux, uy = dx / d, dy / d
	end
	local quer = (d < mn) and math.min(mn + 1, mx) or math.max(mx - 1, mn)
	if agora >= (WBOT.faySegProx or 0) then
		WBOT.faySegProx = agora + 1
		WBOT_Andar("fay:segura", c, tx + ux * quer, ty + uy * quer)
		if WBOT_Log and (WBOT.faySegLog or 0) <= agora then
			WBOT.faySegLog = agora + 10
			pcall(WBOT_Log, string.format("FAY safe distance from %s: %d -> %d (area %d, band %d-%d)", tostring(nome),
				math.floor(d), math.floor(quer), math.floor(area or 0), mn, mx))
		end
	end
	WBOT_Estado(string.format("Fay: moving to safe distance from %s (%d -> %d)", tostring(nome), math.floor(d), math.floor(quer)))
	return true
end
