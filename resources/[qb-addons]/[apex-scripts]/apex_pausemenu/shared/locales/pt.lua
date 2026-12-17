--[[
    Apex Scriptz — apex_pausemenu (Advanced Pause Menu)
    Portuguese (PT) locale
    ────────────────────────────────────────────────────────────
    Português europeu, tratamento informal ("tu") — exatamente o mesmo
    tom do apex_banking. Mantém-se EXATAMENTE o mesmo conjunto de chaves
    que o en.lua (mestre); qualquer chave em falta cai para inglês.
    UI labels curtas e em maiúsculas onde o original também o está, para
    não partir o alinhamento do layout.
]]

Locales = Locales or {}
Locales.pt = {
    -- ── Marca ──────────────────────────────────────────────
    brand_tagline       = 'A tua casa em Los Santos.',
    home_welcome        = 'Bem-vindo de volta,',

    -- ── Navegação (barra superior) ─────────────────────────
    nav_home            = 'INÍCIO',
    nav_map             = 'MAPA',
    nav_rules           = 'REGRAS',
    nav_pages           = 'PÁGINAS',
    nav_keybinds        = 'TECLAS',
    nav_settings        = 'DEFINIÇÕES DE JOGO',
    nav_ui              = 'DEFINIÇÕES DE UI',

    -- ── Botões (genéricos / partilhados) ───────────────────
    btn_quit            = 'SAIR DO JOGO',
    btn_open            = 'ABRIR',
    btn_admin_mode      = 'MODO ADMIN',
    btn_save            = 'GUARDAR',
    btn_saved           = 'Guardado',
    btn_cancel          = 'CANCELAR',
    btn_edit            = 'EDITAR',
    btn_preview         = 'PRÉ-VISUALIZAR',
    btn_add             = 'ADICIONAR',
    btn_delete          = 'APAGAR',
    btn_set_gps         = 'DEFINIR GPS',
    btn_reset           = 'REPOR',
    btn_see_more        = 'Ver mais',

    -- ── Modal de confirmação de saída ──────────────────────
    confirm_quit_title  = 'Sair para o ambiente de trabalho?',
    confirm_quit_desc   = 'Estás prestes a fechar o jogo. Qualquer progresso não guardado pode perder-se.',

    -- ── Linhas de info do jogador (barra lateral) ──────────
    info_job            = 'EMPREGO',
    info_gang           = 'GANG',
    info_cash           = 'DINHEIRO',
    info_bank           = 'BANCO',
    info_playtime       = 'TEMPO DE JOGO',
    info_players        = 'JOGADORES ONLINE',

    -- ── Bloco de redes sociais ─────────────────────────────
    socials_title       = 'REDES SOCIAIS',
    socials_desc        = 'Junta-te à comunidade e fica a par de tudo.',

    -- ── Cartões do painel principal ────────────────────────
    map_card_title      = 'MAPA',
    map_card_desc       = 'Localiza-te através do Mapa de Los Santos.',
    settings_card_title = 'DEFINIÇÕES DE JOGO',
    settings_card_desc  = 'Acesso rápido ao menu de definições do jogo.',

    -- ── Painel de notícias / anúncios ──────────────────────
    news_title          = 'NOTÍCIAS DO PROJETO',
    news_desc           = 'Últimas atualizações e anúncios.',
    news_empty          = 'Sem anúncios de momento. Volta em breve!',

    -- ── Painel de regras ───────────────────────────────────
    rules_title         = 'REGRAS DO SERVIDOR',
    rules_empty         = 'Ainda não foram publicadas regras.',
    rule_point          = 'Regra',
    rule_subpoint       = 'Sub-regra',

    -- ── Painel de páginas ──────────────────────────────────
    pages_title         = 'PÁGINAS',
    pages_empty         = 'Ainda não há páginas disponíveis.',
    page_new            = 'Nova Página',

    -- ── Painel de teclas ───────────────────────────────────
    keybinds_title      = 'TECLAS',
    keybinds_empty      = 'Ainda não foram listadas teclas.',
    keybind_action      = 'AÇÃO',
    keybind_key         = 'TECLA',
    keybind_press       = 'Prime uma tecla…',
    keybind_dup         = 'Essa tecla já está a ser usada.',
    keyboard_hint       = 'Clica numa tecla do teclado para a atribuir.',
    keyboard_select     = 'Escolhe uma tecla para "%s" — clica no teclado ou prime uma tecla.',
    keyboard_assigned   = 'Atribuída "%s" a %s.',
    keyboard_map_hint   = 'As teclas destacadas já estão atribuídas.',

    -- ── Painel de definições de UI ─────────────────────────
    ui_title            = 'DEFINIÇÕES DE UI',
    ui_theme            = 'Tema',
    ui_theme_dark       = 'Escuro',
    ui_theme_light      = 'Claro',
    ui_accent           = 'Cor de Destaque',
    ui_language         = 'Idioma',
    ui_map_anim         = 'Animação ao Segurar o Mapa',
    ui_reset            = 'Repor Predefinições',
    ui_reset_done       = 'Definições de UI repostas para os valores predefinidos.',

    -- ── Editor de texto formatado ──────────────────────────
    editor_bold         = 'Negrito',
    editor_italic       = 'Itálico',
    editor_underline    = 'Sublinhado',
    editor_list         = 'Lista de Marcadores',
    editor_numlist      = 'Lista Numerada',
    editor_link         = 'Inserir Ligação',
    editor_image        = 'Inserir Imagem',
    editor_link_prompt  = 'Introduz o URL da ligação:',
    editor_image_prompt = 'Introduz o URL da imagem:',
    editor_body_ph      = 'Escreve o conteúdo aqui…',
    editor_title_ph     = 'Título…',

    -- ── Notificações (toasts) ──────────────────────────────
    notify_saved        = 'Alterações guardadas com sucesso.',
    notify_no_perm      = 'Não tens permissão para fazer isso.',
    notify_waypoint_set = 'Ponto de GPS definido',
    notify_dup_key      = 'Tecla duplicada — escolhe outra.',
    notify_error        = 'Algo correu mal. Tenta novamente.',
    notify_copied       = 'Copiado para a área de transferência',
}
