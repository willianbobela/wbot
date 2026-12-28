-- WBOT modulo 02_movimento: Andar (WBOT_Ir), fila de acoes, montaria e posicao.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

function WBOT_Posicao()
	local c, x, y = uiWorldMap_GetSelfCurSceneInfo()
	if c == nil or x == nil or y == nil then return nil end
	return c, x, y
end

function WBOT_Distancia()
	if WBOT.ini == nil then return 0 end
	local c, x, y = WBOT_Posicao()
	if c == nil then return 0 end
	if c ~= WBOT.ini[1] then return 99999 end
	local dx, dy = x - WBOT.ini[2], y - WBOT.ini[3]
	return math.sqrt(dx * dx + dy * dy)
end

-- v1.34: auto path com inicio e fim. Antes o pedido de caminho se repetia a cada 3 s enquanto estava longe, e cada
-- pedido novo reiniciava o caminho (o personagem ficava "tentando sem parar"). Agora:
--   inicio = pede o caminho UMA vez para cada destino (chave);
--   no caminho = so acompanha a posicao (andou mais que WBOT_ANDA_MOVEU desde a ultima marca, ou trocou de mapa);
--   parado por WBOT_ANDA_PARADO s sem chegar = pede de novo (no maximo a cada WBOT_ANDA_PARADO s);
--   fim = quem chama confere a distancia e chama WBOT_IrFim() ao chegar.
WBOT_ANDA_MOVEU = 3          -- unidades andadas que contam como "esta andando"
WBOT_ANDA_PARADO = 6         -- s parado (sem chegar) antes de pedir o caminho de novo
-- ----- v1.36: montaria no auto path -----
-- caixa "Mount / key" (WBotMontar + campo ebMonta = WBotMonta): antes de cada caminho, se nao estiver montado, aperta a
-- tecla da montaria e espera o efeito de montaria aparecer; so entao pede o caminho. Toda montaria (246 itens "Ride" do
-- item.csv) poe o efeito 2001 "Riding Skill" (icone ic_ride_001).
WBOT_EFEITO_MONTARIA = 2001
WBOT_MONTAR_ESPERA = 8       -- s esperando o efeito de montaria depois de apertar a tecla (a montaria leva ~3 s)

function WBOT_MontaClique(self)
	WBOT_SetCfg("WBotMontar", (self:getChecked() == true) and "1" or "0")
end

function WBOT_MontaTecla()
	if WBOT_GetCfg("WBotMontar") ~= "1" then return nil end
	local eb = WBOT_Filho("ebMonta")
	local t = eb and eb:getText()
	if t == nil then t = WBOT_GetCfg("WBotMonta") end
	t = string.upper(string.gsub(t or "", "%s", ""))
	if t == "" then return nil end
	return t
end

-- true se o efeito de montaria esta na lista de efeitos do personagem
-- v2.31: voo guiado do servidor (ilhas e Teleport Pillars do Devil Realm): o jogador tem a marca 20176 (Island Flight)
-- enquanto o servidor o leva pela rota; o bot so espera (andar ou atacar tiraria o personagem do caminho)
WBOT_EFEITO_VOO = 20176
function WBOT_EmVoo()
	local lista = uiGetMyInfo("EffectList")
	if type(lista) ~= "table" then return false end
	for _, e in pairs(lista) do
		if tonumber(e) == WBOT_EFEITO_VOO then return true end
	end
	return false
end
function WBOT_Montado()
	local lista = uiGetMyInfo("EffectList")
	if type(lista) ~= "table" then return false end
	local icone = nil
	if uiSkill_GetEffectClassInfo then
		local _, ic = uiSkill_GetEffectClassInfo(WBOT_EFEITO_MONTARIA)
		icone = ic
	end
	for _, e in pairs(lista) do
		e = tonumber(e)
		if e == WBOT_EFEITO_MONTARIA then return true end
		if e and icone and uiSkill_GetEffectClassInfo then
			local _, ic = uiSkill_GetEffectClassInfo(e)
			if ic == icone then return true end
		end
	end
	return false
end

