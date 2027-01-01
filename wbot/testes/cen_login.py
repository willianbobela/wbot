"""Cenarios do login automatico (v2.180, sistema refeito). Rodam juntos com os do cenarios.py (TODOS).

  login_erro_antigo       o modelo do script de protecao do jogo reproduz o erro: digitando com o jogo atras, letras
                          reais iguais as falsas somem; e "limpar e digitar de novo" soma as duas tentativas
  login_senha_nativa      a rotina nativa do WBOTJ (rodada num interpretador x86) entrega a senha exata mesmo com
                          letras falsas presas e uma tentativa anterior na copia escondida; aperta o OK; apaga a senha
  login_gerente           o lado do WBOT.bat (wbot_login.py): clique, sem senha, Retry, troca de conta, queda na lista
                          de mundos, mundo da conta, entrou no jogo, voltar ao login sem relogar, + Open
  login_ponta_a_ponta     Lua da lista Accounts + WBOT.bat + rotina nativa juntos, com o jogador mexendo no PC
  login_lista_contas      a lista (ordem, cor das logadas, paginas, ocultar, minimizar, avisos so com o quadro na tela)
"""
import os
import time
import struct
import sys
import tempfile
import importlib.util

AQUI = os.path.dirname(os.path.abspath(__file__))
RAIZ = os.path.join(AQUI, "..", "..")
sys.path.insert(0, AQUI)
sys.path.insert(0, os.path.join(AQUI, "..", "_libs"))
sys.path.insert(0, os.path.join(RAIZ, "release", "WBOT", "wbot_app"))
from emu_x86 import Emu  # noqa: E402


class Relatorio:
    def __init__(self, nome):
        self.nome, self.linhas, self.ok = nome, [], True

    def checa(self, cond, texto):
        self.linhas.append(("  ok   " if cond else "  FALHA ") + texto)
        if not cond:
            self.ok = False

    def info(self, texto):
        self.linhas.append("       " + texto)


def _wbc():
    sys.path.insert(0, os.path.join(RAIZ, "release", "WBOT", "wbot_app"))
    spec = importlib.util.spec_from_file_location("wbc_login", os.path.join(RAIZ, "release", "WBOT", "wbot_app", "wbot_client.py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


# Modelo do script local/common/help/help_lgs.xml do client 6403 (desmontado em 09/12; mesma logica do OnKC, d1, OnSI,
# OnG). PE(this, x) poe um evento "SI"; o tratador chama OnSI, que injeta uma letra falsa pelo teclado do Windows (SK =
# keybd_event) e a anota na fila sd. A letra que chega ao campo igual a 1a falsa e descartada.
LGS = r"""
LGS = {pd = {}, sd = {}, pdc = 0, sdc = 0, eventos = 0, falsas = {}}
function d1(a, b)
    local t, n = LGS.sd, "sdc"
    if a == 1 then t, n = LGS.pd, "pdc" end
    if b < 0 or LGS[n] <= b then return end
    for i = b, LGS[n] - 2 do t[i] = t[i + 1] end
    LGS[n] = LGS[n] - 1
    t[LGS[n]] = nil
end
function OnKC(this, curpos, presstype, ch)
    if ch == 13 then return 0 end
    if LGS.sdc > 0 and ch == LGS.sd[0] then d1(2, 0); return 0 end
    if curpos < 0 then curpos = 0 elseif LGS.pdc < curpos then curpos = LGS.pdc end
    local ret = 0
    if presstype == 1 then
        if ch == 8 and curpos > 0 then d1(1, curpos - 1); ret = -2
        elseif ch == 46 and curpos ~= LGS.pdc then d1(1, curpos); ret = -1 end
    elseif presstype == 3 then
        if ch == 8 then return 0 end
        for i = LGS.pdc, curpos + 1, -1 do LGS.pd[i] = LGS.pd[i - 1] end
        LGS.pd[curpos] = ch
        LGS.pdc = LGS.pdc + 1
        ret = 1
    else
        return 0
    end
    for k = 1, math.random(1, 3) do PE(this, math.random(22, 200)) end
    return ret
end
function OnSI(this, shift, caps)
    if LGS.sdc > 5 then return end
    local ch = math.random(25) + 97
    LGS.sd[LGS.sdc] = ch
    LGS.sdc = LGS.sdc + 1
    table.insert(LGS.falsas, ch)            -- SK: vai pelo teclado do Windows para a janela da frente
end
function OnG()
    local s = ""
    for i = 0, LGS.pdc - 1 do s = s .. string.char(LGS.pd[i]) end
    LGS.pd, LGS.pdc = {}, 0
    return s
end
PE_LIGADO = true
function PE(this, x) if PE_LIGADO then LGS.eventos = LGS.eventos + 1 end end
-- o laco do jogo trata os eventos "SI" (OnSI) e, com a janela do jogo na frente, as falsas voltam ao campo
function LGS_Eventos(frente)
    while LGS.eventos > 0 do LGS.eventos = LGS.eventos - 1; OnSI(0, 0, 0) end
    local f = LGS.falsas
    LGS.falsas = {}
    if frente then for _, ch in ipairs(f) do OnKC(0, LGS.pdc, 3, ch) end end
    return table.getn(f)
end
"""


def _lua():
    from lupa import lua51
    return lua51.LuaRuntime(encoding="latin-1")


def login_erro_antigo():
    r = Relatorio("Login: o erro antigo (letras falsas do jogo com o jogo atras)")
    L = _lua()
    L.execute(LGS)
    senha = "testpass123"
    erradas = 0
    for semente in range(40):
        L.execute("math.randomseed(%d); LGS.pd, LGS.sd, LGS.pdc, LGS.sdc, LGS.eventos, LGS.falsas = {}, {}, 0, 0, 0, {}"
                  % semente)
        # o jogador ja digitou outra coisa antes com o jogo atras (falsas que nunca voltaram ficam na fila)
        for ch in "zzz":
            L.globals().OnKC(0, L.eval("LGS.pdc"), 3, ord(ch))
            L.globals().LGS_Eventos(False)
        L.execute("OnG()")
        for i, ch in enumerate(senha):            # o WBOT.bat "digita" (PostMessage) com o jogo atras
            L.globals().OnKC(0, i, 3, ord(ch))
            L.globals().LGS_Eventos(False)
        if L.eval("OnG()") != senha:
            erradas += 1
    r.checa(erradas > 0, "digitando com o jogo atras, a senha sai errada em %d de 40 tentativas" % erradas)
    # limpar so o desenho e digitar de novo soma as tentativas
    L.execute("math.randomseed(1); LGS.pd, LGS.sd, LGS.pdc, LGS.sdc, LGS.eventos = {}, {}, 0, 0, 0")
    for i, ch in enumerate("abc"):
        L.globals().OnKC(0, i, 3, ord(ch))
    for i, ch in enumerate("abc"):
        L.globals().OnKC(0, i, 3, ord(ch))
    r.checa(L.eval("OnG()") == "abcabc", "campo limpo so no desenho e senha digitada de novo = as duas juntas (abcabc)")
    return r


# --- montagem do "client" emulado: memoria do patch, tela de login, script e stubs das funcoes do jogo
class ClientEmu:
    DIAG = 0x20001000
    CAVE = 0x30000000
    LAY, OBJ, EDT = 0x50000000, 0x50001000, 0x50002000

    def __init__(self, wbc, L=None, p=None):
        self.wbc, self.p = wbc, (p or wbc.OFICIAL_6403)
        self.e = Emu()
        self.L = L or _lua()
        if L is None:
            self.L.execute(LGS)
        self.L.execute("PE_LIGADO = false")         # o patch desliga o PE (letras falsas)
        self.campo = ""                              # desenho do campo de senha (asteriscos)
        self.oks, self.enviadas = 0, []
        p, e = self.p, self.e
        a = wbc.Asm(self.CAVE)
        self.ini = wbc.montar_senha(a, p, self.DIAG, self.CAVE + 0x380)
        e.escrever(self.CAVE, a.bytes())
        e.escrever(self.CAVE + 0x380, b"".join(wbc.SENHA_NOMES))
        self.tela(True)
        e.p32(self.LAY, p["login_vt"])
        e.p32(self.LAY + p.get("login_script", 0x2AC), self.OBJ)
        e.p32(self.LAY + 0xC4, self.EDT)
        e.stubs[p["lua_chama"]] = self._lua_chama
        if p.get("senha_letra"):
            e.stubs[p["senha_letra"]] = self._letra
        e.stubs[p["ok_login"]] = self._ok

    def tela(self, sim):
        self.e.p32(self.p["telas"], 0x50003000)
        self.e.p32(0x50003000 + self.p["tela_login"], self.LAY if sim else 0)

    def _lua_chama(self, e, ret):
        assert e.arg(0) == self.OBJ
        nome, fmt = e.cstr(e.arg(1)).decode(), e.cstr(e.arg(2)).decode()
        args = [e.arg(3 + i) for i in range(fmt.index(":"))]
        self.L.globals()[nome](*args)
        return 0, 0

    def _letra(self, e, ret):
        assert e.r["ecx"] == self.EDT
        self.campo += chr(e.arg(0))
        return 1, 4

    def _ok(self, e, ret):
        assert e.r["ecx"] == self.LAY
        self.oks += 1
        self.enviadas.append(self.L.eval("OnG()"))     # o OK do jogo chama o OnG (senha para o servidor)
        self.campo = ""
        return 0, 8

    def wbotj(self, f):
        txt = 0x60000000
        self.e.escrever(txt, b"WBOTJ" + f.encode() + b"\0")
        self.e.r["esp"] = 0x7FFF0000
        self.e.push(txt)
        self.e.rodar(self.ini)
        self.e.r["esp"] += 4

    def status(self):
        return self.e.u32(self.DIAG + 0x1B4)


def login_senha_nativa():
    r = Relatorio("Login: senha entregue por dentro do client (WBOTJ)")
    wbc = _wbc()
    p = wbc.OFICIAL_6403
    a = wbc.Asm(0x20000000)
    wbc.montar_tab(a, p, 0x20001000, 0x20002000)
    wbc.montar_chat(a, p, 0x20002000, 0x20003000, 0x20004000)
    cod = a.bytes()
    r.checa(bytes.fromhex("80f94a") in cod,
            "uiSendTestEvent tem o WBOTJ")
    r.checa(wbc.PATCH_VER >= b"WBOTP2180", "marca do patch nova (os clients sao refeitos)")
    C = ClientEmu(wbc)
    senha = "Testes#99abx"
    # estado sujo: falsas presas (jogo atras) e uma tentativa anterior na copia escondida
    C.L.execute("PE_LIGADO = true; math.randomseed(3)")
    for i, ch in enumerate("abc"):
        C.L.globals().OnKC(0, i, 3, ord(ch))
        C.L.globals().LGS_Eventos(False)
    C.L.execute("PE_LIGADO = false")
    r.checa(C.L.eval("LGS.sdc") > 0 and C.L.eval("LGS.pdc") == 3, "comeca com %d falsas presas e 3 letras antigas"
            % C.L.eval("LGS.sdc"))
    C.e.escrever(C.DIAG + 0x130, senha.encode("latin-1"))
    C.wbotj("0")
    r.checa(C.status() == 0x100 + len(senha), "status = 0x100 + %d (%#x)" % (len(senha), C.status()))
    r.checa(C.campo == "*" * len(senha), "campo com um '*' por letra (%r)" % C.campo)
    r.checa(C.L.eval("LGS.sdc") == 0, "fila de falsas zerada")
    r.checa(C.L.eval("OnG()") == senha, "copia escondida = a senha exata (sem as letras antigas)")
    r.checa(C.e.ler(C.DIAG + 0x130, 0x80) == bytes(0x80), "senha apagada da memoria do patch")
    r.checa(C.oks == 0, "WBOTJ0 nao aperta OK")
    # WBOTJ1: entrega e aperta OK na mesma chamada
    C.campo = ""
    C.e.escrever(C.DIAG + 0x130, senha.encode("latin-1"))
    C.wbotj("1")
    r.checa(C.oks == 1 and C.enviadas == [senha], "WBOTJ1 aperta OK e o jogo manda a senha exata (%s)" % C.enviadas)
    # nada esperando / sem tela de login
    C.wbotj("1")
    r.checa(C.status() == 1 and C.oks == 1, "sem senha esperando: nao faz nada (status 1)")
    C.e.escrever(C.DIAG + 0x130, b"xyz")
    C.tela(False)
    C.wbotj("1")
    r.checa(C.status() == 2 and C.oks == 1 and C.e.ler(C.DIAG + 0x130, 3) == bytes(3),
            "sem a tela de login: status 2, nao aperta OK e apaga a senha")
    # senha de 31 letras (o maximo do campo) e letras acentuadas (latin-1)
    C.tela(True)
    for s in ("a" * 31, "Çenha1"):
        C.campo = ""
        C.e.escrever(C.DIAG + 0x130, s.encode("latin-1"))
        C.wbotj("1")
        r.checa(C.enviadas[-1] == s, "senha %r entregue igual" % s)
    # o patch desliga as letras falsas (PE e o tratador do SI) e so com os bytes esperados
    mem = {p["lua_chama"]: p["lua_chama_orig"], p["ok_login"]: p["ok_login_orig"],
           p["senha_letra"]: p["senha_letra_orig"], p["pe_fn"]: p["pe_orig"], p["si_fn"]: p["si_orig"]}
    ler0 = wbc.ler
    wbc.ler = lambda h, ad, n: mem.get(ad, bytes(n))[:n]
    try:
        r.checa(wbc.com_senha(1, p), "client com os bytes esperados: recurso ligado")
        mem[p["pe_fn"]] = b"\xC3" + p["pe_orig"][1:]
        r.checa(wbc.com_senha(1, p), "letras falsas ja desligadas por nos: aceita")
        mem[p["lua_chama"]] = bytes(6)
        r.checa(not wbc.com_senha(1, p), "client diferente: sem o recurso (nao escreve nada)")
    finally:
        wbc.ler = ler0
    return r


def login_senha_nimbus():
    """v2.210: o client Nimbus (003) tem o mesmo script de protecao; WBOTJ com os enderecos dele, sem desenhar letra
    (os asteriscos vao pelo Lua), e o menu de entrada gravado nos XML do client."""
    r = Relatorio("Login Nimbus: senha salva pelo WBOTJ + menu de entrada permanente")
    wbc = _wbc()
    p = wbc.NIMBUS
    a = wbc.Asm(0x20000000)
    wbc.montar_tab(a, p, 0x20001000)
    r.checa(bytes.fromhex("80f94a") in a.bytes(), "uiSendTestEvent do Nimbus tem o WBOTJ")
    C = ClientEmu(wbc, p=p)
    senha = "Teste1#88"
    C.L.execute("PE_LIGADO = true; math.randomseed(5)")
    for i, ch in enumerate("zz"):
        C.L.globals().OnKC(0, i, 3, ord(ch))
        C.L.globals().LGS_Eventos(False)
    C.L.execute("PE_LIGADO = false")
    C.e.escrever(C.DIAG + 0x130, senha.encode("latin-1"))
    C.wbotj("1")
    r.checa(C.status() == 0x100 + len(senha), "status = 0x100 + %d (%#x)" % (len(senha), C.status()))
    r.checa(C.campo == "", "sem desenhar letra no campo (Nimbus: asteriscos pelo Lua)")
    r.checa(C.oks == 1 and C.enviadas == [senha], "OK com a senha exata pelo script (%s)" % C.enviadas)
    mem = {p["lua_chama"]: p["lua_chama_orig"], p["ok_login"]: p["ok_login_orig"],
           p["pe_fn"]: p["pe_orig"], p["si_fn"]: p["si_orig"]}
    ler0 = wbc.ler
    wbc.ler = lambda h, ad, n: mem.get(ad, bytes(n))[:n]
    try:
        r.checa(wbc.com_senha(1, p), "bytes do 003 conferidos: recurso ligado")
        mem[p["ok_login"]] = bytes(8)
        r.checa(not wbc.com_senha(1, p), "003 diferente: sem o recurso")
    finally:
        wbc.ler = ler0
    # menu de entrada nos XML (copia dos XML reais do 003)
    import shutil, tempfile, xml.etree.ElementTree as ET
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
    import nimbus_menu
    c003 = os.path.join(RAIZ, "..", "Nimbus Talisman Client (With Path 11 include) - Copia (3)")
    tmp = tempfile.mkdtemp()
    os.makedirs(os.path.join(tmp, "ui"))
    for n in ("lay_login.xml", "lay_select_character2.xml", "Frm_gamewatting.xml"):
        shutil.copyfile(nimbus_menu.achar(os.path.join(c003, "ui"), n), os.path.join(tmp, "ui", n))
    nimbus_menu.instalar(tmp)
    r.checa(nimbus_menu.instalar(tmp) == [], "instalar de novo nao muda nada (sem duplicar)")
    for n, w in (("lay_login.xml", "wbWConta"), ("lay_select_character2.xml", "wbWMundo"),
                 ("lay_select_character2.xml", "wbWLogin2"), ("Frm_gamewatting.xml", "wbWLogin")):
        f = os.path.join(tmp, "ui", n)
        raiz = ET.parse(f).getroot()
        r.checa(len([x for x in raiz.iter("Widget") if x.get("Name") == w]) == 1, "%s tem 1 %s" % (n, w))
    t = open(os.path.join(tmp, "ui", "lay_login.xml"), encoding="utf-8").read()
    r.checa("WCONTA_NIMBUS = true" in t and "@DIR@" not in t, "lista Accounts marcada como Nimbus, caminhos ui/")
    shutil.rmtree(tmp, True)
    # Lua: no Nimbus os asteriscos vao pelo SetText antes do WBOTJ
    fonte = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "fila", "frm_wbot_contas.lua"),
                 encoding="latin-1").read()
    r.checa("if WCONTA_NIMBUS and n and n > 0 then WCONTA_PorTexto(WCONTA_Campo(\"edtPassword\"), string.rep(\"*\", n))"
            in fonte, "WCONTA_Entregar poe n asteriscos no Nimbus")
    return r


