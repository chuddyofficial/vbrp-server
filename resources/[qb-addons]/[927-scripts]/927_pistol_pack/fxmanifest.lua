fx_version 'cerulean'
games {'gta5'}

description '927 Pistol Pack - 6 custom pistols (G17 Gen3, Glock 20 10mm, G19 Grip, Fake 23, Fake 45, Jeff 23)'

files{
	'metas/**/*.meta',
	'stream/**/*.yft',
	'stream/**/*.ytd',
	'stream/**/*.ydr',
}

data_file 'WEAPONCOMPONENTSINFO_FILE' 'metas/**/weaponcomponents.meta'
data_file 'WEAPON_METADATA_FILE' 'metas/**/weaponarchetypes.meta'
data_file 'WEAPON_ANIMATIONS_FILE' 'metas/**/weaponanimations.meta'
data_file 'PED_PERSONALITY_FILE' 'metas/**/pedpersonality.meta'
data_file 'WEAPONINFO_FILE' 'metas/**/weapons.meta'

client_script 'cl_weaponNames.lua'
