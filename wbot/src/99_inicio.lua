-- WBOT modulo 99_inicio: Instalacao na carga (roda por ultimo).
-- (fonte: ferramentas/wbot/src; o frm_wbot.lua e gerado pelo build.py)

WBOT_ChatEstragado = WBOT_EhEmbrulho(WBOT_ChatOriginal)   -- original estragado de uma carga antiga  --@carga-anterior: le o valor deixado pela carga anterior (-wbotr)
if WBOT_ChatEstragado then WBOT_ChatOriginal = nil end
WBOT_InstalarChat()
if WBOT_ChatEstragado and WBOT_ChatOriginal == nil then WBOT_ConsertarChat() end
