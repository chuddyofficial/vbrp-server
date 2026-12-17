--[[
    Apex Backpack — English locale
]]

Locales = Locales or {}
Locales.en = {
    -- Notifications
    n_backpack_in_backpack = "You cannot store a backpack inside another backpack!",
    n_only_one_backpack    = "You can only carry one backpack at a time!",
    n_pin_set_success      = "PIN successfully set for your backpack!",
    n_pin_change_success   = "PIN successfully changed!",
    n_pin_incorrect        = "Incorrect PIN entered!",
    n_pin_required         = "This backpack requires a PIN to open",
    n_access_denied        = "Access denied: Incorrect PIN",

    -- Context menu
    menu_backpack_options  = "Backpack Options",
    menu_open_backpack     = "Open Backpack",
    menu_enter_pin         = "Enter PIN",
    menu_change_pin        = "Change PIN",
    menu_current_pin       = "Current PIN",
    menu_new_pin           = "New PIN",
    menu_set_initial_pin   = "Set Initial PIN",

    -- Shop
    shop_title             = "Backpack Shop",
    shop_backpack_level_1  = "Backpack I",
    shop_backpack_level_2  = "Backpack II",
    shop_backpack_level_3  = "Backpack III",

    -- Input dialogs
    input_pin_code         = "PIN Code",
    input_current_pin      = "Current PIN",
    input_new_pin          = "New PIN Code",
    input_confirm_pin      = "Confirm PIN",

    -- Errors
    err_invalid_pin        = "Invalid PIN format",
    err_pins_dont_match    = "PINs don't match",
    err_pin_required       = "PIN is required",
    err_generic_error      = "An error occurred",

    -- Success
    ok_pin_updated         = "PIN updated successfully",
    ok_backpack_registered = "Backpack registered successfully",
    ok_access_granted      = "Access granted",

    -- Lock flow notifications
    n_no_backpack          = "You are not carrying a backpack.",
    n_cannot_lock          = "This backpack cannot be locked.",
    n_already_locked       = "This backpack already has a lock.",
    n_lock_applied         = "Lock applied to your backpack.",
    n_lock_removed         = "Lock removed from your backpack.",
    n_item_not_allowed     = "That item can't be stored in this container.",
    n_too_many_attempts    = "Too many incorrect attempts.",
    n_open_failed          = "The backpack storage could not be opened.",
    n_open_not_owner       = "You are no longer carrying that backpack.",
    n_open_locked          = "This backpack is locked.",
    n_open_busy            = "You can't open the backpack right now.",

    -- Built-in shop (inventories without a shop of their own)
    n_shop_bought          = "Purchased: %s.",
    n_shop_no_money        = "You can't afford that.",
    n_shop_no_space        = "You have no room for that.",
    n_shop_failed          = "The purchase could not be completed.",

    -- Context menu extras
    menu_open_backpack_desc = "Open the backpack inventory",
    menu_remove_lock        = "Remove Lock",
    menu_remove_lock_desc   = "Remove the PIN or biometric lock",

    -- Lock-target picker (when carrying more than one backpack)
    menu_pick_lock_target   = "Which backpack?",
    menu_serial             = "Serial",
    menu_slot               = "Slot",

    -- Shop prompt
    shop_open               = "[E] Open Backpack Shop",

    -- NUI labels
    ui_pin_enter     = "Enter PIN",
    ui_pin_set       = "Set a PIN",
    ui_pin_confirm   = "Confirm PIN",
    ui_pin_mismatch  = "PINs didn't match - try again",
    ui_pin_wrong     = "Wrong PIN",
    ui_pin_attempts  = "{n} attempts left",
    ui_pin_locked    = "Too many attempts",
    ui_cancel_hint   = "Press ESC to cancel",
    ui_fp_scan       = "Biometric Scan",
    ui_fp_enroll     = "Register Fingerprint",
    ui_fp_scanning   = "Scanning...",
    ui_fp_granted    = "Access granted",
    ui_fp_registered = "Fingerprint registered",
    ui_fp_denied     = "Access denied",
    ui_fp_place      = "Place your finger to scan",
}

-- Translation helper: reads Config.locale, falls back to English, then to the
-- raw key. Supports sequential %s substitution: Locales.t('key', a, b).
function Locales.t(key, ...)
    local lang = (Config and Config.locale) or 'en'
    local s = (Locales[lang] and Locales[lang][key]) or Locales.en[key] or key
    local n = select('#', ...)
    if n == 0 then return s end
    local args, i = { ... }, 0
    return (s:gsub('%%s', function()
        i = i + 1
        return tostring(args[i])
    end))
end
