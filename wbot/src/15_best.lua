-- v2.54 BESTIARY (pedido do usuario): lista dos mobs ja mortos (retrato e nome), separada em Mobs e Bosses; ao clicar
-- mostra os drops ja vistos no corpo, o ouro por morte (caixa ouro/prata/cobre como a da bolsa "i"), nivel, vida,
-- energia, tipo de dano e resistencias/imunidades.
--  * Morte: o alvo selecionado visto vivo e depois com HP 0 (qualquer um matou) = 1 morte (WBOT_BestTick, a cada tick,
--    com o bot ligado ou nao).
--  * Drops e ouro: quando o bot abre o corpo (WBOT_Loot, 11_loot), a lista inteira do corpo (o que caiu, pegando ou
--    nao) vai para o bestiario (WBOT_BestCorpo).
--  * Ficha (nivel, vida, energia, dano, alcance, boss, elementos, imunidades, retrato): tabelas geradas por
--    ferramentas/evtool/wbot_bestiario.py (WBOT_BEST_O = client oficial, WBOT_BEST_N = Nimbus 003).
--  * Arquivo comum a todos os personagens do PC: <pasta ui>/wbot_bestiario.txt. Cada client guarda o que mudou
--    (WBOT.bestDelta) e, ao gravar, le o arquivo de novo e soma (dois clients abertos nao apagam o do outro).
WBOT_BEST_ARQ = "wbot_bestiario.txt"
-- v2.101 (pedido do usuario: "deixe esse global, e individual"): cada personagem grava tambem as mortes DELE em
-- <pasta ui>/wbot_best_<nome>.txt (so este client escreve nele). O botao btBsVer troca a vista entre "All chars"
-- (o arquivo comum, como antes) e "This char" (WBotBestVer = "eu" no cfg do personagem).
function WBOT_BestArqEu()
	return WBOT_BestArqs().eu
end

-- v2.187 (usuario: "logamos um char em outro mundo na mesma conta e aparece o que o outro char matou"; ha chars com o
-- mesmo nome em mundos diferentes): o Bestiary e separado por mundo e por personagem. Mundo = o escolhido na lista de
-- mundos (WLOGIN_MUNDO_ATUAL, frm_wbot_contas.lua) ou o LastLoginServer do config deste client; sem mundo (Nimbus) =
-- os nomes antigos. Arquivos: wbot_bestiario_<mundo>.txt (todos os chars do PC NESSE mundo), wbot_best_<mundo>_<nome>.txt
-- (este char), areas visitadas em WBotBestVis_<mundo> no cfg. Os arquivos antigos (sem mundo) ficam como estavam.
function WBOT_BestMundoNome()
	WBOT_MundoAchar()   -- v3.8
	local w = WLOGIN_MUNDO_ATUAL
	if (w == nil or w == "") and uiGetConfigureEntry then
		local ok, v = pcall(uiGetConfigureEntry, "User", "LastLoginServer")
		if ok then w = v end
	end
	if w == nil or w == "" then return "" end
	return tostring(w)
end
function WBOT_BestArqs()
	local agora = WBOT_Agora and WBOT_Agora() or 0
	if WBOT.bestArqsNovo and agora < (WBOT.bestArqsT or 0) then return WBOT.bestArqsNovo end
	WBOT.bestArqsT = agora + 2
	local w = string.gsub(WBOT_BestMundoNome(), "[^%w]", "_")
	local nome = string.gsub(tostring(WBOT_CfgNome and WBOT_CfgNome() or "x"), "[^%w]", "_")
	local sx = (w ~= "") and ("_" .. w) or ""
	WBOT.bestArqsNovo = {chave = w .. "|" .. nome, mundo = WBOT_BestMundoNome(),
		todos = "wbot_bestiario" .. sx .. ".txt", bak = "wbot_bestiario" .. sx .. ".bak",
		tmp = "wbot_bestiario" .. sx .. "_" .. nome .. ".tmp", eu = "wbot_best" .. sx .. "_" .. nome .. ".txt",
		vis = (w ~= "") and ("WBotBestVis_" .. w) or "WBotBestVis"}
	return WBOT.bestArqsNovo
end
-- arquivos em uso (os do momento em que o bestiario foi carregado)
function WBOT_BestUso()
	return WBOT.bestArqs or WBOT_BestArqs()
end

function WBOT_BestVerEu()
	if WBOT.bestVer == nil then
		WBOT.bestVer = (WBOT_GetCfg and WBOT_GetCfg("WBotBestVer") == "eu") and "eu" or "todos"
	end
	return WBOT.bestVer == "eu"
end

function WBOT_BestVerClique()
	WBOT.bestVer = WBOT_BestVerEu() and "todos" or "eu"
	if WBOT_SetCfg then pcall(WBOT_SetCfg, "WBotBestVer", WBOT.bestVer) end
	WBOT.bestPag = 0
	WBOT_BestDesenhar()
end

-- o que a aba mostra
function WBOT_BestVista()
	local B = WBOT_BestEstado()
	if WBOT_BestVerEu() then return WBOT.bestEu end
	return B
end
WBOT_BEST_GRAVAR = 15        -- s entre gravacoes
WBOT_BEST_LINHAS = 10        -- linhas da lista
WBOT_BEST_DROPS = 6          -- drops mostrados

