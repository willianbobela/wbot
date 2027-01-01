"""WBOT v2.290: barra de tarefas do Windows por time (pedido do usuario: os clients ficavam todos num grupo so).

O Windows junta na barra as janelas com o mesmo AppUserModelID. Aqui cada janela do jogo ganha o do time dela
(SHGetPropertyStoreForWindow), o icone do time (quadrado colorido com o numero, ui/wbot_time_<n>.ico) e o titulo
"<personagem> - TEAM <n> | <mundo> | ver.6403" (o mundo continua no 2o campo: titulo_mundo le dali). Nada disso toca na
memoria do jogo. Tirar do time = volta ao que era. So ctypes: o Python do zip nao tem outros modulos."""
import ctypes
import os
import struct
from ctypes import wintypes as W

APP = "WBOT.Team."
MARCA = " - TEAM "
# cores dos times (R, G, B); o indice e o numero do time - 1
CORES = [(40, 110, 220), (30, 150, 70), (140, 60, 190), (215, 120, 20), (200, 45, 45), (20, 150, 160), (190, 60, 130),
         (110, 110, 110)]
_D5 = {"0": (7, 5, 5, 5, 7), "1": (2, 6, 2, 2, 7), "2": (7, 1, 7, 4, 7), "3": (7, 1, 7, 1, 7), "4": (5, 5, 7, 1, 1),
       "5": (7, 4, 7, 1, 7), "6": (7, 4, 7, 5, 7), "7": (7, 1, 1, 2, 2), "8": (7, 5, 7, 5, 7), "9": (7, 5, 7, 1, 7)}


class GUID(ctypes.Structure):
    _fields_ = [("a", W.DWORD), ("b", W.WORD), ("c", W.WORD), ("d", ctypes.c_ubyte * 8)]


class PKEY(ctypes.Structure):
    _fields_ = [("g", GUID), ("pid", W.DWORD)]


class PROPVAR(ctypes.Structure):
    _fields_ = [("vt", W.WORD), ("r", W.WORD * 3), ("p", ctypes.c_void_p), ("p2", ctypes.c_void_p)]


def _guid(s):
    h = s.replace("-", "")
    return GUID(int(h[:8], 16), int(h[8:12], 16), int(h[12:16], 16), (ctypes.c_ubyte * 8)(*bytes.fromhex(h[16:])))


IID_STORE = _guid("886d8eeb-8cf2-4446-8d02-cdba1dbdcf99")
FMT_APP = _guid("9f4c2855-9f79-4b39-a8d0-e1d42de1d5f3")
P_CMD, P_ICONE, P_NOME, P_ID = 2, 3, 4, 5        # RelaunchCommand, RelaunchIconResource, RelaunchDisplayName, ID

u32 = ctypes.WinDLL("user32", use_last_error=True)
u32.LoadImageW.argtypes = [W.HINSTANCE, W.LPCWSTR, W.UINT, ctypes.c_int, ctypes.c_int, W.UINT]
u32.LoadImageW.restype = W.HANDLE
u32.SendMessageTimeoutW.argtypes = [W.HWND, W.UINT, W.WPARAM, W.LPARAM, W.UINT, W.UINT, ctypes.POINTER(ctypes.c_size_t)]
u32.SendMessageTimeoutW.restype = ctypes.c_ssize_t
u32.GetWindowTextW.argtypes = [W.HWND, W.LPWSTR, ctypes.c_int]
u32.IsWindow.argtypes = [W.HWND]
WM_SETTEXT, WM_SETICON, SMTO_ABORTIFHUNG = 0x000C, 0x0080, 2


def _msg(hwnd, msg, wp, lp):
    """SendMessage que nao prende o ajudante num client travado."""
    r = ctypes.c_size_t()
    return bool(u32.SendMessageTimeoutW(hwnd, msg, wp, lp, SMTO_ABORTIFHUNG, 300, ctypes.byref(r)))


