--[[
    Apex Minimap Studio: Configuration
    ────────────────────────────────────────────────────────────
    Everything an owner may want to touch lives here. The file
    stays open source even in an escrowed build.
]]

Config = {}

-- ─── General ────────────────────────────────────────────────

Config.locale  = 'en'            -- 'en' | 'pt' | any file in locales/
Config.debug   = false           -- verbose F8/console logging

Config.command = 'minimapstudio' -- /minimapstudio toggles the studio
Config.keybind = ''              -- e.g. 'F7': '' disables the keybind

-- ─── Access control ─────────────────────────────────────────
-- mode 'ace'      -> server.cfg:  add_ace group.admin apex.minimap allow
-- mode 'jobs'     -> jobs table below (framework auto-detected)
-- mode 'everyone' -> no gate (open testing)

-- CINCO MÉTODOS, cada um com o seu interruptor. SOMAM-SE: um builder
-- entra assim que o PRIMEIRO método ligado disser que sim, e ligar um
-- método nunca tira o acesso a quem já o tinha. De origem só o `ace` vem
-- ligado. Tudo é verificado do lado do SERVIDOR. Ao abrir e outra vez em
-- cada gravação, export e transferência. O cliente nunca é
-- acreditado. Trancado de fora? Corre  /minimapstudio_access  em jogo.
Config.access = {
    -- 1. Sem restrição. Só para servidores de desenvolvimento: quem
    --    conseguir escrever o comando fica com o estúdio inteiro.
    everyone = { enabled = false },

    -- 2. Permissão ace (o método por omissão).
    --      add_ace group.admin apex.minimap allow
    --      add_principal identifier.license:AQUI_A_TUA_LICENSE group.admin
    --    ⚠ Um add_ace no server.cfg só entra em vigor no ARRANQUE do
    --    servidor: reiniciar o recurso não chega. Para aplicar já, cola
    --    as duas linhas na consola do servidor.
    --    ⚠ O prefixo license: não se escreve duas vezes.
    --
    -- VBRP: staff-only through the ACE `apex.minimap` (granted to group.god and group.admin in server.cfg, see
    -- _STAGING\apex\coreui\SERVER_CFG_LINES.txt). acceptOwnerAces is OFF on purpose: this server hands the broad
    -- ACE `command` to EVERY staff rank (including trial moderators), and the pack's default ownerAces list
    -- ('command', 'txadmin.everything', 'group.admin') would therefore let all of them in. Turn it back on only
    -- if you want that.
    ace = {
        enabled = true,
        -- basta UMA delas; acrescenta as tuas para separar equipas
        permissions = { 'apex.minimap' },
        -- aceita também as aces que as frameworks e o txAdmin já dão ao
        -- dono, para uma instalação nova não dizer "não" a quem a acabou
        -- de instalar. false = exige exatamente as permissions de cima.
        acceptOwnerAces = false,
        ownerAces = { 'command', 'txadmin.everything', 'group.admin' },
    },

    -- 3. Cargo da framework. Cada nome é procurado em quatro sítios
    --    (ESX users.group, QBCore HasPermission, QBox HasPermission e as
    --    aces normais), por isso funciona até sem framework nenhuma.
    groups = {
        enabled = false,
        list = { 'owner', 'god', 'superadmin', 'admin' },
    },

    -- 4. Emprego com grade mínimo (nome = grade). Precisa de framework.
    jobs = {
        enabled = false,
        list = {
            -- mapper = 0,
            -- police = 3,
        },
    },

    -- 5. Lista escolhida à mão. Não precisa de framework nem de ace, e é
    --    por isso o caminho de emergência quando as permissões de um
    --    servidor estão partidas.
    identifiers = {
        enabled = false,
        list = {
            -- 'license:0123456789abcdef0123456789abcdef01234567',
            -- 'fivem:1234567',
            -- 'discord:123456789012345678',
        },
    },

    -- 'auto' procura es_extended, qbx_core e qb-core por essa ordem.
    -- VBRP: kept on 'auto'. Only qb-core is installed here, so auto resolves to qb-core, and the framework is
    -- only consulted by the `groups` / `jobs` methods, which are both OFF. The accepted explicit values are not
    -- documented (the access code is encrypted), so forcing one could only add risk.
    framework = 'auto',
}