# --- WBOT.bat (wbot_login.Gerente) com memoria e client falsos
class AmbFalso:
    def __init__(self, pasta, e=None):
        self.pasta, self.e = pasta, e or Emu()
        self.logs, self.enters, self.abertos, self.frente, self.teclas = [], [], [], 0, {}

    def log(self, *a):
        self.logs.append(" ".join(str(x) for x in a))

    def ler(self, h, ad, n):
        return self.e.ler(ad, n)

    def escrever(self, h, ad, b):
        self.e.escrever(ad, b)
        return True

    def pasta_ui(self, pasta):
        return os.path.join(pasta, "ui")

    def pasta_do_pid(self, pid):
        return self.pasta

    def enter(self, pid):
        self.enters.append(pid)

    def linha_launcher(self, pasta):
        return " ur;name=x"

    def abrir_client(self, pasta, linha):
        self.abertos.append(linha)
        return 900 + len(self.abertos)

    def fechar_client(self, pid):
        self.fechados = getattr(self, "fechados", []) + [pid]
        return True

    def barra_por(self, pid, ui, n, nome):
        self.barra = dict(getattr(self, "barra", {}), **{str(pid): (n, nome)})
        return True

    def barra_tirar(self, pid):
        getattr(self, "barra", {}).pop(str(pid), None)

    def pendurado(self, pid):
        return pid in getattr(self, "travados", ())

    def cpu_seg(self, pid):
        return 10.0

    # v2.225
    def titulo_mundo(self, pid):
        return getattr(self, "titulos", {}).get(pid)

    def criado_em(self, h):
        return getattr(self, "criados", {}).get(8, 555)

    def em_sandbox(self, h):
        return False

    def saiu_de_proposito(self, pid):
        return pid in getattr(self, "sairam", ())

    def tecla(self, vk):
        return self.teclas.get(vk, 0)

    def pid_da_frente(self):
        return self.frente


def _pasta_client():
    cli = tempfile.mkdtemp()
    os.makedirs(os.path.join(cli, "ui"))
    return cli


def _respostas(ui, ficha):
    try:
        return [l.rstrip("\n").split("\t")[1:] for l in open(os.path.join(ui, "wbot_r_%s.txt" % ficha), encoding="utf-8")]
    except OSError:
        return []


def login_gerente():
    import wbot_login as WL
    r = Relatorio("Login: WBOT.bat (wbot_login.py)")
    cli = _pasta_client()
    ui = os.path.join(cli, "ui")
    with open(os.path.join(ui, "wbot_senhas.txt"), "w") as f:
        f.write("beta\tsenhaB\ngama\tG4ma\n")
    os.makedirs(os.path.join(cli, "misc", "account", "beta", "Ruby Lotus (NEW)", "Heroi"))
    with open(os.path.join(cli, "misc", "account", "beta", "Ruby Lotus (NEW)", "Heroi", "client_user.ini"), "w") as f:
        f.write("x")
    with open(os.path.join(cli, "config.ini"), "w") as f:
        f.write('[User]\nLastLoginServer = "White Horse"\n')     # de outra conta: nao pode ser usado
    amb = AmbFalso(cli)
    G = WL.Gerente(amb)
    D = 0x20001000
    vivos = {7: (1, D)}
    t = [100.0]

    def aviso(txt):
        n = amb.e.ler(D + 12, 1)[0]
        amb.e.escrever(D + 0x10, b"M" + txt.encode() + b"\0")
        amb.e.escrever(D + 12, bytes([(n + 1) & 0xFF]))
        G.passo(t[0], vivos)

    seq = [0]

    def pedido(*campos):
        seq[0] += 1
        with open(os.path.join(ui, "wbot_lq_F1.txt"), "a", encoding="utf-8") as f:
            f.write("\t".join([str(seq[0])] + [str(c) for c in campos]) + "\n")

    def passa(s, txt=None):
        fim = t[0] + s
        while t[0] < fim:
            t[0] += 0.5
            if txt:
                aviso(txt)
            else:
                G.passo(t[0], vivos)

    G.passo(t[0], vivos)
    aviso("L\tF1\tbeta")
    r.checa(G.cli[7].tela == "login" and G.cli[7].ficha == "F1", "aviso da tela de login: tela e ficha")
    # 1. clique numa conta com senha, sem Auto enter
    pedido("senha", "beta", 0)
    passa(0.5, "L\tF1\tbeta")
    resp = _respostas(ui, "F1")
    r.checa(resp and resp[-1] == ["senha", "beta", "6", "0"], "responde 'senha beta 6 0' (%s)" % resp[-1:])
    r.checa(amb.e.ler(D + 0x130, 7) == b"senhaB\0", "senha posta na memoria do client")
    r.checa(G.cli[7].tent is None, "so preencher nao comeca tentativa")
    # o client entregou (WBOTJ0): status muda
    amb.e.escrever(D + 0x130, bytes(0x80))
    amb.e.p32(D + 0x1B4, 0x106)
    amb.e.p32(D + 0x1B8, 1)
    passa(0.5, "L\tF1\tbeta")
    r.checa(any("delivered inside the client (6 letters)" in l for l in amb.logs), "log: senha entregue (6 letras)")
    # 2. conta sem senha
    pedido("senha", "alfa", 1)
    passa(0.5, "L\tF1\talfa")
    r.checa(_respostas(ui, "F1")[-1] == ["semsenha", "alfa"], "conta sem senha: 'semsenha'")
    # 3. o jogador apertou OK; servidor ocupado (fica no login): Retry em 20 s
    pedido("tentou", "beta")
    passa(0.5, "L\tF1\tbeta")
    r.checa(G.cli[7].tent and G.cli[7].tent["conta"] == "beta", "OK do jogador = tentativa de beta")
    antes = len(_respostas(ui, "F1"))
    passa(WL.RE_ESPERA + 1, "L\tF1\tbeta")
    resp = _respostas(ui, "F1")
    r.checa(len(resp) > antes and resp[-1][:3] == ["entrar", "beta", "6"], "ainda no login em 20 s: 'entrar beta' (%s)"
            % resp[-1:])
    r.checa(amb.e.ler(D + 0x130, 6) == b"senhaB", "senha de novo na memoria para o WBOTJ1")
    # 4. senha nao usada em 10 s = apagada da memoria
    passa(WL.SENHA_VALE + 1, "L\tF1\tbeta")
    r.checa(amb.e.ler(D + 0x130, 6) == bytes(6), "senha nao usada: apagada da memoria do client")
    # 5. o jogador troca a conta do campo: acabou a tentativa
    passa(1, "L\tF1\toutra")
    passa(4, "L\tF1\toutra")
    r.checa(G.cli[7].tent is None, "conta trocada no campo: tentativa cancelada")
    n = len(_respostas(ui, "F1"))
    passa(WL.RE_ESPERA + 2, "L\tF1\toutra")
    r.checa(len(_respostas(ui, "F1")) == n, "sem tentativa: nunca entra sozinho")
    # 6. Retry desligado
    with open(os.path.join(ui, "wbot_contas_cfg.txt"), "w") as f:
        f.write("entrar=0\nretry=0\n")
    pedido("tentou", "beta")
    passa(0.5, "L\tF1\tbeta")
    n = len(_respostas(ui, "F1"))
    passa(WL.RE_ESPERA + 2, "L\tF1\tbeta")
    r.checa(len(_respostas(ui, "F1")) == n and G.cli[7].tent is None, "Retry desligado: nao tenta de novo")
    os.remove(os.path.join(ui, "wbot_contas_cfg.txt"))
    # 7. clique com Auto enter -> lista de mundos -> escolhe o mundo da pasta da conta (nao o do config.ini)
    pedido("senha", "beta", 1)
    passa(0.5, "L\tF1\tbeta")
    r.checa(G.cli[7].tent and G.cli[7].tent["conta"] == "beta", "clique com Auto enter comeca a tentativa")
    passa(1, "S\tF1\tL\tWhite Horse")
    r.checa(_respostas(ui, "F1")[-1] == ["mundo", "Ruby Lotus (NEW)"], "pede o mundo da conta: %s"
            % _respostas(ui, "F1")[-1:])
    # 8. queda na escolha do mundo: Enter, voltar, login de novo, mesmo mundo
    q = amb.e.u32(D + 0x1D0)
    amb.e.p32(D + 0x1D0, q + 1)
    passa(0.5, "S\tF1\tL\t")
    r.checa(amb.enters and _respostas(ui, "F1")[-1] == ["voltar"], "queda: Enter na caixa e 'voltar'")
    passa(0.5, "L\tF1\tbeta")
    r.checa(_respostas(ui, "F1")[-1][:2] == ["entrar", "beta"], "de volta ao login: 'entrar beta'")
    ne = len(amb.enters)
    passa(3, "S	F1	LQ	")
    r.checa(len(amb.enters) == ne, "v2.181: depois de voltar ao login, um aviso velho 'Q' nao aperta Enter (Enter no login = OK vazio)")
    passa(1, "S\tF1\tL\tRuby Lotus (NEW)")
    passa(1, "S\tF1\t-\t")          # OK na lista: a lista some
    passa(WL.MUNDO_CONFIRMA + 1, "S\tF1\t-\t")
    r.checa(G.contas_de(cli).mundos_guardados().get("beta") is None, "v2.181: a lista sumir nao guarda o mundo")
    # 9. entrou no jogo: avisos param
    passa(WL.CONTA_LOGADA + 2)
    r.checa(G.cli[7].tela == "jogo" and G.cli[7].tent is None, "sem avisos: no jogo, tentativa acabou")
    r.checa(G.contas_de(cli).mundos_guardados().get("beta") == "Ruby Lotus (NEW)", "entrou no jogo: mundo guardado")
    on = open(os.path.join(ui, "wbot_contas_on.txt")).read().split()
    r.checa(on == ["beta"], "beta marcada como logada (%s)" % on)
    # 10. saiu de proposito (volta ao login): nunca entra sozinho
    n = len(_respostas(ui, "F1"))
    passa(WL.RE_ESPERA + 5, "L\tF1\tbeta")
    r.checa(len(_respostas(ui, "F1")) == n, "voltou ao login de proposito: nao reloga")
    # 11. + Open: abre um client e, quando a tela de login dele avisa, entra com a conta
    with open(os.path.join(ui, "wbot_abrir.txt"), "w") as f:
        f.write("123\tgama\n")
    passa(2)
    r.checa(amb.abertos == [" ur;name=x"], "+ Open abriu um client")
    pid = 901
    vivos[pid] = (2, 0x20005000)
    amb.e.escrever(0x20005000 + 0x10, b"ML\tF2\t\0")
    amb.e.escrever(0x20005000 + 12, b"\x01")
    G.passo(t[0], vivos)
    amb.e.escrever(0x20005000 + 12, b"\x02")
    t[0] += 0.5
    G.passo(t[0], vivos)
    r.checa(_respostas(ui, "F2") and _respostas(ui, "F2")[-1][:2] == ["entrar", "gama"],
            "client novo: 'entrar gama' (%s)" % _respostas(ui, "F2")[-1:])
    r.checa(amb.e.ler(0x20005000 + 0x130, 4) == b"G4ma", "senha da gama na memoria do client novo")
    # 12. setas na lista de mundos so na janela da frente
    vivos.pop(pid)
    passa(0.5, "S\tF1\tL\tRuby Lotus (NEW)")
    amb.frente = 7
    amb.teclas[0x28] = 0x8000
    G.setas(t[0])
    k = open(os.path.join(ui, "wbot_k_F1.txt")).read().split()
    r.checa(k == ["0", "1"], "seta para baixo contada (%s)" % k)
    return r


# --- ponta a ponta: Lua da lista Accounts + WBOT.bat + rotina nativa
LUA_TELA = r"""
local function W(nome, x, y, w, h)
    local o = {nome = nome, vis = true, txt = "", x = 0, y = 0, chk = false, r = {x or 0, y or 0, w or 1, h or 1}}
    function o:getVisible() return self.vis end
    function o:Show() self.vis = true end
    function o:Hide() self.vis = false end
    function o:SetText(t) self.txt = t; if self.aoMudar then self.aoMudar(t) end end
    function o:getText() return self.txt end
    function o:MoveTo(x, y) self.x, self.y = x, y end
    function o:SetFocus() FOCO = self.nome end
    function o:getChecked() return self.chk end
    function o:SetChecked(v) self.chk = v end
    return o
end
CAMPOS = {edtUsername = W("edtUsername", 478, 338, 190, 22), edtPassword = W("edtPassword", 477, 372, 190, 22),
          btOK = W("btOK", 495, 442, 110, 22)}
FRM = W("frmLogin", 400, 300, 294, 220)
FORM = W("frmWC"); FORM.vis = false
MINI = W("frmWCm"); MINI.vis = false
FILHOS = {lbWCt = W("lbWCt"), lbWCd = W("lbWCd"), ebWCs = W("ebWCs"), cbWCe = W("cbWCe"), cbWCr = W("cbWCr"),
          lbWCmt = W("lbWCmt")}
for i = 1, 10 do
    FILHOS["btWC" .. i] = W("btWC" .. i); FILHOS["lbWC" .. i] = W("lbWC" .. i)
    FILHOS["lbWC" .. i .. "on"] = W("on" .. i); FILHOS["cbWM" .. i] = W("cbWM" .. i)
end
for _, n in ipairs({"btWCa", "btWCb", "lbWCp"}) do FILHOS[n] = W(n) end
SELF = W("wbWConta")
SAPI = {GetChild = function(w, n) if n == "frmWC" then return FORM end if n == "frmWCm" then return MINI end
    return FILHOS[n] end}
function uiGetglobal(n)
    if n == "layLogin.frmLogin" then return FRM end
    local _, _, c = string.find(n, "^layLogin%.frmLogin%.(.+)$")
    if c then return CAMPOS[c] end
end
function uiGetWidgetRect(w) if w and w.r then return w.r[1], w.r[2], w.r[3], w.r[4] end return 0, 0, 1, 1 end
EVENTOS = {}
function uiSendTestEvent(e) table.insert(EVENTOS, e); if TESTE_EVENTO then TESTE_EVENTO(e) end end
function PASSA(s) for i = 1, s * 10 do WCONTA_Tick(SELF, 100); if APOS_TICK then APOS_TICK() end end end
"""


def login_ponta_a_ponta():
    import wbot_login as WL
    r = Relatorio("Login: lista Accounts + WBOT.bat + rotina nativa (usuario mexendo no PC)")
    wbc = _wbc()
    cli = _pasta_client()
    ui = os.path.join(cli, "ui")
    d = ui.replace(os.sep, "/") + "/"
    for n in ("alfa", "beta"):
        os.makedirs(os.path.join(cli, "misc", "account", n))
    L = _lua()
    L.execute(LGS)
    L.execute(LUA_TELA)
    L.execute(open(os.path.join(AQUI, "..", "fila", "frm_wbot_contas.lua"), encoding="latin-1").read())
    L.globals().WCONTA_DIR = d
    C = ClientEmu(wbc, L)            # mesma memoria para o client emulado e o WBOT.bat
    amb = AmbFalso(cli, C.e)
    G = WL.Gerente(amb)
    D = C.DIAG
    vivos = {7: (1, D)}
    t = [100.0]
    log_ev = []

    def evento(e):
        # o desvio do uiSendTestEvent: texto do WBOTE na memoria, contadores, e o WBOTJ roda a rotina nativa
        log_ev.append((t[0], e))
        if e.startswith("WBOTE"):
            C.e.escrever(D + 0x10, e[5:].encode("latin-1")[:0xBF] + b"\0")
        elif e.startswith("WBOTJ"):
            C.wbotj(e[5:6])
            L.globals().CAMPOS.edtPassword.txt = C.campo
        elif len(e) == 5 and e.startswith("WBOT") and "A" <= e[4] <= "P":
            i = D + ord(e[4]) - 65
            C.e.escrever(i, bytes([(C.e.ler(i, 1)[0] + 1) & 0xFF]))
    L.globals().TESTE_EVENTO = evento
    # o "WBOT.bat" roda a cada 0,1 s, junto com os ticks do Lua; o jogo trata as letras falsas (se o PE estivesse ligado)

    def apos():
        t[0] += 0.1
        G.passo(t[0], vivos)
    L.globals().APOS_TICK = apos
    # a lista: senha salva pela caixa da lista (texto puro)
    L.execute("WCONTA_Minimizar(false); PASSA(1)")
    L.execute("CAMPOS.edtUsername.txt = 'beta'; FILHOS.ebWCs.txt = 'Senha#B9'; WCONTA_SenhaSalvar(); PASSA(1)")
    r.checa(open(d + "wbot_senhas.txt").read() == "beta\tSenha#B9\n", "senha salva pela lista")
    r.checa(L.eval("FILHOS.lbWC2.txt") == "beta *", "conta com '*'")
    # estado sujo no script do jogo: o jogador digitou com o jogo atras (falsas presas, letras antigas)
    C.L.execute("PE_LIGADO = true; math.randomseed(5)")
    for i, ch in enumerate("lixo"):
        C.L.globals().OnKC(0, i, 3, ord(ch))
        C.L.globals().LGS_Eventos(False)
    C.L.execute("PE_LIGADO = false")
    # 1. clique sem Auto enter: preenche e confere os asteriscos
    L.execute("WCONTA_Clique(2); PASSA(3)")
    r.checa(L.eval("CAMPOS.edtUsername.txt") == "beta" and L.eval("CAMPOS.edtPassword.txt") == "********",
            "clique: conta no Account e 8 asteriscos (%r)" % L.eval("CAMPOS.edtPassword.txt"))
    r.checa(str(L.eval("FILHOS.lbWCd.txt")).startswith("Password ready"), "lista: 'Password ready: press Ok'")
    r.checa(C.oks == 0, "sem Auto enter nao aperta OK")
    r.checa(C.L.eval("OnG()") == "Senha#B9", "script do jogo com a senha exata (sem 'lixo' nem falsas)")
    # 2. Auto enter: clique = entra direto
    L.execute("FILHOS.cbWCe.chk = true; WCONTA_EntrarClique(FILHOS.cbWCe); WCONTA_Clique(2); PASSA(3)")
    r.checa(C.oks == 1 and C.enviadas[-1] == "Senha#B9", "Auto enter: OK com a senha exata (%s)" % C.enviadas)
    ev = [e for _, e in log_ev]
    r.checa(not any(e.startswith(("WBOTEP", "WBOTO", "WBOTH", "WBOTG")) for e in ev),
            "nada de digitar, clicar no campo ou ler o campo")
    # 3. servidor ocupado: fica no login; o WBOT.bat tenta de novo sozinho (Retry) e entra
    L.execute("PASSA(%d)" % (WL.RE_ESPERA + 2))
    r.checa(C.oks == 2 and C.enviadas[-1] == "Senha#B9", "Retry: entrou de novo com a senha exata (%d OKs)" % C.oks)
    r.checa("WBOTX" in [e for _, e in log_ev], "Retry fecha a caixa 'Login server is busy' (WBOTX)")
    lg = " | ".join(amb.logs)
    r.checa("[game] login screen: 1 s after filling, the password field has 8 chars" in lg,
            "v2.181: o log do WBOT.bat mostra o que o client viu")
    # 4. o texto da memoria nunca foi sobrescrito antes de o WBOT.bat ler: no maximo 1 WBOTE a cada 0,25 s
    tes = [tt for tt, e in log_ev if e.startswith("WBOTE")]
    r.checa(all(b - a >= 0.25 - 1e-6 for a, b in zip(tes, tes[1:])), "uma mensagem por vez pela memoria")
    # 5. o quadro de login some (entrou): avisos param, conta logada
    L.execute("FRM.vis = false; PASSA(%d)" % (WL.CONTA_LOGADA + 2))
    r.checa(G.cli[7].tela == "jogo" and G.cli[7].tent is None, "entrou: tentativa acabou")
    r.checa(open(d + "wbot_contas_on.txt").read().split() == ["beta"], "beta logada (cor #CDDD22 nas outras listas)")
    # 6. voltou ao login de proposito: nada acontece sozinho
    oks = C.oks
    L.execute("FRM.vis = true; PASSA(%d)" % (WL.RE_ESPERA + 3))
    r.checa(C.oks == oks, "voltou ao login de proposito: nao entra sozinho")
    # 7. WBOT.bat fechado: o clique avisa no titulo
    L.globals().APOS_TICK = lambda: None
    L.execute("FILHOS.cbWCe.chk = false; WCONTA_EntrarClique(FILHOS.cbWCe); WCONTA_Clique(2); PASSA(%d)"
              % (L.eval("WCONTA_ESPERA_BAT") + 2))
    r.checa(L.eval("FILHOS.lbWCt.txt") == "Open WBOT.bat", "sem o WBOT.bat: titulo 'Open WBOT.bat'")
    return r


