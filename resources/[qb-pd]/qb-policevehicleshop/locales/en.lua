local Translations = {
    info = {
        browse_vehicles = 'Browse Department Vehicles',
    },
    error = {
        access = 'You must be on-duty police to do that',
        no_fleet = 'No department vehicles are available to your agency',
        too_far = 'You are too far from the fleet desk',
        busy = 'Your previous request is still being processed',
        cooldown = 'Please wait %{seconds} seconds before issuing another vehicle',
        invalid_vehicle = 'Invalid vehicle selection',
        invalid_location = 'Invalid spawn location',
        invalid_options = 'Invalid vehicle configuration',
        rank = 'You need to be %{rank} or higher for this vehicle',
        no_funds = 'You do not have enough cash',
        fleet_full = 'The fleet already holds the maximum number of this model. Take one from the police garage',
        max_out = 'You already have a fleet vehicle out. Store it at the police garage first',
        bay_blocked = 'That spawn location is occupied. Choose another one',
        purchase_failed = 'The vehicle could not be registered. You were not charged',
        no_claim = 'There is no vehicle waiting to be delivered',
        spawn_failed = 'The vehicle is registered but could not be delivered. Collect it from the police garage',
        preview_failed = 'This vehicle could not be loaded for preview',
        generic = 'Something went wrong. Please try again',
    },
    success = {
        purchased = 'Vehicle issued',
        purchased_paid = 'Vehicle purchased for $%{price}',
    },
}

Lang = Lang or Locale:new({
    phrases = Translations,
    warnOnMissing = true
})
