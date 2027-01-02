"""WBOT (ui/frm_wbot.lua): patch em memória do client. Independente (só a biblioteca padrão do Python, Windows).

O client.exe em disco não muda: é preciso rodar a cada vez que o jogo abre (iniciar.py / launcher).
Reconhece dois clients pelos bytes e não mexe em nenhum outro:

Nimbus (client.exe de 2020, UPX, UI em texto; a janela entra pelo ui.xml):
    0xc38bc0  uiSendTestEvent(texto): se o texto começa com "TargetNe", dispara o evento do TAB
              "TargetNearestEnemy" (objeto 0x1340450, tratador 0x78e270) como o uiSkill_NormalAttack dispara o dele
              (0xa17830: gestor 0xa54a20 -> [vt+0x4c], EvParam {'i', 1}, 0xa5ca60 = thiscall ret 0xc).

Oficial (client.exe de 2023, sem UPX, UI compilada em .dat):
    0xbe90e0  uiSendTestEvent: o mesmo, com o TAB em 0x1136780, gestor 0x9ea8b0 -> [vt+0x5c], disparo 0x9f4ca0.
    0x934fb0  uiChatSendChatMessage(canal, nome, msg, linha): "-wbot" (até 5 vezes, enquanto o Lua do WBOT não o
              pega antes) não é enviado e carrega a UI do WBOT pelo caminho do comando de console "ui pushstring"
              (0xcb2d40): documento 0xa67380 (ctor) / 0xa66fb0 (ParseString texto, cp [0x12bead4], ret 0x10;
              al = 1 se leu, 0 se o XML está quebrado) / raiz em doc+0x40 / gestor de UI [0x12beb84] ->
              0xc86d70(raiz, 0) / 0xa67af0 (dtor), com "enable same name" [0x12beacc] = 1 durante a carga.
              msg = std::string em [esp+0x24] na entrada (buf +4, tamanho +0x14, capacidade +0x18).
    Formato do XML (xml_da_janela), achado testando no client 13.127.680 em 14/11 (janela abriu com uma tamer):
      - 0xc92f60 -> 0xc91fe0 trata o 1º nó do documento (e irmãos) como widget, filho da camada atual: <Ui> ou
        <Layer> em volta = nada criado; o leitor recusa mais de uma raiz. Raiz única = contêiner wbWBot.
      - <Script file> não acha o .lua solto (procura no data.evp): o Lua entra por dofile(caminho absoluto) no
        OnUpdate do widget wtWBotCarrega, que guarda a janela em WBOT_FORM_OBJ e chama WBOT_Alternar.
      - uiSendTestEvent("WBOTx") soma em diag[x-'A'] (cave+0xe00) e "WBOTE<erro>" guarda o erro em cave+0xe10:
        A = carregador rodou, B = dofile ok, D = janela chamada.
    Opções para um client que já tem o patch: --chat (troca o desvio do chat), --so-lua (manda só o carregador).

Oficial 13.127.680 bytes (2026-10-27): o mesmo código deslocado (perfil OFICIAL_2026; same name 0x12ce314).

Nenhuma tela do jogo usa uiSendTestEvent.

Uso:
    python wbot_client.py              aplica nos clients abertos
    python wbot_client.py --esperar    espera um client abrir, aplica e sai
"""
import ctypes
import ctypes.wintypes as W
import os
import re
import struct
import subprocess
import sys
import threading
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))   # v2.180: o Python portatil nao poe a pasta do script
import wbot_barra                                                 # noqa: E402  (barra do Windows por time)
import wbot_login                                                 # noqa: E402  (login automatico)

k32 = ctypes.WinDLL("kernel32", use_last_error=True)
k32.OpenProcess.restype = W.HANDLE
k32.VirtualAllocEx.restype = ctypes.c_void_p
k32.VirtualAllocEx.argtypes = [W.HANDLE, ctypes.c_void_p, ctypes.c_size_t, W.DWORD, W.DWORD]
k32.ReadProcessMemory.argtypes = [W.HANDLE, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t, ctypes.POINTER(ctypes.c_size_t)]
k32.WriteProcessMemory.argtypes = [W.HANDLE, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t, ctypes.POINTER(ctypes.c_size_t)]
k32.VirtualProtectEx.argtypes = [W.HANDLE, ctypes.c_void_p, ctypes.c_size_t, W.DWORD, ctypes.POINTER(W.DWORD)]
k32.FlushInstructionCache.argtypes = [W.HANDLE, ctypes.c_void_p, ctypes.c_size_t]
k32.CloseHandle.argtypes = [W.HANDLE]
k32.QueryFullProcessImageNameW.argtypes = [W.HANDLE, W.DWORD, W.LPWSTR, ctypes.POINTER(W.DWORD)]

UI_TESTE_ORIG = bytes.fromhex("83ec08837c240c00")    # sub esp,8; cmp dword ptr [esp+0xc],0 (igual nos dois)

NIMBUS = {
    "nome": "Nimbus",
    "teste": 0xC38BC0, "gestor": 0xA54A20, "vt": 0x4C, "dispara": 0xA5CA60, "tab": 0x1340450,
    "ver_evt": 0x12415F8, "rede": 0x423D8A, "envia": 0xA94E70, "ver_envio": 0x8B1F1B, "inter_evt": 0x1241208,
    # v2.49: time (c2s_team_leave, envio sem argumento, c2s_team_agree_invite, tratador do s2c_team_by_invite)
    "sair_evt": 0x123F590, "envia0": 0xA94E50, "aceita_evt": 0x123F5D8,
    "convite": 0x8BD570, "convite_orig": bytes.fromhex("6aff68a082fd00"),
    "capitao_evt": 0x123F4B8,   # v2.225: c2s_team_elevate_captain {'I'} (menu do retrato 0x8BDAD0)
    "attrib_evt": 0x123F668, "envia2": 0xA94E90,   # v2.66: c2s_team_set_attrib (2 inteiros), envio 0x8BDA00
    "time_get": 0x76B790,
    "time_rede": 0x133FA50,   # v2.62: canal do sistema de time (getter 0x76B790; [obj de time+0x2fc])
    # v2.214: o client Nimbus nao tem uiUserHelpFindNpcObjectIdListByTableId / uiUserHelpInteractiveByClassId (so o
    # oficial): "WBOTT" as registra no Lua do jogo (montar_npc). Cena [cena_obj] com a lista de objetos em +0x160 (a mesma
    # que o TAB 0x78E270 percorre), personagem [eu_obj]; objeto: id +8, flags +0xC, tipo +0x10, x/y +0x790/+0x794
    # (conferido lendo o client aberto ao lado da Avatar 158 e da Witch 180).
    "cena_obj": 0x133F2AC, "eu_obj": 0x133F914, "criatura": 0x122F080, "eh_do_tipo": 0xA7F520,
    "lua_texto": 0xAF2DD0, "lua_fecho": 0xAF3000, "lua_poe": 0xAF2F80, "lua_inteiro": 0xAF2DF0,
    # v2.210 (pedido do usuario: menu de entrada tambem no Nimbus): o 003 tem o mesmo script de protecao da senha do
    # oficial (local/common/help/help_lgs.xml identico). Achados lendo a memoria de um client 003 aberto: gerente de
    # telas [0x1341AF0]+0x10 = UiLayerLogin (vtable 0x109277C, RTTI .?AVUiLayerLogin@@), script em [+0x2A0], campo de
    # senha [+0xC4]; chamador de Lua 0x566830 (thunk 0x4173F0); clique no OK 0x7B3190 (ret 8; chama 0x7B2BE0, que le
    # os campos por vfunc 0x78 e pede OnG); PE do script 0x7B1420 (evento "SI" 0x1341140); tratador do SI 0x7B1940.
    # Sem a rotina de desenhar a letra no campo: no Nimbus os asteriscos vao pelo Lua (SetText).
    "telas": 0x1341AF0, "tela_login": 0x10, "login_vt": 0x109277C, "login_script": 0x2A0,
    "lua_chama": 0x566830, "lua_chama_orig": bytes.fromhex("558bec83e4c0"),
    "ok_login": 0x7B3190, "ok_login_orig": bytes.fromhex("568bf1e85959c7ff"),
    "pe_fn": 0x7B1420, "pe_orig": bytes.fromhex("83ec088b4c2410"),
    "si_fn": 0x7B1940, "si_orig": bytes.fromhex("568bf190"),
    "assinaturas": {
        0x10901FC: b"TargetNearestEnemy\x00",
        0x103B8E9: bytes.fromhex("68fc010901b950043401"),   # push "TargetNearestEnemy"; mov ecx,0x1340450
        0xA17848: bytes.fromhex("8b424cffd068508634018bc8e807520400"),  # uiSkill_NormalAttack
    },
}

OFICIAL = {
    "nome": "official",
    "teste": 0xBE90E0, "gestor": 0x9EA8B0, "vt": 0x5C, "dispara": 0x9F4CA0, "tab": 0x1136780,
    "ver_evt": 0x105FB98, "rede": 0x8829A0, "envia": 0xA65990, "ver_envio": 0x86CDCF, "inter_evt": 0x105F7A8,
    # v2.49: time (c2s_team_leave, envio sem argumento, c2s_team_agree_invite, tratador do s2c_team_by_invite)
    "sair_evt": 0x105DFA0, "envia0": 0xA65970, "aceita_evt": 0x105DFE8,
    "convite": 0x876470, "convite_orig": bytes.fromhex("6aff689067e000"),
    "chat": 0x934FB0, "chat_orig": bytes.fromhex("6aff687457e100"),   # push -1; push 0xe15774
    "doc_ctor": 0xA67380, "doc_parse": 0xA66FB0, "doc_dtor": 0xA67AF0, "cp": 0x12BEAD4,
    "ui_mgr": 0x12BEB84, "ui_carrega": 0xC86D70, "mesmo_nome": 0x12BEACC,
    "assinaturas": {
        0xEA5B20: b"TargetNearestEnemy\x00",
        0xE58CA9: bytes.fromhex("68205bea00b980671301"),   # push "TargetNearestEnemy"; mov ecx,0x1136780
        0x9A8EE8: bytes.fromhex("8b425cffd06880d113018bc8e8a7bd0400"),  # uiSkill_NormalAttack
        0xCB302E: bytes.fromhex("578d4c2468"),             # pushstring: push edi; lea ecx,[esp+0x68]
        0xCB30EC: bytes.fromhex("e87f3cfdff"),             # pushstring: call 0xc86d70
    },
}

OFICIAL_2026 = {
    "nome": "official 13127680",
    "teste": 0xBF52D0, "gestor": 0x9F6AA0, "vt": 0x5C, "dispara": 0xA00E90, "tab": 0x1145EF0,
    "ver_evt": 0x106F230, "rede": 0x88C680, "envia": 0xA71B80, "ver_envio": 0x876AAF, "inter_evt": 0x106EE40,
    # v2.49: time (c2s_team_leave, envio sem argumento, c2s_team_agree_invite, tratador do s2c_team_by_invite)
    "sair_evt": 0x106D638, "envia0": 0xA71B60, "aceita_evt": 0x106D680,
    "convite": 0x880150, "convite_orig": bytes.fromhex("6aff68c030e100"),
    "chat": 0x93ED40, "chat_orig": bytes.fromhex("6aff68a420e200"),   # push -1; push 0xe220a4
    "doc_ctor": 0xA73570, "doc_parse": 0xA731A0, "doc_dtor": 0xA73CE0, "cp": 0x12CE31C,
    "ui_mgr": 0x12CE3CC, "ui_carrega": 0xC92F60, "mesmo_nome": 0x12CE314,
    "cam": 0x1170054, "cam_site": 0x80B005,
    "assinaturas": {
        0xEB3290: b"TargetNearestEnemy\x00",
        0xE65B29: bytes.fromhex("689032eb00b9f05e1401"),   # push "TargetNearestEnemy"; mov ecx,0x1145ef0
        0x9B4F68: bytes.fromhex("8b425cffd06880c914018bc8e817bf0400"),  # uiSkill_NormalAttack
        0xCBF21E: bytes.fromhex("578d4c2468"),             # pushstring: push edi; lea ecx,[esp+0x68]
        0xCBF2DC: bytes.fromhex("e87f3cfdff"),             # pushstring: call 0xc92f60
    },
}

# Oficial ver.6403 (25/11/2026): client.exe protegido (6.795.264 bytes, secoes com nomes aleatorios; o codigo so
# aparece na memoria depois de aberto). Mesmo codigo do 13.127.680 em outros enderecos, achados no dump da memoria
# comparando os trechos com o client de 17/11 (scratchpad achar_perfil.py) e conferidos pelas referencias.
OFICIAL_6403 = {
    "nome": "official 6403",
    "teste": 0xBFF600, "gestor": 0xB08010, "vt": 0x5C, "dispara": 0xB120A0, "tab": 0x113CFF0,
    "ver_evt": 0x1066330, "rede": 0x8884F0, "envia": 0xB82000, "ver_envio": 0x872A3F, "inter_evt": 0x1065F40,
    # v2.49: time (c2s_team_leave, envio sem argumento, c2s_team_agree_invite, tratador do s2c_team_by_invite)
    "sair_evt": 0x1064738, "envia0": 0xB81FE0, "aceita_evt": 0x1064780,
    "convite": 0x87C0E0, "convite_orig": bytes.fromhex("6aff68f0bde000"),
    "capitao_evt": 0x1064660,   # v2.191: c2s_team_elevate_captain {'I'} (menu do retrato 0x87C520)
    # v2.225: os dois "sair do jogo" de proposito (OK da caixa msg_exit_game e a saida sem caixa): push 0; nop;
    # call PostQuitMessage (8 bytes). Marcados para o WBOT.bat nunca reabrir quem saiu por querer
    "saida": (0x7493BA, 0x74D475),
    "attrib_evt": 0x1064810, "envia2": 0xB82020,   # v2.66: c2s_team_set_attrib (2 inteiros), envio 0x87C480
    "time_get": 0x763720,
    "time_rede": 0x113C350,   # v2.62: canal do sistema de time (getter 0x763720; [obj de time+0x2fc])
    "chat": 0x93AA40, "chat_orig": bytes.fromhex("6aff6884ade100"),   # push -1; push 0xe1ad84
    "doc_ctor": 0xB839F0, "doc_parse": 0xB83620, "doc_dtor": 0xB84160, "cp": 0x12C52F4,
    "ui_mgr": 0x12C53A4, "ui_carrega": 0xC9D290, "mesmo_nome": 0x12C52EC,
    "cam": 0x1167154, "cam_site": 0x806FB5,
    # v2.77: fila do login (UiLayerSelectCharacterBase: numero da fila; [this+0xe4] = frmGameWatting) e o carregador de
    # widget com o pai escolhido (this = ui_mgr; 0, pai, no, 0; ret 0x10), o mesmo que o ui_carrega chama
    "fila": 0x7A2360, "fila_orig": bytes.fromhex("6aff6818ebdf00"),
    "ui_filho": 0xC9C310, "ui_filho_orig": bytes.fromhex("6aff689893e400"),
    # v2.144: tela de login (UiLayerLogin, vtable 0xEADBB4 entrada 14 = ao entrar na tela: mostra o layLogin, poe o foco
    # no edtUsername e le [User] Account do config.ini). [this+0xbc] = layLogin, +0xf4 = frmLogin, +0xc0 = edtUsername,
    # +0xc4 = edtPassword (UiLayerLogin 0x79F520)
    "login": 0x79E9E0, "login_orig": bytes.fromhex("6aff6898e7df00"),
    # v2.180: senha entregue por dentro do client ("WBOTJ", montar_senha; ver wbot_login.py). A senha do login nao fica
    # no campo: cada letra vai ao script de protecao help_lgs.xml ([UiLayerLogin+0x2ac], Lua proprio chamado por
    # 0x4568A0(obj, nome, formato, ...)), que injeta letras falsas pelo teclado do Windows (PE 0x79CA30 -> evento "SI"
    # -> 0x79CE60 -> OnSI -> keybd_event) e descarta letra real igual a uma falsa que nao voltou.
    "telas": 0x113E2F8, "tela_login": 0x10, "login_vt": 0xEADBB4,     # gerente de telas; [gerente+0x10] = UiLayerLogin
    "lua_chama": 0x4568A0, "lua_chama_orig": bytes.fromhex("558bec83e4c0"),
    "ok_login": 0x79E290, "ok_login_orig": bytes.fromhex("568bf1e868fbffff"),   # clique no OK (thiscall, ret 8)
    "pe_fn": 0x79CA30, "pe_orig": bytes.fromhex("83ec088b4c2410"),            # PE do script = poe o evento "SI"
    "si_fn": 0x79CE60, "si_orig": bytes.fromhex("568bf190"),                  # tratador do "SI" (thiscall, ret 4)
    # poe 1 letra no desenho do EditBox (thiscall, arg = letra; ret 4), a mesma que o OnChar do campo chama
    "senha_letra": 0xC2F570, "senha_letra_orig": bytes.fromhex("6aff681711e400"),
    # v2.162 (pedido do usuario: "Connection interrupted" na pre-fila do mundo volta a selecao de mundos e tenta de novo
    # sem digitar a senha): o mundo escolhido fica na tela de personagens (UiLayerSelectCharacter/1/2, vtable entrada
    # 17 = conexao caiu: caixa "server_disconnect" cujo OK vai ao gs_start). Gancho conta as quedas (diag+0x1D0); a
    # entrada 14 (0x7A48E0, comum as 3; [this+0xbc] = laySelectChar) carrega frm_wbot_mundo.xml (diag+0x1D4 = ultimo
    # laySelectChar com ele). "WBOTX" fecha as caixas de mensagem abertas (0xBDE700, ecx = 0x12C52B8; o proprio jogo
    # chama ao trocar de tela).
    "desc": (0x7A4520, 0x7A4660, 0x7A47A0),
    "desc_orig": (bytes.fromhex("6aff6860eedf00"), bytes.fromhex("6aff6890eedf00"), bytes.fromhex("6aff68c0eedf00")),
    "selchar": 0x7A48E0, "selchar_orig": bytes.fromhex("568bf18b8ebc000000"),
    "msg_fecha": 0xBDE700, "ui_msgs": 0x12C52B8,
    # v2.185 (pedido do usuario: botao "Re-Login" do menu System e reconectar na queda dentro do jogo): a tela do jogo
    # (CGameStageGame, vtable 0xEA9E34 entrada 9 = 0x763880) na queda limpa o mundo, fecha a conexao (0x749A40) e manda
    # o evento local "DisconnectServer"; a UiLayerWorld (0x7ACED0) mostra a caixa "server_disconnect1" cujo OK
    # (0x7AB7B0, guardado em 0x7ACFE0 "mov ebx,0x7AB7B0") so faz ExitProcess. Trocas: o OK vai a tela de login
    # (troca de tela 0x74BB80("gs_start") no gerente [[0x113BCE8]+4], como a tela de personagens faz) quando
    # diag+0x1E0 = 1; a caixa soma 1 em diag+0x1D8; "WBOTG" (Re-Login) chama a mesma 0x763880 e soma 1 em diag+0x1DC;
    # a entrada da UiLayerWorld (0x7AB6F0, [this+0xdc] = layWorld) carrega frm_wbot_sys.xml (mostra o "Re-Login").
    "jogo_ok_set": 0x7ACFE0, "jogo_ok": 0x7AB7B0, "jogo_ok_orig": bytes.fromhex("6a0090e8"),
    "jogo_caixa": 0x7ACED0, "jogo_caixa_orig": bytes.fromhex("6aff6810f7df00"),
    "jogo_lost": 0x763880, "jogo_lost_orig": bytes.fromhex("8b0d04b61301"),
    "jogo_ent": 0x7AB6F0, "jogo_ent_orig": bytes.fromhex("c781d800000001000000"),
    "app": 0x113BCE8, "troca_tela": 0x74BB80, "troca_tela_orig": bytes.fromhex("6aff684b84df00"),
    "gs_start": 0xEA7B7C, "jogo_vt": 0xEA9E34,
    "assinaturas": {
        0xEABBC0: b"TargetNearestEnemy\x00",
        0xE5E4D9: bytes.fromhex("68c0bbea00b9f0cf1301"),   # push "TargetNearestEnemy"; mov ecx,0x113cff0
        0x9B0C38: bytes.fromhex("8b425cffd068803a14018bc8e857141600"),  # uiSkill_NormalAttack
        0xCC954E: bytes.fromhex("578d4c2468"),             # pushstring: push edi; lea ecx,[esp+0x68]
        0xCC960C: bytes.fromhex("e87f3cfdff"),             # pushstring: call 0xc9d290
    },
}

