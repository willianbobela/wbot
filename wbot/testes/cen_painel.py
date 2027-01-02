"""Cenarios do painel de times (v3.0): fila/frm_wbot_painel.lua + frm_wbot_contas.lua no Lua de teste, com os controles
tirados do proprio desenho (painel_xml.py), e o WBOT.bat de verdade (wbot_login.Gerente) com clients de mentira."""
import os
import sys
import time

from cen_login import AQUI, AmbFalso, Relatorio, _lua, _pasta_client

sys.path.insert(0, os.path.join(AQUI, ".."))
import painel_xml  # noqa: E402

M = "Ruby Lotus (NEW)"

LUA_W = r"""
TODOS = {}
function NOVO(nome, x, y, w, h, vis, txt, pai)
    local o = {nome = nome, vis = vis, txt = txt or "", r = {x, y, w, h}, filhos = {}, chk = false, pai = pai}
    function o:getVisible() return self.vis end
    function o:Show() self.vis = true end
    function o:Hide() self.vis = false end
    function o:SetText(t) assert(type(t) == "string", self.nome .. ": SetText"); self.txt = t end
    function o:getText() return self.txt end
    function o:MoveTo(a, b) self.r[1], self.r[2] = a, b end
    function o:SetFocus() end
    function o:getChecked() return self.chk end
    function o:SetChecked(v) self.chk = v end
    function o:SetBackgroundImage(i) self.img = i end
    function o:SetNormalImage(i) self.img = i end
    function o:SetHintText(t) self.dica = t end
    for _, m in ipairs({"SetModel","LoadSkin","LinkModel","LinkSubModel","SetCameraEye","SetCameraLookAt","SetCameraUp","StartTurnModel","StopTurnModel","SetTurnSpeed"}) do
        o[m] = function(self, ...) self.m3d = (self.m3d or 0) + 1 end
    end
    -- barra de rolagem do jogo: SetData(min, max, valor, passo), getValue
    function o:SetStep() end
    function o:SetValuePerPage(n) self.pagina = n end
    function o:SetData(a, b, v) self.min, self.max, self.valor = a, b, v; if WPAINEL_Barrinha then WPAINEL_Barrinha() end end
    function o:getValue() return self.valor or 0 end
    if pai then pai.filhos[nome] = o end
    TODOS[nome] = o
    return o
end
-- medidas lidas do client oficial (29/12): o layLogin tem 10000x10000 e a tela 1024x768
LAY = NOVO("layLogin", 0, 0, 10000, 10000, true)
FRM = NOVO("frmLogin", 365, 344, 294, 220, true)
VISTA = {0, 0, 1024, 768}
function uiGetGameViewRect() return VISTA[1], VISTA[2], VISTA[3], VISTA[4] end
CAMPOS = {edtUsername = NOVO("edtUsername", 0, 0, 1, 1, true), edtPassword = NOVO("edtPassword", 0, 0, 1, 1, true)}
SELF = NOVO("wbWConta", 0, 0, 1, 1, true)
NOVO("frmWC", 0, 0, 170, 460, false, "", SELF); NOVO("frmWCm", 0, 0, 170, 26, false, "", SELF)
SAPI = {GetChild = function(w, n) return w.filhos[n] end, GetImage = function(n) return "img:" .. n end}
function uiGetglobal(n)
    if n == "layLogin" then return LAY end
    if n == "layLogin.frmLogin" then return FRM end
    local _, _, c = string.find(n, "^layLogin%.frmLogin%.(.+)$")
    return c and CAMPOS[c]
end
function uiGetWidgetRect(w) if w and w.r then return w.r[1], w.r[2], w.r[3], w.r[4] end end
MOUSE = {100, 300}
function uiGetMousePosition() return MOUSE[1], MOUSE[2] end
EVENTOS = {}
function uiSendTestEvent(e) table.insert(EVENTOS, e); if TESTE_EVENTO then TESTE_EVENTO(e) end end
function uiClientMsg() end
"""


class Tela:
    """A tela de login de um client: os controles do painel + o Lua. ui = pasta ui/ de teste."""

    def __init__(self, ui, nimbus=False):
        self.L = L = _lua()
        L.execute(LUA_W)
        N = L.globals().NOVO
        p, m = painel_xml.tudo()
        for nome, w, h, ws in (("frmWP", painel_xml.LARG, painel_xml.ALT, p), ("frmWPm", 330, 104, m)):
            f = N(nome, 0, 0, w, h, False, "", L.globals().SELF)
            self.por(N, f, ws)
        d = ui.replace(os.sep, "/") + "/"
        L.globals().WCONTA_DIR = d
        L.globals().WLOGIN_DIR = d
        if nimbus:
            L.execute("WCONTA_NIMBUS = true")
        for n in ("frm_wbot_contas.lua", "frm_wbot_fila.lua", "frm_wbot_cartao.lua", "frm_wbot_painel.lua"):
            L.execute(open(os.path.join(AQUI, "..", "fila", n), encoding="latin-1").read())

    def por(self, N, pai, ws):
        for tipo, nome, x, y, w, h, k in ws:
            o = N(nome, x, y, w, h, bool(k.get("ver", True)), k.get("txt") or "", pai)
            if tipo == "wg":
                self.por(N, o, k["filhos"])

    def tick(self, n=1):
        for _ in range(n):
            self.L.execute("WCONTA_Tick(SELF, 200)")

    def t(self, nome):
        return self.L.globals().TODOS[nome].txt

    def v(self, nome):
        return self.L.globals().TODOS[nome].vis

    def sit(self, base):
        for s in "gyrz":
            if self.v(base + s):
                return s, self.t(base + s)
        return None

    def __call__(self, cod):
        return self.L.execute(cod)


def pasta(contas, senhas=True, cartoes=()):
    """contas = [(conta, [personagens])]"""
    cli = _pasta_client()
    ui = os.path.join(cli, "ui")
    for conta, ps in contas:
        os.makedirs(os.path.join(cli, "misc", "account", conta), exist_ok=True)
        for x in ps:
            d = os.path.join(cli, "misc", "account", conta, M, x)
            os.makedirs(d)
            open(os.path.join(d, "client_user.ini"), "w").close()
    if senhas:
        with open(os.path.join(ui, "wbot_senhas.txt"), "w") as f:
            f.write("".join("%s\tSenha%s\n" % (c, c) for c, _ in contas))
        with open(os.path.join(ui, "wbot_contas_senha.txt"), "w") as f:
            f.write("".join(c + "\n" for c, _ in contas))
    for nome, nv, cl, clt in cartoes:
        with open(os.path.join(ui, "wbot_card_Ruby_Lotus__NEW__%s.txt" % nome), "w") as f:
            f.write("v\t1\nnome\t%s\nmundo\t%s\nnivel\t%d\nclasse\t%s\t%s\nhora\t%d\nlugar\t1\t316\t-546\tStone City\n"
                    "avisos\t%d\t60\t%d\t5\t9\t13\tSC 2/3\n"
                    "item\t0\t133\tOrchid Battle Dress\tic_idb003\t\nitem\t5\t57\tMyth Blue Pearl\tic_iwbb05\t\n"
                    "m3d\tSetModel\tspb\nm3d\tLoadSkin\tshead\tsapb01\ntime\t%d\nmembro\tAKG\t49\tMonk\t1\nfim\n"
                    % (nome, M, nv, cl, clt, time.time() - 7200, 0 if nome == "Char21" else 12, 0 if nome == "Char18" else 40, time.time() - 7200))
    return cli, ui


class Mundo:
    """O WBOT.bat (Gerente) com clients de mentira. A Tela do client 1 (controle) e de verdade; os outros so avisam onde
    estao: self.onde[pid] = 'login' | 'lista' | 'fila' | 'pers' | 'jogo'."""

    def __init__(self, contas, **k):
        import wbot_login as WL
        self.WL = WL
        self.cli, self.ui = pasta(contas, **k)
        self.amb = AmbFalso(self.cli)
        self.amb.titulos = {}
        self.G = WL.Gerente(self.amb)
        self.t = 100.0
        self.vivos, self.onde, self.campo, self.vistos = {}, {}, {}, {}
        self.velhos = set()             # clients com o Lua de antes do painel na tela
        self.senhas = []
        self.tela = Tela(self.ui)
        self.abre(1)
        self.tela.L.globals().TESTE_EVENTO = self.evento
        self.ficha1 = self.tela.L.eval("WCONTA.ficha")

    def D(self, pid):
        return 0x20000000 + pid * 0x1000

    def abre(self, pid, onde="login"):
        self.vivos[pid] = (1, self.D(pid))
        self.onde[pid] = onde

    def fecha(self, pid):
        self.vivos.pop(pid, None)
        self.onde.pop(pid, None)

    def evento(self, e):
        """uiSendTestEvent do client 1: o texto e os contadores que o WBOT.bat le."""
        D, m = self.D(1), self.amb.e
        if e.startswith("WBOTE"):
            m.escrever(D + 0x10, e[5:].encode("latin-1") + b"\0")
        elif len(e) == 5 and "A" <= e[4] <= "P":
            i = D + ord(e[4]) - 65
            m.escrever(i, bytes([(m.ler(i, 1)[0] + 1) & 0xFF]))

    def respostas(self, pid):
        ficha = "f%d" % pid
        try:
            ls = [l.rstrip("\n").split("\t") for l in open(os.path.join(self.ui, "wbot_r_%s.txt" % ficha), encoding="utf-8")]
        except OSError:
            return []
        v = self.vistos.get(pid, -1)
        novos = [l[1:] for l in ls if int(l[0]) > v]
        if ls:
            self.vistos[pid] = int(ls[-1][0])
        return novos

    def passa(self, s):
        """s segundos: a tela de verdade (5x/s) e os avisos dos outros (2x/s)."""
        for k in range(int(s * 5)):
            self.t += 0.2
            for i in range(1, len(self.amb.abertos) + 1):       # clients que o WBOT.bat abriu
                if 900 + i not in self.vistos and 900 + i not in self.vivos and 900 + i not in getattr(self.amb, "fechados", []):
                    self.vistos[900 + i] = -1
                    self.abre(900 + i)
            for pid in getattr(self.amb, "fechados", []):
                self.fecha(pid)
            if 1 in self.vivos and self.onde[1] == "login":
                self.tela.tick()
            for pid in list(self.vivos):
                if pid == 1 or self.onde[pid] == "jogo":
                    continue
                if (k + pid) % 3 == 0:
                    o = self.onde[pid]
                    txt = ("ML\tf%d\t%s%s" % (pid, self.campo.get(pid, ""), "" if pid in self.velhos else "\tP")) if o == "login" else \
                        "MS\tf%d\t%s\t%s" % (pid, {"lista": "L", "fila": "-F", "pers": "-"}[o], M if o == "lista" else "")
                    n = self.amb.e.ler(self.D(pid) + 12, 1)[0]
                    self.amb.e.escrever(self.D(pid) + 0x10, txt.encode() + b"\0")
                    self.amb.e.escrever(self.D(pid) + 12, bytes([(n + 1) & 0xFF]))
            self.G.passo(self.t, self.vivos)

    def estado(self):
        return [l.rstrip("\n").split("\t") for l in open(os.path.join(self.ui, "wbot_estado.txt"))]

    def pid_de(self, conta):
        for pid, c in self.G.cli.items():
            x = (c.tent or {}).get("conta") or (c.cancelado or ("",))[0] or c.conta
            if pid != 1 and x == conta and pid in self.vivos:
                return pid

    def entra(self, conta, pers):
        """O client da conta passa por tudo e entra no jogo."""
        pid = self.pid_de(conta)
        self.amb.titulos[pid] = M
        for o in ("lista", "pers", "jogo"):
            self.onde[pid] = o
            self.passa(6 if o != "pers" else 4)
        self.G.cli[pid].pers = pers
        self.passa(2)
        return pid