-- botao de qualquer barra de atalho cuja tecla (Keys) e "tecla" (letras, numeros, SHIFT+R...): mesmo mapa de
-- eventos do shortcut_ex.lua (LOCAL_SHORTCUT_EVENT_MAP)
-- ===== v2.0: UNICO lugar que pede caminho ao jogo (uiWorldMap_AutoWalk / uiTaskActiveLocate) =====
-- Cada pedido diz QUEM mandou andar (fonte). O log (wbot_follow_<nome>.txt, sempre ligado) registra a troca de dono e
-- de destino; se dois donos se alternam WBOT_ANDAR_TROCAS vezes em WBOT_VIGIA_JANELA s (um manda ir para la, outro
-- manda voltar), registra "LOOP walk a <-> b". hint (opcional) = nome para o auto path do jogo (uiTaskActiveLocate).
WBOT_ANDAR_TROCAS = 10

function WBOT_Andar(fonte, cena, x, y, hint)
	if x == nil or y == nil then return end
	if WBOT.descSit then WBOT_DescLevantar(WBOT_Agora()) end   -- v2.239: sentado (X) recuperando: levanta antes de andar
	if WBOT.segura and string.sub(tostring(fonte), 1, 5) ~= "ordem" then return end   -- v2.234: Hold: ninguem tira do lugar
	local agora = WBOT_Agora()
	local M = WBOT.mover
	local mudou = M == nil or M.fonte ~= fonte or M.cena ~= cena or math.abs((M.x or 0) - x) + math.abs((M.y or 0) - y) > 8
	if M and M.fonte ~= fonte then
		WBOT.moverTrocas = WBOT.moverTrocas or {}
		local a, b = M.fonte, fonte
		if b < a then a, b = b, a end
		table.insert(WBOT.moverTrocas, {agora, a, b})
		while WBOT.moverTrocas[1] and agora - WBOT.moverTrocas[1][1] > (WBOT_VIGIA_JANELA or 20) do
			table.remove(WBOT.moverTrocas, 1)
		end
		local n = 0
		for _, t in ipairs(WBOT.moverTrocas) do if t[2] == a and t[3] == b then n = n + 1 end end
		if n >= WBOT_ANDAR_TROCAS then
			WBOT.moverTrocas = {}
			if WBOT_Log then pcall(WBOT_Log, string.format("LOOP walk %s <-> %s (%d in %d s)", a, b, n, WBOT_VIGIA_JANELA or 20)) end
		end
	end
	if mudou and WBOT_Log then
		pcall(WBOT_Log, string.format("WALK %s -> %s %d,%d", tostring(fonte), tostring(cena), math.floor(x), math.floor(y)))
	end
	WBOT.mover = {fonte = fonte, cena = cena, x = x, y = y, quando = agora}
	if hint and uiTaskActiveLocate then return uiTaskActiveLocate(cena, x, y, hint) end
	return uiWorldMap_AutoWalk(cena, math.floor(x + 0.5), math.floor(y + 0.5))   -- v2.12: arredonda (antes cortava)
end

-- ===== v2.2: PERSEGUIR um alvo que anda (lider do time, seguido do Follow) =====
-- Teste do usuario (v2.1): o membro mandava a posicao do lider a cada 1,5 s; cada pedido faz o jogo planejar a rota de
-- novo e, longe (100+) com curvas, o personagem nunca saia do lugar. Agora so pede de novo quando:
--   nao ha pedido para essa fonte; ou o destino andou mais que max(WBOT_PERSEGUIR_MIN, 25% da distancia);
--   ou parei (andei < WBOT_PERSEGUIR_PARADO em WBOT_PERSEGUIR_ESPERA s); e nunca antes de WBOT_PERSEGUIR_INTERVALO s.
WBOT_PERSEGUIR_INTERVALO = 4
WBOT_PERSEGUIR_MIN = 10
WBOT_PERSEGUIR_PARADO = 2
WBOT_PERSEGUIR_ESPERA = 4
WBOT_PERSEGUIR_RAPIDO = 0.5

