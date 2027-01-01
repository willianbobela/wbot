-- WBOT modulo 41_follow: Follow (seguir um membro do time) e Sync Mount.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- v1.169: as linhas "FOLLOW ..." vao sempre (log ligado ou nao) para <pasta>/wbot_follow_<personagem>.txt (ate 200 KB)
WBOT_FOLLOW_LOG_MAX = 200000
function WBOT_FollowLog(txt)
	if io == nil or io.open == nil or WBOT_CFG_DIR == nil then return end
	local nome = uiGetMyInfo and uiGetMyInfo("Role")
	if nome == nil or nome == "" then return end
	local limpo = WBOT_NomeArq(tostring(nome))
	local arq = WBOT_CFG_DIR .. "wbot_follow_" .. limpo .. ".txt"
	local modo = ((WBOT.followLogTam or 0) > WBOT_FOLLOW_LOG_MAX) and "w" or "a"
	if modo == "w" and os and os.rename and os.remove then   -- v2.256: guarda os 6 anteriores (a noite inteira)
		local function n(i) return WBOT_CFG_DIR .. "wbot_follow_" .. limpo .. "_old" .. i .. ".txt" end
		pcall(os.remove, n(6))
		for i = 5, 1, -1 do pcall(os.rename, n(i), n(i + 1)) end
		pcall(os.rename, arq, n(1))
	end
	local ok, f = pcall(io.open, arq, modo)
	if not ok or f == nil then return end
	if modo == "w" then WBOT.followLogTam = 0 end
	if WBOT.followLogTam == nil then WBOT.followLogTam = f:seek("end") or 0 end
	local h = (os and os.date) and os.date("%H:%M:%S") or ""
	local linha = string.format("%s %9.2f %s\n", h, WBOT.relogio or 0, (string.gsub(tostring(txt), "[\r\n]+", " | ")))
	f:write(linha)
	f:close()
	WBOT.followLogTam = WBOT.followLogTam + string.len(linha)
end

-- v1.162: FOLLOW (painel Team, pedido do usuario). O escolhido (First..Fourth = uiTeamGetMemberInfo(1..4)) fora de
-- batalha: o bot anda atras dele (posicao = uiWorldMap_GetSelfTeamOtherPlayerInfo, a mesma do M: Name, ContinentId,
-- PosX, PosY). Em batalha: ataca o alvo dele, depois de "Wait to attack (s)" se a caixa estiver marcada.
-- O jogo nao da o alvo de outro jogador: cada WBOT ligado grava <pasta>/wbot_luta_<nome>.txt = "seq id" (id do alvo
-- vivo da luta, 0 = fora de batalha). Seguido sem WBOT (ou em outro PC): batalha = HP dele caindo nos ultimos
-- WBOT_FOLLOW_LUTA s e o alvo e o mais perto (TAB). Apanhando, o bot luta na hora com quem bate.
-- Vale com Start normal (no modo Quest e no cave run nao).
WBOT_FOLLOW_PERTO = 4       -- fica a ate 4 do seguido
WBOT_FOLLOW_ANDAR = 1       -- s entre pedidos de caminho
WBOT_FOLLOW_MOVEU = 3       -- o seguido andou mais que isso do destino pedido = caminho novo
WBOT_FOLLOW_LUTA = 6        -- s depois do HP do seguido cair = ainda em batalha (sem arquivo)
WBOT_FOLLOW_LONGE = 12      -- em batalha, mais longe que isso do seguido = chega perto antes de atacar
WBOT_FOLLOW_VELHO = 3       -- arquivo sem mudar ha mais que isso = WBOT do seguido parado
WBOT_FOLLOW_GRAVA = 0.3
WBOT_FOLLOW_VISTOS = WBOT_FOLLOW_VISTOS or {}

function WBOT_FollowLigado()
	return WBOT_GetCfg("WBotFollow") == "1"
end

function WBOT_FollowAlvoN()
	local n = tonumber(WBOT_GetCfg("WBotFollowAlvo") or "")
	if n and n >= 1 and n <= 4 then return n end
	return nil
end

function WBOT_FollowEspera()
	if WBOT_GetCfg("WBotFollowWaitOn") ~= "1" then return 0 end
	local eb = WBOT_Filho("ebFollowWait")
	local v = eb and tonumber(eb:getText())
	if v == nil then v = tonumber(WBOT_GetCfg("WBotFollowWait") or "") end
	return v or 0
end

function WBOT_FollowArq(nome)
	local limpo = WBOT_NomeArq(nome)
	return WBOT_CFG_DIR .. "wbot_luta_" .. limpo .. ".txt"
end

WBOT_FOLLOW_COLADO = 100       -- distancia do jogo (20 = 1 unidade): o tank encostou no mob
function WBOT_FollowGravar(agora)
	if agora < (WBOT.followGravaProx or 0) then return end
	WBOT.followGravaProx = agora + WBOT_FOLLOW_GRAVA
	local me = WBOT_CfgNome()
	if me == nil or io == nil or io.open == nil then return end
	local luta = 0
	local tid, _, _, _, _, _, _, _, thp, tmax = WBOT_AlvoInfo()
	local vivo = tid and tid ~= 0 and thp and thp > 0 and not WBOT_IdAmigo(tid)   -- v1.188
	-- v2.157: mob com a vida cheia selecionado (TAB) nao e "alvo de luta" (o time ia defender num mob parado)
	local cheio = thp and tonumber(tmax) and tonumber(tmax) > 0 and thp >= tonumber(tmax)
	if vivo then
		if WBOT.followTId == tid and WBOT.followTHp and thp < WBOT.followTHp then WBOT.followTCaiu = agora end
		if WBOT.followTId ~= tid then WBOT.followTCaiu = nil end
		WBOT.followTId, WBOT.followTHp = tid, thp
		if WBOT.ligado and WBOT_EmBatalha(agora) and not cheio then luta = tid end
		-- v2.228: alvo que o meu bot decidiu atacar, ja corpo a corpo = avisa antes do 1o dano (o time chega junto)
		if WBOT.ligado and WBOT.alvoLuta == tid and WBOT_EmBatalha(agora) and (WBOT_AlvoDist() or 999) <= WBOT_FOLLOW_COLADO then luta = tid end
		if agora - (WBOT.followTCaiu or -999) < WBOT_FOLLOW_LUTA then luta = tid end
	else
		-- v2.157: o alvo que eu estava ferindo morreu (ou saiu da selecao) = fim da luta: pancadas de antes nao contam
		-- mais como "apanhando" (vale jogando na mao: o tick do bot nao roda e o WBOT.ultMorte nao e marcado)
		if WBOT.followTCaiu then WBOT.gravaMorteT = agora end
		WBOT.followTId, WBOT.followTHp, WBOT.followTCaiu = nil, nil, nil
	end
	local cc, x, y = WBOT_Posicao()
	pcall(WBOT_DiaTick, agora, me)    -- v2.267: contador do dia
	pcall(WBOT_GqGravar, agora, me)   -- v2.223: quest de guilda (pegar/entregar junto)
	pcall(WBOT_KillGravar, agora, me, cc)   -- v2.218: contadores da quest de guilda na Snake Cave
	pcall(WBOT_RotaAprender, agora, cc)   -- v1.174: cliquei num NPC e troquei de mapa = rota aprendida
	if not (WBOT.ligado and WBOT.modoQuest) then pcall(WBOT_QTemGravar, agora, me, true) end   -- v2.94: quests para quem me segue
	pcall(WBOT_SitAnunciar, agora, me)   -- v2.96: o ajudante grava se estou sentado
	local sit = 9
	local okSit, eu = pcall(WBOT_SentadoEu, agora)
	if okSit and eu == true then sit = 1 elseif okSit and eu == false then sit = 0 end
	-- v2.107: encantando o tick para antes de olhar o HP: o campo 12 (apanhando) vem daqui
	local hpE, hpEM = uiGetMyInfo("Hp")
	if hpE and WBOT.gravaHp and hpE < WBOT.gravaHp and not WBOT_HpDePeca(agora, hpEM, WBOT.gravaHpMax) then
		WBOT.gravaApanhouAte = agora + WBOT_FOLLOW_PANCADA   -- v2.157
		WBOT.gravaHitT = agora
	end
	WBOT.gravaHp, WBOT.gravaHpMax = hpE, hpEM
	-- v2.157: so pancada fresca depois da ultima morte (a janela de 4 s seguia depois do mob morrer)
	local fimLuta = math.max(WBOT.ultMorte or -1, WBOT.gravaMorteT or -1)
	local apanhando = WBOT_FollowApanhando(agora) or (agora < (WBOT.gravaApanhouAte or 0) and (WBOT.gravaHitT or -1) > fimLuta)
	WBOT.followSeq = (WBOT.followSeq or 0) + 1
	local ok, f = pcall(io.open, WBOT_FollowArq(me), "w")
	if ok and f then
		local mt = WBOT.meuTele   -- v1.171: teleporte que acabei de clicar
		local tq, td, tp = 0, 0, 0
		if mt and agora - mt[3] < 30 then tq, td, tp = WBOT.meuTeleSeq or 0, mt[1], mt[2] end
		local rq = WBOT.qRota   -- v1.181: campos 10-11 = cena e ponto da rota da cave (time junto na cave)
		local rc, ri = 0, 0
		-- v1.182: basta estar na cave da rota (o rotaCaveAte de 1 s expirava nas lutas e o arquivo saia "0 0")
		if rq and rq.cena and rq.i and rq.cena == cc and WBOT.ligado then rc, ri = rq.cena, rq.i end
		-- v2.32: campo 12 = apanhando agora (HP caindo; o time na cave para e ajuda mesmo sem saber o alvo)
		-- v2.96: campo 13 = sentado (1 sim, 0 nao, 9 = nao sei: WBOT.bat fechado)
		-- v2.107: campo 14 = encantando (a guarda do time vem para perto)
		-- v2.135: campos 15-16 = ida da bolsa (seq, fase 1 vender / 2 armazem / 3 correio) para quem me segue
		local ba = WBOT.bolsaAnuncio or {0, 0}
		-- v2.156: campo 17 = cave mode valendo (o lider liga para o time)
		-- v2.158: campo 18 = raio (unidades) do ataque de area do meu alvo de luta (WBOT_BOSS_AREA; 0 = sem/desconhecido)
		local areaL = 0
		if luta ~= 0 then
			local _, nmL = WBOT_AlvoInfo()
			local a = nmL and WBOT_BOSS_AREA and WBOT_BOSS_AREA[tostring(nmL)]
			if a then areaL = math.ceil(a) end
		end
		local ordLig, ordSeg, ordIda = WBOT_OrdemCampos()
		local okSf, sfM, sfS = pcall(WBOT_SfCampos, agora)   -- v2.288: campos 27-28 = time sem fada (68_semfada)
		if not okSf then
			if WBOT_Log and WBOT.sfErro ~= sfM then WBOT.sfErro = sfM; pcall(WBOT_Log, "NOFAY error: " .. tostring(sfM)) end
			sfM, sfS = 0, 0
		end
		f:write(string.format("%d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d\n", WBOT.followSeq, luta, cc or 0, math.floor(x or 0), math.floor(y or 0),
			tq, td, tp, WBOT_Montado() and 1 or 0, rc, ri, apanhando and 1 or 0, sit,
			(WBOT_EncantandoEu and WBOT_EncantandoEu()) and 1 or 0, ba[1], ba[2],
			WBOT_CaveModeGravar and WBOT_CaveModeGravar(agora) or 0, areaL,
			(WBOT.corre and WBOT.ligado) and 1 or 0,
			WBOT_OrdemEstado(), ordLig, ordSeg, ordIda, WBOT_SinalMeu(agora), WBOT_CaveModeFay(agora), WBOT_ParedeGravar(agora), sfM, sfS, WBOT_CaveEntrando(agora)))   -- v3.13: campo 29 = cave em que estou pedindo para entrar   -- v2.255: campo 25 = Revive da Fay   -- v2.242: campo 24   -- v2.235: 21 bot ligado, 22 quem sigo, 23 ida da bolsa   -- v2.234: campo 20 = ordem do menu do time (1 Hold, 2 vindo)   -- v2.228: campo 19 = morto / voltando   -- v1.172: campo 9 = montado
		f:close()
	end
end

-- alvo de luta do seguido: id (0 = fora de batalha) ou nil (sem arquivo / WBOT dele parado)
function WBOT_FollowLerLuta(agora, nome)
	if io == nil or io.open == nil or nome == nil then return nil end
	local ls = WBOT_LerLinhas(WBOT_FollowArq(nome), 1)   -- v2.85
	if ls == nil then return nil end
	local l = ls[1]
	local _, _, seq, id = string.find(l or "", "^(%d+) (%d+)")
	if seq == nil then return nil end
	local v = WBOT_FOLLOW_VISTOS[nome]
	if v == nil or v.seq ~= seq then
		v = {seq = seq, quando = agora, alvo = tonumber(id)}
		WBOT_FOLLOW_VISTOS[nome] = v
		WBOT_ParedeLer(agora, l)   -- v2.279: alvo que ele nao alcanca (parede)
	end
	if agora - v.quando > WBOT_FOLLOW_VELHO then return nil end
	local _, _, pc, px, py = string.find(l or "", "^%d+ %d+ (%-?%d+) (%-?%d+) (%-?%d+)")   -- v1.163
	local pos
	if pc and tonumber(pc) ~= 0 then pos = {tonumber(pc), tonumber(px), tonumber(py)} end
	local _, _, tq, td, tp = string.find(l or "", "^%d+ %d+ %-?%d+ %-?%d+ %-?%d+ (%d+) (%d+) (%d+)")   -- v1.171
	local tele
	if tq and tonumber(tq) > 0 then tele = {tonumber(tq), tonumber(td), tonumber(tp)} end
	local _, _, mo = string.find(l or "", "^%d+ %d+ %-?%d+ %-?%d+ %-?%d+ %d+ %d+ %d+ (%d+)")   -- v1.172
	local montado
	if mo then montado = (mo == "1") end
	local _, _, rc, ri = string.find(l or "", "^%d+ %d+ %-?%d+ %-?%d+ %-?%d+ %d+ %d+ %d+ %d+ (%d+) (%d+)")   -- v1.181
	local rota
	if rc and tonumber(rc) > 0 then rota = {tonumber(rc), tonumber(ri)} end
	local _, _, ap = string.find(l or "", "^%d+ %d+ %-?%d+ %-?%d+ %-?%d+ %d+ %d+ %d+ %d+ %d+ %d+ (%d+)")   -- v2.32
	local _, _, st = string.find(l or "", "^%d+ %d+ %-?%d+ %-?%d+ %-?%d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ (%d+)")   -- v2.96
	local sentado
	if st == "1" then sentado = true elseif st == "0" then sentado = false end
	local _, _, en = string.find(l or "", "^%d+ %d+ %-?%d+ %-?%d+ %-?%d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ (%d+)")   -- v2.107
	local _, _, bq, bf = string.find(l or "", "^%d+ %d+ %-?%d+ %-?%d+ %-?%d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ (%d+) (%d+)")   -- v2.135
	local bolsa
	if bq then bolsa = {tonumber(bq), tonumber(bf)} end
	local _, _, cmv = string.find(l or "", "^%d+ %d+ %-?%d+ %-?%d+ %-?%d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ (%d+)")   -- v2.156
	local cavemode
	if cmv then cavemode = (cmv == "1") end
	local _, _, arv = string.find(l or "", "^%d+ %d+ %-?%d+ %-?%d+ %-?%d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ (%d+)")   -- v2.158
	local _, _, cor = string.find(l or "", "^%d+ %d+ %-?%d+ %-?%d+ %-?%d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ %d+ (%d+)")   -- v2.228
	return tonumber(id) or 0, pos, tele, montado, rota, ap == "1", sentado, en == "1", bolsa, cavemode, tonumber(arv) or 0, cor == "1"
end

-- v1.163: estou numa cave/instancia (ali a posicao do time no mapa nao vale)
function WBOT_FollowNaCave(cc)
	if cc == nil then return false end
	return (WBOT_MAPAS and WBOT_MAPAS[cc] ~= nil) or (WBOT_CAVE_ROTA and WBOT_CAVE_ROTA[cc] ~= nil)
		or (WBOT_CAVES_SAIDA and WBOT_CAVES_SAIDA[cc] ~= nil) or (WBOT_CAVES and WBOT_CAVES[cc] ~= nil) or false
end
WBOT_FOLLOW_OUTRO_MAPA = 8   -- s entre pedidos de caminho para outro mapa

function WBOT_FollowMembro(n)
	if uiTeamGetMemberInfo == nil then return nil end
	local ok, _, oid, _, buffs, online, _, nome, _, _, hp, maxhp = pcall(uiTeamGetMemberInfo, n)
	if not ok or nome == nil or tostring(nome) == "" then return nil end
	local m = {nome = tostring(nome), id = oid, hp = tonumber(hp), maxhp = tonumber(maxhp),
		online = (online == true or (type(online) == "number" and online ~= 0))}
	if type(buffs) == "table" then   -- v1.172: montado = efeito de montaria (2001, ou o mesmo icone) nos buffs dele
		m.montado = false
		local icone
		if uiSkill_GetEffectClassInfo then
			local _, ic = uiSkill_GetEffectClassInfo(WBOT_EFEITO_MONTARIA)
			icone = ic
		end
		for _, e in pairs(buffs) do
			e = tonumber(e)
			if e == WBOT_EFEITO_MONTARIA then m.montado = true end
			if e and icone and uiSkill_GetEffectClassInfo then
				local _, ic = uiSkill_GetEffectClassInfo(e)
				if ic == icone then m.montado = true end
			end
		end
	end
	if uiWorldMap_GetSelfTeamOtherPlayerInfo then
		local ok2, lt = pcall(uiWorldMap_GetSelfTeamOtherPlayerInfo)
		if ok2 and type(lt) == "table" then
			for _, t in ipairs(lt) do
				if t.Name ~= nil and tostring(t.Name) == m.nome and t.PosX and t.PosY then
					m.c, m.x, m.y = t.ContinentId, t.PosX, t.PosY
				end
			end
		end
	end
	return m
end

function WBOT_FollowSt(texto)
	-- v2.220: indo a cave o status e o do cave run (os dois alternavam a cada tick e enchiam o log)
	if not (WBOT.qViagemDentro and (WBOT.caveRun or WBOT.huntIr)) and (WBOT.ordemViaja or 0) <= WBOT_Agora() then WBOT_Estado(texto) end
	local lb = WBOT_Filho("lbFollowSt")
	if lb then lb:SetText(texto) end
end

-- anda ate o seguido (pedido de novo a cada WBOT_FOLLOW_ANDAR s, ou quando ele se afastou do destino)
function WBOT_FollowAndar(agora, m, F)
	local d = F.dest
	local mudou = d == nil or d[1] ~= m.c or math.abs(d[2] - m.x) + math.abs(d[3] - m.y) > WBOT_FOLLOW_MOVEU
	local c0 = WBOT_Posicao()
	if c0 and m.c ~= c0 then   -- v1.163: outro mapa: pede menos (o auto path entre mapas e longo)
		mudou = d == nil or d[1] ~= m.c
		if not mudou and agora < (F.prox or 0) then return end
		F.prox = agora + WBOT_FOLLOW_OUTRO_MAPA
		F.dest = {m.c, m.x, m.y}
		pcall(WBOT_Andar, "follow", m.c, m.x, m.y)
		return
	end
	-- v2.206: dentro de cave: reta ate ele; longe (ou travado de verdade) = pela trilha dele (por onde ELE andou);
	-- sem trilha perto = rota desenhada (com limite de tempo). O auto path do jogo nao serve na cave.
	if WBOT_FollowEhCave(c0) or (WBOT_CAVE_ROTA and WBOT_CAVE_ROTA[c0] ~= nil) then
		local _, mx, my = WBOT_Posicao()
		if mx == nil then return end
		local dist = math.sqrt((mx - m.x) * (mx - m.x) + (my - m.y) * (my - m.y))
		if WBOT_FollowCaveAstar(agora, m, F, c0, mx, my, dist) then return end   -- v2.212
		local travado = WBOT_FollowCaveTravado(agora, F, mx, my, dist)
		if WBOT_FollowCaveTrilha(agora, m, F, c0, mx, my, dist, travado) then return end
		if WBOT_FollowCaveRota(agora, m, F, c0, travado) then return end
		F.ap, F.preso, F.apAgora = nil, nil, false
		if WBOT_Perseguir(agora, "follow", m.c, m.x, m.y, true) then
			F.dest = {m.c, m.x, m.y}
			if F.cvPed == nil then F.cvPed = agora end
		end
		return
	end
	if c0 == WBOT_GQ_CENA and m.x then   -- v2.230: Guild Demesne: parede entre nos dois = contorna
		local _, gx, gy = WBOT_Posicao()
		if gx and WBOT_FollowCaveAstar(agora, m, F, c0, gx, gy, math.sqrt((gx - m.x) * (gx - m.x) + (gy - m.y) * (gy - m.y))) then return end
	end
	-- v1.167: o uiWorldMap_AutoWalk anda em linha reta e para em obstaculo. Travado = EU sem sair do lugar por
	-- WBOT_FOLLOW_PRESO s com ELE parado (ele andando nao conta: o destino muda e a reta e refeita). Ai usa o auto
	-- path (uiTaskActiveLocate, o caminho pelos nos do mapa) ate chegar ou ele andar mais de WBOT_FOLLOW_AP_MOVEU.
	local _, mx, my = WBOT_Posicao()
	local P = F.preso
	if P == nil or math.abs(mx - P.mx) + math.abs(my - P.my) > WBOT_FOLLOW_PRESO_ANDOU
		or math.abs(m.x - P.hx) + math.abs(m.y - P.hy) > WBOT_FOLLOW_PRESO_ELE then
		F.preso = {t = agora, mx = mx, my = my, hx = m.x, hy = m.y}
	elseif not F.ap and agora - P.t >= WBOT_FOLLOW_PRESO then
		F.ap = {c = m.c, x = m.x, y = m.y, t = agora}
		F.prox = 0
		if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW stuck at %d,%d: auto path to %d,%d", mx, my, m.x, m.y)) end
	end
	if F.ap and (F.ap.c ~= m.c or math.abs(m.x - F.ap.x) + math.abs(m.y - F.ap.y) > WBOT_FOLLOW_AP_MOVEU
		or agora - F.ap.t > WBOT_FOLLOW_AP_MAX) then
		F.ap, F.preso = nil, nil
	end
	if F.ap then
		if agora >= (F.prox or 0) then
			F.prox = agora + WBOT_FOLLOW_AP_PEDIR
			F.dest = {m.c, m.x, m.y}
			pcall(WBOT_Andar, "follow:ap", m.c, math.floor(m.x), math.floor(m.y), m.nome)   -- auto path (ou reto)
		end
		F.apAgora = true
		return
	end
	F.apAgora = false
	-- v2.2: sem repedir a cada 1 s (cada pedido replaneja a rota e, longe, o personagem nao saia do lugar)
	-- v2.130: na cave com rota desenhada o andar e reto (sem replanejar): pede de novo bem mais rapido
	local naCave = WBOT_CAVE_ROTA and c0 and WBOT_CAVE_ROTA[c0] ~= nil
	if WBOT_Perseguir(agora, "follow", m.c, m.x, m.y, naCave) then F.dest = {m.c, m.x, m.y} end
