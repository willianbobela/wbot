-- WBOT modulo 10_caca: Caca no raio: alvo, skills, pocoes, descanso, trava e range.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- v1.49: caixas da secao CAVE (painel Quest)
function WBOT_CvClique(self, chave)
	WBOT_SetCfg(chave, (self:getChecked() == true) and "1" or "0")
end

function WBOT_PodeUsar()
	if WBOT_NIVEL_MIN <= 0 then return true end   -- aberto para todos
	local a = tonumber(uiGetMyInfo("Authority"))
	return a ~= nil and a >= WBOT_NIVEL_MIN
end

-- botao da barra principal visivel para a tecla 1-9/0
function WBOT_Botao(tecla)
	local k = tonumber(tecla)
	if k == nil then return nil end
	if k == 0 then k = 10 end
	for g = 1, 3 do
		local grupo = uiGetglobal("layWorld.frmSystemButtonEx.MainBarShortcutGroup" .. g)
		if grupo and grupo:getVisible() then
			return SAPI.GetChild(grupo, "btShortcut" .. k)
		end
	end
	return nil
end

-- recarga do botao (a mesma mascara que a barra desenha): 0 = livre, > 0 = em recarga, nil = botao vazio
function WBOT_Recarga(bt)
	if bt == nil then return nil end
	local tipo = bt:Get(EV_UI_SHORTCUT_TYPE_KEY)
	local classe = bt:Get(EV_UI_SHORTCUT_CLASSID_KEY)
	if tipo == nil or classe == nil or classe == 0 then return nil end
	local mask = 0
	if tipo == EV_SHORTCUT_OBJECT_ITEM then
		local obj = bt:Get(EV_UI_SHORTCUT_OBJECTID_KEY)
		if obj == nil or obj <= 0 then return nil end
		mask = uiItemGetBagItemMaskValueByObjectId(obj)
	elseif tipo == EV_SHORTCUT_OBJECT_SKILL then
		mask = uiSkill_GetMySkillMaskValue(classe)
	end
	if mask == nil then return 0 end
	return mask
end

-- true se o botao tem algo e nao esta em recarga
function WBOT_Pronto(bt)
	local r = WBOT_Recarga(bt)
	return r ~= nil and r <= 0
end

function WBOT_Usar(tecla, emSi)
	local bt = WBOT_Botao(tecla)
	if not WBOT_Pronto(bt) then return false end
	Shortcut_TemplateShortcutShortcutButton_Process(bt, emSi)
	return true
end

WBOT.anda = nil

WBOT_BATALHA_FIM = 8         -- v1.84: s sem bater nem apanhar = fora de batalha (o jogo mostra "Leave Battle")
-- v1.84: "em batalha" = bateu (WBOT_Atacar) ou perdeu HP nos ultimos WBOT_BATALHA_FIM s (nao ha funcao Lua do estado)
function WBOT_EmBatalha(agora)
	return agora - (WBOT.ultLuta or -999) < WBOT_BATALHA_FIM
end
-- v1.28: o servidor ainda derrubava ao entregar e pegar a quest em seguida; esperas maiores nessas acoes
-- (espera = tempo DEPOIS da acao, antes da proxima)
-- v1.65: esperas /3 (pedido do usuario: a entrega demorava). Se o servidor voltar a derrubar a conexao (v1.24/v1.28),
-- subir de novo (1.0 / 2.0 / 3 / 0.5)
WBOT_ESPERA_DIALOGO = 0.33     -- abrir o dialogo do NPC, clicar no link da quest, escolher recompensa, aceitar
WBOT_ESPERA_ENTREGA = 0.67     -- depois de entregar, antes de abrir o dialogo de novo / pegar outra
WBOT.fila, WBOT.proxAcao = {}, 0

