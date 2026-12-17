--[[
    Apex Scriptz — apex_pausemenu (Advanced Pause Menu)
    Spanish (ES) locale
    ────────────────────────────────────────────────────────────
    Español, tratamiento informal ("tú") — mismo tono que apex_banking.
    Mantiene EXACTAMENTE el mismo conjunto de claves que en.lua (maestro);
    cualquier clave que falte recurre al inglés. Etiquetas de UI cortas y
    en mayúsculas donde el original también lo está.
]]

Locales = Locales or {}
Locales.es = {
    -- ── Marca ──────────────────────────────────────────────
    brand_tagline       = 'Tu hogar en Los Santos.',
    home_welcome        = 'Bienvenido de nuevo,',

    -- ── Navegación (barra superior) ────────────────────────
    nav_home            = 'INICIO',
    nav_map             = 'MAPA',
    nav_rules           = 'NORMAS',
    nav_pages           = 'PÁGINAS',
    nav_keybinds        = 'TECLAS',
    nav_settings        = 'AJUSTES DEL JUEGO',
    nav_ui              = 'AJUSTES DE UI',

    -- ── Botones (genéricos / compartidos) ──────────────────
    btn_quit            = 'SALIR DEL JUEGO',
    btn_open            = 'ABRIR',
    btn_admin_mode      = 'MODO ADMIN',
    btn_save            = 'GUARDAR',
    btn_saved           = 'Guardado',
    btn_cancel          = 'CANCELAR',
    btn_edit            = 'EDITAR',
    btn_preview         = 'VISTA PREVIA',
    btn_add             = 'AÑADIR',
    btn_delete          = 'ELIMINAR',
    btn_set_gps         = 'FIJAR GPS',
    btn_reset           = 'RESTABLECER',
    btn_see_more        = 'Ver más',

    -- ── Modal de confirmación de salida ────────────────────
    confirm_quit_title  = '¿Salir al escritorio?',
    confirm_quit_desc   = 'Estás a punto de cerrar el juego. Cualquier progreso sin guardar podría perderse.',

    -- ── Filas de info del jugador (barra lateral) ──────────
    info_job            = 'EMPLEO',
    info_gang           = 'BANDA',
    info_cash           = 'EFECTIVO',
    info_bank           = 'BANCO',
    info_playtime       = 'TIEMPO DE JUEGO',
    info_players        = 'JUGADORES ONLINE',

    -- ── Bloque de redes sociales ───────────────────────────
    socials_title       = 'REDES SOCIALES',
    socials_desc        = 'Únete a la comunidad y mantente al día.',

    -- ── Tarjetas del panel principal ───────────────────────
    map_card_title      = 'MAPA',
    map_card_desc       = 'Ubícate a través del Mapa de Los Santos.',
    settings_card_title = 'AJUSTES DEL JUEGO',
    settings_card_desc  = 'Acceso rápido al menú de ajustes del juego.',

    -- ── Panel de noticias / anuncios ───────────────────────
    news_title          = 'NOTICIAS DEL PROYECTO',
    news_desc           = 'Últimas actualizaciones y anuncios.',
    news_empty          = 'No hay anuncios por ahora. ¡Vuelve pronto!',

    -- ── Panel de normas ────────────────────────────────────
    rules_title         = 'NORMAS DEL SERVIDOR',
    rules_empty         = 'Todavía no se han publicado normas.',
    rule_point          = 'Norma',
    rule_subpoint       = 'Subnorma',

    -- ── Panel de páginas ───────────────────────────────────
    pages_title         = 'PÁGINAS',
    pages_empty         = 'Aún no hay páginas disponibles.',
    page_new            = 'Nueva Página',

    -- ── Panel de teclas ────────────────────────────────────
    keybinds_title      = 'TECLAS',
    keybinds_empty      = 'Todavía no se han listado teclas.',
    keybind_action      = 'ACCIÓN',
    keybind_key         = 'TECLA',
    keybind_press       = 'Pulsa una tecla…',
    keybind_dup         = 'Esa tecla ya está en uso.',
    keyboard_hint       = 'Haz clic en una tecla del teclado para asignarla.',
    keyboard_select     = 'Elige una tecla para "%s" — haz clic en el teclado o pulsa una tecla.',
    keyboard_assigned   = 'Asignada "%s" a %s.',
    keyboard_map_hint   = 'Las teclas resaltadas ya están asignadas.',

    -- ── Panel de ajustes de UI ─────────────────────────────
    ui_title            = 'AJUSTES DE UI',
    ui_theme            = 'Tema',
    ui_theme_dark       = 'Oscuro',
    ui_theme_light      = 'Claro',
    ui_accent           = 'Color de Acento',
    ui_language         = 'Idioma',
    ui_map_anim         = 'Animación al Sostener el Mapa',
    ui_reset            = 'Restablecer Valores',
    ui_reset_done       = 'Ajustes de UI restablecidos a los valores predeterminados.',

    -- ── Editor de texto enriquecido ────────────────────────
    editor_bold         = 'Negrita',
    editor_italic       = 'Cursiva',
    editor_underline    = 'Subrayado',
    editor_list         = 'Lista con Viñetas',
    editor_numlist      = 'Lista Numerada',
    editor_link         = 'Insertar Enlace',
    editor_image        = 'Insertar Imagen',
    editor_link_prompt  = 'Introduce la URL del enlace:',
    editor_image_prompt = 'Introduce la URL de la imagen:',
    editor_body_ph      = 'Escribe el contenido aquí…',
    editor_title_ph     = 'Título…',

    -- ── Notificaciones (toasts) ────────────────────────────
    notify_saved        = 'Cambios guardados correctamente.',
    notify_no_perm      = 'No tienes permiso para hacer eso.',
    notify_waypoint_set = 'Punto de GPS fijado',
    notify_dup_key      = 'Tecla duplicada — elige otra.',
    notify_error        = 'Algo salió mal. Inténtalo de nuevo.',
    notify_copied       = 'Copiado al portapapeles',
}