end
-- ===== v2.33: seguir dentro da cave pela rota desenhada (WBOT_CAVE_ROTA). Antes (v1.179) so entrava na rota depois de
-- 3 s travado com ELE parado; ele andando zerava a conta e, andando mais de 10, a rota era largada: o seguidor voltava
-- para a reta (de encontro a pedra), travava, ia pela rota, largava de novo (o vai-e-volta). E o proximo ponto era
-- recalculado a cada tick a partir do ponto mais perto de mim. Agora: longe dele (> WBOT_FOLLOW_CAVE_RETA) ou travado
-- na reta = modo rota (F.cr), que so acaba ao chegar no ponto da rota mais perto dele (ou a WBOT_FOLLOW_CAVE_FIM dele).
-- O alvo (F.cr.k) so muda quando chego nele; o proximo sai do alvo atual (nao do ponto mais perto de mim).
WBOT_FOLLOW_CAVE_RETA = 15      -- mais longe que isso dele na cave = vai pela rota
WBOT_FOLLOW_CAVE_FIM = 8        -- cheguei a isso dele = volta a reta
WBOT_FOLLOW_CAVE_CHEGOU = 3     -- distancia do ponto da rota para dar o ponto por alcancado
WBOT_FOLLOW_CAVE_ENTRA = 6      -- mais longe que isso da rota = vai primeiro ao ponto da rota mais perto
WBOT_FOLLOW_CAVE_PARADO = 3     -- s sem andar indo a um ponto = pede de novo; na 2a vez pula o ponto
WBOT_FOLLOW_CAVE_ATALHO = 9     -- pontos da rota a ate isso um do outro se ligam (a rota passa de novo)
WBOT_FOLLOW_CAVE_PRESO = 1.5    -- v2.130: s sem andar indo ate ele = reta bloqueada, vai pela rota
WBOT_FOLLOW_CAVE_ANDOU = 1      -- andei mais que isso = nao travado
WBOT_FOLLOW_CAVE_TEIMA = 8      -- travou de novo ate isso depois de largar a rota = rota ate o ponto dele
WBOT_FOLLOW_CAVE_PROGRESSO = 3  -- v2.206: na rota, chegar isso mais perto dele conta como progresso
WBOT_FOLLOW_CAVE_SEM = 20       -- v2.206: s sem progresso na rota = larga a rota
WBOT_FOLLOW_CAVE_BLOQ = 15      -- v2.206: s sem voltar a rota depois de largar
WBOT_FOLLOW_TRILHA_PASSO = 4    -- v2.206: um ponto da trilha do seguido a cada isso que ele anda
WBOT_FOLLOW_TRILHA_MAX = 400    -- pontos guardados
WBOT_FOLLOW_TRILHA_ENTRA = 12   -- ponto da trilha a ate isso de mim = sigo a trilha dali
WBOT_FOLLOW_TRILHA_CHEGOU = 2.5 -- cheguei no ponto da trilha = vou ao proximo
WBOT_FOLLOW_TRILHA_PARADO = 2.5 -- s sem andar indo a um ponto da trilha = pede de novo; na 2a vez pula o ponto
WBOT_FOLLOW_TRILHA_SEM = 25     -- s sem chegar mais perto dele pela trilha = larga a trilha

-- v2.206: guarda por onde o seguido andou (posicao do arquivo dele): esse chao da para andar, a reta entre dois pontos
-- seguidos tambem. Pulo (teleporte) ou outro mapa = trilha nova.
function WBOT_FollowTrilhaAdd(agora, F, m)
	if m.c == nil or m.x == nil then return end
	local T = F.trilha
	if T == nil or T.c ~= m.c then
		if T and table.getn(T.p) > 0 then F.trilhaAnt = T end   -- a trilha da cave de onde ele saiu (ir ao NPC de saida)
		T = {c = m.c, p = {}, cortados = 0}
		F.trilha = T
		F.ct = nil
	end
	local n = table.getn(T.p)
	local u = T.p[n]
	if u then
		local d = math.sqrt((u[1] - m.x) * (u[1] - m.x) + (u[2] - m.y) * (u[2] - m.y))
		if d > WBOT_FOLLOW_PULO then
			T.cortados = T.cortados + n
			T.p = {}
			F.ct = nil
		elseif d < WBOT_FOLLOW_TRILHA_PASSO then
			return
		end
	end
	table.insert(T.p, {m.x, m.y})
	if table.getn(T.p) > WBOT_FOLLOW_TRILHA_MAX then
		table.remove(T.p, 1)
		T.cortados = T.cortados + 1
	end
end

-- v2.206: travado de verdade na cave = pedi para andar ate ele e, desde o 1o pedido, nao sai do lugar por
-- WBOT_FOLLOW_CAVE_PRESO s. Sem pedido (curando, lutando, parado ao lado dele) nao conta; uma pausa nas chamadas
-- (o Follow nao rodou) recomeca a conta.
-- v2.212: cave com mapa de bloqueio (WBOT_ASTAR_GRADE): com pedra entre nos dois, caminho pelo A*; reta livre ou
-- colado nele = o andar reto de sempre. O A* desistiu (porta fechada, preso) = trilha / rota desenhada, como antes.
function WBOT_FollowCaveAstar(agora, m, F, c0, mx, my, dist)
	if c0 ~= m.c or m.x == nil or dist <= 3 or not WBOT_AstarLigado() then return false end
	local G = WBOT_AstarGrade(c0)
	if G == nil or (dist <= 40 and WBOT_AstarReta(G, mx, my, m.x, m.y, 1.5)) then return false end   -- v2.224: era 3 (raspando na quina ficava preso)
	if WBOT_AstarIr(agora, "follow:astar", c0, m.x, m.y) ~= "andando" then return false end
	F.ct, F.cr, F.ap, F.preso, F.cvPed = nil, nil, nil, nil, nil
	F.dest = {m.c, m.x, m.y}
	F.apAgora = true
	WBOT_FollowSt(string.format("Following %s (%d) - A*", tostring(m.nome), math.floor(dist)))
	return true
end

function WBOT_FollowCaveTravado(agora, F, mx, my, dist)
	local M = F.cvMov
	if M == nil or agora - (F.cvUlt or -999) > 0.8 or math.abs(mx - M.x) + math.abs(my - M.y) > WBOT_FOLLOW_CAVE_ANDOU then
		F.cvMov = {t = agora, x = mx, y = my}
		F.cvPed = nil
	end
	F.cvUlt = agora
	if dist <= WBOT_FOLLOW_CAVE_FIM then F.cvPed = nil return false end
	return F.cvPed ~= nil and agora - F.cvPed >= WBOT_FOLLOW_CAVE_PRESO
end

-- v2.206 (usuario: "refaca as rotas de forma que nao se percam no follow"): longe dele (> WBOT_FOLLOW_CAVE_RETA) ou
-- travado = anda pela trilha dele, ponto a ponto (passos curtos de WBOT_FOLLOW_TRILHA_PASSO, sempre chao por onde ele
-- passou). Pula para frente quando estou perto de um ponto mais adiante. Larga a trilha perto dele (reta).
function WBOT_FollowCaveTrilha(agora, m, F, c0, mx, my, dist, travado)
	local T = F.trilha
	if T == nil or T.c ~= c0 or c0 ~= m.c then F.ct = nil return false end
	local n = table.getn(T.p)
	if n == 0 then F.ct = nil return false end
	local function d2(q) return math.sqrt((q[1] - mx) * (q[1] - mx) + (q[2] - my) * (q[2] - my)) end
	local Tr = F.ct
	if Tr and Tr.T ~= T then Tr, F.ct = nil, nil end
	if Tr == nil then
		if not (travado or dist > WBOT_FOLLOW_CAVE_RETA) or agora < (F.ctBloq or 0) then return false end
		-- o ponto da trilha mais ADIANTE entre os perto de mim
		local i
		for k = n, 1, -1 do
			if d2(T.p[k]) <= WBOT_FOLLOW_TRILHA_ENTRA then i = k break end
		end
		if i == nil then return false end
		Tr = {T = T, k = i + T.cortados, parado = agora, mx = mx, my = my, falhas = 0, melhor = dist, melhorT = agora}
		F.ct = Tr
		F.cr, F.ap, F.preso = nil, nil, nil
		if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW cave trail: following %s's trail from point %d of %d (%s, dist %d)",
			m.nome, i, n, travado and "stuck" or "far", dist)) end
	end
	if dist <= WBOT_FOLLOW_CAVE_FIM then F.ct = nil return false end
	local idx = Tr.k - T.cortados
	if idx < 1 then idx = 1 end
	if idx > n then idx = n end
	-- adiante: o ponto mais adiante a ate WBOT_FOLLOW_TRILHA_CHEGOU de mim
	for k = n, idx, -1 do
		if d2(T.p[k]) <= WBOT_FOLLOW_TRILHA_CHEGOU then idx = k + 1 break end
	end
	if idx > n then              -- cheguei no fim da trilha (onde ele esta): reta
		F.ct = nil
		return false
	end
	if idx + T.cortados ~= Tr.k then Tr.k, Tr.falhas, Tr.parado = idx + T.cortados, 0, agora end
	if dist < Tr.melhor - WBOT_FOLLOW_CAVE_PROGRESSO then Tr.melhor, Tr.melhorT = dist, agora end
	if agora - Tr.melhorT > WBOT_FOLLOW_TRILHA_SEM then
		F.ct, F.ctBloq = nil, agora + WBOT_FOLLOW_CAVE_BLOQ
		if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW cave trail: no progress in %d s: dropping the trail", WBOT_FOLLOW_TRILHA_SEM)) end
		return false
	end
	if math.abs(mx - Tr.mx) + math.abs(my - Tr.my) > 1 then
		Tr.mx, Tr.my, Tr.parado = mx, my, agora
	elseif agora - Tr.parado >= WBOT_FOLLOW_TRILHA_PARADO then
		Tr.parado, Tr.falhas, Tr.pedK = agora, Tr.falhas + 1, nil
		if Tr.falhas >= 2 and idx < n then
			idx = idx + 1
			Tr.k, Tr.falhas = idx + T.cortados, 0
			if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW cave trail: stuck, skipping to point %d", idx)) end
		end
	end
	if Tr.pedK ~= Tr.k then
		Tr.pedK = Tr.k
		local q = T.p[idx]
		F.dest = {m.c, m.x, m.y}
		pcall(WBOT_Andar, "follow:trilha", c0, q[1], q[2])
	end
	F.apAgora = true
	WBOT_FollowSt(string.format("Following %s (%d) - his trail", m.nome, math.floor(dist)))
	return true
end

function WBOT_FollowCaveRota(agora, m, F, c0, travado)
	local rota = WBOT_CAVE_ROTA and c0 and WBOT_CAVE_ROTA[c0]
	if rota == nil or c0 ~= m.c or m.x == nil or table.getn(rota) < 2 then F.cr = nil return false end
	local _, mx, my = WBOT_Posicao()
	if mx == nil then return false end
	local dist = math.sqrt((mx - m.x) * (mx - m.x) + (my - m.y) * (my - m.y))
	local function perto(px, py)
		local mi, md = 1, nil
		for k, q in ipairs(rota) do
			local dd = (q[1] - px) * (q[1] - px) + (q[2] - py) * (q[2] - py)
			if md == nil or dd < md then mi, md = k, dd end
		end
		return mi, math.sqrt(md or 0)
	end
	local R = F.cr
	if R == nil then
		-- v2.130 (usuario: "o follow dentro da BV esta muito ruim, priorize a linha reta, se nao der, pega rota"): log do
		-- Char26/13/15: com o seguido a 20 (reta livre) o modo rota entrava so pela distancia e levava para o norte
		-- (580,202 -> 582,172) e de volta. Agora a rota so entra travado na reta: sem andar WBOT_FOLLOW_CAVE_PRESO s
		-- indo ate ele (ou o auto path antigo, F.ap). Ele andando nao zera a conta (na cave a reta bate na pedra igual).
		-- v2.206: so travado de verdade (pedi para andar e nao sai do lugar; WBOT_FollowCaveTravado) e sem a trilha
		-- dele por perto. Antes o F.ap (auto path) de um "travado" falso, curando, tambem ligava a rota: na HH a Char20
		-- estava a 8 do Char30, a rota deu a volta pelo sul e ela ficou 18 min pedindo o ultimo ponto.
		if not travado or agora < (F.crBloq or 0) then return false end
		local teimoso = agora - (F.crSaiu or -999) < WBOT_FOLLOW_CAVE_TEIMA   -- travou logo depois de largar a rota
		local i, di = perto(mx, my)
		local j = perto(m.x, m.y)
		local k = i
		if di <= WBOT_FOLLOW_CAVE_ENTRA and i ~= j then k = WBOT_RotaGrafoProx(rota, i, j, WBOT_FOLLOW_CAVE_ATALHO) or i end
		R = {k = k, pedido = 0, mx = mx, my = my, parado = agora, falhas = 0, teimoso = teimoso, melhor = dist, melhorT = agora}
		F.cr = R
		F.ap, F.preso = nil, nil
		if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW cave route: straight line blocked at %d,%d; from point %d to point %d (%s at %d,%d, dist %d)%s",
			mx, my, k, j, m.nome, m.x, m.y, dist, teimoso and " (until his point)" or "")) end
	end
	if dist <= WBOT_FOLLOW_CAVE_FIM then          -- cheguei nele
		F.cr, F.crSaiu = nil, agora
		return false
	end
	-- v2.206: sem chegar WBOT_FOLLOW_CAVE_PROGRESSO mais perto dele em WBOT_FOLLOW_CAVE_SEM s = larga a rota (reta)
	if dist < (R.melhor or dist) - WBOT_FOLLOW_CAVE_PROGRESSO then R.melhor, R.melhorT = dist, agora end
	if agora - (R.melhorT or agora) > WBOT_FOLLOW_CAVE_SEM then
		F.cr, F.crSaiu, F.crBloq = nil, agora, agora + WBOT_FOLLOW_CAVE_BLOQ
		if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW cave route: no progress in %d s (%s at %d): back to the straight line",
			WBOT_FOLLOW_CAVE_SEM, m.nome, dist)) end
		return false
	end
	local j = perto(m.x, m.y)
	local q = rota[R.k]
	local dk = math.sqrt((mx - q[1]) * (mx - q[1]) + (my - q[2]) * (my - q[2]))
	if dk <= WBOT_FOLLOW_CAVE_CHEGOU then
		if R.k == j then                            -- no ponto da rota mais perto dele: daqui e reta
			F.cr, F.crSaiu = nil, agora
			return false
		end
		-- v2.130: a cada ponto alcancado, perto dele (<= WBOT_FOLLOW_CAVE_RETA) tenta a reta de novo; se travar logo
		-- (WBOT_FOLLOW_CAVE_TEIMA s), a proxima rota vai ate o ponto dele sem largar
		if not R.teimoso and dist <= WBOT_FOLLOW_CAVE_RETA then
			F.cr, F.crSaiu = nil, agora
			if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW cave route: %s at %d, trying the straight line again", m.nome, dist)) end
			return false
		end
		R.k = WBOT_RotaGrafoProx(rota, R.k, j, WBOT_FOLLOW_CAVE_ATALHO) or j
		R.pedido, R.falhas, R.parado = 0, 0, agora
		q = rota[R.k]
	end
	-- andando? parado WBOT_FOLLOW_CAVE_PARADO s = pede de novo; na 2a vez pula para o proximo ponto
	if math.abs(mx - R.mx) + math.abs(my - R.my) > 1 then
		R.mx, R.my, R.parado = mx, my, agora
	elseif agora - R.parado >= WBOT_FOLLOW_CAVE_PARADO then
		R.parado, R.falhas, R.pedido = agora, R.falhas + 1, 0
		if R.falhas >= 2 and R.k == j then   -- v2.206: travado no ultimo ponto (antes pedia o mesmo ponto para sempre)
			F.cr, F.crSaiu, F.crBloq = nil, agora, agora + WBOT_FOLLOW_CAVE_BLOQ
			if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW cave route: stuck at the last point %d: back to the straight line", R.k)) end
			return false
		end
		if R.falhas >= 2 and R.k ~= j then
			local k0 = R.k
			R.k = WBOT_RotaGrafoProx(rota, R.k, j, WBOT_FOLLOW_CAVE_ATALHO) or j
			R.falhas = 0
			q = rota[R.k]
			if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW cave route: stuck going to point %d, next %d", k0, R.k)) end
		end
	end
	if R.pedido == 0 or R.pedidoK ~= R.k then    -- so pede ao mudar de ponto (ou parado): sem repedir a cada tick
		R.pedido, R.pedidoK = agora, R.k
		F.dest = {m.c, m.x, m.y}
		pcall(WBOT_Andar, "follow:rota", c0, q[1], q[2])
	end
	F.apAgora = true
	return true
end

WBOT_FOLLOW_PRESO = 3          -- s sem sair do lugar (com o seguido parado) = travado na reta
WBOT_FOLLOW_PRESO_ANDOU = 1.5  -- andei mais que isso = nao travado
WBOT_FOLLOW_PRESO_ELE = 3      -- ele andou mais que isso = recomeca a contar (nao e travar)
WBOT_FOLLOW_AP_MOVEU = 10      -- no auto path: ele andou mais que isso do ponto pedido = volta a reta
WBOT_FOLLOW_AP_PEDIR = 6       -- s entre pedidos do auto path (cada pedido recomeca o caminho)
WBOT_FOLLOW_AP_MAX = 60        -- s maximos no auto path para o mesmo ponto
WBOT_FOLLOW_PULO = 60          -- ele mudou de lugar mais que isso de uma vez (ou de mapa) = teleportou
WBOT_FOLLOW_JUNTO = 20         -- "do meu lado" antes do pulo

-- v1.167: linha de teleporte que leva de perto de "antes" (estacao de saida a ate 40) para perto de "depois" (ate 60)
function WBOT_FollowLinhaPulo(antes, depois)
	if WBOT_LINHAS == nil or WBOT_ESTACOES == nil then return nil end
	local lv = WBOT_MeuNivel()
	local melhor, md = nil, nil
	for _, l in ipairs(WBOT_LINHAS) do
		local a, b = WBOT_ESTACOES[l[1]], WBOT_ESTACOES[l[2]]
		if a and b and lv >= l[3] and lv <= l[4] and a[1] == antes[1] and b[1] == depois[1] then
			local da = math.abs(a[2] - antes[2]) + math.abs(a[3] - antes[3])
			local db = math.abs(b[2] - depois[2]) + math.abs(b[3] - depois[3])
			if da <= 40 and db <= 60 and (md == nil or da + db < md) then melhor, md = l, da + db end
		end
	end
	return melhor
end

-- ===== v1.166: FOLLOW INTELIGENTE (pedido do usuario). Para ir ate o seguido:
-- 1) nivel: a zona do M onde ele esta (WBOT_ZONAS, nivel = 20% mais baixos dos monstros que nascem ali) mais alta que
--    o meu nivel + WBOT_FOLLOW_NIVEL_FOLGA = nao vai ("too dangerous", aviso no chat); cave: o nivel pedido
--    (WBOT_CAVE_NIVEL, ectype.csv) e o da zona da cave. Excecao: ja estou na mesma cave que ele.
-- 2) teleporte: plano (Dijkstra) entre andar direto e andar ate uma estacao + linha (WBOT_ESTACOES/WBOT_LINHAS,
--    traffic_station/traffic_line oficiais, so linhas do meu nivel) + andar; usa se economiza WBOT_FOLLOW_GANHO.
--    Na estacao: abre o dialogo do NPC (pacote do clique WBOTI, clique simulado WBOTC, funcao de falar) e clica no
--    link "traffic:Station?from=&to=" pelo tratador do dialogo (como o transporte da rota da cave).
-- 3) cave: ele numa cave e eu fora = vou ao NPC de entrada (WBOT_CAVES) e entro (em time o jogo poe na instancia do
--    time); eu numa cave e ele fora/outra cave = saio (WBOT_QSairCave).
WBOT_FOLLOW_NIVEL_FOLGA = 2    -- vai se meu nivel + 2 >= nivel da zona
WBOT_FOLLOW_K_TELE = 60        -- custo de usar um teleporte (em coordenadas andadas)
WBOT_FOLLOW_K_MAPA = 3000      -- custo de andar para outro mapa pelo auto path do jogo
WBOT_FOLLOW_GANHO = 150        -- o caminho com teleporte tem de ser pelo menos isso mais curto
WBOT_FOLLOW_TELE_MIN = 150     -- mais perto que isso nem procura teleporte
WBOT_FOLLOW_PLANO = 3          -- s entre planos
WBOT_FOLLOW_TELE_CLIQUE = 1    -- s entre tentativas na estacao (v1.171: era 1,5)
WBOT_FOLLOW_K_SEM = 400        -- v2.78: custo a mais de estacao cujo NPC pode nao existir
WBOT_FOLLOW_TELE_SEM = 8       -- v2.78: s em cima do ponto sem o NPC a vista = desiste
WBOT_FOLLOW_TELE_SEM_FORA = 900
WBOT_FOLLOW_TELE_TEMPO = 25    -- s na estacao sem teleportar = desiste dela
WBOT_FOLLOW_TELE_RUIM = 300    -- s que a estacao que falhou fica fora do plano
WBOT_FOLLOW_AVISO = 60         -- s entre avisos no chat

