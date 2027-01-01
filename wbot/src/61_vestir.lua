-- WBOT modulo 61_vestir: v2.277 veste sozinho a melhor peca que ja esta na bolsa (aba Gear).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)
-- Usuario (28/12): "quero que ele use o item se tiver na bag"; "estou ensinando voce a saber o que e melhor". Mesma conta do
-- relatorio (59_gear): defesa/ataque no level que ja pode usar, depois a cor.
--   parte vazia: qualquer level. Trocar uma peca vestida: ate o level WBotVesteAte (30, decisao do usuario de 27/12).
--   nunca troca sozinho: peca +4 ou mais (menos arma), com gema ou de conjunto;
--   arma (v3.6, usuario: "sempre equipar a que tiver mais level e +"): a de maior ataque AGORA (level encantado, + e cor), em
--   qualquer level se ja for bound; a que ainda nao e bound so ate o WBotVesteAte e fora da lista do Enhance (vestir prende);
--   talisma assistente (so parte vazia). Nunca veste item trancado nem das grades Auction / Warehouse / Mail.
-- So com o bot ligado, fora de luta, uma peca por vez, conferindo que entrou.
WBOT_VESTIR_CADA = 2
WBOT_VESTIR_RESP = 5          -- s esperando a peca aparecer no corpo
WBOT_VESTIR_FALHA = 900       -- s sem tentar de novo a peca que o jogo recusou
WBOT_VESTIR_MAIS = 4          -- + a partir do qual a peca vestida nao e trocada

function WBOT_VestirLigado() return WBOT_GetCfg("WBotVeste") ~= "0" end
function WBOT_VestirAte()
	local n = tonumber(WBOT_GetCfg("WBotVesteAte") or "")
	return n or 30
end

-- v3.10 (usuario: "os apps estao mudando de uma weapon para outra que tem magias diferentes"): trocar a arma sozinho so com
-- a caixa "Change the weapon too" (WBotVesteArma), desmarcada se nunca mexida, e so por outra do mesmo tipo
function WBOT_VestirArmaOn() return WBOT_GetCfg("WBotVesteArma") == "1" end
function WBOT_VestirArmaClique(self)
	WBOT_SetCfg("WBotVesteArma", (self:getChecked() == true) and "1" or "0")
	WBOT.vest = nil
end

function WBOT_VestirClique(self)
	WBOT_SetCfg("WBotVeste", (self:getChecked() == true) and "1" or "0")
	WBOT.vest = nil
end

-- caixas da aba Gear
function WBOT_VestirDesenhar()
	local cb, eb = WBOT_Filho("cbGrVeste"), WBOT_Filho("ebGrVeste")
	if cb then cb:SetChecked(WBOT_VestirLigado()) end
	local ca = WBOT_Filho("cbGrArma")
	if ca then ca:SetChecked(WBOT_VestirArmaOn()) end
	if eb and not WBOT.vestirCaixa then
		WBOT.vestirCaixa = true
		eb:SetText(tostring(WBOT_VestirAte()))
	end
end

function WBOT_VestirLerCaixa()
	local eb = WBOT.vestirCaixa and WBOT_Filho("ebGrVeste")
	local v = eb and eb:getText()
	if v and tonumber(v) and v ~= tostring(WBOT_VestirAte()) then
		WBOT_SetCfg("WBotVesteAte", v)
		WBOT.vest = nil
	end
end

-- o meu equipamento agora, no formato do 59_gear
function WBOT_VestirEu()
	local T = WBOT.time
	if T == nil or T.eu == nil or T.eu.nivel == nil then return nil end
	local itens, _, vestidos = WBOT_GearLer()
	local P = {veste = {}, bolsa = {}, nivel = T.eu.nivel, chave = T.eu.chave}
	for _, l in ipairs(itens) do
		local c = WBOT_GearCampos(l)
		if c[1] == "e" then P.veste[tonumber(c[2]) or -1] = WBOT_GearDeLinha(c, 3)
		elseif c[1] == "b" then table.insert(P.bolsa, WBOT_GearDeLinha(c, 2)) end
	end
	return P, vestidos
