-- WBOT modulo 73_grank: aba Guilds (v3.27): ranking de atividade das guilds.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)
--
-- Pedido do usuario (01/01, com prints da Ranking List > Guild): o jogo so mostra a Prosperity total; quem esta ativo e
-- quem CRESCE. Todo WBOT carregado (ligado ou nao) pede a tabela do jogo (uiRankUpdateGuildRank, a mesma da janela
-- Ranking List) 1 vez por hora, um client so por mundo, e guarda em <pasta ui>/wbot_grank@<mundo>.txt:
--   T<TAB>hora (os.time)
--   G<TAB>guild<TAB>level<TAB>prosperity<TAB>leader
--   E
-- A aba compara a ultima leitura com a mais perto de 1 / 3 / 7 dias atras (ou a primeira) e ordena pelo ganho.
WBOT_GR_CADA = 3600        -- s entre leituras
WBOT_GR_MIN = 60           -- s no minimo entre pedidos do botao "Update now"
WBOT_GR_LINHAS = 15
WBOT_GR_INTEIRO = 7        -- dias guardados leitura por leitura; antes disso, uma por dia
WBOT_GR_MAX = 400          -- leituras no arquivo
WBOT_GR_PER = {1, 3, 7, 0}
WBOT_GR_COLS = {"N", "G", "L", "P", "D", "M", "U", "C"}

-- arquivo deste mundo; nil = mundo ainda desconhecido (client oficial): nao mistura mundos
function WBOT_GRankArq()
	if WBOT_CFG_DIR == nil then return nil end
	WBOT_MundoAchar()
	local w = WLOGIN_MUNDO_ATUAL
	if w ~= nil and w ~= "" then return WBOT_CFG_DIR .. "wbot_grank@" .. WBOT_MundoChave(w) .. ".txt" end
	if WBOT_FORM_OBJ ~= nil then return nil end
	return WBOT_CFG_DIR .. "wbot_grank.txt"
end

-- {{t = hora, g = {{nome, level, pontos, lider}}}} em ordem de hora; so leituras completas
function WBOT_GRankLer(arq)
	local L = {}
	if arq == nil or io == nil or io.open == nil then return L end
	local ok, f = pcall(io.open, arq, "r")
	if not ok or f == nil then return L end
	local a
	for linha in f:lines() do
		local l = string.gsub(linha, "\r$", "")
		local _, _, t = string.find(l, "^T\t(%d+)")
		if t then
			a = {t = tonumber(t), g = {}}
		elseif l == "E" then
			if a and a.g[1] then table.insert(L, a) end
			a = nil
		elseif a then
			local _, _, n, lv, p, c = string.find(l, "^G\t([^\t]+)\t(%d+)\t(%d+)\t?(.*)$")
			if n then table.insert(a.g, {n, tonumber(lv), tonumber(p), c}) end
		end
	end
	f:close()
	table.sort(L, function(x, y) return x.t < y.t end)
	return L
end

function WBOT_GRankGravar(arq, L)
	local agora, t, dia, n = os.time(), {}, nil, table.getn(L)
	for i, s in ipairs(L) do
		local velha = agora - s.t > WBOT_GR_INTEIRO * 86400
		local d = os.date("%Y%m%d", s.t)
		if n - i < WBOT_GR_MAX and (not velha or d ~= dia) then
			table.insert(t, "T\t" .. s.t)
			for _, g in ipairs(s.g) do table.insert(t, "G\t" .. g[1] .. "\t" .. g[2] .. "\t" .. g[3] .. "\t" .. g[4]) end
			table.insert(t, "E")
		end
		dia = d
	end
	local tmp = arq .. "." .. string.gsub(tostring(WBOT_CfgNome() or "x"), "[^%w]", "_") .. ".tmp"
	local ok, f = pcall(io.open, tmp, "w")
	if not ok or f == nil then return false end
	f:write(table.concat(t, "\n") .. "\n")
	f:close()
	pcall(os.remove, arq)
	local ok2, r = pcall(os.rename, tmp, arq)
	return ok2 and r and true or false
end

-- tabela do jogo agora; nil = ainda nao veio
function WBOT_GRankJogo()
	if uiRankGetGuildRankData == nil then return nil end
	local ok, d = pcall(uiRankGetGuildRankData)
	if not ok or type(d) ~= "table" or type(d.List) ~= "table" then return nil end
	local g = {}
	for _, v in ipairs(d.List) do
		local n, p = string.gsub(tostring(v.Name or ""), "[\t\r\n]", " "), tonumber(v.Point)
		if n ~= "" and p then
			table.insert(g, {n, math.floor(tonumber(v.Level) or 0), math.floor(p), (string.gsub(tostring(v.Leader or ""), "[\t\r\n]", " "))})
		end
	end
	return g[1] and g or nil
end

