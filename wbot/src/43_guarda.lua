-- WBOT modulo 43_guarda: guarda do time em volta de quem esta encantando (v2.107).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)
--
-- Pedido do usuario: "quando um player do time esta encantando a arma automaticamente, os membros do mesmo time devem
-- ir a ele e defende-lo; nao atacar, so se defender: se atacarem qualquer um do grupo, matam os mobs e depois voltam as
-- atividades normais".
--
-- Quem encanta (WBOT.enc.rodando, ou parado esperando o encantamento: WBOT.enc.forcar) grava 1 no campo 14 do
-- wbot_luta_<nome>.txt (WBOT_FollowGravar). Os outros membros do time com o WBOT ligado (WBOT_Guarda, no WBOT_Tick antes
-- do Follow e do modo Quest), na mesma cena e a ate WBOT_GUARDA_LONGE:
--   - ninguem apanhando: anda ate ele (fica a ate WBOT_GUARDA_PERTO), solta alvo vivo que nao esta batendo e nao caca;
--   - alguem do time apanhando (eu, quem encanta ou outro membro: campo 12) ou em luta (campo 2) perto dele: luta ali
--     (o alvo de luta do colega pelo arbitro; sem alvo, a caca normal da TAB em volta de quem encanta);
--   - acabou o encantamento (campo 14 = 0): volta ao que fazia.
-- Nunca em cave nem no cave run (speed/full): la quem manda e a rota (pedido do usuario).
-- WBotGuarda = "0" desliga (sem caixa na janela).
WBOT_GUARDA_PERTO = 5          -- fico a ate isto de quem encanta
WBOT_GUARDA_LONGE = 150        -- mais longe que isto (ou outra cena) nao vou
WBOT_GUARDA_AJUDA = 30         -- colega em luta a ate isto de quem encanta = luto junto
WBOT_GUARDA_LUTA = 4           -- s depois da ultima pancada no time ainda lutando

