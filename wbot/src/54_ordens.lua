-- WBOT modulo 54_ordens: ordens do menu ao lado do retrato (53_menutime) para o WBOT de um membro do time (v2.234/235).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)
-- Pedido do usuario (caves e boss elite): posicionar cada personagem sem trocar de janela.
--   Come  = vem ate mim (qualquer distancia, sem lutar no caminho); chega e espera WBOT_VEM_ESPERA s ao meu lado;
--   Hold  = marca a posicao onde ele esta e fica parado ali (nao segue, nao caca, nao faz quest, nao sai para vender);
--           cura quem esta ao alcance, usa pocao e so se defende; Free = solta;
--   Reset = recarrega o WBOT dele (igual ao -wbotr) e da Start de novo, estivesse ligado ou parado.
-- v2.235: Attack = ataca o alvo que eu selecionei (tambem em Hold, depois volta ao ponto); Follow = liga/desliga o
--   Follow em mim; Mount = monta/desce; Start/Stop; Back = para de atacar, se afasta de mim (o boss esta comigo) e fica
--   ali em Hold; Mail / Sell = Go mail / Go sell e volta. Mail e Sell ficam desligados com o membro dentro de cave
--   (menos na Guild Demesne, WBOT_GQ_CENA).
-- O clique grava ui/wbot_ordem_<membro>.txt = "id TAB os.time TAB ordem TAB quem mandou TAB cena TAB x TAB y"; o WBOT do
-- membro le, apaga e obedece uma vez, so se quem mandou esta no time dele. Mesmo PC / mesma pasta (como o Follow).
WBOT_ORDEM_VALE = 15       -- s: ordem mais velha que isso nao vale
WBOT_VEM_CHEGOU = 3
WBOT_VEM_ESPERA = 15       -- s parado ao lado depois de chegar (tempo de clicar em Hold)
WBOT_VEM_MAX = 300
WBOT_SEGURA_PERTO = 1.5    -- mais longe que isso do ponto marcado = volta (fora de luta)
WBOT_SEGURA_FOLGA = 5      -- lutando com quem bate nele: no maximo isso longe do ponto
WBOT_ORDEM_NOMES = {vem = "come to me", segura = "hold position", solta = "free to move", reset = "reset and start",
	ataca = "attack my target", segue = "follow me on/off", monta = "mount", desce = "dismount", liga = "start", desliga = "stop",
	recua = "back away", vende = "go sell and come back", correio = "go mail and come back", cancela = "cancel the trip",
	refaz = "leave the team and join again"}
WBOT_ORDEM_PRIO = 95          -- acima de WBOT_PRIO_APANHANDO: o alvo mandado vale mesmo com outro mob batendo
WBOT_ATACA_PROCURA = 30       -- s procurando o alvo mandado (vai ate quem mandou)
WBOT_RECUA_MIN = 12
WBOT_RECUA_MAX = 20
WBOT_RECUA_QUIETO = 10        -- s sem revidar depois de recuar
WBOT_VOLTA_MAX = 600

function WBOT_OrdemArq(nome)
	local limpo = WBOT_NomeArq(nome)
	return WBOT_CFG_DIR .. "wbot_ordem_" .. limpo .. ".txt"
end

-- quem clica
function WBOT_OrdemMandar(nome, ordem, extra, quieto)
	local eu = WBOT_CfgNome()
	local c, x, y = WBOT_Posicao()
	if nome == nil or eu == nil or c == nil or io == nil or io.open == nil then return false end
	WBOT_ORDEM_N = (WBOT_ORDEM_N or 0) + 1
	local ok, f = pcall(io.open, WBOT_OrdemArq(nome), "w")
	if not ok or f == nil then return false end
	f:write(string.format("%s-%d-%d\t%d\t%s\t%s\t%d\t%d\t%d\t%s\n", eu, os.time(), WBOT_ORDEM_N, os.time(), ordem, eu, c,
		math.floor(x + 0.5), math.floor(y + 0.5), tostring(extra or 0)))
	f:close()
	if WBOT_Log then pcall(WBOT_Log, "ORDER to " .. nome .. ": " .. WBOT_ORDEM_NOMES[ordem]) end
	if not quieto then uiClientMsg("WBOT: " .. nome .. ": " .. WBOT_ORDEM_NOMES[ordem], true) end
	return true
end

function WBOT_OrdemMembro(nome)
	for n = 1, 4 do
		local m = WBOT_FollowMembro(n)
		if m and m.nome == nome then return m end
	end
	return nil
end

function WBOT_OrdemSoltar(aviso)
	local S = WBOT.segura
	if S == nil then return end
	WBOT.segura = nil
	WBOT_IrFim()
	if S.ini then WBOT.ini = S.ini end        -- ponto de caca de antes
	if aviso then
		uiClientMsg("WBOT: " .. aviso, true)
		if WBOT_Log then pcall(WBOT_Log, "ORDER " .. aviso) end
	end
end

-- resposta curta para quem mandou (aparece no chat dele)
function WBOT_OrdemRespArq(nome)
	return (string.gsub(WBOT_OrdemArq(nome), "wbot_ordem_", "wbot_resp_"))
