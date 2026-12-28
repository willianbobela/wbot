-- WBOT modulo 42_viagem: Viagem: teleportes, links de NPC, rotas aprendidas e fixas.
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

function WBOT_RotaNpcTem(c)
	for _, r in ipairs(WBOT_ROTAS_NPC or {}) do if r[1] == c or r[5] == c then return true end end
	for _, r in ipairs(WBOT.rotasAprendidas or {}) do if r[1] == c or r[5] == c then return true end end
	return false
end

-- ===== v1.173: SEGUIR IGUAL EM QUALQUER NPC (pedido do usuario: Janitor of Guild Demesne e todos os NPCs que levam
-- a mapas e caves). O WBOT de quem e seguido grava cada link clicado num dialogo (embrulho WBOT_DialogoLink) em
-- <pasta>/wbot_link_<nome>.txt = "seq<TAB>cena<TAB>x<TAB>y<TAB>id do NPC<TAB>nome do NPC<TAB>link1<TAB>link2...": os links
-- clicados no mesmo NPC em ate WBOT_LINK_JUNTA s (paginas do dialogo). Quem segue, do lado dele:
--   link de viagem (WBOT_LINK_VIAGEM: cave, transporte, teleporte, entrar...) = repete NA HORA;
--   outro link = so se ele "pular" (outro mapa ou mais de WBOT_FOLLOW_PULO) ate WBOT_LINK_ESPERA s depois.
-- Repetir: anda ate onde ele clicou, abre o dialogo do mesmo NPC (interacao pelo tipo, achado pelo nome na lista da
-- area; WBOTI pelo id a cada 3a) e clica os mesmos links na ordem (comparando sem o "npc=<id>"). Pronto quando eu
-- "pulo"; WBOT_LINK_TEMPO s sem pular = desiste. Os teleportes "traffic:Station" continuam pelo caminho da v1.171.
WBOT_LINK_JUNTA = 20
WBOT_LINK_ESPERA = 30
WBOT_LINK_TEMPO = 40
WBOT_LINK_VIAGEM = {"requestintoectype", "requestleaveectype", "traffic", "station", "teleport", "transport", "enter",
	"leave", "goto", "bus", "fly", "demesne", "dungeon", "ectype", "station"}

function WBOT_LinkArq(nome)
	local limpo = string.gsub(tostring(nome), "[^%w]", function(ch) return string.format("_%02x", string.byte(ch)) end)
	return WBOT_CFG_DIR .. "wbot_link_" .. limpo .. ".txt"
end

-- link sem o id do NPC / objeto (muda de um personagem para o outro? nao, mas o "npc=" pode vir em outra ordem)
function WBOT_LinkBase(l)
	l = string.gsub(tostring(l or ""), "&amp;", "&")
	l = string.gsub(l, "^String:", "")
	l = string.gsub(l, "[&?]npc=%d+", "")
	return l
end

function WBOT_LinkViagem(l)
	local ll = string.lower(tostring(l or ""))
	if string.find(ll, "^task:") or string.find(ll, "shop", 1, true) then return false end
	for _, p in ipairs(WBOT_LINK_VIAGEM) do
		if string.find(ll, p, 1, true) then return true end
	end
	return false
end

-- (quem e seguido) guarda o link clicado
-- v2.137: links que quem segue nunca repete (loja, armazem, correio, leilao, quest): sao de cada um; e nada do que o
-- bot clica numa ida da bolsa (vender/guardar/correio) entra no arquivo
WBOT_LINK_NUNCA = {"npc_shop", "shop:", "bank:", "mail:", "auction", "stall", "business"}
-- (os de quest, task:, vao para o arquivo: o "Take leader's quests" do Follow le os cliques TryAccept/TryFinish dele;
-- so nao sao repetidos pelo WBOT_LinkSeguir)
function WBOT_LinkNaoSegue(l, repetir)
	local ll = string.lower(tostring(l or ""))
	if repetir and string.find(ll, "task:", 1, true) then return true end
	for _, p in ipairs(WBOT_LINK_NUNCA) do
		if string.find(ll, p, 1, true) then return true end
	end
	return false
