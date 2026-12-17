--[[
    Apex Backpack — Portuguese (PT) locale
]]

Locales = Locales or {}
Locales.pt = {
    -- Notificações
    n_backpack_in_backpack = "Não podes guardar uma mochila dentro de outra mochila!",
    n_only_one_backpack    = "Só podes carregar uma mochila de cada vez!",
    n_pin_set_success      = "PIN definido com sucesso para a tua mochila!",
    n_pin_change_success   = "PIN alterado com sucesso!",
    n_pin_incorrect        = "PIN incorreto!",
    n_pin_required         = "Esta mochila precisa de um PIN para abrir",
    n_access_denied        = "Acesso negado: PIN incorreto",

    -- Menu de contexto
    menu_backpack_options  = "Opções da Mochila",
    menu_open_backpack     = "Abrir Mochila",
    menu_enter_pin         = "Inserir PIN",
    menu_change_pin        = "Alterar PIN",
    menu_current_pin       = "PIN Atual",
    menu_new_pin           = "Novo PIN",
    menu_set_initial_pin   = "Definir PIN Inicial",

    -- Loja
    shop_title             = "Loja de Mochilas",
    shop_backpack_level_1  = "Mochila I",
    shop_backpack_level_2  = "Mochila II",
    shop_backpack_level_3  = "Mochila III",

    -- Caixas de diálogo
    input_pin_code         = "Código PIN",
    input_current_pin      = "PIN Atual",
    input_new_pin          = "Novo Código PIN",
    input_confirm_pin      = "Confirmar PIN",

    -- Erros
    err_invalid_pin        = "Formato de PIN inválido",
    err_pins_dont_match    = "Os PINs não coincidem",
    err_pin_required       = "O PIN é obrigatório",
    err_generic_error      = "Ocorreu um erro",

    -- Sucesso
    ok_pin_updated         = "PIN atualizado com sucesso",
    ok_backpack_registered = "Mochila registada com sucesso",
    ok_access_granted      = "Acesso concedido",

    -- Notificações das trancas
    n_no_backpack          = "Não estás a carregar nenhuma mochila.",
    n_cannot_lock          = "Esta mochila não pode ser trancada.",
    n_already_locked       = "Esta mochila já tem uma tranca.",
    n_lock_applied         = "Tranca aplicada à tua mochila.",
    n_lock_removed         = "Tranca removida da tua mochila.",
    n_item_not_allowed     = "Esse item não pode ser guardado neste contentor.",
    n_too_many_attempts    = "Demasiadas tentativas incorretas.",
    n_open_failed          = "Não foi possível abrir o armazenamento da mochila.",
    n_open_not_owner       = "Já não estás a carregar essa mochila.",
    n_open_locked          = "Esta mochila está trancada.",
    n_open_busy            = "Não podes abrir a mochila agora.",

    -- Loja integrada (inventários sem loja própria)
    n_shop_bought          = "Compraste: %s.",
    n_shop_no_money        = "Não tens dinheiro suficiente.",
    n_shop_no_space        = "Não tens espaço para isso.",
    n_shop_failed          = "Não foi possível concluir a compra.",

    -- Menu de contexto
    menu_open_backpack_desc = "Abrir o inventário da mochila",
    menu_remove_lock        = "Remover Tranca",
    menu_remove_lock_desc   = "Remover a tranca PIN ou biométrica",

    -- Seletor de mochila (quando carregas mais que uma)
    menu_pick_lock_target   = "Qual mochila?",
    menu_serial             = "Série",
    menu_slot               = "Slot",

    -- Loja
    shop_open               = "[E] Abrir Loja de Mochilas",

    -- Etiquetas da UI
    ui_pin_enter     = "Inserir PIN",
    ui_pin_set       = "Definir PIN",
    ui_pin_confirm   = "Confirmar PIN",
    ui_pin_mismatch  = "Os PINs não coincidem — tenta de novo",
    ui_pin_wrong     = "PIN incorreto",
    ui_pin_attempts  = "{n} tentativas restantes",
    ui_pin_locked    = "Demasiadas tentativas",
    ui_cancel_hint   = "Pressiona ESC para cancelar",
    ui_fp_scan       = "Leitura Biométrica",
    ui_fp_enroll     = "Registar Impressão Digital",
    ui_fp_scanning   = "A digitalizar…",
    ui_fp_granted    = "Acesso concedido",
    ui_fp_registered = "Impressão digital registada",
    ui_fp_denied     = "Acesso negado",
    ui_fp_place      = "Coloca o dedo para digitalizar",
}