end

function WBOT_OrdemResponder(de, txt)
	if WBOT_Log then pcall(WBOT_Log, "ORDER answer to " .. tostring(de) .. ": " .. txt) end
	local ok, f = pcall(io.open, WBOT_OrdemRespArq(de), "a")
	if ok and f then
		f:write(string.format("%d\t%s: %s\n", os.time(), tostring(WBOT_CfgNome()), txt))
		f:close()
	end
end

function WBOT_OrdemRespLer(eu)
	local ok, f = pcall(io.open, WBOT_OrdemRespArq(eu), "r")
	if not ok or f == nil then return end
	local ls = {}
	local l = f:read("*l")
	while l do table.insert(ls, l); l = f:read("*l") end
	f:close()
	if table.getn(ls) == 0 then return end
	local ok2, g = pcall(io.open, WBOT_OrdemRespArq(eu), "w")
	if ok2 and g then g:close() end
	for _, v in ipairs(ls) do
		local _, _, t, txt = string.find(v, "^(%d+)\t(.+)$")
		if t and math.abs(os.time() - tonumber(t)) <= WBOT_ORDEM_VALE then uiClientMsg("WBOT: " .. txt, true) end
	end
end

-- quem recebe (OnUpdate, bot ligado ou parado)
function WBOT_OrdemTick(agora)
	if agora < (WBOT.ordemProx or 0) then return end
	WBOT.ordemProx = agora + 0.5
	local eu = WBOT_CfgNome()
	if eu == nil or io == nil or io.open == nil then return end
	pcall(WBOT_OrdemRespLer, eu)
	local ok, f = pcall(io.open, WBOT_OrdemArq(eu), "r")
	if not ok or f == nil then return end
	local l = f:read("*l") or ""
	f:close()
	local _, _, id, t, ordem, de, c, x, y = string.find(l, "^([^\t]+)\t(%d+)\t(%a+)\t([^\t]+)\t(%-?%d+)\t(%-?%d+)\t(%-?%d+)")
	if id == nil or id == WBOT_ORDEM_ID then return end
	WBOT_ORDEM_ID = id                          -- global: sobrevive ao Reset (nao repete a ordem)
	local ok2, g = pcall(io.open, WBOT_OrdemArq(eu), "w")
	if ok2 and g then g:close() end
	if WBOT_ORDEM_NOMES[ordem] == nil or math.abs(os.time() - tonumber(t)) > WBOT_ORDEM_VALE then return end
	if WBOT_OrdemMembro(de) == nil then
		if WBOT_Log then pcall(WBOT_Log, "ORDER from " .. de .. " ignored: not in my team") end
		return
	end
	if WBOT_Log then pcall(WBOT_Log, "ORDER from " .. de .. ": " .. WBOT_ORDEM_NOMES[ordem]) end
	if ordem == "reset" then return WBOT_OrdemReset() end
	if ordem == "refaz" then   -- v2.257
		local _, _, rid = string.find(l, "\t(%d+)$")
		return WBOT_RefazMembro(agora, de, tonumber(rid))
	end
	local _, _, extra = string.find(l, "\t([^\t]*)$")
	c, x, y = tonumber(c), tonumber(x), tonumber(y)
	if ordem == "ataca" then return WBOT_OrdemAtacaComecar(agora, de, tonumber(extra), c, x, y) end
	if ordem == "segue" then return WBOT_OrdemSegue(agora, de) end
	if ordem == "monta" or ordem == "desce" then return WBOT_OrdemMontaComecar(agora, de, ordem == "monta") end
	if ordem == "liga" then return WBOT_OrdemLiga() end
	if ordem == "desliga" then return WBOT_OrdemDesliga(de) end
	if ordem == "vende" or ordem == "correio" then return WBOT_OrdemIr(agora, de, ordem == "vende" and "vender" or "correio") end
	if ordem == "cancela" then
		if WBOT.bolsa then pcall(WBOT_BolsaCancelar, agora) end
		return
	end
	WBOT_OrdemAtacaFim()
	WBOT.vem, WBOT.recua, WBOT.ordemVolta, WBOT.montaJob = nil, nil, nil, nil
	if ordem == "recua" then return WBOT_OrdemRecuaComecar(agora, de, c, x, y) end
	if ordem == "solta" then return WBOT_OrdemSoltar("free to move (" .. de .. ")") end
	WBOT_OrdemSoltar()
	-- larga o que estava indo fazer
	if WBOT.bolsa and WBOT_BolsaCancelar then pcall(WBOT_BolsaCancelar, agora) end
	if WBOT.qProx and WBOT.qProx.follow then WBOT.qProx = nil end
	WBOT.loot, WBOT.voltando, WBOT.voltaLuta = nil, false, false
	WBOT_IrFim()
	WBOT_PerseguirFim()
	local mc, mx, my = WBOT_Posicao()
	if mc == nil then return end
	if ordem == "segura" then
		WBOT.segura = {c = mc, x = mx, y = my, de = de, ini = WBOT.ini}
		pcall(WBOT_Andar, "ordem:parar", mc, mx, my)
		uiClientMsg(string.format("WBOT: holding at %d,%d (%s)", math.floor(mx), math.floor(my), de), true)
		return
	end
	pcall(WBOT_AlvoSet, 0)
	WBOT.follow = {nome = de}                   -- viagem propria (teleporte, passagem por NPC, trilha)
	WBOT.vem = {nome = de, c = tonumber(c), x = tonumber(x), y = tonumber(y), ate = agora + WBOT_VEM_MAX}
