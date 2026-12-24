-- SqlFarm v2 Seed Data
USE sqlfarmv2;

-- 1. Produce & Materials
INSERT INTO Resources (ResourceName, GrowTime, Base_Price, Season, Category, Buy_Price, Produces_Resource, Unlock_Level, Description) VALUES
('carrot',     0, 20, 'spring', 'produce',  28, NULL, 1, 'Crisp spring carrot.'),
('corn',       0, 32, 'summer', 'produce',  44, NULL, 1, 'Golden summer corn.'),
('wheat',      0, 14, 'all',    'produce',  20, NULL, 1, 'Fast-growing staple grain.'),
('potato',     0, 24, 'spring', 'produce',  34, NULL, 1, 'Hearty spring tuber.'),
('tomato',     0, 36, 'summer', 'produce',  50, NULL, 2, 'Juicy summer tomato.'),
('turnip',     0, 18, 'fall',   'produce',  25, NULL, 1, 'Reliable autumn root crop.'),
('strawberry', 0, 48, 'spring', 'produce',  66, NULL, 2, 'High-value sweet berry.'),
('pumpkin',    0, 62, 'fall',   'produce',  85, NULL, 3, 'Prized giant fall crop.'),
('wood',       0,  6, 'all',    'material', 10, NULL, 1, 'Timber chopped from forest trees.'),
('planks',     0, 16, 'all',    'material', 24, NULL, 1, 'Sawmill-processed lumber.'),
('stone',      0,  6, 'all',    'material', 10, NULL, 1, 'Sturdy construction stone.'),
('iron_ore',   0, 16, 'all',    'material', 26, NULL, 2, 'Raw ore from rocky plots.'),
('fiber',      0,  4, 'all',    'material',  8, NULL, 1, 'Plant fibers for crafting.'),
('hay',        0,  5, 'all',    'material',  8, NULL, 1, 'Dried farm grass.'),
('sap',        0,  7, 'all',    'material', 12, NULL, 1, 'Sticky resin from trees.'),
('water',      0,  1, 'all',    'misc',      2, NULL, 1, 'Drawn from the Well for watering.'),
('fertilizer', 0, 12, 'all',    'misc',     16, NULL, 1, 'Restores plot Nutrient_PCT to 100%.')
ON DUPLICATE KEY UPDATE
    Base_Price = VALUES(Base_Price),
    Buy_Price = VALUES(Buy_Price),
    Season = VALUES(Season),
    Unlock_Level = VALUES(Unlock_Level),
    Description = VALUES(Description);

-- 2. Seeds (with different growth durations, seasons, unlock levels)
INSERT INTO Resources (ResourceName, GrowTime, Base_Price, Season, Category, Buy_Price, Produces_Resource, Unlock_Level, Description) VALUES
('seeds_wheat',      12,  3, 'all',    'seed',  6, 'wheat',      1, 'Grows in 12s (all seasons).'),
('seeds_carrot',     18,  4, 'spring', 'seed',  8, 'carrot',     1, 'Grows in 18s (spring bonus).'),
('seeds_turnip',     16,  4, 'fall',   'seed',  8, 'turnip',     1, 'Grows in 16s (fall bonus).'),
('seeds_potato',     22,  5, 'spring', 'seed', 10, 'potato',     1, 'Grows in 22s (spring bonus).'),
('seeds_corn',       28,  7, 'summer', 'seed', 14, 'corn',       1, 'Grows in 28s (summer bonus).'),
('seeds_tomato',     30,  8, 'summer', 'seed', 16, 'tomato',     2, 'Grows in 30s (summer, Lv2+).'),
('seeds_strawberry', 35, 11, 'spring', 'seed', 22, 'strawberry', 2, 'Grows in 35s (spring, Lv2+).'),
('seeds_pumpkin',    42, 14, 'fall',   'seed', 28, 'pumpkin',    3, 'Grows in 42s (fall, Lv3+).')
ON DUPLICATE KEY UPDATE
    GrowTime = VALUES(GrowTime),
    Buy_Price = VALUES(Buy_Price),
    Season = VALUES(Season),
    Produces_Resource = VALUES(Produces_Resource),
    Unlock_Level = VALUES(Unlock_Level),
    Description = VALUES(Description);