function WBOT_Desligar(motivo)
	-- v2.161 (usuario: "ao comprar potion o personagem nao volta pro ponto"; log do Char30: o Start foi apertado durante a
	-- ida automatica para comprar pocao, a ida continuou com o bot parado, comprou e ficou ali): o Stop cancela a ida
	-- automatica (pocao acabou / bolsa cheia). Idas pelos botoes (Go sell, Go buy now...) seguem como antes.
	if WBOT.bolsa and WBOT.bolsa.auto and WBOT_BolsaCancelar then
		pcall(WBOT_BolsaCancelar, WBOT_Agora())
		if WBOT_Log then pcall(WBOT_Log, "BAG automatic trip cancelled by Stop") end
		local c0, x0, y0 = WBOT_Posicao()   -- o caminho ja pedido continuaria: para onde esta
		if x0 then pcall(WBOT_Andar, "bag:parar", c0, x0, y0) end
	end
	WBOT.corre, WBOT.fbAvisoAte, WBOT.descansoMeta, WBOT.lootFila, WBOT.lutaTime = nil, nil, nil, nil, nil   -- v2.228
	pcall(WBOT_ReconParou)   -- v2.225: parado = nao religa depois de uma queda
	WBOT.vem, WBOT.segura = nil, nil   -- v2.234: ordens do menu do time
	WBOT.ataca, WBOT.recua, WBOT.ordemVolta, WBOT.montaJob = nil, nil, nil, nil   -- v2.235
	WBOT.desligouPor = motivo   -- v3.5: nil = o botao Stop
	if WBOT.ligado then WBOT.modoAntes = {quest = WBOT.modoQuest, rota = WBOT.qPorRota, soFay = WBOT.soFay} end
	WBOT.ligado = false
	WBOT.fila = {}
	WBOT.voltando = false
	WBOT.soFay = false
	local bt = WBOT_Filho("btLigar")
	if bt then bt:SetText("Start") end
	local bf = WBOT_Filho("btFayLigar")
	if bf then bf:SetText("Start Fay only") end
	WBOT.modoQuest, WBOT.qAlvoNome = false, nil
	WBOT.qPorRota = nil   -- v1.129
	WBOT.caveRun = nil    -- v1.149
	WBOT.huntIr, WBOT.huntSemAte = nil, nil     -- v2.229
	WBOT.hell = nil       -- v2.205: aba Hell Print (comeca do zero no proximo Start)
	if WBOT_CRDesenhar then pcall(WBOT_CRDesenhar) end
	if WBOT_QBotoes then pcall(WBOT_QBotoes) end
	WBOT_Estado(motivo or "Stopped")
	WBOT.recarregou = nil   -- v2.284
end

function WBOT_LigarDesligar()
	if WBOT.ligado then
		WBOT_Desligar()
		return
	end
	if not WBOT_PodeUsar() then
		WBOT_Estado("GM only")
		return
	end
	-- v1.146: Start de novo = a rota da cave pode ser refeita (se a quest ainda pede algo la dentro, o bot entra e
	-- comeca do inicio; o que ja foi feito vira passagem)
	WBOT.caveFim, WBOT.qRota = nil, nil
	WBOT_SEM_GUILDA = nil   -- v2.275
	local c, x, y = WBOT_Posicao()
	if c == nil then
		WBOT_Estado("Position unknown")
		return
	end
	WBOT_Salvar()
	WBOT_Bloq_Carregar()
	WBOT.conhecidos = WBOT_TabId()
	pcall(WBOT_ConhecidosScan)   -- v1.106
	WBOT.conhecidosProx = WBOT_Agora() + WBOT_CONHECIDOS_INTERVALO
	WBOT.ini = {c, x, y}
	WBOT.ligado = true
	WBOT.voltando = false
	WBOT.alvoId, WBOT.alvoHp, WBOT.alvoDesde = nil, nil, WBOT_Agora()
	WBOT.skillIdx, WBOT.esperando = 0, nil
	WBOT.descansando, WBOT.descHp, WBOT.proxDescHp, WBOT.proxDescMp = false, nil, 0, 0
	WBOT.semDescansoAte = 0
	WBOT.loot, WBOT.lootados, WBOT.nLootados = nil, WBOT_TabId(), 0
	WBOT.descansoInicial = true   -- no Start: confere HP/MP antes de atacar
	WBOT.qMorto, WBOT.qReviveu, WBOT.qDescReviver, WBOT.iniCaca = false, nil, nil, nil
	WBOT.anda, WBOT.voltaLuta = nil, false
	-- v3.17: viagem planejada antes do Stop, dada de outro lugar, nao vale no Start seguinte (v2.226 era so na cave)
	if WBOT.follow then WBOT.follow.qDest, WBOT.follow.tele, WBOT.follow.plano, WBOT.follow.qVi = nil, nil, nil, nil end
	WBOT.alvoLuta, WBOT.voltaAposMorte = nil, false
	WBOT.pot, WBOT.potLivre = {}, 0
	WBOT.soFay = false
	WBOT.modoQuest, WBOT.qAlvoNome = false, nil   -- "Start quests" liga depois
	WBOT.caveRun = WBOT_CaveRunNovo and WBOT_CaveRunNovo() or nil   -- v1.149: janela Caves
	WBOT.huntIr = nil
	-- v2.229: "Hunt point after cave": ligou de novo sozinho (-wbotr / queda) com a cave ja feita = volta ao ponto
	local feita = WBOT.religando and WBOT.caveRun and WBOT_GetCfg("WBotCaveFeita") == "1" and WBOT_GetCfg("WBotCavePonto") == "1" and WBOT_QPontoLer()
	-- v3.11: ligou de novo sozinho e antes nao estava fazendo cave (seguindo, cacando): o modo marcado na aba nao comeca
	if feita or (WBOT.religando and WBOT.religaSemCave) then WBOT.caveRun = nil
	elseif WBOT_GetCfg("WBotCaveFeita") == "1" then WBOT_SetCfg("WBotCaveFeita", "0") end
	WBOT.fayCura, WBOT.fayProx, WBOT.fayBuffou, WBOT.fayTrocou = nil, 0, WBOT_TabId(), false
	WBOT.fayIdx, WBOT.fayEspera = 0, nil
	local bt = WBOT_Filho("btLigar")
	if bt then bt:SetText("Stop") end
	if WBOT.caveRun then   -- v1.149
		-- v2.226 (Char30 22/12): o teleporte planejado antes do Stop valia no Start seguinte, dado de outro lugar
		if WBOT.follow then WBOT.follow.qDest, WBOT.follow.tele, WBOT.follow.plano = nil, nil, nil end
		WBOT_Estado("Cave run: " .. WBOT.caveRun.nome .. " - " .. WBOT.caveRun.modoNome)
		if WBOT_GetCfg("WBotCavePonto") == "1" and WBOT_QPontoLer() == nil then   -- v2.229
			uiClientMsg("WBOT: Hunt point after cave: no point set (Set here).", true)
		end
		pcall(WBOT_CRDesenhar)
		return
	end
	if feita then WBOT_HuntComecar(feita) return end
	-- v1.64: com ponto gravado ("Set here"), o Start caca la: anda ate o ponto ("Going back") e caca no raio.
	-- (o "Start quests" troca o WBOT.ini pelos objetivos logo depois)
	local p = WBOT_QPontoLer()
	if p then
		WBOT.ini = {p[1], p[2], p[3]}
		WBOT.voltando = true
		WBOT_Estado(string.format("Going to hunt point %d,%d", p[2], p[3]))
		return
	end
	WBOT_Estado(string.format("Hunting around %d,%d", x, y))
