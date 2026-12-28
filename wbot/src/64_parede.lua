-- WBOT modulo 64_parede: v2.279 na cave ninguem do time ataca quem esta do outro lado da parede.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)
-- Usuario (28/12, print em 83,-183 da Snake Cave, "Something stops you and the target"): "param pra atacar, a tamer ainda
-- consegue atacar de longe, e todos ficam esperando isso acabar pra seguir". A Elite Jungle Boa estava a 18 passos, atras
-- da parede; a Char10 a acertava de longe, a vida caia e isso valia como "alcanco". O limite de distancia (WBOT_KILL_DIST)
-- so valia para quem puxa, e nao ao ajudar o time, apanhando ou seguindo. Duas regras, para todos:
--   1) cena de WBOT_PAREDE_CENAS (espiral): alvo mais longe que o limite nao e atacado; quem segue chega perto do seguido.
--   2) cave com bloqueio conhecido (WBOT_ASTAR_GRADE): quem bate de perto (monge / assassino), parado WBOT_PAREDE_PRESO s
--      sem chegar no alvo = nao alcanca, mesmo com a vida dele caindo pelos golpes de outro. Vai no campo 26 do
--      wbot_luta_<nome>.txt e o time inteiro larga.
-- Boss nunca entra. A distancia do jogo e exata: 20 por passo.
WBOT_PAREDE_CENAS = {[2] = 210}
WBOT_PAREDE_PERTO = 110      -- ate aqui (5,5 passos) esta batendo
WBOT_PAREDE_PRESO = 2.5
WBOT_PAREDE_LONGE = 3        -- s fora por distancia (chegando mais perto vale de novo)
WBOT_PAREDE_FORA = 25        -- s fora por nao alcancar

function WBOT_ParedeId(agora, id)
	local p = WBOT.parede and WBOT.parede[id]
	return p ~= nil and p > agora and p - agora <= 60
end

function WBOT_ParedeMarca(agora, id, s)
	WBOT.parede = WBOT.parede or {}
	WBOT.parede[id] = math.max(WBOT.parede[id] or 0, agora + s)
end

-- outro do time esta batendo nesse alvo (arquivo dele)?
function WBOT_ParedeOutroBate(agora, id)
	for _, v in pairs(WBOT_FOLLOW_VISTOS or {}) do
		if v.alvo == id and v.quando and agora - v.quando < 5 and agora >= v.quando then return true end
	end
	return false
end

function WBOT_ParedeBoss(cena, nome)
	if WBOT_RotaEhChefe(cena, nome) then return true end
	local f = WBOT_BestFicha(tostring(nome), nil)
	return f ~= nil and f[7] == 1
end

-- o alvo selecionado esta do outro lado da parede? (marca e responde)
function WBOT_ParedeCorta(agora, id, nome, hp)
	local c, x, y = WBOT_Posicao()
	if c == nil or c == WBOT_GQ_CENA or WBOT_ASTAR_GRADE == nil or WBOT_ASTAR_GRADE[c] == nil then return false end
	if WBOT_ParedeId(agora, id) then return true end
	local d = WBOT_AlvoDist()
	if d == nil or d <= WBOT_PAREDE_PERTO or WBOT_ParedeBoss(c, nome) then WBOT.paredeP = nil return false end
	local lim = WBOT_PAREDE_CENAS[c]
	if lim and d > lim then
		WBOT_ParedeMarca(agora, id, WBOT_PAREDE_LONGE)
		WBOT_ParedeLog(agora, nome, x, y, d, "too far, not from here")
		return true
	end
	local eu = WBOT.time and WBOT.time.eu
	local P = WBOT.paredeP
	if P == nil or P.id ~= id or math.abs(x - P.x) + math.abs(y - P.y) > 1.5 or (P.hp ~= hp and not WBOT_ParedeOutroBate(agora, id)) then
		WBOT.paredeP = {id = id, x = x, y = y, hp = hp, t = agora}
		return false
	end
	P.hp = hp
	if eu == nil or (eu.chave ~= "monge" and eu.chave ~= "assassino") or agora - P.t < WBOT_PAREDE_PRESO then return false end
	WBOT.paredeP = nil
	WBOT_ParedeMarca(agora, id, WBOT_PAREDE_FORA)
	WBOT.paredeMeu = {id, agora}
	WBOT_ParedeLog(agora, nome, x, y, d, "cannot reach it, the team lets it go")
	return true
end

function WBOT_ParedeLog(agora, nome, x, y, d, txt)
	if agora < (WBOT.paredeLog or 0) then return end
	WBOT.paredeLog = agora + 5
	WBOT_Log(string.format("CAVE wall: %s from %d,%d (game distance %d): %s", tostring(nome), x, y, d, txt))
end

-- campo 26 do wbot_luta_<nome>.txt
function WBOT_ParedeGravar(agora)
	local p = WBOT.paredeMeu
	return p and agora - p[2] < 8 and p[1] or 0
end

function WBOT_ParedeLer(agora, linha)
	local n, v = 0, nil
	for w in string.gfind(linha or "", "%S+") do
		n = n + 1
		if n == 26 then v = tonumber(w) end
	end
	if v and v ~= 0 and not WBOT_ParedeId(agora, v) then WBOT_ParedeMarca(agora, v, WBOT_PAREDE_FORA - 5) end
end