CONTAS = [("alfa", ["Char30", "Velho"]), ("beta", ["Char18"]), ("gama", ["Char21"]), ("delta", ["Char23"]), ("zeta", [])]
CARTOES = [("Char30", 49, "monge", "Monk"), ("Char18", 47, "fada", "Fairy"), ("Char21", 47, "fada", "Fairy")]


def painel_times():
    r = Relatorio("Painel de times: lista, filtros, times, 3D")
    w = Mundo(CONTAS, cartoes=CARTOES)
    T = w.tela
    w.passa(2)
    w.passa(20)
    r.checa(T.v("frmWP") and not T.v("frmWPm") and not T.v("frmWC") and not T.v("frmWCm"), "client parado no login vira o de controle e mostra o painel")
    r.checa(T.L.eval("FRM.r[1]") < -1000, "quadro de login do jogo fora da tela")
    r.checa(T.L.eval("TODOS.frmWP.r[1]") == 12 and T.L.eval("TODOS.frmWP.r[2]") == 74, "painel no meio da tela do jogo, nao do layLogin (%s, %s)" %
            (T.L.eval("TODOS.frmWP.r[1]"), T.L.eval("TODOS.frmWP.r[2]")))
    r.checa(T.t("lbWPen") == "5 accounts / 5 chars", "contagem (%s)" % T.t("lbWPen"))
    r.checa(T.t("lbWPc1t") == "- Account 1" and T.t("btWPvc") == "Show accounts" and "alfa" not in str([T.t("lbWPc%dt" % i) for i in range(1, 12)]), "v3.21: contas escondidas ao abrir (%s)" % T.t("lbWPc1t"))
    T("WPAINEL_VerConta()"); w.passa(1)
    r.checa(T.t("btWPvc") == "Hide accounts" and T.t("btWPmc") == "Hide account" and T.t("lbWPc1t") == "- alfa" and T.v("lbWPp2n") and T.v("lbWPp2r") and not T.v("lbWPp1r"), "conta e personagens embaixo dela")
    nomes = [T.t("lbWPp%dn" % i) for i in range(1, 12) if T.v("lbWPp%dn" % i)]
    r.checa(sorted(nomes) == ["(new character)", "Char30", "Char18", "Char21", "Char23", "Velho"], "todos os personagens (%s)" % nomes)
    r.checa(T.t("lbWPmn") == "Char30" and T.v("mvWP") and T.L.eval("TODOS.mvWP.m3d") > 3 and T.L.eval("TODOS.btWPi0.img") == "img:ic_idb003", "boneco e itens de quem tem cartao")
    r.checa("Bag 12 free" in T.t("lbWPv4") and "Gear 9/13" in T.t("lbWPv4") and "SC 2/3" in T.t("lbWPv5"), "bolsa, pocoes, gear e quests (%s | %s)" % (T.t("lbWPv4"), T.t("lbWPv5")))
    T("WPAINEL_VerConta()"); w.passa(1)
    r.checa(T.t("lbWPc1t") == "- Account 1", "esconde de novo")
    r.checa("Stone City" in T.t("lbWPv1") and "h ago" in T.t("lbWPv2") and "hidden" in T.t("lbWPmc"), "visto por ultimo; conta escondida")
    T("TODOS.ebWPq.txt = 'akg0'"); w.passa(1)
    r.checa(T.t("lbWPen") == "3 accounts / 3 chars", "busca (%s)" % T.t("lbWPen"))
    T("WPAINEL_Limpar(); WPAINEL_Filtro('classe', 1)"); w.passa(1)
    r.checa(T.t("btWPfc") == "Fairy" and T.t("lbWPen") == "2 accounts / 2 chars", "filtro de classe")
    T("WPAINEL_Limpar(); WPAINEL_Linha(1)"); w.passa(1)
    r.checa(T.t("lbWPc1t") == "+ Account 1" and T.t("lbWPc2t") == "- Account 2", "clique na conta fecha a lista dela")
    T("WPAINEL_Linha(1)")

    def linha(nome):
        for i in range(1, 12):
            if T.v("lbWPp%dn" % i) and T.t("lbWPp%dn" % i) == nome:
                return i
    # times
    r.checa(T.sit("lbWPp%dh" % linha("Char18")) == ("r", "no HP potion") and T.sit("lbWPp%dh" % linha("Char21")) == ("r", "bag full")
            and T.sit("lbWPp%dh" % linha("Char30")) == ("y", "gear 9/13"), "avisos na lista")
    T("WPAINEL_Mais(%d)" % linha("Char30")); w.passa(1)
    r.checa(T.t("lbWPt1n") == "1. TEAM 1" and T.t("lbWPm1_1L") == "* Char30", "o + cria o 1o time; o 1o e o lider")
    T("WPAINEL_Mais(%d)" % linha("Velho")); w.passa(1)
    r.checa("same account" in T.t("lbWPd1") and not T.v("btWPm1_2"), "mesma conta no mesmo time: recusa (%s)" % T.t("lbWPd1"))
    for n in ("Char18", "Char21"):
        T("WPAINEL_Mais(%d)" % linha(n))
    w.passa(1)
    r.checa(T.t("lbWPt1r") == "Char18 no HP potion, Char21 bag full", "avisos do time (%s)" % T.t("lbWPt1r"))
    T("WPAINEL_Lider(1, 2)"); w.passa(1)
    r.checa(T.t("lbWPm1_2L") == "* Char18" and T.t("lbWPm1_1n") == "Char30", "trocar o lider")
    lt = open(os.path.join(w.ui, "wbot_times.txt")).read().split("\n")[0].split("\t")
    r.checa(lt[4] == "Char18" and lt[6].isdigit(), "grava a hora da escolha, para mudar no jogo (%s)" % lt)
    r.checa(T.t("lbWPp%dt" % linha("Char18")) == "T1", "etiqueta do time na lista")
    T("WPAINEL_TimeNovo()"); T("WPAINEL_Mais(%d)" % linha("Char23")); w.passa(1)
    r.checa(T.t("lbWPm2_1L") == "* Char23", "2o time recebe quem e posto depois")
    ts = w.G.contas[w.ui].times()
    r.checa([len(x["m"]) for x in ts] == [3, 1] and ts[0]["lider"] == "Char18" and ts[0]["m"][1] == ("beta", M, "Char18"), "o WBOT.bat le os times (%s)" % ts)
    T("WPAINEL_TimeEditar(2); TODOS.ebWPbn.txt = 'Farm'; WPAINEL_TimeNome()"); w.passa(1)
    r.checa(T.t("lbWPt2n") == "2. Farm" and not T.v("wbWPb"), "renomear")
    T("WPAINEL_TimeEditar(2); WPAINEL_TimeSubir()"); w.passa(1)
    r.checa(T.t("lbWPt1n") == "2. Farm" and T.t("lbWPt2n") == "1. TEAM 1", "subir: o numero do TEAM 1 nao muda (%s)" % T.t("lbWPt1n"))
    T("WPAINEL_TimeApagar()"); w.passa(1)
    r.checa(T.v("wbWPc") and "Delete" in T.L.eval("SAPI and WPAINEL_W('lbWPc_1').t"), "apagar pede confirmacao")
    w.passa(1)
    T("WPAINEL_ConfirmarFim(true)"); w.passa(1)
    r.checa(T.t("lbWPt1n") == "1. TEAM 1" and T.v("lbWPt2v"), "2o clique apaga")
    r.checa(T.v("btWPr1_1") and not T.v("btWPm1_1"), "o X sempre na linha; Stop / Enter so quando servem")
    T("WPAINEL_Tirar(1, 1)"); w.passa(1)
    r.checa(T.t("lbWPm1_1L") == "* Char18" and T.t("lbWPm1_2n") == "Char21" and not T.v("btWPm1_3"), "X tira do time")
    # memoria do bot
    with open(os.path.join(w.ui, "wbot_Char30.cfg"), "w") as f:
        f.write("WBotTMem_Ruby_Lotus__NEW_=Char30;;11:Char18,12:Char23\n")
    T("WPAINEL_DaMemoria()"); w.passa(1)
    r.checa(T.t("lbWPt2n") == "2. TEAM Char30" and T.t("lbWPm2_1L") == "* Char30" and T.t("lbWPm2_3n") == "Char23", "times da memoria do bot")
    T("WPAINEL_DaMemoria()"); w.passa(1)
    r.checa(T.v("lbWPt2s") and "No new team" in T.t("lbWPd1"), "nao repete")
    T2 = Tela(w.ui)
    T2("WPAINEL_LerTimes()")
    r.checa(T2.L.eval("table.getn(WPAINEL.times)") == 2 and T2.L.eval("WPAINEL.times[2].m[3].nome") == "Char23", "times guardados no arquivo")
    r.checa(not [x for x in w.amb.logs if "error" in x], "sem erro (%s)" % [x for x in w.amb.logs if "error" in x][:2])
    return r


