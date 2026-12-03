-- WBOT modulo 52_mapa: Mapa da cave.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

-- ===== v1.134: mapa da cave (sem mexer no data.evp). O M da cave fica vazio quando a imagem do map_zone.csv nao
-- existe (ex.: honghuadong.dds da Laurel Wonderland). A janela frmWBotMapa monta o mapa com as imagens do minimapa que
-- ja estao no data.evp (scene/texture/minimap/<mapa>/<bloco>_0..3.dds; tabela WBOT_MAPAS, wbot_mapas.py), y maior em
-- cima como no M, com um ponto vermelho na posicao do personagem. Abre junto com o M dentro de cave com mapa na tabela
-- (caixa WBotMapaM, padrao ligada) ou pelo comando -wbotmapa.
WBOT_MAPA_PX = 512
-- v1.154: zoom do Cave map (botoes - e + no titulo, cfg WBotMapaZoom): lado maximo do mapa em pixels; a altura vai
-- ate 3/4 disso. Padrao = 960
WBOT_MAPA_ZOOM = {512, 640, 800, 960, 1120, 1280}
WBOT_MAPA_ZOOM_PADRAO = 4

function WBOT_MapaZoomNivel()
	local z = tonumber(WBOT_GetCfg("WBotMapaZoom") or "")
	if z == nil or WBOT_MAPA_ZOOM[z] == nil then z = WBOT_MAPA_ZOOM_PADRAO end
	return z
end

function WBOT_MapaZoom(d)
	local z = WBOT_MapaZoomNivel() + d
	if z < 1 then z = 1 end
	if z > table.getn(WBOT_MAPA_ZOOM) then z = table.getn(WBOT_MAPA_ZOOM) end
	WBOT_SetCfg("WBotMapaZoom", tostring(z))
	WBOT.mapaCena, WBOT.mapaChave = nil, nil      -- o tick remonta
	WBOT.mapaProx = 0
end

-- poe o filho w em (rx, ry) relativo a janela a
function WBOT_MapaPor(a, nome, rx, ry)
	local w = SAPI.GetChild(a, nome)
	if w == nil or not w.MoveTo_Offset then return end
	local ax, ay = uiGetWidgetRect(a)
	local wx, wy = uiGetWidgetRect(w)
	if ax and wx then pcall(w.MoveTo_Offset, w, ax + rx - wx, ay + ry - wy) end
end
WBOT_MAPA_FMT = {"minimap/%s/%s", "scene/texture/minimap/%s/%s", "minimap/%s/%s.dds", "scene/texture/minimap/%s/%s.dds"}

function WBOT_Mapa()
	local f = WBOT_Form()
	local p = f and SAPI.GetParent(f)
	local a = p and SAPI.GetChild(p, "frmWBotMapa")
	if a == nil then a = uiGetglobal("layWorld.frmWBotMapa") end
	return a
end

function WBOT_MapaImg(mapa, nome)
	local ordem = {}
	if WBOT.mapaFmt then table.insert(ordem, WBOT.mapaFmt) end
	for i = 1, table.getn(WBOT_MAPA_FMT) do table.insert(ordem, i) end
	for _, i in ipairs(ordem) do
		local ok, img = pcall(SAPI.GetImage, string.format(WBOT_MAPA_FMT[i], mapa, nome))
		if ok and img and img ~= 0 then
			WBOT.mapaFmt = i
			return img
		end
	end
	return nil
end

