-- WBOT modulo 62_guardador: v2.277 envia equipamento ao guardador (Keeper) pelo correio (aba Gear).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)
-- Usuario (28/12): "o gear tem que cuidar quando o personagem nao tiver peca melhor, nao enviar ao outro, se nao eles so
-- ficariam trocando de item infinitamente"; dois botoes: "enviar todos os itens nao utilizados" e "enviar todos os itens
-- incluindo os que estao em uso" (este com a janela de confirmacao do jogo, a de apagar item).
-- Guardador = um por mundo, em <pasta>/wbot_keeper_<mundo>.txt (vale para todos os personagens da pasta).
-- So vai equipamento livre (Bind 0/2/3), destrancado, e que o jogo deixa mandar (uiMailCanSendItem). Um item por carta.
WBOT_GUARD_FUTURO = 10        -- levels a frente: peca que vai servir ate la fica com o dono
WBOT_GUARD_TIRA_ESPERA = 5    -- s esperando a peca tirada aparecer na bolsa

function WBOT_GuardArq(mundo)
	return WBOT_CFG_DIR .. "wbot_keeper_" .. string.gsub(mundo or "", "[^%w]", "_") .. ".txt"
end

-- guardador do mundo, envio automatico ligado (2a linha)
function WBOT_GuardLer(mundo)
	local ok, f = pcall(io.open, WBOT_GuardArq(mundo), "r")
	if not ok or not f then return nil, false end
	local n, a = f:read("*l"), f:read("*l")
	f:close()
	n = n and string.gsub(n, "[%s]+$", "")
	return n ~= "" and n or nil, a ~= nil and string.find(a, "auto") ~= nil
end

function WBOT_GuardGravar(mundo, nome, auto)
	if auto == nil then
		local _, a = WBOT_GuardLer(mundo)
		auto = a
	end
	local ok, f = pcall(io.open, WBOT_GuardArq(mundo), "w")
	if ok and f then f:write((nome or "") .. "\n" .. (auto and "auto" or "") .. "\n"); f:close() end
end

function WBOT_GuardEnviosArq()
	return WBOT_CFG_DIR .. "wbot_gear_envios_" .. string.gsub(WBOT_BestMundoNome() or "", "[^%w]", "_") .. ".txt"
end

-- botao "Set as keeper": o personagem selecionado na lista (de novo = nenhum)
function WBOT_GuardEscolher()
	local P = WBOT.gearTodos and WBOT.gearTodos[WBOT.gearSel or ""]
	for _, Q in pairs(WBOT.gearTodos or {}) do if Q.arq == WBOT.gearSel then P = Q end end
	if P == nil then return end
	WBOT_GuardGravar(P.mundo, WBOT_GuardLer(P.mundo) ~= P.nome and P.nome or nil)
	WBOT_GearDesenhar()
end

function WBOT_GuardDesenhar()
	local k, a = WBOT_GuardLer(WBOT.gearMundo or "")
	WBOT_GearMostra("lbGrKeeper", true, "Keeper: " .. (k or "none"))
	local S = WBOT_GearSelecionado()
	WBOT_GearMostra("btGrGuard", S ~= nil, S and (S.nome == k and "No keeper" or "Set " .. S.nome .. " as keeper") or "")
	local cb = WBOT_Filho("cbGrAuto")
	if cb then cb:SetChecked(a) end
	WBOT_BOLSA_BOTOES.btGrSobras = WBOT_EntregaSouGuard() and "Collect and deliver" or "Send unused to keeper"
	WBOT_BolsaBotoes()
end

function WBOT_GuardLivre(b)
	return b.bound ~= nil and b.bound ~= 1 and b.preso ~= 1
end

-- oids da bolsa que o dono vai usar: a melhor de cada parte que supera a vestida, agora e daqui a ate 10 levels
function WBOT_GuardFicam(P)
	local fica = {}
	for _, nv in ipairs({P.nivel, P.nivel + WBOT_GUARD_FUTURO}) do
		local Q = {nivel = nv, chave = P.chave}
		local usados = {}
		for _, pos in ipairs(WBOT_GEAR_ORDEM) do
			local parte, it = WBOT_GEAR_POS[pos][1], P.veste[pos]
			local mv = it and WBOT_VestirFuturo(it, Q, parte) or -1
			local mc = it and WBOT_GearCorOrdem(it) or -1
			local best = nil
			for _, b in ipairs(P.bolsa) do
				if not usados[b.oid] and WBOT_GearServe(b, Q, parte) then
					local v, c = WBOT_VestirFuturo(b, Q, parte), WBOT_GearCorOrdem(b)
					if v > mv or (v == mv and c > mc) then best, mv, mc = b, v, c end
				end
			end
			if best then usados[best.oid] = true; fica[best.oid] = true end
		end
	end
	return fica
