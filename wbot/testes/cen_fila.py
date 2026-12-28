"""Cenarios da caixa da fila (v2.258): cartao do personagem e mini game. A tela e montada do proprio frm_wbot_fila1.xml.
    python testes/cen_fila.py      -> tambem desenha previa/fila_cartao.png e previa/fila_jogo.png"""
import os
import re
import sys
import time
import xml.etree.ElementTree as ET

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)
from cen_login import AmbFalso, Relatorio, _lua, _pasta_client, _respostas  # noqa: E402

FILA = os.path.join(AQUI, "..", "fila")
TELA = r"""
W = {}; RAIZ = {}
local M = {}; M.__index = M
function M:Show() self.v = true end
function M:Hide() self.v = false end
function M:getVisible() return self.v end
function M:SetText(t) assert(type(t) == "string" or type(t) == "number", "SetText"); self.txt = t end
function M:getText() return self.txt end
function M:getName() return self.nome end
function M:SetSize(w, h) self.w, self.h = w, h end
function M:MoveTo_Offset(x, y) self.x, self.y = self.x + x, self.y + y end
function M:SetNormalImage(i) self.img = i end
function M:SetBackgroundImage(i) self.img = i end
function M:SetHintRichText(t) self.dica = t end
function M:SetHintText(t) self.dica = t end
function M:getChecked() return self.marcado == true end
for _, n in ipairs({"SetCameraEye", "SetCameraLookAt", "SetCameraUp"}) do M[n] = function() end end
for _, n in ipairs({"SetModel", "LoadSkin", "LinkModel", "LinkSubModel"}) do
  M[n] = function(self, a, b, c, d) self.m3d = (self.m3d or "") .. n .. "(" .. tostring(a) .. "," .. tostring(b) .. "," .. tostring(c) .. ")" end
end
function NOVO(pai, nome, x, y, w, h, v, txt)
  local o = setmetatable({pai = pai, nome = nome, x = x, y = y, w = w, h = h, v = v, txt = txt, f = {}}, M)
  if pai then pai.f[nome] = o end
  W[nome] = o
  return o
end
SAPI = {GetChild = function(p, n) return p.f[n] end, GetImage = function(n) return n end}
function uiGetWidgetRect(o) local x, y, q = o.x, o.y, o.pai; while q do x, y, q = x + q.x, y + q.y, q.pai end; return x, y, o.w, o.h end
function uiGetglobal(n) if n == "laySelectChar.frmGameWatting" then return W.frm end if n == "laySelectChar" then return LAY end return nil end
NROLE = 0
function uiCharGetRoleCount() return NROLE end
function uiSendTestEvent(e) end
MX, MY = 0, 0
function uiGetMousePosition() return MX, MY end
"""


def _tela(d, copias=1):
    """Lua com os widgets do XML; devolve (L, [nomes na ordem de desenho])"""
    L = _lua()
    L.execute(TELA)
    L.execute('NOVO(nil, "frm", 362, 234, 300, 300, true); LAY = setmetatable({v = true}, getmetatable(W.frm))')
    raiz = ET.fromstring(re.sub(r"<Scripts>.*?</Scripts>", "", open(os.path.join(FILA, "frm_wbot_fila1.xml"), encoding="utf-8").read(), flags=re.S))
    ordem = []

    def por(e, pai):
        x, y, w, h = (int(v) for v in e.get("Location").split(","))
        n = e.get("Name")
        L.globals().NOVO(L.eval("W")[pai], n, x, y, w, h, e.get("Show") != "false", e.get("Text"))
        ordem.append((n, e))
        for f in e:
            if f.get("Location"):
                por(f, n)
    por(raiz, "frm")
    if copias > 1:                       # a fila caiu e voltou: o jogo carrega o painel de novo; o velho continua vivo
        L.execute("VELHO = {}; for k, v in pairs(W) do VELHO[k] = v end")
        ordem.clear()
        por(raiz, "frm")
    for n in ("frm_wbot_contas.lua", "frm_wbot_fila.lua", "frm_wbot_cartao.lua", "frm_wbot_jogo.lua"):
        L.execute(open(os.path.join(FILA, n), encoding="latin-1").read())
    L.globals().WCONTA_DIR = d
    L.globals().WLOGIN_DIR = d
    L.execute("WCARTAO_Novo(); function SEG(n) for i = 1, n do WCARTAO_Tick(W.wbWLogin) end end")
    return L, ordem