-- zona do M (a menor que contem o ponto) ou nil
function WBOT_FollowZona(c, x, y)
	if WBOT_ZONAS == nil or c == nil or x == nil then return nil end
	local melhor, area = nil, nil
	for _, z in ipairs(WBOT_ZONAS) do
		if z[2] == c and x >= z[3] and x <= z[5] and y <= z[4] and y >= z[6] then
			local a = (z[5] - z[3]) * (z[4] - z[6])
			if area == nil or a < area then melhor, area = z, a end
		end
	end
	return melhor
end

function WBOT_FollowEhCave(c)
	if c == nil then return false end
	if (WBOT_CAVE_NIVEL and WBOT_CAVE_NIVEL[c] ~= nil) or (WBOT_CAVES and WBOT_CAVES[c] ~= nil) then return true end
	-- v1.174: mapa com rota por NPC (ex.: mapa da guilda, cena 9) nao e cave para o Follow
	if WBOT_RotaNpcTem and WBOT_RotaNpcTem(c) then return false end
	return WBOT_FollowNaCave(c)
end

-- texto do perigo (nao vai) ou nil
function WBOT_FollowPerigo(m, c)
	if WBOT.vem or (WBOT.ordemViaja or 0) > WBOT_Agora() then return nil end   -- v2.234: "Come" e uma ordem direta
	local lv = WBOT_MeuNivel()
	if lv <= 0 or m.c == nil then return nil end
	if WBOT_FollowEhCave(m.c) then
		if c == m.c then return nil end          -- ja estou na cave com ele (do lado): segue sempre
		local req = WBOT_CAVE_NIVEL and WBOT_CAVE_NIVEL[m.c]
		if req and lv < req then
			return string.format("%s is in a cave that needs lv %d (you are lv %d)", m.nome, req, lv), "c" .. m.c
		end
	end
	local z = WBOT_FollowZona(m.c, m.x, m.y)
	if z and z[7] > 0 and lv + WBOT_FOLLOW_NIVEL_FOLGA < z[7] then
		return string.format("%s is in %s (monsters lv %d+). You are lv %d: too dangerous to go",
			m.nome, z[9] or "?", z[7], lv), "z" .. z[1]
	end
	return nil
end

-- plano de viagem de (c,x,y) ate (tc,tx,ty): {de, para, custo, direto} da 1a linha a usar, ou nil (andar)
-- v2.220 (pedido do usuario): caixa "Economy mode": no mesmo mapa anda em vez de usar teleporte pago (estacoes, Return
-- Charm / Guild Token). Outro mapa so se alcanca por teleporte: usa. Preso WBOT_ECO_PRESO s no lugar (andando nao
-- chega) = libera o teleporte por WBOT_ECO_LIBERA s. Copiar o teleporte que o seguido clicou nao muda.
WBOT_ECO_PRESO = 20
WBOT_ECO_LIBERA = 300
function WBOT_EcoLigado()
	return WBOT_GetCfg("WBotEco") == "1"
end

function WBOT_EcoAnda(c, tc, agora)   -- true = vai andando
	return WBOT_EcoLigado() and c == tc and agora >= (WBOT.ecoLibera or 0)
end

function WBOT_EcoClique(self)
	local lig = self:getChecked() == true
	WBOT_SetCfg("WBotEco", lig and "1" or "0")
	WBOT.ecoLibera, WBOT.ecoPos = nil, nil
	local F = WBOT.follow
	if F then
		if lig and F.tele and not F.tele.seguiu then F.tele, F.plano = nil, nil end
		F.planoProx, F.scProx = 0, 0
	end
end

-- chamado a cada pedido de ida longe (WBOT_QViagem / Follow) no mesmo mapa
function WBOT_EcoVigia(agora, c, x, y, tc)
	if not WBOT_EcoAnda(c, tc, agora) then WBOT.ecoPos = nil; return end
	local P = WBOT.ecoPos
	if P == nil or agora - P.visto > 3 or math.abs(x - P.x) + math.abs(y - P.y) > 3
			or agora < (WBOT.hpCaiuAte or 0) or WBOT_EmBatalha(agora) then
		WBOT.ecoPos = {x = x, y = y, desde = agora, visto = agora}
		return
	end
	P.visto = agora
	if agora - P.desde >= WBOT_ECO_PRESO then
		WBOT.ecoPos, WBOT.ecoLibera = nil, agora + WBOT_ECO_LIBERA
		WBOT.ecoPreso = {c, x, y}      -- daqui a reta nao passa: o plano nao conta com ela
		if WBOT.follow then WBOT.follow.planoProx, WBOT.follow.scProx = 0, 0 end
		if WBOT_Log then pcall(WBOT_Log, string.format("WALK economy: stuck at %d,%d, teleport allowed for %d s",
			math.floor(x), math.floor(y), WBOT_ECO_LIBERA)) end
	end
end

function WBOT_FollowPlano(c, x, y, tc, tx, ty, lv, ruim, agora, ganho)
	if WBOT_EcoAnda(c, tc, agora) then return nil end
	if WBOT_ESTACOES == nil or WBOT_LINHAS == nil then return nil end
	local E = WBOT_ESTACOES
	-- v2.226: so a ida a entrada da cave (32_caverun) mede pelo terreno. Follow, quests e lojas continuam em linha reta
	-- (usuario: "o sistema de follow estava perfeito", "quest e loja tambem")
	local terr = WBOT.viagemTerreno
	local function andar(c1, x1, y1, c2, x2, y2)
		if c1 == c2 then
			if terr or (WBOT.viagemQuest and WBOT_TerrVale(c1)) then return (WBOT_DistAndando(c1, x1, y1, x2, y2)) end   -- v3.17
			return math.sqrt((x1 - x2) * (x1 - x2) + (y1 - y2) * (y1 - y2))
		end
		if WBOT_FollowEhCave(c1) or WBOT_FollowEhCave(c2) then return nil end   -- cave nao se entra andando
		-- v3.17: quest / loja: o auto path do jogo nao passa de um mapa aberto para outro
		if WBOT.viagemQuest and (c1 == 1 or WBOT_TerrVale(c1)) and (c2 == 1 or WBOT_TerrVale(c2)) then return nil end
		return WBOT_FOLLOW_K_MAPA
	end
	local function usavel(k)
		local e = E[k]
		if e == nil or (ruim[k] or 0) > agora then return false end
		if WBOT.estRuim and (WBOT.estRuim[k] or 0) > agora then return false end   -- v2.78
		if WBOT_FollowEhCave(e[1]) and e[1] ~= c and e[1] ~= tc then return false end
		return true
	end
	local saidas = {}               -- [de] = {para, ...}
	local nos = {}
	for _, l in ipairs(WBOT_LINHAS) do
		if lv >= l[3] and lv <= l[4] and usavel(l[1]) and usavel(l[2]) then
			saidas[l[1]] = saidas[l[1]] or {}
			table.insert(saidas[l[1]], l[2])
			nos[l[1]], nos[l[2]] = true, true
		end
	end
	local dist, prim, feito = {}, {}, {}
	for k in pairs(nos) do
		local d = saidas[k] and andar(c, x, y, E[k][1], E[k][2], E[k][3])
		if d then dist[k] = d end
	end
	local direto = andar(c, x, y, tc, tx, ty)
	local ep = WBOT.ecoPreso       -- v2.220: preso aqui no modo economico: so teleporte serve
	if ep and agora < (WBOT.ecoLibera or 0) and c == ep[1] and c == tc
			and math.abs(x - ep[2]) + math.abs(y - ep[3]) < 20 then direto = nil end
	local melhor, melhorPrim = direto, nil
	while true do
		local k, dk = nil, nil
		for n, d in pairs(dist) do
			if not feito[n] and (dk == nil or d < dk) then k, dk = n, d end
		end
		if k == nil or (melhor and dk >= melhor) then break end
		feito[k] = true
		local ek = E[k]
		if prim[k] then                  -- cheguei aqui por teleporte: daqui posso andar ao destino
			local dg = andar(tc, tx, ty, ek[1], ek[2], ek[3])   -- do destino: a mesma conta serve a todas
			if dg and (melhor == nil or dk + dg < melhor) then melhor, melhorPrim = dk + dg, prim[k] end
			for n in pairs(nos) do        -- ou andar ate outra estacao
				if not feito[n] and saidas[n] then
					local dn
					if (terr or (WBOT.viagemQuest and WBOT_TerrVale(ek[1]))) and ek[1] == E[n][1] then dn = WBOT_DistEstacoes(k, n)
					else dn = andar(ek[1], ek[2], ek[3], E[n][1], E[n][2], E[n][3]) end
					if dn and (dist[n] == nil or dk + dn < dist[n]) then dist[n], prim[n] = dk + dn, prim[k] end
				end
			end
		end
		for _, j in ipairs(saidas[k] or {}) do
			local dj = dk + WBOT_FOLLOW_K_TELE
			-- v2.78: estacao cujo NPC nao aparece no jogo
			if WBOT_ESTACAO_SEM and WBOT_ESTACAO_SEM[k] then dj = dj + WBOT_FOLLOW_K_SEM end
			if not feito[j] and (dist[j] == nil or dj < dist[j]) then
				dist[j], prim[j] = dj, prim[k] or {k, j}
			end
		end
	end
	if melhorPrim and (direto == nil or melhor + (ganho or WBOT_FOLLOW_GANHO) < direto) then
		return {de = melhorPrim[1], para = melhorPrim[2], custo = melhor, direto = direto}
	end
	return nil
end

-- usa a estacao do plano. true = cuidando disso
-- v2.254 (log da Char9 25/12: o lider fez Stone City -> Sky Village -> The Wounded Camp em 3 s; ela ainda ia pegar o
-- primeiro, o segundo tomou o lugar dele e ela andou 1029 ate a estacao da Sky Village): o teleporte dele que sai de onde o
-- meu ainda vai chegar entra na fila (F.tele.fila) e os dois sao feitos na ordem. true = ja esta na fila (ou entrou)
function WBOT_FollowTeleFila(F, de, para, c, x, y, nome)
	local T = F.tele
	local e = WBOT_ESTACOES and WBOT_ESTACOES[de]
	if T == nil or e == nil then return false end
	if c == e[1] and math.abs(x - e[2]) + math.abs(y - e[3]) <= 60 then return false end   -- ja estou nessa estacao
	local n = table.getn(T.fila or {})
	local fim = n > 0 and T.fila[n][2] or T.para
	if n > 0 and T.fila[n][1] == de and fim == para then return true end
	local u = WBOT_ESTACOES[fim]
	if n >= 4 or u == nil or u[1] ~= e[1] or math.abs(u[2] - e[2]) + math.abs(u[3] - e[3]) > 40 then return false end
	T.fila = T.fila or {}
	table.insert(T.fila, {de, para})
	if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW %s took teleport %d->%d: after my %d->%d", nome, de, para, T.de, T.para)) end
	return true
end

function WBOT_FollowTele(agora, F, c, x, y)
	local T = F.tele
	local e, ep = WBOT_ESTACOES[T.de], WBOT_ESTACOES[T.para]
	if e == nil or ep == nil then F.tele = nil; return false end
	-- chegou no destino do teleporte (ou trocou de mapa / pulou de lugar): pronto
	if c == ep[1] and math.abs(x - ep[2]) + math.abs(y - ep[3]) < 40 then
		if WBOT_Log then pcall(WBOT_Log, "FOLLOW teleport ok " .. T.de .. "->" .. T.para) end
		F.tele, F.plano, F.planoProx, F.dest = nil, nil, 0, nil
		WBOT_IrFim()
		if T.fila and T.fila[1] then                 -- v2.254: o proximo teleporte dele sai daqui: pega ja
			local n = table.remove(T.fila, 1)
			F.tele = {de = n[1], para = n[2], ini = agora, seguiu = true, fila = T.fila}
			WBOT_QEsconde("layWorld.frmDialogerEx")      -- o dialogo da estacao anterior
			return WBOT_FollowTele(agora, F, c, x, y)
		end
		return false
	end
	local loc = {e[1], e[2], e[3], e[5], e[4]}
	local d = (c == e[1]) and WBOT_QDist(loc) or 99999
	if d > WBOT_Q_PERTO_NPC then
		T.chegou = nil
		if agora - T.ini > 180 then        -- nao chega na estacao
			F.ruim[T.de] = agora + WBOT_FOLLOW_TELE_RUIM
			F.tele, F.plano = nil, nil
			return false
		end
		-- v2.239 (log de 23/12: a Snake Head Witch a 7 passos, o WBOT_QIr replanejou a viagem, apagou o F.tele e os 4
		-- seguidores deram a volta de 1100 passos; o tank esperou 2 min): so anda ate a estacao, sem planejar outra viagem
		if not (c == e[1] and WBOT_FollowNaCave(c) and WBOT_AstarIr(agora, "follow:estacao", c, e[2], e[3]) == "andando") then
			local dentro = WBOT.qViagemDentro
			WBOT.qViagemDentro = true
			local okI = pcall(WBOT_QIr, agora, loc)
			WBOT.qViagemDentro = dentro
			if not okI then return true end
		end
		WBOT_FollowSt(string.format("Follow: going to %s (teleport to %s) %s", e[5], ep[6] or ep[5],
			d < 99999 and tostring(math.floor(d)) or "other map"))
		return true
	end
	WBOT_IrFim()
	T.chegou = T.chegou or agora
	-- v2.78 (log do Char14): 25 s e 19 tentativas no Panda 8677 da Sky Village, que nao existe (nenhum objeto do tipo)
	if d <= 3 and e[4] and e[4] > 0 and agora - T.chegou > WBOT_FOLLOW_TELE_SEM then
		local dl = uiGetglobal("layWorld.frmDialogerEx")
		if not T.clicou and not (dl and dl:getVisible()) and table.getn(WBOT_RotaObjs(e[4])) == 0 then
			if WBOT_Log then pcall(WBOT_Log, "FOLLOW station " .. T.de .. ": NPC is not there") end
			WBOT.estRuim = WBOT.estRuim or {}
			WBOT.estRuim[T.de] = agora + WBOT_FOLLOW_TELE_SEM_FORA
			F.ruim[T.de] = WBOT.estRuim[T.de]
			F.tele, F.plano = nil, nil
			return false
		end
	end
	if agora - T.chegou > WBOT_FOLLOW_TELE_TEMPO then
		if WBOT_Log then pcall(WBOT_Log, "FOLLOW teleport failed at station " .. T.de) end
		F.ruim[T.de] = agora + WBOT_FOLLOW_TELE_RUIM
		F.tele, F.plano = nil, nil
		return false
	end
	-- v1.167: o teleporte funciona montado (pedido do usuario): nao desce
	if agora < (T.prox or 0) then return true end
	T.prox = agora + WBOT_FOLLOW_TELE_CLIQUE
	T.cliques = (T.cliques or 0) + 1
	-- v1.168: o dialogo da estacao chega no event_interactive_with_npc; o WBOT_FollowDialogo (no WBOT_QEvento) le os
	-- links "traffic:Station?from=&to=" que o NPC oferece de verdade e clica no do destino (ou no que deixa mais perto)
	WBOT.followViagem = agora + 3
	local dlg = uiGetglobal("layWorld.frmDialogerEx")
	local objs = (e[4] and e[4] > 0) and WBOT_RotaObjs(e[4]) or {}
	if dlg and dlg:getVisible() then
		T.dlgVisto = T.dlgVisto or agora
		-- dialogo aberto sem o evento (ou sem link de estacao): o link do plano pelo tratador do clique
		if agora - T.dlgVisto >= 3 and not T.clicou then
			local link = "traffic:Station?from=" .. T.de .. "&to=" .. T.para
			local ed = SAPI.GetChild(dlg, "edtdialogerTest")
			if ed and layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink then
				T.clicou = agora
				pcall(layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink, ed, 0, link)
				if WBOT_Log then pcall(WBOT_Log, "FOLLOW teleport click (plan) " .. link) end
			end
		end
	else
		T.dlgVisto = nil
		if T.clicou and agora - T.clicou > 4 then T.clicou = nil end   -- clicou e nao teleportou: tenta de novo
		-- v1.171: o log mostrou que so a interacao por tipo abre o dialogo (o WBOTI nao; o WBOT_QFalar alterna os
		-- dois por conta propria, por isso as vezes a 1a tentativa falhava). Interacao direta; WBOTI so a cada 3a.
		local terceira = T.cliques - 3 * math.floor(T.cliques / 3) == 0
		local como
		if not terceira and e[4] and e[4] > 0 and uiUserHelpInteractiveByClassId then
			como = "interact"
			pcall(uiUserHelpInteractiveByClassId, e[4])
		elseif not terceira and e[4] and e[4] > 0 then
			como = "talk"
			WBOT_QFalar(agora, e[5], e[4])
		elseif objs[1] then
			como = "WBOTI" .. objs[1]
			pcall(WBOT_AlvoSet, objs[1])
			uiSendTestEvent("WBOTI" .. objs[1])
		elseif e[4] and e[4] > 0 then
			como = "talk"
			WBOT_QFalar(agora, e[5], e[4])
		end
		if WBOT_Log then
			local tipos = {}
			if WBOT_QNpcTipos then
				local okT, tt = pcall(WBOT_QNpcTipos, e[5], e[4])
				if okT and tt then tipos = tt end
			end
			pcall(WBOT_Log, string.format("FOLLOW station %d try %d: %s npc=%s type=%s objs=%d nearTypes=%s pos=%d,%d npcPos=%d,%d",
				T.de, T.cliques, tostring(como), tostring(e[5]), tostring(e[4]), table.getn(objs), table.concat(tipos, ","),
				math.floor(x), math.floor(y), e[2], e[3]))
		end
	end
	WBOT_FollowSt(string.format("Follow: teleport %s -> %s (%d)", e[6] or e[5], ep[6] or ep[5], T.cliques))
	return true
end

-- v1.168: dialogo do NPC da estacao (chamado pelo WBOT_QEvento). true = tratou
function WBOT_FollowDialogo(texto)
	local F = WBOT.follow
	if F and F.npcV and (WBOT.followViagem or 0) > WBOT_Agora() then return WBOT_FollowNpcVDialogo(texto) end   -- v1.173
	local T = F and F.tele
	if T == nil or (WBOT.followViagem or 0) <= WBOT_Agora() then return false end
	if T.clicou and WBOT_Agora() - T.clicou < 3 then return true end   -- v1.171: evento repetido: ja clicou
	if WBOT_Log then pcall(WBOT_Log, "FOLLOW dialog text: " .. string.sub(texto, 1, 300)) end
	local links = {}
	for l in WBOT_Itera(texto, 'hlink="String:(traffic:Station[^"]*)"') do table.insert(links, l) end
	-- v2.214: no Nimbus as estacoes sao em Lua: "NpcDialog:traffic<estacao de destino>?npc=.."
	for l in WBOT_Itera(texto, 'hlink="String:(NpcDialog:traffic%d[^"]*)"') do table.insert(links, l) end
	local function destino(l)
		local _, _, to = string.find(l, "to=(%d+)")
		if to == nil then _, _, to = string.find(l, "^NpcDialog:traffic(%d+)") end
		return tonumber(to)
	end
	if WBOT_Log then pcall(WBOT_Log, "FOLLOW station dialog: " .. table.concat(links, " | ")) end
	if table.getn(links) == 0 then
		if WBOT_Log then pcall(WBOT_Log, "FOLLOW station dialog without traffic links: " .. string.sub(texto, 1, 400)) end
		return false
	end
	local esc
	for _, l in ipairs(links) do
		if destino(l) == T.para then esc = l end
	end
	if esc == nil and F.alvoViagem and WBOT_ESTACOES then   -- o destino do plano nao esta no menu: o que deixa mais perto
		local a = F.alvoViagem
		local md
		for _, l in ipairs(links) do
			local ep = WBOT_ESTACOES[destino(l) or 0]
			if ep and ep[1] == a[1] then
				local d = math.sqrt((ep[2] - a[2]) * (ep[2] - a[2]) + (ep[3] - a[3]) * (ep[3] - a[3]))
				if md == nil or d < md then esc, md = l, d end
			end
		end
		if esc then
			T.para = destino(esc)
		end
	end
	if esc == nil then
		if WBOT_Log then pcall(WBOT_Log, "FOLLOW station dialog: destination " .. T.para .. " not offered") end
		return false
	end
	T.clicou = WBOT_Agora()
	local dlg = uiGetglobal("layWorld.frmDialogerEx")
	local ed = dlg and SAPI.GetChild(dlg, "edtdialogerTest")
	WBOT_Fila(function()
		if ed and layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink then
			pcall(layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink, ed, 0, esc)
		end
	end, WBOT_ESPERA_DIALOGO)
	if WBOT_Log then pcall(WBOT_Log, "FOLLOW teleport click " .. esc) end
	return true
end

