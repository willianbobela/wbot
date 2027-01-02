-- WBOT v3.0: painel de times na tela de login (client oficial). Lua 5.0 (sem #, %, goto). Carregado pelo
-- frm_wbot_contas.xml; desenho em ferramentas/wbot/painel_xml.py (frmWP = painel, frmWPm = caixinha dos outros clients).
--
-- Um client so e o de controle: fica no login com o painel e nunca entra no jogo. Quem abre os clients, digita a senha,
-- escolhe o mundo e o personagem, espera a fila e tenta de novo e o WBOT.bat (ferramentas/inlay/wbot_login.py).
-- Arquivos (pasta ui/):
--   wbot_painel.txt  (WBOT.bat)  conta TAB mundo TAB personagem TAB cartao TAB nivel TAB classe TAB hora
--   wbot_estado.txt  (WBOT.bat, 1 s)  H seq ficha_do_controle servidor_ok abrindo na_fila | E conta pers codigo texto |
--                                     C ficha conta pers codigo texto
--   wbot_times.txt   (painel)    T id nome cor lider | M conta mundo personagem
--   pedidos pelo wbot_lq_<ficha>.txt: p_entrar conta>mundo>pers..., p_cancelar conta... ou *, p_fechar conta...,
--                                     p_denovo, p_controle
-- O quadro de login do jogo fica FORA da tela, nao escondido: os campos dele continuam em uso.

WPAINEL = WPAINEL or {topo = 0, pagT = 0, giro = 1, busca = "", classe = 1, nivel = 1, semTime = false, sel = nil, time = 1,
	fechadas = {}, est = {}, eu = nil, lista = {}, times = {}, cache = {}, t = 0}
WPAINEL.modo, WPAINEL.jan, WPAINEL.posP, WPAINEL.posM, WPAINEL.avisouFora, WPAINEL.atual, WPAINEL.sujo = nil, nil, nil, nil, nil, nil, true   -- v3.6: carregado de novo
WPAINEL.cache = {}      -- v3.29: o XML reaplicado muda o que esta a vista
if WCONTA then WCONTA.painelRuim, WCONTA.erroN = nil, 0 end
WPAINEL_FORA = -3000
WPAINEL_RODA = 3          -- linhas por giro da roda
WPAINEL_LINHAS, WPAINEL_CARTOES, WPAINEL_VAGAS = 11, 2, 5
WPAINEL_CLASSES = {{nil, "All classes"}, {"fada", "Fairy"}, {"mago", "Wizard"}, {"monge", "Monk"}, {"assassino", "Assassin"}, {"tamer", "Tamer"}}
WPAINEL_NIVEIS = {{0, 999, "All levels"}, {1, 29, "Lv 1-29"}, {30, 49, "Lv 30-49"}, {50, 69, "Lv 50-69"}, {70, 999, "Lv 70+"}}
WPAINEL_COR = {jogo = "g", fila = "y", entrando = "y", abrindo = "y", caiu = "r", erro = "r", cancelado = "z", fora = "z"}
WPAINEL_BAT = 20         -- s sem o wbot_estado.txt andar = WBOT.bat fechado (PC ocupado: ja parou 6 s com ele aberto)

-- ================================================================================================= utilidades
function WPAINEL_F() return WCONTA.self and SAPI.GetChild(WCONTA.self, "frmWP") end

function WPAINEL_W(nome, pai)
	local c = WPAINEL.cache
	if c.dono ~= WCONTA.self then c = {dono = WCONTA.self}; WPAINEL.cache = c end
	if c[nome] == nil then
		local f = pai or WPAINEL_F()
		c[nome] = {w = f and SAPI.GetChild(f, nome)}
	end
	return c[nome]
end

function WPAINEL_T(nome, txt, pai)            -- texto (so quando muda)
	local c = WPAINEL_W(nome, pai)
	txt = txt or ""
	if c.w and c.t ~= txt then c.t = txt; WCONTA_PorTexto(c.w, txt) end
end

function WPAINEL_V(nome, sim, pai)            -- mostra / esconde (so quando muda)
	local c = WPAINEL_W(nome, pai)
	sim = sim and true or false
	if c.w and c.v ~= sim then
		c.v = sim
		pcall(function() if sim then c.w:Show() else c.w:Hide() end end)
	end
end

function WPAINEL_TV(nome, txt, pai) WPAINEL_V(nome, txt ~= nil and txt ~= "", pai); WPAINEL_T(nome, txt or "", pai) end

function WPAINEL_Img(nome, ic, botao)
	local c = WPAINEL_W(nome)
	ic = ic or ""
	if c.w == nil or c.i == ic then return end
	c.i = ic
	local im = 0
	if ic ~= "" then
		local ok, v = pcall(SAPI.GetImage, ic)
		if ok and v then im = v end
	end
	pcall(function() if botao then c.w:SetNormalImage(im) else c.w:SetBackgroundImage(im) end end)
end

-- situacao colorida: 4 rotulos no mesmo lugar, um por cor
function WPAINEL_Sit(nome, cod, txt)
	local cor = txt and txt ~= "" and (WPAINEL_COR[cod or ""] or "z") or nil
	for _, s in ipairs({"g", "y", "r", "z"}) do
		WPAINEL_V(nome .. s, s == cor)
		if s == cor then WPAINEL_T(nome .. s, txt) end
	end
end

function WPAINEL_Aviso(txt, s)
	WPAINEL.aviso, WPAINEL.avisoAte = txt, WPAINEL.t + (s or 6)
	WPAINEL.sujo = true
end

function WPAINEL_Min(s) return string.lower(s or "") end
-- v3.8 (pedido do usuario): separar por mundo. Chave = o nome sem "(NEW)" (White Horse [NEW] = White Horse)
function WPAINEL_MK(w)
	w = string.gsub(tostring(w or ""), "%s*[%[%(]%s*[Nn][Ee][Ww]%s*[%]%)]", "")
	return (string.gsub(w, "[^%w]", "_"))
end
-- v3.10: conta nova = personagem sem nome ("" aqui, "?" no wbot_times.txt): entra com o que houver na conta
-- v3.21 (pedido do usuario): o nome das contas comeca sempre escondido; so o botao "Show accounts" / "Show account" mostra
-- (vale para a lista, o meio, os times e os avisos). Nada e gravado: abrir o jogo ou atualizar o painel esconde de novo
WPAINEL.verConta = false
function WPAINEL_ContaTxt(conta)
	if WPAINEL.verConta then return tostring(conta) end
	local n, ja = 0, {}
	for _, p in ipairs(WPAINEL.lista or {}) do
		local k = WPAINEL_Min(p.conta)
		if not ja[k] then
			ja[k], n = true, n + 1
			if k == WPAINEL_Min(conta) then return "Account " .. n end
		end
	end
	return "Hidden account"
end
function WPAINEL_NomeDe(p) return (p.nome or "") ~= "" and p.nome or (WPAINEL_ContaTxt(p.conta) .. " (new)") end
function WPAINEL_Chave(p) if (p.nome or "") == "" then return WPAINEL_Min(p.conta) .. "//" end return WPAINEL_Min(p.conta) .. "/" .. WPAINEL_MK(p.mundo) .. "/" .. (p.nome or "") end
-- nome do personagem nos arquivos do WBOT (00_base, WBOT_NomeArq / WBOT_MundoSufixo)
function WPAINEL_NomeArq(nome, mundo)
	return string.gsub(nome, "[^%w_%-]", "_") .. ((mundo and mundo ~= "") and ("@" .. WPAINEL_MK(mundo)) or "")
end

-- mundos da lista: {{k = chave, nome, n = personagens, hora = o mais recente}}
function WPAINEL_Mundos()
	local r, por = {}, {}
	for _, p in ipairs(WPAINEL.lista) do
		if p.nome ~= "" and p.mundo ~= "" then
			local k = WPAINEL_MK(p.mundo)
			if por[k] == nil then por[k] = {k = k, nome = p.mundo, n = 0, hora = 0}; table.insert(r, por[k]) end
			por[k].n = por[k].n + 1
			if string.len(p.mundo) > string.len(por[k].nome) and not string.find(p.mundo, "[%[%(]") then por[k].nome = p.mundo end
			por[k].hora = math.max(por[k].hora, p.hora or 0)
		end
	end
	table.sort(r, function(a, b) return a.nome < b.nome end)
	return r
end

-- mundo mostrado (nil = todos). Nunca escolhido: o do personagem visto por ultimo
function WPAINEL_Mundo()
	local ms = WPAINEL_Mundos()
	if table.getn(ms) < 2 or WCONTA.pmundo == "*" then return nil end
	local m
	for _, x in ipairs(ms) do
		if x.k == WCONTA.pmundo then return x.k, x end
		if m == nil or x.hora > m.hora then m = x end
	end
	return m.k, m
end

function WPAINEL_MundoPasso(d)
	local ms, k = WPAINEL_Mundos(), WPAINEL_Mundo()
	local n, i = table.getn(ms), 0
	if n < 2 then return WPAINEL_Aviso("All your characters are on the same world") end
	for j, x in ipairs(ms) do if x.k == k then i = j end end
	i = math.mod(i + d + n + 1, n + 1)
	WCONTA.pmundo = (i == 0) and "*" or ms[i].k
	WCONTA_GravarCfg()
	WPAINEL.topo, WPAINEL.pagT = 0, 0
	local v = WPAINEL_Vis()
	WPAINEL.time = v[1] or 0
	k = WPAINEL_Mundo()
	if k and WPAINEL.sel and WPAINEL_MK(WPAINEL.sel.mundo) ~= k then WPAINEL.sel = nil end
	WPAINEL_Desenhar()
end

-- mundo do time = o dos membros (time vazio: nil, aparece em todos)
function WPAINEL_MundoTime(T)
	for _, m in ipairs(T.m) do if (m.mundo or "") ~= "" then return WPAINEL_MK(m.mundo), m.mundo end end
	return nil
end

-- posicoes (em WPAINEL.times) dos times do mundo mostrado
function WPAINEL_Vis()
	local r, k = {}, WPAINEL_Mundo()
	for i, T in ipairs(WPAINEL.times) do
		local tk = WPAINEL_MundoTime(T)
		if k == nil or tk == nil or tk == k then table.insert(r, i) end
	end
	return r
end
function WPAINEL_TimesVis()
	local r = {}
	for _, i in ipairs(WPAINEL_Vis()) do table.insert(r, WPAINEL.times[i]) end
	return r
end
function WPAINEL_Ic(chave) return WCARTAO_CLASSE and WCARTAO_CLASSE[chave or ""] or nil end

function WPAINEL_Cartao()
	if WCARTAO_Ler == nil then
		WLOGIN_DIR = WLOGIN_DIR or WCONTA_DIR
		pcall(dofile, (WCONTA_DIR or "ui/") .. "frm_wbot_cartao.lua")
	end
end

-- ================================================================================================= dados
function WPAINEL_LerLista()
	WPAINEL_Cartao()
	local fora, l, tem = {}, {}, {}
	for _, n in ipairs(WCONTA_Linhas("wbot_contas_ocultas.txt")) do fora[WPAINEL_Min(n)] = true end
	for _, x in ipairs(WCONTA_Linhas("wbot_painel.txt")) do
		local p = WCONTA_Campos(x)
		local k = WPAINEL_Min(p[1])
		if k ~= "" and not fora[k] then
			tem[k] = true
			table.insert(l, {conta = p[1], mundo = p[2] or "", nome = p[3] or "", arq = p[4] or "", nivel = tonumber(p[5] or ""),
				classe = p[6], hora = tonumber(p[7] or ""), av = p[8]})
		end
	end
	for _, n in ipairs(WCONTA.lista) do       -- conta posta pelo "+ Account" que ainda nao entrou
		if not tem[WPAINEL_Min(n)] then table.insert(l, {conta = n, mundo = "", nome = "", arq = ""}) end
	end
	for i, p in ipairs(l) do p.i = i end
	table.sort(l, function(a, b)
		local x, y = WPAINEL_Min(a.conta), WPAINEL_Min(b.conta)
		if x == y then return a.i < b.i end
		return x < y
	end)
	WPAINEL.lista = l
end

-- mundo para entrar com a conta nova: o do time, o mostrado no painel, o do "Open in:" ou o que tem mais personagens
function WPAINEL_MundoNovo(T)
	local _, tn = nil, nil
	if T then _, tn = WPAINEL_MundoTime(T) end
	if tn then return tn end
	local _, m = WPAINEL_Mundo()
	if m == nil and (WCONTA.mundo or "") ~= "" then return WCONTA.mundo end
	for _, x in ipairs(m and {} or WPAINEL_Mundos()) do if m == nil or x.n > m.n then m = x end end
	if m == nil then return "" end
	for _, p in ipairs(WPAINEL.lista) do      -- com o "(NEW)", como na lista do jogo
		if p.nome ~= "" and WPAINEL_MK(p.mundo) == m.k then return p.mundo end
	end
	return m.nome
end

-- o personagem da conta nova apareceu: poe o nome dele no lugar vazio dos times
function WPAINEL_Preencher()
	local mudou = false
	for _, T in ipairs(WPAINEL.times) do
		for _, m in ipairs(T.m) do
			if m.nome == "" then
				local e = WPAINEL.est[WPAINEL_Min(m.conta)]
				local nome, mundo
				if e and e.cod == "jogo" and e.pers ~= "" then nome, mundo = e.pers, e.mundo end
				for _, p in ipairs(WPAINEL.lista) do
					if nome == nil and p.nome ~= "" and WPAINEL_Min(p.conta) == WPAINEL_Min(m.conta)
							and (m.mundo == "" or WPAINEL_MK(p.mundo) == WPAINEL_MK(m.mundo)) then nome, mundo = p.nome, p.mundo end
				end
				if nome then
					m.nome = nome
					if (mundo or "") ~= "" then m.mundo = mundo end
					if (T.lider or "") == "" then T.lider = nome end
					mudou = true
					WCONTA_Log("teams panel: " .. T.nome .. ": new character " .. nome)
				end
			end
		end
	end
	if WPAINEL.sel and WPAINEL.sel.nome == "" then
		for _, p in ipairs(WPAINEL.lista) do
			if WPAINEL.sel.nome == "" and p.nome ~= "" and WPAINEL_Min(p.conta) == WPAINEL_Min(WPAINEL.sel.conta) then WPAINEL.sel = p end
		end
	end
	if mudou then WPAINEL_GravarTimes() end
end

function WPAINEL_Achar(conta, mundo, nome)
	for _, p in ipairs(WPAINEL.lista) do
		if WPAINEL_Min(p.conta) == WPAINEL_Min(conta) and p.nome == nome and WPAINEL_MK(p.mundo) == WPAINEL_MK(mundo) then return p end
	end
	return {conta = conta, mundo = mundo, nome = nome, arq = ""}
end

function WPAINEL_LerTimes()
	local r = {}
	for _, x in ipairs(WCONTA_Linhas("wbot_times.txt")) do
		local p = WCONTA_Campos(x)
		if p[1] == "T" and p[2] then
			table.insert(r, {id = p[2], nome = p[3] or "", cor = p[4] or "", lider = p[5] or "", acao = p[6] or "", liderT = p[7] or "", m = {}, rot = {}})
		elseif p[1] == "R" and p[2] ~= "" and table.getn(r) > 0 then
			table.insert(r[table.getn(r)].rot, {k = p[2], n = tonumber(p[3] or "") or 1})
		elseif p[1] == "M" and p[4] and table.getn(r) > 0 then
			table.insert(r[table.getn(r)].m, {conta = p[2], mundo = p[3], nome = (p[4] ~= "?") and p[4] or ""})
		end
	end
	WPAINEL.times = r
end

-- v3.23 (usuario: "formei um novo time e esta abrindo em outros numeros"): numero de cada time {id = n}, igual ao da barra do
-- Windows (Contas.numeros, wbot_login.py): "TEAM 17" e sempre 17; os de outro nome, a posicao ou o proximo livre
function WPAINEL_Numeros()
	local N, usados = {}, {}
	for _, T in ipairs(WPAINEL.times) do
		local _, _, x = string.find(T.nome, "^TEAM (%d+)$")
		x = tonumber(x or "")
		if x and x > 0 and x < 1000 and not usados[x] then N[T.id], usados[x] = x, true end
	end
	for i, T in ipairs(WPAINEL.times) do
		if N[T.id] == nil then
			local n = i
			while usados[n] do n = n + 1 end
			N[T.id], usados[n] = n, true
		end
	end
	return N
end

function WPAINEL_TemNoTime(T, p)
	for _, m in ipairs(T.m) do if WPAINEL_Chave(m) == WPAINEL_Chave(p) then return true end end
	return false
end

-- time em que o personagem vale agora: o ultimo ABERTO no painel com ele dentro; sem clique nenhum, o 1o com mais alguem.
-- nil = Enter alone ou sem time
function WPAINEL_TimeDe(p)
	if p == nil or (p.nome or "") == "" then return nil end
	local id = WPAINEL.ativo and WPAINEL.ativo[WPAINEL_MK(p.mundo or "") .. "|" .. p.nome]
	if id == "-" then return nil end
	local um
	for _, T in ipairs(WPAINEL.times) do
		if WPAINEL_TemNoTime(T, p) then
			if T.id == id then return T end
			if um == nil and table.getn(T.m) > 1 then um = T end
		end
	end
	return um
end

-- o outro time em que ele esta jogando / entrando (nil = e neste mesmo, ou em nenhum)
function WPAINEL_NoutroTime(T, m)
	local cod = WPAINEL_Situacao(m)
	if cod ~= "jogo" and not WPAINEL_Tentando(cod) then return nil end
	local o = WPAINEL_TimeDe(m)
	return o and o.id ~= T.id and o or nil
end

function WPAINEL_LerAtivo()
	local r = {}
	for _, x in ipairs(WCONTA_Linhas("wbot_time_ativo.txt")) do
		local p = WCONTA_Campos(x)
		if p[3] and p[2] ~= "" then r[WPAINEL_MK(p[1]) .. "|" .. p[2]] = p[3] end
	end
	WPAINEL.ativo = r
end

function WPAINEL_GravarTimes()
	local l = {}
	for i, T in ipairs(WPAINEL.times) do
		table.insert(l, "T\t" .. T.id .. "\t" .. T.nome .. "\t" .. i .. "\t" .. (T.lider or "") .. "\t" .. ((T.acao == "nada" or T.acao == "volta" or T.acao == "parado") and T.acao or "segue") .. "\t" .. (T.liderT or ""))   -- liderT (v3.18): hora em que o lider foi escolhido aqui
		for _, m in ipairs(T.m) do table.insert(l, "M\t" .. m.conta .. "\t" .. m.mundo .. "\t" .. (m.nome ~= "" and m.nome or "?")) end
		for _, r in ipairs(T.rot or {}) do table.insert(l, "R\t" .. r.k .. "\t" .. r.n) end
	end
	if not WCONTA_Gravar("wbot_times.txt", l) then WPAINEL_Aviso("Could not save the teams (wbot_times.txt)", 10) end
	WPAINEL.sujo = true
end

function WPAINEL_LerEstado()
	local H, E, C = nil, {}, {}
	for _, x in ipairs(WCONTA_Linhas("wbot_estado.txt")) do
		local p = WCONTA_Campos(x)
		if p[1] == "H" then H = {seq = p[2], ctl = p[3] or "", ok = p[4] ~= "0", abrindo = tonumber(p[5] or "") or 0, fila = tonumber(p[6] or "") or 0}
		elseif p[1] == "E" and p[2] then E[WPAINEL_Min(p[2])] = {pers = p[3] or "", cod = p[4], txt = p[5] or "", mundo = p[6] or ""}
		elseif p[1] == "C" and p[2] == WCONTA.ficha then C = {conta = p[3] or "", pers = p[4] or "", cod = p[5], txt = p[6] or ""} end
	end
	if H == nil then return end                -- lido no meio da gravacao: fica o anterior
	WPAINEL_LerAtivo()
	if H.seq ~= WPAINEL.seq then
		if WPAINEL.seq ~= nil then WPAINEL.vivoT = WPAINEL.t end      -- a 1a leitura pode ser de um arquivo velho
		WPAINEL.seq = H.seq
	end
	WPAINEL.H, WPAINEL.est, WPAINEL.eu = H, E, C
	WPAINEL.sujo = true
end

function WPAINEL_BatVivo() return WPAINEL.vivoT ~= nil and WPAINEL.t - WPAINEL.vivoT < WPAINEL_BAT end

-- situacao de um personagem: codigo, texto
function WPAINEL_Situacao(p)
	local e = WPAINEL.est[WPAINEL_Min(p.conta)]
	if e == nil then return "fora", "offline" end
	if e.pers ~= "" and p.nome ~= "" and e.pers ~= p.nome then return "fora", (e.cod == "jogo") and ("in: " .. e.pers) or "offline" end
	-- a mesma conta pode ter o mesmo nome noutro mundo
	if (e.mundo or "") ~= "" and (p.mundo or "") ~= "" and WPAINEL_MK(e.mundo) ~= WPAINEL_MK(p.mundo) then
		return "fora", (e.cod == "jogo") and ("in: " .. e.mundo) or "offline"
	end
	return e.cod, e.txt
end

function WPAINEL_Tentando(cod) return cod == "abrindo" or cod == "entrando" or cod == "fila" end

function WPAINEL_NumTimes(p)
	local s
	local N = WPAINEL_Numeros()
	local cod = WPAINEL_Situacao(p)
	local meu = (cod == "jogo" or WPAINEL_Tentando(cod)) and WPAINEL_TimeDe(p)
	if meu then return "T" .. N[meu.id] end           -- entrou: so o time em que esta
	for _, T in ipairs(WPAINEL.times) do
		if WPAINEL_TemNoTime(T, p) then s = (s and s .. " " or "") .. "T" .. N[T.id] end
	end
	return s
end

-- v3.4: aviso do cartao ("livres,total,vida,mana,gearOk,gearTotal,dia"): texto e cor, ou nil. grave = so bolsa e pocao
function WPAINEL_AvisoDe(p, grave)
	if p == nil or p.av == nil or p.av == "" then return nil end
	local _, _, livres, _, vida, _, ok, tot = string.find(p.av, "^(-?%d+),(-?%d+),(-?%d+),(-?%d+),(-?%d+),(-?%d+)")
	if livres == "0" then return "bag full", "erro" end
	if vida == "0" then return "no HP potion", "erro" end
	if not grave and tonumber(tot or "") and tonumber(tot) > 0 and tonumber(ok) < tonumber(tot) - 2 then return "gear " .. ok .. "/" .. tot, "fila" end
	return nil
end

-- linhas da esquerda: {cab = conta, n} ou {p = personagem}
function WPAINEL_Linhas()
	local r, atual, total, contas = {}, nil, 0, 0
	local q = WPAINEL_Min(WPAINEL.busca)
	local cl, nv = WPAINEL_CLASSES[WPAINEL.classe][1], WPAINEL_NIVEIS[WPAINEL.nivel]
	local mk = WPAINEL_Mundo()
	local varios = mk == nil and table.getn(WPAINEL_Mundos()) > 1
	local filtro = cl ~= nil or WPAINEL.nivel > 1 or WPAINEL.semTime
	for _, p in ipairs(WPAINEL.lista) do
		local serve = q == "" or string.find(WPAINEL_Min(p.nome), q, 1, true) or string.find(WPAINEL_Min(p.conta), q, 1, true)
		if p.nome == "" then serve = serve and not filtro
		else
			if mk and WPAINEL_MK(p.mundo) ~= mk then serve = false end
			if cl and p.classe ~= cl then serve = false end
			if WPAINEL.nivel > 1 and (p.nivel == nil or p.nivel < nv[1] or p.nivel > nv[2]) then serve = false end
			if WPAINEL.semTime and WPAINEL_NumTimes(p) then serve = false end
		end
		if serve then
			local k = WPAINEL_Min(p.conta) .. (varios and ("/" .. WPAINEL_MK(p.mundo)) or "")
			if atual == nil or atual.k ~= k then
				atual = {cab = p.conta, mundo = varios and p.mundo or "", k = k, n = 0, fechada = WPAINEL.fechadas[k] and q == ""}
				contas = contas + 1
				table.insert(r, atual)
			end
			if p.nome ~= "" then atual.n, total = atual.n + 1, total + 1 end
			if not atual.fechada then table.insert(r, {p = p}) end      -- v3.10: conta nova tem a linha dela
		end
	end
	return r, contas, total
end

-- ================================================================================================= esquerda
function WPAINEL_Limpar()
	WCONTA_PorTexto(WPAINEL_W("ebWPq").w, "")
	WPAINEL.busca, WPAINEL.classe, WPAINEL.nivel, WPAINEL.semTime, WPAINEL.topo = "", 1, 1, false, 0
	WPAINEL_Desenhar()
end

function WPAINEL_Filtro(qual, d)
	if qual == "time" then WPAINEL.semTime = not WPAINEL.semTime
	else
		local n = table.getn((qual == "classe") and WPAINEL_CLASSES or WPAINEL_NIVEIS)
		WPAINEL[qual] = math.mod(WPAINEL[qual] - 1 + d + n, n) + 1
	end
	WPAINEL.topo = 0
	WPAINEL_Desenhar()
end

-- v3.2: rolagem da lista: barra do jogo (sbWPl) e roda do mouse. WPAINEL.topo = linhas escondidas em cima
function WPAINEL_Rolar(d)
	local t = WPAINEL.topo
	WPAINEL.topo = math.max(0, math.min(t + d, WPAINEL.topoMax or 0))
	if WPAINEL.topo ~= t then WPAINEL_Desenhar() end
end

function WPAINEL_Roda(delta)
	delta = tonumber(delta) or 0
	if delta == 0 or WPAINEL.jan then return end
	local f = WPAINEL_F()
	local ok, mx = pcall(uiGetMousePosition)
	local x = f and uiGetWidgetRect(f)
	if ok and mx and x and mx - x > 570 then       -- cursor em cima dos times
		WPAINEL_PagTimes(delta > 0 and -1 or 1)
	else WPAINEL_Rolar(delta > 0 and -WPAINEL_RODA or WPAINEL_RODA) end
end

-- a barra foi arrastada / clicada
function WPAINEL_Barrinha()
	if WPAINEL.sbMexendo then return end
	local sb = WPAINEL_W("sbWPl").w
	if sb == nil then return end
	local ok, v = pcall(function() return sb:getValue() end)
	v = ok and tonumber(v)
	if v and v ~= WPAINEL.sbV then
		WPAINEL.sbV = v
		WPAINEL.topo = math.max(0, math.min(math.floor(v + 0.5), WPAINEL.topoMax or 0))
		WPAINEL_Desenhar()
	end
end

function WPAINEL_PorBarra(max)
	local sb = WPAINEL_W("sbWPl").w
	WPAINEL.topoMax = max
	local c = max .. "/" .. WPAINEL.topo
	if sb == nil or WPAINEL.sbC == c then return end
	WPAINEL.sbC, WPAINEL.sbMexendo = c, true
	pcall(function()
		sb:SetStep(1)
		sb:SetData(0, max, WPAINEL.topo, 1)
		sb:SetValuePerPage(WPAINEL_LINHAS - 1)
		WPAINEL.sbV = tonumber(sb:getValue())
	end)
	WPAINEL.sbMexendo = nil
	WPAINEL_V("sbWPl", max > 0)
end

function WPAINEL_Linha(i)
	local l = WPAINEL.vis and WPAINEL.vis[i]
	if l == nil then return end
	if l.cab then
		if l.n == 0 then WPAINEL_Selecionar({conta = l.cab, mundo = "", nome = "", arq = ""})
		else WPAINEL.fechadas[l.k] = not WPAINEL.fechadas[l.k] or nil end
	else WPAINEL_Selecionar(l.p) end
	WPAINEL_Desenhar()
end

function WPAINEL_Selecionar(p) WPAINEL.sel = p; WPAINEL.sujo = true end

-- "+": poe o personagem no time escolhido
function WPAINEL_Mais(i)
	local p = WPAINEL.sel
	if i then p = WPAINEL.vis and WPAINEL.vis[i] and WPAINEL.vis[i].p end
	if p == nil then return WPAINEL_Aviso("Select a character first") end
	local nome = WPAINEL_NomeDe(p)
	local T = WPAINEL.times[WPAINEL.time]
	local visivel = false
	for _, x in ipairs(WPAINEL_Vis()) do if x == WPAINEL.time then visivel = true end end
	if T == nil or not visivel then WPAINEL_TimeNovo(); T = WPAINEL.times[WPAINEL.time] end
	local tk, tn = WPAINEL_MundoTime(T)
	local mundo = (p.mundo or "") ~= "" and p.mundo or WPAINEL_MundoNovo(T)
	if tk and tk ~= WPAINEL_MK(mundo) then
		return WPAINEL_Aviso(nome .. " is on " .. p.mundo .. ", " .. T.nome .. " is on " .. tn .. ": pick another team", 8)
	end
	for _, m in ipairs(T.m) do
		if WPAINEL_Chave(m) == WPAINEL_Chave(p) then return WPAINEL_Aviso(nome .. " is already in " .. T.nome) end
		if WPAINEL_Min(m.conta) == WPAINEL_Min(p.conta) then
			return WPAINEL_Aviso(nome .. " and " .. WPAINEL_NomeDe(m) .. " are on the same account: only one can enter", 8)
		end
	end
	if table.getn(T.m) >= WPAINEL_VAGAS then return WPAINEL_Aviso(T.nome .. " is full (5)") end
	table.insert(T.m, {conta = p.conta, mundo = mundo, nome = p.nome})
	if T.lider == "" then T.lider = p.nome end
	WPAINEL_GravarTimes()
	WPAINEL_Aviso(nome .. " put in " .. T.nome)
	WPAINEL_Desenhar()
end

-- ================================================================================================= meio
function WPAINEL_Girar(d)
	WPAINEL.giro = d
	local mv = WPAINEL_W("mvWP").w
	if mv == nil then return end
	pcall(function()
		mv:StopTurnModel()
		if d ~= 0 then
			mv:StartTurnModel()
			mv:SetTurnSpeed(0, 0, 0.02 * d)
		end
	end)
end

function WPAINEL_DicaItem(self, n)
	local it = WPAINEL.D and WPAINEL.D.itens[n]
	self:SetHintText(((WCARTAO_PECA and WCARTAO_PECA[n]) or "") .. ": " .. (it and it.nome or "empty"))
end

function WPAINEL_VerConta() WPAINEL.verConta = not WPAINEL.verConta; WPAINEL.meioDe = nil; WPAINEL_Desenhar() end

function WPAINEL_Meio()
	local p = WPAINEL.sel
	WPAINEL_T("lbWPmc", p and ("Account: " .. (WPAINEL.verConta and p.conta or "hidden")) or "")
	WPAINEL_T("btWPmc", WPAINEL.verConta and "Hide account" or "Show account")
	WPAINEL_T("btWPvc", WPAINEL.verConta and "Hide accounts" or "Show accounts")
	local T = WPAINEL.times[WPAINEL.time]
	WPAINEL_T("btWPeb", T and ("Put in " .. string.sub(T.nome, 1, 12)) or "Put in new team")
	local cod, txt = nil, nil
	if p then cod, txt = WPAINEL_Situacao(p) end
	WPAINEL_Sit("lbWPvs", cod, txt)
	WPAINEL_T("btWPea", WPAINEL_Tentando(cod) and "Cancel login" or (cod == "jogo" and "Reload bot" or "Enter alone"))
	local ch = p and (WPAINEL_Chave(p) .. "|" .. tostring(p.hora)) or "-"
	if WPAINEL.meioDe == ch then return end
	WPAINEL.meioDe = ch
	WPAINEL_Cartao()
	local D = p and WCARTAO_Ler and WCARTAO_Ler(p.arq) or nil
	WPAINEL.D = D
	WPAINEL_T("lbWPmn", p and ((p.nome ~= "") and p.nome or WPAINEL_ContaTxt(p.conta)) or "Select a character")
	WPAINEL_T("lbWPmk", D and ("Lv " .. tostring(D.nivel or "?") .. "  " .. tostring(D.classe or "") .. "  -  " .. (p.mundo or "")) or (p and p.mundo or ""))
	for n = 0, 12 do WPAINEL_Img("btWPi" .. n, D and D.itens[n] and D.itens[n].icone, true) end
	local mv = WPAINEL_W("mvWP").w
	local tem = D ~= nil and table.getn(D.m3d) > 0 and mv ~= nil
	WPAINEL_V("mvWP", tem)
	WPAINEL_TV("lbWPmv", (not tem and p) and "Play once with WBOT" or "")
	WPAINEL_T("lbWPv1", D and ((D.lugar and D.lugar.nome or "?") .. " (" .. tostring(D.lugar and D.lugar.x or "?") .. ", " .. tostring(D.lugar and D.lugar.y or "?") .. ")") or "")
	WPAINEL_T("lbWPv2", D and WCARTAO_Ha(D.hora) or (p and "Never seen with WBOT" or ""))
	local g = {}
	for _, m in ipairs(D and D.time or {}) do table.insert(g, (m.lider and "*" or "") .. m.nome) end
	local a = D and D.av
	local l4, l5 = {}, ""
	if a then
		if a.total and a.total > 0 then table.insert(l4, (a.livres == 0) and "Bag FULL" or ("Bag " .. a.livres .. " free")) end
		if a.vida and a.vida >= 0 then table.insert(l4, "HP pot " .. a.vida) end
		if a.mana and a.mana >= 0 then table.insert(l4, "MP " .. a.mana) end
		if a.gt and a.gt > 0 then table.insert(l4, "Gear " .. a.gok .. "/" .. a.gt) end
		if a.dia ~= "" then l5 = "Guild quests then: " .. a.dia end
	end
	WPAINEL_T("lbWPv4", table.concat(l4, "  "))
	WPAINEL_T("lbWPv5", l5)
	WPAINEL_T("lbWPv3", table.getn(g) > 0 and ("Team: " .. table.concat(g, ", ")) or "")
	if tem then
		pcall(function() mv:SetCameraEye(0, -80, 50, true); mv:SetCameraLookAt(0, 0, 25); mv:SetCameraUp(0, 0, 1) end)
		for _, c in ipairs(D.m3d) do pcall(function() mv[c[1]](mv, unpack(c[2])) end) end
		WPAINEL_Girar(WPAINEL.giro)
	end
end

-- ================================================================================================= entrar / cancelar
function WPAINEL_Pedir(...)
	if not WPAINEL_BatVivo() then WPAINEL_Aviso("Open WBOT.bat first", 8); return false end
	WCONTA_Pedir(unpack(arg))
	return true
end

-- entra com estes personagens (os que ja estao no jogo ou tentando ficam como estao). Devolve quantos pediu
-- v3.4: ts = times destes personagens (o WBOT.bat grava o time de cada um e eles se juntam no jogo); nil = entra sozinho
function WPAINEL_Entrar(lst, ts, soUm)
	local ped, sem, outro, vistos = {"p_entrar"}, {}, {}, {}
	for _, p in ipairs(lst) do
		local cod = WPAINEL_Situacao(p)
		local e = WPAINEL.est[WPAINEL_Min(p.conta)]
		local k = WPAINEL_Min(p.conta)
		if e and e.cod == "jogo" and e.pers ~= p.nome and p.nome ~= "" then table.insert(outro, WPAINEL_ContaTxt(p.conta) .. " (" .. e.pers .. ")")
		elseif vistos[k] == WPAINEL_NomeDe(p) then      -- o mesmo personagem em dois dos times: entra uma vez so
		elseif vistos[k] then table.insert(outro, WPAINEL_NomeDe(p) .. " (same account as " .. vistos[k] .. ")")
		elseif cod ~= "jogo" and not WPAINEL_Tentando(cod) then
			if not WCONTA_TemSenha(p.conta) then table.insert(sem, WPAINEL_ContaTxt(p.conta))
			else vistos[k] = WPAINEL_NomeDe(p); table.insert(ped, p.conta .. ">" .. ((p.mundo or "") ~= "" and p.mundo or (p.nome == "" and WPAINEL_MundoNovo() or "")) .. ">" .. (p.nome or "")) end
		end
	end
	local n = table.getn(ped) - 1
	local junta = 0
	for _, T in ipairs(ts or {}) do
		if table.getn(T.m) > 1 then table.insert(ped, "T>" .. T.id .. (soUm and (">" .. soUm) or "")); junta = junta + 1 end
	end
	if ts == nil then for _, p in ipairs(lst) do if p.nome ~= "" then table.insert(ped, "S>" .. (p.mundo or "") .. ">" .. p.nome) end end end
	if (n > 0 or junta > 0) and not WPAINEL_Pedir(unpack(ped)) then return 0 end
	if table.getn(sem) > 0 then WPAINEL_Aviso("No saved password: " .. table.concat(sem, ", ") .. " (Edit)", 12)
	elseif table.getn(outro) > 0 then WPAINEL_Aviso("Already in use: " .. table.concat(outro, ", "), 12)
	elseif n > 0 then WPAINEL_Aviso("Opening " .. n .. " client(s)")
	elseif junta > 0 then WPAINEL_Aviso("Everybody is already in: forming the team")
	else WPAINEL_Aviso("Everybody is already in") end
	return n
end

function WPAINEL_EntrarSo()
	local p = WPAINEL.sel
	if p == nil then return WPAINEL_Aviso("Select a character first") end
	local cod = WPAINEL_Situacao(p)
	if cod == "jogo" then return WPAINEL_Recarregar({{p.nome, p.mundo}}, p.nome) end
	if WPAINEL_Tentando(cod) then WPAINEL_Pedir("p_cancelar", p.conta) else WPAINEL_Entrar({p}) end
end

-- v3.6 (pedido do usuario): o -wbotr em quem esta no jogo, sem ir em cada client. Um por segundo, para o PC nao engasgar
function WPAINEL_RecArqs(p)
	local r = {"wbot_recarga_" .. p[1] .. ".txt"}
	if (p[2] or "") ~= "" then table.insert(r, "wbot_recarga_" .. p[1] .. "@" .. WPAINEL_MK(p[2]) .. ".txt") end
	return r
end

function WPAINEL_Recarregar(nomes, quem)
	if table.getn(nomes) == 0 then return WPAINEL_Aviso(quem .. ": nobody is in the game") end
	WPAINEL.rec, WPAINEL.recAte = nomes, WPAINEL.t + table.getn(nomes) + 8
	-- v3.8: nomes = {nome, mundo}. O bot de antes da v3.8 so olha o arquivo sem o mundo: grava os dois
	local so = {}
	for i, p in ipairs(nomes) do
		table.insert(so, p[1])
		for _, a in ipairs(WPAINEL_RecArqs(p)) do WCONTA_Gravar(a, {os.time() .. "\t" .. (i - 1)}) end
	end
	WCONTA_Log("teams panel: reload bot: " .. table.concat(so, " "))
	WPAINEL_Aviso("Reloading the bot: " .. (table.getn(so) > 4 and (table.getn(so) .. " characters") or table.concat(so, ", ")), 8)
end

-- quem nao apagou o pedido nao tem esta versao carregada
function WPAINEL_RecarregarFim()
	if WPAINEL.rec == nil or WPAINEL.t < WPAINEL.recAte then return end
	local mudos = {}
	for _, p in ipairs(WPAINEL.rec) do
		local todos = true
		for _, a in ipairs(WPAINEL_RecArqs(p)) do
			if WCONTA_Linhas(a)[1] then WCONTA_Gravar(a, {}) else todos = false end
		end
		if todos then table.insert(mudos, p[1]) end
	end
	local total = table.getn(WPAINEL.rec)
	WPAINEL.rec = nil
	if mudos[1] then
		WCONTA_Log("teams panel: no answer to the reload: " .. table.concat(mudos, " "))
		WPAINEL_Aviso("Type -wbotr there once: " .. string.sub(table.concat(mudos, ", "), 1, 44), 15)
	else
		WPAINEL_Aviso("Bot reloaded: " .. total .. " character" .. (total > 1 and "s" or ""), 6)
	end
end

function WPAINEL_TimeRecarregar(k)
	local T = WPAINEL_DoCartao(k)
	if T == nil then return end
	local r = {}
	for _, m in ipairs(T.m) do if WPAINEL_Situacao(m) == "jogo" then table.insert(r, {m.nome, m.mundo}) end end
	WPAINEL_Recarregar(r, T.nome)
end

-- v3.7 (pedido do usuario): time agrupado no painel, mas sem time no jogo: "Form team" chama todos de novo
-- quem esta no jogo e fora do time (nil = todos juntos, ou menos de 2 no jogo). Situacao: "leader", "with X" ou "in game"
function WPAINEL_Separados(T)
	local caps, dentro, n = {}, {}, {}
	for _, m in ipairs(T.m) do
		local cod, txt = WPAINEL_Situacao(m)
		if cod == "jogo" and WPAINEL_NoutroTime(T, m) == nil then
			local _, _, x = string.find(txt or "", "^with (.+)$")
			local cap = x or (txt == "leader" and m.nome) or ""
			table.insert(dentro, {m.nome, cap})
			caps[cap] = (caps[cap] or 0) + 1
		end
	end
	if table.getn(dentro) < 2 then return nil end
	local maior
	for c, q in pairs(caps) do if c ~= "" and (maior == nil or q > caps[maior]) then maior = c end end
	for _, d in ipairs(dentro) do if maior == nil or d[2] ~= maior then table.insert(n, d[1]) end end
	if n[1] == nil then return nil end
	return n
end

function WPAINEL_Juntar(ts, nada)
	local ped = {"p_juntar"}
	for _, T in ipairs(ts) do if WPAINEL_Separados(T) then table.insert(ped, T.id) end end
	if ped[2] == nil then return WPAINEL_Aviso(nada) end
	if not WPAINEL_Pedir(unpack(ped)) then return end
	WPAINEL.juntar = {ids = ped, ate = WPAINEL.t + 75}
	WPAINEL_Aviso("Forming the team: the leader invites in about 15 s", 10)
end

function WPAINEL_TimeJuntar(k)
	local T = WPAINEL_DoCartao(k)
	if T then WPAINEL_Juntar({T}, T.nome .. ": already together, or less than 2 in the game") end
end

function WPAINEL_TodosJuntar() WPAINEL_Juntar(WPAINEL_TimesVis(), "Every team in the game is already together") end

-- v3.28 (pedido do usuario: times com personagens repetidos): "Active team": a barra do Windows junta estes personagens e, no
-- jogo, eles saem do time em que estao e entram neste
function WPAINEL_EhAtivo(T)
	local n = 0
	for _, m in ipairs(T.m) do
		if (m.nome or "") ~= "" then
			if (WPAINEL.ativo or {})[WPAINEL_MK(m.mundo or "") .. "|" .. m.nome] ~= T.id then return false end
			n = n + 1
		end
	end
	return n > 0
end

function WPAINEL_TimeAtivar(k, cb)
	local T = WPAINEL_DoCartao(k)
	if T == nil then return end
	pcall(function() cb:SetChecked(WPAINEL_EhAtivo(T)) end)        -- marca quando o WBOT.bat confirmar
	if table.getn(T.m) < 2 then return WPAINEL_Aviso("Put at least 2 characters in " .. T.nome .. " first", 8) end
	local sai = {}
	for _, m in ipairs(T.m) do if WPAINEL_NoutroTime(T, m) then table.insert(sai, m.nome) end end
	if not WPAINEL_Pedir("p_ativar", T.id) then return end
	WCONTA_Log("teams panel: active team " .. T.nome .. ", changing: " .. table.concat(sai, " "))
	WPAINEL_Aviso(T.nome .. " is active" .. (sai[1] and (": " .. table.getn(sai) .. " change team (who is in a cave, after leaving it)") or ""), 12)
end

-- v3.19: o lider escolhido aqui virou mesmo o lider no jogo?
function WPAINEL_LiderFim()
	local E = WPAINEL.lidEsp
	if E == nil then return end
	local T
	for _, x in ipairs(WPAINEL.times) do if x.id == E.id then T = x end end
	if T == nil or T.lider ~= E.nome then WPAINEL.lidEsp = nil return end
	for _, m in ipairs(T.m) do
		if m.nome == E.nome then
			local cod, txt = WPAINEL_Situacao(m)
			if cod == "jogo" and txt == "leader" then
				WPAINEL.lidEsp = nil
				return WPAINEL_Aviso(E.nome .. " is the team leader in the game now", 10)
			end
		end
	end
	if WPAINEL.t < E.ate then return end
	WPAINEL.lidEsp = nil
	WPAINEL_Aviso("The leader did not change: click Reload bot on this team, then Leader again", 20)
end

function WPAINEL_JuntarFim()
	WPAINEL_LiderFim()
	local J = WPAINEL.juntar
	if J == nil then return end
	local falta = {}
	for _, T in ipairs(WPAINEL.times) do
		for i = 2, table.getn(J.ids) do
			if J.ids[i] == T.id then for _, n in ipairs(WPAINEL_Separados(T) or {}) do table.insert(falta, n) end end
		end
	end
	if falta[1] and WPAINEL.t < J.ate then return end
	WPAINEL.juntar = nil
	if falta[1] == nil then return WPAINEL_Aviso("Team ready", 8) end
	WCONTA_Log("teams panel: not in the team: " .. table.concat(falta, " "))
	WPAINEL_Aviso("Not in the team (type -wbotr there once): " .. string.sub(table.concat(falta, ", "), 1, 30), 15)
end

function WPAINEL_TodosRecarregar()
	local r = {}
	for _, e in pairs(WPAINEL.est) do if e.cod == "jogo" and e.pers ~= "" then table.insert(r, {e.pers, e.mundo}) end end
	table.sort(r, function(a, b) return a[1] .. (a[2] or "") < b[1] .. (b[2] or "") end)
	WPAINEL_Recarregar(r, "All")
end

-- v3.6 (pedido do usuario): atualiza o proprio painel sem fechar o client. "WBOTH" (WBOT.bat) carrega a tela nova e esta
-- copia se esconde; sem resposta, o WBOT.bat aberto e antigo
function WPAINEL_Atualizar()
	if WPAINEL.atual then return end
	WCONTA_Log("teams panel: update asked (v" .. tostring(WCONTA_VERSAO) .. ")")
	WPAINEL.atual = WPAINEL.t + 1.6
	WPAINEL_Aviso("Updating the panel...", 4)
	pcall(uiSendTestEvent, "WBOTH")
end

function WPAINEL_AtualizarTick()
	if WPAINEL.atual and WPAINEL.t >= WPAINEL.atual then
		-- v3.29 (print do usuario: desenho da v3.28 com o codigo da v3.25b): a 2a carga do XML so reaplica o desenho na tela
		-- que ja existe (como na janela do jogo, v3.15) e o Lua novo nunca rodava. O codigo entra por aqui.
		local antes, dir = WCONTA_VERSAO, WCONTA_DIR or "ui/"
		WPAINEL.atual, WPAINEL.cache = nil, {}
		local ok, e = pcall(dofile, dir .. "frm_wbot_contas.lua")
		if ok then ok, e = pcall(dofile, dir .. "frm_wbot_painel.lua") end
		if not ok then
			WCONTA_Log("teams panel: update failed: " .. string.sub(tostring(e), 1, 120))
			WPAINEL_Aviso("Not updated: close this client and open another", 15)
		else
			WCONTA_Log("teams panel: updated v" .. tostring(antes) .. " -> v" .. tostring(WCONTA_VERSAO))
			WPAINEL_Aviso((antes == WCONTA_VERSAO) and ("This is the newest version in the folder: v" .. antes) or ("Panel updated to v" .. tostring(WCONTA_VERSAO)), 10)
		end
		return
	end
	if WPAINEL.t < (WPAINEL.proxVer or 0) then return end      -- versao nova na pasta
	WPAINEL.proxVer = WPAINEL.t + 10
	local ok, f = pcall(io.open, (WCONTA_DIR or "ui/") .. "frm_wbot_contas.lua", "r")
	if not ok or f == nil then return end
	local v
	for _ = 1, 25 do
		local l = f:read("*l")
		if l == nil then break end
		_, _, v = string.find(l, '^WCONTA_VERSAO = "([^"]+)"')
		if v then break end
	end
	f:close()
	if v ~= WPAINEL.nova then WPAINEL.nova, WPAINEL.sujo = v, true end
end

-- membros com o lider na frente
function WPAINEL_Ordem(T)
	local r = {}
	for _, m in ipairs(T.m) do if m.nome == T.lider then table.insert(r, m) end end
	for _, m in ipairs(T.m) do if m.nome ~= T.lider then table.insert(r, m) end end
	return r
end

function WPAINEL_DoCartao(k)
	local i = WPAINEL_Vis()[WPAINEL.pagT * WPAINEL_CARTOES + k]
	return i and WPAINEL.times[i], i
end

function WPAINEL_TimeEntrar(k)
	local T, i = WPAINEL_DoCartao(k)
	if T == nil then return end
	WPAINEL.time = i
	if table.getn(T.m) == 0 then return WPAINEL_Aviso("Put characters in " .. T.nome .. " with the + button") end
	WPAINEL_Entrar(WPAINEL_Ordem(T), {T})
end


-- v3.6 (o usuario fechou um time sem querer: o 2o clique no mesmo botao passava num clique duplo): janela de confirmar
function WPAINEL_Confirmar(t1, t2, sim, fn)
	WPAINEL.conf = {fn = fn, t = WPAINEL.t, volta = WPAINEL.jan}
	WPAINEL_Janela("wbWPc")
	local J = WPAINEL_W("wbWPc").w
	WPAINEL_T("lbWPc_1", t1, J)
	WPAINEL_T("lbWPc_2", t2, J)
	WPAINEL_T("btWPc_1", sim, J)
end

function WPAINEL_ConfirmarFim(sim)
	local C = WPAINEL.conf
	if C == nil or (sim and WPAINEL.t - C.t < 0.4) then return end      -- resto de um clique duplo nao confirma
	WPAINEL.conf = nil
	WPAINEL_Janela(C.volta)
	if sim then C.fn() end
end


function WPAINEL_TodosEntrar()
	local lst = {}
	local ts = WPAINEL_TimesVis()             -- v3.8: so os do mundo mostrado
	for _, T in ipairs(ts) do for _, m in ipairs(WPAINEL_Ordem(T)) do table.insert(lst, m) end end
	if table.getn(lst) == 0 then return WPAINEL_Aviso("No team yet: + New team") end
	WPAINEL_Entrar(lst, ts)
end

function WPAINEL_TodosCancelar()
	if WPAINEL_Pedir("p_cancelar", "*") then WPAINEL_Aviso("All logins cancelled (who is in the game stays)") end
end

-- ================================================================================================= times
function WPAINEL_Time(k)
	local T, i = WPAINEL_DoCartao(k)
	if T then WPAINEL.time = i; WPAINEL_Desenhar() end
end

function WPAINEL_PagTimes(d) WPAINEL.pagT = WPAINEL.pagT + d; WPAINEL_Desenhar() end

function WPAINEL_NovoId()
	WPAINEL.nid = (WPAINEL.nid or 0) + 1
	return tostring(os.time()) .. WPAINEL.nid
end

function WPAINEL_VerTime(i)
	WPAINEL.time = i
	for j, x in ipairs(WPAINEL_Vis()) do if x == i then WPAINEL.pagT = math.floor((j - 1) / WPAINEL_CARTOES) end end
end

function WPAINEL_TimeNovo(nome, m, lider)
	local n = table.getn(WPAINEL.times) + 1
	local livre, usado = n, {}
	for _, x in pairs(WPAINEL_Numeros()) do usado[x] = true end
	while usado[livre] do livre = livre + 1 end
	table.insert(WPAINEL.times, {id = WPAINEL_NovoId(), nome = nome or ("TEAM " .. livre), cor = "", lider = lider or "", m = m or {}, rot = {}})
	WPAINEL_VerTime(n)
	WPAINEL_GravarTimes()
	WPAINEL_Desenhar()
end

function WPAINEL_Membro(k, j)
	local T, i = WPAINEL_DoCartao(k)
	if T == nil then return end
	WPAINEL.time = i
	local m = T.m[j]
	if m then WPAINEL_Selecionar(WPAINEL_Achar(m.conta, m.mundo, m.nome)) end
	WPAINEL_Desenhar()
end

function WPAINEL_Lider(k, j)
	local T = WPAINEL_DoCartao(k)
	if T and T.m[j] and T.m[j].nome == "" then return WPAINEL_Aviso("New account: enter with it once before making it the leader", 8) end
	if T and T.m[j] then
		local dentro = 0
		for _, m in ipairs(T.m) do if WPAINEL_Situacao(m) == "jogo" then dentro = dentro + 1 end end
		T.lider = T.m[j].nome
		T.liderT = tostring(os.time())
		WPAINEL_GravarTimes()
		-- v3.18: com o time no jogo o bot de quem e o lider agora passa a lideranca (69_paineltime)
		WPAINEL.lidEsp = dentro > 1 and WPAINEL_Situacao(T.m[j]) == "jogo" and {id = T.id, nome = T.lider, ate = WPAINEL.t + 25} or nil
		WPAINEL_Aviso(WPAINEL.lidEsp and ("Changing the leader in the game to " .. T.lider .. "...") or (T.lider .. " leads " .. T.nome), 25)
		WPAINEL_Desenhar()
	end
end

function WPAINEL_Tirar(k, j)
	local T = WPAINEL_DoCartao(k)
	if T == nil or T.m[j] == nil then return end
	local m = table.remove(T.m, j)
	if T.lider == m.nome then
		T.lider = ""
		for _, x in ipairs(T.m) do if T.lider == "" then T.lider = x.nome end end
	end
	WPAINEL_GravarTimes()
	WPAINEL_Aviso(WPAINEL_NomeDe(m) .. " left " .. T.nome .. " (his client was not touched)")
	WPAINEL_Desenhar()
end

-- botao da linha: Stop = cancela o login, Enter = tenta de novo. v3.10 (usuario: "se ele esta logado nao consigo remover do
-- team"): o X (WPAINEL_Tirar) tem o botao dele, sempre na linha
function WPAINEL_Vaga(k, j)
	local T = WPAINEL_DoCartao(k)
	local m = T and T.m[j]
	if m == nil then return end
	local cod = WPAINEL_Situacao(m)
	if WPAINEL_Tentando(cod) then WPAINEL_Pedir("p_cancelar", m.conta)
	elseif cod == "cancelado" or cod == "caiu" or cod == "erro" then WPAINEL_Entrar({m}, {T}, m.nome ~= "" and m.nome or nil)
	else WPAINEL_Tirar(k, j) end
end

-- times que o bot ja guardou (Team memory: WBotTMem_<mundo> = "lider;segue;id:nome,id:nome" no cfg de cada personagem)
function WPAINEL_DaMemoria()
	if WMUNDO_Fila then pcall(WMUNDO_Fila) end
	if WLOGIN_Cfg == nil then return WPAINEL_Aviso("Not available") end
	local ja, novos = {}, 0
	local function assina(m)
		local s = {}
		for _, x in ipairs(m) do table.insert(s, WPAINEL_Chave(x)) end
		table.sort(s)
		return table.concat(s, "|")
	end
	for _, T in ipairs(WPAINEL.times) do ja[assina(T.m)] = true end
	for _, p in ipairs(WPAINEL.lista) do
		if p.nome ~= "" then
			local v = WLOGIN_Cfg(p.nome, p.mundo)["WBotTMem_" .. string.gsub(p.mundo, "[^%w]", "_")] or ""
			local _, _, lider, ids = string.find(v, "^(.-);.-;(.+)$")
			if lider and lider ~= "" then
				local m, contas, ruim = {{conta = p.conta, mundo = p.mundo, nome = p.nome}}, {[WPAINEL_Min(p.conta)] = true}, false
				for _, nome in string.gfind(ids, "(%d+):([^,]+)") do
					local a
					for _, q in ipairs(WPAINEL.lista) do if q.nome == nome and WPAINEL_MK(q.mundo) == WPAINEL_MK(p.mundo) then a = q; break end end
					if a == nil or contas[WPAINEL_Min(a.conta)] then ruim = true
					elseif table.getn(m) < WPAINEL_VAGAS then
						contas[WPAINEL_Min(a.conta)] = true
						table.insert(m, {conta = a.conta, mundo = a.mundo, nome = a.nome})
					end
				end
				if not ruim and table.getn(m) > 1 and not ja[assina(m)] then
					ja[assina(m)] = true
					novos = novos + 1
					WPAINEL_TimeNovo("TEAM " .. lider, m, lider)
				end
			end
		end
	end
	WPAINEL_Aviso(novos > 0 and (novos .. " team(s) made from the memory") or "No new team in the memory", 8)
	WPAINEL_Desenhar()
end

-- ================================================================================================= janelinhas
function WPAINEL_Janela(qual)
	WPAINEL.jan = qual
	for _, n in ipairs({"wbWPa", "wbWPb", "wbWPs", "wbWPl", "wbWPc"}) do WPAINEL_V(n, n == qual) end
end

function WPAINEL_Fechar() WPAINEL.senha = ""; WPAINEL_Janela(nil) end

function WPAINEL_Dentro(jan, nome) return WPAINEL_W(nome, WPAINEL_W(jan).w).w end

function WPAINEL_Conta(conta)
	if conta == nil then
		if WPAINEL.sel == nil then return WPAINEL_Aviso("Select a character or an account first") end
		conta = WPAINEL.sel.conta
	end
	WPAINEL.senha = ""
	WPAINEL_Janela("wbWPa")
	WCONTA_PorTexto(WPAINEL_Dentro("wbWPa", "ebWPac"), conta)
	WCONTA_PorTexto(WPAINEL_Dentro("wbWPa", "ebWPas"), "")
	WPAINEL_DicaConta(conta == "" and "New account: type both and Save" or (WCONTA_TemSenha(conta) and "This account has a saved password" or "No saved password yet"))
end

function WPAINEL_DicaConta(t) WCONTA_PorTexto(WPAINEL_Dentro("wbWPa", "lbWPa3"), t) end

-- a senha aparece com * enquanto e digitada; as letras ficam em WPAINEL.senha (o campo de senha do jogo devolveria so
-- asteriscos ao Lua). Letra nova vai para o fim; apagar tira do fim.
function WPAINEL_SenhaMuda(self)
	if WPAINEL.senhaMexendo then return end
	local s, t = WPAINEL.senha or "", string.gsub(WCONTA_Texto(self), "[\r\n\t]", "")
	local novas = string.gsub(t, "%*", "")
	local n = string.len(t) - string.len(novas)
	if n < string.len(s) then s = string.sub(s, 1, n)
	elseif n > string.len(s) then s = s .. string.rep("*", n - string.len(s)) end      -- a senha tem um * de verdade
	s = s .. novas
	WPAINEL.senha = s
	local m = string.rep("*", string.len(s))
	if t ~= m then
		WPAINEL.senhaMexendo = true
		WCONTA_PorTexto(self, m)
		WPAINEL.senhaMexendo = nil
	end
end

function WPAINEL_ContaDaJanela()
	local c = string.gsub(WCONTA_Texto(WPAINEL_Dentro("wbWPa", "ebWPac")), "[^%w%._%-@]", "")
	return c
end

-- ui/wbot_senhas.txt = "conta TAB senha" (texto comum, avisado na janela). senha "" = apaga
function WPAINEL_GravarSenha(conta, senha)
	local linhas, nomes = {}, {}
	for _, l in ipairs(WCONTA_Linhas("wbot_senhas.txt")) do
		if WPAINEL_Min((string.gsub(l, "\t.*$", ""))) ~= WPAINEL_Min(conta) then table.insert(linhas, l) end
	end
	if senha ~= "" then table.insert(linhas, conta .. "\t" .. senha) end
	for _, l in ipairs(linhas) do table.insert(nomes, (string.gsub(l, "\t.*$", ""))) end
	local ok = WCONTA_Gravar("wbot_senhas.txt", linhas) and WCONTA_Gravar("wbot_contas_senha.txt", nomes)
	WCONTA_Ler()
	return ok
end

function WPAINEL_ContaSalvar()
	WPAINEL_SenhaMuda(WPAINEL_Dentro("wbWPa", "ebWPas"))
	local conta, senha = WPAINEL_ContaDaJanela(), WPAINEL.senha or ""
	if conta == "" then return WPAINEL_DicaConta("Type the account") end
	if senha == "" then return WPAINEL_DicaConta("Type the password") end
	local k, fora, mudou, tem = WPAINEL_Min(conta), {}, false, false
	for _, n in ipairs(WCONTA_Linhas("wbot_contas_ocultas.txt")) do
		if WPAINEL_Min(n) == k then mudou = true else table.insert(fora, n) end
	end
	if mudou then WCONTA_Gravar("wbot_contas_ocultas.txt", fora) end
	for _, n in ipairs(WCONTA_Linhas("wbot_contas_extra.txt")) do if WPAINEL_Min(n) == k then tem = true end end
	if not tem then WCONTA_Gravar("wbot_contas_extra.txt", {conta}, "a") end
	local ok = WPAINEL_GravarSenha(conta, senha)
	WPAINEL_Fechar()
	WPAINEL_LerLista()
	WPAINEL_Aviso(ok and ("Password saved: " .. WPAINEL_ContaTxt(conta)) or "Could not save the password", 8)
	WPAINEL_Desenhar()
end

function WPAINEL_ContaEsquecer()
	local conta = WPAINEL_ContaDaJanela()
	if conta == "" then return end
	WPAINEL_GravarSenha(conta, "")
	WPAINEL_DicaConta("Password deleted")
	WPAINEL.sujo = true
end

function WPAINEL_ContaTirar()
	local conta = WPAINEL_ContaDaJanela()
	if conta == "" then return end
	WPAINEL_GravarSenha(conta, "")
	WCONTA_Gravar("wbot_contas_ocultas.txt", {conta}, "a")
	WCONTA_Ler()
	WPAINEL_LerLista()
	WPAINEL_Fechar()
	WPAINEL_Aviso((WPAINEL.verConta and conta or "The account") .. " is off the list (+ Account brings it back)", 8)
	WPAINEL_Desenhar()
end

function WPAINEL_TimeEditar(k)
	local T, i = WPAINEL_DoCartao(k)
	if T == nil then return end
	WPAINEL.time, WPAINEL.edita = i, i
	WPAINEL_Janela("wbWPb")
	WCONTA_PorTexto(WPAINEL_Dentro("wbWPb", "ebWPbn"), T.nome)
	WPAINEL_AcaoTxt(T)
	WPAINEL_Desenhar()
end

-- v3.4: ao entrar: os membros seguem o lider (padrao) ou so montam o time (cada bot como estava)
function WPAINEL_TimeAcao()
	local T = WPAINEL.times[WPAINEL.edita or 0]
	if T == nil then return end
	local prox = {segue = "nada", nada = "volta", volta = "parado", parado = "segue"}
	T.acao = prox[T.acao] or "nada"
	WPAINEL_GravarTimes()
	WPAINEL_AcaoTxt(T)
end

WPAINEL_ACOES = {segue = "In game: form the team, members follow the leader", nada = "In game: only form the team",
	volta = "In game: team + bot back as it was", parado = "In game: team, everybody stays idle"}
function WPAINEL_AcaoTxt(T)
	WCONTA_PorTexto(WPAINEL_Dentro("wbWPb", "btWPb6"), WPAINEL_ACOES[T.acao] or WPAINEL_ACOES.segue)
end

function WPAINEL_TimeNome()
	local T = WPAINEL.times[WPAINEL.edita or 0]
	local n = string.gsub(string.gsub(WCONTA_Texto(WPAINEL_Dentro("wbWPb", "ebWPbn")), "[%c]", ""), "^%s+", "")
	if T and n ~= "" then T.nome = n; WPAINEL_GravarTimes() end
	WPAINEL_Fechar()
	WPAINEL_Desenhar()
end

function WPAINEL_TimeSubir()
	local i = WPAINEL.edita or 0
	local a                                    -- o de cima na tela (os de outro mundo nao aparecem)
	for _, x in ipairs(WPAINEL_Vis()) do if x < i then a = x end end
	if WPAINEL.times[i] and a then
		WPAINEL.times[i], WPAINEL.times[a] = WPAINEL.times[a], WPAINEL.times[i]
		WPAINEL.edita = a
		WPAINEL_VerTime(a)
		WPAINEL_GravarTimes()
		WPAINEL_Desenhar()
	end
end

function WPAINEL_TimeCopiar()
	local T = WPAINEL.times[WPAINEL.edita or 0]
	if T == nil then return end
	local m = {}
	for _, x in ipairs(T.m) do table.insert(m, {conta = x.conta, mundo = x.mundo, nome = x.nome}) end
	WPAINEL_Fechar()
	WPAINEL_TimeNovo(string.sub(T.nome, 1, 15) .. " copy", m, T.lider)
	WPAINEL.times[WPAINEL.time].acao = T.acao
	for _, r in ipairs(T.rot or {}) do table.insert(WPAINEL.times[WPAINEL.time].rot, {k = r.k, n = r.n}) end
	WPAINEL_GravarTimes()
end

function WPAINEL_TimeApagar()
	local T = WPAINEL.times[WPAINEL.edita or 0]
	if T == nil then return end
	WPAINEL_Confirmar("Delete " .. T.nome .. "?", "The clients stay open.", "Yes, delete", function()
		table.remove(WPAINEL.times, WPAINEL.edita)
		WPAINEL_Fechar()
		WPAINEL_VerTime(math.max(1, math.min(WPAINEL.time, table.getn(WPAINEL.times))))
		WPAINEL_GravarTimes()
		WPAINEL_Desenhar()
	end)
end

function WPAINEL_Ajustes()
	WPAINEL_Janela("wbWPs")
	local rec = WCONTA_Linhas("wbot_reconectar.txt")[1]
	local v = {WCONTA.retry ~= false, not (rec and string.sub(rec, 1, 1) == "0"), WCONTA.barra ~= false}
	for i = 1, 3 do
		local cb = WPAINEL_Dentro("wbWPs", "cbWPs" .. i)
		if cb then pcall(function() cb:SetChecked(v[i]) end) end
	end
end

function WPAINEL_Opcao(i, cb)
	local v = WCONTA_Marcado(cb)
	if i == 2 then WCONTA_Gravar("wbot_reconectar.txt", {v and "1" or "0"})
	else
		if i == 1 then WCONTA.retry = v else WCONTA.barra = v end
		WCONTA_GravarCfg()
	end
	WPAINEL.sujo = true
end

function WPAINEL_Barra()
	WCONTA.barra = WCONTA.barra == false
	WCONTA_GravarCfg()
	WPAINEL_Desenhar()
end

-- ================================================================================================= lista "On start" (v3.5)
-- wbot_times.txt: linhas "R chave n" depois dos membros. Quem faz: src/71_rotina.lua (o lider comanda).
-- wbot_rot_<lider>.txt (2a linha = o que esta fazendo); wbot_rotcmd_<id>.txt = botoes daqui
WPAINEL_TAREFAS = {
	{"g2", "Guild quest: Snake Cave", "GQ Snake"}, {"g3", "Guild quest: Happiness Hall", "GQ Happiness"}, {"g5", "Guild quest: Rattan Cave", "GQ Rattan"},
	{"g2r", "Guild+rep: Snake Cave", "GQ+rep Snake"}, {"g3r", "Guild+rep: Happiness Hall", "GQ+rep Happiness"},
	{"sort", "Mail, warehouse, keeper, sell", "Sort items"}, {"mail", "Check mail", "Mail"}, {"wh", "Warehouse", "Warehouse"}, {"keep", "Send spares to keeper", "Keeper"},
	{"enc", "Enhance (each one's list)", "Enhance"}, {"sell", "Sell", "Sell"}, {"pot", "Buy potions", "Potions"},
	{"quest", "Quest route", "Quests", 2, 30},
	{"c:2F", "Snake Cave: full", "Snake", 1}, {"c:2B", "Snake Cave: chosen bosses", "Snake bosses", 1},
	{"c:3Q", "Happiness Hall: full", "Happiness", 1}, {"c:3S", "Happiness Hall: speed run", "Happiness speed", 1}, {"c:3B", "Happiness Hall: chosen bosses", "Happiness bosses", 1},
	{"c:5F", "Rattan Cave: full", "Rattan", 1}, {"c:5B", "Rattan Cave: chosen bosses", "Rattan bosses", 1},
	{"c:19F", "Bamboo Valley: full", "Bamboo", 1}, {"c:19Q", "Bamboo Valley: all quests", "Bamboo quests"},
	{"c:4F", "Fantasy Palace: full", "Fantasy", 1}, {"c:4S", "Fantasy Palace: only bosses", "Fantasy bosses", 1},
	{"c:8S", "Bewitcher Cave: last boss", "Bewitcher last", 1}, {"c:10F", "Laurel Wonderland: full", "Laurel", 1}, {"c:33F", "Devil Realm: full", "Devil Realm", 1},
	{"hunt", "Hunt (leader's hunt point)", "Hunt"},
}
WPAINEL_TAREFAS_MAX = 8

function WPAINEL_Tarefa(k)
	for i, t in ipairs(WPAINEL_TAREFAS) do if t[1] == k then return t, i end end
	return {k, k, k}
end

function WPAINEL_TarefaN(r, t) return t[4] and ((t[5] and (r.n * t[5] .. " min")) or ("x" .. r.n)) or "" end

-- o que o time esta fazendo (texto do lider), so com ele no jogo
function WPAINEL_Rotina(T)
	if table.getn(T.rot or {}) == 0 then return nil end
	for _, m in ipairs(T.m) do
		if m.nome == T.lider and (WPAINEL_Situacao(m)) == "jogo" then
			local l = WCONTA_Linhas("wbot_rot_" .. WPAINEL_NomeArq(T.lider, m.mundo) .. ".txt")
			local _, _, s, id = string.find(l[1] or "", "^(%d+) L|([^|%-]*)%-")
			if id ~= T.id then return nil end
			T.rotV = T.rotV or {}
			if T.rotV.s ~= s then T.rotV = {s = s, t = WPAINEL.t, visto = T.rotV.s ~= nil} end
			if WPAINEL.t - T.rotV.t < 12 then return l[2] end
		end
	end
	return nil
end

function WPAINEL_RotinaTxt(T)
	local a = WPAINEL_Rotina(T)
	if a then return "Now: " .. a end
	if table.getn(T.rot or {}) == 0 then return "On start: nothing yet (click to choose)" end
	local s = {}
	for i, r in ipairs(T.rot) do
		local t = WPAINEL_Tarefa(r.k)
		table.insert(s, i .. " " .. t[3] .. ((t[4] and r.n > 1) and (" " .. WPAINEL_TarefaN(r, t)) or ""))
	end
	local x = "On start: " .. table.concat(s, "  ")
	return (string.len(x) > 66) and (string.sub(x, 1, 63) .. "...") or x
end

function WPAINEL_ListaAbrir(k)
	local T, i = WPAINEL_DoCartao(k)
	if T == nil then return end
	WPAINEL.time, WPAINEL.edita = i, i
	WPAINEL_Janela("wbWPl")
	WPAINEL_ListaDesenhar()
	WPAINEL_Desenhar()
end

function WPAINEL_ListaDesenhar()
	local T = WPAINEL.times[WPAINEL.edita or 0]
	if T == nil or WPAINEL.jan ~= "wbWPl" then return end
	local J = WPAINEL_W("wbWPl").w
	WPAINEL_T("lbWPl0", T.nome .. ": after everybody enters", J)
	for i = 1, WPAINEL_TAREFAS_MAX do
		local r = T.rot[i]
		local t = r and WPAINEL_Tarefa(r.k)
		WPAINEL_TV("lbWPl" .. i .. "n", r and (i .. ". " .. t[2]) or "", J)
		WPAINEL_TV("lbWPl" .. i .. "q", r and WPAINEL_TarefaN(r, t) or "", J)
		WPAINEL_V("btWPl" .. i .. "a", r and t[4], J); WPAINEL_V("btWPl" .. i .. "b", r and t[4], J)
		WPAINEL_V("btWPl" .. i .. "s", r and i > 1, J); WPAINEL_V("btWPl" .. i .. "x", r, J)
	end
	WPAINEL.tarefa = WPAINEL.tarefa or 1
	WPAINEL_T("lbWPla", WPAINEL_TAREFAS[WPAINEL.tarefa][2], J)
	WPAINEL_T("lbWPlb", WPAINEL_Rotina(T) or "The list runs on the leader after the team enters", J)
end

function WPAINEL_ListaMuda(f)
	local T = WPAINEL.times[WPAINEL.edita or 0]
	if T == nil then return end
	f(T)
	WPAINEL_GravarTimes()
	WPAINEL_ListaDesenhar()
end

function WPAINEL_ListaPasso(d) WPAINEL.tarefa = math.mod((WPAINEL.tarefa or 1) - 1 + d + table.getn(WPAINEL_TAREFAS), table.getn(WPAINEL_TAREFAS)) + 1; WPAINEL_ListaDesenhar() end

function WPAINEL_ListaMais()
	WPAINEL_ListaMuda(function(T)
		local t = WPAINEL_TAREFAS[WPAINEL.tarefa or 1]
		local n = table.getn(T.rot)
		if n >= WPAINEL_TAREFAS_MAX then WPAINEL_Aviso("The list is full (8)"); return end
		local r = {k = t[1], n = t[4] or 1}
		if n > 0 and T.rot[n].k == "hunt" then          -- cacar nao acaba: fica sempre por ultimo
			if t[1] ~= "hunt" then table.insert(T.rot, n, r) end
		else table.insert(T.rot, r) end
	end)
end

function WPAINEL_ListaTira(i) WPAINEL_ListaMuda(function(T) if T.rot[i] then table.remove(T.rot, i) end end) end
function WPAINEL_ListaN(i, d) WPAINEL_ListaMuda(function(T) local r = T.rot[i]; if r then r.n = math.max(1, math.min(20, r.n + d)) end end) end
function WPAINEL_ListaSobe(i)
	WPAINEL_ListaMuda(function(T)
		if i > 1 and T.rot[i] and T.rot[i].k ~= "hunt" then T.rot[i], T.rot[i - 1] = T.rot[i - 1], T.rot[i] end
	end)
end

function WPAINEL_ListaCopia()
	local T = WPAINEL.times[WPAINEL.edita or 0]
	if T == nil then return end
	WPAINEL_Confirmar("Copy this list to ALL teams?", "The lists they have now are replaced.", "Yes, copy", function()
	for _, U in ipairs(WPAINEL.times) do
		if U ~= T then
			U.rot = {}
			for _, r in ipairs(T.rot) do table.insert(U.rot, {k = r.k, n = r.n}) end
		end
	end
	WPAINEL_GravarTimes()
	WPAINEL_Aviso("List copied to all teams")
	end)
end

-- Start now / Continue / Pause / Skip / Restart
function WPAINEL_ListaCmd(cmd, txt)
	local T = WPAINEL.times[WPAINEL.edita or 0]
	if T == nil then return end
	if WPAINEL_Rotina(T) == nil then return WPAINEL_Aviso(T.nome .. ": the leader is not running the list (enter the team first)", 8) end
	WCONTA_Gravar("wbot_rotcmd_" .. T.id .. ".txt", {os.time() .. "\t" .. cmd})
	WPAINEL_Aviso(T.nome .. ": " .. txt)
end

-- ================================================================================================= desenho
function WPAINEL_Desenhar()
	WPAINEL.sujo = nil
	if WPAINEL_F() == nil then return end
	WPAINEL_T("lbWPver", "WBOT v" .. tostring(WCONTA_VERSAO))
	-- esquerda
	local l, contas, total = WPAINEL_Linhas()
	local max = math.max(0, table.getn(l) - WPAINEL_LINHAS)
	WPAINEL.topo = math.max(0, math.min(WPAINEL.topo, max))
	WPAINEL_PorBarra(max)
	WPAINEL_T("lbWPen", contas .. " accounts / " .. total .. " chars")
	local _, mm = WPAINEL_Mundo()
	WPAINEL_T("btWPfw", "World: " .. (mm and mm.nome or (table.getn(WPAINEL_Mundos()) == 1 and WPAINEL_Mundos()[1].nome or "all")))
	WPAINEL_T("btWPfc", WPAINEL_CLASSES[WPAINEL.classe][2])
	WPAINEL_T("btWPfn", WPAINEL_NIVEIS[WPAINEL.nivel][3])
	WPAINEL_T("btWPft", WPAINEL.semTime and "No team" or "All")
	WPAINEL.vis = {}
	local selC = WPAINEL.sel and WPAINEL_Chave(WPAINEL.sel)
	for i = 1, WPAINEL_LINHAS do
		local x = l[WPAINEL.topo + i]
		WPAINEL.vis[i] = x
		local c, p = "lbWPc" .. i, "lbWPp" .. i
		local cab, per = x and x.cab, x and x.p
		WPAINEL_V(c .. "r", cab)
		WPAINEL_TV(c .. "t", cab and (((x.n == 0) and "   " or (x.fechada and "+ " or "- ")) .. WPAINEL_ContaTxt(cab) .. ((x.mundo ~= "") and ("  " .. string.gsub(x.mundo, "%s*[%[%(].*$", "")) or "")) or "")
		WPAINEL_TV(c .. "p", cab and (not WCONTA_TemSenha(cab) and "no password" or (x.n == 0 and "never played" or "")) or "")
		WPAINEL_V(p .. "r", per)
		WPAINEL_V(p .. "s", per and WPAINEL_Chave(per) == selC)
		WPAINEL_Img(p .. "i", per and WPAINEL_Ic(per.classe))
		WPAINEL_TV(p .. "n", per and (per.nome ~= "" and per.nome or "(new character)"))
		WPAINEL_TV(p .. "l", per and (per.nivel and ("Lv " .. per.nivel) or (per.nome == "" and "enter once" or "not seen yet")))
		WPAINEL_TV(p .. "t", per and WPAINEL_NumTimes(per))
		WPAINEL_V("btWPp" .. i, per)
		if per then
			local cod, txt = WPAINEL_Situacao(per)
			if cod == "fora" and txt == "offline" and per.hora and WCARTAO_Ha then
				txt = WCARTAO_Ha(per.hora)
				local av, c2 = WPAINEL_AvisoDe(per)
				if av then cod, txt = c2, av end
			end
			WPAINEL_Sit(p .. "h", cod, txt)
		else WPAINEL_Sit(p .. "h", nil, nil) end
	end
	WPAINEL_Meio()
	-- times
	local nt = table.getn(WPAINEL_Vis())
	local pt = math.max(1, math.ceil(nt / WPAINEL_CARTOES))
	WPAINEL.pagT = math.max(0, math.min(WPAINEL.pagT, pt - 1))
	WPAINEL_T("lbWPtp", (WPAINEL.pagT + 1) .. "/" .. pt)
	for k = 1, WPAINEL_CARTOES do WPAINEL_DesenharTime(k) end
	-- rodape
	local H = WPAINEL.H or {ok = true, abrindo = 0, fila = 0}
	WPAINEL_T("lbWPd1", WPAINEL.aviso and WPAINEL.t < (WPAINEL.avisoAte or 0) and WPAINEL.aviso or "")
	WPAINEL_T("lbWPro", "WBOT.bat running   |   Login server " .. (H.ok and "ok" or "OFFLINE") .. "   |   " .. H.abrindo .. " logging in, " .. H.fila .. " in queue")
	WPAINEL_T("btWPo4", (WPAINEL.nova and WPAINEL.nova ~= WCONTA_VERSAO) and ("Update to v" .. WPAINEL.nova) or "Update panel")
	WPAINEL_T("btWPo2", "Taskbar by team: " .. (WCONTA.barra == false and "OFF" or "ON"))
end

function WPAINEL_DesenharTime(k)
	local T, i = WPAINEL_DoCartao(k)
	local t = "lbWPt" .. k
	local num = T and WPAINEL_Numeros()[T.id]
	local cor = T and math.mod(num - 1, 8) + 1
	for c = 1, 8 do WPAINEL_V(t .. "c" .. c, c == cor) end
	WPAINEL_V(t .. "s", T and i == WPAINEL.time)
	WPAINEL_T(t .. "n", T and (num .. ". " .. T.nome) or "")
	WPAINEL_TV(t .. "v", T == nil and "Empty: + New team" or "")
	for _, b in ipairs({"a", "e"}) do WPAINEL_V("btWPt" .. k .. b, T) end
	WPAINEL_V("cbWPt" .. k .. "v", T); WPAINEL_V(t .. "va", T)
	if T then
		local cb = WPAINEL_W("cbWPt" .. k .. "v").w
		pcall(function() cb:SetChecked(WPAINEL_EhAtivo(T)) end)
	end
	local dentro, tenta, soma, com, fada, mundo = 0, 0, 0, 0, false, nil
	local tank = false
	local ruins = {}
	for j = 1, WPAINEL_VAGAS do
		local m = T and T.m[j]
		local n = "lbWPm" .. k .. "_" .. j
		local acao
		WPAINEL_V(n .. "r", T)
		if m then
			local p = WPAINEL_Achar(m.conta, m.mundo, m.nome)
			local cod, txt = WPAINEL_Situacao(m)
			local o = WPAINEL_NoutroTime(T, m)
			if o then cod, txt = "outro", "in " .. string.sub(o.nome, 1, 15) end      -- v3.23: joga por outro time (nao conta aqui)
			if cod == "jogo" then dentro = dentro + 1 elseif WPAINEL_Tentando(cod) then tenta = tenta + 1 end
			if p.nivel then soma, com = soma + p.nivel, com + 1 end
			if p.classe == "fada" then fada = true end
			if p.classe == "monge" then tank = true end
			mundo = mundo or m.mundo
			local av = WPAINEL_AvisoDe(p, true)
			if av then table.insert(ruins, m.nome .. " " .. av) end
			WPAINEL_Img(n .. "i", WPAINEL_Ic(p.classe))
			local lid = m.nome ~= "" and m.nome == T.lider
			WPAINEL_TV(n .. "n", not lid and WPAINEL_NomeDe(m) or "")
			WPAINEL_TV(n .. "L", lid and ("* " .. m.nome) or "")
			local cl = ""
			for _, c in ipairs(WPAINEL_CLASSES) do if c[1] and c[1] == p.classe then cl = c[2] end end
			WPAINEL_T(n .. "k", p.nivel and (p.nivel .. " " .. cl) or "")
			WPAINEL_Sit(n .. "h", cod, txt)
			acao = WPAINEL_Tentando(cod) and "Stop" or ((cod == "cancelado" or cod == "caiu" or cod == "erro") and "Enter" or nil)
			WPAINEL_T("btWPm" .. k .. "_" .. j, acao or "")
		else
			WPAINEL_Img(n .. "i", nil)
			WPAINEL_TV(n .. "n", ""); WPAINEL_TV(n .. "L", ""); WPAINEL_T(n .. "k", ""); WPAINEL_Sit(n .. "h", nil, nil)
		end
		WPAINEL_V("btWPm" .. k .. "_" .. j, acao)
		WPAINEL_V("btWPr" .. k .. "_" .. j, m)
		WPAINEL_V("btWPL" .. k .. "_" .. j, m and not acao and m.nome ~= "" and m.nome ~= T.lider)   -- v3.19: escolher o lider
	end
	WPAINEL_T(t .. "w", T and WPAINEL_RotinaTxt(T) or "")
	WPAINEL_V("btWPt" .. k .. "g", T and dentro > 0)
	WPAINEL_V("btWPt" .. k .. "j", T and WPAINEL_Separados(T) ~= nil)
	if T == nil then WPAINEL_T(t .. "q", ""); WPAINEL_T(t .. "r", ""); return end
	local n = table.getn(T.m)
	WPAINEL_T(t .. "q", dentro .. "/" .. n .. " in game")
	local r = {}
	if mundo then table.insert(r, mundo) end
	if com > 0 then table.insert(r, "average Lv " .. math.floor(soma / com + 0.5)) end
	if n > 1 and com == n and not fada then table.insert(r, "no Fairy") end
	if n > 1 and com == n and not tank then table.insert(r, "no tank") end
	if table.getn(ruins) > 0 then r = {string.sub(table.concat(ruins, ", "), 1, 62)} end
	WPAINEL_T(t .. "r", n == 0 and "Select a character on the left and click +" or table.concat(r, "   |   "))
	WPAINEL_T("btWPt" .. k .. "a", (n > 0 and dentro == n) and "All in game" or ((dentro + tenta > 0) and "Complete team" or "ENTER TEAM"))
end

-- ================================================================================================= caixinha
function WPAINEL_Modo()
	if WCONTA_NIMBUS then return nil end
	if not WPAINEL_BatVivo() then return (WPAINEL.t > 4) and "bat" or "espera" end
	if WPAINEL.original then return "original" end
	local e = WPAINEL.eu or {}
	if e.cod == "cancelado" then return "cancelado" end
	if e.conta and e.conta ~= "" and e.cod and e.cod ~= "parado" then return "entrando" end
	if WPAINEL.H and WPAINEL.H.ctl == WCONTA.ficha then return "controle" end
	if WPAINEL.H and WPAINEL.H.ctl == "" then return "espera" end
	return "outro"
end

WPAINEL_CAIXA = {
	bat = {"WBOT.bat is closed", "Open it to use the teams panel"},
	original = {"Original login", "", "Teams panel"},
	entrando = {"Logging in", "", "Cancel"},
	cancelado = {"Login cancelled", "", "Try again", "Close client"},
	outro = {"Teams panel", "It is open in another client", "Use it here", "Original login"},
}

function WPAINEL_Mini(b)
	local m = WPAINEL.modo
	if m == "original" then WPAINEL_Original(false)
	elseif m == "entrando" then WPAINEL_Pedir("p_cancelar", WPAINEL.eu.conta)
	elseif m == "cancelado" and b == 1 then WPAINEL_Pedir("p_denovo")
	elseif m == "cancelado" then WCONTA_Pedir("fechar", "team panel")
	elseif m == "outro" and b == 1 then WPAINEL_Pedir("p_controle")
	elseif m == "outro" then WPAINEL_Original(true) end
end

function WPAINEL_Original(sim)
	WPAINEL.original = sim or nil
	WCONTA_Log("teams panel: original login " .. (sim and "shown" or "hidden"))
	WPAINEL_Tick(0)
end

-- ===== quadro de login do jogo fora da tela
function WPAINEL_Login()
	local ok, frm = pcall(uiGetglobal, "layLogin.frmLogin")
	if ok then return frm end
	return nil
end

function WPAINEL_Esconder(sim)
	local frm = WPAINEL_Login()
	if frm == nil then return end
	if sim then
		local x, y, w = uiGetWidgetRect(frm)
		if x and w and x > WPAINEL_FORA / 2 then        -- na tela (1a vez, ou o jogo centralizou de novo)
			WPAINEL.lugar = {x, y, w}
			pcall(function() frm:MoveTo(WPAINEL_FORA, y) end)
		end
	elseif WPAINEL.lugar then
		local l = WPAINEL.lugar
		WPAINEL.lugar = nil
		pcall(function() frm:MoveTo(l[1], l[2]) end)
	end
end

-- onde o quadro de login estaria
function WPAINEL_LoginLugar()
	if WPAINEL.lugar then return WPAINEL.lugar[1], WPAINEL.lugar[2], WPAINEL.lugar[3] end
	local frm = WPAINEL_Login()
	if frm == nil then return nil end
	return uiGetWidgetRect(frm)
end

-- area do jogo na tela. v3.1: o layLogin NAO serve: ele tem 10000x10000 no client (o painel ia para x 4500, fora da tela)
function WPAINEL_Tamanho()
	local ok, x, y, w, h = pcall(uiGetGameViewRect)
	if ok and w and h and w >= 300 and h >= 200 and w < 9000 then return x or 0, y or 0, w, h end
	local lx, ly, lw = WPAINEL_LoginLugar()          -- sem a funcao: o login fica no meio da tela
	if lx and lw then
		w = 2 * lx + lw
		return 0, 0, w, math.floor(w * 0.7)
	end
	return nil
end

-- a janela esta mesmo dentro da tela? So entao o login do jogo pode sair
function WPAINEL_NaTela(f)
	local vx, vy, vw, vh = WPAINEL_Tamanho()
	local x, y, w, h = uiGetWidgetRect(f)
	if vw == nil or x == nil or w == nil or h == nil or not WCONTA_Visivel(f) then return false end
	return w > 50 and h > 50 and x >= vx - 10 and y >= vy - 10 and x + 200 < vx + vw and y + 60 < vy + vh
end

function WPAINEL_Centro(f, larg, alt, chave)
	local x, y, w, h = WPAINEL_Tamanho()
	if w == nil then return end
	local sx, sy = uiGetWidgetRect(WCONTA.self)
	local nx = math.floor(math.max(0, (w - larg) / 2)) + (x or 0) - (sx or 0)
	local ny = math.floor(math.max(0, (h - alt) / 2)) + (y or 0) - (sy or 0)
	local c = nx .. "," .. ny
	if WPAINEL[chave] ~= c then
		WPAINEL[chave] = c
		pcall(function() f:MoveTo(nx, ny) end)
	end
end

-- chamada pelo WCONTA_Tick (5 vezes por segundo, so com a tela de login aberta)
function WPAINEL_Tick(dt)
	WPAINEL.t = WPAINEL.t + (dt or 0)
	WPAINEL_RecarregarFim()
	WPAINEL_JuntarFim()
	WPAINEL_AtualizarTick()
	if WPAINEL.t >= (WPAINEL.proxEst or 0) then
		WPAINEL.proxEst = WPAINEL.t + 0.8
		WPAINEL_LerEstado()
	end
	local m = WPAINEL_Modo()
	if m == nil then return end
	if m ~= WPAINEL.modo then
		WCONTA_Log("teams panel: " .. m)
		WPAINEL.modo, WPAINEL.sujo = m, true
		if m == "controle" then
			WPAINEL_LerTimes()
			WPAINEL.proxLista = 0
			if WPAINEL.time > table.getn(WPAINEL.times) then WPAINEL.time = 1 end
		end
	end
	local semQuadro = m ~= "bat" and m ~= "original" and m ~= "espera"
	local f, fm = WPAINEL_F(), SAPI.GetChild(WCONTA.self, "frmWPm")
	if f == nil or fm == nil then return end
	if m == "controle" then WPAINEL_Centro(f, 1000, 620, "posP") elseif semQuadro then WPAINEL_Centro(fm, 330, 104, "posM") end
	WCONTA_Mostrar(f, m == "controle")
	local cx = WPAINEL_CAIXA[m]
	WCONTA_Mostrar(fm, cx ~= nil)
	-- v3.1: o login do jogo so sai com a janela do painel de verdade na tela
	local fora = (m == "espera" and WPAINEL.lugar ~= nil)
	if semQuadro then
		fora = WPAINEL_NaTela(m == "controle" and f or fm)
		if not fora and not WPAINEL.avisouFora then
			WPAINEL.avisouFora = true
			local x, y, w, h = uiGetWidgetRect(m == "controle" and f or fm)
			local vx, vy, vw, vh = WPAINEL_Tamanho()
			WCONTA_Log("teams panel is off the screen (" .. tostring(x) .. "," .. tostring(y) .. " " .. tostring(w) .. "x" .. tostring(h) ..
				", view " .. tostring(vw) .. "x" .. tostring(vh) .. "): original login kept")
		end
	end
	WPAINEL_Esconder(fora)
	if cx then
		if not semQuadro then
			local x, y, w = WPAINEL_LoginLugar()
			local sx, sy = uiGetWidgetRect(WCONTA.self)
			local c = x and (math.floor(x + w / 2 - 165) .. "," .. math.floor(y - 116))
			if c and WPAINEL.posM ~= c then
				WPAINEL.posM = c
				pcall(function() fm:MoveTo(math.floor(x + w / 2 - 165) - (sx or 0), math.max(0, math.floor(y - 116)) - (sy or 0)) end)
			end
		end
		local e = WPAINEL.eu or {}
		local quem = (e.pers and e.pers ~= "" and e.pers) or ((e.conta or "") ~= "" and WPAINEL_ContaTxt(e.conta)) or ""
		local t1, t2 = cx[1], cx[2]
		if m == "entrando" then t1, t2 = "Logging in " .. quem, e.txt elseif m == "cancelado" then t2 = quem end
		WPAINEL_T("lbWPy1", t1, fm)
		WPAINEL_T("lbWPy2", t2, fm)
		for b = 1, 2 do
			WPAINEL_V("btWPy" .. b, cx[b + 2] ~= nil, fm)
			WPAINEL_T("btWPy" .. b, cx[b + 2] or "", fm)
		end
	end
	if m ~= "controle" then return end
	if WPAINEL.t >= (WPAINEL.proxLista or 0) then
		WPAINEL.proxLista = WPAINEL.t + 5
		WPAINEL_LerLista()
		WPAINEL_Preencher()
		if WPAINEL.sel then       -- o cartao pode ter mudado
			local s = WPAINEL.sel
			WPAINEL.sel = WPAINEL_Achar(s.conta, s.mundo, s.nome)
		else
			for _, p in ipairs(WPAINEL.lista) do if p.arq ~= "" then WPAINEL.sel = p; break end end
		end
		WPAINEL.sujo = true
	end
	local q = string.gsub(WCONTA_Texto(WPAINEL_W("ebWPq").w), "[%c%s]", "")
	if q ~= WPAINEL.busca then WPAINEL.busca, WPAINEL.topo, WPAINEL.sujo = q, 0, true end
	if WPAINEL.aviso and WPAINEL.t >= (WPAINEL.avisoAte or 0) then WPAINEL.aviso, WPAINEL.sujo = nil, true end
	if WPAINEL.t >= (WPAINEL.proxRot or 0) then        -- o que cada time esta fazendo
		WPAINEL.proxRot = WPAINEL.t + 2
		WPAINEL_ListaDesenhar()
		WPAINEL.sujo = true
	end
	if WPAINEL.jan == "wbWPa" then WPAINEL_SenhaMuda(WPAINEL_Dentro("wbWPa", "ebWPas")) end
	WPAINEL_Barrinha()
	if WPAINEL.sujo then WPAINEL_Desenhar() end
end
