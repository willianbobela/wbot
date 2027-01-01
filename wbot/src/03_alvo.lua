-- WBOT modulo 03_alvo: ARBITRO DO ALVO (v2.0).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)
--
-- Regra da casa: quem quer um alvo especifico (ajudar o lider, Follow, time na cave, acao da rota, duelo) PEDE com
-- WBOT_AlvoPedir(agora, fonte, prioridade, id, segundos, motivo). O pedido vale por alguns segundos e e renovado a cada
-- tick enquanto o motivo existe. Um pedido de prioridade menor nao tira o alvo de um de prioridade maior.
--
-- Os filtros da caca (objetivo ja completo, trava de mira, ignorados, "boss depois", alvo longe na rota) so podem soltar
-- um alvo de dono com prioridade MENOR que a deles: WBOT_AlvoProtegido(agora, prioridade_do_filtro).
--
-- WBOT.atacadoAte / WBOT.hpCaiuAte = SO "estou apanhando" (HP caindo). Antes o atacadoAte tambem era usado para
-- proteger o alvo escolhido pelo time, e o modo Quest lia isso como "apanhando": o membro alternava entre "Sync: helping
-- the leader" e "Fighting attackers first" a cada segundo (v1.190, testes do simulador).

-- ===== v2.238: UNICO lugar que fala com o jogo sobre o alvo =====
-- (print do usuario na espiral da Snake Cave e codigo do client: uiUserSetTarget so aceita id > 0; com 0 grava o erro
-- "vTargetId > 0" e nao faz nada). O bot "soltava" o alvo com 0 em mais de 50 lugares, o jogo continuava com o mob
-- selecionado e o tick seguinte o via vivo de novo: "Skipping unreachable target" por 60 s, corpo da fila sem abrir.
-- Agora WBOT_AlvoSet(0) marca o mob como solto e WBOT_AlvoInfo() responde "sem alvo" enquanto o jogo ainda o mostrar,
-- ate o TAB, outro alvo ou a morte dele. O jogo continua com ele selecionado de proposito: o proximo TAB passa ao
-- seguinte em vez de voltar ao mais perto.
function WBOT_AlvoInfo()
	local id, nome, nivel, a, b, c, d, icone, hp, maxhp = uiUserGetTargetInfo()
	if WBOT.alvoSolto then
		if id ~= WBOT.alvoSolto or not WBOT.ligado or (tonumber(hp) or 0) <= 0 then WBOT.alvoSolto = nil else return 0 end
	end
	return id, nome, nivel, a, b, c, d, icone, hp, maxhp
end

-- v3.12: o que esta selecionado na tela agora (clique do jogador), sem a regra do alvo largado
function WBOT_AlvoDoJogador()
	return uiUserGetTargetInfo()
end

function WBOT_AlvoSet(id)
	if id ~= nil and id ~= 0 then
		WBOT.alvoSolto = nil
		uiUserSetTarget(id)
		return
	end
	local tid, _, _, _, _, _, _, _, hp = uiUserGetTargetInfo()
	if tid == nil or tid == 0 then return end
	if (tonumber(hp) or 0) > 0 then
		-- largado vivo: nao e "matei" nem corpo para abrir
		if WBOT.alvoLuta == tid then WBOT.alvoLuta = nil end
		if WBOT.ultimoAlvo == tid then WBOT.ultimoAlvo = nil end
		WBOT.alvoSolto = tid
	end
end

function WBOT_AlvoTab()
	WBOT.alvoSolto = nil
	uiSendTestEvent("TargetNearestEnemy")
end

WBOT_PRIO_APANHANDO = 90   -- mob batendo em mim (HP caindo)
WBOT_PRIO_TIME = 70        -- ordem do time: ajudar o lider, Follow, time na cave, Defend
WBOT_PRIO_ACAO = 60        -- acao da rota da cave (boss, matar), duelo de quest
WBOT_PRIO_QUEST = 40       -- filtro de objetivo da quest
WBOT_PRIO_TRAVA = 30       -- trava de mira
WBOT_PRIO_TAB = 10         -- TAB comum

-- o alvo atual tem dono valido? -> {fonte, prio, id, ate, motivo} ou nil
function WBOT_AlvoDono(agora)
	local d = WBOT.alvoDono
	if d == nil then return nil end
	if agora >= d.ate then WBOT.alvoDono = nil return nil end
	local tid, _, _, _, _, _, _, _, thp = WBOT_AlvoInfo()
	if tid ~= d.id or thp == nil or thp <= 0 then WBOT.alvoDono = nil return nil end
	return d
end

function WBOT_AlvoDonoPrio(agora)
	local d = WBOT_AlvoDono(agora)
	return d and d.prio or 0
end

-- true = um filtro de prioridade "prio" NAO pode soltar o alvo atual
function WBOT_AlvoProtegido(agora, prio)
	return WBOT_AlvoDonoPrio(agora) >= prio
end

-- v2.202 (print do usuario: o time em Follow atacando "Santa Mushroom", mob de evento de Natal que so ataca se for
-- atacado; "nao e pra atacar eles"): mobs que o bot nunca ataca, em modo nenhum (nem o alvo do seguido, nem a defesa
-- do time, nem o TAB). Outros: acrescentar o nome aqui.
WBOT_MOB_NUNCA = {
	["Santa Mushroom"] = true,
}
WBOT_MOB_NUNCA_IGNORA = 30   -- s ignorando o mob de WBOT_MOB_NUNCA que o TAB pegou

function WBOT_MobNunca(nome)
	return nome ~= nil and WBOT_MOB_NUNCA[tostring(nome)] == true
end