def painel_conta():
    r = Relatorio("Painel de times: conta e senha com asteriscos")
    w = Mundo(CONTAS, senhas=False)
    T = w.tela
    w.passa(22)
    r.checa(T.t("lbWPc1p") == "no password", "conta sem senha avisa")
    T("WPAINEL_Conta('')")
    T("TODOS.ebWPac.txt = 'nova1'")
    e = "TODOS.ebWPas"
    for ch in "S3nh*a":
        T("%s.txt = %s.txt .. '%s'; WPAINEL_SenhaMuda(%s)" % (e, e, ch, e))
    r.checa(T.t("ebWPas") == "******" and T.L.eval("WPAINEL.senha") == "S3nh*a", "aparece com * e as letras ficam guardadas (%s)" % T.L.eval("WPAINEL.senha"))
    T("%s.txt = '****'; WPAINEL_SenhaMuda(%s); %s.txt = '****XY'; WPAINEL_SenhaMuda(%s)" % (e, e, e, e))
    r.checa(T.L.eval("WPAINEL.senha") == "S3nhXY" and T.t("ebWPas") == "******", "apagar e colar (%s)" % T.L.eval("WPAINEL.senha"))
    T("WPAINEL_ContaSalvar()"); w.passa(1)
    r.checa(open(os.path.join(w.ui, "wbot_senhas.txt")).read() == "nova1\tS3nhXY\n" and not T.v("wbWPa"), "salva em texto comum e fecha")
    r.checa(w.G.contas[w.ui].senha("nova1") == "S3nhXY" and T.L.eval("WPAINEL.senha") == "", "o WBOT.bat le; nada fica na tela")
    r.checa("nova1" not in T.t("lbWPd1"), "o aviso de senha salva nao mostra a conta (%s)" % T.t("lbWPd1"))
    T("WPAINEL_VerConta()"); w.passa(1)
    r.checa(any(T.v("lbWPc%dt" % i) and "nova1" in T.t("lbWPc%dt" % i) for i in range(1, 12)), "conta nova na lista")
    T("WPAINEL_Conta('nova1')"); T("WPAINEL_ContaTirar()"); w.passa(1)
    r.checa(open(os.path.join(w.ui, "wbot_senhas.txt")).read() == "" and
            not any(T.v("lbWPc%dt" % i) and "nova1" in T.t("lbWPc%dt" % i) for i in range(1, 12)), "Hide tira a conta e apaga a senha")
    r.checa(not [x for x in w.amb.logs if "XY" in x or "S3nh" in x], "senha nunca vai para o log")
    # sem WBOT.bat
    T3 = Tela(w.ui)
    T3.tick(40)
    r.checa(not T3.v("frmWP") and T3.v("frmWPm") and "WBOT.bat is closed" == T3.t("lbWPy1") and T3.L.eval("FRM.r[1]") == 365, "WBOT.bat fechado: login original na tela e aviso")
    # erro no painel: o login original volta sozinho
    w.tela("WPAINEL_Desenhar = function() error('quebrou') end; WPAINEL.sujo = true")
    w.passa(5)
    r.checa(w.tela.L.eval("FRM.r[1]") == 365 and not T.v("frmWP") and (T.v("frmWCm") or T.v("frmWC")), "erro no painel: volta o login original e a lista antiga")
    TN = Tela(w.ui, nimbus=True)
    TN.tick(10)
    r.checa(not TN.v("frmWP") and not TN.v("frmWPm") and (TN.v("frmWCm") or TN.v("frmWC")), "client Nimbus continua com a lista antiga")
    return r


def _time(w, nomes):
    T = w.tela
    T("WPAINEL_TimeNovo()")
    for conta, n in nomes:
        T("WPAINEL_Selecionar(WPAINEL_Achar('%s', '%s', '%s')); WPAINEL_Mais()" % (conta, M, n))


def painel_entrar():
    r = Relatorio("Painel de times: entrar com o time, cancelar em cada fase, fechar")
    w = Mundo(CONTAS, cartoes=CARTOES)
    T = w.tela
    w.passa(22)
    _time(w, [("beta", "Char18"), ("alfa", "Velho"), ("gama", "Char21"), ("delta", "Char23")])
    T("WPAINEL_Lider(1, 2)")
    T("WPAINEL_TimeEntrar(1)")
    w.passa(1)
    r.checa(T.sit("lbWPm1_1h")[1] in ("opening", "waiting to open") and T.t("btWPm1_1") == "Stop", "situacao ao vivo (%s)" % (T.sit("lbWPm1_1h"),))
    r.checa(w.G.cli[1].tent is None, "o client de controle nunca entra")

    def ativo():
        return {l.split("\t")[1]: l.rstrip("\n").split("\t")[2:] for l in open(os.path.join(w.ui, "wbot_time_ativo.txt"))}
    A0 = ativo()
    ident = T.L.eval("WPAINEL.times[1].id")
    r.checa(sorted(A0) == ["Char18", "Char21", "Char23", "Velho"] and all(v[0] == ident for v in A0.values()), "time ativo de cada um gravado (%s)" % A0)
    # ao chegar no mundo o WBOT abre sozinho; o "+ Start" do personagem nao vale
    T("""EVENTOS = {}; WLOGIN_ALVO = "Velho"; WLOGIN_MUNDO_ATUAL = "%s"; WLOGIN_Chegou("Velho")""" % M)
    ev = list(T.L.globals().EVENTOS.values())
    r.checa("WBOTR" in ev and T.L.eval("WBOT_ENTRA_PEDIDO") is None, "no mundo: abre o WBOT, sem Start (%s)" % ev)
    T("EVENTOS = {}; WLOGIN_ALVO = 'Char30'; WLOGIN_Chegou('Char30')")
    r.checa("WBOTR" not in list(T.L.globals().EVENTOS.values()), "personagem fora do time: como antes")
    # 1. cancelar quem ainda nem abriu (o ultimo da fila)
    ultimo = w.G.abrir_fila[-1][0] if w.G.abrir_fila else None
    T("WPAINEL_Vaga(1, 4)"); w.passa(1)
    r.checa(ultimo == "delta" and all(x[0] != "delta" for x in w.G.abrir_fila), "cancela antes de abrir")
    w.passa(14)
    ordem = [x for x in w.amb.logs if "opened a new client" in x]
    r.checa(len(ordem) == 3 and "for alfa" in ordem[0], "3 clients, o lider primeiro (%s)" % [x.split("for ")[1][:6] for x in ordem])
    pa, B = w.pid_de("alfa"), dict(getattr(w.amb, "barra", {}))
    r.checa(B.get(str(pa)) == (1, "Velho") and "1" not in B, "barra do Windows por time ja no login, antes de entrar no jogo (%s)" % B)
    r.checa(T.sit("lbWPm1_4h") == ("z", "offline") or "ago" in T.sit("lbWPm1_4h")[1], "o cancelado volta a offline (%s)" % (T.sit("lbWPm1_4h"),))
    # entra com o personagem ESCOLHIDO (a conta alfa tem dois)
    pid = w.pid_de("alfa")
    w.onde[pid] = "lista"; w.passa(6)
    w.onde[pid] = "pers"; w.passa(4)
    rs = w.respostas(pid)
    r.checa(["jogar", "Velho", "P"] in rs, "personagem escolhido no painel, nao o ultimo que jogou (%s)" % rs)
    w.amb.titulos[pid] = M
    w.onde[pid] = "jogo"; w.passa(6)
    w.G.cli[pid].pers = "Velho"; w.passa(2)
    r.checa(T.sit("lbWPm1_2h") == ("g", "in game") and T.t("lbWPt1q").startswith("1/4"), "no jogo (%s)" % (T.sit("lbWPm1_2h"),))
    # 2. fila do servidor com numero, e cancelar nela
    p2 = w.pid_de("beta")
    w.onde[p2] = "lista"; w.passa(6)
    w.onde[p2] = "fila"
    w.amb.e.escrever(w.D(p2) + w.WL.D_FILA, (312).to_bytes(4, "little"))
    w.passa(100)
    r.checa(T.sit("lbWPm1_1h") == ("y", "queue 312") and "1 in queue" in T.t("lbWPro"), "numero da fila, sem desistir em 100 s (%s)" % (T.sit("lbWPm1_1h"),))
    # 3. outro no login; cancela o time todo
    p3 = w.pid_de("gama")
    w.respostas(p2)
    r.checa(not T.L.eval("WPAINEL_TimeFechar or WPAINEL_TimeCancelar") and "btWPt1b" not in open(painel_xml.ALVO, encoding="utf-8").read(), "v3.18: sem Cancel login / Close team no time")
    T("WPAINEL_Pedir('p_cancelar', 'beta', 'gama')"); w.passa(2)
    r.checa(["cancelar"] in w.respostas(p2), "na fila: manda sair para o login")
    r.checa(T.sit("lbWPm1_2h") == ("g", "in game") and pid in w.vivos, "quem ja esta no jogo fica")
    w.onde[p2] = "login"; w.passa(60)
    r.checa(T.sit("lbWPm1_1h") == ("z", "cancelled") and T.t("btWPm1_1") == "Enter", "cancelado: parado no login (%s)" % (T.sit("lbWPm1_1h"),))
    r.checa(p2 in w.vivos and p3 in w.vivos and w.G.cli[p2].tent is None and w.G.cli[p3].tent is None, "clients ficam abertos e nao tentam de novo")
    n = len(w.amb.abertos)
    A1 = ativo()
    # 4. completar o time: usa os clients parados
    T("WPAINEL_TimeEntrar(1)"); w.passa(5)
    r.checa(w.G.cli[p2].tent and w.G.cli[p3].tent and len(w.amb.abertos) == n + 1, "Complete team usa os clients parados e abre so o que falta (%d)" % (len(w.amb.abertos) - n))
    r.checa(sorted((w.G.cli[p2].tent["conta"], w.G.cli[p3].tent["conta"])) == ["beta", "gama"], "cada um na conta certa")
    A2 = ativo()
    r.checa(A2["Velho"][2] == A0["Velho"][2] and A1["Velho"][1] == A0["Velho"][1], "Complete team: quem ja joga no time nao tem o bot mexido (%s)" % A2["Velho"])
    # 5. cancelar e nao conseguir sair da fila = fecha
    w.onde[p2] = "fila"; w.passa(2)
    T("WPAINEL_TodosCancelar()"); w.passa(40)
    r.checa(p2 not in w.vivos and not any("opening a new one" in x for x in w.amb.logs), "nao saiu da fila em 25 s: fecha o client, sem reabrir")
    # 6. fechar o time
    w.amb.fechados = []
    # pergunta em outra janela (Delete team): No nao faz; clique duplo nao confirma
    T("WPAINEL_TimeEditar(1); WPAINEL_TimeApagar()"); w.passa(1)
    r.checa(T.v("wbWPc") and T.L.eval("WPAINEL_W('btWPc_1').t") == "Yes, delete", "Delete team pergunta antes, em outra janela")
    T("WPAINEL_ConfirmarFim(false)"); w.passa(1)
    r.checa(not T.v("wbWPc") and T.L.eval("WPAINEL.conf") is None and T.t("lbWPt1n") == "1. TEAM 1", "No: nada muda")
    T("WPAINEL_TimeEditar(1); WPAINEL_TimeApagar(); WPAINEL_ConfirmarFim(true)")
    r.checa(T.v("wbWPc"), "clique duplo nao confirma")
    T("WPAINEL_ConfirmarFim(false); WPAINEL_Fechar()"); w.passa(1)
    T("WPAINEL_Pedir('p_fechar', 'alfa', 'beta', 'gama', 'delta')"); w.passa(20)
    r.checa(pid in w.amb.fechados and 1 not in w.amb.fechados, "fecha os do time, nao o de controle (%s)" % w.amb.fechados)
    r.checa(T.t("lbWPt1q").startswith("0/4") and len(w.amb.abertos) == n + 1, "e ninguem e reaberto")
    r.checa(not [x for x in w.amb.logs if "error" in x], "sem erro (%s)" % [x for x in w.amb.logs if "error" in x][:2])
    return r