end

-- pocoes: HP/MP abaixo da porcentagem -> tecla escolhida (no maximo uma vez por segundo cada)
-- v1.40: pocoes de HP e MP podem ser usadas juntas, mas apertadas no mesmo instante o jogo ignorava a segunda e o bot
-- achava que tinha usado (no descanso ficava 15 s sem a de MP). Agora: no maximo uma pocao a cada WBOT_POCAO_INTERVALO
-- s, e cada uso e conferido pela recarga do atalho depois de WBOT_POCAO_CONFERE s; sem recarga = nao saiu, tenta de
-- novo (depois de 3 tentativas sem recarga considera usada, para pocao sem recarga nao ser apertada sem parar).
WBOT_POCAO_INTERVALO = 0.6
WBOT_POCAO_CONFERE = 1.0
WBOT.pot = {}

-- chave = "hp"/"mp"/"rhp"/"rmp"; dura = s ate poder usar de novo depois de confirmado; true = apertou agora
function WBOT_UsarPocao(agora, chave, tecla, dura)
	local st = WBOT.pot[chave]
	if st == nil then
		st = {prox = 0, tent = 0}
		WBOT.pot[chave] = st
	end
	if st.conf then
		if agora < st.conf.t then return false end
		local r = WBOT_Recarga(WBOT_Botao(tecla))
		if r and r > 0 then
			st.prox, st.tent = st.conf.inicio + dura, 0
		else
			st.tent = st.tent + 1
			if st.tent >= 3 then st.prox, st.tent = st.conf.inicio + dura, 0 else st.prox = agora end
		end
		st.conf = nil
	end
	if agora < st.prox or agora < (WBOT.potLivre or 0) then return false end
	if not WBOT_Usar(tecla, true) then return false end
	if WBOT_LogLigado() then
		local hp, maxhp = uiGetMyInfo("Hp")
		local mp, maxmp = uiGetMyInfo("MpSp")
		WBOT_Log(string.format("POTION %s key %s (HP %s/%s MP %s/%s)", chave, tostring(tecla), tostring(hp),
			tostring(maxhp), tostring(mp), tostring(maxmp)))
	end
	st.conf = {t = agora + WBOT_POCAO_CONFERE, inicio = agora}
	WBOT.potLivre = agora + WBOT_POCAO_INTERVALO
	return true