-- ─── Assistente de AI ───────────────────────────────────────
-- Um assistente de apoio dentro do estúdio: como faço X, porque é que
-- isto não acontece, como instalo o que exportei. Responde sobre ESTE estúdio e
-- sobre desenhar minimapas, e recusa o resto. Vai com um retrato do que
-- está a acontecer (ferramenta, camadas, mapa, postais, zoom), por isso
-- consegue responder "não tens nenhuma camada selecionada" em vez de um
-- parágrafo genérico. As sugestões viram botões que abrem o separador ou
-- escolhem a ferramenta: nunca mexem no mapa.
--
-- ⚠ A CHAVE NÃO SE PÕE AQUI. Este ficheiro é `shared_script`: vai para
-- todos os clientes. Põe-na em `server/ai_key.lua`, que só corre no
-- servidor. O campo abaixo existe porque funciona, não porque é seguro.
Config.ai = {
    enabled = true,

    -- 'gemini' -> Google Gemini (o gratuito chega bem para chat)
    -- 'openai' -> OpenAI chat completions
    -- 'custom' -> qualquer endpoint compatível com /chat/completions
    provider = 'gemini',

    -- ⚠ expõe a chave a todos os clientes. Preferir server/ai_key.lua
    -- VBRP: LEAVE EMPTY. This file is downloaded by every player. The key goes ONLY in the server convar
    -- `set apex_minimap_ai_key "..."` inside secrets.cfg (see _STAGING\apex\coreui\REPORT.md).
    apiKey = '',

    gemini = { model = 'gemini-flash-latest' },
    openai = { model = 'gpt-4o-mini' },
    custom = { url = '', model = '', authHeader = 'Authorization', authPrefix = 'Bearer ' },

    timeoutMs = 45000,     -- teto antes de desistir do pedido
    cooldownSeconds = 3,   -- por jogador, entre perguntas
    maxPerHour = 60,       -- por jogador
    historyTurns = 6,      -- turnos de conversa enviados como contexto
}

-- ─── Aparência (Apex UI design system) ──────────────────────
-- O estúdio deriva a paleta INTEIRA de três cores (acento, canvas
-- e texto): a rampa do acento sai por HSL e a tinta por contraste
-- WCAG real, por isso qualquer acento funciona. Isto é só o ponto
-- de partida: cada jogador pode mudar em /minimapstudiosettings
-- (guardado em KVP) e um admin pode forçar um tema para todos.
Config.theme = {
    -- VBRP palette (same tokens as the vbrp-ui kit): pink accent, cyan secondary, dark canvas
    brand     = '#ff4f9e',   -- acento único
    brandDark = '#e0357f',   -- hover/pressed de superfícies sólidas
    bg        = '#0c0e14',   -- canvas
    bgSidebar = '#10131b',   -- rails, cabeçalhos, rodapés
    bgCard    = '#161a24',   -- cartões
    bgRaised  = '#1d2230',   -- inputs, botões neutros, elevado
    border    = '#2a3042',   -- hairline padrão
    borderHi  = '#3a4258',   -- hairline forte
    text      = '#eef1f8',
    textSub   = 'rgba(238,241,248,.55)',
    info      = '#2fd8ee',
    success   = '#4ade80',
    warning   = '#fbbf24',
    error     = '#ff5d6c',

    -- Valores de partida da janela de aparência (o jogador manda).
    radius = 8,      -- raio do cartão; a escala toda deriva daqui
    glow   = 100,    -- intensidade do glow do acento, em %
    veil   = 0,      -- véu do acento nas margens da tela, em %
    anim   = true,   -- animações de entrada e transições
    mirror = false,  -- true = dock do lado esquerdo
}