-- 3. Resources_SrcReq
INSERT INTO Resources_SrcReq (ResourceName, SourceReqs) VALUES
('carrot', 'Plot + seeds_carrot + Water'),
('corn', 'Plot + seeds_corn + Water'),
('wheat', 'Plot + seeds_wheat + Water'),
('potato', 'Plot + seeds_potato + Water'),
('tomato', 'Plot + seeds_tomato + Water (Lv2)'),
('turnip', 'Plot + seeds_turnip + Water'),
('strawberry', 'Plot + seeds_strawberry + Water (Lv2)'),
('pumpkin', 'Plot + seeds_pumpkin + Water (Lv3)'),
('wood', 'Gather Forest Trees / Axe'),
('stone', 'Gather Mine / Pickaxe'),
('iron_ore', 'Mine Rock (Lv2 Pickaxe bonus)'),
('planks', 'Sawmill (2 wood -> 1 plank)'),
('water', 'Well Building'),
('fertilizer', 'GeneralStore / FarmersShop')
ON DUPLICATE KEY UPDATE SourceReqs = VALUES(SourceReqs);

-- 4. Buildings (Exact 5 doc buildings!)
INSERT INTO Buildings (BuildingName, LevelReq, MaxLevel, Description, Base_Capacity) VALUES
('House',     1, 3, 'Unlocks settlement expansion & saves progress.', 0),
('Warehouse', 1, 3, 'Increases item storage capacity (+40 per level).', 60),
('Well',      1, 3, 'Provides fresh water for farming crops.', 10),
('Sawmill',   2, 3, 'Converts 2 wood into 1 plank (+output per level).', 0),
('Market',    2, 3, 'Unlocks better sell prices (+10% per level).', 0)
ON DUPLICATE KEY UPDATE
    LevelReq = VALUES(LevelReq),
    MaxLevel = VALUES(MaxLevel),
    Description = VALUES(Description),
    Base_Capacity = VALUES(Base_Capacity);

INSERT INTO Buildings_Storage (BuildingName, Storage) VALUES
('Warehouse', 'All Resources & Produce'),
('Well', 'Water Reserve')
ON DUPLICATE KEY UPDATE Storage = VALUES(Storage);

INSERT INTO Buildings_Input (BuildingName, Input) VALUES
('Sawmill', 'wood'),
('Market', 'produce_and_materials')
ON DUPLICATE KEY UPDATE Input = VALUES(Input);

INSERT INTO Buildings_Output (BuildingName, Output) VALUES
('Sawmill', 'planks'),
('Well', 'water'),
('Market', 'coins'),
('House', 'settlement_expansion')
ON DUPLICATE KEY UPDATE Output = VALUES(Output);

INSERT INTO Building_Cost (BuildingName, ResourceName, Qty) VALUES
('House',     'wood',   6),
('House',     'stone',  4),
('Warehouse', 'wood',   5),
('Warehouse', 'stone',  3),
('Well',      'stone',  4),
('Well',      'wood',   2),
('Sawmill',   'wood',   6),
('Sawmill',   'stone',  5),
('Market',    'planks', 4),
('Market',    'stone',  6)
ON DUPLICATE KEY UPDATE Qty = VALUES(Qty);

INSERT INTO Building_Cost_Effort (BuildingName, Effort) VALUES
('House', 3),
('Warehouse', 2),
('Well', 2),
('Sawmill', 4),
('Market', 5)
ON DUPLICATE KEY UPDATE Effort = VALUES(Effort);

