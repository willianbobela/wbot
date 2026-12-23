-- 05_terreno: distancia ANDANDO nos mapas abertos (v2.226).
-- Usuario: "mandou pra area de HH, pra ir na cave de SC andando". O planejador de viagem media tudo em linha reta: a
-- Transport Fay West Suburb (75) parecia a 289 da Snake Cave, mas ha uma montanha no meio; a certa e a The Wounded
-- Camp (55), a 492 andando. WBOT_TERRENO (dados, ferramentas/evtool/wbot_terreno.py) = grafo grosseiro do chao livre.

WBOT_TERR_MEMO = 12        -- quantas contas prontas guardar
WBOT_TERR_PERTO = 40       -- ate aqui vale a linha reta

-- le a cena uma vez: {lado, X, Y, V (vizinhos), Q (quadrados)}
function WBOT_TerrCena(c)
	if WBOT_TERRENO == nil or WBOT_TERRENO[c] == nil then return nil end
	WBOT.terr = WBOT.terr or {}
	if WBOT.terr[c] then return WBOT.terr[c] end
	local T = WBOT_TERRENO[c]
	local X, Y, V, Q = {}, {}, {}, {}
	local n = 0
	for _, bloco in ipairs(T[2]) do
		for x, y, viz in WBOT_Itera(bloco, "(%-?%d+),(%-?%d+):([%d,]*);") do
			n = n + 1
			X[n], Y[n] = tonumber(x), tonumber(y)
			V[n] = V[n] or {}
			for k in WBOT_Itera(viz, "%d+") do
				local m = n + tonumber(k)
				V[m] = V[m] or {}
				table.insert(V[n], m)
				table.insert(V[m], n)
			end
		end
	end
	for _, bloco in ipairs(T[3]) do
		for q, no, mapa in WBOT_Itera(bloco, "(%-?%d+,%-?%d+)=(%d+):(%w*);") do
			Q[q] = {tonumber(no), mapa}
		end
	end
	WBOT.terr[c] = {lado = T[1], X = X, Y = Y, V = V, Q = Q, memo = {}, ordem = {}}
	return WBOT.terr[c]
end

-- no do chao em (x,y); em cima de bloqueio (NPC, beira) = o mais perto. nil = longe de qualquer chao conhecido
function WBOT_TerrNo(G, x, y)
	local passo = G.lado / 8
	local function em(px, py)
		local cx, cy = math.floor(px / G.lado), math.floor(py / G.lado)
		local q = G.Q[cx .. "," .. cy]
		if q == nil then return nil end
		if q[2] == "" then return q[1] end
		local i = math.floor((py - cy * G.lado) / passo) * 8 + math.floor((px - cx * G.lado) / passo) + 1
		local b = string.byte(q[2], i)
		if b == nil or b < 97 then return nil end
		return q[1] + b - 97
	end
	for r = 0, 5 do
		local melhor, md
		for i = -r, r do
			for j = -r, r do
				if i == -r or i == r or j == -r or j == r then
					local no = em(x + i * passo, y + j * passo)
					local d = i * i + j * j
					if no and (md == nil or d < md) then melhor, md = no, d end
				end
			end
		end
		if melhor then return melhor end
	end
	return nil
end

-- distancias do no "ini" a todos (Dijkstra com fila em arvore); guarda as ultimas WBOT_TERR_MEMO contas
function WBOT_TerrConta(G, ini)
	if G.memo[ini] then return G.memo[ini] end
	local X, Y, V = G.X, G.Y, G.V
	local D, feito = {[ini] = 0}, {}
	local hd, hn, n = {0}, {ini}, 1
	while n > 0 do
		local a, d = hn[1], hd[1]
		local ud, un = hd[n], hn[n]
		n = n - 1
		local i = 1
		while n > 0 do
			local j = i * 2
			if j > n then break end
			if j < n and hd[j + 1] < hd[j] then j = j + 1 end
			if hd[j] >= ud then break end
			hd[i], hn[i] = hd[j], hn[j]
			i = j
		end
		if n > 0 then hd[i], hn[i] = ud, un end
		if not feito[a] then
			feito[a] = true
			local xa, ya = X[a], Y[a]
			for _, b in ipairs(V[a]) do
				if not feito[b] then
					local e = d + math.sqrt((xa - X[b]) * (xa - X[b]) + (ya - Y[b]) * (ya - Y[b]))
					if D[b] == nil or e < D[b] then
						D[b] = e
						n = n + 1
						local k = n
						while k > 1 do
							local p = math.floor(k / 2)
							if hd[p] <= e then break end
							hd[k], hn[k] = hd[p], hn[p]
							k = p
						end
						hd[k], hn[k] = e, b
					end
				end
			end
		end
	end
	G.memo[ini] = D
	table.insert(G.ordem, ini)
	if table.getn(G.ordem) > WBOT_TERR_MEMO then
		G.memo[G.ordem[1]] = nil
		table.remove(G.ordem, 1)
	end
	return D
end

-- distancia andando de (x1,y1) a (x2,y2) no mapa c. A conta parte do 1o ponto (que e guardada).
-- Sem dados do mapa ou do lugar = linha reta. 2o retorno false = nao se chega la andando.
function WBOT_DistAndando(c, x1, y1, x2, y2)
	local reta = math.sqrt((x1 - x2) * (x1 - x2) + (y1 - y2) * (y1 - y2))
	if reta <= WBOT_TERR_PERTO then return reta, true end
	local G = WBOT_TerrCena(c)
	if G == nil then return reta, true end
	local a, b = WBOT_TerrNo(G, x1, y1), WBOT_TerrNo(G, x2, y2)
	if a == nil or b == nil or a == b then return reta, true end
	local d = WBOT_TerrConta(G, a)[b]
	if d == nil then return reta + WBOT_FOLLOW_K_MAPA, false end
	return math.max(reta, d), true
end

-- entre duas estacoes de teleporte do mesmo mapa (tabela pronta)
function WBOT_DistEstacoes(a, b)
	local ea, eb = WBOT_ESTACOES[a], WBOT_ESTACOES[b]
	local t = WBOT_TERRENO_EST and WBOT_TERRENO_EST[ea[1]]
	local reta = math.sqrt((ea[2] - eb[2]) * (ea[2] - eb[2]) + (ea[3] - eb[3]) * (ea[3] - eb[3]))
	if t == nil then return reta end
	return t[math.min(a, b) .. ":" .. math.max(a, b)] or (reta + WBOT_FOLLOW_K_MAPA)
end
