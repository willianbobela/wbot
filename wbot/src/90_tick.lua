-- WBOT modulo 90_tick: Orquestrador: OnUpdate e WBOT_Tick.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- v2.128: pegando ou entregando quest agora (modo Quest ou Follow): o encantar pedido nao segura o tick
function WBOT_QuestOcupado(agora)
	if WBOT.qProx or WBOT.qEntregando or WBOT.qConcluir or WBOT.qAceitar or WBOT.qClicarLink then return true end
	return WBOT.followQPend ~= nil and agora < WBOT.followQPend
end

-- v2.183 (log do Char33: a ida ao Iron Arms Lee para pegar "The Test of Green Scarp" expirou enquanto encantava, e a
-- rota foi para Sky Village): enquanto algo segura o bot (encantar, guarda), os prazos de pegar/entregar quest param
function WBOT_QPausarPrazos(agora)
	local d = agora - (WBOT.qPausaT or agora)
	WBOT.qPausaT = agora
	if d <= 0 or d > 2 then return end
	if WBOT.qProx then
		WBOT.qProx.ate = WBOT.qProx.ate + d
		if WBOT.qProx.idAte then WBOT.qProx.idAte = WBOT.qProx.idAte + d end
	end
	if WBOT.qClicarLink then WBOT.qClicarLink.quando = WBOT.qClicarLink.quando + d end
end

-- v2.228 (usuario: "o lider estava matando sozinho praticamente a cave toda, os players demoram para atacar"; nos logs
-- de 19 personagens o tick nunca era menor que 1,00 s): sem Timer no <OnUpdate> do XML o jogo chama 1 vez por segundo.
-- Com Timer="200" so a luta, o Follow, a cave e a Fay andam rapido; o resto (dialogos, quest, loja, correio, encantar,
-- fila de acoes) continua 1 vez por segundo, como sempre foi no jogo (v1.24: acoes seguidas derrubavam a conexao)
WBOT_TICK_RAPIDO = 0.2
WBOT_TICK_LENTO = 1.0
function WBOT_TickRapido(agora)
	if WBOT.vem or WBOT.segura or WBOT.ataca or WBOT.recua then return true end   -- v2.234
	if WBOT_CaveEntrando(agora) > 0 and WBOT.bolsa == nil and not WBOT.qMorto then return true end   -- v3.13
	if WBOT_QuestOcupado(agora) or WBOT.bolsa ~= nil or WBOT.mailJob or WBOT.qMorto or WBOT.qReviveu then return false end
	if WBOT.enc and (WBOT.enc.rodando or WBOT.enc.forcar) then return false end
	if WBOT_EmBatalha(agora) or WBOT.loot or agora < (WBOT.rotaCaveAte or 0) + 1 then return true end
	if WBOT.lutaTime and agora < WBOT.lutaTime.ate + 1 then return true end
	return (WBOT_FollowLigado() and not WBOT.modoQuest and not WBOT.caveRun) or WBOT_FayLigada() == true
end

