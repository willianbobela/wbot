-- v2.270: o client usa Lua 5.0: ipairs(t, x) com um 2o valor (funcao que devolve mais de um) nao percorre a lista e da erro.
-- O Lua 5.1 do simulador aceitava, e o bot falhava so no jogo (destravar, v2.266-2.269).
do
	local ip = ipairs
	function ipairs(...)
		if select("#", ...) > 1 then error("Lua 5.0: ipairs with more than one value (use ipairs((f())))", 2) end
		return ip(...)
	end
end
-- v3.25: id de objeto (> 2^24) como chave numerica: no client o pairs pode nao acabar nunca (ver WBOT_TabId, 00_base)
do
	local pr = pairs
	SIM_PAIRS = pr
	function pairs(t)
		for k in pr(t) do
			if type(k) == "number" and (k >= 16777216 or k <= -16777216) then
				SIM_ID_ERRO = "pairs with an object id as key (" .. tostring(k) .. "): use WBOT_TabId/WBOT_IdLista " .. debug.traceback()
				error(SIM_ID_ERRO, 2)
			end
		end
		return pr(t)
	end
end
-- Ambiente falso do client para o simulador (sim.py). PY = objeto Python do personagem.

-- ===== widgets =====
local Widget = {}
Widget.__index = function(t, k)
	local v = rawget(Widget, k)
	if v ~= nil then return v end
	return function() return nil end           -- metodo desconhecido: nao faz nada
end
function Widget.getText(self) return rawget(self, "_texto") end
function Widget.GetText(self) return rawget(self, "_texto") end
function Widget.SetText(self, t) self._texto = t end
function Widget.getChecked(self) return self._marcado == true end
function Widget.SetChecked(self, v) self._marcado = (v == true) end
function Widget.Show(self) self._visivel = true end
function Widget.ShowAndFocus(self) self._visivel = true end
function Widget.Hide(self) self._visivel = false end
function Widget.Enable(self) self._inativo = false end
function Widget.Disable(self) self._inativo = true end
function Widget.getVisible(self) return self._visivel == true end
function Widget.IsVisible(self) return self._visivel == true end
function Widget.Get(self, k) local d = rawget(self, "_dados"); return d and d[k] end
function Widget.Set(self, k, v) local d = rawget(self, "_dados") or {}; rawset(self, "_dados", d); d[k] = v end
function Widget.RegisterScriptEventNotify(self, ev) end
function Widget.getLine(self) return self end

local WIDGETS = {}
function SIM_WIDGET(nome)
	local w = WIDGETS[nome]
	if w == nil then
		w = setmetatable({_nome = nome}, Widget)
		WIDGETS[nome] = w
	end
	return w
end
-- v2.18: janela de loot ("Searching") que o jogo abre ao pegar um objeto do chao: aberta enquanto o Python diz
WIDGETS["frmLootBodyEx"] = setmetatable({_nome = "frmLootBodyEx", _visivel = false,
	getVisible = function(self) return PY.loot_aberto() end}, Widget)
function layWorld_frmLootBodyEx_btPickAll_OnLClick(bt) PY.loot_pegar() end
function SIM_CAMPO(nome, texto) SIM_WIDGET(nome)._texto = texto end
-- nomes dos widgets que o Lua deixou visiveis (Show)
function SIM_VISIVEIS()
	local t = {}
	for n, w in pairs(WIDGETS) do if rawget(w, "_visivel") == true then table.insert(t, n) end end   -- v2.142: rawget (o __index devolve funcao)
	return t
end

local function nomeCurto(caminho)
	local _, _, n = string.find(caminho, "([%w_]+)$")
	return n or caminho
end

SAPI = setmetatable({
	GetChild = function(pai, nome) return SIM_WIDGET(nome) end,
	GetImage = function() return nil end,
	Equal = function(a, b) return a == b end,
	GetParent = function(w) return SIM_WIDGET("frmWBot") end,
}, {__index = function() return function() return nil end end})
function uiGetglobal(caminho) return SIM_WIDGET(nomeCurto(caminho)) end
function uiGetWidgetRect() return 0, 0, 100, 100 end
layWorld = setmetatable({}, {__index = function(t, k) return SIM_WIDGET(k) end})

