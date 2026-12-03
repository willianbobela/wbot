"""Roda todos os cenarios do simulador sobre o frm_wbot.lua montado. Codigo de saida 1 se algum falhar.

    python ferramentas/wbot/testes/rodar.py            # todos
    python ferramentas/wbot/testes/rodar.py follow     # so os cenarios cujo nome contem "follow"
"""
import os
import sys
import time

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)
import cenarios  # noqa: E402


def main(filtro=None):
    falhas = 0
    t0 = time.time()
    for f in cenarios.TODOS:
        if filtro and filtro not in f.__name__:
            continue
        t = time.time()
        try:
            r = f()
        except Exception as e:
            import traceback
            print("[ERRO] %s: %s" % (f.__name__, e))
            traceback.print_exc()
            falhas += 1
            continue
        print("[%s] %s (%.1fs)" % ("ok" if r.ok else "FALHOU", r.nome, time.time() - t))
        for l in r.linhas:
            print(l)
        if not r.ok:
            falhas += 1
    print("%s: %d cenario(s) com falha (%.0fs)" % ("TESTES FALHARAM" if falhas else "TESTES OK", falhas, time.time() - t0))
    return falhas


if __name__ == "__main__":
    sys.exit(1 if main(sys.argv[1] if len(sys.argv) > 1 else None) else 0)
