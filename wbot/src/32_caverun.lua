-- WBOT modulo 32_caverun: Janela Caves e cave run.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- ===== v1.149: janela Caves (a direita de todas) =====
-- Escolhe UMA cave; no Start o bot vai a entrada (sem precisar de quest), entra, faz a rota inteira (todas as secoes
-- e bosses contam como pendentes: WBOT_RotaPendente), sai pelo NPC de saida e:
--   Full cave  = para ("Cave done").
--   Speed run  = entra de novo e repete (o "Reset Team" entre as voltas fica para a proxima versao).
-- Cave sem rota (Bewitcher Cave, em construcao): so entra e caca a partir da entrada.
-- cfg WBotCaveRun = chave da opcao ("" = nenhuma).
WBOT_CAVERUN_OPCOES = {
	{chave = "19F", cena = 19, modo = "F", nome = "Bamboo Valley", modoNome = "Full cave"},
	{chave = "19Q", cena = 19, modo = "F", nome = "Bamboo Valley", modoNome = "All quests (best route)", rota = "19Q", kill = "19Q"},   -- v2.281: 65_bamboo
	{chave = "2F", cena = 2, modo = "F", nome = "Snake Cave", modoNome = "Full cave"},
	{chave = "2G", cena = 2, modo = "F", nome = "Snake Cave", modoNome = "Guild quest (kill list)", kill = "2G"},   -- v2.218: 46_cavequest
	{chave = "2B", cena = 2, modo = "F", nome = "Snake Cave", modoNome = "Chosen bosses", bosses = true},   -- v2.213: pelas caixas de boss
	{chave = "3S", cena = 3, modo = "S", nome = "Happiness Hall", modoNome = "Speed run (assistants + last)"},
	{chave = "3Q", cena = 3, modo = "F", nome = "Happiness Hall", modoNome = "Full cave", rota = "3Q"},   -- v2.15
	{chave = "3G", cena = 3, modo = "F", nome = "Happiness Hall", modoNome = "Guild quests (kill list)", rota = "3Q", kill = "3G"},   -- v2.224
	{chave = "3B", cena = 3, modo = "F", nome = "Happiness Hall", modoNome = "Chosen bosses", rota = "3Q", bosses = true},   -- v2.229
	{chave = "5F", cena = 5, modo = "F", nome = "Rattan Cave", modoNome = "Full cave"},   -- v2.264
	{chave = "5G", cena = 5, modo = "F", nome = "Rattan Cave", modoNome = "Guild quest (kill list)", kill = "5G"},
	{chave = "5B", cena = 5, modo = "F", nome = "Rattan Cave", modoNome = "Chosen bosses", bosses = true},
	{chave = "4F", cena = 4, modo = "F", nome = "Fantasy Palace", modoNome = "QG (Normal cave)"},   -- v2.20
	{chave = "4S", cena = 4, modo = "S", nome = "Fantasy Palace", modoNome = "Speed run (Only Bosses)", rota = "4S"},   -- v2.24
	{chave = "33F", cena = 33, modo = "F", nome = "Devil Realm", modoNome = "Full cave"},   -- v2.30
	{chave = "10S", cena = 10, modo = "S", nome = "Laurel Wonderland", modoNome = "Speed run (in creation)", off = true},
	{chave = "10F", cena = 10, modo = "F", nome = "Laurel Wonderland", modoNome = "Full cave"},
	{chave = "8S", cena = 8, modo = "S", nome = "Bewitcher Cave", modoNome = "Last only (Blaze Skull Marshal)"},   -- v2.48
	{chave = "8F", cena = 8, modo = "F", nome = "Bewitcher Cave", modoNome = "Full cave (in construction)", soEntra = true},
}
WBOT_CAVERUN_FIM = 3         -- s no fim da rota sem alvo = cave terminada (sai)
WBOT_CAVERUN_ESPERA = 2      -- s fora da cave antes de entrar de novo (speed run)
WBOT_SAIR_VIDA_MAX = 90      -- v2.20: s no maximo esperando HP/MP antes de sair da cave

-- v2.20: antes de sair da cave (na saida pode ter mobs; pedido do usuario na Fantasy Palace): HP (e MP, se tem tecla
-- de pocao de descanso) na % de "Back to fight" (ebVolta). Usa o descanso normal (pocoes de descanso); sem pocao espera
-- a regeneracao ate WBOT_SAIR_VIDA_MAX s. Apanhando: luta ali primeiro. true = esperando (o tick caca/descansa ali)
function WBOT_SairComVida(agora, chave)
	local S = WBOT.sairVida
	if S == nil or S.chave ~= chave then
		S = {chave = chave, desde = agora}
		WBOT.sairVida = S
	end
	if S.ok then return false end
	local cc, cx, cy = WBOT_Posicao()
	if agora < (WBOT.hpCaiuAte or 0) then
		S.desde = agora
		if cc then WBOT.ini = {cc, cx, cy} end
		WBOT.semCaca = false
		WBOT_Estado("Before leaving the cave: fighting")
		return true
	end
	local hp, maxhp = uiGetMyInfo("Hp")
	local mp, maxmp = uiGetMyInfo("MpSp")
	local php, pmp = WBOT_Pct(hp, maxhp), WBOT_Pct(mp, maxmp)
	local volta = WBOT_Num("ebVolta", 90)
	local falta = php < volta or (WBOT_DescMp(agora) ~= nil and pmp < volta)
	if (not falta and not WBOT.descansando) or agora - S.desde > WBOT_SAIR_VIDA_MAX then
		S.ok = true
		if WBOT_Log then pcall(WBOT_Log, string.format("CAVERUN leaving with HP %d%% MP %d%%", php, pmp)) end
		return false
	end
	if cc then WBOT.ini = {cc, cx, cy} end
	WBOT_IrFim()
	if not WBOT.descansando then WBOT.descansoInicial = true end
	WBOT.semCaca = true
	WBOT_Estado(string.format("Before leaving the cave: HP %d%% MP %d%% (to %d%%)", php, pmp, volta))
	return true
end

function WBOT_Caves()
	local f = WBOT_Form()
	return f and SAPI.GetChild(f, "wbCaves")
end

function WBOT_CRFilho(nome)
	local p = WBOT_Caves()
	return p and SAPI.GetChild(p, nome)
end

function WBOT_CROpcao(chave)
	for i, o in ipairs(WBOT_CAVERUN_OPCOES) do
		if o.chave == chave then return o, i end
	end
	return nil
end

-- v2.242 (usuario: "ele ta pra fazer a guild quest, mas nao respeitou os bosses que selecionei"): {[npc] = true}
function WBOT_KillBossSel(cena)
	local bs, sel, t = WBOT_CAVE_BOSSES[cena], WBOT_CaveBossSel(cena), {}
	for i, b in ipairs(bs or {}) do if sel[i] then t[b.npc] = true end end
	return t
end

function WBOT_CaveRunNovo()
	local o = WBOT_CROpcao(WBOT_GetCfg("WBotCaveRun") or "")
	if o == nil or o.off then return nil end
	return {cena = o.cena, modo = o.modo, nome = o.nome, modoNome = o.modoNome, soEntra = o.soEntra, voltas = 0,
		dentro = false, rota = o.rota, kill = o.kill,
		killBoss = o.kill and WBOT_KillBossSel(o.cena) or nil,   -- v2.242
		gqOp = o.kill and (WBOT_KILL[o.kill].passos and {false, false} or {WBOT_GetCfg("WBotGqPega") == "1", WBOT_GqRepuCfg(o.kill)}) or nil, bossSel = o.bosses and WBOT_CaveBossSel(o.cena) or nil}