-- botao da montaria: primeiro atalho da barra 1, tecla W (item 13185)
local btMonta = SIM_WIDGET("btShortcut1")
btMonta._dados = {EV_UI_SHORTCUT_TYPE_KEY = "EV_SHORTCUT_OBJECT_ITEM", EV_UI_SHORTCUT_CLASSID_KEY = 13185,
	EV_UI_SHORTCUT_OBJECTID_KEY = 1, EV_UI_SHORTCUT_OWNER_KEY = "EV_UI_SHORTCUT_OWNER_ITEM"}
-- v2.33: itens de viagem: atalho 2 = tecla J (Stone City Return Charm 1089), atalho 3 = tecla K (Guild Token 4034)
local btUsos = {}
for i, cl in ipairs({1089, 4034}) do
	local b = SIM_WIDGET("btShortcut" .. (i + 1))
	b._dados = {EV_UI_SHORTCUT_TYPE_KEY = "EV_SHORTCUT_OBJECT_ITEM", EV_UI_SHORTCUT_CLASSID_KEY = cl,
		EV_UI_SHORTCUT_OBJECTID_KEY = 10 + i, EV_UI_SHORTCUT_OWNER_KEY = "EV_UI_SHORTCUT_OWNER_ITEM"}
	btUsos[b] = cl
end
local TECLAS = {["Shortcut(16,1)"] = "W", ["Shortcut(16,2)"] = "J", ["Shortcut(16,3)"] = "K"}
function uiHotkeyGetHotkeyName(ev) return TECLAS[ev] end
function uiItemGetBagItemMaskValueByObjectId() return 0 end
function uiSkill_GetMySkillMaskValue() return 0 end
function Shortcut_TemplateShortcutShortcutButton_Process(bt) if bt == btMonta then PY.montar() elseif btUsos[bt] then PY.usar_item(btUsos[bt]) elseif bt == SIM_BT_CURA then PY.curar() elseif bt == SIM_BT_REV then PY.reviver_outro() end end
-- v2.156: tecla 8 da barra principal = Revive Spell da Fay
function SIM_LIGAR_REVIVE()
	SIM_WIDGET("MainBarShortcutGroup1")._visivel = true
	SIM_BT_REV = SIM_WIDGET("btShortcut8")
	SIM_BT_REV._dados = {EV_UI_SHORTCUT_TYPE_KEY = "EV_SHORTCUT_OBJECT_SKILL", EV_UI_SHORTCUT_CLASSID_KEY = 9002}
	Local_Skill_UseSkillDispatcher = {IsProcessing = function() return false end, Target = function() end}
end
-- v2.122: tecla 7 da barra principal = cura da Fay (so nos cenarios que chamam)
function SIM_LIGAR_CURA()
	SIM_WIDGET("MainBarShortcutGroup1")._visivel = true
	SIM_BT_CURA = SIM_WIDGET("btShortcut7")
	SIM_BT_CURA._dados = {EV_UI_SHORTCUT_TYPE_KEY = "EV_SHORTCUT_OBJECT_SKILL", EV_UI_SHORTCUT_CLASSID_KEY = 9001}
	Local_Skill_UseSkillDispatcher = {IsProcessing = function() return false end, Target = function() end}
end