-- vai ate o seguido (fora de batalha ou em batalha longe). Devolve true se andando/esperando
-- v2.271 (log do Char26: de Stone City foi pela Transport Fay da Happiness Hall e andou 2 min ate a Rattan Cave; o Char30 foi
-- por Tiger Mountain): indo a ENTRADA da cave dele, quem segue mede a distancia andando, como quem roda a cave
-- (v2.226). No resto o Follow continua em linha reta.
function WBOT_FollowNoTerreno(f, a1, a2, a3, a4, a5, a6, a7, a8, a9)
	local antes = WBOT.viagemTerreno
	WBOT.viagemTerreno = true
	local ok, r = pcall(f, a1, a2, a3, a4, a5, a6, a7, a8, a9)
	WBOT.viagemTerreno = antes
	return ok, r
end

function WBOT_FollowIr(agora, m, F, c, x, y)
	F.ruim = F.ruim or {}
	WBOT.qProxFalar = WBOT.qProxFalar or 0   -- fora do modo Quest
	local perigo, chave = WBOT_FollowPerigo(m, c)
	if perigo then
		F.tele, F.plano, F.dest = nil, nil, nil
		WBOT_IrFim()
		WBOT_FollowSt("Follow: " .. perigo)
		if F.avisoChave ~= chave or agora >= (F.avisoProx or 0) then
			F.avisoChave, F.avisoProx = chave, agora + WBOT_FOLLOW_AVISO
			pcall(uiClientMsg, "WBOT Follow: " .. perigo .. ".", true)
			if WBOT_Log then pcall(WBOT_Log, "FOLLOW danger " .. perigo) end
		end
		return true
	end
	-- v2.275: ele esta na Guild Demesne e eu nao posso entrar: espero do lado do Janitor de fora
	if m.c == WBOT_GQ_CENA and c ~= WBOT_GQ_CENA and WBOT_GqSemGuilda(agora) then
		local o = WBOT_GQ_LOCAIS.entra
		F.npcV = nil
		if c == o[1] and math.abs(x - o[2]) + math.abs(y - o[3]) <= 15 then
			F.tele, F.plano = nil, nil
			WBOT_IrFim()
			WBOT_FollowSt("Follow: waiting for " .. tostring(m.nome) .. " outside the Guild Demesne")
			return true
		end
		m = {nome = m.nome, online = m.online, c = o[1], x = o[2], y = o[3]}
	end
	-- v1.173: repetindo os links dele num NPC
	if F.npcV and WBOT_FollowNpcV(agora, F, c, x, y) then return true end
	-- v1.174/1.175: ele em outro mapa: passagem por NPC da base (caves, guilda, aprendidas), em cadeia (sair de uma
	-- cave, ir a entrada de outra...). Na passagem: abre o dialogo pelo tipo do NPC e clica o link (F.npcV).
	local tc, tx, ty = m.c, m.x, m.y
	local rn = (c and m.c and c ~= m.c) and WBOT_RotaNpcPara(agora, c, m.c) or nil
	F.rotaNpc = rn
	local cave
	if rn and not F.npcV then
		local dn = (rn[1] == c) and math.sqrt((x - rn[2]) * (x - rn[2]) + (y - rn[3]) * (y - rn[3])) or 99999
		if dn <= WBOT_Q_PERTO_NPC then
			F.npcV = {r = {cena = rn[1], x = rn[2], y = rn[3], obj = 0, nome = rn[4], links = rn[6], tipo = rn[7] or nil},
				i = 1, ini = agora, cliques = 0}
			F.tele, F.plano = nil, nil
			if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW %s is in map %d: using %s type %s (%s) to map %d", m.nome, m.c,
				rn[4], tostring(rn[7]), table.concat(rn[6], " > "), rn[5])) end
			return WBOT_FollowNpcV(agora, F, c, x, y)
		end
		tc, tx, ty = rn[1], rn[2], rn[3]
		WBOT_FollowSt(string.format("Follow: going to %s (to %s's map) %s", rn[4], m.nome, dn < 99999 and tostring(math.floor(dn)) or "other map"))
	elseif not rn then
		-- sem passagem conhecida: regras antigas (sair da cave / entrada da cave dele)
		if c and c ~= m.c and WBOT_FollowEhCave(c) then
			WBOT.followViagem = agora + 2
			if WBOT_QSairCave(agora, m.c) then
				WBOT_FollowSt("Follow: leaving cave to follow " .. m.nome)
				return true
			end
		end
		cave = (c ~= m.c and WBOT_FollowEhCave(m.c)) and WBOT_CAVES and WBOT_CAVES[m.c] and WBOT_CAVES[m.c][1]
		if c ~= m.c and WBOT_FollowEhCave(m.c) and not cave then
			WBOT_FollowSt("Follow: " .. m.nome .. " is in another map (no known way: use the NPC once with WBOT on both)")
			return true
		end
		if cave then tc, tx, ty = cave[4], cave[5], cave[6] end
	end
	F.alvoViagem = {tc, tx, ty}   -- v1.168: o WBOT_FollowDialogo escolhe o destino mais perto daqui
	local dist = 99999
	if c == tc then dist = math.sqrt((x - tx) * (x - tx) + (y - ty) * (y - ty)) end
	-- teleporte em andamento continua; senao, planeja de tempos em tempos
	if F.tele == nil and dist > WBOT_FOLLOW_TELE_MIN and agora >= (F.planoProx or 0) then
		F.planoProx = agora + WBOT_FOLLOW_PLANO
		pcall(WBOT_EcoVigia, agora, c, x, y, tc)   -- v2.220
		local medir = (c ~= m.c and WBOT_CAVES and WBOT_CAVES[m.c] and WBOT_CAVES[m.c][1]) and WBOT_FollowNoTerreno or pcall
		local ok, p = medir(WBOT_FollowPlano, c, x, y, tc, tx, ty, WBOT_MeuNivel(), F.ruim, agora)
		F.plano = ok and p or nil
		if not F.plano and WBOT_Log then
			pcall(WBOT_Log, string.format("FOLLOW plan: walk (lv %d, %s)", WBOT_MeuNivel(), ok and "no faster teleport" or tostring(p)))
		end
		if F.plano then
			F.tele = {de = F.plano.de, para = F.plano.para, ini = agora}
			if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW plan station %d->%d cost %d (walk %s)",
				F.plano.de, F.plano.para, math.floor(F.plano.custo), tostring(F.plano.direto and math.floor(F.plano.direto)))) end
		end
	end
	if F.tele and WBOT_FollowTele(agora, F, c, x, y) then return true end
	if cave then
		-- entrada da cave dele
		WBOT.followViagem = agora + 2
		WBOT.qCave = m.c
		local ent = {cave[4], cave[5], cave[6], cave[3], cave[2]}
		if dist > WBOT_Q_PERTO_NPC then
			local okE, erE = WBOT_FollowNoTerreno(WBOT_QIr, agora, ent)
			if not okE then error(erE, 0) end
			if dist < 99999 then WBOT_CaveTentar(agora, m.c) end
			WBOT_FollowSt(string.format("Follow: %s is in a cave, going to the entrance (%s)", m.nome,
				dist < 99999 and tostring(math.floor(dist)) or "other map"))
		else
			WBOT_IrFim()
			local temLink = WBOT_CaveTentar(agora, m.c)
			if not temLink or agora >= (WBOT.caveReabrir or 0) then
				if temLink then WBOT.caveReabrir = agora + WBOT_CAVE_REABRIR end
				WBOT_QFalar(agora, ent[4], ent[5])
			end
			WBOT_FollowSt("Follow: entering " .. m.nome .. "'s cave (try " .. tostring(WBOT.caveTent or 0) .. ")")
		end
		return true
	end
	if WBOT.qCave and (WBOT.followViagem or 0) > 0 then WBOT.qCave = nil end
	if rn then                                       -- v1.174: indo ao NPC da rota
		-- v2.97 (log do Char9 na Snake Cave): dentro da cave o caminho reto ate o NPC de saida batia na pedra e o
		-- seguidor ficava parado; com rota desenhada na cave, vai pela rota ate o ponto mais perto do NPC
		if F.tele == nil and c == rn[1] and WBOT_CAVE_ROTA and WBOT_CAVE_ROTA[c] then
			local alvo = {c = rn[1], x = rn[2], y = rn[3], nome = rn[4]}
			-- v2.206: 1o a trilha que o seguido deixou nesta cave (termina perto do NPC por onde ele saiu); sem ela,
			-- a rota desenhada so quando travado de verdade
			local _, mx, my = WBOT_Posicao()
			if mx then
				local dist = math.sqrt((mx - alvo.x) * (mx - alvo.x) + (my - alvo.y) * (my - alvo.y))
				if WBOT_FollowCaveAstar(agora, alvo, F, c, mx, my, dist) then return true end   -- v2.212
				local travado = WBOT_FollowCaveTravado(agora, F, mx, my, dist)
				local T0 = F.trilha
				if F.trilhaAnt and F.trilhaAnt.c == c then F.trilha = F.trilhaAnt end
				local okT, rT = pcall(WBOT_FollowCaveTrilha, agora, alvo, F, c, mx, my, dist, travado)
				F.trilha = T0
				if okT and rT then return true end
				local okR, rR = pcall(WBOT_FollowCaveRota, agora, alvo, F, c, travado)
				if okR and rR then return true end
				if F.cvPed == nil then F.cvPed = agora end
			end
		end
		-- v2.230 (Char18/06/07/09 na Guild Demesne: "Failed to auto-path (383,90)->(336,101)" sem fim): mapa da guilda, com
		-- parede no meio, nao e cave nem tem rota desenhada: contorna pelo A* (tem o bloqueio do mapa)
		if F.tele == nil and c == rn[1] and c == WBOT_GQ_CENA
				and WBOT_AstarIr(agora, "follow:npc", c, rn[2], rn[3], true) == "andando" then return true end
		if F.tele == nil then
			local ir = (WBOT_CAVES and WBOT_CAVES[m.c] and WBOT_CAVES[m.c][1]) and WBOT_FollowNoTerreno or pcall
			local okR, erR = ir(WBOT_QIr, agora, {rn[1], rn[2], rn[3], rn[4], 0})
			if not okR then error(erR, 0) end
		end
		return true
	end
	WBOT_FollowAndar(agora, m, F)
	return true
end

-- ===== v1.172: SYNC MOUNT (pedido do usuario). Caixa "Sync Mount" (WBotFollowMonta) + tecla do "Mount / key".
-- Ja cheguei nele (a ate WBOT_FOLLOW_MONTA_PERTO): ele montado = monto; ele a pe = desco. No caminho (mais longe,
-- outro mapa ou indo para uma estacao) = sempre montado. Montado dele: campo 9 do arquivo do WBOT dele; sem o WBOT,
-- o efeito de montaria na lista de buffs do time (uiTeamGetMemberInfo). Em batalha perto dele nao mexe (a luta manda).
WBOT_FOLLOW_MONTA_PERTO = 10   -- "ja cheguei" para copiar a montaria dele
WBOT_FOLLOW_MONTA_ESPERA = 4   -- s esperando o efeito de montaria aparecer/sumir depois de cada aperto
WBOT_FOLLOW_MONTA_VEZES = 3    -- apertos seguidos sem efeito = desiste por WBOT_FOLLOW_MONTA_FALHOU s
WBOT_FOLLOW_MONTA_FALHOU = 30

-- v2.217 (pedido do usuario): montaria que leva mais de 1 s (as de 5 s): quem segue so monta com o lider montado ou
-- fora do campo de visao. Visao = consigo selecionar o lider (tentar na hora, sem alvo vivo e fora de luta); muito
-- perto = vejo, muito longe = nao vejo, sem precisar selecionar.
WBOT_VISAO_PERTO = 20
WBOT_VISAO_MAX = 60
WBOT_VISAO_VALE = 2      -- s que a resposta vale
function WBOT_LiderVisto(agora, nome, id, dist)   -- true / false / nil (ainda tentando)
	if dist == nil or dist <= WBOT_VISAO_PERTO then return true end
	if dist > WBOT_VISAO_MAX then return false end
	local V = WBOT.lidVis
	if V == nil or V.nome ~= nome then V = {nome = nome, n = 0}; WBOT.lidVis = V end
	if V.ate and agora < V.ate then return V.ok end
	local tid, _, _, _, _, _, _, _, thp = WBOT_AlvoInfo()
	if WBOT_EmBatalha(agora) or (tid and tid ~= 0 and tostring(tid) ~= tostring(id) and thp and thp > 0) then return true end
	if id == nil then return dist <= WBOT_FOLLOW_DEFESA end
	WBOT_AlvoSet(id)
	local vid, vnome = WBOT_AlvoInfo()
	local viu = vid ~= nil and vid ~= 0 and (tostring(vid) == tostring(id) or tostring(vnome) == nome)
	if not viu then
		V.n = V.n + 1
		if V.n < 3 then return nil end
	end
	WBOT_AlvoSet(0)
	V.n, V.ok, V.ate = 0, viu, agora + WBOT_VISAO_VALE
	if WBOT_Log and V.log ~= viu then
		V.log = viu
		pcall(WBOT_Log, string.format("FOLLOW mount: %s %s (%d away)", nome, viu and "in sight, walking" or "not in sight", math.floor(dist)))
	end
	return viu
end

function WBOT_FollowMontaLigado()
	return WBOT_GetCfg("WBotFollowMonta") == "1"
end

-- true = parado montando/descendo (o tick para aqui)
function WBOT_FollowMontaSync(agora, F, m, dist, c)
	if not WBOT_FollowMontaLigado() then return false end
	local tecla = WBOT_MontaTecla()
	if tecla == nil then return false end
	if c and WBOT_FollowEhCave(c) then return false end   -- v1.179: na cave nao se monta (o log tentava sem parar)
	-- v2.118 (log da Char23: o aperto da montaria saiu no mesmo segundo do clique em RequestIntoEctype e cancelou a
	-- entrada na Snake Cave; quem nao montou entrou): repetindo o link de um NPC (cave/mapa) nao monta, nem 8 s depois
	if F.npcV then F.semMontarAte = agora + 8 end
	if agora < (F.semMontarAte or 0) then return false end
	local emRota = dist > WBOT_FOLLOW_MONTA_PERTO or F.tele ~= nil or c ~= m.c
	local quer
	local montando = F.montaAte ~= nil and agora < F.montaAte   -- ja apertou: nao anda ate o efeito aparecer
	if emRota and not montando and m.montado ~= true and WBOT_MontaTempo() > 1 and not WBOT_Montado() then
		-- v2.217: montaria lenta: com o lider a pe e a vista, vou andando; nao corta o loot
		if WBOT_FollowLootPendente() then return false end
		if F.tele == nil and c == m.c and WBOT_LiderVisto(agora, m.nome, m.id, dist) ~= false then return false end
		quer = true
	elseif emRota then
		quer = true
	elseif m.montado ~= nil then
		local MM = WBOT.montaManual            -- v2.235: botao Mount do menu do time vale ate o seguido montar / descer
		if MM then
			if MM.lider == nil then MM.lider = m.montado end
			if MM.lider == m.montado then return false end
			WBOT.montaManual = nil
		end
		quer = m.montado
	else
		return false                     -- nao sei se ele esta montado: nao mexe
	end
	local montado = WBOT_Montado()
	if montado == quer then
		F.montaN, F.montaAte = 0, nil
		return false
	end
	if agora < (F.montaFalhou or 0) then return false end
	if quer and WBOT_EmBatalha(agora) then return false end   -- em batalha nao monta
	if F.montaAte and agora < F.montaAte then                -- apertou ha pouco: espera o efeito
		WBOT_FollowSt(quer and "Follow: mounting" or "Follow: dismounting")
		return quer and emRota                                -- no caminho, para enquanto monta
	end
	if (F.montaN or 0) >= WBOT_FOLLOW_MONTA_VEZES then
		F.montaN, F.montaFalhou = 0, agora + WBOT_FOLLOW_MONTA_FALHOU
		if WBOT_Log then pcall(WBOT_Log, "FOLLOW mount: key " .. tecla .. " did not work") end
		return false
	end
	if not WBOT_ApertarMontaria(tecla) then
		F.montaFalhou = agora + WBOT_FOLLOW_MONTA_FALHOU
		if WBOT_Log then pcall(WBOT_Log, "FOLLOW mount: no shortcut button with key " .. tecla .. " (" .. (quer and "mount" or "dismount") .. ")") end
		return false
	end
	F.montaN = (F.montaN or 0) + 1
	F.montaAte = agora + (quer and WBOT_MontaEspera() or WBOT_FOLLOW_MONTA_ESPERA)
	if WBOT_Log then
		pcall(WBOT_Log, string.format("FOLLOW mount: %s (%s, %s %s)", quer and "mount" or "dismount",
			emRota and "on the way" or "arrived", m.nome, tostring(m.montado)))
	end
	WBOT_FollowSt(quer and "Follow: mounting" or "Follow: dismounting")
	return quer and emRota
end

function WBOT_FollowMontaClique(self)
	WBOT_SetCfg("WBotFollowMonta", (self:getChecked() == true) and "1" or "0")
	WBOT_FollowCarregar()
end

-- executa: anda ate o NPC, abre o dialogo (o WBOT_FollowDialogo clica). true = cuidando disso
function WBOT_FollowNpcV(agora, F, c, x, y)
	local V = F.npcV
	local r = V.r
	-- v2.137: repeticao comecada antes/durante a minha ida da bolsa, ou com link de loja/quest = larga
	local ruim = WBOT.bolsaFimT ~= nil and V.ini <= WBOT.bolsaFimT
	for _, l in ipairs(r.links or {}) do if WBOT_LinkNaoSegue(l, true) then ruim = true end end
	if ruim then
		F.npcV = nil
		if WBOT_Log then pcall(WBOT_Log, "FOLLOW repeat dropped (bag trip / shop link) at " .. tostring(r.nome)) end
		return false
	end
	if V.pos0 == nil then V.pos0 = {c, x, y} end
	-- pulei (outro mapa ou longe de onde estava): pronto
	if V.clicou and (c ~= V.pos0[1] or math.abs(x - V.pos0[2]) + math.abs(y - V.pos0[3]) > WBOT_FOLLOW_PULO) then
		if WBOT_Log then pcall(WBOT_Log, "FOLLOW repeat ok (" .. r.nome .. ")") end
		F.npcV = nil
		return false
	end
	if agora - V.ini > WBOT_LINK_TEMPO then
		if V.clicou and c ~= WBOT_GQ_CENA and string.find(tostring((r.links or {})[1]), "guildterrenter", 1, true) then WBOT_GqMarcaSemGuilda(agora) end
		if WBOT_Log then pcall(WBOT_Log, "FOLLOW repeat failed at " .. r.nome .. " (step " .. V.i .. ")") end
		F.npcV = nil
		return false
	end
	WBOT.followViagem = agora + 3
	local loc = {r.cena, r.x, r.y, r.nome, 0}
	local d = (c == r.cena) and WBOT_QDist(loc) or 99999
	if d > WBOT_Q_PERTO_NPC and not V.clicou then
		V.pos0 = {c, x, y}
		if not (c == r.cena and c == WBOT_GQ_CENA and WBOT_AstarIr(agora, "follow:npc", c, r.x, r.y, true) == "andando") then   -- v2.230
			WBOT_QIr(agora, loc)
		end
		WBOT_FollowSt("Follow: going to " .. r.nome)
		return true
	end
	WBOT_IrFim()
	if not V.clicou then V.pos0 = {c, x, y} end
	local dlg = uiGetglobal("layWorld.frmDialogerEx")
	if dlg and dlg:getVisible() then
		-- v2.275: dialogo parado ha 4 s sem clique (ficou aberto de antes, de outro NPC): fecha e fala com este
		V.dlgT = V.dlgT or agora
		if agora - math.max(V.dlgT, V.clicou or 0) > 4 then
			V.dlgT = nil
			WBOT_QEsconde("layWorld.frmDialogerEx")
			if WBOT_Log then pcall(WBOT_Log, "FOLLOW old dialog closed at " .. r.nome) end
		end
		WBOT_FollowSt(string.format("Follow: %s, step %d/%d", r.nome, V.i, table.getn(r.links)))
		return true
	end
	V.dlgT = nil
	if agora < (V.prox or 0) then return true end
	V.prox = agora + WBOT_FOLLOW_TELE_CLIQUE
	if V.clicou and agora - V.clicou < 4 then return true end   -- clicou: espera o pulo (ou a proxima pagina)
	V.cliques = V.cliques + 1
	local tipos = WBOT_QNpcTipos(r.nome, r.tipo or WBOT_TipoPorNome(r.nome, r.cena)) or {}   -- v1.175: tipo da base
	local terceira = V.cliques - 3 * math.floor(V.cliques / 3) == 0
	local objs = (r.tipo and WBOT_RotaObjs(r.tipo)) or {}
	local oid = (r.obj and r.obj ~= 0) and r.obj or objs[1]
	if (terceira or tipos[1] == nil) and oid then
		pcall(WBOT_AlvoSet, oid)
		uiSendTestEvent("WBOTI" .. oid)
	elseif tipos[1] and uiUserHelpInteractiveByClassId then
		local t = tipos[1 + math.mod(V.cliques, table.getn(tipos))]
		pcall(uiUserHelpInteractiveByClassId, t)
	end
	if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW repeat try %d: %s types=%s obj=%s", V.cliques, r.nome,
		table.concat(tipos, ","), tostring(r.obj))) end
	WBOT_FollowSt(string.format("Follow: opening %s (%d)", r.nome, V.cliques))
	return true
end

