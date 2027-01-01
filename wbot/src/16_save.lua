-- WBOT modulo 16_save: aba Save (v2.103): salvar a configuracao com um nome e importar em outro personagem.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)
--
-- Arquivo comum do PC: <pasta ui>/wbot_saves.txt, um bloco por save:
--   S<TAB>nome<TAB>personagem<TAB>data
--   chave=valor            (as chaves do wbot_<personagem>.cfg)
--   E
-- Gravado por .tmp + troca (como o Bestiary). Cada janela rele o arquivo a cada WBOT_SAVE_RELER s com a aba aberta
-- e redesenha quando muda: o save feito num client aparece nos outros sem -wbotr.
-- Importar copia as chaves para o cfg deste personagem (as que o save nao tem saem, para ficar igual), menos as do
-- proprio personagem (WBOT_SAVE_FORA), e recarrega a janela na hora.

WBOT_SAVE_ARQ = "wbot_saves.txt"
WBOT_SAVE_RELER = 2
WBOT_SAVE_LINHAS = 10
WBOT_SAVE_NOME_MAX = 24
-- coisas do personagem (nao vao no save nem sao trocadas ao importar)
WBOT_SAVE_FORA = {
	WBotPagina = true, WBotMin = true, WBotLog = true,
	WBotQSel = true, WBotQDes = true, WBotQPonto = true, WBotNpcAus = true,
	WBotArmaOid = true, WBotArmaV4 = true, WBotEncBagOid = true, WBotArmaCls = true, WBotEncOid = true, WBotEncCls = true, WBotEnc2Oid = true, WBotEnc2Cls = true, WBotEnc3Oid = true, WBotEnc3Cls = true, WBotEnc4Oid = true, WBotEnc4Cls = true, WBotEnc5Oid = true, WBotEnc5Cls = true, WBotEnc6Oid = true, WBotEnc6Cls = true, WBotEqFix1Oid = true, WBotEqFix1Cls = true, WBotEqFix2Oid = true, WBotEqFix2Cls = true, WBotEqFix3Oid = true, WBotEqFix3Cls = true, WBotEncV2 = true,
	WBotEntra = true, WBotEntraT = true, WBotEntraMundo = true,
	WBotBestVis = true, WBotBestVer = true,
	WBotTravaRangePos = true, WBotConf = true,
	WBotPeca = true,   -- v2.266
	WBotQMoonDia = true,   -- v3.15
	WBotEntregaT = true,   -- v2.278
	WBotCaveFeita = true,   -- v2.229
	WBotPTFeito = true, WBotPTLid = true, WBotPTLidT = true, WBotRot = true, WBotRotCmd = true,   -- v3.4/3.5
	WBotVivo = true, WBotLiderVolta = true, WBotTimeUlt = true,   -- v2.225: volta depois da queda
	WBotHlContas = true, WBotHlHome = true, WBotHlPedraT = true,   -- v2.205: contas, Return Spot e recarga da pedra
}
WBOT_SAVE_FORA_PREFIXO = {"WBotCvLink", "WBotBestVis_", "WBotTMem_"}

function WBOT_SaveFora(k)
	if WBOT_SAVE_FORA[k] then return true end
	for _, p in ipairs(WBOT_SAVE_FORA_PREFIXO) do
		if string.sub(k, 1, string.len(p)) == p then return true end
	end
	return false
end

function WBOT_SaveTexto()
	if io == nil or io.open == nil or WBOT_CFG_DIR == nil then return nil end
	local ok, f = pcall(io.open, WBOT_CFG_DIR .. WBOT_SAVE_ARQ, "r")
	if not ok or f == nil then return "" end
	local t = f:read("*a") or ""
	f:close()
	return t
end

-- lista {{nome, char, data, v = {chave = valor}}} na ordem do arquivo; so blocos completos (com E)
function WBOT_SaveLer(texto)
	local lista, atual = {}, nil
	local ini = 1
	while ini <= string.len(texto) do
		local _, fim, linha = string.find(texto, "([^\n]*)\n?", ini)
		if fim == nil or fim < ini then break end
		ini = fim + 1
		linha = string.gsub(linha, "\r$", "")
		local _, _, nome, ch, dt = string.find(linha, "^S\t([^\t]*)\t([^\t]*)\t?(.*)$")
		if nome then
			atual = {nome = nome, char = ch, data = dt, v = {}}
		elseif linha == "E" then
			if atual then table.insert(lista, atual) end
			atual = nil
		elseif atual then
			local _, _, k, v = string.find(linha, "^([%w_]+)=(.*)$")
			if k then atual.v[k] = v end
		end
	end
	return lista
