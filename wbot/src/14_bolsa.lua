-- WBOT modulo 14_bolsa: bolsa cheia -> vende, guarda no armazem, manda por correio (v2.110).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)
--
-- Pedido do usuario (04/12; o Char30 nao entregou a quest 86 por estar com a bolsa cheia): com a bolsa cheia o bot
--  1. vende ao NPC (qualquer NPC com "Sell Item") os itens marcados na tabela "Auto sell" (aba Loot);
--  2. guarda no armazem (Warehouse Man) os itens da grade "Warehouse items": empilhavel com um igual ja guardado vai
--     para cima dele (o mesmo que soltar o item da bolsa no espaco do armazem); senao num espaco vazio;
--  3. com o armazem cheio, manda esses itens por correio (Post Officer) ao personagem do campo "Mail to".
-- v2.118 (pedido do usuario): as 3 sao independentes, cada uma com a sua caixa "Use when bag is full" e o seu botao
-- (Go sell / Go warehouse / Go mail); o correio manda so os itens da grade da aba Mail (um por carta) e o armazem
-- cheio nao vai mais para o correio (o item fica na bolsa).
-- Depois volta ao que fazia. Ordem decidida pelo usuario: vender, armazem, correio.
-- Links do dialogo (strings do game_server): "npc_shop:sale?owner_table_id=..&owner_object_id=..", "bank:show",
-- "mail:NA?NA=0"; clicados pelo tratador do clique no dialogo (layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink),
-- como o jogador. As acoes nas janelas sao as mesmas funcoes que os botoes do jogo chamam:
--  venda    uiBusinessAddSaleItem(oid) (clique no item) + uiBusinessSale(npc) (botao Sell)   frm_business_ex.lua
--  armazem  uiBank_ItemPutInDefaultBank(oid, linha, coluna, npc) (soltar no espaco)          frm_warehouse_ex.lua:211
--  correio  campos + anexo (o mesmo Set do OnDragIn do btnItem) + o "Yes" do Send            frm_mail_ex.lua
-- Dados (ferramentas/evtool/wbot_bolsa_dados.py -> dados/WBOT_BOLSA.lua): WBOT_VENDE_* (m_bCanShop e nao item de
-- quest = CItemInstance::CanSale do game_server), WBOT_SEMBANCO_* (m_bCanBank 0), WBOT_NPC_FUNC_* (NPCs shop/bank/mail).

WBOT_BOLSA_INTERVALO = 3      -- s entre conferencias da bolsa
WBOT_BOLSA_PRAZO = 120        -- s por etapa (vender / armazem / correio)
WBOT_BOLSA_ESPERA = 600       -- s sem tentar de novo depois de uma falha (ou sem nada a fazer)
WBOT_BOLSA_ESPERA_POUCO = 900   -- v3.17: a ida liberou menos de WBOT_BOLSA_POUCO espacos: nao volta logo
WBOT_BOLSA_POUCO = 4
WBOT_BOLSA_ESPERA_OK = 120   -- v2.135: venda/armazem/correio deu certo e a bolsa continua cheia
WBOT_BOLSA_COD = {vender = 1, banco = 2, correio = 3}   -- v2.135: fase anunciada a quem segue
WBOT_BOLSA_DE_COD = {"vender", "banco", "correio"}
WBOT_BOLSA_PERTO = 5          -- distancia ao NPC para abrir o dialogo
WBOT_BOLSA_PASSO = 0.4        -- s entre uma acao e outra numa janela
WBOT_BOLSA_LINK = 1.5         -- s entre cliques no link do dialogo
WBOT_BOLSA_CORREIO_RESPOSTA = 10   -- s esperando o resultado do envio
WBOT_BOLSA_POSTAGEM = 1000    -- cobres (frm_mail_ex.lua: com anexo precisa de 1000)
WBOT_BANCO_N = 30             -- espacos da grade "Warehouse items"
WBOT_BOLSA_SEM_NADA = 60      -- s ate conferir de novo quando nada estava marcado (v2.115; mexer na aba confere na hora)

-- linhas da tabela "Auto sell": {m_Type, constante do client, nome}; 0 = Others (todo o resto vendavel)
WBOT_VENDE_PARTES = {
	{3, "EV_ITEM_TYPE_CLOTHING", "Armor"}, {8, "EV_ITEM_TYPE_SASH", "Belt"}, {4, "EV_ITEM_TYPE_GLOVE", "Armguard"},
	{7, "EV_ITEM_TYPE_KNEEPAD", "Kneepad"}, {5, "EV_ITEM_TYPE_SHOES", "Boots"}, {6, "EV_ITEM_TYPE_CUFF", "Cuff"},
	{9, "EV_ITEM_TYPE_RING", "Ring"}, {10, "EV_ITEM_TYPE_AMULET", "Amulet"}, {1, "EV_ITEM_TYPE_MAINTRUMP", "Weapon"},
	{0, nil, "Others"},
}
-- nunca vendido: talisma assistente. v3.10: arma tem a linha dela, e so a que nunca foi encantada (WBOT_ArmaNova)
WBOT_VENDE_NUNCA = {{2, "EV_ITEM_TYPE_SUBTRUMP"}}

-- ===== dados =====
function WBOT_BolsaDado(o, n)
	if WBOT_FORM_OBJ == nil then return n or o end   -- Nimbus (como o Bestiary)
	return o or n
end

function WBOT_ItemVendavel(cid)
	local t = WBOT_BolsaDado(WBOT_VENDE_O, WBOT_VENDE_N)
	if t == nil then return true end
	return t[cid] ~= nil
end

function WBOT_ItemBancavel(cid)
	local t = WBOT_BolsaDado(WBOT_SEMBANCO_O, WBOT_SEMBANCO_N)
	if t == nil then return true end
	return t[cid] == nil
end

-- ===== configuracao (aba Loot: "Auto sell" e "Warehouse") =====
WBOT_BANCO = {}   -- [espaco] = tipo do item

function WBOT_BolsaLigada()
	return WBOT_GetCfg("WBotBolsaOn") ~= "0"     -- ligada se nunca mexida (sem nada marcado nao faz nada)
end

function WBOT_BolsaLigadaClique(self)
	WBOT_SetCfg("WBotBolsaOn", (self:getChecked() == true) and "1" or "0")
	WBOT_BolsaMudou()
end

-- v2.118: Auto sell, Warehouse e Mail independentes, cada um com a sua caixa "Use when bag is full"
-- (WBotBolsaOn = vender, WBotBancoOn, WBotMailOn; os dois novos, se nunca mexidos, seguem a WBotBolsaOn antiga)
function WBOT_BancoLigado()
	local v = WBOT_GetCfg("WBotBancoOn")
	if v == nil or v == "" then return WBOT_BolsaLigada() end
	return v ~= "0"
end

function WBOT_CorreioLigado()
	local v = WBOT_GetCfg("WBotMailOn")
	if v == nil or v == "" then return WBOT_BolsaLigada() end
	return v ~= "0"
end

function WBOT_BancoOnClique(self)
	WBOT_SetCfg("WBotBancoOn", (self:getChecked() == true) and "1" or "0")
	WBOT_BolsaMudou()
end

function WBOT_CorreioOnClique(self)
	WBOT_SetCfg("WBotMailOn", (self:getChecked() == true) and "1" or "0")
	WBOT_BolsaMudou()
end

-- v2.115: mexeu na configuracao (Auto sell, Never sell, Warehouse) = confere a bolsa de novo na hora
function WBOT_BolsaMudou()
	WBOT.bolsaSemAte = nil
	WBOT.bolsaProx = 0
	if WBOT.bolsa == nil and WBOT.bolsaTxt and string.find(WBOT.bolsaTxt, "nothing marked", 1, true) then
		WBOT.bolsaTxt = ""
		pcall(WBOT_BolsaDesenharSt)
	end
end

-- "WBotVendeK" = "3:0,3:2,0:0,..." (o que se vende)
function WBOT_VendeMarcados()
	local t = {}
	for k in WBOT_Itera(tostring(WBOT_GetCfg("WBotVendeK") or ""), "([%d:]+)") do t[k] = true end
	return t
end

function WBOT_VendeClique(self)
	local l = {}
	for _, p in ipairs(WBOT_VENDE_PARTES) do
		for _, c in ipairs(WBOT_EQ_CORES) do
			local cb = WBOT_Filho("cbV" .. p[1] .. "_" .. c[1])
			if cb and cb:getChecked() == true then table.insert(l, p[1] .. ":" .. c[1]) end
		end
	end
	WBOT_SetCfg("WBotVendeK", table.concat(l, ","))
	WBOT_BolsaMudou()
end

function WBOT_Banco_Desenha(i)
	local bt = WBOT_Filho("btK" .. i)
	if bt == nil then return end
	local icon = 0
	local c = WBOT_BANCO[i]
	if c then
		local info = uiItemGetItemClassInfoByTableIndex(c)
		if info and info.Icon then icon = SAPI.GetImage(info.Icon) end
	end
	bt:SetNormalImage(icon)
end

function WBOT_Banco_Salvar()
	local partes = {}
	for i = 1, WBOT_BANCO_N do
		if WBOT_BANCO[i] then table.insert(partes, i .. ":" .. WBOT_BANCO[i]) end
	end
	WBOT_SetCfg("WBotBanco", table.concat(partes, ","))
end

-- grade lida do cfg (tambem sem abrir a aba: o tick confere a bolsa com a janela fechada)
function WBOT_BancoLer()
	WBOT_BANCO = {}
	for i, c in WBOT_Itera(WBOT_GetCfg("WBotBanco") or "", "(%d+):(%d+)") do
		i, c = tonumber(i), tonumber(c)
		if i and c and i >= 1 and i <= WBOT_BANCO_N then WBOT_BANCO[i] = c end
	end
	WBOT.bancoDe = WBOT_CfgNome and WBOT_CfgNome() or true
end

function WBOT_BolsaCarregar()
	WBOT_BancoLer()
	for i = 1, WBOT_BANCO_N do WBOT_Banco_Desenha(i) end
	WBOT_NaoVendeLer()
	for i = 1, WBOT_NVENDA_N do WBOT_NaoVende_Desenha(i) end
	WBOT_MailGradeLer()
	for i = 1, WBOT_CGRADE_N do WBOT_MailGrade_Desenha(i) end
	local cbb = WBOT_Filho("cbBancoOn")
	if cbb then cbb:SetChecked(WBOT_BancoLigado()) end
	local cbm = WBOT_Filho("cbCorreioOn")
	if cbm then cbm:SetChecked(WBOT_CorreioLigado()) end
	local m = WBOT_VendeMarcados()
	for _, p in ipairs(WBOT_VENDE_PARTES) do
		for _, c in ipairs(WBOT_EQ_CORES) do
			local cb = WBOT_Filho("cbV" .. p[1] .. "_" .. c[1])
			if cb then cb:SetChecked(m[p[1] .. ":" .. c[1]] == true) end
		end
	end
	local cb = WBOT_Filho("cbBolsa")
	if cb then cb:SetChecked(WBOT_BolsaLigada()) end
	local cs = WBOT_Filho("cbCorreioSalva")
	local salvo = WBOT_GetCfg("WBotCorreio")
	if cs then cs:SetChecked(salvo ~= nil and salvo ~= "") end
	local eb = WBOT_Filho("ebCorreio")
	if eb and (type(eb:getText()) ~= "string" or eb:getText() == "") then eb:SetText(salvo or "") end
	WBOT_BolsaDesenharSt()
	WBOT_Mail_Desenha()
	WBOT_MailSt(WBOT.mailSt)
	local et = WBOT_Filho("ebMailTit")
	if et and WBOT_MailTexto("ebMailTit") == "" then et:SetText(uiGetMyInfo("Role") or "") end
end

function WBOT_Banco_Espaco(self)
	local _, _, n = string.find(self:getName() or "", "btK(%d+)$")
	return tonumber(n)
end

function WBOT_Banco_DragIn(self, drag)
	local src = uiGetglobal(drag)
	if src == nil or src:Get(EV_UI_SHORTCUT_OWNER_KEY) ~= EV_UI_SHORTCUT_OWNER_ITEM then return end
	local c = src:Get(EV_UI_SHORTCUT_CLASSID_KEY)
	local i = WBOT_Banco_Espaco(self)
	if c == nil or c == 0 or i == nil then return end
	if uiClearDrag then uiClearDrag() end
	if not WBOT_ItemBancavel(c) then     -- item.csv: m_bCanBank 0
		local info = uiItemGetItemClassInfoByTableIndex(c)
		uiClientMsg("WBOT: " .. tostring(info and info.Name or c) .. " cannot go to the warehouse.", false)
		return
	end
	for k, v in pairs(WBOT_BANCO) do         -- o mesmo tipo nao fica em dois espacos
		if v == c then WBOT_BANCO[k] = nil; WBOT_Banco_Desenha(k) end
	end
	WBOT_BANCO[i] = c
	WBOT_Banco_Desenha(i)
	WBOT_Banco_Salvar()
	WBOT_BolsaMudou()
end

function WBOT_Banco_Limpar(self)
	local i = WBOT_Banco_Espaco(self)
	if i == nil or WBOT_BANCO[i] == nil then return end
	WBOT_BANCO[i] = nil
	WBOT_Banco_Desenha(i)
	WBOT_Banco_Salvar()
	WBOT_BolsaMudou()
end

function WBOT_BancoTem(c)
	if WBOT.bancoDe == nil or (WBOT_CfgNome and WBOT.bancoDe ~= WBOT_CfgNome()) then WBOT_BancoLer() end
	for _, v in pairs(WBOT_BANCO) do
		if v == c then return true end
	end
	return false
end

-- ===== grade "Never sell" (v2.115, aba Loot > Auto sell): itens que o bot nunca vende =====
WBOT_NVENDA_N = 30
WBOT_NVENDA = {}   -- [espaco] = tipo do item

function WBOT_NaoVende_Desenha(i)
	local bt = WBOT_Filho("btNV" .. i)
	if bt == nil then return end
	local icon = 0
	local c = WBOT_NVENDA[i]
	if c then
		local info = uiItemGetItemClassInfoByTableIndex(c)
		if info and info.Icon then icon = SAPI.GetImage(info.Icon) end
	end
	bt:SetNormalImage(icon)
