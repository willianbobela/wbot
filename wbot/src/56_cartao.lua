-- WBOT modulo 56_cartao: v2.258 cartao do personagem (o que ele veste, onde foi visto e com qual time) para a tela da fila.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)
-- v2.262: o build copia este arquivo tambem como ui/frm_wbot_grava.lua: com o WBOT fechado o frm_wbot_sys.lua (WSYS_Cartao)
-- o carrega num ambiente proprio, com substitutos das funcoes WBOT_* usadas aqui. Funcao WBOT_* nova usada neste
-- arquivo = acrescentar la.
-- Pedido do usuario: na fila ("Queue to Login") nao da para saber o que vai logar. O bot grava no jogo, para cada
-- personagem, ui/wbot_card_<mundo>_<nome>.txt; a tela da fila (fila/frm_wbot_cartao.lua) le e desenha. So texto.
-- Linhas (campos separados por TAB; "\n", "\t" e "\\" escritos assim dentro do texto):
--   v 1 | nome X | mundo W | nivel N | classe chave nome | hora os.time | lugar cena x y nome
--   item posicao classe nome icone dica          posicao 0-12 = a da janela I (WBOT_CARTAO_PARTES)
--   avisos livres total vida mana gearOk gearTotal dia   (v3.4; -1 = nao sei)
--   m3d metodo valor...                          chamadas que montam o boneco 3D (valor: n<numero> ou s<texto>)
--   time os.time | membro nome nivel classe lider(1/0) | fim

WBOT_CARTAO_CADA = 5          -- s entre conferencias
WBOT_CARTAO_REGRAVA = 60      -- s: regrava mesmo sem mudar item/time (lugar e hora)
WBOT_CARTAO_ESPERA = 30       -- s depois de carregar aceitando "nenhum item" como verdade
WBOT_CARTAO_DICA = 6000       -- letras da dica de cada item
WBOT_CARTAO_PARTES = {[0] = "CLOTHING", "SASH", "CUFF", "GLOVE", "KNEEPAD", "MAINTRUMP", "SUBTRUMP1", "SUBTRUMP2", "SHOES",
	"AMULET1", "AMULET2", "RING1", "RING2"}
WBOT_CARTAO_MODELO = {"MAINTRUMP", "SUBTRUMP1", "SUBTRUMP2", "CLOTHING", "GLOVE", "SHOES", "CUFF", "KNEEPAD", "SASH", "RING1",
	"RING2", "AMULET1", "AMULET2", "PANTS", "CLOAK", "HELM", "SHOULDER"}

function WBOT_CartaoTexto(s)
	s = string.gsub(tostring(s or ""), "\\", "\\\\")
	s = string.gsub(s, "\t", "\\t")
	s = string.gsub(s, "\r", "")
	s = string.gsub(s, "\n", "\\n")
	return s
end

function WBOT_CartaoArq()
	local nome = WBOT_CfgNome()
	if nome == nil then return nil end
	local w = string.gsub(WBOT_BestMundoNome(), "[^%w]", "_")
	local n = string.gsub(nome, "[^%w]", "_")
	return "wbot_card_" .. w .. "_" .. n .. ".txt", nome
end

-- v2.262: a dica vem como objeto de texto rico do jogo (EvUiRichText, um so, trocado a cada chamada), nao como texto: uma
-- caixa escondida mostra o objeto e devolve o texto (sem as cores)
function WBOT_CartaoDica(h)
	if h == nil or h == 0 then return "" end
	local t = ""
	if type(h) == "string" then t = h
	else
		local eb = WBOT_Filho("ebCardDica") or WBOT_Filho("ebChatLer")
		if eb == nil then return "" end
		pcall(function() eb:SetText("") end)
		pcall(function() eb:SetRichText(h, false) end)
		local ok, v = pcall(function() return eb:getText() end)
		if ok and type(v) == "string" then t = v end
		pcall(function() eb:SetText("") end)
	end
	if WBOT.cartaoDicaLog == nil then
		WBOT.cartaoDicaLog = true
		if WBOT_Log then pcall(WBOT_Log, "LOAD card: item text as " .. type(h) .. ", " .. string.len(t) .. " letters") end
	end
	if string.len(t) > WBOT_CARTAO_DICA then return "" end
	return t