CARTAO = "\n".join([
    "v\t1", "nome\tAKG", "mundo\tRuby Lotus (NEW)", "nivel\t72", "classe\tmonge\tMonk", "hora\t%d", "lugar\t2\t117\t-139\tSnake Cave",
    "item\t0\t123\tSky Robe\tic_a\t<b>Sky Robe</b>\\n+10", "item\t5\t558\tBlue Chain\tic_b\t",
    "m3d\tSetModel\tn12", "m3d\tLoadSkin\tshead\ts3", "m3d\tDeleta\tn1", "time\t%d",
    "membro\tAKG04\t70\tFairy\t0", "membro\tDeeJay\t71\tTamer\t1", "fim"]) + "\n"


def fila_cartao():
    """v2.258 (pedido do usuario): na fila nao da para saber o que vai logar."""
    import wbot_login as WL
    r = Relatorio("Fila: cartao do personagem que vai entrar")
    cli = _pasta_client()
    ui = os.path.join(cli, "ui")
    d = ui.replace(os.sep, "/") + "/"
    mundo = "Ruby Lotus (NEW)"
    for i, p in enumerate(("Velho", "Char30", "Alt")):
        os.makedirs(os.path.join(cli, "misc", "account", "gama", mundo, p))
        a = os.path.join(cli, "misc", "account", "gama", mundo, p, "client_user.ini")
        open(a, "w").close()
        os.utime(a, (1000 + i, 1000 + i))
    agora = int(time.time())
    with open(d + "wbot_card_Ruby_Lotus__NEW__Char30.txt", "w") as f:
        f.write(CARTAO % (agora - 7200, agora - 10000))
    amb = AmbFalso(cli)
    G = WL.Gerente(amb)
    D = 0x20001000
    G.passo(100.0, {7: (1, D)})
    L, _ = _tela(d)
    ficha = L.eval("WCONTA.ficha")
    n = amb.e.ler(D + 12, 1)[0]
    amb.e.escrever(D + 0x10, b"MS\t" + ficha.encode() + b"\t-\t\0")
    amb.e.escrever(D + 12, bytes([(n + 1) & 0xFF]))
    G.passo(101.0, {7: (1, D)})
    C = G.cli[7]
    C.conta = "gama"
    C.ult_mundo["gama"] = mundo
    L.execute("SEG(1)")
    r.checa(L.eval("W.lbWKt.txt") == "Which character? Open WBOT.bat", "sem resposta do WBOT.bat: diz o que falta")
    r.checa(L.eval("W.wbWLCard.v") and L.eval("W.frm.w") == 748, "o cartao abre sozinho e a caixa cresce")
    G.passo(102.0, {7: (1, D)})
    resp = _respostas(ui, ficha)
    r.checa(resp and resp[-1][0] == "cartao" and [x.split(">")[0] for x in resp[-1][3:]] == ["Alt", "Char30", "Velho"],
            "WBOT.bat: conta, mundo e personagens, o ultimo primeiro (%s)" % resp[-1:])
    L.execute("WCONTA_Respostas(); SEG(2)")
    r.checa(L.eval("W.lbWKt.txt") == "Last played (you choose): Alt" and "Fills by itself" in L.eval("W.lbWKv2.txt") and L.eval("W.lbWKr.img") == 0,
            "sem marca: mostra o ultimo que jogou; sem dados avisa (%s)" % L.eval("W.lbWKt.txt"))
    r.checa(abs(L.eval("W.frm.x") + 374 - 512) <= 1, "a caixa continua no centro (x %s)" % L.eval("W.frm.x"))
    r.checa(L.eval("W.lbWLv.txt") == "WBOT v" + L.eval("WCONTA_VERSAO"), "versao na caixa da fila (%s)" % L.eval("W.lbWLv.txt"))
    with open(d + "wbot_Char30.cfg", "w") as f:
        f.write("WBotEntra=1\nWBotEntraT=5\n")
    L.execute("SEG(1)")
    r.checa(L.eval("W.lbWKt.txt") == "Will enter: Char30", "marcado no Auto enter: e esse que vai entrar (%s)" % L.eval("W.lbWKt.txt"))
    r.checa(L.eval("W.lbWKn.txt") == "Char30  Lv 72" and L.eval("W.btWK0.img") == "ic_a" and L.eval("W.btWK5.img") == "ic_b"
            and L.eval("W.btWK8.img") == 0, "nome, nivel e as pecas no lugar")
    r.checa("gama" not in L.eval("W.lbWKc.txt") and mundo in L.eval("W.lbWKc.txt") and L.eval("W.btWKc.txt") == "Show",
            "conta escondida por padrao (%s)" % L.eval("W.lbWKc.txt"))
    L.execute("WCARTAO_ContaClique()")
    r.checa("Account: gama " in L.eval("W.lbWKc.txt") and L.eval("W.btWKc.txt") == "Hide", "botao mostra a conta")
    L.execute("WCARTAO.verConta = nil; SEG(1)")
    r.checa("gama" in L.eval("W.lbWKc.txt"), "a escolha fica guardada")
    L.execute("WCARTAO_ContaClique(); WCARTAO.verConta = nil; SEG(1)")
    r.checa("gama" not in L.eval("W.lbWKc.txt"), "e volta a esconder")
    L.execute("WCARTAO_Dica(W.btWK0); WCARTAO_Dica(W.btWK8)")
    r.checa(L.eval("W.btWK0.dica") == "<b>Sky Robe</b>\n+10" and L.eval("W.btWK8.dica") == "Boots: empty", "dica de cada item")
    r.checa([L.eval("W.lbWKv%d.txt" % i) for i in (1, 2, 3)] == ["Snake Cave", "117, -139", "2 h ago"], "onde foi visto e ha quanto tempo")
    r.checa(L.eval("W.lbWKg1.txt") == "Char18" and L.eval("W.lbWKg2.txt") == "* Char12" and L.eval("W.lbWKg3.txt") == "",
            "ultimo time (so os outros; * = lider)")
    r.checa(not L.eval("W.mvWK.v") and L.eval("W.lbWKr.v"), "3D desligado: retrato da classe")
    L.execute("W.cbWK3.marcado = true; WCARTAO_3D(W.cbWK3); SEG(1)")
    r.checa(L.eval("W.mvWK.v") and L.eval("W.mvWK.m3d") == "SetModel(12,nil,nil)LoadSkin(head,3,nil)",
            "3D ligado a mao: so os metodos conhecidos (%s)" % L.eval("W.mvWK.m3d"))
    L.execute("WCARTAO_Passar(1)")
    r.checa(L.eval("W.lbWKt.txt") == "Another character: Velho", "setas mostram os outros da conta (%s)" % L.eval("W.lbWKt.txt"))
    L.execute("WLOGIN_REATIVAR = 'Alt'; WCARTAO.mao = nil; SEG(1)")
    r.checa(L.eval("W.lbWKt.txt") == "Will enter (reconnecting): Alt", "volta da queda: o personagem dela")
    L.execute("WCARTAO_Painel('cartao')")
    r.checa(L.eval("W.frm.w") == 300 and not L.eval("W.wbWLCard.v"), "fechado: a caixa volta a 300x300")
    r.checa(C.contas.cartoes("gama", "../x") == [] and C.contas.cartoes("", mundo) == [], "conta/mundo desconhecidos: lista vazia")
    r.checa(L.eval("WCARTAO_Ler('../wbot_senhas.txt')") is None, "so le arquivo da propria pasta")
    return r