def login_lista_contas():
    r = Relatorio("Login: lista Accounts (ordem, logadas, paginas, ocultar, minimizar)")
    cli = _pasta_client()
    d = os.path.join(cli, "ui").replace(os.sep, "/") + "/"
    nomes = ["conta%02d" % i for i in range(13, 0, -1)]
    with open(d + "wbot_contas.txt", "w") as f:
        f.write("\n".join(nomes) + "\n")
    with open(d + "wbot_contas_on.txt", "w") as f:
        f.write("conta03\n")
    L = _lua()
    L.execute(LUA_TELA)
    L.execute(open(os.path.join(AQUI, "..", "fila", "frm_wbot_contas.lua"), encoding="latin-1").read())
    L.globals().WCONTA_DIR = d
    L.execute("CAMPOS.edtUsername.txt = 'conta09'; PASSA(3)")
    r.checa(L.eval("MINI.vis") is True and L.eval("FORM.vis") is False, "comeca minimizada")
    r.checa(L.eval("MINI.x") == 400 + 294 + 8 and L.eval("MINI.y") == 300, "a direita do quadro de login")
    ev = list(L.globals().EVENTOS.values())
    r.checa(any(str(x).startswith("WBOTEML\t") and str(x).endswith("\tconta09") for x in ev) and "WBOTM" in ev,
            "aviso ao WBOT.bat com a ficha e a conta do campo")
    L.execute("WCONTA_Minimizar(false); PASSA(1)")
    r.checa(L.eval("FILHOS.lbWC1.txt") == "conta01" and L.eval("FILHOS.lbWC10.txt") == "conta10", "ordem alfabetica")
    r.checa(L.eval("FILHOS.lbWC3on.vis") is True and L.eval("FILHOS.lbWC3.vis") is False, "logada na cor #CDDD22")
    open(d + "wbot_contas_on.txt", "w").close()
    L.execute("PASSA(2)")
    r.checa(L.eval("FILHOS.lbWC3on.vis") is False, "saiu do jogo: volta ao branco")
    r.checa(L.eval("FILHOS.lbWCp.txt") == "1/2", "paginas")
    L.execute("WCONTA_Pagina(1)")
    r.checa(L.eval("FILHOS.lbWC1.txt") == "conta11" and L.eval("FILHOS.btWC4.vis") is False, "2a pagina: 3 contas")
    L.execute("WCONTA_Clique(2)")
    r.checa(L.eval("CAMPOS.edtUsername.txt") == "conta12" and L.eval("FOCO") == "edtPassword",
            "conta sem senha: nome no Account e foco na senha")
    r.checa(str(L.eval("FILHOS.lbWCd.txt")).startswith("No password"), "avisa que nao tem senha salva")
    L.execute("WCONTA_Ocultar(1)")
    r.checa(L.eval("FILHOS.lbWC1.txt") == "conta12" and "conta11" in open(d + "wbot_contas_ocultas.txt").read(),
            "clique direito tira da lista")
    L.execute("CAMPOS.edtUsername.txt = 'nova'; WCONTA_Adicionar()")
    r.checa("nova" in open(d + "wbot_contas_extra.txt").read().split(), "Add poe a conta do campo na lista")
    L.execute("WCONTA_Minimizar(true); PASSA(1)")
    r.checa(L.eval("FORM.vis") is False and L.eval("MINI.vis") is True, "'-' minimiza")
    L.execute("FRM.vis = false; EVENTOS = {}; PASSA(1)")
    r.checa(L.eval("MINI.vis") is False and L.eval("table.getn(EVENTOS)") == 0,
            "sem o quadro de login: a caixa some e nao avisa")
    return r


def login_conectando():
    """v2.193 (pedido do usuario): o OK do mundo sai rapido e, com "Connecting to the server, please wait a moment (N)"
    por 18 s sem fila nem tela de personagens, o bot aperta o Cancel (Enter) e escolhe o mundo + OK de novo."""
    import wbot_login as WL
    r = Relatorio("Login: OK do mundo rapido e Cancel do Connecting em 18 s")
    cli = _pasta_client()
    ui = os.path.join(cli, "ui")
    d = ui.replace(os.sep, "/") + "/"
    L = _lua()
    L.execute(r"""
    CLIQUES = {}; TESTE = {}; SELLINE = -1; AGREE = true
    function uiSendTestEvent(e) table.insert(TESTE, e) end
    function uiGetglobal(n) return nil end
    SAPI = {GetChild = function() return nil end}
    """)
    L.execute(open(os.path.join(AQUI, "..", "fila", "frm_wbot_contas.lua"), encoding="latin-1").read())
    L.globals().WCONTA_DIR = d
    L.execute(r"""
    WCONTA.ficha = "C7"
    WMUNDO_Clicar = function(w, dx, dy) table.insert(CLIQUES, w.nome) return true end
    WMUNDO_Achar = function(l, nome) return 0 end
    WMUNDO_Status = function() end
    LISTA = {nome = "lista"}
    function LISTA:SetSelect(i) SELLINE = i end
    function LISTA:getSelectLine() return SELLINE end
    OKB = {nome = "ok"}
    CK = {nome = "agree"}
    function CK:getChecked() return AGREE end
    FR = true
    WMUNDO_Lista = function() if FR then return {}, LISTA, OKB, CK end return nil end
    WCONTA_Visivel = function() return true end
    WMUNDO.pend = {cmd = "mundo", nome = "Ruby Lotus (NEW)"}
    function PASSA(s) local n = math.floor(s / 0.1 + 0.5) for _ = 1, n do WMUNDO_Tick(nil, 100) end end
    """)
    L.execute("PASSA(0.1)")
    L.execute("WMUNDO.pend = {cmd = 'mundo', nome = 'Ruby Lotus (NEW)'}")
    L.execute("PASSA(1.0)")
    cl = list(L.eval("CLIQUES").values())
    r.checa(cl and cl[-1] == "ok", "OK clicado em ate 1 s depois do pedido (%s)" % cl)
    r.checa(L.eval("WMUNDO.okT ~= nil"), "espera o Connecting depois do OK")
    L.execute("PASSA(17)")
    lq = open(d + "wbot_lq_C7.txt").read()
    r.checa("cancelar" not in lq, "antes de 18 s nao cancela")
    L.execute("PASSA(1.5)")
    lq = open(d + "wbot_lq_C7.txt").read()
    r.checa("\tcancelar" in lq, "18 s ainda na lista: pede o Cancel ao WBOT.bat")
    L.execute("CLIQUES = {}; TESTE = {}; PASSA(3)")
    cl = list(L.eval("CLIQUES").values())
    te = list(L.eval("TESTE").values())
    r.checa("WBOTX" in te and cl and cl[-1] == "ok", "depois do Cancel fecha as caixas e escolhe + OK de novo (%s %s)" % (te, cl))
    # fila ou lista sumiu: nao cancela
    L.execute("FR = false; PASSA(0.2); FR = true; PASSA(20)")
    lq2 = open(d + "wbot_lq_C7.txt").read()
    r.checa(lq2.count("cancelar") == lq.count("cancelar"), "saiu da lista (entrou): nao cancela mais")
    # WBOT.bat: o pedido "cancelar" = Enter na janela do jogo
    amb = AmbFalso(cli)
    G = WL.Gerente(amb)
    D = 0x20005000
    vivos = {7: (1, D)}
    t = [100.0]

    def aviso(txt):
        n = amb.e.ler(D + 12, 1)[0]
        amb.e.escrever(D + 0x10, b"M" + txt.encode() + b"\0")
        amb.e.escrever(D + 12, bytes([(n + 1) & 0xFF]))
        G.passo(t[0], vivos)
    for _ in range(3):
        t[0] += 0.5
        aviso("S\tC8\tL\tRuby Lotus (NEW)")
    with open(os.path.join(ui, "wbot_lq_C8.txt"), "w", encoding="utf-8") as f:
        f.write("1\tcancelar\n")
    t[0] += 0.5
    aviso("S\tC8\tL\tRuby Lotus (NEW)")
    r.checa(amb.enters.count(7) == 1, "WBOT.bat aperta Enter (Cancel) uma vez (%s)" % amb.enters)
    r.checa(WL.RE_MUNDO_ESPERA > 18 + 3, "reserva do WBOT.bat depois do Cancel do Lua (%s s)" % WL.RE_MUNDO_ESPERA)
    return r


def login_mundo_e_jogo():
    """v2.182 (pedidos do usuario): "+ Open" com o mundo escolhido na lista ("Open in:"); depois do mundo o bot entra
    no jogo pelo mesmo Auto enter do WBOT (frm_wbot_fila.lua: personagem marcado), senao o ultimo que entrou."""
    import wbot_login as WL
    r = Relatorio("Login: mundo do + Open e Enter Game")
    cli = _pasta_client()
    ui = os.path.join(cli, "ui")
    d = ui.replace(os.sep, "/") + "/"
    for c, m, pers in (("gama", "Ruby Lotus (NEW)", "Velho"), ("gama", "White Horse", "Char30"), ("beta", "Moon", "X")):
        os.makedirs(os.path.join(cli, "misc", "account", c, m, pers))
        open(os.path.join(cli, "misc", "account", c, m, pers, "client_user.ini"), "w").close()
    with open(os.path.join(ui, "wbot_senhas.txt"), "w") as f:
        f.write("gama\tG4ma\n")
    amb = AmbFalso(cli)
    G = WL.Gerente(amb)
    t = [100.0]
    G.passo(t[0], {7: (1, 0x20001000)})
    ms = open(os.path.join(ui, "wbot_mundos.txt")).read().split("\n")
    r.checa(ms[:3] == ["Moon", "Ruby Lotus (NEW)", "White Horse"], "mundos conhecidos gravados para a lista (%s)" % ms)
    # Lua: botao "Open in:" e o pedido do + Open
    L = _lua()
    L.execute(LUA_TELA)
    L.execute("FILHOS.btWCw = (function() local o = {txt = ''} function o:SetText(t) self.txt = t end "
              "function o:getText() return self.txt end function o:getVisible() return true end return o end)()")
    L.execute(open(os.path.join(AQUI, "..", "fila", "frm_wbot_contas.lua"), encoding="latin-1").read())
    L.globals().WCONTA_DIR = d
    L.execute("WCONTA_Minimizar(false); PASSA(1)")
    r.checa(L.eval("FILHOS.btWCw.txt") == "Open in: last world", "padrao: ultimo mundo de cada conta")
    L.execute("WCONTA_MundoAbrir(1); WCONTA_MundoAbrir(1); WCONTA_MundoAbrir(1)")
    r.checa(L.eval("FILHOS.btWCw.txt") == "Open in: White Horse", "clique escolhe o mundo (%s)" % L.eval("FILHOS.btWCw.txt"))
    r.checa("mundo=White Horse" in open(d + "wbot_contas_cfg.txt").read(), "escolha guardada")
    L.execute("WCONTA_MundoAbrir(-1)")
    r.checa(L.eval("FILHOS.btWCw.txt") == "Open in: Ruby Lotus (NEW)", "clique direito volta")
    L.execute("WCONTA_MundoAbrir(1); WCONTA.marca = {gama = true}; WCONTA_Abrir()")
    linha = open(d + "wbot_abrir.txt").read().strip().split("\t")
    r.checa(linha[1:] == ["@White Horse", "gama"], "+ Open grava o mundo (%s)" % linha)
    # WBOT.bat: abre, entra, escolhe o mundo pedido e, quando a lista some, pede Enter Game com o ultimo personagem
    D = 0x20005000
    t[0] += 2
    G.passo(t[0], {7: (1, 0x20001000)})
    r.checa(amb.abertos, "abriu o client")
    vivos = {7: (1, 0x20001000), 901: (2, D)}

    def aviso(txt):
        n = amb.e.ler(D + 12, 1)[0]
        amb.e.escrever(D + 0x10, b"M" + txt.encode() + b"\0")
        amb.e.escrever(D + 12, bytes([(n + 1) & 0xFF]))
        G.passo(t[0], vivos)

    def passa(s, txt):
        fim = t[0] + s
        while t[0] < fim:
            t[0] += 0.5
            aviso(txt)
    passa(1, "L\tF9\t")
    passa(1, "S\tF9\tL\tRuby Lotus (NEW)")
    resp = _respostas(ui, "F9")
    r.checa(["mundo", "White Horse"] in resp, "escolhe o mundo pedido no + Open (%s)" % resp)
    passa(1, "S\tF9\tL\tWhite Horse")
    passa(WL.JOGAR_ESPERA + 1, "S\tF9\t-\t")
    resp = _respostas(ui, "F9")
    r.checa(resp[-1] == ["jogar", "Char30"], "lista sumiu: Enter Game com o ultimo personagem desse mundo (%s)" % resp[-1:])
    n = len(resp)
    passa(5, "S\tF9\t-\t")
    r.checa(len(_respostas(ui, "F9")) == n, "nao repete antes da recarga do botao (32 s)")
    t[0] += WL.CONTA_LOGADA + 1
    G.passo(t[0], vivos)
    r.checa(G.cli[901].tela == "jogo" and G.cli[901].tent is None, "entrou no jogo: tentativa acabou")
    r.checa(G.contas_de(cli).mundos_guardados().get("gama") == "White Horse", "mundo da conta = o escolhido")
    # Lua da tela de personagens: usa o Auto enter da fila (personagem marcado), Off nao entra
    for caso, marca, modo, esperado in (("marcado", "Mago", "auto", 1), ("sem marca", None, "auto", 2),
                                        ("Off", "Mago", "off", None)):
        W = _lua()
        W.execute(r"""
        CHARS = {"Velho", "Mago", "Char30"}; SEL = 0; ENTROU = 0; MUNDO_PEDIDO = nil
        function uiCharGetRoleCount() return table.getn(CHARS) end
        function uiCharGetRoleInfo(i) return CHARS[i + 1], 0, 0, 0, false, false end
        function uiCharSelectRole(i) SEL = i end
        function uiCharGetCurrentRoleIndex() return SEL end
        function uiCharEnterGame() ENTROU = ENTROU + 1 end
        function uiGetglobal(n) return nil end
        function uiSendTestEvent(e) end
        SAPI = {GetChild = function() return nil end}
        """)
        if marca:
            nm = "".join(ch if ch.isalnum() else "_%02x" % ord(ch) for ch in marca)
            with open(d + "wbot_%s.cfg" % nm, "w") as f:
                f.write("WBotEntra=1\nWBotEntraT=5\n")
        W.execute(open(os.path.join(AQUI, "..", "fila", "frm_wbot_contas.lua"), encoding="latin-1").read())
        W.globals().WCONTA_DIR = d
        import shutil
        shutil.copyfile(os.path.join(AQUI, "..", "fila", "frm_wbot_fila.lua"), d + "frm_wbot_fila.lua")
        W.execute("WMUNDO_Fila(); WLOGIN.modo = '%s'; WLOGIN_Mundo = function(n) MUNDO_PEDIDO = n end" % modo)
        W.execute("WMUNDO.jogo = {nome = 'Char30', prox = 0, passo = 1}")
        for _ in range(30):
            W.execute("WMUNDO.t = WMUNDO.t + 0.1; WMUNDO_Jogar(nil)")
        if esperado is None:
            r.checa(W.eval("ENTROU") == 0, "%s: nao entra" % caso)
        else:
            r.checa(W.eval("ENTROU") == 1 and W.eval("SEL") == esperado,
                    "%s: Enter Game com %s (sel %s)" % (caso, ["Velho", "Mago", "Char30"][esperado], W.eval("SEL")))
        if marca:
            os.remove(d + "wbot_%s.cfg" % nm)
    return r


