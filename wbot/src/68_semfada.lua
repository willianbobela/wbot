-- WBOT modulo 68_semfada: time sem fada = compra pocao para a cave (v2.288).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)
--
-- Pedido do usuario (29/12): "faca com que o time reconheca quando esta sem fada e, antes de entrar na cave ou quando a
-- fada leva disconnect ou outro problema, ele vai comprar potion depois de finalizar a caverna, ou morrer 2x, ou a vida
-- demorar mais que 3 minutos pra encher".
--   * sem fada = nenhuma fada online e com a gente (offline, saiu do time, em outro mapa, desmarcada na aba Team).
--   * antes de entrar / depois de terminar: pocao de vida abaixo da METADE da quantidade (Loot > Potions) = vai comprar.
--   * dentro da cave: 2 mortes ou 3 min parado sem encher a vida = o time todo sai, cada um completa a quantidade, volta.
--     v3.14 (usuario, log do Char4: saiu da cave para comprar 5 pocoes): so sai se alguem do time tem menos da METADE;
--     senao continua (S.alerta): sai se baixar da metade depois, e no fim da cave todos completam a quantidade.
--   * quem roda a cave (cave run) decide e espera; quem segue compra o seu. Sem cave run (lider na mao, sozinho) cada um
--     cuida de si. Cave mode sem fada: cada um revive sozinho (44_cavemode / 90_tick).
-- Campos do wbot_luta_<nome>.txt: 27 = meu estado (0 nada, 1 preciso comprar / comprando, 2 pedi para sair da cave,
--   3 pocao abaixo da metade, 4 abaixo da quantidade: so aviso, para quem roda a cave nao esperar a toa; 5 = 4 e o
--   alerta das 2 mortes / 3 min: completar no fim da cave);
-- 28 = quem roda a cave (0 nao rodo, 1 comprem abaixo da metade, 2 completem a quantidade, 3 rodando, sem pedido).
WBOT_SF_MORTES = 2
WBOT_SF_VIDA = 180            -- s parado, fora de luta, sem a vida chegar a "Back to fight"
WBOT_SF_CAIU = 60             -- s com a fada offline / fora do time antes de valer
WBOT_SF_OUTRO = 120           -- s com a fada em outro mapa
WBOT_SF_NUNCA = 5             -- s: o time nao tem fada nenhuma
WBOT_SF_ESPERA = 300          -- s no maximo esperando quem segue comprar
WBOT_SF_AVISO = 60            -- s esperando quem tem pouca pocao e ainda nao foi (dentro da cave, lutando)
WBOT_SF_SAIU = 180            -- s depois de sair da cave (sem cave run) em que ainda vai comprar
WBOT_SF_DENOVO = 600          -- s sem sair da cave de novo quando nao deu certo

function WBOT_SfLigado() return WBOT_GetCfg("WBotPotSF") ~= "0" end

function WBOT_SfS()
	if WBOT.sf == nil then WBOT.sf = {mortes = 0, tempo = 0, fadas = {}} end
	return WBOT.sf
end

-- tem fada com a gente?; senao: motivo, s para confirmar
function WBOT_SfFada(agora, c)
	local S = WBOT_SfS()
	local _, eu = uiGetMyInfo("Role")
	if WBOT_TimeClasse(eu) == "fada" then return true end
	local motivo, conf, visto = nil, nil, {}
	for n = 1, 4 do
		local ok, _, _, _, _, online, _, nome, _, classe = pcall(uiTeamGetMemberInfo, n)
		if ok and nome ~= nil and tostring(nome) ~= "" and WBOT_TimeClasse(classe) == "fada" then
			nome = tostring(nome)
			visto[nome], S.fadas[nome] = true, true
			if not online then motivo, conf = nome .. " is offline", WBOT_SF_CAIU
			elseif WBOT_MembroFora(agora, nome) then motivo, conf = nome .. " is not with us", WBOT_SF_CAIU
			else
				local idl, pos = WBOT_FollowLerLuta(agora, nome)
				if idl ~= nil and pos and pos[1] ~= c and (WBOT_FollowEhCave(c) or WBOT_OrdemCampo(nome, 21) == 0) then
					motivo, conf = nome .. " is in another map", WBOT_SF_OUTRO
				else return true end
			end
		end
	end
	if motivo then return false, motivo, conf end
	for nome in pairs(S.fadas) do
		if not visto[nome] then return false, nome .. " left the team", WBOT_SF_CAIU end
	end
	return false, "no Fay in the team", WBOT_SF_NUNCA
