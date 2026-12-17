--[[
    Apex Backpack — Spanish (ES) locale
]]

Locales = Locales or {}
Locales.es = {
    -- Notificaciones
    n_backpack_in_backpack = "¡No puedes guardar una mochila dentro de otra mochila!",
    n_only_one_backpack    = "¡Solo puedes llevar una mochila a la vez!",
    n_pin_set_success      = "¡PIN configurado correctamente para tu mochila!",
    n_pin_change_success   = "¡PIN cambiado correctamente!",
    n_pin_incorrect        = "¡PIN incorrecto!",
    n_pin_required         = "Esta mochila requiere un PIN para abrirse",
    n_access_denied        = "Acceso denegado: PIN incorrecto",

    -- Menú contextual
    menu_backpack_options  = "Opciones de la Mochila",
    menu_open_backpack     = "Abrir Mochila",
    menu_enter_pin         = "Introducir PIN",
    menu_change_pin        = "Cambiar PIN",
    menu_current_pin       = "PIN Actual",
    menu_new_pin           = "Nuevo PIN",
    menu_set_initial_pin   = "Establecer PIN Inicial",

    -- Tienda
    shop_title             = "Tienda de Mochilas",
    shop_backpack_level_1  = "Mochila I",
    shop_backpack_level_2  = "Mochila II",
    shop_backpack_level_3  = "Mochila III",

    -- Cuadros de diálogo
    input_pin_code         = "Código PIN",
    input_current_pin      = "PIN Actual",
    input_new_pin          = "Nuevo Código PIN",
    input_confirm_pin      = "Confirmar PIN",

    -- Errores
    err_invalid_pin        = "Formato de PIN inválido",
    err_pins_dont_match    = "Los PIN no coinciden",
    err_pin_required       = "El PIN es obligatorio",
    err_generic_error      = "Se produjo un error",

    -- Éxito
    ok_pin_updated         = "PIN actualizado correctamente",
    ok_backpack_registered = "Mochila registrada correctamente",
    ok_access_granted      = "Acceso concedido",

    -- Notificaciones de bloqueo
    n_no_backpack          = "No llevas ninguna mochila.",
    n_cannot_lock          = "Esta mochila no se puede bloquear.",
    n_already_locked       = "Esta mochila ya tiene un bloqueo.",
    n_lock_applied         = "Bloqueo aplicado a tu mochila.",
    n_lock_removed         = "Bloqueo eliminado de tu mochila.",
    n_item_not_allowed     = "Ese objeto no se puede guardar en este contenedor.",
    n_too_many_attempts    = "Demasiados intentos incorrectos.",
    n_open_failed          = "No se pudo abrir el almacenamiento de la mochila.",
    n_open_not_owner       = "Ya no llevas esa mochila.",
    n_open_locked          = "Esta mochila está bloqueada.",
    n_open_busy            = "No puedes abrir la mochila ahora.",

    -- Tienda integrada (inventarios sin tienda propia)
    n_shop_bought          = "Has comprado: %s.",
    n_shop_no_money        = "No tienes dinero suficiente.",
    n_shop_no_space        = "No tienes espacio para eso.",
    n_shop_failed          = "No se pudo completar la compra.",

    -- Menú contextual
    menu_open_backpack_desc = "Abrir el inventario de la mochila",
    menu_remove_lock        = "Quitar Bloqueo",
    menu_remove_lock_desc   = "Quitar el bloqueo PIN o biométrico",

    -- Selector de mochila (cuando llevas más de una)
    menu_pick_lock_target   = "¿Qué mochila?",
    menu_serial             = "Serie",
    menu_slot               = "Casilla",

    -- Tienda
    shop_open               = "[E] Abrir Tienda de Mochilas",

    -- Etiquetas de la UI
    ui_pin_enter     = "Introducir PIN",
    ui_pin_set       = "Establecer PIN",
    ui_pin_confirm   = "Confirmar PIN",
    ui_pin_mismatch  = "Los PIN no coinciden — inténtalo de nuevo",
    ui_pin_wrong     = "PIN incorrecto",
    ui_pin_attempts  = "{n} intentos restantes",
    ui_pin_locked    = "Demasiados intentos",
    ui_cancel_hint   = "Pulsa ESC para cancelar",
    ui_fp_scan       = "Escaneo Biométrico",
    ui_fp_enroll     = "Registrar Huella",
    ui_fp_scanning   = "Escaneando…",
    ui_fp_granted    = "Acceso concedido",
    ui_fp_registered = "Huella registrada",
    ui_fp_denied     = "Acceso denegado",
    ui_fp_place      = "Coloca el dedo para escanear",
}