end

-- ===== v2.15: rotas extras de uma cave (WBOT_CAVE_VARIANTES, wbot_cave_rota.py "3Q") =====
-- A rota padrao da cave fica em WBOT_CAVE_ROTA/SECOES/ACAO[cena]; o cave run com rota = chave troca as tres pela
-- variante (e liga a lista "evita"); fora dele volta a padrao. Refeito a cada -wbotr (as tabelas recarregam).
WBOT_CAVE_PADRAO = {}
function WBOT_CaveVarAplicar(cena, chave)
	local pad = WBOT_CAVE_PADRAO[cena]
	if pad == nil then
		pad = {rota = WBOT_CAVE_ROTA[cena], secoes = WBOT_CAVE_SECOES and WBOT_CAVE_SECOES[cena],
			acao = WBOT_CAVE_ACAO and WBOT_CAVE_ACAO[cena]}
		WBOT_CAVE_PADRAO[cena] = pad
	end
	local v = chave and WBOT_CAVE_VARIANTES and WBOT_CAVE_VARIANTES[chave]
	local rota, secoes, acao, evita = pad.rota, pad.secoes, pad.acao, nil
	if v then rota, secoes, acao, evita = v.rota, v.secoes, v.acao, v.evita end
	-- v2.42: no cave run desta cave, so os trechos dos bosses escolhidos
	if WBOT.caveRun and WBOT.caveRun.cena == cena then
		if WBOT.caveRun.kill then evita = nil; rota = WBOT_CaveRotaKill(WBOT.caveRun.kill, rota, acao)   -- v2.218
		else rota = WBOT_CaveRotaBosses(cena, rota, acao) end
	end
	WBOT.caveEvita = WBOT.caveEvita or {}
	WBOT.caveEvita[cena] = evita
	if WBOT_CAVE_ROTA[cena] == rota then return false end
	WBOT_CAVE_ROTA[cena] = rota
	if WBOT_CAVE_SECOES then WBOT_CAVE_SECOES[cena] = secoes end
	if WBOT_CAVE_ACAO then WBOT_CAVE_ACAO[cena] = acao end
	if WBOT_Log then pcall(WBOT_Log, "CAVE route " .. cena .. ": " .. (v and ("variant " .. chave) or "default")) end
	return true
end

-- deixa cada cave com a rota que o cave run atual pede; true = trocou alguma
function WBOT_CaveVarSync()
	local run = WBOT.caveRun
	local mudou, feitas = false, {}
	for chave, v in pairs(WBOT_CAVE_VARIANTES or {}) do
		local c = v.cena
		if not feitas[c] then
			feitas[c] = true
			local quer = (run and run.cena == c and run.rota and WBOT_CAVE_VARIANTES[run.rota]) and run.rota or nil
			if WBOT_CaveVarAplicar(c, quer) then mudou = true end
		end
	end
	for c, _ in pairs(WBOT_CAVE_BOSSES) do   -- v2.213: cave sem rota extra, com bosses a escolher (Snake Cave)
		if not feitas[c] and WBOT_CAVE_ROTA[c] and WBOT_CaveVarAplicar(c, nil) then mudou = true end
	end
	return mudou
end

-- ===== v2.3: pagina Caves (pedido do usuario): um cartao para cada cave do jogo em 2 colunas (paginado, como o
-- Shop); a 3a coluna mostra a cave escolhida: nivel, se tem rota, e os modos (Full / Speed run) que o bot faz nela.
-- Sem cave escolhida, a coluna fica em branco. Escolher um modo = WBotCaveRun (o Start faz a cave).
WBOT_CV_POR_PAGINA = 12

-- nome da cave: tabela gerada (wbot_caves_nomes.py), senao o das opcoes, senao o NPC da entrada
function WBOT_CaveNome(cena)
	if WBOT_CAVE_NOMES and WBOT_CAVE_NOMES[cena] then return WBOT_CAVE_NOMES[cena] end
	for _, o in ipairs(WBOT_CAVERUN_OPCOES) do
		if o.cena == cena then return o.nome end
	end
	local e = WBOT_CAVES and WBOT_CAVES[cena] and WBOT_CAVES[cena][1]
	if e and e[3] and e[3] ~= "" then return e[3] .. " (cave " .. cena .. ")" end
	return "Cave " .. cena
end

-- nome curto para o cartao: tira a regiao do comeco ("Cloud Mountain Bamboo Valley" -> "Bamboo Valley") ate caber
WBOT_CV_NOME_MAX = 20
WBOT_CV_CURTOS = {[2] = "Snake Cave", [5] = "Rattan Cave", [26] = "Snake Cave (scenario)", [30] = "Silver Bearded Slaver",
	[34] = "Peacock River Sorrow", [68] = "Gu Huang Forbidden", [73] = "Meteorolite Peak"}
function WBOT_CaveNomeCurto(cena)
	if WBOT_CV_CURTOS[cena] then return WBOT_CV_CURTOS[cena] end
	local n = WBOT_CaveNome(cena)
	local pal = {}
	for w in WBOT_Itera(n, "%S+") do table.insert(pal, w) end
	while table.getn(pal) > 2 and string.len(table.concat(pal, " ")) > WBOT_CV_NOME_MAX do table.remove(pal, 1) end
	return table.concat(pal, " ")
end

-- caves do jogo em ordem de nivel (as que tem entrada conhecida)
-- v2.21: caixa "Only with route" (WBotCvSoRota) = so as caves com rota desenhada/gerada (WBOT_CAVE_ROTA)
function WBOT_CvSoRotaLigado()
	return WBOT_GetCfg("WBotCvSoRota") == "1"
end

function WBOT_CvSoRota(self)
	WBOT_SetCfg("WBotCvSoRota", (self:getChecked() == true) and "1" or "0")
	WBOT.cvLista, WBOT.cvPag = nil, 1
	WBOT_CRDesenhar()
end

function WBOT_CvLista()
	local so = WBOT_CvSoRotaLigado()
	if WBOT.cvLista and WBOT.cvListaSo == so then return WBOT.cvLista end
	local l = {}
	for cena, ents in pairs(WBOT_CAVES or {}) do
		-- entrada sem nome nem no oficial (ex.: Dark Cave 75, tirada do jogo) nao vira cartao
		local e = ents[1]
		if not (e and e[3] and string.find(e[3], "^table_npc_"))
				and (not so or (WBOT_CAVE_ROTA and WBOT_CAVE_ROTA[cena])) then
			table.insert(l, cena)
		end
	end
	table.sort(l, function(a, b)
		local na = (WBOT_CAVE_NIVEL and WBOT_CAVE_NIVEL[a]) or 999
		local nb = (WBOT_CAVE_NIVEL and WBOT_CAVE_NIVEL[b]) or 999
		if na ~= nb then return na < nb end
		return a < b
	end)
	WBOT.cvLista, WBOT.cvListaSo = l, so
	return l
end

-- modos que o bot faz nessa cave (WBOT_CAVERUN_OPCOES)
function WBOT_CvModos(cena)
	local r = {}
	for i, o in ipairs(WBOT_CAVERUN_OPCOES) do
		if o.cena == cena and not o.bosses then table.insert(r, {o, i}) end
	end
	return r
end

function WBOT_CvPaginas()
	return math.max(1, math.ceil(table.getn(WBOT_CvLista()) / WBOT_CV_POR_PAGINA))
