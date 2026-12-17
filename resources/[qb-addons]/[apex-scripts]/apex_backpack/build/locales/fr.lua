--[[
    Apex Backpack — French (FR) locale
]]

Locales = Locales or {}
Locales.fr = {
    -- Notifications
    n_backpack_in_backpack = "Vous ne pouvez pas ranger un sac à dos dans un autre sac à dos !",
    n_only_one_backpack    = "Vous ne pouvez porter qu'un seul sac à dos à la fois !",
    n_pin_set_success      = "Code PIN défini avec succès pour votre sac à dos !",
    n_pin_change_success   = "Code PIN modifié avec succès !",
    n_pin_incorrect        = "Code PIN incorrect !",
    n_pin_required         = "Ce sac à dos nécessite un code PIN pour s'ouvrir",
    n_access_denied        = "Accès refusé : code PIN incorrect",

    -- Menu contextuel
    menu_backpack_options  = "Options du sac à dos",
    menu_open_backpack     = "Ouvrir le sac à dos",
    menu_enter_pin         = "Saisir le code PIN",
    menu_change_pin        = "Modifier le code PIN",
    menu_current_pin       = "Code PIN actuel",
    menu_new_pin           = "Nouveau code PIN",
    menu_set_initial_pin   = "Définir le code PIN initial",

    -- Magasin
    shop_title             = "Magasin de sacs à dos",
    shop_backpack_level_1  = "Sac à dos I",
    shop_backpack_level_2  = "Sac à dos II",
    shop_backpack_level_3  = "Sac à dos III",

    -- Boîtes de dialogue
    input_pin_code         = "Code PIN",
    input_current_pin      = "Code PIN actuel",
    input_new_pin          = "Nouveau code PIN",
    input_confirm_pin      = "Confirmer le code PIN",

    -- Erreurs
    err_invalid_pin        = "Format de code PIN invalide",
    err_pins_dont_match    = "Les codes PIN ne correspondent pas",
    err_pin_required       = "Le code PIN est requis",
    err_generic_error      = "Une erreur s'est produite",

    -- Succès
    ok_pin_updated         = "Code PIN mis à jour avec succès",
    ok_backpack_registered = "Sac à dos enregistré avec succès",
    ok_access_granted      = "Accès accordé",

    -- Notifications de verrou
    n_no_backpack          = "Vous ne portez aucun sac à dos.",
    n_cannot_lock          = "Ce sac à dos ne peut pas être verrouillé.",
    n_already_locked       = "Ce sac à dos est déjà verrouillé.",
    n_lock_applied         = "Verrou appliqué à votre sac à dos.",
    n_lock_removed         = "Verrou retiré de votre sac à dos.",
    n_item_not_allowed     = "Cet objet ne peut pas être rangé dans ce conteneur.",
    n_too_many_attempts    = "Trop de tentatives incorrectes.",
    n_open_failed          = "Le rangement du sac à dos n'a pas pu être ouvert.",
    n_open_not_owner       = "Vous ne portez plus ce sac à dos.",
    n_open_locked          = "Ce sac à dos est verrouillé.",
    n_open_busy            = "Vous ne pouvez pas ouvrir le sac à dos pour le moment.",

    -- Boutique intégrée (inventaires sans boutique propre)
    n_shop_bought          = "Vous avez acheté : %s.",
    n_shop_no_money        = "Vous n'avez pas assez d'argent.",
    n_shop_no_space        = "Vous n'avez pas de place pour cela.",
    n_shop_failed          = "L'achat n'a pas pu être finalisé.",

    -- Menu contextuel
    menu_open_backpack_desc = "Ouvrir l'inventaire du sac à dos",
    menu_remove_lock        = "Retirer le verrou",
    menu_remove_lock_desc   = "Retirer le verrou PIN ou biométrique",

    -- Sélecteur de sac (quand vous en portez plusieurs)
    menu_pick_lock_target   = "Quel sac à dos ?",
    menu_serial             = "Série",
    menu_slot               = "Emplacement",

    -- Magasin
    shop_open               = "[E] Ouvrir le magasin de sacs à dos",

    -- Libellés de l'UI
    ui_pin_enter     = "Saisir le code PIN",
    ui_pin_set       = "Définir un code PIN",
    ui_pin_confirm   = "Confirmer le code PIN",
    ui_pin_mismatch  = "Les codes PIN ne correspondent pas — réessayez",
    ui_pin_wrong     = "Code PIN incorrect",
    ui_pin_attempts  = "{n} tentatives restantes",
    ui_pin_locked    = "Trop de tentatives",
    ui_cancel_hint   = "Appuyez sur ÉCHAP pour annuler",
    ui_fp_scan       = "Scan Biométrique",
    ui_fp_enroll     = "Enregistrer l'empreinte",
    ui_fp_scanning   = "Analyse…",
    ui_fp_granted    = "Accès accordé",
    ui_fp_registered = "Empreinte enregistrée",
    ui_fp_denied     = "Accès refusé",
    ui_fp_place      = "Placez votre doigt pour scanner",
}