def login_mundo_da_conta():
    """v2.184 (usuario, 09/12): a account5 tinha um personagem de teste criado no White Horse; depois de uma queda o
    relogin foi para o White Horse (pasta de mundo mais nova), entrou com o Char30 nivel 1 de la e o WBOT deu Start
    (o wbot_Char30.cfg e por nome e vale para os dois Char30)."""
    import time as _t
    import wbot_login as WL
    r = Relatorio("Login: mundo da conta (personagem de teste noutro mundo)")
    cli = _pasta_client()
    ui = os.path.join(cli, "ui")
    d = ui.replace(os.sep, "/") + "/"
    for c, m in (("beta", "Ruby Lotus (NEW)"), ("beta", "White Horse"), ("delta", "White Horse"),
                 ("delta", "Ruby Lotus (NEW)")):
        os.makedirs(os.path.join(cli, "misc", "account", c, m, "Char30"))
        open(os.path.join(cli, "misc", "account", c, m, "Char30", "client_user.ini"), "w").close()
        _t.sleep(0.05)
    with open(os.path.join(ui, "wbot_senhas.txt"), "w") as f:
        f.write("beta\tB\ndelta\tD\n")
    with open(os.path.join(ui, "wbot_mundo_contas.txt"), "w") as f:
        f.write("beta\tWhite Horse\n")       # entrada velha/errada do arquivo antigo
    amb = AmbFalso(cli)
    G = WL.Gerente(amb)
    C = G.contas_de(cli)
    r.checa(C.mundo("beta") == "Ruby Lotus (NEW)",
            "pasta: vale o 1o mundo da conta, nao o do personagem de teste (%s)" % C.mundo("beta"))
    C.guardar_mundo_bot("delta", "Ruby Lotus (NEW)")
    r.checa(C.mundo("delta") == "Ruby Lotus (NEW)", "mundo em que o bot entrou vem antes da pasta")
    # client: o jogador escolheu Ruby na lista com a delta (sem tentativa); a conexao cai -> volta para Ruby
    D = 0x20005000
    t = [100.0]
    vivos = {7: (1, D)}
    G.passo(t[0], vivos)

    def aviso(txt):
        n = amb.e.ler(D + 12, 1)[0]
        amb.e.escrever(D + 0x10, b"M" + txt.encode() + b"\0")
        amb.e.escrever(D + 12, bytes([(n + 1) & 0xFF]))
        G.passo(t[0], vivos)
    for txt in ("L\tF1\tdelta", "S\tF1\tL\tRuby Lotus (NEW)", "S\tF1\t-\t"):
        t[0] += 0.5
        aviso(txt)
    c = G.cli[7]
    c.conta = "delta"
    for txt in ("S\tF1\tL\tRuby Lotus (NEW)", "S\tF1\t-\t"):
        t[0] += 0.5
        aviso(txt)
    C.guardar_mundo_bot("delta", "White Horse")        # mesmo com outro mundo guardado, o deste client vale
    c.tent = None
    c.queda(t[0])
    r.checa(c.tent and c.tent["mundo"] == "Ruby Lotus (NEW)",
            "queda sem tentativa: o mundo escolhido neste client (%s)" % (c.tent and c.tent["mundo"]))
    # Lua: Start automatico so no mundo gravado do personagem
    with open(d + "wbot_Char30.cfg", "w") as f:
        f.write("WBotEntraStart=1\nWBotEntraMundo=Ruby Lotus (NEW)\n")
    for mundo, esperado in (("White Horse", False), ("Ruby Lotus (NEW)", True), (None, False)):
        W = _lua()
        W.execute("MSG = nil; function uiClientMsg(m) MSG = m end; function uiSendTestEvent(e) end; "
                  "QUADRO = nil; layWorld_frmMapEx_lbUserPos_OnUpdate = function() end; "
                  "function uiGetMyInfo(k) return 'Char30' end")
        W.globals().WLOGIN_DIR = d
        W.execute(open(os.path.join(AQUI, "..", "fila", "frm_wbot_fila.lua"), encoding="latin-1").read())
        W.globals().WLOGIN_MUNDO_ATUAL = mundo
        W.execute("WBOT_OnTick = true; WLOGIN_Mundo('Char30'); for i = 1, 70 do layWorld_frmMapEx_lbUserPos_OnUpdate() end")
        pediu = W.eval("WBOT_ENTRA_PEDIDO") == "Char30"
        r.checa(pediu == esperado, "mundo %s: Start %s (%s)" % (mundo, "sim" if esperado else "nao", W.eval("MSG")))
    return r


def login_relogin_jogo():
    """v2.185 (pedido do usuario): botao oficial "Re-Login" do menu System e reconectar quando a conexao cai dentro
    do jogo (antes o OK da caixa "Connection interrupted" fechava o client)."""
    import wbot_login as WL
    r = Relatorio("Login: Re-Login e queda dentro do jogo")
    wbc = _wbc()
    p = wbc.OFICIAL_6403
    DIAG, CAVE, XML = 0x20001000, 0x31000000, 0x31000400
    a = wbc.Asm(0x20000000)
    wbc.montar_tab(a, p, DIAG, 0x20002000)
    wbc.montar_chat(a, p, 0x20002000, 0x20003000, 0x20004000)
    r.checa(bytes.fromhex("80f947") in a.bytes(), "uiSendTestEvent tem o WBOTG (Re-Login)")
    e = Emu()
    a = wbc.Asm(CAVE)
    ganchos, ok_novo, relogin = wbc.montar_jogo(a, p, DIAG, XML)
    e.escrever(CAVE, a.bytes())
    r.checa(sorted(g[0] for g in ganchos) == sorted([p["jogo_caixa"], p["jogo_ent"]]), "ganchos na caixa e na entrada")
    ch = {"troca": [], "lost": 0, "fecha": 0}

    def troca(em, ret):
        ch["troca"].append((em.r["ecx"], em.cstr(em.arg(0))))
        return 0, 4

    def lost(em, ret):
        ch["lost"] += 1
        return 0, 0

    def fecha(em, ret):
        ch["fecha"] += 1
        return 0, 8
    e.stubs[p["troca_tela"]] = troca
    e.stubs[p["jogo_lost"]] = lost
    e.stubs[p["jogo_ok"]] = fecha
    e.escrever(p["gs_start"], b"gs_start\0")
    APP, GER, TELA = 0x52000000, 0x52001000, 0x52002000
    e.p32(p["app"], APP); e.p32(APP + 4, GER); e.p32(GER + 0x60, TELA); e.p32(TELA, p["jogo_vt"])

    def ok_caixa():
        e.r["esp"] = 0x7FFF0000
        e.push(0); e.push(0)
        e.rodar(ok_novo)
        return e.r["esp"] == 0x7FFF0000
    r.checa(ok_caixa() and ch["fecha"] == 1 and not ch["troca"], "opcao desligada: o OK fecha o client (original)")
    e.p32(DIAG + 0x1E0, 1)
    r.checa(ok_caixa() and ch["troca"] == [(GER, b"gs_start")] and ch["fecha"] == 1 and e.u32(DIAG + 0x1E8) == 1,
            "opcao ligada: o OK vai a tela de login (gs_start no gerente das telas) %s" % ch["troca"])
    # Re-Login: so na tela do jogo
    e.p32(DIAG + 0x1E0, 0)
    txt = 0x60000000
    e.escrever(txt, b"WBOTG\0")

    def wbotg():
        e.r["esp"] = 0x7FFF0000
        e.push(txt)
        e.rodar(relogin)
        return e.r["esp"] == 0x7FFF0000 - 4
    r.checa(wbotg() and ch["lost"] == 1 and e.u32(DIAG + 0x1E0) == 1 and e.u32(DIAG + 0x1DC) == 1,
            "WBOTG: chama a rotina de conexao perdida do jogo e o OK passa a ir ao login")
    e.p32(TELA, 0x12345678)
    r.checa(wbotg() and ch["lost"] == 1, "WBOTG fora da tela do jogo: nao faz nada")
    # bytes esperados
    mem = {p["jogo_lost"]: p["jogo_lost_orig"], p["troca_tela"]: p["troca_tela_orig"], p["gs_start"]: b"gs_start\0",
           p["jogo_ok"]: bytes.fromhex("6a0090e838b7c875c20800"), p["ui_filho"]: p["ui_filho_orig"],
           p["jogo_ok_set"]: bytes.fromhex("bbb0b77a00"), p["jogo_caixa"]: p["jogo_caixa_orig"],
           p["jogo_ent"]: p["jogo_ent_orig"]}
    ler0 = wbc.ler
    wbc.ler = lambda h, ad, n: mem.get(ad, bytes(n))[:n]
    try:
        r.checa("jogo_lost" in wbc.com_jogo(1, p), "client com os bytes esperados: recurso ligado")
        mem[p["jogo_caixa"]] = b"\xE9" + bytes(4) + b"\x90\x90"
        r.checa("jogo_lost" in wbc.com_jogo(1, p), "gancho ja posto por nos: aceita")
        mem[p["jogo_lost"]] = bytes(6)
        r.checa("jogo_lost" not in wbc.com_jogo(1, p), "client diferente: sem o recurso")
    finally:
        wbc.ler = ler0
    # WBOT.bat: queda no jogo com a opcao ligada -> OK da caixa, login, mesmo mundo e personagem
    cli = _pasta_client()
    ui = os.path.join(cli, "ui")
    os.makedirs(os.path.join(cli, "misc", "account", "beta", "Ruby Lotus (NEW)", "Char30"))
    open(os.path.join(cli, "misc", "account", "beta", "Ruby Lotus (NEW)", "Char30", "client_user.ini"), "w").close()
    with open(os.path.join(ui, "wbot_senhas.txt"), "w") as f:
        f.write("beta\tB3ta\n")
    amb = AmbFalso(cli)
    G = WL.Gerente(amb)
    D = 0x20005000
    t = [100.0]
    vivos = {7: (1, D)}
    G.passo(t[0], vivos)

    def aviso(txt):
        n = amb.e.ler(D + 12, 1)[0]
        amb.e.escrever(D + 0x10, b"M" + txt.encode() + b"\0")
        amb.e.escrever(D + 12, bytes([(n + 1) & 0xFF]))
        G.passo(t[0], vivos)

    def passa(s, txt=None):
        fim = t[0] + s
        while t[0] < fim:
            t[0] += 0.5
            if txt:
                aviso(txt)
            else:
                G.passo(t[0], vivos)
    c = G.cli[7]
    c.conta, c.tela = "beta", "jogo"
    c.ult_mundo["beta"] = "Ruby Lotus (NEW)"
    passa(1)
    r.checa(amb.e.u32(D + 0x1E0) == 0, "v2.232: o OK da caixa fecha o client (e o WBOT.bat reabre)")
    with open(os.path.join(ui, "wbot_reconectar.txt"), "w") as f:
        f.write("0\n")
    passa(1)
    r.checa(amb.e.u32(D + 0x1E0) == 0, "opcao desligada no WBOT: o OK fecha o client")
    amb.e.p32(D + 0x1D8, 1)
    passa(3)
    passa(6)
    r.checa(not getattr(amb, "fechados", []) and c.tent is None, "queda com a opcao desligada: nao fecha nem reloga")
    os.remove(os.path.join(ui, "wbot_reconectar.txt"))
    amb.e.p32(D + 0x1D8, 2)
    passa(3)
    r.checa(not getattr(amb, "fechados", []), "queda com a opcao ligada: espera a saida por querer se identificar")
    r.checa(c.tent and c.tent["fase"] == "voltar" and c.tent["mundo"] == "Ruby Lotus (NEW)" and not c.tent["so_sel"],
            "tentativa: voltar, mesmo mundo, entra no personagem (%s)" % c.tent)
    passa(1, "L\tF5\tbeta")
    resp = _respostas(ui, "F5")
    r.checa(resp and resp[-1][:2] == ["entrar", "beta"], "na tela de login: entra com a senha salva (%s)" % resp[-1:])
    passa(1, "S\tF5\tL\tRuby Lotus (NEW)")
    r.checa(["mundo", "Ruby Lotus (NEW)"] in _respostas(ui, "F5"), "escolhe o mesmo mundo")
    passa(WL.JOGAR_ESPERA + 1, "S\tF5\t-\t")
    r.checa(_respostas(ui, "F5")[-1][:2] == ["jogar", "Char30"], "entra no jogo com o mesmo personagem")
    t[0] += WL.CONTA_LOGADA + 1
    G.passo(t[0], vivos)
    # Re-Login: para na selecao de personagem
    n0 = len(amb.enters)
    amb.e.p32(D + 0x1DC, 1)
    amb.e.p32(D + 0x1D8, 3)
    passa(3)
    r.checa(len(amb.enters) > n0 and c.tent and c.tent["so_sel"], "Re-Login: aperta o OK e reloga (so ate a selecao)")
    passa(1, "L\tF6\tbeta")
    passa(1, "S\tF6\tL\tRuby Lotus (NEW)")
    passa(WL.JOGAR_ESPERA + 3, "S\tF6\t-\t")
    r.checa(c.tent is None and not any(x[0] == "jogar" for x in _respostas(ui, "F6")),
            "Re-Login para na selecao de personagem (nao aperta Enter Game)")
    # queda sem conta conhecida (WBOT.bat aberto com o jogo ja aberto): vale a conta do campo Account
    c.conta = None
    c.tela = "jogo"
    amb.e.p32(D + 0x1D8, 4)
    c.campo = None
    n0 = len(getattr(amb, "fechados", []))
    passa(8)
    r.checa(len(getattr(amb, "fechados", [])) == n0, "conta desconhecida: nao fecha o client")
    # Lua do menu System: o botao aparece e o clique (global ou a mensagem do XML) pede o WBOTG
    L = _lua()
    L.execute("""
    ENV = {}; MSGS = {}
    BOTAO = {vis = false}; function BOTAO:getVisible() return self.vis end; function BOTAO:Show() self.vis = true end
    MENU = {vis = true}; function MENU:Hide() self.vis = false end
    function uiGetglobal(n) if n == "layWorld.frmSystemMenuEx.btReturnSelectCharacter" then return BOTAO end
      if n == "layWorld.frmSystemMenuEx" then return MENU end end
    function uiSendTestEvent(e) table.insert(ENV, e) end
    function uiClientMsg(m) table.insert(MSGS, m) end
    layWorld_frmSystemMenuEx_btReturnSelectCharacter_OnLClick = function() uiClientMsg("request new version") end
    """)
    L.execute(open(os.path.join(AQUI, "..", "fila", "frm_wbot_sys.lua"), encoding="latin-1").read())
    L.execute("WSYS_Tick(nil, 600)")
    r.checa(L.eval("BOTAO.vis") is True, "botao Re-Login visivel")
    L.execute("layWorld_frmSystemMenuEx_btReturnSelectCharacter_OnLClick(BOTAO)")
    r.checa([x for x in L.globals().ENV.values() if x not in ("WBOTS", "WBOTP")] == ["WBOTG"] and L.eval("MENU.vis") is False, "clique: fecha o menu e WBOTG")
    L.execute("uiClientMsg('request new version'); uiClientMsg('oi')")
    r.checa([x for x in L.globals().ENV.values() if x not in ("WBOTS", "WBOTP")] == ["WBOTG", "WBOTG"] and list(L.globals().MSGS.values()) == ["oi"],
            "mensagem antiga do botao vira Re-Login; outras mensagens seguem")
    L.execute(open(os.path.join(AQUI, "..", "fila", "frm_wbot_sys.lua"), encoding="latin-1").read())
    L.execute("WSYS.prox = 0; WSYS_Tick(nil, 600); uiClientMsg('oi2')")
    r.checa(list(L.globals().MSGS.values()) == ["oi", "oi2"], "carregar de novo nao embrulha duas vezes")
    return r


