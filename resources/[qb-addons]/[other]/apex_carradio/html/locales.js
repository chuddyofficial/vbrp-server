/* apex_carradio · html/locales.js
   ═══════════════════════════════════════════════════════════════════════════
   THE TRANSLATIONS, AND WHY THEY LIVE IN .js FILES RATHER THAN .json

   CEF will not `fetch()` a file:// sibling — the NUI page is loaded from a
   file URL and XHR against another file URL is blocked as cross-origin. So a
   locale that arrives as JSON has to come through the CLIENT, which means the
   whole interface is untranslated for the frame between the page loading and
   the first `open` message. These are plain script tags instead: they are
   parsed with the page, so `L()` works from the first line of app.js.

   ═══ WHERE EVERYTHING IS ═══════════════════════════════════════════════════
   html/locales.js        THIS FILE: English, the reference, and the table
   html/locales/pt.js     one file per language: pt · es · fr · de
   locales/pt.lua         the same languages for the notifications raised from
                          Lua (they never pass through this page)

   ═══ TWO KINDS OF KEY ══════════════════════════════════════════════════════
   'nav.go': 'Go'                 a SEMANTIC key. English lives below, in `en`.
   'Open live video': 'Abrir…'    a TEXT key: the key IS the English sentence.
                                  It has no entry in `en` and needs none —
                                  a language that lacks it shows the key, which
                                  is the English.
   Either way a missing translation falls back to English, key by key, so a
   half-finished language shows English for the parts you have not done rather
   than blanks.

   ═══ HOW TO ADD A LANGUAGE ═════════════════════════════════════════════════
   1. Copy html/locales/pt.js to html/locales/xx.js. Change `CP_LOCALES.pt` to
      `CP_LOCALES.xx`, set 'lang.name' to the language's name IN ITSELF and
      'lang.tag' to its BCP-47 tag (dates are written by the browser from it),
      then translate the right-hand side of each pair.
   2. Add the file in two places: a <script> line in html/index.html next to
      the others, and a line in `files` in fxmanifest.lua.
   3. Do the same for locales/pt.lua → locales/xx.lua (+ client_scripts).
   4. Optional: Config.DefaultLocale = 'xx' to make it what new players get.
   The Settings › Display › Language picker lists whatever is loaded.

   ⚠ THE KEYS ARE THE CONTRACT. Never translate a key, only a value. And keep
   the `{}` placeholders: `L('nav.inMetres', {d: 300})` fills them in, and a
   translation that drops one loses the number with it.

   ⚠ LENGTH IS A REAL CONSTRAINT HERE. This is a 1280×720 surface with fixed
   px layouts — a button that fits "Save here" in English will clip if a
   translation runs long. German and Portuguese both run ~25% longer than
   English; where that was going to break something the translations are
   deliberately terser than a literal one would be.

   ⚠ WHAT IS NOT TRANSLATED, ON PURPOSE. The spoken guidance and VERA's voice:
   they are an English neural voice reading English sentences (VERA answers in
   the driver's own language when the AI model is reachable). Names of things
   the driver or the server created — contacts, playlists, places, jobs.   */