-- v2.200 (pedido do usuario: "o time esta indo defender quem encanta, para tudo que ta fazendo e vai; substitua por:
-- ao player encantar tem que estar num raio de 10 do seguido"): a guarda saiu. Quem segue alguem so encanta perto dele
-- (13_enc, WBOT_ENC_SEGUIDO). WBotGuarda = "1" liga a guarda antiga de novo.
function WBOT_GuardaLigada()
	return WBOT_GetCfg("WBotGuarda") == "1"
end

-- estou encantando (campo 14 do meu arquivo)
function WBOT_EncantandoEu()
	local E = WBOT.enc
	if E == nil then return false end
	return E.rodando == true or (E.forcar == true and E.forcarIni ~= nil)
end

-- membros do time com o WBOT vivo: {{nome, luta, pos, apanhando, encantando}}
function WBOT_GuardaTime(agora)
	local r = {}
	if uiTeamGetMemberInfo == nil then return r end
	local me = WBOT_CfgNome()
	for i = 1, 4 do
		local ok, _, _, _, _, online, _, nome = pcall(uiTeamGetMemberInfo, i)
		if ok and nome ~= nil and tostring(nome) ~= "" and tostring(nome) ~= me and online then
			local luta, pos, _, _, _, ap, _, enc = WBOT_FollowLerLuta(agora, tostring(nome))
			if pos then
				table.insert(r, {nome = tostring(nome), luta = WBOT_AlvoDeOutro(luta), pos = pos, ap = ap, enc = enc})
			end
		end
	end
	return r
end

-- v2.143: fim da guarda: o ponto de caca volta a ser o de antes. Log do Char6 (07/12): a luta da guarda punha o
-- WBOT.ini na posicao de quem encantava (133 de distancia) e nunca devolvia; depois disso o bot voltava ao lugar
-- errado e, perto da loja, ficou 1,5 h em "Skipping unreachable target".
function WBOT_GuardaIniCaca()
	local G = WBOT.guarda
	if G and G.ini then return G.ini end
	return WBOT.ini
end

function WBOT_GuardaFim()
	local G = WBOT.guarda
	WBOT.guarda = nil
	if G and G.ini and G.iniTrocado then
		WBOT.ini = G.ini
		WBOT.voltando, WBOT.voltaLuta = false, false
		if WBOT_Log and G.ini[2] then pcall(WBOT_Log, string.format("GUARD back to the hunt point %d,%d",
			math.floor(G.ini[2]), math.floor(G.ini[3]))) end
	end
end

-- true = a guarda cuidou do tick; "cacar" = luta ali (a caca normal); false = nada a guardar
function WBOT_Guarda(agora)
	if not WBOT_GuardaLigada() or WBOT_EncantandoEu() then
		WBOT_GuardaFim()
		return false
	end
	-- v2.114: entregando/concluindo quest = termina antes (log: a guarda parava a entrega do Follow por 2 s)
	if (WBOT.qEntregando or WBOT.qConcluir or WBOT_FilaOcupada()) and agora >= (WBOT.hpCaiuAte or 0) then
		WBOT_GuardaFim()
		return false
	end
	local c, x, y = WBOT_Posicao()
	if c == nil then return false end
	if WBOT.caveRun or WBOT_FollowNaCave(c) or agora < (WBOT.rotaCaveAte or 0) then   -- cave / speed run: nada
		WBOT_GuardaFim()
		return false
	end
	local time = WBOT_GuardaTime(agora)
	local alvo, ad = nil, nil
	for _, m in ipairs(time) do
		if m.enc and m.pos[1] == c then
			local d = math.sqrt((m.pos[2] - x) * (m.pos[2] - x) + (m.pos[3] - y) * (m.pos[3] - y))
			if d <= WBOT_GUARDA_LONGE and (ad == nil or d < ad) then alvo, ad = m, d end
		end
	end
	if alvo == nil then
		if WBOT.guarda then
			if WBOT_Log then pcall(WBOT_Log, "GUARD " .. WBOT.guarda.nome .. " finished enhancing: back to normal") end
			WBOT_GuardaFim()
			WBOT_PerseguirFim()
			WBOT_IrFim()
		end
		return false
	end
	local G = WBOT.guarda
	if G == nil or G.nome ~= alvo.nome then
		G = {nome = alvo.nome, ini = (G and G.ini) or WBOT.ini}   -- v2.143: ponto de caca de antes (volta no fim)
		WBOT.guarda = G
		if WBOT_Log then pcall(WBOT_Log, string.format("GUARD %s is enhancing at %d,%d: going to guard (%d away)",
			alvo.nome, alvo.pos[2], alvo.pos[3], math.floor(ad))) end
	end
	WBOT.guardaAte = agora + 1          -- o modo Quest/cave run/Follow esperam
	-- alguem do time apanhando ou lutando perto dele
	local luta, perigo = nil, WBOT_Apanhando(agora)
	for _, m in ipairs(time) do
		local dm = math.sqrt((m.pos[2] - alvo.pos[2]) * (m.pos[2] - alvo.pos[2]) + (m.pos[3] - alvo.pos[3]) * (m.pos[3] - alvo.pos[3]))
		if m.pos[1] == c and dm <= WBOT_GUARDA_AJUDA then
			if m.ap then perigo = true end
			if m.luta and m.luta ~= 0 and (m.ap or m.enc) then luta = luta or m.luta end
			if m.luta and m.luta ~= 0 then perigo = true; luta = luta or m.luta end
		end
	end
	if perigo then G.lutaAte = agora + WBOT_GUARDA_LUTA end
	if agora < (G.lutaAte or 0) then
		if luta and WBOT_AlvoPedir(agora, "time:guarda", WBOT_PRIO_TIME, luta, 1.5, "guard " .. alvo.nome) then
			WBOT_Estado("Guard: defending " .. alvo.nome)
		else
			WBOT_Estado("Guard: team attacked near " .. alvo.nome)
		end
		if not G.logLuta then
			G.logLuta = true
			if WBOT_Log then pcall(WBOT_Log, "GUARD team attacked near " .. alvo.nome .. ": fighting") end
		end
		WBOT.ini = {c, alvo.pos[2], alvo.pos[3]}
		G.iniTrocado = true
		WBOT.voltando, WBOT.voltaLuta, WBOT.voltaAposMorte = false, false, false
		WBOT.followAte = agora + 1
		return "cacar"
	end
	G.logLuta = nil
	-- ninguem apanhando: nao ataca (solta o alvo vivo que nao esta batendo) e fica do lado dele
	local tid, _, _, _, _, _, _, _, thp = uiUserGetTargetInfo()
	if tid and tid ~= 0 and thp and thp > 0 and not WBOT_IdAmigo(tid) then pcall(uiUserSetTarget, 0) end
	WBOT_AlvoLargar("time:guarda")
	if ad > WBOT_GUARDA_PERTO then
		WBOT_Perseguir(agora, "guarda", c, alvo.pos[2], alvo.pos[3])
		WBOT_Estado(string.format("Guard: going to %s (enhancing, %d)", alvo.nome, math.floor(ad)))
	else
		WBOT_PerseguirFim()
		WBOT_Estado("Guard: watching " .. alvo.nome .. " (enhancing)")
	end
	WBOT_QPausarPrazos(agora)   -- v2.183
	return true
end