end

function WBOT_VestirValor(b, P, parte)
	if parte == 1 then return WBOT_GearAtaque(b) end
	return WBOT_VestirFuturo(b, P, parte)
end

-- arma: o que ela pode chegar a ser (o guardador nao manda embora a azul nivel 1 que vai passar a branca nivel 10)
function WBOT_VestirFuturo(b, P, parte)
	if parte == 2 then return WBOT_GEAR.I[b.cid][2] * 10 end
	return WBOT_GearValor(b.cid, b.cor, b.plus, b.niv, P.nivel)
end

-- posicao, peca da bolsa, peca vestida (nil = vazio); nil = nada a trocar
function WBOT_VestirEscolher(agora, P)
	local falha = (WBOT.vest or {}).falha or {}
	for _, pos in ipairs(WBOT_GEAR_ORDEM) do
		local parte, it = WBOT_GEAR_POS[pos][1], P.veste[pos]
		local pode = it == nil
		if it and parte == 1 then
			pode = WBOT_VestirArmaOn() and WBOT_GEAR.I[it.cid] ~= nil and it.gema ~= 1 and not WBOT_ItemConjunto(it.cid)
		elseif it and parte ~= 2 and P.nivel <= WBOT_VestirAte() and (it.plus or 0) < WBOT_VESTIR_MAIS and it.gema ~= 1 and not WBOT_ItemConjunto(it.cid) then
			pode = WBOT_GEAR.I[it.cid] ~= nil
		end
		if pode then
			local mv = it and WBOT_VestirValor(it, P, parte) or -1
			local mc = it and WBOT_GearCorOrdem(it) or -1
			local best = nil
			for _, b in ipairs(P.bolsa) do
				local arma = parte ~= 1 or it == nil or (WBOT_ArmaFamilia(b.cid) == WBOT_ArmaFamilia(it.cid) and (b.niv or 1) <= P.nivel and (b.bound == 1
					or (P.nivel <= WBOT_VestirAte() and not WBOT_EncEhItem(tonumber(b.oid) or b.oid, b.cid))))
				if arma and WBOT_GearServe(b, P, parte) and b.preso ~= 1 and agora >= (falha[tostring(b.oid)] or 0)
						and not WBOT_LeilaoTem(b.cid) and not WBOT_BancoTem(b.cid) and not WBOT_MailGradeTem(b.cid) then
					local v, c = WBOT_VestirValor(b, P, parte), WBOT_GearCorOrdem(b)
					if v > mv or (v == mv and c > mc) then best, mv, mc = b, v, c end
				end
			end
			if best then return pos, best, it end
		end
	end
	return nil
end

function WBOT_VestirOcupado(agora)
	local E = WBOT.enc or {}
	if E.rodando or E.forcar or E.parte or E.equipar or WBOT.peca or (WBOT.arma and WBOT.arma.faltaDesde) then return true end
	if WBOT.guardVoltaCid or (WBOT.guardVolta and table.getn(WBOT.guardVolta) > 0) then return true end
	if WBOT.bolsa or WBOT.loot or WBOT.qMorto or WBOT_FilaOcupada() or WBOT_QuestOcupado(agora) then return true end
	if WBOT_EmBatalha(agora) or agora < (WBOT.hpCaiuAte or 0) then return true end
	local hp = uiGetMyInfo("Hp")
	if hp == nil or hp <= 0 or WBOT_Posicao() == nil then return true end
	return WBOT_JanelaNaoDrop() and true or false
end

