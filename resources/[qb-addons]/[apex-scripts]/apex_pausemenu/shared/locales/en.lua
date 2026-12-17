--[[
    Apex Scriptz — apex_pausemenu (Advanced Pause Menu)
    English locale — MASTER / FALLBACK
    ────────────────────────────────────────────────────────────
    WHY this file is special:
      • EN is the single source of truth for the KEY SET. Every other
        language (pt/es/fr/de) MUST define exactly the same keys — the
        loader resolves missing translations back to this table, so any
        key that exists here but is forgotten elsewhere simply renders
        in English instead of breaking the UI.
      • These strings are shipped to the NUI in the `bootstrap` payload
        (via GetLocaleTable) and looked up by the front-end, so they are
        the literal, user-facing copy. Keep them short and UI-sized.

    Placeholder convention: `%s` is substituted at call time by L(...).
    Example: L('notify_waypoint_set', page.title) → "GPS set to: Bank".
]]

Locales = Locales or {}
Locales.en = {
    -- ── Brand ──────────────────────────────────────────────
    brand_tagline       = 'Your home in Los Santos.',
    home_welcome        = 'Welcome back,',

    -- ── Navigation (top bar) ───────────────────────────────
    nav_home            = 'HOME',
    nav_map             = 'MAP',
    nav_rules           = 'RULES',
    nav_pages           = 'PAGES',
    nav_keybinds        = 'KEYBINDS',
    nav_settings        = 'GAME SETTINGS',
    nav_ui              = 'UI SETTINGS',

    -- ── Buttons (generic / shared) ─────────────────────────
    btn_quit            = 'QUIT GAME',
    btn_open            = 'OPEN',
    btn_admin_mode      = 'ADMIN MODE',
    btn_save            = 'SAVE',
    btn_saved           = 'Saved',
    btn_cancel          = 'CANCEL',
    btn_edit            = 'EDIT',
    btn_preview         = 'PREVIEW',
    btn_add             = 'ADD',
    btn_delete          = 'DELETE',
    btn_set_gps         = 'SET GPS',
    btn_reset           = 'RESET',
    btn_see_more        = 'See more',

    -- ── Quit confirmation modal ────────────────────────────
    confirm_quit_title  = 'Quit to desktop?',
    confirm_quit_desc   = 'You are about to close the game. Any unsaved progress may be lost.',

    -- ── Player info rows (left sidebar) ────────────────────
    info_job            = 'JOB',
    info_gang           = 'GANG',
    info_cash           = 'CASH',
    info_bank           = 'BANK',
    info_playtime       = 'PLAYTIME',
    info_players        = 'CURRENT PLAYERS',

    -- ── Socials block ──────────────────────────────────────
    socials_title       = 'SOCIALS',
    socials_desc        = 'Join the community and stay up to date.',

    -- ── Dashboard cards (main column) ──────────────────────
    map_card_title      = 'MAP',
    map_card_desc       = 'Locate yourself through the Map of Los Santos.',
    settings_card_title = 'GAME SETTINGS',
    settings_card_desc  = 'Quick access to the game settings menu.',

    -- ── Project news / announcements panel ─────────────────
    news_title          = 'PROJECT NEWS',
    news_desc           = 'Latest updates & announcements.',
    news_empty          = 'No announcements right now. Check back soon!',

    -- ── Rules panel ────────────────────────────────────────
    rules_title         = 'SERVER RULES',
    rules_empty         = 'No rules have been published yet.',
    rule_point          = 'Rule',
    rule_subpoint       = 'Sub-rule',

    -- ── Pages panel ────────────────────────────────────────
    pages_title         = 'PAGES',
    pages_empty         = 'No pages available yet.',
    page_new            = 'New Page',

    -- ── Keybinds panel ─────────────────────────────────────
    keybinds_title      = 'KEYBINDS',
    keybinds_empty      = 'No keybinds have been listed yet.',
    keybind_action      = 'ACTION',
    keybind_key         = 'KEY',
    keybind_press       = 'Press any key…',
    keybind_dup         = 'That key is already in use.',
    keyboard_hint       = 'Click a key on the board to bind it.',
    keyboard_select     = 'Pick a key for "%s" — click the board or press a key.',
    keyboard_assigned   = 'Bound "%s" to %s.',
    keyboard_map_hint   = 'Highlighted keys are already bound.',

    -- ── UI settings panel ──────────────────────────────────
    ui_title            = 'UI SETTINGS',
    ui_theme            = 'Theme',
    ui_theme_dark       = 'Dark',
    ui_theme_light      = 'Light',
    ui_accent           = 'Accent Color',
    ui_language         = 'Language',
    ui_map_anim         = 'Map Holding Animation',
    ui_reset            = 'Reset to Defaults',
    ui_reset_done       = 'UI settings restored to defaults.',

    -- ── Rich-text editor (toolbar + prompts + placeholders) ─
    editor_bold         = 'Bold',
    editor_italic       = 'Italic',
    editor_underline    = 'Underline',
    editor_list         = 'Bullet List',
    editor_numlist      = 'Numbered List',
    editor_link         = 'Insert Link',
    editor_image        = 'Insert Image',
    editor_link_prompt  = 'Enter the link URL:',
    editor_image_prompt = 'Enter the image URL:',
    editor_body_ph      = 'Write the content here…',
    editor_title_ph     = 'Title…',

    -- ── Notifications (toasts) ─────────────────────────────
    notify_saved        = 'Changes saved successfully.',
    notify_no_perm      = 'You do not have permission to do that.',
    notify_waypoint_set = 'GPS waypoint set',
    notify_dup_key      = 'Duplicate key — please choose another.',
    notify_error        = 'Something went wrong. Please try again.',
    notify_copied       = 'Copied to clipboard',
}
