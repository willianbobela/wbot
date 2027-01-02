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
            WBOT_QLista = function() return {{112}} end; WBOT.qSel = {[112] = true}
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
    """v2.124 (print do usuario: Char39 com 12% de HP lutando na quest): "Attack target if HP % >=" valia so na rota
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
        esperou = sum(1 for _, e in chars[0].estados if "Team: waiting" in e and " to take " in e)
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


def bolsa_nao_vende_pocao_em_uso():
    """v2.252: Others branco marcado: a pocao do atalho, a da mesma familia e a racao do pet ficam; o resto vende."""
    r = Relatorio("Bolsa: nao vende a pocao dos atalhos")
    w = sim.Mundo(252)
    try:
        w.add_item(357, "Healing Potion (lvl 2)", 20)
        w.add_item(363, "Healing Potion (lvl 5)", 20)
        w.add_item(366, "Mana Potion (lvl 6)", 20)
        w.add_item(1080, "Pet Food of Tamer", 70)
        w.add_item(700, "Wolf Tail", 100)
        w.add_npc(9500, "Grocer", 1, 60, 0)["func"] = ["shop"]
        c = w.add_char("Vendedor", campos=CAMPOS, cfg={"WBotVendeK": "0:0", "WBotPet": "1"})
        c.carregar()
        c.lua(w.lua_bolsa_dados())
        c.lua("WBOT_POT_ITEM_O = {[357]={'Healing Potion',5,1},[363]={'Healing Potion',20,1},[366]={'Mana Potion',25,2}}; WBOT_POT_ITEM_N = WBOT_POT_ITEM_O")
        c.lua("local b = SIM_WIDGET('btShortcut5'); b._dados = {EV_UI_SHORTCUT_TYPE_KEY = 'EV_SHORTCUT_OBJECT_ITEM', "
              "EV_UI_SHORTCUT_CLASSID_KEY = 357, EV_UI_SHORTCUT_OBJECTID_KEY = 999}")
        for cid in (357, 363, 366, 1080, 700, 700):
            c.dar_item(cid, cor=0)
        c.lua("WBOT_BolsaIrVenderClique()")
        sim.rodar(w, 60)
        r.checa(sorted(v[1] for v in c.vendidos) == [366, 700, 700], "vendeu so o que nao esta em uso (%s)" % c.vendidos)
        r.checa(sorted(v["cid"] for v in c.bolsa.values()) == [357, 363, 1080], "ficaram a pocao do atalho, a da familia e a racao")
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


def bolsa_armazem_pilha_cheia():
    """v3.30 (log do Char30: Return Charm tentou 6 vezes a pilha de la e ficou na bolsa): a soma passa do maximo = 1o espaco
    vazio, do menor numero; cabendo, continua juntando."""
    r = Relatorio("Armazem: soma acima do maximo vai para o 1o espaco vazio")
    w = sim.Mundo(3300)
    try:
        w.add_item(201, "Return Charm", 100, contavel=True, mx=99)
        w.add_item(202, "Pill", 100, contavel=True, mx=99)
        w.add_item(299, "Other", 100)
        w.add_npc(9501, "Warehouse Man", 1, 10, 0)["func"] = ["bank"]
        c = w.add_char("Guarda", campos=CAMPOS, cfg={"WBotBanco": "1:201,2:202"})
        c.carregar()
        c.lua(w.lua_bolsa_dados())
        c.banco_dim = (3, 3)
        poe = lambda k, cid, n: c.banco.__setitem__(k, {"oid": k[0] * 10 + k[1], "cid": cid, "n": n, "cor": 0})
        poe((1, 1), 201, 99); poe((1, 2), 201, 90); poe((1, 3), 299, 1); poe((2, 2), 202, 50)
        c.dar_item(201, n=40); c.dar_item(201, n=30); c.dar_item(202, n=20)
        c.lua("WBOT_BolsaIrAgora('banco')")
        sim.rodar(w, 60)
        v = {k: (x["cid"], x["n"]) for k, x in sorted(c.banco.items())}
        r.checa(v.get((1, 2)) == (201, 90) and v.get((2, 1)) == (201, 70), "40 + 30 nao cabem na de 90: vao para o 1o vazio e se juntam la (%s)" % v)
        r.checa(v.get((2, 2)) == (202, 70) and len(v) == 5, "o que cabe continua juntando")
        r.checa(not [x for x in c.bolsa.values() if x["cid"] in (201, 202)], "nada ficou na bolsa")
        log = open(os.path.join(w.dir, "wbot_follow_Guarda.txt"), encoding="latin-1").read()
        r.checa("stored 3" in log and log.count("BAG warehouse: item") == 3, "3 pedidos, 3 guardados: %s" % [l[22:] for l in log.split("\n") if "BAG" in l][-5:])
        # sem espaco vazio: fica na bolsa e avisa, sem insistir
        for k in ((2, 3), (3, 1), (3, 2), (3, 3)):
            poe(k, 299, 1)
        c.dar_item(201, n=60)
        c.lua("WBOT_BolsaIrAgora('banco')")
        sim.rodar(w, 40)
        log = open(os.path.join(w.dir, "wbot_follow_Guarda.txt"), encoding="latin-1").read()
        r.checa(len([x for x in c.bolsa.values() if x["cid"] == 201]) == 1 and log.count("BAG warehouse: item") == 3 and "no room" in log, "armazem sem espaco: fica na bolsa, sem tentar a toa")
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


def follow_quest_de_passagem():
    """v3.18 (log do Char9 30/12 22:04): o seguido ja tinha a quest da White Eagle; os dois passam por Sky Village de
    teleporte a caminho da cave: quem segue nao para nem volta para pegar. Parados ali, pega."""
    r = Relatorio("Follow: quest do NPC no caminho da cave nao desvia")
    w = sim.Mundo(3181)
    try:
        w.add_quest_matar(30962, "Eagle Quest", 8961, "Grey Wolf", 1, 2000, 0, 3, npc_entrega=("White Eagle", 1, 1030, 0))
        npc = w.npcs[0]
        guia = w.add_char("Guia", x=2, y=2, campos=CAMPOS)
        seg = w.add_char("Seguidor", x=4, y=-2, campos=CAMPOS, cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotFollowQuest": "1"})
        w.formar_time("Guia", ["Guia", "Seguidor"])
        for c in (guia, seg):
            c.carregar()
            c.lua("WBOT_QROTA = {}; WBOT_QROTA[30962] = {5, 1, 99, 0, 900, {}, %d, %d, {1, 2000, 0, 3}}" % (npc["tipo"], npc["tipo"]))
            c.lua("WBOT_QROTA_NPC = {}; WBOT_QROTA_NPC[%d] = {'White Eagle', 1, 1030, 0}" % npc["tipo"])
        guia.dar_quest(30962, marcar=False)
        seg.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 5)
        guia.x = seg.x = 1000.0                          # teleporte dos dois para a vila
        sim.rodar(w, 4)
        r.checa(seg.lua("return WBOT.qProx == nil"), "acabou de chegar: nao vai ao NPC")
        guia.x, seg.x = 3000.0, 2996.0                    # e a seguir para a cave
        xs = []
        for _ in range(100):
            w.passo(0.2)
            xs.append(seg.x)
        r.checa(min(xs) > 2900 and 30962 not in seg.quests, "seguiu para a cave sem voltar (x %.0f..%.0f)" % (min(xs), max(xs)))
        # ja estava indo ao NPC e o seguido foi embora: larga
        guia.x, seg.x = 1000.0, 1002.0
        sim.rodar(w, 14)
        ia = seg.lua("return WBOT.qProx ~= nil") or 30962 in seg.quests
        r.checa(ia, "os dois parados na vila: vai pegar")
        if 30962 in seg.quests:
            del seg.quests[30962]
        seg.lua("WBOT.follow.q = {tent = {}, pos = {1, %f, %f}}; WBOT.qProx = {npc = {1, 1030, 0, 'White Eagle', %d}, ate = WBOT_Agora() + 90, falas = 0, proxFalar = WBOT_Agora() + 60, tentou = {}, alvo = 30962, sync = true, follow = true}" % (seg.x, seg.y, npc["tipo"]))
        guia.x = seg.x + 400
        sim.rodar(w, 3)
        r.checa(seg.lua("return WBOT.qProx == nil"), "o seguido foi embora: larga a ida")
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


def cave_sozinho_desiste():
    """v3.11 (Char40, 30/12: 58 mortes sozinho na entrada da Rattan Cave): 3 mortes sem avancar e sem ninguem na cave =
    desiste. No time do painel segue o lider; com alguem do time na cave nao desiste; sem time e sem Follow, para."""
    r = Relatorio("Cave run: 3 mortes sozinho = desiste da cave")
    for caso in ("painel", "junto", "sozinho", "hunt"):
        w, mobs = _rc_mundo(311)
        try:
            cfg = {"WBotCaveRun": "5B", "WBotBoss5": "1001", "WBotMontar": "0", "WBotRev": "1", "WBotTMemOn": "0", "WBotVolta": "20"}
            if caso == "hunt":
                cfg.update({"WBotCavePonto": "1", "WBotQPonto": "1,-300,-800"})
            c = w.add_char("Caido", x=43, y=-447, campos=dict(CAMPOS, ebVolta="20"), cfg=cfg, hp=3000)
            c.cena, c.vel = 5, 8
            cs = [c]
            if caso in ("painel", "junto"):
                g = w.add_char("Guia", x=-700, y=-385, campos=CAMPOS, cfg={"WBotTMemOn": "0"})
                g.cena = 1
                if caso == "junto":
                    g.cena, g.x, g.y = 5, 45, -449
                cs.append(g)
                w.formar_time("Guia", ["Guia", "Caido"])
                if caso == "painel":
                    _pt_arquivos(w, [("7", "TEAM 1", "Guia", "segue", ["Guia", "Caido"])], {})
            for k in cs:
                k.carregar()
            w.grade = grade_da_cave(c.L, 5)
            c.lua("SIM_MSGS = {}; local m0 = uiClientMsg; uiClientMsg = function(t) table.insert(SIM_MSGS, tostring(t)); return m0 and m0(t) end")
            c.lua("WBOT_LigarDesligar()")
            sim.rodar(w, 6)
            r.checa(c.L.eval("WBOT.caveRun ~= nil"), caso + ": comeca a cave")
            for n in range(3):
                r.checa(c.L.eval("WBOT.caveRun ~= nil"), "%s: morte %d ainda na cave" % (caso, n + 1))
                c.morto, c.hp = True, 0
                sim.rodar(w, 1)
                c.morto, c.hp, c.x, c.y, c.destino = False, c.maxhp // 2, 61, -454, None
                sim.rodar(w, 4)
            sim.rodar(w, 5)
            run, lig = bool(c.L.eval("WBOT.caveRun ~= nil")), bool(c.L.eval("WBOT.ligado"))
            msg = " | ".join(str(v) for v in c.L.globals().SIM_MSGS.values() if "giving up" in str(v))
            if caso == "painel":
                r.checa(not run and lig and _pt_segue(c) == "Guia" and "Following Guia" in msg, "painel: larga a cave e segue o lider (%s) %s" % (_pt_segue(c), msg))
            elif caso == "junto":
                r.checa(run and lig and msg == "", "com alguem do time na cave: continua %s" % msg)
            elif caso == "sozinho":
                r.checa(not run and not lig and "Stopped" in msg, "sem time e sem Follow: para (%s)" % msg)
            else:
                r.checa(not run and lig and c.L.eval("WBOT.huntIr ~= nil"), "com Hunt point after cave: vai ao ponto")
            checa_erros(r, cs)
        finally:
            w.fechar()
    return r


def volta_da_queda_sem_cave():
    """v3.11 (Char40, 30/12 15:10): seguia o lider com um modo de cave marcado na aba, caiu e voltou fazendo a cave
    sozinho. Quem caiu seguindo volta seguindo; quem caiu na cave volta para a cave. Vale tambem para o -wbotr."""
    r = Relatorio("Volta da queda: quem seguia nao comeca a cave marcada")
    for cave in (False, True):
        w = sim.Mundo(3112 + cave)
        try:
            cfg = {"WBotTMemOn": "0", "WBotMontar": "0"}
            g = w.add_char("Guia", x=0, campos=CAMPOS, cfg=dict(cfg))
            c = w.add_char("Caido", x=4, campos=CAMPOS, cfg=dict(cfg, WBotCaveRun="5B", WBotBoss5="1001", WBotFollow="1", WBotFollowAlvo="1", WBotFollowWaitOn="0"))
            w.formar_time("Guia", ["Guia", "Caido"])
            g.carregar()
            c.carregar()
            if not cave:
                c.lua("WBOT_RELIGAR = {segue = true}")
            else:
                c.lua("WBOT_LigarDesligar()")
            sim.rodar(w, 14)
            rot = "na cave" if cave else "seguindo"
            r.checa(bool(c.L.eval("WBOT.ligado")) and bool(c.L.eval("WBOT.caveRun ~= nil")) == cave, rot + ": estado antes")
            vivo = str(c.lua("return WBOT_GetCfg('WBotVivo')"))
            r.checa(vivo.endswith("x") == (not cave), "%s: grava no estado (%s)" % (rot, vivo))
            src = open(sim.BUNDLE, "rb").read().decode("latin-1")
            for como in ("-wbotr", "queda"):
                if como == "queda":
                    c.carregar()                     # client novo: parado, so com o cfg
                    r.checa(not c.L.eval("WBOT.ligado"), rot + ": client novo comeca parado")
                    c.lua("WBOT_RELIGAR = {recon = true, semCave = %s}" % ("false" if cave else "true"))
                else:
                    c.L.eval("function(s) SIM_CARREGAR(s, '@' .. WBOT_CFG_DIR .. 'frm_wbot.lua') end")(src)
                sim.rodar(w, 6)
                r.checa(bool(c.L.eval("WBOT.ligado")) and bool(c.L.eval("WBOT.caveRun ~= nil")) == cave, "%s: depois de %s volta igual" % (rot, como))
            if not cave:
                g.destino = (1, 60, 20)
                sim.rodar(w, 25)
                r.checa(sim.dist((c.x, c.y), (g.x, g.y)) <= 12, "seguindo: acompanha o lider (%.0f)" % sim.dist((c.x, c.y), (g.x, g.y)))
            checa_erros(r, [g, c])
        finally:
            w.fechar()
    return r


def pocoes_loja_do_mesmo_mapa():
    """v3.11 (Char6, 30/12 16:48, mundo 2 em 1400,1716): a conta soma a volta; loja do mapa em que se caca vem antes."""
    r = Relatorio("Pocoes: loja do mesmo mapa primeiro (ida e volta)")
    w = sim.Mundo(3113)
    try:
        c = w.add_char("Pocao", x=1400, y=1716, campos=CAMPOS, cfg={"WBotTMemOn": "0"})
        c.cena, c.nivel = 17, 62
        c.carregar()
        c.lua("WBOT_FollowScItens = function() return {{nome = 'Guild Token', tecla = 'F8', dst = {1, 241, -478}}} end; WBOT_EmStoneCity = function() return false end")
        c.lua("SIM_LOG = ''; WBOT_Log = function(t) SIM_LOG = SIM_LOG .. t end")
        ver = lambda: [c.L.eval("(function() local e = WBOT_PotEscolherLoja(WBOT_Agora(), {'Healing Potion'}); return e and e.loja[%d] end)()" % i) for i in (3, 4, 5)]
        c.lua("WBOT.ligado = true; WBOT.ini = {17, 1400, 1716}")
        v = ver()
        r.checa(v == [17, 1437, 1384], "cacando no mundo 2: compra no mundo 2 (%s)" % v)
        r.checa("back" in str(c.L.globals().SIM_LOG) and "other map" in str(c.L.globals().SIM_LOG), "o log mostra ida e volta")
        c.cena, c.x, c.y = 1, 2157, -500
        c.lua("WBOT.ini = {1, 2157, -500}")
        v = ver()
        r.checa(v == [1, 2157, -574], "no mundo 1, ao lado da loja: a do lado (%s)" % v)
        c.lua("WBOT.ligado = false")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def quest_flower_faerie_so_com_amigo():
    """v3.12 (print do usuario): quests da Flower Faerie so em time com alguem da lista de amigos; scenario so com a caixa
    marcada; as que cobram ouro nunca; quest de outro NPC nao muda."""
    r = Relatorio("Quests da Flower Faerie: so em time com amigo")
    w = sim.Mundo(3121)
    try:
        c = w.add_char("Eu", campos=CAMPOS, cfg={"WBotTMemOn": "0", "WBotQPxO": "1", "WBotQPxE": "1", "WBotQPxS": "0", "WBotQPxM": "0"})
        a = w.add_char("Amiga", x=3, campos=CAMPOS, cfg={"WBotTMemOn": "0"})
        c.nivel = 70
        for k in (c, a):
            k.carregar()
        c.lua("""AMI, REL = {}, {}; EV_CONNECTION_FRIEND = 1
            uiConnectionGetConnectionList = function() local t = {} for i in ipairs(AMI) do table.insert(t, i) end return t end
            uiConnectionGetConnectionInfoByEvId = function(i) return AMI[i], 50, 1, 1, true, 0, 0 end
            uiRelationGetMyInfo = function() local t = {} for _, n in ipairs(REL) do table.insert(t, {Name = n, Relation = 1, Online = true}) end return t end""")

        def pega(ami, rel=(), time=True):
            for k in (c, a):
                k.time, k.lider = (["Eu", "Amiga"], "Eu") if time else (None, None)
            c.lua("AMI, REL = {%s}, {%s}; WBOT.qAmigo = nil; WBOT.qZonaCache = nil" % (",".join("'%s'" % n for n in ami), ",".join("'%s'" % n for n in rel)))
            return [q for q in (2536, 2537, 2568, 2569, 2571, 2944, 2945, 2946) if c.L.eval("WBOT_QSoAmigo(%d) == nil" % q)]
        r.checa(pega(["Amiga"], ["Amiga"], time=False) == [], "sozinho: nenhuma")
        r.checa(pega(["Outro"]) == [], "em time sem amigo: nenhuma")
        r.checa(pega(["Amiga"]) == [2536, 2537, 2571], "amigo sem Close Friend: as que pedem a relacao ficam fora")
        r.checa(pega(["Amiga"], ["Amiga"]) == [2536, 2537, 2568, 2569, 2571], "Close Friend no time: libera; as pagas nunca")
        ok = lambda q: bool(c.L.eval("WBOT_QProxTipoOk(%d, nil, true)" % q))
        r.checa(ok(2568) and not ok(2536) and not ok(2537), "Scenario desmarcado: 2536/2537 fora, 2568 pega")
        c.lua("WBOT_SetCfg('WBotQPxS', '1')")
        r.checa(ok(2536), "Scenario marcado: 2536 entra")
        c.lua("WBOT.qAmigoVez = {[2536] = true}")
        r.checa(not ok(2536) and ok(2537), "cada uma so uma vez")
        a.fora = True
        c.lua("WBOT.qAmigo = nil")
        r.checa(not ok(2568), "amigo offline: nao pega")
        r.checa(c.L.eval("WBOT_QSoAmigo(553) == nil"), "outros NPCs nao mudam")
        pega(["Amiga"], time=False)
        lv = c.L.eval("""(function() local n = 0; for id, q in pairs(WBOT_QROTA) do if (q[7] == 8408 or q[8] == 8408) and WBOT_QProxTipoOk(id) then n = n + 1 end end return n end)()""")
        r.checa(lv == 0, "quest route sozinho: nenhuma da Flower Faerie")
        checa_erros(r, [c, a])
    finally:
        w.fechar()
    return r


def quest_diarias_moon():
    """v3.15 (pedido do usuario): caixa das diarias de Moon Dragon Village: pega no Bulletin Board as que faltam hoje, faz
    todas, entrega, para; nao pega outra quest do quadro; quadro que nao oferece; nivel baixo; dia novo."""
    r = Relatorio("Quest: diarias de Moon Dragon Village")
    ALV = {1436: ("Find Wicked Treasure", 4968, "Ruffian", 1500, 1395), 1437: ("Find Astrology Scroll 3", 4976, "Fighting Disciple", 1510, 1360),
           1438: ("Find lost Ancient Book", 4980, "Fat Badmash", 1430, 1330), 1439: ("Find Lost Jade Hairpin", 4990, "Veins Silver Fox", 1420, 1400),
           1440: ("Find Lost Flying Falchion", 4999, "Evil Apprentice", 1470, 1320)}
    for caso in ("todas", "uma ja feita"):
        w = sim.Mundo(3150)
        try:
            for q, (n, t, m, x, y) in ALV.items():
                if caso == "todas" or q != 1438:
                    w.add_quest_matar(q, n, t, m, 17, x, y, 2, npc_entrega=("Bulletin Board", 17, 1459, 1370))
                w.add_grupo(3, t, m, 17, x, y, raio=4, hp=120)
            w.add_quest_matar(1446, "Find Lost Goods", 4968, "Ruffian", 17, 1500, 1395, 2, npc_entrega=("Bulletin Board", 17, 1459, 1370))
            w.npcs[0]["tipo"] = 5013
            c = w.add_char("Eu", cena=17, x=1449.0, y=1345.0, campos=CAMPOS, hp=90000, dano=200, cfg={"WBotTMemOn": "0"})
            c.nivel = 70
            c.carregar()
            c.lua("HOJE = '2026-12-30'; WBOT_DiaHoje = function() return HOJE, '10:00', true end")
            if caso == "todas":
                c.nivel = 40
                c.lua("WBOT_QBotao('moon')")
                r.checa(not c.L.eval("WBOT.ligado") and "level 61" in str(c.L.eval("SIM_WIDGET('lbEstado')._texto")), "nivel 40: nao liga e diz por que")
                c.nivel = 70
            c.lua("WBOT_QBotao('moon')")
            r.checa(bool(c.L.eval("WBOT.ligado and WBOT.modoQuest")) and str(c.L.eval("SIM_WIDGET('btQDia')._texto")) == "Stop", "%s: Start dailies liga sem quest marcada; o botao vira Stop" % caso)
            pegas, entregou, outra = 0, None, False
            for _ in range(500):
                sim.rodar(w, 1)
                pegas = max(pegas, len(c.quests))
                outra = outra or 1446 in c.quests
                if entregou is None and c.entregues:
                    entregou = all(k["feito"] >= 2 for k in c.quests.values())
                if not c.L.eval("WBOT.ligado"):
                    break
            quer = sorted(k for k in ALV if caso == "todas" or k != 1438)
            r.checa(sorted(c.feitas) == quer, "%s: fez %s em %.0f s" % (caso, sorted(c.feitas), w.t))
            r.checa(pegas == len(quer) and entregou and not outra, "%s: pegou as %d antes, entregou so no fim, nao pegou a outra do quadro" % (caso, pegas))
            r.checa(not c.L.eval("WBOT.ligado"), "%s: acabou = para" % caso)
            dia = str(c.L.eval("WBOT_GetCfg('WBotQMoonDia')"))
            r.checa(dia == "2026-12-30;" + ",".join(map(str, quer)), "%s: guarda as de hoje (%s)" % (caso, dia))
            c.lua("WBOT_QDesenhar(); WBOT_QBotao('moon')")
            r.checa(not c.L.eval("WBOT.ligado"), "%s: de novo no mesmo dia: nao sai (%s)" % (caso, c.L.eval("SIM_WIDGET('lbQMoonSt')._texto")))
            c.lua("HOJE = '2026-12-31'; WBOT.moonNao = nil")
            r.checa(c.L.eval("(function() WBOT.qPorRota = 'moon'; local n = table.getn(WBOT_MoonFaltam(WBOT_Agora())); WBOT.qPorRota = nil return n end)()") == 5, "%s: dia novo: 5 de novo" % caso)
            r.checa(c.L.eval("WBOT_QObjBloqueado(1436) == nil"), "a 1436 nao conta como item do chao")
            checa_erros(r, [c])
        finally:
            w.fechar()
    return r


def quest_botao_por_tipo():
    """v3.24 (usuario, 01/01/2027, print da aba Quest): um botao para cada tipo de quest; cada um faz so as dele."""
    r = Relatorio("Quest: um botao Start para cada tipo")
    w = sim.Mundo(3240)
    try:
        g = ("Elder", 1, 20, 0)
        w.add_quest_matar(30971, "Mine", 8971, "Grey Wolf", 1, 60, 0, 2, npc_entrega=g)
        w.add_quest_matar(30972, "Fight again", 8972, "Stone Bear", 1, -60, 0, 2, npc_entrega=g)
        w.quests[30972]["repete"] = True
        w.add_quest_matar(30973, "New one", 8973, "River Boar", 1, 0, 60, 2, npc_entrega=g)
        for t, n, x, y in ((8971, "Grey Wolf", 60, 0), (8972, "Stone Bear", -60, 0), (8973, "River Boar", 0, 60)):
            w.add_grupo(4, t, n, 1, x, y, raio=5, hp=120)
        c = w.add_char("Eu", x=10.0, campos=CAMPOS, hp=90000, dano=200, cfg={"WBotTMemOn": "0", "WBotQSel": "30971"})
        c.nivel = 10
        c.carregar()
        e = w.npcs[0]
        c.lua("""WBOT_QROTA = {[30973] = {5, 1, 99, 0, 900, {}, %d, %d, {1, 0, 60, 2}}}; WBOT_QROTA_NPC = {[%d] = {'Elder', 1, 20, 0}}; WBOT_QUNICA = {}
            WBOT_ZONAS = {{1, 1, -200, 200, 200, -200, 1, 60, 'Zone'}}; WBOT_QREPETE = {[30972] = {%d, 'Elder', 1, 20, 0}}
            MSG = ''; uiClientMsg = function(t) MSG = tostring(t) end""" % ((e["tipo"],) * 4))
        bt = lambda: tuple(str(c.L.eval("SIM_WIDGET('%s')._texto" % b)) for b in ("btQLigar", "btQDia", "btQNovas", "btQRepete"))
        rep = str(c.L.eval("WBOT_QModo()"))
        c.lua("WBOT_QDesenhar()")
        r.checa(bt() == ("Start my quests", "Start dailies", "Start route", "Start reputation") and rep == "minhas", "4 botoes (%s)" % (bt(),))
        # nada para fazer = nao liga e diz por que (antes ligava o bot normal)
        for tipo, txt in (("minhas", "check a quest"), ("rota", "at least one type"), ("rep", "take one first"), ("moon", "level 61")):
            c.lua("MSG = ''; WBOT_QBotao('%s')" % tipo)
            r.checa(not c.L.eval("WBOT.ligado") and txt in str(c.L.eval("MSG")), "%s sem nada: avisa no chat (%s)" % (tipo, c.L.eval("MSG")))
        # minhas: so a marcada, mesmo com Common marcado
        c.dar_quest(30971); c.dar_quest(30972)
        c.lua("WBOT_SetCfg('WBotQPxO', '1'); WBOT_SetCfg('WBotQRota', '1'); WBOT_SetCfg('WBotQSel', '30971'); WBOT_QBotao('minhas')")
        r.checa(bt()[0] == "Stop" and bt()[2] == "Start route", "so o botao ligado vira Stop (%s)" % (bt(),))
        for _ in range(90):
            sim.rodar(w, 1)
            if not c.L.eval("WBOT.ligado"):
                break
        r.checa(c.entregues and [q for _, q in c.entregues] == [30971] and not c.L.eval("WBOT.ligado") and not c.aceitas, "My quests: faz so a marcada e para (%s, %s)" % (c.entregues, c.aceitas))
        r.checa(bt()[0] == "Start my quests", "acabou: o botao volta")
        # reputacao: repete
        c.lua("WBOT_QBotao('rep')")
        r.checa(bt()[3] == "Stop" and bt()[0] == "Start my quests", "reputation liga sem marcar na lista")
        sim.rodar(w, 150)
        n = len([1 for _, q in c.entregues if q == 30972])
        r.checa(n >= 2 and 30973 not in [q for _, q in c.aceitas], "Reputation: entregou %d vezes e pegou de novo, so ela (%s)" % (n, c.aceitas))
        # perdeu a quest (o aceite falhou): vai pegar de novo
        c.quests.pop(30972, None)
        c.lua("WBOT.qReaceitar = nil")
        k = len(c.aceitas)
        sim.rodar(w, 40)
        r.checa(len(c.aceitas) > k and c.aceitas[-1][1] == 30972, "sem a quest: volta ao NPC e pega (%s)" % c.aceitas[-2:])
        # clicar em outro tipo troca
        c.lua("WBOT_QBotao('rota')")
        r.checa(bt()[2] == "Stop" and bt()[3] == "Start reputation" and c.L.eval("WBOT.ligado"), "outro botao troca de tipo (%s)" % (bt(),))
        c.quests.pop(30972, None)
        sim.rodar(w, 90)
        r.checa(30973 in c.feitas, "Start route: pegou, fez e entregou a nova (%s)" % sorted(c.feitas))
        # volta da queda / -wbotr no mesmo tipo
        c.lua("if WBOT.ligado then WBOT_Desligar() end")
        c.dar_quest(30972)
        c.lua("WBOT_RELIGAR = {quest = true, rota = 'rep'}")
        sim.rodar(w, 3)
        r.checa(str(c.L.eval("WBOT.ligado and WBOT_QModo()")) == "rep", "-wbotr: continua em reputation (%s)" % c.L.eval("WBOT_QModo()"))
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def time_lider_nao_espera_desmarcada():
    """v3.24 (log do Char34, 01/01 02:48): o lider com uma quest pronta e DESMARCADA ficava em "Team: waiting Char38 to finish
    quest 85" a cada Start, cacando em volta, sem ir a quest marcada."""
    r = Relatorio("Time no modo Quest: nao espera por quest desmarcada")
    w = sim.Mundo(3241)
    try:
        g = ("Elder", 1, 20, 0)
        w.add_quest_matar(30981, "Checked", 8981, "Grey Wolf", 1, 90, 0, 2, npc_entrega=g)
        w.add_quest_matar(30985, "Not checked", 8985, "River Boar", 1, -90, 0, 2, npc_entrega=g)
        w.add_grupo(5, 8981, "Grey Wolf", 1, 90, 0, raio=5, hp=120)
        w.add_grupo(5, 8985, "River Boar", 1, -90, 0, raio=5, hp=120)
        l, m = [w.add_char(n, x=3.0 * i, campos=CAMPOS, hp=90000, dano=150, cfg={"WBotTMemOn": "0", "WBotQSel": "30981"}) for i, n in enumerate(("Lider", "Membro"))]
        for c in (l, m):
            c.carregar()
            c.dar_quest(30981)
        l.dar_quest(30985, feito=2)
        m.dar_quest(30985)
        for c in (l, m):
            c.lua("WBOT.qSel = {[30981] = true}; WBOT_QSalvarSelG()")
        w.formar_time("Lider", ["Lider", "Membro"])
        m.lua("WBOT_QBotao('minhas')")
        l.lua("WBOT_QBotao('minhas')")
        sim.rodar(w, 60)
        r.checa(30981 in l.feitas or l.x > 60, "o lider foi fazer a marcada (%s, x=%.0f, %s)" % (sorted(l.feitas), l.x, l.L.eval("SIM_WIDGET('lbEstado')._texto")))
        r.checa(30985 not in l.feitas, "a desmarcada fica como esta")
        checa_erros(r, [l, m])
    finally:
        w.fechar()
    return r


def quest_npc_bloqueado():
    """v3.12 (pedido do usuario): lista de NPCs bloqueados na aba Quest: pelo alvo ou pela rota em andamento; X tira."""
    r = Relatorio("Quest: NPCs bloqueados (Block target / Block route)")
    w = sim.Mundo(3122)
    try:
        c = w.add_char("Eu", campos=CAMPOS, cfg={"WBotTMemOn": "0", "WBotQPxO": "1", "WBotQPxE": "1", "WBotQPxS": "1", "WBotQPxM": "1"})
        c.nivel = 40
        c.carregar()
        L = c.L
        L.execute("SIM_M = ''; uiClientMsg = function(t) SIM_M = tostring(t) end; ALVO = {0}; uiUserGetTargetInfo = function() return ALVO[1], ALVO[2], 1, 0, 0, 0, 0, 'x', 100, 100 end")
        vis = lambda n: bool(L.eval("SIM_WIDGET('%s'):getVisible()" % n))
        ok = lambda q: bool(L.eval("WBOT_QProxTipoOk(%d, nil, true)" % q))
        L.execute("WBOT_QDesenhar()")
        r.checa(vis("lbQBlVazio") and not vis("lbQBl1") and not vis("btQBlMais"), "comeca vazia")
        L.execute("WBOT_QBloqAlvo()")
        r.checa("select the NPC" in L.eval("SIM_M"), "sem alvo: avisa")
        n = L.eval("(function() for id, q in pairs(WBOT_QROTA) do if q[7] == 5478 and q[8] == 5478 and WBOT_QProxTipoOk(id) then return id end end end)()")
        r.checa(n is not None and ok(n), "Hunter Zhang tem quest liberada (%s)" % n)
        npc = L.eval("WBOT_QROTA_NPC[5478]")
        c.x, c.y = npc[3], npc[4]
        L.execute("ALVO = {77, 'Hunter Zhang (right-click me)'}; WBOT_QBloqAlvo()")
        r.checa(L.eval("WBOT_GetCfg('WBotQBloq')") == "5478~Hunter Zhang", "guarda o tipo e o nome (%s)" % L.eval("WBOT_GetCfg('WBotQBloq')"))
        r.checa(not ok(n) and "blocked by you" in L.eval("WBOT_QProxMotivo(%d)" % n) and L.eval("WBOT_QDadorLoc(%d) == nil" % n), "rota, time e Follow nao pegam mais")
        r.checa(vis("lbQBl1") and vis("btQBl1") and not vis("lbQBlVazio") and str(L.eval("SIM_WIDGET('lbQBl1')._texto")) == "Hunter Zhang", "aparece na lista")
        L.execute("WBOT_QBloqAlvo()")
        r.checa("already" in L.eval("SIM_M"), "nao repete")
        L.execute("ALVO = {78, 'Timber Wild Wolf'}; WBOT_QBloqAlvo()")
        r.checa("not a quest NPC" in L.eval("SIM_M"), "monstro nao entra")
        L.execute("WBOT_QBloqTirar(1)")
        r.checa(ok(n) and vis("lbQBlVazio"), "X desbloqueia")
        # rota em andamento
        L.execute("WBOT_QBloqRota()")
        r.checa("not going" in L.eval("SIM_M"), "parado: avisa")
        L.execute("WBOT.ligado, WBOT.modoQuest = true, true; WBOT.qProx = {npc = {1, 500, 500, 'Hunter Zhang', 5478}, alvo = %d, ate = 1e9, falas = 0, tentou = {}}; WBOT_QBloqRota()" % n)
        r.checa(L.eval("WBOT.qProx == nil") and not ok(n) and L.eval("WBOT.rotaPular[%d] ~= nil" % n), "indo pegar: larga a ida e bloqueia o NPC")
        L.execute("WBOT_QLista = function() return {{553, 'Drive Away'}} end; WBOT.qSel = {[553] = true}; WBOT.qAtual = 553; WBOT_QBloqRota()")
        r.checa(L.eval("WBOT.qSel[553] == nil and WBOT.qAtual == nil") and "Drive Away" in L.eval("SIM_M"), "fazendo a quest: desmarca")
        for i in range(6):
            L.execute("WBOT_QBloqPor(%d, 'Npc%d')" % (90001 + i, i))
        r.checa(vis("btQBlMais"), "mais de 5: botao More")
        L.execute("WBOT_QBloqMais()")
        r.checa(str(L.eval("SIM_WIDGET('lbQBl1')._texto")) == "Npc4", "2a pagina")
        L.execute("WBOT.ligado, WBOT.modoQuest = false, false")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def cave_servidor_cheio():
    """v3.13 (Char, 30/12: "Scenario just reached maximum amount limit"): pede mais rapido, so com o jeito que abre o
    dialogo; o time que segue pede junto e, quando um entra, todos entram na mesma cave."""
    r = Relatorio("Cave cheia: pede rapido e o time inteiro tenta")
    for caso in ("sozinho", "time", "membro primeiro"):
        w, mobs = _rc_mundo(3130)
        try:
            e = w.add_npc(404, "Ancient Rattan", 1, -211, -825)
            e["entrada"], e["cave_do_time"] = (5, 43, -447), True
            e["cheia_ate"] = 60 if caso != "membro primeiro" else 9999
            e["vagas"] = 1
            cfg = {"WBotTMemOn": "0", "WBotMontar": "0"}
            c = w.add_char("Lider", x=-209, y=-823, campos=CAMPOS, cfg=dict(cfg, WBotCaveRun="5B", WBotBoss5="1001"), hp=3000)
            cs = [c]
            if caso != "sozinho":
                for i, n in enumerate(("Ana", "Beto")):
                    cs.append(w.add_char(n, x=-208 - i, y=-822, campos=CAMPOS, cfg=dict(cfg, WBotFollow="1", WBotFollowAlvo="1", WBotFollowWaitOn="0"), hp=3000))
                w.formar_time("Lider", [k.nome for k in cs])
            for k in cs:
                k.vel = 9
                k.carregar()
            w.grade = grade_da_cave(c.L, 5)
            for k in cs[1:]:
                k.lua("WBOT_LigarDesligar()")
            c.lua("WBOT_LigarDesligar()")
            sim.rodar(w, 55)
            P = e.get("pedidos", [])
            por = {k.nome: [t for t, n in P if n == k.nome] for k in cs}
            for n, ts in por.items():
                dt = min([b - a for a, b in zip(ts, ts[1:])] or [0])
                r.checa(len(ts) >= 25 and dt >= 1.0, "%s: %s fez %d pedidos em 55 s (menor intervalo %.1f)" % (caso, n, len(ts), dt))
            r.checa(all(k.cena == 1 for k in cs), caso + ": ninguem entrou ainda (cheia)")
            if caso == "membro primeiro":
                # abre vaga so para a Ana
                cs[1].cena, cs[1].x, cs[1].y, cs[1].destino = 5, 43, -447, None
                e["cheia_ate"], e["vagas"] = 0, 0
            t0 = w.t
            while w.t < t0 + 45 and not all(k.cena == 5 for k in cs):
                w.passo(0.2)
            r.checa(all(k.cena == 5 for k in cs), "%s: abriu uma vaga: todos dentro em %.0f s (%s)" % (caso, w.t - t0, [k.cena for k in cs]))
            sim.rodar(w, 20)
            r.checa(all(k.cena == 5 for k in cs) and c.L.eval("WBOT.qRota ~= nil"), caso + ": ficam dentro e a rota comeca")
            checa_erros(r, cs)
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
        r.checa(so == 8, "Only with route: %s caves" % so)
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


def reset_cave_quem_segue():
    """v2.282 (log do time do Char11, 29/12): so o lider com a caixa "Reset cave"; os outros em Follow (um deles em cadeia),
    sem a caixa: todos saem do time e voltam, duas voltas."""
    r = Relatorio("Reset cave: quem segue obedece sem a caixa")
    w = sim.Mundo(282)
    try:
        l = _reset_char(w, "Lider")
        seg = [_reset_char(w, n, caixa="0", run=False) for n in ("Segue", "Cadeia")]
        w.formar_time("Lider", ["Lider", "Segue", "Cadeia"])
        for c, alvo in zip(seg, ("Lider", "Segue")):
            c.lua("WBOT_SetCfg('WBotFollow', '1'); for i = 1, 4 do local _, _, _, _, _, _, n = uiTeamGetMemberInfo(i); "
                  "if n == '%s' then WBOT_SetCfg('WBotFollowAlvo', tostring(i)) end end; WBOT_LigarDesligar()" % alvo)
        for volta in (1, 2):
            for c in [l] + seg:
                c.cena, c.x, c.y, c.destino = 4, 105.0, -195.0, None
            l.lua("WBOT.caveFim = {[4] = WBOT_Agora() + 9999}")
            sim.rodar(w, 5)
            if volta == 1:
                r.checa([c.L.eval("WBOT.follow and WBOT.follow.nome") for c in seg] == ["Lider", "Segue"], "seguindo em cadeia")
            w.saidas_time, w.convites = [], []
            for c in [l] + seg:
                _fora(c)
            sim.rodar(w, 25)
            r.checa(set(s[1] for s in w.saidas_time) >= {"Cadeia", "Segue"} and w.convites, "volta %d: todos sairam e foram convidados (%s)" % (volta, w.saidas_time))
            r.checa(l.time == ["Lider", "Segue", "Cadeia"], "volta %d: time de volta (%s)" % (volta, l.time))
            r.checa(all(c.L.eval("WBOT.reset == nil") for c in [l] + seg), "volta %d: reset terminou" % volta)
        r.checa(all(c.L.eval("WBOT.ligado") is True for c in [l] + seg), "bot ligado em todos")
        checa_erros(r, [l] + seg)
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


LUA_CORPOS = """
EV_NPC_BODY_DROP_TYPE_GOLD = 1
SIM_ABRIU, SIM_PEGOU, SIM_N = {}, {}, 0
local f = uiSendTestEvent
function uiSendTestEvent(e)
  local _, _, id = string.find(e, '^WBOTV(%d+)')
  if id then SIM_ABRIU[tonumber(id)] = true else f(e) end
end
function uiLootBody_GetViewItemInfo(id)
  if not SIM_ABRIU[id] or not SIM_CORPO(id) then return 0 end
  return 2, {{Id = 1, Type = 1, Gold = 5}, {Id = 2, Type = 2}}
end
function uiLootBody_GetBodyItemInfo(id, d) return 'ic_fur', 'Wolf Fur' end
function uiLootBody_LootOne(id, d) if not SIM_PEGOU[id] then SIM_PEGOU[id] = true; SIM_N = SIM_N + 1 end end
WBOT_SetCfg('WBotLoot', '1'); WBOT_LootCarregar()
"""


LUA_IDS_CRUS = """
function SIM_IDS_CRUS()
	local vistos, r = {}, {}
	local function ver(t, nome, f)
		if vistos[t] or f > 5 then return end
		vistos[t] = true
		for k, v in SIM_PAIRS(t) do
			if type(k) == "number" and k >= 16777216 then table.insert(r, nome) break end
			if type(v) == "table" then ver(v, nome .. "." .. tostring(k), f + 1) end
		end
	end
	ver(WBOT, "WBOT", 0)
	return table.concat(r, " ")
end
"""


def ids_grandes_sem_travar():
    """v3.25 (Char40 01/01 09:28, Char26, Char29, Char39: client travado com o processador em 95%): a precisao da conta muda no
    client e o id grande entra duas vezes na tabela; o pairs nao acaba. Nenhuma tabela do WBOT guarda id como numero."""
    r = Relatorio("Ids grandes: nenhuma tabela com id cru (client travado)")
    w = sim.Mundo(325)
    w.renascer = 20
    try:
        cs = [w.add_char(n, x=float(i), y=0.0, campos=CAMPOS, dano=60, hp=90000,
                         cfg={} if i == 0 else {"WBotFollow": "1", "WBotFollowAlvo": "1"}) for i, n in enumerate(["Um", "Dois"])]
        w.formar_time("Um", ["Um", "Dois"])
        w.add_grupo(8, 8976, "Grey Wolf", 1, 12, 0, raio=8, hp=240, agressivo=15.0)
        for c in cs:
            c.carregar()
            c.L.globals()["SIM_CORPO"] = lambda i, w=w: any(m.id == int(i) and not m.vivo for m in w.mobs.values())
            c.lua(LUA_CORPOS)
            c.lua(LUA_IDS_CRUS)
            c.lua("WBOT_LigarDesligar()")
        crus = set()
        for _ in range(12):
            sim.rodar(w, 5)
            for c in cs:
                crus |= set(str(c.lua("return SIM_IDS_CRUS()")).split())
        r.checa(not crus, "nenhum id cru como chave (%s)" % (", ".join(sorted(crus)) or "-"))
        r.checa(int(cs[0].L.eval("SIM_N")) > 3, "lutou e abriu corpos (%d)" % int(cs[0].L.eval("SIM_N")))
        # a tabela de id: le, apaga percorrendo, e o id volta como veio (numero)
        v = cs[0].lua("""
local t = WBOT_TabId()
for i = 1, 20 do t[704777000 + i * 7] = i end
t[704777007] = nil
local n, soma = 0, 0
for _, e in ipairs(WBOT_IdLista(t)) do n = n + 1; soma = soma + e[2]; if type(e[1]) == "number" then t[e[1]] = nil end end
return n .. " " .. soma .. " " .. table.getn(WBOT_IdLista(t)) .. " " .. tostring(t[704777014])""")
        r.checa(v == "19 209 0 nil", "WBOT_TabId/WBOT_IdLista (%s)" % v)
        checa_erros(r, cs)
    finally:
        w.fechar()
    return r


def loot_todo_corpo():
    """v2.276 (Char34, 28/12 16:29:32): o ultimo mob da quest morria e o bot saia andando sem abrir o corpo; com varios mobs
    batendo so o ultimo alvo era lembrado; no time cada um so abria o corpo do proprio alvo."""
    r = Relatorio("Loot: todo corpo e conferido antes do proximo passo")
    for caso in ("quest", "varios batendo", "time", "time sem a correcao", "caca"):
        w = sim.Mundo(276)
        w.renascer = 9999
        try:
            cs = []
            nomes = ["Um", "Dois"] if caso.startswith("time") else ["Um"]
            if caso != "caca":
                w.add_quest_matar(30976, "Wolves", 8976, "Grey Wolf", 1, 60, 0, 6 if caso != "quest" else 3, npc_entrega=("Hunter", 1, 260, 0))
            for i, n in enumerate(nomes):
                c = w.add_char(n, x=40.0 + i * 2, y=0.0, campos=CAMPOS, dano=60, hp=90000)
                cs.append(c)
            if caso.startswith("time"):
                w.formar_time("Um", nomes)
            w.add_grupo(6 if not caso.startswith("quest") else 3, 8976, "Grey Wolf", 1, 60, 0, raio=5, hp=240,
                        agressivo=15.0 if caso == "varios batendo" else 0.0)
            for c in cs:
                c.carregar()
                c.L.globals()["SIM_CORPO"] = lambda i, w=w: any(m.id == int(i) and not m.vivo for m in w.mobs.values())
                c.lua(LUA_CORPOS)
                if caso == "time sem a correcao":
                    c.lua("WBOT_CorpoVer = function() end; WBOT_CorpoPendente = function() return nil end; WBOT_LootAntes = function() return false end")
                if caso == "caca":
                    c.lua("WBOT_LigarDesligar()")
                else:
                    c.dar_quest(30976, feito=0)
                    c.lua("WBOT.qSel = {[30976] = true}; WBOT_QSalvarSelG(); WBOT_QLigarDesligar()")
            sim.rodar(w, 75 if not caso.startswith("time") else 90)
            mortos = [m.id for m in w.mobs.values() if m.morto_em is not None]
            pegos = [int(c.L.eval("SIM_N")) for c in cs]
            if caso == "time sem a correcao":
                r.checa(min(pegos) < len(mortos), "(antes ficava corpo para tras: %s de %d)" % (pegos, len(mortos)))
                continue
            r.checa(len(mortos) >= 3 and all(p == len(mortos) for p in pegos), "%s: catou todos os corpos (%s de %d)" % (caso, pegos, len(mortos)))
            if caso == "quest":
                r.checa(30976 in cs[0].feitas, "e entregou a quest depois")
            checa_erros(r, cs)
        finally:
            w.fechar()
    # encantar: parte 2 vazia usa a parte 1 / a arma do corpo
    w = sim.Mundo(277)
    try:
        c = w.add_char("Enc", campos=CAMPOS)
        c.carregar()
        c.lua("""
EV_EQUIP_PART_MAINTRUMP, EV_EQUIP_PART_SUBTRUMP1, EV_EQUIP_PART_SUBTRUMP2 = 71, 72, 73
function uiItemGetCurEquipItemByPart(p) if p == 71 then return 1099, 550 elseif p == 72 then return 1100, 70 end return 0, 0 end
WBOT_SetCfg('WBotEnc', '1'); WBOT_SetCfg('WBotEncBag', '')
for i = 1, 6 do local a, b = WBOT_EncChaves(i); WBOT_SetCfg(a, ''); WBOT_SetCfg(b, '') end
for i = 1, 3 do WBOT_EncFixGravar(i, nil, nil) end
""")
        ve = lambda: c.lua("local a, b, p, s = WBOT_EncEscolher(WBOT_Agora(), true); return tostring(a) .. ' ' .. tostring(b)")
        r.checa(c.lua("return WBOT_EncTemItem()") and ve() == "1099 550", "tudo vazio: a arma do corpo (%s)" % ve())
        c.lua("WBOT_EncFixGravar(1, 1099, 550); WBOT_EncFixGravar(2, 1100, 70)")
        r.checa(ve() == "1099 550", "parte 1 com arma: encanta a arma (%s)" % ve())
        c.lua("WBOT.enc.cheios = {[1099] = WBOT_Agora() + 99}")
        r.checa(ve() == "1100 70", "arma cheia: o assistente (%s)" % ve())
        c.lua("WBOT.enc.cheios = {}; local a, b = WBOT_EncChaves(1); WBOT_SetCfg(a, '1100'); WBOT_SetCfg(b, '70')")
        r.checa(ve() == "1100 70", "parte 2 preenchida: vale a parte 2 (%s)" % ve())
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
        corpos = int(c.L.eval("(function() local n = 0 for _ in SIM_PAIRS(SIM_CORPOS) do n = n + 1 end return n end)()"))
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

def guild_rank():
    """v3.27 (pedido do usuario, com prints da Ranking List > Guild): aba Guilds: le a tabela do jogo 1 vez por hora (um
    client so), guarda por mundo e mostra quem mais ganhou prosperity no periodo."""
    r = Relatorio("Guilds: ranking de atividade")
    w = sim.Mundo(3270)
    try:
        cs = [w.add_char(n, campos=CAMPOS) for n in ("Um", "Dois")]
        for c in cs:
            c.carregar()
            c.lua("""WLOGIN_MUNDO_ATUAL = "Ruby Lotus (NEW)"; PEDIDOS = 0
                TAB = {{Name = "Alfa", Level = 3, Point = 2500, Leader = "La"}, {Name = "Beta", Level = 2, Point = 1900, Leader = "Lb"},
                       {Name = "Gama", Level = 1, Point = 300, Leader = "Lc"}, {Name = "Nova", Level = 1, Point = 50, Leader = "Ld"}}
                uiRankUpdateGuildRank = function() PEDIDOS = PEDIDOS + 1; RESP = true end
                uiRankGetGuildRankData = function() return {List = TAB} end""")
        arq = cs[0].L.eval("WBOT_GRankArq()")
        r.checa(arq.endswith("wbot_grank@Ruby_Lotus.txt"), "arquivo do mundo: %s" % os.path.basename(arq))
        agora = int(cs[0].L.eval("os.time()"))
        dia = 86400
        with open(arq, "w") as f:
            for t, v in ((agora - 8 * dia, (1000, 1900, 300)), (agora - 3 * dia, (1500, 1900, 300)), (agora - dia, (2400, 1700, 300))):
                f.write("T\t%d\n" % t + "".join("G\t%s\t1\t%d\tL\n" % x for x in zip(("Alfa", "Beta", "Gama"), v)) + "E\n")
            f.write("T\t%d\nG\tAlfa\t1\t9\tL\n" % agora)      # leitura pela metade: ignorada
        for _ in range(900):
            w.passo(0.2)
            for c in cs:
                if c.L.eval("RESP == true"):
                    c.lua("RESP = nil; WBOT_Bloq_OnEvent(WBOT_TICK_OBJ, 'RefreshRankResult', {})")
        ped = sum(int(c.L.eval("PEDIDOS")) for c in cs)
        r.checa(ped == 1, "passou da hora: so 1 client perguntou (%d)" % ped)
        c = cs[1]
        n = int(c.L.eval("table.getn(WBOT_GRankLer(WBOT_GRankArq()))"))
        r.checa(n == 4, "leitura nova guardada, sem perder as antigas (%d)" % n)
        c.lua("WBOT_Alternar(); WBOT_Pagina('grank')")
        tx = lambda k, i: str(c.L.eval("WBOT_Filho('lbGr%s%d'):getText()" % (k, i)))
        lin = lambda i: [tx(k, i) for k in "GLPDMUC"]
        r.checa(c.L.eval("SIM_WIDGET('wbGRank')._visivel") is True and tx("G", 1) == "Beta" and tx("D", 1) == "+200", "ultimo dia: %s" % lin(1))
        c.lua("WBOT_GRankPeriodo(3)")
        r.checa(tx("G", 1) == "Alfa" and tx("D", 1) == "+1,500" and tx("M", 1) in ("187", "188") and tx("C", 1) == "La", "7 dias: %s" % lin(1))
        r.checa(tx("U", 1) == "last 25 h", "leituras espacadas: nao finge precisao (%s)" % tx("U", 1))
        gama = [i for i in range(1, 5) if tx("G", i) == "Gama"][0]
        r.checa(tx("D", gama) == "0" and tx("U", gama) == "none in 8 d", "guild parada: %s" % lin(gama))
        nova = [i for i in range(1, 5) if tx("G", i) == "Nova"][0]
        r.checa(tx("D", nova) == "new +50", "guild nova: %s" % lin(nova))
        c.lua("WBOT_GRankClique()")
        r.checa(int(c.L.eval("PEDIDOS")) + int(cs[0].L.eval("PEDIDOS")) >= 1, "botao Update now: %s" % c.L.eval("WBOT_Filho('lbGrMsg'):getText()"))
        # tabela de outro mundo nao entra; mundo desconhecido no oficial nao grava
        c.lua("TAB = {{Name = 'Outra', Level = 1, Point = 5, Leader = 'x'}}")
        r.checa(c.L.eval("WBOT_GRankJuntar(WBOT_GRankJogo(), true)") is False, "guilds de outro mundo: nao mistura")
        checa_erros(r, cs)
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


def rota_quest_perto_antes_da_longe():
    """v2.273 (Char34, 28/12): entregou a 12 no Hunter Zhang e foi a 1980 de distancia pela 62, com a 25 do proprio Hunter
    Zhang fora da lista do jogo; Stop/Start continuava a mesma ida; a quest pega na mao era ignorada."""
    r = Relatorio("Quest route: quest do lado antes da longe (Char34)")
    for caso in ("fora da lista", "nao oferece", "marcada na mao", "start"):
        w = sim.Mundo(273)
        try:
            zhang, longe = ("Hunter Zhang", 1, 20, 0), ("Planted Agent", 1, 1900, 0)
            w.add_quest_matar(30925, "Villagers' Food", 8925, "Small Mushroom", 1, 90, 0, 3, npc_entrega=zhang)
            w.add_quest_matar(30962, "Battle Horses", 8962, "Battle Horse", 1, 1950, 0, 3, npc_entrega=longe)
            w.add_grupo(4, 8925, "Small Mushroom", 1, 90, 0, raio=6, hp=120)
            zn = [n for n in w.npcs if n["nome"] == "Hunter Zhang"][0]
            ln = [n for n in w.npcs if n["nome"] == "Planted Agent"][0]
            if caso != "fora da lista":
                zn["quests"].remove(30925)            # o NPC nao oferece
            c = w.add_char("Char34", campos=CAMPOS, hp=90000, dano=200)
            c.carregar()
            c.lua("WBOT_ZONAS = {{1, 1, -50, 60, 300, -60, 1, 60, 'Zone A'}, {2, 1, 1500, 60, 2200, -60, 1, 60, 'Zone B'}}")
            c.lua("WBOT_QROTA = {[30925] = {5, 1, 99, 0, 1200, {}, %d, %d, {1, 90, 0, 3}}, [30962] = {6, 1, 99, 0, 1025, {}, %d, %d, {}}}"
                  % (zn["tipo"], zn["tipo"], ln["tipo"], ln["tipo"]))
            for g in (zn, ln):
                c.lua("WBOT_QROTA_NPC[%d] = {'%s', 1, %d, %d}" % (g["tipo"], g["nome"], g["x"], g["y"]))
            # a lista do jogo so traz a longe
            c.lua("WBOT_RotaQPodem = function() return {[30962] = {1, 1900, 0, 'Planted Agent', %d}}, 1 end" % ln["tipo"])
            if caso in ("marcada na mao", "start"):
                c.lua("WBOT_ROTA_PERGUNTA = 0")
            c.lua("WBOT_SetCfg('WBotQRota', '1'); WBOT_SetCfg('WBotQPxO', '1'); WBOT_QLigarDesligar(true)")
            alvo = lambda: c.lua("return WBOT.qProx and WBOT.qProx.alvo or 0")
            if caso == "fora da lista":
                sim.rodar(w, 25)
                r.checa(30925 in [q for _, q in c.aceitas], "pega a do NPC ao lado, mesmo fora da lista do jogo (%s)" % c.aceitas)
                r.checa(c.x < 200, "nao foi para longe (x=%d)" % c.x)
            elif caso == "nao oferece":
                sim.rodar(w, 60)
                r.checa(alvo() == 30962 and c.x > 100, "o NPC nao oferece: pergunta e segue para a longe (x=%d)" % c.x)
                r.checa(c.lua("return WBOT.rotaPular[30925] - WBOT_Agora() > 1800"), "e nao pergunta de novo logo")
            else:
                sim.rodar(w, 8)
                r.checa(alvo() == 30962, "%s: ia para a longe" % caso)
                c.dar_quest(30925, feito=0)
                if caso == "marcada na mao":
                    sim.rodar(w, 5)
                    r.checa(alvo() == 30962, "aceita sem marcar: continua a ida")
                    c.lua("WBOT.qSel[30925] = true")
                    sim.rodar(w, 25)
                    r.checa(alvo() == 0 and c.quests.get(30925, {}).get("feito", 3) > 0, "marcou: larga a ida e faz a marcada")
                else:
                    c.lua("WBOT_QLigarDesligar(true); WBOT_SetCfg('WBotQSel', '30925'); WBOT_QLigarDesligar()")
                    sim.rodar(w, 25)
                    r.checa(alvo() == 0 and c.quests.get(30925, {}).get("feito", 3) > 0, "Stop/Start: escolhe de novo, faz a marcada")
            checa_erros(r, [c])
        finally:
            w.fechar()
    # caixas de boss da Fantasy Palace: da para desmarcar a ultima
    w = sim.Mundo(274)
    try:
        c = w.add_char("Boss", campos=CAMPOS)
        c.carregar()
        c.lua("WBOT.cvSel = 4; WBOT_SetCfg('WBotBoss4', '1000'); WBOT_CvBoss({getChecked = function() return false end}, 1)")
        r.checa(c.lua("return WBOT_GetCfg('WBotBoss4')") == "0000", "desmarcou o unico boss")
        r.checa(not c.L.eval("SIM_WIDGET('cbCvB1')._marcado == true"), "a caixa aparece desmarcada")
        r.checa(c.lua("local s = WBOT_CaveBossSel(4); return s[1] and s[2] and s[3] and s[4]"), "nenhum marcado = a rota faz todos")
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
    pela conversa e o teleporte da Witch, no oficial e no Nimbus (funcoes de NPC so depois do WBOTT; teleporte em Lua).
    v2.249 (log do Char30 24/12): client recarregado 10 vezes (-wbotr): cada dialogo chega 11 vezes; o bot clicava 11 x 11 e
    ficava mais de 1 min parado em "Cave: Ready" com o boss ja morto."""
    r = Relatorio("Cave run: conversa com os bosses da Snake Cave (oficial, Nimbus e recarregado 10x)")
    for nimbus, ouvintes in ((False, 0), (True, 0), (False, 10), (False, -10)):
        qual = "Nimbus" if nimbus else ("oficial" if not ouvintes else "recarregado 10x" + ("" if ouvintes > 0 else " sem dono"))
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
            c.lua("SIM_OUVINTES = %d" % abs(ouvintes) + ("; WBOT_TICK_OBJ = SIM_WIDGET('wtWBotTick')" if ouvintes > 0 else ""))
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
            dupla = [w.add_mob(t, n, 2, x, y, hp=100, dano=2, agressivo=0) for t, n, x, y in (
                (144, "Elite Jungle Boa", 325, -130), (144, "Elite Jungle Boa", 327, -122),
                (150, "Elite Ghost Fire", 135, 54), (151, "Elite Vampire Ghost", 139, 59))]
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
            quer = {"1000": [True] * 4, "0100": [False, False, True, True], "1111": [False] * 4}[escolha]
            r.checa([m.vivo for m in dupla] == quer, "%s: duplas do caminho de volta (v3.26): vivos %s" % (escolha, [m.vivo for m in dupla]))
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
        r.checa(all(ve("btTm0_%d" % k) == (k <= 10 or (k != 12 and bool(g.lua("return WBOT_SouLider() == true")))) for k in range(1, 16)) and not ve("btTm%d_1" % i_com), "All aberto: 10 botoes + os do lider, os outros fechados")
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
        r.checa(len(bts) == 15 and [b.get("Text") for b in bts] == ["Come", "Attack", "Follow", "Mount", "Start", "Hold", "Back", "Mail", "Sell", "Reset"] + (["Reset team", "", "Free", "Dice", "Lead"] if i == 0 else ["Leader"] + [""] * 4) and fim <= 74, "XML membro %d: 15 botoes, altura %d" % (i, fim))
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

LUA_ARMAS = """
    EV_EQUIP_PART_MAINTRUMP = 30; SIM_NV = 22; CORPO = nil; BAG = {}; IT = {}; TIROU = 0; STARTS = {}; SO_CORPO = false
    NOMES = {[552] = 'Sky Thunder Chain Simitar', [551] = 'Purple Crystal Chain Simitar', [561] = 'Sky Iron Dagger', [562] = 'Green Rock Dagger', [570] = 'Hasty Shoes'}
    -- arma: id, tipo, nivel, maximo, nivel para usar, cor, +, tipo do item
    function ARMA(o, cid, lv, mx, need, cor, mais, tp, up)
        IT[o] = {TableId = cid, Level = lv, MaxUpdateLevel = mx, EquipNeedLevel = need, Color = cor or 2, SmithingLevel = mais or 0,
            Type = tp or 1, UpdateLevel = up or lv, WeaponNimbus = 0, GemmyAttribId1 = 0, GemmyAttribId2 = 0, Bind = 1, n = 0}
    end
    function NABOLSA(o) for i, x in ipairs(BAG) do if x == o then return i end end end
    local g = uiGetMyInfo
    SIM_NP = 10
    uiGetMyInfo = function(k) if k == 'Np' then return SIM_NP, 10 elseif k == 'Exp' then return SIM_NV end; return g(k) end
    uiItemGetCurEquipItemByPart = function(p) if p == 30 and CORPO then return CORPO, IT[CORPO].TableId end; return 0, 0 end
    uiItemGetEquipedItemInfoByObjectId = function(o) if CORPO == o then return IT[o] end end
    uiItemGetBagItemInfoByObjectId = function(o) if NABOLSA(o) then return IT[o] end end
    uiItemGetItemClassInfoByTableIndex = function(c) return {Name = NOMES[c] or ('Item ' .. tostring(c)), Icon = 'i', Type = (c == 570) and 2 or 1} end
    uiItemGetItemBagCount = function() return 1 end
    uiItemGetItemBagInfoByIndex = function() return 4, 10 end
    uiItemGetItemInfoByCoord = function(b, l, c) local o = BAG[l * 10 + c + 1]; if o then return o, IT[o].TableId end end
    uiItemUnequip = function(p) if CORPO then TIROU = TIROU + 1; table.insert(BAG, CORPO); CORPO = nil end end
    uiItemEquipItemByPart = function(o, p) local i = NABOLSA(o); if i then table.remove(BAG, i); if CORPO then table.insert(BAG, CORPO) end; CORPO = o end end
    -- como no jogo: item no maximo dele nao responde; no corpo tambem nao
    uiItemUpdate_GetItemInfo = function(o) local v = IT[o]; if v and NABOLSA(o) and v.Level < v.MaxUpdateLevel then return NOMES[v.TableId], 'i', v.Level, v.n, 100 end end
    uiItemUpdate_CheckUpdateWeaponItem = function(o) return IT[o] ~= nil end
    -- cada energia cheia sobe 2 niveis, sem passar do maximo nem do personagem; ali a barra enche ate 99
    uiItemUpdate_ItemUpdateStart = function(o)
        table.insert(STARTS, o); WBOT_EncEvento('CEV_ITEM_UPTATE_WEAPON_BEGIN')
        local v = IT[o]
        local l = math.min(v.Level + 2, v.MaxUpdateLevel, SIM_NV)
        if l == v.Level then v.n = 99 end
        v.Level, v.UpdateLevel, SIM_NP = l, l, 0
        WBOT.enc.rodandoDesde = WBOT_Agora() - 60
        WBOT_EncEvento('CEV_ITEM_UPTATE_WEAPON_END') end
"""


def encantar_prioridade():
    """v3.10 (usuario: "esta encantando armas aleatorias dentro da bolsa; so depois de encantar no nivel maximo o item que esta
    encantando, do level atual do personagem")."""
    r = Relatorio("Encantar: a bolsa so depois do nivel maximo da minha arma")
    w = sim.Mundo(400)
    try:
        c = w.add_char("Enc", campos=CAMPOS, cfg={"WBotEnc": "1", "WBotEncCheia": "1", "WBotEncBag": "1", "WBotVendeK": "1:0"})
        c.carregar()
        c.lua(w.lua_bolsa_dados())
        c.lua(LUA_ARMAS + """
            WBOT_VENDE_O = {[551] = 1, [552] = 1, [561] = 1, [562] = 1}; WBOT_VENDE_N = WBOT_VENDE_O
            WBOT_GuardProtege = function() return false end
            ARMA(1, 552, 12, 30, 20); CORPO = 1
            ARMA(2, 562, 1, 30, 20); ARMA(3, 551, 1, 20, 10); ARMA(4, 561, 1, 20, 10, 0); ARMA(5, 551, 20, 20, 10, 3, 6)
            BAG = {4, 2, 3, 5}""")
        def esc():
            return c.lua("local a, b, e, s = WBOT_EncEscolher(WBOT_Agora(), true); return a or (e and ('espera ' .. e)) or 'nada'")
        r.checa(esc() == 1, "arma 12/30 no level 22: ela primeiro (%s)" % esc())
        c.lua("WBOT.enc.cheios = {[1] = WBOT_Agora() + 600}")
        r.checa(esc() == "espera 1", "ela parada por um tempo (bolsa cheia, o jogo cortou): espera, nao pega a bolsa (%s)" % esc())
        c.lua("WBOT.enc.cheios = {}")
        # energia enchendo sempre
        for _ in range(14):
            c.lua("SIM_NP = 10; WBOT.enc.proxCheia = 0; WBOT.enc.pausaAte = 0; WBOT.enc.prox = 0")
            sim.rodar(w, 14)
        s = [int(x) for x in c.L.globals().STARTS.values()]
        r.checa(s[:5] == [1] * 5 and 1 not in s[5:], "a minha ate 22/30 antes de qualquer outra (%s)" % s)
        r.checa(len(s) > 6 and s[5] == 3 and set(s[5:]) == {3}, "depois a da bolsa do mesmo tipo, uma so ate o fim (%s)" % s)
        r.checa(4 not in s and 5 not in s, "nunca a marcada para vender nem a que ja esta no maximo")
        r.checa(c.L.eval("CORPO") == 1, "a minha arma no corpo no fim (%s)" % c.L.eval("CORPO"))
        # tudo no maximo: nao tira a arma a toa
        c.lua("IT[3].Level, IT[3].UpdateLevel, IT[2].Level = 20, 20, 22; WBOT_SetCfg('WBotEncBagOid', ''); TIROU = 0; STARTS = {}")
        for _ in range(5):
            c.lua("SIM_NP = 10; WBOT.enc.proxCheia = 0; WBOT.enc.pausaAte = 0; WBOT.enc.prox = 0")
            sim.rodar(w, 14)
        s = [int(x) for x in c.L.globals().STARTS.values()]
        r.checa(s == [1] and c.L.eval("TIROU") <= 2, "sobra de energia: enche a barra da minha uma vez e para (%s, tirou %s)" % (s, c.L.eval("TIROU")))
        c.lua("SIM_NV = 24; WBOT.enc.pausaAte = 0")
        r.checa(esc() == 1, "subiu de level: volta a minha arma (%s)" % esc())
        c.lua("IT[1].Level = 30")
        r.checa(esc() == 2, "a minha 30/30: nem tenta (%s)" % esc())
        c.lua("ARMA(6, 570, 39, 50, 5, 1, 0, 2, 18); SIM_NV = 47; table.insert(BAG, 6)")
        e = [c.lua("local a = WBOT_EncEstado(6); return a")]
        c.lua("SIM_NV = 40")
        e.append(c.lua("local a = WBOT_EncEstado(6); return a"))
        r.checa(e == ["falta", "cap"], "talisma assistente: sobe de 2 em 2 ate o level do personagem (%s)" % e)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def arma_trocada_na_mao():
    """v3.10: o jogador trocou de arma na mao: depois de encantar volta a nova, nao a antiga; sem arma na mao, o bot pega
    outra do mesmo tipo antes de qualquer uma, e isso nao vira a arma dele."""
    r = Relatorio("Arma trocada pelo jogador: o Enhance segue a nova")
    w = sim.Mundo(401)
    try:
        c = w.add_char("Troca", campos=CAMPOS, cfg={"WBotEnc": "1", "WBotEncCheia": "1"})
        c.carregar()
        c.lua(LUA_ARMAS + "SIM_NP = 0; ARMA(1, 552, 12, 30, 20); ARMA(2, 562, 10, 30, 20); ARMA(3, 551, 5, 20, 10); CORPO = 1; BAG = {2}"
              "; WBOT_SetCfg('WBotEncOid', '1'); WBOT_SetCfg('WBotEncCls', '552'); WBOT_LigarDesligar()")
        sim.rodar(w, 5)
        r.checa(c.lua("return WBOT_GetCfg('WBotEqFix1Cls')") == "552", "a arma do corpo e a fixa")
        c.lua("uiItemEquipItemByPart(2, 30)")
        sim.rodar(w, 5)
        r.checa(c.lua("return WBOT_GetCfg('WBotEqFix1Cls') .. '/' .. WBOT_GetCfg('WBotEncCls')") == "562/562",
                "trocou na mao: a fixa e o campo do Enhance passam para a nova (%s)" % c.lua("return WBOT_GetCfg('WBotEqFix1Cls') .. '/' .. WBOT_GetCfg('WBotEncCls')"))
        c.lua("SIM_NP = 10")
        sim.rodar(w, 40)
        s = [int(x) for x in c.L.globals().STARTS.values()]
        r.checa(s == [2] and c.L.eval("CORPO") == 2, "encantou a nova e ela voltou ao corpo (%s, %s)" % (s, c.L.eval("CORPO")))
        # a arma sumiu: a do mesmo tipo (Dagger) antes da outra
        c.lua("ARMA(7, 561, 1, 20, 10); CORPO = nil; BAG = {1, 7}")
        sim.rodar(w, 5)
        r.checa(c.L.eval("CORPO") == 7, "sem arma: pega a do mesmo tipo (%s)" % c.L.eval("CORPO"))
        r.checa(c.lua("return WBOT_GetCfg('WBotArmaCls')") == "562", "e a dele continua sendo a outra")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def bolsa_vende_armas():
    """v3.10 (usuario: "deve vender as weapons no painel, como armors, belts; se ela for encantada por qualquer level que seja, o
    bot nao pode vender mesmo que seja weapon white")."""
    r = Relatorio("Auto sell: vende armas sem encantamento")
    w = sim.Mundo(402)
    try:
        w.add_item(551, "Purple Crystal Chain Simitar", 1)
        w.add_item(570, "Hasty Shoes", 2)
        w.add_npc(9500, "Grocer", 1, 60, 0)["func"] = ["shop"]
        c = w.add_char("Vendedor", campos=CAMPOS, cfg={"WBotVendeK": "1:0,1:1,0:0"})
        c.carregar()
        c.lua(w.lua_bolsa_dados())
        for cor in (0, 0, 0, 0, 0, 1, 2):
            c.dar_item(551, cor=cor)
        c.dar_item(570, cor=0)
        c.lua("""local g = uiItemGetBagItemInfoByObjectId; EXTRA = {}
            uiItemGetBagItemInfoByObjectId = function(o) local v = g(o); if v == nil then return nil end
                v.Level, v.UpdateLevel, v.WeaponNimbus, v.SmithingLevel, v.GemmyAttribId1, v.GemmyAttribId2, v.MaxUpdateLevel = 1, 1, 0, 0, 0, 0, 20
                for k, x in pairs(EXTRA[o] or {}) do v[k] = x end
                return v end
            local l = WBOT_BolsaItens()
            EXTRA[l[2].oid] = {Level = 2, UpdateLevel = 2}; EXTRA[l[3].oid] = {WeaponNimbus = 5}; EXTRA[l[4].oid] = {SmithingLevel = 1}
            NOENC = l[5].oid; WBOT_SetCfg('WBotEncOid', tostring(NOENC)); WBOT_SetCfg('WBotEncCls', '551')
            WBOT_BolsaIrVenderClique()""")
        sim.rodar(w, 60)
        r.checa(sorted((v[1], v[2]) for v in c.vendidos) == [(551, 0), (551, 1)], "vendeu a branca e a verde nunca encantadas (%s)" % c.vendidos)
        sobra = sorted((v["cid"], v["cor"]) for v in c.bolsa.values())
        r.checa(sobra == [(551, 0)] * 4 + [(551, 2), (570, 0)], "ficaram: nivel 2, com energia, +1, a do Enhance, a azul e o talisma (%s)" % sobra)
        pq = c.lua("return WBOT_BolsaPorque((WBOT_BolsaItens()))")
        r.checa("3 enhanced weapon" in pq, "o log diz por que (%s)" % pq)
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

def caverun_quest_continua():
    """v2.240 (usuario: "se der play na metade do caminho, ele continuar do ponto que parou, verificando pela quest"; Char30 em
    196,-43 com o Avatar morto voltou 1200 passos ate ele): Stop/Start e -wbotr no meio da Snake Cave."""
    r = Relatorio("Cave run: quest de guilda continua do ponto onde parou")
    NOME = {146: "Elite Jungle King Boa", 147: "Elite Servant of Snake Head", 148: "Elite Snake Captor", 149: "Elite Snake Head",
            154: "Elite Golden Horn Boa", 155: "Elite Captain of Snake Head", 156: "Dicephalous Snake", 158: "Avatar of Snake Demon"}
    cheio = {146: 6, 147: 6, 148: 6, 149: 6, 154: 0, 155: 0, 156: 1, 158: 1}
    #         titulo, x, y, contadores, porta fechada, ponto esperado, nao pode ir a
    casos = [("depois do teleporte, porta aberta", 196, -43, cheio, False, (137, 57), (117, -139)),
             ("depois do teleporte, porta fechada", 196, -43, cheio, True, (117, -139), None),
             ("no meio da espiral", 78, -112, {**cheio, 147: 6, 148: 4, 149: 3, 158: 0}, True, None, (237, -143))]
    for tit, x, y, cont, fechada, alvo, evita in casos:
        w = sim.Mundo(2400)
        try:
            w.renascer = 9999
            c = w.add_char("Char30", x=x, y=y, campos=CAMPOS, cfg={"WBotCaveRun": "2G", "WBotMontar": "0"})
            c.cena, c.vel = 2, 12
            if fechada:
                w.add_npc(173, "Sealed gate", 2, 195, -11)
            c.carregar()
            det = "".join('<Line><Item text="Kill %s " /><Item text="%d/%d" /></Line>' % (NOME[t], v, 1 if t in (156, 158) else 6)
                          for t, v in cont.items())
            c.lua("""WBOT_QLista = function() return {{476, "Snake"}} end
                uiTaskCanFinishTask = function() return false end
                uiTaskGetTaskInfo = function(q) return {Detail = {target = '%s', request = ""}} end""" % det)
            w.grade = grade_da_cave(c.L, 2)
            c.lua("WBOT_LigarDesligar()")
            sim.rodar(w, 8)
            q = lambda: tuple(int(c.L.eval("WBOT_CAVE_ROTA[2][WBOT.qRota.i][%d]" % k)) for k in (1, 2))
            p = q()
            if alvo:
                r.checa(p == alvo, "%s: vai para %s (esperado %s)" % (tit, p, alvo))
            else:
                m = c.L.eval("WBOT_KillDist(2, %d, %d)" % (x, y))
                r.checa(p != evita and m(p[0], p[1]) <= 130, "%s: comeca perto, em %s (%.0f andando)" % (tit, p, m(p[0], p[1])))
            if not alvo:
                # limpa pontos e da Stop / Start: nao repete os limpos
                sim.rodar(w, 50)
                feitos = int(c.L.eval("(function() local n = 0; for _ in pairs(WBOT_KILL_INST.feito) do n = n + 1 end return n end)()"))
                antes = q()
                c.lua("WBOT_LigarDesligar()")
                sim.rodar(w, 2)
                c.lua("WBOT_LigarDesligar()")
                sim.rodar(w, 2)
                novo = not bool(c.L.eval("WBOT_KILL_INST.feito[WBOT.qRota.i] == true"))
                r.checa(feitos >= 5 and novo, "%s: Stop/Start nao repete ponto feito: %s (era %s; %d feitos)" % (tit, q(), antes, feitos))
                sim.rodar(w, 90)
                log = open(c.L.eval("WBOT_CFG_DIR") + "wbot_follow_Char30.txt", encoding="latin-1").read()
                r.checa("starting at point" in log and bool(c.L.eval("WBOT_KILL_INST.feito[20] == true and WBOT_KILL_INST.feito[19] == true")),
                        "%s: buscou os pontos que ficaram para tras" % tit)
                r.linhas.append("       " + " | ".join(l[22:].strip()[:90] for l in log.splitlines() if "CAVE quest" in l or "Going to" in l))
                c.lua("WBOT_KillGravar(WBOT_Agora(), 'Char30', 1)")
                r.checa(bool(c.L.eval("WBOT_KILL_INST == nil")), "saiu da cave: esquece")
            checa_erros(r, [c])
        finally:
            w.fechar()
    return r


def _hh_conta(c, faltam):
    """contadores da 459 (reputacao da HH): faltam = {tipo: quantos}"""
    c.lua("""KC = {}
        WBOT_QLista = function() return {{459, "HH"}} end
        uiTaskGetTaskInfo = function(q) local t = {}
            for _, v in pairs(KC) do table.insert(t, '<Line><Item text="Kill ' .. v[1] .. ' " /><Item text="' .. v[2] .. '/' .. v[3] .. '" /></Line>') end
            return {Detail = {target = table.concat(t, ""), request = ""}} end
        uiTaskCanFinishTask = function(q) for _, v in pairs(KC) do if v[2] < v[3] then return false end end return true end""")
    ped = {267: 8, 268: 8, 269: 8, 270: 8, 271: 8, 260: 1, 263: 1}
    c.lua("KC = {%s}" % ",".join('{"%s",%d,%d}' % (HH_NOME[t].strip(), n - faltam.get(t, 0), n) for t, n in ped.items()))


def hh_chegada_longe_do_boss():
    """v2.242 (print do usuario: "quero que desvie desse boss, passe o maximo longe dele, e um corredor estreito"): Callet Head
    Young Stand-in em -360,-430: o lider passa rente a parede, sem parar para lutar, e quem segue passa junto."""
    r = Relatorio("Happiness Hall: entrada longe do boss do corredor")
    w = sim.Mundo(2420)
    try:
        w.renascer = 9999
        boss = w.add_mob(69, "Callet Head Young Stand-in", 1, -360, -430, hp=9000, dano=60, agressivo=7)
        w.add_mob(68, "Callet", 1, -376, -429, hp=300, dano=3, agressivo=6)
        g = w.add_char("Char30", x=-444, y=-440, campos=CAMPOS, cfg={"WBotCaveRun": "3G", "WBotMontar": "0"})
        s = w.add_char("Char23", x=-444, y=-443, campos=CAMPOS, cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotMontar": "0"})
        w.formar_time("Char30", ["Char30", "Char23"])
        for c in (g, s):
            c.vel = 6
            c.carregar()
            c.lua("WBOT_LigarDesligar()")
        perto = {c.nome: 999 for c in (g, s)}
        while w.t < 90 and math.hypot(g.x + 343, g.y + 287) > 8:
            w.passo(0.2)
            for c in (g, s):
                perto[c.nome] = min(perto[c.nome], math.hypot(c.x + 360, c.y + 430))
        r.checa(math.hypot(g.x + 343, g.y + 287) <= 8, "chegou na entrada em %d s (%.0f,%.0f)" % (w.t, g.x, g.y))
        r.checa(perto["Char30"] >= 7.2, "lider passou a %.1f do boss" % perto["Char30"])
        r.checa(boss.aggro is None and boss.hp == boss.maxhp, "o boss nao foi puxado")
        t1 = w.t
        while w.t < t1 + 30 and math.hypot(g.x - s.x, g.y - s.y) > 15:
            w.passo(0.2)
            perto["Char23"] = min(perto["Char23"], math.hypot(s.x + 360, s.y + 430))
        r.checa(math.hypot(g.x - s.x, g.y - s.y) <= 25 and perto["Char23"] >= 7.2, "quem segue veio junto (a %.0f; passou a %.1f do boss)" % (
            math.hypot(g.x - s.x, g.y - s.y), perto["Char23"]))
        checa_erros(r, [g, s])
    finally:
        w.fechar()
    return r


def hh_termina_sem_arrastar():
    """v2.242 (log do Char30 23/12 13:37): quest pronta em 380,172: ia para o Servant Child (530,121) pelas salas cheias, sem
    revidar. Com o Guild Token usa daqui; sem ele volta pela entrada, por onde ja limpou, e revida quem bater."""
    r = Relatorio("Happiness Hall: quest pronta no meio da cave sai sem arrastar mobs")
    for token in (True, False):
        w = _guilda_mundo(2421)
        try:
            for x, y in ((410, 149), (425, 137), (447, 151), (453, 129)):
                w.add_mob(276, "Elite Monk Ranger", 3, x, y, hp=500, dano=4, agressivo=8)
            atras = w.add_mob(269, "Elite Blackshirt Bandit", 3, 316, 181, hp=300, dano=3, agressivo=8)
            w.add_npc(417, "Servant Child", 3, 530, 121)["saida"] = (1, -343, -287)
            w.add_npc(279, "Elite Axe Monk Soldier ", 3, 55, 30)["saida"] = (1, -343, -287)
            c = _guilda_char(w, "Char30", {"WBotCaveRun": "3G"}, token=token, x=380.0, y=172.0)
            c.cena, c.vel = 3, 6
            _hh_conta(c, {})
            w.grade = grade_da_cave(c.L, 3)
            c.lua("WBOT_LigarDesligar()")
            xmax = 0
            while w.t < 200 and c.cena == 3:
                w.passo(0.2)
                xmax = max(xmax, c.x if c.cena == 3 else 0)
            r.checa(c.cena == 1, "token=%s: saiu em %d s (%s)" % (token, w.t, c.L.eval("SIM_WIDGET('lbEstado')._texto")))
            r.checa(xmax < 395, "token=%s: nao foi para as salas cheias (x max %.0f)" % (token, xmax))
            if token:
                r.checa(w.t <= 25, "usou o Guild Token de dentro da cave")
            else:
                r.checa(not atras.vivo, "revidou quem bateu no caminho da saida")
            checa_erros(r, [c])
        finally:
            w.fechar()
    return r


def hh_boss_com_cura_e_marcados():
    """v2.242 (usuario): (1) antes do boss o tank espera a fada curar todos (a Fay so curava abaixo de "Heal at"); (2) boss
    marcado junto com a quest de guilda: vai mesmo que a quest nao peca; (3) um mob que so da esquiva nao e arrastado."""
    r = Relatorio("Happiness Hall: cura antes do boss, bosses marcados e luta antes de andar")
    w = sim.Mundo(2422)
    try:
        w.renascer, w.escala_mob = 9999, 22
        boss = w.add_mob(260, "Monk Mao Tai", 3, 212, 150, hp=1500, dano=2, agressivo=0)
        g = w.add_char("Tank", x=190, y=150, campos=CAMPOS, cfg={"WBotCaveRun": "3G", "WBotMontar": "0", "WBotBoss3": "10000"}, hp=3000)
        f = w.add_char("Fada", x=188, y=150, classe="EV_PARTY_BH", campos=CAMPOS, hp=3000,
                       cfg={"WBotFay": "1", "WBotFKeys": "7", "WBotFIni": "50", "WBotFAte": "95", "WBotFollow": "1",
                            "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotMontar": "0"})
        w.formar_time("Tank", ["Tank", "Fada"])
        for c in (g, f):
            c.cena = 3
            c.carregar()
            _hh_conta(c, {271: 2})
        w.grade = grade_da_cave(g.L, 3)
        f.lua("SIM_LIGAR_CURA(); SIM_CAMPO('ebFKeys', '7'); SIM_CAMPO('ebFIni', '50'); SIM_CAMPO('ebFAte', '95'); WBOT_FayCarregar()")
        g.hp, f.hp = int(g.maxhp * .6), int(f.maxhp * .7)
        for c in (g, f):
            c.lua("WBOT_LigarDesligar()")
        comecou = None
        while w.t < 100 and boss.vivo:
            w.passo(0.2)
            if comecou is None and boss.hp < boss.maxhp:
                comecou = (round(g.hp / g.maxhp * 100), round(f.hp / f.maxhp * 100), w.t)
        r.checa(comecou is not None and min(comecou[:2]) >= 88, "atacou o boss marcado com o time curado (%s)" % (comecou,))
        r.checa(not boss.vivo, "matou o boss marcado que a quest nao pedia")
        checa_erros(r, [g, f])
    finally:
        w.fechar()
    w = sim.Mundo(2423)
    try:
        w.renascer, w.escala_mob = 9999, 22
        a = w.add_mob(267, "Elite Bandit", 3, 101, 47, hp=250, dano=3, agressivo=9)
        b = w.add_mob(268, "Elite Mace Fatso", 3, 97, 45, hp=250, dano=0, agressivo=9)     # so erra
        c = w.add_char("Tank", x=95, y=46, campos=CAMPOS, cfg={"WBotCaveRun": "3G", "WBotMontar": "0"}, hp=3000)
        c.cena = 3
        c.carregar()
        _hh_conta(c, {271: 2})
        w.grade = grade_da_cave(c.L, 3)
        c.lua("WBOT_LigarDesligar()")
        b.aggro = "Tank"
        while w.t < 40 and (a.vivo or b.vivo) and c.x < 125:
            w.passo(0.2)
        r.checa(not a.vivo and not b.vivo, "matou os dois antes de seguir (%s %s, x=%.0f)" % (a.vivo, b.vivo, c.x))
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def hh_lider_volta_ajudar():
    """v2.243 (print do usuario, 23/12 15:59 em 185,110): lider roda "bosses escolhidos", os outros so em Follow; um mob
    ataca quem ficou atras: o lider para, volta e bate nele; e depois de matar o dele nao puxa mob parado."""
    r = Relatorio("Happiness Hall: lider nao abandona quem so segue em luta")
    w = sim.Mundo(2430)
    try:
        w.renascer, w.escala_mob = 9999, 22
        g = w.add_char("Char30", x=172, y=87, campos=CAMPOS, cfg={"WBotCaveRun": "3B", "WBotBoss3": "01000", "WBotMontar": "0"}, hp=6000)
        fol = {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotMontar": "0"}
        a = w.add_char("Char23", x=170, y=86, campos=CAMPOS, cfg=fol, hp=6000)
        b = w.add_char("Char18", x=168, y=85, campos=CAMPOS, cfg=fol, hp=6000)
        cs = (g, a, b)
        w.formar_time("Char30", ["Char30", "Char23", "Char18"])
        parados = [w.add_mob(268, "Elite Mace Fatso", 3, x, y, hp=600, dano=3, agressivo=0) for x, y in ((191, 116), (184, 119))]
        primeiro = w.add_mob(267, "Elite Bandit", 3, 178, 97, hp=300, dano=3, agressivo=6)
        for c in cs:
            c.cena, c.vel = 3, 6
            c.carregar()
        w.grade = grade_da_cave(g.L, 3)
        for c in cs:
            c.lua("WBOT_LigarDesligar()")
        while w.t < 60 and g.y < 108:
            w.passo(0.2)
        m = w.add_mob(267, "Elite Bandit", 3, a.x - 1, a.y, hp=2500, dano=4, agressivo=6)
        m.aggro = "Char23"
        t0, ymax = w.t, 0
        while w.t < t0 + 60 and m.vivo:
            w.passo(0.2)
            ymax = max(ymax, g.y)
        r.checa(not m.vivo and m.dano_de.get("Char30", 0) > 300, "voltou e bateu no mob do time (dano %s, %.0f s)" % (m.dano_de, w.t - t0))
        r.checa(ymax < 135, "nao seguiu a rota com o time em luta (y max %.0f)" % ymax)
        r.checa(all(p.dano_de.get("Char30", 0) == 0 for p in parados), "nao puxou os parados do caminho")
        t1, far = w.t, 0
        while w.t < t1 + 40 and g.y < 170:
            w.passo(0.2)
            far = max(far, math.hypot(g.x - a.x, g.y - a.y))
        r.checa(g.y > 150, "depois seguiu a rota (%.0f,%.0f)" % (g.x, g.y))
        r.checa(far <= 32, "time junto (max %.0f)" % far)
        checa_erros(r, cs)
    finally:
        w.fechar()
    return r


def hh_boss_so_com_o_time():
    """v2.243 (usuario: "esta matando o boss sem o time completo", "ta ignorando o wait for members"): Fa-Yuan parado perto
    do ponto de caca; um bandido ataca o lider (o TAB seguinte pegava o boss); um seguidor atrasado e outro com o bot parado."""
    r = Relatorio("Happiness Hall: boss so com o time completo")
    w = sim.Mundo(2431)
    try:
        w.renascer, w.escala_mob = 9999, 22
        g = w.add_char("Char30", x=297, y=170, campos=CAMPOS, cfg={"WBotCaveRun": "3B", "WBotBoss3": "01000", "WBotMontar": "0"}, hp=6000)
        fol = {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotMontar": "0"}
        a = w.add_char("Char23", x=254, y=190, campos=CAMPOS, cfg=fol, hp=6000)
        b = w.add_char("Char21", x=250, y=192, campos=CAMPOS, cfg=fol, hp=6000)
        cs = (g, a, b)
        w.formar_time("Char30", ["Char30", "Char23", "Char21"])
        boss = w.add_mob(263, "Fa-Yuan", 3, 278, 138, hp=3000, dano=4, agressivo=0)
        w.add_mob(269, "Elite Blackshirt Bandit", 3, 296, 143, hp=300, dano=4, agressivo=9)
        for c in cs:
            c.cena, c.vel = 3, 6
            c.carregar()
        w.grade = grade_da_cave(g.L, 3)
        for c in (g, a):
            c.lua("WBOT_LigarDesligar()")
        longe, aviso, t_lig, no_boss = 0, False, None, None
        while w.t < 200 and boss.vivo:
            w.passo(0.2)
            st = str(g.L.eval("SIM_WIDGET('lbEstado')._texto"))
            if "waiting Char21" in st and "bot stopped" in st:
                aviso = True
                if t_lig is None:
                    t_lig = w.t
            if t_lig and w.t > t_lig + 15 and not b.L.eval("WBOT.ligado"):
                b.lua("WBOT_LigarDesligar()")
            if no_boss is None and boss.dano_de.get("Char30", 0) > 0:
                no_boss = [round(math.hypot(g.x - c.x, g.y - c.y)) for c in (a, b)]
        r.checa(aviso, "avisou que o Char21 esta com o bot parado")
        r.checa(no_boss is not None and max(no_boss) <= 16, "comecou o boss com todos perto (%s)" % no_boss)
        r.checa(not boss.vivo, "matou o boss (%.0f s) %s" % (w.t, g.L.eval("SIM_WIDGET('lbEstado')._texto")))
        checa_erros(r, cs)
    finally:
        w.fechar()
    w = sim.Mundo(2432)
    try:      # ninguem liga o bot parado: espera uma vez e segue
        w.renascer, w.escala_mob = 9999, 22
        g = w.add_char("Char30", x=297, y=170, campos=CAMPOS, cfg={"WBotCaveRun": "3B", "WBotBoss3": "01000", "WBotMontar": "0"}, hp=6000)
        b = w.add_char("Char21", x=250, y=192, campos=CAMPOS, cfg=fol, hp=6000)
        w.formar_time("Char30", ["Char30", "Char21"])
        boss = w.add_mob(263, "Fa-Yuan", 3, 278, 138, hp=2000, dano=4, agressivo=0)
        for c in (g, b):
            c.cena, c.vel = 3, 6
            c.carregar()
        w.grade = grade_da_cave(g.L, 3)
        g.lua("WBOT_LigarDesligar()")
        while w.t < 160 and boss.vivo:
            w.passo(0.2)
        r.checa(not boss.vivo and w.t > 60, "bot parado de proposito: esperou uma vez e seguiu (%.0f s)" % w.t)
    finally:
        w.fechar()
    return r


def reset_segunda_vez():
    """v2.243 (log do time do Char30 16:05:56: "Reset" nao recarregou ninguem e a Char21, parada, seguiu parada): o carregador
    do patch vale todas as vezes; com um patch antigo que nao recarrega, o Lua se recarrega sozinho e o bot liga."""
    import os, sys
    r = Relatorio("Reset / -wbotr funciona mais de uma vez")
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "inlay"))
    import wbot_client, re, html
    x, _ = wbot_client.xml_da_janela(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "release", "WBOT"), sufixo="77")
    m = re.search(rb'wtWBotCarrega77"><Scripts><OnUpdate>(.*?)</OnUpdate>', x, re.S)
    cod = html.unescape(m.group(1).decode("utf-8"))
    from lupa import lua51
    L = lua51.LuaRuntime()
    L.execute("""N = 0; uiSendTestEvent = function() end; dofile = function() N = N + 1 end
        SAPI = {GetParent = function() return 1 end, GetChild = function() return {Hide = function() end} end}
        F = function(self) %s end""" % cod)
    L.execute("a = {}; b = {}; F(a); F(a); F(b); F(b); F(a)")
    r.checa(L.eval("N") == 2, "carregador: roda uma vez em cada recarga (%s)" % L.eval("N"))
    w = sim.Mundo(2433)
    try:
        g = w.add_char("Char30", x=0, y=0, campos=CAMPOS)
        s = w.add_char("Char21", x=3, y=0, campos=CAMPOS, cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"})
        w.formar_time("Char30", ["Char30", "Char21"])
        for c in (g, s):
            c.carregar()
        s.lua("WBOT_FORM_OBJ = WBOT_FORM_OBJ or WBOT_Form(); WBOT.velho = true; dofile = function() SIM_REC = 1 end")
        sim.rodar(w, 1)
        s.lua("WBOT_OrdemReset()")
        for k in range(50):
            w.passo(0.2)
            if s.L.eval("SIM_REC"):
                break
        r.checa(s.L.eval("SIM_REC") == 1 and 1.5 < k * 0.2 < 5, "patch antigo nao recarregou: o Lua se recarrega (%.1f s)" % (k * 0.2))
        src = open(sim.BUNDLE, "rb").read().decode("latin-1")
        s.L.globals().SIM_CARREGAR(src, "@" + os.path.join(w.dir, "frm_wbot.lua").replace("\\", "/"))
        sim.rodar(w, 2)
        r.checa(s.L.eval("WBOT.velho") is None and s.L.eval("WBOT.ligado"), "recarregou e o bot parado ligou")
        checa_erros(r, [s])
    finally:
        w.fechar()
    return r


def hh_salao_sem_puxar_zaton():
    """v2.243 (log do Char30 16:07:32 - 16:09:33, time todo morto no salao do Callet Head Young): matou um Callet e o TAB pegou o
    Zaton parado; depois "esperou cura" sentado com as fadas apanhando ao lado e foi ao boss com uma morta."""
    r = Relatorio("Happiness Hall: salao do Callet Head Young")
    w = sim.Mundo(2434)
    try:
        w.renascer, w.escala_mob = 9999, 22
        g = w.add_char("Char30", x=413, y=163, campos=CAMPOS, cfg={"WBotCaveRun": "3B", "WBotBoss3": "00100", "WBotMontar": "0"}, hp=6000)
        f = w.add_char("Char20", x=414, y=165, classe="EV_PARTY_BH", campos=CAMPOS, hp=3000,
                       cfg={"WBotFay": "1", "WBotFKeys": "7", "WBotFIni": "50", "WBotFAte": "95", "WBotFollow": "1",
                            "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotMontar": "0"})
        cs = (g, f)
        w.formar_time("Char30", ["Char30", "Char20"])
        w.add_mob(272, "Elite Callet ", 3, 410, 160, hp=300, dano=4, agressivo=9)
        zaton = w.add_mob(266, "Zaton", 3, 393, 149, hp=2500, dano=4, agressivo=0)
        boss = w.add_mob(280, "Callet Head Young", 3, 397, 149, hp=2500, dano=4, agressivo=0)
        for c in cs:
            c.cena, c.vel = 3, 6
            c.carregar()
        w.grade = grade_da_cave(g.L, 3)
        f.lua("SIM_LIGAR_CURA(); SIM_CAMPO('ebFKeys', '7'); SIM_CAMPO('ebFIni', '50'); SIM_CAMPO('ebFAte', '95'); WBOT_FayCarregar()")
        for c in cs:
            c.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 1)
        g.hp, f.hp = int(g.maxhp * .7), int(f.maxhp * .6)
        ini, atacou, m, ajudou, zt = None, False, None, False, 0
        while w.t < 150 and boss.vivo:
            w.passo(0.2)
            st = str(g.L.eval("SIM_WIDGET('lbEstado')._texto"))
            if boss.hp == boss.maxhp:
                zt = zaton.dano_de.get("Char30", 0)
            if m is None and st.startswith("Before Callet"):      # esperando a cura: um mob ataca a fada
                m = w.add_mob(271, "Elite Lecher", 3, f.x + 1, f.y, hp=1200, dano=6, agressivo=6)
                m.aggro = "Char20"
            if m is not None and not ajudou and m.dano_de.get("Char30", 0) > 0 and boss.hp == boss.maxhp:
                ajudou = True
            if ini is None and boss.hp < boss.maxhp:
                ini = (round(g.hp * 100 / g.maxhp), round(f.hp * 100 / f.maxhp))
        r.checa(zt == 0, "nao puxou o Zaton antes do boss")
        r.checa(ajudou, "largou a espera e defendeu a fada (%s)" % (m and m.dano_de))
        r.checa(ini is not None and min(ini) >= 88, "boss com o time curado (%s)" % (ini,))
        r.checa(not boss.vivo, "matou o boss (%.0f s) %s" % (w.t, g.L.eval("SIM_WIDGET('lbEstado')._texto")))
        checa_erros(r, cs)
    finally:
        w.fechar()
    return r


def _hh_time(sel, tipo, ini, morte=False):
    """v2.243: um boss da Happiness Hall com um time como o do usuario (cen_hh_time)"""
    import cen_hh_time as h
    import sys
    cen = sys.modules[__name__]
    w, cs, mobs = h.monta(cen, sim, "3B", sel, ini)
    r = Relatorio("Happiness Hall com o time (lider + 3 fadas + maga em Follow): %s%s" % (HH_NOME[tipo].strip(), ", depois de morrer" if morte else ""))
    try:
        b = next(m for m in mobs if m.tipo == tipo)
        if morte:
            for m in mobs:
                if m.tipo in (271, 272):
                    m.hp, m.morto_em = 0, 0
            sim.rodar(w, 3)
            g = cs[0]
            g.morto, g.hp = True, 0
            sim.rodar(w, 3)
            g.morto, g.hp, g.x, g.y, g.destino = False, 800, ini[0], ini[1], None
            cs[1].hp, cs[2].hp, cs[3].hp = 600, 500, 400
        D = h.roda(w, cs, mobs, lambda: not b.vivo, 330)
        r.checa(not b.vivo, "matou o boss (%.0f s) %s" % (w.t, cs[0].L.eval("SIM_WIDGET('lbEstado')._texto")))
        r.checa(not D["mortes"], "ninguem morreu %s" % D["mortes"])
        r.checa(not D["puxados"], "nao puxou mob parado %s" % D["puxados"][:4])
        r.checa(D["maxag"] <= 4, "no maximo %d mobs de uma vez" % D["maxag"])
        r.checa(D["largou"] <= 4, "nao largou quem lutava (%.0f s)" % D["largou"])
        for t, nome, longe, hp, _, _ in D["boss"]:
            r.checa(longe <= 18 and hp >= 60, "%s: time a %d, pior vida %d%%" % (nome, longe, hp))
        checa_erros(r, cs)
    finally:
        w.fechar()
    return r


def hh_time_mao():
    return _hh_time("10000", 260, (189, 143))


def hh_time_fa_yuan():
    return _hh_time("01000", 263, (302, 192))


def hh_time_young():
    return _hh_time("00100", 280, (385, 187))


def hh_time_green():
    return _hh_time("00010", 262, (498, 180))


def hh_time_moon():
    return _hh_time("00001", 264, (500, 130))


def hh_time_reviveu():
    """reclamacao do usuario 16:12: 'reviveu, nem esperou curar, e foi la morrer de novo'"""
    return _hh_time("00100", 280, (414, 168), morte=True)


def hh_boss_bate_no_time():
    """log do Char30 28/12 20:17: o Green Robe Master batia nas fadas e o tank ficou 27 s em 'boss: later'"""
    import cen_hh_time as h
    import sys
    r = Relatorio("Happiness Hall: boss batendo no time antes do passo dele, o tank ataca")
    w, cs, mobs = h.monta(sys.modules[__name__], sim, "3B", "00010", (540, 203), so=(500, 150, 600, 230))
    try:
        b = next(m for m in mobs if m.tipo == 262)
        for m in mobs:
            if m is not b:
                m.hp, m.morto_em = 0, 0
        b.x, b.y, b.dano = 540, 199, 45
        for c in cs[1:]:        # como no log: o time so cura / espera a vida, ninguem revida
            c.dano = 0
            c.lua("WBOT_SetCfg('WBotCvHp', '100'); WBOT_AlvoTab = function() end; WBOT_AlvoPedir = function() return false end")
        g = cs[0]
        g.dano = 0              # os primeiros golpes nao tiram vida (no jogo ele ainda anda ate o boss / esquiva)
        nele = tot = 0
        while w.t < 20:
            b.aggro = "Char20"
            w.passo(0.2)
            if w.t > 8:
                tot += 1
                nele += int(g.L.eval("tonumber((WBOT_AlvoInfo())) or 0")) == b.id
        r.checa(nele >= 0.9 * tot, "o tank ficou no boss em %d%% do tempo" % (100 * nele / tot))
        r.checa(g.L.eval("SIM_WIDGET('lbEstado')._texto").find("later") < 0, "nao pula o boss")
        g.dano, b.hp = 110, 1000
        while w.t < 45 and b.vivo:
            w.passo(0.2)
        r.checa(not b.vivo, "matou o boss (%.0f s)" % w.t)
        checa_erros(r, cs)
    finally:
        w.fechar()
    return r


def hh_time_entrada():
    """da entrada: na v2.242 o Char30 e o Char23 morriam em 189,142"""
    import cen_hh_time as h
    import sys
    r = Relatorio("Happiness Hall com o time: da entrada ate depois do predio do meio")
    w, cs, mobs = h.monta(sys.modules[__name__], sim, "3B", "01000", (110, 46))
    try:
        D = h.roda(w, cs, mobs, lambda: cs[0].y > 172, 330)
        r.checa(cs[0].y > 172, "passou (%.0f s)" % w.t)
        r.checa(not D["mortes"] and not D["puxados"] and D["maxag"] <= 4 and D["largou"] <= 4, "sem mortes, sem puxar, junto: %s" % D)
        checa_erros(r, cs)
    finally:
        w.fechar()
    return r


def hh_boss_que_esquiva_sozinho():
    """v2.244 (usuario: "se ir sozinho sem time, o tank fica parado ali um tempao"; log 16:16:21 em 535,189): 2,5 s sem tirar
    vida do Green Robe Master, colado nele, e o bot dizia "cannot reach" e ficava parado apanhando; e, com o boss morto antes
    do passo dele, procurava por 8 s."""
    r = Relatorio("Happiness Hall: Green Robe Master que esquiva, sozinho")
    w = sim.Mundo(2440)
    try:
        w.renascer, w.escala_mob = 9999, 42        # corpo a corpo = ~80 na distancia do jogo, como no log
        c = w.add_char("Solo", x=536, y=200, campos=CAMPOS, hp=9000, cfg={"WBotCaveRun": "3B", "WBotBoss3": "00011", "WBotMontar": "0"})
        c.cena, c.vel = 3, 6
        boss = w.add_mob(262, "Green Robe Master", 3, 545, 189, hp=2500, dano=10, agressivo=10, vel=7.5)
        w.add_mob(264, "Buddhist Monk Purple Moon", 3, 524, 108, hp=9000, dano=10, agressivo=0)
        c.carregar()
        w.grade = grade_da_cave(c.L, 3)
        c.lua("WBOT_LigarDesligar()")
        parado, pior, morreu, saiu = 0.0, 0.0, None, None
        while w.t < 200 and saiu is None:
            hp0 = boss.hp
            w.passo(0.2)
            if boss.vivo and boss.hp < hp0 and int(w.t) % 9 < 5:
                boss.hp = hp0                       # 5 s em cada 9 ele so esquiva
            if boss.vivo and boss.aggro:
                parado = parado + 0.2 if c.alvo != boss.id or "Fighting" not in str(c.L.eval("SIM_WIDGET('lbEstado')._texto")) else 0
                pior = max(pior, parado)
            if not boss.vivo and morreu is None:
                morreu = w.t
            if morreu and c.y < 175 or (morreu and math.hypot(c.x - 545, c.y - 190) > 14):
                saiu = w.t
        r.checa(morreu is not None, "matou (%s s) %s" % (morreu and round(morreu), c.L.eval("SIM_WIDGET('lbEstado')._texto")))
        r.checa(pior <= 3, "nunca parado apanhando (pior %.1f s)" % pior)
        r.checa(saiu is not None and saiu - morreu <= 8, "seguiu para o proximo boss em %s s" % (saiu and round(saiu - morreu, 1)))
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def follow_sai_da_hh_pela_porta():
    """v2.244 (log 16:21:27: o seguido saiu pela porta e quem segue, a 7 do NPC de saida, gastou o Guild Token e voltou de
    Stone City andando; 3 min depois, quando o seguido usou o Token, o deles estava em recarga)."""
    r = Relatorio("Follow: sai da Happiness Hall pela porta, sem gastar o Guild Token")
    w = _guilda_mundo(2441)
    try:
        w.add_npc(417, "Servant Child", 3, 530, 121)["saida"] = (1, -343, -287)
        g = w.add_char("Char30", x=-342, y=-288, campos=CAMPOS)
        s = _guilda_char(w, "Char18", {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotFollowTokenOn": "1",
                                      "WBotFollowToken": "K"}, x=527.0, y=115.0)
        s.cena = 3
        w.formar_time("Char30", ["Char30", "Char18"])
        g.carregar()
        w.grade = grade_da_cave(s.L, 3)
        s.lua("WBOT_LigarDesligar()")
        while w.t < 60 and s.cena == 3:
            w.passo(0.2)
        r.checa(s.cena == 1 and math.hypot(s.x + 343, s.y + 287) < 15, "saiu pela porta em %.0f s (%d %.0f,%.0f)" % (w.t, s.cena, s.x, s.y))
        r.checa(not any(u[1] == 4034 for u in s.usos), "nao gastou o Guild Token %s" % s.usos[:2])
        checa_erros(r, [s])
    finally:
        w.fechar()
    return r


def janela_follow_esconde():
    """v2.245 (pedido do usuario): opcoes do Follow so aparecem com ele ligado; as teclas do Guild Token / Return Charm ficam
    sempre visiveis (valem sem Follow)."""
    r = Relatorio("Janela: opcoes do Follow so com ele ligado")
    w = sim.Mundo(2450)
    try:
        c = w.add_char("Char30", campos=CAMPOS, cfg={"WBotFollow": "0", "WBotFollowTokenOn": "1"})
        c.carregar()
        c.lua("WBOT_FollowCarregar()")
        ve = lambda n: bool(c.L.eval("SIM_WIDGET('%s')._visivel" % n))
        corpo = ["cbFoT1", "cbFollowWait", "cbFollowMonta", "cbFollowQuest", "cbFollowSit", "cbFollowVende", "cbFollowDef", "ebFollowDefHp"]
        clique = "WBOT_FollowClique({getChecked = function() return %s end})"
        r.checa(not any(ve(n) for n in corpo) and ve("lbFollowDica"), "desligado: escondidas")
        c.lua(clique % "true")
        r.checa(all(ve(n) for n in corpo) and not ve("lbFollowDica"), "ligado: aparecem")
        c.lua(clique % "false")
        r.checa(not any(ve(n) for n in corpo), "desligou: escondem de novo")
        r.checa(c.L.eval("WBOT_GetCfg('WBotFollowTokenOn')") == "1", "configuracao mantida")
        x = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "src", "frm_wbot.xml"), encoding="utf-8").read()
        nomes = [n for n in c.L.eval("WBOT_FOLLOW_CORPO").values()]
        r.checa(all('Name="%s"' % n in x for n in nomes), "todos existem no XML")
        r.checa(not any("Token" in n or "Charm" in n for n in nomes), "Token / Charm fora da secao")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def _mana(sem, intens, classe="EV_PARTY_EM", mana=200, tecla=True, x=3.0, fay=False):
    """v2.246: um lider na mao + um seguidor com a mana baixa; a pocao de descanso e trocada por uma de teste
    (so vale fora de batalha; +60 por segundo por 15 s, corta se andar ou apanhar)."""
    w = sim.Mundo(sem); w.renascer = 9999
    g = w.add_char("Tank", x=0, y=0, campos=CAMPOS, hp=20000, dano=40)
    cfg = {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}
    if intens:
        cfg["WBotInt"] = str(intens)
    campos = dict(CAMPOS, ebRMpPct="40", ebRMpTecla="8" if tecla else "", ebVolta="90")
    if fay:
        cfg.update({"WBotFay": "1", "WBotFKeys": "7", "WBotFIni": "80", "WBotFAte": "95"})
        campos["ebSkills"] = "9"
    s = w.add_char("Mage", x=x, y=0, classe=classe, campos=campos, cfg=cfg, hp=3000)
    s.mana = mana
    w.formar_time("Tank", ["Tank", "Mage"])
    for c in (g, s):
        c.carregar()
    s.lua("""SIM_POT = {n = 0}
        WBOT_UsarPocao = function(agora, chave, tecla, dura)
            if chave ~= "rmp" or (WBOT.pot.rmp and agora < WBOT.pot.rmp.prox) then return false end
            WBOT.pot.rmp = {prox = agora + dura, tent = 0}
            SIM_POT.n = SIM_POT.n + 1; SIM_POT.ate = agora + 15; return true
        end""")
    if fay:
        s.lua("SIM_LIGAR_CURA(); SIM_CAMPO('ebFKeys', '7'); SIM_CAMPO('ebFIni', '80'); SIM_CAMPO('ebFAte', '95'); WBOT_FayCarregar()")
    s.lua("WBOT_LigarDesligar()")
    s.pos0 = None

    def passo(n):
        for _ in range(int(n / 0.2)):
            antes = (s.x, s.y, s.hp)
            w.passo(0.2)
            if s.L.eval("SIM_POT.ate ~= nil and WBOT_Agora() < SIM_POT.ate"):
                if (s.x, s.y) != antes[:2] or s.hp < antes[2]:
                    s.lua("SIM_POT.ate = nil")
                else:
                    s.mana = min(s.maxmana, s.mana + 6)
    return w, g, s, passo


def mana_descanso():
    """v2.246 (usuario: "ao usar a mana potion e sentar ele deve realmente esperar encher ou os 15 segundos"): o seguido
    anda e o seguidor fica ate o fim; so pancada nele corta; sem tecla senta; monge nao descansa por mana."""
    r = Relatorio("Mana: descanso do Follow nao e cortado")
    w, g, s, passo = _mana(2461, 2)
    try:
        passo(3)
        x0 = s.x
        g.x = 20                                   # o seguido anda
        passo(9)
        r.checa(abs(s.x - x0) < 0.5 and s.sentado, "o seguido andou e ele continuou sentado (x %.1f, sentado %s)" % (s.x, s.sentado))
        r.checa(s.L.eval("SIM_POT.n") == 1, "uma pocao so (%s)" % s.L.eval("SIM_POT.n"))
        r.checa(s.L.eval("WBOT_SinalMeu(WBOT_Agora())") == 3, "avisa o time que esta descansando")
        passo(20)
        r.checa(s.mana >= 600 and abs(s.x - 20) < 9, "bebeu a pocao inteira e foi atras (mana %d, x %.1f)" % (s.mana, s.x))
        checa_erros(r, [s])
    finally:
        w.fechar()
    w, g, s, passo = _mana(2462, 2)
    try:
        passo(5)
        lobo = w.add_mob(8991, "Grey Wolf", 1, s.x + 1, 0, hp=400, dano=30)
        lobo.aggro = "Mage"
        passo(14)
        r.checa(not lobo.vivo, "atacado no descanso: levantou e matou")
        checa_erros(r, [s])
    finally:
        w.fechar()
    w, g, s, passo = _mana(2463, 2, tecla=False)
    try:
        passo(6)
        r.checa(s.sentado and s.L.eval("SIM_POT.n") == 0, "sem tecla: senta assim mesmo")
    finally:
        w.fechar()
    w, g, s, passo = _mana(2464, 2, classe="EV_PARTY_FM")
    try:
        passo(6)
        r.checa(not s.sentado and s.L.eval("WBOT.mana == nil"), "monge nao descansa por mana")
    finally:
        w.fechar()
    # sozinho (sem Follow) e sem tecla
    w = sim.Mundo(2465)
    try:
        c = w.add_char("Solo", classe="EV_PARTY_EM", campos=dict(CAMPOS, ebRMpPct="40", ebRMpTecla=""))
        mob = w.add_mob(900, "Big Boar", 1, 12, 0, hp=300, dano=2, agressivo=0)
        c.mana = 100
        c.carregar(); c.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 10)
        r.checa(c.sentado and mob.hp == mob.maxhp, "sozinho, sem tecla e sem mana: senta e espera")
        c.mana = 1000
        sim.rodar(w, 25)
        r.checa(mob.hp < mob.maxhp or not mob.vivo, "mana cheia: volta a cacar")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def mana_intensidade():
    """v2.246: com a mana em 20% e o tank em luta: alta ataca, media termina a luta antes, baixa senta primeiro (15 s +
    extra) e so bate depois do 1o golpe do tank; seca (3%) a media tambem senta."""
    r = Relatorio("Intensidade: alta, media e baixa")
    for intens, mana, luta in ((3, 30, True), (2, 200, True), (2, 30, False), (1, 200, False), (None, 200, True)):
        w, g, s, passo = _mana(2470 + (intens or 0) * 10 + mana // 100, intens, mana=1000)
        try:
            passo(2)
            lobo = w.add_mob(8991, "Grey Wolf", 1, 4, 0, hp=90000, dano=10)
            lobo.aggro = "Tank"; g.alvo = lobo.id
            if mana == 200 and luta:               # ja em luta quando a mana baixa
                for _ in range(3):
                    g.atacar(); passo(1)
                lobo.dano_de.pop("Mage", None)
            s.mana = mana
            for _ in range(8):
                g.atacar(); passo(1)
            bateu = lobo.dano_de.get("Mage", 0) > 0
            r.checa(bateu == luta, "%s com %d%% de mana: %s (dano %d)" % ({1: "baixa", 2: "media", 3: "alta", None: "padrao"}[intens],
                    mana // 10, "ataca" if luta else "senta antes", lobo.dano_de.get("Mage", 0)))
            if not luta:
                if intens == 1:
                    s.lua("SIM_POT.ate = nil"); s.mana = 300
                    ini = w.t
                    while w.t - ini < 40 and not lobo.dano_de.get("Mage"):
                        g.atacar(); s.mana = 300; passo(0.2)
                    dt = 8 + w.t - ini
                    r.checa(22 <= dt <= 34, "baixa: 15 s + 10 s extra antes de lutar (%.0f s)" % dt)
                else:
                    for _ in range(25):
                        g.atacar(); passo(1)
                    r.checa(lobo.dano_de.get("Mage", 0) > 0, "depois da pocao volta a lutar")
            checa_erros(r, [s])
        finally:
            w.fechar()
    w, g, s, passo = _mana(2499, 1, mana=1000)
    try:
        ve = lambda n: bool(s.L.eval("SIM_WIDGET('%s')._visivel" % n))
        s.lua("WBOT_Pagina('trava')")
        r.checa(ve("lbIntOn1") and not ve("lbIntOn2") and ve("lbIntSel1"), "medidor: baixa acende 1")
        s.lua("WBOT_IntClique(3)")
        r.checa(ve("lbIntOn3") and not ve("lbIntSel1") and s.L.eval("WBOT_GetCfg('WBotInt')") == "3", "alta acende 3 e grava")
        s.lua("WBOT_FollowClique({getChecked = function() return false end}); WBOT_Pagina('trava')")
        r.checa(ve("lbIntOn3") and not ve("btIntIr"), "Follow desligado: a aba Attack continua, o atalho do Follow some")
    finally:
        w.fechar()
    return r


def mana_intensidade_solo():
    """v2.247 (usuario: "mais pensando no bot comum mesmo"): Start sem Follow com 20% de mana: alta caca; media senta ate
    "Back to fight %"; baixa fica mais 10 s sentada."""
    r = Relatorio("Intensidade no bot comum (sem Follow)")
    tempo = {}
    for intens in (3, 2, 1):
        w = sim.Mundo(2500 + intens); w.renascer = 9999
        try:
            c = w.add_char("Solo", classe="EV_PARTY_EM", campos=dict(CAMPOS, ebRMpPct="40", ebRMpTecla="", ebVolta="90"),
                           cfg={"WBotInt": str(intens)})
            mob = w.add_mob(900, "Big Boar", 1, 10, 0, hp=600, dano=2, agressivo=0)
            c.mana = 200
            c.carregar(); c.lua("WBOT_LigarDesligar()")
            t0 = None
            for _ in range(300):
                w.passo(0.2)
                if w.t > 8:
                    c.mana = 920
                    t0 = t0 or w.t
                if mob.hp < mob.maxhp:
                    break
            r.checa(mob.hp < mob.maxhp, "intensidade %d: atacou em %.0f s" % (intens, w.t))
            tempo[intens] = w.t - (t0 or w.t) if intens != 3 else w.t
            checa_erros(r, [c])
        finally:
            w.fechar()
    r.checa(tempo[3] < 8, "alta: nao parou por mana (%.1f s)" % tempo[3])
    r.checa(tempo[2] < 6, "media: ataca logo que a mana chega na %% (%.1f s)" % tempo[2])
    r.checa(8 <= tempo[1] - tempo[2] <= 13, "baixa: ~10 s a mais que a media (%.1f x %.1f)" % (tempo[1], tempo[2]))
    return r


def mana_fay():
    """v2.246: a Fay descansando a mana cura quem esta ao alcance sem sair do lugar e nao vai atras de quem esta longe."""
    r = Relatorio("Mana: Fay descansando cura so ao alcance")
    for longe in (False, True):
        w, g, s, passo = _mana(2481 + longe, 2, classe="EV_PARTY_BH", fay=True)
        try:
            passo(4)
            r.checa(s.sentado or s.L.eval("WBOT.mana ~= nil"), "descansando")
            x0 = s.x
            g.hp = int(g.maxhp * 0.5)
            if longe:
                g.x = 25
            h0 = g.hp
            passo(7)
            r.checa(abs(s.x - x0) < 0.5, "nao saiu do lugar (%.1f)" % s.x)
            r.checa((g.hp > h0) == (not longe), "%s (vida %d -> %d)" % ("longe: nao curou" if longe else "perto: curou", h0, g.hp))
            r.checa(s.L.eval("WBOT.mana ~= nil") or s.mana >= 900, "o descanso continuou")
            checa_erros(r, [s])
        finally:
            w.fechar()
    return r


def guilda_cadeia_e_mao():
    """v2.248 (log do Char30 24/12): quem segue um seguidor (Char18 -> Char20 -> Char30) tambem pega, entrega e responde ao reset;
    membro que nao responde = o time nao e desfeito; time refeito a mao no meio do reset = o lider nao sai de novo."""
    r = Relatorio("Quest de guilda: seguidores em cadeia")
    w = _guilda_mundo(248, dia=2)
    try:
        g = _guilda_char(w, "Guia", {"WBotCaveRun": "2G", "WBotGqPega": "1", "WBotGqRep": "1"}, x=220.0, y=-480.0)
        fol = {"WBotFollow": "1", "WBotFollowWaitOn": "0"}
        a = _guilda_char(w, "SegA", dict(fol, WBotFollowAlvo="1"), x=215.0, y=-480.0)
        w.formar_time("Guia", ["Guia", "SegA"])
        b = _guilda_char(w, "SegB", dict(fol, WBotFollowAlvo="2"), x=212.0, y=-480.0)
        w.formar_time("Guia", ["Guia", "SegA", "SegB"])
        cs = (g, a, b)
        for c in cs:
            c.lua("WBOT_LigarDesligar()")
        w.passo(0.2)
        sim.rodar(w, 3)
        r.checa(b.L.eval("WBOT.follow and WBOT.follow.nome") == "SegA", "SegB segue o SegA (%s)" % b.L.eval("WBOT.follow and WBOT.follow.nome"))
        _guilda_boas(w)
        ant, entradas, max_saidas = 1, 0, 0
        while w.t < 1100 and g.L.eval("WBOT.ligado"):
            w.passo(0.2)
            if g.cena == 2 and ant != 2:
                entradas += 1
                _guilda_boas(w)
            ant = g.cena
        for c in cs:
            r.checa(len(c.entregues) == 2, "%s entregou 2 vezes (%s)" % (c.nome, c.entregues))
        r.checa(entradas == 2, "2 voltas na cave (%d)" % entradas)
        r.checa(len([1 for _, n, _ in w.saidas_time if n == "Guia"]) <= 1 and w.saidas_time, "o lider saiu do time no maximo 1 vez (%s)" % w.saidas_time)
        r.checa(g.time == ["Guia", "SegA", "SegB"], "time refeito (%s)" % g.time)
        checa_erros(r, cs)
    finally:
        w.fechar()
    return r


def reset_sem_resposta_e_mao():
    """v2.248: ver guilda_cadeia_e_mao."""
    r = Relatorio("Reset cave: membro sem resposta e time refeito a mao")
    # um membro nao responde (caixa desmarcada): o time fica inteiro
    w = sim.Mundo(249)
    try:
        l = _reset_char(w, "Lider")
        m = _reset_char(w, "Membro")
        x = _reset_char(w, "Mudo", caixa="0", run=False)
        w.formar_time("Lider", ["Lider", "Membro", "Mudo"])
        sim.rodar(w, 4)
        for c in (l, m, x):
            _fora(c)
        sim.rodar(w, 50)
        r.checa(not w.saidas_time and l.time == ["Lider", "Membro", "Mudo"], "sem resposta: ninguem saiu do time (%s)" % w.saidas_time)
        r.checa(l.L.eval("WBOT.reset == nil"), "reset encerrado (%s)" % l.L.eval("SIM_WIDGET('lbEstado')._texto"))
        checa_erros(r, [l, m, x])
    finally:
        w.fechar()

    # o membro respondeu e parou de atender; o jogador refaz o time a mao
    w = sim.Mundo(250)
    try:
        l = _reset_char(w, "Lider")
        m = _reset_char(w, "Membro")
        k = _reset_char(w, "Outro")
        w.formar_time("Lider", ["Lider", "Membro", "Outro"])
        sim.rodar(w, 4)
        for c in (l, m, k):
            _fora(c)
        k.lua("function WBOT_ResetSairTime() end")
        m.lua("function WBOT_ResetSairTime() end")
        sim.rodar(w, 15)
        n = len([1 for s in w.saidas_time if s[1] == "Lider"])
        r.checa(n >= 1 and l.L.eval("WBOT.reset and WBOT.reset.fase") == 1, "lider fora do time esperando (%s)" % w.saidas_time)
        w.formar_time("Lider", ["Lider", "Membro", "Outro"])
        sim.rodar(w, 80)
        n2 = len([1 for s in w.saidas_time if s[1] == "Lider"])
        r.checa(n2 == n and l.time == ["Lider", "Membro", "Outro"], "time refeito a mao: o lider fica (%d -> %d, %s)" % (n, n2, l.time))
        r.checa(l.L.eval("WBOT.ligado") is True and l.L.eval("WBOT.reset == nil"), "e o run continua")
        checa_erros(r, [l, m])
    finally:
        w.fechar()
    return r


def _quest_guilda(qual):
    """v2.218 (pedido do usuario): Snake Cave pela lista da quest de guilda 476: mata exatamente os mobs da lista, com
    o time todo (2 seguindo), pula o que todos completaram e so sai quando todos terminam."""
    import re as _re
    r = Relatorio("Cave run: Snake Cave pela lista da quest de guilda (%d)" % (qual + 1))
    PEDE = {146: 6, 147: 6, 148: 6, 149: 6, 154: 6, 155: 6, 156: 1, 158: 1}
    NOME = {144: "Elite Jungle Boa", 150: "Elite Ghost Fire", 151: "Elite Vampire Ghost", 146: "Elite Jungle King Boa ", 147: "Elite Servant of Snake Head", 148: "Elite Snake Captor",
            149: "Elite Snake Head", 154: "Elite Golden Horn Boa", 155: "Elite Captain of Snake Head", 156: "Dicephalous Snake",
            158: "Avatar of Snake Demon ", 157: "Ghost Wind Tao", 159: "Soul of Snake Demon"}
    SPAWN = {144: [(379, -87), (361, -97), (329, -66), (317, -107), (325, -130), (327, -122), (364, -128), (367, -113), (150, -218), (51, -204), (165, -93), (82, -187), (103, -121)],
             150: [(135, 54), (111, 74), (30, 74)], 151: [(139, 59), (68, 114), (29, 71)],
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
                    m.sx, m.sy = x, y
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
            # v3.26: mobs no caminho de volta de quem morre (Char37): morrem sempre, mesmo fora da lista
            LIMPA = {(325, -130), (327, -122), (364, -128), (367, -113), (135, 54), (139, 59), (68, 114)}
            sobrou = [(m.tipo, m.sx, m.sy) for m in mobs if (m.sx, m.sy) in LIMPA and m.vivo]
            r.checa(not sobrou, "%s: caminho de volta limpo (sobrou %s)" % (titulo, sobrou))
            fora = [m.tipo for m in mobs if not m.vivo and m.tipo not in PEDE and m.tipo not in (157, 159) and (m.sx, m.sy) not in LIMPA]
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
            if int(c.L.eval("(WBOT_AlvoInfo())") or 0) in ids:   # v2.238: o que o bot mira (o jogo nao solta a selecao)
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


def cave_fight_back_nao_larga():
    """v2.239 (usuario: "acho que o fight back parou de funcionar na cave"): mob fora da lista bate no tank com 6 s entre os
    golpes; com a pancada "vencida" (2,5 s) a rota largava o mob ferido e ia embora. Agora termina a briga que comecou."""
    r = Relatorio("Cave run: Fight back termina a briga (golpes espacados)")
    w = sim.Mundo(2390)
    try:
        w.renascer, w.escala_mob = 9999, 22
        boa = w.add_mob(145, "Elite Jungle Boa", 2, 124, -174, hp=900, dano=2, agressivo=12)
        w.add_mob(149, "Elite Snake Head", 2, 96, -172, hp=120, dano=2, agressivo=0)
        c = w.add_char("Char30", x=140, y=-167, campos=CAMPOS, cfg={"WBotCaveRun": "2G", "WBotMontar": "0"})
        c.cena, c.vel = 2, 12
        c.carregar()
        c.lua("""WBOT_QLista = function() return {{476, "Snake"}} end
            uiTaskCanFinishTask = function() return false end
            uiTaskGetTaskInfo = function(q) return {Detail = {target = '<Line><Item text="Kill Elite Snake Head " /><Item text="0/6" /></Line>', request = ""}} end
            WBOT_KILL["2G"].pontos = {{96, -172, m = {149}}}""")
        w.grade = grade_da_cave(c.L, 2)
        c.lua("WBOT_LigarDesligar()")
        comecou, largou, ult = None, 0, None
        while w.t < 60 and boa.vivo:
            hp = c.hp
            w.passo(0.2)
            if c.hp < hp:
                boa.prox_golpe = w.t + 6
            if boa.hp < boa.maxhp and comecou is None:
                comecou = w.t
            if comecou is not None and boa.vivo and math.hypot(c.x - boa.x, c.y - boa.y) > 8:
                largou += 1
        r.checa(comecou is not None, "revidou o mob que bateu")
        r.checa(not boa.vivo and comecou is not None and w.t - comecou <= 25,
                "matou o mob em %.0f s de briga (vida dele %d)" % (w.t - (comecou or 0), boa.hp))
        r.checa(largou == 0, "nao largou a briga no meio (%d ticks longe)" % largou)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def descanso_senta():
    """v2.239 (usuario: "se for pra recuperar vida, use o X pra recuperar mais rapido"): esperando a vida, senta; com a vida
    boa levanta e caca; atacado, luta; sem o ajudante (estado desconhecido) nao aperta X."""
    r = Relatorio("Recuperando vida: senta com o X")
    for ajudante in (True, False):
        w = sim.Mundo(2391)
        try:
            w.ajudante_sit = ajudante
            mob = w.add_mob(900, "Big Boar", 1, 15, 3, hp=300, dano=2, agressivo=0)
            c = w.add_char("Char30", campos=dict(CAMPOS, ebCvHp="60"), cfg={"WBotCvHpOn": "1", "WBotCvHp": "60"})
            c.carregar()
            c.hp = int(c.maxhp * 0.3)
            c.lua("WBOT_LigarDesligar()")
            sentado = 0
            for _ in range(60):
                w.passo(0.2)
                c.hp = int(c.maxhp * 0.3)
                sentado += c.sentado
            if not ajudante:
                r.checa(c.sentou == 0, "sem o WBOT.bat nao aperta X as cegas (%d)" % c.sentou)
                continue
            r.checa(c.sentado and sentado >= 30, "sentou e ficou sentado esperando a vida (%d de 60 ticks)" % sentado)
            r.checa(c.sentou == 1, "um aperto de X (%d)" % c.sentou)
            r.checa(mob.hp == mob.maxhp, "nao atacou esperando")
            c.hp = c.maxhp
            for _ in range(100):
                w.passo(0.2)
            r.checa(not mob.vivo or mob.hp < mob.maxhp, "vida boa: levantou e foi cacar (vida do mob %d)" % mob.hp)
            r.checa(c.sentou <= 2, "nao ficou apertando X (%d)" % c.sentou)
            checa_erros(r, [c])
        finally:
            w.fechar()
    return r


def follow_teleporte_dentro_da_cave():
    """v2.239 (log de 23/12 12:09: Char30 passou pela Snake Head Witch e os 4 que o seguiam, a 7 passos dela, sairam andando
    1100 pelo A*; o tank esperou 2 min): quem segue fala com a Witch e passa junto."""
    r = Relatorio("Follow: teleporte da Snake Head Witch dentro da cave")
    w = sim.Mundo(2392)
    try:
        g = w.add_char("Guia", x=118, y=-141, campos=CAMPOS)
        s = w.add_char("Seguidor", x=117, y=-138, campos=CAMPOS,
                       cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"})
        for c in (g, s):
            c.cena, c.vel = 2, 6
        w.formar_time("Guia", ["Guia", "Seguidor"])
        w.add_estacao(3, 180, "Snake Head Witch", 2, 117, -148)
        w.add_estacao(4, 0, "Piedmont of Snake Mountain", 2, 205, -113)
        w.add_linha(3, 4)
        for c in (g, s):
            c.carregar()
            c.lua("WBOT_MeuNivel = function() return 40 end")
        w.grade = grade_da_cave(s.L, 2)
        s.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 4)
        g.x, g.y = 205, -112                       # o lider passou
        t0 = w.t
        while w.t - t0 < 40 and math.hypot(g.x - s.x, g.y - s.y) > 10:
            w.passo(0.2)
        r.checa(math.hypot(g.x - s.x, g.y - s.y) <= 10 and w.t - t0 <= 15,
                "passou atras do lider em %.0f s (%.0f,%.0f)" % (w.t - t0, s.x, s.y))
        r.checa([x[1] for x in w.teleportes] == ["Seguidor"], "pelo teleporte (%s)" % w.teleportes)
        checa_erros(r, [g, s])
    finally:
        w.fechar()
    return r


def snake_altar_ghost():
    """v2.287 (log do Char11, 29/12 11:03): no altar do Ghost Wind Tao o Elite Vampire Ghost (atira de 15 passos) batia no time
    e ninguem revidava (regra da parede valendo na cave inteira). E o Char40 (02:56) nunca saia do ponto 48,115."""
    r = Relatorio("Snake Cave: altar do Ghost Wind Tao com quem atira de longe")
    for caso in ("time", "sozinho", "antes"):
        w = sim.Mundo(2870)
        try:
            w.renascer, w.escala_mob = 9999, 20
            atira = []
            for x, y in ((68, 114), (48, 115)):
                m = w.add_mob(151, "Elite Vampire Ghost", 2, x, y, hp=900, dano=12, agressivo=15)
                m.alcance = 15.0
                atira.append(m)
            longe = [w.add_mob(152, "Elite Cacodaemon", 2, x, y, hp=900, dano=10, agressivo=5) for x, y in ((61, 143), (57, 144))]
            cv = {"tipo": 157, "nome": "Ghost Wind Tao", "espera": 6}
            w.add_npc(157, "Ghost Wind Tao", 2, 59, 117)["conversa"] = cv
            nomes = (("Tank", "EV_PARTY_FM"),) if caso == "sozinho" else (("Tank", "EV_PARTY_FM"), ("Dois", "EV_PARTY_QC"), ("Tres", "EV_PARTY_XQ"))
            for i, (n, cl) in enumerate(nomes):
                cfg = {"WBotMontar": "0"}
                cfg.update({"WBotCaveRun": "2B", "WBotBoss2": "0010"} if i == 0 else {"WBotFollow": "1", "WBotFollowAlvo": "1"})
                c = w.add_char(n, classe=cl, x=60 + i, y=92, campos=CAMPOS, cfg=cfg)
                c.cena, c.vel = 2, 8
                c.maxhp = c.hp = 3000
                c.carregar()
                c.lua("WBOT_CAVE_BOSSES[2][3].passa = nil")   # v3.26: comeca no altar; aqui so interessa a luta dele
                if caso == "antes":
                    c.lua("WBOT_ParedeLimite = function() return 210 end; WBOT_FALAR_SEM_ALVO = 9999")
            if len(nomes) > 1:
                w.formar_time("Tank", [n for n, _ in nomes])
            tk = w.chars["Tank"]
            w.grade = grade_da_cave(tk.L, 2)
            for c in w.chars.values():
                c.lua("WBOT_LigarDesligar()")
            falou = None
            while w.t < (50 if caso == "antes" else 110) and not (cv.get("mob") and not cv["mob"].vivo):
                w.passo(0.2)
                if falou is None and w.conversas:
                    falou = w.t
            vivos = [m for m in atira if m.vivo]
            fim = bool(cv.get("mob") and not cv["mob"].vivo)
            if caso == "antes":
                r.checa(len(vivos) > 0, "(antes: %d dos 2 que atiram continuavam vivos aos %.0f s, conversa %s, hp %s)" % (len(vivos), w.t, falou, tk.hp))
            else:
                r.checa(not vivos, "%s: mata quem atira de longe" % caso)
                r.checa(falou is not None and falou < (80 if caso == "sozinho" else 45), "%s: conversa com o Ghost aos %s s" % (caso, falou))
                r.checa(fim, "%s: Ghost morto aos %.0f s (hp %s)" % (caso, w.t, tk.hp))
            checa_erros(r, list(w.chars.values()))
        finally:
            w.fechar()
    # 112,201 (11:07, onde o Char11 morreu): o Elite Captain of Snake Head atira de 11,7 passos
    for caso in ("agora",):
        w = sim.Mundo(2872)
        try:
            w.renascer, w.escala_mob = 9999, 20
            m = w.add_mob(155, "Elite Captain of Snake Head", 2, 110, 213, hp=1500, dano=30, agressivo=16)
            m.alcance = 15.0
            for i, (n, cl) in enumerate((("Tank", "EV_PARTY_FM"), ("Dois", "EV_PARTY_QC"))):
                cfg = {"WBotMontar": "0"}
                cfg.update({"WBotCaveRun": "2G"} if i == 0 else {"WBotFollow": "1", "WBotFollowAlvo": "1"})
                c = w.add_char(n, classe=cl, x=112, y=201 - i, campos=CAMPOS, cfg=cfg)
                c.cena, c.vel = 2, 8
                c.maxhp = c.hp = 1500
                c.carregar()
                c.lua('WBOT_KILL["2G"].pontos = {{112, 212, m = {155}}}')
            w.formar_time("Tank", ["Tank", "Dois"])
            tk = w.chars["Tank"]
            w.grade = grade_da_cave(tk.L, 2)
            for c in w.chars.values():
                c.lua("WBOT_LigarDesligar()")
            while w.t < 45 and m.vivo and not tk.morto:
                w.passo(0.2)
            if True:
                r.checa(not m.vivo and not tk.morto, "112,201: mata o Captain que atira em %.0f s (tank com %d)" % (w.t, tk.hp))
            checa_erros(r, list(w.chars.values()))
        finally:
            w.fechar()
    # espiral: alvo recusado nao segura o ponto (la a regra continua valendo)
    w = sim.Mundo(2871)
    try:
        w.renascer, w.escala_mob = 9999, 20
        m = w.add_mob(144, "Elite Jungle Boa", 2, 93, -168, hp=900, dano=1, agressivo=0)
        m.vel = 0.001
        c = w.add_char("Ponto", classe="EV_PARTY_FM", x=83, y=-183, campos=CAMPOS, cfg={"WBotCaveRun": "2B", "WBotBoss2": "0100", "WBotMontar": "0"})
        c.cena, c.vel = 2, 9
        c.carregar()
        c.lua("""local o = WBOT_CaveRotaDireta
            WBOT_CAVE_ROTA[2] = {{83, -183, 1, 3}, {79, -109, 1, 3}}; WBOT_CAVE_ROTA[2].direto = true
            WBOT_CaveVarSync = function() end; WBOT_CaveVarAplicar = function() end""")
        w.grade = grade_da_cave(c.L, 2)
        c.lua("WBOT_LigarDesligar()")
        while w.t < 40 and sim.dist((c.x, c.y), (79, -109)) > 5:
            w.passo(0.2)
        r.checa(w.t < 40, "espiral: o alvo atras da parede nao prende o ponto (%.0f s, %.0f,%.0f, %s)" % (w.t, c.x, c.y, c.L.eval("SIM_WIDGET('lbEstado')._texto")))
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def caverun_espiral_time():
    """v2.279 (print do Char11 em 83,-183): a tamer acerta de longe a cobra do outro lado da parede, a vida cai e o time todo
    fica parado contra a parede ate ela morrer. Bloqueio e spawns reais do trecho."""
    r = Relatorio("Cave run: espiral em time sem atacar atraves da parede")
    for caso in ("com a correcao", "antes"):
        w = sim.Mundo(2790)
        try:
            w.renascer, w.escala_mob = 9999, 20
            outro = [w.add_mob(144, "Elite Jungle Boa", 2, 93, -168, hp=1500, dano=2, agressivo=0),
                     w.add_mob(149, "Elite Snake Head", 2, 98, -170, hp=1500, dano=2, agressivo=0)]
            for m in outro:
                m.vel = 0.001                       # presa atras da parede
            fim = w.add_mob(149, "Elite Snake Head", 2, 79, -109, hp=150, dano=2, agressivo=5)
            for i, (n, cl) in enumerate((("Tank", "EV_PARTY_QC"), ("Tamer", "EV_PARTY_XQ"), ("Dois", "EV_PARTY_QC"))):
                cfg = {"WBotMontar": "0"}
                cfg.update({"WBotCaveRun": "2G"} if i == 0 else {"WBotFollow": "1", "WBotFollowAlvo": "1"})
                c = w.add_char(n, classe=cl, x=83 + 1.5 * i, y=-183, campos=CAMPOS, cfg=cfg)
                c.cena, c.vel = 2, 9
                if n == "Tamer":
                    c.alcance = 15
                c.carregar()
                c.lua("""WBOT_QLista = function() return {{476, "Snake"}} end
                    uiTaskCanFinishTask = function() return false end
                    uiTaskGetTaskInfo = function(q) return {Detail = {target = '<Line><Item text="Kill Elite Snake Head " /><Item text="0/6" /></Line>', request = ""}} end
                    WBOT_KILL["2G"].pontos = {{82, -183, m = {149}}, {79, -109, m = {149}}}""")
                if caso == "antes":
                    c.lua("WBOT_ParedeCorta = function() return false end; WBOT_ParedeId = function() return false end")
            w.formar_time("Tank", ["Tank", "Tamer", "Dois"])
            tk, tm = w.chars["Tank"], w.chars["Tamer"]
            w.grade = grade_da_cave(tk.L, 2)
            for c in w.chars.values():
                c.lua("WBOT_LigarDesligar()")
            provocou, prov, prox = False, 0, 0
            while w.t < 100 and fim.vivo:
                w.passo(0.2)
                if prov < 8 and w.t >= max(prox, 0.8):      # a tamer apanha e o TAB dela pega a de tras
                    provocou, prov, prox = True, prov + 1, w.t + 0.4
                    outro[0].hp = min(outro[0].hp, 1400)
                    tm.levar(5, outro[0])
                    tm.lua("WBOT_AlvoSet(%d)" % outro[0].id)
            levou = sum(sum(m.dano_de.values()) for m in outro)
            if caso == "antes":
                r.checa(levou > 200, "(antes: o time batia nas de tras da parede: %d de dano, %.0f s)" % (levou, w.t))
            else:
                r.checa(provocou and levou <= 60, "ninguem fica batendo atraves da parede (%d de dano)" % levou)
                r.checa(not fim.vivo and w.t < 60, "seguiu o caracol e fez o ponto seguinte em %.0f s" % w.t)
                r.checa(sim.dist((tm.x, tm.y), (tk.x, tk.y)) < 14, "a tamer foi junto")
            checa_erros(r, list(w.chars.values()))
        finally:
            w.fechar()
    # quem bate de perto e nao chega (a menos do limite): o time todo larga pelo arquivo
    w = sim.Mundo(2791)
    try:
        w.escala_mob = 20
        boa = w.add_mob(144, "Elite Jungle Boa", 2, 107, -160, hp=5000, dano=2, agressivo=0)
        a = w.add_char("Perto", classe="EV_PARTY_QC", x=101, y=-164, campos=CAMPOS)
        b = w.add_char("Longe", classe="EV_PARTY_XQ", x=101, y=-165, campos=CAMPOS)
        for c in (a, b):
            c.cena = 2
            c.carregar()
        w.formar_time("Perto", ["Perto", "Longe"])
        for c in (a, b):
            c.lua("WBOT.ligado = true; WBOT.time = {eu = {chave = '%s'}}; WBOT_AlvoDist = function() return 150 end" % ("assassino" if c is a else "tamer"))
        res = []
        for i in range(30):
            boa.hp -= 10
            w.t += 0.2
            for c in (a, b):
                c.alvo = boa.id
                c.lua("WBOT.relogio = %f; WBOT.ultAtacar = WBOT_Agora(); WBOT_FollowGravar(WBOT_Agora())" % w.t)
            a.lua("WBOT_FollowLerLuta(WBOT_Agora(), 'Longe'); WBOT_FOLLOW_VISTOS.Longe = {seq='1', quando=WBOT_Agora(), alvo=%d}" % boa.id)
            b.lua("WBOT_FollowLerLuta(WBOT_Agora(), 'Perto')")
            res.append((bool(a.lua("return WBOT_ParedeCorta(WBOT_Agora(), %d, 'Elite Jungle Boa', %d)" % (boa.id, boa.hp))),
                        bool(b.lua("return WBOT_ParedeCorta(WBOT_Agora(), %d, 'Elite Jungle Boa', %d)" % (boa.id, boa.hp)))))
        t = [next((round(i * 0.2, 1) for i, x in enumerate(res) if x[k]), None) for k in (0, 1)]
        r.checa(t[0] is not None and t[0] <= 3.5 and t[1] is not None and t[1] <= 5, "de perto nao chega = larga, e quem ataca de longe larga junto (%s s)" % t)
        r.checa(not a.lua("return WBOT_ParedeCorta(WBOT_Agora(), 77, 'Avatar of Snake Demon', 100)"), "boss nunca entra")
        checa_erros(r, [a, b])
    finally:
        w.fechar()
    return r


def caverun_espiral_corpo_pendente():
    """v2.238 (print do Char30 em 101,-172, "Skipping unreachable target" por 1 min): grupo limpo, um corpo na fila de loot e
    so mobs do outro lado da parede ao alcance do TAB. O jogo ignora uiUserSetTarget(0): a rota largava o mob, a caca o
    via selecionado de novo e nem abria o corpo nem seguia."""
    r = Relatorio("Cave run: espiral com corpo na fila e mob atras da parede")
    w = sim.Mundo(2380)
    try:
        w.renascer, w.escala_mob = 9999, 22
        certo = w.add_mob(149, "Elite Snake Head", 2, 98, -170, hp=120, dano=2, agressivo=0)
        fim = w.add_mob(149, "Elite Snake Head", 2, 157, -160, hp=120, dano=2, agressivo=0)
        for x, y in ((107, -160), (96, -160), (112, -186)):
            w.add_mob(145, "Elite Jungle Boa", 2, x, y, hp=300, dano=2, agressivo=0)
        c = w.add_char("Char30", x=101, y=-172, campos=CAMPOS, cfg={"WBotCaveRun": "2G", "WBotMontar": "0", "WBotLoot": "1"})
        c.cena, c.vel = 2, 12
        c.carregar()
        c.lua("""WBOT_QLista = function() return {{476, "Snake"}} end
            uiTaskCanFinishTask = function() return false end
            uiTaskGetTaskInfo = function(q) return {Detail = {target = '<Line><Item text="Kill Elite Snake Head " /><Item text="0/6" /></Line>', request = ""}} end
            WBOT_KILL["2G"].pontos = {{96, -172, m = {149}}, {157, -160, m = {149}}}""")
        w.grade = grade_da_cave(c.L, 2)
        c.lua("WBOT_LootCarregar(); WBOT_LigarDesligar()")
        while w.t < 40 and certo.vivo:
            w.passo(0.2)
        c.lua("local a, x, y = WBOT_Posicao(); WBOT.lootFila = {{%d, WBOT_Agora(), a, x, y}, {%d, WBOT_Agora(), a, x, y}}" % (certo.id, certo.id + 90000))
        t0 = w.t
        while w.t - t0 < 90 and c.x < 115:
            w.passo(0.2)
        r.checa(not certo.vivo and w.t - t0 <= 20, "abriu os corpos e saiu do ponto em %.0f s" % (w.t - t0))
        while w.t - t0 < 90 and fim.vivo:
            w.passo(0.2)
        r.checa(not fim.vivo, "fez o ponto seguinte")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def alvo_solto_como_no_jogo():
    """v2.238: uiUserSetTarget(0) nao faz nada no jogo: o alvo largado pelo bot nao volta a valer ate o TAB."""
    r = Relatorio("Alvo largado (o jogo nao desmarca)")
    w = sim.Mundo(2381)
    try:
        m = w.add_mob(1, "Wolf", 1, 3, 0, agressivo=0)
        c = w.add_char("Solo", campos=CAMPOS)
        c.carregar()
        c.lua("WBOT.ligado = true; WBOT_AlvoSet(%d)" % m.id)
        r.checa(int(c.L.eval("(WBOT_AlvoInfo())")) == m.id, "seleciona")
        c.lua("WBOT.alvoLuta = %d; WBOT.ultimoAlvo = %d; WBOT_AlvoSet(0)" % (m.id, m.id))
        r.checa(c.alvo == m.id and int(c.L.eval("(WBOT_AlvoInfo())")) == 0, "largado: o jogo mostra, o bot nao ve")
        r.checa(bool(c.L.eval("WBOT.alvoLuta == nil and WBOT.ultimoAlvo == nil")), "largado vivo nao conta como morto")
        c.lua("WBOT_AlvoTab()")
        r.checa(int(c.L.eval("(WBOT_AlvoInfo())")) == m.id, "TAB: volta a valer")
        c.lua("WBOT_AlvoSet(0); WBOT.ligado = false")
        r.checa(int(c.L.eval("(WBOT_AlvoInfo())")) == m.id, "bot parado: vale o que o jogo mostra")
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


def bolsa_libera_pouco():
    """v3.17 (Char6/Char12/Char16 30/12: a cada 4 min largavam a caca para vender 1 item, com a bolsa cheia do que nada
    vende): a ida liberou pouco = a proxima so em 15 min, com aviso."""
    r = Relatorio("Bolsa cheia: a ida liberou pouco = espera 15 min")
    w = sim.Mundo(3171)
    try:
        w.add_item(101, "White Robe", 3)
        loja = w.add_npc(9500, "Grocer", 1, 30, 0)
        loja["func"] = ["shop"]
        c = w.add_char("Cheio", x=0, y=0, campos=CAMPOS, cfg={"WBotVendeK": "3:0"})
        c.carregar()
        c.lua(w.lua_bolsa_dados())
        c.dar_item(101, cor=0)
        for _ in range(9):
            c.dar_item(101, cor=2)
        c.lua("SIM_M = ''; uiClientMsg = function(t) SIM_M = SIM_M .. tostring(t) .. '|' end; WBOT_LigarDesligar()")
        sim.rodar(w, 60)
        r.checa(len(c.vendidos) == 1 and c.L.eval("WBOT.bolsa == nil"), "vendeu o unico marcado e voltou (%d)" % len(c.vendidos))
        f = c.L.eval("(WBOT.bolsaSemAte or 0) - WBOT_Agora()")
        r.checa(f > 700, "proxima ida so em %d s" % f)
        r.checa("free slot" in c.L.eval("SIM_M"), "avisou no chat")
        c.dar_item(101, cor=0)
        sim.rodar(w, 60)
        r.checa(len(c.vendidos) == 1, "encheu de novo: nao larga a caca")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def world2_rotas():
    """v3.17 (usuario: "muitos erros em world2 ... manda em rotas erradas"): dados reais: chao, estacoes, NPCs e lojas do
    mapa 17. Plano velho largado, ilhas fora, distancia andando, pocao so do nivel 85+."""
    r = Relatorio("World2: rotas, lojas e ilhas")
    w = sim.Mundo(3170)
    try:
        c = w.add_char("Cris", cena=17, x=1451.0, y=1337.0, campos=CAMPOS, cfg={"WBotTMemOn": "0", "WBotQPxO": "1", "WBotQPxE": "1", "WBotMontar": "0"})
        c.nivel = 61
        c.carregar()
        L = c.L
        L.execute("WBOT_MeuNivel = function() return 61 end")
        for i in (57, 70, 71, 72, 89, 94, 95):
            r.checa(L.eval("WBOT_TerrPedaco(17, WBOT_ESTACOES[%d][2], WBOT_ESTACOES[%d][3]) == WBOT_TerrPedaco(17, 1451, 1337)" % (i, i)), "estacao %d no continente" % i)
        chega = lambda x, y: bool(L.eval("WBOT_Alcanca(17, 1451, 1337, 17, %d, %d)" % (x, y)))  # noqa: E731
        r.checa(chega(1444, 1384) and chega(1156, 1929) and chega(1773, 1042), "vila, Simen Mountain e Black Iron: chega")
        r.checa(not chega(614, 1260) and not chega(467, 388) and not chega(-156, 1016), "Peace, Birdie e Cloud Island: nao chega")
        r.checa(L.eval("WBOT_Alcanca(1, 178, -516, 17, 1444, 1384)") and not L.eval("WBOT_Alcanca(1, 178, -516, 17, 614, 1260)"), "de Stone City: a vila sim, a ilha nao")
        r.checa(L.eval("WBOT_Alcanca(17, 592, 1203, 17, 614, 1260)"), "quem ja esta na ilha anda nela")
        d = L.eval("(WBOT_DistAndando(17, 1451, 1337, 1773, 1042))")
        r.checa(d > 470, "Moon Dragon -> Black Iron andando: %d (reta 437)" % d)
        for f in ("shop", "bank", "mail"):
            n = L.eval("(function() local n = WBOT_BolsaNpc('%s'); if n then return n[1] .. ' ' .. n[2] .. ',' .. n[3] .. ' ' .. n[4] end end)()" % f)
            r.checa(n is None or n.startswith("17 1") , "%s mais perto fica no continente (%s)" % (f, n))
        # quest route: nenhuma quest de ilha
        ruins = L.eval("""(function() local t = {}; WBOT_MeuNivel = function() return 75 end
            for id, q in pairs(WBOT_QROTA) do local a, e = WBOT_QROTA_NPC[q[7]], WBOT_QROTA_NPC[q[8]]
              if a and e and a[2] == 17 and WBOT_RotaQChega(17, 1451, 1337, a, e, q[9]) and a[3] < 1000 then table.insert(t, id .. '=' .. a[1]) end end
            WBOT_MeuNivel = function() return 61 end return table.concat(t, ', ') end)()""")
        r.checa(ruins == "", "nenhuma quest das ilhas (%s)" % ruins)
        # o caso do log: plano feito em Rattan (54 -> 13), Stop, chegou em Moon Dragon, Start
        w.add_estacao(57, 2071, "Transport Fay", 17, 1449, 1338)
        pedidos = []
        L.globals()["SIM_PEDIU"] = lambda ce, x, y: pedidos.append((ce, int(x), int(y)))
        L.execute("local o = WBOT_Andar; WBOT_Andar = function(f, ce, x, y, h) SIM_PEDIU(ce, x, y); return o(f, ce, x, y, h) end")
        L.execute("ALVO = {17, 1500, 1395, 'Ruffian'}; WBOT.follow = {ruim = {}, qDest = '17:1500:1395', tele = {de = 54, para = 13, ini = 0, cIni = 1}, planoProx = 0}")
        L.execute("WBOT_QIr(WBOT_Agora(), ALVO)")
        r.checa(L.eval("WBOT.follow.tele == nil"), "trocou de mapa: larga o plano velho")
        L.execute("WBOT.follow.tele = {de = 54, para = 13, ini = 0}; WBOT.follow.qDest = '17:1500:1395'; WBOT_LigarDesligar()")
        r.checa(L.eval("WBOT.follow.tele == nil and WBOT.follow.qDest == nil"), "Start: comeca sem plano velho")
        L.execute("WBOT_LigarDesligar()")
        r.checa(all(p[0] == 17 for p in pedidos), "nenhum pedido para outro mapa (%s)" % pedidos[:3])
        # de um mapa aberto para outro: nunca "andando"
        r.checa(L.eval("(function() WBOT.viagemQuest = true; local p = WBOT_FollowPlano(17, 1451, 1337, 1, -211, -825, 61, {}, 0, 30); WBOT.viagemQuest = nil; return p and p.direto == nil and p.de end)()") == 57,
                "de Moon Dragon para o mapa 1: pela Fay 57")
        # pocao
        L.execute("SIM_M = ''; uiClientMsg = function(t) SIM_M = SIM_M .. tostring(t) .. '|' end")
        L.execute("WBOT_PotIr(WBOT_Agora(), {'Fighting Healing Potion'}, true)")
        r.checa("85+" in L.eval("SIM_M") and L.eval("WBOT.bolsa == nil"), "Fighting Healing Potion: diz onde vende (%s)" % L.eval("SIM_M")[:90])
        L.execute("WBOT_PotIr(WBOT_Agora(), {'Healing Potion'}, true)")
        loja = L.eval("WBOT.bolsa and (WBOT.bolsa.pot.npc[1] .. ' ' .. WBOT.bolsa.pot.npc[2] .. ',' .. WBOT.bolsa.pot.npc[3])")
        r.checa(loja == "17 1437,1384", "Healing Potion: o Apothecary da vila (%s)" % loja)
        L.execute("WBOT.bolsa = nil")
        import time as _t
        t0 = _t.process_time()
        L.execute("WBOT.viagemQuest = true; for i = 1, 10 do WBOT_FollowPlano(17, 1300 + i * 32, 1400, 17, 1156, 1929, 61, {}, 0, 30) end; WBOT.viagemQuest = nil")
        r.checa((_t.process_time() - t0) / 10 < 0.15, "cada conta de viagem: %.0f ms" % ((_t.process_time() - t0) * 100))
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def fay_membro_fora_da_cena():
    """v2.255 (print do usuario: a tamer no time, mas em Stone City; a fada na Snake Cave ficava "healing Char41" e o
    lider esperava a vida dela antes do boss): membro sem o WBOT em outra cena nao conta; dentro da cave o mapa do time da
    o lugar da entrada para quem esta la dentro; e a caixa da aba Team vale para todos os personagens."""
    r = Relatorio("Fay e lider ignoram quem esta no time mas fora da cena")
    casos = [("Stone City", 1, 220, -505, False), ("dentro (posicao da entrada)", 1, -170, -205, True), ("na mesma cave", 2, 110, 190, True)]
    for nome, tc, tx, ty, conta in casos:
        w = sim.Mundo(255)
        try:
            tank = w.add_char("Lider", cena=2, x=110, y=194, campos=CAMPOS)
            fay = w.add_char("Fada", cena=2, x=112, y=196, classe="EV_PARTY_BH", campos=CAMPOS,
                             cfg={"WBotFay": "1", "WBotFKeys": "7", "WBotFIni": "70", "WBotFAte": "95"})
            tamer = w.add_char("Tamer", cena=2 if conta else 1, x=114 if conta else 220, y=192 if conta else -505, campos=CAMPOS)
            w.formar_time("Lider", ["Lider", "Fada", "Tamer"])
            for c in (tank, fay):
                c.carregar()
                c.lua("function uiWorldMap_GetSelfTeamOtherPlayerInfo() return {{Name='Tamer', ContinentId=%d, PosX=%d, PosY=%d}} end" % (tc, tx, ty))
            fay.lua("SIM_LIGAR_CURA(); SIM_CAMPO('ebFKeys', '7'); SIM_CAMPO('ebFIni', '70'); SIM_CAMPO('ebFAte', '95'); WBOT_FayCarregar()")
            fay.lua("WBOT_FayLigarDesligar()")
            sim.rodar(w, 8)
            tamer.hp = int(tamer.maxhp * 0.4)
            vistos = set()
            for _ in range(20):
                sim.rodar(w, 0.5)
                vistos.add("Tamer" in str(fay.L.eval("tostring(SIM_WIDGET('lbEstado'):getText())")))
            r.checa((True in vistos) == conta, "%s: a fada %s da tamer" % (nome, "cuida" if conta else "nao cuida"))
            pior = tank.lua("local s = WBOT_TimeSaude(WBOT_Agora(), 2); return s.pior and s.pior.nome or '-'")
            if not conta:
                r.checa(pior != "Tamer", "%s: o lider nao espera a vida dela (%s)" % (nome, pior))
                tank.lua("WBOT_TimeDesenhar()")
                r.checa("far away" in str(tank.L.eval("SIM_WIDGET('lbTm4'):getText() .. SIM_WIDGET('lbTm5'):getText()")), "aba Team mostra far away")
                # voltou para a cave = conta de novo
                tamer.cena, tamer.x, tamer.y = 2, 114, 192
                fay.lua("function uiWorldMap_GetSelfTeamOtherPlayerInfo() return {{Name='Tamer', ContinentId=1, PosX=-172, PosY=-208}} end")
                sim.rodar(w, 12)
                r.checa(tamer.hp > tamer.maxhp * 0.6, "voltou para a cave: a fada cura (%d%%)" % (100 * tamer.hp / tamer.maxhp))
            else:
                # desmarcada na aba Team do lider: vale tambem para a fada
                tank.lua("for i = 1, 2 do if WBOT.time.membros[i].nome == 'Tamer' then local b = SIM_WIDGET('cbTmA' .. i); "
                         "b:SetChecked(false); WBOT_ForaClique(b, i) end end")
                tamer.hp = int(tamer.maxhp * 0.4)
                sim.rodar(w, 2)
                h = tamer.hp
                sim.rodar(w, 10)
                r.checa(fay.lua("return WBOT_MembroFora(WBOT_Agora(), 'Tamer') and 1 or 0") == 1 and tamer.hp <= h * 1.2,
                        "%s: desmarcada na aba Team = a fada ignora (%d -> %d)" % (nome, h, tamer.hp))
            checa_erros(r, [tank, fay])
        finally:
            w.fechar()
    return r


def cave_mode_sem_tecla():
    """v2.255 (print do usuario: lider morto em "waiting for Fay revive" e a Fay com a Revive key vazia): avisa os dois."""
    r = Relatorio("Cave mode: aviso da Revive key vazia")
    w = sim.Mundo(2551)
    try:
        lider = w.add_char("Lider", x=0, y=0, campos=CAMPOS, cfg={"WBotCaveMode": "1"})
        fay = w.add_char("Fada", x=0, y=3, classe="EV_PARTY_BH", campos=CAMPOS, cfg={"WBotFay": "1", "WBotFKeys": "7"})
        w.formar_time("Lider", ["Lider", "Fada"])
        for c in (lider, fay):
            c.carregar()
            c.lua("SIM_MSGS = ''; function uiClientMsg(t) SIM_MSGS = SIM_MSGS .. tostring(t) .. '\\n' end")
        fay.lua("SIM_LIGAR_CURA(); SIM_LIGAR_REVIVE(); SIM_CAMPO('ebFKeys', '7'); SIM_CAMPO('ebFRev', ''); WBOT_FayCarregar()")
        lider.lua("WBOT_LigarDesligar()")
        fay.lua("WBOT_FayLigarDesligar()")
        sim.rodar(w, 6)
        ml, mf = str(lider.L.eval("SIM_MSGS")), str(fay.L.eval("SIM_MSGS"))
        r.checa(ml.count("Fada cannot revive") == 1, "aviso no chat do lider, uma vez (%r)" % ml)
        r.checa(mf.count("this character cannot revive") == 1, "aviso no chat da fada (%r)" % mf)
        lider.hp, lider.morto, lider.destino = 0, True, None
        sim.rodar(w, 3)
        e = str(lider.L.eval("tostring(SIM_WIDGET('lbEstado'):getText())"))
        r.checa("Fada cannot revive" in e, "morto: o status diz o motivo (%s)" % e)
        fay.lua("SIM_CAMPO('ebFRev', '8')")
        sim.rodar(w, 3)
        e = str(lider.L.eval("tostring(SIM_WIDGET('lbEstado'):getText())"))
        r.checa("waiting for Fay revive" in e or not lider.morto, "com a tecla: espera a fada (%s)" % e)
        sim.rodar(w, 25)
        r.checa(not lider.morto, "e a fada revive")
        checa_erros(r, [lider, fay])
    finally:
        w.fechar()
    return r


def follow_dois_teleportes():
    """v2.254 (log da Char9 25/12): o lider pega Stone City -> Sky Village -> The Wounded Camp em 3 s; quem segue, ainda a
    caminho da primeira estacao, trocava pelo segundo teleporte e ia a pe ate a Sky Village (1029)."""
    r = Relatorio("Follow: dois teleportes seguidos do lider")
    for atraso in (0.5, 3):
        w = sim.Mundo(254)
        try:
            _estacoes_reais(w)
            nomes = ["Lider", "Fay"]
            l = w.add_char("Lider", x=180, y=-515, campos=CAMPOS)
            f = w.add_char("Fay", x=188, y=-500, campos=CAMPOS,
                           cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotMontar": "0"})
            w.formar_time("Lider", nomes)
            for c in (l, f):
                c.carregar()
                c.lua(w.lua_estacoes())
                c.lua("WBOT_MeuNivel = function() return 40 end")
            f.lua("WBOT_LigarDesligar()")
            sim.rodar(w, 6)
            f.x, f.y = 196, -500                   # ficou alguns passos atras quando o lider clica
            for de, para, x, y in ((32, 13, 165, 515), (13, 55, 274, -112)):
                l.lua("WBOT.meuTeleSeq = (WBOT.meuTeleSeq or 0) + 1; WBOT.meuTele = {%d, %d, WBOT_Agora()}" % (de, para))
                sim.rodar(w, 0.6)
                l.x, l.y = x, y
                sim.rodar(w, atraso)
            sim.rodar(w, 25)
            meus = [(d, p) for _, n, d, p in w.teleportes if n == "Fay"]
            r.checa(meus == [(32, 13), (13, 55)], "%.1f s entre os dois: pegou os dois na ordem (%s)" % (atraso, meus))
            r.checa(math.hypot(f.x - l.x, f.y - l.y) < 15, "%.1f s: chegou no lider (%d,%d)" % (atraso, f.x, f.y))
            checa_erros(r, [l, f])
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


def bolsa_na_porta_da_cave():
    """v2.251 (pedido do usuario): saiu da cave com a bolsa cheia ou quase = vende no NPC do lado da porta antes de
    entregar a quest, sem gastar o Token para isso; quem segue vende junto; "Go sell" de dentro da cave sai pela porta."""
    r = Relatorio("Bolsa: vende no NPC da porta da cave")
    for qual in ("lider e seguidor", "so o seguidor", "Go sell de dentro", "bolsa com espaco"):
        w = _guilda_mundo(2510, dia=1)
        try:
            w.add_item(101, "White Robe", 3)
            for t, nome, x, y in ((4652, "Roaming Apothecary", -169, -199), (9500, "Rich Man", 178, -510)):
                w.add_npc(t, nome, 1, x, y)["func"] = ["shop"]
            cfg = {"WBotCaveRun": "2G", "WBotGqPega": "1", "WBotVendeK": "3:0"}
            g = _guilda_char(w, "Guia", cfg, x=220.0, y=-480.0)
            a = _guilda_char(w, "SegA", {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotVendeK": "3:0",
                                         "WBotFollowVende": "1"}, x=215.0, y=-480.0)
            w.formar_time("Guia", ["Guia", "SegA"])
            for c in (g, a):
                c.lua(w.lua_bolsa_dados())
            _guilda_boas(w)
            for c in (g, a):
                c.lua("WBOT_LigarDesligar()")
            onde, deu, entregue_na_venda, clicou, usos = {"Guia": [], "SegA": []}, False, None, False, None
            vend = {"Guia": 0, "SegA": 0}
            entradas, ant = 0, 1
            while w.t < 500 and g.L.eval("WBOT.ligado"):
                w.passo(0.2)
                if g.cena == 2 and ant != 2:
                    entradas += 1
                ant = g.cena
                if g.cena == 2 and a.cena == 2 and not deu:
                    deu = True
                    quais = {"lider e seguidor": (g, a), "so o seguidor": (a,), "Go sell de dentro": (g,), "bolsa com espaco": ()}[qual]
                    for c in (g, a):
                        livres = c.bolsa_dim[0] * c.bolsa_dim[1] - len(c.bolsa)
                        for _ in range(max(0, livres - (3 if c in quais else 7))):
                            c.dar_item(101, cor=0)
                    usos = len(g.usos)
                    if qual == "Go sell de dentro":
                        sim.rodar(w, 1)
                        g.lua("WBOT_BolsaIrVenderClique()")
                for c in (g, a):
                    if len(c.vendidos) > vend[c.nome]:
                        vend[c.nome] = len(c.vendidos)
                        onde[c.nome].append((c.cena, round(c.x), round(c.y), len(c.entregues)))
            perto = lambda l: bool(l) and all(z[0] == 1 and math.hypot(z[1] + 169, z[2] + 199) < 9 and z[3] == 0 for z in l)
            if qual == "bolsa com espaco":
                r.checa(not onde["Guia"] and not onde["SegA"], "%s: nao para para vender" % qual)
            else:
                if qual != "so o seguidor":
                    r.checa(perto(onde["Guia"]), "%s: o lider vendeu na porta, antes de entregar (%s)" % (qual, onde["Guia"][:2]))
                if qual != "Go sell de dentro":
                    r.checa(perto(onde["SegA"]), "%s: quem segue vendeu na porta (%s)" % (qual, onde["SegA"][:2]))
            r.checa(entradas == (2 if qual == "Go sell de dentro" else 1), "%s: %d entrada(s) na cave" % (qual, entradas))
            r.checa(len(g.entregues) == 1 and len(a.entregues) == 1, "%s: quest entregue em %d s (%s %s)" % (qual, w.t, g.entregues, a.entregues))
            checa_erros(r, [g, a])
        finally:
            w.fechar()
    return r


def bolsa_no_reputation():
    """v2.251 (pedido do usuario): "vender no ato de pegar a quest de reputation, esse NPC compra e vende": na Snake Cave
    com a quest de reputation o lider e quem segue vendem no Reputation Merchant, nao na porta."""
    r = Relatorio("Bolsa: vende no Reputation Merchant (pegar e entregar)")
    w = _rep_mundo(2511, dia=1)
    try:
        w.add_item(101, "White Robe", 3)
        w.add_npc(4652, "Roaming Apothecary", 1, -169, -199)["func"] = ["shop"]
        rep = [n for n in w.npcs if n["nome"] == "Reputation Merchant"][0]
        rep["func"] = ["shop"]
        g = _guilda_char(w, "Guia", {"WBotCaveRun": "2G", "WBotGqPega": "1", "WBotGqRepu": "1", "WBotVendeK": "3:0"}, x=220.0, y=-480.0)
        a = _guilda_char(w, "SegA", {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotVendeK": "3:0",
                                     "WBotFollowVende": "1"}, x=215.0, y=-480.0)
        w.formar_time("Guia", ["Guia", "SegA"])
        for c in (g, a):
            c.lua(w.lua_bolsa_dados())
            for _ in range(5):
                c.dar_item(101, cor=0)
        _guilda_boas(w)
        for c in (g, a):
            c.lua("WBOT_LigarDesligar()")
        onde, vend, ant, deu = {"Guia": [], "SegA": []}, {"Guia": 0, "SegA": 0}, 1, False
        while w.t < 500 and g.L.eval("WBOT.ligado"):
            w.passo(0.2)
            if g.cena == 2 and a.cena == 2 and not deu:
                deu = True
                for c in (g, a):
                    while len(c.bolsa) < c.bolsa_dim[0] * c.bolsa_dim[1]:
                        c.dar_item(101, cor=0)
            for c in (g, a):
                if len(c.vendidos) > vend[c.nome]:
                    vend[c.nome] = len(c.vendidos)
                    onde[c.nome].append(("depois" if deu else "antes", c.cena, round(c.x), round(c.y)))
        for c in (g, a):
            l = onde[c.nome]
            r.checa(l and all(z[1] == 1 and math.hypot(z[2] - rep["x"], z[3] - rep["y"]) < 12 for z in l), "%s: so vendeu no Reputation Merchant (%s)" % (c.nome, l[:3]))
            r.checa({z[0] for z in l} == {"antes", "depois"}, "%s: ao pegar (antes da cave) e ao entregar" % c.nome)
            r.checa(sorted(q for _, q in c.entregues) == [456, 476], "%s entregou as duas em %d s (%s)" % (c.nome, w.t, c.entregues))
        checa_erros(r, [g, a])
    finally:
        w.fechar()
    return r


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
        r.checa(len(ordem) <= 58, "poucas sobras: %d mortes para 55 pedidas" % len(ordem))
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


RC_NOME = {398: "Elite Aborigine Guard", 401: "Elite Tree Man", 357: "Ancient City Evil Ghost", 351: "Golden Macaque Head",
           353: "Tiger King", 355: "Aborigine Officer", 94: "Evil Tao Beard", 397: "Elite Poison Fly", 399: "Elite Boa",
           400: "Elite Wild Wolf", 402: "Elite Wild Mule", 403: "Elite Golden Macaque"}
RC_SPAWN = {94: [(153, 211)],
            351: [(136, -364)],
            353: [(61, -172)],
            355: [(44, -56)],
            357: [(135, 48), (142, 44), (152, 41), (164, 41), (146, 64), (152, 68), (173, 59), (173, 48), (178, 126), (176, 118), (186, 104), (191, 100), (199, 107), (204, 107), (189, 117), (192, 114), (88, 90), (100, 90), (42, 139), (57, 143), (119, 149), (122, 136), (68, 205), (73, 195), (114, 201), (138, 210), (140, 193), (153, 188), (164, 192), (66, 67), (66, 51), (70, 41), (163, 66), (196, 95), (186, 123)],
            397: [(112, -452), (166, -442), (199, -466), (209, -457), (180, -433), (130, -427), (146, -426), (136, -375), (189, -359), (81, -357)],
            398: [(148, -87), (153, -90), (151, -54), (152, -61), (180, -45), (184, -46), (114, -58), (114, -63), (109, -60), (49, -52), (50, -61), (77, -56), (78, -64), (119, -8), (125, -6)],
            399: [(105, -447), (111, -461), (204, -462), (170, -437), (81, -445), (84, -450)],
            400: [(93, -236), (93, -241), (43, -224), (48, -222), (54, -221), (57, -179), (66, -179), (57, -250), (61, -253), (123, -203), (127, -208), (87, -255), (88, -261), (118, -248), (124, -248)],
            401: [(93, 80), (91, 111), (102, 109), (51, 141), (117, 142), (91, 185), (104, 185), (141, 226), (153, 230), (88, 222), (96, 221), (82, 71), (89, 71), (89, 161), (102, 159), (91, 137), (100, 137)],
            402: [(153, -134), (158, -144), (185, -126), (188, -131), (82, -131), (91, -126), (119, -144), (113, -147), (54, -117), (47, -123), (110, -172), (117, -173)],
            403: [(131, -408), (138, -408), (145, -408), (130, -373), (141, -373), (138, -350), (133, -323), (141, -323), (82, -362), (88, -357), (184, -360), (193, -363), (38, -363), (41, -359)]}
RC_PEDE = {398: 8, 401: 8, 357: 8, 351: 1, 353: 1, 355: 1, 94: 1}


def _rc_mundo(seed, agressivo=0):
    """Rattan Cave (cena 5) com os spawns reais (npclocation_fb004) e as duas saidas"""
    w = sim.Mundo(seed)
    w.renascer, w.escala_mob = 9999, 22
    mobs = [w.add_mob(t, RC_NOME[t], 5, x, y, hp=300, dano=2, agressivo=agressivo) for t, ps in RC_SPAWN.items() for x, y in ps]
    w.add_npc(405, "Ancient Rattan", 5, 36, -454)["saida"] = (1, -206, -824)
    w.add_npc(416, "Captured Child", 5, 161, 231)["saida"] = (1, -206, -824)
    return w, mobs


def _rc_conta(c, cont):
    c.lua("""KC = {%s}
        WBOT_QLista = function() return {{475, "Battle in Rattan Cave"}} end
        uiTaskGetTaskInfo = function(q) local t = {}
            for _, v in pairs(KC) do table.insert(t, '<Line><Item text="Kill ' .. v[1] .. ' " /><Item text="' .. v[2] .. '/' .. v[3] .. '" /></Line>') end
            return {Detail = {target = table.concat(t, ""), request = ""}} end
        uiTaskCanFinishTask = function(q) for _, v in pairs(KC) do if v[2] < v[3] then return false end end return true end"""
          % ",".join('{"%s",%d,%d}' % (RC_NOME[t], cont[t], n) for t, n in RC_PEDE.items()))


def _rc_guilda(caso):
    """v2.264 (pedido do usuario: quest de guilda da Rattan Cave como a da Snake Cave): quest 475 com a cave real e 3
    personagens; caso 1: um ja tem metade (os contadores decidem o que falta)."""
    r = Relatorio("Rattan Cave: quest de guilda 475 (%d)" % (caso + 1))
    w, mobs = _rc_mundo(264 + caso)
    try:
        cs, cont = [], {}
        for k, n in enumerate(["Guia", "SegA", "SegB"]):
            cfg = {"WBotCaveRun": "5G"} if k == 0 else {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}
            c = w.add_char(n, x=43 + k, y=-447 + k, campos=CAMPOS, cfg=cfg)
            c.cena, c.vel = 5, 14
            cs.append(c)
        w.formar_time("Guia", ["Guia", "SegA", "SegB"])
        for k, c in enumerate(cs):
            c.carregar()
            cont[c.nome] = dict.fromkeys(RC_PEDE, 0)
            if caso == 1:                      # ninguem precisa do Tiger King; so um ainda precisa de Tree Man
                cont[c.nome].update({353: 1, 401: 3 if k == 2 else 8})
            _rc_conta(c, cont[c.nome])
        w.grade = grade_da_cave(cs[0].L, 5)
        for c in cs:
            c.lua("WBOT_LigarDesligar()")
        t0, contados, fim, ordem, ult = w.t, set(), None, [], w.t
        while w.t - t0 < 900 and cs[0].cena == 5 and w.t - ult < 150:
            w.passo(0.2)
            for m in mobs:
                if not m.vivo and m.id not in contados:
                    contados.add(m.id)
                    ordem.append(m.tipo)
                    ult = w.t
                    for c in cs:
                        if m.tipo in RC_PEDE and math.hypot(c.x - m.x, c.y - m.y) <= 30 and cont[c.nome][m.tipo] < RC_PEDE[m.tipo]:
                            cont[c.nome][m.tipo] += 1
                            _rc_conta(c, cont[c.nome])
            if fim is None and all(v == RC_PEDE for v in cont.values()):
                fim = w.t - t0
        falta = {n: {RC_NOME[t]: q for t, q in v.items() if q < RC_PEDE[t]} for n, v in cont.items()}
        onde = ["%s %d %.0f,%.0f %s" % (c.nome, c.cena, c.x, c.y, c.L.eval("SIM_WIDGET('lbEstado')._texto")) for c in cs]
        r.checa(fim is not None, "todos completaram em %s s %s" % ("%.0f" % fim if fim else "-", "" if fim else (falta, onde)))
        r.checa(cs[0].cena != 5, "saiu da cave em %.0f s (%s)" % (w.t - t0, onde[0]))
        fora = [t for t in ordem if t not in RC_PEDE]        # os colados no Golden Macaque Head e no Tiger King podem ir junto
        r.checa(len(fora) <= 2 and set(fora) <= {397, 400, 403}, "so mobs da lista: %s" % {RC_NOME[t]: ordem.count(t) for t in sorted(set(ordem))})
        r.checa(len(ordem) <= (34 if caso == 0 else 29), "poucas sobras: %d mortes" % len(ordem))
        t1 = w.t
        while w.t - t1 < 60 and any(c.cena == 5 for c in cs):
            w.passo(0.2)
        r.checa(all(c.cena != 5 for c in cs), "quem segue saiu junto (%s)" % [(c.nome, c.cena, round(c.x), round(c.y)) for c in cs])
        if caso == 1:
            r.checa(353 not in ordem, "pulou o Tiger King (todos ja tinham)")
        r.checa(w.batidas <= 400, "%d batidas na parede" % w.batidas)
        checa_erros(r, cs)
    finally:
        w.fechar()
    return r


BV_SPAWN = {5321: [(661, 212), (700, 216), (668, 196), (676, 212), (710, 205), (682, 181), (689, 198), (702, 180), (675, 161), (693, 159), (680, 140), (662, 127)], 5322: [(718, 135), (733, 142), (743, 135), (731, 99), (729, 120), (714, 98), (744, 111), (685, 99), (717, 81), (686, 86), (662, 106), (658, 85)], 5323: [(635, 143), (629, 130), (580, 119), (562, 104), (542, 130), (547, 152), (581, 97), (545, 110), (563, 85), (561, 125), (607, 147), (585, 147)], 5324: [(553, 214), (582, 213), (597, 200), (600, 181), (580, 192), (562, 190), (544, 198), (546, 175), (564, 169), (599, 163), (582, 172), (565, 147)], 5325: [(562, 64)]}
BV_NOME = {5321: "Lurker", 5322: "Barren Blader", 5323: "Elite Flying Centipede", 5324: "Elite Flying Snake", 5325: "Evil Chieftain"}
BV_FALA = {5339: ("Scout of Cloud Mountain", 668, 145, "Scout's Information"), 5340: ("Monk Huian", 546, 95, "Spy's Information"),
           5341: ("Caravan Survivor", 567, 221, "Survivor's Letter"), 5342: ("Caravan Captain", 715, 218, "Caravan Seal")}


def _bv_mundo(seed, agressivo=6):
    """Bamboo Valley (cena 19) com spawns, pessoas, estela e as 6 quests reais; fora, os 2 NPCs e as cobras"""
    w = sim.Mundo(seed)
    w.renascer, w.escala_mob = 9999, 20
    mobs = [w.add_mob(t, BV_NOME[t], 19, x, y, hp=1900 if t == 5325 else 330, dano=6, agressivo=agressivo) for t, ps in BV_SPAWN.items() for x, y in ps]
    for k in range(8):
        w.add_mob(6, "Green Bamboo Snake", 1, 405 + 5 * (k % 4), -18 - 6 * (k // 4), hp=260, dano=3, agressivo=0)
    w.add_npc(40, "Wounded Panda", 1, 332, 157)["quests"] = [103, 1675]
    m = w.add_npc(41, "White Cloud Master", 1, 397, 185)
    m["quests"], m["entrada"] = [103, 104, 1676, 1677, 1682], (19, 672.0, 31.0)
    for t, (n, x, y, _) in BV_FALA.items():
        w.add_npc(t, n, 19, x, y)
    w.add_npc(5333, "Floating Ghost", 19, 680, 27)["saida"] = (1, 399.0, 183.0)
    w.add_estacao(83, 5343, "Myth Stele (Teleport to Exit)", 19, 569, 61)
    w.estacoes[82] = {"cena": 19, "x": 680, "y": 29, "id": 0, "tipo": 0, "nome": ""}
    w.add_linha(83, 82)

    def q(i, nome, da, rec, partes):
        w.quests[i] = {"id": i, "nome": nome, "tipo": 0, "mob": "", "cena": 1, "x": 397, "y": 185, "qtd": sum(p["n"] for p in partes),
                       "npc": (rec[0], 1, rec[1], rec[2]), "partes": partes, "da": da, "recebe": 40 if rec[0] == "Wounded Panda" else 41}
    P, M = ("Wounded Panda", 332, 157), ("White Cloud Master", 397, 185)
    pa = lambda txt, n, *mobs: {"txt": txt, "n": n, "mobs": mobs}
    q(103, "Send Letter to the Nunnery", 40, M, [])
    q(104, "Avoid the Evil in the Nunnery", 41, M, [pa("Get Apotropaion Letter", 5, 6)])
    q(1675, "Seize Treasures back", 40, P, [pa("Get Stolen Property", 5, 5321, 5322)])
    q(1676, "Battle in Bamboo Valley", 41, M, [pa("Kill Elite Flying Centipede", 10, 5323), pa("Kill Elite Flying Snake", 10, 5324)])
    q(1677, "Exterminate Evil Chieftain", 41, M, [pa("Kill Lurker", 6, 5321), pa("Kill Barren Blader", 6, 5322), pa("Kill Evil Chieftain", 1, 5325)])
    q(1682, "Different Identities", 41, M, [dict(pa("Get " + f[3], 1), fala=t) for t, f in BV_FALA.items()])
    return w, mobs


def _bv_roda(caso):
    r = Relatorio("Bamboo Valley: todas as quests na melhor rota (%s)" % ("sozinho" if caso == 0 else "lider + 2 seguindo" if caso == 1 else "metade ja feita"))
    w, mobs = _bv_mundo(281 + caso, agressivo=6 if caso != 1 else 0)
    try:
        cs = []
        for k, n in enumerate(["Guia", "SegA", "SegB"][:3 if caso == 1 else 1]):
            cfg = {"WBotCaveRun": "19Q", "WBotGqPega": "1"} if k == 0 else {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}
            c = w.add_char(n, x=380 + k, y=170, campos=CAMPOS, cfg=dict(cfg, WBotMontar="0"), hp=4000)
            c.vel = 14
            cs.append(c)
        if caso == 1:
            w.formar_time("Guia", [c.nome for c in cs])
        for c in cs:
            c.carregar()
            c.lua("WBOT_MeuNivel = function() return 13 end")
        g = cs[0]
        cave = grade_da_cave(g.L, 19)
        w.grade = cave | {(x, y) for x in range(280, 520) for y in range(-220, 260)}
        espera = {103, 104, 1675, 1676, 1677, 1682}
        if caso == 2:                               # a carta e as cobras ja feitas; so falta a cave
            g.feitas.update({103, 104, 1682})
            espera -= {103, 104, 1682}
        for c in cs:
            c.lua("WBOT_LigarDesligar()")
        dentro, ult, passos, falas = 0.0, None, 0.0, 0
        while w.t < 900 and g.L.eval("WBOT.ligado"):
            w.passo(0.2)
            if FALA_BV and int(w.t * 5) % 50 == 0:
                print("%4d %s" % (w.t, " | ".join("%s %d %d,%d %s" % (c.nome, c.cena, c.x, c.y, c.L.eval("SIM_WIDGET('lbEstado')._texto")) for c in cs)), flush=True)
            if g.cena == 19:
                dentro += 0.2
                if ult:
                    passos += math.hypot(g.x - ult[0], g.y - ult[1]) if math.hypot(g.x - ult[0], g.y - ult[1]) < 20 else 0
                ult = (g.x, g.y)
            else:
                ult = None
        st = g.L.eval("SIM_WIDGET('lbEstado')._texto")
        for c in cs:
            ent = [q for _, q in c.entregues]
            r.checa(set(ent) == espera and len(ent) == len(espera), "%s entregou %s" % (c.nome, ent))
        r.checa(not g.L.eval("WBOT.ligado"), "terminou em %d s, %d s na cave: %s" % (w.t, dentro, st))
        r.checa(len(w.saidas_cave) == len(cs), "uma volta so na cave (%d saidas)" % len(w.saidas_cave))
        r.checa(passos <= 1500, "andou %d passos na cave" % passos)
        r.checa({t[1] for t in w.teleportes if t[2:] == (83, 82)} == {c.nome for c in cs}, "todos sairam pela Myth Stele %s" % w.teleportes[:4])
        r.checa(str(g.L.eval("WBOT_GetCfg('WBotCaveRun') or ''")) == "", "o modo foi desmarcado")
        r.checa(not any(c.morto for c in cs), "ninguem morreu")
        checa_erros(r, cs)
    finally:
        w.fechar()
    return r


FALA_BV = bool(os.environ.get("FALA_BV"))


def bv_quests_sozinho():
    return _bv_roda(0)


def bv_quests_time():
    return _bv_roda(1)


def bv_quests_metade():
    return _bv_roda(2)


def rc_guilda_todos():
    return _rc_guilda(0)


def rc_guilda_metade():
    return _rc_guilda(1)


def rc_cave_cheia_e_bosses():
    """v2.264: Full cave e bosses escolhidos na Rattan Cave: chega em todos pelo A* (pontes estreitas de 2) e sai pelo NPC."""
    r = Relatorio("Rattan Cave: Full cave e bosses escolhidos")   # (a Full cave limpa ~80 mobs sozinho, sem pocao)
    for cfg, quer in (({"WBotCaveRun": "5F"}, {351, 353, 355, 94}), ({"WBotCaveRun": "5B", "WBotBoss5": "0011"}, {355, 94}),
                      ({"WBotCaveRun": "5B", "WBotBoss5": "0100"}, {353})):
        w, mobs = _rc_mundo(266)
        try:
            c = w.add_char("Solo", x=43, y=-447, campos=CAMPOS, cfg=dict(cfg, WBotMontar="0"), hp=3000)
            c.cena, c.vel = 5, 14
            c.carregar()
            w.grade = grade_da_cave(c.L, 5)
            c.lua("WBOT_LigarDesligar()")
            ymax = -999
            while w.t < 900 and c.cena == 5:
                w.passo(0.2)
                ymax = max(ymax, c.y if c.cena == 5 else -999)
            mortos = {m.tipo for m in mobs if not m.vivo} & {351, 353, 355, 94}
            st = c.L.eval("SIM_WIDGET('lbEstado')._texto")
            nome = cfg["WBotCaveRun"] + " " + cfg.get("WBotBoss5", "")
            r.checa(mortos == quer, "%s: bosses mortos %s (esperado %s)" % (nome, sorted(mortos), sorted(quer)))
            r.checa(c.cena == 1, "%s: saiu em %d s (%.0f,%.0f %s)" % (nome, w.t, c.x, c.y, st))
            if quer == {353}:
                r.checa(ymax < -100, "%s: voltou pela entrada, sem atravessar o resto (y max %.0f)" % (nome, ymax))
            checa_erros(r, [c])
        finally:
            w.fechar()
    return r


def cave_recarga_continua():
    """v2.284 (log do Char11, 29/12 02:41): -wbotr no meio da cave com o 1o boss morto: segue para o proximo, nao volta;
    recarga com tudo feito = sai; Stop/Start tambem continua; cave nova = comeca do zero."""
    r = Relatorio("Cave run: -wbotr no meio da cave continua de onde estava")
    w, mobs = _rc_mundo(284)
    try:
        c = w.add_char("Char11", x=43, y=-447, campos=CAMPOS, cfg={"WBotCaveRun": "5B", "WBotBoss5": "1001", "WBotMontar": "0"}, hp=3000)
        c.cena, c.vel = 5, 14
        c.carregar()
        w.grade = grade_da_cave(c.L, 5)
        src = open(sim.BUNDLE, "rb").read().decode("latin-1")

        def recarrega():
            c.L.eval("function(s) SIM_CARREGAR(s, '@' .. WBOT_CFG_DIR .. 'frm_wbot.lua') end")(src)
        c.lua("WBOT_LigarDesligar()")
        maca = [m for m in mobs if m.tipo == 351][0]
        while w.t < 300 and maca.vivo:
            w.passo(0.2)
        r.checa(not maca.vivo, "1o boss morto (%d s)" % w.t)
        while w.t < 400 and c.y < maca.y + 90:
            w.passo(0.2)
        y0 = c.y
        for k, nome in enumerate(("-wbotr", "Stop/Start")):
            if k == 0:
                recarrega()
            else:
                c.lua("WBOT_LigarDesligar()")
                sim.rodar(w, 2)
                c.lua("WBOT_LigarDesligar()")
            ymin = c.y
            for _ in range(75):
                w.passo(0.2)
                ymin = min(ymin, c.y)
            r.checa(ymin > y0 - 12 and bool(c.L.eval("WBOT.ligado")), "%s: nao volta ao boss morto (y %.0f, minimo %.0f, boss %.0f)" % (nome, y0, ymin, maca.y))
            y0 = c.y
        tao = [m for m in mobs if m.tipo == 94][0]
        while w.t < 700 and tao.vivo:
            w.passo(0.2)
        r.checa(not tao.vivo, "2o boss morto (%d s)" % w.t)
        while w.t < 760 and c.cena == 5 and not c.L.eval("WBOT.caveFim ~= nil and WBOT.caveFim[5] ~= nil"):
            w.passo(0.2)
        recarrega()
        t0 = w.t
        while w.t < t0 + 60 and c.cena == 5:
            w.passo(0.2)
        r.checa(c.cena == 1, "recarga com tudo feito: sai da cave (%d s)" % (w.t - t0))
        sim.rodar(w, 2)
        r.checa(bool(c.L.eval("WBOT_ROTA_MEM == nil")), "fora da cave: esquece")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def rc_ciclo_guilda():
    """v2.264: ciclo da 475 (pegar, cave, entregar) em time; a caixa "Reputation quest too", marcada na Snake Cave, nao vale
    aqui (nao ha quest de reputacao para a Rattan Cave) e fica escondida."""
    r = Relatorio("Rattan Cave: pega e entrega no Stone of Sword; sem reputacao")
    w = _guilda_mundo(268)
    try:
        for n in w.npcs:
            if "entrada" in n:
                n["entrada"], n["x"], n["y"], n["tipo"] = (5, 43.0, -447.0), -211, -825, 404
            if "saida" in n:
                n["cena"], n["x"], n["y"], n["tipo"] = 5, 36, -454, 405
            if n["tipo"] == 4561:
                n["quests"] = [475, 476]
        w.quests[475] = dict(w.quests[476], id=475, nome="Battle in Rattan Cave", tipo=398, mob=RC_NOME[398], cena=5, dia=3)
        cs = [_guilda_char(w, "Guia", {"WBotCaveRun": "5G", "WBotGqPega": "1", "WBotGqRepu": "1"}, x=220.0, y=-480.0),
              _guilda_char(w, "SegA", {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}, x=215.0, y=-480.0)]
        w.formar_time("Guia", ["Guia", "SegA"])
        for c in cs:
            c.vel = 14
            c.lua("""WBOT_KILL["5G"].pontos = {{48, -440, m = {398}}}; WBOT_KILL["5G"].alvos = {{398, "Elite Aborigine Guard", 2}}""")
        g = cs[0]
        for k in range(2):
            w.add_mob(398, RC_NOME[398], 5, 48 + k, -440, hp=200, dano=2, agressivo=0)
        r.checa(bool(g.L.eval("WBOT_GqRepuCfg('5G') == false and WBOT_GqRepuCfg('2G') == true")), "reputacao: so na SC/HH")
        g.lua("WBOT.cvSel = 5; WBOT_CRDesenhar()")
        vis = lambda n: bool(g.L.eval("SIM_WIDGET('%s'):IsVisible() == true" % n))
        r.checa(vis("cbGqPega") and vis("cbGqRep") and not vis("cbGqRepu"), "janela: caixas da guilda sem a de reputacao")
        g.lua("WBOT.cvSel = 2; WBOT_CRDesenhar()")
        r.checa(vis("cbGqRepu"), "janela: na Snake Cave ela continua")
        for c in cs:
            c.lua("WBOT_LigarDesligar()")
        while w.t < 500 and g.L.eval("WBOT.ligado"):
            w.passo(0.2)
        sim.rodar(w, 5)
        for c in cs:
            r.checa([q for _, q in c.aceitas] == [475] and [q for _, q in c.entregues] == [475], "%s: pegou %s entregou %s (%.0f,%.0f)" % (c.nome, c.aceitas, c.entregues, c.x, c.y))
        r.checa("delivered 1" in str(g.L.eval("SIM_WIDGET('lbEstado')._texto")), "parou: %s (%d s)" % (g.L.eval("SIM_WIDGET('lbEstado')._texto"), w.t))
        checa_erros(r, cs)
    finally:
        w.fechar()
    return r


def rc_ida_a_entrada():
    """v2.264: Stone City -> entrada da Rattan Cave (-211,-825), com as estacoes e o terreno reais."""
    r = Relatorio("Rattan Cave: ida ate a entrada")
    w = sim.Mundo(269)
    try:
        c = w.add_char("Char30", x=232, y=-501, campos=CAMPOS, cfg={"WBotCaveRun": "5G", "WBotMontar": "0"})
        c.carregar()
        c.lua("WBOT_MeuNivel = function() return 40 end")
        d = c.L.eval("WBOT_DistAndando(1, 232, -501, -211, -825)")
        d = d[0] if isinstance(d, tuple) else d
        r.checa(d is not None and d < 3000, "ha caminho andando no terreno (%s)" % d)
        ps = str(c.L.eval("""(function() local t, x, y = {}, 232, -501
            WBOT.viagemTerreno = true
            for _ = 1, 5 do local p = WBOT_FollowPlano(1, x, y, 1, -211, -825, 40, {}, 0, 30)
                if p == nil then break end
                table.insert(t, p.de .. ">" .. p.para); x, y = WBOT_ESTACOES[p.para][2], WBOT_ESTACOES[p.para][3] end
            WBOT.viagemTerreno = nil
            return table.concat(t, " ") end)()"""))
        r.checa(ps == "32>13 13>54", "Stone City > Sky Village > Tiger Mountain (%s)" % ps)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def rc_ida_seguindo():
    """v2.271 (log do Char26, 22:04:54): lider ja dentro da cave; quem segue sai de Stone City (213,-499) pela estacao
    certa, medindo a distancia andando (antes: 32->75, a da Happiness Hall, e 2 min a pe)."""
    r = Relatorio("Quem segue vai a cave pela Transport Fay certa")
    for cena, nome, quer in ((5, "Rattan Cave", (32, 13)), (2, "Snake Cave", (32, 13)), (3, "Happiness Hall", (32, 75))):
        w = sim.Mundo(2711 + cena)
        try:
            a = w.add_char("Char30", x=213, y=-499, campos=CAMPOS)
            f = w.add_char("Char26", x=213, y=-499, campos=CAMPOS, cfg={"WBotFollow": "1", "WBotFollowAlvo": "1",
                                                                       "WBotFollowWaitOn": "0", "WBotMontar": "0"})
            w.formar_time("Char30", ["Char30", "Char26"])
            for k in (a, f):
                k.carregar()
                k.lua("WBOT_MeuNivel = function() return 45 end")
            a.cena, a.x, a.y = cena, 60, 40
            f.lua("""PL = {}; local g = WBOT_FollowTele
                WBOT_FollowTele = function(t, F, ...) table.insert(PL, F.tele.de .. ">" .. F.tele.para); return true end
                WBOT_LigarDesligar()""")
            sim.rodar(w, 6)
            pl = str(f.L.eval("tostring(PL[1])"))
            r.checa(pl == "%d>%d" % quer, "%s: primeira estacao %s" % (nome, pl))
            r.checa(f.L.eval("WBOT.viagemTerreno == nil"), "%s: a medida nova vale so nessa ida" % nome)
            checa_erros(r, [f])
        finally:
            w.fechar()
    return r


def rc_atalho():
    """v2.265 (usuario: da Transport Fay de Tiger Mountain ate a Rattan Cave a rota e muito longa): pelas duas pontes da
    vila, com o bloqueio real do mapa; quem segue passa por elas tambem; a volta ate a Fay idem."""
    r = Relatorio("Rattan Cave: atalho pelas pontes da vila (ida, Follow e volta)")
    aqui = os.path.dirname(os.path.abspath(__file__))
    sys.path.insert(0, os.path.join(aqui, "..", "..", "evtool"))
    import wbot_terreno
    chao = {p for p in wbot_terreno.livres(1) if -260 < p[0] < 190 and -1020 < p[1] < -770}
    velho = [(63, -959), (93, -961), (115, -970), (151, -982), (154, -908), (114, -848), (40, -822), (-12, -832),
             (-44, -861), (-49, -890), (-92, -880), (-134, -863), (-149, -855), (-162, -844), (-182, -832)]
    w = sim.Mundo(271)
    try:
        w.renascer, w.grade = 9999, chao
        w.ap_pontos = velho                 # o auto path do jogo da a volta pelo leste
        c = w.add_char("Char30", x=38, y=-969, campos=CAMPOS, cfg={"WBotCaveRun": "5G", "WBotMontar": "0"})
        f = w.add_char("Seg", x=36, y=-966, campos=CAMPOS, cfg={"WBotFollow": "1", "WBotFollowAlvo": "1",
                                                               "WBotFollowWaitOn": "0", "WBotMontar": "0"})
        w.formar_time("Char30", ["Char30", "Seg"])
        for k in (c, f):
            k.vel = 6
            k.carregar()
            k.lua("WBOT_MeuNivel = function() return 40 end")
            k.lua("WBOT_LigarDesligar()")
        # chegou agora pelo 13 -> 54: o fim do teleporte ainda nao foi visto
        c.lua("WBOT.follow = {tele = {de = 13, para = 54, ini = 0}, qDest = '1:-211:-825', ruim = {}}")
        passos, longe, leste = 0.0, 0.0, False
        ax, ay = c.x, c.y
        while w.t < 200 and math.hypot(c.x + 211, c.y + 825) > 7:
            w.passo(0.2)
            passos += math.hypot(c.x - ax, c.y - ay)
            ax, ay = c.x, c.y
            leste = leste or c.x > 60 or f.x > 60
            longe = max(longe, math.hypot(c.x - f.x, c.y - f.y))
        r.checa(math.hypot(c.x + 211, c.y + 825) <= 7, "chegou na entrada em %d s (%.0f,%.0f)" % (w.t, c.x, c.y))
        r.checa(passos < 380, "andou %.0f passos (pela volta antiga: ~650)" % passos)
        t1 = w.t
        while w.t < t1 + 12:
            w.passo(0.2)
        r.checa(not leste and f.x < 60, "ninguem foi pela volta do leste")
        d = math.hypot(c.x - f.x, c.y - f.y)
        r.checa(d < 15, "quem segue chegou junto (a %.0f; maior distancia no caminho %.0f)" % (d, longe))
        r.checa(math.hypot(c.x + 211, c.y + 825) <= 15, "no fim dos pontos nao voltou para a estacao (%.0f,%.0f)" % (c.x, c.y))
        # a volta ate a Fay, pelos mesmos pontos
        c.lua("WBOT_LigarDesligar(); WBOT.cheg = nil")
        t1 = w.t
        while w.t < t1 + 120 and math.hypot(c.x - 38, c.y + 969) > 6:
            c.lua("WBOT_Chegada(os.clock(), 5, -1)")
            w.passo(0.2)
        r.checa(math.hypot(c.x - 38, c.y + 969) <= 25, "volta: chegou na Transport Fay em %d s (%.0f,%.0f)" % (w.t - t1, c.x, c.y))
        checa_erros(r, [c, f])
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

def pocoes_no_meio_do_descanso():
    """v2.260 (log do Char6 25/12 17:08): modo Quest, descansando com 16% de vida, "Go buy now": comprou e, na volta,
    continuava "descansando" longe do ponto: o caminho era apagado e pedido de novo a cada segundo e ele quase nao saiu
    do lugar em 56 s ("Going back (150)")."""
    r = Relatorio("Pocoes: compra no meio do descanso e volta para a quest")
    w = sim.Mundo(260)
    try:
        w.add_item(357, "Healing Potion (lvl 2)", 20, contavel=True, mx=99, init=5)
        loja = w.add_npc(9600, "Apothecary", 1, 120, 0)
        loja["func"], loja["loja"] = ["shop"], [(357, 10)]
        w.add_quest_matar(31260, "Ghost", 8260, "Vampire Ghost", 1, 0, 0, 3, npc_entrega=("Hunter", 1, 0, 0))
        w.add_grupo(5, 8260, "Vampire Ghost", 1, 0, 0, raio=6, hp=100)
        c = w.add_char("Desc", x=2, y=0, hp=1000, dano=100, cfg={"WBotEco": "1", "WBotPot": "1", "WBotPotQtd": "20", "WBotMontar": "1", "WBotMonta": "Y"},
                       campos=dict(CAMPOS, ebPotQtd="20", ebRHpTecla="0", ebRHpPct="40", ebVolta="100", ebMonta="Y"))
        c.nivel = 10
        c.carregar()
        c.lua(w.lua_bolsa_dados())
        c.lua("SIM_LIGAR_USO(); WBOT_POT_ITEM_O = {[357]={'Healing Potion',5,1}}; "
              "WBOT_POT_LOJA_O = {{9600,'Apothecary',1,120,0,{357}}}; WBOT_POT_ITEM_N, WBOT_POT_LOJA_N = WBOT_POT_ITEM_O, WBOT_POT_LOJA_O")
        c.lua("local b = SIM_WIDGET('btShortcut5'); b._dados = {EV_UI_SHORTCUT_TYPE_KEY = 'EV_SHORTCUT_OBJECT_ITEM', "
              "EV_UI_SHORTCUT_CLASSID_KEY = 357, EV_UI_SHORTCUT_OBJECTID_KEY = 999}")
        c.hp = 160
        c.dar_quest(31260)
        c.lua("WBOT_QLigarDesligar(true)")
        sim.rodar(w, 6)
        r.checa(c.L.eval("WBOT.descansando == true"), "descansando com 16% de vida")
        c.lua("WBOT_PotIrClique()")
        for _ in range(120):
            sim.rodar(w, 1)
            if c.L.eval("WBOT.bolsa == nil"):
                break
        r.checa(sum(n for _t, _c, n in c.comprados) >= 20 and c.x > 105, "comprou na loja (x %.0f)" % c.x)
        sim.rodar(w, 20)
        est = str(c.L.eval("WBOT.estadoTexto"))
        r.checa("Resting" in est, "com pouca vida termina o descanso ali mesmo (%s, x %.0f)" % (est, c.x))
        c.hp = 1000
        sim.rodar(w, 60)
        r.checa(c.x < 15, "vida cheia: volta ao lugar da quest (x %.0f)" % c.x)
        checa_erros(r, [c])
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
    """v2.183 (log do Char33/time no oficial): o Enhance comecou no meio de "Taking next quest: The Test of Green Scarp",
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
        r.checa(fim is not None and bat <= 100, "%s: saiu em %s s, %d mortes, %d batidas %s %s" % (sel, fim and round(fim), len(mortes), bat, st, pos))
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
            r.checa(fez == [476, 456, 476, 456], "%s entregou as duas, 2 vezes, a da guilda sempre primeiro (%s)" % (c.nome, c.entregues))
        r.checa(voltas == 2 and all(q == [456, 476] for v in com for q in v), "entrou sempre com as duas quests (%s)" % com)
        st = str(g.L.eval("SIM_WIDGET('lbEstado')._texto"))
        r.checa(not lobo.vivo and g.L.eval("WBOT.ligado and WBOT.caveRun == nil") and math.hypot(g.x - 100, g.y + 300) < 45,
                "acabou o limite: foi ao hunt point e caca la em %d s (%.0f,%.0f) %s" % (w.t, g.x, g.y, st))
        r.checa(g.L.eval("WBOT_GetCfg('WBotCaveFeita')") == "1", "marcou a cave como feita")
        checa_erros(r, [g, a])
    finally:
        w.fechar()
    for caso in ("so reputation", "sem reputation", "as duas sem repetir"):
        w = _rep_mundo(2293)
        try:
            so = caso == "so reputation"
            c = _guilda_char(w, "Char30", {"WBotCaveRun": "2G", "WBotGqPega": "0" if so else "1", "WBotGqRepu": "0" if caso == "sem reputation" else "1"}, x=220.0, y=-480.0)
            _guilda_boas(w)
            c.lua("WBOT_LigarDesligar()")
            while w.t < 400 and c.L.eval("WBOT.ligado"):
                w.passo(0.2)
            r.checa([q for _, q in c.entregues] == {"so reputation": [456], "sem reputation": [476], "as duas sem repetir": [476, 456]}[caso], "%s: %s" % (caso, c.entregues))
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


def guilda_pega_na_mao_e_preso():
    """v2.241 (log do Char30 23/12): (1) o seguido, na mao, tem a 476 e quem segue esta no Janitor da Guild Demesne: vai ate o
    Stone of Sword pelo A* (batia na parede); (2) auto path que nao anda em Stone City: tenta outro jeito e chega."""
    r = Relatorio("Guild Demesne: pegar a quest seguindo + preso no auto path")
    w = _guilda_mundo(2410)
    try:
        g = _guilda_char(w, "Guia", {}, x=350.0, y=101.0)
        s = _guilda_char(w, "SegA", {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotFollowQuest": "1"},
                         token=False, x=339.0, y=101.0)
        g.cena = s.cena = 9
        g.dar_quest(476, feito=0, marcar=False)
        w.formar_time("Guia", ["Guia", "SegA"])
        w.grade = grade_da_cave(s.L, 9)
        s.lua("WBOT_LigarDesligar()")
        while w.t < 60 and 476 not in s.quests:
            w.passo(0.2)
        r.checa(476 in s.quests, "pegou a 476 em %d s (%.0f,%.0f, %d batidas) %s" % (w.t, s.x, s.y, w.batidas,
                s.L.eval("SIM_WIDGET('lbEstado')._texto")))
        checa_erros(r, [g, s])
    finally:
        w.fechar()
    w = sim.Mundo(2411)
    try:
        c = w.add_char("Char30", x=177, y=-516, campos=CAMPOS, cfg={"WBotMontar": "0"})
        c.carregar()
        c.lua("uiTaskActiveLocate = function() end; WBOT.ligado = true; TESTE = {1, 244, -477, 'Janitor of Guild Demesne', 4566}")
        while w.t < 60 and math.hypot(c.x - 244, c.y + 477) > 6:
            c.lua("WBOT_QIr(WBOT_Agora(), TESTE); while WBOT.fila[1] do local f = table.remove(WBOT.fila, 1); f[1]() end")
            w.passo(0.2)
        r.checa(math.hypot(c.x - 244, c.y + 477) <= 6, "auto path parado: chegou de outro jeito em %d s (%.0f,%.0f)" % (w.t, c.x, c.y))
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


def hunt_point_da_demesne():
    """v2.250 (print do Char11 24/12): a quest de guilda acaba dentro da Guild Demesne (limite do dia): sai pelo Janitor e
    vai ao hunt point; e o Start normal dado la dentro, com o ponto noutro mapa."""
    r = Relatorio("Hunt point: saindo da Guild Demesne pelo Janitor")
    for qual in ("limite do dia", "Start normal"):
        w = _guilda_mundo(2500, dia=0)
        try:
            cfg = {"WBotQPonto": "1,20,-480", "WBotQPontoOn": "1"}
            if qual == "limite do dia":
                cfg.update({"WBotCaveRun": "2G", "WBotGqPega": "1", "WBotGqRep": "1", "WBotCavePonto": "1"})
            w.mapas_sem_caminho = {(9, 1), (1, 9)}
            c = _guilda_char(w, "Guia", cfg, token=False, x=384.0, y=79.0)
            c.cena = 9
            w.grade = grade_da_cave(c.L, 9)
            if os.environ.get("SEM_CORRECAO"):
                c.lua("WBOT.huntJanitorFora = 99999")
            c.lua("WBOT_LigarDesligar()")
            saiu = None
            while w.t < 150 and not (c.cena == 1 and math.hypot(c.x - 20, c.y + 480) < 9):
                w.passo(0.2)
                if saiu is None and c.cena == 1:
                    saiu = w.t
                    w.grade = None
            r.checa(saiu is not None, "%s: saiu pelo Janitor em %s s (%d batidas)" % (qual, saiu and int(saiu), w.batidas))
            r.checa(c.cena == 1 and math.hypot(c.x - 20, c.y + 480) < 9, "%s: no hunt point em %d s (%d: %.0f,%.0f %s)" % (
                    qual, w.t, c.cena, c.x, c.y, c.L.eval("SIM_WIDGET('lbEstado')._texto")))
            r.checa(c.L.eval("WBOT.ligado") is True, "%s: bot ligado" % qual)
            checa_erros(r, [c])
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


def _arma_sim(c, pid_fixo=True):
    """arma no corpo; tirar e por de volta atualiza a posicao (o bug visual do jogo); SIM_MUDO = servidor nao responde"""
    c.lua("""EV_EQUIP_PART_MAINTRUMP = 30; EV_ITEM_TYPE_MAINTRUMP = 1; SIM_EQ = 501; SIM_BOLSA = {}; SIM_TIROU = 0; SIM_VELHO = nil
        uiItemGetCurEquipItemByPart = function(p) if p == 30 and SIM_EQ then return SIM_EQ, 4400 end; return 0 end
        uiItemUnequip = function(p) if p ~= 30 or not SIM_EQ then return end; SIM_TIROU = SIM_TIROU + 1; if SIM_MUDO then return end
            table.insert(SIM_BOLSA, {SIM_EQ + 1, 4400}); SIM_EQ = nil end
        uiItemEquipItemByPart = function(oid, p) for i, it in ipairs(SIM_BOLSA) do if it[1] == oid then
            SIM_EQ = oid; table.remove(SIM_BOLSA, i); if not SIM_PAREDE then SIM_VELHO = nil end; return end end end
        uiItemGetItemBagCount = function() return 1 end
        uiItemGetItemBagInfoByIndex = function() return 4, 10 end
        uiItemGetItemInfoByCoord = function(b, l, c) if l > 0 then return nil end; local it = SIM_BOLSA[c + 1]; if it then return it[1], it[2] end; return nil end
        local ci = uiItemGetItemClassInfoByTableIndex
        uiItemGetItemClassInfoByTableIndex = function(cid) if cid == 4400 then return {Type = 1, Icon = 'x', Name = 'Arma'} end; if ci then return ci(cid) end end
        local gp = uiWorldMap_GetSelfCurSceneInfo
        uiWorldMap_GetSelfCurSceneInfo = function() if SIM_VELHO then return SIM_VELHO[1], SIM_VELHO[2], SIM_VELHO[3] end; return gp() end""")


def destrava_posicao():
    """v2.256 (Char9 / Char1, madrugada de 25/12; usuario: "tirar um item do corpo e colocar de volta atualiza"): o client
    mostra o personagem parado e nenhum caminho sai; o bot tira e poe a arma. Parede de verdade: nao fica repetindo."""
    r = Relatorio("Personagem travado: tira e poe a arma")
    for caso in ("bug", "parede", "mudo", "parado"):
        w = sim.Mundo(2560)
        try:
            g = w.add_char("Char30", x=0 if caso == "parado" else 60, y=0, campos=CAMPOS)
            s = w.add_char("Char9", x=0, y=0, campos=CAMPOS, cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotMontar": "0", "WBotLoot": "1"})
            w.formar_time("Char30", ["Char30", "Char9"])
            for c in (g, s):
                c.carregar()
            _arma_sim(s)
            if caso != "parado":
                s.lua("SIM_VELHO = {1, 0, 0}; SIM_PAREDE = %s; SIM_MUDO = %s" % ("true" if caso == "parede" else "nil", "true" if caso == "mudo" else "nil"))
            s.lua("WBOT_LigarDesligar()")
            t = None
            for _ in range(1500 if caso != "bug" else 200):
                w.passo(0.2)
                if t is None and s.L.eval("SIM_VELHO") is None:
                    t = w.t
            n = s.L.eval("SIM_TIROU")
            log = open(s.L.eval("WBOT_CFG_DIR") + "wbot_follow_Char9.txt", encoding="latin-1").read()
            pedido = os.path.exists(s.L.eval("WBOT_CFG_DIR") + "wbot_congelado_Char9.txt")
            r.checa("unstuck error" not in log, "%s: sem erro no destravar" % caso)   # v2.270
            if caso == "bug":
                r.checa(t is not None and t < 15 and n == 1, "bug visual: arma tirada 1 vez e soltou em %s s (%s)" % (t, n))
                r.checa(s.L.eval("SIM_EQ") is not None and math.hypot(s.x - g.x, s.y - g.y) < 9, "arma de volta e ao lado do seguido (%.0f)" % s.x)
                r.checa("unstuck" in log, "log diz que soltou")
            elif caso == "parede":
                r.checa(3 <= n <= 8 and s.L.eval("SIM_EQ") is not None and not pedido, "parede: tenta cada vez mais espacado (%s em 5 min), sem reabrir" % n)
            elif caso == "mudo":
                r.checa(pedido and n >= 3, "servidor nao responde: pede para reabrir o client (%s tentativas)" % n)
            else:
                r.checa(n == 0, "parado ao lado do seguido: nao mexe na arma")
            checa_erros(r, [s])
        finally:
            w.fechar()
    # a arma volta a bolsa com outro id: a tabela Keep nao pode apagar
    w = sim.Mundo(2561)
    try:
        c = w.add_char("Char30", campos=CAMPOS, cfg={"WBotLoot": "1"})
        c.carregar()
        _arma_sim(c)
        c.lua("""WBOT_LootLigado = function() return true end; WBOT_Eq_Motivo = function() return "teste" end
            APAGOU = 0; uiItemDeleteItem = function() APAGOU = APAGOU + 1 end; WBOT_EventoRepetido = function() return false end
            WBOT.conhecidos = {}; WBOT_ItemConjunto = function() return false end; WBOT_JanelaNaoDrop = function() return nil end
            uiItemUnequip(30); WBOT.destravaAte = WBOT_Agora() + 5
            WBOT_Bloq_OnEvent(nil, "bag_item_added", {0, 0, 0, 0})""")
        r.checa(c.L.eval("APAGOU") == 0, "arma tirada pelo bot nunca e apagada")
        c.lua("WBOT.conhecidos = {}; WBOT.destravaAte = 0; WBOT_Bloq_OnEvent(nil, 'bag_item_added', {0, 0, 0, 0})")
        r.checa(c.L.eval("APAGOU") == 1, "fora disso a tabela vale como antes")
    finally:
        w.fechar()
    return r


def destrava_pausas_e_bolsa_cheia():
    """v2.266 (log do Char11, 26/12, Rattan Cave): a rota pede o caminho 16 s, desiste e espera 20 s: a pausa zerava a conta e
    ele ficou 20 min parado. Reveza as pecas; com a bolsa cheia troca com uma peca vinculada (nunca com uma livre)."""
    r = Relatorio("Personagem travado: pausas da rota, outras pecas e bolsa cheia")
    base = """EV_EQUIP_PART_MAINTRUMP = 30; EV_EQUIP_PART_SHOES = 31; EV_EQUIP_PART_GLOVE = 32; EV_ITEM_TYPE_MAINTRUMP = 1
        EV_ITEM_BINDTYPE_BINDED = 1; T_CORPO = {[30] = {501, 4400}, [31] = {601, 4500}, [32] = {701, 4600}}; T_TIROU = {}; T_USOU = {}
        T_TIPO = {[4400] = 1, [4500] = 5, [4501] = 5, [4502] = 5, [4600] = 4, [9] = 80}; T_VINC = {}; T_PROX = 9000; T_CAP = 6; T_BOLSA = {}
        T_POS = {5, 71, -229}; T_CURA = nil
        WBOT_Posicao = function() return T_POS[1], T_POS[2], T_POS[3] end
        WBOT_BolsaItens = function() local l = {} for _, v in ipairs(T_BOLSA) do table.insert(l, {oid = v[1], cid = v[2]}) end
            return l, T_CAP - table.getn(l), T_CAP end
        uiItemGetCurEquipItemByPart = function(p) local e = T_CORPO[p] if e then return e[1], e[2] end return 0 end
        uiItemGetItemClassInfoByTableIndex = function(c) return {Type = T_TIPO[c], Name = "i" .. c, Icon = "x"} end
        uiItemUpdate_GetItemBindType = function(o) return T_VINC[o] or 0 end
        uiItemUnequip = function(p) if table.getn(T_BOLSA) >= T_CAP or not T_CORPO[p] then return end
            T_PROX = T_PROX + 1; table.insert(T_TIROU, p); table.insert(T_BOLSA, {T_PROX, T_CORPO[p][2]}); T_CORPO[p] = nil end
        uiItemEquipItemByPart = function(o, p) for i, v in ipairs(T_BOLSA) do if v[1] == o then
            local velho = T_CORPO[p]; T_CORPO[p] = {o, v[2]}; table.remove(T_BOLSA, i); table.insert(T_USOU, v[2])
            if velho then table.insert(T_BOLSA, velho) end
            if T_CURA and T_CURA(p) then T_POS = {5, 135, -291} end return end end end
        WBOT_AcharItem = function(c) for _, v in ipairs(T_BOLSA) do if v[2] == c then return 1, v[1] end end return nil end
        T_MSG = {}; uiClientMsg = function(t) table.insert(T_MSG, t) end
        T_RODA = function(s) local a0 = T_AG or 100
            for k = 0, s * 5 do local a = a0 + k * 0.2; T_AG = a
                WBOT_Agora = function() return a end
                if math.mod(a - 100, 36) < 16 and math.mod(k, 10) == 0 then WBOT.mover = {quando = a, cena = 5, x = 57, y = -179} end
                WBOT_Destravar(a); WBOT_PecaGuarda(a); WBOT_ArmaGuarda(a)
                if T_POS[2] ~= 71 then return a - a0 end
            end return -1 end"""
    w = sim.Mundo(2660)
    try:
        def novo(extra=""):
            c = w.add_char("P%d" % len(w.chars), campos=CAMPOS)
            c.carregar()
            c.lua(base)
            c.lua(extra)
            return c
        # so a 4a tentativa (arma, bota, arma, luva) atualiza
        c = novo("T_CURA = function(p) return table.getn(T_TIROU) >= 4 end")
        t = c.L.eval("T_RODA(400)")
        pc = [int(v) for v in c.L.eval("T_TIROU").values()]
        r.checa(0 < t < 200, "com as pausas da rota soltou na 4a tentativa em %.0f s (antes: nunca)" % t)
        r.checa(pc[:4] == [30, 31, 30, 32], "revezou arma, bota e luva (%s)" % pc)
        c.lua("T_RODA(20)")
        r.checa(bool(c.L.eval("T_CORPO[30] and T_CORPO[31] and T_CORPO[32] and table.getn(T_BOLSA) == 0")), "tudo de volta no corpo")
        # duas armas iguais: volta a que estava no corpo
        c = novo("T_BOLSA = {{777, 4400}}; T_CURA = function() return table.getn(T_TIROU) >= 1 end")
        c.lua("T_RODA(60)")
        r.checa(int(c.L.eval("T_CORPO[30][1]")) != 777, "com outra arma igual na bolsa, volta a que estava no corpo")
        # bolsa cheia: bota livre (4501) nao; vinculada (4502) sim, e a original volta
        c = novo("T_CAP = 3; T_BOLSA = {{801, 4501}, {802, 9}, {803, 4502}}; T_VINC[803] = 1; T_CURA = function(p) return true end")
        t = c.L.eval("T_RODA(120)")
        c.lua("T_POS = {5, 135, -291}; for k = 1, 60 do T_AG = T_AG + 0.2; local a = T_AG; WBOT_Agora = function() return a end; WBOT_Destravar(a); WBOT_PecaGuarda(a) end")
        us = [int(v) for v in c.L.eval("T_USOU").values()]
        r.checa(t > 0 and 4501 not in us and us[:1] == [4502], "bolsa cheia: trocou pela bota vinculada em %.0f s, nunca pela livre (%s)" % (t, us))
        r.checa(int(c.L.eval("T_CORPO[31][2]")) == 4500, "a bota original voltou")
        # bolsa cheia sem nada vinculado: avisa
        c = novo("T_CAP = 1; T_BOLSA = {{801, 4501}}")
        c.lua("T_RODA(120)")
        r.checa(any("bag is full" in str(v) for v in c.L.eval("T_MSG").values()) and len(c.L.eval("T_USOU")) == 0, "sem peca vinculada: avisa e nao mexe")
        # -wbotr no meio: a peca volta
        c = novo("T_CORPO[31] = nil; T_BOLSA = {{950, 4500}}; WBOT_SetCfg('WBotPeca', 'SHOES:4500'); WBOT.pecaLida = nil; WBOT.peca = nil")
        c.lua("for k = 1, 20 do local a = 100 + k; WBOT_Agora = function() return a end; WBOT_PecaGuarda(a) end")
        r.checa(bool(c.L.eval("T_CORPO[31] ~= nil and WBOT_GetCfg('WBotPeca') == ''")), "recarregou com a bota fora: ela volta")
        # reserva de 1 espaco dentro da cave
        c = novo("""T_CAP = 3; T_BOLSA = {{801, 4501}, {802, 9}}; WBOT_FollowEhCave = function(s) return s == 5 end
            uiItemGetBagItemInfoByObjectId = function(o) return {Count = o == 802 and 7 or 1} end
            uiLootBody_GetBodyItemInfo = function(b, d) return "x", ({"Bronze Ring", "i9", "Blade Ranger's Letter"})[d] end
            WBOT_QLista = function() return {{77, "Q"}} end; uiTaskGetTaskInfo = function() return {Detail = {request = "Get Blade Ranger's Letter 0/3", target = ""}} end""")
        r.checa(c.L.eval("WBOT_LootReserva(100, 1, 1)") is True, "na cave com 1 espaco: item novo fica no chao")
        r.checa(c.L.eval("WBOT_LootReserva(100, 1, 2)") is False and c.L.eval("WBOT_LootReserva(100, 1, 3)") is False, "mas pega o que junta na pilha e o item de quest")
        c.lua("T_POS = {1, 0, 0}")
        r.checa(c.L.eval("WBOT_LootReserva(100, 1, 1)") is False, "fora da cave pega tudo")
    finally:
        w.fechar()
    return r


def guilda_para_no_limite_do_lider():
    """v2.266 (Char30 11:02 e Char11 12:42, 26/12): o lider bateu o limite do dia e continuou fazendo a cave porque o time ainda
    conseguia pegar a quest."""
    r = Relatorio("Quest de guilda: para quando o lider bate o limite")
    w = _guilda_mundo(2661, dia=2)
    try:
        g = _guilda_char(w, "Guia", {"WBotCaveRun": "2G", "WBotGqPega": "1", "WBotGqRep": "1"}, x=220.0, y=-480.0)
        a = _guilda_char(w, "SegA", {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}, x=215.0, y=-480.0)
        w.formar_time("Guia", ["Guia", "SegA"])
        g.entregues.append((0, 476))                 # ja entregou uma hoje: so falta 1 para ele, 2 para o SegA
        _guilda_boas(w)
        for c in (g, a):
            c.lua("WBOT_LigarDesligar()")
        ant, entradas = 1, 0
        while w.t < 700 and g.L.eval("WBOT.ligado"):
            w.passo(0.2)
            if g.cena == 2 and ant != 2:
                entradas += 1
                _guilda_boas(w)
            ant = g.cena
        st = str(g.L.eval("SIM_WIDGET('lbEstado')._texto"))
        r.checa(entradas == 1, "1 volta so (%d)" % entradas)
        r.checa(not g.L.eval("WBOT.ligado") and "limit" in st, "parou em %d s: %s" % (w.t, st))
        dia = lambda c: str(c.L.eval("WBOT_DiaTexto(WBOT_CfgNome())"))
        r.checa(dia(g) == "SC 1/3 closed" and dia(a) == "SC 1/3", "contador do dia: lider %s, seguidor %s" % (dia(g), dia(a)))
        r.checa(str(g.L.eval("WBOT_DiaTexto('SegA')")) == "SC 1/3", "o lider ve o contador do seguidor")
        r.checa((g.L.eval("WBOT_GetCfg('WBotCaveRun')") or "") == "" and g.L.eval("WBOT_GetCfg('WBotGqPega')") == "1",
                "o modo da cave foi desmarcado; as caixas da guilda ficam")
        checa_erros(r, (g, a))
    finally:
        w.fechar()
    return r


def guilda_membro_sem_guilda():
    """v2.275 (Char21, 28/12): membro sem guilda nao entra na Guild Demesne: o lider nao espera por ele la, ele espera do lado
    de fora e vai a cave com o time."""
    r = Relatorio("Quest de guilda: membro sem guilda nao segura o time")
    for caso in ("seguidor", "lider"):
        w = _guilda_mundo(2750, dia=2)
        try:
            g = _guilda_char(w, "Guia", {"WBotCaveRun": "2G", "WBotGqPega": "1", "WBotGqRep": "1"}, x=220.0, y=-480.0)
            a = _guilda_char(w, "SegA", {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}, x=215.0, y=-480.0)
            s = _guilda_char(w, "SemG", {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}, x=212.0, y=-480.0)
            w.formar_time("Guia", ["Guia", "SegA", "SemG"])
            (s if caso == "seguidor" else g).sem_guilda = True
            _guilda_boas(w)
            for c in (g, a, s):
                c.lua("WBOT_LigarDesligar()")
            ant, ent, junto, na9 = 1, [], 0, None
            dentro = []
            while w.t < 900 and g.L.eval("WBOT.ligado"):
                w.passo(0.2)
                if g.cena == 9 and ant != 9:
                    na9 = w.t
                if g.cena != 9 and ant == 9 and na9 is not None:
                    dentro.append(round(w.t - na9))
                if g.cena == 2 and ant != 2:
                    ent.append(round(w.t))
                    _guilda_boas(w)
                if s.cena == 2 and g.cena == 2:
                    junto = max(junto, len(ent))
                ant = g.cena
            st = str(g.L.eval("SIM_WIDGET('lbEstado')._texto"))
            if caso == "lider":
                r.checa(not g.L.eval("WBOT.ligado") and "no guild" in st and w.t < 120, "lider sem guilda: para e diz por que (%ds, %s)" % (w.t, st))
                checa_erros(r, (g, a, s))
                continue
            r.checa(len(ent) == 2 and len(g.entregues) == 2 and len(a.entregues) == 2, "2 voltas, os dois com guilda entregaram as 2 (%s %s %s)" % (ent, g.entregues, a.entregues))
            r.checa(dentro and max(dentro) < 70, "nao esperou na Demesne pelo que nao entra (%s s la dentro)" % dentro)
            r.checa(junto == 2, "o sem guilda foi a cave nas 2 voltas (%d)" % junto)
            r.checa(len(s.entregues) == 0, "e nao fez a quest")
            checa_erros(r, (g, a, s))
        finally:
            w.fechar()
    return r


def guilda_forte_ajuda():
    """v2.268 (usuario): personagem forte que ja fez as 3 do dia ajuda o time, como lider (caixa "Help team without quest": repete
    ate o time acabar) ou como seguidor (nao segura ninguem)."""
    r = Relatorio("Quest de guilda: personagem que ja fez as 3 ajuda o time")
    for caso in ("lider", "seguidor", "lider sem a caixa"):
        w = _guilda_mundo(2680, dia=2)
        try:
            g = _guilda_char(w, "Guia", {"WBotCaveRun": "2G", "WBotGqPega": "1", "WBotGqRep": "1", "WBotGqAjuda": "1" if caso == "lider" else "0"}, x=220.0, y=-480.0)
            a = _guilda_char(w, "SegA", {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"}, x=215.0, y=-480.0)
            w.formar_time("Guia", ["Guia", "SegA"])
            forte, outro = (g, a) if caso != "seguidor" else (a, g)
            forte.entregues += [(0, 476), (0, 476)]
            _guilda_boas(w)
            for c in (g, a):
                c.lua("WBOT_LigarDesligar()")
            ant, entradas, junto = 1, 0, 0
            while w.t < 900 and g.L.eval("WBOT.ligado"):
                w.passo(0.2)
                if g.cena == 2 and ant != 2:
                    entradas += 1
                    _guilda_boas(w)
                if a.cena == 2 and g.cena == 2:
                    junto = max(junto, entradas)
                ant = g.cena
            st = str(g.L.eval("SIM_WIDGET('lbEstado')._texto"))
            if caso == "lider sem a caixa":
                r.checa(entradas == 0 and not g.L.eval("WBOT.ligado"), "sem a caixa: nao faz a cave sem a quest (%s)" % st)
                checa_erros(r, (g, a))
                continue
            r.checa(entradas == 2 and len(outro.entregues) == 2, "%s forte: 2 voltas e o outro entregou as 2 (%d, %s)" % (caso, entradas, outro.entregues))
            r.checa(junto == 2 and len(forte.entregues) == 2, "%s forte: foi junto nas 2 voltas" % caso)
            r.checa(not g.L.eval("WBOT.ligado") and "limit" in st, "%s forte: parou quando ninguem mais pega, em %d s" % (caso, w.t))
            checa_erros(r, (g, a))
        finally:
            w.fechar()
    return r


def contador_do_dia():
    """v2.267 (pedido do usuario): marcador diario de quests de guilda em cada personagem; volta a 0 as 00:00 do servidor."""
    r = Relatorio("Contador diario das quests de guilda")
    w = sim.Mundo(2670)
    try:
        c = w.add_char("SegA", campos=CAMPOS, cfg={"WBotCaveRun": "5G"})
        c.carregar()
        c.lua("""T_D = 26; T_H = 23; T_A = nil; T_P = false; uiGetServerTime = function() return 1 end
            uiFormatTime = function() return 2026, 12, T_D, T_H, 59, 0, 0, 6 end
            WBOT_QEstaAceita = function(q) return T_A == q end; uiTaskCanFinishTask = function() return T_P end
            T_T = 500; T_R = function(s) for k = 1, s do T_T = T_T + 1; WBOT_DiaTick(T_T, "SegA") end end
            T_E = function(q) T_A = q; T_P = false; T_R(2); T_P = true; T_R(2); T_A = nil; T_R(6) end""")
        tx = lambda: str(c.L.eval("WBOT_DiaTexto('SegA')"))
        c.lua("T_R(3)")
        r.checa(tx() == "", "comeca vazio")
        c.lua("T_E(475); T_E(476)")
        r.checa(tx() == "RC 1/3 SC 1/3", "conta por cave (%s)" % tx())
        c.lua("T_A = 475; T_P = false; T_R(2); T_A = nil; T_R(6)")
        r.checa(tx() == "RC 1/3 SC 1/3", "largar a quest incompleta nao conta")
        c.lua("T_A = 475; T_P = true; T_R(2); T_A = nil; T_R(1); T_A = 475; T_R(3)")
        r.checa(tx() == "RC 1/3 SC 1/3", "lista vazia por 1 s (carregando) nao conta")
        c.lua("T_A = nil; T_R(6)")
        r.checa(c.L.eval("WBOT_GetCfg('WBotCaveRun')") == "5G", "2/3: o modo continua marcado")
        c.lua("T_E(475)")
        r.checa(tx() == "RC 3/3 SC 1/3" and (c.L.eval("WBOT_GetCfg('WBotCaveRun')") or "") == "", "3/3: desmarcou o modo tambem em quem so segue (%s)" % tx())
        c.lua("WBOT.dia = nil; T_R(2)")
        r.checa(tx() == "RC 3/3 SC 1/3", "-wbotr nao perde a conta")
        c.lua("WBOT_TimeDesenhar()")
        r.checa("[RC 3/3 SC 1/3]" in str(c.L.eval("SIM_WIDGET('lbTm2')._texto")), "aparece na aba Team (%s)" % c.L.eval("SIM_WIDGET('lbTm2')._texto"))
        c.lua("T_A = 477; T_P = true; T_R(2); T_P = false; T_R(3); T_A = nil; T_R(6)")
        r.checa(tx() == "RC 3/3 SC 1/3 HH 1/6", "entregou e pegou a proxima na mesma hora: conta (%s)" % tx())
        c.lua("T_D = 27; T_H = 0; T_R(2)")
        r.checa(tx() == "", "00:00 do servidor: zerou")
        c.lua("T_E(475); T_E(475); T_E(475); T_A = 475; T_P = false; T_R(2)")
        r.checa(tx() == "RC 0/3", "a pedra ofereceu com 3/3: o contador se corrige (%s)" % tx())
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def cave_lider_espera_time_depois_de_morrer():
    """v2.256 (Char40, madrugada de 25/12: morreu 5 vezes, uma a cada ~4 min, voltando sozinho ao boss): o lider espera o
    time onde nasceu; com o time ainda em luta, volta para ajudar."""
    r = Relatorio("Cave: lider que morre espera o time")
    for luta in (False, True):
        w = sim.Mundo(2562)
        try:
            w.renascer, w.escala_mob = 9999, 22
            g = w.add_char("Char30", x=397, y=165, campos=CAMPOS, cfg={"WBotCaveRun": "3B", "WBotBoss3": "00100", "WBotMontar": "0", "WBotRev": "1"}, hp=6000)
            fol = {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0", "WBotMontar": "0"}
            s = w.add_char("Char23", x=399, y=167, campos=CAMPOS, cfg=fol, hp=9000)
            cs = (g, s)
            w.formar_time("Char30", ["Char30", "Char23"])
            boss = w.add_mob(280, "Callet Head Young", 3, 397, 149, hp=2500, dano=4, agressivo=0)
            for c in cs:
                c.cena, c.vel = 3, 6
                c.carregar()
            w.grade = grade_da_cave(g.L, 3)
            for c in cs:
                c.lua("WBOT_LigarDesligar()")
            sim.rodar(w, 4)
            if luta:
                m = w.add_mob(272, "Elite Callet ", 3, s.x + 1, s.y, hp=60000, dano=3, agressivo=9)
                m.aggro = "Char23"
                sim.rodar(w, 3)
            else:
                s.vel = 0.001                   # travado longe
            g.morto, g.hp = True, 0
            sim.rodar(w, 1)
            g.morto, g.hp, g.x, g.y, g.destino = False, g.maxhp, 110, 46, None
            sim.rodar(w, 40)
            st = str(g.L.eval("SIM_WIDGET('lbEstado')._texto"))
            d = math.hypot(g.x - 110, g.y - 46)
            if luta:
                r.checa(d > 25, "time em luta: voltou para ajudar (andou %.0f) %s" % (d, st))
                t0 = w.t
                while w.t < t0 + 120 and math.hypot(g.x - s.x, g.y - s.y) > 15:
                    w.passo(0.2)
                r.checa(math.hypot(g.x - s.x, g.y - s.y) <= 15, "os dois juntos de novo (%.0f s)" % (w.t - t0))
            else:
                r.checa(d < 6 and "waiting the team" in st, "espera o time onde nasceu (andou %.0f) %s" % (d, st))
                sim.rodar(w, 200)
                r.checa(math.hypot(g.x - 110, g.y - 46) < 6 and boss.hp == boss.maxhp, "4 min depois ainda espera, nao foi sozinho")
                s.vel = 9
                t0 = w.t
                while w.t < t0 + 200 and boss.vivo:
                    w.passo(0.2)
                r.checa(not boss.vivo and boss.dano_de.get("Char23", 0) > 0, "o time chegou: foram juntos e mataram o boss (%.0f s) %s" % (
                    w.t - t0, g.L.eval("SIM_WIDGET('lbEstado')._texto")))
            checa_erros(r, cs)
        finally:
            w.fechar()
    return r


def lider_reset_team():
    """v2.257 (pedido do usuario): "Reset team" no painel All, so para o lider: todos saem, sao convidados de novo e Free."""
    r = Relatorio("Painel All: comandos do lider (Reset team)")
    w = sim.Mundo(2570)
    try:
        g = w.add_char("Guia", x=0, campos=CAMPOS)
        a = w.add_char("Ana", x=3, campos=CAMPOS, cfg={"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "0"})
        b = w.add_char("Beto", x=5, campos=CAMPOS)
        cs = [g, a, b]
        w.formar_time("Guia", ["Guia", "Ana", "Beto"])
        for c in cs:
            c.carregar()
        g.lua("""SIM_EV = {}; local e0 = uiSendTestEvent; uiSendTestEvent = function(e) table.insert(SIM_EV, e); return e0(e) end""")
        a.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 3)
        vis = lambda c, k: bool(c.L.eval("(function() WBOT_TmDesenhar(0, SIM_WIDGET('frmWBotTm0'), true); return SIM_WIDGET('btTm0_%d'):getVisible() end)()" % k))
        g.lua("WBOT.tmLider = WBOT_SouLider()")
        a.lua("WBOT.tmLider = WBOT_SouLider()")
        r.checa([vis(g, k) for k in (10, 11, 12, 13, 14, 15)] == [True, True, False, True, True, True], "lider ve Reset team / Free / Dice / Lead")
        r.checa([vis(a, k) for k in (10, 11, 13, 14, 15)] == [True, False, False, False, False], "membro nao ve")
        a.lua("uiClientMsg = function(t) SIM_MSG = t end; WBOT_TmClique(0, 11)")
        r.checa("only the team leader" in str(a.L.eval("SIM_MSG")) and a.L.eval("WBOT.reset == nil"), "membro nao consegue mandar")
        b.cena = 2
        sim.rodar(w, 2)
        g.lua("uiClientMsg = function(t) SIM_MSG = t end; WBOT_TmClique(0, 11)")
        r.checa("inside a cave" in str(g.L.eval("SIM_MSG")) and g.L.eval("WBOT.reset == nil"), "com alguem em cave: nao faz (%s)" % g.L.eval("SIM_MSG"))
        b.cena = 1
        sim.rodar(w, 2)
        g.lua("SIM_EV = {}; WBOT_TmClique(0, 11)")
        t0, saiu = w.t, set()
        while w.t < t0 + 60 and not (len(saiu) == 3 and g.L.eval("WBOT.reset == nil")):
            w.passo(0.2)
            for c in cs:
                if not c.L.eval("WBOT_ResetTime().tem"):
                    saiu.add(c.nome)
        ns = g.L.eval("table.concat(WBOT_ResetTime().nomes, ',')")
        ev = [e for e in g.L.globals().SIM_EV.values() if str(e).startswith("WBOTF")]
        r.checa(len(saiu) == 3, "todos sairam do time %s" % sorted(saiu))
        r.checa(ns == "Ana,Beto" and g.L.eval("WBOT_SouLider()"), "time refeito na mesma ordem, com o mesmo lider (%s) em %.0f s" % (ns, w.t - t0))
        r.checa(ev == ["WBOTF1"], "pick mode Free %s" % ev)
        sim.rodar(w, 5)
        r.checa(all(c.L.eval("WBOT.reset == nil") for c in cs), "ninguem ficou preso no reset")
        r.checa(bool(a.L.eval("WBOT.ligado")) and not b.L.eval("WBOT.ligado"), "bot de cada um como estava")
        g.x = 60
        sim.rodar(w, 14)
        r.checa(math.hypot(a.x - g.x, a.y - g.y) < 10, "quem seguia continua seguindo (%.0f)" % a.x)
        g.lua("SIM_EV = {}; WBOT_TmClique(0, 14)")
        r.checa("WBOTF2" in list(g.L.globals().SIM_EV.values()), "Dice")
        checa_erros(r, cs)
    finally:
        w.fechar()
    return r


def _mt_entrar(c):
    """entra no jogo: client novo (Lua novo, mesmos arquivos), sem time a nao ser que o jogo o tenha mantido"""
    c.desligado = c.fora = False
    c.armado = 0
    c.carregar()
    c.lua("SIM_EV = {}; local e0 = uiSendTestEvent; uiSendTestEvent = function(e) table.insert(SIM_EV, e); return e0(e) end")


def _mt_sair(w, c, tira=True):
    """client fechado; tira = o jogo o tira do time (quem sobra sozinho fica sem time)"""
    c.desligado = c.fora = True
    if tira and c.time:
        resto = [n for n in c.time if n != c.nome]
        lid = c.lider if c.lider != c.nome else resto[0]
        c.time = c.lider = None
        for n in resto:
            w.chars[n].time, w.chars[n].lider = (resto, lid) if len(resto) > 1 else (None, None)


def _mt_mundo(semente, nomes=("Char30", "Ana", "Beto"), cfg=None):
    w = sim.Mundo(semente)
    cs = [w.add_char(n, x=3 * i, campos=CAMPOS, cfg=dict(cfg or {})) for i, n in enumerate(nomes)]
    for c in cs:
        _mt_entrar(c)
    w.formar_time(nomes[0], list(nomes))
    sim.rodar(w, 45)
    return w, cs


def _mt_free(c):
    return [e for e in c.L.globals().SIM_EV.values() if str(e).startswith("WBOTF")]


def memoria_time_login():
    """v2.283 (pedido do usuario): todos fecham o jogo e entram de novo em horas diferentes: cada um so e chamado depois de
    30 s online, o lider guardado chama e poe Free. Fechar um a um nao encolhe a memoria."""
    r = Relatorio("Memoria de time: todos entram de novo")
    w, (l, a, b) = _mt_mundo(2830)
    try:
        r.checa("Char30;" in str(l.lua("return WBOT_GetCfg('WBotTMem_')")) and "Ana" in str(b.lua("return WBOT_GetCfg('WBotTMem_')")),
                "time guardado (%s)" % b.lua("return WBOT_GetCfg('WBotTMem_')"))
        for c in (l, a, b):                    # o lider fecha primeiro; 40 s entre um e outro
            _mt_sair(w, c)
            sim.rodar(w, 40)
        r.checa(not w.convites, "ninguem foi chamado ao fechar (%s)" % w.convites)
        t0 = w.t
        _mt_entrar(a)
        sim.rodar(w, 50)
        r.checa(a.time is None and not w.convites, "membro sozinho espera o lider")
        _mt_entrar(l)
        tl = w.t
        sim.rodar(w, 15)
        _mt_entrar(b)
        tb = w.t
        sim.rodar(w, 60)
        ca = [t for t, _, n in w.convites if n == "Ana"]
        cb = [t for t, _, n in w.convites if n == "Beto"]
        r.checa(ca and ca[0] - tl >= 30 and set(q for _, q, _ in w.convites) == {"Char30"}, "Ana chamada pelo Char30 %.0f s depois de ele entrar" % (ca[0] - tl if ca else -1))
        r.checa(cb and 30 <= cb[0] - tb <= 45, "Beto chamado %.0f s depois de entrar" % (cb[0] - tb if cb else -1))
        r.checa(l.time and sorted(l.time) == ["Char30", "Ana", "Beto"] and l.lider == "Char30", "time de volta (%s, lider %s)" % (l.time, l.lider))
        r.checa(_mt_free(l) and set(_mt_free(l)) == {"WBOTF1"} and not _mt_free(a), "lider pos o Pick Mode em Free (%s)" % _mt_free(l))
        n = len(w.convites)
        r.checa(n <= 3, "sem convite a mais (%d)" % n)
        checa_erros(r, [l, a, b])
    finally:
        w.fechar()
    # caixa desmarcada em um: esse fica de fora
    w, (l, a, b) = _mt_mundo(2831)
    try:
        b.lua("WBOT_SetCfg('WBotTMemOn', '0')")
        for c in (l, a, b):
            _mt_sair(w, c)
        for c in (l, a, b):
            _mt_entrar(c)
        sim.rodar(w, 70)
        r.checa(l.time and sorted(l.time) == ["Char30", "Ana"] and b.time is None, "caixa desmarcada: Beto fica de fora (%s)" % l.time)
        checa_erros(r, [l, a, b])
    finally:
        w.fechar()
    return r


def memoria_time_outro_time():
    """v2.283: quem volta e e chamado por outra pessoa nos 30 s, ou ja estava noutro time, fica la; o lider noutro time nao
    chama ninguem."""
    r = Relatorio("Memoria de time: outro time tem preferencia")
    w, (l, a, b) = _mt_mundo(2832)
    try:
        x = w.add_char("Amigo", x=9, campos=CAMPOS)
        x.carregar()
        x.desligado = True                     # outra pessoa: sem o WBOT nesta pasta
        _mt_sair(w, a)
        sim.rodar(w, 8)
        _mt_entrar(a)
        sim.rodar(w, 12)
        w.formar_time("Amigo", ["Amigo", "Ana"])      # aceitou na mao dentro dos 30 s
        sim.rodar(w, 90)
        r.checa(a.time == ["Amigo", "Ana"] and not [c for c in w.convites if c[2] == "Ana"], "Ana fica no time do Amigo, sem convite (%s)" % w.convites)
        r.checa(";" in str(a.lua("return WBOT_GetCfg('WBotTMem_')")) and "Beto" in str(a.lua("return WBOT_GetCfg('WBotTMem_')")), "a memoria dela continua a do time antigo")
        checa_erros(r, [l, a, b])
    finally:
        w.fechar()
    w, (l, a, b) = _mt_mundo(2833)
    try:
        x = w.add_char("Amigo", x=9, campos=CAMPOS)
        x.carregar()
        x.desligado = True
        for c in (l, a, b):
            _mt_sair(w, c)
        for c in (l, a, b):
            _mt_entrar(c)
        w.formar_time("Char30", ["Char30", "Amigo"])        # o lider ja entrou noutro time (e e o capitao dele)
        sim.rodar(w, 90)
        r.checa(l.time == ["Char30", "Amigo"] and not w.convites, "lider noutro time: nao chama ninguem (%s)" % w.convites)
        checa_erros(r, [l, a, b])
    finally:
        w.fechar()
    return r


def memoria_time_saiu_e_caiu():
    """v2.283: saiu do time na mao = nao e chamado ate entrar de novo no jogo; caiu e o jogo tirou do time = 30 s depois de
    voltar o capitao chama (mesmo que o -wbotr tenha recarregado o bot dele no meio)."""
    r = Relatorio("Memoria de time: saiu na mao e caiu")
    w, (l, a, b) = _mt_mundo(2834, cfg={"WBotFollowWaitOn": "0"})
    try:
        a.lua("uiSendTestEvent('WBOTL')")
        sim.rodar(w, 60)
        r.checa(a.time is None and not w.convites, "saiu na mao: ninguem chama (%s)" % w.convites)
        r.checa(a.L.eval("WBOT_TMEM.saiu") is True, "marcado como saida do jogador")
        a.lua("WBOT.tmemCarga = nil")                 # como o -wbotr: WBOT novo, WBOT_TMEM fica
        sim.rodar(w, 60)
        r.checa(a.time is None and not w.convites, "recarregar o bot nao conta como entrar no jogo")
        _mt_sair(w, b)                                # sobra o lider sozinho
        sim.rodar(w, 40)
        r.checa(l.L.eval("WBOT_TMEM.saiu") is not True, "lider que ficou sozinho nao conta como saida")
        t0 = w.t
        _mt_entrar(b)
        sim.rodar(w, 50)
        cb = [t for t, q, n in w.convites if n == "Beto"]
        r.checa(cb and cb[0] - t0 >= 30 and b.time and l.lider == "Char30", "Beto caiu e voltou: chamado %.0f s depois (%s)" % (cb[0] - t0 if cb else -1, b.time))
        r.checa(a.time is None, "Ana continua fora")
        checa_erros(r, [l, a, b])
    finally:
        w.fechar()
    return r


import cen_fila  # noqa: E402
import cen_painel  # noqa: E402


def cartao_no_jogo():
    """v2.258: o WBOT grava no jogo o cartao do personagem (itens, lugar, time) e a tela da fila consegue ler."""
    r = Relatorio("Cartao do personagem gravado no jogo")
    w = sim.Mundo(2581)
    try:
        a = w.add_char("Lider", x=10, y=-20, campos=CAMPOS)
        b = w.add_char("Fada", x=0, y=3, classe="EV_PARTY_BH", campos=CAMPOS)
        w.formar_time("Lider", ["Lider", "Fada"])
        for c in (a, b):
            c.carregar()
        a.lua(r"""
        WLOGIN_MUNDO_ATUAL = "Ruby Lotus (NEW)"
        EQ = {}
        for i, n in ipairs({"CLOTHING", "SASH", "MAINTRUMP", "SHOES"}) do
          _G["EV_EQUIP_PART_" .. n] = i; EQ[i] = {100 + i, 500 + i}
        end
        EV_EQUIP_MODE_LOAD_SKIN, EV_EQUIP_MODE_LINK = 1, 2
        function uiItemGetCurEquipItemByPart(p) if EQ[p] then return EQ[p][1], EQ[p][2] end return 0, 0 end
        function uiItemGetItemClassInfoByTableIndex(c) return {Name = "Item " .. c, Icon = "ic_" .. c, Type = 1} end
        function uiItemGetEquipedItemHintByPart(p) return "dica\t1\nlinha\\2" end
        function uiItemGetCurModel() return 77 end
        function uiItemGetCurAppearance() return "cab", 5 end
        function uiItemGetCurEquipModelByPart(p) return {"m" .. p} end
        function uiItemGetEquipParamByPart(p) if p == 3 then return 2, {Slot = {"R_hand"}} end return 1, {} end
        """)
        sim.rodar(w, 12)
        arq = os.path.join(w.dir, "wbot_card_Ruby_Lotus__NEW__Lider.txt")
        r.checa(os.path.exists(arq), "arquivo gravado (%s)" % [f for f in os.listdir(w.dir) if "card" in f])
        t = open(arq, encoding="latin-1").read()
        r.info("%d bytes" % len(t))
        L, _ = cen_fila._tela(w.dir.replace(os.sep, "/") + "/")
        L.execute("D = WCARTAO_Ler('wbot_card_Ruby_Lotus__NEW__Lider.txt')")
        r.checa(L.eval("D ~= nil and D.nome") == "Lider" and L.eval("D.mundo") == "Ruby Lotus (NEW)", "a tela da fila le")
        r.checa(L.eval("D.itens[0].nome") == "Item 501" and L.eval("D.itens[5].icone") == "ic_503" and L.eval("D.itens[2]") is None,
                "itens nas posicoes da janela I")
        r.checa(L.eval("D.itens[0].dica") == "dica\t1\nlinha\\2", "a dica volta igual")
        r.checa(L.eval("table.getn(D.time)") == 1 and L.eval("D.time[1].nome") == "Fada", "time: so os outros")
        r.checa(L.eval("table.getn(D.m3d)") == 20 and "LinkModel\tsm3\tsSELF_SUB_MODEL31\tsR_hand" in t, "chamadas do boneco 3D")
        r.checa(L.eval("D.lugar.y") == -20 or abs(L.eval("D.lugar.y") + 20) < 60, "lugar gravado")
        # time desfeito: o ultimo continua, tambem depois de recarregar o WBOT
        w.formar_time("Lider", ["Lider"])
        a.lua("function uiTeamGetMemberInfo() return nil end; EQ[4] = nil; WBOT.cartao = nil")
        sim.rodar(w, 12)
        t = open(arq, encoding="latin-1").read()
        r.checa("membro\tFada" in t and "item\t8" not in t, "item tirado some; o ultimo time fica")
        r.checa("\navisos\t" in t and L.eval("D.av == nil or type(D.av.livres) == 'number'"), "linha de avisos do painel (%s)" % [x for x in t.split("\n") if x.startswith("avisos")])
        # sem arma (encantando) nao grava
        a.lua("WBOT.enc = WBOT.enc or {}; WBOT.enc.rodando = true; EQ[3] = nil; WBOT_CartaoTick(WBOT.relogio + 100)")
        r.checa("item\t5" in open(arq, encoding="latin-1").read(), "encantando: o cartao continua com a arma")
        a.lua("WBOT.enc.rodando = false")
        checa_erros(r, [a, b])
    finally:
        w.fechar()
    return r


def destrava_montando():
    """v2.271 (log do Char26, 27/12, Stone City): montaria de 5 s: parado montando o bot achava que travou, tirava a arma
    (cancelava a montaria), a vida caia e os outros vinham "defender", desmontando: 1 min sem sair do lugar."""
    r = Relatorio("Montar e tirar peca nao confundem o bot")
    w = sim.Mundo(2710)
    try:
        c = w.add_char("Char26", campos=CAMPOS)
        c.carregar()
        _arma_sim(c)
        c.lua("""T_POS = {1, 200, -500}; WBOT_Posicao = function() return T_POS[1], T_POS[2], T_POS[3] end
          WBOT_BolsaCheia = function() return false end
          function PEDE(t) WBOT.mover = {cena = 1, x = 260, y = -500, quando = t} end
          function RODA(de, ate, f) for i = de * 5, ate * 5 do local t = i / 5; if f then f(t) end
            if math.mod(i, 5) == 0 then PEDE(t) end WBOT_Destravar(t) end end
          SIM_TIROU = 0; WBOT.destr = nil; RODA(1000, 1010, function(t) WBOT.montandoAte = 1012 end)""")
        r.checa(c.L.eval("SIM_TIROU") == 0, "montando 10 s: nao mexe na arma")
        c.lua("WBOT.montandoAte = 0; WBOT.destr = nil; WBOT.loot = {id = 1}; RODA(1100, 1110)")
        r.checa(c.L.eval("SIM_TIROU") == 0, "abrindo corpo: nao mexe na arma")
        c.lua("WBOT.loot = nil; WBOT.destr = nil; RODA(1200, 1208)")
        r.checa(c.L.eval("SIM_TIROU") == 1, "travado de verdade: tira a arma")
        # vida menor porque a peca saiu nao e pancada
        c.lua("""WBOT.peca = nil; WBOT.pecaHpAte = 0; HP, HPM = 3000, 3000
          local gi = uiGetMyInfo; uiGetMyInfo = function(k) if k == "Hp" then return HP, HPM end return gi(k) end
          local function g(t) WBOT.followGravaProx = 0; WBOT_FollowGravar(t); return (WBOT.gravaHitT or -1) == t end
          WBOT.gravaHitT = nil; g(2000); HP, HPM = 2700, 2700; R1 = g(2001); HP = 2650; R2 = g(2003)""")
        r.checa(c.L.eval("R1") is False, "vida e vida maxima caem juntas (peca fora): nao apanhou")
        r.checa(c.L.eval("R2") is True, "so a vida cai: apanhou")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def gear_vestir():
    """v2.277 (usuario: "quero que ele use o item se tiver na bag"): veste sozinho o que ja esta na bolsa."""
    r = Relatorio("Gear: veste sozinho o que esta na bolsa")
    # item = (pos ou -1, id, cor, plus, gema, level do item)
    AZ, BR, GO = 2, 0, 3
    casos = {
        "vazio": (28, [(5, 551, AZ, 5, 0, 10)], [(-1, 592, AZ, 0, 0, 5), (-1, 594, BR, 0, 0, 25), (-1, 595, GO, 0, 0, 35)]),
        "troca": (28, [(5, 551, AZ, 5, 0, 10), (8, 592, BR, 0, 0, 5)], [(-1, 594, AZ, 0, 0, 25)]),
        "alto": (40, [(5, 551, AZ, 5, 0, 10), (8, 592, BR, 0, 0, 5)], [(-1, 594, AZ, 0, 0, 25)]),
        "mais": (28, [(5, 551, AZ, 5, 0, 10), (8, 592, BR, 5, 0, 5)], [(-1, 594, AZ, 0, 0, 25)]),
        "recusa": (28, [(5, 551, AZ, 5, 0, 10)], [(-1, 594, AZ, 0, 0, 25)]),
        "desligado": (28, [(5, 551, AZ, 5, 0, 10)], [(-1, 594, AZ, 0, 0, 25)]),
        "luta": (28, [(5, 551, AZ, 5, 0, 10)], [(-1, 594, AZ, 0, 0, 25)]),
        # v3.6 (print do usuario): azul nivel 1 no corpo x branca nivel 10 na bolsa
        "arma": (40, [(5, 550, AZ, 0, 0, 1)], [(-1, 550, BR, 0, 0, 10)]),
        "arma livre": (40, [(5, 550, AZ, 0, 0, 1)], [(-1, 550, BR, 0, 0, 10)]),
        "arma gema": (40, [(5, 550, AZ, 0, 7, 1)], [(-1, 550, BR, 0, 0, 10)]),
        # v3.10 (usuario: trocava por arma de outras magias): so com a caixa, e so do mesmo tipo
        "arma sem a caixa": (40, [(5, 550, AZ, 0, 0, 1)], [(-1, 550, BR, 0, 0, 10)]),
        "arma outro tipo": (40, [(5, 551, AZ, 0, 0, 1)], [(-1, 561, AZ, 6, 0, 20)]),
    }
    for caso, (nivel, veste, bolsa) in casos.items():
        w = sim.Mundo(2770)
        try:
            c = w.add_char("Veste", classe="EV_PARTY_QC", campos=CAMPOS)
            c.nivel = nivel
            c.carregar()
            d = str(c.L.eval("WBOT_CFG_DIR"))
            for n in ("wbot_gear_o.lua", "wbot_gear_n.lua"):
                shutil.copyfile(os.path.join(AQUI, "..", "cyclo", n), os.path.join(d, n))
            linhas = ",".join("{%s}" % ",".join(str(x) for x in v) for v in veste + bolsa)
            c.lua(r"""
            WLOGIN_MUNDO_ATUAL = "RL"
            EQ, INFO, BAG, VEZES, APAGOU = {}, {}, {}, 0, 0
            for i = 0, 12 do _G["EV_EQUIP_PART_" .. WBOT_CARTAO_PARTES[i]] = 50 + i end
            local oid = 7000
            for _, v in ipairs({%s}) do
              oid = oid + 1
              INFO[oid] = {TableId = v[2], Color = v[3], SmithingLevel = v[4], GemmyAttribId1 = v[5], ColorActive = 2, Bind = 1, Level = v[6]}
              if v[1] >= 0 then EQ[50 + v[1]] = {oid, v[2]} else table.insert(BAG, {oid = oid, cid = v[2], bag = 0, l = 0, c = 0}) end
            end
            function uiItemGetCurEquipItemByPart(p) if EQ[p] then return EQ[p][1], EQ[p][2] end return 0, 0 end
            function uiItemGetEquipedItemInfoByObjectId(o) return INFO[o] end
            function uiItemGetBagItemInfoByObjectId(o) return INFO[o] end
            function uiItemGetItemClassInfoByTableIndex(c)
              local d = WBOT_GEAR and WBOT_GEAR.I[c]
              return {Name = d and d[6] or ("Item " .. c), Icon = "ic_" .. c, Type = d and d[1] or 5}
            end
            function uiItemDeleteItem() APAGOU = APAGOU + 1 end
            function WBOT_BolsaItens() return BAG, 9, 30 end
            RECUSA = %s
            function uiItemEquipItemByPart(o, p)
              VEZES = VEZES + 1
              if RECUSA then return end
              for i, b in ipairs(BAG) do if b.oid == o then
                table.remove(BAG, i)
                if EQ[p] then INFO[EQ[p][1] + 500] = INFO[EQ[p][1]]; table.insert(BAG, {oid = EQ[p][1] + 500, cid = EQ[p][2], bag = 0, l = 0, c = 0}) end
                EQ[p] = {o, b.cid}; return
              end end
            end
            WBOT_SetCfg('WBotVeste', '%s')
            WBOT_LigarDesligar()
            """ % (linhas, "true" if caso == "recusa" else "false", "0" if caso == "desligado" else ""))
            if caso == "luta":
                c.lua("WBOT_EmBatalha = function() return true end")
            if caso.startswith("arma") and caso != "arma sem a caixa":
                c.lua("WBOT_SetCfg('WBotVesteArma', '1')")
            if caso == "arma livre":
                c.lua("for _, x in ipairs(BAG) do INFO[x.oid].Bind = 0 end")
            sim.rodar(w, 40)
            bota = c.lua("return EQ[58] and EQ[58][2] or 0")
            n = c.lua("return VEZES")
            if caso == "vazio":
                r.checa(bota == 594 and n == 1, "parte vazia: veste a melhor que ja pode usar, nao a do level 35 (%s, %s vezes)" % (bota, n))
            elif caso == "troca":
                r.checa(bota == 594 and n == 1, "level 28: troca a pior pela melhor e nao fica trocando (%s, %s)" % (bota, n))
                r.checa(c.lua("return table.getn(BAG)") == 1 and c.lua("return APAGOU") == 0, "a antiga ficou na bolsa")
            elif caso == "alto":
                r.checa(bota == 592 and n == 0, "acima do level 30 nao troca sozinho (%s)" % bota)
                c.lua("WBOT_SetCfg('WBotVesteAte', '60'); WBOT.vest = nil")
                sim.rodar(w, 15)
                r.checa(c.lua("return EQ[58][2]") == 594, "com 'replace up to level' 60, troca")
            elif caso == "arma":
                r.checa(c.lua("return INFO[EQ[55][1]].Level") == 10 and n == 1, "arma: veste a mais forte agora, branca nivel 10 (%s vezes)" % n)
                c.lua("for _, x in ipairs(BAG) do INFO[x.oid].Level = 10 end; WBOT.vest = nil")
                sim.rodar(w, 20)
                r.checa(c.lua("return INFO[EQ[55][1]].Color") == 2 and c.lua("return VEZES") == 2, "a azul chegou ao nivel 10: volta para ela, uma vez")
                c.lua("INFO[EQ[55][1]].SmithingLevel = 0; for _, x in ipairs(BAG) do INFO[x.oid].SmithingLevel = 6 end; WBOT.vest = nil")
                sim.rodar(w, 20)
                r.checa(c.lua("return INFO[EQ[55][1]].SmithingLevel") == 6, "branca +6 passa a azul +0")
            elif caso in ("arma livre", "arma gema", "arma sem a caixa", "arma outro tipo"):
                r.checa(n == 0, "%s: nao troca sozinho" % caso)
            elif caso == "mais":
                r.checa(bota == 592 and n == 0, "peca +5 nunca e trocada sozinha")
            elif caso == "recusa":
                r.checa(n == 1, "o jogo recusou: nao insiste (%s)" % n)
            else:
                r.checa(n == 0, "%s: nao veste" % caso)
            checa_erros(r, [c])
        finally:
            w.fechar()
    return r


def accept_perdido():
    """v2.277 (log do Char35): o clique em Accept se perdia (o nome do personagem apagava a posicao) e a quest nao entrava."""
    r = Relatorio("Accept: clique perdido e tentado de novo")
    import wbot_client as wc
    mem = {1: bytearray(80), 2: bytearray(80)}
    feitos = []
    guarda = (wc.ler, wc.clicar_em, wc.clicar_centro, wc.janela_do_pid, wc.k32)
    class K:
        OpenProcess = staticmethod(lambda a, b, pid: pid)
        CloseHandle = staticmethod(lambda h: 1)
    try:
        wc.ler = lambda h, ad, n: bytes(mem[h][:n])
        wc.clicar_em = lambda pid, x, y, b: feitos.append((pid, x, y, b))
        wc.clicar_centro = lambda pid: feitos.append((pid, "centro"))
        wc.janela_do_pid = lambda pid: (1, 1000, 600)
        wc.k32 = K
        q = wc.Cliques(ligar=False)
        q.alvos = {1: (0, 0, 0), 2: (0, 0, 0)}
        q.ver()
        def poe(p, txt, cont):
            mem[p][16:80] = txt.encode().ljust(64, b"\0")
            mem[p][cont] = (mem[p][cont] + 1) & 255
        poe(1, "308,658", 10)
        q.ver()
        poe(1, "NAKG17", 13)          # o nome vem logo depois: a posicao ja foi guardada
        poe(2, "R-80,-110", 10)
        poe(2, "R-80,-110", 2)
        q.ver()
        q.ver()
        for x in q.fila:
            q.clicar(*x)
        r.checa(sorted(map(str, feitos)) == sorted(map(str, [(1, 308, 658, "L"), (2, "centro"), (2, 420, 190, "R")])), "WBOT.bat: posicao guardada antes do nome (%s)" % feitos)
    finally:
        wc.ler, wc.clicar_em, wc.clicar_centro, wc.janela_do_pid, wc.k32 = guarda
    w = sim.Mundo(2772)
    try:
        c = w.add_char("Um", campos=CAMPOS)
        c.carregar()
        sim.rodar(w, 2)
        c.lua(r"""
        CLIQUES, NOMES, ACEITA = 0, 0, false
        local a = uiSendTestEvent
        uiSendTestEvent = function(ev)
          if ev == "WBOTK" then CLIQUES = CLIQUES + 1; if CLIQUES >= 3 then ACEITA = true end; return end
          if string.find(ev, "^WBOTEN") then NOMES = NOMES + 1; if WBOT.cliqueT and WBOT_Agora() - WBOT.cliqueT < 7 then CEDO = true end end
          return a(ev)
        end
        local g = uiGetglobal
        local bt = {getVisible = function() return true end}
        local fr = {getVisible = function() return not ACEITA end, Hide = function() end}
        uiGetglobal = function(n) if n == "layWorld.frmTaskEx" then return fr end return g(n) end
        local gc = SAPI.GetChild
        SAPI.GetChild = function(f, n) if f == fr then return bt end return gc(f, n) end
        local wr = uiGetWidgetRect
        uiGetWidgetRect = function(o) if o == bt then return 300, 650, 16, 16 end return wr(o) end
        WBOT_QAceitaJa = function() return ACEITA end
        WBOT.qAceitar = {559, WBOT_Agora() + 0.3}
        T0 = WBOT_Agora()
        """)
        for _ in range(100):
            sim.rodar(w, 0.2)
            c.lua("WBOT_QReaceitar(WBOT_Agora()); WBOT_SitAnunciar(WBOT_Agora(), 'Um')")
        r.checa(c.lua("return CLIQUES") == 3, "clicou ate a quest entrar, e parou (%s cliques)" % c.lua("return CLIQUES"))
        r.checa(c.lua("return NOMES") >= 1 and not c.lua("return CEDO"), "o nome so sai longe de um clique (%s)" % c.lua("return NOMES"))
        c.lua("WBOT.qViuAceite = {[559] = WBOT_Agora()}; WBOT_FollowRecusa(559); WBOT_FollowRecusa(560)")
        r.checa(bool(c.lua("return WBOT.followRecusa[559] - WBOT_Agora() < 30 and WBOT.followRecusa[560] - WBOT_Agora() > 1000")), "Accept que falhou: tenta logo; NPC que nao ofereceu: 30 min")
        r.checa(bool(c.lua("WBOT_QDadorLoc = function() return {1,0,0,'x',1} end; uiTaskIsFinished = function() return false end; return WBOT_QTemNaoPosso(WBOT_Agora(), 560) and not WBOT_QTemNaoPosso(WBOT_Agora(), 559)")), "o lider nao espera quem nao pode pegar")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def gear_entrega():
    """v2.278: tres personagens: um tem as pecas, o guardador distribui a quem mais ganha, quem recebe busca e veste; nada
    fica rodando entre eles."""
    r = Relatorio("Gear: guardador recebe, distribui e quem recebe veste")
    nomes = {550: 1, 551: 1, 592: 5, 593: 5, 594: 5, 595: 5, 583: 4, 584: 4, 585: 4, 240: 9}
    w = sim.Mundo(2780)
    try:
        for cid, tp in nomes.items():
            w.add_item(cid, "Item %d" % cid, tp)
        w.add_item(203, "Junk", 100, vende=False)
        post = w.add_npc(9502, "Post Officer", 1, -20, 0)
        post["func"] = ["mail"]
        cs = {}
        for n, niv in (("Tem", 28), ("Guarda", 40), ("Baixo", 16), ("Alto", 27)):
            c = w.add_char(n, classe="EV_PARTY_QC", campos=CAMPOS, cfg={"WBotVesteAte": "30"})
            c.nivel = niv
            c.dinheiro = 90000
            c.carregar()
            c.lua(w.lua_bolsa_dados())
            d = str(c.L.eval("WBOT_CFG_DIR"))
            for a in ("wbot_gear_o.lua", "wbot_gear_n.lua"):
                shutil.copyfile(os.path.join(AQUI, "..", "cyclo", a), os.path.join(d, a))
            def tira(oid, c=c):
                for k, v in list(c.bolsa.items()):
                    if v["oid"] == int(oid):
                        del c.bolsa[k]
            c.L.globals().PYTIRA = tira
            c.L.globals().PYDAR = lambda cid, cor, c=c: c.dar_item(int(cid), cor=int(cor))
            c.lua(r"""
            WLOGIN_MUNDO_ATUAL = "RL"
            EQ, BOUND, EQCOR = {}, {}, {}; WBOT_ENTREGA_FALHA = 100
            WBOT_GearDados()
            for i = 0, 12 do _G["EV_EQUIP_PART_" .. WBOT_CARTAO_PARTES[i]] = 50 + i end
            function uiItemGetCurEquipItemByPart(p) if EQ[p] then return EQ[p][1], EQ[p][2] end return 0, 0 end
            function uiItemGetEquipedItemInfoByObjectId(o) return EQCOR[o] and {Color = EQCOR[o][1], Bind = 1, Level = EQCOR[o][2], ColorActive = 2} end
            local a = uiItemGetBagItemInfoByObjectId
            function uiItemGetBagItemInfoByObjectId(o)
              local t = a(o)
              if t then t.Bind = BOUND[o] and 1 or 3; t.ColorActive = 2; t.Level = WBOT_GEAR.I[t.TableId] and WBOT_GEAR.I[t.TableId][3] or 1 end
              return t
            end
            function uiItemEquipItemByPart(o, p)
              local t = a(o)
              if t == nil then return end
              local cor = t.Color
              PYTIRA(o)
              if EQ[p] then local v = PYDAR(EQ[p][2], EQCOR[EQ[p][1]][1]); BOUND[v] = true end
              EQ[p] = {o, t.TableId}; EQCOR[o] = {cor, WBOT_GEAR.I[t.TableId][3]}
            end
            function POE(p, cid, cor) local o = 9000 + p; EQ[p] = {o, cid}; EQCOR[o] = {cor, WBOT_GEAR.I[cid][3]} end
            POE(55, 550, 2)
            """)
            cs[n] = c
        cs["Tem"].lua("POE(58, 594, 3)")            # bota 25 golden
        cs["Guarda"].lua("POE(58, 595, 3)")
        cs["Alto"].lua("POE(58, 592, 2)")           # bota 5: ganha muito com a 25
        cs["Baixo"].lua("POE(58, 592, 2)")          # nivel 16: so pode a 15
        cs["Tem"].dar_item(594, cor=2)              # -> Alto
        cs["Tem"].dar_item(593, cor=2)              # -> Baixo
        cs["Tem"].dar_item(592, cor=0)              # ninguem ganha com ela: fica
        cs["Tem"].dar_item(203)
        cs["Alto"].dar_item(203)
        for c in cs.values():
            c.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 45)
        r.checa(w.cartas == [], "sem ligar a caixa, nada sai sozinho")
        cs["Tem"].lua("WBOT_GuardGravar('RL', 'Guarda', true)")
        sim.rodar(w, 260)
        c1 = [(x[1], x[2], x[4]) for x in w.cartas]
        r.checa(sorted(x for x in c1 if x[0] == "Tem") == [("Tem", "Guarda", 593), ("Tem", "Guarda", 594)], "quem tem manda ao guardador so o que alguem precisa (%s)" % c1)
        r.checa(("Guarda", "Alto", 594) in c1 and ("Guarda", "Baixo", 593) in c1, "o guardador manda cada bota a quem pode usar")
        r.checa(cs["Tem"].lua("WBOT_GearAtualizar(WBOT_Agora()); local n = 0; for _, P in pairs(WBOT.gearTodos) do n = n + table.getn(P.correio) end; return n") == 0, "cartas ja buscadas nao aparecem mais como a caminho")
        r.checa(cs["Alto"].lua("return EQ[58][2]") == 594 and cs["Baixo"].lua("return EQ[58][2]") == 593, "os dois buscaram e vestiram (%s, %s)" % (cs["Alto"].lua("return EQ[58][2]"), cs["Baixo"].lua("return EQ[58][2]")))
        n = len(w.cartas)
        sim.rodar(w, 260)
        r.checa(len(w.cartas) == n == 4, "depois de outras idas: nada mais circula (%d -> %d cartas)" % (n, len(w.cartas)))
        r.checa(all(x[3] == "WBOT gear" for x in w.cartas), "assunto proprio")
        r.checa(not any(w.caixas.values()), "cartas vazias apagadas (%s)" % w.caixas)
        # carta de estranho nao e tocada; Auto sell nao vende o que alguem precisa
        w.caixas["Guarda"] = [{"de": "Estranho", "titulo": "WBOT gear", "oid": 1, "v": {"cid": 594, "n": 1, "cor": 2}, "t": 1}]
        cs["Guarda"].lua("WBOT_EntregaAgora()")
        sim.rodar(w, 60)
        r.checa(w.caixas["Guarda"][0]["v"] is not None, "carta de quem nao e da pasta fica fechada")
        cs["Baixo"].lua("EQ[58] = nil")
        o = cs["Guarda"].dar_item(593, cor=1)
        r.checa(bool(cs["Guarda"].lua("WBOT.guardProt = nil; return WBOT_GuardProtege({oid = %d})" % o)), "guardador: Auto sell nao vende equipamento livre")
        checa_erros(r, list(cs.values()))
    finally:
        w.fechar()
    return r


def gear_correio_a_caminho():
    """v2.285: a peca que esta no correio aparece com o botao Collect (ou Send, ainda com o guardador)."""
    r = Relatorio("Gear: peca no correio aparece com o botao certo")
    w = sim.Mundo(2850)
    try:
        c = w.add_char("Alto", classe="EV_PARTY_QC", campos=CAMPOS)
        c.carregar()
        d = str(c.L.eval("WBOT_CFG_DIR"))
        for a in ("wbot_gear_o.lua", "wbot_gear_n.lua"):
            shutil.copyfile(os.path.join(AQUI, "..", "cyclo", a), os.path.join(d, a))
        c.lua(r"""
        WLOGIN_MUNDO_ATUAL = "RL"
        local function P(n) return {arq = "wbot_gear_RL_" .. n .. ".txt", nome = n, mundo = "RL", nivel = 27, chave = "assassino", hora = os.time(),
          veste = {[8] = {oid = "1", cid = 592, nome = "Old", cor = 2, plus = 0, niv = 5, ident = 1}}, bolsa = {}, gemas = {}} end
        TODOS = {Alto = P("Alto"), Guarda = P("Guarda")}
        TODOS.Guarda.veste[8].cid = 594; TODOS.Guarda.veste[8].cor = 3
        function WBOT_GearLerTodos() WBOT.gearTodos = TODOS; return TODOS end
        function ENVIO(de, para, seg)
          local f = io.open(WBOT_GuardEnviosArq(), "a")
          f:write(string.format("%d\t%s\t%s\t594\t2\t0\tX\t25\n", os.time() - seg, de, para)); f:close()
        end
        function VE()
          WBOT_GearAtualizar(WBOT_Agora())
          for _, f in ipairs(TODOS.Alto.fazer) do if f.l.nome == "Boots" then return f.bt .. "|" .. f.sol end end
          return "nada"
        end""")
        r.checa(c.lua("return VE()").startswith("Where|") or c.lua("return VE()") == "nada", "sem carta: %s" % c.lua("return VE()"))
        c.lua("ENVIO('Tem', 'Guarda', 50)")
        v = c.lua("return VE()")
        r.checa(v.startswith("Send|") and "in the mail to Guarda" in v, "a caminho do guardador: %s" % v)
        c.lua("ENVIO('Guarda', 'Alto', 20)")
        v = c.lua("return VE()")
        r.checa(v.startswith("Collect|") and "arrived by mail" in v, "o guardador mandou adiante: %s" % v)
        c.lua("TODOS.Alto.hora = os.time() - 9000")
        v = c.lua("WBOT_GearAtualizar(1); for _, f in ipairs(TODOS.Alto.fazer) do if f.l.nome == 'Boots' then return tostring(f.bt) .. f.sol end end")
        r.checa(v.startswith("nil") and "(offline)" in v, "personagem fora do jogo: sem botao (%s)" % v)
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def gear_guardador():
    """v2.277: botoes "Send unused to keeper" e "Send ALL (worn too)" da aba Gear."""
    r = Relatorio("Gear: enviar ao guardador")
    nomes = {550: (1, "Arma nova"), 551: (1, "Chain 10"), 592: (5, "Boots 5"), 593: (5, "Boots 15"), 594: (5, "Boots 25"), 595: (5, "Boots 35")}
    for caso in ("sobras", "sobras sem guardador", "tudo", "tudo cancelado", "tudo sem dinheiro"):
        w = sim.Mundo(2771)
        try:
            for cid, (tp, n) in nomes.items():
                w.add_item(cid, n, tp)
            w.add_item(203, "Junk", 100, vende=False)
            post = w.add_npc(9502, "Post Officer", 1, -40, 0)
            post["func"] = ["mail"]
            c = w.add_char("Assa", classe="EV_PARTY_QC", campos=CAMPOS, cfg={"WBotVeste": "0"})
            c.nivel = 28
            c.carregar()
            c.lua(w.lua_bolsa_dados())
            d = str(c.L.eval("WBOT_CFG_DIR"))
            for n in ("wbot_gear_o.lua", "wbot_gear_n.lua"):
                shutil.copyfile(os.path.join(AQUI, "..", "cyclo", n), os.path.join(d, n))
            c.L.globals().PYDAR = lambda cid: c.dar_item(int(cid))
            def tira(oid):
                for k, v in list(c.bolsa.items()):
                    if v["oid"] == int(oid):
                        del c.bolsa[k]
            c.L.globals().PYTIRA = tira
            c.lua(r"""
            WLOGIN_MUNDO_ATUAL = "RL"
            EQ, INFO, CAIXA = {}, {}, nil
            for i = 0, 12 do _G["EV_EQUIP_PART_" .. WBOT_CARTAO_PARTES[i]] = 50 + i end
            EQ[55] = {8001, 551}; INFO[8001] = {Color = 2, Bind = 3, Level = 20, SmithingLevel = 5}     -- arma livre, vestida
            EQ[58] = {8002, 593}; INFO[8002] = {Color = 2, Bind = 1, Level = 15}                        -- bota bound, vestida
            function uiItemGetCurEquipItemByPart(p) if EQ[p] then return EQ[p][1], EQ[p][2] end return 0, 0 end
            function uiItemGetEquipedItemInfoByObjectId(o) return INFO[o] end
            local a = uiItemGetBagItemInfoByObjectId
            function uiItemGetBagItemInfoByObjectId(o)
              local t = a(o)
              if t and INFO[o] then for k, v in pairs(INFO[o]) do t[k] = v end end
              return t
            end
            function uiItemUnequip(p) local e = EQ[p]; if e then local o = PYDAR(e[2]); INFO[o] = INFO[e[1]]; EQ[p] = nil end end
            function uiItemEquipItemByPart(o, p) local t = a(o); if t then EQ[p] = {o, 551}; PYTIRA(o) end end
            function uiMessageBox(t) CAIXA = {t = t}; return CAIXA end
            SAPI.AddDefaultMessageBoxCallBack = function(f, ok) f.ok = ok end
            """)
            def item(cid, cor, bind, niv):
                o = c.dar_item(cid, cor=cor)
                c.lua("INFO[%d] = {Color = %d, Bind = %d, Level = %d}" % (o, cor, bind, niv))
                return o
            item(594, 2, 0, 25)      # melhoria para ele: fica (sobras)
            item(595, 2, 0, 35)      # serve em 7 levels: fica (sobras)
            item(592, 2, 0, 5)       # pior que a vestida: vai
            item(594, 0, 0, 25)      # repetida pior: vai
            item(592, 3, 1, 5)       # bound: nunca
            c.dar_item(203)
            c.dinheiro = 1000 if caso == "tudo sem dinheiro" else 50000
            if caso != "sobras sem guardador":
                c.lua("WBOT_GuardGravar('RL', 'Guarda')")
            sim.rodar(w, 3)
            c.lua("WBOT_GuardSobras()" if caso.startswith("sobras") else "WBOT_GuardTudo()")
            if caso.startswith("tudo"):
                r.checa(bool(c.lua("return CAIXA ~= nil and WBOT.bolsa == nil")), caso + ": abre a janela e nada sai antes do OK")
                txt = str(c.lua("return CAIXA.t"))
                r.checa("Guarda" in txt and "4 from the bag and 1 being WORN" in txt and "1 worn piece(s) are bound" in txt, "o texto diz o que vai (%s)" % txt)
            if caso in ("tudo", "tudo sem dinheiro"):
                c.lua("WBOT_LigarDesligar(); CAIXA.ok()")
            sim.rodar(w, 90)
            foi = sorted(x[4] for x in w.cartas if x[1] == "Assa" and x[2] == "Guarda")
            bolsa = sorted(v["cid"] for v in c.bolsa.values())
            if caso == "sobras":
                r.checa(foi == [592, 594], "vao so as que ele nao vai usar (%s)" % foi)
                r.checa(bolsa == [203, 592, 594, 595], "a melhor, a dos proximos levels e a bound ficam (%s)" % bolsa)
                env = open(os.path.join(w.dir, "wbot_gear_envios_RL.txt")).read()
                r.checa(env.count("\tAssa\tGuarda\t") == 2, "registro dos envios")
                c.lua("WBOT_GuardSobras()")
                r.checa(bool(c.lua("return WBOT.bolsa == nil")), "de novo: nada a enviar")
            elif caso == "tudo":
                r.checa(foi == [551, 592, 594, 594, 595], "vai tudo que e livre, tambem o que vestia (%s)" % foi)
                r.checa(bolsa == [203, 592] and bool(c.lua("return EQ[55] == nil and EQ[58] ~= nil")), "bound fica (%s)" % bolsa)
                r.checa(not c.lua("return WBOT.ligado"), "sem equipamento: o bot para")
            elif caso == "tudo sem dinheiro":
                r.checa(len(foi) == 1 and bool(c.lua("return EQ[55] ~= nil")), "sem dinheiro: para e ele continua com a arma (%s)" % foi)
            else:
                r.checa(foi == [], caso + ": nada sai (%s)" % foi)
            checa_erros(r, [c])
        finally:
            w.fechar()
    return r


def gear_relatorio():
    """v2.269 (pedido do usuario): aba Gear: relatorio do equipamento de todos os personagens, separado por mundo."""
    r = Relatorio("Gear: relatorio do equipamento")
    w = sim.Mundo(2690)
    try:
        def cria(nome, nivel, classe, mundo, veste, bolsa):
            c = w.add_char(nome, classe=classe, campos=CAMPOS)
            c.nivel = nivel
            c.carregar()
            d = str(c.L.eval("WBOT_CFG_DIR"))
            for n in ("wbot_gear_o.lua", "wbot_gear_n.lua"):
                shutil.copyfile(os.path.join(AQUI, "..", "cyclo", n), os.path.join(d, n))
            linhas = lambda t: ",".join("{%s}" % ",".join(str(x) for x in v) for v in t)  # noqa: E731
            c.lua(r"""
            WLOGIN_MUNDO_ATUAL = "%s"
            dofile(WBOT_CFG_DIR .. "wbot_gear_o.lua")
            local G = WBOT_GEAR
            EQ, INFO, BAG = {}, {}, {}
            for i = 0, 12 do _G["EV_EQUIP_PART_" .. WBOT_CARTAO_PARTES[i]] = 50 + i end
            local oid = 7000
            -- {pos ou -1, id, cor, plus, identificado (1/0), bind (1 = bound), nivel do item}
            for _, v in ipairs({%s}) do
              oid = oid + 1
              INFO[oid] = {TableId = v[2], Color = v[3], SmithingLevel = v[4], ColorActive = v[3] == 0 and 0 or v[5] + 1, Bind = v[6], UpdateLevel = 1, Level = v[7]}
              if v[1] >= 0 then EQ[50 + v[1]] = {oid, v[2]} else table.insert(BAG, {oid = oid, cid = v[2], bag = 0, l = 0, c = 0}) end
            end
            function uiItemGetCurEquipItemByPart(p) if EQ[p] then return EQ[p][1], EQ[p][2] end return 0, 0 end
            function uiItemGetEquipedItemInfoByObjectId(o) return INFO[o] end
            function uiItemGetBagItemInfoByObjectId(o) return INFO[o] end
            function uiItemGetItemClassInfoByTableIndex(c)
              local d = G.I[c]
              return {Name = d and d[6] or ("Item " .. c), Icon = "ic_" .. c, Type = d and d[1] or 50}
            end
            function WBOT_BolsaItens() return BAG, 9, 30 end
            """ % (mundo, linhas(veste + bolsa)))
            return c
        RL, WH = "Ruby Lotus (NEW)", "White Horse"
        # assassina 28: robe 18 azul, bota 15 branca (devia ser a 25), arma 10 encantada ate 28, anel branco
        a = cria("Assa", 28, "EV_PARTY_QC", RL, [(0, 575, 2, 0, 0, 1, 18), (8, 592, 0, 0, 0, 0, 5), (5, 551, 2, 5, 1, 1, 28),
                                                 (11, 238, 0, 0, 0, 0, 7)], [(-1, 576, 2, 0, 1, 1, 28)])
        # fada 30 com botas de assassino na bolsa: 25 azul livre, 25 golden BOUND, 35 azul (level alto demais)
        b = cria("Fada", 30, "EV_PARTY_BH", RL, [(5, 21, 0, 0, 0, 0, 10)],
                 [(-1, 594, 2, 0, 1, 0, 25), (-1, 594, 3, 0, 1, 1, 25), (-1, 595, 2, 0, 1, 0, 35)])
        # outro mundo, mesma pasta, com uma bota melhor que nao pode aparecer
        c = cria("Alta", 40, "EV_PARTY_QC", WH, [(8, 595, 3, 7, 1, 1, 35)], [(-1, 594, 7, 9, 1, 0, 25)])
        sim.rodar(w, 25)
        fs = sorted(f for f in os.listdir(w.dir) if f.startswith("wbot_gear_") and f.endswith(".txt") and "lista" not in f)
        r.checa(len(fs) == 3, "um arquivo por personagem e mundo (%s)" % fs)
        cru = open(os.path.join(w.dir, "wbot_gearraw_Fada@Ruby_Lotus.txt"), encoding="latin-1").read()
        r.checa("ColorActive=" in cru and "UpdateLevel=" in cru and "bag oid=" in cru, "todos os campos gravados para conferir")
        a.lua("WBOT_Alternar(); WBOT_Pagina('gear')")
        tx = lambda n, q=a: str(q.L.eval("SIM_WIDGET('%s')._texto or ''" % n))  # noqa: E731
        vis = lambda n, q=a: q.L.eval("SIM_WIDGET('%s')._visivel == true" % n)  # noqa: E731
        r.checa(vis("wbGear") and "Ruby Lotus" in tx("btGrMundo"), "aba abre no mundo do personagem (%s)" % tx("btGrMundo"))
        r.checa("Assa 28" in tx("btGr1") and "Fada 30" in tx("btGr2") and not vis("btGr3"), "lista so do mundo: %s | %s" % (tx("btGr1"), tx("btGr2")))
        a.lua("""function LIN(nome, parte) for _, P in pairs(WBOT.gearTodos) do if P.nome == nome and P.mundo == WBOT.gearMundo then
          for i, l in ipairs(P.linhas) do if l.nome == parte then return l, i end end end end end""")
        lin = lambda n, p: str(a.L.eval("LIN('%s','%s').st .. '|' .. LIN('%s','%s').txt .. '|' .. WBOT_GearMelhorTxt(LIN('%s','%s'))" % (n, p, n, p, n, p)))  # noqa: E731
        bota = lin("Assa", "Boots")
        r.checa(bota.startswith("nivel|LOW LEVEL: Sky Thunder Boots Lv25") and "bag of Fada" in bota and "Blue" in bota,
                "bota velha: diz a do level e a livre da Fada, nao a bound nem a 35: %s" % bota)
        robe = lin("Assa", "Robe")
        r.checa("in the own bag" in robe and "Lv28" in robe, "robe: a bound da propria bolsa vale (%s)" % robe)
        arma = lin("Assa", "Weapon")
        r.checa(arma.startswith("ok|"), "arma 10 azul encantada ainda ganha da branca 20 (%s)" % arma)
        r.checa(lin("Assa", "Ring 1").startswith("nada") is False and "LOW LEVEL: Brass Ring Lv27" in lin("Assa", "Ring 1"), "anel: %s" % lin("Assa", "Ring 1"))
        r.checa("EMPTY: Sky Thunder Belt" in lin("Assa", "Belt") or "EMPTY: Purple Crystal Belt" in lin("Assa", "Belt"), "cinto vazio: %s" % lin("Assa", "Belt"))
        r.checa(robe.startswith("ident|") and "NOT IDENTIFIED (Blue Identify Gem)" in robe, "robe nao identificada: diz a gema")
        r.checa("(bound?)" not in bota, "peca livre da Fada sem ?")
        # v2.285: so o que ha para arrumar, com o botao que resolve
        def fazer(q=a):
            return {tx("lbGrT%d" % i, q).split(":")[0]: (i, tx("lbGrT%d" % i, q), tx("lbGrS%d" % i, q), tx("btGrF%d" % i, q) if vis("btGrF%d" % i, q) else "")
                    for i in range(1, 9) if vis("lbGrT%d" % i, q)}
        F = fazer()
        r.checa(F["Boots"][3] == "Send" and "spare in the bag of Fada" in F["Boots"][2], "bota: quem tem e Send %s" % (F["Boots"],))
        r.checa(F["Robe"][3] == "Wear" and F["Robe"][0] == 1, "robe da propria bolsa: Wear, em primeiro %s" % (F["Robe"],))
        r.checa(F["Belt"][3] == "Where" and "EMPTY" in F["Belt"][1], "cinto vazio: Where %s" % (F["Belt"],))
        r.checa("Weapon" not in F and "to fix" in tx("btGr1") and vis("btGrMais"), "o que esta certo nao aparece; %s" % tx("btGr1"))
        a.lua("WBOT_GearFazerClique(%d)" % F["Boots"][0])
        r.checa("Set as keeper" in tx("lbGrD1"), "Send sem guardador: diz o que falta (%s)" % tx("lbGrD1"))
        a.lua("WBOT_GuardGravar(WBOT.gearMundo, 'Assa', true)")
        b.lua("IDAS = 0; function WBOT_EntregaAgora() IDAS = IDAS + 1 end")
        a.lua("WBOT_GearFazerClique(%d)" % F["Boots"][0])
        b.lua("function WBOT_EmBatalha() return true end")
        sim.rodar(w, 5)
        r.checa(b.lua("return IDAS") == 0, "Fada em luta: espera")
        b.lua("function WBOT_EmBatalha() return false end")
        sim.rodar(w, 5)
        r.checa(b.lua("return IDAS") == 1, "Send: a Fada vai ao correio, com o bot parado, uma vez (%s)" % b.lua("return IDAS"))
        a.lua("WBOT_CYC = nil; WBOT_GearFazerClique(%d)" % F["Belt"][0])
        r.checa(vis("wbCyc") and "Belt" in tx("ebCyBusca"), "Where abre a Cyclopedia procurando (%s)" % tx("ebCyBusca"))
        a.lua("WBOT_Pagina('gear')")
        # Wear pedido por outro client (a Fada pede a Assa), com o bot parado
        a.lua("VESTIU = nil; function uiItemEquipItemByPart(o, p) VESTIU = p; local x = EQ[p]; EQ[p] = {o, 576}; for i, v in ipairs(BAG) do if v.oid == o then BAG[i] = {oid = x[1], cid = x[2], bag = 0, l = 0, c = 0} end end end")
        b.lua("WBOT_Alternar(); WBOT_Pagina('gear')")
        k = [i for i in range(1, 16) if "Assa" in tx("btGr%d" % i, b)][0]
        b.lua("WBOT_GearLinhaClique(%d)" % k)
        G = fazer(b)
        r.checa(G["Robe"][3] == "Wear", "a Fada ve o mesmo da Assa")
        b.lua("WBOT_GearFazerClique(%d)" % G["Robe"][0])
        sim.rodar(w, 8)
        r.checa(a.lua("return VESTIU") == 50 and a.lua("return EQ[50][2]") == 576, "Wear: a Assa vestiu (parte %s)" % a.lua("return VESTIU"))
        r.checa(not a.lua("return WBOT.ligado"), "e o bot dela continua parado")
        a.lua("WBOT_GearMundoClique()")
        r.checa("White Horse" in tx("btGrMundo") and "Alta 40" in tx("btGr1") and not vis("btGr2"), "troca de mundo: %s" % tx("btGr1"))
        a.lua("WBOT_GearMundoClique(); WBOT_GearSalvarHtml()")
        h = open(os.path.join(w.dir, "wbot_report_Ruby_Lotus__NEW_.html"), encoding="latin-1").read()
        r.checa("Fada" in h and "LOW LEVEL" in h and "White Horse" not in h, "relatorio HTML (%d bytes)" % len(h))
        # quem nao tem nada a arrumar vai para o fim da lista
        a.lua("for _, P in pairs(WBOT.gearTodos) do if P.nome == 'Assa' then P.fazer = {} end end; WBOT_GearDesenhar()")
        r.checa("Fada" in tx("btGr1") and tx("btGr2").endswith("ok"), "quem esta certo vai para o fim (%s | %s)" % (tx("btGr1"), tx("btGr2")))
        # item trocado aparece sozinho; peca tirada pelo bot nao grava
        a.lua("EQ[58] = nil; WBOT_SetCfg('WBotPeca', '1')")
        sim.rodar(w, 7)
        arq = os.path.join(w.dir, "wbot_gear_Ruby_Lotus__NEW__Assa.txt")
        r.checa("\ne\t8\t" in open(arq, encoding="latin-1").read(), "bota tirada pelo destravamento: arquivo nao muda")
        a.lua("WBOT_SetCfg('WBotPeca', '')")
        sim.rodar(w, 12)
        r.checa("\ne\t8\t" not in open(arq, encoding="latin-1").read(), "bota tirada de verdade: arquivo muda")
        # numeros das formulas (contas feitas a mao): bota lv25 branca de assassino: d=0,3 -> 65*30*0,3/0,7=835 -> *0,2=167
        r.checa(a.L.eval("WBOT_GearValor(594, 0, 0, 25, 30)") == 167, "defesa da bota (%s)" % a.L.eval("WBOT_GearValor(594, 0, 0, 25, 30)"))
        # arma lv20 azul +4 no nivel 30 (max. da arma): r=35, 35+40=75 * 1,25 * 1,25 * 1,25 + 10 + 12 = 168
        r.checa(a.L.eval("WBOT_GearValor(552, 2, 4, 1, 30)") == 168, "ataque da arma (%s)" % a.L.eval("WBOT_GearValor(552, 2, 4, 20, 30)"))
        checa_erros(r, [a, b, c])
    finally:
        w.fechar()
    return r


def janela_guilda_botoes():
    """v2.261 (pedido do usuario): botoes presos a janela da guilda (G): armazem da guilda, Stone of Sword, sair..."""
    r = Relatorio("Janela da guilda (G): botoes que levam ao armazem e a pedra")
    for caso in ("armazem", "pedra", "cancela", "cave"):
        w = _guilda_mundo(2610)
        try:
            w.add_npc(4550, "Ancient Vessel of Nature", 9, 389, 110)["guilda"] = ("guildbank", (9, 389.25, 108.25))
            cena, x, y = (2, 460.0, -207.0) if caso == "cave" else (1, 320.0, -480.0)
            c = _guilda_char(w, "Eu", {}, token=(caso == "cave"), cena=cena, x=x, y=y)
            grade = grade_da_cave(c.L, 9)

            def anda(s):
                for _ in range(int(s)):
                    w.grade = grade if c.cena == 9 else None
                    sim.rodar(w, 1)
            anda(1)
            c.lua("SIM_WIDGET('frmGuildIndexPageEx')._visivel = false")
            anda(1)
            r.checa(not c.L.eval("SIM_WIDGET('frmWBotGuilda')._visivel == true"), "%s: janela da guilda fechada = sem botoes" % caso)
            c.lua("SIM_WIDGET('frmGuildIndexPageEx')._visivel = true")
            anda(1)
            r.checa(bool(c.L.eval("SIM_WIDGET('frmWBotGuilda')._visivel == true")), "%s: G aberto = botoes aparecem" % caso)
            if caso == "pedra":
                c.lua("WBOT_LigarDesligar()")
                anda(2)
            c.lua("WBOT_GjClique(5)")
            r.checa(c.L.eval("WBOT.gJ == nil"), "%s: Leave demesne fora de la nao faz nada" % caso)
            c.lua("WBOT_GjClique(%d)" % (2 if caso == "pedra" else 1))
            if caso == "pedra":
                r.checa(not c.L.eval("WBOT.ligado"), "bot ligado: para antes de ir")
            anda(2)
            r.checa(c.L.eval("SIM_WIDGET('btGj%d'):getText()" % (2 if caso == "pedra" else 1)) == "Cancel", "%s: o botao vira Cancel" % caso)
            if caso == "cancela":
                c.lua("WBOT_GjClique(1)")
                anda(2)
                x0 = c.x
                anda(8)
                r.checa(c.L.eval("WBOT.gJ == nil") and abs(c.x - x0) < 2, "Cancel: para ali mesmo")
                r.checa(c.L.eval("SIM_WIDGET('btGj1'):getText()") == "Guild warehouse", "o texto volta")
                checa_erros(r, [c])
                continue
            for _ in range(200):
                anda(1)
                if c.L.eval("WBOT.gJ == nil"):
                    break
            log = "".join(open(p2, encoding="latin-1").read() for p2 in glob.glob(w.dir + "/wbot_follow_Eu*"))
            if caso == "pedra":
                r.checa(c.cena == 9 and math.hypot(c.x - 384, c.y - 77) < 8 and "arrived at Stone of Sword" in log, "chegou a pedra (%d %.0f,%.0f)" % (c.cena, c.x, c.y))
                r.checa(bool(c.L.eval("SIM_WIDGET('frmDialogerEx'):getVisible()")), "o dialogo fica aberto para o jogador")
                r.checa(not c.L.eval("uiTaskGetTaskList and WBOT_QEstaAceita(476)"), "nao pega a quest sozinho")
                anda(5)
                r.checa(bool(c.L.eval("SIM_WIDGET('frmDialogerEx'):getVisible()")), "e continua aberto")
                c.lua("WBOT_GjClique(5)")
                anda(60)
                r.checa(c.cena == 1, "Leave demesne: sai pelo Janitor (cena %d)" % c.cena)
            else:
                r.checa(c.cena == 9 and abs(c.x - 389.25) < 1 and "Guild warehouse opened" in log, "%s: abriu o armazem (%d %.1f,%.1f)" % (caso, c.cena, c.x, c.y))
            checa_erros(r, [c])
        finally:
            w.fechar()
    # predio que a guilda nao construiu
    w = _guilda_mundo(2611)
    try:
        c = _guilda_char(w, "Eu", {}, token=False, cena=9, x=350.0, y=100.0)
        w.grade = grade_da_cave(c.L, 9)
        sim.rodar(w, 1)
        c.lua("SIM_MSGS = ''; function uiClientMsg(t) SIM_MSGS = SIM_MSGS .. tostring(t) end; WBOT_GjClique(4)")
        sim.rodar(w, 90)
        r.checa(c.L.eval("WBOT.gJ == nil") and "has not built it" in c.L.eval("SIM_MSGS"), "NPC que nao existe: avisa e para")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def _sem_fada(casos):
    """v2.288 (usuario): time sem fada reconhece e compra pocao antes de entrar na cave, depois de terminar, depois de 2
    mortes ou de 3 min sem encher a vida; com fada nada muda; Cave mode sem fada = cada um revive sozinho."""
    r = Relatorio("Time sem fada: pocao (%s)" % ", ".join(casos))
    for caso in casos:
        LOJA = (-30, -200) if caso == "na frente" else (-160, -195)
        w = _guilda_mundo(2880)
        try:
            w.add_item(363, "Healing Potion (lvl 5)", 20, contavel=True, mx=99, init=5)
            loja = w.add_npc(9600, "Apothecary", 1, *LOJA)
            loja["func"], loja["loja"] = ["shop"], [(363, 10)]
            boa = w.add_mob(146, "Elite Jungle King Boa", 2, 462, -207, hp=200 if caso in ("antes", "com fada", "termina", "sem dinheiro", "na frente") else 90000, dano=1, agressivo=0)
            w.add_mob(146, "Elite Jungle King Boa", 2, 468 if caso == "seguidor morre 2x" else 463, -207, hp=200 if boa.maxhp == 200 else 90000, dano=1, agressivo=0)
            base = {"WBotPotQtd": "20", "WBotRev": "1", "WBotCaveMode": "1", "WBotVolta": "90", "WBotCvHpOn": "1", "WBotCvHp": "60"}
            seg = dict(base, WBotFollow="1", WBotFollowAlvo="1", WBotFollowWaitOn="0")
            g = _guilda_char(w, "Guia", dict(base, WBotCaveRun="2G"), token=False, x=-172.0, y=-215.0)
            a = _guilda_char(w, "SegA", seg, token=False, x=-174.0, y=-215.0)
            cs, nomes = [g, a], ["Guia", "SegA"]
            fada = None
            if caso not in ("antes", "na frente"):
                fada = _guilda_char(w, "Fada", seg, token=False, x=-176.0, y=-215.0, classe="EV_PARTY_BH")
                cs, nomes = cs + [fada], nomes + ["Fada"]
            w.formar_time("Guia", nomes)
            n0 = {"antes": 4, "com fada": 4, "termina": 4, "sem dinheiro": 4, "2 mortes com pocao": 15, "acaba depois": 15}.get(caso, 5)
            for c in cs:
                c.lua(w.lua_bolsa_dados())
                c.lua("WBOT_POT_ITEM_O = {[363]={'Healing Potion',1,1}}; WBOT_POT_LOJA_O = {{9600,'Apothecary',1,%d,%d,{363}}};"
                      "WBOT_POT_ITEM_N, WBOT_POT_LOJA_N = WBOT_POT_ITEM_O, WBOT_POT_LOJA_O" % LOJA)
                c.dinheiro = 5 if caso == "sem dinheiro" else 5000; c.dar_item(363, n=20 if caso == "na frente" and c is g else 4 if caso == "na frente" else n0)
                c.lua("SIM_CAMPO('ebPotQtd', '20'); local b = SIM_WIDGET('btShortcut5'); b._dados = {EV_UI_SHORTCUT_TYPE_KEY = 'EV_SHORTCUT_OBJECT_ITEM', "
                      "EV_UI_SHORTCUT_CLASSID_KEY = 363, EV_UI_SHORTCUT_OBJECTID_KEY = 999}")
                c.renasce = (471.0, -206.0)
            for c in cs:
                if not (caso == "lider na mao" and c is g):
                    c.lua("WBOT_LigarDesligar()")
            tem = lambda c: sum(v["n"] for v in c.bolsa.values() if v["cid"] == 363)
            if caso == "lider na mao":
                for c in cs:
                    c.cena, c.x, c.y = 2, 468.0, -208.0
            caiu, mortes, t2, entradas, ant, log = None, 0, None, 0, 1, []
            quem = a if caso in ("seguidor morre 2x", "lider na mao") else g
            fim = 330 if caso == "3 minutos" else 300
            saiu, sozinho, hp0 = None, 0, boa.hp
            while w.t < fim and (g.L.eval("WBOT.ligado") or caso == "lider na mao"):
                w.passo(0.2)
                if g.cena == 2 and a.cena == 1 and entradas == 1:
                    sozinho += 0.2
                    r.checa(boa.hp == hp0, "") if boa.hp != hp0 else None
                if quem.cena != ant:
                    log.append((round(w.t), quem.cena, tem(quem)))
                    entradas += quem.cena == 2
                    ant = quem.cena
                if fada and caso != "com fada" and caiu is None and all(c.cena == 2 for c in cs):
                    caiu, fada.fora = w.t, True
                if caiu and caso in ("2 mortes", "2 mortes com pocao", "acaba depois", "seguidor morre 2x", "lider na mao") and mortes < 2 and w.t > caiu + 66 + 25 * mortes and not quem.morto and quem.cena == 2:
                    quem.morto, quem.hp, quem.destino = True, 0, None
                    mortes += 1
                if caiu and caso == "seguidor morre 2x" and mortes == 2 and w.t > caiu + 100:
                    for m in w.mobs.values():          # a luta em curso acaba; a outra cobra continua la
                        if m.aggro and m.dano_de and sum(k.vivo for k in w.mobs.values()) == 2:
                            m.hp = min(m.hp, 50)
                if mortes == 2 and t2 is None and not quem.morto and w.t > caiu + 100:
                    t2 = w.t                           # v3.14: 15 de 20 pocoes: nao sai; a pocao acaba depois = sai
                    if caso == "acaba depois":
                        for v in a.bolsa.values():
                            if v["cid"] == 363:
                                v["n"] = 5
                if caso == "2 mortes com pocao" and t2 and w.t > t2 + 25:
                    for c in cs:                       # no simulador a vida nao enche sozinha
                        c.hp = c.maxhp
                    for m in w.mobs.values():
                        m.hp = min(m.hp, 50)
                if caso == "3 minutos" and saiu is None:
                    g.hp = int(g.maxhp * 0.4)
                if caiu and saiu is None and quem.cena == 1:
                    saiu = w.t
                if saiu and w.t > saiu + 90:
                    break
            st = str(g.L.eval("SIM_WIDGET('lbEstado')._texto"))
            info = "%s | compras %s %s | %s" % (log, [(round(z[0]), z[2]) for z in g.comprados], [(round(z[0]), z[2]) for z in a.comprados], st)
            if caso == "antes":
                r.checa(log and log[0][2] >= 20 and tem(a) >= 20, "antes de entrar os dois compraram ate 20 (%s)" % info)
                r.checa(entradas == 1 and not g.L.eval("WBOT.ligado"), "fez a cave uma vez e terminou")
            elif caso == "na frente":
                r.checa(log and log[0][0] < 15 and a.comprados and a.comprados[0][0] > log[0][0], "o lider entrou enquanto o outro comprava (%s)" % info)
                r.checa(sozinho > 5 and tem(a) >= 18 and not g.L.eval("WBOT.ligado"), "esperou la dentro %.0f s sem comecar; o outro entrou com as pocoes e fizeram a cave" % sozinho)
            elif caso == "com fada":
                r.checa(not g.comprados and not a.comprados and entradas == 1, "com fada no time: nada muda (%s)" % info)
            elif caso == "sem dinheiro":
                r.checa(tem(g) == 4 and len(log) <= 4 and not g.L.eval("WBOT.ligado"), "loja nao vendeu: nao fica preso, termina (%s)" % info)
            elif caso == "termina":
                r.checa(tem(g) >= 20 and tem(a) >= 20 and entradas == 1 and saiu, "a fada caiu na cave: terminou, e so depois comprou (%s)" % info)
            elif caso == "2 mortes com pocao":
                r.checa(entradas == 1 and saiu and t2 and saiu > t2 + 25, "2 mortes com 15 de 20: nao saiu, terminou a cave (%s)" % info)
                r.checa(tem(g) >= 20 and tem(a) >= 20, "e no fim os dois completaram")
            elif caso == "acaba depois":
                r.checa(saiu and t2 and saiu > t2 and entradas == 2 and tem(g) == 20 and tem(a) == 20, "a pocao de quem segue baixou da metade depois: o time saiu, completou e voltou (%s)" % info)
            elif caso == "lider na mao":
                r.checa(tem(a) == 20 and saiu and saiu > caiu + 85 and not g.comprados, "lider na mao: quem segue sai depois da 2a morte e compra (%s)" % info)
            else:
                r.checa(saiu is not None and tem(g) == 20 and tem(a) == 20, "%s: o time saiu e cada um completou 20 (%s)" % (caso, info))
                r.checa(entradas == 2, "%s: voltou para a cave (%d entradas)" % (caso, entradas))
                if caso == "3 minutos":
                    r.checa(saiu and saiu - caiu > 200, "3 minutos: so saiu %.0f s depois da queda (60 + 180)" % ((saiu or 0) - caiu))
                else:
                    r.checa(saiu and saiu > caiu + 88 and quem.mortes_char == 2, "%s: so depois da 2a morte, revivendo sozinho no Cave mode" % caso)
            checa_erros(r, cs)
        finally:
            w.fechar()
    return r


def sem_fada_na_frente(): return _sem_fada(("na frente",))
def sem_fada_antes(): return _sem_fada(("antes", "com fada"))
def sem_fada_termina(): return _sem_fada(("termina", "sem dinheiro"))
def sem_fada_duas_mortes(): return _sem_fada(("2 mortes",))
def sem_fada_mortes_com_pocao(): return _sem_fada(("2 mortes com pocao",))
def sem_fada_acaba_depois(): return _sem_fada(("acaba depois",))
def sem_fada_seguidor(): return _sem_fada(("seguidor morre 2x",))
def sem_fada_tres_minutos(): return _sem_fada(("3 minutos",))
def sem_fada_lider_na_mao(): return _sem_fada(("lider na mao",))

def sem_fada_preso_na_cave():
    """v3.22 (Char, 31/12): quem segue ficou na cave pedindo pocao e nao sai para comprar (Hold, ou preso): o lider
    entrava e saia a cada minuto, sem fim."""
    r = Relatorio("Time sem fada: seguidor preso na cave nao faz o lider entrar e sair")
    for caso in ("hold", "preso"):
        w = _guilda_mundo(3220)
        try:
            w.add_item(363, "Healing Potion (lvl 5)", 20, contavel=True, mx=99, init=5)
            w.add_mob(146, "Elite Jungle King Boa", 2, 440, -207, hp=90000, dano=1, agressivo=0)
            base = {"WBotPotQtd": "20", "WBotEsperaTime": "0"}
            g = _guilda_char(w, "Guia", dict(base, WBotCaveRun="2G"), token=False, x=-172.0, y=-215.0)
            a = _guilda_char(w, "SegA", dict(base, WBotFollow="1", WBotFollowAlvo="1", WBotFollowWaitOn="0"), token=False, x=-174.0, y=-215.0)
            w.formar_time("Guia", ["Guia", "SegA"])
            for c, n in ((g, 20), (a, 4)):
                c.lua(w.lua_bolsa_dados())
                c.lua("WBOT_POT_ITEM_O = {[363]={'Healing Potion',1,1}}; WBOT_POT_LOJA_O = {}; WBOT_POT_ITEM_N, WBOT_POT_LOJA_N = WBOT_POT_ITEM_O, {}")
                c.dar_item(363, n=n)
                c.lua("SIM_CAMPO('ebPotQtd', '20'); local b = SIM_WIDGET('btShortcut5'); b._dados = {EV_UI_SHORTCUT_TYPE_KEY = 'EV_SHORTCUT_OBJECT_ITEM', "
                      "EV_UI_SHORTCUT_CLASSID_KEY = 363, EV_UI_SHORTCUT_OBJECTID_KEY = 999}")
            a.cena, a.x, a.y = 2, 468.0, -208.0
            for c in (g, a):
                c.lua("WBOT_LigarDesligar()")
            if caso == "hold":
                a.lua("WBOT.segura = {c = 2, x = 468, y = -208, de = 'Guia', ini = WBOT.ini}")
            ent, ant, t0 = 0, 1, None
            while w.t < 330:
                w.passo(0.2)
                a.hp = int(a.maxhp * 0.4)
                a.cena, a.x, a.y, a.destino = 2, 468.0, -208.0, None      # nao sai de la
                if caso == "preso":
                    a.lua("WBOT_SfS().pedido = 'HP took more than 3 minutes to fill'")
                if g.cena != ant:
                    ent += g.cena == 2
                    ant = g.cena
                    t0 = w.t
            st = "%s | %s" % (g.L.eval("SIM_WIDGET('lbEstado')._texto"), g.L.eval("WBOT.ligado"))
            r.checa(ent <= (1 if caso == "hold" else 2) and "Cave done" in st, "%s: o lider entrou %d vez(es) em 5 min e terminou a cave (desde %s s) %s" % (caso, ent, t0, st))
            if caso == "hold":
                r.checa(a.L.eval("WBOT_SfS().pedido == nil"), "hold: parado com pouca vida nao pede para sair")
            checa_erros(r, [g, a])
        finally:
            w.fechar()
    return r


def _pt_arquivos(w, times, ativo):
    """wbot_times.txt (painel) e wbot_time_ativo.txt (WBOT.bat). times = [(id, nome, lider, acao, [personagens])];
    ativo = {personagem: (id, chama, acao)}"""
    import time as _t
    agora = w.__dict__.setdefault("pt_base", int(_t.time()))
    with open(os.path.join(w.dir, "wbot_times.txt"), "w") as f:
        for i, (ident, nome, lider, acao, ps) in enumerate(times):
            f.write("T\t%s\t%s\t%d\t%s\t%s\n" % (ident, nome, i + 1, lider, acao))
            for p in ps:
                f.write("M\tc%s\t\t%s\n" % (p, p))
    with open(os.path.join(w.dir, "wbot_time_ativo.txt"), "w") as f:
        for p, (ident, chama, acao) in ativo.items():
            f.write("\t%s\t%s\t%d\t%d\n" % (p, ident, agora + chama, agora + acao))


def _pt_segue(c):
    return c.lua("return WBOT_FollowLigado() and WBOT.ligado and WBOT.followPessoa and WBOT.followPessoa.nome or 'nao'")


def time_do_painel():
    """v3.4 (pedido do usuario: montar o time dentro do jogo): os personagens que o painel mandou entrar se juntam com o
    lider escolhido, em Free, e seguem ele; o lider fica parado. Vale sem Team memory e sem nunca terem sido do mesmo time."""
    r = Relatorio("Time do painel: monta no jogo, lider certo, Free, seguir")
    w = sim.Mundo(3401)
    try:
        l, a, b = [w.add_char(n, x=4 * i, campos=CAMPOS, cfg={"WBotTMemOn": "0"}) for i, n in enumerate(("Char30", "Ana", "Beto"))]
        _pt_arquivos(w, [("7", "TEAM 1", "Char30", "segue", ["Ana", "Char30", "Beto"])], {n: ("7", 0, 0) for n in ("Char30", "Ana", "Beto")})
        l.desligado = b.desligado = l.fora = b.fora = True
        _mt_entrar(a)
        sim.rodar(w, 25)
        r.checa(a.time is None and not w.convites and not a.lua("return WBOT.ligado"), "membro sozinho espera o lider, parado")
        _mt_entrar(l)
        t0 = w.t
        sim.rodar(w, 25)
        c = [t for t, q, n in w.convites if n == "Ana" and q == "Char30"]
        r.checa(c and 10 <= c[0] - t0 <= 20 and a.time and l.lider == "Char30", "o lider chama %.0f s depois de entrar" % (c[0] - t0 if c else -1))
        r.checa(_pt_segue(a) == "Char30" and not l.lua("return WBOT.ligado"), "membro segue o lider; o lider fica parado (%s)" % _pt_segue(a))
        _mt_entrar(b)
        sim.rodar(w, 30)
        r.checa(l.time and sorted(l.time) == ["Char30", "Ana", "Beto"] and _pt_segue(b) == "Char30", "quem entra depois tambem (%s, %s)" % (l.time, _pt_segue(b)))
        r.checa(_mt_free(l) and set(_mt_free(l)) == {"WBOTF1"} and not _mt_free(a), "Pick Mode Free (%s)" % _mt_free(l))
        # o jogador muda o bot de um: "Complete team" nao mexe nele; quem saiu na mao volta a ser chamado
        a.lua("WBOT_SetCfg('WBotFollow', '0'); WBOT_FollowCarregar()")
        b.time = b.lider = None
        l.time = a.time = ["Char30", "Ana"]
        n = len(w.convites)
        sim.rodar(w, 45)
        r.checa(b.time is None and len(w.convites) == n, "saiu na mao: ninguem chama")
        _pt_arquivos(w, [("7", "TEAM 1", "Char30", "segue", ["Ana", "Char30", "Beto"])], {n: ("7", 60, 0) for n in ("Char30", "Ana", "Beto")})
        sim.rodar(w, 35)
        r.checa(b.time and len(b.time) == 3, "clique novo no painel: volta para o time (%s)" % b.time)
        r.checa(a.lua("return WBOT_FollowLigado()") is not True, "o Follow que o jogador desligou continua desligado")
        checa_erros(r, [l, a, b])
    finally:
        w.fechar()
    return r


def time_do_painel_sem_clique():
    """v3.7 (pedido do usuario): quem esta num time do painel se junta mesmo sem ter entrado pelo ENTER TEAM; "Form team" refaz."""
    r = Relatorio("Time do painel: sem clique, e Form team")
    w = sim.Mundo(3701)
    try:
        l, a, b = [w.add_char(n, x=4 * i, campos=CAMPOS, cfg={"WBotTMemOn": "0"}) for i, n in enumerate(("Char30", "Ana", "Beto"))]
        T = [("7", "TEAM 1", "Char30", "segue", ["Ana", "Char30", "Beto"])]
        _pt_arquivos(w, T, {})
        for c in (l, a, b):
            _mt_entrar(c)
        sim.rodar(w, 60)
        r.checa(l.time and sorted(l.time) == ["Char30", "Ana", "Beto"] and l.lider == "Char30", "ninguem clicou: o time se forma ao logar (%s)" % l.time)
        r.checa(_pt_segue(a) == "nao" and not a.lua("return WBOT.ligado"), "e o bot de cada um fica como estava")
        # outro capitao, sem clique: a lideranca nao e mexida
        for c in (l, a, b):
            c.lider = "Ana"
        sim.rodar(w, 20)
        r.checa(l.lider == "Ana", "sem clique a lideranca fica com quem esta")
        # todos saem; ninguem e chamado ate o botao
        for c in (l, a, b):
            c.time = c.lider = None
        n = len(w.convites)
        sim.rodar(w, 60)
        r.checa(l.time is None and len(w.convites) == n, "sairam do time: ninguem e chamado sozinho")
        for c in (l, a, b):
            _pt_recarrega(c)
        sim.rodar(w, 25)
        r.checa(l.time is None, "-wbotr nao conta como login")
        _pt_arquivos(w, T, {n: ("7", int(w.t), 0) for n in ("Char30", "Ana", "Beto")})
        _pt_zero(w)
        sim.rodar(w, 60)
        r.checa(l.time and len(l.time) == 3 and l.lider == "Char30", "Form team: todos de volta (%s, lider %s)" % (l.time, l.lider))
        r.checa(_pt_segue(a) == "nao", "sem mexer no bot")
        # espalhados: Ana e Beto num time, Char30 com alguem de fora
        z = w.add_char("Zeca", x=20, campos=CAMPOS)
        _mt_entrar(z)
        for c in (l, a, b, z):
            c.time = c.lider = None
        w.formar_time("Ana", ["Ana", "Beto"])
        w.formar_time("Zeca", ["Zeca", "Char30"])
        sim.rodar(w, 20)
        r.checa(len(l.time) == 2 and len(a.time) == 2, "noutro time: fica, sem clique")
        _pt_arquivos(w, T, {n: ("7", int(w.t) + 500, 0) for n in ("Char30", "Ana", "Beto")})
        _pt_zero(w)
        sim.rodar(w, 90)
        r.checa(l.time and sorted(l.time) == ["Char30", "Ana", "Beto"] and l.lider == "Char30", "Form team junta quem estava em times diferentes (%s, lider %s)" % (l.time, l.lider))
        # Enter alone
        for c in (l, a, b):
            c.time = c.lider = None
            _mt_sair(w, c)
        _pt_arquivos(w, T, {"Beto": ("-", int(w.t) + 900, 0)})
        _pt_zero(w)
        for c in (l, a, b):
            _mt_entrar(c)
        sim.rodar(w, 60)
        r.checa(l.time and sorted(l.time) == ["Char30", "Ana"] and b.time is None, "Enter alone fica sem time (%s, %s)" % (l.time, b.time))
        checa_erros(r, [l, a, b])
    finally:
        w.fechar()
    return r


def mundos_separados():
    """v3.8 (pedido do usuario): o mesmo nome em dois mundos: cfg e arquivos separados; login na mao acha o mundo."""
    import time as _t
    r = Relatorio("Mundos: cfg e arquivos separados para o mesmo nome")
    w = sim.Mundo(3801)
    p = lambda n: os.path.join(w.dir, n)
    try:
        a = w.add_char("Char30", x=0, campos=CAMPOS, cfg={"WBotEntraMundo": "Ruby Lotus (NEW)", "WBotLoot": "1", "WBotQPonto": "1,5,5", "WBotQSel": "12"})
        a.carregar()
        a.lua('WLOGIN_MUNDO_ATUAL = "Ruby Lotus (NEW)"')
        a.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 5)
        r.checa(os.path.exists(p("wbot_Char30@Ruby_Lotus.cfg")) and os.path.exists(p("wbot_luta_Char30@Ruby_Lotus.txt")), "arquivos com o mundo (%s)" % [x for x in os.listdir(w.dir) if "Char30" in x])
        r.checa(a.lua("return WBOT_GetCfg('WBotQPonto')") == "1,5,5" and a.lua("return WBOT_GetCfg('WBotLoot')") == "1", "no mundo dele: comeca com o cfg de antes, inteiro")
        # outro client, outro mundo, mesmo nome
        b = w.add_char("Char30_", x=0, campos=CAMPOS)
        b.carregar()
        b.lua('local r = uiGetMyInfo; uiGetMyInfo = function(k) if k == "Role" then return "Char30", 1 end return r(k) end; WLOGIN_MUNDO_ATUAL = "White Horse"')
        sim.rodar(w, 4)
        r.checa(b.lua("return WBOT_GetCfg('WBotLoot')") == "1" and b.lua("return WBOT_CFG.v.WBotQPonto") is None and b.lua("return WBOT_CFG.v.WBotQSel") is None,
                "noutro mundo: ficam as opcoes, saem o ponto de caca e as quests")
        b.lua("WBOT_SetCfg('WBotLoot', '0')")
        sim.rodar(w, 3)
        r.checa(a.lua("return WBOT_GetCfg('WBotLoot')") == "1" and "WBotLoot=0" in open(p("wbot_Char30@White_Horse.cfg")).read(), "mudar num mundo nao muda no outro")
        r.checa(b.lua("return WBOT_FollowArq('Ana')") != a.lua("return WBOT_FollowArq('Ana')"), "arquivos do time tambem")
        # login na mao: o mundo vem do WBOT.bat; parado e velho nao vale; dois mundos com o mesmo nome = pela ficha
        c = w.add_char("Char16", x=5, campos=CAMPOS, cfg={"WBotLoot": "1"})
        open(p("wbot_no_jogo.txt"), "w").write("H\t%d\nF\t\tAlguem\tWhite Horse\n" % (_t.time() - 300))
        c.carregar()
        sim.rodar(w, 4)
        r.checa(c.lua("return WBOT_CFG.dono") == "Char16", "arquivo velho nao vale")
        c.lua('WCONTA = {ficha = "F2"}')
        open(p("wbot_no_jogo.txt"), "w").write("H\t%d\nF\tF1\tAlguem\tWhite Horse\nF\tF2\tAlguem\tRuby Lotus (NEW)\n" % _t.time())
        sim.rodar(w, 5)
        r.checa(c.lua("return WBOT_CFG.dono") == "Char16@Ruby_Lotus" and c.lua("return WBOT_GetCfg('WBotLoot')") == "1", "achou o mundo pela ficha e trocou de cfg (%s)" % c.lua("return WBOT_CFG.dono"))
        checa_erros(r, [a, b, c])
    finally:
        w.fechar()
    return r


def rotina_encanta():
    """v3.8: tarefas Enhance / Warehouse / Keeper da lista "On start"."""
    r = Relatorio("On start: tarefa Enhance, Warehouse separada")
    w, (l, a, b), entrar = _rot_mundo(3802, [("wh", 1), ("enc", 1)])
    try:
        for c in (l, a, b):
            entrar(c)
            c.lua("""ENC = 0; WBOT_EncForcar = function(m) if m == "team list" then ENC = ENC + 1; WBOT.enc.forcar, WBOT.enc.forcarIni, ENCT = true, 1, WBOT.relogio end end
                     WBOT_EncTick = function() if ENCT and WBOT.relogio - ENCT > 12 then WBOT.enc.forcar, ENCT = nil, nil end end""")
        sim.rodar(w, 190)
        n = [c.lua("return ENC") for c in (l, a, b)]
        r.checa(n == [1, 1, 1], "cada um encanta uma vez (%s)" % n)
        r.checa("List done" in _rot_txt(w), "a lista acaba depois de todos (%s)" % _rot_txt(w))
        checa_erros(r, [l, a, b])
    finally:
        w.fechar()
    return r


def _pt_zero(w):
    """acao "0" (so o botao Form team)"""
    arq = os.path.join(w.dir, "wbot_time_ativo.txt")
    ls = [l.split("\t") for l in open(arq).read().splitlines()]
    open(arq, "w").write("".join("\t".join(l[:4] + ["0"]) + "\n" for l in ls))


def _pt_recarrega(c):
    """-wbotr: o mesmo Lua do jogo carrega o arquivo de novo"""
    src = open(sim.BUNDLE, "rb").read().decode("latin-1")
    c.L.globals().SIM_CARREGAR(src, "@" + os.path.join(c.mundo.dir, "frm_wbot.lua").replace("\\", "/"))


def time_troca_lider_na_mao():
    """v3.18 (usuario: "quero mudar manualmente o lider mas nao consigo, nem pelo jogo e nem pelo painel"; log do Char30 30/12
    11:59: o bot de quem recebeu a lideranca a devolvia ao lider do painel em 4 s)."""
    r = Relatorio("Time do painel: trocar o lider na mao, pelo painel e pelo botao Leader")
    w = sim.Mundo(3180)
    try:
        cs = l, a, b = [w.add_char(n, x=4 * i, campos=CAMPOS, cfg={"WBotTMemOn": "0"}) for i, n in enumerate(("Char30", "Ana", "Beto"))]
        time = [("7", "TEAM 1", "Char30", "segue", ["Ana", "Char30", "Beto"])]
        _pt_arquivos(w, time, {n: ("7", 0, 0) for n in ("Char30", "Ana", "Beto")})
        for c in cs:
            _mt_entrar(c)
        sim.rodar(w, 35)
        r.checa(l.lider == "Char30" and _pt_segue(a) == "Char30", "o painel monta com o Char30")
        for c in cs:                       # o jogador passa a lideranca pelo menu do jogo
            c.lider = "Ana"
        sim.rodar(w, 25)
        r.checa(l.lider == "Ana", "trocou no jogo: fica (%s)" % l.lider)
        _mt_entrar(a)
        sim.rodar(w, 25)
        r.checa(l.lider == "Ana", "e continua depois do -wbotr (%s)" % l.lider)
        a.lua("WBOT_SetCfg('WBotFollow', '0'); WBOT_FollowCarregar()")
        # clique no lider do painel, com o time no jogo
        arq = os.path.join(w.dir, "wbot_times.txt")
        import time as _t

        def painel(quem):
            t = open(arq).read().split("\n")
            t[0] = "T\t7\tTEAM 1\t1\t%s\tsegue\t%d" % (quem, int(_t.time()))
            open(arq, "w").write("\n".join(t))
        painel("Beto")
        sim.rodar(w, 15)
        r.checa(l.lider == "Beto", "clique no painel: muda no jogo (%s)" % l.lider)
        r.checa(_pt_segue(b) == "nao" and not b.lua("return WBOT.ligado"), "o novo lider para de seguir")
        r.checa(l.lua("return WBOT.ligado") is not True and _pt_segue(l) == "nao", "o antigo, parado, continua parado")
        # botao Leader do menu ao lado do retrato
        i = next(k for k in (1, 2, 3, 4) if b.lua("local _,_,_,_,_,_,n = uiTeamGetMemberInfo(%d); return n" % k) == "Char30")
        l.lua("WBOT.tmNome = WBOT.tmNome or {}; for k = 1, 4 do local _,_,_,_,_,_,n = uiTeamGetMemberInfo(k); WBOT.tmNome[k] = n end; WBOT_TmClique(1, 11)")
        sim.rodar(w, 3)
        r.checa(b.lider == "Beto", "quem nao e lider nao passa")
        b.lua("WBOT.tmNome = WBOT.tmNome or {}; WBOT.tmNome[%d] = 'Char30'; WBOT_TmClique(%d, 11)" % (i, i))
        sim.rodar(w, 25)
        r.checa(b.lider == "Char30", "botao Leader: passa e fica (%s)" % b.lider)
        # v3.20: a lider atual entrou por "Enter alone" (id "-"): fora do time do painel, mas o clique em Leader vale
        at = os.path.join(w.dir, "wbot_time_ativo.txt")
        agora = int(_t.time())
        for c in cs:
            c.lider = "Ana"
        L_ = [x for x in open(at).read().split("\n") if x and "\tAna\t" not in x]
        open(at, "w").write("\n".join(L_ + ["\tAna\t-\t%d\t0" % (agora + 5)]) + "\n")
        t = open(arq).read().split("\n")
        t[0] = "T\t7\tTEAM 1\t1\tBeto\tsegue\t%d" % (agora - 50)
        open(arq, "w").write("\n".join(t))
        _mt_entrar(a)
        sim.rodar(w, 20)
        r.checa(a.lider == "Ana" and a.lua("return WBOT_PTLer(WBOT_Agora()) == nil"), "Enter alone depois do clique: continua sozinha")
        t[0] = "T\t7\tTEAM 1\t1\tBeto\tsegue\t%d" % (agora + 10)
        open(arq, "w").write("\n".join(t))
        sim.rodar(w, 15)
        r.checa(a.lider == "Beto", "clique em Leader depois do Enter alone: passa (%s)" % a.lider)
        checa_erros(r, cs)
    finally:
        w.fechar()
    return r


def time_do_painel_lider_e_acao():
    r = Relatorio("Time do painel: troca o lider, so montar, memoria antiga nao atrapalha")
    w, (l, a, b) = _mt_mundo(3402)             # Char30 lidera e a memoria dos tres diz Char30
    try:
        r.checa(l.lider == "Char30", "comeca com o Char30")
        _pt_arquivos(w, [("9", "Farm", "Ana", "nada", ["Char30", "Ana", "Beto"])], {n: ("9", 0, 0) for n in ("Char30", "Ana", "Beto")})
        sim.rodar(w, 25)
        r.checa(l.lider == "Ana" and a.lider == "Ana", "lideranca passa para a lider do painel (%s)" % l.lider)
        r.checa(_pt_segue(l) == "nao" and _pt_segue(b) == "nao", "'only form the team': o bot de cada um fica como estava")
        n = len([e for e in l.L.globals().SIM_EV.values() if str(e).startswith("WBOTZ")])
        r.checa(1 <= n <= 3, "pedido uma vez (%d)" % n)
    finally:
        w.fechar()
    # time do painel com outras pessoas que a memoria
    w = sim.Mundo(3403)
    try:
        cs = [w.add_char(n, x=3 * i, campos=CAMPOS) for i, n in enumerate(("Char30", "Ana", "Beto", "Caio"))]
        for c in cs:
            _mt_entrar(c)
        w.formar_time("Char30", ["Char30", "Ana"])
        sim.rodar(w, 45)
        for c in cs:
            _mt_sair(w, c)
        _pt_arquivos(w, [("1", "A", "Caio", "segue", ["Caio", "Ana"]), ("2", "B", "Beto", "segue", ["Beto", "Char30"])],
                     {"Caio": ("1", 0, 0), "Ana": ("1", 0, 0), "Beto": ("2", 0, 0), "Char30": ("2", 0, 0)})
        for c in cs:
            _mt_entrar(c)
        sim.rodar(w, 45)
        l, a, b, d = cs
        r.checa(a.time and sorted(a.time) == ["Ana", "Caio"] and a.lider == "Caio" and l.time and sorted(l.time) == ["Char30", "Beto"] and l.lider == "Beto",
                "dois times do painel ao mesmo tempo (%s / %s)" % (a.time, l.time))
        r.checa(_pt_segue(a) == "Caio" and _pt_segue(l) == "Beto", "cada um segue o seu lider (%s, %s)" % (_pt_segue(a), _pt_segue(l)))
        checa_erros(r, cs)
    finally:
        w.fechar()
    return r

def _rot_lista(w, ident, tarefas):
    """acrescenta a lista "On start" ao time do wbot_times.txt"""
    arq = os.path.join(w.dir, "wbot_times.txt")
    t = open(arq).read().split("\n")
    i = next(k for k, l in enumerate(t) if l.startswith("T\t%s\t" % ident)) + 1
    while i < len(t) and t[i].startswith("M\t"):
        i += 1
    t[i:i] = ["R\t%s\t%d" % x for x in tarefas]
    open(arq, "w").write("\n".join(t))


def _rot_txt(w, nome="Char30"):
    try:
        l = open(os.path.join(w.dir, "wbot_rot_%s.txt" % nome)).read().split("\n")
        return l[1] if len(l) > 1 else ""
    except OSError:
        return ""


def _rot_cmd(w, cmd, n):
    import time as _t
    with open(os.path.join(w.dir, "wbot_rotcmd_7.txt"), "w") as f:
        f.write("%d\t%s\n" % (int(_t.time()) + n, cmd))


# caves e quest de guilda de mentira: 15 s por volta (as de verdade tem cenarios proprios)
_ROT_CAVE = """
FEITO = {}
WBOT_CaveRun = function(agora)
  local r = WBOT.caveRun
  if r.t0 == nil then r.t0 = agora; table.insert(FEITO, r.nome .. "/" .. r.modoNome .. "/" .. (WBOT_GetCfg("WBotGqPega") or "") .. (WBOT_GetCfg("WBotGqRepu") or "") .. (WBOT_GetCfg("WBotCaveReset") or "")) end
  WBOT_Estado("cave")
  if agora - r.t0 > 15 then
    r.voltas, r.t0 = r.voltas + 1, agora
    if r.kill then WBOT_Desligar("Guild quest: daily limit") elseif r.rotN and r.voltas >= r.rotN then WBOT_Desligar("Team list: runs done") end
  end
  return true
end
function DIA() return DIA_HOJE or "2026-12-30" end
WBOT_DiaHoje = function() return DIA(), "10:00", true end
"""


def _rot_mundo(semente, tarefas, ponto=True):
    w = sim.Mundo(semente)
    w.add_item(101, "White Robe", 3)
    w.add_item(202, "Blue ID", 100)
    w.add_npc(9500, "Grocer", 1, 30, 0)["func"] = ["shop"]
    w.add_npc(9501, "Warehouse Man", 1, 20, 0)["func"] = ["bank"]
    cs = []
    for i, n in enumerate(("Char30", "Ana", "Beto")):
        c = w.add_char(n, x=4 * i, campos=CAMPOS, cfg={"WBotVendeK": "3:0", "WBotBolsaOn": "1", "WBotBancoOn": "1", "WBotBanco": "1:202", "WBotFollow": "1" if n == "Char30" else "0", **({"WBotQPonto": "1,80,0"} if ponto and n == "Char30" else {})})
        cs.append(c)
        c.desligado = c.fora = True
    if ponto:
        pass
    _pt_arquivos(w, [("7", "TEAM 1", "Char30", "segue", ["Char30", "Ana", "Beto"])], {n: ("7", 0, 0) for n in ("Char30", "Ana", "Beto")})
    _rot_lista(w, "7", tarefas)

    def entrar(c, itens=(101, 202)):
        _mt_entrar(c)
        c.lua(w.lua_bolsa_dados())
        c.lua(_ROT_CAVE)
        for x in itens:
            c.dar_item(x, cor=0) if x == 101 else c.dar_item(x)
    return w, cs, entrar


def recarga_janela_aberta():
    """v3.15 (pedido do usuario): -wbotr com a janela aberta = continua aberta, na mesma aba, minimizada ou nao; fechada fica
    fechada. O client so reaplica o XML (janela escondida, paginas escondidas) e nao roda o Lua de novo."""
    r = Relatorio("-wbotr: a janela aberta continua aberta")
    w = sim.Mundo(3151)
    try:
        c = w.add_char("Jan", campos=CAMPOS)
        c.carregar()
        src = open(sim.BUNDLE, "rb").read().decode("latin-1")
        cam = os.path.join(w.dir, "frm_wbot.lua").replace("\\", "/")
        c.L.globals().SRC_, c.L.globals().CAM_ = src, "@" + cam
        c.lua("""WBOT_FORM_OBJ = uiGetglobal('layWorld.frmWBot'); CARGAS = 0
            dofile = function() CARGAS = CARGAS + 1; SIM_CARREGAR(SRC_, CAM_) end
            ENV_ = uiSendTestEvent
            uiSendTestEvent = function(e) if e == 'WBOTR' then WBOT_FORM_OBJ:Hide(); for _, p in ipairs(WBOT_PAGINAS) do SIM_WIDGET(p[2]):Hide() end return end return ENV_(e) end""")
        vis = lambda n: bool(c.L.eval("SIM_WIDGET('%s'):getVisible() == true" % n))
        sim.rodar(w, 2)
        c.lua("if not WBOT_Form():getVisible() then WBOT_Alternar() end; WBOT_Pagina('team')")
        for passo in ("aberta", "minimizada", "fechada"):
            if passo == "minimizada":
                c.lua("WBOT_Minimizar()")
            if passo == "fechada":
                c.lua("WBOT_Minimizar(); WBOT_Alternar()")
            n = c.lua("return CARGAS")
            c.lua("WBOT_ActRecarregar()")
            sim.rodar(w, 1.4)
            if passo != "fechada":
                r.checa(c.lua("return CARGAS") == n + 1 and vis("frmWBot"), "%s: recarregou e continua na tela em 1,4 s" % passo)
            sim.rodar(w, 4)
            r.checa(c.lua("return CARGAS") == n + 1, "%s: uma carga so" % passo)
            if passo == "aberta":
                r.checa(vis("wbTeam") and vis("btLigar") and not vis("wbQuest") and not vis("btMax"), "na mesma aba (Team)")
            elif passo == "minimizada":
                r.checa(not vis("wbTeam") and not vis("btLigar") and vis("lbEstadoMin"), "minimizada continua minimizada")
                c.lua("WBOT_Minimizar()")
                r.checa(vis("wbTeam") and vis("btLigar") and vis("lbFundo"), "e abre inteira no +")
                c.lua("WBOT_Minimizar()")
            else:
                r.checa(not vis("frmWBot"), "fechada continua fechada")
        import xml.etree.ElementTree as ET
        f = [e for e in ET.parse(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "src", "frm_wbot.xml")).iter("Form") if e.get("Name") == "frmWBot"][0]
        esc = {e.get("Name") for e in f if e.get("Show") == "false"}
        r.checa(not [n for n in c.L.eval("WBOT_CORPO").values() if n in esc and not n.startswith("wb")], "nenhum controle do corpo comeca escondido")
        checa_erros(r, [c])
    finally:
        w.fechar()
    return r


def recarga_pelo_painel():
    """v3.6: o pedido do painel recarrega como o -wbotr: ligado volta ligado, parado volta parado; um por vez; velho nao vale."""
    import time as _t
    r = Relatorio("Reload bot pelo painel")
    w = sim.Mundo(3601)
    try:
        cs = [w.add_char(n, x=5 * i, campos=CAMPOS) for i, n in enumerate(("Lig", "Par", "Vel"))]
        for c in cs:
            c.carregar()
            c.lua("REC = 0; WBOT_ActRecarregar = function() REC = REC + 1 end")
        cs[0].lua("WBOT_LigarDesligar()")
        sim.rodar(w, 3)
        agora = int(_t.time())
        for n, t, d in (("Lig", agora, 0), ("Par", agora, 30), ("Vel", agora - 300, 0)):
            open(os.path.join(w.dir, "wbot_recarga_%s.txt" % n), "w").write("%d\t%d\n" % (t, d))
        sim.rodar(w, 6)
        r.checa(cs[0].lua("return REC") == 1, "recarrega uma vez (%s)" % cs[0].lua("return REC"))
        r.checa(cs[1].lua("return REC") == 0 and os.path.exists(os.path.join(w.dir, "wbot_recarga_Par.txt")), "o seguinte espera a vez")
        r.checa(cs[2].lua("return REC") == 0 and not os.path.exists(os.path.join(w.dir, "wbot_recarga_Vel.txt")), "pedido velho nao vale")
        checa_erros(r, cs)
    finally:
        w.fechar()
    return r


def rotina_completa():
    """v3.5 (pedido do usuario): lista "On start": cada um arruma os itens, faltando um os outros cacam no ponto do lider,
    ele chega e a lista roda em ordem; o cfg do lider nao muda."""
    r = Relatorio("On start: arruma, espera cacando, lista em ordem")
    w, (l, a, b), entrar = _rot_mundo(3501, [("g2r", 1), ("c:5F", 2), ("sell", 1), ("hunt", 1)])
    try:
        entrar(l)
        entrar(a)
        sim.rodar(w, 60)
        ordem = [v["cid"] for v in l.banco.values()], [v for v in l.vendidos]
        r.checa(202 in ordem[0] and len(l.vendidos) == 1 and len(a.vendidos) == 1, "os que entraram guardam e vendem (%s, %d)" % (ordem[0], len(a.vendidos)))
        sim.rodar(w, 45)
        r.checa("Waiting for Beto (hunting)" in _rot_txt(w), "faltando um: %s" % _rot_txt(w))
        r.checa(l.lua("return WBOT.ligado") is True and abs(l.x - 80) < 25, "o lider caca no ponto marcado (x %.0f)" % l.x)
        r.checa(a.lua("return WBOT_FollowLigado() and WBOT.ligado"), "o membro vai junto, seguindo")
        r.checa(l.lua("return table.getn(FEITO)") == 0, "nenhuma tarefa comecou sem ele")
        entrar(b)
        sim.rodar(w, 45)
        for c in (l, a, b):
            c.dar_item(101, cor=0)
        sim.rodar(w, 30)
        f = list(l.lua("return FEITO").values())
        r.checa(len(b.vendidos) >= 1, "quem chegou arruma os itens antes (%d)" % len(b.vendidos))
        r.checa(f[:1] == ["Snake Cave/Guild quest (kill list)/110"], "1a tarefa: guilda + reputacao (%s)" % f)
        sim.rodar(w, 145)
        f = list(l.lua("return FEITO").values())
        r.checa(f[1:] == ["Rattan Cave/Full cave/001"], "2a: cave 2 vezes, com reset (%s)" % f)
        r.checa([len(c.vendidos) for c in (l, a, b)] == [2, 2, 2], "3a: todos vendem os seus (%s)" % [len(c.vendidos) for c in (l, a, b)])
        r.checa(_rot_txt(w) == "4/4 Hunt" and l.lua("return WBOT.ligado and WBOT.caveRun == nil"), "4a: caca (%s)" % _rot_txt(w))
        disco = open([os.path.join(w.dir, x) for x in os.listdir(w.dir) if x == "wbot_Char30.cfg"][0]).read()
        r.checa("WBotFollow=1" in disco and "WBotCaveRun=2G" not in disco and "WBotGqPega=1" not in disco, "o cfg do lider nao foi mexido")
        # dia novo do servidor
        l.lua("DIA_HOJE = '2026-12-31'")
        sim.rodar(w, 60)
        f = list(l.lua("return FEITO").values())
        r.checa(len(f) >= 3 and f[2].startswith("Snake Cave"), "dia novo: comeca de novo (%s, %s)" % (f, _rot_txt(w)))
        checa_erros(r, [l, a, b])
        logs = open(os.path.join(w.dir, "wbot_follow_Char30.txt"), encoding="latin-1").read() if os.path.exists(os.path.join(w.dir, "wbot_follow_Char30.txt")) else ""
        r.checa("TEAM list: error" not in logs, "sem erro na lista %s" % [x for x in logs.split("\n") if "TEAM list: error" in x][:2])
    finally:
        w.fechar()
    return r


def rotina_comandos():
    r = Relatorio("On start: Stop pausa, Continue / Skip / Restart / Start now, -wbotr continua")
    w, (l, a, b), entrar = _rot_mundo(3502, [("c:5F", 1), ("c:2F", 1), ("c:4F", 1)], ponto=False)
    try:
        entrar(l, ()); entrar(a, ())
        sim.rodar(w, 60)
        r.checa(_rot_txt(w) == "Waiting for Beto" and not l.lua("return WBOT.ligado"), "sem ponto marcado: espera parado (%s)" % _rot_txt(w))
        _rot_cmd(w, "agora", 0)
        sim.rodar(w, 8)
        r.checa(_rot_txt(w).startswith("1/3 Rattan"), "Start now: comeca sem ele (%s)" % _rot_txt(w))
        l.lua("WBOT_LigarDesligar()")
        sim.rodar(w, 20)
        r.checa(_rot_txt(w).startswith("Paused at 1/3") and not l.lua("return WBOT.ligado") and l.lua("return WBOT.cfgPor == nil"), "Stop do jogador pausa (%s)" % _rot_txt(w))
        _rot_cmd(w, "segue", 1)
        sim.rodar(w, 8)
        r.checa(_rot_txt(w).startswith("1/3") and l.lua("return WBOT.caveRun and WBOT.caveRun.nome") == "Rattan Cave", "Continue: a mesma tarefa (%s)" % _rot_txt(w))
        _rot_cmd(w, "pula", 2)
        sim.rodar(w, 8)
        r.checa(_rot_txt(w).startswith("2/3 Snake"), "Skip: a proxima (%s)" % _rot_txt(w))
        # -wbotr no meio da 2a
        l.lua("WBOT_CfgGravar()")
        l.carregar()
        l.lua(_ROT_CAVE)
        sim.rodar(w, 16)
        r.checa(_rot_txt(w).startswith("2/3 Snake") and l.lua("return WBOT.caveRun and WBOT.caveRun.nome") == "Snake Cave", "recarregou: continua na 2a (%s)" % _rot_txt(w))
        sim.rodar(w, 60)
        r.checa(_rot_txt(w) == "List done" and not l.lua("return WBOT.ligado"), "fim da lista: lider parado (%s)" % _rot_txt(w))
        _rot_cmd(w, "zera", 3)
        sim.rodar(w, 20)
        r.checa(_rot_txt(w) == "Waiting for Beto" and l.lua("return WBOT.rot.passo") == 1, "Restart: do comeco, esperando de novo (%s)" % _rot_txt(w))
        checa_erros(r, [l, a])
    finally:
        w.fechar()
    return r


def time_ativo_troca():
    """v3.28 (pedido do usuario: times com personagens repetidos, caixa "Active team"): saem do time atual (mesmo com o lider
    novo sendo o capitao dele e o time cheio) e entram no novo; quem esta em cave troca depois de sair dela."""
    r = Relatorio("Time ativo: troca de time no jogo")
    w = sim.Mundo(3280)
    try:
        cs = [w.add_char(n, x=3 * i, campos=CAMPOS, cfg={"WBotTMemOn": "0"}) for i, n in enumerate(("Char30", "Ana", "Beto", "Caio", "Davi", "Eva", "Fabio"))]
        l, a, b, c, d, e, f = cs
        T = [("1", "TEAM 1", "Char30", "segue", ["Char30", "Ana", "Beto", "Caio", "Davi"]), ("2", "TEAM 2", "Eva", "segue", ["Eva", "Char30", "Ana", "Fabio"])]
        _pt_arquivos(w, T, {n: ("1", 0, 0) for n in T[0][4]} | {n: ("2", -5, -5) for n in ("Eva", "Fabio")})
        for x in cs:
            _mt_entrar(x)
        sim.rodar(w, 60)
        r.checa(l.time and len(l.time) == 5 and _pt_segue(a) == "Char30" and e.time and sorted(e.time) == ["Eva", "Fabio"], "antes: TEAM 1 cheio, TEAM 2 com dois (%s / %s)" % (l.time, e.time))
        a.cena = 2                                                           # Ana dentro da Snake Cave
        arq = os.path.join(w.dir, "wbot_time_ativo.txt")
        t = open(arq).read().split("\n")
        ag = w.pt_base + 100
        t = [x for x in t if x and x.split("\t")[1] not in T[1][4]] + ["\t%s\t2\t%d\t%da" % (n, ag, ag) for n in T[1][4]]
        open(arq, "w").write("\n".join(t) + "\n")
        sim.rodar(w, 60)
        r.checa(l.time and len(l.time) == 5 and "Ana" in l.time and "Eva" not in l.time, "Ana na cave seguindo o Char30: os dois esperam ela sair (%s)" % l.time)
        a.cena, a.x, a.y, a.destino = 1, 3, 0, None
        sim.rodar(w, 60)
        r.checa(a.time and sorted(a.time) == ["Char30", "Ana", "Eva", "Fabio"] and _pt_segue(a) == "Eva", "saiu da cave: troca (%s, %s)" % (a.time, _pt_segue(a)))
        r.checa(l.lider == "Eva" and _pt_segue(l) == "Eva", "o capitao antigo entrou no novo e segue a lider nova (%s, %s)" % (l.lider, _pt_segue(l)))
        r.checa(b.time and sorted(b.time) == ["Beto", "Caio", "Davi"], "os outros do TEAM 1 continuam juntos (%s)" % b.time)
        # depois de pronto, o jogador convida alguem de fora na mao: ninguem sai
        z = w.add_char("Zeca", x=40, campos=CAMPOS)
        for x in (l, a, e, f):
            x.time = ["Char30", "Ana", "Eva", "Fabio", "Zeca"]
        z.time, z.lider = l.time, "Eva"
        sim.rodar(w, 40)
        r.checa(len(l.time) == 5 and len(e.time) == 5, "time pronto: convidado de fora nao desfaz (%s)" % l.time)
        checa_erros(r, cs)
    finally:
        w.fechar()
    return r


def time_do_painel_em_varios():
    """v3.23: o mesmo personagem salvo em dois times, os dois lideres online: vai so para o time que foi aberto, mesmo com o
    clique de 3 dias atras; e troca quando o outro e aberto."""
    r = Relatorio("Time do painel: personagem em dois times vai para o que foi aberto")
    w = sim.Mundo(3230)
    try:
        cs = [w.add_char(n, x=3 * i, campos=CAMPOS, cfg={"WBotTMemOn": "0"}) for i, n in enumerate(("Char30", "Ana", "Beto"))]
        l, a, b = cs
        T = [("1", "TEAM 1", "Char30", "segue", ["Char30", "Beto", "Ana"]), ("2", "TEAM 2", "Ana", "segue", ["Ana", "Beto", "Char30"])]
        _pt_arquivos(w, T, {"Char30": ("1", 0, 0), "Ana": ("2", -260000, -260000), "Beto": ("2", -260000, -260000)})
        for c in cs:
            _mt_entrar(c)
        sim.rodar(w, 45)
        r.checa(b.time and sorted(b.time) == ["Ana", "Beto"] and b.lider == "Ana" and not l.time, "os dois do TEAM 2 juntos, sem o do TEAM 1 (%s / %s)" % (b.time, l.time))
        _pt_arquivos(w, T, {"Char30": ("1", 50, 50), "Ana": ("2", -260000, -260000), "Beto": ("1", 50, 50)})
        sim.rodar(w, 60)
        r.checa(b.time and "Char30" in b.time and b.lider == "Char30" and "Ana" not in b.time, "abriu o TEAM 1: passa para ele (%s)" % b.time)
        checa_erros(r, cs)
    finally:
        w.fechar()
    return r


TODOS = cen_login.TODOS + cen_painel.TODOS + cen_fila.TODOS + [bolsa_armazem_pilha_cheia, time_ativo_troca, guild_rank, ids_grandes_sem_travar, quest_botao_por_tipo, time_lider_nao_espera_desmarcada, time_do_painel_em_varios, sem_fada_preso_na_cave, time_troca_lider_na_mao, follow_quest_de_passagem, world2_rotas, bolsa_libera_pouco, quest_diarias_moon, recarga_janela_aberta, sem_fada_mortes_com_pocao, sem_fada_acaba_depois, sem_fada_na_frente, cave_servidor_cheio, quest_npc_bloqueado, quest_flower_faerie_so_com_amigo, cave_sozinho_desiste, volta_da_queda_sem_cave, pocoes_loja_do_mesmo_mapa, encantar_prioridade, arma_trocada_na_mao, bolsa_vende_armas, recarga_pelo_painel, rotina_completa, rotina_comandos, time_do_painel, time_do_painel_sem_clique, mundos_separados, rotina_encanta, time_do_painel_lider_e_acao, sem_fada_antes, sem_fada_termina, sem_fada_duas_mortes, sem_fada_seguidor, sem_fada_tres_minutos, sem_fada_lider_na_mao, snake_altar_ghost, gear_correio_a_caminho, cave_recarga_continua, memoria_time_login, memoria_time_outro_time, memoria_time_saiu_e_caiu, caverun_espiral_time, gear_entrega, accept_perdido, gear_guardador, gear_vestir, gear_relatorio, destrava_montando, janela_guilda_botoes, pocoes_no_meio_do_descanso, cartao_no_jogo, lider_reset_team, destrava_posicao, destrava_pausas_e_bolsa_cheia, guilda_para_no_limite_do_lider, loot_todo_corpo, guilda_membro_sem_guilda, guilda_forte_ajuda, contador_do_dia, cave_lider_espera_time_depois_de_morrer, fay_membro_fora_da_cena, cave_mode_sem_tecla, follow_dois_teleportes, bolsa_nao_vende_pocao_em_uso, bolsa_no_reputation, bolsa_na_porta_da_cave, hunt_point_da_demesne, guilda_cadeia_e_mao, reset_sem_resposta_e_mao, mana_descanso, mana_intensidade_solo, mana_intensidade, mana_fay, janela_follow_esconde, hh_boss_que_esquiva_sozinho, follow_sai_da_hh_pela_porta, hh_time_mao, hh_time_fa_yuan, hh_time_young, hh_time_green, hh_time_moon, hh_time_reviveu, hh_time_entrada, hh_boss_bate_no_time, hh_salao_sem_puxar_zaton, reset_segunda_vez, hh_boss_so_com_o_time, hh_lider_volta_ajudar, hh_chegada_longe_do_boss, hh_termina_sem_arrastar, hh_boss_com_cura_e_marcados, guilda_pega_na_mao_e_preso, caverun_quest_continua, cave_fight_back_nao_larga, descanso_senta, follow_teleporte_dentro_da_cave, ordem_vem, ordem_segura, ordem_reset, ordem_ataca_recua, ordem_follow_mount_start, ordem_mail_sell, ordem_todos, hunt_point_teleporte, guilda_sai_da_demesne, hh_rotas_astar, hh_bosses_escolhidos, guilda_e_reputacao, cave_hunt_point, luta_rapida_e_loot_depois, volta_sem_lutar, fight_back_opcoes, token_antes_do_charm, time_lider_cai_e_volta, cave_monta_so_mais7, guilda_seguidor_versao_antiga, hh_guilda_todos, rc_guilda_todos, bv_quests_sozinho, bv_quests_time, bv_quests_metade, rc_guilda_metade, rc_cave_cheia_e_bosses, rc_ciclo_guilda, rc_ida_a_entrada, rc_ida_seguindo, rc_atalho, hh_guilda_misturado, guilda_hh_duas_quests, guilda_ciclo_time, guilda_sozinho_e_sem_repetir, time_membro_por_conta_propria, caverun_modo_economico, caverun_ida_transport_fay, caverun_espiral_sem_parede, caverun_espiral_corpo_pendente, alvo_solto_como_no_jogo, caverun_quest_guilda_zero, caverun_quest_guilda_meio, follow_montaria_lenta, follow_defende_opcoes, caverun_conversa_bosses, caverun_bosses_snake, astar_snake_cave, astar_snake_follow, menu_do_time, leilao_mercado_por_char, follow_hh_trilha_e_defesa, hell_print_damage_apps, hell_print_stele_e_pedra, hell_print_coletar, conjunto_protegido, bestiario_time_sem_duplicar, mob_passivo_nao_ataca, fay_ida_travada, encantar_v2200, encantar_longo_e_quest, pocoes_stop_na_ida, fay_cura_pela_rota_da_cave, fay_ataca_mob_comum, fay_fora_da_area_do_boss, follow_defesa_sem_puxar, cave_mode_fay_revive, guarda_volta_ao_ponto, encantar_seguindo_montado, pocoes_compra_e_atalho, follow_defende_time, sem_arma_na_luta, akg11_boss_e_follow, encantar_cacando, bolsa_time_vai_junto, encantar_campos, bolsa_nao_volta_ao_time, follow_bolsa_junto, quest_objetivos, time_espera_vence_com_intervalos, follow_busca_quest_longe, follow_cave_reta, follow_nao_puxa_depois, follow_pega_no_clique, follow_duelo_nanmu, quest_hp_minimo, fay_longe_e_montada, leilao_precos, cyclopedia, follow_entrega_no_clique, time_quest_reputacao, correio_caixa_wbot, bolsa_teste_mail, bolsa_cheia_vende, bolsa_nao_vende, bolsa_marca_depois, bolsa_botoes_ir, bolsa_independentes, bolsa_cheia_armazem_correio, follow_nao_monta_no_link, akg_entrega_travada_e_desequipar, rota_mapa_sem_caminho, time_guarda_encantando, quest_elite_wolf_king_ponto, follow_fay_cura_sem_efeito, follow_loot_e_entrega, save_importar, bestiario_por_char, bestiario_por_mundo, quest_lady_cristina_ignorada, quest_darkness_valley_ignorada, akgir06_spawn_e_encantar, follow_sai_da_cave, follow_sync_sit, rota_npc_fora_do_ponto, follow_mesmas_quests, time_espera_membro_lento, time_lider_entregou_membro_incompleto, encantar_item_sumido, quest_flowers_e_charm_ignoradas, time_membro_entrega_com_lider, quest_boss_disputado_pula, rota_cadeia_e_lote_perto, time_membro_so_quests_do_lider, time_membro_pega_teleporte, time_lider_espera_terminar, time_leitura_vazia_sem_vaivem, rota_mesmo_npc, time_quest_aceita_sem_marcar, rota_quest_perto_antes_da_longe, rota_lote_perto, quest_zona_ignorada, quest_diaria_muda_de_spawn, login_fila, volta_sem_caminho, loot_bot_parado, grade_bot_parado, bestiario, bestiario_players_e_cave, bestiario_arquivo_pela_metade, reset_cave_solo, reset_cave_time, reset_cave_quem_segue, reset_cave_recusas, quest_bc_mystic_key, solo_caca, time_quest_objetivo_completo, time_quest_montaria, time_membros_pegam_quest_do_lider, time_lider_espera_quests, membro_longe_alcanca_lider, fay_aliado_nao_vira_alvo, follow_anda_junto, follow_cave_longe, follow_stone_city, follow_item_moon_dragon,
         janela_abas_e_caves, interface2_teclas, caverun_falar_entrada, caverun_abrir_npc_sem_talk, caverun_abrir_npc_saida, cave_portao_ice_gate, caverun_escolher_bosses, caverun_speed_mob_atras_da_parede, montado_procura_alvo, cave_time_so_quem_roda, cave_time_ajuda_em_combate, coleta_pulada, vigia_pega_loop, recarga_wbotr]