def login_queda_reativa():
    """v2.191 (pedido do usuario): queda dentro do jogo = entra de novo sem parar (Retry desligado, fila, Enter Game
    repetido) e o bot volta como estava; o lider que caiu recebe a lideranca de volta (WBOTZ)."""
    import wbot_login as WL
    r = Relatorio("Login: queda no jogo religa o bot e devolve o lider")
    wbc = _wbc()
    p = wbc.OFICIAL_6403
    # 1) WBOTZ<id>: c2s_team_elevate_captain {'I', &id} pelo canal do time (o mesmo parse do WBOTY e o mesmo envio do
    #    aceite do convite; o emulador de teste nao tem registradores de 8 bits)
    a = wbc.Asm(0x20000000)
    wbc.montar_tab(a, p, 0x20001000, 0x20002000)
    wbc.montar_chat(a, p, 0x20002000, 0x20003000, 0x20004000)
    cod = a.bytes()
    ev = p["capitao_evt"].to_bytes(4, "little")
    k = cod.find(bytes.fromhex("80f95a"))
    r.checa(k >= 0 and cod.find(b"\x68" + ev, k) > k and cod.find(bytes.fromhex("6a49"), k) > k,
            "uiSendTestEvent tem o WBOTZ (c2s_team_elevate_captain {'I'})")
    r.checa(wbc.PATCH_VER >= b"WBOTP2191", "marca do patch nova")
    # 2) WBOT.bat: queda no jogo com Retry desligado = tenta sem parar; Enter Game repetido sem limite, com "R"
    cli = _pasta_client()
    ui = os.path.join(cli, "ui")
    os.makedirs(os.path.join(cli, "misc", "account", "beta", "Ruby Lotus (NEW)", "Char30"))
    open(os.path.join(cli, "misc", "account", "beta", "Ruby Lotus (NEW)", "Char30", "client_user.ini"), "w").close()
    with open(os.path.join(ui, "wbot_senhas.txt"), "w") as f:
        f.write("beta\tB3ta\n")
    with open(os.path.join(ui, "wbot_contas_cfg.txt"), "w") as f:
        f.write("retry=0\n")
    amb = AmbFalso(cli)
    G = WL.Gerente(amb)
    D = 0x20005000
    t = [100.0]
    vivos = {7: (1, D)}
    G.passo(t[0], vivos)

    def aviso(txt):
        n = amb.e.ler(D + 12, 1)[0]
        amb.e.escrever(D + 0x10, b"M" + txt.encode() + b"\0")
        amb.e.escrever(D + 12, bytes([(n + 1) & 0xFF]))
        G.passo(t[0], vivos)

    def passa(s, txt=None):
        fim = t[0] + s
        while t[0] < fim:
            t[0] += 0.5
            if txt:
                aviso(txt)
            else:
                G.passo(t[0], vivos)
    c = G.cli[7]
    c.conta, c.tela = "beta", "jogo"
    c.ult_mundo["beta"] = "Ruby Lotus (NEW)"
    passa(1)
    amb.e.p32(D + 0x1D8, 1)
    passa(3)
    r.checa(c.tent and c.tent.get("reativar"), "queda no jogo: tentativa marcada para religar o bot")
    passa(1, "L\tF5\tbeta")
    n1 = sum(1 for x in _respostas(ui, "F5") if x[0] == "entrar")
    passa(WL.RE_ESPERA * 3 + 2, "L\tF5\tbeta")      # servidor ocupado: continua no login
    n2 = sum(1 for x in _respostas(ui, "F5") if x[0] == "entrar")
    r.checa(c.tent and n2 >= n1 + 2, "Retry desligado: a volta da queda tenta de novo (%d -> %d)" % (n1, n2))
    passa(1, "S\tF5\tL\tRuby Lotus (NEW)")
    passa(WL.JOGAR_ESPERA + WL.JOGAR_REPETE * (WL.JOGAR_VEZES + 2), "S\tF5\t-\t")   # fila / sem resposta
    jog = [x for x in _respostas(ui, "F5") if x[0] == "jogar"]
    r.checa(len(jog) > WL.JOGAR_VEZES and jog[-1] == ["jogar", "Char30", "R"] and c.tent,
            "Enter Game repetido sem limite, com R (%d vezes)" % len(jog))
    # tentativa normal (sem queda) continua parando
    c.tent = {"conta": "beta", "t": t[0], "n": 1, "motivo": "x", "fase": "jogar", "mundo": "Ruby Lotus (NEW)",
              "prox": 0.0, "jogar_n": WL.JOGAR_VEZES}
    passa(1, "S\tF5\t-\t")
    r.checa(c.tent is None, "login comum sem queda ainda para depois de %d Enter Game" % WL.JOGAR_VEZES)
    # 3) Lua da tela de personagens: religa como estava
    L = _lua()
    L.execute("""
    ENV = {}; MSGS = {}
    function uiSendTestEvent(e) table.insert(ENV, e) end
    function uiClientMsg(m) table.insert(MSGS, m) end
    """)
    L.execute(open(os.path.join(AQUI, "..", "fila", "frm_wbot_fila.lua"), encoding="latin-1").read())
    L.execute("WLOGIN_MUNDO_ATUAL = 'Ruby Lotus (NEW)'; WLOGIN_REATIVAR = 'Char30'")
    agora = int(time.time())
    r.checa(L.eval("WLOGIN_Reativar('Char30', {WBotVivo = '%d;Ruby Lotus (NEW);qr'})" % (agora - 5)) is True and
            L.eval("WLOGIN_RELIGAR.quest and WLOGIN_RELIGAR.rota and WLOGIN_RELIGAR.recon") is True and
            list(L.globals().ENV.values()) == ["WBOTR"], "estava no modo Quest pela rota: carrega o WBOT e religa igual")
    r.checa(L.eval("WLOGIN_RELIGAR.semCave") is False, "estado sem x: a cave marcada pode voltar")
    L.execute("WLOGIN_REATIVAR = 'Char30'; WLOGIN_RELIGAR = nil")
    r.checa(L.eval("WLOGIN_Reativar('Char30', {WBotVivo = '%d;Ruby Lotus (NEW);nx'})" % (agora - 5)) is True and
            L.eval("WLOGIN_RELIGAR.semCave") is True, "v3.11: caiu seguindo = volta sem comecar a cave marcada")
    L.execute("WLOGIN_REATIVAR = 'Char30'; WLOGIN_RELIGAR = nil")
    r.checa(L.eval("WLOGIN_Reativar('Char30', {WBotVivo = ''})") is False and L.eval("WLOGIN_RELIGAR") is None,
            "bot estava parado (Stop apagou): nao liga")
    L.execute("WLOGIN_REATIVAR = 'Char30'")
    r.checa(L.eval("WLOGIN_Reativar('Char30', {WBotVivo = '%d;White Horse;n'})" % agora) is True,
            "mundo gravado diferente (ultimo destacado na lista): liga mesmo assim")
    L.execute("WLOGIN_REATIVAR = nil")
    r.checa(L.eval("WLOGIN_Reativar('Char30', {WBotVivo = '%d;Ruby Lotus (NEW);n'})" % agora) is False,
            "sem queda (WLOGIN_REATIVAR vazio): o login comum nao liga")
    # v2.233 (Char21/Char23, 23/12: reabertos e o bot veio desligado): no jogo a funcao do minimapa nao chama o embrulho;
    # quem religa e o frm_wbot_sys.lua, carregado ao entrar no mundo
    def mundo(vivo, reativar, extra="", nome="Char30", embrulho=False):
        M = _lua()
        d = tempfile.mkdtemp()
        with open(os.path.join(d, "wbot_Char30.cfg"), "w") as f:
            f.write("WBotVivo=%s\n%s" % (vivo, extra))
        M.execute("""
        ENV = {}; TELA = {vis = true}; function TELA:getVisible() return self.vis end; NOME = ''
        function uiGetglobal(n) if n == "laySelectChar" then return TELA end end
        function uiSendTestEvent(e) table.insert(ENV, e) end
        function uiClientMsg(m) end
        function uiGetMyInfo(k) return NOME end
        """)
        M.execute("WLOGIN_DIR = [[%s/]]" % d.replace(os.sep, "/"))
        if embrulho:
            M.execute("function layWorld_frmMapEx_lbUserPos_OnUpdate() end")
        for n in ("frm_wbot_fila.lua", "frm_wbot_sys.lua"):
            M.execute(open(os.path.join(AQUI, "..", "fila", n), encoding="latin-1").read())
        M.execute("WLOGIN_MUNDO_ATUAL = 'Ruby Lotus (NEW)'")
        if reativar:
            M.execute("WLOGIN_REATIVAR = 'Char30'")
        M.execute("WLOGIN_Mundo('Char30')")
        M.execute("for i = 1, 20 do WSYS_Tick(nil, 600) end")
        antes = len(M.globals().ENV)
        M.execute("TELA.vis = false; NOME = '%s'; for i = 1, 20 do WSYS_Tick(nil, 600) end" % nome)
        if embrulho:
            M.execute("for i = 1, 100 do layWorld_frmMapEx_lbUserPos_OnUpdate() end")
        return M, antes, sum(1 for x in M.globals().ENV.values() if x == "WBOTR")
    vivo = "%d;Ruby Lotus (NEW);qr" % (agora - 300)
    M, antes, n = mundo(vivo, True)
    r.checa(antes == 0 and n == 1 and M.eval("WLOGIN_RELIGAR.quest and WLOGIN_RELIGAR.rota and WLOGIN_RELIGAR.recon") is True,
            "v2.233: no mundo, carrega o WBOT e religa como estava, uma vez (%d, %d)" % (antes, n))
    M, _, n = mundo(vivo, True, embrulho=True)
    r.checa(n == 1, "o embrulho de reserva nao religa de novo (%d)" % n)
    M, _, n = mundo("", True, "WBotEntraStart=1\nWBotEntraMundo=Ruby Lotus (NEW)\n")
    r.checa(n == 0, "parado com Stop antes da queda: continua parado (%d)" % n)
    M, _, n = mundo(vivo, False)
    r.checa(n == 0 and M.eval("WBOT_ENTRA_PEDIDO") is None, "entrada comum sem '+ Start': nao liga")
    M, _, n = mundo(vivo, False, "WBotEntraStart=1\nWBotEntraMundo=Ruby Lotus (NEW)\n")
    r.checa(n == 1 and M.eval("WBOT_ENTRA_PEDIDO") == "Char30", "entrada com '+ Start' marcado: da o Start")
    M, _, n = mundo(vivo, True, nome="Outro")
    r.checa(n == 0, "entrou outro personagem: nao liga")
    # 4) lider que caiu: quem ficou capitao devolve a lideranca quando ele volta
    L2 = _lua()
    L2.execute("""
    WBOT = {ligado = false}; CFG = {}; LOGS = {}; ENV = {}
    function WBOT_GetCfg(k) return CFG[k] end
    function WBOT_SetCfg(k, v) CFG[k] = v end
    function WBOT_CfgNome() return "Char31" end
    function WBOT_Log(s) table.insert(LOGS, s) end
    function uiSendTestEvent(e) table.insert(ENV, e) end
    MEMB = {}
    function uiTeamGetMemberInfo(n) local m = MEMB[n]; if m == nil then return nil end
      return m[1], 0, m[3], {}, m[4], "", m[2] end
    math.mod = math.mod or math.fmod
    """)
    L2.execute(open(os.path.join(AQUI, "..", "src", "36_reconexao.lua"), encoding="latin-1").read())
    L2.execute("MEMB = {{'111', 'Char15', true, true}, {'333', 'Char32', false, true}}; WBOT_ReconTick(1)")
    L2.execute("MEMB = {{'111', 'Char15', false, false}, {'333', 'Char32', false, true}}; WBOT_ReconTick(3)")
    r.checa(str(L2.eval("CFG.WBotLiderVolta") or "").startswith("Char15;"), "lider Char15 offline e eu capitao: guardado")
    L2.execute("WBOT_ReconTick(10)")
    r.checa(not any(str(x).startswith("WBOTZ") for x in L2.globals().ENV.values()), "offline: ainda nao passa")
    L2.execute("MEMB = {{'111', 'Char15', false, true}, {'333', 'Char32', false, true}}; WBOT_ReconTick(20); WBOT_ReconTick(23)")
    r.checa("WBOTZ111" in list(L2.globals().ENV.values()), "Char15 voltou: WBOTZ111 (%s)" % list(L2.globals().ENV.values()))
    L2.execute("MEMB = {{'111', 'Char15', true, true}, {'333', 'Char32', false, true}}; WBOT_ReconTick(40)")
    r.checa((L2.eval("CFG.WBotLiderVolta") or "") == "", "Char15 capitao de novo: pronto")
    L2.execute("ENV = {}; MEMB = {{'333', 'Char32', true, true}, {'111', 'Char15', false, true}}; WBOT_ReconTick(50); WBOT_ReconTick(60)")
    r.checa(not any(str(x).startswith("WBOTZ") for x in L2.globals().ENV.values()), "lider passou a lideranca online: nada")
    return r



def convite_qualquer():
    """v2.205 (aba Hell Print): o convite de time do patch. WBOTY<id> = so o convite desse id (como antes); WBOTYA (diag
    +0xE8 = 1) = o proximo convite de qualquer um, uma vez; sem nada armado = a caixa normal do jogo."""
    r = Relatorio("Patch: convite de time (WBOTY<id> e WBOTYA)")
    wbc = _wbc()
    for nome in ("OFICIAL_6403", "NIMBUS"):
        p = getattr(wbc, nome)
        DIAG, BASE = 0x20001000, 0x20000000
        a = wbc.Asm(BASE)
        ini = wbc.montar_convite(a, p, DIAG)
        cod = a.bytes()
        # v2.289: client que nunca esteve num time ([time_rede] = 0), com o tratador real do s2c_update_team
        real = {"OFICIAL_6403": "a150c3130185c07516685878e900e81d1affff8bc8e8967fd1ffa350c31301"}.get(nome)
        if real:
            r.checa(wbc.time_cria_de(bytes.fromhex(real), p) == (0xE97858, 0x755150, 0x47B6D0), "%s: funcoes do canal do time" % nome)
        r.checa(wbc.time_cria_de(bytes(36), p) is None, "%s: codigo diferente = sem criar" % nome)
        pn = dict(p, time_cria=(0xE97858, 0x755150, 0x47B6D0))
        a2 = wbc.Asm(BASE)
        ini2 = wbc.montar_convite(a2, pn, DIAG)
        for cria, armado in ((0x30000000, True), (0, True), (0x30000000, False)):
            e = Emu()
            e.escrever(BASE, a2.bytes())
            e.p32(DIAG + 0xE0, 77 if armado else 0)
            e.p32(0x7000, 77)
            env, pilha = [], []
            e.stubs[0x755150] = lambda em, ret: (0x31000000, 0)
            e.stubs[0x47B6D0] = lambda em, ret, c=cria: (c if (em.r["ecx"], em.arg(0)) == (0x31000000, 0xE97858) else 0, 4)
            e.stubs[p["envia"]] = lambda em, ret: (env.append((em.r["ecx"], em.arg(1), em.arg(3))), (0, 0x10))[1]

            class Caixa(Exception):
                pass

            def caixa(em, ret):
                pilha.append(em.r["ecx"])
                raise Caixa()
            e.stubs[p["convite"] + len(p["convite_orig"])] = caixa
            e.r["esp"], e.r["ecx"] = 0x7FFF0000, 0x5555
            e.push(0x7100)
            e.push(0x7000)
            try:
                e.rodar(ini2)
                foi = "aceitou"
            except Caixa:
                foi = "caixa"
            certo = foi == "aceitou" and env and env[0][0] == 0x30000000 and env[0][1] == p["aceita_evt"] and e.u32(p["time_rede"]) == cria if cria and armado \
                else foi == "caixa" and pilha == [0x5555] and not env
            r.checa(certo, "%s: canal vazio, criado=%#x armado=%s = %s %s" % (nome, cria, armado, foi, env))

        class Orig(Exception):
            pass

        def rodada(e1, e4, e8, quem):
            e = Emu()
            e.escrever(BASE, cod)
            e.p32(DIAG + 0xE0, e1)
            e.p32(DIAG + 0xE4, e4)
            e.p32(DIAG + 0xE8, e8)
            if p.get("time_rede"):
                e.p32(p["time_rede"], 0x30000000)
            ids = 0x7000
            e.p32(ids, quem & 0xFFFFFFFF)
            e.p32(ids + 4, quem >> 32)
            enviado = []

            def envia(em, ret):
                enviado.append(em.arg(1))
                return 0, 0x10

            def orig(em, ret):
                raise Orig()
            e.stubs[p["envia"]] = envia
            e.stubs[p["convite"] + len(p["convite_orig"])] = orig
            if not p.get("time_rede"):
                e.stubs[p["rede"]] = lambda em, ret: (0x30000000, 0)
            e.r["esp"] = 0x7FFF0000
            e.push(0x7100)            # nome
            e.push(ids)               # ponteiro do id
            try:
                e.rodar(ini)
                foi = "aceitou" if enviado else "nada"
            except Orig:
                foi = "caixa"
            return foi, enviado, (e.u32(DIAG + 0xE0), e.u32(DIAG + 0xE4), e.u32(DIAG + 0xE8))
        LID = (1 << 40) + 77
        f, env, d = rodada(0, 0, 0, LID)
        r.checa(f == "caixa", "%s: sem nada armado = caixa do jogo (%s)" % (nome, f))
        f, env, d = rodada(LID & 0xFFFFFFFF, LID >> 32, 0, LID)
        r.checa(f == "aceitou" and env == [p["aceita_evt"]] and d == (0, 0, 0), "%s: WBOTY<id> do mesmo id = aceita e desarma" % nome)
        f, env, d = rodada(LID & 0xFFFFFFFF, LID >> 32, 0, LID + 1)
        r.checa(f == "caixa", "%s: WBOTY<id> de outro id = caixa" % nome)
        f, env, d = rodada(0, 0, 1, LID + 5)
        r.checa(f == "aceitou" and d == (0, 0, 0), "%s: WBOTYA = aceita o de qualquer um, uma vez (%s)" % (nome, d))
    wbc6 = wbc.OFICIAL_6403
    a = wbc.Asm(0x20000000)
    wbc.montar_tab(a, wbc6, 0x20001000, 0x20002000)
    wbc.montar_chat(a, wbc6, 0x20002000, 0x20003000, 0x20004000)
    r.checa(bytes.fromhex("80780541") in a.bytes(), "uiSendTestEvent tem o WBOTYA")
    r.checa(wbc.PATCH_VER >= b"WBOTP2205", "marca do patch nova (os clients sao refeitos)")
    return r


def login_papel_hell():
    """v2.205 (aba Hell Print): wbot_abrir.txt com #hell abre a conta com esse papel; no jogo o WBOT.bat grava
    wbot_papel_<ficha>.txt; o pedido "fechar" fecha o client e ele nao e reaberto."""
    import wbot_login as WL
    r = Relatorio("WBOT.bat: papel do + Open (Hell Print) e fechar a pedido")
    cli = _pasta_client()
    ui = os.path.join(cli, "ui")
    with open(os.path.join(ui, "wbot_senhas.txt"), "w") as f:
        f.write("app1\tx\napp2\ty\n")
    ct = WL.Contas(cli, ui)
    with open(os.path.join(ui, "wbot_abrir.txt"), "w") as f:
        f.write("7\t@Ruby Lotus (NEW)\t#hell\tapp1\tapp2\n")
    visto = {}
    ped = ct.pedido_abrir(visto)
    r.checa(ped == (["app1", "app2"], "Ruby Lotus (NEW)", "hell"), "pedido lido com o papel (%s)" % (ped,))
    r.checa(ct.pedido_abrir(visto) is None, "o mesmo pedido nao volta")
    amb = AmbFalso(cli)
    G = WL.Gerente(amb)
    G.contas[ui] = ct
    G.abrir_vistos = {}
    with open(os.path.join(ui, "wbot_abrir.txt"), "w") as f:
        f.write("8\t#hell\tapp1\n")
    G.passo_abrir(100.0)
    r.checa(len(amb.abertos) == 1 and G.abertos and list(G.abertos.values())[0]["papel"] == "hell", "client aberto com o papel")
    pid = list(G.abertos)[0]
    c = G.cliente(pid, 1, 0x20005000)
    r.checa(c.papel == "hell", "o client recebeu o papel")
    c.ficha, c.conta, c.tela = "F9", "app1", "jogo"
    c.canal = WL.Canal(ui, "F9")
    c.canal.visto = 0
    c.passo(101.0)
    arq = os.path.join(ui, "wbot_papel_F9.txt")
    r.checa(os.path.exists(arq) and open(arq).read() == "hell\tapp1\n", "wbot_papel_F9.txt = hell / app1")
    with open(os.path.join(ui, "wbot_lq_F9.txt"), "w", encoding="utf-8") as f:
        f.write("1\tfechar\thell print fim\n")
    c.passo(102.0)
    r.checa(getattr(amb, "fechados", []) == [pid] and c.fechado and c.tent is None, "pedido fechar = fecha o client, sem relogin")
    return r

