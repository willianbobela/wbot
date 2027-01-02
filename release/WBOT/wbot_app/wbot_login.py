"""WBOT v2.180: login automatico do client oficial 6403 (lado do WBOT.bat). Refeito do zero a pedido do usuario
("refaca o sistema todo de login, mais organizado, e que nao erre a senha mesmo com o usuario mexendo no PC").

POR QUE A SENHA SAIA ERRADA (achado em 09/12 no client 6403, desmontando o dump e o script local/common/help/help_lgs.xml)
  O campo de senha do login nao guarda a senha. Cada letra digitada vai para um script de protecao (estado Lua proprio em
  [UiLayerLogin+0x2ac], funcao OnKC) que a guarda numa tabela escondida e, para cada letra, posta 1 a 3 eventos "SI"; o
  tratador (0x79CE60 -> OnSI) INJETA uma letra falsa aleatoria pelo teclado do Windows (keybd_event, vai para a janela
  que estiver na frente) e a anota numa fila. Quando uma letra chega ao campo igual a 1a da fila de falsas, ela e jogada
  fora (e a falsa sai da fila). Com o jogo em segundo plano (o usuario usando o PC) as falsas iam parar no programa do
  usuario, nunca voltavam, e as letras REAIS da senha iguais a elas eram descartadas: senha errada, sem regra. E o
  "limpar o campo e digitar de novo" so apagava os asteriscos; a copia escondida continuava com as letras anteriores e a
  2a tentativa somava as duas (o "caos" das novas tentativas).

COMO FUNCIONA AGORA (sem teclado, sem clique, sem janela na frente)
  1. Patch (wbot_client.montar_senha / por_login): desliga as letras falsas (PE 0x79CA30 = ret; SI 0x79CE60 = ret 4) e
     poe o comando nativo "WBOTJ<f>" no uiSendTestEvent. O WBOTJ, de dentro do client e numa chamada so:
       - acha a tela de login pelo gerente de telas ([[0x113E2F8]+0x10], vtable 0xEADBB4), o script e o campo;
       - poe um '*' por letra no campo (so o desenho, 0xC2F570);
       - zera a fila de falsas e a copia escondida (d1(2,0) e d1(1,0) do proprio script);
       - entrega as letras ao script, uma a uma, como o campo faria (OnKC(0, i, 3, letra));
       - apaga a senha da memoria (diag+0x130) e grava o resultado (diag+0x1B4: 0x100+n ok; 1 nada; 2 sem tela; 3 sem
         script; 4 sem campo);
       - com f = '1', aperta o OK do login (0x79E290, o mesmo do botao).
  2. Este modulo (WBOT.bat) so pe a senha salva em diag+0x130 quando o Lua pede, e diz ao Lua que ela esta la.

PROTOCOLO (um client = uma "ficha", gerada pelo Lua; os arquivos ficam em <ui do WBOT>/)
  Lua -> WBOT.bat
    * aviso de presenca, pela memoria ("WBOTEM<texto>" + contador M), a cada 0,5 s:
        "L\t<ficha>\t<conta no campo Account>"              tela de login (quadro de login visivel)
        "S\t<ficha>\t<flags>\t<mundo selecionado>"            tela de personagens; flags: 'L' = lista de mundos na tela,
                                                               'Q' = ainda nesta tela depois da queda
    * pedidos, por arquivo wbot_lq_<ficha>.txt (linhas "seq\tcomando\t...", o Lua regrava com as ultimas 8):
        "senha\t<conta>\t<ok 0/1>"    poe a senha salva desta conta na memoria (clique na lista)
        "tentou\t<conta>"             o jogador apertou OK (campo de senha esvaziou): vale para o "Retry"
        "parar"                       o jogador mudou a conta do campo: acabou a tentativa
  WBOT.bat -> Lua, por arquivo wbot_r_<ficha>.txt (linhas "seq\tcomando\t...", as ultimas 8):
        "senha\t<conta>\t<n>\t<ok>"   a senha (n letras) esta na memoria: o Lua manda "WBOTJ<ok>"
        "semsenha\t<conta>"           conta sem senha salva
        "entrar\t<conta>\t<n>\t<motivo>"  nova tentativa pedida pelo WBOT.bat (Retry, queda, + Open): o Lua fecha as
                                      caixas (WBOTX), poe a conta no campo e manda "WBOTJ1"
        "voltar"                      (tela de personagens) a conexao caiu: voltar ao login
        "mundo\t<nome>"               (tela de personagens) escolher este mundo
        "fora\t<motivo>"              servidor de login fora do ar ("server") ou PC sem internet ("internet"): so aviso
        "escolha"                     (tela de personagens) sem mundo guardado: o jogador escolhe

REGRA DO USUARIO (07/12): nunca entrar sozinho numa tela de login sem acao do jogador. Uma tentativa so nasce de um
clique na lista (ou do OK manual), do "+ Open" ou de uma queda na escolha do mundo durante uma tentativa; acaba quando o
client entra no jogo (avisos param), quando o jogador troca a conta do campo, ou com "Retry" desligado.
"""
import os
import re
import threading
import time

# ---------------------------------------------------------------------------------------------------------------- tempos
CANCELA_FECHA = 25      # v3.0: s para sair da fila / tela de personagens depois do Cancel; passou = fecha o client
TRAVADO_ESPERA = 90     # v2.289: s com a janela sem responder no jogo = client travado: fecha e abre de novo
CONTA_LOGADA = 4        # s sem aviso de nenhuma tela = entrou no jogo (conta logada naquele client)
RE_ESPERA = 20          # s ainda no login depois do OK = nao entrou (servidor ocupado, caiu...): tenta de novo
RE_OCUPADO = (5, 10)    # v2.253: s depois da recusa ("Login server is busy") para tentar de novo: as 5 primeiras / depois
QJ_ESPERA = 3           # v2.253: s sem aviso do login/mundos para a caixa contar como queda no jogo (tela desconhecida)
RE_MUNDO_ESPERA = 20    # s ainda na lista de mundos depois de pedir o mundo = pede de novo
MUNDO_CONFIRMA = 10     # (sem uso desde a v2.181: o mundo vale quando o client entra no jogo)
JOGAR_ESPERA = 2         # s depois de a lista de mundos sumir: escolhe o personagem e aperta Enter Game
JOGAR_REPETE = 32        # s (o botao Enter Game tem recarga de 30 s) ainda na tela de personagens: Enter Game de novo
JOGAR_VEZES = 4          # vezes
QUEDA_ENTER = 30        # s: depois de uma queda, Enter na caixa "Connection interrupted" so neste prazo
SENHA_VALE = 10         # s que a senha fica na memoria do client esperando o WBOTJ; depois e apagada
SRV_TESTE = 20          # v2.272: s entre um teste de conexao com o servidor de login e o proximo (so com alguem querendo entrar)
SRV_FALHAS = 2          # testes seguidos sem resposta = servidor fora do ar: ninguem tenta entrar
SRV_REAL = 600          # s: mesmo "fora do ar", 1 client tenta de verdade (o teste pode estar errado)
SRV_REAL_VALE = 90      # s que esse client pode insistir
SRV_PASSO = 3           # s entre um client e outro quando o servidor volta (sem todos no mesmo segundo)
SRV_AVISO = 60          # s entre os avisos "server offline" na tela do client
SRV_VOLTA = 900         # s depois de o servidor voltar: as quedas dele nao contam no limite de reaberturas
MUNDO_VEZES = 6         # v2.272: pedidos do mundo sem resultado (2 min): a conexao morreu, volta ao login
MASSA_CONTAS, MASSA_JANELA = 4, 180   # quedas de 4 contas em 3 min = queda geral: nao conta no limite de reaberturas
ENTER_INTERVALO = 2     # s entre Enters na caixa "Connection interrupted"
ABRIR_INTERVALO = 1.5   # s entre um client e o proximo no "+ Open"
ABRIR_PRAZO = 180       # s para o client novo do "+ Open" chegar a tela de login
RESPOSTAS = 8           # linhas guardadas nos arquivos de pedido/resposta

# memoria do patch (diag = cave+0xE00; ver wbot_client.montar_tab / montar_senha)
D_AVISO = 12            # contador M (aviso), byte diag+12
D_TEXTO = 0x10          # texto do "WBOTE" (0xC0 bytes)
D_SENHA = 0x130         # senha para o WBOTJ (0x80 bytes)
D_STATUS = 0x1B4        # resultado do ultimo WBOTJ
D_CHAMADAS = 0x1B8      # contador de WBOTJ
D_QUEDAS = 0x1D0        # contador das quedas na tela de personagens (gancho do 0x7A4520/...)
D_QJOGO = 0x1D8         # v2.185: caixa "Connection interrupted" dentro do jogo (gancho do 0x7ACED0)
D_RELOGIN = 0x1DC       # v2.185: botao Re-Login ("WBOTG")
D_FLAG_LOGIN = 0x1E0    # v2.185: 1 = o OK dessa caixa vai a tela de login (0 = fecha o client, como o jogo)
D_OKLOGIN = 0x1E8       # v2.232: contador dos OK dessa caixa que foram a tela de login (Re-Login)
D_SAIDA = 0x1F0         # v2.225: 1 = o jogador saiu por querer (Exit Game + OK / X da janela)
D_FILA = 0x1F8          # v3.0: numero na fila do servidor ("Queue to Login"; 0 = fora dela)
D_SAIDA_ON = 0x1F4      # v2.225: 1 = este client avisa a saida (sem isso nao reabre)
SAIDA_COD = 0x57        # codigo do processo na saida por querer
REABRIR_PRAZO_TRAVADO = 1800   # v3.16: client travado pode levar minutos para o Windows terminar de fechar
REABRIR_PRAZO = 120     # v2.196: o client que fecha ate 2 min depois da queda no jogo e reaberto
REABRIR_MAX = 5         # no maximo 5 reaberturas por conta em 30 min
REABRIR_JANELA = 1800
REABRIR_CURTO = 150     # v2.197: cair menos de 150 s depois de entrar, 2 vezes seguidas = nao reabre mais
REABRIR_ESPERA = 4      # s antes de abrir o client novo (o servidor tira o personagem antigo)
JOGO_FECHA = 5          # v2.232: s com a caixa da queda na tela (sem sinal de Exit Game): fecha o client e reabre
JOGO_ENTER = 1.5        # s depois da caixa: Enter nela (o OK)
JOGO_ENTER_VEZES = 6    # Enter de novo a cada ENTER_INTERVALO enquanto a tela de login nao aparece

STATUS = {1: "no password was waiting", 2: "login screen not found", 3: "protection script not found",
          4: "password field not found"}


def _ler_linhas(arq, cod="latin-1"):
    try:
        with open(arq, encoding=cod, errors="replace") as f:
            return [l.rstrip("\r\n") for l in f if l.strip()]
    except OSError:
        return []


def _gravar(arq, txt, cod="latin-1"):
    try:
        with open(arq + ".tmp", "w", encoding=cod, errors="replace", newline="") as f:
            f.write(txt)
        os.replace(arq + ".tmp", arq)
        return True
    except OSError:
        return False


def chave_mundo(m):
    """v3.8: o mundo sem "(NEW)" / "[NEW]" (White Horse [NEW] virou White Horse), so letras e numeros. Igual ao
    WBOT_MundoChave do src/00_base.lua."""
    return re.sub("[^A-Za-z0-9]", "_", re.sub(r"\s*[\[(]\s*new\s*[\])]", "", m or "", flags=re.I))


def sufixo_mundo(m):
    return "@" + chave_mundo(m) if m else ""