end

function WBOT_LinkGuardar(l)
	if WBOT.bolsa ~= nil or WBOT_LinkNaoSegue(l) then return end   -- v2.137
	if l == "" or io == nil or io.open == nil or WBOT_CFG_DIR == nil then return end
	local nome = uiGetMyInfo and uiGetMyInfo("Role")
	if nome == nil or nome == "" then return end
	local agora = WBOT_Agora()
	local tid, tnome = WBOT_AlvoInfo()
	local cc, x, y = WBOT_Posicao()
	local L = WBOT.meusLinks
	if L == nil or agora - L.t > WBOT_LINK_JUNTA or L.obj ~= (tid or 0) then
		L = {obj = tid or 0, nome = tostring(tnome or ""), cena = cc or 0, x = x or 0, y = y or 0, links = {}}
		WBOT.meusLinks = L
	end
	L.t = agora
	table.insert(L.links, l)
	WBOT.meuLinkSeq = (WBOT.meuLinkSeq or 0) + 1
	local ok, f = pcall(io.open, WBOT_LinkArq(nome), "w")
	if ok and f then
		f:write(string.format("%d\t%d\t%d\t%d\t%d\t%s\t%s\n", WBOT.meuLinkSeq, L.cena, math.floor(L.x), math.floor(L.y), L.obj,
			L.nome, table.concat(L.links, "\t")))
		f:close()
	end
end

-- ===== v1.174: ROTAS POR NPC (para quando o seguido ja esta no outro mapa e nao vi o clique dele)
-- WBOT_ROTAS_NPC = {{de (cena), x, y, "nome do NPC", para (cena), {links}}}: de fabrica (Janitor of Guild Demesne do
-- oficial: 4566 em Stone City com Func guildterrenter, 4567 no mapa da guilda sbp002 com guildterrleave; os links sao
-- os do client.exe) + as aprendidas: qualquer WBOT que clica num NPC e troca de mapa em ate WBOT_ROTA_APRENDE s grava em
-- <pasta>/wbot_rotas.txt ("de TAB x TAB y TAB nome TAB para TAB link1 TAB link2..."), lido por todos.
WBOT_ROTAS_NPC = {
	{1, 244, -477, "Janitor of Guild Demesne", 9, {"guildterrenter:NA?NA=0"}, 4566},
	{9, 336, 101, "Janitor of Guild Demesne", 1, {"guildterrleave:NA?NA=0"}, 4567},
}
WBOT_ROTA_APRENDE = 30

function WBOT_RotasArq() return WBOT_CFG_DIR .. "wbot_rotas.txt" end

function WBOT_RotasLer(agora)
	if agora < (WBOT.rotasLidasAte or 0) and WBOT.rotasAprendidas then return WBOT.rotasAprendidas end
	WBOT.rotasLidasAte = agora + 10
	local t = {}
	if io and io.open and WBOT_CFG_DIR then
		local ok, f = pcall(io.open, WBOT_RotasArq(), "r")
		if ok and f then
			for l in f:lines() do
				local p = {}
				for campo in WBOT_Itera(l .. "\t", "([^\t]*)\t") do table.insert(p, campo) end
				if table.getn(p) >= 6 and tonumber(p[1]) and tonumber(p[5]) then
					local links = {}
					for i = 6, table.getn(p) do if p[i] ~= "" then table.insert(links, p[i]) end end
					table.insert(t, {tonumber(p[1]), tonumber(p[2]), tonumber(p[3]), p[4], tonumber(p[5]), links})
				end
			end
			f:close()
		end
	end
	WBOT.rotasAprendidas = t
	return t
end