JOGADOR = r"""
-- joga sozinho: foge do quadrado e das senhas, fica ao alcance do boss
function JOGA(seg, esperto)
  local t = 0
  while t < seg and WJOGO.fase == "luta" do
    local J, p, b = WJOGO, WJOGO.p, WJOGO.b
    if esperto then
      local z = J.zona
      if z and math.abs(p.x - z.x) < 62 and math.abs(p.y - z.y) < 62 then
        if J.alvo == nil then
          local dx = (p.x >= z.x) and 1 or -1
          if p.x > 350 then dx = -1 elseif p.x < 70 then dx = 1 end
          WJOGO_Andar(z.x + dx * 75, p.y)
        end
        if z.t < 0.3 then WJOGO_Skill("corre") end
      elseif J.alvo == nil then
        local d = WJOGO_Dist(p.x, p.y, b.x, b.y)
        if d < 60 then
          local a = math.atan2(p.y - b.y, p.x - b.x) + 0.7
          WJOGO_Andar(b.x + math.cos(a) * 88, b.y + math.sin(a) * 88)
        elseif d > 92 then WJOGO_Andar(b.x + (p.x - b.x) / d * 85, b.y + (p.y - b.y) / d * 85) end
      end
      if p.hp < 60 then WJOGO_Skill("cura") end
      WJOGO_Skill("golpe")
    end
    WJOGO_Passo(0.033); t = t + 0.033
  end
  return t
end
"""


