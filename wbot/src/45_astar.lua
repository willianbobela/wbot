-- WBOT modulo 45_astar: A* sobre o mapa de bloqueio da cave (v2.212; por enquanto a Snake Cave).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- WBOT_ASTAR_GRADE[cena] (src/dados, gerada do .blb) = onde se pode andar. WBOT_AstarIr(agora, fonte, cena, x, y) acha
-- o caminho e leva o personagem trecho a trecho (retas livres, o que o uiWorldMap_AutoWalk consegue andar).
-- A busca e feita em fatias (WBOT_ASTAR_FATIA nos por quadro) para nao travar o jogo.
WBOT_ASTAR_FATIA = 1500
WBOT_ASTAR_CHEGOU = 1.5      -- distancia que conta como "no ponto"
WBOT_ASTAR_TRECHO = 40       -- trecho reto maximo
WBOT_ASTAR_PARADO = 2        -- s sem sair do lugar = preso
WBOT_ASTAR_TENTAR = 5        -- vezes preso no mesmo lugar antes de desistir
WBOT_ASTAR_BLOQ = 20         -- s sem tentar o A* depois de desistir
WBOT_ASTAR_PUNE = 200        -- custo extra de porta fechada / lugar onde fiquei preso
WBOT_ASTAR_PUNE_T = 60       -- s que o lugar onde fiquei preso continua caro
WBOT_ASTAR_CUSTO = {b = 3, c = 1.5, d = 1}   -- encostado na parede custa mais
WBOT_ASTAR_G = {}            -- grades ja abertas

function WBOT_AstarLigado() return WBOT_GetCfg("WBotAstar") ~= "0" end

-- grade aberta: {x0, y0, w, h, c = {[indice] = custo}}; nil = cave sem grade
function WBOT_AstarGrade(cena)
	local d = cena and WBOT_ASTAR_GRADE and WBOT_ASTAR_GRADE[cena]
	if d == nil then return nil end
	local G = WBOT_ASTAR_G[cena]
	if G then return G end
	G = {x0 = d[1], y0 = d[2], w = d[3], h = d[4], c = {}, portas = d[6] or {}, pune = {}}
	local i = 0
	for _, linha in ipairs(d[5]) do
		for letra, n in string.gfind(linha, "(%a)(%d+)") do
			local custo = WBOT_ASTAR_CUSTO[letra]
			n = tonumber(n)
			if custo then for k = i + 1, i + n do G.c[k] = custo end end
			i = i + n
		end
	end
	WBOT_ASTAR_G[cena] = G
	return G
end

function WBOT_AstarIdx(G, x, y)
	local gx, gy = math.floor(x + 0.5) - G.x0, math.floor(y + 0.5) - G.y0
	if gx < 0 or gy < 0 or gx >= G.w or gy >= G.h then return nil end
	return gy * G.w + gx + 1
end

function WBOT_AstarXY(G, i)
	local gx = math.mod(i - 1, G.w)
	return G.x0 + gx, G.y0 + (i - 1 - gx) / G.w
end

-- celula livre mais perto (ate 8)
function WBOT_AstarLivre(G, x, y)
	local i = WBOT_AstarIdx(G, x, y)
	if i and G.c[i] then return i end
	for r = 1, 8 do
		local mi, md
		for dx = -r, r do
			for dy = -r, r do
				if math.abs(dx) == r or math.abs(dy) == r then
					local k = WBOT_AstarIdx(G, x + dx, y + dy)
					local d = dx * dx + dy * dy
					if k and G.c[k] and (md == nil or d < md) then mi, md = k, d end
				end
			end
		end
		if mi then return mi end
	end
	return nil
end