def npc_nativo_nimbus():
    """v2.214: as duas funcoes de NPC que o client Nimbus nao tem, registradas pelo WBOTT."""
    r = Relatorio("Patch Nimbus: achar NPC pelo tipo e falar com ele (WBOTT)")
    wbc = _wbc()
    p = wbc.NIMBUS
    ofi = wbc.Asm(0x20000000)
    wbc.montar_tab(ofi, wbc.OFICIAL_6403, 0x20001000, 0x20002000)
    wbc.montar_chat(ofi, wbc.OFICIAL_6403, 0x20002000, 0x20003000, 0x20004000)
    r.checa(b"uiUserHelpInteractive" not in ofi.bytes(), "client oficial: nada registrado (ele ja tem as funcoes)")
    a = wbc.Asm(0x20000000)
    ini = wbc.montar_tab(a, dict(p, cam=0x1300000, revive=0x827F50), 0x20000E00)
    wbc.montar_convite(a, p, 0x20000E00)
    cod = a.bytes()
    r.checa(ini == 0x20000000 and len(cod) <= 0xE00, "o desvio comeca no inicio do cave e cabe (%#x bytes)" % len(cod))
    import emu_x86; e = emu_x86.Emu()
    e.escrever(0x20000000, cod)
    e.r["esp"] = 0x30010000
    import struct as st
    L, BASE = 0x40000000, 0x40001000
    CENA, FIM_L, EU = 0x41000000, 0x41001000, 0x42000000
    e.p32(p["cena_obj"], CENA)
    e.p32(p["eu_obj"], EU)
    e.p32(CENA + 0x160, FIM_L)
    e.escrever(EU + 0x790, st.pack("<ff", 2370, -2910))
    # (id, tipo, x, y, flags, criatura)
    objs = [(51461634, 158, 2340, -2820, 0, 1), (51464652, 180, 2360, -2980, 0, 1), (900, 158, 2350, -2900, 2, 1),
            (0x40100002, 158, 2370, -2910, 0, 1), (901, 158, 2371, -2911, 0, 0), (777, 180, 2900, -2980, 0, 1)]
    ant = FIM_L
    cri = {}
    for i, (oid, tipo, x, y, fl, c) in enumerate(objs):
        no, ob = 0x43000000 + i * 0x100, 0x44000000 + i * 0x1000
        e.p32(ant, no)
        e.p32(no + 0xC, ob)
        e.p32(ob + 8, oid)
        e.p32(ob + 0xC, fl)
        e.p32(ob + 0x10, tipo)
        e.escrever(ob + 0x790, st.pack("<ff", x, y))
        cri[ob] = c
        ant = no
    e.p32(ant, FIM_L)
    regs, pilha, numeros, pacotes = {}, [], [], []
    S = e.stubs
    S[p["eh_do_tipo"]] = lambda e, r_: (cri[e.r["ecx"]], 4)

    def texto(e, r_):
        pilha.append(e.cstr(e.arg(1)))
        return 0, 0

    def fecho(e, r_):
        pilha.append((e.arg(1), e.arg(2)))
        return 0, 0

    def poe(e, r_):
        assert e.arg(1) == 0xFFFFD8EF
        fn, nome = pilha.pop(), pilha.pop()
        regs[nome if isinstance(nome, str) else nome.decode()] = fn
        return 0, 0

    def inteiro(e, r_):
        numeros.append((e.arg(0), e.arg(1)))
        return 0, 0

    def envia(e, r_):
        pacotes.append((e.arg(0), e.arg(1), e.arg(2) & 0xFF, e.arg(3)))
        return 0, 0x10
    S.update({p["lua_texto"]: texto, p["lua_fecho"]: fecho, p["lua_poe"]: poe, p["lua_inteiro"]: inteiro,
              p["rede"]: lambda e, r_: (0x55, 0), p["envia"]: envia})
    e.escrever(0x45000000, b"WBOTT\0")
    e.escrever(L + 4, b"\x08")
    e.p32(L + 0xC, BASE)

    def chama(ini_, arg):
        esp = e.r["esp"]
        e.push(arg)
        guarda = {k: e.r[k] for k in ("ebx", "esi", "edi", "ebp")}
        ret = e.rodar(ini_)
        ok = {k: e.r[k] for k in guarda} == guarda and e.r["esp"] == esp - 4
        e.r["esp"] = esp
        return ret, ok
    e.r["esi"], e.r["edi"] = L, 0x1234
    chama(0x20000000, 0x45000000)
    r.checa(not regs, "chamador diferente do esperado: nao registra nada")
    e.r["edi"] = p["teste"]
    _, ok = chama(0x20000000, 0x45000000)
    nl, nf = "uiUserHelpFindNpcObjectIdListByTableId", "uiUserHelpInteractiveByClassId"
    r.checa(ok and sorted(regs) == sorted([nl, nf]) and not pilha and all(v[1] == 0 for v in regs.values()),
            "WBOTT registra as duas, pilha e registradores intactos (%s)" % sorted(regs))

    def f(nome, tipo):
        if tipo is None:
            e.p32(L + 8, BASE)
        else:
            e.p32(L + 8, BASE + 16)
            e.p32(BASE, 3)
            e.escrever(BASE + 8, st.pack("<d", tipo))
        return chama(regs[nome][0], L)
    ret, ok = f(nl, 158)
    r.checa(ret == 1 and ok and numeros[-1] == (L, 51461634), "Avatar 158 = %s (ignora o que sai da cena, jogador e nao-criatura)" % (numeros[-1:],))
    ret, ok = f(nl, 180)
    r.checa(ret == 1 and ok and numeros[-1][1] == 51464652, "Witch 180: a mais perto das duas")
    n = len(numeros)
    r.checa(f(nl, 999) == (0, True) and f(nl, None) == (0, True) and len(numeros) == n, "tipo que nao esta a vista / sem argumento = nada")
    ret, ok = f(nf, 180)
    r.checa(ok and pacotes == [(0, p["inter_evt"], ord("d"), 51464652)], "falar = o pacote do clique no NPC (%s)" % pacotes)
    r.checa(f(nf, 999) == (0, True) and len(pacotes) == 1, "falar com quem nao esta a vista: nao manda nada")
    e.p32(p["cena_obj"], 0)
    r.checa(f(nl, 158) == (0, True), "sem cena (carregando): nada")
    return r


def patch_pilha():
    """v2.225 (Char30, 22/12 17:16:06: o client fechou no "pick mode Free"): cada comando WBOTx que chama uma funcao do jogo
    roda com a limpeza de pilha REAL dela (ret n lido do client) e tem de devolver a pilha e os registradores."""
    r = Relatorio("Patch: pilha e registradores intactos em cada comando")
    wbc = _wbc()
    for nome in ("OFICIAL_6403", "NIMBUS"):
        p = dict(getattr(wbc, nome))
        BASE, DIAG, TXT, CANAL = 0x20000000, 0x20005000, 0x60000000, 0x30000000
        a = wbc.Asm(BASE)
        wbc.montar_tab(a, p, DIAG, 0x20006000 if p.get("chat") else None)
        if p.get("chat"):
            wbc.montar_chat(a, p, 0x20006000, 0x20007000, 0x20008000)
        if p.get("convite"):
            wbc.montar_convite(a, p, DIAG)
        cod = a.bytes()
        r.checa(len(cod) <= 0xE00, "%s: codigo cabe (%d bytes)" % (nome, len(cod)))

        def roda(cmd):
            e = Emu()
            e.escrever(BASE, cod)
            e.escrever(TXT, cmd.encode() + b"\0")
            e.p32(p["time_rede"], CANAL)
            env = []

            def f(n_args, tira):
                def g(em, ret):
                    env.append((em.r["ecx"],) + tuple(em.arg(i) for i in range(n_args)))
                    return 0, tira
                return g
            e.stubs[p["envia0"]] = f(2, 8)
            e.stubs[p["envia"]] = f(4, 0x10)
            e.stubs[p["envia2"]] = f(6, 0x18)
            e.stubs[p["rede"]] = lambda em, ret: (CANAL, 0)
            e.r["esp"] = 0x7FFF0000
            for k, v in (("ebx", 0x11), ("esi", 0x22), ("edi", 0x33), ("ebp", 0x44)):
                e.r[k] = v
            e.push(TXT)
            try:
                e.rodar(BASE)
            except Exception as ex:      # voltou para um endereco errado = o client cai
                return False, env, "caiu: %s" % ex, e
            ok = e.r["esp"] == 0x7FFF0000 - 4 and [e.r[k] for k in ("ebx", "esi", "edi", "ebp")] == [0x11, 0x22, 0x33, 0x44]
            return ok, env, "esp %#x" % e.r["esp"], e
        ID = (1 << 40) + 123456789
        ok, env, t, e = roda("WBOTF1")
        r.checa(ok and env == [(CANAL, 0, p["attrib_evt"], ord("i"), 1, ord("i"), 1)], "%s: WBOTF1 (Pick Mode Free) %s %s" % (nome, t, env))
        ok, env, t, e = roda("WBOTL")
        r.checa(ok and env == [(CANAL, 0, p["sair_evt"])], "%s: WBOTL (sair do time) %s" % (nome, t))
        ok, env, t, e = roda("WBOTZ%d" % ID)
        r.checa(ok and len(env) == 1 and env[0][1:4] == (0, p["capitao_evt"], ord("I"))
                and e.u32(env[0][4]) + (e.u32(env[0][4] + 4) << 32) == ID, "%s: WBOTZ<id> (passar a lideranca) %s" % (nome, t))
        for cmd in ("WBOTI123456", "WBOTV123456", "WBOTY%d" % ID, "WBOTYA", "WBOTP", "WBOTM"):
            ok, env, t, e = roda(cmd)
            r.checa(ok, "%s: %s %s" % (nome, cmd, t))
    # v3.6: "Update panel" (WBOTH): cria a tela de novo dentro do mesmo layLogin
    p = dict(wbc.OFICIAL_6403)
    DIAG, CAVE, LAY, XML = 0x20005000, 0x31000000, 0x50001000, 0x31000400
    t = wbc.Asm(0x20000000); wbc.montar_tab(t, p, DIAG, 0x20006000); wbc.montar_chat(t, p, 0x20006000, 0x20007000, 0x20008000)
    a = wbc.Asm(CAVE); wbc.montar_login(a, p, DIAG, XML)
    for lay, liga in ((LAY, True), (0, True), (LAY, False)):
        e, fez = Emu(), []
        e.escrever(0x20000000, t.bytes()); e.escrever(CAVE, a.bytes()); e.escrever(0x60000000, b"WBOTH\0")
        e.p32(DIAG + 0x100, lay)
        e.p32(DIAG + 0x1CC, a.novo if liga else 0)
        e.p32(p["ui_mgr"], 0x51000000)

        def parse(em, ret):
            fez.append(("xml", em.arg(0)))
            em.p32(em.r["ecx"] + 0x40, 0x52000000)
            return 1, 0x10
        e.stubs[p["doc_ctor"]] = e.stubs[p["doc_dtor"]] = lambda em, ret: (0, 0)
        e.stubs[p["doc_parse"]] = parse
        e.stubs[p["ui_filho"]] = lambda em, ret: (fez.append(("pai", em.arg(1), em.arg(2))), (1, 0x10))[1]
        e.r["esp"] = 0x7FFF0000
        for k, v in (("ebx", 0x11), ("esi", 0x22), ("edi", 0x33), ("ebp", 0x44)):
            e.r[k] = v
        e.push(0x60000000)
        e.rodar(0x20000000)
        r.checa(e.r["esp"] == 0x7FFF0000 - 4 and [e.r[k] for k in ("ebx", "esi", "edi", "ebp")] == [0x11, 0x22, 0x33, 0x44]
                and fez == ([("xml", XML), ("pai", LAY, 0x52000000)] if lay and liga else []),
                "Update panel (WBOTH) com tela %#x, rotina %s: %s" % (lay, liga, fez))
    # saida por querer: marca, espera e sai com o codigo proprio
    p = wbc.OFICIAL_6403
    DIAG, CAVE, POST = 0x20005000, 0x31000000, 0x768CA310
    a = wbc.Asm(CAVE)
    g = wbc.montar_saida(a, p, DIAG, POST)
    mem = {}
    for (ad, ini, n) in g:
        e = Emu()
        e.escrever(CAVE, a.bytes())
        cods, voltou = [], []
        tick = [100]
        ler0 = e.u32

        def u32(x, ler0=ler0):
            if x == 0x7FFE0320:
                tick[0] += 1
                return tick[0]
            return ler0(x)
        e.u32 = u32

        def post(em, ret):
            cods.append(em.arg(0))
            return 0, 4

        class Volta(Exception):
            pass

        def depois(em, ret):
            voltou.append(em.r["esp"])
            raise Volta()
        e.stubs[POST], e.stubs[ad + 8] = post, depois
        e.r["esp"] = 0x7FFF0000
        try:
            e.rodar(ini)
        except Volta:
            pass
        r.checa(cods == [wbc.SAIDA_COD] and voltou == [0x7FFF0000] and e.ler(DIAG + 0x1F0, 4) == b"\1\0\0\0" and tick[0] >= 120,
                "Exit Game em %#x: marca, espera ~0,3 s e sai com o codigo %#x" % (ad, wbc.SAIDA_COD))
        mem[ad] = bytes.fromhex("6a0090e8") + ((POST - (ad + 8)) & 0xFFFFFFFF).to_bytes(4, "little")
    l0 = wbc.ler

    def ler(h, x, n):
        for b0, d in mem.items():
            if b0 <= x < b0 + len(d):
                return d[x - b0:x - b0 + n]
        return bytes(n)
    wbc.ler = ler
    try:
        r.checa(wbc.alvo_saida(1, p) == POST, "acha o PostQuitMessage no client")
        cod = a.bytes()
        mem[CAVE] = cod
        for ad, ini, n in g:
            mem[ad] = wbc.desvio(ad, ini, n)
        r.checa(wbc.alvo_saida(1, p) == POST, "client ja com o gancho (WBOT.bat aberto de novo): acha o mesmo")
        mem[g[0][0]] = bytes(8)
        r.checa(wbc.alvo_saida(1, p) is None, "client diferente: sem o recurso (nao reabre)")
    finally:
        wbc.ler = l0
    return r


def login_client_fechou_sozinho():
    """v2.225 (Char30: o client fechou sozinho e nao voltou): reabre a conta, mesmo mundo e personagem, e o bot volta como
    estava. Quem saiu por querer NUNCA e reaberto."""
    import wbot_login as WL
    r = Relatorio("Login: client que fecha sozinho volta; Exit Game nao")
    MUNDO = "Ruby Lotus (NEW)"

    def cena(preparo=None, saida_on=True, conhecida=False, reconectar=True, senha=True, fim=0):
        cli = _pasta_client()
        ui = os.path.join(cli, "ui")
        for m in (MUNDO, "White Horse"):         # o mesmo nome nos dois mundos (account5)
            os.makedirs(os.path.join(cli, "misc", "account", "beta", m, "Char30"))
            open(os.path.join(cli, "misc", "account", "beta", m, "Char30", "client_user.ini"), "w").close()
        with open(os.path.join(ui, "wbot_senhas.txt"), "w") as f:
            f.write("beta\tB3ta\n" if senha else "")
        if not reconectar:
            with open(os.path.join(ui, "wbot_reconectar.txt"), "w") as f:
                f.write("0\n")
        amb = AmbFalso(cli)
        amb.titulos = {7: MUNDO}
        G = WL.Gerente(amb)
        D = 0x20005000
        amb.e.p32(D + 0x1F4, 1 if saida_on else 0)
        t = [1000.0]
        vivos = {7: (1, D)}

        def passa(s):
            fim_ = t[0] + s
            while t[0] < fim_:
                t[0] += 0.5
                G.passo(t[0], vivos)
        passa(1)
        G.cli[7].pers = "Char30"                    # o Lua do WBOT manda o nome
        if conhecida:
            G.cli[7].conta, G.cli[7].tela = "beta", "jogo"
        passa(200)
        if preparo:
            preparo(G, amb, D, passa)
        if 7 in G.cli:
            G.cli[7].fim = fim
        vivos.pop(7)
        passa(10)
        return G, amb, ui, vivos, passa, t
    G, amb, ui, vivos, passa, t = cena()
    r.checa(len(amb.abertos) == 1 and any("closed by itself" in l for l in amb.logs),
            "WBOT.bat aberto com o Char30 ja no jogo: acha a conta pelo personagem e reabre (%s)" % amb.logs[-2:])
    # o client novo: login, mundo certo, mesmo personagem, religa o bot
    D2 = 0x20009000
    vivos[901] = (1, D2)
    passa(1)

    def aviso(txt, s=1):
        fim_ = t[0] + s
        while t[0] < fim_:
            t[0] += 0.5
            n = amb.e.ler(D2 + 12, 1)[0]
            amb.e.escrever(D2 + 0x10, b"M" + txt.encode() + b"\0")
            amb.e.escrever(D2 + 12, bytes([(n + 1) & 0xFF]))
            G.passo(t[0], vivos)
    aviso("L\tF9\toutra", 2)
    aviso("S\tF9\tL\tWhite Horse", 2)
    aviso("S\tF9\t-\t", WL.JOGAR_ESPERA + 2)
    R = _respostas(ui, "F9")
    r.checa(any(x[:2] == ["entrar", "beta"] for x in R) and ["mundo", MUNDO] in R and ["jogar", "Char30", "R"] in R,
            "client novo: entra na conta, no mesmo mundo, com o Char30, e religa o bot (%s)" % [x[:2] for x in R])
    G, amb, ui, *_ = cena(lambda G, a, D, p: (a.e.p32(D + 0x1F0, 1), p(0.5)))
    r.checa(not amb.abertos and any("left the game" in l for l in amb.logs), "Exit Game + OK (marca lida): NAO reabre")

    def vigia(G, a, D, p):
        a.sairam = {7}
    G, amb, *_ = cena(vigia)
    r.checa(not amb.abertos, "Exit Game visto so pelo vigia: NAO reabre")
    G, amb, *_ = cena(fim=WL.SAIDA_COD)
    r.checa(not amb.abertos, "codigo de saida do Exit Game: NAO reabre")
    G, amb, *_ = cena(fim=1)
    r.checa(not amb.abertos, "encerrado pelo Gerenciador de Tarefas: NAO reabre")
    # v3.6 (Char40, 30/12 00:08): o client morrendo ja nao deixa ler a memoria e a marca virava "nao sei"
    def morrendo(G, amb, D, passa):
        amb.memoria = lambda pid: (801, 95)
        passa(6)
        amb.ler = lambda *a: None
        passa(12)
    G, amb, *_ = cena(morrendo, fim=0xC0000005)
    r.checa(len(amb.abertos) == 1 and any("0xc0000005, memory: client 801 MB, PC 95 MB free" in l for l in amb.logs),
            "client morrendo sem deixar ler: reabre e anota a memoria (%s)" % amb.logs[-2:])
    G, amb, *_ = cena(saida_on=False)
    r.checa(not amb.abertos, "client que nao avisa a saida: NAO reabre")
    G, amb, *_ = cena(reconectar=False)
    r.checa(not amb.abertos, "opcao Reconnect desligada: NAO reabre")
    G, amb, *_ = cena(senha=False)
    r.checa(not amb.abertos and any("no saved password" in l for l in amb.logs), "sem senha salva: avisa e nao reabre")

    def queda(G, a, D, p):
        a.e.p32(D + 0x1D8, 1)
        p(3)
    G, amb, *_ = cena(queda, conhecida=True)
    r.checa(len(amb.abertos) == 1 and any("after the drop" in l for l in amb.logs), "caixa Connection interrupted e o client fecha: reabre")
    G, amb, *_ = cena(lambda G, a, D, p: (queda(G, a, D, p), a.e.p32(D + 0x1F0, 1), p(0.5)), conhecida=True)
    r.checa(not amb.abertos, "caixa da queda e o jogador sai por querer: NAO reabre")

    def tela(nome):
        def f(G, a, D, p):
            G.cli[7].tela = nome
        return f
    # v2.232 (Char26, 23/12 06:36: 2 h parado na caixa): o WBOT.bat fecha o client caido e abre outro
    def parado(antes=None):
        def f(G, a, D, p):
            if antes:
                antes(G, a, D)
            a.e.p32(D + 0x1D8, 1)
            p(WL.JOGO_FECHA + 2)
        return f
    G, amb, *_ = cena(parado(), conhecida=True)
    r.checa(getattr(amb, "fechados", []) == [7] and len(amb.abertos) == 1 and not amb.enters,
            "client parado na caixa: fecha sozinho e abre outro (%s)" % amb.logs[-3:])
    G, amb, *_ = cena(parado())
    r.checa(getattr(amb, "fechados", []) == [7] and len(amb.abertos) == 1, "conta achada pelo personagem: idem")
    for nome, kw, antes in (
            ("saiu por querer", {}, lambda G, a, D: a.e.p32(D + 0x1F0, 1)),
            ("saida vista so pelo vigia", {}, lambda G, a, D: setattr(a, "sairam", {7})),
            ("opcao desligada", {"reconectar": False}, None), ("sem senha salva", {"senha": False}, None),
            ("Sandboxie", {}, lambda G, a, D: setattr(G.cli[7], "caixa", True)),
            ("ja reabriu 5 vezes", {}, lambda G, a, D: G.reabrir_n.update(beta=[1190.0] * WL.REABRIR_MAX)),
            ("o OK ja foi ao login", {}, lambda G, a, D: a.e.p32(D + 0x1E8, 1))):
        G, amb, *_ = cena(parado(antes), conhecida=True, **kw)
        r.checa(not getattr(amb, "fechados", []), "caixa da queda, %s: NAO fecha o client" % nome)
    # WBOT.bat aberto com o client ja parado na caixa
    amb = AmbFalso(amb.pasta)
    with open(os.path.join(amb.pasta, "ui", "wbot_senhas.txt"), "w") as f:
        f.write("beta\tB3ta\n")
    amb.titulos = {7: MUNDO}
    G = WL.Gerente(amb)
    D3 = 0x2000D000
    amb.e.p32(D3 + 0x1D8, 1)
    c = G.cliente(7, 1, D3)
    c.conta, c.pers = "beta", "Char30"
    for k in range(20):
        G.passo(2000 + k * 0.5, {7: (1, D3)})
    r.checa(getattr(amb, "fechados", []) == [7], "WBOT.bat aberto depois da queda: percebe a caixa (%s)" % amb.logs)
    for n in ("login", "mundo"):
        G, amb, *_ = cena(tela(n), conhecida=True)
        r.checa(not amb.abertos, "fechou na tela %s: NAO reabre" % n)
    # WBOT.bat reaberto: lembra a conta (processo + hora de criacao)
    G, amb, ui, vivos, passa, t = cena(lambda G, a, D, p: None, conhecida=True)
    cli = amb.pasta
    G1 = WL.Gerente(amb)
    amb.e.p32(0x2000B000 + 0x1F4, 1)
    amb.titulos[8] = MUNDO
    v = {8: (1, 0x2000B000)}
    G1.passo(1, v)
    G1.cli[8].conta, G1.cli[8].pers = "beta", "Char30"
    G1.passo(10, v)
    G1.passo(20, v)
    G2 = WL.Gerente(amb)
    G2.passo(30, v)
    r.checa(G2.cli[8].conta == "beta" and G2.cli[8].pers == "Char30", "WBOT.bat reaberto: lembra a conta de cada client")
    amb.criados = {8: 999}
    G3 = WL.Gerente(amb)
    G3.passo(40, v)
    r.checa(G3.cli[8].conta != "beta" or G3.cli[8].pers is None, "mesmo numero de processo, outro client: nao confunde")
    return r


