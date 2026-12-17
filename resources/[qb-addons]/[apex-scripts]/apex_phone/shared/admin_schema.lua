-- ------------------------------------------------------------
-- PAINEL ADMIN: definicoes do telemovel que o painel pode mudar (lista branca, 2026-10-03)
-- Cada linha e um caminho dentro de Config. O servidor so aceita estes caminhos, valida o tipo e os
-- limites, guarda em apex_phone_admin ('settings') e aplica no Config do servidor e de todos os clientes
-- (GlobalState 'apex_phone:settings'). Os textos sao a fonte em portugues: a NUI traduz.
--   type: bool | int | num | text | select      group: separador do painel
--   restart = true: so vale para quem entrar depois (o valor e lido no arranque)
-- ------------------------------------------------------------
AdminSchema = {
    groups = {
        { id = 'general', label = 'Geral',          icon = 'gear' },
        { id = 'calls',   label = 'Chamadas',       icon = 'phone' },
        { id = 'number',  label = 'Número e SIM',   icon = 'sim' },
        { id = 'sim',     label = 'SIM e linhas',   icon = 'sim' },   -- eSIM (2026-10-04, server/sim.lua)
        { id = 'social',  label = 'Redes e extras', icon = 'users' },
        { id = 'limits',  label = 'Limites',        icon = 'gauge' },
    },
    settings = {
        { path = 'DefaultLanguage', group = 'general', type = 'select', label = 'Idioma das contas novas',
          options = { 'en' } },
        { path = 'DefaultTheme', group = 'general', type = 'select', label = 'Tema das contas novas', options = { 'light', 'dark', 'auto' } },
        { path = 'Scale', group = 'general', type = 'num', label = 'Tamanho do telemóvel no ecrã', min = 0.4, max = 1.2, step = 0.01 },
        { path = 'AllowWalking', group = 'general', type = 'bool', label = 'Andar com o telemóvel aberto' },
        { path = 'ShowCursor', group = 'general', type = 'bool', label = 'Mostrar o ponteiro do rato' },
        { path = 'BlockWhenDead', group = 'general', type = 'bool', label = 'Bloquear o telemóvel quando morto' },
        { path = 'RequireItem', group = 'general', type = 'bool', label = 'Precisa do item do telemóvel no inventário' },
        { path = 'PeekSeconds', group = 'general', type = 'int', label = 'Segundos da pré-visualização de avisos', min = 1, max = 15 },
        { path = 'AutoMails', group = 'general', type = 'bool', label = 'Emails automáticos do servidor' },

        { path = 'AutoOpenOnCall', group = 'calls', type = 'bool', label = 'Abrir o telemóvel ao receber uma chamada' },
        { path = 'CallTimeout', group = 'calls', type = 'int', label = 'Segundos a tocar antes de não atendida', min = 5, max = 120 },
        { path = 'UseVoice', group = 'calls', type = 'bool', label = 'Voz nas chamadas' },
        { path = 'ServiceCooldown', group = 'calls', type = 'int', label = 'Segundos entre pedidos a serviços', min = 0, max = 3600 },

        { path = 'NumberPrefix', group = 'number', type = 'text', label = 'Indicativo mostrado antes do número', max = 8 },
        { path = 'AllowSimSwap', group = 'number', type = 'bool', label = 'Permitir trocar de SIM' },
        { path = 'SyncNumberToCharInfo', group = 'number', type = 'bool', label = 'Escrever o número no framework' },

        -- eSIM: Config.Sim (server/sim.lua lê-o a cada uso; mudar aqui vale logo e os telemóveis ligados recebem 'sim:changed')
        { path = 'Sim.required', group = 'sim', type = 'bool', label = 'Exigir um eSIM para ter número' },
        { path = 'Sim.maxLines', group = 'sim', type = 'int', label = 'Números por telemóvel', min = 1, max = 3 },
        { path = 'Sim.allowRemove', group = 'sim', type = 'bool', label = 'Permitir remover linhas' },
        { path = 'Sim.scanSeconds', group = 'sim', type = 'num', label = 'Segundos a ler o código QR', min = 0.8, max = 5, step = 0.1 },

        { path = 'Social.instashot', group = 'social', type = 'bool', label = 'Instashot' },
        { path = 'Social.twix', group = 'social', type = 'bool', label = 'Twix' },
        { path = 'Social.reels', group = 'social', type = 'bool', label = 'Reels' },
        { path = 'Social.darkchat', group = 'social', type = 'bool', label = 'Dark Chat' },
        { path = 'Onion.enabled', group = 'social', type = 'bool', label = 'Mercado anónimo (Onion)' },
        { path = 'Onion.crypto', group = 'social', type = 'bool', label = 'Carteira de cripto' },
        { path = 'Marketplace.transferItems', group = 'social', type = 'bool', label = 'Marketplace entrega itens' },
        { path = 'AI.enabled', group = 'social', type = 'bool', label = 'Assistente Vera Chat' },
        { path = 'Browser.enabled', group = 'social', type = 'bool', label = 'Navegador' },

        { path = 'MaxPhotos', group = 'limits', type = 'int', label = 'Fotografias por jogador', min = 10, max = 500 },
        { path = 'DarkChatTTL', group = 'limits', type = 'int', label = 'Minutos até apagar o Dark Chat (0 = nunca)', min = 0, max = 10080 },
        { path = 'Notifications.keepDays', group = 'limits', type = 'int', label = 'Dias que as notificações ficam guardadas', min = 1, max = 90 },
        { path = 'Notifications.maxPerPlayer', group = 'limits', type = 'int', label = 'Notificações guardadas por jogador', min = 20, max = 1000 },
    },
}

-- caminho 'A.b' -> valor atual em Config (nil se nao existir)
function AdminSchemaGet(path)
    local t = Config
    for part in tostring(path):gmatch('[^%.]+') do
        if type(t) ~= 'table' then return nil end
        t = t[part]
    end
    return t
end

-- escreve em Config pelo caminho (cria as tabelas intermedias que faltem)
function AdminSchemaSet(path, value)
    local parts = {}
    for part in tostring(path):gmatch('[^%.]+') do parts[#parts + 1] = part end
    local t = Config
    for i = 1, #parts - 1 do
        if type(t[parts[i]]) ~= 'table' then t[parts[i]] = {} end
        t = t[parts[i]]
    end
    t[parts[#parts]] = value
end

-- linha do esquema por caminho
function AdminSchemaFind(path)
    for _, s in ipairs(AdminSchema.settings) do if s.path == path then return s end end
    return nil
end