end

-- pocoes de vida dos atalhos abaixo do limite: lista de familias, quantas familias de vida ha nos atalhos
function WBOT_SfQuero(agora, forte, semVer)
	local S = WBOT_SfS()
	if not (WBOT.ligado and WBOT_SfLigado() and (S.sem or semVer)) or agora < (WBOT.potSemAte or 0) then return {}, 0 end
	if S.contaAte == nil or agora >= S.contaAte then
		S.contaAte = agora + 2
		S.conta = WBOT_PotFamilias(WBOT_PotNaBolsa())
	end
	local lim = WBOT_PotQtd()
	if not forte then lim = lim / 2 end
	local r, n = {}, 0
	for nome, f in pairs(S.conta) do
		if f.tipo == 1 then
			n = n + 1
			if f.total < lim then table.insert(r, nome) end
		end
	end
	table.sort(r)
	return r, n
end

-- v3.14: vale a pena sair da cave? alguem com menos da metade: "I am" / "X is"; nil = nao
function WBOT_SfFalta(agora)
	if table.getn((WBOT_SfQuero(agora, false))) > 0 then return "I am" end
	if WBOT.caveRun == nil and WBOT_SfLider() == nil then return nil end    -- sem cave run cada um cuida de si
	for n = 1, 4 do
		local ok, _, _, _, _, online, _, nome = pcall(uiTeamGetMemberInfo, n)
		if ok and online and nome ~= nil and tostring(nome) ~= "" and not WBOT_MembroFora(agora, tostring(nome)) then
			nome = tostring(nome)
			local idl = WBOT_FollowLerLuta(agora, nome)
			if idl ~= nil and WBOT_OrdemCampo(nome, 27) == 3 then return nome .. " is" end
		end
	end
	return nil
end

function WBOT_SfSem()
	return WBOT.sf ~= nil and WBOT.sf.sem == true
end

-- roda sempre (tambem morto e com o bot parado), chamado ao gravar o arquivo do time
function WBOT_SfVigia(agora)
	local S = WBOT_SfS()
	if agora < (S.prox or 0) then return end
	local dt = math.min(agora - (S.ult or agora), 3)
	S.prox, S.ult = agora + 1, agora
	local c, x, y = WBOT_Posicao()
	if c == nil then return end
	local tem, motivo, conf = WBOT_SfFada(agora, c)
	if tem then
		if S.sem and WBOT_Log then pcall(WBOT_Log, "NOFAY the team has a Fay again") end
		S.desde, S.sem, S.motivo, S.pedido, S.mortes, S.tempo = nil, false, nil, nil, 0, 0
		S.alerta = nil
	else
		S.desde = S.desde or agora
		S.motivo = motivo
		-- fora da cave comprar nao custa nada: vale logo (antes de entrar / na porta depois de terminar)
		if not WBOT_FollowEhCave(c) then conf = WBOT_SF_NUNCA end
		if not S.sem and agora - S.desde >= conf then
			S.sem, S.avisou = true, nil
			if WBOT_Log then pcall(WBOT_Log, "NOFAY " .. motivo) end
		end
	end
	local cave = WBOT_FollowEhCave(c)
	if S.cave and not cave then
		S.saiu, S.forte = agora, S.pedido ~= nil or S.alerta ~= nil
		S.pedido, S.alerta, S.mortes, S.tempo = nil, nil, 0, 0
	end
	S.cave = cave
	if not cave or not WBOT.ligado or not S.sem then S.x = nil return end
	if not S.avisou then
		S.avisou = true
		local _, n = WBOT_SfQuero(agora, true)
		local txt = "WBOT: the team is without a Fay (" .. tostring(S.motivo) .. ")."
		if WBOT_SfLigado() and n == 0 then txt = txt .. " There is no healing potion on your hotkeys." end
		pcall(uiClientMsg, txt, true)
	end
	-- vida que nao enche: so conta parado e fora de luta
	local h, hm = uiGetMyInfo("Hp")
	if uiUserIsDead() ~= true and h and hm and hm > 0 then
		if WBOT.segura or h * 100 / hm >= (tonumber(WBOT_GetCfg("WBotVolta") or "") or 90) then S.tempo = 0
		elseif S.x and math.abs(S.x - x) + math.abs(S.y - y) < 1 and not WBOT_EmBatalha(agora) then S.tempo = S.tempo + dt end
	end
	S.x, S.y = x, y
	if S.pedido == nil and (S.mortes >= WBOT_SF_MORTES or S.tempo >= WBOT_SF_VIDA) then
		local por = S.mortes >= WBOT_SF_MORTES and ("died " .. S.mortes .. " times") or "HP took more than 3 minutes to fill"
		S.mortes, S.tempo = 0, 0
		S.alerta = por
		if WBOT_Log and WBOT_SfFalta(agora) == nil then
			pcall(WBOT_Log, "NOFAY " .. por .. ": everyone has at least half of the potions, going on")
		end
	end
	if S.alerta and S.pedido == nil then
		local quem = WBOT_SfFalta(agora)
		if quem then
			if WBOT_Log then pcall(WBOT_Log, "NOFAY " .. S.alerta .. ": potions needed (" .. quem .. " below half)") end
			S.pedido, S.alerta = S.alerta, nil
		end
	end