-- true = pediu agora
function WBOT_Perseguir(agora, fonte, cena, x, y, rapido)
	if x == nil or y == nil then return false end
	local c, mx, my = WBOT_Posicao()
	if c == nil then return false end
	local P = WBOT.perseguir
	if P and P.fonte ~= fonte then P = nil end
	local pedir = P == nil or P.cena ~= cena
	-- v2.206: outro pedido de caminho (ida ao NPC, rota) veio depois do meu = o personagem vai para la, nao para ele
	local MV = WBOT.mover
	if not pedir and MV and MV.fonte ~= fonte and (MV.quando or 0) > (P.quando or 0) then pedir = true end
	local dmim = math.sqrt((x - mx) * (x - mx) + (y - my) * (y - my))
	local dmov = P and math.sqrt((x - P.x) * (x - P.x) + (y - P.y) * (y - P.y)) or 0
	-- cheguei no destino pedido e ele ja saiu de la: pede de novo na hora (sem isso fico parado esperando)
	if not pedir and math.sqrt((P.x - mx) * (P.x - mx) + (P.y - my) * (P.y - my)) <= 3 and dmov > 2 then pedir = true end
	-- perto (< 25) o intervalo e curto: andar curto nao sofre com o replanejamento; longe, WBOT_PERSEGUIR_INTERVALO
	local intervalo = dmim < 25 and 1.5 or WBOT_PERSEGUIR_INTERVALO
	-- v2.130: rapido (Follow na cave: andar reto, sem replanejar) = de novo a cada 0,5 s se ele andou 2
	if rapido then intervalo = WBOT_PERSEGUIR_RAPIDO end
	if not pedir and agora - P.quando >= intervalo then
		if dmov > (rapido and 2 or math.max(dmim < 25 and 3 or WBOT_PERSEGUIR_MIN, dmim * 0.25)) then pedir = true end
		-- parado: compara com onde eu estava ha WBOT_PERSEGUIR_ESPERA s
		if agora - (P.marcaT or P.quando) >= WBOT_PERSEGUIR_ESPERA then
			local andei = math.sqrt((mx - (P.marcaX or mx)) * (mx - (P.marcaX or mx)) + (my - (P.marcaY or my)) * (my - (P.marcaY or my)))
			if andei < WBOT_PERSEGUIR_PARADO then pedir = true end
			P.marcaT, P.marcaX, P.marcaY = agora, mx, my
		end
	end
	if not pedir then return false end
	WBOT.perseguir = {fonte = fonte, cena = cena, x = x, y = y, quando = agora, marcaT = agora, marcaX = mx, marcaY = my}
	pcall(WBOT_Andar, fonte, cena, x, y)
	return true
end

function WBOT_PerseguirFim()
	WBOT.perseguir = nil
end

-- v2.142: todos os botoes de atalho: {{grupo, indice, evento da tecla}} (barras 1-4 e a barra principal visivel)
function WBOT_ListaAtalhos()
	local lista = {}
	for g = 1, 4 do
		local grupo = uiGetglobal("layWorld.ShortcutGroup" .. g)
		if grupo then
			for i = 1, 12 do
				local ev
				if g == 1 then ev = string.format("Shortcut(16,%d)", i)
				elseif g == 2 then ev = string.format("Shortcut(16,%d)", 12 + i)
				elseif g == 3 then ev = string.format("Shortcut(%d,23)", 3 + i)
				else ev = string.format("Shortcut(%d,24)", 3 + i) end
				table.insert(lista, {grupo, i, ev})
			end
		end
	end
	for g = 1, 3 do
		local grupo = uiGetglobal("layWorld.frmSystemButtonEx.MainBarShortcutGroup" .. g)
		if grupo and grupo:getVisible() then
			for i = 1, 10 do table.insert(lista, {grupo, i, string.format("MainShortcut(%d)", math.mod(i, 10))}) end
		end
	end
	return lista
end

function WBOT_BotaoDaTecla(tecla)
	local lista = WBOT_ListaAtalhos()
	for _, v in ipairs(lista) do
		local nome = uiHotkeyGetHotkeyName and uiHotkeyGetHotkeyName(v[3])
		if nome and string.upper(string.gsub(nome, "%s", "")) == tecla then
			local bt = SAPI.GetChild(v[1], "btShortcut" .. v[2])
			if bt then return bt end
		end
	end
	-- numero sem tecla configurada: barra principal
	if tonumber(tecla) then return WBOT_Botao(tecla) end
	return nil
end

