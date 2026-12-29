-- WBOT modulo 49_seguranca: cave em time com calma (v2.242).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- Pedidos do usuario (Happiness Hall, 23/12): "o tank esta lurando monstros, sem verificar o battle"; "antes de atacar um
-- boss, o tank deve esperar a fada curar todos do time"; "quero que desvie desse boss, e um corredor estreito".

-- ===== 1) nao avanca com a luta em andamento (rotas que vao direto de ponto em ponto) =====
WBOT_CALMA = 2.5            -- s sem apanhar antes de andar para o proximo ponto
WBOT_CALMA_COLADO = 65      -- distancia do jogo (~3): mob vivo colado em mim depois de uma pancada = esta me batendo
-- true = fico aqui; "luta" = achei quem esta colado em mim (a caca ataca); nil = pode seguir
function WBOT_CaveCalma(agora)
	local t = WBOT.hpCaiuT
	if t == nil or agora - t >= WBOT_CALMA * 2 then WBOT.calmaTab = nil return nil end
	-- esquiva / bloqueio nao tiram vida: procura quem ainda esta colado
	if agora >= (WBOT.calmaTab or 0) then
		WBOT.calmaTab = agora + 0.6
		WBOT_AlvoTab()
	end
	local id, nome, _, _, _, _, _, _, hp = WBOT_AlvoInfo()
	if id and id ~= 0 and hp and hp > 0 and not WBOT_IdAmigo(id) and ((WBOT.ignorados or {})[id] or 0) <= agora
			and (WBOT_AlvoDist() or 999) <= WBOT_CALMA_COLADO then
		if WBOT_AlvoPedir(agora, "rota:colado", WBOT_PRIO_TIME, id, 3, "colado " .. tostring(nome)) then
			WBOT.hpCaiuT = math.max(WBOT.hpCaiuT, agora - WBOT_CALMA)
			return "luta"
		end
	elseif id and id ~= 0 then
		pcall(WBOT_AlvoSet, 0)
	end
	if agora - t < WBOT_CALMA then
		WBOT_Estado("Still in battle, not moving on yet")
		return true
	end
	return nil
end

-- ===== 2) time curado antes do boss =====
WBOT_CURA_BOSS = 90         -- % de vida de todos antes de atacar o boss
WBOT_CURA_BOSS_MANA = 50    -- % de mana das fadas
WBOT_CURA_BOSS_MAX = 150    -- s no maximo esperando
WBOT_CURA_BOSS_PARADO = 25  -- s sem ninguem melhorar: segue se todos vivos e com WBOT_CURA_BOSS_MIN
WBOT_CURA_BOSS_MIN = 60
WBOT_CURA_BOSS_DESISTE = 60 -- s sem ninguem melhorar: segue de qualquer jeito
WBOT_CURA_BOSS_D = 30       -- comeca a esperar a essa distancia do boss

-- v2.243: como esta o time nesta cave: soma (para ver se melhora), pior vida {nome, pct}, morto, fada com pouca mana, ha fada viva
function WBOT_TimeSaude(agora, cena)
	local S = {soma = 0, pior = nil, morto = nil, mana = nil, fada = false}
	local function ve(nome, hp, hpm, mp, mpm, classe)
		if hp == nil or hpm == nil or hpm <= 0 then return end
		local pct = hp * 100 / hpm
		S.soma = S.soma + pct
		if hp <= 0 then S.morto = S.morto or nome return end
		if S.pior == nil or pct < S.pior.pct then S.pior = {nome = nome, pct = pct} end
		if WBOT_TimeClasse(classe) == "fada" then
			S.fada = true
			if mp and mpm and mpm > 0 then
				local m = mp * 100 / mpm
				S.soma = S.soma + m
				if S.mana == nil or m < S.mana.pct then S.mana = {nome = nome, pct = m} end
			end
		end
	end
	local hp, hpm = uiGetMyInfo("Hp")
	local mp, mpm = uiGetMyInfo("Mp")
	local _, classe = uiGetMyInfo("Role")
	ve("me", hp, hpm, mp, mpm, classe)
	if uiTeamGetMemberInfo then
		for n = 1, 4 do
			local ok, evid, id, _, _, online, _, nome, _, cl, h, hm, m, mm = pcall(uiTeamGetMemberInfo, n)
			if ok and evid and online and nome ~= nil and tostring(nome) ~= "" and not WBOT_MembroFora(agora, nome) then   -- v2.255
				local idl, pos = WBOT_FollowLerLuta(agora, tostring(nome))
				if idl == nil or (pos and pos[1] == cena) then ve(tostring(nome), h, hm, m, mm, cl) end   -- sem o WBOT: conta
			end
		end
	end
	return S