# ======================================================================================================== dados da pasta
class Contas:
    """Arquivos de contas de uma pasta ui/ (a do WBOT, ver wbot_client.pasta_dos_arquivos). Um por pasta."""

    def __init__(self, pasta_client, ui):
        self.pasta, self.ui = pasta_client, ui
        self._grav = {}

    def arq(self, nome):
        return os.path.join(self.ui, nome)

    # --- lista das contas (pastas misc/account/<conta> que o jogo cria ao logar)
    def nomes_do_jogo(self):
        try:
            itens = [e.name for e in os.scandir(os.path.join(self.pasta, "misc", "account")) if e.is_dir()]
        except OSError:
            return []
        return sorted(itens, key=lambda n: (n.lower(), n))

    def gravar_lista(self):
        self._gravar_se_mudou("wbot_contas.txt", "".join(n + "\n" for n in self.nomes_do_jogo()))
        self._gravar_se_mudou("wbot_mundos.txt", "".join(m + "\n" for m in self.mundos_conhecidos()))

    def gravar_painel(self):
        """v2.290: ui/wbot_painel.txt = "conta TAB mundo TAB personagem TAB arquivo do cartao" de todos os personagens
        (painel de entrada: o Lua do jogo nao lista pastas)."""
        linhas = []
        base = os.path.join(self.pasta, "misc", "account")
        for conta in self.nomes_do_jogo():
            try:
                mundos = sorted(m.name for m in os.scandir(os.path.join(base, conta)) if m.is_dir())
            except OSError:
                mundos = []
            tem = False
            # v3.8: o mesmo mundo com e sem "[NEW]": uma linha por personagem, com o nome da pasta usada por ultimo
            def usado(m):
                try:
                    return max([os.path.getmtime(e.path) for e in os.scandir(os.path.join(base, conta, m))] or [0])
                except OSError:
                    return 0
            nomes, vistos = {}, set()
            for m in sorted(mundos, key=usado):
                nomes[chave_mundo(m)] = m
            for pasta in sorted(mundos, key=lambda m: (chave_mundo(m), m != nomes[chave_mundo(m)])):
                mundo = nomes[chave_mundo(pasta)]
                for x in self.cartoes(conta, pasta):
                    nome, _, arq = x.partition(">")
                    if (mundo, nome) in vistos:
                        continue
                    vistos.add((mundo, nome))
                    tem = True
                    linhas.append("\t".join((conta, mundo, nome, arq) + self.cartao_resumo(arq)) + "\n")
            if not tem:
                linhas.append(conta + "\t\t\t\t\t\t\t\n")       # conta que ainda nao entrou com nenhum personagem
        self._gravar_se_mudou("wbot_painel.txt", "".join(linhas))

    def cartao_resumo(self, arq):
        """v3.0: (nivel, classe, hora) do cartao, para a lista do painel. Le de novo so quando o arquivo muda."""
        if not arq:
            return ("", "", "", "")
        p = self.arq(arq)
        try:
            m = os.path.getmtime(p)
        except OSError:
            return ("", "", "", "")
        G = self.__dict__.setdefault("_resumos", {})
        if G.get(arq, (None,))[0] != m:
            d = {"nivel": "", "classe": "", "hora": "", "avisos": ""}
            for l in _ler_linhas(p)[:12]:
                c = l.split("\t")
                if c[0] in d and len(c) > 1:
                    d[c[0]] = c[1] if c[0] != "avisos" else ",".join(c[1:]).replace("\t", " ")
            G[arq] = (m, (d["nivel"], d["classe"], d["hora"], d["avisos"]))
        return G[arq][1]

    def times(self):
        """v3.0: ui/wbot_times.txt (gravado pelo painel): "T TAB id TAB nome TAB cor TAB lider" e, abaixo, "M TAB conta TAB
        mundo TAB personagem" de cada membro. Devolve [{"id","nome","lider","m": [(conta, mundo, pers)]}] na ordem."""
        r = []
        for l in _ler_linhas(self.arq("wbot_times.txt")):
            p = l.split("\t")
            if p[0] == "T" and len(p) >= 5:
                r.append({"id": p[1], "nome": p[2], "lider": p[4], "liderT": p[6] if len(p) > 6 else "", "m": []})
            elif p[0] == "M" and len(p) >= 4 and r:
                r[-1]["m"].append((p[1], p[2], "" if p[3] == "?" else p[3]))      # "?" = conta nova (v3.10)
        return r

    @staticmethod
    def numeros(times):
        """v3.23: numero de cada time {id: n} (icone, titulo da janela; igual a WPAINEL_Numeros): "TEAM 17" e sempre 17, mesmo
        depois de apagar outro; os de outro nome ficam com a posicao na lista, ou o proximo numero livre."""
        N, usados = {}, set()
        for T in times:
            m = re.match(r"TEAM (\d{1,3})$", T["nome"])
            if m and int(m[1]) > 0 and int(m[1]) not in usados:
                N[T["id"]] = int(m[1])
                usados.add(int(m[1]))
        for i, T in enumerate(times):
            if T["id"] not in N:
                n = i + 1
                while n in usados:
                    n += 1
                N[T["id"]] = n
                usados.add(n)
        return N

    def time_ativo(self):
        """v3.23: {(chave do mundo, personagem): (id do ultimo time aberto, hora)}; id "-" = Enter alone."""
        r = {}
        for l in _ler_linhas(self.arq("wbot_time_ativo.txt")):
            p = l.split("\t")
            if len(p) >= 4:
                r[(chave_mundo(p[0]), p[1])] = (p[2], int(p[3]) if p[3].isdigit() else 0)
        return r

    def ativar_time(self, idents, no_jogo, sozinho=None, so_time=False, so_pers=None, ativo=False):
        """v3.4: ui/wbot_time_ativo.txt = "mundo TAB personagem TAB id TAB chama TAB acao" (69_paineltime.lua): time do painel
        em que cada personagem entrou. chama = hora do clique; acao = igual, mas quem ja joga nesse time fica com a antiga (o
        bot dele nao e mexido). sozinho = (mundo, personagem): entrou por "Enter alone", sem time
        (id "-"). v3.23: idents = um id ou varios (ENTER ALL TEAMS): quem esta em mais de um deles fica no ultimo que o jogador
        abriu, senao no 1o da lista. so_pers = so esse personagem. so_time (v3.7, botao "Form team"): so chama de novo para o time; acao "0" = o bot de ninguem e mexido.
        ativo (v3.28, caixa "Active team"): quem muda de time sai do atual e segue o lider novo; acao = hora + "a" = sem comecar a lista "On start"."""
        L = {}
        for l in _ler_linhas(self.arq("wbot_time_ativo.txt")):
            p = l.split("\t")
            if len(p) >= 5:
                L[(p[0], p[1])] = p[2:5]
        agora = str(int(time.time()))
        if sozinho:
            L[sozinho] = ["-", agora, "0"]
        idents = [idents] if isinstance(idents, str) else list(idents or ())
        T_ = [T for T in self.times() if T["id"] in idents]
        em = {}
        for T in T_:
            for _, mundo, pers in T["m"]:
                em.setdefault((chave_mundo(mundo), pers), []).append(T["id"])
        antes = self.time_ativo()
        for T in T_:
            ident = T["id"]
            for _, mundo, pers in T["m"]:
                if not pers or (so_pers and pers != so_pers):
                    continue
                k = (chave_mundo(mundo), pers)
                a = antes.get(k, ("", 0))[0]
                if ident != (a if a in em[k] else em[k][0]):
                    continue
                v = L.get((mundo, pers))
                meu = v and v[0] == ident
                fica = meu and (pers, chave_mundo(mundo)) in no_jogo and v[2] != "0" and (ativo or not v[2].endswith("a"))
                L[(mundo, pers)] = [ident, agora, v[2] if fica or (so_time and meu) else "0" if so_time else agora + "a" if ativo else agora]
        _gravar(self.arq("wbot_time_ativo.txt"), "".join("\t".join(k + tuple(v)) + "\n" for k, v in sorted(L.items())))

    def barra_por_time(self):
        """v2.290/v3.0: opcao "Taskbar by team" do painel (ligada se nunca mexida)."""
        return "taskbar=0" not in _ler_linhas(self.arq("wbot_contas_cfg.txt"))

    def capitao(self, pers, mundo=None):
        """v2.290: capitao do time em que o personagem esta agora (wbot_tmem_<nome>.txt, src/66_memtime.lua) ou None."""
        # v3.8: o arquivo leva o mundo; o de antes (sem ele) diz o mundo dentro
        limpo = re.sub(r"[^A-Za-z0-9_\-]", "_", pers)
        for sfx in ([sufixo_mundo(mundo), ""] if mundo else [""]):
            arq = self.arq("wbot_tmem_%s%s.txt" % (limpo, sfx))
            try:
                if time.time() - os.path.getmtime(arq) > 30:
                    continue
            except OSError:
                continue
            m = re.match(r"\d+ \d [^|]*\|([^|]*)\|(.+)$", (_ler_linhas(arq) or [""])[0])
            if m and not (mundo and not sfx and m.group(1) and m.group(1) != re.sub("[^A-Za-z0-9]", "_", mundo)):
                return (m.group(1), m.group(2))
        return None

    def gravar_no_jogo(self, linhas):
        """v3.8: ui/wbot_no_jogo.txt = "H hora" + "F ficha personagem mundo" (titulo da janela) de cada client no jogo: login
        na mao nao diz ao Lua em que mundo entrou (00_base, WBOT_MundoAchar)."""
        _gravar(self.arq("wbot_no_jogo.txt"), "H\t%d\n" % time.time() + "".join("F\t%s\t%s\t%s\n" % x for x in sorted(linhas)))

    def mundos_conhecidos(self):
        """v2.182: mundos das pastas misc/account/<conta>/<mundo> e os guardados (para o "Open in:" da lista)."""
        ms = set(self.mundos_guardados().values())
        base = os.path.join(self.pasta, "misc", "account")
        try:
            for c in os.scandir(base):
                if c.is_dir():
                    for m in os.scandir(c.path):
                        if m.is_dir():
                            ms.add(m.name)
        except OSError:
            pass
        return sorted((m for m in ms if m), key=str.lower)

    def personagem(self, conta, mundo):
        """v2.182: o personagem que entrou por ultimo nessa conta e mundo (pasta com o client_user.ini mais novo)."""
        if not conta or not mundo:
            return None
        melhor = None
        try:
            for e in os.scandir(os.path.join(self.pasta, "misc", "account", conta, mundo)):
                if e.is_dir():
                    try:
                        t = os.path.getmtime(os.path.join(e.path, "client_user.ini"))
                    except OSError:
                        continue
                    if melhor is None or t > melhor[0]:
                        melhor = (t, e.name)
        except OSError:
            return None
        return melhor and melhor[1]

    def cartoes(self, conta, mundo):
        """v2.258: personagens dessa conta e mundo (o que entrou por ultimo primeiro) com o arquivo do cartao que o WBOT
        gravou no jogo (ui/wbot_card_<mundo>_<nome>.txt; "" = ainda nao tem): ["nome>arquivo", ...], no maximo 6."""
        if not conta or not mundo:
            return []
        lista = []
        try:
            for e in os.scandir(os.path.join(self.pasta, "misc", "account", conta, mundo)):
                if e.is_dir():
                    try:
                        lista.append((os.path.getmtime(os.path.join(e.path, "client_user.ini")), e.name))
                    except OSError:
                        continue
        except OSError:
            return []
        lista.sort(reverse=True)

        def limpo(s):
            return re.sub("[^A-Za-z0-9]", "_", s)
        try:
            cartas = [f for f in os.listdir(self.ui) if f.startswith("wbot_card_") and f.endswith(".txt")]
        except OSError:
            cartas = []
        r = []
        for _, nome in lista[:6]:
            arq = "wbot_card_%s_%s.txt" % (limpo(mundo), limpo(nome))
            if arq not in cartas:
                # gravado com outro nome de mundo (o jogo nao disse em qual entrou): so se o nome existe numa conta so
                outros = [f for f in cartas if f.endswith("_%s.txt" % limpo(nome))]
                arq = outros[0] if len(outros) == 1 and self._quantos_com(nome) == 1 else ""
            r.append("%s>%s" % (nome, arq))
        return r

    def _quantos_com(self, nome):
        n = 0
        base = os.path.join(self.pasta, "misc", "account")
        try:
            for c in os.scandir(base):
                if c.is_dir():
                    n += sum(1 for m in os.scandir(c.path) if os.path.isdir(os.path.join(m.path, nome)))
        except OSError:
            pass
        return n

    def conta_do_personagem(self, nome, mundo=None):
        """v2.192: (conta, mundo) da pasta misc/account/<conta>/<mundo>/<personagem> (o jogo cria ao entrar). Para o client
        que ja estava no jogo antes de abrir o WBOT.bat. Mesmo nome em mais de um lugar: o mundo pedido (titulo da janela);
        senao o client_user.ini mais novo."""
        if not nome:
            return None, None
        achados = []
        base = os.path.join(self.pasta, "misc", "account")
        try:
            for c in os.scandir(base):
                if not c.is_dir():
                    continue
                for m in os.scandir(c.path):
                    pp = os.path.join(m.path, nome)
                    if not m.is_dir() or not os.path.isdir(pp):
                        continue
                    try:
                        t = os.path.getmtime(os.path.join(pp, "client_user.ini"))
                    except OSError:
                        t = 0.0
                    achados.append((m.name == mundo, t, c.name, m.name))
        except OSError:
            return None, None
        if not achados or (mundo and not any(x[0] for x in achados)):
            return None, None
        achados.sort(reverse=True)
        return achados[0][2], achados[0][3]

    # v2.195/2.225: conta de cada client aberto, para o WBOT.bat reaberto nao esquecer. Chave = processo + hora em que
    # ele foi criado
    def memoria_gravar(self, linhas):
        self._gravar_se_mudou("wbot_clientes.txt", "".join(l + "\n" for l in sorted(linhas)))

    def memoria(self):
        m = {}
        for l in _ler_linhas(self.arq("wbot_clientes.txt")):
            c = l.rstrip("\r\n").split("\t")
            if len(c) == 5 and c[0].isdigit() and c[1].isdigit() and c[2]:
                m[(int(c[0]), int(c[1]))] = (c[2], c[3] or None, c[4] or None)
        return m

    def _gravar_se_mudou(self, nome, txt):
        if self._grav.get(nome) == txt:
            return
        if _gravar(self.arq(nome), txt):
            self._grav[nome] = txt

    def gravar_logadas(self, nomes):
        self._gravar_se_mudou("wbot_contas_on.txt", "".join(n + "\n" for n in sorted(nomes, key=str.lower)))

    def reexibir(self, conta):
        """Conta tirada da lista (clique direito) volta quando se loga com ela de novo."""
        linhas = _ler_linhas(self.arq("wbot_contas_ocultas.txt"))
        fica = [l.strip() for l in linhas if l.strip().lower() != conta.lower()]
        if len(fica) != len(linhas):
            _gravar(self.arq("wbot_contas_ocultas.txt"), "".join(l + "\n" for l in fica))
            return True
        return False

    # --- senhas (texto puro, gravadas pela lista de contas no client: wbot_senhas.txt "conta<TAB>senha")
    def senha(self, conta):
        k = (conta or "").lower()
        for l in _ler_linhas(self.arq("wbot_senhas.txt")):
            c, _, s = l.partition("\t")
            if c.strip().lower() == k and s:
                return s
        return None

    def esquecer_ocultas(self):
        """Conta tirada da lista = a senha dela sai do arquivo."""
        fora = {l.strip().lower() for l in _ler_linhas(self.arq("wbot_contas_ocultas.txt"))}
        if not fora:
            return
        linhas = _ler_linhas(self.arq("wbot_senhas.txt"))
        fica = [l for l in linhas if l.partition("\t")[0].strip().lower() not in fora]
        if len(fica) != len(linhas):
            _gravar(self.arq("wbot_senhas.txt"), "".join(l + "\n" for l in fica))
            _gravar(self.arq("wbot_contas_senha.txt"), "".join(l.partition("\t")[0] + "\n" for l in fica))

    def reconectar(self):
        """v2.185: ui/wbot_reconectar.txt (opcao do WBOT, aba Save): "0" = a queda no jogo fecha o client."""
        l = (_ler_linhas(self.arq("wbot_reconectar.txt")) or ["1"])[0].strip()
        return not l.startswith("0")

    def retry(self):
        return "retry=0" not in _ler_linhas(self.arq("wbot_contas_cfg.txt"))

    # --- mundo de cada conta
    def mundo_da_pasta(self, conta):
        """O jogo cria misc/account/<conta>/<mundo>/<personagem>/client_user.ini ao entrar. v2.184: com mais de um mundo,
        vale a pasta de mundo criada PRIMEIRO (onde a conta joga); antes era a mais nova, e um personagem de teste
        criado noutro mundo (uma conta no White Horse, 09/12) levava o relogin para la."""
        if not conta:
            return None
        melhor = None
        try:
            itens = [e for e in os.scandir(os.path.join(self.pasta, "misc", "account", conta)) if e.is_dir()]
        except OSError:
            return None
        for e in itens:
            tem = False
            for _base, _d, arqs in os.walk(e.path):
                if arqs:
                    tem = True
                    break
            if not tem:
                continue
            try:
                t = os.stat(e.path).st_ctime          # Windows: criacao da pasta
            except OSError:
                continue
            if melhor is None or t < melhor[0]:
                melhor = (t, e.name)
        return melhor and melhor[1]

    def mundos_bot(self):
        d = {}
        for l in _ler_linhas(self.arq("wbot_mundo_bot.txt"), "utf-8"):
            c, _, m = l.partition("\t")
            if c and m:
                d[c.lower()] = m
        return d

    def guardar_mundo_bot(self, conta, mundo):
        """v2.184: mundo em que o BOT entrou no jogo com a conta (tentativa dele; entrada manual nao conta)."""
        d = self.mundos_bot()
        if not conta or not mundo or d.get(conta.lower()) == mundo:
            return False
        d[conta.lower()] = mundo
        return _gravar(self.arq("wbot_mundo_bot.txt"), "".join("%s\t%s\n" % (c, d[c]) for c in sorted(d)), "utf-8")

    def mundos_guardados(self):
        d = {}
        for l in _ler_linhas(self.arq("wbot_mundo_contas.txt"), "utf-8"):
            c, _, m = l.partition("\t")
            if c and m:
                d[c.lower()] = m
        return d

    def guardar_mundo(self, conta, mundo):
        d = self.mundos_guardados()
        if not conta or not mundo or d.get(conta.lower()) == mundo:
            return False
        d[conta.lower()] = mundo
        return _gravar(self.arq("wbot_mundo_contas.txt"), "".join("%s\t%s\n" % (c, d[c]) for c in sorted(d)), "utf-8")

    def mundo(self, conta):
        # v2.184: o mundo em que o bot entrou por ultimo; depois a 1a pasta de mundo. O wbot_mundo_contas.txt antigo
        # (gravava tambem entradas manuais e tinha mundos errados) ficou so para a lista do "Open in:".
        k = (conta or "").lower()
        return self.mundos_bot().get(k) or self.mundo_da_pasta(conta) or self.mundos_guardados().get(k)

    # --- "+ Open"
    def pedido_abrir(self, visto):
        """ui/wbot_abrir.txt = "seq [TAB @mundo] [TAB #papel] TAB conta TAB conta..."; devolve (contas, mundo, papel) se
        o seq e novo. v2.205: #papel (hell / coleta) = papel do client aberto (aba Hell Print do WBOT)."""
        arq = self.arq("wbot_abrir.txt")
        l = (_ler_linhas(arq) or [""])[0]
        p = [x for x in l.split("\t") if x]
        if len(p) < 2 or visto.get(arq) == p[0]:
            return None
        novo = arq not in visto
        visto[arq] = p[0]
        try:
            if novo and time.time() - os.path.getmtime(arq) > 30:
                return None          # pedido de antes de abrir o WBOT.bat
        except OSError:
            return None
        mundo, papel = None, None
        contas = []
        for x in p[1:]:
            if x.startswith("@"):
                mundo = x[1:] or None
            elif x.startswith("#"):
                papel = x[1:] or None
            else:
                contas.append(x)
        return (contas, mundo, papel) if contas else None