end

-- recarrega e liga: 00_base le o WBOT_ORDEM_RELIGAR (bot parado) ou o proprio estado (bot ligado) e o tick da Start
function WBOT_OrdemReset()
	WBOT_ORDEM_RELIGAR = {t = os.time(), quest = WBOT.modoQuest, rota = WBOT.qPorRota, semCave = WBOT.ligado and WBOT.caveRun == nil}
	WBOT_ActRecarregar()
end

function WBOT_OrdemVemFim(motivo)
	WBOT.vem, WBOT.follow = nil, nil
	WBOT_IrFim()
	WBOT_PerseguirFim()
	if WBOT_Log then pcall(WBOT_Log, "ORDER come: " .. motivo) end
end

-- "vem ate mim"; true = cuidou do tick
function WBOT_OrdemVir(agora)
	local V = WBOT.vem
	if V == nil then return false end
	if agora > V.ate then WBOT_OrdemVemFim("gave up") return false end
	local _, pos = WBOT_FollowLerLuta(agora, V.nome)
	if pos then V.c, V.x, V.y = pos[1], pos[2], pos[3] end
	local c, x, y = WBOT_Posicao()
	if c == nil then return true end
	if V.chegou then
		if agora - V.chegou > WBOT_VEM_ESPERA or agora < (WBOT.hpCaiuAte or 0) then
			WBOT_OrdemVemFim("done")
			return false
		end
		WBOT_Estado(string.format("Next to %s: waiting %d s (Hold keeps me here)", V.nome, math.ceil(WBOT_VEM_ESPERA - (agora - V.chegou))))
		return true
	end
	local d = 99999
	if c == V.c then d = math.sqrt((x - V.x) * (x - V.x) + (y - V.y) * (y - V.y)) end
	if d <= WBOT_VEM_CHEGOU then
		V.chegou = agora
		WBOT.hpCaiuAte = nil                    -- pancada do caminho nao conta
		WBOT_IrFim()
		WBOT_PerseguirFim()
		pcall(WBOT_Andar, "ordem:parar", c, x, y)
		if WBOT_Log then pcall(WBOT_Log, "ORDER come: next to " .. V.nome) end
		return true
	end
	local m = WBOT_OrdemMembro(V.nome) or {nome = V.nome, online = true}
	m.c, m.x, m.y = V.c, V.x, V.y
	if WBOT.follow == nil or WBOT.follow.nome ~= V.nome then WBOT.follow = {nome = V.nome} end
	local F = WBOT.follow
	if pos then pcall(WBOT_FollowTrilhaAdd, agora, F, m) end
	WBOT.followMontadoAte = agora + 1.5
	WBOT_FollowIr(agora, m, F, c, x, y)
	if not F.tele and not F.npcV then
		WBOT_Estado(string.format("Coming to %s (%s)", V.nome, d >= 99999 and "other map" or tostring(math.floor(d))))
	end
	return true
end

-- "Hold"; true = cuidou do tick (parado), "luta" = esta se defendendo (a caca normal luta perto do ponto)
function WBOT_OrdemSegurar(agora)
	local S = WBOT.segura
	if S == nil then return false end
	local c, x, y = WBOT_Posicao()
	if c == nil then return true end
	if c ~= S.c then
		WBOT_OrdemSoltar("left the map: hold cancelled")
		return false
	end
	WBOT.corre, WBOT.voltando, WBOT.voltaLuta, WBOT.voltaAposMorte = nil, false, false, false
	WBOT.ini = {S.c, S.x, S.y}
	local d = math.sqrt((x - S.x) * (x - S.x) + (y - S.y) * (y - S.y))
	local pancada = WBOT_FollowApanhando(agora) and agora >= (S.semLutaAte or 0)   -- v2.235: recuou = nao revida logo
	if d <= WBOT_SEGURA_FOLGA and (pancada or WBOT_FollowLootPendente()) then
		WBOT.followAte = agora + 1              -- sem range nem trava de mira
		WBOT.followMontadoAte = nil
		if pancada then
			WBOT.followSoAlvo = nil
			WBOT.followSemPassivo = {ate = agora + 0.6}
			WBOT.followSoLuta = {ate = agora + 0.6}      -- so quem ja esta em combate
			WBOT_FollowDefesaInicio(agora)
		else
			WBOT.followSoAlvo = {ate = agora + 0.6}      -- so abre o corpo
		end
		return "luta"
	end
	pcall(WBOT_FollowSoltaParado, agora, "holding position")
	local tid, _, _, _, _, _, _, _, thp = WBOT_AlvoInfo()
	if tid and tid ~= 0 and thp and thp > 0 and not WBOT_IdAmigo(tid) then pcall(WBOT_AlvoSet, 0) end
	if d > WBOT_SEGURA_PERTO then
		if WBOT_AstarIr(agora, "ordem:hold", c, S.x, S.y) == "sem" then WBOT_Perseguir(agora, "ordem:hold", c, S.x, S.y) end
		WBOT_Estado(string.format("Hold: back to %d,%d (%d)", math.floor(S.x), math.floor(S.y), math.floor(d)))
		return true
	end
	WBOT_IrFim()
	if WBOT_Descanso(agora, false, 0) then return true end
	WBOT_Estado(string.format("Holding at %d,%d", math.floor(S.x), math.floor(S.y)))
	return true
