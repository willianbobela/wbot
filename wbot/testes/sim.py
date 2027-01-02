"""Simulador do jogo para testar o WBOT sem o client (v2.0).

Mundo em Python (mobs com HP/aggro/renascer, andar a pe/montado, ataque normal, morte, credito de quest do time) e um
Lua 5.1 (lupa) por personagem carregando o frm_wbot.lua MONTADO de verdade. Todos os personagens dividem a mesma
pasta temporaria (os wbot_*.txt do time), como os clients do mesmo PC.

As funcoes ui* usadas pelo bot que importam para o comportamento sao implementadas aqui; as outras devolvem nil.
Erros dentro de pcall (o bot engole) sao registrados em Personagem.erros.
"""
import math
import os
import random
import re
import shutil
import sys
import tempfile

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(AQUI, "..", "_libs"))
from lupa import lua51  # noqa: E402

BUNDLE = os.path.normpath(os.path.join(AQUI, "..", "..", "release", "WBOT", "ui", "frm_wbot.lua"))
PRELUDE = os.path.join(AQUI, "prelude.lua")

VEL_PE, VEL_MONTADO, VEL_MOB = 5.0, 9.0, 4.0
ALCANCE_ATAQUE = 3.0
TAB_RAIO = 25.0
REPLANEJAR = 0.8          # s parado a cada pedido de caminho novo (o jogo replaneja a rota)
EFEITO_MONTARIA = 2001
PORTAO_TEMPO = 5.0         # v2.38: npc.lua CAI_4352: OnOpen -> Special -> some ~5 s depois
ITEM_USO = 2.0             # v2.36: Stone City Return Charm (item.dat: 2000 ms)
ITEM_DESTINO = {1089: (1, 178.0, -516.0), 4034: (1, 241.0, -478.0)}   # Charm / Guild Token


def dist(a, b):
    return math.hypot(a[0] - b[0], a[1] - b[1])


class Mob:
    def __init__(self, mid, tipo, nome, cena, x, y, hp=300, dano=25, agressivo=0.0, nivel=10, vel=None):
        self.vel = vel             # v2.32: velocidade propria (None = VEL_MOB)
        self.id, self.tipo, self.nome, self.cena = mid, tipo, nome, cena
        self.spawn = (x, y)
        self.x, self.y = x, y
        self.maxhp, self.hp, self.dano, self.agressivo, self.nivel = hp, hp, dano, agressivo, nivel
        self.aggro = None          # nome do personagem
        self.prox_golpe = 0.0
        self.morto_em = None
        self.dano_de = {}          # nome -> dano causado
        self.porta = False         # v2.38: portao (Ice Gate): o clique de abrir (interacao/pacote) quebra em PORTAO_TEMPO s
        self.abrindo = None        # (t, quem, x, y)
        self.tab = True            # v2.39: o TAB pega este mob (o Ice Gate no 003 nao)
        self.alcance = 2.0         # v2.287: mob que atira de longe (Elite Vampire Ghost 15) fica onde esta
        self.area = None           # v2.158: ataque de area (raio) em volta dele e do alvo, a cada area_cada s
        self.area_dano = 0
        self.area_cada = 4.0
        self.prox_area = 0.0
        self.area_hits = {}        # nome -> vezes atingido pela area

    @property
    def vivo(self):
        return self.hp > 0