-- v2.217: segundos que a montaria do atalho leva para montar (item.dat; WBOT_MONTA_LENTA_O/_N so tem as de mais de 1 s)
function WBOT_MontaTempo()
	local tecla = WBOT_MontaTecla()
	local bt = tecla and WBOT_BotaoDaTecla(tecla)
	local ok, cid = pcall(function() return bt:Get(EV_UI_SHORTCUT_CLASSID_KEY) end)
	cid = ok and tonumber(cid or 0) or 0
	local t
	if WBOT_FORM_OBJ == nil then t = WBOT_MONTA_LENTA_N else t = WBOT_MONTA_LENTA_O end
	return t and t[cid] or 1
end

-- v2.224 (pedido do usuario): dentro de cave o jogo so deixa montar com a montaria +7 ou mais, ou com o Rider's Charm
-- 5982 em efeito (8000). O + vem do SmithingLevel do item do atalho (o campo que a janela do Blacksmith usa). Sem
-- conseguir ler o +: tenta uma vez por ida a cave; nao montou = a pe ate sair dela (WBOT.montaCaveNao = cena).
WBOT_MONTA_CAVE_PLUS = 7
WBOT_EFEITO_MONTA_CAVE = 8000

-- + da montaria da tecla "Mount / key" ou nil (nao deu para ler)
function WBOT_MontaPlus()
	local tecla = WBOT_MontaTecla()
	local bt = tecla and WBOT_BotaoDaTecla(tecla)
	if bt == nil then return nil end
	local ok, oid, cid = pcall(function() return bt:Get(EV_UI_SHORTCUT_OBJECTID_KEY), bt:Get(EV_UI_SHORTCUT_CLASSID_KEY) end)
	if not ok then return nil end
	local function ler(id)
		if id == nil or tonumber(id) == 0 then return nil end
		local ok2, it = pcall(uiItemGetBagItemInfoByObjectId, id)
		if ok2 and type(it) == "table" then return tonumber(it.SmithingLevel) end
		return nil
	end
	local v = ler(oid)
	if v == nil and tonumber(cid or 0) ~= 0 then        -- atalho com o id de objeto velho: acha pelo tipo
		local ok3, _, o = pcall(WBOT_AcharItem, tonumber(cid))
		if ok3 then v = ler(o) end
	end
	return v
end

-- posso montar onde estou? (fora de cave: sempre)
function WBOT_MontaPode()
	local c = WBOT_Posicao()
	if c == nil or not WBOT_FollowEhCave(c) then
		if c then WBOT.montaCaveNao, WBOT.montaCaveLog = nil, nil end
		return true
	end
	local lista = uiGetMyInfo("EffectList")
	if type(lista) == "table" then
		for _, e in pairs(lista) do if tonumber(e) == WBOT_EFEITO_MONTA_CAVE then return true end end
	end
	local p = WBOT_MontaPlus()
	local pode
	if p == nil then pode = WBOT.montaCaveNao ~= c else pode = p >= WBOT_MONTA_CAVE_PLUS end
	local txt = c .. (p and (" +" .. p) or " +?") .. (pode and " can mount" or " on foot")
	if WBOT.montaCaveLog ~= txt then
		WBOT.montaCaveLog = txt
		if WBOT_Log then pcall(WBOT_Log, "CAVE mount: map " .. txt) end
	end
	return pode
end

-- s esperando o efeito depois de apertar: montaria de 5 s nao pode ser apertada de novo aos 4 (cancelava)
function WBOT_MontaEspera()
	return math.max(4, WBOT_MontaTempo() + 2)
end

-- aperta a tecla da montaria; false = nao achou o botao (ou vazio)
function WBOT_ApertarMontaria(tecla)
	local bt = WBOT_BotaoDaTecla(tecla)
	if bt == nil or WBOT_Recarga(bt) == nil then return false end
	Shortcut_TemplateShortcutShortcutButton_Process(bt, true)
	-- v2.271: parado montando nao e "travado" (55_destrava). Esta funcao tambem aperta o Charm / Token: so a montaria conta
	local tm = WBOT_MontaTecla()
	if tm and WBOT_BotaoDaTecla(tm) == bt then WBOT.montandoAte = WBOT_Agora() + WBOT_MontaEspera() end
	return true
end

