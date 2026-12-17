-- APEX HEIST CREATOR, install/esx_items.sql
-- ESX Legacy WITHOUT ox_inventory (the classic `items` table).
-- `lockpick`, `money` and `black_money` are not items in this setup
-- (money and black_money are accounts) and are not inserted.
-- Safe to run more than once: rows that already exist are skipped.

INSERT IGNORE INTO `items` (`name`, `label`, `weight`) VALUES
    ('advancedlockpick', 'Advanced Lockpick', 1),
    ('drill', 'Drill', 3),
    ('thermite', 'Thermite', 1),
    ('laptop', 'Laptop', 2),
    ('hackerdevice', 'Hacking Device', 1),
    ('trojan_usb', 'Trojan USB', 0),
    ('boltcutter', 'Bolt Cutter', 3),
    ('c4', 'C4 Charge', 2),
    ('electronickit', 'Electronic Kit', 1),
    ('security_card_01', 'Security Card A', 0),
    ('security_card_02', 'Security Card B', 0),
    ('goldbar', 'Gold Bar', 12),
    ('diamond', 'Diamond', 0),
    ('rolex', 'Rolex', 0),
    ('goldchain', 'Gold Chain', 0),
    ('markedbills', 'Marked Bills', 0),
    ('painting', 'Painting', 4),
    ('jewels', 'Jewels', 0),
    ('heist_bag', 'Duffel Bag', 2);

-- Some ESX databases do not ship a `lockpick` row. Uncomment if yours does not:
-- INSERT IGNORE INTO `items` (`name`, `label`, `weight`) VALUES ('lockpick', 'Lockpick', 0);