end

-- campo 20 do wbot_luta_<nome>.txt: 1 = parado no ponto (Hold), 2 = vindo
function WBOT_OrdemEstado()
	if WBOT.segura then return 1 end
	if WBOT.vem then return 2 end
	return 0
end

-- campos 21-23 do wbot_luta_<nome>.txt (v2.235): bot ligado, quem eu sigo (WBOT_OrdemSoma do nome), ida da bolsa em
-- andamento (1 vender, 2 armazem, 3 correio, 9 outra)
function WBOT_OrdemSoma(nome)
	local s = 0
	for i = 1, string.len(nome or "") do s = math.mod(s * 31 + string.byte(nome, i), 1000003) end
	return s + 1
end

function WBOT_OrdemCampos()
	local seg = 0
	if WBOT_FollowLigado() then
		local n = WBOT_FollowAlvoN()
		local m = n and WBOT_FollowMembro(n)
		if m and m.nome then seg = WBOT_OrdemSoma(m.nome) end
	end
	local ida = 0
	if WBOT.bolsa then ida = WBOT_BOLSA_COD[WBOT.bolsa.so or WBOT.bolsa.fase or ""] or 9 end
	return WBOT.ligado and 1 or 0, seg, ida
end

function WBOT_OrdemCampo(nome, k)
	local ls = WBOT_LerLinhas(WBOT_FollowArq(nome), 1)
	local n = 0
	for v in string.gfind((ls and ls[1]) or "", "%-?%d+") do
		n = n + 1
		if n == k then return tonumber(v) end
	end
	return nil
end

function WBOT_OrdemEstadoDe(nome)
	return WBOT_OrdemCampo(nome, 20) or 0
end

-- Mail / Sell nao valem dentro de cave (Guild Demesne pode)
function WBOT_OrdemCave(c)
	if c == nil or c == WBOT_GQ_CENA then return false end
	return WBOT_FollowEhCave(c) or WBOT_FollowNaCave(c)
end

-- ===== Attack =====
function WBOT_OrdemAtacaComecar(agora, de, id, c, x, y)
	if not WBOT.ligado then return WBOT_OrdemResponder(de, "the bot is stopped") end
	if id == nil or id == 0 then return end
	if WBOT.bolsa then pcall(WBOT_BolsaCancelar, agora) end
	local ini = WBOT.ini
	if WBOT.ataca then ini = WBOT.ataca.ini end
	WBOT.vem, WBOT.recua, WBOT.ordemVolta, WBOT.montaJob = nil, nil, nil, nil
	WBOT_IrFim()
	WBOT.ataca = {id = id, de = de, c = c, x = x, y = y, ini = ini, desde = agora}
end

function WBOT_OrdemAtacaFim(motivo)
	local A = WBOT.ataca
	if A == nil then return end
	WBOT.ataca = nil
	WBOT_AlvoLargar("ordem:ataca")
	WBOT_IrFim()
	if A.ini and not WBOT.segura then WBOT.ini = A.ini end
	if motivo and WBOT_Log then pcall(WBOT_Log, "ORDER attack: " .. motivo) end
end

-- true = cuidou do tick; "luta" = a caca normal ataca o alvo mandado
function WBOT_OrdemAtacar(agora)
	local A = WBOT.ataca
	if A == nil then return false end
	local tid, _, _, _, _, _, _, _, thp = WBOT_AlvoInfo()
	if A.visto and tid == A.id and thp and thp <= 0 then
		WBOT_OrdemAtacaFim("target dead")
		return false
	end
	local c, x, y = WBOT_Posicao()
	if c == nil then return true end
	if WBOT_AlvoPedir(agora, "ordem:ataca", WBOT_ORDEM_PRIO, A.id, 2, "order of " .. A.de) then
		if not A.visto then WBOT_IrFim() end
		A.visto, A.vistoT = true, agora
		WBOT.ini = {c, x, y}
		WBOT.voltando, WBOT.voltaLuta, WBOT.voltaAposMorte = false, false, false
		WBOT.followAte = agora + 1              -- sem range nem trava de mira
		WBOT.followMontadoAte, WBOT.followSoAlvo, WBOT.followSoLuta, WBOT.followSemPassivo = nil, nil, nil, nil
		return "luta"
	end
	if A.visto then
		if agora - A.vistoT > 2 then WBOT_OrdemAtacaFim("target gone") return false end
		return true
	end
	if agora - A.desde > WBOT_ATACA_PROCURA or c ~= A.c then
		WBOT_OrdemResponder(A.de, "cannot find your target")
		WBOT_OrdemAtacaFim("target not found")
		return false
	end
	local _, pos = WBOT_FollowLerLuta(agora, A.de)      -- longe do alvo: chega perto de quem mandou
	if pos and pos[1] == c then A.x, A.y = pos[2], pos[3] end
	if (x - A.x) * (x - A.x) + (y - A.y) * (y - A.y) > 9 then
		if WBOT_AstarIr(agora, "ordem:ataca", c, A.x, A.y) == "sem" then WBOT_Perseguir(agora, "ordem:ataca", c, A.x, A.y) end
	end
	WBOT_Estado("Going to " .. A.de .. "'s target")
	return true
