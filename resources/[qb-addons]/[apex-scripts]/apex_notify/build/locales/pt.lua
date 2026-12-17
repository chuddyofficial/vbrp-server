Locales = Locales or {}

Locales.pt = {
    -- Títulos padrão das notificações
    default_notify_title_info    = 'Informação',
    default_notify_title_success = 'Sucesso',
    default_notify_title_warning = 'Aviso',
    default_notify_title_error   = 'Erro',
    test_notify_message          = 'Esta é uma notificação de teste.',

    -- Barra lateral
    sidebar_sub          = 'Configurações',
    nav_notifications    = 'Notificações',
    nav_settings         = 'Definições',
    nav_designer         = 'Designer',
    nav_broadcaster      = 'Broadcaster',

    -- Barra superior
    topbar_reset         = 'Repor',
    topbar_save          = 'Guardar',

    -- Separador Posição
    pos_preset_label     = 'Posição predefinida',
    pos_free_label       = 'Posição livre',
    pos_free_hint        = 'Fecha o painel e arrasta a notificação para qualquer posição do ecrã.',
    pos_drag_btn         = 'Ativar modo arrastar',
    pos_top_left         = 'Sup. Esq.',
    pos_top_center       = 'Topo Centro',
    pos_top_right        = 'Sup. Dir.',
    pos_bot_left         = 'Inf. Esq.',
    pos_bot_center       = 'Base Centro',
    pos_bot_right        = 'Inf. Dir.',

    -- Separador Aparência
    app_volume_label     = 'Volume dos sons',
    app_colors_label     = 'Cores das notificações',
    app_anim_label       = 'Animação de entrada',
    app_stack_label      = 'Notificações simultâneas',
    app_stack_hint       = 'Máximo de notificações visíveis ao mesmo tempo.',
    anim_slide           = 'Deslizar',
    anim_pop             = 'Pop',
    anim_glide           = 'Glide',
    anim_rise            = 'Rise',
    anim_fade            = 'Fade',
    anim_bounce          = 'Bounce',

    -- Separador Notificações
    types_builtin_label  = 'Tipos predefinidos',
    types_custom_label   = 'Tipos personalizados',
    types_empty          = 'Nenhum tipo personalizado criado.',
    types_create_label   = 'Criar novo tipo',
    field_unique_id      = 'ID único',
    field_name           = 'Nome',
    field_color          = 'Cor',
    field_icon           = 'Ícone — nome Font Awesome (ex: thumbs-up) ou emoji',
    field_icon_ph        = 'ex: thumbs-up · star · shield · bolt · 🏆',
    field_id_ph          = 'ex: vip',
    field_name_ph        = 'ex: VIP',
    btn_add_type         = 'Adicionar tipo',

    -- Separador Designer
    des_content_label    = 'Conteúdo da notificação',
    des_type_label       = 'Tipo',
    des_title_label      = 'Título',
    des_message_label    = 'Mensagem',
    des_duration_label   = 'Duração (ms)',
    des_tpl_label        = 'Template visual',
    des_tpl_hint         = 'Escolhe um estilo base. Podes personalizar depois.',
    des_card_label       = 'Visual do card',
    des_background       = 'Fundo',
    des_border_color     = 'Contorno',
    des_border_w         = 'Esp. contorno',
    des_bar_w            = 'Esp. barra',
    des_radius           = 'Raio cantos',
    des_width            = 'Largura',
    des_shadow_label     = 'Sombra',
    des_layout_label     = 'Layout',
    des_bar_side         = 'Barra lateral',
    des_icon             = 'Ícone',
    des_layout           = 'Layout',
    des_progress         = 'Progresso',
    des_shadow_on        = 'Visível',
    des_shadow_off       = 'Sem sombra',
    des_bar_left         = 'Esq.',
    des_bar_top          = 'Topo',
    des_bar_none         = 'Nenhuma',
    des_icon_sm          = 'P',
    des_icon_md          = 'M',
    des_icon_lg          = 'G',
    des_layout_default   = 'Padrão',
    des_layout_compact   = 'Compacto',
    des_layout_wide      = 'Largo',
    des_progress_show    = 'Visível',
    des_progress_hide    = 'Ocultar',
    des_tpl_default      = 'Padrão',
    des_tpl_glass        = 'Glass',
    des_tpl_solid        = 'Solid',
    des_tpl_minimal      = 'Minimal',
    des_tpl_neon         = 'Neon',
    des_tpl_soft         = 'Soft',
    des_tpl_terminal     = 'Terminal',
    des_tpl_toast        = 'Toast',
    des_tpl_banner       = 'Banner',
    des_tpl_pill         = 'Pill',
    des_preview_label    = 'Pré-visualização em tempo real',
    des_quick_label      = 'Disparo rápido',
    btn_preview          = 'Testar',
    btn_apply_global     = 'Aplicar globalmente',
    apply_confirm        = 'Estilo aplicado a todas as notificações',

    -- Separador Broadcaster
    bc_dest_label        = 'Destino',
    bc_all               = 'Todos os jogadores',
    bc_job               = 'Job específico',
    bc_job_label         = 'Nome do job',
    bc_job_ph            = 'ex: police, ambulance...',
    bc_duration_label    = 'Duração',
    bc_type_label        = 'Tipo',
    bc_msg_label         = 'Mensagem',
    bc_title_label       = 'Título',
    bc_title_ph          = 'Título da notificação',
    bc_message_ph        = 'Texto da mensagem...',
    bc_preview_label     = 'Pré-visualização',
    btn_send_bc          = 'Enviar broadcast',
    bc_sent_confirm      = 'Broadcast enviado',

    -- HUD de arrastar
    drag_hud_label       = 'Arrasta a notificação para a posição desejada',
    btn_drag_cancel      = 'Cancelar',
    btn_drag_apply       = 'Aplicar posição',

    -- Diálogo de repor
    reset_title          = 'Repor definições?',
    reset_body           = 'As definições de posição, animação, volume e estilo serão repostas. As cores permanecem inalteradas.',

    -- Nomes dos tipos predefinidos (mostrados em seletores e listas)
    type_name_info       = 'Info',
    type_name_success    = 'Sucesso',
    type_name_warning    = 'Aviso',
    type_name_error      = 'Erro',

    -- Texto de exemplo nos previews e no export
    export_sample_msg    = 'Mensagem aqui',
    preview_sample_msg   = 'Esta é uma notificação de exemplo.',
    preview_quick_msg    = 'Pré-visualização rápida.',

    -- Ações na lista de tipos
    btn_copy_export      = 'Copiar export',
    btn_copied           = '✓ Copiado',
    btn_delete           = 'Eliminar',

    -- Títulos da barra superior por separador
    tab_title_types      = 'Notificações',
    tab_title_settings   = 'Definições',
    tab_title_designer   = 'Designer',
    tab_title_broadcast  = 'Broadcaster',
}