end

function WBOT_Pocoes(agora)
	if agora < (WBOT.usandoItemAte or 0) then return end   -- v2.36: usando o Return Charm/Guild Token: apertar corta o uso
	local hp, maxhp = uiGetMyInfo("Hp")
	local tecla, pct = WBOT_Num("ebHpTecla", nil), WBOT_Num("ebHpPct", 0)
	if tecla and hp and maxhp and maxhp > 0 and hp * 100 < maxhp * pct then
		WBOT_UsarPocao(agora, "hp", tecla, 1)
	end
	local mp, maxmp = uiGetMyInfo("MpSp")
	tecla, pct = WBOT_Num("ebMpTecla", nil), WBOT_Num("ebMpPct", 0)
	-- v2.246: descansando a mana nao gasta a pocao de batalha
	if tecla and not WBOT_ManaDescansando() and mp and maxmp and maxmp > 0 and mp * 100 < maxmp * pct then
		WBOT_UsarPocao(agora, "mp", tecla, 1)
	end
end

-- Modo descanso: pocoes de "esperar" (ex.: Healing/Mana Potion lvl 7: +HP/MP por segundo durante 15 s, param se o
-- personagem andar ou for atacado). Entra sem alvo vivo, quando HP ou MP fica abaixo da % de descanso (so os que tem
-- tecla); volta andando ao ponto onde o bot foi ligado (fora da briga) e ali fica parado usando a pocao ate HP e MP
-- (os que tem tecla) chegarem a "Back to fight at %". Se o HP cair durante o descanso (algum monstro atacou), volta a
-- lutar na hora. No Start, antes do 1o ataque, confere HP/MP contra "Back to fight at %" e descansa se faltar.
WBOT_EFEITO_DESCANSO = 15   -- segundos do efeito da pocao; so usa de novo depois disso
WBOT_PERTO_DO_PONTO = 3     -- distancia do ponto inicial que conta como "chegou" para descansar
WBOT_CHEGOU_VOLTA = 5       -- v1.35: passou do raio -> volta ate esta distancia do ponto inicial antes de cacar de novo
WBOT_REVIDAR = 8            -- segundos sem voltar ao descanso depois de ser atacado nele

function WBOT_Pct(atual, maximo)
	if atual == nil or maximo == nil or maximo <= 0 then return 100 end
	return atual * 100 / maximo
end

-- v1.58: HP/MP abaixo da % de descanso (so os que tem tecla de descanso) ou ja descansando
function WBOT_PrecisaDescanso(agora)
	if WBOT_Correndo(agora) then return false end   -- v2.228: ja descansou onde nasceu; agora so volta
	if WBOT.descansando then return true end
	if agora < WBOT.semDescansoAte then return false end
	local hp, maxhp = uiGetMyInfo("Hp")
	local mp, maxmp = uiGetMyInfo("MpSp")
	local thp, tmp = WBOT_Num("ebRHpTecla", nil), WBOT_DescMp(agora)   -- v2.246: sem tecla, quem usa mana senta
	if thp and WBOT_Pct(hp, maxhp) < WBOT_Num("ebRHpPct", 0) then return true end
	if tmp and WBOT_Pct(mp, maxmp) < WBOT_Num("ebRMpPct", 0) then return true end
	return false
end

-- true = esta descansando (o tick para aqui)
-- v2.239 (pedido do usuario: "se for pra recuperar vida, use o X pra recuperar mais rapido"): esperando vida / mana, senta
-- (o mesmo botao Sit do jogo). So com o estado de sentado conhecido (WBOT.bat aberto, client oficial): o X liga/desliga e
-- as cegas levantaria. Montado desce antes. Levanta antes de andar ou atacar.
WBOT_DESC_SIT_VEZES = 4
function WBOT_DescSentar(agora)
	if WBOT_GetCfg("WBotSentaDesc") == "0" then return end
	local D = WBOT.descSit
	if D == nil then
		D = {n = 0, prox = agora + 1}            -- 1 s: a pocao sai e o personagem para
		WBOT.descSit = D
	end
	D.ult = agora
	if WBOT_Apanhando(agora) then D.prox = agora + 1 return end
	local eu = WBOT_SentadoEu(agora)
	if eu == nil then return end
	if eu then D.n, D.sentou = 0, true return end
	if agora < D.prox or D.n >= WBOT_DESC_SIT_VEZES then return end
	D.n = D.n + 1
	if WBOT_Montado() then
		D.prox = agora + WBOT_DESMONTAR_ESPERA
		local tecla = WBOT_MontaTecla()
		if tecla then WBOT_ApertarMontaria(tecla) end
		return
	end
	D.prox = agora + WBOT_SIT_APERTO
	D.apertou = agora
	WBOT_SitApertar("resting, sitting (try " .. D.n .. ")")