-- a reta entre dois lugares e livre? maxc = custo maximo aceito por celula (1.5 = longe da parede; 3 = pode encostar)
function WBOT_AstarReta(G, ax, ay, bx, by, maxc)
	local dx, dy = bx - ax, by - ay
	local n = math.ceil(math.sqrt(dx * dx + dy * dy) * 2)
	for k = 0, n do
		local t = n > 0 and k / n or 0
		local i = WBOT_AstarIdx(G, ax + dx * t, ay + dy * t)
		local c = i and G.c[i]
		if c == nil or c > maxc or (G.extra and G.extra[i]) then return false end
	end
	return true
end

-- custo extra: portas (NPC) que ainda estao la e lugares onde fiquei preso
-- true = ha parede em linha reta entre os dois (so em cave com grade)
function WBOT_AstarParede(cena, ax, ay, bx, by)
	local G = WBOT_AstarGrade(cena)
	local a, b = G and ax and WBOT_AstarLivre(G, ax, ay), G and WBOT_AstarLivre(G, bx, by)
	if not a or not b then return false end
	ax, ay = WBOT_AstarXY(G, a)
	bx, by = WBOT_AstarXY(G, b)
	return not WBOT_AstarReta(G, ax, ay, bx, by, 99)
end

function WBOT_AstarExtra(agora, G)
	local e, tem = {}, false
	local function marca(x, y, r)
		for dx = -r, r do
			for dy = -r, r do
				local k = WBOT_AstarIdx(G, x + dx, y + dy)
				if k then e[k] = WBOT_ASTAR_PUNE; tem = true end
			end
		end
	end
	for _, p in ipairs(G.portas) do
		if table.getn(WBOT_RotaObjs(p[1])) > 0 then marca(p[3], p[4], 5) end
	end
	local vivos = {}
	for _, p in ipairs(G.pune) do
		if agora < p[3] then table.insert(vivos, p); marca(p[1], p[2], p[4]) end
	end
	G.pune = vivos
	G.extra = tem and e or nil
end

-- comeca uma busca; nil = sem celula livre perto de um dos dois
function WBOT_AstarBusca(agora, cena, ax, ay, bx, by)
	local G = WBOT_AstarGrade(cena)
	if G == nil then return nil end
	WBOT_AstarExtra(agora, G)
	local ini, fim = WBOT_AstarLivre(G, ax, ay), WBOT_AstarLivre(G, bx, by)
	if ini == nil or fim == nil then return nil end
	local fx, fy = WBOT_AstarXY(G, fim)
	return {G = G, cena = cena, ini = ini, fim = fim, fx = fx, fy = fy, x = bx, y = by,
		g = {[ini] = 0}, ant = {}, feito = {}, hn = 1, hi = {ini}, hf = {0}, nos = 0}
end