def painel_casos():
    r = Relatorio("Painel de times: conta em uso, sem senha, queda, barra, outro client de controle")
    w = Mundo(CONTAS, cartoes=CARTOES)
    T = w.tela
    w.passa(22)
    _time(w, [("alfa", "Char30"), ("beta", "Char18")])
    T("WPAINEL_TimeEntrar(1)"); w.passa(16)
    a, b = w.entra("alfa", "Char30"), w.entra("beta", "Char18")
    r.checa(T.t("lbWPt1q") == "2/2 in game" and T.t("btWPt1a") == "All in game", "time completo (%s)" % T.t("lbWPt1q"))
    B = getattr(w.amb, "barra", {})
    r.checa(B.get(str(a)) == (1, "Char30") and B.get(str(b)) == (1, "Char18") and "1" not in B, "barra do Windows com o numero do time do painel (%s)" % B)
    # v3.19: botao Leader na linha de quem nao e o lider; avisa se mudou no jogo
    r.checa(T.v("btWPL1_2") and not T.v("btWPL1_1"), "botao Leader em quem nao e o lider")
    tm = [os.path.join(w.ui, "wbot_tmem_%s@Ruby_Lotus.txt" % n) for n in ("Char30", "Char18")]

    def capitao(q):
        for a_ in tm:
            open(a_, "w").write("%d 2 |x|%s\n" % (int(w.agora) if hasattr(w, "agora") else 5, q))
    capitao("Char30"); w.passa(3)
    T("WPAINEL_Lider(1, 2)"); w.passa(2)
    r.checa("Changing the leader" in T.t("lbWPd1"), "avisa que esta mudando (%s)" % T.t("lbWPd1"))
    capitao("Char18"); w.passa(3)
    r.checa("Char18 is the team leader in the game" in T.t("lbWPd1") and T.v("btWPL1_1") and not T.v("btWPL1_2"), "mudou no jogo: avisa (%s)" % T.t("lbWPd1"))
    T("WPAINEL_Lider(1, 1)")
    for _ in range(9):
        capitao("Char18"); w.passa(3)
    r.checa("did not change" in T.t("lbWPd1"), "nao mudou: diz o que fazer (%s)" % T.t("lbWPd1"))
    for a_ in tm:
        os.remove(a_)
    w.passa(3)
    # v3.7: no jogo, mas sem time: "Form team" chama de novo sem mexer no bot; juntos = o botao some
    r.checa(T.v("btWPt1j"), "no jogo e sem time: aparece o Form team")
    arq = os.path.join(w.ui, "wbot_time_ativo.txt")

    def ativo():
        return {l.split("\t")[1]: l.rstrip("\n").split("\t")[2:] for l in open(arq)}
    A = ativo()
    open(arq, "w").write(open(arq).read().replace("\t%s\t" % A["Char30"][1], "\t1000\t", 2))
    T("WPAINEL_TimeJuntar(1)"); w.passa(1)
    N = ativo()
    r.checa(all(int(N[n][1]) > 1000 and N[n][0] == A[n][0] for n in ("Char30", "Char18")) and N["Char30"][2] == ativo()["Char30"][2], "Form team chama de novo (%s)" % N)
    os.remove(arq)
    T("WPAINEL_TodosJuntar()"); w.passa(1)
    r.checa(all(v[2] == "0" for v in ativo().values()) and len(ativo()) == 2, "FORM ALL TEAMS, time que nunca entrou pelo painel: so o time (%s)" % ativo())
    for n in ("Char30", "Char18"):
        open(os.path.join(w.ui, "wbot_tmem_%s@Ruby_Lotus.txt" % n), "w").write("5 2 |x|Char30\n")
    w.passa(3)
    r.checa(T.sit("lbWPm1_2h") == ("g", "with Char30") and not T.v("btWPt1j") and T.t("lbWPd1") == "Team ready", "juntos: some e avisa (%s, %s)" % (T.sit("lbWPm1_2h"), T.t("lbWPd1")))
    T("WPAINEL_TodosJuntar()"); w.passa(1)
    r.checa("already together" in T.t("lbWPd1"), "nada a fazer: %s" % T.t("lbWPd1"))
    for n in ("Char30", "Char18"):
        os.remove(os.path.join(w.ui, "wbot_tmem_%s@Ruby_Lotus.txt" % n))
    T("WPAINEL_TimeEntrar(1)"); w.passa(1)
    # conta em uso com outro personagem
    T("WPAINEL_Selecionar(WPAINEL_Achar('alfa', '%s', 'Velho')); WPAINEL_EntrarSo()" % M); w.passa(1)
    r.checa("Already in use: Account 1 (Char30)" in T.t("lbWPd1"), "conta em uso (%s)" % T.t("lbWPd1"))
    T("WPAINEL_TimeEditar(1); WPAINEL_TimeAcao()")
    r.checa("only form" in T.t("btWPb6") and "\tnada\t" in open(os.path.join(w.ui, "wbot_times.txt")).read(), "opcao: so montar o time")
    T("WPAINEL_TimeAcao(); WPAINEL_Fechar()")
    T("WPAINEL_TimeEntrar(1)"); w.passa(1)
    r.checa("forming the team" in T.t("lbWPd1"), "todos no jogo: o botao junta o time (%s)" % T.t("lbWPd1"))
    # sem senha
    with open(os.path.join(w.ui, "wbot_contas_senha.txt"), "w") as f:
        f.write("alfa\nbeta\n")
    w.passa(6)
    T("WPAINEL_Selecionar(WPAINEL_Achar('gama', '%s', 'Char21')); WPAINEL_EntrarSo()" % M); w.passa(1)
    r.checa("No saved password: Account 4" in T.t("lbWPd1"), "sem senha avisa (%s)" % T.t("lbWPd1"))
    # queda: o client fecha sozinho e volta com o mesmo personagem; cancelar segura
    w.G.cli[b].saida_on, w.G.cli[b].fim = True, 0xC0000005
    w.fecha(b); w.passa(12)
    s = T.sit("lbWPm1_2h")
    r.checa(s[0] == "y" and w.pid_de("beta") != b, "caiu: volta sozinho e aparece no painel (%s)" % (s,))
    T("WPAINEL_Vaga(1, 2)"); w.passa(60)
    r.checa(T.sit("lbWPm1_2h") == ("z", "cancelled"), "Stop segura a volta (%s)" % (T.sit("lbWPm1_2h"),))
    # client com o Lua de antes do painel (29/12: o WBOT.bat deu o controle a um deles e o painel nao aparecia em nenhum)
    w.velhos.add(40); w.abre(40); w.passa(3)
    # outro client de controle
    w.abre(50); w.passa(3)
    r.checa(w.estado()[0][2] == w.ficha1 and any(l[0] == "C" and l[1] == "f50" and l[4] == "parado" for l in w.estado()), "2o client no login nao toma o controle")
    # WBOT.bat reaberto: o mesmo continua
    velho = w.G
    w.G = w.WL.Gerente(w.amb)
    for p, c in velho.cli.items():
        w.vistos.setdefault(p, -1)
    w.passa(10)
    r.checa(T.v("frmWP") and w.estado()[0][2] == w.ficha1, "WBOT.bat reaberto: o painel fica no mesmo client (%s)" % w.estado()[0])
    w.fecha(1); w.passa(6)
    r.checa(w.estado()[0][2] != "f40", "Lua antigo nunca vira o de controle (%s)" % w.estado()[0])
    r.checa(w.estado()[0][2] in ("f50", "f903") and w.G.cli[int(w.estado()[0][2][1:])].tent is None, "o de controle fechou: o proximo assume (%s)" % w.estado()[0])
    r.checa(not [x for x in w.amb.logs if "error" in x], "sem erro (%s)" % [x for x in w.amb.logs if "error" in x][:2])
    return r


