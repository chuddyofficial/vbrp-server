local Translations = {
    info = {
        store_prompt = '[E] Store Vehicle',
        open_prompt = '[E] Department Fleet',
        workshop_prompt = '[E] Vehicle Workshop',
        repairing = 'Repairing vehicle...',
        all_ranks = 'All ranks',
        key_label = 'Police garage: open the fleet or store the vehicle',
        workshop_key_label = 'Police garage: open the vehicle workshop',
    },
    error = {
        already_out = 'You already have a department vehicle out',
        not_authorized = 'You are not authorized for this vehicle',
        no_vehicle = 'You must be in a vehicle',
        canceled = 'Canceled..',
        not_on_duty = 'You must be on duty to use the department fleet',
        fleet_failed = 'The fleet could not be loaded, try again',
        rank_required = 'Requires %{rank}',
        wrong_department = 'This vehicle is not issued to your department',
        none_available = 'No units of this vehicle are available right now',
        model_missing = 'This vehicle is not installed on this server',
        no_free_bay = 'Every bay is occupied, clear one and try again',
        cooldown = 'Wait %{seconds}s before taking out another vehicle',
        slow_down = 'Slow down and try again in a moment',
        spawn_failed = 'The vehicle could not be spawned, try again',
        no_unit_out = 'You have no department vehicle in service',
        unit_occupied = 'The vehicle is occupied and cannot be recalled',
        store_failed = 'You cannot store this vehicle',
        not_driver = 'You must be driving the vehicle to store it',
        invalid_request = 'Invalid request',
        workshop_driver = 'You must be driving the vehicle to use the workshop',
        workshop_failed = 'That change could not be applied',
    },
    success = {
        stored = 'Vehicle stored',
        recalled = 'Your unit was returned to the fleet',
        repaired = 'Vehicle repaired',
        livery_set = 'Livery updated',
        issued = 'Vehicle issued',
    },
}

Lang = Lang or Locale:new({
    phrases = Translations,
    warnOnMissing = true
})