def login_congelado():
    """v2.256 (Char39 25/12 04:47-05:57 com a conexao morta): o Lua avisa por arquivo, o WBOT.bat fecha e reabre."""
    import wbot_login as WL
    import time as tm
    r = Relatorio("Login: client congelado e reaberto a pedido do bot")
    for nome, velho, saiu, espera in (("pedido novo", False, False, True), ("pedido velho", True, False, False), ("saiu por querer", False, True, False)):
        cli = _pasta_client()
        ui = os.path.join(cli, "ui")
        os.makedirs(os.path.join(cli, "misc", "account", "beta", "Ruby Lotus (NEW)", "Char18"))
        open(os.path.join(cli, "misc", "account", "beta", "Ruby Lotus (NEW)", "Char18", "client_user.ini"), "w").close()
        with open(os.path.join(ui, "wbot_senhas.txt"), "w") as f:
            f.write("beta\tB3ta\n")
        amb = AmbFalso(cli)
        amb.titulos = {7: "Ruby Lotus (NEW)"}
        if saiu:
            amb.sairam = (7,)
        G = WL.Gerente(amb)
        vivos = {7: (1, 0x20005000)}
        t = 100.0
        G.passo(t, vivos)
        G.cli[7].pers = "Char18"
        for _ in range(12):
            t += 1
            G.passo(t, vivos)
        arq = os.path.join(ui, "wbot_congelado_Char18.txt")
        open(arq, "w").close()
        if velho:
            os.utime(arq, (tm.time() - 900, tm.time() - 900))
        for _ in range(6):
            t += 1
            G.passo(t, vivos)
        r.checa((getattr(amb, "fechados", []) == [7]) == espera and not os.path.exists(arq), "%s: %s (%s)" % (nome, getattr(amb, "fechados", []), amb.logs[-1:]))
        if espera:
            vivos.clear()
            for _ in range(20):
                t += 1
                G.passo(t, vivos)
            r.checa(len(amb.abertos) == 1, "abriu outro client para a conta (%s)" % amb.logs[-2:])
    return r


def login_janela_travada():
    """v2.289 (Char40 29/12 17:32-20:03): client vivo com a janela sem responder no jogo = fecha e abre de novo."""
    import wbot_login as WL
    r = Relatorio("Login: client travado (janela sem responder) e reaberto")
    for nome, dura, saiu, rec, espera in (("travou de vez", 999, False, True, True), ("mapa carregando 40 s", 40, False, True, False),
                                          ("saiu por querer", 999, True, True, False), ("Reconnect desligado", 999, False, False, False)):
        cli = _pasta_client()
        ui = os.path.join(cli, "ui")
        p = os.path.join(cli, "misc", "account", "beta", "Ruby Lotus (NEW)", "Char40")
        os.makedirs(p)
        open(os.path.join(p, "client_user.ini"), "w").close()
        with open(os.path.join(ui, "wbot_senhas.txt"), "w") as f:
            f.write("beta\tB3ta\n")
        if not rec:
            with open(os.path.join(ui, "wbot_reconectar.txt"), "w") as f:
                f.write("0")
        amb = AmbFalso(cli)
        amb.titulos = {7: "Ruby Lotus (NEW)"}
        if saiu:
            amb.sairam = (7,)
        G = WL.Gerente(amb)
        vivos, t = {7: (1, 0x20005000)}, 100.0
        G.passo(t, vivos)
        G.cli[7].pers = "Char40"
        for i in range(200):
            t += 1
            amb.travados = (7,) if 20 <= i < 20 + dura else ()
            G.passo(t, vivos)
            if getattr(amb, "fechados", []):
                break
        r.checa((getattr(amb, "fechados", []) == [7]) == espera, "%s (%s)" % (nome, amb.logs[-1:]))
        if espera:
            r.checa(i >= 20 + 85, "so depois de ~90 s (%d)" % (i - 20))
            for _ in range(140):            # v3.16 (Char6): o Windows levou 2 min 20 s para terminar de fechar
                t += 1
                G.passo(t, vivos)
            vivos.clear()
            for _ in range(20):
                t += 1
                G.passo(t, vivos)
            r.checa(len(amb.abertos) == 1, "abriu outro client (%s)" % amb.logs[-2:])
    # v3.16: diario da internet: uma falha isolada nao conta; caiu e voltou = 2 linhas
    import wbot_client as C
    seq, dito = [True, False, True, False, False, False, True, True], []
    D = C.DiarioInternet(lambda: seq.pop(0), lambda *a: dito.append(a[0]))
    for i in range(8):
        D.passo(1000 + 10 * i)
    r.checa(len(dito) == 2 and "LOST" in dito[0] and dito[1] == "internet: back after 30 s", "diario da internet (%s)" % dito)
    # radiografia num programa de 32 bits de verdade (so leitura)
    import subprocess
    cmd = os.path.join(os.environ.get("WINDIR", "C:\\Windows"), "SysWOW64", "cmd.exe")
    if os.path.exists(cmd):
        p = subprocess.Popen([cmd, "/c", "for /L %i in (0,0,1) do @rem"], stdout=subprocess.DEVNULL, creationflags=0x08000000)
        try:
            time.sleep(1.5)                 # deixa o programa abrir
            d = tempfile.mkdtemp()
            arq = C.radiografia(p.pid, d, "Teste")
            tx = open(os.path.join(d, arq), encoding="utf-8").read()
            r.checa(tx.count(" eip ") >= 10 and "module" in tx and p.poll() is None, "radiografia: %d amostras, %d modulos, o programa continua (%s)" % (tx.count(" eip "), tx.count("module"), p.poll()))
        finally:
            p.kill()
    return r


def bat_client_morto_na_lista():
    """v3.18 (usuario, 30/12 22:25: "WBOT.bat is closed" com ele aberto): um client encerrado que o Windows ainda lista, ou um
    que ainda carrega, nao segura os outros."""
    import subprocess
    import wbot_client as WC
    r = Relatorio("WBOT.bat: client morto na lista nao segura os outros")
    p = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(60)"])
    r.checa(WC.vivo(p.pid), "processo aberto: vivo")
    p.kill()
    p.wait()
    r.checa(not WC.vivo(p.pid) or WC.k32.OpenProcess(0x1000, False, p.pid) == 0, "encerrado com o handle aberto: morto")
    antes = {n: getattr(WC, n) for n in ("clients", "aplicar", "ajudante_clique", "fechar_ajudantes_antigos", "Vagas")}
    argv = sys.argv
    comecou = []

    class V:
        def passo(self):
            return False
    try:
        WC.clients = lambda: [11, 22]
        WC.aplicar = lambda pid: "still loading" if pid == 11 else "patched (x)"
        WC.fechar_ajudantes_antigos = lambda: None
        WC.Vagas = V
        WC.ajudante_clique = lambda f: comecou.append(set(f))
        sys.argv = ["wbot_client.py", "--wait"]
        WC.main()
    finally:
        sys.argv = argv
        for n, v in antes.items():
            setattr(WC, n, v)
    r.checa(comecou == [{22}], "atende o que esta pronto e deixa o que carrega para depois (%s)" % comecou)
    return r


def bat_antigo_fecha():
    """v3.9 (pedido do usuario): abrir o WBOT.bat novo fecha a janela do antigo, e so ela."""
    import wbot_client as C
    r = Relatorio("WBOT.bat: o novo fecha a janela do antigo")
    B = 'C:\\WINDOWS\\system32\\cmd.exe /c ""D:\\Jogo\\WBOT.bat" "'
    P = 'python.exe "D:\\Jogo\\wbot_app\\wbot_client.py" --wait'
    procs = [(10, 1, "cmd.exe", 0, B), (11, 10, "python.exe", 0, P),                 # o novo (eu)
             (20, 1, "cmd.exe", 900, B), (21, 20, "python.exe", 900, P),             # o antigo
             (30, 1, "cmd.exe", 5000, B),                                             # antigo parado no "press any key"
             (40, 1, "cmd.exe", 5000, "cmd.exe"), (41, 40, "python.exe", 50, P),      # digitado numa janela do jogador
             (50, 1, "cmd.exe", 5000, 'cmd.exe /c "outro.bat"'), (51, 50, "python.exe", 60, "python.exe outro.py"),
             (60, 1, "cmd.exe", 2, B)]                                                # abrindo agora mesmo
    v = C.ajudantes_velhos(procs, 11, 10)
    r.checa(v == [(20, 0), (21, 77), (41, 77), (30, 0)], "fecha a janela antiga (antes do ajudante), a parada, e nao a do jogador (%s)" % v)
    r.checa(b"if errorlevel 77 if not errorlevel 78 exit /b 0" in open(os.path.join(os.path.dirname(os.path.abspath(C.__file__)), "..", "release", "WBOT", "WBOT.bat"), "rb").read(),
            "o .bat sai sem o pause quando foi trocado")
    return r


def login_painel_dados():
    """v3.0: personagens de todas as contas (wbot_painel.txt) e barra do Windows por time (ligada, taskbar=0 desliga).
    O painel em si: cen_painel.py."""
    import wbot_login as WL
    r = Relatorio("Login: lista de personagens e barra do Windows por time")
    cli = _pasta_client()
    ui = os.path.join(cli, "ui")
    M = "Ruby Lotus (NEW)"
    for conta, pers in (("c1", "Char30"), ("c2", "Char18"), ("c3", "Char11"), ("c4", "Solo")):
        p = os.path.join(cli, "misc", "account", conta, M, pers)
        os.makedirs(p)
        open(os.path.join(p, "client_user.ini"), "w").close()
    with open(os.path.join(ui, "wbot_card_Ruby_Lotus__NEW__Char18.txt"), "w") as f:
        f.write("v\t1\nnome\tAKG04\nmundo\t%s\nnivel\t47\nclasse\tfada\tFairy\nhora\t1\nlugar\t1\t3\t4\tStone City\n"
                "m3d\tSetModel\tspb\nm3d\tLoadSkin\tshead\tsapb01\nfim\n" % M)
    amb = AmbFalso(cli)
    amb.titulos = {i: M for i in (1, 2, 3, 4)}
    G = WL.Gerente(amb)
    vivos = {i: (1, 0x20005000 + i * 0x1000) for i in (1, 2, 3, 4)}
    t = [100.0]

    def tmem(nome, est, cap):
        with open(os.path.join(ui, "wbot_tmem_%s.txt" % nome), "w") as f:
            f.write("5 %d |Ruby_Lotus__NEW_|%s\n" % (est, cap))

    def passa(s):
        for _ in range(s):
            t[0] += 1
            G.passo(t[0], vivos)
    tmem("Char30", 2, "Char30"); tmem("Char18", 2, "Char30"); tmem("Char11", 2, "Char11"); tmem("Solo", 1, "")
    with open(os.path.join(ui, "wbot_contas_cfg.txt"), "w") as f:
        f.write("taskbar=0\n")
    G.passo(t[0], vivos)
    for i, n in enumerate(("Char30", "Char18", "Char11", "Solo")):
        G.cli[i + 1].pers = n
    passa(20)
    r.checa(getattr(amb, "barra", {}) == {}, "opcao desligada: nao mexe na barra")
    with open(os.path.join(ui, "wbot_contas_cfg.txt"), "w") as f:
        f.write("taskbar=1\n")
    passa(8)
    B = amb.barra
    r.checa(B.get("1", (0,))[0] == B.get("2", (1,))[0] != B.get("3", (0,))[0] and "4" not in B, "um grupo por time, sem time fica fora (%s)" % B)
    n1 = B["1"][0]
    tmem("Char30", 2, "Char18"); tmem("Char18", 2, "Char18")
    passa(8)
    r.checa(amb.barra["1"] == (n1, "Char30") and amb.barra["2"][0] == n1, "trocou o capitao: mesmo numero (%s)" % amb.barra)
    ls = [x.rstrip("\n").split("\t") for x in open(os.path.join(ui, "wbot_painel.txt"), encoding="utf-8")]
    r.checa(len(ls) == 4 and ["c2", M, "Char18", "wbot_card_Ruby_Lotus__NEW__Char18.txt", "47", "fada", "1", ""] in ls, "lista de personagens (%s)" % ls)
    import wbot_barra as WB
    novo = WB.Barra.titulo_novo("Talisman Online | Ruby Lotus (NEW) | ver.6403", 2, "Char18")
    r.checa(novo.split(" | ")[1] == M and novo.startswith("Char18 - TEAM 2"), "titulo novo guarda o mundo no lugar (%s)" % novo)
    r.checa(all(len(WB.icone_bytes(k)) == 22 + 40 + 32 * 32 * 4 + 128 for k in (1, 9, 12)), "icone dos times")
    return r


def login_servidor_ocupado():
    """v2.253 (account18-08, 24/12 23:00): "Login server is busy" soma 1 no contador da caixa da queda (diag+0x1D8) com a
    tela de login aberta: nao fecha o client, tenta de novo nele. Queda de verdade no jogo continua fechando e reabrindo."""
    import wbot_login as WL
    r = Relatorio("Login: servidor ocupado tenta de novo sem fechar o client")
    MUNDO = "Ruby Lotus (NEW)"
    cli = _pasta_client()
    ui = os.path.join(cli, "ui")
    os.makedirs(os.path.join(cli, "misc", "account", "beta", MUNDO, "Char30"))
    with open(os.path.join(ui, "wbot_senhas.txt"), "w") as f:
        f.write("beta\tB3ta\n")
    amb = AmbFalso(cli)
    G = WL.Gerente(amb)
    D = 0x20005000
    amb.e.p32(D + 0x1F4, 1)
    vivos, t = {7: (1, D)}, [1000.0]
    c = G.cliente(7, 1, D)
    c.abrir, c.abrir_mundo = "beta", MUNDO       # + Open

    def passa(s, txt=None):
        fim = t[0] + s
        while t[0] < fim:
            t[0] += 0.5
            if txt:
                n = amb.e.ler(D + 12, 1)[0]
                amb.e.escrever(D + 0x10, b"M" + txt.encode() + b"\0")
                amb.e.escrever(D + 12, bytes([(n + 1) & 0xFF]))
            G.passo(t[0], vivos)

    def tentativas():
        return len([l for l in amb.logs if "login of beta: try" in l])
    L = "L\tF1\tbeta"
    passa(2, L)
    r.checa(tentativas() == 1, "+ Open: entra (%d)" % tentativas())
    for k in range(1, 9):                        # 8 recusas, 6 s depois de cada OK
        passa(6, L)
        amb.e.p32(D + 0x1D8, k)
        antes = tentativas()
        passa(8 if k <= 5 else 13, L)
        if tentativas() != antes + 1:
            r.checa(False, "recusa %d: 1 tentativa nova (%d)" % (k, tentativas() - antes))
    r.checa(tentativas() == 9 and not getattr(amb, "fechados", []) and not amb.abertos and not amb.enters,
            "8 recusas: 8 tentativas novas no mesmo client, sem fechar (%d, %s)" % (tentativas(), getattr(amb, "fechados", [])))
    r.checa(not any("in the game" in l for l in amb.logs), "recusa nao e queda no jogo")
    # WBOT.bat reaberto com o client ainda no login
    G = WL.Gerente(amb)
    passa(12, L)
    r.checa(not getattr(amb, "fechados", []), "WBOT.bat reaberto no login: nao fecha")
    G.cli[7].tent = {"conta": "beta", "t": t[0], "n": 1, "motivo": "t", "fase": "login", "mundo": MUNDO, "prox": 0.0}
    # agora entra
    passa(2, "S\tF1\tL\t" + MUNDO)
    passa(4, "S\tF1\t-\t")
    r.checa(["mundo", MUNDO] in _respostas(ui, "F1"), "depois das recusas entra e escolhe o mundo")
    passa(200)
    r.checa(G.cli[7].tela == "jogo" and not getattr(amb, "fechados", []), "no jogo: nada fecha")
    # queda de verdade no jogo
    amb.e.p32(D + 0x1D8, 9)
    G.cli[7].pers = "Char30"
    passa(WL.JOGO_FECHA + 2)
    r.checa(getattr(amb, "fechados", []) == [7], "queda de verdade no jogo: fecha e reabre (%s)" % amb.logs[-3:])
    # queda logo depois de entrar, antes de o WBOT.bat saber que ja esta no jogo
    amb.fechados = []
    G = WL.Gerente(amb)
    D = 0x2000B000
    amb.e.p32(D + 0x1F4, 1)
    vivos = {8: (1, D)}
    G.cliente(8, 1, D).conta = "beta"
    passa(3, "S\tF2\t-\t")
    passa(1)
    amb.e.p32(D + 0x1D8, 1)
    passa(WL.CONTA_LOGADA + WL.JOGO_FECHA + 2)
    r.checa(getattr(amb, "fechados", []) == [8], "queda 1 s depois de entrar: percebida (%s)" % amb.logs[-3:])
    return r