end

-- 1 vez por morte (90_tick)
function WBOT_SfMorreu()
	local S = WBOT_SfS()
	if S.desde and S.cave then S.mortes = S.mortes + 1 end
end

-- quem eu sigo (direto ou em cadeia) esta rodando uma cave? nome, campo 28
function WBOT_SfLider()
	if not WBOT_FollowLigado() then return nil end
	local m = WBOT_FollowMembro(WBOT_FollowAlvoN())
	local nome = m and m.nome
	for _ = 1, 4 do
		if nome == nil then return nil end
		local v = WBOT_OrdemCampo(nome, 28) or 0
		if v > 0 then return nome, v end
		local soma, prox = WBOT_OrdemCampo(nome, 22), nil
		for n = 1, 4 do
			local ok, _, _, _, _, _, _, o = pcall(uiTeamGetMemberInfo, n)
			if ok and o ~= nil and tostring(o) ~= "" and soma == WBOT_OrdemSoma(tostring(o)) then prox = tostring(o) end
		end
		nome = prox
	end
	return nil
end

function WBOT_SfCampos(agora)
	WBOT_SfVigia(agora)
	local S = WBOT_SfS()
	if not WBOT.ligado then return 0, 0 end
	local meu, sinal = 0, 0
	if WBOT.bolsa and WBOT.bolsa.sf then meu = 1
	elseif S.pedido and not WBOT.segura then meu = 2          -- v3.22: em Hold nao sai da cave: nao tira o time de la
	elseif not WBOT.caveRun and S.sem and not S.cave then
		local _, v = WBOT_SfLider()
		if (v == 1 or v == 2) and table.getn((WBOT_SfQuero(agora, v == 2))) > 0 then meu = 1 end
	end
	if meu == 0 then
		if table.getn((WBOT_SfQuero(agora, false, true))) > 0 then meu = 3
		elseif table.getn((WBOT_SfQuero(agora, true, true))) > 0 then meu = S.alerta and 5 or 4 end
	end
	if WBOT.caveRun then
		sinal = 3
		if S.sinal and (agora < (S.sinalAte or 0) or (WBOT.bolsa and WBOT.bolsa.sf)) then sinal = S.sinal end
	end
	return meu, sinal
end

function WBOT_SfComprar(agora, lst)
	WBOT_QEsconde("layWorld.frmDialogerEx")
	if not WBOT_PotIr(agora, lst, false) then return false end
	WBOT.bolsa.sf = true
	WBOT_SfS().contaAte = nil
	if WBOT_Log then pcall(WBOT_Log, "NOFAY buying " .. table.concat(lst, ", ") .. " (" .. tostring(WBOT_SfS().motivo) .. ")") end
	return true
end