function WBOT_BestFicha(nome, lev)
	local tab = (WBOT_FORM_OBJ == nil) and WBOT_BEST_N or WBOT_BEST_O
	local l = tab and tab[nome]
	if l == nil then return nil end
	local melhor, md = nil, nil
	for _, f in ipairs(l) do
		local d = math.abs((f[2] or 0) - (lev or f[2] or 0))
		if md == nil or d < md then melhor, md = f, d end
	end
	return melhor
end

-- v2.76: so mobs com ficha; nunca eu nem membro do time (por nome ou id)
function WBOT_BestEhMob(nome, id)
	if nome == nil or nome == "" or WBOT_BestFicha(nome, nil) == nil then return false end
	local ok, eu = pcall(uiGetMyInfo, "Role")
	if ok and eu == nome then return false end
	if id and WBOT_IdAmigo then
		local ok2, am = pcall(WBOT_IdAmigo, id)
		if ok2 and am then return false end
	end
	return true
end

function WBOT_BestSplit(s)
	local r, ini = {}, 1
	while true do
		local a = string.find(s, "\t", ini, true)
		if a == nil then table.insert(r, string.sub(s, ini)); break end
		table.insert(r, string.sub(s, ini, a - 1))
		ini = a + 1
	end
	return r
end

function WBOT_BestNovo()
	return {mobs = {}}
end

function WBOT_BestMob(B, nome)
	local m = B.mobs[nome]
	if m == nil then
		m = {kills = 0, lev = 0, gsum = 0, gn = 0, gmin = 0, gmax = 0, drops = {}, areas = {}}
		B.mobs[nome] = m
	end
	return m
end

-- v2.75: devolve B e se leu (false = arquivo ausente, p.ex. outro client trocando o arquivo naquele instante)
function WBOT_BestLer(arq)
	local B = WBOT_BestNovo()
	if io == nil or io.open == nil or WBOT_CFG_DIR == nil then return B, false end
	local ok, f = pcall(io.open, WBOT_CFG_DIR .. (arq or WBOT_BestUso().todos), "r")
	if not ok or f == nil then return B, false end
	for linha in f:lines() do
		linha = string.gsub(linha, "\r", "")
		local c = WBOT_BestSplit(linha)
		-- v2.76: nome sem ficha (jogador gravado por versao antiga) sai do arquivo
		if (c[1] == "M" or c[1] == "D" or c[1] == "Z") and c[2] and not WBOT_BestEhMob(c[2]) then c = {} end
		if c[1] == "M" and c[2] and c[2] ~= "" then
			local m = WBOT_BestMob(B, c[2])
			m.kills = tonumber(c[3]) or 0
			m.lev = tonumber(c[4]) or 0
			m.gsum = tonumber(c[5]) or 0
			m.gn = tonumber(c[6]) or 0
			m.gmin = tonumber(c[7]) or 0
			m.gmax = tonumber(c[8]) or 0
		elseif c[1] == "D" and c[2] and c[3] then
			local m = WBOT_BestMob(B, c[2])
			m.drops[c[3]] = {icone = c[4] or "", n = tonumber(c[5]) or 0}
		elseif c[1] == "E" then
			B.fim = true
		elseif c[1] == "Z" and c[2] and c[3] then   -- v2.59: mortes por area de reborn
			local m = WBOT_BestMob(B, c[2])
			m.areas[c[3]] = tonumber(c[4]) or 0
		end
	end
	f:close()
	return B, true
end

-- v2.75: total de mortes (as mortes so sobem: arquivo com menos que o ultimo visto = lido pela metade)
function WBOT_BestTotal(B)
	local t = 0
	for _, m in pairs(B.mobs) do t = t + (m.kills or 0) end
	return t
end

-- soma D (o que mudou neste client) em B
function WBOT_BestSomar(B, D)
	for nome, d in pairs(D.mobs) do
		local m = WBOT_BestMob(B, nome)
		m.kills = m.kills + d.kills
		if d.lev > 0 then m.lev = d.lev end
		if d.gn > 0 then
			if m.gn == 0 or d.gmin < m.gmin then m.gmin = d.gmin end
			if d.gmax > m.gmax then m.gmax = d.gmax end
		end
		m.gsum = m.gsum + d.gsum
		m.gn = m.gn + d.gn
		for item, x in pairs(d.drops) do
			local y = m.drops[item]
			if y == nil then y = {icone = x.icone, n = 0}; m.drops[item] = y end
			y.n = y.n + x.n
			if (y.icone == nil or y.icone == "") and x.icone then y.icone = x.icone end
		end
		for a, n in pairs(d.areas) do m.areas[a] = (m.areas[a] or 0) + n end
	end
end

WBOT_BEST_BAK = "wbot_bestiario.bak"   -- v2.75: copia de seguranca (a maior ja vista)
WBOT_BEST_BAK_CADA = 600                -- s entre copias