end

-- true = esperando
function WBOT_CuraAntesBoss(agora, R, nome, cena, d)
	if d > WBOT_CURA_BOSS_D then return false end
	if R.curaOk == R.i then
		-- v2.243 (16:12:04: o Char30 reviveu e foi direto ao boss, com 4 mortos): ja conferido, mas alguem morreu ou caiu muito = de novo
		if R.curaDesistiu then return false end
		local S = WBOT_TimeSaude(agora, cena)
		if not S.morto and (S.pior == nil or S.pior.pct >= WBOT_SAUDE_OK) then return false end
		R.curaOk, R.curaI = nil, nil
	end
	if R.curaI ~= R.i then R.curaI, R.curaIni, R.curaSobe, R.curaSoma = R.i, agora, agora, nil end
	local S = WBOT_TimeSaude(agora, cena)
	local falta = nil
	if S.morto then falta = S.morto .. " is dead"
	elseif S.pior and S.pior.pct < WBOT_CURA_BOSS then falta = string.format("waiting heal, %s %d%%", S.pior.nome, math.floor(S.pior.pct))
	elseif S.mana and S.mana.pct < WBOT_CURA_BOSS_MANA then falta = string.format("waiting mana, %s %d%%", S.mana.nome, math.floor(S.mana.pct)) end
	if R.curaSoma == nil or S.soma > R.curaSoma + 1 then R.curaSoma, R.curaSobe = S.soma, agora end
	local parado = agora - R.curaSobe
	local motivo
	if falta == nil then motivo = "everyone is ready"
	elseif agora - R.curaIni > WBOT_CURA_BOSS_MAX then motivo = "waited " .. WBOT_CURA_BOSS_MAX .. " s"
	elseif parado > WBOT_CURA_BOSS_DESISTE or (parado > WBOT_CURA_BOSS_PARADO and S.morto == nil and S.pior and S.pior.pct >= WBOT_CURA_BOSS_MIN) then
		motivo = "nobody is healing"
	end
	if motivo then
		R.curaOk, R.curaDesistiu = R.i, falta ~= nil
		if WBOT_Log then pcall(WBOT_Log, string.format("ROUTE before %s: %s (%d s)", tostring(nome), motivo, math.floor(agora - R.curaIni))) end
		return false
	end
	WBOT.pedeCura = agora
	WBOT_IrFim()
	WBOT_Estado("Before " .. tostring(nome) .. ": " .. falta)
	WBOT_DescSentar(agora)
	return true
end

-- campo 24 do wbot_luta_<nome>.txt: 1 = o tank espera a cura antes do boss (a Fay cura ate o fim), 2 = passando perto de
-- um boss sem lutar (quem segue tambem nao para)
function WBOT_SinalMeu(agora)
	if WBOT.ligado and agora - (WBOT.pedeCura or -99) < 1.5 then return 1 end
	if WBOT.ligado and agora - (WBOT.passando or -99) < 1.5 then return 2 end
	if WBOT.ligado and WBOT_ManaDescansando() then return 3 end   -- v2.246: recuperando mana
	return 0
end

function WBOT_SinalDe(agora, nome)
	if nome == nil or WBOT_FollowLerLuta(agora, nome) == nil then return 0 end
	local ls = WBOT_LerLinhas(WBOT_FollowArq(nome), 1)
	local n = 0
	for v in WBOT_Itera((ls and ls[1]) or "", "(%-?%d+)") do
		n = n + 1
		if n == 24 then return tonumber(v) or 0 end
	end
	return 0
end

function WBOT_CuraPedida(agora)
	if WBOT_SinalMeu(agora) == 1 then return true end
	local C = WBOT.curaPed
	if C and agora < C.ate then return C.v end
	local v = false
	if uiTeamGetMemberInfo then
		for n = 1, 4 do
			local ok, _, _, _, _, _, _, nome = pcall(uiTeamGetMemberInfo, n)
			if ok and nome ~= nil and tostring(nome) ~= "" and WBOT_SinalDe(agora, tostring(nome)) == 1 then v = true end
		end
	end
	WBOT.curaPed = {ate = agora + 0.5, v = v}
	return v