end

-- pecas da bolsa que vao; tudo = tambem as que o dono usaria
function WBOT_GuardLista(P, tudo)
	local fica = tudo and {} or WBOT_GuardFicam(P)
	local r = {}
	for _, b in ipairs(P.bolsa) do
		if WBOT_GuardLivre(b) and not fica[b.oid] then
			local seg = not tudo and (WBOT_NaoVendeTem(b.cid) or WBOT_BancoTem(b.cid) or WBOT_LeilaoTem(b.cid)
				or WBOT_EncEhItem(tonumber(b.oid) or b.oid, b.cid))
			if not seg then table.insert(r, b) end
		end
	end
	return r
end

-- (chamada pelo WBOT_BolsaParaCorreio enquanto a ida e do guardador)
function WBOT_GuardParaCorreio(lst)
	local P = WBOT_VestirEu()
	local G = WBOT.bolsa.gear
	if G.auto then return {} end                         -- v2.278: a lista sai depois de abrir as cartas
	local quer, r = {}, {}
	if P then for _, b in ipairs(WBOT_GuardLista(P, G.tudo)) do quer[b.oid] = b end end
	for _, it in ipairs(lst) do
		local b = quer[tostring(it.oid)]
		if b then table.insert(r, it); G.nomes[tostring(it.oid)] = b end
	end
	return r
end

function WBOT_GuardAviso(txt)
	WBOT_BolsaAviso(WBOT_Agora(), txt, true)
	WBOT_GearMostra("lbGrD1", true, txt)
end

-- P, destino; nil = avisou por que nao da
function WBOT_GuardPode()
	if not WBOT_GearDados() then WBOT_GuardAviso("data file missing: extract the full zip"); return nil end
	local P = WBOT_VestirEu()
	if P == nil then WBOT_GuardAviso("still reading this character, try again"); return nil end
	local dest = WBOT_GuardLer(WBOT_BestMundoNome())
	if dest == nil then WBOT_GuardAviso("no keeper yet: pick a character in the Gear list and click Set as keeper"); return nil end
	if string.lower(dest) == string.lower(uiGetMyInfo("Role") or "") then WBOT_GuardAviso("this character is the keeper"); return nil end
	return P, dest
end

function WBOT_GuardIr(dest, tudo, n)
	local agora = WBOT_Agora()
	if WBOT_BolsaNpc("mail") == nil then WBOT_GuardAviso("no Post Officer known on this map"); return end
	WBOT.bolsaSemAte = nil
	WBOT.bolsa = {inicio = agora, ini = WBOT_GuardaIniCaca(), correio = WBOT_TabId(), so = "correio", gear = {dest = dest, tudo = tudo, nomes = {}, tirei = {}}}
	WBOT_Log("GEAR sending " .. (tudo and "ALL gear" or (n .. " unused item(s)")) .. " to the keeper " .. dest)
end

-- botao "Send unused to keeper"
function WBOT_GuardSobras()
	if WBOT.bolsa then WBOT_BolsaCancelar(WBOT_Agora()); return end
	if WBOT_GearDados() and WBOT_EntregaSouGuard() then WBOT_EntregaAgora(); return end   -- v2.278
	local P, dest = WBOT_GuardPode()
	if P == nil then return end
	local n = table.getn(WBOT_GuardLista(P, false))
	if n == 0 then WBOT_GuardAviso("nothing to send: bound items and what this character can use stay"); return end
	WBOT_GuardIr(dest, false, n)
end

-- botao "Send ALL to keeper": sempre com a janela de confirmacao do jogo
function WBOT_GuardTudo()
	if WBOT.bolsa then WBOT_BolsaCancelar(WBOT_Agora()); return end
	local P, dest = WBOT_GuardPode()
	if P == nil then return end
	local nb, nv, presas = table.getn(WBOT_GuardLista(P, true)), 0, 0
	for _, it in pairs(P.veste) do
		if WBOT_GuardLivre(it) then nv = nv + 1 else presas = presas + 1 end
	end
	if nb + nv == 0 then WBOT_GuardAviso("nothing to send: every piece is bound"); return end
	local txt = string.format("Send ALL gear of this character to %s?\n%d from the bag and %d being WORN (they will be taken off).\n%d worn piece(s) are bound and stay. The bot stops at the end.",
		dest, nb, nv, presas)
	local ok, form = pcall(uiMessageBox, txt, "WBOT", true, true, true)
	local cb = ok and form and SAPI and SAPI.AddDefaultMessageBoxCallBack
	if not cb then WBOT_GuardAviso("the confirmation window did not open: nothing was sent"); return end
	SAPI.AddDefaultMessageBoxCallBack(form, function() WBOT_GuardConfirmou(dest) end, nil, nil)
end

