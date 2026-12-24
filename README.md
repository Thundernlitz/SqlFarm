# SqlFarm v2 — Full Normalized Edition

A complete implementation of **SqlFarm** covering every feature in `docs/SqlFarm.pdf` and all 20 tables from `docs/Farm_Schema_Normalised.drawio` (plus supporting progression, analytics, and CRUD demo tables).

## Key Features
- **Person 1 — Farming & Agriculture**: 8×6 (48-plot) unlockable land grid, 5 soil types (`fertile`, `normal`, `dry`, `rocky`, `sandy`), 8 crops with growth stages & durations, watering from Well reserve, fertilizing (`Nutrient_PCT`), seasonal crop bonuses (`Next Season` button), harvest history, and SQL crop profitability / production analytics.
- **Person 2 — Settlement & Construction**: Resource gathering (`wood`, `stone`, `iron_ore`), storage capacity scaled by **Warehouse** level, all 5 buildings (`House`, `Warehouse`, `Well`, `Sawmill`, `Market`) placed directly on unlocked empty tiles, upgrades up to `MaxLevel`, **Sawmill** conversion (`2 wood -> planks`), **Well** water drawing, and SQL building / resource flow analytics.
- **Person 3 — Player, Economy & Progression**: Multi-account login/register/save/load, Player Level & EXP, 24-slot Inventory with capacity limits, 3 specialized marketplace shops (`FarmersShop`, `HardwareDepot`, `GeneralStore`) with dynamic seasonal prices & `Trade` history, 7 Quests with claimable coin/EXP rewards, and SQL economy / quest analytics.
- **Live SQL Demo Panel**: 6 analytics queries, live `CREATE/READ/UPDATE/DELETE` on `Demo_Records`, and a whitelisted table inspector for all **25 tables**.

## 1. Setup MySQL 8.x
```powershell
& "C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe" -u root -p -e "SOURCE C:/Dev/sqlfarmv2/database/schema.sql; SOURCE C:/Dev/sqlfarmv2/database/seed.sql;"
```

## 2. Setup & Run FastAPI Backend (port 8001)
```powershell
cd C:\Dev\sqlfarmv2\backend
& "C:\Users\Abrar\AppData\Local\Python\bin\python.exe" -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
Copy-Item .env.example .env
# Edit .env and set DB_PASSWORD
uvicorn main:app --host 127.0.0.1 --port 8001 --reload
```

## 3. Run Godot 4.7 Frontend
1. Open Godot 4.7 and import `C:\Dev\sqlfarmv2\godot\project.godot`.
2. Press **F5** while FastAPI is running on `http://127.0.0.1:8001`.
