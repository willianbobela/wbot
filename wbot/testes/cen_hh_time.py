"""Happiness Hall com um time como o do usuario (v2.243): lider rodando a cave, 3 fadas e 1 maga so em Follow; todos os mobs
nos spawns reais, agressivos, com a vida e a velocidade reais (npc.dat) e chamando o parceiro do lado. Reprova se o lider
puxa mob parado, junta gente demais, larga quem esta lutando, comeca boss com o time longe / ferido ou se alguem morre."""
import math

VISTA = {}          # tipo -> alcance de visao (unidades)
HP = {267: 2608, 268: 2764, 269: 2925, 270: 2764, 271: 2925, 272: 3091, 276: 3263, 277: 3440,
      260: 9000, 263: 16713, 266: 17663, 280: 8357, 262: 17000, 264: 18000}
BOSS = (260, 263, 280, 262, 264)


def monta(cen, sim, modo, sel, ini, semente=2440, so=None):
    w = sim.Mundo(semente)
    w.renascer, w.escala_mob = 9999, 22
    mobs = []
    for t, ps in cen.HH_SPAWN.items():
        for x, y in ps:
            if so and not (so[0] <= x <= so[2] and so[1] <= y <= so[3]):
                continue
            grande = t in BOSS or t == 266
            m = w.add_mob(t, cen.HH_NOME[t], 3, x, y, hp=HP.get(t, 2900), dano=45 if grande else 18, agressivo=VISTA.get(t, 10), vel=7.5)
            if t == 263:
                m.area, m.area_dano = 5.0, 60
            mobs.append(m)
    w.add_npc(417, "Servant Child", 3, 530, 121)["saida"] = (1, -343, -287)
    w.add_npc(279, "Elite Axe Monk Soldier ", 3, 55, 30)["saida"] = (1, -343, -287)
    x, y = ini
    g = w.add_char("Char30", x=x, y=y, campos=cen.CAMPOS, hp=2646, dano=110,
                   cfg={"WBotCaveRun": modo, "WBotBoss3": sel, "WBotMontar": "0", "WBotCaveMode": "1", "WBotCvHpOn": "1", "WBotCvHp": "60"})
    fol = {"WBotFollow": "1", "WBotFollowAlvo": "1", "WBotFollowWaitOn": "1", "WBotFollowWait": "2", "WBotMontar": "0",
           "WBotCvHpOn": "1", "WBotCvHp": "60", "WBotFollowDef": "1"}
    fay = dict(fol, WBotFay="1", WBotFKeys="7", WBotFIni="70", WBotFAte="95")
    seg = [w.add_char("Char23", x=x - 1, y=y, campos=cen.CAMPOS, cfg=fol, hp=2114, dano=120)]
    for i, (n, h) in enumerate((("Char18", 2007), ("Char20", 1541), ("Char21", 1826))):
        seg.append(w.add_char(n, x=x, y=y - 1 - i, classe="EV_PARTY_BH", campos=cen.CAMPOS, cfg=fay, hp=h, dano=70))
    cs = [g] + seg
    w.formar_time("Char30", [c.nome for c in cs])
    for c in cs:
        c.cena, c.vel = 3, 5.7
        c.carregar()
    w.grade = cen.grade_da_cave(g.L, 3)
    for c in seg[1:]:
        c.lua("SIM_LIGAR_CURA(); SIM_CAMPO('ebFKeys', '7'); SIM_CAMPO('ebFIni', '70'); SIM_CAMPO('ebFAte', '95'); WBOT_FayCarregar()")
    for c in cs:
        c.lua("WBOT_LigarDesligar()")
    return w, cs, mobs


def roda(w, cs, mobs, ate, limite, fala=False):
    g = cs[0]
    D = dict(puxados=[], maxag=0, largou=0.0, boss=[], mortes=[], passos=[])
    larg = 0.0
    ant = {m.id: m.aggro for m in mobs}
    vistos, mortos = set(), set()
    while w.t < limite and not ate():
        antes = {m.id: (m.hp, m.aggro) for m in mobs}
        w.passo(0.2)
        st = str(g.L.eval("SIM_WIDGET('lbEstado')._texto"))
        for m in mobs:
            h0, a0 = antes[m.id]
            if m.vivo and m.aggro and not a0:          # chama quem esta do lado
                for o in mobs:
                    if o is not m and o.vivo and not o.aggro and o.tipo not in BOSS and math.hypot(o.x - m.x, o.y - m.y) <= 8:
                        o.aggro = m.aggro
            if h0 == m.maxhp and m.hp < m.maxhp:
                if a0 is None and m.tipo not in BOSS:
                    quem = [c.nome for c in cs if c.alvo == m.id]
                    D["puxados"].append((round(w.t), m.nome.strip(), quem))
                if m.tipo in BOSS or m.tipo == 266:
                    D["boss"].append((round(w.t), m.nome, round(max(math.hypot(g.x - c.x, g.y - c.y) for c in cs)),
                                      round(min(c.hp * 100 / c.maxhp for c in cs)), a0, st))
        ag = [m for m in mobs if m.vivo and m.aggro]
        D["maxag"] = max(D["maxag"], len(ag))
        lutando = [c for c in cs[1:] if any(m.aggro == c.nome for m in ag)]
        longe = [c for c in lutando if math.hypot(c.x - g.x, c.y - g.y) > 20]
        larg = larg + 0.2 if longe and not any(m.aggro == "Char30" for m in ag) else 0.0
        D["largou"] = max(D["largou"], larg)
        for c in cs:
            if c.morto and c.nome not in mortos:
                mortos.add(c.nome)
                D["mortes"].append((round(w.t), c.nome, round(c.x), round(c.y), len(ag)))
        if fala and int(w.t * 5) % 25 == 0:
            print("%4d ag%d %s" % (w.t, len(ag), " | ".join("%s %d,%d %d%% %s" % (c.nome[3:], c.x, c.y, c.hp * 100 / c.maxhp, str(c.L.eval("SIM_WIDGET('lbEstado')._texto"))[:46]) for c in cs)), flush=True)
        if len(D["mortes"]) >= 3:
            break
    return D