-- v2.271 (log do Char26, 27/12): tirar uma peca (destravar) baixa a vida maxima e a vida: nao e pancada
function WBOT_HpDePeca(agora, maxAgora, maxAntes)
	return agora < (WBOT.pecaHpAte or 0) or (tonumber(maxAgora) ~= nil and tonumber(maxAntes) ~= nil and tonumber(maxAgora) < tonumber(maxAntes))
end

-- v1.39: chegou (ou vai lutar) montado -> aperta a tecla da montaria de novo para descer; espera o efeito de montaria
-- sumir (nova tentativa a cada WBOT_DESMONTAR_ESPERA s, no maximo WBOT_DESMONTAR_MAX vezes). true = descendo (o tick para)
WBOT_DESMONTAR_ESPERA = 3
WBOT_DESMONTAR_MAX = 3

function WBOT_Desmontar(agora)
	if WBOT_Correndo(agora) then return false end   -- v2.228: voltando depois de morrer: nao desce
	-- v1.168: no Follow so desce quando o seguido esta em batalha (ou eu apanhando) e eu perto dele
	if agora < (WBOT.followMontadoAte or 0) then return false end
	local tecla = WBOT_MontaTecla()
	if tecla == nil or not WBOT_Montado() then
		WBOT.desmontarAte, WBOT.desmontarN = nil, 0
		return false
	end
	if (WBOT.desmontarN or 0) >= WBOT_DESMONTAR_MAX and agora >= (WBOT.desmontarAte or 0) then
		return false                          -- a tecla nao desmonta: desiste ate descer de outro jeito
	end
	if WBOT.desmontarAte == nil or agora >= WBOT.desmontarAte then
		if not WBOT_ApertarMontaria(tecla) then return false end
		WBOT.desmontarAte = agora + WBOT_DESMONTAR_ESPERA
		WBOT.desmontarN = (WBOT.desmontarN or 0) + 1
	end
	WBOT_Estado("Dismounting")
	return true
end

WBOT_MONTA_CONFERE = 2       -- v1.80: s entre conferencias da montaria andando
WBOT_MONTAR_CONFERE = 4      -- v1.84: s esperando o efeito de montaria depois de cada aperto
WBOT_MONTAR_VEZES = 3        -- v1.84: apertos antes de desistir
WBOT_MONTA_BATALHA_MAX = 15  -- v1.84: s esperando a batalha acabar para montar; depois vai a pe

WBOT_MONTA_FALHOU = 30       -- v1.80: s sem tentar montar de novo depois de uma falha

-- devolve o texto do estado ("Walking", "Stuck, path again (n)", "Mounting")
-- v2.241 (log do Char30, 23/12 12:51-13:00: 9 min parado ao lado da Transport Fay de Stone City, pedindo o mesmo caminho): preso
-- sem sair do lugar, cada nova tentativa muda alguma coisa: fecha dialogos, levanta e da um passo para o lado; anda reto
-- pelo mapa em vez do auto path; desce da montaria. O log diz como o personagem estava. Nao vale na rota de cave.
function WBOT_IrDestravar(agora, a, chave, c, x, y)
	local _, _, dc, dx, dy = string.find(chave, "^q:(%-?%d+):(%-?[%d%.]+):(%-?[%d%.]+)")
	dc, dx, dy = tonumber(dc), tonumber(dx), tonumber(dy)
	if dc == nil or dc ~= c or x == nil then return false end
	a.preso = (a.preso or 0) + 1
	if a.preso == 1 then a.presoX, a.presoY = x, y end
	if a.preso == 1 then return false end                 -- 1a vez: so pede de novo, como sempre
	local passo = math.mod(a.preso - 2, 3)
	local dlg = uiGetglobal("layWorld.frmDialogerEx")
	local sentado = WBOT_SentadoEu(agora)
	if WBOT_Log then
		pcall(WBOT_Log, string.format("WALK stuck at %d,%d going to %d,%d (%d): mounted=%s sitting=%s dialog=%s, trying %s", x, y, dx, dy, a.preso,
			tostring(WBOT_Montado()), tostring(sentado), tostring(dlg ~= nil and dlg:getVisible() == true),
			passo == 0 and "a step aside" or passo == 1 and "a straight walk" or "on foot"))
	end
	if passo == 0 then
		WBOT_QEsconde("layWorld.frmDialogerEx")
		WBOT_QEsconde("layWorld.frmTaskEx")
		if sentado == true then WBOT_SitApertar("stuck, standing up") end
		local g = math.atan2(dy - y, dx - x) + (math.mod((a.preso - 2) / 3, 2) == 0 and 0.8 or -0.8)
		WBOT_Andar("quest:passo", c, x + 6 * math.cos(g), y + 6 * math.sin(g))
	elseif passo == 1 then
		WBOT_Andar("quest:reto", c, dx, dy)
	else
		local tecla = WBOT_Montado() and WBOT_MontaTecla()
		if tecla then
			WBOT.montaFalhouAte = agora + 30
			WBOT_ApertarMontaria(tecla)
		end
		return false                                      -- a pe, pelo auto path
	end
	return true