# ================================================================================================= canal com o Lua
class Servidor:
    """v2.272 (28/12: servidor oficial fora do ar das 02:04 a tarde; 7 clients pediram o mundo 8 mil vezes): testa a
    conexao com o servidor de login (ip e porta da linha do launcher, ui/wbot_launch.txt) numa thread, sem travar o
    ajudante. Fora do ar = ninguem tenta; quando responde, os clients entram um de cada vez."""

    def __init__(self, amb, host, porta):
        self.amb, self.host, self.porta = amb, host, porta
        self.fora = False
        self.falhas, self.motivo = 0, ""
        self.prox, self.th, self.res = 0.0, None, None
        self.fora_t = self.volta_t = self.real_t = None
        self.vez_t = 0.0
        self.errou = 0             # vezes em que um client entrou com o teste dizendo "fora"

    def _testar(self):
        try:
            self.res = self.amb.testar_servidor(self.host, self.porta)
        except Exception as e:
            self.res = "error %r" % (e,)

    def passo(self, agora):
        """Colhe o teste e comeca outro. So e chamado quando alguem quer entrar."""
        if self.th is not None:
            if self.th.is_alive():
                return
            self.th = None
            r, self.res = self.res, None
            if r is True:
                self.falhas = 0
                if self.fora:
                    self.fora, self.volta_t, self.real_t = False, agora, None
                    self.vez_t = agora
                    self.amb.log("login server is back (%d min offline): entering again, one client at a time"
                                 % ((agora - self.fora_t) // 60))
            elif isinstance(r, str) and not r.startswith("error"):
                self.falhas += 1
                if not self.fora and self.falhas >= SRV_FALHAS and self.errou < 2:
                    self.fora, self.fora_t, self.real_t = True, agora, agora
                    self.amb.log("login server %s:%s is not answering (%s): waiting for it, no more login attempts"
                                 % (self.host, self.porta, "this PC has no internet" if r == "internet" else "server offline"))
                self.motivo = r
        if agora >= self.prox:
            self.prox = agora + SRV_TESTE
            self.th = threading.Thread(target=self._testar, daemon=True)
            self.th.start()

    def pode(self, agora, T):
        """True = este client pode tentar agora. T = a tentativa dele (dict)."""
        self.passo(agora)
        if T.get("real", 0) > agora:
            return True
        if self.fora:
            if agora - self.real_t >= SRV_REAL:
                self.real_t = agora
                T["real"] = agora + SRV_REAL_VALE
                self.amb.log("login server still not answering: one real attempt with", T.get("conta"))
                return True
            return False
        if T.get("fora"):          # esperou a volta: um de cada vez
            if agora < self.vez_t:
                return False
            self.vez_t = agora + SRV_PASSO
        return True

    def entrou(self, agora):
        """Um client passou do login: se o teste diz "fora", ele e que esta errado (2 vezes = nao usa mais)."""
        if not self.fora:
            return
        self.fora, self.falhas, self.volta_t = False, 0, agora
        self.errou += 1
        self.amb.log("a client logged in while the server test said offline: test ignored" + (
            " from now on" if self.errou >= 2 else ""))

    def recente(self, agora):
        return self.fora or (self.volta_t is not None and agora - self.volta_t < SRV_VOLTA)


class Canal:
    """Arquivos de pedido (Lua -> WBOT.bat) e de resposta (WBOT.bat -> Lua) de uma ficha."""

    def __init__(self, ui, ficha):
        self.pedidos = os.path.join(ui, "wbot_lq_%s.txt" % ficha)
        self.respostas = os.path.join(ui, "wbot_r_%s.txt" % ficha)
        self.visto = None          # maior seq de pedido ja tratado (None = ainda nao leu: ignora os antigos)
        self.seq = int(time.time() * 10) % 100000000    # seq das respostas (cresce; novo WBOT.bat comeca acima)
        self.saida = []

    def ler(self):
        novos = []
        for l in _ler_linhas(self.pedidos, "utf-8"):
            p = l.split("\t")
            try:
                s = int(p[0])
            except ValueError:
                continue
            novos.append((s, p[1:]))
        novos.sort(key=lambda x: x[0])
        if self.visto is None:          # 1a leitura: o que ja estava no arquivo e antigo
            self.visto = novos[-1][0] if novos else -1
            return []
        r = [p for s, p in novos if s > self.visto]
        if novos:
            self.visto = max(self.visto, novos[-1][0])
        return r

    def responder(self, *campos):
        self.seq += 1
        self.saida = (self.saida + ["%d\t%s" % (self.seq, "\t".join(str(c) for c in campos))])[-RESPOSTAS:]
        _gravar(self.respostas, "".join(l + "\n" for l in self.saida), "utf-8")


# ======================================================================================================= um client
class Cliente:
    """Estado do login de um client. tela: None (desconhecida), 'login', 'mundo' ou 'jogo'."""

    def __init__(self, pid, h, diag, pasta_client, ui, amb):
        self.pid, self.h, self.diag, self.pasta, self.ui, self.amb = pid, h, diag, pasta_client, ui, amb
        self.contas = None
        self.canal = None
        self.ficha = None
        self.tela, self.t_aviso, self.n_aviso = None, 0.0, None
        self.campo = None              # conta no campo Account (ultimo aviso)
        self.conta = None              # conta com que este client entrou / esta entrando
        self.tent = None               # tentativa de login: {"conta", "t", "n", "motivo", "fase", "mundo", "prox"}
        self.na_fila = False           # v2.272: caixa da fila ("Queue to Login") na tela
        self.lista = False             # lista de mundos na tela
        self.sel_mundo = None          # mundo selecionado na lista (ultimo aviso)
        self.mundo_pend = None         # (conta, mundo, t) a confirmar
        self.senha_t = 0.0             # quando a senha foi posta na memoria (0 = nada la)
        self.st_vistos = None          # (chamadas, status) do ultimo WBOTJ
        self.q_n = None                # contador de quedas
        self.enter_ate = 0.0
        self.enterQ = 0.0
        self.queda_t = 0.0             # v2.181: Enter na caixa da queda so ate QUEDA_ENTER s depois da queda
        self.abrir = None              # conta do "+ Open" que este client deve entrar
        self.abrir_mundo = None        # v2.182: mundo escolhido no "Open in:" (None = o da conta)
        self.ult_mundo = {}            # v2.184: conta -> ultimo mundo usado neste client (tentativa ou OK na lista)
        self.qj_n = None               # v2.185: contadores da caixa da queda no jogo e do Re-Login
        self.rl_n = None
        self.qj_pend = None            # v2.253: caixa "conexao perdida" vista sem saber se foi no jogo ou no login
        self.jogo_enter = None         # (proximo Enter, vezes) na caixa da queda no jogo
        self.jogo_fecha = None         # v2.232: quando fechar o client parado na caixa da queda
        self.relogin_ate = 0.0         # Re-Login pedido: o OK vai ao login mesmo com a opcao desligada
        self.flag_ate = 0.0            # ate quando o diag+0x1E0 fica 1 (queda/Re-Login em andamento)
        self.jogo_pend = None          # (quando, relogin) queda no jogo sem conta conhecida
        self.setas = None
        self.papel = None              # v2.205: papel do "+ Open" (hell / coleta), gravado em wbot_papel_<ficha>.txt
        self.papel_grav = None
        self.cong_prox = 0.0
        self.trav = None               # v2.289: [desde, ultima vista, cpu no comeco] da janela que nao responde
        self.trav_prox = 0.0
        # v3.0: painel de times
        self.painel = None             # Gerente.painel (pedidos p_* do client de controle)
        self.tem_painel = False
        self.do_painel = False         # aberto pelo painel: nunca vira o client de controle
        self.abrir_pers = None         # personagem escolhido no painel
        self.cancelado = None          # (conta, mundo, personagem) cujo login foi cancelado: fica parado no login
        self.cancela_t = 0.0           # quando pediu para sair da tela de personagens / da fila
        self.cancela_ate = 0.0
        self.pers = None               # v2.192: personagem no jogo (o Lua do WBOT manda o nome; wbot_client.py)
        self.jogo_t = None             # v2.197: hora em que entrou no jogo
        self.abrir_reativar = None     # v2.196: client reaberto depois que o antigo fechou: {"pers", "mundo"}
        self.criado = None             # v2.225: hora de criacao do processo
        self.mundo_jogo = None         # v2.225: mundo do titulo da janela
        self.mem = None                # v3.6: (MB do client, MB livres no PC), a cada 5 s
        self.saida_on = False          # v2.225: este client avisa quando o jogador sai por querer
        self.saiu = False
        self.fim = None                # codigo com que o processo terminou
        self.caixa = False             # Sandboxie
        self.prox_mundo = 0.0
        self.servidor = None           # v2.272: Servidor (posto pelo Gerente)
        self.anota_queda = None        # v2.272: Gerente.anotar_queda
        self.nao_reabre = None         # v2.232: Gerente.motivo_nao
        self.fechado = False           # v2.205: o Lua pediu para fechar (app do Hell Print terminou): nao reloga

    def log(self, *a):
        self.amb.log(self.pid, *a)

    def espera_servidor(self, agora):
        """v2.272: True = servidor de login fora do ar (ou ainda nao e a vez deste client): nao tenta."""
        T, S = self.tent, self.servidor
        if not S or not T:
            return False
        if S.pode(agora, T):
            return False
        if not T.get("fora"):
            T["fora"] = True
            self.log("login of", T["conta"], "waiting for the login server")
        if S.fora and self.canal and agora >= T.get("fora_av", 0):
            T["fora_av"] = agora + SRV_AVISO
            self.canal.responder("fora", S.motivo)
        return True

    # --- memoria
    def m_ler(self, off, n):
        return self.amb.ler(self.h, self.diag + off, n)

    def m_escrever(self, off, b):
        return self.amb.escrever(self.h, self.diag + off, b)

    def por_senha(self, senha, agora):
        try:
            b = senha.encode("latin-1")
        except UnicodeEncodeError:
            self.log("password has a character the game does not accept")
            return 0
        if not b or len(b) > 0x7F or b"\0" in b:
            return 0
        if not self.m_escrever(D_SENHA, b + bytes(0x80 - len(b))):
            return 0
        self.senha_t = agora
        return len(b)

    def apagar_senha(self):
        self.m_escrever(D_SENHA, bytes(0x80))
        self.senha_t = 0.0

    # --- avisos
    def aviso(self, txt, agora):
        """Texto do aviso (sem o 'M' do WBOTEM). Devolve True se era um aviso desta versao."""
        p = txt.split("\t")
        if p[0] not in ("L", "S") or len(p) < 2:
            return False
        ficha = p[1][:24]
        if ficha and ficha != self.ficha:
            self.ficha = ficha
            self.canal = Canal(self.ui, ficha)
        anterior, self.tela, self.t_aviso = self.tela, ("login" if p[0] == "L" else "mundo"), agora
        if anterior == "login" and self.tela == "mundo":
            if self.tent:
                self.tent["fora"], self.tent["pedidos"] = False, 0     # conexao nova
            if self.servidor:
                self.servidor.entrou(agora)
        self.jogo_fecha = None          # v2.253: o login / a lista de mundos esta na tela: nunca fecha este client
        if self.qj_pend is not None and agora - self.qj_pend >= 1:
            self.recusado(agora)
        if p[0] == "L":
            self.flag_ate = 0.0         # v2.185: chegou ao login
            self.queda_t = 0.0          # de volta ao login: nunca mais Enter por causa da queda (Enter aqui = OK vazio)
            campo = p[2] if len(p) > 2 else ""
            self.tem_painel = len(p) > 3 and p[3] == "P"       # v3.1: client com o Lua antigo na tela nao pode ser o de controle
            self.campo = campo or None
            if anterior != "login":
                self.lista = False
            self.no_login(agora, anterior)
        else:
            flags = p[2] if len(p) > 2 else ""
            antes = self.lista
            self.lista = "L" in flags
            self.na_fila = "F" in flags
            if self.lista and len(p) > 3 and p[3] and self.conta:
                self.sel_mundo = (self.conta, p[3])
            T = self.tent
            # v2.194: OK do bot na lista: vale o mundo que o bot pediu (o aviso com a linha marcada pode ter chegado antes)
            mundo_bot = T["mundo"] if (T and T["fase"] == "mundo" and T.get("mundo")) else None
            if antes and not self.lista and T and T["fase"] == "mundo":
                if T.get("so_sel"):
                    # v2.185: Re-Login para na selecao de personagem
                    self.log("login of", T["conta"], "done: at the character screen (Re-Login)")
                    self.tent = None
                    T = None
                else:
                    T["fase"], T["t"], T["prox"], T["jogar_n"] = "jogar", agora, agora + JOGAR_ESPERA, 0
            if antes and not self.lista and self.sel_mundo and self.sel_mundo[0] == self.conta:
                m_ok = mundo_bot or self.sel_mundo[1]
                self.mundo_pend = (self.conta, m_ok, agora)    # OK na lista: guardado se entrar no jogo
                self.ult_mundo[self.conta.lower()] = m_ok
            if "Q" in flags and self.queda_t and agora - self.queda_t < QUEDA_ENTER and agora >= self.enterQ:
                self.enterQ = agora + ENTER_INTERVALO
                self.amb.enter(self.pid)
                self.log("still on the world screen after the drop: Enter again")
            self.no_mundo(agora)
        return True

    # --- pedidos do Lua
    def pedidos(self, agora):
        if not self.canal:
            return
        for p in self.canal.ler():
            cmd = p[0] if p else ""
            if cmd == "senha" and len(p) >= 2:
                ok = len(p) > 2 and p[2] == "1"
                self.pedir_senha(p[1], ok, agora)
            elif cmd == "tentou" and len(p) >= 2:
                self.iniciar(p[1], agora, "OK pressed")
            elif cmd == "quem":
                # v2.258: a tela da fila pergunta quem vai logar: conta, mundo e os personagens com cartao
                conta = (self.tent and self.tent["conta"]) or self.conta or self.campo or ""
                mundo = (self.tent and self.tent["mundo"]) or self.mundo_de(conta) or ""
                self.canal.responder("cartao", conta, mundo, *(self.contas.cartoes(conta, mundo) if self.contas else []))
            elif cmd == "log":
                self.log("[game]", " ".join(p[1:])[:200])
            elif cmd == "fechar":
                # v2.205: app do Hell Print terminou (saiu do time): fecha este client; nao reabre nem reloga
                self.log("closing this client on request (", " ".join(p[1:])[:80], ")")
                self.fechado, self.tent = True, None
                try:
                    self.amb.fechar_client(self.pid)
                except Exception as e:
                    self.log("could not close the client:", e)
            elif cmd.startswith("p_") and self.painel:
                self.painel(self, cmd, p[1:], agora)
            elif cmd == "parar":
                if self.tent:
                    self.log("login of", self.tent["conta"], "cancelled (account changed in the field)")
                self.tent = None

    def cancelar(self, agora, conta=None, mundo=None, pers=None):
        """v3.0: o jogador cancelou no painel: para de tentar e o client fica parado no login. Quem ja esta no jogo nao e
        tocado (o Gerente nao chama)."""
        T = self.tent or {}
        self.cancelado = (T.get("conta") or conta or self.conta or self.abrir or "", T.get("mundo") or mundo or "",
                          T.get("pers") or pers or self.abrir_pers or "")
        self.log("login of", self.cancelado[0], "cancelled in the panel")
        self.tent, self.abrir, self.abrir_pers, self.abrir_reativar, self.jogo_pend = None, None, None, None, None
        self.apagar_senha()
        self.cancela_t = self.cancela_ate = 0.0
        self.sair_dos_mundos(agora)

    def sair_dos_mundos(self, agora):
        """Cancelado na lista de mundos, na tela de personagens ou na fila: volta ao login. 25 s sem conseguir = fecha."""
        if not self.cancelado or self.tela != "mundo" or not self.canal or self.fechado:
            return
        if not self.cancela_ate:
            self.cancela_ate = agora + CANCELA_FECHA
        if agora >= self.cancela_ate:
            self.log("could not leave the queue / character screen: closing this client")
            self.fechado = True
            self.amb.fechar_client(self.pid)
        elif agora >= self.cancela_t:
            self.cancela_t = agora + 10
            self.canal.responder("cancelar")

    def situacao(self, agora):
        """v3.0: (codigo, texto) para o painel. Codigos: jogo, fila, entrando, caiu, cancelado, parado."""
        T = self.tent
        if self.tela == "jogo" and not T:
            cap = self.contas.capitao(self.pers, self.mundo_jogo) if self.contas and self.pers else None      # v3.4: ja esta em time?
            return "jogo", "in game" if not cap else "leader" if cap[-1] == self.pers else "with " + cap[-1]
        if self.cancelado and self.tela in ("login", "mundo"):
            return "cancelado", "cancelled" if self.tela == "login" else "cancelling..."
        if T and T["fase"] == "voltar":
            return "caiu", "dropped: coming back"
        if self.tela == "mundo":
            if self.na_fila:
                b = self.m_ler(D_FILA, 4)
                n = int.from_bytes(b, "little") if b else 0
                return "fila", "queue %d" % n if 0 < n < 1000000 else "in queue"
            if T:
                return "entrando", "choosing the world" if self.lista else "entering the game"
            return "parado", "character screen"
        if T:
            if T.get("fora"):
                return "entrando", "server offline: waiting"
            return "entrando", "logging in" if T["n"] <= 1 else "logging in, try %d" % T["n"]
        return "parado", "at the login screen"

    def pedir_senha(self, conta, ok, agora):
        s = self.contas.senha(conta) if self.contas else None
        if not s:
            self.canal.responder("semsenha", conta)
            self.log("no saved password for", conta)
            return
        n = self.por_senha(s, agora)
        s = None
        if not n:
            self.canal.responder("semsenha", conta)
            return
        self.conta = conta
        self.canal.responder("senha", conta, n, 1 if ok else 0)
        self.log("password of", conta, "ready in the client (%d letters)%s" % (n, ", Ok after" if ok else ""))
        if ok:
            self.iniciar(conta, agora, "click")

    # --- tentativa de login
    def iniciar(self, conta, agora, motivo):
        if not conta:
            return
        self.conta = conta
        self.cancelado = None           # v3.0: o jogador (ou o painel) entrou de novo por aqui
        T = self.tent
        if T and T["conta"].lower() == conta.lower():
            T["t"], T["fase"] = agora, "login"          # mesma tentativa (ex.: OK depois do clique)
            return
        self.tent = {"conta": conta, "t": agora, "n": 1, "motivo": motivo, "fase": "login", "mundo": None,
                     "prox": 0.0}
        self.log("login of", conta, "started (%s)" % motivo)

    def entrar(self, agora, motivo):
        """O WBOT.bat pede uma nova tentativa (Retry, queda, + Open): senha na memoria + "entrar" ao Lua."""
        T = self.tent
        s = self.contas.senha(T["conta"]) if self.contas else None
        if not s:
            self.log("no saved password for", T["conta"], ": cannot retry")
            self.tent = None
            return
        n = self.por_senha(s, agora)
        s = None
        if not n or not self.canal:
            return
        T["n"] += 1
        T["t"], T["fase"] = agora, "login"
        T["fora"], T["pedidos"] = False, 0
        self.conta = T["conta"]
        self.canal.responder("entrar", T["conta"], n, motivo)
        self.log("login of %s: try %d (%s)" % (T["conta"], T["n"], motivo))

    def no_login(self, agora, anterior):
        T = self.tent
        J = self.jogo_pend
        if J and not T and agora - J[0] < 120 and self.campo and self.contas and self.contas.senha(self.campo):
            self.tent = T = {"conta": self.campo, "t": agora, "n": 1, "motivo": "Re-Login" if J[1] else "game drop",
                             "fase": "voltar", "mundo": self.mundo_de(self.campo), "prox": 0.0, "so_sel": bool(J[1]),
                             "reativar": not J[1]}
            self.log("login of", self.campo, "after the drop (account from the Account field) ->", T["mundo"])
            self.jogo_pend = None
        elif J and (T or agora - J[0] >= 120):
            self.jogo_pend = None
        if self.abrir and not T:                      # client aberto pelo "+ Open"
            self.tent = T = {"conta": self.abrir, "t": 0.0, "n": 0, "motivo": "+ Open", "fase": "abrir",
                             "mundo": self.abrir_mundo, "prox": 0.0}
            if self.abrir_pers:                       # v3.0: personagem do painel de times
                T["pers"], T["painel"], T["motivo"] = self.abrir_pers, True, "team panel"
                self.abrir_pers = None
            if self.abrir_reativar is not None:       # v2.196: mesmo personagem e o bot volta como estava
                T["reativar"], T["pers"], T["motivo"] = True, self.abrir_reativar.get("pers"), "reopened"
            self.abrir = None
            self.abrir_reativar = None
        if not T:
            return
        if self.campo and T["fase"] == "login" and self.campo.lower() != T["conta"].lower() and agora - T["t"] > 3:
            self.log("login of", T["conta"], "cancelled (the field now has", self.campo + ")")
            self.tent = None
            return
        if T["fase"] in ("abrir", "voltar"):
            if self.espera_servidor(agora):
                return
            self.entrar(agora, "opening" if T["fase"] == "abrir" else "reconnecting")
        elif T["fase"] in ("login", "mundo", "jogar") and agora - T["t"] >= RE_ESPERA:
            # v2.191: a volta depois da queda dentro do jogo tenta sem parar (fila, servidor ocupado...)
            if self.contas and not self.contas.retry() and not T.get("reativar"):
                self.log("login of", T["conta"], "did not go through; Retry is off")
                self.tent = None
                return
            if self.espera_servidor(agora):
                return
            self.entrar(agora, "still on the login screen")

    def no_mundo(self, agora):
        T = self.tent
        if not T:
            self.sair_dos_mundos(agora)
            return
        if T["fase"] == "jogar" and self.na_fila and T.get("painel"):
            T["prox"] = agora + JOGAR_ESPERA      # v3.0: na fila: a caixa da fila entra sozinha com o personagem
            return
        if T["fase"] == "jogar":
            # v2.182: a lista de mundos sumiu (OK no mundo): escolhe o personagem e aperta Enter Game
            if self.lista:
                T["fase"], T["t"] = "mundo", agora          # a lista voltou: o mundo nao foi aceito
            elif agora >= T["prox"]:
                if T["jogar_n"] >= JOGAR_VEZES and not T.get("reativar"):
                    self.log("login of", T["conta"], ": still on the character screen after", JOGAR_VEZES,
                             "Enter Game (stopped)")
                    self.tent = None
                    return
                T["jogar_n"] += 1
                T["prox"] = agora + JOGAR_REPETE
                pers = T.get("pers")
                if not pers or pers == "?":       # v3.10: "?" = conta nova do painel: o que ja entrou nela ou o 1o da tela
                    pers = self.contas.personagem(T["conta"], T["mundo"]) if self.contas else None
                self.canal.responder(*(["jogar", pers or ""] + (["R"] if T.get("reativar") else ["P"] if T.get("painel") else [])))
                self.log("entering the game with", pers or "(the selected character)", "for", T["conta"],
                         "(try %d)" % T["jogar_n"])
            return
        if T["fase"] == "login":
            T["fase"], T["t"] = "mundo", agora
            T["mundo"] = T["mundo"] or self.mundo_de(T["conta"])
        if T["fase"] == "voltar" and self.lista and T.get("volta_t") and agora - T["volta_t"] >= 65:
            T["volta_t"] = agora                  # v2.272: o pedido de voltar ao login nao saiu: de novo
            self.canal.responder("voltar")
            self.log("still on the world list: back to login again")
            return
        if T["fase"] != "mundo" or not self.lista or agora < T["prox"]:
            return
        if self.na_fila:
            T["prox"], T["pedidos"] = agora + 5, 0      # v2.272: na fila do servidor: nao mexe
            return
        if not T["mundo"]:
            self.canal.responder("escolha")
            self.log("no world saved for", T["conta"], "(choose it on the list)")
            T["prox"] = agora + 3600
            return
        if self.espera_servidor(agora):
            return
        if T.get("fora") or T.get("pedidos", 0) >= MUNDO_VEZES:
            # v2.272: a lista de mundos ficou aberta com a conexao morta (28/12: 8 mil OK sem efeito): volta ao login
            self.log("world list with a dead connection (%s): back to login, then %s -> %s" % (
                "the server was offline" if T.get("fora") else "%d tries" % T["pedidos"], T["conta"], T["mundo"]))
            T["fase"], T["t"], T["volta_t"], T["fora"], T["pedidos"] = "voltar", agora, agora, False, 0
            self.canal.responder("voltar")
            return
        T["pedidos"] = T.get("pedidos", 0) + 1
        T["prox"] = agora + RE_MUNDO_ESPERA
        self.canal.responder("mundo", T["mundo"])
        self.log("selecting the world", T["mundo"], "for", T["conta"])
        self.ult_mundo[T["conta"].lower()] = T["mundo"]

    def queda_jogo(self, agora, relogin):
        """v2.185: a conexao caiu dentro do jogo (ou o jogador pediu o Re-Login, que vai a tela de login).
        v2.232 (Char26, 23/12: 2 h parado na caixa): o Enter em segundo plano nao aperta o OK dessa caixa, e o OK so fecha
        o client. Na queda o WBOT.bat fecha o client caido (= OK) e abre outro com a mesma conta, mundo e personagem."""
        liga = relogin or (self.contas.reconectar() if self.contas else True)
        conta = self.conta_certa()
        if not liga:
            self.m_escrever(D_FLAG_LOGIN, (0).to_bytes(4, "little"))
            self.log("connection lost in the game; Reconnect is off: the client closes at OK")
            return
        self.m_escrever(D_FLAG_LOGIN, (1 if relogin else 0).to_bytes(4, "little"))
        self.flag_ate = agora + 90
        if not relogin and conta and self.anota_queda:
            self.anota_queda(conta, agora)
        if relogin:
            self.jogo_enter = (agora + JOGO_ENTER, 0)
        else:
            self.jogo_fecha = agora + JOGO_FECHA       # o tempo deixa a saida por querer se identificar
        self.tela = "jogo"
        motivo = "Re-Login" if relogin else "game drop"
        if not conta or not self.contas or not self.contas.senha(conta):
            self.tent = None
            self.jogo_pend = (agora, relogin)      # conta desconhecida: vale a do campo Account na tela de login
            if relogin:
                self.log(motivo + ": going to the login screen; account", conta or "unknown",
                         "(the account in the Account field is used if it has a saved password)")
            else:
                self.jogo_fecha = None
                self.log("'Connection interrupted' in the game:", "no saved password for " + conta if conta
                         else "account unknown", "- press OK and log in by hand")
            return
        mundo = self.mundo_jogo or self.mundo_de(conta)
        self.conta = conta
        self.tent = {"conta": conta, "t": agora, "n": 1, "motivo": motivo, "fase": "voltar", "mundo": mundo,
                     "prox": 0.0, "so_sel": bool(relogin), "reativar": not relogin, "pers": self.pers,
                     "no_jogo": (agora - self.jogo_t) if self.jogo_t else None}
        if relogin:
            self.log("Re-Login: going to the login screen, then", conta, "->", mundo, "(character select)")
        else:
            self.log("'Connection interrupted' in the game:", conta, "->", mundo, "(character %s)" % (self.pers or "?"))

    def recusado(self, agora):
        """v2.253 (8 contas, 24/12 23:00): o servidor de login recusa ("Login server is busy now, please try again") e
        fecha a conexao; o jogo dispara o mesmo evento da queda no mundo (diag+0x1D8). O WBOT.bat tomava por queda no
        jogo, fechava o client em 5 s e nao reabria. O login continua na tela = recusa: tenta de novo no mesmo client."""
        self.qj_pend = None
        n = self.m_ler(D_QJOGO, 4)
        if n:
            self.m_escrever(D_OKLOGIN, n)          # essa caixa nao e a do jogo (vale tambem se o WBOT.bat for reaberto)
        T = self.tent
        if self.tela != "login" or not T or T["fase"] not in ("login", "mundo", "jogar"):
            return
        T["recusas"] = T.get("recusas", 0) + 1
        espera = RE_OCUPADO[0] if T["recusas"] <= 5 else RE_OCUPADO[1]
        T["t"] = min(T["t"], agora - RE_ESPERA + espera)
        self.log("login of %s refused by the server (busy / connection closed), %d time(s)" % (T["conta"], T["recusas"]))

    def caixa_aberta(self):
        """v2.232: a caixa da queda apareceu mais vezes do que o OK dela foi a tela de login = ainda esta na tela."""
        n, ok = self.m_ler(D_QJOGO, 4), self.m_ler(D_OKLOGIN, 4)
        return bool(n and ok) and int.from_bytes(n, "little") > int.from_bytes(ok, "little")

    def fechar_caido(self, agora):
        """v2.232: o OK da caixa da queda. So fecha se vai reabrir; quem saiu por querer nunca chega aqui."""
        self.jogo_fecha = None
        if self.tela in ("login", "mundo"):
            return
        if self.saiu or self.amb.saiu_de_proposito(self.pid) or not self.tent or not self.caixa_aberta():
            # v2.256 (Char39 25/12 04:47: caiu e ficou 1 h na caixa, sem nada no log): diz o motivo
            self.log("game drop: client left as it is (%s)" % (
                "marked as Exit Game" if self.saiu or self.amb.saiu_de_proposito(self.pid) else
                "no login data" if not self.tent else "the box was already answered: %s/%s" % tuple(
                    int.from_bytes(self.m_ler(k, 4) or b"", "little") for k in (D_QJOGO, D_OKLOGIN))))
            return
        nao = self.nao_reabre(self, agora, True) if self.nao_reabre else "?"
        if nao:
            self.log("'Connection interrupted' box left open: not reopening,", nao)
            return
        if self.amb.fechar_client(self.pid):
            self.log("Ok: closing the disconnected client")
        else:
            self.log("the disconnected client could not be closed")

    def congelado(self, agora):
        """v2.256: o Lua do WBOT viu que o servidor nao responde (tirou a arma 3 vezes e ela nao saiu do corpo): conexao
        morta. Fecha este client e reabre a conta, com as mesmas regras da queda no jogo."""
        if not self.pers or agora < self.cong_prox or self.tela in ("login", "mundo"):
            return
        self.cong_prox = agora + 3
        nome = "".join(ch if ch.isascii() and ch.isalnum() else "_%02x" % ord(ch) for ch in self.pers)
        idade = None
        for sfx in ([sufixo_mundo(self.mundo_jogo), ""] if self.mundo_jogo else [""]):
            arq = os.path.join(self.ui, "wbot_congelado_%s%s.txt" % (nome, sfx))
            try:
                idade = time.time() - os.path.getmtime(arq)
                os.remove(arq)
                break
            except OSError:
                continue
        if idade is None:
            return
        if idade > 60:
            return
        self.reabrir_travado(agora, "the server does not answer")

    def travado(self, agora):
        """v2.289 (Char40 29/12: travou as 17:32:02 na Rattan Cave e ficou aberto ate 20:03): processo vivo com a janela
        sem responder. Antes o WBOT.bat so via client que fecha. Carregar mapa tambem trava por alguns segundos."""
        if self.tela != "jogo" or not self.pers or self.tent or agora < self.trav_prox:
            return
        self.trav_prox = agora + 3
        if not self.amb.pendurado(self.pid):
            if self.trav and agora - self.trav[0] >= 30:
                self.log(self.pers, "is answering again after %d s" % (agora - self.trav[0]))
            self.trav = None
            return
        if self.trav is None or agora - self.trav[1] > 15:       # o PC dormiu / o ajudante parou: conta de novo
            self.trav = [agora, agora, self.amb.cpu_seg(self.pid)]
            return
        self.trav[1] = agora
        dur = agora - self.trav[0]
        if dur < TRAVADO_ESPERA:
            return
        fim, uso = self.amb.cpu_seg(self.pid), "?"
        if fim is not None and self.trav[2] is not None:
            uso = "%d%%" % round(100 * (fim - self.trav[2]) / dur)
        self.trav, self.trav_prox = None, agora + 600
        self.reabrir_travado(agora, "window not responding for %d s, processor %s" % (dur, uso))

    def reabrir_travado(self, agora, motivo):
        if self.saiu or self.amb.saiu_de_proposito(self.pid):
            return
        conta = self.conta_certa()
        if not conta or not self.contas or not self.contas.senha(conta):
            self.log(self.pers, "is frozen (" + motivo + "):", "account unknown" if not conta
                     else "no saved password for " + conta, "- not reopening")
            return
        self.tent = {"conta": conta, "t": agora, "n": 1, "motivo": "frozen", "fase": "voltar",
                     "mundo": self.mundo_jogo or self.mundo_de(conta), "prox": 0.0, "so_sel": False, "reativar": True,
                     "pers": self.pers, "no_jogo": (agora - self.jogo_t) if self.jogo_t else None}
        nao = self.nao_reabre(self, agora, True) if self.nao_reabre else "?"
        if nao:
            self.log(self.pers, "is frozen (" + motivo + "): not reopening,", nao)
            self.tent = None
            return
        self.tela = "jogo"
        self.log(self.pers, "is frozen (" + motivo + "): closing the client to open it again")
        try:                                 # v3.16: onde o jogo estava preso (so leitura), para achar a causa
            arq = self.amb.radiografia(self.pid, self.ui, self.pers) if hasattr(self.amb, "radiografia") else None
            if arq:
                self.log("where it was stuck:", arq)
        except Exception as e:
            self.log("could not read where it was stuck:", repr(e))
        if not self.amb.fechar_client(self.pid):
            self.log("the frozen client could not be closed")
            self.tent = None

    def conta_certa(self):
        """A conta deste client: a que ele usou no login; senao a da pasta do personagem que esta jogando (client aberto
        antes do WBOT.bat); senao a do campo Account."""
        if not self.conta and self.pers and self.contas:
            c, m = self.contas.conta_do_personagem(self.pers, self.mundo_jogo)
            if c:
                self.conta = c
                self.ult_mundo.setdefault(c.lower(), m)
                self.log("account of", self.pers, "=", c, "(" + str(m) + ", from misc/account)")
        return self.conta or self.campo

    def vigia(self, agora):
        """v2.225: mundo pelo titulo, conta pelo personagem e a marca de saida por querer."""
        if (self.m_ler(D_SAIDA, 4) or b"")[:1] == b"\1":
            self.saiu = True
        if agora >= self.prox_mundo:
            self.prox_mundo = agora + 5
            b = self.m_ler(D_SAIDA_ON, 4)
            if b is not None:                  # v3.6: client morrendo nao deixa ler; fica o que ja se sabia
                self.saida_on = b[:1] == b"\1"
            m = getattr(self.amb, "memoria", lambda pid: None)(self.pid)
            if m:
                self.mem = m
            if self.tela in (None, "jogo"):
                self.mundo_jogo = self.amb.titulo_mundo(self.pid) or self.mundo_jogo
                if self.mundo_jogo and self.tela is None and self.pers:
                    self.tela = "jogo"         # WBOT.bat aberto com o client ja no jogo
                if self.tela == "jogo":
                    self.conta_certa()

    def mundo_de(self, conta):
        """v2.184: o mundo desta conta NESTE client vem antes do guardado: o da ultima tentativa / OK na lista. Antes, uma
        queda depois de uma tentativa encerrada usava a pasta mais nova (White Horse do personagem de teste)."""
        if not conta:
            return None
        m = self.ult_mundo.get(conta.lower())
        if m:
            return m
        return self.contas.mundo(conta) if self.contas else None

    def queda(self, agora):
        """A conexao caiu na tela de personagens (gancho do client): Enter na caixa e, com tentativa ou conta conhecida
        com senha salva, volta ao login e entra de novo."""
        self.amb.enter(self.pid)
        self.queda_t = agora
        self.mundo_pend = None
        conta = (self.tent and self.tent["conta"]) or self.conta or self.campo
        if not conta or not self.contas or not self.contas.senha(conta):
            self.log("connection lost at the world list; no saved password for", conta, "(press OK)")
            return
        if not self.tent:
            self.tent = {"conta": conta, "t": agora, "n": 1, "motivo": "drop", "fase": "voltar", "mundo": None,
                         "prox": 0.0}
        self.tent["fase"] = "voltar"
        self.tent["mundo"] = self.tent["mundo"] or self.mundo_de(conta)
        if self.canal:
            self.canal.responder("voltar")
        self.log("connection lost at the world list: back to login, then", conta, "->", self.tent["mundo"])

    # --- passo (a cada volta do ajudante)
    def passo(self, agora):
        self.vigia(agora)
        self.congelado(agora)
        self.travado(agora)
        # v2.185: queda dentro do jogo / Re-Login
        qj, rl = self.m_ler(D_QJOGO, 4), self.m_ler(D_RELOGIN, 4)
        if qj and rl:
            qj, rl = int.from_bytes(qj, "little"), int.from_bytes(rl, "little")
            if self.qj_n is None:
                self.qj_n, self.rl_n = qj, rl
                if qj and self.caixa_aberta() and self.tela in (None, "jogo"):
                    self.qj_pend = agora              # v2.232: WBOT.bat aberto com o client ja parado na caixa
            else:
                novo_rl = rl != self.rl_n
                if novo_rl:
                    self.rl_n = rl
                    self.relogin_ate = agora + 60
                if qj != self.qj_n:
                    self.qj_n = qj
                    if agora < self.relogin_ate or self.tela == "jogo":
                        self.queda_jogo(agora, agora < self.relogin_ate)
                    else:
                        self.qj_pend = agora          # v2.253: no login / lista de mundos: espera o proximo aviso
                    self.relogin_ate = 0.0
            if agora >= self.flag_ate and agora >= self.relogin_ate and self.tela in (None, "jogo") and self.contas:
                # v2.232: o OK da caixa fecha o client (e o Gerente reabre); o Re-Login poe 1 sozinho
                self.m_escrever(D_FLAG_LOGIN, (0).to_bytes(4, "little"))
        if self.jogo_fecha and agora >= self.jogo_fecha:
            self.fechar_caido(agora)
        if self.jogo_enter and agora >= self.jogo_enter[0]:
            t, n = self.jogo_enter
            if self.tela == "login" or n >= JOGO_ENTER_VEZES:
                self.jogo_enter = None
            else:
                self.amb.enter(self.pid)
                self.jogo_enter = (agora + ENTER_INTERVALO, n + 1)
                if n == 0:
                    self.log("Ok on the 'Connection interrupted' box")
        q = self.m_ler(D_QUEDAS, 4)
        if q:
            q = int.from_bytes(q, "little")
            if self.q_n is None:
                self.q_n = q
            elif q != self.q_n:
                self.q_n = q
                self.queda(agora)
        st = self.m_ler(D_STATUS, 8)
        if st:
            v = (int.from_bytes(st[4:8], "little"), int.from_bytes(st[:4], "little"))
            if self.st_vistos is None:
                self.st_vistos = v
            elif v != self.st_vistos:
                self.st_vistos = v
                if v[1] >= 0x100:
                    self.log("password delivered inside the client (%d letters)" % (v[1] - 0x100))
                    self.senha_t = 0.0
                else:
                    self.log("password not delivered:", STATUS.get(v[1], "code %d" % v[1]))
        if self.senha_t and agora - self.senha_t > SENHA_VALE:
            self.apagar_senha()
            self.log("password was not used in %d s: erased from the client memory" % SENHA_VALE)
        self.pedidos(agora)
        if self.tela in ("login", "mundo") and agora - self.t_aviso > CONTA_LOGADA:
            # v2.181: o mundo da lista so e guardado quando o client entra no jogo (antes: 10 s sem queda, e uma
            # volta ao login por outro motivo gravava o mundo que estava marcado na lista, ex. White Horse)
            P = self.mundo_pend
            self.mundo_pend = None
            if P and self.tela == "mundo" and self.contas and self.contas.guardar_mundo(P[0], P[1]):
                self.log("world of account", P[0], "=", P[1])
            self.tela = "jogo"
            self.jogo_t = agora                       # v2.197: quanto tempo ficou no jogo antes de cair
            self.mundo_jogo, self.prox_mundo = None, 0.0
            if self.tent and self.tent.get("pers") and self.tent["pers"] != "?":
                self.pers = self.tent["pers"]
            if self.tent:
                self.log("login of", self.tent["conta"], "done (in the game)")
                M = self.tent.get("mundo")
                if M and self.contas and self.contas.guardar_mundo_bot(self.tent["conta"], M):
                    self.log("world of account", self.tent["conta"], "=", M, "(entered by the bot)")
            self.tent = None
        if self.qj_pend is not None and (self.tela == "jogo" or (self.tela is None and agora - self.qj_pend >= QJ_ESPERA)):
            self.qj_pend = None
            self.queda_jogo(agora, False)         # os avisos do login pararam: caiu mesmo dentro do jogo
        if self.papel and self.ficha and self.conta and self.tela == "jogo":
            txt = "%s\t%s\n" % (self.papel, self.conta)
            if txt != self.papel_grav:      # v2.205: o WBOT do client le o papel pela ficha (aba Hell Print)
                self.papel_grav = txt
                _gravar(os.path.join(self.ui, "wbot_papel_%s.txt" % self.ficha), txt, "utf-8")
                self.log("role", self.papel, "for", self.conta)
        if self.tela == "mundo" and self.tent and self.tent["fase"] == "jogar":
            self.no_mundo(agora)
        if self.tela == "login" and self.tent and self.tent["fase"] in ("login", "mundo", "jogar"):
            self.no_login(agora, "login")         # o tempo de espera conta mesmo sem aviso novo


# ===================================================================================================== todos os clients
class Gerente:
    """Login de todos os clients abertos. amb = o wbot_client (ler, escrever, pasta_ui, enter, log, ...)."""

    def __init__(self, amb):
        self.amb = amb
        self.cli = {}
        self.contas = {}           # ui -> Contas
        self.prox_lista = 0.0
        self.abrir_T = {"conta": "a new client"}   # v2.272: espera do servidor na fila do "+ Open"
        self.prox_on = 0.0
        self.abrir_vistos, self.abrir_fila, self.abertos, self.abrir_t = {}, [], {}, 0.0
        self.reabrir = {}          # v2.196: conta -> {"pers", "mundo"} do client que fechou sozinho
        self.reabrir_n = {}        # conta -> [horas das reaberturas] (no maximo REABRIR_MAX em REABRIR_JANELA)
        self.servidores = {}       # v2.272: (host, porta) -> Servidor
        self.quedas = []           # v2.272: [(t, conta)] das quedas no jogo (queda geral)
        self.quer_pers = {}        # v3.0: conta -> personagem pedido no painel (client ainda abrindo)
        self.ctl_antes = {}            # ficha do client de controle antes de o WBOT.bat reabrir
        self.controle = {}         # ui -> pid do client de controle (o painel de times)
        self.caidos = {}           # (ui, conta) -> personagem que caiu e nao foi reaberto
        self.sem = {}              # (ui, conta) -> (texto, ate): nao deu para abrir
        self.prox_est, self.est_seq = 0.0, 0
        self.barra_prox, self.barra_num, self.barra_time = 0.0, {}, {}     # v2.290
        self.time_aberto = {}                # v3.23: (pasta, conta) -> id do ultimo time aberto no painel
        self.reabrir_curtas = {}   # v2.197: conta -> quedas seguidas pouco depois de entrar no jogo

    def contas_de(self, pasta):
        ui = self.amb.pasta_ui(pasta)
        if ui not in self.contas:
            self.contas[ui] = Contas(pasta, ui)
        return self.contas[ui]

    def servidor_de(self, pasta):
        """v2.272: o servidor de login desta pasta (None = endereco desconhecido: tenta sempre, como antes)."""
        f = getattr(self.amb, "endereco_login", None)
        e = f(pasta) if f and pasta else None
        if not e:
            return None
        if e not in self.servidores:
            self.servidores[e] = Servidor(self.amb, *e)
        return self.servidores[e]

    def anotar_queda(self, conta, agora):
        self.quedas = [q for q in self.quedas if agora - q[0] < MASSA_JANELA] + [(agora, conta.lower())]

    def queda_geral(self, agora, servidor):
        """v2.272: o servidor caiu / esta caindo para todos: o limite de reaberturas nao vale (28/12: 7 clients ficaram
        parados na caixa por causa dele)."""
        if servidor and servidor.recente(agora):
            return True
        return len({c for t, c in self.quedas if agora - t < MASSA_JANELA}) >= MASSA_CONTAS

    def cliente(self, pid, h, diag):
        c = self.cli.get(pid)
        if c is None or c.diag != diag:
            pasta = self.amb.pasta_do_pid(pid)
            novo = Cliente(pid, h, diag, pasta, self.amb.pasta_ui(pasta) if pasta else "", self.amb)
            if c is not None:                 # patch refeito: guarda o que ja sabia do login
                for k in ("ficha", "canal", "tela", "t_aviso", "campo", "conta", "tent", "q_n", "abrir", "abrir_mundo",
                          "ult_mundo", "papel", "fechado", "pers", "jogo_t", "abrir_reativar", "criado",
                          "mundo_jogo", "saiu", "caixa", "do_painel", "abrir_pers", "cancelado"):
                    setattr(novo, k, getattr(c, k))
                novo.q_n = None
            novo.contas = self.contas_de(pasta) if pasta else None
            novo.nao_reabre = self.motivo_nao
            novo.painel = self.painel          # v3.0
            novo.anota_queda = self.anotar_queda
            novo.servidor = self.servidor_de(pasta)
            if c is None:
                novo.criado = self.amb.criado_em(h)
                novo.caixa = self.amb.em_sandbox(h)
                mem = novo.contas.memoria().get((pid, novo.criado)) if novo.contas else None
                if mem:                       # WBOT.bat reaberto: lembra a conta deste client
                    novo.conta, novo.pers = mem[0], mem[2]
                    if mem[1]:
                        novo.ult_mundo[mem[0].lower()] = mem[1]
                    novo.log("account of this client =", mem[0], "(" + str(mem[1]) + ", remembered)")
            n = self.abertos.pop(pid, None)
            if n:
                novo.abrir, novo.abrir_mundo, novo.papel = n["conta"], n.get("mundo"), n.get("papel")
                novo.abrir_reativar = n.get("reativar")
                novo.abrir_pers, novo.do_painel = n.get("pers"), True      # v3.0
                if n.get("cancelado"):         # cancelado enquanto o client abria
                    novo.cancelar(agora=0.0, conta=n["conta"], mundo=n.get("mundo"), pers=n.get("pers"))
            self.cli[pid] = c = novo
        c.h = h
        return c

    def limite(self, conta, ficou, agora):
        """Motivo para nao reabrir mais esta conta (None = pode)."""
        k = conta.lower()
        # v2.197: duas quedas seguidas pouco depois de entrar = o servidor esta tirando esse personagem
        if ficou is not None and ficou < REABRIR_CURTO and self.reabrir_curtas.get(k, 0) >= 1:
            return "disconnected again %d s after entering the game (2 times in a row)" % int(ficou)
        n = len([x for x in self.reabrir_n.get(k, []) if agora - x < REABRIR_JANELA])
        if n >= REABRIR_MAX:
            return "%d reopens in %d min" % (n, REABRIR_JANELA // 60)
        return None

    def motivo_nao(self, c, agora, queda):
        """v2.232: motivo para nao reabrir este client se ele for fechado agora (None = reabre)."""
        if not c.contas or c.fechado or c.papel:
            return "Hell Print app"
        if c.caixa:
            return "Sandboxie: open it there"
        if not c.contas.reconectar():
            return "Reconnect is off"
        if self.queda_geral(agora, c.servidor):
            return None
        return self.limite(c.tent["conta"], c.tent.get("no_jogo"), agora)

    def fechou(self, c, agora):
        """v2.196/2.225: o client fechou. Reabre a conta, entra no mesmo mundo e personagem e o bot volta como estava, so
        quando ele fechou SOZINHO:
        - depois da caixa "Connection interrupted" no jogo (o client oficial fecha ali), ou
        - no meio do jogo, sem o jogador pedir (o Char30 em 22/12 17:16:06).
        Nunca reabre: saida por querer (Exit Game + OK, X da janela: marca D_SAIDA ou codigo SAIDA_COD), encerrado pelo
        Gerenciador de Tarefas (codigo 1), opcao Reconnect desligada, client sem a marca de saida, Sandboxie, app do Hell
        Print."""
        T, C = c.tent, c.contas
        c.saiu = c.saiu or self.amb.saiu_de_proposito(c.pid)
        # v3.16 (Char6 30/12 20:01:12): travado, levou 2 min 20 s para sumir depois de fechado e passava do prazo: nao
        # reabria e nem dizia por que
        prazo = REABRIR_PRAZO_TRAVADO if T and T.get("motivo") == "frozen" else REABRIR_PRAZO
        queda = bool(T and T.get("reativar") and T.get("fase") == "voltar" and agora - T["t"] <= prazo)
        no_jogo = c.tela == "jogo" and not (T and not queda)
        if not C or c.fechado or not (queda or no_jogo):
            if C and not c.fechado and T and T.get("reativar"):
                c.log("client of", c.pers or T["conta"], "closed %d s after the drop: too late, not reopening" % (agora - T["t"]))
            return
        if not c.saiu and c.fim != SAIDA_COD and not c.papel:       # v3.0: aparece como "dropped" no painel de times
            k = (T["conta"] if queda else c.conta) or ""
            if k:
                self.caidos[(C.ui, k.lower())] = c.pers or ""
        cod = "code %s" % ("?" if c.fim is None else hex(c.fim))
        if c.mem:
            cod += ", memory: client %d MB, PC %d MB free" % c.mem
        quem = c.pers or c.conta or "?"
        if c.saiu or c.fim == SAIDA_COD:
            c.log(quem, "left the game (Exit Game): not reopening")
            return
        if c.fim == 1:
            c.log("client of", quem, "ended by another program (Task Manager?): not reopening")
            return
        if not C.reconectar():
            c.log("client of", quem, "closed by itself (" + cod + "); Reconnect is off: not reopening")
            return
        if c.papel or c.caixa or not (queda or c.saida_on):
            c.log("client of", quem, "closed (" + cod + "): not reopening",
                  "(Hell Print app)" if c.papel else "(Sandboxie: open it there)" if c.caixa
                  else "(this client could not tell if you left on purpose)")
            return
        conta = T["conta"] if queda else c.conta_certa()
        if not conta or not C.senha(conta):
            c.log("client of", quem, "closed by itself (" + cod + "):", "account unknown" if not conta
                  else "no saved password for " + conta, "- not reopening")
            return
        mundo = (T.get("mundo") if queda else None) or c.mundo_jogo or c.mundo_de(conta)
        k = conta.lower()
        # v2.197: duas quedas seguidas pouco depois de entrar = o servidor esta tirando esse personagem
        ficou = T.get("no_jogo") if queda else ((agora - c.jogo_t) if c.jogo_t else None)
        geral = self.queda_geral(agora, c.servidor)
        nao = None if geral else self.limite(conta, ficou, agora)
        self.reabrir_curtas[k] = 0 if geral else self.reabrir_curtas.get(k, 0) + 1 if ficou is not None and ficou < REABRIR_CURTO else 0
        if nao:
            c.log("client of", conta, "closed: not reopening,", nao)
            return
        hs = [x for x in self.reabrir_n.get(k, []) if agora - x < REABRIR_JANELA]
        self.reabrir_n[k] = hs if geral else hs + [agora]
        self.reabrir[k] = {"pers": c.pers, "mundo": mundo}
        self.abrir_fila.append((conta, C, mundo, None))
        self.abrir_t = max(self.abrir_t, agora + REABRIR_ESPERA)
        c.log("client closed", "after the drop" if queda else "by itself (" + cod + ")", ": opening a new one for", conta,
              "->", mundo, "(character %s)" % (c.pers or "?"))

    def logadas(self):
        """{pid: conta} dos clients que estao no jogo com conta conhecida."""
        return {pid: c.conta for pid, c in self.cli.items() if c.tela == "jogo" and c.conta}

    def passo(self, agora, vivos):
        """vivos = {pid: (handle, diag)} dos clients com o patch."""
        for pid in list(self.cli):
            if pid not in vivos:
                self.fechou(self.cli.pop(pid), agora)
        for pid, (h, diag) in vivos.items():
            c = self.cliente(pid, h, diag)
            n = (c.m_ler(D_AVISO, 1) or b"\0")[0]
            if c.n_aviso is None:
                c.n_aviso = n
            elif n != c.n_aviso:
                c.n_aviso = n
                txt = (c.m_ler(D_TEXTO, 0xC0) or b"").split(b"\0")[0]
                if txt.startswith(b"M"):
                    c.aviso(txt[1:].decode("utf-8", "replace"), agora)
            c.passo(agora)
        # v2.272: enquanto alguem quer entrar, testa o servidor de login (SRV_TESTE)
        quer = {c.servidor for c in self.cli.values() if c.servidor and c.tent}
        quer |= {self.servidor_de(x[1].pasta) for x in self.abrir_fila[:1]}
        for S in quer - {None}:
            S.passo(agora)
        if agora >= self.prox_lista:
            self.prox_lista = agora + 15
            for ct in self.contas.values():
                ct.gravar_lista()
                ct.esquecer_ocultas()
                ct.gravar_painel()
        if agora >= self.prox_on:
            self.prox_on = agora + 1
            por_ui = {ui: set() for ui in self.contas}
            for pid, conta in self.logadas().items():
                c = self.cli[pid]
                if c.contas:
                    por_ui[c.contas.ui].add(conta)
                    if c.contas.reexibir(conta):
                        c.log("account", conta, "is back on the list (logged in again)")
            mem = {ui: [] for ui in self.contas}
            for pid, c in self.cli.items():
                if c.contas and c.criado and c.conta:
                    mem[c.contas.ui].append("\t".join([str(pid), str(c.criado), c.conta,
                                                       c.mundo_jogo or c.ult_mundo.get(c.conta.lower()) or "", c.pers or ""]))
            if agora >= self.__dict__.get("prox_nojogo", 0):
                self.prox_nojogo = agora + 3
                for ct in self.contas.values():
                    ct.gravar_no_jogo([(c.ficha or "", c.pers, c.mundo_jogo) for c in self.cli.values()
                                       if c.contas is ct and c.tela == "jogo" and c.pers and c.mundo_jogo])
            for ui, ls in mem.items():
                self.contas[ui].memoria_gravar(ls)
            for ui, nomes in por_ui.items():
                self.contas[ui].gravar_logadas(nomes)
        self.passo_abrir(agora)
        if agora >= self.prox_est:
            self.prox_est = agora + 1
            try:
                self.gravar_estado(agora)
            except Exception as e:
                self.amb.log("team panel:", repr(e))
        try:
            self.barra(agora)
        except Exception as e:
            self.amb.log("taskbar:", repr(e))
            self.barra_prox = agora + 60
        try:
            self.setas(agora)
        except Exception:
            pass

    # --- v3.0: painel de times (fila/frm_wbot_painel.lua no client de controle)
    def time_de(self, c):
        """(id, numero, personagem) do time do painel deste client ou None. v3.3: vale desde a abertura, na fila e na
        escolha do mundo; sem saber o personagem ainda (client de antes do WBOT.bat), basta a conta."""
        if c.pid == self.controle.get(c.contas.ui):
            return None
        T0, can = c.tent or {}, c.cancelado or ("", "", "")
        jogo = c.tela == "jogo"
        conta = (T0.get("conta") or can[0] or c.abrir or c.conta or "").lower()
        quem = (T0.get("pers") or can[2] or c.abrir_pers or "").strip("?") or (c.pers if jogo else "") or ""
        if not conta and not quem:
            return None
        achou = []                   # (id, personagem) de cada time em que ele esta
        onde = chave_mundo(T0.get("mundo") or can[1] or c.abrir_mundo or (c.mundo_jogo if jogo else "") or "")
        times = c.contas.times()
        for T in times:
            for m, mundo, pers in T["m"]:
                if conta and m.lower() != conta:
                    continue
                if onde and mundo and chave_mundo(mundo) != onde:      # v3.8: mesmo nome noutro mundo
                    continue
                if quem and pers == quem:
                    achou.append((0, T, pers))
                elif (conta and not pers) or not quem:      # v3.10: conta nova
                    achou.append((1, T, pers or quem))
        if not achou:
            return None
        # v3.23 (usuario: "formei um novo time e esta abrindo em outros numeros"): em mais de um time vale o ultimo ABERTO no
        # painel; so sem clique nenhum, o 1o da lista
        achou.sort(key=lambda x: x[0])
        A = c.contas.time_ativo()
        N = c.contas.numeros(times)
        for _, T, pers in achou:
            for _, mundo, p2 in T["m"]:
                a = A.get((chave_mundo(mundo), pers)) if p2 == pers and pers else None
                if a and a[0] == T["id"]:
                    return T["id"], N[T["id"]], pers
                if a and a[0] == "-" and not any(T2["liderT"].isdigit() and int(T2["liderT"]) > a[1] for _, T2, _ in achou):
                    return None                              # Enter alone: sem time
        ab = self.time_aberto.get((c.contas.ui, conta))      # conta nova: ainda sem nome no arquivo
        _, T, pers = next((x for x in achou if x[1]["id"] == ab), achou[0])
        return T["id"], N[T["id"]], pers

    def painel(self, c, cmd, args, agora):
        """Pedidos do client de controle (e das caixinhas dos outros)."""
        ct = c.contas
        if not ct:
            return
        if cmd == "p_entrar":
            jogando = {(k.pers, chave_mundo(k.mundo_jogo or k.mundo_de(k.conta) if k.conta else "")) for k in self.cli.values() if k.contas is ct and k.tela == "jogo" and k.pers and not k.tent}
            ts = [x[2:].split(">") for x in args if x.startswith("T>")]      # v3.4: time do painel desses personagens
            if ts:
                ct.ativar_time([t[0] for t in ts], jogando, so_pers=ts[0][1] if len(ts[0]) > 1 else None)
            for x in args:
                if len(ts) == 1 and x[:2] not in ("T>", "S>"):
                    self.time_aberto[(ct.ui, x.split(">")[0].lower())] = ts[0][0]
            for x in args:
                p = (x.split(">") + ["", ""])[:3]
                if x.startswith("S>"):
                    ct.ativar_time(None, jogando, (p[1], p[2]))
                elif p[0] and not x.startswith("T>"):
                    self.painel_entrar(ct, p[0], p[1], p[2] or "?", agora)
        elif cmd == "p_juntar":                              # v3.7: "Form team" / "FORM ALL TEAMS"
            ct.ativar_time(args, (), so_time=True)
            self.amb.log("team panel: forming the team again:", " ".join(T["nome"] for T in ct.times() if T["id"] in args))
        elif cmd == "p_ativar":                              # v3.28: caixa "Active team"
            jogando = {(k.pers, chave_mundo(k.mundo_jogo or k.mundo_de(k.conta) if k.conta else "")) for k in self.cli.values() if k.contas is ct and k.tela == "jogo" and k.pers and not k.tent}
            ct.ativar_time(args[:1], jogando, ativo=True)
            for T in ct.times():
                if T["id"] in args[:1]:
                    for m, _, pers in T["m"]:
                        if not pers:
                            self.time_aberto[(ct.ui, m.lower())] = T["id"]
                    self.amb.log("team panel: active team:", T["nome"])
        elif cmd == "p_denovo" and c.cancelado:
            self.por_tentativa(c, c.cancelado)
        elif cmd == "p_cancelar":
            self.painel_cancelar(ct, {x.lower() for x in args} if "*" not in args else None, agora)
        elif cmd == "p_fechar":
            self.painel_fechar(ct, {x.lower() for x in args}, agora)
        elif cmd == "p_controle":
            c.cancelado, c.do_painel = None, False
            self.controle[ct.ui] = c.pid
        self.prox_est = 0.0

    def por_tentativa(self, c, quem):
        """Usa um client que esta parado no login."""
        c.abrir, c.abrir_mundo, c.abrir_pers = quem[0], quem[1] or None, quem[2] or None
        c.cancelado, c.do_painel = None, True
        c.log("team panel: entering", quem[0], "->", (quem[2] or "").strip("?") or "(last character)", "in this client")

    def painel_entrar(self, ct, conta, mundo, pers, agora):
        k = conta.lower()
        k2 = (ct.ui, k)
        self.sem.pop(k2, None)
        if any(c.contas is ct and c.tela == "jogo" and not c.tent and (c.conta or "").lower() == k for c in self.cli.values()):
            self.amb.log("team panel:", conta, "is already in the game")
            return
        if any((c.tent or {}).get("conta", "").lower() == k or (c.abrir or "").lower() == k for c in self.cli.values()
               if c.contas is ct) or any(x[0].lower() == k for x in self.abrir_fila) \
                or any(a["conta"].lower() == k and not a.get("cancelado") for a in self.abertos.values()):
            return
        if not ct.senha(conta):
            self.sem[k2] = ("no saved password", agora + 60)
            self.amb.log("team panel:", conta, ": no saved password")
            return
        self.caidos.pop(k2, None)
        parados = [c for c in self.cli.values() if c.contas is ct and c.cancelado and c.tela == "login" and not c.tent]
        parados.sort(key=lambda c: c.cancelado[0].lower() != k)      # o da mesma conta primeiro
        if parados:
            self.por_tentativa(parados[0], (conta, mundo, pers))
            return
        self.quer_pers[k] = pers or None
        self.abrir_fila.append((conta, ct, mundo or None, None))

    def painel_cancelar(self, ct, contas, agora):
        """contas = None: todas as que ainda nao entraram."""
        def e(x):
            return contas is None or (x or "").lower() in contas
        for x in [x for x in self.abrir_fila if x[1] is ct and e(x[0])]:
            self.abrir_fila.remove(x)
            self.quer_pers.pop(x[0].lower(), None)
            self.reabrir.pop(x[0].lower(), None)
            self.amb.log("team panel:", x[0], "cancelled before opening")
        for a in self.abertos.values():
            if a.get("ui") == ct.ui and e(a["conta"]):
                a["cancelado"] = True
        for c in list(self.cli.values()):
            if c.contas is not ct or c.fechado or c.cancelado:
                continue
            conta = (c.tent or {}).get("conta") or c.abrir or (c.conta if c.tela == "mundo" else None)
            if not conta or not e(conta):
                continue
            if c.tela == "jogo" and c.tent and c.tent["fase"] == "voltar":
                c.tent = None                    # caiu no jogo e ia voltar: nao volta mais
                self.caidos[(ct.ui, conta.lower())] = c.pers or ""
                c.log("login of", conta, "cancelled in the panel (after the drop)")
            elif c.tela != "jogo":
                c.cancelar(agora, conta)
        for k2 in [k2 for k2 in self.caidos if k2[0] == ct.ui and contas is None]:
            del self.caidos[k2]

    def painel_fechar(self, ct, contas, agora):
        """Fecha o client das contas (no jogo ou nao) e nada reabre: quem mandou fechar foi o jogador."""
        self.painel_cancelar(ct, contas, agora)
        for a in self.abertos.values():
            if a.get("ui") == ct.ui and a["conta"].lower() in contas:
                a["cancelado"] = True
        for c in list(self.cli.values()):
            if c.contas is not ct or c.fechado:
                continue
            conta = c.conta_certa() if c.tela == "jogo" else (c.cancelado or ("",))[0] or c.conta
            if (conta or "").lower() in contas:
                c.log("closed in the team panel:", conta)
                c.fechado, c.tent = True, None
                self.caidos.pop((ct.ui, conta.lower()), None)
                if not self.amb.fechar_client(c.pid):
                    c.log("could not close the client")

    def escolher_controle(self, ct, agora):
        """O client de controle: parado no login, sem login em andamento e que o painel nao abriu. Fica o mesmo enquanto
        puder; se ele fecha ou entra no jogo, o proximo assume."""
        def serve(c):
            return (c.contas is ct and c.tem_painel and c.tela == "login" and not c.tent and not c.cancelado and not c.abrir and not c.do_painel
                    and not c.fechado and agora - c.t_aviso < CONTA_LOGADA)
        atual = self.cli.get(self.controle.get(ct.ui))
        if not (atual and serve(atual)):
            if ct.ui not in self.ctl_antes:      # v3.1: WBOT.bat reaberto: o painel fica no client em que estava
                l = next((x.split("\t") for x in _ler_linhas(os.path.join(ct.ui, "wbot_estado.txt"), "utf-8") if x.startswith("H\t")), [])
                self.ctl_antes[ct.ui] = l[2] if len(l) > 2 else ""
            bons = [c for c in self.cli.values() if serve(c)]
            atual = next((c for c in bons if c.ficha == self.ctl_antes[ct.ui]), bons[0] if bons else None)
            self.controle[ct.ui] = atual.pid if atual else None
        return atual

    def gravar_estado(self, agora):
        """ui/wbot_estado.txt a cada 1 s: "H seq ficha_do_controle servidor_ok abrindo na_fila", "E conta personagem codigo
        texto" de cada conta em uso e "C ficha conta personagem codigo texto" de cada client na tela de login."""
        self.est_seq += 1
        for ct in self.contas.values():
            ctl = self.escolher_controle(ct, agora)
            E, C = {}, []
            for conta, x, mundo, _ in self.abrir_fila:
                if x is ct:
                    E[conta.lower()] = (conta, (self.quer_pers.get(conta.lower()) or "").strip("?") or (self.reabrir.get(conta.lower()) or {}).get("pers") or "",
                                        "abrindo", "waiting to open", mundo or "")
            for a in self.abertos.values():
                if a.get("ui") == ct.ui:
                    E[a["conta"].lower()] = (a["conta"], (a.get("pers") or "").strip("?"), "abrindo", "opening", "")
            nfila = 0
            for c in self.cli.values():
                if c.contas is not ct or c.fechado:
                    continue
                cod, txt = c.situacao(agora)
                T = c.tent or {}
                conta = T.get("conta") or (c.cancelado or ("",))[0] or c.abrir or (c.conta if c.tela in ("jogo", "mundo") else "") or ""
                pers = (T.get("pers") or (c.cancelado or ("", "", ""))[2] or c.abrir_pers or "").strip("?") or (c.pers if c.tela == "jogo" else "") or ""
                nfila += cod == "fila"
                if conta and cod != "parado":
                    onde = (c.mundo_jogo if c.tela == "jogo" and not T else None) or T.get("mundo") or (c.cancelado or ("", ""))[1] or c.abrir_mundo or ""
                    E[conta.lower()] = (conta, pers, cod, txt, onde)
                if c.ficha and c.tela == "login":
                    C.append("\t".join(("C", c.ficha, conta, pers, cod, txt)))
            for k2 in [k2 for k2 in self.caidos if k2[0] == ct.ui and E.get(k2[1], ("",) * 3)[2] == "jogo"]:
                del self.caidos[k2]
            for (ui, k), pers in self.caidos.items():
                if ui == ct.ui and k not in E:
                    E[k] = (k, pers, "caiu", "dropped")
            for k2 in [k2 for k2, v in self.sem.items() if v[1] < agora]:
                del self.sem[k2]
            for (ui, k), v in self.sem.items():
                if ui == ct.ui and k not in E:
                    E[k] = (k, "", "erro", v[0])
            S = self.servidor_de(ct.pasta)
            h = "\t".join(("H", str(self.est_seq), ctl.ficha if ctl and ctl.ficha else "", "0" if S and S.fora else "1",
                           str(sum(1 for v in E.values() if v[2] in ("abrindo", "entrando"))), str(nfila)))
            _gravar(ct.arq("wbot_estado.txt"), "\n".join([h] + ["\t".join(("E",) + v) for v in E.values()] + C) + "\n")

    def barra(self, agora):
        """v2.290: um grupo por time na barra do Windows (wbot_barra.py). O time e o do jogo (o capitao); os numeros vao
        por ordem de chegada e ficam presos ao capitao enquanto alguem dele estiver no jogo."""
        if agora < self.barra_prox:
            return
        self.barra_prox = agora + 3
        quem, nomes = {}, {}
        for pid, c in self.cli.items():
            if c.contas and c.contas.barra_por_time():
                T = self.time_de(c)
                k = ("painel", T[0]) if T else (c.contas.capitao(c.pers, c.mundo_jogo) if c.tela == "jogo" and c.pers else None)
                if T:
                    nomes[pid] = T[2]
                if k:
                    quem[pid] = (c.contas.ui,) + k
        # trocou o capitao no mesmo time: o time guarda o numero
        novo = {k: self.time_de(self.cli[p])[1] for p, k in quem.items() if k[1] == "painel"}    # time do painel: numero dele
        for k in sorted(set(quem.values()) - set(novo)):
            antes = [self.barra_time[p][1] for p, q in quem.items() if q == k and p in self.barra_time]
            n = self.barra_num.get(k) or (max(set(antes), key=antes.count) if antes else None)
            novo[k] = None if n in novo.values() else n
        for k in novo:
            if novo[k] is None:
                novo[k] = next(i for i in range(1, 100) if i not in novo.values())
        self.barra_num = novo
        for pid, c in self.cli.items():
            if pid in quem:
                if self.amb.barra_por(pid, c.contas.ui, novo[quem[pid]], nomes.get(pid) or c.pers):
                    self.barra_time[pid] = (quem[pid], novo[quem[pid]])
            elif c.contas and (c.tela == "jogo" or pid in self.barra_time):
                self.amb.barra_tirar(pid)
                self.barra_time.pop(pid, None)
        for pid in [p for p in self.barra_time if p not in self.cli]:
            del self.barra_time[pid]

    # --- "+ Open": abre um client novo por conta marcada e entra com a senha salva
    def passo_abrir(self, agora):
        logadas = {c.lower() for c in self.logadas().values()}
        for ct in list(self.contas.values()):
            pedidas, mundo, papel = ct.pedido_abrir(self.abrir_vistos) or ((), None, None)
            for conta in pedidas:
                ja = ({x[0].lower() for x in self.abrir_fila} | {a["conta"].lower() for a in self.abertos.values()}
                      | {(c.tent or {}).get("conta", "").lower() for c in self.cli.values()})
                if conta.lower() in logadas or conta.lower() in ja:
                    self.amb.log("open account", conta, ": already logged in / opening")
                elif not ct.senha(conta):
                    self.amb.log("open account", conta, ": no saved password (save it in the Accounts list)")
                else:
                    self.abrir_fila.append((conta, ct, mundo, papel))
        if self.abrir_fila and agora >= self.abrir_t:
            S = self.servidor_de(self.abrir_fila[0][1].pasta)
            if S and not S.pode(agora, self.abrir_T):       # v2.272: servidor fora do ar: abre quando voltar
                if not self.abrir_T.get("fora"):
                    self.abrir_T["fora"] = True
                    self.amb.log("opening clients: waiting for the login server (%d in line)" % len(self.abrir_fila))
                return
            self.abrir_T = {"conta": "a new client", "fora": self.abrir_T.get("fora") and len(self.abrir_fila) > 1}
            conta, ct, mundo, papel = self.abrir_fila.pop(0)
            volta = self.reabrir.pop(conta.lower(), None)
            if volta is not None and conta.lower() in logadas:
                self.amb.log("reopen", conta, ": already logged in (opened by hand)")
                return
            self.abrir_t = agora + ABRIR_INTERVALO
            linha = self.amb.linha_launcher(ct.pasta)
            if not linha:
                self.amb.log("open account", conta, ": launcher line unknown (open one client by the launcher first)")
            else:
                pid = self.amb.abrir_client(ct.pasta, linha)
                if pid:
                    self.abertos[pid] = {"conta": conta, "t": agora, "mundo": mundo, "papel": papel, "reativar": volta,
                                         "pers": self.quer_pers.pop(conta.lower(), None), "ui": ct.ui}
                    self.amb.log(pid, "opened a new client for", conta, "->",
                                 mundo or ct.mundo(conta) or "(world unknown)", "(chosen)" if mundo else "")
        for pid in list(self.abertos):
            if agora - self.abertos[pid]["t"] > ABRIR_PRAZO:
                self.abertos.pop(pid)
            elif pid in self.cli:
                a = self.abertos.pop(pid)
                self.cli[pid].abrir, self.cli[pid].abrir_mundo = a["conta"], a.get("mundo")
                self.cli[pid].papel = a.get("papel")
                self.cli[pid].abrir_reativar = a.get("reativar")
                self.cli[pid].abrir_pers, self.cli[pid].do_painel = a.get("pers"), True
                if a.get("cancelado"):           # v3.0: cancelado enquanto o client abria
                    self.cli[pid].cancelar(agora, a["conta"], a.get("mundo"), a.get("pers"))

    # --- setas para cima/baixo na lista de mundos (o Lua do client so le SHIFT/CTRL/ALT): lidas aqui so com a janela
    # desse client na frente e a lista na tela; grava ui/wbot_k_<ficha>.txt = "subidas descidas" (contagem total)
    def setas(self, agora):
        est = []
        for vk in (0x26, 0x28):               # VK_UP, VK_DOWN (le sempre: o bit "apertou desde a ultima" e consumido)
            s = self.amb.tecla(vk) & 0xFFFF
            est.append((bool(s & 0x8000), bool(s & 1)))
        c = self.cli.get(self.amb.pid_da_frente())
        if not c or not c.lista or c.tela != "mundo" or not c.ficha or agora - c.t_aviso > 2:
            return
        K = c.setas = c.setas or {"n": [0, 0], "baixo": [None, None], "prox": [0, 0], "grav": None}
        for i, (baixo, apertou) in enumerate(est):
            if baixo and K["baixo"][i] is None:
                K["baixo"][i], K["prox"][i] = agora, agora + 0.4
                K["n"][i] += 1
            elif baixo and agora >= K["prox"][i]:
                K["n"][i] += 1
                K["prox"][i] = agora + 0.12
            elif not baixo:
                if apertou and K["baixo"][i] is None:
                    K["n"][i] += 1             # toque curto entre duas leituras
                K["baixo"][i] = None
        txt = "%d %d" % tuple(K["n"])
        if txt != K["grav"]:
            K["grav"] = txt
            _gravar(os.path.join(c.ui, "wbot_k_%s.txt" % c.ficha), txt + "\n", "utf-8")

    def busca_rapida(self):
        """Client novo do "+ Open" ainda sem patch: o ajudante procura mais vezes."""
        return any(pid not in self.cli for pid in self.abertos)