end

function WBOT_NaoVende_Salvar()
	local partes = {}
	for i = 1, WBOT_NVENDA_N do
		if WBOT_NVENDA[i] then table.insert(partes, i .. ":" .. WBOT_NVENDA[i]) end
	end
	WBOT_SetCfg("WBotNaoVende", table.concat(partes, ","))
end

function WBOT_NaoVendeLer()
	WBOT_NVENDA = {}
	for i, c in WBOT_Itera(WBOT_GetCfg("WBotNaoVende") or "", "(%d+):(%d+)") do
		i, c = tonumber(i), tonumber(c)
		if i and c and i >= 1 and i <= WBOT_NVENDA_N then WBOT_NVENDA[i] = c end
	end
	WBOT.nvendaDe = WBOT_CfgNome and WBOT_CfgNome() or true
end

function WBOT_NaoVende_Espaco(self)
	local _, _, n = string.find(self:getName() or "", "btNV(%d+)$")
	return tonumber(n)
end

function WBOT_NaoVende_DragIn(self, drag)
	local src = uiGetglobal(drag)
	if src == nil or src:Get(EV_UI_SHORTCUT_OWNER_KEY) ~= EV_UI_SHORTCUT_OWNER_ITEM then return end
	local c = src:Get(EV_UI_SHORTCUT_CLASSID_KEY)
	local i = WBOT_NaoVende_Espaco(self)
	if c == nil or c == 0 or i == nil then return end
	if uiClearDrag then uiClearDrag() end
	for k, v in pairs(WBOT_NVENDA) do         -- o mesmo tipo nao fica em dois espacos
		if v == c then WBOT_NVENDA[k] = nil; WBOT_NaoVende_Desenha(k) end
	end
	WBOT_NVENDA[i] = c
	WBOT_NaoVende_Desenha(i)
	WBOT_NaoVende_Salvar()
	WBOT_BolsaMudou()
end

function WBOT_NaoVende_Limpar(self)
	local i = WBOT_NaoVende_Espaco(self)
	if i == nil or WBOT_NVENDA[i] == nil then return end
	WBOT_NVENDA[i] = nil
	WBOT_NaoVende_Desenha(i)
	WBOT_NaoVende_Salvar()
	WBOT_BolsaMudou()
end

function WBOT_NaoVendeTem(c)
	if WBOT.nvendaDe == nil or (WBOT_CfgNome and WBOT.nvendaDe ~= WBOT_CfgNome()) then WBOT_NaoVendeLer() end
	for _, v in pairs(WBOT_NVENDA) do
		if v == c then return true end
	end
	return false
end

-- ===== grade "Mail items" (v2.118, aba Loot > Mail): bolsa cheia = manda esses itens por correio, um por carta =====
WBOT_CGRADE_N = 30
WBOT_CGRADE = {}   -- [espaco] = tipo do item

function WBOT_MailGrade_Desenha(i)
	local bt = WBOT_Filho("btM" .. i)
	if bt == nil then return end
	local icon = 0
	local c = WBOT_CGRADE[i]
	if c then
		local info = uiItemGetItemClassInfoByTableIndex(c)
		if info and info.Icon then icon = SAPI.GetImage(info.Icon) end
	end
	bt:SetNormalImage(icon)
end

function WBOT_MailGrade_Salvar()
	local partes = {}
	for i = 1, WBOT_CGRADE_N do
		if WBOT_CGRADE[i] then table.insert(partes, i .. ":" .. WBOT_CGRADE[i]) end
	end
	WBOT_SetCfg("WBotMailGrade", table.concat(partes, ","))
end

function WBOT_MailGradeLer()
	WBOT_CGRADE = {}
	for i, c in WBOT_Itera(WBOT_GetCfg("WBotMailGrade") or "", "(%d+):(%d+)") do
		i, c = tonumber(i), tonumber(c)
		if i and c and i >= 1 and i <= WBOT_CGRADE_N then WBOT_CGRADE[i] = c end
	end
	WBOT.cgradeDe = WBOT_CfgNome and WBOT_CfgNome() or true
end

function WBOT_MailGrade_Espaco(self)
	local _, _, n = string.find(self:getName() or "", "btM(%d+)$")
	return tonumber(n)
end

function WBOT_MailGrade_DragIn(self, drag)
	local src = uiGetglobal(drag)
	if src == nil or src:Get(EV_UI_SHORTCUT_OWNER_KEY) ~= EV_UI_SHORTCUT_OWNER_ITEM then return end
	local c = src:Get(EV_UI_SHORTCUT_CLASSID_KEY)
	local oid = src:Get(EV_UI_SHORTCUT_OBJECTID_KEY)
	local i = WBOT_MailGrade_Espaco(self)
	if c == nil or c == 0 or i == nil then return end
	if uiClearDrag then uiClearDrag() end
	if oid and oid ~= 0 and uiMailCanSendItem and uiMailCanSendItem(oid) == false then
		local info = uiItemGetItemClassInfoByTableIndex(c)
		uiClientMsg("WBOT: " .. tostring(info and info.Name or c) .. " cannot be mailed.", false)
		return
	end
	for k, v in pairs(WBOT_CGRADE) do
		if v == c then WBOT_CGRADE[k] = nil; WBOT_MailGrade_Desenha(k) end
	end
	WBOT_CGRADE[i] = c
	WBOT_MailGrade_Desenha(i)
	WBOT_MailGrade_Salvar()
	WBOT_BolsaMudou()
end

function WBOT_MailGrade_Limpar(self)
	local i = WBOT_MailGrade_Espaco(self)
	if i == nil or WBOT_CGRADE[i] == nil then return end
	WBOT_CGRADE[i] = nil
	WBOT_MailGrade_Desenha(i)
	WBOT_MailGrade_Salvar()
	WBOT_BolsaMudou()
end

function WBOT_MailGradeTem(c)
	if WBOT.cgradeDe == nil or (WBOT_CfgNome and WBOT.cgradeDe ~= WBOT_CfgNome()) then WBOT_MailGradeLer() end
	for _, v in pairs(WBOT_CGRADE) do
		if v == c then return true end
	end
	return false
end

-- "Mail to": o nome so fica gravado com a caixa "Save name" marcada
function WBOT_CorreioNome()
	if WBOT.bolsa and WBOT.bolsa.gear then return WBOT.bolsa.gear.dest end   -- v2.277
	local eb = WBOT_Filho("ebCorreio")
	local n = eb and eb:getText()
	if type(n) ~= "string" or n == "" then n = WBOT_GetCfg("WBotCorreio") end
	n = string.gsub(tostring(n or ""), "^%s+", "")
	n = string.gsub(n, "%s+$", "")
	return n
end

function WBOT_CorreioSalvaClique(self)
	if self:getChecked() == true then
		WBOT_SetCfg("WBotCorreio", WBOT_CorreioNome())
	else
		WBOT_SetCfg("WBotCorreio", "")
	end
end

function WBOT_BolsaDesenharSt()
	for _, n in ipairs({"lbBolsaSt", "lbBancoSt", "lbCorreioSt"}) do   -- v2.118: o mesmo aviso nas 3 abas
		local lb = WBOT_Filho(n)
		if lb then lb:SetText(WBOT.bolsaTxt or "") end
	end
end

function WBOT_BolsaAviso(agora, txt, chat)
	WBOT.bolsaTxt = txt
	pcall(WBOT_BolsaDesenharSt)
	if WBOT_Log then pcall(WBOT_Log, "BAG " .. txt) end
	if chat then uiClientMsg("WBOT: " .. txt, false) end
end

-- ===== bolsa =====
-- {oid, cid, bag, l, c}, espacos livres (so as bolsas comuns: a de quest e as vencidas ficam fora)
function WBOT_BolsaItens()
	local lst, livres, total = {}, 0, 0
	if uiItemGetItemBagCount == nil or uiItemGetItemBagInfoByIndex == nil or uiItemGetItemInfoByCoord == nil then
		return lst, 1, 0
	end
	local nb = uiItemGetItemBagCount() or 0
	for bag = 0, nb - 1 do
		local li, co, _, tarefa, vencida = uiItemGetItemBagInfoByIndex(bag)
		local fora = (tarefa == true or tarefa == 1) or (vencida == true or vencida == 1)
		if li and co and not fora then
			for l = 0, li - 1 do
				for c = 0, co - 1 do
					total = total + 1
					local oid, cid = uiItemGetItemInfoByCoord(bag, l, c)
					if oid and oid ~= 0 then
						table.insert(lst, {oid = oid, cid = cid, bag = bag, l = l, c = c})
					else
						livres = livres + 1
					end
				end
			end
		end
	end
	return lst, livres, total
end

function WBOT_BolsaCheia()
	local lst, livres, total = WBOT_BolsaItens()
	return total > 0 and livres == 0, lst
end

-- o item e do encantamento (aba Enhance): nunca vende nem guarda
function WBOT_BolsaItemEnc(it)
	return WBOT_EncEhItem(it.oid, it.cid)   -- v2.138: todos os campos do Enhance
end

-- linha da tabela "Auto sell" do tipo do item (0 = Others; nil = nunca)
function WBOT_VendeLinha(tipo)
	for _, p in ipairs(WBOT_VENDE_NUNCA) do
		if tipo == WBOT_Constante(p[2], p[1]) then return nil end
	end
	for _, p in ipairs(WBOT_VENDE_PARTES) do
		if p[2] and tipo == WBOT_Constante(p[2], p[1]) then return p[1] end
	end
	return 0
end

-- v2.252: com a venda em toda volta da cave, "Others" branco marcado venderia as pocoes em uso: item que esta num atalho
-- (qualquer barra), pocao da mesma familia de uma dos atalhos e a racao do pet (com a caixa dela ligada) nunca sao vendidos
function WBOT_EmUso(cid)
	local agora = WBOT_Agora()
	local U = WBOT.emUso
	if U == nil or agora >= U.ate or agora < U.ate - 5 then
		U = {ate = agora + 5, id = {}, fam = {}}
		local l = WBOT_ListaAtalhos()
		for g = 1, 3 do          -- paginas escondidas da barra principal tambem
			local grupo = uiGetglobal("layWorld.frmSystemButtonEx.MainBarShortcutGroup" .. g)
			if grupo then for i = 1, 10 do table.insert(l, {grupo, i}) end end
		end
		for _, v in ipairs(l) do
			local bt = SAPI.GetChild(v[1], "btShortcut" .. v[2])
			local ok, tipo, c = pcall(function() return bt:Get(EV_UI_SHORTCUT_TYPE_KEY), bt:Get(EV_UI_SHORTCUT_CLASSID_KEY) end)
			c = ok and (EV_SHORTCUT_OBJECT_ITEM == nil or tipo == EV_SHORTCUT_OBJECT_ITEM) and tonumber(c or 0) or 0
			if c ~= 0 then
				U.id[c] = true
				local p = WBOT_PotItemInfo(c)
				if p then U.fam[p[1]] = true end
			end
		end
		WBOT.emUso = U
	end
	if U.id[cid] then return true end
	local p = WBOT_PotItemInfo(cid)
	if p and U.fam[p[1]] then return true end
	if WBOT_GetCfg("WBotPet") == "1" then
		local cls = uiItemGetItemClassInfoByTableIndex(cid)
		if cls and cls.Type == WBOT_Constante("EV_ITEM_TYPE_PETFOOD", 70) then return true end
	end
	return false
end