def _loja(hwnd):
    sh = ctypes.WinDLL("shell32")
    ctypes.WinDLL("ole32").CoInitialize(None)
    p = ctypes.c_void_p()
    f = sh.SHGetPropertyStoreForWindow
    f.argtypes, f.restype = [W.HWND, ctypes.POINTER(GUID), ctypes.POINTER(ctypes.c_void_p)], ctypes.c_long
    return p if f(hwnd, ctypes.byref(IID_STORE), ctypes.byref(p)) == 0 and p.value else None


def _metodo(p, i, *tipos):
    vt = ctypes.cast(ctypes.cast(p, ctypes.POINTER(ctypes.c_void_p))[0], ctypes.POINTER(ctypes.c_void_p))
    return ctypes.WINFUNCTYPE(ctypes.c_long, ctypes.c_void_p, *tipos)(vt[i])


def ler_prop(hwnd, pid):
    p = _loja(hwnd)
    if not p:
        return None
    try:
        v = PROPVAR()
        if _metodo(p, 5, ctypes.POINTER(PKEY), ctypes.POINTER(PROPVAR))(p, ctypes.byref(PKEY(FMT_APP, pid)), ctypes.byref(v)):
            return None
        s = ctypes.wstring_at(v.p) if v.vt == 31 and v.p else None
        ctypes.WinDLL("ole32").PropVariantClear(ctypes.byref(v))
        return s
    finally:
        _metodo(p, 2)(p)


def por_props(hwnd, valores):
    """valores = [(pid, texto ou None)] na ordem; o ID vai por ultimo (e ele que faz a barra se reorganizar)."""
    p = _loja(hwnd)
    if not p:
        return False
    try:
        por = _metodo(p, 6, ctypes.POINTER(PKEY), ctypes.POINTER(PROPVAR))
        ok = True
        for pid, s in valores:
            b = ctypes.create_unicode_buffer(s) if s is not None else None
            v = PROPVAR(31 if s is not None else 0)
            v.p = ctypes.addressof(b) if b is not None else None
            ok = por(p, ctypes.byref(PKEY(FMT_APP, pid)), ctypes.byref(v)) == 0 and ok
        _metodo(p, 7)(p)                       # Commit (para janela nao precisa, mas nao custa)
        return ok
    finally:
        _metodo(p, 2)(p)