function WBOT_Tick()
	local agora = WBOT_Agora()
	if agora < WBOT.proxTick then return end
	WBOT.proxTick = agora + (WBOT_TickRapido(agora) and WBOT_TICK_RAPIDO or WBOT_TICK_LENTO) - 0.05
	-- v1.58: as pocoes de batalha valem tambem enquanto a fila de acoes (falar, links, quest) trabalha; antes o tick
	-- parava aqui e, na cave com quest de falar, o personagem ficava sem pocao
	local morto = uiUserIsDead() == true
	if not morto then WBOT_Pocoes(agora) end
	if WBOT.descSit and agora - WBOT.descSit.ult > 3 then WBOT_DescLevantar(agora) end   -- v2.239
	if WBOT_LogLigado() and agora >= (WBOT.proxLogInfo or 0) then
		WBOT.proxLogInfo = agora + 2
		local hp, maxhp = uiGetMyInfo("Hp")
		local mp, maxmp = uiGetMyInfo("MpSp")
		local c, x, y = WBOT_Posicao()
		local tid, tnome, _, _, _, _, _, _, thp = WBOT_AlvoInfo()
		WBOT_Log(string.format("INFO HP %s/%s MP %s/%s pos %s,%s,%s target %s %s hp %s%s%s", tostring(hp),
			tostring(maxhp), tostring(mp), tostring(maxmp), tostring(c), tostring(x), tostring(y), tostring(tid),
			tostring(tnome), tostring(thp), morto and " DEAD" or "", WBOT.descansando and " RESTING" or ""))
	end
	if WBOT_FilaOcupada() then return end
	if WBOT.wir then WBOT_Estado(string.format("Walking to %d,%d (-wir stops)", WBOT.wir.x, WBOT.wir.y)) return end   -- v2.212
	if WBOT.enc and WBOT.enc.rodando then  -- v1.43: encantando (Away 5 min): o bot espera terminar
		WBOT_Estado("Enhancing talisman (bot paused)")
		return
	end
	-- v2.141: arma fora do corpo (qualquer motivo) = equipa antes de lutar; sem apanhar, nao puxa mob
	local okD, destr = pcall(WBOT_Destravar, agora)   -- v2.256: posicao velha no client
	if not okD and WBOT_Log then pcall(WBOT_Log, "WALK unstuck error: " .. tostring(destr)) end
	if okD and destr then return end
	local okP, peca = pcall(WBOT_PecaGuarda, agora)   -- v2.266: a peca que o Destravar tirou volta
	if not okP and WBOT_Log then pcall(WBOT_Log, "WALK unstuck error: " .. tostring(peca)) end
	if okP and peca then return end
	local okA, semArma = pcall(WBOT_ArmaGuarda, agora)
	if okA and semArma then
		pcall(WBOT_AlvoSet, 0)
		return
	end
	-- v1.186: a arma/assistente que o bot tirou para encantar volta ANTES de lutar (nao ataca sem arma)
	if WBOT.enc and WBOT_EncFaltaArma and WBOT_EncFaltaArma() then
		if agora >= (WBOT.enc.proxReeq or 0) then
			WBOT.enc.proxReeq = agora + 2
			pcall(WBOT_EncReequipar)
		end
		WBOT_Estado("Equipping the weapon back before fighting")
		return
	end
	-- v1.81: encantar pedido (energia cheia / depois de morrer / depois de quest): fica parado para o encantamento sair;
	-- apanhando ou morto, segue normal
	-- v2.139: depois de parado (E.pronto) a tarefa segura o bot ate a arma voltar (antes soltava ao tirar a arma, o bot
	-- andava e o Enhance devolvia a arma sem encantar); quest ocupada so adia o comeco
	local encPronto = WBOT.enc and WBOT.enc.forcar and WBOT.enc.pronto
	-- v2.200: seguindo alguem e longe dele (mais de 10) = nao segura: o Follow anda ate ele e o encantamento comeca la
	local encLonge = WBOT.enc and WBOT.enc.forcar and not encPronto and WBOT_EncLongeSeguido(agora)
	if WBOT.enc and WBOT.enc.forcar and WBOT.enc.forcarIni and (encPronto or not WBOT_Correndo(agora)) and agora >= (WBOT.atacadoAte or 0) and uiUserIsDead() ~= true
		and not encLonge and (encPronto or (not WBOT_QuestOcupado(agora) and not WBOT_EncLutando(agora))) then   -- v2.128 / v2.138: termina a luta antes
		WBOT_IrFim()
		-- v2.91: um pedido de parar onde estou (o caminho pedido antes continuava e o encantamento nao saia)
		if WBOT.enc.parouIni ~= WBOT.enc.forcarIni then
			WBOT.enc.parouIni = WBOT.enc.forcarIni
			local c0, x0, y0 = WBOT_Posicao()
			if x0 then pcall(WBOT_Andar, "enc:parar", c0, x0, y0) end
		end
		if not encPronto then WBOT_Estado("Waiting to enhance (" .. tostring(WBOT.enc.motivo or "") .. ")") end
		WBOT_QPausarPrazos(agora)   -- v2.183
		return
	end

	if uiUserIsDead() == true then
		-- v2.243: renascer com menos vida que antes de morrer nao e pancada
		WBOT.hpAntes, WBOT.hpCaiuAte, WBOT.hpCaiuT, WBOT.atacadoAte, WBOT.gravaApanhouAte = nil, 0, nil, 0, 0
		-- "Revive and keep trying" (modo Quest): revive no ponto de renascer (botao da janela de morte), descansa ali e
		-- volta ao objetivo da quest
		local reviver
		if WBOT.modoQuest then reviver = WBOT_QReviverLigado() else reviver = WBOT_RevLigado() end
		if not WBOT.qMorto and not WBOT.morreuVisto then   -- v2.140: conta a morte na quest atual
			WBOT.morreuVisto = true
			WBOT.morreuN = (WBOT.morreuN or 0) + 1   -- v2.243
			pcall(WBOT_QMorreu, agora)
			pcall(WBOT_CorreMorreu, agora)   -- v2.228
			pcall(WBOT_SfMorreu)             -- v2.288
			pcall(WBOT_CaveMorreuSo, agora)  -- v3.11
		end
		-- v2.156 cave mode: ninguem revive sozinho (nem com "Revive and keep trying"); espera o Revive da Fay
		-- v2.288: Cave mode com o time sem fada: ninguem vai reviver: cada um revive sozinho
		if WBOT_CaveModeAtivo and WBOT_CaveModeAtivo(agora) then
			if WBOT_SfSem() then reviver = true end
		end
		if WBOT_CaveModeAtivo and WBOT_CaveModeAtivo(agora) and not WBOT_SfSem() then
			WBOT_CaveModeMorto(agora, true)
			return
		end
		if reviver then
			if not WBOT.qMorto and not WBOT.modoQuest then WBOT.iniCaca = WBOT.ini end   -- ponto do Start
			WBOT.qMorto = true
			if uiUserCanRevive() == true then
				if agora >= (WBOT.qProxReviver or 0) then
					WBOT.qProxReviver = agora + 3
					WBOT_Fila(function() uiUserRevive() end)
				end
				WBOT_Estado("Dead - reviving")
			else
				local falta = uiGetCanReviveTimeLeft and uiGetCanReviveTimeLeft()
				WBOT_Estado("Dead - revive in " .. tostring(falta or "?") .. " s")
			end
			return
		end
		WBOT_Desligar("Dead - stopped")
		return
	end
	WBOT.morreuVisto = nil
	if WBOT.caveDesiste and WBOT_CaveDesistir(agora) then return end   -- v3.11
	if WBOT.cmMorto then pcall(WBOT_CaveModeReviveu, agora) end   -- v2.156
	if WBOT.qMorto then             -- acabou de reviver
		WBOT.qMorto = false
		WBOT.qReviveu = agora + 2
		if WBOT_GetCfg("WBotEncMorte") == "1" and WBOT_EncForcar then WBOT_EncForcar("after dying") end   -- v1.81
		WBOT.qAtual, WBOT.qNoPonto, WBOT.qIndo, WBOT.qPos = nil, nil, nil, nil
		WBOT.qMelhor, WBOT.qPontoReal = nil, nil   -- v2.140
		WBOT.qEntregando, WBOT.qConcluir = nil, nil
		WBOT.alvoId, WBOT.voltando = nil, false
		WBOT_Fila(function() WBOT_AlvoSet(0) end)
	end
	WBOT_CorreTick(agora)          -- v2.228: morreu: volta ao time sem lutar
	if WBOT.qReviveu and WBOT.bolsa ~= nil then
		-- v2.166: morreu indo ao NPC (compra/venda/armazem/correio/leilao): nada de descansar no ponto de renascer (sem
		-- pocao ficava ali parada); retoma a ida ja, com o prazo de novo, e no fim volta ao ponto de caca (B.ini)
		local B = WBOT.bolsa
		B.desde, B.passo, B.E, B.aberta = agora, 0, {}, false
		WBOT.qReviveu, WBOT.qDescReviver, WBOT.iniCaca = nil, nil, nil
		WBOT_IrFim()
		if WBOT_Log then pcall(WBOT_Log, "BAG trip: revived, going on to the NPC") end
	end
	if WBOT.qReviveu then
		if agora < WBOT.qReviveu then
			WBOT_Estado("Revived")
			return
		end
		if not WBOT.qDescReviver then   -- descansa no lugar onde nasceu antes de voltar
			local rc, rx, ry = WBOT_Posicao()
			if rc then WBOT.ini = {rc, rx, ry} end
			WBOT.descansando, WBOT.descansoInicial = false, true
			WBOT.qDescReviver = true
		end
		WBOT_Pocoes(agora)
		WBOT.descansoMeta = WBOT_CorreMeta(agora)   -- v2.228
		local descansa = WBOT_Descanso(agora, false, 0)
		WBOT.descansoMeta = nil
		if descansa then return end
		WBOT.qReviveu, WBOT.qDescReviver = nil, nil
		-- caca normal: volta ao ponto do Start (fora do raio = "Going back" pelo uiWorldMap_AutoWalk)
		if not WBOT.modoQuest and WBOT.iniCaca then
			WBOT.ini, WBOT.iniCaca = WBOT.iniCaca, nil
			WBOT.voltando, WBOT.proxAndar = false, 0
			WBOT_IrFim()
		end
		WBOT_CorreTick(agora)      -- v2.228
	end

	if agora >= (WBOT.conhecidosProx or 0) then   -- v1.106: itens que ja estao na bolsa/equipados
		WBOT.conhecidosProx = agora + WBOT_CONHECIDOS_INTERVALO
		pcall(WBOT_ConhecidosScan)
	end
	WBOT_Pocoes(agora)
	-- v2.136 (log do Char27: saiu para vender, o time entrou em luta e ele voltou para ajudar e morreu): com uma ida da
	-- bolsa em andamento (vender / armazem / correio / leilao) o personagem termina o que foi fazer: nada de Fay do
	-- time, Defend, Gather, guarda do encantamento, Follow nem modo Quest. Apanhando, luta ali mesmo e segue.
	local bolsaOcup = WBOT.bolsa ~= nil
	if WBOT.montaJob then                  -- v2.236: Mount antes do Come (esperando do lado, a montaria so saia 15 s depois)
		local ok, r = pcall(WBOT_OrdemMontar, agora)
		if not ok then WBOT.montaJob = nil end
		if ok and r then return end
	end
	-- v2.234: "Come" do menu do time: vem sem lutar nem curar no caminho
	if WBOT.vem then
		local ok, r = pcall(WBOT_OrdemVir, agora)
		if not ok then WBOT.vem = nil; if WBOT_Log then pcall(WBOT_Log, "ORDER error: " .. tostring(r)) end end
		if ok and r then return end
	end
	-- v2.235: Back e a volta da venda / correio (ordens do menu do time)
	for _, nf in ipairs({"WBOT_OrdemRecuar", "WBOT_OrdemVoltar"}) do
		local ok, r = pcall(_G[nf], agora)
		if not ok then
			WBOT.recua, WBOT.montaJob, WBOT.ordemVolta = nil, nil, nil
			if WBOT_Log then pcall(WBOT_Log, "ORDER error: " .. tostring(r)) end
		elseif r then return end
	end
	if not bolsaOcup and not WBOT_Correndo(agora) and WBOT_Fay(agora) then
		if WBOT_ManaDescansando() then WBOT.mana.visto = agora end   -- v2.246: curar daqui nao acaba o descanso de mana
		return
	end
	if WBOT.soFay and not WBOT.segura and not WBOT.ataca then              -- "Start Fay only": sem caca, sem voltar ao ponto, sem loot
		WBOT_Estado("Fay only: watching team")
		return
	end
	-- v1.28: perdeu HP = esta sendo atacado (marca por WBOT_Q_ATACADO s; vale tambem para quem veio seguindo no caminho)
	local hpAgora, hpMaxA = uiGetMyInfo("Hp")
	if hpAgora and WBOT.hpAntes and hpAgora < WBOT.hpAntes and not WBOT_HpDePeca(agora, hpMaxA, WBOT.hpMaxAntes) then
		WBOT.atacadoAte = agora + WBOT_Q_ATACADO
		WBOT.hpCaiuAte = agora + WBOT_Q_ATACADO   -- v1.147: so HP caindo (o atacadoAte tambem e ligado pelo Defend/Assist)
		WBOT.ultLuta = agora                -- v1.84: apanhou = em batalha
		WBOT.hpCaiuT = agora                -- v2.139: quando apanhou por ultimo
	end
	WBOT.hpAntes, WBOT.hpMaxAntes = hpAgora, hpMaxA
	local segura = false                   -- v2.234: "Hold" do menu do time
	if WBOT.ataca then                     -- v2.235: "Attack": vale tambem em Hold (depois volta ao ponto)
		local ok, r = pcall(WBOT_OrdemAtacar, agora)
		if not ok then WBOT.ataca = nil; if WBOT_Log then pcall(WBOT_Log, "ORDER error: " .. tostring(r)) end end
		if ok and r == true then return end
		segura = ok and r == "luta"
	end
	if WBOT.segura and not segura then
		local ok, r = pcall(WBOT_OrdemSegurar, agora)
		if not ok then WBOT.segura = nil; if WBOT_Log then pcall(WBOT_Log, "ORDER error: " .. tostring(r)) end end
		if ok and r == true then return end
		segura = ok and r == "luta"
	end
	if not bolsaOcup and not segura then pcall(WBOT_Defender, agora) end   -- v1.107: Defend team
	if not bolsaOcup then   -- v1.121: "Gather team here"
		local ok, r = pcall(WBOT_Reunir, agora)
		if ok and r then return end
	end
	if WBOT_ResetEspera(agora) then return end   -- v2.49: Reset cave
	local guarda = false                   -- v2.107: membro do time encantando = vou proteger (fora de cave)
	if segura then guarda = true
	elseif not bolsaOcup then
		local ok, r = pcall(WBOT_Guarda, agora)
		if not ok and WBOT_Log then pcall(WBOT_Log, "GUARD error: " .. tostring(r)) end
		if ok and r == true then return end
		guarda = ok and r == "cacar"
	end
	if WBOT.mailJob and agora >= (WBOT.hpCaiuAte or 0) then return end   -- v2.113: indo ao Post Officer (caixa do WBOT)
	pcall(WBOT_PetTick, agora)             -- v2.142: racao do pet (felicidade abaixo da %)
	if not guarda and WBOT.bolsa == nil then   -- v2.142: pocao dos atalhos acabou = troca o atalho / vai comprar
		local okS, rS = pcall(WBOT_SfTick, agora)   -- v2.288: time sem fada
		if not okS and WBOT_Log then pcall(WBOT_Log, "NOFAY error: " .. tostring(rS)) end
		local ok, r = pcall(WBOT_PotTick, agora)
		if not ok and WBOT_Log then pcall(WBOT_Log, "POT error: " .. tostring(r)) end
	end
	if not guarda then                     -- v2.110: bolsa cheia = vende / guarda / manda por correio
		local ok, r = pcall(WBOT_Bolsa, agora)
		if not ok and WBOT_Log then pcall(WBOT_Log, "BAG error: " .. tostring(r)) end
		if ok and r then return end
	end
	if WBOT.bolsa ~= nil then   -- v2.166: ida ao NPC em andamento: nao luta, nao segue time, nao faz quest
		WBOT.voltando = false
		WBOT.followAte, WBOT.followSoAlvo, WBOT.followMontadoAte = nil, nil, nil
		return
	end
	do                                     -- v2.276: confere os corpos antes de qualquer passo (quest, Follow, cave run)
		local ok, r = pcall(WBOT_CorpoVer, agora)
		if not ok and WBOT_Log then pcall(WBOT_Log, "LOOT error: " .. tostring(r)) end
		if not guarda then
			ok, r = pcall(WBOT_LootAntes, agora)
			if not ok then
				WBOT.corpos = nil
				if WBOT_Log then pcall(WBOT_Log, "LOOT error: " .. tostring(r)) end
			elseif r then return end
		end
	end
	-- v2.205: aba Hell Print (Damage com a caixa marcada, ou app/coleta aberta pelo "+ Open" do Damage)
	local hellCaca = false
	if not guarda and WBOT_HellAtivo() then
		local ok, r = pcall(WBOT_HellTick, agora)
		if not ok then
			WBOT_Estado("Hell Print error: " .. tostring(r))
			if WBOT_Log then pcall(WBOT_Log, "HELL error: " .. tostring(r)) end
			return
		end
		if r then return end
		hellCaca = true
	end
	if not guarda and not hellCaca and not WBOT.modoQuest and not WBOT.caveRun and not WBOT.huntIr then   -- v1.162: Follow (painel Team)
		local ok, r = pcall(WBOT_Follow, agora)
		if not ok then
			WBOT_Estado("Error: " .. tostring(r))
			return
		end
		if r then return end
	end
	-- "Start quests": anda ate o objetivo / entrega; ao chegar no objetivo, caca ali (WBOT.ini = ponto do objetivo)
	-- v1.59: modo Quest sem alvo vivo e com HP/MP abaixo da % de descanso: descansa ALI antes de qualquer passo da
	-- quest (andar pela rota da cave, ir falar com NPC, ir ao alvo). Antes, depois de cada briga o modo Quest ja pedia
	-- o proximo caminho e o descanso nunca entrava (o personagem ia de mob em mob ate morrer).
	if not guarda and (WBOT.modoQuest or WBOT.caveRun or WBOT.huntIr) then   -- v1.149: cave run (janela Caves) tambem descansa antes de cada passo
		local qid, _, _, _, _, _, _, _, qhp = WBOT_AlvoInfo()
		local qvivo = qid ~= nil and qid ~= 0 and qhp ~= nil and qhp > 0
		if not qvivo and WBOT_PrecisaDescanso(agora) then
			local c, x, y = WBOT_Posicao()
			-- v2.260 (Char6 25/12): longe do ponto (foi comprar pocao no meio do descanso) = o descanso continua AQUI; antes
			-- "voltava" ao ponto com o caminho apagado a cada tick (WBOT_IrFim abaixo) e nao saia do lugar
			if c and (not WBOT.descansando or WBOT.ini == nil or WBOT_Distancia() > WBOT_PERTO_DO_PONTO) then WBOT.ini = {c, x, y} end
			WBOT_IrFim()
			WBOT.semCaca = false
		elseif WBOT.caveRun then
			local ok, r = pcall(WBOT_CaveRun, agora)
			if not ok then
				WBOT_Estado("Error: " .. tostring(r))
				return
			end
			if r then return end
		elseif WBOT.huntIr then                         -- v2.229
			local ok, r = pcall(WBOT_HuntIr, agora)
			if not ok then
				WBOT_Estado("Error: " .. tostring(r))
				return
			end
			if r then return end
		elseif WBOT_Quest(agora) then
			return
		end
	end
	-- v1.161: Start normal (sem quest e sem cave escolhida na janela Caves) = bot normal, tambem dentro de cave com rota
	-- desenhada: nao segue a rota (antes, v1.139, seguia). A rota so vale no modo Quest e no cave run.

	local raio = WBOT_Num("ebRaio", 40)
	-- v1.147: trava + range: a caca fica no circulo de raio = range em volta da posicao gravada quando a caixa "range"
	-- foi marcada (passou dele = volta ao centro, inclusive depois de morrer)
	local centroR = (agora >= (WBOT.followAte or 0)) and WBOT_RangeCentro()   -- v1.162: Follow manda
	if centroR then
		WBOT.ini = centroR
		raio = WBOT_Num("ebTravaRange", 15)
	end
	local dist = WBOT_Distancia()
	local id, nomeAlvo, _, _, _, _, _, _, hp = WBOT_AlvoInfo()
	if id ~= nil and id ~= 0 and hp ~= nil and hp > 0 and WBOT_IdAmigo(id) then id, nomeAlvo, hp = nil, nil, nil end   -- v2.238: eu mesmo / do time nao e alvo
	local vivo = id ~= nil and id ~= 0 and hp ~= nil and hp > 0
	-- v2.202: mob que o bot nunca ataca (WBOT_MOB_NUNCA, ex. Santa Mushroom): solta e ignora, em qualquer modo
	if vivo and WBOT_MobNunca(nomeAlvo) then
		WBOT.ignorados = WBOT.ignorados or WBOT_TabId()
		WBOT.ignorados[id] = agora + WBOT_MOB_NUNCA_IGNORA
		WBOT.alvoId, WBOT.alvoHp = nil, nil
		if WBOT.alvoLuta == id then WBOT.alvoLuta = nil end
		if WBOT_Log and agora >= (WBOT.nuncaLog or 0) then
			WBOT.nuncaLog = agora + 10
			pcall(WBOT_Log, "TARGET skip " .. tostring(nomeAlvo) .. " (never attacked)")
		end
		-- o TAB com ele selecionado passa ao proximo (soltar antes fazia o TAB pegar ele de novo)
		WBOT.proxAlvo = agora + 0.4
		WBOT_AlvoTab()
		WBOT_Estado("Skipping " .. tostring(nomeAlvo) .. " (never attacked)")
		return
	end
	-- v2.279: na cave, alvo do outro lado da parede: larga, sem gastar tempo nele (tambem apanhando / ajudando o time)
	if vivo and WBOT_ParedeCorta(agora, id, nomeAlvo, hp) then
		WBOT.alvoId, WBOT.alvoHp, WBOT.alvoDono = nil, nil, nil
		if WBOT.alvoLuta == id then WBOT.alvoLuta = nil end
		pcall(WBOT_AlvoSet, 0)
		if agora < (WBOT.hpCaiuAte or 0) and agora >= (WBOT.proxAlvo or 0) then   -- alguem bate em mim: procura quem
			WBOT.proxAlvo = agora + 0.4
			WBOT_AlvoTab()
		end
		id, nomeAlvo, hp, vivo = nil, nil, nil, false
		WBOT_Estado("Target behind the wall, moving on")
		if WBOT.rotaCaveAte == nil or agora >= WBOT.rotaCaveAte then return end
	end
	-- v2.202: Follow (defesa do time e "in battle (nearest enemy)"): mob passivo (WBOT_PASSIVOS, so ataca se for
	-- atacado) nao e puxado pelo TAB; so o alvo do seguido ou um que ja bate em mim (eu lutava com ele)
	local FP = WBOT.followSemPassivo
	if vivo and FP and agora < FP.ate and id ~= FP.id and WBOT_MobPassivo(nomeAlvo)
			and not (id == WBOT.alvoLuta and WBOT_FollowApanhando(agora)) then
		WBOT.ignorados = WBOT.ignorados or WBOT_TabId()
		WBOT.ignorados[id] = agora + WBOT_FOLLOW_SO_LUTA_IGNORA
		WBOT.alvoId, WBOT.alvoHp = nil, nil
		if WBOT_Log and agora >= (WBOT.passivoLog or 0) then
			WBOT.passivoLog = agora + 10
			pcall(WBOT_Log, "FOLLOW skip " .. tostring(nomeAlvo) .. ": passive mob (attacks only if attacked)")
		end
		WBOT.proxAlvo = agora + 0.4
		WBOT_AlvoTab()
		WBOT_Estado("Follow: skipping " .. tostring(nomeAlvo) .. " (passive)")
		return
	end

	-- longe do ponto: larga o alvo e volta; v1.35: so caca de novo quando CHEGA ao ponto inicial (antes bastava a
	-- metade do raio e ele voltava a atacar no meio do caminho)
	-- v1.35: na volta fica atento a vida: as pocoes de batalha ja valem no caminho (WBOT_Pocoes acima) e, se estiver
	-- perdendo HP (monstro seguindo), para e luta com quem bate; sem perder HP por WBOT_Q_ATACADO s e com o alvo morto,
	-- pede o caminho de novo e continua voltando
	-- v1.38: o alvo com que estava lutando morreu (HP 0 ou sumiu do alvo) -> marca a volta ao ponto (depois do loot)
	WBOT_MorteVer(agora, id, hp)
	local lutaNaVolta = false
	-- v2.78: perseguindo um mob do objetivo para fora do raio: o ponto de caca vai para o grupo de spawns dele (antes
	-- soltava o mob, voltava ao ponto e ia de novo, sem parar)
	if dist > raio and not WBOT.voltando and vivo and WBOT.modoQuest and WBOT_QSegueMob(agora, nomeAlvo) then dist = WBOT_Distancia() end
	if dist > raio or (WBOT.voltando and dist > WBOT_CHEGOU_VOLTA) then
		if not WBOT.voltando then
			WBOT.voltando = true
			if vivo then pcall(WBOT_AlvoSet, 0) end
		end
		local revida = WBOT_FbRevida(agora)   -- v2.228
		if not revida and vivo then pcall(WBOT_AlvoSet, 0); vivo = false end
		if revida and (agora < (WBOT.atacadoAte or 0) or (WBOT.voltaLuta and vivo and not WBOT_AlvoIgnorado(agora, id))) or (vivo and WBOT_AlvoProtegido(agora, WBOT_PRIO_ACAO)) then
			lutaNaVolta = true
			WBOT.voltaLuta = true
			if WBOT_Desmontar(agora) then return end   -- v1.39: luta a pe
		else
			if WBOT.voltaLuta then         -- acabou a briga: caminho novo
				WBOT.voltaLuta = false
				WBOT_IrFim()
			end
			-- v2.231 (Char30 23/12: 1940 a pe ate o hunt point): longe do ponto = viaja como na ida a cave (teleporte / Token)
			if dist > WBOT_FOLLOW_TELE_MIN and not WBOT.modoQuest and not WBOT.caveRun and not centroR and WBOT.bolsa == nil
					and not WBOT_FollowLigado() and WBOT.ini and WBOT.ini[1] and agora >= (WBOT.huntSemAte or 0) then
				WBOT_HuntComecar(WBOT.ini)
				return
			end
			-- v2.74: sem caminho de volta depois de WBOT_VOLTA_FALHAS pedidos seguidos sem andar (inteiro, metade, um
			-- quarto...) = caca onde esta (so na caca normal; quest, cave run e range tem o ponto deles)
			local an = WBOT.anda
			if an and (an.voltaFalhas or 0) >= WBOT_VOLTA_FALHAS and not WBOT.modoQuest and not WBOT.caveRun
					and not centroR and dist < 99999 then
				local pc, px, py = WBOT_Posicao()
				if pc then
					WBOT_Log(string.format("STATE No path back to the hunt point %d,%d from %d,%d: hunting here",
						math.floor(WBOT.ini[2]), math.floor(WBOT.ini[3]), math.floor(px), math.floor(py)))
					pcall(uiClientMsg, "WBOT: no path back to the hunt point, hunting here.")
					WBOT.ini = {pc, px, py}
					WBOT.voltando, WBOT.voltaLuta = false, false
					WBOT_IrFim()
					return
				end
			end
			local st = WBOT_IrAoPonto(agora)
			if dist >= 99999 then
				WBOT_Estado("Going back (other map) - " .. st)
			else
				WBOT_Estado(string.format("Going back (%d) - %s", math.floor(dist), st))
			end
			return
		end
	end
	if not lutaNaVolta then
		if WBOT.voltando then WBOT_IrFim() end   -- chegou
		WBOT.voltando, WBOT.voltaLuta = false, false
		-- v1.39: no ponto desce da montaria antes de lutar. v2.23 (pedido do usuario): so desce com alvo vivo ou
		-- apanhando; sem alvo procura montado ("Looking for target") e o caminho segue montado
		if (vivo or agora < (WBOT.hpCaiuAte or 0)) and not (WBOT.descansando and dist > WBOT_PERTO_DO_PONTO)
				and WBOT_Desmontar(agora) then return end

		if WBOT_Loot(agora, id, hp) then return end
		-- v1.38: matou e a caixa esta marcada: volta ao ponto do Start antes do proximo alvo
		if WBOT.voltaAposMorte then
			WBOT.voltaAposMorte = false
			if dist > WBOT_CHEGOU_VOLTA and not WBOT.soFay then
				WBOT.voltando = true
				if vivo then pcall(WBOT_AlvoSet, 0) end
				WBOT_IrFim()
				WBOT_Estado(string.format("Kill done, back to start (%d)", math.floor(dist)))
				return
			end
		end
		if WBOT_Descanso(agora, vivo, dist) then return end

		-- Fay sem teclas de skill: so cuida do time, nao caca
		if WBOT_FayLigada() and WBOT_FaySemSkills() then
			WBOT_Estado("Fay: watching team")
			return
		end
	end

	-- v2.139: encantar pedido (energia cheia etc.): termina so a luta em andamento (o alvo ja atacado), nao puxa mob
	-- novo (TAB); apanhando, luta normal
	-- (apanhando = HP caiu no ultimo 1,5 s depois da ultima morte; a pancada do mob que acabou de morrer nao conta,
	-- senao o bot puxava outro mob a cada morte e nunca parava para encantar)
	local encApanha = WBOT.hpCaiuT and agora - WBOT.hpCaiuT < 1.5 and WBOT.hpCaiuT > (WBOT.ultMorte or -999) + 0.3
	if WBOT.enc and WBOT.enc.forcar and not WBOT_Correndo(agora) and not encApanha and not WBOT_EncLongeSeguido(agora) then
		if vivo and id ~= WBOT.alvoLuta then
			pcall(WBOT_AlvoSet, 0)
			WBOT.alvoId, WBOT.alvoHp = nil, nil
			vivo = false
		end
		if not vivo then
			WBOT_Estado("Waiting to enhance (" .. tostring(WBOT.enc.motivo or "") .. ")")
			return
		end
	end
	-- v2.157: defesa do Follow pelo TAB: so mob ja em combate (vida abaixo do maximo) ou pancada fresca em mim
	if vivo and WBOT.followSoLuta and agora < WBOT.followSoLuta.ate then
		local _, nmF, _, _, _, _, _, _, hpF, maxF = WBOT_AlvoInfo()
		if not WBOT_FollowSoLutaOk(agora, id, tonumber(hpF), tonumber(maxF), nmF) and not WBOT_AlvoProtegido(agora, WBOT_PRIO_ACAO) then
			WBOT.ignorados = WBOT.ignorados or WBOT_TabId()
			WBOT.ignorados[id] = agora + WBOT_FOLLOW_SO_LUTA_IGNORA
			pcall(WBOT_AlvoSet, 0)
			WBOT.alvoId, WBOT.alvoHp = nil, nil
			vivo = false
			if WBOT_Log and agora >= (WBOT.soLutaLog or 0) then
				WBOT.soLutaLog = agora + 5
				pcall(WBOT_Log, "FOLLOW skip " .. tostring(nmF) .. ": not in battle (full HP, nobody hitting me)")
			end
			WBOT_Estado("Follow: skipping " .. tostring(nmF) .. " (not in battle)")
			return
		end
	end
	-- v2.129: Follow so com o alvo do seguido: nao puxa mob novo (TAB) e solta alvo que ele nao ataca e que nao bate em
	-- mim (nem ja em luta comigo)
	local FS = WBOT.followSoAlvo
	-- v2.157: "apanhando" = pancada fresca depois da ultima morte (a janela de 4 s seguia depois do loot e o TAB puxava
	-- mob parado); mob com a vida cheia (nao esta em combate) e solto mesmo logo depois de uma luta
	if FS and agora < FS.ate and not WBOT_FollowApanhando(agora) then
		local _, nmS, _, _, _, _, _, _, hpS, maxS = WBOT_AlvoInfo()
		local cheio = tonumber(hpS) and tonumber(maxS) and tonumber(maxS) > 0 and tonumber(hpS) >= tonumber(maxS)
		if vivo and id ~= FS.id and not WBOT_AlvoProtegido(agora, WBOT_PRIO_ACAO) and (cheio or not WBOT_EmBatalha(agora) or WBOT_MobPassivo(nmS)) then   -- v2.202: passivo que ele nao ataca
			pcall(WBOT_AlvoSet, 0)
			WBOT.alvoId, WBOT.alvoHp = nil, nil
			vivo = false
		end
		if not vivo then
			WBOT_Estado("Follow: waiting for the leader's next target")
			return
		end
	end
	-- v2.167 (pedido do usuario: "Attack target if attacked" / "Attack target if HP % >=" no bot geral, coluna
	-- principal "Fight back" / "Pull at HP%"): no Start normal, com a vida abaixo da % nao puxa mob novo e solta o alvo
	-- que nao esta batendo; apanhando so revida com "Fight back" marcado. Modo Quest e cave seguem as regras deles.
	if not WBOT.modoQuest and not WBOT.caveRun and not WBOT.ataca then
		local abaixo, php, lim = WBOT_QHpAbaixo()
		if abaixo then
			local revida = agora < (WBOT.hpCaiuAte or 0) or WBOT_AlvoFerindo(agora, id)    -- v2.239 / v2.228: apanhando revida sempre (parado apanhando nunca ajuda)
			if vivo and not revida then
				pcall(WBOT_AlvoSet, 0)
				WBOT.alvoId, WBOT.alvoHp = nil, nil
				vivo = false
			end
			if not vivo then
				WBOT_Estado("Waiting HP " .. tostring(php) .. "% (pull at " .. tostring(lim) .. "%)")
				WBOT_DescSentar(agora)   -- v2.239
				return
			end
		end
	end
	if not vivo then
		if WBOT.modoQuest and WBOT.semCaca then    -- v1.49: CAVE com HP abaixo da %: nao puxa monstro
			WBOT_Estado(WBOT.semCacaHp and WBOT.qHpTxt or "Cave: waiting HP to attack")
			WBOT_DescSentar(agora)   -- v2.239
			return
		end
		-- v2.239: cave run esperando o time (portao do teleporte etc.): sem apanhar, nao da TAB nem puxa mob
		-- v2.243: so pancada DEPOIS da ultima morte: na janela de 4 s o TAB puxava o proximo parado ("Opening body" ->
		-- "Looking for target" -> "Fighting", log do Char30 na Happiness Hall)
		if WBOT.caveRun and WBOT.semCaca and not WBOT_FollowApanhando(agora) then return end
		if agora >= WBOT.proxAlvo then   -- v1.131: TAB primeiro (o mais perto); por tipo so se o TAB pegar outro
			WBOT_AlvoTab()
			WBOT.proxAlvo = agora + 0.6
		end
		if WBOT.modoQuest and not lutaNaVolta and WBOT_QSemMob(agora) then return end   -- v2.78
		if lutaNaVolta then
			WBOT_Estado("Attacked while going back")
		else
			WBOT_Estado("Looking for target")
		end
		return
	end
	if lutaNaVolta then WBOT_Estado("Fighting while going back") end
	-- v2.11: o objeto da coleta (Wooden Box, Fresh Wild Fruit...) nao e inimigo: solta e procura quem bate
	if WBOT_AlvoEhObjetoColeta(agora, id, nomeAlvo) then
		pcall(WBOT_AlvoSet, 0)
		WBOT.alvoId, WBOT.alvoHp = nil, nil
		if agora >= WBOT.proxAlvo then
			WBOT.proxAlvo = agora + 0.6
			WBOT_AlvoTab()
		end
		WBOT_Estado("Looking for the attacker")
		return
	end

	-- quest: alvo com outro nome -> TAB de novo (depois de muitos, aceita qualquer um por 60 s)
	-- v1.28: chegou no ponto sendo atacado: luta primeiro com qualquer um (o TAB pega o mais perto, quem esta batendo);
	-- o filtro do nome volta quando para de perder HP
	-- v2.0: apanhando OU alvo com dono de prioridade >= acao (time, rota, duelo): os filtros abaixo nao soltam
	local atacado = agora < (WBOT.atacadoAte or 0) or WBOT_AlvoProtegido(agora, WBOT_PRIO_ACAO)
	-- v1.68: mob de alvo ja completo em todas as quests marcadas (ex.: "Kill Mobster 10/10"): pula, tambem no modo
	-- "qualquer monstro"; so luta com ele se estiver apanhando
	if WBOT.modoQuest and vivo and not atacado then
		if agora >= (WBOT.qFeitosProx or 0) then
			WBOT.qFeitosProx = agora + 2
			pcall(WBOT_QFeitosCalc)
		end
		if WBOT_QNomeFeito(nomeAlvo) then
			if WBOT_QAlvoPorTipo(agora) then return end   -- v1.118
			-- v1.164: sem mob do alvo que falta a vista: ignora este, conta erro e vai ao spawn do que falta (antes o TAB
			-- pegava sempre o mesmo mob completo e o bot ficava parado em "Skipping X (done)")
			pcall(WBOT_QFeitoSemAlvo, agora, nomeAlvo)
			return
		end
	end
	-- v1.102: trava de mira: alvo vivo com outro nome e sem apanhar -> TAB de novo ate achar o travado
	local travado = false
	-- v1.132: no modo Quest a trava so vale se o mob travado for alvo da quest (senao a quest manda)
	local travaQuest = WBOT.modoQuest and WBOT.qAlvoNome and not WBOT_QNomeExato(WBOT_TravaNome())
	if agora < (WBOT.rotaCaveAte or 0) then   -- v1.140: na rota da cave a trava so vale para mob dela
		local ccT = WBOT_Posicao()
		if not WBOT_RotaNomeDaCave(ccT, WBOT_TravaNome()) then travaQuest = true end
	end
	if agora < (WBOT.followAte or 0) then travaQuest = true end   -- v1.162: no Follow o alvo e o do seguido
	if vivo and WBOT_TravaLigada() and not travaQuest then
		if nomeAlvo == WBOT_TravaNome() then
			travado = true
			if WBOT.travaIcone == nil then
				local _, _, _, _, _, _, _, ic = WBOT_AlvoInfo()
				if ic then WBOT.travaIcone = ic; pcall(WBOT_TravaDesenha) end
			end
		elseif not (agora < (WBOT.hpCaiuAte or 0)) then
			-- v1.147: so um mob batendo de verdade (HP caindo) passa por cima da trava; antes o atacadoAte ligado pelo
			-- Defend/Assist do time (e na volta depois de morrer) fazia o bot atacar qualquer um
			pcall(WBOT_AlvoSet, 0)
			if agora >= WBOT.proxAlvo then
				WBOT.proxAlvo = agora + 0.6
				WBOT_AlvoTab()
			end
			WBOT_Estado("Locked: looking for " .. WBOT_TravaNome())
			return
		end
	end
	if atacado and WBOT.modoQuest and WBOT.qAlvoNome and vivo and not WBOT_QNomeOk(nomeAlvo) then
		WBOT_Estado("Fighting attacker first")
	end
	if WBOT.modoQuest and WBOT.qAlvoNome and not atacado and not travado and not WBOT_QNomeOk(nomeAlvo) then
		if WBOT_QAlvoPorTipo(agora) then return end   -- v1.118
		if WBOT_QSemMob(agora) then return end        -- v2.78
		if agora >= WBOT.proxAlvo then
			WBOT.proxAlvo = agora + 0.6
			if not WBOT_QErro(agora) then WBOT_AlvoTab() end
		end
		if WBOT.qAlvoNome then
			WBOT_Estado("Looking for " .. WBOT.qAlvoNome)
			return
		end
	end

	-- v1.67: alvo inalcancavel (atras de ladeira/parede: o TAB pega, mas o personagem nao chega). Sem tirar HP dele por
	-- WBOT_ALVO_PRESO s (e sem apanhar): entra na lista de ignorados por WBOT_ALVO_IGNORA s, larga o alvo e da TAB; se o
	-- TAB pegar de novo um ignorado (o mais perto costuma ser o mesmo), da TAB outra vez. Antes: 20 s e o TAB voltava
	-- ao mesmo mob.
	-- v1.94: alcance de ataque aprendido: distancia (uiUserGetTargetDistance) quando o HP do alvo cai
	if id == WBOT.alvoId and WBOT.alvoHp and hp and hp < WBOT.alvoHp then WBOT_AlcanceAmostra() end
	-- v1.94: na rota da cave so luta com quem esta praticamente corpo a corpo; longe (ou sem perder HP) = solta o alvo
	-- e segue a rota (sem a lista de ignorados)
	-- v1.183: o alvo do lider do time (Team: helping) nao e solto por estar longe (os membros alternavam a cada segundo)
	local doLider = WBOT_AlvoProtegido(agora, WBOT_PRIO_ACAO)   -- v2.0: alvo do time/acao (arbitro)
	if WBOT.modoQuest and vivo and hp and agora < (WBOT.rotaCaveAte or 0) and not atacado and not doLider and not WBOT_AlvoPerto(agora, id, hp) then
		WBOT.rotaLonge = WBOT.rotaLonge or WBOT_TabId()
		WBOT.rotaLonge[id] = true
		pcall(WBOT_AlvoSet, 0)
		WBOT.alvoId, WBOT.alvoHp = nil, nil
		WBOT_Estado("Target too far, following the route")
		return
	end
	WBOT.ignorados = WBOT.ignorados or WBOT_TabId()
	if not atacado and not travado and (WBOT.ignorados[id] or 0) > agora then
		if WBOT.modoQuest and WBOT_QSemMob(agora) then return end   -- v2.78
		if agora >= WBOT.proxAlvo then
			WBOT.proxAlvo = agora + 0.4
			WBOT_AlvoTab()
		end
		WBOT_Estado("Skipping unreachable target")
		return
	end
	if id ~= WBOT.alvoId or hp ~= WBOT.alvoHp then
		WBOT.alvoId, WBOT.alvoHp, WBOT.alvoDesde = id, hp, agora
		local _, axN, ayN = WBOT_Posicao()
		WBOT.alvoPos = {axN or 0, ayN or 0, agora}
	elseif WBOT.modoQuest and WBOT_AlvoIndo(agora) then
		WBOT.alvoDesde = agora      -- v2.78: ainda correndo ate o mob (longe) nao e "inalcancavel"
	elseif not atacado and not travado and agora - WBOT.alvoDesde > WBOT_ALVO_PRESO then
		WBOT.ignorados[id] = agora + WBOT_ALVO_IGNORA
		if WBOT_Log then pcall(WBOT_Log, "TARGET unreachable, ignored: " .. tostring(id) .. " " .. tostring(nomeAlvo)) end
		pcall(WBOT_AlvoSet, 0)
		WBOT_AlvoTab()
		WBOT.proxAlvo = agora + 0.4
		WBOT.alvoDesde = agora
		WBOT_Estado("Target unreachable, next one")
		return
	end

	if travado then WBOT_Range(agora) else WBOT.rangeDentro = false end   -- v1.104: dentro do range nao anda
	WBOT.qOcioso = nil     -- v2.78
	WBOT.ultimoAlvo = id   -- para o loot, se o jogo desmarcar o alvo quando ele morrer
	WBOT.alvoLuta = id     -- v1.38: para saber quando ele morre
	WBOT_Estado("Fighting")
	WBOT_Atacar(agora)
