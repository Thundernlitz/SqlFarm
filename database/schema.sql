-- SqlFarm v2 — Full Normalized MySQL 8.x Schema
-- Preserves all 20 tables and attribute names from docs/Farm_Schema_Normalised.drawio
-- plus supporting tables/columns for every feature in docs/SqlFarm.pdf.

CREATE DATABASE IF NOT EXISTS sqlfarmv2
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE sqlfarmv2;

-- ============================================================
-- 1. Resources & Source Requirements
-- ============================================================
CREATE TABLE IF NOT EXISTS Resources (
    ResourceName VARCHAR(50) PRIMARY KEY,
    GrowTime INT NOT NULL DEFAULT 0,
    Base_Price INT NOT NULL DEFAULT 1,
    Season VARCHAR(20) NOT NULL DEFAULT 'all',
    Category ENUM('seed', 'produce', 'material', 'misc') NOT NULL DEFAULT 'material',
    Buy_Price INT NOT NULL DEFAULT 2,
    Produces_Resource VARCHAR(50) NULL,
    Unlock_Level INT NOT NULL DEFAULT 1,
    Description VARCHAR(255) NOT NULL DEFAULT '',
    CONSTRAINT fk_res_produces
        FOREIGN KEY (Produces_Resource) REFERENCES Resources(ResourceName)
        ON DELETE SET NULL ON UPDATE CASCADE
);

CREATE TABLE IF NOT EXISTS Resources_SrcReq (
    ResourceName VARCHAR(50) NOT NULL,
    SourceReqs VARCHAR(100) NOT NULL,
    PRIMARY KEY (ResourceName, SourceReqs),
    CONSTRAINT fk_ressrc_res
        FOREIGN KEY (ResourceName) REFERENCES Resources(ResourceName)
        ON DELETE CASCADE ON UPDATE CASCADE
);