-- dialogo durante a repeticao: clica o link do passo (ou o primeiro que bate com algum passo seguinte)
function WBOT_FollowNpcVDialogo(texto)
	local F = WBOT.follow
	local V = F and F.npcV
	if V == nil then return false end
	if V.clicou and WBOT_Agora() - V.clicou < 1.5 then return true end   -- evento repetido
	local ofer = {}
	for l in WBOT_Itera(texto, 'hlink="([^"]*)"') do table.insert(ofer, l) end
	local n = table.getn(V.r.links)
	if V.i > n then return true end   -- v1.178: todos os passos clicados: so espera o pulo (sem repetir no log)
	for i = V.i, n do
		for _, l in ipairs(ofer) do
			if WBOT_LinkBate(V.r.links[i], l) then
				V.i, V.clicou = i + 1, WBOT_Agora()
				local esc = string.gsub(string.gsub(l, "&amp;", "&"), "^String:", "")
				local dlg = uiGetglobal("layWorld.frmDialogerEx")
				local ed = dlg and SAPI.GetChild(dlg, "edtdialogerTest")
				WBOT_Fila(function()
					if ed and layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink then
						pcall(layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink, ed, 0, esc)
					end
				end, WBOT_ESPERA_DIALOGO)
				if WBOT_Log then pcall(WBOT_Log, "FOLLOW repeat click " .. esc) end
				return true
			end
		end
	end
	if WBOT_Log then pcall(WBOT_Log, "FOLLOW repeat: step " .. V.i .. " (" .. tostring(V.r.links[V.i]) .. ") not in dialog; links: " .. table.concat(ofer, " | ")) end
	return false
end

-- ===== v2.33/v2.35 (pedidos do usuario): Stone City Return Charm e Guild Token pela tecla escolhida no painel Team.
-- Os dois levam a Stone City (item.dat oficial: Charm 1089 = Teleport(178,-516,1), 2 s, nao funciona em combate nem
-- dentro de cave (IsInDungeon=0); Token 4034 = Teleport(241,-478,1), so fora de combate, recarga 10 min). v2.35: o item
-- e mais um "teleporte" no plano de viagem: usa quando ir por Stone City (custo WBOT_FOLLOW_SC_CUSTO + o melhor caminho
-- de Stone City ate ele, com andar e as Transport Fay) sai pelo menos WBOT_FOLLOW_SC_GANHO mais barato que o melhor
-- caminho daqui. Vale com ele em Stone City e tambem em Moon Dragon Village, Jade City etc. (Stone City e o centro das
-- linhas). Antes de usar: para de andar e DESCE da montaria (montado o jogo nao usa: log da v2.33, o Charm nao levou);
-- depois de chegar: monta de novo (tecla do "Mount / key") e segue ele. Ordem: Token, depois Charm (v2.228); sem pulo em
-- WBOT_FOLLOW_SC_ESPERA s = o proximo; nenhum = WBOT_FOLLOW_SC_FALHOU s sem tentar. Em combate nao usa.
-- Seguindo um teleporte que ele clicou (F.tele.seguiu) ou repetindo os links dele num NPC (F.npcV) tambem nao.
WBOT_FOLLOW_SC_ESPERA = 15
WBOT_FOLLOW_SC_FALHOU = 120
WBOT_FOLLOW_SC_CUSTO = 60       -- custo do item no plano (como um teleporte: 2 s de uso + carregar)
WBOT_FOLLOW_SC_GANHO = 100      -- ir por Stone City tem de sair pelo menos isso mais barato
WBOT_FOLLOW_SC_MIN = 150        -- mais perto dele que isso (mesmo mapa) nem pensa no item
WBOT_FOLLOW_SC_DESCE = 3        -- s esperando descer da montaria (por aperto) antes de usar o item
-- v2.228 (pedido do usuario): em todo modo o Guild Token vem primeiro; o Return Charm so sem Token (nao marcado, sem
-- item, em recarga ou nao teleportou). 10o campo = ID do item: vale o item que esta de fato na tecla (Char11 com as teclas
-- trocadas: o "Guild Token" do F9 era o Return Charm)
WBOT_FOLLOW_SC_ITENS = {
	{"cbFollowCharm", "WBotFollowCharmOn", "ebFollowCharm", "WBotFollowCharm", "Stone City Return Charm", 1, 178, -516, true, 1089},
	{"cbFollowToken", "WBotFollowTokenOn", "ebFollowToken", "WBotFollowToken", "Guild Token", 1, 241, -478, false, 4034},
}

function WBOT_EmStoneCity(c, x, y)
	local z = WBOT_FollowZona(c, x, y)
	local nome = z and z[9]
	return nome ~= nil and string.sub(nome, 1, 10) == "Stone City"
end

function WBOT_FollowScTeclaCampo(it)
	local eb = WBOT_Filho(it[3])
	local t = eb and eb:getText()
	if type(t) ~= "string" or t == "" then t = WBOT_GetCfg(it[4]) end
	if type(t) ~= "string" then return nil end
	t = string.upper(string.gsub(t, "%s", ""))
	if t == "" then return nil end
	return t
end

-- ID do item no botao dessa tecla (nil = sem botao / vazio)
function WBOT_FollowScItemTecla(tecla)
	local bt = tecla and WBOT_BotaoDaTecla(tecla)
	if bt == nil then return nil end
	local ok, cid = pcall(function() return bt:Get(EV_UI_SHORTCUT_CLASSID_KEY) end)
	cid = ok and tonumber(cid or 0) or 0
	if cid == 0 then return nil end
	return cid
end

-- tecla do item (caixa marcada): a do campo dele, ou a do outro campo se o item esta la
function WBOT_FollowScTecla(it)
	if WBOT_GetCfg(it[2]) ~= "1" then return nil end
	local minha = WBOT_FollowScTeclaCampo(it)
	local naMinha = WBOT_FollowScItemTecla(minha)
	if naMinha == it[10] then return minha end
	for _, o in ipairs(WBOT_FOLLOW_SC_ITENS) do
		if o ~= it then
			local t = WBOT_FollowScTeclaCampo(o)
			if WBOT_FollowScItemTecla(t) == it[10] then
				WBOT.scTrocaLog = WBOT.scTrocaLog or {}
				if WBOT_Log and WBOT.scTrocaLog[it[5]] ~= t then
					WBOT.scTrocaLog[it[5]] = t
					pcall(WBOT_Log, string.format("FOLLOW Stone City: %s is on key %s (keys swapped in the Team tab), using it", it[5], t))
				end
				return t
			end
			if naMinha == o[10] then return nil end      -- na minha tecla esta o outro item
		end
	end
	return minha
end

-- custo do melhor caminho (andar ou com teleportes de estacao) de (c,x,y) ate (tc,tx,ty); 99999 = nao da
function WBOT_FollowCusto(c, x, y, tc, tx, ty, lv, ruim, agora)
	local ok, p = pcall(WBOT_FollowPlano, c, x, y, tc, tx, ty, lv, ruim or {}, agora)
	if ok and p then return p.custo end
	if c == tc then
		if WBOT.viagemTerreno or (WBOT.viagemQuest and WBOT_TerrVale(c)) then return (WBOT_DistAndando(c, x, y, tx, ty)) end   -- v2.226, v3.17
		return math.sqrt((x - tx) * (x - tx) + (y - ty) * (y - ty))
	end
	if WBOT_FollowEhCave(c) or WBOT_FollowEhCave(tc) then return 99999 end
	return WBOT_FOLLOW_K_MAPA
end

-- itens disponiveis agora (marcados, com tecla e botao na barra, e que valem aqui)
function WBOT_FollowScItens(c)
	local lst = {}
	local gq = WBOT_Agora() < (WBOT.gqToken or 0)   -- v2.223: indo a Guild Demesne (mesmo com a caixa desmarcada / modo economico)
	local token, charm = WBOT_FOLLOW_SC_ITENS[2], WBOT_FOLLOW_SC_ITENS[1]
	-- Token: pela tecla ou direto da bolsa, fora da recarga
	local function botao(it)
		local t = WBOT_FollowScTecla(it)
		return t and WBOT_BotaoDaTecla(t) or nil
	end
	local r = WBOT_Recarga(botao(token))
	if r == nil and (gq or WBOT_GetCfg(token[2]) == "1") then
		local _, oid = WBOT_AcharItem(WBOT_GQ_TOKEN)
		if oid then r = uiItemGetBagItemMaskValueByObjectId and uiItemGetBagItemMaskValueByObjectId(oid) or 0 end
	end
	if r and r <= 0 then table.insert(lst, 2) end
	-- Charm: nao funciona dentro de cave
	if not (charm[9] and WBOT_FollowEhCave(c)) and not (gq and WBOT_EcoLigado())
			and WBOT_Recarga(botao(charm)) ~= nil then
		table.insert(lst, 1)
	end
	return lst
end

WBOT_FOLLOW_SAIDA_PERTO = 60     -- NPC de saida da cave a essa distancia
WBOT_FOLLOW_SAIDA_FORA = 150     -- e ele a essa distancia da porta, do lado de fora
function WBOT_FollowSaidaPerto(c, x, y, m)
	local e = WBOT_CAVES and WBOT_CAVES[c] and WBOT_CAVES[c][1]
	if e == nil or m.c ~= e[4] or m.x == nil then return false end
	if math.sqrt((m.x - e[5]) * (m.x - e[5]) + (m.y - e[6]) * (m.y - e[6])) > WBOT_FOLLOW_SAIDA_FORA then return false end
	for _, s in ipairs((WBOT_CAVES_SAIDA and WBOT_CAVES_SAIDA[c]) or {}) do
		if WBOT_SaidaServe(c, s[1], s[3], s[4]) and math.sqrt((x - s[3]) * (x - s[3]) + (y - s[4]) * (y - s[4])) <= WBOT_FOLLOW_SAIDA_PERTO then return true end
	end
	return false
end

-- vale ir por Stone City com o item? (texto do motivo ou nil)
function WBOT_FollowScVale(agora, F, m, c, x, y, dist)
	if m.c == nil or m.x == nil or c == nil then return nil end
	if c == m.c and dist <= WBOT_FOLLOW_SC_MIN then return nil end
	-- v2.244 (log 16:21:27: ele saiu pela porta e quem segue, a 3 do NPC de saida, gastou o Guild Token e voltou andando de
	-- Stone City): saida da cave aqui do lado e ele logo do lado de fora = sai pela porta
	if c ~= m.c and WBOT_FollowSaidaPerto(c, x, y, m) then return nil end
	if WBOT_EmStoneCity(c, x, y) then return nil end              -- ja estou em Stone City: anda/teleporta daqui
	local tc, tx, ty = m.c, m.x, m.y
	if c ~= m.c and WBOT_FollowEhCave(m.c) then                  -- ele numa cave: o destino e a entrada
		local cave = WBOT_CAVES and WBOT_CAVES[m.c] and WBOT_CAVES[m.c][1]
		if cave == nil then return nil end
		tc, tx, ty = cave[4], cave[5], cave[6]
	end
	if WBOT_EcoAnda(c, tc, agora) and agora >= (WBOT.gqToken or 0) then return nil end   -- v2.220
	local lv = WBOT_MeuNivel()
	local daqui = WBOT_FollowCusto(c, x, y, tc, tx, ty, lv, F.ruim, agora)
	local deSC = WBOT_FOLLOW_SC_CUSTO + WBOT_FollowCusto(1, 178, -516, tc, tx, ty, lv, F.ruim, agora)
	if deSC + WBOT_FOLLOW_SC_GANHO < daqui then
		return string.format("from here %d, via Stone City %d", math.floor(math.min(daqui, 99999)), math.floor(deSC))
	end
	return nil
end

-- v2.36 (teste do usuario: o Charm nunca saia): o uso do item leva WBOT_FOLLOW_SC_USO s (Charm: 2 s, item.dat) e
-- qualquer movimento corta. Na v2.33-2.35 o bot mandava "andar ate onde estou" (coordenada arredondada) no mesmo instante
-- do aperto: o personagem andava ~1 e o uso era cortado (log do Char2: -335,-298 -> -334,-297). Agora: (1) desce da
-- montaria; (2) se esta andando, um unico pedido de parar e espera ficar PARADO WBOT_FOLLOW_SC_PARADO s; (3) aperta e,
-- durante o uso e a carga, nao manda nada (sem andar, sem pocao: WBOT.usandoItemAte); (4) se o personagem se mexer
-- durante o uso (sem pular), espera parar e aperta de novo (ate WBOT_FOLLOW_SC_VEZES por item).
WBOT_FOLLOW_SC_PARADO = 1.0     -- s parado (a pe) antes de apertar
WBOT_FOLLOW_SC_USO = 3          -- s de uso (Charm 2 s + folga): nao mexe em nada
WBOT_FOLLOW_SC_VEZES = 2        -- apertos por item (o 2o so se o uso foi cortado por movimento)

-- true = cuidando disso (o Follow para aqui)
function WBOT_FollowStoneCity(agora, F, m, c, x, y, dist)
	local V = F.volta
	-- parado? (posicao igual desde o tick anterior)
	if V then
		if V.px == nil or math.abs(x - V.px) + math.abs(y - V.py) > 0.2 or c ~= V.pc then
			V.paradoDesde, V.movendo = agora, true
		end
		V.pc, V.px, V.py = c, x, y
	end
	if V and V.ate then
		if c ~= V.c or math.abs(x - V.x) + math.abs(y - V.y) > WBOT_FOLLOW_PULO then   -- pulei
			if WBOT_Log then pcall(WBOT_Log, "FOLLOW Stone City: " .. V.nome .. " ok, now at " .. tostring(c) .. " " ..
				math.floor(x) .. "," .. math.floor(y)) end
			F.volta, WBOT.usandoItemAte = nil, nil
			F.tele, F.plano, F.ap, F.preso, F.dest, F.cr, F.planoProx = nil, nil, nil, nil, nil, nil, 0
			F.montarAte = agora + 12                    -- monta de novo e vai atras dele
			return false
		end
		local mexeu = math.abs(x - V.x) + math.abs(y - V.y) > 0.5
		if agora < (WBOT.hpCaiuAte or 0) then           -- apanhando: o golpe cortou e nao adianta repetir agora
			if WBOT_Log then pcall(WBOT_Log, "FOLLOW Stone City: attacked while using " .. V.nome) end
			F.volta, WBOT.usandoItemAte = nil, nil
			F.scProx = agora + WBOT_FOLLOW_PLANO
			return false
		end
		if mexeu and agora < V.usoAte + 1 then          -- mexeu durante o uso: cortou; espera parar e aperta de novo
			if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW Stone City: moved while using %s (%d,%d -> %d,%d), again",
				V.nome, math.floor(V.x), math.floor(V.y), math.floor(x), math.floor(y))) end
			V.ate, WBOT.usandoItemAte = nil, nil
			if (V.vezes or 0) >= WBOT_FOLLOW_SC_VEZES then V.i, V.vezes = V.i + 1, 0 end
		elseif agora < V.ate then
			WBOT_FollowSt(string.format("Follow: using %s (key %s), %d s", V.nome, V.tecla, math.ceil(V.ate - agora)))
			return true
		else
			if WBOT_Log then pcall(WBOT_Log, "FOLLOW Stone City: " .. V.nome .. " did not teleport") end
			V.i, V.ate, V.vezes, WBOT.usandoItemAte = V.i + 1, nil, 0, nil
		end
	end
	if V == nil then
		if agora < (F.voltaFalhou or 0) then return false end
		if agora < (WBOT.hpCaiuAte or 0) or WBOT_EmBatalha(agora) then return false end
		if (F.tele and F.tele.seguiu) or F.npcV then return false end
		if agora < (F.scProx or 0) then return false end
		F.scProx = agora + WBOT_FOLLOW_PLANO
		local itens = WBOT_FollowScItens(c)
		if itens[1] == nil then return false end
		local motivo = WBOT_FollowScVale(agora, F, m, c, x, y, dist)
		if motivo == nil then return false end
		V = {i = 1, itens = itens, c = c, x = x, y = y, pc = c, px = x, py = y, paradoDesde = agora}
		F.volta = V
		F.tele, F.plano = nil, nil
		WBOT_IrFim()
		if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW Stone City: %s at %d %d,%d, %s: using the item",
			m.nome, m.c, math.floor(m.x), math.floor(m.y), motivo)) end
	end
	if agora < (WBOT.hpCaiuAte or 0) then F.volta = nil return false end
	-- 1) desce da montaria (montado o jogo nao usa)
	if WBOT_Montado() then
		local mt = WBOT_MontaTecla()
		if mt and (V.desceN or 0) < 3 then
			if agora >= (V.desceAte or 0) then
				WBOT.followMontadoAte = 0
				WBOT_ApertarMontaria(mt)
				V.desceN, V.desceAte = (V.desceN or 0) + 1, agora + WBOT_FOLLOW_SC_DESCE
				if WBOT_Log then pcall(WBOT_Log, "FOLLOW Stone City: dismounting to use the item") end
			end
			WBOT_FollowSt("Follow: dismounting to use the item")
			return true
		end
	end
	-- 2) parado: andando = um pedido de parar (onde estou) e espera ficar quieto
	if agora - (V.paradoDesde or agora) < WBOT_FOLLOW_SC_PARADO then
		if V.movendo and not V.parou then
			V.parou = true
			pcall(WBOT_Andar, "follow:item", c, x, y)
		end
		WBOT_FollowSt("Follow: stopping to use the item")
		return true
	end
	-- 3) aperta o item (Token, depois Charm) e espera o pulo sem mexer em nada
	while V.i <= table.getn(V.itens) do
		local it = WBOT_FOLLOW_SC_ITENS[V.itens[V.i]]
		local tecla = WBOT_FollowScTecla(it)
		if tecla and WBOT_Recarga(WBOT_BotaoDaTecla(tecla)) == nil then tecla = nil end   -- sem botao / botao vazio
		local oidT
		if tecla == nil and V.itens[V.i] == 2 then   -- v2.223: sem tecla: direto da bolsa (v2.228: em todo modo)
			local _
			_, oidT = WBOT_AcharItem(WBOT_GQ_TOKEN)
			if oidT then tecla = "bag" end
		end
		if tecla then
			local usou
			if oidT then
				usou = pcall(function() Local_Item_UseItemDispatcher:Use(oidT) end)
			else
				usou = WBOT_ApertarMontaria(tecla)
			end
			if usou then
				V.vezes = (V.vezes or 0) + 1
				V.tecla, V.nome = tecla, it[5]
				V.ate, V.usoAte = agora + WBOT_FOLLOW_SC_ESPERA, agora + WBOT_FOLLOW_SC_USO
				V.c, V.x, V.y, V.parou, V.movendo = c, x, y, nil, nil
				WBOT.usandoItemAte = V.ate
				if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW Stone City: using %s (key %s) at %d,%d, try %d",
					it[5], tecla, math.floor(x), math.floor(y), V.vezes)) end
				WBOT_FollowSt("Follow: using " .. it[5])
				return true
			end
			if WBOT_Log then pcall(WBOT_Log, "FOLLOW Stone City: no shortcut button with key " .. tecla .. " (" .. it[5] .. ")") end
		end
		V.i, V.vezes = V.i + 1, 0
	end
	F.volta, F.voltaFalhou, WBOT.usandoItemAte = nil, agora + WBOT_FOLLOW_SC_FALHOU, nil
	return false
end

-- depois do item: monta de novo (tecla do "Mount / key") para ir atras dele. true = parado montando
function WBOT_FollowScMontar(agora, F)
	if F.montarAte == nil then return false end
	if agora > F.montarAte or WBOT_Montado() then F.montarAte, F.montarN = nil, nil return false end
	local mt = WBOT_MontaTecla()
	if mt == nil or agora < (WBOT.hpCaiuAte or 0) then F.montarAte = nil return false end
	if agora >= (F.montarProx or 0) then
		if (F.montarN or 0) >= 3 then F.montarAte = nil return false end
		F.montarN, F.montarProx = (F.montarN or 0) + 1, agora + WBOT_MontaEspera()
		WBOT_ApertarMontaria(mt)
		if WBOT_Log then pcall(WBOT_Log, "FOLLOW Stone City: mounting to go after him") end
	end
	WBOT.followMontadoAte = agora + 1.5
	WBOT_FollowSt("Follow: mounting")
	return true
end

function WBOT_FollowScClique(self, n)
	WBOT_SetCfg(WBOT_FOLLOW_SC_ITENS[n][2], (self:getChecked() == true) and "1" or "0")
	if WBOT.follow then WBOT.follow.volta, WBOT.follow.voltaFalhou = nil, nil end
	WBOT_FollowCarregar()
end