function WBOT_GuardConfirmou(dest)
	if WBOT.bolsa then return end
	local P, d2 = WBOT_GuardPode()
	if P == nil then return end
	if d2 ~= dest then WBOT_GuardAviso("the keeper changed: click again"); return end
	WBOT_GuardIr(dest, true)
end

function WBOT_GuardTirando()
	local B = WBOT.bolsa
	return B ~= nil and B.gear ~= nil and B.gear.tudo == true
end

-- correio aberto e nada mais na bolsa para mandar: tira a proxima peca livre do corpo. true = ainda tem trabalho
function WBOT_GuardTirar(agora, B)
	local G = B.gear
	if G == nil or not G.tudo then return false end
	B.desde = agora
	local W = G.espera
	if W then
		for _, it in ipairs((WBOT_BolsaItens())) do
			if it.cid == W.cid and not W.tinha[tostring(it.oid)] then
				G.espera = nil
				B.correio[it.oid] = it.cid
				G.nomes[tostring(it.oid)] = W.it
				table.insert(G.tirei, {oid = it.oid, parte = W.parte})
				return true
			end
		end
		if agora - W.t < WBOT_GUARD_TIRA_ESPERA then return true end
		WBOT_Log("GEAR could not take off " .. WBOT_GearDescr(W.it))
		G.espera = nil
	end
	local lst, livres = WBOT_BolsaItens()
	if livres < 1 then WBOT_Log("GEAR bag full: worn pieces stay"); return false end
	local P = WBOT_VestirEu()
	if P == nil or uiItemUnequip == nil then return false end
	G.pos = G.pos or 0
	while G.pos < 13 do
		local pos = G.pos
		G.pos = pos + 1
		local it = P.veste[pos]
		local parte = _G["EV_EQUIP_PART_" .. tostring(WBOT_CARTAO_PARTES[pos])]
		if it and parte and WBOT_GuardLivre(it) then
			local tinha = {}
			for _, x in ipairs(lst) do tinha[tostring(x.oid)] = true end
			G.espera = {cid = it.cid, it = it, parte = parte, t = agora, tinha = tinha}
			WBOT.destravaAte, WBOT.destravaCls = agora + 20, it.cid     -- volta a bolsa com outro id: a grade/Keep nao apaga
			pcall(uiItemUnequip, parte, -1, -1, -1)
			return true
		end
	end
	return false
end

-- uma carta saiu: registro (quem mandou, para quem, o que)
function WBOT_GuardEnviou(B, oid)
	local b = B.gear.nomes[tostring(oid)]
	B.desde = WBOT_Agora()
	WBOT_Log("GEAR sent " .. (b and WBOT_GearDescr(b) or tostring(oid)) .. " to " .. B.gear.dest)
	local ok, f = pcall(io.open, WBOT_GuardEnviosArq(), "a")
	if ok and f and b then
		f:write(string.format("%d\t%s\t%s\t%d\t%d\t%d\t%s\t%s\n", os.time(), tostring(uiGetMyInfo("Role")), B.gear.dest, b.cid, b.cor or 0, b.plus or 0, b.nome or "", tostring(b.niv or "-")))
	end
	if ok and f then f:close() end
end

-- fim da ida: o que foi tirado do corpo e nao saiu volta ao corpo; foi tudo = para o bot (ficou sem equipamento)
function WBOT_GuardFim(B)
	local G = B.gear
	WBOT.guardVolta = {}
	local foi = 0
	for _, x in ipairs(G.tirei) do
		if uiItemGetBagItemInfoByObjectId(x.oid) ~= nil then table.insert(WBOT.guardVolta, x) else foi = foi + 1 end
	end
	if G.espera then WBOT.guardVoltaCid = G.espera end
	if foi > 0 and WBOT.ligado then WBOT_Desligar("Stopped: gear sent to the keeper") end
end

function WBOT_GuardTick(agora)
	if WBOT.bolsa or agora < (WBOT.guardProx or 0) then return end
	WBOT.guardProx = agora + 1
	local W = WBOT.guardVoltaCid
	if W then                                             -- cancelado com uma peca a caminho da bolsa
		WBOT.guardVoltaCid = nil
		WBOT.guardVolta = WBOT.guardVolta or {}
		for _, it in ipairs((WBOT_BolsaItens())) do
			if it.cid == W.cid and not W.tinha[tostring(it.oid)] then table.insert(WBOT.guardVolta, {oid = it.oid, parte = W.parte}); break end
		end
	end
	local x = WBOT.guardVolta and table.remove(WBOT.guardVolta)
	if x then
		local ok, oid = pcall(uiItemGetCurEquipItemByPart, x.parte)
		if ok and (oid == nil or oid == 0) then pcall(uiItemEquipItemByPart, x.oid, x.parte) end
	end
end