# o trecho de envio do "abrir corpo" tambem tem de bater (push evento; push 0)
for _p in (NIMBUS, OFICIAL, OFICIAL_2026, OFICIAL_6403):
    _p["assinaturas"][_p["ver_envio"]] = bytes([0x68]) + struct.pack("<I", _p["ver_evt"]) + bytes([0x6A, 0x00])

ABRIR = (b'<Widget Location="-1,-1,1,1" Name="wtWBotAbrir"><Scripts>'
         b'<OnLoad>if WBOT_Alternar then WBOT_Alternar() end</OnLoad></Scripts></Widget>')


class Asm:
    def __init__(self, base):
        self.base, self.b, self.lbl, self.fix = base, bytearray(), {}, []

    def __call__(self, hexstr, *imm32):
        self.b += bytes.fromhex(hexstr)
        for v in imm32:
            self.b += struct.pack("<I", v & 0xFFFFFFFF)

    def here(self):
        return self.base + len(self.b)

    def label(self, name):
        # v2.62: rotulo repetido = erro (o "c_orig" do montar_convite sobrescrevia o do montar_chat: desde a v2.49 a
        # mensagem normal do chat pulava para o tratador do convite de time)
        if name in self.lbl:
            raise ValueError(f"duplicate label: {name}")
        self.lbl[name] = len(self.b)

    def j8(self, op, name):
        self.b += bytes([op, 0])
        self.fix.append((len(self.b) - 1, name, 1))

    def j32(self, op, name):
        """jcc perto (0F 8x) a partir do opcode curto (7x)."""
        self.b += bytes([0x0F, op + 0x10]) + bytes(4)
        self.fix.append((len(self.b) - 4, name, 4))

    def call(self, alvo):
        self.b.append(0xE8)
        self.b += struct.pack("<i", alvo - (self.base + len(self.b) + 4))

    def jmp(self, alvo):
        self.b.append(0xE9)
        self.b += struct.pack("<i", alvo - (self.base + len(self.b) + 4))

    def bytes(self):
        for pos, name, n in self.fix:
            d = self.lbl[name] - (pos + n)
            if n == 4:
                struct.pack_into("<i", self.b, pos, d)
                continue
            if not -128 <= d < 128:
                raise ValueError(f"jump too far: {name}")
            self.b[pos] = d & 0xFF
        return bytes(self.b)


def montar_npc(a, p):
    """v2.214 (Nimbus): as duas funcoes Lua que o client oficial tem e o Nimbus nao, com o mesmo nome:
    uiUserHelpFindNpcObjectIdListByTableId(tipo) = id do NPC/monstro desse tipo mais perto (nada = nao ha a vista) e
    uiUserHelpInteractiveByClassId(tipo) = o pacote do clique (EV_C2S_Interactive) nele. Registradas pelo "WBOTT"."""
    # acha: eax = tipo -> eax = id do objeto mais perto (0 = nenhum)
    acha = a.here()
    a("53565755")                    # push ebx; push esi; push edi; push ebp
    a("68", 0x7F7FFFFF)              # push FLT_MAX  (menor distancia ao quadrado = [esp])
    a("8bd8")                        # mov ebx,eax
    a("33ed")                        # xor ebp,ebp
    a("a1", p["cena_obj"])           # mov eax,[cena]
    a("85c0")
    a.j32(0x74, "n_fim")
    a("8bb8", 0x160)                 # mov edi,[eax+0x160]  (sentinela da std::list)
    a("85ff")
    a.j32(0x74, "n_fim")
    a("8b37")                        # mov esi,[edi]
    a.label("n_laco")
    a("3bf7")                        # cmp esi,edi
    a.j32(0x74, "n_fim")
    a("85f6")
    a.j32(0x74, "n_fim")
    a("8b560c")                      # mov edx,[esi+0xc]
    a("85d2")
    a.j8(0x74, "n_prox")
    a("395a10")                      # cmp [edx+0x10],ebx  (tipo)
    a.j8(0x75, "n_prox")
    a("f6420c02")                    # test byte ptr [edx+0xc],2  (saindo da cena)
    a.j8(0x75, "n_prox")
    a("f6420b40")                    # test byte ptr [edx+0xb],0x40  (id de jogador)
    a.j8(0x75, "n_prox")
    a("52")                          # push edx
    a("68", p["criatura"])
    a("8bca")                        # mov ecx,edx
    a.call(p["eh_do_tipo"])          # ret 4
    a("5a")                          # pop edx
    a("85c0")
    a.j8(0x74, "n_prox")
    a("8b0d", p["eu_obj"])           # mov ecx,[eu]
    a("85c9")
    a.j8(0x74, "n_prox")
    a("f30f1082", 0x790)             # movss xmm0,[edx+0x790]
    a("f30f5c81", 0x790)             # subss xmm0,[ecx+0x790]
    a("f30f59c0")                    # mulss xmm0,xmm0
    a("f30f108a", 0x794)             # movss xmm1,[edx+0x794]
    a("f30f5c89", 0x794)             # subss xmm1,[ecx+0x794]
    a("f30f59c9")                    # mulss xmm1,xmm1
    a("f30f58c1")                    # addss xmm0,xmm1
    a("0f2f0424")                    # comiss xmm0,[esp]
    a.j8(0x73, "n_prox")             # jae
    a("f30f110424")                  # movss [esp],xmm0
    a("8b6a08")                      # mov ebp,[edx+8]
    a.label("n_prox")
    a("8b36")                        # mov esi,[esi]
    a.b += b"\xE9" + bytes(4)       # jmp n_laco (perto)
    a.fix.append((len(a.b) - 4, "n_laco", 4))
    a.label("n_fim")
    a("8bc5")                        # mov eax,ebp
    a("83c404")                      # add esp,4
    a("5d5f5e5bc3")                  # pop ebp; pop edi; pop esi; pop ebx; ret

    # arg: [esp+8] = L -> eax = 1o argumento (numero) ou 0
    arg = a.here()
    a("8b442408")                    # mov eax,[esp+8]
    a("8b480c")                      # mov ecx,[eax+0xc]  (base)
    a("3b4808")                      # cmp ecx,[eax+8]    (topo)
    a.j8(0x73, "n_semarg")
    a("833903")                      # cmp dword ptr [ecx],3  (numero)
    a.j8(0x75, "n_semarg")
    a("f20f2c4108")                  # cvttsd2si eax,[ecx+8]
    a("c3")
    a.label("n_semarg")
    a("33c0c3")

    lista = a.here()                 # int f(lua_State *L)
    a.call(arg)
    a("85c0")
    a.j8(0x74, "n_l0")
    a.call(acha)
    a("85c0")
    a.j8(0x74, "n_l0")
    a("50")                          # push eax
    a("ff742408")                    # push dword ptr [esp+8]  (L)
    a.call(p["lua_inteiro"])
    a("83c408")
    a("b8", 1)                       # 1 resultado
    a("c3")
    a.label("n_l0")
    a("33c0c3")

    fala = a.here()
    a.call(arg)
    a("85c0")
    a.j8(0x74, "n_f0")
    a.call(acha)
    a("85c0")
    a.j8(0x74, "n_f0")
    a("83ec08")                      # EvParam {'d', id}, como o WBOTI
    a("c6042464")
    a("89442404")
    a("68", p["inter_evt"])
    a("6a00")
    a.call(p["rede"])
    a("8bc8")
    a.call(p["envia"])               # ret 0x10
    a.label("n_f0")
    a("33c0c3")

    nomes = []
    for n in (b"uiUserHelpFindNpcObjectIdListByTableId", b"uiUserHelpInteractiveByClassId"):
        nomes.append(a.here())
        a.b += n + b"\0"

    # "WBOTT": no uiSendTestEvent esi = lua_State e edi = o endereco da propria funcao (chamador 0x76CEB0); so
    # registra se os dois baterem (byte +4 do lua_State = 8, LUA_TTHREAD)
    a.label("n_registra")
    a("81ff", p["teste"])            # cmp edi,teste
    a.j8(0x75, "n_r0")
    a("807e0408")                    # cmp byte ptr [esi+4],8
    a.j8(0x75, "n_r0")
    for nome, fn in zip(nomes, (lista, fala)):
        a("68", nome)
        a("56")
        a.call(p["lua_texto"])
        a("6a00")
        a("68", fn)
        a("56")
        a.call(p["lua_fecho"])
        a("68", 0xFFFFD8EF)          # LUA_GLOBALSINDEX
        a("56")
        a.call(p["lua_poe"])
        a("83c41c")
    a.label("n_r0")
    a("33c0c3")


def montar_tab(a, p, diag=None, xml_addr=None):
    """uiSendTestEvent("TargetNe...") -> evento do TAB; outro texto segue o original.
    Com diag: uiSendTestEvent("WBOTx") soma 1 em diag[x-'A'] e "WBOTE<texto>" copia o texto para diag+0x10
    (o Lua avisa em que etapa esta, sem log)."""
    ini = a.here()
    a("8b442404")                    # mov eax,[esp+4]  (texto)
    a("85c0")                        # test eax,eax
    a.j32(0x74, "t_orig")
    if diag:
        a("8138", 0x544F4257)        # cmp dword ptr [eax],"WBOT"
        a.j32(0x75, "t_tab")
        a("0fb64804")                # movzx ecx,byte ptr [eax+4]
        if p.get("cena_obj"):
            a("80f954")              # cmp cl,'T'   v2.214 (montar_npc)
            a.j32(0x74, "n_registra")
        # v1.70 "WBOTI<id>": EV_C2S_Interactive {'d', id} = o mesmo que o clique do mouse num NPC/objeto (pegar
        # objeto de quest; o uiUserHelpInteractiveByClassId derrubava a conexao com objetos)
        if p.get("cam"):
            # v2.46 "WBOTW": liga/desliga a camera livre (FreeXXX do CCamera)
            a("80f957")              # cmp cl,'W'
            a.j8(0x75, "t_naow")
            a("a1", p["cam"])        # mov eax,[cam]
            a("85c0")                # test eax,eax
            a.j8(0x74, "t_w_fim")
            # v2.50 "WBOTW1"/"WBOTW0" = liga/desliga; "WBOTW" sozinho = troca
            a("8b542404")            # mov edx,[esp+4]
            a("0fb65205")            # movzx edx,byte ptr [edx+5]
            a("83ea30")              # sub edx,'0'
            a("83fa01")              # cmp edx,1
            a.j8(0x77, "t_w_troca")
            a("895048")              # mov [eax+0x48],edx
            a("33c0c3")              # xor eax,eax; ret
            a.label("t_w_troca")
            a("83704801")            # xor dword ptr [eax+0x48],1
            a.label("t_w_fim")
            a("33c0c3")              # xor eax,eax; ret
            a.label("t_naow")
        if p.get("sair_evt"):
            # v2.49 "WBOTL": sai do time (c2s_team_leave, sem argumentos), como o "Leave" do menu
            a("80f94c")              # cmp cl,'L'
            a.j8(0x75, "t_naol")
            if p.get("time_rede"):
                # v2.62: o menu "Leave the team" manda pelo canal do sistema de time ([obj+0x2fc] = o singleton
                # [time_rede]), nao pelo canal global do loot (rede): por ele o servidor ignorava o pedido
                a("8b0d", p["time_rede"])   # mov ecx,[time_rede]
                a("85c9")                # test ecx,ecx
                a.j8(0x74, "t_l_fim")
            a("68", p["sair_evt"])   # push evento
            a("6a00")                # push 0
            if not p.get("time_rede"):
                a.call(p["rede"])
                a("8bc8")            # mov ecx,eax
            a.call(p["envia0"])      # ret 8
            a.label("t_l_fim")
            a("33c0c3")              # xor eax,eax; ret
            a.label("t_naol")
            if p.get("time_rede") and p.get("attrib_evt"):
                # v2.66 "WBOTF<n>": Pick Mode do time (n: 1 Free, 2 Dice, 3 Teamlead) = c2s_team_set_attrib(1, n), como o
                # menu do retrato (0x8BDA00 no Nimbus): dois EvParam 'i' pelo canal do sistema de time
                a("80f946")          # cmp cl,'F'
                a.j8(0x75, "t_naof")
                a("0fb65005")        # movzx edx,byte ptr [eax+5]
                a("83ea30")          # sub edx,'0'
                a("8b0d", p["time_rede"])   # mov ecx,[time_rede]
                a("85c9")            # test ecx,ecx
                a.j8(0x74, "t_f_fim")
                a("52")              # push edx      (valor)
                a("6a69")            # push 'i'
                a("6a01")            # push 1        (atributo: Pick Mode)
                a("6a69")            # push 'i'
                a("68", p["attrib_evt"])
                a("6a00")            # push 0
                a.call(p["envia2"])  # ret 0x18: tira tudo (0, evento e os dois EvParam). v2.225: havia um "add esp,0x10"
                #                      a mais aqui, copiado do original (la ele tira os locais do sub esp,0x10): a pilha
                #                      ficava errada e o client fechava na hora (Char30, 22/12 17:16:06, "pick mode Free")
                a.label("t_f_fim")
                a("33c0c3")          # xor eax,eax; ret
                a.label("t_naof")
            if p.get("capitao_evt") and p.get("time_rede"):
                # v2.191/2.225 "WBOTZ<id>": passa a lideranca do time a esse personagem (c2s_team_elevate_captain
                # {'I', ptr}, como o menu do retrato); id de 64 bits em decimal, guardado em diag+0xF8
                a("80f95a")              # cmp cl,'Z'
                a.j32(0x75, "t_naoz")
                a("565753")              # push esi; push edi; push ebx
                a("8d7005")              # lea esi,[eax+5]
                a("33ff33db")            # xor edi,edi; xor ebx,ebx
                a.label("t_znum")
                a("0fb60e83e93083f909")  # movzx ecx,[esi]; sub ecx,'0'; cmp ecx,9
                a.j8(0x77, "t_zfim")
                a("b80a000000")          # mov eax,10
                a("f7e7")                # mul edi
                a("6bdb0a")              # imul ebx,ebx,10
                a("03da03c183d300")      # add ebx,edx; add eax,ecx; adc ebx,0
                a("8bf846")              # mov edi,eax; inc esi
                a.j8(0xEB, "t_znum")
                a.label("t_zfim")
                a("893d", diag + 0xF8)   # mov [diag+f8],edi
                a("891d", diag + 0xFC)   # mov [diag+fc],ebx
                a("5b5f5e")              # pop ebx; pop edi; pop esi
                a("8b0d", p["time_rede"])   # mov ecx,[time_rede]
                a("85c9")                # test ecx,ecx
                a.j8(0x74, "t_z_fim")
                a("68", diag + 0xF8)     # push &id
                a("6a49")                # push 'I'
                a("68", p["capitao_evt"])
                a("6a00")
                a.call(p["envia"])       # ret 0x10: tira os quatro
                a.label("t_z_fim")
                a("33c0c3")              # xor eax,eax; ret
                a.label("t_naoz")
            # v2.49 "WBOTY<id>": arma o aceite do convite de time desse personagem (id de 64 bits em decimal; vazio/0
            # desarma). So o convite desse id e aceito, uma vez (montar_convite)
            a("80f959")              # cmp cl,'Y'
            a.j8(0x75, "t_naoy")
            # v2.205 "WBOTYA": aceita o PROXIMO convite de qualquer um, uma vez (app do Hell Print esperando o
            # convite do Damage; ela confere o capitao depois e sai se nao for ele). Outro WBOTY desarma o "qualquer".
            a("807805"); a("41")     # cmp byte ptr [eax+5],'A'
            a.j8(0x75, "t_ynaoa")
            a("c705", diag + 0xE8); a("01000000")   # mov dword [diag+e8],1
            a("33c0c3")              # xor eax,eax; ret
            a.label("t_ynaoa")
            a("c705", diag + 0xE8); a("00000000")   # mov dword [diag+e8],0
            a("565753")              # push esi; push edi; push ebx
            a("8d7005")              # lea esi,[eax+5]
            a("33ff33db")            # xor edi,edi; xor ebx,ebx
            a.label("t_ynum")
            a("0fb60e83e93083f909")  # movzx ecx,[esi]; sub ecx,'0'; cmp ecx,9
            a.j8(0x77, "t_yfim")
            a("b80a000000")          # mov eax,10
            a("f7e7")                # mul edi
            a("6bdb0a")              # imul ebx,ebx,10
            a("03da03c183d300")      # add ebx,edx; add eax,ecx; adc ebx,0
            a("8bf846")              # mov edi,eax; inc esi
            a.j8(0xEB, "t_ynum")
            a.label("t_yfim")
            a("893d", diag + 0xE0)   # mov [diag+e0],edi
            a("891d", diag + 0xE4)   # mov [diag+e4],ebx
            a("5b5f5e33c0c3")        # pop ebx; pop edi; pop esi; xor eax,eax; ret
            a.label("t_naoy")
        if xml_addr:
            # v2.55 "WBOTR": recarrega a janela e o Lua (o "-wbotr" sem o desvio do chat; mesma carga do -wbot)
            a("80f952")              # cmp cl,'R'
            a.j8(0x75, "t_naor")
            a("68", xml_addr)        # push xml do WBOT
            a.b += b"\xE9" + bytes(4)   # jmp c_carrega_i (montar_chat)
            a.fix.append((len(a.b) - 4, "c_carrega_i", 4))
            a.label("t_naor")
        if p.get("login"):
            # v3.6 "WBOTH": carrega a tela de times de novo (botao "Update panel"); a rotina fica no bloco do login
            a("80f948")              # cmp cl,'H'
            a.j8(0x75, "t_naoh")
            a("8b0d", diag + 0x1CC)  # mov ecx,[diag+0x1cc]
            a("85c9")
            a.j8(0x74, "t_h_fim")
            a("ffe1")                # jmp ecx
            a.label("t_h_fim")
            a("33c0c3")
            a.label("t_naoh")
        if p.get("revive"):
            # v2.156 "WBOTU": aceita o reviver da Fay (o mesmo que o "Yes" da caixa); sem pedido o servidor ignora
            a("80f955")              # cmp cl,'U'
            a.j8(0x75, "t_naou")
            a("6a006a00")            # push 0; push 0
            a.call(p["revive"])      # ret 8 (nao usa ecx)
            a("33c0c3")              # xor eax,eax; ret
            a.label("t_naou")
        if p.get("msg_fecha"):
            # v2.162 "WBOTX": fecha as caixas de mensagem abertas ("Login server is busy", "Connection interrupted")
            a("80f958")              # cmp cl,'X'
            a.j8(0x75, "t_naox")
            a("b9", p["ui_msgs"])    # mov ecx,ui_msgs
            a.call(p["msg_fecha"])   # thiscall, sem argumentos
            a("33c0c3")              # xor eax,eax; ret
            a.label("t_naox")
        if p.get("fila"):
            # v2.77 "WBOTQ": a janelinha da fila esta viva (o gancho nao carrega outra)
            a("80f951")              # cmp cl,'Q'
            a.j8(0x75, "t_naoq")
            a("8b0d", 0x7FFE0320)    # mov ecx,[KUSER_SHARED_DATA.TickCount]
            a("890d", diag + 0xF0)
            a("33c0c3")              # xor eax,eax; ret
            a.label("t_naoq")
        a("80f949")                  # cmp cl,'I'
        a.j8(0x75, "t_naoi")
        a("56")                      # push esi
        a("8d7005")                  # lea esi,[eax+5]
        a("33d2")                    # xor edx,edx
        a.label("t_inum")
        a("0fb60e")                  # movzx ecx,byte ptr [esi]
        a("83e930")                  # sub ecx,'0'
        a("83f909")                  # cmp ecx,9
        a.j8(0x77, "t_inumfim")
        a("6bd20a")                  # imul edx,edx,10
        a("03d1")                    # add edx,ecx
        a("46")                      # inc esi
        a.j8(0xEB, "t_inum")
        a.label("t_inumfim")
        a("5e")                      # pop esi
        a("85d2")                    # test edx,edx
        a.j8(0x74, "t_i_fim")
        a("83ec08")                  # sub esp,8
        a("c6042464")                # mov byte ptr [esp],'d'
        a("89542404")                # mov [esp+4],edx
        a("68", p["inter_evt"])      # push EV_C2S_Interactive
        a("6a00")                    # push 0
        a.call(p["rede"])
        a("8bc8")                    # mov ecx,eax
        a.call(p["envia"])           # ret 0x10
        a.label("t_i_fim")
        a("33c0c3")                  # xor eax,eax; ret
        a.label("t_naoi")
        a("80f956")                  # cmp cl,'V'   "WBOTV<id>": abre o corpo <id> (pede o loot)
        a.j8(0x75, "t_naov")
        a("56")                      # push esi
        a("8d7005")                  # lea esi,[eax+5]
        a("33d2")                    # xor edx,edx
        a.label("t_num")
        a("0fb60e")                  # movzx ecx,byte ptr [esi]
        a("83e930")                  # sub ecx,'0'
        a("83f909")                  # cmp ecx,9
        a.j8(0x77, "t_numfim")
        a("6bd20a")                  # imul edx,edx,10
        a("03d1")                    # add edx,ecx
        a("46")                      # inc esi
        a.j8(0xEB, "t_num")
        a.label("t_numfim")
        a("5e")                      # pop esi
        a("85d2")                    # test edx,edx
        a.j8(0x74, "t_v_fim")
        # o mesmo envio do clique no corpo (tratador do CEV_VidwDropItem): EV_C2S_ViewDropItem com {'d', id}
        a("83ec08")                  # sub esp,8
        a("c6042464")                # mov byte ptr [esp],'d'
        a("89542404")                # mov [esp+4],edx
        a("68", p["ver_evt"])        # push evento
        a("6a00")                    # push 0
        a.call(p["rede"])            # canal de rede (sem argumentos)
        a("8bc8")                    # mov ecx,eax
        a.call(p["envia"])           # ret 0x10
        a.label("t_v_fim")
        a("33c0c3")                  # xor eax,eax; ret
        a.label("t_naov")
        if p.get("jogo_lost"):
            # v2.185 "WBOTG": Re-Login (rotina do bloco do jogo, endereco em diag+0x1E4; 0 = sem o recurso)
            a("80f947")              # cmp cl,'G'
            a.j8(0x75, "t_naog")
            a("a1", diag + 0x1E4)    # mov eax,[diag+0x1E4]
            a("85c0")
            a.j8(0x74, "t_g_nada")
            a("ffe0")                # jmp eax
            a.label("t_g_nada")
            a("33c0c3")
            a.label("t_naog")
        if p.get("lua_chama"):
            # v2.180 "WBOTJ<f>": entrega a senha que o WBOT.bat pos em diag+0x130 ao script de protecao do login e, com
            # f = '1', aperta o OK (montar_senha, no bloco do login; endereco em diag+0x1B0, 0 = sem o recurso)
            a("80f94a")              # cmp cl,'J'
            a.j8(0x75, "t_naoj")
            a("a1", diag + 0x1B0)    # mov eax,[diag+0x1B0]
            a("85c0")                # test eax,eax
            a.j8(0x74, "t_j_nada")
            a("ffe0")                # jmp eax  ([esp+4] = texto, o retorno e o do uiSendTestEvent)
            a.label("t_j_nada")
            a("33c0c3")              # xor eax,eax; ret
            a.label("t_naoj")
        a("80f945")                  # cmp cl,'E'
        a.j8(0x75, "t_conta")
        a("56")                      # push esi
        a("57")                      # push edi
        a("8d7005")                  # lea esi,[eax+5]
        a("bf", diag + 0x10)         # mov edi,diag+0x10
        a("b9", 0xBF)                # mov ecx,0xbf
        a.label("t_copia")
        a("ac")                      # lodsb
        a("aa")                      # stosb
        a("84c0")                    # test al,al
        a.j8(0x74, "t_copiou")
        a("49")                      # dec ecx
        a.j8(0x75, "t_copia")
        a.label("t_copiou")
        a("5f")                      # pop edi
        a("5e")                      # pop esi
        a("33c0c3")                  # xor eax,eax; ret
        a.label("t_conta")
        a("83e941")                  # sub ecx,'A'
        a("83f90f")                  # cmp ecx,0xf
        a.j8(0x77, "t_volta")
        a("fe81", diag)              # inc byte ptr [ecx+diag]
        a.label("t_volta")
        a("33c0c3")                  # xor eax,eax; ret
        a.label("t_tab")
    a("8138", 0x67726154)            # cmp dword ptr [eax],"Targ"
    a.j8(0x75, "t_orig")
    a("817804", 0x654E7465)          # cmp dword ptr [eax+4],"etNe"
    a.j8(0x75, "t_orig")
    a("83ec08")                      # sub esp,8  (EvParam)
    a("c6042469")                    # mov byte ptr [esp],'i'
    a("c7442404", 1)                 # mov dword ptr [esp+4],1
    a.call(p["gestor"])
    a("8b10")                        # mov edx,[eax]
    a("8bc8")                        # mov ecx,eax
    a("ff52" + f"{p['vt']:02x}")     # call [edx+vt]
    a("68", p["tab"])                # push evento
    a("8bc8")                        # mov ecx,eax
    a.call(p["dispara"])             # ret 0xc: tira o evento e o EvParam
    a("33c0c3")                      # xor eax,eax; ret
    a.label("t_orig")
    a(UI_TESTE_ORIG.hex())
    a.jmp(p["teste"] + len(UI_TESTE_ORIG))
    if diag and p.get("cena_obj"):
        montar_npc(a, p)             # v2.214 (depois do montar_tab: o inicio do cave tem de ser o ini)
    return ini