end

function WBOT_SaveLista()
	local t = WBOT_SaveTexto()
	if t ~= nil and t ~= WBOT.saveTexto then
		WBOT.saveTexto = t
		WBOT.saveLista = WBOT_SaveLer(t)
	end
	return WBOT.saveLista or {}
end

function WBOT_SaveEscrever(lista)
	if io == nil or io.open == nil or WBOT_CFG_DIR == nil then return false end
	local partes = {}
	for _, s in ipairs(lista) do
		table.insert(partes, "S\t" .. s.nome .. "\t" .. (s.char or "") .. "\t" .. (s.data or ""))
		local ks = {}
		for k, _ in pairs(s.v) do table.insert(ks, k) end
		table.sort(ks)
		for _, k in ipairs(ks) do table.insert(partes, k .. "=" .. s.v[k]) end
		table.insert(partes, "E")
	end
	local texto = table.concat(partes, "\n") .. "\n"
	local nome = string.gsub(tostring(WBOT_CfgNome() or "x"), "[^%w]", "_")
	local tmp = WBOT_CFG_DIR .. "wbot_saves_" .. nome .. ".tmp"
	local ok, f = pcall(io.open, tmp, "w")
	if not ok or f == nil then return false end
	f:write(texto)
	f:close()
	local okR = false
	if os and os.rename then
		pcall(os.remove, WBOT_CFG_DIR .. WBOT_SAVE_ARQ)
		local ok2, r = pcall(os.rename, tmp, WBOT_CFG_DIR .. WBOT_SAVE_ARQ)
		okR = ok2 and r
	end
	if not okR then
		local ok3, g = pcall(io.open, WBOT_CFG_DIR .. WBOT_SAVE_ARQ, "w")
		if not ok3 or g == nil then return false end
		g:write(texto)
		g:close()
		if os and os.remove then pcall(os.remove, tmp) end
	end
	WBOT.saveTexto = nil
	return true
end

function WBOT_SaveMsg(t)
	local lb = WBOT_Filho("lbSvMsg")
	if lb then lb:SetText(t) end
end

-- botao Save: grava a configuracao deste personagem com o nome da caixa (mesmo nome = substitui)
function WBOT_SaveSalvar()
	if WBOT_Salvar then pcall(WBOT_Salvar) end   -- caixas de texto ainda nao gravadas
	local eb = WBOT_Filho("ebSvNome")
	local nome = eb and eb:getText() or ""
	nome = string.gsub(nome, "[\t\r\n=]", " ")
	nome = string.gsub(nome, "^%s+", "")
	nome = string.gsub(nome, "%s+$", "")
	if string.len(nome) > WBOT_SAVE_NOME_MAX then nome = string.sub(nome, 1, WBOT_SAVE_NOME_MAX) end
	if nome == "" then WBOT_SaveMsg("Type a save name first."); return end
	if not WBOT_CfgCarregar() or not WBOT_CFG.ok then WBOT_SaveMsg("Cannot write files here."); return end
	local v = {}
	for k, val in pairs(WBOT_CFG.v) do
		if not WBOT_SaveFora(k) then v[k] = val end
	end
	local data = (os and os.date) and os.date("%d/%m %H:%M") or ""
	local lista, achou = {}, false
	for _, s in ipairs(WBOT_SaveLer(WBOT_SaveTexto() or "")) do
		if s.nome == nome then
			table.insert(lista, {nome = nome, char = WBOT_CfgNome(), data = data, v = v})
			achou = true
		else
			table.insert(lista, s)
		end
	end
	if not achou then table.insert(lista, {nome = nome, char = WBOT_CfgNome(), data = data, v = v}) end
	if WBOT_SaveEscrever(lista) then
		WBOT_SaveMsg((achou and "Replaced: " or "Saved: ") .. nome)
		pcall(WBOT_Log, "SAVE " .. nome)
	else
		WBOT_SaveMsg("Could not write " .. WBOT_SAVE_ARQ)
	end
	WBOT_SaveDesenhar()
