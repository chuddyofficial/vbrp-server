CreateThread(function()
    TriggerEvent('chat:addSuggestion', '/link', 'Link this character to your Discord account (get a code with /link in Discord or at link.chnexus.net)', {
        { name = 'code', help = '6-digit code from Discord /link or link.chnexus.net/account' },
    })
end)