-- avanca a busca ate "n" nos; devolve nil (continua), false (sem caminho) ou a lista de indices do caminho
function WBOT_AstarPasso(B, n)
	local G, g, ant, feito, hi, hf = B.G, B.g, B.ant, B.feito, B.hi, B.hf
	local custo, extra, w, x0, y0 = G.c, G.extra, G.w, G.x0, G.y0
	local fgx, fgy = B.fx - x0, B.fy - y0
	local hn = B.hn
	local mod, abs = math.mod, math.abs
	while n > 0 do
		if hn == 0 then B.hn = 0 return false end
		-- tira o menor F do monte
		local i = hi[1]
		local ui, uf = hi[hn], hf[hn]
		hi[hn], hf[hn] = nil, nil
		hn = hn - 1
		if hn > 0 then
			local p = 1
			while true do
				local f = p * 2
				if f > hn then break end
				if f < hn and hf[f + 1] < hf[f] then f = f + 1 end
				if hf[f] >= uf then break end
				hi[p], hf[p] = hi[f], hf[f]
				p = f
			end
			hi[p], hf[p] = ui, uf
		end
		if not feito[i] then
			feito[i] = true
			n = n - 1
			B.nos = B.nos + 1
			if i == B.fim then
				B.hn = hn
				local inv, c = {}, i
				while c do table.insert(inv, c); c = ant[c] end
				local cam, k = {}, table.getn(inv)
				while k > 0 do table.insert(cam, inv[k]); k = k - 1 end
				return cam
			end
			local gx = mod(i - 1, w)
			local gy = (i - 1 - gx) / w
			local gi = g[i]
			for dx = -1, 1 do
				local nx = gx + dx
				if nx >= 0 and nx < w then
					for dy = -1, 1 do
						local j = i + dy * w + dx
						local c = custo[j]
						if c and not feito[j] and (dx == 0 or dy == 0 or (custo[i + dx] and custo[i + dy * w])) then
							if extra and extra[j] then c = c + extra[j] end
							local ng = gi + ((dx == 0 or dy == 0) and c or c * 1.414)
							local velho = g[j]
							if velho == nil or ng < velho then
								g[j], ant[j] = ng, i
								local ax, ay = abs(nx - fgx), abs(gy + dy - fgy)
								local f = ng + (ax > ay and ax + 0.414 * ay or ay + 0.414 * ax)
								hn = hn + 1
								local p = hn
								while p > 1 do
									local pai = math.floor(p / 2)
									if hf[pai] <= f then break end
									hi[p], hf[p] = hi[pai], hf[pai]
									p = pai
								end
								hi[p], hf[p] = j, f
							end
						end
					end
				end
			end
		end
	end
	B.hn = hn
	return nil
end

-- caminho celula a celula -> pontos ligados por retas livres (so encosta na parede onde o caminho ja encosta)
function WBOT_AstarCortar(G, cam)
	local n = table.getn(cam)
	local pts, a = {}, 1
	local function xy(k) local x, y = WBOT_AstarXY(G, cam[k]); return x, y end
	while a < n do
		local ax, ay = xy(a)
		local melhor, maxc = a + 1, G.c[cam[a]]
		for b = a + 1, n do
			local c = G.c[cam[b]]
			if c > maxc then maxc = c end
			local bx, by = xy(b)
			local dx, dy = bx - ax, by - ay
			if dx * dx + dy * dy > WBOT_ASTAR_TRECHO * WBOT_ASTAR_TRECHO then break end
			if WBOT_AstarReta(G, ax, ay, bx, by, math.max(maxc, 1.5)) then melhor = b end
		end
		local bx, by = xy(melhor)
		table.insert(pts, {bx, by})
		a = melhor
	end
	return pts
end

-- roda a busca pendente (OnUpdate, todo quadro)
function WBOT_AstarTick()
	local S = WBOT.astar
	local B = S and S.busca
	if B == nil then return end
	local r = WBOT_AstarPasso(B, WBOT_ASTAR_FATIA)
	if r == nil then return end
	S.busca = nil
	if r == false then
		S.falhou = "no way"
		return
	end
	S.pts = WBOT_AstarCortar(B.G, r)
	S.k, S.pediu, S.dx, S.dy = 1, nil, B.x, B.y
	S.parT = nil
	local soma = 0
	for k = 2, table.getn(r) do
		local ax, ay = WBOT_AstarXY(B.G, r[k - 1])
		local bx, by = WBOT_AstarXY(B.G, r[k])
		soma = soma + math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay))
	end
	S.compr = soma
	if S.ini == nil then S.ini = WBOT_Agora() end
	if S.logX == nil or math.abs(S.logX - B.x) + math.abs(S.logY - B.y) > 15 or S.presos > 0 then
		S.logX, S.logY = B.x, B.y
		WBOT_Log(string.format("ASTAR %s: path to %d,%d = %d long, %d points (%d cells searched)", S.fonte, B.x, B.y,
			soma, table.getn(S.pts), B.nos))
	end
end