function WBOT_BestEstado()
	-- v2.187: mudou o mundo ou o personagem neste client (Re-Login, outro char): grava o de antes e carrega o novo
	if not WBOT.bestTrocando then
		local A = WBOT_BestArqs()
		if WBOT.bestArqs and WBOT.bestArqs.chave ~= A.chave then
			if WBOT.best then
				WBOT.bestTrocando = true
				pcall(WBOT_BestGravar, WBOT_Agora(), true)
				WBOT.bestTrocando = nil
			end
			WBOT.best, WBOT.bestEu, WBOT.bestVis, WBOT.bestViuFim = nil, nil, nil, nil
			WBOT.bestBakTotal, WBOT.bestBakProx, WBOT.bestPag = nil, nil, 0
			WBOT.bestMudou = true
			if WBOT_Log then pcall(WBOT_Log, "BEST now world/char " .. A.chave .. " (" .. A.todos .. ")") end
		end
		if WBOT.best == nil then WBOT.bestArqs = A end
	end
	if WBOT.best == nil then
		local B = WBOT_BestLer()
		local K = WBOT_BestLer(WBOT_BestUso().bak)
		-- arquivo principal perdido/menor que a copia: fica com a copia
		if WBOT_BestTotal(K) > WBOT_BestTotal(B) then
			B = K
			WBOT.bestSujo = true
			pcall(WBOT_Log, "BEST main file smaller than the backup: using the backup (" .. WBOT_BestTotal(K) .. " kills)")
		end
		WBOT.best = B
		WBOT.bestTotalArq = WBOT_BestTotal(B)
		WBOT.bestDelta = WBOT_BestNovo()
		WBOT.bestGravar = 0
	end
	if WBOT.bestEu == nil then   -- v2.101
		WBOT.bestEu = WBOT_BestLer(WBOT_BestUso().eu)
		WBOT.bestEuSujo = false
	end
	return WBOT.best
end

function WBOT_BestEscrever(B, arq)
	local ok, f = pcall(io.open, WBOT_CFG_DIR .. arq, "w")
	if not ok or f == nil then return false end
	for nome, m in pairs(B.mobs) do
		f:write(string.format("M\t%s\t%d\t%d\t%d\t%d\t%d\t%d\n", nome, m.kills, m.lev, m.gsum, m.gn, m.gmin, m.gmax))
		for item, x in pairs(m.drops) do
			f:write(string.format("D\t%s\t%s\t%s\t%d\n", nome, item, x.icone or "", x.n))
		end
		for a, n in pairs(m.areas) do f:write(string.format("Z\t%s\t%s\t%d\n", nome, a, n)) end
	end
	f:write("E\n")   -- marca de fim (arquivo completo)
	f:close()
	return true
end

-- v2.75: varios clients gravavam o mesmo arquivo com io.open "w" (zera na hora) e outro lia nesse instante um arquivo
-- vazio ou pela metade e regravava so o dele: o bestiario de uma noite inteira sumiu. Agora: grava num arquivo
-- temporario do personagem e troca pelo principal; leitura sem o arquivo, sem a marca de fim ou com menos mortes que
-- o ultimo visto = usa o que este client ja tem (WBOT.best, que ja inclui o que mudou aqui); copia .bak a cada 10 min.
function WBOT_BestGravar(agora, forcar)
	if not WBOT.bestTrocando then WBOT_BestEstado() end
	local U = WBOT_BestUso()
	if not WBOT.bestSujo and not WBOT.bestEuSujo then return end
	if not forcar and agora < (WBOT.bestGravar or 0) then return end
	WBOT.bestGravar = agora + WBOT_BEST_GRAVAR
	if io == nil or io.open == nil or WBOT_CFG_DIR == nil then return end
	if WBOT.bestEuSujo then   -- v2.101: arquivo do personagem (so este client grava)
		local arq = U.eu
		local tmp = arq .. ".tmp"
		if WBOT_BestEscrever(WBOT.bestEu, tmp) then
			local okR = false
			if os and os.rename then
				pcall(os.remove, WBOT_CFG_DIR .. arq)
				local ok, r = pcall(os.rename, WBOT_CFG_DIR .. tmp, WBOT_CFG_DIR .. arq)
				okR = ok and r
			end
			if not okR then
				WBOT_BestEscrever(WBOT.bestEu, arq)
				if os and os.remove then pcall(os.remove, WBOT_CFG_DIR .. tmp) end
			end
			WBOT.bestEuSujo = false
		end
	end
	if not WBOT.bestSujo then return end
	local B, lido = WBOT_BestLer(U.todos)
	if B.fim then WBOT.bestViuFim = true end
	if lido and (B.fim or not WBOT.bestViuFim) and WBOT_BestTotal(B) >= (WBOT.bestTotalArq or 0) then
		WBOT_BestSomar(B, WBOT.bestDelta)
	else
		pcall(WBOT_Log, "BEST file busy or incomplete (" .. WBOT_BestTotal(B) .. " < " .. (WBOT.bestTotalArq or 0) .. "): keeping this client's data")
		B = WBOT.best
	end
	local tmp = U.tmp
	if not WBOT_BestEscrever(B, tmp) then return end
	local okR = false
	if os and os.rename then
		pcall(os.remove, WBOT_CFG_DIR .. U.todos)
		local ok, r = pcall(os.rename, WBOT_CFG_DIR .. tmp, WBOT_CFG_DIR .. U.todos)
		okR = ok and r
	end
	if not okR then
		if not WBOT_BestEscrever(B, U.todos) then return end
		if os and os.remove then pcall(os.remove, WBOT_CFG_DIR .. tmp) end
	end
	local total = WBOT_BestTotal(B)
	if agora >= (WBOT.bestBakProx or 0) and total >= (WBOT.bestBakTotal or 0) then
		local K = WBOT_BestLer(U.bak)
		if total >= WBOT_BestTotal(K) then
			WBOT_BestEscrever(B, U.bak)
			WBOT.bestBakTotal = total
		end
		WBOT.bestBakProx = agora + WBOT_BEST_BAK_CADA
	end
	WBOT.best, WBOT.bestDelta, WBOT.bestSujo, WBOT.bestTotalArq = B, WBOT_BestNovo(), false, total