-- 5. Tools
INSERT INTO Tools (ToolName, AttributeBonus, UnlockLevel, Buy_Price, Description) VALUES
('hoe_basic',          1, 1, 20, 'Basic farming hoe.'),
('watering_can_basic', 1, 1, 20, 'Waters crops from Well reserve.'),
('axe_basic',          2, 1, 35, '+1 wood per gather.'),
('pickaxe_basic',      2, 1, 40, '+1 stone per mine hit.'),
('scythe_basic',       2, 2, 55, 'Bonus harvest yield chance.'),
('shovel_basic',       2, 2, 50, 'Improves soil nutrients on use.'),
('fishing_rod_basic',  1, 3, 75, 'Collect bonus coins & sap.')
ON DUPLICATE KEY UPDATE
    AttributeBonus = VALUES(AttributeBonus),
    UnlockLevel = VALUES(UnlockLevel),
    Buy_Price = VALUES(Buy_Price),
    Description = VALUES(Description);

-- 6. Marketplace Hierarchy
INSERT INTO MarketPlace (MarketName, Description) VALUES
('FarmersShop',   'Specializes in seasonal seeds and fertilizer.'),
('HardwareDepot', 'Specializes in farming and gathering tools.'),
('GeneralStore',  'Central store for seeds, produce, materials, and tools.')
ON DUPLICATE KEY UPDATE Description = VALUES(Description);

INSERT INTO FarmersShop (MarketName, StockOfSeeds) VALUES ('FarmersShop', 200)
ON DUPLICATE KEY UPDATE StockOfSeeds = VALUES(StockOfSeeds);

INSERT INTO HardwareDepot (MarketName, StockOfTools) VALUES ('HardwareDepot', 60)
ON DUPLICATE KEY UPDATE StockOfTools = VALUES(StockOfTools);

INSERT INTO GeneralStore (MarketName, StockOfSeeds, StockOfTools) VALUES ('GeneralStore', 150, 40)
ON DUPLICATE KEY UPDATE StockOfSeeds = VALUES(StockOfSeeds), StockOfTools = VALUES(StockOfTools);

-- 7. Quests & Progression Objectives
INSERT INTO Quests (Quest_ID, Title, Objective_Type, Target_Name, Target_Qty, Reward_Coins, Reward_EXP, Description) VALUES
(1, 'First Sowing',       'PLANT',       NULL,      3,  40,  45, 'Plant 3 crops on your farm grid.'),
(2, 'First Harvest',      'HARVEST',     NULL,      2,  60,  70, 'Harvest 2 mature crops.'),
(3, 'Gather Timber',      'GATHER',      'wood',    5,  35,  40, 'Gather 5 wood from the forest.'),
(4, 'Expand Land',        'UNLOCK_PLOT', NULL,      2,  50,  55, 'Unlock 2 new plots on your 8x6 settlement grid.'),
(5, 'Build a Well',       'BUILD',       'Well',    1,  75,  80, 'Construct a Well building on your settlement.'),
(6, 'Timber to Planks',   'CONVERT',     'planks',  2,  90, 100, 'Build a Sawmill and convert wood into 2 planks.'),
(7, 'Active Trader',      'TRADE',       NULL,      3,  80,  75, 'Complete 3 trades across the marketplace shops.')
ON DUPLICATE KEY UPDATE
    Title = VALUES(Title),
    Reward_Coins = VALUES(Reward_Coins),
    Reward_EXP = VALUES(Reward_EXP),
    Description = VALUES(Description);

-- 8. Sample CRUD demo rows
INSERT INTO Demo_Records (Title, Category, Value_Int, Notes)
SELECT * FROM (
    SELECT 'Seasonal Profit Bonus' AS Title, 'farming' AS Category, 25 AS Value_Int, 'In-season crops sell for +25% bonus' AS Notes
    UNION ALL
    SELECT 'Sawmill Conversion' AS Title, 'construction' AS Category, 2 AS Value_Int, '2 wood -> 1 plank (+bonus per level)' AS Notes
    UNION ALL
    SELECT 'Warehouse Capacity' AS Title, 'storage' AS Category, 100 AS Value_Int, 'Base 60 + 40 per Warehouse level' AS Notes
) AS tmp
WHERE NOT EXISTS (SELECT 1 FROM Demo_Records LIMIT 1);