def fila_jogo():
    """v2.258 (pedido do usuario): mini game offline na fila; boss "[GM]", nome e retrato a escolha."""
    r = Relatorio("Fila: mini game do [GM]")
    ui = os.path.join(_pasta_client(), "ui")
    d = ui.replace(os.sep, "/") + "/"
    L, _ = _tela(d)
    L.execute(JOGADOR)
    L.execute("function SO_LUA() error('servidor') end; for _, n in ipairs({'uiPost', 'uiCharEnterGame', 'uiCharSelectRole'}) do _G[n] = SO_LUA end")
    L.execute("SEG(1); WCARTAO_Painel('jogo'); WJOGO_Tick(W.wbWLJogo, 33)")
    r.checa(L.eval("W.wbWLJogo.v") and not L.eval("W.wbWLCard.v") and L.eval("W.frm.h") == 522, "botao Mini game abre so o jogo")
    r.checa(L.eval("W.ebWJn.txt") == "[GM]" and "[GM]" in L.eval("W.lbWJm.txt"), "o boss comeca como [GM]")
    r.checa(L.eval("W.lbWJc0.img") is not None and L.eval("W.lbWJboss.img") == "ic_boss098", "arena e retrato do client")
    # caixa: nome e retrato
    L.execute("W.ebWJn.txt = '  Queue Boss=1 '; WJOGO_Nome(); WJOGO_Rosto(-1); WJOGO_Tick(W.wbWLJogo, 33)")
    r.checa(L.eval("WJOGO.nome") == "Queue Boss1" and L.eval("W.lbWJboss.img") == "ic_boss097", "nome e retrato trocados")
    L.execute("WJOGO.nome, WJOGO.rosto = '?', 1; WJOGO_Carregar()")
    r.checa(L.eval("WJOGO.nome") == "Queue Boss1" and L.eval("WJOGO.rosto") == 15, "ficam guardados")
    L.execute("W.ebWJn.txt = ''; WJOGO_Nome()")
    r.checa(L.eval("WJOGO.nome") == "[GM]", "caixa vazia volta a [GM]")
    # clique anda ate o ponto
    L.execute("WJOGO_Botao(); local x, y = uiGetWidgetRect(W.btWJarena); MX, MY = x + 100, y + 300; WJOGO_Clique(W.btWJarena)")
    L.execute("for i = 1, 50 do WJOGO_Tick(W.wbWLJogo, 33) end")
    r.checa(abs(L.eval("WJOGO.p.x") - 100) < 2 and abs(L.eval("WJOGO.p.y") - 300) < 2, "clique no chao anda ate la")
    r.checa(abs(L.eval("W.lbWJeu.x") - (8 + L.eval("WJOGO.p.x") - 14)) <= 1, "o desenho acompanha")
    r.checa(L.eval("W.lbWJpn.txt") == "You", "nome em cima do jogador")
    L.execute("WCARTAO.dados = {nome = 'Char30'}; WJOGO_Tick(W.wbWLJogo, 33)")
    r.checa(L.eval("W.lbWJpn.txt") == "Char30", "com cartao: o nome do personagem")
    L.execute("WCARTAO_Painel('cartao'); HP = WJOGO.b.hp; T = WJOGO.rel; WJOGO_Passo(1)")
    r.checa(L.eval("WJOGO.pausa") and L.eval("T == WJOGO.rel"), "outro painel = jogo em pausa")
    L.execute("WCARTAO_Painel('jogo'); WJOGO_Botao(); W.frm.v = false; WJOGO_Tick(W.wbWLJogo, 33)")
    r.checa(L.eval("WJOGO.pausa"), "a fila acabou = pausa")
    L.execute("W.frm.v = true")
    # equilibrio
    def series(nivel, esperto, n=30):
        v, ts = 0, []
        for s in range(n):
            L.execute("math.randomseed(%d); WJOGO_Comecar(%d)" % (s + 1, nivel))
            ts.append(L.eval("JOGA(180, %s)" % ("true" if esperto else "false")))
            v += L.eval("WJOGO.fase") == "venceu"
        return v, sum(ts) / n
    v1, t1 = series(1, True)
    v5, t5 = series(6, True)
    p1, tp = series(1, False)
    r.checa(v1 >= 25, "nivel 1: quem desvia vence (%d de 30, %.0f s)" % (v1, t1))
    r.checa(p1 <= 10, "nivel 1: parado perde (vence %d de 30, %.0f s)" % (p1, tp))
    r.checa(v5 < v1, "nivel 6 e mais dificil (%d de 30, %.0f s)" % (v5, t5))
    L.execute("WJOGO_Comecar(1); WJOGO.b.hp = 1; WJOGO.p.x, WJOGO.p.y = 210, 170; WJOGO.recorde = 0; JOGA(3, true); WJOGO_Tick(W.wbWLJogo, 33)")
    r.checa("is down!  Queue -1" in L.eval("W.lbWJm.txt") and L.eval("W.btWJi.txt") == "Next level"
            and "recorde=1" in open(d + "wbot_jogo.txt").read(), "vitoria: mensagem, proximo nivel e recorde guardado")
    L.execute("WJOGO_Botao()")
    r.checa(L.eval("WJOGO.nivel") == 2 and L.eval("WJOGO.fase") == "luta", "proximo nivel")
    # muito tempo de tela: nada quebra
    L.execute("for i = 1, 6000 do if WJOGO.fase ~= 'luta' then WJOGO_Botao() end WJOGO_Tick(W.wbWLJogo, 33) end")
    r.checa(True, "3 min de tela sem erro")
    fonte = open(os.path.join(FILA, "frm_wbot_jogo.lua"), encoding="latin-1").read()
    r.checa(not re.search(r"uiSendTestEvent|uiPost|uiChat|uiChar", fonte), "o jogo nao chama nada que fale com o servidor")
    return r