def painel_lista():
    r = Relatorio("Painel de times: lista On start")
    w = Mundo(CONTAS, cartoes=CARTOES)
    T = w.tela
    w.passa(22)
    _time(w, [("alfa", "Char30"), ("beta", "Char18")])
    w.passa(1)
    r.checa("nothing yet" in T.t("lbWPt1w"), "sem lista: convida a escolher")
    T("WPAINEL_ListaAbrir(1)")
    r.checa(T.v("wbWPl") and "Guild quest: Snake" in T.t("lbWPla"), "abre a janela")

    def poe(chave):
        T("for i, t in ipairs(WPAINEL_TAREFAS) do if t[1] == '%s' then WPAINEL.tarefa = i end end; WPAINEL_ListaMais()" % chave)
    for k in ("g3", "hunt", "c:5F", "sort"):
        poe(k)
    T("WPAINEL_ListaN(2, 1); WPAINEL_ListaN(2, 1); WPAINEL_ListaSobe(3)")
    r.checa([T.t("lbWPl%dn" % i) for i in range(1, 5)] == ["1. Guild quest: Happiness Hall", "2. Mail, warehouse, keeper, sell", "3. Rattan Cave: full", "4. Hunt (leader's hunt point)"]
            and T.t("lbWPl3q") == "x3" and not T.v("btWPl1a") and not T.v("lbWPl5n"), "ordem, vezes, caca sempre por ultimo (%s)" % [T.t("lbWPl%dn" % i) for i in range(1, 6)])
    t = open(os.path.join(w.ui, "wbot_times.txt")).read()
    r.checa("R\tg3\t1\nR\tsort\t1\nR\tc:5F\t3\nR\thunt\t1\n" in t, "gravada no arquivo do time")
    r.checa(len(w.G.contas[w.ui].times()[0]["m"]) == 2, "o WBOT.bat continua lendo os membros")
    T("WPAINEL_ListaTira(1)"); w.passa(1)
    r.checa(T.t("lbWPt1w") == "On start: 1 Sort items  2 Rattan x3  3 Hunt", "resumo no cartao (%s)" % T.t("lbWPt1w"))
    T("WPAINEL_ListaCmd('pula', 'x')"); w.passa(1)
    r.checa("not running the list" in T.t("lbWPd1"), "lider fora do jogo: avisa")
    # o lider rodando a lista
    T("WPAINEL_Fechar(); WPAINEL_TimeEntrar(1)"); w.passa(16)
    w.entra("alfa", "Char30")
    ident = T.L.eval("WPAINEL.times[1].id")
    for i in range(6):
        with open(os.path.join(w.ui, "wbot_rot_Char30@Ruby_Lotus.txt"), "w") as f:
            f.write("%d L|%s-55|2|tarefa|c:5F|1\n2/3 Rattan Cave, Full cave x3\n" % (i, ident))
        w.passa(1)
    r.checa(T.t("lbWPt1w") == "Now: 2/3 Rattan Cave, Full cave x3", "mostra o que o time esta fazendo (%s)" % T.t("lbWPt1w"))
    T("WPAINEL_ListaAbrir(1); WPAINEL_ListaCmd('pula', 'next task')")
    r.checa("\tpula" in open(os.path.join(w.ui, "wbot_rotcmd_%s.txt" % ident)).read(), "Skip manda para o lider")
    T("WPAINEL_TimeNovo(); WPAINEL.edita = 1; WPAINEL_ListaCopia()"); w.passa(1); T("WPAINEL_ConfirmarFim(true)")
    r.checa(T.L.eval("table.getn(WPAINEL.times[2].rot)") == 3, "copiar para todos os times")
    T2 = Tela(w.ui); T2("WPAINEL_LerTimes()")
    r.checa(T2.L.eval("WPAINEL.times[1].rot[2].n") == 3, "lista lida de volta")
    r.checa(not [x for x in w.amb.logs if "error" in x], "sem erro (%s)" % [x for x in w.amb.logs if "error" in x][:2])
    return r


def painel_mundos():
    """v3.8 (pedido do usuario): separar os personagens por mundo no painel."""
    r = Relatorio("Painel de times: personagens e times separados por mundo")
    w = Mundo(CONTAS, cartoes=CARTOES)
    T = w.tela
    base = os.path.join(w.cli, "misc", "account")
    for conta, mundo, nome, quando in (("alfa", "White Horse [NEW]", "Char30", 1000), ("alfa", "White Horse", "Char30", 5000), ("gama", "White Horse", "Char12", 4000)):
        d = os.path.join(base, conta, mundo, nome)
        os.makedirs(d)
        open(os.path.join(d, "client_user.ini"), "w").close()
        os.utime(os.path.join(d, "client_user.ini"), (quando, quando)); os.utime(d, (quando, quando))
    w.passa(24)
    ls = [x.split("\t") for x in open(os.path.join(w.ui, "wbot_painel.txt"), encoding="utf-8").read().splitlines()]
    r.checa([x[1] for x in ls if x[0] == "alfa" and x[2] == "Char30"].count("White Horse") == 1 and not any("White Horse [" in x[1] for x in ls),
            "White Horse [NEW] e White Horse sao o mesmo mundo (%s)" % [x[:3] for x in ls if x[0] == "alfa"])
    nomes = lambda: [T.t("lbWPp%dn" % i) for i in range(1, 12) if T.v("lbWPp%dn" % i)]
    r.checa(T.t("btWPfw") == "World: Ruby Lotus (NEW)" and sorted(nomes()) == ["(new character)", "Char30", "Char18", "Char21", "Char23", "Velho"], "abre no mundo usado por ultimo (%s: %s)" % (T.t("btWPfw"), nomes()))
    _time(w, [("alfa", "Char30"), ("beta", "Char18")])
    T("WPAINEL_MundoPasso(1)")
    r.checa(T.t("btWPfw") == "World: White Horse" and nomes() == ["Char30", "Char12", "(new character)"], "o outro mundo (%s: %s)" % (T.t("btWPfw"), nomes()))
    r.checa(T.t("lbWPt1n") == "" and T.L.eval("WPAINEL.times[1].nome") == "TEAM 1", "os times do outro mundo nao aparecem")
    T("WPAINEL_Selecionar(WPAINEL_Achar('gama', 'White Horse', 'Char12')); WPAINEL_Mais()")
    r.checa(T.L.eval("table.getn(WPAINEL.times)") == 2 and T.t("lbWPt1n") == "2. TEAM 2" and T.L.eval("table.getn(WPAINEL.times[1].m)") == 2, "+ no outro mundo: time novo (%s)" % T.t("lbWPt1n"))
    T("WPAINEL_TodosEntrar()"); w.passa(1)
    abrindo = {l[1] for l in w.estado() if l[0] == "E"}
    r.checa(abrindo == {"gama"}, "ENTER ALL TEAMS: so os do mundo mostrado (%s)" % abrindo)
    r.checa("pmundo=White_Horse" in open(os.path.join(w.ui, "wbot_contas_cfg.txt")).read(), "a escolha fica guardada")
    T("WPAINEL_TodosCancelar(); WPAINEL_MundoPasso(1)")
    r.checa(T.t("btWPfw") == "World: all" and "- Account 1  White Horse" in [T.t("lbWPc%dt" % i) for i in range(1, 12)] and nomes().count("Char30") == 2 and T.t("lbWPt2n") != "", "todos: a conta aparece uma vez por mundo")
    T("WPAINEL.time = 2; WPAINEL_Selecionar(WPAINEL_Achar('beta', '%s', 'Char18')); WPAINEL_Mais()" % M); w.passa(1)
    r.checa("pick another team" in T.t("lbWPd1") and T.L.eval("table.getn(WPAINEL.times[2].m)") == 1, "nao mistura mundos no mesmo time (%s)" % T.t("lbWPd1"))
    # o Char30 do Ruby no jogo: o Char30 do White Horse (mesma conta, mesmo nome) nao aparece como no jogo
    T("WPAINEL_TimeEntrar(1)"); w.passa(16)
    w.entra("alfa", "Char30"); w.passa(4)
    r.checa(T.L.eval("(WPAINEL_Situacao({conta = 'alfa', mundo = '%s', nome = 'Char30'}))" % M) == "jogo"
            and T.L.eval("(WPAINEL_Situacao({conta = 'alfa', mundo = 'White Horse', nome = 'Char30'}))") == "fora", "mesmo nome noutro mundo: cada um com a sua situacao")
    j = open(os.path.join(w.ui, "wbot_no_jogo.txt")).read()
    r.checa("\tAKG\t%s\n" % M in j, "o WBOT.bat diz o mundo de cada client (%r)" % j)
    # capitao: arquivo com o mundo; o antigo so vale se for do mesmo mundo
    ct = w.G.contas[w.ui]
    open(os.path.join(w.ui, "wbot_tmem_Ze.txt"), "w").write("5 2 |White_Horse|Ze\n")
    r.checa(ct.capitao("Ze", M) is None and ct.capitao("Ze", "White Horse") == ("White_Horse", "Ze"), "time do Ze de outro mundo nao vale")
    # tarefas, acoes e tank
    T("WPAINEL_TimeEditar(1)")
    v = []
    for _ in range(4):
        T("WPAINEL_TimeAcao()"); v.append(T.L.eval("WPAINEL.times[1].acao"))
    r.checa(v == ["nada", "volta", "parado", "segue"], "4 opcoes ao entrar (%s)" % v)
    T("WPAINEL.times[1].acao = 'volta'; WPAINEL_GravarTimes(); WPAINEL_LerTimes()")
    r.checa(T.L.eval("WPAINEL.times[1].acao") == "volta", "gravada e lida")
    r.checa(all(T.L.eval("WPAINEL_Tarefa('%s')[3]" % k) != k for k in ("wh", "keep", "enc")), "tarefas novas na lista")
    T("WPAINEL_Fechar(); WPAINEL_TimeNovo('X', {{conta = 'beta', mundo = '%s', nome = 'Char18'}, {conta = 'gama', mundo = '%s', nome = 'Char21'}}, 'Char18')" % (M, M))
    T("AVS = WPAINEL_AvisoDe; WPAINEL_AvisoDe = function() end; WPAINEL_Desenhar()")
    txt = [T.t("lbWPt%dr" % k) for k in (1, 2)]
    r.checa(any("no tank" in x for x in txt) , "time sem monge avisa (%s)" % txt)
    r.checa(not [x for x in w.amb.logs if "error" in x], "sem erro (%s)" % [x for x in w.amb.logs if "error" in x][:2])
    return r


