Config = {}



Config.Settings = {
    ['Framework'] = 'qb',
    ['SQL'] = 'oxmysql',
    ['Force_Last_Location_For_Dead'] = true,
}



Config.Spawns = {
    {
        Spawn_ID = "1",
        Cam_Coords = vector3(-1008.5387, -163.5451, 41.5361),
        Spawn_Coords = vector4(-1021.2880, -263.0710, 38.0378, 65.8554),
        Label = "Lifeinvader",
        Description = "The surrounding area of the Lifeinvader building is an orderly and modern business district. There is a large car park in front and several cafes and shops in the surrounding area. The area is generally quiet and clean, major events are rare.",
        Image = "./img/1_icon.png",
        Banner = "./img/1_banner.png",
    },
    {
        Spawn_ID = "2",
        Cam_Coords = vector3(-1909.2043, -1255.0238, 12.6297),
        Spawn_Coords = vector4(-1845.6074, -1196.9731, 18.1849, 164.0252),
        Label = "Beach",
        Description = "The Beach is full of wide beaches, walking paths and cafes. The seafront location offers a relaxing atmosphere. Sunbathers, walkers and various activities are frequently seen on the beach.",
        Image = "./img/2_icon.png",
        Banner = "./img/2_banner.png",
    },
    {
        Spawn_ID = "3",
        Cam_Coords = VBRP.Get('spawn_pd_cam'),   -- saved in the database, move with /placer
        Spawn_Coords = VBRP.Get('spawn_pd'),
        Label = "Police Department",
        Description = "The LSPD headquarters is the main headquarters of the city's security forces. It is a large police station, full of police vehicles and officers. The neighbourhood is characterised by heavy traffic and security measures.",
        Image = "./img/3_icon.png",
        Banner = "./img/3_banner.png",
    },
    {
        Spawn_ID = "4",
        Cam_Coords = vector3(-72.0383, -1704.7972, 29.2746),
        Spawn_Coords = vector4(6.7223, -1674.5109, 28.3067, 201.2336),
        Label = "Megamall",
        Description = "The Megamall area on Southside includes a large shopping centre and a large car park. The area is generally busy, with a variety of shops and eateries in the vicinity. Traffic density and mobility are common.",
        Image = "./img/4_icon.png",
        Banner = "./img/4_banner.png",
    },
    {
        Spawn_ID = "5",
        Cam_Coords = vector3(364.1602, -263.4042, 53.9553),
        Spawn_Coords = vector4(302.5735, -274.6289, 53.1670, 337.8553),
        Label = "Pinkgcage Motel",
        Description = "Pinkcage Motel is a colourful and attractive motel. It is surrounded by a large car park and some simple shops. The area is generally quiet, but there may be some interesting people around.",
        Image = "./img/5_icon.png",
        Banner = "./img/5_banner.png",
    }
}