-- v1.155: o Cave map dentro da janela M do jogo. A area do mapa do M (800x540 no Nimbus e no oficial) vem de um
-- frmZone*/frmContinent* filho do M; sem ele, M + (16,88). A janela frmWBotMapa fica em cima dessa area, sem titulo,
-- com o fundo de pergaminho, e o mapa ocupa o maximo que cabe, centralizado.
WBOT_MAPA_AREA_NOMES = {"frmZone001", "frmZone01", "frmZone1", "frmContinent01", "frmContinent1", "frmZone", "frmContinent"}
function WBOT_MapaArea(M)
	local mx, my, mw, mh = uiGetWidgetRect(M)
	if mx == nil then return nil end
	for i = 1, table.getn(WBOT_MAPA_AREA_NOMES) do
		local f = SAPI.GetChild(M, WBOT_MAPA_AREA_NOMES[i])
		if f then
			local x, y, w, h = uiGetWidgetRect(f)
			if x and w and h and w >= 200 and h >= 150 and x >= mx and y >= my then return x, y, w, h end
		end
	end
	return mx + 16, my + 88, 800, 540
end

function WBOT_MapaModo(a, dentro, larg, alt)
	local nomes = {"lbMpTit", "btMpMenos", "btMpMais", "btMpFechar", "lbMpFundo"}
	for i = 1, table.getn(nomes) do
		local w = SAPI.GetChild(a, nomes[i])
		if w then if dentro then w:Hide() else w:Show() end end
	end
	local p = SAPI.GetChild(a, "lbMpPapel")
	if p then
		if dentro then
			if p.SetSize then pcall(p.SetSize, p, larg, alt) end
			p:Show()
		else
			p:Hide()
		end
	end
end

function WBOT_MapaMontar(a, cena, area)
	local m = WBOT_MAPAS and WBOT_MAPAS[cena]
	if m == nil then return 0 end
	for i = 1, 16 do local l = SAPI.GetChild(a, "lbMpA" .. i); if l then l:Hide() end end
	for i = 1, 64 do local l = SAPI.GetChild(a, "lbMpB" .. i); if l then l:Hide() end end
	-- v1.153: zoom = a maior peca que cabe nos 512x512 (SetSize), mapa centralizado na largura e a janela com a altura
	-- do mapa. Sem SetSize no client: o layout antigo (pecas de 128 ou 64)
	local ok = 0
	local bl = m[6]
	local l1 = SAPI.GetChild(a, "lbMpB1")
	if l1 and l1.SetSize and uiGetWidgetRect and l1.MoveTo_Offset then
		local cols, rows = 2 * m[4], 2 * m[5]
		local tam, larg, alt, ox, oy
		if area then
			larg, alt = area[3], area[4]
			tam = math.min(256, math.floor((larg - 8) / cols), math.floor((alt - 8) / rows))
			ox = math.floor((larg - cols * tam) / 2) - 4
			oy = math.floor((alt - rows * tam) / 2)
		else
			local N = WBOT_MAPA_ZOOM[WBOT_MapaZoomNivel()]
			tam = math.min(256, math.floor(N / cols), math.floor(N * 3 / 4 / rows))
			larg = math.max(320, cols * tam + 8)
			ox = math.floor((larg - 8 - cols * tam) / 2)
			alt = 26 + rows * tam + 8
			oy = 26
		end
		pcall(a.SetSize, a, larg, alt)
		local fundo = SAPI.GetChild(a, "lbMpFundo")
		if fundo and fundo.SetSize then pcall(fundo.SetSize, fundo, larg, alt) end
		WBOT_MapaModo(a, area ~= nil, larg, alt)
		if not area then
			WBOT_MapaPor(a, "btMpMenos", larg - 68, 4)
			WBOT_MapaPor(a, "btMpMais", larg - 44, 4)
			WBOT_MapaPor(a, "btMpFechar", larg - 20, 5)
		end
		local ax, ay = uiGetWidgetRect(a)
		local idx = 0
		for i = 1, table.getn(bl), 3 do
			local arq, bx, by = bl[i], bl[i + 1], bl[i + 2]
			for q = 0, 3 do
				local qx = q - 2 * math.floor(q / 2)
				local col = bx * 2 + qx
				local row = (m[5] - 1 - by) * 2 + (1 - math.floor(q / 2))   -- y maior em cima
				local img = WBOT_MapaImg(m[1], arq .. "_" .. q)
				idx = idx + 1
				local lb = SAPI.GetChild(a, "lbMpB" .. idx)
				if lb and img then
					pcall(lb.SetSize, lb, tam, tam)
					local lx, ly = uiGetWidgetRect(lb)
					if ax and lx then
						pcall(lb.MoveTo_Offset, lb, ax + 4 + ox + col * tam - lx, ay + oy + row * tam - ly)
					end
					lb:SetBackgroundImage(img)
					lb:Show()
					ok = ok + 1
				end
			end
		end
		WBOT.mapaCena, WBOT.mapaTam, WBOT.mapaOk, WBOT.mapaOx, WBOT.mapaOy = cena, tam, ok, ox, oy
		if WBOT_Log then pcall(WBOT_Log, "MAP cena " .. cena .. " " .. m[1] .. " pieces " .. ok .. " tam " .. tam) end
		return ok
	end
	WBOT.mapaOx, WBOT.mapaOy = 0, 26
	local n = math.max(m[4], m[5])
	local grupo, lado = "A", 4
	if n > 2 then grupo, lado = "B", 8 end
	for i = 1, table.getn(bl), 3 do
		local arq, bx, by = bl[i], bl[i + 1], bl[i + 2]
		for q = 0, 3 do
			local qx = q - 2 * math.floor(q / 2)
			local col = bx * 2 + qx
			local row = (m[5] - 1 - by) * 2 + (1 - math.floor(q / 2))   -- y maior em cima
			local lb = SAPI.GetChild(a, "lbMp" .. grupo .. (row * lado + col + 1))
			local img = WBOT_MapaImg(m[1], arq .. "_" .. q)
			if lb and img then
				lb:SetBackgroundImage(img)
				lb:Show()
				ok = ok + 1
			end
		end
	end
	WBOT.mapaCena, WBOT.mapaTam, WBOT.mapaOk = cena, WBOT_MAPA_PX / lado, ok
	if WBOT_Log then pcall(WBOT_Log, "MAP cena " .. cena .. " " .. m[1] .. " pieces " .. ok .. " fmt " .. tostring(WBOT.mapaFmt)) end
	return ok