end

-- registra em WBOT.best (o que se ve) e em WBOT.bestDelta (o que vai para o arquivo)
function WBOT_BestAplicar(fn)
	WBOT_BestEstado()
	fn(WBOT.best)
	fn(WBOT.bestDelta)
	fn(WBOT.bestEu)   -- v2.101
	WBOT.bestEuSujo = true
	WBOT.bestSujo = true
	WBOT.bestMudou = true
end

-- v2.203 (usuario: "o bestiary e coisa seria, esta contando 4x Titanium Stone, mas dropei somente 1x"): no time cada
-- client que via o mob morrer contava 1 morte e cada um que abria o corpo contava os mesmos drops (Char18/06/07/09 = 4x
-- o mesmo Titanium Stone, 4x as mortes no "All chars"). Agora a morte (chave K<id do mob>) e o corpo (C<id>) vao na
-- hora para o "This char", mas para o arquivo comum so depois de WBOT_BEST_REIVINDICA s: cada client grava o que viu
-- em <pasta ui>/wbot_bestk_<mundo>_<nome>.txt ("chave TAB hora") e so o primeiro que viu (hora menor; empate = nome
-- menor) entre os membros do time soma no "All chars". O id do mob e o mesmo em todos os clients (vem do servidor).
WBOT_BEST_REIVINDICA = 4      -- s esperando os outros clients gravarem o que viram
WBOT_BEST_REIV_GUARDA = 300   -- s que cada chave fica no arquivo

function WBOT_BestArqK(nome)
	local w = string.gsub(WBOT_BestUso().mundo or "", "[^%w]", "_")
	local n = string.gsub(tostring(nome or "x"), "[^%w]", "_")
	return "wbot_bestk" .. ((w ~= "") and ("_" .. w) or "") .. "_" .. n .. ".txt"
end

function WBOT_BestReivLer(nome)
	local r = {}
	if io == nil or io.open == nil or WBOT_CFG_DIR == nil then return r end
	local ok, f = pcall(io.open, WBOT_CFG_DIR .. WBOT_BestArqK(nome), "r")
	if not ok or f == nil then return r end
	for linha in f:lines() do
		local _, _, k, t = string.find(linha, "^([^\t]+)\t(%d+)")
		if k then r[k] = tonumber(t) end
	end
	f:close()
	return r
end

-- aplica fn no "This char" na hora e no "All chars" so se este client for o primeiro do time que viu a chave
function WBOT_BestAplicarChave(chave, fn)
	WBOT_BestEstado()
	local membros = (WBOT_SyncTime and WBOT_SyncTime()) or {}
	if os == nil or os.time == nil or table.getn(membros) == 0 then
		WBOT_BestAplicar(fn)
		return
	end
	fn(WBOT.bestEu)
	WBOT.bestEuSujo = true
	WBOT.bestMudou = true
	WBOT.bestReiv = WBOT.bestReiv or {}
	local R = WBOT.bestReiv[chave]
	if R == nil then
		R = {t = os.time(), agora = WBOT_Agora(), fns = {}}
		WBOT.bestReiv[chave] = R
		WBOT.bestReivSujo = true
	end
	table.insert(R.fns, fn)
end

function WBOT_BestReivTick(agora)
	local RV = WBOT.bestReiv
	if RV == nil then return end
	if WBOT.bestReivSujo and agora >= (WBOT.bestReivGrava or 0) and io and io.open and WBOT_CFG_DIR then
		WBOT.bestReivGrava = agora + 1
		WBOT.bestReivSujo = false
		local lim = os.time() - WBOT_BEST_REIV_GUARDA
		local ok, f = pcall(io.open, WBOT_CFG_DIR .. WBOT_BestArqK(WBOT_CfgNome()), "w")
		if ok and f then
			for k, R in pairs(RV) do
				if R.t >= lim then f:write(k .. "\t" .. R.t .. "\n") end
			end
			f:close()
		end
	end
	local outros = nil
	local me = tostring(WBOT_CfgNome() or "")
	local lim = os.time() - WBOT_BEST_REIV_GUARDA
	for k, R in pairs(RV) do
		if R.fns and agora - R.agora >= WBOT_BEST_REIVINDICA and not WBOT.bestReivSujo then
			if outros == nil then
				outros = {}
				local membros = (WBOT_SyncTime and WBOT_SyncTime()) or {}
				for _, m in ipairs(membros) do
					if m.nome ~= me then table.insert(outros, {nome = m.nome, r = WBOT_BestReivLer(m.nome)}) end
				end
			end
			local perdeu = nil
			for _, o in ipairs(outros) do
				local t = o.r[k]
				if t and (t < R.t or (t == R.t and o.nome < me)) then perdeu = o.nome break end
			end
			if perdeu == nil then
				for _, fn in ipairs(R.fns) do
					fn(WBOT.best)
					fn(WBOT.bestDelta)
				end
				WBOT.bestSujo = true
				WBOT.bestMudou = true
			elseif WBOT_Log and agora >= (WBOT.bestReivLog or 0) then
				WBOT.bestReivLog = agora + 30
				pcall(WBOT_Log, "BEST " .. k .. " already counted by " .. perdeu .. " (All chars counts it once)")
			end
			R.fns = nil
		elseif R.fns == nil and R.t < lim then
			RV[k] = nil
		end
	end
