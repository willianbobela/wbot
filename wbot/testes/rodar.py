"""Roda todos os cenarios do simulador sobre o frm_wbot.lua montado. Codigo de saida 1 se algum falhar.

    python ferramentas/wbot/testes/rodar.py            # todos
    python ferramentas/wbot/testes/rodar.py follow     # so os cenarios cujo nome contem "follow"

Os cenarios nao dependem um do outro (cada mundo tem a sua pasta temporaria): rodam em WBOT_TESTES_PROC processos
(padrao 4; 1 = um depois do outro). A saida sai na ordem da lista.
"""
import multiprocessing
import os
import sys
import time
import traceback

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)
import cenarios  # noqa: E402


def leve():
    """prioridade baixa: 9 processos de teste faziam o WBOT.bat do usuario parar 6 s (29/12)"""
    if os.name == "nt":
        import ctypes
        k = ctypes.WinDLL("kernel32")
        k.GetCurrentProcess.restype = ctypes.c_void_p
        k.SetPriorityClass(ctypes.c_void_p(k.GetCurrentProcess()), 0x4000)      # abaixo do normal


def um(i):
    """roda o cenario i; devolve (ok, texto)"""
    f = cenarios.TODOS[i]
    t = time.time()
    try:
        r = f()
    except Exception as e:
        return False, "[ERRO] %s: %s\n%s" % (f.__name__, e, traceback.format_exc())
    return bool(r.ok), "\n".join(["[%s] %s (%.1fs)" % ("ok" if r.ok else "FALHOU", r.nome, time.time() - t)] +
                                 [str(l) for l in r.linhas])


def main(filtro=None):
    t0 = time.time()
    quais = [i for i, f in enumerate(cenarios.TODOS) if not filtro or filtro in f.__name__]
    if not quais:
        print("TESTES FALHARAM: nenhum cenario com \"%s\"" % filtro)
        return 1
    n = min(int(os.environ.get("WBOT_TESTES_PROC", "4")), len(quais))
    falhas = 0
    pool = multiprocessing.Pool(n, initializer=leve, maxtasksperchild=5) if n > 1 else None
    try:
        for ok, txt in (pool.imap(um, quais, 1) if pool else map(um, quais)):
            print(txt, flush=True)
            falhas += 0 if ok else 1
    finally:
        if pool:
            pool.terminate()
    print("%s: %d cenario(s) com falha de %d (%.0fs)" % ("TESTES FALHARAM" if falhas else "TESTES OK", falhas, len(quais),
                                                         time.time() - t0))
    return falhas


if __name__ == "__main__":
    sys.exit(1 if main(sys.argv[1] if len(sys.argv) > 1 else None) else 0)