-- junta a leitura nova no arquivo. false = nao gravou
function WBOT_GRankJuntar(g, manual)
	local arq = WBOT_GRankArq()
	if arq == nil then return false end
	local L = WBOT_GRankLer(arq)
	local u = L[table.getn(L)]
	local agora = os.time()
	if u then
		if agora - u.t < (manual and 30 or 600) then return false end   -- outro client acabou de ler
		-- nenhuma guild em comum com a leitura anterior = tabela de outro mundo
		local tem, comum = {}, false
		for _, v in ipairs(u.g) do tem[v[1]] = true end
		for _, v in ipairs(g) do comum = comum or tem[v[1]] end
		if not comum then
			WBOT_Log("LOAD guild rank: no guild in common with the last reading, not saved")
			return false
		end
	end
	table.insert(L, {t = agora, g = g})
	return WBOT_GRankGravar(arq, L)
end

function WBOT_GRankPedir(manual)
	local G = WBOT.grank or {}
	WBOT.grank = G
	if uiRankUpdateGuildRank == nil then return false end
	G.pedido, G.ev, G.manual = WBOT.relogio, nil, manual
	G.ultPedido = WBOT.relogio
	return pcall(uiRankUpdateGuildRank)
end

-- resposta do servidor (RefreshRankResult no widget do tick)
function WBOT_GRankEvento()
	local G = WBOT.grank
	if G and G.pedido then G.ev = WBOT.relogio end
end

-- botao Update now
function WBOT_GRankClique()
	local G = WBOT.grank or {}
	WBOT.grank = G
	if uiRankUpdateGuildRank == nil then G.msg = "This client has no guild ranking."
	elseif WBOT_GRankArq() == nil then G.msg = "World not known yet: open WBOT.bat and try again."
	elseif G.ultPedido and WBOT.relogio - G.ultPedido < WBOT_GR_MIN then
		G.msg = "Wait " .. math.ceil(WBOT_GR_MIN - WBOT.relogio + G.ultPedido) .. " s to ask again."
	else
		G.msg = "Asking the server..."
		WBOT_GRankPedir(true)
	end
	WBOT_GRankDesenhar()
end

-- chamado 1 vez por segundo (90_tick), bot ligado ou nao
function WBOT_GRankTick(r)
	local G = WBOT.grank or {}
	WBOT.grank = G
	if os == nil or os.time == nil or uiRankUpdateGuildRank == nil then return end
	if G.pedido then
		local g = G.ev and r - G.ev >= 0.5 and WBOT_GRankJogo()
		if g then
			local novo = WBOT_GRankJuntar(g, G.manual)
			if G.manual then G.msg = novo and "Updated." or "Nothing new: read a moment ago." end
			G.pedido, G.ev, G.lido = nil, nil, nil
		elseif r - G.pedido > 15 then
			if G.manual then G.msg = "The server did not answer. Try again later." end
			G.pedido, G.ev = nil, nil
			G.olha = r + 600
		end
	elseif WBOT_CfgNome() and r >= (G.olha or 30) then
		-- cada client olha o arquivo; passou da hora, espera um tempo sorteado e olha de novo: um so pergunta
		local L = WBOT_GRankLer(WBOT_GRankArq())
		local u = L[table.getn(L)]
		if WBOT_GRankArq() == nil then
			G.olha = r + 30
		elseif u and os.time() - u.t < WBOT_GR_CADA then
			G.olha, G.sorteado = r + math.min(600, WBOT_GR_CADA - (os.time() - u.t) + 1), nil
		elseif not G.sorteado then
			G.sorteado = true
			G.olha = r + math.random(1, 90)
		else
			G.sorteado = nil
			G.olha = r + 60
			WBOT_GRankPedir(false)
		end
	end
	if WBOT.pagina == "grank" and r >= (G.redesenha or 0) then
		G.redesenha = r + 5
		WBOT_GRankDesenhar()
	elseif WBOT.pagina == "grank" and G.msgVista ~= G.msg then
		WBOT_GRankDesenhar()
	end
end

-- {de, ate, lista = {{nome, level, pontos, ganho, pordia, parada desde, lider, nova}}}; dias 0 = desde a primeira leitura
function WBOT_GRankCalc(L, dias)
	local n = table.getn(L)
	local u = L[n]
	if u == nil then return nil end
	local b = L[1]
	if dias > 0 then
		local alvo, md = u.t - dias * 86400, nil
		for i = 1, n - 1 do
			local d = math.abs(L[i].t - alvo)
			if md == nil or d <= md then b, md = L[i], d end
		end
	end
	local antes = {}
	for _, v in ipairs(b.g) do antes[v[1]] = v[3] end
	local R = {de = b.t, ate = u.t, lista = {}}
	local d = (u.t - b.t) / 86400
	for _, v in ipairs(u.g) do
		-- ultima vez que a prosperity subiu: entre a leitura com o valor de hoje e a anterior a ela
		local cresceu, antesT, atual, visto = nil, nil, v[3], nil
		for i = n - 1, 1, -1 do
			local p
			for _, x in ipairs(L[i].g) do if x[1] == v[1] then p = x[3] end end
			if p == nil then break end
			visto = L[i].t
			if p < atual then cresceu, antesT = L[i + 1].t, L[i].t break end
			atual = p
		end
		local a = antes[v[1]]
		local g = a and v[3] - a or (b ~= u and v[3] or 0)
		table.insert(R.lista, {nome = v[1], nivel = v[2], pontos = v[3], lider = v[4], ganho = g,
			dia = d >= 0.04 and math.floor(g / d + 0.5) or nil, cresceu = cresceu, antesT = antesT, desde = visto or u.t, nova = a == nil and b ~= u})
	end
	table.sort(R.lista, function(x, y)
		if x.ganho ~= y.ganho then return x.ganho > y.ganho end
		if x.pontos ~= y.pontos then return x.pontos > y.pontos end
		return x.nome < y.nome
	end)
	return R
