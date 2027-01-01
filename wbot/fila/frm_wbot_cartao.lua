-- WBOT v2.258: cartao do personagem na caixa da fila ("Queue to Login"). Lua 5.0 (sem #, %, goto).
-- Carregado pelo frm_wbot_fila1.xml. O WBOT.bat diz a conta, o mundo e os personagens ("quem" -> "cartao"); os itens, o
-- lugar e o time vem do ui/wbot_card_<mundo>_<nome>.txt que o proprio WBOT gravou no jogo (src/56_cartao.lua).
-- Tambem cuida dos dois paineis ao lado da caixa (cartao e mini game): so um aberto por vez, a caixa cresce para o
-- lado (ela e modal: fora dela nada recebe clique) e volta a 300x300 quando fecha.

WCARTAO = WCARTAO or {t = 0, painel = "cartao", nomes = {}, idx = 1, prox = 0, lista = {}, tam = "300x300"}
WCARTAO_TAM = {cartao = {748, 372}, jogo = {748, 522}}
WCARTAO_CLASSE = {fada = "ic_bh_head", mago = "ic_em_head", monge = "ic_fm_head", assassino = "ic_qc_head", tamer = "ic_xq_head"}
WCARTAO_PECA = {[0] = "Robe", "Belt", "Armguard", "Cuff", "Kneepad", "Weapon", "Assistant 1", "Assistant 2", "Boots",
	"Amulet 1", "Amulet 2", "Ring 1", "Ring 2"}
-- so estes metodos do ModelView valem quando vem do arquivo
WCARTAO_METODOS = {SetModel = true, LoadSkin = true, LinkModel = true, LinkSubModel = true}

function WCARTAO_Campos(l)
	local p = {}
	for c in string.gfind(l .. "\t", "([^\t]*)\t") do table.insert(p, c) end
	return p
end

function WCARTAO_Desfaz(s)
	return (string.gsub(s or "", "\\(.)", function(c)
		if c == "n" then return "\n" elseif c == "t" then return "\t" end
		return c
	end))
end

function WCARTAO_Filho(p, nome)
	local ok, w = pcall(SAPI.GetChild, p, nome)
	if ok then return w end
	return nil
end

function WCARTAO_Txt(p, nome, t)
	local w = WCARTAO_Filho(p, nome)
	if w then pcall(function() w:SetText(t) end) end
end

function WCARTAO_Mostra(w, sim)
	if w == nil then return end
	local v = WLOGIN_Visivel(w)
	if sim and not v then w:Show() elseif not sim and v then w:Hide() end
end

-- ===== arquivo do cartao
function WCARTAO_Ler(arq)
	if arq == nil or arq == "" or string.find(arq, "[/\\:]") then return nil end
	local ok, f = pcall(io.open, (WLOGIN_DIR or "ui/") .. arq, "r")
	if not ok or not f then return nil end
	local D = {itens = {}, m3d = {}, time = {}}
	local fim = false
	for l in f:lines() do
		local p = WCARTAO_Campos((string.gsub(l, "\r$", "")))
		local k = p[1]
		if k == "nome" or k == "mundo" then D[k] = WCARTAO_Desfaz(p[2])
		elseif k == "nivel" then D.nivel = tonumber(p[2])
		elseif k == "classe" then D.chave, D.classe = p[2], WCARTAO_Desfaz(p[3])
		elseif k == "hora" then D.hora = tonumber(p[2])
		elseif k == "avisos" and p[7] then      -- v3.4
			D.av = {livres = tonumber(p[2]), total = tonumber(p[3]), vida = tonumber(p[4]), mana = tonumber(p[5]),
				gok = tonumber(p[6]), gt = tonumber(p[7]), dia = p[8] or ""}
		elseif k == "lugar" then D.lugar = {x = tonumber(p[3]), y = tonumber(p[4]), nome = WCARTAO_Desfaz(p[5])}
		elseif k == "item" and tonumber(p[2]) then
			D.itens[tonumber(p[2])] = {nome = WCARTAO_Desfaz(p[4]), icone = WCARTAO_Desfaz(p[5]), dica = WCARTAO_Desfaz(p[6])}
		elseif k == "m3d" and WCARTAO_METODOS[p[2] or ""] then
			local a = {}
			for i = 3, table.getn(p) do
				local tp, v = string.sub(p[i], 1, 1), string.sub(p[i], 2)
				if tp == "n" then table.insert(a, tonumber(v) or 0) else table.insert(a, WCARTAO_Desfaz(v)) end
			end
			table.insert(D.m3d, {p[2], a})
		elseif k == "time" then D.timeHora = tonumber(p[2])
		elseif k == "membro" then
			table.insert(D.time, {nome = WCARTAO_Desfaz(p[2]), nivel = p[3], classe = WCARTAO_Desfaz(p[4]), lider = p[5] == "1"})
		elseif k == "fim" then fim = true end
	end
	f:close()
	if not fim or D.nome == nil then return nil end
	return D
end

function WCARTAO_Ha(t)
	if t == nil then return "?" end
	local s = math.max(0, os.time() - t)
	if s < 90 then return "just now" end
	if s < 5400 then return math.floor(s / 60 + 0.5) .. " min ago" end
	if s < 129600 then return math.floor(s / 3600 + 0.5) .. " h ago" end
	return math.floor(s / 86400 + 0.5) .. " days ago"
end

-- ===== quem vai entrar: nome, como (texto), certeza
function WCARTAO_Quem()
	local C = WCARTAO
	if WLOGIN_REATIVAR and WLOGIN_REATIVAR ~= "" then return WLOGIN_REATIVAR, "Will enter (reconnecting)", true end
	if WLOGIN.modo ~= "off" and WLOGIN_Quantos() > 0 then     -- a lista do servidor ja chegou
		local i, nome = WLOGIN_Escolher()
		if i then return nome, "Will enter", true end
	end
	if WLOGIN.modo == "auto" then
		local mn, mt
		for _, n in ipairs(C.nomes) do
			local c = WLOGIN_Cfg(n.nome)
			if c.WBotEntra == "1" then
				local t = tonumber(c.WBotEntraT or "") or 0
				if mt == nil or t > mt then mn, mt = n.nome, t end
			end
		end
		if mn then return mn, "Will enter", true end
		return C.nomes[1] and C.nomes[1].nome, "Last played (you choose)", false
	elseif WLOGIN.modo == "off" then
		return C.nomes[1] and C.nomes[1].nome, "Last played (you choose)", false
	end
	return C.nomes[1] and C.nomes[1].nome, "Last played (enters: " .. (WLOGIN_MODOS[WLOGIN.modo] or "?") .. ")", false
end

function WCARTAO_Passar(d)
	local C = WCARTAO
	local n = table.getn(C.nomes)
	if n == 0 then return end
	C.mao = true
	C.idx = math.mod(C.idx - 1 + d + n, n) + 1
	C.desenhado = nil
	if C.self then pcall(WCARTAO_Tick, C.self) end        -- na hora (o widget so roda 1 vez por segundo)
end

function WCARTAO_Painel(qual)
	local C = WCARTAO
	if C.painel == qual then C.painel = nil else C.painel = qual end
	C.ajuste = 0
	if WJOGO_Pausar then pcall(WJOGO_Pausar, C.painel ~= "jogo") end
	if C.self then pcall(WCARTAO_Tick, C.self) end
end

-- a caixa cresce/volta e fica no centro (a ancora do jogo pode ou nao refazer o centro: confere e corrige)
function WCARTAO_Tamanho(self)
	local C = WCARTAO
	local t = WCARTAO_TAM[C.painel or ""] or {300, 300}
	local ch = t[1] .. "x" .. t[2]
	local ok, f = pcall(uiGetglobal, "laySelectChar.frmGameWatting")
	if not ok or f == nil then return end
	if C.tam ~= ch then
		if C.centro == nil then
			local x, y, w, h = uiGetWidgetRect(f)
			if x == nil or w == nil then return end
			C.centro = {x + 150, y + 150}
		end
		pcall(function() f:SetSize(t[1], t[2]) end)
		pcall(function() self:SetSize(t[1], t[2]) end)
		C.tam, C.ajuste = ch, 0
	elseif C.centro and (C.ajuste or 0) < 3 then
		C.ajuste = (C.ajuste or 0) + 1
		local x, y = uiGetWidgetRect(f)
		if x then
			local qx = math.max(0, math.floor(C.centro[1] - t[1] / 2))
			local qy = math.max(0, math.floor(C.centro[2] - t[2] / 2))
			if math.abs(qx - x) > 1 or math.abs(qy - y) > 1 then pcall(function() f:MoveTo_Offset(qx - x, qy - y) end) end
		end
	end
end

function WCARTAO_Dica(self)
	local _, _, i = string.find((self.getName and self:getName()) or "", "btWK(%d+)$")
	i = tonumber(i or "") or -1
	local D = WCARTAO.dados
	local it = D and D.itens[i]
	if it and it.dica ~= "" then
		if string.find(it.dica, "<UiRichText", 1, true) then self:SetHintRichText(it.dica) else self:SetHintText(it.dica) end
	else self:SetHintText((WCARTAO_PECA[i] or "") .. ": " .. (it and it.nome or "empty")) end
end

function WCARTAO_Boneco(pn, D)
	local mv, fundo = WCARTAO_Filho(pn, "mvWK"), WCARTAO_Filho(pn, "lbWKr")
	local quer = WCARTAO.b3d and D ~= nil and table.getn(D.m3d) > 0 and mv ~= nil
	WCARTAO_Mostra(fundo, not quer)
	WCARTAO_Mostra(mv, quer)
	if not quer then WCARTAO.bonecoDe = nil; return end
	local de = D.nome .. "|" .. tostring(D.hora)
	if WCARTAO.bonecoDe == de then return end
	WCARTAO.bonecoDe = de
	pcall(function()
		mv:SetCameraEye(0, -80, 50, true); mv:SetCameraLookAt(0, 0, 25); mv:SetCameraUp(0, 0, 1)
	end)
	for _, c in ipairs(D.m3d) do pcall(function() mv[c[1]](mv, unpack(c[2])) end) end
end

function WCARTAO_3D(cb)
	local ok, v = pcall(function() return cb:getChecked() end)
	WCARTAO.b3d = ok and v == true        -- so nesta sessao do client: nunca volta ligado sozinho
	WCARTAO.desenhado = nil
end

-- v2.263 (pedido do usuario): o nome da conta vem escondido; o botao mostra/esconde e a escolha fica em
-- ui/wbot_cardcfg.txt (vale para todos os clients da pasta)
function WCARTAO_ContaVisivel()
	local C = WCARTAO
	if C.verConta == nil then
		C.verConta = false
		local ok, f = pcall(io.open, (WLOGIN_DIR or "ui/") .. "wbot_cardcfg.txt", "r")
		if ok and f then
			for l in f:lines() do if string.find(l, "^conta=1") then C.verConta = true end end
			f:close()
		end
	end
	return C.verConta
end

function WCARTAO_ContaClique()
	local C = WCARTAO
	C.verConta = not WCARTAO_ContaVisivel()
	local ok, f = pcall(io.open, (WLOGIN_DIR or "ui/") .. "wbot_cardcfg.txt", "w")
	if ok and f then
		f:write("conta=" .. (C.verConta and "1" or "0") .. "\n")
		f:close()
	end
	local pn = C.self and WCARTAO_Filho(C.self, "wbWLCard")
	if pn then WCARTAO_Desenhar(pn) end
end

function WCARTAO_Desenhar(pn)
	local C = WCARTAO
	local n = C.nomes[C.idx]
	local quem, como, certo = WCARTAO_Quem()
	if not C.mao and quem then
		for i, x in ipairs(C.nomes) do
			if string.lower(x.nome) == string.lower(quem) and C.idx ~= i then C.idx = i; C.desenhado = nil end
		end
		n = C.nomes[C.idx]
	end
	local titulo
	if n == nil then titulo = C.conta and "No character known here yet" or "Which character? Open WBOT.bat"
	elseif quem and string.lower(n.nome) == string.lower(quem) then titulo = como .. ": " .. n.nome
	else titulo = "Another character: " .. n.nome end
	WCARTAO_Txt(pn, "lbWKt", titulo)
	local varios = table.getn(C.nomes) > 1
	WCARTAO_Mostra(WCARTAO_Filho(pn, "btWKa"), varios)
	WCARTAO_Mostra(WCARTAO_Filho(pn, "btWKp"), varios)
	local conta = (C.conta and C.conta ~= "") and C.conta or "?"
	if not WCARTAO_ContaVisivel() then conta = "hidden" end
	WCARTAO_Txt(pn, "btWKc", WCARTAO_ContaVisivel() and "Hide" or "Show")
	WCARTAO_Txt(pn, "lbWKc", "Account: " .. conta .. "   World: " .. ((C.mundo and C.mundo ~= "") and C.mundo or "?"))
	if n and C.desenhado == n.nome and C.t < (C.reler or 0) then return end
	C.desenhado, C.reler = n and n.nome or nil, C.t + 20
	local D = n and WCARTAO_Ler(n.arq)
	C.dados = D
	for i = 0, 12 do
		local b = WCARTAO_Filho(pn, "btWK" .. i)
		if b then
			local it = D and D.itens[i]
			local img
			if it then
				local ok, im = pcall(SAPI.GetImage, it.icone)
				if ok then img = im end
			end
			pcall(function() b:SetNormalImage(img or 0) end)
		end
	end
	local r = WCARTAO_Filho(pn, "lbWKr")
	local ic = D and WCARTAO_CLASSE[D.chave or ""]
	if r then
		local im = 0                          -- sem dados: sem retrato (a espada parecia ser do personagem)
		if ic then
			local ok, v = pcall(SAPI.GetImage, ic)
			if ok and v then im = v end
		end
		pcall(function() r:SetBackgroundImage(im) end)
	end
	WCARTAO_Txt(pn, "lbWKn", D and (D.nome .. (D.nivel and ("  Lv " .. D.nivel) or "")) or (n and n.nome or ""))
	WCARTAO_Txt(pn, "lbWKk", D and (D.classe or "") or "")
	if D == nil then
		WCARTAO_Txt(pn, "lbWKv1", n and "Nothing saved yet." or "")
		WCARTAO_Txt(pn, "lbWKv2", n and "Fills by itself after" or "")
		WCARTAO_Txt(pn, "lbWKv3", n and "this character enters." or "")
	else
		WCARTAO_Txt(pn, "lbWKv1", D.lugar and D.lugar.nome or "?")
		WCARTAO_Txt(pn, "lbWKv2", D.lugar and (tostring(D.lugar.x) .. ", " .. tostring(D.lugar.y)) or "")
		WCARTAO_Txt(pn, "lbWKv3", WCARTAO_Ha(D.hora))
	end
	WCARTAO_Txt(pn, "lbWKg0", "LAST TEAM" .. ((D and D.timeHora) and ("  (" .. WCARTAO_Ha(D.timeHora) .. ")") or ""))
	for i = 1, 4 do
		local m = D and D.time[i]
		WCARTAO_Txt(pn, "lbWKg" .. i, m and ((m.lider and "* " or "") .. m.nome) or ((i == 1 and D) and "no team seen" or ""))
		WCARTAO_Txt(pn, "lbWKh" .. i, m and ("Lv " .. m.nivel .. "  " .. m.classe) or "")
	end
	WCARTAO_Boneco(pn, D)
end

-- chamada uma vez por segundo pelo wbWLogin (a caixa da fila esta na tela)
function WCARTAO_Tick(self)
	local C = WCARTAO
	C.t = C.t + 1
	C.self = self
	WCARTAO_Txt(self, "lbWLv", "WBOT v" .. tostring(WCONTA_VERSAO or "?"))      -- v2.262
	if WCARTAO_RESP then
		local p = WCARTAO_RESP
		WCARTAO_RESP = nil
		local ch = table.concat(p, "\t", 3)
		if ch ~= C.chave then
			local outra = C.conta ~= p[3] or C.mundo ~= p[4]
			C.chave, C.conta, C.mundo, C.nomes, C.desenhado = ch, p[3], p[4], {}, nil
			if outra then C.mao, C.idx = nil, 1 end
			for i = 5, table.getn(p) do
				local _, _, nome, arq = string.find(p[i], "^(.-)>(.*)$")
				if nome and nome ~= "" then table.insert(C.nomes, {nome = nome, arq = arq}) end
			end
			if C.idx > table.getn(C.nomes) then C.idx = 1 end
		end
		C.prox = C.t + 15
	end
	if C.t >= C.prox and WCONTA_Pedir and WCONTA and WCONTA.lqSeq then
		C.prox = C.t + 5
		pcall(WCONTA_Pedir, "quem")
	end
	WCARTAO_Mostra(WCARTAO_Filho(self, "wbWLCard"), C.painel == "cartao")
	WCARTAO_Mostra(WCARTAO_Filho(self, "wbWLJogo"), C.painel == "jogo")
	WCARTAO_Tamanho(self)
	if C.painel == "cartao" then
		local pn = WCARTAO_Filho(self, "wbWLCard")
		if pn then WCARTAO_Desenhar(pn) end
	end
end

-- a tela da fila foi carregada de novo (outro widget): recomeca as medidas
function WCARTAO_Novo()
	local C = WCARTAO
	C.tam, C.centro, C.ajuste, C.desenhado, C.mao, C.prox = "300x300", nil, 0, nil, nil, 0
	C.nomes, C.chave, C.conta, C.mundo, C.idx = {}, nil, nil, nil, 1
end