end

-- ===== Back =====
function WBOT_OrdemRecuaComecar(agora, de, c, x, y)
	if not WBOT.ligado then return WBOT_OrdemResponder(de, "the bot is stopped") end
	local ini = (WBOT.segura and WBOT.segura.ini) or WBOT.ini
	WBOT_OrdemSoltar()
	if WBOT.bolsa then pcall(WBOT_BolsaCancelar, agora) end
	WBOT.loot, WBOT.voltando, WBOT.voltaLuta, WBOT.alvoDono = nil, false, false, nil
	WBOT_IrFim()
	WBOT_PerseguirFim()
	pcall(WBOT_AlvoSet, 0)
	local mc, mx, my = WBOT_Posicao()
	if mc == nil then return end
	local _, _, _, _, _, _, _, _, _, _, area = WBOT_FollowLerLuta(agora, de)
	local quer = math.min(WBOT_RECUA_MAX, math.max(WBOT_RECUA_MIN, (area or 0) + 3))
	local dx, dy = mx - x, my - y
	local d = math.sqrt(dx * dx + dy * dy)
	if mc ~= c or d > quer then quer = 0 end            -- ja esta longe: so fica quieto ali
	if d < 0.5 then dx, dy, d = 1, 0, 1 end
	WBOT.recua = {de = de, ini = ini, x = x, y = y, ang = math.atan2(dy, dx), quer = quer, k = 0, ate = agora + 15}
end

-- lado livre: para tras; bateu na parede = vira 30, 60, 90... graus
WBOT_RECUA_LADOS = {0, 30, -30, 60, -60, 90, -90, 120, -120, 150, -150}
function WBOT_OrdemRecuar(agora)
	local R = WBOT.recua
	if R == nil then return false end
	local c, x, y = WBOT_Posicao()
	if c == nil then return true end
	local d = math.sqrt((x - R.x) * (x - R.x) + (y - R.y) * (y - R.y))
	if d >= R.quer - 1 or agora > R.ate or R.k > table.getn(WBOT_RECUA_LADOS) then
		WBOT.recua = nil
		WBOT.segura = {c = c, x = x, y = y, de = R.de, ini = R.ini, semLutaAte = agora + WBOT_RECUA_QUIETO}
		pcall(WBOT_Andar, "ordem:parar", c, x, y)
		if WBOT_Log then pcall(WBOT_Log, string.format("ORDER back: holding at %d,%d (%d from %s)", math.floor(x), math.floor(y), math.floor(d), R.de)) end
		return true
	end
	if R.k == 0 or agora - R.t > 1.5 then
		local andou = R.k > 0 and math.sqrt((x - R.ux) * (x - R.ux) + (y - R.uy) * (y - R.uy)) or 0
		if andou < 1.5 then                             -- parado: tenta outro lado
			local G = WBOT_AstarGrade(c)
			local gx, gy
			repeat
				R.k = R.k + 1
				local g = WBOT_RECUA_LADOS[R.k]
				if g == nil then return true end        -- sem saida: fica onde esta (acima, no proximo tick)
				local a = R.ang + g * math.pi / 180
				gx, gy = R.x + math.cos(a) * R.quer, R.y + math.sin(a) * R.quer
			until G == nil or WBOT_AstarReta(G, x, y, gx, gy, 1.5)
			WBOT_Andar("ordem:recua", c, gx, gy)
		end
		R.t, R.ux, R.uy = agora, x, y
	end
	WBOT_Estado(string.format("Backing away from the boss (%d)", math.floor(d)))
	return true
end

-- ===== Follow / Start / Stop =====
function WBOT_OrdemSegue(agora, de)
	local n
	for i = 1, 4 do
		local m = WBOT_FollowMembro(i)
		if m and m.nome == de then n = i end
	end
	if n == nil then return end
	local liga = not (WBOT_FollowLigado() and WBOT_FollowAlvoN() == n)
	WBOT.follow, WBOT.followPessoa, WBOT.followMontadoAte = nil, nil, nil
	WBOT_SetCfg("WBotFollow", liga and "1" or "0")
	if liga then WBOT_SetCfg("WBotFollowAlvo", tostring(n)) end
	WBOT_FollowCarregar()
	local c, x, y = WBOT_Posicao()
	if not liga then
		WBOT_IrFim()
		WBOT_PerseguirFim()
		if c and WBOT.segura == nil then WBOT.ini = {c, x, y} end     -- fica por aqui
		return WBOT_OrdemResponder(de, "Follow off")
	end
	WBOT_OrdemAtacaFim()
	WBOT.vem, WBOT.recua, WBOT.ordemVolta = nil, nil, nil
	WBOT_OrdemSoltar()
	if WBOT.ligado and (WBOT.modoQuest or WBOT.caveRun or WBOT.huntIr) then WBOT_Desligar("Follow " .. de) end
	if not WBOT.ligado then WBOT_RELIGAR = {segue = true} end         -- o OnUpdate da o Start
	WBOT_OrdemResponder(de, "following you")