end

function WBOT_CvPagina(d)
	WBOT.cvPag = math.max(1, math.min(WBOT_CvPaginas(), (WBOT.cvPag or 1) + d))
	WBOT_CRDesenhar()
end

function WBOT_CvCartao(i)
	local cena = WBOT_CvLista()[((WBOT.cvPag or 1) - 1) * WBOT_CV_POR_PAGINA + i]
	if cena == nil then return end
	WBOT.cvSel = (WBOT.cvSel == cena) and nil or cena   -- clicar de novo fecha
	WBOT_CRDesenhar()
end

-- ===== v2.42 (pedido do usuario): escolher quais bosses fazer na cave. Fantasy Palace: a rota e feita de trechos que
-- terminam num Skull Herald que leva de volta a entrada: 1 = Virulent Spider (transporte 4368, estacao 19 -> 18),
-- 2 = Ice Banshee (4367, 17 -> 16), 3 = centro: Prison Gate, Fire Boar e Evil Blade (4370, 23 -> 22). Virulent e a 1a
-- rota, Ice a 2a; Fire Boar / Evil Blade exigem as duas antes (precisa). A rota do cave run (QG ou speed run) passa a
-- ter so os trechos escolhidos, na ordem; boss nao escolhido dentro de um trecho que fica vira ponto de passagem.
-- Escolha em WBotBoss<cena> ("1111" = todos; um digito por boss).
WBOT_CAVE_TRECHOS = {[4] = {4368, 4367, 4370}}   -- NPC do transporte que fecha cada trecho
WBOT_CAVE_BOSSES = {[4] = {
	{nome = "Virulent Spider", npc = 4325, trecho = 1},
	{nome = "Ice Banshee", npc = 4324, trecho = 2},
	{nome = "Fire Boar", npc = 4326, trecho = 3, precisa = {1, 2}},
	{nome = "Evil Blade", npc = 4323, trecho = 3, precisa = {1, 2}},
},
-- v2.213 (pedido do usuario): Snake Cave: "avulso" = caixas separadas do Full cave (marcar um boss escolhe o modo dele,
-- WBotCaveRun = modo; nenhum marcado = nada). O bot vai DIRETO a cada boss marcado pelo A* (WBOT_CaveRotaDireta), so
-- lutando no caminho com quem ataca. precisa = quem abre a porta do caminho (porta 173 = Avatar, 179 = Ghost Wind Tao);
-- depois = NPC de transporte usado logo depois dele (a Witch tira do centro da espiral).
-- passa (v3.26) = ponto de caca desenhado feito antes dele: a dupla de mobs no caminho de volta de quem morre
[2] = {avulso = true, modo = "2B", cheia = "2F", titulo = "Or only these bosses:",
	{nome = "Dicephalous Snake", npc = 176},
	{nome = "Avatar of Snake Demon", npc = 158, depois = 180, passa = {324, -126}},
	{nome = "Ghost Wind Tao", npc = 157, precisa = {2}, passa = {136, 56}},
	{nome = "Soul of Snake Demon", npc = 159, precisa = {2, 3}},
},
-- v2.229 (pedido do usuario: "refaca a rota toda de HH com o mesmo esquema de SC"): Happiness Hall sem portas: qualquer
-- boss sozinho. direta = Full cave e speed run tambem vao pelo A* entre os pontos de caca / bosses desenhados
[3] = {avulso = true, modo = "3B", cheia = "3Q", titulo = "Or only these bosses:", direta = true,
	{nome = "Monk Mao Tai", npc = 260},
	{nome = "Fa-Yuan", npc = 263},
	{nome = "Callet Head Young", npc = 280},
	{nome = "Green Robe Master", npc = 262},
	{nome = "Buddhist Monk Purple Moon", npc = 264},
},
-- v2.264: Rattan Cave: sem portas
[5] = {avulso = true, modo = "5B", cheia = "5F", titulo = "Or only these bosses:", direta = true,
	{nome = "Golden Macaque Head", npc = 351},
	{nome = "Tiger King", npc = 353},
	{nome = "Aborigine Officer", npc = 355},
	{nome = "Evil Tao Beard", npc = 94},
}}

-- v2.229: rota desenhada so com os pontos de caca e as acoes; entre um e outro o bot acha o caminho (A*)
WBOT_ENXUTA_CACHE = {}
function WBOT_CaveRotaEnxuta(rota)
	if WBOT_ENXUTA_CACHE[rota] then return WBOT_ENXUTA_CACHE[rota] end
	local nova = {direto = true}
	for _, p in ipairs(rota) do
		if p[3] == 1 or p[3] == 2 then table.insert(nova, p) end
	end
	if table.getn(nova) == 0 then nova = rota end
	WBOT_ENXUTA_CACHE[rota] = nova
	return nova
end

-- escolha atual: tabela [i] = true/false (padrao: todos)
-- cru = como esta nas caixas (v2.273: nenhum marcado aparece desmarcado; na rota vale como todos)
function WBOT_CaveBossSel(cena, cru)
	local bs = WBOT_CAVE_BOSSES[cena]
	if bs == nil then return nil end
	local v = WBOT_GetCfg("WBotBoss" .. cena) or ""
	local sel, algum = {}, false
	for i = 1, table.getn(bs) do
		local ch = string.sub(v, i, i)
		if bs.avulso then sel[i] = (ch == "1") else sel[i] = (ch ~= "0") end
		if sel[i] then algum = true end
	end
	if not algum and not bs.avulso and not cru then for i = 1, table.getn(bs) do sel[i] = true end end
	return sel
end

function WBOT_CaveBossSalvar(cena, sel)
	local t = {}
	for i = 1, table.getn(WBOT_CAVE_BOSSES[cena]) do table.insert(t, sel[i] and "1" or "0") end
	WBOT_SetCfg("WBotBoss" .. cena, table.concat(t, ""))
end

-- clique numa caixa de boss: aplica as dependencias (boss com "precisa" marca os de antes; desmarcar um de antes
-- desmarca quem depende dele)
function WBOT_CvBoss(self, i)
	local cena = WBOT.cvSel
	local bs = cena and WBOT_CAVE_BOSSES[cena]
	if bs == nil or bs[i] == nil then return end
	local sel = WBOT_CaveBossSel(cena, true)
	local marcado = self:getChecked() == true
	sel[i] = marcado
	if marcado then
		for _, j in ipairs(bs[i].precisa or {}) do sel[j] = true end
	else
		for k, b in ipairs(bs) do
			for _, j in ipairs(b.precisa or {}) do if j == i then sel[k] = false end end
		end
	end
	local algum = false
	for k = 1, table.getn(bs) do if sel[k] then algum = true end end
	WBOT_CaveBossSalvar(cena, sel)
	local oKill = WBOT_CROpcao(WBOT_GetCfg("WBotCaveRun") or "")
	if oKill and oKill.kill and oKill.cena == cena then   -- v2.242: quest de guilda + estes bosses: o modo nao muda
	elseif bs.avulso then                                    -- v2.213: os bosses sao o modo (tira o Full cave)
		if algum then WBOT_SetCfg("WBotCaveRun", bs.modo)
		elseif WBOT_GetCfg("WBotCaveRun") == bs.modo then WBOT_SetCfg("WBotCaveRun", "") end
	end
	if WBOT.ligado and WBOT.caveRun then uiClientMsg("WBOT: the new boss choice starts on the next Start.", true) end
	WBOT_CRDesenhar()
end