end

function WBOT_Ir(agora, chave, pedir)
	WBOT_FbAviso(agora)   -- v2.228
	local c, x, y = WBOT_Posicao()
	local a = WBOT.anda
	if a == nil or a.chave ~= chave then
		a = {chave = chave, c = c, x = x, y = y, mov = agora, n = 0}
		WBOT.anda = a
		-- v2.23: monta em todo caminho com tecla de montaria, tambem na rota da cave (a v1.47 ia a pe na rota; pedido
		-- do usuario). Na rota, logo depois da luta (o jogo nao deixa montar em batalha) sai a pe e monta no caminho
		-- ("Mounting again", a cada WBOT_MONTA_CONFERE s) em vez de ficar parado esperando a batalha acabar
		local aPe = string.sub(chave, 1, 2) == "q:" and WBOT.qIrAPe   -- v1.74: quest na mesma area
		local rota = string.sub(chave, 1, 5) == "rota:"
		-- v2.28: na rota monta tambem logo depois da luta (so nao monta apanhando)
		if WBOT_MontaTecla() and not WBOT_Montado() and not aPe and not (rota and agora < (WBOT.hpCaiuAte or 0)) and WBOT_MontaPode() then
			a.montar = true                 -- primeiro monta; o caminho sai depois
		else
			pedir()
			return "Walking"
		end
	end
	-- v1.36: montando: aperta a tecla uma vez e espera o efeito de montaria; sem efeito em WBOT_MONTAR_ESPERA s, anda a pe
	if a.montar then
		a.mov = agora
		if WBOT_Montado() then                -- confirmado pelo efeito de montaria (2001) na lista de efeitos
			a.montar = nil
			pedir()
			return "Mounted, walking"
		end
		-- v1.84: em batalha nao da para montar: espera a batalha acabar (ate WBOT_MONTA_BATALHA_MAX s, depois vai a pe)
		-- v2.28: na rota da cave (pedido do usuario: acabou os mobs, monta antes de seguir) nao espera: aperta ja e o
		-- jogo diz pelo efeito se montou (sem efeito = aperta de novo, ate WBOT_MONTAR_VEZES; depois a pe)
		local naRota = string.sub(chave, 1, 5) == "rota:" and agora >= (WBOT.hpCaiuAte or 0)
		if WBOT_EmBatalha(agora) and not naRota then
			a.batalhaDesde = a.batalhaDesde or agora
			-- apanhando: parado esperando seria pior; vai a pe e tenta montar depois (conferencia a cada 2 s, v1.80)
			if agora - a.batalhaDesde > WBOT_MONTA_BATALHA_MAX or agora < (WBOT.atacadoAte or 0) then
				a.montar = nil
				WBOT.montaFalhouAte = agora + 10
				pedir()
				return "Still in battle, walking"
			end
			a.apertou = nil
			return "In battle, waiting to mount"
		end
		-- v1.84: aperta e confere o efeito; sem efeito em WBOT_MONTAR_CONFERE s, aperta de novo (ate WBOT_MONTAR_VEZES)
		-- v2.224: em cave sem saber o + da montaria: apertou e nao montou = a pe ate sair da cave
		if a.apertou and agora - a.apertou > WBOT_MontaEspera() and c and WBOT_FollowEhCave(c) and WBOT_MontaPlus() == nil then
			a.montar = nil
			WBOT.montaCaveNao = c
			pedir()
			return "Cannot mount in this cave, walking"
		end
		if a.apertou == nil or (agora - a.apertou > WBOT_MontaEspera() and (a.vezes or 0) < WBOT_MONTAR_VEZES) then
			local tecla = WBOT_MontaTecla()
			if tecla == nil or not WBOT_ApertarMontaria(tecla) then
				a.montar = nil
				WBOT.montaFalhouAte = agora + WBOT_MONTA_FALHOU   -- v1.80: nao tenta de novo no caminho por um tempo
				pedir()
				return "Mount key not found, walking"
			end
			a.apertou, a.vezes = agora, (a.vezes or 0) + 1
			return "Mounting (" .. a.vezes .. ")"
		end
		if agora - a.apertou > WBOT_MontaEspera() then
			a.montar = nil
			WBOT.montaFalhouAte = agora + WBOT_MONTA_FALHOU
			pedir()
			return "No ride effect, walking"
		end
		return "Waiting ride effect"
	end
	-- v1.80: andando com a caixa "Mount" ligada: confere a cada WBOT_MONTA_CONFERE s se continua montado; desceu no
	-- caminho (apanhou, troca de mapa...) = sobe de novo e pede o caminho outra vez
	if agora >= (a.proxConfMonta or 0) then
		a.proxConfMonta = agora + WBOT_MONTA_CONFERE
		local aPe = string.sub(chave, 1, 2) == "q:" and WBOT.qIrAPe
		local rota = string.sub(chave, 1, 5) == "rota:"
		if c and WBOT_MontaTecla() and not WBOT_Montado() and not aPe and not (rota and agora < (WBOT.hpCaiuAte or 0))
				and agora >= (WBOT.montaFalhouAte or 0) and WBOT_MontaPode() then
			a.montar, a.apertou, a.mov = true, nil, agora
			return "Mounting again"
		end
	end
	if c == nil or x == nil then          -- carregando (troca de mapa): nao conta como parado
		a.mov = agora
	elseif c ~= a.c or a.x == nil or math.abs(x - a.x) + math.abs(y - a.y) >= WBOT_ANDA_MOVEU then
		-- o passo para o lado (6) nao conta como ter saido
		if a.preso and (c ~= a.c or a.presoX == nil or math.abs(x - a.presoX) + math.abs(y - a.presoY) > 14) then
			if a.preso > 1 and WBOT_Log then pcall(WBOT_Log, string.format("WALK moving again at %d,%d", x, y)) end
			a.preso = nil
		end
		a.c, a.x, a.y, a.mov = c, x, y, agora
	end
	if agora - a.mov >= ((a.preso or 0) > 1 and WBOT_ANDA_PARADO / 2 or WBOT_ANDA_PARADO) then
		a.mov, a.n = agora, a.n + 1
		local ok, r = pcall(WBOT_IrDestravar, agora, a, chave, c, x, y)
		if not ok and WBOT_Log then pcall(WBOT_Log, "WALK stuck error: " .. tostring(r)) end
		if not (ok and r) then pedir() end
		return "Stuck, path again (" .. a.n .. ")"
	end
	if a.n > 0 then return "Walking (retry " .. a.n .. ")" end
	return "Walking"