def montar_convite(a, p, diag):
    """v2.49: tratador do s2c_team_by_invite (thiscall: [esp+4] = ponteiro do id de 64 bits, [esp+8] = nome; ret 8). Com o
    aceite armado para ESSE id (WBOTY) manda c2s_team_agree_invite {'I', ponteiro} e nao abre a caixa; senao, original."""
    def longe(op):                   # je/jne de 32 bits: o "original" ficou a mais de 127 bytes
        a.b += bytes([0x0F, op]) + bytes(4)
        a.fix.append((len(a.b) - 4, "v_orig", 4))
    ini = a.here()
    a("8b442404")                    # mov eax,[esp+4]
    a("85c0")                        # test eax,eax
    longe(0x84)
    a("833d", diag + 0xE8); a("00")  # v2.205: cmp dword [diag+e8],0  (WBOTYA = qualquer convite, uma vez)
    a.j8(0x75, "v_aceita")
    a("8b15", diag + 0xE0)           # mov edx,[diag+e0]
    a("0b15", diag + 0xE4)           # or edx,[diag+e4]
    longe(0x84)
    a("8b10")                        # mov edx,[eax]
    a("3b15", diag + 0xE0)           # cmp edx,[diag+e0]
    longe(0x85)
    a("8b5004")                      # mov edx,[eax+4]
    a("3b15", diag + 0xE4)           # cmp edx,[diag+e4]
    longe(0x85)
    a.label("v_aceita")
    if p.get("time_rede"):
        a("833d", p["time_rede"]); a("00")   # cmp dword ptr [time_rede],0
        if p.get("time_cria"):
            # v2.289 (29/12: Char40 e Char26 convidando por horas): [time_rede] so e preenchido no primeiro
            # s2c_update_team, isto e, depois de o client ja ter estado num time. Client recem-aberto = 0 = o convite
            # caia na caixa do jogo, e o convite sem resposta barrava os seguintes. Cria do mesmo jeito que o jogo.
            nome, f_sis, f_acha = p["time_cria"]
            a.j8(0x75, "v_tem")
            a("51")                  # push ecx (o "original" precisa dele)
            a("68", nome)            # push "team"
            a.call(f_sis)
            a("8bc8")                # mov ecx,eax
            a.call(f_acha)           # ret 4
            a("59")                  # pop ecx
            a("a3", p["time_rede"])
            a("85c0")                # test eax,eax
            longe(0x84)
            a.label("v_tem")
            a("8b442404")            # mov eax,[esp+4]
        else:
            longe(0x84)
    a("33d2")                        # xor edx,edx
    a("8915", diag + 0xE0)           # desarma
    a("8915", diag + 0xE4)
    a("8915", diag + 0xE8)           # v2.205: desarma o "qualquer"
    a("83ec08")                      # sub esp,8  (EvParam)
    a("c6042449")                    # mov byte ptr [esp],'I'
    a("89442404")                    # mov [esp+4],eax
    a("68", p["aceita_evt"])
    a("6a00")
    if p.get("time_rede"):
        a("8b0d", p["time_rede"])    # v2.62: canal do sistema de time
    else:
        a.call(p["rede"])
        a("8bc8")
    a.call(p["envia"])               # ret 0x10
    a("c20800")                      # ret 8
    a.label("v_orig")
    a(p["convite_orig"].hex())
    a.jmp(p["convite"] + len(p["convite_orig"]))
    return ini


FILA_PARADA = 192     # ~3 s em tiques de 15,6 ms sem o WBOTQ = a janelinha nao existe (mais)
FILA_VEZES = 30


def montar_fila(a, p, diag, xml1, xml2):
    """v2.77: tratador do numero da fila (thiscall, [esp+4] = numero ou 0). Antes do original, se a janelinha nao esta
    viva, carrega o xml1 dentro da caixa da fila (que e modal) e o xml2 na camada. Depois segue o original."""
    ini = a.here()
    a("8b442404")                    # v3.0: mov eax,[esp+4]
    a("a3", diag + 0x1F8)            # numero na fila para o painel de times (0 = fora dela)
    a("837c240400")                  # cmp dword ptr [esp+4],0
    a.j8(0x74, "f_orig")
    a("a1", 0x7FFE0320)
    a("2b05", diag + 0xF0)           # sub eax,[ultimo WBOTQ]
    a("3d", FILA_PARADA)
    a.j8(0x72, "f_orig")             # jb
    a("833d", diag + 0xF4); a("%02x" % FILA_VEZES)
    a.j8(0x73, "f_orig")             # jae
    a("8b81", 0xE4)                  # mov eax,[ecx+0xe4]
    a("85c0")
    a.j8(0x74, "f_orig")
    a("60")                          # pushad
    a("8b0d", 0x7FFE0320)
    a("890d", diag + 0xF0)
    a("ff05", diag + 0xF4)
    a("50")                          # push pai
    a("68", xml1)
    a.b += b"\xE8" + bytes(4); a.fix.append((len(a.b) - 4, "f_carrega", 4))
    a("6a00")                        # sem pai = camada atual
    a("68", xml2)
    a.b += b"\xE8" + bytes(4); a.fix.append((len(a.b) - 4, "f_carrega", 4))
    a("61")                          # popad
    a.label("f_orig")
    a(p["fila_orig"].hex())
    a.jmp(p["fila"] + len(p["fila_orig"]))
    emitir_carrega(a, p, "f_")
    return ini


def emitir_carrega(a, p, pre):
    """stdcall carrega(xml, pai): le o xml e cria o widget dentro do pai (0 = camada atual). Rotulo pre + "carrega"."""
    a.label(pre + "carrega")
    a("558bec")
    a("81ec", 0x200)
    a("53")                          # push ebx (a flag fica guardada na pilha)
    a("8d8d", -0x200)
    a.call(p["doc_ctor"])
    a("6a006a00")
    a("ff35", p["cp"])
    a("ff7508")                      # xml
    a("8d8d", -0x200)
    a.call(p["doc_parse"])           # ret 0x10
    a("84c0")
    a.j8(0x74, pre + "fim")
    a("8b85", -0x200 + 0x40)         # raiz
    a("85c0")
    a.j8(0x74, pre + "fim")
    a("8a1d", p["mesmo_nome"])
    a("c605", p["mesmo_nome"]); a("01")
    a("8b0d", p["ui_mgr"])
    a("8b550c")                      # mov edx,[ebp+0xc]  (pai)
    a("85d2")
    a.j8(0x74, pre + "camada")
    a("6a005052")                    # push 0; push raiz; push pai
    a("6a00")
    a.call(p["ui_filho"])            # ret 0x10
    a.j8(0xEB, pre + "carregou")
    a.label(pre + "camada")
    a("6a0050")
    a.call(p["ui_carrega"])          # ret 8
    a.label(pre + "carregou")
    a("881d", p["mesmo_nome"])
    a.label(pre + "fim")
    a("8d8d", -0x200)
    a.call(p["doc_dtor"])
    a("5b8be55d")                    # pop ebx; mov esp,ebp; pop ebp
    a("c20800")                      # ret 8


def xml_fila(pasta):
    base = os.path.join(pasta_dos_arquivos(pasta), "ui")
    r = []
    for n in ("frm_wbot_fila1.xml", "frm_wbot_fila2.xml"):
        try:
            r.append(open(os.path.join(base, n), "rb").read())
        except OSError:
            return None
    lua = os.path.join(base, "frm_wbot_fila.lua")
    if not os.path.isfile(lua):
        return None
    lua = caminho_curto(lua).replace(os.sep, "/")
    d = lua[:lua.rindex("/") + 1]
    return [x.replace(b"@DIR@", d.encode()).replace(b"@LUA@", lua.encode()).strip() + b"\0" for x in r]


def com_fila(h, p):
    """Perfil com a fila so se o tratador (original ou ja desviado por nos) e o carregador sao os esperados."""
    if "fila" in p:
        b = ler(h, p["fila"], len(p["fila_orig"]))
        u = ler(h, p["ui_filho"], len(p["ui_filho_orig"]))
        if u == p["ui_filho_orig"] and b and (b == p["fila_orig"] or (b[:1] == b"\xE9" and b[5:] == b"\x90\x90")):
            return p
    return {k: v for k, v in p.items() if k != "fila"}


def por_fila(h, p, diag):
    """Monta o gancho da fila num bloco proprio e o liga. Falhou = o resto do WBOT continua igual."""
    if not p.get("fila"):
        return False
    xs = xml_fila(pasta_do_client(h) or "")
    if not xs:
        return False
    cave = k32.VirtualAllocEx(h, None, 0x400 + len(xs[0]) + len(xs[1]), 0x3000, 0x40)
    if not cave:
        return False
    a = Asm(cave)
    x1, x2 = cave + 0x400, cave + 0x400 + len(xs[0])
    ini = montar_fila(a, p, diag, x1, x2)
    cod = a.bytes()
    return (len(cod) <= 0x400 and escrever(h, cave, cod) and escrever(h, x1, xs[0] + xs[1])
            and escrever(h, p["fila"], desvio(p["fila"], ini, len(p["fila_orig"]))))


# ===== v2.144: lista das contas ja logadas na tela de login (so client oficial 6403) =====
# A tela de login do oficial e nativa (lay_login.dat criptografado, quase sem Lua). Gancho na entrada da tela
# (UiLayerLogin, p["login"]): na 1a vez para cada layLogin carrega frm_wbot_contas.xml dentro dele; o Lua
# (frm_wbot_contas.lua) mostra as contas ao lado do quadro de login e, no clique, poe o nome no Account (a senha fica
# com o jogador). A lista vem das pastas misc/account/<conta> que o proprio jogo cria ao logar: este programa grava
# ui/wbot_contas.txt (a mais recente primeiro).
def xml_contas(pasta):
    base = os.path.join(pasta_dos_arquivos(pasta), "ui")
    lua = os.path.join(base, "frm_wbot_contas.lua")
    try:
        x = open(os.path.join(base, "frm_wbot_contas.xml"), "rb").read()
    except OSError:
        return None
    if not os.path.isfile(lua):
        return None
    lua = caminho_curto(lua).replace(os.sep, "/")
    d = lua[:lua.rindex("/") + 1]
    x = re.sub(rb"<!--.*?-->", b"", x, flags=re.S)
    # v3.29: @VER@ muda a cada patch: se o jogo trocar o OnUpdate ao reaplicar o XML ("Update panel"), o Lua novo roda
    x = x.replace(b"@VER@", str(int(time.time())).encode())
    return x.replace(b"@DIR@", d.encode()).replace(b"@LUA@", lua.encode()).strip() + b"\0"


def montar_login(a, p, diag, xml):
    """Entrada da tela de login (thiscall, ecx = UiLayerLogin). Na 1a vez para cada layLogin ([ecx+0xbc]) carrega o
    xml dentro dele (diag+0x100 = ultimo layLogin com a lista). Depois segue o original."""
    ini = a.here()
    a("890d", diag + 0x104)          # v2.147: mov [diag+0x104],ecx  (UiLayerLogin, para o "WBOTG")
    a("8b81", 0xBC)                  # mov eax,[ecx+0xbc]
    a("85c0")
    a.j8(0x74, "l_orig")
    a("3b05", diag + 0x100)          # cmp eax,[diag+0x100]
    a.j8(0x74, "l_orig")
    a("60")                          # pushad
    a("a3", diag + 0x100)
    a("50")                          # push pai (layLogin)
    a("68", xml)
    a.b += b"\xE8" + bytes(4); a.fix.append((len(a.b) - 4, "l_carrega", 4))
    a("61")                          # popad
    a.label("l_orig")
    a(p["login_orig"].hex())
    a.jmp(p["login"] + len(p["login_orig"]))
    # v3.6: de novo no mesmo layLogin (chamada pelo "WBOTH"); a copia velha se esconde sozinha (wcGer do xml)
    a.novo = a.here()
    a("60")
    a("a1", diag + 0x100)            # mov eax,[diag+0x100]
    a("85c0")
    a.j8(0x74, "l_nada")
    a("50")
    a("68", xml)
    a.b += b"\xE8" + bytes(4); a.fix.append((len(a.b) - 4, "l_carrega", 4))
    a.label("l_nada")
    a("6133c0c3")                    # popad; xor eax,eax; ret
    emitir_carrega(a, p, "l_")
    return ini


# ===== v2.180: senha entregue por dentro do client (ver wbot_login.py: por que a senha digitada saia errada) =====
SENHA_NOMES = (b"d1\0", b"OnKC\0", b"ii:\0", b"iiii:\0")     # funcoes do script de protecao e formatos do 0x4568A0
SENHA_LIMPA_FALSAS = 24      # d1(2,0): a fila de letras falsas tem no maximo 6
SENHA_LIMPA_COPIA = 80       # d1(1,0): a copia escondida da senha (o campo aceita ate 31 letras)


