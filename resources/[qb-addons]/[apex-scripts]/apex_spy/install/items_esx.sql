-- APEX SPY, ESX legacy `items` table (only for servers WITHOUT ox_inventory).
-- The resource calls ESX.RegisterUsableItem itself on start.
INSERT IGNORE INTO `items` (`name`, `label`, `weight`, `rare`, `can_remove`) VALUES
('spy_station',  'Listening post',    7, 0, 1),
('spy_tracker',  'GPS tracker',       1, 0, 1),
('spy_mic',      'Hidden microphone', 1, 0, 1),
('spy_wire',     'Body wire',         1, 0, 1),
('spy_camera',   'Spy camera',        1, 0, 1),
('spy_repeater', 'Signal repeater',   1, 0, 1),
('spy_earpiece', 'Earpiece',          1, 0, 1),
('spy_detector', 'Bug detector',      1, 0, 1),
('spy_battery',  'Device battery',    1, 0, 1);