end

function WBOT_DescLevantar(agora)
	local D = WBOT.descSit
	-- o arquivo atrasa ate ~1 s: recem apertado ou recem atacado (o jogo pode ter levantado) = confere depois
	if D.apertou and agora - D.apertou < 1.2 then return end
	if agora - (WBOT.hpCaiuT or -999) < 1.2 then return end
	WBOT.descSit = nil
	if D.apertou and WBOT_SentadoEu(agora) == true then WBOT_SitApertar("rested, standing up") end
end

function WBOT_Descanso(agora, vivo, dist)
	local hp, maxhp = uiGetMyInfo("Hp")
	local mp, maxmp = uiGetMyInfo("MpSp")
	local php, pmp = WBOT_Pct(hp, maxhp), WBOT_Pct(mp, maxmp)
	local thp, tmp = WBOT_Num("ebRHpTecla", nil), WBOT_DescMp(agora)   -- v2.246: sem tecla, quem usa mana senta
	local volta = WBOT_Num("ebVolta", 90)
	if WBOT.descansoMeta then volta = math.min(volta, WBOT.descansoMeta) end   -- v2.228: time em luta: sai antes
	if not WBOT.descansando then
		local inicial = WBOT.descansoInicial
		WBOT.descansoInicial = false
		local precisa
		if inicial then
			-- no Start, antes de atacar: descansa se HP ou MP (os que tem tecla de descanso) estiver abaixo da % de volta
			precisa = (thp and php < volta) or (tmp and pmp < (tmp == true and WBOT_Num("ebRMpPct", 0) or volta))
		else
			if vivo or agora < WBOT.semDescansoAte then return false end
			precisa = (thp and php < WBOT_Num("ebRHpPct", 0)) or (tmp and pmp < WBOT_Num("ebRMpPct", 0))
		end
		if not precisa then return false end
		if vivo then pcall(WBOT_AlvoSet, 0) end
		WBOT.descansando, WBOT.descHp = true, hp
		WBOT.descMpFoi, WBOT.descExtra = false, nil   -- v2.247
	end
	-- primeiro volta ao ponto inicial; no caminho nao confere o HP (o monstro pode seguir; ao chegar, se ele bater,
	-- sai do descanso e luta)
	if dist > WBOT_PERTO_DO_PONTO then
		local st = WBOT_IrAoPonto(agora)
		WBOT.descHp = hp
		WBOT_Estado(string.format("Going to rest spot (%d) - %s", math.floor(dist), st))
		return true
	end
	WBOT_IrFim()
	if hp ~= nil and WBOT.descHp ~= nil and hp < WBOT.descHp then
		WBOT.descansando = false
		WBOT.semDescansoAte = agora + WBOT_REVIDAR   -- deixa o TAB achar quem bateu e lutar
		WBOT_Estado("Attacked while resting")
		return false
	end
	WBOT.descHp = hp
	local falta_hp = thp and php < volta
	local falta_mp = tmp and pmp < volta
	if falta_mp then WBOT.descMpFoi, WBOT.descExtra = true, nil end
	if not falta_hp and not falta_mp then
		-- v2.247: intensidade LOW: depois de descansar por mana fica sentado mais uns segundos
		if WBOT.descMpFoi and tmp and pmp < 99 and WBOT_Intensidade() == 1 then
			WBOT.descExtra = WBOT.descExtra or agora + WBOT_Num("ebIntExtra", 10)
			if agora < WBOT.descExtra then
				WBOT_Estado(string.format("Resting MP %d%% (extra %d s)", pmp, math.ceil(WBOT.descExtra - agora)))
				WBOT_DescSentar(agora)
				return true
			end
		end
		WBOT.descansando = false
		return false
	end
	-- v1.40: as duas juntas (uma logo depois da outra), cada uma conferida pela recarga
	if falta_hp then WBOT_UsarPocao(agora, "rhp", thp, WBOT_EFEITO_DESCANSO) end
	if falta_mp and tmp ~= true then WBOT_UsarPocao(agora, "rmp", tmp, WBOT_EFEITO_DESCANSO) end
	WBOT_Estado(string.format("Resting HP %d%% MP %d%% (to %d%%)", php, pmp, volta))
	WBOT_DescSentar(agora)
	return true