-- ===== jogo =====
function uiGetMyInfo(k) return PY.my_info(k) end
function uiWorldMap_GetSelfCurSceneInfo() return PY.posicao() end
function uiUserGetTargetInfo() return PY.alvo_info() end
function uiUserSetTarget(id) if id and id > 0 then PY.set_alvo(id) end end   -- v2.238: como no jogo, 0 nao solta o alvo
function uiUserGetTargetDistance() return PY.alvo_dist() end
function uiUserIsDead() return PY.morto() end
function uiUserCanRevive() return PY.morto() end   -- v2.140
function uiUserRevive() PY.reviver() end
function uiGetCanReviveTimeLeft() return 0 end
function uiSkill_NormalAttack() PY.atacar() end
EV_UI_SHORTCUT_OBJECTID_MISC_SIT = 1
function uiSkill_MiscAction(n) if n == EV_UI_SHORTCUT_OBJECTID_MISC_SIT then PY.sentar() end end   -- v2.96: X
function uiWorldMap_AutoWalk(c, x, y) PY.andar(c, x, y) end
function uiTaskActiveLocate(c, x, y) PY.andar_ap(c, x, y) end
function uiTeamGetMemberInfo(n) return PY.membro(n) end
function uiTeamInviteByName(n) PY.convidar(n) end
function uiUserHelpFindNpcObjectIdListByTableId(tipo) return PY.npcs_tipo(tipo) end
function uiSendTestEvent(ev)
	if ev == "TargetNearestEnemy" then PY.tab() return end
	-- v2.18: "WBOTER<dx>,<dy>" + "WBOTK" = clique direito em volta do centro da tela (o ajudante le o texto do WBOTE)
	local _, _, dx, dy = string.find(ev, "^WBOTER(%-?%d+),(%-?%d+)$")
	if dx then SIM_ULT_E = {tonumber(dx), tonumber(dy)} return end
	-- v2.96: "WBOTEN<nome>" + "WBOTN" = o ajudante grava wbot_sit_<nome>.txt (sentado ou nao)
	local _, _, nm = string.find(ev, "^WBOTEN(.+)$")
	if nm then SIM_ULT_E = nil SIM_NOME_SIT = nm return end
	if ev == "WBOTN" then if SIM_NOME_SIT then PY.anunciar(SIM_NOME_SIT) end return end
	if string.find(ev, "^WBOTE") then SIM_ULT_E = nil return end
	if ev == "WBOTK" then
		if SIM_ULT_E then local o = SIM_ULT_E; SIM_ULT_E = nil; PY.clique_tela(o[1], o[2]) return end
		PY.aceitar() return
	end
	if ev == "WBOTC" then PY.clique_centro() return end            -- v2.9: clique direito no centro da tela                 -- clique de verdade (Accept da janela da quest)
	if ev == "WBOTL" then PY.sair_time() return end                 -- v2.49
	if ev == "WBOTU" then PY.aceitar_reviver() return end           -- v2.156: aceita o Revive da Fay
	local _, _, evz = string.find(ev, "^WBOTZ(%d+)$")              -- v2.225
	if evz then PY.passar_lider(evz) return end
	if ev == "WBOTYA" then PY.armar("A") return end               -- v2.205
	local _, _, evid = string.find(ev, "^WBOTY(%d*)$")
	if evid then PY.armar(evid) return end
	local _, _, oid = string.find(ev, "^WBOTI(%d+)$")             -- clique no NPC pelo id do objeto
	if oid then PY.falar_obj(tonumber(oid)) end
end
function uiAreaGetNearNpcList() return PY.npcs_perto() end
function uiAreaGetNearNpcInfo(v) return PY.npc_info(v) end
function uiUserHelpInteractiveByClassId(t) PY.falar(t) end
function uiPost(l) PY.post(l) end
function uiTaskFinishTask(q) return PY.finalizar(q) end
function uiTaskAcceptTask(q) PY.aceitar(q) end
function layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink(self, b, link) uiPost(link) end
SIM_OUVINTES = 0   -- v2.249: widgets do tick de cargas antigas (-wbotr) que ainda recebem os eventos
function SIM_EVENTO(ev, args)
	for i = 1, SIM_OUVINTES do WBOT_Bloq_OnEvent(SIM_WIDGET("wtWBotTickVelho" .. i), ev, args) end
	WBOT_Bloq_OnEvent(SIM_WIDGET("wtWBotTick"), ev, args)
end
function uiTaskGetTaskList() return PY.task_list() end
function uiTaskGetTaskInfo(id) return PY.task_info(id) end
function uiTaskCanFinishTask(id) return PY.task_pode_entregar(id) end
function uiTaskIsFinished() return false end
function uiLanString(k) if k == "msg_task_finish_coor" then return "Quest Notify Spot" end return k end
function uiGetUserConfig() return nil end
function uiSetUserConfig() end
function uiClientMsg() end
function uiChatSendChatMessage() end

-- qualquer outra funcao ui*/Local_*/EV_* do jogo: ui* = funcao que devolve nil; EV_* = o proprio nome (constante)
setmetatable(_G, {__index = function(t, k)
	if type(k) == "string" then
		if string.find(k, "^ui") or string.find(k, "^Local_") or string.find(k, "^Shortcut_") then
			return function() return nil end
		end
		if string.find(k, "^EV_") or string.find(k, "^CEV_") then return k end
	end
	return nil
end})