def icone_bytes(n, lado=32):
    """Arquivo .ico 32x32: quadrado da cor do time com o numero em branco."""
    r, g, b = CORES[(n - 1) % len(CORES)]
    px = [[(r, g, b, 255)] * lado for _ in range(lado)]
    for y in range(lado):
        for x in range(lado):
            cx, cy = min(x, lado - 1 - x), min(y, lado - 1 - y)
            if cx + cy < 4:
                px[y][x] = (0, 0, 0, 0)                       # cantos
            elif cx < 2 or cy < 2 or cx + cy < 6:
                px[y][x] = (240, 200, 90, 255)                # borda dourada (a do jogo)
    txt = str(n)[-2:]
    e = 5 if len(txt) == 1 else 3
    larg = (len(txt) * 4 - 1) * e
    x0, y0 = (lado - larg) // 2, (lado - 5 * e) // 2
    for i, ch in enumerate(txt):
        for ly, bits in enumerate(_D5[ch]):
            for lx in range(3):
                if bits >> (2 - lx) & 1:
                    for yy in range(e):
                        for xx in range(e):
                            px[y0 + ly * e + yy][x0 + (i * 4 + lx) * e + xx] = (255, 255, 255, 255)
    cor = b"".join(struct.pack("<BBBB", c[2], c[1], c[0], c[3]) for l in reversed(px) for c in l)
    masc = bytes(lado * lado // 8)
    dib = struct.pack("<IiiHHIIiiII", 40, lado, lado * 2, 1, 32, 0, len(cor) + len(masc), 0, 0, 0, 0) + cor + masc
    return struct.pack("<HHH", 0, 1, 1) + struct.pack("<BBBBHHII", lado, lado, 0, 0, 1, 32, len(dib), 22) + dib


class Barra:
    """Janelas marcadas pelo WBOT.bat. por(hwnd, n, nome) a cada passada: so mexe no que mudou."""

    def __init__(self, ui):
        self.ui = ui
        self.icones = {}
        self.feitas = {}          # hwnd -> [n, nome, titulo original, icones antigos]

    def icone(self, n):
        if n not in self.icones:
            arq = os.path.join(self.ui, "wbot_time_%d.ico" % n)
            b = icone_bytes(n)
            try:
                if not os.path.exists(arq) or open(arq, "rb").read() != b:
                    with open(arq, "wb") as f:
                        f.write(b)
                self.icones[n] = (u32.LoadImageW(None, arq, 1, 32, 32, 0x10), arq)
            except OSError:
                self.icones[n] = (None, None)
        return self.icones[n]

    @staticmethod
    def titulo(hwnd):
        b = ctypes.create_unicode_buffer(256)
        u32.GetWindowTextW(hwnd, b, 256)
        return b.value

    @staticmethod
    def titulo_novo(original, n, nome):
        """O 1o campo vira o personagem e o time; o resto (mundo, versao) fica."""
        c = original.split("|")
        return " | ".join(["%s%s%d" % (nome or "?", MARCA, n)] + [x.strip() for x in c[1:]])

    def por(self, hwnd, n, nome):
        F = self.feitas.get(hwnd)
        t = self.titulo(hwnd)
        original = t if MARCA not in t else " | ".join(["Talisman Online"] + [x.strip() for x in t.split("|")[1:]])
        if F is None or F[0] != n:
            hic, arq = self.icone(n)
            v = [(P_CMD, 'explorer.exe "%s"' % os.path.dirname(self.ui)), (P_NOME, "Talisman - TEAM %d" % n)]
            if arq:
                v.append((P_ICONE, arq + ",0"))
            if not por_props(hwnd, v + [(P_ID, APP + str(n))]):
                return False
            ant = F[3] if F else self._trocar_icone(hwnd, hic)
            if F:
                self._trocar_icone(hwnd, hic)
            self.feitas[hwnd] = F = [n, None, F[2] if F else original, ant]
        if MARCA not in t:                      # o jogo escreveu o titulo de novo (mudou de mundo)
            F[2] = t
        novo = self.titulo_novo(F[2], n, nome)
        if t != novo:
            b = ctypes.create_unicode_buffer(novo)
            _msg(hwnd, WM_SETTEXT, 0, ctypes.addressof(b))
        F[1] = nome
        return True

    @staticmethod
    def _trocar_icone(hwnd, hic):
        ant = []
        for tipo in (1, 0):                     # grande, pequeno
            r = ctypes.c_size_t()
            u32.SendMessageTimeoutW(hwnd, WM_SETICON, tipo, hic or 0, SMTO_ABORTIFHUNG, 300, ctypes.byref(r))
            ant.append(r.value)
        return ant

    def tirar(self, hwnd):
        F = self.feitas.pop(hwnd, None)
        if not u32.IsWindow(hwnd):
            return
        if F is None:                           # marcada por um WBOT.bat que ja fechou
            t = self.titulo(hwnd)
            if MARCA not in t:
                return
            F = [0, None, " | ".join(["Talisman Online"] + [x.strip() for x in t.split("|")[1:]]), [0, 0]]
        por_props(hwnd, [(P_CMD, None), (P_NOME, None), (P_ICONE, None), (P_ID, None)])
        for tipo, hic in zip((1, 0), F[3]):
            _msg(hwnd, WM_SETICON, tipo, hic)
        b = ctypes.create_unicode_buffer(F[2])
        _msg(hwnd, WM_SETTEXT, 0, ctypes.addressof(b))