def fila_jogo_duas_copias():
    """v2.259 (25/12, client da Char9): "o boss do mini game apareceu e sumiu": a fila caiu e voltou, o jogo tinha 2
    copias do painel e as duas moviam os desenhos com a conta uma da outra."""
    r = Relatorio("Fila: mini game com a fila carregada 2 vezes")
    d = os.path.join(_pasta_client(), "ui").replace(os.sep, "/") + "/"
    L, _ = _tela(d, copias=2)
    L.execute(r"""
    function QUADRO()
      for _, w in ipairs({VELHO.wbWLJogo, W.wbWLJogo}) do WJOGO_Quadro(w, 33) end
    end
    if WJOGO_Quadro == nil then WJOGO_Quadro = WJOGO_Tick end          -- como era na v2.258
    function FORA()
      local x, y = uiGetWidgetRect(W.lbWJboss); local ax, ay = uiGetWidgetRect(W.btWJarena)
      return x < ax - 30 or y < ay - 30 or x > ax + 420 or y > ay + 420
    end
    """)
    L.execute("SEG(1); WCARTAO_Painel('jogo'); QUADRO(); WJOGO_Botao()")
    fora = 0
    for _ in range(300):
        L.execute("QUADRO(); if WJOGO.p then WJOGO.p.hp = 100; WJOGO.b.hp = WJOGO.b.max end")
        fora += bool(L.eval("FORA() or not W.lbWJboss.v"))
    r.checa(fora == 0, "o boss fica dentro da arena (%d de 300 quadros fora)" % fora)
    x, y = L.eval("W.lbWJboss.x"), L.eval("W.lbWJboss.y")
    r.checa(abs(x - (8 + L.eval("WJOGO.b.x") - 26)) <= 1 and abs(y - (30 + L.eval("WJOGO.b.y") - 26)) <= 1, "e no lugar certo")
    # o jogo (ou outra coisa) mexeu o desenho: volta ao lugar
    L.execute("W.lbWJboss.x = W.lbWJboss.x + 700; QUADRO()")
    r.checa(not L.eval("FORA()"), "tirado do lugar: volta no quadro seguinte")
    r.checa(L.eval("W.lbWJbv.w") > 200, "barra de vida do painel novo")
    L.execute("WJOGO_Passo = function() error('teste') end; QUADRO(); QUADRO()")
    lq = open(d + "wbot_lq_" + L.eval("WCONTA.ficha") + ".txt").read()
    r.checa(lq.count("mini game error") == 1, "erro vai para o log do WBOT.bat, uma vez (%s)" % lq.strip()[-90:])
    return r