function WBOT_VestirTick(agora)
	WBOT_VestirLerCaixa()
	local ped = WBOT.vestPedido                          -- v2.285: botao "Wear" da aba Gear (vale com o bot parado)
	if ped and agora > ped.ate then WBOT.vestPedido, ped = nil, nil end
	if ped == nil and not (WBOT.vest and WBOT.vest.alvo) and (not WBOT.ligado or not WBOT_VestirLigado()) then return end
	local V = WBOT.vest
	if V == nil then V = {ini = agora, prox = agora + 3, falha = {}}; WBOT.vest = V end
	if agora < V.prox then return end
	V.prox = agora + WBOT_VESTIR_CADA
	local A = V.alvo
	if A then                                            -- conferindo a peca que mandei vestir
		local ok, oid, cid = pcall(uiItemGetCurEquipItemByPart, A.parte)
		if ok and oid and oid ~= 0 and (tostring(oid) == A.oid or (cid == A.cid and tostring(oid) ~= A.antes)) then
			WBOT_Log("GEAR wearing " .. A.txt)
			pcall(uiClientMsg, "WBOT: now wearing " .. A.txt .. ".", true)
			V.alvo, V.sig = nil, nil
			WBOT.conhecidosProx = 0                          -- a peca que saiu ja era minha
		elseif agora - A.t > WBOT_VESTIR_RESP then
			V.falha[A.oid] = agora + WBOT_VESTIR_FALHA
			WBOT_Log("GEAR the game did not put it on: " .. A.txt)
			V.alvo, V.sig = nil, nil
		end
		return
	end
	if WBOT_VestirOcupado(agora) then return end
	if ped then
		WBOT.vestPedido = nil
		if not WBOT_GearDados() then return end
		local P = WBOT_VestirEu()
		for _, b in ipairs(P and P.bolsa or {}) do
			if b.oid == ped.oid and WBOT_GEAR_POS[ped.pos] and WBOT_GearServe(b, P, WBOT_GEAR_POS[ped.pos][1]) then
				WBOT_VestirPor(agora, V, ped.pos, b, P.veste[ped.pos])
				return
			end
		end
		WBOT_Log("GEAR the asked piece is not in the bag any more")
		return
	end
	local s = {tostring(WBOT.time and WBOT.time.eu and WBOT.time.eu.nivel)}
	for _, it in ipairs((WBOT_BolsaItens())) do table.insert(s, tostring(it.oid)) end
	local sig = table.concat(s, ",")
	if sig == V.sig and agora < (V.rever or 0) then return end
	if not WBOT_GearDados() then V.prox = agora + 600; return end
	local P, vestidos = WBOT_VestirEu()
	if P == nil or (vestidos == 0 and agora - V.ini < WBOT_GEAR_ESPERA) then return end
	local pos, b, it = WBOT_VestirEscolher(agora, P)
	if pos == nil then V.sig, V.rever = sig, agora + 60; return end
	WBOT_VestirPor(agora, V, pos, b, it)
end

function WBOT_VestirPor(agora, V, pos, b, it)
	local parte = _G["EV_EQUIP_PART_" .. WBOT_CARTAO_PARTES[pos]]
	if parte == nil or uiItemEquipItemByPart == nil then V.prox = agora + 600; return end
	if it then                                           -- a que sai volta a bolsa (talvez com outro id): a grade/Keep nao apaga
		WBOT.destravaAte, WBOT.destravaCls = agora + 20, it.cid
		for i = 1, WBOT_ENC_FIX_N do                       -- "ALWAYS EQUIPPED" da aba Enhance passa a ser a nova
			local _, c = WBOT_EncFixSlot(i)
			if c == it.cid and WBOT_EncFixParte(i) == parte then WBOT_EncFixGravar(i, tonumber(b.oid), b.cid) end
		end
	end
	V.alvo = {oid = tostring(b.oid), cid = b.cid, parte = parte, t = agora, antes = it and tostring(it.oid) or "",
		txt = WBOT_GearDescr(b) .. " (" .. WBOT_GEAR_POS[pos][2] .. (it and ", was " .. WBOT_GearDescr(it) or ", was empty") .. ")"}
	pcall(uiItemEquipItemByPart, tonumber(b.oid) or b.oid, parte)
end