def painel_volta_como_estava():
    """v3.8: "back as it was" liga o bot como estava; "idle" nao liga nem com o + Start; cfg por mundo na tela de personagens."""
    r = Relatorio("Painel de times: ao entrar, bot como estava / parado; cfg por mundo")
    w = Mundo(CONTAS, cartoes=CARTOES)
    T = w.tela
    w.passa(22)
    _time(w, [("alfa", "Char30"), ("beta", "Char18")])
    vivo = "%d;%s;q" % (time.time() - 3600, M)
    with open(os.path.join(w.ui, "wbot_Char30@Ruby_Lotus.cfg"), "w") as f:
        f.write("WBotVivo=%s\nWBotEntraStart=1\nWBotEntraMundo=%s\n" % (vivo, M))

    ident = T.L.eval("WPAINEL.times[1].id")
    open(os.path.join(w.ui, "wbot_time_ativo.txt"), "w").write("%s\tAKG\t%s\t%d\t%d\n" % (M, ident, time.time(), time.time()))

    def chega(acao):
        T("""WPAINEL.times[1].acao = '%s'; WPAINEL_GravarTimes(); if not WLOGIN_Cfg then WMUNDO_Fila() end
             EVENTOS = {}; WBOT_RELIGAR, WLOGIN_RELIGAR, WLOGIN_REATIVAR, WBOT_ENTRA_PEDIDO = nil, nil, nil, nil
             WLOGIN_ALVO = "Char30"; WLOGIN_MUNDO_ATUAL = "%s"; WLOGIN_Chegou("Char30")""" % (acao, M))
        return "WBOTR" in list(T.L.globals().EVENTOS.values()), T.L.eval("WBOT_ENTRA_PEDIDO"), T.L.eval("(WLOGIN_RELIGAR or WBOT_RELIGAR) ~= nil")
    a, b, c = chega("volta"), chega("parado"), chega("nada")
    r.checa(a[0] and a[2] and a[1] is None, "volta: abre e religa como estava (%s)" % (a,))
    r.checa(b[0] and not b[2] and b[1] is None, "parado: so abre o WBOT (%s)" % (b,))
    r.checa(c[1] == "Char30", "so montar o time: o + Start do personagem continua valendo (%s)" % (c,))
    with open(os.path.join(w.ui, "wbot_Char12.cfg"), "w") as f:
        f.write("WBotEntra=1\nWBotEntraMundo=White Horse [NEW]\n")
    r.checa(T.L.eval("WLOGIN_Cfg('Char12', 'White Horse').WBotEntra") == "1" and T.L.eval("WLOGIN_Cfg('Char12', '%s').WBotEntra" % M) is None, "cfg antigo so vale no mundo dele")
    r.checa(T.L.eval("WLOGIN_Cfg('Char30', '%s').WBotEntraStart" % M) == "1" and T.L.eval("WLOGIN_Cfg('Char30', 'White Horse').WBotEntraStart") is None, "cada mundo com o seu cfg")
    return r


def painel_recarrega():
    r = Relatorio("Painel de times: Reload bot (-wbotr) em quem esta no jogo")
    w = Mundo(CONTAS, cartoes=CARTOES)
    T = w.tela
    w.passa(22)
    _time(w, [("alfa", "Char30"), ("beta", "Char18")])
    w.passa(1)
    r.checa(not T.v("btWPt1g"), "ninguem no jogo: sem o botao")
    T("WPAINEL_TimeRecarregar(1)"); w.passa(1)
    r.checa("nobody is in the game" in T.t("lbWPd1"), "avisa")
    T("WPAINEL_TimeEntrar(1)"); w.passa(16)
    w.entra("alfa", "Char30"); w.passa(2)
    r.checa(T.v("btWPt1g"), "um no jogo: botao aparece")
    T("WPAINEL_TimeRecarregar(1)")
    arq = os.path.join(w.ui, "wbot_recarga_%s.txt")
    r.checa(os.path.exists(arq % "Char30") and not os.path.exists(arq % "Char18"), "pede so para quem esta no jogo")
    w.passa(12)
    r.checa("-wbotr there once: Char30" in T.t("lbWPd1") and not open(arq % "Char30").read(), "versao antiga nao responde: avisa e apaga o pedido (%s)" % T.t("lbWPd1"))
    T("WPAINEL_TodosRecarregar()"); os.remove(arq % "Char30@Ruby_Lotus"); w.passa(11)      # v3.8: o bot novo so apaga o do mundo dele
    r.checa("Bot reloaded: 1 character" in T.t("lbWPd1"), "respondeu (%s)" % T.t("lbWPd1"))
    # atualizar o proprio painel
    r.checa(T.t("btWPo4") == "Update panel", "mesma versao na pasta")
    vv = os.path.join(w.ui, "frm_wbot_contas.lua")
    guarda = open(vv, "rb").read() if os.path.exists(vv) else None
    import re as _re
    fila = os.path.join(AQUI, "..", "fila")
    c = open(os.path.join(fila, "frm_wbot_contas.lua"), encoding="latin-1").read()
    open(vv, "w", encoding="latin-1").write(_re.sub(r'WCONTA_VERSAO = "[^"]*"', 'WCONTA_VERSAO = "9.9"', c, count=1))
    pn = open(os.path.join(fila, "frm_wbot_painel.lua"), encoding="latin-1").read()
    open(os.path.join(w.ui, "frm_wbot_painel.lua"), "w", encoding="latin-1").write(pn + "\nPAINEL_NOVO = true\n")
    w.passa(12)
    r.checa(T.t("btWPo4") == "Update to v9.9", "versao nova na pasta: o botao avisa (%s)" % T.t("btWPo4"))
    T("EVENTOS = {}; WPAINEL_Atualizar()")
    r.checa("WBOTH" in list(T.L.eval("EVENTOS").values()), "pede a carga da tela nova")
    w.passa(3)
    r.checa(T.L.eval("PAINEL_NOVO") is True and T.t("lbWPver") == "WBOT v9.9" and "updated to v9.9" in T.t("lbWPd1"), "o codigo novo entra mesmo com o jogo so reaplicando o desenho (%s, %s)" % (T.t("lbWPver"), T.t("lbWPd1")))
    T("WPAINEL_Atualizar()"); w.passa(3)
    r.checa("newest version" in T.t("lbWPd1"), "de novo: ja e a mais nova (%s)" % T.t("lbWPd1"))
    T("WPAINEL_TimeNovo('Depois')"); w.passa(2)
    r.checa("Depois" in T.t("lbWPt2n") and T.t("lbWPt1q").startswith("1/"), "painel continua funcionando (%s, %s)" % (T.t("lbWPt2n"), T.t("lbWPt1q")))
    open(os.path.join(w.ui, "frm_wbot_painel.lua"), "w").write("isto nao e Lua (\n")
    T("WPAINEL_Atualizar()"); w.passa(3)
    r.checa("close this client" in T.t("lbWPd1"), "arquivo ruim: avisa e fica com o de antes (%s)" % T.t("lbWPd1"))
    if guarda:
        open(vv, "wb").write(guarda)
    r.checa(not [x for x in w.amb.logs if "error" in x], "sem erro")
    return r