end

-- rodizio: depois de apertar uma tecla, espera a recarga dela comecar (a skill saiu; cobre o tempo de lancamento)
-- ou no maximo WBOT_ESPERA_SKILL s; a proxima procura comeca na tecla seguinte da lista e pula as em recarga.
-- (sem o rodizio, quando a recarga global acabava a 1a tecla era sempre a primeira livre)
WBOT_ESPERA_SKILL = 2.5
-- v1.94: rota da cave: so ataca alvo "corpo a corpo". uiUserGetTargetDistance (client 2026, 0x990b20) devolve a
-- distancia entre o personagem e o alvo, numa escala que nao conhecemos: o bot aprende o alcance com as distancias
-- medidas quando o HP do alvo cai (mediana das ultimas WBOT_ALCANCE_N, x WBOT_ALCANCE_FOLGA). Sem amostras (ou sem a
-- funcao): o alvo tem WBOT_ROTA_LONGE s para perder HP. Alvo solto fica marcado so ate o proximo ponto da rota.
WBOT_ALCANCE_N = 15
WBOT_ALCANCE_MIN = 3         -- amostras para confiar no alcance aprendido
WBOT_ALCANCE_FOLGA = 1.5
function WBOT_AlvoDist()
	if uiUserGetTargetDistance == nil then return nil end
	local ok, d = pcall(uiUserGetTargetDistance)
	d = ok and tonumber(d) or nil
	if d == nil or d < 0 then return nil end
	return d
end

function WBOT_AlcanceAmostra()
	local d = WBOT_AlvoDist()
	if d == nil then return end
	WBOT.alcances = WBOT.alcances or {}
	table.insert(WBOT.alcances, d)
	while table.getn(WBOT.alcances) > WBOT_ALCANCE_N do table.remove(WBOT.alcances, 1) end
end

function WBOT_AlcanceLimite()
	local l = WBOT.alcances
	if l == nil or table.getn(l) < WBOT_ALCANCE_MIN then return nil end
	local c = {}
	for _, v in ipairs(l) do table.insert(c, v) end
	table.sort(c)
	return c[math.floor((table.getn(c) + 1) / 2)] * WBOT_ALCANCE_FOLGA
end

-- alvo id (hp atual) esta ao alcance? (so na rota da cave)
function WBOT_AlvoPerto(agora, id, hp)
	if WBOT.rotaLonge and WBOT.rotaLonge[id] then return false end
	local lim = WBOT_AlcanceLimite()
	local d = WBOT_AlvoDist()
	if lim and d and d > lim then return false end
	-- perto (ou sem saber): precisa tirar HP dele em WBOT_ROTA_LONGE s
	if id ~= WBOT.rotaAlvoId or (WBOT.rotaAlvoHp and hp < WBOT.rotaAlvoHp) then
		WBOT.rotaAlvoId, WBOT.rotaAlvoHp, WBOT.rotaAlvoDesde = id, hp, agora
		return true
	end
	return agora - (WBOT.rotaAlvoDesde or agora) <= WBOT_ROTA_LONGE
end

WBOT_ALVO_PRESO = 8          -- v1.67: s sem tirar HP do alvo (sem apanhar) = inalcancavel (cobre a corrida ate ele)
WBOT_ALVO_IGNORA = 60        -- v1.67: s que o alvo inalcancavel fica ignorado

-- v2.143: alvo marcado como inalcancavel (WBOT.ignorados). Na volta ao ponto um alvo assim nao segura a "luta na volta":
-- log do Char11 (07/12): "Fighting while going back" / "Skipping unreachable target" a cada segundo por mais de 15 min (o
-- TAB pegava sempre o mesmo mob inalcancavel e a volta nunca andava).
function WBOT_AlvoIgnorado(agora, id)
	if id == nil or id == 0 or WBOT.ignorados == nil then return false end
	return (WBOT.ignorados[id] or 0) > agora
end

