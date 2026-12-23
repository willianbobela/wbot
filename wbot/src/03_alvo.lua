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
	local tid, _, _, _, _, _, _, _, thp = uiUserGetTargetInfo()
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

-- pede um alvo. id de outro client sempre passa por WBOT_AlvoDeOutro (aliado nunca vira alvo). true = alvo e meu agora
function WBOT_AlvoPedir(agora, fonte, prio, id, segundos, motivo)
	id = tonumber(id)
	if id == nil or id == 0 then return false end
	if WBOT_IdAmigo and WBOT_IdAmigo(id) then return false end
	if WBOT.alvoBloq and (WBOT.alvoBloq[fonte] or 0) > agora then return false end   -- bloqueada pelo vigia
	local d = WBOT_AlvoDono(agora)
	if d and d.id ~= id and d.prio > prio then return false end
	-- apanhando: so ordem de prioridade maior que "apanhando" tira o mob que esta batendo
	local tid, _, _, _, _, _, _, _, thp = uiUserGetTargetInfo()
	if WBOT_Apanhando(agora) and tid and tid ~= 0 and tid ~= id and thp and thp > 0 and prio < WBOT_PRIO_APANHANDO then
		return false
	end
	if tid ~= id then pcall(uiUserSetTarget, id) end
	local nid, nnome, _, _, _, _, _, _, nhp = uiUserGetTargetInfo()
	if nid ~= id or nhp == nil or nhp <= 0 then return false end
	if WBOT_MobNunca(nnome) then   -- v2.202: nunca ataca (nem pedido do time)
		pcall(uiUserSetTarget, 0)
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
