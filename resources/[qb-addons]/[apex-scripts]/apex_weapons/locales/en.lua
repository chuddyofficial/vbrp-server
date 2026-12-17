--[[
    Apex Weapon Lab: English (en)
    ────────────────────────────────────────────────────────────
    Everything this language needs lives in this one file:
      · the top-level keys are the messages Lua shows (chat,
        framework/ox_lib notifications, server replies)
      · ui = every string the studio interface renders

    To add a language: copy this file, translate the values,
    rename the table (Locales.xx) and set Config.locale = 'xx'.
    Anything you leave out falls back to English key by key,
    so a partial translation is safe to ship.

    The 140+ CWeaponInfo field names/descriptions are technical
    XML terminology and stay in English on purpose: they must
    match the real weapons.meta fields the AI and the XML view
    talk about.
]]

Locales = Locales or {}
Locales.en = {
    -- ─── Messages shown by the game (not the interface) ───
    studio_title        = 'Weapon Lab',
    no_permission       = 'You do not have access to the Weapon Lab.',
    target_model_failed = 'Target model could not load: %s',
    range_enter_failed  = 'Could not enter the range (see F8/console).',
    meta_reloaded       = 'weapons.meta hot-loaded: weapon re-equipped',

    -- ─── Studio interface ───────────────────────────────
    ui = {
        studio_sub        = 'Weapon Lab',

        -- sidebar
        tab_damage        = 'Damage',
        tab_accuracy      = 'Accuracy & Recoil',
        tab_timing        = 'Fire Rate & Timing',
        tab_range         = 'Range & Falloff',
        tab_ammo          = 'Ammo & Clip',
        tab_camera        = 'Camera',
        tab_hud           = 'HUD & Reticule',
        tab_fx            = 'Audio & FX',
        tab_flags         = 'Flags',
        tab_attach        = 'Attachments',
        tab_recoil        = 'Recoil FX',
        tab_testrange     = 'Range',
        tab_presets       = 'Presets',
        tab_xml           = 'XML',
        reset_weapon      = 'Reset weapon',

        -- topbar
        btn_equip         = 'Equip',
        btn_ammo          = 'Ammo',
        badge_edited      = 'edited',
        change_weapon     = 'Change weapon',
        search_ph         = 'Search all 140+ properties…',

        -- toasts / feedback
        equipped          = 'Equipped with ammo',
        ammo_refilled     = 'Ammo refilled',
        weapon_reset      = 'Weapon reset to baseline',
        all_applied       = 'All changes applied',
        counters_reset    = 'Counters reset',
        ui_error          = 'UI error: ',

        -- flags panel
        flags_intro       = 'Engine flags from <code>&lt;WeaponFlags&gt;</code>. Unknown flags already on the weapon are kept under <b>Custom</b>: nothing is ever lost by opening it here.',
        flags_custom      = 'Custom flags',
        flags_result      = 'Resulting string',

        -- attachments panel
        attach_intro      = 'Components this weapon actually accepts (probed live against the game) and the finish tint. Changes apply to your ped instantly.',
        attach_tint       = 'Tint / finish',
        attach_components = 'Components',
        attach_none       = 'This weapon accepts no known components.',

        -- AI assistant
        ai_title          = 'AI Assistant',
        ai_hello_title    = 'Tuning assistant',
        ai_hello_sub      = 'Ask in plain language. It knows every field on this bench and the current values of the weapon in hand.',
        ai_ph             = 'Ask the assistant…',
        ai_ask            = 'Ask',
        ai_thinking       = 'Thinking…',
        ai_off            = 'The assistant is switched off in the config (Config.ai.enabled).',
        ai_no_answer      = 'The assistant did not answer.',
        ai_apply          = 'Apply',
        ai_applied        = 'Applied',
        ai_apply_all      = 'Apply all {n}',
        ai_chip1          = 'Headshots to kill?',
        ai_q1             = 'How many headshots does this weapon need to kill a full-health player?',
        ai_chip2          = 'Make it 4 headshots',
        ai_q2             = 'Make this weapon require exactly 4 headshots to kill an unarmoured player.',
        ai_chip3          = 'Competitive SMG feel',
        ai_q3             = 'Tune this like a competitive SMG: fast TTK up close, weak at range.',
        ai_chip4          = '-30% recoil',
        ai_q4             = 'Reduce the recoil by about 30% but keep the spread as it is.',

        -- recoil designer
        rec_intro         = 'Cinematic recoil layered over the meta: interpolated camera kick, climb curves, layered blur and a muzzle ring. Designed per <b>class</b>; the class of the weapon in hand is preselected.',
        rec_class         = 'Weapon class',
        rec_enabled       = 'Profile enabled',
        rec_pattern       = 'Pattern',
        rec_proc          = 'Procedural',
        rec_recorded      = 'Recorded',
        rec_record        = 'Record spray',
        rec_use           = 'Use recording',
        rec_hint          = 'Record closes the lab so you can fire a burst: reopen it and the captured pattern is waiting here.',
        rec_save          = 'Save profile to server',
        rec_scope_on      = 'Config.recoil.applyToEveryone is ON: saved profiles shape recoil for every player on the server.',
        rec_scope_off     = 'Saved profiles apply to lab users. Turn on Config.recoil.applyToEveryone to make them a server-wide gameplay feature.',
        rec_saved         = 'Recoil profile saved',
        rec_save_failed   = 'Could not save the profile',
        rec_recording     = 'Recording: fire a burst, then reopen the lab',
        rec_captured      = 'Captured {n} shots',
        rec_nothing       = 'Nothing captured: fire while recording',
        rec_pattern_used  = 'Recording set as the spray pattern',
        rec_kickUp        = 'Vertical kick',
        rec_kickSide      = 'Horizontal kick',
        rec_sideBias      = 'Side bias',
        rec_randomness    = 'Randomness',
        rec_climb         = 'Climb rate',
        rec_recovery      = 'Recovery',
        rec_smoothing     = 'Smoothing',
        rec_blurStrength  = 'Blur strength',
        rec_blur          = 'Layered blur pulse',
        rec_ring          = 'Muzzle ring',

        -- testing range
        rng_title         = 'Testing range',
        rng_sub           = 'Teleports you to a clear firing line and remembers where you were.',
        rng_on_title      = 'On the range',
        rng_on_sub        = 'Everything you fire is being measured. Leaving restores your position.',
        rng_enter         = 'Enter range',
        rng_leave         = 'Leave range',
        rng_session       = 'Session',
        rng_inf_ammo      = 'Infinite ammo',
        rng_hud           = 'Ballistics debug HUD',
        rng_numbers       = 'Floating damage numbers',
        rng_reset         = 'Reset counters',
        rng_targets       = 'Target manager',
        rng_alive         = '{a}/{t} alive',
        rng_behavior      = 'Behavior',
        b_stationary      = 'Stationary',
        b_patrol          = 'Patrol',
        b_armored         = 'Armored',
        b_fleeing         = 'Fleeing',
        b_combat          = 'Combat',
        rng_layout        = 'Layout',
        l_line            = 'Firing line',
        l_arena           = 'Arena',
        l_staggered       = 'Staggered',
        rng_count         = 'Targets',
        rng_dist          = 'Distance',
        rng_health        = 'Health',
        h_god             = 'God',
        rng_respawn       = 'Auto-respawn',
        rng_spawn         = 'Spawn targets',
        rng_clear         = 'Clear',
        rng_up            = '{n} target(s) up',
        rng_spawn_failed  = 'Could not spawn targets',
        rng_enter_first   = 'enter the range first',

        -- presets
        pr_save_title     = 'Save current tune',
        pr_name_ph        = 'Preset name…',
        pr_save           = 'Save',
        pr_inc_recoil     = 'Include recoil profile',
        pr_import         = 'Import share code',
        pr_empty          = 'No presets yet. Tune something and save it: presets carry values, flags and (optionally) the recoil profile.',
        pr_fields         = '{n} fields',
        pr_recoil_tag     = '+recoil',
        pr_apply          = 'Apply',
        pr_share          = 'Share',
        pr_saved          = 'Preset saved',
        pr_deleted        = 'Preset deleted',
        pr_applied        = 'Preset applied: {n} value(s)',
        pr_unavailable    = 'Preset unavailable',
        pr_name_needed    = 'Give the preset a name',
        pr_nothing        = 'Nothing edited to save',
        pr_save_failed    = 'Could not save',
        pr_code_title     = 'Share code: copy and send it',
        pr_code_paste     = 'Paste a share code',
        pr_imported       = 'Share code imported',
        pr_import_failed  = 'Import failed',
        pr_code_invalid   = 'That is not a valid share code',

        -- XML
        xml_changed       = '{n} field(s) changed',
        xml_copy          = 'Copy',
        xml_export        = 'Export .meta',
        xml_write         = 'Write & hot-load',
        xml_hint          = 'Live XML of this weapon\'s <code>CWeaponInfo</code>. Changed lines glow blue. <b>Write &amp; hot-load</b> writes only the changed fields as a patch into <span class="mono">meta/weapons_custom.meta</span> inside this resource and restarts it: no server restart, players just re-equip and your edits come back with the lab.',
        xml_copied        = 'XML copied',
        xml_exported      = 'Exported to {f}',
        xml_export_failed = 'Export failed',
        xml_written       = 'Written. Restarting the lab to mount the meta, weapons re-equip in a moment',
        xml_write_failed  = 'Write failed',
        xml_no_ace = 'Auto hot-load looks off: this resource may not be allowed to restart itself. Add <span class="mono">{ace}</span> to server.cfg and restart the <b>server</b> once (a resource restart is not enough, server.cfg is only read at boot). Write still lands the file either way, and you can mount it with <span class="mono">restart {res}</span> in the console. Already added it and still see this? Run <span class="mono">apexweapons_hotload</span> in the server console: it prints exactly what the permission check sees.',
        xml_written_manual = 'Written to meta/weapons_custom.meta. Run restart {res} in the console to mount it',
        xml_nothing       = 'Nothing edited on this weapon yet',
        xml_restored      = 'weapons.meta hot-loaded. Your edits were restored',
        xml_written_title = 'Weapons in weapons_custom.meta',
        xml_written_empty = 'No weapon patched yet',
        xml_revert        = 'Revert',
        xml_reverted      = 'Patch removed. Vanilla values return after players reconnect',
        pk_custom_title   = 'Custom weapons',
        pk_add_ph         = 'Add an addon weapon by name: weapon_mygun',
        pk_add            = 'Add',
        pk_added          = '{w} is on the bench. Import its .meta from the XML tab to start from its real values',
        pk_bad_name       = 'Weapon names look like WEAPON_MYGUN',
        pk_remove         = 'Remove from this list',
        pk_imported_tag   = 'imported',
        pk_not_loaded     = 'not loaded',
        xml_import        = 'Import .meta',
        xml_import_title  = 'Paste a <Item type="CWeaponInfo"> or a whole weapons.meta. Leave empty to load imports/{w}.meta from the resource',
        xml_import_ok     = 'Imported {n} field(s) into {w} as the new baseline',
        xml_import_many   = 'Imported {n} weapon(s): {list}',
        xml_import_none   = 'No <Item type="CWeaponInfo"> found in that XML',
        xml_import_bad    = 'That is not valid XML',
        xml_import_file   = 'Loaded {f}',
        xml_import_nofile = 'No file found. Put it at imports/{w}.meta (or exports/{w}.meta) inside apex_weapons',

        -- weapon picker / prompt
        pk_title          = 'Choose weapon',
        pk_ph             = 'Search weapons…',
        pm_cancel         = 'Cancel',
        pm_ok             = 'OK',
        pm_done           = 'Done',
        pm_import         = 'Import',

        -- ballistics HUD
        hud_ballistics    = 'BALLISTICS',
        hud_pattern       = 'RECOIL PATTERN',
        hud_lastkill      = 'LAST KILL · {n} shot(s) · {t}s TTK',
    },
}