-- rota com so os trechos dos bosses escolhidos (cache por rota base + escolha)
WBOT_CAVE_BOSS_CACHE = {}

-- v2.213: rota direta: para cada boss escolhido, o ultimo ponto de caca antes dele (a ate WBOT_DIRETA_CACA) e o ponto
-- dele; entre um e outro o bot acha o caminho pelo A* (rota.direto)
WBOT_DIRETA_CACA = 30
function WBOT_CaveRotaDireta(cena, rota, acao, sel)
	local bs = WBOT_CAVE_BOSSES[cena]
	local chave = "d"
	for i = 1, table.getn(bs) do chave = chave .. (sel[i] and "1" or "0") end
	local c = WBOT_CAVE_BOSS_CACHE[rota]
	if c and c[chave] then return c[chave] end
	local nova = {direto = true}
	local function acha(npc)
		for k, p in ipairs(rota) do
			local ac = p[3] == 2 and acao[p[6]]
			if ac and ac.npc == npc then return k end
		end
		return nil
	end
	for i, b in ipairs(bs) do
		local j = sel[i] and acha(b.npc)
		if j then
			local p = rota[j]
			for _, q in ipairs(b.passa and rota or {}) do
				if q[3] == 1 and q[1] == b.passa[1] and q[2] == b.passa[2] then table.insert(nova, q) break end
			end
			local k = j - 1
			while k >= 1 and rota[k][3] ~= 2 do
				local q = rota[k]
				if q[3] == 1 then
					if math.sqrt((q[1] - p[1]) * (q[1] - p[1]) + (q[2] - p[2]) * (q[2] - p[2])) <= WBOT_DIRETA_CACA then
						table.insert(nova, q)
					end
					break
				end
				k = k - 1
			end
			table.insert(nova, p)
			local t = b.depois and acha(b.depois)
			if t then
				table.insert(nova, rota[t])
				if rota[t + 1] then table.insert(nova, rota[t + 1]) end   -- onde o transporte deixa
			end
		end
	end
	if table.getn(nova) == 0 then return rota end
	WBOT_CAVE_BOSS_CACHE[rota] = c or {}
	WBOT_CAVE_BOSS_CACHE[rota][chave] = nova
	return nova
end

function WBOT_CaveRotaBosses(cena, rota, acao)
	local bs, fins = WBOT_CAVE_BOSSES[cena], WBOT_CAVE_TRECHOS[cena]
	if bs and bs.avulso then   -- v2.213
		local sel = WBOT.caveRun and WBOT.caveRun.bossSel
		if sel and rota and acao then return WBOT_CaveRotaDireta(cena, rota, acao, sel) end
		if bs.direta and rota and WBOT_ASTAR_GRADE and WBOT_ASTAR_GRADE[cena] then return WBOT_CaveRotaEnxuta(rota) end   -- v2.229
		return rota
	end
	if bs == nil or fins == nil or rota == nil or acao == nil then return rota end
	local sel = WBOT_CaveBossSel(cena)
	local chave, todos = "", true
	for i = 1, table.getn(bs) do
		chave = chave .. (sel[i] and "1" or "0")
		if not sel[i] then todos = false end
	end
	if todos then return rota end
	local c = WBOT_CAVE_BOSS_CACHE[rota]
	if c and c[chave] then return c[chave] end
	-- trechos que ficam e bosses que viram passagem
	local quer, tiraBoss = {}, {}
	for i, b in ipairs(bs) do
		if sel[i] then
			quer[b.trecho] = true
			for _, j in ipairs(b.precisa or {}) do quer[bs[j].trecho] = true end
		else
			tiraBoss[b.npc] = true
		end
	end
	local nova, t = {}, 1
	for _, p in ipairs(rota) do
		if quer[t] then
			local ac = (p[3] == 2) and acao[p[6]] or nil
			if ac and ac.tipo == "boss" and tiraBoss[ac.npc] then
				table.insert(nova, {p[1], p[2], 0, p[4], p[5]})   -- boss nao escolhido: so passa
			else
				table.insert(nova, p)
			end
		end
		local ac = (p[3] == 2) and acao[p[6]] or nil
		if ac and ac.tipo == "transporte" and ac.npc == fins[t] and t < table.getn(fins) then t = t + 1 end
	end
	if table.getn(nova) == 0 then return rota end
	WBOT_CAVE_BOSS_CACHE[rota] = c or {}
	WBOT_CAVE_BOSS_CACHE[rota][chave] = nova
	return nova
end

-- caixas de boss na 3a coluna da aba Caves (so para cave com WBOT_CAVE_BOSSES)
function WBOT_CvBossDesenhar(c)
	local bs = c and WBOT_CAVE_BOSSES[c]
	local sel = bs and WBOT_CaveBossSel(c, true)
	local tit = WBOT_CRFilho("lbCvBossTit")
	if tit then
		local oK = WBOT_CROpcao(WBOT_GetCfg("WBotCaveRun") or "")
		if bs then tit:SetText((oK and oK.kill and oK.cena == c and "Quest + these bosses:") or bs.titulo or "Bosses (none checked = all)"); tit:Show() else tit:Hide() end
	end
	for i = 1, 5 do
		local cb, lb = WBOT_CRFilho("cbCvB" .. i), WBOT_CRFilho("lbCvB" .. i)
		local b = bs and bs[i]
		if cb then
			if b then cb:SetChecked(sel[i] == true); cb:Show() else cb:Hide() end
		end
		if lb then
			if b then lb:SetText(b.nome .. ((b.precisa and not bs.avulso) and " (+1, 2)" or "")); lb:Show() else lb:Hide() end
		end
	end
end

function WBOT_CvOpcao(self, i)
	local m = WBOT.cvSel and WBOT_CvModos(WBOT.cvSel)[i]
	if m == nil then return end
	local o = m[1]
	if o.off then
		self:SetChecked(false)
		uiClientMsg("WBOT: " .. o.nome .. " - " .. o.modoNome .. " is not ready yet.", true)
		return
	end
	WBOT_SetCfg("WBotCaveRun", (self:getChecked() == true) and o.chave or "")
	local bs = WBOT_CAVE_BOSSES[o.cena]
	if bs and bs.avulso and self:getChecked() == true and not o.kill then WBOT_CaveBossSalvar(o.cena, {}) end   -- v2.213: Full cave desmarca os bosses
	if WBOT.ligado and WBOT.caveRun then uiClientMsg("WBOT: the new choice starts on the next Start.", true) end
	WBOT_CRDesenhar()
end