end

-- botao Import da linha i: copia o save para este personagem e recarrega a janela
function WBOT_SaveImportar(i)
	local s = WBOT_SaveLista()[(WBOT.saveIni or 0) + i]
	if s == nil then return end
	if not WBOT_CfgCarregar() then return end
	for k, _ in pairs(WBOT_CFG.v) do        -- o que o save nao tem volta ao padrao
		if s.v[k] == nil and not WBOT_SaveFora(k) then WBOT_CFG.v[k] = nil end
	end
	for k, val in pairs(s.v) do
		if not WBOT_SaveFora(k) then
			WBOT_CFG.v[k] = val
			if uiSetUserConfig then pcall(uiSetUserConfig, k, val) end
		end
	end
	WBOT_CfgGravar()
	WBOT_SaveJanela()
	WBOT_SaveMsg("Imported: " .. s.nome .. " (from " .. (s.char or "?") .. ")")
	pcall(WBOT_Log, "SAVE import " .. s.nome .. " from " .. (s.char or "?"))
	WBOT_SaveDesenhar()
end

-- a janela inteira com os valores do cfg (sem -wbotr). v3.8: tambem quando o mundo so e conhecido depois
function WBOT_SaveJanela()
	WBOT.cfgTrocou = nil
	WBOT.bestVer = nil
	pcall(WBOT_Carregar)
	pcall(WBOT_LootCarregar)
	pcall(WBOT_Bloq_Carregar)
	pcall(WBOT_FayCarregar)
	pcall(WBOT_FollowCarregar)
	WBOT.leDe = nil                  -- v2.120: precos do leilao
	pcall(WBOT_LeilaoDesenhar)
	pcall(WBOT_QPontoMostrar)
end

function WBOT_SaveRolar(d)
	local n = table.getn(WBOT_SaveLista())
	local ini = (WBOT.saveIni or 0) + d * WBOT_SAVE_LINHAS
	if ini > n - 1 then ini = n - 1 end
	if ini < 0 then ini = 0 end
	ini = ini - math.mod(ini, WBOT_SAVE_LINHAS)
	WBOT.saveIni = ini
	WBOT_SaveDesenhar()
end

function WBOT_SaveDesenhar()
	local lista = WBOT_SaveLista()
	local n = table.getn(lista)
	local ini = WBOT.saveIni or 0
	if ini >= n then ini = math.max(0, n - 1); ini = ini - math.mod(ini, WBOT_SAVE_LINHAS); WBOT.saveIni = ini end
	for i = 1, WBOT_SAVE_LINHAS do
		local s = lista[ini + i]
		local lb, bt = WBOT_Filho("lbSv" .. i), WBOT_Filho("btSvImp" .. i)
		if lb then
			if s then
				lb:SetText(s.nome .. " - " .. (s.char or "") .. ((s.data and s.data ~= "") and (" " .. s.data) or ""))
				lb:Show()
			else
				lb:SetText("")
				lb:Hide()
			end
		end
		if bt then if s then bt:Show() else bt:Hide() end end
	end
	local vazio = WBOT_Filho("lbSvVazio")
	if vazio then if n == 0 then vazio:Show() else vazio:Hide() end end
	local pg = WBOT_Filho("lbSvPag")
	if pg then
		if n > WBOT_SAVE_LINHAS then
			pg:SetText((ini + 1) .. "-" .. math.min(n, ini + WBOT_SAVE_LINHAS) .. " of " .. n)
		else
			pg:SetText("")
		end
	end
	WBOT.saveDesenhado = WBOT.saveTexto
end

-- no OnUpdate: com a aba Save aberta, rele o arquivo e redesenha se outro client salvou
function WBOT_SaveTick(agora)
	if WBOT.pagina ~= "save" then return end
	if agora < (WBOT.saveProx or 0) then return end
	WBOT.saveProx = agora + WBOT_SAVE_RELER
	local f = WBOT_Form()
	if f == nil or (f.getVisible and not f:getVisible()) then return end
	WBOT_SaveLista()
	if WBOT.saveTexto ~= WBOT.saveDesenhado then WBOT_SaveDesenhar() end
end