function WBOT_Atacar(agora)
	if WBOT.descSit then WBOT_DescLevantar(agora) end   -- v2.239
	WBOT.ultLuta = agora                    -- v1.84: para WBOT_EmBatalha
	WBOT.ultAtacar = agora                  -- v2.287
	if agora < WBOT.proxSkill then return end
	if WBOT.esperando then
		local r = WBOT_Recarga(WBOT_Botao(WBOT.esperando[1]))
		if (r == nil or r <= 0) and agora - WBOT.esperando[2] < WBOT_ESPERA_SKILL then return end
		WBOT.esperando = nil
	end
	local teclas = WBOT_Filho("ebSkills") and WBOT_Filho("ebSkills"):getText() or ""
	local n = string.len(teclas)
	for k = 1, n do
		local i = WBOT.skillIdx + k
		while i > n do i = i - n end
		local tecla = string.sub(teclas, i, i)
		if WBOT_Usar(tecla, false) then
			WBOT.skillIdx = i
			WBOT.esperando = {tecla, agora}
			WBOT.proxSkill = agora + 0.3
			return
		end
	end
	-- nenhuma skill pronta: ataque normal (v1.104: nao dentro do range da trava, porque anda ate o mob)
	if WBOT.rangeDentro and agora < (WBOT.rangeAte or 0) then return end
	if agora >= WBOT.proxNormal then
		uiSkill_NormalAttack()
		WBOT.proxNormal = agora + 1
	end
end

-- v1.33: caixa "Revive and keep trying" da janela principal (WBotRev): morreu cacando -> revive, descansa onde nasceu
-- e volta pelo auto path ao ponto onde o Start foi dado (o modo Quest usa a caixa do painel Quest, WBotQRev)
-- v1.38: caixa "Back to start after each kill" (WBotVoltaMorte): cada monstro morto -> pega o loot e volta ao ponto
-- do Start (ate WBOT_CHEGOU_VOLTA) antes de procurar o proximo
function WBOT_VoltaMorteClique(self)
	WBOT_SetCfg("WBotVoltaMorte", (self:getChecked() == true) and "1" or "0")
end

function WBOT_VoltaMorteLigado()
	return WBOT_GetCfg("WBotVoltaMorte") == "1"
end

-- v1.102: "Target locked" (trava de mira): o TAB so aceita o mob travado (pelo nome); quem esta batendo no personagem
-- (perdeu HP nos ultimos WBOT_Q_ATACADO s) e atacado normal. Travar: selecionar o mob e clicar no icone (ou marcar a
-- caixa com ele selecionado). Botao direito no icone = destrava. Nome em WBotTrava, caixa em WBotTravaOn; o retrato
-- (8o retorno do uiUserGetTargetInfo, o mesmo do frm_target_ex) so existe nesta sessao e e atualizado quando o TAB
-- pega o mob de novo.
function WBOT_TravaLigada()
	return WBOT_GetCfg("WBotTravaOn") == "1" and (WBOT_GetCfg("WBotTrava") or "") ~= ""
end

function WBOT_TravaNome()
	return WBOT_GetCfg("WBotTrava") or ""
end

function WBOT_TravaDesenha()
	local cb = WBOT_Filho("cbTrava")
	if cb then cb:SetChecked(WBOT_GetCfg("WBotTravaOn") == "1") end
	local nome = WBOT_TravaNome()
	local lb = WBOT_Filho("lbTrava2")
	if lb then lb:SetText(nome ~= "" and nome or "(select it, click the icon)") end
	local bt = WBOT_Filho("btTrava")
	if bt then
		local ok = pcall(function() bt:SetNormalImage((nome ~= "" and WBOT.travaIcone) or 0) end)
		if not ok then pcall(function() bt:SetNormalImage(0) end) end
	end
end

-- pega o alvo atual (vivo) como mob travado; devolve true se travou
function WBOT_TravaPegar()
	local id, nome, _, _, _, _, _, icone, hp = WBOT_AlvoInfo()
	if id == nil or id == 0 or nome == nil or nome == "" or hp == nil or hp <= 0 then
		uiClientMsg("WBOT: select the monster first (click or TAB), then click the icon.", true)
		return false
	end
	WBOT_SetCfg("WBotTrava", nome)
	WBOT_SetCfg("WBotTravaOn", "1")
	WBOT.travaIcone = icone
	WBOT_TravaDesenha()
	uiClientMsg("WBOT: target locked: " .. nome, true)
	return true
end

function WBOT_TravaLimpar()
	WBOT_SetCfg("WBotTrava", "")
	WBOT_SetCfg("WBotTravaOn", "0")
	WBOT.travaIcone = nil
	WBOT_TravaDesenha()
end

function WBOT_TravaClique(self)
	if self:getChecked() == true then
		local id = WBOT_AlvoInfo()
		if id and id ~= 0 then
			if not WBOT_TravaPegar() and WBOT_TravaNome() == "" then self:SetChecked(false) end
			return
		end
		if WBOT_TravaNome() == "" then
			self:SetChecked(false)
			uiClientMsg("WBOT: select the monster first (click or TAB), then click the icon.", true)
			return
		end
		WBOT_SetCfg("WBotTravaOn", "1")
	else
		WBOT_SetCfg("WBotTravaOn", "0")
	end
	WBOT_TravaDesenha()