end

function WBOT_GRankNum(n)
	local s, neg = tostring(math.abs(n)), n < 0
	local r = ""
	while string.len(s) > 3 do
		r = "," .. string.sub(s, -3) .. r
		s = string.sub(s, 1, -4)
	end
	return (neg and "-" or "") .. s .. r
end

function WBOT_GRankFaz(s)
	if s < 5400 then return "last hour" end
	if s < 86400 then return math.floor(s / 3600 + 0.5) .. " h ago" end
	return math.floor(s / 86400 + 0.5) .. " d ago"
end

function WBOT_GRankPeriodo(i)
	WBOT_SetCfg("WBotGrPer", tostring(WBOT_GR_PER[i]))
	local G = WBOT.grank or {}
	WBOT.grank = G
	G.pag = 1
	WBOT_GRankDesenhar()
end

function WBOT_GRankPag(d)
	local G = WBOT.grank or {}
	WBOT.grank = G
	G.pag = (G.pag or 1) + d
	WBOT_GRankDesenhar()
end

function WBOT_GRankDesenhar()
	local G = WBOT.grank or {}
	WBOT.grank = G
	G.msgVista = G.msg
	local function t(nome, txt) local l = WBOT_Filho(nome); if l then l:SetText(txt) end end
	local dias = tonumber(WBOT_GetCfg("WBotGrPer") or "") or 1
	local nomes = {"Last day", "3 days", "7 days", "All"}
	for i, d in ipairs(WBOT_GR_PER) do t("btGrP" .. i, (d == dias and "> " or "") .. nomes[i]) end
	local arq = WBOT_GRankArq()
	local L = WBOT_GRankLer(arq)
	local R = WBOT_GRankCalc(L, dias)
	local n = R and table.getn(R.lista) or 0
	local pags = math.max(1, math.ceil(n / WBOT_GR_LINHAS))
	G.pag = math.max(1, math.min(G.pag or 1, pags))
	for i = 1, WBOT_GR_LINHAS do
		local k = (G.pag - 1) * WBOT_GR_LINHAS + i
		local v = R and R.lista[k]
		local c = {"", "", "", "", "", "", "", ""}
		if v then
			local desde
			if v.cresceu and v.cresceu - v.antesT > 7200 and os.time() - v.cresceu < 86400 then
				-- leituras espacadas: so se sabe que foi depois da anterior
				local h = (os.time() - v.antesT) / 3600
				desde = h < 48 and "last " .. math.ceil(h) .. " h" or "last " .. math.ceil(h / 24) .. " d"
			elseif v.cresceu then desde = WBOT_GRankFaz(os.time() - v.cresceu)
			elseif R.ate - v.desde >= 3600 then desde = "none in " .. math.max(1, math.floor((R.ate - v.desde) / 86400 + 0.5)) .. " d"
			else desde = "-" end
			c = {tostring(k), v.nome, tostring(v.nivel), WBOT_GRankNum(v.pontos),
				(v.nova and "new " or "") .. (v.ganho > 0 and "+" or "") .. WBOT_GRankNum(v.ganho),
				v.dia and WBOT_GRankNum(v.dia) or "-", desde, v.lider}
		end
		for j, col in ipairs(WBOT_GR_COLS) do t("lbGr" .. col .. i, c[j]) end
	end
	t("lbGrPag", G.pag .. "/" .. pags)
	if arq == nil then
		t("lbGrDe", "World not known yet (open WBOT.bat).")
	elseif R == nil then
		t("lbGrDe", "No reading yet: the first one comes by itself, or click Update now.")
	elseif R.de == R.ate then
		t("lbGrDe", "Only one reading so far (" .. os.date("%d/%m %H:%M", R.ate) .. "): the gain shows after the next one.")
	else
		t("lbGrDe", string.format("From %s to %s (%.1f days), %d readings", os.date("%d/%m %H:%M", R.de), os.date("%d/%m %H:%M", R.ate),
			(R.ate - R.de) / 86400, table.getn(L)))
	end
	t("lbGrMsg", G.msg or "Reads the game's guild ranking once per hour while WBOT is loaded.")
end
