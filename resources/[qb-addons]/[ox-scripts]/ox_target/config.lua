-- ═══════════════════════════════════════════════════════════════════════════
--  ox_target — Apex restyle + Target Studio
--  Shared config (loaded on client AND server).
--
--  Everything visual here is a DEFAULT. An in-game admin (see `/oxtarget`) can
--  override the theme, the indicator and the animations live in the Target
--  Studio, and the choice is persisted server-side and synced to every player.
--
--  Design language mirrors the Apex scripts on this server (apex_banking /
--  apex_notify): brand blue #1F5EFF over a neutral, hue-free surface stack.
--  NO backdrop-filter is used anywhere in the NUI — it triggers CEF
--  transparency bugs that render as solid black boxes.
-- ═══════════════════════════════════════════════════════════════════════════

Config = {}

-- ── Admin access ────────────────────────────────────────────────────────────
-- Who may open `/oxtarget` (Target Studio) and create/edit job-gated targets.
-- Access is ALWAYS validated server-side; the client check is only cosmetic.
--
-- NOTE on job-gated custom targets: the `jobs` restriction hides the option
-- client-side (exactly like vanilla ox_target's `groups`). It is a visibility
-- gate, not a server authorisation. If a target fires a `serverEvent`, the
-- handler of THAT event must still validate the player's job/source itself —
-- never rely on the target alone to authorise a privileged server action.
Config.command      = 'oxtarget'                    -- chat command that opens the Target Studio
Config.npcCommand   = 'targetnpc'                   -- spawns/removes a demo NPC with showcase options (for recordings)
Config.adminAce     = 'ox_target.admin'             -- ace permission that grants access
Config.adminGroups  = { 'admin', 'superadmin' }     -- ESX groups (xPlayer.getGroup) that grant access

-- ── Theme (colours / surfaces) ──────────────────────────────────────────────
-- Apex design system: brand #1F5EFF, neutral near-black surfaces, Inter.
Config.theme = {
    accent        = '#1F5EFF',  -- Apex brand blue (accents, hover, active states)
    accentDark    = '#0048F0',  -- darker brand (gradients)
    surface       = '#0A0A0B',  -- panel base (surface-0)
    surfaceRaised = '#1A1A1B',  -- raised surface (surface-2)
    border        = '#26262A',  -- hairline borders
    text          = '#F4F4F5',  -- primary text
    textMuted     = '#A8A8AD',  -- secondary text
    iconColor     = '#5C7AFF',  -- default option icon colour (per-option override wins)
    panelOpacity  = 0.94,       -- 0..1 option card background opacity (no blur → keep high)
    radius        = 10,         -- px option card corner radius
    width         = 220,        -- px option card width
    font          = 'Inter',    -- 'Inter' | 'Rajdhani' | 'Oswald' | 'Nunito'
}

-- ── Indicator ("the eye") ───────────────────────────────────────────────────
-- Shown while targeting (Alt). Default is the drawn eye — no crosshair.
Config.eye = {
    style      = 'eye',       -- 'eye' | 'iris' | 'dot' | 'ring' | 'diamond' | 'reticle' | 'crosshair'
    size       = 34,          -- px
    color      = '#C6C6CC',   -- idle colour (no target under cursor)
    hoverColor = '#1F5EFF',   -- colour when a target is found (defaults to accent if empty)
    pulse      = true,        -- soft halo pulse while a target is hovered
    spin       = false,       -- slow rotation (iris dashes / legacy ring styles)
}

-- ── Animations ──────────────────────────────────────────────────────────────
Config.animation = {
    preset  = 'glide',  -- option entrance: 'glide' | 'slide' | 'fade' | 'pop' | 'flip' | 'rise' | 'none'
    speed   = 1.0,      -- multiplier (0.5 = twice as fast, 2 = half speed)
    stagger = true,     -- cascade the options in one-by-one
    hover   = 'glow',   -- on-hover effect: 'glow' | 'lift' | 'fill' | 'slide'
}

-- ── UI sounds (synthesised in the NUI, no audio files needed) ────────────────
Config.sound = {
    enabled = true,
    hover   = true,
    select  = true,
    volume  = 0.25,     -- 0..1
}

-- ── In-world zone sprites ────────────────────────────────────────────────────
-- The little dot drawn on target zones in the world. Colours follow the theme
-- accent by default but can be pinned here.
Config.sprite = {
    idleColor  = nil,   -- hex string or nil to derive from theme.textMuted
    hoverColor = nil,   -- hex string or nil to derive from theme.accent
    idleAlpha  = 175,   -- 0..255
    hoverAlpha = 255,
}

return Config
