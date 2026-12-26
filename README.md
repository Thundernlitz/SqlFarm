# SqlFarm v2 — Full Normalized Edition

A 2D top-down farming, resource-gathering, and settlement-building game built with **Godot 4.7**, **Python FastAPI**, and **MySQL 8.x**. Demonstrates normalized schema design (26 tables), foreign-key integrity, transactions, multi-account auth, dynamic seasonal pricing, unlock restrictions, analytical SQL queries, and live CRUD operations.

## Current Features
- **4-Zone Scrollable Overworld (`2600 × 1700`, `Camera2D`)**:
  - **Sunnybrook Homestead**: Expanded farmhouse yard, **Clear Pond** (animated shimmer ripples + lily pads + pier; click or press `ENTER` to refill `Water_Reserve`), solid 4-gate wooden fence, and the **8×6 (48-plot) farm & settlement grid**.
  - **Whispering Forest**: 18 solid harvestable oak & pine trees that chop into stumps and regrow.
  - **Stone Quarry**: 16-bit pixel-art gravel terrain, cliff terraces, **Old Mine Shaft** entrance, ore mine carts, and 22 solid **Stone**, **Iron Ore**, and **Crystal Ore** nodes that deplete to rubble and respawn.
  - **Riverbrook Town**: Cobblestone central plaza with fountain, 3 cozy cottages, 3 marketplace shops (`FarmersShop`, `HardwareDepot`, `GeneralStore`), **Blacksmith Forge** (tool crafting with `UnlockLevel` restrictions), and 4 animated **wandering town NPCs** (`Elder Maya`, `Trader Leo`, `Smith Gareth`, `Ranger Finn`) enclosed in the plaza.
- **Farming & Agriculture**: 8×6 unlockable grid with 5 soil types (`fertile`, `normal`, `dry`, `rocky`, `sandy`), **adjacency & level/House-level plot unlock restrictions**, 8 seasonal crops with timestamp-based growth (stages 0–5), watering, fertilizing (`Nutrient_PCT`), one-click smart farming, harvest history, and SQL crop profitability/production analytics.
- **Settlement, Crafting & Economy**: Resource gathering with tool bonus yields, Warehouse-scaled storage capacity, 5 constructible/upgradable buildings (`House`, `Warehouse`, `Well`, `Sawmill` converting `2 wood → planks`, `Market` boosting sell prices), Forge tool crafting with MySQL `Tools.UnlockLevel` gating, dynamic seasonal pricing, shop stock enforcement with automatic seasonal restock, and 7 claimable quests.
- **Controls, Audio & UI**: `WASD` / Arrow movement, solid collisions around trees/rocks/buildings/pond/NPCs, **Enter** (or click) to harvest/talk/enter shops, `F5` save, procedural music/SFX/surface footsteps (`audio_manager.gd`), custom outline shader, dynamic Y-sorting, corner minimap, 24-slot paged hotbar, and compact `Travel...` menu.
- **SQL Analytics & Live CRUD Panel**: 6 analytics queries (`crop-profitability`, `production-stats`, `building-summary`, `resource-flows`, `economy-stats`, `quest-summary`), live `CREATE/READ/UPDATE/DELETE` on `Demo_Records`, and a whitelisted inspector for 25 normalized tables.

## 1. Setup MySQL 8.x
```powershell
& "C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe" -u root -p -e "SOURCE C:/Dev/sqlfarmv2/database/schema.sql; SOURCE C:/Dev/sqlfarmv2/database/seed.sql;"
```
*(Adjust the path if you cloned the repo somewhere other than `C:\Dev\sqlfarmv2`.)*

## 2. Setup & Run FastAPI Backend (port 8001)
First-time setup (no PowerShell script activation needed):
```powershell
cd C:\Dev\sqlfarmv2\backend
python -m venv .venv
.\.venv\Scripts\pip.exe install -r requirements.txt
Copy-Item .env.example .env
notepad .env   # Set DB_PASSWORD to your MySQL root password and save
```

Start the backend server (run this every time you play):
```powershell
cd C:\Dev\sqlfarmv2\backend
.\.venv\Scripts\uvicorn.exe main:app --host 127.0.0.1 --port 8001 --reload
```
Verify it is connected to MySQL by opening `http://127.0.0.1:8001/health` in your browser.

## 3. Run Godot 4.7 Frontend
1. Open Godot 4.7 and import `C:\Dev\sqlfarmv2\godot\project.godot`.
2. Press **F5** while the FastAPI backend is running on `http://127.0.0.1:8001`.
3. Register an account (or log in), explore with `WASD`/Arrows, press **Enter** near resources/NPCs/shops, and click **SQL** in the top bar for analytics and live CRUD.