-- "sem" = nao da (sem grade, desligado, ou desistiu ha pouco): quem chama usa o jeito antigo;
-- "andando" = calculando ou no caminho; "chegou" = no destino
function WBOT_AstarIr(agora, fonte, cena, x, y, sempre)
	local c, mx, my = WBOT_Posicao()
	if c == nil or c ~= cena or x == nil or not (sempre or WBOT_AstarLigado()) then return "sem" end
	local G = WBOT_AstarGrade(cena)
	if G == nil then return "sem" end
	local S = WBOT.astar
	if S and (S.fonte ~= fonte or S.cena ~= cena or agora - S.visto > 3) then S = nil end
	if S == nil then
		S = {fonte = fonte, cena = cena, presos = 0, k = 1, visto = agora}
		WBOT.astar = S
	end
	S.visto = agora
	if S.bloqAte then
		if agora < S.bloqAte then return "sem" end
		S.bloqAte, S.presos, S.pts = nil, 0, nil
	end
	local dd = math.sqrt((x - mx) * (x - mx) + (y - my) * (y - my))
	if dd <= WBOT_ASTAR_CHEGOU then return "chegou" end
	local function desiste(motivo)
		S.bloqAte, S.busca, S.motivo = agora + WBOT_ASTAR_BLOQ, nil, motivo
		WBOT_Log(string.format("ASTAR %s: gave up at %d,%d going to %d,%d: %s", fonte, mx, my, x, y, motivo))
		return "sem"
	end
	if S.falhou then
		local m = S.falhou
		S.falhou = nil
		return desiste(m)
	end
	-- caminho novo: o primeiro, ou o destino mudou (quem segue: ele andou)
	local mudou = S.dx and math.abs(S.dx - x) + math.abs(S.dy - y) > math.max(2, dd * 0.15)
	if S.busca == nil and (S.pts == nil or mudou) then
		S.busca = WBOT_AstarBusca(agora, cena, mx, my, x, y)
		if S.busca == nil then return desiste("no free cell near") end
		if S.pts == nil then return "andando" end
	end
	if S.pts == nil then return "andando" end
	local n = table.getn(S.pts)
	-- ponto alcancado, ou ja vejo o seguinte em linha reta livre: passa adiante (anda sem parar em cada quina)
	while S.k < n do
		local p, q = S.pts[S.k], S.pts[S.k + 1]
		local d = math.sqrt((p[1] - mx) * (p[1] - mx) + (p[2] - my) * (p[2] - my))
		if d <= WBOT_ASTAR_CHEGOU or (d <= 8 and WBOT_AstarReta(G, mx, my, q[1], q[2], 1.5)) then
			S.k = S.k + 1
		else
			break
		end
	end
	local p = S.pts[S.k]
	if p == nil then S.pts = nil return "chegou" end
	if S.k == n and math.abs(p[1] - mx) + math.abs(p[2] - my) <= 1.5 and not mudou then return "chegou" end
	-- preso?
	if S.parT == nil or math.abs(mx - S.parX) + math.abs(my - S.parY) > 1 then
		S.parT, S.parX, S.parY = agora, mx, my
	elseif agora - S.parT >= WBOT_ASTAR_PARADO then
		S.parT, S.pediu = agora, nil
		S.presos = S.presos + 1
		if S.presX == nil or math.abs(mx - S.presX) + math.abs(my - S.presY) > 25 then
			S.presos, S.presX, S.presY = 1, mx, my      -- outro lugar: recomeca a conta
		end
		if S.presos > WBOT_ASTAR_TENTAR then return desiste("stuck " .. S.presos .. " times") end
		if S.presos >= 2 then            -- 1a vez so pede de novo; depois o lugar a frente fica caro (raio 2, 4, 8, 16)
			local d = math.max(1, math.sqrt((p[1] - mx) * (p[1] - mx) + (p[2] - my) * (p[2] - my)))
			table.insert(G.pune, {mx + (p[1] - mx) / d * 2.5, my + (p[2] - my) / d * 2.5, agora + WBOT_ASTAR_PUNE_T,
				math.min(16, math.pow(2, S.presos - 1))})
			S.busca = WBOT_AstarBusca(agora, cena, mx, my, x, y)
			S.recalc = (S.recalc or 0) + 1
			WBOT_Log(string.format("ASTAR %s: stuck at %d,%d going to %d,%d: new path", fonte, mx, my, p[1], p[2]))
			return "andando"
		end
	end
	if S.pediu ~= S.k then
		S.pediu = S.k
		pcall(WBOT_Andar, fonte, cena, p[1], p[2])
	end
	return "andando"
