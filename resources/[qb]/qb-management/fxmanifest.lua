fx_version 'cerulean'
game 'gta5'
lua54 'yes'
author 'Kakarot'
description 'Full business management system: dashboard, employees, time clock, payroll, finance, invoices, inventory, scheduling, applications, performance reviews, achievements, permissions, analytics, announcements, Discord'
version '2.0.0'

shared_scripts {
    '@vbrp-placer/shared/lookup.lua',
    '@qb-core/shared/locale.lua',
    'locales/en.lua',
    'locales/*.lua',
    'config.lua'
}

client_scripts {
    '@PolyZone/client.lua',
    '@PolyZone/BoxZone.lua',
    '@PolyZone/CircleZone.lua',
    '@PolyZone/ComboZone.lua',
    'client.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/core.lua',
    'server/timeclock.lua',
    'server/finance.lua',
    'server/shared_accounts.lua',
    'server/payroll.lua',
    'server/invoices.lua',
    'server/inventory.lua',
    'server/scheduling.lua',
    'server/applications.lua',
    'server/performance.lua',
    'server/settings.lua',
    'server/announcements.lua',
    'server/console.lua',
    'server/main.lua'
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/app.js',
    'html/style.css',
}

dependencies {
    '/server:7290',
    '/onesync',
    'qb-core',
    'qb-inventory',
    'qb-input',
    'oxmysql',
    'vbrp-placer',
}