end

function WBOT_MapaComando()
	WBOT.mapaManual = not WBOT.mapaManual
	WBOT.mapaManualCmd = WBOT.mapaManual   -- v1.160: -wbotmapa mostra mesmo em cave com mapa do jogo
	local c = uiWorldMap_GetSelfCurSceneInfo()
	if WBOT.mapaManual and not (c and WBOT_MAPAS and WBOT_MAPAS[c]) then
		uiClientMsg("WBOT: no cave map for this place (scene " .. tostring(c) .. ")", true)
		WBOT.mapaManual = nil
	end
end

-- v1.135: a tecla M (ToggleWorldMap) chama layWorld_frmWorldMapEx_ToggleWorldMap; na cave sem imagem ela nao abre
-- nada (o M nunca fica visivel e a v1.134 nao via). O embrulho: em cena com mapa na WBOT_MAPAS, M abre/fecha a
-- janela "Cave map"; fora dela, o M do jogo. Reinstalado no tick (como o chat); nunca guarda embrulho como original.
-- v1.160: caves em que o M do jogo ja tem mapa proprio (ex.: Happiness Hall) ficam com o M original. Conhecidas em
-- WBOT_MAPA_NATIVO; as outras sao descobertas na hora: o M e chamado primeiro e, se o jogo o abrir, a cena entra em
-- WBOT.mapaNativo e o Cave map nao aparece mais nela.
WBOT_MAPA_NATIVO = {[3] = true}
function WBOT_MapaNativo(c)
	return c ~= nil and (WBOT_MAPA_NATIVO[c] or (WBOT.mapaNativo and WBOT.mapaNativo[c])) and true or false
end