end

-- ===== comandos de teste =====
-- "-wir x y" anda ate a coordenada na cave atual pelo A* (bot ligado ou nao; nao luta no caminho); "-wir" para.
-- "-wastar" liga/desliga o A* no Follow e na Fay.
function WBOT_AstarComando(msg)
	if msg == "-wastar" then
		local liga = not WBOT_AstarLigado()
		WBOT_SetCfg("WBotAstar", liga and "1" or "0")
		WBOT.astar = nil
		uiClientMsg("WBOT: A* path in caves " .. (liga and "ON" or "OFF") .. ".", true)
		return true
	end
	if msg == "-wir" then
		uiClientMsg(WBOT.wir and "WBOT: walk stopped." or "WBOT: type -wir x y (example: -wir 117 -139).", true)
		WBOT_AstarParar()
		return true
	end
	local _, _, x, y = string.find(msg or "", "^%-wir%s+%[?(%-?%d+)[%s,;]+(%-?%d+)%]?%s*$")
	if x == nil then return false end
	x, y = tonumber(x), tonumber(y)
	local c, mx, my = WBOT_Posicao()
	if WBOT_AstarGrade(c) == nil then
		uiClientMsg("WBOT: -wir works only inside Snake Cave for now.", true)
	elseif not WBOT_AstarLigado() then
		uiClientMsg("WBOT: the A* is OFF (type -wastar).", true)
	elseif WBOT_AstarLivre(WBOT_AstarGrade(c), x, y) == nil then
		uiClientMsg(string.format("WBOT: %d,%d is inside a wall.", x, y), true)
	else
		WBOT.astar = nil
		WBOT.wir = {c = c, x = x, y = y, t = WBOT_Agora()}
		uiClientMsg(string.format("WBOT: walking to %d,%d (type -wir to stop).", x, y), true)
		WBOT_Log(string.format("ASTAR test: from %d,%d to %d,%d", mx, my, x, y))
	end
	return true
end

function WBOT_AstarParar()
	if WBOT.wir == nil then return end
	WBOT.wir = nil
	local c, x, y = WBOT_Posicao()
	if c then pcall(WBOT_Andar, "wir", c, x, y) end
end

-- o teste em andamento (OnUpdate)
function WBOT_AstarTeste(agora)
	local W = WBOT.wir
	if W == nil or agora < (W.prox or 0) then return end
	W.prox = agora + 0.1
	if uiUserIsDead() == true then WBOT.wir = nil return end
	local r = WBOT_AstarIr(agora, "wir", W.c, W.x, W.y)
	local S = WBOT.astar
	if r == "andando" then
		if S and S.pts and not W.disse then
			W.disse = true
			uiClientMsg(string.format("WBOT: path found: %d long, %d points.", S.compr or 0, table.getn(S.pts)), true)
		end
		return
	end
	local txt
	if r == "chegou" then
		txt = string.format("arrived in %d s, %d recalculation(s)", agora - W.t, S and S.recalc or 0)
	else
		local _, mx, my = WBOT_Posicao()
		txt = string.format("could not get there (%s), stopped at %s,%s", S and S.motivo or "left the cave", tostring(mx), tostring(my))
	end
	WBOT.wir = nil
	uiClientMsg("WBOT: " .. txt .. ".", true)
	WBOT_Log("ASTAR test: " .. txt)
end
