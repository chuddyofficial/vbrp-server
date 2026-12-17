local Translations = {
    commands = {
        start_description = 'Start a solo Ballas shootout at Grove Street (instanced)',
        stop_description = 'Stop your active Ballas shootout',
    },

    info = {
        already_active = 'You already have a shootout running!',
        session_start = 'You have been moved to an instanced Grove Street. Ballas incoming...',
        session_end_stopped = 'Shootout ended. You have been returned to your original location.',
        wave_start = 'Wave %{wave}: %{count} Ballas incoming!',
        wave_cleared = 'Wave %{wave} cleared! +$%{reward}',
    },
}

Lang = Lang or Locale:new({
    phrases = Translations,
    warnOnMissing = true
})
