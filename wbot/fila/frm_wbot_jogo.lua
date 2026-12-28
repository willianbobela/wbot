-- WBOT v2.258: mini game OFFLINE para passar o tempo na fila. Lua 5.0 (sem #, %, goto).
-- Pedido do usuario: um boss ficticio na Senior PK Arena; o nome comeca como "[GM]" (protesto bem humorado da comunidade
-- contra as filas) e o jogador pode trocar o nome e o retrato. E so desenho nesta tela: nada vai para o servidor e
-- nada do personagem muda.
-- WJOGO_Passo(dt) = as regras (sem tela, testada no simulador); WJOGO_Desenhar(pn) = a tela.
-- Regras: clique anda; perto do boss (WJOGO_ALC) bate sozinho; Strike, Heal e Dash com recarga. O boss persegue, bate de
-- perto, marca um quadrado no chao (sair antes de fechar) e solta 8 senhas da fila em volta; abaixo de metade da vida
-- fica mais rapido e chama "Queue +1". Venceu = proximo nivel.

WJOGO_LADO = 420
WJOGO_ALC = 95
WJOGO_VEL = 105
WJOGO_NB, WJOGO_NA, WJOGO_NT = 16, 4, 6        -- senhas (projeteis), ajudantes e numeros na tela
WJOGO_ROSTOS = {"ic_boss098", "ic_boss012", "ic_boss064", "ic_boss016", "ic_boss007", "ic_boss041", "ic_boss069", "ic_boss078",
	"ic_boss074", "ic_boss109", "ic_boss045", "ic_boss052", "ic_boss102", "ic_boss139", "ic_boss097"}
WJOGO_FALAS = {"Please wait...", "Queue +1", "Connection interrupted", "The server is full", "You are number 999",
	"Try again tomorrow", "Almost there... or not", "Back to the end of the line!", "Loading... 1%"}
WJOGO_CD = {golpe = 4, cura = 12, corre = 5}

WJOGO = WJOGO or {fase = "menu", nivel = 1, recorde = 0, nome = "[GM]", rosto = 1, rel = 0}

function WJOGO_Dist(ax, ay, bx, by) return math.sqrt((ax - bx) * (ax - bx) + (ay - by) * (ay - by)) end
function WJOGO_Lim(v, m) if v < m then return m elseif v > WJOGO_LADO - m then return WJOGO_LADO - m end return v end

function WJOGO_Num(x, y, t, cor)
	local J = WJOGO
	J.nums = J.nums or {}
	if table.getn(J.nums) >= WJOGO_NT then table.remove(J.nums, 1) end
	table.insert(J.nums, {x = x, y = y, t = t, ate = J.rel + 0.8})
end

function WJOGO_Fala(i)
	WJOGO.fala, WJOGO.falaAte = WJOGO_FALAS[i or math.random(table.getn(WJOGO_FALAS))], WJOGO.rel + 2.5
end

function WJOGO_Comecar(nivel)
	local J = WJOGO
	J.fase, J.nivel, J.rel, J.pausa = "luta", nivel or 1, 0, nil
	J.p = {x = 210, y = 350, hp = 100, max = 100, auto = 0, imune = 0}
	J.alvo = nil
	local v = 380 + 130 * (J.nivel - 1)
	J.b = {x = 210, y = 110, hp = v, max = v, soco = 1.5, area = 3, leque = 5, chama = 0}
	J.tiros, J.aj, J.nums, J.zona = {}, {}, {}, nil
	J.cd = {golpe = 0, cura = 0, corre = 0}
	WJOGO_Fala(1)
end

function WJOGO_Botao()
	local J = WJOGO
	if J.fase == "luta" then J.pausa = not J.pausa; return end
	WJOGO_Comecar(J.fase == "venceu" and J.nivel + 1 or (J.fase == "morreu" and J.nivel or 1))
end

function WJOGO_Pausar(sim)
	if WJOGO.fase == "luta" and sim then WJOGO.pausa = true end
end

function WJOGO_Andar(x, y)
	if WJOGO.fase == "luta" then WJOGO.alvo = {WJOGO_Lim(x, 14), WJOGO_Lim(y, 14)} end
end

-- dano no boss ou no ajudante mais perto que esteja ao alcance
function WJOGO_Bater(dano, alc)
	local J = WJOGO
	local p, melhor, md = J.p, nil, nil
	for _, a in ipairs(J.aj) do
		local d = WJOGO_Dist(p.x, p.y, a.x, a.y)
		if d <= alc and (md == nil or d < md) then melhor, md = a, d end
	end
	if WJOGO_Dist(p.x, p.y, J.b.x, J.b.y) <= alc and (md == nil or md > 45) then melhor = J.b end
	if melhor == nil then return false end
	melhor.hp = melhor.hp - dano
	WJOGO_Num(melhor.x, melhor.y - 34, "-" .. dano)
	return true
end

function WJOGO_Skill(qual)
	local J = WJOGO
	if J.fase ~= "luta" or J.pausa or J.cd[qual] > 0 then return false end
	local p = J.p
	if qual == "golpe" then
		if not WJOGO_Bater(30, WJOGO_ALC + 20) then return false end
	elseif qual == "cura" then
		if p.hp >= p.max then return false end
		p.hp = math.min(p.max, p.hp + 35)
		WJOGO_Num(p.x, p.y - 26, "+35")
	elseif qual == "corre" then
		local a = J.alvo
		local dx, dy
		if a and WJOGO_Dist(p.x, p.y, a[1], a[2]) > 6 then dx, dy = a[1] - p.x, a[2] - p.y
		else dx, dy = p.x - J.b.x, p.y - J.b.y end      -- parado: para longe do boss
		local d = math.max(1, math.sqrt(dx * dx + dy * dy))
		p.x, p.y = WJOGO_Lim(p.x + dx / d * 110, 14), WJOGO_Lim(p.y + dy / d * 110, 14)
		p.imune = 0.4
		if a and d <= 110 then J.alvo = nil end
	end
	J.cd[qual] = WJOGO_CD[qual]
	return true
end

function WJOGO_Ferir(dano)
	local p = WJOGO.p
	if p.imune > 0 then return end
	p.hp = p.hp - dano
	WJOGO_Num(p.x, p.y - 26, "-" .. dano)
end

function WJOGO_Ir(o, x, y, passo)
	local d = WJOGO_Dist(o.x, o.y, x, y)
	if d <= passo or d < 0.5 then o.x, o.y = x, y; return true end
	o.x, o.y = o.x + (x - o.x) / d * passo, o.y + (y - o.y) / d * passo
	return false
end

function WJOGO_Passo(dt)
	local J = WJOGO
	if J.fase ~= "luta" or J.pausa then return end
	if dt > 0.1 then dt = 0.1 end
	J.rel = J.rel + dt
	local p, b, n = J.p, J.b, J.nivel
	for k, v in pairs(J.cd) do if v > 0 then J.cd[k] = math.max(0, v - dt) end end
	p.imune = math.max(0, p.imune - dt)
	if J.alvo and WJOGO_Ir(p, J.alvo[1], J.alvo[2], WJOGO_VEL * dt) then J.alvo = nil end
	p.auto = p.auto - dt
	if p.auto <= 0 and WJOGO_Bater(7 + math.random(0, 3), WJOGO_ALC) then p.auto = 0.6 end
	-- boss
	local furia = b.hp < b.max / 2
	local vel = math.min(92, (furia and 58 or 44) + 3 * n)
	local db = WJOGO_Dist(p.x, p.y, b.x, b.y)
	if db > 40 then WJOGO_Ir(b, p.x, p.y, math.min(vel * dt, db - 38)) end
	b.soco, b.area, b.leque, b.chama = b.soco - dt, b.area - dt, b.leque - dt, b.chama - dt
	if b.soco <= 0 and db <= 46 then
		b.soco = 1.3
		WJOGO_Ferir(6 + 2 * n)
	end
	if b.area <= 0 and J.zona == nil then
		b.area = math.max(2.4, 5 - 0.25 * n)
		J.zona = {x = WJOGO_Lim(p.x, 55), y = WJOGO_Lim(p.y, 55), t = 1.2}
		WJOGO_Fala()
	end
	if J.zona then
		J.zona.t = J.zona.t - dt
		if J.zona.t <= 0 then
			if math.abs(p.x - J.zona.x) <= 55 and math.abs(p.y - J.zona.y) <= 55 then WJOGO_Ferir(20 + 4 * n) end
			J.zona = nil
		end
	end
	if b.leque <= 0 then
		b.leque = furia and 4.5 or 6.5
		local giro = math.random() * 0.78
		for i = 0, 7 do
			if table.getn(J.tiros) < WJOGO_NB then
				local a = giro + i * 0.7854
				table.insert(J.tiros, {x = b.x, y = b.y, vx = math.cos(a) * 110, vy = math.sin(a) * 110})
			end
		end
	end
	for i = table.getn(J.tiros), 1, -1 do
		local t = J.tiros[i]
		t.x, t.y = t.x + t.vx * dt, t.y + t.vy * dt
		local bateu = WJOGO_Dist(t.x, t.y, p.x, p.y) < 15
		if bateu then WJOGO_Ferir(6 + n) end
		if bateu or t.x < 8 or t.y < 8 or t.x > WJOGO_LADO - 8 or t.y > WJOGO_LADO - 8 then table.remove(J.tiros, i) end
	end
	if furia and b.chama <= 0 then
		b.chama = 13
		for i = 1, 2 do
			if table.getn(J.aj) < WJOGO_NA then
				table.insert(J.aj, {x = WJOGO_Lim(b.x + (i * 2 - 3) * 60, 20), y = WJOGO_Lim(b.y - 30, 20), hp = 22 + 4 * n, soco = 1})
			end
		end
		WJOGO_Fala(2)
	end
	for i = table.getn(J.aj), 1, -1 do
		local a = J.aj[i]
		if a.hp <= 0 then table.remove(J.aj, i)
		else
			local d = WJOGO_Dist(a.x, a.y, p.x, p.y)
			if d > 24 then WJOGO_Ir(a, p.x, p.y, math.min(62 * dt, d - 22)) end
			a.soco = a.soco - dt
			if a.soco <= 0 and d <= 28 then a.soco = 1.4; WJOGO_Ferir(3 + math.floor(n / 2)) end
		end
	end
	for i = table.getn(J.nums), 1, -1 do
		local q = J.nums[i]
		q.y = q.y - 30 * dt
		if J.rel > q.ate then table.remove(J.nums, i) end
	end
	if b.hp <= 0 then
		b.hp, J.fase = 0, "venceu"
		if n > J.recorde then J.recorde = n; WJOGO_Gravar() end
	elseif p.hp <= 0 then
		p.hp, J.fase = 0, "morreu"
	end
end

-- ===== nome, retrato e recorde (ui/wbot_jogo.txt)
function WJOGO_Gravar()
	local J = WJOGO
	local ok, f = pcall(io.open, (WLOGIN_DIR or "ui/") .. "wbot_jogo.txt", "w")
	if not ok or not f then return end
	f:write("nome=" .. J.nome .. "\nrosto=" .. J.rosto .. "\nrecorde=" .. J.recorde .. "\n")
	f:close()
end

function WJOGO_Carregar()
	local J = WJOGO
	J.lido = true
	local ok, f = pcall(io.open, (WLOGIN_DIR or "ui/") .. "wbot_jogo.txt", "r")
	if not ok or not f then return end
	for l in f:lines() do
		local _, _, k, v = string.find(string.gsub(l, "\r$", ""), "^(%w+)=(.*)$")
		if k == "nome" and v ~= "" then J.nome = v end
		if k == "rosto" and WJOGO_ROSTOS[tonumber(v) or 0] then J.rosto = tonumber(v) end
		if k == "recorde" then J.recorde = tonumber(v) or 0 end
	end
	f:close()
end

function WJOGO_Rosto(d)
	local J, n = WJOGO, table.getn(WJOGO_ROSTOS)
	J.rosto = math.mod(J.rosto - 1 + d + n, n) + 1
	J.cache = nil
	WJOGO_Gravar()
end

-- botao "Name": usa o que esta na caixa (vazia = volta a [GM])
function WJOGO_Nome()
	local J = WJOGO
	local w = J.pn and SAPI.GetChild(J.pn, "ebWJn")
	local ok, t = pcall(function() return w:getText() end)
	if not ok or type(t) ~= "string" then return end
	t = string.gsub(t, "[%c=]", "")
	t = string.gsub(string.gsub(t, "^%s+", ""), "%s+$", "")
	if t == "" then t = "[GM]"; pcall(function() w:SetText(t) end) end
	J.nome = string.sub(t, 1, 20)
	WJOGO_Gravar()
end

-- ===== tela
function WJOGO_Clique(self)
	local mx, my = uiGetMousePosition()
	local x, y = uiGetWidgetRect(self)
	if mx and x then WJOGO_Andar(mx - x, my - y) end
end

-- cada objeto: o lugar de verdade e lido na tela (uiGetWidgetRect) e corrigido. v2.259: antes guardava a conta de onde
-- ele estaria; com duas copias do painel (a fila caiu e voltou) uma estragava a conta da outra e o boss saia da tela
function WJOGO_Por(pn, nome, x, y, w, h)
	local J = WJOGO
	J.w = J.w or {}
	local o = J.w[nome]
	if o == nil then
		local wd = SAPI.GetChild(pn, nome)
		if wd == nil then return end
		o = {wd = wd}
		J.w[nome] = o
	end
	if x == nil then
		if o.v ~= false then o.wd:Hide(); o.v = false end
		return o
	end
	if w then
		w, h = math.max(1, math.floor(w)), math.floor(h)
		if o.w ~= w or o.h ~= h then o.w, o.h = w, h; o.wd:SetSize(w, h) end
	end
	local wx, wy = uiGetWidgetRect(o.wd)
	if wx and J.ax then
		local dx, dy = math.floor(J.ax + x - wx + 0.5), math.floor(J.ay + y - wy + 0.5)
		if dx ~= 0 or dy ~= 0 then o.wd:MoveTo_Offset(dx, dy) end
	end
	if o.v ~= true then o.wd:Show(); o.v = true end
	return o
end

function WJOGO_Txt(pn, nome, t)
	local J = WJOGO
	J.txt = J.txt or {}
	if J.txt[nome] == t then return end
	J.txt[nome] = t
	local w = SAPI.GetChild(pn, nome)
	if w then w:SetText(t) end
end

function WJOGO_Imagens(pn)
	local J = WJOGO
	if J.cache then return end
	J.cache = true
	local function por(nome, img)
		local w = SAPI.GetChild(pn, nome)
		local ok, im = pcall(SAPI.GetImage, img)
		if w and ok and im and im ~= 0 then w:SetBackgroundImage(im); return true end
		return false
	end
	for q = 0, 3 do
		for _, f in ipairs({"minimap/sn001/sn001_008009_%d", "scene/texture/minimap/sn001/sn001_008009_%d",
			"minimap/sn001/sn001_008009_%d.dds", "scene/texture/minimap/sn001/sn001_008009_%d.dds"}) do
			if por("lbWJc" .. q, string.format(f, q)) then break end
		end
	end
	por("lbWJboss", WJOGO_ROSTOS[J.rosto])
	local D = WCARTAO and WCARTAO.dados
	por("lbWJeu", (D and WCARTAO_CLASSE and WCARTAO_CLASSE[D.chave or ""]) or "ic_fm_head")
	for i = 1, WJOGO_NA do por("lbWJa" .. i, "ic_boss007") end
end

function WJOGO_Desenhar(pn)
	local J = WJOGO
	local X, Y = 8, 30           -- canto da arena no painel
	J.ax, J.ay = uiGetWidgetRect(pn)
	WJOGO_Imagens(pn)
	WJOGO_Txt(pn, "lbWJt", J.nome .. " - level " .. J.nivel .. "    best: " .. J.recorde)
	local b, p = J.b, J.p
	local luta = J.fase ~= "menu" and b ~= nil
	if luta then
		WJOGO_Por(pn, "lbWJboss", X + b.x - 26, Y + b.y - 26)
		WJOGO_Por(pn, "lbWJbn", X + b.x - 80, Y + b.y - 52)
		WJOGO_Txt(pn, "lbWJbn", J.nome)
		WJOGO_Por(pn, "lbWJbf", X + 60, Y + 8)
		WJOGO_Por(pn, "lbWJbv", X + 61, Y + 9, 298 * math.max(0, b.hp) / b.max, 8)
		WJOGO_Por(pn, "lbWJeu", X + p.x - 14, Y + p.y - 14)
		local D = WCARTAO and WCARTAO.dados
		WJOGO_Por(pn, "lbWJpn", X + p.x - 60, Y + p.y - 39)
		WJOGO_Txt(pn, "lbWJpn", D and D.nome or "You")        -- o personagem mostrado no cartao
		WJOGO_Por(pn, "lbWJpf", X + p.x - 21, Y + p.y - 22)
		WJOGO_Por(pn, "lbWJpv", X + p.x - 20, Y + p.y - 21, 40 * math.max(0, p.hp) / p.max, 4)
	else
		for _, n in ipairs({"lbWJbn", "lbWJbf", "lbWJbv", "lbWJeu", "lbWJpn", "lbWJpf", "lbWJpv"}) do WJOGO_Por(pn, n) end
		WJOGO_Por(pn, "lbWJboss", X + 184, Y + 90)
	end
	local z = luta and J.zona
	if z then
		WJOGO_Por(pn, "lbWJz", X + z.x - 55, Y + z.y - 55)
		local s = 110 * (1 - math.max(0, z.t) / 1.2)           -- o quadrado de dentro cresce ate fechar
		WJOGO_Por(pn, "lbWJz2", X + z.x - s / 2, Y + z.y - s / 2, s, s)
	else WJOGO_Por(pn, "lbWJz"); WJOGO_Por(pn, "lbWJz2") end
	for i = 1, WJOGO_NB do
		local t = luta and J.tiros[i]
		if t then WJOGO_Por(pn, "lbWJs" .. i, X + t.x - 6, Y + t.y - 6) else WJOGO_Por(pn, "lbWJs" .. i) end
	end
	for i = 1, WJOGO_NA do
		local a = luta and J.aj[i]
		if a then WJOGO_Por(pn, "lbWJa" .. i, X + a.x - 11, Y + a.y - 11) else WJOGO_Por(pn, "lbWJa" .. i) end
	end
	for i = 1, WJOGO_NT do
		local q = luta and J.nums[i]
		if q then
			WJOGO_Por(pn, "lbWJd" .. i, X + math.max(0, math.min(370, q.x - 25)), Y + math.max(0, q.y - 8))
			WJOGO_Txt(pn, "lbWJd" .. i, q.t)
		else WJOGO_Por(pn, "lbWJd" .. i) end
	end
	if luta and J.fase == "luta" and J.fala and J.rel < J.falaAte then
		WJOGO_Por(pn, "lbWJf", X + math.max(0, math.min(220, b.x - 100)), Y + math.max(22, b.y - 74))
		WJOGO_Txt(pn, "lbWJf", '"' .. J.fala .. '"')
	else WJOGO_Por(pn, "lbWJf") end
	local m, bt = "", "Start"
	if J.fase == "menu" then m = "Beat " .. J.nome .. " while you wait!  Click to walk, get close to attack."
	elseif J.fase == "venceu" then m, bt = J.nome .. " is down!  Queue -1", "Next level"
	elseif J.fase == "morreu" then m, bt = "Connection interrupted... try again!", "Try again"
	elseif J.pausa then m, bt = "Paused", "Resume"
	else bt = "Pause" end
	if m ~= "" then WJOGO_Por(pn, "lbWJm", X + 10, Y + 190) else WJOGO_Por(pn, "lbWJm") end
	WJOGO_Txt(pn, "lbWJm", m)
	WJOGO_Txt(pn, "btWJi", bt)
	local function rot(nome, txt, k)
		local c = J.cd and J.cd[k] or 0
		WJOGO_Txt(pn, nome, c > 0 and (txt .. " " .. math.ceil(c)) or txt)
	end
	rot("btWJ1", "Strike", "golpe")
	rot("btWJ2", "Heal", "cura")
	rot("btWJ3", "Dash", "corre")
end

function WJOGO_Tick(pn, delta)
	local J = WJOGO
	if J.pn ~= pn then
		J.pn, J.w, J.txt, J.cache = pn, nil, nil, nil        -- tela nova: as posicoes recomecam do XML
		if not J.lido then WJOGO_Carregar() end
		local w = SAPI.GetChild(pn, "ebWJn")
		if w then pcall(function() w:SetText(J.nome) end) end
	end
	if WCARTAO and WCARTAO.painel ~= "jogo" then return end
	if WLOGIN_NaFila and not WLOGIN_NaFila() then WJOGO_Pausar(true); return end     -- a fila acabou
	WJOGO_Passo((tonumber(delta) or 33) / 1000)
	WJOGO_Desenhar(pn)
end

-- chamada pelo OnUpdate do painel. A fila que cai e volta carrega outro painel e o velho continua vivo: so o mais novo joga
function WJOGO_Quadro(pn, delta)
	if pn.wjGer == nil then
		WJOGO_GER = (WJOGO_GER or 0) + 1
		pn.wjGer = WJOGO_GER
	end
	if pn.wjGer ~= WJOGO_GER then return end
	local ok, e = pcall(WJOGO_Tick, pn, delta)
	if not ok and WJOGO_ERRO ~= tostring(e) then
		WJOGO_ERRO = tostring(e)
		if WCONTA_Log then pcall(WCONTA_Log, "mini game error: " .. WJOGO_ERRO) end
	end
end