-- ============================================================
-- 2. Buildings, Storage, Inputs, Outputs, Costs & Effort
-- ============================================================
CREATE TABLE IF NOT EXISTS Buildings (
    BuildingName VARCHAR(50) PRIMARY KEY,
    LevelReq INT NOT NULL DEFAULT 1,
    MaxLevel INT NOT NULL DEFAULT 3,
    Description VARCHAR(255) NOT NULL DEFAULT '',
    Base_Capacity INT NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS Buildings_Storage (
    BuildingName VARCHAR(50) NOT NULL,
    Storage VARCHAR(60) NOT NULL,
    PRIMARY KEY (BuildingName, Storage),
    CONSTRAINT fk_bstorage_b
        FOREIGN KEY (BuildingName) REFERENCES Buildings(BuildingName)
        ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE TABLE IF NOT EXISTS Buildings_Input (
    BuildingName VARCHAR(50) NOT NULL,
    Input VARCHAR(60) NOT NULL,
    PRIMARY KEY (BuildingName, Input),
    CONSTRAINT fk_binput_b
        FOREIGN KEY (BuildingName) REFERENCES Buildings(BuildingName)
        ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE TABLE IF NOT EXISTS Buildings_Output (
    BuildingName VARCHAR(50) NOT NULL,
    Output VARCHAR(60) NOT NULL,
    PRIMARY KEY (BuildingName, Output),
    CONSTRAINT fk_boutput_b
        FOREIGN KEY (BuildingName) REFERENCES Buildings(BuildingName)
        ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE TABLE IF NOT EXISTS Building_Cost (
    BuildingName VARCHAR(50) NOT NULL,
    ResourceName VARCHAR(50) NOT NULL,
    Qty INT NOT NULL,
    PRIMARY KEY (BuildingName, ResourceName),
    CONSTRAINT fk_bcost_b
        FOREIGN KEY (BuildingName) REFERENCES Buildings(BuildingName)
        ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_bcost_r
        FOREIGN KEY (ResourceName) REFERENCES Resources(ResourceName)
        ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE IF NOT EXISTS Building_Cost_Effort (
    BuildingName VARCHAR(50) PRIMARY KEY,
    Effort INT NOT NULL DEFAULT 1,
    CONSTRAINT fk_beffort_b
        FOREIGN KEY (BuildingName) REFERENCES Buildings(BuildingName)
        ON DELETE CASCADE ON UPDATE CASCADE
);

-- ============================================================
-- 3. Player, Base, Plots, Has, Builds
-- ============================================================
CREATE TABLE IF NOT EXISTS Player (
    Player_ID INT AUTO_INCREMENT PRIMARY KEY,
    PlayerName VARCHAR(50) NOT NULL UNIQUE,
    Password VARCHAR(255) NOT NULL,
    Coins INT NOT NULL DEFAULT 150,
    EXP INT NOT NULL DEFAULT 0,
    Pos_x FLOAT NOT NULL DEFAULT 420.0,
    Pos_y FLOAT NOT NULL DEFAULT 360.0,
    Water_Reserve INT NOT NULL DEFAULT 10,
    Current_Season ENUM('spring', 'summer', 'fall', 'winter') NOT NULL DEFAULT 'spring',
    Day_Number INT NOT NULL DEFAULT 1,
    Created_At DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    Updated_At DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS Player_Sessions (
    Token VARCHAR(64) PRIMARY KEY,
    Player_ID INT NOT NULL,
    Created_At DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_psess_player
        FOREIGN KEY (Player_ID) REFERENCES Player(Player_ID)
        ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS Base (
    Base_ID INT AUTO_INCREMENT PRIMARY KEY,
    Player_ID INT NOT NULL UNIQUE,
    CONSTRAINT fk_base_player
        FOREIGN KEY (Player_ID) REFERENCES Player(Player_ID)
        ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS Plots (
    Base_ID INT NOT NULL,
    Pos_x INT NOT NULL,
    Pos_y INT NOT NULL,
    Nutrient_PCT INT NOT NULL DEFAULT 100,
    Water_PCT INT NOT NULL DEFAULT 0,
    Is_Unlocked TINYINT(1) NOT NULL DEFAULT 0,
    Type VARCHAR(20) NOT NULL DEFAULT 'normal',
    PRIMARY KEY (Base_ID, Pos_x, Pos_y),
    CONSTRAINT fk_plots_base
        FOREIGN KEY (Base_ID) REFERENCES Base(Base_ID)
        ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS Has (
    Base_ID INT NOT NULL,
    Pos_x INT NOT NULL,
    Pos_y INT NOT NULL,
    ResourceName VARCHAR(50) NULL,
    BuildingName VARCHAR(50) NULL,
    Growth_Stage INT NOT NULL DEFAULT 0,
    Planted_At DATETIME NULL,
    Watered_At DATETIME NULL,
    PRIMARY KEY (Base_ID, Pos_x, Pos_y),
    CONSTRAINT fk_has_plot
        FOREIGN KEY (Base_ID, Pos_x, Pos_y) REFERENCES Plots(Base_ID, Pos_x, Pos_y)
        ON DELETE CASCADE,
    CONSTRAINT fk_has_resource
        FOREIGN KEY (ResourceName) REFERENCES Resources(ResourceName)
        ON DELETE SET NULL ON UPDATE CASCADE,
    CONSTRAINT fk_has_building
        FOREIGN KEY (BuildingName) REFERENCES Buildings(BuildingName)
        ON DELETE SET NULL ON UPDATE CASCADE
);

CREATE TABLE IF NOT EXISTS Builds (
    Player_ID INT NOT NULL,
    BuildingName VARCHAR(50) NOT NULL,
    B_Level INT NOT NULL DEFAULT 1,
    PRIMARY KEY (Player_ID, BuildingName),
    CONSTRAINT fk_builds_player
        FOREIGN KEY (Player_ID) REFERENCES Player(Player_ID)
        ON DELETE CASCADE,
    CONSTRAINT fk_builds_building
        FOREIGN KEY (BuildingName) REFERENCES Buildings(BuildingName)
        ON DELETE CASCADE ON UPDATE CASCADE
);

-- ============================================================
-- 4. Tools & Inventory
-- ============================================================
CREATE TABLE IF NOT EXISTS Tools (
    ToolName VARCHAR(50) PRIMARY KEY,
    AttributeBonus INT NOT NULL DEFAULT 1,
    UnlockLevel INT NOT NULL DEFAULT 1,
    Buy_Price INT NOT NULL DEFAULT 40,
    Description VARCHAR(255) NOT NULL DEFAULT ''
);

CREATE TABLE IF NOT EXISTS Inventory (
    Player_ID INT NOT NULL,
    SlotNumber INT NOT NULL,
    Quantity INT NOT NULL DEFAULT 1,
    ResourceName VARCHAR(50) NULL,
    ToolName VARCHAR(50) NULL,
    PRIMARY KEY (Player_ID, SlotNumber),
    CONSTRAINT fk_inv_player
        FOREIGN KEY (Player_ID) REFERENCES Player(Player_ID)
        ON DELETE CASCADE,
    CONSTRAINT fk_inv_resource
        FOREIGN KEY (ResourceName) REFERENCES Resources(ResourceName)
        ON DELETE SET NULL ON UPDATE CASCADE,
    CONSTRAINT fk_inv_tool
        FOREIGN KEY (ToolName) REFERENCES Tools(ToolName)
        ON DELETE SET NULL ON UPDATE CASCADE
);

-- ============================================================
-- 5. Marketplace Hierarchy & Trade
-- ============================================================
CREATE TABLE IF NOT EXISTS MarketPlace (
    MarketName VARCHAR(50) PRIMARY KEY,
    Description VARCHAR(255) NOT NULL DEFAULT ''
);

CREATE TABLE IF NOT EXISTS FarmersShop (
    MarketName VARCHAR(50) PRIMARY KEY,
    StockOfSeeds INT NOT NULL DEFAULT 100,
    CONSTRAINT fk_fshop_mp
        FOREIGN KEY (MarketName) REFERENCES MarketPlace(MarketName)
        ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE TABLE IF NOT EXISTS HardwareDepot (
    MarketName VARCHAR(50) PRIMARY KEY,
    StockOfTools INT NOT NULL DEFAULT 50,
    CONSTRAINT fk_hdepot_mp
        FOREIGN KEY (MarketName) REFERENCES MarketPlace(MarketName)
        ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE TABLE IF NOT EXISTS GeneralStore (
    MarketName VARCHAR(50) PRIMARY KEY,
    StockOfSeeds INT NOT NULL DEFAULT 100,
    StockOfTools INT NOT NULL DEFAULT 25,
    CONSTRAINT fk_gstore_mp
        FOREIGN KEY (MarketName) REFERENCES MarketPlace(MarketName)
        ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE TABLE IF NOT EXISTS Trade (
    Tr_ID INT AUTO_INCREMENT PRIMARY KEY,
    Player_ID INT NOT NULL,
    MarketName VARCHAR(50) NOT NULL,
    ToolName VARCHAR(50) NULL,
    ResourceName VARCHAR(50) NULL,
    Qty INT NOT NULL,
    Price INT NOT NULL DEFAULT 0,
    Action ENUM('BUY', 'SELL', 'CONVERT', 'GATHER', 'BUILD', 'UPGRADE') NOT NULL DEFAULT 'BUY',
    Created_At DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_trade_player
        FOREIGN KEY (Player_ID) REFERENCES Player(Player_ID)
        ON DELETE CASCADE,
    CONSTRAINT fk_trade_market
        FOREIGN KEY (MarketName) REFERENCES MarketPlace(MarketName)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_trade_tool
        FOREIGN KEY (ToolName) REFERENCES Tools(ToolName)
        ON DELETE SET NULL ON UPDATE CASCADE,
    CONSTRAINT fk_trade_resource
        FOREIGN KEY (ResourceName) REFERENCES Resources(ResourceName)
        ON DELETE SET NULL ON UPDATE CASCADE
);

-- ============================================================
-- 6. Doc Analytics & Progression Tables
-- ============================================================
CREATE TABLE IF NOT EXISTS Harvest_History (
    Harvest_ID INT AUTO_INCREMENT PRIMARY KEY,
    Player_ID INT NOT NULL,
    ResourceName VARCHAR(50) NOT NULL,
    Qty INT NOT NULL DEFAULT 1,
    Soil_Type VARCHAR(20) NOT NULL DEFAULT 'normal',
    Season VARCHAR(20) NOT NULL DEFAULT 'spring',
    Harvested_At DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_hh_player
        FOREIGN KEY (Player_ID) REFERENCES Player(Player_ID)
        ON DELETE CASCADE,
    CONSTRAINT fk_hh_res
        FOREIGN KEY (ResourceName) REFERENCES Resources(ResourceName)
        ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE IF NOT EXISTS Resource_Logs (
    Log_ID INT AUTO_INCREMENT PRIMARY KEY,
    Player_ID INT NOT NULL,
    ResourceName VARCHAR(50) NOT NULL,
    Qty_Delta INT NOT NULL,
    Source VARCHAR(60) NOT NULL,
    Logged_At DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_rl_player
        FOREIGN KEY (Player_ID) REFERENCES Player(Player_ID)
        ON DELETE CASCADE,
    CONSTRAINT fk_rl_res
        FOREIGN KEY (ResourceName) REFERENCES Resources(ResourceName)
        ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE IF NOT EXISTS Quests (
    Quest_ID INT PRIMARY KEY,
    Title VARCHAR(80) NOT NULL,
    Objective_Type ENUM('PLANT', 'HARVEST', 'BUILD', 'TRADE', 'CONVERT', 'GATHER', 'UNLOCK_PLOT') NOT NULL,
    Target_Name VARCHAR(50) NULL,
    Target_Qty INT NOT NULL DEFAULT 1,
    Reward_Coins INT NOT NULL DEFAULT 50,
    Reward_EXP INT NOT NULL DEFAULT 50,
    Description VARCHAR(255) NOT NULL DEFAULT ''
);

CREATE TABLE IF NOT EXISTS Quest_Progress (
    Player_ID INT NOT NULL,
    Quest_ID INT NOT NULL,
    Current_Qty INT NOT NULL DEFAULT 0,
    Completed TINYINT(1) NOT NULL DEFAULT 0,
    Claimed TINYINT(1) NOT NULL DEFAULT 0,
    Updated_At DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (Player_ID, Quest_ID),
    CONSTRAINT fk_qp_player
        FOREIGN KEY (Player_ID) REFERENCES Player(Player_ID)
        ON DELETE CASCADE,
    CONSTRAINT fk_qp_quest
        FOREIGN KEY (Quest_ID) REFERENCES Quests(Quest_ID)
        ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS Demo_Records (
    Record_ID INT AUTO_INCREMENT PRIMARY KEY,
    Title VARCHAR(100) NOT NULL,
    Category VARCHAR(40) NOT NULL DEFAULT 'farming',
    Value_Int INT NOT NULL DEFAULT 0,
    Notes VARCHAR(255) NOT NULL DEFAULT '',
    Created_At DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    Updated_At DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);