end

function WBOT_OrdemLiga()
	if WBOT.ligado then return end
	local M = WBOT.modoAntes or {}
	WBOT_RELIGAR = {quest = M.quest, rota = M.rota, soFay = M.soFay}
end

function WBOT_OrdemDesliga(de)
	WBOT.ordemVolta, WBOT.montaJob, WBOT_RELIGAR = nil, nil, nil
	if WBOT.bolsa then pcall(WBOT_BolsaCancelar, WBOT_Agora()) end
	if WBOT.ligado then WBOT_Desligar("Stopped by " .. de) end
	WBOT.vem = nil
	local c, x, y = WBOT_Posicao()
	if c then pcall(WBOT_Andar, "ordem:parar", c, x, y) end
end

-- ===== Mount =====
function WBOT_OrdemMontaComecar(agora, de, quer)
	if WBOT_Montado() == quer then return end
	if WBOT_MontaTecla() == nil then return WBOT_OrdemResponder(de, "no 'Mount / key' set") end
	if quer and not WBOT_MontaPode() then return WBOT_OrdemResponder(de, "this mount does not work in caves (+7 needed)") end
	WBOT.montaJob = {quer = quer, de = de, n = 0, ate = agora + 30}
end

-- true = parado montando / descendo
function WBOT_OrdemMontar(agora)
	local J = WBOT.montaJob
	if J == nil then return false end
	if WBOT_Montado() == J.quer then
		WBOT.montaJob = nil
		WBOT.montaManual = {quer = J.quer}           -- o "Sync Mount" do Follow nao desfaz enquanto o seguido nao mudar
		return false
	end
	if agora >= J.ate or (J.n >= 3 and agora >= J.prox) then
		WBOT.montaJob = nil
		WBOT_OrdemResponder(J.de, J.quer and "could not mount" or "could not dismount")
		return false
	end
	if J.quer and WBOT_EmBatalha(agora) then return false end          -- monta quando a luta acabar
	if J.prox == nil then
		J.prox = agora + 0.6
		local c, x, y = WBOT_Posicao()
		if c then pcall(WBOT_Andar, "ordem:parar", c, x, y) end
	elseif agora >= J.prox then
		J.n = J.n + 1
		J.prox = agora + (J.quer and WBOT_MontaEspera() or WBOT_DESMONTAR_ESPERA)
		if not WBOT_ApertarMontaria(WBOT_MontaTecla()) then J.n = 3 end
	end
	WBOT_Estado(J.quer and "Mounting (order)" or "Dismounting (order)")
	return true
end

-- ===== Sell / Mail =====
function WBOT_OrdemIr(agora, de, fase)
	local c, x, y = WBOT_Posicao()
	if c == nil then return end
	if WBOT_OrdemCave(c) then return WBOT_OrdemResponder(de, "cannot go: I am in a cave") end
	if WBOT.bolsa then pcall(WBOT_BolsaCancelar, agora) end
	local S = WBOT.segura
	WBOT.bolsaTxt = nil
	local ini = WBOT.ini
	if S and S.ini then WBOT.ini = S.ini end          -- a ida guarda o ponto de caca de antes do Hold
	if not WBOT_BolsaIrAgora(fase) then
		WBOT.ini = ini
		return WBOT_OrdemResponder(de, WBOT.bolsaTxt or "nothing to do")
	end
	WBOT_OrdemAtacaFim()
	WBOT.vem, WBOT.recua, WBOT.montaJob, WBOT.segura, WBOT.loot = nil, nil, nil, nil, nil
	WBOT_IrFim()
	WBOT_PerseguirFim()
	WBOT.follow = nil
	-- Hold, bot parado ou Guild Demesne: volta ao lugar exato; senao o bot volta sozinho (Follow, quest, ponto de caca)
	local V0 = WBOT.ordemVolta                     -- ainda voltando da ida anterior: o lugar e o de antes
	WBOT.ordemVolta = nil
	if V0 then
		V0.ate = nil
		WBOT.ordemVolta = V0
	elseif S or not WBOT.ligado or (c == WBOT_GQ_CENA and not WBOT_FollowLigado()) then
		WBOT.ordemVolta = {c = S and S.c or c, x = S and S.x or x, y = S and S.y or y, hold = S}
	end
	WBOT_OrdemResponder(de, fase == "vender" and "going to sell" or "going to mail")
end