end

-- a cada tick: alvo visto vivo e depois morto = 1 morte
function WBOT_BestTick(agora)
	WBOT_BestEstado()
	local id, nome, _, _, lev, _, _, icone, hp = WBOT_AlvoInfo()
	if id ~= nil and id ~= 0 and nome ~= nil and nome ~= "" then
		WBOT.bestVivos = WBOT.bestVivos or WBOT_TabId()
		WBOT.bestMortos = WBOT.bestMortos or WBOT_TabId()
		-- v2.75: so mobs com ficha (jogador selecionado nao entra)
		if not WBOT_BestEhMob(nome, id) then
			-- nada
		elseif hp ~= nil and hp > 0 then
			if WBOT.bestVivos[id] == nil then WBOT.bestN = (WBOT.bestN or 0) + 1 end
			WBOT.bestVivos[id] = {nome = nome, lev = tonumber(lev) or 0}
			if icone then
				WBOT.bestIco = WBOT.bestIco or {}
				WBOT.bestIco[nome] = icone
			end
		else
			WBOT_BestMorte(id)
		end
		if (WBOT.bestN or 0) > 400 then WBOT.bestVivos, WBOT.bestMortos, WBOT.bestN = WBOT_TabId(), WBOT_TabId(), 0 end
	end
	pcall(WBOT_BestReivTick, agora)   -- v2.203
	WBOT_BestGravar(agora, false)
	pcall(WBOT_BestVisitar, agora)   -- v2.60
	if WBOT.bestMudou and WBOT.pagina == "best" and (WBOT.bestDesenho or 0) < agora then
		WBOT.bestMudou = false
		WBOT.bestDesenho = agora + 1
		pcall(WBOT_BestDesenhar)
	end
end

function WBOT_BestMorte(id)
	local v = id and WBOT.bestVivos and WBOT.bestVivos[id]
	if v == nil or WBOT.bestMortos[id] then return end
	if not WBOT_BestEhMob(v.nome, id) then return end
	WBOT.bestMortos[id] = true
	local area = WBOT_BestAreaDaMorte(v.nome)
	WBOT_BestAplicarChave("K" .. tostring(id), function(B)
		local m = WBOT_BestMob(B, v.nome)
		m.kills = m.kills + 1
		m.areas[area] = (m.areas[area] or 0) + 1
		if v.lev > 0 then m.lev = v.lev end
	end)
end

-- v2.59: area de reborn onde o personagem esta (o menor retangulo do reborn_*.csv da cena que o contem)
WBOT_BEST_SEM_AREA = "Unknown area"
function WBOT_BestAreaAqui()
	local cave = WBOT_BestCaveAqui()
	if cave then return cave end
	local ok, c, x, y = pcall(WBOT_Posicao)
	if not ok or c == nil or x == nil then return WBOT_BEST_SEM_AREA end
	local tab = (WBOT_FORM_OBJ == nil) and WBOT_BEST_AREAS_N or WBOT_BEST_AREAS_O
	local l = tab and tab[tonumber(c)]
	if l == nil then return WBOT_BEST_SEM_AREA end
	local melhor, ma = nil, nil
	for _, a in ipairs(l) do
		if x >= a[2] and x <= a[4] and y >= a[3] and y <= a[5] then
			local t = (a[4] - a[2]) * (a[5] - a[3])
			if ma == nil or t < ma then melhor, ma = a[1], t end
		end
	end
	return melhor or WBOT_BEST_SEM_AREA
end

-- v2.60: areas onde o mob nasce (spawns das tabelas, WBOT_BEST_MOBAREA_O/_N)
function WBOT_BestMobAreas(nome)
	local tab = (WBOT_FORM_OBJ == nil) and WBOT_BEST_MOBAREA_N or WBOT_BEST_MOBAREA_O
	return (tab and tab[nome]) or {}
end

-- v2.76: dentro de cave a morte conta para a area com o nome da cave
function WBOT_BestCaveAqui()
	local ok, c = pcall(WBOT_Posicao)
	c = ok and tonumber(c)
	if c and WBOT_CAVE_NOMES and WBOT_CAVE_NOMES[c] then return WBOT_CAVE_NOMES[c] end
	return nil
end

function WBOT_BestAreaDaMorte(nome)
	local cave = WBOT_BestCaveAqui()
	if cave then return cave end
	local aqui = WBOT_BestAreaAqui()
	local l = WBOT_BestMobAreas(nome)
	for _, a in ipairs(l) do if a == aqui then return aqui end end
	return l[1] or aqui