function WBOT_MapaToggle(self)
	local c = uiWorldMap_GetSelfCurSceneInfo()
	local orig = WBOT_MAPA_TOGGLE_ORIG
	if orig and WBOT_EhEmbrulho(orig) then orig = nil end
	if c and WBOT_MAPAS and WBOT_MAPAS[c] and WBOT_GetCfg("WBotMapaM") ~= "0" and not WBOT_MapaNativo(c) then
		WBOT.mapaProx = 0
		if WBOT.mapaManual then
			WBOT_MapaFechar()
			return
		end
		local M = uiGetglobal("layWorld.frmWorldMapEx")
		local antes = M and M:getVisible()
		if orig then pcall(orig, self) end
		if M and not antes and M:getVisible() then
			WBOT.mapaNativo = WBOT.mapaNativo or {}
			WBOT.mapaNativo[c] = true   -- o jogo tem mapa desta cave: fica o original
			return
		end
		WBOT.mapaManual = true
		WBOT_MapaAbrirM()
		return
	end
	if orig and not WBOT_EhEmbrulho(orig) then
		local r = orig(self)
		return r
	end
end
WBOT_EMBRULHOS[WBOT_MapaToggle] = true

function WBOT_MapaInstalar()
	local atual = layWorld_frmWorldMapEx_ToggleWorldMap
	if atual ~= nil and atual ~= WBOT_MapaToggle then
		if not WBOT_EhEmbrulho(atual) then WBOT_MAPA_TOGGLE_ORIG = atual end
		layWorld_frmWorldMapEx_ToggleWorldMap = WBOT_MapaToggle
	end
end

-- v1.155: forca o M do jogo a aparecer (na cave o ToggleWorldMap nao abre). Se o jogo o esconder logo em seguida,
-- o WBOT_MapaTick volta para a janela propria (WBOT.mapaEmbedFalhou, ate recarregar).
function WBOT_MapaAbrirM()
	WBOT.mapaEmbed = nil
	if WBOT.mapaEmbedFalhou then return end
	local M = uiGetglobal("layWorld.frmWorldMapEx")
	if M == nil then return end
	if not M:getVisible() then
		if M.ShowAndFocus then pcall(M.ShowAndFocus, M) else pcall(M.Show, M) end
	end
	if M:getVisible() then
		WBOT.mapaEmbed = true
		WBOT.mapaEmbedDesde = WBOT_Agora()
		WBOT.mapaChave = nil
	end
end

function WBOT_MapaFechar()
	WBOT.mapaManual = nil
	WBOT.mapaEmbed = nil
	local M = uiGetglobal("layWorld.frmWorldMapEx")
	if M and M:getVisible() then M:Hide() end
	local a = WBOT_Mapa()
	if a then a:Hide() end
end