class Mundo:
    def __init__(self, semente=1):
        random.seed(semente)
        self.t = 0.0
        self.mobs = {}
        self.chars = {}
        self.times = {}            # nome do lider -> [nomes]
        self.prox_id = 704000000   # v3.25: ids grandes, como no jogo
        self.dir = tempfile.mkdtemp(prefix="wbot_sim_")
        self.renascer = 30.0
        self.quests = {}           # id -> dict (ver add_quest_matar)
        self.npcs = []             # NPCs de quest (dao e recebem)
        self.objetos = []          # v2.9: objetos de quest no chao (caixa do Lost Book etc.)
        self.estacoes = {}         # v2.87: estacoes de teleporte {id: npc}
        self.linhas = []           # v2.87: (de, para)
        self.teleportes = []       # v2.87: (t, nome, de, para)
        # v2.104: como no oficial (log do Char18): o TryFinish so abre a janela de concluir depois que o dialogo do NPC
        # fecha; falar com o NPC de novo antes disso cancela o pedido
        self.dialogo_bloqueia_fim = False
        self.mapas_sem_caminho = set()   # v2.108: (de, para) sem auto path entre mapas
        # v2.110: bolsa cheia (vender / armazem / correio)
        self.itens = {}              # cid -> {"tipo", "nome", "contavel", "max", "vende", "banco"}
        self.carrinho_max = 12       # itens por venda (o Sell fecha a janela)
        self.cartas = []             # (t, de, para, titulo, cid, quantidade)
        self.caixas = {}             # v2.278: caixa de entrada por personagem
        self.mail_longe = False      # opcao A: a janela de correio abre longe do Post Officer
        self.mail_fecha_longe = False  # v2.111: o client fecha na hora a janela aberta sem NPC (conferencia de distancia)
        self.mail_recusa = False     # v2.113: oficial: sem a janela do Post Officer o envio volta recusado (result 0)
        self.leilao_mercado = []     # v2.120: anuncios de outros jogadores {id, cid, n, base, uni, bid, cat}
        self.leilao_cap = 0          # v2.120: a busca "todas" devolve no maximo isso (0 = sem limite)
        self.leilao_cap_cat = 0      # v2.123: cada busca (categoria ou nome) devolve no maximo isso (oficial: 48)
        self.leiloes = []            # v2.120: o que os personagens anunciaram (t, nome, cid, n, lance, compra ja, duracao)
        self.mail_direto = False     # v2.112: o servidor aceita uiMailSendMail sem a janela/NPC (Nimbus: sim)
        self.cartas_diretas = 0
        self.cliques_centro = 0
        self.alcance_pacote = 3.0     # v2.12: distancia em que o pacote do clique (WBOTI) pega o objeto
        self.alcance_centro = 1.5
        self.alcance_npc_clique = 1.5   # v2.37: clique no centro da tela abre o NPC debaixo do personagem     # v2.12: clique no centro da tela pega o objeto a ate essa distancia
        self.visao_objeto = 40.0      # v2.12: o client so lista objetos ate essa distancia
        self.px_unidade = 20.0        # v2.18: pixels da tela por unidade do mapa (clique em volta do centro)
        self.lista_objetos = False    # v2.16: no oficial a lista de objetos por tipo volta vazia (log: none visible)
        self.escala_dist = 1.0       # v2.10: escala do uiUserGetTargetDistance (desconhecida no jogo)
        self.portao_seleciona = True  # v2.40: no 003 o clique abriu o Ice Gate sem deixa-lo selecionado
        self.portao_tela = 6.0        # v2.39: raio (mapa) em que um clique na tela acerta o portao
        self.conversas = []          # v2.214: (personagem, tipo, passo) de cada conversa de chefe de cave
        self.viradas = []            # v2.214: (t, funcao): NPC da conversa que vira/chama o chefe
        self.nimbus = False          # v2.214: estacoes com link em Lua (NpcDialog:traffic<id>), como no servidor Nimbus
        self.duelos = []             # v2.127: (personagem, tipo) de cada duelo pedido
        self.compras_abertas = []    # v2.137: quem abriu a janela de compra da loja
        self.esconder_tipos = set()  # v2.38: tipos que a lista de objetos por tipo nao devolve (Ice Gate no 003)
        self.portoes_abertos = 0
        self.portoes_cortados = 0
        self.itens_sem = set()       # v2.36: itens que o personagem nao tem na bolsa (aperta e nada)
        self.itens_cortados = 0
        self.escala_mob = 1         # v2.218: uiUserGetTargetDistance no jogo = 20 a 25 por unidade
        self.monta_t = 0            # v2.217: segundos para montar (0 = na hora)
        self.visao_char = 0         # v2.217: distancia ate onde se seleciona outro jogador (0 = sempre)
        self.rev_pend = []          # v2.156: Revive Spell em preparo (t_fim, fada, alvo, x, y)
        self.rev_cortados = 0
        self.saidas_cave = []          # v2.97: (t, nome) de quem saiu da cave pelo NPC
        self.ajudante_sit = True     # v2.96: WBOT.bat aberto (grava wbot_sit_<nome>.txt)
        self.sit_seq = 0
        self.patch_time = True       # v2.49: WBOTL funciona (patch novo no client)
        self.saidas_time, self.convites = [], []
        self.invocados, self.sethome = [], []      # v2.205: Hell Print usados / Return Spot marcado
        self.paredes = []
        self.ap_pontos = []        # v2.201: desvio do auto path do jogo (uiTaskActiveLocate) quando a reta bate em parede
        self.grade = None          # v2.212: {(x, y)} andaveis (bloqueio real da cave); None = tudo livre
        self.batidas = 0           # passos recusados pela grade
        self.portas = []             # v2.38: (mob portao, segmento) que bloqueia enquanto o portao existe            # v2.33: segmentos ((x1,y1),(x2,y2)) que o personagem nao atravessa (pedra da cave)

    def bloqueado(self, a, b):
        """v2.33: o passo de a para b cruza alguma parede? (o uiWorldMap_AutoWalk anda reto e para no obstaculo)"""
        if self.grade is not None:
            n = max(1, int(dist(a, b) * 2))
            for k in range(n + 1):
                q = (a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n)
                if (math.floor(q[0] + 0.5), math.floor(q[1] + 0.5)) not in self.grade:
                    self.batidas += 1
                    return True
        def lado(p, q, r):
            return (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0])
        segs = list(self.paredes) + [seg for m, seg in self.portas if m.vivo]   # v2.38: portao fechado bloqueia
        for p, q in segs:
            d1, d2 = lado(p, q, a), lado(p, q, b)
            d3, d4 = lado(a, b, p), lado(a, b, q)
            # v2.38: chegar em cima da linha tambem bloqueia (antes o passo que caia exatamente na linha passava)
            if ((d1 < 0 and d2 >= 0) or (d1 > 0 and d2 <= 0)) and ((d3 > 0) != (d4 > 0)):
                return True
        return False

    def fechar(self):
        shutil.rmtree(self.dir, ignore_errors=True)

    def add_mob(self, tipo, nome, cena, x, y, **kw):
        self.prox_id += 1
        m = Mob(self.prox_id, tipo, nome, cena, x, y, **kw)
        self.mobs[m.id] = m
        return m

    def add_grupo(self, n, tipo, nome, cena, cx, cy, raio=12, **kw):
        for _ in range(n):
            a = random.random() * 2 * math.pi
            r = random.random() * raio
            self.add_mob(tipo, nome, cena, cx + r * math.cos(a), cy + r * math.sin(a), **kw)

    def add_char(self, nome, classe="EV_PARTY_QC", cena=1, x=0.0, y=0.0, campos=None, cfg=None, dano=60, hp=3000):
        self.prox_id += 1
        c = Personagem(self, self.prox_id, nome, classe, cena, x, y, campos or {}, dict({"WBotQLider": "1"}, **(cfg or {})), dano, hp)   # v2.221
        self.chars[nome] = c
        return c

    def formar_time(self, lider, membros):
        nomes = [lider] + [m for m in membros if m != lider]
        for n in nomes:
            self.chars[n].time = nomes
            self.chars[n].lider = lider

    def pode_hoje(self, c, qid):
        """v2.223: quest com limite por dia (chave "dia")"""
        lim = self.quests[qid].get("dia")
        return lim is None or len([1 for _, q in c.entregues if q == qid]) < lim

    def add_quest_matar(self, qid, nome, tipo_mob, nome_mob, cena, x, y, qtd, npc_entrega=None):
        npc = npc_entrega or ("Quest Giver", cena, x + 40, y)
        self.quests[qid] = {"id": qid, "nome": nome, "tipo": tipo_mob, "mob": nome_mob, "cena": cena, "x": x, "y": y,
                            "qtd": qtd, "npc": npc}
        # NPC que da e recebe a quest
        achou = [n for n in self.npcs if n["nome"] == npc[0] and n["cena"] == npc[1]]
        if achou:
            achou[0]["quests"].append(qid)
        else:
            self.prox_id += 1
            self.npcs.append({"id": self.prox_id, "tipo": 9000 + len(self.npcs), "nome": npc[0], "cena": npc[1],
                              "x": npc[2], "y": npc[3], "quests": [qid]})

    def add_objeto(self, tipo, nome, cena, x, y):
        """v2.9: objeto que se pega a pe, clicando nele (pacote) ou com o personagem em cima (clique da tela)."""
        self.prox_id += 1
        o = {"id": self.prox_id, "tipo": tipo, "nome": nome, "cena": cena, "x": x, "y": y, "vivo": True, "morto_em": None}
        self.objetos.append(o)
        return o

    def add_npc(self, tipo, nome, cena, x, y, so_clique=False):
        """v2.37: NPC sem quests. so_clique = como o Skull Herald no client 003 (Func vazio): a interacao pelo tipo
        (uiUserHelpInteractiveByClassId) nao abre o dialogo; o clique direito com o personagem em cima abre."""
        self.prox_id += 1
        n = {"id": self.prox_id, "tipo": tipo, "nome": nome, "cena": cena, "x": x, "y": y, "quests": [], "so_clique": so_clique}
        self.npcs.append(n)
        return n

    def add_estacao(self, sid, tipo, nome, cena, x, y):
        """v2.87: estacao de teleporte (Transport Fay etc.): o dialogo do NPC tem os links traffic:Station?from=&to=."""
        n = self.add_npc(tipo, nome, cena, x, y)
        n["estacao"] = sid
        self.estacoes[sid] = n
        return n

    def add_linha(self, de, para):
        self.linhas.append((de, para))

    def add_item(self, cid, nome, tipo, contavel=False, mx=1, vende=True, banco=True, valor=0, preso=False, init=1):
        """v2.110: classe de item (item.csv): m_Type, empilhavel, pilha maxima, vendavel, pode ir ao armazem;
        v2.120: m_Value e bound (nao vai ao leilao)"""
        self.itens[cid] = {"tipo": tipo, "nome": nome, "contavel": contavel, "max": mx, "vende": vende, "banco": banco,
                           "valor": valor, "preso": preso, "init": init}

    def lua_bolsa_dados(self):
        """tabelas WBOT_VENDE_O / WBOT_SEMBANCO_O / WBOT_NPC_FUNC_O do teste (no lugar das reais)"""
        v = ",".join("[%d]=1" % c for c, i in self.itens.items() if i["vende"])
        s = ",".join("[%d]=1" % c for c, i in self.itens.items() if not i["banco"])
        n = ",".join("{%d, '%s', %d, %d, %d, '%s'}" % (x["tipo"], x["nome"], x["cena"], x["x"], x["y"], f)
                     for x in self.npcs for f in x.get("func", []))
        val = ",".join("[%d]=%d" % (c, i["valor"]) for c, i in self.itens.items() if i.get("valor"))
        return ("WBOT_VENDE_O = {%s}; WBOT_SEMBANCO_O = {%s}; WBOT_NPC_FUNC_O = {%s}; WBOT_VALOR_O = {%s}; "
                "WBOT_VENDE_N, WBOT_SEMBANCO_N, WBOT_NPC_FUNC_N, WBOT_VALOR_N = WBOT_VENDE_O, WBOT_SEMBANCO_O, WBOT_NPC_FUNC_O, WBOT_VALOR_O; "
                "SIM_LIGAR_BOLSA()" % (v, s, n, val))

    def lua_estacoes(self):
        """tabelas WBOT_ESTACOES / WBOT_LINHAS do teste (no lugar das reais)"""
        e = ",".join("[%d] = {%d, %d, %d, %d, '%s', 'St%d'}" % (sid, n["cena"], n["x"], n["y"], n["tipo"], n["nome"], sid)
                     for sid, n in self.estacoes.items())
        l = ",".join("{%d, %d, 1, 200, 0}" % lp for lp in self.linhas)
        return "WBOT_ESTACOES = {%s}; WBOT_LINHAS = {%s}; WBOT_ESTACAO_SEM = {}" % (e, l)

    def npc_por_tipo(self, tipo):
        for n in self.npcs:
            if n["tipo"] == tipo:
                return n
        return None

    def char_por_id(self, oid):
        for c in self.chars.values():
            if c.id == oid:
                return c
        return None

    # ---------- passo do mundo ----------
    def passo(self, dt):
        self.t += dt
        for tv, f in list(self.viradas):                   # v2.214
            if self.t >= tv:
                self.viradas.remove((tv, f))
                f()
        for c in self.chars.values():
            if getattr(c, 'desligado', False):      # v2.283: fora do jogo
                continue
            c.mover(dt)
            mo = getattr(c, 'montando', None)              # v2.217
            if mo:
                if dist((c.x, c.y), mo[1:]) > 0.05:
                    c.montando = None
                    c.montaria_cortada = getattr(c, 'montaria_cortada', 0) + 1
                elif self.t >= mo[0]:
                    c.montando, c.montado = None, True
            if c.usando:                                   # v2.36: uso do item: passo corta, no fim teleporta
                cl, t0, ux, uy = c.usando
                # o jogo trata o pedido de andar depois do aperto: pedido no mesmo instante (ou depois) tambem corta
                if c.montado or dist((c.x, c.y), (ux, uy)) > 0.05 or c.destino is not None or getattr(c, 'ult_andar', -1) >= t0:
                    c.usando = None
                    self.itens_cortados += 1
                elif self.t - t0 >= ITEM_USO:
                    c.usando = None
                    c.cena, c.x, c.y = ITEM_DESTINO[cl]
                    c.destino = None
        for rp in list(self.rev_pend):                     # v2.156: Revive Spell: 5 s parada; andar corta
            t1, fada, alvo, fx, fy = rp
            if fada.morto or dist((fada.x, fada.y), (fx, fy)) > 0.3 or fada.montado:
                self.rev_pend.remove(rp)
                self.rev_cortados += 1
            elif self.t >= t1:
                self.rev_pend.remove(rp)
                if alvo.morto:
                    alvo.rev_pedido = fada.nome         # servidor: sev_user_revive_request (a caixa "Yes/No")
        for m in self.mobs.values():                      # v2.38: portao abrindo: quem abriu se mexeu = cortou
            if m.porta and m.abrindo and m.vivo:
                t0, quem, ux, uy = m.abrindo
                c = self.chars.get(quem)
                if c is None or dist((c.x, c.y), (ux, uy)) > 0.3 or c.montado:
                    m.abrindo = None
                elif self.t - t0 >= PORTAO_TEMPO:
                    m.hp, m.morto_em, m.abrindo = 0, None, None
                    self.portoes_abertos += 1
                    for c2 in self.chars.values():   # some do alvo de quem o tinha selecionado
                        if c2.alvo == m.id:
                            c2.alvo = 0
        for o in self.objetos:
            if not o["vivo"] and self.t - o["morto_em"] >= self.renascer:
                o["vivo"], o["morto_em"] = True, None
        for m in self.mobs.values():
            if not m.vivo:
                if m.morto_em is not None and self.t - m.morto_em >= self.renascer:
                    m.hp, m.x, m.y, m.aggro, m.morto_em, m.dano_de = m.maxhp, m.spawn[0], m.spawn[1], None, None, {}
                continue
            if m.aggro is None and m.agressivo > 0:
                for c in self.chars.values():
                    if not c.morto and c.cena == m.cena and dist((c.x, c.y), (m.x, m.y)) <= m.agressivo:
                        m.aggro = c.nome
                        break
            if m.aggro:
                c = self.chars.get(m.aggro)
                if c is None or c.morto or c.cena != m.cena:
                    m.aggro = None
                    continue
                d = dist((c.x, c.y), (m.x, m.y))
                if d > m.alcance:
                    passo = min((m.vel or VEL_MOB) * dt, d - 1.5)
                    m.x += (c.x - m.x) / d * passo
                    m.y += (c.y - m.y) / d * passo
                    d = dist((c.x, c.y), (m.x, m.y))      # v2.32: alcancou quem anda = bate (como no jogo)
                if d <= m.alcance and self.t >= m.prox_golpe:
                    m.prox_golpe = self.t + 1.0
                    c.levar(m.dano, m)
                if m.area and d <= 2.0 and self.t >= m.prox_area:   # v2.158: area em volta dele e do alvo (Fa-Yuan)
                    m.prox_area = self.t + m.area_cada
                    for o in self.chars.values():
                        if o.cena == m.cena and not o.morto and (dist((o.x, o.y), (m.x, m.y)) <= m.area
                                                                  or dist((o.x, o.y), (c.x, c.y)) <= m.area):
                            m.area_hits[o.nome] = m.area_hits.get(o.nome, 0) + 1
                            o.levar(m.area_dano, m)
        if self.ajudante_sit:                            # v2.96: o ajudante (WBOT.bat) le 'sentado' na memoria
            self.sit_seq += 1
            for c in self.chars.values():
                if c.anunciou:
                    lp = re.sub(r"[^0-9A-Za-z]", lambda m: "_%02x" % ord(m.group(0)), c.anunciou)
                    with open(os.path.join(self.dir, "wbot_sit_%s.txt" % lp), "w") as f:
                        f.write("%d %d\n" % (self.sit_seq, 1 if c.sentado else 0))
        for c in self.chars.values():
            if not getattr(c, 'desligado', False):
                c.lua_tick(dt)

    def matar(self, m, quem):
        m.hp, m.morto_em = 0, self.t
        # credito: quem bateu e o time dele perto (30), como no jogo
        dono = self.chars[quem]
        favorecidos = [dono]
        for n in (dono.time or []):
            o = self.chars.get(n)
            if o and o is not dono and o.cena == m.cena and dist((o.x, o.y), (m.x, m.y)) <= 30 and not o.morto:
                favorecidos.append(o)
        for c in favorecidos:
            c.mortes += 1
            for q in c.quests.values():
                if q.get("partes"):                    # v2.281: varios objetivos (mob, item de mob, pessoa)
                    q["pt"] = q.get("pt") or [0] * len(q["partes"])
                    for k, pa in enumerate(q["partes"]):
                        if m.tipo in pa["mobs"] and q["pt"][k] < pa["n"]:
                            q["pt"][k] += 1
                    q["feito"] = sum(q["pt"])
                elif q["tipo"] == m.tipo and q["feito"] < q["qtd"]:
                    q["feito"] += 1