end

-- mortes do mob por area: as gravadas + as antigas (sem area) na 1a area do spawn (sem spawn: "Unknown area")
function WBOT_BestAreasMob(nome, m)
	local r, soma = {}, 0
	for a, n in pairs(m.areas) do
		if n > 0 then r[a] = n; soma = soma + n end
	end
	if m.kills > soma then
		local a = WBOT_BestMobAreas(nome)[1] or WBOT_BEST_SEM_AREA
		r[a] = (r[a] or 0) + m.kills - soma
	end
	return r
end

function WBOT_BestKillsArea(nome, m, area)
	return WBOT_BestAreasMob(nome, m)[area] or 0
end

-- v2.60: areas por onde o personagem ja passou (so elas aparecem na lista); guardadas no cfg do personagem
function WBOT_BestVisitas()
	WBOT_BestEstado()   -- v2.187: troca de mundo/char zera as visitas
	if WBOT.bestVis == nil then
		WBOT.bestVis = {}
		local t = WBOT_GetCfg and WBOT_GetCfg(WBOT_BestUso().vis) or ""
		local ini = 1
		while t and t ~= "" do
			local a = string.find(t, "|", ini, true)
			local nm = string.sub(t, ini, (a or 0) - 1)
			if nm ~= "" then WBOT.bestVis[nm] = true end
			if a == nil then break end
			ini = a + 1
		end
	end
	return WBOT.bestVis
end

function WBOT_BestVisitar(agora)
	if agora < (WBOT.bestVisProx or 0) then return end
	WBOT.bestVisProx = agora + 2
	local V = WBOT_BestVisitas()
	local a = WBOT_BestAreaAqui()
	if a == WBOT_BEST_SEM_AREA or V[a] then return end
	V[a] = true
	local l = {}
	for nm in pairs(V) do table.insert(l, nm) end
	table.sort(l)
	if WBOT_SetCfg then pcall(WBOT_SetCfg, WBOT_BestUso().vis, table.concat(l, "|")) end
	WBOT.bestMudou = true
end

-- o bot abriu o corpo: tudo o que caiu
function WBOT_BestCorpo(corpo, lista)
	local v = WBOT.bestVivos and WBOT.bestVivos[corpo]
	if v == nil then
		local _, nome, _, _, lev = WBOT_AlvoInfo()
		if nome == nil or nome == "" then return end
		v = {nome = nome, lev = tonumber(lev) or 0}
	end
	if not WBOT_BestEhMob(v.nome, corpo) then return end
	local ouro, itens = nil, {}
	for _, item in ipairs(lista) do
		if EV_NPC_BODY_DROP_TYPE_GOLD and item.Type == EV_NPC_BODY_DROP_TYPE_GOLD then
			ouro = (ouro or 0) + (tonumber(item.Gold) or 0)
		else
			local img, nm = uiLootBody_GetBodyItemInfo(corpo, item.Id)
			if nm and nm ~= "" then
				nm = string.gsub(nm, "#c%x%x%x%x%x%x", "")
				nm = string.gsub(nm, "[\t\r\n]", " ")
				table.insert(itens, {nm, img or ""})
			end
		end
	end
	WBOT_BestAplicarChave("C" .. tostring(corpo), function(B)
		local m = WBOT_BestMob(B, v.nome)
		if ouro and ouro > 0 then
			if m.gn == 0 or ouro < m.gmin then m.gmin = ouro end
			if ouro > m.gmax then m.gmax = ouro end
			m.gsum = m.gsum + ouro
			m.gn = m.gn + 1
		end
		for _, it in ipairs(itens) do
			local y = m.drops[it[1]]
			if y == nil then y = {icone = it[2], n = 0}; m.drops[it[1]] = y end
			y.n = y.n + 1
		end
	end)
end

-- ===== janela (aba Bestiary) =====
function WBOT_BestEhBoss(nome, m)
	local f = WBOT_BestFicha(nome, m.lev)
	return f ~= nil and f[7] == 1
end

function WBOT_BestNivel(nome, m)
	if m.lev and m.lev > 0 then return m.lev end
	local f = WBOT_BestFicha(nome, nil)
	return (f and f[2]) or 0
end

function WBOT_BestLista()
	local B = WBOT_BestVista()
	local boss = WBOT.bestAba == "boss"
	local l = {}
	local area = WBOT.bestArea
	if area == nil then   -- v2.59: primeiro as areas
		local cont = {}
		local V = WBOT_BestVisitas()
		local todas = not WBOT_BestVerEu()   -- v2.102: All chars = todas as areas; This char = so as visitadas
		for nome, m in pairs(B.mobs) do
			if m.kills > 0 and WBOT_BestEhBoss(nome, m) == boss then
				for a in pairs(WBOT_BestAreasMob(nome, m)) do
					if todas or V[a] or a == WBOT_BEST_SEM_AREA then cont[a] = (cont[a] or 0) + 1 end
				end
			end
		end
		for a in pairs(cont) do table.insert(l, a) end
		table.sort(l, function(a, b)
			if (a == WBOT_BEST_SEM_AREA) ~= (b == WBOT_BEST_SEM_AREA) then return b == WBOT_BEST_SEM_AREA end
			return a < b
		end)
		WBOT.bestAreaCont = cont
		return l
	end
	for nome, m in pairs(B.mobs) do
		if m.kills > 0 and WBOT_BestEhBoss(nome, m) == boss and WBOT_BestKillsArea(nome, m, area) > 0 then
			table.insert(l, nome)
		end
	end
	table.sort(l, function(a, b)
		local la, lb = B.mobs[a].lev, B.mobs[b].lev
		la, lb = WBOT_BestNivel(a, B.mobs[a]), WBOT_BestNivel(b, B.mobs[b])
		if la ~= lb then return la < lb end
		return a < b
	end)
	return l
