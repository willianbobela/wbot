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
        "escolha"                     (tela de personagens) sem mundo guardado: o jogador escolhe

REGRA DO USUARIO (07/12): nunca entrar sozinho numa tela de login sem acao do jogador. Uma tentativa so nasce de um
clique na lista (ou do OK manual), do "+ Open" ou de uma queda na escolha do mundo durante uma tentativa; acaba quando o
client entra no jogo (avisos param), quando o jogador troca a conta do campo, ou com "Retry" desligado.
"""
import os
import time

# ---------------------------------------------------------------------------------------------------------------- tempos
CONTA_LOGADA = 4        # s sem aviso de nenhuma tela = entrou no jogo (conta logada naquele client)
RE_ESPERA = 20          # s ainda no login depois do OK = nao entrou (servidor ocupado, caiu...): tenta de novo
RE_MUNDO_ESPERA = 20    # s ainda na lista de mundos depois de pedir o mundo = pede de novo
MUNDO_CONFIRMA = 10     # (sem uso desde a v2.181: o mundo vale quando o client entra no jogo)
JOGAR_ESPERA = 2         # s depois de a lista de mundos sumir: escolhe o personagem e aperta Enter Game
JOGAR_REPETE = 32        # s (o botao Enter Game tem recarga de 30 s) ainda na tela de personagens: Enter Game de novo
JOGAR_VEZES = 4          # vezes
QUEDA_ENTER = 30        # s: depois de uma queda, Enter na caixa "Connection interrupted" so neste prazo
SENHA_VALE = 10         # s que a senha fica na memoria do client esperando o WBOTJ; depois e apagada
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
D_SAIDA_ON = 0x1F4      # v2.225: 1 = este client avisa a saida (sem isso nao reabre)
SAIDA_COD = 0x57        # codigo do processo na saida por querer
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
        criado noutro mundo (account5 no White Horse, 09/12) levava o relogin para la."""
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
        self.jogo_enter = None         # (proximo Enter, vezes) na caixa da queda no jogo
        self.jogo_fecha = None         # v2.232: quando fechar o client parado na caixa da queda
        self.relogin_ate = 0.0         # Re-Login pedido: o OK vai ao login mesmo com a opcao desligada
        self.flag_ate = 0.0            # ate quando o diag+0x1E0 fica 1 (queda/Re-Login em andamento)
        self.jogo_pend = None          # (quando, relogin) queda no jogo sem conta conhecida
        self.setas = None
        self.papel = None              # v2.205: papel do "+ Open" (hell / coleta), gravado em wbot_papel_<ficha>.txt
        self.papel_grav = None
        self.pers = None               # v2.192: personagem no jogo (o Lua do WBOT manda o nome; wbot_client.py)
        self.jogo_t = None             # v2.197: hora em que entrou no jogo
        self.abrir_reativar = None     # v2.196: client reaberto depois que o antigo fechou: {"pers", "mundo"}
        self.criado = None             # v2.225: hora de criacao do processo
        self.mundo_jogo = None         # v2.225: mundo do titulo da janela
        self.saida_on = False          # v2.225: este client avisa quando o jogador sai por querer
        self.saiu = False
        self.fim = None                # codigo com que o processo terminou
        self.caixa = False             # Sandboxie
        self.prox_mundo = 0.0
        self.nao_reabre = None         # v2.232: Gerente.motivo_nao
        self.fechado = False           # v2.205: o Lua pediu para fechar (app do Hell Print terminou): nao reloga

    def log(self, *a):
        self.amb.log(self.pid, *a)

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
        if p[0] == "L":
            self.flag_ate = 0.0         # v2.185: chegou ao login
            self.queda_t = 0.0          # de volta ao login: nunca mais Enter por causa da queda (Enter aqui = OK vazio)
            campo = p[2] if len(p) > 2 else ""
            self.campo = campo or None
            if anterior != "login":
                self.lista = False
            self.no_login(agora, anterior)
        else:
            flags = p[2] if len(p) > 2 else ""
            antes = self.lista
            self.lista = "L" in flags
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
            elif cmd == "parar":
                if self.tent:
                    self.log("login of", self.tent["conta"], "cancelled (account changed in the field)")
                self.tent = None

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
            self.entrar(agora, "opening" if T["fase"] == "abrir" else "reconnecting")
        elif T["fase"] in ("login", "mundo", "jogar") and agora - T["t"] >= RE_ESPERA:
            # v2.191: a volta depois da queda dentro do jogo tenta sem parar (fila, servidor ocupado...)
            if self.contas and not self.contas.retry() and not T.get("reativar"):
                self.log("login of", T["conta"], "did not go through; Retry is off")
                self.tent = None
                return
            self.entrar(agora, "still on the login screen")

    def no_mundo(self, agora):
        T = self.tent
        if not T:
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
                pers = T.get("pers") or (self.contas.personagem(T["conta"], T["mundo"]) if self.contas else None)
                self.canal.responder(*(["jogar", pers or ""] + (["R"] if T.get("reativar") else [])))
                self.log("entering the game with", pers or "(the selected character)", "for", T["conta"],
                         "(try %d)" % T["jogar_n"])
            return
        if T["fase"] == "login":
            T["fase"], T["t"] = "mundo", agora
            T["mundo"] = T["mundo"] or self.mundo_de(T["conta"])
        if T["fase"] != "mundo" or not self.lista or agora < T["prox"]:
            return
        if not T["mundo"]:
            self.canal.responder("escolha")
            self.log("no world saved for", T["conta"], "(choose it on the list)")
            T["prox"] = agora + 3600
            return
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

    def caixa_aberta(self):
        """v2.232: a caixa da queda apareceu mais vezes do que o OK dela foi a tela de login = ainda esta na tela."""
        n, ok = self.m_ler(D_QJOGO, 4), self.m_ler(D_OKLOGIN, 4)
        return bool(n and ok) and int.from_bytes(n, "little") > int.from_bytes(ok, "little")

    def fechar_caido(self, agora):
        """v2.232: o OK da caixa da queda. So fecha se vai reabrir; quem saiu por querer nunca chega aqui."""
        self.jogo_fecha = None
        if self.saiu or self.amb.saiu_de_proposito(self.pid) or not self.tent or not self.caixa_aberta():
            return
        nao = self.nao_reabre(self, agora, True) if self.nao_reabre else "?"
        if nao:
            self.log("'Connection interrupted' box left open: not reopening,", nao)
            return
        if self.amb.fechar_client(self.pid):
            self.log("Ok: closing the disconnected client")
        else:
            self.log("the disconnected client could not be closed")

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
            self.saida_on = (self.m_ler(D_SAIDA_ON, 4) or b"")[:1] == b"\1"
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
        # v2.185: queda dentro do jogo / Re-Login
        qj, rl = self.m_ler(D_QJOGO, 4), self.m_ler(D_RELOGIN, 4)
        if qj and rl:
            qj, rl = int.from_bytes(qj, "little"), int.from_bytes(rl, "little")
            if self.qj_n is None:
                self.qj_n, self.rl_n = qj, rl
                if qj and self.caixa_aberta() and self.tela in (None, "jogo"):
                    self.queda_jogo(agora, False)     # v2.232: WBOT.bat aberto com o client ja parado na caixa
            else:
                novo_rl = rl != self.rl_n
                if novo_rl:
                    self.rl_n = rl
                    self.relogin_ate = agora + 60
                if qj != self.qj_n:
                    self.qj_n = qj
                    self.queda_jogo(agora, agora < self.relogin_ate)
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
            if self.tent and self.tent.get("pers"):
                self.pers = self.tent["pers"]
            if self.tent:
                self.log("login of", self.tent["conta"], "done (in the game)")
                M = self.tent.get("mundo")
                if M and self.contas and self.contas.guardar_mundo_bot(self.tent["conta"], M):
                    self.log("world of account", self.tent["conta"], "=", M, "(entered by the bot)")
            self.tent = None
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
        self.prox_on = 0.0
        self.abrir_vistos, self.abrir_fila, self.abertos, self.abrir_t = {}, [], {}, 0.0
        self.reabrir = {}          # v2.196: conta -> {"pers", "mundo"} do client que fechou sozinho
        self.reabrir_n = {}        # conta -> [horas das reaberturas] (no maximo REABRIR_MAX em REABRIR_JANELA)
        self.reabrir_curtas = {}   # v2.197: conta -> quedas seguidas pouco depois de entrar no jogo

    def contas_de(self, pasta):
        ui = self.amb.pasta_ui(pasta)
        if ui not in self.contas:
            self.contas[ui] = Contas(pasta, ui)
        return self.contas[ui]

    def cliente(self, pid, h, diag):
        c = self.cli.get(pid)
        if c is None or c.diag != diag:
            pasta = self.amb.pasta_do_pid(pid)
            novo = Cliente(pid, h, diag, pasta, self.amb.pasta_ui(pasta) if pasta else "", self.amb)
            if c is not None:                 # patch refeito: guarda o que ja sabia do login
                for k in ("ficha", "canal", "tela", "t_aviso", "campo", "conta", "tent", "q_n", "abrir", "abrir_mundo",
                          "ult_mundo", "papel", "fechado", "pers", "jogo_t", "abrir_reativar", "criado",
                          "mundo_jogo", "saiu", "caixa"):
                    setattr(novo, k, getattr(c, k))
                novo.q_n = None
            novo.contas = self.contas_de(pasta) if pasta else None
            novo.nao_reabre = self.motivo_nao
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
        queda = bool(T and T.get("reativar") and T.get("fase") == "voltar" and agora - T["t"] <= REABRIR_PRAZO)
        no_jogo = c.tela == "jogo" and not (T and not queda)
        if not C or c.fechado or not (queda or no_jogo):
            return
        cod = "code %s" % ("?" if c.fim is None else hex(c.fim))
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
        nao = self.limite(conta, ficou, agora)
        self.reabrir_curtas[k] = self.reabrir_curtas.get(k, 0) + 1 if ficou is not None and ficou < REABRIR_CURTO else 0
        if nao:
            c.log("client of", conta, "closed: not reopening,", nao)
            return
        hs = [x for x in self.reabrir_n.get(k, []) if agora - x < REABRIR_JANELA]
        self.reabrir_n[k] = hs + [agora]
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
        if agora >= self.prox_lista:
            self.prox_lista = agora + 15
            for ct in self.contas.values():
                ct.gravar_lista()
                ct.esquecer_ocultas()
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
            for ui, ls in mem.items():
                self.contas[ui].memoria_gravar(ls)
            for ui, nomes in por_ui.items():
                self.contas[ui].gravar_logadas(nomes)
        self.passo_abrir(agora)
        try:
            self.setas(agora)
        except Exception:
            pass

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
                    self.abertos[pid] = {"conta": conta, "t": agora, "mundo": mundo, "papel": papel, "reativar": volta}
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