def painel_caixinha():
    """O client que o painel abriu: caixinha com Cancel / Try again / Close, e o Lua da tela de personagens."""
    r = Relatorio("Painel de times: caixinha dos outros clients")
    _, ui = pasta(CONTAS)
    T = Tela(ui)
    fi = T.L.eval("WCONTA.ficha")
    n = [0]

    def est(*linhas):
        n[0] += 1
        with open(os.path.join(ui, "wbot_estado.txt"), "w") as f:
            f.write("H\t%d\toutra\t1\t1\t0\n%s" % (n[0], "".join("\t".join(l) + "\n" for l in linhas)))
        T.tick(5)

    def pediu():
        try:
            return open(os.path.join(ui, "wbot_lq_%s.txt" % fi)).read()
        except OSError:
            return ""
    est(("C", fi, "", "", "parado", ""))
    est(("C", fi, "beta", "Char18", "entrando", "logging in"))
    r.checa(T.v("frmWPm") and not T.v("frmWP") and T.t("lbWPy1") == "Logging in Char18" and T.t("btWPy1") == "Cancel" and not T.v("btWPy2"), "Logging in Char18 + Cancel")
    T("WPAINEL_Mini(1)")
    r.checa("p_cancelar\tbeta" in pediu(), "Cancel pede ao WBOT.bat")
    est(("C", fi, "beta", "Char18", "cancelado", "cancelled"))
    r.checa(T.t("btWPy1") == "Try again" and T.v("btWPy2") and T.t("lbWPy2") == "Char18", "cancelado: Try again / Close client")
    T("WPAINEL_Mini(1)"); T("WPAINEL_Mini(2)")
    r.checa("p_denovo" in pediu() and "fechar\tteam panel" in pediu(), "os dois botoes")
    est(("C", fi, "", "", "parado", ""))
    r.checa("another client" in T.t("lbWPy2") and T.t("btWPy1") == "Use it here", "painel aberto noutro client")
    T("WPAINEL_Mini(2)"); est(("C", fi, "", "", "parado", ""))
    r.checa(T.L.eval("FRM.r[1]") == 365 and T.t("btWPy1") == "Teams panel", "Original login volta para a tela")
    T("WPAINEL_Mini(1)"); T.tick(5)
    r.checa(T.L.eval("FRM.r[1]") < -1000, "e sai de novo")
    r.checa(T.L.eval("TODOS.frmWPm.r[1]") == 347 and T.L.eval("TODOS.frmWPm.r[2]") == 332, "caixinha no meio da tela")
    # sem a funcao da area do jogo: usa o quadro de login; janela fora da tela: o login original fica
    T("uiGetGameViewRect = nil; WPAINEL.posM = nil"); T.tick(5)
    r.checa(T.L.eval("TODOS.frmWPm.r[1]") == 347 and T.L.eval("FRM.r[1]") < -1000, "sem uiGetGameViewRect: pelo quadro de login")
    T("TODOS.frmWPm.MoveTo = function() end; TODOS.frmWPm.r[1] = 4835"); T.tick(5)
    r.checa(T.L.eval("FRM.r[1]") == 365, "janela fora da tela: o login original volta (nunca a tela vazia do print)")
    # tela de personagens: cancelar limpa a escolha; o personagem do painel e ele ou ninguem
    T("""
    ROLES = {"Velho", "Char30"}
    function uiCharGetRoleCount() return table.getn(ROLES) end
    function uiCharGetRoleInfo(i) return ROLES[i + 1], 1, 1, 0, false, false end
    WLOGIN_QUEM = "Char30"; A, B = WLOGIN_Escolher()
    WLOGIN_QUEM = "Outro"; C, D, E = WLOGIN_Escolher()
    """)
    r.checa(T.L.eval("A") == 1 and T.L.eval("B") == "Char30", "escolhe o do painel")
    r.checa(T.L.eval("C") is None and "not in this account" in T.L.eval("E"), "nao esta na conta: nao entra com outro")
    return r


def painel_conta_nova():
    """v3.10 (usuario: "ao entrar no painel com uma conta nova o personagem nao aparece; deixar um personagem vazio pra poder
    entrar" e "ha membros em dois times, mas se ele esta logado nao consigo remover")."""
    r = Relatorio("Painel de times: conta nova sem personagem e tirar do time quem esta no jogo")
    w = Mundo([("alfa", ["Char30"]), ("beta", ["Char18"]), ("nova", [])], cartoes=CARTOES)
    T = w.tela
    w.passa(22)

    def linha(txt):
        return next((i for i in range(1, 12) if T.v("lbWPp%dn" % i) and T.t("lbWPp%dn" % i) == txt), None)
    i = linha("(new character)")
    r.checa(i and T.v("btWPp%d" % i) and T.t("lbWPp%dl" % i) == "enter once", "linha vazia da conta nova, com o +")
    T("WPAINEL_Selecionar(WPAINEL_Achar('alfa', '%s', 'Char30')); WPAINEL_Mais()" % M)
    T("WPAINEL_Mais(%d)" % i); w.passa(1)
    r.checa(T.t("lbWPm1_2n").startswith("Account ") and T.t("lbWPm1_2n").endswith("(new)") and T.t("lbWPm1_1L") == "* Char30", "entra no time (%s)" % T.t("lbWPm1_2n"))
    T("WPAINEL_Lider(1, 2)"); w.passa(1)
    r.checa(T.t("lbWPm1_1L") == "* Char30", "nao vira lider sem nome")
    linhas = open(os.path.join(w.ui, "wbot_times.txt")).read()
    r.checa("M\tnova\t%s\t?\n" % M in linhas, "gravado com o mundo do time e '?'")
    r.checa(w.G.contas[w.ui].times()[0]["m"][1] == ("nova", M, ""), "o WBOT.bat le")
    T("WPAINEL_TimeEntrar(1)"); w.passa(16)
    pid = w.pid_de("nova")
    r.checa(pid and w.G.cli[pid].tent["mundo"] == M and w.G.time_de(w.G.cli[pid])[1] == 1, "abre e entra no mundo do time")
    r.checa("?" not in "".join(l.split("\t")[1] for l in open(os.path.join(w.ui, "wbot_time_ativo.txt"))), "sem '?' no time ativo")
    w.onde[pid] = "lista"; w.passa(6)
    w.onde[pid] = "pers"; w.passa(4)
    rs = w.respostas(pid)
    r.checa(["mundo", M] in rs and any(x[0] == "jogar" and "?" not in x and x[-1] == "P" for x in rs), "escolhe o mundo e manda entrar com o que houver (%s)" % rs)
    # na tela de personagens: o que o jogo tiver, mesmo com o Auto enter em Off
    T("""WLOGIN_QUALQUER = true; WLOGIN_QUEM = nil; WLOGIN_REATIVAR = nil; WLOGIN.modo = "off"
        WLOGIN_Quantos = function() return 2 end; WLOGIN_Personagem = function(i) if i == 1 then return "Novato", "Novato" end; return nil, "Preso" end
        WLOGIN_Cfg = function() return {} end; QUEM = {WLOGIN_Escolher()}""")
    r.checa(T.L.eval("QUEM[2]") == "Novato", "escolhe o 1o que pode entrar (%s)" % T.L.eval("QUEM[2]"))
    w.amb.titulos[pid] = M
    w.onde[pid] = "jogo"; w.passa(4)
    w.G.cli[pid].pers = "Novato"; w.passa(8)
    r.checa(T.t("lbWPm1_2n") == "Novato" and "M\tnova\t%s\tNovato\n" % M in open(os.path.join(w.ui, "wbot_times.txt")).read(),
            "entrou: o nome dele fica no time (%s)" % T.t("lbWPm1_2n"))
    # em dois times e no jogo: o X tira so daquele time, sem mexer no client
    T("WPAINEL_TimeNovo()")
    T("WPAINEL_Selecionar(WPAINEL_Achar('nova', '%s', 'Novato')); WPAINEL_Mais()" % M); w.passa(1)
    r.checa(T.t("lbWPm2_1L") == "* Novato" and T.v("btWPr2_1") and T.v("btWPr1_2") and T.sit("lbWPm2_1h")[1] == "in TEAM 1", "nos dois times, no jogo, com o X")
    T("WPAINEL_Tirar(1, 2)"); w.passa(3)
    r.checa(not T.v("btWPr1_2") and T.t("lbWPm2_1L") == "* Novato" and pid in w.vivos, "saiu do time 1, continua no 2 e no jogo")
    # entrando no jogo (fila): o X tira do time e o login segue
    p2 = w.pid_de("alfa")
    r.checa(T.t("btWPm1_1") == "Stop" and T.v("btWPr1_1"), "logando: Stop e X separados")
    T("WPAINEL_Tirar(1, 1)"); w.passa(2)
    r.checa(w.G.cli[p2].tent is not None and T.t("lbWPt1q").startswith("0/0"), "tirar do time nao cancela o login")
    r.checa(not [x for x in w.amb.logs if "error" in x], "sem erro (%s)" % [x for x in w.amb.logs if "error" in x][:2])
    return r