end

-- ===== 3) saida da cave por onde o caminho esta limpo =====
-- NPC de saida que so vale de perto: o Servant Child 417 da HH fica depois do ultimo boss; terminada a lista no meio da
-- cave, o bot atravessava as salas cheias ate ele (23/12 13:37: arrastou tudo e morreu)
-- v2.264: Rattan Cave: o Captured Child 416, ao lado do ultimo boss
WBOT_SAIDA_SO_PERTO = {[3] = {[417] = 45}, [5] = {[416] = 60}}
function WBOT_SaidaServe(cena, tipo, x, y)
	local lim = WBOT_SAIDA_SO_PERTO[cena] and WBOT_SAIDA_SO_PERTO[cena][tipo]
	if lim == nil then return true end
	local c, mx, my = WBOT_Posicao()
	if c ~= cena or mx == nil then return false end
	return math.sqrt((mx - x) * (mx - x) + (my - y) * (my - y)) <= lim
end

-- quest de guilda terminada longe da saida: Guild Token / Return Charm de dentro da cave. true = cuidando
function WBOT_SairComItem(agora, cc, cx, cy)
	for _, e in ipairs((WBOT_CAVES_SAIDA or {})[cc] or {}) do
		if math.abs(e[3] - cx) + math.abs(e[4] - cy) <= 60 and WBOT_SaidaServe(cc, e[1], e[3], e[4]) then return false end
	end
	WBOT.gqToken = agora + 1
	WBOT.follow = WBOT.follow or {}
	local F = WBOT.follow
	F.ruim = F.ruim or {}
	if F.volta == nil and WBOT_FollowScItens(cc)[1] == nil then return false end
	if F.volta == nil and WBOT_EmBatalha(agora) and agora - (WBOT.hpCaiuT or -99) < 8 then
		WBOT_IrFim()
		WBOT_Estado("Quest done: waiting the battle to end to use the Guild Token")
		return true
	end
	WBOT.qViagemDentro = true
	local ok, r = pcall(WBOT_FollowStoneCity, agora, F, {c = 1, x = 244, y = -477, nome = "Stone City"}, cc, cx, cy, 99999)
	WBOT.qViagemDentro = false
	if ok and r then WBOT_Estado("Quest done: leaving with the Guild Token") end
	return ok and r == true
end