function WBOT_MapaTick()
	local agora = WBOT_Agora()
	if agora < (WBOT.mapaProx or 0) then return end
	WBOT.mapaProx = agora + 0.2
	local a = WBOT_Mapa()
	if a == nil then return end
	if WBOT_MAPA_ULT and SAPI.Equal and not SAPI.Equal(WBOT_MAPA_ULT, a) then pcall(WBOT_MAPA_ULT.Hide, WBOT_MAPA_ULT) end
	WBOT_MAPA_ULT = a
	local c, x, y = uiWorldMap_GetSelfCurSceneInfo()
	local M = uiGetglobal("layWorld.frmWorldMapEx")
	local mVis = M and M:getVisible()
	local m = c and WBOT_MAPAS and WBOT_MAPAS[c]
	if not WBOT.mapaManual then WBOT.mapaManualCmd = nil end
	-- v1.160: cave com mapa do jogo = M original (sem Cave map); o Cave map so abre pela tecla M (WBOT_MapaToggle)
	-- ou pelo -wbotmapa, nunca mais por cima de um M aberto por outro caminho
	if m and WBOT_MapaNativo(c) and not WBOT.mapaManualCmd then m = nil end
	if WBOT.mapaEmbed and not mVis then
		if agora - (WBOT.mapaEmbedDesde or 0) < 0.6 then
			WBOT.mapaEmbedFalhou = true   -- o jogo fechou o M sozinho: janela propria
			WBOT.mapaEmbed, WBOT.mapaChave = nil, nil
			if WBOT_Log then pcall(WBOT_Log, "MAP: game closed the M window, using the WBOT window") end
		else
			WBOT.mapaManual, WBOT.mapaEmbed = nil, nil   -- o jogador fechou o M
		end
	end
	if not m then WBOT.mapaEmbed = nil end
	if not m or not WBOT.mapaManual then
		if a:getVisible() then a:Hide() end
		WBOT.mapaAberto = nil
		return
	end
	local area
	if WBOT.mapaEmbed then
		local x0, y0, w0, h0 = WBOT_MapaArea(M)
		if x0 then area = {x0, y0, w0, h0} end
	end
	local chave = c .. ":" .. (area and (area[3] .. "x" .. area[4]) or ("z" .. WBOT_MapaZoomNivel()))
	if WBOT.mapaChave ~= chave then
		WBOT.mapaChave = chave
		WBOT_MapaMontar(a, c, area)
	end
	if not WBOT.mapaAberto then
		WBOT.mapaAberto = true
		pcall(a.ShowAndFocus, a)
		if not a:getVisible() then a:Show() end
	end
	if area and a.MoveTo_Offset then
		-- acompanha o M (ele pode ser arrastado) e fica na frente dele
		local ax, ay = uiGetWidgetRect(a)
		if ax and (ax ~= area[1] or ay ~= area[2]) then
			pcall(a.MoveTo_Offset, a, area[1] - ax, area[2] - ay)
			pcall(a.ShowAndFocus, a)
		end
		WBOT_MapaTextosM(M, a, m, x, y)
	end
	local t = SAPI.GetChild(a, "lbMpTit")
	if t and not area then
		local txt = string.format("Cave map (scene %d)  you: %d, %d", c, math.floor(x or 0), math.floor(y or 0))
		if (WBOT.mapaOk or 0) == 0 then txt = "Cave map: images not found (scene " .. c .. ")" end
		t:SetText(txt)
	end
	-- ponto do personagem
	local eu = SAPI.GetChild(a, "lbMpEu")
	if eu and x and uiGetWidgetRect and eu.MoveTo_Offset then
		local k = 2 * WBOT.mapaTam / 256
		local px = (x - m[2]) * k
		local py = (m[3] + m[5] * 256 - y) * k
		local ax, ay = uiGetWidgetRect(a)
		local ex, ey = uiGetWidgetRect(eu)
		if ax and ex then
			local dx, dy = math.floor(ax + 4 + (WBOT.mapaOx or 0) + px - 4 - ex), math.floor(ay + (WBOT.mapaOy or 26) + py - 4 - ey)
			if dx ~= 0 or dy ~= 0 then pcall(eu.MoveTo_Offset, eu, dx, dy) end
		end
		eu:Show()
	end
end

-- v1.155: as linhas "Mouse (X,Y)" e "Player (X,Y)" do M com as coordenadas da cave
function WBOT_MapaTextosM(M, a, m, x, y)
	local lu = SAPI.GetChild(M, "lbUserPos")
	if lu and x then pcall(lu.SetText, lu, math.floor(x) .. "," .. math.floor(y)) end
	local lm = SAPI.GetChild(M, "lbMousePos")
	if lm and uiGetMousePosition then
		local mx, my = uiGetMousePosition()
		local ax, ay, aw, ah = uiGetWidgetRect(a)
		local k = 2 * (WBOT.mapaTam or 64) / 256
		if mx and ax and aw and mx >= ax and my >= ay and mx < ax + aw and my < ay + ah and k > 0 then
			local wx = m[2] + (mx - ax - 4 - (WBOT.mapaOx or 0)) / k
			local wy = m[3] + m[5] * 256 - (my - ay - (WBOT.mapaOy or 0)) / k
			pcall(lm.SetText, lm, math.floor(wx) .. "," .. math.floor(wy))
		end
	end
end
