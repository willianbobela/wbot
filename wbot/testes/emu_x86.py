"""Interpretador x86 (32 bits) minimo para os testes do patch nativo (v2.180). So as instrucoes que o wbot_client.py
emite nas rotinas testadas; qualquer outra para com erro (o teste falha em vez de passar sem conferir). Funcoes do jogo
sao "stubs" em Python: stubs[endereco] = funcao(emu) que le os argumentos da pilha e devolve (eax, bytes a tirar)."""
import struct

import capstone
from capstone import x86

REGS = ["eax", "ecx", "edx", "ebx", "esp", "ebp", "esi", "edi"]
FIM = 0xFFFFFFF0          # endereco de retorno do teste


class Emu:
    def __init__(self):
        self.md = capstone.Cs(capstone.CS_ARCH_X86, capstone.CS_MODE_32)
        self.md.detail = True
        self.mem = {}           # pagina (addr >> 12) -> bytearray(4096)
        self.r = {k: 0 for k in REGS}
        self.zf = self.cf = False
        self.stubs = {}
        self.passos = 0

    # --- memoria
    def _pag(self, a):
        p = self.mem.get(a >> 12)
        if p is None:
            p = self.mem[a >> 12] = bytearray(4096)
        return p

    def ler(self, a, n):
        return bytes(self._pag(a + i)[(a + i) & 0xFFF] for i in range(n))

    def escrever(self, a, b):
        for i, v in enumerate(b):
            self._pag(a + i)[(a + i) & 0xFFF] = v

    def u32(self, a):
        return struct.unpack("<I", self.ler(a, 4))[0]

    def p32(self, a, v):
        self.escrever(a, struct.pack("<I", v & 0xFFFFFFFF))

    def push(self, v):
        self.r["esp"] = (self.r["esp"] - 4) & 0xFFFFFFFF
        self.p32(self.r["esp"], v)

    def pop(self):
        v = self.u32(self.r["esp"])
        self.r["esp"] = (self.r["esp"] + 4) & 0xFFFFFFFF
        return v

    def arg(self, i):
        """i-esimo argumento dentro de um stub (o endereco de retorno ja saiu da pilha)."""
        return self.u32(self.r["esp"] + 4 * i)

    def cstr(self, a):
        b = bytearray()
        while True:
            c = self.ler(a, 1)[0]
            if c == 0:
                return bytes(b)
            b.append(c)
            a += 1

    # --- operandos
    def _ea(self, op):
        m = op.mem
        a = m.disp
        if m.base:
            a += self.r[self.ins.reg_name(m.base)]
        if m.index:
            a += self.r[self.ins.reg_name(m.index)] * m.scale
        return a & 0xFFFFFFFF

    def _val(self, op):
        if op.type == x86.X86_OP_REG:
            n = self.ins.reg_name(op.reg)
            if n in ("al", "cl", "dl", "bl"):               # v2.214
                return self.r["e" + n[0] + "x"] & 0xFF
            return self.r[n]
        if op.type == x86.X86_OP_IMM:
            return op.imm & 0xFFFFFFFF
        a = self._ea(op)
        return self.ler(a, 1)[0] if op.size == 1 else self.u32(a)

    def _por(self, op, v):
        if op.type == x86.X86_OP_REG:
            self.r[self.ins.reg_name(op.reg)] = v & 0xFFFFFFFF
        else:
            a = self._ea(op)
            if op.size == 1:
                self.escrever(a, bytes([v & 0xFF]))
            else:
                self.p32(a, v)

    def _flags(self, a, b, tam):
        mask = 0xFF if tam == 1 else 0xFFFFFFFF
        self.zf = ((a - b) & mask) == 0
        self.cf = (a & mask) < (b & mask)

    # --- execucao
    def rodar(self, ini, max_passos=200000):
        self.push(FIM)
        eip = ini
        while eip != FIM:
            if eip in self.stubs:
                ret = self.pop()
                eax, tira = self.stubs[eip](self, ret)
                self.r["eax"] = eax & 0xFFFFFFFF
                self.r["esp"] = (self.r["esp"] + tira) & 0xFFFFFFFF
                eip = ret
                continue
            self.passos += 1
            if self.passos > max_passos:
                raise RuntimeError("muitos passos (laco?) em %#x" % eip)
            ins = next(self.md.disasm(self.ler(eip, 16), eip), None)
            if ins is None:
                raise RuntimeError("instrucao invalida em %#x" % eip)
            self.ins = ins
            ops = ins.operands
            m = ins.mnemonic
            prox = eip + ins.size
            if m == "pushal":
                esp = self.r["esp"]
                for k in REGS:
                    self.push(esp if k == "esp" else self.r[k])
            elif m == "popal":
                for k in reversed(REGS):
                    v = self.pop()
                    if k != "esp":
                        self.r[k] = v
            elif m == "push":
                self.push(self._val(ops[0]))
            elif m == "pop":
                self._por(ops[0], self.pop())
            elif m == "mov":
                self._por(ops[0], self._val(ops[1]))
            elif m == "movzx":
                self._por(ops[0], self._val(ops[1]) & 0xFF)
            elif m == "lea":
                self._por(ops[0], self._ea(ops[1]))
            elif m in ("add", "sub"):
                a, b = self._val(ops[0]), self._val(ops[1])
                v = a + b if m == "add" else a - b
                self._por(ops[0], v)
                self.zf = (v & 0xFFFFFFFF) == 0
                self.cf = v > 0xFFFFFFFF or v < 0
            elif m in ("inc", "dec"):
                v = (self._val(ops[0]) + (1 if m == "inc" else -1)) & 0xFFFFFFFF
                self._por(ops[0], v)
                self.zf = v == 0
            elif m in ("xor", "or", "and"):   # v2.205: or/and (convite de time)
                a, b = self._val(ops[0]), self._val(ops[1])
                v = a ^ b if m == "xor" else (a | b if m == "or" else a & b)
                self._por(ops[0], v)
                self.zf, self.cf = v == 0, False
            elif m == "test":
                v = self._val(ops[0]) & self._val(ops[1])
                self.zf, self.cf = v == 0, False
            elif m == "cmp":
                self._flags(self._val(ops[0]), self._val(ops[1]), ops[0].size)
            elif m in ("je", "jne", "jb", "jae", "ja", "jbe", "jmp"):
                c = {"je": self.zf, "jne": not self.zf, "jb": self.cf, "jae": not self.cf,
                     "ja": not self.cf and not self.zf, "jbe": self.cf or self.zf, "jmp": True}[m]
                if c:
                    prox = self._val(ops[0])
            elif m == "call":
                self.push(prox)
                prox = self._val(ops[0])
            elif m == "ret":
                prox = self.pop()
                if ops:
                    self.r["esp"] = (self.r["esp"] + ops[0].imm) & 0xFFFFFFFF
            elif m in ("movss", "subss", "mulss", "addss", "comiss"):   # v2.214 (montar_npc): xmm como numero
                x = self.__dict__.setdefault("xmm", {})

                def fv(op):
                    if op.type == x86.X86_OP_REG:
                        return x.get(ins.reg_name(op.reg), 0.0)
                    return struct.unpack("<f", self.ler(self._ea(op), 4))[0]
                b = fv(ops[1])
                if m == "comiss":
                    a = fv(ops[0])
                    self.zf, self.cf = a == b, a < b
                elif ops[0].type == x86.X86_OP_MEM:
                    self.escrever(self._ea(ops[0]), struct.pack("<f", b))
                else:
                    a = fv(ops[0])
                    x[ins.reg_name(ops[0].reg)] = {"movss": b, "subss": a - b, "mulss": a * b, "addss": a + b}[m]
            elif m == "cvttsd2si":
                self._por(ops[0], int(struct.unpack("<d", self.ler(self._ea(ops[1]), 8))[0]))
            elif m == "pause":
                pass
            elif m == "mul":                                # v2.225: id de 64 bits (WBOTY / WBOTZ)
                v = self.r["eax"] * self._val(ops[0])
                self.r["eax"], self.r["edx"] = v & 0xFFFFFFFF, (v >> 32) & 0xFFFFFFFF
            elif m == "imul":
                self._por(ops[0], self._val(ops[1]) * self._val(ops[2]))
            elif m == "adc":
                self._por(ops[0], self._val(ops[0]) + self._val(ops[1]) + (1 if self.cf else 0))
            elif m == "rep stosb":
                while self.r["ecx"]:
                    self.escrever(self.r["edi"], bytes([self.r["eax"] & 0xFF]))
                    self.r["edi"] += 1
                    self.r["ecx"] -= 1
            else:
                raise RuntimeError("instrucao nao suportada em %#x: %s %s" % (eip, m, ins.op_str))
            eip = prox
        return self.r["eax"]