def login_servidor_fora():
    """v2.272 (28/12: servidor oficial fora do ar das 02:04 a tarde): o WBOT.bat testa o servidor, para de tentar e entra
    quando ele volta, um client por vez; lista de mundos com a conexao morta volta ao login; limite de reaberturas nao
    vale em queda geral; na fila nao mexe."""
    import socket
    import wbot_client as wbc
    import wbot_login as WL
    r = Relatorio("Login: servidor fora do ar = espera voltar e entra")
    MUNDO = "Ruby Lotus (NEW)"
    cli = _pasta_client()
    ui = os.path.join(cli, "ui")
    CT = ["c%d" % i for i in range(1, 9)]
    with open(os.path.join(ui, "wbot_senhas.txt"), "w") as f:
        for c in CT:
            f.write(c + "\tS3nha\n")
            os.makedirs(os.path.join(cli, "misc", "account", c, MUNDO, "P" + c))
    amb = AmbFalso(cli)
    rede = {"v": True, "n": 0}

    def testar(h, p):
        rede["n"] += 1
        return rede["v"]
    amb.testar_servidor = testar
    amb.endereco_login = lambda pasta: ("login.x", 8888)
    G = WL.Gerente(amb)
    vivos, D, t, aviso = {}, {}, [1000.0], {}

    def novo(pid, conta):
        D[pid] = 0x20005000 + 0x1000 * len(D)
        amb.e.p32(D[pid] + 0x1F4, 1)
        vivos[pid] = (1, D[pid])
        c = G.cliente(pid, 1, D[pid])
        c.abrir, c.abrir_mundo = conta, MUNDO
        aviso[pid] = "L\tF%d\t%s" % (pid, conta)

    def passa(s):
        fim = t[0] + s
        while t[0] < fim:
            t[0] += 0.5
            for pid, txt in aviso.items():
                if txt and pid in vivos:
                    n = amb.e.ler(D[pid] + 12, 1)[0]
                    amb.e.escrever(D[pid] + 0x10, b"M" + txt.encode() + b"\0")
                    amb.e.escrever(D[pid] + 12, bytes([(n + 1) & 0xFF]))
            G.passo(t[0], vivos)
            for S in G.servidores.values():
                if S.th:
                    S.th.join(5)

    def n(txt):
        return len([l for l in amb.logs if txt in l])
    # 1. no ar: como antes
    novo(1, "c1")
    passa(70)
    r.checa(n("login of c1: try") == 4 and not n("waiting"), "servidor no ar: tenta a cada 20 s como antes (%d)" % n("login of c1: try"))
    # 2. fora do ar, no login
    rede["v"] = "server"
    novo(2, "c2")
    novo(3, "c3")
    passa(60)
    a, k = n(": try "), rede["n"]
    passa(500)
    r.checa(n(": try ") == a, "fora do ar: nenhuma tentativa em 500 s (%d)" % (n(": try ") - a))
    r.checa(20 <= rede["n"] - k <= 27, "um teste a cada 20 s para todos (%d)" % (rede["n"] - k))
    r.checa(n("is not answering") == 1 and any(x[0] == "fora" for x in _respostas(ui, "F2")), "avisa no log uma vez e na tela do client")
    passa(150)
    r.checa(n("one real attempt") == 1 and 1 <= n(": try ") - a <= 6, "a cada 10 min um client tenta de verdade (%d)" % (n(": try ") - a))
    # 3. voltou: um por vez
    rede["v"] = True
    passa(25)
    ini = [l for l in amb.logs if "is back" in l]
    i0 = amb.logs.index(ini[0]) if ini else 0
    dep = [l for l in amb.logs[i0:] if ": try " in l]
    r.checa(len(ini) == 1 and {l.split(" ", 1)[1].split(":")[0] for l in dep} == {"login of c1", "login of c2", "login of c3"},
            "voltou: os 3 entram (%s)" % dep)
    # espacados
    rede["v"] = "server"
    passa(70)
    rede["v"] = True
    horas, antes = [], n(": try ")
    for _ in range(120):
        passa(0.5)
        if n(": try ") != antes:
            horas += [t[0]] * (n(": try ") - antes)
            antes = n(": try ")
    r.checa(len(horas) >= 3 and horas[1] - horas[0] >= 2.5 and horas[2] - horas[1] >= 2.5, "um de cada vez, 3 s (%s)" % horas[:3])
    # 4. lista de mundos com a conexao morta (a noite de 28/12)
    aviso[2] = aviso[3] = None
    aviso[1] = "S\tF1\tL\t" + MUNDO
    passa(3)
    pm = lambda: n("selecting the world")
    r.checa(pm() == 1, "pede o mundo")
    rede["v"] = "server"
    passa(70)
    a = pm()
    passa(400)
    r.checa(pm() == a, "fora do ar na lista de mundos: nao clica mais (%d)" % (pm() - a))
    vq = lambda: len([x for x in _respostas(ui, "F1") if x[0] == "voltar"])
    r.checa(vq() == 0, "e fica esperando ali")
    rede["v"] = True
    passa(25)
    r.checa(vq() == 1 and pm() == a, "voltou: volta ao login em vez de insistir na lista")
    passa(70)
    r.checa(vq() == 2, "nao saiu da lista em 65 s: pede de novo (%d)" % vq())
    a = n("login of c1: try")
    aviso[1] = "L\tF1\tc1"
    passa(3)
    r.checa(n("login of c1: try") == a + 1, "no login: entra de novo")
    aviso[1] = "S\tF1\tL\t" + MUNDO
    a, v = pm(), n("dead connection")
    passa(150)
    r.checa(n("dead connection") == v + 1 and pm() - a == WL.MUNDO_VEZES, "servidor no ar, 6 pedidos sem efeito: volta ao login (%d)" % (pm() - a))
    aviso[1] = "L\tF1\tc1"
    passa(3)
    aviso[1] = "S\tF1\tLF\t" + MUNDO
    a, v = pm(), n("dead connection")
    passa(300)
    r.checa(pm() == a and n("dead connection") == v, "na fila do servidor: nao clica nem volta")
    # 5. o teste errado nao prende ninguem
    aviso[1] = None
    passa(6)
    aviso[2] = "L\tF2\tc2"
    G.cli[2].tela = None
    G.cli[2].abrir = "c2"
    rede["v"] = "server"
    passa(80)
    S = list(G.servidores.values())[0]
    r.checa(S.fora, "teste diz fora")
    aviso[2] = "S\tF2\tL\t" + MUNDO
    passa(1)
    r.checa(not S.fora and pm() > a, "um client passou do login: vale o client, nao o teste")
    # 6. queda geral: limite de reaberturas nao vale; + Open espera
    amb2 = AmbFalso(cli)
    amb2.testar_servidor = testar
    amb2.endereco_login = amb.endereco_login
    rede["v"] = True
    G2 = WL.Gerente(amb2)

    class C:
        pass
    c = C()
    c.contas, c.fechado, c.papel, c.caixa, c.servidor = G2.contas_de(cli), False, None, False, G2.servidor_de(cli)
    c.tent = {"conta": "c1", "no_jogo": 100}
    G2.reabrir_curtas["c1"] = 1
    r.checa(G2.motivo_nao(c, 5000, True), "queda de um so, 2 vezes seguidas: nao reabre (como antes)")
    for i, x in enumerate(CT[:3]):
        G2.anotar_queda(x, 4990 + i)
    r.checa(G2.motivo_nao(c, 5000, True), "3 contas caidas ainda nao e queda geral")
    G2.anotar_queda("c4", 4995)
    r.checa(G2.motivo_nao(c, 5000, True) is None, "4 contas em 3 min = queda geral: reabre")
    r.checa(G2.motivo_nao(c, 5300, True), "5 min depois o limite volta a valer")
    rede["v"] = "server"
    G2.abrir_fila = [("c1", c.contas, MUNDO, None), ("c2", c.contas, MUNDO, None)]
    G2.servidor_de(cli).fora, G2.servidor_de(cli).fora_t, G2.servidor_de(cli).real_t = True, 5300, 5300
    h = 5300.0
    aberto = []
    for passo in range(400):
        h += 0.5
        if passo == 200:
            rede["v"] = True
        G2.passo(h, {})
        S = G2.servidor_de(cli)
        if S.th:
            S.th.join(5)
        aberto.append(len(amb2.abertos))
    r.checa(aberto[199] == 0 and aberto[-1] == 2, "+ Open / reabrir: espera o servidor e abre depois (%s)" % aberto[::50])
    # 7. endereco e teste de verdade (neste PC)
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    s.listen(1)
    porta = s.getsockname()[1]
    r.checa(wbc.testar_servidor("127.0.0.1", porta) is True, "teste: porta aberta = no ar")
    s.close()
    r.checa(wbc.testar_servidor("127.0.0.1", porta) in ("server", "internet"), "porta fechada = nao responde")
    orig = wbc.conecta
    wbc.conecta = lambda h, p, tempo: h == "1.1.1.1" and rede["v"] == "server"
    try:
        rede["v"] = "server"
        r.checa(wbc.testar_servidor("login.x", 1) == "server", "so o servidor nao responde")
        rede["v"] = "nada"
        r.checa(wbc.testar_servidor("login.x", 1) == "internet", "nada responde = PC sem internet")
    finally:
        wbc.conecta = orig
    pd = wbc.pasta_dos_arquivos
    wbc.pasta_dos_arquivos = lambda p: p
    try:
        r.checa(wbc.endereco_login(cli) is None, "sem wbot_launch.txt: nao sabe, tenta sempre")
        wbc._ENDERECOS.clear()
        with open(os.path.join(ui, "wbot_launch.txt"), "w") as f:
            f.write(" ur;name=G;ip=loginto.x.com;port=8888;ra=1;2\n")
        r.checa(wbc.endereco_login(cli) == ("loginto.x.com", 8888), "le ip e porta da linha do launcher")
    finally:
        wbc.pasta_dos_arquivos = pd
        wbc._ENDERECOS.clear()
    # 8. Lua: aviso na tela e marca da fila
    L = _lua()
    L.execute("""
    ENV, FILA = {}, false
    function uiSendTestEvent(e) table.insert(ENV, e) end
    function uiGetglobal(nm) if nm == "laySelectChar.frmGameWatting" and FILA then return {getVisible = function() return true end} end return nil end
    SAPI = {GetChild = function() return nil end}
    """)
    L.execute(open(os.path.join(AQUI, "..", "fila", "frm_wbot_contas.lua"), encoding="latin-1").read())
    L.globals().WCONTA_DIR = ui.replace(os.sep, "/") + "/"
    L.execute("""
    WCONTA.ficha = "Z1"
    ST = {}
    WMUNDO_Status = function(s, x) if x then table.insert(ST, x) end end
    WMUNDO_Lista = function() return {}, nil, nil, nil end
    """)
    with open(os.path.join(ui, "wbot_r_Z1.txt"), "w") as f:
        f.write("5\tfora\tserver\n")
    L.execute("for _ = 1, 20 do WMUNDO_Tick(nil, 100) end")
    st = list(L.eval("ST").values())
    r.checa(st and "Server offline" in st[-1], "tela de mundos: %s" % st[-1:])
    r.checa(not any("\tLF\t" in x for x in L.eval("ENV").values()), "sem fila: sem a marca F")
    L.execute("FILA = true; ENV = {}; for _ = 1, 20 do WMUNDO_Tick(nil, 100) end")
    r.checa(any("\tLF\t" in x for x in L.eval("ENV").values()), "fila na tela: marca F (%s)" % list(L.eval("ENV").values())[:2])
    with open(os.path.join(ui, "wbot_r_Z1.txt"), "w") as f:
        f.write("6\tfora\tinternet\n")
    L.execute("WCONTA_Respostas()")
    r.checa("No internet" in str(L.eval("WCONTA.dica")), "tela de login: %s" % L.eval("WCONTA.dica"))
    return r


def python_do_zip():
    """v2.274 (v2.272/2.273 nao abriam: "No module named '_socket'"): os testes usam o Python completo do PC; aqui o
    WBOT.bat e conferido com o Python portatil que vai no zip: todo modulo importado (tambem dentro das funcoes) existe,
    os dois arquivos carregam e o teste de conexao funciona."""
    import ast
    import socket
    import subprocess
    r = Relatorio("WBOT.bat: abre com o Python portatil do zip")
    exe = os.path.join(RAIZ, "release", "WBOT", "python", "python.exe")
    if not os.path.exists(exe):
        exe = os.path.join(RAIZ, "ferramentas", "release", "WBOT", "python", "python.exe")
    inlay = os.path.dirname(os.path.abspath(__import__("wbot_client").__file__))
    mods = set()
    for n in ("wbot_client.py", "wbot_login.py", "wbot_barra.py"):
        for no in ast.walk(ast.parse(open(os.path.join(inlay, n), encoding="utf-8").read())):
            if isinstance(no, ast.Import):
                mods |= {a.name for a in no.names}
            elif isinstance(no, ast.ImportFrom) and no.module and not no.level:
                mods.add(no.module)
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    s.listen(5)
    porta = s.getsockname()[1]
    cod = ("import sys, importlib; sys.path.insert(0, sys.argv[1])\n"
           "for m in sys.argv[3].split(','): importlib.import_module(m)\n"
           "import wbot_client as w; print(w.conecta('127.0.0.1', int(sys.argv[2]), 3), w.conecta('localhost', int(sys.argv[2]), 3))")
    p = subprocess.run([exe, "-c", cod, inlay, str(porta), ",".join(sorted(mods))], capture_output=True, text=True, timeout=60)
    s.close()
    r.checa(p.returncode == 0 and p.stdout.split() == ["True", "True"],
            "%d modulos, carrega e conecta (%s %s)" % (len(mods), p.stdout.strip(), p.stderr.strip()[-200:]))
    return r


def patch_duas_vezes():
    """v2.286 (print de um jogador): o WBOT.bat aberto de novo quebrava no client oficial de 2023 (KeyError 'cam_site') e
    fechava para todos. Aqui: cada client (memoria de mentira com os bytes do perfil) recebe o patch duas vezes."""
    r = Relatorio("WBOT.bat aberto duas vezes, em cada versao do client")
    m = _wbc()
    perfis = {n: getattr(m, n) for n in ("NIMBUS", "OFICIAL", "OFICIAL_2026", "OFICIAL_6403")}
    exe = os.environ.get("WBOT_EXE_2023")
    for nome, p in perfis.items():
        mem = bytearray(0x1500000)
        if nome == "OFICIAL" and exe:
            d = open(exe, "rb").read()
            pe = struct.unpack_from("<I", d, 0x3C)[0]
            for i in range(struct.unpack_from("<H", d, pe + 6)[0]):
                s = pe + 24 + struct.unpack_from("<H", d, pe + 20)[0] + 40 * i
                va, tam, off = struct.unpack_from("<III", d, s + 12)
                mem[va:va + tam] = d[off:off + tam]
        else:
            for k, v in p.items():
                if k.endswith("_orig") and isinstance(v, bytes) and isinstance(p.get(k[:-5]), int):
                    mem[p[k[:-5]] - 0x400000:p[k[:-5]] - 0x400000 + len(v)] = v
            a = p["teste"] - 0x400000
            mem[a:a + len(m.UI_TESTE_ORIG)] = m.UI_TESTE_ORIG
            for ad, v in p["assinaturas"].items():
                mem[ad - 0x400000:ad - 0x400000 + len(v)] = v
        blocos = []

        class K:
            def OpenProcess(self, *a): return 1 if a[2] == 7 else 0
            def CloseHandle(self, h): return 1
            def VirtualAllocEx(self, h, a, n, *x):
                e = 0x20000000 + 0x100000 * len(blocos)
                blocos.append((e, bytearray(n)))
                return e

        def onde(ad, n):
            if 0x400000 <= ad and ad + n <= 0x400000 + len(mem):
                return mem, ad - 0x400000
            for e, b in blocos:
                if e <= ad and ad + n <= e + len(b):
                    return b, ad - e
            return None, 0

        def ler(h, ad, n):
            b, o = onde(ad, n)
            return bytes(b[o:o + n]) if b is not None else None

        def escrever(h, ad, dados):
            b, o = onde(ad, len(dados))
            if b is None:
                return False
            b[o:o + len(dados)] = dados
            return True
        m.k32, m.ler, m.escrever = K(), ler, escrever
        m.pasta_do_client = lambda h: os.path.join(RAIZ, "release", "WBOT")
        v = [m.aplicar(7) for _ in range(3)]
        r.checa(v[0].startswith("patched"), "%s: 1a vez: %s" % (nome, v[0][:90]))
        r.checa(all(x.startswith(("updated", "already patched")) for x in v[1:]), "%s: de novo: %s" % (nome, v[1][:120]))
        if nome == "OFICIAL":
            h = m.k32
            m.k32 = type("Q", (K,), {"OpenProcess": lambda self, *a: 1 / 0})()
            r.checa(m.aplicar(8).startswith("error: ZeroDivisionError"), "erro num client nao fecha o WBOT.bat")
            m.k32 = h
    return r


TODOS = [bat_client_morto_na_lista, bat_antigo_fecha, patch_duas_vezes, python_do_zip, login_servidor_fora, login_congelado, login_janela_travada, login_painel_dados, login_servidor_ocupado, patch_pilha, login_client_fechou_sozinho, login_queda_reativa, npc_nativo_nimbus, convite_qualquer, login_papel_hell, login_relogin_jogo, login_mundo_da_conta, login_mundo_e_jogo, login_erro_antigo, login_senha_nativa, login_senha_nimbus, login_gerente, login_ponta_a_ponta, login_lista_contas]