function WBOT_CRDesenhar()
	local p = WBOT_Caves()
	if p == nil then return end
	local sel = WBOT_GetCfg("WBotCaveRun") or ""
	local oSel = WBOT_CROpcao(sel)
	if WBOT.cvSel == nil and oSel and not WBOT.cvSelVisto then
		WBOT.cvSel, WBOT.cvSelVisto = oSel.cena, true   -- abre na cave do modo escolhido
	end
	local cbSo = WBOT_CRFilho("cbCvSoRota")
	if cbSo then cbSo:SetChecked(WBOT_CvSoRotaLigado()) end
	local cbRe = WBOT_CRFilho("cbCvReset")   -- v2.49
	if cbRe then cbRe:SetChecked(WBOT_ResetLigado()) end
	local cbPt = WBOT_CRFilho("cbCvPonto")   -- v2.229
	if cbPt then cbPt:SetChecked(WBOT_GetCfg("WBotCavePonto") == "1") end
	local lista = WBOT_CvLista()
	local pags = WBOT_CvPaginas()
	WBOT.cvPag = math.max(1, math.min(pags, WBOT.cvPag or 1))
	local ini = (WBOT.cvPag - 1) * WBOT_CV_POR_PAGINA
	for i = 1, WBOT_CV_POR_PAGINA do
		local bt = WBOT_CRFilho("btCv" .. i)
		local cena = lista[ini + i]
		if bt then
			if cena then
				local nv = WBOT_CAVE_NIVEL and WBOT_CAVE_NIVEL[cena]
				local marca = (cena == WBOT.cvSel) and "> " or ""
				local rota = (WBOT_CAVE_ROTA and WBOT_CAVE_ROTA[cena]) and " *" or ""
				bt:SetText(marca .. (nv and ("Lv" .. nv .. " ") or "") .. WBOT_CaveNomeCurto(cena) .. rota)
				bt:Show()
			else
				bt:Hide()
			end
		end
	end
	local lp = WBOT_CRFilho("lbCvPag")
	if lp then lp:SetText(WBOT.cvPag .. "/" .. pags) end
	-- 3a coluna: a cave escolhida (vazia sem escolha)
	local c = WBOT.cvSel
	local info = {}
	local ls = WBOT_CRFilho("lbCvSel")
	if ls then ls:SetText(c and WBOT_CaveNome(c) or "") end
	if c then
		local nv = WBOT_CAVE_NIVEL and WBOT_CAVE_NIVEL[c]
		table.insert(info, "Level: " .. (nv and tostring(nv) or "?"))
		local e = WBOT_CAVES and WBOT_CAVES[c] and WBOT_CAVES[c][1]
		if e then table.insert(info, "Entrance: " .. (e[3] ~= "" and e[3] or "?")) end
		table.insert(info, (WBOT_CAVE_ROTA and WBOT_CAVE_ROTA[c]) and "Route: yes" or "Route: not drawn yet")
		if table.getn(WBOT_CvModos(c)) == 0 then table.insert(info, "No cave run for it yet") end
	end
	for i = 1, 5 do
		local l = WBOT_CRFilho("lbCvInfo" .. i)
		if l then l:SetText(info[i] or "") end
	end
	local modos = c and WBOT_CvModos(c) or {}
	for i = 1, 4 do
		local cb, lb = WBOT_CRFilho("cbCvOp" .. i), WBOT_CRFilho("lbCvOp" .. i)
		local m = modos[i]
		if cb then
			if m then cb:SetChecked(m[1].chave == sel and not m[1].off); cb:Show() else cb:Hide() end
		end
		if lb then
			if m then lb:SetText(m[1].modoNome); lb:Show() else lb:Hide() end
		end
	end
	WBOT_CvBossDesenhar(c)   -- v2.42
	WBOT_GqDesenhar(c)       -- v2.223
	local i1, i2 = WBOT_CRFilho("lbCRInfo"), WBOT_CRFilho("lbCRInfo2")
	local r = WBOT.caveRun
	if i1 then
		if r and WBOT.ligado then
			i1:SetText(string.format("Running: %s (runs: %d)", r.nome, r.voltas or 0))
		elseif oSel then
			i1:SetText("Chosen: " .. oSel.nome .. (oSel.bosses and " bosses" or "") .. " - Start")
		else
			i1:SetText(c and "" or "Pick a cave")
		end
	end
	if i2 then i2:SetText("* = route drawn") end
end

-- v2.3: aba Caves (o painel solto da v1.149 virou pagina da janela)
function WBOT_CavesAlternar()
	WBOT_Pagina("caves")
end

function WBOT_CavesPosicionar()
	-- (sem efeito) v2.3: a pagina tem lugar fixo na janela
end