end

function WBOT_IrFim()
	WBOT.anda = nil
end

-- anda ate o ponto da caca (WBOT.ini)
-- v2.74 (print do usuario: "Failed to auto-path [Floating Ice Area(-1005,-1323)->(-1077,-1315)]" sem parar): lutando na
-- volta o personagem se afastou 73 do ponto e o caminho do jogo de la ate o ponto falhava sempre; o bot pedia o mesmo
-- caminho a cada 5 s para sempre. Agora cada pedido sem ter andado desde o anterior encurta o trecho (inteiro, metade,
-- um quarto, de novo inteiro...); WBOT.anda.voltaFalhas conta os pedidos seguidos sem andar (o 90_tick desiste em
-- WBOT_VOLTA_FALHAS e caca onde esta)
WBOT_VOLTA_FRACOES = {1, 0.5, 0.25}
WBOT_VOLTA_FALHAS = 6

function WBOT_IrAoPonto(agora)
	local ini = WBOT.ini
	return WBOT_Ir(agora, "ini:" .. ini[1] .. ":" .. math.floor(ini[2]) .. ":" .. math.floor(ini[3]), function()
		local a = WBOT.anda
		local c, x, y = WBOT_Posicao()
		local tx, ty = ini[2], ini[3]
		if a and c == ini[1] and x then
			if a.pedX and math.abs(x - a.pedX) + math.abs(y - a.pedY) < WBOT_ANDA_MOVEU then
				a.voltaFalhas = (a.voltaFalhas or 0) + 1
			else
				a.voltaFalhas = 0
			end
			a.pedX, a.pedY = x, y
			local f = WBOT_VOLTA_FRACOES[math.mod(a.voltaFalhas, table.getn(WBOT_VOLTA_FRACOES)) + 1]
			tx, ty = x + (ini[2] - x) * f, y + (ini[3] - y) * f
			if f < 1 and WBOT_Log then
				pcall(WBOT_Log, string.format("WALK back: path failed %d time(s), trying %d%% of the way (%d,%d)",
					a.voltaFalhas, math.floor(f * 100), math.floor(tx), math.floor(ty)))
			end
		end
		WBOT_Andar("voltar", ini[1], tx, ty)
	end)
