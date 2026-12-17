--[[
    Apex Backpack — German (DE) locale
]]

Locales = Locales or {}
Locales.de = {
    -- Benachrichtigungen
    n_backpack_in_backpack = "Du kannst keinen Rucksack in einem anderen Rucksack verstauen!",
    n_only_one_backpack    = "Du kannst nur einen Rucksack gleichzeitig tragen!",
    n_pin_set_success      = "PIN erfolgreich für deinen Rucksack festgelegt!",
    n_pin_change_success   = "PIN erfolgreich geändert!",
    n_pin_incorrect        = "Falscher PIN eingegeben!",
    n_pin_required         = "Dieser Rucksack benötigt einen PIN zum Öffnen",
    n_access_denied        = "Zugriff verweigert: Falscher PIN",

    -- Kontextmenü
    menu_backpack_options  = "Rucksack-Optionen",
    menu_open_backpack     = "Rucksack öffnen",
    menu_enter_pin         = "PIN eingeben",
    menu_change_pin        = "PIN ändern",
    menu_current_pin       = "Aktueller PIN",
    menu_new_pin           = "Neuer PIN",
    menu_set_initial_pin   = "Anfangs-PIN festlegen",

    -- Shop
    shop_title             = "Rucksack-Shop",
    shop_backpack_level_1  = "Rucksack I",
    shop_backpack_level_2  = "Rucksack II",
    shop_backpack_level_3  = "Rucksack III",

    -- Eingabedialoge
    input_pin_code         = "PIN-Code",
    input_current_pin      = "Aktueller PIN",
    input_new_pin          = "Neuer PIN-Code",
    input_confirm_pin      = "PIN bestätigen",

    -- Fehler
    err_invalid_pin        = "Ungültiges PIN-Format",
    err_pins_dont_match    = "Die PINs stimmen nicht überein",
    err_pin_required       = "PIN ist erforderlich",
    err_generic_error      = "Ein Fehler ist aufgetreten",

    -- Erfolg
    ok_pin_updated         = "PIN erfolgreich aktualisiert",
    ok_backpack_registered = "Rucksack erfolgreich registriert",
    ok_access_granted      = "Zugriff gewährt",

    -- Sperr-Benachrichtigungen
    n_no_backpack          = "Du trägst keinen Rucksack.",
    n_cannot_lock          = "Dieser Rucksack kann nicht gesperrt werden.",
    n_already_locked       = "Dieser Rucksack ist bereits gesperrt.",
    n_lock_applied         = "Sperre auf deinen Rucksack angewendet.",
    n_lock_removed         = "Sperre von deinem Rucksack entfernt.",
    n_item_not_allowed     = "Dieser Gegenstand passt nicht in diesen Behälter.",
    n_too_many_attempts    = "Zu viele falsche Versuche.",
    n_open_failed          = "Der Rucksack-Stauraum konnte nicht geöffnet werden.",
    n_open_not_owner       = "Du trägst diesen Rucksack nicht mehr.",
    n_open_locked          = "Dieser Rucksack ist gesperrt.",
    n_open_busy            = "Du kannst den Rucksack gerade nicht öffnen.",

    -- Eingebauter Shop (Inventare ohne eigenen Shop)
    n_shop_bought          = "Gekauft: %s.",
    n_shop_no_money        = "Du kannst dir das nicht leisten.",
    n_shop_no_space        = "Du hast keinen Platz dafür.",
    n_shop_failed          = "Der Kauf konnte nicht abgeschlossen werden.",

    -- Kontextmenü
    menu_open_backpack_desc = "Das Rucksack-Inventar öffnen",
    menu_remove_lock        = "Sperre entfernen",
    menu_remove_lock_desc   = "PIN- oder biometrische Sperre entfernen",

    -- Rucksack-Auswahl (wenn du mehr als einen trägst)
    menu_pick_lock_target   = "Welcher Rucksack?",
    menu_serial             = "Seriennr.",
    menu_slot               = "Slot",

    -- Shop
    shop_open               = "[E] Rucksack-Shop öffnen",

    -- UI-Beschriftungen
    ui_pin_enter     = "PIN eingeben",
    ui_pin_set       = "PIN festlegen",
    ui_pin_confirm   = "PIN bestätigen",
    ui_pin_mismatch  = "PINs stimmen nicht überein — erneut versuchen",
    ui_pin_wrong     = "Falscher PIN",
    ui_pin_attempts  = "{n} Versuche übrig",
    ui_pin_locked    = "Zu viele Versuche",
    ui_cancel_hint   = "ESC drücken zum Abbrechen",
    ui_fp_scan       = "Biometrischer Scan",
    ui_fp_enroll     = "Fingerabdruck registrieren",
    ui_fp_scanning   = "Scannen…",
    ui_fp_granted    = "Zugriff gewährt",
    ui_fp_registered = "Fingerabdruck registriert",
    ui_fp_denied     = "Zugriff verweigert",
    ui_fp_place      = "Finger auflegen zum Scannen",
}