end

function WBOT_BestIcone(nome, lev)
	local f = WBOT_BestFicha(nome, lev)
	if f and f[11] and f[11] ~= "" then
		local ok, img = pcall(SAPI.GetImage, f[11])
		if ok and img then return img end
	end
	return (WBOT.bestIco and WBOT.bestIco[nome]) or 0
end

-- v2.58: os numeros da caixa de dinheiro ficam dentro do wbBsMoney (um nivel abaixo da pagina)
function WBOT_BestFilho(nome)
	local c = WBOT_Filho(nome)
	if c == nil then
		local m = WBOT_Filho("wbBsMoney")
		if m then c = SAPI.GetChild(m, nome) end
	end
	return c
end

function WBOT_BestTexto(nome, txt)
	local c = WBOT_BestFilho(nome)
	if c then c:SetText(txt or "") end
	return c
end

function WBOT_BestImg(nome, img)
	local c = WBOT_Filho(nome)
	if c then
		pcall(function() c:SetNormalImage(img or 0) end)
	end
	return c
end

function WBOT_BestMoeda(v)
	v = math.floor(v or 0)
	local g = math.floor(v / 10000)
	local r = v - g * 10000
	local s = math.floor(r / 100)
	return g, s, r - s * 100
end

function WBOT_BestMoedaTxt(v)
	local g, s, c = WBOT_BestMoeda(v)
	if g > 0 then return string.format("%dg %ds %dc", g, s, c) end
	if s > 0 then return string.format("%ds %dc", s, c) end
	return string.format("%dc", c)
end

function WBOT_BestDesenhar()
	local l = WBOT_BestLista()
	local n = table.getn(l)
	local pg = WBOT.bestPag or 0
	local paginas = math.max(1, math.ceil(n / WBOT_BEST_LINHAS))
	if pg >= paginas then pg = paginas - 1 end
	if pg < 0 then pg = 0 end
	WBOT.bestPag = pg
	WBOT.bestLinhas = {}
	local B = WBOT_BestVista()
	for i = 1, WBOT_BEST_LINHAS do
		local nome = l[pg * WBOT_BEST_LINHAS + i]
		WBOT.bestLinhas[i] = nome
		local bt = WBOT_Filho("btBs" .. i)
		local ic = WBOT_Filho("btBsI" .. i)
		if nome and WBOT.bestArea == nil then   -- v2.59: linha de area
			if bt then bt:SetText(string.format("%s (%d)", nome, (WBOT.bestAreaCont or {})[nome] or 0)); bt:Show() end
			if ic then ic:Hide() end
		elseif nome then
			local m = B.mobs[nome]
			local marca = (nome == WBOT.bestSel) and "> " or ""
			if bt then bt:SetText(string.format("%sLv%d %s (%d)", marca, WBOT_BestNivel(nome, m), nome,
				WBOT_BestKillsArea(nome, m, WBOT.bestArea))); bt:Show() end
			if ic then pcall(function() ic:SetNormalImage(WBOT_BestIcone(nome, m.lev)) end); ic:Show() end
		else
			if bt then bt:Hide() end
			if ic then ic:Hide() end
		end
	end
	WBOT_BestTexto("lbBsPag", string.format("%d/%d  (%d)", pg + 1, paginas, n))
	WBOT_BestTexto("lbBsTit", WBOT.bestArea and WBOT.bestArea or "Bestiary: choose an area")
	local volta = WBOT_Filho("btBsArea")
	if volta then if WBOT.bestArea then volta:Show() else volta:Hide() end end
	WBOT_BestTexto("btBsMobs", (WBOT.bestAba ~= "boss") and "> Mobs" or "Mobs")
	WBOT_BestTexto("btBsBoss", (WBOT.bestAba == "boss") and "> Bosses" or "Bosses")
	WBOT_BestTexto("btBsVer", WBOT_BestVerEu() and "This char" or "All chars")   -- v2.101
	WBOT_BestDetalhe()
end

