fx_version 'cerulean'
games {'gta5'}

author 'ForgeX Scripts'
description 'FX Legion Square Fix - Fixes various issues in Legion Square area'
version '1.5'

this_is_a_map 'yes'

server_script 'server.lua'

data_file 'DLC_ITYP_REQUEST' 'stream/dt1_18_0.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/dt1_18_build3.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/hei_dt1_23_0.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/hi@dt1_18_0.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/hi@hei_dt1_23_0.ytyp'

escrow_ignore {
    'stream/*.ydr',
    'stream/*.yft',
    'server.lua'
}
dependency '/assetpacks'