function WBOT_RotaAprender(agora, cc)
	local ant = WBOT.rotaCenaAnt
	WBOT.rotaCenaAnt = cc
	if cc == nil or ant == nil or cc == ant then return end
	local L = WBOT.meusLinks
	if L == nil or L.cena ~= ant or agora - (L.t or -999) > WBOT_ROTA_APRENDE or L.nome == "" then return end
	if string.find(table.concat(L.links, " "), "traffic:Station", 1, true) then return end   -- estacoes ja estao na tabela
	for _, r in ipairs(WBOT_RotasLer(agora)) do
		if r[1] == ant and r[5] == cc and r[4] == L.nome then return end   -- ja conhecida
	end
	local ok, f = pcall(io.open, WBOT_RotasArq(), "a")
	if ok and f then
		f:write(string.format("%d\t%d\t%d\t%s\t%d\t%s\n", ant, math.floor(L.x), math.floor(L.y), L.nome, cc, table.concat(L.links, "\t")))
		f:close()
		WBOT.rotasLidasAte = 0
		if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW learned route %d -> %d by %s (%s)", ant, cc, L.nome, table.concat(L.links, " > "))) end
	end
end

-- v1.175: TODAS as passagens por NPC = {de, x, y, nome, para, {links}, tipo do NPC}:
--   WBOT_ROTAS_NPC (Janitor) + entradas de todas as caves (WBOT_CAVES: link "RequestIntoEctype*id=<cena>") + saidas de
--   todas as caves (WBOT_CAVES_SAIDA: "RequestLeaveEctype*", para = mapa da entrada) + as aprendidas (wbot_rotas.txt;
--   tipo achado pelo nome nas fixas ou no WBOT_QROTA_NPC). Link com "*" = os pedacos aparecem nessa ordem.
-- Os teleportes de estacao (inclusive os de dentro das caves: White Parrot, Snake Head Witch...) estao no WBOT_LINHAS.
function WBOT_RotasFixas()
	if WBOT.rotasFixas then return WBOT.rotasFixas end
	local t = {}
	for _, r in ipairs(WBOT_ROTAS_NPC or {}) do table.insert(t, r) end
	for cena, l in pairs(WBOT_CAVES or {}) do
		for _, e in ipairs(l) do
			table.insert(t, {e[4], e[5], e[6], e[3], cena, {"RequestIntoEctype*id=" .. e[1]}, e[2]})
		end
	end
	for cena, l in pairs(WBOT_CAVES_SAIDA or {}) do
		local ent = WBOT_CAVES and WBOT_CAVES[cena] and WBOT_CAVES[cena][1]
		local para = ent and ent[4] or 1
		for _, e in ipairs(l) do
			table.insert(t, {cena, e[3], e[4], e[2], para, {"RequestLeaveEctype"}, e[1]})
		end
	end
	WBOT.rotasFixas = t
	return t
end

-- tipo do NPC pelo nome (e cena): nas passagens fixas ou nos NPCs de quest (WBOT_QROTA_NPC[tipo] = {nome, cena, x, y})
function WBOT_TipoPorNome(nome, cena)
	for _, r in ipairs(WBOT_RotasFixas()) do
		if r[7] and WBOT_NomeIgual(r[4], nome) and (cena == nil or r[1] == cena) then return r[7] end
	end
	for t, n in pairs(WBOT_QROTA_NPC or {}) do
		if WBOT_NomeIgual(n[1], nome) and (cena == nil or n[2] == cena) then return t end
	end
	return nil
end

function WBOT_RotasTodas(agora)
	local t = {}
	for _, r in ipairs(WBOT_RotasFixas()) do table.insert(t, r) end
	for _, r in ipairs(WBOT_RotasLer(agora)) do
		if r[7] == nil then r[7] = WBOT_TipoPorNome(r[4], r[1]) or WBOT_TipoPorNome(r[4]) or false end
		table.insert(t, r)
	end
	return t
end

-- mapa grande (aberto): tem 5+ estacoes e nao e cave
function WBOT_CenaAberta(cn)
	if cn == nil then return false end
	if (WBOT_CAVE_NIVEL and WBOT_CAVE_NIVEL[cn]) or (WBOT_CAVES and WBOT_CAVES[cn]) then return false end
	WBOT.cenaAberta = WBOT.cenaAberta or {}
	if WBOT.cenaAberta[cn] == nil then
		local n = 0
		for _, e in pairs(WBOT_ESTACOES or {}) do if e[1] == cn then n = n + 1 end end
		WBOT.cenaAberta[cn] = n >= 5
	end
	return WBOT.cenaAberta[cn]