-- erros engolidos pelos pcall do bot ficam registrados
local pcall_orig = pcall
pcall = function(f, ...)
	local r = {pcall_orig(f, ...)}
	if not r[1] then PY.erro(tostring(r[2])) end
	return unpack(r)
end

local TICK = SIM_WIDGET("wtWBotTick")
function SIM_CARREGAR(src, nome)
	local f, e = loadstring(src, nome)
	if not f then error("carga: " .. tostring(e)) end
	f()
	WBOT_FORM_OBJ = SIM_WIDGET("frmWBot")
	local est = WBOT_Estado
	WBOT_Estado = function(t) PY.estado(t); return est(t) end
end
function SIM_TICK(ms)
	layWorld_wtWBotTick_OnUpdate(TICK, ms)
end

-- v2.110: bolsa, venda, armazem e correio do simulador (so nos cenarios que chamam SIM_LIGAR_BOLSA)
function SIM_LIGAR_BOLSA()
	uiItemGetItemBagCount = function() return 1 end
	uiItemGetItemBagInfoByIndex = function(b) return PY.bolsa_dim(b) end
	uiItemGetItemInfoByCoord = function(b, l, c) return PY.bolsa_item(b, l, c) end
	uiItemGetBagItemInfoByObjectId = function(oid) return PY.item_info(oid) end
	uiItemGetItemClassInfoByTableIndex = function(cid) return PY.classe(cid) end
	uiBusinessGetCanSaleItems = function() return PY.pode_vender() end
	uiBusinessGetSaleItems = function() return PY.carrinho() end
	uiBusinessAddSaleItem = function(oid) return PY.por_venda(oid) end
	uiBusinessSale = function(npc) return PY.vender(npc) end
	-- v2.142: loja de compra (pocoes) e pet
	uiBusinessGetNpcShopInfo = function(i, o) return PY.shop_info(i, o) end
	uiBusinessGetItemInfo = function(i, o, t, n) return PY.shop_item(i, o, t, n) end
	uiBusinessAddBuyItem = function(i, o, t, n) return PY.por_compra(i, o, t, n) end
	uiBusinessBuy = function(o) return PY.comprar(o) end
	uiUserGetCurrentCombatPetData = function() return PY.pet_dados() end
	uiBank_GetBankDefaultLineCol = function() return PY.banco_dim() end
	uiBank_GetBankItemInfoByLineCol = function(i, j) return PY.banco_item(i, j) end
	uiBank_ItemPutInDefaultBank = function(oid, i, j, npc) PY.guardar(oid, i, j, npc) end
	uiMailGetList = function() return PY.caixa() end
	uiMailGetItem = function(i) PY.carta_item(i) end
	uiMailDeleteMail = function(i) PY.carta_apagar(i) end
	uiMailCanSendItem = function(oid) return PY.item_info(oid) ~= nil end
	uiMailSendMail = function(t, para, txt, oid, din) PY.mandar_carta(t, para, txt, oid, din) end
	layWorld_frmMailEx_CheckButton_OnLClick = function(i) if i == 1 then PY.mostrar_outbox() end end
	-- v2.120: leilao
	uiAuctionSetSaleItemObjectId = function(oid) return PY.le_item(oid) end
	uiAuctionSetSaleDuration = function(d) return PY.le_dur(d) end
	uiAuctionSetSalePrice = function(i, b) return PY.le_preco(i, b) end
	uiAuctionGetHandlingCharge = function() return PY.le_taxa() end
	uiAuctionSaleItem = function() return PY.le_vender() end
	uiAuctionSetBrowseItemType = function(t, s) PY.le_tipo(t) end
	uiAuctionBrowseItem = function() PY.le_buscar() end
	uiAuctionSetBrowseName = function(n) PY.le_nome(n) end
	uiAuctionGetItemInfo = function() return PY.le_n(), 0, 0 end
	uiAuctionGetBrowseItemInfo = function(i) return PY.le_info(i) end
	uiAuctionGetItemInfoByObjectId = function(oid) return PY.le_obj(oid) end
end

-- v2.142: usar item da bolsa (racao do pet) so nos cenarios que chamam
function SIM_LIGAR_USO()
	Local_Item_UseItemDispatcher = {Use = function(self, oid) PY.usar_oid(oid) end, IsProcessing = function() return false end,
		Target = function() end}
end