-- v3.10 (usuario: "vender weapons sem enhance; se for encantada por qualquer level que seja, nao pode vender mesmo que seja
-- white"): nivel 1, sem energia na barra, +0 e sem gema. Sem um desses dados = nao vende
function WBOT_ArmaNova(bi)
	if type(bi) ~= "table" then return false end
	local lv, up, nim, mais = tonumber(bi.Level), tonumber(bi.UpdateLevel), tonumber(bi.WeaponNimbus), tonumber(bi.SmithingLevel)
	return lv == 1 and up ~= nil and up <= 1 and nim == 0 and mais == 0
		and (tonumber(bi.GemmyAttribId1) or 0) == 0 and (tonumber(bi.GemmyAttribId2) or 0) == 0
end

-- arma dos campos do Enhance: so ela, e nao toda arma do mesmo tipo. O campo com id antigo (relogou) protege o tipo
function WBOT_ArmaNoEnc(it)
	local A = WBOT.enc and WBOT.enc.alvo
	if A and A.oid == it.oid then return true end
	local function igual(o, c)
		if o and o == it.oid then return true end
		if c == nil or c == 0 or c ~= it.cid then return false end
		if o == nil or WBOT_EncParte(o, nil) then return o == nil end
		for _, b in ipairs((WBOT_BolsaItens())) do if b.oid == o then return false end end
		return true
	end
	for i = 1, WBOT_ENC_SLOTS do if igual(WBOT_EncSlot(i)) then return true end end
	for i = 1, WBOT_ENC_FIX_N do if igual(WBOT_EncFixSlot(i)) then return true end end
	return false
end

-- arma que o dono ainda usaria (61_vestir / 62_guardador): so vale para o tipo de arma dele, ou com a entrega automatica
function WBOT_ArmaGuardada(it)
	if not WBOT_GuardProtege(it) then return false end
	if WBOT_EntregaAuto() then return true end
	local id, cls = WBOT_ArmaSlot()
	return id == nil or id == 0 or WBOT_ArmaFamilia(cls) == WBOT_ArmaFamilia(it.cid)
end

function WBOT_VendeItem(it, marcados)
	if it.cid == nil or not WBOT_ItemVendavel(it.cid) or WBOT_BancoTem(it.cid) or WBOT_NaoVendeTem(it.cid)
		or WBOT_ItemConjunto(it.cid) or WBOT_EmUso(it.cid) then return false end   -- v2.204: conjunto nunca
	local cls = uiItemGetItemClassInfoByTableIndex(it.cid)
	if cls == nil then return false end
	local linha = WBOT_VendeLinha(cls.Type)
	if linha == nil then return false end
	if linha == 1 then
		if not WBOT_ArmaNova(uiItemGetBagItemInfoByObjectId(it.oid)) or WBOT_ArmaNoEnc(it) or WBOT_ArmaGuardada(it) then return false end
	elseif WBOT_BolsaItemEnc(it) or WBOT_GuardProtege(it) then return false end
	local bi = uiItemGetBagItemInfoByObjectId(it.oid)
	local cor = (bi and bi.Color) or 0
	if type(cor) ~= "number" or cor < 0 or cor > 3 then return false end   -- cores "plus" (4-7) nunca
	return marcados[linha .. ":" .. cor] == true
end

-- v2.115: por que nenhum item da bolsa conta para vender (vai no log do aviso "nothing marked")
function WBOT_BolsaPorque(lst)
	local m = WBOT_VendeMarcados()
	local n = {total = 0, naoVende = 0, nunca = 0, grade = 0, enc = 0, plus = 0, semInfo = 0, armaEnc = 0}
	local desm = {}
	for _, it in ipairs(lst) do
		n.total = n.total + 1
		if it.cid == nil then n.semInfo = n.semInfo + 1
		elseif not WBOT_ItemVendavel(it.cid) then n.naoVende = n.naoVende + 1
		elseif WBOT_BancoTem(it.cid) or WBOT_NaoVendeTem(it.cid) or WBOT_EmUso(it.cid) then n.grade = n.grade + 1
		elseif WBOT_ItemConjunto(it.cid) then n.nunca = n.nunca + 1   -- v2.204
		else
			local cls = uiItemGetItemClassInfoByTableIndex(it.cid)
			local linha = cls and WBOT_VendeLinha(cls.Type)
			if cls == nil then n.semInfo = n.semInfo + 1
			elseif linha == 1 and not WBOT_ArmaNova(uiItemGetBagItemInfoByObjectId(it.oid)) then n.armaEnc = n.armaEnc + 1   -- v3.10
			elseif (linha == 1 and WBOT_ArmaNoEnc(it)) or (linha ~= 1 and WBOT_BolsaItemEnc(it)) then n.enc = n.enc + 1
			elseif linha == nil then n.nunca = n.nunca + 1
			else
				local bi = uiItemGetBagItemInfoByObjectId(it.oid)
				local cor = (bi and bi.Color) or 0
				if type(cor) ~= "number" or cor < 0 or cor > 3 then n.plus = n.plus + 1
				elseif not m[linha .. ":" .. cor] then
					local k = linha .. ":" .. cor
					desm[k] = (desm[k] or 0) + 1
				end
			end
		end
	end
	local d = {}
	for k, v in pairs(desm) do table.insert(d, k .. "x" .. v) end
	table.sort(d)
	return string.format("%d items: %d not bought by NPC (item.csv), %d talisman/set, %d enhanced weapon, %d in Never sell/Warehouse grid or on a hotkey, "
		.. "%d Enhance item, %d plus/unknown color, %d no item info; row:color not marked: %s",
		n.total, n.naoVende, n.nunca, n.armaEnc, n.grade, n.enc, n.plus, n.semInfo, table.concat(d, " "))
end

function WBOT_BolsaParaVender(lst, forca)
	local m = WBOT_VendeMarcados()
	local r = {}
	if not forca and not WBOT_BolsaLigada() then return r end
	if next(m) == nil then return r end
	for _, it in ipairs(lst) do
		if WBOT_VendeItem(it, m) then table.insert(r, it) end
	end
	return r
end

function WBOT_BolsaParaBanco(lst, forca)
	local r = {}
	if not forca and not WBOT_BancoLigado() then return r end
	for _, it in ipairs(lst) do
		if it.cid and WBOT_BancoTem(it.cid) and WBOT_ItemBancavel(it.cid) and not WBOT_BolsaItemEnc(it) then
			table.insert(r, it)
		end
	end
	return r
end

-- v2.118: itens da grade "Mail items" (o item do Enhance nunca)
function WBOT_BolsaParaCorreio(lst, forca)
	if WBOT.bolsa and WBOT.bolsa.gear then return WBOT_GuardParaCorreio(lst) end   -- v2.277: equipamento para o guardador
	local r = {}
	if not forca and not WBOT_CorreioLigado() then return r end
	for _, it in ipairs(lst) do
		if it.cid and WBOT_MailGradeTem(it.cid) and not WBOT_BolsaItemEnc(it) then table.insert(r, it) end
	end
	return r
end

-- ===== v2.251 (pedido do usuario): vender do lado de fora da cave =====
-- Toda cave tem um NPC de compra e venda perto da porta (Snake Cave 9 passos, Happiness Hall 11, Fantasy Palace 5). O cave
-- run nunca vendia, e o "Go sell" de dentro da cave gastava o Token ate Stone City. Agora: saiu da cave com a bolsa cheia
-- ou quase (ate WBOT_BOLSA_SAIDA_LIVRES espacos), ou alguem que me segue assim = vende no NPC mais perto da porta antes de
-- seguir (quest, reset, proxima volta); e o "Go sell" de dentro sai pela porta.
WBOT_BOLSA_SAIDA_LIVRES = 6
WBOT_BOLSA_SAIDA_VALE = 20       -- s depois de sair em que o cave run para para vender
WBOT_BOLSA_SAIDA_PEDIDO = 60     -- s depois de sair em que quem segue pede (e o lider aceita)
WBOT_BOLSA_SAIDA_TIME = 60       -- s no maximo esperando o time vender na porta
WBOT_BOLSA_SAIDA_LONGE = 700      -- mais longe que isso da porta nao compensa: segue com a bolsa cheia
WBOT_BOLSA_SAIDA_MAX = 400       -- s no maximo andando ate a porta (Go sell de dentro)

-- a cada tick: sai de uma cave = marca a hora
function WBOT_BolsaPorta(agora, c)
	if c == nil then return end
	if c ~= WBOT_GQ_CENA and WBOT_FollowEhCave(c) then
		WBOT.bolsaCave, WBOT.bolsaSaiuT = c, nil
	elseif WBOT.bolsaCave then
		WBOT.bolsaCave = nil
		WBOT.bolsaSaiuT = agora
		WBOT.bolsaProx, WBOT.bolsaSemAte, WBOT.bolsaPedProx, WBOT.bolsaPedidoSemAte = 0, nil, 0, nil
	end
end

function WBOT_BolsaSaiu(agora, s)
	return WBOT.bolsaSaiuT ~= nil and agora - WBOT.bolsaSaiuT <= (s or WBOT_BOLSA_SAIDA_VALE)
end

-- cheia; logo depois de sair de uma cave, quase cheia ja conta
function WBOT_BolsaPrecisa(agora)
	local lst, livres, total = WBOT_BolsaItens()
	local lim = WBOT_BolsaSaiu(agora, WBOT_BOLSA_SAIDA_PEDIDO) and WBOT_BOLSA_SAIDA_LIVRES or 0
	return total > 0 and livres <= lim, lst
end

-- 1 = sigo alguem, com "Sell items with followed" e a bolsa (quase) cheia de coisa para vender: vai no meu arquivo
function WBOT_BolsaQuero(agora)
	if agora < (WBOT.bolsaQueroProx or 0) then return WBOT.bolsaQuero or 0 end
	WBOT.bolsaQueroProx, WBOT.bolsaQuero = agora + 3, 0
	if WBOT.ligado and WBOT_FollowLigado() and WBOT_FollowBolsaLigado("vender") then
		local lst, livres, total = WBOT_BolsaItens()
		if total > 0 and livres <= WBOT_BOLSA_SAIDA_LIVRES and table.getn(WBOT_BolsaParaVender(lst, true)) > 0 then WBOT.bolsaQuero = 1 end
	end
	return WBOT.bolsaQuero
end

-- v2.251 (pedido do usuario: "vender no ato de pegar/entregar a quest de reputation, esse NPC compra e vende"): o
-- Reputation Merchant da quest da cave (406 na Snake Cave, 414 na Happiness Hall) compra itens?
function WBOT_BolsaRepCompra()
	local o = WBOT_GqRepu() and WBOT_GqLocal("rep")
	if not o then return false end
	for _, n in ipairs(WBOT_BolsaDado(WBOT_NPC_FUNC_O, WBOT_NPC_FUNC_N) or {}) do
		if n[1] == o[5] and n[6] == "shop" and n[3] == o[1] and math.abs(n[4] - o[2]) + math.abs(n[5] - o[3]) <= 20 then return true end
	end
	return false
end

-- o lider vai passar nele agora para entregar: a porta fica para as outras caves
function WBOT_BolsaVendeNoRep(agora)
	local run = WBOT.caveRun
	if run == nil or not WBOT_GqLigado(run) or not WBOT_BolsaRepCompra() then return false end
	if run.gq and run.gq.fase == 6 then return true end
	local _, pronta = WBOT_GqEu(true)
	for _, a in ipairs(WBOT_GqSeguidores(agora)) do pronta = pronta or a.prontaR end
	return pronta == true
end

-- no Reputation Merchant, com a quest dele feita (pega ou entregue): vende o que houver (WBOT_BOLSA_REP_MIN itens) e
-- espera quem me segue vender; uma vez por visita. true = comecou
WBOT_BOLSA_REP_MIN = 3
function WBOT_BolsaNoRep(agora, g)
	if g.vendeu == g.id then return false end
	g.vendeu = g.id
	if not WBOT_BolsaLigada() or not WBOT_BolsaRepCompra() or WBOT_QDist(WBOT_GqLocal("rep")) > 15 then return false end
	local lst = WBOT_BolsaItens()
	local quer = WBOT_BolsaTimeQuer(agora)
	if table.getn(WBOT_BolsaParaVender(lst)) < WBOT_BOLSA_REP_MIN and quer == nil then return false end
	local s = WBOT_GqSeguidores(agora)
	if WBOT_BolsaIrAgora("vender", {escolta = quer or (s[1] and s[1].nome), quiet = true}) ~= true then return false end
	WBOT.bolsa.auto, WBOT.bolsa.porta = true, true
	return true
end

-- nome de quem me segue e precisa vender
function WBOT_BolsaTimeQuer(agora)
	local me = WBOT_CfgNome()
	for _, nome in ipairs(WBOT_BolsaTimeMembros()) do
		local st = WBOT_BolsaTimeLer(agora, nome)
		if st and st[3] == me and st[5] then return nome end
	end
	return nil
end

-- NPC mais perto com a funcao (shop/bank/mail) -> {cena, x, y, nome, tipo}; outro mapa conta +100000
function WBOT_BolsaNpc(func)
	local tab = WBOT_BolsaDado(WBOT_NPC_FUNC_O, WBOT_NPC_FUNC_N) or {}
	local c, x, y = WBOT_Posicao()
	if c == nil then return nil end
	if c == WBOT_GQ_CENA then c, x, y = WBOT_ROTAS_NPC[1][1], WBOT_ROTAS_NPC[1][2], WBOT_ROTAS_NPC[1][3] end   -- v2.235: Guild Demesne: sai pelo Janitor
	-- v2.251: dentro da cave conta a partir da porta, do lado de fora; perto da porta, pela distancia andando
	local porta = WBOT_BolsaSaiu(WBOT_Agora())
	local e = WBOT_FollowEhCave(c) and WBOT_CAVES and WBOT_CAVES[c] and WBOT_CAVES[c][1]
	if e then c, x, y, porta = e[4], e[5], e[6], true end
	local melhor, md = nil, nil
	local agora = WBOT_Agora()
	WBOT.bolsaNpcRuim = WBOT.bolsaNpcRuim or {}
	for _, n in ipairs(tab) do
		if n[6] == func and (WBOT.bolsaNpcRuim[n[1] .. ":" .. n[4] .. ":" .. n[5]] or 0) <= agora
				and WBOT_Alcanca(c, x, y, n[3], n[4], n[5]) then      -- v3.17
			local d = math.sqrt((n[4] - x) * (n[4] - x) + (n[5] - y) * (n[5] - y))
			if n[3] == c and ((porta and d < 500) or WBOT_TerrVale(c)) then d = WBOT_DistAndando(c, x, y, n[4], n[5]) or d end   -- v2.251
			if n[3] ~= c then d = d + 100000 end
			if WBOT_FollowNaCave and WBOT_FollowNaCave(n[3]) then d = d + 1000000 end
			if md == nil or d < md then melhor, md = n, d end
		end
	end
	if melhor == nil then return nil end
	return {melhor[3], melhor[4], melhor[5], melhor[2], melhor[1]}
end

-- ===== janelas =====
-- v2.120: leilao/mercado (18_leilao) = janela do Auctioneer (oficial frmBuyAllEx, Nimbus frBuyAll)
WBOT_BOLSA_JANELA = {vender = "frmSaleShopEx", banco = "frmWarehouseEx", correio = "frmMailEx",
	leilao = {"frmBuyAllEx", "frBuyAll"}, mercado = {"frmBuyAllEx", "frBuyAll"}, comprar = "frmNpcShopEx"}
WBOT_BOLSA_LINKS = {vender = "npc_shop:sale", banco = "bank:show", correio = "mail:", leilao = "auction:", mercado = "auction:",
	comprar = "npc_shop:buy"}   -- v2.142: comprar pocao (19_pocoes)
WBOT_BOLSA_FUNC = {vender = "shop", banco = "bank", correio = "mail", leilao = "auction", mercado = "auction", comprar = "shop"}
WBOT_BOLSA_NOMES = {vender = "selling", banco = "warehouse", correio = "mail", leilao = "auction", mercado = "market",
	comprar = "buying potions"}

function WBOT_BolsaJanelas(fase)
	local j = WBOT_BOLSA_JANELA[fase]
	if type(j) == "table" then return j end
	return {j}
end

function WBOT_BolsaJanelaAberta(fase)
	for _, n in ipairs(WBOT_BolsaJanelas(fase)) do
		local f = uiGetglobal("layWorld." .. n)
		if f ~= nil and f:getVisible() == true then return true end
	end
	return false
end

function WBOT_BolsaFecharJanelas()
	for f in pairs(WBOT_BOLSA_JANELA) do
		for _, n in ipairs(WBOT_BolsaJanelas(f)) do WBOT_QEsconde("layWorld." .. n) end
	end
	WBOT_QEsconde("layWorld.frmDialogerEx")
end

-- clica o link do dialogo como o jogador (tratador do clique no dialogo)
function WBOT_BolsaClicarLink(link)
	local dlg = uiGetglobal("layWorld.frmDialogerEx")
	local ed = dlg and SAPI.GetChild(dlg, "edtdialogerTest")
	if layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink and ed then
		pcall(layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink, ed, 0, link)
		return true
	end
	return false
end

-- eventos (chamado pelo WBOT_Bloq_OnEvent): true = era da bolsa
function WBOT_BolsaEvento(event, arg)
	if event == "EVENT_SendMailResult" then
		local B = WBOT.bolsa
		if B and B.mail then B.mail.res = arg and arg[1] end
		if WBOT.mailDireto and WBOT.mailDireto.res == nil then WBOT.mailDireto.res = arg and arg[1] end
		return true
	end
	if event == "EVENT_ViewMail" then
		local T = WBOT.mailTeste
		if T and T.evento == nil then
			T.evento = WBOT_Agora()
			if WBOT_Log then pcall(WBOT_Log, string.format("BAG mail test: server answered (EVENT_ViewMail) after %.1f s", T.evento - T.ini)) end
		end
		return true
	end
	if event == "EVENT_UserViewAuction" or event == "EVENT_AuctionBrowseUpdate" or event == "EVENT_UserAuctionRep"
			or event == "EVENT_AuctionUpdate" then          -- v2.120: Auctioneer
		local B = WBOT.bolsa
		if B then
			if event == "EVENT_UserViewAuction" then B.npcOid = arg and tonumber(arg[1])
			elseif event == "EVENT_AuctionBrowseUpdate" then B.mercEv = WBOT_Agora()
			else B.leRes = WBOT_Agora() end
		end
		return true
	end
	if event == "event_open_sale_shop" or event == "CEV_BANK_RECV_DATA" or event == "event_open_npc_shop" then
		local B = WBOT.bolsa
		if B then
			if event == "CEV_BANK_RECV_DATA" then B.npcOid = arg and arg[1] else B.npcOid = arg and arg[2] end
			if event == "event_open_npc_shop" then B.npcIdT = arg and arg[1] end   -- v2.142: janela de compra
		end
		return true
	end
	local J = WBOT.mailJob   -- v2.113: caixa do WBOT indo ao Post Officer
	if event == "event_interactive_with_npc" and J and arg and type(arg[2]) == "string" then
		local texto = string.gsub(arg[2], "&amp;", "&")
		for l in WBOT_Itera(texto, 'hlink="String:([^"]*)"') do
			if string.find(l, "mail:", 1, true) then J.link = l; J.linkProx = 0; break end
		end
		if WBOT.bolsa == nil then return true end
	end
	local B = WBOT.bolsa
	if (WBOT.ordemViaja or 0) > WBOT_Agora() then return false end   -- v2.235: dialogo do Janitor (saindo da Guild Demesne)
	if event == "event_interactive_with_npc" and B and B.fase and arg and type(arg[2]) == "string" then
		local texto = string.gsub(arg[2], "&amp;", "&")
		local chave = WBOT_BOLSA_LINKS[B.fase]
		for l in WBOT_Itera(texto, 'hlink="String:([^"]*)"') do
			if string.find(l, chave, 1, true) then
				B.link = l
				B.linkProx = 0
				return true
			end
		end
		B.semLink = (B.semLink or 0) + 1
		if B.semLink == 1 and WBOT_Log then pcall(WBOT_Log, "BAG " .. B.fase .. ": NPC dialog has no '" .. chave .. "' link") end
		return true
	end
	return false
end

-- ===== etapas =====
function WBOT_BolsaProxFase(B, agora)
	if B.so == "comprar" then                          -- v2.142: pocoes (19_pocoes): uma etapa, NPC ja escolhido
		if B.feita == "comprar" or B.pot == nil or B.pot.npc == nil then return false end
		local npc = B.pot.npc
		B.fase, B.npc, B.desde, B.E, B.link, B.semLink, B.aberta = "comprar", npc, agora, {}, nil, 0, false
		B.passo = 0
		WBOT_BolsaAviso(agora, string.format("potions at %s (%d,%d map %d)", tostring(npc[4]), npc[2], npc[3], npc[1]))
		return true
	end
	if B.so == "leilao" or B.so == "mercado" then      -- v2.120: so pelo botao, uma etapa
		if B.feita == B.so then return false end
		local npc = WBOT_BolsaNpc("auction")
		if npc == nil then
			WBOT_BolsaAviso(agora, "no Auctioneer known", false)
			B.feita = B.so
			return false
		end
		B.fase, B.npc, B.desde, B.E, B.link, B.semLink, B.aberta = B.so, npc, agora, {}, nil, 0, false
		B.passo = 0
		WBOT_BolsaAviso(agora, string.format("%s at %s (%d,%d map %d)", WBOT_BOLSA_NOMES[B.so], tostring(npc[4]), npc[2], npc[3], npc[1]))
		return true
	end
	local _, lst = WBOT_BolsaCheia()
	local ordem = {"vender", "banco", "correio"}
	local ini = 1
	for i, f in ipairs(ordem) do
		if f == B.feita then ini = i + 1 end
	end
	for i = ini, 3 do
		local f = ordem[i]
		local tem = false
		local pula = B.so ~= nil and f ~= B.so          -- botao Go: so a etapa dele
		local forca = B.so == f
		if f == "vender" then tem = table.getn(WBOT_BolsaParaVender(lst, forca)) > 0
		elseif f == "banco" then tem = table.getn(WBOT_BolsaParaBanco(lst, forca)) > 0
		elseif f == "correio" then
			B.correio = WBOT_TabId()
			for _, it in ipairs(WBOT_BolsaParaCorreio(lst, forca)) do B.correio[it.oid] = it.cid end
			tem = WBOT_IdLista(B.correio)[1] ~= nil or tem
			if B.gear and (B.gear.tudo or B.gear.receber) then tem = true end   -- v2.277: so o que esta no corpo
			if tem and WBOT_CorreioNome() == "" then
				WBOT_BolsaAviso(agora, "no 'Mail to' name (Loot tab: Mail): items stay in the bag", true)
				tem = false
			end
		end
		if pula then tem = false end
		B.escoltaVazia = nil
		if not tem and B.escolta and f == B.so then tem, B.escoltaVazia = true, true end   -- v2.138: vai so acompanhar
		if tem then
			local npc = WBOT_BolsaNpc(WBOT_BOLSA_FUNC[f])
			if npc then
				B.fase, B.npc, B.desde, B.E, B.link, B.semLink, B.aberta = f, npc, agora, {}, nil, 0, false
				B.passo = 0
				-- v2.135: anuncio para quem me segue (campos 15-16 do wbot_luta_<nome>.txt)
				local cod = WBOT_BOLSA_COD[f]
				if cod and not B.gear then WBOT.bolsaAnuncio = {((WBOT.bolsaAnuncio and WBOT.bolsaAnuncio[1]) or 0) + 1, cod} end
				WBOT_BolsaAviso(agora, string.format((B.so and "bag: " or "bag full: ") .. "%s at %s (%d,%d map %d)", WBOT_BOLSA_NOMES[f], tostring(npc[4]), npc[2], npc[3], npc[1]))
				return true
			end
			WBOT_BolsaAviso(agora, "no NPC known for " .. WBOT_BOLSA_NOMES[f], false)
		end
		B.feita = f
	end
	return false
end

function WBOT_BolsaFim(agora, txt, falhou)
	local B = WBOT.bolsa
	WBOT.bolsa = nil
	WBOT.bolsaFimT = agora   -- v2.137: quem segue nao repete links do seguido logo depois
	WBOT_BolsaFecharJanelas()
	WBOT_IrFim()
	WBOT.qIndo = nil
	if B and B.ini then WBOT.ini = B.ini end
	if B and B.gear then pcall(WBOT_GuardFim, B) end   -- v2.277
	local cheia = WBOT_BolsaCheia()
	-- v2.135: falhou = 10 min; deu certo mas a bolsa continua cheia (conferida) = 2 min; cancelado = sem espera
	local espera = falhou and WBOT_BOLSA_ESPERA or (cheia and WBOT_BOLSA_ESPERA_OK) or nil
	if B and B.cancelado then espera = nil end
	-- v3.17 (Char6/Char12/Char16 30/12: bolsa cheia de itens que nada vende nem guarda; o time largava a caca a cada 4 min
	-- para vender 1 item, 90 s de ida e volta): sobrou pouco espaco = a proxima so em 15 min
	local _, livres, total = WBOT_BolsaItens()
	local pouco = B and not falhou and not B.cancelado and not B.gear and (B.so == nil or B.so == "vender" or B.escolta) and (total or 0) > WBOT_BOLSA_POUCO * 2 and (livres or 99) < WBOT_BOLSA_POUCO
	if pouco then espera = WBOT_BOLSA_ESPERA_POUCO end
	WBOT.bolsaSemAte = espera and (agora + espera) or nil
	local extra = ""
	if pouco then
		pcall(uiClientMsg, "WBOT: the bag still has only " .. livres .. " free slot(s): what is in it is not marked in Auto sell / Warehouse / Mail. Next trip in 15 min.", true)
	end
	if cheia and espera then extra = string.format(" (bag still full: trying again in %d min)", math.floor(espera / 60)) end
	WBOT_BolsaAviso(agora, txt .. extra, falhou or (cheia and espera ~= nil))
end

-- vender: um item por vez no carrinho; carrinho cheio (AddSaleItem false) ou nada mais = Sell
function WBOT_BolsaVender(agora, B)
	local f = uiGetglobal("layWorld.frmSaleShopEx")
	local npc = (f and f:Get("NpcObjectId")) or B.npcOid
	local _, lst = WBOT_BolsaCheia()
	local pode = WBOT_TabId()
	if uiBusinessGetCanSaleItems then
		for _, v in ipairs(uiBusinessGetCanSaleItems() or {}) do
			if v.ObjectId then pode[v.ObjectId] = true end
		end
	end
	local noCarro = WBOT_TabId()
	local nCarro = 0
	if uiBusinessGetSaleItems then
		for _, o in ipairs(uiBusinessGetSaleItems() or {}) do noCarro[o] = true; nCarro = nCarro + 1 end
	end
	B.vendeTent = B.vendeTent or WBOT_TabId()
	local cheio = false
	for _, it in ipairs(WBOT_BolsaParaVender(lst, B.so == "vender")) do
		if pode[it.oid] and not noCarro[it.oid] and (B.vendeTent[it.oid] or 0) < 2 then
			B.vendeTent[it.oid] = (B.vendeTent[it.oid] or 0) + 1
			if uiBusinessAddSaleItem(it.oid) == true then
				WBOT_Estado("Bag full: selling (" .. (nCarro + 1) .. " in the cart)")
				return
			end
			cheio = true
			break
		end
	end
	if nCarro > 0 then
		local ok
		if layWorld_frmSaleShopEx_btSell then
			pcall(layWorld_frmSaleShopEx_btSell, f)
			ok = true
		else
			ok = uiBusinessSale(npc)
		end
		B.vendidos = (B.vendidos or 0) + nCarro
		B.vendeTent = WBOT_TabId()
		if WBOT_Log then pcall(WBOT_Log, "BAG sold " .. nCarro .. " item(s)" .. (cheio and " (cart full)" or "")) end
		B.aberta, B.link = false, nil        -- o Sell fecha a janela; se sobrou, abre de novo
		B.E = {}
		return
	end
	-- nada mais a vender aqui
	WBOT_QEsconde("layWorld.frmSaleShopEx")
	if (B.vendidos or 0) == 0 then WBOT_BolsaAviso(agora, "the NPC did not take any marked item", false) end
	B.feita = "vender"
	B.fase = nil
end

-- armazem: espaco com o mesmo item empilhavel (abaixo do maximo) ou o 1o vazio
-- v3.30 (log do Char30 01/01 17:49 e 20:32: Return Charm "-> 3,3 (stack)" 6 vezes e ficou na bolsa): a pilha de la so serve se
-- couber a minha inteira (n); passou do maximo = o 1o espaco vazio, do menor numero para o maior. nao = {["linha,coluna"] =
-- true} espacos que o jogo nao aceitou; usado = o que acabei de ocupar (a tela pode ainda mostrar vazio)
function WBOT_BolsaBancoDestino(cid, n, nao, usado)
	if uiBank_GetBankDefaultLineCol == nil or uiBank_GetBankItemInfoByLineCol == nil then return nil end
	local cls = uiItemGetItemClassInfoByTableIndex(cid)
	local pilha = cls and cls.IsCountable == true and (cls.MaxCount or 1) > 1 and cls.MaxCount
	local line, col = uiBank_GetBankDefaultLineCol()
	local vazio, junta = nil, nil
	n, nao, usado = tonumber(n) or 1, nao or {}, usado or {}
	for i = 1, line or 0 do
		for j = 1, col or 0 do
			local img, count, _, cid2 = uiBank_GetBankItemInfoByLineCol(i, j)
			if nao[i .. "," .. j] then
			elseif img == nil then
				if vazio == nil and not usado[i .. "," .. j] then vazio = {i, j} end
			elseif junta == nil and pilha and cid2 == cid and (tonumber(count) or 1) + n <= pilha then
				junta = {i, j}
			end
		end
	end
	if junta then return junta, "stack" end
	if vazio then return vazio, "empty" end
	return nil
end

function WBOT_BolsaBanco(agora, B)
	local npc = UI_Bank_Npc_Object_Id
	if npc == nil or npc == 0 then npc = B.npcOid end
	local _, lst = WBOT_BolsaCheia()
	B.bancoTent = B.bancoTent or WBOT_TabId()
	B.bancoFora = B.bancoFora or WBOT_TabId()
	-- v3.30: o pedido de antes deu certo? (saiu da bolsa, ou a pilha de la encheu e sobrou menos aqui)
	local P = B.bancoPed
	if P then
		local bi = uiItemGetBagItemInfoByObjectId(P.oid)
		local resta = bi and (tonumber(bi.Count) or 1)
		if resta == nil or resta < P.n then
			B.guardados = (B.guardados or 0) + 1
			B.bancoUsado, B.bancoNao = {[P.onde] = true}, nil      -- a tela do armazem pode ainda mostrar o espaco vazio
			B.bancoTent[P.oid] = nil
			B.bancoPed = nil
		elseif agora < P.ate then return                               -- da tempo de o servidor responder
		else
			B.bancoNao = B.bancoNao or {}
			B.bancoNao[P.onde] = true                                 -- este espaco nao aceitou: o proximo
			B.bancoPed = nil
		end
	end
	for _, it in ipairs(WBOT_BolsaParaBanco(lst, B.so == "banco")) do
		if not B.bancoFora[it.oid] then
			local bi = uiItemGetBagItemInfoByObjectId(it.oid)
			local n = bi and tonumber(bi.Count) or 1
			local destino, como = WBOT_BolsaBancoDestino(it.cid, n, B.bancoNao, B.bancoUsado)
			if destino == nil or (B.bancoTent[it.oid] or 0) >= 3 then
				-- v2.118: armazem cheio (ou nao aceitou) = fica na bolsa (o correio agora e so a grade da aba Mail)
				B.bancoFora[it.oid] = true
				B.bancoCheio = true
				B.bancoNao = nil
				if WBOT_Log then pcall(WBOT_Log, "BAG warehouse: no room for item " .. tostring(it.cid) .. ", it stays in the bag") end
			else
				B.bancoTent[it.oid] = (B.bancoTent[it.oid] or 0) + 1
				uiBank_ItemPutInDefaultBank(it.oid, destino[1], destino[2], npc)
				B.bancoPed = {oid = it.oid, n = n, onde = destino[1] .. "," .. destino[2], ate = agora + 2.5}
				if WBOT_Log then pcall(WBOT_Log, string.format("BAG warehouse: item %s x%d -> %d,%d (%s)", tostring(it.cid), n, destino[1], destino[2], como)) end
				WBOT_Estado("Bag full: storing in the warehouse")
				return
			end
		end
	end
	WBOT_QEsconde("layWorld.frmWarehouseEx")
	B.feita = "banco"
	B.fase = nil
end

-- correio: um item por carta; Receiver = "Mail to", Subject = meu nome, corpo vazio, anexo; confere e envia
function WBOT_BolsaCorreio(agora, B, direto)
	if B.gear and B.gear.receber then WBOT_EntregaReceber(agora, B); return end   -- v2.278
	local dest = WBOT_CorreioNome()
	local M = B.mail
	if M then                                  -- esperando o resultado do envio
		local noBag = uiItemGetBagItemInfoByObjectId(M.oid) ~= nil
		if M.res == 1 or (M.res == nil and not noBag) then
			B.correio[M.oid] = nil
			B.enviados = (B.enviados or 0) + 1
			if B.gear then pcall(WBOT_GuardEnviou, B, M.oid) end   -- v2.277
			if M.direto then WBOT.mailDiretoRuimAte = nil end
			if WBOT_Log then pcall(WBOT_Log, "BAG mail: item " .. tostring(M.cid) .. " sent to " .. dest .. (M.direto and " (WBOT mail box, no Post Officer)" or "")) end
			B.mail = nil
			return
		end
		if M.res ~= nil or agora > M.ate then
			B.mail = nil
			if M.direto then                     -- v2.112: sem o Post Officer nao deu: vai ate ele
				B.direto = false
				if M.res == nil then WBOT.mailDiretoRuimAte = agora + WBOT_MAIL_DIRETO_RUIM end
				WBOT.mailPrecisaNpc = true   -- v2.113: este servidor so aceita pelo Post Officer
				if WBOT_Log then pcall(WBOT_Log, "BAG mail: direct send " .. (M.res == nil and "got no answer" or ("refused (result " .. tostring(M.res) .. ")")) .. ": going to the Post Officer") end
				return
			end
			if WBOT_EntregaFalhou(B, M.oid) then return end   -- v2.278
			WBOT_BolsaFim(agora, "mail to " .. dest .. " failed (result " .. tostring(M.res) .. ")", true)
		end
		return
	end
	local oid, cid = nil, nil
	for _, oc in ipairs(WBOT_IdLista(B.correio)) do
		local o, c = oc[1], oc[2]
		if uiItemGetBagItemInfoByObjectId(o) == nil then
			B.correio[o] = nil                     -- nao esta mais na bolsa
		elseif uiMailCanSendItem and uiMailCanSendItem(o) == false then
			B.correio[o] = nil
			if WBOT_Log then pcall(WBOT_Log, "BAG mail: item " .. tostring(c) .. " cannot be mailed") end
		else
			oid, cid = o, c
			break
		end
	end
	if oid == nil and WBOT_GuardTirar(agora, B) then return end   -- v2.277
	if oid and B.gear and B.gear.destinos then B.gear.dest = B.gear.destinos[tostring(oid)]; dest = B.gear.dest end   -- v2.278
	if oid == nil then
		WBOT_QEsconde("layWorld.frmMailEx")
		B.feita = "correio"
		B.fase = nil
		return
	end
	local m1, m2 = uiGetMyInfo("Money")
	if (tonumber(m1) or 0) + (tonumber(m2) or 0) < WBOT_BOLSA_POSTAGEM then
		WBOT_BolsaFim(agora, "not enough money for the postage (1000 copper)", true)
		return
	end
	if direto then                               -- v2.112: direto pela funcao do client, sem a janela nem o NPC
		local eu = uiGetMyInfo("Role") or ""
		if B.gear then eu = WBOT_ENTREGA_TITULO end   -- v2.278
		local ok = pcall(uiMailSendMail, eu, dest, "", oid, 0)
		if not ok then
			B.direto = false
			if WBOT_Log then pcall(WBOT_Log, "BAG mail: uiMailSendMail error: going to the Post Officer") end
			return
		end
		B.mail = {oid = oid, cid = cid, ate = agora + WBOT_MAIL_RESPOSTA, direto = true}
		if WBOT_Log then pcall(WBOT_Log, "BAG mail: sending item " .. tostring(cid) .. " to " .. dest .. " from the WBOT mail box (no Post Officer)") end
		WBOT_Estado("Bag full: mailing to " .. dest .. " (here)")
		return
	end
	local fm = uiGetglobal("layWorld.frmMailEx")
	local fs = fm and SAPI.GetChild(fm, "frmSendMail")
	if fs == nil then return end
	if not (fs:getVisible() == true) then         -- aba Outbox
		if layWorld_frmMailEx_CheckButton_OnLClick then pcall(layWorld_frmMailEx_CheckButton_OnLClick, 1) else fs:Show() end
		return
	end
	local eNome, eTit, eTxt = SAPI.GetChild(fs, "edbSendMailName"), SAPI.GetChild(fs, "edbMailTitle"), SAPI.GetChild(fs, "edbMailText")
	local bt = SAPI.GetChild(fs, "btnItem")
	if eNome == nil or eTit == nil or bt == nil then return end
	local eu = uiGetMyInfo("Role") or ""
	eNome:SetText(dest)
	if B.gear then eu = WBOT_ENTREGA_TITULO end   -- v2.278: assunto que o outro lado reconhece
	eTit:SetText(eu)
	if eTxt then eTxt:SetText("") end
	bt:Set(EV_UI_SHORTCUT_TYPE_KEY, EV_SHORTCUT_OBJECT_ITEM)
	bt:Set(EV_UI_SHORTCUT_OBJECTID_KEY, oid)
	bt:Set(EV_UI_SHORTCUT_CLASSID_KEY, cid)
	if LClass_ItemFreezeManager and LClass_ItemFreezeManager.Push then pcall(LClass_ItemFreezeManager.Push, LClass_ItemFreezeManager, oid) end
	if layWorld_frmMailEx_frmSendMail_btnItem_Refresh then pcall(layWorld_frmMailEx_frmSendMail_btnItem_Refresh, bt) end
	-- confere o que ficou na janela (erro de digitacao / campo vazio / anexo errado)
	B.confere = (B.confere or 0) + 1
	if eNome:getText() ~= dest or eTit:getText() ~= eu or bt:Get(EV_UI_SHORTCUT_OBJECTID_KEY) ~= oid then
		if B.confere >= 3 then
			WBOT_BolsaFim(agora, "mail window did not keep the fields (receiver/subject/attachment)", true)
		end
		return
	end
	B.confere = 0
	local pacote = {eu, dest, "", oid, 0}
	if layWorld_frmMailEx_frmSendMail_btMailSend_MailAttachYES then
		pcall(layWorld_frmMailEx_frmSendMail_btMailSend_MailAttachYES, nil, pacote)
	else
		uiMailSendMail(eu, dest, "", oid, 0)
	end
	B.mail = {oid = oid, cid = cid, ate = agora + WBOT_BOLSA_CORREIO_RESPOSTA}
	if WBOT_Log then pcall(WBOT_Log, "BAG mail: sending item " .. tostring(cid) .. " to " .. dest .. " (subject " .. eu .. ")") end
	WBOT_Estado("Bag full: mailing to " .. dest)
end

-- ===== tick =====
-- true = a bolsa esta cuidando (o tick para aqui). Nao comeca em luta, apanhando, morto, voando, dentro de cave nem
-- no cave run; com a etapa em andamento, apanhando = volta a caca para lutar (e continua depois).
function WBOT_Bolsa(agora)
	local B = WBOT.bolsa
	local c = WBOT_Posicao()
	if c == nil then return false end
	WBOT_BolsaPorta(agora, c)
	local saiu = WBOT_BolsaSaiu(agora)       -- v2.251
	if B == nil then
		-- v2.138: seguindo alguem com "Sell/Warehouse/Mail items with followed": pede ao seguido para ir junto
		if WBOT_BolsaPedirTime(agora) then return false end
		local alguma = WBOT_BolsaLigada() or WBOT_BancoLigado() or WBOT_CorreioLigado()   -- v2.118: qualquer uma das 3
		if not alguma or agora < (WBOT.bolsaProx or 0) or agora < (WBOT.bolsaSemAte or 0) then return false end
		WBOT.bolsaProx = agora + WBOT_BOLSA_INTERVALO
		if saiu and WBOT_BolsaVendeNoRep(agora) then return false end
		if (WBOT.caveRun and not saiu) or WBOT_EmVoo() or (WBOT_FollowNaCave and WBOT_FollowNaCave(c)) then return false end
		if (WBOT_EmBatalha(agora) and not saiu) or agora < (WBOT.hpCaiuAte or 0) then return false end
		local id, _, _, _, _, _, _, _, hp = WBOT_AlvoInfo()
		if id and id ~= 0 and hp and hp > 0 and not WBOT_IdAmigo(id) and not saiu then return false end   -- termina a luta antes
		local cheia, lst = WBOT_BolsaPrecisa(agora)
		local quer = saiu and WBOT_BolsaTimeQuer(agora)
		if WBOT.caveRun and (cheia or quer) then    -- so se ha NPC perto da porta
			local n = WBOT_BolsaNpc("shop")
			if n == nil or n[1] ~= c or WBOT_QDist(n) > WBOT_BOLSA_SAIDA_LONGE then return false end
			WBOT_QEsconde("layWorld.frmDialogerEx")
		end
		if quer and (not cheia or table.getn(WBOT_BolsaParaVender(lst)) == 0) then
			-- v2.251: eu nao preciso, mas quem me segue precisa: vou com ele ao NPC da porta
			if WBOT_BolsaIrAgora("vender", {escolta = quer}) ~= true then return false end
			WBOT.bolsa.auto, WBOT.bolsa.porta = true, true
			return true
		end
		if not cheia then return false end
		if table.getn(WBOT_BolsaParaVender(lst)) == 0 and table.getn(WBOT_BolsaParaBanco(lst)) == 0
				and table.getn(WBOT_BolsaParaCorreio(lst)) == 0 then
			WBOT.bolsaSemAte = agora + WBOT_BOLSA_SEM_NADA
			WBOT_BolsaAviso(agora, "bag full and nothing marked to sell or store (Loot tab: Auto sell / Warehouse)", true)
			if WBOT_Log then pcall(WBOT_Log, "BAG why: " .. WBOT_BolsaPorque(lst)) end
			return false
		end
		B = {inicio = agora, ini = WBOT_GuardaIniCaca(), correio = WBOT_TabId(), auto = true, porta = saiu or nil, escolta = quer or nil}   -- v2.161: ida automatica
		WBOT.bolsa = B
		if WBOT_Log then pcall(WBOT_Log, "BAG full: start") end
	end
	-- v2.166 (pedido do usuario: "nao tem sentido lutar se ela tem objetivo a cumprir, so ir ao NPC basta"): apanhando
	-- no caminho segue para o NPC, sem parar para lutar (antes lutava ali e a Char12, sem pocao, morreu)
	if B.fase == nil then
		-- v2.138: acompanhando o time (pedido de um membro): espera no NPC os membros terminarem
		if B.escolta and B.feita and WBOT_BolsaEscoltaEspera(agora, B) then return true end
		if not WBOT_BolsaProxFase(B, agora) then
			local txt = string.format("bag done: sold %d, stored %d, mailed %d", B.vendidos or 0, B.guardados or 0, B.enviados or 0)
			if B.bancoCheio then txt = txt .. " (warehouse full)" end
			if B.so == "leilao" or B.so == "mercado" then
				txt = WBOT_LeilaoFimTxt(B)
				WBOT_LeSt(txt)
			end
			if B.so == "comprar" then txt = WBOT_PotFimTxt(B) end   -- v2.142
			WBOT_BolsaFim(agora, txt, false)
			return false
		end
	end
	-- v2.251: "Go sell" (ou a ida com o time) dentro da cave: sai pela porta, sem gastar o Token
	local ent = c ~= WBOT_GQ_CENA and WBOT_FollowEhCave(c) and WBOT_CAVES and WBOT_CAVES[c] and WBOT_CAVES[c][1]
	if ent and B.npc and B.npc[1] ~= c and not B.semPorta then
		B.portaIni = B.portaIni or agora
		B.desde, B.dentro = agora, true
		if agora - B.portaIni > WBOT_BOLSA_SAIDA_MAX then B.semPorta = true
		else
			WBOT.ordemViaja = agora + 2                      -- o dialogo da porta e do WBOT_QEvento
			if WBOT_QSairCave(agora, ent[4], ent[5], ent[6]) then return true end
			B.semPorta = true
		end
	elseif B.dentro and not ent then
		B.dentro, B.passo = nil, 0
		WBOT_IrFim()
		local run = WBOT.caveRun
		if run and run.dentro and not (WBOT.caveFim and (WBOT.caveFim[run.cena] or 0) > agora) then
			run.dentro, run.ini, WBOT.qRota = false, nil, nil    -- saiu so para vender: a volta nao acabou, entra de novo
		end
		if WBOT_Log then pcall(WBOT_Log, "BAG out of the cave: selling at " .. tostring(B.npc and B.npc[4])) end
	end
	local naGuilda = c == WBOT_GQ_CENA and B.npc and B.npc[1] ~= c      -- v2.235: sair da Guild Demesne tem prazo proprio
	if naGuilda then
		B.guIni = B.guIni or agora
		if agora - B.guIni < 150 then B.desde = agora end
	end
	local prazo = WBOT_BOLSA_PRAZO
	if B.fase == "leilao" or B.fase == "mercado" then prazo = WBOT_LE_PRAZO end   -- v2.120
	if B.fase == "comprar" then prazo = WBOT_POT_PRAZO end                     -- v2.142: pode ser longe (teleporte)
	if agora - B.desde > prazo then
		local n = B.npc
		WBOT.bolsaNpcRuim = WBOT.bolsaNpcRuim or {}
		if n then WBOT.bolsaNpcRuim[n[5] .. ":" .. n[2] .. ":" .. n[3]] = agora + WBOT_BOLSA_ESPERA end
		WBOT_BolsaFim(agora, WBOT_BOLSA_NOMES[B.fase] .. " at " .. tostring(n and n[4]) .. " did not work in " .. prazo .. " s", true)
		return true
	end
	if agora < (B.passo or 0) then return true end
	B.passo = agora + WBOT_BOLSA_PASSO
	if B.fase == "vender" and (B.semLink or 0) >= 3 and (B.trocas or 0) < 3 and B.npc then   -- v2.251: este NPC nao compra
		local n = B.npc
		WBOT.bolsaNpcRuim = WBOT.bolsaNpcRuim or {}
		WBOT.bolsaNpcRuim[n[5] .. ":" .. n[2] .. ":" .. n[3]] = agora + 3600
		local o = WBOT_BolsaNpc("shop")
		if o then
			B.trocas, B.semLink, B.npc, B.desde, B.E, B.link = (B.trocas or 0) + 1, 0, o, agora, {}, nil
			WBOT_QEsconde("layWorld.frmDialogerEx")
			if WBOT_Log then pcall(WBOT_Log, "BAG " .. tostring(n[4]) .. " does not buy items: going to " .. tostring(o[4])) end
		end
	end
	if naGuilda then
		WBOT_OrdemViajar(agora, "the city", WBOT_ROTAS_NPC[1][1], WBOT_ROTAS_NPC[1][2], WBOT_ROTAS_NPC[1][3])
		WBOT_Estado("Bag: leaving the Guild Demesne")
		return true
	end
	-- v2.112: correio primeiro daqui mesmo (caixa do WBOT); sem resposta ou recusado = vai ao Post Officer
	if B.fase == "correio" and not (B.gear and B.gear.receber) and not WBOT_BolsaJanelaAberta("correio") and B.direto ~= false and (B.mail == nil or B.mail.direto) and not WBOT_MailPeloNpc()
			and not WBOT_BolsaJanelaAberta("correio") and agora >= (WBOT.mailDiretoRuimAte or 0) then
		WBOT_IrFim()
		WBOT_BolsaCorreio(agora, B, true)
		return true
	end
	if WBOT_BolsaJanelaAberta(B.fase) then
		B.aberta = true
		WBOT_QEsconde("layWorld.frmDialogerEx")
		if B.fase == "vender" then WBOT_BolsaVender(agora, B)
		elseif B.fase == "banco" then WBOT_BolsaBanco(agora, B)
		elseif B.fase == "leilao" then WBOT_LeilaoVender(agora, B)
		elseif B.fase == "mercado" then WBOT_LeilaoMercado(agora, B)
		elseif B.fase == "comprar" then WBOT_PotComprar(agora, B)
		else WBOT_BolsaCorreio(agora, B) end
		return true
	end
	local loc = WBOT_QNpcAjustar(B.npc)
	local cc = WBOT_Posicao()
	local d = WBOT_QDist(loc)
	if cc ~= loc[1] or d > WBOT_BOLSA_PERTO then
		local r = WBOT_QIr(agora, loc)
		-- v2.188 (Char12 11/12: "Failed to auto-path [Mazy Woods -> Violent Wind Valley]" sem parar): sem caminho para o
		-- mapa do NPC = esta ida acaba na hora e o NPC fica fora; a compra de pocao escolhe outra loja
		if r == "stuck" then
			local n = B.npc
			local k = n and (n[5] .. ":" .. n[2] .. ":" .. n[3])
			WBOT.bolsaNpcRuim = WBOT.bolsaNpcRuim or {}
			if k then WBOT.bolsaNpcRuim[k] = agora + WBOT_Q_MAPA_SEM end
			if B.fase == "comprar" and k then
				WBOT.potLojaRuim = WBOT.potLojaRuim or {}
				WBOT.potLojaRuim[k] = agora + WBOT_Q_MAPA_SEM
				WBOT.potProx = 0
			end
			WBOT_BolsaFim(agora, WBOT_BOLSA_NOMES[B.fase] .. ": no way to " .. tostring(loc[4]) .. " (map " .. tostring(loc[1]) .. ")", true)
			return true
		end
		WBOT_Estado(string.format((B.so == "comprar" and "Potions" or "Bag full") .. ": going to %s (%d)", tostring(loc[4]), math.floor(d)))
		return true
	end
	WBOT_IrFim()
	if B.escoltaVazia then   -- v2.138: nada meu para vender aqui: so espera o time no NPC
		B.feita, B.fase = B.fase, nil
		return true
	end
	local dlg = uiGetglobal("layWorld.frmDialogerEx")
	local aberto = dlg and dlg:getVisible() == true
	if aberto and B.link and agora >= (B.linkProx or 0) then
		B.linkProx = agora + WBOT_BOLSA_LINK
		WBOT_BolsaClicarLink(B.link)
		if WBOT_Log then pcall(WBOT_Log, "BAG " .. B.fase .. ": click " .. B.link) end
		WBOT_Estado("Bag full: opening " .. WBOT_BOLSA_NOMES[B.fase])
		return true
	end
	if aberto and not B.link then        -- v2.251: dialogo de outro NPC (o da saida da cave) ainda aberto: fecha e fala de novo
		B.dlgT = B.dlgT or agora
		if agora - B.dlgT >= 3 then
			B.dlgT = nil
			WBOT_QEsconde("layWorld.frmDialogerEx")
		end
	else B.dlgT = nil end
	if not aberto then
		B.link = nil
		WBOT_NpcAbrirDialogo(agora, B.E, "bag " .. B.fase, loc[1], loc[2], loc[3], loc[4], loc[5])
	end
	WBOT_Estado("Bag full: talking to " .. tostring(loc[4]))
	return true
end

-- ===== botoes "Go sell" / "Go warehouse" (v2.117, pedido do usuario) =====
-- Vai ao NPC mais perto (Sell Item / Warehouse) agora, sem esperar a bolsa encher; vale com o bot ligado ou parado.
-- Go sell = so vende os marcados; Go warehouse = so guarda os da grade; Go mail = so manda os da grade Mail (v2.118).
-- Clicar de novo com a ida em andamento cancela.
function WBOT_BolsaIrAgora(fase, opts)
	local agora = WBOT_Agora()
	local B = WBOT.bolsa
	opts = opts or {}
	if B then   -- v2.126: botao = Cancel enquanto qualquer ida (botao ou bolsa cheia) esta em andamento
		if opts.escolta or opts.quiet then return false end
		WBOT_BolsaCancelar(agora)
		return
	end
	local _, lst = WBOT_BolsaCheia()
	local itens
	if fase == "vender" then itens = WBOT_BolsaParaVender(lst, true)
	elseif fase == "banco" then itens = WBOT_BolsaParaBanco(lst, true)
	else itens = WBOT_BolsaParaCorreio(lst, true) end
	if table.getn(itens) == 0 and opts.escolta and WBOT_BolsaNpc(WBOT_BOLSA_FUNC[fase]) then   -- v2.138
		WBOT.bolsaSemAte = nil
		WBOT.bolsa = {inicio = agora, ini = WBOT_GuardaIniCaca(), correio = WBOT_TabId(), so = fase, escolta = opts.escolta}
		if WBOT_Log then pcall(WBOT_Log, "BAG team: " .. opts.escolta .. " has a full bag: going " .. WBOT_BOLSA_NOMES[fase] .. " with the team (nothing of mine)") end
		return true
	end
	if table.getn(itens) == 0 then
		if opts.quiet then return false end   -- v2.138: indo junto com o seguido sem nada meu = so segue
		if fase == "vender" then
			WBOT_BolsaAviso(agora, "nothing in the bag to sell (check the Auto sell table)", true)
			if WBOT_Log then pcall(WBOT_Log, "BAG why: " .. WBOT_BolsaPorque(lst)) end
		elseif fase == "banco" then
			WBOT_BolsaAviso(agora, "nothing in the bag is in the Warehouse grid", true)
		else
			WBOT_BolsaAviso(agora, "nothing in the bag is in the Mail grid", true)
		end
		return
	end
	if fase == "correio" and WBOT_CorreioNome() == "" then
		WBOT_BolsaAviso(agora, "no 'Mail to' name (Loot tab: Mail)", true)
		return
	end
	if WBOT_BolsaNpc(WBOT_BOLSA_FUNC[fase]) == nil then
		WBOT_BolsaAviso(agora, "no NPC known for " .. WBOT_BOLSA_NOMES[fase] .. " on this map", true)
		return
	end
	WBOT.bolsaSemAte = nil
	WBOT.bolsa = {inicio = agora, ini = WBOT_GuardaIniCaca(), correio = WBOT_TabId(), so = fase, escolta = opts.escolta}
	if WBOT_Log then pcall(WBOT_Log, "BAG go " .. WBOT_BOLSA_NOMES[fase] .. ((opts.escolta and " (team: " .. opts.escolta .. ")") or (opts.quiet and " (with followed)") or " (button)") .. ": " .. table.getn(itens) .. " item(s)") end
	return true
end

-- v2.126 (pedido do usuario: "tem que ter um botao pra cancelar, cliquei sem querer e nao tem como voltar"):
-- enquanto uma ida da bolsa (Go sell/warehouse/mail/auctioneer, Read market ou bolsa cheia) ou o Send pelo Post
-- Officer esta em andamento, os botoes mostram "Cancel" e o clique para tudo e volta ao que fazia.
WBOT_BOLSA_BOTOES = {btIrVender = "Go sell", btIrBanco = "Go warehouse", btIrCorreio = "Go mail",
	btIrLeilao = "Go auctioneer", btLeMercado = "Read market", btPotIr = "Go buy now",
	btGrSobras = "Send unused to keeper", btGrTudo = "Send ALL (worn too)"}

function WBOT_BolsaCancelar(agora)
	local B = WBOT.bolsa
	if B == nil then return end
	local nome = WBOT_BOLSA_NOMES[B.so or B.fase or ""] or "bag full"
	B.cancelado = true   -- v2.135: cancelado a mao = sem espera
	WBOT_BolsaFim(agora, nome .. ": cancelled", false)
	WBOT.bolsaSemAte = nil
	if WBOT_LeSt then pcall(WBOT_LeSt, nome .. ": cancelled") end
	WBOT_Estado(WBOT.ligado and "Running" or "Stopped")
	if WBOT_Log then pcall(WBOT_Log, "BAG cancelled by the user (" .. nome .. ")") end
	WBOT_BolsaBotoes()
end

function WBOT_BolsaBotoes()
	local ocupado = WBOT.bolsa ~= nil
	for nome, txt in pairs(WBOT_BOLSA_BOTOES) do
		local b = WBOT_Filho(nome)
		if b then pcall(b.SetText, b, ocupado and "Cancel" or txt) end
	end
	local b = WBOT_Filho("btMailEnviar")
	if b then pcall(b.SetText, b, WBOT.mailJob and "Cancel" or "Send") end
end

function WBOT_BolsaIrVenderClique() WBOT_BolsaIrAgora("vender") end
function WBOT_BolsaIrBancoClique() WBOT_BolsaIrAgora("banco") end
function WBOT_BolsaIrCorreioClique() WBOT_BolsaIrAgora("correio") end

-- com o bot parado o tick do bot nao roda: o OnUpdate chama isto
function WBOT_BolsaParadoTick(agora)
	if WBOT.bolsa == nil or WBOT.bolsa.so == nil then return end
	WBOT_FilaTick()                    -- o WBOT_QIr anda pela fila do tick
	if WBOT_FilaOcupada() then return end
	WBOT_Bolsa(agora)
end

-- -wbotmail (opcao A do usuario, so teste): pede a janela do correio pelo mesmo link do dialogo, sem falar com o NPC.
-- v2.111 (log do Char21: o teste foi feito a 3 do Post Officer e a v2.110 dizia "OPENED away" so porque o servidor
-- respondeu; a janela fechou na hora): diz a distancia ate o Post Officer mais perto e, 2 s depois da resposta do
-- servidor, se a janela continuou aberta. Resultados: o servidor nao respondeu / respondeu mas o client fechou a
-- janela (conferencia de distancia do client) / abriu e ficou aberta.
WBOT_MAILTESTE_ESPERA = 5     -- s esperando a resposta do servidor
WBOT_MAILTESTE_FICA = 2       -- s com a janela aberta para contar como "ficou aberta"
WBOT_MAILTESTE_PERTO = 10     -- abaixo disso o teste nao vale como "longe"

function WBOT_BolsaTesteMail()
	local agora = WBOT_Agora()
	local c, x, y = WBOT_Posicao()
	local npc = WBOT_BolsaNpc("mail")
	local d = nil
	if npc and c == npc[1] then d = WBOT_QDist(npc) end
	WBOT.mailTeste = {ini = agora, dist = d, npc = npc}
	local ok = WBOT_BolsaClicarLink("mail:NA?NA=0")
	local onde = d and string.format("%d from %s (%d,%d)", math.floor(d), tostring(npc[4]), npc[2], npc[3])
		or "no Post Officer on this map"
	WBOT_BolsaAviso(agora, string.format("mail test at %s,%s,%s: %s; asked the Mail window (%s)", tostring(c),
		tostring(x), tostring(y), onde, ok and "sent" or "no dialog handler"), true)
	if d and d < WBOT_MAILTESTE_PERTO then
		WBOT_BolsaAviso(agora, "mail test: you are next to the Post Officer; walk away (> " .. WBOT_MAILTESTE_PERTO .. ") for a real test", true)
	end
end

-- chamado no OnUpdate (bot ligado ou parado)
function WBOT_BolsaTesteTick(agora)
	local T = WBOT.mailTeste
	if T == nil then return end
	local f = uiGetglobal("layWorld.frmMailEx")
	local vis = f ~= nil and f:getVisible() == true
	if vis then
		T.visto = T.visto or agora
	else
		T.visto = nil
	end
	local onde = T.dist and string.format("%d from the Post Officer", math.floor(T.dist)) or "no Post Officer on this map"
	if T.evento == nil then
		if agora - T.ini > WBOT_MAILTESTE_ESPERA then
			WBOT.mailTeste = nil
			WBOT_BolsaAviso(agora, "mail test FAILED: the server did not answer (" .. onde .. ")", true)
		end
		return
	end
	if T.visto and agora - T.visto >= WBOT_MAILTESTE_FICA then
		WBOT.mailTeste = nil
		WBOT_BolsaAviso(agora, "mail test OK: the Mail window opened and stayed open (" .. onde .. ")", true)
	elseif agora - T.evento >= WBOT_MAILTESTE_FICA + 1 then
		WBOT.mailTeste = nil
		WBOT_BolsaAviso(agora, "mail test FAILED: the server answered but the client closed the Mail window (" .. onde .. ")", true)
	end
end

-- ===== v2.112: caixa de correio do WBOT (aba Loot > Warehouse) =====
-- Pedido do usuario (04/12): a janela de Mail do jogo nao fica aberta longe do Post Officer (o client a fecha pela
-- distancia, -wbotmail da v2.111). A caixa do WBOT faz o mesmo que o botao Send do jogo (frm_mail_ex.lua): chama
-- uiMailSendMail(subject, receiver, texto, item, dinheiro) direto, sem a janela. No servidor do Nimbus o envio
-- (CGameSystemMail_Svr::OnRecv_UserSendMail) nao confere NPC nem distancia; no oficial so testando.
-- Resultado = EVENT_SendMailResult (1 = ok). Postagem: 1000 cobres com item ou dinheiro, 10 sem.
WBOT_MAIL_RESPOSTA = 8          -- s esperando o resultado
WBOT_MAIL_DIRETO_RUIM = 3600    -- s sem tentar o envio direto na bolsa cheia depois de um envio sem resposta

function WBOT_MailTexto(nome)
	local eb = WBOT_Filho(nome)
	local s = eb and eb:getText()
	if type(s) ~= "string" then return "" end
	s = string.gsub(s, "^%s+", "")
	return (string.gsub(s, "%s+$", ""))
end

function WBOT_MailSt(txt)
	WBOT.mailSt = txt
	local lb = WBOT_Filho("lbMailSt")
	if lb then lb:SetText(txt or "") end
end

function WBOT_Mail_Desenha()
	local bt = WBOT_Filho("btMailItem")
	if bt == nil then return end
	local icon = 0
	local M = WBOT.mailItem
	if M and M.cid then
		local info = uiItemGetItemClassInfoByTableIndex(M.cid)
		if info and info.Icon then icon = SAPI.GetImage(info.Icon) end
	end
	bt:SetNormalImage(icon)
end

function WBOT_Mail_DragIn(self, drag)
	local src = uiGetglobal(drag)
	if src == nil or src:Get(EV_UI_SHORTCUT_OWNER_KEY) ~= EV_UI_SHORTCUT_OWNER_ITEM then return end
	local oid, c = src:Get(EV_UI_SHORTCUT_OBJECTID_KEY), src:Get(EV_UI_SHORTCUT_CLASSID_KEY)
	if uiClearDrag then uiClearDrag() end
	if oid == nil or oid == 0 then return end
	if uiMailCanSendItem and uiMailCanSendItem(oid) == false then
		WBOT_MailSt("This item cannot be mailed.")
		return
	end
	WBOT.mailItem = {oid = oid, cid = c}
	WBOT_Mail_Desenha()
end

function WBOT_Mail_Limpar(self)
	WBOT.mailItem = nil
	WBOT_Mail_Desenha()
end

function WBOT_MailEnviarClique()
	local agora = WBOT_Agora()
	if WBOT.mailJob then   -- v2.126: Send = Cancel indo ao Post Officer
		WBOT_MailJobFim("Cancelled.", false)
		WBOT_QEsconde("layWorld.frmDialogerEx")
		WBOT_BolsaBotoes()
		return
	end
	if WBOT.mailDireto and WBOT.mailDireto.res == nil then WBOT_MailSt("Wait: sending..."); return end
	if WBOT.bolsa and WBOT.bolsa.mail then WBOT_MailSt("Wait: the bot is mailing (bag full)."); return end
	local dest = WBOT_CorreioNome()
	if dest == "" then WBOT_MailSt("Write the receiver (Mail to)."); return end
	local eu = uiGetMyInfo("Role") or ""
	if dest == eu then WBOT_MailSt("You cannot mail yourself."); return end
	local tit = WBOT_MailTexto("ebMailTit")
	if tit == "" then tit = eu end
	local txt = WBOT_MailTexto("ebMailTxt")
	local g = tonumber(WBOT_MailTexto("ebMailG")) or 0
	local a = tonumber(WBOT_MailTexto("ebMailA")) or 0
	local cu = tonumber(WBOT_MailTexto("ebMailC")) or 0
	if g < 0 then g = 0 end
	if a < 0 then a = 0 end
	if cu < 0 then cu = 0 end
	local din = math.floor(g) * 10000 + math.floor(a) * 100 + math.floor(cu)
	local oid = WBOT.mailItem and WBOT.mailItem.oid
	if oid and uiItemGetBagItemInfoByObjectId(oid) == nil then
		WBOT.mailItem = nil
		WBOT_Mail_Desenha()
		WBOT_MailSt("The item is not in the bag anymore.")
		return
	end
	local post = (oid or din > 0) and WBOT_BOLSA_POSTAGEM or 10
	local m1, m2 = uiGetMyInfo("Money")
	if (tonumber(m1) or 0) + (tonumber(m2) or 0) < post + din then
		WBOT_MailSt("Not enough money (postage " .. post .. " copper).")
		return
	end
	local P = {tit = tit, dest = dest, txt = txt, oid = oid, din = din}
	if WBOT_MailPeloNpc() and not WBOT_BolsaJanelaAberta("correio") then
		WBOT_MailJobComecar(agora, P, "official server: only from the Post Officer")
		return
	end
	local ok, err = pcall(uiMailSendMail, tit, dest, txt, oid or 0, din)
	if not ok then WBOT_MailSt("Send error: " .. tostring(err)); return end
	WBOT.mailDireto = {ini = agora, oid = oid, dest = dest, P = P, job = WBOT_BolsaJanelaAberta("correio")}
	WBOT_MailSt("Sending to " .. dest .. "...")
	if WBOT_Log then pcall(WBOT_Log, string.format("BAG mail box: send to %s subject '%s' item %s money %d", dest, tit, tostring(oid), din)) end
end

-- chamado no OnUpdate (bot ligado ou parado)
function WBOT_MailDiretoTick(agora)
	local D = WBOT.mailDireto
	if D == nil then return end
	if D.res == 1 then
		WBOT.mailDireto = nil
		WBOT.mailDiretoRuimAte = nil
		if D.oid and WBOT.mailItem and WBOT.mailItem.oid == D.oid then WBOT.mailItem = nil; WBOT_Mail_Desenha() end
		local eb = WBOT_Filho("ebMailTxt")
		if eb then eb:SetText("") end
		WBOT_MailSt("Sent to " .. D.dest .. " (OK).")
		if D.fechar then WBOT_QEsconde("layWorld.frmMailEx") end
		if WBOT_Log then pcall(WBOT_Log, "BAG mail box: sent to " .. D.dest .. " (OK)") end
	elseif D.res ~= nil then
		WBOT.mailDireto = nil
		if WBOT_Log then pcall(WBOT_Log, "BAG mail box: refused, result " .. tostring(D.res)) end
		if D.P and not D.job then            -- v2.113: daqui nao vale: vai ao Post Officer e manda pela janela
			WBOT.mailPrecisaNpc = true
			WBOT_MailJobComecar(agora, D.P, "refused here")
			return
		end
		WBOT_MailSt("FAILED: the server refused (result " .. tostring(D.res) .. ").")
	elseif agora - D.ini > WBOT_MAIL_RESPOSTA then
		WBOT.mailDireto = nil
		WBOT.mailDiretoRuimAte = agora + WBOT_MAIL_DIRETO_RUIM
		if D.P and not D.job then
			WBOT.mailPrecisaNpc = true
			if WBOT_Log then pcall(WBOT_Log, "BAG mail box: no answer in " .. WBOT_MAIL_RESPOSTA .. " s") end
			WBOT_MailJobComecar(agora, D.P, "no answer here")
			return
		end
		WBOT_MailSt("FAILED: no answer from the server (needs the Post Officer?).")
		if WBOT_Log then pcall(WBOT_Log, "BAG mail box: no answer in " .. WBOT_MAIL_RESPOSTA .. " s") end
	end
end

-- ===== v2.113: caixa do WBOT pelo Post Officer =====
-- Oficial (teste do usuario 04/12): uiMailSendMail sem a janela do correio aberta pelo dialogo do Post Officer e
-- recusado (result 0), ate do lado dele; com a janela aberta pelo NPC o envio passa. Entao o Send da caixa, no
-- oficial (ou depois de uma recusa daqui), anda ate o Post Officer mais perto, abre o dialogo, clica o link do correio
-- e manda pela funcao com a janela aberta. Bot ligado ou parado (OnUpdate); com o bot ligado o tick espera.
WBOT_MAIL_JOB_PRAZO = 150      -- s para chegar, abrir e mandar
WBOT_MAIL_JOB_PERTO = 4        -- distancia para falar com o Post Officer
WBOT_MAIL_JOB_LINK = 1.5       -- s entre cliques no link do correio

function WBOT_MailPeloNpc()
	if WBOT.mailPrecisaNpc ~= nil then return WBOT.mailPrecisaNpc end   -- aprendido (recusa / sem resposta daqui)
	return WBOT_FORM_OBJ ~= nil   -- oficial: so pelo Post Officer
end

function WBOT_MailJobComecar(agora, P, motivo)
	local npc = WBOT_BolsaNpc("mail")
	local c = WBOT_Posicao()
	if npc == nil or c == nil or npc[1] ~= c then
		WBOT_MailSt("FAILED: no Post Officer in this map. Go to one and Send again.")
		if WBOT_Log then pcall(WBOT_Log, "BAG mail box: " .. tostring(motivo) .. "; no Post Officer in this map") end
		return
	end
	WBOT.mailJob = {P = P, npc = npc, E = {}, ini = agora}
	WBOT_MailSt("Going to " .. tostring(npc[4]) .. " to send...")
	if WBOT_Log then pcall(WBOT_Log, string.format("BAG mail box: %s: going to %s at %d,%d", tostring(motivo), tostring(npc[4]), npc[2], npc[3])) end
end

function WBOT_MailJobFim(txt, falhou)
	WBOT.mailJob = nil
	if WBOT_IrFim then pcall(WBOT_IrFim) end
	WBOT_MailSt(txt)
	if WBOT_Log then pcall(WBOT_Log, "BAG mail box: " .. txt) end
end

-- chamado no OnUpdate (bot ligado ou parado); true = cuidando (o tick do bot espera)
function WBOT_MailJobTick(agora)
	local J = WBOT.mailJob
	if J == nil then return false end
	local P = J.P
	if agora - J.ini > WBOT_MAIL_JOB_PRAZO then
		WBOT_MailJobFim("FAILED: could not open the Mail at " .. tostring(J.npc[4]) .. " in " .. WBOT_MAIL_JOB_PRAZO .. " s.", true)
		return false
	end
	if P.oid and uiItemGetBagItemInfoByObjectId(P.oid) == nil then
		WBOT.mailItem = nil
		WBOT_Mail_Desenha()
		WBOT_MailJobFim("The item is not in the bag anymore.", true)
		return false
	end
	if agora < (J.passo or 0) then return true end
	J.passo = agora + 0.3
	if WBOT_BolsaJanelaAberta("correio") then
		WBOT_QEsconde("layWorld.frmDialogerEx")
		if J.abriuEm == nil then J.abriuEm = agora; return true end
		if agora - J.abriuEm < 0.6 then return true end   -- a janela termina de abrir
		local ok, err = pcall(uiMailSendMail, P.tit, P.dest, P.txt, P.oid or 0, P.din)
		WBOT.mailJob = nil
		if not ok then WBOT_MailSt("Send error: " .. tostring(err)); return false end
		WBOT.mailDireto = {ini = agora, oid = P.oid, dest = P.dest, P = P, job = true, fechar = true}
		WBOT_MailSt("Sending to " .. P.dest .. " at the Post Officer...")
		if WBOT_Log then pcall(WBOT_Log, "BAG mail box: Mail open at " .. tostring(J.npc[4]) .. ": sending to " .. P.dest) end
		return true
	end
	local loc = WBOT_QNpcAjustar(J.npc)
	local d = WBOT_QDist(loc)
	if d > WBOT_MAIL_JOB_PERTO then
		-- anda direto (WBOT_QIr usa a fila do tick, que nao roda com o bot parado): pede de novo parado 3 s
		local _, px, py = WBOT_Posicao()
		if J.andou == nil or (px and J.px and math.abs(px - J.px) + math.abs(py - J.py) > 1) then J.andou = agora; J.px, J.py = px, py end
		if J.pediu == nil or agora - J.andou > 3 then
			J.pediu, J.andou = agora, agora
			WBOT_Andar("mail:post", loc[1], loc[2], loc[3], loc[4])
		end
		WBOT_MailSt(string.format("Going to %s (%d)...", tostring(loc[4]), math.floor(d)))
		if WBOT.ligado then WBOT_Estado(string.format("Mail: going to %s (%d)", tostring(loc[4]), math.floor(d))) end
		return true
	end
	WBOT_IrFim()
	local dlg = uiGetglobal("layWorld.frmDialogerEx")
	local aberto = dlg and dlg:getVisible() == true
	if aberto then
		if J.dlgDesde == nil then J.dlgDesde = agora end
		local link = J.link
		if link == nil and agora - J.dlgDesde > 2 then link = "mail:NA?NA=0" end   -- sem o evento: o link conhecido
		if link and agora >= (J.linkProx or 0) then
			J.linkProx = agora + WBOT_MAIL_JOB_LINK
			WBOT_BolsaClicarLink(link)
			if WBOT_Log then pcall(WBOT_Log, "BAG mail box: click " .. link) end
		end
	else
		J.dlgDesde, J.link = nil, nil
		WBOT_NpcAbrirDialogo(agora, J.E, "mail box", loc[1], loc[2], loc[3], loc[4], loc[5])
	end
	WBOT_MailSt("Opening the Mail at " .. tostring(loc[4]) .. "...")
	if WBOT.ligado then WBOT_Estado("Mail: opening the Mail at " .. tostring(loc[4])) end
	return true
end


-- ===== v2.138: o time vai junto quando um membro esta com a bolsa cheia (pedido do usuario) =====
-- "mesmo que nao tenha nada na caixa do principal, os outros podem estar lotados: quando algum do time estiver com a
-- caixa lotada, todos seguem o lider para ir a venda, mail e warehouse; somente se as caixas estiverem marcadas".
-- Quem segue (Follow) com a bolsa cheia e a caixa "Sell/Warehouse/Mail items with followed" da etapa marcada nao vai
-- sozinho: grava um pedido em wbot_bolsatime_<nome>.txt ("seq pedSeq fase seguido ocupado"). O seguido (WBOT carregado,
-- bot ligado ou parado) le os arquivos dos membros do time; pedido novo dirigido a ele = vai ao NPC da etapa
-- (WBOT_BolsaIrAgora com escolta): vende/guarda/manda o que for dele e, sem nada, so acompanha; anuncia a ida (campos
-- 15-16 do wbot_luta_) e quem segue com a caixa marcada vai junto (WBOT_FollowBolsa). No NPC espera os membros
-- terminarem (campo ocupado) ate WBOT_BOLSA_ESCOLTA_MAX s. Sem resposta do seguido em WBOT_BOLSA_PEDIDO_ESPERA s, ou
-- com a caixa "with followed" desmarcada, segue como antes: vai sozinho so se a "Use when bag is full" dele estiver
-- ligada.
WBOT_BOLSA_PEDIDO_ESPERA = 30   -- s esperando o seguido responder ao pedido
WBOT_BOLSA_PEDIDO_SEM = 600     -- s sem pedir de novo depois que o seguido nao respondeu
WBOT_BOLSA_ESCOLTA_MIN = 6      -- s no NPC antes de conferir se o time terminou
WBOT_BOLSA_ESCOLTA_MAX = 120    -- s maximos esperando o time no NPC
WBOT_BOLSA_TIME_GRAVA = 1       -- s entre gravacoes do arquivo
WBOT_BOLSA_TIME_VELHO = 6       -- s sem o seq mudar = arquivo parado (WBOT fechado)
WBOT_BOLSATIME_VISTOS = WBOT_BOLSATIME_VISTOS or {}

function WBOT_BolsaTimeArq(nome)
	local limpo = WBOT_NomeArq(nome)
	return WBOT_CFG_DIR .. "wbot_bolsatime_" .. limpo .. ".txt"
end

function WBOT_BolsaTimeGravar(agora, ja)
	if not ja and agora < (WBOT.bolsaTimeProx or 0) then return end
	WBOT.bolsaTimeProx = agora + WBOT_BOLSA_TIME_GRAVA
	local me = WBOT_CfgNome()
	if me == nil or io == nil or io.open == nil then return end
	local P = WBOT.bolsaPedido
	local seguido = "-"
	if WBOT_FollowLigado and WBOT_FollowLigado() and WBOT.follow and WBOT.follow.nome then seguido = WBOT.follow.nome end
	if P then seguido = P.lider end
	WBOT.bolsaTimeSeq = (WBOT.bolsaTimeSeq or 0) + 1
	local ok, f = pcall(io.open, WBOT_BolsaTimeArq(me), "w")
	if ok and f then
		f:write(string.format("%d %d %d %s %d %d\n", WBOT.bolsaTimeSeq, P and P.seq or 0, P and (WBOT_BOLSA_COD[P.fase] or 0) or 0,
			string.gsub(seguido, " ", "_"), (WBOT.bolsa ~= nil or P ~= nil) and 1 or 0, WBOT_BolsaQuero(agora)))
		f:close()
	end
end

-- {pedSeq, fase, seguido, ocupado} do membro, ou nil (sem arquivo ou parado)
function WBOT_BolsaTimeLer(agora, nome)
	if io == nil or io.open == nil then return nil end
	local ls = WBOT_LerLinhas(WBOT_BolsaTimeArq(nome), 1)
	if ls == nil then return nil end
	local _, _, seq, ps, fc, seg, oc, qr = string.find(ls[1] or "", "^(%d+) (%d+) (%d+) (%S+) (%d+) ?(%d*)")
	if seq == nil then return nil end
	local v = WBOT_BOLSATIME_VISTOS[nome]
	if v == nil or v.seq ~= seq then
		v = {seq = seq, quando = agora, ped = v and v.ped}
		WBOT_BOLSATIME_VISTOS[nome] = v
	end
	if agora - v.quando > WBOT_BOLSA_TIME_VELHO then return nil end
	return {tonumber(ps), WBOT_BOLSA_DE_COD[tonumber(fc)], (string.gsub(seg, "_", " ")), oc == "1", qr == "1"}, v
end

function WBOT_BolsaTimeMembros()
	local lst = {}
	if uiTeamGetMemberInfo == nil then return lst end
	for i = 1, 4 do
		local ok, _, _, _, _, _, _, mn = pcall(uiTeamGetMemberInfo, i)
		if ok and mn ~= nil and tostring(mn) ~= "" then table.insert(lst, tostring(mn)) end
	end
	return lst
end

-- quem segue: bolsa cheia com a caixa "with followed" da etapa marcada = pede ao seguido e espera
function WBOT_BolsaPedirTime(agora)
	local P = WBOT.bolsaPedido
	-- v2.251: o lider esta indo ao Reputation Merchant (ou nele): vende la, com ele
	if WBOT_FollowLigado() and WBOT.follow and WBOT.follow.nome then
		local _, a = WBOT_GqRaiz(agora, WBOT.follow.nome)
		-- v2.279: a de guilda e entregue antes: na ida a Guild Demesne ja se sabe que depois passa no Merchant
		local repDepois = false
		if a and (a.fase == 1 or a.fase == 3) then
			local _, minha = WBOT_GqEu(true)
			repDepois = a.prontaR or minha == true
		end
		if a and (a.fase >= 5 or repDepois) then
			WBOT.bolsaPedido = nil
			return true
		end
	end
	if P then
		if agora - P.desde < WBOT_BOLSA_PEDIDO_ESPERA then
			WBOT_Estado(string.format("Bag full: asked %s to go %s with the team (%d s)", P.lider, WBOT_BOLSA_NOMES[P.fase],
				math.floor(WBOT_BOLSA_PEDIDO_ESPERA - (agora - P.desde))))
			return true   -- nao vai sozinho; o tick segue (caca/Follow) enquanto espera
		end
		WBOT.bolsaPedido = nil
		WBOT.bolsaPedidoSemAte = agora + WBOT_BOLSA_PEDIDO_SEM
		WBOT_BolsaTimeGravar(agora, true)
		if WBOT_Log then pcall(WBOT_Log, "BAG team: " .. P.lider .. " did not go " .. WBOT_BOLSA_NOMES[P.fase] .. ": going alone if 'Use when bag is full' is on") end
		return false
	end
	if agora < (WBOT.bolsaPedidoSemAte or 0) or agora < (WBOT.bolsaSemAte or 0) then return false end
	if agora < (WBOT.bolsaPedProx or 0) then return WBOT.bolsaPedUlt == true end   -- entre conferencias: a mesma decisao
	WBOT.bolsaPedProx = agora + WBOT_BOLSA_INTERVALO
	WBOT.bolsaPedUlt = false
	if not (WBOT_FollowLigado and WBOT_FollowLigado()) then return false end
	local algumaCx = WBOT_FollowBolsaLigado("vender") or WBOT_FollowBolsaLigado("banco") or WBOT_FollowBolsaLigado("correio")
	if not algumaCx then return false end
	local F = WBOT.follow
	if F == nil or F.nome == nil or WBOT.followDistT == nil or agora - WBOT.followDistT > 3 then
		-- o Follow ainda nao achou o seguido (acabou de ligar): espera ate 10 s antes de ir sozinho
		WBOT.bolsaPedIni = WBOT.bolsaPedIni or agora
		WBOT.bolsaPedUlt = agora - WBOT.bolsaPedIni < 10
		if WBOT.bolsaPedUlt then WBOT.bolsaPedProx = agora + 1 end
		return WBOT.bolsaPedUlt
	end
	WBOT.bolsaPedIni = nil
	if (WBOT.followDist or 99999) > WBOT_FOLLOW_BOLSA_PERTO then return false end
	if WBOT_BolsaTimeLer(agora, F.nome) == nil then return false end   -- o seguido sem o WBOT: vai sozinho como antes
	local c = WBOT_Posicao()
	if c == nil or WBOT.caveRun or WBOT_EmVoo() or (WBOT_FollowNaCave and WBOT_FollowNaCave(c)) then return false end
	local cheia, lst = WBOT_BolsaPrecisa(agora)
	if not cheia then return false end
	for _, f in ipairs({"vender", "banco", "correio"}) do
		if WBOT_FollowBolsaLigado(f) then
			local itens
			if f == "vender" then itens = WBOT_BolsaParaVender(lst, true)
			elseif f == "banco" then itens = WBOT_BolsaParaBanco(lst, true)
			else itens = WBOT_BolsaParaCorreio(lst, true) end
			if table.getn(itens) > 0 and (f ~= "correio" or WBOT_CorreioNome() ~= "") then
				WBOT.bolsaPedSeq = (WBOT.bolsaPedSeq or 0) + 1
				WBOT.bolsaPedido = {seq = WBOT.bolsaPedSeq, fase = f, lider = F.nome, desde = agora}
				WBOT_BolsaTimeGravar(agora, true)
				WBOT.bolsaPedUlt = true
				if WBOT_Log then pcall(WBOT_Log, string.format("BAG team: bag full, asking %s to go %s with the team (%d item(s))",
					F.nome, WBOT_BOLSA_NOMES[f], table.getn(itens))) end
				return true
			end
		end
	end
	return false
end

-- OnUpdate (bot ligado ou parado): grava o meu arquivo e atende pedidos dos membros que me seguem
function WBOT_BolsaTimeTick(agora)
	WBOT_BolsaTimeGravar(agora)
	if agora < (WBOT.bolsaTimeLerProx or 0) then return end
	WBOT.bolsaTimeLerProx = agora + 1
	local me = WBOT_CfgNome()
	if me == nil then return end
	for _, nome in ipairs(WBOT_BolsaTimeMembros()) do
		local st, v = WBOT_BolsaTimeLer(agora, nome)
		if st and st[1] and st[1] > 0 and st[2] and st[3] == me and v.ped ~= st[1] then
			v.ped = st[1]
			local c = WBOT_Posicao()
			local pode = c ~= nil and (not WBOT.caveRun or (WBOT_BolsaSaiu(agora, WBOT_BOLSA_SAIDA_PEDIDO) and not WBOT_BolsaVendeNoRep(agora))) and not WBOT_EmVoo() and not (WBOT_FollowNaCave and WBOT_FollowNaCave(c))
			if WBOT.bolsa ~= nil then
				if WBOT.bolsa.fase == st[2] or WBOT.bolsa.so == st[2] then
					WBOT.bolsaAnuncio = {((WBOT.bolsaAnuncio and WBOT.bolsaAnuncio[1]) or 0) + 1, WBOT_BOLSA_COD[st[2]]}
					WBOT.bolsa.escolta = WBOT.bolsa.escolta or nome
				end
				if WBOT_Log then pcall(WBOT_Log, "BAG team: " .. nome .. " asked to go " .. WBOT_BOLSA_NOMES[st[2]] .. ", I am already on a bag trip") end
			elseif not pode then
				if WBOT_Log then pcall(WBOT_Log, "BAG team: " .. nome .. " asked to go " .. WBOT_BOLSA_NOMES[st[2]] .. ", but I cannot now (cave/flying)") end
			else
				local okIr = WBOT_BolsaIrAgora(st[2], {escolta = nome})
				if okIr ~= true and WBOT_Log then pcall(WBOT_Log, "BAG team: " .. nome .. " asked to go " .. WBOT_BOLSA_NOMES[st[2]] .. ", no NPC known for it here") end
			end
		end
	end
end

-- algum membro que me segue ainda vendendo/guardando/mandando (ou pedindo)?
function WBOT_BolsaTimeOcupado(agora)
	local me = WBOT_CfgNome()
	for _, nome in ipairs(WBOT_BolsaTimeMembros()) do
		local st = WBOT_BolsaTimeLer(agora, nome)
		local B = WBOT.bolsa
		if st and st[3] == me and (st[4] or (st[5] and B and B.porta)) then return nome end
	end
	return nil
end

function WBOT_BolsaEscoltaEspera(agora, B)
	if B.escoltaIni == nil then B.escoltaIni = agora end
	if agora - B.escoltaIni > (B.porta and WBOT_BOLSA_SAIDA_TIME or WBOT_BOLSA_ESCOLTA_MAX) then return false end
	local quem = WBOT_BolsaTimeOcupado(agora)
	if agora - B.escoltaIni >= WBOT_BOLSA_ESCOLTA_MIN and quem == nil then return false end
	WBOT_Estado("Bag: waiting the team at the NPC" .. (quem and (" (" .. quem .. ")") or ""))
	return true
end
