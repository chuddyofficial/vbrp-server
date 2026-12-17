local Translations = {
    error = {
        finish_work = "Finish your current assignment first",
        vehicle_not_correct = "This is not the car dispatch sent you for",
        failed = "You have failed",
        not_towing_vehicle = "You must be in your towing vehicle",
        too_far_away = "You are too far away",
        no_deposit = "$%{value} deposit required",
        not_on_duty = "You must be a tow driver and on duty",
        have_truck = "You already have a tow truck out",
        no_truck = "You have no tow truck. Take one from the depot first",
        no_bay = "Every bay is blocked, try again in a moment",
        slow_down = "Slow down",
        spawn_failed = "The truck could not be prepared, try again",
    },
    success = {
        paid_with_cash = "$%{value} deposit paid with cash",
        paid_with_bank = "$%{value} deposit paid from bank",
        refund_to_bank = "$%{value} deposit returned to your bank",
        truck_returned = "Truck handed back",
    },
    menu = {
        header = "Available Trucks",
        close_menu = "Close Menu",
    },
    mission = {
        towing_vehicle = "Hoisting the vehicle...",
        untowing_vehicle = "Lowering the vehicle...",
        vehicle_towed = "Vehicle hoisted",
        vehicle_takenoff = "Vehicle taken off",
        dispatch_on = "Dispatch is looking for a call...",
        dispatch_off = "You are off dispatch",
        goto_dest = "Take the vehicle to %{dest}",
    },
    info = {
        tow = "Place a car on the back of your flatbed",
        toggle_npc = "Request / cancel a dispatch call",
        towstatus = "Show your towing career and the current call",
    },
    label = {
        payslip = "Career status",
        vehicle = "Vehicle",
        npcz = "Call location",
        take_truck = "Take a tow truck",
        return_truck = "Hand the truck back",
        dispatch = "Request / cancel a call",
        hoist = "Hoist onto the flatbed",
        unhoist = "Lower the vehicle",
        call_blip = "Tow call",
        dest_blip = "Drop-off",
    }
}

Lang = Lang or Locale:new({
    phrases = Translations,
    warnOnMissing = true
})