end

function WBOT_CartaoItens()
	local r = {}
	for i = 0, 12 do
		local parte = _G["EV_EQUIP_PART_" .. WBOT_CARTAO_PARTES[i]]
		if parte ~= nil and uiItemGetCurEquipItemByPart then
			local ok, id, cls = pcall(uiItemGetCurEquipItemByPart, parte)
			if ok and id and id ~= 0 and cls and cls ~= 0 then
				local ok2, info = pcall(uiItemGetItemClassInfoByTableIndex, cls)
				if not ok2 or type(info) ~= "table" then info = {} end
				local dica = ""
				if uiItemGetEquipedItemHintByPart then
					local ok3, h = pcall(uiItemGetEquipedItemHintByPart, parte)
					if ok3 then dica = WBOT_CartaoDica(h) end
				end
				table.insert(r, table.concat({"item", i, tostring(cls), WBOT_CartaoTexto(info.Name), WBOT_CartaoTexto(info.Icon),
					WBOT_CartaoTexto(dica)}, "\t"))
			end
		end
	end
	return r
end

-- as mesmas chamadas que a janela I do jogo faz no boneco (frm_item_ex.lua, modelSelf_Refresh), guardadas em texto
function WBOT_CartaoModelo()
	local r = {}
	local function chama(metodo, a, b, c, d)
		local l = "m3d\t" .. metodo
		for _, v in ipairs({a, b, c, d}) do
			if type(v) == "number" then l = l .. "\tn" .. tostring(v)
			elseif type(v) == "string" then l = l .. "\ts" .. WBOT_CartaoTexto(v)
			else return end
		end
		table.insert(r, l)
	end
	if uiItemGetCurModel == nil or uiItemGetCurAppearance == nil or uiItemGetEquipParamByPart == nil then return r end
	local modelo = uiItemGetCurModel()
	if modelo == nil then return r end
	chama("SetModel", modelo)
	local cabeca, cabelo = uiItemGetCurAppearance()
	if cabeca then chama("LoadSkin", "head", cabeca) end
	if cabelo then chama("LoadSkin", "hair", cabelo) end
	for _, nome in ipairs(WBOT_CARTAO_MODELO) do
		local parte = _G["EV_EQUIP_PART_" .. nome]
		if parte ~= nil then
			local m = uiItemGetCurEquipModelByPart(parte)
			local modo, param = uiItemGetEquipParamByPart(parte)
			if type(m) == "table" and m[1] ~= nil and modo ~= nil then
				local pre = "SELF_SUB_MODEL" .. tostring(parte)
				if modo == EV_EQUIP_MODE_LOAD_SKIN then
					chama("LoadSkin", pre, m[1])
				elseif modo == EV_EQUIP_MODE_LINK and type(param) == "table" and param.Slot then
					for i, s in ipairs(param.Slot) do
						if m[i] ~= nil then chama("LinkModel", m[i], pre .. i, s) end
					end
				elseif modo == EV_EQUIP_MODE_LINK_WITH_PATH and type(param) == "table" and param.Path and param.Slot then
					chama("LinkModel", param.Path.Name, "SELF_SUB_PATH", param.Path.Slot)
					for i, s in ipairs(param.Slot) do chama("LinkSubModel", m[1], pre .. i, s, "SELF_SUB_PATH") end
				end
			end
		end
	end
	return r
end

-- ultimo time gravado (o arquivo de antes), para nao sumir quando o time se desfaz
function WBOT_CartaoTimeAntigo(arq)
	local r = {}
	local ok, f = pcall(io.open, WBOT_CFG_DIR .. arq, "r")
	if not ok or not f then return r end
	for l in f:lines() do
		l = string.gsub(l, "\r$", "")
		if string.find(l, "^time\t") or string.find(l, "^membro\t") then table.insert(r, l) end
	end
	f:close()
	return r