end

-- Fila de acoes que vao ao servidor (quests, dialogo, reviver): uma a cada WBOT_ESPERA_ACAO s. Feito tudo de uma vez
-- (falar, clicar no link, aceitar, concluir) o servidor derrubava a conexao. Enquanto a fila tem algo, o tick nao faz
-- mais nada (nem skill), e depois de cada acao espera o mesmo tempo antes da proxima coisa.
WBOT_ESPERA_ACAO = 0.2
function WBOT_Fila(f, espera)
	table.insert(WBOT.fila, {f, espera or WBOT_ESPERA_ACAO})
end

function WBOT_FilaOcupada()
	return table.getn(WBOT.fila) > 0 or WBOT_Agora() < WBOT.proxAcao
end

-- chamado a cada quadro (wtWBotTick)
function WBOT_FilaTick()
	if table.getn(WBOT.fila) == 0 then return end
	local agora = WBOT_Agora()
	if agora < WBOT.proxAcao then return end
	local item = table.remove(WBOT.fila, 1)
	WBOT.proxAcao = agora + item[2]
	if WBOT.proxTick and WBOT.proxTick < WBOT.proxAcao then WBOT.proxTick = WBOT.proxAcao end
	local ok, erro = pcall(item[1])
	if not ok and erro then WBOT_Estado("Error: " .. tostring(erro)) end
end

-- pede o caminho (o mesmo do clique no link da quest); repete se parou de andar
-- v1.34: pede uma vez e so repete se parar no caminho (WBOT_Ir)
-- v1.74: zona (area do mapa: map_zone, ex. "Mushroom Village") do ponto mapa,x,y pelo retangulo da zona; nil = nenhuma
function WBOT_ZonaDe(mapa, x, y)
	if uiWorldMap_GetAllZoneInfo == nil or x == nil then return nil end
	local ok, lista = pcall(uiWorldMap_GetAllZoneInfo)
	if not ok or type(lista) ~= "table" then return nil end
	local melhor, area = nil, nil
	for _, z in ipairs(lista) do
		if z.ContinentId == mapa and z.AreaLeft and z.AreaRight and z.AreaTop and z.AreaBottom then
			local x1, x2 = math.min(z.AreaLeft, z.AreaRight), math.max(z.AreaLeft, z.AreaRight)
			local y1, y2 = math.min(z.AreaTop, z.AreaBottom), math.max(z.AreaTop, z.AreaBottom)
			if x >= x1 and x <= x2 and y >= y1 and y <= y2 then
				local a = (x2 - x1) * (y2 - y1)
				if area == nil or a < area then melhor, area = z.Id, a end
			end
		end
	end
	return melhor
end

-- o ponto esta na mesma zona em que o personagem esta?
function WBOT_MesmaZona(loc)
	local ok, cur = pcall(uiWorldMap_GetCurrentZoneInfo)
	if not ok or type(cur) ~= "table" or cur.Id == nil then return false end
	local z = WBOT_ZonaDe(loc[1], loc[2], loc[3])
	return z ~= nil and z == cur.Id
end
