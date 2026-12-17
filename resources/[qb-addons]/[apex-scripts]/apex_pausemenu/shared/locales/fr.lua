--[[
    Apex Scriptz — apex_pausemenu (Advanced Pause Menu)
    French (FR) locale
    ────────────────────────────────────────────────────────────
    Français, tutoiement informel ("tu") — même ton que apex_banking.
    Conserve EXACTEMENT le même jeu de clés que en.lua (maître) ; toute
    clé manquante retombe sur l'anglais. Libellés d'UI courts et en
    majuscules là où l'original l'est aussi.
]]

Locales = Locales or {}
Locales.fr = {
    -- ── Marque ─────────────────────────────────────────────
    brand_tagline       = 'Ta maison à Los Santos.',
    home_welcome        = 'Bon retour,',

    -- ── Navigation (barre supérieure) ──────────────────────
    nav_home            = 'ACCUEIL',
    nav_map             = 'CARTE',
    nav_rules           = 'RÈGLES',
    nav_pages           = 'PAGES',
    nav_keybinds        = 'TOUCHES',
    nav_settings        = 'PARAMÈTRES DU JEU',
    nav_ui              = 'PARAMÈTRES UI',

    -- ── Boutons (génériques / partagés) ────────────────────
    btn_quit            = 'QUITTER LE JEU',
    btn_open            = 'OUVRIR',
    btn_admin_mode      = 'MODE ADMIN',
    btn_save            = 'ENREGISTRER',
    btn_saved           = 'Enregistré',
    btn_cancel          = 'ANNULER',
    btn_edit            = 'MODIFIER',
    btn_preview         = 'APERÇU',
    btn_add             = 'AJOUTER',
    btn_delete          = 'SUPPRIMER',
    btn_set_gps         = 'DÉFINIR GPS',
    btn_reset           = 'RÉINITIALISER',
    btn_see_more        = 'Voir plus',

    -- ── Fenêtre de confirmation de sortie ──────────────────
    confirm_quit_title  = 'Quitter vers le bureau ?',
    confirm_quit_desc   = 'Tu es sur le point de fermer le jeu. Toute progression non enregistrée pourrait être perdue.',

    -- ── Lignes d'info du joueur (barre latérale) ───────────
    info_job            = 'MÉTIER',
    info_gang           = 'GANG',
    info_cash           = 'ESPÈCES',
    info_bank           = 'BANQUE',
    info_playtime       = 'TEMPS DE JEU',
    info_players        = 'JOUEURS EN LIGNE',

    -- ── Bloc réseaux sociaux ───────────────────────────────
    socials_title       = 'RÉSEAUX SOCIAUX',
    socials_desc        = 'Rejoins la communauté et reste informé.',

    -- ── Cartes du panneau principal ────────────────────────
    map_card_title      = 'CARTE',
    map_card_desc       = 'Repère-toi grâce à la Carte de Los Santos.',
    settings_card_title = 'PARAMÈTRES DU JEU',
    settings_card_desc  = 'Accès rapide au menu des paramètres du jeu.',

    -- ── Panneau actualités / annonces ──────────────────────
    news_title          = 'ACTUALITÉS DU PROJET',
    news_desc           = 'Dernières mises à jour et annonces.',
    news_empty          = 'Aucune annonce pour le moment. Reviens bientôt !',

    -- ── Panneau des règles ─────────────────────────────────
    rules_title         = 'RÈGLES DU SERVEUR',
    rules_empty         = 'Aucune règle n\'a encore été publiée.',
    rule_point          = 'Règle',
    rule_subpoint       = 'Sous-règle',

    -- ── Panneau des pages ──────────────────────────────────
    pages_title         = 'PAGES',
    pages_empty         = 'Aucune page disponible pour l\'instant.',
    page_new            = 'Nouvelle Page',

    -- ── Panneau des touches ────────────────────────────────
    keybinds_title      = 'TOUCHES',
    keybinds_empty      = 'Aucune touche n\'a encore été listée.',
    keybind_action      = 'ACTION',
    keybind_key         = 'TOUCHE',
    keybind_press       = 'Appuie sur une touche…',
    keybind_dup         = 'Cette touche est déjà utilisée.',
    keyboard_hint       = 'Cliquez sur une touche du clavier pour l’assigner.',
    keyboard_select     = 'Choisissez une touche pour « %s » — cliquez sur le clavier ou appuyez sur une touche.',
    keyboard_assigned   = '« %s » assignée à %s.',
    keyboard_map_hint   = 'Les touches en surbrillance sont déjà assignées.',

    -- ── Panneau des paramètres UI ──────────────────────────
    ui_title            = 'PARAMÈTRES UI',
    ui_theme            = 'Thème',
    ui_theme_dark       = 'Sombre',
    ui_theme_light      = 'Clair',
    ui_accent           = 'Couleur d\'Accent',
    ui_language         = 'Langue',
    ui_map_anim         = 'Animation de Tenue de Carte',
    ui_reset            = 'Réinitialiser par Défaut',
    ui_reset_done       = 'Paramètres UI réinitialisés aux valeurs par défaut.',

    -- ── Éditeur de texte enrichi ───────────────────────────
    editor_bold         = 'Gras',
    editor_italic       = 'Italique',
    editor_underline    = 'Souligné',
    editor_list         = 'Liste à Puces',
    editor_numlist      = 'Liste Numérotée',
    editor_link         = 'Insérer un Lien',
    editor_image        = 'Insérer une Image',
    editor_link_prompt  = 'Saisis l\'URL du lien :',
    editor_image_prompt = 'Saisis l\'URL de l\'image :',
    editor_body_ph      = 'Écris le contenu ici…',
    editor_title_ph     = 'Titre…',

    -- ── Notifications (toasts) ─────────────────────────────
    notify_saved        = 'Modifications enregistrées avec succès.',
    notify_no_perm      = 'Tu n\'as pas la permission de faire cela.',
    notify_waypoint_set = 'Point GPS défini',
    notify_dup_key      = 'Touche en double — choisis-en une autre.',
    notify_error        = 'Une erreur est survenue. Réessaie.',
    notify_copied       = 'Copié dans le presse-papiers',
}
