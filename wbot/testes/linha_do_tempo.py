"""Linha do tempo de um time no simulador: posicao, montaria, alvo e estado de cada personagem a cada segundo.

Ferramenta de investigacao (nao e teste): foi assim que o loop "Sync: helping the leader" <-> "Fighting attackers
first" e o membro que ficava para tras foram achados. Mudar o mundo abaixo para reproduzir o caso do log do jogo.

    python ferramentas/wbot/testes/linha_do_tempo.py [segundos]
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sim  # noqa: E402
import cenarios  # noqa: E402

seg = float(sys.argv[1]) if len(sys.argv) > 1 else 120
w = sim.Mundo(2)
w.add_quest_matar(30900, "Catch the Burglars", 8001, "Cortege Cat Burglar", 1, 60, 0, 12)
w.add_grupo(10, 8001, "Cortege Cat Burglar", 1, 60, 0, raio=10)
chars = cenarios._time_quest(w, [12, 0], montar=True)   # lider + 2 membros (o 1o ja com o objetivo completo)
for k in range(int(seg / 0.2)):
    w.passo(0.2)
    if k % 5 == 0:
        linha = []
        for c in chars:
            linha.append("%s(%3.0f,%3.0f %s a%s %s)" % (c.nome[:2] + c.nome[-1], c.x, c.y, "M" if c.montado else "-",
                                                      c.alvo % 1000 if c.alvo else 0, (c.ultimo_estado or "")[:36]))
        print("%5.1f " % w.t + " | ".join(linha))
for c in chars:
    print(c.nome, "entregues", c.entregues, "erros", [cenarios.onde(e) for _, e in c.erros[:3]])
w.fechar()