end

function layWorld_wtWBotTick_OnUpdate(self, delta)
	WBOT_InstalarChat()   -- o -interface (uiInterfaceEnsureSettings) pode ter recarregado o chat
	if (WBOT.proxLogInst or 0) <= WBOT.relogio then   -- v1.58: embrulhos do log (so com o log ligado)
		WBOT.proxLogInst = WBOT.relogio + 5
		pcall(WBOT_LogInstalar)
	end
	-- oficial, depois de recarregar com -wbotr: o tick da carga anterior continua vivo; so conta o atual
	if WBOT_TICK_OBJ and SAPI.Equal and not SAPI.Equal(self, WBOT_TICK_OBJ) then return end
	if WBOT.recarga then
		local velho = WBOT
		WBOT_RecargaTick(WBOT_Agora())
		if WBOT ~= velho then return end
	end
	if not WBOT.versaoLogada and uiGetMyInfo and (uiGetMyInfo("Role") or "") ~= "" then   -- v2.132: versao carregada no log
		WBOT.versaoLogada = true
		WBOT_Log("LOAD WBOT v" .. tostring(WBOT_VERSAO) .. " loaded")
	end
	if WBOT_REABRIR and WBOT.versaoLogada and WBOT.recarga == nil then   -- v3.15
		WBOT_REABRIR = nil
		pcall(WBOT_JanelaReabrir)
	end
	local okRp, pedida = pcall(WBOT_RecargaPedida)
	if okRp and pedida then
		WBOT_Log("LOAD reload asked by the teams panel")
		return WBOT_ActRecarregar()
	end
	if not uiUserHelpInteractiveByClassId then pcall(WBOT_NpcNativo) end   -- v2.214 (client Nimbus)
	if WBOT_RELIGAR and WBOT.versaoLogada and not WBOT.ligado then   -- v2.177: estava ligado antes do -wbotr
		local R = WBOT_RELIGAR
		WBOT_RELIGAR = nil
		WBOT.recarregou = true   -- v2.284: 67_rotamem
		WBOT_Log("STATE " .. (R.recon and "Reconnected after the drop" or "Reloaded") .. ": starting again" .. (R.quest and " (quests)" or ""))
		if R.quest and WBOT_QLigarDesligar then pcall(WBOT_QLigarDesligar, R.rota) else
			WBOT.religando, WBOT.religaSemCave = true, R.semCave
			pcall(WBOT_LigarDesligar)
			if R.segue and WBOT.ligado then      -- v2.235: "Follow" do menu do time: nem cave run nem hunt point
				local c0, x0, y0 = WBOT_Posicao()
				WBOT.caveRun, WBOT.huntIr, WBOT.voltando, WBOT.ini = nil, nil, false, {c0, x0, y0}
				pcall(WBOT_CRDesenhar)
			end
			if R.soFay and WBOT.ligado then WBOT.soFay = true end   -- v2.234: "Start Fay only" continua so Fay
			WBOT.religando, WBOT.religaSemCave = nil, nil
		end
		if R.recon then pcall(WBOT_ReconVoltou, WBOT.relogio) end   -- v2.225: sem time = aceita o convite do time antigo
	end
	if not self.WBotEventos then        -- eventos da bolsa para a extensao "Ext."
		self.WBotEventos = true
		self:RegisterScriptEventNotify("bag_item_added")
		self:RegisterScriptEventNotify("bag_item_update")   -- v1.105: so log
		self:RegisterScriptEventNotify("event_interactive_with_npc")   -- quests (WBOT_QEvento)
		self:RegisterScriptEventNotify("event_show_task_dialog")
		self:RegisterScriptEventNotify("event_update_task")
	end
	if not self.WBotEventosBolsa then     -- v2.110: janelas de venda, armazem e correio (bolsa cheia)
		self.WBotEventosBolsa = true
		for _, ev in ipairs({"event_open_sale_shop", "CEV_BANK_RECV_DATA", "EVENT_ViewMail", "EVENT_SendMailResult"}) do
			self:RegisterScriptEventNotify(ev)
		end
	end
	if not self.WBotEventosPot then       -- v2.142: janela de compra (pocoes)
		self.WBotEventosPot = true
		self:RegisterScriptEventNotify("event_open_npc_shop")
	end
	if not self.WBotEventosLeilao then    -- v2.120: Auctioneer (aba Loot > Auction)
		self.WBotEventosLeilao = true
		for _, ev in ipairs({"EVENT_UserViewAuction", "EVENT_UserAuctionRep", "EVENT_AuctionBrowseUpdate", "EVENT_AuctionUpdate"}) do
			self:RegisterScriptEventNotify(ev)
		end
	end
	if not self.WBotEventosChat then      -- v1.126: marca propria (com -wbotr a WBotEventos ja estava ligada)
		self.WBotEventosChat = true
		self:RegisterScriptEventNotify("event_chat_received")   -- ordens do time pelo chat (v1.123)
	end
	if not self.WBotEventosRank then      -- v3.27: tabela de guilds (73_grank)
		self.WBotEventosRank = true
		self:RegisterScriptEventNotify("RefreshRankResult")
	end
	-- relogio de tempo real somado pelo delta, em ms (os.clock e tempo de CPU)
	if delta ~= nil then WBOT.relogio = WBOT.relogio + delta / 1000 end
	WBOT_Arrastar_Tick()
	local lento = WBOT.relogio >= (WBOT.proxLento or 0)   -- v2.228: o que rodava 1 vez por segundo continua assim
	if lento then WBOT.proxLento = WBOT.relogio + WBOT_TICK_LENTO - 0.05 end
	if lento then
		pcall(WBOT_CfgCarregar)
		if WBOT.cfgTrocou and WBOT_SaveJanela then
			WBOT_Log("LOAD config of " .. tostring(WBOT_CFG.dono))
			pcall(WBOT_SaveJanela)
		end
		WBOT_AutoSalvar()
	end
	if not self.WBotEventosEnc then         -- v1.42: eventos do encantamento
		self.WBotEventosEnc = true
		self:RegisterScriptEventNotify("CEV_ITEM_UPTATE_WEAPON_BEGIN")
		self:RegisterScriptEventNotify("CEV_ITEM_UPTATE_WEAPON_END")
	end
	pcall(WBOT_ActTick)   -- v1.130: botoes na aba Act (janela C)
	pcall(WBOT_AstarTeste, WBOT.relogio)   -- v2.212: -wir x y
	pcall(WBOT_AstarTick)   -- v2.212: busca do A* em fatias
	pcall(WBOT_OrdemTick, WBOT.relogio)   -- v2.234: ordens do menu do time (Come, Hold, Reset)
	pcall(WBOT_TmTick, WBOT.relogio)   -- v2.211: menu ao lado de cada membro do time
	pcall(WBOT_MapaTick)  -- v1.134: mapa da cave
	pcall(WBOT_GjJanela)   -- v2.261: botoes presos a janela da guilda (G)
	if lento and WBOT.gJ then
		local okG, rG = pcall(WBOT_GjTick, WBOT.relogio)
		if not okG then WBOT.gJ = nil; pcall(WBOT_Log, "GUILD button error: " .. tostring(rG)) end
	end
	pcall(WBOT_FollowGravar, WBOT.relogio)
	if lento then
		pcall(WBOT_EncTick)
		pcall(WBOT_MapaInstalar)   -- v1.135: tecla M na cave
		pcall(WBOT_DialogoInstalar)   -- v1.171: teleporte clicado vai para o arquivo do Follow
		pcall(WBOT_SyncTick, WBOT.relogio)   -- v1.97: Sync characters (estado para o time)
		pcall(WBOT_TimeTick, WBOT.relogio)   -- v1.157: papel no time e vocacao (WBOT.time)
		pcall(WBOT_ResetTick, WBOT.relogio)   -- v2.49
		pcall(WBOT_BestTick, WBOT.relogio)   -- v2.54 Bestiary
		pcall(WBOT_CartaoTick, WBOT.relogio)   -- v2.258: cartao do personagem para a tela da fila
		pcall(WBOT_GearPedTick, WBOT.relogio)   -- v2.285
		pcall(WBOT_VestirTick, WBOT.relogio)   -- v2.277
		pcall(WBOT_GuardTick, WBOT.relogio)
		pcall(WBOT_EntregaTick, WBOT.relogio)   -- v2.278
		pcall(WBOT_GearTick, WBOT.relogio)   -- v2.269: equipamento do personagem para a aba Gear
		pcall(WBOT_GearTelaTick, WBOT.relogio)
		pcall(WBOT_GRankTick, WBOT.relogio)   -- v3.27: ranking de atividade das guilds
		pcall(WBOT_SaveTick, WBOT.relogio)   -- v2.103 aba Save (saves de outros clients aparecem na hora)
		pcall(WBOT_EntraTick, WBOT.relogio)   -- v2.77
		pcall(WBOT_ReconTick, WBOT.relogio)   -- v2.225: estado para a volta depois da queda e lider que caiu
		local okTm, eTm = pcall(WBOT_TMemTick, WBOT.relogio)   -- v2.283: memoria de time
		if not okTm and WBOT.tmemErro == nil then WBOT.tmemErro = true; pcall(WBOT_TMemLog, "error: " .. tostring(eTm)) end
		local okRt, eRt = pcall(WBOT_RotTick, WBOT.relogio)   -- v3.5: lista "On start" do time do painel
		if not okRt and WBOT.rotErro ~= eRt then WBOT.rotErro = eRt; pcall(WBOT_RotLog, "error: " .. tostring(eRt)) end
		pcall(WBOT_HellOnUpdate, WBOT.relogio)   -- v2.205: aba Hell Print (app liga sozinha; Coletar com o bot parado)
		-- v2.55: oficial: avisa o WBOT.bat (contador P do patch) que o Lua esta carregado; ele tira o desvio nativo do
		-- chat (o client 6403 derrubava a conexao a cada mensagem com o chat desviado)
		if WBOT_FORM_OBJ ~= nil and WBOT.relogio >= (WBOT.proxSinal or 0) then
			WBOT.proxSinal = WBOT.relogio + 5
			pcall(uiSendTestEvent, "WBOTP")
		end
		pcall(WBOT_BolsaTimeTick, WBOT.relogio)   -- v2.138: bolsa cheia de quem me segue = o time vai junto
		pcall(WBOT_CaveModeOnUpdate, WBOT.relogio)   -- v2.156   -- v1.162: meu alvo de luta (arquivo), para quem me segue
		if WBOT.mailTeste then pcall(WBOT_BolsaTesteTick, WBOT.relogio) end   -- v2.111: -wbotmail (bot ligado ou parado)
		if WBOT.mailDireto then pcall(WBOT_MailDiretoTick, WBOT.relogio) end   -- v2.112: caixa de correio do WBOT
		if WBOT.mailJob then   -- v2.113: caixa do WBOT indo ao Post Officer (bot ligado ou parado)
			local ok, r = pcall(WBOT_MailJobTick, WBOT.relogio)
			if not ok then WBOT.mailJob = nil; if WBOT_Log then pcall(WBOT_Log, "BAG mail box error: " .. tostring(r)) end end
		end
		local ocup = (WBOT.bolsa ~= nil) and 1 or 0   -- v2.126: textos Cancel dos botoes da bolsa
		if WBOT.mailJob then ocup = ocup + 2 end
		if ocup ~= WBOT.bolsaBotEst then WBOT.bolsaBotEst = ocup; pcall(WBOT_BolsaBotoes) end
	end
	if WBOT.ligado then
		if lento then WBOT_FilaTick() end
		WBOT_Tick()
		if lento then pcall(WBOT_Vigia, WBOT.relogio) end   -- v2.0: vigia de loop (03_alvo)
	else
		if lento then pcall(WBOT_OrdemParado, WBOT.relogio) end   -- v2.234/235: ordens com o bot parado
		pcall(WBOT_Reunir, WBOT.relogio)   -- v1.148: "Gather team here" tambem com o bot parado
		pcall(WBOT_LootParado, WBOT.relogio)   -- v2.71: "No Auto Loot" tambem com o bot parado
		if lento then pcall(WBOT_PecaGuarda, WBOT.relogio) end   -- v2.266: Stop no meio do Destravar
		if lento then pcall(WBOT_BolsaParadoTick, WBOT.relogio) end   -- v2.117: Go sell / Go warehouse com o bot parado
		-- v2.72: itens que ja estao na bolsa/equipados tambem com o bot parado (a grade apaga com o bot parado)
		if WBOT.relogio >= (WBOT.conhecidosProx or 0) then
			WBOT.conhecidosProx = WBOT.relogio + WBOT_CONHECIDOS_INTERVALO
			pcall(WBOT_ConhecidosScan)
		end
	end
end