-- quem me segue (direto ou em cadeia), com o bot ligado: {{nome, pos, campo 27}}
function WBOT_SfSeguidores(agora)
	local todos, r = {}, {}
	for n = 1, 4 do
		local ok, _, _, _, _, online, _, nome = pcall(uiTeamGetMemberInfo, n)
		if ok and online and nome ~= nil and tostring(nome) ~= "" and not WBOT_MembroFora(agora, tostring(nome)) then
			nome = tostring(nome)
			local idl, pos = WBOT_FollowLerLuta(agora, nome)
			if idl ~= nil and WBOT_OrdemCampo(nome, 21) == 1 then table.insert(todos, {nome = nome, pos = pos}) end
		end
	end
	local minha = {[WBOT_OrdemSoma(WBOT_CfgNome() or "")] = true}
	for _ = 1, 4 do
		for _, m in ipairs(todos) do
			if minha[WBOT_OrdemCampo(m.nome, 22) or "-"] then minha[WBOT_OrdemSoma(m.nome)] = true end
		end
	end
	for _, m in ipairs(todos) do
		if minha[WBOT_OrdemSoma(m.nome)] then
			m.quer = WBOT_OrdemCampo(m.nome, 27) or 0
			table.insert(r, m)
		end
	end
	return r
end

-- cave run, dentro da cave: true = saindo, "luta" = apanhando, false = segue a rota
-- fim = a rota acabou (ja esta saindo): so anota que alguem pediu
function WBOT_SfDentro(agora, run, c, x, y, fim)
	local S = WBOT_SfS()
	run.sfOk, run.sfE = nil, nil
	if not S.sem or not WBOT_SfLigado() then run.sfSai = nil return false end
	if not run.sfSai then
		if agora < (run.sfNao or 0) then return false end
		local por = S.pedido and ("I " .. S.pedido)
		if por == nil then
			for _, m in ipairs(WBOT_SfSeguidores(agora)) do
				-- v3.22 (Char, 31/12: entrava e saia sem parar: o Char, em Hold dentro da cave, pedia pocao e nao
				-- saia para comprar): ja esperei por ele e nao comprou = o pedido dele nao tira mais o time da cave
				if m.quer == 2 and agora >= ((run.sfNaoDe or {})[m.nome] or 0) then por = m.nome .. " died too much or cannot heal" end
			end
		end
		if por == nil and fim then            -- v3.14: teve 2 mortes / 3 min nesta cave: no fim completam a quantidade
			if S.alerta then run.sfForte = true end
			for _, m in ipairs(WBOT_SfSeguidores(agora)) do
				if m.quer == 5 then run.sfForte = true end
			end
		end
		if por == nil then return false end
		run.sfForte = true
		if fim then return false end
		run.sfSai = agora
		pcall(uiClientMsg, "WBOT: no Fay, leaving the cave to buy potions (" .. por .. ").", true)
		if WBOT_Log then pcall(WBOT_Log, "NOFAY leaving the cave: " .. por) end
	end
	if fim then return false end
	if WBOT_FollowApanhando(agora) then       -- termina a luta antes; o prazo da saida nao corre
		run.sfSai = agora
		WBOT_IrFim()
		WBOT.ini, WBOT.semCaca = {c, x, y}, false
		WBOT_Estado("No Fay: fighting before leaving the cave")
		return "luta"
	end
	local e = WBOT_CAVES and WBOT_CAVES[c] and WBOT_CAVES[c][1]
	if e and agora - run.sfSai < WBOT_BOLSA_SAIDA_MAX and WBOT_QSairCave(agora, e[4], e[5], e[6]) then
		WBOT_Estado("No Fay: leaving the cave to buy potions")
		return true
	end
	run.sfSai, run.sfNao, S.pedido = nil, agora + WBOT_SF_DENOVO, nil
	WBOT.qSair = nil
	if WBOT_Log then pcall(WBOT_Log, "NOFAY could not leave the cave, going on") end
	return false
end

-- dentro da cave, no portao do comeco: alguem que me segue ainda compra pocao? nome (e mantem o pedido no ar)
function WBOT_SfComprando(agora)
	local S = WBOT_SfS()
	if WBOT.caveRun == nil or not S.sem or not WBOT_SfLigado() then return nil end
	for _, m in ipairs(WBOT_SfSeguidores(agora)) do
		if m.quer == 1 then
			S.sinal, S.sinalAte = S.sinal or 1, agora + 5
			return m.nome
		end
	end
	return nil
end

-- alguem que me segue esta com pouca pocao? nome, campo 27
function WBOT_SfPouca(agora, forte)
	for _, m in ipairs(WBOT_SfSeguidores(agora)) do
		if m.quer == 1 or m.quer == 3 or (forte and (m.quer == 2 or m.quer == 4 or m.quer == 5)) then return m.nome, m.quer end
	end
	return nil
end

