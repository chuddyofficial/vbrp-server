Config = {}

-- The API key is NOT stored here. Put it in server.cfg (never in a client file):
--     set vbrp_tts_key "paste-your-elevenlabs-key-here"
-- Optional: pick another voice with   set vbrp_tts_voice "voice-id"
Config.VoiceId = '21m00Tcm4TlvDq8ikWAM'      -- ElevenLabs premade voice "Rachel" (used when vbrp_tts_voice is not set)
Config.Model = 'eleven_flash_v2_5'           -- fast and half the credits of the other models
Config.OutputFormat = 'mp3_22050_32'         -- small files, plenty for a radio voice

Config.RespondKey = 'U'                      -- players can still rebind it in Settings > Key Bindings > FiveM
Config.RespondSeconds = 60                   -- how long [U] works after the announcement
Config.Volume = 0.9                          -- 0.0 - 1.0
Config.AlertTone = true                      -- two short beeps before the voice

-- Which ps-dispatch officer alerts are announced. These are the three the panic key, the backup key and "officer down"
-- raise; set one to false to silence it.
Config.Announce = { officerdistress = true, officerdown = true, officerbackup = true }

-- What the voice says per alert. %s = callsign (or surname), street, key.
Config.Phrases = {
    officerdistress = 'Officer %s has hit their panic button at %s. Press %s to respond.',
    officerdown     = 'Officer %s is down at %s. Press %s to respond.',
    officerbackup   = 'Officer %s is requesting backup at %s. Press %s to respond.',
}
Config.UnknownStreet = 'an unknown location'

Config.CooldownSeconds = 20                  -- per officer, enforced on the server
Config.HearJobTypes = { leo = true }         -- job types that hear the announcement (on duty only)
Config.CacheSize = 40                        -- identical sentences are reused instead of asking the API again (saves free credits)