-- viagem ate um ponto pelo caminho do Follow (teleportes, Janitor da Guild Demesne, A*)
function WBOT_OrdemViajar(agora, chave, c, x, y)
	local mc, mx, my = WBOT_Posicao()
	if mc == nil then return end
	if WBOT.follow == nil or WBOT.follow.nome ~= chave then WBOT.follow = {nome = chave} end
	WBOT.ordemViaja = agora + 3
	WBOT.followMontadoAte = agora + 1.5
	WBOT_FollowIr(agora, {nome = chave, online = true, c = c, x = x, y = y}, WBOT.follow, mc, mx, my)
end

-- true = voltando ao lugar de antes da venda / correio
function WBOT_OrdemVoltar(agora)
	local V = WBOT.ordemVolta
	if V == nil or WBOT.bolsa ~= nil then return false end
	if V.ate == nil then
		V.ate = agora + WBOT_VOLTA_MAX
		WBOT.follow = nil
	end
	local c, x, y = WBOT_Posicao()
	if c == nil then return true end
	local d = 99999
	if c == V.c then d = math.sqrt((x - V.x) * (x - V.x) + (y - V.y) * (y - V.y)) end
	if d <= 2 or agora > V.ate then
		WBOT.ordemVolta, WBOT.follow = nil, nil
		WBOT_IrFim()
		WBOT_PerseguirFim()
		if V.hold and d <= 2 then WBOT.segura = V.hold end
		if WBOT_Log then pcall(WBOT_Log, "ORDER trip: " .. (d <= 2 and "back at the place" or "could not get back")) end
		return false
	end
	WBOT_OrdemViajar(agora, "my place", V.c, V.x, V.y)
	WBOT_Estado("Coming back to my place (" .. (d >= 99999 and "other map" or tostring(math.floor(d))) .. ")")
	return true
end

-- bot parado (OnUpdate): Come, Mount e a volta da venda / correio
function WBOT_OrdemParado(agora)
	if WBOT.vem == nil and WBOT.montaJob == nil and (WBOT.ordemVolta == nil or WBOT.bolsa ~= nil) then return end
	WBOT_FilaTick()
	if WBOT_FilaOcupada() or uiUserIsDead() == true then return end
	if WBOT_OrdemMontar(agora) then return end
	if WBOT.vem then return WBOT_OrdemVir(agora) end
	WBOT_OrdemVoltar(agora)
end

-- v2.236: ordem de cada botao: {faz, desfaz}; desfaz = o que o botao manda quando ja esta feito (Free, Unfollow...)
WBOT_TM_ORDENS = {{"vem"}, {"ataca"}, {"segue", "segue"}, {"monta", "desce"}, {"liga", "desliga"}, {"segura", "solta"},
	{"recua"}, {"correio", "cancela"}, {"vende", "cancela"}, {"reset"}}

function WBOT_TmFeito(nome, k)
	if k == 3 then
		local eu = WBOT_CfgNome()
		return eu ~= nil and WBOT_OrdemCampo(nome, 22) == WBOT_OrdemSoma(eu)
	elseif k == 4 then return WBOT_OrdemCampo(nome, 9) == 1
	elseif k == 5 then return WBOT_OrdemCampo(nome, 21) == 1
	elseif k == 6 then return WBOT_OrdemEstadoDe(nome) == 1
	elseif k == 8 then return WBOT_OrdemCampo(nome, 23) == 3
	elseif k == 9 then return WBOT_OrdemCampo(nome, 23) == 1 end
	return false
end

-- id do alvo que eu selecionei (Attack); nil = avisa
function WBOT_TmAlvo()
	local id, _, _, _, _, _, _, _, hp = uiUserGetTargetInfo()   -- @alvo-do-jogo: o que o jogador clicou
	if id == nil or id == 0 or hp == nil or hp <= 0 or WBOT_IdAmigo(id) then
		uiClientMsg("WBOT: select the target first, then click Attack", true)
		return nil
	end
	return id
end

-- botao k do menu do membro i (0 = painel "All")
function WBOT_TmClique(i, k)
	if i == 0 then return WBOT_TmTodos(k) end
	local nome = WBOT.tmNome and WBOT.tmNome[i]
	if nome == nil then return end
	if k == 11 then return WBOT_PassarLider(i) end   -- v3.18
	local pode = WBOT_TmPode(nome)
	if not pode[k] then
		uiClientMsg("WBOT: " .. nome .. ": " .. (pode.motivo[k] or "not available"), true)
		return
	end
	local id
	if k == 2 then
		id = WBOT_TmAlvo()
		if id == nil then return end
	end
	local O = WBOT_TM_ORDENS[k]
	WBOT_OrdemMandar(nome, (O[2] and WBOT_TmFeito(nome, k)) and O[2] or O[1], id)
end

-- ===== painel "All" (v2.236, pedido do usuario: "um painel master no topo"): os mesmos botoes para o time todo =====
function WBOT_TmMembros()
	local r = {}
	for i = 1, WBOT_TM_N do
		if WBOT.tmNome and WBOT.tmNome[i] and WBOT.tmVivo and WBOT.tmVivo[i] then table.insert(r, WBOT.tmNome[i]) end
	end
	return r
