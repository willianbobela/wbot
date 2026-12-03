"""Leitor do bytecode do Lua 5.1 (string.dump) para analise estatica do WBOT.

Da, para um trecho de Lua: os globais LIDOS e ESCRITOS em cada funcao (com a linha), separando o que roda na carga
(funcao principal do chunk) do que roda depois (corpos de funcao). Usado pelo build.py (verificacao) e pelo
separar.py (dependencias de carga entre os pedacos).

Formato (lundump.c do 5.1): cabecalho de 12 bytes; funcao = source, linedefined, lastlinedefined, nups, numparams,
is_vararg, maxstacksize, codigo, constantes, prototipos, debug (lineinfo, locvars, upvalues).
"""
import os
import struct
import sys

_AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(_AQUI, "_libs"))

OP_GETGLOBAL = 5
OP_SETGLOBAL = 7


class Proto:
    def __init__(self):
        self.linha = 0
        self.ultima = 0
        self.codigo = []
        self.consts = []
        self.protos = []
        self.lineinfo = []

    def globais(self):
        """[(op, nome, linha)] das instrucoes GETGLOBAL/SETGLOBAL desta funcao (sem as filhas)."""
        out = []
        for pc, ins in enumerate(self.codigo):
            op = ins & 0x3F
            if op in (OP_GETGLOBAL, OP_SETGLOBAL):
                bx = ins >> 14
                nome = self.consts[bx] if bx < len(self.consts) else None
                ln = self.lineinfo[pc] if pc < len(self.lineinfo) else 0
                out.append(("get" if op == OP_GETGLOBAL else "set", nome, ln))
        return out

    def todas(self):
        yield self
        for p in self.protos:
            yield from p.todas()


class _Leitor:
    def __init__(self, b):
        self.b, self.i = b, 0
        assert b[:4] == b"\x1bLua" and b[4] == 0x51, "nao e bytecode Lua 5.1"
        self.le = "<" if b[6] == 1 else ">"
        self.s_int, self.s_size, self.s_ins, self.s_num = b[7], b[8], b[9], b[10]
        self.i = 12

    def u8(self):
        v = self.b[self.i]
        self.i += 1
        return v

    def int_(self):
        f = {4: "i", 8: "q"}[self.s_int]
        v = struct.unpack_from(self.le + f, self.b, self.i)[0]
        self.i += self.s_int
        return v

    def size(self):
        f = {4: "I", 8: "Q"}[self.s_size]
        v = struct.unpack_from(self.le + f, self.b, self.i)[0]
        self.i += self.s_size
        return v

    def string(self):
        n = self.size()
        if n == 0:
            return None
        s = self.b[self.i:self.i + n - 1]
        self.i += n
        return s.decode("latin-1")

    def numero(self):
        v = struct.unpack_from(self.le + "d", self.b, self.i)[0]
        self.i += self.s_num
        return v

    def funcao(self):
        p = Proto()
        self.string()
        p.linha, p.ultima = self.int_(), self.int_()
        self.u8(); self.u8(); self.u8(); self.u8()
        n = self.int_()
        f = self.le + ("I" * n)
        p.codigo = list(struct.unpack_from(f, self.b, self.i))
        self.i += 4 * n
        for _ in range(self.int_()):
            t = self.u8()
            if t == 0:
                p.consts.append(None)
            elif t == 1:
                p.consts.append(bool(self.u8()))
            elif t == 3:
                p.consts.append(self.numero())
            elif t == 4:
                p.consts.append(self.string())
            else:
                raise ValueError("constante tipo %d" % t)
        for _ in range(self.int_()):
            p.protos.append(self.funcao())
        n = self.int_()
        p.lineinfo = list(struct.unpack_from(self.le + ("i" * n), self.b, self.i))
        self.i += 4 * n
        for _ in range(self.int_()):
            self.string(); self.int_(); self.int_()
        for _ in range(self.int_()):
            self.string()
        return p


_RT = None


def runtime():
    global _RT
    if _RT is None:
        from lupa import lua51
        _RT = lua51.LuaRuntime(encoding="latin-1")
        _RT.execute("function WBOT__DUMP(s, nome) local f, e = loadstring(s, nome); if not f then return nil, e end "
                    "return string.dump(f) end")
    return _RT


def compilar(src, nome="trecho"):
    """Bytecode (bytes) ou levanta SyntaxError com a mensagem do Lua."""
    rt = runtime()
    r = rt.globals().WBOT__DUMP(src, "=" + nome)
    if isinstance(r, tuple):
        b, err = r
    else:
        b, err = r, None
    if b is None:
        raise SyntaxError(str(err))
    if isinstance(b, str):
        b = b.encode("latin-1")
    return b


def analisar(src, nome="trecho"):
    """Proto principal do trecho."""
    return _Leitor(compilar(src, nome)).funcao()


def resumo(src, nome="trecho"):
    """{'carga_get','carga_set','exec_get','exec_set'}: dict nome -> [linhas]."""
    main = analisar(src, nome)
    r = {"carga_get": {}, "carga_set": {}, "exec_get": {}, "exec_set": {}}
    for op, n, ln in main.globais():
        r["carga_" + op].setdefault(n, []).append(ln)
    for p in main.protos:
        for q in p.todas():
            for op, n, ln in q.globais():
                r["exec_" + op].setdefault(n, []).append(ln)
    return r


if __name__ == "__main__":
    s = open(sys.argv[1], "rb").read().decode("latin-1")
    r = resumo(s, os.path.basename(sys.argv[1]))
    for k, v in r.items():
        print(k, len(v))