def cartao_sem_wbot():
    """v2.262 (print do usuario): Char40 jogou a tarde com o WBOT fechado e o cartao da fila ficou vazio. O
    frm_wbot_sys.lua (carregado em todo client ao entrar no mundo) grava com o mesmo codigo, sem criar globais WBOT*."""
    r = Relatorio("Cartao gravado com o WBOT fechado")
    d = os.path.join(_pasta_client(), "ui").replace(os.sep, "/") + "/"
    with open(os.path.join(AQUI, "..", "src", "56_cartao.lua"), "rb") as f, open(d + "frm_wbot_grava.lua", "wb") as g:
        g.write(f.read())
    L, _ = _tela(d)
    L.execute(r"""
    WLOGIN_MUNDO_ATUAL = "Ruby Lotus (NEW)"
    LAY.v = false
    EV_PARTY_QC = 4
    EV_EQUIP_PART_CLOTHING, EV_EQUIP_PART_MAINTRUMP = 3, 0
    function uiGetMyInfo(k) if k == "Role" then return "Char40", EV_PARTY_QC elseif k == "Exp" then return 33 end end
    function uiWorldMap_GetSelfCurSceneInfo() return 1, 303.4, -405.2 end
    function uiWorldMap_GetCurrentZoneInfo() return {Name = "Stone City"} end
    function uiItemGetCurEquipItemByPart(p) return 900 + p, 500 + p end
    function uiItemGetItemClassInfoByTableIndex(c) return {Name = "Item " .. c, Icon = "ic_" .. c} end
    RICO = newproxy()
    function uiItemGetEquipedItemHintByPart(p) PARTE = p; return RICO end
    function uiTeamGetMemberInfo(i) if i == 1 then return 1, 7, true, 0, true, 0, "Char9", 47, nil end end
    function uiSendTestEvent() end
    SISW = NOVO(nil, "wbWSys", 0, 0, 1, 1, true)
    local eb = NOVO(SISW, "ebCardDica", 0, 0, 600, 20, false)
    function eb:SetRichText(h) assert(h == RICO); self.txt = "Item da parte " .. PARTE .. "\nDefense +10" end
    """)
    L.execute(open(os.path.join(FILA, "frm_wbot_sys.lua"), encoding="latin-1").read())
    L.execute("for i = 1, 40 do WSYS_Tick(SISW, 500) end")
    arq = d + "wbot_card_Ruby_Lotus__NEW__Char40.txt"
    r.checa(os.path.exists(arq), "gravado sem o WBOT (%s)" % L.eval("WSYS.erroCartao"))
    r.checa(not L.eval("WBOT ~= nil or WBOT_CartaoTick ~= nil or WBOT_CFG_DIR ~= nil or WBOT_Filho ~= nil"), "nenhuma global WBOT criada")
    L.execute("D = WCARTAO_Ler('wbot_card_Ruby_Lotus__NEW__Char40.txt')")
    r.checa(L.eval("D and D.nivel") == 33 and L.eval("D.chave") == "assassino" and L.eval("D.lugar.nome") == "Stone City", "nivel, classe e lugar")
    r.checa(L.eval("D.itens[0].dica") == "Item da parte 3\nDefense +10" and L.eval("D.itens[5].nome") == "Item 500",
            "itens com a descricao (objeto do jogo -> texto): %r" % L.eval("D.itens[0].dica"))
    r.checa(L.eval("D.time[1].nome") == "Char9" and L.eval("D.time[1].lider"), "time")
    # com o WBOT aberto quem grava e ele
    os.remove(arq)
    L.execute("WBOT_CartaoTick = function() end; for i = 1, 400 do WSYS_Tick(SISW, 500) end")
    r.checa(not os.path.exists(arq), "WBOT aberto: o sys nao grava")
    return r


TODOS = [fila_cartao, fila_jogo, fila_jogo_duas_copias, cartao_sem_wbot]


if __name__ == "__main__":
    for f in TODOS:
        x = f()
        print("[%s] %s" % ("ok" if x.ok else "FALHOU", x.nome))
        print("\n".join(x.linhas))