end

-- passagem a usar para ir de "de" ate "para": direta; senao, estando num lugar fechado, a saida; senao a entrada
-- de "para" a partir de um mapa aberto (anda/teleporta ate o NPC)
function WBOT_RotaNpcPara(agora, de, para)
	if de == nil or para == nil or de == para then return nil end
	local todas = WBOT_RotasTodas(agora)
	for _, r in ipairs(todas) do
		if r[1] == de and r[5] == para and WBOT_SaidaServe(de, r[7], r[2], r[3]) then return r end   -- v2.242
	end
	if not WBOT_CenaAberta(de) then
		for _, r in ipairs(todas) do
			if r[1] == de and WBOT_CenaAberta(r[5]) and WBOT_SaidaServe(de, r[7], r[2], r[3]) then return r end
		end
	end
	if not WBOT_CenaAberta(para) then
		local melhor
		for _, r in ipairs(todas) do
			if r[5] == para and WBOT_CenaAberta(r[1]) then
				if r[1] == de then return r end
				melhor = melhor or r
			end
		end
		return melhor
	end
	return nil
end

-- link oferecido bate com o passo (com "*": os pedacos em ordem; sem: igual, sem "String:" e "npc=")
-- v1.177: "comando:<nome>?params" -> "comando?params" (o nome do meio vem traduzido no clique, ex. "Cloud Mountain
-- Snake Cave", e como chave de idioma "$L:...$" no texto do dialogo)
function WBOT_LinkSemNome(l)
	local _, _, cmd, par = string.find(l, "^([%w_]+):[^?]*%?(.*)$")
	-- v2.137: so nos links de cave (o meio e o nome traduzido); "npc_shop:sale" e "npc_shop:buy" sao links diferentes
	if cmd and string.find(string.lower(cmd), "ectype", 1, true) then return cmd .. "?" .. par end
	return l
end

function WBOT_LinkBate(spec, l)
	local lb = WBOT_LinkBase(l)
	if not string.find(spec, "*", 1, true) then
		if string.find(spec, "^RequestLeaveEctype$") then return string.find(lb, "^RequestLeaveEctype") ~= nil end
		local sb = WBOT_LinkBase(spec)
		return lb == sb or WBOT_LinkSemNome(lb) == WBOT_LinkSemNome(sb)
	end
	local pos = 1
	for pedaco in WBOT_Itera(spec .. "*", "([^*]*)%*") do
		if pedaco ~= "" then
			local i, j = string.find(lb, pedaco, pos, true)
			if i == nil then return false end
			pos = j + 1
		end
	end
	return true
end

-- (quem segue) le o arquivo de links dele: {seq, cena, x, y, obj, nome, links} ou nil
function WBOT_LinkLer(nome)
	if io == nil or io.open == nil or nome == nil then return nil end
	local ok, f = pcall(io.open, WBOT_LinkArq(nome), "r")
	if not ok or f == nil then return nil end
	local l = f:read("*l")
	f:close()
	if l == nil then return nil end
	local p = {}
	for campo in WBOT_Itera(l .. "\t", "([^\t]*)\t") do table.insert(p, campo) end
	if table.getn(p) < 7 then return nil end
	local r = {seq = tonumber(p[1]), cena = tonumber(p[2]), x = tonumber(p[3]), y = tonumber(p[4]), obj = tonumber(p[5]),
		nome = p[6], links = {}}
	for i = 7, table.getn(p) do if p[i] ~= "" then table.insert(r.links, p[i]) end end
	return r
end

-- (quem segue) confere o arquivo de links dele; liga F.npcV quando e para repetir
function WBOT_LinkSeguir(agora, F, m, c, x, y, dist)
	if agora < (F.linkProx or 0) then return end
	F.linkProx = agora + 0.25
	local r = WBOT_LinkLer(m.nome)
	if r == nil or r.seq == nil then
		if F.linkSeq == nil then F.linkSeq = 0 end
		return
	end
	if F.linkSeq == nil then F.linkSeq = r.seq; return end   -- 1a leitura: pode ser de antes
	if r.seq == F.linkSeq then return end
	F.linkSeq = r.seq
	-- v2.137: na minha ida da bolsa (ou logo depois) nao repito links do seguido
	if WBOT.bolsa ~= nil or agora < (WBOT.bolsaFimT or 0) + 15 then return end
	local lks = {}
	for _, l in ipairs(r.links) do if not WBOT_LinkNaoSegue(l, true) then table.insert(lks, l) end end
	if table.getn(lks) == 0 then return end
	r.links = lks
	-- so o que nao e "traffic:Station" (esse vai pelo F.tele) e com algum link
	local ultimo = r.links[table.getn(r.links)]
	if ultimo == nil or string.find(ultimo, "traffic:Station", 1, true) then return end
	local perto = c == r.cena and math.abs(x - r.x) + math.abs(y - r.y) <= 60
	if not perto or not (agora <= (F.pertoAte or 0) or dist <= WBOT_FOLLOW_JUNTO) then return end
	local viagem = false
	for _, l in ipairs(r.links) do if WBOT_LinkViagem(l) then viagem = true end end
	F.linkPend = {r = r, t = agora, viagem = viagem, pos = {m.c, m.x, m.y}}
	if WBOT_Log then pcall(WBOT_Log, string.format("FOLLOW %s clicked %s at %s: %s", m.nome, table.concat(r.links, " > "),
		r.nome, viagem and "travel link, going too" or "waiting to see if he moves")) end
end

-- comeca a repetir os links dele
function WBOT_LinkComecar(agora, F, motivo)
	local p = F.linkPend
	F.linkPend = nil
	if p == nil or WBOT.bolsa ~= nil then return end   -- v2.137
	F.npcV = {r = p.r, i = 1, ini = agora, cliques = 0}
	F.tele, F.plano, F.ap, F.preso, F.dest = nil, nil, nil, nil, nil
	WBOT_IrFim()
	if WBOT_Log then pcall(WBOT_Log, "FOLLOW repeat " .. table.concat(p.r.links, " > ") .. " at " .. p.r.nome .. " (" .. motivo .. ")") end
end

-- v1.171: clique num link "traffic:Station?from=&to=" (meu ou do bot) = WBOT.meuTele; o WBOT_FollowGravar poe no
-- arquivo e quem me segue vai para a mesma estacao NA HORA (antes esperava eu aparecer no destino, depois do carregamento)
function WBOT_DialogoLink(self, tipo, link)
	local l = tostring(link or "")
	pcall(WBOT_LinkGuardar, l)   -- v1.173: qualquer link (NPC de mapa, cave, guilda...) para quem me segue
	local _, _, de, para = string.find(l, "traffic:Station%?from=(%d+)&to=(%d+)")
	if de then
		WBOT.meuTeleSeq = (WBOT.meuTeleSeq or 0) + 1
		WBOT.meuTele = {tonumber(de), tonumber(para), WBOT_Agora()}
		WBOT.followGravaProx = 0
		pcall(WBOT_FollowGravar, WBOT_Agora())   -- grava ja (o carregamento do mapa vem logo depois)
	end
	local f = WBOT_DIALOGO_ORIG
	if f and f ~= WBOT_DialogoLink then return f(self, tipo, link) end
end

WBOT_EMBRULHOS[WBOT_DialogoLink] = true   -- v1.171

function WBOT_DialogoInstalar()
	local atual = layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink
	if atual ~= nil and atual ~= WBOT_DialogoLink then
		if not WBOT_EhEmbrulho(atual) then WBOT_DIALOGO_ORIG = atual end
		layWorld_frmDialogerEx_edtdialogerTest_OnHyperLink = WBOT_DialogoLink
	end
end
