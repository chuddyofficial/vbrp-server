Config = {}

Config.Command = 'gangadmin'

-- Who may open the menu. Checked on the server for every request.
--   Ace: granted in permissions.cfg to vbrp.staff.gangcoordinator, senior administrators and the owner.
--   QBCore 'god' (owner) always passes.
Config.Ace = 'vbrp.gangadmin'
-- Creating, editing and deleting gangs: the Organizational Director ("gang director") and the owner only.
-- A SIBLING object, not vbrp.gangadmin.<x>: an ACE allowed on a parent is also allowed on every child.
Config.AceManage = 'vbrp.gangmanage'

-- Hard per-action ceilings (server-enforced; the page mirrors them).
Config.Max = {
    fund = 500000,       -- per fund adjustment
    rep = 5000,          -- per rep add / remove
    repSet = 100000,     -- highest value "set rep" accepts
}

-- Ledger used for the gang account (must match vbrp-gangmenu Config.Funds.ledger)
Config.Ledger = 'checking'

-- A reason is required for every change and is written to the audit log and the gang's own activity log.
Config.ReasonMin = 3
Config.ReasonMax = 120

Config.RateLimit = {
    general = { window = 10, max = 40 },
    write = { window = 10, max = 8 },
}

Config.MemberListLimit = 300
Config.PageSize = 40
Config.AuditRetentionDays = 180