-- v2.157 (log do time do Char30 na cave, usuario: "o time tem que defender o time, mas pos batalha ele abre fogo contra
-- novos mobs que nem em batalha estao"): o "apanhando" (HP caindo) valia WBOT_Q_ATACADO (4 s) e seguia valendo
-- depois que o mob morria; a defesa dava TAB ("nearest enemy") e puxava o mob parado mais perto, que batia em outro
-- colega, que puxava outro. Agora: (1) apanhando de verdade = a ultima pancada veio DEPOIS da ultima morte e ha menos
-- de WBOT_FOLLOW_PANCADA s (vale para mim e para o campo 12 do arquivo; a defesa so dispara com pancada fresca);
-- (2) o arquivo so anuncia como alvo de luta um mob ja ferido (mob parado selecionado pelo TAB nao conta); (3) o
-- filtro do 90_tick solta mob com a vida cheia depois da luta (followSoAlvo) e no TAB do "in battle (nearest enemy)".
WBOT_FOLLOW_PANCADA = 2.5      -- s: pancada recente (depois da ultima morte) = estou apanhando
WBOT_FOLLOW_SO_LUTA_IGNORA = 6 -- s ignorando um mob parado que o TAB pegou na defesa

-- v2.157: mob vivo selecionado com a vida cheia (TAB de antes, nao esta em combate) = solta. Fora de luta e no inicio de
-- cada defesa: senao, ao apanhar, a caca atacava esse mob parado em vez de procurar quem bate.
function WBOT_FollowSoltaParado(agora, motivo)
	local id, nome, _, _, _, _, _, _, hp, maxhp = WBOT_AlvoInfo()
	hp, maxhp = tonumber(hp), tonumber(maxhp)
	if id == nil or id == 0 or hp == nil or hp <= 0 or maxhp == nil or maxhp <= 0 or hp < maxhp then return false end
	if WBOT_IdAmigo(id) or WBOT_AlvoProtegido(agora, WBOT_PRIO_ACAO) then return false end
	pcall(WBOT_AlvoSet, 0)
	WBOT.alvoId, WBOT.alvoHp = nil, nil
	if WBOT_Log and agora >= (WBOT.soltaLog or 0) then
		WBOT.soltaLog = agora + 5
		pcall(WBOT_Log, "FOLLOW drop selected " .. tostring(nome) .. " (full HP, " .. tostring(motivo) .. ")")
	end
	return true
end

-- inicio de um episodio de defesa (nada de defesa no ultimo 1 s): solta o mob parado selecionado
function WBOT_FollowDefesaInicio(agora)
	if agora - (WBOT.followDefT or -999) > 1 then pcall(WBOT_FollowSoltaParado, agora, "new defense") end
	WBOT.followDefT = agora
end

-- v2.206: colega com o WBOT apanhando ha WBOT_FOLLOW_DEF_ESPERA s sem dizer qual mob (nao revidou)?
WBOT_FOLLOW_DEF_ESPERA = 4
function WBOT_FollowSemRevide(agora, F, nome)
	F.semRev = F.semRev or {}
	local v = F.semRev[nome]
	if v == nil or agora - v.ult > 3 then
		v = {desde = agora}
		F.semRev[nome] = v
	end
	v.ult = agora
	return agora - v.desde >= WBOT_FOLLOW_DEF_ESPERA
end

function WBOT_FollowApanhando(agora)
	local t = WBOT.hpCaiuT
	if t == nil or agora - t >= WBOT_FOLLOW_PANCADA then return false end
	if WBOT.ultMorte and t <= WBOT.ultMorte then return false end
	return true
end

-- o TAB da defesa so pode pegar mob em combate (o tick chama com o alvo selecionado vivo)
function WBOT_FollowSoLutaOk(agora, id, hp, maxhp, nome)
	local FL = WBOT.followSoLuta
	if FL == nil or agora >= FL.ate then return true end
	if FL.id and id == FL.id then return true end
	-- v2.202: mob que so ataca se for atacado (WBOT_PASSIVOS): a defesa pelo TAB nao pega, nem ferido
	if WBOT_MobPassivo(nome) then return false end
	if WBOT_FollowApanhando(agora) then return true end
	if hp and maxhp and maxhp > 0 and hp < maxhp then return true end
	if maxhp == nil then return true end   -- client sem vida maxima: nao filtra
	return false
end

-- true = o tick para aqui (seguindo / esperando); false = a caca normal ataca (WBOT.ini = minha posicao)
-- v2.142: colega do time apanhando perto de mim (campo de visao): {nome, inimigo (id ou nil), d} do mais perto
WBOT_FOLLOW_DEFESA = 35        -- distancia (campo de visao) para defender um colega
WBOT_FOLLOW_DEFESA_HP = 2.5    -- s depois do HP de um colega sem WBOT cair = ainda apanhando (v2.157: era 4)
-- v2.216 (pedido do usuario): secao Follow, "Defend team members" (WBotFollowDef, ligada se nunca mexida) e "Only when
-- his HP is below [N] %" (WBotFollowDefHpOn + WBotFollowDefHp, padrao 60). A % e da vida de quem esta apanhando;
-- comecou a defender = vai ate a briga dele acabar (a cura subir a vida acima da % nao faz largar no meio).
WBOT_FOLLOW_DEF_FICA = 5       -- s depois da ultima pancada nele = a briga acabou (a % vale de novo)
function WBOT_FollowDefLigado()
	return WBOT_GetCfg("WBotFollowDef") ~= "0"
end

function WBOT_FollowDefPct()   -- nil = defende com qualquer vida
	if WBOT_GetCfg("WBotFollowDefHpOn") ~= "1" then return nil end
	local eb = WBOT_Filho("ebFollowDefHp")
	local v = eb and tonumber(eb:getText() or "")
	if v == nil then v = tonumber(WBOT_GetCfg("WBotFollowDefHp") or "") end
	return v or 60
end

-- posso defender esse membro agora? (so chamada com ele apanhando)
function WBOT_FollowDefPode(agora, nome, hp, maxhp)
	if not WBOT_FollowDefLigado() then return false end
	local pct = WBOT_FollowDefPct()
	if pct == nil then return true end
	WBOT.followDefLib = WBOT.followDefLib or {}
	local lib = WBOT.followDefLib
	hp, maxhp = tonumber(hp), tonumber(maxhp)
	local ja = lib[nome] ~= nil and agora - lib[nome] <= WBOT_FOLLOW_DEF_FICA
	if ja or hp == nil or maxhp == nil or maxhp <= 0 or hp * 100 < pct * maxhp then
		if not ja and hp and maxhp and maxhp > 0 and WBOT_Log then
			pcall(WBOT_Log, string.format("FOLLOW %s HP %d%% below %d%%: defending", nome, math.floor(hp * 100 / maxhp), pct))
		end
		lib[nome] = agora
		return true
	end
	return false
end

function WBOT_FollowDefClique(self, chave)
	WBOT_SetCfg(chave, (self:getChecked() == true) and "1" or "0")
	WBOT.followDefLib = nil
	WBOT_FollowCarregar()
end

function WBOT_FollowDefesa(agora, c, x, y)
	if uiTeamGetMemberInfo == nil or c == nil or x == nil then return nil end
	if not WBOT_FollowDefLigado() then return nil end
	WBOT.timeHpVisto = WBOT.timeHpVisto or {}
	local me = WBOT_CfgNome()
	local melhor
	for i = 1, 4 do
		local ok, _, _, _, _, online, _, nome, _, _, hp, maxhp = pcall(uiTeamGetMemberInfo, i)
		nome = (ok and nome ~= nil) and tostring(nome) or ""
		if nome ~= "" and nome ~= me and online and not WBOT_MembroFora(agora, nome) then
			local luta, pos, _, _, _, ap = WBOT_FollowLerLuta(agora, nome)
			local mc, mx, my, atacado, inimigo
			hp = tonumber(hp)
			local v = WBOT.timeHpVisto[nome] or {}
			if hp and v.hp and hp < v.hp then v.caiu = agora end
			v.hp = hp
			WBOT.timeHpVisto[nome] = v
			if pos then
				mc, mx, my = pos[1], pos[2], pos[3]
				atacado = ap == true
				inimigo = WBOT_AlvoDeOutro(luta)
			else
				atacado = agora - (v.caiu or -999) < WBOT_FOLLOW_DEFESA_HP
				if atacado then mc, mx, my = WBOT_FayPosMembro(agora, {nome = nome}) end
			end
			if atacado and mc == c and mx then
				local d = math.sqrt((mx - x) * (mx - x) + (my - y) * (my - y))
				if d <= WBOT_FOLLOW_DEFESA and WBOT_FollowDefPode(agora, nome, hp, maxhp) and (melhor == nil or d < melhor.d) then
					melhor = {nome = nome, inimigo = inimigo, d = d, arq = pos ~= nil}
				end
			end
		end
	end
	return melhor
end

-- v2.225: o Follow guarda a POSICAO no time (First..Fourth). Quando o seguido cai, a lideranca passa a outro, a lista
-- muda e quem seguia o Char30 passou a seguir o Char18 (22/12 17:16). Agora fica na mesma PESSOA: mudou de posicao = a
-- escolha acompanha; saiu do time = espera ele voltar (WBOT_FOLLOW_PERDIDO s) antes de aceitar quem ficou no lugar.
-- Clicar em First..Fourth escolhe de novo (WBOT_FollowAlvoClique zera).
WBOT_FOLLOW_PERDIDO = 900
function WBOT_FollowFixar(agora)
	local n = WBOT_FollowAlvoN()
	if n == nil or uiTeamGetMemberInfo == nil then return nil end
	local P = WBOT.followPessoa
	local nomes, algum = {}, false
	for i = 1, 4 do
		local ok, _, _, _, _, _, _, nome = pcall(uiTeamGetMemberInfo, i)
		if ok and nome ~= nil and tostring(nome) ~= "" then nomes[i], algum = tostring(nome), true end
	end
	if not algum then return nil end         -- sem time (reset da cave): nao esquece quem eu sigo
	if P == nil then
		if nomes[n] then WBOT.followPessoa = {nome = nomes[n]} end
		return nil
	end
	if nomes[n] == P.nome then P.sumiu = nil; return nil end
	for i = 1, 4 do
		if nomes[i] == P.nome then
			P.sumiu = nil
			WBOT_SetCfg("WBotFollowAlvo", tostring(i))
			WBOT_FollowCarregar()
			if WBOT_Log then pcall(WBOT_Log, "FOLLOW " .. P.nome .. " is now team member " .. i .. " (was " .. n .. "): still following him") end
			return nil
		end
	end
	if P.sumiu == nil then
		P.sumiu = agora
		if WBOT_Log then pcall(WBOT_Log, "FOLLOW " .. P.nome .. " left the team: waiting for him to come back") end
	end
	if agora - P.sumiu > WBOT_FOLLOW_PERDIDO then
		WBOT.followPessoa = nil
		return nil
	end
	return P.nome
end

function WBOT_Follow(agora)
	if not WBOT_FollowLigado() then return false end
	local okF, espera = pcall(WBOT_FollowFixar, agora)
	if okF and espera then
		if agora < (WBOT.hpCaiuAte or 0) then return false end    -- apanhando: a caca normal se defende
		WBOT_FollowSt("Follow: waiting for " .. espera .. " to come back")
		return true
	end
	local n = WBOT_FollowAlvoN()
	if n == nil then
		WBOT_FollowSt("Follow: choose who (Team panel)")
		return true
	end
	local m = WBOT_FollowMembro(n)
	if m == nil then
		WBOT_FollowSt("Follow: no team member " .. n)
		return true
	end
	local F = WBOT.follow
	if F == nil or F.nome ~= m.nome then
		F = {nome = m.nome}
		WBOT.follow = F
	end
	if m.hp and F.hp and m.hp < F.hp then F.hpCaiu = agora end
	F.hp = m.hp
	-- v2.223: o seguido esta pegando/entregando a quest de guilda: faco a minha parte (com o meu Guild Token)
	local okG, rG = pcall(WBOT_GqSeguidor, agora, F, m.nome)
	if not okG and WBOT_Log then pcall(WBOT_Log, "FOLLOW guild quest error: " .. tostring(rG)) end
	if okG and rG then return true end
	WBOT.followDist, WBOT.followDistT = nil, nil   -- v2.105: distancia ao seguido (a Fay nao segura o Follow longe dele)
	local inimigo, posArq, teleArq, montArq, _, apanhaArq, sitArq, _, bolsaArq, _, areaArq = WBOT_FollowLerLuta(agora, m.nome)
	if montArq ~= nil then m.montado = montArq end   -- v1.172: o arquivo vale mais que a lista de buffs do time
	if posArq then m.c, m.x, m.y = posArq[1], posArq[2], posArq[3] end   -- v1.163: posicao do arquivo vale mais
	if posArq then pcall(WBOT_FollowTrilhaAdd, agora, F, m) end   -- v2.206: trilha dele (seguir na cave)
	if inimigo ~= nil and inimigo ~= 0 then WBOT.lutaTime = {id = inimigo, ate = agora + 0.6} end   -- v2.228
	local emLuta = (inimigo ~= nil and inimigo ~= 0) or agora - (F.hpCaiu or -999) < WBOT_FOLLOW_LUTA
	if emLuta then
		if F.lutaDesde == nil then F.lutaDesde = agora end
	else
		F.lutaDesde = nil
	end
	local c, x, y = WBOT_Posicao()
	-- v1.163: na cave, sem arquivo, a posicao do time aponta para outro mapa (errada): nao anda
	if posArq == nil and m.c and c and m.c ~= c and WBOT_FollowNaCave(c) then m.x, m.c, m.semPos = nil, nil, true end
	local dist = 99999
	if c and m.c and c == m.c then dist = math.sqrt((x - m.x) * (x - m.x) + (y - m.y) * (y - m.y)) end
	WBOT.followDist, WBOT.followDistT = dist, agora
	pcall(WBOT_FollowBolsa, agora, F, m, dist, bolsaArq)   -- v2.135
	-- v1.167: ele estava do meu lado e "pulou" (outro mapa ou mais de WBOT_FOLLOW_PULO de uma vez) = pegou um
	-- teleporte: uso a mesma linha (estacao perto de onde ele estava -> estacao perto de onde ele apareceu). Sem linha
	-- conhecida (ou eu nao estava perto) = planeja de novo na hora (o plano escolhe teleporte ou andar).
	-- v1.171: ele CLICOU num teleporte (campos 6-8 do arquivo dele) e eu estava do lado: vou para a mesma estacao ja
	if posArq and not emLuta then              -- v3.13: ele esta na porta de uma cave pedindo para entrar
		local okE, rE = pcall(WBOT_FollowEntraJunto, agora, F, m, c, x, y, dist)
		if not okE and WBOT_Log and WBOT.entraErro ~= rE then WBOT.entraErro = rE; pcall(WBOT_Log, "FOLLOW enter error: " .. tostring(rE)) end
		if okE and rE ~= nil then
			pcall(WBOT_LinkSeguir, agora, F, m, c, x, y, dist)
			F.linkPend, F.npcV = nil, nil
			if m.x then F.ultPos = {m.c, m.x, m.y} end
			return rE
		end
	end
	if posArq and teleArq == nil and F.teleSeqVisto == nil then F.teleSeqVisto = 0 end   -- arquivo sem teleporte ainda
	if teleArq then
		if F.teleSeqVisto == nil then
			F.teleSeqVisto = teleArq[1]          -- 1a leitura: so guarda (pode ser de antes)
		elseif F.teleSeqVisto ~= teleArq[1] then
			F.teleSeqVisto = teleArq[1]
			local e = WBOT_ESTACOES and WBOT_ESTACOES[teleArq[2]]
			local perto = e and c == e[1] and math.abs(x - e[2]) + math.abs(y - e[3]) <= 60
			if perto and (agora <= (F.pertoAte or 0) or dist <= WBOT_FOLLOW_JUNTO) then
				if not (F.tele and F.tele.para == teleArq[3]) then
					F.tele, F.plano = {de = teleArq[2], para = teleArq[3], ini = agora, seguiu = true}, nil
					F.ap, F.preso, F.dest = nil, nil, nil
					WBOT_IrFim()
				end
				if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW %s clicked teleport %d->%d: going too", m.nome, teleArq[2], teleArq[3])) end
			elseif F.tele and F.tele.para ~= teleArq[3] then
				WBOT_FollowTeleFila(F, teleArq[2], teleArq[3], c, x, y, m.nome)   -- v2.254
			end
		end
	end
	-- v1.173: links que ele clicou em qualquer NPC
	pcall(WBOT_LinkSeguir, agora, F, m, c, x, y, dist)
	if F.linkPend then
		if F.linkPend.viagem then
			WBOT_LinkComecar(agora, F, "travel link")
		elseif agora - F.linkPend.t > WBOT_LINK_ESPERA then
			F.linkPend = nil
		end
	end
	if m.x and m.c then
		local u = F.ultPos
		local pulou = u and (u[1] ~= m.c or math.abs(u[2] - m.x) + math.abs(u[3] - m.y) > WBOT_FOLLOW_PULO)
		if pulou and F.linkPend then                -- v1.173: clicou num NPC e pulou: repito os links dele
			WBOT_LinkComecar(agora, F, "he moved")
			F.ultPos = {m.c, m.x, m.y}
			pulou = false
		elseif pulou and F.npcV then                -- ja repetindo: o pulo dele nao muda nada
			F.ultPos = {m.c, m.x, m.y}
			pulou = false
		end
		if pulou then
			local l = agora <= (F.pertoAte or 0) and WBOT_FollowLinhaPulo(u, {m.c, m.x, m.y}) or nil
			if l and F.tele and F.tele.para == l[2] then
				-- ja indo pela mesma linha (clique dele visto antes): segue
			elseif l and WBOT_FollowTeleFila(F, l[1], l[2], c, x, y, m.nome) then
				-- v2.254: segundo teleporte dele: faco depois do que ja estou indo pegar
			elseif l then
				F.tele, F.plano = {de = l[1], para = l[2], ini = agora, seguiu = true}, nil
				if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW %s took teleport %d->%d: same", m.nome, l[1], l[2])) end
			else
				F.tele, F.plano, F.planoProx = nil, nil, 0
				if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW %s jumped (no line found, lv %d, near %s): new plan",
					m.nome, WBOT_MeuNivel(), tostring(agora <= (F.pertoAte or 0)))) end
			end
			F.ap, F.preso, F.dest = nil, nil, nil
			F.scProx = 0                     -- v2.35: ele pulou: ve na hora se vale o item para Stone City
			WBOT_IrFim()
		end
		F.ultPos = {m.c, m.x, m.y}
		if dist <= WBOT_FOLLOW_JUNTO then F.pertoAte = agora + 5 end
		if agora >= (F.logPos or 0) and WBOT_Log then   -- v1.169: a cada 5 s, onde ele esta e de onde veio a posicao
			F.logPos = agora + 5
			pcall(WBOT_Log, string.format("FOLLOW %s at %d %d,%d (%s) me %s %d,%d dist %d tele=%s", m.nome, m.c, math.floor(m.x),
				math.floor(m.y), posArq and "file" or "team map", tostring(c), math.floor(x or 0), math.floor(y or 0),
				math.floor(math.min(dist, 99999)), F.tele and (F.tele.de .. "->" .. F.tele.para) or "-"))
		end
	end
	-- v2.33: ele foi para Stone City e estou longe: Return Charm / Guild Token pela tecla
	local okSc, rSc = pcall(WBOT_FollowStoneCity, agora, F, m, c, x, y, dist)
	if okSc and rSc then return true end
	local okMo, rMo = pcall(WBOT_FollowScMontar, agora, F)   -- v2.35: chegou pelo item: monta e vai
	if okMo and rMo then return true end
	-- v2.158 (pedido do usuario; Happiness Hall: o Fa-Yuan tem area de 5 em volta dele e do tank e as Fays ficavam a 0-4
	-- do tank atacando o alvo do lider: o time todo morria junto): Fay no Follow nao ataca; em luta fica numa faixa
	-- segura do seguido (o tank), fora da area do boss e ao alcance da cura (WBOT_FaySegura, 12_fay)
	-- v2.159 (usuario: "as fadas nao atacam mais"): so fica na faixa sem atacar quando o alvo da luta tem area
	-- conhecida (WBOT_BOSS_AREA, campo 18 do arquivo do seguido); mob comum = a Fay ataca como antes
	local fayFollow = WBOT_FayLigada and WBOT_FayLigada() and (areaArq or 0) > 0
	local function fayOuCaca()
		if m.x and m.c then
			WBOT.fayAreaTank = {area = areaArq or 0, ate = agora + 3}
			local okF, rF = pcall(WBOT_FaySegura, agora, m.c, m.x, m.y, areaArq or 0, m.nome)
			if not okF and WBOT_Log then pcall(WBOT_Log, "FAY safe error: " .. tostring(rF)) end
			-- v2.228 (usuario: "ela fica parada enquanto poderia voltar a bater no boss"): na faixa segura bate no alvo do
			-- tank com as skills (alcance 15, igual a cura); sem ataque normal, que anda ate o mob
			if okF and rF == "faixa" and inimigo and inimigo ~= 0 and not WBOT_FaySemSkills()
					and WBOT_AlvoPedir(agora, "time:follow", WBOT_PRIO_TIME, inimigo, 1.5, "fay " .. m.nome) then
				local dA = WBOT_AlvoDist()
				if dA == nil or dA <= WBOT_FAY_ATAQUE then
					if WBOT_Montado() then WBOT.followMontadoAte = 0; WBOT_Desmontar(agora) return true end
					WBOT.rangeDentro, WBOT.rangeAte = true, agora + 0.6
					WBOT_Estado("Fay: attacking from a safe distance")
					WBOT_Atacar(agora)
				end
			end
		end
		return true
	end
	local function cacaAqui()
		WBOT.followAte = agora + 1
		if c then WBOT.ini = {c, x, y} end
		WBOT.voltando, WBOT.voltaLuta, WBOT.voltaAposMorte = false, false, false
		return false
	end
	-- v2.142 (pedido do usuario: "nao atacar se o seguido nao atacar, mas qualquer membro do time tem que defender
	-- quem esta sendo atacado perto, no campo de visao"): colega do time (o seguido ou outro) apanhando a ate
	-- WBOT_FOLLOW_DEFESA de mim = luto ali: com o WBOT dele, o alvo dele; sem, a caca da TAB perto
	local okDf, def = pcall(WBOT_FollowDefesa, agora, c, x, y)
	-- v2.206 (usuario na HH: "ninguem mandou atacar os mobs"): colega com o WBOT apanhando sem dizer qual mob (o arquivo
	-- so anuncia o alvo ja ferido) = nao dou TAB no mob mais perto (puxava grupo parado); sigo normal e ajudo quando o
	-- arquivo dele disser o mob. Quem bate em MIM continua sendo atacado (a caca, apanhando).
	-- Espera WBOT_FOLLOW_DEF_ESPERA s para ele revidar (ai o arquivo dele diz o mob e todos atacam o mesmo); so se ele
	-- continuar apanhando sem revidar (parado, Fay) e que procuro o mob mais perto.
	if okDf and def and def.arq and (def.inimigo == nil or def.inimigo == 0) and not WBOT_FollowApanhando(agora)
			and not WBOT_FollowSemRevide(agora, F, def.nome) then
		if WBOT_Log and agora >= (F.defSemLog or 0) then
			F.defSemLog = agora + 10
			pcall(WBOT_Log, string.format("FOLLOW %s under attack, enemy unknown: waiting for him to hit back (not pulling the nearest mob)", def.nome))
		end
		def = nil
	end
	-- v2.228: voltando depois de morrer (ou "Fight back outside" desligado e longe do seguido) nao paro para defender: um
	-- apanhava na volta e todos desciam e lutavam ali
	local sinal = WBOT_SinalDe(agora, m.nome)
	if not fayFollow or sinal == 2 then
		if WBOT_ChegadaSegue(agora, sinal, m, c, x, y) then
			WBOT.followMontadoAte = agora + 1.5
			return true
		end
	end
	local correndo = WBOT_Correndo(agora) or sinal == 2   -- v2.242: ele passa perto de um boss sem lutar
	-- v2.246: descanso de mana: nao e cortado pelo Follow (so por pancada em mim)
	local okMn, rMn = pcall(WBOT_FollowMana, agora, F, m, c, x, y, dist, emLuta, correndo)
	if not okMn then WBOT_Log("FOLLOW mana error: " .. tostring(rMn)) end
	if okMn and rMn then return true end
	local intens = WBOT_Intensidade()
	if okDf and def and (correndo or (dist > WBOT_FOLLOW_LONGE and not WBOT_FbLigado())) then def = nil end
	if okDf and def then
		WBOT.followSoAlvo = nil
		if WBOT.qProx and WBOT.qProx.follow then   -- como a v2.140: colega em luta = largo a ida ao NPC e ajudo
			local q = WBOT.qProx.alvo
			F.q = F.q or {tent = {}}
			if q then F.q.tent[q] = agora + WBOT_FOLLOW_Q_LUTA end
			WBOT.qProx = nil
			WBOT_IrFim()
			if WBOT_Log then pcall(WBOT_Log, "FOLLOW " .. def.nome .. " in battle: dropping the trip to take quest " .. tostring(q) .. ", going to help") end
		end
		WBOT.followMontadoAte = nil
		WBOT.followSemPassivo = {ate = agora + 0.6, id = def.inimigo}   -- v2.202: TAB nao pega mob passivo
		if def.inimigo and def.inimigo ~= 0 and WBOT_AlvoPedir(agora, "time:follow", WBOT_PRIO_TIME, def.inimigo, 1.5,
				"defend " .. def.nome) then
			WBOT_FollowSt("Follow: defending " .. def.nome)
		else
			WBOT_FollowDefesaInicio(agora)   -- v2.157
			WBOT_FollowSt("Follow: defending " .. def.nome .. " (nearest enemy)")
		end
		if WBOT_Log and agora >= (F.defLog or 0) then
			F.defLog = agora + 10
			pcall(WBOT_Log, string.format("FOLLOW defending %s (under attack %d away, enemy %s)", def.nome, math.floor(def.d),
				tostring(def.inimigo)))
		end
		if fayFollow then return fayOuCaca() end   -- v2.158
		return cacaAqui()
	end
	-- v1.168: montaria: fora de batalha (ou longe dele) nunca desce; o WBOT_Desmontar respeita WBOT.followMontadoAte
	local pertoDele = dist <= WBOT_FOLLOW_LONGE
	if correndo or not (pertoDele and (emLuta or agora < (WBOT.hpCaiuAte or 0))) then
		WBOT.followMontadoAte = agora + 1.5
		-- v1.172: Sync Mount (fora de batalha perto dele)
		local okM, rM = pcall(WBOT_FollowMontaSync, agora, F, m, dist, c)
		if okM and rM then return true end
	end
	-- apanhando: luta com quem bate se estou perto dele; longe, sigo montado (nao paro para brigar no caminho)
	if WBOT_FollowApanhando(agora) and pertoDele and not correndo then   -- v2.157: so pancada fresca, depois da ultima morte
		if fayFollow then return fayOuCaca() end   -- v2.158: a Fay se afasta em vez de lutar
		WBOT_FollowDefesaInicio(agora)   -- v2.157
		WBOT_FollowSt("Follow: attacked, fighting")
		return cacaAqui()
	end
	-- v2.104 (log do Char18: "Opening body" e no tick seguinte "Follow: next to Char30": o item da quest ficava no chao):
	-- corpo do alvo morto ainda nao lootado (ou loot em andamento) = devolve a caca, que abre o corpo e pega (como a
	-- v2.52 fez para o membro do time no modo Quest)
	if WBOT_FollowLootPendente() then
		WBOT_FollowSt("Follow: looting the body")
		WBOT.followSoAlvo = {ate = agora + 0.6}   -- v2.129: depois do loot nao puxa outro mob (TAB)
		return cacaAqui()
	end
	-- v2.96: Sync Sit Down (X): ele sentado = sento junto e nao ataco
	local okSit, rSit = pcall(WBOT_FollowSit, agora, F, m, dist, sitArq)
	if not okSit and WBOT_Log then pcall(WBOT_Log, "FOLLOW sit error: " .. tostring(rSit)) end
	if okSit and rSit then return true end
	if not m.online then
		WBOT_FollowSt("Follow: " .. m.nome .. " offline")
		return true
	end
	-- v2.127: quest de duelo (559 The Test of Green Scarp): o Nanmu Guard so luta com quem clicou nele; atacar o alvo
	-- do seguido dava "Invalid target". Quem segue faz o proprio duelo (clique direito no NPC + link duel, WBOT_QDuelo)
	local okD, rD = pcall(WBOT_FollowDuelo, agora, F, m, c, x, y, dist)
	if not okD and WBOT_Log then pcall(WBOT_Log, "FOLLOW duel error: " .. tostring(rD)) end
	if okD and rD == true then return true end
	if okD and rD == false then return cacaAqui() end
	-- v2.140 (log do Char25: os 4 seguidores iam ao Fellow Liao Yi pegar quest enquanto o lider lutava sozinho com o
	-- boss e morria): ele em luta = largo a ida ao NPC (tento de novo depois) e vou ajudar
	if emLuta and WBOT.qProx and WBOT.qProx.follow then
		local q = WBOT.qProx.alvo
		F.q = F.q or {tent = {}}
		if q then F.q.tent[q] = agora + WBOT_FOLLOW_Q_LUTA end
		WBOT.qProx = nil
		WBOT_IrFim()
		if WBOT_Log then pcall(WBOT_Log, "FOLLOW " .. m.nome .. " in battle: dropping the trip to take quest " .. tostring(q) .. ", going to help") end
	end
	-- v2.94: "Take leader's quests, deliver when he delivers"
	if not emLuta or (WBOT.qProx and WBOT.qProx.follow) or (F.q and F.q.ent) then
		local okQ, rQ = pcall(WBOT_FollowQuest, agora, F, m, c, x, y, dist)
		if not okQ and WBOT_Log then pcall(WBOT_Log, "FOLLOW quest error: " .. tostring(rQ)) end
		if okQ and rQ then return true end
	end
	if emLuta then
		local espera = intens == 3 and 0 or WBOT_FollowEspera()
		local falta = espera - (agora - F.lutaDesde)
		if m.x and dist > WBOT_FOLLOW_LONGE then
			WBOT_FollowIr(agora, m, F, c, x, y)   -- v1.166: nivel, teleporte, cave
			if dist < 99999 and not F.tele and not F.npcV and not WBOT_FollowPerigo(m, c) then
				WBOT_FollowSt(string.format("Follow: %s in battle, going (%d)", m.nome, math.floor(dist)))
			end
			return true
		end
		if fayFollow then return fayOuCaca() end   -- v2.158: Fay nao ataca o alvo do lider
		-- v2.224 (HH no simulador): com parede entre nos dois, atacar o alvo dele daqui = correr contra a parede a luta
		-- toda; primeiro chego do lado dele pelo A* (apanhando, luto onde estou)
		if m.x and not WBOT_FollowApanhando(agora) and WBOT_FollowCaveAstar(agora, m, F, c, x, y, dist) then return true end
		if falta > 0 then
			WBOT_FollowSt(string.format("Follow: %s in battle, attack in %d s", m.nome, math.ceil(falta)))
			return true
		end
		-- v2.279: o alvo dele esta longe demais daqui (espiral): chego perto dele antes; se nao da para alcancar, sigo com ele
		if inimigo and WBOT_ParedeId(agora, inimigo) and not WBOT_FollowApanhando(agora) and m.x and dist > WBOT_FOLLOW_PERTO then
			WBOT_FollowIr(agora, m, F, c, x, y)
			WBOT_FollowSt(string.format("Follow: getting closer to %s (%d)", m.nome, math.floor(dist)))
			return true
		end
		inimigo = WBOT_AlvoDeOutro(inimigo)   -- v1.188
		-- v2.129 (usuario: "o seguido matou o alvo e os seguidores buscam outro, mas ele nao atacou mais ninguem"):
		-- com o WBOT dele (arquivo), so ataco o alvo dele; procurar o inimigo mais perto (TAB) so se eu apanho ou ele
		-- esta apanhando agora. Sem o arquivo dele (sem WBOT), o HP dele caindo continua valendo (como antes).
		-- v2.206: ele apanhando sem dizer qual mob nao libera mais o TAB (puxava o mob parado mais perto na HH)
		local livre = WBOT_FollowApanhando(agora) or posArq == nil or intens == 3   -- v2.246: alta: qualquer mob ja em combate
			or (apanhaArq == true and WBOT_FollowSemRevide(agora, F, m.nome)
				and WBOT_FollowDefPode(agora, m.nome, m.hp, m.maxhp))   -- v2.216: defender o seguido tambem segue as caixas
		WBOT.followSemPassivo = {ate = agora + 0.6, id = inimigo}   -- v2.202: TAB nao pega mob passivo
		if inimigo ~= nil and inimigo ~= 0 and WBOT_AlvoPedir(agora, "time:follow", WBOT_PRIO_TIME, inimigo, 1.5,
				"follow " .. m.nome) then   -- v2.0: arbitro (os filtros nao trocam o alvo)
			WBOT_FollowSt("Follow: attacking " .. m.nome .. "'s target")
			if intens == 1 and not WBOT_FollowApanhando(agora) then   -- v2.246: baixa: so depois do 1o golpe dele
				local ia, _, _, _, _, _, _, _, ha, xa = WBOT_AlvoInfo()
				if ia == inimigo and tonumber(ha) and tonumber(xa) and ha >= xa then
					WBOT_FollowSt("Follow: waiting for " .. m.nome .. "'s first hit")
					return true
				end
			end
		elseif livre then
			WBOT_FollowSt("Follow: " .. m.nome .. " in battle (nearest enemy)")
			WBOT.followSoLuta = {ate = agora + 0.6}   -- v2.157: so mob ja em combate
		else
			WBOT_FollowSt("Follow: waiting for " .. m.nome .. "'s next target")
		end
		if not livre then WBOT.followSoAlvo = {ate = agora + 0.6, id = inimigo} end
		return cacaAqui()
	end
	-- fora de batalha: segue
	pcall(WBOT_FollowSoltaParado, agora, "out of battle")   -- v2.157
	if m.x == nil then
		if m.semPos then
			WBOT_FollowSt("Follow: " .. m.nome .. " position unknown in cave (open WBOT on " .. m.nome .. ")")
		else
			WBOT_FollowSt("Follow: " .. m.nome .. " position unknown")
		end
		return true
	end
	-- v2.2: faixa de folga: parado do lado dele, so volta a andar a mais de 2x WBOT_FOLLOW_PERTO (antes, a cada passo
	-- dele, "next to" <-> "Following" sem parar)
	local limite = F.junto and WBOT_FOLLOW_PERTO * 2 or WBOT_FOLLOW_PERTO
	F.junto = dist <= limite and not F.tele and not F.npcV
	if dist > limite or F.tele or F.npcV then   -- v1.171/1.173: teleporte ou NPC do lado dele tambem
		WBOT_FollowIr(agora, m, F, c, x, y)   -- v1.166: nivel, teleporte, cave
		if not F.tele and not F.npcV and not F.rotaNpc and not WBOT_FollowPerigo(m, c) and not (c ~= m.c and (WBOT_FollowEhCave(c) or WBOT_FollowEhCave(m.c))) then
			if dist >= 99999 then
				WBOT_FollowSt("Following " .. m.nome .. " (other map)")
			else
				WBOT_FollowSt(string.format("Following %s (%d)%s", m.nome, math.floor(dist), F.apAgora and " - auto path" or ""))
			end
		end
	else
		F.dest = nil
		WBOT_FollowSt("Follow: next to " .. m.nome)
	end
	return true
end

-- ===== v2.94 (pedido do usuario): no Follow, "Take leader's quests, deliver when he delivers" (WBotFollowQuest; so
-- vale com o Follow ligado). O seguido precisa do WBOT carregado: ele grava no wbot_qtem_<nome>.txt as quests que tem
-- (linha 1) e as que acabou de entregar (linha 4), tambem jogando na mao. Quem segue, perto dele e fora de batalha:
-- (1) quest pronta que ele ja entregou = vai ao NPC de entrega e entrega; (2) quest que ele tem e eu nao = vai ao NPC
-- que da (dados da rota, a ate WBOT_FOLLOW_Q_PERTO de mim) e aceita pelo mesmo caminho do modo Quest (clique no link e
-- no Accept). Nao entrega antes dele. Cada quest e tentada de novo so depois de WBOT_FOLLOW_Q_DENOVO s.
WBOT_FOLLOW_Q_PERTO = 60
WBOT_FOLLOW_Q_DENOVO = 300
WBOT_FOLLOW_Q_RECUSA = 1800   -- v2.140: quest que o NPC nao ofereceu
WBOT_FOLLOW_Q_LUTA = 30       -- v2.140: ida ao NPC largada porque ele entrou em luta

-- v2.140 (log do Char28: "NPC did not offer it" na 183 a cada 5 min, saindo de perto do lider): quest que o NPC nao
-- ofereceu = WBOT_FOLLOW_Q_RECUSA s sem tentar
function WBOT_FollowRecusa(q)
	WBOT.followRecusa = WBOT.followRecusa or {}
	if (WBOT.followRecusa[q] or 0) > WBOT_Agora() then return end
	-- v2.277: o NPC ofereceu e o que falhou foi o Accept: tenta de novo logo, nao em 30 min
	local viu = WBOT.qViuAceite and WBOT.qViuAceite[q]
	if viu and WBOT_Agora() - viu < 300 then
		WBOT.followRecusa[q] = WBOT_Agora() + 20
		WBOT_Log("FOLLOW quest " .. q .. ": the Accept click did not work, trying again in 20 s")
		return
	end
	WBOT.followRecusa[q] = WBOT_Agora() + WBOT_FOLLOW_Q_RECUSA
	WBOT.followNaoPode = WBOT.followNaoPode or {}
	WBOT.followNaoPode[q] = WBOT.followRecusa[q]     -- vai para o time: o lider nao espera por mim nesta
	if WBOT_Log then pcall(WBOT_Log, "FOLLOW quest " .. q .. " not offered by the NPC: not trying again for " .. WBOT_FOLLOW_Q_RECUSA .. " s") end
end
WBOT_FOLLOW_Q_ENTREGA_MAX = 60
WBOT_FOLLOW_Q_RESPOSTA = 4     -- v2.104
WBOT_FOLLOW_Q_CLIQUE = 90      -- v2.114: s que o clique dele no TryFinish vale como "entregou"

function WBOT_FollowQLigado()
	return WBOT_FollowLigado() and WBOT_GetCfg("WBotFollowQuest") == "1"
end

function WBOT_FollowQuestClique(self)
	WBOT_SetCfg("WBotFollowQuest", (self:getChecked() == true) and "1" or "0")
end

WBOT_FOLLOW_Q_FOI = 120       -- v3.18: o seguido a mais disso do NPC = foi embora
WBOT_FOLLOW_Q_CHEGUEI = 10    -- s depois de um teleporte sem pegar quest que ele ja tinha
function WBOT_FollowQuest(agora, F, m, c, x, y, dist)
	if not WBOT_FollowQLigado() then WBOT.followQAte = nil; return false end
	WBOT.followQAte = agora + 2               -- o WBOT_QEvento trata os dialogos de quest
	-- v2.104 (log do Char18: clicava no TryFinish e nunca concluia): como o WBOT_Quest, fecha o dialogo do NPC 0,3 s
	-- depois do clique (WBOT.qEsconder do WBOT_QEvento); com ele aberto a janela de concluir nao vinha e o Follow
	-- falava com o NPC de novo
	if WBOT_FilaOcupada() then return true end
	if WBOT.qEsconder and agora >= WBOT.qEsconder then
		WBOT.qEsconder = nil
		WBOT_QEsconde("layWorld.frmDialogerEx")
	end
	if WBOT_QConcluir(agora) then return true end
	if WBOT_QReaceitar(agora) then return true end
	local FQ = F.q or {tent = {}}
	F.q = FQ
	local px = WBOT.qProx
	-- v2.241: sai do mapa do NPC (fui atras dele) = larga a ida; tenta de novo quando os dois voltarem la
	-- v3.18 (usuario: "quando vai a uma cave alguns vao ate a White Eagle de Sky"; log do Char9: seguindo de teleporte para a
	-- cave, parou em Sky Village para pegar a 901 que o seguido ja tinha, e voltou de Tiger Mountain por ela): a quest que ele
	-- ja tinha so e pega com os dois parados por ali; ele foi embora ou estou viajando = larga
	if FQ.pos and (FQ.pos[1] ~= c or math.abs(FQ.pos[2] - x) + math.abs(FQ.pos[3] - y) > 120) then FQ.pulo = agora end
	FQ.pos = {c, x, y}
	local function eleLonge(npc)
		return m.c ~= nil and (m.c ~= npc[1] or math.abs(m.x - npc[2]) + math.abs(m.y - npc[3]) > WBOT_FOLLOW_Q_FOI)
	end
	if px and px.follow and not px.longe and px.npc and (px.npc[1] ~= c or F.tele or eleLonge(px.npc)) then
		if px.alvo then FQ.tent[px.alvo] = agora + 10 end
		WBOT.qProx, px = nil, nil
		WBOT_IrFim()
	end
	if px and px.follow then
		WBOT.followQPend = agora + 3
		if WBOT_QProximas(agora) then
			WBOT_FollowSt("Follow: taking " .. tostring(px.alvo) .. " like " .. m.nome)
			return true
		end
		if WBOT.qProx == px then WBOT.qProx = nil end
		-- v2.140 (log do Char28: "NPC did not offer it" a cada 5 min na 183): nao oferecida = 30 min sem tentar
		if px.alvo and (px.falas or 0) >= WBOT_QPROX_FALAS then WBOT_FollowRecusa(px.alvo) end
	end
	local LT = WBOT_QTemLer(m.nome)
	if LT == nil then return false end
	-- v2.114 (usuario: "demorando muito pros membros que seguem entregarem"; log: o Char30 clicou o TryFinish as 22:29:16
	-- e a quest so saiu da lista dele 25 s depois): o clique dele no link de entrega (wbot_link_<nome>.txt) ja conta
	-- como entregue; entrego junto, sem esperar a quest sair da lista dele
	FQ.ent2 = FQ.ent2 or {}
	FQ.ac2 = FQ.ac2 or {}
	local LR = WBOT_LinkLer(m.nome)
	if (LR == nil or LR.seq == nil) and FQ.linkSeq == nil then FQ.linkSeq = 0 end   -- sem arquivo: o 1o clique vale
	if LR and LR.seq then
		if FQ.linkSeq == nil then FQ.linkSeq = LR.seq
		elseif LR.seq ~= FQ.linkSeq then
			FQ.linkSeq = LR.seq
			for _, l in ipairs(LR.links) do
				local _, _, id = string.find(l, "TryFinish%?id=(%d+)")
				id = tonumber(id)
				if id and FQ.ent2[id] == nil then
					FQ.ent2[id] = agora
					if WBOT_Log then pcall(WBOT_Log, "FOLLOW " .. m.nome .. " clicked to deliver quest " .. id .. ": delivering mine now") end
				end
				-- v2.128: o clique dele no TryAccept ja conta como "pegou" (antes esperava a quest aparecer na lista dele)
				local _, _, ia = string.find(l, "TryAccept%?id=(%d+)")
				ia = tonumber(ia)
				if ia and FQ.ac2[ia] == nil then
					FQ.ac2[ia] = {agora, LR}
					if WBOT_Log then pcall(WBOT_Log, "FOLLOW " .. m.nome .. " clicked to take quest " .. ia .. ": waiting for him to accept it") end
				end
			end
		end
	end
	-- (1) entregar o que ele ja entregou
	for _, v in ipairs(WBOT_QLista()) do
		local q = v[1]
		local clicou = FQ.ent2[q] and agora - FQ.ent2[q] < WBOT_FOLLOW_Q_CLIQUE
		if FQ.ent2[q] and not clicou then FQ.ent2[q] = nil end
		if (LT.feita[q] or clicou) and uiTaskCanFinishTask(q) == true and (FQ.tent["f" .. q] or 0) <= agora then
			local e
			local okA, a = pcall(WBOT_QAnalisar, q)
			if okA and a and a.entrega then e = a.entrega end
			local r = WBOT_QROTA and WBOT_QROTA[q]
			local n = r and WBOT_QROTA_NPC and WBOT_QROTA_NPC[r[8]]
			if e == nil and n then e = {n[2], n[3], n[4], n[1], r[8]} end
			if e and (FQ.ent == q or (e[1] == c and WBOT_QDist(e) <= WBOT_FOLLOW_Q_PERTO)) then
				WBOT.followQPend = agora + 3   -- v2.128: o encantar "depois de quest" nao segura o tick agora
				if FQ.ent ~= q then
					FQ.ent, FQ.entDesde = q, agora
					WBOT.qTentativas = 0          -- v2.128: 1a tentativa = interacao pelo tipo (a que abre)
					if WBOT_Log then pcall(WBOT_Log, "FOLLOW " .. m.nome .. " delivered quest " .. q .. ": delivering mine") end
				end
				if agora - FQ.entDesde > WBOT_FOLLOW_Q_ENTREGA_MAX then
					FQ.tent["f" .. q], FQ.ent = agora + WBOT_FOLLOW_Q_DENOVO, nil
					WBOT.qEntregando = nil
				else
					WBOT.qEntregando = q
					WBOT_QNpcAjustar(e)   -- v2.95
					if WBOT_QDist(e) > WBOT_Q_PERTO_NPC then
						WBOT_QIr(agora, e)
					elseif agora - (WBOT.qFimPostou or -99) < WBOT_FOLLOW_Q_RESPOSTA then
						-- v2.104: TryFinish clicado: espera a janela de concluir (falar de novo cancelava o pedido)
						WBOT_FollowSt("Follow: delivering " .. tostring(v[2] or q) .. " (waiting the reward window)")
						return true
					else
						WBOT_QFalar(agora, e[4], e[5])
					end
					WBOT_FollowSt("Follow: delivering " .. tostring(v[2] or q) .. " (" .. m.nome .. " did)")
					return true
				end
			end
		end
	end
	if FQ.ent then FQ.ent = nil; WBOT.qEntregando = nil end
	-- (2) pegar o que ele tem e eu nao (so perto dele); v2.128: primeiro o que ele acabou de clicar para pegar
	if dist > WBOT_FOLLOW_LONGE then return false end
	-- v2.131 (log do Char30, quest 275: o lider esperou 120 s o Char18 pegar a quest, mas o Sun Nan estava a 241 e quem
	-- segue so pegava a ate WBOT_FOLLOW_Q_PERTO): o lider grava na linha 5 do qtem quem ele espera pegar qual quest;
	-- sou eu = vou ao NPC que da a qualquer distancia (o caminho do modo Quest, com teleporte) e depois volto a seguir
	local meu = WBOT_CfgNome and WBOT_CfgNome()
	local pedida = meu and LT.pede and LT.pede[string.gsub(tostring(meu), "[,:]", "_")]
	local cand, visto = {}, {}
	if pedida then table.insert(cand, pedida); visto[pedida] = true end
	-- v2.190 (usuario: "os seguidores estao pegando a quest antes do seguido aceitar"): o clique dele no TryAccept so
	-- abre a janela da quest; so pego quando ela aparece na lista de quests aceitas dele (linha 1 do qtem)
	local temEle = {}
	for _, q in ipairs(LT.lista) do temEle[q] = true end
	for q, v in pairs(FQ.ac2) do
		if agora - v[1] > WBOT_FOLLOW_Q_CLIQUE then FQ.ac2[q] = nil
		elseif temEle[q] then
			table.insert(cand, q); visto[q] = true
			if not v.aceitoLog then
				v.aceitoLog = true
				if WBOT_Log then pcall(WBOT_Log, "FOLLOW " .. m.nome .. " accepted quest " .. q .. ": taking it now") end
			end
		end
	end
	for _, q in ipairs(LT.lista) do
		if not visto[q] then table.insert(cand, q); visto[q] = true end
	end
	for _, q in ipairs(cand) do
		local fim = uiTaskIsFinished(q) == true and not WBOT_QRepetivel(q)
		local recusa = WBOT.followRecusa and (WBOT.followRecusa[q] or 0) > agora   -- v2.140
		if not WBOT_QAceitaJa(q) and not fim and not recusa and (FQ.tent[q] or 0) <= agora then
			local npc = WBOT_QDadorLoc(q)   -- v2.113: tambem reputacao
			local ac = FQ.ac2[q]
			if npc == nil and not WBOT_QBloqQuest(q) and ac and ac[2] and ac[2].cena and ac[2].nome then
				-- sem dados de quem da: o NPC onde ele clicou
				npc = {ac[2].cena, ac[2].x, ac[2].y, ac[2].nome, WBOT_TipoPorNome and WBOT_TipoPorNome(ac[2].nome)}
			end
			local longeNpc = npc and (npc[1] ~= c or WBOT_QDist(npc) > WBOT_FOLLOW_Q_PERTO)
			local passagem = not ac and q ~= pedida and npc and (F.tele ~= nil or agora - (FQ.pulo or -99) < WBOT_FOLLOW_Q_CHEGUEI or eleLonge(npc))   -- v3.18
			if npc and not passagem and (not longeNpc or q == pedida) then
				FQ.tent[q] = agora + (longeNpc and 120 or WBOT_FOLLOW_Q_DENOVO)
				WBOT.followQPend = agora + 3
				WBOT.qTentativas = 0          -- v2.128: 1a tentativa = interacao pelo tipo (a que abre)
				local dn = WBOT_QDist(npc)
				WBOT.qProx = {npc = npc, ate = agora + 90 + (dn < 99999 and dn / 2 or 300), falas = 0, proxFalar = agora,
					tentou = {}, alvo = q, sync = true, follow = true, longe = longeNpc and true or nil}
				if WBOT_Log then pcall(WBOT_Log, "FOLLOW " .. m.nome .. " has quest " .. q .. ": taking it at " .. tostring(npc[4])
					.. (longeNpc and string.format(" (%s is waiting for me, %d away)", m.nome, math.floor(dn)) or "")) end
				WBOT_FollowSt("Follow: taking " .. q .. " like " .. m.nome)
				return true
			end
		end
	end
	return false
end

-- v2.104: loot pendente (o mesmo teste da v2.52 no 40_time)
-- v2.127: duelo de quest no Follow. Quest de duelo aceita (WBOT_QDUELO) e ainda nao completa, com o NPC do duelo a
-- ate WBOT_FOLLOW_DUELO_PERTO de mim e o seguido nao longe: o mesmo fluxo do modo Quest (anda ate o NPC, abre o
-- dialogo como o clique direito, clica "duel" e luta). true = cuidando; false = lutar (a caca ataca o NPC); nil = nada
WBOT_FOLLOW_DUELO_PERTO = 60

function WBOT_FollowDuelo(agora, F, m, c, x, y, dist)
	if WBOT_QDUELO == nil or c == nil then return nil end
	if dist and dist > WBOT_FOLLOW_DUELO_PERTO * 2 and dist < 99999 then WBOT.qDuelo = nil; return nil end
	local qd, md = nil, nil
	for q, lst in pairs(WBOT_QDUELO) do
		if WBOT_QAceitaJa(q) and uiTaskCanFinishTask(q) ~= true then
			for _, v in ipairs(lst) do
				if v[3] == c then
					local d = math.sqrt((x - v[4]) * (x - v[4]) + (y - v[5]) * (y - v[5]))
					if d <= WBOT_FOLLOW_DUELO_PERTO and (md == nil or d < md) then qd, md = q, d end
				end
			end
		end
	end
	if qd == nil then
		if WBOT.qDuelo and WBOT.qDuelo.follow then WBOT.qDuelo = nil end
		return nil
	end
	if WBOT.qDuelo == nil or WBOT.qDuelo.q ~= qd then
		if WBOT_Log then pcall(WBOT_Log, "FOLLOW duel: quest " .. qd .. " not complete, doing my own duel") end
	end
	WBOT.followQAte = agora + 2          -- o WBOT_QEvento trata o dialogo (link duel)
	WBOT.followMontadoAte = nil
	local r = WBOT_QDuelo(agora, qd)
	if WBOT.qDuelo then WBOT.qDuelo.follow = true end
	if r == nil then return nil end
	WBOT_FollowSt(r and ("Follow: duel for quest " .. qd) or ("Follow: dueling for quest " .. qd))
	return r
end

function WBOT_FollowLootPendente()
	if WBOT.loot then return true end
	if not WBOT_LootLigado() then return false end
	local tid, _, _, _, _, _, _, _, thp = WBOT_AlvoInfo()
	if tid and tid ~= 0 and thp and thp <= 0 and not WBOT.lootados[tid] then return true end
	if WBOT_LootFilaTem(WBOT_Agora()) and (tid == nil or tid == 0 or (thp or 0) <= 0) then return true end   -- v2.228
	return WBOT.ultimoAlvo ~= nil and not WBOT.lootados[WBOT.ultimoAlvo] and (tid == nil or tid == 0)
end

-- painel
function WBOT_FollowNomes()
	local padrao = {"First", "Second", "Third", "Fourth"}
	for i = 1, 4 do
		local l = WBOT_Filho("lbFoT" .. i)
		if l then
			local t = padrao[i]
			if uiTeamGetMemberInfo then
				local ok, _, _, _, _, _, _, nome = pcall(uiTeamGetMemberInfo, i)
				if ok and nome ~= nil and tostring(nome) ~= "" then t = tostring(nome) end
			end
			l:SetText(t)
		end
	end
end

-- v2.245 (pedido do usuario): as opcoes que so valem com o Follow ligado aparecem so com ele ligado
WBOT_FOLLOW_CORPO = {"lbFollowFundo", "lbFollowTime", "cbFoT1", "lbFoT1", "cbFoT2", "lbFoT2", "cbFoT3", "lbFoT3", "cbFoT4", "lbFoT4",
	"cbFollowWait", "lbFollowWait", "ebFollowWait", "cbFollowMonta", "lbFollowMonta", "cbFollowQuest", "lbFollowQuest",
	"cbFollowSit", "lbFollowSit", "cbFollowVende", "lbFollowVende", "cbFollowBanco", "lbFollowBanco",
	"cbFollowCorreio", "lbFollowCorreio", "cbFollowDef", "lbFollowDef", "cbFollowDefHp", "lbFollowDefHp", "ebFollowDefHp", "lbFollowSt",
	"btIntIr"}
function WBOT_FollowMostrar()
	local liga = WBOT_FollowLigado()
	for _, n in ipairs(WBOT_FOLLOW_CORPO) do
		local w = WBOT_Filho(n)
		if w then if liga then w:Show() else w:Hide() end end
	end
	for _, n in ipairs({"lbFollowFundoMin", "lbFollowDica"}) do
		local w = WBOT_Filho(n)
		if w then if liga then w:Hide() else w:Show() end end
	end
	WBOT_IntDesenhar()   -- v2.246
end

function WBOT_FollowCarregar()
	WBOT_FollowMostrar()
	local cb = WBOT_Filho("cbFollow")
	if cb then cb:SetChecked(WBOT_FollowLigado()) end
	local alvo = WBOT_FollowAlvoN()
	for i = 1, 4 do
		local ci = WBOT_Filho("cbFoT" .. i)
		if ci then ci:SetChecked(i == alvo) end
	end
	local cw = WBOT_Filho("cbFollowWait")
	if cw then cw:SetChecked(WBOT_GetCfg("WBotFollowWaitOn") == "1") end
	for n, it in ipairs(WBOT_FOLLOW_SC_ITENS) do   -- v2.33
		local cs = WBOT_Filho(it[1])
		if cs then cs:SetChecked(WBOT_GetCfg(it[2]) == "1") end
	end
	local cq = WBOT_Filho("cbFollowQuest")   -- v2.94
	if cq then cq:SetChecked(WBOT_GetCfg("WBotFollowQuest") == "1") end
	for _, it in ipairs(WBOT_FOLLOW_BOLSA_CX) do   -- v2.135
		local cb = WBOT_Filho(it[1])
		if cb then cb:SetChecked(WBOT_GetCfg(it[2]) == "1") end
	end
	local cd = WBOT_Filho("cbFollowDef")   -- v2.216
	if cd then cd:SetChecked(WBOT_FollowDefLigado()) end
	local cdh = WBOT_Filho("cbFollowDefHp")
	if cdh then cdh:SetChecked(WBOT_GetCfg("WBotFollowDefHpOn") == "1") end
	local cs2 = WBOT_Filho("cbFollowSit")   -- v2.96
	if cs2 then cs2:SetChecked(WBOT_FollowSitLigado()) end
	local cm = WBOT_Filho("cbFollowMonta")   -- v1.172
	if cm then cm:SetChecked(WBOT_FollowMontaLigado()) end
	local eb = WBOT_Filho("ebFollowWait")
	if eb and (eb:getText() == nil or eb:getText() == "") then eb:SetText(WBOT_GetCfg("WBotFollowWait") or "2") end
	pcall(WBOT_FollowNomes)
end

function WBOT_FollowClique(self)
	WBOT_SetCfg("WBotFollow", (self:getChecked() == true) and "1" or "0")
	WBOT.follow, WBOT.followMontadoAte = nil, nil
	if not WBOT_FollowLigado() then
		local lb = WBOT_Filho("lbFollowSt")
		if lb then lb:SetText("") end
	end
	WBOT_FollowCarregar()
end

function WBOT_FollowAlvoClique(self, n)
	WBOT_SetCfg("WBotFollowAlvo", tostring(n))
	WBOT.follow, WBOT.followPessoa = nil, nil
	WBOT_FollowCarregar()
end

function WBOT_FollowEsperaClique(self)
	WBOT_SetCfg("WBotFollowWaitOn", (self:getChecked() == true) and "1" or "0")
	WBOT_FollowCarregar()
end


-- ===== v2.96 (pedido do usuario): Follow, "Sync Sit Down (X)" (WBotFollowSit). O seguido aperta X (sentar) = quem
-- segue senta tambem; enquanto ele esta sentado quem segue nao ataca (so se defende se apanhar); ele levantou = quem
-- segue levanta (se foi o bot que sentou). O Lua do jogo nao diz se o personagem esta sentado: o ajudante (WBOT.bat,
-- wbot_client.py) le na memoria de cada client (acao atual do personagem = Sit) e grava wbot_sit_<nome>.txt
-- ("seq 1/0"); o Lua pede pelo nome com uiSendTestEvent("WBOTEN<nome>") + "WBOTN". O seguido repassa no campo 13
-- do wbot_luta_<nome>.txt (precisa do WBOT carregado nele e do WBOT.bat aberto). Sentar/levantar =
-- uiSkill_MiscAction(EV_UI_SHORTCUT_OBJECTID_MISC_SIT), o mesmo do botao Sit / tecla X.
WBOT_SIT_ANUNCIA = 5     -- s entre os pedidos do nome ao ajudante
WBOT_SIT_VELHO = 3       -- s sem o arquivo mudar = nao sei (WBOT.bat fechado)
WBOT_SIT_APERTO = 2.5    -- s entre apertos de X
WBOT_SIT_VEZES = 4       -- apertos sem sentar = desiste por WBOT_SIT_FALHOU s
WBOT_SIT_FALHOU = 30
WBOT_SIT_DEPOIS_CLIQUE = 8
WBOT_SIT_VISTO = WBOT_SIT_VISTO or {}

function WBOT_SitArq(nome)
	local limpo = WBOT_NomeArq(nome)
	return WBOT_CFG_DIR .. "wbot_sit_" .. limpo .. ".txt"
end

function WBOT_SitAnunciar(agora, me)
	if agora < (WBOT.sitAnuncia or 0) or me == nil then return end
	-- v2.277 (log do Char35: 4 cliques em Accept perdidos, "left click: bad position 'NAKG17'"): o nome vai no mesmo lugar da
	-- posicao do clique; com um clique recente ainda por ler, o nome espera
	if WBOT.cliqueT and agora - WBOT.cliqueT < WBOT_SIT_DEPOIS_CLIQUE and agora >= WBOT.cliqueT then return end
	WBOT.sitAnuncia = agora + WBOT_SIT_ANUNCIA
	uiSendTestEvent("WBOTEN" .. me)
	uiSendTestEvent("WBOTN")
end

-- true = sentado, false = nao, nil = nao sei (sem o ajudante)
function WBOT_SentadoEu(agora)
	local me = WBOT_CfgNome()
	if me == nil or io == nil or io.open == nil then return nil end
	local ls = WBOT_LerLinhas(WBOT_SitArq(me), 1)
	if ls == nil then return nil end
	local _, _, seq, st = string.find(ls[1] or "", "^(%d+) (%d)")
	if seq == nil then return nil end
	local v = WBOT_SIT_VISTO[me]
	if v == nil or v.seq ~= seq then
		v = {seq = seq, quando = agora}
		WBOT_SIT_VISTO[me] = v
	end
	if agora - v.quando > WBOT_SIT_VELHO then return nil end
	return st == "1"
end

function WBOT_FollowSitLigado()
	return WBOT_GetCfg("WBotFollowSit") == "1"
end

function WBOT_FollowSitClique(self)
	WBOT_SetCfg("WBotFollowSit", (self:getChecked() == true) and "1" or "0")
	if WBOT.follow then WBOT.follow.sit = nil end
	WBOT_FollowCarregar()
end

function WBOT_SitApertar(motivo)
	local ok = pcall(uiSkill_MiscAction, EV_UI_SHORTCUT_OBJECTID_MISC_SIT or 1)
	if WBOT_Log then pcall(WBOT_Log, "FOLLOW sit: " .. motivo .. (ok and "" or " (no uiSkill_MiscAction)")) end
end

-- true = sentado/sentando com ele (o tick para aqui: nao ataca)
function WBOT_FollowSit(agora, F, m, dist, sentadoDele)
	if not WBOT_FollowSitLigado() then
		F.sit = nil
		return false
	end
	local S = F.sit
	if S == nil then
		S = {}
		F.sit = S
	end
	local eu = WBOT_SentadoEu(agora)
	if sentadoDele ~= true then
		-- ele levantou (ou nao sei): levanto se fui eu que sentei
		if S.sentei and agora >= (S.prox or 0) then
			if eu == true or (eu == nil and S.semInfo) then
				S.prox = agora + WBOT_SIT_APERTO
				WBOT_SitApertar(m.nome .. " stood up, standing up")
				if eu == nil then S.sentei = nil end
			end
		end
		if eu == false then S.sentei = nil end
		S.n, S.semInfo = 0, nil
		return false
	end
	if agora < (WBOT.hpCaiuAte or 0) then return false end           -- apanhando: defende
	if dist > WBOT_FOLLOW_PERTO * 2 then return false end            -- vai ate ele primeiro
	WBOT.followMontadoAte = 0
	if eu == true then
		S.sentei, S.n = true, 0
		WBOT_FollowSt("Follow: sitting with " .. m.nome)
		return true
	end
	if WBOT_Montado() then                                            -- montado nao senta: desce antes
		local tecla = WBOT_MontaTecla()
		if tecla and agora >= (S.desce or 0) then
			S.desce = agora + 3
			WBOT_ApertarMontaria(tecla)
		end
		WBOT_FollowSt("Follow: " .. m.nome .. " sat down, dismounting")
		return true
	end
	if agora < (S.falhou or 0) then
		WBOT_FollowSt("Follow: " .. m.nome .. " sitting (could not sit)")
		return true
	end
	if eu == nil and S.semInfo then
		WBOT_FollowSt("Follow: " .. m.nome .. " sitting (sit state unknown: open WBOT.bat)")
		return true
	end
	if agora >= (S.prox or 0) then
		if (S.n or 0) >= WBOT_SIT_VEZES then
			S.n, S.falhou = 0, agora + WBOT_SIT_FALHOU
			if WBOT_Log then pcall(WBOT_Log, "FOLLOW sit: X did not work " .. WBOT_SIT_VEZES .. " times") end
			return true
		end
		S.n = (S.n or 0) + 1
		S.prox = agora + WBOT_SIT_APERTO
		if eu == nil then S.semInfo = true end
		S.sentei = true
		WBOT_SitApertar(string.format("%s sat down, sitting (try %d%s)", m.nome, S.n, eu == nil and ", no sit state" or ""))
	end
	WBOT_FollowSt("Follow: " .. m.nome .. " sat down, sitting")
	return true
end

-- ===== v2.135 (pedido do usuario): Follow, "Sell / Warehouse / Mail items with followed". So com o Follow ligado:
-- o seguido comeca uma ida da bolsa (botao Go ou bolsa cheia) e grava seq + fase nos campos 15-16 do arquivo dele;
-- quem segue, perto dele e sem outra ida em andamento, faz a mesma ida com os PROPRIOS itens (Auto sell / grade
-- Warehouse / grade Mail dele), pelo mesmo caminho do botao Go.
WBOT_FOLLOW_BOLSA_CX = {
	{"cbFollowVende", "WBotFollowVende", "vender"},
	{"cbFollowBanco", "WBotFollowBanco", "banco"},
	{"cbFollowCorreio", "WBotFollowCorreio", "correio"},
}
WBOT_FOLLOW_BOLSA_PERTO = 60   -- so vai junto se estiver a ate isto do seguido

function WBOT_FollowBolsaLigado(fase)
	for _, it in ipairs(WBOT_FOLLOW_BOLSA_CX) do
		if it[3] == fase then return WBOT_GetCfg(it[2]) == "1" end
	end
	return false
end

function WBOT_FollowBolsaClique(self, n)
	local it = WBOT_FOLLOW_BOLSA_CX[n]
	if it == nil then return end
	WBOT_SetCfg(it[2], (self:getChecked() == true) and "1" or "0")
	WBOT_FollowCarregar()
end

function WBOT_FollowBolsa(agora, F, m, dist, bolsa)
	if bolsa == nil then return end
	if F.bolsaSeqVisto == nil then F.bolsaSeqVisto = bolsa[1]; return end   -- 1a leitura: so guarda
	if F.bolsaSeqVisto == bolsa[1] then return end
	F.bolsaSeqVisto = bolsa[1]
	local fase = WBOT_BOLSA_DE_COD and WBOT_BOLSA_DE_COD[bolsa[2] or 0]
	if fase == nil or bolsa[1] <= 0 then return end
	if not WBOT_FollowBolsaLigado(fase) then return end
	local nomeF = (WBOT_BOLSA_NOMES and WBOT_BOLSA_NOMES[fase]) or fase
	if WBOT.bolsa ~= nil then
		if WBOT_Log then pcall(WBOT_Log, "FOLLOW bag: " .. m.nome .. " went " .. nomeF .. ", I am already busy with the bag") end
		return
	end
	if dist > WBOT_FOLLOW_BOLSA_PERTO then
		if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW bag: %s went %s, but I am too far (%d)", m.nome, nomeF, math.floor(dist))) end
		return
	end
	WBOT.bolsaPedido = nil   -- v2.138: o seguido atendeu (ou foi sozinho)
	local foi = WBOT_BolsaIrAgora(fase, {quiet = true})
	if WBOT_Log then pcall(WBOT_Log, "FOLLOW bag: " .. m.nome .. " went " .. nomeF .. (foi and ": going too" or ": nothing of mine for it, just following")) end
end