function WBOT_BestDetalhe()
	local B = WBOT_BestVista()
	local nome = WBOT.bestSel
	local m = nome and B.mobs[nome]
	local vazio = (m == nil)
	local det = {"btBsIco", "lbBsNome", "lbBsSub", "lbBsGoldTit", "wbBsMoney", "lbBsGoldMM", "lbBsDrTit", "btBsDrCima", "btBsDrBaixo"}
	for k = 1, 8 do table.insert(det, "lbBsL" .. k) end
	for k = 1, WBOT_BEST_DROPS do table.insert(det, "btBsDi" .. k); table.insert(det, "lbBsDt" .. k) end
	for _, nm in ipairs(det) do
		local c = WBOT_Filho(nm)
		if c then if vazio then c:Hide() else c:Show() end end
	end
	WBOT_BestTexto("lbBsVazio", vazio and "Click a mob on the list." or "")
	if vazio then return end
	local f = WBOT_BestFicha(nome, m.lev)
	WBOT_BestImg("btBsIco", WBOT_BestIcone(nome, m.lev))
	WBOT_BestTexto("lbBsNome", nome)
	WBOT_BestTexto("lbBsSub", (f and f[7] == 1) and "Boss" or "Mob")
	local function v(i, padrao) return (f and f[i]) or padrao end
	local alc = v(6, 0)
	local linhas = {
		"Level: " .. WBOT_BestNivel(nome, m),
		"Life: " .. (f and tostring(f[3]) or "?"),
		"Stamina (Energy): " .. (f and tostring(f[4]) or "?"),
		"Damage: " .. (f and string.format("%s (%d)", (alc > 100) and "Ranged" or "Melee", f[5]) or "?"),
		"Weakness: " .. ((f and f[8] ~= "") and f[8] or "none"),
		"Strong against: " .. ((f and f[9] ~= "") and f[9] or "none"),
		"Immune: " .. ((f and f[10] ~= "") and f[10] or "none"),
		(WBOT_BestVerEu() and "Kills (this char): " or "Kills seen (all chars): ") .. m.kills,
	}
	for k = 1, 8 do WBOT_BestTexto("lbBsL" .. k, linhas[k]) end
	local med = (m.gn > 0) and (m.gsum / m.gn) or 0
	local g, s, c = WBOT_BestMoeda(med)
	WBOT_BestTexto("lbBsGold", tostring(g))
	WBOT_BestTexto("lbBsSilver", tostring(s))
	WBOT_BestTexto("lbBsCopper", tostring(c))
	if m.gn > 0 then
		WBOT_BestTexto("lbBsGoldMM", string.format("min %s  max %s  (gold in %d of %d kills)",
			WBOT_BestMoedaTxt(m.gmin), WBOT_BestMoedaTxt(m.gmax), m.gn, m.kills))
	else
		WBOT_BestTexto("lbBsGoldMM", "No gold seen yet (the bot records it when it opens the body).")
	end
	local dl = {}
	for item, x in pairs(m.drops) do table.insert(dl, {item, x}) end
	table.sort(dl, function(a, b)
		if a[2].n ~= b[2].n then return a[2].n > b[2].n end
		return a[1] < b[1]
	end)
	local tot = table.getn(dl)
	-- v2.58: rolagem dos drops (^ / v), WBOT_BEST_DROPS por vez
	local ini = WBOT.bestDropIni or 0
	if ini > tot - WBOT_BEST_DROPS then ini = tot - WBOT_BEST_DROPS end
	if ini < 0 then ini = 0 end
	WBOT.bestDropIni = ini
	WBOT_BestTexto("lbBsDrTit", (tot > WBOT_BEST_DROPS)
		and string.format("Drops seen (%d-%d of %d)", ini + 1, math.min(tot, ini + WBOT_BEST_DROPS), tot)
		or string.format("Drops seen (%d)", tot))
	for _, n in ipairs({"btBsDrCima", "btBsDrBaixo"}) do
		local b = WBOT_Filho(n)
		if b then if tot > WBOT_BEST_DROPS then b:Show() else b:Hide() end end
	end
	for k = 1, WBOT_BEST_DROPS do
		local d = dl[ini + k]
		local ic = WBOT_Filho("btBsDi" .. k)
		local lb = WBOT_Filho("lbBsDt" .. k)
		if d then
			local img = 0
			if d[2].icone and d[2].icone ~= "" then
				local ok, im = pcall(SAPI.GetImage, d[2].icone)
				if ok and im then img = im end
			end
			if ic then pcall(function() ic:SetNormalImage(img) end) end
			local pct = (m.kills > 0) and (100 * d[2].n / m.kills) or 0
			if lb then lb:SetText(string.format("%s  x%d (%.1f%%)", d[1], d[2].n, pct)) end
		else
			if ic then ic:Hide() end
			if lb then lb:Hide() end
		end
	end
end

function WBOT_BestAbaClique(aba)
	WBOT.bestAba = aba
	WBOT.bestPag = 0
	WBOT_BestDesenhar()
end

function WBOT_BestPagina(d)
	WBOT.bestPag = (WBOT.bestPag or 0) + d
	WBOT_BestDesenhar()
end

function WBOT_BestVoltarAreas()
	WBOT.bestArea = nil
	WBOT.bestPag = 0
	WBOT_BestDesenhar()
end

function WBOT_BestDrops(d)
	WBOT.bestDropIni = (WBOT.bestDropIni or 0) + d * 3
	WBOT_BestDesenhar()
end

function WBOT_BestLinha(i)
	local nome = WBOT.bestLinhas and WBOT.bestLinhas[i]
	if nome and WBOT.bestArea == nil then   -- v2.59: abre a area
		WBOT.bestArea = nome
		WBOT.bestPag = 0
		WBOT_BestDesenhar()
		return
	end
	if nome then
		WBOT.bestSel = nome
		WBOT.bestDropIni = 0
		WBOT_BestDesenhar()
	end
end