-- v2.28: entrada como o jogador (pedido do usuario: "nao abre o dialogo com o NPC de entrada"; log do oficial: 4,5 min
-- em "Entering Fantasy Palace"). Antes: link guardado mandado direto (sem dialogo; pode desconectar e o nosso servidor
-- recusa sem o NPC falado) e o dialogo so a cada 15 s, em rodizio com o pacote WBOTI, que nao abre dialogo. Agora: sem
-- dialogo aberto, a interacao do jogo pelo tipo do NPC (uiUserHelpInteractiveByClassId; a que abre, ver Follow v1.171) a
-- cada WBOT_CAVE_ABRIR s (WBOTI a cada 4a); com o dialogo aberto, o link de entrada pelo tratador do clique no dialogo
-- (o WBOT_QEvento tambem clica quando o dialogo chega). Log CAVE entry.
WBOT_CAVE_ABRIR = 2
WBOT_CAVE_CLIQUE_PERTO = 1.2   -- v2.37: em cima do NPC para o clique simulado
-- v3.13 (Char, 30/12, Tiger Fish: 7 min pedindo e o servidor respondendo "Scenario just reached maximum amount
-- limit": a vaga e de quem pede primeiro quando a cave de alguem fecha). Dos tres jeitos de abrir o dialogo so a
-- interacao pelo tipo abria sempre (49 de 51; clique 32 de 47; pacote 1 de 47): fica so com o que abriu. Um pedido por
-- dialogo, no maximo a cada WBOT_CAVE_PEDIDO (mais rapido que isso ja derrubou a conexao em outras acoes, v1.24).
-- WBOT.caveEntrando = campo 29 do wbot_luta_<nome>.txt: quem me segue tenta entrar junto (WBOT_FollowEntraJunto).
WBOT_CAVE_PEDIDO = 1.3
function WBOT_CaveEntrando(agora)
	local e = WBOT.caveEntrando
	return (e and WBOT.ligado and agora >= e.t and agora - e.t < 3) and e.cena or 0
end

function WBOT_CaveRunEntrar(agora, run, cena, ent)
	local E = run.entrar
	if E == nil then E = {n = 0, prox = 0, clique = 0, ped = 0, rapido = true}; run.entrar = E end
	WBOT.caveEntrando = {cena = cena, t = agora}
	local dlg = uiGetglobal("layWorld.frmDialogerEx")
	local aberto = dlg and dlg:getVisible()
	local link = WBOT_CaveLink(cena)
	if aberto then
		if E.modoUlt then E.bom, E.falhas, E.modoUlt = E.modoUlt, 0, nil end
		E.semLink = E.semLink or agora + 0.6               -- 1a vez: espera o evento do dialogo trazer o link
		if agora >= E.clique and (link or agora >= E.semLink) then
			E.clique = agora + WBOT_CAVE_PEDIDO
			local ed = SAPI.GetChild(dlg, "edtdialogerTest")
			local l = link or ("RequestIntoEctype?id=" .. cena)
			if ed and layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink then
				pcall(layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink, ed, 0, l)
				WBOT.caveTent = (WBOT.caveTent or 0) + 1
				E.ped = E.ped + 1
				if WBOT_Log and (E.ped <= 3 or math.mod(E.ped, 20) == 0) then
					pcall(WBOT_Log, "CAVE entry " .. cena .. ": request " .. E.ped .. " " .. l)
				end
			end
			dlg:Hide()
			E.prox = agora + 0.5
		end
	else
		WBOT_NpcAbrirDialogo(agora, E, "entry " .. cena, ent[1], ent[2], ent[3], ent[4], ent[5])
	end
	if E.ped < 5 then WBOT_Estado(string.format("Entering %s: talking to %s", run.nome, tostring(ent[4])))
	else WBOT_Estado(string.format("Entering %s: no place yet, keeps asking (%d+)", run.nome, math.floor(E.ped / 10) * 10)) end
end

-- quem eu sigo esta pedindo para entrar numa cave: peco junto. O primeiro que entra abre a cave do time e os outros entram
-- nela sem precisar de vaga (game_server: FindMatchingEctype usa a do time). Entrei antes dele: espero la dentro.
-- true = cuidou do tick, false = apanhando: luta aqui, nil = nada
WBOT_CAVE_JUNTO = 60       -- distancia ate o seguido (fora da cave)
function WBOT_FollowEntraJunto(agora, F, m, c, x, y, dist)
	local alvo = tonumber(WBOT_OrdemCampo(m.nome, 29) or 0) or 0
	local e = alvo > 0 and WBOT_CAVES and WBOT_CAVES[alvo] and WBOT_CAVES[alvo][1]
	if not e or c == nil or m.c ~= e[4] or (c ~= alvo and (c ~= m.c or dist > WBOT_CAVE_JUNTO)) then
		if F.entra then
			F.entra = nil
			if c ~= alvo then WBOT.qCave = nil end
		end
		return nil
	end
	F.linkPend, F.npcV = nil, nil              -- o clique dele na entrada nao se repete a parte
	if agora < (WBOT.hpCaiuAte or 0) then
		WBOT_IrFim()
		WBOT.ini = {c, x, y}
		return false
	end
	if c == alvo then
		WBOT_IrFim()
		if F.entra and WBOT_Log then pcall(WBOT_Log, "FOLLOW inside " .. alvo .. " before " .. m.nome .. ": waiting") end
		F.entra, WBOT.qCave = nil, nil
		WBOT.ini = {c, x, y}
		WBOT_FollowSt("Follow: inside, waiting " .. m.nome .. " to enter")
		return true
	end
	F.entra = F.entra or {nome = WBOT_CaveNomeCurto(alvo)}
	WBOT.followViagem, WBOT.qCave = agora + 2, alvo
	local ent = {e[4], e[5], e[6], e[3], e[2]}
	if WBOT_QDist(ent) > WBOT_Q_PERTO_NPC then
		WBOT_QIr(agora, ent)
		WBOT_FollowSt("Follow: going to the entrance to try with " .. m.nome)
	else
		WBOT_IrFim()
		WBOT_CaveRunEntrar(agora, F.entra, alvo, ent)
		WBOT_FollowSt("Follow: trying to enter with " .. m.nome)
	end
	return true
end

-- v2.37 (pedido do usuario: abrir o dialogo COM O BOT, por clique simulado ou pela interacao perto do NPC, sem mexer
-- no NPC; o Func "talk;" posto no npc.csv do 003 na v2.28 foi desfeito): em rodizio, interacao pelo tipo / clique
-- simulado em cima do NPC (anda ate a posicao dele e clica com o direito no centro da tela, como no White Parrot,
-- v1.143; precisa do WBOT.bat aberto) / pacote do clique (WBOTI). v2.44: funcao comum da entrada e da saida da cave
-- (E = estado {n, prox}; rotulo so para o log). Chamar so com o dialogo fechado.
WBOT_NPC_PROX_TENTATIVAS = 3
WBOT_NPC_VARRE = {{0, -50}, {35, -40}, {-35, -40}, {0, -90}, {55, -70}, {-55, -70}, {50, 0}, {-50, 0},
	{0, -130}, {80, -110}, {-80, -110}, {0, 35}}

function WBOT_NpcAbrirDialogo(agora, E, rotulo, cena, x, y, nome, tipo)
	if agora < (E.prox or 0) then return end
	E.prox = agora + WBOT_CAVE_ABRIR
	E.n = (E.n or 0) + 1
	local ids = WBOT_RotaObjs(tipo)
	-- v2.69 (pedido do usuario): primeiro so a interacao por proximidade (WBOT_NPC_PROX_TENTATIVAS vezes); nao abriu =
	-- vai ate a coordenada exata do NPC e clica (centro e em volta), alternando com o pacote do clique quando ha o id
	local modo
	if E.bom and (E.falhas or 0) >= 3 then E.bom, E.falhas = nil, 0 end
	if E.bom then                              -- v3.13: o jeito que abriu da ultima vez
		modo = E.bom
		E.falhas = (E.falhas or 0) + 1
		E.prox = agora + 1.2
	elseif E.n <= WBOT_NPC_PROX_TENTATIVAS then
		modo = 1
	else
		-- v2.162 (log do Char14 na Laurel: so a interacao abria e ela so era tentada 3 vezes; o resto ficava em
		-- "going on top" a 1,4 do NPC): rodizio sem fim interacao / clique / pacote
		local k = math.mod(E.n - WBOT_NPC_PROX_TENTATIVAS, 3)
		if k == 1 then modo = 1 elseif k == 2 or not ids[1] then modo = 2 else modo = 0 end
	end
	if E.rapido then E.modoUlt = modo end
	local loga = E.bom == nil or math.mod(E.n, 20) == 0
	if modo == 2 then
		local _, mx, my = WBOT_Posicao()
		local dd = mx and math.sqrt((mx - x) * (mx - x) + (my - y) * (my - y)) or 99
		-- v2.162: nao chega mais perto (NPC num degrau, 1,4) = clica dali, sem gastar 6 s por volta
		if dd > WBOT_CAVE_CLIQUE_PERTO and (E.anda or 0) < 3 and dd < (E.ddAnda or 99) - 0.2 then
			E.anda = (E.anda or 0) + 1
			E.ddAnda = dd
			E.n, E.prox = E.n - 1, agora + 1.5      -- volta para o clique depois de chegar
			pcall(WBOT_Andar, "cave:npc", cena, x, y)
			if WBOT_Log then pcall(WBOT_Log, string.format("CAVE %s: going on top of %s (%.1f away)", rotulo, tostring(nome), dd)) end
		else
			E.anda, E.ddAnda = 0, nil
			pcall(WBOT_AlvoSet, 0)
			-- v2.68 (Skull Herald da BC num degrau atras do personagem: o clique no centro pega o proprio personagem):
			-- alterna o centro com cliques direitos em volta, perto do centro (WBOT_NPC_VARRE)
			E.clk = (E.clk or 0) + 1
			local vs = WBOT_NPC_VARRE
			local j = (E.clk - 1) - (table.getn(vs) + 1) * math.floor((E.clk - 1) / (table.getn(vs) + 1))
			if j == 0 or vs == nil then
				uiSendTestEvent("WBOTC")
				if WBOT_Log then pcall(WBOT_Log, string.format("CAVE %s: open try %d right click on %s (%.1f away)", rotulo, E.n, tostring(nome), dd)) end
			else
				local o = vs[j]
				WBOT.cliqueT = WBOT_Agora(); uiSendTestEvent("WBOTER" .. o[1] .. "," .. o[2])
				uiSendTestEvent("WBOTK")
				if WBOT_Log then pcall(WBOT_Log, string.format("CAVE %s: open try %d right click on %s screen %+d,%+d", rotulo, E.n, tostring(nome), o[1], o[2])) end
			end
		end
	elseif modo == 0 and ids[1] then
		pcall(WBOT_AlvoSet, ids[1])
		uiSendTestEvent("WBOTI" .. ids[1])
		if WBOT_Log then pcall(WBOT_Log, "CAVE " .. rotulo .. ": open try " .. E.n .. " WBOTI" .. ids[1]) end
	elseif uiUserHelpInteractiveByClassId then
		pcall(uiUserHelpInteractiveByClassId, tipo)
		if WBOT_Log and loga then pcall(WBOT_Log, "CAVE " .. rotulo .. ": open try " .. E.n .. " talk " .. tostring(tipo)
			.. " objs " .. table.getn(ids)) end
	end
end

-- ===== v2.229 (pedido do usuario): "Hunt point after cave": acabou o que havia para fazer na cave (full = 1 volta;
-- quest de guilda = ate o limite do dia; com repeticao = ate o servidor recusar a entrada) = vai ao ponto gravado no
-- "Set here" (com teleporte, como a ida a cave) e vira o bot normal ali. WBotCavePonto = caixa; WBotCaveFeita = ja estou
-- no ponto (depois de -wbotr / queda o bot volta ao ponto, nao a cave; Start na mao faz a cave de novo).
WBOT_HUNT_RECUSAS = 30      -- v3.13: 15 -> 30 (os pedidos ficaram mais rapidos)
WBOT_HUNT_CHEGOU = 8

function WBOT_CavePontoClique(self)
	local sim = self:getChecked() == true
	WBOT_SetCfg("WBotCavePonto", sim and "1" or "0")
	if sim then
		if WBOT_QPontoLer() == nil then
			uiClientMsg("WBOT: no hunt point yet: go to the place and click \"Set here\" (next to Start).", true)
		end
		if WBOT_GetCfg("WBotGqPega") == "1" then WBOT_SetCfg("WBotGqRep", "1") end   -- guilda: todas as vezes possiveis
	end
	WBOT_CRDesenhar()
end

function WBOT_HuntDepois(motivo)
	if WBOT_GetCfg("WBotCavePonto") ~= "1" then return false end
	local p = WBOT_QPontoLer()
	if p == nil then
		uiClientMsg("WBOT: Hunt point after cave: no point set (Set here).", true)
		return false
	end
	WBOT.caveRun = nil
	WBOT.qCave, WBOT.qCaveDentro, WBOT.qSair, WBOT.qSairE, WBOT.qRota, WBOT.caveFim = nil, nil, nil, nil, nil, nil
	WBOT.semCaca, WBOT.reset = false, nil
	if WBOT.gqG then WBOT_GqFechar() end
	WBOT_SetCfg("WBotCaveFeita", "1")
	WBOT_HuntComecar(p)
	uiClientMsg("WBOT: " .. motivo .. ". Going to the hunt point.", true)
	if WBOT_Log then pcall(WBOT_Log, string.format("CAVE %s: hunt point %d %d,%d", motivo, p[1], p[2], p[3])) end
	pcall(WBOT_CRDesenhar)
	return true
end

function WBOT_HuntComecar(p)
	if WBOT.follow then WBOT.follow.qDest, WBOT.follow.tele, WBOT.follow.plano = nil, nil, nil end
	WBOT.qIndo = nil
	WBOT.huntIr = {p[1], p[2], p[3], "hunt point"}
	WBOT.ini = {p[1], p[2], p[3]}
	WBOT.voltando, WBOT.voltaLuta = false, false
	WBOT_IrFim()
	WBOT_Estado("Going to the hunt point")
end

-- true = andando; false = caca / luta aqui (chegou, ou apanhando no caminho)
function WBOT_HuntIr(agora)
	local p = WBOT.huntIr
	local c, x, y = WBOT_Posicao()
	if c == nil then return true end
	WBOT.semCaca = false
	if WBOT_Apanhando(agora) and WBOT_FbRevida(agora, false) then
		WBOT_IrFim()
		WBOT.qIndo = nil
		WBOT.ini = {c, x, y}
		return false
	end
	local d = c == p[1] and WBOT_QDist(p) or 99999
	if d <= WBOT_HUNT_CHEGOU then
		WBOT_IrFim()
		WBOT.huntIr = nil
		WBOT.ini = {p[1], p[2], p[3]}
		WBOT_Estado("At the hunt point")
		return false
	end
	local id = WBOT_AlvoInfo()
	if id and id ~= 0 then pcall(WBOT_AlvoSet, 0) end
	if c ~= p[1] and WBOT_FollowEhCave(c) and WBOT_QSairCave(agora, p[1], p[2], p[3]) then return true end
	WBOT.ini = {p[1], p[2], p[3]}
	-- v2.250 (print e log do Char11 24/12): a quest de guilda acabou dentro da Guild Demesne, e de la so se sai pelo
	-- Janitor: o auto path do jogo para outro mapa falhava sem parar
	if c == WBOT_GQ_CENA and p[1] ~= c and agora >= (WBOT.huntJanitorFora or 0) then
		WBOT.gqRepu = nil
		local r = WBOT_GqPasso(agora, "sair")
		if r == nil then
			WBOT_Estado("Going to the hunt point: leaving the Guild Demesne")
			return true
		end
		WBOT.qIndo = nil
		if r == "nao" then WBOT.huntJanitorFora = agora + 60 end      -- nao abriu: Token / Charm, e tenta de novo depois
	end
	if WBOT_QIr(agora, p) == "stuck" then          -- sem caminho para esse mapa: "Going back" da caca normal
		WBOT.huntIr = nil
		WBOT.huntSemAte = agora + 600
		WBOT.voltando = true
		return false
	end
	WBOT_Estado("Going to the hunt point" .. (d >= 99999 and " (other map)" or string.format(" (%d)", math.floor(d))))
	return true
end

-- tick do cave run: true = cuidando (o tick para); false = caca ali (WBOT.ini = ponto)
function WBOT_CaveRun(agora)
	local run = WBOT.caveRun
	local cena = run.cena
	if WBOT_CaveVarSync() then WBOT.qRota = nil end   -- v2.15
	local cc, cx, cy = WBOT_Posicao()
	if cc == nil then return true end
	if agora >= (run.desenho or 0) then
		run.desenho = agora + 1
		pcall(WBOT_CRDesenhar)
	end
	if cc == cena then
		if agora >= (run.timeProx or 0) then   -- v2.49: com quem estou no time (para refazer depois do reset)
			run.timeProx = agora + 1
			run.time = WBOT_ResetTime()
		end
		if not run.dentro then
			run.dentro, run.ini = true, {cc, cx, cy}
			run.entrar = nil
			WBOT.qCave, WBOT.qSair, WBOT.qSairN = nil, nil, 0
			WBOT_IrFim()
			if WBOT_Log then pcall(WBOT_Log, "CAVERUN inside " .. cena .. " (run " .. (run.voltas + 1) .. ")") end
		end
		local rota = WBOT_CAVE_ROTA and WBOT_CAVE_ROTA[cena]
		if run.soEntra or rota == nil then   -- cave sem rota: caca a partir da entrada
			WBOT.ini = run.ini
			return false
		end
		if WBOT.caveFim and (WBOT.caveFim[cena] or 0) > agora then
			WBOT_SfDentro(agora, run, cc, cx, cy, true)   -- v2.288
			-- v2.281: Bamboo Valley: a estela fica ao lado do boss: nao espera a vida para sair
			if not (WBOT_BvLigado(run) and run.estela ~= "fim" and not WBOT_FollowApanhando(agora))
					and WBOT_SairComVida(agora, "run" .. run.voltas) then return false end   -- v2.20
			-- v2.213: bosses escolhidos: a saida pode ser longe, com mobs no caminho: apanhando, luta e depois segue
			-- v2.242: em todo modo menos o speed run (na HH saiu arrastando a cave inteira)
			if run.modo ~= "S" and WBOT_FbRevida(agora, true) then
				local calma = WBOT_FollowApanhando(agora) and "luta" or WBOT_CaveCalma(agora)
				if calma then
					WBOT.ini = {cc, cx, cy}
					WBOT.semCaca = calma ~= "luta"
					WBOT_IrFim()
					if calma ~= "luta" then return true end
					WBOT_Estado("Leaving cave: fighting (under attack)")
					return false
				end
			end
			if WBOT_BvLigado(run) then
				if WBOT_BvEstela(agora, run, cc, cx, cy) then return true end   -- v2.281
			elseif run.kill and WBOT_SairComItem(agora, cc, cx, cy) then return true end
			local ent = WBOT_CAVES and WBOT_CAVES[cena] and WBOT_CAVES[cena][1]
			if ent and WBOT_QSairCave(agora, ent[4], ent[5], ent[6]) then
				WBOT_Estado(string.format("Cave run %d: route done, leaving", run.voltas + 1))
				return true
			end
			WBOT_Desligar("Cave run: route done (exit unknown)")
			return true
		end
		-- v2.288: time sem fada, 2 mortes ou 3 min sem encher a vida: sai para comprar pocao
		local sf = WBOT_SfDentro(agora, run, cc, cx, cy)
		if sf then return sf ~= "luta" end
		WBOT.qSair = nil
		return WBOT_QRotaCave(agora, cena, {nomes = {}})
	end
	-- fora da cave
	if run.dentro and run.sfSai then        -- v2.288: saiu so para comprar: a volta nao acabou
		run.dentro, run.ini, run.sfSai, run.sfForte = false, nil, nil, true
		WBOT.qRota, WBOT.qSair, WBOT.qSairN, WBOT.qSairE = nil, nil, 0, nil
		WBOT_IrFim()
	end
	if run.dentro and WBOT_SfFora(agora, run) then   -- v2.288: terminou a cave sem fada: repoe a pocao
		if WBOT.caveFim and (WBOT.caveFim[cena] or 0) > agora then WBOT.caveFim[cena] = agora + 1800 end
		return true
	end
	if run.dentro then
		run.dentro, run.ini = false, nil
		run.voltas = run.voltas + 1
		local fimRota = WBOT.caveFim and (WBOT.caveFim[cena] or 0) > agora
		if WBOT.caveFim then WBOT.caveFim[cena] = nil end
		WBOT.qRota, WBOT.qSair, WBOT.qSairN = nil, nil, 0
		if WBOT_Log then pcall(WBOT_Log, "CAVERUN left " .. cena .. " (runs " .. run.voltas .. ")") end
		WBOT.qSairE = nil   -- v2.49
		if WBOT_BvLigado(run) then WBOT_BvSaiu(agora, run, fimRota) return true end   -- v2.281
		if WBOT_GqLigado(run) then   -- v2.223: Guild Token e entrega
			WBOT_GqSaiu(agora, run, fimRota)
			return true
		end
		if run.rotN and run.voltas >= run.rotN then   -- v3.5: lista "On start" do time: ja deu as voltas pedidas
			WBOT_Desligar(string.format("Team list: %d run(s) of %s done", run.voltas, run.nome))
			return true
		end
		if WBOT_ResetLigado() then   -- v2.49: reset antes de entrar de novo (tambem no modo full: o run repete)
			WBOT_ResetComecar(agora, run.time)
			run.esperaAte = agora + WBOT_CAVERUN_ESPERA
			return true
		end
		if run.modo == "F" then
			if WBOT_HuntDepois("cave done: " .. run.nome) then return true end   -- v2.229
			WBOT_Desligar(string.format("Cave done: %s", run.nome))
			return true
		end
		run.esperaAte = agora + WBOT_CAVERUN_ESPERA
	end
	if agora < (run.esperaAte or 0) then
		WBOT_IrFim()
		WBOT_Estado(string.format("Cave run: %d done, entering again", run.voltas))
		return true
	end
	if agora < (WBOT.hpCaiuAte or 0) and WBOT_FbRevida(agora) and not WBOT_PertoDoBoss(cena, cc, cx, cy) then   -- apanhando no caminho: luta ali
		WBOT_IrFim()
		WBOT.ini = {cc, cx, cy}
		return false
	end
	if WBOT_BvLigado(run) then                          -- v2.281: Bamboo Valley: pega / caca / entrega fora da cave
		local rb = WBOT_BvCaveRun(agora, run)
		if rb ~= nil then return rb end
	end
	if WBOT_GqCaveRun(agora, run) then return true end   -- v2.223: quest de guilda (pegar / entregar / esperar quem segue)
	local e = WBOT_CAVES and WBOT_CAVES[cena] and WBOT_CAVES[cena][1]
	if e == nil then
		WBOT_Desligar("Cave run: entrance unknown")
		return true
	end
	local ent = {e[4], e[5], e[6], e[3], e[2]}
	if WBOT_QSairCave(agora, ent[1]) then return true end   -- esta em outra cave
	if WBOT_SfFora(agora, run, true) then return true end  -- v2.288: antes de entrar, time sem fada: pocao
	WBOT.qCave = cena
	local d = 99999
	if cc == ent[1] then d = WBOT_QDist(ent) end
	if d > WBOT_Q_PERTO_NPC then
		local id = WBOT_AlvoInfo()
		if id and id ~= 0 then pcall(WBOT_AlvoSet, 0) end
		-- v2.226 (usuario: "mandou pra area de HH, pra ir na cave de SC andando"): escolhe a estacao pela distancia
		-- andando de verdade, nao em linha reta (a West Suburb fica atras da montanha)
		-- v2.242: corredor com boss antes da entrada (HH): passa rente a parede, sem parar para lutar
		if WBOT_Chegada(agora, cena, 1) then
			-- v2.265: o teleporte que me trouxe ate aqui ja acabou (o fim dele e visto no WBOT_QIr, que nao roda aqui): sem
			-- isto, no fim dos pontos o bot voltava a estacao de saida
			if WBOT.follow and WBOT.follow.tele then
				WBOT.follow.tele, WBOT.follow.plano = nil, nil
				WBOT_QEsconde("layWorld.frmDialogerEx")
			end
			WBOT_Estado(string.format("Going to %s entrance, %s (%d)", run.nome,
				WBOT_CAVE_CHEGADA[cena].bx and "around the boss" or "by the shortcut", math.floor(d)))
			return true
		end
		WBOT.viagemTerreno = true
		local okIr, ir = pcall(WBOT_QIr, agora, ent)
		WBOT.viagemTerreno = nil
		if not okIr then error(ir, 0) end
		local F = WBOT.follow
		local es = ir == "travel" and F and F.tele and WBOT_ESTACOES and WBOT_ESTACOES[F.tele.de]
		WBOT_Estado(string.format(es and ("Going to %s entrance by " .. es[5] .. " (%s)") or "Going to %s entrance (%s)", run.nome, d >= 99999 and "other map" or tostring(math.floor(d))))
	else
		WBOT_IrFim()
		-- v2.229: "todas as vezes possiveis": o servidor nao deixa mais entrar (limite de caves por hora)
		run.tent0 = run.entrar and run.tent0 or (WBOT.caveTent or 0)
		if run.voltas > 0 and (WBOT.caveTent or 0) - run.tent0 >= WBOT_HUNT_RECUSAS
				and WBOT_HuntDepois(string.format("%s refused %d entries after %d run(s)", run.nome, WBOT_HUNT_RECUSAS, run.voltas)) then return true end
		WBOT_CaveRunEntrar(agora, run, cena, ent)
	end
	return true
end