end

function WBOT_CartaoLugar()
	local nome = WBOT_BestCaveAqui()
	if nome == nil and uiWorldMap_GetCurrentZoneInfo then
		local ok, z = pcall(uiWorldMap_GetCurrentZoneInfo)
		if ok and type(z) == "table" and type(z.Name) == "string" and z.Name ~= "" then nome = z.Name end
	end
	if nome == nil then nome = WBOT_BestAreaAqui() end
	return nome
end

function WBOT_CartaoTick(agora)
	local C = WBOT.cartao
	if C == nil then C = {ini = agora, prox = 0}; WBOT.cartao = C end
	if agora < C.prox then return end
	C.prox = agora + WBOT_CARTAO_CADA
	if io == nil or io.open == nil then return end
	-- encantando ou com a arma fora: o cartao nao mostra o personagem sem arma
	if WBOT_EncantandoEu() or (WBOT.arma and WBOT.arma.faltaDesde) then return end
	local arq, eu = WBOT_CartaoArq()
	if arq == nil then return end
	local c, x, y = WBOT_Posicao()
	if c == nil then return end
	if C.arq ~= arq then
		C.arq, C.time, C.feito, C.ini = arq, WBOT_CartaoTimeAntigo(arq), nil, agora
	end
	local itens = WBOT_CartaoItens()
	if table.getn(itens) == 0 and agora - C.ini < WBOT_CARTAO_ESPERA then return end
	local T = WBOT.time
	local gente = ""
	if T and T.temTime and table.getn(T.membros or {}) > 0 then
		C.time = {"time\t" .. os.time()}
		for _, m in ipairs(T.membros) do
			local l = table.concat({"membro", WBOT_CartaoTexto(m.nome), tostring(m.nivel or ""), WBOT_CartaoTexto(m.classe), m.lider and "1" or "0"}, "\t")
			table.insert(C.time, l)
			gente = gente .. l
		end
	end
	local e = T and T.eu or {}
	local fixo = table.concat(itens, "\n") .. "\n" .. gente .. "\n" .. tostring(e.nivel)
	if fixo == C.feito and agora < (C.regrava or 0) then return end
	local ok3, modelo = pcall(WBOT_CartaoModelo)
	if not ok3 then modelo = {} end
	local okA, avisos = pcall(WBOT_PainelAvisos, agora)       -- v3.4: bolsa, pocoes, equipamento e quests do dia (painel de entrada)
	local L = {"v\t1", "nome\t" .. WBOT_CartaoTexto(eu), "mundo\t" .. WBOT_CartaoTexto(WBOT_BestMundoNome()),
		"nivel\t" .. tostring(e.nivel or ""), "classe\t" .. tostring(e.chave or "") .. "\t" .. WBOT_CartaoTexto(e.classe),
		"hora\t" .. os.time(), "avisos\t" .. (okA and avisos or ""),
		string.format("lugar\t%s\t%d\t%d\t%s", tostring(c), math.floor(x + 0.5), math.floor(y + 0.5), WBOT_CartaoTexto(WBOT_CartaoLugar()))}
	for _, g in ipairs({itens, modelo, C.time or {}}) do
		for _, l in ipairs(g) do table.insert(L, l) end
	end
	table.insert(L, "fim")
	local tmp = WBOT_CFG_DIR .. string.gsub(arq, "%.txt$", ".tmp")
	local ok, f = pcall(io.open, tmp, "w")
	if not ok or not f then return end
	f:write(table.concat(L, "\n") .. "\n")
	f:close()
	pcall(os.remove, WBOT_CFG_DIR .. arq)
	pcall(os.rename, tmp, WBOT_CFG_DIR .. arq)
	C.feito, C.regrava = fixo, agora + WBOT_CARTAO_REGRAVA
end