-- ===== 4) entrada da cave passando longe de um boss =====
-- HH: o Callet Head Young Stand-in 69 fica em -360,-430, no meio do corredor (y -440 a -427): o mais longe que da para
-- passar e ~8, rente a parede de baixo. Pontos em retas livres no .blb do client oficial.
WBOT_CAVE_CHEGADA = {[3] = {mapa = 1, bx = -360, by = -430, raio = 45,
	{-446, -424}, {-440, -413}, {-414, -399}, {-388, -412}, {-370, -436}, {-362, -438}, {-351, -437}, {-345, -408},
	{-346, -379}, {-346, -349}, {-353, -321}, {-349, -296}, {-343, -290}},
	-- v2.265 (usuario: "transport fay de tiger mountain ate a cave de RC tem uma rota muito longa, tem um caminho mais
	-- curto"): o auto path do jogo nao conhece as duas pontes da vila e da a volta pelo leste (~650); por elas sao ~320.
	-- Sem bx/by = so um atalho. 3o valor = quanto chegar perto do ponto (pontes estreitas: sem cortar a curva)
	[5] = {mapa = 1, {38, -969}, {22, -944, 3}, {18, -935, 1.5}, {18, -917, 1.5}, {-9, -905, 2}, {-16, -901, 1.5},
	{-32, -901, 1.5}, {-57, -886}, {-77, -885, 3}, {-105, -877}, {-128, -859}, {-150, -839}, {-178, -829}, {-187, -820},
	{-202, -823}}}
WBOT_ATALHO_SEGUE = 10       -- quem segue: seguido mais longe que isso no atalho = vai pelos pontos dele

function WBOT_PertoDoBoss(cena, cc, cx, cy)
	local W = WBOT_CAVE_CHEGADA[cena]
	if W == nil or W.bx == nil or cc ~= W.mapa or cx == nil then return false end
	return math.sqrt((cx - W.bx) * (cx - W.bx) + (cy - W.by) * (cy - W.by)) <= W.raio
end

-- anda pelos pontos (dir 1 = para a entrada, -1 = saindo dela); true = cuidando do caminho
function WBOT_Chegada(agora, cena, dir)
	local W = WBOT_CAVE_CHEGADA[cena]
	local cc, cx, cy = WBOT_Posicao()
	if W == nil or cc ~= W.mapa or cx == nil then WBOT.cheg = nil return false end
	local n = table.getn(W)
	local function dd(i) return math.sqrt((W[i][1] - cx) * (W[i][1] - cx) + (W[i][2] - cy) * (W[i][2] - cy)) end
	local C = WBOT.cheg
	if C and (C.cena ~= cena or C.dir ~= dir or C.i < 1 or C.i > n or dd(C.i) > 60) then C = nil end
	if C == nil then
		if agora < (WBOT.chegFora or 0) then return false end
		local k, md
		for i = 1, n do
			local d = dd(i)
			if d <= 25 and (md == nil or d < md) then k, md = i, d end
		end
		-- ja passei do mais perto: vai ao seguinte
		if k and W[k + dir] then
			local a, b = W[k], W[k + dir]
			if dd(k + dir) < math.sqrt((a[1] - b[1]) * (a[1] - b[1]) + (a[2] - b[2]) * (a[2] - b[2])) then k = k + dir end
		end
		if k == nil or (dir > 0 and k == n) or (dir < 0 and k == 1) then WBOT.cheg = nil return false end
		C = {cena = cena, dir = dir, i = k}
		WBOT.cheg = C
		WBOT_IrFim()
		if W.bx == nil then
			if WBOT_Log then pcall(WBOT_Log, string.format("CAVE %d: shortcut (point %d/%d)", cena, k, n)) end
		elseif WBOT_Log then pcall(WBOT_Log, string.format("CAVE %d: going around the boss at %d,%d (point %d/%d)", cena, W.bx, W.by, k, n)) end
	end
	if dd(C.i) <= (W[C.i][3] or (WBOT_PertoDoBoss(cena, cc, cx, cy) and 1.5) or 4) then   -- perto do boss sem cortar a curva
		C.i = C.i + dir
		if C.i < 1 or C.i > n then WBOT.cheg = nil WBOT_IrFim() return false end
		WBOT_IrFim()
	end
	local p = W[C.i]
	-- outro pedido de caminho (ou um golpe) tirou o personagem do rumo: pede de novo logo
	if C.px == nil or math.abs(cx - C.px) + math.abs(cy - C.py) > 0.8 then C.px, C.py, C.pt = cx, cy, agora end
	if WBOT.anda and WBOT.anda.montar == nil and (agora - C.pt > 1.2 or (WBOT.mover and WBOT.mover.fonte ~= "chegada")) then
		C.pt = agora
		WBOT_Andar("chegada", cc, p[1], p[2])
	end
	WBOT_Ir(agora, "cheg:" .. cena .. ":" .. C.i, function() WBOT_Andar("chegada", cc, p[1], p[2]) end)
	if WBOT.anda and WBOT.anda.n >= 3 then                   -- a reta nao passou: volta ao auto path por um tempo
		WBOT.cheg, WBOT.chegFora = nil, agora + 60
		WBOT_IrFim()
		return false
	end
	if WBOT_PertoDoBoss(cena, cc, cx, cy) then WBOT.passando = agora end
	return true
end

-- v2.266: loc = entrada de uma cave com atalho: anda por ele; true = cuidando do caminho
function WBOT_AtalhoPara(agora, loc)
	for cena, W in pairs(WBOT_CAVE_CHEGADA) do
		local f = W[table.getn(W)]
		if W.bx == nil and loc[1] == W.mapa and math.abs(loc[2] - f[1]) + math.abs(loc[3] - f[2]) < 20 then
			return WBOT_Chegada(agora, cena, 1)
		end
	end
	return false
end

-- v2.265: x,y a ate "raio" de um ponto do atalho (entrada de cave sem boss no caminho)
function WBOT_NoAtalho(W, x, y, raio)
	for i = 1, table.getn(W) do
		if math.sqrt((W[i][1] - x) * (W[i][1] - x) + (W[i][2] - y) * (W[i][2] - y)) <= raio then return true end
	end
	return false
end

-- quem segue: o seguido passou por ali sem lutar = passo pelos mesmos pontos (em linha reta cortava a curva a 4 do boss)
function WBOT_ChegadaSegue(agora, sinal, m, c, x, y)
	if sinal == 2 then WBOT.segPassa = agora + 25 end
	if m.c ~= c or m.x == nil or x == nil then return false end
	local passa = agora < (WBOT.segPassa or 0)
	for cena, W in pairs(WBOT_CAVE_CHEGADA) do
		local atalho = W.bx == nil and c == W.mapa and not WBOT_EmBatalha(agora)
			and math.sqrt((m.x - x) * (m.x - x) + (m.y - y) * (m.y - y)) > WBOT_ATALHO_SEGUE
			and WBOT_NoAtalho(W, x, y, 16) and WBOT_NoAtalho(W, m.x, m.y, 16)
		if atalho or (passa and WBOT_PertoDoBoss(cena, c, x, y)) then
			local n = table.getn(W)
			local function falta(px, py) return math.abs(px - W[n][1]) + math.abs(py - W[n][2]) end
			local eu, ele = falta(x, y), falta(m.x, m.y)
			if math.abs(eu - ele) < 4 then return false end
			if WBOT_Chegada(agora, cena, ele < eu and 1 or -1) then
				WBOT_FollowSt("Following " .. m.nome .. (atalho and " by the shortcut" or " around the boss"))
				return true
			end
		end
	end
	return false
end

-- v2.243 (log do Char30 23/12 15:58, Happiness Hall, bosses escolhidos; print 185,110): o lider rodava a rota e os outros so
-- estavam em Follow; o WBOT_CaveTime so conta quem roda a rota, entao para o lider nao havia time: matava o mob dele e
-- seguia, com os outros lutando 16 a 30 atras. Time = quem roda a rota nesta cave + quem me segue.
WBOT_PROT_LONGE = 80        -- ate onde volta para ajudar
WBOT_PROT_PERTO = 9         -- a essa distancia do colega ataca o alvo dele
WBOT_PROT_MAX = 45          -- s no mesmo mob sem ele morrer: segue a rota por WBOT_PROT_FORA
WBOT_PROT_FORA = 20
WBOT_PROT_SEM_ALVO = 2.5    -- s ao lado de quem apanha sem alvo conhecido: procura o mais perto
WBOT_SAUDE_MIN = 50         -- % de vida do pior do time: abaixo disso nao segue para o proximo grupo...
WBOT_SAUDE_OK = 75          -- ... ate chegar aqui
WBOT_SAUDE_LIVRE = 30
-- "Wait for team members" para quem me segue: mais longe que isso = espera
WBOT_COLEIRA = 22
WBOT_COLEIRA_BOSS = 12      -- antes do boss
WBOT_COLEIRA_PARADO = 20    -- s sem chegar mais perto: segue
WBOT_COLEIRA_LONGE = 60     -- v2.256: a mais que isso e atras = da tempo de ele se soltar
WBOT_COLEIRA_PARADO2 = 75
WBOT_COLEIRA_MAX = 240      -- v2.256: s no maximo, com ele andando (a volta da espiral afasta em linha reta)
WBOT_COLEIRA_LIVRE = 15
WBOT_COLEIRA_MANA = 40      -- s esperando quem descansa a mana (v2.246)
WBOT_COLEIRA_DESLIG = 60    -- s esperando quem esta com o bot parado (avisa no chat), uma vez

-- boss da rota selecionado fora do passo dele, com a vida cheia: so conta como luta se as pancadas seguem ha 4 s
function WBOT_ChefeBatendo(agora, R, id)
	local _, _, _, _, _, _, _, _, hp, hpm = WBOT_AlvoInfo()
	if hp and tonumber(hpm) and hp < tonumber(hpm) then return true end
	local B = R.chefeB
	if B == nil or B.id ~= id or agora - B.visto > 8 then B = {id = id, desde = agora}; R.chefeB = B end
	B.visto = agora
	return WBOT_FollowApanhando(agora) and agora - B.desde >= ((WBOT_AlvoDist() or 999) <= WBOT_KILL_COLADO and 1.5 or 4)
end

-- v2.280 (log do Char30 28/12 20:17, Green Robe Master): o boss, puxado antes do passo dele, batia nas fadas e na maga; como
-- nao batia no tank, a rota o largava a cada 3 s ("boss: later") e ele ficou 27 s parado com o time a 5% de vida. Boss da
-- rota (ou mob "do not pull") ja ferido, ou visto perto com alguem do time apanhando sem outro mob conhecido = ja esta em
-- luta: o tank ataca. true = o boss e o meu alvo agora
WBOT_CHEFE_TIME = 3         -- s com o time apanhando (uma pancada antiga vale 2,5 s)
WBOT_CHEFE_PERTO = 400      -- distancia do jogo (20 passos)
WBOT_CHEFE_FOLGA = 8        -- passos
WBOT_CHEFE_VISTO = 8        -- s desde a ultima vez que o vi
function WBOT_ChefeNoTime(agora, R, membros, cena, cc, cx, cy, noPasso)
	local id, nome, _, _, _, _, _, _, hp, hpm = WBOT_AlvoInfo()
	if id and id ~= 0 and hp and hp > 0 and (WBOT_RotaEhChefe(cena, nome) or WBOT_RotaEvita(cena, nome)) then
		if (WBOT_AlvoDist() or 999) <= WBOT_CHEFE_PERTO then
			R.chefeV = {id = id, nome = nome, t = agora, d = WBOT_AlvoDist(), ferido = tonumber(hpm) ~= nil and hp < tonumber(hpm)}
		end
	end
	local V, quem = R.chefeV, nil
	for _, m in ipairs(membros or {}) do
		if m.pos and m.pos[1] == cc and m.apanhando then
			local alvo = WBOT_AlvoDeOutro(m.alvo)
			local dx, dy = cx - m.pos[2], cy - m.pos[3]
			if alvo and (V == nil or alvo ~= V.id) then
				quem = nil      -- o time esta com outro mob: a ajuda normal cuida
				break
			end
			local dm = math.sqrt(dx * dx + dy * dy)
			-- o boss tem de estar mais ou menos onde esta quem apanha (senao e outro mob batendo nele)
			if dm <= 25 and (V == nil or V.d == nil or math.abs(V.d / 20 - dm) <= WBOT_CHEFE_FOLGA) then quem = m.nome end
		end
	end
	local T = R.chefeT
	if quem then
		if T == nil or agora - T.t > 1 then T = {desde = agora}; R.chefeT = T end
		T.t, T.quem = agora, quem
	end
	if V == nil or agora - V.t > WBOT_CHEFE_VISTO then return false end
	-- no passo do boss (noPasso) a luta normal cuida dele ferido
	if not (V.ferido and not noPasso) and not (quem and agora - T.desde >= WBOT_CHEFE_TIME) then return false end
	if WBOT.ignorados then WBOT.ignorados[V.id] = nil end
	if WBOT.rotaLonge then WBOT.rotaLonge[V.id] = nil end
	if not WBOT_AlvoPedir(agora, "time:chefe", WBOT_PRIO_TIME, V.id, 3, "boss " .. tostring(V.nome)) then return false end
	V.t, V.d = agora, WBOT_AlvoDist()
	if R.chefeLog ~= V.id then
		R.chefeLog = V.id
		WBOT_Log(string.format("ROUTE %s is already fighting the team (%s): attacking it", tostring(V.nome), tostring(quem or "hurt")))
	end
	return true
end

function WBOT_CaveTimeTodos(agora, cena, membros)
	local r = {caveTime = true, parados = {}}
	local tem = {}
	for _, m in ipairs(membros or {}) do table.insert(r, m); tem[m.nome] = m end
	local eu = WBOT_CfgNome()
	local soma = eu and WBOT_OrdemSoma(eu)
	-- v2.248: quem segue em cadeia (segue alguem que me segue) tambem conta
	local time = WBOT_KillTime(agora, cena)
	local minha = {}
	if soma then minha[soma] = true end
	for _ = 1, 4 do
		for _, m in ipairs(time) do
			local s = WBOT_OrdemCampo(m.nome, 22)
			if s and minha[s] then minha[WBOT_OrdemSoma(m.nome)] = true end
		end
	end
	for _, m in ipairs(time) do
		if minha[WBOT_OrdemCampo(m.nome, 22) or "-"] and not WBOT_MembroFora(agora, m.nome) then
			if WBOT_OrdemCampo(m.nome, 21) == 1 then
				local x = tem[m.nome]
				if x == nil then x = m; table.insert(r, m) end
				x.segue = true
			else
				m.parado = true
				table.insert(r.parados, m)
			end
		end
	end
	return r
end

-- true = fica/anda ate o colega, false = a caca luta, nil = segue a rota
function WBOT_CaveProtegeTime(agora, R, membros, cena, cc, cx, cy, vivo, boss)
	local melhor = nil
	for _, m in ipairs(membros) do
		local alvo = WBOT_AlvoDeOutro(m.alvo)
		if m.pos and m.pos[1] == cc and (alvo or m.apanhando) and (R.protFora or 0) <= agora then
			local dx, dy = cx - m.pos[2], cy - m.pos[3]
			local d = math.sqrt(dx * dx + dy * dy)
			if d <= WBOT_PROT_LONGE and (melhor == nil or (alvo and not melhor.alvo) or ((alvo ~= nil) == (melhor.alvo ~= nil) and d < melhor.d)) then
				melhor = {nome = m.nome, alvo = alvo, d = d, pos = m.pos}
			end
		end
	end
	if melhor then
		local P = R.prot
		if P == nil or agora - P.visto > 3 or (melhor.alvo and P.alvo and P.alvo ~= melhor.alvo) then
			P = {desde = agora, alvo = melhor.alvo}
			R.prot = P
			WBOT_Log(string.format("ROUTE team: %s in combat (%.0f away, target %s), helping", tostring(melhor.nome), melhor.d, tostring(melhor.alvo)))
		end
		P.visto = agora
		P.alvo = P.alvo or melhor.alvo
		if agora - P.desde > WBOT_PROT_MAX then
			R.prot, R.protFora = nil, agora + WBOT_PROT_FORA
			WBOT_Log("ROUTE team: helping " .. tostring(melhor.nome) .. " took too long, going on")
			return nil
		end
		R.coleira = nil
		R.alvo = agora
		WBOT.ini = {cc, cx, cy}
		WBOT_Estado("Team: helping " .. tostring(melhor.nome))
		if melhor.d > WBOT_PROT_PERTO then
			P.perto = nil
			if vivo then pcall(WBOT_AlvoSet, 0) end
			WBOT.semCaca = true
			local r = WBOT_AstarIr(agora, "time:ajuda", cc, melhor.pos[2], melhor.pos[3], true)
			if r == "andando" then return true end
			if r == "sem" then
				if WBOT_AstarGrade(cc) ~= nil or melhor.d > WBOT_CTIME_AJUDA then return nil end   -- sem caminho: segue a rota
				if melhor.alvo == nil then WBOT_Perseguir(agora, "time:ajuda", cc, melhor.pos[2], melhor.pos[3]); return true end
			end
		end
		WBOT_IrFim()
		if melhor.alvo then
			WBOT.lutaTime = {id = melhor.alvo, ate = agora + 0.6}
			if WBOT.ignorados then WBOT.ignorados[melhor.alvo] = nil end
			if WBOT.rotaLonge then WBOT.rotaLonge[melhor.alvo] = nil end
			WBOT_AlvoPedir(agora, "time:cave", WBOT_PRIO_TIME, melhor.alvo, 3, "time " .. tostring(melhor.nome))
			WBOT.semCaca = false
			return false
		end
		P.perto = P.perto or agora
		WBOT.semCaca = agora - P.perto < WBOT_PROT_SEM_ALVO
		if WBOT.semCaca then return true end
		return false
	end
	-- ninguem em combate: nao some na frente de quem me segue (loot, cura)
	if vivo or not WBOT_EsperaTimeLigado() then return nil end
	-- v2.243: alguem quase morto (ou morto, com fada viva): nao vai ao proximo grupo assim
	if boss == nil and agora >= (R.saudeLivre or 0) then
		local S = WBOT_TimeSaude(agora, cena)
		local ruim = S.pior and S.pior.pct < (R.saude and WBOT_SAUDE_OK or WBOT_SAUDE_MIN)
		if (ruim or S.morto) and S.fada then
			local H = R.saude
			if H == nil then H = {sobe = agora}; R.saude = H end
			if H.soma == nil or S.soma > H.soma + 1 then H.soma, H.sobe = S.soma, agora end
			if agora - H.sobe <= WBOT_CURA_BOSS_PARADO then
				WBOT.pedeCura = agora
				WBOT.ini = {cc, cx, cy}
				WBOT_IrFim()
				WBOT.semCaca = true
				R.alvo = agora
				WBOT_Estado(S.morto and ("Team: waiting revive of " .. S.morto) or string.format("Team: waiting heal, %s %d%%", S.pior.nome, math.floor(S.pior.pct)))
				WBOT_DescSentar(agora)
				return true
			end
			R.saudeLivre = agora + WBOT_SAUDE_LIVRE
		end
		R.saude = nil
	end
	local lim = boss and WBOT_COLEIRA_BOSS or WBOT_COLEIRA
	local longe = nil
	R.avisado = R.avisado or {}
	local function ve(m)
		if m.pos == nil or m.pos[1] ~= cc or (WBOT_OrdemCampo(m.nome, 20) or 0) == 1 then return end   -- Hold: fica la de proposito
		if m.parado and R.avisado[m.nome] == "seguir" then return end
		local d = math.sqrt((cx - m.pos[2]) * (cx - m.pos[2]) + (cy - m.pos[3]) * (cy - m.pos[3]))
		local mana = WBOT_SinalDe(agora, m.nome) == 3   -- v2.246: descansando a mana: nao vai ao proximo grupo sem ele
		if (mana or d > lim) and (longe == nil or d > longe.d) then longe = {nome = m.nome, d = d, parado = m.parado, mana = mana, x = m.pos[2], y = m.pos[3]} end
	end
	for _, m in ipairs(membros) do if m.segue then R.avisado[m.nome] = nil; ve(m) end end
	for _, m in ipairs(membros.parados or {}) do ve(m) end
	local C = R.coleira
	if longe == nil then
		if C and C.livre == nil then R.coleira = nil end
		return nil
	end
	if C == nil or (C.livre and agora > C.livre) or C.nome ~= longe.nome then
		C = {nome = longe.nome, desde = agora, d = longe.d, ini = agora, x = longe.x, y = longe.y}
		R.coleira = C
		WBOT_Log(string.format("ROUTE team: waiting %s (%.0f behind%s)", tostring(longe.nome), longe.d, longe.parado and ", bot stopped" or ""))
	end
	if C.livre then return nil end
	if longe.d < C.d - 3 then C.d, C.desde = longe.d, agora end
	-- v2.256: longe, mas andando = esta vindo
	if longe.d > WBOT_COLEIRA_LONGE and math.abs(longe.x - C.x) + math.abs(longe.y - C.y) > 6 and agora - C.ini < WBOT_COLEIRA_MAX then
		C.x, C.y, C.desde = longe.x, longe.y, agora
	end
	if longe.parado and R.avisado[longe.nome] == nil then
		R.avisado[longe.nome] = "avisado"
		uiClientMsg("WBOT: " .. tostring(longe.nome) .. " is not coming: the bot is stopped there. Press Start on it.", true)
	end
	if agora - C.desde > (longe.parado and WBOT_COLEIRA_DESLIG or longe.mana and WBOT_COLEIRA_MANA
			or longe.d > WBOT_COLEIRA_LONGE and WBOT_COLEIRA_PARADO2 or WBOT_COLEIRA_PARADO) then
		if longe.parado then R.avisado[longe.nome] = "seguir" end
		C.livre = agora + WBOT_COLEIRA_LIVRE
		WBOT_Log("ROUTE team: " .. tostring(longe.nome) .. " did not come, going on")
		return nil
	end
	WBOT.ini = {cc, cx, cy}
	WBOT_IrFim()
	WBOT.semCaca = true
	R.alvo = agora
	WBOT_Estado(string.format("%sTeam: waiting %s (%d behind%s)", boss and ("Before " .. tostring(boss) .. ": ") or "", tostring(longe.nome),
		math.floor(longe.d), longe.parado and ", bot stopped" or longe.mana and ", resting mana" or ""))
	return true
end