-- v2.202: mob que so ataca se for atacado (npc_rebirth IsActive = 0; WBOT_PASSIVOS, gerado por
-- ferramentas/evtool/wbot_passivos.py). Quem segue (Follow) nao puxa esses mobs pelo TAB nem pela defesa do time; so
-- ataca se for o alvo do seguido.
function WBOT_MobPassivo(nome)
	return nome ~= nil and WBOT_PASSIVOS ~= nil and WBOT_PASSIVOS[tostring(nome)] ~= nil
end

-- estou apanhando de verdade (HP caiu nos ultimos WBOT_Q_ATACADO s)
function WBOT_Apanhando(agora)
	return agora < (WBOT.hpCaiuAte or 0)
end

-- v2.239 (usuario: "o fight back parou de funcionar na cave"): mob que eu estou ferindo (a vida dele caiu nos ultimos
-- WBOT_FERINDO s) = briga em andamento: os filtros da cave nao largam no meio so porque ele ficou uns segundos sem me
-- acertar. Mob inalcancavel nao entra: a vida dele nao cai.
WBOT_FERINDO = 5
function WBOT_AlvoFerindo(agora, id)
	return id ~= nil and id ~= 0 and WBOT.followTId == id and agora - (WBOT.followTCaiu or -999) < WBOT_FERINDO
end

-- pede um alvo. id de outro client sempre passa por WBOT_AlvoDeOutro (aliado nunca vira alvo). true = alvo e meu agora
function WBOT_AlvoPedir(agora, fonte, prio, id, segundos, motivo)
	id = tonumber(id)
	if id == nil or id == 0 then return false end
	if WBOT_IdAmigo and WBOT_IdAmigo(id) then return false end
	if WBOT.alvoBloq and (WBOT.alvoBloq[fonte] or 0) > agora then return false end   -- bloqueada pelo vigia
	if WBOT_ParedeId(agora, id) then return false end   -- v2.279
	local d = WBOT_AlvoDono(agora)
	if d and d.id ~= id and d.prio > prio then return false end
	-- apanhando: so ordem de prioridade maior que "apanhando" tira o mob que esta batendo
	local tid, _, _, _, _, _, _, _, thp = WBOT_AlvoInfo()
	if WBOT_Apanhando(agora) and tid and tid ~= 0 and tid ~= id and thp and thp > 0 and prio < WBOT_PRIO_APANHANDO then
		return false
	end
	if tid ~= id then pcall(WBOT_AlvoSet, id) end
	local nid, nnome, _, _, _, _, _, _, nhp = WBOT_AlvoInfo()
	if nid ~= id or nhp == nil or nhp <= 0 then return false end
	if WBOT_MobNunca(nnome) then   -- v2.202: nunca ataca (nem pedido do time)
		pcall(WBOT_AlvoSet, 0)
		return false
	end
	if WBOT_ParedeCorta(agora, id, nnome, nhp) then   -- v2.279: do outro lado da parede da cave
		pcall(WBOT_AlvoSet, 0)
		return false
	end
	WBOT.alvoDono = {fonte = fonte, prio = prio, id = id, ate = agora + (segundos or 1.5), motivo = motivo}
	WBOT.ultLuta = agora
	return true
end

-- solta o pedido de uma fonte (ex.: o time mandou parar)
function WBOT_AlvoLargar(fonte)
	if WBOT.alvoDono and WBOT.alvoDono.fonte == fonte then WBOT.alvoDono = nil end
end

-- ===== VIGIA DE LOOP (v2.0) =====
-- Guarda o estado final de cada tick (o ultimo WBOT_Estado; numeros viram N). Se o MESMO par de estados se alterna
-- WBOT_VIGIA_TROCAS vezes em WBOT_VIGIA_JANELA s, e loop: registra "LOOP a <-> b" no wbot_follow_<nome>.txt (log
-- sempre ligado), mostra no status e bloqueia por WBOT_VIGIA_BLOQUEIO s a fonte que era dona do alvo (o arbitro
-- recusa os pedidos dela). Nada fica preso para sempre, e o log diz quem brigou com quem.
WBOT_VIGIA_JANELA = 20
WBOT_VIGIA_TROCAS = 12
WBOT_VIGIA_BLOQUEIO = 30

function WBOT_Vigia(agora)
	local e = WBOT.estadoTick
	WBOT.estadoTick = nil
	if e == nil then return end
	e = string.gsub(tostring(e), "%d+", "N")
	local V = WBOT.vigia
	if V == nil then V = {trocas = {}}; WBOT.vigia = V end
	if e == V.ult then return end
	local ant = V.ult
	V.ult = e
	if ant == nil then return end
	local a, b = ant, e
	if b < a then a, b = b, a end
	table.insert(V.trocas, {agora, a, b})
	while V.trocas[1] and agora - V.trocas[1][1] > WBOT_VIGIA_JANELA do table.remove(V.trocas, 1) end
	local n = 0
	for _, t in ipairs(V.trocas) do
		if t[2] == a and t[3] == b then n = n + 1 end
	end
	if n < WBOT_VIGIA_TROCAS then return end
	V.trocas = {}
	local d = WBOT.alvoDono
	local msg = string.format("LOOP %s <-> %s (%d in %d s)", a, b, n, WBOT_VIGIA_JANELA)
	if d then
		WBOT.alvoBloq = WBOT.alvoBloq or {}
		WBOT.alvoBloq[d.fonte] = agora + WBOT_VIGIA_BLOQUEIO
		WBOT.alvoDono = nil
		msg = msg .. "; target source " .. tostring(d.fonte) .. " blocked " .. WBOT_VIGIA_BLOQUEIO .. " s"
	end
	V.ultLoop = {agora, msg}
	if WBOT_Log then pcall(WBOT_Log, msg) end
end
