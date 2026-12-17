fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-progression'
author 'Vice Beach Roleplay'
description 'Progression hub: /progress, achievements, level rewards, titles, referrals'
version '1.0.0'

dependencies { 'qb-core', 'oxmysql', 'vbrp-economy', 'vbrp-ui' }

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/prog.css',
    'html/prog.js',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'config.lua',
    'server/sha256.lua',
    'server/main.lua',
    'server/referral.lua',
}

client_scripts {
    'client/main.lua',
}

server_exports {
    'GetReferralInfo', 'AdminListReferrals', 'AdminRevokeReferral', 'AdminReleaseReferral',
    'ListAchievementDefs', 'GetLevelRewards', 'GetPerks', 'ConsumePerk', 'RefundPerk', 'GetTitle',
}