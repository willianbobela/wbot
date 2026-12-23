import glob
"""Cenarios de teste do WBOT (rodar.py roda todos). Cada cenario devolve (ok, [linhas do relatorio])."""
import math
import os
import shutil
import tempfile
import struct
import sys

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)
sys.path.insert(0, os.path.join(AQUI, ".."))
import sim     # noqa: E402
import build   # noqa: E402

_MAPA = None


def onde(msg):
    """Troca "frm_wbot.lua:N" por "modulo:linha" do src/."""
    global _MAPA
    import re
    if _MAPA is None:
        _MAPA = build.mapa_linhas()
    return re.sub(r"[^\s\"']*frm_wbot\.lua:(\d+)", lambda m: build.onde(int(m.group(1)), _MAPA), msg)


CAMPOS = {"ebRaio": "40", "ebSkills": "", "ebMonta": "W"}
CFG_MONTA = {"WBotMontar": "1", "WBotMonta": "W"}


class Relatorio:
    def __init__(self, nome):
        self.nome, self.linhas, self.ok = nome, [], True

    def checa(self, cond, texto):
        self.linhas.append(("  ok   " if cond else "  FALHA ") + texto)
        if not cond:
            self.ok = False

    def info(self, texto):
        self.linhas.append("       " + texto)


def erros_de(c):
    vistos = {}
    for t, e in c.erros:
        e = onde(e)
        vistos.setdefault(e, [t, 0])
        vistos[e][1] += 1
    return vistos


def checa_erros(r, chars):
    for c in chars:
        er = erros_de(c)
        r.checa(not er, "%s sem erro Lua (%d tipos)" % (c.nome, len(er)))
        for e, (t, n) in list(er.items())[:4]:
            r.info("    %s x%d (t=%s): %s" % (c.nome, n, t, e))


def vai_e_volta(c, janela=60.0):
    """Maior numero de trocas entre os MESMOS dois estados numa janela (loop A<->B)."""
    pior, par_pior = 0, None
    ests = []
    for t, e in c.estados:          # "Following X (12)" -> "(10)" e o mesmo estado
        e = _norm(e)
        if not ests or ests[-1][1] != e:
            ests.append((t, e))
    for i in range(len(ests)):
        t0 = ests[i][0]
        cont = {}
        for j in range(i + 1, len(ests)):
            if ests[j][0] - t0 > janela:
                break
            par = tuple(sorted((ests[j - 1][1], ests[j][1])))
            cont[par] = cont.get(par, 0) + 1
        for par, n in cont.items():
            if n > pior:
                pior, par_pior = n, par
    return pior, par_pior


def _norm(e):
    import re
    return re.sub(r"\d+", "N", e)


def frac_perto(a, b, raio, desde=0.0):
    n = ok = 0
    for sa, sb in zip(a.amostras, b.amostras):
        if sa[0] < desde:
            continue
        n += 1
        if math.hypot(sa[1] - sb[1], sa[2] - sb[2]) <= raio:
            ok += 1
    return ok / n if n else 0.0


# ---------------------------------------------------------------------------------------------------------------
def solo_caca():
    r = Relatorio("Caca sozinho")
    w = sim.Mundo(1)
    try:
        w.add_grupo(8, 7001, "Wild Wolf", 1, 20, 0, raio=10)
        c = w.add_char("Solo", campos=CAMPOS)
        c.carregar()
        c.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 150)
        r.checa(c.mortes >= 6, "matou %d (>= 6)" % c.mortes)
        r.checa(not c.morto, "vivo (HP %d)" % c.hp)
        d = math.hypot(c.x, c.y)
        r.checa(d <= 45, "ficou no raio do ponto do Start (%.0f <= 45)" % d)
        n, par = vai_e_volta(c)
        r.checa(n <= 30, "sem vai-e-volta de estado (%d trocas %s em 60 s)" % (n, par))
        log = "".join(open(p2, encoding="latin-1").read() for p2 in glob.glob(w.dir + "/wbot_follow_Solo*"))
        ver = str(c.L.eval("WBOT_VERSAO"))
        r.checa(log.count("LOAD WBOT v" + ver + " loaded") == 1, "versao no log ao carregar (1 linha LOAD WBOT v%s)" % ver)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def _time_quest(w, membros_feito, montar=False):
    """Lider + membros no modo Quest com a mesma quest de matar."""
    cfg = dict(CFG_MONTA) if montar else {}
    chars = []
    nomes = ["Lider"] + ["Membro%d" % (i + 1) for i in range(len(membros_feito))]
    for k, n in enumerate(nomes):
        c = w.add_char(n, x=-3 * k, y=2 * k, campos=CAMPOS, cfg=cfg)
        chars.append(c)
    w.formar_time("Lider", nomes)
    for c in chars:
        c.carregar()
    for k, c in enumerate(chars):
        c.dar_quest(30900, feito=0 if k == 0 else membros_feito[k - 1])
        c.lua("WBOT_QLigarDesligar()")
    return chars


def time_quest_objetivo_completo():
    """v1.190: membro com o objetivo ja completo ajuda o lider (sem loop de follow)."""
    r = Relatorio("Time no modo Quest: membro com objetivo completo ajuda o lider")
    w = sim.Mundo(2)
    try:
        w.add_quest_matar(30900, "Catch the Burglars", 8001, "Cortege Cat Burglar", 1, 60, 0, 12)
        w.add_grupo(10, 8001, "Cortege Cat Burglar", 1, 60, 0, raio=10)
        lider, m1, m2 = _time_quest(w, [12, 0])
        sim.rodar(w, 200)
        r.checa(30900 in lider.feitas, "lider completou e entregou a quest (%s)" % lider.entregues)
        r.checa(30900 in m2.feitas, "Membro2 completou e entregou (%s)" % m2.entregues)
        r.checa(30900 in m1.feitas, "Membro1 (ja completo) entregou (%s)" % m1.entregues)
        r.checa(m1.dano_feito > 0, "membro com objetivo completo ajudou (dano %d)" % m1.dano_feito)
        for m in (m1, m2):
            f = frac_perto(lider, m, 20, desde=40)
            r.checa(f >= 0.7, "%s perto do lider (<= 20) em %.0f%% do tempo" % (m.nome, f * 100))
            fim = frac_perto(lider, m, 15, desde=170)
            r.checa(fim >= 0.9, "%s junto do lider depois do fim (<= 15) em %.0f%%" % (m.nome, fim * 100))
            n, par = vai_e_volta(m)
            r.checa(n <= 30, "%s sem loop de estado (%d trocas %s em 60 s)" % (m.nome, n, par))
        for c in (lider, m1, m2):
            r.checa(c.alvos_aliados == 0, "%s nunca mirou aliado (%d)" % (c.nome, c.alvos_aliados))
        pulou = sum(1 for _, e in m1.estados if "(done)" in e or "only done mobs" in e)
        r.checa(pulou == 0, "membro nao pulou mob 'ja completo' (%d vezes)" % pulou)
        checa_erros(r, [lider, m1, m2])
    finally:
        w.fechar()
    return r


def time_quest_montaria():
    """v1.189: lider monta para ir longe; os membros montam junto e nao ficam para tras."""
    r = Relatorio("Time no modo Quest: montaria junto com o lider")
    w = sim.Mundo(3)
    try:
        w.add_quest_matar(30900, "Far Wolves", 7002, "Far Wolf", 1, 320, 40, 6)
        w.add_grupo(8, 7002, "Far Wolf", 1, 320, 40, raio=10)
        lider, m1, m2 = _time_quest(w, [0, 0], montar=True)
        sim.rodar(w, 200)
        for m in (m1, m2):
            # amostras em que o lider ANDAVA montado longe do ponto de partida (parado montado no fim nao conta)
            n = ok = 0
            ant = None
            for sl, sm in zip(lider.amostras, m.amostras):
                andou = ant is not None and math.hypot(sl[1] - ant[1], sl[2] - ant[2]) > 0.5
                ant = sl
                if sl[4] and andou and math.hypot(sl[1], sl[2]) > 40:
                    n += 1
                    ok += 1 if sm[4] else 0
            f = ok / n if n else 0.0
            r.checa(n > 0, "lider andou montado (%d amostras)" % n)
            r.checa(f >= 0.7, "%s montado junto com o lider em %.0f%% do caminho" % (m.nome, f * 100))
            fp = frac_perto(lider, m, 25, desde=20)
            r.checa(fp >= 0.7, "%s acompanhou o lider (<= 25) em %.0f%% do tempo" % (m.nome, fp * 100))
        r.checa(30900 in lider.feitas, "quest feita e entregue (%s)" % lider.entregues)
        checa_erros(r, [lider, m1, m2])
    finally:
        w.fechar()
    return r


def time_membros_pegam_quest_do_lider():
    """Pedido do usuario (21/11): so o lider pegou a task. Lider com a quest, membros sem: os membros vao ao NPC e pegam."""
    r = Relatorio("Time no modo Quest: membros pegam a quest do lider")
    w = sim.Mundo(8)
    try:
        w.add_quest_matar(30900, "Release the Fairy Animals", 8001, "Forest Tree Man", 1, 60, 0, 8,
                          npc_entrega=("Golden Macaque", 1, 20, 10))
        w.add_grupo(8, 8001, "Forest Tree Man", 1, 60, 0, raio=10)
        # quest longa que so o lider tem (os membros nao conseguem pegar: fora da tabela da rota)
        w.add_quest_matar(30901, "Endless Crocodiles", 8002, "Jungle Crocodile", 1, 60, -30, 500,
                          npc_entrega=("Old Hunter", 1, 0, -60))
        w.add_grupo(6, 8002, "Jungle Crocodile", 1, 60, -30, raio=8)
        nomes = ["Lider", "Membro1", "Membro2"]
        chars = [w.add_char(n, x=-3 * k, y=2 * k, campos=CAMPOS) for k, n in enumerate(nomes)]
        w.formar_time("Lider", nomes)
        npc = w.npcs[0]
        for c in chars:
            c.carregar()
            # a quest na tabela da rota (como as reais): quem da = o NPC do simulador
            c.lua("WBOT_QROTA[30900] = {20, 1, 99, 0, 4960, {}, %d, %d, {}}; WBOT_QROTA_NPC[%d] = {'%s', 1, %d, %d}"
                  % (npc["tipo"], npc["tipo"], npc["tipo"], npc["nome"], npc["x"], npc["y"]))
        chars[0].dar_quest(30900)
        chars[0].lua("WBOT_QLigarDesligar(true)")
        sim.rodar(w, 15)                 # o lider ja esta na quest quando os membros ligam
        for c in chars[1:]:
            c.lua("WBOT_QLigarDesligar(true)")
        sim.rodar(w, 200)
        for m in chars[1:]:
            pegou = m.aceitas or (30900 in m.feitas)
            r.checa(bool(pegou), "%s pegou a quest do lider (aceitas %s)" % (m.nome, m.aceitas))
            r.checa(30900 in m.feitas, "%s completou e entregou (%s)" % (m.nome, m.entregues))
        r.checa(30900 in chars[0].feitas, "lider completou e entregou (%s)" % chars[0].entregues)
        checa_erros(r, chars)
    finally:
        w.fechar()
    return r


def time_quest_aceita_sem_marcar():
    """v2.83 (print do usuario: a fada sem quest ficou em "Sync: with the leader" e nao pegou a 553 do lider): a Char10 tinha
    a 553 aceita sem marcar no painel e isso contava como "desmarcada pelo time" (v1.185): todos ignoravam. Agora so o
    desmarcar clicado no painel conta."""
    r = Relatorio("Time no modo Quest: quest aceita sem marcar nao e ignorada pelo time")
    w = sim.Mundo(9)
    try:
        giver = ("Novice Shan", 1, 20, 10)
        w.add_quest_matar(30920, "Drive Away the Apes", 8201, "Ape", 1, 60, 0, 4, npc_entrega=giver)
        w.add_quest_matar(30921, "Unchecked One", 8202, "Boar", 1, 60, -30, 4, npc_entrega=giver)
        w.add_grupo(6, 8201, "Ape", 1, 60, 0, raio=8)
        w.add_grupo(6, 8202, "Boar", 1, 60, -30, raio=8)
        nomes = ["Lider", "Fada", "Membro2"]
        chars = [w.add_char(n, x=-3 * k, y=2 * k, campos=CAMPOS) for k, n in enumerate(nomes)]
        w.formar_time("Lider", nomes)
        npc = w.npcs[0]
        for c in chars:
            c.carregar()
            for q in (30920, 30921):
                c.lua("WBOT_QROTA[%d] = {3, 1, 99, 0, 2155, {}, %d, %d, {}}" % (q, npc["tipo"], npc["tipo"]))
            c.lua("WBOT_QROTA_NPC[%d] = {'%s', 1, %d, %d}" % (npc["tipo"], npc["nome"], npc["x"], npc["y"]))
        chars[0].dar_quest(30920)
        chars[0].dar_quest(30921)
        m2 = chars[2]
        m2.dar_quest(30920)
        m2.dar_quest(30921)
        # Membro2: 30920 aceita fora do bot (sem marcar); 30921 desmarcada clicando no painel
        m2.lua("WBOT_QCarregarSel(); WBOT.qSel[30920] = nil; WBOT.qSel[30921] = nil; WBOT_QSalvarSel(); WBOT_SetCfg('WBotQDes', '30921')")
        for c in chars:   # como no jogo: Play da quest route; a fada liga depois (os arquivos do time ja gravados)
            c.lua("WBOT_SetCfg('WBotQRota', '1'); WBOT_SetCfg('WBotQPxO', '1')")
        for c in (chars[0], chars[2]):
            c.lua("WBOT_RotaPlay()")
        sim.rodar(w, 10)
        chars[1].lua("WBOT_RotaPlay()")
        sim.rodar(w, 90)
        fada = chars[1]
        qs = [q for _, q in fada.aceitas]
        r.checa(30920 in qs or 30920 in fada.feitas, "fada pegou a quest que a Membro2 so aceitou sem marcar (aceitas %s)" % fada.aceitas)
        r.checa(30921 not in qs, "fada nao pegou a que a Membro2 desmarcou clicando (aceitas %s)" % fada.aceitas)
        checa_erros(r, chars)
    finally:
        w.fechar()
    return r


def time_leitura_vazia_sem_vaivem():
    """v2.85 (log do usuario: quem segue o lider "fica indo e voltando"): o arquivo do lider e regravado a cada 0,5 s e a
    leitura no meio da gravacao vem vazia; o membro achava que o lider tinha parado e ia por um tick ao alvo da quest
    dele ("Going to <alvo>"), no seguinte voltava a seguir. Aqui 20% das leituras dos arquivos do time vem vazias."""
    r = Relatorio("Time no modo Quest: leitura vazia do arquivo do lider nao faz vai-e-volta")
    w = sim.Mundo(12)
    try:
        w.add_quest_matar(30970, "Kill Big", 8301, "Big Eidolon", 1, 160, 20, 3, npc_entrega=("Ming", 1, -100, 0))
        w.add_grupo(5, 8301, "Big Eidolon", 1, 160, 20, raio=8, hp=300)
        nomes = ["Lider", "M1"]
        chars = [w.add_char(n, x=-3 * k, y=2 * k, campos=CAMPOS) for k, n in enumerate(nomes)]
        w.formar_time("Lider", nomes)
        for c in chars:
            c.carregar()
            c.dar_quest(30970)
        # o membro le os arquivos do time e 1 em 5 leituras vem vazia (como no meio da gravacao do outro client)
        chars[1].lua("""
            local abrir = io.open
            local n = 0
            io.open = function(arq, modo)
                if (modo == nil or modo == "r") and (string.find(arq, "wbot_sync_") or string.find(arq, "wbot_luta_")
                        or string.find(arq, "wbot_qtem_")) then
                    n = n + 1
                    if math.mod(n, 5) == 0 then
                        return {read = function() return nil end, close = function() end}
                    end
                end
                return abrir(arq, modo)
            end""")
        chars[0].lua("WBOT_QLigarDesligar(true)")
        sim.rodar(w, 3)
        chars[1].lua("WBOT_QLigarDesligar(true)")
        sim.rodar(w, 60)
        sozinho = [e for _, e in chars[1].estados if e.startswith("Going to") and "Ming" not in e]
        r.checa(len(sozinho) == 0, "membro nao foi sozinho ao alvo enquanto seguia o lider (%d vezes)" % len(sozinho))
        segue = [e for _, e in chars[1].estados if e.startswith("Sync:")]
        r.checa(len(segue) > 0, "membro seguiu o lider (%d estados Sync)" % len(segue))
        checa_erros(r, chars)
    finally:
        w.fechar()
    return r


def time_lider_espera_terminar():
    """v2.86 (print do usuario: o lider terminou "The Test of Green Scarp" e foi entregar com a Char9 ainda 0/1): o lider
    so entrega/segue depois que todos com a mesma quest completaram o objetivo; o membro que falta faz o dele sozinho."""
    r = Relatorio("Time no modo Quest: lider espera todos terminarem a quest")
    w = sim.Mundo(86)
    try:
        w.add_quest_matar(30980, "Green Scarp Test", 8401, "Wild Boar", 1, 60, 0, 3, npc_entrega=("Iron Arms Lee", 1, -40, 0))
        w.add_grupo(6, 8401, "Wild Boar", 1, 60, 0, raio=8, hp=600)
        nomes = ["Lider", "M1"]   # os dois perto do NPC de entrega, longe dos mobs
        chars = [w.add_char(n, x=-30 - 3 * k, y=2 * k, campos=CAMPOS) for k, n in enumerate(nomes)]
        w.formar_time("Lider", nomes)
        for c in chars:
            c.carregar()
        chars[0].dar_quest(30980, feito=3)   # o lider ja completou
        chars[1].dar_quest(30980)            # o membro ainda 0/3
        for c in chars:
            c.lua("WBOT_QLigarDesligar(true)")
        lider, m = chars[0], chars[1]
        completo = None   # quando o membro completou o objetivo
        for _ in range(150):
            sim.rodar(w, 1)
            if completo is None and (m.quests.get(30980, {}).get("feito", 0) >= 3 or 30980 in m.feitas):
                completo = w.t
        te = {q: tt for tt, q in lider.entregues}
        r.checa(30980 in m.feitas, "membro completou e entregou (%s)" % m.entregues)
        r.checa(30980 in te, "lider entregou (%s)" % lider.entregues)
        log = "".join(open(p, encoding="latin-1").read() for p in glob.glob(w.dir + "/wbot_follow_Lider*"))
        r.checa("waiting M1 to finish quest" in log, "lider esperou o M1 terminar (log)")
        r.checa(30980 in te and completo is not None and te[30980] >= completo,
                "lider so entregou depois do membro completar (lider t=%s, membro completo t=%s)" % (te.get(30980), completo))
        checa_erros(r, chars)
    finally:
        w.fechar()
    return r


def quest_objetivos():
    """v2.134 (pedido do usuario): secao QUEST OBJECTIVES no painel Quest. Os tipos que o bot faz vem marcados, o de item no
    chao (em testes) desmarcado e da para marcar, e os que o bot nao faz (escolta, captura, sneak) nao deixam marcar.
    Quest com tipo desmarcado fica fora."""
    r = Relatorio("Quest: tipos de objetivo (QUEST OBJECTIVES)")
    w = sim.Mundo(134)
    try:
        c = w.add_char("Quester", campos=CAMPOS)
        c.carregar()
        c.lua("""
            WBOT_QCOLETA = {[9001] = {{5025, "Chest", 1, {0, 0}, 1}}}
            WBOT_QRELAC = {[9002] = 2, [9003] = 3, [9004] = 5, [9005] = 4}
            WBOT_QDUELO = {[9006] = {{3104, "Nanmu Guard", 1, 0, 0}}}
            WBOT_QMOBS = {[9007] = {{101, "Little Rabbit"}}}
            WBOT_QDADOS = {[9008] = {i = {{414, "Wolf Tail", 15, 350, "Timber Wild Wolf", 1, 0, 0, 0}}}}
            function SIM_B(id) local b, n = WBOT_QObjBloqueado(id); return (b or "-") .. "|" .. tostring(n) end
            SIM_CB = {}
            function SIM_CLICA(k, marcar)
                local cb = {v = marcar, SetChecked = function(self, x) self.v = x end, getChecked = function(self) return self.v end}
                WBOT_QObjClique(cb, k); SIM_CB[k] = cb.v
            end
        """)
        b = lambda q: str(c.L.eval("SIM_B(%d)" % q))
        r.checa(b(9007) == "-|nil" and b(9008) == "-|nil" and b(9006) == "-|nil",
                "kill, drop e duelo liberados por padrao (%s %s %s)" % (b(9007), b(9008), b(9006)))
        r.checa(b(9001).startswith("Pick up ground objects|"), "item no chao fora por padrao (%s)" % b(9001))
        r.checa(b(9002) == "Escort / protect|true" and b(9003).startswith("Capture") and b(9004).startswith("Sneak"),
                "escolta, captura e sneak: o bot nao faz (%s, %s, %s)" % (b(9002), b(9003), b(9004)))
        r.checa(b(9005).startswith("Duel (no NPC data)"), "duelo sem dados do NPC fica fora (%s)" % b(9005))
        c.lua('SIM_CLICA("escolta", true)')
        r.checa(str(c.L.eval("tostring(SIM_CB.escolta)")) == "false" and b(9002).startswith("Escort"),
                "nao deixa marcar escolta")
        c.lua('SIM_CLICA("chao", true)')
        r.checa(b(9001) == "-|nil", "item no chao marcado = liberado (%s)" % b(9001))
        c.lua('SIM_CLICA("kill", false)')
        r.checa(b(9007).startswith("Kill monsters|"), "kill desmarcado = quest de matar fora (%s)" % b(9007))
        r.checa(str(c.L.eval("tostring(WBOT_QProxTipoOk(9007, ''))")) == "false", "a rota nao pega quest de tipo desmarcado")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def time_espera_vence_com_intervalos():
    """v2.133 (log do Char25: 1h10 em "Team: waiting Char28 to finish quest 112"): um intervalo de mais de 10 s sem conferir
    (luta, entrega, morte) recomecava a conta dos 300 s e o lider esperava para sempre um membro (em Follow) que nunca
    termina o objetivo. Agora a espera vence em 300 s somados e so recomeca depois de 30 min sem conferir."""
    r = Relatorio("Time no modo Quest: espera pelo membro vence mesmo com intervalos")
    w = sim.Mundo(133)
    try:
        c = w.add_char("Lider", campos=CAMPOS)
        c.carregar()
        c.lua("""
            WBOT_QLista = function() return {{112}} end
            uiTaskCanFinishTask = function(q) return q == 112 end
            WBOT_TimeDesligadas = function() return {} end
            WBOT_SyncLer = function() return {} end
            WBOT_QTemLer = function() return {tem = {[112] = true}, pronta = {}, feita = {}, nao = {}} end
            WBOT.qEntregueAgora = {}
            SIM_ESP = {}
            local t = 1000
            for i = 1, 60 do
                local quem = WBOT_QFimFalta(t, {{nome = "Char28"}})
                table.insert(SIM_ESP, quem and 1 or 0)
                t = t + 15   -- confere a cada 15 s (mais que os 10 s antigos)
            end
            SIM_ESP_FIM = WBOT_QFimFalta(t + 1900, {{nome = "Char28"}}) and 1 or 0
        """)
        esp = [int(c.L.eval("SIM_ESP[%d]" % (i + 1))) for i in range(60)]
        ultimo = max([i for i, v in enumerate(esp) if v == 1] or [-1])
        r.checa(esp[0] == 1, "no comeco espera o membro")
        r.checa(0 <= ultimo <= 20, "para de esperar depois de ~300 s (ultima espera na conferencia %d de 60, a cada 15 s)" % (ultimo + 1))
        r.checa(sum(esp[25:]) == 0, "nao volta a esperar enquanto continua conferindo")
        r.checa(int(c.L.eval("SIM_ESP_FIM")) == 1, "depois de 30 min sem conferir, espera de novo")
        log = "".join(open(p2, encoding="latin-1").read() for p2 in glob.glob(w.dir + "/wbot_follow_Lider*"))
        r.checa("gave up waiting Char28 to finish quest 112" in log, "log da desistencia")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def time_membro_pega_teleporte():
    """v2.87 (log: o lider Char11 pegou a Transport Fay 53->13 de Green Scarp a Sky Village e os membros andaram 630 atras
    dele): na mesma cena, longe do lider, o membro usa as estacoes de teleporte como o lider."""
    r = Relatorio("Time no modo Quest: membro pega o teleporte atras do lider")
    w = sim.Mundo(87)
    try:
        w.add_estacao(53, 2067, "Transport Fay", 1, 8, 0)
        w.add_estacao(13, 2068, "Sky Fay", 1, 900, 0)
        w.add_linha(53, 13)
        w.add_linha(13, 53)
        w.add_quest_matar(30987, "Far Quest", 8501, "Sky Wolf", 1, 930, 0, 3, npc_entrega=("Sky Elder", 1, 910, 10))
        w.add_grupo(6, 8501, "Sky Wolf", 1, 930, 0, raio=8, hp=300)
        nomes = ["Lider", "M1", "M2"]
        chars = [w.add_char(n, x=-3 * k, y=2 * k, campos=CAMPOS) for k, n in enumerate(nomes)]
        w.formar_time("Lider", nomes)
        for c in chars:
            c.carregar()
            c.lua(w.lua_estacoes())
            c.dar_quest(30987)
            c.lua("WBOT_QLigarDesligar(true)")
        sim.rodar(w, 60)
        quem = [n for _, n, de, para in w.teleportes]
        r.checa("Lider" in quem, "lider pegou o teleporte (%s)" % w.teleportes)
        for m in chars[1:]:
            r.checa(m.nome in quem, "%s pegou o teleporte tambem (%s)" % (m.nome, w.teleportes))
            r.checa(m.x > 800, "%s chegou perto do lider em 60 s (x=%d)" % (m.nome, m.x))
        checa_erros(r, chars)
    finally:
        w.fechar()
    return r


def time_membro_so_quests_do_lider():
    """v2.88 (print do usuario: a Char9, membro, foi pegar a quest 11 do lider e pegou junto a 25 do Hunter Zhang pelo lote
    da rota; e depois de entregar pegou a 560 sozinha): membro so pega as quests do lider."""
    r = Relatorio("Time no modo Quest: membro so pega as quests do lider")
    w = sim.Mundo(88)
    try:
        giver = ("Villager", 1, 20, 0)
        w.add_quest_matar(30991, "Leader Quest", 8601, "Grey Wolf", 1, 90, 0, 3, npc_entrega=giver)
        w.add_quest_matar(30992, "Other Route Quest", 8602, "Black Wolf", 1, 100, 20, 3, npc_entrega=giver)
        w.add_quest_matar(30993, "Once Extra", 8603, "Red Wolf", 1, 70, -20, 3, npc_entrega=giver)
        for tp, nm, x, y in ((8601, "Grey Wolf", 90, 0), (8602, "Black Wolf", 100, 20), (8603, "Red Wolf", 70, -20)):
            w.add_grupo(4, tp, nm, 1, x, y, raio=5, hp=120)
        nomes = ["Lider", "M1"]
        chars = [w.add_char(n, x=-3 * k, y=2 * k, campos=CAMPOS) for k, n in enumerate(nomes)]
        w.formar_time("Lider", nomes)
        npc = w.npcs[0]
        for c in chars:
            c.carregar()
            c.lua("WBOT_QROTA = {}")
            for q, xp in ((30991, 9000), (30992, 8000), (30993, 7000)):
                c.lua("WBOT_QROTA[%d] = {20, 1, 99, 0, %d, {}, %d, %d, {1, 90, 0, 3}}" % (q, xp, npc["tipo"], npc["tipo"]))
            c.lua("WBOT_QROTA_NPC[%d] = {'%s', 1, %d, %d}" % (npc["tipo"], npc["nome"], npc["x"], npc["y"]))
            c.lua("WBOT_QUNICA = {[30993] = 1}")
            c.lua("WBOT_SetCfg('WBotQRota', '1'); WBOT_SetCfg('WBotQPxO', '1'); WBOT_SetCfg('WBotQProx', '1')")
        chars[0].dar_quest(30991)              # o lider ja tem a quest dele
        chars[0].lua("WBOT_QLigarDesligar(true)")
        sim.rodar(w, 2)
        chars[1].lua("WBOT_RotaPlay()")
        sim.rodar(w, 40)
        m = chars[1]
        qs = [q for _, q in m.aceitas]
        r.checa(30991 in qs, "membro pegou a quest do lider (%s)" % m.aceitas)
        r.checa(30992 not in qs and 30993 not in qs, "membro nao pegou quest que o lider nao tem (%s)" % m.aceitas)
        checa_erros(r, chars)
    finally:
        w.fechar()
    return r


def time_membro_entrega_com_lider():
    """v2.91 (log: com "Do all first, then deliver" o lider deixou a quest pronta para depois e foi a outra; os membros perto
    do NPC entregaram na hora): o membro so entrega junto com o lider (ou depois que ele ja entregou)."""
    r = Relatorio("Time no modo Quest: membro so entrega junto com o lider")
    w = sim.Mundo(91)
    try:
        zhang = ("Hunter Zhang", 1, 10, 0)
        w.add_quest_matar(30931, "Ready Quest", 8801, "Grey Wolf", 1, 40, 0, 3, npc_entrega=zhang)
        w.add_quest_matar(30932, "Far Quest", 8802, "Snake", 1, 150, 0, 3, npc_entrega=zhang)
        w.add_grupo(4, 8802, "Snake", 1, 150, 0, raio=5, hp=200)
        nomes = ["Lider", "M1"]
        chars = [w.add_char(n, x=12 - 3 * k, y=2 * k, campos=CAMPOS) for k, n in enumerate(nomes)]
        w.formar_time("Lider", nomes)
        for c in chars:
            c.carregar()
            c.dar_quest(30931, feito=3)
            c.dar_quest(30932)
            c.lua("WBOT_SetCfg('WBotQTodas', '1')")   # Do all first, then deliver
        for c in chars:
            c.lua("WBOT_QLigarDesligar(true)")
        sim.rodar(w, 120)
        lider, m = chars[0], chars[1]
        te = {q: tt for tt, q in lider.entregues}
        tm = {q: tt for tt, q in m.entregues}
        r.checa(30931 in te, "lider entregou a pronta (%s)" % lider.entregues)
        r.checa(30931 not in tm or (30931 in te and tm[30931] >= te[30931] - 5),
                "membro nao entregou antes do lider (lider %s, membro %s)" % (te.get(30931), tm.get(30931)))
        checa_erros(r, chars)
    finally:
        w.fechar()
    return r


def quest_hp_minimo():
    """v2.124 (print do usuario: Char64 com 12% de HP lutando na quest): "Attack target if HP % >=" valia so na rota
    da cave. No modo Quest, com o HP abaixo da %, fica parado esperando o HP subir; com o HP de volta, segue."""
    r = Relatorio("Quest: espera o HP minimo antes de atacar")
    w = sim.Mundo(124)
    try:
        w.add_quest_matar(31241, "Wolf Tail", 8241, "Timber Wolf", 1, 80, 0, 2, npc_entrega=("Hunter", 1, 0, 0))
        w.add_grupo(4, 8241, "Timber Wolf", 1, 80, 0, raio=6, hp=100)
        c = w.add_char("Baixo", x=5, y=0, campos=CAMPOS, hp=1000, dano=100,
                       cfg={"WBotCvHpOn": "1", "WBotCvHp": "60"})
        c.carregar()
        c.hp = 300
        c.dar_quest(31241)
        if os.environ.get("SEM_V2124"):
            c.lua("WBOT_QHpEspera = function() return false end")
        c.lua("WBOT_QLigarDesligar(true)")
        sim.rodar(w, 20)
        r.checa(abs(c.x - 5) < 3 and not c.alvo, "HP 30%%: nao saiu para a quest nem pegou alvo (x=%.1f alvo=%s)" % (c.x, c.alvo))
        est = c.L.eval("WBOT.estadoTexto or ''")
        r.checa("Waiting HP" in str(est), "status avisa a espera (%s)" % est)
        c.hp = 1000
        sim.rodar(w, 90)
        r.checa(31241 in [q for _, q in c.entregues] or c.L.eval("uiTaskCanFinishTask and uiTaskCanFinishTask(31241)"),
                "HP de volta: fez a quest (entregues %s)" % c.entregues)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def quest_boss_disputado_pula():
    """v2.91 (log: Elite Wolf King com muita gente batendo; o bot nao matava e nao saia): quest de boss sem progresso por
    WBOT_Q_SEM_PROGRESSO_BOSS s fica de lado, mesmo sendo a unica marcada."""
    r = Relatorio("Quest de boss que nao se consegue matar e posta de lado")
    w = sim.Mundo(92)
    try:
        w.add_quest_matar(30941, "The Power of Wolf King", 8901, "Elite Wolf King", 1, 60, 0, 1,
                          npc_entrega=("Villager", 1, 0, 0))
        w.add_grupo(1, 8901, "Elite Wolf King", 1, 60, 0, raio=1, hp=10 ** 9)   # nunca morre (outros jogadores)
        c = w.add_char("Solo", x=50, y=0, campos=CAMPOS, hp=10 ** 7)
        c.carregar()
        c.dar_quest(30941)
        c.lua("WBOT_Q_MOB_PONTO = {}")           # v2.106: o ponto fixo real (413,626) nao vale aqui
        c.lua("WBOT_QLigarDesligar(true)")
        sim.rodar(w, 260)
        log = "".join(open(p2, encoding="latin-1").read() for p2 in glob.glob(w.dir + "/wbot_follow_Solo*"))
        r.checa("set aside: boss" in log, "quest de boss posta de lado (log)")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def time_espera_membro_lento():
    """v2.93 (log 16:17-16:24): a fada lenta ficou para tras; o lider so esperava 40 s, entregou a 36 e pegou a 37; ela
    tentou pegar a 37 antes de entregar a 36 ("not offered") e o lider foi embora."""
    r = Relatorio("Time no modo Quest: lider espera o membro lento entregar e pegar a proxima")
    w = sim.Mundo(95)
    try:
        lee = ("Outgoing Apothecary", 1, 0, 0)
        w.add_quest_matar(30971, "First", 8971, "Ghost", 1, 0, 600, 3, npc_entrega=lee)
        w.add_quest_matar(30972, "Second", 8972, "Panda Wolf", 1, 200, 0, 3, npc_entrega=lee)
        w.quests[30972]["pre"] = 30971          # o NPC so oferece a 2a depois de entregar a 1a
        w.add_grupo(8, 8972, "Panda Wolf", 1, 200, 0, raio=8, hp=120)
        lider = w.add_char("Lider", x=-8, y=0, campos=CAMPOS, hp=90000, dano=100)
        m = w.add_char("Fada", x=-240, y=0, campos=CAMPOS, hp=90000, dano=100)
        m.vel = 2.0                             # 240 / 2 = 120 s de caminhada
        w.formar_time("Lider", ["Lider", "Fada"])
        npc = w.npcs[0]
        for c in (lider, m):
            c.carregar()
            c.lua("WBOT_QROTA = {}; WBOT_QROTA[30972] = {20, 1, 99, 0, 9000, {}, %d, %d, {1, 200, 0, 3}}" % (npc["tipo"], npc["tipo"]))
            c.lua("WBOT_QROTA_NPC = {}; WBOT_QROTA_NPC[%d] = {'%s', 1, 0, 0}" % (npc["tipo"], npc["nome"]))
            c.lua("WBOT_SetCfg('WBotQRota', '1'); WBOT_SetCfg('WBotQPxO', '1'); WBOT_SetCfg('WBotQProx', '1')")
            c.dar_quest(30971, feito=3)
            c.lua("WBOT_QLigarDesligar(true)")
        sim.rodar(w, 520)
        ent = {q: t for t, q in m.entregues}
        ac = {q: t for t, q in m.aceitas}
        entl = {q: t for t, q in lider.entregues}
        saiu = next((s[0] for s in lider.amostras if s[1] > 60), None)
        r.checa(30971 in ent, "fada entregou a 1a (%s)" % m.entregues)
        r.checa(30972 in ac and ac[30972] > ent.get(30971, 1e9), "fada pegou a 2a depois (%s)" % m.aceitas)
        r.checa(saiu is not None and 30972 in ac and saiu >= ac[30972] - 1, "lider so saiu (t=%s) depois da fada pegar (t=%s)" % (saiu, ac.get(30972)))
        r.checa(30972 in entl and 30972 in ent, "os dois entregaram a 2a (lider %s, fada %s)" % (entl, ent))
        log = "".join(open(p2, encoding="latin-1").read() for p2 in glob.glob(w.dir + "/wbot_follow_Fada*"))
        r.checa("not offered" not in log, "fada nao tentou pegar a 2a antes de entregar")
        checa_erros(r, [lider, m])
    finally:
        w.fechar()
    return r


def time_lider_entregou_membro_incompleto():
    """v2.93: o lider acabou de entregar e o membro ainda nao completou: o lider espera e o membro faz a parte dele."""
    r = Relatorio("Time no modo Quest: lider ja entregou, espera quem falta completar")
    w = sim.Mundo(96)
    try:
        lee = ("Lee", 1, 0, 0)
        w.add_quest_matar(30974, "Late", 8974, "Boar", 1, 60, 0, 3, npc_entrega=lee)
        w.add_quest_matar(30975, "Next", 8975, "Wolf", 1, -300, 0, 3, npc_entrega=lee)
        w.add_grupo(6, 8974, "Boar", 1, 60, 0, raio=8, hp=300)
        w.add_grupo(6, 8975, "Wolf", 1, -300, 0, raio=8, hp=120)
        lider = w.add_char("Lider", x=-5, y=0, campos=CAMPOS, hp=90000, dano=100)
        m = w.add_char("M1", x=-8, y=2, campos=CAMPOS, hp=90000, dano=100)
        w.formar_time("Lider", ["Lider", "M1"])
        for c in (lider, m):
            c.carregar()
            c.dar_quest(30975)
        lider.dar_quest(30974, feito=3)
        lider.lua("WBOT_QLigarDesligar(true)")      # entrega antes de o membro ligar
        for _ in range(60):
            sim.rodar(w, 0.5)
            if 30974 in lider.feitas:
                break
        m.dar_quest(30974)
        m.lua("WBOT_QLigarDesligar(true)")
        sim.rodar(w, 260)
        ent = {q: t for t, q in m.entregues}
        saiu = next((s[0] for s in lider.amostras if s[1] < -120), None)
        r.checa(30974 in lider.feitas and 30974 in ent, "membro completou e entregou (%s)" % m.entregues)
        r.checa(30974 in ent and (saiu is None or saiu >= ent[30974] - 1), "lider esperou (saiu t=%s, membro t=%s)" % (saiu, ent.get(30974)))
        r.checa(30975 in lider.feitas and 30975 in m.feitas, "depois fizeram a proxima juntos")
        checa_erros(r, [lider, m])
    finally:
        w.fechar()
    return r


def encantar_item_sumido():
    """v2.93 (log: "Enhance: item not found" a cada 2 min, 5 s parado cada vez): para de tentar."""
    r = Relatorio("Encantar: item nao encontrado para de tentar")
    w = sim.Mundo(97)
    try:
        c = w.add_char("Enc", campos=CAMPOS)
        c.carregar()
        c.lua("WBOT_SetCfg('WBotEnc', '1'); WBOT_SetCfg('WBotEncCheia', '1'); WBOT_SetCfg('WBotEncOid', '77'); WBOT_SetCfg('WBotEncCls', '5')")
        c.lua("local o = uiGetMyInfo; uiGetMyInfo = function(k) if k == 'Np' then return 10, 10 end; return o(k) end; "
              "uiItemUpdate_GetItemInfo = function() return nil end; "
              "local a = WBOT_EncAviso; SIM_NAO = 0; WBOT_EncAviso = function(t) if string.find(t, 'nothing to enhance') then SIM_NAO = SIM_NAO + 1 end; return a(t) end")
        sim.rodar(w, 500)
        r.checa(int(c.L.eval("SIM_NAO")) == 1, "avisou uma vez so (%s)" % c.L.eval("SIM_NAO"))
        antes = int(c.L.eval("SIM_NAO"))
        c.lua("WBOT_SetCfg('WBotEncOid', '78')")
        sim.rodar(w, 150)
        r.checa(int(c.L.eval("SIM_NAO")) == antes + 1, "item novo na caixa = tenta de novo (%s)" % c.L.eval("SIM_NAO"))
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def time_lider_espera_quests():
    """v2.70 (pedido do usuario: "todos os players devem pegar as mesmas quests, o lider nao esta esperando"): o lider
    acabou de pegar 2 quests no NPC; os membros pegam as DUAS e o lider so sai de perto do NPC depois disso."""
    r = Relatorio("Time no modo Quest: lider espera o time pegar as mesmas quests")
    w = sim.Mundo(31)
    try:
        giver = ("Village Elder", 1, 10, 0)
        w.add_quest_matar(30910, "Wolves A", 8101, "Grey Wolf", 1, 130, 0, 3, npc_entrega=giver)
        w.add_quest_matar(30911, "Wolves B", 8102, "Black Wolf", 1, 130, 20, 3, npc_entrega=giver)
        w.add_grupo(5, 8101, "Grey Wolf", 1, 130, 0, raio=6)
        w.add_grupo(5, 8102, "Black Wolf", 1, 130, 20, raio=6)
        nomes = ["Lider", "Membro1", "Membro2"]
        chars = [w.add_char(n, x=8 - 3 * k, y=2 * k, campos=CAMPOS) for k, n in enumerate(nomes)]
        w.formar_time("Lider", nomes)
        npc = w.npcs[0]
        for c in chars:
            c.carregar()
            for q in (30910, 30911):
                c.lua("WBOT_QROTA[%d] = {20, 1, 99, 0, 4960, {}, %d, %d, {}}" % (q, npc["tipo"], npc["tipo"]))
            c.lua("WBOT_QROTA_NPC[%d] = {'%s', 1, %d, %d}" % (npc["tipo"], npc["nome"], npc["x"], npc["y"]))
        chars[0].dar_quest(30910)
        chars[0].dar_quest(30911)
        for c in chars[1:]:
            c.lua("WBOT_QLigarDesligar(true)")
        sim.rodar(w, 2)
        chars[0].lua("WBOT_QLigarDesligar(true)")
        sim.rodar(w, 260)
        tudo = None   # quando os 2 membros tinham as 2 quests
        for m in chars[1:]:
            qs = {q: t for t, q in m.aceitas}
            r.checa(30910 in qs and 30911 in qs, "%s pegou as 2 quests do lider (aceitas %s)" % (m.nome, m.aceitas))
            if 30910 in qs and 30911 in qs:
                t = max(qs[30910], qs[30911])
                tudo = t if tudo is None else max(tudo, t)
        saiu = None
        for s in chars[0].amostras:
            if math.hypot(s[1] - 8, s[2]) > 20:
                saiu = s[0]
                break
        esperou = sum(1 for _, e in chars[0].estados if "to take quest" in e)
        r.checa(esperou > 0, "lider mostrou 'waiting X to take quest' (%d vezes)" % esperou)
        r.checa(saiu is not None and tudo is not None and saiu >= tudo - 1,
                "lider so saiu do NPC (t=%s) depois do time pegar tudo (t=%s)" % (saiu, tudo))
        for c in chars:
            r.checa(30910 in c.feitas and 30911 in c.feitas, "%s fez e entregou as 2 (%s)" % (c.nome, c.entregues))
        checa_erros(r, chars)
    finally:
        w.fechar()
    return r


def conjunto_protegido():
    """v2.204 (relato de jogador por audio: bot configurado para apagar/vender roupa do nivel 40 apagou a armadura do
    conjunto roxo de 40, que o jogo informa como cor branca/verde/azul): peca de conjunto (itemsuit.csv) nunca e
    apagada (tabela Keep nem grade) nem vendida; a roupa comum da mesma linha/cor continua saindo."""
    r = Relatorio("Peca de conjunto (roxa) nunca e apagada nem vendida")
    w = sim.Mundo(43)
    try:
        c = w.add_char("Conj", campos=CAMPOS)
        c.carregar()
        c.lua("""
WBOT_CONJ_N = {[9001] = 50}; WBOT_CONJ_O = WBOT_CONJ_N; WBOT_VENDE_N = nil; WBOT_VENDE_O = nil
SIM_BOLSA = {[1] = {500, 7001}}
SIM_APAGADOS = {}
function uiItemGetItemBagCount() return 1 end
function uiItemGetItemBagInfoByIndex(b) return 1, 5 end
function uiItemGetItemInfoByCoord(b, l, c2) local v = SIM_BOLSA[c2 + 1]; if v then return v[1], v[2] end return nil end
function uiItemGetItemClassInfoByTableIndex(c2) return {Name = 'Item ' .. c2, Type = 3} end
function uiItemGetBagItemInfoByObjectId(id) return {Color = 2} end
function uiItemDeleteItem(id) table.insert(SIM_APAGADOS, id) end
WBOT_SetCfg('WBotEqK', 'v,w12')
WBOT_Eq_Carregar()
WBOT_SetCfg('WBotLoot', '1'); WBOT_LootCarregar()
""")
        sim.rodar(w, 4)
        c.lua("SIM_BOLSA[2] = {601, 9001}; SIM_EVENTO('bag_item_added', {0, 0, 0, 1})")   # armadura do conjunto (azul)
        c.lua("SIM_BOLSA[3] = {602, 7003}; SIM_EVENTO('bag_item_added', {0, 0, 0, 2})")   # armadura comum azul
        ap = c.L.eval("table.concat(SIM_APAGADOS, ',')")
        r.checa(ap == "602", "tabela Keep: so a armadura comum foi apagada, a do conjunto ficou (apagados: %s)" % ap)
        c.lua("WBOT_BLOQ = {9001}; SIM_APAGADOS = {}; SIM_BOLSA[4] = {603, 9001}; SIM_EVENTO('bag_item_added', {0, 0, 0, 3})")
        r.checa(c.L.eval("table.getn(SIM_APAGADOS)") == 0, "grade Never pick: peca de conjunto nao e apagada")
        m = "{['3:2'] = true}"
        v1 = c.L.eval("WBOT_VendeItem({cid = 9001, oid = 601}, %s)" % m)
        v2 = c.L.eval("WBOT_VendeItem({cid = 7003, oid = 602}, %s)" % m)
        r.checa(v1 is False, "Auto sell: peca de conjunto nao vende (%s)" % v1)
        r.checa(v2 is True, "Auto sell: armadura comum marcada vende (%s)" % v2)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def grade_bot_parado():
    """v2.72 (pedido do usuario: a grade "Never pick" segue as regras dela tambem com o bot parado): item da grade que
    cai na bolsa e apagado; o que ja estava na bolsa fica."""
    r = Relatorio("Grade Never pick com o bot parado")
    w = sim.Mundo(42)
    try:
        c = w.add_char("Pick", campos=CAMPOS)
        c.carregar()
        c.lua("""
SIM_BOLSA = {[1] = {500, 7001}}
SIM_APAGADOS = {}
function uiItemGetItemBagCount() return 1 end
function uiItemGetItemBagInfoByIndex(b) return 1, 5 end
function uiItemGetItemInfoByCoord(b, l, c2) local v = SIM_BOLSA[c2 + 1]; if v then return v[1], v[2] end return nil end
function uiItemGetItemClassInfoByTableIndex(c2) return {Name = 'Item ' .. c2, Type = 50} end
function uiItemGetBagItemInfoByObjectId(id) return {Color = 0} end
function uiItemDeleteItem(id) table.insert(SIM_APAGADOS, id) end
WBOT_BLOQ = {7001}
""")
        sim.rodar(w, 4)
        # v2.73: "No Auto Loot" desligado = a grade nao apaga nada
        c.lua("SIM_BOLSA[4] = {499, 7001}; SIM_EVENTO('bag_item_added', {0, 0, 0, 3}); SIM_BOLSA[4] = nil")
        r.checa(c.L.eval("table.getn(SIM_APAGADOS)") == 0, "No Auto Loot desligado: nada apagado")
        c.lua("WBOT_SetCfg('WBotLoot', '1'); WBOT_LootCarregar()")
        c.lua("SIM_BOLSA[2] = {501, 7001}; SIM_EVENTO('bag_item_added', {0, 0, 0, 1})")
        c.lua("SIM_BOLSA[3] = {502, 7002}; SIM_EVENTO('bag_item_added', {0, 0, 0, 2})")
        c.lua("SIM_EVENTO('bag_item_added', {0, 0, 0, 0})")
        ap = c.L.eval("table.concat(SIM_APAGADOS, ',')")
        r.checa(ap == "501", "bot parado: so o item novo da grade foi apagado (apagados: %s)" % ap)
        r.checa(not c.L.eval("WBOT.ligado"), "bot continuou parado")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def loot_bot_parado():
    """v2.71 (pedido do usuario: "que ele funcione so de selecionar esse modo"): com "No Auto Loot" marcado e o bot
    PARADO, o jogador mata o alvo selecionado e o WBOT abre o corpo e pega (a grade "Never pick" fica no chao)."""
    r = Relatorio("No Auto Loot com o bot parado")
    w = sim.Mundo(41)
    try:
        c = w.add_char("Loot", campos=CAMPOS)
        c.carregar()
        c.lua("""
EV_NPC_BODY_DROP_TYPE_GOLD = 1
SIM_ALVO = {777, 100}
function uiUserGetTargetInfo() if SIM_ALVO == nil then return nil end return SIM_ALVO[1], 'Wild Wolf', 0, 0, 5, 0, 0, '', SIM_ALVO[2] end
SIM_V = {}; SIM_PEGOU = {}
local f = uiSendTestEvent
function uiSendTestEvent(e) if string.find(e, '^WBOTV') then table.insert(SIM_V, e) else f(e) end end
function uiLootBody_GetViewItemInfo(id) if table.getn(SIM_V) == 0 then return 0 end
  return 3, {{Id = 1, Type = 1}, {Id = 2, Type = 2}, {Id = 3, Type = 2}} end
function uiLootBody_GetBodyItemInfo(id, d) if d == 3 then return 'ic_x', 'Junk' end return 'ic_fur', 'Wolf Fur' end
function uiLootBody_LootOne(id, d) table.insert(SIM_PEGOU, d) end
function WBOT_LootBloqueado(id, d) return d == 3 end
WBOT_SetCfg('WBotLoot', '1'); WBOT_LootCarregar()
""")
        sim.rodar(w, 2)                   # alvo vivo selecionado
        r.checa(c.L.eval("table.getn(SIM_V)") == 0, "alvo vivo: nao abre corpo")
        c.lua("SIM_ALVO[2] = 0")          # o jogador matou
        sim.rodar(w, 4)
        r.checa(c.L.eval("table.concat(SIM_V, ',')") == "WBOTV777", "corpo aberto com o bot parado (%s)"
                % c.L.eval("table.concat(SIM_V, ',')"))
        r.checa(c.L.eval("table.concat(SIM_PEGOU, ',')") == "1,2", "pegou ouro e Wolf Fur, deixou o da grade (%s)"
                % c.L.eval("table.concat(SIM_PEGOU, ',')"))
        r.checa(not c.L.eval("WBOT.ligado"), "bot continuou parado")
        c.lua("SIM_V = {}; WBOT_SetCfg('WBotLoot', '0'); WBOT_LootCarregar(); SIM_ALVO = {778, 100}")
        sim.rodar(w, 1)
        c.lua("SIM_ALVO[2] = 0")
        sim.rodar(w, 3)
        r.checa(c.L.eval("table.getn(SIM_V)") == 0, "caixa desmarcada: nao abre corpo")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def guarda_volta_ao_ponto():
    """v2.143 (log do Char6 e do Char11, 07/12: "os jogadores nao retornaram a caca"): (1) a luta da guarda do
    encantamento punha o ponto de caca na posicao de quem encantava e nunca devolvia; (2) na volta ao ponto um alvo
    inalcancavel (ignorado) segurava a "luta na volta" para sempre ("Fighting while going back" / "Skipping unreachable
    target"). Agora a guarda devolve o ponto e a volta anda."""
    r = Relatorio("Guarda devolve o ponto de caca e a volta anda com alvo inalcancavel")
    w = sim.Mundo(143)
    try:
        enc = w.add_char("Encanta", x=-90, y=0, campos=CAMPOS, hp=90000)
        g = w.add_char("Guarda", x=35, y=0, campos=CAMPOS, hp=90000, dano=150)
        w.formar_time("Encanta", ["Encanta", "Guarda"])
        enc.carregar()
        g.carregar()
        g.lua("WBOT_SetCfg('WBotGuarda', '1')")   # v2.200: a guarda so com a chave ligada
        g.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 3)
        ini0 = g.L.eval("WBOT.ini[2]")
        enc.lua("WBOT.enc.rodando = true; WBOT.enc.rodandoDesde = WBOT_Agora() + 9999")
        sim.rodar(w, 25)
        lobo = w.add_mob(7002, "Raider", 1, enc.x + 4, enc.y + 2, hp=300, agressivo=10)
        sim.rodar(w, 20)
        r.checa(not lobo.vivo, "matou o mob que atacou perto de quem encanta")
        enc.lua("WBOT.enc.rodando = false")
        sim.rodar(w, 40)
        ini = g.L.eval("WBOT.ini[2]")
        r.checa(ini is not None and abs(float(ini) - float(ini0)) < 1, "ponto de caca de volta (%s, era %s)" % (ini, ini0))
        r.checa(math.hypot(g.x - float(ini0), g.y) <= 40, "voltou para perto do ponto (%.0f,%.0f)" % (g.x, g.y))
        # (2) na volta, com um mob inalcancavel atras de uma parede selecionado e ignorado
        w.paredes = [((50, 4), (120, 4))]
        mob = w.add_mob(7003, "Wall Wolf", 1, 100, 8, hp=300)
        g.x, g.y = 100.0, 0.0
        g.alvo = mob.id
        g.lua("WBOT.voltando = true; WBOT.voltaLuta = true; WBOT.ignorados = WBOT.ignorados or {}; "
              "WBOT.ignorados[%d] = WBOT_Agora() + 600" % mob.id)
        sim.rodar(w, 40)
        r.checa(math.hypot(g.x - float(ini0), g.y) <= 40, "andou de volta ao ponto com o alvo inalcancavel (%.0f,%.0f)" % (g.x, g.y))
        checa_erros(r, [g])
    finally:
        w.fechar()
    return r


def volta_sem_caminho():
    """v2.74 (print do usuario: "Failed to auto-path" sem parar no Floating Ice Area): longe do ponto do Start e sem
    caminho de volta, o bot tenta trechos menores e depois caca onde esta, sem pedir o mesmo caminho para sempre."""
    r = Relatorio("Volta ao ponto sem caminho")
    w = sim.Mundo(43)
    try:
        c = w.add_char("Volta", campos=CAMPOS)
        c.carregar()
        c.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 1)
        w.paredes = [((30, -200), (30, 200))]      # parede fechada entre o personagem e o ponto do Start
        c.x, c.y = 73.0, 0.0
        sim.rodar(w, 60)
        ini = c.L.eval("WBOT.ini[2]")
        r.checa(ini is not None and float(ini) > 25, "desistiu da volta e caca onde esta (ini x = %s)" % ini)
        r.checa(c.L.eval("WBOT.ligado") is True, "bot continuou ligado")
        txt = open(os.path.join(str(c.L.eval("WBOT_CFG_DIR")), "wbot_follow_Volta.txt"), encoding="latin-1").read()
        r.checa("trying 50% of the way" in txt, "tentou trecho menor antes de desistir")
        r.checa("hunting here" in txt, "log: no path back, hunting here")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def membro_longe_alcanca_lider():
    """v2.2 (print do usuario: "Sync: following the leader (106)" sem sair do lugar): o membro longe alcanca o lider
    que anda, sem repedir o caminho sem parar (cada pedido novo faz o jogo replanejar e o personagem para)."""
    r = Relatorio("Membro longe alcanca o lider que anda")
    w = sim.Mundo(9)
    try:
        w.add_quest_matar(30900, "Far Wolves", 7002, "Far Wolf", 1, 260, 60, 6)
        w.add_grupo(6, 7002, "Far Wolf", 1, 260, 60, raio=8)
        lider = w.add_char("Lider", campos=CAMPOS)
        memb = w.add_char("Membro1", x=-110, y=-20, campos=CAMPOS)
        w.formar_time("Lider", ["Lider", "Membro1"])
        lider.carregar()
        memb.carregar()
        lider.dar_quest(30900)
        memb.dar_quest(30900)
        lider.lua("WBOT_QLigarDesligar()")
        memb.lua("WBOT_QLigarDesligar()")
        sim.rodar(w, 90)
        perto = None
        for sl, sm in zip(lider.amostras, memb.amostras):
            if math.hypot(sl[1] - sm[1], sl[2] - sm[2]) <= 20:
                perto = sl[0]
                break
        r.checa(perto is not None and perto <= 90, "membro alcancou o lider (<= 20) em %s s (<= 90)" % (
            None if perto is None else round(perto)))
        ate = perto or 90
        n = len([t for t in memb.pedidos_andar if t <= ate])
        por_min = n * 60.0 / max(ate, 1)
        r.checa(por_min <= 20, "pedidos de caminho ate alcancar: %d (%.0f/min <= 20)" % (n, por_min))
        checa_erros(r, [lider, memb])
    finally:
        w.fechar()
    return r


def fay_aliado_nao_vira_alvo():
    """v1.188: a Fay seleciona aliados para curar; quem a segue nunca mira o aliado."""
    r = Relatorio("Follow numa Fay que cura: aliado nunca vira alvo")
    w = sim.Mundo(4)
    try:
        w.add_grupo(6, 7001, "Wild Wolf", 1, 15, 0, raio=8, agressivo=8)
        fay = w.add_char("Fada", classe="EV_PARTY_BH", campos=CAMPOS)
        seg = w.add_char("Seguidor", x=-4, campos=CAMPOS,
                         cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"})
        w.formar_time("Fada", ["Fada", "Seguidor"])
        fay.carregar()
        seg.carregar()
        fay.lua("WBOT_LigarDesligar()")
        seg.lua("WBOT_LigarDesligar()")
        # a Fay "cura": seleciona o Seguidor metade do tempo (como o WBOT_Fay faz)
        passos = int(120 / 0.2)
        for k in range(passos):
            if (k // 10) % 2 == 0 and not fay.morto:
                fay.alvo = seg.id
            w.passo(0.2)
        r.checa(seg.alvos_aliados == 0, "seguidor nunca mirou aliado (%d)" % seg.alvos_aliados)
        r.checa(seg.dano_em_aliado == 0, "seguidor nunca atacou aliado (%d)" % seg.dano_em_aliado)
        r.checa(seg.mortes + fay.mortes >= 3, "o par matou %d (>= 3)" % (seg.mortes + fay.mortes))
        checa_erros(r, [seg])
    finally:
        w.fechar()
    return r


def rota_mapa_sem_caminho():
    """v2.108 (print do usuario: "Failed to auto-path [Belvedere (50,-389)->Moon Dragon Village(1413,1325)]" sem parar):
    a quest route mandou a uma quest de 30000 xp em outro continente sem teleporte; o bot ficou 18 min parado. Agora,
    parado indo a outro mapa, desiste desse mapa e faz a quest daqui."""
    r = Relatorio("Quest route: mapa sem caminho e pulado")
    w = sim.Mundo(83)
    try:
        w.mapas_sem_caminho = {(1, 17)}
        w.add_quest_matar(30981, "Far Quest", 8981, "Far Wolf", 17, 1413, 1325, 3, npc_entrega=("Flower Faerie", 17, 1413, 1325))
        w.add_quest_matar(30982, "Near Quest", 8982, "Grey Wolf", 1, 60, 0, 3, npc_entrega=("Elder", 1, 20, 0))
        w.add_grupo(3, 8982, "Grey Wolf", 1, 60, 0, raio=5, hp=120)
        c = w.add_char("Longe", campos=CAMPOS, hp=90000, dano=200)
        c.carregar()
        far, near = w.npcs[0], w.npcs[1]
        c.lua("WBOT_QROTA = {}; WBOT_QROTA[30981] = {20, 1, 99, 0, 30000, {}, %d, %d, {17, 1413, 1325, 3}}; "
              "WBOT_QROTA[30982] = {20, 1, 99, 0, 900, {}, %d, %d, {1, 60, 0, 3}}" % (far["tipo"], far["tipo"], near["tipo"], near["tipo"]))
        c.lua("WBOT_QROTA_NPC[%d] = {'Flower Faerie', 17, 1413, 1325}; WBOT_QROTA_NPC[%d] = {'Elder', 1, 20, 0}" % (far["tipo"], near["tipo"]))
        c.lua("WBOT_ZonaChave = function(c, x, y) return tostring(c) .. ':' .. tostring(x) .. ',' .. tostring(y) end")   # sem quest na zona (caso do log)
        c.lua("WBOT_SetCfg('WBotQRota', '1'); WBOT_SetCfg('WBotQPxO', '1'); WBOT_RotaPlay()")
        sim.rodar(w, 120)
        r.checa(30982 in c.quests or 30982 in c.feitas, "desistiu do outro continente e pegou a quest daqui (%s)" % c.aceitas)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def time_guarda_encantando():
    """v2.107 (pedido do usuario): membro do time encantando a arma = os outros vao ate ele e o defendem: nao caçam, so
    lutam se alguem do time apanhar; acabou, voltam ao normal. Nunca em cave nem no cave run (speed run)."""
    r = Relatorio("Time: guarda de quem esta encantando (so com WBotGuarda=1; v2.200: desligada por padrao)")
    for modo in ("padrao", "ligada", "cave"):
        cave = modo == "cave"
        w = sim.Mundo(93 if not cave else 92)
        try:
            w.add_grupo(6, 7001, "Wild Wolf", 1, 40, 0, raio=6, hp=120)
            enc = w.add_char("Encanta", x=-60, y=0, campos=CAMPOS, hp=90000)
            g = w.add_char("Guarda", x=35, y=0, campos=CAMPOS, hp=90000, dano=150)
            w.formar_time("Encanta", ["Encanta", "Guarda"])
            enc.carregar()
            g.carregar()
            if cave:
                g.lua("WBOT_FollowNaCave = function() return true end")
            if modo != "padrao":
                g.lua("WBOT_SetCfg('WBotGuarda', '1')")
            g.lua("WBOT_LigarDesligar()")
            sim.rodar(w, 8)
            enc.lua("WBOT.enc.rodando = true; WBOT.enc.rodandoDesde = WBOT_Agora() + 9999")
            sim.rodar(w, 25)
            m0 = g.mortes
            sim.rodar(w, 15)
            d = math.hypot(g.x - enc.x, g.y - enc.y)
            if modo == "padrao":
                r.checa(d > 30 and g.mortes > m0, "padrao: o time nao vai ate quem encanta e segue cacando (dist %.0f, %d -> %d)" % (d, m0, g.mortes))
                checa_erros(r, [g])
                continue
            if cave:
                r.checa(d > 30, "cave: nao foi ate quem encanta (dist %.0f)" % d)
                checa_erros(r, [g])
                continue
            r.checa(d <= 8, "foi ate quem encanta (dist %.0f)" % d)
            r.checa(g.mortes == m0, "parado do lado dele nao caca (%d -> %d)" % (m0, g.mortes))
            lobo = w.add_mob(7002, "Raider", 1, enc.x + 4, enc.y + 2, hp=300, agressivo=10)
            sim.rodar(w, 20)
            r.checa(not lobo.vivo, "matou o mob que atacou o time")
            enc.lua("WBOT.enc.rodando = false")
            m1 = g.mortes
            sim.rodar(w, 60)
            r.checa(g.mortes > m1, "acabou o encantamento: voltou a cacar (%d -> %d)" % (m1, g.mortes))
            checa_erros(r, [g])
        finally:
            w.fechar()
    return r


def quest_elite_wolf_king_ponto():
    """v2.106 (pedido do usuario): o Elite Wolf King nao era achado (link/npc.dat 415,613; ele fica perto de 413,626) e o
    bot seguia os Guard of Wolf King para longe. Mob com ponto fixo (WBOT_Q_MOB_PONTO) = caca nesse ponto."""
    r = Relatorio("Quest: Elite Wolf King no ponto fixo")
    w = sim.Mundo(94); w.renascer = 9999
    try:
        w.add_quest_matar(30012, "The Power of Wolf King", 8204, "Elite Wolf King", 1, 0, 0, 1, npc_entrega=("Hunter", 1, -20, 0))
        for k in range(4):
            w.add_mob(8203, "Guard of Wolf King", 1, 3 + 3 * k, -40 - 2 * k, hp=120)
        rei = w.add_mob(8204, "Elite Wolf King", 1, 62, 45, hp=300)
        c = w.add_char("Rei", campos=CAMPOS, cfg={"WBotRaio": "30"}, hp=90000, dano=200)
        c.carregar()
        c.dar_quest(30012)
        c.lua("WBOT_Q_MOB_PONTO = WBOT_Q_MOB_PONTO or {}; WBOT_Q_MOB_PONTO['Elite Wolf King'] = {1, 60, 44}; WBOT_QMOBS[30012] = {{8204, 'Elite Wolf King'}}; "
              "WBOT_QMOBPOS[8204] = {1, 0, -40}")
        c.lua("WBOT_QLigarDesligar(false)")
        sim.rodar(w, 90)
        r.checa(not rei.vivo, "matou o Elite Wolf King (bot em %d,%d)" % (c.x, c.y))
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


SIM_ANTIGO_FAY = False


def fay_ida_travada():
    """v2.201 (log da Char9 em Villa Ruins, Thunder Ridge: "Fay: going to heal Char11 (102)" por quase 2 min, o usuario
    teve de andar na mao): fora de cave a ida para curar pedia o caminho reto a cada 3 s e, com pedra no meio, nunca
    chegava. Agora pede espacado e, sem chegar mais perto em 4 s, usa o auto path do jogo (uiTaskActiveLocate)."""
    r = Relatorio("Fay: ida para curar contorna a pedra (auto path)")
    w = sim.Mundo(201)
    try:
        w.paredes = [((50, -60), (50, 60))]          # pedra entre a Fay e o ferido
        w.ap_pontos = [(45, 70), (60, 70)]           # o auto path do jogo contorna por cima
        ferido = w.add_char("Ferido", x=100, y=0, campos=CAMPOS)
        cfg = {"WBotFay": "1", "WBotFKeys": "7", "WBotFIni": "60", "WBotFAte": "95"}
        fay = w.add_char("Fada", x=0, y=0, classe="EV_PARTY_BH", campos=CAMPOS, cfg=cfg)
        w.formar_time("Ferido", ["Ferido", "Fada"])
        ferido.hp = int(ferido.maxhp * 0.45)
        for c in (ferido, fay):
            c.carregar()
        fay.lua("SIM_LIGAR_CURA(); SIM_CAMPO('ebFKeys', '7'); SIM_CAMPO('ebFIni', '60'); SIM_CAMPO('ebFAte', '95'); WBOT_FayCarregar(); WBOT_LigarDesligar()")
        if SIM_ANTIGO_FAY:
            fay.lua("function WBOT_FayAndarFora(agora, fonte, c, dx, dy) WBOT_Andar(fonte, c, dx, dy) end")
        d = 999
        for _ in range(90):
            sim.rodar(w, 1)
            d = min(d, ((ferido.x - fay.x) ** 2 + (ferido.y - fay.y) ** 2) ** 0.5)
        pct = 100.0 * ferido.hp / ferido.maxhp
        r.checa(getattr(fay, "pedidos_ap", 0) > 0, "usou o auto path do jogo (%d pedidos)" % getattr(fay, "pedidos_ap", 0))
        r.checa(d <= 15, "chegou ao alcance do ferido (menor dist %.1f)" % d)
        r.checa(pct >= 90, "curou o ferido (%.0f%%, curas ok %d)" % (pct, getattr(fay, "curas_ok", 0)))
        n = len([t for t in fay.pedidos_andar if t > 5])
        r.checa(n <= 30, "sem pedir caminho sem parar (%d pedidos em 85 s)" % n)
        checa_erros(r, [fay])
    finally:
        w.fechar()
    return r


def fay_longe_e_montada():
    """v2.122 (log das Fays e pedido do usuario): a Fay nao fazia nada com alguem precisando de cura quando estava
    longe (apertava a cura de onde estava, fora do alcance de 15, e desistia em 10 s) ou montada (o Follow segura a
    montaria e a cura nao sai montada). Agora anda ate ficar ao alcance (sem ir na coordenada dele) e desce para curar."""
    r = Relatorio("Fay: vai ao alcance de quem precisa e desce da montaria")
    for parte in ("longe", "montada"):
        w = sim.Mundo(122 if parte == "longe" else 123)
        try:
            if parte == "longe":
                ferido = w.add_char("Ferido", x=40, y=0, campos=CAMPOS)
                cfg = {"WBotFay": "1", "WBotFKeys": "7", "WBotFIni": "60", "WBotFAte": "95"}
                fay = w.add_char("Fada", x=0, y=0, classe="EV_PARTY_BH", campos=CAMPOS, cfg=cfg)
            else:
                ferido = w.add_char("Ferido", x=5, y=0, campos=CAMPOS)
                cfg = {"WBotFay": "1", "WBotFKeys": "7", "WBotFIni": "60", "WBotFAte": "95", "WBotFollow": "1",
                       "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotFollowMonta": "1", "WBotMontar": "1"}
                fay = w.add_char("Fada", x=0, y=0, classe="EV_PARTY_BH", campos=CAMPOS, cfg=cfg)
                fay.montado = True
            w.formar_time("Ferido", ["Ferido", "Fada"])
            ferido.hp = int(ferido.maxhp * 0.45)
            for c in (ferido, fay):
                c.carregar()
            fay.lua("SIM_LIGAR_CURA(); SIM_CAMPO('ebFKeys', '7'); SIM_CAMPO('ebFIni', '60'); SIM_CAMPO('ebFAte', '95'); WBOT_FayCarregar(); WBOT_LigarDesligar()")
            sim.rodar(w, 45)
            pct = 100.0 * ferido.hp / ferido.maxhp
            d = ((ferido.x - fay.x) ** 2 + (ferido.y - fay.y) ** 2) ** 0.5
            r.checa(pct >= 90, "%s: a Fay curou o ferido (%.0f%%, curas ok %d, longe %d, montada %d)" % (
                parte, pct, getattr(fay, "curas_ok", 0), getattr(fay, "curas_longe", 0), getattr(fay, "curas_montado", 0)))
            if parte == "longe":
                r.checa(4 <= d <= 15, "longe: parou ao alcance, nao em cima dele (dist %.1f)" % d)
            else:
                r.checa(not fay.montado or getattr(fay, "curas_ok", 0) > 0, "montada: desceu para curar")
            checa_erros(r, [fay])
        finally:
            w.fechar()
    return r


def follow_fay_cura_sem_efeito():
    """v2.105 (log do Char30 e das Fays Char18/06/07): as Fays em Follow ficaram 2min44s em "Fay: healing Char23 (45%)" (a
    vida dele nao subia) e nao seguiram o lider, que foi 180 a frente. A cura que nao muda a vida e desistida e, com o
    seguido longe, a Fay segue em vez de ficar curando."""
    r = Relatorio("Follow: Fay presa curando nao larga o lider")
    w = sim.Mundo(95)
    try:
        guia = w.add_char("Guia", x=3, y=0, campos=CAMPOS)
        ferido = w.add_char("Ferido", x=0, y=3, campos=CAMPOS)
        fay = w.add_char("Fada", x=0, y=0, classe="EV_PARTY_BH", campos=CAMPOS,
                         cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0",
                              "WBotFay": "1", "WBotFKeys": "7", "WBotFIni": "60", "WBotFAte": "95"})
        w.formar_time("Guia", ["Guia", "Fada", "Ferido"])
        ferido.hp = int(ferido.maxhp * 0.45)          # a cura (tecla 7) nao faz nada no simulador
        for c in (guia, ferido, fay):
            c.carregar()
        fay.lua("SIM_CAMPO('ebFKeys', '7'); SIM_CAMPO('ebFIni', '60'); SIM_CAMPO('ebFAte', '95'); WBOT_FayCarregar(); WBOT_LigarDesligar()")
        sim.rodar(w, 3)
        guia.destino = (1, 120, 0)
        sim.rodar(w, 60)
        d = ((guia.x - fay.x) ** 2 + (guia.y - fay.y) ** 2) ** 0.5
        r.checa(d <= 20, "Fay foi atras do lider (dist %.0f)" % d)
        r.checa(any("Fay: healing" in e for _, e in fay.estados), "a Fay tentou curar")
        checa_erros(r, [fay])
    finally:
        w.fechar()
    return r


def time_quest_reputacao():
    """v2.113 (usuario: "peguei quest com Char30 e os membros do time nao pegaram"): quest de reputacao fica fora da
    tabela da rota (WBOT_QROTA); o time e o Follow so achavam quem da por ela. Agora WBOT_QDADOR (todas as quests).
    Um membro ja tinha feito a quest antes (reputacao se repete)."""
    r = Relatorio("Time e Follow: membros pegam a quest de reputacao do lider")
    for modo in ("quest", "follow"):
        w = sim.Mundo(113 if modo == "quest" else 114)
        try:
            w.add_quest_matar(30990, "Snow Mountain Monster", 8990, "Snow Wolf", 1, 60, 0, 3,
                              npc_entrega=("Reputation Merchant", 1, 10, 0))
            w.quests[30990]["repete"] = True
            w.add_grupo(6, 8990, "Snow Wolf", 1, 60, 0, raio=8)
            npc = w.npcs[0]
            cfg = {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotFollowQuest": "1"} if modo == "follow" else None
            lider = w.add_char("Lider", x=8, y=2, campos=CAMPOS)
            membros = [w.add_char(n, x=4, y=-2 * k, campos=CAMPOS, cfg=dict(cfg) if cfg else None) for k, n in enumerate(["M1", "M2"])]
            w.formar_time("Lider", ["Lider", "M1", "M2"])
            membros[1].feitas.add(30990)                   # M2 ja fez a quest de reputacao antes
            for c in [lider] + membros:
                c.carregar()
                c.lua("WBOT_QROTA = {}; WBOT_QREPETE = {}")   # como no oficial: reputacao fora da rota
                c.lua("WBOT_QDADOR = {}; WBOT_QDADOR[30990] = {%d, 'Reputation Merchant', 1, 10, 0, 1}" % npc["tipo"])
            if modo == "quest":
                lider.dar_quest(30990)
                lider.lua("WBOT_QLigarDesligar(true)")
                sim.rodar(w, 10)
                for m in membros:
                    m.lua("WBOT_QLigarDesligar(true)")
            else:
                for m in membros:
                    m.lua("WBOT_LigarDesligar()")
                sim.rodar(w, 3)
                lider.dar_quest(30990, marcar=False)
            sim.rodar(w, 60)
            for m in membros:
                pegou = any(q == 30990 for _, q in m.aceitas)
                r.checa(pegou, "%s: %s pegou a quest de reputacao (aceitas %s)" % (modo, m.nome, m.aceitas))
            checa_erros(r, [lider] + membros)
        finally:
            w.fechar()
    return r


def correio_caixa_wbot():
    """v2.112 (pedido do usuario: a janela de Mail do jogo fecha longe do Post Officer; "clonar a caixa e enviar por
    ela ali mesmo"): a caixa "Send mail from here" (aba Loot > Warehouse) chama uiMailSendMail direto, sem a janela.
    Servidor que aceita (Nimbus): manda dali; bolsa cheia com o armazem cheio tambem manda dali, sem andar ate o Post
    Officer. Servidor que nao responde: a caixa avisa e a bolsa cheia volta ao Post Officer."""
    r = Relatorio("Correio pela caixa do WBOT (daqui ou pelo Post Officer)")
    for modo in ("direto", "sem resposta", "oficial"):
        direto = modo == "direto"
        w = sim.Mundo(113)
        try:
            w.add_item(202, "Blue ID", 100)
            w.add_item(203, "Junk", 100, vende=False)
            w.add_item(299, "Other", 100)
            post = w.add_npc(9502, "Post Officer", 1, -150, 0)
            post["func"] = ["mail"]
            arm = w.add_npc(9501, "Warehouse Man", 1, 10, 0)
            arm["func"] = ["bank"]
            w.mail_direto = direto
            w.mail_recusa = modo == "oficial"
            nome = modo
            # 1) caixa do WBOT, bot parado
            c = w.add_char("Box", campos=CAMPOS, cfg={"WBotCorreio": "Alt"})
            c.carregar()
            c.lua(w.lua_bolsa_dados())
            if modo != "oficial":
                c.lua("WBOT.mailPrecisaNpc = false")      # como no Nimbus: tenta daqui primeiro
            oid = c.dar_item(202)
            c.lua("WBOT.mailItem = {oid = %d, cid = 202}; WBOT_MailEnviarClique()" % oid)
            sim.rodar(w, 12 if direto else 120)
            st = c.L.eval("WBOT.mailSt")
            cartas = [x for x in w.cartas if x[1] == "Box"]
            r.checa(len(cartas) == 1 and cartas[0][2] == "Alt" and cartas[0][4] == 202,
                    "%s: caixa mandou o item para Alt (%s)" % (nome, cartas))
            r.checa("Sent to Alt" in str(st), "%s: caixa diz enviado (%s)" % (nome, st))
            perto = abs(c.x - post["x"]) <= 10
            if direto:
                r.checa(not perto, "%s: mandou dali, sem ir ao Post Officer (x %.0f)" % (nome, c.x))
            else:
                r.checa(perto, "%s: foi ao Post Officer e mandou pela janela (x %.0f)" % (nome, c.x))
                # 2o envio: ja sabe que precisa do Post Officer (do lado dele: abre e manda)
                oid2 = c.dar_item(202)
                c.lua("WBOT.mailItem = {oid = %d, cid = 202}; WBOT_MailEnviarClique()" % oid2)
                sim.rodar(w, 30)
                cartas = [x for x in w.cartas if x[1] == "Box"]
                r.checa(len(cartas) == 2, "%s: 2o envio pelo Post Officer (%s, %s)" % (nome, cartas, c.L.eval("WBOT.mailSt")))
            checa_erros(r, [c])
            # 2) bolsa cheia, armazem cheio: correio
            g = w.add_char("Bag", x=0, y=0, campos=CAMPOS, cfg={"WBotMailGrade": "1:202", "WBotCorreio": "Alt"})
            g.carregar()
            g.lua(w.lua_bolsa_dados())
            if modo != "oficial":
                g.lua("WBOT.mailPrecisaNpc = false")
            for i in range(1, 6):
                for j in range(1, 6):
                    g.banco[(i, j)] = {"oid": 900 + i * 10 + j, "cid": 299, "n": 1, "cor": 0}
            g.banco_dim = (5, 5)
            g.dar_item(202)
            g.dar_item(202)
            while True:
                try:
                    g.dar_item(203)
                except ValueError:
                    break
            g.lua("WBOT_LigarDesligar()")
            sim.rodar(w, 260)
            cartas = [x for x in w.cartas if x[1] == "Bag"]
            r.checa(len(cartas) == 2 and all(x[2] == "Alt" and x[4] == 202 for x in cartas),
                    "%s: bolsa cheia mandou 2 Blue ID para Alt (%s)" % (nome, cartas))
            longe = abs(g.x - post["x"]) > 60
            if direto:
                r.checa(longe, "%s: nao foi ao Post Officer (x %.0f)" % (nome, g.x))
            else:
                r.checa(not longe or g.L.eval("WBOT.bolsa == nil"), "%s: foi ao Post Officer e mandou" % nome)
            checa_erros(r, [g])
        finally:
            w.fechar()
    return r


def bolsa_teste_mail():
    """v2.111 (log do Char21: o -wbotmail foi feito a 3 do Post Officer e a v2.110 dizia "OPENED away" so porque o
    servidor respondeu; a janela tinha fechado): o teste diz a distancia ate o Post Officer, avisa quando esta perto e
    so da OK se a janela continuar aberta; senao diz se o servidor nao respondeu ou se o client fechou a janela."""
    r = Relatorio("-wbotmail: distancia e janela que fica aberta")
    casos = [("sem resposta", 60, False, False, "did not answer"),
             ("client fecha", 60, True, True, "client closed"),
             ("fica aberta", 60, True, False, "stayed open"),
             ("perto", 3, True, False, "next to the Post Officer")]
    for nome, x, longe, fecha, espera in casos:
        w = sim.Mundo(112)
        try:
            post = w.add_npc(9502, "Post Officer", 1, 0, 0)
            post["func"] = ["mail"]
            w.mail_longe, w.mail_fecha_longe = longe, fecha
            c = w.add_char("Teste", x=x, y=0, campos=CAMPOS)
            c.carregar()
            c.lua(w.lua_bolsa_dados())
            c.lua("SIM_MSGS = {}; uiClientMsg = function(t) table.insert(SIM_MSGS, t) end")
            c.lua("WBOT_Comando('-wbotmail')")
            sim.rodar(w, 10)
            msgs = list(c.L.eval("SIM_MSGS").values())
            r.checa(any(espera in str(m) for m in msgs), "%s: '%s' (%s)" % (nome, espera, msgs[-1] if msgs else None))
            if nome != "perto":
                r.checa(any("60 from Post Officer" in str(m) for m in msgs), "%s: mostra a distancia ate o Post Officer" % nome)
            checa_erros(r, [c])
        finally:
            w.fechar()
    return r


def bolsa_cheia_vende():
    """v2.110 (pedido do usuario; o Char30 nao entregou a quest 86 com a bolsa cheia): bolsa cheia = vai ao NPC com
    "Sell Item" e vende so o que esta marcado na tabela Auto sell (aba Loot), em mais de uma venda se o carrinho
    encher; depois volta ao ponto de caca."""
    r = Relatorio("Bolsa cheia: vende os marcados")
    w = sim.Mundo(110)
    try:
        w.add_item(101, "White Robe", 3)
        w.add_item(102, "Healing Potion", 20, contavel=True, mx=200, vende=False)
        loja = w.add_npc(9500, "Grocer", 1, 60, 0)
        loja["func"] = ["shop"]
        w.carrinho_max = 4
        c = w.add_char("Vendedor", campos=CAMPOS, cfg={"WBotVendeK": "3:0"})
        c.carregar()
        c.lua(w.lua_bolsa_dados())
        for _ in range(6):
            c.dar_item(101, cor=0)
        c.dar_item(101, cor=2)
        c.dar_item(101, cor=2)
        c.dar_item(102, n=5)
        c.dar_item(102, n=5)
        c.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 150)
        brancos = [v for v in c.vendidos if v[2] == 0]
        r.checa(len(c.vendidos) == 6 and len(brancos) == 6, "vendeu os 6 brancos marcados (%d vendidos)" % len(c.vendidos))
        sobra = sorted((v["cid"], v["cor"]) for v in c.bolsa.values())
        r.checa(sobra == [(101, 2), (101, 2), (102, 0), (102, 0)], "ficaram os azuis e as pocoes (%s)" % sobra)
        r.checa(c.L.eval("WBOT.bolsa == nil"), "terminou a etapa da bolsa")
        d = math.hypot(c.x, c.y)
        r.checa(d <= 15, "voltou ao ponto de caca (%.0f <= 15)" % d)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def bolsa_nao_vende():
    """v2.115 (pedido do usuario): grade "Never sell" na pagina Auto sell: item dela nunca e vendido, mesmo com a
    linha/cor marcada na tabela; os 30 espacos btNV1..30 existem no XML."""
    r = Relatorio("Bolsa cheia: grade Never sell")
    w = sim.Mundo(115)
    try:
        w.add_item(101, "White Robe", 3)
        w.add_item(103, "White Belt", 8)
        loja = w.add_npc(9500, "Grocer", 1, 60, 0)
        loja["func"] = ["shop"]
        c = w.add_char("Vendedor", campos=CAMPOS, cfg={"WBotVendeK": "3:0,8:0", "WBotNaoVende": "4:103"})
        c.carregar()
        c.lua(w.lua_bolsa_dados())
        for _ in range(5):
            c.dar_item(101, cor=0)
        for _ in range(5):
            c.dar_item(103, cor=0)
        c.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 150)
        r.checa(len(c.vendidos) == 5 and all(v[1] == 101 for v in c.vendidos), "vendeu so as 5 robes (%s)" % c.vendidos)
        sobra = sorted(v["cid"] for v in c.bolsa.values())
        r.checa(sobra == [103] * 5, "os cintos da grade Never sell ficaram (%s)" % sobra)
        r.checa(c.L.eval("WBOT_NaoVendeTem(103) and not WBOT_NaoVendeTem(101)"), "WBOT_NaoVendeTem le o cfg")
        xml = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "src", "frm_wbot.xml"), encoding="utf-8").read()
        r.checa(all(('Name="btNV%d"' % i) in xml for i in range(1, 31)), "XML com os 30 espacos btNV1..30")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def bolsa_marca_depois():
    """v2.116 (log do Char23: Others marcado depois do aviso "nothing marked" e o bot nao foi vender): marcar a tabela
    depois do aviso confere a bolsa na hora; o log diz por que nada contava."""
    r = Relatorio("Bolsa cheia: marcar depois do aviso vende na hora")
    w = sim.Mundo(116)
    try:
        w.add_item(102, "Healing Potion", 0)
        loja = w.add_npc(9500, "Grocer", 1, 60, 0)
        loja["func"] = ["shop"]
        c = w.add_char("Vendedor", campos=CAMPOS, cfg={})
        c.carregar()
        c.lua(w.lua_bolsa_dados())
        for _ in range(10):
            c.dar_item(102, cor=0)
        c.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 10)
        r.checa(c.L.eval("WBOT.bolsaTxt ~= nil and string.find(WBOT.bolsaTxt, 'nothing marked') ~= nil"), "aviso nothing marked")
        porque = c.L.eval("WBOT_BolsaPorque(WBOT_BolsaItens())")
        r.checa("0:0x10" in str(porque), "o log diz Others/branco nao marcado (%s)" % porque)
        c.lua('WBOT_SetCfg("WBotVendeK", "0:0"); WBOT_BolsaMudou()')
        sim.rodar(w, 40)
        r.checa(len(c.vendidos) == 10, "vendeu as 10 depois de marcar (%d)" % len(c.vendidos))
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def leilao_mercado_por_char():
    """v2.208 (pedido do usuario): o Read market era um arquivo comum do PC e os clients se misturavam. Agora cada
    personagem le e grava o seu (wbot_leilao_<nome>.txt). Caixa "Read only my Auction items": so as buscas pelo
    nome dos itens da grade; o que ja tinha sido lido de outros itens continua no arquivo."""
    r = Relatorio("Auctioneer: Read market por personagem e so os itens da grade")
    w = sim.Mundo(121)
    try:
        w.add_item(301, "Hp Potion", 21, contavel=True, mx=50, valor=100)
        w.add_item(302, "Jade Ring", 9, valor=1000)
        w.add_item(307, "Gold Ring", 9, valor=1000)
        leil = w.add_npc(9600, "Auctioneer", 1, 50, 0)
        leil["func"] = ["auction"]
        w.leilao_mercado = [
            {"id": 7001, "cid": 301, "n": 10, "base": 300, "uni": 600, "bid": 0, "cat": "EV_AUCTION_BROWSE_TYPE_MEDIC"},
            {"id": 7003, "cid": 302, "n": 1, "base": 5000, "uni": 9000, "bid": 6000, "cat": "EV_ITEM_TYPE_RING"},
            {"id": 7101, "cid": 307, "n": 1, "base": 100, "uni": 200, "bid": 0, "cat": "EV_ITEM_TYPE_RING"}]
        a = w.add_char("Leiloa", campos=CAMPOS, cfg={"WBotLeilao": "1:301:::3:0"})
        b = w.add_char("Leilob", x=2, campos=CAMPOS, cfg={"WBotLeilao": "1:302:::3:0"})
        for c in (a, b):
            c.carregar()
            c.lua(w.lua_bolsa_dados())
        a.lua("WBOT_LeilaoMercadoClique()")
        sim.rodar(w, 90)
        r.checa(a.L.eval("WBOT.bolsa == nil and WBOT.leMerc[307] ~= nil"), "A leu o mercado inteiro (Gold Ring incluido)")
        r.checa(b.L.eval("WBOT_LeMerc(307) == nil and WBOT_LeMerc(301) == nil"),
                "B nao ve o mercado lido pelo A (arquivo de cada personagem)")
        # B: so os itens da grade
        b.lua("WBOT_SetCfg('WBotLeSo', '1')")
        w.leilao_buscas = 0
        w.leilao_nomes_buscados = []
        b.lua("WBOT_LeilaoMercadoClique()")
        sim.rodar(w, 60)
        r.checa(b.L.eval("WBOT.bolsa == nil"), "B terminou")
        r.checa(w.leilao_buscas == 1 and w.leilao_nomes_buscados == ["Jade Ring"],
                "B fez so a busca do Jade Ring (%s buscas: %s)" % (w.leilao_buscas, w.leilao_nomes_buscados))
        r.checa(b.L.eval("WBOT_LeMerc(302) ~= nil and WBOT_LeMerc(302).uni == 9000 and WBOT_LeMerc(307) == nil"),
                "B tem so o Jade Ring")
        # A com so a grade: o Gold Ring lido antes continua
        a.lua("WBOT_SetCfg('WBotLeSo', '1')")
        a.lua("WBOT_LeilaoMercadoClique()")
        sim.rodar(w, 60)
        r.checa(a.L.eval("WBOT_LeMerc(301) ~= nil and WBOT_LeMerc(307) ~= nil"),
                "A releu so a Hp Potion e manteve o Gold Ring lido antes")
        b.lua("WBOT_SetCfg('WBotLeilao', ''); WBOT.leDe = nil")
        b.lua("WBOT_LeilaoMercadoClique()")
        r.checa(b.L.eval("WBOT.bolsa == nil and string.find(WBOT.leSt or '', 'grid is empty') ~= nil"),
                "grade vazia com a caixa marcada: nao sai e avisa (%s)" % b.L.eval("WBOT.leSt"))
        # v2.209: Pet Food x99 com preco por unidade = preco x 99 (tela e anuncio)
        w.add_item(1079, "Pet Food", 70, contavel=True, mx=99, valor=10)
        a.lua("WBOT_SetCfg('WBotLeilao', '1:1079:755:800:3:1'); WBOT.leDe = nil")
        a.dar_item(1079, n=99)
        a.lua("WBOT.leSel = 1; WBOT_LeilaoDesenhar()")
        txt = a.L.eval("SIM_WIDGET('lbLeQtd')._texto or SIM_WIDGET('lbLeQtd').texto or ''")
        r.checa("x99" in str(txt) and "7g 47s 45c" in str(txt), "tela mostra o total da pilha x99 (%s)" % txt)
        n0 = len(w.leiloes)
        a.lua("WBOT_LeilaoIrClique()")
        sim.rodar(w, 90)
        novos = [x for x in w.leiloes[n0:] if x[2] == 1079]
        r.checa(len(novos) == 1 and novos[0][3] == 99 and novos[0][4] == 755 * 99 and novos[0][5] == 800 * 99,
                "Pet Food x99 anunciada por 74745 / 79200 (%s)" % novos)
        checa_erros(r, [a, b])
    finally:
        w.fechar()
    return r


def leilao_precos():
    """v2.120 (pedido do usuario): aba Loot > Auction. Cada item tem o seu preco; sem preco nao anuncia; abaixo do que
    o NPC paga nao anuncia; "Read market" le a busca (todas + cada categoria, a "todas" tem limite) e o "Suggest"
    usa o menor preco por unidade; "Go auctioneer" vai ao Auctioneer mais perto e anuncia um por vez."""
    r = Relatorio("Auctioneer: precos por item, Read market e Go auctioneer")
    w = sim.Mundo(120)
    try:
        w.add_item(301, "Hp Potion", 21, contavel=True, mx=50, valor=100)
        w.add_item(302, "Jade Ring", 9, valor=1000)
        w.add_item(303, "Old Boots", 5, valor=50)
        w.add_item(304, "Junk Amulet", 10, valor=1000)
        w.add_item(305, "Bound Gem", 33, valor=0, preso=True)
        leil = w.add_npc(9600, "Auctioneer", 1, 50, 0)
        leil["func"] = ["auction"]
        w.add_item(307, "Gold Ring", 9, valor=1000)
        w.leilao_cap = 1
        w.leilao_cap_cat = 2         # v2.123: cada busca volta no maximo isso (oficial: 48)
        w.leilao_mercado = [
            {"id": 7101, "cid": 307, "n": 1, "base": 100, "uni": 200, "bid": 0, "cat": "EV_ITEM_TYPE_RING"},
            {"id": 7102, "cid": 307, "n": 1, "base": 100, "uni": 200, "bid": 0, "cat": "EV_ITEM_TYPE_RING"},
            {"id": 7001, "cid": 301, "n": 10, "base": 300, "uni": 600, "bid": 0, "cat": "EV_AUCTION_BROWSE_TYPE_MEDIC"},
            {"id": 7002, "cid": 301, "n": 5, "base": 200, "uni": 400, "bid": 0, "cat": "EV_AUCTION_BROWSE_TYPE_MEDIC"},
            {"id": 7003, "cid": 302, "n": 1, "base": 5000, "uni": 9000, "bid": 6000, "cat": "EV_ITEM_TYPE_RING"}]
        c = w.add_char("Leiloeiro", campos=CAMPOS, cfg={"WBotLeilao": "1:301:::3:0,2:302:2000:5000:2:0,3:304:10:0:3:0,4:305:500:0:3:0"})
        c.carregar()
        c.lua(w.lua_bolsa_dados())
        c.dar_item(301, n=20)
        c.lua("WBOT_LeilaoIrClique()")
        r.checa(c.L.eval("WBOT.bolsa == nil and string.find(WBOT.leSt or '', 'no price') ~= nil"),
                "item da grade sem preco: nao sai e avisa (%s)" % c.L.eval("WBOT.leSt"))
        c.lua("WBOT_LeilaoMercadoClique()")
        sim.rodar(w, 90)
        r.checa(c.L.eval("WBOT.bolsa == nil"), "Read market terminou")
        r.checa(c.L.eval("WBOT.leMerc ~= nil and WBOT.leMerc[301] ~= nil and WBOT.leMerc[301].uni == 60"),
                "mercado: menor compra ja por unidade da Hp Potion = 60 (%s)" % c.L.eval("WBOT.leMerc and WBOT.leMerc[301] and WBOT.leMerc[301].uni"))
        r.checa(c.L.eval("WBOT.leMerc[302] ~= nil and WBOT.leMerc[302].uni == 9000"),
                "a busca pelo nome achou o Jade Ring que a categoria (limite 2) e a 'todas' (limite 1) nao trouxeram")
        r.checa("Jade Ring" in getattr(w, "leilao_nomes_buscados", []) and "Hp Potion" in w.leilao_nomes_buscados,
                "buscou pelo nome dos itens da grade (%s)" % getattr(w, "leilao_nomes_buscados", None))
        r.checa(len(w.leiloes) == 0, "ler o mercado nao anuncia nada")
        c.lua("WBOT.leSel = 1; WBOT_LeilaoDesenhar(); WBOT_LeilaoSugerirClique()")
        r.checa(c.L.eval("WBOT_LeLerDinheiro('ebLeB') == 57 and WBOT_LeLerDinheiro('ebLeI') == 31"),
                "sugestao: compra ja 57 (60 x 0,95), lance 31 (menor lance 30 x 0,95, minimo NPC+1) (%s / %s)" % (
                    c.L.eval("WBOT_LeLerDinheiro('ebLeI')"), c.L.eval("WBOT_LeLerDinheiro('ebLeB')")))
        c.lua("WBOT_LeilaoSalvarClique()")
        r.checa(c.L.eval("string.find(WBOT_GetCfg('WBotLeilao'), '1:301:31:57:3:1', 1, true) ~= nil"),
                "preco salvo por unidade (%s)" % c.L.eval("WBOT_GetCfg('WBotLeilao')"))
        c.lua("SIM_WIDGET('ebLeIG'):SetText(''); SIM_WIDGET('ebLeIA'):SetText(''); SIM_WIDGET('ebLeIC'):SetText('20'); WBOT_LeilaoSalvarClique()")
        r.checa(c.L.eval("string.find(WBOT.leSt, 'Not saved') ~= nil and string.find(WBOT_GetCfg('WBotLeilao'), '1:301:31:57', 1, true) ~= nil"),
                "lance abaixo do que o NPC paga: nao salva")
        for cid in (302, 303, 304, 305):
            c.dar_item(cid)
        c.lua("WBOT_LeilaoIrClique()")
        sim.rodar(w, 90)
        lst = {x[2]: x for x in w.leiloes}
        r.checa(301 in lst and lst[301][3] == 20 and lst[301][4] == 31 * 20 and lst[301][5] == 57 * 20 and lst[301][6] == 2,
                "Hp Potion x20: lance 620, compra ja 1140, 3a duracao (%s)" % (lst.get(301),))
        r.checa(302 in lst and lst[302][4] == 2000 and lst[302][5] == 5000 and lst[302][6] == 1,
                "Jade Ring: 2000 / 5000, 2a duracao (%s)" % (lst.get(302),))
        r.checa(303 not in lst, "Old Boots (fora da grade) nao foi anunciada")
        r.checa(304 not in lst, "Junk Amulet (lance 10 abaixo do NPC, 300) nao foi anunciado")
        r.checa(305 not in lst, "Bound Gem (o jogo recusa) nao foi anunciada")
        r.checa(c.L.eval("WBOT.bolsa == nil and string.find(WBOT.leSt or '', 'listed 2') ~= nil"),
                "terminou: listed 2 (%s)" % c.L.eval("WBOT.leSt"))
        r.checa(c.L.eval("SIM_WIDGET('frmBuyAllEx')._visivel ~= true"), "fechou a janela do leilao")
        # v2.121: taxa de 360c (print do usuario); lance 300 / compra ja 340 = prejuizo, nao anuncia
        w.leilao_taxa = 360
        w.add_item(306, "Cheap Pill", 21, valor=100)
        c.lua("WBOT_SetCfg('WBotLeilao', WBOT_GetCfg('WBotLeilao') .. ',5:306:300:340:3:0'); WBOT.leDe = nil")
        c.dar_item(306)
        c.dar_item(302)
        n0 = len(w.leiloes)
        c.lua("WBOT_LeilaoIrClique()")
        sim.rodar(w, 90)
        lst2 = [x[2] for x in w.leiloes[n0:]]
        r.checa(306 not in lst2, "lance/compra ja abaixo da taxa (360): nao anunciou (%s)" % lst2)
        r.checa(302 in lst2, "Jade Ring (2000 acima da taxa) anunciado")
        r.checa(c.L.eval("string.find(WBOT.leSt or '', 'skipped') ~= nil"), "status avisa o pulado (%s)" % c.L.eval("WBOT.leSt"))
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def follow_bolsa_junto():
    """v2.135 (pedido do usuario): espera da bolsa: cancelar a mao = sem espera; deu certo e a bolsa continua cheia =
    2 min; falhou = 10 min. Follow: "Sell / Warehouse / Mail items with followed": o seguido vai vender (Go sell) e
    quem segue, com a caixa marcada e perto, vai vender os proprios itens; com a caixa desmarcada nao vai."""
    r = Relatorio("Follow: vende junto com o seguido + esperas da bolsa")
    w = sim.Mundo(235)
    try:
        w.add_item(101, "White Robe", 3)
        loja = w.add_npc(9500, "Grocer", 1, 60, 0)
        loja["func"] = ["shop"]
        guia = w.add_char("Guia", x=0, y=0, campos=CAMPOS, cfg={"WBotVendeK": "3:0"})
        seg = w.add_char("Seguidor", x=3, y=0, campos=CAMPOS,
                         cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0",
                              "WBotVendeK": "3:0", "WBotFollowVende": "1"})
        out = w.add_char("Outro", x=-3, y=0, campos=CAMPOS,
                         cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0",
                              "WBotVendeK": "3:0", "WBotFollowVende": "0"})
        w.formar_time("Guia", ["Guia", "Seguidor", "Outro"])
        for c in (guia, seg, out):
            c.carregar()
            c.lua(w.lua_bolsa_dados())
            for _ in range(2):
                c.dar_item(101, cor=0)
        r.checa(seg.L.eval('WBOT_Filho("cbFollowVende") ~= nil and WBOT_Filho("cbFollowCorreio") ~= nil'), "caixas novas no painel Team")
        # esperas
        guia.lua("WBOT_BolsaIrVenderClique()")
        sim.rodar(w, 1)
        guia.lua("WBOT_BolsaIrVenderClique()")
        r.checa(guia.L.eval("WBOT.bolsa == nil and WBOT.bolsaSemAte == nil"), "cancelado a mao: sem espera")
        guia.lua("WBOT_BOLSA_CHEIA_ORIG = WBOT_BolsaCheia; WBOT_BolsaCheia = function() return true, {} end")
        guia.lua("WBOT.bolsa = {inicio = WBOT_Agora()}; WBOT_BolsaFim(WBOT_Agora(), 'selling: done', false)")
        d = guia.L.eval("WBOT.bolsaSemAte - WBOT_Agora()")
        r.checa(d and 115 <= d <= 125, "deu certo e continua cheia: 2 min (%s)" % d)
        guia.lua("WBOT.bolsa = {inicio = WBOT_Agora()}; WBOT_BolsaFim(WBOT_Agora(), 'selling: failed', true)")
        d = guia.L.eval("WBOT.bolsaSemAte - WBOT_Agora()")
        r.checa(d and 595 <= d <= 605, "falhou: 10 min (%s)" % d)
        guia.lua("WBOT_BolsaCheia = WBOT_BOLSA_CHEIA_ORIG; WBOT.bolsaSemAte = nil")
        # follow
        seg.lua("WBOT_LigarDesligar()")
        out.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 3)
        guia.lua("WBOT_BolsaIrVenderClique()")
        sim.rodar(w, 22)
        guia.x += 100   # v2.137: o seguido pula logo depois de vender (o Follow repetia os links da loja dele)
        sim.rodar(w, 48)
        r.checa(len(guia.vendidos) == 2, "o seguido vendeu (%d)" % len(guia.vendidos))
        r.checa(len(seg.vendidos) == 2, "quem segue com a caixa marcada vendeu os dele (%d)" % len(seg.vendidos))
        r.checa(len(out.vendidos) == 0, "com a caixa desmarcada nao vendeu (%d)" % len(out.vendidos))
        # v2.137 (log do Char11): depois de vender, quem segue repetia o link da loja do seguido e abria a compra
        r.checa(w.compras_abertas == [], "ninguem abriu a janela de compra depois de vender (%s)" % w.compras_abertas)
        r.checa(seg.L.eval("WBOT.follow == nil or WBOT.follow.npcV == nil"), "quem segue nao ficou repetindo o link da loja")
        import os
        logs = "".join(open(os.path.join(w.dir, f), encoding="latin-1").read() for f in os.listdir(w.dir)
                       if f.startswith("wbot_follow_Seg"))
        r.checa("clicked npc_shop" not in logs and "FOLLOW repeat npc_shop" not in logs,
                "quem segue nao pegou os links da loja do seguido para repetir")
        checa_erros(r, [guia, seg, out])
    finally:
        w.fechar()
    return r


def bolsa_nao_volta_ao_time():
    """v2.136 (log do Char27: bolsa cheia, saiu para vender, o seguido entrou em luta e o Follow o trouxe de volta;
    morreu e so depois vendeu): com a ida da bolsa em andamento quem segue nao volta para ajudar o time."""
    r = Relatorio("Bolsa cheia: indo vender nao volta para ajudar o time")
    w = sim.Mundo(236)
    try:
        w.add_item(101, "White Robe", 3)
        loja = w.add_npc(9500, "Grocer", 1, 100, 0)
        loja["func"] = ["shop"]
        guia = w.add_char("Guia", x=0, y=0, campos=CAMPOS, dano=10)
        seg = w.add_char("Seguidor", x=3, y=0, campos=CAMPOS,
                         cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotVendeK": "3:0"})
        w.formar_time("Guia", ["Guia", "Seguidor"])
        for c in (guia, seg):
            c.carregar()
        seg.lua(w.lua_bolsa_dados())
        for _ in range(10):
            seg.dar_item(101, cor=0)
        seg.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 5)
        r.checa(seg.L.eval("WBOT.bolsa ~= nil"), "comecou a ida da bolsa")
        a = w.add_mob(8990, "Grey Wolf", 1, -2, 2, hp=5000, dano=5)
        guia.alvo = a.id
        a.aggro = "Guia"
        b = w.add_mob(8990, "Grey Wolf", 1, seg.x + 2, seg.y + 1, hp=150, dano=5, vel=7)
        b.aggro = "Seguidor"
        xmax = seg.x
        volta = 0.0
        for _ in range(int(60 / 0.2)):
            if a.vivo:
                guia.atacar()
            w.passo(0.2)
            if seg.x < xmax - 8:
                volta = max(volta, xmax - seg.x)
            xmax = max(xmax, seg.x)
            if len(seg.vendidos) >= 10:
                break
        mirou_b = any(al == b.id for (_t, _x, _y, al, _m, _h) in seg.amostras)
        r.checa(not mirou_b and len(seg.vendidos) >= 10, "v2.166: nao para para lutar no caminho, vai direto vender")
        r.checa(a.dano_de.get("Seguidor", 0) == 0, "nao voltou para bater no mob do time (dano %s)" % a.dano_de.get("Seguidor", 0))
        r.checa(volta == 0, "nao andou de volta para o seguido (%.0f)" % volta)
        r.checa(len(seg.vendidos) == 10, "vendeu os 10 itens (%d)" % len(seg.vendidos))
        checa_erros(r, [guia, seg])
    finally:
        w.fechar()
    return r


def bolsa_botoes_ir():
    """v2.117 (pedido do usuario): botoes "Go sell" e "Go warehouse": vao ao NPC mais perto agora, sem a bolsa estar
    cheia e com o bot parado; Go sell so vende (nao guarda), Go warehouse so guarda (nao vende)."""
    r = Relatorio("Botoes Go sell e Go warehouse")
    w = sim.Mundo(117)
    try:
        w.add_item(101, "White Robe", 3)
        w.add_item(202, "Blue ID", 100)
        loja = w.add_npc(9500, "Grocer", 1, 60, 0)
        loja["func"] = ["shop"]
        arm = w.add_npc(9501, "Warehouse Man", 1, -40, 0)
        arm["func"] = ["bank"]
        c = w.add_char("Botao", campos=CAMPOS, cfg={"WBotVendeK": "3:0", "WBotBanco": "1:202"})
        c.carregar()
        c.lua(w.lua_bolsa_dados())
        for _ in range(3):
            c.dar_item(101, cor=0)
        c.dar_item(202)
        c.dar_item(202)
        r.checa(c.L.eval("not WBOT_BolsaCheia()"), "bolsa nao esta cheia")
        # v2.126: clique sem querer: o botao vira Cancel e o 2o clique para tudo
        c.lua("WBOT_BolsaIrVenderClique()")
        sim.rodar(w, 2)
        r.checa(c.L.eval('WBOT_Filho("btIrVender"):GetText()') == "Cancel", "Go sell em andamento: botao mostra Cancel (%s)" % c.L.eval('WBOT_Filho("btIrVender"):GetText()'))
        c.lua("WBOT_BolsaIrVenderClique()")
        sim.rodar(w, 20)
        r.checa(c.L.eval("WBOT.bolsa == nil") and len(c.vendidos) == 0, "Cancel parou a ida sem vender (%d)" % len(c.vendidos))
        r.checa(c.L.eval('WBOT_Filho("btIrVender"):GetText()') == "Go sell", "botao voltou a Go sell")
        c.lua("WBOT.bolsaSemAte = nil")
        c.lua("WBOT_BolsaIrVenderClique()")
        sim.rodar(w, 60)
        r.checa(len(c.vendidos) == 3, "Go sell (bot parado) vendeu as 3 robes (%d)" % len(c.vendidos))
        r.checa(len(c.banco) == 0, "Go sell nao guardou nada no armazem")
        r.checa(c.L.eval("WBOT.bolsa == nil"), "terminou o Go sell")
        c.lua("WBOT_BolsaIrBancoClique()")
        sim.rodar(w, 80)
        guard = [v for v in c.banco.values() if v["cid"] == 202]
        r.checa(len(guard) == 2, "Go warehouse guardou os 2 Blue ID (%d)" % len(guard))
        c.lua("WBOT_BolsaIrVenderClique()")
        r.checa(c.L.eval("WBOT.bolsa == nil and string.find(WBOT.bolsaTxt, 'nothing in the bag to sell') ~= nil"),
                "sem nada para vender: avisa e nao sai")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def bolsa_independentes():
    """v2.118 (pedido do usuario): Auto sell, Warehouse e Mail independentes (cada um com a sua caixa); o armazem
    cheio nao manda mais por correio (so a grade da aba Mail, um por carta); botao Go mail com o bot parado."""
    r = Relatorio("Bolsa: vender, armazem e correio independentes + Go mail")
    w = sim.Mundo(118)
    try:
        w.add_item(101, "White Robe", 3)
        w.add_item(202, "Blue ID", 100)
        w.add_item(203, "Junk", 100, vende=False)
        w.add_item(299, "Other", 100)
        loja = w.add_npc(9500, "Grocer", 1, 60, 0)
        loja["func"] = ["shop"]
        arm = w.add_npc(9501, "Warehouse Man", 1, 40, 0)
        arm["func"] = ["bank"]
        post = w.add_npc(9502, "Post Officer", 1, -40, 0)
        post["func"] = ["mail"]
        c = w.add_char("Indep", campos=CAMPOS, cfg={"WBotVendeK": "3:0", "WBotBolsaOn": "0", "WBotBancoOn": "1",
                                                    "WBotMailOn": "1", "WBotBanco": "1:202", "WBotMailGrade": "1:203",
                                                    "WBotCorreio": "Alt"})
        c.carregar()
        c.lua(w.lua_bolsa_dados())
        for k in [(i, j) for i in range(1, 3) for j in range(1, 4)]:          # armazem 2x3 quase cheio: 1 espaco livre
            if k != (2, 3):
                c.banco[k] = {"oid": 900 + k[0] * 10 + k[1], "cid": 299, "n": 1, "cor": 0}
        for _ in range(3):
            c.dar_item(101, cor=0)
        for _ in range(3):
            c.dar_item(202)
        for _ in range(4):
            c.dar_item(203)
        r.checa(c.L.eval("WBOT_BolsaCheia()"), "bolsa cheia")
        c.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 250)
        r.checa(len(c.vendidos) == 0, "Auto sell desligado: nada vendido (%d)" % len(c.vendidos))
        guard = [v for v in c.banco.values() if v["cid"] == 202]
        r.checa(len(guard) == 1, "armazem guardou 1 Blue ID no espaco livre (%d)" % len(guard))
        cartas = [x for x in w.cartas if x[1] == "Indep"]
        r.checa(len(cartas) == 4 and all(x[4] == 203 for x in cartas), "correio mandou so os 4 Junk da grade (%s)" % [x[4] for x in cartas])
        sobra = sorted(v["cid"] for v in c.bolsa.values())
        r.checa(sobra == [101, 101, 101, 202, 202], "Blue ID que nao coube ficou na bolsa (nao foi por correio) (%s)" % sobra)
        c.lua("WBOT_LigarDesligar()")
        c.lua('WBOT_SetCfg("WBotMailGrade", "1:101"); WBOT_MailGradeLer(); WBOT_BolsaMudou()')
        c.dinheiro = 10000
        c.lua("WBOT_BolsaIrCorreioClique()")
        sim.rodar(w, 120)
        cartas = [x for x in w.cartas if x[1] == "Indep" and x[4] == 101]
        r.checa(len(cartas) == 3, "Go mail (bot parado, bolsa nao cheia) mandou as 3 robes da grade (%d)" % len(cartas))
        xml = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "src", "frm_wbot.xml"), encoding="utf-8").read()
        r.checa(all(('Name="btM%d"' % i) in xml for i in range(1, 31)) and 'Name="wbMail"' in xml, "XML com a aba Mail e a grade btM1..30")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def follow_nao_monta_no_link():
    """v2.118 (log da Char23: Sync Mount apertou a montaria no mesmo segundo do clique no link da Snake Cave e a
    entrada foi cancelada): repetindo o link de um NPC o Sync Mount nao monta (nem 8 s depois)."""
    r = Relatorio("Follow: Sync Mount nao monta durante o link da cave")
    w = sim.Mundo(119)
    try:
        c = w.add_char("Tamer", campos=CAMPOS, cfg={"WBotFollowMonta": "1", "WBotMonta": "w", "WBotMontar": "1"})
        c.carregar()
        c.lua("SIM_F1 = {npcV = {r = {}}}; SIM_R1 = WBOT_FollowMontaSync(100, SIM_F1, {c = 2, nome = 'Char30', montado = false}, 99999, 1)")
        r.checa(c.L.eval("SIM_R1 == false and SIM_F1.montaN == nil and SIM_F1.montaFalhou == nil"), "com o link em andamento nao aperta a montaria")
        c.lua("SIM_F1.npcV = nil; SIM_R2 = WBOT_FollowMontaSync(104, SIM_F1, {c = 2, nome = 'Char30', montado = false}, 99999, 1)")
        r.checa(c.L.eval("SIM_R2 == false and SIM_F1.montaN == nil and SIM_F1.montaFalhou == nil"), "4 s depois do link ainda nao monta")
        c.lua("SIM_R3 = WBOT_FollowMontaSync(110, SIM_F1, {c = 2, nome = 'Char30', montado = false}, 99999, 1)")
        r.checa(c.L.eval("(SIM_F1.montaN or 0) > 0 or SIM_F1.montaFalhou ~= nil"), "depois de 8 s volta a montar no caminho")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def bolsa_cheia_armazem_correio():
    """v2.110: itens da grade "Warehouse items": empilhavel vai para cima do igual ja guardado; o resto num espaco
    vazio; com o armazem cheio vai por correio ao personagem do "Mail to" (Subject = quem manda, 1 item por carta)."""
    r = Relatorio("Bolsa cheia: armazem (empilha / espaco vazio) e correio da grade Mail")
    w = sim.Mundo(111)
    try:
        w.add_item(201, "Jackstraw", 100, contavel=True, mx=20)
        w.add_item(202, "Blue ID", 100)
        w.add_item(203, "Junk", 100, vende=False)
        w.add_item(299, "Other", 100)
        arm = w.add_npc(9501, "Warehouse Man", 1, 40, 0)
        arm["func"] = ["bank"]
        post = w.add_npc(9502, "Post Officer", 1, -40, 0)
        post["func"] = ["mail"]
        c = w.add_char("Guarda", campos=CAMPOS, cfg={"WBotBanco": "1:201,2:202", "WBotCorreio": "Alt", "WBotMailGrade": "1:202"})
        c.carregar()
        c.lua(w.lua_bolsa_dados())
        c.banco[(1, 1)] = {"oid": 1, "cid": 201, "n": 5, "cor": 0}
        for k in ((1, 2), (1, 3), (2, 1), (2, 2)):
            c.banco[k] = {"oid": 2 + k[0] * 10 + k[1], "cid": 299, "n": 1, "cor": 0}
        c.dar_item(201, n=3)
        for _ in range(3):
            c.dar_item(202)
        for _ in range(6):
            c.dar_item(203)
        c.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 200)
        r.checa(c.banco[(1, 1)]["n"] == 8, "Jackstraw empilhado sobre o guardado (%d, esperado 8)" % c.banco[(1, 1)]["n"])
        v = c.banco.get((2, 3))
        r.checa(v is not None and v["cid"] == 202, "um Blue ID no espaco vazio (%s)" % (v and v["cid"]))
        cartas = [x for x in w.cartas if x[1] == "Guarda"]
        r.checa(len(cartas) == 2 and all(x[2] == "Alt" and x[3] == "Guarda" and x[4] == 202 for x in cartas),
                "2 Blue ID por correio para Alt, Subject = Guarda (%s)" % cartas)
        r.checa(c.dinheiro == 3000, "postagem de 1000 por carta (dinheiro %d)" % c.dinheiro)
        sobra = sorted(v["cid"] for v in c.bolsa.values())
        r.checa(sobra == [203] * 6, "na bolsa ficou so o que nao estava na grade (%s)" % sobra)
        r.checa(c.L.eval("WBOT.bolsa == nil"), "terminou a etapa da bolsa")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def akg_entrega_travada_e_desequipar():
    """v2.109 (logs do Char30 e do Char18): (1) o lider ficou 5h30 em "Click Coward Aborigine to deliver" com a quest 86
    pronta (o dialogo nunca trouxe o link de entrega) e o time inteiro esperando; agora em 120 s a quest fica de lado
    e o bot segue para a outra marcada; (2) o Char18 ficou 50 min em "Away: unequipping to enhance" a cada 2 s (a arma
    nao saia do corpo); agora desiste depois de 3 pedidos."""
    r = Relatorio("Char30: entrega que nao sai e arma que nao desequipa")
    w = sim.Mundo(109)
    try:
        w.add_quest_matar(30986, "Wolf Tail Sim", 8986, "Timber Wild Wolf", 1, 10, 0, 3, npc_entrega=("Coward", 1, 10, 0))
        w.npcs[0]["sem_fim"] = True
        w.add_quest_matar(30987, "Outra Sim", 8987, "Grey Wolf", 1, 120, 0, 2)
        c = w.add_char("Lider", x=8, y=0, campos=CAMPOS)
        c.carregar()
        c.dar_quest(30986, feito=3)
        c.dar_quest(30987, feito=0)
        c.lua("WBOT_QLigarDesligar(true)")
        sim.rodar(w, 200)
        pul = c.L.eval("WBOT.qPular[30986] ~= nil")
        r.checa(pul is True, "quest sem entrega posta de lado em ate 200 s (%s)" % pul)
        qa = c.L.eval("WBOT.qAtual")
        r.checa(qa == 30987, "seguiu para a outra quest (qAtual %s)" % qa)
        checa_erros(r, [c])
    finally:
        w.fechar()
    w = sim.Mundo(110)
    try:
        c = w.add_char("Enc", campos=CAMPOS)
        c.carregar()
        c.lua("WBOT_SetCfg('WBotEnc', '1'); WBOT_SetCfg('WBotEncCheia', '1'); WBOT_SetCfg('WBotEncOid', '77'); WBOT_SetCfg('WBotEncCls', '550')")
        c.lua("""local o = uiGetMyInfo; uiGetMyInfo = function(k) if k == 'Np' then return 10, 10 end; return o(k) end
            EV_EQUIP_PART_MAINTRUMP = 30; SIM_TIROU = 0
            uiItemGetCurEquipItemByPart = function(p) if p == 30 then return 77, 550 end; return 0 end
            uiItemUnequip = function(p) SIM_TIROU = SIM_TIROU + 1 end""")
        sim.rodar(w, 400)
        n = int(c.L.eval("SIM_TIROU"))
        r.checa(n <= 6, "desequipar pedido poucas vezes em 400 s (%d)" % n)
        r.checa(c.L.eval("WBOT_EncantandoEu()") is False, "nao fica 'encantando' (guarda do time nao e chamada)")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def follow_loot_e_entrega():
    """v2.104 (logs do Char30 e dos seguidores Char18/06/07/09): no Follow (1) o seguidor abria o corpo ("Opening body") e no
    tick seguinte o Follow ("next to Char30") passava na frente e o item da quest ficava no chao; (2) na entrega o seguidor
    falava com a Talisman Fairy, clicava no TryFinish e nunca concluia: o dialogo do NPC ficava aberto (o modo Quest o
    esconde 0,3 s depois do clique) e a janela de concluir nao abria."""
    r = Relatorio("Follow: cata o corpo e entrega a quest (Char30)")
    # (1) loot
    w = sim.Mundo(97)
    try:
        guia = w.add_char("Guia", x=3, y=0, campos=CAMPOS)
        seg = w.add_char("Seguidor", x=0, y=0, campos=CAMPOS,
                         cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotLoot": "1"})
        w.formar_time("Guia", ["Guia", "Seguidor"])
        guia.carregar()
        seg.carregar()
        seg.lua("""
EV_NPC_BODY_DROP_TYPE_GOLD = 1
SIM_ALVO = nil
local tinfo = uiUserGetTargetInfo
function uiUserGetTargetInfo() if SIM_ALVO == nil then return tinfo() end return SIM_ALVO[1], 'Little Wild Boar', 0, 0, 5, 0, 0, '', SIM_ALVO[2] end
SIM_V = {}; SIM_PEGOU = {}
local f = uiSendTestEvent
function uiSendTestEvent(e) if string.find(e, '^WBOTV') then table.insert(SIM_V, e) else f(e) end end
function uiLootBody_GetViewItemInfo(id) if table.getn(SIM_V) == 0 then return 0 end
  return 2, {{Id = 1, Type = 1}, {Id = 2, Type = 2}} end
function uiLootBody_GetBodyItemInfo(id, d) return 'ic_k', 'Wild Boar Knuckle' end
function uiLootBody_LootOne(id, d) table.insert(SIM_PEGOU, d) end
WBOT_LootCarregar()
WBOT_LigarDesligar()
""")
        sim.rodar(w, 3)
        seg.lua("SIM_ALVO = {777, 100}")        # o seguidor ajuda a matar o javali
        sim.rodar(w, 1)
        seg.lua("SIM_ALVO[2] = 0")              # morreu; o lider ja nao esta em batalha
        sim.rodar(w, 5)
        v = seg.L.eval("table.concat(SIM_V, ',')")
        pe = seg.L.eval("table.concat(SIM_PEGOU, ',')")
        r.checa(v == "WBOTV777", "abriu o corpo (%s)" % v)
        r.checa(pe == "1,2", "pegou o ouro e o Wild Boar Knuckle (%s)" % pe)
        checa_erros(r, [seg])
    finally:
        w.fechar()
    # (2) entrega com o dialogo do NPC segurando a janela de concluir
    w = sim.Mundo(96)
    w.dialogo_bloqueia_fim = True
    try:
        w.add_quest_matar(30962, "Birth Gift Sim", 8962, "Little Wild Boar", 1, 80, 0, 3, npc_entrega=("Fairy", 1, 10, 0))
        npc = w.npcs[0]
        guia = w.add_char("Guia", x=8, y=2, campos=CAMPOS)
        seg = w.add_char("Seguidor", x=6, y=-2, campos=CAMPOS,
                         cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotFollowQuest": "1"})
        w.formar_time("Guia", ["Guia", "Seguidor"])
        for c in (guia, seg):
            c.carregar()
            c.lua("WBOT_QROTA = {}; WBOT_QROTA[30962] = {5, 1, 99, 0, 900, {}, %d, %d, {1, 80, 0, 3}}" % (npc["tipo"], npc["tipo"]))
            c.lua("WBOT_QROTA_NPC = {}; WBOT_QROTA_NPC[%d] = {'Fairy', 1, 10, 0}" % npc["tipo"])
        guia.dar_quest(30962, feito=3, marcar=False)
        seg.dar_quest(30962, feito=3, marcar=False)
        seg.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 5)
        del guia.quests[30962]                  # o seguido entrega
        guia.feitas.add(30962)
        sim.rodar(w, 40)
        ent = {q: t for t, q in seg.entregues}
        r.checa(30962 in ent, "seguidor entregou a quest (%s)" % seg.entregues)
        checa_erros(r, [seg])
    finally:
        w.fechar()
    return r


def follow_pega_no_clique():
    """v2.128 (usuario: "melhore o tempo de pegar e entregar quest de quem esta seguindo"; log do Char27: o Char25 clicou o
    TryAccept da 101 as 01:28:00, o seguidor so viu a quest na lista dele as 01:28:07 e aceitou as 01:28:12; na 103 a
    1a tentativa de abrir o dialogo foi o pacote WBOTI, que nao abre, e esperou 3 s). Agora o clique dele no TryAccept
    ja conta, a 1a tentativa e a interacao pelo tipo e a nova tentativa sai em 1,5 s. Duas quests seguidas no mesmo NPC."""
    r = Relatorio("Follow: pega a quest logo depois do clique do seguido")
    w = sim.Mundo(228)
    try:
        w.add_quest_matar(30981, "Follow Quest A", 8981, "Grey Wolf", 1, 80, 0, 3, npc_entrega=("Elder", 1, 10, 0))
        w.add_quest_matar(30982, "Follow Quest B", 8981, "Grey Wolf", 1, 80, 0, 3, npc_entrega=("Elder", 1, 10, 0))
        npc = w.npcs[0]
        guia = w.add_char("Guia", x=8, y=2, campos=CAMPOS)
        cfg = {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotFollowQuest": "1"}
        seg = w.add_char("Seguidor", x=6, y=-2, campos=CAMPOS, cfg=cfg)
        w.formar_time("Guia", ["Guia", "Seguidor"])
        for c in (guia, seg):
            c.carregar()
            c.lua("WBOT_QROTA = {}; WBOT_QROTA[30981] = {5, 1, 99, 0, 900, {}, %d, %d, {1, 80, 0, 3}}; "
                  "WBOT_QROTA[30982] = {5, 1, 99, 0, 900, {}, %d, %d, {1, 80, 0, 3}}" % ((npc["tipo"],) * 4))
            c.lua("WBOT_QROTA_NPC = {}; WBOT_QROTA_NPC[%d] = {'Elder', 1, 10, 0}" % npc["tipo"])
        seg.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 5)
        tempos, antes = [], []
        for q in (30981, 30982):
            t0 = w.t
            # o seguido clica no TryAccept (jogando na mao); a quest ainda nao aparece na lista dele
            guia.lua("WBOT_LinkGuardar('task:TryAccept?id=%d&npc=%d')" % (q, npc["id"]))
            sim.rodar(w, 8)
            # v2.190: so o clique (janela da quest aberta, sem Accept) = o seguidor nao pega
            antes.append(q in {qq for _, qq in seg.aceitas})
            t0 = w.t
            guia.dar_quest(q, feito=0, marcar=False)   # o seguido aceita
            sim.rodar(w, 12)
            ac = {qq: t for t, qq in seg.aceitas}
            tempos.append(round(ac[q] - t0, 1) if q in ac else None)
        r.checa(not any(antes), "nao pegou so com o clique, antes do seguido aceitar (%s)" % antes)
        r.checa(all(t is not None and t <= 6 for t in tempos), "pegou cada quest em ate 6 s do aceite dele (%s)" % tempos)
        checa_erros(r, [seg])
    finally:
        w.fechar()
    return r


def follow_nao_puxa_depois():
    """v2.129 (usuario: "ao seguido atacar um alvo, depois que mata, os seguidores buscam um novo alvo, mas o seguido
    nao atacou mais ninguem"): o seguido (WBOT carregado, jogando na mao) mata um mob que bateu nele; depois fica parado.
    Quem segue ajuda no alvo dele e nao puxa os outros mobs em volta."""
    r = Relatorio("Follow: nao puxa outro mob depois que o alvo do seguido morre")
    w = sim.Mundo(229)
    try:
        guia = w.add_char("Guia", x=0, y=0, campos=CAMPOS, dano=40)
        seg = w.add_char("Seguidor", x=3, y=0, campos=CAMPOS,
                         cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"})
        w.formar_time("Guia", ["Guia", "Seguidor"])
        a = w.add_mob(8990, "Grey Wolf", 1, 5, 2, hp=400, dano=15)
        outros = [w.add_mob(8990, "Grey Wolf", 1, 9, -4, hp=400), w.add_mob(8990, "Grey Wolf", 1, 11, 5, hp=400)]
        for c in (guia, seg):
            c.carregar()
        seg.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 3)
        guia.alvo = a.id
        a.aggro = "Guia"
        for _ in range(int(40 / 0.2)):
            if a.vivo:
                guia.atacar()
            w.passo(0.2)
        r.checa(not a.vivo, "o alvo do seguido morreu")
        r.checa(a.dano_de.get("Seguidor", 0) > 0, "quem segue ajudou no alvo dele (%s)" % a.dano_de)
        guia.alvo = 0
        t_morte = w.t
        sim.rodar(w, 25)
        ids = set(m.id for m in outros)
        mirou = [round(t, 1) for (t, _x, _y, al, _m, _h) in seg.amostras if t > t_morte + 1 and al in ids]
        r.checa(not mirou, "nao selecionou outro mob depois da morte (%d amostras, desde %s)" % (len(mirou), mirou[:1]))
        bateu = [m.dano_de.get("Seguidor", 0) for m in outros]
        r.checa(all(b == 0 for b in bateu) and all(m.vivo and m.hp == m.maxhp for m in outros),
                "nao puxou os outros mobs (dano %s)" % bateu)
        checa_erros(r, [seg])
    finally:
        w.fechar()
    return r


def follow_entrega_no_clique():
    """v2.114 (usuario: "demorando muito pros membros que seguem entregarem a quest"; log: o Char30 clicou o TryFinish as
    22:29:16 e os membros so entregaram as 22:29:55, quando a quest saiu da lista dele): o clique do seguido no link de
    entrega ja conta; quem segue entrega junto."""
    r = Relatorio("Follow: entrega quando o seguido clica para entregar")
    w = sim.Mundo(214)
    try:
        w.add_quest_matar(30963, "Follow Quest", 8963, "Grey Wolf", 1, 80, 0, 3, npc_entrega=("Elder", 1, 10, 0))
        npc = w.npcs[0]
        guia = w.add_char("Guia", x=8, y=2, campos=CAMPOS)
        cfg = {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotFollowQuest": "1"}
        seg = w.add_char("Seguidor", x=6, y=-2, campos=CAMPOS, cfg=cfg)
        w.formar_time("Guia", ["Guia", "Seguidor"])
        for c in (guia, seg):
            c.carregar()
            c.lua("WBOT_QROTA = {}; WBOT_QROTA[30963] = {5, 1, 99, 0, 900, {}, %d, %d, {1, 80, 0, 3}}" % (npc["tipo"], npc["tipo"]))
            c.lua("WBOT_QROTA_NPC = {}; WBOT_QROTA_NPC[%d] = {'Elder', 1, 10, 0}" % npc["tipo"])
            c.dar_quest(30963, marcar=False)
            c.quests[30963]["feito"] = 3
        seg.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 5)
        r.checa(30963 not in seg.feitas, "nao entregou antes do clique dele (%s)" % seg.entregues)
        t0 = w.t
        guia.lua("WBOT_LinkGuardar('task:TryFinish?id=30963&npc=%d')" % npc["id"])   # o seguido clica (jogando na mao)
        sim.rodar(w, 20)
        ent = {q: t for t, q in seg.entregues}
        r.checa(30963 in ent and ent[30963] - t0 < 15,
                "entregou logo depois do clique dele, com a quest ainda na lista dele (t=%s, clique t=%.1f)" % (ent.get(30963), t0))
        checa_erros(r, [seg])
    finally:
        w.fechar()
    return r


def follow_duelo_nanmu():
    """v2.127 (print do usuario, quest 559 The Test of Green Scarp): no Follow, quem segue com a quest de duelo ainda
    incompleta ficava "attacking leader's target" (Invalid target) e nunca completava. Agora fala com o Nanmu Guard
    (interacao = clique direito), clica "duel", luta o proprio duelo e completa."""
    r = Relatorio("Follow: faz o proprio duelo (Nanmu Guard, quest 559)")
    w = sim.Mundo(127)
    try:
        g = w.add_npc(3104, "Nanmu Guard", 1, 40, 0)
        g["duelo"] = 30559
        w.add_quest_matar(30559, "The Test of Green Scarp", 3104, "Nanmu Guard", 1, 40, 0, 1, npc_entrega=("Nanmu Guard", 1, 40, 0))
        guia = w.add_char("Guia", x=36, y=4, campos=CAMPOS)
        seg = w.add_char("Seguidor", x=30, y=-2, campos=CAMPOS,
                         cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotFollowQuest": "1"})
        w.formar_time("Guia", ["Guia", "Seguidor"])
        for c in (guia, seg):
            c.carregar()
            c.lua("WBOT_QDUELO = {}; WBOT_QDUELO[30559] = {{3104, 'Nanmu Guard', 1, 40, 0}}")
        guia.dar_quest(30559, feito=1, marcar=False)     # o lider ja completou
        seg.dar_quest(30559, feito=0, marcar=False)
        seg.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 60)
        q = seg.quests.get(30559)
        r.checa(("Seguidor", 3104) in w.duelos, "o seguidor pediu o duelo (%s)" % w.duelos)
        r.checa(q is not None and q["feito"] >= 1, "completou o duelo (%s)" % (q and q["feito"]))
        ruim = [e for t, e in seg.estados if "leader's target" in e or "Guia's target" in e]
        r.checa(not ruim, "nao ficou atacando o alvo do lider (%d)" % len(ruim))
        checa_erros(r, [seg])
    finally:
        w.fechar()
    return r


def follow_mesmas_quests():
    """v2.94 (pedido do usuario): no Follow, com "Take leader's quests, deliver when he delivers", quem segue pega no
    NPC a mesma quest que o seguido pegou e so entrega depois que ele entregar. Sem a caixa nao pega nada."""
    r = Relatorio("Follow: pega as mesmas quests do lider e entrega quando ele entrega")
    for ligado in (True, False):
        w = sim.Mundo(98 if ligado else 99)
        try:
            w.add_quest_matar(30961, "Follow Quest", 8961, "Grey Wolf", 1, 80, 0, 3, npc_entrega=("Elder", 1, 10, 0))
            npc = w.npcs[0]
            guia = w.add_char("Guia", x=8, y=2, campos=CAMPOS)
            cfg = {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}
            if ligado:
                cfg["WBotFollowQuest"] = "1"
            seg = w.add_char("Seguidor", x=4, y=-2, campos=CAMPOS, cfg=cfg)
            w.formar_time("Guia", ["Guia", "Seguidor"])
            for c in (guia, seg):
                c.carregar()
                c.lua("WBOT_QROTA = {}; WBOT_QROTA[30961] = {5, 1, 99, 0, 900, {}, %d, %d, {1, 80, 0, 3}}" % (npc["tipo"], npc["tipo"]))
                c.lua("WBOT_QROTA_NPC = {}; WBOT_QROTA_NPC[%d] = {'Elder', 1, 10, 0}" % npc["tipo"])
            seg.lua("WBOT_LigarDesligar()")
            sim.rodar(w, 3)
            guia.dar_quest(30961, marcar=False)             # o seguido (jogando na mao) pega a quest
            sim.rodar(w, 40)
            pegou = 30961 in seg.quests
            if not ligado:
                r.checa(not pegou, "caixa desmarcada: nao pegou (%s)" % seg.aceitas)
                checa_erros(r, [seg])
                continue
            r.checa(pegou, "pegou a mesma quest no NPC (%s)" % seg.aceitas)
            for c in (guia, seg):                           # os dois completam o objetivo
                if 30961 in c.quests:
                    c.quests[30961]["feito"] = 3
            sim.rodar(w, 20)
            r.checa(30961 not in seg.feitas, "nao entregou antes do seguido (%s)" % seg.entregues)
            del guia.quests[30961]                          # o seguido entrega
            guia.feitas.add(30961)
            t_lider = w.t
            sim.rodar(w, 40)
            ent = {q: t for t, q in seg.entregues}
            r.checa(30961 in ent and ent[30961] >= t_lider, "entregou depois dele (t=%s, seguido t=%.1f)" % (ent.get(30961), t_lider))
            checa_erros(r, [seg])
        finally:
            w.fechar()
    return r


def time_lider_cai_e_volta():
    """v2.225 (Char30, 22/12 17:16): o lider cai, a lideranca passa a outro e a ordem do time muda. Quem segue continua no
    Char30 (nao passa a seguir o novo lider); quando ele volta, recebe a lideranca de volta sozinho. 2a parte: o jogo tirou
    ele do time = convite pelo nome, ele aceita e volta a ser o lider."""
    r = Relatorio("Time: lider que caiu volta a ser lider e o Follow continua nele")
    for tirado in (False, True):
        w = sim.Mundo(225 + (1 if tirado else 0))
        rot = "fora do time" if tirado else "offline no time"
        try:
            lid = w.add_char("Char30", campos=CAMPOS)
            cfg = {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}
            segs = [w.add_char(n, x=-3 - i, campos=CAMPOS, cfg=dict(cfg)) for i, n in enumerate(("Char18", "Char20", "Char21"))]
            w.formar_time("Char30", ["Char30", "Char18", "Char20", "Char21"])
            for c in [lid] + segs:
                c.carregar()
            for c in segs:
                c.lua("WBOT_LigarDesligar()")
            lid.lua("WBOT_LigarDesligar()")
            sim.rodar(w, 35)
            vivo = str(lid.lua("return WBOT_GetCfg('WBotVivo')"))
            r.checa(";" in vivo, "%s: com o bot ligado o estado fica gravado (%s)" % (rot, vivo))
            # cai
            lid.fora = True
            resto = ["Char20", "Char18", "Char21"]             # a ordem da lista tambem muda
            nomes = resto if tirado else resto + ["Char30"]
            if tirado:
                lid.time = lid.lider = None
                # o jogo primeiro mostra offline, depois tira
                for x in resto:
                    w.chars[x].time, w.chars[x].lider = resto + ["Char30"], "Char18"
                sim.rodar(w, 5)
            for x in resto:
                w.chars[x].time, w.chars[x].lider = nomes, "Char18"
            if not tirado:
                lid.time, lid.lider = nomes, "Char18"
            segs[0].destino = (1, 80, 60)                   # o novo lider anda para longe
            sim.rodar(w, 25)
            for c in segs[1:]:
                r.checa(sim.dist((c.x, c.y), (lid.x, lid.y)) <= 12, "%s: %s fica onde o Char30 caiu (nao segue o Char18): %.0f" %
                        (rot, c.nome, sim.dist((c.x, c.y), (lid.x, lid.y))))
            # volta
            lid.fora = False
            if tirado:
                lid.lua("WBOT_ReconVoltou(WBOT.relogio)")
            sim.rodar(w, 45)
            r.checa(lid.lider == "Char30" and all(c.lider == "Char30" for c in segs), "%s: voltou e e o lider de novo (%s)" % (rot, lid.lider))
            lid.destino = (1, -70, 40)
            sim.rodar(w, 30)
            for c in segs:
                r.checa(sim.dist((c.x, c.y), (lid.x, lid.y)) <= 15, "%s: %s segue o Char30 (%.0f)" % (rot, c.nome, sim.dist((c.x, c.y), (lid.x, lid.y))))
            # parar de proposito apaga o estado (nao religa)
            lid.lua("WBOT_LigarDesligar()")
            r.checa((lid.lua("return WBOT_GetCfg('WBotVivo') or ''") or "") == "", "%s: Stop apaga o estado" % rot)
            checa_erros(r, [lid] + segs)
        finally:
            w.fechar()
    return r


def follow_anda_junto():
    """Follow: o seguidor acompanha o seguido que anda pelo mapa (sem bot no seguido)."""
    r = Relatorio("Follow acompanha o seguido")
    w = sim.Mundo(5)
    try:
        lid = w.add_char("Guia", campos=CAMPOS)
        seg = w.add_char("Seguidor", x=-4, campos=CAMPOS,
                         cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"})
        w.formar_time("Guia", ["Guia", "Seguidor"])
        lid.carregar()
        seg.carregar()
        seg.lua("WBOT_LigarDesligar()")
        caminho = [(60, 0), (60, 80), (-40, 80), (-40, -30), (0, 0)]
        k = 0
        for passo in range(int(150 / 0.2)):
            if lid.destino is None and k < len(caminho):
                lid.destino = (1, caminho[k][0], caminho[k][1])
                k += 1
            w.passo(0.2)
        f = frac_perto(lid, seg, 15, desde=10)
        r.checa(f >= 0.8, "seguidor a <= 15 do seguido em %.0f%% do tempo" % (f * 100))
        n, par = vai_e_volta(seg)
        r.checa(n <= 30, "sem loop de estado (%d trocas %s)" % (n, par))
        checa_erros(r, [seg])
    finally:
        w.fechar()
    return r


def follow_busca_quest_longe():
    """v2.131 (log do Char30, quest 275): o lider no modo Quest esperava o Char18 (Follow + "Take leader's quests") pegar a
    quest, mas o Sun Nan estava a 241 e quem segue so pegava a ate 60; depois o lider entregou e esperou ao lado do NPC,
    longe dos Guards. Agora quem segue vai buscar a quest pedida a qualquer distancia e o lider espera no lugar da caca."""
    r = Relatorio("Follow: busca a quest longe que o lider espera; lider espera no lugar da caca")
    cfg = {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotFollowQuest": "1"}
    for parte in (1, 2):
        w = sim.Mundo(131 + parte)
        try:
            sun = ("Sun Nan", 1, 0, 0)
            w.add_quest_matar(30131, "Fight for Justice", 8131, "Bandit", 1, 200, 0, 3, npc_entrega=sun)
            w.add_quest_matar(30132, "Other", 8132, "Wolf", 1, -300, 0, 3, npc_entrega=("Elder", 1, -320, 0))
            npc = w.npcs[0]
            if parte == 2:
                w.add_grupo(6, 8131, "Bandit", 1, 200, 0, raio=8, hp=120)
            lider = w.add_char("Lider", x=196, y=2, campos=CAMPOS, hp=90000, dano=100)
            seg = w.add_char("Seguidor", x=192, y=-2, campos=CAMPOS, cfg=cfg, hp=90000)
            w.formar_time("Lider", ["Lider", "Seguidor"])
            for c in (lider, seg):
                c.carregar()
                if parte == 2 and c is seg:
                    continue                                    # sem os dados de quem da: o lider nao espera ele pegar
                c.lua("WBOT_QROTA = {}; WBOT_QROTA[30131] = {5, 1, 99, 0, 900, {}, %d, %d, {1, 200, 0, 3}}" % (npc["tipo"], npc["tipo"]))
                c.lua("WBOT_QROTA_NPC = {}; WBOT_QROTA_NPC[%d] = {'Sun Nan', 1, 0, 0}" % npc["tipo"])
            if parte == 2:
                lider.dar_quest(30132, feito=3)                 # outra quest pronta (o lider nao sai do modo Quest)
                seg.dar_quest(30132, feito=3, marcar=False)
            lider.dar_quest(30131)
            seg.lua("WBOT_LigarDesligar()")
            lider.lua("WBOT_QLigarDesligar(true)")
            if parte == 1:
                sim.rodar(w, 90)
                r.checa(30131 in seg.quests, "quem segue foi ao Sun Nan (195 longe) e pegou a quest (%s)" % seg.aceitas)
                t_ac = seg.aceitas[0][0] if seg.aceitas else w.t
                xs = [q[1] for q in lider.amostras if q[0] <= t_ac]
                r.checa(xs and min(xs) > 150, "o lider esperou no lugar dele ate quem segue pegar (x min %s)" % (round(min(xs)) if xs else None))
            else:
                for _ in range(800):
                    sim.rodar(w, 0.5)
                    if 30131 in lider.feitas:
                        break
                r.checa(30131 in lider.feitas, "lider completou e entregou")
                seg.dar_quest(30131, marcar=False)              # quem segue pega depois (como o Char18) e nao completa
                seg.quests[30131]["qtd"] = 99
                # v2.157: o arquivo do seguidor e regravado a cada poucos segundos; sem isto era corrida com o "nada a
                # fazer" do lider no mesmo meio segundo (a v2.156 passava por sorte de fase)
                seg.lua("WBOT.qTemProx = 0; pcall(WBOT_QTemGravar, WBOT_Agora(), WBOT_CfgNome(), true)")
                t1 = w.t
                sim.rodar(w, 70)
                xs = [s[1] for s in lider.amostras if s[0] >= t1 + 40]
                r.checa(xs and min(xs) > 150, "lider esperou no lugar da caca, nao no NPC (x de %s a %s)" % (
                    round(min(xs)) if xs else None, round(max(xs)) if xs else None))
            checa_erros(r, [lider, seg])
        finally:
            w.fechar()
    return r


def follow_cave_reta():
    """v2.130 (usuario: "o follow dentro da BV esta muito ruim, priorize a linha reta, se nao der, pega rota; o seguidor
    nao pode ficar para tras"): log do Char26/13/15 na Bamboo Valley: com o seguido a 20 e a reta livre, o modo rota
    entrava so pela distancia e ia para o lado contrario. Cave aberta com a rota dando a volta pelo leste; o seguido
    anda para oeste e sul. O seguidor vai reto, chega logo e nao sai para o leste."""
    r = Relatorio("Follow: na cave vai em linha reta (rota so se travar)")
    w = sim.Mundo(230)
    try:
        guia = w.add_char("Guia", x=-25, y=0, campos=CAMPOS)
        seg = w.add_char("Seguidor", x=0, y=0, campos=CAMPOS,
                         cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"})
        w.formar_time("Guia", ["Guia", "Seguidor"])
        pts = [(0, 0), (10, 0), (20, 0), (30, 0), (30, 10), (30, 20), (30, 30), (20, 30), (10, 30), (0, 30),
               (-10, 30), (-20, 30), (-30, 30), (-30, 20), (-30, 10), (-30, 0)]
        rota = "{" + ",".join("{%d,%d,0,5}" % p for p in pts) + "}"
        for c in (guia, seg):
            c.carregar()
            c.lua("WBOT_CAVE_ROTA[1] = %s; if WBOT_CAVE_ACAO then WBOT_CAVE_ACAO[1] = nil end" % rota)
        seg.lua("WBOT_LigarDesligar()")
        chegou = None
        for _ in range(int(12 / 0.2)):
            w.passo(0.2)
            if chegou is None and math.hypot(guia.x - seg.x, guia.y - seg.y) <= 8:
                chegou = w.t
        r.checa(chegou is not None and chegou <= 8, "chegou perto dele em linha reta (t=%s)" % (
            "%.1f" % chegou if chegou else "nunca"))
        maxx = max(a[1] for a in seg.amostras)
        r.checa(maxx <= 3, "nao foi pela rota do leste (x maximo %.1f)" % maxx)
        # o seguido anda; o seguidor fica junto
        for dest in [(-25, -25), (-5, -30), (-28, -8)]:
            guia.destino = (1, dest[0], dest[1])
            for _ in range(int(15 / 0.2)):
                w.passo(0.2)
                if guia.destino is None:
                    break
        t0 = w.t
        sim.rodar(w, 6)
        f = frac_perto(guia, seg, 10, desde=t0 - 30)
        r.checa(f >= 0.7, "ficou a <= 10 dele enquanto ele andava (%.0f%% do tempo)" % (f * 100))
        maxx = max(a[1] for a in seg.amostras)
        r.checa(maxx <= 3, "nunca foi para o leste (x maximo %.1f)" % maxx)
        checa_erros(r, [seg])
    finally:
        w.fechar()
    return r


def follow_cave_longe():
    """v2.33 (relato do usuario): seguido longe dentro da cave = o seguidor ia e voltava sem parar ("manda seguir de novo
    antes de chegar ao proximo ponto"). Cave em U com pedra no meio (a reta bate na pedra); o seguido anda para la e para
    ca no outro braco. O seguidor tem de dar a volta pela rota da cave e ficar com ele."""
    r = Relatorio("Follow: seguido longe na cave (sem vai-e-volta)")
    w = sim.Mundo(15)
    try:
        w.paredes = [((-80, 20), (40, 20))]          # pedra entre os dois bracos (passagem em x 40-60)
        guia = w.add_char("Guia", x=-20, y=40, campos=CAMPOS)
        seg = w.add_char("Seguidor", x=0, y=0, campos=CAMPOS,
                         cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"})
        w.formar_time("Guia", ["Guia", "Seguidor"])
        pts = [(x, 0) for x in range(-10, 51, 10)] + [(50, y) for y in range(10, 41, 10)] +               [(x, 40) for x in range(40, -51, -10)]
        rota = "{" + ",".join("{%d,%d,0,5}" % p for p in pts) + "}"
        for c in (guia, seg):
            c.carregar()
            c.lua("WBOT_CAVE_ROTA[1] = %s; if WBOT_CAVE_ACAO then WBOT_CAVE_ACAO[1] = nil end" % rota)
        seg.lua("WBOT_LigarDesligar()")
        vai = [(10, 40), (-30, 40)]
        k = 0
        chegou = None
        for passo in range(int(110 / 0.2)):
            if guia.destino is None:
                guia.destino = (1, vai[k % 2][0], vai[k % 2][1])
                k += 1
            w.passo(0.2)
            if chegou is None and math.hypot(guia.x - seg.x, guia.y - seg.y) <= 15:
                chegou = w.t
        r.checa(chegou is not None and chegou <= 50, "seguidor chegou perto do seguido (t=%s)" % (
            "%.0f" % chegou if chegou else "nunca"))
        f = frac_perto(guia, seg, 15, desde=55)
        r.checa(f >= 0.7, "depois ficou a <= 15 dele em %.0f%% do tempo" % (f * 100))
        checa_erros(r, [seg])
    finally:
        w.fechar()
    return r


def follow_stone_city():
    """v2.33/v2.35/v2.36 (pedidos do usuario): o seguido vai para Stone City e eu estou longe = uso o Stone City Return
    Charm / Guild Token. v2.228: o Token (tecla K) vem primeiro; sem ele, o Charm (tecla J). Como no jogo (sim): montado nao usa, o uso leva 2 s e
    qualquer passo corta. 1a parte: com o Charm, comecando montado e andando: desce, para, usa uma vez e chega. 2a parte:
    sem Charm na bolsa: depois de 15 s usa o Token."""
    r = Relatorio("Follow: seguido em Stone City = Return Charm / Guild Token")
    for parte in (1, 2):
        w = sim.Mundo(16)
        try:
            if parte == 2:
                w.itens_sem.add(4034)
            guia = w.add_char("Guia", x=-900, y=-1100, campos=CAMPOS)
            seg = w.add_char("Seguidor", x=-904, y=-1100, campos=dict(CAMPOS, ebFollowCharm="J", ebFollowToken="K"),
                             cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotMontar": "1",
                                  "WBotFollowCharmOn": "1", "WBotFollowCharm": "J",
                                  "WBotFollowTokenOn": "1", "WBotFollowToken": "K"})
            w.formar_time("Guia", ["Guia", "Seguidor"])
            guia.carregar()
            seg.carregar()
            seg.lua("WBOT_LigarDesligar()")
            sim.rodar(w, 4)
            r.checa(not seg.usos, "parte %d: do lado dele: nao usa item (%s)" % (parte, seg.usos))
            seg.montado = True
            seg.destino = (1, -1000.0, -1100.0)                      # andando quando ele some
            guia.x, guia.y, guia.destino = 255.0, -500.0, None       # ele usou o Return Charm
            chegou, montado_ao_usar, n = None, [], 0
            for passo in range(int(70 / 0.2)):
                w.passo(0.2)
                if len(seg.usos) > n:
                    montado_ao_usar += [seg.montado] * (len(seg.usos) - n)
                    n = len(seg.usos)
                if chegou is None and seg.x > 0 and math.hypot(guia.x - seg.x, guia.y - seg.y) <= 15:
                    chegou = w.t
            cls = [u[1] for u in seg.usos]
            if parte == 1:
                r.checa(cls == [4034], "parte 1: um Guild Token so, sem Charm (%s)" % cls)
            else:
                r.checa(cls[:1] == [4034] and cls.count(1089) == 1, "parte 2: Token nao levou, depois o Charm (%s)" % cls)
            r.checa(w.itens_cortados == 0, "parte %d: nenhum uso cortado por movimento (%d)" % (parte, w.itens_cortados))
            r.checa(montado_ao_usar and not any(montado_ao_usar), "parte %d: desceu antes de usar (%s)" % (parte, montado_ao_usar))
            r.checa(chegou is not None, "parte %d: chegou nele em Stone City (t=%s)" % (parte, "%.0f" % chegou if chegou else "nunca"))
            log = open(os.path.join(w.dir, "wbot_follow_Seguidor.txt"), encoding="latin-1").read()
            r.checa("mounting to go after him" in log, "parte %d: montou de novo depois do item" % parte)
            checa_erros(r, [seg])
        finally:
            w.fechar()
    return r


def follow_item_moon_dragon():
    """v2.35 (pedido do usuario): o seguido foi para Moon Dragon Village (cena 17) e eu estou no world1 longe de Stone
    City = uso o item para Stone City (de la a Transport Fay leva a Moon Dragon Village). Perto de Stone City = nao usa."""
    r = Relatorio("Follow: seguido em Moon Dragon Village = item para Stone City")
    w = sim.Mundo(18)
    try:
        cfg = {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotFollowCharmOn": "1",
               "WBotFollowCharm": "J"}
        guia = w.add_char("Guia", x=-900, y=-1100, campos=CAMPOS)
        seg = w.add_char("Seguidor", x=-904, y=-1100, campos=dict(CAMPOS, ebFollowCharm="J"), cfg=dict(cfg))
        perto = w.add_char("Perto", x=190, y=-500, campos=dict(CAMPOS, ebFollowCharm="J"), cfg=dict(cfg))
        w.formar_time("Guia", ["Guia", "Seguidor", "Perto"])
        for c in (guia, seg, perto):
            c.nivel = 70                                      # as linhas para Moon Dragon Village pedem nivel 55-61
            c.carregar()
        seg.lua("WBOT_LigarDesligar()")
        perto.lua("WBOT_LigarDesligar()")
        guia.cena, guia.x, guia.y, guia.destino = 17, 1449.0, 1338.0, None   # Transport Fay de Moon Dragon Village
        sim.rodar(w, 8)
        r.checa([u[1] for u in seg.usos][:1] == [1089], "longe de Stone City: usou o Return Charm (%s)" % seg.usos)
        r.checa(not perto.usos, "em Stone City: nao usa item (%s)" % perto.usos)
        log = open(os.path.join(w.dir, "wbot_follow_Seguidor.txt"), encoding="latin-1").read()
        r.checa("via Stone City" in log, "log com o motivo (custo daqui x via Stone City)")
        checa_erros(r, [seg, perto])
    finally:
        w.fechar()
    return r


def interface2_teclas():
    """v2.34 (pedido do usuario): -interface2 = -interface + Lower Right Shortcut 10/11/12 = F8/F9/W, 2o espaco sem
    tecla. W ja usado pelo Pet Skill 2 (default_key_setting.dat) sai de la."""
    r = Relatorio("-interface2: teclas F8/F9/W")
    w = sim.Mundo(17)
    try:
        c = w.add_char("Teclas", campos=CAMPOS)
        c.carregar()
        c.lua("""
SIM_HK = {
  ["Shortcut(16,22)"] = {d = "$msg_shortcut64", k = {{0}, {0}}},
  ["Shortcut(16,23)"] = {d = "$msg_shortcut65", k = {{0}, {65}}},
  ["Shortcut(16,24)"] = {d = "$msg_shortcut66", k = {{0}, {0}}},
  ["PetShortcut(4)"]  = {d = "$msg_pet_hotkey_skill2", k = {{87}, {0}}},
  ["MainShortcut(1)"] = {d = "$msg_shortcut6", k = {{49}, {0}}},
  ["Shortcut(16,1)"]  = {d = "$msg_shortcut16", k = {{88, true}, {0}}},
}
SIM_HK_SALVO = 0
function uiHotkeyGetHotkeyGroupList()
  local evs = {} for ev in pairs(SIM_HK) do table.insert(evs, ev) end
  return {"g1"}, {g1 = evs}
end
function uiHotkeyGetHotkeyInfo(ev) return SIM_HK[ev] and SIM_HK[ev].d end
function uiHotkeyGetHotkeyCodeInfo(ev, i) local k = SIM_HK[ev].k[i + 1] return k[1], k[2] or false, false, false, "" end
function uiHotkeySetHotkeyCode(ev, i, code, s, c, a)
  for e, h in pairs(SIM_HK) do
    if e ~= ev and code ~= 0 then for j = 1, 2 do if h.k[j][1] == code and not h.k[j][2] then return false end end end
  end
  SIM_HK[ev].k[i + 1] = {code, s or nil} return true
end
function uiHotkeySave() SIM_HK_SALVO = SIM_HK_SALVO + 1 end
SIM_MSGS = {}
uiClientMsg = function(t) table.insert(SIM_MSGS, t) end
""")
        ok = c.L.eval("WBOT_Comando('-interface2')")
        r.checa(ok is True, "WBOT_Comando aceita -interface2")
        k = lambda ev, i: c.L.eval("SIM_HK['%s'].k[%d][1]" % (ev, i))
        r.checa(k("Shortcut(16,22)", 1) == 119 and k("Shortcut(16,22)", 2) == 0, "Lower Right 10 = F8, 2o vazio")
        r.checa(k("Shortcut(16,23)", 1) == 120 and k("Shortcut(16,23)", 2) == 0, "Lower Right 11 = F9, 2o vazio (era A)")
        r.checa(k("Shortcut(16,24)", 1) == 87 and k("Shortcut(16,24)", 2) == 0, "Lower Right 12 = W, 2o vazio")
        r.checa(k("PetShortcut(4)", 1) == 0, "W saiu do Pet Skill 2")
        r.checa(k("MainShortcut(1)", 1) == 49, "outras teclas iguais")
        r.checa(k("Shortcut(16,1)", 1) == 0, "-interface tambem aplicado (Main Hotkey Page1 sem tecla)")
        r.checa(c.L.eval("SIM_HK_SALVO") >= 2, "uiHotkeySave chamado")
        msgs = c.L.eval("table.concat(SIM_MSGS, ' | ')")
        r.checa("3 of 3 set" in msgs and "PetShortcut(4)" in msgs, "mensagens: %s" % msgs)
        r.checa(c.L.eval("WBOT_Comando('-interface')") is True, "-interface continua")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def janela_abas_e_caves():
    """v2.3: janela no layout do Shop: abas trocam a pagina (uma visivel), pagina Caves com cartoes paginados e as
    opcoes da cave escolhida (em branco sem escolha); escolher o modo grava o WBotCaveRun."""
    r = Relatorio("Janela: abas e pagina Caves")
    w = sim.Mundo(10)
    try:
        c = w.add_char("Janela", campos=CAMPOS)
        c.carregar()
        c.lua("WBOT_Alternar()")
        paginas = c.L.eval("(function() local t = {} for i, pg in ipairs(WBOT_PAGINAS) do t[i] = pg[1] end "
                           "return table.concat(t, ',') end)()")
        for chave in paginas.split(","):
            c.lua("WBOT_Pagina('%s')" % chave)
            vis = c.L.eval("(function() local t = {} for _, pg in ipairs(WBOT_PAGINAS) do "
                           "if SIM_WIDGET(pg[2])._visivel then table.insert(t, pg[1]) end end return table.concat(t, ',') end)()")
            r.checa(vis == chave, "aba %s: so a pagina dela visivel (%s)" % (chave, vis))
        r.checa(c.L.eval("WBOT_GetCfg('WBotPagina')") == paginas.split(",")[-1], "ultima aba salva (WBotPagina)")
        # v2.50: botao Camera: manda ligar/desligar explicito e sobrevive ao -wbotr; no Nimbus so avisa
        c.lua("SIM_W = {}; local f = uiSendTestEvent; function uiSendTestEvent(e) if string.find(e, '^WBOTW') then "
              "table.insert(SIM_W, e) else f(e) end end")
        c.lua("SIM_FORM = WBOT_Form(); WBOT_FORM_OBJ = nil; WBOT_CameraLivre()")
        r.checa(c.L.eval("table.getn(SIM_W)") == 0, "Camera no Nimbus: nao manda nada")
        c.lua("WBOT_FORM_OBJ = SIM_FORM; WBOT_CameraLivre(); WBOT_CameraLivre(); WBOT_CameraLivre()")
        r.checa(c.L.eval("table.concat(SIM_W, ',')") == "WBOTW1,WBOTW0,WBOTW1", "Camera: ON, OFF, ON")
        src = open(sim.BUNDLE, "rb").read().decode("latin-1")
        c.L.globals().SIM_CARREGAR(src, "@frm_wbot.lua")
        c.lua("WBOT_CameraLivre()")
        r.checa(c.L.eval("SIM_W[4]") == "WBOTW0", "Camera: depois do -wbotr sabe que estava ligada")
        # v2.5: nenhum controle fora do XML aparece (na v2.3 o Lua mostrava o fundo e o "-" da rota antiga, que ficavam
        # escondidos no canto da pagina Quest)
        import xml.etree.ElementTree as ET
        nomes_xml = set(e.get("Name") for e in ET.parse(os.path.join(AQUI, "..", "src", "frm_wbot.xml")).getroot().iter()
                        if e.get("Name"))
        # v2.6: cada espaco da grade "Never pick" que o Lua usa existe na janela
        nb = int(c.L.eval("WBOT_BLOQ_N"))
        falta = [i for i in range(1, nb + 1) if "btB%d" % i not in nomes_xml]
        r.checa(nb >= 60 and not falta, "grade Never pick: %d espacos no XML (faltam %s)" % (nb, falta or "nenhum"))
        # v2.8: Arrange junta os itens da grade no comeco, na mesma ordem
        c.lua("WBOT_SetCfg('WBotBloq', '3:111,7:222,40:333') WBOT_Bloq_Carregar() WBOT_Bloq_Arrumar()")
        arr = c.L.eval("WBOT_GetCfg('WBotBloq')")
        r.checa(arr == "1:111,2:222,3:333" and "btBArrumar" in nomes_xml, "Arrange: grade arrumada (%s)" % arr)
        # v2.7: cada caixa parte x cor da tabela Keep existe (arma 1 e assistente 2 incluidas)
        partes = c.L.eval("(function() local t = {} for _, p in ipairs(WBOT_EQ_PARTES) do table.insert(t, p[1]) end "
                          "return table.concat(t, ',') end)()")
        falta = ["cbE%s_%d" % (p, k) for p in partes.split(",") for k in range(4) if "cbE%s_%d" % (p, k) not in nomes_xml]
        r.checa("1" in partes.split(",") and "2" in partes.split(",") and not falta,
                "Keep: partes %s no XML (faltam %s)" % (partes, falta or "nenhuma"))
        # configuracao salva antes da v2.7 (sem "w12") nao pode apagar arma/assistente
        c.lua("WBOT_SetCfg('WBotEqK', 'v,3:0') WBOT_Eq_Carregar()")
        velho = c.L.eval("(WBOT_EQ.apaga[WBOT_Constante('EV_ITEM_TYPE_MAINTRUMP', 1)] == nil and "
                         "WBOT_EQ.apaga[WBOT_Constante('EV_ITEM_TYPE_SUBTRUMP', 2)] == nil and "
                         "WBOT_EQ.apaga[WBOT_Constante('EV_ITEM_TYPE_CLOTHING', 3)] ~= nil)")
        r.checa(velho is True, "Keep: config antiga mantem arma e assistente")
        c.lua("WBOT_SetCfg('WBotEqK', 'v,w12,3:0') WBOT_Eq_Carregar()")
        novo = c.L.eval("WBOT_EQ.apaga[WBOT_Constante('EV_ITEM_TYPE_MAINTRUMP', 1)] ~= nil")
        r.checa(novo is True, "Keep: config nova (w12) respeita arma desmarcada")
        for chave in paginas.split(","):
            c.lua("WBOT_Pagina('%s')" % chave)
            vis = c.L.eval("(function() local t = {} for _, n in ipairs(SIM_VISIVEIS()) do table.insert(t, n) end "
                           "return table.concat(t, ',') end)()") or ""
            jogo = {"btShortcut1", "btShortcut2", "btShortcut3"}   # controles do proprio jogo (barra de atalhos), nao do WBOT
            fora = sorted(n for n in vis.split(",") if n and n not in nomes_xml and n not in jogo)
            r.checa(not fora, "aba %s: nada visivel fora do XML %s" % (chave, fora or ""))
        c.lua("WBOT_Pagina('caves')")
        n = c.L.eval("table.getn(WBOT_CvLista())")
        pags = c.L.eval("WBOT_CvPaginas()")
        r.checa(n >= 20 and pags >= 2, "%d caves em %d paginas" % (n, pags))
        r.checa((c.L.eval("SIM_WIDGET('lbCvSel')._texto") or "") == "", "sem cave escolhida: coluna de opcoes em branco")
        t1 = c.L.eval("SIM_WIDGET('btCv1')._texto")
        r.checa(bool(t1) and "Lv" in t1, "cartao 1 com nivel e nome (%s)" % t1)
        c.lua("WBOT_CvPagina(1)")
        r.checa(c.L.eval("SIM_WIDGET('lbCvPag')._texto") == "2/%d" % pags, "PgDown vai para a pagina 2")
        c.lua("WBOT_CvPagina(-1)")
        # escolhe a Bamboo Valley (cena 19) pelo cartao e o modo Full
        idx = c.L.eval("(function() for i, cena in ipairs(WBOT_CvLista()) do if cena == 19 then return i end end end)()")
        pag, pos = (idx - 1) // 18 + 1, (idx - 1) % 18 + 1
        c.lua("WBOT.cvPag = %d; WBOT_CvCartao(%d)" % (pag, pos))
        r.checa("Bamboo" in (c.L.eval("SIM_WIDGET('lbCvSel')._texto") or ""), "cave escolhida no topo da 3a coluna")
        r.checa(c.L.eval("SIM_WIDGET('cbCvOp1')._visivel") is True, "modo da cave aparece")
        c.lua("local cb = SIM_WIDGET('cbCvOp1'); cb._marcado = true; WBOT_CvOpcao(cb, 1)")
        r.checa(c.L.eval("WBOT_GetCfg('WBotCaveRun')") == "19F", "modo escolhido gravado (WBotCaveRun = 19F)")
        # v2.15: Happiness Hall com 2 modos; o "QG (Normal cave)" troca a rota da cena 3 pela variante e evita o Zaton
        r.checa(c.L.eval("table.getn(WBOT_CvModos(3))") == 3, "Happiness Hall: 3 modos de cave run")
        # v2.224: modo da quest de guilda: Zaton (alvo da 478) nao e evitado; caixas da guilda na HH, escondidas noutra cave
        c.lua("WBOT_SetCfg('WBotCaveRun', '3G'); WBOT.caveRun = WBOT_CaveRunNovo(); WBOT_CaveVarSync()")
        ok = c.L.eval("WBOT_CAVE_ROTA[3].kill == WBOT_KILL['3G'] and table.getn(WBOT_CAVE_ROTA[3]) == table.getn(WBOT_KILL['3G'].pontos) "
                      "and not WBOT_RotaEvita(3, 'Zaton')")
        r.checa(ok is True, "guilda: rota da lista em uso, Zaton liberado")
        c.lua("WBOT.cvSel = 3; WBOT_CRDesenhar()")
        r.checa(c.L.eval("SIM_WIDGET('cbGqPega')._visivel") is True, "HH: caixas da guilda aparecem")
        c.lua("local cb = SIM_WIDGET('cbGqRep'); cb._marcado = true; WBOT_SetCfg('WBotCaveRun', ''); WBOT_GqClique(cb, 'WBotGqRep')")
        r.checa(c.L.eval("WBOT_GetCfg('WBotCaveRun') == '3G' and WBOT_GetCfg('WBotGqPega') == '1'") is True, "repetir marca o modo da HH e o pegar")
        c.lua("WBOT.cvSel = 19; WBOT_CRDesenhar()")
        r.checa(c.L.eval("SIM_WIDGET('cbGqPega')._visivel") is False, "Bamboo Valley: sem as caixas da guilda")
        c.lua("WBOT_SetCfg('WBotCaveRun', '3Q'); WBOT.caveRun = WBOT_CaveRunNovo(); WBOT_CaveVarSync()")
        ok = c.L.eval("(WBOT_CAVE_ROTA[3] == WBOT_CaveRotaEnxuta(WBOT_CAVE_VARIANTES['3Q'].rota)) and WBOT_CAVE_ROTA[3].direto and WBOT_RotaEvita(3, 'Zaton') "
                      "and WBOT_RotaEhChefe(3, 'Callet Head Young') and not WBOT_RotaEvita(3, 'Elite Callet')")
        r.checa(ok is True, "QG: rota da variante em uso, Head Young e boss, Zaton evitado")
        c.lua("WBOT.caveRun = nil; WBOT_CaveVarSync()")
        ok = c.L.eval("(WBOT_CAVE_ROTA[3] ~= WBOT_CAVE_VARIANTES['3Q'].rota) and not WBOT_RotaEvita(3, 'Zaton') "
                      "and not WBOT_RotaEhChefe(3, 'Callet Head Young') and WBOT_RotaEhChefe(3, 'Green Robe Master')")
        r.checa(ok is True, "sem o QG: rota padrao da HH de volta")
        c.lua("WBOT_SetCfg('WBotCaveRun', '19F')")
        c.lua("WBOT_Minimizar()")
        r.checa(c.L.eval("SIM_WIDGET('wbCaves')._visivel") is False, "minimizar esconde a pagina")
        r.checa(c.L.eval("SIM_WIDGET('lbEstadoMin')._visivel") is True, "minimizada: status no titulo")
        c.lua("WBOT_Minimizar()")
        r.checa(c.L.eval("SIM_WIDGET('wbCaves')._visivel") is True, "restaurar volta a pagina")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def coleta_objetos_chao():
    """v2.9: quest de pegar item de objeto no chao (estilo Wooden Box do Lost Book): chega em cima, a pe, e pega."""
    r = Relatorio("Coleta de objetos no chao")
    w = sim.Mundo(1)
    try:
        pts = [(30, 0), (34, 9), (26, 14), (40, -6)]
        # v2.16 (como no oficial): a lista de objetos volta vazia, o pacote nao pega; so o clique no centro com o
        # personagem em cima do ponto do spawn
        w.alcance_pacote = 0.0
        w.alcance_centro = 1.0
        for px, py in pts:
            w.add_objeto(7100, "Wooden Box", 1, px, py)
        w.add_quest_matar(30910, "Lost Book", 7100, "Wooden Box", 1, 32, 4, 3, npc_entrega=("Monk", 1, -10, 0))
        c = w.add_char("Coletor", campos=CAMPOS, cfg=dict(CFG_MONTA))
        c.montado = True
        c.carregar()
        xy = ", ".join("%d, %d" % p for p in pts)
        c.lua("WBOT_QCOLETA = WBOT_QCOLETA or {}; WBOT_QCOLETA[30910] = {{7100, 'Wooden Box', 1, {%s}}}" % xy)
        c.dar_quest(30910)
        c.lua("WBOT_QLigarDesligar()")
        sim.rodar(w, 120)
        r.checa(c.pegou >= 3, "pegou %d objetos (>= 3)" % c.pegou)
        r.checa(30910 in c.feitas or c.quests.get(30910, {}).get("feito", 0) >= 3,
                "objetivo da quest completo (%s)" % (c.quests.get(30910, {}).get("feito")))
        n, par = vai_e_volta(c)
        r.checa(n <= 30, "sem vai-e-volta de estado (%d trocas %s em 60 s)" % (n, par))
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def coleta_apanhando():
    """v2.11: apanhando durante a coleta: solta o objeto selecionado, mata quem bate e volta a pegar."""
    r = Relatorio("Coleta: se defende quando atacado")
    w = sim.Mundo(1)
    try:
        pts = [(30, 0), (34, 9), (26, 14)]
        w.alcance_pacote = 0.0
        w.alcance_centro = 1.0
        for px, py in pts:
            w.add_objeto(7100, "Wooden Box", 1, px, py)
        w.add_mob(7001, "Wild Wolf", 1, 36, 2, agressivo=12.0, dano=40)
        w.add_mob(7001, "Wild Wolf", 1, 30, 10, agressivo=12.0, dano=40)
        w.renascer = 300.0
        w.add_quest_matar(30910, "Lost Book", 7100, "Wooden Box", 1, 32, 4, 3, npc_entrega=("Monk", 1, -10, 0))
        c = w.add_char("Coletor", campos=CAMPOS)
        c.carregar()
        xy = ", ".join("%d, %d" % p for p in pts)
        c.lua("WBOT_QCOLETA = WBOT_QCOLETA or {}; WBOT_QCOLETA[30910] = {{7100, 'Wooden Box', 1, {%s}}}" % xy)
        c.dar_quest(30910)
        c.lua("WBOT_QLigarDesligar()")
        sim.rodar(w, 220)
        r.checa(c.mortes >= 2, "matou os %d lobos que atacaram (>= 2)" % c.mortes)
        r.checa(not c.morto, "vivo (HP %d)" % c.hp)
        r.checa(c.pegou >= 3, "pegou %d objetos (>= 3)" % c.pegou)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def coleta_spawn_fixo():
    """v2.14: objeto com spawn fixo conhecido (npclocation/npc.csv): vai direto ao ponto e pega, sem sondar."""
    r = Relatorio("Coleta: rota direta ao spawn fixo")
    w = sim.Mundo(1)
    try:
        w.alcance_pacote = 0.0
        w.alcance_centro = 1.0
        pts = [(30, 0), (44, 12), (20, 25), (55, -10)]
        for px, py in pts:
            w.add_objeto(7100, "Withered Grass Pile", 1, px, py)
        w.add_quest_matar(30912, "Grass", 7100, "Withered Grass Pile", 1, 30, 0, 4, npc_entrega=("Monk", 1, -10, 0))
        c = w.add_char("Coletor", campos=CAMPOS)
        c.carregar()
        xy = ", ".join("%d, %d" % p for p in pts)
        c.lua("WBOT_QCOLETA = WBOT_QCOLETA or {}; WBOT_QCOLETA[30912] = {{7100, 'Withered Grass Pile', 1, {%s}, 1}}" % xy)
        c.dar_quest(30912)
        c.lua("WBOT_QLigarDesligar()")
        sim.rodar(w, 90)
        r.checa(c.pegou >= 4, "pegou %d de 4 em 90 s (>= 4)" % c.pegou)
        estados = " ".join(str(e[1]) for e in getattr(c, "estados", []))
        r.checa("Locating" not in estados, "nao sondou (foi direto)")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def coleta_larga_quest():
    """v2.17: WBOT_COLETA_FALHAS cliques sem pegar nada = a quest sai das marcadas e o bot segue."""
    r = Relatorio("Coleta: larga a quest depois de muitas falhas")
    w = sim.Mundo(1)
    try:
        w.alcance_pacote = 0.0
        w.alcance_centro = 1.0
        w.add_objeto(7100, "Wooden Box", 1, 300, 300)        # longe de todos os pontos: nunca pega
        w.add_quest_matar(30913, "Nothing here", 7100, "Wooden Box", 1, 30, 0, 3, npc_entrega=("Monk", 1, -10, 0))
        c = w.add_char("Coletor", campos=CAMPOS)
        c.carregar()
        c.lua("WBOT_QCOLETA = WBOT_QCOLETA or {}; WBOT_QCOLETA[30913] = {{7100, 'Wooden Box', 1, {30, 0, 36, 4, 26, 8}, 1}}")
        c.lua("WBOT_COLETA_FALHAS = 4")
        c.dar_quest(30913)
        c.lua("WBOT_QLigarDesligar()")
        sim.rodar(w, 240)
        marcada = c.L.eval("(WBOT.qSel or {})[30913] == true")
        r.checa(marcada is False, "quest desmarcada depois de 4 pontos sem nada")
        cfg = c.L.eval("WBOT_GetCfg('WBotQSel') or ''") or ""
        r.checa("30913" not in cfg, "desmarcada tambem no cfg (%s)" % cfg)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def coleta_memoria():
    """v2.17: onde a coleta deu certo fica gravado (wbot_coleta_pontos.txt) e e visitado primeiro."""
    r = Relatorio("Coleta: memoria dos pontos exatos")
    w = sim.Mundo(1)
    try:
        w.alcance_pacote = 0.0
        w.alcance_centro = 1.0
        w.add_objeto(7100, "Fruit Bush", 1, 41, 7)        # nao esta na tabela: so na memoria
        w.add_quest_matar(30914, "Fruits", 7100, "Fruit Bush", 1, 30, 0, 1, npc_entrega=("Monk", 1, -10, 0))
        c = w.add_char("Coletor", campos=CAMPOS)
        c.carregar()
        arq = c.L.eval("WBOT_ColetaArq()")
        with open(arq, "w") as f:
            f.write("7100 1 41 7"+chr(10))
        c.lua("WBOT.colMem = nil")
        c.lua("WBOT_QCOLETA = WBOT_QCOLETA or {}; WBOT_QCOLETA[30914] = {{7100, 'Fruit Bush', 1, {10, 30, 60, -20}, 0}}")
        c.dar_quest(30914)
        c.lua("WBOT_QLigarDesligar()")
        sim.rodar(w, 40)
        r.checa(c.pegou >= 1, "pegou no ponto lembrado (%d)" % c.pegou)
        linhas = open(arq).read().split()
        r.checa(len(linhas) == 4, "ponto nao repetido no arquivo (%s)" % linhas)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def coleta_ao_lado():
    """v2.18: o personagem para do lado do objeto (print do usuario: a fruta a ~2 do personagem); o clique no centro nao
    pega, os cliques em volta pegam."""
    r = Relatorio("Coleta: objeto ao lado do ponto (cliques em volta)")
    w = sim.Mundo(1)
    try:
        w.alcance_pacote = 0.0
        w.alcance_centro = 1.0
        w.add_objeto(7100, "Wooden Box", 1, 30 - 2.5, 0)
        w.add_objeto(7100, "Wooden Box", 1, 44, 12 + 2.2)
        w.add_quest_matar(30915, "Boxes", 7100, "Wooden Box", 1, 30, 0, 2, npc_entrega=("Monk", 1, -10, 0))
        c = w.add_char("Coletor", campos=CAMPOS)
        c.carregar()
        c.lua("WBOT_QCOLETA = WBOT_QCOLETA or {}; WBOT_QCOLETA[30915] = {{7100, 'Wooden Box', 1, {30, 0, 44, 12}, 0}}")
        c.dar_quest(30915)
        c.lua("WBOT_QLigarDesligar()")
        sim.rodar(w, 120)
        r.checa(c.pegou >= 2, "pegou %d objetos ao lado dos pontos (>= 2)" % c.pegou)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def coleta_pulada():
    """v2.19 (pedido do usuario): quest de item no chao (WBOT_QCOLETA) e pulada mesmo marcada; a outra marcada e feita
    e a rota nao a oferece."""
    r = Relatorio("Quest de item no chao e pulada")
    w = sim.Mundo(1)
    try:
        w.alcance_pacote = 0.0
        w.alcance_centro = 1.0
        w.add_objeto(7100, "Wooden Box", 1, 30, 0)
        w.add_quest_matar(30916, "Boxes", 7100, "Wooden Box", 1, 30, 0, 1, npc_entrega=("Monk", 1, -10, 0))
        w.add_quest_matar(30917, "Wolves", 8001, "Forest Tree Man", 1, 20, 20, 2, npc_entrega=("Monk", 1, -10, 0))
        w.add_grupo(4, 8001, "Forest Tree Man", 1, 20, 20, raio=6)
        c = w.add_char("Coletor", campos=CAMPOS)
        c.carregar()
        c.lua("WBOT_QCOLETA = WBOT_QCOLETA or {}; WBOT_QCOLETA[30916] = {{7100, 'Wooden Box', 1, {30, 0}, 1}}")
        c.dar_quest(30916)
        c.dar_quest(30917)
        c.lua("WBOT_QLigarDesligar()")
        sim.rodar(w, 120)
        r.checa(c.pegou == 0, "nao foi pegar a caixa (%d)" % c.pegou)
        feito = 30917 in c.feitas or c.quests.get(30917, {}).get("feito", 0) >= 2
        r.checa(feito, "fez a outra quest marcada (%s)" % c.quests.get(30917, {}).get("feito"))
        ok = c.L.eval("WBOT_QProxTipoOk(30916) == false")
        r.checa(ok is True, "a quest route nao oferece a quest de item no chao")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def vigia_pega_loop():
    """O vigia (03_alvo) registra LOOP e bloqueia a fonte quando dois estados se alternam a cada tick."""
    r = Relatorio("Vigia de loop registra e bloqueia")
    w = sim.Mundo(6)
    try:
        w.add_mob(7001, "Wild Wolf", 1, 5, 0)
        c = w.add_char("Vigiado", campos=CAMPOS)
        c.carregar()
        c.lua("WBOT_LigarDesligar()")
        mob = list(w.mobs)[0]
        c.lua("WBOT_TESTE_ALT = 0")
        for k in range(int(25 / 0.2)):
            # dono do alvo "time:teste" e estados alternando entre ticks (o que o loop real fazia)
            c.lua("WBOT.alvoDono = {fonte = 'time:teste', prio = 70, id = %d, ate = WBOT_Agora() + 5}" % mob)
            c.L.globals().SIM_TICK(0.0)   # nao avanca o mundo: so para o vigia
            c.lua("WBOT_TESTE_ALT = 1 - WBOT_TESTE_ALT; WBOT.estadoTick = (WBOT_TESTE_ALT == 1) and 'Estado A' "
                  "or 'Estado B'; WBOT_Vigia(WBOT_Agora())")
            c.lua("WBOT.relogio = WBOT.relogio + 0.2")
        ult = c.L.eval("WBOT.vigia and WBOT.vigia.ultLoop and WBOT.vigia.ultLoop[2]")
        r.checa(ult is not None and "LOOP" in ult and "Estado" in ult, "LOOP registrado: %s" % ult)
        bloq = c.L.eval("WBOT.alvoBloq and WBOT.alvoBloq['time:teste'] ~= nil")
        r.checa(bool(bloq), "fonte time:teste bloqueada")
        log = open(os.path.join(w.dir, "wbot_follow_Vigiado.txt"), encoding="latin-1").read()
        r.checa("LOOP Estado A <-> Estado B" in log, "LOOP no wbot_follow_<nome>.txt")
        recusa = c.L.eval("WBOT_AlvoPedir(WBOT_Agora(), 'time:teste', 70, %d, 1.5, 'x')" % mob)
        r.checa(recusa is False, "pedido da fonte bloqueada recusado")
    finally:
        w.fechar()
    return r


def recarga_wbotr():
    """-wbotr: carregar o WBOT de novo no mesmo client (dofile de novo) e seguir funcionando, sem erro nem embrulho
    chamando embrulho (v1.37 congelava o client)."""
    r = Relatorio("Recarga (-wbotr) no mesmo client")
    w = sim.Mundo(7)
    try:
        w.add_grupo(6, 7001, "Wild Wolf", 1, 15, 0, raio=8)
        c = w.add_char("Recarga", campos=CAMPOS)
        c.carregar()
        c.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 20)
        src = open(sim.BUNDLE, "rb").read().decode("latin-1")
        caminho = os.path.join(w.dir, "frm_wbot.lua").replace("\\", "/")
        c.L.globals().SIM_CARREGAR(src, "@" + caminho)     # segunda carga
        c.L.globals().SIM_CARREGAR(src, "@" + caminho)     # terceira (o caso que congelava)
        c.lua("WBOT_LigarDesligar()")
        m0 = c.mortes
        sim.rodar(w, 60)
        r.checa(c.mortes > m0, "depois de recarregar continua matando (%d -> %d)" % (m0, c.mortes))
        auto = c.L.eval("WBOT_ChatOriginal ~= nil and WBOT_EhEmbrulho(WBOT_ChatOriginal)")
        r.checa(not auto, "original do chat nao e um embrulho do WBOT")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def caverun_abrir_npc_sem_talk():
    """v2.37 (pedido do usuario): abrir o dialogo do NPC de entrada COM O BOT, sem mudar o NPC (no 003 o Skull Herald
    tem Func vazio: a interacao pelo tipo nao abre). O bot alterna interacao / clique simulado em cima do NPC / pacote:
    vai para cima do NPC e o clique abre."""
    r = Relatorio("Cave run: abre o dialogo do NPC sem talk (clique em cima)")
    w = sim.Mundo(19)
    try:
        c = w.add_char("Entrada", x=-1203.0, y=-1995.0, campos=CAMPOS)
        npc = w.add_npc(4335, "Skull Herald", 1, -1206.0, -1997.0, so_clique=True)
        c.carregar()
        c.lua("WBOT.ligado = true; WBOT_TESTE_RUN = {cena = 4, nome = 'Fantasy Palace'}")
        abriu = None
        for passo in range(int(20 / 0.2)):
            w.passo(0.2)
            c.lua("WBOT_CaveRunEntrar(WBOT_Agora(), WBOT_TESTE_RUN, 4, {1, -1206, -1997, 'Skull Herald', 4335})")
            if abriu is None and getattr(c, "dialogo", None) is npc:
                abriu = w.t
        r.checa(abriu is not None, "dialogo aberto pelo clique em cima do NPC (t=%s)" % ("%.1f" % abriu if abriu else "nunca"))
        r.checa(math.hypot(c.x - npc["x"], c.y - npc["y"]) <= 1.5, "foi para cima do NPC (%.1f)" % math.hypot(c.x - npc["x"], c.y - npc["y"]))
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def caverun_abrir_npc_saida():
    """v2.44 (print do usuario no 003: "bot nao abre dialogo com npc de saida, mesma situacao do npc de entrada"): fim da
    rota da Fantasy Palace em 105,-195, Skull Herald de saida 4334 em 107,-195 (Func vazio: so o clique em cima abre).
    Antes o bot ficava a 2 e clicava dali (o centro da tela = o personagem, nao o NPC)."""
    r = Relatorio("Cave: abre o dialogo do NPC de saida (clique em cima)")
    w = sim.Mundo(23)
    try:
        c = w.add_char("Saida", cena=4, x=105.0, y=-195.0, campos=CAMPOS)
        npc = w.add_npc(4334, "Skull Herald", 4, 107.0, -195.0, so_clique=True)
        c.carregar()
        c.lua("WBOT.ligado = true")
        abriu = None
        for passo in range(int(25 / 0.2)):
            w.passo(0.2)
            c.lua("WBOT_QSairCave(WBOT_Agora(), 1, -1206, -1997)")
            if abriu is None and getattr(c, "dialogo", None) is npc:
                abriu = w.t
        r.checa(abriu is not None, "dialogo de saida aberto (t=%s)" % ("%.1f" % abriu if abriu else "nunca"))
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def cave_portao_ice_gate():
    """v2.38-v2.40 (testes do usuario na Fantasy Palace): "clicar com o direito na gate, esperar o cooldown dela, ela
    quebra, ai sim o player passa". Como no servidor (CAI_4352): o clique de abrir comeca a abertura, mexer corta, 5 s
    depois o portao some. No 003 a lista por tipo e o TAB nao pegam o portao: o bot clica na tela em volta do
    personagem. Parte 1: o clique seleciona o portao. Parte 2 (teste real da v2.39): o clique abre sem selecionar;
    o bot tem de perceber pela passagem (teste de andar) e seguir."""
    r = Relatorio("Cave: Ice Gate (clica, espera quebrar, passa)")
    for parte in (1, 2):
        w = sim.Mundo(20)
        try:
            w.renascer = 9999
            w.portao_seleciona = parte == 1
            w.esconder_tipos.add(4352)
            gate = w.add_mob(4352, "Ice Gate", 1, 0, 14, hp=10 ** 9, dano=0)
            gate.porta = True
            gate.tab = False
            w.portas.append((gate, ((-30, 14), (30, 14))))
            lobo = w.add_mob(7001, "Cruel Snow Beast", 1, 4, 3, hp=600, dano=15, agressivo=6)
            c = w.add_char("Portao", x=0, y=-20, campos=CAMPOS)
            c.carregar()
            rota = "{{0,-20,0,5},{0,0,0,5},{0,5,2,3,1,1},{0,30,0,5},{0,45,1,5}}"
            c.lua("WBOT_CAVE_ROTA[1] = %s; WBOT_CAVE_ACAO = WBOT_CAVE_ACAO or {}; "
                  "WBOT_CAVE_ACAO[1] = {{tipo = 'clicar', npc = 4352, nome = 'Ice Gate'}}" % rota)
            c.lua("WBOT_LigarDesligar(); WBOT.caveRun = {cena = 1, modo = 'F', nome = 'Teste', voltas = 0, dentro = false}")
            passou = None
            for passo in range(int(120 / 0.2)):
                w.passo(0.2)
                if passou is None and c.y > 25:
                    passou = w.t
            r.checa(w.portoes_abertos == 1, "parte %d: portao aberto (%d)" % (parte, w.portoes_abertos))
            if parte == 1:
                r.checa(w.portoes_cortados == 0, "parte 1: nenhuma abertura cortada por clique (%d)" % w.portoes_cortados)
            r.checa(not lobo.vivo, "parte %d: matou o monstro que atacou" % parte)
            r.checa(passou is not None, "parte %d: passou pelo portao (t=%s)" % (parte, "%.0f" % passou if passou else "nunca"))
            log = open(os.path.join(w.dir, "wbot_follow_Portao.txt"), encoding="latin-1").read()
            if parte == 1:
                r.checa("selected by the screen click" in log and "gone, path open" in log, "parte 1: achou pelo clique na tela e abriu")
            else:
                r.checa("walked through" in log, "parte 2: percebeu pela passagem")
            checa_erros(r, [c])
        finally:
            w.fechar()
    return r


def caverun_escolher_bosses():
    """v2.42 (pedido do usuario): escolher os bosses da Fantasy Palace. Virulent = 1a rota, Ice = 2a; Fire Boar / Evil
    Blade so passando pelas duas. A rota do cave run fica so com os trechos escolhidos."""
    r = Relatorio("Cave run: escolher os bosses (Fantasy Palace)")
    w = sim.Mundo(21)
    try:
        c = w.add_char("Bosses", campos=CAMPOS)
        c.carregar()
        resumo = """(function()
          WBOT_CaveVarSync()
          local r, a = WBOT_CAVE_ROTA[4], WBOT_CAVE_ACAO[4]
          local t = {}
          for _, p in ipairs(r) do
            if p[3] == 2 then local ac = a[p[6]] table.insert(t, (ac.tipo == 'boss' and 'B' or (ac.tipo == 'transporte' and 'T' or 'K')) .. ac.npc) end
          end
          return table.getn(r) .. ':' .. table.concat(t, ',')
        end)()"""
        c.lua("WBOT_SetCfg('WBotCaveRun', '4F'); WBOT.caveRun = WBOT_CaveRunNovo()")
        todos = c.L.eval(resumo)
        r.checa("B4325" in todos and "B4324" in todos and "B4326" in todos and "B4323" in todos, "todos: rota completa (%s)" % todos)
        c.lua("WBOT_SetCfg('WBotBoss4', '1000')")
        so_v = c.L.eval(resumo)
        r.checa("B4325" in so_v and "T4368" in so_v and "B4324" not in so_v and "4351" not in so_v, "so Virulent: trecho 1 (%s)" % so_v)
        c.lua("WBOT_SetCfg('WBotBoss4', '0100')")
        so_i = c.L.eval(resumo)
        r.checa(so_i.split(':')[1].startswith('K4352') and "B4325" not in so_i and "T4367" in so_i and "4351" not in so_i,
                "so Ice: comeca no trecho 2 (%s)" % so_i)
        # Evil Blade marcado: marca Virulent e Ice; Fire Boar fica de fora (vira passagem)
        c.lua("WBOT.cvSel = 4; WBOT_SetCfg('WBotBoss4', '0100'); WBOT_CvBoss({getChecked = function() return true end}, 4)")
        sel = c.L.eval("WBOT_GetCfg('WBotBoss4')")
        r.checa(sel == "1101", "Evil Blade marca Virulent e Ice (%s)" % sel)
        evil = c.L.eval(resumo)
        r.checa("B4325" in evil and "B4324" in evil and "B4323" in evil and "B4326" not in evil and "K4351" in evil,
                "Evil Blade: os 3 trechos, Fire Boar so passa (%s)" % evil)
        c.lua("WBOT_CvBoss({getChecked = function() return false end}, 1)")
        r.checa(c.L.eval("WBOT_GetCfg('WBotBoss4')") == "0100", "desmarcar Virulent desmarca Evil Blade (%s)" % c.L.eval("WBOT_GetCfg('WBotBoss4')"))
        c.lua("WBOT.caveRun = nil; WBOT_CaveVarSync()")
        r.checa(c.L.eval(resumo) == todos, "fora do cave run: rota completa de volta")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def caverun_speed_mob_atras_da_parede():
    """v2.43 (print do usuario no speed run da Fantasy Palace, Inner Hall 152,444): no ultimo ponto antes do boss o bot
    mata os mobs dali e vai ao boss; o TAB pegava sempre um mob do outro lado da parede e o ponto nunca acabava (mais de
    1 min). Aqui: um mob perto (mata), um atras de uma parede (nao chega: ignora e segue) e o boss (mata)."""
    r = Relatorio("Cave run: ponto de caca com mob atras da parede")
    w = sim.Mundo(22)
    try:
        w.renascer = 9999
        w.paredes = [((8, -5), (8, 40))]
        longe = w.add_mob(7002, "Powerful Fantasy Guard", 1, 16, 12, hp=500, dano=10)
        perto = w.add_mob(7001, "Cruel Snow Beast", 1, -3, 13, hp=400, dano=15)
        boss = w.add_mob(4323, "Evil Blade", 1, 0, 34, hp=1500, dano=20)
        c = w.add_char("Speed", x=0, y=-5, campos=CAMPOS)
        c.carregar()
        c.lua("WBOT_CAVE_ROTA[1] = {{0,-5,0,5},{0,10,1,5},{0,24,0,5},{0,31,2,3,1,1},{0,45,0,5}}; "
              "WBOT_CAVE_ACAO = WBOT_CAVE_ACAO or {}; WBOT_CAVE_ACAO[1] = {{tipo = 'boss', npc = 4323, nome = 'Evil Blade', "
              "chefe = 4323, chefe_nome = 'Evil Blade', pos = {0, 34}}}")
        c.lua("WBOT_LigarDesligar(); WBOT.caveRun = {cena = 1, modo = 'S', nome = 'Teste', voltas = 0, dentro = false}")
        morto = None
        for passo in range(int(120 / 0.2)):
            w.passo(0.2)
            if morto is None and not boss.vivo:
                morto = w.t
        r.checa(not perto.vivo, "matou o mob do ponto de caca")
        r.checa(longe.dano_de.get("Speed", 0) == 0, "nao chegou no mob atras da parede (dano %d)" % longe.dano_de.get("Speed", 0))
        r.checa(morto is not None and morto <= 70, "foi ao boss e matou (t=%s)" % ("%.0f" % morto if morto else "nunca"))
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def caverun_falar_entrada():
    """v2.22: cave run (sem o modo Quest) falando com o NPC de entrada: WBOT.qProxFalar nil derrubava o tick
    ("frm_wbot.lua:2919: attempt to compare number with nil", Fantasy Palace). Aba Caves: Fantasy Palace na lista e
    "Only with route" so com as caves com rota."""
    r = Relatorio("Cave run: falar com o NPC da entrada")
    w = sim.Mundo(11)
    try:
        c = w.add_char("Entrada", campos=CAMPOS)
        c.carregar()
        c.lua("WBOT.qProxFalar = nil")
        erro = c.L.eval("(function() local ok, e = pcall(WBOT_QFalar, WBOT_Agora(), 'Skull Herald', 4335) "
                        "if ok then return '' end return tostring(e) end)()")
        r.checa(erro == "", "WBOT_QFalar sem o modo Quest sem erro (%s)" % (erro or "ok"))
        lista = c.L.eval("(function() local t = {} for _, x in ipairs(WBOT_CvLista()) do table.insert(t, x) end "
                         "return ',' .. table.concat(t, ',') .. ',' end)()")
        r.checa(",4," in lista, "Fantasy Palace (cena 4) na lista de caves")
        c.lua("WBOT_CvSoRota({getChecked = function() return true end})")
        so = c.L.eval("(function() local t = {} for _, x in ipairs(WBOT_CvLista()) do "
                      "if WBOT_CAVE_ROTA[x] == nil then return 'sem rota: ' .. x end table.insert(t, x) end "
                      "return table.getn(t) end)()")
        r.checa(so == 7, "Only with route: %s caves" % so)
        # v2.30: Devil Realm (cena 33): entrada conhecida, rota comeca no 1o ponto, transporte escolhe o link da lista
        dr = c.L.eval("(function() local e = WBOT_CAVES[33] and WBOT_CAVES[33][1] if not e then return 'sem entrada' end "
                      "local i = WBOT_RotaPerto(WBOT_CAVE_ROTA[33], 468, 346, table.getn(WBOT_CAVE_ROTA[33]), 1) "
                      "return e[2] .. ' ' .. e[4] .. ' ' .. i .. ' ' .. table.getn(WBOT_CvModos(33)) end)()")
        r.checa(dr == "11096 32 1 1", "Devil Realm: entrada 11096 na cena 32, rota do ponto 1, 1 modo (%s)" % dr)
        c.lua("WBOT.ligado = true; WBOT.caveRun = {cena = 33}; WBOT.qRotaTransp = {ate = WBOT_Agora() + 8, i = 1, "
              "links = {'pilar2', 'traffic2'}}; WBOT_DR_POST = nil; WBOT_FILA_ORIG = WBOT_Fila; "
              "WBOT_Fila = function(f) local o = uiPost uiPost = function(l) WBOT_DR_POST = l end f() uiPost = o end")
        c.lua("""WBOT_QEvento('event_interactive_with_npc', {0, '<Item text=\"a\" hlink=\"String:NpcDialog:pilar1\" />'
              .. '<Item text=\"b\" hlink=\"String:NpcDialog:pilar2\" />'})""")
        post = c.L.eval("WBOT_DR_POST")
        c.lua("WBOT_Fila = WBOT_FILA_ORIG; WBOT.ligado = false; WBOT.caveRun = nil")
        r.checa(post == "NpcDialog:pilar2", "Teleport Pillar 3838: clicou o 2o link (%s)" % post)
        # v2.24: Speed run da Fantasy Palace = rota extra "4S" (so o ultimo ponto de caca antes de cada boss)
        c.lua("WBOT_SetCfg('WBotCaveRun', '4S'); WBOT.caveRun = WBOT_CaveRunNovo(); WBOT_CaveVarSync()")
        ok = c.L.eval("(function() local r = WBOT_CAVE_ROTA[4] if r ~= WBOT_CAVE_VARIANTES['4S'].rota then return 'rota' end "
                      "local n = 0 for _, p in ipairs(r) do if p[3] == 1 then n = n + 1 end end "
                      "return n .. ' ' .. table.getn(WBOT_CvModos(4)) end)()")
        r.checa(ok == "5 2", "Fantasy Palace: speed run com 5 pontos de caca e 2 modos (%s)" % ok)
        c.lua("WBOT.caveRun = nil; WBOT_CaveVarSync()")
        n_full = c.L.eval("(function() local n = 0 for _, p in ipairs(WBOT_CAVE_ROTA[4]) do if p[3] == 1 then n = n + 1 end end return n end)()")
        r.checa(n_full >= 30, "sem o speed run: rota QG completa de volta (%s pontos de caca)" % n_full)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def montado_procura_alvo():
    """v2.23 (pedido do usuario): so desce da montaria com alvo (vivo) ou apanhando; sem alvo procura montado. Na volta
    ao ponto (caminho) monta de novo."""
    r = Relatorio("Montaria: so desce com alvo")
    w = sim.Mundo(12)
    try:
        c = w.add_char("Montado", campos=CAMPOS, cfg=CFG_MONTA)
        c.montado = True
        c.carregar()
        c.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 12)
        a_pe = sum(1 for a in c.amostras if not a[4])
        r.checa(a_pe == 0, "sem alvo ficou montado (%d amostras a pe)" % a_pe)
        w.add_grupo(4, 7001, "Wild Wolf", 1, 15, 0, raio=6)
        sim.rodar(w, 90)
        r.checa(c.mortes >= 3, "com alvo desceu e matou %d (>= 3)" % c.mortes)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def cave_time_so_quem_roda():
    """v2.25 (log do usuario na Fantasy Palace): o lider esperou 40 s em cada acao da rota por um membro do time com o
    WBOT carregado na entrada da cave mas sem rodar a rota (wbot_luta_<nome>.txt com cena/ponto 0 0). So conta quem
    esta na rota dessa cave."""
    r = Relatorio("Time na cave: lider so espera quem roda a rota")
    w = sim.Mundo(13)
    try:
        lider = w.add_char("Lider", campos=CAMPOS)
        parado = w.add_char("Parado", x=5, y=0, campos=CAMPOS)
        w.formar_time("Lider", ["Lider", "Parado"])
        lider.carregar()
        parado.carregar()
        arq = os.path.join(w.dir, "wbot_luta_Parado.txt")
        def gravar(linha):
            with open(arq, "w") as f:
                f.write(linha)
        gravar("100 0 1 5 0 0 0 0 0 0 0")          # WBOT carregado, fora da rota
        n = lider.L.eval("(function() local p, l, m = WBOT_CaveTime(WBOT_Agora(), 1) "
                         "if m == nil then return 0 end return table.getn(m) end)()")
        r.checa(n == 0, "membro sem rota nao conta (%s)" % n)
        gravar("101 0 1 5 0 0 0 0 0 1 7")          # rodando a rota da cena 1, ponto 7
        n = lider.L.eval("(function() local p, l, m = WBOT_CaveTime(WBOT_Agora() + 1, 1) "
                         "if m == nil then return 0 end return table.getn(m) end)()")
        r.checa(n == 1, "membro na rota conta (%s)" % n)
        # v2.27: "Wait for team members" desmarcada = o lider nao espera (membro na rota longe do ponto)
        esp = lider.L.eval("(function() local p, l, m = WBOT_CaveTime(WBOT_Agora() + 1, 1) "
                           "return WBOT_SyncEspera(WBOT_Agora(), {i = 1}, m, 1, {200, 200}) end)()")
        lider.lua("WBOT_SetCfg('WBotEsperaTime', '0')")
        nao = lider.L.eval("(function() local p, l, m = WBOT_CaveTime(WBOT_Agora() + 1, 1) "
                           "return WBOT_SyncEspera(WBOT_Agora(), {i = 1}, m, 1, {200, 200}) end)()")
        r.checa(esp is True and nao is False, "Wait for team members: espera marcada (%s), nao espera desmarcada (%s)" % (esp, nao))
        checa_erros(r, [lider, parado])
    finally:
        w.fechar()
    return r


def cave_time_ajuda_em_combate():
    """v2.32 (pedido do usuario): na rota da cave o personagem seguia a rota sem olhar se alguem do time estava em
    combate. Lider e membro rodando a rota (pontos de passagem); um lobo agressivo pega o membro que ficou atras. O lider
    tem de parar e ajudar (bater no lobo) antes de seguir; o membro luta mesmo num ponto de passagem."""
    r = Relatorio("Time na cave: para e ajuda quem esta em combate")
    w = sim.Mundo(14)
    try:
        lider = w.add_char("Lider", x=12, y=0, campos=CAMPOS)
        membro = w.add_char("Membro", x=0, y=0, campos=CAMPOS)
        w.formar_time("Lider", ["Lider", "Membro"])
        lobo = w.add_mob(7001, "Wild Wolf", 1, -2, 3, hp=1500, dano=20, agressivo=5, vel=7)   # mais rapido que a pe
        rota = "{" + ",".join("{%d,0,%d,5}" % (x, 1 if x == 200 else 0) for x in range(0, 201, 10)) + "}"
        for c in (lider, membro):
            c.carregar()
            c.lua("WBOT_CAVE_ROTA[1] = %s; if WBOT_CAVE_ACAO then WBOT_CAVE_ACAO[1] = nil end" % rota)
            c.lua("WBOT_LigarDesligar(); WBOT.caveRun = {cena = 1, modo = 'F', nome = 'Teste', voltas = 0, dentro = false}")
        sim.rodar(w, 40)
        r.checa(lobo.dano_de.get("Lider", 0) > 0, "lider bateu no lobo do membro (dano %d)" % lobo.dano_de.get("Lider", 0))
        r.checa(lobo.dano_de.get("Membro", 0) > 0, "membro lutou com o lobo (dano %d)" % lobo.dano_de.get("Membro", 0))
        r.checa(not lobo.vivo, "lobo morto")
        r.checa(not membro.morto, "membro vivo")
        sim.rodar(w, 60)
        r.checa(lider.x > 120 and membro.x > 100, "depois seguiram a rota (lider x %.0f, membro x %.0f)" % (lider.x, membro.x))
        checa_erros(r, [lider, membro])
    finally:
        w.fechar()
    return r


def _reset_char(w, nome, cena=4, x=105, y=-195, caixa="1", run=True):
    c = w.add_char(nome, cena=cena, x=x, y=y, campos=CAMPOS, cfg={"WBotCaveReset": caixa})
    c.carregar()
    c.lua("WBOT_SetCfg('WBotCaveReset', '%s')" % caixa)
    if run:
        c.lua("WBOT_SetCfg('WBotCaveRun', '4F'); WBOT_LigarDesligar(); WBOT.caveFim = {[4] = WBOT_Agora() + 9999}")
        c.lua("function WBOT_SairComVida() return false end")
    return c


def _fora(c):
    c.cena, c.x, c.y, c.destino = 1, -1206.0, -1994.0, None


def reset_cave_solo():
    """v2.49: sem time espera 65 s FORA da cave (modo full nao para) e so depois fala com o NPC de entrada."""
    r = Relatorio("Reset cave: sem time (65 s fora)")
    w = sim.Mundo(24)
    try:
        c = _reset_char(w, "Solo")
        npc = w.add_npc(4335, "Skull Herald", 1, -1206.0, -1997.0)
        sim.rodar(w, 3)
        _fora(c)
        c.dialogo = None
        t0, abriu = w.t, None
        for _ in range(int(100 / 0.2)):
            w.passo(0.2)
            if abriu is None and getattr(c, "dialogo", None) is npc:
                abriu = w.t - t0
        r.checa(abriu is not None and 64 <= abriu <= 80, "dialogo da entrada aberto %s s depois de sair" % abriu)
        r.checa(c.L.eval("WBOT.ligado") is True, "modo full continua ligado")
        r.checa(not w.convites and not w.saidas_time, "sem mexer em time")
        checa_erros(r, [c])
        # sem a caixa: o modo full para como antes
        d = _reset_char(w, "SemCaixa", caixa="0")
        sim.rodar(w, 3)
        _fora(d)
        sim.rodar(w, 3)
        r.checa(d.L.eval("WBOT.ligado") is not True, "caixa desmarcada: full para como antes")
    finally:
        w.fechar()
    return r


def reset_cave_time():
    """v2.49: time de 3 (lider e um membro no cave run, um membro com o bot parado): ninguem sai do time com alguem na
    cave; todos saem; o lider so convida com todos fora; o time volta igual. Duas voltas."""
    r = Relatorio("Reset cave: time de 3, duas voltas")
    w = sim.Mundo(25)
    try:
        l = _reset_char(w, "Lider")
        m = _reset_char(w, "Membro")
        f = _reset_char(w, "Parado", run=False)
        w.formar_time("Lider", ["Lider", "Membro", "Parado"])
        for volta in (1, 2):
            for c in (l, m, f):
                c.cena, c.x, c.y = 4, 105.0, -195.0
            for c in (l, m):
                c.lua("WBOT.caveFim = {[4] = WBOT_Agora() + 9999}")
            sim.rodar(w, 4)
            w.saidas_time, w.convites = [], []
            _fora(l)
            sim.rodar(w, 5)
            _fora(m)
            sim.rodar(w, 8)
            r.checa(not w.saidas_time and l.time is not None, "volta %d: um na cave = ninguem sai do time" % volta)
            _fora(f)
            vazio = None
            for _ in range(int(40 / 0.2)):
                w.passo(0.2)
                if vazio is None and not (l.time or m.time or f.time):
                    vazio = w.t
            r.checa(vazio is not None, "volta %d: todos sairam do time" % volta)
            r.checa(w.convites and vazio and w.convites[0][0] >= round(vazio, 1), "volta %d: convite so depois (%s)" % (volta, w.convites[:1]))
            r.checa(l.time == ["Lider", "Membro", "Parado"] and f.lider == "Lider", "volta %d: time de volta, mesma ordem (%s)" % (volta, l.time))
            r.checa(all(c.armado == 0 for c in (m, f)), "volta %d: aceite desarmado" % volta)
            r.checa(l.L.eval("WBOT.reset == nil") and m.L.eval("WBOT.reset == nil") and f.L.eval("WBOT.reset == nil"), "volta %d: reset terminou" % volta)
        r.checa(l.L.eval("WBOT.ligado") is True, "lider segue o cave run")
        checa_erros(r, [l, m, f])
    finally:
        w.fechar()
    return r


def reset_cave_recusas():
    """v2.49: membro com a caixa desmarcada nao sai do time; convite de outra pessoa nao e aceito; sem o patch novo o
    lider nao fica preso para sempre (para e avisa) e nao entra de novo na cave."""
    r = Relatorio("Reset cave: recusas e falhas")
    w = sim.Mundo(26)
    try:
        l = _reset_char(w, "Lider")
        m = _reset_char(w, "Membro", caixa="0", run=False)
        w.formar_time("Lider", ["Lider", "Membro"])
        sim.rodar(w, 4)
        _fora(l)
        _fora(m)
        w.patch_time = False
        x = w.add_char("Estranho", cena=1, campos=CAMPOS)
        x.carregar()
        m.armado = l.evid
        sim.rodar(w, 60)
        r.checa(not [s for s in w.saidas_time if s[1] == "Membro"], "caixa desmarcada: membro nao sai")
        m.time = m.lider = None
        x.L.execute("uiTeamInviteByName('Membro')")
        r.checa(m.time is None, "convite de outra pessoa nao e aceito")
        sim.rodar(w, 280)
        r.checa(l.L.eval("WBOT.ligado") is not True and l.L.eval("WBOT.reset == nil"), "lider para depois do limite")
        checa_erros(r, [l, m])
    finally:
        w.fechar()
    return r


def quest_bc_mystic_key():
    """v2.49 (log do Char15: "No target known: Mystic Key"): a 1338 nao tem alvo; o bot tem de ir a entrada da BC e abrir o
    dialogo do Skull Herald 4484 pelo id, mesmo cercado de gente (o clique na tela nao acerta o NPC)."""
    r = Relatorio("Quest: Mystic Key vai a entrada da BC (NPC cercado)")
    w = sim.Mundo(27)
    try:
        w.add_quest_matar(1338, "Mystic Key", 999999, "", 1, 0, 0, 1, ("Madam Golden Whisk", 1, 1363, -436))
        w.alcance_npc_clique = 0.0          # gente em cima: o clique nao pega o NPC
        npc = w.add_npc(4484, "Skull Herald", 1, 1396.0, -635.0)
        c = w.add_char("Char15", x=1380, y=-620, campos=CAMPOS)
        c.carregar()
        q = dict(w.quests[1338])
        q["feito"] = 0
        c.quests[1338] = q
        c.L.execute("local f = WBOT_QAnalisar; function WBOT_QAnalisar(id) local r = f(id); if id == 1338 then r.obj = {} end; return r end")
        c.lua("WBOT_SetCfg('WBotQSel', '1338'); WBOT_QLigarDesligar()")
        abriu = None
        for _ in range(int(40 / 0.2)):
            w.passo(0.2)
            if abriu is None and getattr(c, "dialogo", None) is npc:
                abriu = w.t
        r.checa(abriu is not None, "dialogo da entrada aberto (t=%s, %s)" % (abriu, c.ultimo_estado))
        # NPC que so responde ao pacote pelo id
        w2 = sim.Mundo(28)
        c2 = w2.add_char("Cerco", x=1396, y=-633, campos=CAMPOS)
        n2 = w2.add_npc(4484, "Skull Herald", 1, 1396.0, -635.0)
        w2.alcance_npc_clique = 0.0
        c2.carregar()
        c2.L.execute("uiUserHelpInteractiveByClassId = function() end")
        c2.lua("WBOT.ligado = true; WBOT_TESTE_RUN = {cena = 8, nome = 'BC'}")
        for _ in range(60):
            w2.passo(0.2)
            c2.lua("WBOT_CaveRunEntrar(WBOT_Agora(), WBOT_TESTE_RUN, 8, {1, 1396, -635, 'Skull Herald', 4484})")
        r.checa(getattr(c2, "dialogo", None) is n2, "so o pacote pelo id: abriu")
        r.checa("8" in c.L.eval("(function() local s = ''; for _, x in ipairs(WBOT_CvLista()) do s = s .. ' ' .. x end return s end)()").split(), "BC na lista de caves")
        c.lua("WBOT_SetCfg('WBotCvSoRota', '1')")
        r.checa("8" in c.L.eval("(function() local s = ''; for _, x in ipairs(WBOT_CvLista()) do s = s .. ' ' .. x end return s end)()").split(), "BC no 'Only with route'")
        checa_erros(r, [c])
        w2.fechar()
    finally:
        w.fechar()
    return r


def bestiario():
    """v2.54: Bestiary: mortes, ouro e drops do corpo vao para o arquivo comum; a aba lista o mob com a ficha."""
    r = Relatorio("Bestiary: mortes, ouro e drops")
    w = sim.Mundo(1)
    try:
        w.add_grupo(8, 7001, "Wild Wolf", 1, 20, 0, raio=10)
        c = w.add_char("Best", campos=CAMPOS)
        c.carregar()
        c.lua("EV_NPC_BODY_DROP_TYPE_GOLD = 1; EV_NPC_BODY_DROP_TYPE_ITEM = 2; SIM_CORPOS = {} "
              "function uiLootBody_GetViewItemInfo(id) SIM_CORPOS[id] = true; return 2, {{Id = 1, Type = 1, Gold = 12345}, {Id = 2, Type = 2}} end "
              "function uiLootBody_GetBodyItemInfo(id, d) return 'ic_fur', 'Wolf Fur' end "
              "function uiLootBody_LootOne() end "
              "WBOT_SetCfg('WBotLoot', '1'); WBOT_LootCarregar()")
        c.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 120)
        c.lua("WBOT_BestGravar(WBOT.relogio, true)")
        mortes = int(c.L.eval("(WBOT_BestEstado().mobs['Wild Wolf'] or {kills = 0}).kills"))
        corpos = int(c.L.eval("(function() local n = 0 for _ in pairs(SIM_CORPOS) do n = n + 1 end return n end)()"))
        r.checa(mortes >= 4, "mortes contadas %d (matou %d)" % (mortes, c.mortes))
        r.checa(corpos >= 3, "corpos abertos %d" % corpos)
        gn = int(c.L.eval("WBOT_BestEstado().mobs['Wild Wolf'].gn"))
        dn = int(c.L.eval("WBOT_BestEstado().mobs['Wild Wolf'].drops['Wolf Fur'].n"))
        r.checa(gn == corpos and dn == corpos, "ouro %d e Wolf Fur %d por corpo" % (gn, dn))
        c.lua("WBOT_Alternar(); WBOT_Pagina('best')")
        r.checa(c.L.eval("SIM_WIDGET('wbBest')._visivel") is True, "aba Bestiary abre")
        # v2.102: na vista All chars a area aparece sem visitar; na This char so depois de visitar
        ta0 = c.L.eval("SIM_WIDGET('btBs1')._texto or ''")
        r.checa("Outside Black Wind Camp" in str(ta0), "v2.102: All chars mostra a area sem visitar: %s" % ta0)
        c.lua("WBOT.bestVer = 'eu'; WBOT_BestDesenhar()")
        vis = c.L.eval("SIM_WIDGET('btBs1')._visivel")
        r.checa(vis is not True, "v2.60: This char: area do spawn (Outside Black Wind Camp) escondida antes de visitar")
        c.lua("WBOT.bestVer = 'todos'; WBOT_BestVisitas()['Outside Black Wind Camp'] = true; WBOT_BestDesenhar()")
        ta = c.L.eval("SIM_WIDGET('btBs1')._texto or ''")
        r.checa("Outside Black Wind Camp (1)" in str(ta), "v2.60: area do spawn depois de visitar: %s" % ta)
        c.lua("WBOT_BestLinha(1); WBOT_BestLinha(1)")   # abre a area, depois o mob
        t1 = c.L.eval("SIM_WIDGET('btBs1')._texto or ''")
        r.checa("Wild Wolf" in str(t1), "lista: %s" % t1)
        ouro = (c.L.eval("SIM_WIDGET('lbBsGold')._texto"), c.L.eval("SIM_WIDGET('lbBsSilver')._texto"),
                c.L.eval("SIM_WIDGET('lbBsCopper')._texto"))
        r.checa(tuple(str(x) for x in ouro) == ("1", "23", "45"), "caixa de dinheiro 12345 = %s" % (ouro,))
        vida = c.L.eval("SIM_WIDGET('lbBsL2')._texto")
        r.checa("?" not in str(vida), "ficha da tabela: %s" % vida)
        # arquivo comum: outro personagem le e soma
        d = c.L.eval("WBOT_CFG_DIR")
        txt = open(os.path.join(str(d), "wbot_bestiario.txt"), encoding="latin-1").read()
        r.checa("M	Wild Wolf	" in txt and "D	Wild Wolf	Wolf Fur	" in txt, "arquivo wbot_bestiario.txt gravado")
        c.lua("WBOT.best = nil; WBOT_BestAplicar(function(B) WBOT_BestMob(B, 'Wild Wolf').kills = WBOT_BestMob(B, 'Wild Wolf').kills + 1 end); WBOT_BestGravar(0, true); WBOT.best = nil")
        m2 = int(c.L.eval("WBOT_BestEstado().mobs['Wild Wolf'].kills"))
        r.checa(m2 == mortes + 1, "soma no arquivo sem perder (%d -> %d)" % (mortes, m2))
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r

def cyclopedia():
    """v2.119 (pedido do usuario): aba Cyclopedia: itens por categoria (m_Type), busca, nivel, parte da armadura,
    detalhe com icone/descricao/quests e quem dropa (dados + Bestiary); clicar num mob visto abre o Bestiary."""
    r = Relatorio("Cyclopedia: categorias, busca, quests, drops e Bestiary")
    w = sim.Mundo(1)
    try:
        c = w.add_char("Cyc", campos=CAMPOS)
        c.carregar()
        d = str(c.L.eval("WBOT_CFG_DIR"))
        for n in ("wbot_cyc_o.lua", "wbot_cyc_n.lua"):
            open(os.path.join(d, n), "wb").write(open(os.path.join(AQUI, "..", "cyclo", n), "rb").read())
        c.lua("WBOT_BestAplicar(function(B) local m = WBOT_BestMob(B, 'Golden Horn Boa'); m.kills = 10; "
              "m.drops['Brass Ring'] = {n = 2, icone = 'ic_iring03'} end)")
        c.lua("WBOT_Alternar(); WBOT_Pagina('cyc')")
        r.checa(c.L.eval("SIM_WIDGET('wbCyc')._visivel") is True, "aba Cyclopedia abre")
        r.checa(c.L.eval("WBOT_CYC ~= nil and WBOT_CYC.I[240] ~= nil") is True, "dados do oficial carregados (dofile)")
        t0 = c.L.eval("SIM_WIDGET('lbCyCont')._texto or ''")
        r.checa("choose" in str(t0), "sem categoria: %s" % t0)
        c.lua("WBOT_CycCategoria(4)")
        n4 = int(c.L.eval("table.getn(WBOT_CycLista())"))
        tipos = c.L.eval("(function() local t = {} for _, id in ipairs(WBOT_CycLista()) do t[WBOT_CYC.I[id][1]] = true end "
                         "local n = 0 for k in pairs(t) do if k ~= 9 and k ~= 10 then n = n + 1 end end return n end)()")
        r.checa(n4 > 300 and int(tipos) == 0, "Jewelry = so Ring e Amulet (%d itens)" % n4)
        c.lua("for i, id in ipairs(WBOT_CycLista()) do if WBOT_CYC.I[id][2] > 0 then WBOT.cycPag = math.floor((i - 1) / 7); "
              "break end end WBOT_CycDesenhar()")
        l1 = " / ".join(str(c.L.eval("SIM_WIDGET('btCy%d')._texto or ''" % k)) for k in range(1, 8))
        r.checa("Lv" in str(l1) and c.L.eval("SIM_WIDGET('btCyI1')._visivel") is True, "linha com nivel e icone: %s" % l1)
        c.lua("WBOT_CycCategoria(3); WBOT_CycParte()")
        pt = c.L.eval("(function() for _, id in ipairs(WBOT_CycLista()) do if WBOT_CYC.I[id][1] ~= 3 then return false end end "
                      "return table.getn(WBOT_CycLista()) > 0 end)()")
        r.checa(pt is True and "Robe" in str(c.L.eval("SIM_WIDGET('btCyParte')._texto")), "Armor > Part: Robe")
        c.lua("WBOT_CycCategoria(3); WBOT_CycLimpar()")
        c.lua("SIM_CAMPO('ebCyBusca', '[no_use]'); WBOT_CycBuscar()")
        nn = int(c.L.eval("table.getn(WBOT_CycLista())"))
        r.checa(nn > 0, "[no_use] continua na lista (%d)" % nn)
        c.lua("SIM_CAMPO('ebCyBusca', 'brass ring'); WBOT_CycBuscar()")
        c.lua("for i = 1, 7 do if WBOT.cycLinhas[i] == 240 then WBOT_CycLinha(i) end end")
        r.checa(c.L.eval("WBOT.cycSel") == 240, "busca 'brass ring' acha o 240")
        sub = c.L.eval("SIM_WIDGET('lbCySub')._texto or ''")
        r.checa("Ring" in str(sub) and "Lv 27" in str(sub), "detalhe: %s" % sub)
        q1 = c.L.eval("SIM_WIDGET('lbCyQ1')._texto or ''")
        r.checa("Reward" in str(q1) and "#177" in str(q1), "quest que da o anel: %s" % q1)
        m1 = c.L.eval("SIM_WIDGET('btCyM1')._texto or ''")
        r.checa("Golden Horn Boa" in str(m1) and "seen 2x (20.0%)" in str(m1), "drop visto no Bestiary: %s" % m1)
        c.lua("WBOT_CycMob(1)")
        r.checa(c.L.eval("SIM_WIDGET('wbBest')._visivel") is True and c.L.eval("WBOT.bestSel") == "Golden Horn Boa",
                "clicar no mob abre o Bestiary nele")
        c.lua("WBOT_Pagina('cyc'); SIM_CAMPO('ebCyBusca', 'Blaze Token'); WBOT_CycBuscar(); WBOT_CycLinha(1)")
        qs = " / ".join(str(c.L.eval("SIM_WIDGET('lbCyQ%d')._texto or ''" % k)) for k in range(1, 6))
        r.checa("Needs: Mystic Key" in qs and "Reward:" in qs, "Blaze Token: %s" % qs)
        # Nimbus: drop do servidor
        c.lua("SIM_FO = WBOT_FORM_OBJ; WBOT_FORM_OBJ = nil; WBOT.cycCarregado = nil; WBOT.cycLista = nil; "
              "WBOT_CycDados(); WBOT.cycSel = 240; WBOT_CycDetalhe()")
        ms = " / ".join(str(c.L.eval("SIM_WIDGET('btCyM%d')._texto or ''" % k)) for k in range(1, 6))
        r.checa("server" in ms, "Nimbus: drop do servidor: %s" % ms[:160])
        c.lua("WBOT_FORM_OBJ = SIM_FO")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r

def save_importar():
    """v2.103 (pedido do usuario): aba Save: salva a configuracao com um nome num arquivo comum do PC, a lista aparece
    na hora nas janelas dos outros personagens (sem -wbotr) e o botao Import de cada save copia para este personagem
    (o que e do personagem, como as quests marcadas, nao vai)."""
    r = Relatorio("Save: salvar e importar de outro personagem")
    w = sim.Mundo(1)
    try:
        a = w.add_char("SvA", campos=CAMPOS)
        b = w.add_char("SvB", campos=CAMPOS)
        a.carregar(); b.carregar()
        b.lua("WBOT_Alternar(); WBOT_Pagina('save')")
        r.checa(b.L.eval("SIM_WIDGET('wbSave')._visivel") is True, "aba Save abre a pagina")
        b.lua("WBOT_SaveTick(10)")
        a.lua("WBOT_SetCfg('WBotSkills', '4567'); WBOT_SetCfg('WBotRaio', '77'); WBOT_SetCfg('WBotBloq', '1:111');"
              "WBOT_SetCfg('WBotQSel', '11'); WBOT_SetCfg('WBotLoot', '1')")
        a.lua("WBOT_Alternar(); WBOT_Pagina('save'); WBOT_Filho('ebSvNome'):SetText('farm wolf'); WBOT_SaveSalvar()")
        b.lua("WBOT_SaveTick(13)")
        t1 = str(b.L.eval("WBOT_Filho('lbSv1'):getText()"))
        r.checa("farm wolf" in t1 and "SvA" in t1, "lista do outro personagem atualiza sozinha (%s)" % t1)
        b.lua("WBOT_SetCfg('WBotQSel', '99'); WBOT_SaveImportar(1)")
        r.checa(b.L.eval("WBOT_GetCfg('WBotSkills')") == "4567" and b.L.eval("WBOT_GetCfg('WBotRaio')") == "77",
                "importou as opcoes")
        r.checa(str(b.L.eval("WBOT_Filho('ebSkills'):getText()")) == "4567", "janela mostra na hora (sem -wbotr)")
        r.checa(b.L.eval("WBOT_GetCfg('WBotQSel')") == "99", "quests marcadas do personagem nao vem")
        r.checa(b.L.eval("WBOT_Filho('cbLoot'):getChecked()") is True and b.L.eval("WBOT_BLOQ[1]") == 111,
                "caixas e grade atualizadas")
        a.lua("WBOT_Filho('ebRaio'):SetText('55'); WBOT_Filho('ebSvNome'):SetText('farm wolf'); WBOT_SaveSalvar()")
        b.lua("WBOT_SaveTick(16)")
        r.checa(int(b.L.eval("table.getn(WBOT_SaveLista())")) == 1, "mesmo nome substitui o save")
        b.lua("WBOT_SaveImportar(1)")
        r.checa(b.L.eval("WBOT_GetCfg('WBotRaio')") == "55", "importa a versao nova")
        checa_erros(r, [a, b])
    finally:
        w.fechar()
    return r

def bestiario_por_mundo():
    """v2.187 (usuario: char em outro mundo na mesma conta via o que o outro matou; chars com o mesmo nome em mundos
    diferentes): o Bestiary e separado por mundo e por personagem."""
    r = Relatorio("Bestiary: separado por mundo e personagem")
    w = sim.Mundo(1)
    try:
        a = w.add_char("Mesmo", campos=CAMPOS)
        b = w.add_char("Outro", campos=CAMPOS)
        a.carregar(); b.carregar()
        d = str(a.L.eval("WBOT_CFG_DIR"))
        mundo = "WLOGIN_MUNDO_ATUAL = '%s'; WBOT.bestArqsT = 0; WBOT_BestEstado()"
        mata = "WBOT_BestAplicar(function(B) local m = WBOT_BestMob(B, 'Wild Wolf'); m.kills = m.kills + %d end); WBOT_BestGravar(0, true)"
        def kills(c, eu):
            c.lua("WBOT.bestVer = '%s'" % ("eu" if eu else "todos"))
            return int(c.L.eval("(WBOT_BestVista().mobs['Wild Wolf'] or {kills=0}).kills"))
        a.lua(mundo % "Ruby Lotus (NEW)"); a.lua(mata % 3)
        b.lua(mundo % "White Horse [NEW]"); b.lua(mata % 2)
        a.lua("WBOT.best = nil; WBOT.bestEu = nil; WBOT_BestEstado()")
        r.checa(kills(a, False) == 3, "All chars so do meu mundo (%d)" % kills(a, False))
        r.checa(os.path.exists(os.path.join(d, "wbot_bestiario_Ruby_Lotus__NEW_.txt"))
                and os.path.exists(os.path.join(d, "wbot_best_White_Horse__NEW__Outro.txt")), "arquivos por mundo e char")
        # o mesmo client (mesmo nome) entra no outro mundo
        a.lua(mundo % "White Horse [NEW]")
        r.checa(kills(a, False) == 2, "outro mundo: All chars desse mundo (%d)" % kills(a, False))
        r.checa(kills(a, True) == 0, "char de mesmo nome no outro mundo comeca do zero (%d)" % kills(a, True))
        a.lua(mata % 1)
        a.lua(mundo % "Ruby Lotus (NEW)")
        r.checa(kills(a, True) == 3 and kills(a, False) == 3, "de volta: as mortes do mundo 1 intactas (%d, %d)"
                % (kills(a, True), kills(a, False)))
        b.lua("WBOT.best = nil; WBOT_BestEstado()")
        r.checa(kills(b, False) == 3, "mundo 2 somou a morte do outro char (%d)" % kills(b, False))
        checa_erros(r, [a, b])
    finally:
        w.fechar()
    return r

def bestiario_time_sem_duplicar():
    """v2.203 (usuario: "esta contando 4x Titanium Stone, mas dropei somente 1x"): no time cada client que via o mob
    morrer e abria o corpo somava no All chars (4 chars = 4x mortes e drops). Agora so o primeiro que viu soma no All
    chars; o This char de cada um continua com o que ele viu."""
    r = Relatorio("Bestiary: time nao duplica mortes e drops no All chars")
    w = sim.Mundo(1)
    try:
        cs = [w.add_char(n, campos=CAMPOS) for n in ("TmA", "TmB", "TmC", "TmD")]
        w.formar_time("TmA", ["TmA", "TmB", "TmC", "TmD"])
        for c in cs:
            c.carregar()
        viu = ("WBOT_BestEstado(); WBOT.bestVivos = WBOT.bestVivos or {}; WBOT.bestMortos = WBOT.bestMortos or {}; "
               "WBOT.bestVivos[%d] = {nome = 'Wild Wolf', lev = 8}; WBOT_BestMorte(%d); "
               "WBOT_BestAplicarChave('C%d', function(B) local m = WBOT_BestMob(B, 'Wild Wolf'); "
               "m.drops['Titanium Stone'] = m.drops['Titanium Stone'] or {icone = '', n = 0}; "
               "m.drops['Titanium Stone'].n = m.drops['Titanium Stone'].n + 1 end)")
        for c in cs:            # os 4 veem o mesmo lobo morrer e abrem o corpo
            c.lua(viu % (5001, 5001, 5001))
        cs[2].lua(viu % (5002, 5002, 5002))   # outro lobo so o TmC viu
        sim.rodar(w, 8)
        for c in cs:
            c.lua("WBOT_BestGravar(WBOT_Agora(), true)")
        for c in cs:
            c.lua("WBOT.best = nil; WBOT.bestEu = nil; WBOT.bestVer = 'todos'; WBOT_BestEstado()")
        k = lambda c: int(c.L.eval("(WBOT_BestVista().mobs['Wild Wolf'] or {kills=0}).kills"))
        dr = lambda c: int(c.L.eval("((WBOT_BestVista().mobs['Wild Wolf'] or {drops={}}).drops['Titanium Stone'] or {n=0}).n"))
        r.checa(k(cs[0]) == 2, "All chars: 2 mortes (o lobo dos 4 conta 1 vez) (%d)" % k(cs[0]))
        r.checa(dr(cs[0]) == 2, "All chars: 2 Titanium Stone (1 por corpo) (%d)" % dr(cs[0]))
        for c in cs:
            c.lua("WBOT.bestVer = 'eu'")
        r.checa(k(cs[1]) == 1 and k(cs[2]) == 2, "This char: cada um com o que viu (%d, %d)" % (k(cs[1]), k(cs[2])))
        checa_erros(r, cs)
    finally:
        w.fechar()
    return r


def bestiario_por_char():
    """v2.101 (print do usuario: char nv1 recem criado vendo 275 mortes dos outros; "deixe esse global, e individual"):
    o arquivo comum continua somando todos; cada char grava tambem o seu e o botao troca All chars / This char."""
    r = Relatorio("Bestiary: All chars e This char")
    w = sim.Mundo(1)
    try:
        a = w.add_char("BcA", campos=CAMPOS)
        b = w.add_char("BcB", campos=CAMPOS)
        n = w.add_char("BcNovo", campos=CAMPOS)
        a.carregar(); b.carregar(); n.carregar()
        d = str(a.L.eval("WBOT_CFG_DIR"))
        mata = "WBOT_BestAplicar(function(B) local m = WBOT_BestMob(B, 'Wild Wolf'); m.kills = m.kills + %d end); WBOT_BestGravar(0, true)"
        a.lua(mata % 3)
        b.lua(mata % 2)
        for c in (a, b, n):
            c.lua("WBOT.best = nil; WBOT.bestEu = nil; WBOT_BestEstado()")
        def kills(c):
            return int(c.L.eval("(WBOT_BestVista().mobs['Wild Wolf'] or {kills=0}).kills"))
        r.checa(c.L.eval("WBOT_BestVerEu()") is False, "padrao = All chars")
        r.checa(kills(b) == 5 and kills(n) == 5, "All chars: todos somados (%d, %d)" % (kills(b), kills(n)))
        for c in (a, b, n):
            c.lua("WBOT_BestVerClique()")
        r.checa(kills(a) == 3 and kills(b) == 2, "This char: so as minhas (%d, %d)" % (kills(a), kills(b)))
        r.checa(kills(n) == 0, "char novo sem mortes ve nada (%d)" % kills(n))
        r.checa(os.path.exists(os.path.join(d, "wbot_best_BcA.txt")), "arquivo do personagem gravado")
        n.lua("WBOT.bestVer = nil")
        r.checa(n.L.eval("WBOT_BestVerEu()") is True, "a escolha fica salva no cfg do personagem")
        n.lua("WBOT_BestVerClique()")
        r.checa(kills(n) == 5, "volta para All chars (%d)" % kills(n))
        # v2.102: All chars lista todas as areas com mortes; This char so as que ESTE char visitou
        n.lua("WBOT.bestVis = {}; WBOT.bestArea = nil; WBOT.bestAba = 'mob'")
        areas = lambda c: int(c.L.eval("table.getn(WBOT_BestLista())"))
        r.checa(areas(n) >= 1, "All chars mostra as areas mesmo sem ter visitado (%d)" % areas(n))
        a.lua("WBOT.bestVis = {}; WBOT.bestArea = nil; WBOT.bestAba = 'mob'; WBOT.bestVer = 'eu'")
        r.checa(areas(a) == 0, "This char sem area visitada nao mostra (%d)" % areas(a))
        checa_erros(r, [a, b, n])
    finally:
        w.fechar()
    return r

def bestiario_players_e_cave():
    """v2.76: jogador (eu, ou nome sem ficha) nao entra no bestiario; morte dentro de cave conta para a area da cave."""
    r = Relatorio("Bestiary: sem players, cave = area da cave")
    w = sim.Mundo(1)
    try:
        c = w.add_char("Char12", campos=CAMPOS)
        c.carregar()
        d = str(c.L.eval("WBOT_CFG_DIR"))
        arq = os.path.join(d, "wbot_bestiario.txt")
        L = chr(10)
        open(arq, "w").write("\t".join(["M", "Char12", "1", "51", "0", "0", "0", "0"]) + L
                             + "\t".join(["Z", "Char12", "Vast Mountain Bewitcher Cave", "1"]) + L
                             + "\t".join(["M", "Wild Wolf", "7", "8", "0", "0", "0", "0"]) + L
                             + "\t".join(["M", "Buddha Slave (right-click me)", "1", "60", "0", "0", "0", "0"]) + L
                             + "\t".join(["M", "Guard of Secret Cave", "1", "10", "0", "0", "0", "0"]) + L + "E" + L)
        c.lua("WBOT.best = nil; WBOT_BestEstado()")
        r.checa(c.L.eval("WBOT_BestEstado().mobs['Char12'] == nil") is True, "jogador gravado antes sai ao ler")
        r.checa(int(c.L.eval("WBOT_BestEstado().mobs['Wild Wolf'].kills")) == 7, "mobs continuam")
        # v2.90: NPC que nao se ataca (print do usuario: Buddha Slave, Guard of Secret Cave, Buddhist Novice Shan)
        r.checa(c.L.eval("WBOT_BestEstado().mobs['Buddha Slave (right-click me)'] == nil and "
                         "WBOT_BestEstado().mobs['Guard of Secret Cave'] == nil") is True, "NPC de conversa gravado antes sai ao ler")
        c.lua("WBOT.bestVivos = {[77] = {nome = 'Buddhist Novice Shan', lev = 5}}; WBOT.bestMortos = {}; WBOT_BestMorte(77)")
        r.checa(c.L.eval("WBOT_BestEstado().mobs['Buddhist Novice Shan'] == nil") is True, "NPC de conversa nao conta")
        # eu morto selecionado: nao conta
        c.lua("WBOT.bestVivos = {[99] = {nome = 'Char12', lev = 51}}; WBOT.bestMortos = {}; WBOT_BestMorte(99)")
        r.checa(c.L.eval("WBOT_BestEstado().mobs['Char12'] == nil") is True, "minha morte nao conta")
        # morte dentro da Bewitcher Cave (cena 8): area = nome da cave
        c.lua("function uiWorldMap_GetSelfCurSceneInfo() return 8, 300, -400 end "
              "WBOT.bestVivos = {[5] = {nome = 'Wing Centipede', lev = 45}}; WBOT.bestMortos = {}; WBOT_BestMorte(5)")
        a = c.L.eval("WBOT_BestEstado().mobs['Wing Centipede'].areas['Vast Mountain Bewitcher Cave'] or 0")
        r.checa(int(a) == 1, "morte na cave conta para Vast Mountain Bewitcher Cave (%s)" % a)
        c.lua("WBOT_BestGravar(0, true)")
        txt = open(arq, encoding="latin-1").read()
        r.checa("Char12" not in txt, "arquivo regravado sem o jogador")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r

def bestiario_arquivo_pela_metade():
    """v2.75: dois clients no mesmo arquivo: um le o arquivo vazio/pela metade (outro gravando) e nao pode apagar o resto."""
    r = Relatorio("Bestiary: arquivo pela metade nao apaga os dados")
    w = sim.Mundo(1)
    try:
        a = w.add_char("BestA", campos=CAMPOS)
        b = w.add_char("BestB", campos=CAMPOS)
        a.carregar(); b.carregar()
        d = str(a.L.eval("WBOT_CFG_DIR"))
        arq = os.path.join(d, "wbot_bestiario.txt")
        # A conta 500 lobos e grava
        a.lua("WBOT_BestAplicar(function(B) WBOT_BestMob(B, 'Wild Wolf').kills = 500 end); WBOT_BestGravar(0, true)")
        b.lua("WBOT.best = nil; WBOT_BestEstado()")
        r.checa(int(b.L.eval("WBOT_BestEstado().mobs['Wild Wolf'].kills")) == 500, "B le os 500 lobos")
        # o arquivo some (outro client trocando) e depois fica pela metade (sem marca de fim)
        os.remove(arq)
        b.lua("WBOT_BestAplicar(function(B) WBOT_BestMob(B, 'Snow Bandit').kills = 3 end); WBOT_BestGravar(0, true)")
        open(arq, "w").write("\t".join(["M", "Snow Bandit", "3", "40", "0", "0", "0", "0"]) + chr(10))
        b.lua("WBOT_BestAplicar(function(B) WBOT_BestMob(B, 'Snow Bandit').kills = WBOT_BestMob(B, 'Snow Bandit').kills + 1 end); WBOT_BestGravar(0, true)")
        a.lua("WBOT.best = nil")
        k = int(a.L.eval("(WBOT_BestEstado().mobs['Wild Wolf'] or {kills=0}).kills"))
        sb = int(a.L.eval("(WBOT_BestEstado().mobs['Snow Bandit'] or {kills=0}).kills"))
        r.checa(k == 500, "lobos continuam no arquivo: %d" % k)
        r.checa(sb == 4, "Snow Bandit somado: %d" % sb)
        # arquivo principal perdido: volta pela copia .bak
        os.remove(arq)
        a.lua("WBOT.best = nil")
        k2 = int(a.L.eval("(WBOT_BestEstado().mobs['Wild Wolf'] or {kills=0}).kills"))
        r.checa(k2 == 500, "sem o arquivo, le a copia .bak: %d" % k2)
        checa_erros(r, [a, b])
    finally:
        w.fechar()
    return r


def login_fila():
    """v2.77: depois da fila entra no personagem marcado (ou na posicao escolhida); nunca sem fila, sem marca, com PIN
    ou num personagem diferente do anunciado. Roda o fila/frm_wbot_fila.lua de verdade."""
    import tempfile, time as _t
    from lupa import lua51
    r = Relatorio("Login: entrar sozinho depois da fila")
    fonte = open(os.path.join(AQUI, "..", "fila", "frm_wbot_fila.lua"), encoding="latin-1").read()
    d = tempfile.mkdtemp().replace(os.sep, "/") + "/"

    def novo(nomes, marcados=(), start=()):
        for n in ("Ana", "Bia", "Cau"):
            with open(d + "wbot_%s.cfg" % n, "w") as f:
                if n in marcados:
                    f.write("WBotEntra=1\nWBotEntraT=%d\n" % (100 + marcados.index(n)))
                if n in start:
                    f.write("WBotEntraStart=1\nWBotEntraMundo=Ruby\n")    # v2.184: Start so no mundo gravado
        L = lua51.LuaRuntime(encoding="latin-1")
        L.execute("""
        FILA, NROLES, NOMES, PRESO, PIN, SEL, ENTROU, ACEITA, RELOGIO, ENV = true, 0, {}, {}, false, 0, {}, true, 1000, {}
        WLOGIN_MUNDO_ATUAL = "Ruby"
        os.time = function() return math.floor(RELOGIO) end
        local function W(f) return {getVisible = function() return f() end} end
        CAIXA = {vis = false, txt = nil}
        function CAIXA:getVisible() return self.vis end
        function CAIXA:Hide() self.vis = false; self.txt = nil end
        function CAIXA:ShowAndFocus() self.vis = true end
        LB = {SetText = function(s, t) CAIXA.txt = t end}
        SAPI = {GetChild = function(w, n) if n == "frmWL" then return CAIXA end return LB end}
        function uiGetglobal(n)
            if n == "laySelectChar.frmGameWatting" then return W(function() return FILA end) end
            if string.find(n, "frmPin") then return W(function() return PIN end) end
        end
        function uiCharGetRoleCount() return NROLES end
        function uiCharGetRoleInfo(i) return NOMES[i + 1], 50, "x", PRESO[i + 1] or 0, false, false, 0 end
        function uiCharSelectRole(i) if ACEITA then SEL = i end return ACEITA end
        function uiCharGetCurrentRoleIndex() return SEL end
        function uiCharEnterGame() table.insert(ENTROU, NOMES[SEL + 1]) end
        function uiSendTestEvent(e) table.insert(ENV, e) end
        function uiGetMyInfo() return EU end
        CHAMOU = 0
        function layWorld_frmMapEx_lbUserPos_OnUpdate() CHAMOU = CHAMOU + 1 end
        ORIG = layWorld_frmMapEx_lbUserPos_OnUpdate
        SELF = {}
        function PASSA(s) for i = 1, s * 10 do RELOGIO = RELOGIO + 0.1; WLOGIN_Tick(SELF, 100) end end
        """)
        L.execute(fonte)
        L.globals().WLOGIN_DIR = d
        L.execute("NOMES = {%s}" % ",".join("'%s'" % n for n in nomes))
        return L

    def chega(L, s=12):
        L.execute("PASSA(60); FILA = false; PASSA(5); NROLES = table.getn(NOMES); PASSA(%d)" % s)
        return list(L.globals().ENTROU.values())

    L = novo(["Ana", "Bia", "Cau"], ["Cau"])
    r.checa(chega(L, 5) == [] and "Cau" in (L.eval("CAIXA.txt") or ""), "contagem com Cancel: %s" % L.eval("CAIXA.txt"))
    L.execute("PASSA(6)")
    r.checa(list(L.globals().ENTROU.values()) == ["Cau"], "entra no marcado, uma vez")
    r.checa(chega(novo(["Ana", "Bia"], ["Ana", "Bia"])) == ["Bia"], "dois marcados: o ultimo que jogou")
    r.checa(chega(novo(["Ana", "Bia"], ["Cau"]), 100) == [], "marcado de outra conta: nao entra em ninguem")
    for m, i in (("centro", 0), ("dir", 1), ("esq", 2)):
        L = novo(["Ana", "Bia", "Cau"], ["Ana"])
        L.execute("WLOGIN_Modo('%s')" % m)
        e = chega(L)
        r.checa(e == [["Ana", "Bia", "Cau"][i]], "posicao %s -> %s" % (m, e))
    L = novo(["Ana"], ["Ana"]); L.execute("WLOGIN_Modo('dir')")
    r.checa(chega(L, 60) == [], "posicao sem personagem: nao entra")
    L = novo(["Ana"], ["Ana"]); L.execute("WLOGIN_Modo('off')")
    r.checa(chega(L, 60) == [], "Off: nao entra")
    L = novo(["Ana"], ["Ana"])
    L.execute("FILA = false; NROLES = 1; PASSA(100)")
    r.checa(len(L.globals().ENTROU) == 0, "sem fila nao faz nada")
    L = novo(["Ana"], ["Ana"]); L.execute("PIN = true")
    r.checa(chega(L, 60) == [], "PIN na tela: espera o jogador")
    L.execute("PIN = false; PASSA(12)")
    r.checa(list(L.globals().ENTROU.values()) == ["Ana"], "PIN resolvido: entra")
    L = novo(["Ana", "Bia"], ["Bia"]); L.execute("PRESO = {0, 3600}")
    r.checa(chega(L, 60) == [], "personagem bloqueado: nao entra nem troca por outro")
    L = novo(["Ana", "Bia"], ["Bia"]); L.execute("ACEITA = false")
    r.checa(chega(L, 200) == [], "jogo nao selecionou o marcado: nunca entra em outro")
    L = novo(["Ana"], ["Ana"]); chega(L, 4); L.execute("WLOGIN_Cancelar(); PASSA(60)")
    r.checa(len(L.globals().ENTROU) == 0, "Cancel: nao entra")
    L = novo(["Ana"], ["Ana"]); n = len(chega(L, 40))
    r.checa(n == 1, "nao repete antes da recarga do botao (%d)" % n)
    L.execute("PASSA(400)")
    r.checa(5 < len(L.globals().ENTROU) <= 10, "repete e desiste em 10 (%d)" % len(L.globals().ENTROU))
    # entrou no mundo (a tela parou) e voltou a ela: nao entra de novo
    L = novo(["Ana"], ["Ana"]); chega(L); L.execute("RELOGIO = RELOGIO + 3600; PASSA(120)")
    r.checa(len(L.globals().ENTROU) == 1, "voltar a tela de personagens nao entra de novo")
    for start, eu, esp in (((), "Ana", 0), (("Ana",), "Ana", 1), (("Ana",), "Bia", 0)):
        L = novo(["Ana", "Bia"], ["Ana"], start); chega(L)
        L.globals().EU = eu
        L.execute("for i = 1, 100 do layWorld_frmMapEx_lbUserPos_OnUpdate() end")
        n = len([x for x in L.globals().ENV.values() if x == "WBOTR"])
        r.checa(n == esp and L.eval("CHAMOU") == 100 and L.eval("layWorld_frmMapEx_lbUserPos_OnUpdate == ORIG"),
                "mundo: Start marcado=%s entrou %s -> abre WBOT %d; funcao do jogo devolvida" % (bool(start), eu, n))
    # no mundo: WBOT carregado da Start uma vez, so no personagem certo
    for pede, esp in (("Dora", True), ("Outra", False), (None, False)):
        w = sim.Mundo(10)
        c = w.add_char("Dora", campos=CAMPOS)
        c.carregar()
        if pede:
            c.lua("WBOT_ENTRA_PEDIDO = '%s'" % pede)
        sim.rodar(w, 8)
        r.checa(bool(c.L.eval("WBOT.ligado and true or false")) == esp, "Start no mundo, pedido %s -> %s" % (pede, esp))
    import xml.etree.ElementTree as ET
    for n in ("frm_wbot_fila1.xml", "frm_wbot_fila2.xml"):
        raiz = ET.parse(os.path.join(AQUI, "..", "fila", n)).getroot()
        for s in [e.text for e in raiz.iter() if e.tag in ("OnUpdate", "OnLClick")]:
            L.eval("assert")
            ok = L.globals().loadstring(s)
            r.checa(ok is not None and not (isinstance(ok, tuple) and ok[0] is None), "%s: script compila" % n)
    return r


def quest_diaria_muda_de_spawn():
    """v2.78 (log do Char14): o link da quest e a beira da area do mob; acabaram os de perto, o bot ia embora ou ficava
    parado em "Looking for Fighting Disciple". Vai de grupo em grupo (WBOT_QMOBPOS), pulando o inalcancavel."""
    r = Relatorio("Quest diaria: muda de grupo de spawns")
    for parede, outra in ((False, False), (True, False), (False, True)):
        w = sim.Mundo(78); w.renascer = 9999
        try:
            w.add_quest_matar(30978, "Scroll", 8976, "Fighting Disciple", 1, 60, 0, 11, npc_entrega=("Priest", 1, -20, 0))
            for (x, y, n) in ((66, 4, 2), (120, 10, 5), (175, 20, 6)):
                for k in range(n):
                    w.add_mob(8976, "Fighting Disciple", 1, x + 3 * k, y + 2 * (k % 3), hp=120)
            for k in range(3):
                w.add_mob(8969, "Rowdy Bandit", 1, 70 + 3 * k, -8, hp=120)
            if outra:
                w.add_quest_matar(30979, "Wolves", 8980, "Dry Wolf", 1, -300, 0, 3, npc_entrega=("Priest", 1, -20, 0))
                w.add_grupo(4, 8980, "Dry Wolf", 1, -300, 0, hp=120)
            if parede:
                w.paredes = [((105, -400), (105, 400)), ((105, 400), (140, 400)), ((140, 400), (140, -400)), ((105, -400), (140, -400))]
            c = w.add_char("Jao", campos=CAMPOS, cfg={"WBotRaio": "40"}, hp=90000, dano=200)
            c.carregar()
            c.dar_quest(30978)
            if outra:
                c.dar_quest(30979)
            c.lua("WBOT_QMOBS[30978] = {{8976, 'Fighting Disciple'}}; WBOT_QMOBS[30979] = {{8980, 'Dry Wolf'}}; "
                  "WBOT_QMOBPOS[8976] = {1,66,4, 1,122,11, 1,180,22}")
            c.lua("WBOT_QLigarDesligar(false)")
            antes = c.quests.get(30978)
            ordem = []
            for _ in range(420):
                sim.rodar(w, 1)
                if c.quests.get(30978) is None:
                    break
                if c.x < -150 and c.quests.get(30978) is not None and c.quests[30978].get('feito', 0) < 11:
                    ordem.append("foi embora")
            n = sum(1 for m in w.mobs.values() if m.tipo == 8976 and not m.vivo)
            txt = open(os.path.join(str(c.L.eval("WBOT_CFG_DIR")), "wbot_follow_Jao.txt"), encoding="latin-1").read()
            caso = "parede" if parede else ("com outra quest marcada" if outra else "simples")
            if parede:
                r.checa(" unreachable" in txt and c.x < 106, "parede: marca inalcancavel e o bot segue vivo (x %d)" % c.x)
                r.checa(n == 2, "parede: matou so os alcancaveis (%d)" % n)
            else:
                r.checa("QUEST spawn" in txt, "%s: trocou de grupo" % caso)
                r.checa(c.quests.get(30978) is None, "%s: completou e entregou (mortos %d, antes %s)" % (caso, n, antes))
            if outra:
                r.checa(not ordem, "com outra quest: nao foi embora antes de completar")
            checa_erros(r, [c])
        finally:
            w.fechar()
    # estacao sem NPC
    w = sim.Mundo(79)
    try:
        c = w.add_char("Est", campos=CAMPOS, cena=1, x=159, y=513)
        c.carregar()
        r.checa(c.L.eval("WBOT_ESTACAO_SEM[223]") == 1 and c.L.eval("WBOT_ESTACAO_SEM[56]") is None, "estacao 223 sem NPC; 56 com")
        p = c.L.eval("WBOT_FollowPlano(1, 178, -515, 17, 1444, 1384, 70, {}, 0)")
        r.checa(p is not None and p["de"] == 56, "de Stone City ao Old Squire: direto pela 56 (%s)" % (p and p["de"]))
        c.lua("F = {ruim = {}, tele = {de = 223, para = 224, ini = 0}}; T0 = 100; FEITO = nil "
              "for i = 1, 20 do if FEITO == nil and not WBOT_FollowTele(T0 + i, F, 1, 159, 513) then FEITO = i end end")
        r.checa((c.L.eval("FEITO") or 99) <= 10, "NPC que nao esta la: desiste em %s s" % c.L.eval("FEITO"))
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def quest_zona_ignorada():
    """v2.79: quests da Golden Peak Mountain (zona 11 do mapa principal) ficam de lado: marcada nao vai, a rota nao oferece."""
    r = Relatorio("Quest na Golden Peak Mountain e ignorada")
    w = sim.Mundo(80)
    try:
        w.add_quest_matar(30981, "Golden Wolves", 8981, "Peak Wolf", 1, 40, 1100, 3, npc_entrega=("Monk", 1, 30, 1100))
        w.add_quest_matar(30982, "Plain Wolves", 8982, "Plain Wolf", 1, 60, 0, 3, npc_entrega=("Priest", 1, -20, 0))
        w.add_grupo(4, 8981, "Peak Wolf", 1, 40, 1100, hp=120)
        w.add_grupo(4, 8982, "Plain Wolf", 1, 60, 0, hp=120)
        c = w.add_char("Gp", campos=CAMPOS, hp=90000, dano=200)
        c.carregar()
        r.checa(c.L.eval("WBOT_QPontoIgnorado(1, 135, 1168)") == "Golden Peak Mountain"
                and c.L.eval("WBOT_QPontoIgnorado(1, 178, -516)") is None, "zona: Golden Peak sim, Stone City nao")
        c.dar_quest(30981)
        c.dar_quest(30982)
        c.lua("WBOT_QLigarDesligar(false)")
        longe = True
        for _ in range(200):
            sim.rodar(w, 1)
            if c.y > 800:
                longe = False
            if c.quests.get(30982) is None:
                break
        txt = open(os.path.join(str(c.L.eval("WBOT_CFG_DIR")), "wbot_follow_Gp.txt"), encoding="latin-1").read()
        r.checa(longe, "nao foi a Golden Peak")
        r.checa(c.quests.get(30982) is None, "fez e entregou a outra quest")
        r.checa("30981 skipped: in Golden Peak Mountain" in txt, "log da quest ignorada")
        c.lua("WBOT_QROTA[30983] = {20, 1, 99, 0, 9000, {}, 7777, 7777, {1, 50, 1000, 3}}; WBOT_QROTA_NPC[7777] = {'Abbot', 1, 50, 1000}; WBOT.qZonaCache = {}")
        r.checa(c.L.eval("WBOT_QProxTipoOk(30983, '')") is False, "rota: quest de la nao e oferecida")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def quest_flowers_e_charm_ignoradas():
    """v2.92 (print do usuario): quests da Flowers Mountain (inteira, tambem o lado direito fora da zona 14) e do Charm Shop."""
    r = Relatorio("Quests da Flowers Mountain e do Charm Shop sao ignoradas")
    w = sim.Mundo(94)
    try:
        w.add_quest_matar(30991, "Flower Wolves", 8991, "Flower Wolf", 1, -359, -1605, 3, npc_entrega=("Wu", 1, -350, -1600))
        w.add_quest_matar(2618, "Charm Shop", 8992, "Charm Wolf", 1, 40, 300, 3, npc_entrega=("Charm Shop", 1, 30, 300))
        w.add_quest_matar(30993, "Plain Wolves", 8993, "Plain Wolf", 1, 60, 0, 3, npc_entrega=("Priest", 1, -20, 0))
        w.add_grupo(4, 8993, "Plain Wolf", 1, 60, 0, hp=120)
        c = w.add_char("Fl", campos=CAMPOS, hp=90000, dano=200)
        c.carregar()
        for q in (651, 653, 654, 655, 656, 657, 658):
            r.checa(c.L.eval("WBOT_QZonaIgnorada(%d)" % q) == "Flowers Mountain", "quest real %d e da Flowers Mountain" % q)
        for q in (1374, 2618):
            r.checa(c.L.eval("WBOT_QZonaIgnorada(%d)" % q) == "Charm Shop", "quest real %d e do Charm Shop" % q)
            r.checa(c.L.eval("WBOT_QProxTipoOk(%d, '', true)" % q) is False and c.L.eval("WBOT_QMesmoNpcOk(%d, '')" % q) is False,
                    "rota / mesmo NPC nao pegam a %d" % q)
        for px, py in ((-359, -1605), (-600, -1739), (-322, -1649), (-612, -2200)):
            r.checa(c.L.eval("WBOT_QPontoIgnorado(1, %d, %d)" % (px, py)) == "Flowers Mountain", "ponto %d,%d" % (px, py))
        for px, py in ((-49, -1630), (65, -1630), (-400, -1450), (178, -516), (180, 515)):
            r.checa(c.L.eval("WBOT_QPontoIgnorado(1, %d, %d)" % (px, py)) is None, "ponto de fora %d,%d" % (px, py))
        for q in (30991, 2618, 30993):
            c.dar_quest(q)
        c.lua("WBOT_QLigarDesligar(false)")
        longe = True
        for _ in range(200):
            sim.rodar(w, 1)
            if c.y > 150 or c.y < -150:
                longe = False
            if c.quests.get(30993) is None:
                break
        r.checa(longe, "nao foi a nenhuma das duas")
        r.checa(c.quests.get(30993) is None, "fez e entregou a outra quest")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def rota_npc_fora_do_ponto():
    """v2.95 (print do usuario: "fica na frente do NPC e nao acha ele pra entregar"): o ponto do NPC nos dados (Coor do
    npc.dat: Wounded Panda 326,164, na beira do lago) nao e onde ele nasce (332,157). O bot parava a 17 do ponto, sem
    caminho, e nunca falava. Agora usa a posicao real do NPC que o jogo lista quando ele esta a vista."""
    r = Relatorio("Quest route: NPC fora do ponto dos dados (Wounded Panda)")
    w = sim.Mundo(95)
    try:
        w.add_quest_matar(30971, "Panda Quest", 8971, "Grey Wolf", 1, 60, -30, 3, npc_entrega=("Wounded Panda", 1, 20, 0))
        w.add_grupo(3, 8971, "Grey Wolf", 1, 60, -30, raio=4, hp=120)
        w.paredes = [((14, 7), (26, 7)), ((26, 7), (26, 17)), ((26, 17), (14, 17)), ((14, 17), (14, 7))]   # "lago"
        c = w.add_char("Panda", campos=CAMPOS, hp=90000, dano=200)
        c.carregar()
        npc = w.npcs[0]
        c.lua("WBOT_QROTA = {}; WBOT_QROTA[30971] = {20, 1, 99, 0, 9000, {}, %d, %d, {1, 60, -30, 3}}" % (npc["tipo"], npc["tipo"]))
        c.lua("WBOT_QROTA_NPC[%d] = {'%s', 1, 20, 12}" % (npc["tipo"], npc["nome"]))   # ponto dentro do "lago"
        c.lua("WBOT_SetCfg('WBotQRota', '1'); WBOT_SetCfg('WBotQPxO', '1'); WBOT_RotaPlay()")
        t0 = None
        for _ in range(90):
            sim.rodar(w, 1)
            if 30971 in c.quests:
                t0 = w.t
                break
        r.checa(t0 is not None, "pegou a quest no NPC fora do ponto (t=%s, pos %.0f,%.0f)" % (t0, c.x, c.y))
        if t0 is not None:
            c.quests[30971]["feito"] = 3
            sim.rodar(w, 60)
            r.checa(30971 in c.feitas, "entregou ao NPC fora do ponto (%s)" % c.entregues)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def rota_mesmo_npc():
    """v2.84 (pedido do usuario): no NPC da rota, pega antes as outras quests dele de uma vez so ou diarias; as
    repetiveis sem restricao e as de reputacao ficam."""
    r = Relatorio("Quest route: pega as unicas/diarias do mesmo NPC")
    w = sim.Mundo(84)
    try:
        giver = ("Elder", 1, 20, 0)
        w.add_quest_matar(30961, "Route Quest", 8961, "Grey Wolf", 1, 80, 0, 3, npc_entrega=giver)
        w.add_quest_matar(30962, "Once Quest", 8962, "Black Wolf", 1, 90, 20, 3, npc_entrega=giver)
        w.add_quest_matar(30963, "Daily Quest", 8963, "Red Wolf", 1, 70, -20, 3, npc_entrega=giver)
        w.add_quest_matar(30964, "Repeatable Rep", 8964, "Old Wolf", 1, 60, 30, 3, npc_entrega=giver)
        for tp, nm, x, y in ((8961, "Grey Wolf", 80, 0), (8962, "Black Wolf", 90, 20), (8963, "Red Wolf", 70, -20), (8964, "Old Wolf", 60, 30)):
            w.add_grupo(3, tp, nm, 1, x, y, raio=5, hp=120)
        c = w.add_char("Mesmo", campos=CAMPOS, hp=90000, dano=200)
        c.carregar()
        npc = w.npcs[0]
        c.lua("WBOT_QROTA = {}; WBOT_QROTA[30961] = {20, 1, 99, 0, 9000, {}, %d, %d, {1, 80, 0, 3}}" % (npc["tipo"], npc["tipo"]))
        c.lua("WBOT_QROTA_NPC[%d] = {'%s', 1, %d, %d}" % (npc["tipo"], npc["nome"], npc["x"], npc["y"]))
        c.lua("WBOT_QUNICA = {[30961] = 1, [30962] = 1, [30963] = 2}")   # 30964: repetivel / reputacao
        c.lua("WBOT_SetCfg('WBotQRota', '1'); WBOT_SetCfg('WBotQPxO', '1'); WBOT_RotaPlay()")
        pegou = []
        for _ in range(120):
            sim.rodar(w, 1)
            for q in (30961, 30962, 30963, 30964):
                if q in c.quests and q not in pegou:
                    pegou.append(q)
            if any(v.get("feito", 0) > 0 for v in c.quests.values()):
                break
        r.checa(set(pegou) >= {30961, 30962, 30963}, "pegou a da rota, a unica e a diaria antes de ir matar (%s)" % pegou)
        r.checa(30964 not in pegou, "a repetivel / de reputacao ficou (%s)" % pegou)
        r.checa(pegou[-1:] == [30961], "a da rota por ultimo, depois das do mesmo NPC (%s)" % pegou)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def rota_cadeia_e_lote_perto():
    """v2.89 (pedidos do usuario): (1) a ultima quest do NPC leva ao proximo NPC (cadeia, ex. 12 "The Power of Wolf King",
    Villager -> Hunter Zhang, elite): depois de entregar, o bot pega mesmo com o tipo desmarcado; (2) o lote nao vai
    a um NPC longe (o lider andou 478 ate o Hunter Hun e o prazo acabou na chegada)."""
    r = Relatorio("Quest route: pega a quest de cadeia no NPC e o lote nao vai longe")
    w = sim.Mundo(89)
    try:
        villager = ("Villager", 1, 20, 0)
        w.add_quest_matar(30951, "Wolves Done", 8701, "Grey Wolf", 1, 60, 0, 3, npc_entrega=villager)
        w.add_quest_matar(30952, "Wolf King (elite)", 8702, "Elite Wolf King", 1, 80, 30, 1,
                          npc_entrega=("Hunter Zhang", 1, 150, 40))
        w.mundo_ajuste = None
        w.add_grupo(1, 8702, "Elite Wolf King", 1, 80, 30, raio=2, hp=200)
        # a 30952 e dada pelo Villager (o simulador poe quem entrega como quem da: move para o Villager)
        zhang = [n for n in w.npcs if n["nome"] == "Hunter Zhang"][0]
        vil = [n for n in w.npcs if n["nome"] == "Villager"][0]
        zhang["quests"].remove(30952)
        vil["quests"].append(30952)
        w.quests[30952]["entrega_npc"] = zhang["id"]
        # v2.125: cadeia SCENARIO no mesmo Villager, com Scenario desmarcado: nao pode ser pega
        w.add_quest_matar(30954, "Mysterious Altar", 8704, "Snake", 1, 90, 30, 1, npc_entrega=("Hunter Zhang", 1, 150, 40))
        zhang["quests"].remove(30954)
        vil["quests"].insert(0, 30954)
        w.quests[30954]["entrega_npc"] = zhang["id"]
        # quest de outro NPC longe (mesma zona): o lote nao pode ir buscar
        w.add_quest_matar(30953, "Far Giver", 8703, "Black Wolf", 1, 70, -10, 3, npc_entrega=("Hunter Hun", 1, 400, 0))
        w.add_grupo(3, 8703, "Black Wolf", 1, 70, -10, raio=4, hp=120)
        c = w.add_char("Cadeia", x=18, y=0, campos=CAMPOS, hp=90000, dano=200)
        c.carregar()
        hun = [n for n in w.npcs if n["nome"] == "Hunter Hun"][0]
        c.lua("WBOT_QROTA = {}; WBOT_QROTA_NPC = {}")
        c.lua("WBOT_QROTA[30952] = {5, 1, 99, 1, 800, {30951}, %d, %d, {1, 80, 30, 1}}" % (vil["tipo"], zhang["tipo"]))
        c.lua("WBOT_QROTA[30953] = {5, 1, 99, 0, 9000, {}, %d, %d, {1, 70, -10, 3}}" % (hun["tipo"], hun["tipo"]))
        for n in (vil, zhang, hun):
            c.lua("WBOT_QROTA_NPC[%d] = {'%s', 1, %d, %d}" % (n["tipo"], n["nome"], n["x"], n["y"]))
        c.lua("WBOT_QTIPO = WBOT_QTIPO or {}; WBOT_QTIPO[30952] = 1; WBOT_QTIPO[30954] = 11")      # elite / scenario
        c.lua("WBOT_QUNICA = {[30952] = 1, [30953] = 1}; WBOT_QCADEIA = {[30952] = 1, [30954] = 1}")
        c.lua("WBOT_ZONAS = {{1, 1, -100, 100, 600, -100, 1, 60, 'Zone'}}")
        # elite desmarcado; "Next quests after delivery" ligado; a 30951 ja completa
        c.lua("WBOT_SetCfg('WBotQRota', '1'); WBOT_SetCfg('WBotQPxO', '1'); WBOT_SetCfg('WBotQPxE', '0'); WBOT_SetCfg('WBotQPxS', '0'); WBOT_SetCfg('WBotQProx', '1')")
        c.dar_quest(30951, feito=3)
        c.lua("WBOT_QLigarDesligar(true)")
        sim.rodar(w, 40)
        qs = [q for _, q in c.aceitas]
        r.checa(30951 in c.feitas, "entregou a 30951 (%s)" % c.entregues)
        r.checa(30952 in qs, "pegou a quest de cadeia (elite, tipo desmarcado) no mesmo NPC (%s)" % c.aceitas)
        r.checa(30953 not in qs, "o lote nao foi ao NPC longe (%s)" % c.aceitas)
        r.checa(30954 not in qs, "nao pegou a cadeia scenario com Scenario desmarcado (%s)" % c.aceitas)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def rota_lote_perto():
    """v2.80-v2.82: na quest route, quests da MESMA ZONA do M (quem da, alvos e quem recebe) vem primeiro e sao pegas
    juntas antes de ir fazer; quest com alvo em outra zona (mesma cena) ou em outro mapa fica para depois."""
    r = Relatorio("Quest route: pega varias quests da mesma zona")
    w = sim.Mundo(81)
    try:
        giver = ("Elder", 1, 20, 0)
        w.add_quest_matar(30991, "Wolves A", 8991, "Grey Wolf", 1, 90, 0, 3, npc_entrega=giver)
        w.add_quest_matar(30992, "Wolves B", 8992, "Black Wolf", 1, 100, 20, 3, npc_entrega=giver)
        w.add_quest_matar(30993, "Far Bears", 8993, "Far Bear", 2, 600, 0, 3, npc_entrega=giver)
        w.add_quest_matar(30994, "Zone Boars", 8994, "Zone Boar", 1, 170, 0, 3, npc_entrega=giver)
        w.add_quest_matar(30995, "Other Zone", 8995, "Other Ape", 1, 450, 0, 3, npc_entrega=giver)
        # v2.89: quest da mesma zona, mas de outro NPC a 160 (o lote nao vai buscar)
        w.add_quest_matar(30996, "Far Giver", 8996, "Far Fox", 1, 60, -20, 3, npc_entrega=("Hunter Hun", 1, 180, 0))
        w.add_grupo(4, 8996, "Far Fox", 1, 60, -20, raio=6, hp=120)
        w.add_grupo(4, 8991, "Grey Wolf", 1, 90, 0, raio=6, hp=120)
        w.add_grupo(4, 8992, "Black Wolf", 1, 100, 20, raio=6, hp=120)
        w.add_grupo(4, 8993, "Far Bear", 2, 600, 0, raio=6, hp=120)
        w.add_grupo(4, 8994, "Zone Boar", 1, 170, 0, raio=6, hp=120)
        w.add_grupo(4, 8995, "Other Ape", 1, 450, 0, raio=6, hp=120)
        c = w.add_char("Lote", campos=CAMPOS, hp=90000, dano=200)
        c.carregar()
        npc = w.npcs[0]
        # zona A (onde esta o personagem e o Elder) e zona B, na mesma cena 1 (como Green Scarp e Sky Village)
        c.lua("WBOT_ZONAS = {{1, 1, -50, 60, 200, -60, 1, 60, 'Zone A'}, {2, 1, 300, 60, 700, -60, 1, 60, 'Zone B'}}")
        xp = {30991: 9000, 30992: 5000, 30993: 4000, 30994: 3000, 30995: 90000, 30996: 6000}
        alvos = {30991: (1, 90, 0), 30992: (1, 100, 20), 30993: (2, 600, 0), 30994: (1, 170, 0), 30995: (1, 450, 0),
                 30996: (1, 60, -20)}
        hun = [n for n in w.npcs if n["nome"] == "Hunter Hun"][0]
        c.lua("WBOT_QROTA = {}")   # so as quests do teste
        for q, (tc, tx, ty) in alvos.items():
            g = hun if q == 30996 else npc
            c.lua("WBOT_QROTA[%d] = {20, 1, 99, 0, %d, {}, %d, %d, {%d, %d, %d, 3}}" % (q, xp[q], g["tipo"], g["tipo"], tc, tx, ty))
        for g in (npc, hun):
            c.lua("WBOT_QROTA_NPC[%d] = {'%s', 1, %d, %d}" % (g["tipo"], g["nome"], g["x"], g["y"]))
        c.lua("WBOT_SetCfg('WBotQRota', '1'); WBOT_SetCfg('WBotQPxO', '1'); WBOT_SetCfg('WBotQRotaLocal', '0'); WBOT_QLigarDesligar(true)")
        pegou = []
        for _ in range(150):
            sim.rodar(w, 1)
            for q in alvos:
                if q in c.quests and q not in pegou:
                    pegou.append(q)
            if 30991 in pegou and c.quests.get(30991, {}).get("feito", 0) > 0:
                break
        r.checa(pegou[:1] == [30991], "comecou pela da zona, nao pela de XP maior em outra zona (%s)" % pegou)
        r.checa(set(pegou[:3]) == {30991, 30992, 30994}, "pegou as 3 da zona juntas antes de ir matar (%s)" % pegou)
        r.checa(30995 not in pegou and 30993 not in pegou, "outra zona e outro mapa ficaram para depois")
        r.checa(30996 not in pegou, "o lote nao foi ao NPC a 160 (%s)" % pegou)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def grade_da_cave(lua, cena):
    """{(x, y)} andaveis, da WBOT_ASTAR_GRADE do bundle"""
    n = lua.eval("table.concat(WBOT_ASTAR_GRADE[%d][5], ';')" % cena)
    x0, y0 = lua.eval("WBOT_ASTAR_GRADE[%d][1]" % cena), lua.eval("WBOT_ASTAR_GRADE[%d][2]" % cena)
    import re
    g = set()
    for dy, linha in enumerate(str(n).split(";")):
        x = int(x0)
        for l, q in re.findall(r"([a-d])(\d+)", linha):
            if l != "a":
                g.update((x + k, int(y0) + dy) for k in range(int(q)))
            x += int(q)
    return g


def astar_snake_cave():
    """v2.212 (usuario: "vamos testar a cave SC com o sistema A*"): -wir na Snake Cave com o bloqueio real do .blb:
    chega aos lugares da cave inteira sem bater, desvia de obstaculo que nao esta no mapa e desiste na porta fechada."""
    import time
    r = Relatorio("A*: Snake Cave com o bloqueio real (-wir)")
    casos = [("entrada -> Avatar (centro da espiral)", (472, -208), (117, -139), None),
             ("entrada -> Dicephalous Snake", (472, -208), (456, -54), None),
             ("Snake Head Witch -> Soul of Snake Demon (norte)", (207, -148), (112, 199), None),
             ("Soul -> entrada (cave toda)", (112, 199), (472, -208), None),
             ("obstaculo fora do mapa", (207, -148), (200, -46), "pedra"),
             ("porta fechada", (200, -46), (190, 30), "porta")]
    for nome, a, b, extra in casos:
        w = sim.Mundo(212)
        try:
            c = w.add_char("Andador", x=a[0], y=a[1], campos=CAMPOS)
            c.cena = 2
            c.vel = 12
            c.carregar()
            w.grade = grade_da_cave(c.L, 2)
            if extra == "pedra":
                w.paredes = [((201, -100), (240, -100))]   # o corredor ali vai de 196 a ~208: sobra a beirada
            if extra == "porta":
                w.paredes = [((150, -11), (240, -11))]
                c.lua("local o = WBOT_RotaObjs; WBOT_RotaObjs = function(t) if t == 173 then return {1} end return o(t) end")
            c.lua("WBOT_Comando('-wir %d %d')" % b)
            r.checa(bool(c.L.eval("WBOT.wir ~= nil")), nome + ": comando aceito")
            t0, pico = w.t, 0.0
            while w.t - t0 < 400 and c.L.eval("WBOT.wir ~= nil"):
                k = time.perf_counter()
                w.passo(0.1)
                pico = max(pico, time.perf_counter() - k)
            d = math.hypot(c.x - b[0], c.y - b[1])
            info = "%s: %.0f s, a %.1f do destino, %d batidas, %d pedidos, maior passo %.0f ms" % (
                nome, w.t - t0, d, w.batidas, len(c.pedidos_andar), pico * 1000)
            if extra == "porta":
                r.checa(d > 20 and not c.L.eval("WBOT.wir ~= nil"), info + " (parou na porta e desistiu)")
            else:
                r.checa(d <= 2, info)
                if extra is None:
                    r.checa(w.batidas == 0, nome + ": nao bateu em nada")
            checa_erros(r, [c])
        finally:
            w.fechar()
    # coordenada dentro da pedra e fora da cave
    w = sim.Mundo(213)
    try:
        c = w.add_char("Andador", x=0, y=0, campos=CAMPOS)
        c.carregar()
        c.lua("WBOT_Comando('-wir 10 10')")
        r.checa(not c.L.eval("WBOT.wir ~= nil"), "fora da Snake Cave o comando so avisa")
        c.cena, c.x, c.y = 2, 472, -208
        c.lua("WBOT_Comando('-wir 250 100')")
        r.checa(not c.L.eval("WBOT.wir ~= nil"), "coordenada dentro da parede so avisa")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def caverun_conversa_bosses():
    """v2.214 (print do usuario no TestServer: o bot nao abriu dialogo com os NPCs da Snake Cave): os chefes que comecam
    pela conversa e o teleporte da Witch, no oficial e no Nimbus (funcoes de NPC so depois do WBOTT; teleporte em Lua)."""
    r = Relatorio("Cave run: conversa com os bosses da Snake Cave (oficial e Nimbus)")
    for nimbus in (False, True):
        qual = "Nimbus" if nimbus else "oficial"
        w = sim.Mundo(217)
        try:
            w.renascer, w.nimbus = 9999, nimbus
            conv = {}
            for t, nome, x, y, cv in ((176, "Polluted Poison Mushroom", 456, -54, {"tipo": 156, "nome": "Dicephalous Snake", "dois": True, "espera": 0.5}),
                                      (158, "Avatar of Snake Demon", 117, -141, {"tipo": 158, "nome": "Avatar of Snake Demon"}),
                                      (157, "Ghost Wind Tao", 59, 117, {"tipo": 157, "nome": "Ghost Wind Tao", "espera": 6})):
                n = w.add_npc(t, nome, 2, x, y)
                n["conversa"] = conv[t] = cv
            soul = w.add_mob(159, "Soul of Snake Demon", 2, 113, 199, hp=600, dano=5, agressivo=0)
            w.add_estacao(3, 180, "Snake Head Witch", 2, 118, -149)
            w.add_estacao(4, 9999, "Chegada", 2, 207, -148)
            w.add_linha(3, 4)
            for tp, x, y in ((184, 472, -210), (178, 118, 201)):
                n = w.add_npc(tp, "Elite Ghost Captain" if tp == 184 else "Soul in Durance", 2, x, y)
                n["saida"] = (1, -172, -208)
            c = w.add_char("Conversa", x=472, y=-208, campos=CAMPOS, cfg={"WBotCaveRun": "2B", "WBotBoss2": "1111"})
            c.cena, c.vel = 2, 12
            c.carregar()
            if nimbus:
                c.L.execute("""SIM_N1, SIM_N2 = uiUserHelpFindNpcObjectIdListByTableId, uiUserHelpInteractiveByClassId
                    uiUserHelpFindNpcObjectIdListByTableId, uiUserHelpInteractiveByClassId = false, false
                    local o = uiSendTestEvent
                    uiSendTestEvent = function(e)
                        if e == "WBOTT" then
                            uiUserHelpFindNpcObjectIdListByTableId = function(t) local l = SIM_N1(t); return l and l[1] end
                            uiUserHelpInteractiveByClassId = SIM_N2
                            return
                        end
                        return o(e)
                    end""")
            w.grade = grade_da_cave(c.L, 2)
            c.lua("WBOT_LigarDesligar()")
            t0, mortos, saiu = w.t, [], None
            while w.t - t0 < 700 and saiu is None:
                w.passo(0.2)
                for t, cv in conv.items():
                    if cv.get("mob") and not cv["mob"].vivo and t not in mortos:
                        mortos.append(t)
                if not soul.vivo and 159 not in mortos:
                    mortos.append(159)
                if c.cena != 2 or w.saidas_cave:
                    saiu = w.t - t0
            r.checa([x[1:] for x in w.conversas] == [(176, "Step2"), (176, "Ready"), (158, "Step2"), (157, "Step2")],
                    "%s: conversou uma vez com cada um: %s" % (qual, w.conversas))
            r.checa(mortos == [176, 158, 157, 159], "%s: matou os 4, na ordem: %s" % (qual, mortos))
            r.checa(len(w.teleportes) == 1, "%s: teleporte da Witch: %s" % (qual, w.teleportes))
            r.checa(saiu is not None, "%s: saiu da cave em %s s (%.0f,%.0f %s)" % (qual, saiu and int(saiu), c.x, c.y,
                    c.L.eval("SIM_WIDGET('lbEstado')._texto")))
            checa_erros(r, [c])
        finally:
            w.fechar()
    return r


def caverun_bosses_snake():
    """v2.213 (usuario): Snake Cave: caixas com o nome dos bosses junto ao Full cave; o bot vai direto a cada boss
    marcado (A*), com o bloqueio real e as portas fechadas ate o boss que as abre morrer, e sai da cave."""
    r = Relatorio("Cave run: bosses escolhidos na Snake Cave")
    w = sim.Mundo(215)
    try:
        c = w.add_char("Escolha", campos=CAMPOS)
        c.carregar()
        clica = "WBOT_CvBoss({getChecked = function() return %s end}, %d)"
        ler = lambda: (c.L.eval("WBOT_GetCfg('WBotBoss2')"), c.L.eval("WBOT_GetCfg('WBotCaveRun')"))
        c.lua("WBOT.cvSel = 2; WBOT_CRDesenhar()")
        nomes = [c.L.eval("SIM_WIDGET('lbCvB%d')._texto" % i) for i in range(1, 5)]
        r.checa(nomes == ["Dicephalous Snake", "Avatar of Snake Demon", "Ghost Wind Tao", "Soul of Snake Demon"], "nomes: %s" % nomes)
        r.checa(c.L.eval("SIM_WIDGET('lbCvOp1')._texto") == "Full cave" and c.L.eval("SIM_WIDGET('lbCvOp2')._texto") == "Guild quest (kill list)"
                and not c.L.eval("SIM_WIDGET('cbCvOp3')._visivel"), "modos: Full cave e Guild quest (v2.218)")
        r.checa(not any(c.L.eval("SIM_WIDGET('cbCvB%d')._marcado == true" % i) for i in range(1, 5)), "comecam desmarcados")
        c.lua(clica % ("true", 1))
        r.checa(ler() == ("1000", "2B"), "marcar Dicephalous: %s %s" % ler())
        c.lua(clica % ("true", 4))
        r.checa(ler() == ("1111", "2B"), "marcar o Soul marca Avatar e Ghost Wind Tao: %s %s" % ler())
        c.lua(clica % ("false", 2))
        r.checa(ler() == ("1000", "2B"), "desmarcar a Avatar desmarca quem depende dela: %s %s" % ler())
        c.lua(clica % ("false", 1))
        r.checa(ler() == ("0000", ""), "nenhum marcado = nenhum modo: %s %r" % ler())
        c.lua(clica % ("true", 3))
        c.lua("WBOT_CvOpcao({getChecked = function() return true end, SetChecked = function() end}, 1)")
        r.checa(ler() == ("0000", "2F"), "Full cave desmarca os bosses: %s %s" % ler())
        n0 = c.L.eval("(function() WBOT.caveRun = WBOT_CaveRunNovo(); WBOT_CaveVarSync(); return table.getn(WBOT_CAVE_ROTA[2]) end)()")
        r.checa(n0 == 190, "Full cave: a rota desenhada inteira (%s pontos)" % n0)
        checa_erros(r, [c])
    finally:
        w.fechar()
    boss = {176: ("Dicephalous Snake", 456, -54), 158: ("Avatar of Snake Demon", 117, -139),
            157: ("Ghost Wind Tao", 59, 117), 159: ("Soul of Snake Demon", 112, 199)}
    for escolha, ordem in (("1000", [176]), ("0100", [158]), ("1111", [176, 158, 157, 159])):
        w = sim.Mundo(216)
        try:
            w.renascer = 9999
            mobs = {t: w.add_mob(t, n, 2, x + 1, y, hp=600, dano=5, agressivo=0) for t, (n, x, y) in boss.items()}
            # um mob no caminho da entrada, parado: nao pode ser puxado
            parado = w.add_mob(171, "Elite Jungle Boa", 2, 440, -141, hp=500, dano=5, agressivo=0)
            w.portas = [(mobs[158], ((185, -11), (205, -11))), (mobs[157], ((50, 164), (68, 164)))]
            w.add_estacao(3, 180, "Snake Head Witch", 2, 118, -149)
            w.add_estacao(4, 9999, "Chegada", 2, 207, -148)
            w.add_linha(3, 4)
            for tp, x, y in ((184, 472, -210), (178, 118, 201)):
                n = w.add_npc(tp, "Elite Ghost Captain" if tp == 184 else "Soul in Durance", 2, x, y)
                n["saida"] = (1, -172, -208)
            c = w.add_char("Bosses", x=472, y=-208, campos=CAMPOS, cfg={"WBotCaveRun": "2B", "WBotBoss2": escolha})
            c.cena, c.vel = 2, 12
            c.carregar()
            w.grade = grade_da_cave(c.L, 2)
            # no simulador os chefes ja estao prontos para lutar (sem a conversa)
            c.lua("for _, ac in ipairs(WBOT_CAVE_ACAO[2]) do if ac.tipo == 'falar' then ac.tipo, ac.nome, ac.chefe_nome, ac.chefe = "
                  "'boss', ac.chefe_nome or ac.nome, ac.chefe_nome or ac.nome, ac.npc end end")
            c.lua("WBOT_LigarDesligar()")
            t0, mortos, saiu = w.t, [], None
            while w.t - t0 < 700 and saiu is None:
                w.passo(0.2)
                for t, m in mobs.items():
                    if not m.vivo and t not in mortos:
                        mortos.append(t)
                if c.cena != 2 or w.saidas_cave:
                    saiu = w.t - t0
            r.checa(mortos == ordem, "%s: matou so os marcados, na ordem: %s" % (escolha, [boss[t][0] for t in mortos]))
            r.checa(saiu is not None, "%s: saiu da cave em %s s" % (escolha, "%.0f" % saiu if saiu else "nunca (%.0f,%.0f) %s" % (
                c.x, c.y, c.L.eval("SIM_WIDGET('lbEstado')._texto"))))
            r.checa(parado.hp == 500, "%s: nao puxou o mob parado no caminho" % escolha)
            r.checa(w.batidas <= 3, "%s: %d batidas na parede" % (escolha, w.batidas))
            checa_erros(r, [c])
        finally:
            w.fechar()
    return r


def astar_snake_follow():
    """v2.212: Follow na Snake Cave com o seguido longe, do outro lado da pedra e sem trilha: vai pelo A*; com o A*
    desligado (-wastar) nao chega no mesmo tempo."""
    r = Relatorio("A*: Follow na Snake Cave")
    fim = {}
    for liga in (True, False):
        w = sim.Mundo(214)
        try:
            g = w.add_char("Guia", x=456, y=-54, campos=CAMPOS)
            s = w.add_char("Seguidor", x=300, y=-206, campos=CAMPOS,
                           cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotAstar": "1" if liga else "0"})
            for c in (g, s):
                c.cena, c.vel = 2, 12
            w.formar_time("Guia", ["Guia", "Seguidor"])
            g.carregar()
            s.carregar()
            w.grade = grade_da_cave(s.L, 2)
            s.lua("WBOT_LigarDesligar()")
            t0 = w.t
            while w.t - t0 < 60 and math.hypot(g.x - s.x, g.y - s.y) > 10:
                w.passo(0.2)
            fim[liga] = (w.t - t0, math.hypot(g.x - s.x, g.y - s.y), w.batidas)
            if liga:
                # o seguido anda pela cave: o seguidor acompanha
                for alvo in ((386, -100), (320, -130), (250, -145), (207, -130)):
                    g.lua("WBOT_Comando('-wir %d %d')" % alvo)
                    for _ in range(75):
                        w.passo(0.2)
                r.checa(math.hypot(g.x - 207, g.y + 130) <= 2, "o seguido chegou aos pontos (%.0f,%.0f)" % (g.x, g.y))
                r.checa(math.hypot(g.x - s.x, g.y - s.y) <= 15, "acompanhou o seguido andando (a %.0f)" % math.hypot(g.x - s.x, g.y - s.y))
            checa_erros(r, [g, s])
        finally:
            w.fechar()
    r.checa(fim[True][1] <= 10, "A* ligado: chegou nele em %.0f s (a %.0f, %d batidas)" % fim[True])
    r.checa(fim[False][1] > 10 or fim[False][0] > fim[True][0], "A* desligado: %.0f s, a %.0f, %d batidas" % fim[False])
    return r


def _menu(c, membro, k):
    """clica no botao k do menu do membro (WBOT_TmClique)"""
    c.lua("""
        WBOT.tmNome = WBOT.tmNome or {}
        for i = 1, 4 do local _,_,_,_,_,_,n = uiTeamGetMemberInfo(i); WBOT.tmNome[i] = n; if n == "%s" then SIM_I = i end end
        WBOT_TmClique(SIM_I, %d)
    """ % (membro, k))


def ordem_vem():
    """v2.234 (usuario, menu do time): "Come": o membro vem ate mim, de longe, sem lutar no caminho; com o bot dele
    cacando, seguindo outro ou parado, e na cave contornando a pedra."""
    r = Relatorio("Menu do time: Come (vem ate mim)")
    for modo in ("cacando", "parado", "cave"):
        w = sim.Mundo(234)
        try:
            g = w.add_char("Guia", x=120 if modo != "cave" else 456, y=0 if modo != "cave" else -54, campos=CAMPOS)
            s = w.add_char("Membro", x=0 if modo != "cave" else 300, y=0 if modo != "cave" else -206, campos=CAMPOS)
            if modo == "cave":
                for c in (g, s):
                    c.cena, c.vel = 2, 12
            else:
                w.add_grupo(6, 7001, "Wild Wolf", 1, 60, 0, raio=6)
            w.formar_time("Guia", ["Guia", "Membro"])
            g.carregar()
            s.carregar()
            if modo == "cave":
                w.grade = grade_da_cave(s.L, 2)
            if modo != "parado":
                s.lua("WBOT_LigarDesligar()")
            sim.rodar(w, 2)
            _menu(g, "Membro", 1)
            t0, m0, est = w.t, s.mortes, set()
            while w.t - t0 < 70 and math.hypot(g.x - s.x, g.y - s.y) > 3.5:
                w.passo(0.2)
                est.add(int(g.L.eval("WBOT_OrdemEstadoDe('Membro')") or 0))
            d = math.hypot(g.x - s.x, g.y - s.y)
            r.checa(d <= 3.5 and s.mortes == m0, "%s: chegou em %d s (a %.1f), sem lutar no caminho" % (modo, w.t - t0, d))
            r.checa(2 in est, "%s: o botao mostra que esta vindo" % modo)
            sim.rodar(w, 8)
            r.checa(math.hypot(g.x - s.x, g.y - s.y) <= 4, "%s: espera ao lado" % modo)
            sim.rodar(w, 14)
            r.checa(bool(s.L.eval("WBOT.vem == nil")) and bool(s.L.eval("WBOT.ligado")) == (modo != "parado"), "%s: volta ao que fazia" % modo)
            checa_erros(r, [g, s])
        finally:
            w.fechar()
    # quem nao esta no time nao manda; ordem velha nao vale
    w = sim.Mundo(235)
    try:
        g = w.add_char("Guia", x=50, campos=CAMPOS)
        s = w.add_char("Membro", campos=CAMPOS)
        g.carregar()
        s.carregar()
        g.lua("WBOT_OrdemMandar('Membro', 'vem')")
        sim.rodar(w, 5)
        r.checa(s.x < 1, "fora do time: ignora")
        w.formar_time("Guia", ["Guia", "Membro"])
        with open(os.path.join(w.dir, "wbot_ordem_Membro.txt"), "w") as f:
            f.write("velha\t%d\tvem\tGuia\t1\t50\t0\n" % (cen_login.time.time() - 60))
        sim.rodar(w, 5)
        r.checa(s.x < 1, "ordem de 1 min atras: ignora")
    finally:
        w.fechar()
    return r


def ordem_segura():
    """v2.234 (usuario: caves e boss elite): "Hold": marca a posicao do membro e ele fica ali; se defende e volta ao
    ponto; "Free" solta; a Fay cura quem esta ao alcance sem sair do lugar."""
    r = Relatorio("Menu do time: Hold (fica parado na posicao)")
    w = sim.Mundo(236)
    try:
        g = w.add_char("Guia", x=6, campos=CAMPOS)
        s = w.add_char("Membro", campos=CAMPOS, cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"})
        w.formar_time("Guia", ["Guia", "Membro"])
        g.carregar()
        s.carregar()
        s.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 5)
        _menu(g, "Membro", 6)
        sim.rodar(w, 2)
        px, py = s.x, s.y
        r.checa(int(g.L.eval("WBOT_OrdemEstadoDe('Membro')")) == 1, "o botao mostra Hold ligado")
        w.add_grupo(3, 7001, "Wild Wolf", 1, 22, 0, raio=2)
        g.x = 60
        longe = 0
        for _ in range(100):
            w.passo(0.2)
            longe = max(longe, math.hypot(s.x - px, s.y - py))
        r.checa(longe <= 1.5 and s.mortes == 0, "o seguido foi a 60 e ha mobs perto: nao sai do lugar nem puxa (%.1f)" % longe)
        lobo = w.add_mob(7001, "Wild Wolf", 1, s.x + 3, s.y, agressivo=8)
        for _ in range(125):
            w.passo(0.2)
            longe = max(longe, math.hypot(s.x - px, s.y - py))
        r.checa(not lobo.vivo and longe <= 7, "atacado: mata quem bate, sem se afastar (%.1f)" % longe)
        sim.rodar(w, 6)
        r.checa(math.hypot(s.x - px, s.y - py) <= 2, "volta ao ponto (%.1f)" % math.hypot(s.x - px, s.y - py))
        _menu(g, "Membro", 6)
        sim.rodar(w, 25)
        r.checa(math.hypot(s.x - g.x, s.y - g.y) <= 12, "Free: volta a seguir (a %.0f)" % math.hypot(s.x - g.x, s.y - g.y))
        _menu(g, "Membro", 6)
        sim.rodar(w, 2)
        s.lua("WBOT_LigarDesligar()")
        r.checa(bool(s.L.eval("WBOT.segura == nil")), "Stop cancela o Hold")
        checa_erros(r, [g, s])
    finally:
        w.fechar()
    w = sim.Mundo(237)
    try:
        g = w.add_char("Guia", x=8, campos=CAMPOS)
        o = w.add_char("Longe", x=40, campos=CAMPOS)
        fay = w.add_char("Fada", classe="EV_PARTY_BH", campos=CAMPOS, cfg={"WBotFay": "1", "WBotFKeys": "7", "WBotFIni": "60", "WBotFAte": "95"})
        w.formar_time("Guia", ["Guia", "Longe", "Fada"])
        for c in (g, o, fay):
            c.carregar()
        fay.lua("SIM_LIGAR_CURA(); SIM_CAMPO('ebFKeys', '7'); SIM_CAMPO('ebFIni', '60'); SIM_CAMPO('ebFAte', '95'); WBOT_FayCarregar(); WBOT_LigarDesligar()")
        sim.rodar(w, 2)
        _menu(g, "Fada", 6)
        sim.rodar(w, 2)
        g.hp, o.hp = int(g.maxhp * 0.45), int(o.maxhp * 0.3)
        sim.rodar(w, 40)
        r.checa(g.hp >= 0.9 * g.maxhp, "Fay parada cura quem esta ao alcance (%d%%), mesmo com outro ferido longe" % (100 * g.hp / g.maxhp))
        r.checa(math.hypot(fay.x, fay.y) <= 1.5, "Fay nao saiu do lugar (%.1f)" % math.hypot(fay.x, fay.y))
        _menu(g, "Fada", 1)
        sim.rodar(w, 8)
        r.checa(math.hypot(fay.x - g.x, fay.y - g.y) <= 4 and bool(fay.L.eval("WBOT.segura == nil")), "Come depois do Hold: vem")
        checa_erros(r, [g, o, fay])
    finally:
        w.fechar()
    return r


def ordem_reset():
    """v2.234: "Reset": recarrega o WBOT do membro (o mesmo do -wbotr) e da Start, estivesse ligado ou parado; a ordem
    nao se repete depois da recarga."""
    r = Relatorio("Menu do time: Reset (recarrega e da Start)")
    for estava in ("ligado", "parado", "so Fay"):
        w = sim.Mundo(238)
        try:
            g = w.add_char("Guia", x=4, campos=CAMPOS)
            s = w.add_char("Membro", campos=CAMPOS)
            w.formar_time("Guia", ["Guia", "Membro"])
            g.carregar()
            s.carregar()
            if estava != "parado":
                s.lua("WBOT_LigarDesligar()")
            if estava == "so Fay":
                s.lua("WBOT.soFay = true")
            src = open(sim.BUNDLE, "rb").read().decode("latin-1")
            caminho = os.path.join(w.dir, "frm_wbot.lua").replace("\\", "/")
            cargas = 0
            s.lua("WBOT_ActRecarregar = function() SIM_PEDIU = true end; WBOT.velho = true")
            sim.rodar(w, 2)
            _menu(g, "Membro", 10)
            for _ in range(100):
                w.passo(0.2)
                if s.L.eval("SIM_PEDIU"):
                    cargas += 1
                    s.lua("SIM_PEDIU = nil")
                    s.L.globals().SIM_CARREGAR(src, "@" + caminho)
            r.checa(cargas == 1 and bool(s.L.eval("WBOT.velho == nil")), "%s: recarregou uma vez (%d)" % (estava, cargas))
            r.checa(bool(s.L.eval("WBOT.ligado")), "%s: bot ligado depois do Reset" % estava)
            r.checa(bool(s.L.eval("WBOT.soFay")) == (estava == "so Fay"), "%s: modo mantido" % estava)
            checa_erros(r, [g, s])
        finally:
            w.fechar()
    return r


def _botao(g, membro, k):
    """(texto, ativo) do botao k do menu do membro, lido por quem clica"""
    g.lua("""
        for i = 1, 4 do local _,_,_,_,_,_,n = uiTeamGetMemberInfo(i); if n == "%s" then SIM_I = i end end
        WBOT_TmTextos(SIM_I, SIM_WIDGET("frmWBotTm" .. SIM_I), "%s")
        SIM_B = SIM_WIDGET("btTm" .. SIM_I .. "_%d")
    """ % (membro, membro, k))
    return g.L.eval("SIM_B:GetText()"), not bool(g.L.eval("rawget(SIM_B, '_inativo') == true"))


def ordem_ataca_recua():
    """v2.235 (usuario): "Attack" ataca o alvo que selecionei (de Hold: volta ao ponto; seguindo outro mob: troca);
    "Back" para de atacar, se afasta do boss e fica ali."""
    r = Relatorio("Menu do time: Attack e Back")
    w = sim.Mundo(2350)
    try:
        g = w.add_char("Guia", x=10, campos=CAMPOS)
        s = w.add_char("Membro", campos=CAMPOS)
        w.formar_time("Guia", ["Guia", "Membro"])
        g.carregar()
        s.carregar()
        sim.rodar(w, 2)
        r.checa(_botao(g, "Membro", 2) == ("Attack", False) and _botao(g, "Membro", 7) == ("Back", False), "bot parado: Attack e Back desligados")
        s.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 2)
        r.checa(_botao(g, "Membro", 2)[1] and _botao(g, "Membro", 7)[1], "bot ligado: Attack e Back ativos")
        _menu(g, "Membro", 6)
        sim.rodar(w, 2)
        px, py = s.x, s.y
        perto = w.add_mob(7001, "Wild Wolf", 1, 3, 3, hp=5000, agressivo=0)
        boss = w.add_mob(7002, "Elite Boss", 1, 12, 0, hp=100000, dano=5, agressivo=0)
        sim.rodar(w, 3)
        g.alvo = 0
        _menu(g, "Membro", 2)
        sim.rodar(w, 3)
        r.checa(boss.hp == 100000 and perto.hp == 5000, "sem alvo selecionado: nao manda nada")
        g.alvo = boss.id
        _menu(g, "Membro", 2)
        sim.rodar(w, 12)
        r.checa(boss.hp < 100000 and perto.hp == 5000, "Attack em Hold: bate no boss (%d) e nao no mob ao lado" % boss.hp)
        r.checa(math.hypot(s.x - boss.x, s.y - boss.y) <= 5, "foi ate o boss")
        lobo = w.add_mob(7001, "Wild Wolf", 1, s.x + 2, s.y, hp=5000, agressivo=8)
        h0 = boss.hp
        sim.rodar(w, 8)
        r.checa(boss.hp < h0 and lobo.hp == 5000, "outro mob batendo: continua no boss")
        w.mobs.pop(lobo.id)
        _menu(g, "Membro", 7)
        sim.rodar(w, 2)
        h1 = boss.hp
        sim.rodar(w, 6)
        d = math.hypot(s.x - g.x, s.y - g.y)
        r.checa(d >= 10.5 and boss.hp == h1, "Back: a %.1f de mim, parou de atacar" % d)
        r.checa(_botao(g, "Membro", 6)[0] == "Free", "fica em Hold no lugar novo")
        bx, by = s.x, s.y
        boss.aggro = None
        g.alvo = boss.id
        _menu(g, "Membro", 2)
        sim.rodar(w, 8)
        r.checa(boss.hp < h1, "Attack de novo: volta a bater")
        boss.hp = 30
        for _ in range(100):
            w.passo(0.2)
            if not boss.vivo:
                break
        sim.rodar(w, 12)
        r.checa(not boss.vivo and math.hypot(s.x - bx, s.y - by) <= 2.5 and bool(s.L.eval("WBOT.ataca == nil")), "boss morto: volta ao ponto (%.1f)" % math.hypot(s.x - bx, s.y - by))
        checa_erros(r, [g, s])
    finally:
        w.fechar()
    # vida baixa nao solta o alvo mandado; parede atras no Back
    w = sim.Mundo(2351)
    try:
        g = w.add_char("Guia", cena=9, x=384, y=84, campos=CAMPOS)
        s = w.add_char("Membro", cena=9, x=383, y=86, campos=CAMPOS)
        w.formar_time("Guia", ["Guia", "Membro"])
        g.carregar()
        s.carregar()
        w.grade = grade_da_cave(s.L, 9)
        s.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 2)
        _menu(g, "Membro", 7)
        sim.rodar(w, 20)
        d = math.hypot(s.x - g.x, s.y - g.y)
        r.checa(d >= 9 and bool(s.L.eval("WBOT.segura ~= nil and WBOT.recua == nil")), "Back com parede perto: achou lado livre (a %.1f)" % d)
        checa_erros(r, [g, s])
    finally:
        w.fechar()
    return r


def ordem_follow_mount_start():
    """v2.235: Follow (liga/desliga em mim), Mount/Dismount e Start/Stop pelo menu do time."""
    r = Relatorio("Menu do time: Follow, Mount, Start/Stop")
    w = sim.Mundo(2352)
    try:
        g = w.add_char("Guia", x=30, campos=CAMPOS)
        o = w.add_char("Outro", x=-30, campos=CAMPOS)
        s = w.add_char("Membro", campos=CAMPOS, cfg=dict(CFG_MONTA, WBotFollowAlvo="1"))
        w.formar_time("Outro", ["Outro", "Guia", "Membro"])
        for c in (g, o, s):
            c.carregar()
        sim.rodar(w, 2)
        r.checa(_botao(g, "Membro", 5)[0] == "Start" and _botao(g, "Membro", 3)[0] == "Follow", "bot parado: Start e Follow")
        _menu(g, "Membro", 3)
        sim.rodar(w, 14)
        r.checa(math.hypot(s.x - g.x, s.y - g.y) <= 8 and bool(s.L.eval("WBOT.ligado")), "Follow com o bot parado: liga e me segue (nao o outro)")
        r.checa(_botao(g, "Membro", 3)[0] == "Unfollow" and _botao(o, "Membro", 3)[0] == "Follow", "botao mostra Unfollow so para mim")
        _menu(g, "Membro", 3)
        sim.rodar(w, 2)
        x0 = s.x
        g.x = 90
        sim.rodar(w, 10)
        r.checa(abs(s.x - x0) <= 3 and _botao(g, "Membro", 3)[0] == "Follow", "Unfollow: nao me segue mais")
        r.checa(not s.montado and _botao(g, "Membro", 4)[0] == "Mount", "a pe: botao Mount")
        _menu(g, "Membro", 4)
        sim.rodar(w, 5)
        r.checa(s.montado and _botao(g, "Membro", 4)[0] == "Dismount", "Mount: montou")
        _menu(g, "Membro", 4)
        sim.rodar(w, 5)
        r.checa(not s.montado, "Dismount: desceu")
        _menu(g, "Membro", 5)
        sim.rodar(w, 2)
        r.checa(not s.L.eval("WBOT.ligado") and _botao(g, "Membro", 5)[0] == "Start", "Stop parou")
        _menu(g, "Membro", 4)
        sim.rodar(w, 5)
        r.checa(s.montado, "Mount vale com o bot parado")
        _menu(g, "Membro", 5)
        sim.rodar(w, 3)
        r.checa(bool(s.L.eval("WBOT.ligado")) and _botao(g, "Membro", 5)[0] == "Stop", "Start ligou")
        checa_erros(r, [g, o, s])
    finally:
        w.fechar()
    # Sync Mount: a ordem vale enquanto o seguido nao mudar; Stop/Start mantem o modo
    w = sim.Mundo(2353)
    try:
        g = w.add_char("Guia", x=4, campos=CAMPOS)
        s = w.add_char("Membro", campos=CAMPOS, cfg=dict(CFG_MONTA, WBotFollow="1", WBotFollowAlvo="1", WBotFollowMonta="1"))
        w.formar_time("Guia", ["Guia", "Membro"])
        g.carregar()
        s.carregar()
        s.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 4)
        _menu(g, "Membro", 4)
        sim.rodar(w, 20)
        r.checa(s.montado, "seguindo com Sync Mount e eu a pe: fica montado")
        s.lua("WBOT.soFay = true")
        _menu(g, "Membro", 5)
        sim.rodar(w, 2)
        _menu(g, "Membro", 5)
        sim.rodar(w, 3)
        r.checa(bool(s.L.eval("WBOT.ligado and WBOT.soFay")), "Stop e Start: volta no mesmo modo")
        checa_erros(r, [g, s])
    finally:
        w.fechar()
    return r


def ordem_mail_sell():
    """v2.235 (usuario): Mail e Sell: vai ao NPC e volta; desligados com o membro dentro de cave, menos na Guild Demesne."""
    r = Relatorio("Menu do time: Mail e Sell")
    casos = (("hold", True, 1), ("parado", False, 1), ("guilda", False, 9), ("cave", False, 2))
    for caso, ligado, cena in casos:
        w = _guilda_mundo(2354)
        try:
            w.add_item(101, "White Robe", 3)
            w.add_item(203, "Junk", 100, vende=False)
            w.add_npc(9500, "Grocer", 1, 300, -480)["func"] = ["shop"]
            w.add_npc(9502, "Post Officer", 1, 190, -480)["func"] = ["mail"]
            x, y = {1: (243.0, -480.0), 9: (384.0, 90.0), 2: (460.0, -207.0)}[cena]
            g = _guilda_char(w, "Guia", {}, token=False, x=x + 3, y=y, cena=cena)
            s = _guilda_char(w, "Membro", {"WBotVendeK": "3:0", "WBotMailGrade": "1:203", "WBotCorreio": "Alt", "WBotBolsaOn": "0"},
                             token=False, x=x, y=y, cena=cena)
            s.lua(w.lua_bolsa_dados())
            s.dinheiro = 100000
            for _ in range(2):
                s.dar_item(101, cor=0)
                s.dar_item(203)
            w.formar_time("Guia", ["Guia", "Membro"])
            grade = grade_da_cave(s.L, cena) if cena != 1 else None
            if cena != 1:
                w.grade = grade
            if ligado:
                s.lua("WBOT_LigarDesligar()")
            sim.rodar(w, 2)
            if caso == "cave":
                r.checa(not _botao(g, "Membro", 8)[1] and not _botao(g, "Membro", 9)[1], "cave: Mail e Sell desligados")
                r.checa(_botao(g, "Membro", 3)[1] and _botao(g, "Membro", 4)[1] and _botao(g, "Membro", 5)[1], "cave: os outros continuam")
                _menu(g, "Membro", 9)
                g.lua("WBOT_OrdemMandar('Membro', 'correio')")
                sim.rodar(w, 5)
                r.checa(s.cena == 2 and bool(s.L.eval("WBOT.bolsa == nil")), "cave: nao sai nem com a ordem mandada")
                checa_erros(r, [g, s])
                continue
            r.checa(_botao(g, "Membro", 8) == ("Mail", True) and _botao(g, "Membro", 9) == ("Sell", True), "%s: Mail e Sell ativos" % caso)
            if caso == "hold":
                _menu(g, "Membro", 6)
                sim.rodar(w, 2)
            px, py = s.x, s.y
            for k, nome in ((9, "Sell"), (8, "Mail")):
                _menu(g, "Membro", k)
                sim.rodar(w, 3)
                t0, txt = w.t, _botao(g, "Membro", k)[0]
                r.checa(txt == "Cancel", "%s: %s mostra Cancel na ida (%s)" % (caso, nome, txt))
                while w.t - t0 < 260 and not (s.L.eval("WBOT.bolsa == nil and WBOT.ordemVolta == nil")):
                    if cena == 9:                 # o bloqueio carregado e so o da Guild Demesne
                        w.grade = grade if s.cena == 9 else None
                    w.passo(0.2)
                fez = len(s.vendidos) if k == 9 else len([c for c in w.cartas if c[1] == "Membro"])
                d = math.hypot(s.x - px, s.y - py)
                r.checa(fez == 2 and s.cena == cena and d <= 3, "%s: %s fez 2 e voltou em %d s (mapa %d, a %.1f) %s" % (
                    caso, nome, w.t - t0, s.cena, d, s.L.eval("SIM_WIDGET('lbEstado')._texto")))
            if caso == "hold":
                sim.rodar(w, 1)
                r.checa(_botao(g, "Membro", 6)[0] == "Free", "continua em Hold")
            _menu(g, "Membro", 9)
            sim.rodar(w, 3)
            r.checa(bool(s.L.eval("WBOT.bolsa == nil")), "%s: nada para vender: nao sai" % caso)
            checa_erros(r, [g, s])
        finally:
            w.fechar()
    return r


def ordem_todos():
    """v2.236 (usuario): painel "All" acima do 1o membro: os mesmos botoes para o time todo; so muda quem ainda nao esta
    assim; Mail/Sell pula quem esta em cave."""
    r = Relatorio("Menu do time: painel All")
    w = sim.Mundo(2360)
    try:
        g = w.add_char("Guia", x=20, campos=CAMPOS)
        ms = [w.add_char(n, x=k * 3.0, campos=CAMPOS, cfg=dict(CFG_MONTA)) for k, n in enumerate(("Ana", "Beto", "Caio"))]
        w.formar_time("Guia", ["Guia", "Ana", "Beto", "Caio"])
        for c in [g] + ms:
            c.carregar()

        def txt(k):
            g.lua("WBOT_TmTodosTextos(SIM_WIDGET('frmWBotTm0')); SIM_B = SIM_WIDGET('btTm0_%d')" % k)
            return g.L.eval("SIM_B:GetText()"), not bool(g.L.eval("rawget(SIM_B, '_inativo') == true"))

        def clica(k, t=3):
            g.lua("WBOT_TmClique(0, %d)" % k)
            sim.rodar(w, t)

        def lig():
            return [bool(c.L.eval("WBOT.ligado")) for c in ms]
        sim.rodar(w, 3)
        r.checa(txt(5) == ("Start", True) and txt(2) == ("Attack", False), "todos parados: Start ativo, Attack inativo")
        ms[0].lua("WBOT_LigarDesligar()")
        sim.rodar(w, 2)
        r.checa(txt(5)[0] == "Start" and txt(2)[1], "um ligado: ainda Start (liga os que faltam)")
        clica(5)
        r.checa(lig() == [True] * 3 and txt(5)[0] == "Stop", "Start: os 3 ligados %s" % lig())
        _menu(g, "Beto", 3)
        sim.rodar(w, 3)
        r.checa(txt(3)[0] == "Follow", "so um me segue: botao Follow")
        clica(3, 8)
        seg = [bool(c.L.eval("WBOT_FollowLigado()")) for c in ms]
        r.checa(seg == [True] * 3 and txt(3)[0] == "Unfollow", "Follow: todos me seguem, sem desligar quem ja seguia %s" % seg)
        _menu(g, "Caio", 6)
        sim.rodar(w, 2)
        clica(6)
        r.checa(all(c.L.eval("WBOT.segura ~= nil") for c in ms) and txt(6)[0] == "Free", "Hold: todos parados, sem soltar quem ja estava")
        boss = w.add_mob(7002, "Elite Boss", 1, 26, 0, hp=100000, dano=3, agressivo=0)
        g.alvo = boss.id
        d0 = [c.dano_feito for c in ms]
        clica(2, 12)
        r.checa(all(c.dano_feito > d for c, d in zip(ms, d0)), "Attack: os 3 batem no boss")
        clica(7, 9)
        ds = [math.hypot(c.x - g.x, c.y - g.y) for c in ms]
        r.checa(min(ds) >= 10, "Back: todos longe de mim %s" % ["%.0f" % d for d in ds])
        w.mobs.pop(boss.id)
        g.alvo = 0
        clica(1, 8)
        ds = [math.hypot(c.x - g.x, c.y - g.y) for c in ms]
        r.checa(max(ds) <= 4, "Come: todos do meu lado %s" % ["%.0f" % d for d in ds])
        ms[0].montado = True
        sim.rodar(w, 1)
        clica(4, 7)
        r.checa(all(c.montado for c in ms) and txt(4)[0] == "Dismount", "Mount: todos montados, sem descer quem ja estava %s" % [(c.montado, c.L.eval("SIM_WIDGET('lbEstado')._texto"), c.L.eval("WBOT.montaJob ~= nil"), c.L.eval("WBOT.vem ~= nil")) for c in ms])
        ms[2].cena = 2
        sim.rodar(w, 2)
        r.checa(txt(9) == ("Sell", True), "um em cave: Sell continua ativo para os outros")
        g.lua("SIM_MSG = nil; uiClientMsg = function(t) SIM_MSG = t end")
        g.lua("WBOT_TmClique(0, 9)")
        m = str(g.L.eval("SIM_MSG"))
        r.checa("All (2)" in m and "not Caio" in m, "Sell: vai para 2 e avisa quem ficou (%s)" % m)
        for c in ms:
            c.cena = 2
        sim.rodar(w, 2)
        r.checa(txt(8) == ("Mail", False) and txt(9) == ("Sell", False), "todos em cave: Mail e Sell inativos")
        for c in ms:
            c.cena = 1
        sim.rodar(w, 2)
        clica(5)
        r.checa(lig() == [False] * 3, "Stop: os 3 parados")
        checa_erros(r, [g] + ms)
    finally:
        w.fechar()
    return r


def menu_do_time():
    """v2.211 (usuario): menu expansivel ao lado do retrato de cada membro do time com o WBOT; 10 botoes em branco."""
    r = Relatorio("Menu ao lado dos membros do time")
    w = sim.Mundo(211)
    try:
        cs = [w.add_char(n, x=k * 2, campos=CAMPOS) for k, n in enumerate(("Guia", "Comwbot", "Sembot", "Outro"))]
        w.formar_time("Guia", ["Guia", "Comwbot", "Sembot", "Outro"])
        g = cs[0]
        for c in (cs[0], cs[1], cs[3]):
            c.carregar()
        # posicoes dos widgets: quadros do jogo e janelinhas (MoveTo_Offset anda de verdade)
        g.lua("""
            POS = {}
            POS["frmWBotTm0"] = {0, 0}
            rawset(SIM_WIDGET("frmWBotTm0"), "MoveTo_Offset", function(self, dx, dy) local p = POS["frmWBotTm0"]; p[1] = p[1] + dx; p[2] = p[2] + dy end)
            for i = 1, 4 do
                SIM_WIDGET("frmMember" .. i):Show()
                POS["frmMember" .. i] = {0, 166 + (i - 1) * 74}
                POS["frmWBotTm" .. i] = {0, 0}
                local n = "frmWBotTm" .. i
                rawset(SIM_WIDGET(n), "MoveTo_Offset", function(self, dx, dy) POS[n][1] = POS[n][1] + dx; POS[n][2] = POS[n][2] + dy end)
            end
            local orig = uiGetWidgetRect
            uiGetWidgetRect = function(wd)
                local p = wd and POS[rawget(wd, "_nome")]
                if p then return p[1], p[2], p[1] + 100, p[2] + 50 end
                return orig(wd)
            end
        """)

        def roda(t):
            for _ in range(int(t / 0.2)):
                w.passo(0.2)

        def ve(n):
            return bool(g.lua("return SIM_WIDGET('%s'):getVisible()" % n))
        roda(4)
        nomes = [g.lua("local _,_,_,_,_,_,n = uiTeamGetMemberInfo(%d); return n" % i) for i in (1, 2, 3)]
        i_com, i_sem, i_out = (nomes.index(n) + 1 for n in ("Comwbot", "Sembot", "Outro"))
        r.checa(ve("frmWBotTm%d" % i_com) and ve("frmWBotTm%d" % i_out), "membros com o WBOT tem o botao")
        r.checa(not ve("frmWBotTm%d" % i_sem) and not ve("frmWBotTm4"), "membro sem o WBOT e lugar vazio nao tem")
        r.checa(ve("btTm%dMais" % i_com) and not ve("btTm%d_1" % i_com), "comeca fechado")
        x, y = (g.lua("return POS['frmWBotTm%d'][%d]" % (i_com, k)) for k in (1, 2))
        r.checa((x, y) == (206, 166 + (i_com - 1) * 74 + 8), "ao lado do retrato (%s,%s)" % (x, y))
        i_1 = min(i_com, i_out)
        r.checa(ve("frmWBotTm0") and g.lua("return POS['frmWBotTm0'][2]") == 166 + (i_1 - 1) * 74 + 8 - 78, "painel All acima do 1o membro")
        r.checa(ve("btTm0Mais") and not ve("btTm0_1"), "All comeca fechado")
        g.lua("WBOT_TmAlternar(0)")
        r.checa(all(ve("btTm0_%d" % k) for k in range(1, 16)) and not ve("btTm%d_1" % i_com), "All aberto: 15 botoes, os outros fechados")
        g.lua("WBOT_TmAlternar(0)")
        g.lua("WBOT_TmAlternar(%d)" % i_com)
        r.checa(all(ve("btTm%d_%d" % (i_com, k)) for k in range(1, 16)) and ve("btTm%dMenos" % i_com), "aberto: 15 botoes")
        r.checa(not ve("btTm%d_1" % i_out), "o menu do outro continua fechado")
        g.lua("POS['frmMember%d'][1] = 300" % i_com)
        roda(1)
        r.checa(g.lua("return POS['frmWBotTm%d'][1]" % i_com) == 506 and ve("btTm%d_10" % i_com), "acompanha a janela do time, aberto")
        g.lua("WBOT_TmAlternar(%d)" % i_com)
        r.checa(not ve("btTm%d_1" % i_com) and ve("btTm%dMais" % i_com), "fecha de novo")
        # v2.215: a janela do WBOT (minimizada, 990x480 transparente) fica por cima depois de clicada
        g.lua("""
            FRENTE = "frmWBot"
            for i = 1, 4 do
                local n = "frmWBotTm" .. i
                rawset(SIM_WIDGET(n), "ShowAndFocus", function(self) FRENTE = n; self:Show() end)
            end
            MX, MY = 900, 20
            uiGetMousePosition = function() return MX, MY end
            -- o clique so chega na janelinha se ela estiver na frente
            function CLICA(i) if FRENTE == "frmWBotTm" .. i then WBOT_TmAlternar(i) end end
        """)
        roda(1)
        r.checa(g.lua("return FRENTE") == "frmWBot", "mouse longe: nao mexe na ordem das janelas")
        certo = 0
        for v in range(6):
            g.lua("FRENTE = 'frmWBot'; local p = POS['frmWBotTm%d']; MX, MY = p[1] + 8, p[2] + 10" % i_com)
            roda(0.8)
            g.lua("CLICA(%d)" % i_com)
            certo += ve("btTm%d_1" % i_com) == (v % 2 == 0)
            g.lua("MX, MY = 900, 20")
            roda(0.4)
        r.checa(certo == 6, "abre e fecha 6 vezes com a janela do WBOT clicada no meio (%d/6)" % certo)
        for i in range(1, 5):
            g.lua("SIM_WIDGET('frmMember%d'):Hide()" % i)
        roda(1)
        r.checa(not ve("frmWBotTm0"), "sem quadros do time: All some")
        checa_erros(r, [cs[0], cs[1], cs[3]])
    finally:
        w.fechar()
    # o XML: 10 botoes por membro, sem texto, menu mais baixo que o passo entre os membros (70)
    import xml.etree.ElementTree as ET
    raiz = ET.parse(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "src", "frm_wbot.xml")).getroot()
    for i in range(0, 5):
        f = [e for e in raiz.iter("Form") if e.get("Name") == "frmWBotTm%d" % i][0]
        bts = [b for b in f if b.get("Name", "").startswith("btTm%d_" % i)]
        fim = max(int(b.get("Location").split(",")[1]) + int(b.get("Location").split(",")[3]) for b in bts)
        r.checa(len(bts) == 15 and [b.get("Text") for b in bts] == ["Come", "Attack", "Follow", "Mount", "Start", "Hold", "Back", "Mail", "Sell", "Reset"] + [""] * 5 and fim <= 74, "XML membro %d: 15 botoes, 5 em branco, altura %d" % (i, fim))
    return r


def follow_sync_sit():
    """v2.96: Follow com "Sync Sit Down (X)": o seguido senta (X), quem segue senta junto, nao ataca enquanto ele esta
    sentado (mesmo com o alvo dele apanhando de outro) e levanta quando ele levanta. Caixa desmarcada = nao senta."""
    r = Relatorio("Follow: Sync Sit Down (X)")
    for marcada in (True, False):
        w = sim.Mundo(23)
        try:
            lid = w.add_char("Guia", campos=CAMPOS)
            cfg = {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}
            if marcada:
                cfg["WBotFollowSit"] = "1"
            seg = w.add_char("Seguidor", x=-12, campos=CAMPOS, cfg=cfg)
            mob = w.add_mob(900, "Big Boar", 1, 6, 3, hp=1000000, agressivo=0)
            w.formar_time("Guia", ["Guia", "Seguidor"])
            lid.carregar()
            seg.carregar()
            seg.lua("WBOT_LigarDesligar()")
            for _ in range(int(8 / 0.2)):
                w.passo(0.2)
            lid.sentado = True                       # o jogador aperta X no seguido
            lid.alvo = mob.id                        # o alvo dele apanha de outro jogador = "em batalha" no arquivo
            dano0 = seg.dano_feito
            sentou_em = None
            for k in range(int(12 / 0.2)):
                mob.hp -= 50
                w.passo(0.2)
                if seg.sentado and sentou_em is None:
                    sentou_em = k * 0.2
            sentado_fim = seg.sentado
            dano_sentado = seg.dano_feito - dano0
            lid.sentado = False
            lid.alvo = 0
            levantou_em = None
            for k in range(int(8 / 0.2)):
                w.passo(0.2)
                if not seg.sentado and levantou_em is None:
                    levantou_em = k * 0.2
            if marcada:
                r.checa(sentou_em is not None and sentou_em <= 6,
                        "seguidor sentou %s s depois do seguido" % (sentou_em if sentou_em is None else "%.1f" % sentou_em))
                r.checa(sentado_fim, "seguidor continua sentado com o seguido sentado")
                r.checa(dano_sentado == 0, "nao atacou com o seguido sentado (dano %d)" % dano_sentado)
                r.checa(levantou_em is not None and levantou_em <= 5,
                        "seguidor levantou %s s depois do seguido" % (levantou_em if levantou_em is None else "%.1f" % levantou_em))
                r.checa(seg.sentou <= 4, "apertos de X: %d" % seg.sentou)
            else:
                r.checa(seg.sentou == 0, "caixa desmarcada: nao apertou X (%d)" % seg.sentou)
            checa_erros(r, [seg, lid])
        finally:
            w.fechar()
    return r


def follow_sai_da_cave():
    """v2.97 (log do Char9 na Snake Cave): o seguido saiu da cave e o seguidor ficou 5 min parado em "going to Elite
    Ghost Captain (to X's map) 111": o caminho ate o NPC de saida era pedido em linha reta (na cave bate na pedra).
    Cave em U (pedra no meio); o NPC de saida fica no outro braco. O seguidor tem de ir pela rota da cave e sair."""
    r = Relatorio("Follow: sai da cave pelo NPC (rota da cave)")
    w = sim.Mundo(31)
    try:
        w.paredes = [((-80, 20), (40, 20))]
        guia = w.add_char("Guia", cena=1, x=5, y=5, campos=CAMPOS)
        seg = w.add_char("Seguidor", cena=2, x=-30, y=0, campos=CAMPOS,
                         cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"})
        npc = w.add_npc(184, "Elite Ghost Captain", 2, -30, 40)
        npc["saida"] = (1, 8, 8)
        w.formar_time("Guia", ["Guia", "Seguidor"])
        pts = [(x, 0) for x in range(-30, 51, 10)] + [(50, y) for y in range(10, 41, 10)] +               [(x, 40) for x in range(40, -51, -10)]
        rota = "{" + ",".join("{%d,%d,0,5}" % p for p in pts) + "}"
        for c in (guia, seg):
            c.carregar()
            c.lua("WBOT_CAVE_ROTA[2] = %s; if WBOT_CAVE_ACAO then WBOT_CAVE_ACAO[2] = nil end; "
                  "WBOT_CAVES_SAIDA[2] = {{184, 'Elite Ghost Captain', -30, 40}}" % rota)
        seg.lua("WBOT_LigarDesligar()")
        saiu = None
        for _ in range(int(120 / 0.2)):
            w.passo(0.2)
            if saiu is None and seg.cena == 1:
                saiu = w.t
                break
        r.checa(saiu is not None and saiu <= 90, "seguidor saiu da cave (t=%s)" % ("%.0f" % saiu if saiu else "nunca"))
        checa_erros(r, [seg])
    finally:
        w.fechar()
    return r


def akgir06_spawn_e_encantar():
    """v2.98 (log do Char1): (1) quest 101: a Aberrance Bamboo Snake 235 nasce sorteada em areas (npc_assign) e o bot
    nao tinha nenhum ponto de spawn dela (1 h parado no mesmo lugar); (2) encantar: tirou a arma do corpo e 2 s depois
    "item not found" (o item volta a bolsa com outro id); acha pelo tipo e encanta."""
    r = Relatorio("Char1: spawns de area sorteada e encantar com id novo")
    w = sim.Mundo(98)
    try:
        c = w.add_char("Enc", campos=CAMPOS)
        c.carregar()
        n = int(c.L.eval("WBOT_QMOBPOS[235] and table.getn(WBOT_QMOBPOS[235]) or 0"))
        r.checa(n >= 3 * 5, "Aberrance Bamboo Snake 235 com pontos de spawn (%d grupos)" % (n // 3))
        c.lua("WBOT_SetCfg('WBotEnc', '1'); WBOT_SetCfg('WBotEncCheia', '1'); WBOT_SetCfg('WBotEncOid', '77'); WBOT_SetCfg('WBotEncCls', '550')")
        c.lua("""local o = uiGetMyInfo; uiGetMyInfo = function(k) if k == 'Np' then return 10, 10 end; return o(k) end
            EV_EQUIP_PART_MAINTRUMP = 30; SIM_EQ = 77; SIM_BOLSA = nil; SIM_START = nil; SIM_NAO = 0
            uiItemGetCurEquipItemByPart = function(p) if p == 30 and SIM_EQ then return SIM_EQ, 550 end; return 0 end
            uiItemUnequip = function(p) SIM_EQ = nil; SIM_BOLSA = 91 end
            uiItemEquipItemByPart = function(oid, p) if oid == SIM_BOLSA then SIM_EQ = SIM_BOLSA; SIM_BOLSA = nil end end
            uiItemGetItemBagCount = function() return 1 end
            uiItemGetItemBagInfoByIndex = function() return 1, 1 end
            uiItemGetItemInfoByCoord = function() if SIM_BOLSA then return SIM_BOLSA, 550 end; return nil end
            uiItemUpdate_GetItemInfo = function(oid) if SIM_BOLSA and oid == SIM_BOLSA then return 'Blue Field Chain Simitar', 0, 0, 1, 100 end; return nil end
            uiItemUpdate_ItemUpdateStart = function(oid) SIM_START = oid end
            local a = WBOT_EncAviso; WBOT_EncAviso = function(t) if string.find(t, 'not found') then SIM_NAO = SIM_NAO + 1 end; return a(t) end""")
        sim.rodar(w, 400)
        st = c.L.eval("SIM_START")
        r.checa(st == 91, "encantou o item pelo id novo (%s)" % st)
        r.checa(int(c.L.eval("SIM_NAO")) == 0, "sem 'item not found' (%s)" % c.L.eval("SIM_NAO"))
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def quest_lady_cristina_ignorada():
    """v2.100 (print do usuario: "Going to Lady Cristina for next quests"; pedido: excluir esse NPC da quest route):
    as quests da Lady Cristina 5306 (874, 875) ficam fora da rota e o "Take next quests" nao vai ate ela."""
    r = Relatorio("Quests da Lady Cristina sao ignoradas")
    w = sim.Mundo(100)
    try:
        c = w.add_char("Lc", campos=CAMPOS)
        c.carregar()
        for q in (874, 875):
            r.checa(c.L.eval("WBOT_QZonaIgnorada(%d)" % q) == "Lady Cristina", "quest %d da Lady Cristina (%s)"
                    % (q, c.L.eval("WBOT_QZonaIgnorada(%d)" % q)))
            r.checa(c.L.eval("WBOT_QProxTipoOk(%d, '', true)" % q) is False, "rota nao pega a %d" % q)
        r.checa(c.L.eval("WBOT_QZonaIgnorada(11)") is None, "quest 11 (Villager) continua valendo")
        c.L.execute("WBOT.qProx = nil; WBOT_QProxLigado = function() return true end; "
                    "WBOT_QProxComecar({1, 473, -517, 'Lady Cristina', 5306})")
        r.checa(c.L.eval("WBOT.qProx") is None, "nao vai a Lady Cristina pegar quest nova")
        c.L.execute("WBOT_QProxComecar({1, 100, 100, 'Villager', 89})")
        r.checa(c.L.eval("WBOT.qProx ~= nil"), "vai a outro NPC normalmente")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r

def quest_darkness_valley_ignorada():
    """v2.99 (print do M da Darkness Valley: "retire as quests desse mapa"): quests com NPC/alvo na Darkness Valley
    inteira (zona 13 e as areas de reborn em volta, ate a Living Zone em x ~500) sao ignoradas."""
    r = Relatorio("Quests da Darkness Valley sao ignoradas")
    w = sim.Mundo(99)
    try:
        c = w.add_char("Dv", campos=CAMPOS)
        c.carregar()
        for q in (701, 702, 703, 706, 708):
            r.checa(c.L.eval("WBOT_QZonaIgnorada(%d)" % q) == "Darkness Valley", "quest real %d e da Darkness Valley (%s)"
                    % (q, c.L.eval("WBOT_QZonaIgnorada(%d)" % q)))
            r.checa(c.L.eval("WBOT_QProxTipoOk(%d, '', true)" % q) is False, "rota nao pega a %d" % q)
        for px, py in ((106, -1845), (504, -2073), (-200, -1900), (100, -2280)):
            r.checa(c.L.eval("WBOT_QPontoIgnorado(1, %d, %d)" % (px, py)) == "Darkness Valley", "ponto %d,%d" % (px, py))
        for px, py in ((0, -1500), (100, -1680), (178, -516)):
            r.checa(c.L.eval("WBOT_QPontoIgnorado(1, %d, %d)" % (px, py)) is None, "ponto de fora %d,%d" % (px, py))
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def bolsa_time_vai_junto():
    """v2.138 (pedido do usuario): "quando algum do time estiver com a caixa lotada, todos seguem o lider para ir a
    venda; somente se as caixas estiverem marcadas; com a caixa desmarcada segue igual (vende sozinho so com a opcao
    de bolsa cheia ligada)". O lider nao tem nada para vender e vai mesmo assim, espera no NPC e o time vende."""
    r = Relatorio("Time: bolsa cheia de quem segue = o lider vai vender junto")
    for marcada in (True, False):
        w = sim.Mundo(238 if marcada else 239)
        try:
            w.add_item(101, "White Robe", 3)
            loja = w.add_npc(9500, "Grocer", 1, 80, 0)
            loja["func"] = ["shop"]
            guia = w.add_char("Guia", x=0, y=0, campos=CAMPOS, cfg={"WBotVendeK": "3:0"})
            seg = w.add_char("Seguidor", x=3, y=0, campos=CAMPOS,
                             cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0",
                                  "WBotVendeK": "3:0", "WBotFollowVende": "1" if marcada else "0"})
            out = w.add_char("Outro", x=-3, y=0, campos=CAMPOS,
                             cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0",
                                  "WBotVendeK": "3:0", "WBotFollowVende": "1"})
            w.formar_time("Guia", ["Guia", "Seguidor", "Outro"])
            for c in (guia, seg, out):
                c.carregar()
                c.lua(w.lua_bolsa_dados())
            for _ in range(10):
                seg.dar_item(101, cor=0)
            for c in (guia, seg, out):
                c.lua("WBOT_LigarDesligar()")
            gmin = 999.0
            omin = 999.0
            for _ in range(int(120 / 0.2)):
                w.passo(0.2)
                gmin = min(gmin, abs(guia.x - 80) + abs(guia.y))
                omin = min(omin, abs(out.x - 80) + abs(out.y))
                if len(seg.vendidos) >= 10 and guia.L.eval("WBOT.bolsa == nil"):
                    break
            import os
            log = "".join(open(os.path.join(w.dir, f), encoding="latin-1").read() for f in os.listdir(w.dir)
                          if f.startswith("wbot_follow_Seg"))
            if marcada:
                r.checa("asking Guia" in log, "quem segue pediu ao lider")
                r.checa(gmin < 8, "o lider (sem nada para vender) foi ao NPC (%.0f)" % gmin)
                r.checa(len(seg.vendidos) == 10, "quem segue vendeu os 10 (%d)" % len(seg.vendidos))
                r.checa(len(guia.vendidos) == 0, "o lider nao vendeu nada (%d)" % len(guia.vendidos))
                r.checa(omin < 20, "o outro seguidor foi junto (%.0f)" % omin)
            else:
                r.checa("asking Guia" not in log, "caixa desmarcada: nao pediu ao lider")
                r.checa(len(seg.vendidos) == 10, "caixa desmarcada: vendeu sozinho (bolsa cheia ligada) (%d)" % len(seg.vendidos))
                r.checa(gmin > 30, "caixa desmarcada: o lider nao foi ao NPC (%.0f)" % gmin)
            checa_erros(r, [guia, seg, out])
        finally:
            w.fechar()
    return r


def encantar_campos():
    """v2.138 (pedido do usuario: perdendo energia, nao responde cacando; mais campos de armas; todos cheios =
    encantar o que der na bolsa): (1) o id do objeto muda ao relogar e a arma equipada nao era achada ("item not
    found" e 30 min parado); (2) campo cheio = o proximo; todos cheios + caixa = item da bolsa."""
    r = Relatorio("Encantar: varios campos, id novo e item da bolsa")
    w = sim.Mundo(138)
    try:
        c = w.add_char("Enc", campos=CAMPOS)
        c.carregar()
        c.lua("WBOT_SetCfg('WBotEnc', '1'); WBOT_SetCfg('WBotEncCheia', '1'); WBOT_SetCfg('WBotEncOid', '77'); WBOT_SetCfg('WBotEncCls', '550');"
              "WBOT_SetCfg('WBotEnc2Oid', '55'); WBOT_SetCfg('WBotEnc2Cls', '630')")
        c.lua("""local o = uiGetMyInfo; SIM_NP = 10; uiGetMyInfo = function(k) if k == 'Np' then return SIM_NP, 10 end; return o(k) end
            EV_EQUIP_PART_MAINTRUMP = 30; SIM_EQ = 1077; SIM_BOLSA = {}; SIM_START = {}; SIM_NAO = 0
            SIM_CHEIO = {[1077] = true}
            uiItemGetCurEquipItemByPart = function(p) if p == 30 and SIM_EQ then return SIM_EQ, 550 end; return 0 end
            uiItemUnequip = function(p) table.insert(SIM_BOLSA, {SIM_EQ, 550}); SIM_EQ = nil end
            uiItemEquipItemByPart = function(oid, p) for i, it in ipairs(SIM_BOLSA) do if it[1] == oid then SIM_EQ = oid; table.remove(SIM_BOLSA, i); return end end end
            table.insert(SIM_BOLSA, {2055, 630}); table.insert(SIM_BOLSA, {3000, 700})
            uiItemGetItemBagCount = function() return 1 end
            uiItemGetItemBagInfoByIndex = function() return 1, 10 end
            uiItemGetItemInfoByCoord = function(b, l, c) local it = SIM_BOLSA[c + 1]; if it then return it[1], it[2] end; return nil end
            uiItemUpdate_GetItemInfo = function(oid) for _, it in ipairs(SIM_BOLSA) do if it[1] == oid then return 'Item' .. oid, 0, 0, SIM_CHEIO[oid] and 100 or 1, 100 end end; return nil end
            uiItemUpdate_CheckUpdateWeaponItem = function(oid) return oid == 3000 end
            uiItemUpdate_ItemUpdateStart = function(oid) table.insert(SIM_START, oid); SIM_CHEIO[oid] = true; SIM_NP = 0
                WBOT_EncEvento('CEV_ITEM_UPTATE_WEAPON_BEGIN'); WBOT_EncEvento('CEV_ITEM_UPTATE_WEAPON_END') end
            local a = WBOT_EncAviso; WBOT_EncAviso = function(t) if string.find(t, 'not found') then SIM_NAO = SIM_NAO + 1 end; return a(t) end""")
        sim.rodar(w, 60)
        st = c.L.eval("SIM_START[1]")
        r.checa(st == 2055, "arma equipada (id novo 1077) cheia: encantou o 2o campo pelo id novo 2055 (%s)" % st)
        r.checa(int(c.L.eval("SIM_NAO")) == 0, "sem 'item not found' (%s)" % c.L.eval("SIM_NAO"))
        r.checa(c.L.eval("SIM_EQ") == 1077, "a arma tirada voltou ao corpo (%s)" % c.L.eval("SIM_EQ"))
        c.lua("SIM_NP = 10; WBOT_SetCfg('WBotEncBag', '1'); WBOT.enc.proxCheia = 0")
        sim.rodar(w, 60)
        st = c.L.eval("SIM_START[2]")
        r.checa(st == 3000, "todos cheios + 'any item in the bag' = encantou o item da bolsa (%s)" % st)
        r.checa(c.L.eval('WBOT_Filho("btEnc6") ~= nil and WBOT_Filho("cbEncBag") ~= nil'), "campos e caixa novos na aba Enhance")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r

def encantar_cacando():
    """v2.139 (logs Char11/Char12/Char9: "unequipping to enhance" e 1 s depois "Equipping the enhanced item again", 30+
    vezes, e "could not unequip (bag full?)" sem a bolsa cheia): o bot segurava so ate tirar a arma; voltava a cacar,
    o personagem andava e o Enhance devolvia a arma. Agora encantar e uma tarefa que segura o bot ate a arma voltar.
    Tambem: arma trocada (o campo tem o tipo antigo) = encanta a arma equipada ("Equipped weapon")."""
    r = Relatorio("Enhance cacando: termina a luta, para, encanta e volta")
    w = sim.Mundo(139)
    try:
        w.add_grupo(8, 7001, "Wild Wolf", 1, 30, 0, raio=8, hp=150)
        c = w.add_char("Enc", campos=CAMPOS, hp=90000, dano=60)
        c.carregar()
        # campo com a arma antiga (tipo 550, id 77) que ele ja trocou: a equipada agora e a 1099 (tipo 999)
        c.lua("WBOT_SetCfg('WBotEnc', '1'); WBOT_SetCfg('WBotEncCheia', '1'); WBOT_SetCfg('WBotEncOid', '1099'); WBOT_SetCfg('WBotEncCls', '999'); WBOT_SetCfg('WBotEncEquip', '1')")
        c.lua("""local o = uiGetMyInfo; SIM_NP = 10; uiGetMyInfo = function(k) if k == 'Np' then return SIM_NP, 10 end; return o(k) end
            EV_EQUIP_PART_MAINTRUMP = 30; SIM_EQ = 1099; SIM_BOLSA = {}; SIM_START = 0; SIM_OK = 0; SIM_CORTE = 0; SIM_TIROU = 0; SIM_BAGFULL = 0
            SIM_NIMB = {[1099] = 10}
            uiItemGetCurEquipItemByPart = function(p) if p == 30 and SIM_EQ then return SIM_EQ, 999 end; return 0 end
            uiItemUnequip = function(p) if SIM_EQ then SIM_TIROU = SIM_TIROU + 1; table.insert(SIM_BOLSA, {SIM_EQ, 999}); SIM_EQ = nil end end
            uiItemEquipItemByPart = function(oid, p) for i, it in ipairs(SIM_BOLSA) do if it[1] == oid then SIM_EQ = oid; table.remove(SIM_BOLSA, i); return end end end
            uiItemGetItemBagCount = function() return 1 end
            uiItemGetItemBagInfoByIndex = function() return 4, 10 end
            uiItemGetItemInfoByCoord = function(b, l, c) if l > 0 then return nil end; local it = SIM_BOLSA[c + 1]; if it then return it[1], it[2] end; return nil end
            uiItemUpdate_GetItemInfo = function(oid) if SIM_NIMB[oid] == nil then return nil end
                for _, it in ipairs(SIM_BOLSA) do if it[1] == oid then return 'Item' .. oid, 0, 0, SIM_NIMB[oid], 100 end end
                if SIM_EQ == oid then return 'Item' .. oid, 0, 0, SIM_NIMB[oid], 100 end; return nil end
            uiItemUpdate_CheckUpdateWeaponItem = function(oid) return SIM_NIMB[oid] ~= nil end
            -- como no jogo: comeca em 0,5 s, termina em 2 s; andar ou apanhar no meio corta (sem ganho)
            uiItemUpdate_ItemUpdateStart = function(oid)
                local dentro = false
                for _, it in ipairs(SIM_BOLSA) do if it[1] == oid then dentro = true end end
                if not dentro or SIM_ENC then return end
                local _, x, y = WBOT_Posicao()
                SIM_START = SIM_START + 1; SIM_ENC = {oid = oid, ini = WBOT_Agora(), x = x, y = y, hp = uiGetMyInfo('Hp')} end
            local a = WBOT_EncAviso; WBOT_EncAviso = function(t) if string.find(t, 'bag full') then SIM_BAGFULL = SIM_BAGFULL + 1 end; return a(t) end
            local t0 = WBOT_EncTick
            WBOT_EncTick = function()
                local E = SIM_ENC
                if E then
                    local agora = WBOT_Agora()
                    local _, x, y = WBOT_Posicao()
                    if not E.comecou and agora - E.ini >= 0.5 then E.comecou = true; WBOT_EncEvento('CEV_ITEM_UPTATE_WEAPON_BEGIN') end
                    if E.comecou and (math.abs(x - E.x) + math.abs(y - E.y) > 0.3) then
                        SIM_ENC = nil; SIM_CORTE = SIM_CORTE + 1; WBOT_EncEvento('CEV_ITEM_UPTATE_WEAPON_END')
                    elseif E.comecou and agora - E.ini >= 2.5 then
                        SIM_ENC = nil; SIM_OK = SIM_OK + 1; SIM_NIMB[E.oid] = SIM_NIMB[E.oid] + 10; SIM_NP = 0
                        WBOT_EncEvento('CEV_ITEM_UPTATE_WEAPON_END')
                    end
                end
                return t0()
            end""")
        c.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 40)
        ok = int(c.L.eval("SIM_OK"))
        r.checa(ok >= 1, "encantou a arma equipada cacando (%d; inicios %s, cortados %s, tirou %s)" % (ok, c.L.eval("SIM_START"), c.L.eval("SIM_CORTE"), c.L.eval("SIM_TIROU")))
        r.checa(int(c.L.eval("SIM_BAGFULL")) == 0, "sem 'bag full?' falso (%s)" % c.L.eval("SIM_BAGFULL"))
        r.checa(c.L.eval("SIM_EQ") == 1099, "a arma voltou ao corpo (%s)" % c.L.eval("SIM_EQ"))
        m0 = c.mortes
        # trocou de arma (o campo ainda tem a antiga, id 1099 tipo 999; a equipada agora e a 2200 tipo 888) e a energia
        # enche de novo no meio da caca: encanta a equipada e segue cacando
        c.lua("SIM_EQ = 2200; SIM_NIMB[2200] = 10; local f = uiItemGetCurEquipItemByPart; uiItemGetCurEquipItemByPart = function(p) if p == 30 and SIM_EQ then return SIM_EQ, (SIM_EQ == 2200 and 888 or 999) end; return 0 end")
        c.lua("local u = uiItemUnequip; uiItemUnequip = function(p) if SIM_EQ then SIM_TIROU = SIM_TIROU + 1; table.insert(SIM_BOLSA, {SIM_EQ, SIM_EQ == 2200 and 888 or 999}); SIM_EQ = nil end end")
        c.lua("SIM_NP = 10; WBOT_SetCfg('WBotEncOid', '2200'); WBOT_SetCfg('WBotEncCls', '888'); WBOT_SetCfg('WBotEqFix1Oid', '2200'); WBOT_SetCfg('WBotEqFix1Cls', '888')")
        sim.rodar(w, 60)
        ok2 = int(c.L.eval("SIM_OK"))
        r.checa(ok2 >= ok + 1 and int(c.L.eval("SIM_NIMB[2200]")) > 10, "arma trocada + energia cheia: encantou a equipada (%d -> %d)" % (ok, ok2))
        r.checa(c.mortes > m0, "continuou cacando depois (%d -> %d)" % (m0, c.mortes))
        r.checa(c.L.eval("SIM_EQ") == 2200, "arma nova no corpo no fim (%s)" % c.L.eval("SIM_EQ"))
        xml = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "src", "frm_wbot.xml"), encoding="latin-1").read()
        r.checa(all(('Name="%s"' % n) in xml for n in ("btEncFix1", "btEncFix3", "btEncSoltar", "cbEncAway", "ebEncPct", "lbEncSt", "btEnc6", "cbEncBag")), "opcoes da aba Enhance (XML, v2.200)")
        r.checa('Name="cbEncArma"' not in xml, "sem as caixas antigas 'Equipped weapon / assistants'")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r

def akg11_boss_e_follow():
    """v2.140 (log do Char25: morreu 11 vezes em 25 min sozinho no Callet Head Young Stand-in, quest 179; os 4 que o
    seguiam iam ao Fellow Liao Yi pegar a 183, que o NPC nao oferecia, enquanto ele lutava): (1) morrer 2 vezes na mesma
    quest em 10 min = quest de lado; (2) o boss e reconhecido pela ficha do Bestiary; (3) no Follow, ele entrando em
    luta = quem segue larga a ida ao NPC e vai ajudar; quest nao oferecida = 30 min sem tentar."""
    r = Relatorio("Char25: mortes no boss de quest e Follow que larga o lider")
    # (1) e (2): mortes
    w = sim.Mundo(140)
    try:
        w.add_quest_matar(30179, "Head Young Stand-in", 8869, "Callet Head Young Stand-in", 1, 60, 0, 1,
                          npc_entrega=("Villager", 1, 0, 0))
        w.add_mob(8869, "Callet Head Young Stand-in", 1, 60, 0, hp=10 ** 8, dano=900, agressivo=12)
        c = w.add_char("Lider", x=0, y=0, campos=CAMPOS, hp=3000, cfg={"WBotQRev": "1"})
        c.renasce = (-60, 0)
        c.carregar()
        c.dar_quest(30179)
        c.lua("WBOT_Q_MOB_PONTO = {}; WBOT_BEST_O = WBOT_BEST_O or {}; WBOT_BEST_N = WBOT_BEST_N or {}")
        c.lua("WBOT_QLigarDesligar(true)")
        for _ in range(48):                       # o simulador nao regenera: perto do ponto de renascer volta a vida
            sim.rodar(w, 5)
            if not c.morto and c.x < 20:
                c.hp = c.maxhp
        log = "".join(open(p2, encoding="latin-1").read() for p2 in glob.glob(w.dir + "/wbot_follow_Lider*"))
        mc = getattr(c, "mortes_char", 0)
        r.checa("set aside for 1800 s: died 2 times" in log, "2 mortes na quest = quest de lado (log)")
        r.checa(mc <= 3, "nao fica morrendo no boss (%d mortes)" % mc)
        r.checa(c.L.eval('WBOT_QEhBoss(1, {0, 0, 0, "Callet Head Young Stand-in"})') is True,
                "Callet Head Young Stand-in e boss pela ficha do Bestiary")
        checa_erros(r, [c])
    finally:
        w.fechar()
    # (3) Follow
    w = sim.Mundo(141)
    try:
        w.add_quest_matar(30961, "Follow Quest", 8961, "Grey Wolf", 1, 80, 0, 3, npc_entrega=("Elder", 1, 55, 0))
        npc = w.npcs[0]
        w.add_quest_matar(30962, "Other Quest", 8963, "Grey Wolf", 1, 80, 0, 3, npc_entrega=("Other", 1, 400, 0))
        guia = w.add_char("Guia", x=0, y=0, campos=CAMPOS, hp=10 ** 6)
        cfg = {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotFollowQuest": "1"}
        seg = w.add_char("Seguidor", x=4, y=-2, campos=CAMPOS, cfg=cfg, hp=10 ** 6, dano=200)
        w.formar_time("Guia", ["Guia", "Seguidor"])
        for c in (guia, seg):
            c.carregar()
            c.lua("WBOT_QROTA = {}; WBOT_QROTA[30961] = {5, 1, 99, 0, 900, {}, %d, %d, {1, 80, 0, 3}}; WBOT_QROTA[30962] = {5, 1, 99, 0, 900, {}, %d, %d, {1, 80, 0, 3}}" % (npc["tipo"], npc["tipo"], npc["tipo"], npc["tipo"]))
            c.lua("WBOT_QROTA_NPC = {}; WBOT_QROTA_NPC[%d] = {'Elder', 1, 55, 0}" % npc["tipo"])
        seg.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 3)
        guia.dar_quest(30961, marcar=False)
        sim.rodar(w, 2.5)
        indo = seg.L.eval("WBOT.qProx ~= nil and WBOT.qProx.follow == true")
        r.checa(indo is True, "seguidor saiu para pegar a quest no NPC")
        lobo = w.add_mob(8962, "Raider", 1, guia.x + 2, guia.y + 1, hp=4000, dano=30, agressivo=10)
        sim.rodar(w, 25)
        log = "".join(open(p2, encoding="latin-1").read() for p2 in glob.glob(w.dir + "/wbot_follow_Seguidor*"))
        r.checa("dropping the trip" in log, "lider em luta: largou a ida ao NPC (log)")
        r.checa(seg.dano_feito > 0, "foi ajudar: bateu no mob que atacou o lider (dano %d)" % seg.dano_feito)
        # quest que o NPC nao oferece (30962 nao e do Elder): 30 min sem tentar de novo
        if lobo.vivo:
            sim.rodar(w, 40)
        guia.dar_quest(30962, marcar=False)
        sim.rodar(w, 120)
        log = "".join(open(p2, encoding="latin-1").read() for p2 in glob.glob(w.dir + "/wbot_follow_Seguidor*"))
        n = log.count("has quest 30962")
        r.checa("30962 not offered by the NPC" in log and n == 1, "quest nao oferecida: tentou 1 vez so (%d)" % n)
        checa_erros(r, [seg])
    finally:
        w.fechar()
    return r

def sem_arma_na_luta():
    """v2.141 (print do usuario: Char23 lutando sem arma; "em hipotese nenhuma sem arma durante batalha"): arma fora do
    corpo = o bot equipa antes de qualquer luta (a ultima arma, ou qualquer arma da bolsa) e nao puxa mob sem ela."""
    r = Relatorio("Sem arma: equipa antes de lutar")
    w = sim.Mundo(142)
    try:
        w.add_grupo(6, 7001, "Wild Wolf", 1, 25, 0, raio=8, hp=150)
        c = w.add_char("Arma", campos=CAMPOS, hp=90000, dano=60)
        c.carregar()
        c.lua("""EV_EQUIP_PART_MAINTRUMP = 30; EV_ITEM_TYPE_MAINTRUMP = 1; SIM_EQ = 501; SIM_BOLSA = {{777, 4410}}
            uiItemGetCurEquipItemByPart = function(p) if p == 30 and SIM_EQ then return SIM_EQ, 4400 end; return 0 end
            uiItemEquipItemByPart = function(oid, p) for i, it in ipairs(SIM_BOLSA) do if it[1] == oid then
                if SIM_EQ then table.insert(SIM_BOLSA, {SIM_EQ, 4400}) end; SIM_EQ = oid; table.remove(SIM_BOLSA, i); return end end end
            uiItemGetItemBagCount = function() return 1 end
            uiItemGetItemBagInfoByIndex = function() return 4, 10 end
            uiItemGetItemInfoByCoord = function(b, l, c) if l > 0 then return nil end; local it = SIM_BOLSA[c + 1]; if it then return it[1], it[2] end; return nil end
            local ci = uiItemGetItemClassInfoByTableIndex
            uiItemGetItemClassInfoByTableIndex = function(cid) if cid == 4400 or cid == 4410 then return {Type = 1, Icon = 'x'} end; if ci then return ci(cid) end end""")
        c.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 15)
        # a arma sai do corpo (o jogador tirou / o Enhance nao devolveu): vai para a bolsa
        c.lua("table.insert(SIM_BOLSA, 1, {SIM_EQ, 4400}); SIM_EQ = nil")
        d0, sem, bateu = c.dano_feito, 0.0, 0
        for _ in range(40):
            sim.rodar(w, 0.25)
            if c.L.eval("SIM_EQ") is None:
                sem += 0.25
                bateu += c.dano_feito - d0
            d0 = c.dano_feito
        r.checa(bateu == 0, "nao bateu sem arma (dano sem arma %d)" % bateu)
        r.checa(c.L.eval("SIM_EQ") == 501, "equipou de novo a arma que estava no corpo (%s)" % c.L.eval("SIM_EQ"))
        r.checa(sem <= 3, "ficou sem arma so %.1f s" % sem)
        # a arma de antes sumiu (vendida): equipa qualquer arma da bolsa
        c.lua("SIM_EQ = nil; for i, it in ipairs(SIM_BOLSA) do if it[1] == 501 then table.remove(SIM_BOLSA, i) end end")
        sim.rodar(w, 4)
        r.checa(c.L.eval("SIM_EQ") == 777, "sem a arma de antes: equipou outra arma da bolsa (%s)" % c.L.eval("SIM_EQ"))
        m0 = c.mortes
        sim.rodar(w, 30)
        r.checa(c.mortes > m0, "com arma voltou a cacar (%d -> %d)" % (m0, c.mortes))
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r

def pocoes_compra_e_atalho():
    """v2.142 (pedido do usuario, print da barra com a pocao em 0): pocao dos atalhos acabou = depois de recuperar a vida
    e sem batalha, vai a loja que vende a melhor pocao para o nivel (a mais perto entre elas), compra a quantidade (de 5
    em 5) e troca o atalho pela pocao nova; racao do pet com a felicidade abaixo da %."""
    r = Relatorio("Pocoes: compra quando acaba, troca o atalho e alimenta o pet")
    w = sim.Mundo(242)
    try:
        w.add_item(357, "Healing Potion (lvl 2)", 20, contavel=True, mx=99, init=5)
        w.add_item(363, "Healing Potion (lvl 5)", 20, contavel=True, mx=99, init=5)
        w.add_item(365, "Healing Potion (lvl 6)", 20, contavel=True, mx=99, init=5)
        w.add_item(1080, "Pet Food of Tamer", 70, contavel=True, mx=99, init=5)
        perto = w.add_npc(9600, "Apothecary", 1, 60, 0)
        perto["func"], perto["loja"] = ["shop"], [(357, 10), (363, 20)]
        longe = w.add_npc(9601, "Apothecary", 1, -120, 0)
        longe["func"], longe["loja"] = ["shop"], [(363, 20), (365, 25)]
        w.carrinho_max = 3
        c = w.add_char("Pocao", campos=dict(CAMPOS, ebPotQtd="20", ebPetPct="95"), cfg={"WBotPot": "1", "WBotPotQtd": "20", "WBotPet": "1", "WBotPetPct": "95"})
        c.nivel = 25
        c.carregar()
        c.lua(w.lua_bolsa_dados())
        c.lua("SIM_LIGAR_USO(); WBOT_POT_ITEM_O = {[357]={'Healing Potion',5,1},[363]={'Healing Potion',20,1},"
              "[365]={'Healing Potion',25,1}}; WBOT_POT_LOJA_O = {{9600,'Apothecary',1,60,0,{357,363}},"
              "{9601,'Apothecary',1,-120,0,{363,365}}}; WBOT_POT_ITEM_N, WBOT_POT_LOJA_N = WBOT_POT_ITEM_O, WBOT_POT_LOJA_O")
        # atalho 5 = Healing Potion lvl 2, que ja acabou (objeto que nao existe mais)
        c.lua("local b = SIM_WIDGET('btShortcut5'); b._dados = {EV_UI_SHORTCUT_TYPE_KEY = 'EV_SHORTCUT_OBJECT_ITEM', "
              "EV_UI_SHORTCUT_CLASSID_KEY = 357, EV_UI_SHORTCUT_OBJECTID_KEY = 999}")
        c.pet = {"id": 777, "alegria": 82}
        c.dar_item(1080, n=10)
        c.hp = c.maxhp // 2
        c.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 6)
        r.checa(c.L.eval("WBOT.bolsa == nil") and not c.comprados, "com a vida abaixo de Back to fight nao saiu para comprar")
        c.hp = c.maxhp
        sim.rodar(w, 120)
        tipos = sorted(set(cid for _t, cid, _n in c.comprados))
        total = sum(n for _t, cid, n in c.comprados)
        r.checa(tipos == [365] and total == 20, "comprou 20 da melhor pocao para o nivel (lvl 6) (%s, %d)" % (tipos, total))
        cls = c.L.eval("SIM_WIDGET('btShortcut5')._dados.EV_UI_SHORTCUT_CLASSID_KEY")
        oid = c.L.eval("SIM_WIDGET('btShortcut5')._dados.EV_UI_SHORTCUT_OBJECTID_KEY")
        pilha = [v for v in c.bolsa.values() if v["cid"] == 365]
        r.checa(cls == 365 and pilha and oid == pilha[0]["oid"], "atalho trocado para a pocao nova (classe %s objeto %s)" % (cls, oid))
        r.checa(c.L.eval("WBOT.bolsa == nil"), "terminou a ida")
        d = math.hypot(c.x, c.y)
        r.checa(d <= 15, "voltou ao ponto de caca (%.0f)" % d)
        r.checa(c.pet["alegria"] >= 95 and c.pet_comeu == 3, "racao: pet de 82 para %d (%d racoes)" % (c.pet["alegria"], c.pet_comeu))
        # botao "Go buy now": completa ate a quantidade (20 -> 20 nao vai; 10 -> compra 10)
        pilha[0]["n"] = 10
        c.lua("WBOT_PotIrClique()")
        sim.rodar(w, 80)
        total2 = sum(n for _t, cid, n in c.comprados) - total
        r.checa(total2 == 10, "Go buy now completou ate 20 (comprou %d)" % total2)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def follow_defende_time():
    """v2.142 (usuario: "qualquer membro do time tem que defender quem esta sendo atacado proximo, no campo de visao"):
    o seguido nao esta lutando; outro colega e atacado perto: quem segue vai defender (antes ficava parado ao lado do
    seguido, pela regra da v2.129 de so atacar o alvo do seguido)."""
    r = Relatorio("Follow: defende o colega atacado perto")
    w = sim.Mundo(243)
    try:
        guia = w.add_char("Guia", x=0, y=0, campos=CAMPOS)
        seg = w.add_char("Seguidor", x=3, y=0, campos=CAMPOS,
                         cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"})
        ter = w.add_char("Terceiro", x=12, y=6, campos=CAMPOS, hp=90000)
        w.formar_time("Guia", ["Guia", "Seguidor", "Terceiro"])
        for c in (guia, seg, ter):
            c.carregar()
        seg.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 3)
        m = w.add_mob(8991, "Grey Wolf", 1, 14, 8, hp=600, dano=15)
        m.aggro = "Terceiro"
        sim.rodar(w, 30)
        r.checa(m.dano_de.get("Seguidor", 0) > 0, "quem segue defendeu o colega atacado (dano %s)" % m.dano_de)
        r.checa(not m.vivo, "o mob que atacava o colega morreu")
        # colega atacado longe (fora do campo de visao): continua com o seguido
        ter.x, ter.y = 90, 0
        m2 = w.add_mob(8991, "Grey Wolf", 1, 92, 0, hp=600, dano=15)
        m2.aggro = "Terceiro"
        sim.rodar(w, 15)
        r.checa(m2.dano_de.get("Seguidor", 0) == 0 and math.hypot(seg.x, seg.y) < 15,
                "colega longe (90): ficou com o seguido (dano %s, dist %.0f)" % (m2.dano_de, math.hypot(seg.x, seg.y)))
        checa_erros(r, [seg])
    finally:
        w.fechar()
    return r

def _quest_guilda(qual):
    """v2.218 (pedido do usuario): Snake Cave pela lista da quest de guilda 476: mata exatamente os mobs da lista, com
    o time todo (2 seguindo), pula o que todos completaram e so sai quando todos terminam."""
    import re as _re
    r = Relatorio("Cave run: Snake Cave pela lista da quest de guilda (%d)" % (qual + 1))
    PEDE = {146: 6, 147: 6, 148: 6, 149: 6, 154: 6, 155: 6, 156: 1, 158: 1}
    NOME = {144: "Elite Jungle Boa", 146: "Elite Jungle King Boa ", 147: "Elite Servant of Snake Head", 148: "Elite Snake Captor",
            149: "Elite Snake Head", 154: "Elite Golden Horn Boa", 155: "Elite Captain of Snake Head", 156: "Dicephalous Snake",
            158: "Avatar of Snake Demon ", 157: "Ghost Wind Tao", 159: "Soul of Snake Demon"}
    SPAWN = {144: [(379, -87), (361, -97), (329, -66), (317, -107), (325, -130), (150, -218), (51, -204), (165, -93), (82, -187), (103, -121)],
             146: [(370, -123), (416, -72), (421, -76), (314, -62), (318, -47), (300, -43), (319, -104), (324, -74), (329, -148), (319, -184), (380, -207)],
             147: [(236, -141), (236, -145), (199, -172), (200, -176), (196, -168), (58, -208), (49, -166), (44, -172), (43, -102), (167, -183), (199, -77), (201, -79)],
             148: [(239, -143), (44, -163), (172, -97), (158, -160), (98, -122), (142, -148), (201, -44), (208, -45)],
             149: [(171, -173), (82, -183), (79, -109), (155, -160), (98, -170), (95, -123), (140, -148), (107, -142), (126, -141), (118, -132)],
             154: [(73, 184), (75, 180), (20, 183), (15, 200), (17, 205), (31, 222), (37, 222), (66, 222), (96, 222), (101, 221)],
             155: [(110, 189), (110, 213), (114, 189), (114, 213), (25, 186), (74, 221)],
             156: [(457, -54)], 158: [(118, -139)], 157: [(60, 117)], 159: [(113, 199)]}
    # (nome, contadores iniciais de cada um, sem a quest)
    casos = [("os 3 do zero", [{}, {}, {}], None),
             ("um ja com metade, outro sem a quest", [{146: 6, 147: 6, 148: 6, 149: 6}, {146: 6, 147: 4, 148: 6, 149: 6, 156: 1}, {}], 2)]
    for titulo, ini, sem in casos[qual:qual + 1]:
        w = sim.Mundo(219)
        try:
            w.renascer, w.escala_mob = 9999, 22
            mobs, chefe = [], {}
            for t, pts in SPAWN.items():
                for x, y in pts:
                    m = w.add_mob(t, NOME[t], 2, x, y, hp=300, dano=2, agressivo=0)
                    mobs.append(m)
                    chefe[t] = m
            w.portas = [(chefe[158], ((185, -11), (205, -11))), (chefe[157], ((50, 164), (68, 164)))]
            w.add_estacao(3, 180, "Snake Head Witch", 2, 118, -149)
            w.add_estacao(4, 9999, "Chegada", 2, 207, -148)
            w.add_linha(3, 4)
            for tp, x, y in ((184, 472, -210), (178, 118, 201)):
                n = w.add_npc(tp, "Elite Ghost Captain" if tp == 184 else "Soul in Durance", 2, x, y)
                n["saida"] = (1, -172, -208)
            nomes = ["Guia", "SegA", "SegB"]
            cs = []
            for k, n in enumerate(nomes):
                cfg = {"WBotCaveRun": "2G"} if k == 0 else {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}
                c = w.add_char(n, x=472 - k, y=-208 + k, campos=CAMPOS, cfg=cfg)
                c.cena, c.vel = 2, 12
                cs.append(c)
            w.formar_time("Guia", nomes)
            cont = {}
            for k, c in enumerate(cs):
                c.carregar()
                cont[c.nome] = dict.fromkeys(PEDE, 0)
                cont[c.nome].update(ini[k])
                c.lua("""KC = {}; KTEM = %s
                    WBOT_QLista = function() if KTEM then return {{476, "Snake"}} end return {} end
                    uiTaskGetTaskInfo = function(q) local t = {}
                        for id, v in pairs(KC) do table.insert(t, '<Line><Item text="Kill ' .. v[1] .. ' " /><Item text="' .. v[2] .. '/' .. v[3] .. '" /></Line>') end
                        return {Detail = {target = table.concat(t, ""), request = ""}} end
                    uiTaskCanFinishTask = function(q) for _, v in pairs(KC) do if v[2] < v[3] then return false end end return true end
                """ % ("false" if k == sem else "true"))
            def manda(c):
                c.lua("KC = {%s}" % ",".join('[%d]={"%s",%d,%d}' % (t, NOME[t].strip(), cont[c.nome][t], PEDE[t]) for t in PEDE))
            for c in cs:
                manda(c)
            w.grade = grade_da_cave(cs[0].L, 2)
            for c in cs:
                c.lua("for _, ac in ipairs(WBOT_CAVE_ACAO[2]) do if ac.tipo == 'falar' then ac.tipo, ac.nome, ac.chefe_nome, ac.chefe = "
                      "'boss', ac.chefe_nome or ac.nome, ac.chefe_nome or ac.nome, ac.npc end end")
                c.lua("WBOT_LigarDesligar()")
            t0, contados, saiu, fim, ordem, n_ult = w.t, set(), None, None, [], (0, w.t)
            while w.t - t0 < 1500 and saiu is None:
                w.passo(0.2)
                for m in mobs:
                    if not m.vivo and m.id not in contados:
                        contados.add(m.id)
                        ordem.append(m.tipo)
                        for k, c in enumerate(cs):
                            if m.tipo in PEDE and k != sem and math.hypot(c.x - m.x, c.y - m.y) <= 30 and cont[c.nome][m.tipo] < PEDE[m.tipo]:
                                cont[c.nome][m.tipo] += 1
                                manda(c)
                if fim is None and all(cont[c.nome] == PEDE for k, c in enumerate(cs) if k != sem):
                    fim = w.t - t0
                if cs[0].cena != 2:
                    saiu = w.t - t0
                n_ult = (len(contados), w.t) if len(contados) != n_ult[0] else n_ult
                if w.t - n_ult[1] > 200:          # preso: nao gasta o resto do tempo
                    break
            falta = {c.nome: {NOME[t].strip(): "%d/%d" % (v, PEDE[t]) for t, v in cont[c.nome].items() if v < PEDE[t]} for k, c in enumerate(cs) if k != sem}
            onde = ["%s %d %.0f,%.0f %s" % (c.nome, c.cena, c.x, c.y, c.L.eval("SIM_WIDGET('lbEstado')._texto")) for c in cs]
            r.checa(fim is not None, "%s: todos completaram em %s s (falta %s) %s" % (titulo, "%.0f" % fim if fim else "-", falta if not fim else "nada", "" if fim else onde))
            r.checa(saiu is not None, "%s: saiu da cave em %s s" % (titulo, "%.0f" % saiu if saiu else "-"))
            fora = [t for t in ordem if t not in PEDE and t not in (157, 159)]
            r.checa(not fora, "%s: so matou os da lista (+ Ghost Wind Tao e Soul, passagem): %s" % (titulo, {NOME[t].strip(): ordem.count(t) for t in sorted(set(ordem))}))
            r.checa(w.batidas <= 400, "%s: %d batidas na parede" % (titulo, w.batidas))
            checa_erros(r, cs)
        finally:
            w.fechar()
    return r


def caverun_espiral_sem_parede():
    """v2.222 (print do Char30 na espiral da Snake Cave): cobras do outro lado da parede nao seguram o bot (antes 8 s parado em
    cada uma). Pontos 157,-160 e 96,-172 com o bloqueio real; mobs da lista nos spawns reais + um colado atras da parede."""
    r = Relatorio("Cave run: espiral da Snake Cave sem mirar pela parede")
    w = sim.Mundo(222)
    try:
        w.renascer, w.escala_mob = 9999, 22
        certos = [w.add_mob(148, "Elite Snake Captor", 2, 158, -160, hp=300, dano=2, agressivo=0),
                  w.add_mob(149, "Elite Snake Head", 2, 155, -160, hp=300, dano=2, agressivo=0),
                  w.add_mob(149, "Elite Snake Head", 2, 98, -170, hp=300, dano=2, agressivo=0)]
        parede = [w.add_mob(148, "Elite Snake Captor", 2, 142, -148, hp=300, dano=2, agressivo=0),
                  w.add_mob(149, "Elite Snake Head", 2, 171, -173, hp=300, dano=2, agressivo=0),
                  w.add_mob(149, "Elite Snake Head", 2, 160, -169, hp=300, dano=2, agressivo=0)]
        c = w.add_char("Char30", x=157, y=-159, campos=CAMPOS, cfg={"WBotCaveRun": "2G", "WBotMontar": "0"})
        c.cena, c.vel = 2, 12
        c.carregar()
        c.lua("""WBOT_QLista = function() return {{476, "Snake"}} end
            uiTaskCanFinishTask = function() return false end
            uiTaskGetTaskInfo = function(q) return {Detail = {target = '<Line><Item text="Kill Elite Snake Captor " /><Item text="0/6" /></Line><Line><Item text="Kill Elite Snake Head " /><Item text="0/6" /></Line>', request = ""}} end
            WBOT_KILL["2G"].pontos = {{157, -160, m = {148, 149}}, {96, -172, m = {149}}}""")
        w.grade = grade_da_cave(c.L, 2)
        c.lua("WBOT_LigarDesligar()")
        t0, preso, pronto = w.t, 0, None
        ids = {m.id for m in parede}
        while w.t - t0 < 90 and pronto is None:
            w.passo(0.2)
            if c.alvo in ids:
                preso += 0.2
            if not any(m.vivo for m in certos):
                pronto = w.t - t0
        r.checa(pronto is not None and pronto < 45, "matou os 3 dos dois pontos em %s s" % ("%.0f" % pronto if pronto else "-"))
        r.checa(preso <= 5, "%.1f s mirando mob atras da parede" % preso)
        r.checa(all(m.hp == 300 for m in parede), "nao foi atras deles")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def caverun_quest_guilda_zero():
    return _quest_guilda(0)


def caverun_quest_guilda_meio():
    return _quest_guilda(1)


def _estacoes_reais(w):
    """Transport Fay de Stone City e vizinhas, posicoes e linhas do client oficial (tipos distintos no simulador)."""
    for k, tipo, nome, x, y in ((32, 2062, "Transport Fay", 178, -518), (13, 2053, "Sky Fay", 163, 518),
                                (55, 2069, "Camp Fay", 274, -116), (75, 5319, "West Fay", -256, -485)):
        w.add_estacao(k, tipo, nome, 1, x, y)
    for a, b in ((32, 13), (32, 75), (13, 55)):
        w.add_linha(a, b)
        w.add_linha(b, a)


def caverun_ida_transport_fay():
    """v2.219 (usuario: "ao clicar pra ir na cave, o player esta indo a pe, sem utilizar transport fay") e v2.226 ("mandou
    pra area de HH, pra ir na cave de SC andando"): a West Suburb (75) e a mais perto da Snake Cave em linha reta, mas ha
    uma montanha no meio (1420 andando); a certa e a The Wounded Camp (55), por Sky Village (13). A 75 e a da HH."""
    r = Relatorio("Cave run: ida a cave pela Transport Fay")
    for cave, ent, espera in (("2G", (-172, -208), [(32, 13), (13, 55)]), ("3G", (-343, -287), [(32, 75)])):
        w = sim.Mundo(219)
        try:
            _estacoes_reais(w)
            c = w.add_char("Char30", x=232, y=-501, campos=CAMPOS, cfg={"WBotCaveRun": cave, "WBotMontar": "0"})
            c.carregar()
            c.lua("WBOT_MeuNivel = function() return 40 end")
            # v2.227: cada pedido de caminho, com quantos teleportes ja tinham sido feitos
            pedidos = []
            c.L.globals()["SIM_PEDIU"] = lambda x, y: pedidos.append((len(w.teleportes), int(x), int(y)))
            c.lua("local o = WBOT_Andar; WBOT_Andar = function(f, ce, x, y, h) SIM_PEDIU(x, y); return o(f, ce, x, y, h) end")
            c.lua("WBOT_LigarDesligar()")
            sim.rodar(w, 130)
            cedo = [q for q in pedidos if q[0] < len(espera) and q[1:] == ent]
            r.checa(not cedo, "%s: nao sai andando para a cave antes da ultima estacao (%s)" % (cave, cedo))
            if len(w.teleportes) == 2:
                dt = w.teleportes[1][0] - w.teleportes[0][0]
                r.checa(dt <= 3, "%s: segunda estacao logo na chegada (%.1f s)" % (cave, dt))
            r.checa([(d, p) for _, _, d, p in w.teleportes] == espera, "%s: estacoes certas (%s)" % (cave, w.teleportes))
            # o Follow nao mudou: continua em linha reta (75 para as duas entradas)
            p = c.L.eval("WBOT_FollowPlano(1, 178, -510, 1, %d, %d, 40, {}, 0, 30)" % ent)
            r.checa(p is not None and p["para"] == 75, "%s: Follow escolhe como antes" % cave)
            r.checa(math.hypot(c.x - ent[0], c.y - ent[1]) < 8, "%s: chegou na entrada (%d,%d)" % (cave, c.x, c.y))
            if cave == "2G":
                # Stop com um teleporte planejado em Stone City, Start na The Wounded Camp: vai andando dali
                c.x, c.y = 232, -501
                sim.rodar(w, 2)
                r.checa(bool(c.L.eval("WBOT.follow.tele ~= nil")), "em Stone City planeja o teleporte")
                c.lua("WBOT_LigarDesligar()")
                c.x, c.y = 274, -112
                n = len(w.teleportes)
                c.lua("WBOT_LigarDesligar()")
                sim.rodar(w, 120)
                r.checa(len(w.teleportes) == n, "da The Wounded Camp vai andando (%s)" % w.teleportes[n:])
                r.checa(math.hypot(c.x - ent[0], c.y - ent[1]) < 8, "chegou de novo (%d,%d)" % (c.x, c.y))
            checa_erros(r, [c])
        finally:
            w.fechar()
    return r


def caverun_modo_economico():
    """v2.220 (pedido do usuario: "Modo economico, faz com que o player ande, ao inves de usar teleport")."""
    r = Relatorio("Modo economico: anda em vez de teleportar")
    for preso in (False, True):
        w = sim.Mundo(220)
        try:
            if preso:
                w.add_estacao(32, 2062, "Transport Fay", 1, 178, -518)
                w.add_estacao(75, 5319, "West Fay", 1, -256, -485)
                w.add_linha(32, 75)
                w.paredes = [((100, -700), (100, 100))]
            else:
                _estacoes_reais(w)
            c = w.add_char("Char30", x=232, y=-501, campos=CAMPOS,
                           cfg={"WBotCaveRun": "3G" if preso else "2G", "WBotMontar": "0", "WBotEco": "1"})
            c.carregar()
            c.lua("WBOT_MeuNivel = function() return 40 end")
            c.lua("WBOT_LootCarregar(); WBOT_LigarDesligar()")
            r.checa(bool(c.L.eval("SIM_WIDGET('cbEco'):getChecked()")), "caixa marcada pela configuracao")
            sim.rodar(w, 230 if preso else 120)
            if preso:
                r.checa([p for _, _, _, p in w.teleportes] == [75], "andando nao chega: libera o teleporte (%s)" % w.teleportes)
            else:
                r.checa(w.teleportes == [], "nao teleportou (%s)" % w.teleportes)
            ent = (-343, -287) if preso else (-172, -208)   # a 75 e a estacao da HH
            r.checa(math.hypot(c.x - ent[0], c.y - ent[1]) < 8, "chegou na entrada (%d,%d)" % (c.x, c.y))
            if not preso:   # desmarcou: volta a usar
                c.x, c.y = 232, -501
                c.lua("local b = SIM_WIDGET('cbEco'); b:SetChecked(false); WBOT_EcoClique(b)")
                sim.rodar(w, 130)
                r.checa(len(w.teleportes) == 2, "desmarcada: usa a Transport Fay (%s)" % w.teleportes)
            checa_erros(r, [c])
        finally:
            w.fechar()
    return r


def _guilda_mundo(seed, dia=3):
    w = sim.Mundo(seed)
    w.renascer, w.escala_mob = 9999, 22
    w.add_quest_matar(476, "Battle in Snake Cave", 146, "Elite Jungle King Boa", 2, 462, -207, 2, ("Stone of Sword", 9, 384, 77))
    w.npcs[-1]["tipo"] = 4561
    w.quests[476].update(repete=True, dia=dia)
    w.add_npc(4566, "Janitor of Guild Demesne", 1, 244, -477)["guilda"] = ("guildterrenter", (9, 340.0, 101.0))
    w.add_npc(4567, "Janitor of Guild Demesne", 9, 336, 101)["guilda"] = ("guildterrleave", (1, 243.0, -480.0))
    w.add_npc(165, "Elite Ghost Captain", 1, -172, -208)["entrada"] = (2, 472.0, -208.0)
    w.add_npc(184, "Elite Ghost Captain", 2, 472, -210)["saida"] = (1, -170.0, -207.0)
    w.add_item(4034, "Guild Token", 60)
    w.itens[4034]["teleporta"] = True
    w.boas = []
    return w


def _guilda_boas(w):
    for m in w.boas:
        w.mobs.pop(m.id, None)
    w.boas = [w.add_mob(146, "Elite Jungle King Boa", 2, 462 + k, -207, hp=200, dano=2, agressivo=0) for k in range(2)]


def _guilda_char(w, nome, cfg, token=True, **kw):
    c = w.add_char(nome, campos=CAMPOS, cfg=dict({"WBotMontar": "0"}, **cfg), **kw)
    c.vel = 14
    c.carregar()
    c.lua("SIM_LIGAR_BOLSA(); SIM_LIGAR_USO()")
    if token:
        c.dar_item(4034)
    c.lua("""WBOT_KILL["2G"].pontos = {{462, -207, m = {146}}}; WBOT_KILL["2G"].alvos = {{146, "Elite Jungle King Boa", 2}}
             WBOT_CAVES_SAIDA[2] = {{184, "Elite Ghost Captain", 472, -210}}
             WBOT_CfgCarregar(); WBOT_FollowCarregar()""")
    return c


def guilda_ciclo_time():
    """v2.223 (pedido do usuario): pega a quest de guilda no Stone of Sword com quem segue, espera todos, faz a cave, volta
    com o Guild Token, entrega, repete (com o reset da cave) e para quando o NPC nao oferece mais."""
    r = Relatorio("Quest de guilda: ciclo do time ate o limite do dia")
    w = _guilda_mundo(223, dia=2)
    try:
        g = _guilda_char(w, "Guia", {"WBotCaveRun": "2G", "WBotGqPega": "1", "WBotGqRep": "1"}, x=220.0, y=-480.0)
        fol = {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}
        a = _guilda_char(w, "SegA", fol, x=215.0, y=-480.0)
        b = _guilda_char(w, "SegB", fol, token=False, x=60.0, y=-470.0)   # sem token e longe: chega depois
        w.formar_time("Guia", ["Guia", "SegA", "SegB"])
        _guilda_boas(w)
        cs = (g, a, b)
        for c in cs:
            c.lua("WBOT_LigarDesligar()")
        saiu9, dentro, entradas, sem_quest = [], False, 0, False
        ant = 1
        while w.t < 1100 and g.L.eval("WBOT.ligado"):
            w.passo(0.2)
            if ant == 9 and g.cena != 9 and len(g.entregues) < 2:
                saiu9.append((round(w.t), [476 in c.quests for c in cs]))
            if g.cena == 2 and ant != 2:
                entradas += 1
                _guilda_boas(w)
            ant = g.cena
        r.checa(saiu9 and all(all(q) for _, q in saiu9), "o seguido so saiu da Demesne com todos com a quest (%s)" % saiu9)
        for c in cs:
            r.checa(len(c.entregues) == 2, "%s entregou 2 vezes (%s)" % (c.nome, c.entregues))
        r.checa(entradas == 2, "2 voltas na cave (%d)" % entradas)
        r.checa([u for u in g.usos if u[1] == 4034] and [u for u in a.usos if u[1] == 4034], "Guild Token usado (%s | %s)" % (g.usos, a.usos))
        r.checa(len({n for _, n, _ in w.saidas_time}) >= 2, "cave resetada entre as voltas (%s)" % w.saidas_time[:3])
        r.checa(g.time == ["Guia", "SegA", "SegB"], "time refeito (%s)" % g.time)
        st = str(g.L.eval("SIM_WIDGET('lbEstado')._texto"))
        r.checa(not g.L.eval("WBOT.ligado") and "delivered 2" in st, "parou no limite do dia em %d s: %s" % (w.t, st))
        checa_erros(r, cs)
    finally:
        w.fechar()
    return r


def guilda_seguidor_versao_antiga():
    """v2.224 (log do Char30 22/12): seguidor com o WBOT antigo (nao grava o wbot_gq_): o lider espera ele pegar, avisa e, se
    ele nunca pega, segue depois de um tempo. Quem tem a versao nova e nao segue ninguem nao segura o lider."""
    r = Relatorio("Quest de guilda: espera quem tem versao antiga do WBOT")
    for caso in ("pega", "nunca", "nova parado"):
        w = _guilda_mundo(230)
        try:
            g = _guilda_char(w, "Guia", {"WBotCaveRun": "2G", "WBotGqPega": "1"}, x=220.0, y=-480.0)
            g.lua("SIM_MSGS = {}; uiClientMsg = function(t) table.insert(SIM_MSGS, t) end")
            fol = {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}
            if caso == "pega":
                fol["WBotFollowQuest"] = "1"
            a = _guilda_char(w, "SegA", {} if caso == "nova parado" else fol, x=215.0, y=-480.0)
            if caso != "nova parado":
                a.lua("WBOT_GqGravar = function() end; WBOT_GqSeguidor = function() return false end")
            w.formar_time("Guia", ["Guia", "SegA"])
            _guilda_boas(w)
            g.lua("WBOT_LigarDesligar()")
            if caso != "nova parado":
                a.lua("WBOT_LigarDesligar()")
            pegou = saiu = None
            com = False
            while w.t < 200 and saiu is None:
                w.passo(0.2)
                if pegou is None and 476 in g.quests:
                    pegou = w.t
                if pegou and g.cena != 9:
                    saiu, com = w.t, 476 in a.quests
            t = (saiu or 999) - (pegou or 0)
            if caso == "pega":
                r.checa(com, "so saiu da Demesne com o seguidor com a quest (%.0f s depois de pegar; %s)" % (t, a.aceitas))
            elif caso == "nunca":
                r.checa(55 <= t <= 100, "nunca pega: esperou e seguiu (%.0f s)" % t)
            else:
                r.checa(t < 30, "versao nova sem seguir: nao espera (%.0f s)" % t)
            aviso = "older WBOT" in g.L.eval("table.concat(SIM_MSGS, ' | ')")
            r.checa(aviso == (caso != "nova parado"), "%s: aviso de versao antiga = %s" % (caso, aviso))
            checa_erros(r, (g, a))
        finally:
            w.fechar()
    return r


def guilda_sozinho_e_sem_repetir():
    """v2.223: sem repetir: pega, faz, entrega e para; dentro da Demesne contorna a parede (bloqueio real); limite ja usado
    = avisa e nao vai para a cave; caixa desligada = como antes (direto para a cave)."""
    r = Relatorio("Quest de guilda: sozinho, sem repetir, limite e caixa desligada")
    for caso in ("normal", "limite", "desligada", "parede"):
        w = _guilda_mundo(224, dia=0 if caso == "limite" else 3)
        try:
            cfg = {"WBotCaveRun": "2G", "WBotGqPega": "0" if caso == "desligada" else "1", "WBotEco": "1"}
            c = _guilda_char(w, "Char30", cfg, x=220.0, y=-480.0)
            _guilda_boas(w)
            if caso == "parede":
                c.cena, c.x, c.y = 9, 340.0, 101.0
                w.grade = grade_da_cave(c.L, 9)
            c.lua("WBOT_LigarDesligar()")
            t0 = w.t
            visto2 = None
            while w.t - t0 < (60 if caso in ("parede", "desligada") else 400) and c.L.eval("WBOT.ligado"):
                w.passo(0.2)
                if c.cena == 2 and visto2 is None:
                    visto2 = 476 in c.quests
                if caso == "parede" and c.aceitas:
                    break
            st = str(c.L.eval("SIM_WIDGET('lbEstado')._texto"))
            if caso == "normal":
                r.checa(visto2 is True and len(c.entregues) == 1, "pegou, fez e entregou 1 vez (%s, %s)" % (c.aceitas, c.entregues))
                r.checa(not c.L.eval("WBOT.ligado") and "delivered 1" in st, "parou: " + st)
                r.checa(len([u for u in c.usos if u[1] == 4034]) == 1, "Guild Token na volta, mesmo no modo economico (%s)" % c.usos)
            elif caso == "limite":
                r.checa(visto2 is None and "daily limit" in st, "limite: nao foi para a cave: " + st)
            elif caso == "desligada":
                r.checa(not c.aceitas and c.cena != 9 and (c.cena == 2 or c.x < 100), "desligada: vai direto para a cave (%d %.0f,%.0f)" % (c.cena, c.x, c.y))
            else:
                r.checa(c.aceitas and c.aceitas[0][0] - t0 < 40, "Demesne: contornou a parede e pegou (%s, %.0f,%.0f) %s" % (c.aceitas, c.x, c.y, st))
            checa_erros(r, [c])
        finally:
            w.fechar()
    return r


HH_NOME = {267: "Elite Bandit", 268: "Elite Mace Fatso", 269: "Elite Blackshirt Bandit", 270: "Elite Play Boy", 271: "Elite Lecher",
        276: "Elite Monk Ranger", 277: "Elite Axe Monk Soldier ", 260: "Monk Mao Tai", 263: "Fa-Yuan", 266: "Zaton",
        262: "Green Robe Master", 264: "Buddhist Monk Purple Moon", 272: "Elite Callet ", 273: "Elite Black Leopard", 280: "Callet Head Young"}
HH_SPAWN = {267: [(101, 49), (104, 43), (131, 46), (134, 42), (149, 81), (154, 79), (144, 99), (149, 101), (113, 110), (113, 104), (133, 73), (138, 72), (175, 85), (176, 78)],
         268: [(191, 153), (191, 148), (208, 154), (209, 146), (215, 193), (216, 186), (182, 190), (188, 189), (184, 116), (190, 115)],
         269: [(319, 161), (327, 161), (316, 142), (316, 136), (285, 144), (285, 133), (296, 144), (296, 133), (339, 151), (339, 144), (366, 137), (366, 133)],
         270: [(272, 196), (272, 190), (287, 178), (287, 172), (299, 200), (304, 199), (325, 190), (317, 180), (337, 183), (337, 176)],
         271: [(368, 154), (369, 159), (368, 193), (369, 186), (388, 183), (398, 183), (380, 172), (402, 173), (412, 163), (381, 160)],
         272: [(401, 168), (381, 168), (383, 154), (413, 157)], 273: [(452, 225), (457, 215)],
         276: [(455, 151), (453, 146), (459, 167), (459, 173), (447, 130), (452, 130), (452, 102), (459, 102), (460, 123), (463, 117)],
         277: [(516, 129), (516, 94), (503, 128), (500, 92), (498, 128), (496, 92), (476, 112), (476, 106)],
         260: [(212, 150)], 263: [(275, 139)], 266: [(393, 149)], 262: [(550, 193)], 264: [(528, 109)], 280: [(397, 149)]}


def _hh_guilda(caso):
    """v2.224 (pedido do usuario: "Fazer a HH"): Happiness Hall com o bloqueio e os spawns reais: 477 e 478 juntas, 3
    personagens; caso 1: um so tem a 477, outro so a 478 e o guia nenhuma."""
    r = Relatorio("Happiness Hall: quests de guilda 477 + 478 (%d)" % (caso + 1))
    Q = {477: {267: 8, 268: 8, 269: 8, 270: 8, 260: 1, 263: 1}, 478: {271: 6, 276: 6, 277: 6, 262: 1, 264: 1, 266: 1}}
    NOME, SPAWN = HH_NOME, HH_SPAWN
    quem = [[477, 478]] * 3 if caso == 0 else [[], [477], [478]]
    w = sim.Mundo(227 + caso)
    try:
        w.renascer, w.escala_mob = 9999, 22
        mobs = [w.add_mob(t, NOME[t], 3, x, y, hp=300, dano=2, agressivo=0) for t, ps in SPAWN.items() for x, y in ps]
        w.add_npc(417, "Servant Child", 3, 530, 121)["saida"] = (1, -343, -287)
        w.add_npc(279, "Elite Axe Monk Soldier ", 3, 55, 30)["saida"] = (1, -343, -287)
        cs = []
        for k, n in enumerate(["Guia", "SegA", "SegB"]):
            cfg = {"WBotCaveRun": "3G"} if k == 0 else {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}
            c = w.add_char(n, x=55 + k, y=34 + k, campos=CAMPOS, cfg=cfg)
            c.cena, c.vel = 3, 14
            cs.append(c)
        w.formar_time("Guia", ["Guia", "SegA", "SegB"])
        cont = {}
        for k, c in enumerate(cs):
            c.carregar()
            cont[c.nome] = {q: dict.fromkeys(Q[q], 0) for q in quem[k]}
            c.lua("""KC = {}
                WBOT_QLista = function() local t = {} for q in pairs(KC) do table.insert(t, {q, "HH"}) end return t end
                uiTaskGetTaskInfo = function(q) local t = {}
                    for _, v in pairs(KC[q] or {}) do table.insert(t, '<Line><Item text="Kill ' .. v[1] .. ' " /><Item text="' .. v[2] .. '/' .. v[3] .. '" /></Line>') end
                    return {Detail = {target = table.concat(t, ""), request = ""}} end
                uiTaskCanFinishTask = function(q) if KC[q] == nil then return false end
                    for _, v in pairs(KC[q]) do if v[2] < v[3] then return false end end return true end""")

        def manda(c):
            c.lua("KC = {%s}" % ",".join("[%d]={%s}" % (q, ",".join('{"%s",%d,%d}' % (NOME[t].strip(), n, Q[q][t]) for t, n in v.items()))
                                          for q, v in cont[c.nome].items()))
        for c in cs:
            manda(c)
        w.grade = grade_da_cave(cs[0].L, 3)
        for c in cs:
            c.lua("WBOT_LigarDesligar()")
        t0, contados, fim, ordem, ult = w.t, set(), None, [], w.t
        while w.t - t0 < 1200 and cs[0].cena == 3 and w.t - ult < 150:
            w.passo(0.2)
            for m in mobs:
                if not m.vivo and m.id not in contados:
                    contados.add(m.id)
                    ordem.append(m.tipo)
                    ult = w.t
                    for c in cs:
                        for q, v in cont[c.nome].items():
                            if m.tipo in v and math.hypot(c.x - m.x, c.y - m.y) <= 30 and v[m.tipo] < Q[q][m.tipo]:
                                v[m.tipo] += 1
                        manda(c)
            if fim is None and all(v == Q[q] for c in cs for q, v in cont[c.nome].items()):
                fim = w.t - t0
        falta = {c.nome: {NOME[t].strip(): n for q, v in cont[c.nome].items() for t, n in v.items() if n < Q[q][t]} for c in cs}
        onde = ["%s %d %.0f,%.0f %s" % (c.nome, c.cena, c.x, c.y, c.L.eval("SIM_WIDGET('lbEstado')._texto")) for c in cs]
        r.checa(fim is not None, "todos completaram em %s s %s" % ("%.0f" % fim if fim else "-", "" if fim else (falta, onde)))
        r.checa(cs[0].cena != 3, "saiu da cave em %.0f s" % (w.t - t0))
        pede = {t for q in Q.values() for t in q}
        r.checa(not [t for t in ordem if t not in pede], "so mobs da lista: %s" % {NOME[t].strip(): ordem.count(t) for t in sorted(set(ordem))})
        r.checa(len(ordem) <= 56, "poucas sobras: %d mortes para 55 pedidas" % len(ordem))
        r.checa(w.batidas <= 400, "%d batidas na parede" % w.batidas)
        checa_erros(r, cs)
    finally:
        w.fechar()
    return r


def hh_guilda_todos():
    return _hh_guilda(0)


def hh_guilda_misturado():
    return _hh_guilda(1)


def guilda_hh_duas_quests():
    """v2.224: ciclo da HH: pega e entrega as duas quests na mesma ida; se o NPC so oferece uma (nivel da guilda), faz com uma."""
    r = Relatorio("Quest de guilda: HH pega e entrega as duas")
    for uma in (False, True):
        w = _guilda_mundo(229)
        try:
            for n in w.npcs:
                if "entrada" in n:
                    n["entrada"], n["x"], n["y"], n["tipo"] = (3, 55.0, 34.0), -343, -287, 278
                if "saida" in n:
                    n["cena"], n["x"], n["y"], n["tipo"] = 3, 55, 30, 279
                if n["tipo"] == 4561:
                    n["quests"] = [477] if uma else [477, 478]
            for q, t, nm in ((477, 267, "Elite Bandit"), (478, 271, "Elite Lecher")):
                w.quests[q] = dict(w.quests[476], id=q, nome="HH %d" % q, tipo=t, mob=nm, cena=3, dia=3)
            cs = [_guilda_char(w, "Guia", {"WBotCaveRun": "3G", "WBotGqPega": "1"}, x=220.0, y=-480.0),
                  _guilda_char(w, "SegA", {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}, x=215.0, y=-480.0)]
            w.formar_time("Guia", ["Guia", "SegA"])
            for c in cs:
                c.lua("""WBOT_KILL["3G"].pontos = {{65, 38, m = {267, 271}}}; WBOT_KILL["3G"].lista = {[477] = {[267] = 1}, [478] = {[271] = 1}, [459] = {}}
                         WBOT_KILL["3G"].alvos = {{267, "Elite Bandit", 2}, {271, "Elite Lecher", 2}}""")
            for t, nm in ((267, "Elite Bandit"), (271, "Elite Lecher")):
                for k in range(2):
                    w.add_mob(t, nm, 3, 64 + k, 38 + (t == 271), hp=200, dano=2, agressivo=0)
            for c in cs:
                c.lua("WBOT_LigarDesligar()")
            while w.t < 420 and cs[0].L.eval("WBOT.ligado"):
                w.passo(0.2)
            sim.rodar(w, 5)
            quer = [477] if uma else [477, 478]
            for c in cs:
                r.checa(sorted(q for _, q in c.entregues) == quer, "%s: %s pegou %s e entregou %s" % ("uma" if uma else "duas", c.nome, c.aceitas, c.entregues))
            st = str(cs[0].L.eval("SIM_WIDGET('lbEstado')._texto"))
            r.checa("delivered %d" % len(quer) in st, "parou: %s (%d s)" % (st, w.t))
            checa_erros(r, cs)
        finally:
            w.fechar()
    return r


def time_membro_por_conta_propria():
    """v2.221 (usuario: Char25, membro, com uma quest marcada: "Start quests" foi pegar a quest do lider e entrou na cave
    dela). Caixa "Team: do leader's quests" desligada (padrao): so as marcadas dele, e o lider nao o espera."""
    r = Relatorio("Time no modo Quest: membro faz so as quests marcadas dele")
    w = sim.Mundo(221)
    try:
        w.add_quest_matar(30995, "Leader Quest", 8601, "Grey Wolf", 1, 90, 0, 3, npc_entrega=("Villager", 1, 20, 0))
        w.add_quest_matar(30996, "My Quest", 8602, "Hiding Bandit", 1, -90, 0, 4, npc_entrega=("Fellow", 1, -60, 20))
        w.add_grupo(5, 8601, "Grey Wolf", 1, 90, 0, raio=5, hp=120)
        w.add_grupo(5, 8602, "Hiding Bandit", 1, -90, 0, raio=5, hp=120)
        chars = [w.add_char(n, x=-3 * k, y=0, campos=CAMPOS, cfg={"WBotQLider": ""} if k else None)
                 for k, n in enumerate(["Lider", "M1"])]
        w.formar_time("Lider", ["Lider", "M1"])
        npc = w.npcs[0]
        for c in chars:
            c.carregar()
            c.lua("WBOT_QROTA = {}; WBOT_QROTA[30995] = {20, 1, 99, 0, 9000, {}, %d, %d, {1, 90, 0, 3}}" % (npc["tipo"], npc["tipo"]))
            c.lua("WBOT_QROTA_NPC[%d] = {'%s', 1, %d, %d}" % (npc["tipo"], npc["nome"], npc["x"], npc["y"]))
        lider, m = chars
        lider.dar_quest(30995)
        m.dar_quest(30996)
        lider.lua("WBOT_QLigarDesligar()")
        m.lua("WBOT_QLigarDesligar()")
        sim.rodar(w, 90)
        r.checa(30995 not in [q for _, q in m.aceitas], "membro nao pegou a quest do lider (%s)" % m.aceitas)
        r.checa(30996 in [q for _, q in m.entregues], "membro fez e entregou a dele (%s)" % m.entregues)
        tl = [t for t, q in lider.entregues if q == 30995]
        r.checa(tl and tl[0] < 60, "lider nao ficou esperando por ele (%s)" % lider.entregues)
        log = "".join(open(p, encoding="latin-1").read() for p in glob.glob(w.dir + "/wbot_follow_*"))
        r.checa("taking leader's quest" not in log and "waiting M1" not in log, "sem Sync no log")
        checa_erros(r, chars)
    finally:
        w.fechar()
    return r


def cave_monta_so_mais7():
    """v2.224 (pedido do usuario): dentro de cave so monta com a montaria +7 ou mais, ou com o Rider's Charm (efeito 8000)."""
    r = Relatorio("Montaria em cave so com +7 (ou Rider's Charm)")
    for nome, cena, plus, efeito, quer in (("cave +6", 2, 6, False, 0), ("cave +7", 2, 7, False, 1), ("cave +12", 2, 12, False, 1),
                                           ("cave +3 com Rider's Charm", 2, 3, True, 1), ("fora de cave +0", 1, 0, False, 1),
                                           ("cave sem ler o + e o jogo recusa", 2, None, False, 1)):
        w = sim.Mundo(231)
        try:
            c = w.add_char("Cavaleiro", x=0.0, y=0.0, campos=CAMPOS, cfg={"WBotMontar": "1", "WBotMonta": "1"})
            c.cena = cena
            c.carregar()
            c.lua("""uiItemGetBagItemInfoByObjectId = function(id) return {Color = 0, SmithingLevel = %s} end
                     SIM_WIDGET('btShortcut1')._dados.EV_UI_SHORTCUT_OBJECTID_KEY = 77
                     SIM_AP, SIM_PED, SIM_ST = 0, 0, {}
                     WBOT_ApertarMontaria = function() SIM_AP = SIM_AP + 1 return true end
                     local ve = uiGetMyInfo
                     uiGetMyInfo = function(k, a) if k == "EffectList" then return {%s} end return ve(k, a) end""" % (
                "nil" if plus is None else plus, "8000" if efeito else ""))
            for _ in range(600):
                w.t += 0.1
                c.lua("SIM_ST[WBOT_Ir(%f, 'rota:x:' .. math.floor(%f / 6), function() SIM_PED = SIM_PED + 1 end)] = true" % (w.t, w.t))
            ap, ped = c.L.eval("SIM_AP"), c.L.eval("SIM_PED")
            if plus is None:
                r.checa(1 <= ap <= 3, "%s: tentou %d vezes em 60 s e seguiu a pe" % (nome, ap))
            else:
                r.checa((ap > 0) == bool(quer), "%s: %s (%d apertos)" % (nome, "monta" if quer else "nao tenta montar", ap))
            if not quer:
                r.checa(ped >= 9, "%s: anda na hora (%d caminhos)" % (nome, ped))
            checa_erros(r, [c])
        finally:
            w.fechar()
    return r


def follow_montaria_lenta():
    """v2.217 (usuario: "os seguidores estao usando a montaria por nada; a deles demora 5 s"): montaria lenta so com o
    lider montado ou fora do campo de visao (nao consigo selecionar ele)."""
    r = Relatorio("Follow: montaria lenta so quando precisa")

    def monta(dist_lider, item, tempo, lider_montado=False, visao=40):
        w = sim.Mundo(217)
        w.monta_t, w.visao_char = tempo, visao
        guia = w.add_char("Guia", x=0, y=0, campos=CAMPOS)
        seg = w.add_char("Seguidor", x=0, y=0, campos=CAMPOS,
                         cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotFollowMonta": "1",
                              "WBotMonta": "w", "WBotMontar": "1"})
        w.formar_time("Guia", ["Guia", "Seguidor"])
        for c in (guia, seg):
            c.carregar()
        seg.lua("btm = SIM_WIDGET('btShortcut1'); btm._dados.EV_UI_SHORTCUT_CLASSID_KEY = %d" % item)
        guia.montado = lider_montado
        seg.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 2)
        guia.x = dist_lider
        return w, guia, seg

    casos = [("lider a pe, a vista (30): vai andando", 30, 1200, 5, False, 40, False),
             ("lider a pe, fora da visao (50): monta", 50, 1200, 5, False, 40, True),
             ("lider a pe, muito longe (150): monta", 150, 1200, 5, False, 40, True),
             ("lider montado e a vista (30): monta", 30, 1200, 5, True, 40, True),
             ("montaria de 1 s: como antes (monta a 30)", 30, 12985, 1, False, 40, True)]
    for nome, d, item, tempo, lm, visao, quer in casos:
        w, guia, seg = monta(d, item, tempo, lm, visao)
        try:
            subiu = False
            for _ in range(60):
                sim.rodar(w, 1)
                subiu = subiu or seg.montado
            n, cort = getattr(seg, "montou_n", 0), getattr(seg, "montaria_cortada", 0)
            r.checa(subiu == quer and (n == 0 or quer) and cort == 0, "%s (apertos %d, cortes %d)" % (nome, n, cort))
            r.checa(math.hypot(seg.x - guia.x, seg.y - guia.y) <= 12, "   chegou nele (a %.0f)" % math.hypot(seg.x - guia.x, seg.y - guia.y))
            checa_erros(r, [seg])
        finally:
            w.fechar()
    # modo Quest em time: membro com montaria lenta e o lider montado longe: monta sem cortar
    w = sim.Mundo(218)
    w.monta_t, w.visao_char = 5, 40
    try:
        w.add_quest_matar(30900, "Far Wolves", 7002, "Far Wolf", 1, 320, 40, 6)
        w.add_grupo(8, 7002, "Far Wolf", 1, 320, 40, raio=10)
        lider, m1 = _time_quest(w, [0], montar=True)[:2]
        for c in (lider, m1):
            c.lua("SIM_WIDGET('btShortcut1')._dados.EV_UI_SHORTCUT_CLASSID_KEY = 1200")
        m1.x = -140
        subiu = False
        for _ in range(60):
            sim.rodar(w, 1)
            subiu = subiu or m1.montado
        r.checa(subiu and getattr(m1, "montaria_cortada", 0) == 0,
                "modo Quest: membro longe monta (apertos %d, cortes %d)" % (getattr(m1, "montou_n", 0), getattr(m1, "montaria_cortada", 0)))
        checa_erros(r, [m1])
    finally:
        w.fechar()
    return r


def follow_defende_opcoes():
    """v2.216 (pedido do usuario): Follow, "Defend team members" e "Only when his HP is below %"."""
    r = Relatorio("Follow: opcoes de defender o time (% de vida)")

    def monta(cfg):
        w = sim.Mundo(216)
        base = {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}
        base.update(cfg)
        guia = w.add_char("Guia", x=0, y=0, campos=CAMPOS)
        seg = w.add_char("Seguidor", x=3, y=0, campos=CAMPOS, cfg=base)
        ter = w.add_char("Terceiro", x=12, y=6, campos=CAMPOS, hp=1000)
        w.formar_time("Guia", ["Guia", "Seguidor", "Terceiro"])
        for c in (guia, seg, ter):
            c.carregar()
        seg.lua("WBOT_Carregar(); WBOT_FollowCarregar()")   # como ao abrir a janela
        seg.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 3)
        m = w.add_mob(8991, "Grey Wolf", 1, 14, 8, hp=3000, dano=1)
        m.aggro = "Terceiro"
        return w, guia, seg, ter, m

    # defender desligado: nao defende nem com a vida baixa
    w, guia, seg, ter, m = monta({"WBotFollowDef": "0"})
    try:
        ter.hp = 200
        sim.rodar(w, 15)
        r.checa(m.dano_de.get("Seguidor", 0) == 0, "desligado: nao defende (%s)" % m.dano_de)
        r.checa(not seg.lua("return WBOT_Filho('cbFollowDef'):getChecked()"), "caixa desmarcada na janela")
        # o seguido apanha parado: tambem nao defende; ele revida = quem segue ajuda no alvo dele
        m.aggro = "Guia"
        sim.rodar(w, 12)
        r.checa(m.dano_de.get("Seguidor", 0) == 0, "desligado: seguido apanhando sem revidar (%s)" % m.dano_de)
        guia.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 10)
        r.checa(m.dano_de.get("Seguidor", 0) > 0, "seguido ataca: quem segue ajuda no alvo dele (%s)" % m.dano_de)
        checa_erros(r, [seg])
    finally:
        w.fechar()
    # so abaixo de 50%
    w, guia, seg, ter, m = monta({"WBotFollowDefHpOn": "1", "WBotFollowDefHp": "50"})
    try:
        sim.rodar(w, 15)
        r.checa(m.dano_de.get("Seguidor", 0) == 0, "%% ligada, vida %d%%: espera (%s)" % (ter.hp / 10, m.dano_de))
        ter.hp = 450
        sim.rodar(w, 8)
        d1 = m.dano_de.get("Seguidor", 0)
        r.checa(d1 > 0, "vida a 45%%: defende (dano %s)" % d1)
        ter.hp = 900          # a cura subiu a vida no meio da briga
        sim.rodar(w, 5)
        r.checa(not m.vivo or m.dano_de.get("Seguidor", 0) > d1, "curado no meio: termina a briga (%s)" % m.dano_de)
        checa_erros(r, [seg])
    finally:
        w.fechar()
    # nunca mexido = defende com qualquer vida (como antes)
    w, guia, seg, ter, m = monta({})
    try:
        sim.rodar(w, 12)
        r.checa(m.dano_de.get("Seguidor", 0) > 0, "padrao: defende com a vida cheia (%s)" % m.dano_de)
        r.checa(bool(seg.lua("return WBOT_Filho('cbFollowDef'):getChecked()")) and seg.lua("return WBOT_Filho('ebFollowDefHp'):getText()") == "60",
                "caixa marcada e 60 no campo (%s / %s)" % (seg.lua("return WBOT_Filho('cbFollowDef'):getChecked()"), seg.lua("return WBOT_Filho('ebFollowDefHp'):getText()")))
        checa_erros(r, [seg])
    finally:
        w.fechar()
    return r


def encantar_seguindo_montado():
    """v2.142 (usuario, print do Char18 seguindo montado: "ele desce da montaria mas nao encanta; quando o jogador estiver
    em movimento nao pode nem tentar descer da montaria"): energia cheia seguindo montado = so aperta a tecla de descer
    depois de parado; depois encanta, devolve a arma e segue o lider."""
    r = Relatorio("Enhance seguindo montado: so desce parado")
    w = sim.Mundo(1421)
    try:
        guia = w.add_char("Guia", x=0, y=0, campos=CAMPOS)
        c = w.add_char("Enc", x=3, y=0, campos=CAMPOS, hp=90000, dano=60,
                       cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotMontar": "1"})
        w.formar_time("Guia", ["Guia", "Enc"])
        guia.carregar()
        c.carregar()
        c.lua("WBOT_SetCfg('WBotEnc', '1'); WBOT_SetCfg('WBotEncCheia', '1'); WBOT_SetCfg('WBotEncOid', '1099'); WBOT_SetCfg('WBotEncCls', '999'); WBOT_SetCfg('WBotEncEquip', '1')")
        c.lua("""local o = uiGetMyInfo; SIM_NP = 0; uiGetMyInfo = function(k) if k == 'Np' then return SIM_NP, 10 end; return o(k) end
            EV_EQUIP_PART_MAINTRUMP = 30; SIM_EQ = 1099; SIM_BOLSA = {}; SIM_START = 0; SIM_OK = 0; SIM_CORTE = 0; SIM_TIROU = 0; SIM_BAGFULL = 0
            SIM_NIMB = {[1099] = 10}
            uiItemGetCurEquipItemByPart = function(p) if p == 30 and SIM_EQ then return SIM_EQ, 999 end; return 0 end
            uiItemUnequip = function(p) if SIM_EQ then SIM_TIROU = SIM_TIROU + 1; table.insert(SIM_BOLSA, {SIM_EQ, 999}); SIM_EQ = nil end end
            uiItemEquipItemByPart = function(oid, p) for i, it in ipairs(SIM_BOLSA) do if it[1] == oid then SIM_EQ = oid; table.remove(SIM_BOLSA, i); return end end end
            uiItemGetItemBagCount = function() return 1 end
            uiItemGetItemBagInfoByIndex = function() return 4, 10 end
            uiItemGetItemInfoByCoord = function(b, l, c) if l > 0 then return nil end; local it = SIM_BOLSA[c + 1]; if it then return it[1], it[2] end; return nil end
            uiItemUpdate_GetItemInfo = function(oid) if SIM_NIMB[oid] == nil then return nil end
                for _, it in ipairs(SIM_BOLSA) do if it[1] == oid then return 'Item' .. oid, 0, 0, SIM_NIMB[oid], 100 end end
                if SIM_EQ == oid then return 'Item' .. oid, 0, 0, SIM_NIMB[oid], 100 end; return nil end
            uiItemUpdate_CheckUpdateWeaponItem = function(oid) return SIM_NIMB[oid] ~= nil end
            -- como no jogo: comeca em 0,5 s, termina em 2 s; andar ou apanhar no meio corta (sem ganho)
            uiItemUpdate_ItemUpdateStart = function(oid)
                local dentro = false
                for _, it in ipairs(SIM_BOLSA) do if it[1] == oid then dentro = true end end
                if not dentro or SIM_ENC then return end
                local _, x, y = WBOT_Posicao()
                SIM_START = SIM_START + 1; SIM_ENC = {oid = oid, ini = WBOT_Agora(), x = x, y = y, hp = uiGetMyInfo('Hp')} end
            local a = WBOT_EncAviso; WBOT_EncAviso = function(t) if string.find(t, 'bag full') then SIM_BAGFULL = SIM_BAGFULL + 1 end; return a(t) end
            local t0 = WBOT_EncTick
            WBOT_EncTick = function()
                local E = SIM_ENC
                if E then
                    local agora = WBOT_Agora()
                    local _, x, y = WBOT_Posicao()
                    if not E.comecou and agora - E.ini >= 0.5 then E.comecou = true; WBOT_EncEvento('CEV_ITEM_UPTATE_WEAPON_BEGIN') end
                    if E.comecou and (math.abs(x - E.x) + math.abs(y - E.y) > 0.3) then
                        SIM_ENC = nil; SIM_CORTE = SIM_CORTE + 1; WBOT_EncEvento('CEV_ITEM_UPTATE_WEAPON_END')
                    elseif E.comecou and agora - E.ini >= 2.5 then
                        SIM_ENC = nil; SIM_OK = SIM_OK + 1; SIM_NIMB[E.oid] = SIM_NIMB[E.oid] + 10; SIM_NP = 0
                        WBOT_EncEvento('CEV_ITEM_UPTATE_WEAPON_END')
                    end
                end
                return t0()
            end""")
        # tecla da montaria apertada montado com o personagem andando (posicao mudou no ultimo 0,5 s)
        c.lua("""SIM_MOV = 0; SIM_POS = {}
            local ap = WBOT_ApertarMontaria
            WBOT_ApertarMontaria = function(t)
                if WBOT_Montado() then
                    local _, x, y = WBOT_Posicao(); local agora = WBOT_Agora()
                    for _, p in ipairs(SIM_POS) do if agora - p[1] <= 0.5 and math.abs(p[2] - x) + math.abs(p[3] - y) > 0.3 then SIM_MOV = SIM_MOV + 1; break end end
                end
                return ap(t)
            end
            local tk = WBOT_Tick
            WBOT_Tick = function() local _, x, y = WBOT_Posicao(); table.insert(SIM_POS, {WBOT_Agora(), x, y}); if table.getn(SIM_POS) > 20 then table.remove(SIM_POS, 1) end; return tk() end""")
        c.montado = True
        c.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 2)
        c.lua("SIM_NP = 10")
        for _ in range(int(10 / 0.25)):       # o lider anda 10 s
            guia.x += 1.0
            w.passo(0.25)
        sim.rodar(w, 40)
        r.checa(int(c.L.eval("SIM_MOV")) == 0, "nao apertou a tecla de descer andando (%s)" % c.L.eval("SIM_MOV"))
        r.checa(int(c.L.eval("SIM_OK")) >= 1, "encantou (%s; inicios %s, cortados %s)" % (c.L.eval("SIM_OK"), c.L.eval("SIM_START"), c.L.eval("SIM_CORTE")))
        r.checa(c.L.eval("SIM_EQ") == 1099, "a arma voltou ao corpo (%s)" % c.L.eval("SIM_EQ"))
        d = math.hypot(c.x - guia.x, c.y - guia.y)
        r.checa(d <= 15, "voltou a seguir o lider (%.0f)" % d)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def cave_mode_fay_revive():
    """v2.156 (pedido do usuario): "Cave mode" do lider = ninguem revive sozinho (nem o lider), a Fay revive quem morre
    (Fay > Revive key) e o morto aceita na hora (WBOTU = o "Yes" da caixa). "Revive if healed HP % >=": curando alguem
    abaixo da %, a Fay continua curando e so revive depois."""
    r = Relatorio("Cave mode: a Fay revive e ninguem revive sozinho")
    for parte in ("revive", "prioridade", "sem cave mode"):
        w = sim.Mundo(156)
        try:
            cm = "0" if parte == "sem cave mode" else "1"
            lider = w.add_char("Lider", x=0, y=0, campos=CAMPOS, cfg={"WBotCaveMode": cm, "WBotRev": "1"})
            morto = w.add_char("Caido", x=25, y=0, campos=CAMPOS, cfg={"WBotRev": "1"})
            morto.renasce = (-80, 0)
            fcfg = {"WBotFay": "1", "WBotFKeys": "7", "WBotFIni": "60", "WBotFAte": "95", "WBotFRev": "8",
                    "WBotFRevPct": "50", "WBotRev": "1"}
            fay = w.add_char("Fada", x=0, y=3, classe="EV_PARTY_BH", campos=CAMPOS, cfg=fcfg)
            nomes = ["Lider", "Caido", "Fada"]
            ferido = None
            if parte == "prioridade":
                ferido = w.add_char("Ferido", x=2, y=-2, campos=CAMPOS)
                nomes.append("Ferido")
            w.formar_time("Lider", nomes)
            for c in [lider, morto, fay] + ([ferido] if ferido else []):
                c.carregar()
            fay.lua("SIM_LIGAR_CURA(); SIM_LIGAR_REVIVE(); SIM_CAMPO('ebFKeys', '7'); SIM_CAMPO('ebFIni', '60'); "
                    "SIM_CAMPO('ebFAte', '95'); SIM_CAMPO('ebFRev', '8'); SIM_CAMPO('ebFRevPct', '50'); WBOT_FayCarregar()")
            for c in (lider, morto):
                c.lua("WBOT_LigarDesligar()")
            fay.lua("WBOT_FayLigarDesligar()")
            sim.rodar(w, 3)
            morto.hp, morto.morto, morto.destino = 0, True, None
            if ferido:
                ferido.hp = int(ferido.maxhp * 0.2)
            t_morte = w.t
            pct_quando = []
            d_lanc = []
            for _ in range(60):
                sim.rodar(w, 1)
                if ferido and getattr(fay, "revive_t", None) and not pct_quando:
                    pct_quando.append(100.0 * ferido.hp / ferido.maxhp)
                if getattr(fay, "revive_t", None) and not d_lanc:
                    d_lanc.append(math.hypot(fay.x - morto.x, fay.y - morto.y))
                if not morto.morto:
                    break
            if parte == "sem cave mode":
                r.checa(getattr(morto, "mortes_char", 0) >= 1, "sem cave mode: revive sozinho como antes (uiUserRevive %d)"
                        % getattr(morto, "mortes_char", 0))
            else:
                r.checa(getattr(morto, "mortes_char", 0) == 0, "%s: o morto nao revive sozinho (uiUserRevive %d)" % (
                    parte, getattr(morto, "mortes_char", 0)))
                r.checa(not morto.morto and getattr(morto, "revivido_pela_fay", 0) == 1,
                        "%s: a Fay reviveu (vivo %s, em %d,%d, %.0f s, aceites %d, lancou %d, cortados %d, longe %d)" % (
                            parte, not morto.morto, morto.x, morto.y, w.t - t_morte, getattr(morto, "aceites", 0),
                            getattr(fay, "revives_ok", 0), w.rev_cortados, getattr(fay, "revives_longe", 0)))
                r.checa(morto.x > 10, "%s: revive no lugar, nao no ponto de renascer (x %d)" % (parte, morto.x))
                r.checa(w.rev_cortados == 0, "%s: a Fay fica parada no preparo (cortados %d)" % (parte, w.rev_cortados))
            if parte == "prioridade":
                r.checa(bool(pct_quando) and pct_quando[0] >= 50, "prioridade: curou o ferido ate 50%% antes de reviver (%s)"
                        % ("%.0f%%" % pct_quando[0] if pct_quando else "nao reviveu"))
            if parte == "revive":
                # v2.207: lanca da beira do alcance (7,5), sem ir ate o corpo
                r.checa(bool(d_lanc) and 4 <= d_lanc[0] <= 7.5, "lancou o Revive de longe, dentro do alcance (%s)"
                        % ("%.1f" % d_lanc[0] if d_lanc else "nao lancou"))
                cm2 = morto.lua("WBOT.cmCache = nil; local v = WBOT_CaveModeAtivo(WBOT_Agora()); return v and 1 or 0")
                r.checa(cm2 == 1, "o membro (sem a caixa) segue o cave mode do lider (%s)" % cm2)
            checa_erros(r, [lider, morto, fay] + ([ferido] if ferido else []))
        finally:
            w.fechar()
    return r


def follow_defesa_sem_puxar():
    """v2.157 (log do time do Char30 numa cave, usuario: "o time tem que defender o time, mas pos batalha ele esta abrindo
    fogo contra novos mobs que nem em batalha estao"): a defesa pelo TAB pegava o mob parado mais perto e o "apanhando"
    (4 s) seguia valendo depois da morte do mob. Agora o time mata quem ataca e nao toca nos mobs parados em volta."""
    r = Relatorio("Follow: defende o time sem puxar mob parado")
    w = sim.Mundo(1157); w.renascer = 9999
    try:
        cfg = {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}
        guia = w.add_char("Guia", x=0, y=0, campos=CAMPOS)
        s1 = w.add_char("Seg1", x=3, y=0, campos=CAMPOS, cfg=dict(cfg), hp=90000)
        s2 = w.add_char("Seg2", x=0, y=3, campos=CAMPOS, cfg=dict(cfg), hp=90000)
        ter = w.add_char("Terceiro", x=10, y=6, campos=CAMPOS, cfg=dict(cfg), hp=90000)   # revida (no jogo quem apanha revida)
        w.formar_time("Guia", ["Guia", "Seg1", "Seg2", "Terceiro"])
        for c in (guia, s1, s2, ter):
            c.carregar()
        for c in (s1, s2, ter):
            c.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 3)
        parados = [w.add_mob(8992, "Idle Wolf", 1, x, y, hp=600, dano=15) for (x, y) in ((14, -10), (-12, 8), (-10, -10), (-14, 0))]
        m = w.add_mob(8991, "Grey Wolf", 1, 12, 8, hp=600, dano=15)
        m.aggro = "Terceiro"
        sim.rodar(w, 40)
        r.checa(not m.vivo, "o time matou o mob que atacava o colega (dano %s)" % m.dano_de)
        tocados = [(p.nome, p.dano_de) for p in parados if p.dano_de]
        r.checa(not tocados, "nenhum mob parado foi atacado (%s)" % tocados)
        # um mob ataca um dos seguidores: ele se defende e, morto o mob, ninguem puxa outro
        m2 = w.add_mob(8991, "Grey Wolf", 1, 4, 1, hp=600, dano=15)
        m2.aggro = "Seg1"
        sim.rodar(w, 40)
        r.checa(not m2.vivo, "o seguidor atacado se defendeu (dano %s)" % m2.dano_de)
        tocados = [(p.nome, p.dano_de) for p in parados if p.dano_de]
        r.checa(not tocados, "depois da luta ninguem abriu fogo em mob parado (%s)" % tocados)
        checa_erros(r, [s1, s2])
    finally:
        w.fechar()
    return r


def mob_passivo_nao_ataca():
    """v2.202 (print do usuario: o time em Follow atacando "Santa Mushroom", mob de evento que so ataca se for atacado):
    o Santa Mushroom (WBOT_MOB_NUNCA) nunca e atacado, em modo nenhum, nem ferido; mob passivo (WBOT_PASSIVOS) nao e
    puxado pela defesa do Follow pelo TAB. Quem bate no time continua morrendo."""
    r = Relatorio("Mob passivo / Santa Mushroom nao e atacado")
    w = sim.Mundo(1202); w.renascer = 9999
    try:
        cfg = {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}
        guia = w.add_char("Guia", x=0, y=0, campos=CAMPOS)
        s1 = w.add_char("Seg1", x=3, y=0, campos=CAMPOS, cfg=dict(cfg), hp=90000)
        s2 = w.add_char("Seg2", x=0, y=3, campos=CAMPOS, cfg=dict(cfg), hp=90000)
        solo = w.add_char("Solo", x=200, y=0, campos=CAMPOS, hp=90000)
        w.formar_time("Guia", ["Guia", "Seg1", "Seg2"])
        for c in (guia, s1, s2, solo):
            c.carregar()
        for c in (s1, s2, solo):
            c.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 3)
        # ja feridos (alguem bateu antes), mais perto do time que o lobo que ataca
        santa = w.add_mob(4524, "Santa Mushroom", 1, 4, 2, hp=600, dano=15)
        santa.hp = 400
        timber = w.add_mob(36, "Timber Wild Wolf", 1, 2, 4, hp=600, dano=15)
        timber.hp = 400
        santa2 = w.add_mob(4524, "Santa Mushroom", 1, 201, 1, hp=600, dano=15)
        lobo_solo = w.add_mob(8991, "Grey Wolf", 1, 206, 4, hp=600, dano=15)
        m = w.add_mob(8991, "Grey Wolf", 1, 8, 6, hp=600, dano=15)
        m.aggro = "Seg1"
        sim.rodar(w, 50)
        r.checa(not m.vivo, "o time matou o mob que atacava o seguidor (dano %s)" % m.dano_de)
        r.checa(not santa.dano_de, "Santa Mushroom ferido perto do time nao foi atacado (%s)" % santa.dano_de)
        r.checa(not timber.dano_de, "mob passivo ferido nao foi puxado pela defesa do Follow (%s)" % timber.dano_de)
        r.checa(not santa2.dano_de, "caca normal: o Santa Mushroom mais perto nao foi atacado (%s)" % santa2.dano_de)
        r.checa(not lobo_solo.vivo, "caca normal: matou o outro mob (dano %s)" % lobo_solo.dano_de)
        # o seguido (jogando na mao) ataca o Santa Mushroom: os seguidores nao vao junto
        santa3 = w.add_mob(4524, "Santa Mushroom", 1, -4, -2, hp=600000, dano=1)
        for k in range(int(20 / 0.2)):
            guia.alvo = santa3.id
            guia.atacar()
            w.passo(0.2)
        r.checa(not santa3.dano_de.get("Seg1") and not santa3.dano_de.get("Seg2"),
                "o seguido bate no Santa Mushroom e os seguidores nao (%s)" % santa3.dano_de)
        checa_erros(r, [s1, s2, solo])
    finally:
        w.fechar()
    return r


def fay_fora_da_area_do_boss():
    """v2.158 (log do time do Char30 na Happiness Hall: o Fa-Yuan tem area de 5 em volta dele e do tank; as Fays ficavam a
    0-4 do tank atacando o alvo do lider e o time todo morria junto): a Fay no Follow nao ataca e fica numa faixa segura
    do tank (area + 2 ate 13), curando dali."""
    r = Relatorio("Fay: fora da area do boss, curando o tank")
    w = sim.Mundo(1158); w.renascer = 9999
    try:
        guia = w.add_char("Tank", x=0, y=0, campos=CAMPOS, hp=200000, dano=60)
        cfg = {"WBotFay": "1", "WBotFKeys": "7", "WBotFIni": "80", "WBotFAte": "95", "WBotFollow": "1",
               "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}
        fay = w.add_char("Fada", x=2, y=1, classe="EV_PARTY_BH", campos=dict(CAMPOS, ebSkills="1"), cfg=cfg, hp=3000, dano=60)
        w.formar_time("Tank", ["Tank", "Fada"])
        for c in (guia, fay):
            c.carregar()
        fay.lua("SIM_LIGAR_CURA(); SIM_CAMPO('ebFKeys', '7'); SIM_CAMPO('ebFIni', '80'); SIM_CAMPO('ebFAte', '95'); "
                "WBOT_FayCarregar(); WBOT_LigarDesligar(); SIM_US = 0; SIM_DMAX = 0; WBOT_Usar = function() SIM_US = SIM_US + 1; "
                "SIM_DMAX = math.max(SIM_DMAX, WBOT_AlvoDist() or 0); return true end")
        sim.rodar(w, 2)
        boss = w.add_mob(263, "Fa-Yuan", 1, 2, 0, hp=400000, dano=400)
        boss.area, boss.area_dano = 5.0, 900
        boss.aggro = "Tank"
        guia.alvo = boss.id
        ds = []
        hits5 = None
        for k in range(int(60 / 0.2)):
            if boss.vivo and not guia.morto:
                guia.atacar()
            w.passo(0.2)
            ds.append(((fay.x - guia.x) ** 2 + (fay.y - guia.y) ** 2) ** 0.5)
            if k == 25:
                hits5 = boss.area_hits.get("Fada", 0)   # comeca colada no tank (como no log): conta depois de 5 s
        tarde = ds[len(ds) // 3:]
        depois = boss.area_hits.get("Fada", 0) - (hits5 or 0)
        r.checa(depois == 0, "depois de se afastar a area do boss nao pegou a Fay (%d; antes %d; tank %d)" % (
            depois, hits5 or 0, boss.area_hits.get("Tank", 0)))
        r.checa(boss.dano_de.get("Fada", 0) == 0, "a Fay nao foi ao corpo a corpo do boss (dano %s)" % boss.dano_de.get("Fada", 0))
        # v2.228: da faixa segura bate no boss com as skills (alcance 15)
        r.checa(fay.L.eval("SIM_US") >= 8 and fay.L.eval("SIM_DMAX") <= 290, "bateu no boss com as skills, de longe (%s vezes, dist max %s)" % (
            fay.L.eval("SIM_US"), fay.L.eval("SIM_DMAX")))
        r.checa(min(tarde) >= 6.5 and max(tarde) <= 15, "ficou na faixa segura (dist %.1f a %.1f)" % (min(tarde), max(tarde)))
        r.checa(getattr(fay, "curas_ok", 0) > 0 and not guia.morto and not fay.morto,
                "curou o tank de fora (curas %d, longe %d; tank vivo %s, Fay viva %s)" % (getattr(fay, "curas_ok", 0),
                getattr(fay, "curas_longe", 0), not guia.morto, not fay.morto))
        checa_erros(r, [fay])
    finally:
        w.fechar()
    return r

def fay_ataca_mob_comum():
    """v2.159 (usuario: "as fadas nao estao healando no modo cave, e nao atacam mais"): a v2.158 tirou o ataque da Fay
    no Follow em toda luta. Agora so o boss com area conhecida segura a Fay na faixa; mob comum ela ataca o alvo do
    seguido como antes e continua curando quando ele cai abaixo do "Heal at"."""
    r = Relatorio("Fay: ataca mob comum no Follow e cura")
    w = sim.Mundo(1159); w.renascer = 9999
    try:
        guia = w.add_char("Tank", x=0, y=0, campos=CAMPOS, hp=20000, dano=40)
        cfg = {"WBotFay": "1", "WBotFKeys": "7", "WBotFIni": "80", "WBotFAte": "95", "WBotFollow": "1",
               "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}
        fay = w.add_char("Fada", x=2, y=1, classe="EV_PARTY_BH", campos=dict(CAMPOS, ebSkills="9"), cfg=cfg, hp=3000, dano=60)
        w.formar_time("Tank", ["Tank", "Fada"])
        for c in (guia, fay):
            c.carregar()
        fay.lua("SIM_LIGAR_CURA(); SIM_CAMPO('ebFKeys', '7'); SIM_CAMPO('ebFIni', '80'); SIM_CAMPO('ebFAte', '95'); "
                "WBOT_FayCarregar(); WBOT_LigarDesligar()")
        sim.rodar(w, 2)
        lobo = w.add_mob(8991, "Grey Wolf", 1, 3, 0, hp=60000, dano=120)
        lobo.aggro = "Tank"
        guia.alvo = lobo.id
        for k in range(int(60 / 0.2)):
            if lobo.vivo and not guia.morto:
                guia.atacar()
            w.passo(0.2)
        # tecla 9 = livre no simulador (1 = montaria, 2/3 = itens): sem skill pronta a Fay usa o ataque normal
        est = set(e for _, e in fay.estados)
        mirou = sum(1 for am in fay.amostras if am[3] == lobo.id)
        r.checa(lobo.dano_de.get("Fada", 0) > 0 and "Fighting" in est and not any(e.startswith("Fay: safe") for e in est),
                "a Fay atacou o mob do seguido (dano %s, mirou %d amostras)" % (lobo.dano_de, mirou))
        r.checa(getattr(fay, "curas_ok", 0) > 0 and not guia.morto,
                "curou o tank (curas %d; tank vivo %s)" % (getattr(fay, "curas_ok", 0), not guia.morto))
        checa_erros(r, [fay])
    finally:
        w.fechar()
    return r

def fay_cura_pela_rota_da_cave():
    """v2.160 (print do usuario: "Failed to auto-path [Happiness Hall Visitor Room(317,199)->Happiness Hall Cella(422,162)]"
    sem parar; a Fay Char18 pedia o caminho reto ate o corpo do Char30): na cave, quem precisa de cura do outro lado da pedra
    = a Fay vai pela rota da cave, nao em linha reta."""
    r = Relatorio("Fay: na cave vai curar pela rota (nao em linha reta)")
    w = sim.Mundo(1160)
    try:
        w.paredes = [((-80, 20), (40, 20))]          # pedra entre os dois bracos (passagem em x 40-60)
        ferido = w.add_char("Ferido", x=-20, y=40, campos=CAMPOS, hp=10000)
        cfg = {"WBotFay": "1", "WBotFKeys": "7", "WBotFIni": "80", "WBotFAte": "95"}
        fay = w.add_char("Fada", x=0, y=0, classe="EV_PARTY_BH", campos=CAMPOS, cfg=cfg, hp=3000)
        w.formar_time("Ferido", ["Ferido", "Fada"])
        pts = [(x, 0) for x in range(-10, 51, 10)] + [(50, y) for y in range(10, 41, 10)] + [(x, 40) for x in range(40, -51, -10)]
        rota = "{" + ",".join("{%d,%d,0,5}" % p for p in pts) + "}"
        for c in (ferido, fay):
            c.carregar()
            c.lua("WBOT_CAVE_ROTA[1] = %s; if WBOT_CAVE_ACAO then WBOT_CAVE_ACAO[1] = nil end" % rota)
        fay.lua("SIM_LIGAR_CURA(); SIM_CAMPO('ebFKeys', '7'); SIM_CAMPO('ebFIni', '80'); SIM_CAMPO('ebFAte', '95'); "
                "WBOT_FayCarregar(); WBOT_LigarDesligar()")
        sim.rodar(w, 2)
        ferido.hp = 4000
        sim.rodar(w, 60)
        d = math.hypot(fay.x - ferido.x, fay.y - ferido.y)
        r.checa(getattr(fay, "curas_ok", 0) > 0 and ferido.hp > 4000,
                "a Fay chegou e curou (curas %d, hp %d, dist %.0f, fay em %.0f,%.0f)" % (getattr(fay, "curas_ok", 0),
                ferido.hp, d, fay.x, fay.y))
        checa_erros(r, [fay])
    finally:
        w.fechar()
    return r

def pocoes_stop_na_ida():
    """v2.161 (usuario: "ao comprar potion o personagem nao volta pro ponto... tive que parar e startar"; log do Char30: o
    Start foi apertado durante a ida automatica, a ida continuou com o bot parado, comprou e ficou parado na loja): o Stop
    cancela a ida automatica; no Start seguinte o bot vai comprar e volta ao ponto de caca."""
    r = Relatorio("Pocoes: Stop durante a ida cancela; Start compra e volta ao ponto")
    w = sim.Mundo(2161)
    try:
        w.add_item(357, "Healing Potion (lvl 2)", 20, contavel=True, mx=99, init=5)
        loja = w.add_npc(9600, "Apothecary", 1, 80, 0)
        loja["func"], loja["loja"] = ["shop"], [(357, 10)]
        c = w.add_char("Pocao", campos=dict(CAMPOS, ebPotQtd="20"), cfg={"WBotPot": "1", "WBotPotQtd": "20"})
        c.nivel = 10
        c.carregar()
        c.lua(w.lua_bolsa_dados())
        c.lua("SIM_LIGAR_USO(); WBOT_POT_ITEM_O = {[357]={'Healing Potion',5,1}}; "
              "WBOT_POT_LOJA_O = {{9600,'Apothecary',1,80,0,{357}}}; WBOT_POT_ITEM_N, WBOT_POT_LOJA_N = WBOT_POT_ITEM_O, WBOT_POT_LOJA_O")
        c.lua("local b = SIM_WIDGET('btShortcut5'); b._dados = {EV_UI_SHORTCUT_TYPE_KEY = 'EV_SHORTCUT_OBJECT_ITEM', "
              "EV_UI_SHORTCUT_CLASSID_KEY = 357, EV_UI_SHORTCUT_OBJECTID_KEY = 999}")
        c.lua("WBOT_LigarDesligar()")
        for _ in range(50):
            sim.rodar(w, 0.2)
            if c.L.eval("WBOT.bolsa ~= nil"):
                break
        r.checa(c.L.eval("WBOT.bolsa ~= nil"), "saiu para comprar")
        sim.rodar(w, 2)
        c.lua("WBOT_LigarDesligar()")   # Stop no meio da ida
        x0 = c.x
        sim.rodar(w, 20)
        r.checa(c.L.eval("WBOT.bolsa == nil") and not c.comprados and abs(c.x - x0) < 3,
                "Stop cancelou a ida (ida %s, compras %d, andou %.0f)" % (c.L.eval("WBOT.bolsa ~= nil"), len(c.comprados), c.x - x0))
        c.lua("WBOT_LigarDesligar()")   # Start de novo
        sim.rodar(w, 90)
        total = sum(n for _t, cid, n in c.comprados)
        r.checa(total >= 20, "no Start comprou (%d)" % total)
        d = math.hypot(c.x - x0, c.y)
        r.checa(c.L.eval("WBOT.bolsa == nil") and d <= 15, "voltou ao ponto do Start (%.0f)" % d)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r

def encantar_longo_e_quest():
    """v2.183 (log do Char3001/time no oficial): o Enhance comecou no meio de "Taking next quest: The Test of Green Scarp",
    o jogo encantou ~2 min sem mandar o evento de fim, o bot cortou em 60/90 s, a ida ao NPC expirou e a quest ficou
    de fora (sem marcar). Agora: nao comeca pegando quest; o fim e a arma voltar ao corpo; prazos de quest param."""
    r = Relatorio("Enhance longo sem evento de fim + quest sendo pega")
    w = sim.Mundo(183)
    try:
        c = w.add_char("Enc", campos=CAMPOS, hp=90000, dano=60)
        c.carregar()
        c.lua("WBOT_SetCfg('WBotEnc', '1'); WBOT_SetCfg('WBotEncCheia', '1'); WBOT_SetCfg('WBotEncOid', '1099'); WBOT_SetCfg('WBotEncCls', '999')")
        c.lua("""local o = uiGetMyInfo; SIM_NP = 10; uiGetMyInfo = function(k) if k == 'Np' then return SIM_NP, 10 end; return o(k) end
            EV_EQUIP_PART_MAINTRUMP = 30; SIM_EQ = 1099; SIM_BOLSA = {}; SIM_OK = 0; SIM_CORTE = 0
            SIM_NIMB = {[1099] = 10}
            uiItemGetCurEquipItemByPart = function(p) if p == 30 and SIM_EQ then return SIM_EQ, 999 end; return 0 end
            uiItemUnequip = function(p) if SIM_EQ then table.insert(SIM_BOLSA, {SIM_EQ, 999}); SIM_EQ = nil end end
            -- como no oficial: enquanto encanta o jogo nao deixa equipar
            uiItemEquipItemByPart = function(oid, p) if SIM_ENC then return end
                for i, it in ipairs(SIM_BOLSA) do if it[1] == oid then SIM_EQ = oid; table.remove(SIM_BOLSA, i); return end end end
            uiItemGetItemBagCount = function() return 1 end
            uiItemGetItemBagInfoByIndex = function() return 4, 10 end
            uiItemGetItemInfoByCoord = function(b, l, c) if l > 0 then return nil end; local it = SIM_BOLSA[c + 1]; if it then return it[1], it[2] end; return nil end
            uiItemUpdate_GetItemInfo = function(oid) if SIM_NIMB[oid] == nil then return nil end; return 'Item' .. oid, 0, 0, SIM_NIMB[oid], 100 end
            uiItemUpdate_CheckUpdateWeaponItem = function(oid) return SIM_NIMB[oid] ~= nil end
            uiItemUpdate_ItemUpdateStart = function(oid)
                local dentro = false
                for _, it in ipairs(SIM_BOLSA) do if it[1] == oid then dentro = true end end
                if not dentro or SIM_ENC then return end
                local _, x, y = WBOT_Posicao()
                SIM_ENC = {oid = oid, ini = WBOT_Agora(), x = x, y = y} end
            local t0 = WBOT_EncTick
            WBOT_EncTick = function()
                local E = SIM_ENC
                if E then
                    local agora = WBOT_Agora()
                    local _, x, y = WBOT_Posicao()
                    if not E.comecou and agora - E.ini >= 0.5 then E.comecou = true; WBOT_EncEvento('CEV_ITEM_UPTATE_WEAPON_BEGIN') end
                    if E.comecou and (math.abs(x - E.x) + math.abs(y - E.y) > 0.3) then SIM_ENC = nil; SIM_CORTE = SIM_CORTE + 1
                    elseif E.comecou and agora - E.ini >= 120 then   -- 2 min e SEM o evento de fim (como no oficial)
                        SIM_ENC = nil; SIM_OK = SIM_OK + 1; SIM_NIMB[E.oid] = SIM_NIMB[E.oid] + 10; SIM_NP = 0
                    end
                end
                return t0()
            end""")
        # 1) pegando quest: o encantar espera
        c.lua("WBOT_LigarDesligar(); WBOT.qProx = {npc = {1, 0, 0, 'Iron Arms Lee', 1}, ate = WBOT_Agora() + 8, falas = 0, proxFalar = WBOT_Agora() + 99, tentou = {}}")
        c.lua("WBOT.enc.forcar, WBOT.enc.forcarIni, WBOT.enc.forcarDesde, WBOT.enc.motivo = true, WBOT_Agora(), WBOT_Agora() - 10, 'energy full'")
        sim.rodar(w, 3)
        r.checa(c.L.eval("SIM_ENC") is None and c.L.eval("SIM_EQ") == 1099, "pegando quest: nao comeca a encantar (arma no corpo)")
        c.lua("WBOT.qProx = nil")
        sim.rodar(w, 150)
        r.checa(int(c.L.eval("SIM_OK")) == 1 and int(c.L.eval("SIM_CORTE")) == 0, "encantou 2 min sem cortar (ok %s, cortes %s)" % (c.L.eval("SIM_OK"), c.L.eval("SIM_CORTE")))
        r.checa(c.L.eval("SIM_EQ") == 1099, "arma de volta ao corpo (%s)" % c.L.eval("SIM_EQ"))
        lg = "\n".join(str(x) for x in c.logs) if hasattr(c, "logs") else ""
        r.checa(not c.L.eval("WBOT.enc.forcar"), "tarefa encerrada (o bot volta ao normal)")
        # 2) prazo da ida ao NPC para enquanto algo segura o bot
        c.lua("WBOT.qProx = {ate = WBOT_Agora() + 5}; WBOT.qPausaT = nil; local t = WBOT_Agora(); for i = 1, 40 do WBOT_QPausarPrazos(t + i * 0.25) end")
        r.checa(c.L.eval("WBOT.qProx.ate - WBOT_Agora()") > 13, "prazo da ida ao NPC parado durante a espera (%.1f s)" % c.L.eval("WBOT.qProx.ate - WBOT_Agora()"))
        c.lua("WBOT.qProx = nil")
        # 3) quest que o bot foi pegar e foi aceita depois = marcada
        c.lua("WBOT.qSel = {}; WBOT.qAceitePend = {[559] = WBOT_Agora() + 600}; WBOT_QAceitaJa = function(id) return id == 559 end; WBOT.qAceiteProx = 0; WBOT_QAceitePendentes(WBOT_Agora())")
        r.checa(c.L.eval("WBOT.qSel[559]") is True, "quest aceita depois do prazo fica marcada")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


import cen_login  # noqa: E402


# v2.200: mock do encantamento como no jogo: o Start prende o item (SIM_PRESO) ate o Stop; item preso nao equipa;
# a energia cai DRENO por s e o fim vem quando acaba; andar no meio corta.
MOCK_ENC_V2200 = """local o = uiGetMyInfo; SIM_NP = NP0; SIM_NPMAX = 118500
    uiGetMyInfo = function(k) if k == 'Np' then return SIM_NP, SIM_NPMAX end; return o(k) end
    EV_EQUIP_PART_MAINTRUMP = 30; SIM_EQ = 1099; SIM_BOLSA = {}; SIM_START = 0; SIM_OK = 0; SIM_TIROU = 0
    SIM_PRESO = {}; SIM_STOPS = 0; SIM_START_D = {}; SIM_NIMB = {[1099] = 10}
    uiItemGetCurEquipItemByPart = function(p) if p == 30 and SIM_EQ then return SIM_EQ, 999 end; return 0 end
    uiItemUnequip = function(p) if SIM_EQ then SIM_TIROU = SIM_TIROU + 1; table.insert(SIM_BOLSA, {SIM_EQ, 999}); SIM_EQ = nil end end
    uiItemEquipItemByPart = function(oid, p) if SIM_PRESO[oid] then return end
        for i, it in ipairs(SIM_BOLSA) do if it[1] == oid then SIM_EQ = oid; table.remove(SIM_BOLSA, i); return end end end
    uiItemGetItemBagCount = function() return 1 end
    uiItemGetItemBagInfoByIndex = function() return 4, 10 end
    uiItemGetItemInfoByCoord = function(b, l, c) if l > 0 then return nil end; local it = SIM_BOLSA[c + 1]; if it then return it[1], it[2] end; return nil end
    uiItemGetItemClassInfoByTableIndex = function(c) return {Type = 1, Icon = 'ic', Name = 'Sword'} end
    uiItemUpdate_GetItemInfo = function(oid) for _, it in ipairs(SIM_BOLSA) do if it[1] == oid then return 'Item' .. oid, 0, 0, SIM_NIMB[oid], 100000 end end; return nil end
    uiItemUpdate_CheckUpdateWeaponItem = function(oid) return SIM_NIMB[oid] ~= nil end
    uiItemUpdate_ItemUpdateStop = function(oid) SIM_STOPS = SIM_STOPS + 1; SIM_PRESO[oid] = nil end
    uiItemUpdate_ItemUpdateStart = function(oid)
        local dentro = false
        for _, it in ipairs(SIM_BOLSA) do if it[1] == oid then dentro = true end end
        if not dentro or SIM_ENC or SIM_NP <= 0 then return end
        local _, x, y = WBOT_Posicao()
        SIM_START = SIM_START + 1; SIM_PRESO[oid] = true
        table.insert(SIM_START_D, WBOT_EncDistSeguido(WBOT_Agora()) or -1)
        SIM_ENC = {oid = oid, ini = WBOT_Agora(), t = WBOT_Agora(), x = x, y = y} end
    local t0 = WBOT_EncTick
    WBOT_EncTick = function()
        local E = SIM_ENC
        if E then
            local agora = WBOT_Agora()
            local _, x, y = WBOT_Posicao()
            if not E.comecou and agora - E.ini >= 0.5 then E.comecou = true; WBOT_EncEvento('CEV_ITEM_UPTATE_WEAPON_BEGIN') end
            if E.comecou then
                SIM_NP = math.max(0, SIM_NP - DRENO * (agora - E.t)); E.t = agora
                if not WBOT.enc.rodando then SIM_ENC = nil
                elseif math.abs(x - E.x) + math.abs(y - E.y) > 0.3 or SIM_NP <= 0 then
                    SIM_ENC = nil; SIM_OK = SIM_OK + 1; SIM_NIMB[E.oid] = SIM_NIMB[E.oid] + 10
                    WBOT_EncEvento('CEV_ITEM_UPTATE_WEAPON_END')
                end
            end
        end
        return t0()
    end"""


def encantar_v2200():
    """v2.200 (pedido do usuario, print: a arma ficava "em uso" e o Blacksmith nao aceitava; o Enhance tirava a arma com
    96 de energia a cada 30 min; o time ia defender quem encanta): (1) Stop no item no fim do encantamento e no botao
    Release items; (2) energia minima vale para todos os gatilhos; (3) seguindo alguem, so encanta a ate 10 dele e,
    ele se afastando, para, equipa e segue; (4) slots fixos do corpo."""
    r = Relatorio("Enhance v2.200: Stop no fim, energia minima, raio do seguido e Release")
    w = sim.Mundo(2200)
    try:
        c = w.add_char("Enc", campos=CAMPOS, hp=90000,
                       cfg={"WBotEnc": "1", "WBotEncAway": "1", "WBotEncPct": "100", "WBotEncOid": "1099", "WBotEncCls": "999"})
        c.carregar()
        c.lua(MOCK_ENC_V2200.replace("NP0", "96").replace("DRENO", "20000") + "; WBOT_ENC_AUSENTE = 3")
        sim.rodar(w, 30)
        r.checa(int(c.L.eval("SIM_TIROU")) == 0 and int(c.L.eval("SIM_START")) == 0,
                "energia 96/118500 (min 100%%): o 'away' nao tira a arma nem encanta (tirou %s, inicios %s)" % (c.L.eval("SIM_TIROU"), c.L.eval("SIM_START")))
        r.checa(c.L.eval("WBOT_GetCfg('WBotEqFix1Oid')") == "1099", "migracao: o slot fixo Weapon = a arma do corpo")
        c.lua("SIM_NP = SIM_NPMAX")
        sim.rodar(w, 40)
        r.checa(int(c.L.eval("SIM_OK")) >= 1, "energia cheia: encantou (%s)" % c.L.eval("SIM_OK"))
        r.checa(c.L.eval("SIM_PRESO[1099]") is None and int(c.L.eval("SIM_STOPS")) >= 1,
                "no fim manda o Stop: a arma nao fica presa (stops %s)" % c.L.eval("SIM_STOPS"))
        r.checa(c.L.eval("SIM_EQ") == 1099, "a arma voltou ao corpo (%s)" % c.L.eval("SIM_EQ"))
        # item preso de antes (versao antiga): o botao Release solta e equipa
        c.lua("SIM_EQ = nil; SIM_BOLSA = {{1099, 999}}; SIM_PRESO[1099] = true; WBOT_EncSoltar()")
        sim.rodar(w, 4)
        r.checa(c.L.eval("SIM_PRESO[1099]") is None and c.L.eval("SIM_EQ") == 1099, "Release items: solta e equipa a arma")
        checa_erros(r, [c])
    finally:
        w.fechar()
    # seguindo alguem: so a ate 10; ele se afasta no meio = Stop, equipa e segue
    w = sim.Mundo(2201)
    try:
        guia = w.add_char("Guia", x=0, y=0, campos=CAMPOS)
        seg = w.add_char("Seg", x=40, y=0, campos=CAMPOS, hp=90000,
                         cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotEnc": "1",
                              "WBotEncCheia": "1", "WBotEncPct": "100", "WBotEncOid": "1099", "WBotEncCls": "999"})
        w.formar_time("Guia", ["Guia", "Seg"])
        guia.carregar()
        seg.carregar()
        seg.lua(MOCK_ENC_V2200.replace("NP0", "118500").replace("DRENO", "1000"))
        seg.lua("WBOT_LigarDesligar()")
        comecou = False
        for _ in range(int(40 / 0.2)):
            w.passo(0.2)
            if seg.L.eval("SIM_ENC ~= nil and WBOT.enc.rodando"):
                comecou = True
                break
        ds = list(seg.L.eval("SIM_START_D").values())
        r.checa(comecou and ds and max(ds) <= WBOT_SEG + 0.5,
                "seguindo: so comeca a ate 10 do seguido (distancias no Start %s)" % [round(d, 1) for d in ds])
        guia.x = -80
        sim.rodar(w, 6)
        r.checa(seg.L.eval("SIM_PRESO[1099]") is None and seg.L.eval("SIM_EQ") == 1099,
                "ele se afastou no meio: Stop e a arma de volta (preso %s, eq %s)" % (seg.L.eval("SIM_PRESO[1099]"), seg.L.eval("SIM_EQ")))
        sim.rodar(w, 25)
        d = math.hypot(seg.x - guia.x, seg.y - guia.y)
        r.checa(d <= 15, "e foi atras dele (dist %.0f)" % d)
        checa_erros(r, [seg, guia])
    finally:
        w.fechar()
    return r
WBOT_SEG = 10


# ===== v2.205: aba Hell Print =====
HELL_ENT = (391.0, 1154.0)          # Fairy Prentice 3324 (WBOT_CAVES[7])
HELL_DENTRO = (7, 138.0, 30.0)


def _hell_mundo(semente):
    w = sim.Mundo(semente)
    w.renascer = 1e9                  # os invocados pelo Hell Print nao renascem
    w.add_item(15507, "Hell Print", 50, contavel=True, mx=99)
    w.itens[15507]["invoca"] = (30002, "Hell Fiend", 120)
    w.add_item(903, "Teleport Stone", 50)
    w.itens[903]["teleporta"] = True
    fp = w.add_npc(3324, "Fairy Prentice", 1, HELL_ENT[0], HELL_ENT[1])
    fp["entrada"] = HELL_DENTRO
    # Gentleman: dois, um perto e um longe (o perto deve ser o escolhido)
    w.add_quest_matar(2955, "Seek for Ghost", 1, "x", 1, 300, 1100, 0, npc_entrega=("Gentleman", 1, 340, 1140))
    w.quests[2955]["repete"] = True
    w.quests[2955]["da_itens"] = [(15507, 3)]
    return w


def _hell_lua(w, c, extra=""):
    gent = w.npcs[-1]
    c.lua(w.lua_bolsa_dados())
    c.lua("SIM_LIGAR_USO(); WBOT_ESTACOES = {}; WBOT_LINHAS = {}; "
          "WBOT_HELL_DADORES_O = {{%d, 'Gentleman', 1, %d, %d}, {%d, 'Gentleman', 1, -900, -900}}; "
          "WBOT_HELL_DADORES_N = WBOT_HELL_DADORES_O; " % (gent["tipo"], gent["x"], gent["y"], gent["tipo"]) + extra)


def _hell_contas(w, nomes, on=()):
    with open(os.path.join(w.dir, "wbot_contas.txt"), "w") as f:
        f.write("".join(n + "\n" for n in nomes))
    with open(os.path.join(w.dir, "wbot_contas_senha.txt"), "w") as f:
        f.write("".join(n + "\n" for n in nomes))
    with open(os.path.join(w.dir, "wbot_contas_on.txt"), "w") as f:
        f.write("".join(n + "\n" for n in on))


class _HellBat:
    """O WBOT.bat do teste: le wbot_abrir.txt, abre um personagem por conta (papel pela ficha) e fecha a pedido."""

    def __init__(self, w):
        self.w, self.visto, self.apps, self.abertas, self.fechadas = w, None, {}, [], []

    def passo(self):
        w = self.w
        arq = os.path.join(w.dir, "wbot_abrir.txt")
        if os.path.exists(arq):
            p = [x for x in open(arq).read().strip().split("\t") if x]
            if p and p[0] != self.visto:
                self.visto = p[0]
                papel = next((x[1:] for x in p[1:] if x.startswith("#")), None)
                for conta in [x for x in p[1:] if x[0] not in "#@"]:
                    k = len(self.apps) + 1
                    a = w.add_char("App%d" % k, cena=1, x=360.0, y=1120.0, campos=CAMPOS)
                    a.carregar()
                    _hell_lua(w, a, "WCONTA = {ficha = 'F%d'}; SIM_FECHAR = nil; "
                                    "function WCONTA_Pedir(c, m) if c == 'fechar' then SIM_FECHAR = m end end" % k)
                    with open(os.path.join(w.dir, "wbot_papel_F%d.txt" % k), "w") as f:
                        f.write("%s\t%s\n" % (papel, conta))
                    self.apps[conta] = a
                    self.abertas.append((round(w.t, 1), conta))
        on = []
        for conta, a in list(self.apps.items()):
            if a.nome not in w.chars:
                continue
            if a.L.eval("SIM_FECHAR") is not None:
                if a.time:
                    a.L.execute("uiSendTestEvent('WBOTL')")
                for o in w.chars.values():          # fecha o client: some do mundo (e do time)
                    if o.time and a.nome in o.time:
                        o.time = [x for x in o.time if x != a.nome]
                        if len(o.time) < 2:
                            o.time = o.lider = None
                del w.chars[a.nome]
                self.fechadas.append((round(w.t, 1), conta, a.L.eval("SIM_FECHAR")))
            else:
                on.append(conta)
        with open(os.path.join(w.dir, "wbot_contas_on.txt"), "w") as f:
            f.write("".join(n + "\n" for n in on))


def _hell_rodar(w, bat, segundos, cada=None):
    for _ in range(int(segundos / 0.2)):
        w.passo(0.2)
        bat.passo()
        if cada:
            cada()


def hell_print_damage_apps():
    """v2.205: Damage entra na Tide Cave, chama 5 contas (no maximo 4 de uma vez), cada app pega a 2955 no Gentleman
    mais perto, espera o convite, entra, usa os Hell Prints, o Damage mata os Hell Fiend; a app so sai do time quando
    outra ja entrou (o time nunca fica so com o Damage enquanto ha conta por vir) e fecha o client."""
    r = Relatorio("Hell Print: Damage + apps (time nunca vazio)")
    w = _hell_mundo(2205)
    try:
        contas = ["conta%d" % i for i in range(1, 6)]
        _hell_contas(w, contas)
        d = w.add_char("Damage", cena=1, x=370.0, y=1130.0, campos=dict(CAMPOS, ebSkills="1"), dano=200,
                       cfg={"WBotHlDano": "1", "WBotHlContas": ",".join(contas), "WBotHlPick": "2"})
        d.carregar()
        _hell_lua(w, d)
        d.lua("WBOT_LigarDesligar()")
        bat = _HellBat(w)
        sozinho = {"t": 0.0, "max": 0.0}
        maxapps = [0]

        teve = [False]

        def cada():
            ativas = [a for a in bat.apps.values() if a.nome in w.chars]
            maxapps[0] = max(maxapps[0], len(ativas))
            if d.time:
                teve[0] = True
            if d.cena == 7 and teve[0] and not d.time and len(w.invocados) < 15:   # ainda falta app usar os itens
                sozinho["t"] += 0.2
                sozinho["max"] = max(sozinho["max"], sozinho["t"])
            else:
                sozinho["t"] = 0.0
        _hell_rodar(w, bat, 600, cada)
        r.checa(d.cena == 7, "Damage entrou na Tide Cave")
        r.checa(len(bat.abertas) == 5, "abriu as 5 contas (%s)" % bat.abertas)
        r.checa(maxapps[0] <= 4, "no maximo 4 apps de uma vez (%d)" % maxapps[0])
        r.checa(len(w.invocados) == 15, "15 Hell Prints usados (%d)" % len(w.invocados))
        vivos = [m for m in w.mobs.values() if m.vivo and m.tipo == 30002]
        r.checa(not vivos, "o Damage matou os Hell Fiend (%d vivos)" % len(vivos))
        r.checa(len(bat.fechadas) == 5 and all(f[2] and "fim" in f[2] for f in bat.fechadas), "as 5 apps sairam e fecharam (%s)" % bat.fechadas)
        r.checa(sozinho["max"] < 1, "o time nunca ficou so com o Damage com conta por vir (%.1f s)" % sozinho["max"])
        r.checa(d.L.eval("WBOT.ligado") is not True, "Damage para quando todas terminaram")
        gent = w.npcs[-1]
        r.checa(all(any(q == 2955 for _t, q in a.aceitas) for a in bat.apps.values()), "cada app pegou a 2955 no Gentleman perto")
        r.checa(w.convites and all(c[1] == "Damage" for c in w.convites), "so o Damage convida")
        checa_erros(r, [d] + list(bat.apps.values()))
    finally:
        w.fechar()
    return r


def hell_print_stele_e_pedra():
    """v2.205: com 'Teleport Stone' marcada: sem Return Spot vai ao Teleport Stele e clica 'Set Return Spot'; com ele
    marcado e longe de Green Scarp, para, desce da montaria, usa a pedra e depois entra na cave."""
    r = Relatorio("Hell Print: Teleport Stele e Teleport Stone")
    w = _hell_mundo(2206)
    sim.ITEM_DESTINO[903] = (1, 401.0, 1100.0)
    try:
        st = w.add_npc(4373, "Teleport Stele", 1, 401.0, 1096.0)
        st["sethome"] = True
        _hell_contas(w, [])
        d = w.add_char("Dano1", cena=1, x=420.0, y=1080.0, campos=CAMPOS, cfg={"WBotHlDano": "1", "WBotHlStele": "1"})
        d.carregar()
        _hell_lua(w, d)
        d.dar_item(903)
        d.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 60)
        r.checa(w.sethome and w.sethome[0][1] == "Dano1", "marcou o Return Spot no Teleport Stele (%s)" % w.sethome)
        r.checa(d.L.eval("WBOT_GetCfg('WBotHlHome')") == "1", "guardou o Return Spot")
        r.checa(d.cena == 7, "depois entrou na Tide Cave")
        # longe, montado, com a pedra: usa e chega
        e = w.add_char("Dano2", cena=1, x=-500.0, y=-500.0, campos=CAMPOS,
                       cfg=dict(CFG_MONTA, WBotHlDano="1", WBotHlStele="1", WBotHlHome="1"))
        e.carregar()
        _hell_lua(w, e)
        e.dar_item(903)
        e.montado = True
        e.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 25)
        r.checa(any(cl == 903 for _t, cl in e.usos), "usou a Teleport Stone")
        r.checa(w.itens_cortados == 0, "nenhum uso cortado (desceu e parou antes)")
        r.checa(e.cena == 7 or (e.cena == 1 and abs(e.x - 401) < 60), "foi parar em Green Scarp (%s %.0f,%.0f)" % (e.cena, e.x, e.y))
        r.checa(e.L.eval("tonumber(WBOT_GetCfg('WBotHlPedraT'))") is not None, "guardou a hora (recarga de 1 h)")
        checa_erros(r, [d, e])
    finally:
        sim.ITEM_DESTINO.pop(903, None)
        w.fechar()
    return r


def hell_print_coletar():
    """v2.205: Coletar em grupos de 2: cada conta pega e entrega a 2955 e fecha; o grupo seguinte so depois."""
    r = Relatorio("Hell Print: Coletar em grupos de 2")
    w = _hell_mundo(2207)
    try:
        contas = ["c%d" % i for i in range(1, 6)]
        _hell_contas(w, contas)
        o = w.add_char("Org", cena=1, x=0.0, y=0.0, campos=CAMPOS,
                       cfg={"WBotHlColeta": "1", "WBotHlGrupo": "2", "WBotHlContas": ",".join(contas)})
        o.carregar()
        _hell_lua(w, o)
        o.lua("WBOT_HellColetaClique()")
        bat = _HellBat(w)
        maxon = [0]

        def cada():
            maxon[0] = max(maxon[0], len([a for a in bat.apps.values() if a.nome in w.chars]))
        _hell_rodar(w, bat, 400, cada)
        r.checa(len(bat.abertas) == 5, "abriu as 5 contas (%s)" % bat.abertas)
        r.checa(maxon[0] <= 2, "no maximo 2 de uma vez (%d)" % maxon[0])
        r.checa(len(bat.fechadas) == 5 and all(f[2] and "coletado" in f[2] for f in bat.fechadas), "todas coletaram e fecharam (%s)" % bat.fechadas)
        r.checa(o.L.eval("WBOT.hellCol == nil"), "o Coletar terminou")
        checa_erros(r, [o] + list(bat.apps.values()))
    finally:
        w.fechar()
    return r


def follow_hh_trilha_e_defesa():
    """v2.206 (usuario, Happiness Hall: "ninguem mandou atacar os mobs; refaca as rotas de forma que nao se percam no
    follow"): log da Char20: (1) "defending X (nearest enemy)" com o inimigo desconhecido dava TAB no mob parado mais perto;
    (2) um "travado" falso (curando, sem pedir para andar) ligou a rota desenhada, que dava a volta pelo sul, e ela ficou
    18 min pedindo o ultimo ponto. Cave com pedra entre o seguidor e o seguido, rota desenhada pelo lado errado. O
    seguidor fica para tras (curando) e tem de alcancar pela trilha do seguido, sem ir para a rota do sul; com o seguido
    apanhando sem revidar, nao ataca os mobs parados; quando ele revida, ataca o mesmo mob."""
    r = Relatorio("Follow: trilha do seguido na cave e defesa sem puxar mob (HH)")
    w = sim.Mundo(206)
    try:
        w.paredes = [((10, -30), (10, 5))]
        guia = w.add_char("Guia", x=0, y=0, campos=CAMPOS, hp=10 ** 6)
        seg = w.add_char("Seguidor", x=-2, y=0, campos=CAMPOS, hp=10 ** 6,
                         cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"})
        w.formar_time("Guia", ["Guia", "Seguidor"])
        pts = [(-2, 0), (-2, -20), (-2, -40), (10, -40), (25, -40), (25, -20), (25, -5)]
        rota = "{" + ",".join("{%d,%d,0,5}" % p for p in pts) + "}"
        for c in (guia, seg):
            c.carregar()
            c.lua("WBOT_CAVE_ROTA[1] = %s; if WBOT_CAVE_ACAO then WBOT_CAVE_ACAO[1] = nil end" % rota)
        seg.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 2)
        for dest in [(0, 10), (20, 10), (25, -5)]:
            guia.destino = (1, dest[0], dest[1])
            for _ in range(int(15 / 0.2)):
                w.passo(0.2)
                if guia.destino is None:
                    break
        sim.rodar(w, 1)
        # ficou para tras (curando): volta ao comeco; a reta ate ele bate na pedra
        seg.x, seg.y, seg.destino = -2, 0, None
        n0 = len(seg.amostras)
        chegou = None
        for _ in range(int(30 / 0.2)):
            w.passo(0.2)
            if chegou is None and math.hypot(guia.x - seg.x, guia.y - seg.y) <= 8:
                chegou = w.t
        miny = min(a[2] for a in seg.amostras[n0:])
        r.checa(chegou is not None, "alcancou o seguido pela trilha dele (t=%s)" % ("%.1f" % chegou if chegou else "nunca"))
        r.checa(miny >= -12, "nao foi pela rota do sul (y minimo %.1f)" % miny)
        # mobs parados em volta; um mob bate no seguido, que so revida depois de 6 s
        parados = [w.add_mob(8991, "Grey Wolf", 1, guia.x + dx, guia.y + dy, hp=900, dano=0) for dx, dy in [(4, 3), (-3, 4), (5, -2)]]
        sim.rodar(w, 3)
        m = w.add_mob(8992, "Red Wolf", 1, guia.x + 2, guia.y + 1, hp=1500, dano=10)
        m.aggro = "Guia"
        sim.rodar(w, 3)
        r.checa(all(p.dano_de.get("Seguidor", 0) == 0 for p in parados) and m.dano_de.get("Seguidor", 0) == 0,
                "seguido apanhando sem revidar (3 s): nao puxou mob nenhum")
        guia.alvo = m.id
        for _ in range(int(25 / 0.2)):
            if m.vivo:
                guia.atacar()
            w.passo(0.2)
        r.checa(m.dano_de.get("Seguidor", 0) > 0, "seguido revidou: atacou o mesmo mob (dano %s)" % m.dano_de)
        r.checa(all(p.dano_de.get("Seguidor", 0) == 0 for p in parados),
                "nenhum mob parado foi atacado (%s)" % [p.dano_de for p in parados])
        checa_erros(r, [seg])
    finally:
        w.fechar()
    return r

def volta_sem_lutar():
    """v2.228 (relato do usuario: quem morre nasce longe, desce da montaria e luta com os mobs fortes do caminho; com mais de
    um, todos ficam lutando la enquanto o tank morre): voltando depois de morrer nao luta nem defende quem tambem volta;
    com a caixa desmarcada, como antes. Vale no Follow e na caca normal; perto do time volta a lutar."""
    r = Relatorio("Morreu: volta ao time sem lutar no caminho")
    for modo in ("follow", "follow desligada", "caca"):
        w = sim.Mundo(2280)
        try:
            w.renascer = 9999
            cfg = {"WBotRev": "1", "WBotCorre": "0" if modo == "follow desligada" else "1"}
            if modo != "caca":
                cfg.update({"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"})
            guia = w.add_char("Tank", x=150, y=0, campos=CAMPOS, hp=10 ** 6, dano=1)
            segs = [w.add_char(n, x=148, y=k * 2, campos=CAMPOS, cfg=dict(cfg), hp=6000, dano=20) for k, n in enumerate(("SegA", "SegB"))]
            if modo != "caca":
                w.formar_time("Tank", ["Tank", "SegA", "SegB"])
            for k, c in enumerate(segs):
                c.renasce = (-60, k * 2)
            for c in [guia] + segs:
                c.carregar()
            for c in segs:
                c.lua("WBOT_LigarDesligar()")
            sim.rodar(w, 3)
            boss = w.add_mob(9901, "Boss Wolf", 1, 152, 2, hp=10 ** 6, dano=5)
            boss.aggro = "Tank"
            guia.alvo = boss.id
            estrada = [w.add_mob(9902, "Road Tiger", 1, x, y, hp=10 ** 5, dano=60, agressivo=9, vel=5) for x in (0, 30, 60) for y in (-2, 3)]
            for c in segs:
                c.hp, c.morto, c.destino, c.montado = 0, True, None, False
            bate0, chegou, t0 = {c.nome: 0 for c in segs}, {}, w.t
            for _ in range(int(110 / 0.2)):
                guia.atacar()
                w.passo(0.2)
                for c in segs:
                    if c.nome not in chegou and not c.morto and w.t - t0 > 3 and abs(c.x - 150) <= 14:
                        chegou[c.nome] = w.t - t0
                        bate0[c.nome] = sum(m.dano_de.get(c.nome, 0) for m in estrada)
            luta = sum(m.dano_de.get(c.nome, 0) for m in estrada for c in segs)
            if modo == "follow desligada":
                r.checa(luta > 0, "%s: luta no caminho como antes (dano %d, chegaram %s)" % (modo, luta, chegou))
            else:
                r.checa(len(chegou) == 2, "%s: os dois chegaram (%s) em %s" % (modo, chegou, [(int(c.x), c.morto) for c in segs]))
                r.checa(all(v == 0 for v in bate0.values()), "%s: nao bateu em ninguem no caminho (%s)" % (modo, bate0))
                r.checa(all(c.L.eval("WBOT.corre == nil") is True for c in segs), "%s: a volta acabou" % modo)
                log = open(os.path.join(w.dir, "wbot_follow_SegA.txt"), encoding="latin-1").read()
                r.checa("RUN back: from" in log and "Running back, not fighting" in log, "%s: status e log dizem o que faz" % modo)
            if modo == "follow":
                tot = {c.nome: boss.dano_de.get(c.nome, 0) + sum(m.dano_de.get(c.nome, 0) for m in estrada) for c in segs}
                r.checa(all(v > 0 for v in tot.values()), "follow: perto do time voltou a lutar (%s)" % tot)
                r.checa(segs[0].L.eval("(function() WBOT.corre = {vezes = 0}; local a = WBOT_CorreMeta(WBOT_Agora()); WBOT.corre = {vezes = 1}; "
                                       "local b = WBOT_CorreMeta(WBOT_Agora()); WBOT.corre = nil; return a == 60 and b == nil end)()") is True,
                        "time em luta: sai do descanso com 60%; morreu de novo na volta: descanso completo")
            checa_erros(r, segs)
        finally:
            w.fechar()
    return r


def fight_back_opcoes():
    """v2.228: "Fight back outside" / "in caves": marcada (padrao, mesmo com o WBotCvAtac=0 antigo) para e luta no caminho;
    desmarcada segue andando e o status avisa; no ponto de caca luta normalmente. Fora de cave = volta ao ponto (Start)."""
    r = Relatorio("Fight back dentro e fora de cave")
    for onde in ("cave", "fora"):
        for liga in (None, "0"):
            w = sim.Mundo(2281)
            try:
                w.renascer = 9999
                cfg = {"WBotCvAtac": "0"}
                if liga is not None:
                    cfg["WBotFbCave" if onde == "cave" else "WBotFbFora"] = liga
                c = w.add_char("Tank", x=0, y=0, campos=CAMPOS, cfg=cfg, hp=20000, dano=60)
                if onde == "cave":
                    c.cena = 2
                c.carregar()
                chega = w.add_mob(9911, "Cave Snake", c.cena, 3, 1, hp=1500, dano=30, vel=6)
                chega.aggro = "Tank"
                if onde == "cave":
                    alvo = w.add_mob(9912, "Point Snake", 2, 51, 1, hp=600, dano=5)
                    c.lua("WBOT_CAVE_ROTA[2] = {{0,0,0,5},{50,0,1,5}}; WBOT_CAVE_ACAO[2] = nil; WBOT_CAVE_SECOES[2] = nil; WBOT_LigarDesligar(); "
                          "WBOT.caveRun = {cena = 2, modo = 'S', nome = 'Teste', voltas = 0, dentro = false}")
                else:
                    alvo = None
                    c.lua("WBOT_LigarDesligar(); WBOT.ini = {1, 80, 0}")
                x_luta, avisou = None, False
                for _ in range(int(60 / 0.2)):
                    w.passo(0.2)
                    if x_luta is None and chega.dano_de.get("Tank", 0) > 0:
                        x_luta = c.x
                    if "Fight back is off" in str(c.L.eval("SIM_WIDGET('lbEstado')._texto")):
                        avisou = True
                meio = 38 if onde == "cave" else 60
                nome = "%s, %s" % (onde, "desmarcada" if liga == "0" else "marcada (padrao)")
                if liga == "0":
                    r.checa(x_luta is None or x_luta > meio, "%s: nao parou no caminho (lutou em x=%s)" % (nome, x_luta))
                    r.checa(avisou, "%s: o status avisa" % nome)
                    r.checa(not chega.vivo, "%s: no ponto lutou" % nome)
                else:
                    r.checa(x_luta is not None and x_luta < meio, "%s: parou e lutou no caminho (x=%s)" % (nome, x_luta))
                if alvo:
                    r.checa(not alvo.vivo, "%s: chegou ao ponto e matou o mob de la" % nome)
                checa_erros(r, [c])
            finally:
                w.fechar()
    return r


def token_antes_do_charm():
    """v2.228 (pedido do usuario): Guild Token antes do Return Charm em todo modo; vale o item que esta na tecla (Char11 com
    as teclas trocadas) e, com o Token em recarga ou fora da barra e da bolsa, o Charm."""
    r = Relatorio("Guild Token antes do Return Charm")
    w = sim.Mundo(2282)
    try:
        cfg = {"WBotFollowCharmOn": "1", "WBotFollowTokenOn": "1"}
        c = w.add_char("Trocado", x=-900, y=-1100, campos=dict(CAMPOS, ebFollowCharm="K", ebFollowToken="J"), cfg=cfg)
        c.carregar()
        c.lua("SC = function(ce) local r = '' for _, i in ipairs(WBOT_FollowScItens(ce or 1)) do local it = WBOT_FOLLOW_SC_ITENS[i]; "
              "r = r .. it[5] .. '=' .. tostring(WBOT_FollowScTecla(it)) .. ';' end return r end")
        T, C = "Guild Token=K;", "Stone City Return Charm=J;"
        r.checa(c.L.eval("SC()") == T + C, "teclas trocadas: usa o item certo, Token primeiro (%s)" % c.L.eval("SC()"))
        r.checa(c.L.eval("SC(2)") == T, "dentro de cave: so o Token (%s)" % c.L.eval("SC(2)"))
        c.lua("SIM_MASK = uiItemGetBagItemMaskValueByObjectId; uiItemGetBagItemMaskValueByObjectId = function(o) if o == 12 then return 0.5 end return 0 end")
        r.checa(c.L.eval("SC()") == C, "Token em recarga: Charm (%s)" % c.L.eval("SC()"))
        c.lua("uiItemGetBagItemMaskValueByObjectId = SIM_MASK; WBOT_SetCfg('WBotFollowTokenOn', '0')")
        r.checa(c.L.eval("SC()") == C, "caixa do Token desmarcada: so o Charm (%s)" % c.L.eval("SC()"))
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def luta_rapida_e_loot_depois():
    """v2.228 (usuario: "o lider estava matando sozinho praticamente a cave toda, os players demoram para atacar"): o tick
    roda rapido so na luta/Follow (parado: 1 por segundo, como antes); quem segue bate no alvo do tank logo; corpo no
    meio da luta fica para depois e e aberto quando a briga acaba."""
    r = Relatorio("Luta: tick rapido, seguidor junto com o tank e corpo depois da briga")
    w = sim.Mundo(2283)
    try:
        w.renascer = 9999
        c = w.add_char("Solo", x=0, y=0, campos=CAMPOS)
        c.carregar()
        c.lua("SIM_N = 0; local p = WBOT_Pocoes; WBOT_Pocoes = function(a) SIM_N = SIM_N + 1; return p(a) end; WBOT_LigarDesligar()")
        sim.rodar(w, 10)
        parado = c.L.eval("SIM_N")
        m = w.add_mob(9921, "Tough Wolf", 1, 3, 0, hp=10 ** 5, dano=1)
        m.aggro = "Solo"
        sim.rodar(w, 3)
        c.lua("SIM_N = 0")
        sim.rodar(w, 10)
        luta = c.L.eval("SIM_N")
        r.checa(parado <= 30 and luta >= 80, "tick por 10 s (2 conferencias cada): parado %s, na luta %s" % (parado, luta))
        checa_erros(r, [c])
    finally:
        w.fechar()
    w = sim.Mundo(2284)
    try:
        w.renascer = 9999
        tank = w.add_char("Tank", x=0, y=0, campos=CAMPOS, hp=10 ** 5, dano=40)
        seg = w.add_char("Seguidor", x=3, y=0, campos=CAMPOS, hp=10 ** 5, dano=40,
                         cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotLoot": "1"})
        w.formar_time("Tank", ["Tank", "Seguidor"])
        for x in (tank, seg):
            x.carregar()
        seg.lua("""
EV_NPC_BODY_DROP_TYPE_GOLD = 1
SIM_V = {}
local f = uiSendTestEvent
function uiSendTestEvent(e) if string.find(e, '^WBOTV') then table.insert(SIM_V, e) else f(e) end end
function uiLootBody_GetViewItemInfo(id) return 1, {{Id = id, Type = 1}} end
function uiLootBody_LootOne(id, d) end
WBOT_LootCarregar()
WBOT_LigarDesligar()
""")
        tank.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 3)
        a = w.add_mob(9922, "Wolf A", 1, 1, 1, hp=1200, dano=4)
        b = w.add_mob(9923, "Wolf B", 1, 1, -1, hp=2500, dano=4)
        a.aggro = b.aggro = "Tank"
        t_tank = t_seg = morreu_a = None
        aberto_na_luta, atras = 0, []
        for _ in range(int(120 / 0.2)):
            w.passo(0.2)
            dt = a.dano_de.get("Tank", 0) + b.dano_de.get("Tank", 0)
            ds = a.dano_de.get("Seguidor", 0) + b.dano_de.get("Seguidor", 0)
            if t_tank is None and dt:
                t_tank = w.t
            if t_seg is None and ds:
                t_seg = w.t
            if (a.vivo or b.vivo) and seg.L.eval("table.getn(SIM_V)"):
                aberto_na_luta += 1
            if not a.vivo and not b.vivo:
                break
        sim.rodar(w, 8)
        r.checa(t_tank is not None and t_seg is not None and t_seg - t_tank <= 1.5,
                "seguidor bateu %.1f s depois do tank" % ((t_seg or 999) - (t_tank or 0)))
        r.checa(aberto_na_luta == 0, "nenhum corpo aberto no meio da luta (%d)" % aberto_na_luta)
        v = seg.L.eval("table.concat(SIM_V, ',')")
        r.checa(str(a.id) in v and str(b.id) in v, "depois da briga abriu os dois corpos (%s)" % v)
        checa_erros(r, [tank, seg])
    finally:
        w.fechar()
    return r


def _hh_rota(modo, bosses=None, direta=True):
    """uma volta sozinho na Happiness Hall (bloqueio e spawns reais): (s ate sair ou None, mortes na ordem, batidas, char)"""
    w = sim.Mundo(2290)
    try:
        w.renascer, w.escala_mob = 9999, 22
        mobs = [w.add_mob(t, HH_NOME[t], 3, x, y, hp=300, dano=2, agressivo=0) for t, ps in HH_SPAWN.items() for x, y in ps]
        w.add_npc(417, "Servant Child", 3, 530, 121)["saida"] = (1, -343, -287)
        w.add_npc(279, "Elite Axe Monk Soldier ", 3, 55, 30)["saida"] = (1, -343, -287)
        c = w.add_char("Solo", x=55, y=34, campos=CAMPOS, cfg={"WBotCaveRun": modo, "WBotBoss3": bosses or ""}, hp=10 ** 5)
        c.cena, c.vel = 3, 14
        c.carregar()
        w.grade = grade_da_cave(c.L, 3)
        if not direta:
            c.lua("WBOT_CAVE_BOSSES[3].direta = nil")
        c.lua("WBOT_LigarDesligar()")
        t0, mortes, vistos = w.t, [], set()
        while w.t - t0 < 1100 and c.cena == 3:
            w.passo(0.2)
            for m in mobs:
                if not m.vivo and m.id not in vistos:
                    vistos.add(m.id)
                    mortes.append(m.tipo)
        fim = w.t - t0 if c.cena != 3 else None
        return fim, mortes, w.batidas, (c.erros if hasattr(c, "erros") else []), str(c.L.eval("SIM_WIDGET('lbEstado')._texto")), (round(c.x), round(c.y))
    finally:
        w.fechar()


def hh_rotas_astar():
    """v2.229 (pedido do usuario: "refaca a rota toda de HH com o mesmo esquema de SC"): Full cave, speed run pelo A*."""
    r = Relatorio("Happiness Hall: Full cave e speed run pelo A*")
    BOSS = [260, 263, 280, 262, 264]
    for modo, quer in (("3Q", BOSS), ("3S", [262, 264])):
        fim, mortes, bat, _, st, pos = _hh_rota(modo)
        antes = _hh_rota(modo, direta=False)
        r.checa(fim is not None, "%s: saiu em %s s, %d mortes, %d batidas (rota antiga: %s s, %d mortes, %d batidas) %s %s" % (
            modo, fim and round(fim), len(mortes), bat, antes[0] and round(antes[0]), len(antes[1]), antes[2], "" if fim else st, "" if fim else pos))
        r.checa([t for t in mortes if t in quer] == quer, "%s: bosses na ordem (%s)" % (modo, [HH_NOME[t] for t in mortes if t in BOSS]))
    return r


def hh_bosses_escolhidos():
    """v2.229: Happiness Hall: caixas com o nome dos bosses, como na Snake Cave."""
    r = Relatorio("Happiness Hall: so os bosses marcados")
    BOSS = [260, 263, 280, 262, 264]
    w = sim.Mundo(2291)
    try:
        c = w.add_char("Escolha", campos=CAMPOS)
        c.carregar()
        c.lua("WBOT.cvSel = 3; WBOT_CRDesenhar()")
        nomes = [c.L.eval("SIM_WIDGET('lbCvB%d')._texto" % i) for i in range(1, 6)]
        r.checa(nomes == [HH_NOME[t] for t in BOSS], "nomes: %s" % nomes)
        ops = [c.L.eval("SIM_WIDGET('lbCvOp%d')._texto" % i) for i in range(1, 4)]
        r.checa(ops == ["Speed run (assistants + last)", "Full cave", "Guild quests (kill list)"], "modos: %s" % ops)
        c.lua("WBOT_CvBoss({getChecked = function() return true end}, 5)")
        r.checa(c.L.eval("WBOT_GetCfg('WBotCaveRun') .. WBOT_GetCfg('WBotBoss3')") == "3B00001", "marcar o Purple Moon escolhe o modo")
        c.lua("WBOT.cvSel = 2; WBOT_CRDesenhar()")
        r.checa(not c.L.eval("SIM_WIDGET('cbCvB5')._visivel"), "a 5a caixa some na Snake Cave")
        checa_erros(r, [c])
    finally:
        w.fechar()
    for sel in ("00001", "10100", "11111"):
        fim, mortes, bat, _, st, pos = _hh_rota("3B", sel)
        quer = [t for t, s in zip(BOSS, sel) if s == "1"]
        r.checa([t for t in mortes if t in BOSS] == quer, "%s: matou os marcados, na ordem (%s)" % (sel, [HH_NOME[t] for t in mortes if t in BOSS]))
        r.checa(fim is not None and bat <= 60, "%s: saiu em %s s, %d mortes, %d batidas %s %s" % (sel, fim and round(fim), len(mortes), bat, st, pos))
    return r


def _rep_mundo(seed, dia=3):
    w = _guilda_mundo(seed, dia=dia)
    w.add_quest_matar(456, "Clean Up Snake Cave", 146, "Elite Jungle King Boa", 2, 462, -207, 2, ("Reputation Merchant", 1, 279, -134))
    w.npcs[-1]["tipo"] = 406
    w.quests[456]["repete"] = True
    return w


def guilda_e_reputacao():
    """v2.229 (pedido do usuario): "de bonus da de pegar a reputation, fica a criterio do player" + "Hunt point after cave":
    faz todas as vezes possiveis e volta ao ponto."""
    r = Relatorio("Guilda + reputation + Hunt point after cave")
    w = _rep_mundo(2292, dia=2)
    try:
        cfg = {"WBotCaveRun": "2G", "WBotGqPega": "1", "WBotGqRepu": "1", "WBotGqRep": "1", "WBotCavePonto": "1", "WBotQPonto": "1,100,-300"}
        g = _guilda_char(w, "Guia", cfg, x=220.0, y=-480.0)
        a = _guilda_char(w, "SegA", {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}, x=215.0, y=-480.0)
        w.formar_time("Guia", ["Guia", "SegA"])
        _guilda_boas(w)
        lobo = w.add_mob(9931, "Hunt Wolf", 1, 104, -300, hp=300, dano=2)
        for c in (g, a):
            c.lua("WBOT_LigarDesligar()")
        ant, voltas, com = 1, 0, []
        while w.t < 1200 and lobo.vivo:
            w.passo(0.2)
            if g.cena == 2 and ant != 2:
                voltas += 1
                com.append([sorted(c.quests) for c in (g, a)])
                _guilda_boas(w)
            ant = g.cena
        for c in (g, a):
            fez = [q for _, q in c.entregues]
            r.checa(fez.count(476) == 2 and fez.count(456) == 2, "%s entregou as duas, 2 vezes (%s)" % (c.nome, c.entregues))
        r.checa(voltas == 2 and all(q == [456, 476] for v in com for q in v), "entrou sempre com as duas quests (%s)" % com)
        st = str(g.L.eval("SIM_WIDGET('lbEstado')._texto"))
        r.checa(not lobo.vivo and g.L.eval("WBOT.ligado and WBOT.caveRun == nil") and math.hypot(g.x - 100, g.y + 300) < 45,
                "acabou o limite: foi ao hunt point e caca la em %d s (%.0f,%.0f) %s" % (w.t, g.x, g.y, st))
        r.checa(g.L.eval("WBOT_GetCfg('WBotCaveFeita')") == "1", "marcou a cave como feita")
        checa_erros(r, [g, a])
    finally:
        w.fechar()
    for caso in ("so reputation", "sem reputation"):
        w = _rep_mundo(2293)
        try:
            so = caso == "so reputation"
            c = _guilda_char(w, "Char30", {"WBotCaveRun": "2G", "WBotGqPega": "0" if so else "1", "WBotGqRepu": "1" if so else "0"}, x=220.0, y=-480.0)
            _guilda_boas(w)
            c.lua("WBOT_LigarDesligar()")
            while w.t < 400 and c.L.eval("WBOT.ligado"):
                w.passo(0.2)
            r.checa([q for _, q in c.entregues] == ([456] if so else [476]), "%s: %s" % (caso, c.entregues))
            st = str(c.L.eval("SIM_WIDGET('lbEstado')._texto"))
            r.checa(not c.L.eval("WBOT.ligado") and "delivered" in st, "%s: parou: %s" % (caso, st))
            checa_erros(r, [c])
        finally:
            w.fechar()
    return r


def cave_hunt_point():
    """v2.229: Hunt point after cave nos outros modos: full = 1 volta; com Reset cave = ate o servidor recusar a entrada;
    -wbotr no ponto = continua no ponto; Start na mao = faz a cave de novo; sem ponto gravado = avisa e para."""
    r = Relatorio("Hunt point after cave: full, reset, -wbotr e sem ponto")
    for caso in ("full", "reset", "sem ponto"):
        w = _guilda_mundo(2294)
        try:
            ent = [n for n in w.npcs if n.get("entrada")][0]
            if caso == "reset":
                ent["limite"] = 2
            cfg = {"WBotCaveRun": "2F", "WBotCavePonto": "1", "WBotCaveReset": "1" if caso == "reset" else "0"}
            if caso != "sem ponto":
                cfg["WBotQPonto"] = "1,-60,-300"
            c = _guilda_char(w, "Char30", cfg, x=-160.0, y=-200.0)
            c.lua("WBOT_CAVE_ROTA[2] = {{472, -207, 0, 5}, {462, -207, 1, 5}}; WBOT_CAVE_ACAO[2] = {}; WBOT_CAVE_SECOES[2] = nil")
            _guilda_boas(w)
            lobo = w.add_mob(9931, "Hunt Wolf", 1, -56, -300, hp=300, dano=2)
            c.lua("WBOT_LigarDesligar()")
            ant, voltas = 1, 0
            while w.t < 500 and lobo.vivo and c.L.eval("WBOT.ligado"):
                w.passo(0.2)
                if c.cena == 2 and ant != 2:
                    voltas += 1
                ant = c.cena
            st = str(c.L.eval("SIM_WIDGET('lbEstado')._texto"))
            if caso == "sem ponto":
                r.checa(voltas == 1 and not c.L.eval("WBOT.ligado") and "Cave done" in st, "sem ponto: parou (%s)" % st)
            else:
                r.checa(voltas == (1 if caso == "full" else 2) and not lobo.vivo and c.L.eval("WBOT.ligado"),
                        "%s: %d volta(s), cacando no ponto em %d s (%.0f,%.0f; recusas %s) %s" % (caso, voltas, w.t, c.x, c.y, ent.get("recusas"), st))
            if caso == "full":
                c.lua("WBOT.ligado = false; WBOT.religando = true; WBOT_LigarDesligar(); WBOT.religando = nil")
                r.checa(c.L.eval("WBOT.caveRun == nil and WBOT.huntIr ~= nil"), "-wbotr: continua no ponto")
                c.lua("WBOT_LigarDesligar(); WBOT_LigarDesligar()")
                r.checa(c.L.eval("WBOT.caveRun ~= nil and WBOT.huntIr == nil"), "Start na mao: cave de novo")
            checa_erros(r, [c])
        finally:
            w.fechar()
    return r


def guilda_sai_da_demesne():
    """v2.230 (print e log do Char30 23/12): o lider largou o modo dentro da Guild Demesne e foi embora: quem segue sai pelo
    Janitor contornando a parede; caixa desmarcada com o bot rodando nao tira o lider da fase de pegar."""
    r = Relatorio("Guild Demesne: quem segue contorna a parede e sai pelo Janitor")
    for px, py in ((383.0, 90.0), (384.0, 84.0), (384.0, 95.0)):
        w = _guilda_mundo(2300)
        try:
            g = _guilda_char(w, "Guia", {}, x=230.0, y=-480.0)
            s = _guilda_char(w, "SegA", {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}, token=False, x=px, y=py)
            s.cena = 9
            w.formar_time("Guia", ["Guia", "SegA"])
            w.grade = grade_da_cave(s.L, 9)
            s.lua("WBOT_LigarDesligar()")
            while w.t < 60 and s.cena == 9:
                w.passo(0.2)
            r.checa(s.cena == 1, "de %d,%d: saiu em %d s (%.0f,%.0f, %d batidas) %s" % (px, py, w.t, s.x, s.y, w.batidas,
                    s.L.eval("SIM_WIDGET('lbEstado')._texto")))
            checa_erros(r, [g, s])
        finally:
            w.fechar()
    w = _guilda_mundo(2301)
    try:
        g = _guilda_char(w, "Guia", {"WBotCaveRun": "2G", "WBotGqPega": "1"}, x=220.0, y=-480.0)
        s = _guilda_char(w, "SegA", {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}, x=60.0, y=-470.0)
        w.formar_time("Guia", ["Guia", "SegA"])
        for c in (g, s):
            c.lua("WBOT_LigarDesligar()")
        while w.t < 100 and g.cena != 9:
            w.passo(0.2)
        g.lua("WBOT_GqClique({getChecked = function() return false end}, 'WBotGqPega')")
        saiu = None
        while w.t < 200 and saiu is None:
            w.passo(0.2)
            if g.cena != 9:
                saiu = (476 in g.quests, 476 in s.quests)
        r.checa(saiu == (True, True), "caixa desmarcada no meio: ainda pegou e esperou o seguidor (%s)" % (saiu,))
        checa_erros(r, [g, s])
    finally:
        w.fechar()
    return r


def hunt_point_teleporte():
    """v2.231 (print do Char30 23/12: "bot preferiu andar do que pegar teleport"): Start com o hunt point longe usa as
    estacoes; no modo economico anda."""
    r = Relatorio("Hunt point longe: vai de teleporte")
    for eco in (False, True):
        w = sim.Mundo(2310)
        try:
            w.add_estacao(901, 9101, "Transport Fay", 1, 10, 0)
            w.add_estacao(902, 9102, "Transport Fay", 1, 900, 0)
            w.add_linha(901, 902)
            lobo = w.add_mob(9941, "Far Wolf", 1, 936, 0, hp=300, dano=2)
            c = w.add_char("Char30", x=0, y=0, campos=CAMPOS, cfg={"WBotQPonto": "1,930,0", "WBotEco": "1" if eco else "0"})
            c.carregar()
            c.lua(w.lua_estacoes())
            c.lua("WBOT_LigarDesligar()")
            salto, ant = None, c.x
            while w.t < 400 and lobo.vivo:
                w.passo(0.2)
                if abs(c.x - ant) > 300:
                    salto = w.t
                ant = c.x
            r.checa(not lobo.vivo, "%s: chegou e cacou em %d s (%.0f,%.0f)" % ("economico" if eco else "normal", w.t, c.x, c.y))
            r.checa((salto is None) == eco, "%s: teleporte %s" % ("economico" if eco else "normal", salto))
            checa_erros(r, [c])
        finally:
            w.fechar()
    return r


TODOS = cen_login.TODOS + [ordem_vem, ordem_segura, ordem_reset, ordem_ataca_recua, ordem_follow_mount_start, ordem_mail_sell, ordem_todos, hunt_point_teleporte, guilda_sai_da_demesne, hh_rotas_astar, hh_bosses_escolhidos, guilda_e_reputacao, cave_hunt_point, luta_rapida_e_loot_depois, volta_sem_lutar, fight_back_opcoes, token_antes_do_charm, time_lider_cai_e_volta, cave_monta_so_mais7, guilda_seguidor_versao_antiga, hh_guilda_todos, hh_guilda_misturado, guilda_hh_duas_quests, guilda_ciclo_time, guilda_sozinho_e_sem_repetir, time_membro_por_conta_propria, caverun_modo_economico, caverun_ida_transport_fay, caverun_espiral_sem_parede, caverun_quest_guilda_zero, caverun_quest_guilda_meio, follow_montaria_lenta, follow_defende_opcoes, caverun_conversa_bosses, caverun_bosses_snake, astar_snake_cave, astar_snake_follow, menu_do_time, leilao_mercado_por_char, follow_hh_trilha_e_defesa, hell_print_damage_apps, hell_print_stele_e_pedra, hell_print_coletar, conjunto_protegido, bestiario_time_sem_duplicar, mob_passivo_nao_ataca, fay_ida_travada, encantar_v2200, encantar_longo_e_quest, pocoes_stop_na_ida, fay_cura_pela_rota_da_cave, fay_ataca_mob_comum, fay_fora_da_area_do_boss, follow_defesa_sem_puxar, cave_mode_fay_revive, guarda_volta_ao_ponto, encantar_seguindo_montado, pocoes_compra_e_atalho, follow_defende_time, sem_arma_na_luta, akg11_boss_e_follow, encantar_cacando, bolsa_time_vai_junto, encantar_campos, bolsa_nao_volta_ao_time, follow_bolsa_junto, quest_objetivos, time_espera_vence_com_intervalos, follow_busca_quest_longe, follow_cave_reta, follow_nao_puxa_depois, follow_pega_no_clique, follow_duelo_nanmu, quest_hp_minimo, fay_longe_e_montada, leilao_precos, cyclopedia, follow_entrega_no_clique, time_quest_reputacao, correio_caixa_wbot, bolsa_teste_mail, bolsa_cheia_vende, bolsa_nao_vende, bolsa_marca_depois, bolsa_botoes_ir, bolsa_independentes, bolsa_cheia_armazem_correio, follow_nao_monta_no_link, akg_entrega_travada_e_desequipar, rota_mapa_sem_caminho, time_guarda_encantando, quest_elite_wolf_king_ponto, follow_fay_cura_sem_efeito, follow_loot_e_entrega, save_importar, bestiario_por_char, bestiario_por_mundo, quest_lady_cristina_ignorada, quest_darkness_valley_ignorada, akgir06_spawn_e_encantar, follow_sai_da_cave, follow_sync_sit, rota_npc_fora_do_ponto, follow_mesmas_quests, time_espera_membro_lento, time_lider_entregou_membro_incompleto, encantar_item_sumido, quest_flowers_e_charm_ignoradas, time_membro_entrega_com_lider, quest_boss_disputado_pula, rota_cadeia_e_lote_perto, time_membro_so_quests_do_lider, time_membro_pega_teleporte, time_lider_espera_terminar, time_leitura_vazia_sem_vaivem, rota_mesmo_npc, time_quest_aceita_sem_marcar, rota_lote_perto, quest_zona_ignorada, quest_diaria_muda_de_spawn, login_fila, volta_sem_caminho, loot_bot_parado, grade_bot_parado, bestiario, bestiario_players_e_cave, bestiario_arquivo_pela_metade, reset_cave_solo, reset_cave_time, reset_cave_recusas, quest_bc_mystic_key, solo_caca, time_quest_objetivo_completo, time_quest_montaria, time_membros_pegam_quest_do_lider, time_lider_espera_quests, membro_longe_alcanca_lider, fay_aliado_nao_vira_alvo, follow_anda_junto, follow_cave_longe, follow_stone_city, follow_item_moon_dragon,
         janela_abas_e_caves, interface2_teclas, caverun_falar_entrada, caverun_abrir_npc_sem_talk, caverun_abrir_npc_saida, cave_portao_ice_gate, caverun_escolher_bosses, caverun_speed_mob_atras_da_parede, montado_procura_alvo, cave_time_so_quem_roda, cave_time_ajuda_em_combate, coleta_pulada, vigia_pega_loop, recarga_wbotr]