def montar_senha(a, p, diag, dados):
    """Rotina do "WBOTJ<f>" (chamada pelo desvio do uiSendTestEvent com [esp+4] = texto). dados = endereco dos nomes
    (SENHA_NOMES, nessa ordem, a partir de dados). Ver o roteiro em wbot_login.py."""
    d1, kc = dados, dados + 3
    f2, f4 = kc + 5, kc + 9
    sen = diag + 0x130
    ini = a.here()
    a("60")                              # pushad  ([esp+0x24] = texto)
    a("ff05", diag + 0x1B8)              # inc dword [diag+0x1B8]  (chamadas)
    a("c705", diag + 0x1B4, 1)           # status 1 = nada esperando
    a("803d", sen); a("00")              # cmp byte [senha],0
    a.j32(0x74, "s_fim")
    a("c705", diag + 0x1B4, 2)           # status 2 = sem a tela de login
    a("a1", p["telas"])                  # mov eax,[gerente de telas]
    a("85c0")
    a.j32(0x74, "s_apaga")
    a("8b58" + "%02x" % p["tela_login"]) # mov ebx,[eax+0x10]  (UiLayerLogin)
    a("85db")
    a.j32(0x74, "s_apaga")
    a("813b", p["login_vt"])             # cmp dword [ebx],vtable
    a.j32(0x75, "s_apaga")
    a("c705", diag + 0x1B4, 3)           # status 3 = sem o script
    a("8bbb", p.get("login_script", 0x2AC))   # mov edi,[ebx+0x2ac]  (Nimbus 0x2a0)
    a("85ff")
    a.j32(0x74, "s_apaga")
    a("c705", diag + 0x1B4, 4)           # status 4 = sem o campo de senha
    a("8bb3c4000000")                    # mov esi,[ebx+0xc4]
    a("85f6")
    a.j32(0x74, "s_apaga")
    # 1. um '*' por letra no desenho do campo (o OK confere que o campo nao esta vazio); no Nimbus o Lua ja pos
    if p.get("senha_letra"):
        a("33ed")                        # xor ebp,ebp
        a.label("s_ast")
        a("80bd", sen); a("00")          # cmp byte [ebp+senha],0
        a.j8(0x74, "s_ast_fim")
        a("6a2a")                        # push '*'
        a("8bce")                        # mov ecx,esi
        a.call(p["senha_letra"])         # ret 4
        a("45")                          # inc ebp
        a("83fd7f")                      # cmp ebp,0x7f
        a.j8(0x72, "s_ast")
        a.label("s_ast_fim")
    # 2. zera a fila de letras falsas e a copia escondida: d1(2,0) e d1(1,0) do proprio script
    for qual, vezes, rot in ((2, SENHA_LIMPA_FALSAS, "s_l2"), (1, SENHA_LIMPA_COPIA, "s_l1")):
        a("68", vezes)                   # push contador
        a.label(rot)
        a("6a00")                        # push 0
        a("6a%02x" % qual)               # push 2 / 1
        a("68", f2)                      # push "ii:"
        a("68", d1)                      # push "d1"
        a("57")                          # push edi
        a.call(p["lua_chama"])           # cdecl
        a("83c414")                      # add esp,0x14
        a("ff0c24")                      # dec dword [esp]
        a.j8(0x75, rot)
        a("83c404")                      # add esp,4
    # 3. cada letra ao script, como o campo faz: OnKC(0, posicao, 3, letra)
    a("33ed")                            # xor ebp,ebp
    a.label("s_kc")
    a("0fb685", sen)                     # movzx eax,byte [ebp+senha]
    a("85c0")
    a.j8(0x74, "s_kc_fim")
    a("50")                              # push letra
    a("6a03")                            # push 3 (tipo "letra")
    a("55")                              # push posicao
    a("6a00")                            # push 0 (this: so vai ao PE, desligado)
    a("68", f4)                          # push "iiii:"
    a("68", kc)                          # push "OnKC"
    a("57")                              # push edi
    a.call(p["lua_chama"])
    a("83c41c")                          # add esp,0x1c
    a("45")
    a("83fd7f")
    a.j8(0x72, "s_kc")
    a.label("s_kc_fim")
    a("8d8500010000")                    # lea eax,[ebp+0x100]
    a("a3", diag + 0x1B4)                # status 0x100+n
    # 4. apaga a senha da memoria e, com "WBOTJ1", aperta o OK do login
    a("bf", sen); a("b980000000"); a("33c0"); a("f3aa")     # rep stosb
    a("8b442424")                        # mov eax,[esp+0x24]  (texto)
    a("80780531")                        # cmp byte [eax+5],'1'
    a.j8(0x75, "s_fim")
    a("6a006a00")                        # push 0; push 0
    a("8bcb")                            # mov ecx,ebx
    a.call(p["ok_login"])                # ret 8
    a.j8(0xEB, "s_fim")
    a.label("s_apaga")
    a("bf", sen); a("b980000000"); a("33c0"); a("f3aa")
    a.label("s_fim")
    a("61")                              # popad
    a("33c0c3")                          # xor eax,eax; ret
    return ini


def com_senha(h, p):
    """O recurso do WBOTJ so se todos os trechos usados batem (as letras falsas podem ja estar desligadas por nos)."""
    if not p.get("lua_chama"):
        return False
    trechos = [(p["lua_chama"], p["lua_chama_orig"], None), (p["ok_login"], p["ok_login_orig"], None),
               (p["pe_fn"], p["pe_orig"], b"\xC3"), (p["si_fn"], p["si_orig"], b"\xC2\x04\x00")]
    if p.get("senha_letra"):
        trechos.append((p["senha_letra"], p["senha_letra_orig"], None))
    for ad, orig, nosso in trechos:
        b = ler(h, ad, len(orig))
        if not b or not (b == orig or (nosso and b.startswith(nosso))):
            return False
    return True


def por_senha(h, p, diag):
    """Monta o WBOTJ num bloco proprio, desliga as letras falsas e grava o endereco em diag+0x1B0."""
    if not com_senha(h, p):
        return False
    cave = k32.VirtualAllocEx(h, None, 0x400, 0x3000, 0x40)
    if not cave:
        return False
    dados = cave + 0x380
    a = Asm(cave)
    ini = montar_senha(a, p, diag, dados)
    cod = a.bytes()
    if len(cod) > 0x380 or not escrever(h, cave, cod) or not escrever(h, dados, b"".join(SENHA_NOMES)):
        return False
    if not (escrever(h, p["pe_fn"], b"\xC3") and escrever(h, p["si_fn"], b"\xC2\x04\x00")):
        return False
    return escrever(h, diag + 0x1B0, struct.pack("<I", ini))


def por_login_nimbus(h, p, diag):
    """v2.210: no 003 o menu de entrada fica nos XML do client (instalado pelo publicar.py: lay_login.xml,
    lay_select_character2.xml, Frm_gamewatting.xml); aqui so a lista de contas e o WBOTJ (senha salva)."""
    if p.get("chat") or not p.get("lua_chama"):
        return False
    pasta = pasta_do_client(h) or ""
    try:
        wbot_login.Contas(pasta, os.path.join(pasta_dos_arquivos(pasta), "ui")).gravar_lista()
    except Exception as e:      # noqa: BLE001
        print("login: account list:", e, flush=True)
    if not por_senha(h, p, diag):
        print("login (Nimbus): unexpected login code: saved passwords cannot be filled", flush=True)
        return False
    return True


def com_login(h, p):
    """Perfil com o gancho do login so se a entrada da tela (original ou ja desviada por nos) e o carregador batem."""
    if "login" in p:
        b = ler(h, p["login"], len(p["login_orig"]))
        u = ler(h, p["ui_filho"], len(p["ui_filho_orig"]))
        if u == p["ui_filho_orig"] and b and (b == p["login_orig"] or (b[:1] == b"\xE9" and b[5:] == b"\x90\x90")):
            return p
    return {k: v for k, v in p.items() if k != "login"}


def por_login(h, p, diag):
    """Monta o gancho da tela de login num bloco proprio e o liga. Falhou = o resto do WBOT continua igual."""
    p = com_login(h, p)
    if not p.get("login"):
        return False
    pasta = pasta_do_client(h) or ""
    wbot_login.Contas(pasta, os.path.join(pasta_dos_arquivos(pasta), "ui")).gravar_lista()
    x = xml_contas(pasta)
    if not x:
        return False
    cave = k32.VirtualAllocEx(h, None, 0x400 + len(x), 0x3000, 0x40)
    if not cave:
        return False
    a = Asm(cave)
    ini = montar_login(a, p, diag, cave + 0x400)
    cod = a.bytes()
    ok = (len(cod) <= 0x400 and escrever(h, cave, cod) and escrever(h, cave + 0x400, x)
          and escrever(h, p["login"], desvio(p["login"], ini, len(p["login_orig"])))
          and escrever(h, diag + 0x1CC, struct.pack("<I", a.novo)))
    if ok and not por_senha(h, p, diag):
        print("login: this client does not have the expected login code: saved passwords cannot be delivered",
              flush=True)
    return ok


# ===== v2.162: queda na tela de personagens / selecao de mundos (so oficial 6403) =====
def xml_mundo(pasta):
    base = os.path.join(pasta_dos_arquivos(pasta), "ui")
    lua = os.path.join(base, "frm_wbot_contas.lua")
    try:
        x = open(os.path.join(base, "frm_wbot_mundo.xml"), "rb").read()
    except OSError:
        return None
    if not os.path.isfile(lua):
        return None
    lua = caminho_curto(lua).replace(os.sep, "/")
    d = lua[:lua.rindex("/") + 1]
    return x.replace(b"@DIR@", d.encode()).replace(b"@LUA@", lua.encode()).strip() + b"\0"


def com_mundo(h, p):
    """Perfil com os ganchos da tela de personagens so se todos os trechos (originais ou ja desviados) batem."""
    if "selchar" in p:
        ok = ler(h, p["ui_filho"], len(p["ui_filho_orig"])) == p["ui_filho_orig"]
        for ad, orig in list(zip(p["desc"], p["desc_orig"])) + [(p["selchar"], p["selchar_orig"])]:
            b = ler(h, ad, len(orig))
            n = len(orig) - 5
            if not b or not (b == orig or (b[:1] == b"\xE9" and b[5:] == b"\x90" * n)):
                ok = False
        if ok:
            return p
    return {k: v for k, v in p.items() if k not in ("selchar", "desc")}


def montar_mundo(a, p, diag, xml):
    """Devolve [(endereco, inicio do desvio, tamanho)]: as 3 entradas 'conexao caiu' (somam 1 em diag+0x1D0) e a
    entrada da tela de personagens (carrega o xml no laySelectChar uma vez por laySelectChar)."""
    r = []
    for k, (ad, orig) in enumerate(zip(p["desc"], p["desc_orig"])):
        r.append((ad, a.here(), len(orig)))
        a("ff05", diag + 0x1D0)      # inc dword [diag+0x1D0]
        a(orig.hex())
        a.jmp(ad + len(orig))
    r.append((p["selchar"], a.here(), len(p["selchar_orig"])))
    a("8b81", 0xBC)                  # mov eax,[ecx+0xbc]  (laySelectChar)
    a("85c0")
    a.j8(0x74, "m_orig")
    a("3b05", diag + 0x1D4)
    a.j8(0x74, "m_orig")
    a("60")                          # pushad
    a("a3", diag + 0x1D4)
    a("50")
    a("68", xml)
    a.b += b"\xE8" + bytes(4); a.fix.append((len(a.b) - 4, "m_carrega", 4))
    a("61")                          # popad
    a.label("m_orig")
    a(p["selchar_orig"].hex())
    a.jmp(p["selchar"] + len(p["selchar_orig"]))
    emitir_carrega(a, p, "m_")
    return r


def por_mundo(h, p, diag):
    p = com_mundo(h, p)
    if not p.get("selchar"):
        return False
    x = xml_mundo(pasta_do_client(h) or "")
    if not x:
        return False
    cave = k32.VirtualAllocEx(h, None, 0x400 + len(x), 0x3000, 0x40)
    if not cave:
        return False
    a = Asm(cave)
    ganchos = montar_mundo(a, p, diag, cave + 0x400)
    cod = a.bytes()
    if len(cod) > 0x400 or not escrever(h, cave, cod) or not escrever(h, cave + 0x400, x):
        return False
    return all(escrever(h, ad, desvio(ad, ini, n)) for ad, ini, n in ganchos)


# ===== v2.185: Re-Login (menu System) e reconectar na queda dentro do jogo (so oficial 6403) =====
def xml_sys(pasta):
    base = os.path.join(pasta_dos_arquivos(pasta), "ui")
    lua = os.path.join(base, "frm_wbot_sys.lua")
    try:
        x = open(os.path.join(base, "frm_wbot_sys.xml"), "rb").read()
    except OSError:
        return None
    if not os.path.isfile(lua):
        return None
    lua = caminho_curto(lua).replace(os.sep, "/")
    d = lua[:lua.rindex("/") + 1]
    return x.replace(b"@DIR@", d.encode()).replace(b"@LUA@", lua.encode()).strip() + b"\0"


def com_jogo(h, p):
    """Perfil com o Re-Login so se todos os trechos (originais ou ja desviados por nos) batem."""
    if "jogo_lost" not in p:
        return p
    ok = (ler(h, p["jogo_lost"], len(p["jogo_lost_orig"])) == p["jogo_lost_orig"]
          and ler(h, p["troca_tela"], len(p["troca_tela_orig"])) == p["troca_tela_orig"]
          and ler(h, p["gs_start"], 9) == b"gs_start\0"
          and ler(h, p["jogo_ok"], 4) == p["jogo_ok_orig"]
          and ler(h, p["ui_filho"], len(p["ui_filho_orig"])) == p["ui_filho_orig"])
    b = ler(h, p["jogo_ok_set"], 5)
    ok = ok and b is not None and b[:1] == b"\xBB"
    for ad, orig in ((p["jogo_caixa"], p["jogo_caixa_orig"]), (p["jogo_ent"], p["jogo_ent_orig"])):
        b = ler(h, ad, len(orig))
        n = len(orig) - 5
        if not b or not (b == orig or (b[:1] == b"\xE9" and b[5:] == b"\x90" * n)):
            ok = False
    if ok:
        return p
    return {k: v for k, v in p.items() if k != "jogo_lost"}


def montar_jogo(a, p, diag, xml):
    """Devolve (ganchos [(endereco, inicio, tamanho)], ok_novo, relogin): caixa da queda, entrada da UiLayerWorld,
    OK novo da caixa e a rotina do WBOTG."""
    r = []
    # 1. caixa "Connection interrupted" do jogo: conta
    r.append((p["jogo_caixa"], a.here(), len(p["jogo_caixa_orig"])))
    a("ff05", diag + 0x1D8)          # inc dword [diag+0x1D8]
    a(p["jogo_caixa_orig"].hex())
    a.jmp(p["jogo_caixa"] + len(p["jogo_caixa_orig"]))
    # 2. entrada da UiLayerWorld: carrega frm_wbot_sys.xml uma vez por layWorld ([ecx+0xdc])
    r.append((p["jogo_ent"], a.here(), len(p["jogo_ent_orig"])))
    a("8b81", 0xDC)                  # mov eax,[ecx+0xdc]
    a("85c0")
    a.j8(0x74, "g_orig")
    a("3b05", diag + 0x1EC)
    a.j8(0x74, "g_orig")
    a("60")                          # pushad
    a("a3", diag + 0x1EC)
    a("50")
    a("68", xml)
    a.b += b"\xE8" + bytes(4); a.fix.append((len(a.b) - 4, "g_carrega", 4))
    a("61")                          # popad
    a.label("g_orig")
    a(p["jogo_ent_orig"].hex())
    a.jmp(p["jogo_ent"] + len(p["jogo_ent_orig"]))
    # 3. OK da caixa: com diag+0x1E0 = 1 vai a tela de login; senao o original (fecha o client)
    ok_novo = a.here()
    a("833d", diag + 0x1E0); a("00")  # cmp dword [diag+0x1E0],0
    a.j8(0x75, "g_login")
    a.jmp(p["jogo_ok"])
    a.label("g_login")
    a("60")                          # pushad
    a("a1", p["app"])                # mov eax,[app]
    a("85c0")
    a.j8(0x74, "g_l_fim")
    a("8b4804")                      # mov ecx,[eax+4]  (gerente das telas)
    a("85c9")
    a.j8(0x74, "g_l_fim")
    a("68", p["gs_start"])
    a.call(p["troca_tela"])          # thiscall, ret 4
    a("ff05", diag + 0x1E8)          # inc dword [diag+0x1E8]
    a.label("g_l_fim")
    a("61")                          # popad
    a("c20800")                      # ret 8 (como o original)
    # 4. WBOTG: so na tela do jogo; o OK da caixa vai ao login; mesma rotina da queda (limpa o mundo, fecha a
    # conexao, mostra a caixa)
    relogin = a.here()
    a("60")                          # pushad
    a("a1", p["app"])
    a("85c0")
    a.j8(0x74, "g_r_fim")
    a("8b4004")                      # mov eax,[eax+4]
    a("85c0")
    a.j8(0x74, "g_r_fim")
    a("8b4060")                      # mov eax,[eax+0x60]  (tela atual)
    a("85c0")
    a.j8(0x74, "g_r_fim")
    a("8138", p["jogo_vt"])          # cmp dword [eax],vtable da tela do jogo
    a.j8(0x75, "g_r_fim")
    a("c705", diag + 0x1E0, 1)       # o OK da caixa vai ao login
    a("ff05", diag + 0x1DC)          # inc dword [diag+0x1DC]
    a.call(p["jogo_lost"])           # sem argumentos
    a.label("g_r_fim")
    a("61")                          # popad
    a("33c0c3")                      # xor eax,eax; ret
    emitir_carrega(a, p, "g_")
    return r, ok_novo, relogin


def por_jogo(h, p, diag):
    p = com_jogo(h, p)
    if not p.get("jogo_lost"):
        return False
    x = xml_sys(pasta_do_client(h) or "")
    if not x:
        return False
    cave = k32.VirtualAllocEx(h, None, 0x400 + len(x), 0x3000, 0x40)
    if not cave:
        return False
    a = Asm(cave)
    ganchos, ok_novo, relogin = montar_jogo(a, p, diag, cave + 0x400)
    cod = a.bytes()
    if len(cod) > 0x400 or not escrever(h, cave, cod) or not escrever(h, cave + 0x400, x):
        return False
    if not all(escrever(h, ad, desvio(ad, ini, n)) for ad, ini, n in ganchos):
        return False
    return (escrever(h, p["jogo_ok_set"] + 1, struct.pack("<I", ok_novo))
            and escrever(h, diag + 0x1E4, struct.pack("<I", relogin)))


# ===== v2.225: saida de proposito (Exit Game + OK, X da janela) =====
# O WBOT.bat reabre o client que cai/fecha sozinho; quem saiu por querer NUNCA pode voltar. Os dois pontos do jogo que
# chamam PostQuitMessage nessa saida passam por aqui: marca diag+0x1F0, espera ~0,3 s (o vigia do ajudante le a cada
# 0,05 s) e sai com o codigo SAIDA_COD em vez de 0 (segunda prova, se o programa devolver o codigo).
SAIDA_COD = 0x57
SAIDA_ORIG = bytes.fromhex("6a0090e8")


def montar_saida(a, p, diag, alvo):
    """[(endereco, inicio, 8)]. alvo = PostQuitMessage. Antes de cada trecho fica o dword do alvo (para refazer)."""
    r = []
    for i, ad in enumerate(p["saida"]):
        a.b += struct.pack("<I", alvo)
        r.append((ad, a.here(), 8))
        a("c705", diag + 0x1F0, 1)           # mov dword [diag+1f0],1
        a("8b0d", 0x7FFE0320)                # mov ecx,[TickCount]  (15,6 ms por unidade)
        a.label("q_espera%d" % i)
        a("f390")                            # pause
        a("a1", 0x7FFE0320)                  # mov eax,[TickCount]
        a("2bc1")                            # sub eax,ecx
        a("83f814")                          # cmp eax,20
        a.j8(0x72, "q_espera%d" % i)
        a("68", SAIDA_COD)                   # push SAIDA_COD
        a.call(alvo)                         # PostQuitMessage (stdcall)
        a.jmp(ad + 8)
    return r


def alvo_saida(h, p):
    """Endereco do PostQuitMessage (lido do proprio client), ou None se os trechos nao sao os esperados."""
    alvos = set()
    for ad in p.get("saida") or ():
        b = ler(h, ad, 8)
        if not b or len(b) < 8:
            return None
        if b[:4] == SAIDA_ORIG:
            alvos.add((ad + 8 + struct.unpack("<i", b[4:])[0]) & 0xFFFFFFFF)
        elif b[:1] == b"\xE9" and b[5:] == b"\x90\x90\x90":
            v = ler(h, (ad + 5 + struct.unpack("<i", b[1:5])[0] - 4) & 0xFFFFFFFF, 4)
            if not v or len(v) < 4:
                return None
            alvos.add(struct.unpack("<I", v)[0])
        else:
            return None
    return alvos.pop() if len(alvos) == 1 else None


def por_saida(h, p, diag):
    alvo = alvo_saida(h, p)
    if not alvo:
        return False
    cave = k32.VirtualAllocEx(h, None, 0x200, 0x3000, 0x40)
    if not cave:
        return False
    a = Asm(cave)
    ganchos = montar_saida(a, p, diag, alvo)
    cod = a.bytes()
    if len(cod) > 0x200 or not escrever(h, cave, cod):
        return False
    # diag+0x1F4 = 1: este client avisa quando o jogador sai (sem isso o WBOT.bat nao reabre)
    return (all(escrever(h, ad, desvio(ad, ini, n)) for ad, ini, n in ganchos)
            and escrever(h, diag + 0x1F4, struct.pack("<I", 1)))


k32.GetExitCodeProcess.argtypes = [W.HANDLE, ctypes.POINTER(W.DWORD)]


def codigo_saida(h):
    """Codigo com que o processo terminou (None = aberto / sem acesso)."""
    v = W.DWORD()
    if not h or not k32.GetExitCodeProcess(h, ctypes.byref(v)) or v.value == 259:
        return None
    return v.value


class VigiaSaida:
    """Le a marca de saida de cada client a cada 0,05 s, numa linha propria: o ajudante pode estar ocupado (clique,
    abrindo outro client) quando o jogador sai."""

    def __init__(self):
        self.alvos, self.sairam = {}, set()
        threading.Thread(target=self._roda, daemon=True).start()

    def _roda(self):
        while True:
            for pid, (h, ad) in list(self.alvos.items()):
                try:
                    v = ler(h, ad, 4)
                    if v and len(v) == 4 and struct.unpack("<I", v)[0] == 1:
                        self.sairam.add(pid)
                except Exception:
                    pass
            time.sleep(0.05)