end

function WBOT_TravaHint(self)
	local nome = WBOT_TravaNome()
	local t = nome ~= "" and ("Locked: " .. nome .. " (right click: unlock)") or "Select a monster and click here to lock it"
	pcall(function() self:SetHintText(t) end)
end

-- v1.103: sub-opcao "range" da trava (unidade = a do uiUserGetTargetDistance, mostrada ao lado como "now N").
-- v1.104: ver WBOT_Range (so nao anda dentro do range).
WBOT_RANGE_FOLGA = 2
WBOT_RANGE_RECUO_MAX = 2.5   -- s andando para tras antes de conferir de novo

function WBOT_RangeLigado()
	return WBOT_GetCfg("WBotTravaRangeOn") == "1" and WBOT_Num("ebTravaRange", 0) > 0
end

-- trilha das posicoes do personagem (para recuar pelo caminho de vinda)
function WBOT_TrilhaTick(agora)
	local c, x, y = WBOT_Posicao()
	if c == nil then return end
	local t = WBOT.trilha
	if t == nil or t.c ~= c then t = {c = c}; WBOT.trilha = t end
	local u = t[table.getn(t)]
	if u == nil or math.abs(u[1] - x) + math.abs(u[2] - y) >= 1.5 then
		table.insert(t, {x, y, agora})
		if table.getn(t) > 40 then table.remove(t, 1) end
	end
end

function WBOT_RangeMostra(d)
	local lb = WBOT_Filho("lbTravaDist")
	if lb then lb:SetText(d and string.format("(now %d)", math.floor(d + 0.5)) or "") end
end

-- v1.104: range = distancia maxima. Dentro do range o personagem NAO anda: usa so as skills (sem o ataque normal,
-- que anda ate o mob); fora do range ataca normal (skill/ataque normal andam ate o mob). Sem recuo (a v1.103 recuava
-- pela trilha e o personagem ia para posicoes aleatorias). Devolve sempre false (a caca segue para o WBOT_Atacar).
-- v1.147: o range agora e uma AREA: centro = posicao do personagem quando a caixa "range" e marcada
-- (WBotTravaRangePos = "mapa,x,y"), raio = o numero do campo. O "(now N)" mostra a distancia do personagem ao centro.
-- Nao muda mais o jeito de atacar (o rangeDentro da v1.104 fica sempre falso).
function WBOT_Range(agora)
	WBOT.rangeDentro = false
	if agora >= (WBOT.rangeMostra or 0) then
		WBOT.rangeMostra = agora + 0.5
		local ctr = WBOT_RangeCentro()
		if ctr then WBOT_RangeMostra(WBOT_Distancia()) else WBOT_RangeMostra(nil) end
	end
	return false
end

function WBOT_RangeCentro()
	if WBOT.modoQuest then return nil end
	if not (WBOT_TravaLigada() and WBOT_RangeLigado()) then return nil end
	local s = WBOT_GetCfg("WBotTravaRangePos") or ""
	local _, _, cs, xs, ys = string.find(s, "^(%-?%d+),(%-?[%d%.]+),(%-?[%d%.]+)$")
	if cs == nil then return nil end
	local cc = WBOT_Posicao()
	if cc ~= tonumber(cs) then return nil end
	return {tonumber(cs), tonumber(xs), tonumber(ys)}
end

function WBOT_TravaRangeClique(self)
	local on = self:getChecked() == true
	WBOT_SetCfg("WBotTravaRangeOn", on and "1" or "0")
	if on then
		local cc, cx, cy = WBOT_Posicao()
		if cc then
			WBOT_SetCfg("WBotTravaRangePos", string.format("%d,%d,%d", cc, math.floor(cx), math.floor(cy)))
			uiClientMsg(string.format("WBOT: range center %d,%d (radius %d).", math.floor(cx), math.floor(cy),
				WBOT_Num("ebTravaRange", 15)), true)
		end
	end
	WBOT.voltando = false
	if WBOT_IrFim then WBOT_IrFim() end
end

function WBOT_RevLigado()
	return WBOT_GetCfg("WBotRev") == "1"
end

function WBOT_RevClique(self)
	WBOT_SetCfg("WBotRev", (self:getChecked() == true) and "1" or "0")
end