window.CP_LOCALES = {

  /* ─────────────────────────────────────────────────────────────────────
     ENGLISH — the reference. Every other language falls back to this key
     by key, so this block must stay COMPLETE. Text keys (see above) are
     their own English and are not listed here.
     ───────────────────────────────────────────────────────────────────── */
  en: {
    'lang.name': 'English',
    'lang.tag': 'en-GB',

    /* ── chrome ── */
    'ui.home': 'Home',
    'ui.allApps': 'All apps',
    'ui.back': 'Back',
    'ui.theme': 'Theme',
    'ui.assistant': 'Voice assistant',
    'ui.search': 'Search',
    'ui.driver': 'Driver',
    'ui.vehicle': 'Vehicle',
    'ui.installed': '{n} installed',
    'ui.ofTotal': '{n} of {total}',
    'ui.noResults': 'No results for “{q}”',
    'ui.on': 'On',
    'ui.off': 'Off',
    'ui.save': 'Save',
    'ui.cancel': 'Cancel',
    'ui.done': 'Done',
    'ui.delete': 'Delete',
    'ui.reset': 'Reset',
    'ui.loading': 'Loading…',

    /* ── home ── */
    'home.weather': 'Weather',
    'home.cabin': 'Cabin',
    'home.recent': 'Recent',
    'home.phone': 'Phone',
    'home.nothingPlaying': 'Nothing playing',
    'home.arriving': 'Arriving',
    'home.distance': 'Distance',
    'home.destination': 'Destination',
    'home.noDestination': 'No destination',
    'home.noRoute': 'No route',
    'home.openNav': 'Open Navigation to set one',
    'home.end': 'End',
    'home.recentre': 'Recentre on the car',
    'home.zoomIn': 'Zoom in',
    'home.zoomOut': 'Zoom out',
    'home.fan': 'Fan {n}',
    'home.acOn': 'A/C on',
    'home.acOff': 'A/C off',

    /* ── quick toggles ── */
    'qt.locked': 'Locked',
    'qt.unlocked': 'Unlocked',
    'qt.engineOn': 'Engine On',
    'qt.engineOff': 'Engine Off',
    'qt.lights': 'Lights',
    'qt.roof': 'Roof',

    /* ── vehicle · car controls (the zone map and the rail) ── */
    'veh.doors': 'Doors',
    'veh.windows': 'Windows',
    'veh.glow': 'Underglow',
    'veh.openAll': 'Open all',
    'veh.closeAll': 'Close all',
    'veh.allDown': 'All down',
    'veh.allUp': 'All up',
    'veh.glowAll': 'All',
    'veh.glowParty': 'Party',
    'veh.glowOff': 'Off',
    'veh.engine': 'Engine',
    'veh.lock': 'Lock',
    'veh.lights': 'Lights',
    'veh.belt': 'Belt',
    'veh.seat': 'Driver',
    'veh.fl': 'Front left',
    'veh.fr': 'Front right',
    'veh.rl': 'Rear left',
    'veh.rr': 'Rear right',
    'veh.hood': 'Hood',
    'veh.trunk': 'Trunk',
    'veh.front': 'Front',
    'veh.rear': 'Rear',
    'veh.left': 'Left',
    'veh.right': 'Right',
    'veh.noZones': 'No doors or windows on this vehicle',
    'veh.fuel': 'Fuel',
    'veh.condition': 'Condition',
    'veh.seats': 'Seats',
    'veh.colour': 'Colour',
    'veh.custom': 'Custom',

    /* ── app names and their one-word hints ── */
    'app.nav': 'Navigation',        'hint.nav': 'GPS',
    'app.phone': 'Phone',           'hint.phone': 'LTE',
    'app.messages': 'Messages',     'hint.messages': 'Local',
    'app.music': 'Music',           'hint.music': 'YouTube · Radio',
    'app.vehicle': 'Vehicle',       'hint.vehicle': 'Live',
    'app.climate': 'A/C & Heat',    'hint.climate': 'Dual zone',
    'app.cameras': 'Cameras',       'hint.cameras': 'Sensors',
    'app.autopark': 'Auto Park',    'hint.autopark': 'Beta',
    'app.store': 'Store',           'hint.store': 'Get apps',
    'app.diag': 'Diagnostics',      'hint.diag': 'Systems',
    'app.sos': 'Emergency',         'hint.sos': 'Dispatch',
    'app.settings': 'Settings',     'hint.settings': '',
    'app.weather': 'Weather',       'hint.weather': 'Live',
    'app.podcasts': 'Podcasts',     'hint.podcasts': 'Library',
    'app.fuel': 'Gas & Charge',     'hint.fuel': 'Nearby',
    'app.wallet': 'Wallet',         'hint.wallet': 'Secure',
    'app.calendar': 'Calendar',     'hint.calendar': '',
    'app.notes': 'Notes',           'hint.notes': 'Synced',
    'app.browser': 'Browser',       'hint.browser': 'LSweb',
    'app.calc': 'Calculator',       'hint.calc': '',
    'app.arcade': 'Arcade',         'hint.arcade': 'Parked only',
    'app.jobs': 'Dispatch',         'hint.jobs': 'Job board',
    'app.trip': 'Trip Computer',    'hint.trip': 'Measured',
    'app.compass': 'Compass',       'hint.compass': 'Heading',

    /* ── navigation ── */
    'nav.searchPlaceholder': 'Search address or place',
    'nav.savedPlaces': 'Saved places',
    'nav.nearbyPlaces': 'Nearby places',
    'nav.namePlaceholder': 'Name (e.g. Home)',
    'nav.saveHere': 'Save here',
    'nav.pinnedLocation': 'Pinned location',
    'nav.go': 'Go',
    'nav.noActiveRoute': 'No active route',
    'nav.tripComplete': 'Trip complete',
    'nav.voiceOn': 'Voice on',
    'nav.voiceOff': 'Voice off',
    'nav.voiceTitle': 'Spoken turn-by-turn guidance',
    'nav.fastest': 'Fastest route',
    'nav.arrived': 'Arrived',
    'nav.continue': 'Continue',
    'nav.onto': 'onto {street}',
    'nav.towards': 'towards {place}',
    'nav.atDestination': 'You are at your destination',
    'nav.voiceGuidanceOn': 'Voice guidance on',
    'nav.voiceGuidanceOff': 'Voice guidance off',

    /* turn instructions, on screen */
    'turn.1': 'Turn around',
    'turn.2': 'Follow the road',
    'turn.3': 'Turn left',
    'turn.4': 'Turn right',
    'turn.5': 'Continue straight',
    'turn.6': 'Keep left',
    'turn.7': 'Keep right',
    'turn.8': 'Make a U-turn',

    /* ── diagnostics ── */
    'diag.odometer': 'Odometer',
    'diag.totalFor': 'Total distance recorded for {plate}',
    'diag.tripA': 'Trip A',
    'diag.avgConsumption': 'Average consumption',
    'diag.currentSpeed': 'Current speed',
    'diag.componentStatus': 'Component status',
    'diag.requestMechanic': 'Request mechanic',
    'diag.tripReset': 'Trip A reset',
    'diag.fuel': 'Fuel',
    'diag.engine': 'Engine',
    'diag.tank': 'Tank',
    'diag.body': 'Body',
    'diag.tyres': 'Tyres',
    'diag.clean': 'Clean',
    'diag.engineBlock': 'Engine block',
    'diag.bodywork': 'Bodywork',
    'diag.fuelTank': 'Fuel tank',
    'diag.windshield': 'Windshield',
    'diag.transmission': 'Transmission',
    'diag.intact': 'Intact',
    'diag.runningRough': 'Running rough',
    'diag.damaged': 'Damaged',
    'diag.scuffed': 'Scuffed',
    'diag.dented': 'Dented',
    'diag.worn': 'Worn',
    'diag.leaking': 'Leaking',
    'diag.burstTyre': 'Burst tyre',
    'diag.chipped': 'Chipped',
    'diag.cracked': 'Cracked',
    'diag.slipping': 'Slipping',

    /* ── settings ── */
    'set.display': 'Display',
    'set.audio': 'Audio',
    'set.sidebar': 'Sidebar',
    'set.vehicle': 'Vehicle',
    'set.about': 'About',
    'set.appearance': 'Appearance',
    'set.appearanceSub': 'Head unit light or dark mode',
    'set.toggleTheme': 'Toggle light / dark',
    'set.accent': 'Accent colour',
    'set.accentSub': 'Applies across the whole interface',
    'set.units': 'Speed units',
    'set.unitsSub': 'Applies to cluster and navigation',
    'set.language': 'Language',
    'set.languageSub': 'Interface language for this head unit',
    'set.screenSize': 'Screen size',
    'set.screenSizeSub': 'How large the head unit sits over the game',
    'set.hudPos': 'Drive HUD position',
    'set.hudPosSub': 'The turn card and now-playing pill, on screen with the tablet closed',
    'set.sidebarApps': 'Sidebar apps',
    'set.restoreDefaults': 'Restore defaults',
    'set.inSidebar': 'In the sidebar. Drag it or use the arrows to reorder.',
    'set.available': 'Available apps',
    'set.accentUpdated': 'Accent updated',
    'set.unitsChanged': 'Units changed',
    'set.languageChanged': 'Language changed',
    'set.hudMoved': 'Drive HUD moved to the {corner}',

    'hud.tl': 'Top left',
    'hud.tr': 'Top right',
    'hud.bl': 'Bottom left',
    'hud.br': 'Bottom right',
  },
};
