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
import struct
import sys
import tempfile
import importlib.util

AQUI = os.path.dirname(os.path.abspath(__file__))
RAIZ = os.path.join(AQUI, "..", "..")
sys.path.insert(0, AQUI)
sys.path.insert(0, os.path.join(AQUI, "..", "_libs"))
sys.path.insert(0, os.path.join(RAIZ, "inlay"))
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
    sys.path.insert(0, os.path.join(RAIZ, "inlay"))
    spec = importlib.util.spec_from_file_location("wbc_login", os.path.join(RAIZ, "inlay", "wbot_client.py"))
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

    def __init__(self, wbc, L=None):
        self.wbc, self.p = wbc, wbc.OFICIAL_6403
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
        e.p32(self.LAY + 0x2AC, self.OBJ)
        e.p32(self.LAY + 0xC4, self.EDT)
        e.stubs[p["lua_chama"]] = self._lua_chama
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
    r.checa(bytes.fromhex("80f94a") in cod and bytes.fromhex("80f947") not in cod and bytes.fromhex("80f948") not in cod,
            "uiSendTestEvent tem o WBOTJ e nao tem mais o WBOTG/WBOTH (ler/inserir no campo)")
    r.checa(wbc.PATCH_VER >= b"WBOTP2180", "marca do patch nova (os clients sao refeitos)")
    C = ClientEmu(wbc)
    senha = "Bobela#2025x"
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


TODOS = [login_mundo_e_jogo, login_erro_antigo, login_senha_nativa, login_gerente, login_ponta_a_ponta, login_lista_contas]