-- ─── Map atlas ──────────────────────────────────────────────
-- The GTA minimap raster is 6 streamed tiles named
-- minimap_<row>_<col> (3 rows × 2 cols) plus byte-identical
-- minimap_sea_<row>_<col> variants. tileSize is the editor's
-- WORKING resolution per tile. The export rebuilds each tile at
-- its base map's native size (2048 or 4096) automatically.

Config.atlas = {
    rows     = 3,
    cols     = 2,
    tileSize = 2048,
}

-- ─── Base maps ──────────────────────────────────────────────
-- Which base map the studio opens on. Must be a folder that exists
-- under templates/<id>/ (and html/tiles/<id>/). The full picker is
-- built from html/tiles/maps.json (generated by extract_tiles.js);
-- see MAP_META in tools/extract_tiles.js to rename/reorder them.
Config.defaultMap = 'original'

-- World-space rectangle the atlas covers. This is NOT cosmetic: it is
-- what turns world coordinates into map pixels, so it decides where the
-- postal codes land, where a blip you place ends up in game, and which
-- area a map extension covers.
--
-- MEDIDO, não estimado (2026-08-04): os valores antigos eram um palpite
-- (8440 × 12440) e punham o mapa comprimido ~6% em X e ~8% em Y. Os
-- postais ficavam ~125 px ao lado. Estes saíram de um ajuste por mínimos
-- quadrados a 11 códigos postais lidos nos tiles de um mapa gerado pela
-- fivem-tools (onde os números estão pintados): erro máximo 1,1 px no
-- espaço de edição, com escala isotrópica (píxeis quadrados), como tem
-- de ser. Só mexer aqui com uma medição melhor.
Config.worldBounds = {
    left   = -4137.4,   -- world X at the atlas' left edge
    top    =  8397.6,   -- world Y at the atlas' top edge
    right  =  4860.5,   -- world X at the right edge
    bottom = -5099.4,   -- world Y at the bottom edge
}

-- ─── Editor ─────────────────────────────────────────────────
Config.editor = {
    maxLayers       = 60,
    historyLimit    = 40,      -- undo steps
    -- Memory ceiling for the undo history, in MB. A brush stroke keeps a
    -- before/after copy of the area it touched and a bucket fill over the
    -- whole atlas is ~50 MB, so without a ceiling a long session could run
    -- CEF out of memory. The oldest steps are dropped first.
    historyMemoryMB = 320,
    -- Crash recovery: while there are unsaved changes the studio keeps a
    -- private copy on the server every N seconds (0 turns it off). If the
    -- game or the server goes down, the next time the studio opens it
    -- offers to bring that work back.
    autosaveSeconds = 180,
}

-- ─── Export ─────────────────────────────────────────────────
Config.export = {
    -- Default name for the generated resource (editable in the UI).
    defaultName = 'my_minimap',
    -- Also duplicate each tile as minimap_sea_<r>_<c>.ytd (the
    -- vanilla pack does; keep true unless you know better).
    seaVariants = true,
    -- Absolute folder for "Save atlas PNG". '' = <resource>/data/.
    downloadDir = '',
}

-- ─── Limits ─────────────────────────────────────────────────
Config.limits = {
    maxTransferBytes = 24 * 1024 * 1024,  -- biggest single save / export tile
    maxProjects      = 30,                -- per identifier
    saveCooldownMs   = 3000,

    -- Speed of the big transfers (saves, export tiles, project loads).
    -- They go in pieces, each confirmed by the other side, and the speed
    -- follows the player's connection: it starts at Start, goes up while
    -- the pieces arrive on time and comes down as soon as they lag, so a
    -- save never floods a slow upload (that is what timed players out).
    -- In KB per second.
    uploadStartKBps   = 64,     -- player > server (save, export, PNG)
    uploadMinKBps     = 24,
    uploadMaxKBps     = 768,
    downloadStartKBps = 192,    -- server > player (opening a project)
    downloadMinKBps   = 32,
    downloadMaxKBps   = 1024,
}