def painel_rolagem():
    r = Relatorio("Painel de times: rolagem da lista (roda e barra)")
    w = Mundo([("c%02d" % i, ["P%02d" % i]) for i in range(1, 21)])       # 40 linhas
    T = w.tela
    w.passa(22)
    r.checa(T.v("sbWPl") and T.L.eval("TODOS.sbWPl.max") == 29 and T.t("lbWPc1t") == "- Account 1", "barra com 29 passos (40 linhas, 11 na tela)")
    T("WPAINEL_Roda(-120)")
    r.checa(T.L.eval("WPAINEL.topo") == 3 and T.t("lbWPp1n") == "P02" and T.L.eval("TODOS.sbWPl.valor") == 3, "roda para baixo: 3 linhas, a barra acompanha")
    T("WPAINEL_Roda(120); WPAINEL_Roda(120)")
    r.checa(T.L.eval("WPAINEL.topo") == 0, "para em cima no comeco")
    T("for i = 1, 30 do WPAINEL_Roda(-120) end")
    r.checa(T.L.eval("WPAINEL.topo") == 29 and T.t("lbWPp11n") == "P20", "para no fim, com a ultima linha na tela")
    T("TODOS.sbWPl.valor = 10; WPAINEL_Barrinha()")
    r.checa(T.t("lbWPc1t") == "- Account 6", "arrastar a barra (%s)" % T.t("lbWPc1t"))
    T("WPAINEL_Linha(2)"); w.passa(6)
    r.checa(T.t("lbWPmn") == "P06" and T.L.eval("WPAINEL.topo") == 10, "clicar na linha escolhe o certo e a lista nao volta sozinha")
    T("TODOS.ebWPq.txt = 'p07'"); w.passa(1)
    r.checa(T.t("lbWPc1t") == "- Account 7" and not T.v("sbWPl"), "busca volta para o topo; sem o que rolar, sem barra")
    T("WPAINEL_Limpar()")
    r.checa(T.v("sbWPl") and T.L.eval("WPAINEL.topo") == 0, "limpar")
    T("for i = 1, 5 do WPAINEL_TimeNovo() end; WPAINEL.pagT = 0; MOUSE[1] = 800; WPAINEL_Roda(-120)")
    r.checa(T.t("lbWPtp") == "2/3" and T.L.eval("WPAINEL.topo") == 0, "roda em cima dos times passa os times")
    T("WPAINEL_Conta(''); WPAINEL_Roda(-120)")
    r.checa(T.t("lbWPtp") == "2/3", "com a janelinha aberta a roda nao mexe")
    r.checa(not [x for x in w.amb.logs if "error" in x], "sem erro")
    return r


def painel_ativo():
    """v3.28 (pedido do usuario): caixa "Active team": a barra junta os personagens do time marcado, sem abrir client."""
    r = Relatorio("Painel de times: Active team")
    w = Mundo(CONTAS, cartoes=CARTOES)
    T = w.tela
    w.passa(22)
    _time(w, [("alfa", "Char30"), ("beta", "Char18")])
    T("WPAINEL_TimeNovo('Boss')")
    T("""local a = {}; for _, x in ipairs({{'beta', 'Char18'}, {'delta', 'Char23'}}) do table.insert(a, {conta = x[1], mundo = '%s', nome = x[2]}) end
        WPAINEL.times[2].m = a; WPAINEL.times[2].lider = 'Char18'; WPAINEL_GravarTimes(); WPAINEL_Desenhar()""" % M)

    def ativo():
        return {l.split("\t")[1]: l.rstrip("\n").split("\t")[2:] for l in open(os.path.join(w.ui, "wbot_time_ativo.txt"))}
    ids = [T.L.eval("WPAINEL.times[%d].id" % i) for i in (1, 2)]
    at = lambda: [T.L.eval("WPAINEL_EhAtivo(WPAINEL.times[%d])" % i) for i in (1, 2)]
    T("WPAINEL_TimeEntrar(1)"); w.passa(16)
    a, b = w.entra("alfa", "Char30"), w.entra("beta", "Char18")
    T("WPAINEL_TimeEntrar(2)"); w.passa(16)
    d = w.entra("delta", "Char23")
    B = lambda: getattr(w.amb, "barra", {})
    r.checa(at() == [False, True], "o aberto por ultimo e o ativo (%s)" % at())
    n = len(w.amb.abertos)
    lista = ativo()["Char30"][2]
    T("WPAINEL_TimeAtivar(1, WPAINEL_W('cbWPt1v').w)"); w.passa(6)
    A = ativo()
    r.checa(at() == [True, False] and A["Char18"][0] == ids[0] and A["Char18"][2].endswith("a") and A["Char30"][2] == lista, "marcou o TEAM 1: os dois nele; quem ja estava nao e mexido (%s)" % A)
    r.checa(B().get(str(a), (0,))[0] == B().get(str(b), (1,))[0] != B().get(str(d), (0,))[0], "barra do Windows junta os dois (%s)" % B())
    r.checa(len(w.amb.abertos) == n, "nao abre client nenhum")
    r.checa("active" in T.t("lbWPd1"), "aviso: %s" % T.t("lbWPd1"))
    T("WPAINEL_TimeEntrar(1)"); w.passa(6)
    r.checa(not ativo()["Char18"][2].endswith("a"), "ENTER TEAM depois: a lista On start vale (%s)" % ativo()["Char18"])
    r.checa(not [x for x in w.amb.logs if "error" in x], "sem erro (%s)" % [x for x in w.amb.logs if "error" in x][:2])
    return r


def painel_time_aberto():
    """v3.23 (usuario, 31/12: "eu formei um novo time e esta abrindo em outros numeros... organizar pra eles cairem sempre no
    team que abri"): personagem em mais de um time vale no ultimo aberto; TEAM 17 e sempre o 17."""
    r = Relatorio("Painel de times: personagem em varios times cai no time aberto; numero certo")
    w = Mundo(CONTAS, cartoes=CARTOES)
    T = w.tela
    w.passa(22)
    _time(w, [("alfa", "Char30"), ("beta", "Char18"), ("gama", "Char21")])
    T("WPAINEL_TimeNovo('Boss')")
    T("WPAINEL_TimeNovo()")
    T("""local a = {}; for _, x in ipairs({{'beta', 'Char18'}, {'delta', 'Char23'}}) do table.insert(a, {conta = x[1], mundo = '%s', nome = x[2]}) end
        WPAINEL.times[3].m = a; WPAINEL.times[3].lider = 'Char18'; WPAINEL.edita = 2; table.remove(WPAINEL.times, 2); WPAINEL_GravarTimes(); WPAINEL.pagT = 0; WPAINEL_Desenhar()""" % M)
    r.checa(T.t("lbWPt2n") == "3. TEAM 3", "apagou o do meio: o TEAM 3 continua 3 (%s)" % T.t("lbWPt2n"))

    def ativo():
        return {l.split("\t")[1]: l.rstrip("\n").split("\t")[2:] for l in open(os.path.join(w.ui, "wbot_time_ativo.txt"))}
    ids = [T.L.eval("WPAINEL.times[%d].id" % i) for i in (1, 2)]
    T("WPAINEL_TimeEntrar(2)"); w.passa(16)
    b = w.entra("beta", "Char18")
    d = w.entra("delta", "Char23")
    B = lambda: getattr(w.amb, "barra", {})
    r.checa(B().get(str(b)) == (3, "Char18") and B().get(str(d)) == (3, "Char23"), "abriu o TEAM 3: a janela dos dois e TEAM 3 (%s)" % B())
    r.checa(T.sit("lbWPm1_2h") == ("z", "in TEAM 3") and T.t("lbWPt1q").startswith("0/3") and T.t("lbWPt2q") == "2/2 in game", "no cartao do TEAM 1 ele aparece como do outro (%s, %s)" % (T.sit("lbWPm1_2h"), T.t("lbWPt1q")))
    # entrar em todos: quem ja escolheu um time fica nele, e entra uma vez so
    n = len(w.amb.abertos)
    T("WPAINEL_TodosEntrar()"); w.passa(16)
    A = ativo()
    r.checa(A["Char18"][0] == ids[1] and A["Char30"][0] == ids[0] and A["Char21"][0] == ids[0] and len(w.amb.abertos) == n + 2, "ENTER ALL TEAMS: cada um no seu (%s)" % A)
    r.checa("same account" not in T.t("lbWPd1"), "sem aviso de conta repetida (%s)" % T.t("lbWPd1"))
    # abrir o TEAM 1 puxa ele para la
    T("WPAINEL_TimeEntrar(1)"); w.passa(6)
    r.checa(ativo()["Char18"][0] == ids[0] and B().get(str(b)) == (1, "Char18") and B().get(str(d)) == (3, "Char23"), "abriu o TEAM 1: ele passa para o TEAM 1 (%s)" % B())
    r.checa(T.sit("lbWPm2_1h")[1] == "in TEAM 1", "e no cartao do TEAM 3 aparece no TEAM 1 (%s)" % (T.sit("lbWPm2_1h"),))
    # WBOT.bat reaberto: continua no time aberto
    T("WPAINEL_Pedir('p_entrar', 'T>%s')" % ids[1]); w.passa(6)
    velho = w.G
    w.G = w.WL.Gerente(w.amb)
    for p, c in velho.cli.items():
        w.vistos.setdefault(p, -1)
    w.passa(6)
    w.G.cli[b].pers = "Char18"; w.passa(4)
    r.checa(B().get(str(b)) == (3, "Char18"), "WBOT.bat reaberto: o mesmo numero (%s)" % B())
    T("WPAINEL_TimeNovo()")
    r.checa(T.L.eval("WPAINEL.times[3].nome") == "TEAM 4", "time novo nao repete nome (%s)" % T.L.eval("WPAINEL.times[3].nome"))
    r.checa(not [x for x in w.amb.logs if "error" in x], "sem erro (%s)" % [x for x in w.amb.logs if "error" in x][:2])
    return r


TODOS = [painel_ativo, painel_time_aberto, painel_conta_nova, painel_mundos, painel_volta_como_estava, painel_recarrega, painel_lista, painel_rolagem, painel_times, painel_conta, painel_entrar, painel_casos, painel_caixinha]