class Personagem:
    def __init__(self, mundo, oid, nome, classe, cena, x, y, campos, cfg, dano, hp):
        self.mundo, self.id, self.nome, self.classe = mundo, oid, nome, classe
        self.cena, self.x, self.y = cena, float(x), float(y)
        self.maxhp = self.hp = hp
        self.mp = self.maxmp = 1000
        self.mana = self.maxmana = 1000   # v2.246
        self.dano = dano
        self.nivel = 30
        self.montado = False
        self.sentado = False       # v2.96: X (sentar/levantar)
        self.sentou = 0
        self.anunciou = None       # v2.96: nome pedido ao ajudante (wbot_sit_<nome>.txt)
        self.destino = None
        self.alvo = 0
        self.time = None
        self.lider = None
        self.fora = False         # v2.225: personagem caiu (offline no time)
        self.evid = (1 << 40) + oid   # v2.49: id de 64 bits do personagem
        self.armado = 0
        self.quests = {}
        self.mortes = 0
        self.pegou = 0
        self.dano_feito = 0
        self.dano_em_aliado = 0
        self.alvos_aliados = 0
        self.prox_ataque = 0.0
        self.erros = []
        self.estados = []          # (t, estado)
        self.amostras = []         # (t, x, y, alvo, montado, hp)
        self.campos = dict(campos)
        self.ultimo_estado = None
        self.morto = False
        self.quests_aceitas = []
        self.feitas = set()
        self.entregues = []        # (t, quest)
        self.aceitas = []
        self.eventos = []          # eventos do jogo para o proximo tick
        self.dialogo = None
        self.aceitar_pendente = None
        self.fim_pendente = None
        self.replanejar_ate = 0.0
        self.pedidos_andar = []
        self.usos = []             # v2.33: (t, classe do item) apertados pelo atalho
        self.usando = None         # v2.36: (classe, inicio, x, y) do item em uso
        self.bolsa = {}            # v2.110: (bolsa, linha, coluna) -> {"oid", "cid", "n", "cor"}
        self.bolsa_dim = (2, 5)
        self.banco = {}            # (linha, coluna) 1-based -> {"oid", "cid", "n", "cor"}
        self.banco_dim = (2, 3)
        self.dinheiro = 5000
        self.comprados, self.pet, self.pet_comeu = [], None, 0   # v2.142
        self.janela = None         # ("venda"|"banco"|"correio", npc)
        self.carrinho = []
        self.vendidos = []         # (t, cid, cor)
        cfg = dict(cfg)
        cfg.setdefault("WBotLoot", "0")
        with open(os.path.join(mundo.dir, "wbot_%s.cfg" % self._limpo()), "w", encoding="latin-1") as f:
            for k in sorted(cfg):
                f.write("%s=%s\n" % (k, cfg[k]))
        self.L = None

    def _limpo(self):
        return re.sub(r"[^0-9A-Za-z]", lambda m: "_%02x" % ord(m.group(0)), self.nome)

    # ---------- mundo ----------
    def mover(self, dt):
        if self.morto or self.destino is None or self.mundo.t < self.replanejar_ate:
            return
        cena, dx, dy = self.destino
        if cena != self.cena:
            if (self.cena, cena) in self.mundo.mapas_sem_caminho:
                return                                   # v2.108: "Failed to auto-path" (outro continente)
            self.cena, self.x, self.y = cena, dx, dy      # troca de mapa: chega direto
            self.destino = None
            return
        d = dist((self.x, self.y), (dx, dy))
        v = (VEL_MONTADO if self.montado else (getattr(self, 'vel', None) or VEL_PE)) * dt
        if d <= v:
            nx, ny = dx, dy
        else:
            nx, ny = self.x + (dx - self.x) / d * v, self.y + (dy - self.y) / d * v
        if (self.mundo.paredes or self.mundo.portas or self.mundo.grade) and self.mundo.bloqueado((self.x, self.y), (nx, ny)):
            return                                   # v2.33: parado na pedra (o destino continua pedido)
        self.sentado = False                         # v2.96: andar levanta
        if d <= v:
            self.x, self.y, self.destino = dx, dy, None
            fila = getattr(self, 'ap_fila', None)
            if fila:                                 # v2.201: auto path = segue os pontos de desvio
                self.destino = fila.pop(0)
        else:
            self.x, self.y = nx, ny

    def levar(self, dano, mob):
        if self.morto:
            return
        self.hp -= dano
        if self.hp <= 0:
            self.hp, self.morto, self.destino = 0, True, None

    def mob_alvo(self):
        m = self.mundo.mobs.get(self.alvo)
        return m if m and m.vivo and m.cena == self.cena else None

    def atacar(self):
        """uiSkill_NormalAttack: perto bate, longe anda ate o alvo (como o jogo)."""
        if self.morto:
            return
        alvo_char = self.mundo.char_por_id(self.alvo)
        if alvo_char is not None:
            self.dano_em_aliado += 1
            return
        m = self.mob_alvo()
        if m is None:
            return
        d = dist((self.x, self.y), (m.x, m.y))
        if d > (getattr(self, "alcance", None) or ALCANCE_ATAQUE):      # v2.279: classe que ataca de longe
            self.destino = (self.cena, m.x, m.y)
            return
        self.destino = None
        self.sentado = False                         # v2.96: atacar levanta
        if self.mundo.t < self.prox_ataque:
            return
        self.prox_ataque = self.mundo.t + 1.0
        m.hp -= self.dano
        self.dano_feito += self.dano
        m.dano_de[self.nome] = m.dano_de.get(self.nome, 0) + self.dano
        if m.aggro is None:
            m.aggro = self.nome
        if m.hp <= 0:
            self.mundo.matar(m, self.nome)

    # ---------- Lua ----------
    def carregar(self):
        L = lua51.LuaRuntime(unpack_returned_tuples=True, encoding="latin-1")
        self.L = L
        g = L.globals()
        # funcoes Python numa tabela Lua de verdade; Python guarda as referencias (um objeto Python solto no Lua perdia
        # os atributos com o tempo: PY.my_info passava a apontar para outra funcao)
        api = self._api()
        self._refs = {k: getattr(api, k) for k in dir(api) if not k.startswith("_")}
        g.PY = L.table_from(self._refs)
        L.execute(open(PRELUDE, encoding="latin-1").read())
        for k, v in self.campos.items():
            L.globals().SIM_CAMPO(k, str(v))
        src = open(BUNDLE, "rb").read().decode("latin-1")
        caminho = os.path.join(self.mundo.dir, "frm_wbot.lua").replace("\\", "/")
        L.globals().SIM_CARREGAR(src, "@" + caminho)

    def _api(self):
        L_ref = self
        mundo = self.mundo

        def tab(x):
            return L_ref.L.table_from(x)

        class API:
            pass
        a = API()

        def my_info(k):
            if k == "Role":
                return (L_ref.nome, L_ref.classe)
            if k == "Hp":
                return (L_ref.hp, L_ref.maxhp)
            if k == "MpSp":                      # v2.246
                return (L_ref.mana, L_ref.maxmana)
            if k in ("Mp", "Np"):
                return (L_ref.mp, L_ref.maxmp)
            if k == "EffectList":
                return tab([EFEITO_MONTARIA] if L_ref.montado else [])
            if k == "ObjectId":
                return L_ref.id
            if k == "Money":
                return (L_ref.dinheiro, 0)
            if k in ("Exp", "Level"):
                return L_ref.nivel
            if k == "Authority":
                return 9
            return None
        a.my_info = my_info
        a.posicao = lambda: (L_ref.cena, L_ref.x, L_ref.y)

        def alvo_info():
            m = mundo.mobs.get(L_ref.alvo)
            if m is not None and m.porta:                # v2.41: o jogo mostra o portao com HP 0 (log do Prison Gate)
                return (m.id, m.nome, m.nivel, 0, 0, 0, 0, "icone_" + m.nome, 0, 0) if m.vivo else (0,)
            if m is not None:
                return (m.id, m.nome, m.nivel, 0, 0, 0, 0, "icone_" + m.nome, m.hp, m.maxhp)
            c = mundo.char_por_id(L_ref.alvo)
            if c is not None:
                return (c.id, c.nome, c.nivel, 0, 0, 0, 0, "icone_char", c.hp, c.maxhp)
            for o in mundo.objetos:          # v2.11: no jogo o objeto selecionado tem barra de vida
                if o["id"] == L_ref.alvo and o["vivo"]:
                    return (o["id"], o["nome"], 1, 0, 0, 0, 0, "icone_obj", 100, 100)
            return (0,)
        a.alvo_info = alvo_info

        def set_alvo(oid):
            oid = int(oid or 0)
            vc = mundo.char_por_id(oid)
            if vc is not None and mundo.visao_char and (vc.cena != L_ref.cena or dist((vc.x, vc.y), (L_ref.x, L_ref.y)) > mundo.visao_char):
                return                                   # v2.217: fora da visao o jogo nao seleciona
            L_ref.alvo = oid
            if mundo.char_por_id(oid) is not None and oid != L_ref.id:
                L_ref.alvos_aliados += 1
        a.set_alvo = set_alvo

        def alvo_dist():
            m = mundo.mobs.get(L_ref.alvo)
            if m is not None:
                return dist((L_ref.x, L_ref.y), (m.x, m.y)) * mundo.escala_mob
            c = mundo.char_por_id(L_ref.alvo)
            if c is not None:
                return dist((L_ref.x, L_ref.y), (c.x, c.y))
            for o in mundo.objetos:
                if o["id"] == L_ref.alvo and o["vivo"]:
                    return dist((L_ref.x, L_ref.y), (o["x"], o["y"])) * mundo.escala_dist
            return None
        a.alvo_dist = alvo_dist

        def tab_alvo():
            melhor, md = None, TAB_RAIO
            for m in mundo.mobs.values():
                if m.vivo and m.cena == L_ref.cena and m.tab:
                    d = dist((L_ref.x, L_ref.y), (m.x, m.y))
                    if d < md and m.id != L_ref.alvo:
                        melhor, md = m, d
            if melhor is None:
                atual = L_ref.mob_alvo()
                if atual is None:
                    L_ref.alvo = 0
                return
            L_ref.alvo = melhor.id
        a.tab = tab_alvo
        a.atacar = lambda: L_ref.atacar()

        def andar(cena, x, y):
            if L_ref.morto or x is None or y is None:
                return
            novo = (int(cena or L_ref.cena), float(x), float(y))
            # no jogo cada pedido novo replaneja a rota: o personagem para um instante (pedir sem parar = nao anda)
            # (so caminho longo: o jogo planeja a rota; andar curto em linha reta so muda a direcao)
            longe = dist((L_ref.x, L_ref.y), novo[1:]) > 40 or novo[0] != L_ref.cena
            if longe and (L_ref.destino is None or dist(L_ref.destino[1:], novo[1:]) > 0.5):
                L_ref.replanejar_ate = mundo.t + REPLANEJAR
            L_ref.pedidos_andar.append(mundo.t)
            L_ref.ult_andar = mundo.t
            if L_ref.usando:                 # v2.36: pedido de andar e uma acao nova: corta o uso do item
                L_ref.usando = None
                mundo.itens_cortados += 1
            L_ref.destino = novo
            L_ref.ap_fila = None
        a.andar = andar

        def andar_ap(cena, x, y):                        # v2.201: auto path do jogo (contorna pela lista de desvio)
            andar(cena, x, y)
            if L_ref.destino is None or not mundo.ap_pontos:
                return
            alvo = L_ref.destino
            if mundo.bloqueado((L_ref.x, L_ref.y), alvo[1:]):
                L_ref.pedidos_ap = getattr(L_ref, 'pedidos_ap', 0) + 1
                pts = [(alvo[0], px, py) for px, py in mundo.ap_pontos]
                L_ref.destino = pts[0]
                L_ref.ap_fila = pts[1:] + [alvo]
        a.andar_ap = andar_ap
        a.morto = lambda: L_ref.morto

        def reviver():                                   # v2.140: revive no ponto de renascer (meia vida)
            if not L_ref.morto:
                return
            L_ref.mortes_char = getattr(L_ref, "mortes_char", 0) + 1
            rx, ry = getattr(L_ref, "renasce", (L_ref.x, L_ref.y))
            L_ref.morto, L_ref.hp, L_ref.x, L_ref.y, L_ref.destino, L_ref.alvo = False, L_ref.maxhp // 2, rx, ry, None, 0
        a.reviver = reviver

        def montar():
            if L_ref.morto:
                return
            if any(m.vivo and m.aggro == L_ref.nome for m in mundo.mobs.values()) and not L_ref.montado:
                return               # em batalha nao monta (jogo)
            if mundo.monta_t and not L_ref.montado:      # v2.217: montaria lenta; andar ou apertar de novo corta
                if getattr(L_ref, 'montando', None):
                    L_ref.montaria_cortada = getattr(L_ref, 'montaria_cortada', 0) + 1
                    L_ref.montando = None
                    return
                L_ref.destino = None
                L_ref.montando = (mundo.t + mundo.monta_t, L_ref.x, L_ref.y)
                L_ref.montou_n = getattr(L_ref, 'montou_n', 0) + 1
                return
            L_ref.montado = not L_ref.montado
        a.montar = montar
        def usar_item(cl):
            # v2.36: como no jogo: montado nao usa; o uso leva ITEM_USO s e qualquer passo corta (Mundo.passo)
            cl = int(cl)
            L_ref.usos.append((mundo.t, cl))
            if L_ref.montado or cl in mundo.itens_sem or cl not in ITEM_DESTINO:
                return
            L_ref.usando = (cl, mundo.t, L_ref.x, L_ref.y)
        a.usar_item = usar_item

        def curar():
            # v2.122: tecla de cura da Fay (SIM_LIGAR_CURA): so cura aliado do time a ate 15 e a pe (como no jogo)
            alvo = mundo.char_por_id(L_ref.alvo) if L_ref.alvo else L_ref
            if alvo is None:
                alvo = L_ref
            L_ref.curas_tentadas = getattr(L_ref, "curas_tentadas", 0) + 1
            if L_ref.montado:
                L_ref.curas_montado = getattr(L_ref, "curas_montado", 0) + 1
                return
            if alvo.cena != L_ref.cena or dist((alvo.x, alvo.y), (L_ref.x, L_ref.y)) > 15:
                L_ref.curas_longe = getattr(L_ref, "curas_longe", 0) + 1
                return
            alvo.hp = min(alvo.maxhp, alvo.hp + int(alvo.maxhp * 0.15))
            L_ref.curas_ok = getattr(L_ref, "curas_ok", 0) + 1
        a.curar = curar

        def reviver_outro():
            # v2.156: Revive Spell (SIM_LIGAR_REVIVE): aliado morto a ate 7,5, a pe, fora de combate; 5 s de preparo
            alvo = mundo.char_por_id(L_ref.alvo) if L_ref.alvo else None
            L_ref.revives_tentados = getattr(L_ref, "revives_tentados", 0) + 1
            if alvo is None or not alvo.morto or L_ref.montado or alvo.cena != L_ref.cena:
                return
            if dist((alvo.x, alvo.y), (L_ref.x, L_ref.y)) > 7.5:
                L_ref.revives_longe = getattr(L_ref, "revives_longe", 0) + 1
                return
            if any(m.vivo and m.aggro == L_ref.nome for m in mundo.mobs.values()):
                return                                   # IsAttackState=0
            mundo.rev_pend.append((mundo.t + 5.0, L_ref, alvo, L_ref.x, L_ref.y))
            L_ref.revives_ok = getattr(L_ref, "revives_ok", 0) + 1
            L_ref.revive_t = getattr(L_ref, "revive_t", None) or mundo.t
        a.reviver_outro = reviver_outro

        def aceitar_reviver():
            # v2.156 "WBOTU": o "Yes" da caixa; sem pedido o servidor ignora
            L_ref.aceites = getattr(L_ref, "aceites", 0) + 1
            if L_ref.morto and getattr(L_ref, "rev_pedido", None):
                L_ref.rev_pedido = None
                L_ref.morto, L_ref.hp, L_ref.destino = False, int(L_ref.maxhp * 0.3), None
                L_ref.revivido_pela_fay = getattr(L_ref, "revivido_pela_fay", 0) + 1
        a.aceitar_reviver = aceitar_reviver

        def sentar():                                    # v2.96: X = senta / levanta (montado nao senta)
            if L_ref.morto or L_ref.montado:
                return
            L_ref.sentado = not L_ref.sentado
            L_ref.sentou += 1
        a.sentar = sentar

        def anunciar(nome):
            L_ref.anunciou = nome
        a.anunciar = anunciar

        def membro(n):
            if not L_ref.time:
                return None
            outros = [x for x in L_ref.time if x != L_ref.nome]
            n = int(n)
            if n < 1 or n > len(outros):
                return None
            c = mundo.chars[outros[n - 1]]
            buffs = tab([EFEITO_MONTARIA] if c.montado else [])
            return (str(c.evid), c.id, c.nome == L_ref.lider, buffs, not c.fora, "ic", c.nome, c.nivel, c.classe, c.hp, c.maxhp)
        a.membro = membro

        # v2.49: sair do time, convidar e aceitar (como o patch: so o convite do id armado, uma vez)
        def desfazer(nomes):
            for x in nomes:
                mundo.chars[x].time = mundo.chars[x].lider = None

        def sair_time():
            t = L_ref.time
            mundo.saidas_time.append((round(mundo.t, 1), L_ref.nome, L_ref.cena))
            if not t or not mundo.patch_time:
                return
            resto = [x for x in t if x != L_ref.nome]
            L_ref.time = L_ref.lider = None
            if len(resto) < 2:
                desfazer(resto)
                return
            for x in resto:
                mundo.chars[x].time = resto
                if mundo.chars[x].lider == L_ref.nome:
                    mundo.chars[x].lider = resto[0]
        a.sair_time = sair_time

        def passar_lider(evid):          # v2.225: WBOTZ<id> (so o capitao, so a quem esta online no time)
            for x in (L_ref.time or []):
                o = mundo.chars[x]
                if str(o.evid) == str(evid) and not o.fora and L_ref.lider == L_ref.nome:
                    for y in L_ref.time:
                        mundo.chars[y].lider = x
        a.passar_lider = passar_lider

        def armar(evid):
            L_ref.armado = "A" if evid == "A" else int(evid or 0)   # v2.205: WBOTYA = o proximo convite de qualquer um
        a.armar = armar

        def convidar(nome):
            o = mundo.chars.get(str(nome))
            mundo.convites.append((round(mundo.t, 1), L_ref.nome, str(nome)))
            if o is None or o.time or (L_ref.time and L_ref.lider != L_ref.nome):
                return
            if o.armado == L_ref.evid or o.armado == "A":
                o.armado = 0
                nomes = (L_ref.time or [L_ref.nome]) + [o.nome]
                for x in nomes:
                    mundo.chars[x].time, mundo.chars[x].lider = nomes, L_ref.nome
        a.convidar = convidar

        def npcs_tipo(tipo):
            if int(tipo) in mundo.esconder_tipos:
                return tab([])
            ids = [m.id for m in mundo.mobs.values() if m.vivo and m.tipo == int(tipo) and m.cena == L_ref.cena]
            ids += [n["id"] for n in mundo.npcs if n["tipo"] == int(tipo) and n["cena"] == L_ref.cena]
            ids += [o["id"] for o in mundo.objetos if mundo.lista_objetos and o["vivo"] and o["tipo"] == int(tipo) and o["cena"] == L_ref.cena
                    and dist((L_ref.x, L_ref.y), (o["x"], o["y"])) <= mundo.visao_objeto]
            return tab(ids)

        def falar_obj(oid):
            m = mundo.mobs.get(oid)
            if m is not None and m.porta:
                abrir_porta(m)
                return
            for n in mundo.npcs:
                if n["id"] == oid:
                    falar(n["tipo"])
            for o in mundo.objetos:
                if o["id"] == oid:
                    pegar(o, mundo.alcance_pacote)

        def pegar(o, limite):
            # jogo: so a pe, perto, objeto ainda la; da 1 do item da quest e o objeto some ate renascer
            if L_ref.montado or L_ref.morto or not o["vivo"] or o["cena"] != L_ref.cena:
                return
            if dist((L_ref.x, L_ref.y), (o["x"], o["y"])) > limite:
                return
            o["vivo"], o["morto_em"] = False, mundo.t
            L_ref.pegou += 1
            L_ref.loot_ate = mundo.t + 3.0          # v2.18: o jogo abre a janela "Searching"
            for q in L_ref.quests.values():
                if q["tipo"] == o["tipo"] and q["feito"] < q["qtd"]:
                    q["feito"] += 1

        def clique_centro():
            # clique direito no centro da tela = em cima do personagem: so pega objeto debaixo dele
            mundo.cliques_centro += 1
            for n in mundo.npcs:                         # v2.37: em cima de um NPC = abre o dialogo dele
                if n["cena"] == L_ref.cena and dist((L_ref.x, L_ref.y), (n["x"], n["y"])) <= mundo.alcance_npc_clique:
                    falar(n["tipo"], clique=True)
                    return
            for o in mundo.objetos:
                if o["vivo"] and o["cena"] == L_ref.cena and dist((L_ref.x, L_ref.y), (o["x"], o["y"])) <= mundo.alcance_centro:
                    pegar(o, mundo.alcance_centro)
                    return
        a.clique_centro = clique_centro
        a.loot_aberto = lambda: mundo.t < getattr(L_ref, "loot_ate", -1)

        def loot_pegar():
            if mundo.t < getattr(L_ref, "loot_ate", -1):
                L_ref.loot_ate = min(L_ref.loot_ate, mundo.t + 0.5)
        a.loot_pegar = loot_pegar

        def clique_tela(dx, dy):
            # v2.18: clique direito a dx,dy pixels do centro (= o personagem); px_unidade pixels por unidade do mapa,
            # y da tela para baixo = y do mapa para baixo. Objeto debaixo do clique: o personagem anda ate ele e pega.
            mundo.cliques_centro += 1
            tx = L_ref.x + dx / mundo.px_unidade
            ty = L_ref.y - dy / mundo.px_unidade
            for m in mundo.mobs.values():               # v2.41: clique que nao acerta o portao corta a abertura dele
                if m.porta and m.abrindo and m.abrindo[1] == L_ref.nome and dist((tx, ty), (m.x, m.y)) > mundo.portao_tela:
                    m.abrindo = None
                    mundo.portoes_cortados += 1
            for m in mundo.mobs.values():               # v2.39: portao (grande na tela): o clique seleciona e abre
                if m.porta and m.vivo and m.cena == L_ref.cena and dist((tx, ty), (m.x, m.y)) <= mundo.portao_tela:
                    if mundo.portao_seleciona:
                        L_ref.alvo = m.id
                    abrir_porta(m)
                    return
            for o in mundo.objetos:
                if o["vivo"] and o["cena"] == L_ref.cena and dist((tx, ty), (o["x"], o["y"])) <= mundo.alcance_centro:
                    if L_ref.montado:
                        return
                    L_ref.x, L_ref.y = o["x"], o["y"]
                    pegar(o, mundo.alcance_centro)
                    return
        a.clique_tela = clique_tela
        a.falar_obj = falar_obj
        a.npcs_tipo = npcs_tipo
        a.agora = lambda: mundo.t

        def estado(txt):
            # so o ultimo estado de cada tick conta (no mesmo tick o Sync escreve "helping" e a caca "Fighting")
            L_ref.estado_tick = str(txt)
        a.estado = estado

        def erro(msg):
            L_ref.erros.append((round(mundo.t, 1), str(msg)[:300]))
        a.erro = erro

        # quests
        def task_list():
            grupo = [tab({"Id": q["id"], "Name": q["nome"]}) for q in L_ref.quests.values()]
            return tab({1: tab(grupo)})
        a.task_list = task_list

        def task_info(qid):
            q = L_ref.quests.get(int(qid))
            if q is None:
                return None
            link = "task:locate?px=%d&py=%d&hint=%s&mapid=%d" % (q["x"], q["y"], q["mob"], q["cena"])
            npc = q["npc"]
            lentrega = "task:locate?px=%d&py=%d&hint=%s&mapid=%d" % (npc[2], npc[3], npc[0], npc[1])
            alvo = ('<Line><Item text="Kill "/><Item text="%s" hlink="%s"/><Item text=" %d/%d"/></Line>'
                    % (q["mob"], link, q["feito"], q["qtd"]))
            ent = ('<Line><Item text="Quest Notify Spot"/></Line><Line><Item text="%s" hlink="%s"/></Line>'
                   % (npc[0], lentrega))
            if q.get("partes"):
                pt = q.get("pt") or [0] * len(q["partes"])
                alvo = "".join('<Line><Item text="%s " /><Item text="%d/%d"/></Line>' % (pa["txt"], pt[k], pa["n"]) for k, pa in enumerate(q["partes"]))
            return tab({"Detail": tab({"target": ent + alvo, "request": ""})})
        a.task_info = task_info
        def pode_entregar(qid):
            q = L_ref.quests.get(int(qid))
            return bool(q) and q["feito"] >= q["qtd"]
        a.task_pode_entregar = pode_entregar

        # NPCs: lista da area, dialogo, entregar, aceitar
        def npcs_perto():
            perto = [n for n in mundo.npcs if n["cena"] == L_ref.cena and dist((L_ref.x, L_ref.y), (n["x"], n["y"])) <= 40]
            return (len(perto), tab([n["id"] for n in perto]))
        a.npcs_perto = npcs_perto

        def npc_info(oid):
            for n in mundo.npcs:
                if n["id"] == oid:
                    return (n["tipo"], n["nome"], n["x"], n["y"])
            return None
        a.npc_info = npc_info

        def abrir_porta(m):
            if m.vivo and m.porta and m.cena == L_ref.cena and m.abrindo is None and not L_ref.montado                     and dist((L_ref.x, L_ref.y), (m.x, m.y)) <= 15:
                m.abrindo = (mundo.t, L_ref.nome, L_ref.x, L_ref.y)

        def falar(tipo, clique=False):
            for m in mundo.mobs.values():               # v2.38: portao = clique de abrir
                if m.porta and m.tipo == int(tipo or 0):
                    abrir_porta(m)
                    return
            n = mundo.npc_por_tipo(int(tipo or 0))
            if n is None or n["cena"] != L_ref.cena or dist((L_ref.x, L_ref.y), (n["x"], n["y"])) > 8 or L_ref.morto:
                return
            if n.get("so_clique") and not clique:
                return                                   # v2.37: NPC sem "talk": so o clique abre
            for q in L_ref.quests.values():               # v2.281: pessoa que da o item na conversa
                for k, pa in enumerate(q.get("partes") or []):
                    if pa.get("fala") == n["tipo"]:
                        q["pt"] = q.get("pt") or [0] * len(q["partes"])
                        q["pt"][k] = pa["n"]
                        q["feito"] = sum(q["pt"])
            itens = []
            for qid in n["quests"]:
                q = L_ref.quests.get(qid)
                dq = mundo.quests[qid]                     # v2.281: quem da e quem recebe podem ser diferentes
                if dq.get("da") and n["tipo"] != (dq["recebe"] if q else dq["da"]):
                    continue
                if q and q["feito"] >= q["qtd"]:
                    if n.get("sem_fim"):                   # v2.109: NPC que nao oferece a entrega (Coward Aborigine 86)
                        itens.append('<Item text="Bye" hlink="String:NpcDialog:bye"/>')
                        continue
                    itens.append('<Item text="%s" hlink="String:task:TryFinish?id=%d&amp;npc=%d"/>' % (q["nome"], qid, n["id"]))
                elif q is None and (qid not in L_ref.feitas or mundo.quests[qid].get("repete")) and mundo.pode_hoje(L_ref, qid) and mundo.quests[qid].get("pre", 0) in (L_ref.feitas | {0}):
                    itens.append('<Item text="%s" hlink="String:task:TryAccept?id=%d&amp;npc=%d"/>'
                                 % (mundo.quests[qid]["nome"], qid, n["id"]))
            for f in n.get("func", []):                    # v2.110: loja / armazem / correio
                if f == "shop":
                    itens.append('<Item text="Buy Item" hlink="String:npc_shop:buy?owner_table_id=%d&amp;owner_object_id=%d"/>' % (n["tipo"], n["id"]))
                    itens.append('<Item text="Sell Item" hlink="String:npc_shop:sale?owner_table_id=%d&amp;owner_object_id=%d"/>' % (n["tipo"], n["id"]))
                elif f == "bank":
                    itens.append('<Item text="Warehouse" hlink="String:bank:show"/>')
                elif f == "mail":
                    itens.append('<Item text="Mail" hlink="String:mail:NA?NA=0"/>')
                elif f == "auction":                         # v2.120 (o auction_get vem antes, como no oficial)
                    itens.append('<Item text="Get items" hlink="String:auction_get:NA?NA=0"/>')
                    itens.append('<Item text="Auction" hlink="String:auction:NA?NA=0"/>')
            if n.get("conversa"):                         # v2.214: chefe de cave que comeca pela conversa
                itens.append('<Item text="Talk" hlink="String:NpcDialog:%s?npc=%d"/>' % (L_ref.passo_conversa.get(n["id"], "Step2"), n["id"]))
            dq = n.get("duelo")                           # v2.127: Nanmu Guard (quest 559): link do duelo
            if dq and dq in L_ref.quests and L_ref.quests[dq]["feito"] < L_ref.quests[dq]["qtd"]:
                itens.append('<Item text="Duel" hlink="String:NpcDialog:duel"/>')
            if n.get("sethome"):                          # v2.205: Teleport Stele
                itens.append('<Item text="Set Return Spot" hlink="String:sethome:home?npc=%d"/>' % n["id"])
            if n.get("entrada"):                          # v2.205: NPC de entrada da cave
                itens.append('<Item text="Enter" hlink="String:RequestIntoEctype:Cave?id=%d"/>' % n["entrada"][0])
            if n.get("guilda"):                           # v2.223: Janitor of Guild Demesne: (link, destino)
                itens.append('<Item text="Go" hlink="String:%s:NA?NA=0"/>' % n["guilda"][0])
            if n.get("saida"):                            # v2.97: NPC de saida da cave (RequestLeaveEctype)
                itens.append('<Item text="Leave" hlink="String:RequestLeaveEctype:Cave?id=%d"/>' % n["cena"])
            if n.get("estacao"):                          # v2.87: links das linhas de teleporte
                for de, para in mundo.linhas:
                    if de == n["estacao"] and mundo.nimbus:
                        itens.append('<Item text="St%d" hlink="String:NpcDialog:traffic%d?npc=%d"/>' % (para, para, n["id"]))
                    elif de == n["estacao"]:
                        itens.append('<Item text="To St%d" hlink="String:traffic:Station?from=%d&amp;to=%d"/>' % (para, de, para))
            texto = "<Line>" + "".join(itens) + "</Line>"
            L_ref.dialogo = n
            L_ref.fim_pendente = None                     # v2.104: falar de novo cancela o TryFinish pendente
            L_ref.L.execute("SIM_WIDGET('frmDialogerEx')._visivel = true")
            L_ref.eventos.append(("event_interactive_with_npc", [n["id"], texto]))
        a.falar = falar

        def npc_func_perto(func):
            for n in mundo.npcs:
                if func in n.get("func", []) and n["cena"] == L_ref.cena and dist((L_ref.x, L_ref.y), (n["x"], n["y"])) <= 8:
                    return n
            return None

        L_ref.passo_conversa = {}

        def post(link):
            link = str(link or "")
            m = re.match(r"NpcDialog:(Step2|Ready|traffic(\d+))\?npc=(\d+)", link)
            if m:                                           # v2.214
                n = next((x for x in mundo.npcs if x["id"] == int(m.group(3))), None)
                if n is None or n["cena"] != L_ref.cena or dist((L_ref.x, L_ref.y), (n["x"], n["y"])) > 8:
                    return
                if m.group(2):
                    e = mundo.estacoes.get(int(m.group(2)))
                    if mundo.nimbus and e:
                        L_ref.cena, L_ref.x, L_ref.y = e["cena"], e["x"], e["y"]
                        L_ref.destino, L_ref.dialogo = None, None
                        mundo.teleportes.append((round(mundo.t, 1), L_ref.nome, n.get("estacao"), int(m.group(2))))
                    return
                cv = n.get("conversa")
                if not cv:
                    return
                mundo.conversas.append((L_ref.nome, n["tipo"], m.group(1)))
                if cv.get("dois") and m.group(1) == "Step2":
                    L_ref.passo_conversa[n["id"]] = "Ready"
                    falar(n["tipo"])
                    return
                n["conversa"] = None

                def vira(n=n, cv=cv):
                    mundo.npcs.remove(n)
                    b = mundo.add_mob(cv["tipo"], cv["nome"], n["cena"], n["x"], n["y"], hp=600, dano=cv.get("dano", 5))
                    b.aggro = L_ref.nome
                    cv["mob"] = b
                mundo.viradas.append((mundo.t + cv.get("espera", 3), vira))
                return
            if link.startswith("NpcDialog:duel"):           # v2.127: o NPC vira inimigo de quem pediu
                for n in mundo.npcs:
                    if n.get("duelo") and n["cena"] == L_ref.cena and dist((L_ref.x, L_ref.y), (n["x"], n["y"])) <= 8:
                        m = mundo.add_mob(n["tipo"], n["nome"], n["cena"], n["x"] + 1, n["y"], hp=250, dano=10)
                        m.aggro = L_ref.nome
                        mundo.duelos.append((L_ref.nome, n["tipo"]))
                        break
                return
            if link.startswith("npc_shop:buy"):             # v2.137: janela de compra (nao deve abrir sozinha)
                mundo.compras_abertas.append(L_ref.nome)
                n = npc_func_perto("shop")                  # v2.142: loja com itens (pocoes) abre a janela
                if n and n.get("loja"):
                    L_ref.janela, L_ref.carrinho = ("compra", n), []
                    L_ref.L.execute("local f = SIM_WIDGET('frmNpcShopEx'); f._visivel = true; f._dados = {NpcId = %d, NpcObjectId = %d}" % (n["tipo"], n["id"]))
                    L_ref.eventos.append(("event_open_npc_shop", [n["tipo"], n["id"]]))
                return
            if link.startswith("npc_shop:sale"):            # v2.110
                n = npc_func_perto("shop")
                if n:
                    L_ref.janela, L_ref.carrinho = ("venda", n), []
                    L_ref.L.execute("local f = SIM_WIDGET('frmSaleShopEx'); f._visivel = true; f._dados = {NpcObjectId = %d}" % n["id"])
                    L_ref.eventos.append(("event_open_sale_shop", [n["tipo"], n["id"]]))
                return
            if link.startswith("bank:show"):
                n = npc_func_perto("bank")
                if n:
                    L_ref.janela = ("banco", n)
                    L_ref.L.execute("SIM_WIDGET('frmWarehouseEx')._visivel = true; UI_Bank_Npc_Object_Id = %d" % n["id"])
                    L_ref.eventos.append(("CEV_BANK_RECV_DATA", [n["id"]]))
                return
            if link.startswith("auction:"):                 # v2.120
                n = npc_func_perto("auction")
                if n:
                    L_ref.janela = ("leilao", n)
                    L_ref.L.execute("SIM_WIDGET('frmBuyAllEx')._visivel = true")
                    L_ref.eventos.append(("EVENT_UserViewAuction", [n["id"]]))
                return
            if link.startswith("mail:"):
                n = npc_func_perto("mail")
                if n or mundo.mail_longe:
                    L_ref.janela = ("correio", n)
                    L_ref.L.execute("SIM_WIDGET('frmMailEx')._visivel = true; SIM_WIDGET('frmSendMail')._visivel = false")
                    L_ref.eventos.append(("EVENT_ViewMail", [0]))
                return
            m = re.search(r"traffic:Station\?from=(\d+)&(?:amp;)?to=(\d+)", link)
            if m:                                       # v2.87: teleporte pela estacao (perto do NPC da estacao de saida)
                de, para = int(m.group(1)), int(m.group(2))
                n0, n1 = mundo.estacoes.get(de), mundo.estacoes.get(para)
                if (de, para) in mundo.linhas and n0 and n1 and n0["cena"] == L_ref.cena \
                        and dist((L_ref.x, L_ref.y), (n0["x"], n0["y"])) <= 10:
                    L_ref.cena, L_ref.x, L_ref.y = n1["cena"], n1["x"] + 2, n1["y"]
                    L_ref.dialogo = None
                    mundo.teleportes.append((round(mundo.t, 1), L_ref.nome, de, para))
                return
            if link.startswith("guildterr"):                # v2.223
                for n in mundo.npcs:
                    if n.get("guilda") and link.startswith(n["guilda"][0]) and not (getattr(L_ref, "sem_guilda", False) and "enter" in link) and n["cena"] == L_ref.cena \
                            and dist((L_ref.x, L_ref.y), (n["x"], n["y"])) <= 10:
                        L_ref.cena, L_ref.x, L_ref.y = n["guilda"][1]
                        L_ref.destino, L_ref.dialogo = None, None
                        L_ref.L.execute("SIM_WIDGET('frmDialogerEx')._visivel = false")
                        return
                return
            if link.startswith("sethome:"):                 # v2.205: Teleport Stele "Set Return Spot"
                mundo.sethome.append((round(mundo.t, 1), L_ref.nome))
                return
            if "RequestIntoEctype" in link:                # v2.205: entra na cave (perto do NPC de entrada)
                for n in mundo.npcs:
                    if n.get("entrada") and n["cena"] == L_ref.cena and dist((L_ref.x, L_ref.y), (n["x"], n["y"])) <= 10:
                        n.setdefault("pedidos", []).append((round(mundo.t, 1), L_ref.nome))
                        do_time = n.get("cave_do_time") and any(mundo.chars[k].cena == n["entrada"][0] for k in (L_ref.time or []) if k != L_ref.nome and k in mundo.chars)
                        if mundo.t < n.get("cheia_ate", 0) and not do_time:      # v3.13: limite de caves do servidor
                            n["recusas"] = n.get("recusas", 0) + 1
                            return
                        if n.get("vagas") is not None and not do_time:           # v3.13: vagas novas (a do time nao gasta)
                            if n["vagas"] <= 0:
                                n["recusas"] = n.get("recusas", 0) + 1
                                return
                            n["vagas"] -= 1
                        if n.get("limite") is not None:        # v2.229: o servidor recusa depois de N entradas
                            if n["limite"] <= 0:
                                n["recusas"] = n.get("recusas", 0) + 1
                                return
                            n["limite"] -= 1
                        L_ref.cena, L_ref.x, L_ref.y = n["entrada"]
                        L_ref.destino, L_ref.dialogo = None, None
                        L_ref.L.execute("SIM_WIDGET('frmDialogerEx')._visivel = false")
                        return
                return
            if "RequestLeaveEctype" in link:               # v2.97: sai da cave (perto do NPC de saida)
                for n in mundo.npcs:
                    if n.get("saida") and n["cena"] == L_ref.cena and dist((L_ref.x, L_ref.y), (n["x"], n["y"])) <= 10:
                        L_ref.cena, L_ref.x, L_ref.y = n["saida"]
                        L_ref.destino, L_ref.dialogo = None, None
                        mundo.saidas_cave.append((round(mundo.t, 1), L_ref.nome))
                        return
                return
            m = re.search(r"task:TryFinish\?id=(\d+)", link)
            if m:
                if mundo.dialogo_bloqueia_fim:
                    L_ref.fim_pendente = int(m.group(1))
                    return
                L_ref.eventos.append(("event_show_task_dialog", ["EV_TASK_DLG_TRYFINISH", int(m.group(1))]))
                return
            m = re.search(r"task:TryAccept\?id=(\d+)", link)
            if m:
                L_ref.aceitar_pendente = int(m.group(1))
                L_ref.L.execute("SIM_WIDGET('frmTaskEx')._visivel = true")   # o jogo abre a janela da quest
                L_ref.eventos.append(("event_show_task_dialog", ["EV_TASK_DLG_TRYACCEPT", int(m.group(1))]))
        a.post = post

        def finalizar(qid):
            q = L_ref.quests.get(int(qid))
            if not q or q["feito"] < q["qtd"]:
                return False
            del L_ref.quests[int(qid)]
            L_ref.feitas.add(int(qid))
            for cid, n in mundo.quests[int(qid)].get("da_itens", []):   # v2.205: a entrega da item (Hell Print)
                L_ref.dar_item(cid, n=n)
            L_ref.entregues.append((round(mundo.t, 1), int(qid)))
            L_ref.eventos.append(("event_update_task", [0]))
            return True
        a.finalizar = finalizar

        def aceitar(qid=None):
            qid = int(qid or L_ref.aceitar_pendente or 0)
            if qid and qid in mundo.quests and qid not in L_ref.quests and (qid not in L_ref.feitas or mundo.quests[qid].get("repete")) and mundo.pode_hoje(L_ref, qid):   # v2.113: reputacao se pega de novo
                q = dict(mundo.quests[qid])
                q["feito"] = 0
                L_ref.quests[qid] = q
                L_ref.aceitas.append((round(mundo.t, 1), qid))
                L_ref.eventos.append(("event_update_task", [0]))
            L_ref.aceitar_pendente = None
            L_ref.L.execute("SIM_WIDGET('frmTaskEx')._visivel = false")
        a.aceitar = aceitar

        # ----- v2.110: bolsa, venda, armazem, correio -----
        def bolsa_dim(b):
            return (L_ref.bolsa_dim[0], L_ref.bolsa_dim[1], 0, False, False) if int(b) == 0 else None
        a.bolsa_dim = bolsa_dim

        def bolsa_item(b, l, c):
            v = L_ref.bolsa.get((int(b), int(l), int(c)))
            return (v["oid"], v["cid"]) if v else None
        a.bolsa_item = bolsa_item

        def item_info(oid):
            _, v = L_ref.item_por_oid(oid)
            return tab({"Count": v["n"], "Color": v["cor"], "TableId": v["cid"]}) if v else None
        a.item_info = item_info

        def classe(cid):
            i = mundo.itens.get(int(cid or 0))
            if i is None:
                return tab({"Name": "Item %s" % cid, "Type": 50})
            return tab({"Name": i["nome"], "Type": i["tipo"], "IsCountable": i["contavel"], "MaxCount": i["max"],
                        "InitCount": i.get("init", 1)})
        a.classe = classe

        # ----- v2.142: loja de compra (pocoes) e pet -----
        def loja_aberta():
            return L_ref.janela and L_ref.janela[0] == "compra" and L_ref.L.eval("SIM_WIDGET('frmNpcShopEx')._visivel == true")

        def shop_info(npc_id, npc_oid):
            if not loja_aberta():
                return None
            return tab({"ItemCount": tab({"NormalItem": len(L_ref.janela[1]["loja"]), "LimitItem": 0})})
        a.shop_info = shop_info

        def shop_item(npc_id, npc_oid, tp, i):
            if not loja_aberta():
                return None
            cid, preco = L_ref.janela[1]["loja"][int(i)]
            return tab({"NormalItemList": tab({"TableID": cid, "Price": preco})})
        a.shop_item = shop_item

        def por_compra(npc_id, npc_oid, tp, i):
            if not loja_aberta() or len(L_ref.carrinho) >= mundo.carrinho_max:
                return False
            L_ref.carrinho.append(L_ref.janela[1]["loja"][int(i)])
            return True
        a.por_compra = por_compra

        def comprar(npc_oid):
            if not loja_aberta():
                return False
            custo = sum(p for _c, p in L_ref.carrinho)
            if custo > L_ref.dinheiro:
                return False
            for cid, _p in L_ref.carrinho:
                n = mundo.itens[cid].get("init", 1)
                pilha = next((v for v in L_ref.bolsa.values() if v["cid"] == cid and v["n"] + n <= mundo.itens[cid]["max"]), None)
                if pilha:
                    pilha["n"] += n
                else:
                    L_ref.dar_item(cid, n)
                L_ref.comprados.append((round(mundo.t, 1), cid, n))
            L_ref.dinheiro -= custo
            L_ref.carrinho = []
            return True
        a.comprar = comprar

        def pet_dados():
            p = L_ref.pet
            if not p:
                return None
            return (p["id"], False, 0, 1, p["alegria"])
        a.pet_dados = pet_dados

        def usar_oid(oid):
            k, v = L_ref.item_por_oid(oid)
            if not k:
                return
            i = mundo.itens.get(v["cid"])
            if i and i.get("teleporta"):                   # v2.205: Teleport Stone: uso parado, nao gasta
                L_ref.usos.append((mundo.t, v["cid"]))
                if not L_ref.montado and v["cid"] in ITEM_DESTINO:
                    L_ref.usando = (v["cid"], mundo.t, L_ref.x, L_ref.y)
                return
            if i and i.get("invoca"):                      # v2.205: Hell Print invoca o Hell Fiend ali
                tp, nm, hp = i["invoca"]
                mundo.add_mob(tp, nm, L_ref.cena, L_ref.x + 1.5, L_ref.y, hp=hp, dano=5)
                mundo.invocados.append((round(mundo.t, 1), L_ref.nome))
            if i and i["tipo"] == 70 and L_ref.pet:
                L_ref.pet["alegria"] = min(100, L_ref.pet["alegria"] + 5)
                L_ref.pet_comeu += 1
            v["n"] -= 1
            if v["n"] <= 0:
                del L_ref.bolsa[k]
        a.usar_oid = usar_oid

        def pode_vender():
            if not L_ref.janela or L_ref.janela[0] != "venda":
                return tab([])
            return tab([tab({"ObjectId": v["oid"]}) for v in L_ref.bolsa.values()
                        if mundo.itens.get(v["cid"], {}).get("vende")])
        a.pode_vender = pode_vender
        a.carrinho = lambda: tab(list(L_ref.carrinho))

        def por_venda(oid):
            if not L_ref.janela or L_ref.janela[0] != "venda" or len(L_ref.carrinho) >= mundo.carrinho_max:
                return False
            _, v = L_ref.item_por_oid(oid)
            if v is None or not mundo.itens.get(v["cid"], {}).get("vende") or oid in L_ref.carrinho:
                return False
            L_ref.carrinho.append(oid)
            return True
        a.por_venda = por_venda

        def vender(npc):
            if not L_ref.janela or L_ref.janela[0] != "venda":
                return False
            for oid in L_ref.carrinho:
                k, v = L_ref.item_por_oid(oid)
                if k:
                    L_ref.vendidos.append((round(mundo.t, 1), v["cid"], v["cor"]))
                    L_ref.dinheiro += 10
                    del L_ref.bolsa[k]
            L_ref.fechar_janela()                       # o botao Sell fecha a janela
            return True
        a.vender = vender

        a.banco_dim = lambda: L_ref.banco_dim

        def banco_item(i, j):
            v = L_ref.banco.get((int(i), int(j)))
            return ("icone", v["n"] if mundo.itens[v["cid"]]["contavel"] else -1, v["oid"], v["cid"]) if v else None
        a.banco_item = banco_item

        def guardar(oid, i, j, npc):
            if not L_ref.janela or L_ref.janela[0] != "banco" or int(npc or 0) != L_ref.janela[1]["id"]:
                return
            k, v = L_ref.item_por_oid(oid)
            if k is None or not mundo.itens.get(v["cid"], {}).get("banco", True):
                return
            alvo = L_ref.banco.get((int(i), int(j)))
            if alvo is None:
                L_ref.banco[(int(i), int(j))] = v
                del L_ref.bolsa[k]
                return
            ci = mundo.itens.get(v["cid"], {})
            if alvo["cid"] == v["cid"] and ci.get("contavel") and alvo["n"] < ci["max"]:
                if alvo["n"] + v["n"] > ci["max"]:      # o jogo recusa a soma acima do maximo (log do Char30 01/01/2027)
                    return
                p = v["n"]
                alvo["n"] += p
                v["n"] -= p
                if v["n"] <= 0:
                    del L_ref.bolsa[k]
        a.guardar = guardar

        def mostrar_outbox():
            L_ref.L.execute("SIM_WIDGET('frmSendMail')._visivel = true")
        a.mostrar_outbox = mostrar_outbox

        def mandar_carta(titulo, para, texto, oid, dinheiro):
            if not L_ref.janela or L_ref.janela[0] != "correio":
                if not mundo.mail_direto:      # v2.112: servidor que so aceita com o Post Officer = sem resposta
                    if mundo.mail_recusa:      # v2.113: oficial: recusa (result 0) sem a janela aberta pelo NPC
                        L_ref.eventos.append(("EVENT_SendMailResult", [0]))
                    return
                mundo.cartas_diretas += 1
            k, v = L_ref.item_por_oid(oid) if oid else (None, None)
            din = int(dinheiro or 0)
            post = 1000 if (k is not None or din > 0) else 10
            ok = bool(para) and bool(titulo) and (k is not None or not oid) and L_ref.dinheiro >= post + din
            if ok:
                L_ref.dinheiro -= post + din
                if k is not None:
                    del L_ref.bolsa[k]
                if v:                      # v2.278: chega na caixa do destinatario (com outro id de objeto)
                    mundo.prox_id += 1
                    mundo.caixas.setdefault(str(para), []).append({"de": L_ref.nome, "titulo": str(titulo), "oid": mundo.prox_id, "v": dict(v), "t": len(mundo.cartas) + 1})
                mundo.cartas.append((round(mundo.t, 1), L_ref.nome, str(para), str(titulo),
                                     v["cid"] if v else 0, v["n"] if v else 0))
            L_ref.eventos.append(("EVENT_SendMailResult", [1 if ok else 0]))
        a.mandar_carta = mandar_carta

        def caixa():
            cx = mundo.caixas.get(L_ref.nome, [])
            r = {}
            for i, m in enumerate(cx, 1):
                it = tab({"ObjectId": m["oid"], "Icon": "ic", "Count": 1}) if m["v"] else tab({})
                r[i] = tab({"SenderName": m["de"], "Title": m["titulo"], "StartTime": m["t"], "Item": it, "Money": tab({})})
            return len(cx), tab(r)

        def carta_item(i):
            cx = mundo.caixas.get(L_ref.nome, [])
            if L_ref.janela and L_ref.janela[0] == "correio" and 0 <= int(i) < len(cx) and cx[int(i)]["v"]:
                m = cx[int(i)]
                o = L_ref.dar_item(m["v"]["cid"], cor=m["v"]["cor"])
                if o:
                    m["v"] = None

        def carta_apagar(i):
            cx = mundo.caixas.get(L_ref.nome, [])
            if 0 <= int(i) < len(cx) and not cx[int(i)]["v"]:
                del cx[int(i)]
        a.caixa, a.carta_item, a.carta_apagar = caixa, carta_item, carta_apagar

        # v2.120: leilao (frm_buy_ex.lua do oficial)
        LE = {"oid": None, "dur": None, "i": None, "b": None, "busca": [], "tipo": None, "nome": ""}

        def no_leilao():
            return L_ref.janela is not None and L_ref.janela[0] == "leilao"

        def le_item(oid):
            k, v = L_ref.item_por_oid(oid)
            if not no_leilao() or k is None or mundo.itens.get(v["cid"], {}).get("preso"):
                return False
            LE["oid"] = oid
            return True
        a.le_item = le_item

        def le_dur(d):
            LE["dur"] = int(d)
            return True
        a.le_dur = le_dur

        def le_preco(i, b):
            i, b = int(i or 0), int(b or 0)
            if i <= 0 or (b > 0 and b < i):
                return False
            LE["i"], LE["b"] = i, b
            return True
        a.le_preco = le_preco
        a.le_taxa = lambda: getattr(mundo, "leilao_taxa", 50)

        def le_vender():
            k, v = L_ref.item_por_oid(LE["oid"]) if LE["oid"] else (None, None)
            tx = getattr(mundo, "leilao_taxa", 50)
            if not no_leilao() or k is None or LE["i"] is None or LE["dur"] is None or L_ref.dinheiro < tx:
                return False
            L_ref.dinheiro -= tx
            del L_ref.bolsa[k]
            mundo.leiloes.append((round(mundo.t, 1), L_ref.nome, v["cid"], v["n"], LE["i"], LE["b"], LE["dur"]))
            LE.update({"oid": None, "dur": None, "i": None, "b": None})
            L_ref.eventos.append(("EVENT_UserAuctionRep", [1]))
            return True
        a.le_vender = le_vender

        def le_tipo(tp):
            LE["tipo"] = str(tp)
        a.le_tipo = le_tipo

        def le_nome(n):
            LE["nome"] = str(n or "")
        a.le_nome = le_nome

        def le_buscar():
            if not no_leilao():
                return
            if LE["tipo"] in (None, "EV_AUCTION_BROWSE_TYPE_ALL"):
                lst = list(mundo.leilao_mercado)
            else:
                lst = [x for x in mundo.leilao_mercado if x["cat"] == LE["tipo"]]
            if LE["nome"]:                           # v2.123: busca por nome (parte do nome, sem maiusculas)
                lst = [x for x in lst if LE["nome"].lower() in mundo.itens[x["cid"]]["nome"].lower()]
            elif LE["tipo"] in (None, "EV_AUCTION_BROWSE_TYPE_ALL") and mundo.leilao_cap:
                lst = lst[:mundo.leilao_cap]
            if mundo.leilao_cap_cat:
                lst = lst[:mundo.leilao_cap_cat]
            mundo.leilao_nomes_buscados = getattr(mundo, "leilao_nomes_buscados", []) + [LE["nome"]]
            LE["busca"] = lst
            mundo.leilao_buscas = getattr(mundo, "leilao_buscas", 0) + 1
            L_ref.eventos.append(("EVENT_AuctionBrowseUpdate", []))
        a.le_buscar = le_buscar
        a.le_n = lambda: len(LE["busca"])

        def le_info(i):
            i = int(i)
            if i < 0 or i >= len(LE["busca"]):
                return None
            x = LE["busca"][i]
            return tab({"Id64": x["id"], "ItemObjectId": x["id"], "OwnerName": "Seller", "BuyerName": "",
                        "BasePrice": x["base"], "UniquePrice": x["uni"], "BidPrice": x["bid"], "PassTime": 0,
                        "Duration": 24})
        a.le_info = le_info

        def le_obj(oid):
            for x in mundo.leilao_mercado:
                if x["id"] == oid:
                    return tab({"TableId": x["cid"], "Count": x["n"], "ColorShow": 0})
            return None
        a.le_obj = le_obj
        return a

    def lua_tick(self, dt):
        if self.L is None:
            return
        if self.fim_pendente and not self.L.eval("SIM_WIDGET('frmDialogerEx')._visivel == true"):
            self.eventos.append(("event_show_task_dialog", ["EV_TASK_DLG_TRYFINISH", self.fim_pendente]))
            self.fim_pendente = None
        if self.janela and self.janela[1] is not None and (self.janela[1]["cena"] != self.cena or
                dist((self.x, self.y), (self.janela[1]["x"], self.janela[1]["y"])) > 8):
            self.fechar_janela()
        if self.janela and self.janela[0] == "correio" and self.janela[1] is None and self.mundo.mail_fecha_longe:
            self.fechar_janela()
        evs, self.eventos = self.eventos, []
        for ev, args in evs:
            try:
                self.L.globals().SIM_EVENTO(ev, self.L.table_from(args))
            except Exception as e:
                self.erros.append((round(self.mundo.t, 1), "EVENTO %s: %s" % (ev, str(e)[:300])))
        try:
            self.L.globals().SIM_TICK(dt * 1000.0)
        except Exception as e:      # erro fora de pcall = o OnUpdate do jogo pararia
            self.erros.append((round(self.mundo.t, 1), "FORA DE PCALL: " + str(e)[:300]))
        if self.L.globals().SIM_ID_ERRO:      # v3.25: mesmo dentro de pcall: no jogo isto trava o client
            raise RuntimeError(str(self.L.globals().SIM_ID_ERRO)[:900])
        est = getattr(self, "estado_tick", None)
        if est is not None and est != self.ultimo_estado:
            self.ultimo_estado = est
            self.estados.append((self.mundo.t, est))
        self.amostras.append((self.mundo.t, self.x, self.y, self.alvo, self.montado, self.hp))

    def lua(self, codigo):
        return self.L.execute(codigo)

    def dar_item(self, cid, n=1, cor=0):
        """v2.110: item novo no 1o espaco livre da bolsa"""
        li, co = self.bolsa_dim
        for l in range(li):
            for c in range(co):
                if (0, l, c) not in self.bolsa:
                    self.mundo.prox_id += 1
                    self.bolsa[(0, l, c)] = {"oid": self.mundo.prox_id, "cid": cid, "n": n, "cor": cor}
                    return self.mundo.prox_id
        raise ValueError("bolsa cheia")

    def item_por_oid(self, oid):
        for k, v in self.bolsa.items():
            if v["oid"] == oid:
                return k, v
        return None, None

    def fechar_janela(self):
        if self.janela:
            w = {"venda": "frmSaleShopEx", "banco": "frmWarehouseEx", "correio": "frmMailEx",
                 "leilao": "frmBuyAllEx", "compra": "frmNpcShopEx"}[self.janela[0]]
            self.L.execute("SIM_WIDGET('%s')._visivel = false" % w)
        self.janela, self.carrinho = None, []

    def dar_quest(self, qid, feito=0, marcar=True):
        q = dict(self.mundo.quests[qid])
        q["feito"] = feito
        self.quests[qid] = q
        if marcar:
            self.lua("WBOT_SetCfg('WBotQSel', '%s')" % ",".join(str(k) for k in self.quests))


def rodar(mundo, segundos, dt=0.2):
    n = int(segundos / dt)
    for _ in range(n):
        mundo.passo(dt)