_VIGIA = None


class Cliques:
    """v2.277 (log do Char35: Accept perdido 4 vezes, "bad position 'NAKG17'"): os pedidos de clique do Lua (contadores C e K)
    eram lidos no mesmo laco do login, dos arquivos e das janelas, ate 4 s depois, e o texto da posicao ja tinha sido
    trocado. Aqui, numa linha propria: le todos os clients a cada 0,03 s, guarda a posicao na hora e clica em ordem."""

    def __init__(self, ligar=True):
        self.alvos = {}       # pid -> (base do diag, C, K) (o laco principal troca o dicionario inteiro)
        self.est = {}         # pid -> [base, handle, C, K]
        self.fila = []
        if ligar:
            threading.Thread(target=self._le, daemon=True).start()
            threading.Thread(target=self._clica, daemon=True).start()

    def ver(self):
        alvos = self.alvos
        for pid in list(self.est):
            if pid not in alvos or alvos[pid][0] != self.est[pid][0]:
                k32.CloseHandle(self.est.pop(pid)[1])
        for pid, (base, c, k) in alvos.items():
            e = self.est.get(pid)
            if e is None:
                h = k32.OpenProcess(0x0410, False, pid)       # so leitura
                if not h:
                    continue
                e = self.est[pid] = [base, h, c, k]
            v = ler(e[1], base, 80)                            # contadores A..P e o texto do WBOTE, de uma vez
            if not v or len(v) < 80:
                continue
            if v[2] != e[2]:
                e[2] = v[2]
                self.fila.append((pid, "C", ""))
            if v[10] != e[3]:
                e[3] = v[10]
                self.fila.append((pid, "K", v[16:80].split(b"\0")[0].decode("latin-1")))

    def clicar(self, pid, tipo, txt):
        if tipo == "C":
            (clicar_centro_real if "--clique-real" in sys.argv else clicar_centro)(pid)
            return "right click"
        # v1.77: posicao "x,y" escrita pelo Lua com uiSendTestEvent("WBOTEx,y") em diag+0x10
        # v2.18: "R<dx>,<dy>" = clique DIREITO a dx,dy pixels do centro (objeto do chao ao lado do personagem)
        dir_ = txt.startswith("R")
        try:
            x, y = [int(float(t)) for t in txt[1 if dir_ else 0:].split(",")[:2]]
        except ValueError:
            return "click: bad position " + repr(txt)
        if not dir_:
            clicar_em(pid, x, y, "L")
            return "left click %d %d" % (x, y)
        j = janela_do_pid(pid)
        if j and j[1] > 0 and j[2] > 0:
            clicar_em(pid, j[1] // 2 + x, j[2] // 2 + y, "R")
        return "right click at center %d %d" % (x, y)

    def _le(self):
        while True:
            try:
                self.ver()
            except Exception as e:
                print("clicks: error", repr(e), flush=True)
                time.sleep(1)
            time.sleep(0.03)

    def _clica(self):
        while True:
            if not self.fila:
                time.sleep(0.02)
                continue
            pid, tipo, txt = self.fila.pop(0)
            try:
                print(pid, self.clicar(pid, tipo, txt), flush=True)
            except Exception as e:
                print(pid, "click: error", repr(e), flush=True)


def saiu_de_proposito(pid):
    return _VIGIA is not None and pid in _VIGIA.sairam


def criado_em(h):
    """Hora de criacao do processo (pid + isto = o mesmo client, mesmo com o WBOT.bat reaberto)."""
    t = [ctypes.c_ulonglong() for _ in range(4)]
    if not k32.GetProcessTimes(ctypes.c_void_p(h), *[ctypes.byref(x) for x in t]):
        return None
    return t[0].value


def titulo_mundo(pid):
    """Mundo do titulo da janela: "Talisman Online | Ruby Lotus (NEW) | ver.6403..." (so aparece no jogo)."""
    j = janela_do_pid(pid)
    if not j:
        return None
    b = ctypes.create_unicode_buffer(256)
    u32.GetWindowTextW(W.HWND(j[0]), b, 256)
    c = [x.strip() for x in b.value.split("|")]
    return c[1] if len(c) >= 3 and c[1] and not c[1].startswith("ver.") else None


def em_sandbox(h):
    """Client dentro do Sandboxie (SbieDll.dll carregada): reabrir daqui abriria fora da caixa."""
    try:
        ps = ctypes.WinDLL("psapi")
        m, n = (ctypes.c_void_p * 512)(), W.DWORD()
        if not ps.EnumProcessModulesEx(ctypes.c_void_p(h), m, ctypes.sizeof(m), ctypes.byref(n), 3):
            return False
        b = ctypes.create_unicode_buffer(260)
        for x in list(m)[:n.value // ctypes.sizeof(ctypes.c_void_p)]:
            if ps.GetModuleBaseNameW(ctypes.c_void_p(h), ctypes.c_void_p(x), b, 260) and b.value.lower() == "sbiedll.dll":
                return True
    except Exception:
        pass
    return False


# v2.180: o que o wbot_login usa daqui (amb)
def log(*a):
    print(*a, flush=True)


def pasta_ui(pasta):
    return os.path.join(pasta_dos_arquivos(pasta), "ui")


def pasta_do_pid(pid):
    h = k32.OpenProcess(0x1000, False, pid)
    if not h:
        return None
    try:
        return pasta_do_client(h)
    finally:
        k32.CloseHandle(h)


def tecla(vk):
    return u32.GetAsyncKeyState(vk)


def enter(pid):
    return enter_em(pid)


def pid_da_frente():
    fg = u32.GetForegroundWindow()
    if not fg:
        return 0
    dono = W.DWORD()
    u32.GetWindowThreadProcessId(fg, ctypes.byref(dono))
    return dono.value


def enter_em(pid):
    """Enter na janela do jogo (PostMessage, segundo plano): fecha a caixa de mensagem pelo OK dela."""
    j = janela_do_pid(pid)
    if j is None:
        return False
    sc = u32.MapVirtualKeyW(0x0D, 0)
    for alvo in {j[0], _janela_no_ponto(j[0], W.POINT(j[1] // 2, j[2] // 2))[0]}:
        u32.PostMessageW(alvo, 0x0100, 0x0D, 1 | (sc << 16))
        u32.PostMessageW(alvo, 0x0101, 0x0D, 1 | (sc << 16) | 0xC0000000)
    return True


# v2.170 (pedido do usuario): "+ Open" na lista Accounts abre as contas marcadas, cada uma num client novo, e entra com
# a senha salva no mundo da conta. O launcher (game.exe) so chama client.exe com a linha " ur;name=..;ip=..;port=..;ra=.."
# (strings 0xfc9a8..; o "ra" vem do GetAdaptersAddresses): o WBOT.bat copia essa linha de um client aberto (guardada em
# ui/wbot_launch.txt) e abre o client.exe direto com ela, sem a tela do launcher. O Lua grava ui/wbot_abrir.txt =
# "seq TAB conta TAB conta..."; cada client novo recebe "abrir TAB conta" quando a tela de login dele avisa.
def linha_launcher(pasta):
    """Linha de comando que o launcher passa ao client (de um client aberto desta pasta; senao a guardada)."""
    arq = os.path.join(pasta_dos_arquivos(pasta), "ui", "wbot_launch.txt")
    exe = os.path.normcase(os.path.join(pasta, "client.exe"))
    try:
        cmd = ("Get-CimInstance Win32_Process -Filter \"Name='client.exe'\" | ForEach-Object { $_.ExecutablePath + "
               "[char]9 + $_.CommandLine }")
        saida = subprocess.run(["powershell", "-NoProfile", "-Command", cmd], capture_output=True, text=True,
                               errors="replace", timeout=20, creationflags=0x08000000).stdout
        for l in saida.splitlines():
            ex, _, linha = l.partition("\t")
            if " ur;" in " " + linha and ex.strip() and os.path.normcase(ex.strip()) == exe:
                linha = " " + linha[linha.index("ur;"):].strip()
                try:
                    with open(arq, "w", encoding="utf-8", newline="") as f:
                        f.write(linha + "\n")
                except OSError:
                    pass
                return linha
    except (OSError, subprocess.SubprocessError):
        pass
    try:
        l = open(arq, encoding="utf-8").readline().rstrip("\r\n")
        return l if "ur;" in l else None
    except OSError:
        return None


_ENDERECOS = {}


def endereco_login(pasta):
    """v2.272: (ip, porta) do servidor de login, da linha do launcher guardada em ui/wbot_launch.txt (None = nao sabe)."""
    v = _ENDERECOS.get(pasta)
    if v and (v[1] or time.time() - v[0] < 30):
        return v[1]
    e = None
    try:
        with open(os.path.join(pasta_dos_arquivos(pasta), "ui", "wbot_launch.txt"), encoding="utf-8") as f:
            l = f.readline()
        ip, porta = re.search(r"(?:^|;)\s*ip=([\w.\-]+)", l), re.search(r"(?:^|;)\s*port=(\d+)", l)
        if ip and porta and 0 < int(porta.group(1)) < 65536:
            e = (ip.group(1), int(porta.group(1)))
    except OSError:
        pass
    _ENDERECOS[pasta] = (time.time(), e)
    return e


class _ADDRINFO(ctypes.Structure):
    pass


_ADDRINFO._fields_ = [("flags", ctypes.c_int), ("family", ctypes.c_int), ("socktype", ctypes.c_int),
                      ("protocol", ctypes.c_int), ("addrlen", ctypes.c_size_t), ("canon", ctypes.c_void_p),
                      ("addr", ctypes.c_void_p), ("next", ctypes.POINTER(_ADDRINFO))]


class _FDSET(ctypes.Structure):
    _fields_ = [("n", ctypes.c_uint), ("s", ctypes.c_size_t * 64)]


class _TEMPO(ctypes.Structure):
    _fields_ = [("s", ctypes.c_long), ("us", ctypes.c_long)]


_WS = None


def _winsock():
    global _WS
    if _WS is None:
        w = ctypes.WinDLL("ws2_32")
        w.WSAStartup(0x202, ctypes.create_string_buffer(512))
        w.getaddrinfo.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.POINTER(_ADDRINFO),
                                  ctypes.POINTER(ctypes.POINTER(_ADDRINFO))]
        w.freeaddrinfo.argtypes = [ctypes.POINTER(_ADDRINFO)]
        w.freeaddrinfo.restype = None
        w.socket.restype = ctypes.c_size_t
        w.ioctlsocket.argtypes = [ctypes.c_size_t, ctypes.c_long, ctypes.POINTER(ctypes.c_ulong)]
        w.connect.argtypes = [ctypes.c_size_t, ctypes.c_void_p, ctypes.c_int]
        w.select.argtypes = [ctypes.c_int] + [ctypes.POINTER(_FDSET)] * 3 + [ctypes.POINTER(_TEMPO)]
        w.closesocket.argtypes = [ctypes.c_size_t]
        _WS = w
    return _WS


def conecta(host, porta, tempo):
    """v2.274: abre e fecha uma conexao TCP (True = aceitou). Pelo Winsock direto: o Python portatil do zip nao tem o
    modulo socket (a v2.272/2.273 nem abria o WBOT.bat por causa disso)."""
    w = _winsock()
    dica, lista = _ADDRINFO(family=2, socktype=1, protocol=6), ctypes.POINTER(_ADDRINFO)()
    if w.getaddrinfo(host.encode("ascii", "ignore"), str(int(porta)).encode(), ctypes.byref(dica), ctypes.byref(lista)):
        return False
    try:
        s = w.socket(2, 1, 6)
        if s == ctypes.c_size_t(-1).value:
            return False
        try:
            w.ioctlsocket(s, -2147195266, ctypes.byref(ctypes.c_ulong(1)))      # FIONBIO: nao trava
            if w.connect(s, lista.contents.addr, int(lista.contents.addrlen)) == 0:
                return True
            pronto, erro = _FDSET(n=1), _FDSET(n=1)
            pronto.s[0] = erro.s[0] = s
            return w.select(0, None, ctypes.byref(pronto), ctypes.byref(erro), ctypes.byref(_TEMPO(int(tempo), 0))) > 0 \
                and pronto.n == 1
        finally:
            w.closesocket(s)
    finally:
        w.freeaddrinfo(lista)


def testar_servidor(host, porta):
    """v2.272: True = o servidor aceita conexao; "internet" = este PC esta sem internet; "server" = so ele nao responde.
    So abre e fecha a conexao, sem mandar nada."""
    if conecta(host, porta, 6):
        return True
    for h, p in (("1.1.1.1", 443), ("8.8.8.8", 53)):
        if conecta(h, p, 4):
            return "server"
    return "internet"


def abrir_client(pasta, linha):
    try:
        p = subprocess.Popen(linha, executable=os.path.join(pasta, "client.exe"), cwd=pasta)
        return p.pid
    except OSError as e:
        print("could not open client.exe:", e, flush=True)
        return None


class DiarioInternet(threading.Thread):
    """v3.16 (usuario: "to ficando revoltado com esses disconnect"): testa a internet a cada 10 s e grava so quando cai e
    quando volta, para saber se a queda dos clients foi a internet daqui ou o servidor do jogo."""
    def __init__(self, testa=None, diz=None):
        super().__init__(daemon=True)
        self.testa = testa or (lambda: conecta("1.1.1.1", 443, 4) or conecta("8.8.8.8", 53, 4))
        self.diz = diz or (lambda *a: print(*a, flush=True))
        self.caiu, self.falhas = None, 0

    def passo(self, agora):
        if self.testa():
            if self.caiu is not None:
                self.diz("internet: back after %d s" % (agora - self.caiu))
            self.caiu, self.falhas = None, 0
            return
        self.falhas += 1
        if self.falhas == 1:
            self.t1 = agora
        elif self.falhas == 2:
            self.caiu = self.t1
            self.diz("internet: LOST on this PC (no answer from 1.1.1.1 and 8.8.8.8)")

    def run(self):
        while True:
            try:
                self.passo(time.time())
            except Exception:
                pass
            time.sleep(10)


class _THREADENTRY(ctypes.Structure):
    _fields_ = [(n, W.DWORD) for n in ("tam", "uso", "tid", "pid")] + [("bp", W.LONG), ("dp", W.LONG), ("fl", W.DWORD)]


def radiografia(pid, ui, nome):
    """v3.16: client travado, logo antes de fechar: em que ponto do programa ele esta preso (12 amostras da thread que
    mais usa processador: EIP e os enderecos da pilha). So le. Devolve o nome do arquivo."""
    k32.CreateToolhelp32Snapshot.restype = W.HANDLE
    snap = k32.CreateToolhelp32Snapshot(4, 0)
    te, tids = _THREADENTRY(), []
    te.tam = ctypes.sizeof(te)
    ok = k32.Thread32First(W.HANDLE(snap), ctypes.byref(te))
    while ok:
        if te.pid == int(pid):
            tids.append(te.tid)
        ok = k32.Thread32Next(W.HANDLE(snap), ctypes.byref(te))
    k32.CloseHandle(W.HANDLE(snap))
    k32.OpenThread.restype = W.HANDLE
    hs = {t: h for t, h in ((t, k32.OpenThread(0x4A, False, t)) for t in tids) if h}
    hp = k32.OpenProcess(0x0410, False, int(pid))
    if not hs or not hp:
        return None

    def cpu(h):
        t = [W.FILETIME() for _ in range(4)]
        k32.GetThreadTimes(W.HANDLE(h), *[ctypes.byref(x) for x in t])
        return sum((x.dwHighDateTime << 32 | x.dwLowDateTime) for x in t[2:])
    try:
        a = {t: cpu(h) for t, h in hs.items()}
        time.sleep(0.5)
        uso = sorted(((cpu(h) - a[t], a[t], t) for t, h in hs.items()), reverse=True)
        linhas = ["%s pid %s %s threads %d" % (nome, pid, time.strftime("%d/%m/%Y %H:%M:%S"), len(hs)),
                  "cpu 0.5 s (ms): " + " ".join("%d=%d" % (t, d // 10000) for d, _, t in uso[:6])]
        mods = (W.HMODULE * 512)()
        n = W.DWORD()
        if k32.K32EnumProcessModulesEx(W.HANDLE(hp), mods, ctypes.sizeof(mods), ctypes.byref(n), 3):
            for m in mods[:min(512, n.value // ctypes.sizeof(W.HMODULE))]:
                b = ctypes.create_unicode_buffer(260)
                k32.K32GetModuleBaseNameW(W.HANDLE(hp), W.HMODULE(m), b, 260)
                linhas.append("module %08x %s" % (m or 0, b.value))
        principal = max((v, t) for t, v in a.items())[1]
        for t in dict.fromkeys((uso[0][2], principal)):
            for i in range(12):
                h, ctx = hs[t], (ctypes.c_ubyte * 716)()
                struct.pack_into("<I", ctx, 0, 0x10007)
                if k32.Wow64SuspendThread(W.HANDLE(h)) == 0xFFFFFFFF:
                    break
                try:
                    bom = k32.Wow64GetThreadContext(W.HANDLE(h), ctx)
                    eip, esp = struct.unpack_from("<I", ctx, 0xB8)[0], struct.unpack_from("<I", ctx, 0xC4)[0]
                    pilha = (ler(hp, esp, 0x3000) or ler(hp, esp, 0x800) or b"") if bom else b""
                finally:
                    k32.ResumeThread(W.HANDLE(h))
                if not bom:
                    break
                v = struct.unpack("<%dI" % (len(pilha) // 4), pilha[:len(pilha) // 4 * 4])
                linhas.append("thread %d eip %08x esp %08x: %s" % (t, eip, esp,
                              " ".join("%x" % x for x in v if 0x401000 <= x < 0x1600000)[:1500]))
                time.sleep(0.05)
    finally:
        for h in hs.values():
            k32.CloseHandle(W.HANDLE(h))
        k32.CloseHandle(W.HANDLE(hp))
    arq = "wbot_travou_%s_%s.txt" % ("".join(c if c.isalnum() else "_" for c in str(nome)), time.strftime("%d%m_%H%M%S"))
    with open(os.path.join(ui, arq), "w", encoding="utf-8") as f:
        f.write("\n".join(linhas) + "\n")
    return arq


_JAN_VISTA = {}      # pid -> janela do jogo vista por ultimo (travada, o Windows poe uma copia no lugar)


def pendurado(pid):
    """v2.289: a janela do jogo parou de responder ao Windows? (client travado ou com a caixa de erro aberta)"""
    j = janela_do_pid(pid)
    if j:
        _JAN_VISTA[pid] = j[0]
    w = _JAN_VISTA.get(pid)
    return bool(w and u32.IsHungAppWindow(W.HWND(w)))


_BARRA = {}          # v2.290: pasta ui -> wbot_barra.Barra


def barra_por(pid, ui, n, nome):
    j = janela_do_pid(pid)
    if not j or u32.IsHungAppWindow(W.HWND(j[0])):
        return False
    return _BARRA.setdefault(ui, wbot_barra.Barra(ui)).por(j[0], n, nome)


def barra_tirar(pid):
    j = janela_do_pid(pid)
    if j and not u32.IsHungAppWindow(W.HWND(j[0])):
        for b in list(_BARRA.values()) or [wbot_barra.Barra("")]:
            b.tirar(j[0])


def memoria(pid):
    """v3.6: (MB que o client usa, MB que o Windows ainda pode dar), para o registro de quando um client fecha com erro."""
    class Pmc(ctypes.Structure):
        _fields_ = [("cb", W.DWORD), ("falhas", W.DWORD)] + [(n, ctypes.c_size_t) for n in "abcdefgh"]

    class Mem(ctypes.Structure):
        _fields_ = [("n", W.DWORD), ("carga", W.DWORD)] + [(n, ctypes.c_ulonglong) for n in ("tf", "lf", "tp", "lp", "tv", "lv", "le")]
    h = k32.OpenProcess(0x1000, False, int(pid))
    if not h:
        return None
    try:
        p, m = Pmc(), Mem()
        p.cb, m.n = ctypes.sizeof(p), ctypes.sizeof(m)
        if not (k32.K32GetProcessMemoryInfo(W.HANDLE(h), ctypes.byref(p), p.cb) and k32.GlobalMemoryStatusEx(ctypes.byref(m))):
            return None
        return p.g >> 20, m.lp >> 20
    finally:
        k32.CloseHandle(h)


def cpu_seg(pid):
    """segundos de processador ja usados pelo client (client travado: parado = erro/espera; subindo = laco sem fim)."""
    h = k32.OpenProcess(0x1000, False, int(pid))
    if not h:
        return None
    try:
        t = [W.FILETIME() for _ in range(4)]
        if not k32.GetProcessTimes(W.HANDLE(h), *[ctypes.byref(x) for x in t]):
            return None
        return sum((x.dwHighDateTime << 32 | x.dwLowDateTime) for x in t[2:]) / 1e7
    finally:
        k32.CloseHandle(h)


def fechar_client(pid):
    """v2.205: app do Hell Print terminou e pediu (canal "fechar"): fecha o client dela (saiu do time antes)."""
    h = k32.OpenProcess(0x0001, False, int(pid))      # PROCESS_TERMINATE
    if not h:
        return False
    try:
        return bool(k32.TerminateProcess(h, 0))
    finally:
        k32.CloseHandle(h)


# v2.156 cave mode: o "Yes" da caixa "[X] is trying to revive you here" chama uma funcao que manda
# cev_user_revive_response(true) = EvParam {'b', 1} (Nimbus 0x827F50: sub esp,8; push esi; push <canal>; mov byte
# [esp+8],'b'; mov esi,1; call; mov ecx,eax; call; mov ecx,[esp+4]; push esi; push ecx; push <evento>; push 0; mov
# ecx,eax; call <envia>; ...; ret 8). O servidor (CGsSkillSvr::ProcessClient_UserReviveResponse) so revive se ha um
# pedido pendente ([user+0xdb4] = quem lancou o Revive); sem pedido nao faz nada. Achado por padrao na memoria e
# conferido pelo construtor do evento ("cev_user_revive_response").
REVIVE_OK = re.compile(rb"\x83\xec\x08\x56\x68....\xc6\x44\x24\x08\x62\xbe\x01\x00\x00\x00\xe8....\x8b\xc8"
                       rb"\xe8....\x8b\x4c\x24\x04\x56\x51\x68(....)\x6a\x00\x8b\xc8\xe8....\x5e\x83\xc4\x08"
                       rb"\xc2\x08\x00", re.S)
_REVIVE_CACHE = {}


def revive_de(h):
    """Endereco da funcao do "Yes" do reviver (0 = nao achou)."""
    try:
        pid = k32.GetProcessId(h)
    except Exception:
        pid = 0
    if pid and pid in _REVIVE_CACHE:
        return _REVIVE_CACHE[pid]
    img = b"".join(ler(h, a, 0x10000) or bytes(0x10000) for a in range(0x401000, 0x1600000, 0x10000))
    achou = 0
    s = img.find(b"cev_user_revive_response\0")
    if s >= 0:
        sva = 0x401000 + s
        m = re.search(re.escape(b"\x68" + struct.pack("<I", sva)) + rb"\xb9(....)", img, re.S)
        if m:
            ev = m.group(1)
            for r in REVIVE_OK.finditer(img):
                if r.group(1) == ev:
                    achou = 0x401000 + r.start()
                    break
    if pid:
        _REVIVE_CACHE[pid] = achou
    return achou


def time_cria_de(b, p):
    """v2.289: (nome, funcao do gestor, funcao que acha/cria) tirados do proprio tratador do s2c_update_team:
    mov eax,[canal]; test; jne; push nome; call gestor; mov ecx,eax; call acha; mov [canal],eax. None = outro codigo."""
    canal = struct.pack("<I", p["time_rede"])
    if not b or len(b) < 31 or b[:10] != b"\xa1" + canal + b"\x85\xc0\x75\x16\x68" or b[14:15] != b"\xe8" \
            or b[19:22] != b"\x8b\xc8\xe8" or b[26:31] != b"\xa3" + canal:
        return None
    g = p["time_get"]
    return (struct.unpack_from("<I", b, 10)[0], g + 19 + struct.unpack_from("<i", b, 15)[0],
            g + 26 + struct.unpack_from("<i", b, 22)[0])


def com_time(h, p):
    """Perfil com o time (sair/aceitar) so se o tratador do convite e o esperado (ou ja desviado por nos)."""
    if "revive" not in p:
        try:
            p = dict(p, revive=revive_de(h))
        except Exception:
            p = dict(p, revive=0)
    if "convite" not in p:
        return p
    b = ler(h, p["convite"], 7)
    ev = ler(h, p["envia0"], 12)
    if p.get("time_get"):
        p = dict(p, time_cria=time_cria_de(ler(h, p["time_get"], 36), p))
    if b is not None and (b == p["convite_orig"] or b[0] == 0xE9) and ev == bytes.fromhex("8b4424088b5424046a005052"):
        return p
    return {k: v for k, v in p.items() if k not in ("sair_evt", "convite")}


def montar_chat(a, p, xml_addr, flag_addr, xml_iface=None):
    """uiChatSendChatMessage: "-wbot" (até 5 vezes, enquanto o Lua do WBOT não o pega) carrega a UI e não envia.
    "-interface" (v1.30; quando o Lua do WBOT ainda não o pega) carrega só o Lua e aplica a configuração padrão."""
    ini = a.here()
    if p.get("cam"):
        # v2.46 "-wcam": liga/desliga a camera livre (sem o Lua do WBOT carregado); a msg nao vai ao servidor
        a("837c243805")              # cmp dword ptr [esp+0x38],5
        a.j8(0x75, "c_naocam")
        a("8d442428")                # lea eax,[esp+0x28]  (buffer interno: tamanho < 16)
        a("8138", 0x6163772D)        # "-wca"
        a.j8(0x75, "c_naocam")
        a("8078046d")                # cmp byte ptr [eax+4],'m'
        a.j8(0x75, "c_naocam")
        a("a1", p["cam"])            # mov eax,[cam]
        a("85c0")                    # test eax,eax
        a.j8(0x74, "c_cam_fim")
        a("83704801")                # xor dword ptr [eax+0x48],1
        a.label("c_cam_fim")
        a("b801000000c3")            # mov eax,1; ret
        a.label("c_naocam")
    if xml_iface:
        a("837c24380a")              # cmp dword ptr [esp+0x38],10
        a.j32(0x75, "c_wbot")
        a("8d442428")                # lea eax,[esp+0x28]  (buffer interno: tamanho < 16)
        a("8138", 0x746E692D)        # "-int"
        a.j32(0x75, "c_wbot")
        a("817804", 0x61667265)      # "erfa"
        a.j32(0x75, "c_wbot")
        a("668178086365")            # "ce"
        a.j32(0x75, "c_wbot")
        a("68", xml_iface)           # push xml do -interface
        a.b += b"\xE9" + bytes(4)    # jmp c_carrega_i (mesma carga do -wbot, com este xml)
        a.fix.append((len(a.b) - 4, "c_carrega_i", 4))
        a.label("c_wbot")
    # "-wbot" (5) ou "-wbotr" (6): o Lua do WBOT so pega o "-wbot" exato, entao "-wbotr" chega aqui com o WBOT ja
    # carregado e recarrega a janela e o Lua (versao nova, sem reabrir o client)
    a("837c243805")                  # cmp dword ptr [esp+0x38],5   (tamanho da msg)
    a.j32(0x72, "c_orig")            # jb
    a("837c243806")                  # cmp dword ptr [esp+0x38],6
    a.j32(0x77, "c_orig")            # ja
    a("8d442428")                    # lea eax,[esp+0x28]           (buffer interno)
    a("837c243c10")                  # cmp dword ptr [esp+0x3c],0x10
    a.j8(0x72, "c_curta")
    a("8b00")                        # mov eax,[eax]                (buffer no heap)
    a.label("c_curta")
    a("8138", 0x6F62772D)            # cmp dword ptr [eax],"-wbo"
    a.j32(0x75, "c_orig")
    a("80780474")                    # cmp byte ptr [eax+4],'t'
    a.j32(0x75, "c_orig")
    # cada "-wbot" que chega aqui tenta carregar (depois que o Lua do WBOT carrega, ele pega o comando antes)
    a("fe05", flag_addr)             # inc byte ptr [flag]          (tentativas)
    a("803d", flag_addr); a("05")    # cmp byte ptr [flag],5
    a.j32(0x77, "c_orig")            # ja: desiste depois de 5
    a("68", xml_addr)                # push xml do WBOT
    a.label("c_carrega_i")
    a("60")                          # pushad
    a("55")                          # push ebp
    a("8bec")                        # mov ebp,esp
    a("81ec", 0x200)                 # sub esp,0x200  (documento xml)
    a("8d8d", -0x200)                # lea ecx,[ebp-0x200]
    a.call(p["doc_ctor"])
    a("6a00")                        # push 0
    a("6a00")                        # push 0
    a("ff35", p["cp"])               # push dword ptr [cp]
    a("ff7524")                      # push dword ptr [ebp+0x24]  (o xml empilhado antes do pushad)
    a("8d8d", -0x200)                # lea ecx,[ebp-0x200]
    a.call(p["doc_parse"])           # ret 0x10; al = 1 se leu certo, 0 se o XML esta quebrado (testado no processo)
    a("a2", flag_addr + 1)           # mov [flag+1],al              (diagnostico)
    a("84c0")                        # test al,al
    a.j8(0x74, "c_fim")
    a("8b85", -0x200 + 0x40)         # mov eax,[ebp-0x1c0]  (raiz)
    # "enable same name" ligado durante a carga, como "ui pushstring <xml> true": a camada layWorld ja existe e,
    # com a flag desligada, a carga terminava sem nenhum widget funcionando (teste de 14/11)
    a("8a1d", p["mesmo_nome"])       # mov bl,[mesmo_nome]
    a("c605", p["mesmo_nome"]); a("01")  # mov byte ptr [mesmo_nome],1
    a("8b0d", p["ui_mgr"])           # mov ecx,[ui_mgr]
    a("6a00")                        # push 0
    a("50")                          # push eax
    a.call(p["ui_carrega"])          # ret 8
    a("881d", p["mesmo_nome"])       # mov [mesmo_nome],bl
    a("c605", flag_addr + 2); a("01")  # mov byte ptr [flag+2],1      (diagnostico: carregou)
    a.label("c_fim")
    a("8d8d", -0x200)                # lea ecx,[ebp-0x200]
    a.call(p["doc_dtor"])
    a("8be5")                        # mov esp,ebp
    a("5d")                          # pop ebp
    a("61")                          # popad
    a("83c404")                      # add esp,4  (o push do xml)
    a("b801000000c3")                # mov eax,1; ret  (cdecl; a msg não vai para o servidor)
    a.label("c_orig")
    a(p["chat_orig"].hex())
    a.jmp(p["chat"] + len(p["chat_orig"]))
    return ini


def ler(h, addr, n):
    buf = ctypes.create_string_buffer(n)
    lido = ctypes.c_size_t()
    return buf.raw if k32.ReadProcessMemory(h, addr, buf, n, ctypes.byref(lido)) and lido.value == n else None


def escrever(h, addr, dados):
    antigo = W.DWORD()
    k32.VirtualProtectEx(h, addr, len(dados), 0x40, ctypes.byref(antigo))
    n = ctypes.c_size_t()
    ok = k32.WriteProcessMemory(h, addr, dados, len(dados), ctypes.byref(n))
    k32.VirtualProtectEx(h, addr, len(dados), antigo.value, ctypes.byref(antigo))
    k32.FlushInstructionCache(h, addr, len(dados))
    return ok and n.value == len(dados)


def desvio(origem, destino, tamanho):
    return b"\xE9" + struct.pack("<i", destino - (origem + 5)) + b"\x90" * (tamanho - 5)


def pasta_do_client(h):
    buf = ctypes.create_unicode_buffer(1024)
    n = W.DWORD(1024)
    if not k32.QueryFullProcessImageNameW(h, 0, buf, ctypes.byref(n)):
        return None
    return os.path.dirname(buf.value)


AQUI = os.path.dirname(os.path.abspath(sys.argv[0] if __name__ == "__main__" else __file__))
if os.path.basename(AQUI).lower() == "wbot_app":     # v3.5: os .py ficam nesta pasta; a do WBOT (ui/, WBOT.bat) e a de cima
    AQUI = os.path.dirname(AQUI)


def _lua_mtime(pasta):
    try:
        if os.path.isfile(os.path.join(pasta, "ui", "frm_wbot.xml")):
            return os.path.getmtime(os.path.join(pasta, "ui", "frm_wbot.lua"))
    except OSError:
        pass
    return None


def pasta_dos_arquivos(pasta_client):
    """Onde estao ui/frm_wbot.xml e ui/frm_wbot.lua de UM client.
    v2.155: cada client usa a ui/ da PROPRIA pasta quando ela tem o WBOT (igual ou mais novo que o da pasta deste
    script). Antes era sempre a pasta do script: com clients de pastas diferentes, o WBOT.bat de uma pasta fechava o
    ajudante da outra e refazia o patch do client de la com a ui/ errada (Lua, config e arquivos do time em outra
    pasta: o WBOT "parava" naquele client). Sem WBOT na pasta do client = a pasta do script (WBOT extraido a parte)."""
    mc = _lua_mtime(pasta_client) if pasta_client else None
    ma = _lua_mtime(AQUI)
    if mc is not None and (ma is None or mc >= ma - 2):
        return pasta_client
    if ma is not None:
        return AQUI
    return pasta_client


def caminho_curto(caminho):
    """Nome curto 8.3 do Windows (so ASCII, sem espacos): o dofile do jogo recebe o caminho dentro do XML, que passa
    por conversao de pagina de codigo; acentos (ex.: "Area de Trabalho" com acento) podiam quebrar o caminho."""
    try:
        buf = ctypes.create_unicode_buffer(1024)
        n = ctypes.windll.kernel32.GetShortPathNameW(caminho, buf, 1024)
        if 0 < n < 1024 and all(ord(ch) < 128 for ch in buf.value):
            return buf.value
    except Exception:
        pass
    return caminho


def xml_da_janela(pasta, so_carregador=False, sufixo=""):
    """frm_wbot.xml para o oficial. O <Script file> nao acha o .lua solto (o oficial procura no data.evp; 1o teste:
    a UI carregou, mas o Lua nao), entao o Lua entra por dofile (le do disco) no 1o OnUpdate do widget do WBOT, que
    em seguida abre a janela."""
    # 1o a pasta onde o WBOT foi extraido (ui/ ao lado deste script); se nao tiver, a ui/ da pasta do client
    base = pasta_dos_arquivos(pasta)
    caminho = os.path.join(base, "ui", "frm_wbot.xml")
    try:
        x = open(caminho, "rb").read()
    except OSError:
        return None, caminho
    lua = os.path.join(base, "ui", "frm_wbot.lua")
    if not os.path.isfile(lua):
        return None, lua
    lua = caminho_curto(lua).replace(os.sep, "/")
    x = re.sub(rb'<Script file="frm_wbot[.]lua"\s*/>', b"", x)
    # v2.243: a marca "ja rodei" fica no proprio widget. Antes era a global WBOT_TENTOU<sufixo>, com o sufixo fixo do
    # patch: so o 1o -wbotr/Reset depois de abrir o WBOT.bat recarregava (log do time do Char30 23/12 16:05:56)
    # uiSendTestEvent("WBOTx") = aviso de etapa para o patch (A = OnUpdate rodou, B = dofile ok, E = erro, D = abriu)
    # A janela fica dentro do conteiner wbWBot (raiz unica do documento): o Lua a acha por WBOT_FORM_OBJ.
    carrega = ('<Widget Location="-1,-1,1,1" Name="wtWBotCarrega%s"><Scripts><OnUpdate>'
               'if not self.WBotFeito then self.WBotFeito = 1; uiSendTestEvent("WBOTA"); '
               'if WBOT_FORM_OBJ then WBOT_FORM_OBJ:Hide() end; '
               'WBOT_FORM_OBJ = SAPI.GetChild(SAPI.GetParent(self), "frmWBot"); '
               'WBOT_TICK_OBJ = SAPI.GetChild(SAPI.GetParent(self), "wtWBotTick"); '
               'local ok, err = pcall(dofile, "%s"); '
               'if ok then uiSendTestEvent("WBOTB") else uiSendTestEvent("WBOTE" .. tostring(err)) end; '
               'if WBOT_Alternar then uiSendTestEvent("WBOTD"); WBOT_Alternar() end end'
               '</OnUpdate></Scripts></Widget>' % (sufixo, lua)).encode("utf-8")
    # o carregador do pushstring (0xc92f60 -> 0xc91fe0) trata o 1o no do documento (e os irmaos) como widget, filho
    # da camada atual. Com <Ui>/<Layer> em volta nada era criado, e o leitor recusa mais de uma raiz (testes de
    # 14/11). Raiz unica = um conteiner invisivel com os widgets do WBOT dentro.
    abre = (b'<Widget Location="0,0,1,1" Name="wbWBot%s" ClipChildren="false" MouseEvent="false" Pick="false" '
            b'Show="true">' % sufixo.encode())
    if so_carregador:
        return abre + carrega + b"</Widget>\x00", caminho
    i, j = x.find(b'<Layer Name="layWorld"'), x.rfind(b"</Layer>")
    if i < 0 or j < 0:
        return None, caminho + " (<Layer> not found)"
    i = x.index(b">", i) + 1
    return abre + x[i:j].strip() + b"\r\n" + carrega + b"</Widget>\x00", caminho


def xml_interface(pasta):
    """-interface (v1.30) antes do Lua do WBOT estar carregado: so o widget que faz o dofile do frm_wbot.lua (sem
    abrir nem criar a janela) e chama INTERFACE_Aplicar. Depois o Lua do WBOT pega o -interface no chat."""
    lua = os.path.join(pasta_dos_arquivos(pasta), "ui", "frm_wbot.lua")
    if not os.path.isfile(lua):
        return None
    lua = caminho_curto(lua).replace(os.sep, "/")
    return ('<Widget Location="0,0,1,1" Name="wbWBotIface" ClipChildren="false" MouseEvent="false" Pick="false" '
            'Show="true"><Widget Location="-1,-1,1,1" Name="wtWBotIface"><Scripts><OnUpdate>self:Hide(); '
            'if not INTERFACE_Aplicar then local ok, err = pcall(dofile, "%s"); '
            'if not ok then uiClientMsg("WBOT: " .. tostring(err), true) end end; '
            'if INTERFACE_Aplicar then INTERFACE_Aplicar() end'
            '</OnUpdate></Scripts></Widget></Widget>\x00' % lua).encode("utf-8")


MARCA_INTERFACE = b"INTERFACE_PADRAO"   # inicio da cave do antigo INTERFACE v1.0 (interface_oficial.py)


def chat_livre(h, p):
    """Chat sem desvio, ou desviado so pelo antigo INTERFACE v1.0: o WBOT (v1.30+) ja faz o -interface e pode trocar
    esse desvio pelo dele (o codigo original do chat e conhecido: p["chat_orig"])."""
    atual = ler(h, p["chat"], len(p["chat_orig"]))
    if atual == p["chat_orig"]:
        return True
    if atual and atual[:1] == bytes([0xE9]):     # jmp
        alvo = p["chat"] + 5 + struct.unpack("<i", atual[1:5])[0]
        return ler(h, alvo - len(MARCA_INTERFACE), len(MARCA_INTERFACE)) == MARCA_INTERFACE
    return False


# v2.46 -wcam: camera livre do client oficial. O CCamera tem a opcao "FreeXXX" ([camera] do client_user.ini,
# bool em [cam+0x48]; o Nimbus ja traz FreeXXX = true no ini padrao): ligada, o scroll (zoom) fica sem
# MinDistance/MaxDistance e o giro vertical sem trava (client de 17/11: 0x85b5d0 zoom, 0x85b6c0 giro). O ponteiro
# global do CCamera e o "mov ecx,[cam]" da chamada do giro: "push eax; push ecx; mov ecx,[cam]; push edi; push esi;
# call giro" (giro comeca com "cmp dword [ecx+0x4c],0; fild [esp+0xc]").
CAM_GIRO = bytes.fromhex("83794c00db44240c")
def camera_de(h, p):
    """Endereco do ponteiro global do CCamera (0 = nao achou)."""
    if "cam" in p and "cam_site" not in p:
        return p["cam"]               # v2.286: ja procurada por quem chamou (client de 2023: KeyError no 2o WBOT.bat)
    if "cam" in p:
        site = ler(h, p["cam_site"], 10)
        if site == bytes.fromhex("50518b0d") + struct.pack("<I", p["cam"]) + bytes.fromhex("5756"):
            return p["cam"]
    if "chat" not in p:
        return 0                      # Nimbus: a camera ja e livre pelo client_user.ini (FreeXXX = true)
    img = b"".join(ler(h, a, 0x10000) or bytes(0x10000) for a in range(0x401000, 0x1000000, 0x10000))
    for m in re.finditer(rb"\x50\x51\x8b\x0d(....)\x57\x56\xe8(....)", img, re.S):
        alvo = 0x401000 + m.end() + struct.unpack("<i", m.group(2))[0]
        if img[alvo - 0x401000:alvo - 0x401000 + 8] == CAM_GIRO:
            return struct.unpack("<I", m.group(1))[0]
    return 0


def qual_client(h):
    for p in (NIMBUS, OFICIAL, OFICIAL_2026, OFICIAL_6403):
        if all(ler(h, a, len(s)) == s for a, s in p["assinaturas"].items()):
            return p
    return None


def aplicar(pid):
    """v2.286: um client com problema nao fecha mais o WBOT.bat para os outros."""
    try:
        return _aplicar(pid)
    except Exception as e:
        import traceback
        onde = traceback.extract_tb(e.__traceback__)[-1]
        return f"error: {e!r} in {onde.name} line {onde.lineno} (send this line to the WBOT author)"


def _aplicar(pid):
    h = k32.OpenProcess(0x0438, False, pid)
    if not h:
        erro = ctypes.get_last_error()
        if erro == 5:
            return "no access (error 5): this client runs as administrator, run WBOT.bat as administrator too"
        return f"no access (error {erro})"
    try:
        p = qual_client(h)
        if p is not None:
            p = com_mundo(h, com_fila(h, com_time(h, dict(p, cam=camera_de(h, p)))))
        if p is None:
            atual = ler(h, NIMBUS["teste"], 8)
            if atual is None or atual == b"\0" * 8:
                return "still loading"
            return "not a supported client"
        atual = ler(h, p["teste"], len(UI_TESTE_ORIG))
        if atual[:1] == b"\xE9":
            if "--chat" in sys.argv and "chat" in p:
                return reaplicar_chat(h, p)
            if "chat" in p:
                # oficial ja com o patch: refaz os desvios com o frm_wbot.xml/.lua atuais do disco; o "-wbotr" no
                # chat recarrega a janela e o Lua (num conteiner com nome novo, para nao repetir o anterior)
                cave, r = reaplicar_diag(h, p, False, str(int(time.time()) % 1000000))
                if r != "ok":
                    return f"update failed: {r}"
                return (f"updated {p['nome']} client (code at {cave:#x}): type -wbotr in chat to reload WBOT "
                        f"(or -wbot if the window was never opened)")
            if marca_do_client(h, p) != PATCH_VER:
                return reaplicar_nimbus(h, p)
            return f"already patched ({p['nome']})"
        # v1.32: client com o desvio do antigo INTERFACE v1.0 no chat era recusado aqui (o -wbot nunca abria)
        if atual != UI_TESTE_ORIG or ("chat" in p and not chat_livre(h, p)):
            return "not a supported client (unexpected bytes)"
        xml = None
        if "chat" in p:
            pasta = pasta_do_client(h)
            xml, caminho = xml_da_janela(pasta or "")
            if xml is None:
                return f"official client: {caminho} not found (copy ui/frm_wbot.xml and ui/frm_wbot.lua)"
        xi = xml_interface(pasta or "") if xml else None
        cave = k32.VirtualAllocEx(h, None, 0x1000 + (len(xml) if xml else 0) + (len(xi) if xi else 0), 0x3000, 0x40)
        if not cave:
            return f"VirtualAllocEx failed ({ctypes.get_last_error()})"
        flag, diag = cave + 0xFF0, cave + 0xE00
        a = Asm(cave)
        ini_tab = montar_tab(a, p, diag, (cave + 0x1000) if xml else None)
        xi_addr = cave + 0x1000 + len(xml) if (xml and xi) else None
        ini_chat = montar_chat(a, p, cave + 0x1000, flag, xi_addr) if xml else None
        ini_conv = montar_convite(a, p, diag) if p.get("convite") else None
        codigo = a.bytes()
        if len(codigo) > 0xE00:
            return "code too big"
        if not escrever(h, cave, codigo) or not escrever(h, diag, bytes(0x200)) or not escrever(h, diag + 0x1C0, PATCH_VER):
            return "failed to write the code"
        if xml and not escrever(h, cave + 0x1000, xml):
            return "failed to write the window xml"
        if xi_addr and not escrever(h, xi_addr, xi):
            return "failed to write the -interface xml"
        if ini_chat and not escrever(h, p["chat"], desvio(p["chat"], ini_chat, len(p["chat_orig"]))):
            return "failed to write the chat hook"
        if ini_conv and not escrever(h, p["convite"], desvio(p["convite"], ini_conv, len(p["convite_orig"]))):
            return "failed to write the team invite hook"
        if not escrever(h, p["teste"], desvio(p["teste"], ini_tab, len(UI_TESTE_ORIG))):
            return "failed to write the TAB hook"
        por_fila(h, p, diag)   # v2.77
        por_login(h, p, diag)  # v2.144
        por_mundo(h, p, diag)  # v2.162
        por_jogo(h, p, diag)   # v2.185
        por_saida(h, p, diag)  # v2.225
        por_login_nimbus(h, p, diag)   # v2.210
        extra = ' (type -wbot in chat to load the window, -interface for the default settings)' if xml else ""
        return f"patched {p['nome']} client (code at {cave:#x}){extra}"
    finally:
        k32.CloseHandle(h)


# v2.63: marca da versao do patch (diag+0x1C0). Um ajudante antigo ainda aberto (um --esperar por abertura de client)
# aplicava o patch velho num client novo e o WBOT.bat novo via "already patched" e nao trocava (Nimbus sem o sair do
# time da v2.62). Agora: patch sem esta marca = refeito; e o ajudante novo fecha os ajudantes antigos.
PATCH_VER = b"WBOTP3600"


def marca_do_client(h, p):
    b = ler(h, p["teste"], 5)
    if not b or b[:1] != b"\xE9":
        return None
    cave = p["teste"] + 5 + struct.unpack("<i", b[1:5])[0]
    return ler(h, cave + 0xE00 + 0x1C0, len(PATCH_VER))


def reaplicar_nimbus(h, p):
    """Nimbus (sem desvio do chat) com patch antigo: refaz o desvio do TAB e o do convite num cave novo.
    p ja vem do aplicar com a camera e o com_time."""
    cave = k32.VirtualAllocEx(h, None, 0x1000, 0x3000, 0x40)
    if not cave:
        return f"VirtualAllocEx failed ({ctypes.get_last_error()})"
    diag = cave + 0xE00
    a = Asm(cave)
    ini_tab = montar_tab(a, p, diag)
    ini_conv = montar_convite(a, p, diag) if p.get("convite") else None
    if len(a.bytes()) > 0xE00:
        return "code too big"
    ok = (escrever(h, cave, a.bytes()) and escrever(h, diag, bytes(0x200))
          and escrever(h, diag + 0x1C0, PATCH_VER)
          and escrever(h, p["teste"], desvio(p["teste"], ini_tab, len(UI_TESTE_ORIG))))
    if ok and ini_conv:
        ok = escrever(h, p["convite"], desvio(p["convite"], ini_conv, len(p["convite_orig"])))
    if ok:
        por_login_nimbus(h, p, diag)   # v2.210
    return f"updated {p['nome']} client (code at {cave:#x})" if ok else "update failed: write"


def reaplicar_chat(h, p):
    """Troca so o desvio do chat por uma versao nova (client que ja tem o patch).
    --so-lua: a janela ja foi carregada sem o Lua; o proximo "-wbot" carrega so o widget que faz o dofile."""
    p = com_time(h, dict(p, cam=camera_de(h, p)))
    xml, caminho = xml_da_janela(pasta_do_client(h) or "", "--so-lua" in sys.argv)
    if xml is None:
        return f"{caminho} not found"
    xi = xml_interface(pasta_do_client(h) or "") or b""
    cave = k32.VirtualAllocEx(h, None, 0x1000 + len(xml) + len(xi), 0x3000, 0x40)
    if not cave:
        return f"VirtualAllocEx failed ({ctypes.get_last_error()})"
    flag = cave + 0xFF0
    a = Asm(cave)
    ini = montar_chat(a, p, cave + 0x1000, flag, (cave + 0x1000 + len(xml)) if xi else None)
    if not (escrever(h, cave, a.bytes()) and escrever(h, flag, bytes(16)) and escrever(h, cave + 0x1000, xml)
            and (not xi or escrever(h, cave + 0x1000 + len(xml), xi))):
        return "failed to write"
    if not escrever(h, p["chat"], desvio(p["chat"], ini, len(p["chat_orig"]))):
        return "failed to write the chat hook"
    return f"chat hook replaced (flag at {flag:#x})"


def login_do_patch_antigo(h, p):
    """v2.149: layLogin (diag+0x100) e UiLayerLogin (diag+0x104) do patch que esta no client agora. O gancho da tela
    de login so grava ao ENTRAR na tela: com o WBOT.bat aberto de novo e o client ja no login, o patch novo ficava sem
    o UiLayerLogin e o "WBOTG" nao lia a senha (teste do usuario: "Save password" nao salvava)."""
    b = ler(h, p["teste"], 5)
    if not b or b[:1] != b"\xE9":
        return None
    cave = p["teste"] + 5 + struct.unpack("<i", b[1:5])[0]
    v = ler(h, cave + 0xE00 + 0x100, 8)
    if not v or v == bytes(8):
        return None
    return v


def queda_do_patch_antigo(h, p):
    """v2.232: o client esta parado na caixa "Connection interrupted" do jogo? (contadores do patch de agora: caixa
    diag+0x1D8 maior que os OK que foram ao login diag+0x1E8, e a tela ainda e a do jogo). O patch refeito pelo WBOT.bat
    comeca zerado e perderia essa queda."""
    b = ler(h, p["teste"], 5)
    if not b or b[:1] != b"\xE9" or not p.get("jogo_vt"):
        return False
    d = p["teste"] + 5 + struct.unpack("<i", b[1:5])[0] + 0xE00

    def u(ad):
        v = ler(h, ad, 4)
        return struct.unpack("<I", v)[0] if v and len(v) == 4 else 0
    if not (ler(h, d + 0x1C0, 5) == b"WBOTP" and 0 <= u(d + 0x1E8) < u(d + 0x1D8) < 1000):
        return False
    g = u(p["app"])
    g = u(g + 4) if g else 0
    t = u(g + 0x60) if g else 0
    return bool(t) and u(t) == p["jogo_vt"]


def reaplicar_diag(h, p, so_lua, sufixo):
    """Refaz os dois desvios (TAB com diagnostico + chat) num client que ja tem o patch. Devolve o endereco do diag."""
    p = com_mundo(h, com_fila(h, com_time(h, dict(p, cam=camera_de(h, p)))))
    xml, caminho = xml_da_janela(pasta_do_client(h) or "", so_lua, sufixo)
    if xml is None:
        return None, f"{caminho} not found"
    xi = xml_interface(pasta_do_client(h) or "") or b""
    cave = k32.VirtualAllocEx(h, None, 0x1000 + len(xml) + len(xi), 0x3000, 0x40)
    if not cave:
        return None, f"VirtualAllocEx failed ({ctypes.get_last_error()})"
    flag, diag = cave + 0xFF0, cave + 0xE00
    herdado = login_do_patch_antigo(h, p)   # v2.149
    na_caixa = queda_do_patch_antigo(h, p)  # v2.232
    a = Asm(cave)
    ini_tab = montar_tab(a, p, diag, cave + 0x1000)
    ini_chat = montar_chat(a, p, cave + 0x1000, flag, (cave + 0x1000 + len(xml)) if xi else None)
    ini_conv = montar_convite(a, p, diag) if p.get("convite") else None
    if len(a.bytes()) > 0xE00:
        return None, "code too big"
    ok = (escrever(h, cave, a.bytes()) and escrever(h, diag, bytes(0x200)) and escrever(h, diag + 0x1C0, PATCH_VER)
          and escrever(h, flag, bytes(16))
          and escrever(h, cave + 0x1000, xml) and (not xi or escrever(h, cave + 0x1000 + len(xml), xi))
          and escrever(h, p["chat"], desvio(p["chat"], ini_chat, len(p["chat_orig"])))
          and escrever(h, p["teste"], desvio(p["teste"], ini_tab, len(UI_TESTE_ORIG))))
    if ok and ini_conv:
        ok = escrever(h, p["convite"], desvio(p["convite"], ini_conv, len(p["convite_orig"])))
    if ok and herdado:
        escrever(h, diag + 0x100, herdado)
    if ok and na_caixa:
        escrever(h, diag + 0x1D8, struct.pack("<I", 1))
    if ok:
        por_fila(h, p, diag)   # v2.77
        por_login(h, p, diag)  # v2.144
        por_mundo(h, p, diag)  # v2.162
        por_jogo(h, p, diag)   # v2.185
        por_saida(h, p, diag)  # v2.225
    return cave, ("ok" if ok else "failed to write")


def clients():
    saida = subprocess.run(["tasklist", "/FI", "IMAGENAME eq client.exe", "/FO", "CSV", "/NH"],
                           capture_output=True, text=True, errors="replace").stdout
    return [p for p in (int(l.split('","')[1]) for l in saida.splitlines() if l.startswith('"client.exe"')) if vivo(p)]


def vivo(pid):
    """v3.18 (Char6 30/12 22:24): client travado e encerrado fica minutos na lista do Windows, ja morto. Contado como
    aberto, o WBOT.bat novo o esperava "carregar" para sempre e nao atendia nenhum outro ("WBOT.bat is closed")."""
    h = k32.OpenProcess(0x1000, False, pid)      # PROCESS_QUERY_LIMITED_INFORMATION
    if not h:
        return True                              # sem acesso (administrador): o aplicar() explica
    try:
        v = W.DWORD()
        return not k32.GetExitCodeProcess(h, ctypes.byref(v)) or v.value == 259
    finally:
        k32.CloseHandle(h)


# ===== v1.71: clique direito no centro da tela (pegar objeto de quest) =====
# O Lua chama uiSendTestEvent("WBOTC") com o personagem em cima do objeto; o patch so soma 1 em diag['C'-'A']
# (cave+0xE02). Este programa fica aberto, confere o contador de cada client e, quando sobe, manda a janela daquele
# client um clique direito no centro da area do jogo (PostMessage: nao mexe no mouse do jogador; vale com varios
# clients abertos). O clique direito num objeto e o mesmo "abrir" do jogador.
u32 = ctypes.WinDLL("user32", use_last_error=True)
u32.PostMessageW.argtypes = [W.HWND, W.UINT, W.WPARAM, W.LPARAM]
u32.GetClientRect.argtypes = [W.HWND, ctypes.POINTER(W.RECT)]
u32.GetWindowThreadProcessId.argtypes = [W.HWND, ctypes.POINTER(W.DWORD)]
u32.IsWindowVisible.argtypes = [W.HWND]
u32.IsHungAppWindow.argtypes = [W.HWND]
_ENUM = ctypes.WINFUNCTYPE(W.BOOL, W.HWND, W.LPARAM)


def janela_do_pid(pid):
    """janela visivel de maior area do processo (a do jogo)."""
    achadas = []

    def cb(hwnd, _):
        p = W.DWORD()
        u32.GetWindowThreadProcessId(hwnd, ctypes.byref(p))
        if p.value == pid and u32.IsWindowVisible(hwnd):
            r = W.RECT()
            u32.GetClientRect(hwnd, ctypes.byref(r))
            achadas.append(((r.right - r.left) * (r.bottom - r.top), hwnd, r.right - r.left, r.bottom - r.top))
        return True

    u32.EnumWindows(_ENUM(cb), 0)
    if not achadas:
        return None
    achadas.sort(reverse=True)
    return achadas[0][1:]


u32.ClientToScreen.argtypes = [W.HWND, ctypes.POINTER(W.POINT)]
u32.GetCursorPos.argtypes = [ctypes.POINTER(W.POINT)]
u32.SetForegroundWindow.argtypes = [W.HWND]
u32.GetForegroundWindow.restype = W.HWND
u32.IsIconic.argtypes = [W.HWND]
u32.ShowWindow.argtypes = [W.HWND, ctypes.c_int]
u32.AttachThreadInput.argtypes = [W.DWORD, W.DWORD, W.BOOL]
u32.keybd_event.argtypes = [W.BYTE, W.BYTE, W.DWORD, ctypes.c_size_t]
u32.VkKeyScanW.argtypes = [W.WCHAR]
u32.VkKeyScanW.restype = ctypes.c_short
u32.MapVirtualKeyW.argtypes = [W.UINT, W.UINT]
u32.MapVirtualKeyW.restype = W.UINT
u32.GetKeyState.argtypes = [ctypes.c_int]
u32.GetKeyState.restype = ctypes.c_short
u32.mouse_event.argtypes = [W.DWORD, W.DWORD, W.DWORD, W.DWORD, ctypes.c_size_t]
u32.BringWindowToTop.argtypes = [W.HWND]


def _frente(hwnd):
    """traz a janela para a frente (o Windows so deixa quem esta na frente: truque do ALT + AttachThreadInput)."""
    if u32.IsIconic(hwnd):
        u32.ShowWindow(hwnd, 9)                     # SW_RESTORE
    fg = u32.GetForegroundWindow()
    if fg == hwnd:
        return
    u32.keybd_event(0x12, 0, 0, 0)                  # ALT
    u32.keybd_event(0x12, 0, 2, 0)
    t1 = u32.GetWindowThreadProcessId(fg, None) if fg else 0
    t2 = u32.GetWindowThreadProcessId(hwnd, None)
    if t1 and t1 != t2:
        u32.AttachThreadInput(t1, t2, True)
    u32.BringWindowToTop(hwnd)
    u32.SetForegroundWindow(hwnd)
    if t1 and t1 != t2:
        u32.AttachThreadInput(t1, t2, False)


u32.SendMessageW.argtypes = [W.HWND, W.UINT, W.WPARAM, W.LPARAM]
u32.ChildWindowFromPointEx.argtypes = [W.HWND, W.POINT, W.UINT]
u32.ChildWindowFromPointEx.restype = W.HWND
u32.MapWindowPoints.argtypes = [W.HWND, W.HWND, ctypes.POINTER(W.POINT), W.UINT]


def _janela_no_ponto(hwnd, pt):
    """a janela filha mais funda debaixo do ponto (coordenadas da area cliente de hwnd); devolve (janela, ponto nela)."""
    atual, p = hwnd, W.POINT(pt.x, pt.y)
    for _ in range(8):
        filho = u32.ChildWindowFromPointEx(atual, p, 0x0001 | 0x0004)   # CWP_SKIPINVISIBLE | CWP_SKIPTRANSPARENT
        if not filho or filho == atual:
            break
        q = W.POINT(p.x, p.y)
        u32.MapWindowPoints(atual, filho, ctypes.byref(q), 1)
        atual, p = filho, q
    return atual, p


def clicar_centro(pid):
    """v1.73: o clique do UOPilot (desmontado: uopilot.exe UPX 3.03 NRV2E, rotina em 0x5032a5/0x557def): na janela debaixo
    do ponto, em segundo plano, sem mexer no cursor:
      SendMessage WM_SETCURSOR(hwnd, MAKELONG(HTCLIENT, WM_MOUSEMOVE)); PostMessage WM_MOUSEMOVE(0, xy);
      SendMessage WM_SETCURSOR(..., WM_RBUTTONDOWN); PostMessage WM_RBUTTONDOWN(MK_RBUTTON, xy);
      SendMessage WM_SETCURSOR(..., WM_RBUTTONUP); PostMessage WM_RBUTTONUP(0, xy).
    A v1.71 nao mandava o WM_SETCURSOR (o jogo nao atualizava o que esta debaixo do cursor)."""
    return clicar_em(pid, None, None, "R")


def clicar_em(pid, x, y, botao):
    """v1.77: clique (botao "R" direito / "L" esquerdo) na posicao x,y da area do jogo (None = centro), do jeito do
    UOPilot (WM_SETCURSOR antes de cada mensagem). x,y = coordenadas da UI do jogo (= pixels da area cliente)."""
    j = janela_do_pid(pid)
    if j is None:
        return False
    top, w, hgt = j
    if w <= 0 or hgt <= 0:
        return False
    if x is None:
        x, y = w // 2, hgt // 2
    alvo, p = _janela_no_ponto(top, W.POINT(int(x), int(y)))
    lp = ((p.y & 0xFFFF) << 16) | (p.x & 0xFFFF)
    if botao == "L":
        seq = ((0x0200, 0), (0x0201, 0x0001), (0x0202, 0))       # MOVE, LBUTTONDOWN (MK_LBUTTON), LBUTTONUP
    else:
        seq = ((0x0200, 0), (0x0204, 0x0002), (0x0205, 0))       # MOVE, RBUTTONDOWN (MK_RBUTTON), RBUTTONUP
    for msg, wp in seq:
        # v2.277: com limite de tempo (client carregando ou travado segurava os cliques de todos os outros)
        r = ctypes.c_size_t()
        u32.SendMessageTimeoutW(W.HWND(alvo), W.UINT(0x0020), W.WPARAM(alvo), W.LPARAM((msg << 16) | 1),   # WM_SETCURSOR, HTCLIENT
                                W.UINT(0x0002), W.UINT(400), ctypes.byref(r))
        u32.PostMessageW(alvo, msg, wp, lp)
        time.sleep(0.05 if msg == 0x0200 else 0.08)
    return True


def clicar_centro_real(pid):
    """v1.72: clique direito REAL (o jogo ignorou o PostMessage da v1.71): janela na frente, cursor no centro da area
    do jogo, botao direito, e volta o cursor e a janela de antes. Reserva (--clique-real)."""
    j = janela_do_pid(pid)
    if j is None:
        return False
    hwnd, w, hgt = j
    antes_fg = u32.GetForegroundWindow()
    antes = W.POINT()
    u32.GetCursorPos(ctypes.byref(antes))
    _frente(hwnd)
    time.sleep(0.12)
    pt = W.POINT(w // 2, hgt // 2)
    u32.ClientToScreen(hwnd, ctypes.byref(pt))
    u32.SetCursorPos(pt.x, pt.y)
    time.sleep(0.08)
    u32.mouse_event(0x0008, 0, 0, 0, 0)             # MOUSEEVENTF_RIGHTDOWN
    time.sleep(0.08)
    u32.mouse_event(0x0010, 0, 0, 0, 0)             # MOUSEEVENTF_RIGHTUP
    time.sleep(0.12)
    u32.SetCursorPos(antes.x, antes.y)
    if antes_fg and antes_fg != hwnd:
        _frente(antes_fg)
    return True


def diag_do_client(pid):
    """(handle, endereco do contador 'C') de um client ja com o patch, ou None."""
    h = k32.OpenProcess(0x0438, False, pid)
    if not h:
        return None
    p = qual_client(h)
    if p is None:
        k32.CloseHandle(h)
        return None
    b = ler(h, p["teste"], 5)
    if not b or b[:1] != b"\xE9":
        k32.CloseHandle(h)
        return None
    cave = p["teste"] + 5 + struct.unpack("<i", b[1:5])[0]      # montar_tab fica no inicio do cave
    return h, cave + 0xE00 + (ord("C") - ord("A"))


# v2.50 (pedido do usuario): sem limite de clients abertos. O client (game_special.ini: ExeSemaphoreName/MaxExeCount) cria
# um semaforo com MaxExeCount vagas e ocupa uma ao abrir; sem vaga, fecha. Enquanto o ajudante roda, as vagas ocupadas
# sao devolvidas. Nao mexe no client nem na memoria dele. Com o WBOT.bat fechado, vale o limite do jogo.
SEMAFORO = 'Weapons of War'
k32.OpenSemaphoreA.restype = W.HANDLE
k32.OpenSemaphoreA.argtypes = [W.DWORD, W.BOOL, ctypes.c_char_p]
k32.ReleaseSemaphore.argtypes = [W.HANDLE, ctypes.c_long, ctypes.c_void_p]


class Vagas:
    def __init__(self, nome=SEMAFORO):
        self.nome, self.h, self.avisou = nome, None, False

    def passo(self):
        """devolve quantas vagas liberou agora"""
        if not self.h:
            self.h = k32.OpenSemaphoreA(0x0002, False, self.nome.encode())   # SEMAPHORE_MODIFY_STATE
            if not self.h:
                if ctypes.get_last_error() == 5 and not self.avisou:
                    self.avisou = True
                    print("client limit: no access, run WBOT.bat as administrator too", flush=True)
                return 0
        n = 0
        while n < 100 and k32.ReleaseSemaphore(self.h, 1, None):   # cheio (o maximo): falha e para
            n += 1
        return n


class _Tee:
    """v2.171: o que sai na janela do WBOT.bat vai tambem para ui/wbot_ajudante.txt (com hora; ate 2 MB)."""

    def __init__(self, orig, arq):
        self.orig, self.arq, self.ini = orig, arq, True

    def write(self, t):
        try:
            self.orig.write(t)
        except Exception:
            pass
        try:
            if os.path.exists(self.arq) and os.path.getsize(self.arq) > 2 << 20:
                os.replace(self.arq, self.arq + ".old")
            with open(self.arq, "a", encoding="utf-8", errors="replace") as fl:
                for parte in t.splitlines(True):
                    if self.ini and parte.strip():
                        fl.write(time.strftime("%d/%m %H:%M:%S "))
                    fl.write(parte)
                    self.ini = parte.endswith("\n")
        except OSError:
            pass
        return len(t)

    def flush(self):
        try:
            self.orig.flush()
        except Exception:
            pass


def ajudante_clique(ja_feitos=()):
    if not isinstance(sys.stdout, _Tee):
        sys.stdout = _Tee(sys.stdout, os.path.join(AQUI, "ui", "wbot_ajudante.txt"))
    print("Click helper running: keep this window open (it right-clicks quest objects for the bot). Ctrl+C to quit.",
          flush=True)
    vistos = {}      # pid -> [handle, endereco, ultimo valor]
    prox_busca = 0
    login = wbot_login.Gerente(sys.modules[__name__])   # v2.180: login automatico (wbot_login.py)
    vagas = Vagas()   # v2.50
    sits = {}         # v2.96: pid -> {"info": (G, desl) / False, "nome": bytes, "pastas": [...]}
    sit_seq, prox_sit = 0, 0
    global _VIGIA
    _VIGIA = VigiaSaida()          # v2.225
    cliques = Cliques()            # v2.277
    DiarioInternet().start()       # v3.16
    while True:
        agora = time.time()
        if vagas.passo():
            print("client limit released (you can open more clients)", flush=True)
        if agora >= prox_busca:
            prox_busca = agora + 3
            if login.busca_rapida():
                prox_busca = agora + 0.5     # v2.170: client novo do "+ Open": aplica antes da tela de login abrir
            atuais = set(clients())
            for pid in list(vistos):
                if pid not in atuais:
                    _VIGIA.alvos.pop(pid, None)
                    h0 = vistos.pop(pid)[0]
                    if pid in login.cli:     # v2.225: como terminou (o wbot_login decide se reabre)
                        login.cli[pid].fim = codigo_saida(h0)
                    k32.CloseHandle(h0)
            # v1.75: o patch pode ter sido refeito (WBOT.bat de novo / -wbotr = cave novo): segue o contador novo
            for pid in list(vistos):
                d = diag_do_client(pid)
                if d and d[1] != vistos[pid][1]:
                    _VIGIA.alvos.pop(pid, None)
                    k32.CloseHandle(vistos[pid][0])
                    vistos[pid] = _estado(d)
                    print(pid, "patch changed, following the new counter", flush=True)
                elif d:
                    k32.CloseHandle(d[0])
            for pid in atuais:
                if pid not in vistos:
                    if pid not in ja_feitos and aplicar(pid).startswith("patched"):
                        print(pid, "patched (new client)", flush=True)
                    d = diag_do_client(pid)
                    if d:
                        _VIGIA.sairam.discard(pid)       # numero de processo reaproveitado
                        vistos[pid] = _estado(d)
        for pid, d in vistos.items():
            _VIGIA.alvos[pid] = (d[0], d[1] - 2 + 0x1F0)
        cliques.alvos = {pid: (d[1] - 2, d[2], d[3]) for pid, d in vistos.items()}
        try:
            login.passo(agora, {pid: (d[0], d[1] - 2) for pid, d in vistos.items()})    # v2.180
        except Exception as e:
            print("login: error", repr(e), flush=True)
        for pid, d in vistos.items():
            v = ler(d[0], d[1] - 2, 16)          # contadores A..P (C = clique direito no centro, K = clique esquerdo)
            if v is None:
                continue
            if v[15] and not d[4]:
                d[4] = soltar_chat(pid)
            if len(d) < 6:
                d.append(None)
            if v[13] != d[5]:          # v2.96: "WBOTN" = o Lua mandou o nome (texto "N<nome>" do WBOTE)
                d[5] = v[13]
                txt = (ler(d[0], d[1] - 2 + 0x10, 64) or b"").split(b"\0")[0]
                if txt.startswith(b"N") and len(txt) > 1:
                    st = sits.setdefault(pid, {})
                    if pid in login.cli:     # v2.192: a queda no jogo acha a conta pelo personagem
                        login.cli[pid].pers = txt[1:].decode("latin-1")
                    if st.get("nome") != txt[1:]:
                        st["nome"] = txt[1:]
                        st["pastas"] = sit_pastas(d[0])
                        if "info" not in st:
                            st["info"] = sit_de(d[0]) or False
                            if not st["info"]:
                                print(pid, "sit state: not available on this client", flush=True)
                        print(pid, "sit state for", txt[1:].decode("latin-1"), flush=True)
        if agora >= prox_sit:          # v2.96
            prox_sit = agora + 0.5
            sit_seq += 1
            for pid, st in list(sits.items()):
                if pid not in vistos:
                    sits.pop(pid)
                    continue
                if st.get("info") and st.get("nome"):
                    val = sit_ler(vistos[pid][0], st["info"])
                    if val is not None:
                        sit_gravar(st["pastas"], st["nome"], sit_seq, val)
                        cj = login.cli.get(pid)            # v3.8: e com o mundo no nome
                        if cj is not None and cj.mundo_jogo:
                            sit_gravar(st["pastas"], st["nome"], sit_seq, val, wbot_login.sufixo_mundo(cj.mundo_jogo))
        time.sleep(0.1)


# v2.55: no client oficial 6403 o desvio nativo do chat derrubava a conexao a cada mensagem enviada (teste do
# usuario em 29/11: sem o desvio, nao cai). O desvio so serve para a 1a carga (-wbot/-interface/-wcam antes do Lua);
# o Lua do WBOT carregado manda uiSendTestEvent("WBOTP") (contador P) e aqui o chat volta ao codigo original. O
# -wbotr passa a ir pelo uiSendTestEvent("WBOTR").
def soltar_chat(pid):
    h = k32.OpenProcess(0x0438, False, pid)
    if not h:
        return False
    try:
        p = qual_client(h)
        if p is None or "chat" not in p:
            return True
        atual = ler(h, p["chat"], len(p["chat_orig"]))
        if atual == p["chat_orig"]:
            return True
        if not atual or atual[:1] != b"\xE9":
            return True          # desvio de outro programa: nao mexe
        alvo = p["chat"] + 5 + struct.unpack("<i", atual[1:5])[0]
        if b"WCHANGE" in (ler(h, alvo - 0x40, 0x40) or b""):
            print(pid, "chat hooked by WCHANGE: not removed (WCHANGE in the chat also disconnects)", flush=True)
            return True
        if b"WMARKET1" in (ler(h, alvo - 0x40, 0x40) or b""):
            print(pid, "chat hooked by WMARKET: left for it (WMARKET removes it after its window loads)", flush=True)
            return True
        if escrever(h, p["chat"], p["chat_orig"]):
            print(pid, "WBOT loaded: chat hook removed (no more disconnects when chatting)", flush=True)
            return True
        return False
    finally:
        k32.CloseHandle(h)


# v2.96: Sync Sit Down (X) do Follow. O Lua do jogo nao diz se o personagem esta sentado; o tratador do X (evento
# SitOrStand, client de 17/11 0x877500) acha o personagem local pelo getter "mov eax,[G]; ret" e testa IsSit =
# acao atual ([[cre+0x8c0]+8], byte +8) == 2 (Sit). Achado em cada client pela assinatura do tratador (6403: G =
# 0x113c24c). O Lua manda o nome (uiSendTestEvent("WBOTEN<nome>") + "WBOTN", contador N) e aqui gravamos
# ui/wbot_sit_<nome>.txt = "seq 1/0" a cada 0,5 s.
SIT_TRATADOR = re.compile(rb"\x83\x7c\x24\x04\x02\x56\x0f\x84....\xe8(....)\x8b\xf0\x85\xf6\x0f\x84....\x83\xbe....\x00"
                          rb"\x0f\x8e....\x8b\xce\xe8....\x84\xc0\x0f\x84....\x8b\xce\xe8(....)", re.S)
SIT_ACAO = bytes.fromhex("8b410885c07501c30fb64008c3")   # mov eax,[ecx+8]; test; jne; ret; movzx eax,byte [eax+8]; ret
SIT_FIM = bytes.fromhex("33c983f8020f94c18ac1c3")         # xor ecx,ecx; cmp eax,2; sete cl; mov al,cl; ret


def sit_de(h):
    """(G, deslocamento da acao) do client, ou None se a assinatura nao bate."""
    img = b"".join(ler(h, a, 0x10000) or bytes(0x10000) for a in range(0x401000, 0x1600000, 0x10000))
    for m in SIT_TRATADOR.finditer(img):
        g = 0x401000 + m.start(1) + 4 + struct.unpack("<i", m.group(1))[0]
        f = 0x401000 + m.start(2) + 4 + struct.unpack("<i", m.group(2))[0]
        gb = img[g - 0x401000:g - 0x401000 + 6]
        fb = img[f - 0x401000:f - 0x401000 + 22]
        if gb[:1] != b"\xa1" or gb[5:6] != b"\xc3" or fb[:2] != b"\x8b\x89" or fb[6:7] != b"\xe8" or fb[11:] != SIT_FIM:
            continue
        a = f + 11 + struct.unpack("<i", fb[7:11])[0]
        if ler(h, a, len(SIT_ACAO)) != SIT_ACAO:
            continue
        return struct.unpack("<I", gb[1:5])[0], struct.unpack("<I", fb[2:6])[0]
    return None


def sit_ler(h, info):
    """1 = sentado, 0 = nao, None = nao deu para ler"""
    b = ler(h, info[0], 4)
    if not b:
        return None
    cre = struct.unpack("<I", b)[0]
    if not cre:
        return 0
    b = ler(h, cre + info[1], 4)
    am = struct.unpack("<I", b)[0] if b else 0
    if not am:
        return 0
    b = ler(h, am + 8, 4)
    ac = struct.unpack("<I", b)[0] if b else 0
    if not ac:
        return 0
    t = ler(h, ac + 8, 1)
    return None if t is None else (1 if t[0] == 2 else 0)


def sit_limpo(nome):
    return re.sub(rb"[^0-9A-Za-z]", lambda m: b"_%02x" % m.group(0)[0], nome).decode("latin-1")


def sit_pastas(h):
    """ui/ do client e ui/ do WBOT extraido (o Lua grava onde esta o frm_wbot.lua)"""
    pc = pasta_do_client(h)
    if not pc:
        return []
    ps = [os.path.join(pc, "ui")]
    pa = os.path.join(pasta_dos_arquivos(pc), "ui")
    if os.path.normcase(pa) != os.path.normcase(ps[0]):
        ps.append(pa)
    return [q for q in ps if os.path.isdir(q)]


def sit_gravar(pastas, nome, seq, valor, sfx=""):
    for q in pastas:
        arq = os.path.join(q, "wbot_sit_%s%s.txt" % (sit_limpo(nome), sfx))
        try:
            with open(arq + ".tmp", "w") as f:
                f.write("%d %d\n" % (seq, valor))
            os.replace(arq + ".tmp", arq)
        except OSError:
            try:
                with open(arq, "w") as f:
                    f.write("%d %d\n" % (seq, valor))
            except OSError:
                pass


def _estado(d):
    v = ler(d[0], d[1] - 2, 16) or bytes(16)
    return [d[0], d[1], v[2], v[10], False]


TROCADO = 77     # v3.9: codigo de saida do ajudante fechado por um mais novo (o WBOT.bat dele nao fica no "pause")


def ajudantes_velhos(procs, eu, meu_pai):
    """v3.9: o que o WBOT.bat novo fecha: [(pid, codigo de saida)], a janela (cmd.exe /c ...WBOT.bat) antes do ajudante dela.
    procs = [(pid, pai, nome, idade em s, linha de comando)]. Janela aberta pelo jogador que so digitou WBOT.bat nela (sem
    "/c") nunca e fechada: o ajudante sai com TROCADO e o .bat termina sozinho."""
    por = {p[0]: p for p in procs}

    def janela(p):
        cl = p[4].lower()
        return p[2].lower() == "cmd.exe" and "wbot.bat" in cl and re.search(r"\s/c\s", cl) and p[0] != meu_pai
    r, com_filho = [], set()
    for pid, pai, nome, _, cl in procs:
        cl = cl.lower()
        if nome.lower() in ("python.exe", "pythonw.exe") and pid != eu and "wbot_client.py" in cl and ("--esperar" in cl or "--wait" in cl):
            com_filho.add(pai)
            if pai in por and janela(por[pai]):
                r.append((pai, 0))
            r.append((pid, TROCADO))
        elif pid == eu:
            com_filho.add(pai)
    # janelas que ja tinham ficado paradas no "Press any key" (o ajudante delas foi fechado por uma versao anterior)
    r += [(p[0], 0) for p in procs if janela(p) and p[0] not in com_filho and p[3] > 10]
    return r


def fechar_ajudantes_antigos():
    """v2.63: so um ajudante: os outros wbot_client.py --esperar/--wait abertos (codigo antigo na memoria) sao fechados.
    v3.9 (pedido do usuario): e a janela do WBOT.bat antigo tambem."""
    try:
        cmd = ("$a = Get-Date; Get-CimInstance Win32_Process -Filter \"name='python.exe' or name='pythonw.exe' or name='cmd.exe'\" | "
               "ForEach-Object { \"$($_.ProcessId)`t$($_.ParentProcessId)`t$($_.Name)`t$([int]($a - $_.CreationDate).TotalSeconds)`t$($_.CommandLine)\" }")
        out = subprocess.run(["powershell", "-NoProfile", "-Command", cmd], capture_output=True, text=True,
                             errors="replace", timeout=30).stdout
    except Exception:
        return
    procs = []
    for linha in out.splitlines():
        c = linha.split("\t", 4)
        if len(c) == 5 and c[0].isdigit() and c[1].isdigit():
            procs.append((int(c[0]), int(c[1]), c[2], int(c[3]) if c[3].lstrip("-").isdigit() else 0, c[4]))
    for pid, cod in ajudantes_velhos(procs, os.getpid(), os.getppid()):
        h = k32.OpenProcess(0x0001, False, pid)   # PROCESS_TERMINATE
        if h:
            k32.TerminateProcess(h, cod)
            k32.CloseHandle(h)
            print(pid, "old WBOT window closed" if cod == 0 else "old WBOT helper closed", flush=True)


def main():
    """Aplica em TODOS os clients abertos. v1.32: antes, com --wait, saia no 1o client aplicado e os que ainda
    estavam carregando ficavam sem o patch (com muitos clients abertos, algumas contas nao abriam o -wbot).
    v1.71: com --wait, depois de aplicar fica aberto como ajudante do clique (ajudante_clique); --sem-clique sai."""
    esperar = "--esperar" in sys.argv or "--wait" in sys.argv
    if esperar:
        fechar_ajudantes_antigos()
    feitos = set()
    vagas = Vagas()
    algum = False
    while True:
        for pid in clients():
            if pid in feitos:
                continue
            r = aplicar(pid)
            if r == "still loading":
                continue
            print(pid, r, flush=True)
            feitos.add(pid)
            algum = algum or r.startswith(("patched", "already patched", "updated"))
        if esperar:
            vagas.passo()   # v2.50
        # sem nenhum client pronto, espera um abrir. v3.18: os que ainda carregam ficam com o ajudante (confere a cada 3 s)
        if not esperar or algum:
            print(f"done: {len(feitos)} client(s)", flush=True)
            if esperar and "--sem-clique" not in sys.argv:
                try:
                    ajudante_clique(feitos)
                except KeyboardInterrupt:
                    pass
            return
        time.sleep(1)


if __name__ == "__main__":
    main()