-- cave run, fora da cave (antes de entrar e logo depois de terminar): true = comprando / esperando quem segue
-- v3.13 (usuario, log do Char4: ele esperava parado no meio da caca o time comprar pocao): indo = antes de entrar:
-- quem segue ja vai comprar (campo 27 = 1) = eu sigo para a cave, entro e espero la dentro (WBOT_RotaPortao, "Wait for
-- team members"); eles compram e entram atras. O pedido (S.sinal) continua ate todos terem comprado.
function WBOT_SfFora(agora, run, indo)
	local S = WBOT_SfS()
	if not run.sfOk and WBOT_SfLigado() and not S.sem and (S.desde or S.ult == nil) then   -- ainda conferindo se ha fada
		run.sfVe = run.sfVe or agora
		if agora - run.sfVe < WBOT_SF_NUNCA + 3 and (table.getn((WBOT_SfQuero(agora, run.sfForte, true))) > 0 or WBOT_SfPouca(agora, run.sfForte)) then
			WBOT_IrFim()
			WBOT_Estado("Checking if the team has a Fay")
			return true
		end
	end
	run.sfVe = nil
	if run.sfOk or not S.sem or not WBOT_SfLigado() then S.sinal, run.sfE = nil, nil return false end
	local E = run.sfE
	if E == nil then E = {ini = agora}; run.sfE = E end
	if E.foi then E.foi, E.ini = nil, agora end          -- voltei da loja
	S.sinal, S.sinalAte = run.sfForte and 2 or 1, agora + 5
	local lst = WBOT_SfQuero(agora, run.sfForte)
	if table.getn(lst) > 0 and not E.fui and WBOT_SfComprar(agora, lst) then
		E.foi, E.fui = true, true
		return true
	end
	local quem, q = WBOT_SfPouca(agora, run.sfForte)
	if quem and q == 1 and indo and WBOT_EsperaTimeLigado() and agora - E.ini > 2 and agora - E.ini < WBOT_SF_ESPERA then
		if not E.indo then
			E.indo = true
			if WBOT_Log then pcall(WBOT_Log, "NOFAY " .. quem .. " is buying potions: going ahead, waiting inside the cave") end
		end
		return false
	end
	if quem and agora - E.ini < (q == 1 and WBOT_SF_ESPERA or WBOT_SF_AVISO) then
		WBOT_IrFim()
		WBOT_Estado("No Fay: waiting " .. quem .. " to buy potions")
		return true
	end
	if WBOT_Log then pcall(WBOT_Log, "NOFAY potions checked" .. (quem and (", not waiting " .. quem .. " any longer") or "") .. ": going on") end
	if quem then
		run.sfNaoDe = run.sfNaoDe or {}
		for _, m in ipairs(WBOT_SfSeguidores(agora)) do
			if m.quer ~= 0 then run.sfNaoDe[m.nome] = agora + WBOT_SF_DENOVO end
		end
	end
	run.sfOk, run.sfForte, run.sfE, S.sinal = true, nil, nil, nil
	return false
end

-- quem nao roda a cave: segue o pedido de quem roda; sem ninguem rodando, cuida de si
function WBOT_SfTick(agora)
	local S = WBOT_SfS()
	if WBOT.bolsa ~= nil or WBOT.caveRun or not S.sem or not WBOT_SfLigado() or WBOT.segura then return false end
	if WBOT_EmVoo() or WBOT_EmBatalha(agora) or agora < (WBOT.hpCaiuAte or 0) then return false end
	local lider, v = WBOT_SfLider()
	local forte
	if lider then
		if S.cave or (v ~= 1 and v ~= 2) then return false end
		forte = v == 2
	elseif S.cave then
		if S.pedido == nil then return false end
		forte = true
	elseif S.saiu and agora - S.saiu <= WBOT_SF_SAIU then forte = S.forte
	else return false end
	local lst = WBOT_SfQuero(agora, forte)
	if table.getn(lst) == 0 then return false end
	if S.pedido then
		pcall(uiClientMsg, "WBOT: no Fay, leaving the cave to buy potions (I " .. S.pedido .. ").", true)
		S.pedido = nil
	end
	S.saiu = nil
	return WBOT_SfComprar(agora, lst)
end

function WBOT_SfClique(self)
	WBOT_SetCfg("WBotPotSF", self:getChecked() and "1" or "0")
	WBOT.potSemAte = nil
end
