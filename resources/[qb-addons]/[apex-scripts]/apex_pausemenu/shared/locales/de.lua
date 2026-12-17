--[[
    Apex Scriptz — apex_pausemenu (Advanced Pause Menu)
    German (DE) locale
    ────────────────────────────────────────────────────────────
    Deutsch, informelle Anrede ("du") — gleicher Ton wie apex_banking.
    Behält GENAU denselben Satz an Schlüsseln wie en.lua (Master) bei;
    fehlende Schlüssel fallen auf Englisch zurück. UI-Beschriftungen kurz
    und in Großbuchstaben, wo das Original es ebenfalls ist.
]]

Locales = Locales or {}
Locales.de = {
    -- ── Marke ──────────────────────────────────────────────
    brand_tagline       = 'Dein Zuhause in Los Santos.',
    home_welcome        = 'Willkommen zurück,',

    -- ── Navigation (obere Leiste) ──────────────────────────
    nav_home            = 'START',
    nav_map             = 'KARTE',
    nav_rules           = 'REGELN',
    nav_pages           = 'SEITEN',
    nav_keybinds        = 'TASTEN',
    nav_settings        = 'SPIELEINSTELLUNGEN',
    nav_ui              = 'UI-EINSTELLUNGEN',

    -- ── Buttons (allgemein / geteilt) ──────────────────────
    btn_quit            = 'SPIEL BEENDEN',
    btn_open            = 'ÖFFNEN',
    btn_admin_mode      = 'ADMIN-MODUS',
    btn_save            = 'SPEICHERN',
    btn_saved           = 'Gespeichert',
    btn_cancel          = 'ABBRECHEN',
    btn_edit            = 'BEARBEITEN',
    btn_preview         = 'VORSCHAU',
    btn_add             = 'HINZUFÜGEN',
    btn_delete          = 'LÖSCHEN',
    btn_set_gps         = 'GPS SETZEN',
    btn_reset           = 'ZURÜCKSETZEN',
    btn_see_more        = 'Mehr ansehen',

    -- ── Beenden-Bestätigungsfenster ────────────────────────
    confirm_quit_title  = 'Zum Desktop beenden?',
    confirm_quit_desc   = 'Du bist dabei, das Spiel zu schließen. Nicht gespeicherter Fortschritt kann verloren gehen.',

    -- ── Spieler-Infozeilen (Seitenleiste) ──────────────────
    info_job            = 'JOB',
    info_gang           = 'GANG',
    info_cash           = 'BARGELD',
    info_bank           = 'BANK',
    info_playtime       = 'SPIELZEIT',
    info_players        = 'SPIELER ONLINE',

    -- ── Social-Media-Block ─────────────────────────────────
    socials_title       = 'SOCIAL MEDIA',
    socials_desc        = 'Tritt der Community bei und bleib auf dem Laufenden.',

    -- ── Karten im Hauptbereich ─────────────────────────────
    map_card_title      = 'KARTE',
    map_card_desc       = 'Orientiere dich anhand der Karte von Los Santos.',
    settings_card_title = 'SPIELEINSTELLUNGEN',
    settings_card_desc  = 'Schnellzugriff auf das Einstellungsmenü des Spiels.',

    -- ── News- / Ankündigungs-Panel ─────────────────────────
    news_title          = 'PROJEKT-NEWS',
    news_desc           = 'Neueste Updates & Ankündigungen.',
    news_empty          = 'Im Moment keine Ankündigungen. Schau bald wieder vorbei!',

    -- ── Regeln-Panel ───────────────────────────────────────
    rules_title         = 'SERVERREGELN',
    rules_empty         = 'Es wurden noch keine Regeln veröffentlicht.',
    rule_point          = 'Regel',
    rule_subpoint       = 'Unterregel',

    -- ── Seiten-Panel ───────────────────────────────────────
    pages_title         = 'SEITEN',
    pages_empty         = 'Noch keine Seiten verfügbar.',
    page_new            = 'Neue Seite',

    -- ── Tasten-Panel ───────────────────────────────────────
    keybinds_title      = 'TASTEN',
    keybinds_empty      = 'Es wurden noch keine Tasten aufgelistet.',
    keybind_action      = 'AKTION',
    keybind_key         = 'TASTE',
    keybind_press       = 'Drücke eine Taste…',
    keybind_dup         = 'Diese Taste wird bereits verwendet.',
    keyboard_hint       = 'Klicke auf eine Taste der Tastatur, um sie zuzuweisen.',
    keyboard_select     = 'Wähle eine Taste für „%s“ — klicke auf die Tastatur oder drücke eine Taste.',
    keyboard_assigned   = '„%s“ auf %s gelegt.',
    keyboard_map_hint   = 'Hervorgehobene Tasten sind bereits belegt.',

    -- ── UI-Einstellungen-Panel ─────────────────────────────
    ui_title            = 'UI-EINSTELLUNGEN',
    ui_theme            = 'Design',
    ui_theme_dark       = 'Dunkel',
    ui_theme_light      = 'Hell',
    ui_accent           = 'Akzentfarbe',
    ui_language         = 'Sprache',
    ui_map_anim         = 'Karten-Halteanimation',
    ui_reset            = 'Auf Standard zurücksetzen',
    ui_reset_done       = 'UI-Einstellungen auf Standard zurückgesetzt.',

    -- ── Rich-Text-Editor ───────────────────────────────────
    editor_bold         = 'Fett',
    editor_italic       = 'Kursiv',
    editor_underline    = 'Unterstrichen',
    editor_list         = 'Aufzählungsliste',
    editor_numlist      = 'Nummerierte Liste',
    editor_link         = 'Link einfügen',
    editor_image        = 'Bild einfügen',
    editor_link_prompt  = 'Gib die Link-URL ein:',
    editor_image_prompt = 'Gib die Bild-URL ein:',
    editor_body_ph      = 'Schreibe den Inhalt hier…',
    editor_title_ph     = 'Titel…',

    -- ── Benachrichtigungen (Toasts) ────────────────────────
    notify_saved        = 'Änderungen erfolgreich gespeichert.',
    notify_no_perm      = 'Du hast keine Berechtigung dafür.',
    notify_waypoint_set = 'GPS-Wegpunkt gesetzt',
    notify_dup_key      = 'Doppelte Taste — bitte wähle eine andere.',
    notify_error        = 'Etwas ist schiefgelaufen. Bitte versuche es erneut.',
    notify_copied       = 'In die Zwischenablage kopiert',
}