end

-- quem pode obedecer ao botao k, quem nao pode, e se o clique desfaz. Desfaz so com todos ja feitos (senao iguala os
-- que faltam); Mail / Sell: Cancel enquanto alguem ainda estiver na ida
function WBOT_TmTodosEstado(k)
	local pode, fora, feitos = {}, {}, 0
	for _, nome in ipairs(WBOT_TmMembros()) do
		if WBOT_TmPode(nome)[k] then
			table.insert(pode, nome)
			if WBOT_TmFeito(nome, k) then feitos = feitos + 1 end
		else
			table.insert(fora, nome)
		end
	end
	local n = table.getn(pode)
	local desfaz = n > 0 and feitos == n
	if k == 8 or k == 9 then desfaz = feitos > 0 end
	return pode, fora, desfaz
end

function WBOT_TmTodos(k)
	if k == 11 then return WBOT_RefazTime() end           -- v2.257: so o lider ve estes
	if k > 12 then return WBOT_PickMode(k - 12) end
	if k == 12 then return end
	local pode, fora, desfaz = WBOT_TmTodosEstado(k)
	if table.getn(pode) == 0 then
		uiClientMsg("WBOT: nobody in the team can do that now", true)
		return
	end
	local id
	if k == 2 then
		id = WBOT_TmAlvo()
		if id == nil then return end
	end
	local O = WBOT_TM_ORDENS[k]
	local ordem = desfaz and O[2] or O[1]
	local n = 0
	for _, nome in ipairs(pode) do
		-- so quem ainda nao esta assim (Follow e um liga/desliga: mandar para quem ja segue desligaria)
		if O[2] == nil or WBOT_TmFeito(nome, k) == desfaz then
			if WBOT_OrdemMandar(nome, ordem, id, true) then n = n + 1 end
		end
	end
	local txt = WBOT_ORDEM_NOMES[ordem]
	if k == 3 then txt = desfaz and "stop following me" or "follow me" end
	uiClientMsg("WBOT: All (" .. n .. "): " .. txt .. (table.getn(fora) > 0 and ("; not " .. table.concat(fora, ", ")) or ""), true)
end

function WBOT_TmTodosTextos(a)
	local faz = {"Come", "Attack", "Follow", "Mount", "Start", "Hold", "Back", "Mail", "Sell", "Reset"}
	local desf = {[3] = "Unfollow", [4] = "Dismount", [5] = "Stop", [6] = "Free", [8] = "Cancel", [9] = "Cancel"}
	for k = 1, table.getn(faz) do
		local b = SAPI.GetChild(a, "btTm0_" .. k)
		if b then
			local pode, _, desfaz = WBOT_TmTodosEstado(k)
			b:SetText((desfaz and desf[k]) or faz[k])
			if table.getn(pode) > 0 then b:Enable() else b:Disable() end
		end
	end
end

-- botoes que valem agora: {[k] = true, motivo = {[k] = texto}}
function WBOT_TmPode(nome)
	local r = {motivo = {}}
	local ligado = WBOT_OrdemCampo(nome, 21)
	local cave = WBOT_OrdemCave(WBOT_OrdemCampo(nome, 3))
	for k = 2, 9 do
		r[k] = true
		if ligado == nil then r[k], r.motivo[k] = false, "old WBOT version there (-wbotr)" end
	end
	if ligado == 0 then
		for _, k in ipairs({2, 7}) do r[k], r.motivo[k] = false, "the bot is stopped there" end
	end
	if cave and ligado ~= nil then
		for _, k in ipairs({8, 9}) do r[k], r.motivo[k] = false, "not inside a cave" end
	end
	r[1], r[6], r[10] = true, true, true
	return r
end

function WBOT_TmTextos(i, a, nome)
	if i == 0 then return WBOT_TmTodosTextos(a) end
	local st = WBOT_OrdemEstadoDe(nome)
	local ida = WBOT_OrdemCampo(nome, 23)
	local eu = WBOT_CfgNome()
	local t = {
		st == 2 and "Coming" or "Come", "Attack",
		(eu and WBOT_OrdemCampo(nome, 22) == WBOT_OrdemSoma(eu)) and "Unfollow" or "Follow",
		WBOT_OrdemCampo(nome, 9) == 1 and "Dismount" or "Mount",
		WBOT_OrdemCampo(nome, 21) == 1 and "Stop" or "Start",
		st == 1 and "Free" or "Hold", "Back",
		ida == 3 and "Cancel" or "Mail", ida == 1 and "Cancel" or "Sell",
	}
	local bl = SAPI.GetChild(a, "btTm" .. i .. "_11")      -- v3.18: passar a lideranca (so o lider)
	if bl then if WBOT.tmLider then bl:Enable() else bl:Disable() end end
	local pode = WBOT_TmPode(nome)
	for k = 1, 9 do
		local b = SAPI.GetChild(a, "btTm" .. i .. "_" .. k)
		if b then
			b:SetText(t[k])
			if k > 1 then
				if pode[k] then b:Enable() else b:Disable() end
			end
		end
	end
end
