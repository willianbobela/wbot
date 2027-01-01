-- WBOT modulo 67_rotamem: o que a rota ja fez NESTA cave (Full cave, bosses escolhidos, speed run e modo Quest).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- ===== v2.284 (usuario + log do Char11, 29/12 02:41, Rattan Cave "bosses escolhidos"): no -wbotr a rota recomecava do 1o
-- boss, ja morto, e o time andava ~300 passos de volta ate ele. So a quest de guilda tinha memoria (WBOT_KILL_INST).
-- WBOT_ROTA_MEM e global: sobrevive ao Stop/Start e ao -wbotr; some ao sair da cave, trocar de personagem ou fechar o
-- client. Os pontos sao guardados pela coordenada (a escolha dos bosses muda a rota, os pontos continuam os mesmos).
function WBOT_RotaMemVer(cena, me)
	local M = WBOT_ROTA_MEM
	if M and cena ~= nil and me ~= nil and (M.cena ~= cena or M.me ~= me) then WBOT_ROTA_MEM = nil end
end

function WBOT_RotaMemChave(p)
	return string.format("%d,%d,%d,%d", p[1], p[2], p[3] or 0, p[6] or 0)
end

function WBOT_RotaMemSig(rota)
	local n = table.getn(rota)
	return n .. "/" .. WBOT_RotaMemChave(rota[1]) .. "/" .. WBOT_RotaMemChave(rota[n])
end

-- a cada passo da rota: guarda acoes feitas (boss, porta, transporte) e pontos de caca que ficaram para tras
function WBOT_RotaMemGuardar(R, rota, cena)
	if rota.kill or R.cena ~= cena then return end
	local me = WBOT_CfgNome() or "me"
	WBOT_RotaMemVer(cena, me)
	local M = WBOT_ROTA_MEM
	if M == nil then M = {cena = cena, me = me, feito = {}}; WBOT_ROTA_MEM = M end
	for i in pairs(R.feito or {}) do
		if rota[i] and R.feito[i] and not (R.pulou and R.pulou[i]) then M.feito[WBOT_RotaMemChave(rota[i])] = true end
	end
	if R.ate then return end                 -- voltando pela rota depois de morrer: nao e avanco
	local a = R.memI or R.i
	for i = a, math.min(R.i, table.getn(rota)) - 1 do
		if rota[i][3] == 1 and not (R.pulou and R.pulou[i]) then M.feito[WBOT_RotaMemChave(rota[i])] = true end
	end
	R.memI = R.i
	M.sig, M.i = WBOT_RotaMemSig(rota), R.i
end

function WBOT_RotaMemFim(cena)
	if WBOT_ROTA_MEM and WBOT_ROTA_MEM.cena == cena then WBOT_ROTA_MEM.fim = true end
end

-- rota nova nesta cave: continua de onde estava. "fim" = tudo feito e foi uma recarga: sai da cave
function WBOT_RotaMemUsar(agora, R, rota, cena, cx, cy, cc)
	local M = WBOT_ROTA_MEM
	if rota.kill or M == nil or M.cena ~= cena or M.me ~= (WBOT_CfgNome() or "me") then return nil end
	local n, prim, usou = table.getn(rota), nil, false
	for i, p in ipairs(rota) do
		if M.feito[WBOT_RotaMemChave(p)] then
			usou = true
		elseif prim == nil and (p[3] == 1 or p[3] == 2) then
			prim = i
		end
	end
	if not usou then return nil end
	if prim == nil or (M.fim and M.sig == WBOT_RotaMemSig(rota)) then
		if WBOT.recarregou then
			WBOT_Log("ROUTE everything done in this cave before the reload: leaving")
			return "fim"
		end
		WBOT_ROTA_MEM = nil                  -- Start na mao com tudo feito: confere a rota toda de novo
		return nil
	end
	for i, p in ipairs(rota) do
		if p[3] == 2 and M.feito[WBOT_RotaMemChave(p)] then R.feito[i] = true end
	end
	if rota.direto then
		R.i = prim
	else
		R.i = (M.sig == WBOT_RotaMemSig(rota)) and math.min(n, M.i or prim) or prim
		if cx then R.ultPos = {cx + 1000, cy, cc} end   -- longe desse ponto: vai ate ele pela rota (como depois de morrer)
	end
	R.memI = R.i
	WBOT_Log("ROUTE continuing at " .. R.i .. "/" .. n .. " (the rest was done before in this cave)")
	return nil
end
