Config = {}

Config.Enabled = false -- disabled: replaced by vbrp-dealership. The late `ensure [qb]` in server.cfg would otherwise still start this resource and spawn a second dealer ped.

Config.PedLocation = vector4(101.5997, -1508.7837, 29.2558, 77.5780)
Config.PedModel = "cs_siemonyetarian"
Config.TestDriveTime = 60
Config.FuelScript = 'ps-fuel'
Config.UseOxTarget = false
Config.DefaultGarage = 'centralgarage' -- garage recorded on a purchased vehicle; must be a key of qb-garages Config.Garages
Config.MaxShopDistance = 20.0 -- server rejects purchases from players further than this from Config.PedLocation
Config.MaxPropsBytes = 60000 -- reject saved vehicle properties larger than this

Config.Categories = {
    ["sports"] = "Sports",
    ["sportsclassic"] = "Sports Classic",
    ["super"] = "Super",
    ["sedans"] = "Sedans",
    ["muscle"] = "Muscle",
    ["suvs"] = "SUVs",
    ["coupes"] = "Coupes",
    ["compacts"] = "Compacts",
    ["motorcycles"] = "Motorcycles",
    ["off-road"] = "Off-Road",
    ["vans"] = "Vans"
}

Config.Vehicles = {}